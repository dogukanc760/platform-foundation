variable "secrets_mode" {

  type    = string
  default = "legacy"
}

variable "external_secret_manifests" {

  type    = list(string)
  default = []
}

resource "helm_release" "external_secrets" {

  count            = var.secrets_mode == "external" ? 1 : 0
  name             = "external-secrets"
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  version          = "2.15.0"
  namespace        = "external-secrets"
  create_namespace = true
  values = [yamlencode({
    installCRDs = true, resources = {
      requests = {
        cpu = "50m", memory = "64Mi"
        }, limits = {
        cpu = "500m", memory = "256Mi"
      }

    }

    }
  )]
  wait    = true
  timeout = 600

}

resource "kubectl_manifest" "secret_namespace" {
  for_each  = toset([for manifest in var.external_secret_manifests : yamldecode(manifest).metadata.namespace])
  yaml_body = yamlencode({ apiVersion = "v1", kind = "Namespace", metadata = { name = each.value } })
  lifecycle { prevent_destroy = true }
}
resource "kubectl_manifest" "external_secret" {

  for_each = {
    for i, manifest in var.external_secret_manifests : tostring(i) => manifest
  }

  yaml_body  = each.value
  depends_on = [helm_release.external_secrets, kubectl_manifest.secret_namespace]

}

moved {

  from = kubernetes_secret.cloudflare_api_token
  to   = kubernetes_secret.cloudflare_api_token[0]
}

