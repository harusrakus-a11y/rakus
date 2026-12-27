#!/bin/bash
# arca-bootstrap.sh
# Settle SEMUA gap bila run lepas "pusat-vps.sh pasang <IP>" kat VPS baru:
#   1) outbound arca_out wujud + letak last + domainStrategy UseIP
#   2) sniffing hidup kat semua inbound (except api)
#   3) rule asas domain+ip untuk arca_out
#   4) geoip.dat rosak/hilang -> muat turun semula
#   5) pulihkan marker #vless/#vlessgrpc/#vmess/#trojanws (akaun baru guna menu 3 senyap gagal kalau marker hilang)
#   6) nginx cert hilang -> generate self-signed
# Selamat run BERULANG KALI (idempotent) - VPS baru atau lama pun boleh.
set -e

CFG=/etc/xray/config.json
[ -f "$CFG" ] || CFG=/usr/local/etc/xray/config.json
[ -f "$CFG" ] || { echo "RALAT: config xray tak jumpa"; exit 1; }

BAK="$CFG.bak-arcabootstrap-$(date +%s)"
cp "$CFG" "$BAK"

revert() {
    echo "RALAT - pulihkan backup asal ($BAK)..."
    cp "$BAK" "$CFG"
    exit 1
}

XRAY_BIN=$(command -v xray || echo /usr/local/bin/xray)

# ===== 1-3) outbound + sniffing + rules =====
python3 << 'PYEOF'
import json, re, os
cfg_path = "/etc/xray/config.json" if os.path.exists("/etc/xray/config.json") else "/usr/local/etc/xray/config.json"
with open(cfg_path) as f:
    raw = f.read()
stripped = re.sub(r'^\s*#.*$', '', raw, flags=re.M)
data = json.loads(stripped)
changed = []

outs = data.setdefault('outbounds', [])
tags = [o.get('tag') for o in outs]
if 'arca_out' not in tags:
    outs.append({"tag": "arca_out", "domainStrategy": "UseIP", "protocol": "socks",
                 "settings": {"address": "127.0.0.1", "port": 1081}})
    changed.append("outbound_added")
else:
    for o in outs:
        if o.get('tag') == 'arca_out' and 'domainStrategy' not in o:
            o['domainStrategy'] = 'UseIP'
            changed.append("outbound_domainstrategy_added")
        if o.get('tag') == 'arca_out' and isinstance(o.get('settings'), dict) and 'servers' in o['settings']:
            srv = (o['settings'].get('servers') or [{}])[0]
            flat = {"address": srv.get("address", "127.0.0.1"), "port": srv.get("port", 1081)}
            users = srv.get('users') or []
            if users:
                flat['user'] = users[0].get('user')
                flat['pass'] = users[0].get('pass')
            o['settings'] = flat
            changed.append("outbound_settings_flattened")
    if outs[0].get('tag') == 'arca_out' and len(outs) > 1:
        outs.append(outs.pop(0))
        changed.append("outbound_reordered")

for inb in data.get('inbounds', []):
    if inb.get('tag') == 'api':
        continue
    sniff = inb.get('sniffing') or {}
    if not sniff.get('enabled'):
        inb['sniffing'] = {"enabled": True, "destOverride": ["http", "tls", "quic"]}
        changed.append("sniffing:" + str(inb.get('protocol')))

routing = data.setdefault('routing', {})
if 'domainStrategy' not in routing:
    routing['domainStrategy'] = 'IPIfNonMatch'
    changed.append('routing_domainstrategy_added')
rules = routing.setdefault('rules', [])
has_domain = any(r.get('outboundTag') == 'arca_out' and 'domain' in r for r in rules)
has_ip = any(r.get('outboundTag') == 'arca_out' and 'ip' in r for r in rules)
new_rules = []
if not has_domain:
    new_rules.append({"type": "field", "domain": [], "outboundTag": "arca_out"})
    changed.append("domain_rule_added")
if not has_ip:
    new_rules.append({"type": "field", "ip": ["geoip:my"], "outboundTag": "arca_out"})
    changed.append("ip_rule_added")
routing['rules'] = new_rules + rules

if changed:
    # tulis balik HANYA bila ada perubahan sebenar - json.dump akan buang
    # semua baris marker #vless/#vlessgrpc/#vmess/#trojanws (step 5 akan pulihkan
    # semula lepas ni), jadi elak tulis kalau takde apa nak diubah (jaga idempoten)
    with open(cfg_path, 'w') as f:
        json.dump(data, f, indent=2)
print("LANGKAH 1-3:", changed if changed else ["takde_perubahan"])
PYEOF

