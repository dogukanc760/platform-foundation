
resource "kubernetes_priority_class" "system_critical" {
  metadata { name = "platform-system-critical" }
  value          = 1000
  global_default = false
  description    = "Tier 1: ingress-nginx, cert-manager, MetalLB"
}

resource "kubernetes_priority_class" "app_critical" {
  metadata { name = "platform-app-critical" }
  value          = 900
  global_default = false
  description    = "Tier 2: Redis (müşteri verisi)"
}

resource "kubernetes_priority_class" "app_standard" {
  metadata { name = "platform-app-standard" }
  value          = 800
  global_default = false
  description    = "Tier 3: sample-api"
}

resource "kubernetes_priority_class" "app_frontend" {
  metadata { name = "platform-app-frontend" }
  value          = 700
  global_default = false
  description    = "Tier 4: sample-ui"
}

resource "kubernetes_priority_class" "low_priority" {
  metadata { name = "platform-low-priority" }
  value          = 100
  global_default = false
  description    = "Tier 5: Prometheus, Grafana, Loki, Flux, Headlamp — observability"
}


resource "helm_release" "ingress_nginx" {
  count            = var.edge.mode == "legacy" || var.edge.retain_legacy ? 1 : 0
  name             = "ingress-nginx"
  repository       = "https://kubernetes.github.io/ingress-nginx"
  chart            = "ingress-nginx"
  version          = var.ingress_nginx_version
  namespace        = "ingress-nginx"
  create_namespace = true

  values = [yamlencode({
    controller = {
      replicaCount      = var.edge.replicas
      priorityClassName = "platform-system-critical"
      hostPort = {
        enabled = true # Pod doğrudan node'un 80/443'ünü dinler
      }
      service = {
        type = "LoadBalancer" # MetalLB external IP ataması için
      }
      metrics = {
        enabled = true
        serviceMonitor = {
          enabled = false
        }
      }
      config = {
        "use-forwarded-headers"          = "true"
        "proxy-body-size"                = "50m"
        "proxy-read-timeout"             = "120"
        "proxy-send-timeout"             = "120"
        "allow-snippet-annotations"      = "false"
        "worker-processes"               = "auto"
        "max-worker-connections"         = "65536"
        "keep-alive"                     = "75"
        "keep-alive-requests"            = "10000"
        "upstream-keepalive-connections" = "512"
        "upstream-keepalive-requests"    = "10000"
        "upstream-keepalive-time"        = "1h"
        "upstream-keepalive-timeout"     = "60"
        "proxy-buffer-size"              = "16k"
        "proxy-buffers-number"           = "8"
        "http2"                          = "true"
      }
    }
  })]

  wait    = true
  timeout = 600
}

resource "helm_release" "cert_manager" {
  name             = "cert-manager"
  repository       = "https://charts.jetstack.io"
  chart            = "cert-manager"
  version          = var.cert_manager_version
  namespace        = "cert-manager"
  create_namespace = true

  values = [yamlencode({
    crds = {
      enabled = true
    }
    global = {
      priorityClassName = "platform-system-critical"
    }
    prometheus = {
      enabled = var.enable_monitoring
    }
    extraArgs = local.cert_manager_extra_args
  })]

  wait    = true
  timeout = 600
}

resource "kubernetes_secret" "cloudflare_api_token" {
  count = var.secrets_mode == "legacy" ? 1 : 0
  metadata {
    name      = "cloudflare-api-token"
    namespace = "cert-manager"
  }

  data = {
    api-token = var.cloudflare_api_token
  }

  depends_on = [helm_release.cert_manager]
}

resource "kubectl_manifest" "cluster_issuer" {
  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "ClusterIssuer"
    metadata = {
      name = "letsencrypt-prod"
    }
    spec = {
      acme = {
        server = "https://acme-v02.api.letsencrypt.org/directory"
        email  = var.letsencrypt_email
        privateKeySecretRef = {
          name = "letsencrypt-prod-key"
        }
        solvers = [{
          dns01 = {
            cloudflare = {
              apiTokenSecretRef = {
                name = "cloudflare-api-token"
                key  = "api-token"
              }
            }
          }
          selector = {
            dnsZones = [var.base_domain]
          }
        }]
      }
    }
  })

  depends_on = [
    helm_release.cert_manager,
    kubernetes_secret.cloudflare_api_token,
  ]
}

