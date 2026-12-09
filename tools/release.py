#!/usr/bin/env python3
"""Verify and prepare a per-deployment release overlay; never publishes or deploys."""
import argparse
import datetime
import json
from pathlib import Path
import re
import sys
import tempfile
from runtime import Refused, read, digest, write_private, run, identifier

IMAGE_FIELDS = {'api': 'api_image_tag', 'ui-shared': 'ui_shared_tag', 'ui-auth': 'ui_auth_tag',
                'ui-module-b': 'ui_module_b_tag', 'ui-module-a': 'ui_module_a_tag', 'ui-module-c': 'ui_module_c_tag',
                'integration': 'integration_image_tag', 'integration-ui': 'integration_ui_image_tag'}

def version(value):
    if not re.fullmatch(r'\d+\.\d+\.\d+', value):
        raise Refused('Bundle version must be an explicit numeric major.minor.patch')
    return tuple(int(x) for x in value.split('.'))

def validate_candidate(policy, bundle, mode, review_id=None, rollback=False):
    identifier(policy['deployment_id'])
    if policy.get('freeze'):
        raise Refused('Release changes are frozen; existing workload recovery is unaffected')
    if mode == 'manual' and not review_id:
        raise Refused('Manual release requires a review/change reference')
    if bundle.get('schema_version') != 1 or bundle.get('workload') not in policy['workloads']:
        raise Refused('Unsupported bundle schema/workload')
    wp = policy['workloads'][bundle['workload']]
    if mode == 'automatic' and wp.get('approval', 'manual') != 'automatic':
        raise Refused('This workload requires manual release approval')
    if mode not in {'automatic', 'manual'}:
        raise Refused('Unsupported release mode')
    if bundle['channel'] != wp['channel']:
        raise Refused('Image channel differs from this workload policy')
    if wp.get('freeze'):
        raise Refused('This workload is frozen')
    if rollback and (mode != 'manual' or not review_id):
        raise Refused('Rollback requires explicit manual review')
    v = version(bundle['version'])
    current = wp.get('current_version')
    if mode == 'automatic' and not current:
        raise Refused('Automatic selection requires the verified current version')
    if current and v < version(current) and not rollback:
        raise Refused('Downgrades require explicit rollback review')
    if not version(wp['minimum_version']) <= v < version(wp['maximum_version_exclusive']):
        raise Refused('Release is outside the allowed version interval')
    if not all(bundle.get('quality', {}).get(k) is True for k in ['tests_passed', 'scan_passed', 'compatibility_passed']):
        raise Refused('Signed bundle has failed or missing quality gates')
    if rollback and bundle.get('rollback_safe') is not True:
        raise Refused('Bundle does not attest rollback compatibility; database recovery is separate')
    images = bundle.get('images', {})
    if set(images) != set(wp['image_repositories']):
        raise Refused('Bundle must contain exactly the enabled workload images')
    for name, image in images.items():
        if image.get('repository') != wp['image_repositories'][name]:
            raise Refused('Unapproved image repository')
        if not re.fullmatch(r'sha256:[0-9a-f]{64}', image.get('digest', '')):
            raise Refused('Immutable sha256 image digest required')
        if not image.get('tag') or image['tag'] == 'latest':
            raise Refused('Auditable non-latest tag required alongside digest')
    return images

def prepare(policy_path, bundle_path, signature, trusted_key, destination, mode, review_id=None, rollback=False, trusted_root=None):
    if trusted_root is None:
        raise Refused('A protected local Sigstore trusted root is required')
    destination = Path(destination)
    if destination.exists():
        raise Refused('Release output already exists; use a new immutable release directory')
    # Verify and consume the same private snapshot, even if the input changes.
    with tempfile.TemporaryDirectory(prefix='platform-release-') as temp:
        temp = Path(temp)
        snapshots = {}
        for name, source in [('policy', policy_path), ('payload', bundle_path),
                             ('signature', signature), ('key', trusted_key), ('root', trusted_root)]:
            path = temp / name
            path.write_bytes(Path(source).read_bytes())
            path.chmod(0o600)
            snapshots[name] = path
        run(['cosign', 'verify-blob', '--key', str(snapshots['key']),
             '--bundle', str(snapshots['signature']), '--trusted-root', str(snapshots['root']),
             str(snapshots['payload'])], timeout=120)
        policy, bundle = read(snapshots['policy']), read(snapshots['payload'])
        images = validate_candidate(policy, bundle, mode, review_id, rollback)
        destination.mkdir(parents=True, mode=0o700)
        overlay = {'image_digests': {name: image['digest'] for name, image in images.items()}}
        for name, image in images.items():
            if name in IMAGE_FIELDS: overlay[IMAGE_FIELDS[name]] = image['tag']
        write_private(destination / 'release.tfvars.json', overlay)
        write_private(destination / 'record.json', {'schema_version': 1, 'deployment_id': policy['deployment_id'],
            'workload': bundle['workload'], 'bundle_sha256': digest(snapshots['payload']),
            'policy_sha256': digest(snapshots['policy']), 'signature_sha256': digest(snapshots['signature']),
            'trusted_key_sha256': digest(snapshots['key']), 'trusted_root_sha256': digest(snapshots['root']),
            'overlay_sha256': digest(destination / 'release.tfvars.json'), 'mode': mode, 'review_id': review_id,
            'rollback': rollback, 'created_at': datetime.datetime.now(datetime.timezone.utc).isoformat()})
        write_private(destination / 'bundle.json', bundle)
    return destination

def main():
    p = argparse.ArgumentParser(description=__doc__)
    for key in ['policy', 'bundle', 'signature', 'trusted-key', 'trusted-root', 'out']:
        p.add_argument('--' + key, required=True)
    p.add_argument('--mode', choices=['manual', 'automatic'], required=True)
    p.add_argument('--review-id'); p.add_argument('--rollback', action='store_true')
    a = p.parse_args()
    try:
        print(prepare(a.policy, a.bundle, a.signature, a.trusted_key, a.out, a.mode, a.review_id, a.rollback, a.trusted_root))
    except (Refused, KeyError, ValueError, OSError) as exc:
        print(str(exc) if isinstance(exc, Refused) else 'Invalid release input', file=sys.stderr)
        return 2
    return 0

if __name__ == '__main__': sys.exit(main())
