# Getting Started

Bootstrap the AWS infrastructure layer. Once Terraform completes, ArgoCD auto-syncs the platform from [gitops-base-platform](https://gitlab.com/eks-vcluster-platform/gitops-base-platform.git).

Typical session: ~15 min infra + ~20 min platform sync.

## Prerequisites

```bash
terraform version   # >= 1.10
aws --version       # v2
kubectl version --client
helm version        # >= 3.14
```

AWS profile `devops` configured with credentials that can assume the `eksadmin` role.

## Step 1 — Clone and configure

```bash
git clone git@gitlab.com:eks-vcluster-platform/eks-vcluster.git
cd eks-vcluster
```

Create `terraform/02-core-infra/terraform.tfvars` (gitignored):

```hcl
aws_profile         = "devops"
aws_assume_role_arn = "arn:aws:iam::<ACCOUNT_ID>:role/eksadmin"
region              = "eu-west-1"
```

## Step 2 — Bootstrap (one-time)

Creates S3 state bucket and GitLab OIDC federation. Survives cluster destroy — only run once per AWS account.

```bash
cd terraform/01-bootstrap
terraform init
terraform apply
```

## Step 3 — Core infrastructure

```bash
cd ../02-core-infra
terraform init -backend-config="profile=devops"
terraform apply -var-file="environments/dev.tfvars"
```

Expected: ~15 min. Creates VPC, EKS, Karpenter, AWS LBC, EBS CSI, ArgoCD + App of Apps.

```bash
# Configure kubectl
aws eks update-kubeconfig \
  --region eu-west-1 \
  --name eks-vcluster-dev \
  --role-arn arn:aws:iam::<ACCOUNT_ID>:role/eksadmin \
  --profile devops

kubectl get nodes          # 2 nodes Ready
kubectl get pods -n argo   # argocd-* Running
```

## Step 4 — Watch platform sync

ArgoCD pulls from `gitops-base-platform` and syncs all components automatically.

```bash
# Port-forward ArgoCD UI
kubectl port-forward svc/argocd-server -n argo 8080:80 &

# Admin password
kubectl -n argo get secret argocd-initial-admin-secret \
  -o jsonpath="{.data.password}" | base64 -d && echo
```

Open http://localhost:8080. For next steps (Vault bootstrap, app deployment) see the [gitops-base-platform runbooks](https://gitlab.com/eks-vcluster-platform/gitops-base-platform/-/tree/main/docs/runbooks).

## Teardown

```bash
# 1. Pre-destroy cleanup (required — removes NLBs and Karpenter nodes before TF destroy)
./scripts/pre-destroy.sh

# 2. Destroy infrastructure
cd terraform/02-core-infra
terraform destroy -var-file="environments/dev.tfvars"
```

Cost drops to ~$0. The 01-bootstrap resources (S3, GitLab OIDC) survive intentionally.

## Troubleshooting

| Symptom | Command | Likely cause |
|---|---|---|
| `No valid credential sources` | Check `aws_profile` in tfvars | Wrong profile or expired credentials |
| ArgoCD app stuck `OutOfSync` | `kubectl describe application <name> -n argo` | Repo not reachable or YAML error |
| Vault pod not starting | `kubectl describe pod vault-0 -n vault` | PVC pending — check StorageClass |
| vCluster pods `Pending` | `kubectl get nodeclaim -A` | Karpenter provisioning nodes, wait 60s |
| IGW destroy fails | Run `./scripts/pre-destroy.sh` first | Leftover NLB holding public EIPs |
| EC2 orphans after destroy | `aws ec2 describe-instances --filters Name=tag:karpenter.sh/nodepool,Values=*` | Karpenter nodes not drained before destroy |
