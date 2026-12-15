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

run "original_hostname_is_dns_only" {
  command = plan

  assert {
    condition = (
      cloudflare_dns_record.lab.name == "lab.signalecho.io" &&
      cloudflare_dns_record.lab.type == "CNAME" &&
      cloudflare_dns_record.lab.content == "origin-doks.signalecho.io" &&
      cloudflare_dns_record.lab.ttl == 300 &&
      cloudflare_dns_record.lab.proxied == false &&
      cloudflare_dns_record.doks.proxied == false
    )
    error_message = "The original public hostname must be a DNS-only CNAME to the DNS-only DOKS origin."
  }
}

run "switch_preserves_public_record" {
  command = plan

  variables {
    active_origin             = "azure"
    azure_fqdn                = "signal-echo-recovery.example.azurecontainerapps.io"
    azure_domain_verification = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  }

  assert {
    condition = (
      cloudflare_dns_record.lab.name == "lab.signalecho.io" &&
      cloudflare_dns_record.lab.type == "CNAME" &&
      cloudflare_dns_record.lab.content == var.azure_fqdn &&
      cloudflare_dns_record.lab.ttl == 300 &&
      cloudflare_dns_record.lab.proxied == false &&
      cloudflare_dns_record.azure_verification[0].name == "asuid.lab.signalecho.io"
    )
    error_message = "Azure failover must preserve the public record name, type, TTL and DNS-only setting."
  }
}

run "reject_unprepared_origin" {
  command = plan

  variables {
    active_origin = "azure"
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
