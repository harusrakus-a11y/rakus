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
  # letak terus dalam conf.d - ramai autoscript nginx (nginx.org build) cuma include conf.d/*.conf,
  # TAK include sites-enabled langsung (fail kat situ senyap diabaikan walaupun nginx -t lulus)
  mkdir -p /etc/nginx/conf.d
  cat > /etc/nginx/conf.d/activate.conf <<NGXEOF
server {
    listen 18443 ssl default_server;
    ssl_certificate /etc/activate-ssl/act.crt;
    ssl_certificate_key /etc/activate-ssl/act.key;
    root $WEBROOT;
    location / { autoindex off; }
}
NGXEOF
  rm -f /etc/nginx/sites-available/activate.conf /etc/nginx/sites-enabled/activate.conf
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
TAGNAME="out_${HASH:0:12}"   # nama tag xray RAWAK setiap install - ganti "arca_out" supaya config
                             # xray kat VPS customer tak ada nama/jenama yang boleh dikesan terus

python3 - "$OUT" "$SRC_DIR/arca-relay.sh" "$SRC_DIR/pusat-vps.sh" "$SRC_DIR/dns-geo.sh" \
  "$TARGET" "$AUTO" "$MYIP" "$RPORT" "$RUSER" "$RPASS" "$HASH" "$BOT_TOKEN" "$CHAT_ID" "$TAGNAME" <<'PYEOF'
import re
import sys
out, relay, pusat, dns, target, auto, myip, rport, ruser, rpass, hash_, bot_token, chat_id, tagname = sys.argv[1:15]
auto = (auto == "1")

def buang_subcommand_bahaya(teks, nama_set):
    # Buang blok "nama)" ... ";;" terus dari pusat-vps.sh SEBELUM disalin ke VPS customer -
    # papar (papar balik password akaun tunnel) dan arca-ssh (cuba masuk terus router Arca guna
    # tunnel sedia ada) sepatutnya admin-only, tapi kalau salinan PENUH diletak kat VPS customer,
    # customer (ada root kat VPS dia) boleh run subcommand ni sendiri. Master copy admin (repo ni,
    # untuk VPS admin sendiri) TAK disentuh - cuma salinan yang dihantar kat orang lain kena buang.
    baris = teks.split("\n")
    pat = re.compile(r'^(' + '|'.join(re.escape(n) for n in nama_set) + r')\)')
    keluar, i, n = [], 0, len(baris)
    while i < n:
        if pat.match(baris[i]):
            i += 1
            while i < n and baris[i].strip() != ";;":
                i += 1
            i += 1
            if i < n and baris[i].strip() == "":
                i += 1
            continue
        keluar.append(baris[i])
        i += 1
    hasil = "\n".join(keluar)
    hasil = hasil.replace(' | papar | arca-ssh"', '"')
    return hasil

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
# Output install (arca-bootstrap, password akaun tunnel, senarai domain, dll) DISOROK dari skrin -
# org yang run skrip ni cuma nampak "DILULUSKAN... SIAP", bukan details dalaman/kredential.
parts.append("mkdir -p /root/.smartdns-install && cd /root/.smartdns-install\n")
# Ganti tag "arca_out" -> nama rawak (tagname) dalam SALINAN yang pasang kat VPS customer sahaja -
# fungsi 100% sama (xray tak kisah nama tag), cuma config.json VPS tu takde "arca_out" literal lagi.
relay_selamat = open(relay, encoding="utf-8").read().replace("arca_out", tagname)
pusat_selamat = buang_subcommand_bahaya(open(pusat, encoding="utf-8").read(), {"papar", "arca-ssh"})
pusat_selamat = pusat_selamat.replace("arca_out", tagname)
parts.append("cat > arca-relay.sh <<'F1EOF'\n" + relay_selamat + "\nF1EOF\n")
parts.append("cat > pusat-vps.sh <<'F2EOF'\n" + pusat_selamat + "\nF2EOF\n")
parts.append("cat > dns-geo.sh <<'F3EOF'\n" + open(dns, encoding="utf-8").read() + "\nF3EOF\n")
parts.append("chmod +x arca-relay.sh pusat-vps.sh dns-geo.sh\n")
parts.append('LOG=/root/.smartdns-install/install.log\n')
# PENTING: guna && (bukan ;) antara langkah - "; " je buat exit status group ikut ARAHAN TERAKHIR
# sahaja (kalau langkah tengah gagal tapi yang akhir berjaya, if dibawah silap anggap semua ok)
parts.append(f'if {{ bash arca-relay.sh guna {myip} {rport} {ruser} {rpass} && '
              'bash pusat-vps.sh pasang "$TARGET" && bash dns-geo.sh pasang "$TARGET"; '
              '} > "$LOG" 2>&1; then\n')
