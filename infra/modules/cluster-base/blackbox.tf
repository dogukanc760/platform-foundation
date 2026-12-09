
resource "helm_release" "blackbox_exporter" {
  count = var.enable_monitoring ? 1 : 0

  name       = "blackbox-exporter"
  namespace  = "monitoring"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "prometheus-blackbox-exporter"
  version    = "8.17.0" # ⚠️ pilotta `helm search repo prometheus-community/prometheus-blackbox-exporter` ile teyit/güncelle

  values = [yamlencode({
    fullnameOverride  = "prometheus-blackbox-exporter"
    priorityClassName = "platform-low-priority"

    image = {
      registry   = "docker.io"
      repository = "prom/blackbox-exporter"
      tag        = "v0.25.0"
    }

    resources = {
      requests = { cpu = "10m", memory = "24Mi" }
      limits   = { cpu = "50m", memory = "64Mi" }
    }

    config = {
      modules = {
        http_2xx = {
          prober  = "http"
          timeout = "5s"
          http = {
            method                = "GET"
            follow_redirects      = true # / → 302 /auth → 200 zincirini takip et
            fail_if_not_ssl       = true # HTTPS bekliyoruz
            preferred_ip_protocol = "ip4"
            valid_status_codes    = [] # boş = yalnız 2xx başarı sayılır
          }
        }
      }
    }
  })]

  depends_on = [helm_release.kube_prometheus_stack]
}
