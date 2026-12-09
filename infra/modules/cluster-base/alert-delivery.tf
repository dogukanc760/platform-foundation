
variable "cluster_alerting" {
  type    = object({ enabled = optional(bool, false), existing_secret = optional(string, "platform-alerts") })
  default = {}
}
