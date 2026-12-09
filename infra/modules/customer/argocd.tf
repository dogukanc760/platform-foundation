
resource "kubernetes_namespace" "argocd" {
  count = var.enable_argocd && var.argocd_install ? 1 : 0
  metadata {
    name = "argocd"
  }
}

resource "helm_release" "argocd" {
  count      = var.enable_argocd && var.argocd_install ? 1 : 0
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version
  namespace  = "argocd"

  values = [yamlencode({
    dex            = { enabled = false }
    notifications  = { enabled = false }
    applicationSet = { enabled = false }
    configs = {
      params = {
        "server.insecure" = true
        "server.rootpath" = "/argocd"
        "server.basehref" = "/argocd"
      }
    }
    controller = {
      resources = { requests = { cpu = "100m", memory = "256Mi" }, limits = { memory = "512Mi" } }
    }
    repoServer = {
      resources = { requests = { cpu = "50m", memory = "128Mi" }, limits = { memory = "256Mi" } }
      env = [
        { name = "HELM_REGISTRY_CONFIG", value = "/helm-registry/config.json" }
      ]
      volumes = [
        { name = "helm-registry-config", secret = { secretName = "helm-oci-registry-config" } }
      ]
      volumeMounts = [
        { name = "helm-registry-config", mountPath = "/helm-registry", readOnly = true }
      ]
    }
    server = {
      extraArgs = ["--insecure"]
      resources = { requests = { cpu = "50m", memory = "128Mi" }, limits = { memory = "256Mi" } }
    }
    redis = {
      resources = { requests = { cpu = "50m", memory = "64Mi" }, limits = { memory = "128Mi" } }
    }
  })]

  depends_on = [terraform_data.policy_guard, kubernetes_secret.argocd_helm_registry_config]
}

resource "kubernetes_secret" "argocd_helm_registry_config" {
  count = var.enable_argocd && var.argocd_install && var.secrets_mode == "legacy" ? 1 : 0
  metadata {
    name      = "helm-oci-registry-config"
    namespace = "argocd"
  }
  data = {
    "config.json" = jsonencode({
      auths = {
        (var.registry_server) = {
          auth = base64encode("${var.registry_username}:${var.registry_token}")
        }
      }
    })
  }
}

resource "kubernetes_secret" "argocd_oci_repo" {
  count = var.enable_argocd && var.argocd_install ? 1 : 0
  metadata {
    name      = "dockerhub-oci"
    namespace = "argocd"
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }
  data = {
    type      = "helm"
    name      = "dockerhub-oci"
    url       = "registry.example.invalid/charts"
    enableOCI = "true"
  }
  depends_on = [terraform_data.policy_guard, helm_release.argocd]
}

resource "kubectl_manifest" "argocd_app_integration" {
  count = var.enable_argocd && var.enable_integration ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = var.release_policy.managed ? "${local.namespace}-integration" : "integration"
      namespace = "argocd"
    }
    spec = {
      project = var.release_policy.managed ? local.namespace : "default"
      source = merge(var.release_policy.managed ? {
        repoURL        = var.argocd_git_repo_url
        path           = "infra/helm/integration"
        targetRevision = var.argocd_git_target_revision
        } : {
        repoURL        = "registry.example.invalid/charts"
        chart          = "integration"
        targetRevision = var.integration_chart_version
        }, {
        helm = {
          parameters = [
            { name = "image.tag", value = var.integration_image_tag },
            { name = "image.digest", value = lookup(var.image_digests, "integration", "") }
          ]
          values = yamlencode(merge({
            image            = { repository = "registry.example.invalid/workloads/integration", pullPolicy = "Always" }
            imagePullSecrets = [{ name = "registry-credentials" }]
            service          = { port = 8080 }
            apiBackendScheme = "http"
            hostNetwork      = false
            proxy            = { image = lookup(var.image_digests, "integration-proxy", "") != "" ? "nginx@${var.image_digests["integration-proxy"]}" : "nginx:alpine" }
            privileged       = false
            mongodb = {
              image   = { repository = "mongo", digest = lookup(var.image_digests, "integration-mongodb", "") }
              auth    = { rootUsername = "admin", rootPassword = var.secrets_mode == "external" ? "" : var.integration_mongo_password, existingSecret = var.secrets_mode == "external" ? "integration-mongodb" : "" }
              storage = var.integration_mongo_storage
            }
            storage = { config = "1Gi", data = "5Gi" }
            env     = [{ name = "TZ", value = var.timezone }]
            resources = {
              requests = { cpu = "100m", memory = var.integration_memory_request }
              limits   = { cpu = var.integration_cpu_limit, memory = var.integration_memory_limit }
            }
          }, var.integration_sms_bridge_enabled ? { smsBridge = { enabled = true } } : {}))
        }
      })
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = local.namespace
      }
      syncPolicy = local.integration_sync_policy
    }
  })



  depends_on = [kubectl_manifest.argocd_project, terraform_data.policy_guard, helm_release.argocd, kubernetes_secret.argocd_oci_repo]
}

resource "kubectl_manifest" "argocd_app_integration_ui" {
  count = var.enable_argocd && var.enable_integration ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = var.release_policy.managed ? "${local.namespace}-integration-ui" : "integration-ui"
      namespace = "argocd"
    }
    spec = {
      project = var.release_policy.managed ? local.namespace : "default"
      source = merge(var.release_policy.managed ? {
        repoURL        = var.argocd_git_repo_url
        path           = "infra/helm/integration-ui"
        targetRevision = var.argocd_git_target_revision
        } : {
        repoURL        = "registry.example.invalid/charts"
        chart          = "integration-ui"
        targetRevision = var.integration_ui_chart_version
        }, {
        helm = {
          parameters = [
            { name = "image.tag", value = var.integration_ui_image_tag },
            { name = "image.digest", value = lookup(var.image_digests, "integration-ui", "") }
          ]
          values = yamlencode({
            image            = { repository = "registry.example.invalid/workloads/integration-ui", pullPolicy = "Always" }
            imagePullSecrets = [{ name = "registry-credentials" }]
          })
        }
      })
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = local.namespace
      }
      syncPolicy = local.integration_sync_policy
    }
  })



  depends_on = [kubectl_manifest.argocd_project, terraform_data.policy_guard, helm_release.argocd, kubernetes_secret.argocd_oci_repo]
}

resource "kubernetes_ingress_v1" "argocd" {
  count = var.enable_argocd && var.argocd_install ? 1 : 0

  metadata {
    name      = "argocd-ingress"
    namespace = "argocd"
    annotations = {
      "kubernetes.io/ingress.class"                  = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"               = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect"     = "true"
      "nginx.ingress.kubernetes.io/backend-protocol" = "HTTP" # argocd-server --insecure
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.customer_domain]
      secret_name = "argocd-tls-${var.customer_name}"
    }

    rule {
      host = local.customer_domain # <customer>.<base_domain>

      http {
        path {
          path      = "/argocd"
          path_type = "Prefix"
          backend {
            service {
              name = "argocd-server"
              port { number = 80 }
            }
          }
        }
      }
    }
  }

  depends_on = [terraform_data.policy_guard, helm_release.argocd]
}
