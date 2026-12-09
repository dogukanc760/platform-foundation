resource "terraform_data" "split_state_required" {
  lifecycle {
    precondition {
      condition     = var.secrets_mode == "legacy" && !var.release_policy.managed
      error_message = "Managed releases and external secrets require the separate cluster/customer stacks."
    }
  }
}
