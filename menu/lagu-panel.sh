#!/bin/bash
# lagu-panel.sh : panel web untuk tukar lagu intro app Kancil
# Guna: bash lagu-panel.sh [port]     (default 8088)
set -e
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
PORT="${1:-8088}"
D=/opt/kancil-lagu
mkdir -p "$D/files"
if ! command -v python3 >/dev/null 2>&1; then
  apt-get update -y >/dev/null 2>&1 || true
  apt-get install -y python3 >/dev/null 2>&1 || true
fi
command -v python3 >/dev/null 2>&1 || { echo "python3 tak ada"; exit 1; }
cat > "$D/server.py" <<'PYEOF'
#!/usr/bin/env python3
# Panel lagu Kancil: /lagu.json (awam, dibaca app) dan /admin (password, tukar lagu).
import os, re, json, time, secrets, hmac, ssl, html, mimetypes, threading, urllib.request, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from email.parser import BytesParser
from email.policy import HTTP

BASE = os.environ.get("KL_DIR", "/opt/kancil-lagu")
PORT_FILE = BASE + "/port"
PORT = int(os.environ.get("KL_PORT") or (open(PORT_FILE).read().strip() if os.path.exists(PORT_FILE) else "8088"))
PASS_FILE = BASE + "/pass"
SONG_FILE = BASE + "/lagu.json"
FILES = BASE + "/files"
MAX_BODY = 30 * 1024 * 1024
AUDIO = (".mp3", ".m4a", ".aac", ".ogg", ".opus", ".wav", ".flac")
os.makedirs(FILES, exist_ok=True)
lock = threading.Lock()
fails = {}
USE_TLS = False


def read_pass():
    return open(PASS_FILE).read().strip()


def load_song():
    try:
        return json.load(open(SONG_FILE))
    except Exception:
        return {"on": False, "v": 0, "type": "yt", "src": "", "title": "", "loop": False}


def save_song(d):
    tmp = SONG_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(d, f, ensure_ascii=False)
    os.replace(tmp, SONG_FILE)


def yt_title(text):
    m = re.search(r"(?:[?&]v=|youtu\.be/|shorts/|embed/)([A-Za-z0-9_-]{11})", text) or re.fullmatch(r"([A-Za-z0-9_-]{11})", text)
    if not m:
        return ""
    url = "https://www.youtube.com/watch?v=" + m.group(1)
    try:
        q = "https://www.youtube.com/oembed?format=json&url=" + urllib.parse.quote(url, safe="")
        with urllib.request.urlopen(q, timeout=5) as r:
            return json.load(r).get("title", "")[:120]
    except Exception:
        return ""


def parse_form(ct, body):
    if ct.startswith("multipart/form-data"):
        msg = BytesParser(policy=HTTP).parsebytes(b"Content-Type: " + ct.encode() + b"\r\n\r\n" + body)
        out = {}
        for part in msg.iter_parts():
            name = part.get_param("name", header="content-disposition")
            if not name:
                continue
            fn = part.get_filename()
            data = part.get_payload(decode=True) or b""
            out[name] = (fn, data) if fn is not None else data.decode("utf-8", "replace")
        return out
    q = urllib.parse.parse_qs(body.decode("utf-8", "replace"))
    return {k: v[0] for k, v in q.items()}


