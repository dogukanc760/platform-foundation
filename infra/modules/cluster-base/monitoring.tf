
resource "helm_release" "kube_prometheus_stack" {
  count = var.enable_monitoring ? 1 : 0

  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "67.9.0"
  namespace        = "monitoring"
  create_namespace = true

  values = [yamlencode({
    defaultRules = {
      create = true
    }

    grafana = {
      adminPassword     = var.secrets_mode == "external" ? null : var.grafana_admin_password
      admin             = var.secrets_mode == "external" ? { existingSecret = "grafana-admin", userKey = "username", passwordKey = "password" } : {} # gitleaks:allow -- Secret key names only, not credential values
      priorityClassName = "platform-low-priority"

      ingress = {
        enabled = false
      }

      additionalDataSources = [
        {
          name      = "Loki"
          type      = "loki"
          uid       = "loki"
          url       = "http://loki.monitoring.svc:3100"
          access    = "proxy"
          isDefault = false
          jsonData = {
            derivedFields = [
              {
                datasourceUid   = "tempo"
                matcherRegex    = "\"trace_id\":\\s*\"([a-f0-9]+)\""
                name            = "TraceID"
                url             = "$${__value.raw}"
                urlDisplayLabel = "🔍 Trace'i Tempo'da Aç"
              },
              {
                datasourceUid   = "tempo"
                matcherRegex    = "traceparent=00-([a-f0-9]{32})-"
                name            = "TraceID-W3C"
                url             = "$${__value.raw}"
                urlDisplayLabel = "🔍 Trace'i Tempo'da Aç"
              }
            ]
          }
        }
      ]

      "grafana.ini" = {
        server = {
          domain              = var.grafana_domain
          root_url            = "https://${var.grafana_domain}/grafana"
          serve_from_sub_path = true
        }
      }

      sidecar = {
        dashboards = {
          enabled          = true
          label            = "grafana_dashboard"
          labelValue       = "1"
          searchNamespace  = "ALL"
          folderAnnotation = "grafana_folder"
          provider = {
            foldersFromFilesStructure = true
          }
        }
        datasources = {
          enabled         = true
          label           = "grafana_datasource"
          labelValue      = "1"
          searchNamespace = "ALL"
        }
      }

      deploymentStrategy = {
        type = "RollingUpdate"
      }

      dashboardProviders = {
        "dashboardproviders.yaml" = {
          apiVersion = 1
          providers = [
            {
              name            = "community"
              orgId           = 1
              folder          = "Community"
              type            = "file"
              disableDeletion = false
              editable        = true
              options = {
                path = "/var/lib/grafana/dashboards/community"
              }
            }
          ]
        }
      }

      dashboards = {
        community = {
          node-exporter-full = {
            gnetId     = 1860
            revision   = 37
            datasource = "Prometheus"
          }
          loki-stack-monitoring = {
            gnetId     = 14055
            revision   = 5
            datasource = "Prometheus"
          }
          blackbox-exporter-http = {
            gnetId     = 13659
            revision   = 1
            datasource = "Prometheus"
          }
          kubernetes-dashboard = {
            gnetId     = 15661
            revision   = 1
            datasource = "Prometheus"
          }
        }
      }
    }
    prometheus = {
      prometheusSpec = {
        priorityClassName = "platform-low-priority"
        retention         = var.prometheus_retention
        retentionSize     = var.prometheus_retention_size
        resources = {
          requests = { memory = var.prometheus_memory_request }
          limits = merge(
            { memory = var.prometheus_memory_limit },
            var.prometheus_cpu_limit != "" ? { cpu = var.prometheus_cpu_limit } : {}
          )
        }
        storageSpec = {
          volumeClaimTemplate = {
            spec = {
              accessModes = ["ReadWriteOnce"]
              resources = {
                requests = { storage = var.prometheus_storage }
              }
            }
          }
        }
        serviceMonitorSelectorNilUsesHelmValues = false
        podMonitorSelectorNilUsesHelmValues     = false
      }
    }
    alertmanager = {
      enabled = true
      alertmanagerSpec = {
        secrets           = var.cluster_alerting.enabled ? [var.cluster_alerting.existing_secret] : []
        priorityClassName = "platform-low-priority"
        alertmanagerConfigSelector = {
          matchLabels = {}
        }
        alertmanagerConfigNamespaceSelector = {
          matchLabels = {}
        }
      }
      config = {
        route = {
          receiver        = var.cluster_alerting.enabled ? "platform" : "default"
          group_wait      = "30s"
          group_interval  = "5m"
          repeat_interval = "4h"
          routes = [
            {
              receiver = "null"
              matchers = ["alertname = Watchdog"]
            }
          ]
        }
        receivers = concat(var.cluster_alerting.enabled ? [{ name = "platform", webhook_configs = [{ url_file = "/etc/alertmanager/secrets/${var.cluster_alerting.existing_secret}/url", send_resolved = true, max_alerts = 20 }] }] : [], [
          { name = "default" },
          { name = "null" }
        ])
        inhibit_rules = [
          {
            source_matchers = ["severity = critical"]
            target_matchers = ["severity =~ \"warning|info\""]
            equal           = ["namespace", "alertname"]
          },
          {
            source_matchers = ["severity = warning"]
            target_matchers = ["severity = info"]
            equal           = ["namespace", "alertname"]
          },
          {
            source_matchers = ["alertname = NodeNotReady"]
            target_matchers = ["severity =~ \"warning|critical\""]
            equal           = ["node"]
          },
        ]
      }
    }
    prometheusOperator = {
      priorityClassName = "platform-low-priority"
    }
    kubeStateMetrics = {
      priorityClassName = "platform-low-priority"
    }
    nodeExporter = {
      priorityClassName = "platform-low-priority"
    }
  })]

  wait    = true
  timeout = 1800 # kaynak-sıkışık node'da Prometheus TSDB/WAL reload uzun sürebilir (600→1800)

  depends_on = [helm_release.ingress_nginx]
}

