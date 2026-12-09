resource "kubernetes_config_map" "runtime" {
  count = var.platform_enabled ? 1 : 0
  metadata {
    name      = "platform-runtime"
    namespace = local.namespace
  }
  data = {
    APP_DB_DIALECT       = var.db_dialect
    APP_DB_PORT          = tostring(var.db_port)
    APP_DB_POOL_MIN      = tostring(var.db_pool_min)
    APP_DB_POOL_MIN_IDLE = tostring(var.db_pool_min_idle)
    APP_DB_POOL_MAX      = tostring(local.db_pool_max_safe)
    REDIS_HOST           = local.redis_host
    REDIS_PORT           = local.redis_port
    APP_MAX_RETRIES      = "3"
    APP_RETRY_WAIT       = "1000"
    APP_VALIDATION       = "true"
    HTTP_PORT            = "3001"
    TZ                   = var.timezone
  }
  depends_on = [kubernetes_namespace.this, terraform_data.policy_guard]
}
