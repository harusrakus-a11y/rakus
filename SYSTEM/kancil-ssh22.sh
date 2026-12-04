#!/bin/bash
# kancil-ssh22 - pastikan OpenSSH dengar di port 22. Port lain yang sedia ada (200, 2222, 2269) dikekalkan.
# Selamat dijalankan berulang kali. Kalau config tak sah selepas ubah, config asal dipulihkan.
# Guna:
#   curl -fsSL https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/SYSTEM/kancil-ssh22.sh | bash
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root."; exit 1; }
F="${SSHD_CONFIG:-/etc/ssh/sshd_config}"
BAKDIR="${BAKDIR:-/root}"
[ -f "$F" ] || { echo "RALAT: $F tiada."; exit 1; }
SSHD=$(command -v sshd 2>/dev/null || echo /usr/sbin/sshd)
listen22() { ss -ltn 2>/dev/null | awk '{print $4}' | grep -Eq '[:.]22$'; }
have22() { grep -qE '^[[:space:]]*Port 22[[:space:]]*$' "$F"; }

if have22 && listen22; then
    echo "OK: OpenSSH dah dengar di port 22. Tiada apa diubah."
    exit 0
fi

BAK="$BAKDIR/sshd_config.bak-$(date +%Y%m%d%H%M%S)"
cp -p "$F" "$BAK" || { echo "RALAT: gagal backup config. Tiada apa diubah."; exit 1; }
have22 || sed -i '1i Port 22' "$F"
mkdir -p /run/sshd 2>/dev/null
if ! "$SSHD" -t 2>/dev/null; then
    cp -p "$BAK" "$F"
    echo "RALAT: config sshd tak sah selepas ubah. Config asal dipulihkan. Tiada apa diubah."
    exit 1
fi
systemctl disable --now ssh.socket >/dev/null 2>&1
systemctl enable ssh >/dev/null 2>&1
systemctl restart ssh 2>/dev/null || systemctl restart sshd 2>/dev/null || service ssh restart 2>/dev/null
sleep 2
if listen22; then
    echo "SIAP: OpenSSH dengar di port 22 sekarang. Backup config: $BAK"
else
    echo "GAGAL: port 22 masih tak dengar. Semak: systemctl status ssh. Backup config: $BAK"
    exit 1
fi
