import copy
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('platformctl', ROOT / 'tools/platformctl.py')
ctl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ctl)

class ContractTests(unittest.TestCase):
    def setUp(self):
        self.record = ctl.read_json(ROOT / 'catalog/deployments/example-single.json')

    def test_all_imported_customers_pass_offline_checks(self):
        records, errors = ctl.validate_all()
        self.assertEqual(len(records), 4)
        self.assertEqual(errors, [])

    def test_unverified_customer_cannot_pass_pilot_gate(self):
        self.assertTrue(ctl.readiness(self.record))
        self.assertIn('Live topology has not been verified', ctl.readiness(self.record))

    def test_replica_count_cannot_certify_ha(self):
        self.record['topology']['ha_verified'] = True
        self.assertIn('HA requires live multi-node evidence', ctl.check_record(self.record))

    def test_single_node_must_not_claim_three_control_planes(self):
        self.record['topology']['declared_control_planes'] = 3
        self.assertIn('Single-node topology has incompatible control-plane count', ctl.check_record(self.record))

    def test_customer_identity_cannot_be_silently_changed(self):
        self.record['customer_id'] = 'another-customer'
        self.assertIn('customer_id does not match tfvars', ctl.check_record(self.record))

    def test_manual_release_cannot_silently_become_automatic(self):
        rec = ctl.read_json(ROOT / 'catalog/deployments/example-single-integration.json')
        rec['workloads']['integration']['sync'] = 'automatic'
        self.assertIn('Release policy changed; controller transition and baseline review required', ctl.check_record(rec))

    def test_test_channel_is_valid_in_production(self):
        rec = ctl.read_json(ROOT / 'catalog/deployments/example-mixed.json')
        self.assertEqual(rec['environment'], 'prod')
        self.assertEqual(rec['workloads']['platform']['channel'], 'test')
        self.assertEqual(ctl.check_record(rec), [])

    def test_mixed_workload_release_policies_are_preserved(self):
        rec = ctl.read_json(ROOT / 'catalog/deployments/example-mixed.json')
        self.assertEqual(rec['workloads']['platform']['sync'], 'automatic')
        self.assertEqual(rec['workloads']['integration']['sync'], 'manual')

    def test_shared_customer_name_does_not_merge_deployments(self):
        rec = ctl.read_json(ROOT / 'catalog/deployments/example-single-integration.json')
        self.assertEqual(rec['customer_id'], self.record['customer_id'])
        self.assertNotEqual(rec['deployment_id'], self.record['deployment_id'])

    def test_path_traversal_is_rejected(self):
        with self.assertRaises(ctl.ContractError):
            ctl.safe_path(ROOT, '../.private/customer-inputs/example-single.tfvars.json')

    def test_false_null_and_missing_are_distinct(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 'sample.tfvars'
            p.write_text('flag = false\nother = null\nurl = "https://example.test/#fragment" # comment\n')
            values = ctl.literal_tfvars(p)
            self.assertIs(values['flag'], False)
            self.assertIsNone(values['other'])
            self.assertNotIn('missing', values)
            self.assertEqual(values['url'], 'https://example.test/#fragment')

    def test_unsupported_expression_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 'sample.tfvars'
            p.write_text('flag = local.something\n')
            with self.assertRaises(ctl.ContractError):
                ctl.literal_tfvars(p)

    def test_duplicate_assignment_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 'sample.tfvars'
            p.write_text('flag = true\nflag = false\n')
            with self.assertRaises(ctl.ContractError):
                ctl.literal_tfvars(p)

    def test_quoted_hcl_interpolation_is_not_misreported_as_a_literal(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / 'sample.tfvars'
            p.write_text('value = "${var.something}"\n')
            with self.assertRaises(ctl.ContractError):
                ctl.literal_tfvars(p)

    def test_evidence_flags_must_be_boolean(self):
        self.record['topology']['live_verified'] = 'false'
        self.assertIn('Topology evidence flags must be booleans', ctl.check_record(self.record))

if __name__ == '__main__':
    unittest.main()
