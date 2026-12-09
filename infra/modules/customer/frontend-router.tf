
resource "kubernetes_config_map_v1" "ui_router" {
  count = var.platform_enabled && var.asset_router_enabled ? 1 : 0
  metadata {
    name      = "sample-ui-router-nginx"
    namespace = local.namespace
  }
  data = {
    "nginx.conf" = <<-EOT
      worker_processes auto;
      events { worker_connections 1024; }
      http {
        access_log off;
        resolver ${var.coredns_ip} valid=30s;
        map $http_referer $ui_app {
          default                   sample-ui-auth;
          "~*/module-c" sample-ui-module-c;
          "~*/module-a"                sample-ui-module-a;
          "~*/module-b"               sample-ui-module-b;
          "~*/auth"                 sample-ui-auth;
        }
        server {
          listen 80;
          location / {
            set $target "http://$ui_app.${local.namespace}.svc.cluster.local:80";
            proxy_pass $target;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Forwarded-Proto https;
            proxy_set_header X-Forwarded-Host $host;
            proxy_set_header Accept-Encoding "";
          }
        }
      }
    EOT
  }
}

resource "kubernetes_deployment_v1" "ui_router" {
  count = var.platform_enabled && var.asset_router_enabled ? 1 : 0
  metadata {
    name      = "sample-ui-router"
    namespace = local.namespace
    labels    = { app = "sample-ui-router" }
  }
  spec {
    replicas = var.reliability.topology == "ha" ? var.ui_replicas : 1
    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = var.reliability.max_surge
        max_unavailable = var.reliability.max_unavailable
      }
    }
    selector { match_labels = { app = "sample-ui-router" } }
    template {
      metadata {
        labels      = { app = "sample-ui-router" }
        annotations = { "checksum/config" = sha1(kubernetes_config_map_v1.ui_router[0].data["nginx.conf"]) }
      }
      spec {
        topology_spread_constraint {
          max_skew           = 1
          topology_key       = "kubernetes.io/hostname"
          when_unsatisfiable = var.reliability.topology == "ha" ? "DoNotSchedule" : "ScheduleAnyway"
          label_selector { match_labels = { app = "sample-ui-router" } }
        }
        container {
          name  = "nginx"
          image = lookup(var.image_digests, "ui-router", "") != "" ? "nginx@${var.image_digests["ui-router"]}" : "nginx:1.27-alpine"
          port { container_port = 80 }
          readiness_probe {
            tcp_socket { port = 80 }
            period_seconds = 5
          }
          liveness_probe {
            tcp_socket { port = 80 }
            period_seconds = 20
          }
          volume_mount {
            name       = "conf"
            mount_path = "/etc/nginx/nginx.conf"
            sub_path   = "nginx.conf"
          }
          resources {
            requests = { cpu = "20m", memory = "32Mi", "ephemeral-storage" = "32Mi" }
            limits   = { cpu = "200m", memory = "64Mi", "ephemeral-storage" = "128Mi" }
          }
        }
        volume {
          name = "conf"
          config_map { name = kubernetes_config_map_v1.ui_router[0].metadata[0].name }
        }
      }
    }
  }
}

resource "kubernetes_service_v1" "ui_router" {
  count = var.platform_enabled && var.asset_router_enabled ? 1 : 0
  metadata {
    name      = "sample-ui-router"
    namespace = local.namespace
  }
  spec {
    selector = { app = "sample-ui-router" }
    port {
      port        = 80
      target_port = 80
    }
  }
}

resource "kubernetes_ingress_v1" "ui_next" {
  count = var.platform_enabled && var.asset_router_enabled ? 1 : 0
  metadata {
    name      = "platform-ingress-next"
    namespace = local.namespace
    annotations = {
      "kubernetes.io/ingress.class"              = var.edge.ingress_class
      "nginx.ingress.kubernetes.io/ssl-redirect" = "true"
    }
  }
  spec {
    ingress_class_name = var.edge.ingress_class
    tls {
      hosts       = [local.customer_domain]
      secret_name = "platform-tls-${var.customer_name}"
    }
    rule {
      host = local.customer_domain
      http {
        path {
          path      = "/_next"
          path_type = "Prefix"
          backend {
            service {
              name = "sample-ui-router"
              port { number = 80 }
            }
          }
        }
      }
    }
  }
  depends_on = [kubernetes_service_v1.ui_router]
}
