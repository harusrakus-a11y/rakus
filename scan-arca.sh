#!/bin/bash
# scan-arca.sh - Developer by kancil ecem
# Scan semua domain dalam rule arca_out (config xray) dan test betul2 ikut laluan Arca ke tak.
# Baca terus dari config xray yang running (bukan dari /etc/geo-pusat/domains), jadi sentiasa padan
# dengan apa yang live, walau macam mana domain tu ditambah (manual, pusat-vps.sh, atau lain-lain).
#
#   bash scan-arca.sh              scan semua domain
#   bash scan-arca.sh domain1.com  scan satu domain sahaja (cepat, untuk test lepas tambah baru)

die() { echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."
command -v jq >/dev/null 2>&1 || die "jq tak ada. Pasang dulu: apt-get install -y jq"
command -v curl >/dev/null 2>&1 || die "curl tak ada."

cari_xray_cfg() {
  local p
  p=$(ps -ef | grep -o -- '-config [^ ]*' | grep -v grep | awk '{print $2}' | head -1)
  if [ -n "$p" ] && [ -f "$p" ]; then echo "$p"; return; fi
  for c in /etc/xray/config.json /usr/local/etc/xray/config.json; do
    [ -f "$c" ] && { echo "$c"; return; }
  done
}

CFG=${XRAY_CFG:-$(cari_xray_cfg)}
[ -n "$CFG" ] && [ -f "$CFG" ] || die "Config xray tak jumpa."

STRIP=$(grep -v '^#' "$CFG")

PORT=$(echo "$STRIP" | jq -r '.outbounds[] | select(.tag=="arca_out") | .settings.servers[0].port' 2>/dev/null | head -1)
[ -n "$PORT" ] && [ "$PORT" != "null" ] || die "Tak jumpa port socks arca_out dalam $CFG."

GEOIP_MY=$(echo "$STRIP" | jq -r '[.routing.rules[] | select(.outboundTag=="arca_out" and (.ip // [] | index("geoip:my")))] | length' 2>/dev/null)

if [ $# -ge 1 ]; then
  DOMAINS="$*"
else
  DOMAINS=$(echo "$STRIP" | jq -r '
    [.routing.rules[] | select(.outboundTag=="arca_out" and (.domain != null)) | .domain[]]
    | map(sub("^domain:"; ""))
    | .[]
  ')
fi
[ -n "$DOMAINS" ] || die "Tiada domain dijumpai dalam rule arca_out."

echo "Config   : $CFG"
echo "Socks port arca_out: $PORT"
[ "${GEOIP_MY:-0}" -gt 0 ] 2>/dev/null && echo "geoip:my : AKTIF (IP registered Malaysia pun auto ikut Arca)"
echo
printf '%-42s %s\n' "DOMAIN" "STATUS"
printf '%-42s %s\n' "------" "------"

TOTAL=0; OK=0; GAGAL=0
while IFS= read -r d; do
  [ -z "$d" ] && continue
  TOTAL=$((TOTAL+1))
  CODE=$(curl --socks5-hostname "127.0.0.1:$PORT" -sS -o /dev/null -m 8 -w '%{http_code}' "https://$d/" 2>/dev/null)
  if [ -n "$CODE" ] && [ "$CODE" != "000" ]; then
    printf '%-42s OK (%s)\n' "$d" "$CODE"
    OK=$((OK+1))
  else
    printf '%-42s GAGAL/TIMEOUT\n' "$d"
    GAGAL=$((GAGAL+1))
  fi
done <<< "$DOMAINS"

echo
echo "SIAP: $OK/$TOTAL domain lepas via Arca (socks port $PORT). $GAGAL gagal/timeout."
if [ "$GAGAL" -gt 0 ]; then
  echo "(Gagal tak semestinya config salah -- boleh jadi Arca/rumah lambat/down waktu scan ni, atau laman tu"
  echo " tolak sambungan dari server. Scan semula lepas beberapa minit kalau ragu-ragu.)"
fi
