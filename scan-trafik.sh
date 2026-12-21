#!/bin/bash
# scan-trafik - Developer by kancil ecem
LOG=/var/log/xray/access.log
[ -f "$LOG" ] || { echo "RALAT: $LOG tak jumpa."; exit 1; }

CFG=/etc/xray/config.json; [ -f "$CFG" ] || CFG=/usr/local/etc/xray/config.json
EXISTING=$(grep -v '^#' "$CFG" | jq -r '[.routing.rules[] | select(.outboundTag=="arca_out" and (.domain != null)) | .domain[]] | map(sub("^domain:"; "")) | .[]' 2>/dev/null)

echo "Analisa trafik customer dari $LOG:"
echo

sed -nE 's/.*accepted (tcp|udp):([a-zA-Z0-9.-]+):[0-9]+.*/\2/p' "$LOG" \
  | grep -E '[a-zA-Z]' \
  | sort | uniq -c | sort -rn > /tmp/scan-trafik.out

TOTAL=$(wc -l < /tmp/scan-trafik.out)
echo "Jumlah domain unik: $TOTAL"
echo
printf '%-6s %-45s %s\n' "KIRA" "DOMAIN" "STATUS"
printf '%-6s %-45s %s\n' "----" "------" "------"

while read -r count domain; do
  status="BARU -- belum ada dalam arca"
  for e in $EXISTING; do
    if [ "$domain" = "$e" ] || [[ "$domain" == *".$e" ]]; then
      status="dah ada (ikut $e)"
      break
    fi
  done
  printf '%-6s %-45s %s\n' "$count" "$domain" "$status"
done < /tmp/scan-trafik.out | head -80

rm -f /tmp/scan-trafik.out
echo
echo "(BARU = customer dah buka tapi belum laluan Arca -- pertimbang nak tambah kalau kerap)"
