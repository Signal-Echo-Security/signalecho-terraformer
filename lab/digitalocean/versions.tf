terraform {
  required_version = "~> 1.15.8"

  backend "s3" {
    key          = "lab/digitalocean/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "2.111.0"
    }
  }
}
