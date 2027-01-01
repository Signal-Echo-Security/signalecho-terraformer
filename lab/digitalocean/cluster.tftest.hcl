mock_provider "digitalocean" {}

run "single_basic_worker" {
  command = plan

  variables {
    region             = "fra1"
    kubernetes_version = "1.33.1-do.0"
  }

  assert {
    condition = (
      !digitalocean_kubernetes_cluster.lab.ha &&
      !digitalocean_kubernetes_cluster.lab.surge_upgrade &&
      !one(digitalocean_kubernetes_cluster.lab.node_pool).auto_scale &&
      one(digitalocean_kubernetes_cluster.lab.node_pool).size == "s-1vcpu-2gb" &&
      one(digitalocean_kubernetes_cluster.lab.node_pool).node_count == 1
    )
    error_message = "The lab requires a single Basic worker with autoscaling, surge upgrades and control-plane HA disabled."
  }
}
