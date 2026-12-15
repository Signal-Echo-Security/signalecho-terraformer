# Signal Echo disaster recovery exercises

Use the [Storm Harbor recovery plan](https://github.com/Storm-Harbor/storm-harbor-control-plane/issues/30). Use synthetic data and a separate run ID for each exercise. Record the steps Storm Harbor executes and capture the approvals and duration of manual steps.

| Exercise | Fault | Verification URL | Recovery objective |
|---|---|---|---|
| Temporary outage | DigitalOcean becomes unavailable. Its resources are expected to return. | `https://lab.signalecho.io` | Operate the application in Azure Container Apps while the source is unavailable. Reconcile writes before handing back. |
| Total resource loss | The DigitalOcean cluster, nodes and local data are treated as gone. | `https://recovery.signalecho.io` | Build and validate a replacement DigitalOcean environment from an empty target using independent recovery material. |

## Preparation

1. Establish a synthetic baseline on DigitalOcean. Publish a warning, confirm a report and save the expected IDs and timestamps. Record the public Docker Hub image digest, Terraform revision and the recovery point. Verify the one-node cluster capacity and HTTPS for the DOKS recovery hostname.
2. Create and test an encrypted, integrity-checked PostgreSQL dump. Maintain an independent copy of the Terraform state and configuration, DNS records, application manifests, verified OCI image and required access material outside DigitalOcean. Keep credentials and decryption keys in the approved recovery store with independent access. Use clean, scoped credentials for the drill. State reconstructs resource bindings; the PostgreSQL dump restores application data.
3. Keep Cloudflare authoritative DNS-only. Configure `lab.signalecho.io` to point to the Azure Container Apps ingress and `recovery.signalecho.io` to point to the A record at `origin-doks.signalecho.io`. Use a 300-second TTL for these records. Export the zone in BIND format to versioned, encrypted storage outside Cloudflare and DigitalOcean. Import any matching live records into Terraform state after review. [Cloudflare export](https://developers.cloudflare.com/dns/manage-dns-records/how-to/import-and-export/).
4. Prepare Azure using the same digest, Cloudflare DNS verification and an SNI certificate for `lab.signalecho.io`. Test Azure domain validation and TLS before the exercise. If binding must occur during the exercise, include the time in the result. [Azure custom domains and certificates](https://learn.microsoft.com/azure/container-apps/custom-domains-certificates).

## Local prerequisite check

The local [PostgreSQL restore check](./verify-postgres-restore.sh) uses disposable, unnetworked containers, synthetic records, an encrypted dump and fresh target volumes. It verifies the backup checksum, a confirmed record, the derived warning, a duplicate retry and the exclusion of a write committed after the backup. It exercises only the database boundary. The deployed API adapter, cloud identities, DNS, TLS and provider recovery still need their own live checks.

```bash
docker pull docker.io/library/postgres@sha256:69bacad2d537e24ac7f3e54cf875c3f0c2e8a985a40db3f63d27ab777748cd67
bash lab/verify-postgres-restore.sh
```

Run from the Terraformer root with Docker, age, age-keygen and shasum installed. The script uses the pinned image already in the local Docker cache and removes the containers, archive and exercise key after the run. [PostgreSQL backup and restore](https://www.postgresql.org/docs/17/backup-dump.html).

## Exercise 1 — Temporary DigitalOcean outage

1. Start the clock when the DigitalOcean source becomes unavailable. Verify that only the standby can accept writes. Keep the source resources available for handback once the outage ends.
2. Restore PostgreSQL to the recovery target and start the application in Azure with the approved digest. The initial candidate database is a dedicated Neon Free PostgreSQL project in AWS Frankfurt, subject to quota, version and connection checks. Rebuild the redacted alert projection as required, using the expected DynamoDB contents and the Cosmos DB adapter check to verify portability.
3. At `https://lab.signalecho.io`, verify the Azure CNAME, TLS, readiness, the expected warning and the confirmed synthetic report. Repeat its idempotent request. Record time to resume verified writes in Azure and observed data loss.
4. When DigitalOcean returns, fence the Azure writer, reconcile its writes into the intended primary, and verify the source before resuming writes there. Keep the Azure lab DNS name associated with Azure.

## Exercise 2 — Full DigitalOcean rebuild

1. Start the clock at the declared resource loss. Use an approved empty DigitalOcean target and deny access to the original cluster, nodes and local volumes for the exercise. Verify account ownership, billing, scoped credentials, the approved Terraform revision and the remote-state key. Refresh and reconcile state against the target before applying. Review the plan for the replacement environment.
2. Recreate DOKS and deploy the reviewed manifests and public image digest. Restore PostgreSQL from the external backup. Rebuild the redacted NoSQL projection. Re-establish workload access, readiness and TLS for `recovery.signalecho.io`. Verify PostgreSQL and application integrity before promoting the rebuilt target as the writer.
3. Plan the Cloudflare update with the new DOKS IPv4 address. Keep the recovery CNAME pointing to `origin-doks.signalecho.io` and update its A record. Restore any missing or changed record from the approved Terraform configuration or the encrypted export and reconcile the Terraform state. Verify the scoped DNS plan before applying.
4. At `https://recovery.signalecho.io`, verify TLS, the previous report, its idempotent retry and the warning projection. Record infrastructure rebuild time, data restore time, full service RTO and observed RPO. Use the same backup and fixtures to make future runs comparable.

## DNS checks and evidence

- Query Cloudflare authoritative servers and two independent recursive resolvers. Record when each check succeeds, including positive or negative cache delays. Measure DNS recovery time separately from application availability. Keep any unrelated records out of the restore. A Cloudflare authority-wide outage can block DNS resolution after caches expire.
- Send only operational evidence to Harbor Lens. Include scenario, timestamps, verified endpoints, artifact digests, counts, RTO/RPO and unsupported steps. Preserve the verified results for a future Signal Echo case study on the Storm Harbor website.
