#!/bin/bash
# geo-link.sh v1.0 - senarai + lulus (approve) + matikan (off) request Smart DNS yang masuk
# (dari skrip aktivasi buat-link.sh). Guna nombor senarai, tak payah ingat/taip hash panjang.
#
#   bash geo-link.sh menu         senarai + approve/off secara interaktif (ni yang dipanggil dari menu)
#   bash geo-link.sh senarai      senarai je (tanpa interaktif)
#   bash geo-link.sh approve N    approve ikut nombor dalam senarai
#   bash geo-link.sh off N        matikan ikut nombor dalam senarai
die(){ echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

DB=/etc/geo-link/requests.db
WEBROOT=/var/www/activate_root
CMD=$1; shift

[ -s "$DB" ] || { mkdir -p "$(dirname "$DB")"; touch "$DB"; }

cetak_senarai() {
  [ -s "$DB" ] || { echo "(Tiada request lagi)"; return; }
  i=0
  while IFS=$'\t' read -r hash ip status ts; do
    i=$((i+1))
    tarikh=$(date -d "@$ts" '+%d/%m %H:%M' 2>/dev/null || echo "-")
    printf " %2d) %-16s %-9s %s\n" "$i" "$ip" "$status" "$tarikh"
  done < "$DB"
}

baris_n() {   # pulangkan baris ke-N (1-indexed) dari DB
  sed -n "${1}p" "$DB"
}

set_status() {   # set_status N STATUS
  local n=$1 newstatus=$2
  local total; total=$(wc -l < "$DB")
  [ "$n" -ge 1 ] 2>/dev/null && [ "$n" -le "$total" ] || die "Nombor tak sah: $n"
  local line; line=$(baris_n "$n")
  local hash ip oldstatus ts
  IFS=$'\t' read -r hash ip oldstatus ts <<< "$line"
  awk -F'\t' -v n="$n" -v st="$newstatus" 'BEGIN{OFS="\t"} NR==n{$3=st} {print}' "$DB" > "$DB.tmp" && mv "$DB.tmp" "$DB"
  echo "$hash" "$ip"
}

lulus() {   # approve nombor N
  local n=$1
  [ -n "$n" ] || die "Guna: geo-link.sh approve N"
  read -r hash ip < <(set_status "$n" "approved")
  mkdir -p "$WEBROOT/approved"
  touch "$WEBROOT/approved/$hash"
  echo "DILULUSKAN: #$n ($ip)"
}

matikan() {   # off nombor N
  local n=$1
  [ -n "$n" ] || die "Guna: geo-link.sh off N"
  read -r hash ip < <(set_status "$n" "off")
  rm -f "$WEBROOT/approved/$hash"
  echo "DIMATIKAN: #$n ($ip)"
}

case "$CMD" in
senarai)
  cetak_senarai
  ;;
approve)
  lulus "$1"
  ;;
off)
  matikan "$1"
  ;;
menu)
  while true; do
    clear
    echo " === SENARAI REQUEST SMART DNS ==="
    cetak_senarai
    echo
    echo " Taip NOMBOR = approve | 'off NOMBOR' = matikan | 0/kosong = keluar"
    echo -ne " > "; read -r pilihan
    if [ -z "$pilihan" ] || [ "$pilihan" = "0" ]; then
      break
    fi
    case "$pilihan" in
      "off "*) matikan "${pilihan#off }" ; read -rp " (tekan enter)" _ ;;
      [0-9]*) lulus "$pilihan" ; read -rp " (tekan enter)" _ ;;
      *) echo " Input tak faham." ; sleep 1 ;;
    esac
  done
  ;;
*)
  echo "Guna: bash geo-link.sh menu | senarai | approve N | off N"
  ;;
esac