resource "kubernetes_config_map" "platform_customer_dashboard" {
  count = var.enable_monitoring ? 1 : 0

  metadata {
    name      = "platform-customer-namespace-dashboard"
    namespace = "monitoring"
    labels = {
      grafana_dashboard = "1"
    }
    annotations = {
      grafana_folder = "platform"
    }
  }

  data = {
    "platform-customer-namespace.json" = file("${path.module}/dashboards/platform-customer-namespace.json")
  }

  depends_on = [helm_release.kube_prometheus_stack]
}

resource "helm_release" "loki_stack" {
  count = var.enable_monitoring && var.optional_components.loki ? 1 : 0

  name             = "loki"
  repository       = "https://grafana.github.io/helm-charts"
  chart            = "loki-stack"
  version          = "2.10.2"
  namespace        = "monitoring"
  create_namespace = true

  values = [yamlencode({
    loki = {
      persistence = {
        enabled = true
        size    = "50Gi"
      }
      priorityClassName = "platform-low-priority"
      isDefault         = false

      config = {
        compactor = {
          working_directory = "/data/loki/compactor"
          shared_store      = "filesystem"
          retention_enabled = true
        }
        limits_config = {
          retention_period = "720h"
        }
      }
    }
    promtail = {
      enabled           = true
      priorityClassName = "platform-low-priority"

      containerSecurityContext = {
        readOnlyRootFilesystem   = true
        allowPrivilegeEscalation = false
        capabilities = {
          drop = ["ALL"]
          add  = ["DAC_READ_SEARCH"]
        }
      }

      extraVolumes = [
        {
          name = "varlog"
          hostPath = {
            path = "/var/log"
          }
        }
      ]
      extraVolumeMounts = [
        {
          name      = "varlog"
          mountPath = "/var/log"
          readOnly  = true
        }
      ]
    }
    }), <<-YAML
promtail:
  config:
    snippets:
      extraScrapeConfigs: |
        - job_name: calico-deny-audit
          static_configs:
            - targets: [localhost]
              labels:
                job: calico-deny
                __path__: /var/log/syslog
          pipeline_stages:
            - match:
                selector: '{job="calico-deny"}'
                stages:
                  - regex:
                      expression: 'calico-packet:\s*IN=(?P<iface_in>\S*)\s*OUT=(?P<iface_out>\S*).*SRC=(?P<src_ip>[\d\.]+)\s*DST=(?P<dst_ip>[\d\.]+).*PROTO=(?P<proto>\S+)(\s*SPT=(?P<src_port>\d+))?(\s*DPT=(?P<dst_port>\d+))?'
                  - labels:
                      proto:
                      dst_port:
                      src_ip:
                      dst_ip:
            - match:
                selector: '{job="calico-deny"} !~ "calico-packet"'
                action: drop
YAML
  ]

  wait    = true
  timeout = 900 # Loki — kaynak-sıkışık node'da daha uzun bekle (300→900)

  depends_on = [helm_release.kube_prometheus_stack]
}

resource "kubernetes_ingress_v1" "grafana" {
  count = var.enable_monitoring ? 1 : 0

  metadata {
    name      = "grafana-ingress"
    namespace = "monitoring"
    annotations = {
      "kubernetes.io/ingress.class"              = var.edge.ingress_class
      "cert-manager.io/cluster-issuer"           = "letsencrypt-prod"
      "nginx.ingress.kubernetes.io/ssl-redirect" = "true"
    }
  }

  spec {
    ingress_class_name = var.edge.ingress_class

    tls {
      hosts       = [var.grafana_domain]
      secret_name = "grafana-tls"
    }

    rule {
      host = var.grafana_domain

      http {
        path {
          path      = "/grafana"
          path_type = "Prefix"
          backend {
            service {
              name = "kube-prometheus-stack-grafana"
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }

  depends_on = [helm_release.kube_prometheus_stack]
}
