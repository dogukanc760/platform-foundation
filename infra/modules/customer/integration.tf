
resource "helm_release" "integration" {
  count = var.enable_integration && !var.enable_argocd ? 1 : 0

  name      = "integration"
  chart     = var.helm_chart_integration
  namespace = kubernetes_namespace.this.metadata[0].name

  values = [yamlencode(merge({
    image = {
      repository = "registry.example.invalid/workloads/integration"
      tag        = var.integration_image_tag
      digest     = lookup(var.image_digests, "integration", "")
      pullPolicy = "Always"
    }
    imagePullSecrets = [{ name = "registry-credentials" }]
    resources = {
      requests = { cpu = "100m", memory = var.integration_memory_request }
      limits   = { cpu = var.integration_cpu_limit, memory = var.integration_memory_limit }
    }
    service     = { port = 8080 }
    hostNetwork = false
    proxy       = { image = lookup(var.image_digests, "integration-proxy", "") != "" ? "nginx@${var.image_digests["integration-proxy"]}" : "nginx:alpine" }
    privileged  = false
    mongodb = {
      image = { repository = "mongo", digest = lookup(var.image_digests, "integration-mongodb", "") }
      auth = {
        rootUsername   = "admin"
        rootPassword   = var.secrets_mode == "external" ? "" : var.integration_mongo_password
        existingSecret = var.secrets_mode == "external" ? "integration-mongodb" : ""
      }
      storage = var.integration_mongo_storage
    }
    storage = {
      config = "1Gi"
      data   = "5Gi"
    }
  }, var.integration_sms_bridge_enabled ? { smsBridge = { enabled = true } } : {}))]
}

resource "helm_release" "integration_ui" {
  count = var.enable_integration && !var.enable_argocd ? 1 : 0

  name      = "integration-ui"
  chart     = var.helm_chart_integration_ui
  namespace = kubernetes_namespace.this.metadata[0].name

  values = [yamlencode({
    image = {
      repository = "registry.example.invalid/workloads/integration-ui"
      tag        = var.integration_ui_image_tag
      digest     = lookup(var.image_digests, "integration-ui", "")
      pullPolicy = "Always"
    }
    imagePullSecrets = [{ name = "registry-credentials" }]
  })]
}


resource "kubernetes_ingress_v1" "integration_ui" {
  count = var.enable_integration ? 1 : 0

  metadata {
    name      = "integration-ingress"
    namespace = kubernetes_namespace.this.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                       = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"                    = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect"          = "true"
      "nginx.ingress.kubernetes.io/proxy-body-size"       = "50m"
      "nginx.ingress.kubernetes.io/proxy-read-timeout"    = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout"    = "3600"
      "nginx.ingress.kubernetes.io/proxy-connect-timeout" = "60"
      "nginx.ingress.kubernetes.io/limit-connections"     = "200"
      "nginx.ingress.kubernetes.io/limit-rps"             = "50"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.integration_domain]
      secret_name = "integration-tls-${var.customer_name}"
    }

    rule {
      host = local.integration_domain

      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = "integration"
              port { number = 8080 }
            }
          }
        }
      }
    }

    tls {
      hosts       = [local.integration_ui_domain]
      secret_name = "integration-ui-tls-${var.customer_name}"
    }

    rule {
      host = local.integration_ui_domain

      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = "integration-ui"
              port { number = 80 }
            }
          }
        }
      }
    }
  }

  depends_on = [kubectl_manifest.external_secret, terraform_data.policy_guard, helm_release.integration, helm_release.integration_ui]
}
