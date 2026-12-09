#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
for tool in python3 terraform helm ansible-playbook; do command -v "$tool" >/dev/null; done
unset KUBECONFIG VAULT_TOKEN AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN
exec python3 tools/check_local.py
