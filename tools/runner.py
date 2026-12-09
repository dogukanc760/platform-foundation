#!/usr/bin/env python3
"""Single-target plan/apply with pinned identity, backend locking and saved-plan integrity.

Install this runner in the trusted runner image. Never execute a PR's copy with
production credentials. Target bindings and secret inputs live outside the checkout.
"""
import argparse
from pathlib import Path
import hashlib
import json
import os
import sys
from runtime import Refused, read, digest, write_private, run, clean_environment, tree_digest, load_binding, verify_cluster, plan_policy, validate_binding_registry

def prepare(root, binding_path, deployment, stack, run_dir, inputs):
    root, run_dir = Path(root).resolve(), Path(run_dir).resolve()
    if run_dir.is_relative_to(root):
        raise Refused('Runtime state and plans must be outside the source checkout')
    validate_binding_registry(Path(binding_path).parent)
    binding, backend = load_binding(binding_path, deployment, stack)
    if stack == 'customer' and not binding.get('health_deployments'):
        raise Refused('Customer rollout requires explicit health deployment targets')
    verify_cluster(binding)
    run_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
    run_dir.chmod(0o700)
    config = {'bucket': backend['bucket'], 'key': backend['key'], 'region': backend['region'],
              'endpoints': {'s3': backend['endpoint']}, 'encrypt': True, 'use_lockfile': True,
              'use_path_style': backend.get('path_style', True),
              'skip_credentials_validation': backend.get('s3_compatible', False),
              'skip_region_validation': backend.get('s3_compatible', False),
              'skip_requesting_account_id': backend.get('s3_compatible', False)}
    # backend-config JSON is not a tfvars file; Terraform accepts JSON backend attributes.
    write_private(run_dir / 'backend.json', config)
    values = read(inputs)
    if stack == 'customer' and bool(values.get('argocd_install')) != bool(binding.get('argocd_controller_owner')):
        raise Refused('Argo controller ownership differs from the trusted binding')
    if stack != 'management' and values.get('secrets_mode') != 'external':
        raise Refused('Trusted managed runs require external secret delivery')
    forbidden = {'kubeconfig_path', 'kubeconfig_context', 'execution_binding'} & values.keys()
    if forbidden:
        raise Refused('Identity settings must come only from the trusted binding')
    values.update(kubeconfig_path=binding['kubeconfig'], kubeconfig_context=binding['context'],
                  execution_binding={'deployment_id': deployment, 'cluster_uid': binding['cluster_uid'], 'state_id': backend['key']})
    if stack == 'customer':
        if binding.get('cluster_prerequisites_verified') is not True:
            raise Refused('Cluster prerequisites have not been verified')
        values['cluster_ready'] = True
    write_private(run_dir / 'inputs.tfvars.json', values)
    env = clean_environment()
    env['TF_DATA_DIR'] = str(run_dir / 'terraform-data')
    # Optional Vault auth is supplied by the trusted runner, not checked-in tfvars.
    if os.environ.get('VAULT_TOKEN'):
        env['VAULT_TOKEN'] = os.environ['VAULT_TOKEN']
    cwd = root / 'infra/stacks' / stack
    if not cwd.is_dir():
        raise Refused('Unknown Terraform stack')
    if list(cwd.glob('*.auto.tfvars*')) or (cwd / 'terraform.tfvars').exists():
        raise Refused('Ambient variable files are forbidden')
    return root, run_dir, binding, cwd, env

def plan(root, binding_path, deployment, stack, run_dir, inputs):
    root, directory, binding, cwd, env = prepare(root, binding_path, deployment, stack, run_dir, inputs)
    if (directory / 'plan.tfplan').exists():
        raise Refused('Use a new run directory; existing plans are immutable')
    run(['terraform', 'init', '-input=false', '-reconfigure', '-lockfile=readonly',
         '-backend-config=' + str(directory / 'backend.json')], cwd=cwd, env=env, timeout=300)
    run(['terraform', 'plan', '-input=false', '-lock=true', '-lock-timeout=120s',
         '-var-file=' + str(directory / 'inputs.tfvars.json'), '-out=' + str(directory / 'plan.tfplan')], cwd=cwd, env=env, timeout=1800)
    (directory / 'plan.tfplan').chmod(0o600)
    result = json.loads(run(['terraform', 'show', '-json', str(directory / 'plan.tfplan')], cwd=cwd, env=env))
    problems = plan_policy(result)
    summary = [{'address': c['address'], 'actions': c['change']['actions']} for c in result.get('resource_changes', [])]
    meta = {'deployment': deployment, 'stack': stack, 'source_sha256': tree_digest(root),
            'binding_sha256': digest(binding_path), 'input_source_sha256': digest(inputs),
            'inputs_sha256': digest(directory / 'inputs.tfvars.json'), 'backend_sha256': digest(directory / 'backend.json'),
            'plan_sha256': digest(directory / 'plan.tfplan'), 'allowed': not problems, 'problems': problems, 'changes': summary}
    write_private(directory / 'plan-record.json', meta)
    return meta

