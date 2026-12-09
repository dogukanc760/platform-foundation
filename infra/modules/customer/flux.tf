


resource "kubectl_manifest" "flux_image_repo_api" {
  count = var.platform_enabled && !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "image.toolkit.fluxcd.io/v1beta2"
    kind       = "ImageRepository"
    metadata = {
      name      = "sample-api"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      image    = var.api_image_repo
      interval = "1m"
      secretRef = {
        name = "registry-credentials"
      }
    }
  })

  depends_on = [kubernetes_secret.dockerhub_creds]
}

resource "kubectl_manifest" "flux_image_repo_ui" {
  for_each = var.platform_enabled && !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? local.ui_images : {}

  yaml_body = yamlencode({
    apiVersion = "image.toolkit.fluxcd.io/v1beta2"
    kind       = "ImageRepository"
    metadata = {
      name      = "sample-ui-${each.key}"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      image    = each.value
      interval = "1m"
      secretRef = {
        name = "registry-credentials"
      }
    }
  })

  depends_on = [kubernetes_secret.dockerhub_creds]
}


resource "kubectl_manifest" "flux_image_policy_api" {
  count = var.platform_enabled && !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "image.toolkit.fluxcd.io/v1beta2"
    kind       = "ImagePolicy"
    metadata = {
      name      = "sample-api"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      imageRepositoryRef = {
        name = "sample-api"
      }
      policy = {
        semver = {
          range = ">=0.0.0 <0.1.0"
        }
      }
    }
  })

  depends_on = [kubectl_manifest.flux_image_repo_api]
}

resource "kubectl_manifest" "flux_image_policy_ui" {
  for_each = var.platform_enabled && !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? local.ui_images : {}

  yaml_body = yamlencode({
    apiVersion = "image.toolkit.fluxcd.io/v1beta2"
    kind       = "ImagePolicy"
    metadata = {
      name      = "sample-ui-${each.key}"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      imageRepositoryRef = {
        name = "sample-ui-${each.key}"
      }
      policy = {
        semver = {
          range = ">=0.0.0"
        }
      }
    }
  })

  depends_on = [kubectl_manifest.flux_image_repo_ui]
}

resource "kubectl_manifest" "flux_image_repo_integration" {
  for_each = (!var.release_policy.managed && var.auto_update && var.enable_integration && !var.enable_argocd) ? {
    "integration"    = "registry.example.invalid/workloads/integration"
    "integration-ui" = "registry.example.invalid/workloads/integration-ui"
  } : {}

  yaml_body = yamlencode({
    apiVersion = "image.toolkit.fluxcd.io/v1beta2"
    kind       = "ImageRepository"
    metadata = {
      name      = each.key
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      image    = each.value
      interval = "1m"
      secretRef = {
        name = "registry-credentials"
      }
    }
  })

  depends_on = [kubernetes_secret.dockerhub_creds]
}

resource "kubectl_manifest" "flux_image_policy_integration" {
  for_each = (!var.release_policy.managed && var.auto_update && var.enable_integration && !var.enable_argocd) ? {
    "integration"    = ">=0.14.0 <1.0.0"
    "integration-ui" = ">=1.0.0 <2.0.0"
  } : {}

  yaml_body = yamlencode({
    apiVersion = "image.toolkit.fluxcd.io/v1beta2"
    kind       = "ImagePolicy"
    metadata = {
      name      = each.key
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    spec = {
      imageRepositoryRef = {
        name = each.key
      }
      policy = {
        semver = {
          range = each.value
        }
      }
    }
  })

  depends_on = [kubectl_manifest.flux_image_repo_integration]
}


resource "kubectl_manifest" "flux_image_updater_sa" {
  count = !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "ServiceAccount"
    metadata = {
      name      = "flux-image-updater"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
  })
}

resource "kubectl_manifest" "flux_image_updater_role" {
  count = !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "rbac.authorization.k8s.io/v1"
    kind       = "Role"
    metadata = {
      name      = "flux-image-updater"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    rules = [
      {
        apiGroups = ["apps"]
        resources = ["deployments"]
        verbs     = ["get", "list", "patch", "update"]
      },
      {
        apiGroups = ["image.toolkit.fluxcd.io"]
        resources = ["imagepolicies"]
        verbs     = ["get", "list"]
      }
    ]
  })
}

resource "kubectl_manifest" "flux_image_updater_rolebinding" {
  count = !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "rbac.authorization.k8s.io/v1"
    kind       = "RoleBinding"
    metadata = {
      name      = "flux-image-updater"
      namespace = kubernetes_namespace.this.metadata[0].name
    }
    roleRef = {
      apiGroup = "rbac.authorization.k8s.io"
      kind     = "Role"
      name     = "flux-image-updater"
    }
    subjects = [{
      kind      = "ServiceAccount"
      name      = "flux-image-updater"
      namespace = kubernetes_namespace.this.metadata[0].name
    }]
  })

  depends_on = [
    kubectl_manifest.flux_image_updater_sa,
    kubectl_manifest.flux_image_updater_role,
  ]
}

