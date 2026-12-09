
resource "kubernetes_secret" "argocd_platform_repo" {
  count = var.enable_argocd && var.platform_gitops_enabled && var.argocd_git_repo_token != "" && var.secrets_mode == "legacy" ? 1 : 0

  metadata {
    name      = "platform-foundation-repo"
    namespace = "argocd"
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }

  data = {
    type     = "git"
    url      = var.argocd_git_repo_url
    username = var.argocd_git_repo_username
    password = var.argocd_git_repo_token
  }

  type = "Opaque"

  depends_on = [terraform_data.policy_guard, helm_release.argocd]
}


resource "kubectl_manifest" "argocd_app_platform_api" {
  count = var.platform_enabled && var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "sample-api"
      namespace = "argocd"
      annotations = var.release_policy.managed ? {} : {
        "argocd-image-updater.argoproj.io/image-list"          = "api=${var.api_image_repo}"
        "argocd-image-updater.argoproj.io/api.update-strategy" = "semver"
        "argocd-image-updater.argoproj.io/api.helm.image-name" = "image.repository"
        "argocd-image-updater.argoproj.io/api.helm.image-tag"  = "image.tag"
        "argocd-image-updater.argoproj.io/api.pull-secret"     = "pullsecret:argocd/argocd-dockerhub"
        "argocd-image-updater.argoproj.io/write-back-method"   = "argocd"
      }
    }
    spec = {
      project = var.release_policy.managed ? local.namespace : "default"
      source = {
        repoURL        = var.argocd_git_repo_url
        targetRevision = var.argocd_git_target_revision
        path           = "infra/helm/sample-api"
        helm = {
          values = "${yamlencode(local.api_base_values)}\n${local.probe_yaml}"
        }
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = local.namespace
      }
      syncPolicy = local.platform_sync_policy
    }
  })



  depends_on = [kubectl_manifest.argocd_project, terraform_data.policy_guard, helm_release.argocd, kubernetes_secret.argocd_platform_repo, kubernetes_secret.platform_secrets]
}

locals {
  ui_iu_alias = {
    shared     = "shared"
    auth       = "auth"
    module-a   = "module-a"
    module-b   = "module-b"
    "module-c" = "module-c"
  }
  ui_iu_image_list = join(",", [for k, a in local.ui_iu_alias : "${a}=${local.ui_images[k]}"])
  ui_iu_annotations = merge(
    {
      "argocd-image-updater.argoproj.io/image-list"        = local.ui_iu_image_list
      "argocd-image-updater.argoproj.io/write-back-method" = "argocd"
    },
    merge([for k, a in local.ui_iu_alias : {
      "argocd-image-updater.argoproj.io/${a}.update-strategy" = "semver"
      "argocd-image-updater.argoproj.io/${a}.helm.image-tag"  = "modules.${k}.image.tag"
      "argocd-image-updater.argoproj.io/${a}.helm.image-name" = "modules.${k}.image.repository"
      "argocd-image-updater.argoproj.io/${a}.pull-secret"     = "pullsecret:argocd/argocd-dockerhub"
    }]...)
  )
}

resource "kubectl_manifest" "argocd_app_platform_ui" {
  count = var.platform_enabled && var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name        = "sample-ui"
      namespace   = "argocd"
      annotations = var.release_policy.managed ? {} : local.ui_iu_annotations
    }
    spec = {
      project = var.release_policy.managed ? local.namespace : "default"
      source = {
        repoURL        = var.argocd_git_repo_url
        targetRevision = var.argocd_git_target_revision
        path           = "infra/helm/sample-ui"
        helm = {
          values = yamlencode(local.ui_helm_values) # frontend.tf ile tek kaynak
        }
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = local.namespace
      }
      syncPolicy = local.platform_sync_policy
    }
  })



  depends_on = [kubectl_manifest.argocd_project, terraform_data.policy_guard, helm_release.argocd, kubernetes_secret.argocd_platform_repo, kubernetes_secret.dockerhub_creds]
}


resource "kubernetes_secret" "argocd_dockerhub" {
  count = var.enable_argocd && var.platform_gitops_enabled && !var.release_policy.managed ? 1 : 0

  metadata {
    name      = "argocd-dockerhub"
    namespace = "argocd"
  }
  type = "kubernetes.io/dockerconfigjson"
  data = {
    ".dockerconfigjson" = jsonencode({
      auths = {
        (var.registry_server) = {
          username = var.registry_username
          password = var.registry_token
          auth     = base64encode("${var.registry_username}:${var.registry_token}")
        }
        "registry-1.docker.io" = {
          username = var.registry_username
          password = var.registry_token
          auth     = base64encode("${var.registry_username}:${var.registry_token}")
        }
      }
    })
  }

  depends_on = [terraform_data.policy_guard, helm_release.argocd]
}

resource "helm_release" "argocd_image_updater" {
  count = var.enable_argocd && var.platform_gitops_enabled && !var.release_policy.managed ? 1 : 0

  name       = "argocd-image-updater"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-image-updater"
  version    = var.argocd_image_updater_chart_version
  namespace  = "argocd"

  values = [yamlencode({
    config = {
      argocd = {
        grpcWeb    = true
        serverAddr = "argocd-server.argocd.svc.cluster.local"
        insecure   = true
        plaintext  = true
      }
      registries = [{
        name        = "Docker Hub"
        prefix      = "docker.io"
        api_url     = "https://registry-1.docker.io"
        ping        = true
        default     = true
        credentials = "pullsecret:argocd/argocd-dockerhub"
      }]
    }
    resources = {
      requests = { cpu = "20m", memory = "48Mi" }
      limits   = { memory = "128Mi" }
    }
    extraArgs = ["--interval", "2m"]
  })]

  depends_on = [terraform_data.policy_guard, helm_release.argocd, kubernetes_secret.argocd_dockerhub]
}
