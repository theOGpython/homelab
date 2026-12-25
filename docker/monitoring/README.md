# 📶 Monitoring: home internet usage

Tracks household data usage, speed, and 5G signal from the Airtel ODU (Huawei H362-383).

```
Huawei ODU ──(local API, every 60s)──▶ odu-exporter ──▶ Prometheus ──▶ Grafana
```

| Service | LAN | Tailnet |
|---|---|---|
| Grafana | `http://192.168.3.201:3000` | `https://grafana.<tailnet>.ts.net` |
| Prometheus | `http://192.168.3.201:9090` | (LAN/subnet router only) |
| Exporter metrics | inside Docker only (`odu-exporter:9877`) | none |
| Uptime Kuma | `http://192.168.3.201:3001` | `https://status.tailc33d1b.ts.net` |

Polling happens entirely on the home network, so it uses **no internet data**.

## Deploy

```bash
cd /opt/homelab && git pull
cd docker/monitoring
./setup-env.sh                 # asks for ODU address/password, Tailscale key, Grafana password
docker compose up -d --build
```

Then disable key expiry for the new **grafana** machine in the Tailscale admin console.

## Check it's working

| Check | How |
|---|---|
| Exporter can log into the ODU | `docker compose logs odu-exporter --tail 20` (no "Poll failed" lines) |
| Prometheus is collecting | `http://192.168.3.201:9090/targets`: `odu` job is **UP** |
| Dashboard | Grafana → **Home Internet (Airtel ODU)** |

## Dashboard panels

- **Used today / This billing period**: the ODU's own counters (should match its web page)
- **Daily usage (30 days)** and **Hourly usage (48h)**: calculated from lifetime counters, so history survives ODU reboots and counter resets
- **Throughput**: live download/upload speed
- **5G / 4G signal**: RSRP (strength) and SINR (quality)
- **ODU reachable**: gaps show power cuts, ODU reboots, or the exporter being locked out

## Notes

- The ODU allows limited login sessions. While someone is logged into its web page, polls may fail briefly. That shows as a dip in "ODU reachable", and no data is lost: the lifetime counters catch up on the next successful poll.
- Daily bars are UTC days, i.e. 1am–1am Lagos time.
- Data lives in Docker named volumes (`monitoring_prometheus-data`, `monitoring_grafana-data`) inside the docker LXC, so it's covered by LXC backups.
- Dashboard edits made in the UI are kept, but the JSON in this repo is the source of truth. Export changes back to `grafana/dashboards/home-internet.json` to version them.

## Uptime Kuma

Checks each service every 60 seconds and sends Telegram alerts on down/up. Monitors use **LAN addresses** (Kuma runs on the server itself). Notification: Telegram, reusing the n8n bot token and your chat ID.

**Limitation:** Kuma runs on the same server it watches. If the whole server or container 201 goes down, it can't alert. An external heartbeat (e.g. healthchecks.io free tier, pinged by a cron job) covers that case.

## Connected devices (AX3S via Home Assistant)

Home Assistant's **Huawei Mesh Router** integration (HACS) reads the AX3S. Two feeds reach Prometheus:

- `homeassistant` job: HA's own `/api/prometheus` feed: device count (`homeassistant_router_clients`)
  and one `homeassistant_device_tracker_state` per device (1 = online, 0 = away).
- `router-devices` job: `router-devices-exporter` reads each device tracker's speed attributes from
  HA's REST API (HA's feed doesn't export them): `homelab_device_download_bytes_per_second`,
  `homelab_device_upload_bytes_per_second`, `homelab_device_rssi_dbm`, labelled by device name.

Both use the long-lived HA token in `prometheus/ha-token` (gitignored, `chmod 644`, one line).
Shown on the **Home Internet** dashboard: online now, peak today, who was online, speed per device.

## Server health (storage, disks, containers)

**Server health** dashboard: SSD pool fill and "full in N days", the USB drive's usage, SMART health and
temperature for both drives, and CPU / memory / restarts per Docker container.

- `pve-exporter`: Proxmox API with a read-only token (`prometheus@pve!grafana`, role PVEAuditor) in
  `prometheus/pve-token` (gitignored). Pool = storage `local-lvm`; USB drive = storage `usb-backups`.
- `smartctl_exporter`: runs **on the Proxmox host** (container 201 can't see the disks), port 9633.
  Install/upgrade: `bash /opt/homelab/scripts/install-smartctl-exporter.sh` on the host. Skips sleeping drives.
- `cadvisor`: per-container CPU and memory (only cpu, memory, network, OOM metrics enabled).

## National grid (NISO)

`niggrid-exporter` reads the hourly generation table on niggrid.org (Nigerian Independent System
Operator) every 10 minutes: `niggrid_generation_mw` (total), `niggrid_generation_previous_hour_mw`,
`niggrid_station_mw{station,source}`, `niggrid_up`. Summary JSON on `:9880/json` for n8n.
The **National grid alerts** workflow messages on collapse (< 1,000 MW), disturbance (< 60% of the
previous hour) and recovery; the "Grid is OFF" alert says whether the national grid is the cause.

## Felicity inverter (local)

`felicity-exporter` reads the inverter every 15 s through its WiFi dongle's **local** TCP/JSON
protocol (`192.168.3.119:53970`), no cloud. Metrics: solar, battery (SOC, voltage, power:
negative = discharging), house load, grid voltage/presence, temperatures, warnings/faults.

- Grafana dashboard: **Home Power (Felicity inverter)**: power flow, battery, grid availability
  (every power cut), daily solar/load kWh, grid hours per day.
- Home Assistant: `http://192.168.3.201:9878/json` returns all values (REST sensors).
- The dongle's address must stay fixed (DHCP reservation for `192.168.3.119` on the AX3S).
  To change it, set `INVERTER_HOST` in `.env`.
