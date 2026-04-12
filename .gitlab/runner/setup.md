# GitLab Runner Setup Guide

## Overview

This project uses **OIDC federation** for AWS authentication — no static credentials needed.
The GitLab Runner only needs to be able to run Docker containers; AWS access is handled via temporary tokens obtained at runtime.

## Prerequisites

- Docker installed on the runner host
- GitLab Runner v15.7+ (for `id_tokens` support)

## Option A: Docker Runner on Local Machine

```bash
# 1. Install GitLab Runner
curl -L https://packages.gitlab.com/install/repositories/runner/gitlab-runner/script.deb.sh | sudo bash
sudo apt install gitlab-runner

# 2. Register the runner
sudo gitlab-runner register \
  --non-interactive \
  --url "https://gitlab.com" \
  --token "$RUNNER_REGISTRATION_TOKEN" \
  --executor "docker" \
  --docker-image "alpine:latest" \
  --description "EKS Monitoring Runner" \
  --tag-list "eks,terraform,helm" \
  --run-untagged="false"
```

## Option B: Runner on EC2

Same registration process, but running on an EC2 instance.
Note: Even on EC2, this project uses OIDC tokens (not instance profiles) for AWS auth.

## Configure CI/CD Variable

In GitLab go to **Settings → CI/CD → Variables** and add:

| Variable   | Value                                          | Protected | Masked |
|------------|------------------------------------------------|-----------|--------|
| `ROLE_ARN` | `arn:aws:iam::<ACCOUNT_ID>:role/lab02-eks-monitoring-gitlab-ci` | Yes | Yes |

The `ROLE_ARN` value is output by Terraform after `terraform apply` (see `gitlab_ci_role_arn` output).

## Verify Setup

Create a test pipeline job:

```yaml
test-oidc:
  id_tokens:
    GITLAB_OIDC_TOKEN:
      aud: https://gitlab.com
  image:
    name: amazon/aws-cli:2.22
    entrypoint: [""]
  script:
    - >
      export $(
        aws sts assume-role-with-web-identity
        --role-arn $ROLE_ARN
        --role-session-name "test-${CI_JOB_ID}"
        --web-identity-token $GITLAB_OIDC_TOKEN
        --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]'
        --output text
        | awk '{print "AWS_ACCESS_KEY_ID="$1, "AWS_SECRET_ACCESS_KEY="$2, "AWS_SESSION_TOKEN="$3}'
      )
    - aws sts get-caller-identity
```

If successful, you'll see the assumed role ARN in the output.
