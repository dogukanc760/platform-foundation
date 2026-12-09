#!/usr/bin/env python3
"""Render one explicit application package selection. Never applies or changes live data."""
import argparse
from pathlib import Path
import json
import re
import sys
from string import Template
import yaml
from runtime import Refused, read, digest, write_private

def render(root, contract):
    root=Path(root).resolve();docs=[];seen=set()
    if contract.get('ownership_reviewed') is not True or not contract.get('namespace'):
        raise Refused('Explicit namespace and reviewed resource ownership required')
    if not contract.get('files'):raise Refused('Select explicit manifest files; directory-wide deployment is forbidden')
    allowed=set(contract['resource_allowlist'])
    for relative in contract['files']:
        path=(root/relative).resolve()
        if not path.is_relative_to(root) or path.is_symlink():raise Refused('Manifest path escapes package')
        text=path.read_text()
        if contract.get('variables'):
            text=Template(text).substitute(contract['variables'])
        for doc in yaml.safe_load_all(text):
            if not doc:continue
            kind=doc.get('kind');meta=doc.get('metadata',{});name=meta.get('name')
            if not isinstance(kind,str) or not isinstance(name,str):raise Refused('Resource kind/name required')
            if 'REQUIRED_SITE_' in json.dumps(doc):raise Refused('Unresolved site secret path')
            identity=kind+'/'+str(name)
            if kind in {'Secret','List'}:raise Refused('Raw Secret/List manifests are forbidden')
            if identity not in allowed or identity in seen:raise Refused('Unreviewed or duplicate resource: '+identity)
            seen.add(identity)
            if meta.get('namespace')!=contract['namespace']:
                raise Refused('Resource namespace must already match; no implicit namespace/PVC migration: '+identity)
            if kind in {'Job','CronJob'} and not contract.get('migration_review'):
                raise Refused('Jobs require an explicit data migration review')
            spec=doc.get('spec',{})
            if kind=='CronJob':spec=spec.get('jobTemplate',{}).get('spec',{})
            pod=spec if kind=='Pod' else spec.get('template',{}).get('spec',{})
            if (pod.get('hostNetwork') or pod.get('hostPID') or pod.get('hostIPC') or any('hostPath' in v for v in pod.get('volumes',[]))) and identity not in contract.get('reviewed_host_access',[]):
                raise Refused('Host access requires a scoped exception: '+identity)
            for c in pod.get('containers',[])+pod.get('initContainers',[]):
                image=c.get('image','');c['image']=contract.get('images',{}).get(image,image)
                if not re.fullmatch(r'[^@\s]+@sha256:[0-9a-f]{64}',c['image']):raise Refused('Every image must be digest-pinned: '+identity+'/'+c['name'])
                if c.get('securityContext',{}).get('privileged') and identity not in contract.get('reviewed_host_access',[]):raise Refused('Privileged container requires scoped exception')
                for e in c.get('env',[]):
                    if 'value' in e and re.search(r'PASSWORD|SECRET|TOKEN|API_KEY',e.get('name',''),re.I):raise Refused('Runtime credentials must use secretKeyRef')
                override=contract.get('resources',{}).get(identity+'/'+c['name'])
                if override:c['resources']=override
                for key in ['requests','limits']:
                    if not all(k in c.get('resources',{}).get(key,{}) for k in ['cpu','memory','ephemeral-storage']):raise Refused('Explicit resource bounds required: '+identity+'/'+c['name'])
            docs.append(doc)
    if seen!=allowed:raise Refused('Resource allowlist and selected manifests differ')
    return docs
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--package',required=True);p.add_argument('--contract',required=True);p.add_argument('--out',required=True);a=p.parse_args()
    try:
        docs=render(a.package,read(a.contract));out=Path(a.out)
        if out.exists():raise Refused('Use a new output directory')
        out.mkdir(parents=True,mode=0o700);manifest=out/'manifests.yaml';manifest.write_text(yaml.safe_dump_all(docs,sort_keys=False));manifest.chmod(0o600)
        write_private(out/'record.json',{'manifest_sha256':digest(manifest),'contract_sha256':digest(a.contract),'resources':len(docs),'applied':False})
        print('Explicit package rendered; no apply, prune or data migration executed.')
    except (Refused,KeyError,ValueError,OSError) as exc:
        print(str(exc) if isinstance(exc,Refused) else 'Invalid package input',file=sys.stderr);sys.exit(2)
