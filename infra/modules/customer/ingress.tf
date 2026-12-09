
resource "kubernetes_ingress_v1" "this" {
  count = var.platform_enabled ? 1 : 0 # platform app ingress'i (Sample Integration kendi ingress'inde)

  metadata {
    name      = "platform-ingress"
    namespace = kubernetes_namespace.this.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                                = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"                             = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect"                   = "true"
      "nginx.ingress.kubernetes.io/proxy-body-size"                = "50m"
      "nginx.ingress.kubernetes.io/use-regex"                      = "true"
      "nginx.ingress.kubernetes.io/rewrite-target"                 = "/$2"
      "nginx.ingress.kubernetes.io/proxy-read-timeout"             = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout"             = "3600"
      "nginx.ingress.kubernetes.io/proxy-connect-timeout"          = "60"
      "nginx.ingress.kubernetes.io/proxy-buffer-size"              = "32k"
      "nginx.ingress.kubernetes.io/proxy-buffers-number"           = "8"
      "nginx.ingress.kubernetes.io/upstream-keepalive-connections" = "64"
      "nginx.ingress.kubernetes.io/upstream-keepalive-time"        = "60s"
      "nginx.ingress.kubernetes.io/upstream-keepalive-timeout"     = "60s"
      "nginx.ingress.kubernetes.io/enable-compression"             = "true"
      "nginx.ingress.kubernetes.io/ssl-ciphers"                    = "ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256:ECDHE-ECDSA-AES256-GCM-SHA384:ECDHE-RSA-AES256-GCM-SHA384"
      "nginx.ingress.kubernetes.io/limit-connections"              = "200"
      "nginx.ingress.kubernetes.io/limit-rps"                      = "50"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.customer_domain]
      secret_name = "platform-tls-${var.customer_name}"
    }

    rule {
      host = local.customer_domain

      http {
        path {
          path      = "/api(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = var.waf_enabled ? "platform-waf-proxy" : "sample-api"
              port {
                number = var.waf_enabled ? 80 : 3001
              }
            }
          }
        }

        path {
          path      = "/shared(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "sample-ui-shared"
              port {
                number = 80
              }
            }
          }
        }

        dynamic "path" {
          for_each = var.ui_basepath ? [] : [1]
          content {
            path      = "/auth(/|$)(.*)"
            path_type = "ImplementationSpecific"
            backend {
              service {
                name = "sample-ui-auth"
                port { number = 80 }
              }
            }
          }
        }
        dynamic "path" {
          for_each = (!var.ui_basepath && var.enable_module_a) ? [1] : []
          content {
            path      = "/module-a(/|$)(.*)"
            path_type = "ImplementationSpecific"
            backend {
              service {
                name = "sample-ui-module-a"
                port { number = 80 }
              }
            }
          }
        }
        dynamic "path" {
          for_each = (!var.ui_basepath && var.enable_module_b) ? [1] : []
          content {
            path      = "/module-b(/|$)(.*)"
            path_type = "ImplementationSpecific"
            backend {
              service {
                name = "sample-ui-module-b"
                port { number = 80 }
              }
            }
          }
        }
        dynamic "path" {
          for_each = (!var.ui_basepath && var.enable_module_c) ? [1] : []
          content {
            path      = "/module-c(/|$)(.*)"
            path_type = "ImplementationSpecific"
            backend {
              service {
                name = "sample-ui-module-c"
                port { number = 80 }
              }
            }
          }
        }
      }
    }
  }

  depends_on = [
    helm_release.api,
    helm_release.ui,
    kubectl_manifest.waf_proxy_service,
  ]
}

