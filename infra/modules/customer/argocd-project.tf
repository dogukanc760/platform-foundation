resource "kubectl_manifest" "argocd_project" {
  count = var.release_policy.managed && (var.enable_argocd || var.platform_gitops_enabled) ? 1 : 0
  yaml_body = yamlencode({ apiVersion = "argoproj.io/v1alpha1", kind = "AppProject",
    metadata = { name = local.namespace, namespace = "argocd" },
    spec = {
      sourceRepos              = [var.argocd_git_repo_url]
      destinations             = [{ namespace = local.namespace, server = "https://kubernetes.default.svc" }]
      clusterResourceWhitelist = []
      namespaceResourceWhitelist = [
        { group = "apps", kind = "Deployment" }, { group = "apps", kind = "StatefulSet" },
        { group = "", kind = "Service" }, { group = "", kind = "ConfigMap" }, { group = "", kind = "PersistentVolumeClaim" },
        { group = "networking.k8s.io", kind = "Ingress" }, { group = "networking.k8s.io", kind = "NetworkPolicy" },
        { group = "autoscaling", kind = "HorizontalPodAutoscaler" }, { group = "policy", kind = "PodDisruptionBudget" }
      ]
      orphanedResources = { warn = true }
    }
  })
  depends_on = [helm_release.argocd, kubernetes_namespace.this, terraform_data.policy_guard]
}
