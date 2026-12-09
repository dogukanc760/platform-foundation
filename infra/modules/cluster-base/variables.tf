
variable "ingress_nginx_version" {
  description = "ingress-nginx Helm chart versiyonu"
  type        = string
  default     = "4.12.0"
}

variable "cert_manager_version" {
  description = "cert-manager Helm chart versiyonu"
  type        = string
  default     = "1.17.0"
}

variable "letsencrypt_email" {
  description = "Let's Encrypt bildirim e-postası"
  type        = string
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token"
  type        = string
  sensitive   = true
}

variable "base_domain" {
  description = "Ana domain"
  type        = string
}

variable "enable_monitoring" {
  description = "Monitoring stack aktif mi"
  type        = bool
  default     = true
}

variable "grafana_admin_password" {
  description = "Grafana admin şifresi"
  type        = string
  sensitive   = true
  default     = "admin"
}

variable "grafana_domain" {
  description = "Grafana'nın servis edileceği domain (örn: test.example.invalid)"
  type        = string
}

variable "hubble_enabled" {
  description = "Cilium/Hubble eBPF gözlem entegrasyonu (A3): ServiceMonitor'lar + Hubble UI ingress (grafana host'u altında /hubble). CNI=Cilium olan greenfield cluster'larda true. Cilium'un KENDİSİ Ansible bootstrap ile kurulur; bu flag yalnız Grafana/Prometheus entegrasyonunu açar. Default false → Calico cluster'lar etkilenmez."
  type        = bool
  default     = false
}

variable "doh_proxy_enabled" {
  description = "Split-horizon DNS-01 fix (doh-proxy.tf): iç DNS example.invalid'i authoritative tutup ACME TXT'yi forward etmediğinde cert-manager self-check takılır. true → in-cluster cloudflared DoH proxy (443/DoH → public) + cert-manager recursive-nameserver ona yönlendirilir. Ağ değişikliği gerekmez. Default false → diğer cluster'lar etkilenmez."
  type        = bool
  default     = false
}

variable "doh_proxy_image" {
  description = "DoH proxy imajı (cloudflared proxy-dns). ⚠️ proxy-dns 2026.2.0'da KALDIRILDI → 'latest' KULLANMA, pre-2026.2.0 tag'e pinle."
  type        = string
  default     = "cloudflare/cloudflared:2024.8.3"
}

variable "doh_proxy_upstreams" {
  description = "DoH proxy upstream'leri. Default IP-literal (bootstrap DNS gerekmez). ⚠️ Bazı intranetler 1.1.1.1/1.0.0.1 anycast IP'sini route ETMEZ ama Cloudflare CDN'i (api.cloudflare.com yolu) geçirir → o ağlarda hostname tabanlıya çevir: [\"https://cloudflare-dns.com/dns-query\", \"https://dns.google/dns-query\"] (kube-dns→iç DNS hostname'i çözebilmeli)."
  type        = list(string)
  default     = ["https://1.1.1.1/dns-query", "https://1.0.0.1/dns-query"]
}

variable "registry_username" {
  description = "DockerHub kullanıcı adı (Flux CD image-reflector private repo erişimi için)"
  type        = string
  default     = ""
}

variable "registry_token" {
  description = "DockerHub access token (Flux CD image-reflector private repo erişimi için)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "enable_observability" {
  description = "Grafana Beyla (eBPF tracing) + Tempo + Pyroscope + Alloy aktif mi. false (default) → mevcut sisteme dokunulmaz."
  type        = bool
  default     = false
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

variable "crowdsec_enabled" {
  description = "CrowdSec (LAPI + agent) aktif mi. false (default) → mevcut sisteme dokunulmaz."
  type        = bool
  default     = false
}

variable "crowdsec_capi_enabled" {
  description = "CrowdSec Central API (community blocklist) aktif mi. Outbound internet gerektirir."
  type        = bool
  default     = false
}

variable "prometheus_retention" {
  description = "Prometheus metrik saklama süresi. 4 vCPU node için 15d ; kaynağı bol müşteride artırılabilir."
  type        = string
  default     = "15d"
}

variable "prometheus_storage" {
  description = "Prometheus PVC boyutu. 4 vCPU/sınırlı disk node için 30Gi."
  type        = string
  default     = "30Gi"
}

variable "prometheus_retention_size" {
  description = "Prometheus retentionSize güvenlik tavanı . Boş = tavan yok (mevcut davranış). Öneri: PVC'nin ~%85'i (30Gi→\"24GiB\", 50Gi→\"42GiB\")."
  type        = string
  default     = ""
}

variable "prometheus_memory_limit" {
  description = "Prometheus pod memory limit. Zayıf 4-vCPU node için güvenli tavan; güçlü müşteride artır."
  type        = string
  default     = "1Gi"
}

variable "prometheus_memory_request" {
  description = "Prometheus pod memory request."
  type        = string
  default     = "512Mi"
}

variable "prometheus_cpu_limit" {
  description = "Prometheus pod CPU limit. Boş bırakılırsa CPU limiti konmaz (throttle önlenir)."
  type        = string
  default     = "1"
}

variable "enable_profiling" {
  description = "Ağır trace/profil katmanı (Tempo + Pyroscope + Alloy) kurulsun mu . Default true = mevcut davranış. 4-vCPU node'larda false → sadece Beyla RED metrikleri + Loki kalır, CPU/disk baskısı düşer. enable_observability=true önkoşul."
  type        = bool
  default     = true
}

variable "crowdsec_chart_version" {
  description = "CrowdSec Helm chart versiyonu. 2026-07-08'de https://crowdsecurity.github.io/helm-charts index.yaml'dan doğrulandı (gerçek yayınlanmış sürüm)."
  type        = string
  default     = "0.24.0"
}

variable "sealed_secrets_enabled" {
  description = "Sealed Secrets kur (Bitnami OCI 401 → erişimi olmayan kutularda false)"
  type        = bool
  default     = true
}

variable "flux_enabled" {
  description = "Flux CD (source/image-reflector/image-automation) kur. ArgoCD gitops'a geçen müşterilerde false → Flux gereksiz (çift watch/controller yükü, küçük node'larda kontrol düzlemini boğar). Prod/Flux-auto-update müşterilerinde true."
  type        = bool
  default     = true
}
