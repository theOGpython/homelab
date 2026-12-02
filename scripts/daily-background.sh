#!/bin/bash
# =============================================================================
# Daily Homepage background: downloads Bing's image of the day (once a day) to
# docker/homepage/images/background.jpg, so Homepage serves it locally.
# Cron in CT 201 (installed by: crontab -e):
#   15 6 * * * /opt/homelab/scripts/daily-background.sh >/dev/null 2>&1
# Options (environment): MARKET (default en-GB), SIZE (UHD | 1920x1080),
#   RESTART (default 1: restart the homepage container when the picture changes)
# =============================================================================
set -euo pipefail
DIR=/opt/homelab/docker/homepage/images
MARKET="${MARKET:-en-GB}"
SIZE="${SIZE:-UHD}"
RESTART="${RESTART:-1}"
API="https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=1&mkt=${MARKET}"

json=$(curl -fsS --max-time 20 "$API")
base=$(printf '%s' "$json" | { grep -o '"urlbase":"[^"]*"' || true; } | head -1 | cut -d'"' -f4)
title=$(printf '%s' "$json" | { grep -o '"copyright":"[^"]*"' || true; } | head -1 | cut -d'"' -f4)
[ -n "$base" ] || { echo "No image found in Bing's response"; exit 1; }

mkdir -p "$DIR"
tmp=$(mktemp "$DIR/.background.XXXXXX")
trap 'rm -f "$tmp"' EXIT
curl -fsS --max-time 60 -o "$tmp" "https://www.bing.com${base}_${SIZE}.jpg"
# sanity check: a real JPEG of reasonable size, so a bad download never replaces a good picture
if [ "$(head -c 2 "$tmp" | od -An -tx1 | tr -d ' ')" != "ffd8" ] || [ "$(stat -c %s "$tmp")" -lt 50000 ]; then
  echo "Download doesn't look like a picture; keeping the current background"; exit 1
fi
if cmp -s "$tmp" "$DIR/background.jpg"; then
  echo "Same picture as yesterday; nothing to do"; exit 0
fi
chmod 644 "$tmp" && mv -f "$tmp" "$DIR/background.jpg"
printf '%s\n' "$title" > "$DIR/background.txt"
echo "Background updated: $title"
# Homepage can keep serving the old picture until it restarts (takes ~5 s, done at 06:15)
if [ "$RESTART" = 1 ] && command -v docker >/dev/null; then
  docker restart homepage >/dev/null && echo "Homepage restarted"
fi
