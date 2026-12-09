# Acceptance and recovery

Local tests demonstrate configuration invariants, not production availability. Record evidence per deployment and reject promotion when a required check fails.

| Scenario | Required result |
|---|---|
| Single-node maintenance | Declared maintenance outage; durable data and credentials restored within the chosen RTO/RPO |
| HA node loss | API/UI/ingress continue under the agreed error and latency budget; database, cache and storage behavior measured |
| Bad image or readiness | Bounded rollout; previous healthy capacity retained where topology permits; no scale-to-zero loop |
| Database outage | Readiness sheds traffic; liveness does not create a database-triggered restart storm; retries and connection budget remain bounded |
| CPU, PID, logs, disk and traffic pressure | Quotas and limits hold; node/system headroom survives; alerts reach an operator |
| Vault, registry, Git or management outage | Existing workloads behave predictably; deployment and rotation failures are visible; no invented secret fallback |
| Stateful rollback | Application compatibility and schema rollback explicitly reviewed; restoring a pod is not treated as restoring a database |
| Target mismatch | Wrong cluster UID, state owner, namespace or changed saved plan is rejected |

`tools/capacity.py` calculates conservative aggregate requests, rollout surge and declared termination/job concurrency, including an N-1 capacity check. Supply rendered workloads and reviewed node allocations. It does not prove scheduler placement, latency, storage durability or real workload load; those require the acceptance scenarios above.

The etcd backup path requires an off-node NFS/CIFS mount, `age` recipient, bounded retention and reviewed recovery reference. It validates the snapshot, includes PKI and sealed-secret recovery keys, encrypts before writing off-node and emits a completion metric only after success. Age private keys must not be stored beside the backup.

Velero uses a checksum-verified binary, digest-pinned plugin, HTTPS object storage, explicit namespaces and bounded backup operations. Verify object retention/immutability and restore the application's data in an isolated environment. For Vault, export Raft snapshots using scoped backup credentials, encrypt and copy them off-node, and rehearse unseal plus recovery separately. State, PKI, application volumes and external databases each need their own recovery evidence.

No automatic destructive chaos tests run against an unverified cluster. Perform node/network failure and restore exercises in an isolated pilot before approving a customer wave. A single machine cannot provide continuity through the loss of that machine; the supported guarantee is bounded operation and tested recovery.
