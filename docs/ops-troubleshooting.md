# Operations & Troubleshooting

Infrastructure-layer operations. Platform-component issues (Prometheus, Grafana, Alertmanager, Vault, APISIX) live in the [gitops-base-platform runbooks](https://gitlab.com/eks-vcluster-platform/gitops-base-platform/-/tree/main/docs/runbooks).

## Pods Stuck in Pending

```bash
kubectl describe pod <pod> -n <namespace>

# 1. No Karpenter capacity → check NodePool limits
kubectl get nodepool default -o jsonpath='{.status}'
kubectl get nodeclaims

# 2. PVC pending → check StorageClass (gp3 default) and EBS CSI
kubectl get pvc -A
kubectl get sc
```

## Karpenter Nodes Not Launching

```bash
# Controller logs
kubectl logs -n kube-system -l app.kubernetes.io/name=karpenter -c controller --tail=100

# Common causes:
# 1. EC2NodeClass subnet selector not matching → tag karpenter.sh/discovery=eks-vcluster-<env>
kubectl get ec2nodeclass default -o yaml
# 2. IAM permissions on the Karpenter controller role
# 3. Instance type not available in the AZ
```

See [components/01-karpenter.md](components/01-karpenter.md) for the full Karpenter guide.

## ArgoCD Applications OutOfSync

```bash
kubectl get applications -n argo
kubectl describe application <name> -n argo   # repo reachable? YAML valid?
```

The App-of-Apps pulls from `gitops-base-platform`. If everything is `OutOfSync`, check the repo URL / target revision wired in `terraform/02-core-infra/environments/<env>.tfvars` (`gitops_repo_url`, `gitops_target_revision`).

## AWS LBC Not Provisioning an NLB

A `Service type: LoadBalancer` with `aws-load-balancer-*` annotations needs the AWS Load Balancer Controller (installed by `terraform/modules/addons`).

```bash
kubectl get deploy -n kube-system aws-lbc-aws-load-balancer-controller
kubectl logs -n kube-system deploy/aws-lbc-aws-load-balancer-controller --tail=100
kubectl describe svc <svc> -n <namespace>   # look for LBC events
```

IRSA role: `eks-vcluster-aws-lbc-role` on SA `kube-system/aws-lbc-aws-load-balancer-controller`.

## GitLab OIDC Token Rotation

Tokens are ephemeral (per job, ~1h) — no manual rotation. If GitLab rotates its TLS cert and the provider thumbprint drifts, re-apply the bootstrap layer:

```bash
cd terraform/01-bootstrap
terraform apply -target=module.gitlab_oidc
```

See [components/02-gitlab-oidc.md](components/02-gitlab-oidc.md).

## Teardown Failures

Always run the pre-destroy cleanup **before** `terraform destroy` — it drains LoadBalancer Services and Karpenter NodeClaims so NLBs release EIPs (IGW detach) and no EC2 nodes are orphaned:

```bash
./scripts/pre-destroy.sh
cd terraform/02-core-infra
terraform destroy -var-file="environments/<env>.tfvars"
```

| Symptom | Cause | Fix |
|---|---|---|
| IGW destroy fails | Leftover NLB holding public EIPs | Run `scripts/pre-destroy.sh` first |
| EC2 orphans after destroy | Karpenter nodes not drained | `pre-destroy.sh`; then check `tag:karpenter.sh/nodepool` |
| `DependencyViolation` on subnets | ENIs from LB/pods still attached | Ensure LB Services deleted, wait, retry |
