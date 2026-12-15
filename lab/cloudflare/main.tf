variable "cloudflare_account_id" {
  type        = string
  description = "Cloudflare account ID owned by Signal Echo Security."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.cloudflare_account_id))
    error_message = "Use the 32-character ID for the dedicated Cloudflare account."
  }
}

variable "zone_id" {
  type        = string
  description = "Cloudflare zone ID for signalecho.io."

  validation {
    condition     = can(regex("^[0-9a-f]{32}$", var.zone_id))
    error_message = "Use the 32-character zone ID for signalecho.io."
  }
}

variable "doks_ipv4" {
  type        = string
  description = "IPv4 address of the DigitalOcean HTTPS origin."

  validation {
    condition     = can(cidrnetmask("${var.doks_ipv4}/32"))
    error_message = "Supply an IPv4 address without a subnet mask."
  }
}

variable "active_origin" {
  type        = string
  default     = "digitalocean"
  description = "Selected destination for the lab CNAME."

  validation {
    condition     = contains(["digitalocean", "azure"], var.active_origin)
    error_message = "Select digitalocean or azure."
  }
}

variable "azure_fqdn" {
  type        = string
  default     = null
  description = "Azure Container Apps HTTPS ingress hostname verified before failover."

  validation {
    condition     = var.azure_fqdn == null || can(regex("^([a-z0-9][a-z0-9-]*\\.)+azurecontainerapps\\.io$", var.azure_fqdn))
    error_message = "Use the Azure Container Apps ingress FQDN without a scheme, port or path."
  }
}

variable "azure_domain_verification" {
  type        = string
  default     = null
  description = "Azure Container Apps custom domain verification ID."

  validation {
    condition     = var.azure_domain_verification == null || can(regex("^[a-fA-F0-9]{64}$", var.azure_domain_verification))
    error_message = "Use the Azure custom domain's 64-character verification ID."
  }
}

provider "cloudflare" {}

data "cloudflare_zone" "lab" {
  zone_id = var.zone_id

  lifecycle {
    postcondition {
      condition     = self.name == "signalecho.io" && self.account.id == var.cloudflare_account_id
      error_message = "The zone must be signalecho.io in the dedicated Signal Echo Security Cloudflare account."
    }
  }
}

locals {
  hostname    = "lab.signalecho.io"
  doks_origin = "origin-doks.signalecho.io"
  ttl         = 300
}

resource "cloudflare_dns_record" "doks" {
  zone_id = data.cloudflare_zone.lab.zone_id
  name    = local.doks_origin
  type    = "A"
  content = var.doks_ipv4
  proxied = false
  ttl     = local.ttl
}

resource "cloudflare_dns_record" "lab" {
  zone_id = data.cloudflare_zone.lab.zone_id
  name    = local.hostname
  type    = "CNAME"
  content = var.active_origin == "digitalocean" ? cloudflare_dns_record.doks.name : var.azure_fqdn
  proxied = false
  ttl     = local.ttl

  lifecycle {
    precondition {
      condition     = var.active_origin == "digitalocean" || (var.azure_fqdn != null && var.azure_domain_verification != null)
      error_message = "Prepare the Azure destination and its domain verification record before failover."
    }
  }
}

resource "cloudflare_dns_record" "azure_verification" {
  count = var.azure_domain_verification == null ? 0 : 1

  zone_id = data.cloudflare_zone.lab.zone_id
  name    = "asuid.${local.hostname}"
  type    = "TXT"
  content = "\"${var.azure_domain_verification}\""
  ttl     = local.ttl
}
