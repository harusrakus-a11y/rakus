#!/bin/bash
# backup-pusat - Developer by kancil ecem
# Backup config xray + /etc/geo-pusat jadi satu fail .tar.gz -- senang bawa ke VPS baru.
#
#   backup-pusat                   buat backup baru
#   backup-pusat restore FAIL      pulihkan dari fail backup

die() { echo "RALAT: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "Run sebagai root."

cari_xray_cfg() {
  local p
  p=$(ps -ef | grep -o -- '-config [^ ]*' | grep -v grep | awk '{print $2}' | head -1)
  if [ -n "$p" ] && [ -f "$p" ]; then echo "$p"; return; fi
  for c in /etc/xray/config.json /usr/local/etc/xray/config.json; do
    [ -f "$c" ] && { echo "$c"; return; }
  done
}

if [ "$1" = "restore" ]; then
  FAIL="$2"
  [ -n "$FAIL" ] && [ -f "$FAIL" ] || die "Nyatakan fail backup. Contoh: backup-pusat restore pusat-backup-xxx.tar.gz"
  CFG=$(cari_xray_cfg)
  [ -n "$CFG" ] || die "Config xray tak jumpa kat VPS ni. Pasang xray/pusat-vps dulu."
  TMP=$(mktemp -d)
  tar -xzf "$FAIL" -C "$TMP" || die "Fail backup rosak/tak boleh extract."
  [ -f "$TMP/config.json" ] || die "Fail backup tak lengkap (config.json takde)."
  cp "$CFG" "${CFG}.bak-pre-restore-$(date +%s)"
  cp "$TMP/config.json" "$CFG"
  if [ -d "$TMP/geo-pusat" ]; then
    mkdir -p /etc/geo-pusat
    cp -a "$TMP/geo-pusat/." /etc/geo-pusat/
  fi
  if ! grep -v '^#' "$CFG" | jq empty 2>/dev/null; then
    die "Config dalam backup tak valid JSON. Restore dibatalkan."
  fi
  systemctl restart xray
  sleep 1
  [ "$(systemctl is-active xray)" = "active" ] && echo "RESTORE_OK -- xray active" || echo "RESTORE_GAGAL -- xray tak start, semak manual"
  rm -rf "$TMP"
  exit 0
fi

CFG=$(cari_xray_cfg)
[ -n "$CFG" ] || die "Config xray tak jumpa."

OUT="pusat-backup-$(date +%Y%m%d-%H%M%S).tar.gz"
TMP=$(mktemp -d)
cp "$CFG" "$TMP/config.json"
[ -d /etc/geo-pusat ] && cp -a /etc/geo-pusat "$TMP/geo-pusat"
tar -czf "$OUT" -C "$TMP" .
rm -rf "$TMP"

echo "SIAP: $OUT"
echo "($(du -h "$OUT" | cut -f1) -- simpan fail ni. Kat VPS baru lepas pasang pusat-vps, run: backup-pusat restore $OUT)"
