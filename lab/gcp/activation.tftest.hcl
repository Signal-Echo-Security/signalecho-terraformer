mock_provider "google" {}

run "empty_workspace" {
  command = plan

  assert {
    condition = (
      length(terraform_data.target) == 0 &&
      length(google_project_service.lab) == 0 &&
      length(google_service_account.runtime) == 0 &&
      length(output.secret_ids) == 0 &&
      output.service_uri == null &&
      output.cloud_sql_connection_name == null &&
      output.atlas_egress_ipv4 == null &&
      length(output.lab_domain_records) == 0
    )
    error_message = "A fresh workspace must be inactive before a project is selected."
  }
}

run "project_registration_does_not_activate_the_lab" {
  command = plan

  variables { project_id = "signal-echo-lab-test" }

  assert {
    condition = (
      length(terraform_data.target) == 0 &&
      length(google_project_service.lab) == 0 &&
      length(google_service_account.runtime) == 0 &&
      length(google_secret_manager_secret.runtime) == 0 &&
      length(google_secret_manager_secret_iam_member.runtime) == 0 &&
      length(google_project_iam_member.cloud_sql_client) == 0 &&
      length(google_sql_database_instance.lab) == 0 &&
      length(google_sql_database.lab) == 0 &&
      length(google_compute_network.atlas_egress) == 0 &&
      length(google_compute_subnetwork.atlas_egress) == 0 &&
      length(google_compute_address.atlas_egress) == 0 &&
      length(google_compute_router.atlas_egress) == 0 &&
      length(google_compute_router_nat.atlas_egress) == 0 &&
      length(google_cloud_run_v2_service.lab) == 0 &&
      length(google_cloud_run_domain_mapping.lab) == 0
    )
    error_message = "A project ID alone must leave every resource absent."
  }
}

run "reject_activation_without_a_project" {
  command = plan
  variables { enable_lab = true }
  expect_failures = [var.enable_lab]
}

run "reject_malformed_project_id" {
  command = plan
  variables { project_id = "INVALID PROJECT" }
  expect_failures = [var.project_id]
}

run "null_switches_keep_the_lab_inactive" {
  command = plan
  variables {
    project_id             = "signal-echo-lab-test"
    enable_lab             = null
    use_external_postgres  = null
    provision_cloud_sql    = null
    provision_atlas_egress = null
    public_lab             = null
    enable_lab_domain      = null
  }
  assert {
    condition     = length(google_project_service.lab) == 0 && length(google_service_account.runtime) == 0 && length(output.secret_ids) == 0
    error_message = "Null switches must preserve inactive defaults."
  }
}

run "reject_external_postgres_while_inactive" {
  command = plan
  variables {
    project_id            = "signal-echo-lab-test"
    use_external_postgres = true
  }
  expect_failures = [var.enable_lab]
}

run "reject_new_cloud_sql_while_inactive" {
  command = plan
  variables {
    project_id          = "signal-echo-lab-test"
    provision_cloud_sql = true
  }
  expect_failures = [var.enable_lab]
}

run "reject_existing_cloud_sql_while_inactive" {
  command = plan
  variables {
    project_id                         = "signal-echo-lab-test"
    existing_cloud_sql_connection_name = "signal-echo-lab-test:europe-west1:postgresql-trial"
  }
  expect_failures = [var.enable_lab]
}

run "reject_static_egress_while_inactive" {
  command = plan
  variables {
    project_id             = "signal-echo-lab-test"
    provision_atlas_egress = true
  }
  expect_failures = [var.enable_lab]
}

run "reject_atlas_binding_while_inactive" {
  command = plan
  variables {
    project_id                 = "signal-echo-lab-test"
    mongodb_uri_secret_version = "1"
  }
  expect_failures = [var.enable_lab]
}

run "reject_runtime_while_inactive" {
  command = plan
  variables {
    project_id     = "signal-echo-lab-test"
    recovery_image = "docker.io/signalechotest/recovery@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }
  expect_failures = [var.enable_lab]
}

run "reject_public_access_while_inactive" {
  command = plan
  variables {
    project_id = "signal-echo-lab-test"
    public_lab = true
  }
  expect_failures = [var.enable_lab]
}

run "reject_domain_while_inactive" {
  command = plan
  variables {
    project_id        = "signal-echo-lab-test"
    enable_lab_domain = true
  }
  expect_failures = [var.enable_lab]
}

run "bootstrap_private_postgresql_before_deploying_the_image" {
  command = plan

  variables {
    project_id            = "signal-echo-lab-test"
    enable_lab            = true
    use_external_postgres = true
  }

  assert {
    condition = (
      toset(keys(google_project_service.lab)) == toset(["iam.googleapis.com", "run.googleapis.com", "secretmanager.googleapis.com"]) &&
      length(google_service_account.runtime) == 1 &&
      one(keys(google_secret_manager_secret.runtime)) == "postgres" &&
      one(keys(google_secret_manager_secret_iam_member.runtime)) == "postgres" &&
      one(keys(output.secret_ids)) == "postgres" &&
      length(google_cloud_run_v2_service.lab) == 0 &&
      length(google_sql_database_instance.lab) == 0 &&
      length(google_compute_network.atlas_egress) == 0 &&
      length(google_cloud_run_domain_mapping.lab) == 0
    )
    error_message = "Private bootstrap must prepare only PostgreSQL, its accessor, the runtime identity and the three required services."
  }
}
