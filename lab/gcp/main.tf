provider "google" {
  project = var.project_id
  region  = var.region
}

locals {
  provision_cloud_sql    = var.enable_lab && var.provision_cloud_sql
  provision_atlas_egress = var.enable_lab && var.provision_atlas_egress
  use_cloud_sql          = local.provision_cloud_sql || (var.enable_lab && var.existing_cloud_sql_connection_name != null)
  deploy_runtime         = var.enable_lab && var.recovery_image != null && (local.use_cloud_sql || var.use_external_postgres)
  map_lab_domain         = var.enable_lab_domain && var.public_lab && local.deploy_runtime && var.region == "europe-west1"
  connection_name = local.provision_cloud_sql ? (
    google_sql_database_instance.lab[0].connection_name
  ) : var.existing_cloud_sql_connection_name

  services = var.enable_lab ? setunion(
    toset(["iam.googleapis.com", "run.googleapis.com", "secretmanager.googleapis.com"]),
    local.use_cloud_sql ? toset(["sqladmin.googleapis.com"]) : toset([]),
    local.provision_atlas_egress ? toset(["compute.googleapis.com"]) : toset([])
  ) : toset([])

  secrets = {
    for key, id in {
      postgres = "signalecho-gcp-postgresql-url"
      mongodb  = "signalecho-gcp-mongodb-uri"
    } : key => id if var.enable_lab && (key == "postgres" || !var.use_external_postgres)
  }
}

moved {
  from = terraform_data.target
  to   = terraform_data.target[0]
}

moved {
  from = google_service_account.runtime
  to   = google_service_account.runtime[0]
}

resource "terraform_data" "target" {
  count = var.enable_lab ? 1 : 0

  lifecycle {
    precondition {
      condition     = !var.provision_cloud_sql || var.existing_cloud_sql_connection_name == null
      error_message = "Select a new Cloud SQL instance or an existing Cloud SQL instance."
    }

    precondition {
      condition     = var.recovery_image == null || local.use_cloud_sql || var.use_external_postgres
      error_message = "Select a PostgreSQL target before starting Cloud Run."
    }

    precondition {
      condition     = !var.use_external_postgres || !local.use_cloud_sql
      error_message = "External PostgreSQL and Cloud SQL are separate targets."
    }

    precondition {
      condition     = !var.use_external_postgres || (!var.provision_atlas_egress && var.mongodb_uri_secret_version == null)
      error_message = "The external PostgreSQL check excludes Atlas secrets and static egress."
    }

    precondition {
      condition     = !var.use_external_postgres || (!var.public_lab && !var.enable_lab_domain)
      error_message = "Keep the external PostgreSQL check private on its managed URL."
    }

    precondition {
      condition     = !var.enable_lab_domain || local.map_lab_domain
      error_message = "The lab domain requires the public Cloud Run service in europe-west1."
    }

    precondition {
      condition     = var.mongodb_uri_secret_version == null || var.provision_atlas_egress
      error_message = "Configure static egress for Atlas before binding the MongoDB secret."
    }
  }
}

resource "google_project_service" "lab" {
  for_each = local.services

  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

resource "google_service_account" "runtime" {
  count = var.enable_lab ? 1 : 0

  account_id   = "signalecho-gcp-lab"
  display_name = "Signal Echo GCP lab runtime"

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [google_project_service.lab]
}

resource "google_secret_manager_secret" "runtime" {
  for_each = local.secrets

  secret_id = each.value

  lifecycle {
    prevent_destroy = true
  }

  replication {
    user_managed {
      replicas {
        location = var.region
      }
    }
  }

  depends_on = [google_project_service.lab]
}

resource "google_secret_manager_secret_iam_member" "runtime" {
  for_each = google_secret_manager_secret.runtime

  secret_id = each.value.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.runtime[0].email}"
}

