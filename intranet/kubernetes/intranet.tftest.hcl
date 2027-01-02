mock_provider "kubernetes" {}

variables {
  kubeconfig_path    = "/tmp/synthetic-kubeconfig"
  kubeconfig_context = "synthetic-intranet"
  image              = "docker.io/ferreiraad/signal-echo@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
}

run "closed_to_clients_by_default" {
  command = plan

  assert {
    condition = (
      one(kubernetes_job_v1.migrate.spec[0].template[0].spec[0].container).image == var.image &&
      one(kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container).image == var.image
    )
    error_message = "The migration and web workloads must both run the approved image by digest."
  }

  assert {
    condition     = kubernetes_service_v1.web.spec[0].type == "ClusterIP" && length(kubernetes_network_policy_v1.workloads["web"].spec[0].ingress) == 0
    error_message = "The default plan must keep the workload private and closed to ingress."
  }

  assert {
    condition = (
      toset(kubernetes_network_policy_v1.default_deny.spec[0].policy_types) == toset(["Ingress", "Egress"]) &&
      try(length(one(kubernetes_network_policy_v1.default_deny.spec[0].pod_selector).match_labels), 0) == 0 &&
      length(one(kubernetes_network_policy_v1.default_deny.spec[0].pod_selector).match_expressions) == 0 &&
      length(kubernetes_network_policy_v1.default_deny.spec[0].ingress) == 0 &&
      length(kubernetes_network_policy_v1.default_deny.spec[0].egress) == 0 &&
      toset(keys(kubernetes_network_policy_v1.workloads)) == toset(["web", "migration"])
    )
    error_message = "Keep the default deny policy and the two workload-specific policies."
  }

  assert {
    condition = alltrue([
      for policy in kubernetes_network_policy_v1.workloads : toset([
        for rule in policy.spec[0].egress : join("/", [
          one(rule.to).namespace_selector[0].match_labels["kubernetes.io/metadata.name"],
          one([for key, value in one(rule.to).pod_selector[0].match_labels : "${key}=${value}"]),
          join(",", sort([for port in rule.ports : "${port.protocol}:${port.port}"]))
        ])
      ]) == toset(["kube-system/k8s-app=kube-dns/TCP:53,UDP:53", "ix-infra/app=postgresdb/TCP:5432"])
    ])
    error_message = "The default plan must limit both workloads to CoreDNS and PostgreSQL."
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
      one(one(kubernetes_network_policy_v1.workloads["web"].spec[0].ingress).ports).port == "8080" &&
      one(one(kubernetes_network_policy_v1.workloads["web"].spec[0].ingress).ports).protocol == "TCP" &&
      length(kubernetes_network_policy_v1.workloads["migration"].spec[0].ingress) == 0
    )
    error_message = "Only the selected gateway pods in their namespace may reach the web workload."
  }
}

run "isolate_database_credentials" {
  command = plan

  assert {
    condition = (
      !kubernetes_job_v1.migrate.spec[0].template[0].spec[0].automount_service_account_token &&
      !kubernetes_deployment_v1.web.spec[0].template[0].spec[0].automount_service_account_token
    )
    error_message = "Neither workload needs a Kubernetes API token."
  }

  assert {
    condition = {
      for env in one(kubernetes_job_v1.migrate.spec[0].template[0].spec[0].container).env :
      env.name => try([env.value_from[0].secret_key_ref[0].name, env.value_from[0].secret_key_ref[0].key], [env.value])
      } == {
      SIGNAL_ECHO_MIGRATION_DATABASE_URL = ["signal-echo-migration", "postgres-url"]
    }
    error_message = "The migration Job must reference only the migration login."
  }

  assert {
    condition = {
      for env in one(kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container).env :
      env.name => try([env.value_from[0].secret_key_ref[0].name, env.value_from[0].secret_key_ref[0].key], [env.value])
      } == {
      SIGNAL_ECHO_COMMUNITY_DATABASE_URL = ["signal-echo-runtime", "postgres-url"]
    }
    error_message = "The default API must use only the PostgreSQL runtime secret."
  }

  assert {
    condition = (
      length(one(kubernetes_job_v1.migrate.spec[0].template[0].spec[0].container).env_from) == 0 &&
      length(one(kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container).env_from) == 0
    )
    error_message = "Select individual secret keys even if the runtime secret contains an older MongoDB URI."
  }
}

run "enable_only_the_web_projection" {
  command = plan

  variables {
    enable_mongodb_projection = true
  }

  assert {
    condition = {
      for env in one(kubernetes_deployment_v1.web.spec[0].template[0].spec[0].container).env :
      env.name => try([env.value_from[0].secret_key_ref[0].name, env.value_from[0].secret_key_ref[0].key], [env.value])
      } == {
      SIGNAL_ECHO_COMMUNITY_DATABASE_URL  = ["signal-echo-runtime", "postgres-url"]
      SIGNAL_ECHO_ALERTS_MONGODB_URI      = ["signal-echo-runtime", "mongodb-uri"]
      SIGNAL_ECHO_ALERTS_MONGODB_DATABASE = ["signalecho_dev"]
    }
    error_message = "The projection requires its runtime key and the dedicated development database."
  }

  assert {
    condition = {
      for env in one(kubernetes_job_v1.migrate.spec[0].template[0].spec[0].container).env :
      env.name => try([env.value_from[0].secret_key_ref[0].name, env.value_from[0].secret_key_ref[0].key], [env.value])
      } == {
      SIGNAL_ECHO_MIGRATION_DATABASE_URL = ["signal-echo-migration", "postgres-url"]
    }
    error_message = "Enabling the projection must preserve the PostgreSQL-only migration."
  }

  assert {
    condition = alltrue([
      for workload, policy in kubernetes_network_policy_v1.workloads : toset([
        for rule in policy.spec[0].egress : join("/", [
          one(rule.to).namespace_selector[0].match_labels["kubernetes.io/metadata.name"],
          one([for key, value in one(rule.to).pod_selector[0].match_labels : "${key}=${value}"]),
          join(",", sort([for port in rule.ports : "${port.protocol}:${port.port}"]))
        ])
        ]) == toset(concat(
        ["kube-system/k8s-app=kube-dns/TCP:53,UDP:53", "ix-infra/app=postgresdb/TCP:5432"],
        workload == "web" ? ["ix-infra/app=mongodb/TCP:27017"] : []
      )) && length(policy.spec[0].ingress) == 0
    ])
    error_message = "Only the web workload may gain MongoDB egress. Ingress must remain closed."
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

run "reject_another_registry" {
  command = plan

  variables {
    image = "registry.example/ferreiraad/signal-echo@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.image]
}

run "reject_another_owner" {
  command = plan

  variables {
    image = "docker.io/example/signal-echo@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.image]
}

run "reject_another_repository" {
  command = plan

  variables {
    image = "docker.io/ferreiraad/other@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }

  expect_failures = [var.image]
}

run "reject_a_tag" {
  command = plan

  variables {
    image = "docker.io/ferreiraad/signal-echo:latest"
  }

  expect_failures = [var.image]
}

run "reject_an_incomplete_digest" {
  command = plan

  variables {
    image = "docker.io/ferreiraad/signal-echo@sha256:0123456789abcdef"
  }

  expect_failures = [var.image]
}
