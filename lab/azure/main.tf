variable "azure_subscription_id" {
  type        = string
  description = "Dedicated Signal Echo Security Azure subscription."
}

variable "azure_tenant_id" {
  type        = string
  description = "Dedicated Signal Echo Security Azure tenant."
}

variable "region" {
  type        = string
  description = "Azure region confirmed to support Container Apps and Cosmos DB."
}

variable "cosmos_account_name" {
  type        = string
  description = "Globally unique Signal Echo name for its Cosmos DB account."

  validation {
    condition     = can(regex("^signal-echo-[a-z0-9-]{1,32}[a-z0-9]$", var.cosmos_account_name))
    error_message = "Use an available lowercase account name starting with signal-echo-."
  }
}

variable "docker_hub_namespace" {
  type        = string
  default     = null
  description = "Public Docker Hub namespace controlled by Signal Echo Security."

  validation {
    condition     = var.docker_hub_namespace == null || can(regex("^[a-z0-9]{4,30}$", var.docker_hub_namespace))
    error_message = "Use a Docker Hub username or organization slug."
  }
}

variable "recovery_image" {
  type        = string
  default     = null
  description = "Optional digest-pinned public Docker Hub image for the synthetic recovery service."

  validation {
    condition     = var.recovery_image == null || can(regex("^docker\\.io/[a-z0-9]+/[a-z0-9][a-z0-9._-]*@sha256:[0-9a-f]{64}$", var.recovery_image))
    error_message = "Use docker.io/<namespace>/<repository>@sha256:<digest>."
  }
}

provider "azurerm" {
  features {}

  subscription_id                 = var.azure_subscription_id
  tenant_id                       = var.azure_tenant_id
  resource_provider_registrations = "none"
}

locals {
  tags = {
    Project     = "Signal Echo"
    Environment = "synthetic-dr-lab"
  }
}

resource "azurerm_resource_group" "lab" {
  name     = "signal-echo-lab"
  location = var.region
  tags     = local.tags
}

resource "azurerm_cosmosdb_account" "lab" {
  name                         = var.cosmos_account_name
  location                     = azurerm_resource_group.lab.location
  resource_group_name          = azurerm_resource_group.lab.name
  offer_type                   = "Standard"
  kind                         = "GlobalDocumentDB"
  free_tier_enabled            = true
  local_authentication_enabled = false
  tags                         = local.tags

  consistency_policy {
    consistency_level = "Session"
  }

  geo_location {
    location          = var.region
    failover_priority = 0
  }
}

resource "azurerm_cosmosdb_sql_database" "lab" {
  name                = "signal-echo-lab"
  resource_group_name = azurerm_resource_group.lab.name
  account_name        = azurerm_cosmosdb_account.lab.name
  throughput          = 400
}

resource "azurerm_cosmosdb_sql_container" "alerts" {
  name                = "alerts"
  resource_group_name = azurerm_resource_group.lab.name
  account_name        = azurerm_cosmosdb_account.lab.name
  database_name       = azurerm_cosmosdb_sql_database.lab.name
  partition_key_paths = ["/kind"]
}

resource "azurerm_container_app_environment" "lab" {
  count = var.recovery_image == null ? 0 : 1

  name                = "signal-echo-lab"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  tags                = local.tags

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

resource "azurerm_container_app" "recovery" {
  count = var.recovery_image == null ? 0 : 1

  name                         = "signal-echo-recovery"
  container_app_environment_id = azurerm_container_app_environment.lab[0].id
  resource_group_name          = azurerm_resource_group.lab.name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = local.tags

  identity {
    type = "SystemAssigned"
  }

  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = 8080

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0
    max_replicas = 1

    container {
      name   = "signal-echo"
      image  = var.recovery_image
      cpu    = 0.25
      memory = "0.5Gi"

      readiness_probe {
        transport = "HTTP"
        port      = 8080
        path      = "/readyz"
      }
    }
  }

  lifecycle {
    precondition {
      condition     = split("/", var.recovery_image)[1] == var.docker_hub_namespace
      error_message = "The recovery image must come from the public Signal Echo Security Docker Hub namespace."
    }
  }
}

output "recovery_fqdn" {
  value = one(azurerm_container_app.recovery[*].ingress[0].fqdn)
}

output "recovery_principal_id" {
  value = one(azurerm_container_app.recovery[*].identity[0].principal_id)
}
