#!/usr/bin/env bash
# swap.sh — mutually exclusive VRAM holder for the RTX 3090 (host: llama)
# usage: swap.sh <big|vision|status>
#   big    -> qwen4-35b-a3b via llama-server  (:8081)
#   vision -> qwen3-vl:8b via ollama          (:11434)
#   status -> show GPU + container state (no changes)
set -euo pipefail

LOCK=/run/lock/models-swap.lock

# Per-target readiness timeouts (seconds). Big model = ~18GB from NVMe into VRAM.
wait_for() {
  local url="$1" label="$2" timeout="${3:-60}" i
  for i in $(seq 1 "$timeout"); do
    if curl -sf "$url" >/dev/null; then
      echo "$label ready after ${i}s"
      return 0
    fi
    sleep 1
  done
  echo "$label did not come up within ${timeout}s" >&2
  return 1
}

container_exists() {
  docker inspect -f '{{.State.Running}}' "$1" >/dev/null 2>&1
}

stop_container() {
  # Idempotent: fine if it's already stopped or absent.
  docker stop "$1" >/dev/null 2>&1 || true
}

start_container() {
  container_exists "$1" || {
    echo "container '$1' not found — is the llama-stack compose project up?" >&2
    exit 1
  }
  docker start "$1" >/dev/null
}

vram_report() {
  nvidia-smi --query-gpu=memory.used,memory.total \
    --format=csv,noheader | sed 's/^/VRAM used,total: /'
}

# Serialize invocations: systemd Conflicts= covers unit-level exclusion,
# this also guards manual runs racing a systemd-triggered swap.
exec 9>"$LOCK"
if ! flock -n 9; then
  echo "another swap is already in progress" >&2
  exit 1
fi

case "${1:-}" in
  big)
    vram_report
    stop_container ollama
    start_container llama-server
    wait_for http://localhost:8081/health  "llama-server" 180
    vram_report
    ;;
  vision)
    vram_report
    stop_container llama-server
    start_container ollama
    wait_for http://localhost:11434/api/tags "ollama" 90
    vram_report
    ;;
  status)
    vram_report
    docker ps --format 'table {{.Names}}\t{{.Status}}' \
      --filter name=llama-server --filter name=ollama
    ;;
  *)
    echo "usage: $0 <big|vision|status>" >&2
    exit 1
    ;;
esac
