# Design: APISIX on EKS via Terraform (ETDP-36)

> Status: **design / pending implementation**. No HCL for the APISIX module yet.
> Goal: install the APISIX chart on EKS **via Terraform**, closing the EKS side of
> [ETDP-36](https://systtekcloud.atlassian.net/browse/ETDP-36). The GitOps side is done:
> the `overlays/eks/apisix/application.yaml` overlay was removed from the gitops repo, so
> ArgoCD no longer installs the chart on EKS — it only manages the route objects
> (`ApisixRoute` / `ApisixTls`).
>
> **ETDP-36 framing:** move the APISIX chart to an external Helm install **using the same
> model as Vault** — infrastructure provisioning (chart) separated from configuration
> management (routes in ArgoCD). Secrets follow the platform pattern: **Vault + VSO**.

## Context

- **ETDP-36 model:** the gateway (APISIX chart) is installed as infrastructure
  (outside ArgoCD); route objects stay in GitOps.
  - kind → `cluster-kind-dev-to-pro/scripts/05-install-apisix.sh` (Helm).
  - EKS → **this Terraform** (the equivalent).
- **Repo version floor:** Terraform `>= 1.10`; providers `aws ~> 5`, `helm ~> 2`,
  `kubernetes ~> 2`, `kubectl ~> 2`. The `helm`/`kubernetes` providers are already
  authenticated against EKS via `aws eks get-token` (see `02-core-infra/main.tf`).
- **Reference pattern:** `modules/karpenter` and `modules/addons` (`helm_release` + IRSA IAM role).

## Implementation order (dependencies)

### 1. AWS Load Balancer Controller — ✅ DONE

> Already implemented on branch `dev`. The APISIX module can depend on it as-is.

The AWS LBC is installed by **`terraform/modules/addons`** (`helm_release "aws_lbc"`,
repo `https://aws.github.io/eks-charts`, chart `aws-load-balancer-controller`,
version `var.aws_lbc_chart_version`). Its IRSA role is `eks-vcluster-aws-lbc-role`
(policy `modules/eks/policies/aws-lbc-policy.json`), SA
`kube-system/aws-lbc-aws-load-balancer-controller`. This satisfies the NLB annotations
(`service.beta.kubernetes.io/aws-load-balancer-*`) on the APISIX Service — no extra work needed.

### 2. Admin-key source in EKS — **Vault** (decided)

Per ETDP-36 ("same model as Vault") and the platform's Vault + VSO pattern, the admin key
comes from **Vault**, mirroring kind — **not** AWS Secrets Manager. On kind the key lives at
`secret/platform/apisix/dev` and the install script reads it before invoking Helm; EKS follows
the same path per environment (`secret/platform/apisix/<env>`), already listed in the
vault-seed runbook (ETDP-18/31).

- ⚠️ **Prerequisite (not yet in this repo):** Vault must be deployed on EKS and seeded
  *before* APISIX. ETDP-30: *"Vault se instala externamente antes del stack GitOps."* There is
  no Vault module in `lab02` yet — this dependency has to be resolved first (external Helm
  install of Vault, same model, then `vault-seed`).
- Read the key in Terraform via the `vault` provider (`data "vault_kv_secret_v2"`) and inject it
  into the `helm_release` with `set_sensitive`. Never put the key in variables/tfvars in
  cleartext (it lands in the state); on TF 1.11+ consider `write_only`.
- Longer term the key can be delivered to the APISIX pod by **VSO** (`VaultStaticSecret` →
  k8s Secret) instead of a Helm `set`, keeping it out of the Terraform state entirely.

### 3. Module `apisix` (`helm_release`)

- `terraform/modules/apisix/` with `helm_release "apisix"`:
  - repo `https://charts.apiseven.com`, chart `apisix`, pinned `version`
    (kind landed on `2.16.0` — pin explicitly, not `latest`).
  - `namespace = "ingress-apisix"`.
  - **etcd bundled** (`etcd.enabled=true`) — same as kind after the migration.
  - `ingress-controller.enabled = true` (required: it translates `ApisixRoute` objects).
  - Service values with the NLB annotations (port them from the removed overlay; see the
    git history of `gitops/platform/overlays/eks/apisix/application.yaml`).
  - admin key via `set_sensitive` from step 2.
  - `depends_on = [module.addons]`  (LBC must exist before the LB Service is created).
- Wire the module into `terraform/02-core-infra/main.tf` alongside `karpenter`/`argocd`/`addons`.

## Must analyse before executing (ETDP-36)

- **cert-manager integration:** TLS certificates reference the APISIX namespace/services —
  verify there is no dependency on ArgoCD sync order once the chart is external.
- **vCluster sync:** vClusters sync Ingress/routes to the host APISIX — verify this still works
  when APISIX is installed outside ArgoCD.
- **Bootstrap order:** APISIX must be up **before** any `ApisixRoute` object is applied by
  ArgoCD (and Vault must be up + seeded before APISIX, per step 2).

## Validation (once implemented)

```bash
terraform fmt -check
terraform validate
terraform plan -out=apisix.tfplan     # review the artifact BEFORE applying
# after apply:
kubectl get svc -n ingress-apisix apisix-gateway   # EXTERNAL-IP = NLB hostname
kubectl get apisixroute -A                          # published routes
```

## Rollback

- `terraform destroy -target=module.apisix`.
- GitOps reversal: the `ApisixRoute`/`ApisixTls` objects stay in ArgoCD; nothing is lost.
- Remember `scripts/pre-destroy.sh` drains the APISIX NLB before a full destroy.

## References

- kind migration (same principle): `lab03-gitops-base/docs/runbooks/14-apisix-argocd-to-helm-migration.md`
- kind base values: `cluster-kind-dev-to-pro/components/apisix/apisix-values/values-apisix.yaml`
- Removed overlay (EKS NLB values): git history of
  `lab03-gitops-base/gitops/platform/overlays/eks/apisix/application.yaml`
