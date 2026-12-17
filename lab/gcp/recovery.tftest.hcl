mock_provider "google" {}

variables {
  project_id = "signal-echo-lab-test"
}

run "bootstrap_without_compute_or_cloud_sql" {
  command = plan

  assert {
    condition = (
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
