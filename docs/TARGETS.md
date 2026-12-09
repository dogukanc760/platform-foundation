# Private deployment contracts

Keep real environments in a separate private configuration repository or protected secret store. The public `catalog` is a synthetic example; do not replace it with customer data in a public fork.

Each deployment needs its own ID, namespace, verified Kubernetes context and `kube-system` UID, inventory, state owner and backend key. Multiple deployments can share an organization without sharing a state. One cluster stack and one Argo controller owner are allowed per cluster. A state must not independently own a namespace already owned by another deployment.

Copy the relevant `catalog/cutover/*.example.json` files outside the source tree. Populate actual values and attach evidence before setting any `verified` field. Documentation addresses, `.invalid` hosts and placeholder image digests are not deployment values. Backend storage must support TLS, versioning, encryption, IAM isolation and Terraform S3 lock files; backup the state encryption keys separately.

Use `tools/compile_target.py --catalog-root <private-catalog-root>` to assemble reviewed private inputs. The private catalog follows the example directory structure (`catalog/deployments`, `catalog/baselines`, `infra/customers`). The public runner source remains unchanged. Database host metadata and API credentials are distinct: runtime credentials are delivered through Vault/External Secrets, while explicit egress CIDRs are supplied when the database is addressed by DNS.

Compilation requires signed-release overlays for every enabled application and helper image. The release-policy templates list those images. Fill in the verified current version before allowing automatic selection. A test channel can be used in production without enabling CD; channel and automation are separate settings.

The target site selects shared component overrides. Disabling an installed component produces a destructive plan and requires a separate reviewed decommissioning procedure; the normal runner will reject it. Lightweight examples disable optional dashboards/log stacks. Keep the monitoring and log features needed by the actual incident-response design and verify their budgets.

External-secret contracts must include registry credentials, application credentials and any enabled alerting credentials. Cluster contracts include certificate-provider credentials, monitoring administrator access, cluster alert delivery and Argo repository credentials when those features are enabled. Supply a trusted Vault CA, per-cluster Kubernetes auth mount and namespace-bound role. Import existing credentials before switching ownership; never invent replacement encryption keys during migration.

The registry server is configurable. Application repositories are supplied through private tfvars and signed bundle policies; no organization-specific default repository is required. Host paths, credentials and plans are outside the public checkout.
