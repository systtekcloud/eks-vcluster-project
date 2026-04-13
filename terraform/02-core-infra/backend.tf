terraform {
  backend "s3" {
    bucket       = "eks-monitoring-cluster-tfstate"
    key          = "core-infra/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
    # profile omitted — passed via -backend-config locally or env vars in CI
  }
}
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}
