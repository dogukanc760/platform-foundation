
locals {
  ui_helm_values = {
    global = {
      customerDomain   = local.customer_domain
      apiInternalUrl   = local.api_internal
      imagePullSecrets = [{ name = "registry-credentials" }]
    }

    modules = {
      shared = {
        enabled = true
        image   = { repository = local.ui_images.shared, tag = local.ui_tags.shared, digest = lookup(var.image_digests, "ui-shared", "") }
        env = {
          MODULE_NAME               = "shared"
          URL                       = "https://${local.customer_domain}"
          PLATFORM_API              = local.api_internal
          PLATFORM_API_NAME         = "sample-api"
          PLATFORM_COMMON           = local.api_internal
          PLATFORM_COMMON_NAME      = "sample-api"
          PLATFORM_INTEGRATION      = local.api_internal
          PLATFORM_INTEGRATION_NAME = "sample-api"
          PLATFORM_SHARED_URL       = ""
          PLATFORM_SHARED           = ""
          PLATFORM_AUTH_URL         = "https://${local.customer_domain}/auth"
          PLATFORM_AUTH             = ""
          PLATFORM_MODULE_A_URL     = var.enable_module_a ? "https://${local.customer_domain}/module-a" : ""
          PLATFORM_MODULE_B_URL     = var.enable_module_b ? "https://${local.customer_domain}/module-b" : ""
          PLATFORM_MODULE_A         = ""
          PLATFORM_MODULE_B         = ""
          MODULE_A                  = tostring(var.enable_module_a)
          MODULE_B                  = tostring(var.enable_module_b)
        }
      }
      auth = {
        enabled    = true
        port       = var.ui_basepath ? 3000 : 80     # 2.x Next.js→3000, 1.x nginx→80
        healthPath = var.ui_basepath ? "/auth" : "/" # basePath'li app probe /auth'ı yoklar
        image      = { repository = local.ui_images.auth, tag = local.ui_tags.auth, digest = lookup(var.image_digests, "ui-auth", "") }
        env = merge({
          MODULE_NAME               = "auth"
          URL                       = "https://${local.customer_domain}"
          PLATFORM_API              = local.api_internal
          PLATFORM_API_NAME         = "sample-api"
          PLATFORM_COMMON           = local.api_internal
          PLATFORM_COMMON_NAME      = "sample-api"
          PLATFORM_INTEGRATION      = local.api_internal
          PLATFORM_INTEGRATION_NAME = "sample-api"
          MODULE_A                  = tostring(var.enable_module_a)
          MODULE_B                  = tostring(var.enable_module_b)
        }, local.ui_url_env)
      }
      module-a = {
        enabled    = var.enable_module_a
        port       = var.ui_basepath ? 3000 : 80
        healthPath = var.ui_basepath ? "/module-a" : "/"
        image      = { repository = local.ui_images.module-a, tag = local.ui_tags.module-a, digest = lookup(var.image_digests, "ui-module-a", "") }
        env = merge({
          MODULE_NAME               = "module-a"
          URL                       = "https://${local.customer_domain}"
          PLATFORM_API              = local.api_internal
          PLATFORM_API_NAME         = "sample-api"
          PLATFORM_COMMON           = local.api_internal
          PLATFORM_COMMON_NAME      = "sample-api"
          PLATFORM_INTEGRATION      = local.api_internal
          PLATFORM_INTEGRATION_NAME = "sample-api"
          MODULE_A                  = tostring(var.enable_module_a)
          MODULE_B                  = tostring(var.enable_module_b)
        }, local.ui_url_env)
      }
      module-b = {
        enabled    = var.enable_module_b
        port       = var.ui_basepath ? 3000 : 80
        healthPath = var.ui_basepath ? "/module-b" : "/"
        image      = { repository = local.ui_images.module-b, tag = local.ui_tags.module-b, digest = lookup(var.image_digests, "ui-module-b", "") }
        env = merge({
          MODULE_NAME               = "module-b"
          URL                       = "https://${local.customer_domain}"
          PLATFORM_API              = local.api_internal
          PLATFORM_API_NAME         = "sample-api"
          PLATFORM_COMMON           = local.api_internal
          PLATFORM_COMMON_NAME      = "sample-api"
          PLATFORM_INTEGRATION      = local.api_internal
          PLATFORM_INTEGRATION_NAME = "sample-api"
          MODULE_A                  = tostring(var.enable_module_a)
          MODULE_B                  = tostring(var.enable_module_b)
        }, local.ui_url_env)
      }
      "module-c" = {
        enabled    = var.enable_module_c
        port       = var.ui_basepath ? 3000 : 80
        healthPath = var.ui_basepath ? "/module-c" : "/"
        image      = { repository = local.ui_images["module-c"], tag = local.ui_tags["module-c"], digest = lookup(var.image_digests, "ui-module-c", "") }
        env = merge({
          MODULE_NAME               = "module-c"
          URL                       = "https://${local.customer_domain}"
          PLATFORM_API              = local.api_internal
          PLATFORM_API_NAME         = "sample-api"
          PLATFORM_COMMON           = local.api_internal
          PLATFORM_COMMON_NAME      = "sample-api"
          PLATFORM_INTEGRATION      = local.api_internal
          PLATFORM_INTEGRATION_NAME = "sample-api"
          MODULE_A                  = tostring(var.enable_module_a)
          MODULE_B                  = tostring(var.enable_module_b)
          MODULE_C                  = tostring(var.enable_module_c)
        }, local.ui_url_env)
      }
    }

    replicaCount = var.ui_replicas
    rollout      = { maxSurge = var.reliability.max_surge, maxUnavailable = var.reliability.max_unavailable }
    ha           = var.reliability.topology == "ha"

    nextRuntimeSubstitution = var.ui_basepath

    priorityClassName = "platform-app-frontend"

    initContainers = var.enable_probes ? [
      {
        name    = "wait-for-api"
        image   = "busybox:1.37"
        command = ["sh", "-c", "until wget -q -O- http://sample-api:3001/health-check > /dev/null 2>&1; do echo 'waiting for api...'; sleep 3; done; echo 'api ready'"]
      }
    ] : []
  }
}

