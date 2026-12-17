mock_provider "mongodbatlas" {}

variables {
  atlas_organization_id = "0123456789abcdef01234567"
}

run "aws_free_cluster_by_default" {
  command = plan

  assert {
    condition = (
      toset(keys(mongodbatlas_advanced_cluster.alerts)) == toset(["aws"]) &&
      mongodbatlas_advanced_cluster.alerts["aws"].replication_specs[0].region_configs[0].backing_provider_name == "AWS" &&
      mongodbatlas_advanced_cluster.alerts["aws"].replication_specs[0].region_configs[0].electable_specs.instance_size == "M0"
    )
    error_message = "The default lab must use only one AWS-backed Free Atlas cluster."
  }
}

run "all_clouds_use_distinct_free_projects" {
  command = plan

  variables {
    enabled_clouds      = ["aws", "azure", "gcp"]
    allowed_client_ipv4 = { gcp = ["192.0.2.10"] }
  }

  assert {
    condition = (
      length(toset([for project in mongodbatlas_project.lab : project.name])) == 3 &&
      mongodbatlas_advanced_cluster.alerts["azure"].replication_specs[0].region_configs[0].backing_provider_name == "AZURE" &&
      mongodbatlas_advanced_cluster.alerts["gcp"].replication_specs[0].region_configs[0].backing_provider_name == "GCP" &&
      toset(keys(mongodbatlas_project_ip_access_list.runtime)) == toset(["gcp:192.0.2.10"]) &&
      alltrue([
        for cluster in mongodbatlas_advanced_cluster.alerts :
        cluster.replication_specs[0].region_configs[0].provider_name == "TENANT" &&
        cluster.replication_specs[0].region_configs[0].electable_specs.instance_size == "M0"
      ])
    )
    error_message = "Each cloud must use its own project and a single Free cluster."
  }
}
