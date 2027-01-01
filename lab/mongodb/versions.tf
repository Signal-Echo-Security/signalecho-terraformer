terraform {
  required_version = "~> 1.15.8"

  cloud {
    hostname     = "app.terraform.io"
    organization = "ioterax"

    workspaces {
      project = "signal-echo"
      name    = "signalecho-lab-mongodb"
    }
  }

  required_providers {
    mongodbatlas = {
      source  = "mongodb/mongodbatlas"
      version = "2.23.0"
    }
  }
}
