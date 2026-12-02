#!/bin/bash
# Creates .env for Syncthing and its folders. .env is gitignored.
set -e
cd "$(dirname "$0")"
[ -f .env ] && { echo ".env already exists. Not overwriting."; exit 1; }
MEDIA_ENV=../media-stack/.env
if [ -f "$MEDIA_ENV" ] && grep -q "^TS_AUTHKEY=tskey-" "$MEDIA_ENV"; then
  TSKEY=$(grep "^TS_AUTHKEY=" "$MEDIA_ENV" | cut -d= -f2-); echo "Reusing Tailscale auth key from the media stack."
else
  read -rsp "Tailscale auth key: " TSKEY; echo
fi
cat > .env <<ENV
CONFIG_ROOT=/opt/stacks
DATA_ROOT=/srv/data
TS_AUTHKEY=${TSKEY}
SYNCTHING_TAG=2.1.7
ENV
chmod 600 .env
mkdir -p /opt/stacks/syncthing /srv/data/sync
chown -R 1000:1000 /opt/stacks/syncthing /srv/data/sync
echo ".env created. Next: docker compose up -d, then set a GUI password at https://sync.tailc33d1b.ts.net"
