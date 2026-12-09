
locals {
  api_cpu_millis   = endswith(var.api_cpu_limit, "m") ? tonumber(trimsuffix(var.api_cpu_limit, "m")) : tonumber(var.api_cpu_limit) * 1000
  api_worker_count = max(1, floor(local.api_cpu_millis / 1000))

  probe_liveness = {
    tcpSocket           = { port = 3001 }
    initialDelaySeconds = 30
    periodSeconds       = 10
    failureThreshold    = 3
    timeoutSeconds      = 5
  }

  probe_readiness = {
    httpGet             = { path = "/health-check", port = 3001 }
    initialDelaySeconds = 15
    periodSeconds       = 5
    failureThreshold    = 3
    successThreshold    = 1
    timeoutSeconds      = 5
  }

  probe_startup = {
    httpGet             = { path = "/health-check", port = 3001 }
    initialDelaySeconds = 10
    periodSeconds       = 10
    failureThreshold    = 60
    timeoutSeconds      = 5
  }

  probe_yaml = yamlencode(var.enable_probes ? {
    livenessProbe  = local.probe_liveness
    readinessProbe = local.probe_readiness
    startupProbe   = local.probe_startup
    } : {
    livenessProbe  = null
    readinessProbe = null
    startupProbe   = null
  })

  api_base_values = {
    replicaCount            = var.api_replicas
    minReadySeconds         = var.reliability.min_ready_seconds
    progressDeadlineSeconds = var.reliability.progress_deadline_seconds
    podDisruptionBudget     = { enabled = var.reliability.topology == "ha", minAvailable = 1 }

    image = {
      repository = var.api_image_repo
      tag        = var.api_image_tag
      digest     = lookup(var.image_digests, "api", "")
      pullPolicy = "Always"
    }

    imagePullSecrets = [{ name = "registry-credentials" }]

    priorityClassName = "platform-app-standard"

    initContainers = [
      {
        resources = { requests = { cpu = "10m", memory = "16Mi", "ephemeral-storage" = "16Mi" }, limits = { cpu = "100m", memory = "32Mi", "ephemeral-storage" = "64Mi" } }
        name      = "wait-for-redis"
        image     = lookup(var.image_digests, "api-init", "") != "" ? "busybox@${var.image_digests["api-init"]}" : "busybox:1.37"
        command   = ["sh", "-c", "for i in $(seq 1 60); do nc -z ${local.redis_host} ${local.redis_port} && exit 0; sleep 2; done; exit 1"]
      }
    ]

    service = {
      type = "ClusterIP"
      port = 3001
    }

    resources = {
      requests = {
        cpu                 = var.api_cpu_request
        memory              = var.api_memory_request
        "ephemeral-storage" = var.reliability.ephemeral_request
      }
      limits = {
        cpu                 = var.api_cpu_limit
        memory              = var.api_memory_limit
        "ephemeral-storage" = var.reliability.ephemeral_limit
      }
    }

    envFromSecret    = "platform-secrets"
    envFromConfigMap = "platform-runtime"

    extraEnv = [
      {
        name  = "NODE_ENV"
        value = var.environment == "dev" ? "dev" : "production"
      },
      {
        name  = "WEB_CONCURRENCY"
        value = tostring(local.api_worker_count)
      }
    ]

    strategy = {
      type = "RollingUpdate"
      rollingUpdate = {
        maxSurge       = var.reliability.max_surge
        maxUnavailable = var.reliability.max_unavailable
      }
    }

    terminationGracePeriodSeconds = 30

    topologySpreadConstraints = [
      {
        maxSkew           = 1
        topologyKey       = "kubernetes.io/hostname"
        whenUnsatisfiable = var.reliability.topology == "ha" ? "DoNotSchedule" : "ScheduleAnyway"
        labelSelector = {
          matchLabels = { "app.kubernetes.io/name" = "sample-api", "app.kubernetes.io/instance" = "sample-api" }
        }
      }
    ]

    hpa = {
      enabled     = var.hpa_enabled
      minReplicas = var.hpa_min_replicas
      maxReplicas = var.hpa_max_replicas
      targetCPU   = var.hpa_target_cpu
      behavior = {
        scaleUp = {
          stabilizationWindowSeconds = 30
          policies                   = [{ type = "Pods", value = 2, periodSeconds = 30 }]
        }
        scaleDown = {
          stabilizationWindowSeconds = 300
          policies                   = [{ type = "Pods", value = 1, periodSeconds = 120 }]
        }
      }
    }

    serviceMonitor = {
      enabled  = true
      interval = "30s"
      path     = "/metrics"
    }
  }
}

resource "helm_release" "api" {
  count = var.platform_enabled && !var.platform_gitops_enabled ? 1 : 0

  name      = "sample-api"
  chart     = var.helm_chart_api
  namespace = kubernetes_namespace.this.metadata[0].name

  values = [yamlencode(local.api_base_values), local.probe_yaml]

  wait          = true
  timeout       = 900
  force_update  = false
  recreate_pods = false



  depends_on = [kubectl_manifest.external_secret, terraform_data.policy_guard,
    kubernetes_secret.platform_secrets,
    kubernetes_secret.dockerhub_creds,
    helm_release.redis,
  ]
}

resource "kubectl_manifest" "vpa_api" {
  count = var.platform_enabled && var.vpa_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "autoscaling.k8s.io/v1"
    kind       = "VerticalPodAutoscaler"
    metadata = {
      name      = "sample-api-vpa"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      targetRef = {
        apiVersion = "apps/v1"
        kind       = "Deployment"
        name       = "sample-api"
      }
      updatePolicy = {
        updateMode = "Off"
      }
      resourcePolicy = {
        containerPolicies = [{
          containerName = "*"
          minAllowed = {
            cpu                 = var.api_cpu_request
            memory              = var.api_memory_request
            "ephemeral-storage" = var.reliability.ephemeral_request
          }
          maxAllowed = {
            cpu                 = var.api_cpu_limit
            memory              = var.api_memory_limit
            "ephemeral-storage" = var.reliability.ephemeral_limit
          }
          controlledResources = ["cpu", "memory"]
        }]
      }
    }
  })

  depends_on = [kubectl_manifest.external_secret, terraform_data.policy_guard, helm_release.api]
}
