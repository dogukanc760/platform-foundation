
locals {
  netpol_enabled = var.network_policy_enabled ? 1 : 0
}

resource "kubectl_manifest" "netpol_default_deny" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "default-deny-all"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = {}
      policyTypes = ["Ingress", "Egress"]
    }
  })
  depends_on = [kubernetes_namespace.this]
}

resource "kubectl_manifest" "netpol_allow_dns" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "allow-dns-egress"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = {}
      policyTypes = ["Egress"]
      egress = [{
        to = [{ namespaceSelector = { matchLabels = { "kubernetes.io/metadata.name" = "kube-system" } } }]
        ports = [
          { protocol = "UDP", port = 53 },
          { protocol = "TCP", port = 53 },
        ]
      }]
    }
  })
  depends_on = [kubernetes_namespace.this]
}

resource "kubectl_manifest" "netpol_allow_intra" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "allow-intra-namespace"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = {}
      policyTypes = ["Ingress", "Egress"]
      ingress     = [{ from = [{ podSelector = {} }] }]
      egress      = [{ to = [{ podSelector = {} }] }]
    }
  })
  depends_on = [kubernetes_namespace.this]
}

resource "kubectl_manifest" "netpol_allow_ingress_controller" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "allow-from-ingress-nginx"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = {}
      policyTypes = ["Ingress"]
      ingress = [{
        from = [{ namespaceSelector = { matchLabels = { "kubernetes.io/metadata.name" = "ingress-nginx" } } }]
        ports = [
          { protocol = "TCP", port = 8080 }, # WAF proxy
          { protocol = "TCP", port = 3001 }, # sample-api
          { protocol = "TCP", port = 3000 }, # 2.x UI pod'ları (auth/dashboard/operator/... Next.js) — migrasyonla 80→3000
          { protocol = "TCP", port = 80 },   # eski UI / frontend-router
        ]
      }]
    }
  })
  depends_on = [kubernetes_namespace.this]
}

resource "kubectl_manifest" "netpol_allow_monitoring" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "allow-from-monitoring"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = {}
      policyTypes = ["Ingress"]
      ingress = [{
        from = [{ namespaceSelector = { matchLabels = { "kubernetes.io/metadata.name" = "monitoring" } } }]
      }]
    }
  })
  depends_on = [kubernetes_namespace.this]
}

resource "kubectl_manifest" "netpol_allow_db_egress" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "allow-db-egress"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = { matchLabels = { "app.kubernetes.io/name" = "sample-api" } }
      policyTypes = ["Egress"]
      egress = [{
        to    = [for cidr in(length(var.database_network.allowed_cidrs) > 0 ? var.database_network.allowed_cidrs : ["${var.db_host}/32"]) : { ipBlock = { cidr = cidr } }]
        ports = [{ protocol = "TCP", port = var.db_port }]
      }]
    }
  })
  depends_on = [kubernetes_namespace.this]
}

data "kubernetes_service" "ingress_nginx" {
  count = local.netpol_enabled
  metadata {
    name      = "ingress-nginx-controller"
    namespace = "ingress-nginx"
  }
}

resource "kubectl_manifest" "netpol_allow_ui_egress_ingress" {
  count = local.netpol_enabled

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "allow-ui-egress-ingress"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      podSelector = { matchExpressions = [{ key = "app.kubernetes.io/name", operator = "Exists" }] }
      policyTypes = ["Egress"]
      egress = [{
        to = [
          { namespaceSelector = { matchLabels = { "kubernetes.io/metadata.name" = "ingress-nginx" } } },
          { ipBlock = { cidr = "${data.kubernetes_service.ingress_nginx[0].spec[0].cluster_ip}/32" } },
        ]
        ports = [{ protocol = "TCP", port = 443 }]
      }]
    }
  })
  depends_on = [kubernetes_namespace.this]
}


resource "kubectl_manifest" "netpol_external_redis" {
  count = local.netpol_enabled > 0 && var.redis_endpoint.host != "" ? 1 : 0
  yaml_body = yamlencode({ apiVersion = "networking.k8s.io/v1", kind = "NetworkPolicy", metadata = { name = "external-redis", namespace = local.namespace },
  spec = { podSelector = { matchLabels = { "app.kubernetes.io/name" = "sample-api" } }, policyTypes = ["Egress"], egress = [{ to = [for cidr in var.redis_endpoint.allowed_cidrs : { ipBlock = { cidr = cidr } }], ports = [{ protocol = "TCP", port = var.redis_endpoint.port }] }] } })
  depends_on = [kubernetes_namespace.this]
}
