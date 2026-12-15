provider "digitalocean" {}

variable "region" {
  type        = string
  description = "DigitalOcean region confirmed to have the single Basic node size available."
}

variable "kubernetes_version" {
  type        = string
  description = "Explicit supported DOKS version slug obtained from the dedicated team."
}

resource "digitalocean_kubernetes_cluster" "lab" {
  name          = "signal-echo-lab"
  region        = var.region
  version       = var.kubernetes_version
  ha            = false
  auto_upgrade  = false
  surge_upgrade = false
  tags          = ["signal-echo", "synthetic-dr-lab"]

  node_pool {
    name       = "basic"
    size       = "s-1vcpu-2gb"
    node_count = 1
    auto_scale = false
  }
}

output "cluster_id" {
  value = digitalocean_kubernetes_cluster.lab.id
}
