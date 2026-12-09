
resource "kubernetes_secret" "platform_secrets" {
  count = var.platform_enabled && var.secrets_mode == "legacy" ? 1 : 0
  metadata {
    name      = "platform-secrets"
    namespace = kubernetes_namespace.this.metadata[0].name
  }

  data = {
    APP_DB_DIALECT       = var.db_dialect
    APP_DB_HOST          = var.db_host
    APP_DB_PORT          = tostring(var.db_port)
    APP_DB_NAME          = var.db_name
    APP_DB_SCHEMA        = var.db_schema
    APP_DB_USER          = var.db_user
    APP_DB_PASSWORD      = var.db_password
    APP_DB_POOL_MIN      = tostring(var.db_pool_min)
    APP_DB_POOL_MIN_IDLE = tostring(var.db_pool_min_idle)
    APP_DB_POOL_MAX      = tostring(local.db_pool_max_safe)

    HTTP_COOKIE_SECRET = var.http_cookie_secret
    JWT_SECRET         = var.jwt_secret
    APP_CIPHER_KEY     = var.app_cipher_key
    APP_CIPHER_IV      = var.app_cipher_iv

    REDIS_HOST = local.redis_host
    REDIS_PORT = local.redis_port

    APP_MAX_RETRIES = "3"
    APP_RETRY_WAIT  = "1000"
    APP_VALIDATION  = "true"

    HTTP_PORT = "3001"
    TZ        = var.timezone
  }
}

resource "kubernetes_secret" "dockerhub_creds" {
  count = var.secrets_mode == "legacy" ? 1 : 0
  metadata {
    name      = "registry-credentials"
    namespace = kubernetes_namespace.this.metadata[0].name
  }

  type = "kubernetes.io/dockerconfigjson"

  data = {
    ".dockerconfigjson" = jsonencode({
      auths = {
        (var.registry_server) = {
          username = var.registry_username
          password = var.registry_token
          auth     = base64encode("${var.registry_username}:${var.registry_token}")
        }
      }
    })
  }
}
