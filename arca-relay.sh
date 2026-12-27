#!/bin/bash
# arca-relay.sh v1 - sambungkan VPS BARU ikut laluan Arca MELALUI VPS yang DAH ADA tunnel terus
# (cth rakus), supaya tak payah daftar tunnel baru kat Arca (arca-install.sh) setiap kali nak VPS baru.
#
# Kat VPS yang DAH ADA tunnel ke Arca (ada arca_out sedia ada), bagi laluan kat VPS baru:
#   bash arca-relay.sh bagi IP_VPS_BARU
#   -> papar SATU baris command untuk run kat VPS baru (ada port/user/pass sekali).
#
# Kat VPS BARU, guna laluan yang dibagi tu (arca_out VPS ni akan point ke VPS sedia ada, bukan
# tunnel terus sendiri):
#   bash arca-relay.sh guna IP_VPS_SEDIA_ADA PORT USER PASS
#
# Lepas "guna", run arca-bootstrap.sh macam biasa kat VPS baru untuk settle sniffing/rules/geoip/
# marker/nginx (arca_out dia dah wujud lepas langkah ni, jadi arca-bootstrap just lengkapkan).
#
# Selamat run berulang (idempotent): "bagi" skip kalau dah ada relay dibuat, "guna" kemaskini je
# kalau arca_out dah ada tapi point ke tempat lain.
set -e
die() { echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

cari_cfg() {
  local p
  p=$(ps -ef | grep -o -- '-config [^ ]*' | grep -v grep | awk '{print $2}' | head -1)
  if [ -n "$p" ] && [ -f "$p" ]; then echo "$p"; return; fi
  for c in /etc/xray/config.json /usr/local/etc/xray/config.json; do
    [ -f "$c" ] && { echo "$c"; return; }
  done
}
ip_sah() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; }

MODE=$1; shift || true
[ -n "$MODE" ] || die "Guna: bagi IP_VPS_BARU   ATAU   guna IP_SEDIA_ADA PORT USER PASS"

X=$(command -v xray); [ -n "$X" ] || X=/usr/local/bin/xray
CFG=$(cari_cfg); [ -n "$CFG" ] || die "Config xray tak jumpa."
BAK="$CFG.bak-arcarelay-$(date +%s)"
cp -p "$CFG" "$BAK"
revert() { echo "RALAT - pulihkan backup asal ($BAK)..."; cp -p "$BAK" "$CFG"; exit 1; }

case "$MODE" in

bagi)
  NEWIP=$1
  [ -n "$NEWIP" ] || die "Guna: bagi IP_VPS_BARU"
  ip_sah "$NEWIP" || die "IP tak sah: $NEWIP"
  grep -q '"tag": "arca_out"' "$CFG" 2>/dev/null || grep -q '"tag":"arca_out"' "$CFG" 2>/dev/null \
    || die "VPS ni takde arca_out lagi -- kena VPS yang DAH ADA tunnel ke Arca sendiri (bukan tempat nak 'bagi')."

  RELAY_EXISTS=0
  if grep -q '"tag": "relay-in"' "$CFG" 2>/dev/null || grep -q '"tag":"relay-in"' "$CFG" 2>/dev/null; then
    RELAY_EXISTS=1
    [ -s /root/.arca-relay-info ] || die "Relay dah ada dalam config tapi /root/.arca-relay-info hilang. Semak manual."
    PORT=$(grep -oE 'Port: [0-9]+' /root/.arca-relay-info | awk '{print $2}')
    RUSER=$(grep -oE 'User: [^ ]+' /root/.arca-relay-info | awk '{print $2}')
    RPASS=$(grep -oE 'Pass: [^ ]+' /root/.arca-relay-info | awk '{print $2}')
    [ -n "$PORT" ] && [ -n "$RUSER" ] && [ -n "$RPASS" ] || die "Gagal baca port/user/pass dari /root/.arca-relay-info."
    echo "Relay dah pernah dibuat kat VPS ni (port/user/pass sedia ada dikekalkan) - tambah IP $NEWIP je kat firewall."
  fi

  if [ "$RELAY_EXISTS" = 0 ]; then
  PORT=$(( (RANDOM % 20000) + 30000 ))
  while ss -tln 2>/dev/null | grep -q ":$PORT "; do PORT=$(( (RANDOM % 20000) + 30000 )); done
  RUSER="r$(tr -dc 'a-z0-9' </dev/urandom | head -c6)"
  RPASS=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c16)

  cat > /tmp/arca_relay_py.py <<'PYEOF'
