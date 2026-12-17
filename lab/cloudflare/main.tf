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

variable "azure_fqdn" {
  type        = string
  default     = null
  description = "Azure Container Apps ingress FQDN for lab.signalecho.io. Leave unset until Azure is ready for domain binding."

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

variable "gcp_dns_records" {
  type        = set(object({ type = string, content = string }))
  default     = []
  description = "Cloud Run domain mapping records for lab-gcp.signalecho.io, populated after domain ownership verification."

  validation {
    condition = alltrue([
      for record in var.gcp_dns_records :
      (record.type == "A" && can(cidrnetmask("${record.content}/32"))) ||
      (record.type == "AAAA" && strcontains(record.content, ":") && can(cidrhost("${record.content}/128", 0))) ||
      (record.type == "CNAME" && can(regex("^ghs\\.googlehosted\\.com\\.?$", record.content)) && length(var.gcp_dns_records) == 1)
    ])
    error_message = "Supply the Cloud Run A/AAAA records or its single ghs.googlehosted.com CNAME."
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
  lab_hostname      = "lab.signalecho.io"
  recovery_hostname = "recovery.signalecho.io"
  doks_origin       = "origin-doks.signalecho.io"
  ttl               = 300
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
  count = var.azure_fqdn == null ? 0 : 1

  zone_id = data.cloudflare_zone.lab.zone_id
  name    = local.lab_hostname
  type    = "CNAME"
  content = var.azure_fqdn
  proxied = false
  ttl     = local.ttl

  lifecycle {
    precondition {
      condition     = var.azure_domain_verification != null
      error_message = "Supply the Azure custom domain verification ID before adding the lab CNAME."
    }
  }
}

resource "cloudflare_dns_record" "recovery" {
  zone_id = data.cloudflare_zone.lab.zone_id
  name    = local.recovery_hostname
  type    = "CNAME"
  content = cloudflare_dns_record.doks.name
  proxied = false
  ttl     = local.ttl
}

resource "cloudflare_dns_record" "azure_verification" {
  count = var.azure_domain_verification == null ? 0 : 1

  zone_id = data.cloudflare_zone.lab.zone_id
  name    = "asuid.${local.lab_hostname}"
  type    = "TXT"
  content = "\"${var.azure_domain_verification}\""
  ttl     = local.ttl
}

resource "cloudflare_dns_record" "gcp_lab" {
  for_each = { for record in var.gcp_dns_records : "${record.type}:${record.content}" => record }

  zone_id = data.cloudflare_zone.lab.zone_id
  name    = "lab-gcp.signalecho.io"
  type    = each.value.type
  content = each.value.type == "CNAME" ? trimsuffix(each.value.content, ".") : each.value.content
  proxied = false
  ttl     = local.ttl
}
