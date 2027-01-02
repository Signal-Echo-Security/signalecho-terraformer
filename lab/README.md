# Signal Echo synthetic lab

| Root | Intended resources | Cost configuration |
|---|---|---|
| [digitalocean](./digitalocean) | DOKS standard control plane and one Basic worker | One `s-1vcpu-2gb` worker, listed at US$12/month before taxes and provider usage. No autoscaling, surge nodes, managed load balancer or paid volumes in this root. |
| [azure](./azure) | Optional Container Apps recovery service | Consumption app with 0–1 replicas and no Log Analytics workspace. |
| [gcp](./gcp) | Private Cloud Run check or full recovery destination | Cloud Run scales from zero to one instance. Test with external PostgreSQL first. Review Cloud SQL, static egress and reserved IP charges separately for the full exercise. |
| [mongodb](./mongodb) | MongoDB Atlas Free for the rebuildable public alert projection | One AWS-backed Free cluster by default. Add separate Free projects on Azure or GCP to qualify provider portability. |
| [cloudflare](./cloudflare) | DNS-only records for `lab.signalecho.io`, `recovery.signalecho.io` and optional `lab-gcp.signalecho.io` | Cloudflare DNS Free. Treat domain registration or renewal as separate from the DNS service. |

The public production site uses `signalecho.io`. The lab DNS root manages the exercise hostnames and their origin and verification records. The production apex requires a separately reviewed deployment.

Use synthetic fixtures. A lab PostgreSQL workload can use node-local storage after resource checks. Node loss is expected to require restoration. The application/database workload and backup jobs are separate deliveries. Restore into an independent Neon Free project in AWS Frankfurt for the first DigitalOcean outage exercise if the supported PostgreSQL version, compute and storage quotas fit. Rebuild the public MongoDB projection from PostgreSQL. Azure and AWS provider quotas, network/egress and temporary signup terms still apply.

## Accounts and remote state

