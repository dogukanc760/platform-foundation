import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile
import yaml
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'tools'))
from publication_check import check, IDENTITY_FINGERPRINTS
import hashlib
from unittest.mock import patch
from package_release import package
class UniqueLoader(yaml.SafeLoader):
    pass
def mapping(loader,node,deep=False):
    result={}
    for k,v in node.value:
        key=loader.construct_object(k,deep=deep)
        if key in result:raise ValueError('Duplicate YAML key: '+str(key))
        result[key]=loader.construct_object(v,deep=deep)
    return result
UniqueLoader.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG,mapping)
class PublicationTests(unittest.TestCase):
    def test_source_tree_has_no_private_artifacts(self):self.assertEqual(check(ROOT),[])
    def test_private_inputs_block_packaging(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)/'source';root.mkdir();(root/'.env').write_text('PLACEHOLDER=example')
            with self.assertRaises(ValueError):package(root,Path(tmp)/'release')
    def test_archive_is_reproducible_and_excludes_git_history(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)/'source';root.mkdir();(root/'README.md').write_text('Synthetic source')
            (root/'.git').mkdir();(root/'.git/config').write_text('private history fixture')
            a=package(root,Path(tmp)/'a');b=package(root,Path(tmp)/'b');self.assertEqual(a['sha256'],b['sha256'])
            with zipfile.ZipFile(Path(tmp)/'a/platform-foundation.zip') as z:
                self.assertFalse(any('/.git/' in p for p in z.namelist()))
                self.assertIn('platform-foundation/SOURCE-MANIFEST.json',z.namelist())
    def test_every_chart_renders_without_duplicate_yaml_keys(self):
        for chart in sorted((ROOT/'infra/helm').iterdir()):
            if not chart.is_dir():continue
            with self.subTest(chart=chart.name):
                result=subprocess.run(['helm','template',chart.name,str(chart)],text=True,capture_output=True,timeout=30)
                self.assertEqual(result.returncode,0,result.stderr)
                docs=list(yaml.load_all(result.stdout,Loader=UniqueLoader));self.assertTrue(docs)
                if chart.name=='integration':
                    deployment=next(d for d in docs if d and d.get('kind')=='Deployment')
                    pod=deployment['spec']['template']['spec'];self.assertFalse(pod['hostNetwork'])
                    app=next(c for c in pod['containers'] if c['name']=='integration')
                    self.assertFalse(app['securityContext']['privileged'])
                    mongo=next(c for c in pod['containers'] if c['name']=='mongodb')
                    self.assertIn('--auth',mongo['args']);self.assertTrue(all('valueFrom' in e for e in mongo['env']))

class IdentityRegressionTests(unittest.TestCase):
    def test_builtin_identity_gate_without_private_environment(self):
        term = 'synthetic-private-tenant'
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            with patch('publication_check.IDENTITY_FINGERPRINTS', {hashlib.sha256(term.encode()).hexdigest()}):
                for name, content in [('variables.tf', 'description = "secret/platform/' + term + '"'),
                                      ('module.tf', '# ' + term.upper()),
                                      (term + '.txt', 'ordinary content')]:
                    p = root/name; p.write_text(content)
                    self.assertTrue(check(root))
                    p.unlink()
                (root/'clean.tf').write_text('description = "secret/deployments/example"')
                self.assertEqual(check(root), [])
    def test_builtin_fingerprints_are_always_shipped(self):
        self.assertGreater(len(IDENTITY_FINGERPRINTS), 0)
