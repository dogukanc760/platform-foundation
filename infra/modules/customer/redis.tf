
resource "helm_release" "redis" {
  count = var.platform_enabled && var.redis_endpoint.host == "" ? 1 : 0 # sample-api bağımlısı; integration-only kutuda gereksiz

  name      = "sample-cache"
  chart     = var.helm_chart_redis
  namespace = kubernetes_namespace.this.metadata[0].name

  values = [yamlencode({
    image = {
      repository = "redis"
      tag        = "7-alpine"
      digest     = lookup(var.image_digests, "redis", "")
    }
    priorityClassName = "platform-app-critical"
    resources = {
      requests = { cpu = "100m", memory = "128Mi" }
      limits   = { cpu = "500m", memory = var.redis_memory }
    }
    persistence = {
      enabled = true
      size    = var.redis_storage
    }
    config = {
      maxmemory                = var.redis_maxmemory
      maxmemoryPolicy          = "allkeys-lru"
      appendonly               = "yes"
      tcp-keepalive            = "60"
      slowlog-log-slower-than  = "10000"
      slowlog-max-len          = "128"
      lazyfree-lazy-eviction   = "yes"
      lazyfree-lazy-expire     = "yes"
      lazyfree-lazy-server-del = "yes"
      save                     = ""
    }
  })]

  wait    = true
  timeout = 600

  depends_on = [terraform_data.policy_guard,
    kubernetes_namespace.this,
  ]
}
