
locals {
  alerting_enabled = var.slack_enabled && (var.secrets_mode == "external" || var.slack_webhook_url != "")

  distinct_security_channel = var.security_slack_channel != "" && var.security_slack_channel != var.slack_channel

  distinct_critical_channel = var.critical_slack_channel != "" && var.critical_slack_channel != var.slack_channel
}

resource "kubernetes_secret" "slack_webhook" {
  count = local.alerting_enabled && var.secrets_mode == "legacy" ? 1 : 0

  metadata {
    name      = "slack-webhook"
    namespace = local.ns
  }

  data = {
    url = var.slack_webhook_url
  }
}

resource "kubectl_manifest" "alertmanager_config" {
  count = local.alerting_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1alpha1"
    kind       = "AlertmanagerConfig"
    metadata = {
      name      = "slack-alerts"
      namespace = local.ns
      labels = {
        "alertmanagerConfig" = "slack"
      }
    }
    spec = {
      route = {
        receiver       = "slack"
        groupBy        = ["alertname", "severity"]
        groupWait      = "30s"
        groupInterval  = "5m"
        repeatInterval = "4h"
        continue       = false

        routes = concat(
          local.distinct_security_channel ? [
            {
              receiver = "slack-security"
              matchers = [{ name = "category", value = "security", matchType = "=" }]
              continue = false
            }
          ] : [],
          local.distinct_critical_channel ? [
            {
              receiver = "slack-critical"
              matchers = [{ name = "severity", value = "critical", matchType = "=" }]
              continue = false
            }
          ] : []
        )
      }

      receivers = concat([{
        name = "slack"
        slackConfigs = [{
          apiURL = {
            name = "slack-webhook"
            key  = "url"
          }

          channel      = var.slack_channel
          sendResolved = true
          iconEmoji    = ":platform:"

          title = "{{ if eq .Status \"resolved\" }}✅{{ else }}{{ if eq .CommonLabels.severity \"critical\" }}🔴{{ else if eq .CommonLabels.severity \"warning\" }}🟡{{ else if eq .CommonLabels.severity \"info\" }}🔵{{ else }}⚪{{ end }}{{ end }} [{{ .CommonLabels.severity | toUpper }}] {{ .CommonLabels.alertname }} — ${var.customer_name}"

          text = "{{ range .Alerts }}*{{ .Annotations.summary }}*\n{{ .Annotations.description }}\n*Namespace:* {{ .Labels.namespace }}{{ if .Labels.pod }}\n*Pod:* {{ .Labels.pod }}{{ end }}{{ if .Labels.container }}\n*Container:* {{ .Labels.container }}{{ end }}{{ if .Labels.image_tag }}\n*Image:* {{ .Labels.image_repo }}:{{ .Labels.image_tag }}{{ end }}\n*Zaman:* {{ .StartsAt.Format \"02 Jan 15:04:05\" }}\n────────────────────\n{{ end }}"

          color = "{{ if eq .Status \"resolved\" }}good{{ else }}{{ if eq .CommonLabels.severity \"critical\" }}danger{{ else if eq .CommonLabels.severity \"warning\" }}warning{{ else if eq .CommonLabels.severity \"info\" }}#2196F3{{ else }}#9E9E9E{{ end }}{{ end }}"

          footer = "Platform | ${var.customer_name}"
        }]
        }], local.distinct_security_channel ? [{
        name = "slack-security"
        slackConfigs = [{
          apiURL = {
            name = "slack-webhook"
            key  = "url"
          }

          channel      = var.security_slack_channel
          sendResolved = true
          iconEmoji    = ":rotating_light:"

          title = "🔒 [GÜVENLİK] {{ .CommonLabels.alertname }} — ${var.customer_name}"
          text  = "{{ range .Alerts }}*{{ .Annotations.summary }}*\n{{ .Annotations.description }}\n*Zaman:* {{ .StartsAt.Format \"02 Jan 15:04:05\" }}\n────────────────────\n{{ end }}"
          color = "danger"

          footer = "Platform Security | ${var.customer_name}"
        }]
        }] : [], local.distinct_critical_channel ? [{
        name = "slack-critical"
        slackConfigs = [{
          apiURL = {
            name = "slack-webhook"
            key  = "url"
          }

          channel      = var.critical_slack_channel
          sendResolved = true
          iconEmoji    = ":rotating_light:"

          title = "🔴 [KRİTİK] {{ .CommonLabels.alertname }} — ${var.customer_name}"
          text  = "{{ range .Alerts }}*{{ .Annotations.summary }}*\n{{ .Annotations.description }}\n*Namespace:* {{ .Labels.namespace }}{{ if .Labels.pod }}\n*Pod:* {{ .Labels.pod }}{{ end }}\n*Zaman:* {{ .StartsAt.Format \"02 Jan 15:04:05\" }}\n────────────────────\n{{ end }}"
          color = "danger"

          footer = "Platform Critical | ${var.customer_name}"
        }]
      }] : [])
    }
  })

  depends_on = [
    kubernetes_namespace.this,
    kubernetes_secret.slack_webhook,
  ]
}

