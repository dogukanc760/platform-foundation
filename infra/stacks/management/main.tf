variable "kubeconfig_path" {

  type = string
}

variable "kubeconfig_context" {

  type = string
}

variable "execution_binding" {

  type = object({
    deployment_id = string, cluster_uid = string, state_id = string
    }
  )
}

variable "chart_archives" {

  type = map(string)
}

variable "chart_sha256" {

  type = map(string)
}

variable "chart_values" {

  type = any
}

variable "certificate_issuer" {

  type = string
}

variable "management_domain" {

  type = string
}

provider "kubernetes" {

  config_path    = var.kubeconfig_path
  config_context = var.kubeconfig_context
}

provider "helm" {

  kubernetes {

    config_path    = var.kubeconfig_path
    config_context = var.kubeconfig_context
  }

}

provider "kubectl" {

  config_path    = var.kubeconfig_path
  config_context = var.kubeconfig_context
}

locals {

  namespaces = {
    rancher = "cattle-system", atlantis = "atlantis", vault = "vault", external-secrets = "external-secrets", semaphore = "semaphore"
  }


}

resource "kubernetes_namespace" "management" {

  for_each = local.namespaces
  metadata {
    name = each.value
  }

  lifecycle {
    prevent_destroy = true
  }


}

resource "kubectl_manifest" "vault_tls" {

  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1", kind = "Certificate",
    metadata = {
      name = "vault-tls", namespace = "vault"
    },
    spec = {
      secretName = "vault-tls", issuerRef = {
        kind = "ClusterIssuer", name = var.certificate_issuer
      },
      dnsNames = ["vault", "vault.vault.svc", "vault.vault.svc.cluster.local", "vault-internal", "*.vault-internal", "*.vault-internal.vault.svc.cluster.local"],
      usages = ["server auth", "client auth"], privateKey = {
        rotationPolicy = "Always"
      }

    }


    }
  )
  depends_on = [kubernetes_namespace.management]

}

resource "kubectl_manifest" "rancher_tls" {

  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1", kind = "Certificate",
    metadata = {
      name = "rancher-tls", namespace = "cattle-system"
    },
    spec = {
      secretName = "tls-rancher-ingress", issuerRef = {
        kind      = "ClusterIssuer", name = var.certificate_issuer
      }, dnsNames = ["rancher.${var.management_domain}"]
    }


    }
  )
  depends_on = [kubernetes_namespace.management]

}

resource "helm_release" "management" {

  for_each        = local.namespaces
  name            = each.key
  namespace       = each.value
  chart           = var.chart_archives[each.key]
  values          = [yamlencode(var.chart_values[each.key])]
  wait            = each.key != "vault"
  timeout         = 900
  atomic          = each.key != "vault"
  cleanup_on_fail = true
  lifecycle {

    prevent_destroy = true
    precondition {

      condition     = filesha256(var.chart_archives[each.key]) == var.chart_sha256[each.key] && length(var.execution_binding.cluster_uid) > 0
      error_message = "Verified chart archive and explicit cluster identity required."

    }


  }

  depends_on = [kubernetes_namespace.management, kubectl_manifest.vault_tls, kubectl_manifest.rancher_tls]

}

