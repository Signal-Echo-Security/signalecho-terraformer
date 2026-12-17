provider "mongodbatlas" {}

variable "atlas_organization_id" {
  type        = string
  description = "Dedicated Signal Echo Security organization ID in MongoDB Atlas."

  validation {
    condition     = can(regex("^[a-f0-9]{24}$", var.atlas_organization_id))
    error_message = "Use the 24-character hexadecimal Atlas organization ID."
  }
}

variable "enabled_clouds" {
  type        = set(string)
  default     = ["aws"]
  description = "Atlas Free targets to enable in the synthetic lab. Add Azure or GCP to qualify provider portability."

  validation {
    condition     = length(var.enabled_clouds) > 0 && length(setsubtract(var.enabled_clouds, ["aws", "azure", "gcp"])) == 0
    error_message = "Select at least one of aws, azure, or gcp."
  }
}

variable "allowed_client_ipv4" {
  type        = map(set(string))
  default     = {}
  description = "Verified individual client egress IPv4 addresses for each enabled Atlas project."

  validation {
    condition = (
      length(setsubtract(toset(keys(var.allowed_client_ipv4)), var.enabled_clouds)) == 0 &&
      alltrue(flatten([for addresses in values(var.allowed_client_ipv4) : [
        for ip in addresses : can(cidrnetmask("${ip}/32"))
      ]]))
    )
    error_message = "Supply individual IPv4 addresses for enabled Atlas projects."
  }
}

locals {
  cloud_regions = {
    aws   = "EU_CENTRAL_1"
    azure = "EUROPE_WEST"
    gcp   = "WESTERN_EUROPE"
  }

  allowed_clients = {
    for client in flatten([
      for cloud, addresses in var.allowed_client_ipv4 : [
        for address in addresses : { cloud = cloud, address = address }
      ]
    ]) : "${client.cloud}:${client.address}" => client
  }
}

resource "mongodbatlas_project" "lab" {
  for_each = var.enabled_clouds

  org_id = var.atlas_organization_id
  name   = "signal-echo-lab-${each.key}"
}

resource "mongodbatlas_advanced_cluster" "alerts" {
  for_each = mongodbatlas_project.lab

  project_id   = each.value.id
  name         = "signal-echo-alerts"
  cluster_type = "REPLICASET"

  replication_specs = [{
    region_configs = [{
      provider_name         = "TENANT"
      backing_provider_name = upper(each.key)
      region_name           = local.cloud_regions[each.key]
      priority              = 7
      electable_specs       = { instance_size = "M0" }
    }]
  }]
}

resource "mongodbatlas_project_ip_access_list" "runtime" {
  for_each = local.allowed_clients

  project_id = mongodbatlas_project.lab[each.value.cloud].id
  ip_address = each.value.address
  comment    = "Signal Echo synthetic lab verified egress"
}

output "project_ids" {
  value = { for cloud, project in mongodbatlas_project.lab : cloud => project.id }
}
