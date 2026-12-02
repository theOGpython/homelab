"""
Per-device speeds for the Home Internet dashboard.

Home Assistant's Huawei Mesh Router integration (AX3S) keeps one
device_tracker per client, with upload/download rates as attributes.
HA's own Prometheus feed doesn't export those attributes, so this tiny
exporter reads them from HA's REST API every time Prometheus scrapes.

Config (environment variables):
  HA_URL          default: http://192.168.3.202   (HA on port 80)
  HA_TOKEN_FILE   default: /run/ha-token          (same long-lived token Prometheus uses)
  EXPORTER_PORT   default: 9879
"""
import json
import logging
import os
import time
import urllib.request

from prometheus_client import start_http_server
from prometheus_client.core import GaugeMetricFamily, REGISTRY

HA_URL = os.environ.get("HA_URL", "http://192.168.3.202").rstrip("/")
HA_TOKEN_FILE = os.environ.get("HA_TOKEN_FILE", "/run/ha-token")
EXPORTER_PORT = int(os.environ.get("EXPORTER_PORT", "9879"))

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("router-devices-exporter")

LABELS = ["device", "entity", "connected_via", "interface"]


def ha_states():
    with open(HA_TOKEN_FILE) as f:
        token = f.read().strip()
    req = urllib.request.Request(f"{HA_URL}/api/states", headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def num(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


class RouterDevices:
    def collect(self):
        down = GaugeMetricFamily("homelab_device_download_bytes_per_second", "Current download speed per device (router-reported)", labels=LABELS)
        up = GaugeMetricFamily("homelab_device_upload_bytes_per_second", "Current upload speed per device (router-reported)", labels=LABELS)
        rssi = GaugeMetricFamily("homelab_device_rssi_dbm", "Wi-Fi signal strength per device", labels=LABELS)
        ok = GaugeMetricFamily("homelab_device_exporter_up", "1 if Home Assistant answered on the last scrape")
        count = GaugeMetricFamily("homelab_device_tracked", "Connected devices that report speeds")
        started = time.time()
        try:
            states = ha_states()
        except Exception as e:  # HA restarting, token wrong, etc.
            log.warning("Home Assistant not reachable: %s", e)
            ok.add_metric([], 0)
            yield ok
            return
        n = 0
        for s in states:
            a = s.get("attributes", {})
            if not s.get("entity_id", "").startswith("device_tracker.") or s.get("state") != "home":
                continue
            d, u = num(a.get("download_rate_kilobytes_s")), num(a.get("upload_rate_kilobytes_s"))
            if d is None and u is None:
                continue  # not a router-tracked device (e.g. the HA phone app)
            lv = [
                str(a.get("friendly_name") or a.get("hostname") or s["entity_id"]),
                s["entity_id"],
                str(a.get("connected_via") or ""),
                str(a.get("interface_type") or ""),
            ]
            if d is not None:
                down.add_metric(lv, d * 1000)
            if u is not None:
                up.add_metric(lv, u * 1000)
            r = num(a.get("rssi"))
            if r is not None:
                rssi.add_metric(lv, r)
            n += 1
        ok.add_metric([], 1)
        count.add_metric([], n)
        log.debug("collected %d devices in %.2fs", n, time.time() - started)
        yield from (down, up, rssi, ok, count)


if __name__ == "__main__":
    for c in list(REGISTRY._collector_to_names):  # drop python/process noise
        REGISTRY.unregister(c)
    REGISTRY.register(RouterDevices())
    start_http_server(EXPORTER_PORT)
    log.info("Serving per-device speeds from %s on :%d", HA_URL, EXPORTER_PORT)
    while True:
        time.sleep(3600)
