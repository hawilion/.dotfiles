#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/scan"
LAST_DIR_FILE="$STATE_DIR/last_dir"
DEFAULT_DIR="$HOME/Documents/scans"
DEVICE="airscan:e0:Brother MFC-L2710DW series"

if [ "${1:-}" = "--reset-dir" ]; then
  rm -f "$LAST_DIR_FILE"
  echo "Reset scan directory to $DEFAULT_DIR"
  exit 0
fi

if [ -r "$LAST_DIR_FILE" ]; then
  LAST_DIR="$(<"$LAST_DIR_FILE")"
  [ -n "$LAST_DIR" ] && DEFAULT_DIR="$LAST_DIR"
fi

DEFAULT_FILE="scan_$(date +%Y%m%d_%H%M%S).pdf"

if [ -n "${1:-}" ]; then
  OUTPUT="$1"
else
  read -r -e -p "Directory [$DEFAULT_DIR]: " USER_DIR
  DIR="${USER_DIR:-$DEFAULT_DIR}"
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

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ "$FORCE_FLATBED" = "flatbed" ]; then
  echo "Scanning directly from Flatbed..."
  scanimage -d "$DEVICE" --resolution 300 --format=tiff -o "$TMP_DIR/page-001.tif"
else
  echo "Attempting to scan from ADF (Brother MFC-L2710DW)..."
  if ! scanimage -d "$DEVICE" --source "ADF" --resolution 300 --format=tiff --batch="$TMP_DIR/page-%03d.tif" 2>/dev/null; then
    rm -f "$TMP_DIR"/page-*.tif
  fi

  if ! compgen -G "$TMP_DIR/page-*.tif" >/dev/null; then
    echo "ADF is empty. Falling back to Flatbed..."
    scanimage -d "$DEVICE" --resolution 300 --format=tiff -o "$TMP_DIR/page-001.tif"
  fi
fi

shopt -s nullglob
PAGES=("$TMP_DIR"/page-*.tif)
shopt -u nullglob

if [ "${#PAGES[@]}" -eq 0 ]; then
  echo "No scanned pages were captured." >&2
  exit 1
fi

echo "Combining pages into $OUTPUT..."
magick "${PAGES[@]}" -density 300 -compress jpeg -quality 85 "$OUTPUT"

mkdir -p "$STATE_DIR"
cd "$(dirname "$OUTPUT")" && pwd > "$LAST_DIR_FILE"

echo "Saved scan to: $OUTPUT"