import re, sys
mod, path = sys.argv[1], sys.argv[2]
s = open(path, encoding="utf-8").read()

if mod == "bagi":
    port, user, pw = sys.argv[3], sys.argv[4], sys.argv[5]
    m = re.search(r'\]\s*,\s*"outbounds"', s)
    if not m:
        print("TIADA_ANCHOR_INBOUND"); sys.exit(2)
    inbound = (',\n    {\n      "tag": "relay-in",\n      "listen": "0.0.0.0",\n      "port": %s,\n'
               '      "protocol": "socks",\n      "settings": {\n        "auth": "password",\n'
               '        "accounts": [\n          {\n            "user": "%s",\n            "pass": "%s"\n'
               '          }\n        ],\n        "udp": false\n      }\n    }\n  ') % (port, user, pw)
    s = s[:m.start()] + inbound + s[m.start():]

    if '"inboundTag"' not in s or '"relay-in"' not in s:
        m2 = re.search(r'("rules"\s*:\s*\[\s*)(\{)', s)
        if not m2:
            print("TIADA_ANCHOR_ROUTING"); sys.exit(3)
        rule = ('{\n        "type": "field",\n        "inboundTag": [\n          "relay-in"\n        ],\n'
                '        "outboundTag": "arca_out"\n      },\n      ')
        s = s[:m2.end(1)] + rule + s[m2.end(1):]
    open(path, "w", encoding="utf-8").write(s)
    print("OK")

elif mod == "guna":
    exip, port, user, pw = sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6]
    new_settings = ('{\n        "address": "%s",\n        "port": %s,\n'
                     '        "user": "%s",\n        "pass": "%s"\n      }'
                     ) % (exip, port, user, pw)
    if '"tag": "arca_out"' in s or '"tag":"arca_out"' in s:
        m = re.search(
            r'(\{\s*"protocol"\s*:\s*"socks"\s*,\s*"settings"\s*:\s*)(\{.*?\})(\s*,\s*"tag"\s*:\s*"arca_out"\s*\})',
            s, re.S)
        if not m:
            print("TIADA_ANCHOR_ARCAOUT_SETTINGS"); sys.exit(4)
        s = s[:m.start(2)] + new_settings + s[m.end(2):]
    else:
        m = re.search(r'(\{\s*"protocol"\s*:\s*"blackhole".*?\})(\s*\]\s*,\s*"routing")', s, re.S)
        if not m:
            print("TIADA_ANCHOR_OUTBOUND"); sys.exit(2)
        add = ',\n    {\n      "protocol": "socks",\n      "settings": ' + new_settings + ',\n      "tag": "arca_out"\n    }'
        s = s[:m.end(1)] + add + s[m.end(1):]
    open(path, "w", encoding="utf-8").write(s)
    print("OK")
PYEOF

  OUT=$(python3 /tmp/arca_relay_py.py bagi "$CFG" "$PORT" "$RUSER" "$RPASS") || { rm -f /tmp/arca_relay_py.py; revert; }
  rm -f /tmp/arca_relay_py.py
  [ "$OUT" = "OK" ] || revert

  if ! $X run -test -config "$CFG" >/dev/null 2>&1; then revert; fi
  systemctl restart xray && echo "XRAY_OK"
  fi   # tutup "if RELAY_EXISTS = 0" - bahagian bawah ni (firewall + mesej) jalan utk KEDUA-DUA kes

  # -I selit kat ATAS chain (posisi 1), jadi kena selit DROP dulu (posisi 1), pastu ACCEPT (jadi posisi 1
  # baru, tolak DROP ke posisi 2) -- supaya ACCEPT disemak dulu, DROP tangkap selain daripada tu.
  iptables -C INPUT -p tcp --dport "$PORT" -j DROP 2>/dev/null \
    || iptables -I INPUT -p tcp --dport "$PORT" -j DROP
  iptables -C INPUT -p tcp --dport "$PORT" -s "$NEWIP" -j ACCEPT 2>/dev/null \
    || iptables -I INPUT -p tcp --dport "$PORT" -s "$NEWIP" -j ACCEPT

  MYIP=$(curl -4 -s --max-time 6 ifconfig.me); [ -n "$MYIP" ] || MYIP=$(hostname -I | awk '{print $1}')
  {
    echo "Relay dibuat untuk IP: $NEWIP"
    echo "Server ni : $MYIP   Port: $PORT   User: $RUSER   Pass: $RPASS"
  } > /root/.arca-relay-info
  chmod 600 /root/.arca-relay-info

  echo
  echo "SIAP. Kat VPS BARU ($NEWIP), run SATU baris ni:"
  echo
  echo "  wget -O arca-relay.sh https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-relay.sh && chmod +x arca-relay.sh && ./arca-relay.sh guna $MYIP $PORT $RUSER $RPASS"
  echo
  ;;

