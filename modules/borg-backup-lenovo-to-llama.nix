{ config, pkgs, lib, ... }:
let
  sendAlert = ''
    send_alert() {
      local status="$1"
      local msg="$2"
      local title="Lenovo → Llama Backup SUCCESS"
      local priority="default"

      if [ "$status" = "error" ]; then
        priority="high"
        title="Lenovo → Llama Backup FAILED"
      fi

      ${pkgs.curl}/bin/curl -s \
        -H "Title: $title" \
        -H "Priority: $priority" \
        -H "Tags: backup,lenovo,llama" \
        -d "$msg" \
        https://ntfy.sh/mike-lenovo-borg-to-llama-backups || true
    }
  '';
in
{
  systemd.services.borg-backup-lenovo-to-llama = {
    description = "Automated Borg Backup for Lenovo (Remote to llama)";
    after = [ "network.target" "sops-nix.service" ];
    wants = [ "sops-nix.service" ];

    path = with pkgs; [ borgbackup openssh iputils coreutils curl netcat ];

    script = ''
      set -euo pipefail
      ${sendAlert}
      export BORG_PASSPHRASE="$(cat /run/secrets/borg_passphrase)"
      export BORG_REPO="ssh://root@100.112.172.66/var/lib/borg-lenovo"
      export BORG_RELOCATED_REPO_ACCESS_IS_OK="yes"
      export BORG_RSH="ssh -i /etc/ssh/ssh_host_ed25519_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null"

      # Check Tailscale IP reachability on SSH port 22
      if ! nc -z -w3 100.112.172.66 22; then
        echo "llama unreachable. Skipping remote backup." >&2
        send_alert "error" "WARNING: llama unreachable. Lenovo backup skipped."
        exit 0
      fi

      echo "Starting lenovo backup to llama..."
      if borg create \
        --stats \
        --compression zstd \
        --exclude '/home/mike/.cache' \
        ::"lenovo-{now:%Y-%m-%d-%H%M%S}" \
        /home/mike/Documents \
        /home/mike/.dotfiles; then

        echo "Pruning old archives on llama..."
        borg prune \
          --list \
          --keep-daily 7 \
          --keep-weekly 4 \
          --keep-monthly 6 || true

        echo "Backup to llama succeeded."
        send_alert "info" "SUCCESS: Remote backup to llama completed."
      else
        echo "Backup to llama failed!" >&2
        send_alert "error" "FAILED: Remote backup to llama failed."
        exit 1
      fi
    '';

    serviceConfig = {
      Type = "oneshot";
      User = "root";
    };
  };

  systemd.timers.borg-backup-lenovo-to-llama = {
    description = "Automated Borg Backup for Lenovo to Llama Daily at 3:15 PM";
    timerConfig = {
      OnCalendar = "*-*-* 15:15:00";
      Persistent = true;
      Unit = "borg-backup-lenovo-to-llama.service";
    };
    wantedBy = [ "timers.target" ];
  };
}
