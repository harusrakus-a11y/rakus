#!/bin/bash
# Install / update the Telco API listener on this VPS.
# Safe to re-run: keeps existing token, rewrites the listener + service,
# and only adds the nginx location block if it's not already there.
set -e

if [ ! -f /etc/xray/config.json ]; then
  echo "RALAT: /etc/xray/config.json tak jumpa - ni bukan VPS rakus/xray standard."
  exit 1
fi
if ! grep -q '^#vless$' /etc/xray/config.json || ! grep -q '^#vlessgrpc$' /etc/xray/config.json; then
  echo "RALAT: marker #vless/#vlessgrpc tak jumpa dalam config.json - tak selamat nak pasang auto-create di VPS ni."
  exit 1
fi

echo "1) Tulis telco_api.py..."
cat > /usr/local/bin/telco_api.py <<'PYEOF'
#!/usr/bin/env python3
"""
Telco API - small local listener that lets the Telco Profile Editor app
create a real VLESS account directly on this VPS (no SSH needed).

Runs on 127.0.0.1 only. nginx proxies a public HTTPS path to this port.
A token (in TOKEN_FILE) gates every account-creating request.

Only touches:
  - /etc/xray/config.json  (adds a client to the vless-ws and vless-grpc
    inbounds, using the exact same "#vless" / "#vlessgrpc" marker-line
    technique the existing menu/m-vless.sh add-vless() function uses, so
    accounts created here show up fine in the normal menu's user list too)
  - restarts the xray service afterwards (systemctl restart xray)

Does NOT touch quota/IP-limit files - accounts made here have no
quota/IP limit (same as picking "0 unlimited" in the normal menu).
"""

import datetime
import hmac
import http.server
import json
import os
import re
import subprocess
import sys

LISTEN_HOST = "127.0.0.1"
LISTEN_PORT = int(os.environ.get("TELCO_API_PORT", "8787"))
TOKEN_FILE = os.environ.get("TELCO_TOKEN_FILE", "/etc/xray/.telco_api_token")
XRAY_CONFIG = os.environ.get("TELCO_XRAY_CONFIG", "/etc/xray/config.json")

USER_RE = re.compile(r"^[a-zA-Z0-9_.-]+$")
UUID_RE = re.compile(
    r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$|"
    r"^[A-Za-z0-9._-]{8,30}$"
)


