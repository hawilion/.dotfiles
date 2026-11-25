#!/usr/bin/env bash
set -euo pipefail

export BORG_PASSPHRASE="$(cat /run/secrets/borg_passphrase)"
export BORG_REPO="ssh://root@100.112.172.66/var/lib/borg-lenovo"
export BORG_RSH="ssh -i /etc/ssh/ssh_host_ed25519_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null"

send_alert() {
  local status="$1"
  local msg="$2"
  local title="Lenovo -> Llama Backup Success"
  if [ "$status" = "error" ]; then
    title="Lenovo -> Llama Backup FAILURE"
  else
    title="Lenovo -> Llama Backup SUCCESS"
  fi
  curl -s \
    -H "Title: $title" \
    -H "Tags: backup,lenovo,llama" \
    -d "$msg" \
    https://ntfy.sh/mike-lenovo-borg-to-llama || true
}

echo "Starting lenovo backup to llama..."
if borg create \
  --stats \
  --compression zstd \
  --exclude '/home/mike/.cache' \
  ::"lenovo-{now:%Y-%m-%d-%H%M%S}" \
  /home/mike \
  /etc/ssh/ssh_host_ed25519_key; then

  echo "Pruning old archives on llama..."
  borg prune \
    --list \
    --keep-daily 7 \
    --keep-weekly 4 \
    --keep-monthly 6 || true

  echo "Backup to llama succeeded."
  send_alert "info" "SUCCESS: Backup from lenovo to llama (100.112.172.66) completed successfully."
else
  echo "Backup to llama failed!" >&2
  send_alert "error" "FAILED: Backup from lenovo to llama encountered errors."
  exit 1
fi
