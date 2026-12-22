#!/usr/bin/env bash
set -euo pipefail

DEFAULT_DIR="$HOME/Documents/scans"
DEFAULT_FILE="scan_$(date +%Y%m%d_%H%M%S).pdf"
DEFAULT_PATH="$DEFAULT_DIR/$DEFAULT_FILE"

if [ -n "${1:-}" ]; then
  OUTPUT="$1"
else
  read -r -e -p "Save path [$DEFAULT_PATH]: " USER_OUTPUT
  OUTPUT="${USER_OUTPUT:-$DEFAULT_PATH}"
fi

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