resource "helm_release" "flux" {
  count            = var.flux_enabled ? 1 : 0
  name             = "flux2"
  repository       = "oci://ghcr.io/fluxcd-community/charts"
  chart            = "flux2"
  version          = "2.14.1"
  namespace        = "flux-system"
  create_namespace = true

  values = [yamlencode({

    sourceController = {
      create            = true
      priorityClassName = "platform-low-priority"
      resources = {
        requests = { cpu = "25m", memory = "64Mi" }
        limits   = { cpu = "200m", memory = "256Mi" }
      }
    }

    imageReflectionController = {
      create            = true
      priorityClassName = "platform-low-priority"
      resources = {
        requests = { cpu = "25m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
    }

    imageAutomationController = {
      create            = true
      priorityClassName = "platform-low-priority"
      resources = {
        requests = { cpu = "25m", memory = "64Mi" }
        limits   = { cpu = "100m", memory = "128Mi" }
      }
    }

    kustomizeController = {
      create = false
    }

    helmController = {
      create = false
    }

    notificationController = {
      create = false
    }

    crds = {
      install = true
    }

    rbac = {
      create = true
    }

    prometheus = {
      enabled = true
    }
  })]

  wait    = true
  timeout = 600

  depends_on = [helm_release.ingress_nginx]
}

resource "kubernetes_secret" "flux_dockerhub" {
  count = (var.secrets_mode == "legacy" && var.flux_enabled && var.registry_username != "" && var.registry_token != "") ? 1 : 0

  metadata {
    name      = "flux-registry"
    namespace = "flux-system"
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

  depends_on = [helm_release.flux]
}

resource "helm_release" "headlamp" {
  count = var.enable_monitoring && var.optional_components.headlamp ? 1 : 0

  name             = "headlamp"
  repository       = "https://kubernetes-sigs.github.io/headlamp/"
  chart            = "headlamp"
  version          = "0.26.0"
  namespace        = "monitoring" # monitoring namespace — grafana-tls ile aynı yerde
  create_namespace = false        # monitoring zaten var

  values = [yamlencode({
    replicaCount = 1

    priorityClassName = "platform-low-priority"

    image = {
      pullPolicy = "IfNotPresent"
    }

    config = {
      baseURL = "/headlamp"
    }

    ingress = {
      enabled = false
    }

    clusterRoleBinding = {
      create = true
    }

    resources = {
      requests = { cpu = "50m", memory = "64Mi" }
      limits   = { cpu = "200m", memory = "128Mi" }
    }
  })]

  wait    = true
  timeout = 600

  depends_on = [helm_release.kube_prometheus_stack]
}

resource "kubernetes_ingress_v1" "headlamp" {
  count = var.enable_monitoring && var.optional_components.headlamp ? 1 : 0

  metadata {
    name      = "headlamp-ingress"
    namespace = "monitoring"
    annotations = {
      "kubernetes.io/ingress.class"                = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"             = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect"   = "true"
      "nginx.ingress.kubernetes.io/use-regex"      = "true"
      "nginx.ingress.kubernetes.io/rewrite-target" = "/headlamp/$2"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [var.grafana_domain]
      secret_name = "grafana-tls"
    }

    rule {
      host = var.grafana_domain

      http {
        path {
          path      = "/headlamp(/|$)(.*)"
          path_type = "ImplementationSpecific"
          backend {
            service {
              name = "headlamp"
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }

  depends_on = [helm_release.headlamp]
}

resource "helm_release" "vpa" {
  name             = "vpa"
  repository       = "https://charts.fairwinds.com/stable"
  chart            = "vpa"
  version          = "4.10.2"
  namespace        = "kube-system"
  create_namespace = false

  values = [yamlencode({
    recommender = {
      enabled = true
    }
    updater = {
      enabled = true
    }
    admissionController = {
      enabled = true
    }
  })]
}

resource "helm_release" "sealed_secrets" {
  count            = var.sealed_secrets_enabled ? 1 : 0
  name             = "sealed-secrets"
  repository       = "oci://registry-1.docker.io/bitnamicharts"
  chart            = "sealed-secrets"
  version          = "2.5.19"
  namespace        = "kube-system"
  create_namespace = false

  values = [yamlencode({
    resources = {
      requests = { cpu = "10m", memory = "64Mi" }
      limits   = { cpu = "200m", memory = "128Mi" }
    }

    keyrenewperiod = "720h"

    livenessProbe = {
      initialDelaySeconds = 60
    }
    readinessProbe = {
      initialDelaySeconds = 30
    }
  })]

  wait    = false
  timeout = 600
}