resource "google_sql_database_instance" "lab" {
  count = local.provision_cloud_sql ? 1 : 0

  name                = "signal-echo-gcp-lab"
  database_version    = "POSTGRES_17"
  deletion_protection = true

  settings {
    edition           = "ENTERPRISE"
    tier              = "db-f1-micro"
    availability_type = "ZONAL"
    disk_autoresize   = false
    disk_size         = 10

    ip_configuration {
      ipv4_enabled = true
    }
  }

  depends_on = [google_project_service.lab, terraform_data.target]
}

resource "google_sql_database" "lab" {
  count = local.provision_cloud_sql ? 1 : 0

  instance = google_sql_database_instance.lab[0].name
  name     = "signalecho"
}

resource "google_project_iam_member" "cloud_sql_client" {
  count = local.use_cloud_sql ? 1 : 0

  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.runtime[0].email}"
}

resource "google_cloud_run_v2_service" "lab" {
  count = local.deploy_runtime ? 1 : 0

  name                 = "signal-echo-gcp-lab"
  location             = var.region
  invoker_iam_disabled = var.public_lab
  deletion_protection  = true

  template {
    service_account       = google_service_account.runtime[0].email
    execution_environment = "EXECUTION_ENVIRONMENT_GEN2"

    dynamic "vpc_access" {
      for_each = local.provision_atlas_egress ? [1] : []
      content {
        egress = "ALL_TRAFFIC"
        network_interfaces {
          network    = google_compute_network.atlas_egress[0].name
          subnetwork = google_compute_subnetwork.atlas_egress[0].name
        }
      }
    }

    scaling {
      min_instance_count = 0
      max_instance_count = 1
    }

    containers {
      image = var.recovery_image

      ports {
        container_port = 8080
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
        cpu_idle = true
      }

      env {
        name = "SIGNAL_ECHO_COMMUNITY_DATABASE_URL"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.runtime["postgres"].secret_id
            version = var.postgres_secret_version
          }
        }
      }

      dynamic "env" {
        for_each = var.mongodb_uri_secret_version == null ? [] : [var.mongodb_uri_secret_version]
        content {
          name = "SIGNAL_ECHO_ALERTS_MONGODB_URI"
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.runtime["mongodb"].secret_id
              version = env.value
            }
          }
        }
      }

      dynamic "volume_mounts" {
        for_each = local.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      startup_probe {
        failure_threshold = 20
        period_seconds    = 5
        timeout_seconds   = 4
        http_get {
          path = "/readyz"
          port = 8080
        }
      }
    }

    dynamic "volumes" {
      for_each = local.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.connection_name]
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = try(split("/", var.recovery_image)[1] == var.docker_hub_namespace, false)
      error_message = "The recovery image must come from the public Signal Echo Security Docker Hub namespace."
    }
  }

  depends_on = [
    terraform_data.target,
    google_secret_manager_secret_iam_member.runtime,
    google_project_iam_member.cloud_sql_client,
    google_compute_router_nat.atlas_egress
  ]
}

resource "google_cloud_run_domain_mapping" "lab" {
  count = local.map_lab_domain ? 1 : 0

  location = var.region
  name     = "lab-gcp.signalecho.io"

  metadata {
    namespace = var.project_id
  }

  spec {
    route_name       = google_cloud_run_v2_service.lab[0].name
    certificate_mode = "AUTOMATIC"
  }

  depends_on = [terraform_data.target]
}

output "service_uri" {
  value = one(google_cloud_run_v2_service.lab[*].uri)
}

output "cloud_sql_connection_name" {
  value = local.connection_name
}

output "secret_ids" {
  value = { for key, secret in google_secret_manager_secret.runtime : key => secret.id }
}

output "atlas_egress_ipv4" {
  value = one(google_compute_address.atlas_egress[*].address)
}

output "lab_domain_records" {
  value = try(google_cloud_run_domain_mapping.lab[0].status[0].resource_records, [])
}
