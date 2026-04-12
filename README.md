# Lab02 — EKS Monitoring with Prometheus & Grafana

Production-ready EKS cluster with a full monitoring stack, automated via GitLab CI/CD.

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│  VPC 10.0.0.0/16  (eu-west-1)                                  │
│  ┌──────────────────┐  ┌──────────────────────────────────────┐ │
│  │ Public Subnets    │  │ Private Subnets                      │ │
│  │ ┌──────┐          │  │ ┌─────────────────────────────────┐  │ │
│  │ │ NAT  │──────────│──│▶│ EKS Cluster (v1.34)             │  │ │
│  │ │ GW   │          │  │ │ ┌─────────┐  ┌───────────────┐  │  │ │
│  │ └──────┘          │  │ │ │ System  │  │ Karpenter     │  │  │ │
│  │ ┌──────┐          │  │ │ │ Nodes   │  │ Nodes (auto)  │  │  │ │
│  │ │ IGW  │          │  │ │ │ (2x t3) │  │ (m5/c5/c6i)   │  │  │ │
│  │ └──────┘          │  │ │ └─────────┘  └───────────────┘  │  │ │
│  └──────────────────┘  │ └─────────────────────────────────┘  │ │
│                         └──────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
         │
         │ OIDC Federation
         ▼
┌─────────────────┐     ┌──────────────────────────────┐
│  GitLab CI/CD   │────▶│  Terraform → Helm → Verify   │
└─────────────────┘     └──────────────────────────────┘
```

## Tech Stack

| Component | Technology |
|---|---|
| Infrastructure | Terraform >= 1.10. S3 backend (native locking) |
| Cluster | EKS 1.34.Managed Node Group + Karpenter |
| Monitoring | kube-prometheus-stack (Prometheus + Grafana + Alertmanager) |
| CI/CD | GitLab CI with OIDC federation (no static credentials) |

## Prerequisites

- AWS CLI v2 + configured credentials
- Terraform >= 1.10
- kubectl
- Helm 3
- GitLab account with admin access to the project

## Quick Start

```bash
# 1. Deploy infrastructure
cd terraform
cp terraform.tfvars.example terraform.tfvars  # Edit with your values
terraform init && terraform apply

# 2. Configure kubeconfig
aws eks update-kubeconfig --region eu-west-1 --name lab02-eks-monitoring-dev

# 3. Deploy monitoring stack
cd ../helm/charts/monitoring
helm dependency build
helm upgrade --install monitoring . -n monitoring --create-namespace -f values.yaml -f values-dev.yaml
```

## Project Structure

```
├── terraform/           # EKS infra (VPC, EKS, Karpenter, GitLab OIDC)
├── helm/charts/         # Monitoring Helm chart (kube-prometheus-stack)
├── k8s/manifests/       # Raw K8s manifests (namespace, sample-app, Karpenter CRDs)
├── .gitlab-ci.yml       # CI/CD pipeline (OIDC auth)
├── .gitlab/ci/          # Modular pipeline jobs
├── .gitlab/runner/      # Runner setup guide
└── docs/                # Full documentation
```

## Documentation

- [Architecture](docs/architecture.md) — Design decisions, diagrams, trade-offs
- [GitLab OIDC Setup](docs/gitlab-oidc-setup.md) — AWS OIDC provider + IAM Role configuration
- [Deployment Guide](docs/deployment-guide.md) — Step-by-step deployment instructions
- [Karpenter Guide](docs/karpenter-guide.md) — Operating Karpenter (scaling, consolidation, rotation)
- [Cost Optimization](docs/cost-optimization.md) — NAT, Spot, gp3, cost estimation
- [Operations](docs/operations.md) — Troubleshooting, alerting, backups, upgrades

## Teardown

```bash
# Reverse order: monitoring → infrastructure
helm uninstall monitoring -n monitoring
cd terraform && terraform destroy
```

## License

MIT
