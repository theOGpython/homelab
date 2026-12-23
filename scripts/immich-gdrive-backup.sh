#!/bin/bash
# =============================================================================
# Nightly Immich backup to Google Drive (rclone).
#
# Copies your originals and Immich's own database dumps; skips thumbnails and
# transcoded videos (Immich rebuilds those). Files you delete in Immich are
# kept in Drive under deleted/<date>/ for KEEP_DELETED_DAYS before going.
# Stops after MAX_HOURS so a big first upload spreads over several nights.
# Sends a Telegram message with the result (uses the n8n bot token).
#
# Cron in CT 201 (crontab -e):
#   0 3 * * * bash /opt/homelab/scripts/immich-gdrive-backup.sh >> /var/log/immich-gdrive-backup.log 2>&1
# Options (environment): REMOTE (default gdrive:Immich), MAX_HOURS (4), BWLIMIT (0 = no limit,
#   e.g. 2M), KEEP_DELETED_DAYS (30), DRY_RUN=1 (show what would happen)
# =============================================================================
set -uo pipefail
SRC="${SRC:-/srv/photos/library}"
REMOTE="${REMOTE:-gdrive:Immich}"
MAX_HOURS="${MAX_HOURS:-4}"
BWLIMIT="${BWLIMIT:-0}"
KEEP_DELETED_DAYS="${KEEP_DELETED_DAYS:-30}"
N8N_ENV="${N8N_ENV:-/opt/homelab/docker/n8n/.env}"
TODAY=$(date +%F)
echo "== $(date '+%F %T') Immich -> $REMOTE"

exec 9>/run/lock/immich-gdrive-backup.lock
flock -n 9 || { echo "Previous backup still running; skipping."; exit 0; }

tg() {   # Telegram message via the homelab bot, if configured
  [ -f "$N8N_ENV" ] || return 0
  local token chat
  token=$(grep -E '^TELEGRAM_BOT_TOKEN=' "$N8N_ENV" | cut -d= -f2-)
  chat=$(grep -E '^TELEGRAM_CHAT_ID=' "$N8N_ENV" | cut -d= -f2-)
  [ -n "$token" ] && [ -n "$chat" ] || return 0
  curl -fsS --max-time 20 "https://api.telegram.org/bot${token}/sendMessage" \
    --data-urlencode "chat_id=${chat}" --data-urlencode "text=$1" >/dev/null || true
}

[ -d "$SRC" ] || { echo "No $SRC"; tg "🔴 Immich backup: $SRC not found."; exit 1; }
command -v rclone >/dev/null || { echo "rclone not installed"; tg "🔴 Immich backup: rclone isn't installed."; exit 1; }

DRY=(); [ "${DRY_RUN:-0}" = 1 ] && DRY=(--dry-run)
stats=$(mktemp); trap 'rm -f "$stats"' EXIT

# library/ (storage template), upload/ (originals before templating), profile/ (avatars), backups/ (database dumps)
rclone sync "$SRC" "$REMOTE/current" "${DRY[@]}" \
  --filter "+ /library/**" --filter "+ /upload/**" --filter "+ /profile/**" --filter "+ /backups/**" --filter "- *" \
  --backup-dir "$REMOTE/deleted/$TODAY" \
  --max-duration "${MAX_HOURS}h" --cutoff-mode soft \
  --bwlimit "$BWLIMIT" --transfers 4 --checkers 8 --drive-chunk-size 64M \
  --fast-list --stats 24h --stats-log-level NOTICE --use-json-log --log-level INFO 2> >(tee "$stats" >&2)
rc=$?

# Drop deleted-file folders older than KEEP_DELETED_DAYS
if [ "${DRY_RUN:-0}" != 1 ]; then
  rclone lsf "$REMOTE/deleted" --dirs-only 2>/dev/null | tr -d / | while read -r d; do
    [[ "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue
    if [ "$(( ( $(date +%s) - $(date -d "$d" +%s) ) / 86400 ))" -gt "$KEEP_DELETED_DAYS" ]; then
      rclone purge "$REMOTE/deleted/$d" && echo "Removed old deleted/$d"
    fi
  done
fi

# Summary from rclone's final stats line
last=$(grep '"stats"' "$stats" | tail -1)
num() { printf '%s' "$last" | grep -o "\"$1\":[0-9.]*" | head -1 | cut -d: -f2; }
files=$(num transfers); bytes=$(num bytes); errors=$(num errors)
hs() { awk -v b="${1:-0}" 'BEGIN{ if (b>=1e9) printf "%.1f GB", b/1e9; else printf "%.0f MB", b/1e6 }'; }
gb=$(hs "$bytes")
size=$(rclone size "$REMOTE/current" --json 2>/dev/null | grep -o '"bytes":[0-9]*' | cut -d: -f2)
total=$(hs "$size")

if [ "$rc" -eq 0 ]; then
  msg="✅ Immich backup done: ${files:-0} files, ${gb} uploaded. ${total} in Google Drive."
elif grep -q 'max-duration\|Max duration reached' "$stats"; then
  msg="⏸ Immich backup paused after ${MAX_HOURS} h: ${files:-0} files, ${gb} uploaded so far (${total} in Drive). It continues tomorrow night."
  rc=0
else
  msg="🔴 Immich backup failed (code $rc, ${errors:-?} errors). See /var/log/immich-gdrive-backup.log in container 201."
fi
echo "$msg"
[ "${DRY_RUN:-0}" = 1 ] || tg "$msg"
exit "$rc"
