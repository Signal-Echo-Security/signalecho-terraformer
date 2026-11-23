# Signal Echo Terraformer

Terraform infrastructure and cloud environment configuration for Signal Echo. The project’s architecture, roadmap, and integration agreements live in [hub-signalecho](https://github.com/Signal-Echo-Security/hub-signalecho).

## Infrastructure scope

DigitalOcean Kubernetes is the first deployment target under evaluation. Provider-specific modules will hold cloud resources. Workload deployment contracts should remain portable across Kubernetes providers so Storm Harbor can exercise recovery in a second cloud.

Keep environment state isolated and encrypted. Design database backups and restore access to survive the loss of the primary cluster and to support a recovery exercise using synthetic data.

The repository currently contains governance documentation. Terraform roots, the state backend, and the execution environment will be introduced with the first infrastructure delivery.

## Change workflow

Use an issue branch based on `master`, and open its pull request directly against `master`. Record formatting, initialization, validation, and plan evidence for the affected Terraform roots. A maintainer reviews and merges the pull request manually. Applying reviewed infrastructure changes requires explicit approval in the chosen execution environment.

See [AGENTS.md](./AGENTS.md) for repository rules.
