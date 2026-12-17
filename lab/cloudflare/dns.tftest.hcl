mock_provider "cloudflare" {}

variables {
  cloudflare_account_id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  zone_id               = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  doks_ipv4             = "192.0.2.10"
}

override_data {
  target = data.cloudflare_zone.lab
  values = {
    name = "signalecho.io"
    account = {
      id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    }
  }
}

run "recovery_alias_is_dns_only_before_azure" {
  command = plan

  assert {
    condition = (
      length(cloudflare_dns_record.lab) == 0 &&
      cloudflare_dns_record.recovery.name == "recovery.signalecho.io" &&
      cloudflare_dns_record.recovery.type == "CNAME" &&
      cloudflare_dns_record.recovery.content == "origin-doks.signalecho.io" &&
      cloudflare_dns_record.recovery.ttl == 300 &&
      cloudflare_dns_record.recovery.proxied == false &&
      cloudflare_dns_record.doks.proxied == false
    )
    error_message = "Publish only the DNS-only recovery alias and origin while the Azure lab is being prepared."
  }
}

run "azure_lab_has_its_own_alias" {
  command = plan

  variables {
    azure_fqdn                = "signal-echo-recovery.example.azurecontainerapps.io"
    azure_domain_verification = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  }

  assert {
    condition = (
      cloudflare_dns_record.lab[0].name == "lab.signalecho.io" &&
      cloudflare_dns_record.lab[0].type == "CNAME" &&
      cloudflare_dns_record.lab[0].content == var.azure_fqdn &&
      cloudflare_dns_record.lab[0].ttl == 300 &&
      cloudflare_dns_record.lab[0].proxied == false &&
      cloudflare_dns_record.recovery.content == "origin-doks.signalecho.io" &&
      cloudflare_dns_record.azure_verification[0].name == "asuid.lab.signalecho.io"
    )
    error_message = "The two exercise hostnames must point to separate DNS-only origins."
  }
}

run "rebuilt_doks_uses_its_new_ip" {
  command = plan

  variables {
    doks_ipv4                 = "192.0.2.20"
    azure_fqdn                = "signal-echo-recovery.example.azurecontainerapps.io"
    azure_domain_verification = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  }

  assert {
    condition = (
      cloudflare_dns_record.doks.content == "192.0.2.20" &&
      cloudflare_dns_record.recovery.name == "recovery.signalecho.io" &&
      cloudflare_dns_record.recovery.content == "origin-doks.signalecho.io" &&
      cloudflare_dns_record.lab[0].content == var.azure_fqdn
    )
    error_message = "A rebuilt DigitalOcean origin must take its new address while the Azure lab keeps its destination."
  }
}

run "reject_azure_without_domain_verification" {
  command = plan

  variables {
    azure_fqdn = "signal-echo-recovery.example.azurecontainerapps.io"
  }

  expect_failures = [cloudflare_dns_record.lab]
}

run "reject_zone_in_other_account" {
  command = plan

  variables {
    cloudflare_account_id = "dddddddddddddddddddddddddddddddd"
  }

  expect_failures = [data.cloudflare_zone.lab]
}

run "gcp_domain_gets_a_dedicated_dns_only_record" {
  command = plan

  variables {
    gcp_dns_records = [{ type = "CNAME", content = "ghs.googlehosted.com." }]
  }

  assert {
    condition = (
      length(cloudflare_dns_record.lab) == 0 &&
      cloudflare_dns_record.recovery.name == "recovery.signalecho.io" &&
      one(values(cloudflare_dns_record.gcp_lab)).name == "lab-gcp.signalecho.io" &&
      one(values(cloudflare_dns_record.gcp_lab)).content == "ghs.googlehosted.com" &&
      !one(values(cloudflare_dns_record.gcp_lab)).proxied
    )
    error_message = "Adding the GCP lab DNS must preserve the separate Azure and DigitalOcean records."
  }
}
