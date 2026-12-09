
locals {
  namespace             = var.customer_name
  customer_domain       = "${var.customer_name}.${var.base_domain}"
  integration_domain    = "integration-${var.customer_name}.${var.base_domain}"
  integration_ui_domain = "integration-ui-${var.customer_name}.${var.base_domain}"
  api_internal          = "http://sample-api.${local.namespace}.svc.cluster.local:3001"
  redis_host            = var.redis_endpoint.host != "" ? var.redis_endpoint.host : "sample-cache" # aynı namespace içinde kısa ad yeterli
  redis_port            = tostring(var.redis_endpoint.port)

  _cluster_ready = var.cluster_ready

  effective_max_replicas = (var.hpa_enabled ? var.hpa_max_replicas : var.api_replicas) + var.reliability.max_surge + var.reliability.terminating_pods
  db_pool_instances      = local.effective_max_replicas * (var.reliability.db_pool_scope == "worker" ? local.api_worker_count : 1)
  db_pool_max_safe       = min(var.db_pool_max, floor(max(0, var.db_connection_budget - var.reliability.db_reserved_connections) / max(1, local.db_pool_instances)))

  ui_images = {
    shared     = "registry.example.invalid/workloads/sample-ui-shared${var.ui_image_suffix}"
    auth       = "registry.example.invalid/workloads/sample-ui-auth${var.ui_image_suffix}"
    module-a   = "registry.example.invalid/workloads/sample-ui-module-a${var.ui_image_suffix}"
    module-b   = "registry.example.invalid/workloads/sample-ui-module-b${var.ui_image_suffix}"
    "module-c" = "registry.example.invalid/workloads/sample-ui-module-c${var.ui_image_suffix}"
  }

  ui_tags = {
    shared     = var.ui_shared_tag
    auth       = var.ui_auth_tag
    module-a   = var.ui_module_a_tag
    module-b   = var.ui_module_b_tag
    "module-c" = var.ui_module_c_tag
  }

  ui_modules = {
    shared     = { enabled = true, path = "/shared" }
    auth       = { enabled = true, path = "/auth" }
    module-a   = { enabled = var.enable_module_a, path = "/module-a" }
    module-b   = { enabled = var.enable_module_b, path = "/module-b" }
    "module-c" = { enabled = var.enable_module_c, path = "/module-c" }
  }

  ui_url_env = var.ui_basepath ? {
    NEXT_PUBLIC_AUTH_URL     = "https://${local.customer_domain}/auth"
    NEXT_PUBLIC_MODULE_A_URL = var.enable_module_a ? "https://${local.customer_domain}/module-a" : ""
    NEXT_PUBLIC_MODULE_B_URL = var.enable_module_b ? "https://${local.customer_domain}/module-b" : ""
    NEXT_PUBLIC_MODULE_C_URL = var.enable_module_c ? "https://${local.customer_domain}/module-c" : ""
    NEXT_PUBLIC_API_BASE_URL = "https://${local.customer_domain}/api"
    } : {
    PLATFORM_SHARED_URL   = "https://${local.customer_domain}/shared"
    PLATFORM_AUTH_URL     = "https://${local.customer_domain}/auth"
    PLATFORM_MODULE_A_URL = var.enable_module_a ? "https://${local.customer_domain}/module-a" : ""
    PLATFORM_MODULE_B_URL = var.enable_module_b ? "https://${local.customer_domain}/module-b" : ""
    PLATFORM_MODULE_C_URL = var.enable_module_c ? "https://${local.customer_domain}/module-c" : ""
  }
}
