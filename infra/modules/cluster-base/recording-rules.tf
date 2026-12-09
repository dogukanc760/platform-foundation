
resource "kubectl_manifest" "recording_rules" {
  count = var.enable_monitoring ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "platform-recording-slo"
      namespace = "monitoring"
      labels = {
        role    = "alert-rules"
        release = "kube-prometheus-stack"
      }
    }
    spec = {
      groups = [
        {
          name     = "platform.red.recording"
          interval = "30s"
          rules = [
            {
              record = "namespace:http_requests:rate5m"
              expr   = "sum by (namespace) (rate(http_server_request_duration_seconds_count[5m]))"
            },
            {
              record = "namespace:http_request_duration:p95_5m"
              expr   = "histogram_quantile(0.95, sum by (namespace, le) (rate(http_server_request_duration_seconds_bucket[5m])))"
            },
            {
              record = "namespace:http_request_duration:p99_5m"
              expr   = "histogram_quantile(0.99, sum by (namespace, le) (rate(http_server_request_duration_seconds_bucket[5m])))"
            },
            {
              record = "namespace:http_errors:ratio_rate5m"
              expr   = "sum by (namespace) (rate(http_server_request_duration_seconds_count{http_response_status_code=~\"5..\"}[5m])) / sum by (namespace) (rate(http_server_request_duration_seconds_count[5m]))"
            },
            {
              record = "namespace:http_errors:ratio_rate30m"
              expr   = "sum by (namespace) (rate(http_server_request_duration_seconds_count{http_response_status_code=~\"5..\"}[30m])) / sum by (namespace) (rate(http_server_request_duration_seconds_count[30m]))"
            },
            {
              record = "namespace:http_errors:ratio_rate1h"
              expr   = "sum by (namespace) (rate(http_server_request_duration_seconds_count{http_response_status_code=~\"5..\"}[1h])) / sum by (namespace) (rate(http_server_request_duration_seconds_count[1h]))"
            },
            {
              record = "namespace:http_errors:ratio_rate6h"
              expr   = "sum by (namespace) (rate(http_server_request_duration_seconds_count{http_response_status_code=~\"5..\"}[6h])) / sum by (namespace) (rate(http_server_request_duration_seconds_count[6h]))"
            },
          ]
        },
        {
          name = "platform.slo.burn"
          rules = [
            {
              alert  = "ErrorBudgetBurnFast"
              expr   = "namespace:http_errors:ratio_rate1h > (14.4 * 0.001) and namespace:http_errors:ratio_rate5m > (14.4 * 0.001)"
              for    = "2m"
              labels = { severity = "critical", category = "slo" }
              annotations = {
                summary     = "{{ $labels.namespace }}: SLO error-budget HIZLI yanıyor (14.4x)"
                description = "Son 1s + 5dk hata oranı %99.9 SLO'nun 14.4 katı üstünde. Bu hızda aylık budget ~2 günde tükenir."
              }
            },
            {
              alert  = "ErrorBudgetBurnSlow"
              expr   = "namespace:http_errors:ratio_rate6h > (6 * 0.001) and namespace:http_errors:ratio_rate30m > (6 * 0.001)"
              for    = "15m"
              labels = { severity = "warning", category = "slo" }
              annotations = {
                summary     = "{{ $labels.namespace }}: SLO error-budget yavaş yanıyor (6x)"
                description = "Son 6s + 30dk hata oranı SLO'nun 6 katı üstünde. Yavaş ama sürekli budget tüketimi."
              }
            },
          ]
        },
      ]
    }
  })
}
