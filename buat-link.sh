#!/bin/bash
# buat-link.sh v2.0
# Jana SATU link aktivasi (macam "curl -fsSLk https://IP:PORT/activate/HASH.sh | bash") untuk pasang
# Arca-relay + pusat-vps (Smart DNS) + dns-geo kat VPS orang lain - tiada GitHub/repo disebut langsung.
# Request masuk dicatat (IP dia dikesan sendiri bila dia run) dan kena LULUS (approve) dulu kat sini
# (guna geo-link.sh - senarai nombor, tak payah ingat hash) sebelum install sebenar jalan.
#
# Run kat VPS SENDIRI yang DAH ADA tunnel Arca (cth rakus). Letak sekali dalam folder yang sama dengan
# arca-relay.sh, pusat-vps.sh, dns-geo.sh, geo-link.sh, register-server.py.
#
#   bash buat-link.sh              jana link "terbuka" - VPS orang lain punya IP DIKESAN SENDIRI bila dia run
#   bash buat-link.sh IP_TETAP     jana link untuk IP tertentu je (kalau dah tahu awal-awal)
#
# Kali pertama run: auto setup nginx (port 18443) + register-server.py (port 18444), cert self-signed.
set -e
die(){ echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

TARGET=$1
AUTO=1
if [ -n "$TARGET" ]; then
  echo "$TARGET" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' || die "IP tak sah: $TARGET"
  AUTO=0
fi

SRC_DIR=$(cd "$(dirname "$0")" && pwd)
for f in arca-relay.sh pusat-vps.sh dns-geo.sh register-server.py; do
  [ -f "$SRC_DIR/$f" ] || die "$f tak jumpa dalam $SRC_DIR (letak sekali dengan buat-link.sh)"
done

WEBROOT=/var/www/activate_root
ACTDIR="$WEBROOT/activate"

# ===== 1) setup server aktivasi (sekali je, auto-skip kalau dah ada) =====
if ! command -v nginx >/dev/null 2>&1; then
  DEBIAN_FRONTEND=noninteractive apt-get install -y nginx openssl python3 >/dev/null 2>&1
fi
mkdir -p "$ACTDIR" "$WEBROOT/approved" /etc/geo-link
[ -s /etc/activate-ssl/act.crt ] || { mkdir -p /etc/activate-ssl; openssl req -x509 -nodes -newkey rsa:2048 \
  -keyout /etc/activate-ssl/act.key -out /etc/activate-ssl/act.crt -days 3650 -subj "/CN=activate" 2>/dev/null; }

if ! (nginx -T 2>/dev/null | grep -q "listen 18443"); then
  echo "Setup server aktivasi (nginx port 18443)..."
  mkdir -p /etc/nginx/sites-available /etc/nginx/sites-enabled
  cat > /etc/nginx/sites-available/activate.conf <<NGXEOF
server {
    listen 18443 ssl default_server;
    ssl_certificate /etc/activate-ssl/act.crt;
    ssl_certificate_key /etc/activate-ssl/act.key;
    root $WEBROOT;
    location / { autoindex off; }
}
NGXEOF
  ln -sf /etc/nginx/sites-available/activate.conf /etc/nginx/sites-enabled/activate.conf
  nginx -t 2>/tmp/nginx_act_test.log || { cat /tmp/nginx_act_test.log; die "nginx config tak sah."; }
  systemctl reload nginx 2>/dev/null || systemctl restart nginx
  command -v ufw >/dev/null 2>&1 && ufw allow 18443/tcp >/dev/null 2>&1
fi

if [ ! -f /etc/systemd/system/geo-link-register.service ]; then
  echo "Setup register-server (port 18444, terima request masuk)..."
  cp -p "$SRC_DIR/register-server.py" /usr/local/bin/geo-link-register.py
  chmod +x /usr/local/bin/geo-link-register.py
  cat > /etc/systemd/system/geo-link-register.service <<SVCEOF
[Unit]
Description=Geo-link register server (terima request aktivasi Smart DNS)
After=network-online.target

[Service]
ExecStart=/usr/bin/python3 /usr/local/bin/geo-link-register.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
SVCEOF
  systemctl daemon-reload
  systemctl enable --now geo-link-register >/dev/null 2>&1
  command -v ufw >/dev/null 2>&1 && ufw allow 18444/tcp >/dev/null 2>&1
else
  cp -p "$SRC_DIR/register-server.py" /usr/local/bin/geo-link-register.py
  systemctl restart geo-link-register 2>/dev/null || true
fi

# ===== 1b) token/chatid Telegram admin (sedia ada dari autoscript, /etc/per/token + /etc/per/id) =====
BOT_TOKEN=""; CHAT_ID=""
if [ -s /etc/per/token ] && [ -s /etc/per/id ]; then
  BOT_TOKEN=$(cat /etc/per/token); CHAT_ID=$(cat /etc/per/id)
else
  echo "AMARAN: /etc/per/token atau /etc/per/id tak jumpa - notification Telegram DISKIP (request tetap masuk, tengok: bash geo-link.sh senarai)."
fi

# ===== 2) dapatkan info relay Arca (bagi) - automatik buat baru ATAU reuse yg sedia ada =====
BAGI_IP=$TARGET
[ "$AUTO" = 1 ] && BAGI_IP=127.0.0.1   # link terbuka: IP sebenar belum tahu, bukak port lepas ni utk semua
RELAY_OUT=$(bash "$SRC_DIR/arca-relay.sh" bagi "$BAGI_IP" 2>&1) || { echo "$RELAY_OUT"; die "arca-relay.sh bagi gagal."; }
[ -s /root/.arca-relay-info ] || die "/root/.arca-relay-info tak jumpa lepas bagi."
MYIP=$(grep -oE 'Server ni : [0-9.]+' /root/.arca-relay-info | awk '{print $4}')
RPORT=$(grep -oE 'Port: [0-9]+' /root/.arca-relay-info | awk '{print $2}')
RUSER=$(grep -oE 'User: [^ ]+' /root/.arca-relay-info | awk '{print $2}')
RPASS=$(grep -oE 'Pass: [^ ]+' /root/.arca-relay-info | awk '{print $2}')
[ -n "$MYIP" ] && [ -n "$RPORT" ] && [ -n "$RUSER" ] && [ -n "$RPASS" ] || die "Gagal baca info relay."
if [ "$AUTO" = 1 ]; then
  # link terbuka: lindung guna user/pass SOCKS (dah random+secret), bukan IP-lock -- sebab IP sebenar
  # VPS orang tu belum tahu lagi masa jana link ni.
  iptables -C INPUT -p tcp --dport "$RPORT" -j ACCEPT 2>/dev/null \
    || iptables -I INPUT -p tcp --dport "$RPORT" -j ACCEPT
fi

# ===== 3) jana skrip gabungan + token rawak =====
HASH=$(openssl rand -hex 16)
OUT="$ACTDIR/$HASH.sh"

python3 - "$OUT" "$SRC_DIR/arca-relay.sh" "$SRC_DIR/pusat-vps.sh" "$SRC_DIR/dns-geo.sh" \
  "$TARGET" "$AUTO" "$MYIP" "$RPORT" "$RUSER" "$RPASS" "$HASH" "$BOT_TOKEN" "$CHAT_ID" <<'PYEOF'
import sys
out, relay, pusat, dns, target, auto, myip, rport, ruser, rpass, hash_, bot_token, chat_id = sys.argv[1:14]
auto = (auto == "1")
parts = []
parts.append("#!/bin/bash\nset -e\n")

if auto:
    parts.append('TARGET=$(curl -4 -s --max-time 6 ifconfig.me)\n')
    parts.append('[ -n "$TARGET" ] || TARGET=$(hostname -I | awk \'{print $1}\')\n')
    parts.append('[ -n "$TARGET" ] || { echo "RALAT: tak dapat kesan IP awam VPS ni."; exit 1; }\n')
else:
    parts.append(f'TARGET="{target}"\n')

# --- daftar request (masuk senarai geo-link.sh admin) ---
parts.append(f'curl -k -s --max-time 10 "https://{myip}:18444/req?hash={hash_}&ip=$TARGET" >/dev/null 2>&1 || true\n')

# --- gate: bagitau admin (kalau ada token) + tunggu approval sebelum buat apa-apa ---
if bot_token:
    txt = (f"VPS minta aktivasi Smart DNS%0AIP: $TARGET%0AHash: {hash_}"
           f"%0ASenarai+approve: bash geo-link.sh menu (kat VPS admin)")
    parts.append(
        f'curl -s --max-time 10 -d "chat_id={chat_id}&text={txt}" '
        f'"https://api.telegram.org/bot{bot_token}/sendMessage" >/dev/null 2>&1 || true\n'
    )
parts.append('echo "Request dihantar. Tunggu admin approve (boleh ambil masa)..."\n')
parts.append('CODE=000; TRIES=0\n')
parts.append('while [ "$TRIES" -lt 180 ]; do\n')
parts.append(f'  CODE=$(curl -k -s -o /dev/null -w "%{{http_code}}" --max-time 6 '
              f'"https://{myip}:18443/approved/{hash_}" 2>/dev/null || echo 000)\n')
parts.append('  [ "$CODE" = "200" ] && break\n')
parts.append('  TRIES=$((TRIES+1)); sleep 10\n')
parts.append('done\n')
parts.append('[ "$CODE" = "200" ] || { echo "RALAT: admin belum approve lagi (30 minit tamat). '
              'Run semula baris curl yang sama ni lepas admin approve."; exit 1; }\n')
parts.append('echo "DILULUSKAN. Pasang sekarang..."\n')

# --- lepas approve: pasang macam biasa (TARGET = IP VPS ni sendiri, dikesan/ditetapkan di atas) ---
parts.append("mkdir -p /root/.smartdns-install && cd /root/.smartdns-install\n")
parts.append("cat > arca-relay.sh <<'F1EOF'\n" + open(relay, encoding="utf-8").read() + "\nF1EOF\n")
parts.append("cat > pusat-vps.sh <<'F2EOF'\n" + open(pusat, encoding="utf-8").read() + "\nF2EOF\n")
parts.append("cat > dns-geo.sh <<'F3EOF'\n" + open(dns, encoding="utf-8").read() + "\nF3EOF\n")
parts.append("chmod +x arca-relay.sh pusat-vps.sh dns-geo.sh\n")
parts.append(f"bash arca-relay.sh guna {myip} {rport} {ruser} {rpass}\n")
parts.append('bash pusat-vps.sh pasang "$TARGET"\n')
parts.append('bash dns-geo.sh pasang "$TARGET"\n')
parts.append('echo "SIAP. VPS ni ($TARGET) dah masuk Smart DNS - bagi customer set DNS peranti dia = $TARGET"\n')
open(out, "w", encoding="utf-8").write("".join(parts))
print("OK")
PYEOF

[ -s "$OUT" ] || die "Gagal jana skrip aktivasi."
bash -n "$OUT" || die "Skrip aktivasi tak sah (syntax)."
chmod 644 "$OUT"

echo
echo "SIAP. Bagi link ni je kat orang tu (paste terus kat VPS dia):"
echo
echo "curl -fsSLk https://$MYIP:18443/activate/$HASH.sh | bash"
echo
echo "Lepas dia run, dia TUNGGU approval (tak terus pasang). Senarai + approve/off:"
echo
echo "bash geo-link.sh menu"
echo
