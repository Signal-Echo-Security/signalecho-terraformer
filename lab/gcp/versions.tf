terraform {
  required_version = "~> 1.15.8"

  cloud {
    hostname     = "app.terraform.io"
    organization = "ioterax"

    workspaces {
      project = "signal-echo"
      name    = "signalecho-lab-gcp"
    }
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "8.12.0"
    }
  }
}
