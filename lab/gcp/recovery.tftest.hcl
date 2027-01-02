mock_provider "google" {}

variables {
  project_id = "signal-echo-lab-test"
  enable_lab = true
}

run "bootstrap_without_compute_or_cloud_sql" {
  command = plan

  assert {
    condition = (
      length(google_service_account.runtime) == 1 &&
      length(google_secret_manager_secret.runtime) == 2 &&
      length(google_secret_manager_secret_iam_member.runtime) == 2 &&
      length(google_project_service.lab) == 3 &&
      length(google_cloud_run_v2_service.lab) == 0 &&
      length(google_sql_database_instance.lab) == 0 &&
      length(google_compute_router_nat.atlas_egress) == 0 &&
      length(google_cloud_run_domain_mapping.lab) == 0
    )
    error_message = "The bootstrap must leave Cloud Run, Cloud SQL, Cloud NAT and the custom domain disabled."
  }
}

run "existing_cloud_sql_with_private_cloud_run" {
  command = plan

  variables {
    docker_hub_namespace               = "signalechotest"
    recovery_image                     = "docker.io/signalechotest/recovery@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    existing_cloud_sql_connection_name = "signal-echo-lab-test:europe-west1:postgresql-trial"
    mongodb_uri_secret_version         = "1"
    provision_atlas_egress             = true
  }

  assert {
    condition = (
      length(google_sql_database_instance.lab) == 0 &&
      !google_cloud_run_v2_service.lab[0].invoker_iam_disabled &&
      google_cloud_run_v2_service.lab[0].template[0].scaling[0].max_instance_count == 1 &&
      one(google_cloud_run_v2_service.lab[0].template[0].containers).image == var.recovery_image &&
      toset(one(google_cloud_run_v2_service.lab[0].template[0].volumes).cloud_sql_instance[0].instances) ==
      toset([var.existing_cloud_sql_connection_name]) &&
      google_cloud_run_v2_service.lab[0].template[0].vpc_access[0].egress == "ALL_TRAFFIC" &&
      google_compute_router_nat.atlas_egress[0].nat_ip_allocate_option == "MANUAL_ONLY" &&
      contains([for value in one(google_cloud_run_v2_service.lab[0].template[0].containers).env : value.name], "SIGNAL_ECHO_ALERTS_MONGODB_URI")
    )
    error_message = "The private lab must use the existing Cloud SQL instance and the same reviewed public image."
  }
}

run "explicit_cloud_sql_creation" {
  command = plan

  variables {
    provision_cloud_sql = true
  }

  assert {
    condition = (
      google_sql_database_instance.lab[0].database_version == "POSTGRES_17" &&
      google_sql_database_instance.lab[0].deletion_protection &&
      length(google_cloud_run_v2_service.lab) == 0
    )
    error_message = "Explicit Cloud SQL provisioning must create the protected PostgreSQL target before workload activation."
  }
}

run "reject_runtime_without_postgresql" {
  command = plan

  variables {
    docker_hub_namespace = "signalechotest"
    recovery_image       = "docker.io/signalechotest/recovery@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [terraform_data.target]
}

run "private_check_with_external_postgresql" {
  command = plan

  variables {
    use_external_postgres   = true
    postgres_secret_version = "2"
    docker_hub_namespace    = "ferreiraad"
    recovery_image          = "docker.io/ferreiraad/signal-echo@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition = (
      length(google_sql_database_instance.lab) == 0 &&
      length(google_sql_database.lab) == 0 &&
      length(google_project_iam_member.cloud_sql_client) == 0 &&
      !contains(keys(google_project_service.lab), "sqladmin.googleapis.com") &&
      length(google_cloud_run_v2_service.lab[0].template[0].volumes) == 0 &&
      length(one(google_cloud_run_v2_service.lab[0].template[0].containers).volume_mounts) == 0 &&
      output.cloud_sql_connection_name == null
    )
    error_message = "External PostgreSQL must omit the Cloud SQL instance, grants, API and socket."
  }

  assert {
    condition = (
      !google_cloud_run_v2_service.lab[0].invoker_iam_disabled &&
      google_cloud_run_v2_service.lab[0].template[0].scaling[0].min_instance_count == 0 &&
      google_cloud_run_v2_service.lab[0].template[0].scaling[0].max_instance_count == 1 &&
      one(google_cloud_run_v2_service.lab[0].template[0].containers).resources[0].cpu_idle &&
      length(google_cloud_run_domain_mapping.lab) == 0 &&
      length(google_cloud_run_v2_service.lab[0].template[0].vpc_access) == 0 &&
      !contains(keys(google_project_service.lab), "compute.googleapis.com") &&
      length(google_compute_network.atlas_egress) == 0 &&
      length(google_compute_router_nat.atlas_egress) == 0 &&
      length(google_compute_address.atlas_egress) == 0
    )
    error_message = "Keep the synthetic check private, scaled to zero when idle and free of static egress resources."
  }

  assert {
    condition = (
      one(keys(google_secret_manager_secret.runtime)) == "postgres" &&
      one(keys(google_secret_manager_secret_iam_member.runtime)) == "postgres" &&
      one(one(google_cloud_run_v2_service.lab[0].template[0].containers).env).name == "SIGNAL_ECHO_COMMUNITY_DATABASE_URL" &&
      one(one(google_cloud_run_v2_service.lab[0].template[0].containers).env).value_source[0].secret_key_ref[0].secret == "signalecho-gcp-postgresql-url" &&
      one(one(google_cloud_run_v2_service.lab[0].template[0].containers).env).value_source[0].secret_key_ref[0].version == "2"
    )
    error_message = "Inject only the explicitly versioned PostgreSQL secret."
  }
}

run "reject_external_with_existing_cloud_sql" {
  command = plan
  variables {
    use_external_postgres              = true
    existing_cloud_sql_connection_name = "signal-echo-lab-test:europe-west1:postgresql-trial"
  }
  expect_failures = [terraform_data.target]
}

run "reject_external_with_billable_cloud_sql" {
  command = plan
  variables {
    use_external_postgres = true
    provision_cloud_sql   = true
  }
  expect_failures = [terraform_data.target]
}

run "reject_external_with_nat" {
  command = plan
  variables {
    use_external_postgres  = true
    provision_atlas_egress = true
  }
  expect_failures = [terraform_data.target]
}

run "reject_public_external_check" {
  command = plan
  variables {
    use_external_postgres = true
    public_lab            = true
  }
  expect_failures = [terraform_data.target]
}

run "reject_external_with_atlas_credentials" {
  command = plan
  variables {
    use_external_postgres      = true
    mongodb_uri_secret_version = "1"
  }
  expect_failures = [terraform_data.target]
}

run "reject_external_with_domain" {
  command = plan
  variables {
    use_external_postgres = true
    enable_lab_domain     = true
  }
  expect_failures = [terraform_data.target]
}
