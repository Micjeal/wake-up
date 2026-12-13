#!/usr/bin/env python3
"""
WakeUp Agent - runs on the LAPTOP (Windows) during setup.

Serves the laptop's WoL info (name, MAC, IP) on the LAN so the phone app
can auto-discover and add it with one tap.

Usage (on the laptop, Python 3 required - already installed):
    python wol_agent.py            # serves on port 8765
    WOL_AGENT_PORT=9999 python wol_agent.py

Leave it running only while adding devices in the app.
Press Ctrl+C to stop.
"""

import json
import os
import re
import socket
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("WOL_AGENT_PORT", "8765"))


def get_primary_ipv4() -> str:
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("8.8.8.8", 80))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def get_wifi_mac() -> str:
    """Parse `ipconfig /all`: find the adapter block containing our IPv4
    and return its Physical Address, formatted AA:BB:CC:DD:EE:FF."""
    ip = get_primary_ipv4()
    try:
        out = subprocess.run(
            ["ipconfig", "/all"], capture_output=True, text=True, timeout=10
        ).stdout
    except Exception:
        return ""

    # Split into adapter blocks on blank lines
    blocks = re.split(r"\r?\n\r?\n", out)
    for block in blocks:
        if ip in block:
            m = re.search(r"Physical Address[.\s]+: ([0-9A-Fa-f\-]{17})", block)
            if m:
                return m.group(1).replace("-", ":").upper()
    # Fallback: first physical address that isn't virtual
    m = re.search(r"Physical Address[.\s]+: ([0-9A-Fa-f\-]{17})", out)
    return m.group(1).replace("-", ":").upper() if m else ""


def device_info() -> dict:
    return {
        "name": socket.gethostname(),
        "mac": get_wifi_mac(),
        "ip": get_primary_ipv4(),
        "port": 9,
    }


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.rstrip("/") in ("", "/info", "/wol-agent"):
            body = json.dumps(device_info()).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, fmt, *args):
        pass  # quiet


if __name__ == "__main__":
    info = device_info()
    print("WakeUp Agent running")
    print(f"  Serving: http://{info['ip']}:{PORT}/info")
    print(f"  Device:  {info}")
    print("  Keep this window open while adding the device in the app.")
    print("  Press Ctrl+C to stop.\n")
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
