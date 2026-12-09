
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
  source              = "./modules/cluster-base"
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

module "customer" {
  database_network = var.database_network
  registry_server  = var.registry_server
  redis_endpoint   = var.redis_endpoint
  edge             = var.edge
  source           = "./modules/customer"
  depends_on       = [terraform_data.execution_guard]

  cluster_ready = module.cluster_base.cert_manager_ready

  customer_name = var.customer_name
  environment   = var.environment
  base_domain   = var.base_domain

  platform_enabled          = var.platform_enabled
  secrets_mode              = var.secrets_mode
  external_secret_manifests = var.external_secret_manifests
  release_policy            = var.release_policy
  image_digests             = var.image_digests
  reliability               = var.reliability
  argocd_install            = var.argocd_install

  api_image_repo  = var.api_image_repo
  api_image_tag   = var.api_image_tag
  ui_image_suffix = var.ui_image_suffix
  ui_shared_tag   = var.ui_shared_tag
  ui_auth_tag     = var.ui_auth_tag
  ui_module_a_tag = var.ui_module_a_tag
  ui_module_b_tag = var.ui_module_b_tag
  ui_module_c_tag = var.ui_module_c_tag

  auto_update = var.auto_update

  enable_module_a = var.enable_module_a
  enable_module_b = var.enable_module_b
  enable_module_c = var.enable_module_c
  enable_module_d = var.enable_module_d

  ui_basepath          = var.ui_basepath
  asset_router_enabled = var.asset_router_enabled
  coredns_ip           = var.coredns_ip

  db_dialect = var.db_dialect
  db_host    = var.db_host
  db_port    = var.db_port
  db_name    = var.db_name
  db_schema  = var.db_schema
  db_user    = var.db_user

  db_password          = local.db_password
  http_cookie_secret   = local.http_cookie_secret
  jwt_secret           = local.jwt_secret
  app_cipher_key       = local.app_cipher_key
  app_cipher_iv        = local.app_cipher_iv
  db_pool_min          = var.db_pool_min
  db_pool_min_idle     = var.db_pool_min_idle
  db_pool_max          = var.db_pool_max
  db_connection_budget = var.db_connection_budget

  registry_username = var.registry_username
  registry_token    = local.registry_token

  api_replicas       = local.eff_api_replicas
  api_cpu_request    = local.eff_api_cpu_request
  api_cpu_limit      = local.eff_api_cpu_limit
  api_memory_request = local.eff_api_memory_request
  api_memory_limit   = local.eff_api_memory_limit
  ui_replicas        = local.eff_ui_replicas
  redis_storage      = var.redis_storage
  redis_memory       = var.redis_memory
  redis_maxmemory    = var.redis_maxmemory
  hpa_target_cpu     = var.hpa_target_cpu
  hpa_enabled        = local.eff_hpa_enabled
  hpa_min_replicas   = local.eff_hpa_min_replicas
  hpa_max_replicas   = local.eff_hpa_max_replicas
  timezone           = var.timezone
  enable_probes      = var.enable_probes
  vpa_enabled        = var.vpa_enabled

  quota_requests_cpu    = local.eff_quota_requests_cpu
  quota_requests_memory = local.eff_quota_requests_memory
  quota_limits_cpu      = local.eff_quota_limits_cpu
  quota_limits_memory   = local.eff_quota_limits_memory
  quota_pods            = local.eff_quota_pods

  helm_chart_api            = "${path.module}/helm/sample-api"
  helm_chart_ui             = "${path.module}/helm/sample-ui"
  helm_chart_redis          = "${path.module}/helm/sample-cache"
  helm_chart_integration    = "${path.module}/helm/integration"
  helm_chart_integration_ui = "${path.module}/helm/integration-ui"

  enable_integration             = var.enable_integration
  integration_image_tag          = var.integration_image_tag
  integration_ui_image_tag       = var.integration_ui_image_tag
  integration_mongo_password     = var.integration_mongo_password
  integration_mongo_storage      = var.integration_mongo_storage
  integration_sms_bridge_enabled = var.integration_sms_bridge_enabled

  enable_argocd                = var.enable_argocd
  argocd_chart_version         = var.argocd_chart_version
  integration_chart_version    = var.integration_chart_version
  integration_memory_limit     = var.integration_memory_limit
  integration_cpu_limit        = var.integration_cpu_limit
  integration_memory_request   = var.integration_memory_request
  integration_ui_chart_version = var.integration_ui_chart_version

  platform_gitops_enabled            = var.platform_gitops_enabled
  argocd_git_repo_url                = var.argocd_git_repo_url
  argocd_git_repo_username           = var.argocd_git_repo_username
  argocd_git_repo_token              = var.argocd_git_repo_token
  argocd_git_target_revision         = var.argocd_git_target_revision
  argocd_image_updater_chart_version = var.argocd_image_updater_chart_version

  slack_enabled     = var.slack_enabled
  slack_webhook_url = var.slack_webhook_url
  slack_channel     = var.slack_channel

  network_policy_enabled = var.network_policy_enabled

  waf_enabled        = var.waf_enabled
  waf_mode           = var.waf_mode
  waf_paranoia_level = var.waf_paranoia_level

  traffic_anomaly_enabled = var.traffic_anomaly_enabled
  security_slack_channel  = var.security_slack_channel
  enable_observability    = var.enable_observability
  enable_monitoring       = var.enable_monitoring

  critical_slack_channel = var.critical_slack_channel
  psa_enabled            = var.psa_enabled
}
