#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
BACKUP="$DIR/backups/v1"
PLIST="$HOME/Library/LaunchAgents/com.example.gatepass.plist"
UID_NUM="$(id -u)"

if [ ! -d "$BACKUP" ]; then
  echo "Backup directory not found: $BACKUP" >&2
  exit 1
fi

echo "Stopping LaunchAgent (if running)..."
launchctl bootout "gui/$UID_NUM" "$PLIST" 2>/dev/null || true

echo "Restoring V1 Python scripts and history.json..."
for f in outpass.py login.py authenticated.py check_overlap.py fill_form.py inspect_form.py inspect_records.py explore.py history.json; do
  if [ -f "$BACKUP/$f" ]; then
    cp -p "$BACKUP/$f" "$DIR/$f"
  fi
done

if [ -f "$BACKUP/com.example.gatepass.plist" ]; then
  cp -p "$BACKUP/com.example.gatepass.plist" "$PLIST"
  echo "Restored LaunchAgent plist (NOT auto-started). To start V1 manually:"
  echo "  launchctl bootstrap gui/$UID_NUM $PLIST"
fi

echo "Rollback files restored. Note: auth.json was left untouched."
echo "V2 files in gatepass/, macos/, bin/, tests/, state.json remain on disk for inspection."