resource "kubectl_manifest" "flux_image_updater_cronjob" {
  count = !var.release_policy.managed && var.auto_update && !var.platform_gitops_enabled ? 1 : 0

  force_conflicts   = true
  server_side_apply = true

  yaml_body = yamlencode({
    apiVersion = "batch/v1"
    kind       = "CronJob"
    metadata = {
      name      = "flux-image-updater"
      namespace = kubernetes_namespace.this.metadata[0].name
      labels = {
        "app.kubernetes.io/name"       = "flux-image-updater"
        "app.kubernetes.io/part-of"    = "flux"
        "app.kubernetes.io/managed-by" = "terraform"
      }
    }
    spec = {
      schedule                   = "*/1 * * * *" # Her 1 dakikada
      concurrencyPolicy          = "Forbid"      # Önceki bitmeden yenisini başlatma
      successfulJobsHistoryLimit = 1
      failedJobsHistoryLimit     = 3
      startingDeadlineSeconds    = 120
      jobTemplate = {
        spec = {
          backoffLimit            = 0
          activeDeadlineSeconds   = 900
          ttlSecondsAfterFinished = 86400
          template = {
            spec = {
              serviceAccountName = "flux-image-updater"
              restartPolicy      = "Never"
              imagePullSecrets   = [{ name = "registry-credentials" }]
              volumes = [{
                name = "kubectl"
                hostPath = {
                  path = "/usr/bin/kubectl"
                  type = "File"
                }
              }]
              containers = [{
                name            = "updater"
                image           = "busybox:1.37"
                imagePullPolicy = "IfNotPresent"
                volumeMounts = [{
                  name      = "kubectl"
                  mountPath = "/usr/local/bin/kubectl"
                  readOnly  = true
                }]
                resources = {
                  requests = { cpu = "10m", memory = "32Mi" }
                  limits   = { cpu = "100m", memory = "64Mi" }
                }
                command = ["/bin/sh", "-c"]
                args = [<<-SCRIPT
                  set -e
                  NS="${kubernetes_namespace.this.metadata[0].name}"
                  UPDATED=0

                  BLOCKED=$(kubectl get deployments -n "$NS" -o 'jsonpath={range .items[*]}{.metadata.annotations.platform\.platform.example.invalid\.com/release-blocked}{"\n"}{end}')
                  if printf '%s' "$BLOCKED" | grep -q true; then
                    echo "[flux-updater] release is blocked; operator recovery required"
                    exit 1
                  fi
                  do_update() {
                    DEPLOY=$1; CONTAINER=$2; IMAGE=$3
                    kubectl set image "deploy/$DEPLOY" -n "$NS" "$CONTAINER=$IMAGE"
                    if ! kubectl rollout status "deploy/$DEPLOY" -n "$NS" --timeout=90s; then
                      kubectl annotate "deploy/$DEPLOY" -n "$NS" platform.example.invalid/release-blocked=true --overwrite
                      echo "[flux-updater] release failed; rollout stopped without a scale cycle"
                      exit 1
                    fi
                  }

                  LATEST_API=$(kubectl get imagepolicy sample-api -n "$NS" -o jsonpath='{.status.latestImage}' 2>/dev/null || echo "")
                  if [ -n "$LATEST_API" ]; then
                    CURRENT_API=$(kubectl get deploy sample-api -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || echo "")
                    if [ "$LATEST_API" != "$CURRENT_API" ] && [ -n "$CURRENT_API" ]; then
                      echo "[flux-updater] API: $CURRENT_API -> $LATEST_API"
                      do_update sample-api api "$LATEST_API"
                      UPDATED=$((UPDATED+1))
                    fi
                  fi

                  for MODULE in shared auth module-a module-b module-c; do
                    DEPLOY_NAME="sample-ui-$MODULE"
                    LATEST=$(kubectl get imagepolicy "sample-ui-$MODULE" -n "$NS" -o jsonpath='{.status.latestImage}' 2>/dev/null || echo "")
                    if [ -n "$LATEST" ]; then
                      CURRENT=$(kubectl get deploy "$DEPLOY_NAME" -n "$NS" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || echo "")
                      if [ "$LATEST" != "$CURRENT" ] && [ -n "$CURRENT" ]; then
                        echo "[flux-updater] UI/$MODULE: $CURRENT -> $LATEST"
                        do_update "$DEPLOY_NAME" "$MODULE" "$LATEST"
                        UPDATED=$((UPDATED+1))
                      fi
                    fi
                  done

                  for SB in integration integration-ui; do
                    LATEST=$(kubectl get imagepolicy "$SB" -n "$NS" -o jsonpath='{.status.latestImage}' 2>/dev/null || echo "")
                    if [ -n "$LATEST" ]; then
                      CURRENT=$(kubectl get deploy "$SB" -n "$NS" -o jsonpath="{.spec.template.spec.containers[?(@.name=='$SB')].image}" 2>/dev/null || echo "")
                      if [ "$LATEST" != "$CURRENT" ] && [ -n "$CURRENT" ]; then
                        echo "[flux-updater] Sample Integration/$SB: $CURRENT -> $LATEST"
                        do_update "$SB" "$SB" "$LATEST"
                        UPDATED=$((UPDATED+1))
                      fi
                    fi
                  done

                  echo "[flux-updater] Done. $UPDATED deployment(s) updated."
                SCRIPT
                ]
              }]
            }
          }
        }
      }
    }
  })

  depends_on = [
    kubectl_manifest.flux_image_updater_rolebinding,
    kubectl_manifest.flux_image_policy_api,
    kubectl_manifest.flux_image_policy_ui,
    helm_release.api,
    helm_release.ui,
  ]
}
