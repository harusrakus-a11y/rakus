#!/bin/bash
# pusat-vps.sh v1.4  (EKSPERIMEN)
# SERVER TENGAH untuk Smart DNS. Boleh jalan atas VPS KOSONG (mod standalone, config Xray sendiri + firewall nft
# kunci IP) ATAU atas VPS yang DAH ADA autoscript (mod GABUNG: domain disambung ke config Xray autoscript sedia
# ada, firewall/nft TAK disentuh supaya customer autoscript sedia ada tak terputus).
# Ia terima sambungan HTTPS/HTTP, baca nama domain (SNI), dan hantar domain dalam senarai ke Arca melalui tunnel.
# v1.4: "pasang" terus auto-settle gap (arca-bootstrap: outbound/sniffing/rules/geoip/marker/nginx) kat
#       penghujung install -- satu command je dah cukup untuk VPS baru sedia login Arca dan ikut laluan.
#
#   bash pusat-vps.sh pasang IP_VPS [IP_LAIN...]   pasang (auto-detect standalone/gabung)
#   bash pusat-vps.sh status                       semak Xray, mod, tunnel Arca dan ujian laluan
#   bash pusat-vps.sh tambah DOMAIN...             tambah domain ke senarai
#   bash pusat-vps.sh buang DOMAIN...              buang domain dari senarai
#   bash pusat-vps.sh senarai                      senarai domain dan IP yang dibenarkan
#   bash pusat-vps.sh ip tambah|buang IP...        urus IP yang dibenarkan (mod standalone sahaja)
#
# Tunnel ke Arca: skrip papar baris "sh /root/arca-install.sh IP rakus PASSWORD PORT" untuk di-paste kat Arca.
# Mod standalone: hanya IP dalam senarai boleh guna port 80 dan 443 (firewall nft).
# Mod gabung: port 80/443 kekal macam autoscript (terbuka untuk semua customer), cuma domain dalam senarai je
# dihantar ke Arca; selebihnya ikut routing asal autoscript. Backup config asal disimpan (*.pusatbak.<masa>).
die() { echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

G=${PUSAT_DIR:-/etc/geo-pusat}
D=${XRAY_DIR:-/usr/local/etc/xray}
X=${XRAY_BIN:-/usr/local/bin/xray}
CFG=$D/config.json
UNITS=${UNIT_DIR:-/etc/systemd/system}
NFT=${NFT_BIN:-$(command -v nft)}
SSHUSER=${SSHUSER:-rakus}
PASSFILE=${PASSFILE:-/root/.geo-pass}
TPORT=1081
CMD=$1; shift

DOMAIN_LALAI="linearjitp-playback.astro.com.my d25tgymtnqzu8s.cloudfront.net d1k2us671qcoau.cloudfront.net rtm.gov.my glueapi.io jpj.gov.my zuscoffee.com netflix.com nflxvideo.net nflximg.net nflxso.net nflxext.com axprod.net staevent.xyz tonton.com.my ott-1.xyz go-ott.xyz ott-nav.com pizzahut.com.my mpaasgw.tngdigital.com.my portal.uum.edu.my shopee.com.my shopeepay.com.my airpay.com.my seamoney.com monee.com spaylater.shopee.com.my maybank2u.com.my maybank.com.my cimbclicks.com.my cimb.com.my pbebank.com publicbank.com.my rhbgroup.com hongleongconnect.my hlb.com.my ambank.com.my bankislam.biz bankislam.com.my bsn.com.my touchngo.com.my grab.com boostpay.my fpx.com.my celcom.com.my digi.com.my celcomdigi.com.my maxis.com.my hotlink.com.my u.com.my yes.my moe.gov.my delima.edu.my idme.moe.gov.my sapsnkra.moe.gov.my eprestasi.moe.gov.my splkpm.moe.gov.my apdm.moe.gov.my hrmis2.gov.my sps.moe.gov.my moe-dl.edu.my astro.com.my astrogo.com.my astrogx.com astrogxcdn.com sooka.my stadiumastro.com umax.com.my dtv.com.my akamaihd.net akamaized.net unifi.com.my mptv.com.my xtra.com.my disneyplus.com disney-plus.net bamgrid.com primevideo.com amazonvideo.com pv-cdn.net hotstar.com hotstar.imgix.net viu.com hbo.com hbomax.com hbomaxcdn.com googlevideo.com gvt1.com gvt2.com edgekey.net edgesuite.net cloudfront.net"
# PERHATIAN: tiktok.com/tiktokv.com SENGAJA tak dimasukkan -- Arca (tunnel rumah) tak larat tahan burst
# sambungan TikTok Live, biar ikut laluan terus/VPS. Jangan tambah balik tiktok kat sini.

cat > /tmp/pusat_py.py <<'PYEOF'
import sys, json, re, os

# --- compile senarai domain jadi fail geosite.dat binary (format protobuf RASMI xray/v2ray, SAMA
# format dgn geoip.dat/geosite.dat awam) - supaya config.json xray cuma rujuk "ext:fail.dat:TAG",
# bukan senarai domain plaintext terus. Orang yang buka config.json takkan nampak domain sekali imbas;
# kena tahu format geosite + guna tool decompile (bukan senang macam cat/grep terus).
GEOSITE_DIR = "/usr/local/share/xray"
GEOSITE_FILE = "custom-geosite.dat"
GEOSITE_TAG = "CUSTOM"

def _varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F; n >>= 7
        out.append(b | 0x80 if n else b)
        if not n: return bytes(out)

def _ld(field_num, payload):
    return _varint((field_num << 3) | 2) + _varint(len(payload)) + payload

def _domain_msg(value):
    # Domain{ type=2 (subdomain match, sama makna dgn "domain:xxx"), value=xxx }
    return _varint((1 << 3) | 0) + _varint(2) + _ld(2, value.encode("utf-8"))

def tulis_geosite_dat(doms, tag=GEOSITE_TAG, geodir=GEOSITE_DIR, fname=GEOSITE_FILE):
    geosite_body = _ld(1, tag.encode("utf-8"))
    for d in doms:
        geosite_body += _ld(2, _domain_msg(d))
    geosite_list = _ld(1, geosite_body)
    os.makedirs(geodir, exist_ok=True)
    with open(os.path.join(geodir, fname), "wb") as f:
        f.write(geosite_list)

EXT_REF = "ext:%s:%s" % (GEOSITE_FILE, GEOSITE_TAG)

mod = sys.argv[1]
if mod == "xray":
    # senarai domain masuk via STDIN (bukan fail path) - admin punya enkrip_domains/dekrip_domains
    # yang hantar plaintext terus ke proses ni, tak pernah tulis plaintext ke disk langsung
    path = sys.argv[2]
    doms = [l.strip() for l in sys.stdin if l.strip()]
    tulis_geosite_dat(doms)
    cfg = {
        "log": {"loglevel": "warning", "access": "none"},
        "inbounds": [
            {"tag": "sni-tls", "listen": "0.0.0.0", "port": 443, "protocol": "dokodemo-door",
             "settings": {"address": "127.0.0.1", "port": 443, "network": "tcp"},
             "sniffing": {"enabled": True, "destOverride": ["tls"], "routeOnly": False}},
            {"tag": "sni-http", "listen": "0.0.0.0", "port": 80, "protocol": "dokodemo-door",
             "settings": {"address": "127.0.0.1", "port": 80, "network": "tcp"},
             "sniffing": {"enabled": True, "destOverride": ["http"], "routeOnly": False}},
        ],
        "outbounds": [
            {"tag": "blok", "protocol": "blackhole"},
            {"tag": "arca_out", "protocol": "socks",
             "settings": {"address": "127.0.0.1", "port": int(sys.argv[3])}},
        ],
        "routing": {"domainStrategy": "AsIs", "rules": [
            {"type": "field", "domain": [EXT_REF], "outboundTag": "arca_out"},
            {"type": "field", "network": "tcp,udp", "outboundTag": "blok"},
        ]},
    }
    open(path, "w").write(json.dumps(cfg, indent=2) + "\n")

elif mod == "gabung":
    # Sisip/kemaskini outbound+rule "arca_out" dalam config xray SEDIA ADA (text-based, elak musnahkan
    # comment/format autoscript yang bukan strict-JSON, cth "#vless" marker).
    path, tport = sys.argv[2], int(sys.argv[3])
    doms = [l.strip() for l in sys.stdin if l.strip()]
    tulis_geosite_dat(doms)
    s = open(path, encoding="utf-8").read()
    domlist = '"%s"' % EXT_REF

    if '"tag": "arca_out"' not in s and '"tag":"arca_out"' not in s:
        m = re.search(r'(\{\s*"protocol"\s*:\s*"blackhole".*?\})(\s*\])', s, re.S)
        if not m:
            print("TIADA_ANCHOR_OUTBOUND"); sys.exit(2)
        add = (',\n    {\n      "protocol": "socks",\n      "settings": {\n'
               '        "address": "127.0.0.1",\n        "port": %d\n      },\n'
               '      "tag": "arca_out"\n    }') % tport
        s = s[:m.end(1)] + add + s[m.end(1):]

    if '"outboundTag": "arca_out"' not in s and '"outboundTag":"arca_out"' not in s:
        m = re.search(r'("rules"\s*:\s*\[\s*)(\{)', s)
        if not m:
            print("TIADA_ANCHOR_ROUTING"); sys.exit(3)
        rule = ('{\n        "type": "field",\n        "domain": [\n          %s\n        ],\n'
                '        "outboundTag": "arca_out"\n      },\n      ') % domlist
        s = s[:m.end(1)] + rule + s[m.end(1):]
    else:
        s = re.sub(
            r'("domain"\s*:\s*\[)(.*?)(\]\s*,\s*"outboundTag"\s*:\s*"arca_out")',
            lambda mm: mm.group(1) + "\n          " + domlist + "\n        " + mm.group(3),
            s, count=1, flags=re.S
        )

    # Geoip:my -- IP mana-mana yang registered Malaysia pun ikut arca_out juga (catch-all,
    # tambahan kepada senarai domain di atas). Kena ada geoip.dat PENUH kat VPS (bukan versi
    # stripped-down) -- kalau "xray run -test" fail disebabkan geoip:my, mungkin geoip.dat
    # kena ganti versi penuh dari github.com/Loyalsoldier/v2ray-rules-dat.
    if '"geoip:my"' not in s:
        m = re.search(r'(\{\s*"type"\s*:\s*"field"\s*,\s*"domain"\s*:\s*\[.*?\]\s*,\s*"outboundTag"\s*:\s*"arca_out"\s*\})', s, re.S)
        if m:
            ip_rule = (',\n      {\n        "type": "field",\n        "ip": [\n          "geoip:my"\n        ],\n'
                       '        "outboundTag": "arca_out"\n      }')
            s = s[:m.end(1)] + ip_rule + s[m.end(1):]

    open(path, "w", encoding="utf-8").write(s)
    print("OK")
PYEOF

ip_sah() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' && [ "$(echo "$1" | awk -F. '{ok=1; for(i=1;i<=4;i++) if($i>255) ok=0; print ok}')" = 1 ]; }
domain_sah() { echo "$1" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$'; }

# --- senarai domain disimpan ENKRIPSI kat rehat ($ENCF), bukan plaintext $G/domains lagi. Sama
# corak macam dns-geo.sh: kunci diderive dari machine-id + garam (bukan disimpan dlm fail sebelah).
ENCF="$G/domains.enc"
_garam() { echo "bWFzaW4tc21hcnRkbnMtMjAyNg==" | base64 -d 2>/dev/null; }
_kunci() { { cat /etc/machine-id 2>/dev/null; _garam; } | sha256sum 2>/dev/null | awk '{print $1}'; }
enkrip_domains() { local k; k=$(_kunci); [ -n "$k" ] || return 1; openssl enc -aes-256-cbc -pbkdf2 -salt -pass "pass:$k" -out "$ENCF" 2>/dev/null; }
dekrip_domains() { [ -s "$ENCF" ] || return 1; local k; k=$(_kunci); [ -n "$k" ] || return 1; openssl enc -d -aes-256-cbc -pbkdf2 -salt -pass "pass:$k" -in "$ENCF" 2>/dev/null; }
baca_domains() { dekrip_domains; }
tulis_domains() { enkrip_domains; }
migrasi_lama_domains() {
  # VPS yang dah install versi plaintext lama ($G/domains) - migrate sekali ke enkripsi, padam lama.
  if [ -s "$G/domains" ] && [ ! -s "$ENCF" ]; then
    tulis_domains < "$G/domains"
    command -v shred >/dev/null 2>&1 && shred -u "$G/domains" 2>/dev/null || rm -f "$G/domains"
  fi
}
mkdir -p "$G" 2>/dev/null
migrasi_lama_domains

cari_xray_cfg() {   # cari config xray yang BETUL2 dipakai oleh proses xray yang running sekarang
  local p
  p=$(ps -ef | grep -o -- '-config [^ ]*' | grep -v grep | awk '{print $2}' | head -1)
  if [ -n "$p" ] && [ -f "$p" ]; then echo "$p"; return; fi
  for c in /etc/xray/config.json /usr/local/etc/xray/config.json; do
    [ -f "$c" ] && { echo "$c"; return; }
  done
}

jana_nft() {
  {
    echo "table inet geopusat"; echo "delete table inet geopusat"
    echo "table inet geopusat {"
    echo "  set benar4 { type ipv4_addr; elements = { 127.0.0.1$(for i in $(cat "$G/ips" 2>/dev/null); do echo -n ", $i"; done) } }"
    echo "  chain input {"
    echo "    type filter hook input priority -10; policy accept;"
    echo "    tcp dport { 80, 443 } ip saddr != @benar4 drop"
    echo "    tcp dport { 80, 443 } meta nfproto ipv6 drop"
    echo "  }"
    echo "}"
  } > "$G/pusat.nft"
}
terap_nft() {
  jana_nft
  $NFT -c -f "$G/pusat.nft" >/dev/null 2>&1 || die "Peraturan firewall tak sah. Tiada apa diubah."
  $NFT -f "$G/pusat.nft" || die "Gagal pasang firewall."
}
# Semak config xray; kalau gagal sebab geoip.dat rosak/hilang, muat turun semula & cuba sekali lagi.
# Kalau masih gagal, papar log sebenar (elak sorok error macam sebelum ni) & return 1.
cuba_fix_geoip() {
  local cfg="$1" log; log=$(mktemp)
  if $X run -test -config "$cfg" >"$log" 2>&1; then rm -f "$log"; return 0; fi
  if grep -qi "geodata\|geoip" "$log"; then
    echo "Geoip.dat rosak/hilang, muat turun semula..."
    local gpath gdir
    gpath=$(find / -xdev -name geoip.dat 2>/dev/null | head -1)
    gdir=$([ -n "$gpath" ] && dirname "$gpath" || echo /usr/local/share/xray)
    mkdir -p "$gdir"
    wget -q -O "$gdir/geoip.dat" "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat" 2>/dev/null
  fi
  if $X run -test -config "$cfg" >"$log" 2>&1; then rm -f "$log"; return 0; fi
  echo "RALAT ujian xray:"; cat "$log"; rm -f "$log"
  return 1
}
terap_xray() {   # mod STANDALONE sahaja: ganti sepenuhnya config xray dengan config pusat sendiri
  local doms; doms=$(baca_domains) || die "Gagal baca senarai domain (fail enkripsi rosak/hilang)."
  cp -p "$CFG" "$CFG.pusatbak" 2>/dev/null
  printf '%s\n' "$doms" | python3 /tmp/pusat_py.py xray "$CFG" $TPORT
  if ! cuba_fix_geoip "$CFG"; then
    [ -f "$CFG.pusatbak" ] && cp -p "$CFG.pusatbak" "$CFG"
    die "Config Xray tak lulus ujian. Dipulihkan."
  fi
  systemctl restart xray
}
gabung_xray() {   # mod GABUNG: sisip/kemaskini outbound+rule dalam config xray sedia ada (cth autoscript)
  local mcfg; mcfg=$(cat "$G/mergecfg" 2>/dev/null); [ -n "$mcfg" ] || die "Mod gabung tapi $G/mergecfg tiada."
  local doms; doms=$(baca_domains) || die "Gagal baca senarai domain (fail enkripsi rosak/hilang)."
  cp -p "$mcfg" "$mcfg.pusatbak.$(date +%s)"
  printf '%s\n' "$doms" | python3 /tmp/pusat_py.py gabung "$mcfg" $TPORT || die "Gagal gabung config xray sedia ada (format config tak dikenali)."
  if ! cuba_fix_geoip "$mcfg"; then
    cp -p "$(ls -t "$mcfg".pusatbak.* | head -1)" "$mcfg"
    die "Config gabungan tak lulus ujian. Dipulihkan."
  fi
  systemctl restart xray
}

case "$CMD" in
pasang)
  [ $# -ge 1 ] || die "Guna: bash pusat-vps.sh pasang IP_VPS [IP_LAIN...]   (IP awam VPS yang akan guna proksi ni)"
  for i in "$@"; do ip_sah "$i" || die "IP tak sah: $i"; done
  command -v apt-get >/dev/null || die "Skrip ni perlukan Debian atau Ubuntu (apt-get)."
  command -v openssl >/dev/null 2>&1 || die "openssl tak jumpa - perlukan utk simpan senarai domain enkripsi."

  # Kesan sama ada port 80/443 dah dipakai (autoscript) -> mod GABUNG, atau kosong -> mod STANDALONE
  MERGE=0; MCFG=""
  for p in 80 443; do
    O=$(ss -tlnp 2>/dev/null | grep -E "[:.]$p " | grep -v xray)
    if [ -n "$O" ]; then
      MCFG=$(cari_xray_cfg)
      [ -n "$MCFG" ] || die "Port $p dah dipakai program lain dan config xray sedia ada tak jumpa. Guna VPS tanpa autoscript, atau pasang Xray dulu."
      MERGE=1
    fi
  done

  if [ $MERGE = 1 ]; then
    echo "Autoscript/xray sedia ada dikesan ($MCFG) -> MOD GABUNG (firewall/nft TAK disentuh, port 80/443 kekal macam asal)."
    DEBIAN_FRONTEND=noninteractive apt-get install -y curl python3 openssl ca-certificates >/dev/null 2>&1
  else
    echo "VPS kosong -> MOD STANDALONE (config xray dan firewall sendiri)."
    DEBIAN_FRONTEND=noninteractive apt-get install -y curl nftables python3 openssl ca-certificates >/dev/null 2>&1
    NFT=${NFT_BIN:-$(command -v nft)}
    [ -n "$NFT" ] || die "nftables tak dapat dipasang."
  fi

  if [ ! -x "$X" ]; then
    echo "Pasang Xray (pemasang rasmi XTLS/Xray-install)..."
    bash -c "$(curl -fsSL https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install >/dev/null 2>&1
    [ -x "$X" ] || die "Xray tak dapat dipasang. Semak sambungan internet VPS ke github.com."
  fi

  mkdir -p "$G" "$D"
  [ -s "$ENCF" ] || printf '%s\n' $DOMAIN_LALAI | tulis_domains   # kekalkan senarai sedia ada kalau pasang semula
  printf '%s\n' "$@" > "$G/ips"

  # akaun tunnel untuk Arca (sama untuk kedua-dua mod)
  EXISTED=0; id "$SSHUSER" >/dev/null 2>&1 && EXISTED=1
  [ "$EXISTED" = 1 ] || useradd -m -s /bin/false "$SSHUSER"
  KNOWNPASS=1
  if [ -s "$PASSFILE" ]; then PASS=$(cat "$PASSFILE"); echo "$SSHUSER:$PASS" | chpasswd
  elif [ "$EXISTED" = 1 ]; then KNOWNPASS=0; PASS=""
  else
    PASS=$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 14); echo "$PASS" > "$PASSFILE"; chmod 600 "$PASSFILE"
    echo "$SSHUSER:$PASS" | chpasswd
  fi
  mkdir -p /etc/ssh/sshd_config.d
  cat > /etc/ssh/sshd_config.d/geo-$SSHUSER.conf <<EOF
Match User $SSHUSER
    PasswordAuthentication yes
    AllowTcpForwarding remote
    X11Forwarding no
    PermitTTY no
    ClientAliveInterval 15
    ClientAliveCountMax 2
EOF
  if sshd -t 2>/dev/null; then systemctl reload ssh 2>/dev/null || systemctl reload sshd 2>/dev/null
  else rm -f /etc/ssh/sshd_config.d/geo-$SSHUSER.conf; echo "AMARAN: config SSH tak sah, tetapan akaun $SSHUSER tak dipasang. Tunnel mungkin tak boleh guna password."; fi

  if [ $MERGE = 1 ]; then
    echo "$MCFG" > "$G/mergecfg"
    gabung_xray
  else
    rm -f "$G/mergecfg"
    terap_xray
    terap_nft
    cat > "$UNITS/geo-pusat-nft.service" <<EOF
[Unit]
Description=Geo pusat firewall (hanya IP dibenarkan guna port 80 dan 443)
After=network-online.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$NFT -f $G/pusat.nft
ExecStop=$NFT delete table inet geopusat
[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable --now xray >/dev/null 2>&1
    systemctl enable geo-pusat-nft >/dev/null 2>&1
  fi

  # Settle gap VPS baru terus (outbound/sniffing/rules/geoip/marker/nginx) supaya "pasang" sahaja dah cukup
  # -- server terus sedia untuk Arca login, tak payah run arca-bootstrap berasing lagi.
  echo
  echo "Settle gap VPS baru (outbound/sniffing/rules/geoip/marker/nginx)..."
  rm -f /tmp/arca-bootstrap.new
  if wget -q -T 8 -t 1 -O /tmp/arca-bootstrap.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-bootstrap.sh" 2>/dev/null \
     && [ "$(head -c2 /tmp/arca-bootstrap.new 2>/dev/null)" = "#!" ] && bash -n /tmp/arca-bootstrap.new 2>/dev/null; then
    mv /tmp/arca-bootstrap.new /usr/local/bin/arca-bootstrap && chmod +x /usr/local/bin/arca-bootstrap
    arca-bootstrap || echo "  AMARAN: arca-bootstrap jumpa masalah, tapi server tengah tetap siap. Boleh cuba run \"arca-bootstrap\" semula lepas ni."
  else
    rm -f /tmp/arca-bootstrap.new
    echo "  AMARAN: tak dapat muat turun arca-bootstrap.sh (semak internet VPS ke github.com). Run menu PUSAT (13) atau \"arca-bootstrap\" lepas ni."
  fi

  IP=$(curl -4 -s --max-time 6 ifconfig.me); [ -n "$IP" ] || IP=$(hostname -I | awk '{print $1}')
  SP=$(ss -tlnp 2>/dev/null | awk '/sshd/ {n=split($4,a,":"); print a[n]}' | sort -nu | head -1); SP=${SP:-22}
  echo
  echo "SERVER TENGAH SIAP ($([ $MERGE = 1 ] && echo 'mod GABUNG' || echo 'mod STANDALONE'))."
  echo "IP server tengah : $IP"
  [ $MERGE = 1 ] || echo "IP dibenarkan    : $(tr '\n' ' ' < "$G/ips")"
  echo "Domain dibenarkan: $(baca_domains | grep -c .) domain (lihat: bash pusat-vps.sh senarai)"
  echo
  if [ "$KNOWNPASS" = 1 ]; then
    echo "LANGKAH SETERUSNYA 1: paste baris ni SEKALI kat ARCA (terminal router)."
    echo "Baris ni muat turun arca-install.sh terus dari GitHub dulu, jadi selamat guna walaupun Arca baru reset/kosong:"
    echo
    echo "  wget -O /root/arca-install.sh https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-install.sh && sh /root/arca-install.sh $IP $SSHUSER $PASS $SP"
    echo
  else
    echo "Akaun $SSHUSER dah ada dan password tak diketahui, jadi tak ditukar. Kat Arca (lepas reset ke reinstall), paste:"
    echo
    echo "  wget -O /root/arca-install.sh https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-install.sh && sh /root/arca-install.sh $IP $SSHUSER PASSWORD_SEDIA_ADA $SP"
    echo
    echo "(tukar PASSWORD_SEDIA_ADA dengan password akaun $SSHUSER yang kau dah ada; port $SP)."
  fi
  if [ $MERGE = 1 ]; then
    echo "LANGKAH SETERUSNYA 2: port $SP (SSH) kena terbuka kat firewall penyedia VPS untuk Arca. Port 80/443 kekal terbuka macam autoscript -- customer sedia ada TAK terjejas."
  else
    echo "LANGKAH SETERUSNYA 2: buka port TCP 80 dan 443 kat firewall penyedia VPS (sebaiknya hanya untuk IP VPS dibenarkan), dan port $SP untuk Arca."
  fi
  echo "LANGKAH SETERUSNYA 3: lepas Arca keluar TUNNEL_HIDUP, run: bash pusat-vps.sh status"
  ;;

status)
  [ -s "$ENCF" ] || die "Belum dipasang. Guna: bash pusat-vps.sh pasang IP_VPS"
  echo "Xray            : $(systemctl is-active xray 2>/dev/null)"
  if [ -s "$G/mergecfg" ]; then
    echo "mod             : GABUNG dengan autoscript ($(cat "$G/mergecfg"))"
  elif $NFT list table inet geopusat >/dev/null 2>&1; then
    echo "firewall nft    : ada (IP dibenarkan: $(tr '\n' ' ' < "$G/ips"))"
  else
    echo "firewall nft    : TIADA (port 80/443 terbuka kepada semua, jalankan: bash pusat-vps.sh ip tambah IP)"
  fi
  TUN=$(curl -s -m 10 --socks5-hostname 127.0.0.1:$TPORT https://ipinfo.io/country)
  echo "laluan luar     : ${TUN:-TIDAK SAMBUNG}   (patut MY)"
  if [ -z "$TUN" ]; then
    echo "   Pihak luar belum sambung ke server ni, jadi server tak boleh sambung sendiri. Hubungi admin."
  fi
  DOMS_STATUS=$(baca_domains)
  T=www.netflix.com; printf '%s\n' "$DOMS_STATUS" | grep -qx netflix.com || T=$(printf '%s\n' "$DOMS_STATUS" | head -n 1)
  A=$(curl -sL -m 20 -o /dev/null -w '%{url_effective} %{http_code}' --resolve "$T:443:127.0.0.1" "https://$T/" 2>/dev/null)
  B=$(curl -sL -m 12 -o /dev/null -w '%{url_effective} %{http_code}' "https://$T/" 2>/dev/null)
  echo "ujian laluan    : melalui proksi SNI -> luar : ${A:-GAGAL}"
  echo "                  terus dari server tengah   : ${B:-tak dapat baca}"
  echo
  if [ -n "$A" ] && [ -n "$TUN" ] && [ "$A" != "$B" ]; then echo "Laluan BERFUNGSI. Seterusnya pasang dns-geo.sh kat VPS sekat geo."
  elif [ -n "$A" ] && [ -n "$TUN" ]; then echo "Laluan jawab sama macam terus. Mungkin domain ujian tak beza ikut negara. Cuba domain lain atau teruskan ujian dari VPS geo."
  else echo "Laluan belum berfungsi. Pastikan laluan luar sambung (MY) dahulu."; fi
  ;;

tambah|buang)
  [ -s "$ENCF" ] || die "Belum dipasang."
  [ $# -ge 1 ] || die "Guna: bash pusat-vps.sh $CMD domain1.com domain2.com"
  for d in "$@"; do domain_sah "$d" || die "Nama domain tak sah: $d"; done
  SENARAI=$(baca_domains) || die "Gagal baca senarai domain (fail enkripsi rosak/hilang)."
  if [ "$CMD" = tambah ]; then
    for d in "$@"; do
      if ! printf '%s\n' "$SENARAI" | grep -qx "$d"; then
        SENARAI=$(printf '%s\n%s\n' "$SENARAI" "$d")
      fi
    done
  else
    for d in "$@"; do SENARAI=$(printf '%s\n' "$SENARAI" | grep -vx "$d"); done
  fi
  [ -n "$SENARAI" ] || die "Senarai domain tak boleh kosong."
  printf '%s\n' "$SENARAI" | tulis_domains || die "Gagal simpan senarai domain (enkripsi)."
  if [ -s "$G/mergecfg" ]; then gabung_xray; else terap_xray; fi
  echo "SIAP. $(baca_domains | grep -c .) domain dalam senarai. Ingat: tambah juga kat VPS sekat geo (bash dns-geo.sh $CMD ...)."
  ;;

senarai)
  [ -s "$ENCF" ] || die "Belum dipasang."
  echo "IP dibenarkan:"; sed 's/^/   /' "$G/ips"
  D=$(baca_domains) || die "Gagal baca senarai domain (fail enkripsi rosak/hilang)."
  echo "Domain ($(printf '%s\n' "$D" | grep -c .)):"; printf '%s\n' "$D" | sed 's/^/   /'
  ;;

ip)
  [ -f "$G/ips" ] || die "Belum dipasang."
  [ -s "$G/mergecfg" ] && die "Mod GABUNG (autoscript) tak guna firewall IP-allowlist. Tiada apa diubah."
  SUB=$1; shift
  [ $# -ge 1 ] || die "Guna: bash pusat-vps.sh ip tambah|buang IP..."
  for i in "$@"; do ip_sah "$i" || die "IP tak sah: $i"; done
  IPT="$G/ips.baru"; cp "$G/ips" "$IPT"   # kerja atas salinan, fail asal tak disentuh kalau ada masalah
  case "$SUB" in
    tambah) for i in "$@"; do grep -qx "$i" "$IPT" || echo "$i" >> "$IPT"; done ;;
    buang) for i in "$@"; do grep -vx "$i" "$IPT" > "$IPT.t"; mv "$IPT.t" "$IPT"; done ;;
    *) rm -f "$IPT"; die "Guna: bash pusat-vps.sh ip tambah|buang IP..." ;;
  esac
  [ -s "$IPT" ] || { rm -f "$IPT"; die "Mesti ada sekurang-kurangnya satu IP dibenarkan. Tiada apa diubah. (Tambah IP lain dulu, baru buang yang ini.)"; }
  mv "$IPT" "$G/ips"
  terap_nft
  echo "SIAP. IP dibenarkan: $(tr '\n' ' ' < "$G/ips")"
  ;;

