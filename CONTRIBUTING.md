# Contributing

Run `bash ci/validate.sh` with the documented pinned tools and an external cache. Add behavior tests for changed policy or safety boundaries. Do not include real customer contracts, registry credentials, inventories, state, logs or private hostnames in fixtures. Keep image selection, sync policy, topology and environment independent.

Changed default/profile contracts require explicit review and regeneration of the synthetic profile lock. Do not weaken a failing test by certifying an unverified target. Document destructive transitions and avoid introducing a second controller for an existing resource.
