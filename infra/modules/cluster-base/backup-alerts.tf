
variable "backup_alerts_enabled" {
  type        = bool
  default     = false
  description = "Velero + etcd yedek başarısızlık/eskime alertlerini oluştur. Backup'lar gerçekten kurulup scrape edilince (task #12) true yapılır; erken açılırsa absent()/staleness gürültü yapar."
}

resource "kubectl_manifest" "velero_podmonitor" {
  count = var.backup_alerts_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PodMonitor"
    metadata = {
      name      = "velero"
      namespace = "monitoring"
      labels    = { release = "kube-prometheus-stack" }
    }
    spec = {
      namespaceSelector = { matchNames = ["velero"] }
      selector          = { matchLabels = { "app.kubernetes.io/name" = "velero" } }
      podMetricsEndpoints = [{
        port     = "http-monitoring" # velero container metrics portu (sürüme göre teyit)
        path     = "/metrics"
        interval = "30s"
      }]
    }
  })
}

resource "kubectl_manifest" "backup_alerts" {
  count = var.backup_alerts_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "platform-backup-alerts"
      namespace = "monitoring"
      labels = {
        role    = "alert-rules"
        release = "kube-prometheus-stack" # operator ruleSelector bu label'ı arar
      }
    }
    spec = {
      groups = [
        {
          name = "platform.backup.velero"
          rules = [
            {
              alert  = "VeleroBackupFailed"
              expr   = "increase(velero_backup_failure_total{schedule=\"platform-daily\"}[24h]) > 0"
              for    = "15m"
              labels = { severity = "critical", category = "backup" }
              annotations = {
                summary     = "Velero günlük yedeği başarısız (platform-daily)"
                description = "Son 24 saatte en az bir Velero backup FAILURE'ı var. PV/namespace yedeği alınamıyor olabilir."
              }
            },
            {
              alert  = "VeleroBackupTooOld"
              expr   = "time() - max(velero_backup_last_successful_timestamp{schedule=\"platform-daily\"}) > 93600" # 26h
              for    = "30m"
              labels = { severity = "critical", category = "backup" }
              annotations = {
                summary     = "Velero yedeği 26 saatten eski"
                description = "Son başarılı Velero yedeği 26 saati aştı (günlük schedule 03:30). Yedekleme durmuş olabilir."
              }
            },
            {
              alert  = "VeleroBackupMetricsMissing"
              expr   = "absent(velero_backup_last_successful_timestamp{schedule=\"platform-daily\"})"
              for    = "6h"
              labels = { severity = "warning", category = "backup" }
              annotations = {
                summary     = "Velero metrikleri hiç gelmiyor"
                description = "velero_backup_last_successful_timestamp metriği yok — Velero kurulu değil, PodMonitor eşleşmiyor ya da hiç backup üretilmedi."
              }
            },
          ]
        },
        {
          name = "platform.backup.etcd"
          rules = [
            {
              alert  = "EtcdBackupTooOld"
              expr   = "time() - platform_etcd_backup_last_success_timestamp_seconds > 93600" # 26h
              for    = "30m"
              labels = { severity = "critical", category = "backup" }
              annotations = {
                summary     = "etcd yedeği 26 saatten eski"
                description = "09-backup-etcd.sh son başarılı çalışması 26 saati aştı (systemd timer 02:30). etcd/sealed-key/PKI yedeği güncel değil."
              }
            },
            {
              alert  = "EtcdBackupMetricsMissing"
              expr   = "absent(platform_etcd_backup_last_success_timestamp_seconds)"
              for    = "6h"
              labels = { severity = "warning", category = "backup" }
              annotations = {
                summary     = "etcd yedek metriği yok"
                description = "platform_etcd_backup_last_success_timestamp_seconds gelmiyor — node-exporter textfile collector açık değil ya da 09-backup-etcd.sh hiç çalışmadı."
              }
            },
          ]
        },
      ]
    }
  })
}
