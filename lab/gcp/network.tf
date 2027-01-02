resource "google_compute_network" "atlas_egress" {
  count = local.provision_atlas_egress ? 1 : 0

  name                    = "signal-echo-gcp-lab"
  auto_create_subnetworks = false

  depends_on = [google_project_service.lab]
}

resource "google_compute_subnetwork" "atlas_egress" {
  count = local.provision_atlas_egress ? 1 : 0

  name                     = "signal-echo-cloud-run"
  region                   = var.region
  ip_cidr_range            = "10.244.0.0/26"
  network                  = google_compute_network.atlas_egress[0].id
  private_ip_google_access = true
}

resource "google_compute_address" "atlas_egress" {
  count = local.provision_atlas_egress ? 1 : 0

  name   = "signal-echo-atlas-egress"
  region = var.region

  depends_on = [google_project_service.lab]
}

resource "google_compute_router" "atlas_egress" {
  count = local.provision_atlas_egress ? 1 : 0

  name    = "signal-echo-atlas-egress"
  region  = var.region
  network = google_compute_network.atlas_egress[0].id
}

resource "google_compute_router_nat" "atlas_egress" {
  count = local.provision_atlas_egress ? 1 : 0

  name                               = "signal-echo-atlas-egress"
  router                             = google_compute_router.atlas_egress[0].name
  region                             = var.region
  nat_ip_allocate_option             = "MANUAL_ONLY"
  nat_ips                            = [google_compute_address.atlas_egress[0].self_link]
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.atlas_egress[0].self_link
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }
}
