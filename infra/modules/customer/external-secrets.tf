resource "kubectl_manifest" "external_secret" {
  for_each   = { for i, manifest in var.external_secret_manifests : tostring(i) => manifest }
  yaml_body  = each.value
  depends_on = [kubernetes_namespace.this, terraform_data.policy_guard]
}
