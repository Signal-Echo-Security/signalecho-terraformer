terraform {
  required_version = "~> 1.15.8"

  backend "s3" {
    key          = "lab/aws/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
  }
}
