#!/usr/bin/env python3
"""
kb_dupes.py — list every Open WebUI KB, group files by filename, flag duplicates.
Read-only: no DELETE calls are ever made.

Usage:
  export OWUI_KEY='your-api-key'
  export OWUI_URL='http://llama:3000'   # adjust host/port
  python3 kb_dupes.py
"""

import json
import os
import sys
import urllib.request
import urllib.error
from collections import defaultdict

BASE = os.environ.get("OWUI_URL", "http://llama:3000").rstrip("/")
KEY = os.environ.get("OWUI_KEY", "")

def api_get(path):
    req = urllib.request.Request(BASE + path, headers={"Authorization": f"Bearer {KEY}"})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        print(f"  !! HTTP {e.code} on {path}: {e.read().decode()[:200]}", file=sys.stderr)
        return None

def list_kb_files(kb_id):
    """Fetch all files in a KB, paginating with skip if the endpoint supports it."""
    files, skip = [], 0
    while True:
        data = api_get(f"/api/v1/knowledge/{kb_id}/files?skip={skip}&limit=100")
        if data is None:
            return files
        items = data.get("items", data) if isinstance(data, dict) else data
        if not isinstance(items, list) or not items:
            break
        files.extend(items)
        if isinstance(data, dict) and len(items) == 100:
            skip += 100
        else:
            break
    return files

def fname(f):
    """Filename from whatever shape the file entry has."""
    if isinstance(f, dict):
        meta = f.get("meta") or {}
        if isinstance(meta, str):
            try: meta = json.loads(meta)
            except Exception: meta = {}
        return f.get("name") or f.get("filename") or meta.get("name") or f.get("id", "<unknown>")
    return str(f)

def fsize(f):
    if isinstance(f, dict):
        meta = f.get("meta") or {}
        if isinstance(meta, str):
            try: meta = json.loads(meta)
            except Exception: meta = {}
        return f.get("size") or f.get("num") or meta.get("size", "?")
    return "?"

def main():
    if not KEY:
        sys.exit("Set OWUI_KEY first.")

    kbs = api_get("/api/v1/knowledge/")
    if kbs is None:
        sys.exit("Could not list KBs — check OWUI_URL/OWUI_KEY.")
    kb_items = kbs.get("items", kbs) if isinstance(kbs, dict) else kbs

    # name -> list of (kb_name, file_id, size)
    by_name = defaultdict(list)
    kb_file_count = {}

    for kb in kb_items:
        kb_id, kb_name = kb.get("id"), kb.get("name", "<unnamed>")
        files = list_kb_files(kb_id)
        kb_file_count[kb_name] = len(files)
        for f in files:
            by_name[fname(f)].append((kb_name, f.get("id", "?") if isinstance(f, dict) else "?", fsize(f)))

    print("=== File counts per KB ===")
    for name, count in sorted(kb_file_count.items()):
        print(f"  {count:5d}  {name}")

    dupes = {n: locs for n, locs in by_name.items() if len(locs) > 1}
    print(f"\n=== Duplicate filenames: {len(dupes)} ===")
    if not dupes:
        print("  (none found by exact filename match)")
    for name in sorted(dupes):
        print(f"\n  {name}  x{len(dupes[name])}")
        for kb_name, file_id, size in sorted(dupes[name]):
            print(f"    kb={kb_name:<30} id={file_id}  size={size}")

    # Sanity check: your episode 14 has a typo ('bioenergertic'), so also
    # show any filename containing a misspelling to eyeball near-dupes.
    sus = [n for n in by_name if "bioenergertic" in n.lower()]
    if sus:
        print("\n=== Filenames with known typo (eyeball for near-dupes) ===")
        for n in sorted(sus):
            print(f"  {n}")

    print(f"\nTotal distinct filenames: {len(by_name)}")

if __name__ == "__main__":
    main()
