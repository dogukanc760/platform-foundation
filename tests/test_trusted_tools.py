import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
from runtime import Refused, plan_policy, verify_cluster, tree_digest, write_private, digest
from release import validate_candidate, prepare
from secret_contract import render
from runner import check_saved_plan

class ReleaseContractTests(unittest.TestCase):
    def setUp(self):
        self.policy = {'deployment_id': 'fixture', 'approval': 'automatic', 'workloads': {
            'platform': {'approval': 'automatic', 'current_version': '2.0.0', 'channel': 'test', 'minimum_version': '2.0.0',
                       'maximum_version_exclusive': '3.0.0', 'image_repositories': {'api': 'registry.test/api'}},
            'integration': {'approval': 'manual', 'channel': 'standard', 'minimum_version': '1.0.0',
                          'maximum_version_exclusive': '2.0.0', 'image_repositories': {'integration': 'registry.test/sb'}}}}
        self.bundle = {'schema_version': 1, 'workload': 'platform', 'channel': 'test', 'version': '2.1.0',
                       'quality': dict(tests_passed=True, scan_passed=True, compatibility_passed=True),
                       'images': {'api': {'repository': 'registry.test/api', 'tag': '2.1.0', 'digest': 'sha256:' + 'a'*64}}}
    def test_test_channel_can_auto_update(self):
        self.assertIn('api', validate_candidate(self.policy, self.bundle, 'automatic'))
    def test_manual_workload_is_not_overridden_by_global_auto(self):
        b = copy.deepcopy(self.bundle); b.update(workload='integration', channel='standard', version='1.1.0')
        b['images'] = {'integration': {'repository': 'registry.test/sb', 'tag': '1.1.0', 'digest': 'sha256:'+'b'*64}}
        with self.assertRaises(Refused): validate_candidate(self.policy, b, 'automatic')
        self.assertIn('integration', validate_candidate(self.policy, b, 'manual', 'CHANGE-1'))
    def test_all_release_gates_fail_closed(self):
        for change in [{'channel':'standard'}, {'version':'3.0.0'}, {'quality':{}}, {'images':{}}, {'version':'latest'}]:
            b = copy.deepcopy(self.bundle); b.update(change)
            with self.subTest(change=change), self.assertRaises(Refused): validate_candidate(self.policy,b,'automatic')
    def test_freeze_and_rollback(self):
        self.policy['freeze'] = True
        with self.assertRaises(Refused): validate_candidate(self.policy,self.bundle,'automatic')
        self.policy['freeze'] = False
        with self.assertRaises(Refused): validate_candidate(self.policy,self.bundle,'manual','CH-1',True)
    def test_approval_and_repository(self):
        with self.assertRaises(Refused): validate_candidate(self.policy,self.bundle,'manual')
        self.bundle['images']['api']['repository'] = 'attacker.test/api'
        with self.assertRaises(Refused): validate_candidate(self.policy,self.bundle,'automatic')

    def test_signature_failure_produces_no_release(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            for name, value in [('policy', self.policy), ('bundle', self.bundle), ('signature', {}), ('key', {}), ('root', {})]:
                (d/name).write_text(json.dumps(value))
            with patch('release.run', side_effect=Refused('invalid signature')), self.assertRaises(Refused):
                prepare(d/'policy', d/'bundle', d/'signature', d/'key', d/'out', 'automatic', trusted_root=d/'root')
            self.assertFalse((d/'out').exists())

    def test_verified_snapshot_and_trust_are_recorded(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            for name, value in [('policy', self.policy), ('bundle', self.bundle), ('signature', {}), ('key', {}), ('root', {})]:
                (d/name).write_text(json.dumps(value))
            original_hash = digest(d/'bundle')
            def verify(command, timeout):
                self.assertIn('--bundle', command)
                self.assertIn('--trusted-root', command)
                self.assertNotIn('--signature', command)
                self.assertFalse(any('insecure' in item for item in command))
                self.assertEqual(digest(Path(command[-1])), original_hash)
                (d/'bundle').write_text('{}')
            with patch('release.run', side_effect=verify):
                prepare(d/'policy', d/'bundle', d/'signature', d/'key', d/'out', 'automatic', trusted_root=d/'root')
            record = json.loads((d/'out/record.json').read_text())
            self.assertEqual(record['bundle_sha256'], original_hash)
            self.assertEqual(json.loads((d/'out/bundle.json').read_text()), self.bundle)
            self.assertIn('trusted_root_sha256', record)

    def test_missing_protected_root_is_refused(self):
        with self.assertRaises(Refused):
            prepare('policy', 'bundle', 'signature', 'key', 'out', 'automatic')

class RunnerSafetyTests(unittest.TestCase):
    def test_delete_and_replace_are_rejected(self):
        for actions in [['delete'],['delete','create'],['create','delete']]:
            self.assertTrue(plan_policy({'resource_changes':[{'address':'fixture','change':{'actions':actions}}]}))
        self.assertFalse(plan_policy({'resource_changes':[{'address':'fixture','change':{'actions':['update']}}]}))
    def test_cluster_identity(self):
        b = {'kubeconfig':'/fixture','context':'explicit','cluster_uid':'expected'}
        with self.assertRaises(Refused): verify_cluster(b, lambda args: 'wrong')
        verify_cluster(b, lambda args: 'expected')
    def test_saved_plan_tampering_and_replay(self):
        with tempfile.TemporaryDirectory() as d:
            d=Path(d); root=d/'root'; root.mkdir(); (root/'main.tf').write_text('original')
            run=d/'run'; run.mkdir(); binding=d/'binding.json'; binding.write_text('{}')
            for name in ['plan.tfplan','inputs.tfvars.json','backend.json']: (run/name).write_text('{}')
            meta={'allowed':True,'source_sha256':tree_digest(root),'binding_sha256':digest(binding),
                  'plan_sha256':digest(run/'plan.tfplan'),'inputs_sha256':digest(run/'inputs.tfvars.json'),
                  'backend_sha256':digest(run/'backend.json')}
            write_private(run/'plan-record.json',meta)
            check_saved_plan(root,run,binding,meta['plan_sha256'])
            (root/'main.tf').write_text('changed')
            with self.assertRaises(Refused):check_saved_plan(root,run,binding,meta['plan_sha256'])
            (root/'main.tf').write_text('original'); (run/'applied.json').write_text('{}')
            with self.assertRaises(Refused):check_saved_plan(root,run,binding,meta['plan_sha256'])
    def test_private_file_permissions(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'secret';write_private(p,{'s':'value'})
            self.assertEqual(p.stat().st_mode & 0o777,0o600)

class SecretScopeTests(unittest.TestCase):
    def test_namespace_scoping_and_retention(self):
        manifests,policy,role=render('fixture','customer','https://vault.test','kv','customer-auth',{'platform-secrets':{}})
        self.assertNotIn('*',policy)
        self.assertIn('kv/data/deployments/fixture/platform-secrets',policy)
        self.assertEqual(role['bound_service_account_namespaces'],['customer'])
        self.assertEqual(manifests[-1]['spec']['target']['deletionPolicy'],'Retain')
        self.assertEqual(manifests[-1]['spec']['target']['creationPolicy'],'Orphan')
    def test_insecure_vault_and_invalid_names_rejected(self):
        with self.assertRaises(Refused):render('fixture','customer','http://vault','kv','auth',{})
        with self.assertRaises(Refused):render('../escape','customer','https://vault','kv','auth',{})
