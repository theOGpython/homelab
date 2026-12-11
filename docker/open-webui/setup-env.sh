#!/bin/bash
# Creates .env for Open WebUI and prepares folders. .env is gitignored.
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
  echo ".env already exists. Not overwriting."
  exit 1
fi

MEDIA_ENV=../media-stack/.env
if [ -f "$MEDIA_ENV" ] && grep -q '^TS_AUTHKEY=tskey-' "$MEDIA_ENV"; then
  TSKEY=$(grep '^TS_AUTHKEY=' "$MEDIA_ENV" | cut -d= -f2-)
  echo "Reusing Tailscale auth key from the media stack."
else
  read -rsp "Tailscale auth key: " TSKEY; echo
fi

cat > .env <<ENV
TZ=Africa/Lagos
CONFIG_ROOT=/opt/stacks
TS_AUTHKEY=${TSKEY}
WEBUI_SECRET_KEY=$(openssl rand -hex 32)
ENV
chmod 600 .env
mkdir -p /opt/stacks/open-webui

# Check the Mac mini is reachable
if curl -fsS --max-time 5 http://192.168.3.52:11434/api/tags >/dev/null; then
  echo "Mac mini (Ollama) is reachable. Models on it:"
  curl -fsS http://192.168.3.52:11434/api/tags | grep -o '"name":"[^"]*"' | cut -d'"' -f4 | sed 's/^/  /'
else
  echo "WARNING: can't reach Ollama on the Mac mini (192.168.3.52:11434). See README → Mac mini."
fi
echo ".env created. Next: docker compose up -d, then open https://ai.tailc33d1b.ts.net"
