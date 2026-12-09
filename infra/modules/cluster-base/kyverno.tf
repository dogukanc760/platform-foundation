
variable "kyverno_enabled" {
  type        = bool
  default     = false
  description = "Kyverno admission controller + Audit-mode policy'leri kur. Enforce'a geçiş review tamamlandıkça policy bazında yapılır."
}

resource "helm_release" "kyverno" {
  count = var.kyverno_enabled ? 1 : 0

  name             = "kyverno"
  repository       = "https://kyverno.github.io/kyverno"
  chart            = "kyverno"
  version          = "3.2.6" # ⚠️ pilotta `helm search repo kyverno/kyverno` ile teyit
  namespace        = "kyverno"
  create_namespace = true

  values = [yamlencode({
    admissionController  = { replicas = 1 }
    backgroundController = { replicas = 1 }
    cleanupController    = { replicas = 1 }
    reportsController    = { replicas = 1 }
  })]
}

locals {
  kyverno_policies = {
    disallow-privileged = {
      message = "privileged container yasak"
      pattern = jsonencode({ spec = { containers = [{ "=(securityContext)" = { "=(privileged)" = "false" } }] } })
    }
    disallow-latest-tag = {
      message = ":latest tag yasak — digest/semver pinle"
      pattern = jsonencode({ spec = { containers = [{ image = "!*:latest" }] } })
    }
    require-resource-limits = {
      message = "resource.limits.memory zorunlu"
      pattern = jsonencode({ spec = { containers = [{ resources = { limits = { memory = "?*" } } }] } })
    }
    require-run-as-nonroot = {
      message = "runAsNonRoot:true zorunlu (O1 ilerleyince Enforce olacak)"
      pattern = jsonencode({ spec = { "=(securityContext)" = { "=(runAsNonRoot)" = "true" } } })
    }
  }
}

resource "kubectl_manifest" "kyverno_policy" {
  for_each = { for k, v in local.kyverno_policies : k => v if var.kyverno_enabled }

  yaml_body = yamlencode({
    apiVersion = "kyverno.io/v1"
    kind       = "ClusterPolicy"
    metadata = {
      name = each.key
      annotations = {
        "policies.kyverno.io/title" = each.key
      }
    }
    spec = {
      validationFailureAction = "Audit" # RAPOR — bloklamaz
      background              = true
      rules = [{
        name = each.key
        match = {
          any = [{
            resources = {
              kinds      = ["Pod"]
              namespaces = ["*"]
            }
          }]
        }
        exclude = {
          any = [{
            resources = { namespaces = ["kube-system", "kyverno", "cattle-system", "calico-system", "tigera-operator", "monitoring", "velero", "flux-system"] }
          }]
        }
        validate = {
          message = each.value.message
          pattern = jsondecode(each.value.pattern)
        }
      }]
    }
  })

  depends_on = [helm_release.kyverno]
}
