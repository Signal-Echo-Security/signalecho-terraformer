terraform {
  required_version = "~> 1.15.8"

  backend "s3" {
    key          = "lab/mongodb/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    mongodbatlas = {
      source  = "mongodb/mongodbatlas"
      version = "2.23.0"
    }
  }
}
