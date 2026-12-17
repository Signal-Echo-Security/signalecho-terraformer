terraform {
  required_version = "~> 1.15.8"

  backend "gcs" {
    prefix = "lab/gcp"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "8.12.0"
    }
  }
}
