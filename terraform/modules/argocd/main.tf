# -----------------------------------------------------------------------------
# ArgoCD + App of Apps bootstrap
# -----------------------------------------------------------------------------
resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argo"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_version
  wait             = true
  timeout          = 600

  values = [
    yamlencode({
      server = {
        service = {
          type = "ClusterIP"
        }
      }
      configs = {
        params = {
          "server.insecure" = true
        }
      }
    })
  ]
}

resource "helm_release" "app_of_apps" {
  name             = "platform-bootstrap"
  namespace        = "argo"
  create_namespace = false
  chart            = var.chart_path
  wait             = false

  set = [
    {
      name  = "application.repoURL"
      value = var.gitops_repo_url
    },
    {
      name  = "application.targetRevision"
      value = var.gitops_target_revision
    }
  ]

  depends_on = [helm_release.argocd]
}
