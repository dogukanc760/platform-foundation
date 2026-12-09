#!/usr/bin/env python3
"""Prepare fixed Semaphore templates for a verified customer project; no API calls."""
import argparse
import json
from pathlib import Path
import re
import sys
from runtime import Refused, read, write_private, identifier
PLAYBOOKS = {'verify':'verify.yml', 'bootstrap':'site.yml', 'maintenance':'maintenance.yml',
             'backup':'backup.yml', 'velero':'velero.yml', 'upgrade':'upgrade.yml'}
def compile_jobs(site):
    deployment = identifier(site['deployment_id'])
    if not re.fullmatch(r'[0-9a-f]{40}', site.get('git_revision','')):
        raise Refused('Immutable reviewed Git revision required')
    for key in ['project_id','inventory_id','repository_id','environment_id']:
        if type(site.get(key)) is not int or site[key] <= 0: raise Refused('Explicit Semaphore object ID required: '+key)
    if not re.fullmatch(r'[a-zA-Z0-9_-]+',site.get('inventory_prefix','')):
        raise Refused('Explicit inventory group prefix required')
    return [{**{k:site[k] for k in ['project_id','inventory_id','repository_id','environment_id']},
        'name':deployment+'--'+name, 'app':'ansible', 'playbook':'ansible/'+playbook,
        'git_branch':site['git_revision'], 'arguments':'[]', 'allow_override_args_in_task':False,
        'limit':site['inventory_prefix']+'_cp:'+site['inventory_prefix']+'_workers',
        'autorun':False, 'survey_vars':[], 'description':'Reviewed target-scoped operation; credentials and change evidence come from the protected environment.'}
        for name,playbook in PLAYBOOKS.items()]
if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--site',required=True);p.add_argument('--out',required=True);a=p.parse_args()
    try:
        out=Path(a.out)
        if out.exists():raise Refused('Use a new output directory')
        jobs=compile_jobs(read(a.site));out.mkdir(parents=True,mode=0o700)
        for job in jobs:write_private(out/(job['name']+'.json'),job)
        print('Prepared fixed Semaphore API/CLI template inputs; nothing executed.')
    except (Refused,KeyError,ValueError,OSError) as exc:
        print(str(exc) if isinstance(exc,Refused) else 'Invalid job input',file=sys.stderr);sys.exit(2)
