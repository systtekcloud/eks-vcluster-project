#!/usr/bin/env bash
# Pre-destroy cleanup for the EKS platform.
#
# Terraform does NOT own resources created dynamically by in-cluster
# controllers. Run this BEFORE `terraform destroy` or you will hit:
#   - IGW DependencyViolation (leftover NLB/ALB holding public EIPs)
#   - Orphaned EC2 instances from Karpenter (cluster gone, no controller
#     to terminate them — they keep billing)
#
# Usage: ./scripts/pre-destroy.sh
# Requires: kubectl pointed at the target cluster.

set -euo pipefail

ctx=$(kubectl config current-context)
echo ">> kubectl context: ${ctx}"
read -rp ">> Proceed with pre-destroy on this cluster? [y/N] " ans
[[ "${ans}" == "y" || "${ans}" == "Y" ]] || { echo "aborted"; exit 1; }

echo ""
echo ">> [1/3] Deleting all Services of type=LoadBalancer (frees NLBs/ALBs + EIPs)"
kubectl get svc -A --field-selector spec.type=LoadBalancer \
  -o custom-columns=NS:.metadata.namespace,NAME:.metadata.name --no-headers || true

kubectl delete svc -A --field-selector spec.type=LoadBalancer --timeout=5m --ignore-not-found

# Wait for AWS to actually deprovision the NLBs/ALBs (they hold public EIPs)
echo "   Waiting 30s for AWS to deprovision NLBs..."
sleep 30

echo ""
echo ">> [2/3] Deleting all Karpenter NodeClaims (terminates EC2 via controller)"
if kubectl get crd nodeclaims.karpenter.sh >/dev/null 2>&1; then
  kubectl get nodeclaims -o custom-columns=NAME:.metadata.name,NODE:.status.nodeName --no-headers || true
  kubectl delete nodeclaims --all --timeout=10m --ignore-not-found
else
  echo "   (Karpenter CRD not present, skipping)"
fi

echo ""
echo ">> [3/3] Waiting for Karpenter-managed nodes to drain"
# Nodos con label karpenter.sh/nodepool son de Karpenter
remaining=$(kubectl get nodes -l karpenter.sh/nodepool --no-headers 2>/dev/null | wc -l || echo 0)
if [[ "${remaining}" -gt 0 ]]; then
  echo "   ${remaining} Karpenter node(s) still present, waiting up to 5m..."
  for _ in {1..30}; do
    sleep 10
    remaining=$(kubectl get nodes -l karpenter.sh/nodepool --no-headers 2>/dev/null | wc -l || echo 0)
    [[ "${remaining}" -eq 0 ]] && break
  done
fi

echo ""
echo ">> Cleanup done. You can now run: terraform destroy"
echo ">> Reminder: verify no orphan EC2 in the AWS console (tag karpenter.sh/nodepool)."
