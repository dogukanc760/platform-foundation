
data "vault_generic_secret" "customer" {
  count = var.vault_enabled && var.secrets_mode == "legacy" ? 1 : 0
  path  = var.vault_path
}

data "vault_generic_secret" "common" {
  count = var.vault_enabled && var.secrets_mode == "legacy" ? 1 : 0
  path  = "secret/platform/common"
}

locals {
  _vc = var.vault_enabled && var.secrets_mode == "legacy" ? try(data.vault_generic_secret.customer[0].data, {}) : {}
  _vk = var.vault_enabled && var.secrets_mode == "legacy" ? try(data.vault_generic_secret.common[0].data, {}) : {}

  db_password            = var.secrets_mode == "external" ? "" : coalesce(try(local._vc["db_password"], ""), var.db_password)
  jwt_secret             = var.secrets_mode == "external" ? "" : coalesce(try(local._vc["jwt_secret"], ""), var.jwt_secret)
  app_cipher_key         = var.secrets_mode == "external" ? "" : coalesce(try(local._vc["app_cipher_key"], ""), var.app_cipher_key)
  app_cipher_iv          = var.secrets_mode == "external" ? "" : coalesce(try(local._vc["app_cipher_iv"], ""), var.app_cipher_iv)
  http_cookie_secret     = var.secrets_mode == "external" ? "" : coalesce(try(local._vc["http_cookie_secret"], ""), var.http_cookie_secret)
  registry_token         = try(coalesce(try(local._vk["registry_token"], ""), var.registry_token), "")
  cloudflare_api_token   = try(coalesce(try(local._vk["cloudflare_api_token"], ""), var.cloudflare_api_token), "")
  grafana_admin_password = try(coalesce(try(local._vk["grafana_admin_password"], ""), var.grafana_admin_password), "")
}

module "cluster_base" {
  registry_server     = var.registry_server
  optional_components = var.optional_components
  cluster_alerting    = var.cluster_alerting
  edge                = var.edge
  source              = "../../modules/cluster-base"
  depends_on          = [terraform_data.execution_guard]

  secrets_mode              = var.secrets_mode
  external_secret_manifests = var.external_secret_manifests
  ingress_nginx_version     = "4.12.0"
  cert_manager_version      = "1.17.0"
  letsencrypt_email         = var.letsencrypt_email
  cloudflare_api_token      = local.cloudflare_api_token
  base_domain               = var.base_domain

  enable_monitoring         = var.enable_monitoring
  sealed_secrets_enabled    = var.sealed_secrets_enabled
  flux_enabled              = var.flux_enabled
  grafana_admin_password    = local.grafana_admin_password
  grafana_domain            = "${var.customer_name}.${var.base_domain}"
  prometheus_retention_size = var.prometheus_retention_size
  prometheus_retention      = local.eff_prometheus_retention
  prometheus_storage        = local.eff_prometheus_storage
  prometheus_memory_limit   = local.eff_prometheus_mem_limit
  prometheus_memory_request = var.prometheus_memory_request
  prometheus_cpu_limit      = var.prometheus_cpu_limit

  registry_username = var.registry_username
  registry_token    = local.registry_token

  enable_observability = var.enable_observability
  enable_profiling     = local.eff_enable_profiling # review: small profil/false → Tempo/Pyroscope/Alloy kapalı
  tempo_storage        = var.tempo_storage
  pyroscope_storage    = var.pyroscope_storage

  crowdsec_enabled      = var.crowdsec_enabled
  crowdsec_capi_enabled = var.crowdsec_capi_enabled

  kyverno_enabled = var.kyverno_enabled

  hubble_enabled = var.hubble_enabled

  doh_proxy_enabled   = var.doh_proxy_enabled
  doh_proxy_image     = var.doh_proxy_image
  doh_proxy_upstreams = var.doh_proxy_upstreams
}
