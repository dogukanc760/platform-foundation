# Publishing source safely

Publish only this repository or the archive generated from it. Runtime caches, customer contracts, secret stores, state, kubeconfigs, signed plans and image archives belong outside the source tree. No prior repository history is required.

`tools/publication_check.py` rejects private artifacts, personal absolute paths, non-documentation private network addresses, private-key material and symlinks. For an organization-specific audit, supply an external JSON word list using `PLATFORM_PRIVATE_DENYLIST`; the terms are not committed or printed in the report. This structural check is complemented by Gitleaks. Automated scans support review; they are not a proof that arbitrary future prose is anonymous.

Before release, run the complete validation workflow and the secret scanner. Use `tools/package_release.py --out <external-directory>` to create an archive with only source files and a relative-path SHA-256 manifest. It rejects publication hygiene failures. Review the archive file list before uploading. Example registries, domains and addresses are deliberately non-production placeholders.

The repository contains an MIT license and a sample CODEOWNERS file. Configure your repository ownership, branch protection, required reviews, vulnerability-reporting channel and release-signing identity before enabling privileged automation. The supplied CI has read-only repository permissions and no production secrets; its hosted execution is separate from local verification.

When updating provider versions, refresh each Terraform root's lock file with `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64` after initializing its modules. Commit the resulting hashes for both the Linux CI runner and Apple Silicon development environment. Validation intentionally retains `-lockfile=readonly`; do not bypass checksum verification to resolve a platform mismatch.
