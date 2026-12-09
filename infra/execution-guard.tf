variable "execution_binding" {
  description = "Runner-supplied identity after state/cluster discovery and pilot review."
  type = object({
    deployment_id = string
    cluster_uid   = string
    state_id      = string
  })
  default = null
}

resource "terraform_data" "execution_guard" {
  input = var.execution_binding
  lifecycle {
    precondition {
      condition = try(
        length(trimspace(var.execution_binding.deployment_id)) > 0 &&
        length(trimspace(var.execution_binding.cluster_uid)) > 0 &&
        length(trimspace(var.execution_binding.state_id)) > 0 &&
        length(trimspace(var.kubeconfig_context)) > 0,
        false
      )
      error_message = "Migration checkout: explicit deployment/cluster/state binding and kubeconfig_context required. Complete catalog preflight and live identity/state checks first."
    }
  }
}
