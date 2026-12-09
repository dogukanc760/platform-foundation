
resource "kubectl_manifest" "blackbox_probe" {
  count = var.platform_enabled && var.enable_monitoring ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "Probe"
    metadata = {
      name      = "platform-blackbox"
      namespace = local.ns
      labels = {
        release = "kube-prometheus-stack" # operator probeSelector bu label'ı arar
      }
    }
    spec = {
      jobName  = "platform-blackbox"
      interval = "60s"
      module   = "http_2xx"
      prober = {
        url = "prometheus-blackbox-exporter.monitoring.svc:9115"
      }
      targets = {
        staticConfig = {
          static = ["https://${local.customer_domain}/"]
          labels = {
            customer = var.customer_name
          }
        }
      }
    }
  })
}

resource "kubectl_manifest" "blackbox_alerts" {
  count = var.platform_enabled && var.enable_monitoring ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "platform-blackbox-alerts"
      namespace = local.ns
      labels = {
        role    = "alert-rules"
        release = "kube-prometheus-stack"
      }
    }
    spec = {
      groups = [
        {
          name = "platform.blackbox.${var.customer_name}"
          rules = [
            {
              alert  = "ProbeFailed"
              expr   = "probe_success{customer=\"${var.customer_name}\"} == 0"
              for    = "3m"
              labels = { severity = "critical", category = "availability" }
              annotations = {
                summary     = "${local.customer_domain} dışarıdan erişilemiyor"
                description = "blackbox probe_success=0 (3dk+). ingress/app down, DNS ya da TLS reddi olabilir. Kök URL 2xx dönmüyor."
              }
            },
            {
              alert  = "ProbeSSLCertExpiringSoon"
              expr   = "probe_ssl_earliest_cert_expiry{customer=\"${var.customer_name}\"} - time() < 1209600" # 14g
              for    = "1h"
              labels = { severity = "warning", category = "cert" }
              annotations = {
                summary     = "${local.customer_domain} TLS sertifikası <14 gün"
                description = "Public endpoint'te SERVE EDİLEN cert 14 günden az geçerli. cert-manager yenilemesi gerçekten yansımış mı kontrol et (stale secret / shared-host gölgeleme)."
              }
            },
            {
              alert  = "ProbeSSLCertExpired"
              expr   = "probe_ssl_earliest_cert_expiry{customer=\"${var.customer_name}\"} - time() <= 0"
              for    = "5m"
              labels = { severity = "critical", category = "cert" }
              annotations = {
                summary     = "${local.customer_domain} TLS sertifikası DOLMUŞ"
                description = "Public endpoint süresi geçmiş cert serve ediyor. Kullanıcılar TLS hatası alıyor."
              }
            },
          ]
        },
      ]
    }
  })

  depends_on = [kubectl_manifest.blackbox_probe]
}
