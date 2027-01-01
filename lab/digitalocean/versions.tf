terraform {
  required_version = "~> 1.15.8"

  cloud {
    hostname     = "app.terraform.io"
    organization = "ioterax"

    workspaces {
      project = "signal-echo"
      name    = "signalecho-lab-digitalocean"
    }
  }

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "2.111.0"
    }
  }
}