resource "kubernetes_ingress_v1" "ui" {
  count = var.platform_enabled && var.ui_basepath ? 1 : 0

  metadata {
    name      = "platform-ingress-ui"
    namespace = kubernetes_namespace.this.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                 = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"              = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect"    = "true"
      "nginx.ingress.kubernetes.io/proxy-body-size" = "50m"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.customer_domain]
      secret_name = "platform-tls-${var.customer_name}"
    }

    rule {
      host = local.customer_domain
      http {
        path {
          path      = "/auth"
          path_type = "Prefix"
          backend {
            service {
              name = "sample-ui-auth"
              port { number = 80 }
            }
          }
        }
        dynamic "path" {
          for_each = var.enable_module_a ? [1] : []
          content {
            path      = "/module-a"
            path_type = "Prefix"
            backend {
              service {
                name = "sample-ui-module-a"
                port { number = 80 }
              }
            }
          }
        }
        dynamic "path" {
          for_each = var.enable_module_b ? [1] : []
          content {
            path      = "/module-b"
            path_type = "Prefix"
            backend {
              service {
                name = "sample-ui-module-b"
                port { number = 80 }
              }
            }
          }
        }
        dynamic "path" {
          for_each = var.enable_module_c ? [1] : []
          content {
            path      = "/module-c"
            path_type = "Prefix"
            backend {
              service {
                name = "sample-ui-module-c"
                port { number = 80 }
              }
            }
          }
        }
      }
    }
  }

  depends_on = [helm_release.ui]
}

resource "kubernetes_ingress_v1" "api_common" {
  count = var.platform_enabled ? 1 : 0

  metadata {
    name      = "platform-ingress-api-common"
    namespace = kubernetes_namespace.this.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                    = var.edge.ingress_class
      "nginx.ingress.kubernetes.io/ssl-redirect"       = "true"
      "nginx.ingress.kubernetes.io/use-regex"          = "true"
      "nginx.ingress.kubernetes.io/rewrite-target"     = "/$2"
      "nginx.ingress.kubernetes.io/proxy-read-timeout" = "3600"
      "nginx.ingress.kubernetes.io/proxy-send-timeout" = "3600"
      "nginx.ingress.kubernetes.io/limit-connections"  = "200"
      "nginx.ingress.kubernetes.io/limit-rps"          = "50"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.customer_domain]
      secret_name = "platform-tls-${var.customer_name}"
    }

    rule {
      host = local.customer_domain

      http {
        path {
          path      = "/api-common(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = var.waf_enabled ? "platform-waf-proxy" : "sample-api"
              port {
                number = var.waf_enabled ? 80 : 3001
              }
            }
          }
        }
      }
    }
  }

  depends_on = [helm_release.api]
}

resource "kubernetes_ingress_v1" "root_redirect" {
  count = var.platform_enabled ? 1 : 0

  metadata {
    name      = "platform-ingress-root-redirect"
    namespace = kubernetes_namespace.this.metadata[0].name
    annotations = {
      "kubernetes.io/ingress.class"                         = var.edge.ingress_class
      "nginx.ingress.kubernetes.io/ssl-redirect"            = "true"
      "nginx.ingress.kubernetes.io/use-regex"               = "false"
      "nginx.ingress.kubernetes.io/permanent-redirect"      = "https://${local.customer_domain}/auth"
      "nginx.ingress.kubernetes.io/permanent-redirect-code" = "302"
      "nginx.ingress.kubernetes.io/limit-connections"       = "200"
      "nginx.ingress.kubernetes.io/limit-rps"               = "50"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.customer_domain]
      secret_name = "platform-tls-${var.customer_name}"
    }

    rule {
      host = local.customer_domain

      http {
        path {
          path      = "/"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "sample-ui-auth"
              port { number = 80 }
            }
          }
        }
      }
    }
  }

  depends_on = [helm_release.ui]
}

resource "kubectl_manifest" "certificate" {
  count = var.platform_enabled ? 1 : 0 # platform domain TLS (Sample Integration kendi cert'ini kurar)

  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "Certificate"
    metadata = {
      name      = "platform-tls-${var.customer_name}"
      namespace = local.namespace
    }
    spec = {
      secretName = "platform-tls-${var.customer_name}"
      issuerRef = {
        name = "letsencrypt-prod"
        kind = "ClusterIssuer"
      }
      dnsNames = [local.customer_domain]
    }
  })

  depends_on = [kubernetes_namespace.this]
}
