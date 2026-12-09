
resource "kubernetes_config_map" "fleet_overview_dashboard" {
  count = var.enable_monitoring ? 1 : 0

  metadata {
    name      = "platform-fleet-overview-dashboard"
    namespace = "monitoring"
    labels    = { grafana_dashboard = "1" }
  }

  data = {
    "platform-fleet-overview.json" = jsonencode({
      title         = "Platform — Fleet & Güvenlik Overview"
      uid           = "platform-fleet"
      schemaVersion = 39
      editable      = true
      time          = { from = "now-6h", to = "now" }
      templating    = { list = [] }
      panels = [
        {
          title      = "Dış Erişim (blackbox probe_success)", type = "stat", id = 1
          gridPos    = { h = 6, w = 8, x = 0, y = 0 }
          datasource = "Prometheus"
          fieldConfig = { defaults = { mappings = [
            { type = "value", options = { "0" = { text = "DOWN", color = "red" }, "1" = { text = "UP", color = "green" } } }
          ] } }
          targets = [{ expr = "probe_success", legendFormat = "{{customer}}", refId = "A" }]
        },
        {
          title      = "TLS Cert — kalan gün", type = "table", id = 2
          gridPos    = { h = 6, w = 8, x = 8, y = 0 }
          datasource = "Prometheus"
          targets    = [{ expr = "(probe_ssl_earliest_cert_expiry - time()) / 86400", legendFormat = "{{customer}}", refId = "A", format = "table", instant = true }]
        },
        {
          title      = "Namespace sayısı (aktif)", type = "stat", id = 3
          gridPos    = { h = 6, w = 8, x = 16, y = 0 }
          datasource = "Prometheus"
          targets    = [{ expr = "count(kube_namespace_created{namespace=~\".+\"})", refId = "A" }]
        },
        {
          title      = "HTTP istek hızı (namespace)", type = "timeseries", id = 4
          gridPos    = { h = 8, w = 12, x = 0, y = 6 }
          datasource = "Prometheus"
          targets    = [{ expr = "namespace:http_requests:rate5m", legendFormat = "{{namespace}}", refId = "A" }]
        },
        {
          title       = "Hata oranı 5xx (namespace)", type = "timeseries", id = 5
          gridPos     = { h = 8, w = 12, x = 12, y = 6 }
          datasource  = "Prometheus"
          fieldConfig = { defaults = { unit = "percentunit", custom = { fillOpacity = 10 } } }
          targets     = [{ expr = "namespace:http_errors:ratio_rate5m", legendFormat = "{{namespace}}", refId = "A" }]
        },
        {
          title       = "p95 latency (namespace)", type = "timeseries", id = 6
          gridPos     = { h = 8, w = 12, x = 0, y = 14 }
          datasource  = "Prometheus"
          fieldConfig = { defaults = { unit = "s" } }
          targets     = [{ expr = "namespace:http_request_duration:p95_5m", legendFormat = "{{namespace}}", refId = "A" }]
        },
        {
          title      = "Ingress 5xx hızı", type = "timeseries", id = 7
          gridPos    = { h = 8, w = 12, x = 12, y = 14 }
          datasource = "Prometheus"
          targets    = [{ expr = "sum by (exported_namespace) (rate(nginx_ingress_controller_requests{status=~\"5..\"}[5m]))", legendFormat = "{{exported_namespace}}", refId = "A" }]
        },
        {
          title   = "GÜVENLİK: CrowdSec/WAF (N8/#7 sonrası dolar)", type = "text", id = 8
          gridPos = { h = 4, w = 24, x = 0, y = 22 }
          options = { mode = "markdown", content = "CrowdSec ban & WAF/ModSecurity block panelleri **N8/#7** (Loki ruler + CrowdSec ServiceMonitor) tamamlanınca eklenir. Şu an güvenlik sinyalleri: fraud `TrafficVolumeSpike` alert + blackbox probe (yukarıda)." }
        },
      ]
    })
  }
}
