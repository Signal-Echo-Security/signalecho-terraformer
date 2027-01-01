# Signal Echo intranet development

This root deploys the site and same-origin API on port `8080`, using an ARM64 image pinned by registry digest. It owns the `signalecho-dev` namespace, a migration Job, a Deployment, a ClusterIP Service and network policies. The intranet route and DNS are owned by the private gateway. The environment is closed to inbound client traffic until an approved gateway pod selector is supplied.

## Configure the application

Set `image` to `docker.io/ferreiraad/signal-echo@sha256:<digest>` using the 64 lowercase hexadecimal digits of the published multi-platform index. The migration Job and the site use the same reference. A local image ID, a locally exported index digest or a platform-specific digest can have the same shape. Verify the digest against the approved [runtime release](https://github.com/Signal-Echo-Security/hub-signalecho/issues/13) and confirm anonymous pulls for both Linux architectures before applying a plan. Terraform checks the repository and reference format only.

1. Verify the approved kubeconfig context, the cluster's network policy enforcement and the ARM64 image manifest. Use an image that contains the PostgreSQL community workflow and the MongoDB projection adapter. Record the image digest and the source revisions used to build it.
2. Coordinate [database provisioning](#prepare-the-existing-databases) with the `ix-infra` owner. Use `postgresdb` on port `5432` and `mongodb` on port `27017` through their internal services. The workload image must support `SIGNAL_ECHO_ALERTS_MONGODB_DATABASE`.
3. Follow the [state checks](../../README.md#before-connecting-a-root) for `signalecho-intranet-kubernetes`. Use an approved intranet runner with private cluster connectivity. For local execution, HCP Terraform stores the state and the runner supplies all inputs, including `kubeconfig_path`, `kubeconfig_context` and the immutable `image`. A hosted runner cannot use a workstation's kubeconfig path. Keep the kubeconfig on the runner. Bootstrap the namespace from a reviewed plan targeting `kubernetes_namespace_v1.dev` so the approved secret delivery process can populate it before the complete deployment.
4. Deliver these Kubernetes Secrets to `signalecho-dev` through the approved secret delivery process, using the product's Keeper entries once available. Terraform references their names and keys. Use the existing database services' validated transport settings.

| Secret | Key | Consumer |
|---|---|---|
| `signal-echo-runtime` | `postgres-url` | API runtime and authorized projection operations |
| `signal-echo-runtime` | `mongodb-uri` | Reviewed alert projection |
| `signal-echo-migration` | `postgres-url` | One-shot schema migration Job |

5. Review and apply the complete plan. Migration completion gates the Deployment. A new image revision replaces the migration Job and reruns the idempotent migration. Verify CoreDNS and the permitted database paths before enabling any client ingress.
6. Confirm the private HTTPS route and private DNS with the intranet gateway owner. Set `intranet_gateway` only to an approved gateway namespace and pod selector. Verify that a client on the intranet can reach the site and the API and that a client from the internet cannot reach that route or the origin. Confirm that the gateway itself does not forward the site from any public listener.

This workload opens egress to CoreDNS and the existing database pods on their service ports. The migration Job can reach PostgreSQL. The app can reach PostgreSQL and MongoDB. Maya availability and any additional egress follow the relevant integration delivery.

## Prepare the existing databases

1. The `ix-infra` owner reserves `signalecho_dev` on the existing PostgreSQL and MongoDB instances and confirms that any existing objects with these names belong to this environment. Create the PostgreSQL database with a separate administrative owner. Create the dedicated logins `signalecho_dev_migration` and `signalecho_dev_runtime` using credentials from the approved secret store.
2. With the approved database administrator connection, run `psql -X --dbname=signalecho_dev --file=database/postgres-grants.sql` from this directory. The [grants script](./database/postgres-grants.sql) grants the migration role database `CREATE` and schema ownership, and gives the runtime role `SELECT`, `INSERT` and `UPDATE` on the alert table. Default grants apply to objects created by the migration role in `signalecho_community`. The migration uses `CREATE SCHEMA IF NOT EXISTS` and needs database `CREATE` even if the schema exists.
3. In an authenticated administrator `mongosh` session, select `signalecho_dev` and run `load("database/mongo-projection-grants.js")` from this directory. The [MongoDB script](./database/mongo-projection-grants.js) prepares the collection and a custom role limited to `find`, `insert` and `update` on `signalecho_dev.public_alert_feed`. Create a dedicated login in `signalecho_dev` with only the `signalecho_dev_alert_projection` role. Set its connection URI to authenticate against `signalecho_dev`.
4. Verify the migration login can apply the community migration and that the runtime login can submit and update an alert. Check denial for attempts to create a schema or delete an alert as the runtime login. Verify the MongoDB login can upsert and read the feed while reads from the default database and other collections are denied. Coordinate read-denial tests for other PostgreSQL application data with its owners because those databases own their own grants.

## Validate and operate

- Run `terraform fmt -check -recursive`, `terraform init -backend=false`, `terraform validate` and `terraform test` in this directory for credential-free validation. The tests use a mocked provider. Validate actual connectivity and network policy enforcement during rollout.
- Use synthetic inputs for anonymous guidance and official reporting links, a printable incident summary, and community submission, review and publication. Check idempotent submission in PostgreSQL and run the projection rebuild twice against the development databases. Verify one reviewed alert and confirm that private or pending reports never appear in the feed.
- For an ingress rollback, withdraw the private route and set `intranet_gateway` to `null`. For an application rollback, plan the prior reviewed ARM64 digest against the current schema. Manage any test data reset through the `ix-infra` owner and the development database identities.
