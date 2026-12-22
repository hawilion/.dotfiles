#!/usr/bin/env bash
set -euo pipefail
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/scan"
LAST_DIR_FILE="$STATE_DIR/last_dir"
DEFAULT_DIR="$HOME/Documents/scans"

if [ -r "$LAST_DIR_FILE" ]; then
  LAST_DIR="$(<"$LAST_DIR_FILE")"
  [ -n "$LAST_DIR" ] && DEFAULT_DIR="$LAST_DIR"
fi

DEFAULT_FILE="scan_$(date +%Y%m%d_%H%M%S).pdf"
USE_PICKER=0

if [ "${1:-}" = "--gui" ] || [ "${1:-}" = "-g" ]; then
  USE_PICKER=1
  shift
fi

if [ -n "${1:-}" ]; then
  OUTPUT="$1"
else
  if command -v fzf >/dev/null 2>&1; then
    DIR="$(
      {
        printf '%s\n' "$DEFAULT_DIR" "$HOME/Documents/scans"
        find "$HOME/Documents" "$HOME/Desktop" -maxdepth 3 -type d 2>/dev/null
      } | sort -u | fzf --height=40% --reverse --prompt="Scan dir> " --query="$DEFAULT_DIR" || true
    )"
    DIR="${DIR:-$DEFAULT_DIR}"
  else
    read -r -e -p "Directory [$DEFAULT_DIR]: " USER_DIR
    DIR="${USER_DIR:-$DEFAULT_DIR}"
  fi
  DIR="${DIR/#\~/$HOME}"

  read -r -e -p "Filename [$DEFAULT_FILE]: " USER_FILE
  FILE="${USER_FILE:-$DEFAULT_FILE}"
  FILE="${FILE/#\~/$HOME}"

  if [[ "$FILE" == */* ]]; then
    OUTPUT="$FILE"
  else
    OUTPUT="$DIR/$FILE"
  fi
fi

case "$OUTPUT" in
  *.pdf|*.PDF) ;;
  *) OUTPUT="${OUTPUT}.pdf" ;;
esac

mkdir -p "$(dirname "$OUTPUT")"

FORCE_FLATBED="${2:-}"

DEVICE="airscan:e0:Brother MFC-L2710DW series"

TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

if [ "$FORCE_FLATBED" = "flatbed" ] || [ "$FORCE_FLATBED" = "-f" ]; then
   echo "Scanning directly from Flatbed..."
   scanimage -d "$DEVICE" \
     --source "Flatbed" \
     --format=tiff \
     --resolution 300 > "$TMPDIR/page_0001.tif"
else
   echo "Attempting to scan from ADF (Brother MFC-L2710DW)..."
   if scanimage -d "$DEVICE" \
        --source "ADF" \
        --format=tiff \
        --resolution 300 \
        --batch="$TMPDIR/page_%04d.tif" 2>/dev/null; then
      if [ -n "$(ls -A "$TMPDIR"/page_*.tif 2>/dev/null)" ]; then
        echo "ADF scan successful."
      else
        OUT_OF_PAPER=1
      fi
   else
      OUT_OF_PAPER=1
   fi

   if [ "${OUT_OF_PAPER:-0}" -eq 1 ]; then
      echo "ADF is empty. Falling back to Flatbed..."
      scanimage -d "$DEVICE" \
        --source "Flatbed" \
        --format=tiff \
        --resolution 300 > "$TMPDIR/page_0001.tif"
   fi
fi

if [ -z "$(ls -A "$TMPDIR"/page_*.tif 2>/dev/null)" ]; then
  echo "Error: No pages found from ADF or Flatbed."
  exit 1
fi

echo "Combining pages into $OUTPUT..."
magick "$TMPDIR"/page_*.tif "$OUTPUT"

echo "Saved scan to: $OUTPUT"
mkdir -p "$STATE_DIR"
cd "$(dirname "$OUTPUT")" && pwd > "$LAST_DIR_FILE"
