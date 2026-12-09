"""Shared, fail-closed primitives for trusted runners. No work at import time."""
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
import tempfile

class Refused(ValueError):
    pass

def read(path):
    return json.loads(Path(path).read_text())

def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def write_private(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    fd, name = tempfile.mkstemp(dir=path.parent)
    try:
        with os.fdopen(fd, 'w') as stream:
            json.dump(data, stream, ensure_ascii=False, indent=2)
            stream.write('\n')
        os.replace(name, path)
    finally:
        if os.path.exists(name):
            os.unlink(name)

def identifier(value):
    if not isinstance(value, str) or not re.fullmatch(r'[a-z][a-z0-9-]{0,62}', value):
        raise Refused('Invalid deployment identifier')
    return value

def run(args, *, cwd=None, env=None, timeout=120, capture=True):
    result = subprocess.run([str(x) for x in args], cwd=cwd, env=env,
                            capture_output=capture, text=True, timeout=timeout)
    if result.returncode:
        # Tool output can contain secret values. Never embed it in public exceptions.
        raise Refused(f'{Path(str(args[0])).name} failed with exit {result.returncode}')
    return result.stdout if capture else ''

def clean_environment():
    env = {k: v for k, v in os.environ.items() if not k.startswith(('TF_', 'KUBE_', 'KUBECONFIG', 'VAULT_'))}
    env.update(TF_IN_AUTOMATION='1', TF_INPUT='0')
    return env

def tree_digest(root):
    root = Path(root)
    h = hashlib.sha256()
    for p in sorted(root.rglob('*')):
        rel = p.relative_to(root)
        if any(x in {'.git', '.terraform', '.private', '__pycache__', '.artifacts', 'node_modules'} for x in rel.parts):
            continue
        if p.is_symlink():
            raise Refused('Symlinks are not permitted in a runnable source tree')
        if p.is_file() and p.suffix != '.tfplan':
            h.update(str(rel).encode()); h.update(bytes.fromhex(digest(p)))
    return h.hexdigest()

def load_binding(path, deployment, stack):
    data = read(path)
    if data.get('deployment_id') != identifier(deployment):
        raise Refused('Binding deployment mismatch')
    for key in ['cluster_uid', 'context', 'kubeconfig', 'owner', 'namespace']:
        if not isinstance(data.get(key), str) or not data[key].strip():
            raise Refused('Missing verified binding: ' + key)
    if data.get('verified') is not True:
        raise Refused('Binding has not been verified')
    if stack == 'cluster' and data.get('cluster_owner') is not True:
        raise Refused('Only the registered cluster owner may plan cluster resources')
    backend = data.get('backends', {}).get(stack)
    if not backend:
        raise Refused('No backend for selected stack')
    for field in ['bucket', 'key', 'region', 'endpoint']:
        if not backend.get(field):
            raise Refused('Missing backend ' + field)
    if not backend['endpoint'].startswith('https://'):
        raise Refused('State endpoint must use HTTPS')
    keys = [b['key'] for b in data['backends'].values()]
    if len(keys) != len(set(keys)):
        raise Refused('Stack state keys must be distinct')
    if not Path(data['kubeconfig']).is_file():
        raise Refused('Explicit kubeconfig is absent')
    return data, backend

def verify_cluster(binding, executor=run):
    args = ['kubectl', '--kubeconfig', binding['kubeconfig'], '--context', binding['context'],
            '--request-timeout=15s', 'get', 'namespace', 'kube-system', '-o', 'jsonpath={.metadata.uid}']
    if executor(args).strip() != binding['cluster_uid']:
        raise Refused('Live cluster UID differs from the approved binding')

def plan_policy(plan):
    problems = []
    for change in plan.get('resource_changes', []):
        actions = change.get('change', {}).get('actions', [])
        if 'delete' in actions:
            problems.append('Destructive action requires a separate migration: ' + change['address'])
    if plan.get('deferred_changes'):
        problems.append('Deferred changes require a complete new plan')
    if plan.get('errored'):
        problems.append('Terraform plan is errored')
    return problems


def validate_binding_registry(directory):
    identities, states, owners, controllers = set(), set(), set(), set()
    for path in sorted(Path(directory).glob('*.json')):
        data = read(path)
        if data.get('verified') is not True:
            continue
        uid = data.get('cluster_uid')
        key = (uid, data.get('namespace'))
        if key in identities: raise Refused('Multiple deployment states would own the same cluster namespace')
        identities.add(key)
        for stack, backend in data.get('backends', {}).items():
            if stack == 'cluster' and not data.get('cluster_owner'): continue
            state = (backend.get('endpoint'), backend.get('bucket'), backend.get('key'))
            if state in states: raise Refused('Duplicate authoritative state ownership')
            states.add(state)
        if data.get('cluster_owner'):
            if uid in owners: raise Refused('A cluster has multiple cluster-stack owners')
            owners.add(uid)
        if data.get('argocd_controller_owner'):
            if uid in controllers: raise Refused('A cluster has multiple Argo controller owners')
            controllers.add(uid)
    return True
