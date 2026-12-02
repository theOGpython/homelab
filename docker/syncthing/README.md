# 🔄 Syncthing: private folder sync

| | |
|---|---|
| Web UI | `https://sync.tailc33d1b.ts.net` · LAN `http://192.168.3.201:8384` |
| Synced folders | `/srv/data/sync/<folder>` on the server (`/sync/<folder>` in Syncthing) |

## Deploy
```bash
cd /opt/homelab/docker/syncthing && bash setup-env.sh && docker compose up -d
```
Disable key expiry for the **sync** machine in Tailscale. First visit: **Actions → Settings → GUI**,
set a username and password (Syncthing warns until you do).

## Connect a device (e.g. the Mac)
1. Install Syncthing on the Mac (syncthing.net → downloads, or `brew install --cask syncthing-app`).
2. On the server UI: **Actions → Show ID** → copy. On the Mac: **Add Remote Device** → paste.
   Under **Advanced → Addresses**, add `tcp://sync.tailc33d1b.ts.net:22000, dynamic` so it works away from home.
3. Share a folder from the Mac; accept it on the server with path `/sync/<name>`.

## Notes
- Syncthing **syncs**, it doesn't back up: deleting a file on one device deletes it everywhere.
  Turn on **File Versioning** (folder → Edit → File Versioning → Staggered) for an undo window.
- iPhone: there's no official Syncthing app; use Immich for photos and Nextcloud for files.
