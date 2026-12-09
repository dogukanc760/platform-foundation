
output "ingress_lb_ip" {
  description = "Ingress-nginx LoadBalancer IP"
  value       = try(helm_release.ingress_nginx[0].status, "pending")
}

output "cert_manager_ready" {
  description = "cert-manager hazır mı"
  value       = helm_release.cert_manager.status == "deployed"
}