def page(msg=""):
    s = load_song()
    e = lambda x: html.escape(str(x), quote=True)
    jenis = s.get("type", "yt")
    opt = lambda v, t: '<option value="%s"%s>%s</option>' % (v, " selected" if jenis == v else "", t)
    note = ('<p class="m">%s</p>' % e(msg)) if msg else ""
    return """<!doctype html><html lang="ms"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Lagu Kancil</title>
<style>body{margin:0;background:#0b0805;color:#ffd9a0;font:16px/1.5 system-ui,sans-serif}
main{max-width:520px;margin:0 auto;padding:20px}h1{font-size:22px;color:#ffb347;margin:0 0 4px}
.s{color:#c79a57;font-size:14px;margin:0 0 16px}label{display:block;margin:14px 0 4px;color:#c79a57;font-size:14px}
input,select{width:100%%;box-sizing:border-box;padding:12px;border-radius:10px;border:1px solid #4a3418;background:#181108;color:#ffd9a0;font-size:16px}
.c{display:flex;gap:10px;align-items:center;margin-top:14px}.c input{width:auto}
button{margin-top:20px;width:100%%;padding:14px;border:0;border-radius:12px;background:#ffb347;color:#0b0805;font-size:17px;font-weight:700}
.m{background:#2a1d0e;border:1px solid #8a6a3a;padding:10px 12px;border-radius:10px}
.n{margin-top:18px;padding:12px;border:1px dashed #4a3418;border-radius:10px;font-size:14px;color:#c79a57;word-break:break-all}</style></head><body><main>
<h1>Lagu Kancil</h1><p class="s">Lagu ini keluar bila sesiapa buka app, tak kira config VLESS mana.</p>%s
<form method="post" action="/admin" enctype="multipart/form-data">
<label>Password</label><input type="password" name="password" autocomplete="current-password" required>
<label>Jenis</label><select name="jenis">%s%s%s</select>
<label>Pautan YouTube / kata carian / pautan mp3</label><input name="nilai" value="%s" placeholder="https://youtu.be/... atau nama lagu">
<label>Tajuk (kosong = auto untuk YouTube)</label><input name="tajuk" value="%s">
<label>Atau upload fail lagu (mp3, m4a...) dari phone</label><input type="file" name="fail" accept="audio/*">
<div class="c"><input type="checkbox" id="a" name="aktif" value="1"%s><label for="a" style="margin:0">Lagu aktif</label></div>
<div class="c"><input type="checkbox" id="u" name="ulang" value="1"%s><label for="u" style="margin:0">Ulang lagu sama</label></div>
<button type="submit">Simpan</button></form>
<div class="n">Sekarang: %s | %s | %s<br>Versi %s</div></main></body></html>""" % (
        note, opt("yt", "YouTube (pautan / ID)"), opt("search", "Cari di YouTube"), opt("url", "Pautan mp3 terus"),
        e(s.get("src", "")), e(s.get("title", "")), " checked" if s.get("on") else "", " checked" if s.get("loop") else "",
        "AKTIF" if s.get("on") else "MATI", e(s.get("type", "")), e(s.get("title") or s.get("src") or "-"), e(s.get("v", 0)))


class H(BaseHTTPRequestHandler):
    server_version = "kl"

    def log_message(self, *a):
        pass

    def _send(self, code, body, ctype="text/html; charset=utf-8", extra=None):
        if isinstance(body, str):
            body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = urllib.parse.urlparse(self.path).path
        if path == "/lagu.json":
            self._send(200, json.dumps(load_song(), ensure_ascii=False), "application/json", {"Access-Control-Allow-Origin": "*"})
        elif path in ("/", "/admin"):
            self._send(200, page())
        elif path.startswith("/f/"):
            self._file(path[3:])
        else:
            self._send(404, "tiada")

    def _file(self, name):
        if not re.fullmatch(r"[A-Za-z0-9._-]{1,80}", name):
            return self._send(404, "tiada")
        p = os.path.join(FILES, name)
        if not os.path.isfile(p):
            return self._send(404, "tiada")
        size = os.path.getsize(p)
        start, end, code = 0, size - 1, 200
        rng = self.headers.get("Range")
        if rng:
            m = re.fullmatch(r"bytes=(\d*)-(\d*)", rng.strip())
            if m:
                a, b = m.groups()
                if a == "" and b != "":
                    start = max(0, size - int(b))
                else:
                    start = int(a or 0)
                    if b != "":
                        end = min(int(b), size - 1)
                if start > end or start >= size:
                    self.send_response(416)
                    self.send_header("Content-Range", "bytes */%d" % size)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                code = 206
        self.send_response(code)
        self.send_header("Content-Type", mimetypes.guess_type(p)[0] or "audio/mpeg")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(end - start + 1))
        if code == 206:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.end_headers()
        if self.command == "HEAD":
            return
        with open(p, "rb") as f:
            f.seek(start)
            left = end - start + 1
            while left > 0:
                chunk = f.read(min(65536, left))
                if not chunk:
                    break
                self.wfile.write(chunk)
                left -= len(chunk)

    def do_POST(self):
        if urllib.parse.urlparse(self.path).path != "/admin":
            return self._send(404, "tiada")
        ip = self.client_address[0]
        now = time.time()
        with lock:
            recent = [t for t in fails.get(ip, []) if now - t < 600]
            fails[ip] = recent
            if len(recent) >= 5:
                return self._send(429, page("Terlalu banyak cubaan salah. Tunggu 10 minit."))
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = 0
        if n <= 0 or n > MAX_BODY:
            return self._send(413, page("Fail terlalu besar (maksimum 30MB)."))
        f = parse_form(self.headers.get("Content-Type", ""), self.rfile.read(n))
        if not hmac.compare_digest(str(f.get("password", "")).encode(), read_pass().encode()):
            with lock:
                fails.setdefault(ip, []).append(now)
            time.sleep(1.5)
            return self._send(403, page("Password salah."))
        jenis = str(f.get("jenis", "yt"))
        if jenis not in ("yt", "search", "url"):
            jenis = "yt"
        nilai = str(f.get("nilai", "")).strip()
        tajuk = str(f.get("tajuk", "")).strip()[:120]
        up = f.get("fail")
        if isinstance(up, tuple) and up[1]:
            fn, data = up
            ext = os.path.splitext(fn or "")[1].lower()
            if ext not in AUDIO:
                return self._send(400, page("Fail mesti lagu (mp3, m4a, aac, ogg, wav, flac)."))
            name = secrets.token_hex(6) + ext
            with open(os.path.join(FILES, name), "wb") as w:
                w.write(data)
            for old in os.listdir(FILES):
                if old != name:
                    try:
                        os.remove(os.path.join(FILES, old))
                    except OSError:
                        pass
            host = self.headers.get("Host") or ("127.0.0.1:%d" % PORT)
            nilai = "%s://%s/f/%s" % ("https" if USE_TLS else "http", host, name)
            jenis = "url"
            if not tajuk:
                tajuk = os.path.splitext(fn or "Lagu")[0][:60]
        aktif = f.get("aktif") == "1"
        if aktif and not nilai:
            return self._send(400, page("Isi pautan / kata carian dulu, atau upload fail."))
        if jenis == "url" and aktif and not nilai.startswith("http"):
            return self._send(400, page("Pautan mp3 mesti bermula dengan http."))
        if jenis == "yt" and nilai and not tajuk:
            tajuk = yt_title(nilai)
        s = load_song()
        s.update(on=aktif, type=jenis, src=nilai, title=tajuk, loop=(f.get("ulang") == "1"), v=int(s.get("v", 0)) + 1, ts=int(now))
        save_song(s)
        self._send(200, page("Siap disimpan. Lagu baru keluar bila app dibuka lagi."))


