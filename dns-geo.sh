#!/bin/bash
# dns-geo.sh v1.0
# VPS DNS untuk Smart DNS: bila customer set DNS peranti/router dia = IP VPS ni, domain dalam senarai
# (Netflix, Astro, bank MY, dll - senarai sama macam pusat-vps.sh) akan dijawab terus dengan IP_PUSAT
# (VPS yang dah jalan pusat-vps.sh - boleh VPS ni sendiri, atau VPS lain). Pusat tu yang terima
# sambungan, baca SNI, dan hantar ke Arca. Domain LAIN semua terus resolve normal (forward ke DNS
# awam) - internet customer lain tak terjejas, dan customer tak nampak pun domain/config kat sini,
# cuma letak 1 IP je kat setting DNS dia.
#
#   bash dns-geo.sh pasang IP_PUSAT      pasang dnsmasq; domain dlm senarai -> IP_PUSAT
#   bash dns-geo.sh tambah DOMAIN...     tambah domain
#   bash dns-geo.sh buang DOMAIN...      buang domain
#   bash dns-geo.sh senarai              senarai domain + IP pusat
#   bash dns-geo.sh status               semak dnsmasq jalan, port 53, bilangan domain
die(){ echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

G=/etc/geo-dns
CONF=/etc/dnsmasq.d/geo-dns.conf
PUSATFILE="$G/pusat-ip"
CMD=$1; shift

DOMAIN_LALAI="linearjitp-playback.astro.com.my d25tgymtnqzu8s.cloudfront.net d1k2us671qcoau.cloudfront.net rtm.gov.my glueapi.io jpj.gov.my zuscoffee.com netflix.com nflxvideo.net nflximg.net nflxso.net nflxext.com axprod.net staevent.xyz tonton.com.my ott-1.xyz go-ott.xyz ott-nav.com pizzahut.com.my mpaasgw.tngdigital.com.my portal.uum.edu.my shopee.com.my shopeepay.com.my airpay.com.my seamoney.com monee.com spaylater.shopee.com.my maybank2u.com.my maybank.com.my cimbclicks.com.my cimb.com.my pbebank.com publicbank.com.my rhbgroup.com hongleongconnect.my hlb.com.my ambank.com.my bankislam.biz bankislam.com.my bsn.com.my touchngo.com.my grab.com boostpay.my fpx.com.my celcom.com.my digi.com.my celcomdigi.com.my maxis.com.my hotlink.com.my u.com.my yes.my moe.gov.my delima.edu.my idme.moe.gov.my sapsnkra.moe.gov.my eprestasi.moe.gov.my splkpm.moe.gov.my apdm.moe.gov.my hrmis2.gov.my sps.moe.gov.my moe-dl.edu.my astro.com.my astrogo.com.my astrogx.com astrogxcdn.com sooka.my stadiumastro.com umax.com.my dtv.com.my akamaihd.net akamaized.net unifi.com.my mptv.com.my xtra.com.my disneyplus.com disney-plus.net bamgrid.com primevideo.com amazonvideo.com pv-cdn.net hotstar.com hotstar.imgix.net viu.com hbo.com hbomax.com hbomaxcdn.com googlevideo.com gvt1.com gvt2.com edgekey.net edgesuite.net cloudfront.net"

ip_sah() { echo "$1" | grep -Eq '^([0-9]{1,3}\.){3}[0-9]{1,3}$' && [ "$(echo "$1" | awk -F. '{ok=1; for(i=1;i<=4;i++) if($i>255) ok=0; print ok}')" = 1 ]; }
domain_sah() { echo "$1" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$'; }

jana_conf() {
  local ip; ip=$(cat "$PUSATFILE" 2>/dev/null)
  [ -n "$ip" ] || die "IP pusat tak jumpa ($PUSATFILE). Pasang semula: bash dns-geo.sh pasang IP_PUSAT"
  {
    echo "# jana automatik oleh dns-geo.sh - jangan edit manual, guna: tambah/buang DOMAIN"
    echo "listen-address=0.0.0.0"
    echo "bind-interfaces"
    echo "no-resolv"
    echo "server=1.1.1.1"
    echo "server=1.0.0.1"
    while read -r d; do
      [ -n "$d" ] && echo "address=/$d/$ip"
    done < "$G/domains"
  } > "$CONF"
}

terap() {
  jana_conf
  dnsmasq --test >/tmp/dnsgeo_test.log 2>&1 || { echo "RALAT config dnsmasq:"; cat /tmp/dnsgeo_test.log; die "Tak dipasang."; }
  systemctl restart dnsmasq || die "dnsmasq gagal start, semak: journalctl -u dnsmasq -n 30 --no-pager"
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

case "$CMD" in
pasang)
  [ $# -ge 1 ] || die "Guna: bash dns-geo.sh pasang IP_PUSAT   (IP VPS yang dah jalan pusat-vps.sh - boleh VPS ni sendiri)"
  ip_sah "$1" || die "IP tak sah: $1"
  command -v apt-get >/dev/null || die "Skrip ni perlukan Debian atau Ubuntu (apt-get)."

  mkdir -p "$G"
  echo "$1" > "$PUSATFILE"
  [ -s "$G/domains" ] || printf '%s\n' $DOMAIN_LALAI > "$G/domains"   # kekalkan senarai sedia ada kalau pasang semula

  DEBIAN_FRONTEND=noninteractive apt-get install -y dnsmasq >/dev/null 2>&1
  command -v dnsmasq >/dev/null 2>&1 || die "dnsmasq gagal dipasang."

  # systemd-resolved selalunya dah pegang port 53 kat Ubuntu - lepaskan dulu
  if systemctl is-active --quiet systemd-resolved 2>/dev/null; then
    systemctl disable --now systemd-resolved >/dev/null 2>&1
    rm -f /etc/resolv.conf
    { echo "nameserver 1.1.1.1"; echo "nameserver 1.0.0.1"; } > /etc/resolv.conf
  fi

  terap
  systemctl enable dnsmasq >/dev/null 2>&1
  command -v ufw >/dev/null 2>&1 && { ufw allow 53/udp >/dev/null 2>&1; ufw allow 53/tcp >/dev/null 2>&1; }
  buka_akses_awam

  echo "SIAP."
  echo "Suruh customer set DNS peranti/router dia = $1"
  echo "Domain disenarai: $(wc -l < "$G/domains")"
  ;;

tambah|buang)
  [ -s "$G/domains" ] || die "Belum dipasang. Guna: bash dns-geo.sh pasang IP_PUSAT"
  [ $# -ge 1 ] || die "Guna: bash dns-geo.sh $CMD DOMAIN..."
  for d in "$@"; do domain_sah "$d" || die "Domain tak sah: $d"; done
  if [ "$CMD" = tambah ]; then
    for d in "$@"; do grep -qx "$d" "$G/domains" || echo "$d" >> "$G/domains"; done
  else
    for d in "$@"; do grep -vx "$d" "$G/domains" > "$G/domains.t"; mv "$G/domains.t" "$G/domains"; done
  fi
  [ -s "$G/domains" ] || die "Senarai domain tak boleh kosong."
  terap
  echo "SIAP. $(wc -l < "$G/domains") domain dalam senarai."
  ;;

senarai)
  [ -s "$G/domains" ] || die "Belum dipasang."
  echo "IP pusat: $(cat "$PUSATFILE" 2>/dev/null)"
  echo "Domain ($(wc -l < "$G/domains")):"; sed 's/^/   /' "$G/domains"
  ;;

status)
  [ -s "$G/domains" ] || die "Belum dipasang."
  echo "IP pusat : $(cat "$PUSATFILE" 2>/dev/null)"
  echo "dnsmasq  : $(systemctl is-active dnsmasq 2>/dev/null)"
  if ss -lntu 2>/dev/null | grep -q ':53 '; then echo "Port 53  : DENGAR"; else echo "Port 53  : TAK DENGAR"; fi
  echo "Domain   : $(wc -l < "$G/domains") domain"
  ;;

*)
  echo "Guna: bash dns-geo.sh pasang IP_PUSAT | tambah DOMAIN... | buang DOMAIN... | senarai | status"
  ;;
esac
