moved {
  from = kubernetes_secret.platform_secrets
  to   = kubernetes_secret.platform_secrets[0]
}
moved {
  from = kubernetes_secret.dockerhub_creds
  to   = kubernetes_secret.dockerhub_creds[0]
}
