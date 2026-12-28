#!/bin/bash
# dns-geo.sh v1.2
# VPS DNS untuk Smart DNS: bila customer set DNS peranti/router dia = IP VPS ni, domain dalam senarai
# (Netflix, Astro, bank MY, dll - senarai sama macam pusat-vps.sh) akan dijawab terus dengan IP_PUSAT
# (VPS yang dah jalan pusat-vps.sh - boleh VPS ni sendiri, atau VPS lain). Pusat tu yang terima
# sambungan, baca SNI, dan hantar ke laluan luar. Domain LAIN semua terus resolve normal (forward ke DNS
# awam) - internet customer lain tak terjejas, dan customer tak nampak pun domain/config kat sini,
# cuma letak 1 IP je kat setting DNS dia.
#
# Senarai domain TAK disimpan plaintext kat disk - disimpan enkripsi ($G/domains.enc). Fail dnsmasq
# yang dnsmasq baca terus (ada "address=/domain/ip" literal) pula disimpan kat /dev/shm (RAM, tmpfs),
# bukan disk - hilang automatik lepas reboot. $CONF kat /etc/dnsmasq.d/ cuma pointer statik
# ("conf-file=...") yang tak reveal domain apa-apa pun. ExecStartPre (drop-in systemd, lihat
# subcommand "_jana") jana balik fail /dev/shm tu sebelum dnsmasq start lepas reboot.
#
#   bash dns-geo.sh pasang IP_PUSAT      pasang dnsmasq; domain dlm senarai -> IP_PUSAT
#   bash dns-geo.sh tambah DOMAIN...     tambah domain
#   bash dns-geo.sh buang DOMAIN...      buang domain
#   bash dns-geo.sh senarai              senarai domain + IP pusat
#   bash dns-geo.sh status               semak dnsmasq jalan, port 53, bilangan domain
#   bash dns-geo.sh hidup                hidupkan balik Smart DNS (lepas dimatikan)
#   bash dns-geo.sh mati                 matikan Smart DNS (dnsmasq stop, tak jawab DNS lagi)
die(){ echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

G=/etc/geo-dns
CONF=/etc/dnsmasq.d/geo-dns.conf      # stub statik SAHAJA - cuma "conf-file=..." pointer, tak reveal domain
LIVE=/dev/shm/.geo-dns-live.conf      # fail SEBENAR (address=/domain/ip) - RAM/tmpfs, bukan disk
ENCF="$G/domains.enc"                 # senarai domain disimpan ENCRYPTED kat sini (bukan plaintext)
PUSATFILE="$G/pusat-ip"
CMD=$1; shift

DOMAIN_LALAI="linearjitp-playback.astro.com.my d25tgymtnqzu8s.cloudfront.net d1k2us671qcoau.cloudfront.net rtm.gov.my glueapi.io jpj.gov.my zuscoffee.com netflix.com nflxvideo.net nflximg.net nflxso.net nflxext.com axprod.net staevent.xyz tonton.com.my ott-1.xyz go-ott.xyz ott-nav.com pizzahut.com.my mpaasgw.tngdigital.com.my portal.uum.edu.my shopee.com.my shopeepay.com.my airpay.com.my seamoney.com monee.com spaylater.shopee.com.my maybank2u.com.my maybank.com.my cimbclicks.com.my cimb.com.my pbebank.com publicbank.com.my rhbgroup.com hongleongconnect.my hlb.com.my ambank.com.my bankislam.biz bankislam.com.my bsn.com.my touchngo.com.my grab.com boostpay.my fpx.com.my celcom.com.my digi.com.my celcomdigi.com.my maxis.com.my hotlink.com.my u.com.my yes.my moe.gov.my delima.edu.my idme.moe.gov.my sapsnkra.moe.gov.my eprestasi.moe.gov.my splkpm.moe.gov.my apdm.moe.gov.my hrmis2.gov.my sps.moe.gov.my moe-dl.edu.my astro.com.my astrogo.com.my astrogx.com astrogxcdn.com sooka.my stadiumastro.com umax.com.my dtv.com.my akamaihd.net akamaized.net unifi.com.my mptv.com.my xtra.com.my disneyplus.com disney-plus.net bamgrid.com primevideo.com amazonvideo.com pv-cdn.net hotstar.com hotstar.imgix.net viu.com hbo.com hbomax.com hbomaxcdn.com googlevideo.com gvt1.com gvt2.com edgekey.net edgesuite.net cloudfront.net"

ip_sah() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' && [ "$(echo "$1" | awk -F. '{ok=1; for(i=1;i<=4;i++) if($i>255) ok=0; print ok}')" = 1 ]; }
domain_sah() { echo "$1" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$'; }

# --- enkripsi senarai domain kat rehat (at-rest) - kunci TAK disimpan dlm fail berasingan (elak orang
# jumpa kunci sebelah fail .enc terus), sebaliknya diderive dari machine-id VPS tu sendiri + "garam"
# (garam ni cuma naikkan bar sikit - bukan military-grade, tapi cukup elak "cat satu fail nampak semua")
_garam() { echo "bWFzaW4tc21hcnRkbnMtMjAyNg==" | base64 -d 2>/dev/null; }
_kunci() { { cat /etc/machine-id 2>/dev/null; _garam; } | sha256sum 2>/dev/null | awk '{print $1}'; }

enkrip_domains() {   # stdin -> $ENCF
  local k; k=$(_kunci); [ -n "$k" ] || return 1
  openssl enc -aes-256-cbc -pbkdf2 -salt -pass "pass:$k" -out "$ENCF" 2>/dev/null
}
dekrip_domains() {   # $ENCF -> stdout
  [ -s "$ENCF" ] || return 1
  local k; k=$(_kunci); [ -n "$k" ] || return 1
  openssl enc -d -aes-256-cbc -pbkdf2 -salt -pass "pass:$k" -in "$ENCF" 2>/dev/null
}
baca_domains() { dekrip_domains; }      # senarai domain (plaintext, hanya dlm memori/stdout) <- $ENCF
tulis_domains() { enkrip_domains; }     # stdin -> $ENCF (enkripkan terus, tak pernah tulis plaintext ke disk)

# --- geosite .dat (xray, ditulis oleh pusat-vps.sh masa pasang) disegerak dengan senarai domain kat
# sini: "mati" kosongkan kandungan (tiada domain boleh dibaca walau guna "strings" lepas ni), "hidup"/
# tambah/buang isi balik senarai sebenar. Xray sendiri TAK disentuh/restart - laluan baru dah pun
# berhenti kat dnsmasq (toggle sebenar), ni cuma bersihkan jejak atas cakera. Format BYTE-SAMA dgn
# pusat-vps.sh punya tulis_geosite_dat() (protobuf geosite rasmi xray/v2ray) - fail tu disalin terus
# (bukan ditulis semula dari asal) sebab pusat-vps.sh dipadam dari VPS lepas install (Fix F).
GEOX=/usr/local/share/xray
GEOXF="$GEOX/custom-geosite.dat"
read -r -d '' _GEOSITE_PY <<'PYEOF'
import sys
def _varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F; n >>= 7
        out.append(b | 0x80 if n else b)
        if not n: break
    return bytes(out)
def _ld(fn, payload): return _varint((fn << 3) | 2) + _varint(len(payload)) + payload
def _domain_msg(v): return _varint((1 << 3) | 0) + _varint(2) + _ld(2, v.encode("utf-8"))
doms = [l.strip() for l in sys.stdin if l.strip()]
body = _ld(1, b"CUSTOM")
for d in doms:
    body += _ld(2, _domain_msg(d))
open(sys.argv[1], "wb").write(_ld(1, body))
PYEOF
_tulis_geosite() {   # stdin = senarai domain (boleh kosong) -> compile & tulis $GEOXF (atomic)
  [ -d "$GEOX" ] || { cat >/dev/null; return 0; }   # xray (pusat-vps.sh) tak dipasang kat VPS ni - skip senyap
  command -v python3 >/dev/null 2>&1 || { cat >/dev/null; return 0; }
  local tmp; tmp=$(mktemp "$GEOX/.geosite.XXXXXX" 2>/dev/null) || { cat >/dev/null; return 0; }
  if python3 -c "$_GEOSITE_PY" "$tmp" && [ -s "$tmp" ]; then mv -f "$tmp" "$GEOXF"; else rm -f "$tmp"; fi
}

migrasi_lama() {
  # VPS yang dah install versi LAMA (dns-geo.sh v1.0) ada $G/domains plaintext - migrate sekali ke
  # format enkripsi, lepas tu padam plaintext lama.
  if [ -s "$G/domains" ] && [ ! -s "$ENCF" ]; then
    tulis_domains < "$G/domains"
    command -v shred >/dev/null 2>&1 && shred -u "$G/domains" 2>/dev/null || rm -f "$G/domains"
  fi
}

jana_conf() {
  # jana fail LIVE (ada domain literal) kat /dev/shm (RAM) - tak sentuh disk. Kalau dekrip gagal
  # (fail .enc rosak/hilang), fallback ke fail kosong (header je, 0 domain) supaya dnsmasq tetap
  # boleh start (degrade: Smart DNS off sementara, bukan whole-VPS DNS down).
  local ip; ip=$(cat "$PUSATFILE" 2>/dev/null)
  [ -n "$ip" ] || die "IP pusat tak jumpa ($PUSATFILE). Pasang semula: bash dns-geo.sh pasang IP_PUSAT"
  local doms; doms=$(baca_domains)
  {
    echo "# jana automatik - jangan edit manual, guna: tambah/buang DOMAIN"
    echo "listen-address=0.0.0.0"
    echo "bind-interfaces"
    echo "no-resolv"
    echo "server=1.1.1.1"
    echo "server=1.0.0.1"
    if [ -n "$doms" ]; then
      while read -r d; do
        [ -n "$d" ] && echo "address=/$d/$ip"
      done <<< "$doms"
    fi
  } > "$LIVE"
  # stub statik kat /etc/dnsmasq.d/ - cuma pointer ke fail RAM, tak reveal domain apa-apa
  printf 'conf-file=%s\n' "$LIVE" > "$CONF"
}

terap() {
  jana_conf
  dnsmasq --test >/tmp/dnsgeo_test.log 2>&1 || { echo "RALAT config dnsmasq:"; cat /tmp/dnsgeo_test.log; die "Tak dipasang."; }
  systemctl restart dnsmasq || die "dnsmasq gagal start, semak: journalctl -u dnsmasq -n 30 --no-pager"
}

pasang_execstartpre() {
  # Drop-in systemd: /dev/shm hilang lepas reboot, jadi kena jana balik fail LIVE SEBELUM dnsmasq
  # start. "-" depan ExecStartPre = kalau gagal (cth fail .enc rosak), dnsmasq tetap cuba start
  # (fail-open ke "Smart DNS off sementara", bukan fail-closed whole-VPS DNS down).
  local selfpath; selfpath=$(readlink -f "$0")
  mkdir -p /etc/systemd/system/dnsmasq.service.d
  {
    echo "[Service]"
    echo "ExecStartPre=-/bin/bash $selfpath _jana"
  } > /etc/systemd/system/dnsmasq.service.d/geo-dns.conf
  systemctl daemon-reload >/dev/null 2>&1
}

buka_akses_awam() {
  # pusat-vps.sh mod STANDALONE kunci port 80/443 ikut IP customer (nft table "geopusat") - Smart DNS
  # perlukan SESIAPA yang set DNS sini boleh guna, jadi firewall IP-lock tu kena buang. Senarai domain
  # + "blok" (blackhole) outbound dalam config xray pusat-vps.sh dah cukup lindung (domain luar senarai
  # terus disekat xray sendiri), jadi buang firewall ni selamat.
  if command -v nft >/dev/null 2>&1 && nft list tables 2>/dev/null | grep -q geopusat; then
    echo "Buang firewall IP-lock pusat-vps.sh (Smart DNS perlukan akses awam kat 80/443)..."
    nft delete table inet geopusat 2>/dev/null
    systemctl disable --now geo-pusat-nft.service 2>/dev/null
  fi
}

mkdir -p "$G"
migrasi_lama

case "$CMD" in
pasang)
  [ $# -ge 1 ] || die "Guna: bash dns-geo.sh pasang IP_PUSAT   (IP VPS yang dah jalan pusat-vps.sh - boleh VPS ni sendiri)"
  ip_sah "$1" || die "IP tak sah: $1"
  command -v apt-get >/dev/null || die "Skrip ni perlukan Debian atau Ubuntu (apt-get)."
  command -v openssl >/dev/null 2>&1 || die "openssl tak jumpa - perlukan utk simpan senarai domain enkripsi."

  echo "$1" > "$PUSATFILE"
  [ -s "$ENCF" ] || printf '%s\n' $DOMAIN_LALAI | tulis_domains   # kekalkan senarai sedia ada kalau pasang semula

  DEBIAN_FRONTEND=noninteractive apt-get install -y dnsmasq >/dev/null 2>&1
  command -v dnsmasq >/dev/null 2>&1 || die "dnsmasq gagal dipasang."

  # systemd-resolved selalunya dah pegang port 53 kat Ubuntu - lepaskan dulu
  if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
    systemctl disable --now systemd-resolved >/dev/null 2>&1
    rm -f /etc/resolv.conf
    { echo "nameserver 1.1.1.1"; echo "nameserver 1.0.0.1"; } > /etc/resolv.conf
  fi

  pasang_execstartpre
  terap
  baca_domains | _tulis_geosite
  systemctl enable dnsmasq >/dev/null 2>&1
  command -v ufw >/dev/null 2>&1 && { ufw allow 53/udp >/dev/null 2>&1; ufw allow 53/tcp >/dev/null 2>&1; }
  buka_akses_awam

  echo "SIAP."
  echo "Suruh customer set DNS peranti/router dia = $1"
  echo "Domain disenarai: $(baca_domains | grep -c .)"
  ;;

tambah|buang)
  [ -s "$ENCF" ] || die "Belum dipasang. Guna: bash dns-geo.sh pasang IP_PUSAT"
  [ $# -ge 1 ] || die "Guna: bash dns-geo.sh $CMD DOMAIN..."
  for d in "$@"; do domain_sah "$d" || die "Domain tak sah: $d"; done
  SENARAI=$(baca_domains) || die "Gagal baca senarai domain (fail enkripsi rosak/hilang)."
  if [ "$CMD" = tambah ]; then
    for d in "$@"; do
      if ! printf '%s\n' "$SENARAI" | grep -qx "$d"; then
        SENARAI=$(printf '%s\n%s\n' "$SENARAI" "$d")
      fi
    done
  else
    for d in "$@"; do
      SENARAI=$(printf '%s\n' "$SENARAI" | grep -vx "$d")
    done
  fi
  [ -n "$SENARAI" ] || die "Senarai domain tak boleh kosong."
  printf '%s\n' "$SENARAI" | tulis_domains || die "Gagal simpan senarai domain (enkripsi)."
  terap
  baca_domains | _tulis_geosite
  echo "SIAP. $(baca_domains | grep -c .) domain dalam senarai."
  ;;

senarai)
  [ -s "$ENCF" ] || die "Belum dipasang."
  echo "IP pusat: $(cat "$PUSATFILE" 2>/dev/null)"
  D=$(baca_domains) || die "Gagal baca senarai domain (fail enkripsi rosak/hilang)."
  echo "Domain ($(printf '%s\n' "$D" | grep -c .)):"; printf '%s\n' "$D" | sed 's/^/   /'
  ;;

status)
  [ -s "$ENCF" ] || die "Belum dipasang."
  echo "IP pusat : $(cat "$PUSATFILE" 2>/dev/null)"
  echo "dnsmasq  : $(systemctl is-active dnsmasq 2>/dev/null)"
  if ss -lntu 2>/dev/null | grep -q ':53 '; then echo "Port 53  : DENGAR"; else echo "Port 53  : TAK DENGAR"; fi
  echo "Domain   : $(baca_domains | grep -c .) domain"
  ;;

mati)
  systemctl disable --now dnsmasq >/dev/null 2>&1
  printf '' | _tulis_geosite
  echo "MATI. dnsmasq dah stop - takde domain dijawab lagi dekat VPS ni. Senarai domain dalam xray pun dah dikosongkan drpd cakera."
  ;;

hidup)
  [ -s "$ENCF" ] || die "Belum dipasang. Guna: bash dns-geo.sh pasang IP_PUSAT"
  pasang_execstartpre
  terap
  baca_domains | _tulis_geosite
  systemctl enable dnsmasq >/dev/null 2>&1
  echo "HIDUP. dnsmasq jalan balik."
  ;;

_jana)
  # SUBCOMMAND DALAMAN - guna oleh systemd ExecStartPre je (lepas reboot, /dev/shm kosong balik),
  # bukan utk admin guna terus. Jana balik fail LIVE dari $ENCF sebelum dnsmasq start.
  jana_conf 2>/dev/null
  ;;

*)
  echo "Guna: bash dns-geo.sh pasang IP_PUSAT | tambah DOMAIN... | buang DOMAIN... | senarai | status"
  ;;
esac
