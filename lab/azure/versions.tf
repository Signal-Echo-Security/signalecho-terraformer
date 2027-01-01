terraform {
  required_version = "~> 1.15.8"

  cloud {
    hostname     = "app.terraform.io"
    organization = "ioterax"

    workspaces {
      project = "signal-echo"
      name    = "signalecho-lab-azure"
    }
  }

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.16.0"
    }
  }
}
