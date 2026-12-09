locals {
  sync_base = {
    syncOptions = ["ServerSideApply=true", "CreateNamespace=false"]
    retry       = { limit = 2, backoff = { duration = "15s", factor = 2, maxDuration = "2m" } }
  }
  platform_sync_policy = merge(local.sync_base,
    (!var.release_policy.managed || var.release_policy.platform_sync == "automatic") ? {
      automated = { prune = var.release_policy.managed ? var.release_policy.platform_prune : true, selfHeal = var.release_policy.managed ? var.release_policy.platform_self_heal : true }
  } : {})
  integration_sync_policy = merge(local.sync_base,
    var.release_policy.managed && var.release_policy.integration_sync == "automatic" ? {
      automated = { prune = var.release_policy.integration_prune, selfHeal = var.release_policy.integration_self_heal }
  } : {})
}
resource "terraform_data" "policy_guard" {
  lifecycle {
    precondition {
      condition     = !var.release_policy.managed || !var.auto_update
      error_message = "Git-managed releases require the legacy auto_update writer to be disabled."
    }
    precondition {
      condition     = var.reliability.topology != "ha" || (var.reliability.failure_domains >= 2 && var.api_replicas >= 2 && var.ui_replicas >= 2 && var.edge.replicas >= 2 && var.redis_endpoint.host != "" && var.redis_endpoint.ha_verified && length(var.redis_endpoint.allowed_cidrs) > 0 && !var.enable_integration && var.reliability.max_unavailable == 0 && var.reliability.max_surge >= 1 && var.enable_probes && (!var.waf_enabled || var.reliability.waf_replicas >= 2))
      error_message = "HA requires independent failure domains, API/UI/edge replicas, external verified HA Redis, probes and surge capacity. Legacy Sample Integration requires separate recovery design."
    }
    precondition {
      condition     = !var.platform_enabled || local.db_pool_max_safe >= max(var.db_pool_min, var.db_pool_min_idle)
      error_message = "DB budget is smaller than minimum pool demand including workers, surge and termination."
    }
    precondition {
      condition     = !(var.enable_integration && var.reliability.psa_enforce != "")
      error_message = "Legacy privileged Sample Integration needs an explicit separate namespace/security migration before PSA enforcement."
    }
  }
}
output "effective_contract" {
  value = {
    hpa_target_cpu        = var.hpa_target_cpu
    db_pool_max           = local.db_pool_max_safe
    max_simultaneous_pods = local.effective_max_replicas
    platform_sync         = local.platform_sync_policy
    integration_sync      = local.integration_sync_policy
    api_resources         = local.api_base_values.resources
    rollout               = local.api_base_values.strategy
    digests               = var.image_digests
  }
}
