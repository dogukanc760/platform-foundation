
variable "edge" {
  type    = object({ mode = optional(string, "legacy"), replicas = optional(number, 1), ingress_class = optional(string, "nginx"), chart_archive = optional(string, ""), chart_sha256 = optional(string, ""), retain_legacy = optional(bool, true) })
  default = {}
  validation {
    condition     = contains(["legacy", "traefik"], var.edge.mode) && var.edge.replicas >= 1 && (var.edge.mode != "traefik" || var.edge.ingress_class != "nginx")
    error_message = "Traefik migration needs a distinct ingress class and positive replicas."
  }
}

moved {
  from = helm_release.ingress_nginx
  to   = helm_release.ingress_nginx[0]
}
resource "kubectl_manifest" "edge_class" {
  count     = var.edge.mode == "traefik" ? 1 : 0
  yaml_body = yamlencode({ apiVersion = "networking.k8s.io/v1", kind = "IngressClass", metadata = { name = var.edge.ingress_class }, spec = { controller = "k8s.io/ingress-nginx" } })
}
locals {
  edge_values = {
    deployment   = { replicas = var.edge.replicas }
    ingressClass = { enabled = false }
    ingressRoute = { dashboard = { enabled = false } }
    ports = {
      web       = { http = { middlewares = ["platform-rate@file", "platform-concurrency@file", "platform-body@file"] } }
      websecure = { http = { middlewares = ["platform-rate@file", "platform-concurrency@file", "platform-body@file"] } }
    }
    providers = {
      file = { enabled = true, content = { http = { middlewares = {
        platform-rate        = { rateLimit = { average = 50, burst = 100 } }
        platform-concurrency = { inFlightReq = { amount = 200 } }
        platform-body        = { buffering = { maxRequestBodyBytes = 52428800, memRequestBodyBytes = 131072 } }
      } } } }
      kubernetesIngress      = { enabled = false }
      kubernetesCRD          = { enabled = false }
      kubernetesIngressNGINX = { enabled = true, ingressClass = var.edge.ingress_class, ingressClassByName = true, watchIngressWithoutClass = false, disableSvcExternalName = true, publishService = { enabled = true } }
    }
    resources           = { requests = { cpu = "100m", memory = "128Mi", "ephemeral-storage" = "64Mi" }, limits = { cpu = "1", memory = "512Mi", "ephemeral-storage" = "1Gi" } }
    logs                = { access = { enabled = true, format = "json", fields = { general = { defaultmode = "keep", names = { RequestPath = "drop", RequestAddr = "drop" } }, headers = { defaultmode = "drop" } } } }
    affinity            = var.edge.replicas > 1 ? { podAntiAffinity = { requiredDuringSchedulingIgnoredDuringExecution = [{ topologyKey = "kubernetes.io/hostname", labelSelector = { matchLabels = { "app.kubernetes.io/name" = "traefik" } } }] } } : {}
    podDisruptionBudget = { enabled = var.edge.replicas > 1, minAvailable = 1 }
  }
}
resource "helm_release" "edge" {
  count            = var.edge.mode == "traefik" ? 1 : 0
  name             = "platform-edge"
  namespace        = "ingress-nginx"
  create_namespace = true
  chart            = var.edge.chart_archive
  values           = [yamlencode(local.edge_values)]
  wait             = true
  atomic           = true
  timeout          = 600
  lifecycle {
    precondition {
      condition     = try(filesha256(var.edge.chart_archive) == var.edge.chart_sha256, false)
      error_message = "A checksum-verified local Traefik chart archive is required."
    }
  }
  depends_on = [kubectl_manifest.edge_class]
}
