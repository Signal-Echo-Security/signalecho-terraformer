terraform {
  required_version = "~> 1.15.8"

  backend "s3" {
    key          = "lab/azure/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.16.0"
    }
  }
}
