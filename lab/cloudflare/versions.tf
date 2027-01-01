terraform {
  required_version = "~> 1.15.8"

  cloud {
    hostname     = "app.terraform.io"
    organization = "ioterax"

    workspaces {
      project = "signal-echo"
      name    = "signalecho-lab-cloudflare"
    }
  }

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0"
    }
  }
}