resource "helm_release" "ui" {
  count = var.platform_enabled && !var.platform_gitops_enabled ? 1 : 0

  name      = "sample-ui"
  chart     = var.helm_chart_ui
  namespace = kubernetes_namespace.this.metadata[0].name
  values    = [yamlencode(local.ui_helm_values)]

  wait          = true
  timeout       = 600 # wait-for-api init container + image pull süresi için artırıldı
  force_update  = false
  recreate_pods = false



  depends_on = [kubectl_manifest.external_secret, terraform_data.policy_guard,
    kubernetes_secret.platform_secrets,
    kubernetes_secret.dockerhub_creds,
    helm_release.api,
  ]
}

resource "kubectl_manifest" "vpa_ui" {
  count = var.platform_enabled && var.vpa_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "autoscaling.k8s.io/v1"
    kind       = "VerticalPodAutoscaler"
    metadata = {
      name      = "sample-ui-vpa"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      targetRef = {
        apiVersion = "apps/v1"
        kind       = "Deployment"
        name       = "sample-ui"
      }
      updatePolicy = {
        updateMode = "Auto"
      }
      resourcePolicy = {
        containerPolicies = [{
          containerName = "*"
          minAllowed = {
            cpu    = "10m"
            memory = "32Mi"
          }
          maxAllowed = {
            cpu    = "500m"
            memory = "256Mi"
          }
          controlledResources = ["cpu", "memory"]
        }]
      }
    }
  })

  depends_on = [kubectl_manifest.external_secret, terraform_data.policy_guard, helm_release.ui]
}
