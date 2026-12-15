# Signal Echo Terraformer

Terraform infrastructure and cloud environment configuration for Signal Echo. The project’s architecture, roadmap, and integration agreements live in [hub-signalecho](https://github.com/Signal-Echo-Security/hub-signalecho).

## Infrastructure scope

The [synthetic lab](./lab/README.md) defines independent Terraform roots for single-node DigitalOcean Kubernetes, an AWS DynamoDB public alert projection, Azure Container Apps and Cosmos DB, and Cloudflare authoritative DNS. Signal Echo Docker Hub images are public and deployed by digest.

The [recovery runbook](./lab/RECOVERY.md) covers PostgreSQL restoration, the same HTTPS URL across origins, Cloudflare DNS record recovery and the evidence to publish to Storm Harbor. The new cloud accounts, encrypted state bucket, application deployments and live exercise still need to be established.

## Change workflow

Use an issue branch based on `master`, and open its pull request directly against `master`. Record formatting, initialization, validation, and plan evidence for the affected Terraform roots. A maintainer reviews and merges the pull request manually. Applying reviewed infrastructure changes requires explicit approval in the chosen execution environment.

See [AGENTS.md](./AGENTS.md) for repository rules.
