
variable "cluster_ready" {
  type    = bool
  default = true
}

variable "platform_gitops_enabled" {
  description = "sample-api/ui'yi Flux/helm_release yerine ArgoCD Application (git-path) ile yönet. Default false (mevcut yol)."
  type        = bool
  default     = false
}

variable "argocd_git_repo_url" {
  description = "ArgoCD'nin platform chart'larını okuyacağı git repo (git-path source). https://github.com/example/platform-foundation"
  type        = string
  default     = "https://github.com/example/platform-foundation.git"
}

variable "argocd_git_repo_username" {
  description = "Git repo okuma kullanıcısı (PAT ile birlikte). Deploy-key kullanılırsa boş."
  type        = string
  default     = "platform.example.invalid-ci"
}

variable "argocd_git_target_revision" {
  description = "ArgoCD git-path Application'ların izleyeceği branch/tag (platform chart kaynağı)."
  type        = string
  default     = "main"
}

variable "argocd_git_repo_token" {
  description = "Git repo okuma PAT'ı (ArgoCD repository secret). Vault/extra-vars ile; boş → repo cred oluşturulmaz."
  type        = string
  default     = ""
  sensitive   = true
}

variable "customer_name" {
  type = string
}

variable "integration_sms_bridge_enabled" {
  type        = bool
  default     = false
  description = "SMS extension köprüsü: nginx-proxy sidecar'a 0.0.0.0:6212→127.0.0.1:6202 server bloğu + Service'e 6202 portu ekler. SMS extension localhost-only dinlediği için aynı-cluster caller'ın (sample-api) http://integration:6202/send-sms ile erişmesi için. Default false → diğer müşteriler etkilenmez."
}

variable "platform_enabled" {
  type        = bool
  default     = true
  description = "true → sample-api + sample-ui + redis + platform ingress/cert/blackbox/fraud/flux(api,ui)/waf deploy edilir (normal müşteri). false → SADECE Sample Integration kutusu: platform app'leri KURULMAZ; integration + monitoring + ingress-altyapı + cert-manager aktif kalır."
}

variable "environment" {
  type    = string
  default = "prod"
}

variable "base_domain" {
  type = string
}

variable "auto_update" {
  type        = bool
  default     = false
  description = "true → Flux CD image automation aktif (DockerHub'dan otomatik güncelleme), false → devre dışı"
}

variable "api_image_repo" {
  type = string
}

variable "api_image_tag" {
  type = string
}

variable "ui_image_suffix" {
  type    = string
  default = ""
}

variable "ui_shared_tag" {
  type = string
}

variable "ui_auth_tag" {
  type = string
}

variable "ui_module_a_tag" {
  type = string
}

variable "ui_module_b_tag" {
  type = string
}

variable "ui_module_c_tag" {
  type = string
}

variable "enable_module_a" {
  type    = bool
  default = true
}

variable "enable_module_b" {
  type    = bool
  default = true
}

variable "enable_module_c" {
  type    = bool
  default = false
}

variable "ui_basepath" {
  type    = bool
  default = false
}

variable "asset_router_enabled" {
  type    = bool
  default = false
}

variable "coredns_ip" {
  type    = string
  default = "10.96.0.10"
}

variable "enable_module_d" {
  type    = bool
  default = false
}

variable "db_dialect" {
  type    = string
  default = "oracledb"
}

variable "db_host" {
  type = string
}

variable "db_port" {
  type    = number
  default = 1521
}

variable "db_name" {
  type = string
}

variable "db_schema" {
  type = string
}

variable "db_user" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "db_pool_min" {
  description = "Oracle DB minimum connection pool size"
  type        = number
  default     = 10
}

variable "db_pool_min_idle" {
  description = "Oracle DB minimum idle connection pool size"
  type        = number
  default     = 10
}

variable "db_pool_max" {
  description = "Oracle DB maximum connection pool size (pod başına ÜST sınır). db_connection_budget / maks_replica ile otomatik tavanlanır."
  type        = number
  default     = 600
}

variable "db_connection_budget" {
  description = "Oracle 'processes' bütçesi (rezerv düşülmüş). Pod başına pool_max bununla otomatik sınırlanır."
  type        = number
  default     = 1480
}

variable "http_cookie_secret" {
  type      = string
  sensitive = true
}

