#!/bin/bash
# upd-geoip - Developer by kancil ecem
GEO=/usr/local/share/xray/geoip.dat
TMP=$(mktemp)
curl -fsSL -o "$TMP" https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat || { echo "RALAT: download gagal"; rm -f "$TMP"; exit 1; }
SIZE=$(stat -c%s "$TMP" 2>/dev/null || stat -f%z "$TMP")
[ "$SIZE" -gt 1000000 ] || { echo "RALAT: fail terlalu kecil"; rm -f "$TMP"; exit 1; }
cp "$GEO" "${GEO}.bak-$(date +%s)" 2>/dev/null
mv "$TMP" "$GEO"
systemctl restart xray
sleep 1
if [ "$(systemctl is-active xray)" = "active" ]; then
  echo "UPDATE_OK: $(date)"
else
  echo "GAGAL -- restore versi lama"
  LATEST_BK=$(ls -t ${GEO}.bak-* 2>/dev/null | head -1)
  [ -n "$LATEST_BK" ] && cp "$LATEST_BK" "$GEO"
  systemctl restart xray
fi
