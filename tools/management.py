#!/usr/bin/env python3
"""Compile pinned Rancher/Atlantis/Vault/ESO/Semaphore Helm inputs from site data."""
import argparse
from pathlib import Path
import json
import re
import sys
import urllib.request
import hashlib
import yaml
from runtime import Refused, read, write_private

ROOT = Path(__file__).resolve().parents[1]
NAMESPACES = {'rancher': 'cattle-system', 'atlantis': 'atlantis', 'vault': 'vault',
              'external-secrets': 'external-secrets', 'semaphore': 'semaphore'}

def compile_values(site):
    for k in ['domain', 'ingress_class', 'storage_class', 'git_repository', 'semaphore_db_host', 'semaphore_db_name', 'runner_image', 'certificate_issuer']:
        if not isinstance(site.get(k), str) or not site[k]: raise Refused('Missing management site field: ' + k)
    if not re.fullmatch(r'[a-z0-9.-]+', site['domain']) or site['domain'].startswith('.'):
        raise Refused('Invalid management domain')
    if not re.fullmatch(r'[a-zA-Z0-9./:_-]+@sha256:[0-9a-f]{64}', site['runner_image']):
        raise Refused('Trusted Atlantis runner image must be pinned by digest')
    if not re.fullmatch(r'[a-zA-Z0-9.-]+/[a-zA-Z0-9_.-]+/[a-zA-Z0-9_.-]+', site['git_repository']):
        raise Refused('Git repository must be exact host/owner/repository; wildcards forbidden')
    ha = site.get('ha') is True
    if ha and site.get('failure_domains', 0) < 3:
        raise Refused('Management HA needs at least three independent failure domains')
    host = lambda name: name + '.' + site['domain']
    ingress = lambda name: {'enabled': True, 'ingressClassName': site['ingress_class'],
        'host': host(name), 'path': '/', 'pathType': 'Prefix',
        'tls': [{'secretName': name + '-tls', 'hosts': [host(name)]}],
        'annotations': {'cert-manager.io/cluster-issuer': site['certificate_issuer']}}
    trusted_workflow = {'plan': {'steps': [{'run': '/opt/platform/bin/atlantis-entry plan'}]},
                        'apply': {'steps': [{'run': '/opt/platform/bin/atlantis-entry apply'}]}}
    repo_config = {'repos': [{'id': '^' + re.escape(site['git_repository']) + '$',
        'plan_requirements': ['approved', 'undiverged'], 'apply_requirements': ['approved', 'mergeable', 'undiverged'],
        'workflow': 'trusted', 'allowed_overrides': [], 'allow_custom_workflows': False}],
        'workflows': {'trusted': trusted_workflow}}
    # Helm concatenates repository:tag; tag containing a digest is a valid image reference.
    image_repo, image_digest = site['runner_image'].split('@', 1)
    values = {
        'rancher': {'hostname': host('rancher'), 'replicas': 3 if ha else 1, 'antiAffinity': 'required' if ha else 'preferred',
            'privateCA': site.get('private_ca', True), 'ingress': {'ingressClassName': site['ingress_class'],
            'tls': {'source': 'secret', 'secretName': 'tls-rancher-ingress'}},
            'resources': {'requests': {'cpu': '250m', 'memory': '512Mi'}, 'limits': {'cpu': '2', 'memory': '2Gi'}}},
        'atlantis': {'orgAllowlist': site['git_repository'], 'github': {'user': site.get('git_bot_user', 'platform-bot')},
            'vcsSecretName': 'atlantis-vcs', 'allowForkPRs': False, 'allowDraftPRs': False,
            'serviceAccount': {'create': True, 'mount': False},
            'environment': {'SSL_CERT_FILE': '/run/platform/ca/ca.pem', 'AWS_CA_BUNDLE': '/run/platform/ca/ca.pem', 'GIT_SSL_CAINFO': '/run/platform/ca/ca.pem'},
            'environmentSecrets': [{'name': key, 'secretKeyRef': {'name': 'platform-state-access', 'key': key}} for key in ['AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY']],
            'replicaCount': 1, 'repoConfig': yaml.safe_dump(repo_config, sort_keys=False),
            'image': {'repository': image_repo, 'tag': 'pinned@' + image_digest},
            'ingress': ingress('atlantis'), 'volumeClaim': {'enabled': True, 'dataStorage': '20Gi', 'storageClassName': site['storage_class']},
            'extraVolumes': [{'name': 'targets', 'secret': {'secretName': 'platform-target-bindings'}},
                             {'name': 'inputs', 'secret': {'secretName': 'platform-target-inputs'}},
                             {'name': 'kubeconfigs', 'secret': {'secretName': 'platform-kubeconfigs'}},
                             {'name': 'ca', 'configMap': {'name': 'platform-ca-bundle'}}],
            'extraVolumeMounts': [{'name': 'targets', 'mountPath': '/run/platform/targets', 'readOnly': True},
                                  {'name': 'inputs', 'mountPath': '/run/platform/inputs', 'readOnly': True},
                                  {'name': 'kubeconfigs', 'mountPath': '/run/platform/kubeconfigs', 'readOnly': True},
                                  {'name': 'ca', 'mountPath': '/run/platform/ca', 'readOnly': True}],
            'resources': {'requests': {'cpu': '200m', 'memory': '512Mi'}, 'limits': {'cpu': '2', 'memory': '2Gi'}}},
        'external-secrets': {'installCRDs': True, 'replicaCount': 2 if ha else 1,
            'webhook': {'replicaCount': 2 if ha else 1}, 'certController': {'replicaCount': 2 if ha else 1}},
        'semaphore': {'replicaCount': 1,
            'extraVolumes': [{'name': 'ca', 'configMap': {'name': 'platform-ca-bundle'}}],
            'extraVolumeMounts': [{'name': 'ca', 'mountPath': '/run/platform/ca', 'readOnly': True}], 'database': {'type': 'postgres', 'host': site['semaphore_db_host'],
            'port': 5432, 'name': site['semaphore_db_name'], 'existingSecret': 'semaphore-db',
            'options': {'sslmode': 'verify-full', 'sslrootcert': '/run/platform/ca/ca.pem'}}, 'secrets': {'existingSecret': 'semaphore-crypto'},
            'admin': {'create': True, 'existingSecret': 'semaphore-admin'}, 'postgresql': {'enabled': False},
            'persistence': {'enabled': True, 'size': '10Gi', 'storageClass': site['storage_class']},
            'ingress': {'enabled': True, 'className': site['ingress_class'],
                'hosts': [{'host': host('semaphore'), 'paths': [{'path': '/', 'pathType': 'Prefix'}]}],
                'tls': [{'secretName': 'semaphore-tls', 'hosts': [host('semaphore')]}],
                'annotations': {'cert-manager.io/cluster-issuer': site['certificate_issuer']}},
            'resources': {'requests': {'cpu': '100m', 'memory': '256Mi'}, 'limits': {'cpu': '1', 'memory': '1Gi'}}}}
    tls = 'listener "tcp" {\n address = "[::]:8200"\n cluster_address = "[::]:8201"\n tls_cert_file = "/vault/userconfig/vault-tls/tls.crt"\n tls_key_file = "/vault/userconfig/vault-tls/tls.key"\n}\n'
    raft = 'ui = true\ndisable_mlock = true\n' + tls + 'storage "raft" {\n path = "/vault/data"\n'
    if ha:
        for n in range(3):
            raft += f' retry_join {{ leader_api_addr = "https://vault-{n}.vault-internal:8200" leader_ca_cert_file = "/vault/userconfig/vault-tls/ca.crt" }}\n'
    raft += '}\nservice_registration "kubernetes" {}\n'
    values['vault'] = {'global': {'tlsDisable': False}, 'injector': {'enabled': False},
        'server': {'standalone': {'enabled': not ha, 'config': raft},
            'ha': {'enabled': ha, 'replicas': 3, 'raft': {'enabled': True, 'setNodeId': True, 'config': raft}},
            'dataStorage': {'enabled': True, 'size': '10Gi', 'storageClass': site['storage_class']},
            'auditStorage': {'enabled': True, 'size': '10Gi', 'storageClass': site['storage_class']},
            'extraVolumes': [{'type': 'secret', 'name': 'vault-tls'}],
            'extraEnvironmentVars': {'VAULT_CACERT': '/vault/userconfig/vault-tls/ca.crt'},
            'affinity': '' if not ha else None,
            'resources': {'requests': {'cpu': '200m', 'memory': '256Mi'}, 'limits': {'cpu': '1', 'memory': '1Gi'}}}}
    if ha: values['vault']['server'].pop('affinity')
    return values, repo_config

