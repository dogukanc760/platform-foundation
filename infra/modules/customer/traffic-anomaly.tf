
resource "kubectl_manifest" "traffic_anomaly_rule" {
  count = var.platform_enabled && var.traffic_anomaly_enabled ? 1 : 0 # sample-api metriğine bağlı

  lifecycle {
    precondition {
      condition     = var.enable_observability
      error_message = "traffic_anomaly_enabled = true için enable_observability = true olmalı (Beyla verisi olmadan bu alert hep \"no data\" döner)."
    }
  }

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "platform-traffic-anomaly"
      namespace = local.ns
      labels = {
        role    = "alert-rules"
        release = "kube-prometheus-stack"
      }
    }
    spec = {
      groups = [
        {
          name = "platform.traffic.${var.customer_name}"
          rules = [
            {
              alert = "TrafficVolumeSpike"
              expr  = <<-PROMQL
                sum(rate(http_server_request_duration_seconds_count{
                  k8s_namespace_name="${local.ns}"
                }[5m]))
                >
                3 * avg_over_time(
                  sum(rate(http_server_request_duration_seconds_count{
                    k8s_namespace_name="${local.ns}"
                  }[5m]))[1h:5m]
                )
              PROMQL
              for   = "10m"
              labels = {
                severity  = "warning"
                category  = "security"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Olağandışı trafik hacmi artışı — ${var.customer_name}"
                description = "Son 5dk istek oranı, son 1 saatlik ortalamanın 3 katını aştı ({{ $value | humanize }} req/s). Hacimsel bir DDoS/anomali olabilir — CrowdSec/WAF loglarıyla çapraz kontrol edin."
              }
            }
          ]
        }
      ]
    }
  })
}
