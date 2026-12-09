
resource "helm_release" "tempo" {
  count = var.enable_observability && var.enable_profiling ? 1 : 0

  name             = "tempo"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "tempo"
  version          = "1.10.3"
  namespace        = "monitoring"
  create_namespace = false

  values = [yamlencode({
    priorityClassName = "platform-low-priority"

    tempo = {
      retention = "72h"

      receivers = {
        otlp = {
          protocols = {
            grpc = { endpoint = "0.0.0.0:4317" }
            http = { endpoint = "0.0.0.0:4318" }
          }
        }
      }

      storage = {
        trace = {
          backend = "local"
          local   = { path = "/var/tempo/traces" }
          wal     = { path = "/var/tempo/wal" }
        }
      }
    }

    persistence = {
      enabled     = true
      size        = var.tempo_storage
      accessModes = ["ReadWriteOnce"]
    }

    serviceMonitor = {
      enabled  = true
      interval = "30s"
    }
  })]

  wait    = true
  timeout = 300

  depends_on = [helm_release.kube_prometheus_stack]
}

resource "helm_release" "beyla" {
  count = var.enable_observability ? 1 : 0

  name             = "beyla"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "beyla"
  version          = "1.16.0"
  namespace        = "monitoring"
  create_namespace = false

  values = [yamlencode({
    hostPID           = true
    hostNetwork       = false
    priorityClassName = "platform-low-priority"

    securityContext = { privileged = true }

    serviceMonitor = {
      enabled  = true
      interval = "30s"
      port     = "prometheus"
    }

    resources = {
      requests = { cpu = "100m", memory = "128Mi" }
      limits   = { cpu = "500m", memory = "512Mi" }
    }

    tolerations = [{ operator = "Exists", effect = "NoSchedule" }]

    config = {
      data = {
        attributes = {
          kubernetes = {
            enable = true
          }
        }

        discovery = {
          instrument = [
            {
              k8s_namespace = "*"
              open_ports    = "3001"
            },
            {
              k8s_namespace = "*"
              open_ports    = "1521"
            }
          ]
        }

        routes = {
          unmatched = "heuristic"
        }

        network = {
          enable = true
        }

        otel_traces_export = {
          protocol = "grpc"
          endpoint = "http://tempo.monitoring.svc.cluster.local:4317"
        }

        prometheus_export = {
          port = 9410
          path = "/metrics"
          features = [
            "application",
            "application_process",
            "network"
          ]
        }
      }
    }
  })]

  wait    = true
  timeout = 300

  depends_on = [helm_release.tempo]
}

resource "helm_release" "pyroscope" {
  count = var.enable_observability && var.enable_profiling ? 1 : 0

  name             = "pyroscope"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "pyroscope"
  version          = "1.7.1"
  namespace        = "monitoring"
  create_namespace = false

  values = [yamlencode({
    priorityClassName = "platform-low-priority"

    persistence = {
      enabled     = true
      size        = var.pyroscope_storage
      accessModes = ["ReadWriteOnce"]
    }

    serviceMonitor = {
      enabled = true
    }
  })]

  wait    = true
  timeout = 300

  depends_on = [helm_release.kube_prometheus_stack]
}

resource "helm_release" "alloy" {
  count = var.enable_observability && var.enable_profiling ? 1 : 0

  name             = "alloy"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "alloy"
  version          = "0.9.2"
  namespace        = "monitoring"
  create_namespace = false

  values = [
    yamlencode({
      controller        = { type = "daemonset" }
      hostPID           = true
      priorityClassName = "platform-low-priority"
      securityContext   = { privileged = true }

      resources = {
        requests = { cpu = "100m", memory = "128Mi" }
        limits   = { cpu = "300m", memory = "256Mi" }
      }

      tolerations = [{ operator = "Exists", effect = "NoSchedule" }]
    }),
    <<-ALLOY_VALUES
      alloy:
        configMap:
          content: |
            discovery.kubernetes "pods" {
              role = "pod"
            }

            discovery.relabel "platform_pods" {
              targets = discovery.kubernetes.pods.targets

              rule {
                source_labels = ["__meta_kubernetes_pod_label_app"]
                regex         = "sample-api|sample-ui"
                action        = "keep"
              }

              rule {
                source_labels = ["__meta_kubernetes_namespace"]
                target_label  = "namespace"
              }

              rule {
                source_labels = ["__meta_kubernetes_pod_name"]
                target_label  = "pod"
              }
            }

            pyroscope.ebpf "platform" {
              forward_to       = [pyroscope.write.local.receiver]
              targets          = discovery.relabel.platform_pods.output
              collect_interval = "15s"
            }

            pyroscope.write "local" {
              endpoint {
                url = "http://pyroscope.monitoring.svc.cluster.local:4040"
              }
            }
    ALLOY_VALUES
  ]

  wait    = true
  timeout = 300

  depends_on = [helm_release.pyroscope]
}

resource "kubectl_manifest" "calico_deny_audit_log" {
  count = var.enable_observability && !var.hubble_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "projectcalico.org/v3"
    kind       = "GlobalNetworkPolicy"
    metadata = {
      name = "audit-deny-log"
    }
    spec = {
      order = 9999

      selector = "all()"

      types = ["Ingress", "Egress"]

      ingress = [
        {
          action = "Log"
          metadata = {
            annotations = {
              "direction" = "ingress"
            }
          }
        },
        { action = "Pass" }
      ]

      egress = [
        {
          action = "Log"
          metadata = {
            annotations = {
              "direction" = "egress"
            }
          }
        },
        { action = "Pass" }
      ]
    }
  })
}

resource "kubernetes_config_map" "grafana_datasource_tempo" {
  count = var.enable_observability ? 1 : 0

  metadata {
    name      = "grafana-datasource-tempo"
    namespace = "monitoring"
    labels = {
      grafana_datasource = "1"
    }
  }

  data = {
    "tempo-datasource.yaml" = yamlencode({
      apiVersion = 1
      datasources = [{
        name      = "Tempo"
        type      = "tempo"
        uid       = "tempo"
        url       = "http://tempo.monitoring.svc.cluster.local:3100"
        access    = "proxy"
        isDefault = false

        jsonData = {
          tracesToLogsV2 = {
            datasourceUid   = "loki"
            filterByTraceID = true
            filterBySpanID  = false
            customQuery     = false
          }

          tracesToMetrics = {
            datasourceUid = "prometheus"
            tags = [
              { key = "service.name", value = "service" },
              { key = "k8s.namespace.name", value = "namespace" }
            ]
          }

          serviceMap = {
            datasourceUid = "prometheus"
          }

          nodeGraph = {
            enabled = true
          }

          lokiSearch = {
            datasourceUid = "loki"
          }
        }
      }]
    })
  }

  depends_on = [helm_release.tempo]
}

resource "kubernetes_config_map" "grafana_datasource_pyroscope" {
  count = var.enable_observability ? 1 : 0

  metadata {
    name      = "grafana-datasource-pyroscope"
    namespace = "monitoring"
    labels = {
      grafana_datasource = "1"
    }
  }

  data = {
    "pyroscope-datasource.yaml" = yamlencode({
      apiVersion = 1
      datasources = [{
        name   = "Pyroscope"
        type   = "grafana-pyroscope-datasource"
        uid    = "pyroscope"
        url    = "http://pyroscope.monitoring.svc.cluster.local:4040"
        access = "proxy"

        jsonData = {
          backendType = "pyroscope"
        }
      }]
    })
  }

  depends_on = [helm_release.pyroscope]
}
