# Platform Foundation

A vendor-neutral reference platform for private networks: Ansible machine lifecycle, isolated Terraform stacks, Git-based plan/apply, scoped secrets and workload release policies.

This repository contains **synthetic examples only**. Application images use `registry.example.invalid`, network examples use documentation address ranges, and target bindings start unverified. Supply your own application artifacts and private deployment contracts. No customer inventory, company registry, credentials, historical reports or prior Git history belong in this repository.

## Architecture

```mermaid
flowchart LR
  Git[Reviewed Git change] --> Atlantis[Atlantis: saved plan and apply]
  Atlantis --> Cluster[Cluster Terraform state]
  Atlantis --> Tenant[Tenant Terraform state]
  Semaphore[Semaphore: fixed job templates] --> Ansible[Ansible: bootstrap, maintenance, upgrade, backup]
  Ansible --> Nodes[Machines]
  Rancher[Rancher: cluster operations] --> Nodes
  Vault[Vault] --> ESO[External Secrets]
  ESO --> Secrets[Namespace-scoped Secrets]
  Releases[Signed release bundles] --> Policy[Per-workload policy]
  Policy --> Argo[Argo CD or reviewed Terraform Helm release]
```

The management plane is shared infrastructure, not a mandatory installation on every small customer machine. Rancher manages clusters; Atlantis manages Terraform changes; Semaphore executes reviewed Ansible jobs. Each Kubernetes object has one owner.

## Layout

| Directory | Purpose |
|---|---|
| `infra/stacks/cluster` | Shared ingress, certificates, observability and cluster services |
| `infra/stacks/customer` | Namespace, quotas, sample workloads and release policy |
| `infra/stacks/management` | Rancher, Atlantis, Vault, External Secrets and Semaphore |
| `ansible` | Machine preparation, CNI, workers, resource boundaries, maintenance and recovery |
| `infra/helm` | Illustrative API, UI, cache and integration workloads |
| `catalog` | Four synthetic deployment contracts and private-input templates |
| `tools` | Validation, trusted runner, release verification, secret contracts and migration helpers |
| `management` | Checksum-locked upstream charts, runner build definition and site example |

The combined `infra` root is retained for state-transition compatibility. Managed deployments use the three separate stack roots.

## Validate locally

Use Python 3.12+ for the complete toolchain. The Python-only contract tests also work with Python 3.9+.

```sh
python3 -m venv .venv
. .venv/bin/activate
pip install -r tools/requirements.txt ansible-core==2.21.1
export PLATFORM_CACHE_DIR="${TMPDIR:-/tmp}/platform-validation"
export PLATFORM_CHART_CACHE="$PLATFORM_CACHE_DIR/charts"
export ANSIBLE_LOCAL_TEMP="$PLATFORM_CACHE_DIR/ansible"
export PYTHONDONTWRITEBYTECODE=1
ansible-galaxy collection install -r ansible/requirements.yml
python tools/bootstrap_tools.py --bin-dir "$PLATFORM_CACHE_DIR/bin"
export PATH="$PLATFORM_CACHE_DIR/bin:$PATH"
python tools/cache_charts.py --cache "$PLATFORM_CHART_CACHE"
bash ci/validate.sh
```

Tool and chart installation requires network access or a prepopulated intranet mirror. The checks use backend-disabled Terraform validation, mocked provider tests, Helm rendering and Ansible syntax checks. They do not apply infrastructure or contact customer clusters. Reports stay in the external cache. The GitHub Actions workflow uses the same checks with no production credentials.

## Deployment profiles

* **Single machine:** bounded resources, no compulsory management stack, maintenance outage explicitly acknowledged, encrypted off-node recovery.
* **HA application:** multiple API/UI/edge replicas, independent failure domains, surge capacity, verified external HA cache, database and storage recovery evidence. Replica count alone never certifies HA.
* **Mixed release policy:** test/standard image channel is independent of environment; each workload has manual/automatic selection and sync, freeze, prune and self-heal controls.
* **Integration sample:** a single-instance stateful example with `Recreate` updates. It is not advertised as HA or zero downtime. Host networking and privileged execution are off. MongoDB authentication requires an existing Secret; the application must receive matching connection settings through its runtime Secret.

The sample images are placeholders, not included applications. API health paths, ports, environment variables and persistence paths form an example adapter contract. Replace them deliberately for your workload; do not expect a placeholder image to run.

## Safety properties

The runner verifies a live cluster UID against a private binding, isolates state keys and runtime directories, locks S3 state, and applies only the reviewed binary plan whose source, binding and input hashes still match. Destructive changes are rejected by the normal path. An unreviewed Terraform PR is executable code: privileged planning must require trusted review, scoped credentials and protected runner configuration.

Release preparation verifies a signed bundle, image repositories, complete digest coverage, channel, version interval, quality declarations and rollback approval. A signature establishes the trusted signer's attestation; it does not replace independent image scanning. Failed rollout automation stops instead of scaling the application to zero.

Read [operations and ownership](docs/OPERATIONS.md), [private target inputs](docs/TARGETS.md), [recovery acceptance](docs/ACCEPTANCE.md) and [publishing](docs/PUBLISHING.md) before adopting the reference implementation.

## License

MIT. Upstream tools, charts and container images retain their own licenses. Dependency archives and images are not bundled in source releases.
