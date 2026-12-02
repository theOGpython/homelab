#!/bin/bash
# Creates .env for Beszel and its folders. .env is gitignored.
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
TS_AUTHKEY=${TSKEY}
BESZEL_TAG=0.21.2
# From the hub: Add System → copy the public key and token, then: docker compose up -d
BESZEL_KEY=
BESZEL_TOKEN=
ENV
chmod 600 .env
mkdir -p /opt/stacks/beszel/data /opt/stacks/beszel/agent /srv/data/.beszel /srv/photos/.beszel
echo ".env created. Start the hub: docker compose up -d ts-beszel hub"
