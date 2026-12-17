mock_provider "kubernetes" {}

variables {
  kubeconfig_path    = "/tmp/synthetic-kubeconfig"
  kubeconfig_context = "synthetic-intranet"
  image              = "docker.io/example/signal-echo@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
}

run "closed_to_clients_by_default" {
  command = plan

  assert {
    condition     = kubernetes_service_v1.web.spec[0].type == "ClusterIP" && length(kubernetes_network_policy_v1.workloads["web"].spec[0].ingress) == 0
    error_message = "The default plan must keep the workload private and closed to ingress."
  }

  assert {
    condition = toset(flatten([
      for rule in kubernetes_network_policy_v1.workloads["web"].spec[0].egress : [for port in rule.ports : port.port]
    ])) == toset(["53", "5432", "27017"])
    error_message = "The API may reach only DNS, PostgreSQL and MongoDB service ports."
  }

  assert {
    condition = toset(flatten([
      for rule in kubernetes_network_policy_v1.workloads["migration"].spec[0].egress : [for port in rule.ports : port.port]
    ])) == toset(["53", "5432"])
    error_message = "Migrations may reach only DNS and PostgreSQL."
  }

  assert {
    condition = (
      kubernetes_deployment_v1.web.spec[0].template[0].spec[0].node_selector["kubernetes.io/arch"] == "arm64" &&
      kubernetes_job_v1.migrate.spec[0].template[0].spec[0].node_selector["kubernetes.io/arch"] == "arm64" &&
      kubernetes_job_v1.migrate.wait_for_completion
    )
    error_message = "The image and migration must target ARM64, and the migration must complete first."
  }

  assert {
    condition = (
      kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container[0].startup_probe[0].http_get[0].path == "/healthz" &&
      kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container[0].readiness_probe[0].http_get[0].path == "/readyz"
    )
    error_message = "Keep startup separate from database readiness."
  }

  assert {
    condition = one([
      for setting in kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container[0].env : setting.value
      if setting.name == "SIGNAL_ECHO_ALERTS_MONGODB_DATABASE"
    ]) == "signalecho_dev"
    error_message = "The intranet workload must use its own MongoDB logical database."
  }
}

run "allow_only_the_selected_gateway" {
  command = plan

  variables {
    intranet_gateway = {
      namespace  = "test-gateway"
      pod_labels = { app = "synthetic-private-proxy" }
    }
  }

  assert {
    condition = (
      one(one(kubernetes_network_policy_v1.workloads["web"].spec[0].ingress).from).namespace_selector[0].match_labels["kubernetes.io/metadata.name"] == "test-gateway" &&
      one(one(kubernetes_network_policy_v1.workloads["web"].spec[0].ingress).from).pod_selector[0].match_labels["app"] == "synthetic-private-proxy" &&
      length(kubernetes_network_policy_v1.workloads["migration"].spec[0].ingress) == 0
    )
    error_message = "Only the selected gateway pods in their namespace may reach the web workload."
  }
}

run "reject_a_namespace_wide_gateway" {
  command = plan

  variables {
    intranet_gateway = {
      namespace  = "test-gateway"
      pod_labels = {}
    }
  }

  expect_failures = [var.intranet_gateway]
}
