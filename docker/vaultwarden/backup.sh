#!/bin/bash
# =============================================================================
# Nightly Vaultwarden backup: a consistent copy of the database (sqlite .backup,
# safe while running) plus attachments, sends and keys, as a dated .tar.gz.
# Keeps 30 days. Cron in CT 201 (crontab -e):
#   30 3 * * * /opt/homelab/docker/vaultwarden/backup.sh >/dev/null 2>&1
# =============================================================================
set -euo pipefail
SRC="${SRC:-/opt/stacks/vaultwarden}"
DEST="${DEST:-/srv/data/backups/vaultwarden}"
KEEP_DAYS="${KEEP_DAYS:-30}"

[ -f "$SRC/db.sqlite3" ] || { echo "No database at $SRC/db.sqlite3"; exit 1; }
mkdir -p "$DEST"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sqlite3 "$SRC/db.sqlite3" ".backup '$work/db.sqlite3'"
[ "$(sqlite3 "$work/db.sqlite3" 'PRAGMA integrity_check;')" = "ok" ] || { echo "Backup copy failed integrity check"; exit 1; }
for f in attachments sends config.json rsa_key.pem rsa_key.pub.pem rsa_key.der; do
  [ -e "$SRC/$f" ] && cp -a "$SRC/$f" "$work/"
done

out="$DEST/vaultwarden-$(date +%F_%H%M).tar.gz"
tar -czf "$out.part" -C "$work" . && mv "$out.part" "$out"
chmod 600 "$out"
find "$DEST" -name 'vaultwarden-*.tar.gz' -mtime +"$KEEP_DAYS" -delete
echo "Backup written: $out ($(du -h "$out" | cut -f1))"
