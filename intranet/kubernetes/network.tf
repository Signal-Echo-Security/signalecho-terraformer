locals {
  postgres = { app = "postgresdb", port = 5432 }
  mongodb  = { app = "mongodb", port = 27017 }

  workloads = {
    web = {
      labels    = local.web_labels
      databases = var.enable_mongodb_projection ? [local.postgres, local.mongodb] : [local.postgres]
    }
    migration = { labels = local.migration_labels, databases = [local.postgres] }
  }
}

resource "kubernetes_network_policy_v1" "default_deny" {
  metadata {
    name      = "deny-unlisted-traffic"
    namespace = kubernetes_namespace_v1.dev.metadata[0].name
    labels    = local.labels
  }

  spec {
    pod_selector {}
    policy_types = ["Ingress", "Egress"]
  }
}

resource "kubernetes_network_policy_v1" "workloads" {
  for_each = local.workloads

  metadata {
    name      = "signal-echo-${each.key}"
    namespace = kubernetes_namespace_v1.dev.metadata[0].name
    labels    = each.value.labels
  }

  spec {
    pod_selector {
      match_labels = each.value.labels
    }
    policy_types = ["Ingress", "Egress"]

    dynamic "ingress" {
      for_each = each.key == "web" && var.intranet_gateway != null ? [var.intranet_gateway] : []

      content {
        from {
          namespace_selector {
            match_labels = { "kubernetes.io/metadata.name" = ingress.value.namespace }
          }
          pod_selector {
            match_labels = ingress.value.pod_labels
          }
        }

        ports {
          port     = tostring(local.work_port)
          protocol = "TCP"
        }
      }
    }

    egress {
      to {
        namespace_selector {
          match_labels = { "kubernetes.io/metadata.name" = "kube-system" }
        }
        pod_selector {
          match_labels = { "k8s-app" = "kube-dns" }
        }
      }

      ports {
        port     = "53"
        protocol = "UDP"
      }
      ports {
        port     = "53"
        protocol = "TCP"
      }
    }

    dynamic "egress" {
      for_each = each.value.databases

      content {
        to {
          namespace_selector {
            match_labels = { "kubernetes.io/metadata.name" = "ix-infra" }
          }
          pod_selector {
            match_labels = { app = egress.value.app }
          }
        }

        ports {
          port     = tostring(egress.value.port)
          protocol = "TCP"
        }
      }
    }
  }
}
