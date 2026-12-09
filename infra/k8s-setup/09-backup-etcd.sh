#!/usr/bin/env bash
set -euo pipefail
umask 077
if [[ "${1:-}" == --install-timer ]]; then
  test -f /etc/platform/backup.env
  cat >/etc/systemd/system/platform-etcd-backup.service <<'UNIT'
[Unit]
Description=Encrypted off-node Platform recovery backup
After=network-online.target
[Service]
Type=oneshot
EnvironmentFile=/etc/platform/backup.env
ExecStart=/usr/local/sbin/platform-etcd-backup.sh
TimeoutStartSec=1800
UMask=0077
Nice=10
IOSchedulingClass=idle
NoNewPrivileges=true
UNIT
  cat >/etc/systemd/system/platform-etcd-backup.timer <<'UNIT'
[Unit]
Description=Daily Platform recovery backup
[Timer]
OnCalendar=*-*-* 02:30:00
RandomizedDelaySec=600
Persistent=true
[Install]
WantedBy=timers.target
UNIT
  systemctl daemon-reload
  systemctl enable --now platform-etcd-backup.timer
  exit 0
fi
: "${BACKUP_MOUNT:?Dedicated off-node mount required}"
: "${AGE_RECIPIENT:?Offline recovery public recipient required}"
: "${DEPLOYMENT_ID:?Deployment identity required}"
[[ "$DEPLOYMENT_ID" =~ ^[a-z][a-z0-9-]{0,62}$ ]]
RETENTION_DAYS="${RETENTION_DAYS:-14}"
[[ "$RETENTION_DAYS" =~ ^[0-9]+$ ]] && (( RETENTION_DAYS >= 7 ))
for tool in age etcdctl etcdutl findmnt mountpoint flock tar kubectl; do command -v "$tool" >/dev/null; done
mountpoint -q "$BACKUP_MOUNT"
case "$(findmnt -n -o FSTYPE --target "$BACKUP_MOUNT")" in nfs|nfs4|cifs) ;; *) echo 'An off-node NFS/CIFS mount is required' >&2; exit 2;; esac
exec 9>/run/platform-backup.lock
flock -n 9 || exit 1
[[ "$(findmnt -n -o FSTYPE --target /run)" == tmpfs ]]
stage="$(mktemp -d /run/platform-backup.XXXXXXXX)"
trap 'rm -rf -- "$stage"' EXIT
PKI=/etc/kubernetes/pki/etcd
ETCDCTL_API=3 etcdctl snapshot save "$stage/etcd.db" --endpoints=https://127.0.0.1:2379 --cacert="$PKI/ca.crt" --cert="$PKI/server.crt" --key="$PKI/server.key" >/dev/null
etcdutl snapshot status "$stage/etcd.db" --write-out=json >"$stage/snapshot-status.json"
kubectl --kubeconfig=/etc/kubernetes/admin.conf --request-timeout=30s get secrets -n kube-system -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml >"$stage/sealed-secrets.yaml"
tar czf "$stage/pki.tgz" -C /etc/kubernetes pki
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
dest="$BACKUP_MOUNT/$DEPLOYMENT_ID"
mkdir -p "$dest"
archive="$dest/platform-recovery-$stamp.tar.age"
tar cf - -C "$stage" . | age -r "$AGE_RECIPIENT" -o "$archive.partial"
test -s "$archive.partial"
sync "$archive.partial"
mv "$archive.partial" "$archive"
sha256sum "$archive" >"$archive.sha256"
find "$dest" -maxdepth 1 -type f -name 'platform-recovery-*.tar.age*' ! -name '*.partial' -mtime +"$RETENTION_DAYS" -delete
metrics=/var/lib/node_exporter/textfile_collector
mkdir -p "$metrics"
printf 'platform_etcd_backup_last_success_timestamp_seconds %s\n' "$(date +%s)" >"$metrics/platform_etcd_backup.prom.tmp"
mv "$metrics/platform_etcd_backup.prom.tmp" "$metrics/platform_etcd_backup.prom"
echo 'Encrypted off-node backup written; restore verification is a separate acceptance gate.'
