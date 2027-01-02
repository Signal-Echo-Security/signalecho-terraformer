variable "enable_lab" {
  type        = bool
  default     = false
  nullable    = false
  description = "Prepare GCP workload resources only after reviewing the project, execution identity and costs. Keep enabled after bootstrap."

  validation {
    condition = var.enable_lab ? var.project_id != null : (
      !var.use_external_postgres &&
      !var.provision_cloud_sql &&
      var.existing_cloud_sql_connection_name == null &&
      !var.provision_atlas_egress &&
      var.mongodb_uri_secret_version == null &&
      var.recovery_image == null &&
      !var.public_lab &&
      !var.enable_lab_domain
    )
    error_message = "Set enable_lab and a dedicated project_id before requesting workload resources. Leave workload options unset when the lab is inactive."
  }
}

variable "project_id" {
  type        = string
  default     = null
  description = "New project reserved for Signal Echo under the iot.EraX Google Cloud account."

  validation {
    condition     = var.project_id == null || can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Supply the dedicated GCP project ID."
  }
}

variable "region" {
  type        = string
  default     = "europe-west1"
  description = "Region for the Cloud Run and optional Cloud SQL recovery resources."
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
  description = "Reviewed public Docker Hub image pinned to the same digest as the other origins."

  validation {
    condition     = var.recovery_image == null || can(regex("^docker\\.io/[a-z0-9]+/[a-z0-9][a-z0-9._-]*@sha256:[0-9a-f]{64}$", var.recovery_image))
    error_message = "Use docker.io/<namespace>/<repository>@sha256:<digest>."
  }
}

variable "use_external_postgres" {
  type        = bool
  default     = false
  nullable    = false
  description = "Run a private synthetic check with a TLS PostgreSQL URL supplied through Secret Manager. Excludes Cloud SQL and static Atlas egress."
}

variable "provision_cloud_sql" {
  type        = bool
  default     = false
  nullable    = false
  description = "Explicitly create a regular, billable Cloud SQL lab instance."
}

variable "existing_cloud_sql_connection_name" {
  type        = string
  default     = null
  description = "Connection name of an existing Cloud SQL instance, including an eligible trial, in this GCP project and region."

  validation {
    condition = var.existing_cloud_sql_connection_name == null || try(
      startswith(var.existing_cloud_sql_connection_name, "${var.project_id}:${var.region}:") &&
      can(regex("^[a-z][a-z0-9-]*$", split(":", var.existing_cloud_sql_connection_name)[2])) &&
      length(split(":", var.existing_cloud_sql_connection_name)) == 3,
      false
    )
    error_message = "Use a project:region:instance connection name for this GCP project and region."
  }
}

variable "postgres_secret_version" {
  type        = string
  default     = "1"
  description = "Numeric Secret Manager version for the PostgreSQL runtime URL."

  validation {
    condition     = can(regex("^[1-9][0-9]*$", var.postgres_secret_version))
    error_message = "Use the numeric version of the PostgreSQL secret."
  }
}

variable "mongodb_uri_secret_version" {
  type        = string
  default     = null
  description = "Numeric Secret Manager version for the GCP Atlas URI when the projection adapter is ready."

  validation {
    condition     = var.mongodb_uri_secret_version == null || can(regex("^[1-9][0-9]*$", var.mongodb_uri_secret_version))
    error_message = "Use the numeric version of the MongoDB secret."
  }
}

variable "provision_atlas_egress" {
  type        = bool
  default     = false
  nullable    = false
  description = "Explicitly create a VPC, Cloud NAT and a static outbound IPv4 address for restricted Atlas access."
}

variable "public_lab" {
  type        = bool
  default     = false
  nullable    = false
  description = "Allow anonymous requests to the synthetic lab after verification."
}

variable "enable_lab_domain" {
  type        = bool
  default     = false
  nullable    = false
  description = "Map lab-gcp.signalecho.io to the public GCP lab service."
}
