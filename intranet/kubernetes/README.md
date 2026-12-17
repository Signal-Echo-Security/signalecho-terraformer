# Signal Echo intranet development

This root deploys the site and same-origin API on port `8080`, using an ARM64 image pinned by registry digest. It owns the `signalecho-dev` namespace, a migration Job, a Deployment, a ClusterIP Service and network policies. The intranet route and DNS are owned by the private gateway. The environment is closed to inbound client traffic until an approved gateway pod selector is supplied.

## Configure the application

1. Verify the approved kubeconfig context, the cluster's network policy enforcement and the ARM64 image manifest. Use an image that contains the PostgreSQL community workflow and the MongoDB projection adapter. Record the image digest and the source revisions used to build it.
2. Coordinate with the `ix-infra` owner. Use `postgresdb` on port `5432` and `mongodb` on port `27017` through their internal services. Reserve logical databases for Signal Echo development on the existing instances. Grant the migration role `CREATE` on the Signal Echo development database and ownership of `signalecho_community`. The migration issues `CREATE SCHEMA IF NOT EXISTS`, which requires the database grant even if the schema exists. Grant the API role schema usage and only the required runtime grants on its table. Reserve the MongoDB `signalecho_dev` database and scope its principal to `signalecho_dev.public_alert_feed`. Use an image supporting `SIGNAL_ECHO_ALERTS_MONGODB_DATABASE`. Verify ownership and isolation before using that name. Test that these principals cannot access other applications' data.
3. Use a reviewed, independent state configuration. The [backend example](../../lab/backend.hcl.example) shows the required bucket settings. Set `kubeconfig_path`, `kubeconfig_context` and the immutable `image` input locally. Bootstrap the namespace from a reviewed plan targeting `kubernetes_namespace_v1.dev` so the approved secret delivery process can populate it before the complete deployment.
4. Deliver these Kubernetes Secrets to `signalecho-dev` through the approved secret delivery process, using the product's Keeper entries once available. Terraform references their names and keys. Use the existing database services' validated transport settings.

| Secret | Key | Consumer |
|---|---|---|
| `signal-echo-runtime` | `postgres-url` | API runtime and authorized projection operations |
| `signal-echo-runtime` | `mongodb-uri` | Reviewed alert projection |
| `signal-echo-migration` | `postgres-url` | One-shot schema migration Job |

5. Review and apply the complete plan. Migration completion gates the Deployment. A new image revision replaces the migration Job and reruns the idempotent migration. Verify CoreDNS and the permitted database paths before enabling any client ingress.
6. Confirm the private HTTPS route and private DNS with the intranet gateway owner. Set `intranet_gateway` only to an approved gateway namespace and pod selector. Verify that a client on the intranet can reach the site and the API and that a client from the internet cannot reach that route or the origin. Confirm that the gateway itself does not forward the site from any public listener.

This workload opens egress to CoreDNS and the existing database pods on their service ports. The migration Job can reach PostgreSQL. The app can reach PostgreSQL and MongoDB. Maya availability and any additional egress follow the relevant integration delivery.

## Validate and operate

- Run `terraform fmt -check -recursive`, `terraform init -backend=false`, `terraform validate` and `terraform test` in this directory for credential-free validation. The tests use a mocked provider. Validate actual connectivity and network policy enforcement during rollout.
- Use synthetic inputs for anonymous guidance and official reporting links, a printable incident summary, and community submission, review and publication. Check idempotent submission in PostgreSQL and run the projection rebuild twice against the development databases. Verify one reviewed alert and confirm that private or pending reports never appear in the feed.
- For an ingress rollback, withdraw the private route and set `intranet_gateway` to `null`. For an application rollback, plan the prior reviewed ARM64 digest against the current schema. Manage any test data reset through the `ix-infra` owner and the development database identities.
