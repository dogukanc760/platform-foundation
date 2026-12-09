#!/usr/bin/env python3
"""Offline customer contract validation. Never invokes Terraform, kubectl or SSH."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SENSITIVE = re.compile(r'password|jwt_|cookie_secret|token|webhook|^db_(host|name|schema|user)$', re.I)

class ContractError(ValueError):
    pass

def read_json(path):
    return json.loads(path.read_text())

def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def strip_comments(text):
    lines = []
    for line in text.splitlines():
        quoted = escaped = False
        cut = len(line)
        for i, char in enumerate(line):
            if escaped:
                escaped = False
                continue
            if char == '\\' and quoted:
                escaped = True
                continue
            if char == '"':
                quoted = not quoted
            if not quoted and (char == '#' or line[i:i + 2] == '//'):
                cut = i
                break
        lines.append(line[:cut])
    return '\n'.join(lines)

def literal_tfvars(path):
    """Deliberately rejects expressions/objects; supported customer inputs are literals.

    Fail closed instead of pretending to be a complete HCL evaluator.
    """
    text = strip_comments(path.read_text())
    pattern = r'\s*([A-Za-z_]\w*)\s*=\s*("(?:[^"\\]|\\.)*"|\[(?:[^\]]*)\]|true|false|null|-?\d+(?:\.\d+)?)\s*'
    values = {}
    offset = 0
    while offset < len(text):
        if not text[offset:].strip():
            break
        match = re.match(pattern, text[offset:])
        if not match:
            raise ContractError(f'{path.name}: unsupported HCL input; use Terraform evaluation before importing')
        key, value = match.groups()
        if key in values:
            raise ContractError(f'{path.name}: duplicate key {key}')
        try:
            values[key] = json.loads(re.sub(r',\s*\]', ']', value))
        except ValueError as exc:
            raise ContractError(f'{path.name}: invalid literal for {key}') from exc
        strings = values[key] if isinstance(values[key], list) else [values[key]]
        if any(isinstance(item, str) and ('${' in item or '%{' in item) for item in strings):
            raise ContractError(f'{path.name}: HCL templates require Terraform evaluation: {key}')
        offset += match.end()
    return values

def safe_path(root, relative):
    if not isinstance(relative, str) or not relative or Path(relative).is_absolute():
        raise ContractError('Expected a repository-relative path')
    target = (root / relative).resolve()
    if not target.is_relative_to(root.resolve()):
        raise ContractError('Path escapes the repository')
    return target

def check_record(record, root=ROOT):
    errors = []
    name = record.get('deployment_id', '')
    if record.get('schema_version') != 1 or not re.fullmatch(r'[a-z][a-z0-9-]*', name):
        return ['Invalid schema version or deployment_id']
    try:
        config = safe_path(root, record['tfvars'])
        values = literal_tfvars(config)
        baseline = read_json(safe_path(root, record['baseline']))
        declared = set(re.findall(r'variable "([^"]+)"', (root / 'infra/variables.tf').read_text()))
        for key in values:
            if key not in declared:
                errors.append(f'Undeclared Terraform field: {key}')
            if SENSITIVE.search(key):
                errors.append(f'Private field in public tfvars: {key}')
        if values != baseline['explicit']:
            changed = sorted(k for k in values.keys() | baseline['explicit'].keys()
                             if values.get(k, '__MISSING__') != baseline['explicit'].get(k, '__MISSING__'))
            errors.append('Customer baseline changed; review and update baseline explicitly: ' + ', '.join(changed))
        if values.get('customer_name') != record['customer_id']:
            errors.append('customer_id does not match tfvars')
        if values.get('environment') != record['environment']:
            errors.append('environment does not match tfvars')
        if record['environment'] not in {'dev', 'staging', 'preprod', 'prod'}:
            errors.append('Unsupported environment')
        topology = record['topology']
        if any(type(topology[key]) is not bool for key in ['live_verified', 'ha_verified']):
            errors.append('Topology evidence flags must be booleans')
        kind = topology['class']
        if kind not in {'unknown', 'single-node', 'multi-node'}:
            errors.append('Unsupported topology class')
        if kind == 'single-node' and topology.get('declared_control_planes') not in {None, 1}:
            errors.append('Single-node topology has incompatible control-plane count')
        if topology['ha_verified'] and (not topology['live_verified'] or kind != 'multi-node'
                                       or not topology.get('evidence_ref')):
            errors.append('HA requires live multi-node evidence')
        expected_workloads = set()
        if baseline['effective']['platform_enabled']:
            expected_workloads.add('platform')
        if baseline['effective']['enable_integration']:
            expected_workloads.add('integration')
        if set(record['workloads']) != expected_workloads:
            errors.append('Workload set differs from imported customer config')
        if record['workloads'] != baseline['workloads']:
            errors.append('Release policy changed; controller transition and baseline review required')
        for workload, policy in record['workloads'].items():
            if any(type(policy[key]) is not bool for key in ['self_heal', 'prune']):
                errors.append(f'{workload}: policy flags must be booleans')
            if policy['channel'] not in {'test', 'standard'}:
                errors.append(f'{workload}: unknown image channel')
            if policy['controller'] not in {'terraform-helm', 'flux-cronjob', 'argocd'}:
                errors.append(f'{workload}: unsupported owner')
            if policy['sync'] not in {'manual', 'automatic'}:
                errors.append(f'{workload}: unsupported sync policy')
            if policy['controller'] != 'argocd' and (policy['self_heal'] or policy['prune']):
                errors.append(f'{workload}: Argo-only policy on another controller')
        if record['capacity_profile_version'] != 'example-v1':
            errors.append('Profile version change requires an explicit migration')
    except (KeyError, TypeError, ValueError, OSError) as exc:
        # Do not print input values or credential payloads in errors.
        errors.append(f'Invalid contract or missing file: {type(exc).__name__}')
    return errors

def readiness(record):
    """This is an inventory gate, NOT a live authorization or deployment executor."""
    errors = []
    binding = record.get('binding', {})
    for key in ['cluster_uid', 'kubeconfig_context', 'state_id', 'backend_config_ref', 'owner']:
        if not binding.get(key):
            errors.append(f'Unverified target: {key}')
    if not record.get('topology', {}).get('live_verified'):
        errors.append('Live topology has not been verified')
    for item in record.get('migration_blockers', []):
        errors.append(item)
    return errors

def validate_all(root=ROOT):
    records = [read_json(p) for p in sorted((root / 'catalog/deployments').glob('*.json'))]
    errors = []
    ids, states = set(), {}
    for record in records:
        name = record.get('deployment_id', '<missing>')
        if name in ids:
            errors.append(f'{name}: duplicate deployment_id')
        ids.add(name)
        errors.extend(f'{name}: {message}' for message in check_record(record, root))
        state = record.get('binding', {}).get('state_id')
        if state:
            if state in states:
                errors.append(f'{name}: state identity already belongs to {states[state]}')
            states[state] = name
    configs = {p.stem for p in (root / 'infra/customers').glob('*.tfvars') if not p.name.startswith('_')}
    if ids != configs:
        errors.append('Catalog coverage differs from customer tfvars files')
    source_lock = read_json(root / 'catalog/profile-lock.json')
    for rel, digest in source_lock['sha256'].items():
        if sha(safe_path(root, rel)) != digest:
            errors.append(f'Default/profile contract changed: {rel}; review every customer')
    return records, errors

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['validate', 'inventory', 'preflight'])
    parser.add_argument('--deployment')
    args = parser.parse_args()
    records, errors = validate_all()
    if errors:
        print(json.dumps({'valid': False, 'errors': errors}, ensure_ascii=False, indent=2))
        return 1
    if args.command == 'validate':
        print(json.dumps({'valid': True, 'deployments': len(records), 'live_readiness': 'not evaluated'}))
        return 0
    selected = [r for r in records if not args.deployment or r['deployment_id'] == args.deployment]
    if not selected:
        parser.error('Unknown deployment')
    if args.command == 'preflight':
        if not args.deployment:
            parser.error('preflight requires exactly one --deployment')
        blockers = readiness(selected[0])
        print(json.dumps({'deployment': args.deployment, 'ready_for_pilot': not blockers,
                          'blockers': blockers, 'executed': False}, ensure_ascii=False, indent=2))
        return 2 if blockers else 0
    print(json.dumps([{'deployment': r['deployment_id'], 'customer': r['customer_id'],
                      'topology': r['topology'], 'workloads': r['workloads']}
                     for r in selected], ensure_ascii=False, indent=2))
    return 0

if __name__ == '__main__':
    sys.exit(main())
