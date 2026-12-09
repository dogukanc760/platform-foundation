
variable "optional_components" {
  type    = object({ headlamp = optional(bool, true), loki = optional(bool, true) })
  default = {}
}
