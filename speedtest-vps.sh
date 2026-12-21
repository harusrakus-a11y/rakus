#!/bin/bash
# speedtest-vps - Developer by kancil ecem
echo "Latency:"
for host in 1.1.1.1 8.8.8.8; do
  t=$(ping -c3 -W2 "$host" 2>/dev/null | tail -1 | awk -F'/' '{print $5}')
  [ -n "$t" ] && echo "  $host: ${t} ms" || echo "  $host: gagal"
done
echo
echo "Download (Cloudflare, 10MB):"
SPEED=$(curl -o /dev/null -s -w '%{speed_download}' --max-time 15 "https://speed.cloudflare.com/__down?bytes=10000000")
if [ -n "$SPEED" ]; then
  awk "BEGIN{printf \"  %.2f Mbps\n\", $SPEED*8/1000000}"
else
  echo "  gagal"
fi
