import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import yaml
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from management import compile_values, fetch_charts
from runtime import Refused
from jobs import compile_jobs
class ManagementTests(unittest.TestCase):
    def test_incomplete_ha_and_mutable_runner_refused(self):
        site=json.loads((ROOT/'management/site.example.json').read_text())
        site['failure_domains']=1
        with self.assertRaises(Refused):compile_values(site)
        site['ha']=False;site['runner_image']='registry.test/runner:latest'
        with self.assertRaises(Refused):compile_values(site)
    def test_server_workflow_cannot_be_overridden(self):
        site=json.loads((ROOT/'management/site.example.json').read_text())
        values,repos=compile_values(site)
        self.assertFalse(repos['repos'][0]['allow_custom_workflows'])
        self.assertEqual(repos['repos'][0]['allowed_overrides'],[])
        self.assertIn('approved',repos['repos'][0]['plan_requirements'])
        self.assertFalse(values['atlantis']['allowForkPRs'])
        self.assertEqual(values['atlantis']['replicaCount'],1)
    def test_chart_values_really_render(self):
        lock=json.loads((ROOT/'management/charts.lock.json').read_text())
        cache=Path(os.environ.get('PLATFORM_CHART_CACHE', str(Path.home()/'.cache/platform-foundation/chart-cache')))
        if not all((cache/(n+'-'+v['version']+'.tgz')).exists() for n,v in lock.items()):
            self.skipTest('Verified chart cache is required for offline management render')
        values,_=compile_values(json.loads((ROOT/'management/site.example.json').read_text()))
        with tempfile.TemporaryDirectory() as d:
            for name, value in values.items():
                with self.subTest(chart=name):
                    p=Path(d)/(name+'.yaml');p.write_text(yaml.safe_dump(value))
                    result=subprocess.run(['helm','template',name,str(cache/(name+'-'+lock[name]['version']+'.tgz')),'-f',str(p)],capture_output=True,text=True,timeout=30)
                    self.assertEqual(result.returncode,0,result.stderr)
                    docs=list(yaml.safe_load_all(result.stdout));self.assertTrue(docs)
                    if name=='atlantis':
                        self.assertIn('/run/platform/targets',result.stdout)
                        self.assertIn('/opt/platform/bin/atlantis-entry plan',result.stdout)
                        self.assertIn('@sha256:',result.stdout)
                    if name=='vault':
                        self.assertIn('tls_cert_file',result.stdout)
                        self.assertIn('replicas: 3',result.stdout)
    def test_job_arguments_and_revision_are_fixed(self):
        s=dict(deployment_id='fixture',git_revision='a'*40,project_id=1,inventory_id=2,repository_id=3,environment_id=4,inventory_prefix='fixture')
        for job in compile_jobs(s):
            self.assertFalse(job['allow_override_args_in_task']);self.assertFalse(job['autorun'])
            self.assertEqual(job['git_branch'],'a'*40)
        s['git_revision']='main'
        with self.assertRaises(Refused):compile_jobs(s)