1. Establish a new [DigitalOcean team](https://docs.digitalocean.com/platform/teams/how-to/create/), [standalone AWS account](https://docs.aws.amazon.com/accounts/latest/reference/manage-acct-creating.html) and [Azure tenant and subscription](https://azure.microsoft.com/free/) for Signal Echo Security. Use independent administration, billing, MFA and recovery contacts. Transfer or register `signalecho.io` under the Signal Echo Security Cloudflare account. Verify resource eligibility, region, account limits and cost alerts before activation. Check that the planned exercise fits the provider offer windows and keep independently accessible encrypted backups.
2. Follow the [workspace map and state checks](../README.md#terraform-workspaces) for each lab root. Verify access to the recovery workspaces from outside DigitalOcean. Exercise state locking and recovery in a disposable workspace before relying on them for a drill.
3. Use a dedicated DigitalOcean token and verify its team in the DigitalOcean console before planning. For Azure, verify the authenticated subscription and tenant and register `Microsoft.App` with the account administrator. For Cloudflare use a token scoped to Zone Read and DNS Edit for `signalecho.io`. For Google Cloud use the existing iot.EraX account and a new Signal Echo project. Scope the execution identity to that project. Keep credentials, plan files and Kubernetes access material private. Never reuse another product's workload credentials.
4. Test with mock providers before connecting to HCP Terraform. Verify the execution identity and workspace for each live plan. Review the plan with the owner before applying.

## Public images

Use the approved public image repository [ferreiraad/signal-echo](https://hub.docker.com/r/ferreiraad/signal-echo). Set `docker_hub_namespace` to `ferreiraad` where required. Use the same reviewed `docker.io/ferreiraad/signal-echo@sha256:<digest>` on every target. Verify anonymous pulls for both architectures and retain an encrypted or access-controlled OCI archive with its digest outside the primary cluster. Shared-IP unauthenticated pull limits still apply. The image must serve HTTP on port 8080 and expose `/readyz` before using it in the Azure root. The Azure app and its environment wait for `recovery_image`. Verify restore credentials and access to MongoDB before accepting a standby that uses the projection.

## MongoDB Atlas Free

Use the dedicated Signal Echo Security Atlas organization ID and an Atlas service account with project and cluster management scoped to that organization. Inject `MONGODB_ATLAS_CLIENT_ID` and `MONGODB_ATLAS_CLIENT_SECRET` from the execution secret store. The AWS-backed cluster uses Atlas `EU_CENTRAL_1`. Include `azure` or `gcp` in `enabled_clouds` to add a separate Free project in Azure `EUROPE_WEST` or GCP `WESTERN_EUROPE`. Confirm current offers and regional eligibility in Atlas before each first apply. MongoDB credentials for the application are separate from Atlas administration credentials.

Use TLS and a separate database identity for each target. Allowlist verified application egress addresses in the corresponding Atlas project. Verify connectivity from the deployed app. Each Free cluster is single-provider and Atlas allows one Free cluster per project. PostgreSQL backups supply the rebuild data. This configuration uses the Free storage and transfer limits.

For any existing resources from the previous lab design, review their state first. The Azure root removes Cosmos DB resources from management with `destroy = false`. Any retirement requires a separate reviewed plan. If legacy DynamoDB state exists at `lab/aws/terraform.tfstate`, inspect it with the previous Terraform revision. Keep it separate from the Atlas workspace.

## GCP activation

The `se-lab-gcp` workspace selects `lab/gcp`. Register the dedicated project separately. This root does not create projects or link billing accounts. In a fresh workspace, leaving `enable_lab` unset or false plans zero resources, even with a valid `project_id`. Check the execution identity and [inherited variables](https://developer.hashicorp.com/terraform/cloud-docs/workspaces/variables#precedence) before connecting credentials or starting a remote run. Use the mock tests until access and costs have been reviewed.

| Stage | Inputs | Expected plan in a fresh workspace |
| --- | --- | --- |
| Inactive | No inputs, or only `project_id` | No managed resources |
| Private bootstrap | Dedicated `project_id`, `enable_lab = true`, `use_external_postgres = true` | Three APIs, one runtime account, one PostgreSQL secret container, one accessor grant and a Terraform validation resource |
| Private runtime | Private bootstrap inputs plus the reviewed image, namespace and secret version | Private bootstrap resources and one authenticated Cloud Run service |
| Full recovery | Dedicated `project_id`, `enable_lab = true`, `use_external_postgres = false` | Prepare both secret containers and access. Select the [recovery target](./RECOVERY.md#alternate-full-recovery-on-gcp) and review any additional services separately. |

### Upgrading an existing workspace

Keep the existing project and workload inputs. Set `enable_lab = true` **before the first plan** on this revision for a deployed lab. Review the [address moves](https://developer.hashicorp.com/terraform/language/modules/develop/refactoring) from `terraform_data.target` and `google_service_account.runtime` to their corresponding `[0]` instances. Reject unexpected replacements. If an earlier private check created a MongoDB secret container, stop and review how to retain or retire that container before upgrading. Its removal is protected even when the container is empty.

Keep the flag enabled throughout the deployment. Setting it to false requests removal. Terraform's [deletion protection](https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle#prevent_destroy) on the runtime account and secret containers blocks that plan. To cancel an unapplied change, discard the plan and restore the previous inputs. After an apply, review the current state and a separate rollback or retirement plan before changing the inputs or revision.

## Private GCP check

Follow [GCP activation](#gcp-activation). Verify the target project's ownership, billing status, dedicated execution identity and permissions before requesting the private check.

1. Check remaining [Cloud Run allowances](https://cloud.google.com/run/pricing) across the billing account, [Secret Manager usage](https://cloud.google.com/secret-manager/pricing) and network transfer costs. A separate project does not create a new free allowance. Use mock plans while eligibility or spend is unresolved.
2. Set `project_id`, `enable_lab = true` and `use_external_postgres = true` and leave `recovery_image` unset for the first reviewed bootstrap plan. Prepare a dedicated TLS-enabled PostgreSQL database for synthetic fixtures, such as an eligible [Neon Free](https://neon.com/pricing) project. Use a separate migration role. Supply the runtime connection URL through the `signalecho-gcp-postgresql-url` secret in Secret Manager after bootstrap. Require certificate and hostname verification. Keep the URL out of Terraform variables, plans and logs.
3. Set `postgres_secret_version` to the approved numeric version, `docker_hub_namespace` to `ferreiraad` and `recovery_image` to the verified digest reference. Review the plan and inherited invocation permissions before any apply. Confirm that anonymous access is denied. Use an authorized caller to check readiness and the synthetic submission flow over the managed URL.

The check keeps Cloud Run authenticated, scales to zero when idle and allows one configured instance. It excludes Cloud SQL, the MongoDB secret container and its grants, static egress, reserved IPs and custom DNS. Cross-provider traffic may incur charges. This check covers the app and PostgreSQL only. Keep shared development on the intranet and record full recovery evidence separately.

## GCP recovery target

See the [GCP recovery steps](./RECOVERY.md#alternate-full-recovery-on-gcp) for project and workspace preparation, the Cloud SQL target, application deployment, Secret Manager and optional Cloudflare HTTPS. Budget the Cloud SQL instance, Cloud NAT and its reserved IPv4 address, network egress, storage and requests separately. The complete GCP workload requires access to the restored PostgreSQL database and to the GCP-backed Atlas projection.

Provider references include [Atlas Free limits](https://www.mongodb.com/docs/atlas/reference/free-shared-limitations/), [Atlas on AWS](https://www.mongodb.com/docs/atlas/reference/amazon-aws/), [Atlas on Azure](https://www.mongodb.com/docs/atlas/reference/microsoft-azure/), [Atlas Terraform configuration](https://www.mongodb.com/docs/atlas/terraform/), [DOKS pricing](https://www.digitalocean.com/pricing/kubernetes), [AWS Free Tier terms](https://aws.amazon.com/free/terms/), [Container Apps billing](https://learn.microsoft.com/azure/container-apps/billing), [Neon plans](https://neon.com/docs/introduction/plans) and [Docker Hub usage](https://docs.docker.com/docker-hub/usage/).
