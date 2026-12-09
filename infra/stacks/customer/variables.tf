
variable "kubeconfig_path" {
  description = "kubeconfig dosya yolu"
  type        = string
  default     = "~/.kube/config"
}

variable "kubeconfig_context" {
  description = "kubeconfig context adı (opsiyonel)"
  type        = string
  default     = ""
}

variable "vault_address" {
  description = "Vault server adresi"
  type        = string
  default     = "http://127.0.0.1:8200"
}

variable "vault_token" {
  description = "Vault authentication token"
  type        = string
  sensitive   = true
  default     = ""
}

variable "vault_enabled" {
  description = "Vault kullanılsın mı? false sadece Vault kurulmadan hızlı test için"
  type        = bool
  default     = false
}

variable "vault_path" {
  description = "Müşteriye özel Vault path (ör: secret/platform/example-tenant)"
  type        = string
  default     = ""
}

variable "customer_name" {
  description = "Müşteri adı — namespace ve subdomain olarak kullanılır"
  type        = string
}

variable "environment" {
  description = "Ortam: dev | staging | preprod | prod"
  type        = string
  default     = "prod"
  validation {
    condition     = contains(["dev", "staging", "preprod", "prod"], var.environment)
    error_message = "environment: dev, staging, preprod veya prod olmalı"
  }
}

variable "auto_update" {
  description = "Otomatik deploy aktif mi"
  type        = bool
  default     = false
}

variable "base_domain" {
  description = "Ana domain (ör: example.invalid)"
  type        = string
  default     = "example.invalid"
}

variable "api_image_repo" {
  description = "Backend image repository (ör: registry.example.invalid/workloads/sample-api veya sample-api-test)"
  type        = string
  default     = "registry.example.invalid/workloads/sample-api"
}

variable "api_image_tag" {
  description = "Backend image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "ui_image_suffix" {
  description = "Frontend image suffix (-test veya boş)"
  type        = string
  default     = "-test"
}

variable "ui_shared_tag" {
  description = "sample-ui-shared image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "ui_auth_tag" {
  description = "sample-ui-auth image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "ui_module_a_tag" {
  description = "sample-ui-module-a image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "ui_module_b_tag" {
  description = "sample-ui-module-b image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "ui_module_c_tag" {
  description = "sample-ui-module-c image tag"
  type        = string
  default     = "0.0.0-example"
}

variable "enable_module_a" {
  description = "Örnek A modülü aktif mi"
  type        = bool
  default     = true
}

variable "enable_module_b" {
  description = "Örnek B modülü aktif mi"
  type        = bool
  default     = true
}

variable "enable_module_c" {
  description = "Örnek C modülü aktif mi"
  type        = bool
  default     = false
}

variable "enable_module_d" {
  description = "Örnek D modülü aktif mi"
  type        = bool
  default     = false
}

variable "ui_basepath" {
  description = "2.x sample-ui basePath modu (port 3000 + /auth healthPath + pass-through ingress). false=1.x"
  type        = bool
  default     = false
}

variable "asset_router_enabled" {
  description = "2.x subpath app'leri için /_next Referer-router (basePath'siz app'lerde)"
  type        = bool
  default     = false
}

variable "coredns_ip" {
  description = "CoreDNS ClusterIP (router nginx resolver'ı için) — cluster'a göre değişir"
  type        = string
  default     = "10.96.0.10"
}

variable "db_dialect" {
  description = "Veritabanı tipi"
  type        = string
  default     = "oracle"
}

variable "db_host" {
  description = "Veritabanı host"
  type        = string
}

variable "db_port" {
  description = "Veritabanı port"
  type        = number
  default     = 1521
}

variable "db_name" {
  description = "Veritabanı adı"
  type        = string
}

variable "db_schema" {
  description = "Veritabanı schema"
  type        = string
}

variable "db_user" {
  description = "Veritabanı kullanıcı"
  type        = string
}