# ===== 4) geoip.dat rosak -> muat turun semula (test dulu, baru decide) =====
if ! "$XRAY_BIN" run -test -c "$CFG" >/tmp/arca_test1.log 2>&1; then
    if grep -qi "geodata\|geoip" /tmp/arca_test1.log; then
        echo "Geoip rosak/hilang, muat turun semula..."
        GEOIP_PATH=$(find / -xdev -name geoip.dat 2>/dev/null | head -1)
        GEOIP_DIR=$([ -n "$GEOIP_PATH" ] && dirname "$GEOIP_PATH" || echo /usr/local/share/xray)
        mkdir -p "$GEOIP_DIR"
        wget -q -O "$GEOIP_DIR/geoip.dat" "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat" || true
        if ! "$XRAY_BIN" run -test -c "$CFG" >/tmp/arca_test1.log 2>&1; then
            echo "RALAT: masih gagal lepas muat turun geoip:"; tail -15 /tmp/arca_test1.log; revert
        fi
    else
        echo "RALAT: ujian xray gagal (bukan geoip):"; tail -15 /tmp/arca_test1.log; revert
    fi
fi

# ===== 5) pulihkan marker akaun (#vless/#vlessgrpc/#vmess/#trojanws) =====
python3 << 'PYEOF'
import json, re, os
cfg_path = "/etc/xray/config.json" if os.path.exists("/etc/xray/config.json") else "/usr/local/etc/xray/config.json"
with open(cfg_path) as f:
    raw = f.read()
stripped = re.sub(r'^\s*#.*$', '', raw, flags=re.M)
data = json.loads(stripped)
lines = raw.split('\n')
inserts = []

for inb in data.get('inbounds', []):
    if inb.get('tag') == 'api':
        continue
    proto = inb.get('protocol')
    net = (inb.get('streamSettings') or {}).get('network')
    marker = None
    if proto == 'vless' and net == 'ws':
        marker = '#vless'
    elif proto == 'vless' and net == 'grpc':
        marker = '#vlessgrpc'
    elif proto == 'vmess':
        marker = '#vmess'
    elif proto == 'trojan':
        marker = '#trojanws'
    if not marker:
        continue
    clients = (inb.get('settings') or {}).get('clients') or []
    if not clients:
        continue
    base_val = clients[0].get('id') or clients[0].get('password')
    if not base_val:
        continue
    port = str(inb.get('port'))
    port_pat = re.compile(r'"port"\s*:\s*"?' + re.escape(port) + r'"?\s*[,}]')
    port_line = next((i for i, ln in enumerate(lines) if port_pat.search(ln)), None)
    if port_line is None:
        continue
    base_line = next((i for i in range(port_line, min(port_line + 300, len(lines))) if base_val in lines[i]), None)
    if base_line is None:
        continue
    already = any(lines[i].strip() == marker for i in range(base_line, min(base_line + 20, len(lines))))
    if already:
        continue
    close_line = next((i for i in range(base_line, min(base_line + 20, len(lines))) if re.match(r'^\s*\}\s*,?\s*$', lines[i])), None)
    if close_line is None:
        continue
    inserts.append((close_line, marker))

for idx, marker in sorted(inserts, key=lambda x: -x[0]):
    lines.insert(idx, marker)

if inserts:
    with open(cfg_path, 'w') as f:
        f.write('\n'.join(lines))
    print("LANGKAH 5 (marker):", [m for _, m in inserts])
else:
    print("LANGKAH 5 (marker): takde_perubahan")
PYEOF

# ===== validasi akhir =====
if ! grep -v '^#' "$CFG" | jq empty >/dev/null 2>&1; then
    echo "RALAT: JSON rosak lepas marker-restore"; revert
fi
if ! "$XRAY_BIN" run -test -c "$CFG" >/tmp/arca_test2.log 2>&1; then
    echo "RALAT: ujian xray gagal lepas marker-restore:"; tail -15 /tmp/arca_test2.log; revert
fi

systemctl restart xray && echo "XRAY_OK"
systemctl is-active xray

# ===== 6) nginx cert hilang -> self-signed (semak SEMUA fail conf, bukan satu je) =====
if command -v nginx >/dev/null 2>&1; then
    FIXED=0
    for CONF in $(grep -rl "ssl_certificate " /etc/nginx/ 2>/dev/null); do
        CRT=$(grep -m1 "ssl_certificate " "$CONF" | awk '{print $2}' | tr -d ';')
        KEY=$(grep -m1 "ssl_certificate_key " "$CONF" | awk '{print $2}' | tr -d ';')
        if [ -n "$CRT" ] && [ ! -s "$CRT" ]; then
            echo "Nginx cert hilang ($CONF -> $CRT), generate self-signed..."
            mkdir -p "$(dirname "$CRT")" "$(dirname "$KEY")"
            openssl req -x509 -nodes -newkey rsa:2048 -keyout "$KEY" -out "$CRT" -days 3650 -subj "/CN=localhost" 2>/dev/null
            FIXED=1
        fi
    done
    if [ "$FIXED" = 1 ]; then
        if nginx -t 2>/tmp/nginx_test.log; then
            systemctl restart nginx && echo "NGINX_CERT_OK"
        else
            echo "AMARAN: nginx -t gagal, semak manual:"; cat /tmp/nginx_test.log
        fi
    fi
fi

echo "SELESAI - semua gap settle."
