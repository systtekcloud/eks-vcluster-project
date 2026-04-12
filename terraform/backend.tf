terraform {
  backend "s3" {
    bucket       = "lab02-eks-monitoring-tfstate"
    key          = "terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
