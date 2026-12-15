terraform {
  required_version = "~> 1.15.8"

  backend "s3" {
    key          = "lab/cloudflare/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "5.30.0"
    }
  }
}