resource "kubectl_manifest" "prometheus_rule" {
  count = var.platform_enabled && var.enable_monitoring ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "platform-alerts"
      namespace = local.ns
      labels = {
        role    = "alert-rules"
        release = "kube-prometheus-stack"
      }
    }
    spec = {
      groups = [

        {
          name = "platform.infra.${var.customer_name}"
          rules = [

            {
              alert = "CPUSpikeWarning"
              expr  = <<-PROMQL
                sum(rate(container_cpu_usage_seconds_total{namespace="${local.ns}",container!="",container!="POD"}[2m]))
                /
                sum(kube_pod_container_resource_limits{namespace="${local.ns}",resource="cpu"})
                > 0.70
              PROMQL
              for   = "3m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "CPU kullanımı yüksek — ${var.customer_name}"
                description = "CPU limit'in {{ $value | humanizePercentage }} kullanılıyor. Son 3 dakikadır %70 üzerinde."
              }
            },

            {
              alert = "CPUSpikeCritical"
              expr  = <<-PROMQL
                sum(rate(container_cpu_usage_seconds_total{namespace="${local.ns}",container!="",container!="POD"}[2m]))
                /
                sum(kube_pod_container_resource_limits{namespace="${local.ns}",resource="cpu"})
                > 0.85
              PROMQL
              for   = "5m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "CPU spike kritik — ${var.customer_name}"
                description = "CPU limit'in {{ $value | humanizePercentage }} kullanılıyor. Son 5 dakikadır %85 üzerinde. Throttling başlamış olabilir."
              }
            },

            {
              alert = "MemoryHighWarning"
              expr  = <<-PROMQL
                sum(container_memory_working_set_bytes{namespace="${local.ns}",container!="",container!="POD"})
                /
                sum(kube_pod_container_resource_limits{namespace="${local.ns}",resource="memory"})
                > 0.80
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Bellek kullanımı yüksek — ${var.customer_name}"
                description = "Memory limit'in {{ $value | humanizePercentage }} kullanılıyor. OOM riski var."
              }
            },

            {
              alert = "MemoryHighCritical"
              expr  = <<-PROMQL
                sum(container_memory_working_set_bytes{namespace="${local.ns}",container!="",container!="POD"})
                /
                sum(kube_pod_container_resource_limits{namespace="${local.ns}",resource="memory"})
                > 0.90
              PROMQL
              for   = "3m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Bellek kritik — ${var.customer_name}"
                description = "Memory limit'in {{ $value | humanizePercentage }} kullanılıyor. OOM Kill yakın."
              }
            },

            {
              alert = "OOMKilled"
              expr  = <<-PROMQL
                increase(kube_pod_container_status_last_terminated_reason{
                  namespace="${local.ns}",
                  reason="OOMKilled"
                }[5m]) > 0
              PROMQL
              for   = "0m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "OOM Kill — ${var.customer_name}"
                description = "Pod {{ $labels.pod }} / {{ $labels.container }} bellek limitini aşarak OOMKilled oldu."
              }
            },

            {
              alert = "PodCrashLoopBackOff"
              expr  = <<-PROMQL
                kube_pod_container_status_waiting_reason{
                  namespace="${local.ns}",
                  reason="CrashLoopBackOff"
                } == 1
              PROMQL
              for   = "2m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "CrashLoopBackOff — ${var.customer_name}"
                description = "Pod {{ $labels.pod }} CrashLoopBackOff durumunda. Logları kontrol edin."
              }
            },

            {
              alert = "PodHighRestartRate"
              expr  = <<-PROMQL
                increase(kube_pod_container_status_restarts_total{
                  namespace="${local.ns}"
                }[15m]) > 3
              PROMQL
              for   = "0m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Pod restart yüksek — ${var.customer_name}"
                description = "Pod {{ $labels.pod }} son 15 dakikada {{ $value }} kez restart etti."
              }
            },

            {
              alert = "PodNotReady"
              expr  = <<-PROMQL
                kube_pod_status_ready{
                  namespace="${local.ns}",
                  condition="true"
                } == 0
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Pod hazır değil — ${var.customer_name}"
                description = "Pod {{ $labels.pod }} 5 dakikadır Ready durumunda değil."
              }
            },

            {
              alert = "HPAAtMaxReplicas"
              expr  = <<-PROMQL
                kube_horizontalpodautoscaler_status_current_replicas{namespace="${local.ns}"}
                ==
                kube_horizontalpodautoscaler_spec_max_replicas{namespace="${local.ns}"}
              PROMQL
              for   = "10m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "HPA maksimumda — ${var.customer_name}"
                description = "HPA {{ $labels.horizontalpodautoscaler }} 10 dakikadır maksimum replica sayısında ({{ $value }}). Yük azalmıyor."
              }
            },

            {
              alert = "HPAScaleUp"
              expr  = <<-PROMQL
                delta(kube_horizontalpodautoscaler_status_current_replicas{
                  namespace="${local.ns}"
                }[5m]) > 0
              PROMQL
              for   = "0m"
              labels = {
                severity  = "info"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "HPA scale-up — ${var.customer_name}"
                description = "{{ $labels.horizontalpodautoscaler }} ölçeklendi: {{ $value }} replica eklendi."
              }
            }
          ]
        },

        {
          name = "platform.http.${var.customer_name}"
          rules = [

            {
              alert = "HighErrorRate5xx"
              expr  = <<-PROMQL
                sum(rate(http_server_request_duration_seconds_count{
                  k8s_namespace_name="${local.ns}",
                  http_response_status_code=~"5.."
                }[5m]))
                /
                sum(rate(http_server_request_duration_seconds_count{
                  k8s_namespace_name="${local.ns}"
                }[5m]))
                > 0.05
              PROMQL
              for   = "2m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Yüksek 5xx hata oranı — ${var.customer_name}"
                description = "HTTP isteklerinin {{ $value | humanizePercentage }}'i 5xx hatası döndürüyor."
              }
            },

            {
              alert = "HighLatencyP99"
              expr  = <<-PROMQL
                histogram_quantile(0.99,
                  sum(rate(http_server_request_duration_seconds_bucket{
                    k8s_namespace_name="${local.ns}"
                  }[5m])) by (le, http_route)
                ) > 3
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Yüksek HTTP latency — ${var.customer_name}"
                description = "{{ $labels.http_route }} endpoint p99 latency {{ $value | humanizeDuration }}. Eşik: 3s."
              }
            },

            {
              alert = "SlowDatabaseConnection"
              expr  = <<-PROMQL
                histogram_quantile(0.95,
                  sum(rate(db_client_operation_duration_seconds_bucket{
                    k8s_namespace_name="${local.ns}"
                  }[5m])) by (le)
                ) > 2
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "DB bağlantısı yavaş — ${var.customer_name}"
                description = "Veritabanı p95 bağlantı süresi {{ $value | humanizeDuration }}. Oracle pool veya sorgu sorunu olabilir."
              }
            }
          ]
        },

        {
          name = "platform.deploy.${var.customer_name}"
          rules = [

            {
              alert = "ImageDeployed"
              expr  = <<-PROMQL
                count(
                  kube_pod_container_info{
                    namespace="${local.ns}",
                    container="api"
                  }
                ) by (image, image_id)
                > 0
                unless
                (
                  count(
                    kube_pod_container_info{
                      namespace="${local.ns}",
                      container="api"
                    } offset 5m
                  ) by (image, image_id)
                  > 0
                )
              PROMQL
              for   = "0m"
              labels = {
                severity  = "info"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Yeni sürüm deploy edildi — ${var.customer_name}"
                description = "API container'ı yeni image ile başlatıldı: {{ $labels.image }}. Pod'lar ayağa kalktı."
              }
            },

            {
              alert = "DeploymentUnavailable"
              expr  = <<-PROMQL
                kube_deployment_status_replicas_available{namespace="${local.ns}"} == 0
                and
                kube_deployment_spec_replicas{namespace="${local.ns}"} > 0
              PROMQL
              for   = "2m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Deployment tamamen erişilemez — ${var.customer_name}"
                description = "{{ $labels.deployment }} deployment'ında hazır pod yok. Uygulama çevrimdışı."
              }
            },

            {
              alert = "DeploymentReplicasMissing"
              expr  = <<-PROMQL
                kube_deployment_status_replicas_available{namespace="${local.ns}"}
                <
                kube_deployment_spec_replicas{namespace="${local.ns}"}
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Eksik pod — ${var.customer_name}"
                description = "{{ $labels.deployment }}: Beklenen replica sayısına ulaşılamıyor. Bazı pod'lar hazır değil veya çökmüş."
              }
            }
          ]
        },

        {
          name = "platform.redis.${var.customer_name}"
          rules = [

            {
              alert = "RedisMemoryHigh"
              expr  = <<-PROMQL
                redis_memory_used_bytes{namespace="${local.ns}"}
                /
                redis_memory_max_bytes{namespace="${local.ns}"}
                > 0.80
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Redis bellek yüksek — ${var.customer_name}"
                description = "Redis bellek kullanımı {{ $value | humanizePercentage }}. Eviction başlayabilir."
              }
            },

            {
              alert = "RedisKeyEviction"
              expr  = <<-PROMQL
                rate(redis_evicted_keys_total{namespace="${local.ns}"}[5m]) > 10
              PROMQL
              for   = "2m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Redis key eviction — ${var.customer_name}"
                description = "Redis saniyede {{ $value }} key evict ediyor. Cache verimliliği düşüyor."
              }
            },

            {
              alert = "RedisDown"
              expr  = <<-PROMQL
                redis_up{namespace="${local.ns}"} == 0
              PROMQL
              for   = "1m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Redis erişilemez — ${var.customer_name}"
                description = "Redis instance'ı cevap vermiyor."
              }
            }
          ]
        },

        {
          name = "platform.network.${var.customer_name}"
          rules = [

            {
              alert = "IngressHighErrorRate"
              expr  = <<-PROMQL
                sum(rate(nginx_ingress_controller_requests{
                  namespace="${local.ns}",
                  status=~"5.."
                }[5m]))
                /
                sum(rate(nginx_ingress_controller_requests{
                  namespace="${local.ns}"
                }[5m]))
                > 0.05
              PROMQL
              for   = "2m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Ingress 5xx hata oranı yüksek — ${var.customer_name}"
                description = "Ingress'e gelen isteklerin {{ $value | humanizePercentage }}'i 5xx hatası döndürüyor. Backend erişilemez olabilir."
              }
            },

            {
              alert = "IngressHighLatency"
              expr  = <<-PROMQL
                histogram_quantile(0.99,
                  sum(rate(nginx_ingress_controller_request_duration_seconds_bucket{
                    namespace="${local.ns}"
                  }[5m])) by (le, ingress)
                ) > 5
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Ingress yüksek latency — ${var.customer_name}"
                description = "{{ $labels.ingress }} ingress p99 yanıt süresi {{ $value | humanizeDuration }}. Eşik: 5s."
              }
            },

            {
              alert = "ServiceNoEndpoints"
              expr  = <<-PROMQL
                kube_endpoint_address_available{namespace="${local.ns}"} == 0
              PROMQL
              for   = "3m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Servis endpoint'i yok — ${var.customer_name}"
                description = "{{ $labels.endpoint }} servisinin hiç hazır endpoint'i yok. Trafik drop oluyor."
              }
            }
          ]
        },

        {
          name = "platform.node.${var.customer_name}"
          rules = [

            {
              alert = "NodeMemoryPressure"
              expr  = <<-PROMQL
                kube_node_status_condition{condition="MemoryPressure",status="true"} == 1
              PROMQL
              for   = "2m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Node bellek baskısı — ${var.customer_name}"
                description = "{{ $labels.node }} node'unda MemoryPressure koşulu aktif. Pod eviction başlayabilir."
              }
            },

            {
              alert = "NodeDiskPressure"
              expr  = <<-PROMQL
                kube_node_status_condition{condition="DiskPressure",status="true"} == 1
              PROMQL
              for   = "2m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Node disk baskısı — ${var.customer_name}"
                description = "{{ $labels.node }} node'unda DiskPressure koşulu aktif. Pod scheduling durabilir."
              }
            },

            {
              alert = "NodeNotReady"
              expr  = <<-PROMQL
                kube_node_status_condition{condition="Ready",status="true"} == 0
              PROMQL
              for   = "3m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Node erişilemez — ${var.customer_name}"
                description = "{{ $labels.node }} node'u 3 dakikadır Ready değil. Üzerindeki pod'lar etkileniyor."
              }
            },

            {
              alert = "NodeCPUSaturation"
              expr  = <<-PROMQL
                (
                  1 - avg by (node) (
                    rate(node_cpu_seconds_total{mode="idle"}[5m])
                  )
                ) > 0.90
              PROMQL
              for   = "10m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Node CPU doygun — ${var.customer_name}"
                description = "{{ $labels.node }} node CPU kullanımı {{ $value | humanizePercentage }}. 10 dakikadır %90 üzerinde."
              }
            },

            {
              alert = "PVCAlmostFull"
              expr  = <<-PROMQL
                kubelet_volume_stats_used_bytes{namespace="${local.ns}"}
                /
                kubelet_volume_stats_capacity_bytes{namespace="${local.ns}"}
                > 0.85
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "PVC dolmak üzere — ${var.customer_name}"
                description = "{{ $labels.persistentvolumeclaim }} {{ $value | humanizePercentage }} dolu. Disk baskısı oluşabilir."
              }
            },

            {
              alert = "PVCFillPredicted"
              expr  = <<-PROMQL
                (
                  predict_linear(kubelet_volume_stats_available_bytes{namespace="${local.ns}"}[6h], 24 * 3600) < 0
                )
                and
                (
                  kubelet_volume_stats_available_bytes{namespace="${local.ns}"}
                  /
                  kubelet_volume_stats_capacity_bytes{namespace="${local.ns}"}
                  < 0.40
                )
              PROMQL
              for   = "15m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "PVC ~24 saat içinde dolabilir — ${var.customer_name}"
                description = "{{ $labels.persistentvolumeclaim }} mevcut dolma hızıyla yaklaşık 24 saat içinde dolacak (predict_linear, 6s eğim). %85 eşiğine gelmeden önce müdahale et."
              }
            }
          ]
        },

        {
          name = "platform.ebpf-red.${var.customer_name}"
          rules = [

            {
              alert = "BeylaHighErrorRate"
              expr  = <<-PROMQL
                sum(rate(http_server_request_duration_seconds_count{
                  k8s_namespace_name="${local.ns}",
                  http_response_status_code=~"5.."
                }[2m]))
                /
                sum(rate(http_server_request_duration_seconds_count{
                  k8s_namespace_name="${local.ns}"
                }[2m]))
                > 0.05
              PROMQL
              for   = "1m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
                type      = "ebpf_red"
              }
              annotations = {
                summary     = "eBPF: 5xx hata oranı yüksek — ${var.customer_name}"
                description = "Beyla eBPF: HTTP 5xx oranı {{ $value | humanizePercentage }}. Son 2 dakikadır %5 üzerinde."
              }
            },

            {
              alert = "BeylaHighLatencyP95"
              expr  = <<-PROMQL
                histogram_quantile(0.95,
                  sum(rate(http_server_request_duration_seconds_bucket{
                    k8s_namespace_name="${local.ns}"
                  }[5m])) by (le)
                ) > 3
              PROMQL
              for   = "3m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
                type      = "ebpf_red"
              }
              annotations = {
                summary     = "eBPF: Yüksek latency — ${var.customer_name}"
                description = "Beyla eBPF: HTTP P95 latency {{ $value | humanizeDuration }}. Eşik: 3s."
              }
            },

            {
              alert = "BeylaNoTraffic"
              expr  = <<-PROMQL
                sum(rate(http_server_request_duration_seconds_count{
                  k8s_namespace_name="${local.ns}"
                }[5m])) == 0
              PROMQL
              for   = "5m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
                type      = "ebpf_red"
              }
              annotations = {
                summary     = "eBPF: Trafik yok — ${var.customer_name}"
                description = "Beyla eBPF: Son 5 dakikadır hiç HTTP trafiği algılanmadı. Uygulama down olabilir."
              }
            },

            {
              alert = "ErrorBudgetBurning"
              expr  = <<-PROMQL
                (
                  sum(rate(http_server_request_duration_seconds_count{
                    http_response_status_code=~"5..",
                    k8s_namespace_name="${local.ns}"
                  }[1h]))
                  /
                  sum(rate(http_server_request_duration_seconds_count{
                    k8s_namespace_name="${local.ns}"
                  }[1h]))
                ) > (1 - 0.999) * 14.4
              PROMQL
              for   = "5m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
                type      = "ebpf_slo"
              }
              annotations = {
                summary     = "Error budget yanıyor — ${var.customer_name}"
                description = "30 günlük %99.9 SLO hata bütçesinin %50'si son 1 saatte tüketildi. Acil müdahale gerekli."
              }
            }
          ]
        },

        {
          name = "platform.certs-cd.${var.customer_name}"
          rules = [

            {
              alert = "CertificateExpiringSoon"
              expr  = <<-PROMQL
                certmanager_certificate_expiration_timestamp_seconds{namespace="${local.ns}"} - time() < 14 * 24 * 3600
              PROMQL
              for   = "1h"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "TLS sertifikası 14 günden az — ${var.customer_name}"
                description = "{{ $labels.name }} sertifikası {{ $value | humanizeDuration }} içinde doluyor. cert-manager renewal / Cloudflare token kontrol edin."
              }
            },

            {
              alert = "CertificateNotReady"
              expr  = <<-PROMQL
                certmanager_certificate_ready_status{namespace="${local.ns}",condition="True"} == 0
              PROMQL
              for   = "15m"
              labels = {
                severity  = "critical"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Sertifika hazır değil — ${var.customer_name}"
                description = "{{ $labels.name }} sertifikası Ready=False. Renewal başarısız olmuş olabilir."
              }
            },

            {
              alert = "FluxImageUpdaterJobFailed"
              expr  = <<-PROMQL
                kube_job_status_failed{namespace="${local.ns}",job_name=~"flux-image-updater.*"} > 0
              PROMQL
              for   = "10m"
              labels = {
                severity  = "warning"
                namespace = local.ns
                customer  = var.customer_name
              }
              annotations = {
                summary     = "Flux image-updater job başarısız — ${var.customer_name}"
                description = "Otomatik image güncelleme job'u başarısız. Yeni image tag'leri deploy edilmiyor olabilir."
              }
            }
          ]
        }
      ]
    }
  })

  depends_on = [kubernetes_namespace.this]
}
