# 📸 Immich: family photo backup

| | |
|---|---|
| Tailnet | `https://photos.tailc33d1b.ts.net` |
| LAN | `http://192.168.3.201:2283` |
| Photos | `/srv/photos/library` (own 100 GB disk, `mp1`) |
| Database | `/opt/stacks/immich/postgres` (system disk) |

## Before deploying (Proxmox, container 201)

1. **Resources → Add → Mount Point**: `local-lvm`, **100 GB**, path `/srv/photos`
2. **Resources → Memory**: 10240 MB
3. **Resources → Cores**: 4 (if the CPU has 4)

## Deploy

```bash
cd /opt/homelab && git pull
cd docker/immich
bash setup-env.sh
docker compose up -d
```

Disable key expiry for the **photos** machine in the Tailscale admin console.

## First-run settings

- Create the admin account at `http://192.168.3.201:2283`.
- **Administration → Settings → Video Transcoding → Hardware Acceleration → Quick Sync**, then save.
- Machine learning runs on the CPU. The first scan of a large library keeps the CPU busy for hours; that's normal.

## iPhone app

Server URL: `https://photos.tailc33d1b.ts.net`. In the app's **Settings → Networking**, enable automatic URL switching: use `http://192.168.3.201:2283` when on the home Wi-Fi, so big backups go over the LAN and never through the internet.

## Backup to Google Drive

`scripts/immich-gdrive-backup.sh` runs nightly at 03:00 (after Immich's own 02:00 database dump):
originals (`library/`, `upload/`, `profile/`) and database dumps (`backups/`) go to `gdrive:Immich/current`;
thumbnails and transcoded videos are skipped (Immich rebuilds them). Files deleted in Immich are kept in
`gdrive:Immich/deleted/<date>/` for 30 days. Each run stops after 4 h, so a big first upload spreads over
several nights, and reports to Telegram. Restore: `rclone copy gdrive:Immich/current /srv/photos/library`,
then restore the newest database dump from `backups/` (Immich docs: "Backup and Restore").

## ⚠️ Important

- **Don't delete photos from your phone** until the Google Drive backup has finished its first full upload. Immich must not hold the only copy.
- **Read the release notes before every update.** Immich sometimes requires manual steps between versions. `IMMICH_VERSION` in `.env` controls the version (`v4` = latest 4.x).
- **v4 (Dec 2026):** needs the `/cache` mount (in compose), downloads new ML models once (`MACHINE_LEARNING_MODEL_REVISION=v2`), and only works with v3/v4 phone apps. Postgres 19 is optional for now (required before v5): change the `database` image to `ghcr.io/immich-app/postgres:19-vectorchord1.5.0-upgrade` after a backup.
- Never edit files in `/srv/photos/library` by hand; Immich tracks them in its database.
