
output "customer_url" {
  description = "Müşteri URL"
  value       = module.customer.customer_url
}

output "namespace" {
  description = "K8s namespace"
  value       = module.customer.namespace
}

output "api_endpoint" {
  description = "API internal endpoint"
  value       = module.customer.api_endpoint
}

output "grafana_url" {
  description = "Grafana URL"
  value       = var.enable_monitoring ? "https://grafana.${var.base_domain}" : "monitoring disabled"
}

output "ingress_lb_ip" {
  description = "Ingress LoadBalancer IP"
  value       = module.cluster_base.ingress_lb_ip
}