def load_token():
    try:
        with open(TOKEN_FILE, "r", encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        print(f"FATAL: cannot read {TOKEN_FILE}", file=sys.stderr)
        sys.exit(1)


TOKEN = load_token()


def insert_after_marker(lines, marker, insert_lines):
    out = []
    found = False
    for line in lines:
        out.append(line)
        if line.strip() == marker:
            out.extend(insert_lines)
            found = True
    return out, found


def add_client(user, uuid, days):
    with open(XRAY_CONFIG, "r+", encoding="utf-8") as f:
        content = f.read()

        if re.search(r"\b" + re.escape(user) + r"\b", content):
            raise ValueError(f"user '{user}' dah wujud")
        if ('"' + uuid + '"') in content:
            raise ValueError("uuid tu dah dipakai")

        exp = (datetime.date.today() + datetime.timedelta(days=days)).isoformat()
        lines = content.split("\n")

        lines, found_ws = insert_after_marker(
            lines, "#vless",
            [f"#vl {user} {exp} {uuid}", f'}},{{"id": "{uuid}","email": "{user}"'],
        )
        lines, found_grpc = insert_after_marker(
            lines, "#vlessgrpc",
            [f"#vlg {user} {exp}", f'}},{{"id": "{uuid}","email": "{user}"'],
        )
        if not (found_ws and found_grpc):
            raise RuntimeError(
                "tak jumpa marker #vless/#vlessgrpc dalam config.json - "
                "config ni mungkin bukan dari install.sh standard, tak selamat nak auto-edit"
            )

        f.seek(0)
        f.write("\n".join(lines))
        f.truncate()

    return exp


def restart_xray():
    try:
        subprocess.run(["systemctl", "restart", "xray"], check=False,
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError as e:
        print(f"[telco-api] WARNING: could not restart xray: {e}", file=sys.stderr)


class Handler(http.server.BaseHTTPRequestHandler):
    server_version = "TelcoAPI/1.0"

    def _cors(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Telco-Token")

    def _json(self, status, payload):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self._cors()
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.end_headers()

    def do_GET(self):
        self._json(200, {"ok": True, "service": "telco-api"})

    def do_POST(self):
        auth = self.headers.get("X-Telco-Token", "")
        if not hmac.compare_digest(auth, TOKEN):
            self._json(401, {"ok": False, "error": "token salah"})
            return

        try:
            length = int(self.headers.get("Content-Length", "0") or "0")
            raw = self.rfile.read(length) if length else b"{}"
            body = json.loads(raw or b"{}")
        except Exception:
            self._json(400, {"ok": False, "error": "JSON request tak sah"})
            return

        user = str(body.get("user", "")).strip()
        uuid = str(body.get("uuid", "")).strip()
        try:
            days = int(body.get("days", 30))
        except Exception:
            days = 30
        days = max(1, min(days, 3650))

        if not USER_RE.match(user):
            self._json(400, {"ok": False, "error": "user tak sah (a-z A-Z 0-9 . _ - sahaja)"})
            return
        if not UUID_RE.match(uuid):
            self._json(400, {"ok": False, "error": "uuid/id tak sah"})
            return

        try:
            exp = add_client(user, uuid, days)
        except ValueError as e:
            self._json(409, {"ok": False, "error": str(e)})
            return
        except Exception as e:
            self._json(500, {"ok": False, "error": f"gagal edit config: {e}"})
            return

        restart_xray()
        self._json(200, {"ok": True, "user": user, "uuid": uuid, "exp": exp})

    def log_message(self, fmt, *args):
        print(f"[telco-api] {self.address_string()} - {fmt % args}", file=sys.stderr)


if __name__ == "__main__":
    server = http.server.ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), Handler)
    print(f"[telco-api] listening on {LISTEN_HOST}:{LISTEN_PORT}", file=sys.stderr)
    server.serve_forever()
PYEOF
chmod 755 /usr/local/bin/telco_api.py

echo "2) Token..."
if [ -s /etc/xray/.telco_api_token ]; then
  TOKEN=$(cat /etc/xray/.telco_api_token)
  echo "   (token sedia ada dikekalkan)"
else
  TOKEN=$(openssl rand -hex 24 2>/dev/null || python3 -c "import secrets; print(secrets.token_hex(24))")
  echo -n "$TOKEN" > /etc/xray/.telco_api_token
  chmod 600 /etc/xray/.telco_api_token
fi

echo "3) systemd service..."
cat > /etc/systemd/system/telco-api.service <<'SVCEOF'
[Unit]
Description=Telco Profile Editor API (local VLESS account creator)
After=network.target xray.service

[Service]
Type=simple
ExecStart=/usr/bin/python3 /usr/local/bin/telco_api.py
Restart=always
RestartSec=2
User=root

[Install]
WantedBy=multi-user.target
SVCEOF
systemctl daemon-reload
systemctl enable --now telco-api >/dev/null 2>&1
systemctl restart telco-api

echo "4) nginx location /_telco_api..."
if ! grep -q 'location = /_telco_api' /etc/nginx/conf.d/xray.conf 2>/dev/null; then
  sed -i '$ ilocation = /_telco_api' /etc/nginx/conf.d/xray.conf
  sed -i '$ i{' /etc/nginx/conf.d/xray.conf
  sed -i '$ iproxy_redirect off;' /etc/nginx/conf.d/xray.conf
  sed -i '$ iproxy_pass http://127.0.0.1:8787;' /etc/nginx/conf.d/xray.conf
  sed -i '$ iproxy_http_version 1.1;' /etc/nginx/conf.d/xray.conf
  sed -i '$ iproxy_set_header X-Real-IP \$remote_addr;' /etc/nginx/conf.d/xray.conf
  sed -i '$ iproxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;' /etc/nginx/conf.d/xray.conf
  sed -i '$ iproxy_set_header Host \$http_host;' /etc/nginx/conf.d/xray.conf
  sed -i '$ i}' /etc/nginx/conf.d/xray.conf
  if nginx -t >/tmp/nginx-test.log 2>&1; then
    systemctl reload nginx
    echo "   (location ditambah + nginx reload OK)"
  else
    echo "   RALAT nginx config tak sah, location TIDAK ditambah:"
    cat /tmp/nginx-test.log
    exit 1
  fi
else
  echo "   (location dah ada, skip)"
fi

DOMAIN=$(cat /etc/xray/domain 2>/dev/null)
echo ""
echo "=== SIAP ==="
echo "Endpoint : https://${DOMAIN}/_telco_api"
echo "Token    : $TOKEN"
echo ""
echo "Copy DUA benda ni masuk dalam app (VPS tu pilih, letak kat ruangan Endpoint + Token)."