def main():
    global USE_TLS
    httpd = ThreadingHTTPServer(("0.0.0.0", PORT), H)
    crt, key = "/etc/xray/xray.crt", "/etc/xray/xray.key"
    if os.path.exists(crt) and os.path.exists(key):
        try:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(crt, key)
            httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
            USE_TLS = True
        except Exception as ex:
            print("TLS tak boleh dipakai, guna http:", ex, flush=True)
    print("panel lagu jalan, port", PORT, "tls" if USE_TLS else "http", flush=True)
    httpd.serve_forever()


main()
PYEOF
chmod 700 "$D/server.py"
echo "$PORT" > "$D/port"
if [ ! -s "$D/pass" ]; then
  tr -dc 'A-Za-z0-9' </dev/urandom | head -c 14 > "$D/pass"
fi
chmod 600 "$D/pass"
cat > /etc/systemd/system/kancil-lagu.service <<EOF
[Unit]
Description=Panel lagu Kancil
After=network.target

[Service]
ExecStart=/usr/bin/python3 $D/server.py
Restart=always
RestartSec=3
User=root

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable kancil-lagu >/dev/null 2>&1
systemctl restart kancil-lagu
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  ufw allow "$PORT"/tcp >/dev/null 2>&1 || true
fi
if command -v iptables >/dev/null 2>&1; then
  iptables -C INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
fi
sleep 1.5
HOST=$(cat /etc/xray/domain 2>/dev/null || curl -s4 --max-time 5 ifconfig.me || echo IP-VPS)
if [ -f /etc/xray/xray.crt ] && [ -f /etc/xray/xray.key ]; then S=https; else S=http; fi
echo
if systemctl is-active --quiet kancil-lagu; then
  echo "=== PANEL LAGU SIAP ==="
else
  echo "=== GAGAL JALAN. Semak: journalctl -u kancil-lagu -n 20 ==="
fi
echo "Admin  : $S://$HOST:$PORT/admin"
echo "Pass   : $(cat $D/pass)"
echo "App baca: $S://$HOST:$PORT/lagu.json"
echo
echo "Buka port $PORT (TCP) di firewall cloud VPS (Tencent: Security Group)."
