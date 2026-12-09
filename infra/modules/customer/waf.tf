
resource "kubectl_manifest" "waf_proxy_deployment" {
  count = var.platform_enabled && var.waf_enabled ? 1 : 0 # sample-api önündeki WAF proxy

  yaml_body = yamlencode({
    apiVersion = "apps/v1"
    kind       = "Deployment"
    metadata = {
      name      = "platform-waf-proxy"
      namespace = kubernetes_namespace.this.metadata[0].name
      labels = {
        "app.kubernetes.io/name"       = "platform-waf-proxy"
        "app.kubernetes.io/managed-by" = "terraform"
      }
    }
    spec = {
      replicas = var.reliability.waf_replicas
      strategy = { type = "RollingUpdate", rollingUpdate = { maxSurge = 1, maxUnavailable = 0 } }
      selector = { matchLabels = { app = "platform-waf-proxy" } }
      template = {
        metadata = { labels = { app = "platform-waf-proxy" } }
        spec = {
          priorityClassName = "platform-app-standard"
          topologySpreadConstraints = var.reliability.topology == "ha" ? [{
            maxSkew       = 1, topologyKey = "kubernetes.io/hostname", whenUnsatisfiable = "DoNotSchedule",
            labelSelector = { matchLabels = { app = "platform-waf-proxy" } }
          }] : []
          containers = [{
            name  = "waf-proxy"
            image = lookup(var.image_digests, "waf", "") != "" ? "owasp/modsecurity-crs@${var.image_digests["waf"]}" : "owasp/modsecurity-crs:${var.waf_image_tag}"
            securityContext = {
              allowPrivilegeEscalation = false
              seccompProfile           = { type = "RuntimeDefault" }
            }
            ports = [{ containerPort = 8080 }]
            env = [
              { name = "PARANOIA", value = tostring(var.waf_paranoia_level) },
              { name = "ANOMALY_INBOUND", value = "5" },
              { name = "MODSEC_RULE_ENGINE", value = var.waf_mode == "blocking" ? "On" : "DetectionOnly" },
              { name = "MODSEC_AUDIT_LOG", value = "/dev/stdout" },
              { name = "MODSEC_AUDIT_LOG_FORMAT", value = "JSON" },
              { name = "MODSEC_AUDIT_LOG_PARTS", value = "AHZ" },
              { name = "MODSEC_REQ_BODY_LIMIT", value = "52428800" },
              { name = "MODSEC_REQ_BODY_NOFILES_LIMIT", value = "52428800" },
              { name = "NGINX_CLIENT_MAX_BODY_SIZE", value = "50m" },
              { name = "BACKEND", value = "http://sample-api:3001" },
              { name = "PORT", value = "8080" },
            ]
            resources = {
              requests = { cpu = "20m", memory = "64Mi", "ephemeral-storage" = "64Mi" }
              limits   = { cpu = "250m", memory = "192Mi", "ephemeral-storage" = "512Mi" }
            }
            readinessProbe = { httpGet = { path = "/healthz", port = 8080 }, initialDelaySeconds = 5, periodSeconds = 5, timeoutSeconds = 2 }
            livenessProbe = {
              tcpSocket           = { port = 8080 }
              initialDelaySeconds = 15
              periodSeconds       = 20
            }
          }]
        }
      }
    }
  })

  depends_on = [helm_release.api]
}

resource "kubectl_manifest" "waf_proxy_service" {
  count = var.platform_enabled && var.waf_enabled ? 1 : 0 # sample-api önündeki WAF proxy

  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "Service"
    metadata = {
      name      = "platform-waf-proxy"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      selector = { app = "platform-waf-proxy" }
      ports    = [{ port = 80, targetPort = 8080 }]
    }
  })

  depends_on = [kubectl_manifest.waf_proxy_deployment]
}

resource "kubectl_manifest" "waf_pdb" {
  count = var.platform_enabled && var.waf_enabled && var.reliability.topology == "ha" ? 1 : 0
  yaml_body = yamlencode({ apiVersion = "policy/v1", kind = "PodDisruptionBudget",
    metadata = { name = "platform-waf", namespace = kubernetes_namespace.this.metadata[0].name },
  spec = { minAvailable = 1, selector = { matchLabels = { app = "platform-waf-proxy" } } } })
  depends_on = [kubectl_manifest.waf_proxy_deployment]
}