variable "db_password" {
  description = "DB şifresi (Vault'tan gelir, fallback)"
  type        = string
  sensitive   = true
  default     = ""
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
  description = "Oracle DB maximum connection pool size (pod başına ÜST sınır talebi). Gerçek değer, Oracle bütçesini aşmayacak şekilde otomatik sınırlanır — bkz. db_connection_budget."
  type        = number
  default     = 600
}

variable "db_connection_budget" {
  description = "Oracle 'processes' parametresinden bu müşteriye ayrılan güvenli connection bütçesi (rezerv düşülmüş). Pod başına pool_max, bu bütçe / maks replica sayısı ile otomatik tavanlanır (HPA açıksa hpa_max_replicas, değilse api_replicas)."
  type        = number
  default     = 1480
}

variable "http_cookie_secret" {
  description = "HTTP cookie secret"
  type        = string
  sensitive   = true
  default     = ""
}

variable "jwt_secret" {
  description = "JWT secret"
  type        = string
  sensitive   = true
  default     = ""
}

variable "app_cipher_key" {
  description = "JWT password key"
  type        = string
  sensitive   = true
  default     = ""
}

variable "app_cipher_iv" {
  description = "JWT password IV"
  type        = string
  sensitive   = true
  default     = ""
}

variable "registry_token" {
  description = "DockerHub access token"
  type        = string
  sensitive   = true
  default     = ""
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token (DNS-01 challenge)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "grafana_admin_password" {
  description = "Grafana admin şifresi"
  type        = string
  sensitive   = true
  default     = ""
}

variable "registry_username" {
  description = "DockerHub kullanıcı adı"
  type        = string
  default     = "registry.example.invalid/workloads"
}

variable "letsencrypt_email" {
  description = "Let's Encrypt bildirim e-postası"
  type        = string
  default     = "admin@example.invalid"
}

variable "enable_monitoring" {
  description = "Prometheus + Grafana + Loki aktif mi"
  type        = bool
  default     = true
}

variable "prometheus_retention" {
  description = "Prometheus metrik saklama süresi (null → profil; medium=15d)"
  type        = string
  default     = null
}

variable "prometheus_storage" {
  description = "Prometheus PVC boyutu (null → profil; medium=30Gi)"
  type        = string
  default     = null
}

variable "platform_gitops_enabled" {
  description = "sample-api/ui'yi ArgoCD Application (git-path) ile yönet. Default false (helm_release+Flux)."
  type        = bool
  default     = false
}

variable "argocd_git_repo_url" {
  description = "ArgoCD git-path chart kaynağı repo URL"
  type        = string
  default     = "https://github.com/example/platform-foundation.git"
}

variable "argocd_git_repo_username" {
  description = "Git repo okuma kullanıcısı"
  type        = string
  default     = "platform.example.invalid-ci"
}

variable "argocd_git_target_revision" {
  description = "ArgoCD git-path Application branch/tag"
  type        = string
  default     = "main"
}

variable "argocd_git_repo_token" {
  description = "Git repo okuma PAT (ArgoCD repo secret). Boş → repo cred oluşmaz."
  type        = string
  default     = ""
  sensitive   = true
}

variable "prometheus_memory_limit" {
  description = "Prometheus memory limit (null → profil; medium=1Gi, small=768Mi, large=2Gi)"
  type        = string
  default     = null
}

variable "prometheus_memory_request" {
  description = "Prometheus memory request"
  type        = string
  default     = "512Mi"
}

variable "prometheus_cpu_limit" {
  description = "Prometheus CPU limit (boş = limit yok, throttle önlenir)"
  type        = string
  default     = "1"
}

variable "enable_observability" {
  description = "eBPF observability stack aktif mi (Beyla + Tempo + Pyroscope). false → mevcut sisteme dokunulmaz."
  type        = bool
  default     = false
}

variable "enable_profiling" {
  description = "Ağır trace/profil katmanı (Tempo+Pyroscope+Alloy) kurulsun mu . null → profil (medium/large=true, small=false). 4-vCPU node için small profil ya da açıkça false."
  type        = bool
  default     = null
}

variable "critical_slack_channel" {
  description = "severity=critical alert'leri için ayrı Slack kanalı . Boş = mevcut davranış (tek kanal)."
  type        = string
  default     = ""
}

variable "psa_enabled" {
  description = "Pod Security Admission baseline audit+warn . true = ihlaller raporlanır, bloklamaz. Default false."
  type        = bool
  default     = false
}

variable "kyverno_enabled" {
  description = "Kyverno admission (Audit modu) + policy'ler . true = ihlaller Policy Reports'ta, bloklamaz. Default false. NOT: 4-vCPU node'da ~4 pod ek yük."
  type        = bool
  default     = false
}

variable "hubble_enabled" {
  description = "Cilium/Hubble eBPF gözlem entegrasyonu (A3): ServiceMonitor + Hubble UI ingress (/hubble). CNI=Cilium olan greenfield cluster'larda true. Cilium bootstrap'ta Ansible ile kurulur (roles/cni-cilium); bu flag yalnız Grafana/Prometheus entegrasyonunu açar. Default false."
  type        = bool
  default     = false
}

variable "doh_proxy_enabled" {
  description = "Split-horizon DNS-01 fix: iç DNS example.invalid'i authoritative tutup ACME TXT'yi forward etmediğinde cert-manager self-check takılır. true → in-cluster cloudflared DoH proxy (443/DoH → public) + cert-manager recursive-nameserver ona yönlendirilir. Ağ değişikliği gerekmez. Default false."
  type        = bool
  default     = false
}

variable "doh_proxy_image" {
  description = "DoH proxy imajı (cloudflared proxy-dns). ⚠️ proxy-dns 2026.2.0'da KALDIRILDI → 'latest' KULLANMA, pre-2026.2.0 tag'e pinle."
  type        = string
  default     = "cloudflare/cloudflared:2024.8.3"
}

variable "doh_proxy_upstreams" {
  description = "DoH proxy upstream'leri. Default IP-literal (1.1.1.1/1.0.0.1). Anycast IP'yi route etmeyen intranetlerde hostname tabanlıya çevir (bkz. example-4)."
  type        = list(string)
  default     = ["https://1.1.1.1/dns-query", "https://1.0.0.1/dns-query"]
}

variable "tempo_storage" {
  description = "Grafana Tempo PVC boyutu"
  type        = string
  default     = "10Gi"
}

variable "pyroscope_storage" {
  description = "Grafana Pyroscope PVC boyutu"
  type        = string
  default     = "10Gi"
}

variable "slack_enabled" {
  description = "Slack bildirimleri aktif mi. false → PrometheusRule ve AlertmanagerConfig oluşturulmaz."
  type        = bool
  default     = false
}

variable "slack_webhook_url" {
  description = "Slack Incoming Webhook URL"
  type        = string
  sensitive   = true
  default     = ""
}

variable "slack_channel" {
  description = "Slack kanal adı (ör: #example-10-alerts)"
  type        = string
  default     = ""
}

variable "profile" {
  description = "Kaynak profili: small (zayıf 4-vCPU) | medium (dengeli) | large (güçlü). Boş → medium taban. Alanları tfvars'ta açıkça set edersen override eder. Bkz. profiles.tf"
  type        = string
  default     = ""
}

variable "api_replicas" {
  description = "Backend replica sayısı (null → profil)"
  type        = number
  default     = null
}

variable "api_cpu_request" {
  description = "Backend CPU request (null → profil)"
  type        = string
  default     = null
}

variable "api_cpu_limit" {
  description = "Backend CPU limit (null → profil)"
  type        = string
  default     = null
}

variable "api_memory_request" {
  description = "Backend memory request (null → profil)"
  type        = string
  default     = null
}

variable "api_memory_limit" {
  description = "Backend memory limit (null → profil)"
  type        = string
  default     = null
}

variable "ui_replicas" {
  description = "Frontend replica sayısı (null → profil)"
  type        = number
  default     = null
}

variable "redis_storage" {
  description = "Redis PVC boyutu"
  type        = string
  default     = "2Gi"
}

variable "redis_memory" {
  description = "Redis K8s memory limit (ör: 128Mi, 256Mi)"
  type        = string
  default     = "256Mi"
}

variable "redis_maxmemory" {
  description = "Redis maxmemory değeri — Redis formatında (ör: 100mb, 200mb)"
  type        = string
  default     = "200mb"
}

variable "hpa_enabled" {
  description = "HorizontalPodAutoscaler aktif mi (null → profil)"
  type        = bool
  default     = null
}

variable "hpa_min_replicas" {
  description = "HPA minimum replica (null → profil)"
  type        = number
  default     = null
}

variable "hpa_max_replicas" {
  description = "HPA maximum replica (null → profil)"
  type        = number
  default     = null
}

variable "hpa_target_cpu" {
  description = "HPA CPU kullanım hedefi (%)"
  type        = number
  default     = 50
}

variable "timezone" {
  description = "Timezone"
  type        = string
  default     = "Europe/Istanbul"
}

variable "enable_probes" {
  description = "API pod liveness/readiness/startup probe'larını aktif et. Sadece /health-check endpoint'i olan imajlarda true yapılmalı."
  type        = bool
  default     = false
}

variable "vpa_enabled" {
  description = "VerticalPodAutoscaler aktif mi. true → VPA Off modda (sadece öneri). false → VPA oluşturulmaz."
  type        = bool
  default     = false
}

variable "quota_requests_cpu" {
  description = "Namespace toplam CPU request limiti (null → profil)"
  type        = string
  default     = null
}

variable "quota_requests_memory" {
  description = "Namespace toplam memory request limiti (null → profil)"
  type        = string
  default     = null
}

variable "quota_limits_cpu" {
  description = "Namespace toplam CPU limit (null → profil)"
  type        = string
  default     = null
}

variable "quota_limits_memory" {
  description = "Namespace toplam memory limit (null → profil)"
  type        = string
  default     = null
}

variable "quota_pods" {
  description = "Namespace'deki maksimum pod sayısı (null → profil, fallback 30)"
  type        = string
  default     = null
}

variable "enable_integration" {
  description = "Sample Integration backend + UI deploy edilsin mi"
  type        = bool
  default     = false
}

variable "enable_argocd" {
  description = "true → ArgoCD kurulur, integration+ui'yi ArgoCD (manuel/UI'dan versiyon) yönetir; integration Flux+TF-helm_release'ten çıkar. false (default) → mevcut Flux davranışı."
  type        = bool
  default     = false
}

variable "argocd_chart_version" {
  description = "argo/argo-cd Helm chart sürümü (pin)"
  type        = string
  default     = "7.8.2"
}

variable "integration_chart_version" {
  description = "OCI integration Helm CHART sürümü (helm push ile OCI'a atılan; app image DEĞİL)"
  type        = string
  default     = "1.0.7"
}

variable "integration_ui_chart_version" {
  description = "OCI integration-ui Helm CHART sürümü"
  type        = string
  default     = "1.0.0"
}

variable "platform_enabled" {
  description = "platform app'leri (api/ui/redis + platform ingress/cert/blackbox/fraud/flux/waf) deploy edilsin mi. Normal müşteride true. SADECE Sample Integration kutusunda false → platform app'leri kurulmaz, integration + monitoring + ingress-altyapı + cert-manager aktif kalır."
  type        = bool
  default     = true
}

variable "integration_image_tag" {
  description = "Sample Integration backend image tag (SEMVER — latest DEĞİL, Flux auto-deploy için)"
  type        = string
  default     = "0.0.0-example"
}

variable "integration_sms_bridge_enabled" {
  description = "SMS extension köprüsü (nginx-proxy sidecar 0.0.0.0:6212→127.0.0.1:6202 + Service 6202). SMS extension localhost-only dinliyor → aynı-cluster caller http://integration:6202/send-sms ile erişsin diye. Default false → diğer müşteriler etkilenmez."
  type        = bool
  default     = false
}

variable "integration_ui_image_tag" {
  description = "Sample Integration UI image tag (SEMVER — latest DEĞİL, Flux auto-deploy için)"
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

variable "crowdsec_enabled" {
  description = "CrowdSec (LAPI + agent) aktif mi. Loki'deki mevcut logları okuyup yerel tespit yapar — internet gerektirmez. false (default) → mevcut sisteme dokunulmaz."
  type        = bool
  default     = false
}

variable "crowdsec_capi_enabled" {
  description = "CrowdSec Central API (community blocklist) aktif mi. Outbound internet gerektirir — sadece internete açık (Public Sunucu) müşterilerde anlamlı olur, kapalı İç Ağ müşterilerinde false kalmalı."
  type        = bool
  default     = false
}


variable "network_policy_enabled" {
  description = "Namespace'e default-deny + whitelist NetworkPolicy uygula (tenant izolasyonu). OPT-IN — test edilmeden açılırsa uygulamayı kesebilir. false (default) → mevcut davranış (izolasyon yok)."
  type        = bool
  default     = false
}

variable "waf_enabled" {
  description = "OWASP CRS WAF proxy (/api trafiği için ayrı reverse-proxy) aktif mi. false (default) → mevcut sisteme dokunulmaz."
  type        = bool
  default     = false
}

variable "waf_mode" {
  description = "WAF modu: detection (sadece loglar, hiçbir isteği engellemez) | blocking (kuralı ihlal eden istekleri engeller)"
  type        = string
  default     = "detection"
  validation {
    condition     = contains(["detection", "blocking"], var.waf_mode)
    error_message = "waf_mode: detection veya blocking olmalı"
  }
}

variable "waf_paranoia_level" {
  description = "OWASP CRS paranoia seviyesi (1-4). Sağlık verisi/serbest metin içeren JSON body'lerde yüksek seviyeler false-positive riski taşır — 1 ile başlanması önerilir."
  type        = number
  default     = 1
  validation {
    condition     = var.waf_paranoia_level >= 1 && var.waf_paranoia_level <= 4
    error_message = "waf_paranoia_level: 1 ile 4 arasında olmalı"
  }
}

variable "traffic_anomaly_enabled" {
  description = "Beyla eBPF metriklerini kullanarak trafik-hacmi anomalisi tespiti (TrafficVolumeSpike) aktif mi. enable_observability=true olmadan hiçbir işe yaramaz (Beyla verisi olmadan metrik boş döner)."
  type        = bool
  default     = false
}

variable "security_slack_channel" {
  description = "Güvenlik/fraud alert'lerinin gideceği Slack kanalı. Boş bırakılırsa (veya slack_channel ile aynıysa) ayrı bir kanal açılmaz, mevcut slack_channel kullanılır."
  type        = string
  default     = ""
}

variable "argocd_image_updater_chart_version" {
  description = "argocd-image-updater helm chart sürümü"
  type        = string
  default     = "0.12.0"
}

variable "sealed_secrets_enabled" {
  description = "Sealed Secrets kur (Bitnami OCI 401 → erişimi olmayan kutularda false)"
  type        = bool
  default     = true
}

variable "flux_enabled" {
  description = "Flux CD kur. ArgoCD gitops müşterilerinde false (Flux gereksiz — çift watch yükü, küçük node kontrol düzlemini boğar)."
  type        = bool
  default     = true
}

variable "integration_memory_limit" {
  description = "Sample Integration ana container memory limit (çok worker profilli müşteride artır)"
  type        = string
  default     = "512Mi"
}

variable "integration_cpu_limit" {
  description = "Sample Integration ana container CPU limit (açık ver — LimitRange 500m throttle → worker Start timeout önlenir)"
  type        = string
  default     = "2"
}
variable "integration_memory_request" {
  description = "Sample Integration ana container memory request"
  type        = string
  default     = "256Mi"
}

variable "prometheus_retention_size" {
  description = "Prometheus retention size; empty preserves the existing chart behavior."
  type        = string
  default     = ""
}
