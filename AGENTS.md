# Signal Echo Terraformer repository guidance

## Ownership

- This repository owns Terraform configuration for Signal Echo. Product design, application contracts, and integration decisions belong to [hub-signalecho](https://github.com/Signal-Echo-Security/hub-signalecho). Link changes across repositories through their owning issues.
- Use the `ioterax-terraformer` workflow as a reference for infrastructure review and manual apply approval. Keep the Signal Echo environment, state, credentials and permissions independent. Use the existing iot.EraX Google Cloud account with a new Signal Echo project and dedicated identities. Prefer eligible free tiers and review shared quotas and network costs before activation.

## GitHub workflow

- Keep `master` as the default and only long-lived branch. Create an owning issue, branch from the current `origin/master`, and open a pull request to `master`. Use `<issue-number>-feat-<slug>` for changes and `<issue-number>-fix-<slug>` for defects.
- Write repository material in English. Use Conventional Commits and link the owning issue in the pull request. Record scope, affected environments, plan results, and rollout or rollback implications.
- The maintainer reviews and merges manually. Resolve review conversations before merging. Production resource changes use the reviewed Terraform configuration and an explicitly approved apply.

## Infrastructure design and validation

- Keep provider-specific infrastructure in Terraform modules. Evaluate DigitalOcean Kubernetes first and keep Kubernetes workload contracts portable so a second provider can host a Storm Harbor recovery exercise.
- Select the existing `signal-echo` project in the `ioterax` HCP Terraform organization explicitly in every root. Give each root and environment its own named workspace with the two-letter `se-` prefix. Update the [workspace map](./README.md#terraform-workspaces) with each new root. Isolate state, inputs, execution identities and run permissions. Keep credentials, state and sensitive plans out of Git. State migration requires separate review.
- For each affected Terraform root, run `terraform fmt -check -recursive`, initialize against the appropriate backend configuration, and run `terraform validate`. Attach a reviewed plan for changes to configured environments. Use `terraform init -backend=false` for static validation where appropriate.
- Exercise backup and restoration with synthetic data. Record the environment, recovery evidence, and observed data loss through the agreed Storm Harbor and Harbor Lens integration. Keep incident content out of recovery telemetry.