def fetch_charts(lock, directory):
    directory = Path(directory); directory.mkdir(parents=True, exist_ok=True)
    result = {}
    for name, item in lock.items():
        target = directory / (name + '-' + item['version'] + '.tgz')
        data = target.read_bytes() if target.exists() else urllib.request.urlopen(item['url'], timeout=60).read()
        if hashlib.sha256(data).hexdigest() != item['sha256']: raise Refused('Chart checksum mismatch: ' + name)
        if not target.exists(): target.write_bytes(data)
        result[name] = str(target.resolve())
    return result

if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__); p.add_argument('--site', required=True); p.add_argument('--out', required=True)
    p.add_argument('--chart-cache', required=True)
    a = p.parse_args()
    try:
        site = read(a.site); values, repos = compile_values(site)
        lock = read(ROOT / 'management/charts.lock.json'); archives = fetch_charts(lock, a.chart_cache)
        out = Path(a.out)
        if out.exists(): raise Refused('Use a new output directory')
        out.mkdir(parents=True, mode=0o700)
        for name, value in values.items(): (out / (name + '-values.yaml')).write_text(yaml.safe_dump(value, sort_keys=False))
        write_private(out / 'management.tfvars.json', {'chart_archives': archives,
            'chart_sha256': {n: v['sha256'] for n, v in lock.items()}, 'chart_values': values,
            'certificate_issuer': site['certificate_issuer'], 'management_domain': site['domain']})
        (out / 'atlantis-repos.yaml').write_text(yaml.safe_dump(repos, sort_keys=False))
        print('Management inputs compiled; charts checksum-verified; nothing installed.')
    except (Refused, KeyError, ValueError, OSError) as exc:
        print(str(exc) if isinstance(exc, Refused) else 'Invalid management input', file=sys.stderr); sys.exit(2)
