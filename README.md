# Signal Echo Terraformer

Terraform infrastructure and cloud environment configuration for Signal Echo. The project’s architecture, roadmap, and integration agreements live in [hub-signalecho](https://github.com/Signal-Echo-Security/hub-signalecho).

## Infrastructure scope

The [intranet Kubernetes deployment](./intranet/kubernetes/README.md) runs the shared development workload for synthetic business tests. It uses the existing `ix-infra` database services.

The [synthetic lab](./lab/README.md) defines independent Terraform roots for single-node DigitalOcean Kubernetes, Azure Container Apps, GCP Cloud Run and Cloud SQL, MongoDB Atlas Free and Cloudflare authoritative DNS. MongoDB hosts the rebuildable public projection. Signal Echo Docker Hub images are public and deployed by digest.

The [recovery runbook](./lab/RECOVERY.md) covers temporary operation in Azure at `lab.signalecho.io` and full DigitalOcean rebuild at `recovery.signalecho.io`. It includes PostgreSQL restoration, Cloudflare record recovery and the evidence for Storm Harbor. The cloud accounts, encrypted state bucket, application deployments and live exercises still need to be established.

## Change workflow

Use an issue branch based on `master`, and open its pull request directly against `master`. Record formatting, initialization, validation, and plan evidence for the affected Terraform roots. A maintainer reviews and merges the pull request manually. Applying reviewed infrastructure changes requires explicit approval in the chosen execution environment.

See [AGENTS.md](./AGENTS.md) for repository rules.

## License

Signal Echo source code is licensed under [Apache-2.0](./LICENSE). Third-party components and assets retain their applicable terms.
