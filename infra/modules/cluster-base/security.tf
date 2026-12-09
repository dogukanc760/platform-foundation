
resource "helm_release" "crowdsec" {
  count = var.crowdsec_enabled ? 1 : 0

  name             = "crowdsec"
  repository       = "https://crowdsecurity.github.io/helm-charts"
  chart            = "crowdsec"
  version          = var.crowdsec_chart_version
  namespace        = "crowdsec"
  create_namespace = true

  values = [yamlencode({
    lapi = {
      replicas = 1
      resources = {
        requests = { cpu = "50m", memory = "128Mi" }
        limits   = { cpu = "200m", memory = "256Mi" }
      }
      service = {
        type = "NodePort"
      }
    }

    agent = {
      replicas = 1
      resources = {
        requests = { cpu = "50m", memory = "128Mi" }
        limits   = { cpu = "200m", memory = "256Mi" }
      }

      env = [
        {
          name  = "COLLECTIONS"
          value = "crowdsecurity/nginx crowdsecurity/http-cve crowdsecurity/base-http-scenarios"
        },
        {
          name  = "DISABLE_ONLINE_API"
          value = tostring(!var.crowdsec_capi_enabled)
        }
      ]

      additionalAcquisition = [
        {
          source         = "loki"
          url            = "http://loki.monitoring.svc:3100"
          query          = "{namespace=\"ingress-nginx\"}"
          labels         = { type = "nginx" }
          wait_for_ready = "10s"
        }
      ]
    }
  })]

  wait    = true
  timeout = 300
}

