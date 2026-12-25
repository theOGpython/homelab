#!/bin/bash
# =============================================================================
# Installs prometheus smartctl_exporter on the PROXMOX HOST (it needs the real
# disks, which container 201 can't see). Serves SMART health on :9633.
# It skips drives that are asleep (standby), so it won't keep the USB drive awake.
#   bash /opt/homelab/scripts/install-smartctl-exporter.sh      (run on the host, as root)
# Re-run to upgrade (change VERSION).
# =============================================================================
set -euo pipefail
VERSION="${VERSION:-0.15.0}"
NAME="smartctl_exporter-${VERSION}.linux-amd64"
URL="https://github.com/prometheus-community/smartctl_exporter/releases/download/v${VERSION}"

command -v smartctl >/dev/null || apt-get install -y smartmontools
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
curl -fsSLO "${URL}/${NAME}.tar.gz"
curl -fsSLO "${URL}/sha256sums.txt"
grep " ${NAME}.tar.gz\$" sha256sums.txt | sha256sum -c -
tar xzf "${NAME}.tar.gz"
install -m 0755 "${NAME}/smartctl_exporter" /usr/local/bin/smartctl_exporter

cat > /etc/systemd/system/smartctl_exporter.service <<UNIT
[Unit]
Description=Prometheus smartctl exporter (disk health)
After=network-online.target

[Service]
ExecStart=/usr/local/bin/smartctl_exporter --smartctl.interval=5m --smartctl.rescan=10m --web.listen-address=192.168.3.200:9633
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now smartctl_exporter
sleep 5
echo "Disks seen:"
curl -fsS http://192.168.3.200:9633/metrics | grep -o 'smartctl_device{[^}]*model_name="[^"]*"' | sed 's/.*device="\([^"]*\)".*model_name="\([^"]*\)"/  \1  \2/' || echo "  (none yet: a sleeping USB drive shows up after it wakes)"