papar)   # reprint sahaja baris arca-install.sh (password sedia ada) - bila Arca reset/kosong dan nak sambung balik, tanpa ubah apa-apa kat VPS ni
  [ -s "$PASSFILE" ] || die "Belum dipasang (tiada password tersimpan). Guna: bash pusat-vps.sh pasang IP_VPS dahulu."
  PASS=$(cat "$PASSFILE")
  IP=$(curl -4 -s --max-time 6 ifconfig.me); [ -n "$IP" ] || IP=$(hostname -I | awk '{print $1}')
  SP=$(ss -tlnp 2>/dev/null | awk '/sshd/ {n=split($4,a,":"); print a[n]}' | sort -nu | head -1); SP=${SP:-22}
  echo "Paste baris ni kat ARCA (terminal router) - muat turun arca-install.sh dari GitHub dulu, selamat walaupun Arca baru reset/kosong:"
  echo
  echo "  wget -O /root/arca-install.sh https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-install.sh && sh /root/arca-install.sh $IP $SSHUSER $PASS $SP"
  ;;

arca-ssh)   # SSH terus masuk shell Arca (router) guna SOCKS proxy tunnel sedia ada (127.0.0.1:$TPORT -> socks Arca),
            # tak buka tunnel/port baru -- reuse laluan yang dah sambung. Password bila diminta: root Arca sendiri.
  command -v ncat >/dev/null 2>&1 || apt-get install -y ncat >/dev/null 2>&1
  command -v ncat >/dev/null 2>&1 || die "Gagal pasang ncat. Pasang manual: apt-get install -y ncat"
  exec ssh -o ProxyCommand="ncat --proxy-type socks5 --proxy 127.0.0.1:$TPORT %h %p" -p 22 root@127.0.0.1
  ;;

*)
  echo "Guna:  bash pusat-vps.sh pasang IP_VPS [IP_LAIN...] | status | tambah DOMAIN... | buang DOMAIN... | senarai | ip tambah|buang IP... | papar | arca-ssh"
  ;;
esac
