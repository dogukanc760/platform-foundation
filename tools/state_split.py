#!/usr/bin/env python3
"""Split a PRIVATE local state snapshot using Terraform CLI. Never pulls/pushes state.

Run only after stopping all writers and exporting the authoritative state. Preserve
the original snapshot; outputs retain sensitive data and must remain private.
"""
import argparse
from pathlib import Path
import shutil
import sys
from runtime import Refused, read, digest, write_private, run

def split(source, destination):
    source, destination = Path(source).resolve(), Path(destination).resolve()
    if destination.exists(): raise Refused('Output directory must not exist')
    original = read(source)
    if original.get('version') != 4 or not original.get('lineage'):
        raise Refused('Expected a Terraform v4 state snapshot with lineage')
    destination.mkdir(parents=True, mode=0o700)
    working = destination / 'remaining.tfstate'
    shutil.copyfile(source, working); working.chmod(0o600)
    before = digest(source)
    for name, module in [('cluster', 'cluster_base'), ('customer', 'customer')]:
        output = destination / (name + '.tfstate')
        run(['terraform', 'state', 'mv', '-state=' + str(working), '-state-out=' + str(output),
             'module.' + module, 'module.' + module], cwd=destination)
        output.chmod(0o600)
    if digest(source) != before: raise Refused('Original snapshot unexpectedly changed')
    # Credential resources must be transferred to external ownership deliberately,
    # not destroyed by turning secrets_mode=external in a state that still owns them.
    resources = read(destination / 'customer.tfstate').get('resources', [])
    secret_addresses = [r.get('module', '') + '.' + r['type'] + '.' + r['name']
                        for r in resources if r['type'] == 'kubernetes_secret']
    write_private(destination / 'migration-record.json', {'original_sha256': before,
        'original_lineage': original['lineage'], 'original_serial': original.get('serial'),
        'outputs': {name: digest(destination / name) for name in ['cluster.tfstate', 'customer.tfstate', 'remaining.tfstate']},
        'secret_ownership_review_required': secret_addresses, 'pushed': False})
    return destination

if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__); p.add_argument('--snapshot', required=True); p.add_argument('--out', required=True)
    a = p.parse_args()
    try: print(split(a.snapshot, a.out))
    except (Refused, KeyError, OSError, ValueError) as exc:
        print(str(exc) if isinstance(exc, Refused) else 'Invalid state input', file=sys.stderr); sys.exit(2)
