"""
National grid generation from NISO's public data portal (niggrid.org).

niggrid.org/GenerationProfile publishes MW per power station for each hour.
It is an ASP.NET form: GET the page (hidden __VIEWSTATE fields + a list of
the hours available today, newest first), then POST date + hour to get the
table. Data is hourly and appears ~15 min after the hour, sometimes filling
in over a few minutes, so alerts (n8n) confirm a low reading twice.

Exposes Prometheus metrics on :9880/metrics and a summary on :9880/json.
"""
import html
import http.cookiejar
import json
import logging
import os
import re
import threading
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from zoneinfo import ZoneInfo

from prometheus_client import Gauge, generate_latest, CONTENT_TYPE_LATEST

URL = os.environ.get("NIGGRID_URL", "https://niggrid.org/GenerationProfile")
POLL = int(os.environ.get("POLL_SECONDS", "600"))
PORT = int(os.environ.get("PORT", "9880"))
TZ = ZoneInfo("Africa/Lagos")
UA = "Mozilla/5.0 (homelab grid monitor; hourly)"

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
log = logging.getLogger("niggrid")

G_TOTAL = Gauge("niggrid_generation_mw", "Total national generation, latest published hour (MW)")
G_PREV = Gauge("niggrid_generation_previous_hour_mw", "Total national generation, the hour before (MW)")
G_STATIONS = Gauge("niggrid_stations_generating", "Power stations with output above 0 MW, latest hour")
G_STATION = Gauge("niggrid_station_mw", "Output per power station, latest hour (MW)", ["station", "source"])
G_HOUR = Gauge("niggrid_reading_timestamp_seconds", "Start of the latest published hour (Unix time)")
G_UP = Gauge("niggrid_up", "1 if the last poll of niggrid.org succeeded")
G_LAST = Gauge("niggrid_last_success_timestamp_seconds", "Unix time of the last successful poll")

state = {"ok": False}
lock = threading.Lock()

INPUT_RE = re.compile(r'<input[^>]*type="hidden"[^>]*>', re.I)
ATTR_RE = lambda a: re.compile(a + r'="([^"]*)"', re.I)
OPTION_RE = re.compile(r'<option value="(\d\d:\d\d)"', re.I)
TABLE_RE = re.compile(r'<table[^>]*id="MainContent_gvGencoLoadProfiles".*?</table>', re.S | re.I)
ROW_RE = re.compile(r"<tr[^>]*>(.*?)</tr>", re.S | re.I)
CELL_RE = re.compile(r"<td[^>]*>(.*?)</td>", re.S | re.I)
TAG_RE = re.compile(r"<[^>]+>")


def text(cell):
    return html.unescape(TAG_RE.sub("", cell)).strip()


def number(s):
    try:
        return float(s.replace(",", ""))
    except ValueError:
        return None


def hidden_fields(page):
    fields = {}
    for tag in INPUT_RE.findall(page):
        name, value = ATTR_RE("name").search(tag), ATTR_RE("value").search(tag)
        if name:
            fields[html.unescape(name.group(1))] = html.unescape(value.group(1)) if value else ""
    return fields


def hours_available(page):
    """Hours listed in the time drop-down, newest first."""
    return OPTION_RE.findall(page)


def parse_table(page):
    """Returns (total_mw, [(station, source, mw), ...]) or (None, [])."""
    m = TABLE_RE.search(page)
    if not m:
        return None, []
    stations, total = [], None
    for row in ROW_RE.findall(m.group(0)):
        cells = [text(c) for c in CELL_RE.findall(row)]
        if len(cells) < 3:
            continue
        if "total" in cells[1].lower():
            total = number(cells[2])
            continue
        mw = number(cells[2])
        if mw is None:
            continue
        name = cells[1]
        src = re.search(r"\(([^)]*)\)\s*$", name)
        source = src.group(1).lower() if src else "unknown"
        station = re.sub(r"\s*\([^)]*\)\s*$", "", name).strip() or name
        stations.append((station, source, mw))
    if total is None and stations:
        total = sum(s[2] for s in stations)
    return total, stations


class Portal:
    def __init__(self):
        jar = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))

    def _req(self, data=None):
        req = urllib.request.Request(URL, data=data, headers={"User-Agent": UA})
        if data:
            req.add_header("Content-Type", "application/x-www-form-urlencoded")
        with self.opener.open(req, timeout=40) as r:
            return r.read().decode("utf-8", "replace")

    def reading(self, fields, day, hour):
        form = dict(fields)
        form["ctl00$MainContent$txtReadingDate"] = day.strftime("%d/%m/%Y")
        form["ctl00$MainContent$ddlTime"] = hour
        form["ctl00$MainContent$btnGetReadings"] = "Get Generation"
        return parse_table(self._req(urllib.parse.urlencode(form).encode()))

    def poll(self):
        page = self._req()
        fields, hours = hidden_fields(page), hours_available(page)
        today = datetime.now(TZ).date()
        day = today
        if not hours:                        # just after midnight: nothing published for today yet
            day, hours = today - timedelta(days=1), ["23:00", "22:00"]
        latest = hours[0]
        total, stations = self.reading(fields, day, latest)
        prev_total = None
        if len(hours) > 1:
            prev_total, _ = self.reading(fields, day, hours[1])
        hh, mm = map(int, latest.split(":"))
        ts = datetime(day.year, day.month, day.day, hh, mm, tzinfo=TZ)
        return {
            "ok": True, "date": day.isoformat(), "hour": latest, "timestamp": int(ts.timestamp()),
            "total_mw": total, "previous_hour": hours[1] if len(hours) > 1 else None,
            "previous_total_mw": prev_total, "stations_generating": sum(1 for s in stations if s[2] > 0),
            "stations": [{"name": n, "source": s, "mw": mw} for n, s, mw in stations],
            "fetched_at": int(time.time()),
        }


def update():
    portal = Portal()
    while True:
        try:
            data = portal.poll()
            with lock:
                state.clear(); state.update(data)
            G_STATION.clear()
            for s in data["stations"]:
                G_STATION.labels(s["name"], s["source"]).set(s["mw"])
            if data["total_mw"] is not None:
                G_TOTAL.set(data["total_mw"])
            if data["previous_total_mw"] is not None:
                G_PREV.set(data["previous_total_mw"])
            G_STATIONS.set(data["stations_generating"])
            G_HOUR.set(data["timestamp"])
            G_UP.set(1); G_LAST.set(time.time())
            log.info("%s %s: %.1f MW from %d stations (previous hour %s MW)", data["date"], data["hour"],
                     data["total_mw"] or 0, data["stations_generating"], data["previous_total_mw"])
        except Exception as e:  # site down / layout change: keep last values, flag it
            G_UP.set(0)
            with lock:
                state["ok"] = False; state["error"] = str(e)
            log.warning("niggrid.org poll failed: %s", e)
        time.sleep(POLL)


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.startswith("/metrics"):
            body, ctype = generate_latest(), CONTENT_TYPE_LATEST
        elif self.path.startswith("/json"):
            with lock:
                body, ctype = json.dumps(state).encode(), "application/json"
        else:
            self.send_response(404); self.end_headers(); return
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


if __name__ == "__main__":
    threading.Thread(target=update, daemon=True).start()
    log.info("Serving on :%d (polling %s every %ds)", PORT, URL, POLL)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
