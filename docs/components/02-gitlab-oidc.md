# GitLab OIDC — AWS Authentication

**OIDC federation** between GitLab CI/CD and AWS lets pipelines assume an IAM Role without storing static AWS credentials. It is provisioned in the **`01-bootstrap`** layer (`terraform/modules/gitlab-oidc`), which runs once per account from a local machine.

## How It Works

```text
GitLab CI Job                    AWS
────────────                    ───
1. Job starts
2. GitLab issues JWT ──────────▶ 3. AWS OIDC Provider validates JWT
   (id_token with               4. STS issues temporary credentials
    sub: project_path:...)  ◀──── 5. Job uses AWS with temp creds
```

Resources created by `01-bootstrap` (default `project_name = eks-vcluster-platform`):

| Resource | Name |
|---|---|
| OIDC provider | `eks-vcluster-platform-gitlab-oidc` |
| CI role | `eks-vcluster-platform-gitlab-ci` |
| TF state bucket | `eks-vcluster-platform-tfstate` |
| Human admin role | `eksadmin` (for local Terraform + EKS access) |

## Step 1 — Create the OIDC provider + CI role (Terraform)

Set `gitlab_project_path` in `terraform/01-bootstrap/terraform.tfvars`:

```hcl
gitlab_project_path = "eks-vcluster-platform/eks-vcluster"
```

Then apply once from your local machine (using a profile that can create IAM):

```bash
cd terraform/01-bootstrap
terraform init
terraform apply
```

This creates the OIDC provider **and** the `eks-vcluster-platform-gitlab-ci` role in one step. Manual (console) creation is not needed.

## Step 2 — Trust policy (managed by the module)

The module wires this trust relationship automatically; shown for reference:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/gitlab.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": { "gitlab.com:aud": "https://gitlab.com" },
        "StringLike": {
          "gitlab.com:sub": "project_path:eks-vcluster-platform/eks-vcluster:ref_type:branch:ref:*"
        }
      }
    }
  ]
}
```

The `sub` condition restricts which project/branch may assume the role. Tighten `ref:*` to `ref:main` to limit to the default branch only.

### Permissions attached to the CI role

The role runs the full `02-core-infra` layer, so it carries two inline policies (`terraform/modules/gitlab-oidc/main.tf`):

| Policy | Scope |
|---|---|
| `EKSAccess` | `DescribeCluster`, `ListClusters`, `AccessKubernetesApi` |
| `TerraformAccess` | EC2/VPC, S3 on `eks-vcluster-platform-tfstate`, IAM (Karpenter/LBC/EBS IRSA), SQS + EventBridge (Spot interruption) |

## Step 3 — Configure GitLab CI/CD

### 3.1 Add CI/CD variable

**Settings → CI/CD → Variables**:

| Key | Value | Protected | Masked |
|---|---|---|---|
| `ROLE_ARN` | `arn:aws:iam::ACCOUNT_ID:role/eks-vcluster-platform-gitlab-ci` | ✅ | ✅ |

Get the value from the bootstrap output:

```bash
cd terraform/01-bootstrap
terraform output gitlab_ci_role_arn
```

### 3.2 Use id_tokens in the pipeline

```yaml
my_job:
  id_tokens:
    GITLAB_OIDC_TOKEN:
      aud: https://gitlab.com
  script:
    - >
      export $(
        aws sts assume-role-with-web-identity
        --role-arn $ROLE_ARN
        --role-session-name "gitlab-ci-${CI_JOB_ID}"
        --web-identity-token $GITLAB_OIDC_TOKEN
        --duration-seconds 3600
        --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]'
        --output text
        | awk '{print "AWS_ACCESS_KEY_ID="$1, "AWS_SECRET_ACCESS_KEY="$2, "AWS_SESSION_TOKEN="$3}'
      )
    - aws sts get-caller-identity  # Verify it works
```

## Step 4 — Validate

Run a job that only calls `aws sts get-caller-identity`. On success:

```json
{
  "UserId": "AROA...:gitlab-ci-12345",
  "Account": "123456789012",
  "Arn": "arn:aws:sts::123456789012:assumed-role/eks-vcluster-platform-gitlab-ci/gitlab-ci-12345"
}
```

## Token rotation

GitLab OIDC tokens are ephemeral (issued per job, ~1h). No manual rotation needed. If GitLab rotates its TLS certificate and the provider thumbprint drifts, re-apply the bootstrap layer:

```bash
cd terraform/01-bootstrap
terraform apply -target=module.gitlab_oidc
```

## Troubleshooting

| Error | Cause | Fix |
|---|---|---|
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | Trust policy misconfigured | Check `sub` claim matches your project path |
| `Token is expired` | Job ran too long | Increase `--duration-seconds` or re-assume mid-job |
| `Audience in token doesn't match` | Wrong `aud` in id_tokens | Must be `https://gitlab.com` |
| `No OpenIDConnect provider found` | Bootstrap not applied | Run `terraform apply` in `01-bootstrap` |
| `project_path doesn't match` | Wrong `gitlab_project_path` | Check exact path in GitLab (case-sensitive) |
