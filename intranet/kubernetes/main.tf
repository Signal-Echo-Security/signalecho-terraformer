locals {
  namespace = "signalecho-dev"
  labels = {
    "app.kubernetes.io/name" = "signal-echo"
    "env"                    = "dev"
  }
  web_labels       = merge(local.labels, { "app.kubernetes.io/component" = "web" })
  migration_labels = merge(local.labels, { "app.kubernetes.io/component" = "migration" })
  work_port        = 8080
}

resource "kubernetes_namespace_v1" "dev" {
  metadata {
    name = local.namespace
    labels = merge(local.labels, {
      "pod-security.kubernetes.io/enforce" = "restricted"
    })
  }
}

resource "kubernetes_service_v1" "web" {
  metadata {
    name      = "signal-echo"
    namespace = kubernetes_namespace_v1.dev.metadata[0].name
    labels    = local.web_labels
  }

  spec {
    type     = "ClusterIP"
    selector = local.web_labels

    port {
      name        = "http"
      port        = local.work_port
      target_port = "http"
    }
  }
}

resource "kubernetes_job_v1" "migrate" {
  metadata {
    name      = "signal-echo-migrate-${substr(sha256(var.image), 0, 12)}"
    namespace = kubernetes_namespace_v1.dev.metadata[0].name
    labels    = local.migration_labels
  }

  wait_for_completion = true

  spec {
    backoff_limit           = 1
    active_deadline_seconds = 180

    template {
      metadata {
        labels = local.migration_labels
      }

      spec {
        restart_policy                  = "Never"
        automount_service_account_token = false
        node_selector                   = { "kubernetes.io/arch" = "arm64" }

        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          run_as_group    = 1000

          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        container {
          name  = "migrate"
          image = var.image
          args  = ["dist/framework/migrate.js"]

          env {
            name = "SIGNAL_ECHO_MIGRATION_DATABASE_URL"
            value_from {
              secret_key_ref {
                name = "signal-echo-migration"
                key  = "postgres-url"
              }
            }
          }

          resources {
            requests = { cpu = "50m", memory = "96Mi" }
            limits   = { cpu = "500m", memory = "256Mi" }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }
        }
      }
    }
  }

  depends_on = [kubernetes_network_policy_v1.default_deny, kubernetes_network_policy_v1.workloads]
}

resource "kubernetes_deployment_v1" "web" {
  metadata {
    name      = "signal-echo"
    namespace = kubernetes_namespace_v1.dev.metadata[0].name
    labels    = local.web_labels
  }

  spec {
    replicas = 1

    selector {
      match_labels = local.web_labels
    }

    template {
      metadata {
        labels = local.web_labels
      }

      spec {
        automount_service_account_token = false
        node_selector                   = { "kubernetes.io/arch" = "arm64" }

        security_context {
          run_as_non_root = true
          run_as_user     = 1000
          run_as_group    = 1000

          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        container {
          name  = "site-and-api"
          image = var.image

          port {
            name           = "http"
            container_port = local.work_port
          }

          env {
            name = "SIGNAL_ECHO_COMMUNITY_DATABASE_URL"
            value_from {
              secret_key_ref {
                name = "signal-echo-runtime"
                key  = "postgres-url"
              }
            }
          }

          dynamic "env" {
            for_each = var.enable_mongodb_projection ? ["mongodb-uri"] : []

            content {
              name = "SIGNAL_ECHO_ALERTS_MONGODB_URI"
              value_from {
                secret_key_ref {
                  name = "signal-echo-runtime"
                  key  = env.value
                }
              }
            }
          }

          dynamic "env" {
            for_each = var.enable_mongodb_projection ? ["signalecho_dev"] : []

            content {
              name  = "SIGNAL_ECHO_ALERTS_MONGODB_DATABASE"
              value = env.value
            }
          }

          startup_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            period_seconds    = 5
            failure_threshold = 24
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
          }

          readiness_probe {
            http_get {
              path = "/readyz"
              port = "http"
            }
          }

          resources {
            requests = { cpu = "100m", memory = "128Mi" }
            limits   = { cpu = "500m", memory = "384Mi" }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }
        }
      }
    }
  }

  depends_on = [kubernetes_job_v1.migrate]
}
