terraform {
  backend "s3" {
    bucket       = "eks-monitoring-cluster-tfstate"
    key          = "core-infra/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
