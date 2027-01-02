# Signal Echo Terraformer

Terraform infrastructure and cloud environment configuration for Signal Echo. The project’s architecture, roadmap, and integration agreements live in [hub-signalecho](https://github.com/Signal-Echo-Security/hub-signalecho).

## Infrastructure scope

The [intranet Kubernetes deployment](./intranet/kubernetes/README.md) runs the shared development workload for synthetic business tests. It uses the existing PostgreSQL service in `ix-infra`. Enable the MongoDB projection separately after the private data path is approved.

The [synthetic lab](./lab/README.md) defines independent Terraform roots for single-node DigitalOcean Kubernetes, Azure Container Apps, GCP Cloud Run and Cloud SQL, MongoDB Atlas Free and Cloudflare authoritative DNS. MongoDB hosts the rebuildable public projection. Signal Echo Docker Hub images are public and deployed by digest.

The [recovery runbook](./lab/RECOVERY.md) covers temporary operation in Azure at `lab.signalecho.io` and full DigitalOcean rebuild at `recovery.signalecho.io`. It includes PostgreSQL restoration, Cloudflare record recovery and the evidence for Storm Harbor.

## Terraform workspaces

All six workspaces belong to the existing `signal-echo` project in the `ioterax` organization on `app.terraform.io`. Each root selects that project and one workspace named `se-<environment>-<component>`, following the [hub decision](https://github.com/Signal-Echo-Security/hub-signalecho/issues/25).

| Root | HCP Terraform workspace | Scope |
| --- | --- | --- |
| [intranet/kubernetes](./intranet/kubernetes) | `se-intranet-kubernetes` | Private development workload |
| [lab/digitalocean](./lab/digitalocean) | `se-lab-digitalocean` | Single-worker origin |
| [lab/azure](./lab/azure) | `se-lab-azure` | Standby compute |
| [lab/gcp](./lab/gcp) | `se-lab-gcp` | Alternate recovery target |
| [lab/mongodb](./lab/mongodb) | `se-lab-mongodb` | Atlas lab projects |
| [lab/cloudflare](./lab/cloudflare) | `se-lab-cloudflare` | Exercise DNS records |

Use local execution from an approved private runner for the intranet and remote execution for the five lab workspaces. The working directory for each workspace matches the root in the table. Keep automatic applies and organization-wide state sharing disabled.

Use dedicated Signal Echo Security accounts for DigitalOcean, AWS and Azure when provisioned. For Google Cloud, use a new project under the existing iot.EraX account. Isolate workload identities, state access, variables and run permissions. Check inherited variable sets and state sharing before the first run. Keep the production site outside these six workspaces.

All six workspaces track `master` in this repository. Scope changes to each root's working directory. Keep speculative plans on public pull requests and automatic apply disabled. Review the [lab cost checks](./lab/README.md#private-gcp-check) before enabling any cloud workload.

### Before connecting a root

1. In HCP Terraform, verify that the workspace belongs to `ioterax` → `signal-echo`. Check the working directory, execution mode, Terraform version, existing state and resource ownership before running an authenticated `terraform init`. Stop if the target is missing, unexpected or already contains unrelated resources. Resolve any membership mismatch in HCP Terraform before proceeding. Changing a selector does not move existing state.
2. For a new environment with no prior state or existing resources, use a clean checkout of the reviewed revision. From the selected root, run `terraform init -lockfile=readonly` and confirm `terraform workspace show` matches the table. Use the root as the working directory. Review the plan before any apply.
3. If an earlier deployment exists, pause writes and inventory the original state first. Earlier revisions used S3 keys `<root>/terraform.tfstate` except for the GCS prefix `lab/gcp`. Retain an encrypted, versioned backup. Review a [state migration](https://developer.hashicorp.com/terraform/cloud-docs/migrate) separately for each root, including rollback. Verify resource addresses and IDs and reconcile drift before resuming applies. Never accept unexpected creates or replacements to compensate for an empty workspace.

See [HCP Terraform workspace selection](https://developer.hashicorp.com/terraform/language/terraform#workspaces) and [execution settings](https://developer.hashicorp.com/terraform/cloud-docs/workspaces/settings). For credential-free checks in a fresh checkout, use these commands from each root. The tests use mock providers.

```sh
terraform fmt -check -recursive
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
terraform test
```

## Change workflow

Use an issue branch based on `master`, and open its pull request directly against `master`. Record formatting, initialization, validation, and plan evidence for the affected Terraform roots. A maintainer reviews and merges the pull request manually. Applying reviewed infrastructure changes requires explicit approval in the chosen execution environment.

See [AGENTS.md](./AGENTS.md) for repository rules.

## License

Signal Echo source code is licensed under [Apache-2.0](./LICENSE). Third-party components and assets retain their applicable terms.
