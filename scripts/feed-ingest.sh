#!/bin/bash
# =============================================================================
# Feeds books from a staging folder into Calibre-Web Automated's ingest folder
# a few at a time, so a big import doesn't swamp CWA. Files are COPIED in and
# then deleted from the staging folder (CWA deletes its copy after importing).
# Copying (not mv) matters: CWA's watcher reacts to new writes, not renames.
# Safe to stop (Ctrl+C) and run again.
#
#   scripts/feed-ingest.sh /srv/data/media/books-dropbox
# Options (environment): BATCH (default 20), EXT (default "epub"; e.g. "epub pdf mobi")
# =============================================================================
set -euo pipefail
SRC="${1:?Usage: feed-ingest.sh <staging folder>}"
INGEST="${INGEST:-/srv/data/media/books-ingest}"
BATCH="${BATCH:-20}"
EXT="${EXT:-epub}"

args=(); for e in $EXT; do args+=(-o -iname "*.$e"); done; args=("${args[@]:1}")
# Nudge books left in the ingest folder by an earlier run (rewriting them wakes CWA)
while IFS= read -r -d '' old; do
  tmp=$(mktemp); cp -p "$old" "$tmp" && cat "$tmp" > "$old"; rm -f "$tmp"
  echo "Nudged: $(basename "$old")"; sleep 5
done < <(find "$INGEST" -type f -mmin +5 -print0)

total=$(find "$SRC" -type f \( "${args[@]}" \) | wc -l)
echo "$total book(s) to import from $SRC"
n=0
while IFS= read -r -d '' f; do
  while [ "$(find "$INGEST" -type f | wc -l)" -ge "$BATCH" ]; do sleep 20; done
  name=$(basename "$f")
  [ -e "$INGEST/$name" ] && name="${name%.*}-$n.${name##*.}"   # never overwrite
  cp "$f" "$INGEST/$name" && rm "$f"
  chown 1000:1000 "$INGEST/$name" 2>/dev/null || true
  n=$((n + 1))
  [ $((n % BATCH)) -eq 0 ] && echo "$n / $total handed to CWA"
done < <(find "$SRC" -type f \( "${args[@]}" \) -print0)
echo "Done: $n / $total handed to CWA. Waiting for the ingest folder to empty..."
while [ "$(find "$INGEST" -type f | wc -l)" -gt 0 ]; do sleep 20; done
echo "All imported. Anything left in $SRC wasn't a book file."