parts.append('  echo "SIAP. VPS ni ($TARGET) dah masuk Smart DNS - bagi customer set DNS peranti dia = $TARGET"\n')
# Check-in berkala (cron) - guna balik URL approved/HASH yang sama (nginx dah ada, tiada backend baru).
# Admin "off" kat geo-link.sh buang marker approved tu -> kali cron seterusnya VPS ni auto "mati"
# (dnsmasq stop). Admin "approve" balik -> marker wujud semula -> auto "hidup". ~3 minit lengah.
parts.append(f'  echo "{myip}" > /root/.smartdns-install/admin-ip\n')
parts.append(f'  echo "{hash_}" > /root/.smartdns-install/hash\n')
parts.append("  cat > /root/.smartdns-install/check-status.sh <<'CHKEOF'\n")
parts.append("#!/bin/bash\n")
parts.append("cd /root/.smartdns-install || exit 0\n")
parts.append('ADMIN=$(cat admin-ip 2>/dev/null); HASH=$(cat hash 2>/dev/null)\n')
parts.append('[ -n "$ADMIN" ] && [ -n "$HASH" ] || exit 0\n')
parts.append('CODE=$(curl -k -s -o /dev/null -w "%{http_code}" --max-time 8 "https://$ADMIN:18443/approved/$HASH" 2>/dev/null || echo 000)\n')
parts.append('if [ "$CODE" = "200" ]; then bash dns-geo.sh hidup; else bash dns-geo.sh mati; fi\n')
parts.append("CHKEOF\n")
parts.append('  chmod +x /root/.smartdns-install/check-status.sh\n')
parts.append('  CRONLINE="*/3 * * * * bash /root/.smartdns-install/check-status.sh >>/root/.smartdns-install/check.log 2>&1"\n')
parts.append('  (crontab -l 2>/dev/null | grep -vF "check-status.sh"; echo "$CRONLINE") | crontab -\n')
# arca-relay.sh + pusat-vps.sh cuma tools SEKALI-GUNA (dah tulis config xray/socks, xray jalan sendiri
# lepas tu tanpa perlukan fail ni lagi) - buang terus dari cakera VPS ni supaya tiada kaedah/cara
# tanam tertinggal utk dibaca. dns-geo.sh KEKAL (perlu utk cron hidup/mati + tambah/buang/senarai domain).
# Install/config semula lepas ni: run balik link aktivasi (semua langkah tu idempoten, selamat run balik).
parts.append('  rm -f /root/.smartdns-install/arca-relay.sh /root/.smartdns-install/pusat-vps.sh\n')
if bot_token:
    parts.append(
        f'  curl -s --max-time 10 -d "chat_id={chat_id}&text=Smart DNS SIAP dipasang kat $TARGET (hash {hash_})" '
        f'"https://api.telegram.org/bot{bot_token}/sendMessage" >/dev/null 2>&1 || true\n'
    )
parts.append('else\n')
parts.append('  echo "RALAT semasa pasang. Hubungi admin untuk semak."\n')
parts.append('  exit 1\n')
parts.append('fi\n')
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
