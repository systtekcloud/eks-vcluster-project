# Deployment Guide

Step-by-step guide to deploy the full EKS monitoring stack.

## Prerequisites

| Tool | Version | Install |
|---|---|---|
| AWS CLI | v2 | `brew install awscli` or [docs](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) |
| Terraform | >= 1.10 | `brew install terraform` or [docs](https://developer.hashicorp.com/terraform/install) |
| kubectl | >= 1.31 | `brew install kubectl` |
| Helm | 3.x | `brew install helm` |

```bash
# Verify
aws --version && terraform --version && kubectl version --client && helm version
```

## Step 1: Configure AWS Credentials

```bash
aws configure
# Or use SSO:
aws sso login --profile your-profile
```

## Step 2: Create S3 Backend Bucket

```bash
aws s3 mb s3://lab02-eks-monitoring-tfstate --region eu-west-1
aws s3api put-bucket-versioning \
  --bucket lab02-eks-monitoring-tfstate \
  --versioning-configuration Status=Enabled
```

## Step 3: Deploy Infrastructure

```bash
cd terraform

# Configure variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set gitlab_project_path at minimum

# Initialize and apply
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Expected outputs:
```
cluster_name = "lab02-eks-monitoring-dev"
cluster_endpoint = "https://XXXX.eks.eu-west-1.amazonaws.com"
gitlab_ci_role_arn = "arn:aws:iam::XXXX:role/lab02-eks-monitoring-gitlab-ci"
kubeconfig_command = "aws eks update-kubeconfig ..."
```

## Step 4: Configure kubeconfig

```bash
# Use the output command
aws eks update-kubeconfig --region eu-west-1 --name lab02-eks-monitoring-dev

# Verify access
kubectl get nodes
# Should show 2 system nodes (t3.medium) in Ready state
```

## Step 5: Verify Karpenter

```bash
# Check Karpenter controller is running
kubectl get pods -n kube-system -l app.kubernetes.io/name=karpenter

# Apply Karpenter CRDs
kubectl apply -f ../k8s/manifests/karpenter-nodepool.yaml

# Verify NodePool
kubectl get nodepools
kubectl get ec2nodeclasses
```

## Step 6: Deploy Monitoring Stack

```bash
cd ../helm/charts/monitoring

# Build dependencies
helm dependency build

# Install (dev environment)
helm upgrade --install monitoring . \
  --namespace monitoring \
  --create-namespace \
  --values values.yaml \
  --values values-dev.yaml \
  --wait --timeout 10m

# Verify pods
kubectl get pods -n monitoring
# Wait for all pods to be Running (Karpenter will provision nodes as needed)
```

## Step 7: Access Grafana

```bash
# Port forward
kubectl port-forward svc/monitoring-kube-prometheus-stack-grafana 3000:80 -n monitoring

# Open http://localhost:3000
# Username: admin
# Password: (check with)
kubectl get secret monitoring-kube-prometheus-stack-grafana -n monitoring \
  -o jsonpath="{.data.admin-password}" | base64 -d
```

## Step 8: Access Prometheus

```bash
kubectl port-forward svc/monitoring-kube-prometheus-stack-prometheus 9090:9090 -n monitoring
# Open http://localhost:9090
```

## Step 9: Deploy Sample App

```bash
kubectl apply -f ../k8s/manifests/sample-app.yaml
kubectl apply -f ../k8s/manifests/servicemonitor.yaml

# Verify metrics
kubectl port-forward svc/sample-app 9113:9113 -n monitoring
curl http://localhost:9113/metrics
```

## Teardown

**Important:** Follow reverse order to avoid orphaned resources.

```bash
# 1. Remove sample app
kubectl delete -f k8s/manifests/servicemonitor.yaml
kubectl delete -f k8s/manifests/sample-app.yaml

# 2. Remove monitoring stack
helm uninstall monitoring -n monitoring

# 3. Remove Karpenter CRDs (terminates provisioned nodes)
kubectl delete -f k8s/manifests/karpenter-nodepool.yaml

# 4. Wait for Karpenter nodes to terminate
kubectl get nodes  # Wait until only system nodes remain

# 5. Destroy infrastructure
cd terraform
terraform destroy
```
