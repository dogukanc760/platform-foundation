
locals {
  hubble_on = var.hubble_enabled && var.enable_monitoring

  hubble_service_monitors = {
    cilium-agent = {
      match_labels = { "k8s-app" = "cilium" }
      port         = "metrics"
    }
    cilium-operator = {
      match_labels = { "io.cilium/app" = "operator", "name" = "cilium-operator" }
      port         = "metrics"
    }
    hubble-metrics = {
      match_labels = { "k8s-app" = "hubble" }
      port         = "hubble-metrics"
    }
  }
}

resource "kubectl_manifest" "hubble_service_monitor" {
  for_each = local.hubble_on ? local.hubble_service_monitors : {}

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "ServiceMonitor"
    metadata = {
      name      = each.key
      namespace = "kube-system"
      labels    = { release = "kube-prometheus-stack" }
    }
    spec = {
      selector          = { matchLabels = each.value.match_labels }
      namespaceSelector = { matchNames = ["kube-system"] }
      endpoints = [{
        port        = each.value.port
        interval    = "30s"
        path        = "/metrics"
        honorLabels = true
      }]
    }
  })
}

locals {
  hubble_ui_domain = "hubble-${var.grafana_domain}"
}

resource "kubernetes_ingress_v1" "hubble_ui" {
  count = local.hubble_on ? 1 : 0

  metadata {
    name      = "hubble-ui-host"
    namespace = "kube-system"
    annotations = {
      "kubernetes.io/ingress.class"              = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"           = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect" = "true"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [local.hubble_ui_domain]
      secret_name = "hubble-ui-tls"
    }

    rule {
      host = local.hubble_ui_domain
      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = "hubble-ui"
              port { number = 80 }
            }
          }
        }
      }
    }
  }
}

resource "kubernetes_config_map_v1_data" "hubble_ui_nginx" {
  count = local.hubble_on ? 1 : 0

  metadata {
    name      = "hubble-ui-nginx"
    namespace = "kube-system"
  }
  force = true

  data = {
    "nginx.conf" = <<-NGINX
      server {
          listen       8081;
          listen       [::]:8081;
          server_name  localhost;
          root /app;
          index index.html;
          client_max_body_size 1G;

          location / {
              proxy_set_header Host $host;
              proxy_set_header X-Real-IP $remote_addr;

              add_header Access-Control-Allow-Methods "GET, POST, PUT, HEAD, DELETE, OPTIONS";
              add_header Access-Control-Allow-Origin *;
              add_header Access-Control-Max-Age 1728000;
              add_header Access-Control-Expose-Headers content-length,grpc-status,grpc-message;
              add_header Access-Control-Allow-Headers range,keep-alive,user-agent,cache-control,content-type,content-transfer-encoding,x-accept-content-transfer-encoding,x-accept-response-streaming,x-user-agent,x-grpc-web,grpc-timeout;
              if ($request_method = OPTIONS) {
                  return 204;
              }

              location /api {
                  proxy_http_version 1.1;
                  proxy_pass_request_headers on;
                  proxy_hide_header Access-Control-Allow-Origin;
                  proxy_pass http://127.0.0.1:8090;
              }

              location / {
                  try_files $uri $uri/ /index.html /index.html;
              }

              location /healthz {
                  access_log off;
                  add_header Content-Type text/plain;
                  return 200 'ok';
              }
          }
      }
    NGINX
  }
}
