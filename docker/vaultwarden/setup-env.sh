#!/bin/bash
# Creates .env for Vaultwarden and prepares folders. .env is gitignored.
set -e
cd "$(dirname "$0")"

if [ -f .env ]; then
  echo ".env already exists. Not overwriting."
  exit 1
fi

# argon2 hashes the admin password; sqlite3 is used by backup.sh
command -v argon2 >/dev/null && command -v sqlite3 >/dev/null || { apt-get update -qq && apt-get install -y -qq argon2 sqlite3; }

MEDIA_ENV=../media-stack/.env
if [ -f "$MEDIA_ENV" ] && grep -q '^TS_AUTHKEY=tskey-' "$MEDIA_ENV"; then
  TSKEY=$(grep '^TS_AUTHKEY=' "$MEDIA_ENV" | cut -d= -f2-)
  echo "Reusing Tailscale auth key from the media stack."
else
  read -rsp "Tailscale auth key: " TSKEY; echo
fi

ADMIN_PW=$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-24)
ADMIN_HASH=$(printf '%s' "$ADMIN_PW" | argon2 "$(openssl rand -base64 32)" -e -id -k 65540 -t 3 -p 4)

# Single quotes: the hash contains $ signs, which Compose must not expand
cat > .env <<ENV
TZ=Africa/Lagos
CONFIG_ROOT=/opt/stacks
TS_AUTHKEY=${TSKEY}
SIGNUPS_ALLOWED=true
ADMIN_TOKEN='${ADMIN_HASH}'
ENV
chmod 600 .env

mkdir -p /opt/stacks/vaultwarden /srv/data/backups/vaultwarden
chmod 700 /opt/stacks/vaultwarden /srv/data/backups/vaultwarden

echo ".env created. Vaultwarden admin page password (https://vault.tailc33d1b.ts.net/admin):"
echo "  ${ADMIN_PW}"
echo "Write it down now; only its hash is stored."
