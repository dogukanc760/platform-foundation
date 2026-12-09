variable "secrets_mode" {
  type    = string
  default = "legacy"
  validation {
    condition     = contains(["legacy", "external"], var.secrets_mode)
    error_message = "secrets_mode must be legacy or external."
  }
}
variable "release_policy" {
  type = object({
    managed               = optional(bool, false)
    platform_sync         = optional(string, "manual")
    platform_self_heal    = optional(bool, false)
    platform_prune        = optional(bool, false)
    integration_sync      = optional(string, "manual")
    integration_self_heal = optional(bool, false)
    integration_prune     = optional(bool, false)
    freeze                = optional(bool, false)
  })
  default = {}
  validation {
    condition     = contains(["manual", "automatic"], var.release_policy.platform_sync) && contains(["manual", "automatic"], var.release_policy.integration_sync)
    error_message = "sync must be manual or automatic."
  }
}
variable "image_digests" {
  type    = map(string)
  default = {}
  validation {
    condition     = alltrue([for d in values(var.image_digests) : can(regex("^sha256:[0-9a-f]{64}$", d))])
    error_message = "Image digests must be full sha256 digests."
  }
}
variable "reliability" {
  type = object({
    topology                  = optional(string, "unverified")
    failure_domains           = optional(number, 1)
    max_surge                 = optional(number, 0)
    max_unavailable           = optional(number, 1)
    min_ready_seconds         = optional(number, 10)
    progress_deadline_seconds = optional(number, 600)
    terminating_pods          = optional(number, 0)
    db_pool_scope             = optional(string, "pod")
    db_reserved_connections   = optional(number, 0)
    ephemeral_request         = optional(string, "64Mi")
    ephemeral_limit           = optional(string, "1Gi")
    quota_extra               = optional(map(string), {})
    waf_replicas              = optional(number, 1)
    psa_enforce               = optional(string, "")
  })
  default = {}
  validation {
    condition     = contains(["unverified", "single-node", "ha"], var.reliability.topology) && contains(["pod", "worker"], var.reliability.db_pool_scope) && var.reliability.max_surge >= 0 && var.reliability.max_unavailable >= 0 && (var.reliability.max_surge + var.reliability.max_unavailable > 0) && contains(["", "baseline", "restricted"], var.reliability.psa_enforce)
    error_message = "Invalid topology, DB scope, rollout or PSA policy."
  }
}
variable "argocd_install" {
  type    = bool
  default = true
}

variable "external_secret_manifests" {
  type    = list(string)
  default = []
}

variable "edge" {
  type    = object({ mode = optional(string, "legacy"), replicas = optional(number, 1), ingress_class = optional(string, "nginx"), chart_archive = optional(string, ""), chart_sha256 = optional(string, ""), retain_legacy = optional(bool, true) })
  default = {}
  validation {
    condition     = contains(["legacy", "traefik"], var.edge.mode) && var.edge.replicas >= 1 && (var.edge.mode != "traefik" || var.edge.ingress_class != "nginx")
    error_message = "Traefik migration needs a distinct ingress class and positive replicas."
  }
}

variable "redis_endpoint" {
  type    = object({ host = optional(string, ""), port = optional(number, 6379), allowed_cidrs = optional(list(string), []), ha_verified = optional(bool, false) })
  default = {}
  validation {
    condition     = (var.redis_endpoint.host == "" || can(regex("^[a-zA-Z0-9.-]+$", var.redis_endpoint.host))) && var.redis_endpoint.port > 0 && var.redis_endpoint.port <= 65535 && alltrue([for c in var.redis_endpoint.allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "Explicit DNS/IP Redis endpoint, valid port and CIDRs required."
  }
}

variable "cluster_alerting" {
  type    = object({ enabled = optional(bool, false), existing_secret = optional(string, "platform-alerts") })
  default = {}
}

variable "optional_components" {
  type    = object({ headlamp = optional(bool, true), loki = optional(bool, true) })
  default = {}
}

variable "registry_server" {
  type    = string
  default = "registry.example.invalid"
}

variable "database_network" {
  type    = object({ allowed_cidrs = optional(list(string), []) })
  default = {}
  validation {
    condition     = alltrue([for c in var.database_network.allowed_cidrs : can(cidrhost(c, 0))])
    error_message = "Database egress must use explicit valid CIDRs."
  }
}
