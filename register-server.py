#!/usr/bin/env python3
# register-server.py - server HTTPS kecil (port 18444) untuk terima "request" masuk dari skrip
# aktivasi (buat-link.sh) yang customer run kat VPS dia. Simpan dalam /etc/geo-link/requests.db
# supaya geo-link.sh (menu admin) boleh senarai + approve/off.
#
# Endpoint: GET /req?hash=HASH&ip=IP  -> upsert baris "HASH\tIP\tpending\tEPOCH" (kalau hash dah
# ada, update IP+masa je, status TAK diubah supaya approve/off sedia ada tak accidentally reset).
import ssl, time, os
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs

DB = "/etc/geo-link/requests.db"
IP_SAH = __import__("re").compile(r'^([0-9]{1,3}\.){3}[0-9]{1,3}$')
HASH_SAH = __import__("re").compile(r'^[0-9a-f]{8,64}$')


def upsert(hash_, ip):
    os.makedirs(os.path.dirname(DB), exist_ok=True)
    lines = []
    found = False
    if os.path.exists(DB):
        with open(DB, encoding="utf-8") as f:
            lines = f.read().splitlines()
    out = []
    now = str(int(time.time()))
    for line in lines:
        parts = line.split("\t")
        if len(parts) >= 1 and parts[0] == hash_:
            found = True
            status = parts[2] if len(parts) > 2 else "pending"
            out.append(f"{hash_}\t{ip}\t{status}\t{now}")
        else:
            out.append(line)
    if not found:
        out.append(f"{hash_}\t{ip}\tpending\t{now}")
    with open(DB, "w", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass  # senyap - jangan sepam console

    def do_GET(self):
        u = urlparse(self.path)
        if u.path != "/req":
            self.send_response(404); self.end_headers(); return
        q = parse_qs(u.query)
        hash_ = (q.get("hash") or [""])[0]
        ip = (q.get("ip") or [""])[0]
        if not HASH_SAH.match(hash_) or not IP_SAH.match(ip):
            self.send_response(400); self.end_headers(); self.wfile.write(b"BAD"); return
        upsert(hash_, ip)
        self.send_response(200); self.end_headers(); self.wfile.write(b"OK")


if __name__ == "__main__":
    srv = HTTPServer(("0.0.0.0", 18444), Handler)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain("/etc/activate-ssl/act.crt", "/etc/activate-ssl/act.key")
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True)
    srv.serve_forever()
