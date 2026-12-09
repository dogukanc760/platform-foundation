import copy
import json
from pathlib import Path
import sys
import tempfile
import unittest
import yaml
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'tools'))
from runtime import Refused,validate_binding_registry,write_private,digest
from capacity import evaluate,quantity
from package import render
from state_split import split
class CapacityTests(unittest.TestCase):
    def fixture(self):
        resource={'cpu':'1','memory':'1Gi','ephemeral-storage':'1Gi'}
        pod={'containers':[{'name':'app','image':'example@sha256:'+'a'*64,'resources':{'requests':resource,'limits':resource}}]}
        doc={'apiVersion':'apps/v1','kind':'Deployment','metadata':{'name':'app','namespace':'fixture'},'spec':{'replicas':2,'template':{'spec':pod},'strategy':{'rollingUpdate':{'maxSurge':1}}}}
        nodes=[{'name':'n'+str(i),'failure_domain':'z'+str(i),'allocatable':{'cpu':'2','memory':'4Gi','ephemeral-storage':'8Gi'}} for i in range(3)]
        return doc,{'topology':'ha','nodes':nodes}
    def test_ha_survives_aggregate_n_minus_one(self):
        d,c=self.fixture();self.assertTrue(evaluate([d],c)['passed'])
    def test_surge_cannot_be_ignored(self):
        d,c=self.fixture();d['spec']['replicas']=4
        result=evaluate([d],c);self.assertFalse(result['passed']);self.assertTrue(any('N-1' in p for p in result['failures']))
    def test_unbounded_resource_is_rejected(self):
        d,c=self.fixture();del d['spec']['template']['spec']['containers'][0]['resources']['limits']['memory']
        with self.assertRaises(Refused):evaluate([d],c)
        with self.assertRaises(Refused):quantity('NaN','cpu')
    def test_package_selection_and_secret_rejection(self):
        d,c=self.fixture()
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'app.yaml';p.write_text(yaml.safe_dump(d));contract={'ownership_reviewed':True,'namespace':'fixture','files':['app.yaml'],'resource_allowlist':['Deployment/app']}
            self.assertEqual(len(render(tmp,contract)),1)
            d['spec']['template']['spec']['containers'][0]['env']=[{'name':'DB_PASSWORD','value':'fixture-only'}];p.write_text(yaml.safe_dump(d))
            with self.assertRaises(Refused):render(tmp,contract)
class OwnershipTests(unittest.TestCase):
    def test_two_states_cannot_own_same_namespace(self):
        with tempfile.TemporaryDirectory() as tmp:
            b={'verified':True,'cluster_uid':'uid','namespace':'customer','backends':{}}
            write_private(Path(tmp)/'a.json',b);write_private(Path(tmp)/'b.json',b)
            with self.assertRaises(Refused):validate_binding_registry(tmp)
    def test_local_state_split_preserves_original(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'source.tfstate'
            state={'version':4,'terraform_version':'1.15.7','serial':1,'lineage':'fixture-lineage','outputs':{},'resources':[]}
            for module in ['cluster_base','customer']:
                state['resources'].append({'module':'module.'+module,'mode':'managed','type':'terraform_data','name':'fixture','provider':'provider["terraform.io/builtin/terraform"]','instances':[{'schema_version':0,'attributes':{'id':module,'input':None,'output':None,'triggers_replace':None}}]})
            write_private(p,state);before=digest(p);out=split(p,Path(tmp)/'split')
            self.assertEqual(digest(p),before)
            for name in ['cluster','customer']:
                resources=json.loads((out/(name+'.tfstate')).read_text())['resources'];self.assertEqual(len(resources),1)
            self.assertFalse(json.loads((out/'remaining.tfstate').read_text())['resources'])