guna)
  EXIP=$1; PORT=$2; RUSER=$3; RPASS=$4
  [ -n "$RPASS" ] || die "Guna: guna IP_VPS_SEDIA_ADA PORT USER PASS"
  ip_sah "$EXIP" || die "IP tak sah: $EXIP"

  cat > /tmp/arca_relay_py.py <<'PYEOF'
import re, sys
mod, path = sys.argv[1], sys.argv[2]
s = open(path, encoding="utf-8").read()

if mod == "bagi":
    port, user, pw = sys.argv[3], sys.argv[4], sys.argv[5]
    m = re.search(r'\]\s*,\s*"outbounds"', s)
    if not m:
        print("TIADA_ANCHOR_INBOUND"); sys.exit(2)
    inbound = (',\n    {\n      "tag": "relay-in",\n      "listen": "0.0.0.0",\n      "port": %s,\n'
               '      "protocol": "socks",\n      "settings": {\n        "auth": "password",\n'
               '        "accounts": [\n          {\n            "user": "%s",\n            "pass": "%s"\n'
               '          }\n        ],\n        "udp": false\n      }\n    }\n  ') % (port, user, pw)
    s = s[:m.start()] + inbound + s[m.start():]

    if '"inboundTag"' not in s or '"relay-in"' not in s:
        m2 = re.search(r'("rules"\s*:\s*\[\s*)(\{)', s)
        if not m2:
            print("TIADA_ANCHOR_ROUTING"); sys.exit(3)
        rule = ('{\n        "type": "field",\n        "inboundTag": [\n          "relay-in"\n        ],\n'
                '        "outboundTag": "arca_out"\n      },\n      ')
        s = s[:m2.end(1)] + rule + s[m2.end(1):]
    open(path, "w", encoding="utf-8").write(s)
    print("OK")

elif mod == "guna":
    exip, port, user, pw = sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6]
    new_settings = ('{\n        "address": "%s",\n        "port": %s,\n'
                     '        "user": "%s",\n        "pass": "%s"\n      }'
                     ) % (exip, port, user, pw)
    if '"tag": "arca_out"' in s or '"tag":"arca_out"' in s:
        m = re.search(
            r'(\{\s*"protocol"\s*:\s*"socks"\s*,\s*"settings"\s*:\s*)(\{.*?\})(\s*,\s*"tag"\s*:\s*"arca_out"\s*\})',
            s, re.S)
        if not m:
            print("TIADA_ANCHOR_ARCAOUT_SETTINGS"); sys.exit(4)
        s = s[:m.start(2)] + new_settings + s[m.end(2):]
    else:
        m = re.search(r'(\{\s*"protocol"\s*:\s*"blackhole".*?\})(\s*\]\s*,\s*"routing")', s, re.S)
        if not m:
            print("TIADA_ANCHOR_OUTBOUND"); sys.exit(2)
        add = ',\n    {\n      "protocol": "socks",\n      "settings": ' + new_settings + ',\n      "tag": "arca_out"\n    }'
        s = s[:m.end(1)] + add + s[m.end(1):]
    open(path, "w", encoding="utf-8").write(s)
    print("OK")
PYEOF

  OUT=$(python3 /tmp/arca_relay_py.py guna "$CFG" "$EXIP" "$PORT" "$RUSER" "$RPASS") || { rm -f /tmp/arca_relay_py.py; revert; }
  rm -f /tmp/arca_relay_py.py
  [ "$OUT" = "OK" ] || revert

  if ! $X run -test -config "$CFG" >/dev/null 2>&1; then revert; fi
  systemctl restart xray && echo "XRAY_OK"

  echo "SIAP. arca_out VPS ni sekarang ikut laluan Arca melalui $EXIP:$PORT (bukan tunnel sendiri)."
  echo "Lepas ni run arca-bootstrap.sh macam biasa untuk settle sniffing/rules/geoip/marker/nginx:"
  echo "  wget -O arca-bootstrap.sh https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-bootstrap.sh && chmod +x arca-bootstrap.sh && ./arca-bootstrap.sh"
  ;;

*)
  die "Guna: bagi IP_VPS_BARU   (kat VPS yang DAH ADA tunnel)   ATAU   guna IP_SEDIA_ADA PORT USER PASS   (kat VPS BARU)"
  ;;
esac
