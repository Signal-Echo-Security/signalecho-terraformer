# Signal Echo intranet development

This root deploys the site and same-origin API on port `8080`, using an ARM64 image pinned by registry digest. It owns the `signalecho-dev` namespace, a migration Job, a Deployment, a ClusterIP Service and network policies. The intranet route and DNS are owned by the private gateway. The environment is closed to inbound client traffic until an approved gateway pod selector is supplied.

## Choose the development scope

Start with PostgreSQL for submissions, moderation and the public feed. The projection is a separate acceptance step. Both modes reuse existing services in `ix-infra` and leave client ingress closed until the gateway is configured.

| `enable_mongodb_projection` | Web database access | Migration database access |
|---|---|---|
| `false` (default) | PostgreSQL only | PostgreSQL only |
| `true` | PostgreSQL and the reviewed MongoDB projection | PostgreSQL only |

For an existing deployment, review this change before applying it. If the projection is already approved and in use, set the flag to `true` to retain the current configuration. Omitting it removes both MongoDB environment entries and the web egress rule for TCP 27017. The change leaves the database, its contents and the externally managed secret intact.

## Configure the application

Set `image` to `docker.io/ferreiraad/signal-echo@sha256:<digest>` using the 64 lowercase hexadecimal digits of the published multi-platform index. The migration Job and the site use the same reference. A local image ID, a locally exported index digest or a platform-specific digest can have the same shape. Verify the digest against the approved [runtime release](https://github.com/Signal-Echo-Security/hub-signalecho/issues/13) and confirm anonymous pulls for both Linux architectures before applying a plan. Terraform checks the repository and reference format only.

1. Verify the approved kubeconfig context, network policy enforcement and the ARM64 image manifest. Record the image digest and the source revisions. Test the normal startup command on native ARM64 with the PostgreSQL workflow before rollout.
2. Coordinate [PostgreSQL provisioning](#prepare-the-existing-postgresql-database) with the `ix-infra` owner. Use the internal `postgresdb` service on port `5432`. Confirm that the development logins are scoped to the dedicated database.
3. Follow the [state checks](../../README.md#before-connecting-a-root) for `se-intranet-kubernetes`. Use an approved intranet runner with private cluster connectivity. For local execution, HCP Terraform stores the state and the runner supplies all inputs, including `kubeconfig_path`, `kubeconfig_context` and the immutable `image`. A hosted runner cannot use a workstation's kubeconfig path. Keep the kubeconfig on the runner. Bootstrap the namespace from a reviewed plan targeting `kubernetes_namespace_v1.dev` so the approved secret delivery process can populate it before the complete deployment.
4. Deliver these Kubernetes Secrets to `signalecho-dev` through the approved secret delivery process, using the product's Keeper entries once available. Terraform references their names and keys. Use the existing database services' validated transport settings.

| Secret | Key | Consumer |
|---|---|---|
| `signal-echo-runtime` | `postgres-url` | API runtime |
| `signal-echo-runtime` | `mongodb-uri` | Required only when `enable_mongodb_projection = true` |
| `signal-echo-migration` | `postgres-url` | One-shot schema migration Job |

5. Review and apply the complete plan. Migration completion gates the Deployment. A new image revision replaces the migration Job and reruns the idempotent migration. Verify CoreDNS and the permitted database paths before enabling any client ingress.
6. Confirm the private HTTPS route and private DNS with the intranet gateway owner. Set `intranet_gateway` only to an approved gateway namespace and pod selector. Verify that a client on the intranet can reach the site and the API and that a client from the internet cannot reach that route or the origin. Confirm that the gateway itself does not forward the site from any public listener.

Both workloads require CoreDNS and PostgreSQL. Only the web workload can opt in to MongoDB access. Maya availability and any additional egress follow the relevant integration delivery.

## Prepare the existing PostgreSQL database

1. Ask the `ix-infra` owner to reserve `signalecho_dev` on the existing PostgreSQL instance and confirm ownership before reusing any objects. Use a separate administrative owner and the dedicated logins `signalecho_dev_migration` and `signalecho_dev_runtime` from the approved secret store.
2. With the approved database administrator connection, run `psql -X --dbname=signalecho_dev --file=database/postgres-grants.sql` from this directory. The [grants script](./database/postgres-grants.sql) grants the migration role database `CREATE` and schema ownership, and gives the runtime role `SELECT`, `INSERT` and `UPDATE` on the alert table. Default grants apply to objects created by the migration role in `signalecho_community`. The migration uses `CREATE SCHEMA IF NOT EXISTS` and needs database `CREATE` even if the schema exists.
3. Verify that the migration login can apply the community migration and that the runtime login can submit and update an alert. Check denial for attempts to create a schema or delete an alert as the runtime login. Coordinate isolation checks with the database owners.

## Enable the optional MongoDB projection

1. Obtain approval for an internal MongoDB endpoint, its network policy and a dedicated development identity. Verify the service and ready endpoints, the `app=mongodb` pod selector in `ix-infra`, TCP port `27017` and the required transport settings. Keep the flag off while the instance is limited to local administration.
2. Confirm ownership of `signalecho_dev` on the existing MongoDB instance. In an approved administrator session, select that database and run `load("database/mongo-projection-grants.js")` from this directory. The [grants script](./database/mongo-projection-grants.js) prepares the collection and a role limited to `find`, `insert` and `update` on `signalecho_dev.public_alert_feed`. Use a dedicated login with only the `signalecho_dev_alert_projection` role. Verify that it can upsert and read the feed and that reads outside its scope are denied.
3. Deliver `mongodb-uri` through the approved secret process with authentication against `signalecho_dev`. Set `enable_mongodb_projection = true` and review the plan. Expect the web Deployment to gain `SIGNAL_ECHO_ALERTS_MONGODB_URI` and `SIGNAL_ECHO_ALERTS_MONGODB_DATABASE=signalecho_dev`, and its network policy to gain the MongoDB rule. The migration Job and ingress must stay unchanged.
4. After the approved rollout, run `node --require=./.pnp.cjs --loader=./.pnp.loader.mjs dist/framework/project-alerts.js` twice from the API directory in the authorized operator environment with the runtime database settings. The switch supplies access only. Rebuilding the projection is an explicit operation. Compare the reviewed feed after both runs and verify that private and pending reports are absent.
5. To roll back, stop projection operations, set the flag to `false`, review and apply the change with approval, and verify that the replacement web pod lacks both MongoDB entries and the policy no longer permits MongoDB. Retire the unused key through the secret owner after verifying the rollout.

## Validate and operate

- Run `terraform fmt -check -recursive`, `terraform init -backend=false`, `terraform validate` and `terraform test` in this directory for credential-free validation. The tests use a mocked provider. Validate actual connectivity and network policy enforcement during rollout.
- Use synthetic inputs for anonymous guidance and official reporting links, a printable incident summary, and community submission, review and publication. Verify that a pending report stays private. Publish its reviewed summary, repeat the submission with the same ID and verify that the public API lists exactly one reviewed alert. Record the optional projection check separately.
- For an ingress rollback, withdraw the private route and set `intranet_gateway` to `null`. For an application rollback, plan the prior reviewed ARM64 digest against the current schema. Manage any test data reset through the `ix-infra` owner and the development database identities.
