terraform {
  # For bootstrap, you can use local state initially, or a separate S3 backend if the bucket already exists.
  # If you want to store this in S3 too, make sure the bucket is created first (e.g., manually or via another script).
  backend "local" {
    path = "terraform.tfstate"
  }
}
