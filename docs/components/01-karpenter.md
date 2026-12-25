# Karpenter

Karpenter is the node autoscaler for the host EKS cluster. Terraform installs the **controller + CRDs** (`terraform/modules/karpenter`); the **NodePool** and **EC2NodeClass** objects are managed by ArgoCD from [gitops-base-platform](https://gitlab.com/eks-vcluster-platform/gitops-base-platform.git) (not in this repo).

## How Karpenter Works

```text
Pending Pod → Karpenter Controller → Evaluates NodePool → Launches EC2 → Pod Scheduled
                                         │
                                         ▼
                                    EC2NodeClass
                                    (AMI, subnets,
                                     security groups)
```

Karpenter watches for unschedulable pods, matches them against `NodePool` requirements, and provisions the optimal EC2 instance type.

## Key Resources

> These objects live in the gitops repo (`platform/components/karpenter`). Shown here for reference.

### NodePool

Defines **what** Karpenter can provision:

```yaml
spec:
  requirements:
    - key: karpenter.k8s.aws/instance-category
      values: ["m", "c"]           # Instance families
    - key: karpenter.sh/capacity-type
      values: ["on-demand", "spot"] # Pricing model
  limits:
    cpu: "10"                       # Max total vCPUs (karpenter_nodepool_cpu_limit)
```

### EC2NodeClass

Defines **how** nodes are configured. Node role and discovery tags come from Terraform:

```yaml
spec:
  role: eks-vcluster-eks-node-role          # created by module.eks
  amiSelectorTerms:
    - alias: al2023@latest                  # Amazon Linux 2023
  subnetSelectorTerms:
    - tags:
        karpenter.sh/discovery: eks-vcluster-dev   # = cluster_name (project_name-environment)
```

## Common Operations

### View Provisioned Nodes

```bash
# All Karpenter nodes
kubectl get nodes -l karpenter.sh/nodepool

# Detailed node info
kubectl get nodes -l karpenter.sh/nodepool -o wide

# Node claims (Karpenter's view)
kubectl get nodeclaims
```

### Check Capacity Usage

```bash
# Current usage vs limits
kubectl get nodepool default -o jsonpath='{.status}'
```

### Scale Up

Karpenter scales up automatically when pods are pending. To force it, deploy any workload that needs more capacity:

```bash
kubectl scale deployment <your-deployment> --replicas=10 -n <namespace>
# Karpenter provisions new nodes within seconds
```

### Consolidation

This project uses `WhenEmptyOrUnderutilized` consolidation:

- **WhenEmpty**: Removes nodes with no pods (after 60s)
- **WhenUnderutilized**: Replaces underutilized nodes with smaller instances

```bash
# Scale down and watch consolidation
kubectl scale deployment <your-deployment> --replicas=1 -n <namespace>
# After ~60s, excess nodes are terminated
```

### Update AMI

To rotate to a new AMI (edit the object in the gitops repo, ArgoCD applies it):

```bash
# Karpenter handles the rolling update when amiSelectorTerms changes.
# Or force rotation via expireAfter on the NodePool (default 720h / 30 days).
```

### Adjust Limits

Change `karpenter_nodepool_cpu_limit` in `terraform/02-core-infra/environments/<env>.tfvars`
(or edit the NodePool object in gitops for a live change).

## Spot Interruption Handling

`terraform/modules/karpenter` provisions an SQS queue for Spot interruptions:

1. AWS sends interruption notice to EventBridge
2. EventBridge routes to the SQS queue
3. Karpenter drains the node gracefully before termination

No action needed — this works automatically.

## Troubleshooting

| Symptom | Check | Fix |
|---|---|---|
| Pods stuck Pending | `kubectl get nodeclaims` | Check NodePool limits, EC2NodeClass subnet tags |
| Nodes not joining | EC2 console → instance status | Check node IAM role (`eks-vcluster-eks-node-role`), security groups |
| Wrong instance type | `kubectl describe nodeclaim` | Adjust NodePool requirements |
| Node not consolidating | `kubectl get nodepool -o yaml` | Verify disruption policy is set |
| Subnets not discovered | `kubectl get ec2nodeclass default -o yaml` | Tag `karpenter.sh/discovery` must equal `eks-vcluster-<env>` |
