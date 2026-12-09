#!/usr/bin/env python3
"""Conservative resource admission calculation over rendered manifests. No cluster calls."""
import argparse
import json
import math
from pathlib import Path
import re
import sys
import yaml
from runtime import Refused, read, digest, write_private

def quantity(value, resource):
    value=str(value)
    if resource=='cpu':
        if not re.fullmatch(r'[0-9]+(?:\.[0-9]+)?m?',value): raise Refused('Invalid CPU quantity')
        return float(value[:-1])/1000 if value.endswith('m') else float(value)
    m=re.fullmatch(r'([0-9.]+)([KMGTPE]i?|[kMGTPE])?',value)
    if not m: raise Refused('Unsupported resource quantity')
    suffix=m[2] or ''; power='KMGTPE'.find(suffix[:1].upper())+1 if suffix else 0
    return float(m[1])*((1024 if suffix.endswith('i') else 1000)**power)

def evaluate(documents, contract):
    nodes=contract['nodes']
    if not nodes or len({n['name'] for n in nodes}) != len(nodes): raise Refused('Unique node capacities required')
    resources=['cpu','memory','ephemeral-storage']
    available={k:sum(quantity(n['allocatable'][k],k)-quantity(n.get('reserved',{}).get(k,0),k) for n in nodes) for k in resources}
    totals={k:0 for k in resources};records=[]
    hpa={d['spec']['scaleTargetRef']['name']:d['spec']['maxReplicas'] for d in documents if d and d.get('kind')=='HorizontalPodAutoscaler'}
    for d in documents:
        if not d or d.get('kind') not in {'Deployment','StatefulSet','DaemonSet','Job','CronJob','Pod'}:continue
        kind=d['kind'];spec=d['spec'];name=d['metadata']['name']
        if kind=='CronJob':spec=spec['jobTemplate']['spec']
        pod=spec if kind=='Pod' else spec['template']['spec']
        count=len(nodes) if kind=='DaemonSet' else max(int(spec.get('replicas',1)),hpa.get(name,0))
        if kind in {'Job','CronJob'}:count=int(contract.get('job_parallelism',{}).get(name,0))
        if count<1:raise Refused('Explicit bounded job concurrency required: '+name)
        surge=spec.get('strategy',{}).get('rollingUpdate',{}).get('maxSurge',0)
        if isinstance(surge,str) and surge.endswith('%'):surge=math.ceil(count*float(surge[:-1])/100)
        count+=int(surge)+int(contract.get('terminating_pods',{}).get(name,0))
        per={k:0 for k in resources};init={k:0 for k in resources}
        for container in pod.get('containers',[]):
            limits=container.get('resources',{}).get('limits',{});requests=container.get('resources',{}).get('requests',{})
            for key in resources:
                if key not in requests or key not in limits:raise Refused('Explicit request and limit required: '+name+'/'+container['name']+'/'+key)
                request=quantity(requests[key],key)
                if request<=0 or request>quantity(limits[key],key):raise Refused('Invalid request/limit: '+name)
                per[key]+=request
        for container in pod.get('initContainers',[]):
            if container.get('restartPolicy')=='Always':raise Refused('Native sidecar init containers need a separate capacity model')
            for key in resources:
                request=container.get('resources',{}).get('requests',{}).get(key)
                if request is None:raise Refused('Init-container requests required: '+name)
                init[key]=max(init[key],quantity(request,key))
        demand={k:max(per[k],init[k])*count for k in resources}
        for k in resources:totals[k]+=demand[k]
        records.append({'name':name,'kind':kind,'conservative_pod_count':count,'requests':demand})
    failures=[]
    if not records:raise Refused('No workload manifests supplied')
    for k in resources:
        if totals[k]>available[k]:failures.append('Insufficient '+k+' in steady/rollout budget')
    if contract.get('topology')=='ha':
        if len(nodes)<3 or len({n['failure_domain'] for n in nodes})<3:failures.append('HA control plane requires three independent failure domains')
        for node in nodes:
            for k in resources:
                remaining=available[k]-quantity(node['allocatable'][k],k)+quantity(node.get('reserved',{}).get(k,0),k)
                if totals[k]>remaining:failures.append('N-1 insufficient '+k+' after '+node['name'])
    return {'passed':not failures,'failures':failures,'requests':totals,'available':available,'workloads':records,
            'scope':'Conservative aggregate admission only; storage, placement, real load and failure recovery still require live acceptance.'}
if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--manifests',required=True);p.add_argument('--capacity',required=True);p.add_argument('--out',required=True);a=p.parse_args()
    try:
        result=evaluate(list(yaml.safe_load_all(Path(a.manifests).read_text())),read(a.capacity))
        result.update(manifests_sha256=digest(a.manifests),capacity_sha256=digest(a.capacity));write_private(a.out,result)
        print('PASS' if result['passed'] else 'FAIL');sys.exit(0 if result['passed'] else 1)
    except (Refused,KeyError,ValueError,OSError) as exc:
        print(str(exc) if isinstance(exc,Refused) else 'Invalid capacity input',file=sys.stderr);sys.exit(2)
