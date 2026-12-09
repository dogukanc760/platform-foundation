
resource "kubernetes_namespace" "this" {
  metadata {
    name = local.namespace
    labels = merge(
      {
        "app.kubernetes.io/managed-by"         = "terraform"
        "platform.example.invalid/customer"    = var.customer_name
        "platform.example.invalid/environment" = var.environment
      },
      var.reliability.psa_enforce != "" ? { "pod-security.kubernetes.io/enforce" = var.reliability.psa_enforce, "pod-security.kubernetes.io/enforce-version" = "latest" } : {},
      var.psa_enabled ? {
        "pod-security.kubernetes.io/audit"         = "baseline"
        "pod-security.kubernetes.io/audit-version" = "latest"
        "pod-security.kubernetes.io/warn"          = "baseline"
        "pod-security.kubernetes.io/warn-version"  = "latest"
      } : {}
    )
  }
}

resource "kubernetes_resource_quota" "this" {
  metadata {
    name      = "default-quota"
    namespace = kubernetes_namespace.this.metadata[0].name
  }

  spec {
    hard = merge({
      "requests.cpu"    = var.quota_requests_cpu
      "requests.memory" = var.quota_requests_memory
      "limits.cpu"      = var.quota_limits_cpu
      "limits.memory"   = var.quota_limits_memory
      "pods"            = var.quota_pods
    }, var.reliability.quota_extra)
  }
}

resource "kubernetes_limit_range" "this" {
  metadata {
    name      = "default-limits"
    namespace = kubernetes_namespace.this.metadata[0].name
  }

  spec {
    limit {
      type = "Container"
      default = {
        cpu    = "500m"
        memory = "512Mi"
      }
      default_request = {
        cpu    = "100m"
        memory = "128Mi"
      }
    }
  }
}
