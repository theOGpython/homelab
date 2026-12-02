# 📊 Beszel: server & Docker monitoring

| | |
|---|---|
| Hub | `https://beszel.tailc33d1b.ts.net` · LAN `http://192.168.3.201:8090` |
| Systems | **docker** (CT 201, agent container) · **pve** (Proxmox host, agent binary) |

Replaces Pulse. Storage-pool alerts come from n8n (`storage-pool-alert.json`), since Beszel
watches filesystems, not the LVM thin pool.

## Deploy
```bash
cd /opt/homelab/docker/beszel && bash setup-env.sh
docker compose up -d ts-beszel hub
```
1. Open the hub, create the admin account.
2. **Add System** → name `docker`, host `192.168.3.201`, port `45876` → copy **public key** and **token**
   into `.env` (`BESZEL_KEY`, `BESZEL_TOKEN`) → `docker compose up -d`.
3. **Add System** → name `pve`, host `192.168.3.200` → choose the **binary** install, copy the command
   (hub URL `http://192.168.3.201:8090`) and run it in the **Proxmox host shell**.

## Alerts (Telegram)
Settings → Notifications → add URL `telegram://BOT_TOKEN@telegram?chats=CHAT_ID`
(from `docker/n8n/.env`). Per system (bell icon): Status (down), Disk 85%, Memory 90%, Temperature 80 °C.
