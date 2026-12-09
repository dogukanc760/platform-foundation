mock_provider "kubernetes" {}
mock_provider "helm" {}
mock_provider "kubectl" {}
mock_provider "vault" {}
variables {
  customer_name           = "fixture"
  db_host                 = "192.0.2.10"
  db_name                 = "fixture"
  db_schema               = "fixture"
  db_user                 = "fixture"
  secrets_mode            = "external"
  vault_enabled           = false
  kubeconfig_context      = "mock-only"
  execution_binding       = { deployment_id = "fixture", cluster_uid = "mock-uid", state_id = "mock-state" }
  cluster_ready           = true
  auto_update             = false
  platform_gitops_enabled = false
  release_policy          = { managed = true }
  enable_monitoring       = false
}
run "single_node_manual" {
  command = plan
  assert {
    condition     = !contains(keys(output.effective_contract.platform_sync), "automated")
    error_message = "Manual workloads must not acquire automatic synchronization."
  }
  assert {
    condition     = output.effective_contract.rollout.rollingUpdate.maxSurge == 0
    error_message = "Single-node default must not require surge capacity."
  }
}
run "ha_budget_includes_workers_surge_and_termination" {
  command = plan
  variables {
    api_replicas         = 2
    ui_replicas          = 2
    edge                 = { replicas = 2 }
    redis_endpoint       = { host = "redis.fixture", allowed_cidrs = ["192.0.2.20/32"], ha_verified = true }
    api_cpu_limit        = "2"
    hpa_enabled          = true
    hpa_max_replicas     = 4
    enable_probes        = true
    db_pool_max          = 100
    db_pool_min          = 1
    db_pool_min_idle     = 1
    db_connection_budget = 130
    reliability          = { topology = "ha", failure_domains = 3, max_surge = 1, max_unavailable = 0, terminating_pods = 1, db_pool_scope = "worker", db_reserved_connections = 10, waf_replicas = 2 }
  }
  assert {
    condition     = output.effective_contract.db_pool_max == 10
    error_message = "130 minus 10 reserved, divided by 6 simultaneous pods times 2 workers, must be 10."
  }
}
run "mixed_sync_modes" {
  command = plan
  variables {
    release_policy = { managed = true, platform_sync = "automatic", integration_sync = "manual" }
  }
  assert {
    condition     = contains(keys(output.effective_contract.platform_sync), "automated") && !contains(keys(output.effective_contract.integration_sync), "automated")
    error_message = "Workload synchronization policies must remain independent."
  }
}
