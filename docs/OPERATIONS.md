# Operations and ownership

## Management bootstrap

Provide a management Kubernetes cluster, internal DNS/PKI, persistent storage, an S3-compatible state service and external PostgreSQL for Semaphore. HA requires independent failure domains and an appropriate storage design. A single-node management installation is explicitly a non-HA profile.

`tools/management.py` compiles site-specific values and verifies all chart archives against `management/charts.lock.json`. The management stack uses those local archives. Certificates depend on a pre-existing trusted cert-manager ClusterIssuer. Supply required private Secrets and CA ConfigMaps before applying Helm releases; neither fake credentials nor root tokens are embedded in values.

Atlantis requires `atlantis-vcs`, `platform-target-bindings`, `platform-target-inputs`, `platform-kubeconfigs`, `platform-state-access` and `platform-ca-bundle`. Its kubeconfigs are mounted under `/run/platform/kubeconfigs`; bindings must reference those paths. Scope state credentials and Kubernetes roles to each runner trust boundary. The pod does not automatically mount its management-cluster ServiceAccount token. For private PKI, the CA bundle must contain all required internal and public roots.

Build the trusted runner using `management/runner/Dockerfile` from a reviewed digest-pinned base containing Python 3.11+, Git and CA roots. Supply checksum-verified Linux `atlantis`, `terraform`, `kubectl`, `helm` and `cosign` binaries in `dist/`. Build, scan and sign in the trusted build environment; insert the resulting digest into the management site file. A runnable production runner image is an environment artifact and is not included in this source package.

Vault starts sealed. Initialization/unseal or an approved auto-unseal integration is a separate privileged bootstrap operation. Store recovery shares offline, enable audit devices, configure scoped auth roles and test recovery before workload cutover. Sealed Vault startup is not silently reported as usable secret delivery. Rancher and Semaphore identity-provider enrollment, administrator removal, MFA, RBAC and webhook/network reachability must be completed against the actual identity provider.

Atlantis and Semaphore intentionally use one active instance in this reference configuration. Durable storage and rescheduling improve recovery but do not make their control-plane workflows continuously available. Existing customer workloads must continue independently when these management tools are unavailable.

## Review, plan and apply

The protected server-side Atlantis workflow calls `/opt/platform/bin/atlantis-entry` (see the generated entrypoint path in the runner definition). Repository overrides, custom PR workflows, fork PRs and fleet-wide autoplan are disabled. Generate projects explicitly for the private target registry; do not publish customer project lists.

Use `tools/runner.py plan` with an explicit public-source root, private binding, deployment ID, stack, inputs and a fresh external run directory. It verifies cluster identity before planning. Review `plan-record.json`; the normal path rejects deletions and replacements. `apply` requires the exact allowed plan SHA-256 and rechecks inputs, source and target. Health checks are explicit deployment names; failed checks stop and leave an audit record. Database rollback is never inferred from an application rollout failure.

Argo applications use a namespace-scoped AppProject, reviewed repository and immutable Git revision. Repository credentials are external Secrets. Manual/automatic sync, self-heal and prune are independent. When moving from Terraform Helm or another controller, stop the old writer and transfer ownership; never leave two controllers writing one object.

## Machines and jobs

`tools/jobs.py` generates fixed Semaphore template inputs using a reviewed Git commit, explicit project/inventory/environment IDs and fixed playbooks. Argument overrides and autorun are disabled. Store SSH credentials and change/recovery evidence in the protected environment; do not pass secrets in command-line extra-vars.

Ansible provides bootstrap, worker join, CNI, kubelet PID/log/disk bounds, serial maintenance, exact-version Kubernetes upgrades and encrypted backup configuration. Inventory must put the initial control-plane node first for upgrades. A failed drain or readiness check stops the sequence. IP pools and artifact checksums must be provided explicitly. Host-key checking is enabled.

## State, secret and ingress transitions

`tools/state_split.py` operates only on an exported private local state snapshot. It preserves the source and records output hashes; it never pulls or pushes state. Freeze writers, preserve state lineage/serial and backup credentials, compare every moved address, then perform a separately approved backend import. State snapshots and plans can contain secrets even after external-secret adoption.

Turning off Terraform-managed Secrets while they remain in state would delete them. First populate and verify the external secret target, then deliberately remove the old ownership binding without deleting the live Secret. Retain original credential values and recovery material. Fresh installs do not need this transfer.

Traefik is staged with a distinct ingress class, checksum-locked chart and bounded global request/concurrency/body controls. Existing NGINX annotations require compatibility testing: regex paths, rewrites, WebSockets, body limits, TLS, client IPs and rate limits. Preserve the old traffic path until these pass. Removing the old release is a separate destructive transition. Reference: [upstream migration documentation](https://doc.traefik.io/traefik/migrate/nginx-to-traefik/).

## Application packages

`tools/package.py` renders only explicitly selected resources, enforces the resource allowlist and existing namespace, rejects inline runtime credentials and requires pinned images and resource bounds. It never performs blanket apply, pruning or data migration. Jobs and host access require separate explicit review. This is also the extension point for workloads other than the illustrative charts.

## Signed release preparation

`tools/release.py --policy PRIVATE_POLICY --bundle RELEASE_JSON --signature SIGSTORE_BUNDLE --trusted-key PUBLIC_KEY --trusted-root TRUSTED_ROOT_JSON --out NEW_PRIVATE_DIRECTORY --mode manual --review-id CHANGE_ID` verifies before producing an overlay. `--signature` is a Sigstore JSON bundle, not a detached signature. Use a reviewed Cosign release supporting `verify-blob --bundle --key --trusted-root` (the v3.0.3 CLI documents this interface). The key, trust root and release policy must come from protected operator configuration, never the candidate release or its pull request.

For intranets, import the independently verified public key and Sigstore trust root through the approved artifact mirror. The signature bundle must include the transparency-log evidence required by Cosign; private Sigstore infrastructure can supply that evidence. Verification does not disable transparency-log or certificate checks. Missing evidence or an unavailable required service fails closed. Enforce runner egress policy separately. The helper snapshots all input bytes and records their hashes, so it consumes the exact payload it verified. Test the selected signer, Cosign binary and trust material in the target environment before enabling release automation.

Reference: [Cosign verification CLI](https://github.com/sigstore/cosign/blob/v3.0.3/doc/cosign_verify-blob.md).

## Kubelet policy during upgrades

Kubeadm replaces the local kubelet configuration during upgrades. The upgrade playbook reapplies the shared `node-limits` policy after kubeadm and package installation, before the explicit kubelet restart. Package service restarts are suppressed during that installation. The same policy includes resource reservations, eviction and image-GC thresholds, PID and log limits, and bounded parallel image pulls. Bootstrap uses this policy as well.

The node remains cordoned until readiness succeeds and the running kubelet's `configz` matches every policy field. A mismatch or unavailable configuration endpoint fails the upgrade instead of uncordoning. The administrative kubeconfig must permit the node proxy request. Node-specific policy overrides remain inventory inputs. This is an explicit post-kubeadm reconciliation strategy; running kubeadm manually bypasses it and requires the same reconciliation and verification before returning a node to service.
