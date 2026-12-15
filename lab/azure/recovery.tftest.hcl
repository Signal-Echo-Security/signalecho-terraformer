mock_provider "azurerm" {}

variables {
  azure_subscription_id = "00000000-0000-0000-0000-000000000001"
  azure_tenant_id       = "00000000-0000-0000-0000-000000000002"
  region                = "westeurope"
  cosmos_account_name   = "signal-echo-test"
}

run "cosmos_without_recovery_image" {
  command = plan

  assert {
    condition = (
      length(azurerm_container_app.recovery) == 0 &&
      azurerm_cosmosdb_account.lab.free_tier_enabled &&
      azurerm_cosmosdb_sql_database.lab.throughput == 400
    )
    error_message = "Cosmos must use free-tier capacity and the app must wait for an image."
  }
}

run "public_image_in_signal_echo_namespace" {
  command = plan

  variables {
    docker_hub_namespace = "signalechotest"
    recovery_image       = "docker.io/signalechotest/recovery@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  assert {
    condition = (
      one(azurerm_container_app.recovery[0].template[0].container).image == var.recovery_image &&
      azurerm_container_app.recovery[0].template[0].min_replicas == 0 &&
      azurerm_container_app.recovery[0].template[0].max_replicas == 1
    )
    error_message = "The standby must use the exact public image and scale from zero to one replica."
  }
}

run "reject_image_from_another_namespace" {
  command = plan

  variables {
    docker_hub_namespace = "signalechotest"
    recovery_image       = "docker.io/othernamespace/recovery@sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [azurerm_container_app.recovery]
}
