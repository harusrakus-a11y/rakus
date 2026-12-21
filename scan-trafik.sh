#!/bin/bash
# scan-trafik - Developer by kancil ecem
# Domain yang customer betul2 buka (dari log xray) + outbound yang dipakai sekarang.
LOG=/var/log/xray/access.log
[ -f "$LOG" ] || { echo "RALAT: $LOG tak jumpa."; exit 1; }

echo "Analisa trafik customer dari $LOG:"
echo

sed -nE 's/.*accepted (tcp|udp):([a-zA-Z0-9.-]+):[0-9]+ \[([a-zA-Z0-9_-]+) -> ([a-zA-Z0-9_-]+)\].*/\2 \4/p' "$LOG" \
  | grep -vE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+ ' \
  | grep -v ' api$' \
  | sort | uniq -c | sort -rn > /tmp/scan-trafik.out

TOTAL=$(wc -l < /tmp/scan-trafik.out)
echo "Jumlah domain unik: $TOTAL"
echo
printf '%-6s %-45s %s\n' "KIRA" "DOMAIN" "OUTBOUND"
printf '%-6s %-45s %s\n' "----" "------" "--------"
awk '{printf "%-6s %-45s %s\n", $1, $2, $3}' /tmp/scan-trafik.out | head -80
rm -f /tmp/scan-trafik.out

echo
echo "(OUTBOUND bukan 'arca_out' = belum laluan Arca -- pertimbang nak tambah kalau kerap)"
