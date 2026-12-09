
locals {
  _profile = contains(["small", "medium", "large"], var.profile) ? var.profile : "medium"

  profiles = {
    small = {
      api_replicas          = 2
      api_cpu_request       = "250m"
      api_cpu_limit         = "1000m"
      api_memory_request    = "256Mi"
      api_memory_limit      = "1Gi"
      ui_replicas           = 1
      hpa_enabled           = false
      hpa_min_replicas      = 2
      hpa_max_replicas      = 2
      quota_requests_cpu    = "2"
      quota_requests_memory = "3Gi"
      quota_limits_cpu      = "4"
      quota_limits_memory   = "6Gi"
      prometheus_retention  = "15d"
      prometheus_storage    = "20Gi"
      prometheus_mem_limit  = "768Mi"
      enable_profiling      = false
    }
    medium = {
      api_replicas          = 2
      api_cpu_request       = "500m"
      api_cpu_limit         = "2000m"
      api_memory_request    = "512Mi"
      api_memory_limit      = "2Gi"
      ui_replicas           = 1
      hpa_enabled           = true
      hpa_min_replicas      = 2
      hpa_max_replicas      = 4
      quota_requests_cpu    = "4"
      quota_requests_memory = "8Gi"
      quota_limits_cpu      = "8"
      quota_limits_memory   = "16Gi"
      prometheus_retention  = "15d"
      prometheus_storage    = "30Gi"
      prometheus_mem_limit  = "1Gi"
      enable_profiling      = true # mevcut root default=true ile parite (omit edenler değişmesin)
    }
    large = {
      api_replicas          = 3
      api_cpu_request       = "1000m"
      api_cpu_limit         = "2000m"
      api_memory_request    = "1Gi"
      api_memory_limit      = "3Gi"
      ui_replicas           = 2
      hpa_enabled           = true
      hpa_min_replicas      = 2
      hpa_max_replicas      = 4
      quota_requests_cpu    = "6"
      quota_requests_memory = "12Gi"
      quota_limits_cpu      = "12"
      quota_limits_memory   = "24Gi"
      prometheus_retention  = "30d"
      prometheus_storage    = "50Gi"
      prometheus_mem_limit  = "2Gi"
      enable_profiling      = true
    }
  }

  _p = local.profiles[local._profile]

  eff_api_replicas          = coalesce(var.api_replicas, local._p.api_replicas)
  eff_api_cpu_request       = coalesce(var.api_cpu_request, local._p.api_cpu_request)
  eff_api_cpu_limit         = coalesce(var.api_cpu_limit, local._p.api_cpu_limit)
  eff_api_memory_request    = coalesce(var.api_memory_request, local._p.api_memory_request)
  eff_api_memory_limit      = coalesce(var.api_memory_limit, local._p.api_memory_limit)
  eff_ui_replicas           = coalesce(var.ui_replicas, local._p.ui_replicas)
  eff_hpa_enabled           = var.hpa_enabled != null ? var.hpa_enabled : local._p.hpa_enabled
  eff_hpa_min_replicas      = coalesce(var.hpa_min_replicas, local._p.hpa_min_replicas)
  eff_hpa_max_replicas      = coalesce(var.hpa_max_replicas, local._p.hpa_max_replicas)
  eff_quota_requests_cpu    = coalesce(var.quota_requests_cpu, local._p.quota_requests_cpu)
  eff_quota_requests_memory = coalesce(var.quota_requests_memory, local._p.quota_requests_memory)
  eff_quota_limits_cpu      = coalesce(var.quota_limits_cpu, local._p.quota_limits_cpu)
  eff_quota_limits_memory   = coalesce(var.quota_limits_memory, local._p.quota_limits_memory)
  eff_quota_pods            = coalesce(var.quota_pods, "30")
  eff_prometheus_retention  = coalesce(var.prometheus_retention, local._p.prometheus_retention)
  eff_prometheus_storage    = coalesce(var.prometheus_storage, local._p.prometheus_storage)
  eff_prometheus_mem_limit  = coalesce(var.prometheus_memory_limit, local._p.prometheus_mem_limit)
  eff_enable_profiling      = var.enable_profiling != null ? var.enable_profiling : local._p.enable_profiling
}
