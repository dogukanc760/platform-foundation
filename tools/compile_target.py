#!/usr/bin/env python3
"""Assemble reviewed per-target inputs from preserved config, site data and release overlays."""
import argparse
import json
from pathlib import Path
import sys
import yaml
from runtime import Refused, read, identifier, write_private
from platformctl import literal_tfvars
from secret_contract import render as render_secrets

ROOT = Path(__file__).resolve().parents[1]

def compile_inputs(root, deployment, site, private_metadata=None, overlays=None):
    identifier(deployment); root = Path(root)
    record = read(root / 'catalog/deployments' / (deployment + '.json'))
    values = literal_tfvars(root / record['tfvars'])
    if site.get('deployment_id') != deployment or site.get('cutover_reviewed') is not True:
        raise Refused('Matching reviewed cutover contract required')
    for flag in ['live_overrides_imported', 'secret_targets_verified', 'state_ownership_verified', 'capacity_verified']:
        if site.get(flag) is not True: raise Refused('Missing cutover evidence: ' + flag)
    if site.get('topology') not in {'single-node', 'ha'}:
        raise Refused('Verified physical topology required')
    if site['topology'] == 'ha' and site.get('failure_domains', 0) < 2:
        raise Refused('HA application needs independent failure domains')
    metadata = private_metadata or {}
    for key in ['db_host', 'db_name', 'db_schema', 'db_user']:
        values[key] = metadata.get(key, '')
    # No runtime credential values go through Terraform in external mode.
    values.update(secrets_mode='external', vault_enabled=False, auto_update=False)
    for key in ['db_password', 'jwt_secret', 'app_cipher_key', 'app_cipher_iv', 'http_cookie_secret',
                'registry_token', 'cloudflare_api_token', 'grafana_admin_password', 'integration_mongo_password',
                'argocd_git_repo_token', 'slack_webhook_url']:
        values[key] = ''
    baseline = read(root / record['baseline'])['effective']
    policy = {'managed': True, 'freeze': bool(site.get('freeze', False))}
    for name in ['platform', 'integration']:
        observed = record['workloads'].get(name, {})
        selected = site.get('workloads', {}).get(name, observed)
        for flag, default in [('sync', 'manual'), ('self_heal', False), ('prune', False)]:
            policy[name + '_' + flag] = selected.get(flag, default)
    values['release_policy'] = policy
    allowed_components = {'enable_monitoring', 'flux_enabled', 'sealed_secrets_enabled', 'enable_observability', 'enable_profiling', 'hubble_enabled', 'kyverno_enabled'}
    overrides = site.get('component_overrides', {})
    if set(overrides) - allowed_components or any(type(v) is not bool for v in overrides.values()):
        raise Refused('Unsupported component override')
    values.update(overrides)
    values['optional_components'] = site.get('optional_components', {})
    values['cluster_alerting'] = site.get('cluster_alerting', {})
    if values.get('enable_monitoring', baseline.get('enable_monitoring')) and not values['cluster_alerting'].get('enabled'):
        raise Refused('Monitoring requires an explicit cluster alert delivery contract')
    values['edge'] = site['edge']
    values['database_network'] = site.get('database_network', {})
    values['registry_server'] = site['registry_server']
    if site['edge'].get('mode') != 'traefik' or site.get('edge_compatibility_reviewed') is not True:
        raise Refused('Reviewed Traefik annotation/traffic migration is required for managed cutover')
    values['reliability'] = dict(site['reliability'], topology=site['topology'], failure_domains=site['failure_domains'])
    if not isinstance(site.get('db_connection_budget'), int) or site['db_connection_budget'] <= 0:
        raise Refused('Verified deployment-specific DB budget required')
    values['db_connection_budget'] = site['db_connection_budget']
    values['redis_endpoint'] = site.get('redis_endpoint', {})
    if site['topology'] == 'ha':
        values['enable_probes'] = True
        for key in ['api_replicas', 'ui_replicas']:
            if site.get(key, 0) < 2: raise Refused('HA requires reviewed API and UI replica counts')
            values[key] = site[key]
        if site.get('database_ha_verified') is not True or site.get('storage_recovery_verified') is not True:
            raise Refused('HA database and storage recovery evidence required')
    values['argocd_install'] = site.get('argocd_controller_owner') is True
    if baseline['platform_gitops_enabled'] or baseline.get('enable_argocd'):
        if not site.get('git_repository') or not __import__('re').fullmatch(r'[0-9a-f]{40}', site.get('git_revision', '')):
            raise Refused('New GitOps repository and immutable revision are required')
        values['argocd_git_repo_url'] = site['git_repository']
        values['argocd_git_target_revision'] = site['git_revision']
    merged_digests = {}
    allowed = {'image_digests', 'api_image_tag', 'ui_shared_tag', 'ui_auth_tag', 'ui_module_b_tag', 'ui_module_a_tag',
               'ui_module_c_tag', 'integration_image_tag', 'integration_ui_image_tag'}
    for overlay in overlays or []:
        if set(overlay) - allowed: raise Refused('Release overlay attempted to modify non-release configuration')
        merged_digests.update(overlay.get('image_digests', {}))
        values.update({k: v for k, v in overlay.items() if k != 'image_digests'})
    values['image_digests'] = merged_digests
    effective = dict(baseline, **values)
    required = set()
    if effective.get('platform_enabled', True):
        required.update(['api', 'api-init', 'ui-shared', 'ui-auth'])
        if effective.get('waf_enabled'): required.add('waf')
        if effective.get('asset_router_enabled'): required.add('ui-router')
        if not values['redis_endpoint'].get('host'): required.add('redis')
        for flag, image in [('enable_module_a','ui-module-a'), ('enable_module_b','ui-module-b'), ('enable_module_c','ui-module-c')]:
            if effective.get(flag): required.add(image)
    if effective.get('enable_integration'): required.update(['integration', 'integration-mongodb', 'integration-proxy'])
    if effective.get('enable_integration'): required.add('integration-ui')
    if set(merged_digests) != required:
        raise Refused('Release digests must cover exactly all enabled application images: ' + ', '.join(sorted(required)))
    if not all(__import__('re').fullmatch(r'sha256:[0-9a-f]{64}', d) for d in merged_digests.values()):
        raise Refused('Invalid image digest')
    vault = site['vault']
    manifests, vault_policy, vault_role = render_secrets(deployment, record['customer_id'], vault['server'],
        vault['kv_mount'], vault['auth_mount'], site['secret_targets'])
    ca = {'apiVersion': 'v1', 'kind': 'ConfigMap', 'metadata': {'name': 'vault-ca', 'namespace': record['customer_id']},
          'data': {'ca.crt': vault['ca_pem']}}
    manifests.insert(0, ca)
    values['external_secret_manifests'] = [yaml.safe_dump(m, sort_keys=False) for m in manifests]
    cluster = dict(values)
    cluster['external_secret_manifests'] = site.get('cluster_secret_manifests', [])
    for encoded in cluster['external_secret_manifests']:
        doc = yaml.safe_load(encoded)
        if doc.get('kind') not in {'ExternalSecret', 'SecretStore', 'ServiceAccount', 'ConfigMap'}:
            raise Refused('Cluster secret contracts may contain only scoped ESO support resources')
        if not doc.get('metadata', {}).get('namespace'):
            raise Refused('Every cluster secret contract must specify its namespace')
        if doc['kind'] == 'ConfigMap' and set(doc.get('data', {})) != {'ca.crt'}:
            raise Refused('Only Vault CA certificate ConfigMaps are accepted')
    if not cluster['external_secret_manifests']:
        raise Refused('Cluster secret contracts (DNS, registry, monitoring) must be supplied')
    return {'customer': values, 'cluster': cluster, 'vault_policy': vault_policy, 'vault_role': vault_role}

if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__); p.add_argument('--deployment', required=True)
    p.add_argument('--site', required=True); p.add_argument('--private-metadata'); p.add_argument('--release', action='append', default=[])
    p.add_argument('--out', required=True); p.add_argument('--catalog-root', default=str(ROOT)); a = p.parse_args()
    try:
        result = compile_inputs(Path(a.catalog_root), a.deployment, read(a.site), read(a.private_metadata) if a.private_metadata else {}, [read(x) for x in a.release])
        out = Path(a.out)
        if out.exists(): raise Refused('Use a new output directory')
        out.mkdir(parents=True, mode=0o700)
        for stack in ['cluster', 'customer']: write_private(out / (a.deployment + '--' + stack + '.json'), result[stack])
        (out / 'vault-policy.hcl').write_text(result['vault_policy']); write_private(out / 'vault-role.json', result['vault_role'])
        print('Inputs compiled without runtime credentials; no plan/apply executed.')
    except (Refused, KeyError, ValueError, OSError) as exc:
        print(str(exc) if isinstance(exc, Refused) else 'Incomplete cutover input', file=sys.stderr); sys.exit(2)
