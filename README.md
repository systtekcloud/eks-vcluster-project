# EKS Platform

A production-grade Kubernetes platform template on AWS EKS. Designed as a learning ground for Platform Engineering with GitOps — deploy a full platform stack in minutes, destroy it when done.

## What This Builds

One `terraform apply` + ArgoCD sync gives you:

- **EKS cluster** with Karpenter autoscaling (spot-first, scale to zero when idle)
- **GitOps** via ArgoCD with App of Apps pattern
- **Multi-environment** isolation via vCluster (dev / pre / pro) on a single cluster
- **Secrets management** — HashiCorp Vault + Vault Secrets Operator (apps see native K8s Secrets)
- **Ingress** — APISIX API Gateway backed by AWS Load Balancer Controller
- **Observability** — Prometheus Stack + Grafana (SSO via Keycloak)
- **Databases** — CloudNativePG (PostgreSQL) and MongoDB Community operators
- **Cloud resources** — Crossplane AWS providers (RDS, S3 on demand)
- **Backup** — Velero → S3
- **Promotion pipeline** — Kargo (dev → pre → pro)
- **Policy enforcement** — Kyverno (namespace isolation, pod security)
- **Auth** — Keycloak (Grafana SSO today, APISIX JWT validation next)

Apps deploy via an **umbrella Helm chart** that bundles the app with its full platform needs (DB, secrets, monitoring rules, dashboards, ingress, backup) as opt-in feature flags.

## Architecture

```
AWS Account
└── VPC (3 AZs)
    └── EKS Host Cluster
        ├── kube-system:  Karpenter, AWS LBC
        ├── argocd:       ArgoCD + Kargo
        ├── platform:     Vault, Prometheus, Grafana, Keycloak,
        │                 APISIX, Velero, Crossplane,
        │                 CloudNativePG op, MongoDB op, Kyverno
        ├── vcluster-dev  → apps in dev
        ├── vcluster-pre  → apps in pre
        └── vcluster-pro  → apps in pro
```

See [docs/02-architecture.md](docs/02-architecture.md) for the full design.

## Stack

| Layer | Technology |
|---|---|
| Infra | Terraform ≥ 1.10, AWS provider ~> 5.0 |
| Cluster | EKS 1.35, Karpenter 1.1.x |
| GitOps | ArgoCD 2.x, Kargo 1.x |
| Multi-env | vCluster 0.20.x |
| Ingress | APISIX + AWS Load Balancer Controller |
| Secrets | HashiCorp Vault OSS + Vault Secrets Operator |
| Auth | Keycloak |
| Observability | kube-prometheus-stack, Grafana |
| Databases | CloudNativePG, MongoDB Community Operator |
| Cloud resources | Crossplane (provider-aws-s3, provider-aws-rds) |
| Backup | Velero + velero-plugin-for-aws |
| Policy | Kyverno |
| CI/CD | GitLab CI with OIDC federation (no static credentials) |

## Prerequisites

```bash
# Required tools
terraform >= 1.10
aws-cli v2
kubectl
helm >= 3.14
argocd-cli       # optional, for CLI operations
```

AWS credentials with `devops` profile configured. The `terraform.tfvars` must be populated — see [docs/01-getting-started.md](docs/01-getting-started.md).

## Quick Start

```bash
# 1. Bootstrap — S3 state bucket + GitLab OIDC
cd terraform/01-bootstrap
terraform init && terraform apply

# 2. Core infra — VPC, EKS, Karpenter, ArgoCD
cd ../02-core-infra
terraform init
terraform apply -var-file="environments/dev.tfvars"

# 3. Configure kubeconfig
aws eks update-kubeconfig --region eu-west-1 --name eks-vcluster-dev

# 4. Seed Vault secrets (required before platform components start)
# See the gitops-base-platform runbooks

# 5. Watch ArgoCD sync the platform
kubectl port-forward svc/argocd-server -n argo 8080:443
# Open http://localhost:8080
```

Full step-by-step in [docs/01-getting-started.md](docs/01-getting-started.md).

## Deploying an App

Apps use the umbrella chart at `charts/app-umbrella/`:

```bash
helm install my-app charts/app-umbrella/ \
  --set app.image.repository=my-registry/my-app \
  --set namespace=my-app \
  --set postgresql.enabled=true \
  --set monitoring.enabled=true \
  --set ingress.enabled=true \
  --set ingress.host=my-app.example.com
```

See [docs/runbooks/deploy-app.md](docs/runbooks/deploy-app.md).

## Teardown

Terraform doesn't own resources created dynamically by in-cluster controllers
(NLBs from Services, EC2 from Karpenter). Run the pre-destroy cleanup first or
you'll hit IGW `DependencyViolation` and orphan EC2 instances that keep billing.

```bash
./scripts/pre-destroy.sh                       # drains LBs + Karpenter nodes
cd terraform/02-core-infra
terraform destroy -var-file="environments/dev.tfvars"
# Cost drops to ~$0. S3 state bucket and GitLab OIDC role survive (01-bootstrap).
```

## Repository Structure

```
├── terraform/
│   ├── 01-bootstrap/        # S3 state, GitLab OIDC
│   ├── 02-core-infra/       # VPC, EKS, Karpenter, ArgoCD
│   └── modules/             # vpc, eks, karpenter, gitlab-oidc
├── gitops/
│   ├── platform/            # ArgoCD App of Apps + platform components
│   └── apps/                # ArgoCD Applications for business apps
├── charts/
│   └── app-umbrella/        # Umbrella chart template for apps
└── docs/
    ├── 01-getting-started.md   # Full bootstrap guide
    ├── 02-architecture.md      # Design decisions and diagrams
    ├── 03-cost-optimization.md # Infra cost levers
    ├── ops-troubleshooting.md  # Infra ops & teardown
    ├── components/             # Per-component deep dives (karpenter, gitlab-oidc)
    └── design/                 # Design notes (apisix-eks)
```

## Documentation

| Doc | Description |
|---|---|
| [Getting Started](docs/01-getting-started.md) | Full bootstrap from zero |
| [Architecture](docs/02-architecture.md) | Design decisions, component interactions, trade-offs |
| [Cost Optimization](docs/03-cost-optimization.md) | Infra cost estimate and optimization levers |
| [Operations & Troubleshooting](docs/ops-troubleshooting.md) | Infra ops, teardown, common failures |
| [Karpenter](docs/components/01-karpenter.md) | Autoscaling operations and configuration |
| [GitLab OIDC](docs/components/02-gitlab-oidc.md) | AWS OIDC federation for CI/CD |
| [APISIX on EKS (design)](docs/design/apisix-eks.md) | ETDP-36: install APISIX gateway via Terraform |

Platform-component runbooks (Vault seed, app deploy, Kargo promotion) live in the [gitops-base-platform](https://gitlab.com/eks-vcluster-platform/gitops-base-platform) repo.