def check_saved_plan(root, directory, binding_path, approved_sha):
    meta = read(directory / 'plan-record.json')
    if not meta['allowed'] or meta['plan_sha256'] != approved_sha:
        raise Refused('The exact allowed plan digest must be approved')
    comparisons = [(meta['source_sha256'], tree_digest(root)), (meta['binding_sha256'], digest(binding_path)),
                   (meta['plan_sha256'], digest(directory / 'plan.tfplan')),
                   (meta['inputs_sha256'], digest(directory / 'inputs.tfvars.json')),
                   (meta['backend_sha256'], digest(directory / 'backend.json'))]
    if any(a != b for a, b in comparisons):
        raise Refused('Source, identity, inputs, backend or saved plan changed after review')
    if (directory / 'applied.json').exists():
        raise Refused('Plan already applied')
    return meta

def apply(root, directory, binding_path, approved_sha):
    root, directory = Path(root).resolve(), Path(directory).resolve()
    meta = check_saved_plan(root, directory, binding_path, approved_sha)
    binding, _ = load_binding(binding_path, meta['deployment'], meta['stack'])
    validate_binding_registry(Path(binding_path).parent)
    verify_cluster(binding)
    env = clean_environment(); env['TF_DATA_DIR'] = str(directory / 'terraform-data')
    if os.environ.get('VAULT_TOKEN'): env['VAULT_TOKEN'] = os.environ['VAULT_TOKEN']
    cwd = root / 'infra/stacks' / meta['stack']
    run(['terraform', 'apply', '-input=false', '-lock=true', '-lock-timeout=120s', str(directory / 'plan.tfplan')], cwd=cwd, env=env, timeout=1800)
    write_private(directory / 'applied.json', {'plan_sha256': approved_sha, 'deployment': meta['deployment'], 'health_verified': False})
    # Health failures surface as failures; do not silently roll back databases or scale to zero.
    for deployment in binding.get('health_deployments', []):
        run(['kubectl', '--kubeconfig', binding['kubeconfig'], '--context', binding['context'],
             '-n', binding['namespace'], 'rollout', 'status', 'deployment/' + deployment, '--timeout=300s'], timeout=320)
    write_private(directory / 'applied.json', {'plan_sha256': approved_sha, 'deployment': meta['deployment'], 'health_verified': bool(binding.get('health_deployments'))})

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('action', choices=['plan', 'apply']); p.add_argument('--root', required=True)
    p.add_argument('--binding', required=True); p.add_argument('--run-dir', required=True)
    p.add_argument('--deployment'); p.add_argument('--stack', choices=['cluster', 'customer', 'management'])
    p.add_argument('--inputs'); p.add_argument('--approve-plan-sha256')
    a = p.parse_args()
    try:
        if a.action == 'plan':
            if not all([a.deployment, a.stack, a.inputs]): raise Refused('plan needs deployment, stack and inputs')
            print(json.dumps(plan(a.root, a.binding, a.deployment, a.stack, a.run_dir, a.inputs), indent=2))
        else:
            if not a.approve_plan_sha256: raise Refused('Exact plan digest approval is required')
            apply(a.root, a.run_dir, a.binding, a.approve_plan_sha256)
            print('Saved plan applied; inspect the private execution record.')
    except (Refused, KeyError, OSError, ValueError) as exc:
        print(str(exc) if isinstance(exc, Refused) else 'Invalid or missing private runtime input', file=sys.stderr)
        return 2
    return 0

if __name__ == '__main__':
    sys.exit(main())
