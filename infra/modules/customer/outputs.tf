
output "namespace" {
  description = "Müşteri namespace"
  value       = kubernetes_namespace.this.metadata[0].name
}

output "customer_url" {
  description = "Müşteri URL"
  value       = "https://${local.customer_domain}"
}

output "api_endpoint" {
  description = "API internal endpoint"
  value       = local.api_internal
}