variable "jwt_secret" {
  type      = string
  sensitive = true
}

variable "app_cipher_key" {
  type      = string
  sensitive = true
}

variable "app_cipher_iv" {
  type      = string
  sensitive = true
}

variable "registry_username" {
  type = string
}

variable "registry_token" {
  type      = string
  sensitive = true
}

variable "api_replicas" {
  type    = number
  default = 2
}

variable "api_cpu_request" {
  type    = string
  default = "500m"
}

variable "api_cpu_limit" {
  type    = string
  default = "2000m"
}

variable "api_memory_request" {
  type    = string
  default = "512Mi"
}

variable "api_memory_limit" {
  type    = string
  default = "2Gi"
}

variable "ui_replicas" {
  type    = number
  default = 2
}

variable "redis_storage" {
  type    = string
  default = "2Gi"
}

variable "redis_memory" {
  type    = string
  default = "256Mi"
}

variable "redis_maxmemory" {
  description = "Redis maxmemory — Redis formatında (ör: 100mb, 200mb)"
  type        = string
  default     = "200mb"
}

variable "hpa_enabled" {
  type    = bool
  default = false
}

variable "hpa_min_replicas" {
  type    = number
  default = 2
}

variable "hpa_max_replicas" {
  type    = number
  default = 10
}

variable "timezone" {
  type    = string
  default = "Europe/Istanbul"
}

variable "enable_probes" {
  description = "API pod liveness/readiness/startup probe'larını aktif et. Sadece /health-check endpoint'i olan imajlarda true yapılmalı."
  type        = bool
  default     = false
}

variable "helm_chart_api" {
  type = string
}

variable "helm_chart_ui" {
  type = string
}

variable "helm_chart_redis" {
  type = string
}

variable "helm_chart_integration" {
  type    = string
  default = ""
}

variable "helm_chart_integration_ui" {
  type    = string
  default = ""
}

variable "enable_integration" {
  description = "Sample Integration backend + UI deploy edilsin mi"
  type        = bool
  default     = false
}

variable "enable_argocd" {
  description = "true → ArgoCD kurulur, integration+ui'yi ArgoCD (manuel/UI'dan versiyon) yönetir; integration Flux+TF-helm_release'ten çıkar. false → mevcut (Flux) davranış."
  type        = bool
  default     = false
}

variable "argocd_chart_version" {
  description = "argo/argo-cd Helm chart sürümü (pin — güncel bir sürüm gir)"
  type        = string
  default     = "7.8.2"
}

variable "integration_chart_version" {
  description = "OCI integration Helm CHART sürümü (Chart.yaml version — app image DEĞİL). helm push ile OCI'a atılan sürüm."
  type        = string
  default     = "1.0.8"
}

variable "integration_ui_chart_version" {
  description = "OCI integration-ui Helm CHART sürümü"
  type        = string
  default     = "1.0.0"
}

variable "integration_image_tag" {
  description = "Sample Integration backend image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "integration_ui_image_tag" {
  description = "Sample Integration UI image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "integration_mongo_password" {
  description = "MongoDB root şifresi"
  type        = string
  sensitive   = true
  default     = ""
}

variable "integration_mongo_storage" {
  description = "MongoDB PVC boyutu"
  type        = string
  default     = "5Gi"
}

variable "slack_enabled" {
  description = "Slack bildirimleri aktif mi. false (default) → hiçbir alert resource oluşturulmaz."
  type        = bool
  default     = false
}

variable "slack_webhook_url" {
  description = "Slack Incoming Webhook URL (Vault'tan gelmesi önerilir)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "slack_channel" {
  description = "Slack kanal adı (ör: #example-10-alerts)"
  type        = string
  default     = ""
}

variable "vpa_enabled" {
  description = "VerticalPodAutoscaler aktif mi. true → VPA Auto modda pod resource'larını yönetir. false → VPA oluşturulmaz."
  type        = bool
  default     = false
}

variable "quota_requests_cpu" {
  description = "Namespace toplam CPU request limiti"
  type        = string
  default     = "4"
}

variable "quota_requests_memory" {
  description = "Namespace toplam memory request limiti"
  type        = string
  default     = "8Gi"
}

