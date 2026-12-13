#!/usr/bin/env python3
"""
WakeUp WoL Relay — Option B ("From Anywhere" mode).

Runs on ANY always-on device at home (Raspberry Pi, old laptop, router,
cheap VPS). The phone app calls this server; the server broadcasts the
Wake-on-LAN magic packet on the home LAN.

SECURITY: always set RELAY_TOKEN. Never expose this port directly to the
public internet without TLS — prefer Tailscale or a tunnel (cloudflared,
ngrok) in front of it.

Usage:
    pip install flask        # or run with stdlib only, no deps needed
    RELAY_TOKEN=your-secret python wol_relay.py
    # optional: RELAY_PORT=8787  RELAY_BIND=0.0.0.0

Endpoints:
    GET  /health            -> {"ok": true}
    POST /wake              -> body {"token": "...", "mac": "AA:BB:CC:DD:EE:FF"}
    POST /wake/<mac>        -> token via X-Token header or ?token=
"""

import json
import os
import socket
import struct
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

RELAY_TOKEN = os.environ.get("RELAY_TOKEN", "").strip()
BIND = os.environ.get("RELAY_BIND", "0.0.0.0")
PORT = int(os.environ.get("RELAY_PORT", "8787"))

# Devices/laptops this relay is allowed to wake. Empty = any MAC allowed
# (still requires the token). Example: ALLOWED_MACS=AA:BB:...,11:22:33:...
ALLOWED_MACS = {
    m.strip().upper().replace("-", ":")
    for m in os.environ.get("ALLOWED_MACS", "").split(",")
    if m.strip()
}


def build_magic_packet(mac: str) -> bytes:
    clean = mac.replace(":", "").replace("-", "")
    if len(clean) != 12 or not all(c in "0123456789abcdefABCDEF" for c in clean):
        raise ValueError(f"invalid MAC: {mac}")
    mac_bytes = bytes.fromhex(clean)
    return b"\xff" * 6 + mac_bytes * 16


def subnet_broadcasts() -> set[str]:
    """Compute directed broadcasts for this host's IPv4 interfaces."""
    result = set()
    try:
        hostname = socket.gethostname()
        for info in socket.getaddrinfo(hostname, None, socket.AF_INET):
            ip = info[4][0]
            parts = ip.split(".")
            if len(parts) == 4:
                result.add(".".join(parts[:3]) + ".255")
    except OSError:
        pass
    return result


def send_magic_packet(mac: str) -> list[str]:
    packet = build_magic_packet(mac)
    targets = {"255.255.255.255", *subnet_broadcasts()}
    logs = []
    for target in sorted(targets):
        for port in (9, 7):
            try:
                s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
                s.sendto(packet, (target, port))
                s.close()
                logs.append(f"sent {len(packet)}B to {target}:{port}")
            except OSError as e:
                logs.append(f"FAILED {target}:{port} -> {e}")
    return logs


class Handler(BaseHTTPRequestHandler):
    server_version = "WakeUpRelay/1.0"

    def _json(self, code: int, obj: dict):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _token_ok(self, token: str) -> bool:
        if not RELAY_TOKEN:
            return False  # refuse to run open if no token configured
        return token == RELAY_TOKEN

    def log_message(self, fmt, *args):
        print(f"[relay] {self.client_address[0]} {fmt % args}")

    def do_GET(self):
        if self.path == "/health":
            self._json(200, {"ok": True})
        else:
            self._json(404, {"error": "not found"})

    def do_POST(self):
        # Parse path: /wake  or  /wake/<mac>
        parts = [p for p in self.path.split("?")[0].split("/") if p]
        mac_from_path = parts[1] if len(parts) > 1 and parts[0] == "wake" else None
        if not parts or parts[0] != "wake":
            self._json(404, {"error": "not found"})
            return

        length = int(self.headers.get("Content-Length") or 0)
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except json.JSONDecodeError:
            self._json(400, {"error": "invalid JSON"})
            return

        # Token can come from JSON body, X-Token header, or ?token=
        from urllib.parse import urlparse, parse_qs
        qs = parse_qs(urlparse(self.path).query)
        token = (
            body.get("token")
            or self.headers.get("X-Token")
            or (qs.get("token") or [""])[0]
        )
        if not self._token_ok(str(token)):
            self._json(401, {"error": "unauthorized"})
            return

        mac = str(mac_from_path or body.get("mac") or "")
        if ALLOWED_MACS and mac.upper().replace("-", ":") not in ALLOWED_MACS:
            self._json(403, {"error": "MAC not allowed"})
            return

        try:
            logs = send_magic_packet(mac)
        except ValueError as e:
            self._json(400, {"error": str(e)})
            return

        self._json(200, {"ok": True, "mac": mac, "log": logs})


def main():
    if not RELAY_TOKEN:
        print("WARNING: RELAY_TOKEN is not set — the relay will REFUSE all requests.")
        print("Set it with:  RELAY_TOKEN=your-secret python wol_relay.py")
    print(f"WakeUp relay listening on {BIND}:{PORT}")
    print("Endpoints: GET /health, POST /wake {\"token\":...,\"mac\":...}")
    ThreadingHTTPServer((BIND, PORT), Handler).serve_forever()


if __name__ == "__main__":
    main()
