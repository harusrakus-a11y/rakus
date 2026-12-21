#!/bin/bash
# cek-reputasi - Developer by kancil ecem
IP=$(curl -4 -s --max-time 6 ifconfig.me)
[ -n "$IP" ] || { echo "RALAT: tak dapat detect IP awam."; exit 1; }
echo "IP VPS: $IP"
echo
INFO=$(curl -s --max-time 8 "http://ip-api.com/json/$IP?fields=status,message,country,isp,org,proxy,hosting")
echo "$INFO" | jq -r '
  "ISP      : \(.isp // "N/A")",
  "Org      : \(.org // "N/A")",
  "Negara   : \(.country // "N/A")",
  "Proxy/VPN: \(if .proxy then "YA -- dikesan proxy/VPN" else "Tidak dikesan" end)",
  "Hosting  : \(if .hosting then "YA -- dikesan datacenter/hosting" else "Tidak dikesan" end)"
' 2>/dev/null || echo "$INFO"
echo
echo "Spamhaus ZEN:"
REV=$(echo "$IP" | awk -F. '{print $4"."$3"."$2"."$1}')
if host "${REV}.zen.spamhaus.org" >/dev/null 2>&1; then
  echo "  TERSENARAI -- semak https://check.spamhaus.org/"
else
  echo "  Bersih"
fi