variable "quota_limits_cpu" {
  description = "Namespace toplam CPU limit"
  type        = string
  default     = "12"
}

variable "quota_limits_memory" {
  description = "Namespace toplam memory limit"
  type        = string
  default     = "24Gi"
}

variable "quota_pods" {
  description = "Namespace'deki maksimum pod sayısı"
  type        = string
  default     = "50"
}

variable "network_policy_enabled" {
  description = "default-deny + whitelist NetworkPolicy uygula. OPT-IN, test edilmeden açma."
  type        = bool
  default     = false
}

variable "waf_enabled" {
  description = "OWASP CRS WAF proxy (/api trafiği için ayrı reverse-proxy) aktif mi"
  type        = bool
  default     = false
}

variable "waf_mode" {
  description = "WAF modu: detection (sadece loglar) | blocking (engeller)"
  type        = string
  default     = "detection"
  validation {
    condition     = contains(["detection", "blocking"], var.waf_mode)
    error_message = "waf_mode: detection veya blocking olmalı"
  }
}

variable "waf_paranoia_level" {
  description = "OWASP CRS paranoia seviyesi (1-4)"
  type        = number
  default     = 1
  validation {
    condition     = var.waf_paranoia_level >= 1 && var.waf_paranoia_level <= 4
    error_message = "waf_paranoia_level: 1 ile 4 arasında olmalı"
  }
}

variable "waf_image_tag" {
  description = "owasp/modsecurity-crs docker image tag'i. İlk deploy öncesi Docker Hub'dan güncel sürüm doğrulanmalı."
  type        = string
  default     = "nginx-alpine"
}

variable "traffic_anomaly_enabled" {
  description = "Beyla eBPF metriklerini kullanarak trafik-hacmi anomalisi tespiti aktif mi. enable_observability=true gerektirir."
  type        = bool
  default     = false
}

variable "security_slack_channel" {
  description = "Güvenlik/fraud alert'lerinin gideceği Slack kanalı. Boş/slack_channel ile aynıysa ayrı kanal açılmaz."
  type        = string
  default     = ""
}

variable "critical_slack_channel" {
  description = "severity=critical alert'lerinin gideceği ayrı Slack kanalı (eskalasyon). Boş/slack_channel ile aynıysa ayrı route açılmaz — kritik'ler varsayılan kanala düşer (mevcut davranış)."
  type        = string
  default     = ""
}

variable "psa_enabled" {
  description = "Pod Security Admission baseline audit+warn label'ları . true = ihlaller raporlanır (BLOKLAMAZ). enforce'a geçiş review sonrası. Default false."
  type        = bool
  default     = false
}

variable "enable_observability" {
  description = "Beyla eBPF (cluster-base'de kurulu) aktif mi. traffic-anomaly.tf'in precondition kontrolü için — asıl kurulum cluster_base modülündedir, burada sadece okunur."
  type        = bool
  default     = false
}

variable "enable_monitoring" {
  description = "kube-prometheus-stack (cluster-base'de kurulu) aktif mi. PrometheusRule oluşturma bu koşula bağlıdır (Slack'ten bağımsız)."
  type        = bool
  default     = true
}

variable "argocd_image_updater_chart_version" {
  description = "argocd-image-updater helm chart sürümü (argoproj/argo-helm). Gerekirse `helm search repo` ile doğrula."
  type        = string
  default     = "0.12.0"
}

variable "integration_memory_limit" {
  description = "Sample Integration ana container memory limit (çok worker profilli müşterilerde artır — chart default 512Mi node worker'lara yetmiyor)"
  type        = string
  default     = "512Mi"
}

variable "integration_cpu_limit" {
  description = "Sample Integration ana container CPU limit. AÇIK verilmeli — yoksa LimitRange default 500m enjekte eder → node worker cold-start CPU-throttle → Start timeout/START_FAILED. 2 (çekirdek) burst'e izin verir."
  type        = string
  default     = "2"
}
variable "integration_memory_request" {
  description = "Sample Integration ana container memory request"
  type        = string
  default     = "256Mi"
}

variable "hpa_target_cpu" {
  type    = number
  default = 70
  validation {
    condition     = var.hpa_target_cpu > 0 && var.hpa_target_cpu <= 100
    error_message = "hpa_target_cpu must be in (0, 100]."
  }
}
