#!/usr/bin/env python3
"""Render namespace-scoped Vault/ESO contracts and prepare private legacy imports.

This command writes files only. Applying policies or importing values is a separate
operator step using Vault authentication; plaintext never appears on stdout.
"""
import argparse
import json
import re
from pathlib import Path
import sys
import yaml
from runtime import Refused, read, write_private, identifier

API_KEYS = {'db_dialect': 'APP_DB_DIALECT', 'db_host': 'APP_DB_HOST', 'db_port': 'APP_DB_PORT',
            'db_name': 'APP_DB_NAME', 'db_schema': 'APP_DB_SCHEMA', 'db_user': 'APP_DB_USER',
            'db_password': 'APP_DB_PASSWORD', 'jwt_secret': 'JWT_SECRET', 'app_cipher_key': 'APP_CIPHER_KEY',
            'app_cipher_iv': 'APP_CIPHER_IV', 'http_cookie_secret': 'HTTP_COOKIE_SECRET'}

def render(deployment, namespace, server, mount, auth_mount, workload_secrets):
    identifier(deployment); identifier(namespace)
    if not server.startswith('https://') or any(not re.fullmatch(r'[a-zA-Z0-9][a-zA-Z0-9_-]*', x) for x in [mount, auth_mount]):
        raise Refused('HTTPS Vault endpoint and scoped mount names required')
    sa = {'apiVersion': 'v1', 'kind': 'ServiceAccount', 'metadata': {'name': 'vault-reader', 'namespace': namespace}}
    store = {'apiVersion': 'external-secrets.io/v1', 'kind': 'SecretStore',
        'metadata': {'name': 'deployment-vault', 'namespace': namespace},
        'spec': {'provider': {'vault': {'server': server, 'path': mount, 'version': 'v2',
            'caProvider': {'type': 'ConfigMap', 'name': 'vault-ca', 'key': 'ca.crt'},
            'auth': {'kubernetes': {'mountPath': auth_mount, 'role': deployment,
                                   'serviceAccountRef': {'name': 'vault-reader', 'audiences': ['vault']}}}}}}}
    manifests, paths = [sa, store], []
    for name, config in workload_secrets.items():
        identifier(name)
        path = f'deployments/{deployment}/{name}'; paths.append(path)
        spec = {'refreshInterval': '1h', 'secretStoreRef': {'name': 'deployment-vault', 'kind': 'SecretStore'},
                'target': {'name': name, 'creationPolicy': 'Orphan', 'deletionPolicy': 'Retain',
                           'template': {'type': config.get('type', 'Opaque'), 'mergePolicy': 'Merge'}},
                'dataFrom': [{'extract': {'key': path}}]}
        manifests.append({'apiVersion': 'external-secrets.io/v1', 'kind': 'ExternalSecret',
                          'metadata': {'name': name, 'namespace': namespace}, 'spec': spec})
    policy = '\n'.join(f'path "{mount}/data/{path}" {{ capabilities = ["read"] }}' for path in paths) + '\n'
    role = {'bound_service_account_names': ['vault-reader'], 'bound_service_account_namespaces': [namespace],
            'audience': 'vault', 'token_policies': [deployment], 'token_ttl': '15m', 'token_max_ttl': '1h'}
    return manifests, policy, role

def prepare_import(private_inputs, platform_enabled):
    values = read(private_inputs)
    payload = {}
    if platform_enabled:
        api = {dest: str(values[source]) for source, dest in API_KEYS.items() if source in values}
        missing = [key for key in ['APP_DB_PASSWORD', 'JWT_SECRET', 'APP_CIPHER_KEY', 'APP_CIPHER_IV', 'HTTP_COOKIE_SECRET'] if not api.get(key)]
        if missing: raise Refused('Legacy API credentials are incomplete; do not invent replacements')
        payload['platform-secrets'] = api
    return payload

if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--contract', required=True); p.add_argument('--out', required=True)
    p.add_argument('--legacy-inputs'); p.add_argument('--platform', action='store_true')
    a = p.parse_args()
    try:
        c = read(a.contract); out = Path(a.out)
        if out.exists(): raise Refused('Use a new output directory')
        out.mkdir(parents=True, mode=0o700)
        manifests, policy, role = render(c['deployment_id'], c['namespace'], c['vault_server'], c['kv_mount'], c['auth_mount'], c['secrets'])
        (out / 'externalsecrets.yaml').write_text(yaml.safe_dump_all(manifests, sort_keys=False))
        (out / 'vault-policy.hcl').write_text(policy)
        write_private(out / 'vault-role.json', role)
        if a.legacy_inputs: write_private(out / 'PRIVATE-import.json', prepare_import(a.legacy_inputs, a.platform))
        print('Scoped manifests and policy written; no Vault or cluster changes executed.')
    except (Refused, KeyError, OSError, ValueError) as exc:
        print(str(exc) if isinstance(exc, Refused) else 'Invalid secret contract', file=sys.stderr); sys.exit(2)
