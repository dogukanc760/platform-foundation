
locals {
  doh_proxy_ip = one(kubernetes_service.doh_proxy[*].spec[0].cluster_ip)

  cert_manager_extra_args = var.doh_proxy_enabled ? [
    "--dns01-recursive-nameservers-only",
    "--dns01-recursive-nameservers=${coalesce(local.doh_proxy_ip, "0.0.0.0")}:53",
  ] : []
}

resource "kubernetes_deployment" "doh_proxy" {
  count = var.doh_proxy_enabled ? 1 : 0

  metadata {
    name      = "doh-proxy"
    namespace = "kube-system"
    labels    = { app = "doh-proxy" }
  }
  spec {
    replicas = 1
    selector { match_labels = { app = "doh-proxy" } }
    template {
      metadata { labels = { app = "doh-proxy" } }
      spec {
        priority_class_name = "platform-system-critical"
        container {
          name  = "cloudflared"
          image = var.doh_proxy_image
          args = concat([
            "proxy-dns",
            "--address", "0.0.0.0",
            "--port", "5053",
          ], flatten([for u in var.doh_proxy_upstreams : ["--upstream", u]]))
          port {
            container_port = 5053
            protocol       = "UDP"
          }
          port {
            container_port = 5053
            protocol       = "TCP"
          }
          resources {
            requests = { cpu = "20m", memory = "32Mi" }
            limits   = { cpu = "100m", memory = "64Mi" }
          }
        }
      }
    }
  }
}

resource "kubernetes_service" "doh_proxy" {
  count = var.doh_proxy_enabled ? 1 : 0

  metadata {
    name      = "doh-proxy"
    namespace = "kube-system"
    labels    = { app = "doh-proxy" }
  }
  spec {
    selector = { app = "doh-proxy" }
    port {
      name        = "dns-udp"
      port        = 53
      protocol    = "UDP"
      target_port = 5053
    }
    port {
      name        = "dns-tcp"
      port        = 53
      protocol    = "TCP"
      target_port = 5053
    }
  }
}
