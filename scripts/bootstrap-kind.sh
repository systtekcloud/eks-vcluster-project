#!/usr/bin/env bash
# Bootstrap ArgoCD + platform stack on a local kind cluster.
#
# Usage: ./scripts/bootstrap-kind.sh [cluster-name] [repo-url] [branch]
#   cluster-name  defaults to "platform-local"
#   repo-url      defaults to the GitLab remote (change if using platform-gitops repo)
#   branch        defaults to "dev"
#
# Requires: kind, kubectl, helm

set -euo pipefail

CLUSTER=${1:-platform-local}
REPO_URL=${2:-https://gitlab.com/eks-vcluster-platform/eks-vcluster.git}
BRANCH=${3:-dev}
ARGOCD_NS=argo
ARGOCD_VERSION="7.8.26"   # keep in sync with terraform/modules/argocd/variables.tf

echo ">> [1/4] Creating kind cluster: ${CLUSTER}"
if kind get clusters 2>/dev/null | grep -q "^${CLUSTER}$"; then
  echo "   already exists, skipping"
else
  kind create cluster --name "${CLUSTER}" --wait 60s
fi

echo ""
echo ">> [2/4] Installing ArgoCD"
kubectl create namespace "${ARGOCD_NS}" --dry-run=client -o yaml | kubectl apply -f -
helm upgrade --install argocd argo-cd \
  --repo https://argoproj.github.io/argo-helm \
  --version "${ARGOCD_VERSION}" \
  --namespace "${ARGOCD_NS}" \
  --set server.service.type=NodePort \
  --set "configs.params.server\.insecure=true" \
  --wait --timeout 300s

echo ""
echo ">> [3/4] Applying platform root Application (kind overlay)"
kubectl apply -f - <<EOF
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: argo-apps-kind
  namespace: ${ARGOCD_NS}
  finalizers:
    - resources-finalizer.argocd.argoproj.io
spec:
  project: default
  sources:
    - repoURL: ${REPO_URL}
      targetRevision: ${BRANCH}
      path: gitops/platform/base
      directory:
        recurse: true
        include: "*.yaml"
    - repoURL: ${REPO_URL}
      targetRevision: ${BRANCH}
      path: gitops/platform/overlays/kind
      directory:
        recurse: true
        include: "*.yaml"
  destination:
    server: https://kubernetes.default.svc
    namespace: ${ARGOCD_NS}
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
      allowEmpty: true
    syncOptions:
      - CreateNamespace=true
      - PruneLast=true
EOF

echo ""
echo ">> [4/4] ArgoCD UI access"
echo "   kubectl port-forward svc/argocd-server -n ${ARGOCD_NS} 8080:80"
echo "   admin password: kubectl -n ${ARGOCD_NS} get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
echo ""
echo ">> Done. Platform syncing via ArgoCD."
