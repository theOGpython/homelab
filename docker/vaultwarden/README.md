# 🔐 Vaultwarden: password manager

| | |
|---|---|
| Web vault | `https://vault.tailc33d1b.ts.net` (tailnet only) |
| Admin page | `https://vault.tailc33d1b.ts.net/admin` (password printed by `setup-env.sh`) |
| Apps | Official **Bitwarden** apps and browser extensions, "self-hosted" server = the web vault address |
| Data | `/opt/stacks/vaultwarden` · backups in `/srv/data/backups/vaultwarden` |

## Deploy
```bash
cd /opt/homelab/docker/vaultwarden && bash setup-env.sh && docker compose up -d
```
Disable key expiry for the **vault** machine in Tailscale.

## First run
1. Open the web vault → **Create account**. Pick a strong master password you won't forget:
   it can't be recovered, by you or the admin.
2. Create accounts for anyone else in the family now (or invite them later from `/admin`).
3. Close sign-ups: set `SIGNUPS_ALLOWED=false` in `.env`, then `docker compose up -d`.
4. Turn on two-step login: web vault → **Settings → Security → Two-step login** (authenticator app).
   Save the recovery code somewhere off the server.
5. Backups: add the cron line from `backup.sh`, and run it once by hand.

## Apps
Bitwarden app / extension → on the login screen pick **Self-hosted** → server URL
`https://vault.tailc33d1b.ts.net` → log in. Tailscale must be on to sync; the apps keep an
offline copy, so you can still read and autofill passwords when away from the tailnet.

## Backups (important)
- `backup.sh` nightly: consistent database copy + attachments + keys, kept 30 days.
- These sit on the same disk as the server. Until Proxmox backups go to external storage, also do a
  monthly **encrypted export** (web vault → Tools → Export vault → `.json (Encrypted)`, account
  restricted) and keep it off the server.
- Restore: `docker compose down`, unpack a backup into `/opt/stacks/vaultwarden`, `docker compose up -d`.
