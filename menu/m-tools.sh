#!/bin/bash
# m-tools - Tools tambahan (ringkasan, cari, nota, peringatan, kesihatan, pantau servis, backup, pindah akaun,
#           tambah hari semua, amaran login root, uji VPS, bersih VPS, laporan, reboot auto,
#           trafik akaun, akaun dikongsi, sijil & masa)
# Developer by kancil ecem
#   m-tools            -> menu
#   m-tools remind     -> hantar peringatan ke Telegram (untuk cron)
#   m-tools jaga       -> semak servis, hidupkan semula yang mati (untuk cron)
#   m-tools backup     -> hantar backup akaun ke Telegram (untuk cron)
#   m-tools laporan    -> hantar laporan VPS ke Telegram (untuk cron)
#   m-tools bersih     -> bersihkan log/cache lama (untuk cron)
#   m-tools reboot     -> Telegram + reboot (untuk cron)
#   m-tools sijil      -> perbaharui sijil SSL kalau hampir tamat (untuk cron)
#   m-tools masa       -> betulkan masa VPS kalau tersasar (untuk cron)
#   m-tools loginalert IP -> amaran login root (dipanggil oleh /etc/profile.d)

THEME_DIR="/etc/phreakers/theme"
KDIR="/etc/kancil"
NOTA_DIR="$KDIR/nota"
REMIND_CONF="$KDIR/remind.conf"
CRON_FILE="/etc/cron.d/kancil-remind"
XRAY_CFG="/etc/xray/config.json"
SSH_LIST="/etc/xray/ssh"

colornow=$(cat "$THEME_DIR/color.conf" 2>/dev/null)
COLOR1="$(grep -w "TEXT" "$THEME_DIR/$colornow" 2>/dev/null | cut -d: -f2 | sed 's/ //g')"
COLBG1="$(grep -w "BG" "$THEME_DIR/$colornow" 2>/dev/null | cut -d: -f2 | sed 's/ //g')"
[ -z "$COLOR1" ] && COLOR1='\033[0;36m'
[ -z "$COLBG1" ] && COLBG1='\033[1;46m'
NC='\033[0m'
WH='\033[1;37m'
RD='\033[1;31m'
YL='\033[1;33m'
GR='\033[1;32m'

TIMES=10
CHATID=$(cat /etc/per/id 2>/dev/null)
KEY=$(cat /etc/per/token 2>/dev/null)
URL="https://api.telegram.org/bot$KEY/sendMessage"
domain=$(cat /etc/xray/domain 2>/dev/null)
mkdir -p "$NOTA_DIR" 2>/dev/null

# ===== Developer by kancil ecem : gaya paparan (lebar 40 lajur, sesuai phone) =====
KN_BRAND="Developer by kancil ecem"
KN_BAR="──────────────────────────────────────"
kn_top()   { echo -e "${COLOR1}╭${KN_BAR}╮${NC}"; }
kn_mid()   { echo -e "${COLOR1}├${KN_BAR}┤${NC}"; }
kn_bot()   { echo -e "${COLOR1}╰${KN_BAR}╯${NC}"; }
kn_title() {
    local t="$1" n l r
    n=${#t}
    if [ "$n" -gt 38 ]; then t="${t:0:38}"; n=38; fi
    l=$(( (38 - n) / 2 )); r=$(( 38 - n - l ))
    printf '%b│%b%b%*s%b%s%*s%b%b│%b\n' "$COLOR1" "$NC" "$COLBG1" "$l" "" "$WH" "$t" "$r" "" "$NC" "$COLOR1" "$NC"
}
kn_row()   { printf '%b│%b %b%-10s%b: %s%b\n' "$COLOR1" "$NC" "$COLOR1" "$1" "$WH" "$2" "$NC"; }
kn_item1() { printf '%b│%b %b[%b%s%b]%b %s\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$1" "$WH" "$NC" "$2"; }
# pautan / teks panjang: baris sendiri tanpa sempadan supaya senang salin
kn_link()  { printf '%b│ %s%b\n%b%s%b\n' "$COLOR1" "$1" "$NC" "$WH" "$2" "$NC"; }
# Tajuk dengan kesan warna pelangi (boleh dimatikan: menu > SETTING > tema > 13)
kn_title_r() {
    local t="$1" n l r i k out=""
    local pal=(210 216 222 228 192 157 158 159 153 147 183 218)
    n=${#t}
    if [ -e /etc/phreakers/theme/.norainbow ] || [ "$n" -gt 38 ] || [ "$n" -lt 2 ]; then kn_title "$t"; return; fi
    l=$(( (38 - n) / 2 )); r=$(( 38 - n - l ))
    for (( i=0; i<n; i++ )); do
        k=$(( i * 11 / (n - 1) ))
        out+="\033[1;38;5;${pal[$k]}m${t:$i:1}"
    done
    printf '%b│%b%b%*s%b%*s%b%b│%b\n' "$COLOR1" "$NC" "$COLBG1" "$l" "" "$out" "$r" "" "$NC" "$COLOR1" "$NC"
}
kn_foot()  { kn_mid; kn_title_r "$KN_BRAND"; kn_bot; }
# Senarai pengguna bernombor + tapis. Nombor asal dikekalkan supaya pilihan tetap betul.
# Guna: kn_userlist "^#vl " /etc/xray/config.json
kn_userlist() {
    local pat="$1" file="$2" total f="" t t7 out
    total=$(grep -c -E "$pat" "$file" 2>/dev/null)
    if [ "${total:-0}" -ge 8 ]; then
        echo ""
        echo " Tapis: aktif | hampir | tamat | nama"
        read -rp " Cari (Enter = semua): " f
        echo ""
    fi
    t=$(date +%Y-%m-%d); t7=$(date -d '+7 days' +%Y-%m-%d)
    case "${f,,}" in
        "")    out=$(grep -E "$pat" "$file" | cut -d ' ' -f 2-3 | nl -s ') ') ;;
        aktif) out=$(grep -E "$pat" "$file" | cut -d ' ' -f 2-3 | nl -s ') ' | awk -v t="$t" '$3 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && $3 >= t') ;;
        hampir) out=$(grep -E "$pat" "$file" | cut -d ' ' -f 2-3 | nl -s ') ' | awk -v t="$t" -v t7="$t7" '$3 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && $3 >= t && $3 <= t7') ;;
        tamat) out=$(grep -E "$pat" "$file" | cut -d ' ' -f 2-3 | nl -s ') ' | awk -v t="$t" '$3 ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ && $3 < t') ;;
        *)     out=$(grep -E "$pat" "$file" | cut -d ' ' -f 2-3 | nl -s ') ' | grep -iF -- "$f") ;;
    esac
    echo "     No  User   Expired"
    if [ -n "$out" ]; then echo "$out"; else echo " Tiada padanan (taip 0 untuk kembali)"; fi
}
kn_esc()   { local s="$1"; s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}; printf '%s' "$s"; }
# Notifikasi Telegram ringkas: maklumat VPS + perkara penting sahaja.
# Tiada password, UUID atau link akaun.   Guna: kn_text JENIS USER TAMAT HAD_IP KUOTA_GB
kn_text() {
    printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" \
        "Akaun $(kn_esc "$1") baru" \
        "━━━━━━━━━━━━━━━━" \
        "User     : <code>$(kn_esc "$2")</code>" \
        "Tamat    : $(kn_esc "$3")" \
        "Had IP   : $(kn_esc "$4")"
    if [[ -n "$5" && "$5" != "9999" ]]; then printf 'Kuota    : %s GB\n' "$(kn_esc "$5")"; fi
    printf '%s\n' "━━━━━━━━━━━━━━━━" \
        "Domain   : <code>$(kn_esc "$domain")</code>" \
        "IP VPS   : <code>$(kn_esc "${IP_VPS:-?}")</code>" \
        "Lokasi   : $(kn_esc "$CITY"), $(kn_esc "$ISP")" \
        "━━━━━━━━━━━━━━━━" \
        "$KN_BRAND"
}
kn_send()  { curl -s --max-time "${TIMES:-10}" --data-urlencode "chat_id=$CHATID" --data-urlencode "text=$1" -d "disable_web_page_preview=1" -d "parse_mode=html" "$URL" >/dev/null 2>&1; }
# ===== tamat gaya paparan =====

TODAY=$(date +%Y-%m-%d)
TODAY_E=$(date -d "$TODAY" +%s)

# ---------- data ----------
# JENIS|user|tarikh  (disusun ikut tarikh)
kn_rows() {
    {
        if [ -f "$XRAY_CFG" ]; then
            grep -E '^#vm ' "$XRAY_CFG" | awk '{print "VMESS|"$2"|"$3}'
            grep -E '^#vl ' "$XRAY_CFG" | awk '{print "VLESS|"$2"|"$3}'
            grep -E '^#tr ' "$XRAY_CFG" | awk '{print "TROJAN|"$2"|"$3}'
        fi
        [ -f "$SSH_LIST" ] && grep -E '^### ' "$SSH_LIST" | awk '{print "SSH|"$2"|"$3}'
    } 2>/dev/null | sort -t'|' -k3,3 -k2,2
}
kn_days() {
    local e
    e=$(date -d "$1" +%s 2>/dev/null) || { echo 99999; return; }
    echo $(( (e - TODAY_E) / 86400 ))
}
kn_nota() {
    local f="$NOTA_DIR/$1"
    [ -f "$f" ] && head -n1 "$f" | tr -d '\000-\037' | cut -c1-60
}
kn_dcol() {   # warna ikut baki hari
    if [ "$1" -le 1 ]; then printf '%b' "$RD"; elif [ "$1" -le 3 ]; then printf '%b' "$YL"; else printf '%b' "$WH"; fi
}
kn_dtext() {
    if [ "$1" -lt 0 ]; then printf 'tamat %s hari lalu' "$(( -$1 ))"; elif [ "$1" -eq 0 ]; then printf 'hari ini'; else printf '%s hari lagi' "$1"; fi
}
kn_user_exists() { kn_rows | awk -F'|' -v u="$1" '$2==u {f=1} END{exit !f}'; }
kn_pause() { echo ""; read -n 1 -s -r -p " Tekan mana-mana kekunci"; }

# satu baris akaun (+ nota di bawah)
kn_acc_line() {   # jenis user tarikh hari
    local n
    printf '%b│%b %-6s %-12.12s %s%s%b\n' "$COLOR1" "$NC" "$1" "$2" "$(kn_dcol "$4")" "$(kn_dtext "$4")" "$NC"
    n=$(kn_nota "$2")
    [ -n "$n" ] && printf '%b│%b   %b↳ %s%b\n' "$COLOR1" "$NC" "$COLOR1" "$n" "$NC"
}

# ---------- 1) RINGKASAN ----------
t_ringkasan() {
    local t u x d ns=0 nm=0 nl=0 nt=0 naktif=0 nhampir=0 ntamat=0 hl="" tl="" HARI=7
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        case "$t" in SSH) ns=$((ns+1));; VMESS) nm=$((nm+1));; VLESS) nl=$((nl+1));; TROJAN) nt=$((nt+1));; esac
        d=$(kn_days "$x")
        if [ "$d" -lt 0 ]; then
            ntamat=$((ntamat+1)); tl+="$t|$u|$x|$d"$'\n'
        elif [ "$d" -le "$HARI" ]; then
            nhampir=$((nhampir+1)); hl+="$t|$u|$x|$d"$'\n'
        else
            naktif=$((naktif+1))
        fi
    done < <(kn_rows)
    clear; echo ""
    kn_top; kn_title "RINGKASAN AKAUN"; kn_mid
    kn_row "SSH" "$ns"
    kn_row "VMESS" "$nm"
    kn_row "VLESS" "$nl"
    kn_row "TROJAN" "$nt"
    kn_mid
    kn_row "Jumlah" "$((ns+nm+nl+nt))"
    kn_row "Aktif" "$naktif"
    kn_row "Hampir" "$nhampir (dalam $HARI hari)"
    kn_row "Tamat" "$ntamat"
    if [ -n "$hl" ]; then
        kn_mid; printf '%b│%b %bHAMPIR TAMAT%b\n' "$COLOR1" "$NC" "$YL" "$NC"
        while IFS='|' read -r t u x d; do [ -n "$u" ] && kn_acc_line "$t" "$u" "$x" "$d"; done <<< "$hl"
    fi
    if [ -n "$tl" ]; then
        kn_mid; printf '%b│%b %bSUDAH TAMAT%b\n' "$COLOR1" "$NC" "$RD" "$NC"
        while IFS='|' read -r t u x d; do [ -n "$u" ] && kn_acc_line "$t" "$u" "$x" "$d"; done <<< "$tl"
    fi
    kn_foot
    kn_pause
}

# ---------- 2) CARI ----------
kn_iplim() {   # jenis user
    local v=""
    case "$1" in
        VMESS) v=$(cat "/etc/vmess/$2IP" 2>/dev/null) ;;
        VLESS) v=$(cat "/etc/vless/$2IP" 2>/dev/null) ;;
        TROJAN) v=$(cat "/etc/trojan/$2IP" 2>/dev/null)
                [ -z "$v" ] && v=$(grep -o 'login_ip=[0-9]*' "/etc/trojan/akun/$2" 2>/dev/null | head -n1 | cut -d= -f2) ;;
        SSH) v=$(cat "/etc/xray/sshx/$2IP" 2>/dev/null) ;;
    esac
    v=$(echo "$v" | tr -cd '0-9')
    if [ -z "$v" ]; then echo "-"; elif [ "$v" -ge 9999 ]; then echo "Unlimited"; else echo "$v IP"; fi
}
kn_quota() {   # jenis user
    local f b=""
    case "$1" in VMESS) f="/etc/vmess/$2";; VLESS) f="/etc/vless/$2";; TROJAN) f="/etc/trojan/$2";; *) f="";; esac
    [ -n "$f" ] && [ -f "$f" ] && b=$(head -n1 "$f" | tr -cd '0-9')
    if [ -z "$b" ] || [ "$b" -le 0 ]; then echo "-"; else
        b=$(( b / 1073741824 )); if [ "$b" -ge 9999 ]; then echo "Unlimited"; else echo "${b} GB"; fi
    fi
}
t_cari() {
    local q t u x d n m=0 res
    clear; echo ""
    kn_top; kn_title "CARI AKAUN"; kn_bot
    read -rp " Nama (sebahagian pun boleh): " q
    q=$(echo "$q" | tr -cd 'A-Za-z0-9_.-')
    [ -z "$q" ] && return
    res=$(kn_rows | awk -F'|' -v q="$q" 'index(tolower($2),tolower(q))' | head -n 10)
    clear; echo ""
    kn_top; kn_title "HASIL CARI: $q"
    if [ -z "$res" ]; then
        kn_mid; printf '%b│%b Tiada padanan\n' "$COLOR1" "$NC"
    else
        while IFS='|' read -r t u x; do
            [ -z "$u" ] && continue
            d=$(kn_days "$x"); m=$((m+1))
            kn_mid
            kn_row "Jenis" "$t"
            kn_row "User" "$u"
            kn_row "Tamat" "$x ($(kn_dtext "$d"))"
            kn_row "Had IP" "$(kn_iplim "$t" "$u")"
            [ "$t" != "SSH" ] && kn_row "Kuota" "$(kn_quota "$t" "$u")"
            n=$(kn_nota "$u"); [ -n "$n" ] && kn_row "Nota" "$n"
        done <<< "$res"
    fi
    kn_foot
    kn_pause
}

# ---------- 3) NOTA ----------
t_nota() {
    local p u n f c
    while true; do
        clear; echo ""
        kn_top; kn_title "NOTA PELANGGAN"; kn_mid
        kn_item1 "01" "TAMBAH / UBAH NOTA"
        kn_item1 "02" "SENARAI NOTA"
        kn_item1 "03" "PADAM NOTA"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                read -rp " Nama akaun (tepat): " u
                u=$(echo "$u" | tr -cd 'A-Za-z0-9_.-')
                if [ -z "$u" ] || [[ "$u" == .* ]] || ! kn_user_exists "$u"; then
                    echo -e " ${RD}Akaun tidak ditemui.${NC}"; sleep 2; continue
                fi
                [ -n "$(kn_nota "$u")" ] && echo -e " Nota sekarang: $(kn_nota "$u")"
                read -rp " Nota (cth no. telefon / nama): " n
                n=$(printf '%s' "$n" | tr -d '\000-\037' | cut -c1-60)
                if [ -z "$n" ]; then echo -e " ${YL}Nota kosong, tiada perubahan.${NC}"; sleep 2; continue; fi
                printf '%s\n' "$n" > "$NOTA_DIR/$u" && echo -e " ${GR}Nota disimpan.${NC}"; sleep 2 ;;
            2|02)
                clear; echo ""
                kn_top; kn_title "SENARAI NOTA"; kn_mid
                c=0
                for f in "$NOTA_DIR"/*; do
                    [ -f "$f" ] || continue
                    u=${f##*/}
                    printf '%b│%b %-12.12s %s\n' "$COLOR1" "$NC" "$u" "$(kn_nota "$u")"
                    c=$((c+1))
                done
                [ "$c" -eq 0 ] && printf '%b│%b Tiada nota\n' "$COLOR1" "$NC"
                kn_foot; kn_pause ;;
            3|03)
                read -rp " Nama akaun: " u
                u=$(echo "$u" | tr -cd 'A-Za-z0-9_.-')
                if [ -n "$u" ] && [[ "$u" != .* ]] && [ -f "$NOTA_DIR/$u" ]; then
                    rm -f "$NOTA_DIR/$u"; echo -e " ${GR}Nota dipadam.${NC}"
                else
                    echo -e " ${RD}Tiada nota untuk akaun itu.${NC}"
                fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 4) PERINGATAN HARIAN ----------
remind_days() {
    local d
    d=$(grep -o '^DAYS=[0-9]*' "$REMIND_CONF" 2>/dev/null | head -n1 | cut -d= -f2)
    [[ "$d" =~ ^[0-9]+$ ]] && [ "$d" -ge 1 ] && [ "$d" -le 30 ] && echo "$d" || echo 3
}
# bina mesej Telegram (kosong jika tiada apa nak diingatkan)
remind_text() {
    local HARI t u x d n body="" cnt=0
    HARI=$(remind_days)
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        d=$(kn_days "$x")
        [ "$d" -gt "$HARI" ] && continue
        cnt=$((cnt+1))
        n=$(kn_nota "$u")
        if [ "$d" -lt 0 ]; then body+="$(kn_esc "$t") <code>$(kn_esc "$u")</code> - tamat $(( -d )) hari lalu"
        elif [ "$d" -eq 0 ]; then body+="$(kn_esc "$t") <code>$(kn_esc "$u")</code> - tamat hari ini"
        else body+="$(kn_esc "$t") <code>$(kn_esc "$u")</code> - ${d} hari lagi ($(kn_esc "$x"))"; fi
        [ -n "$n" ] && body+=" | $(kn_esc "$n")"
        body+=$'\n'
    done < <(kn_rows)
    [ "$cnt" -eq 0 ] && return
    printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "Peringatan akaun hampir tamat ($cnt)" "━━━━━━━━━━━━━━━━" "$body━━━━━━━━━━━━━━━━" "$(kn_esc "${domain:-?}")" "$KN_BRAND"
}
remind_send() {   # 0 = dihantar, 1 = tiada apa-apa, 2 = tiada token
    local txt
    [ -z "$CHATID" ] || [ -z "$KEY" ] && return 2
    txt=$(remind_text)
    [ -z "$txt" ] && return 1
    kn_send "$txt"
    return 0
}
remind_on()  { printf '%s\n' '0 9 * * * root /usr/bin/m-tools remind >/dev/null 2>&1' > "$CRON_FILE" 2>/dev/null && chmod 644 "$CRON_FILE"; }
remind_off() { rm -f "$CRON_FILE"; }
t_peringatan() {
    local p st r d
    while true; do
        [ -f "$CRON_FILE" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        clear; echo ""
        kn_top; kn_title "PERINGATAN HARIAN"; kn_mid
        printf '%b│%b Status  : %b\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Waktu   : setiap hari 09:00\n' "$COLOR1" "$NC"
        printf '%b│%b Hantar  : akaun tamat dalam %s hari\n' "$COLOR1" "$NC" "$(remind_days)"
        printf '%b│%b Ke      : bot Telegram kamu\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP / MATI"
        kn_item1 "02" "HANTAR SEKARANG (UJIAN)"
        kn_item1 "03" "UBAH BILANGAN HARI"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$CRON_FILE" ]; then remind_off; echo -e " ${YL}Peringatan dimatikan.${NC}"
                elif remind_on; then echo -e " ${GR}Peringatan dihidupkan (09:00).${NC}"
                else echo -e " ${RD}Gagal hidupkan peringatan.${NC}"; fi
                sleep 2 ;;
            2|02)
                remind_send; r=$?
                case $r in
                    0) echo -e " ${GR}Dihantar ke Telegram.${NC}" ;;
                    1) echo -e " ${YL}Tiada akaun hampir tamat, tiada apa dihantar.${NC}" ;;
                    *) echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}" ;;
                esac
                sleep 3 ;;
            3|03)
                read -rp " Hari (1-30): " d
                if [[ "$d" =~ ^[0-9]+$ ]] && [ "$d" -ge 1 ] && [ "$d" -le 30 ]; then
                    printf 'DAYS=%s\n' "$d" > "$REMIND_CONF"; echo -e " ${GR}Disimpan: $d hari.${NC}"
                else echo -e " ${RD}Nombor tak sah.${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 5) KESIHATAN VPS ----------
kn_svc() {   # label servis
    local s; s=$(systemctl is-active "$2" 2>/dev/null | head -n1)
    if [ "$s" = "active" ]; then printf '%b│%b %-10s: %bON%b\n' "$COLOR1" "$NC" "$1" "$GR" "$NC"
    else printf '%b│%b %-10s: %bOFF%b\n' "$COLOR1" "$NC" "$1" "$RD" "$NC"; fi
}
t_kesihatan() {
    local load ram disk dpct swap cert cend cdays ccol p
    load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null)
    ram=$(free -m 2>/dev/null | awk '/Mem:/ {printf "%d/%d MB (%d%%)", $3, $2, ($2>0)?$3*100/$2:0}')
    swap=$(free -m 2>/dev/null | awk '/Swap:/ {if ($2>0) printf "%d/%d MB", $3, $2; else printf "tiada"}')
    disk=$(df -h / 2>/dev/null | awk 'NR==2 {print $3"/"$2" ("$5")"}')
    dpct=$(df / 2>/dev/null | awk 'NR==2 {gsub("%","",$5); print $5}')
    cert=/etc/xray/xray.crt
    cdays=""
    if [ -f "$cert" ] && command -v openssl >/dev/null 2>&1; then
        cend=$(openssl x509 -enddate -noout -in "$cert" 2>/dev/null | cut -d= -f2)
        [ -n "$cend" ] && cdays=$(( ( $(date -d "$cend" +%s 2>/dev/null || echo 0) - $(date +%s) ) / 86400 ))
    fi
    clear; echo ""
    kn_top; kn_title "KESIHATAN VPS"; kn_mid
    kn_row "Uptime" "$(uptime -p 2>/dev/null | sed 's/^up //')"
    kn_row "Beban" "${load:--}"
    kn_row "RAM" "${ram:--}"
    kn_row "Swap" "${swap:--}"
    if [[ "$dpct" =~ ^[0-9]+$ ]] && [ "$dpct" -ge 90 ]; then kn_row "Disk" "${disk} PENUH!"; else kn_row "Disk" "${disk:--}"; fi
    kn_mid
    if [[ "$cdays" =~ ^-?[0-9]+$ ]]; then
        if [ "$cdays" -lt 0 ]; then ccol="$RD"; kn_row "Sijil SSL" "TAMAT ${cend}"
        elif [ "$cdays" -le 14 ]; then kn_row "Sijil SSL" "${cdays} hari lagi (perbaharui!)"
        else kn_row "Sijil SSL" "${cdays} hari lagi"; fi
    else
        kn_row "Sijil SSL" "tidak dapat disemak"
    fi
    kn_mid
    kn_svc "XRAY" xray
    kn_svc "NGINX" nginx
    kn_svc "SSH" ssh
    kn_svc "DROPBEAR" dropbear
    kn_svc "STUNNEL" stunnel4
    kn_svc "SSH-WS" ws-stunnel
    [ -x /usr/local/bin/tbot.py ] && kn_svc "BOT TG" tbot
    kn_mid
    for p in 80 443; do
        if ss -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "[:.]$p$"; then kn_row "Port $p" "terbuka"; else kn_row "Port $p" "TIDAK dengar"; fi
    done
    if [[ "$cdays" =~ ^-?[0-9]+$ ]] && [ "$cdays" -le 14 ] && command -v certv2ray >/dev/null 2>&1; then
        kn_mid; printf '%b│%b Perbaharui sijil: taip  certv2ray\n' "$COLOR1" "$NC"
    fi
    kn_foot
    kn_pause
}

# ---------- 6) PANTAU SERVIS (alert Telegram + hidup semula) ----------
JAGA_DIR="$KDIR/jaga"
JAGA_LOG="$KDIR/jaga.log"
JAGA_CRON="/etc/cron.d/kancil-jaga"
JAGA_SVCS="xray nginx ssh dropbear stunnel4 ws-stunnel tbot"
jaga_log() {
    echo "$(date '+%F %T') $*" >> "$JAGA_LOG" 2>/dev/null
    if [ "$(wc -l < "$JAGA_LOG" 2>/dev/null || echo 0)" -gt 200 ]; then
        tail -n 100 "$JAGA_LOG" > "$JAGA_LOG.t" 2>/dev/null && mv "$JAGA_LOG.t" "$JAGA_LOG"
    fi
}
jaga_tg() {   # tajuk servis baris
    [ -z "$CHATID" ] || [ -z "$KEY" ] && return 1
    kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>$(kn_esc "$1")</b>" "━━━━━━━━━━━━━━━━" "Servis : <code>$(kn_esc "$2")</code>" "$(kn_esc "$3")" "Server : $(kn_esc "${domain:-$(hostname)}")" "Masa   : $(date '+%F %T')")"
}
# dipanggil cron setiap 2 minit. Servis yang "enabled" tapi mati: hidupkan semula.
# Gagal hidup: cuba lagi selepas 10 minit sahaja. Mesej Telegram dihadkan supaya tak spam.
jaga_run() {
    local s now last t first
    mkdir -p "$JAGA_DIR" 2>/dev/null
    now=$(date +%s)
    for s in $JAGA_SVCS; do
        systemctl is-enabled --quiet "$s" 2>/dev/null || continue
        if systemctl is-active --quiet "$s" 2>/dev/null; then
            if [ -f "$JAGA_DIR/$s.gagal" ]; then
                rm -f "$JAGA_DIR/$s.gagal"
                jaga_log "$s pulih"
                jaga_tg "SERVIS PULIH" "$s" "Dah hidup semula."
            fi
            continue
        fi
        if [ -f "$JAGA_DIR/$s.gagal" ]; then
            last=$(cat "$JAGA_DIR/$s.gagal" 2>/dev/null); [[ "$last" =~ ^[0-9]+$ ]] || last=0
            [ $(( now - last )) -lt 600 ] && continue
        fi
        systemctl restart "$s" >/dev/null 2>&1
        sleep 4
        if systemctl is-active --quiet "$s" 2>/dev/null; then
            jaga_log "$s mati, dihidupkan semula"
            t=0; [ -f "$JAGA_DIR/$s.msg" ] && t=$(cat "$JAGA_DIR/$s.msg" 2>/dev/null)
            [[ "$t" =~ ^[0-9]+$ ]] || t=0
            if [ $(( now - t )) -ge 1800 ]; then
                echo "$now" > "$JAGA_DIR/$s.msg"
                jaga_tg "SERVIS MATI" "$s" "Dah dihidupkan semula (berjaya)."
            fi
        else
            first=0; [ -f "$JAGA_DIR/$s.gagal" ] || first=1
            echo "$now" > "$JAGA_DIR/$s.gagal"
            jaga_log "$s mati, GAGAL dihidupkan"
            [ "$first" = 1 ] && jaga_tg "SERVIS MATI" "$s" "GAGAL dihidupkan. Semak: systemctl status $s"
        fi
    done
}
jaga_on()  { printf '%s\n' '*/2 * * * * root /usr/bin/m-tools jaga >/dev/null 2>&1' > "$JAGA_CRON" 2>/dev/null && chmod 644 "$JAGA_CRON"; }
jaga_off() { rm -f "$JAGA_CRON"; }
t_jaga() {
    local p st s
    while true; do
        [ -f "$JAGA_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        clear; echo ""
        kn_top; kn_title "PANTAU SERVIS"; kn_mid
        printf '%b│%b Status  : %b\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Semak   : setiap 2 minit\n' "$COLOR1" "$NC"
        printf '%b│%b Bila mati: hidupkan semula + Telegram\n' "$COLOR1" "$NC"
        kn_mid
        for s in $JAGA_SVCS; do
            systemctl is-enabled --quiet "$s" 2>/dev/null && kn_svc "$s" "$s"
        done
        kn_mid
        kn_item1 "01" "HIDUP / MATI"
        kn_item1 "02" "UJIAN TELEGRAM"
        kn_item1 "03" "LOG TERAKHIR"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$JAGA_CRON" ]; then jaga_off; echo -e " ${YL}Pantau dimatikan.${NC}"
                elif jaga_on; then echo -e " ${GR}Pantau dihidupkan.${NC}"
                else echo -e " ${RD}Gagal hidupkan pantau.${NC}"; fi
                sleep 2 ;;
            2|02)
                if jaga_tg "UJIAN" "-" "Pantau servis berfungsi."; then echo -e " ${GR}Dihantar. Semak Telegram.${NC}"
                else echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}"; fi
                sleep 3 ;;
            3|03)
                clear; echo ""
                if [ -s "$JAGA_LOG" ]; then tail -n 15 "$JAGA_LOG"; else echo " Tiada rekod. Semua servis sihat."; fi
                kn_pause ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 7) BACKUP TELEGRAM  dan  8) PINDAH AKAUN ----------
# Satu format fail (tar.gz): ssh.txt, xray.txt, lim-vless, lim-vmess, lim-trojan, meta.txt
BK_CRON="/etc/cron.d/kancil-backup"
bk_make() {   # $1 = fail .tar.gz
    local w x n_ssh n_x r
    w=$(mktemp -d) || return 1
    mkdir -p "$w/d"
    [ -f "$SSH_LIST" ] && grep -E '^### ' "$SSH_LIST" > "$w/d/ssh.txt"
    [ -f "$XRAY_CFG" ] && awk '/^#(vl|vlg|vm|vmg|tr|trg) /{print; if ((getline nx) > 0) print nx}' "$XRAY_CFG" > "$w/d/xray.txt"
    for x in vless vmess trojan; do [ -d "/etc/$x" ] && cp -r "/etc/$x" "$w/d/lim-$x" 2>/dev/null; done
    n_ssh=$(grep -c '^### ' "$w/d/ssh.txt" 2>/dev/null)
    n_x=$(grep -Ec '^#(vl|vm|tr) ' "$w/d/xray.txt" 2>/dev/null)
    printf 'KANCIL-AKAUN 1\ndomain=%s\ntarikh=%s\nssh=%s\nxray=%s\n' "${domain:--}" "$(date '+%F %T')" "${n_ssh:-0}" "${n_x:-0}" > "$w/d/meta.txt"
    tar -czf "$1" -C "$w/d" . 2>/dev/null; r=$?
    rm -rf "$w"
    chmod 600 "$1" 2>/dev/null
    return $r
}
bk_send() {   # $1 = fail  $2 = kapsyen   (0 ok, 1 gagal, 2 tiada token)
    local r
    [ -z "$CHATID" ] || [ -z "$KEY" ] && return 2
    r=$(curl -s --max-time 60 -F "chat_id=$CHATID" -F "document=@$1" -F "caption=$2" "https://api.telegram.org/bot$KEY/sendDocument" 2>/dev/null)
    echo "$r" | grep -q '"ok":true' && return 0
    return 1
}
bk_run() {   # mod cron / hantar sekarang: buat, hantar, padam
    local f r
    f="/tmp/akaun-$(date +%Y%m%d).tar.gz"
    bk_make "$f" || { rm -f "$f"; return 1; }
    bk_send "$f" "Backup akaun $(date +%F) | ${domain:--}"; r=$?
    rm -f "$f"
    return $r
}
bk_on()  { printf '%s\n' '30 3 * * * root /usr/bin/m-tools backup >/dev/null 2>&1' > "$BK_CRON" 2>/dev/null && chmod 644 "$BK_CRON"; }
bk_off() { rm -f "$BK_CRON"; }
bk_info() {   # $1 = fail  -> cetak ringkasan
    local w; w=$(mktemp -d) || return 1
    tar -xzf "$1" -C "$w" --wildcards '*meta.txt' 2>/dev/null
    if head -n1 "$w/meta.txt" 2>/dev/null | grep -q '^KANCIL-AKAUN 1$'; then
        kn_row "Dari" "$(grep '^domain=' "$w/meta.txt" | cut -d= -f2-)"
        kn_row "Tarikh" "$(grep '^tarikh=' "$w/meta.txt" | cut -d= -f2-)"
        kn_row "SSH" "$(grep '^ssh=' "$w/meta.txt" | cut -d= -f2-) akaun"
        kn_row "Xray" "$(grep '^xray=' "$w/meta.txt" | cut -d= -f2-) akaun"
        rm -rf "$w"; return 0
    fi
    rm -rf "$w"; return 1
}
t_backup() {
    local p st r
    while true; do
        [ -f "$BK_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        clear; echo ""
        kn_top; kn_title "BACKUP TELEGRAM"; kn_mid
        printf '%b│%b Status  : %b\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Waktu   : setiap hari 03:30\n' "$COLOR1" "$NC"
        printf '%b│%b Isi     : akaun SSH, VMess, VLess, Trojan\n' "$COLOR1" "$NC"
        printf '%b│%b Ke      : bot Telegram kamu\n' "$COLOR1" "$NC"
        kn_mid
        printf '%b│%b Fail ada password. Bot mesti PRIVATE.\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP / MATI"
        kn_item1 "02" "HANTAR SEKARANG"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$BK_CRON" ]; then bk_off; echo -e " ${YL}Backup harian dimatikan.${NC}"
                elif bk_on; then echo -e " ${GR}Backup harian dihidupkan (03:30).${NC}"
                else echo -e " ${RD}Gagal hidupkan backup.${NC}"; fi
                sleep 2 ;;
            2|02)
                echo " Menghantar..."
                bk_run; r=$?
                case $r in
                    0) echo -e " ${GR}Dihantar ke Telegram.${NC}" ;;
                    2) echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}" ;;
                    *) echo -e " ${RD}Gagal hantar. Semak token dan internet.${NC}" ;;
                esac
                sleep 3 ;;
            0|00|x|X) return ;;
        esac
    done
}

# import: ssh guna useradd, xray guna python3 + ujian config. Config lama disimpan, gagal = dipulihkan.
bk_import() {   # $1 = fail tar.gz
    local f="$1" w today u e p py res nb rb XB tl pr us d
    local s_add=0 s_dup=0 s_old=0
    [ -f "$f" ] || { echo -e " ${RD}Fail tak jumpa.${NC}"; return 1; }
    w=$(mktemp -d) || return 1
    if ! tar -xzf "$f" -C "$w" 2>/dev/null || ! head -n1 "$w/meta.txt" 2>/dev/null | grep -q '^KANCIL-AKAUN 1$'; then
        echo -e " ${RD}Fail ni bukan backup akaun Kancil.${NC}"; rm -rf "$w"; return 1
    fi
    today=$(date +%Y-%m-%d)
    # --- SSH ---
    if [ -s "$w/ssh.txt" ]; then
        touch "$SSH_LIST" 2>/dev/null
        while read -r _ u e p; do
            [[ "$u" =~ ^[A-Za-z0-9_-]{1,32}$ ]] || continue
            [[ "$e" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue
            [ -n "$p" ] || continue
            if [[ "$e" < "$today" ]]; then s_old=$((s_old+1)); continue; fi
            if getent passwd "$u" >/dev/null 2>&1; then s_dup=$((s_dup+1)); continue; fi
            useradd -e "$e" -s /bin/false -M "$u" 2>/dev/null || { s_dup=$((s_dup+1)); continue; }
            printf '%s:%s\n' "$u" "$p" | chpasswd 2>/dev/null
            grep -q "^### $u " "$SSH_LIST" 2>/dev/null || echo "### $u $e $p" >> "$SSH_LIST"
            s_add=$((s_add+1))
        done < "$w/ssh.txt"
    fi
    # --- XRAY ---
    res="tiada xray.txt"
    if [ -s "$w/xray.txt" ] && [ -f "$XRAY_CFG" ]; then
        py="$w/merge.py"
        cat > "$py" <<'PYEOF'
import sys, re
cfg, xr, out, today = sys.argv[1:5]
ANCH = {'#vl': '#vless', '#vlg': '#vlessgrpc', '#vm': '#vmess', '#vmg': '#vmessgrpc', '#tr': '#trojanws', '#trg': '#trojangrpc'}
PROTO = {'#vl': 'vless', '#vlg': 'vless', '#vm': 'vmess', '#vmg': 'vmess', '#tr': 'trojan', '#trg': 'trojan'}
lines = open(cfg, encoding='utf-8').read().split('\n')
src = open(xr, encoding='utf-8').read().split('\n')
pairs = []
i = 0
while i + 1 < len(src):
    p = src[i].split(' ')
    if p[0] in ANCH and len(p) >= 3 and src[i + 1].startswith('},{'):
        pairs.append((p[0], p[1], p[2], src[i], src[i + 1]))
        i += 2
    else:
        i += 1
have = set()
for l in lines:
    q = l.split(' ')
    if len(q) >= 2 and q[0] in ANCH:
        have.add((q[0], q[1]))
add = 0; dup = 0; old = 0; miss = set(); users = []
for mk, user, exp, m, idl in pairs:
    if not re.match(r'^[A-Za-z0-9_.-]{1,64}$', user): continue
    if not re.match(r'^\d{4}-\d{2}-\d{2}$', exp): continue
    if exp < today:
        if mk in ('#vl', '#vm', '#tr'): old += 1
        continue
    if (mk, user) in have:
        if mk in ('#vl', '#vm', '#tr'): dup += 1
        continue
    idx = None
    for k, l in enumerate(lines):
        if l.endswith(ANCH[mk]):
            idx = k; break
    if idx is None:
        miss.add(ANCH[mk]); continue
    lines[idx + 1:idx + 1] = [m, idl]
    have.add((mk, user))
    if mk in ('#vl', '#vm', '#tr'):
        add += 1; users.append(PROTO[mk] + ' ' + user)
open(out, 'w', encoding='utf-8').write('\n'.join(lines))
open(out + '.users', 'w', encoding='utf-8').write('\n'.join(users) + ('\n' if users else ''))
print('add=%d dup=%d old=%d miss=%s' % (add, dup, old, ','.join(sorted(miss)) or '-'))
PYEOF
        res=$(python3 "$py" "$XRAY_CFG" "$w/xray.txt" "$w/new.json" "$today" 2>&1 | tail -n1)
        if [[ "$res" == add=* ]] && ! [[ "$res" == add=0\ * ]]; then
            XB=$(command -v xray 2>/dev/null || echo /usr/local/bin/xray)
            if [ -x "$XB" ] && { "$XB" run -test -config "$w/new.json" >/dev/null 2>&1 || "$XB" -test -config "$w/new.json" >/dev/null 2>&1; }; then
                nb="/root/config.json.sebelum-import-$(date +%Y%m%d-%H%M%S)"
                cp -a "$XRAY_CFG" "$nb"
                cp "$w/new.json" "$XRAY_CFG"
                systemctl restart xray >/dev/null 2>&1
                sleep 2
                if systemctl is-active --quiet xray 2>/dev/null; then
                    while read -r pr us; do
                        [ -z "$us" ] && continue
                        mkdir -p "/etc/$pr" 2>/dev/null
                        for d in "$us" "${us}IP"; do
                            [ -f "$w/lim-$pr/$d" ] && [ ! -e "/etc/$pr/$d" ] && cp "$w/lim-$pr/$d" "/etc/$pr/$d"
                        done
                        if [ "$pr" = trojan ] && [ -f "$w/lim-trojan/akun/$us" ] && [ ! -e "/etc/trojan/akun/$us" ]; then
                            mkdir -p /etc/trojan/akun; cp "$w/lim-trojan/akun/$us" "/etc/trojan/akun/$us"
                        fi
                    done < "$w/new.json.users"
                else
                    cp "$nb" "$XRAY_CFG"; systemctl restart xray >/dev/null 2>&1
                    res="GAGAL: xray tak hidup selepas import, config dipulihkan"
                fi
            else
                res="GAGAL: config baru tak lulus ujian xray, tiada apa diubah"
            fi
        fi
    fi
    rm -rf "$w"
    echo ""
    echo -e " ${WH}SSH   :${NC} ${GR}${s_add} ditambah${NC}, ${s_dup} dah ada, ${s_old} tamat"
    if [[ "$res" == add=* ]]; then
        echo -e " ${WH}Xray  :${NC} ${GR}$(echo "$res" | sed 's/add=\([0-9]*\) dup=\([0-9]*\) old=\([0-9]*\) miss=\(.*\)/\1 ditambah/')${NC}, $(echo "$res" | sed 's/.*dup=\([0-9]*\) old=\([0-9]*\).*/\1 dah ada, \2 tamat/')"
        echo "$res" | grep -q 'miss=-' || echo -e " ${YL}Tak jumpa tempat dalam config: $(echo "$res" | sed 's/.*miss=//')${NC}"
    else
        echo -e " ${WH}Xray  :${NC} ${YL}${res}${NC}"
    fi
    echo -e " ${WH}Nota  :${NC} link akaun lama lihat di menu CEK USER CONFIG"
    return 0
}
t_pindah() {
    local p f i n arr sel
    while true; do
        clear; echo ""
        kn_top; kn_title "PINDAH AKAUN"; kn_mid
        kn_item1 "01" "EKSPORT (buat fail akaun)"
        kn_item1 "02" "IMPORT (dari fail akaun)"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                f="/root/akaun-$(date +%Y%m%d-%H%M).tar.gz"
                clear; echo ""
                if bk_make "$f"; then
                    kn_top; kn_title "EKSPORT SIAP"; kn_mid
                    bk_info "$f"
                    kn_mid
                    printf '%b│%b Fail: %s\n' "$COLOR1" "$NC" "$f"
                    kn_bot; echo ""
                    echo -e " ${WH}Hantar ke VPS baru, taip di VPS ni:${NC}"
                    echo " scp $f root@IP_VPS_BARU:/root/"
                    echo -e " ${WH}Lepas tu kat VPS baru: m-tools > 08 > 02${NC}"
                    echo -e " ${YL}Fail ada password. Padam lepas siap.${NC}"
                else
                    echo -e " ${RD}Gagal buat fail.${NC}"
                fi
                kn_pause ;;
            2|02)
                clear; echo ""
                arr=(/root/akaun-*.tar.gz)
                [ -e "${arr[0]}" ] || arr=()
                kn_top; kn_title "IMPORT AKAUN"; kn_mid
                if [ "${#arr[@]}" -gt 0 ]; then
                    i=0; for n in "${arr[@]}"; do i=$((i+1)); printf '%b│%b %2d) %s\n' "$COLOR1" "$NC" "$i" "$n"; done
                else
                    printf '%b│%b Tiada fail akaun-*.tar.gz dalam /root\n' "$COLOR1" "$NC"
                fi
                kn_bot; echo ""
                read -rp " Nombor atau path fail (kosong = batal): " sel
                [ -z "$sel" ] && continue
                if [[ "$sel" =~ ^[0-9]+$ ]] && [ "$sel" -ge 1 ] && [ "$sel" -le "${#arr[@]}" ]; then f="${arr[$((sel-1))]}"; else f="$sel"; fi
                clear; echo ""
                kn_top; kn_title "SEMAK FAIL"; kn_mid
                if ! bk_info "$f"; then
                    printf '%b│%b Bukan fail akaun Kancil\n' "$COLOR1" "$NC"; kn_bot; echo ""; kn_pause; continue
                fi
                kn_bot; echo ""
                echo -e " ${YL}Akaun yang dah ada atau dah tamat dilangkau.${NC}"
                read -rp " Teruskan import? (y/n): " p
                [ "$p" = y ] || [ "$p" = Y ] && bk_import "$f"
                kn_pause ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 9) TAMBAH HARI SEMUA AKAUN ----------
# Tambah N hari pada tarikh tamat semua akaun yang masih aktif (ganti rugi bila VPS down, promosi, raya, dll).
# Tarikh baru = tarikh tamat lama + N hari (sama formula dengan menu renew). Setiap perubahan dicatat
# supaya boleh diundur dengan tepat (akaun yang dibuat selepas itu tak terjejas).
BULK_DIR="$KDIR/bulk"
kn_isdate() { [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && date -d "$1" +%F >/dev/null 2>&1; }
# bulk_apply JENIS USER LAMA BARU  -> 0 kalau tarikh berjaya ditukar
bulk_apply() {
    local t="$1" u="$2" from="$3" to="$4" ue pre
    [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    kn_isdate "$from" && kn_isdate "$to" || return 1
    ue=${u//./\\.}
    case "$t" in
        VMESS) pre=vm ;;
        VLESS) pre=vl ;;
        TROJAN) pre=tr ;;
        SSH)
            id "$u" >/dev/null 2>&1 || return 1
            grep -qE "^### ${ue} ${from}( |$)" "$SSH_LIST" 2>/dev/null || return 1
            usermod -e "$to" "$u" 2>/dev/null || return 1
            sed -i -E "s/^(### ${ue}) ${from}( |\$)/\1 ${to}\2/" "$SSH_LIST"
            return 0 ;;
        *) return 1 ;;
    esac
    grep -qE "^#${pre}g? ${ue} ${from}( |$)" "$XRAY_CFG" 2>/dev/null || return 1
    sed -i -E "s/^(#${pre}g? ${ue}) ${from}( |\$)/\1 ${to}\2/" "$XRAY_CFG"
}
# ujian config xray (0 = lulus atau tiada xray untuk diuji)
bulk_xtest() {
    local xb
    xb=$(command -v xray 2>/dev/null || ls /usr/local/bin/xray 2>/dev/null | head -n1)
    [ -z "$xb" ] && return 0
    "$xb" run -test -config "$XRAY_CFG" >/dev/null 2>&1
}
bulk_count() {   # tulis: jumlah SSH VMESS VLESS TROJAN (akaun aktif yang layak)
    local t u x d a=0 s=0 m=0 l=0 r=0
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        d=$(kn_days "$x")
        { [ "$d" -ge 0 ] && [ "$d" -le 3650 ]; } || continue
        a=$((a+1))
        case "$t" in SSH) s=$((s+1)) ;; VMESS) m=$((m+1)) ;; VLESS) l=$((l+1)) ;; TROJAN) r=$((r+1)) ;; esac
    done < <(kn_rows)
    echo "$a $s $m $l $r"
}
bulk_run() {   # $1 = bilangan hari
    local days="$1" t u x d new stamp bk ok=0 skip=0 pre_ok=1
    stamp=$(date +%Y%m%d-%H%M%S); bk="$BULK_DIR/$stamp"
    mkdir -p "$bk" 2>/dev/null || { echo " Gagal buat folder backup."; return 1; }
    cp -a "$XRAY_CFG" "$bk/config.json" 2>/dev/null
    cp -a "$SSH_LIST" "$bk/ssh" 2>/dev/null
    bulk_xtest || pre_ok=0
    : > "$bk/changes.tsv"
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        d=$(kn_days "$x")
        { [ "$d" -ge 0 ] && [ "$d" -le 3650 ]; } || continue
        new=$(date -d "$x +$days days" +%F 2>/dev/null) || { skip=$((skip+1)); continue; }
        if bulk_apply "$t" "$u" "$x" "$new"; then
            printf '%s\t%s\t%s\t%s\n' "$t" "$u" "$x" "$new" >> "$bk/changes.tsv"
            ok=$((ok+1))
        else
            skip=$((skip+1))
        fi
    done < <(kn_rows)
    if [ "$pre_ok" = 1 ] && ! bulk_xtest; then
        echo -e " ${RD}Ujian config Xray gagal selepas ubah. Mengundur semua perubahan...${NC}"
        bulk_undo_dir "$bk" >/dev/null
        if ! bulk_xtest; then cp -a "$bk/config.json" "$XRAY_CFG" 2>/dev/null; cp -a "$bk/ssh" "$SSH_LIST" 2>/dev/null; fi
        touch "$bk/.diundur"
        BULK_OK=0; BULK_SKIP=$((ok+skip)); BULK_DIR_LAST="$bk"
        return 2
    fi
    ls -1t "$BULK_DIR" 2>/dev/null | tail -n +6 | while read -r od; do rm -rf "${BULK_DIR:?}/$od"; done
    BULK_OK=$ok; BULK_SKIP=$skip; BULK_DIR_LAST="$bk"
    return 0
}
bulk_undo_dir() {   # $1 = folder backup  -> tulis: berjaya langkau
    local t u old new ok=0 skip=0
    [ -s "$1/changes.tsv" ] || { echo "0 0"; return 1; }
    while IFS=$'\t' read -r t u old new; do
        if bulk_apply "$t" "$u" "$new" "$old"; then ok=$((ok+1)); else skip=$((skip+1)); fi
    done < "$1/changes.tsv"
    echo "$ok $skip"
}
t_tambah() {
    local p days c a s m l r yn res last
    while true; do
        clear; echo ""
        kn_top; kn_title "TAMBAH HARI SEMUA"; kn_mid
        kn_item1 "01" "TAMBAH HARI (semua akaun aktif)"
        kn_item1 "02" "UNDUR YANG TERAKHIR"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                read -r a s m l r < <(bulk_count)
                clear; echo ""
                kn_top; kn_title "TAMBAH HARI SEMUA"; kn_mid
                kn_row "Akaun aktif" "$a"
                kn_row "SSH" "$s"; kn_row "VMESS" "$m"; kn_row "VLESS" "$l"; kn_row "TROJAN" "$r"
                kn_foot; echo ""
                if [ "${a:-0}" -eq 0 ]; then echo -e " ${YL}Tiada akaun aktif.${NC}"; sleep 2; continue; fi
                read -rp " Tambah berapa hari (1-365, 0 = batal): " days
                if ! [[ "$days" =~ ^[0-9]+$ ]] || [ "$days" -lt 1 ] || [ "$days" -gt 365 ]; then
                    echo -e " ${YL}Dibatalkan.${NC}"; sleep 2; continue
                fi
                echo -e " Semua ${WH}${a}${NC} akaun aktif akan ditambah ${WH}${days}${NC} hari."
                echo -e " ${YL}Backup dibuat dulu. Boleh diundur.${NC}"
                read -rp " Teruskan? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || { echo -e " ${YL}Dibatalkan.${NC}"; sleep 2; continue; }
                bulk_run "$days"; res=$?
                if [ "$res" -eq 0 ]; then
                    echo -e " ${GR}Siap: ${BULK_OK} akaun ditambah ${days} hari.${NC}"
                    [ "${BULK_SKIP:-0}" -gt 0 ] && echo -e " ${YL}Dilangkau: ${BULK_SKIP}${NC}"
                    if [ -n "$CHATID" ] && [ -n "$KEY" ]; then
                        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "Tambah hari semua akaun" "━━━━━━━━━━━━━━━━" "Tambah : ${days} hari" "Akaun  : ${BULK_OK}" "Server : $(kn_esc "${domain:-$(hostname)}")" "$KN_BRAND")"
                    fi
                else
                    echo -e " ${RD}Tiada apa yang ditukar (diundur).${NC}"
                fi
                kn_pause ;;
            2|02)
                last=$(ls -1t "$BULK_DIR" 2>/dev/null | while read -r od; do [ -f "$BULK_DIR/$od/changes.tsv" ] && [ ! -f "$BULK_DIR/$od/.diundur" ] && [ -s "$BULK_DIR/$od/changes.tsv" ] && { echo "$od"; break; }; done)
                if [ -z "$last" ]; then echo -e " ${YL}Tiada perubahan untuk diundur.${NC}"; sleep 2; continue; fi
                echo -e " Undur tambah hari pada ${WH}$(wc -l < "$BULK_DIR/$last/changes.tsv")${NC} akaun (${last})."
                echo -e " ${YL}Akaun yang dah diubah semula selepas itu dilangkau.${NC}"
                read -rp " Teruskan? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || { sleep 1; continue; }
                read -r c s < <(bulk_undo_dir "$BULK_DIR/$last")
                touch "$BULK_DIR/$last/.diundur"
                echo -e " ${GR}Diundur: ${c} akaun.${NC} ${YL}Dilangkau: ${s}${NC}"
                kn_pause ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 10) AMARAN LOGIN ROOT (Telegram) ----------
LOGIN_HOOK="/etc/profile.d/kancil-login.sh"
LOGIN_TRUST="$KDIR/login.trust"
LOGIN_LAST="$KDIR/login.last"
login_on() {
    cat > "$LOGIN_HOOK" <<'EOT'
# kancil: amaran login root ke Telegram (hidup/mati di m-tools)
if [ -n "$SSH_CONNECTION" ] && [ "$(id -u)" = 0 ] && [ -t 0 ] && [ -x /usr/bin/m-tools ]; then
    ( /usr/bin/m-tools loginalert "${SSH_CONNECTION%% *}" >/dev/null 2>&1 & )
fi
EOT
    chmod 644 "$LOGIN_HOOK" 2>/dev/null
}
login_off() { rm -f "$LOGIN_HOOK"; }
# dipanggil dari hook semasa login. 0 = dihantar/dilangkau, 1 = IP tak sah, 2 = tiada token
login_alert() {
    local ip="$1" now last org cc
    [[ "$ip" =~ ^[0-9A-Fa-f:.]+$ ]] || return 1
    [ -z "$CHATID" ] || [ -z "$KEY" ] && return 2
    grep -qxF "$ip" "$LOGIN_TRUST" 2>/dev/null && return 0
    now=$(date +%s)
    last=$(awk -v i="$ip" '$1==i {print $2}' "$LOGIN_LAST" 2>/dev/null | tail -n1)
    [[ "$last" =~ ^[0-9]+$ ]] || last=0
    [ $(( now - last )) -lt 600 ] && return 0
    { grep -v "^$ip " "$LOGIN_LAST" 2>/dev/null; echo "$ip $now"; } | tail -n 50 > "$LOGIN_LAST.t" 2>/dev/null && mv "$LOGIN_LAST.t" "$LOGIN_LAST"
    cc=$(curl -s --max-time 3 "https://ipinfo.io/${ip}/country" 2>/dev/null | head -c 40 | tr -d '\r\n')
    org=$(curl -s --max-time 3 "https://ipinfo.io/${ip}/org" 2>/dev/null | head -c 60 | tr -d '\r\n')
    case "$cc$org" in *[\<\>\{\}]*) cc=""; org="" ;; esac
    kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>LOGIN ROOT KE VPS</b>" "━━━━━━━━━━━━━━━━" "Dari    : <code>$(kn_esc "$ip")</code>" "Negara  : $(kn_esc "${cc:--}") $(kn_esc "$org")" "Server  : $(kn_esc "${domain:-$(hostname)}")" "Masa    : $(date '+%F %T')" "━━━━━━━━━━━━━━━━" "Bukan anda? Tukar kata laluan root.")"
}
t_login() {
    local p st ip n
    while true; do
        [ -f "$LOGIN_HOOK" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        n=$(grep -c . "$LOGIN_TRUST" 2>/dev/null); n=${n:-0}
        ip="${SSH_CONNECTION%% *}"
        clear; echo ""
        kn_top; kn_title "AMARAN LOGIN ROOT"; kn_mid
        printf '%b│%b Status  : %b\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Bila    : ada login root ke VPS ni\n' "$COLOR1" "$NC"
        printf '%b│%b Hantar  : Telegram (IP, negara, masa)\n' "$COLOR1" "$NC"
        printf '%b│%b IP dipercayai : %s\n' "$COLOR1" "$NC" "$n"
        [ -n "$ip" ] && printf '%b│%b IP sekarang  : %s\n' "$COLOR1" "$NC" "$ip"
        kn_mid
        kn_item1 "01" "HIDUP / MATI"
        kn_item1 "02" "UJIAN TELEGRAM"
        kn_item1 "03" "TAMBAH IP DIPERCAYAI"
        kn_item1 "04" "BUANG IP DIPERCAYAI"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$LOGIN_HOOK" ]; then login_off; echo -e " ${YL}Amaran dimatikan.${NC}"
                elif login_on; then echo -e " ${GR}Amaran dihidupkan (login seterusnya).${NC}"
                else echo -e " ${RD}Gagal hidupkan amaran.${NC}"; fi
                sleep 2 ;;
            2|02)
                if [ -z "$CHATID" ] || [ -z "$KEY" ]; then echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}"
                else
                    kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>UJIAN AMARAN LOGIN</b>" "Dari : <code>$(kn_esc "${ip:-ujian}")</code>" "Server : $(kn_esc "${domain:-$(hostname)}")")"
                    echo -e " ${GR}Dihantar. Semak Telegram.${NC}"
                fi
                sleep 3 ;;
            3|03)
                read -rp " IP (kosong = IP sekarang ${ip:--}): " p
                [ -z "$p" ] && p="$ip"
                if [[ "$p" =~ ^[0-9A-Fa-f:.]+$ ]]; then
                    grep -qxF "$p" "$LOGIN_TRUST" 2>/dev/null || echo "$p" >> "$LOGIN_TRUST"
                    echo -e " ${GR}Ditambah: $p${NC}"
                else echo -e " ${RD}IP tak sah.${NC}"; fi
                sleep 2 ;;
            4|04)
                clear; echo ""
                if [ -s "$LOGIN_TRUST" ]; then nl -w2 -s') ' "$LOGIN_TRUST"; else echo " Tiada IP dipercayai."; sleep 2; continue; fi
                echo ""
                read -rp " Taip IP yang nak dibuang (kosong = batal): " p
                if [ -n "$p" ] && grep -qxF "$p" "$LOGIN_TRUST" 2>/dev/null; then
                    grep -vxF "$p" "$LOGIN_TRUST" > "$LOGIN_TRUST.t"; mv "$LOGIN_TRUST.t" "$LOGIN_TRUST"; echo -e " ${GR}Dibuang.${NC}"
                else echo -e " ${YL}Tiada perubahan.${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 11) UJI VPS (laju + laluan) ----------
kn_mbps() { awk -v v="${1:-0}" 'BEGIN{printf "%.1f", v*8/1000000}'; }
uji_laju() {
    local dl ul pg
    clear; echo ""
    kn_top; kn_title "UJI LAJU VPS"; kn_mid
    printf '%b│%b Sila tunggu (lebih kurang 20 saat)...\n' "$COLOR1" "$NC"
    dl=$(curl -s -o /dev/null -m 20 -w '%{speed_download}' "https://speed.cloudflare.com/__down?bytes=50000000" 2>/dev/null)
    ul=$(head -c 20000000 /dev/zero | curl -s -o /dev/null -m 20 -w '%{speed_upload}' --data-binary @- "https://speed.cloudflare.com/__up" 2>/dev/null)
    pg=$(ping -c 3 -W 2 -q 1.1.1.1 2>/dev/null | awk -F'/' '/^(rtt|round-trip)/ {printf "%.0f", $5}')
    clear; echo ""
    kn_top; kn_title "UJI LAJU VPS"; kn_mid
    if awk -v v="${dl:-0}" 'BEGIN{exit !(v>0)}'; then kn_row "Muat turun" "$(kn_mbps "$dl") Mbps"; else kn_row "Muat turun" "gagal"; fi
    if awk -v v="${ul:-0}" 'BEGIN{exit !(v>0)}'; then kn_row "Muat naik" "$(kn_mbps "$ul") Mbps"; else kn_row "Muat naik" "gagal"; fi
    if [ -n "$pg" ]; then kn_row "Ping" "${pg} ms (1.1.1.1)"; else kn_row "Ping" "gagal"; fi
    kn_foot
    kn_pause
}
# kod HTTP ujian WebSocket ke nginx tempatan.  ws_code SKEMA PORT HOST PATH
ws_code() {
    local sk="$1" port="$2" host="$3" path="$4" c
    c=$(curl -sk --http1.1 -m 2 -o /dev/null -w '%{http_code}' -H "Host: $host" -H 'Connection: Upgrade' -H 'Upgrade: websocket' \
        -H 'Sec-WebSocket-Version: 13' -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' "${sk}://127.0.0.1:${port}${path}" 2>/dev/null)
    echo "${c:-000}"
}
ws_txt() {
    case "$1" in
        101) printf '%bOK (101)%b' "$GR" "$NC" ;;
        000) printf '%btiada respon%b' "$RD" "$NC" ;;
        200|301|302|404) printf '%bbukan WS (%s)%b' "$YL" "$1" "$NC" ;;
        *) printf '%bkod %s%b' "$RD" "$1" "$NC" ;;
    esac
}
uji_laluan() {
    local w sk port path host k lbl i
    w=$(mktemp -d) || return
    [ -z "$domain" ] && domain="$(cat /etc/xray/domain 2>/dev/null)"
    clear; echo ""
    kn_top; kn_title "UJI LALUAN"; kn_mid
    printf '%b│%b Menguji nginx di VPS ni...\n' "$COLOR1" "$NC"
    k=0
    for port in 80 443; do
        sk=http; [ "$port" = 443 ] && sk=https
        for path in / /vless /vmess; do
            k=$((k+1))
            ( ws_code "$sk" "$port" "$domain" "$path" > "$w/$k.r" ) &
            echo "$port $path $domain" > "$w/$k.l"
        done
    done
    k=$((k+1))
    ( ws_code http 80 "uji.${domain}" /vless > "$w/$k.r" ) &
    echo "80 /vless uji.${domain}" > "$w/$k.l"
    wait
    clear; echo ""
    kn_top; kn_title "UJI LALUAN"; kn_mid
    kn_row "Domain" "${domain:--}"
    kn_mid
    for ((i=1; i<=k; i++)); do
        lbl=$(cut -d' ' -f1-2 "$w/$i.l")
        host=$(cut -d' ' -f3 "$w/$i.l")
        [ "$host" != "$domain" ] && lbl="$lbl sub"
        printf '%b│%b %-14s %b%s\n' "$COLOR1" "$NC" "$lbl" "$(ws_txt "$(cat "$w/$i.r")")" "$NC"
    done
    kn_mid
    printf '%b│%b 101 = WebSocket hidup. sub = ujian\n' "$COLOR1" "$NC"
    printf '%b│%b subdomain wildcard. 443 guna TLS.\n' "$COLOR1" "$NC"
    kn_foot
    rm -rf "$w"
    kn_pause
}
t_uji() {
    local p
    while true; do
        clear; echo ""
        kn_top; kn_title "UJI VPS"; kn_mid
        kn_item1 "01" "UJI LAJU (muat turun / naik / ping)"
        kn_item1 "02" "UJI LALUAN (path / dan /vless)"
        kn_item1 "03" "SEMAK DOMAIN (A record / wildcard / sijil)"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01) uji_laju ;;
            2|02) uji_laluan ;;
            3|03) uji_domain ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 12) BERSIH VPS ----------
BERSIH_CRON="/etc/cron.d/kancil-bersih"
# Selamat: log lama, cache apt, journal > 3 hari, log besar dikosongkan (fail kekal). Tak sentuh /etc, /root atau akaun.
bersih_run() {
    local b a f sz
    b=$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')
    journalctl --vacuum-time=3d >/dev/null 2>&1
    apt-get clean >/dev/null 2>&1
    find /var/log -type f \( -name '*.gz' -o -name '*.old' -o -name '*.[0-9]' \) -mtime +1 -delete 2>/dev/null
    for f in /var/log/nginx/access.log /var/log/nginx/error.log /var/log/xray/access.log /var/log/xray/error.log; do
        [ -f "$f" ] || continue
        sz=$(stat -c %s "$f" 2>/dev/null || echo 0)
        [ "$sz" -gt 5242880 ] && : > "$f"
    done
    f=/var/log/btmp
    if [ -f "$f" ]; then sz=$(stat -c %s "$f" 2>/dev/null || echo 0); [ "$sz" -gt 20971520 ] && : > "$f"; fi
    a=$(df -k / 2>/dev/null | awk 'NR==2 {print $4}')
    BERSIH_FREED=$(awk -v a="${a:-0}" -v b="${b:-0}" 'BEGIN{v=(a-b)/1024; if (v<0) v=0; printf "%.0f", v}')
    BERSIH_FREE=$(df -h / 2>/dev/null | awk 'NR==2 {print $4}')
}
bersih_on()  { printf '%s\n' '40 3 * * 0 root /usr/bin/m-tools bersih >/dev/null 2>&1' > "$BERSIH_CRON" 2>/dev/null && chmod 644 "$BERSIH_CRON"; }
bersih_off() { rm -f "$BERSIH_CRON"; }
t_bersih() {
    local p st yn
    while true; do
        [ -f "$BERSIH_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        clear; echo ""
        kn_top; kn_title "BERSIH VPS"; kn_mid
        kn_row "Disk" "$(df -h / 2>/dev/null | awk 'NR==2 {print $3"/"$2" ("$5")"}')"
        printf '%b│%b Jadual  : %b (Ahad 03:40)\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Dibuang : log lama, cache apt, journal\n' "$COLOR1" "$NC"
        printf '%b│%b           lebih 3 hari, log besar\n' "$COLOR1" "$NC"
        printf '%b│%b Akaun dan tetapan tak disentuh\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "BERSIH SEKARANG"
        kn_item1 "02" "JADUAL MINGGUAN HIDUP / MATI"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                read -rp " Bersihkan sekarang? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                bersih_run
                echo -e " ${GR}Siap. Dibebaskan lebih kurang ${BERSIH_FREED} MB. Ruang kosong: ${BERSIH_FREE}${NC}"
                kn_pause ;;
            2|02)
                if [ -f "$BERSIH_CRON" ]; then bersih_off; echo -e " ${YL}Jadual dimatikan.${NC}"
                elif bersih_on; then echo -e " ${GR}Jadual dihidupkan (Ahad 03:40).${NC}"
                else echo -e " ${RD}Gagal hidupkan jadual.${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 13) LAPORAN TELEGRAM ----------
LAPOR_CRON="/etc/cron.d/kancil-laporan"
laporan_text() {
    local t u x d a=0 s=0 m=0 l=0 r=0 soon=0 exp=0 ram disk load up cdays cend tr_d tr_m vn
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        d=$(kn_days "$x")
        case "$t" in SSH) s=$((s+1)) ;; VMESS) m=$((m+1)) ;; VLESS) l=$((l+1)) ;; TROJAN) r=$((r+1)) ;; esac
        a=$((a+1))
        if [ "$d" -lt 0 ]; then exp=$((exp+1)); elif [ "$d" -le 7 ]; then soon=$((soon+1)); fi
    done < <(kn_rows)
    ram=$(free -m 2>/dev/null | awk '/Mem:/ {printf "%d/%d MB", $3, $2}')
    disk=$(df -h / 2>/dev/null | awk 'NR==2 {print $3"/"$2" ("$5")"}')
    load=$(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null)
    up=$(uptime -p 2>/dev/null | sed 's/^up //')
    cdays=""
    if [ -f /etc/xray/xray.crt ] && command -v openssl >/dev/null 2>&1; then
        cend=$(openssl x509 -enddate -noout -in /etc/xray/xray.crt 2>/dev/null | cut -d= -f2)
        [ -n "$cend" ] && cdays=$(( ( $(date -d "$cend" +%s 2>/dev/null || echo 0) - $(date +%s) ) / 86400 ))
    fi
    tr_d="-"; tr_m="-"
    if command -v vnstat >/dev/null 2>&1; then
        vn=$(vnstat --oneline 2>/dev/null | head -n1)
        if [ -n "$vn" ]; then IFS=';' read -ra VN <<< "$vn"; [ -n "${VN[5]}" ] && tr_d="${VN[5]}"; [ -n "${VN[10]}" ] && tr_m="${VN[10]}"; fi
    fi
    printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Laporan VPS</b> - $(date '+%F')" "━━━━━━━━━━━━━━━━" \
        "Akaun   : ${a} (SSH ${s} | VMESS ${m} | VLESS ${l} | TROJAN ${r})" \
        "Hampir  : ${soon} (tamat dalam 7 hari)" "Tamat   : ${exp}" "━━━━━━━━━━━━━━━━" \
        "RAM     : $(kn_esc "$ram")" "Disk    : $(kn_esc "$disk")" "Beban   : $(kn_esc "$load")" "Hidup   : $(kn_esc "$up")" \
        "Trafik  : hari ini $(kn_esc "$tr_d") | bulan ini $(kn_esc "$tr_m")"
    [[ "$cdays" =~ ^-?[0-9]+$ ]] && printf 'Sijil SSL: %s hari lagi\n' "$cdays"
    printf '%s\n' "━━━━━━━━━━━━━━━━" "Server  : $(kn_esc "${domain:-$(hostname)}")" "$KN_BRAND"
}
laporan_send() {   # 0 = dihantar, 2 = tiada token
    [ -z "$CHATID" ] || [ -z "$KEY" ] && return 2
    kn_send "$(laporan_text)"
    return 0
}
lapor_on()  { printf '%s\n' '0 8 * * 1 root /usr/bin/m-tools laporan >/dev/null 2>&1' > "$LAPOR_CRON" 2>/dev/null && chmod 644 "$LAPOR_CRON"; }
lapor_off() { rm -f "$LAPOR_CRON"; }
t_laporan() {
    local p st r
    while true; do
        [ -f "$LAPOR_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        clear; echo ""
        kn_top; kn_title "LAPORAN TELEGRAM"; kn_mid
        printf '%b│%b Mingguan : %b (Isnin 08:00)\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Isi : akaun, tamat, RAM, disk, trafik\n' "$COLOR1" "$NC"
        printf '%b│%b Tiada password, UUID atau link\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HANTAR SEKARANG"
        kn_item1 "02" "MINGGUAN HIDUP / MATI"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                laporan_send; r=$?
                if [ "$r" -eq 0 ]; then echo -e " ${GR}Dihantar ke Telegram.${NC}"; else echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}"; fi
                sleep 3 ;;
            2|02)
                if [ -f "$LAPOR_CRON" ]; then lapor_off; echo -e " ${YL}Laporan mingguan dimatikan.${NC}"
                elif lapor_on; then echo -e " ${GR}Laporan mingguan dihidupkan (Isnin 08:00).${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 14) REBOOT AUTO ----------
REBOOT_CRON="/etc/cron.d/kancil-reboot"
HARI_NAMA=(Ahad Isnin Selasa Rabu Khamis Jumaat Sabtu)
reboot_day() {
    local d
    d=$(awk '!/^#/ && NF>=6 {print $5; exit}' "$REBOOT_CRON" 2>/dev/null)
    [[ "$d" =~ ^[0-6]$ ]] && echo "$d" || echo 0
}
reboot_on() {   # $1 = hari 0-6
    printf '%s\n' "30 4 * * $1 root /usr/bin/m-tools reboot >/dev/null 2>&1" > "$REBOOT_CRON" 2>/dev/null && chmod 644 "$REBOOT_CRON"
}
reboot_off() { rm -f "$REBOOT_CRON"; }
reboot_run() {   # dipanggil cron: Telegram dulu, lepas tu reboot
    if [ -n "$CHATID" ] && [ -n "$KEY" ]; then
        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>REBOOT AUTO</b>" "VPS reboot sekarang (jadual mingguan)." "Server : $(kn_esc "${domain:-$(hostname)}")" "Masa   : $(date '+%F %T')")"
    fi
    sleep 3
    systemctl reboot 2>/dev/null || /sbin/reboot
}
t_reboot() {
    local p st d
    while true; do
        [ -f "$REBOOT_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        d=$(reboot_day)
        clear; echo ""
        kn_top; kn_title "REBOOT AUTO"; kn_mid
        printf '%b│%b Status  : %b\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Jadual  : setiap %s 04:30\n' "$COLOR1" "$NC" "${HARI_NAMA[$d]}"
        printf '%b│%b Telegram dihantar sebelum reboot\n' "$COLOR1" "$NC"
        printf '%b│%b Sambungan putus lebih kurang 1 minit\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP / MATI"
        kn_item1 "02" "TUKAR HARI (dan hidupkan)"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$REBOOT_CRON" ]; then reboot_off; echo -e " ${YL}Reboot auto dimatikan.${NC}"
                elif reboot_on "$d"; then echo -e " ${GR}Reboot auto dihidupkan (${HARI_NAMA[$d]} 04:30).${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            2|02)
                echo " 0=Ahad 1=Isnin 2=Selasa 3=Rabu 4=Khamis 5=Jumaat 6=Sabtu"
                read -rp " Hari (0-6): " p
                if [[ "$p" =~ ^[0-6]$ ]] && reboot_on "$p"; then
                    echo -e " ${GR}Reboot auto hidup: setiap ${HARI_NAMA[$p]} 04:30.${NC}"
                else echo -e " ${RD}Nombor tak sah.${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 15) TRAFIK AKAUN ----------
# Guna API statistik Xray (127.0.0.1:10085). Kiraan mula semula dari kosong bila xray restart.
kn_size() {
    awk -v b="${1:-0}" 'BEGIN{ if (b>=1073741824) printf "%.2f GB", b/1073741824; else if (b>=1048576) printf "%.1f MB", b/1048576; else printf "%.0f KB", b/1024 }'
}
trafik_rows() {   # keluar: user|bait (naik + turun), paling banyak dahulu
    local j
    command -v xray >/dev/null 2>&1 || return 1
    j=$(xray api statsquery --server=127.0.0.1:10085 -pattern "user>>>" 2>/dev/null) || return 1
    [ -n "$j" ] || return 1
    if command -v jq >/dev/null 2>&1; then
        printf '%s' "$j" | jq -r '.stat[]? | "\(.name)|\(.value // 0)"' 2>/dev/null
    else
        printf '%s' "$j" | tr -d '\n\r\t ' | grep -o '"name":"[^"]*"[^}]*' | sed -E 's/^"name":"([^"]*)"(,"value":"?([0-9]+)"?)?.*/\1|\3/'
    fi | awk -F'|' '{ n=split($1,a,">>>"); if (n>=4 && a[2]!="") s[a[2]]+=($2+0) } END { for (u in s) printf "%s|%.0f\n", u, s[u] }' | sort -t'|' -k2,2nr
}
trafik_text() {   # $1 = baris user|bait
    local i=0 u b tot
    tot=$(printf '%s\n' "$1" | awk -F'|' '{s+=$2} END{printf "%.0f", s}')
    printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>TRAFIK AKAUN (10 teratas)</b>" "━━━━━━━━━━━━━━━━"
    while IFS='|' read -r u b; do
        [ -z "$u" ] && continue
        i=$((i+1)); [ "$i" -gt 10 ] && break
        printf '%s. <code>%s</code> : %s\n' "$i" "$(kn_esc "$u")" "$(kn_size "$b")"
    done <<< "$1"
    printf '%s\n' "━━━━━━━━━━━━━━━━" "Jumlah : $(kn_size "$tot")" "Server : $(kn_esc "${domain:-$(hostname)}")"
}
t_trafik() {
    local p rows i u b tot yn
    while true; do
        rows=$(trafik_rows)
        clear; echo ""
        kn_top; kn_title "TRAFIK AKAUN"; kn_mid
        if [ -z "$rows" ]; then
            printf '%b│%b Belum ada data trafik.\n' "$COLOR1" "$NC"
            printf '%b│%b (belum ada yang guna, atau xray mati)\n' "$COLOR1" "$NC"
        else
            tot=$(printf '%s\n' "$rows" | awk -F'|' '{s+=$2} END{printf "%.0f", s}')
            kn_row "Jumlah" "$(kn_size "$tot")"
            kn_mid
            i=0
            while IFS='|' read -r u b; do
                [ -z "$u" ] && continue
                i=$((i+1)); [ "$i" -gt 15 ] && break
                printf '%b│%b %2d %-14.14s %s\n' "$COLOR1" "$NC" "$i" "$u" "$(kn_size "$b")"
            done <<< "$rows"
            kn_mid
            printf '%b│%b 15 teratas. Kiraan sejak xray dimulakan.\n' "$COLOR1" "$NC"
        fi
        kn_mid
        kn_item1 "01" "HANTAR KE TELEGRAM"
        kn_item1 "02" "KOSONGKAN KIRAAN"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -z "$rows" ]; then echo -e " ${YL}Tiada data.${NC}"
                elif [ -z "$CHATID" ] || [ -z "$KEY" ]; then echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}"
                else kn_send "$(trafik_text "$rows")"; echo -e " ${GR}Dihantar. Semak Telegram.${NC}"; fi
                sleep 2 ;;
            2|02)
                read -rp " Kosongkan semua kiraan trafik? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                if xray api statsquery --server=127.0.0.1:10085 -pattern "user>>>" -reset >/dev/null 2>&1; then echo -e " ${GR}Kiraan dikosongkan.${NC}"
                else echo -e " ${RD}Gagal (xray mati / API tak aktif).${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 16) AKAUN DIKONGSI ----------
# Baca log akses Xray: berapa IP berbeza guna satu akaun. IP 127.0.0.1 (dari nginx) diabaikan.
XLOG="/var/log/xray/access.log"
# kongsi_scan        -> user|bil_IP , dan baris akhir  #local|n
# kongsi_scan USER   -> IP|bil_sambungan untuk akaun itu
kongsi_scan() {
    [ -s "$XLOG" ] || return 1
    tail -n 30000 "$XLOG" 2>/dev/null | awk -v want="$1" '
        / accepted / && /email: / {
            for (i=1;i<=NF;i++) if ($i=="accepted") break
            ip=$(i-1); sub(/^(tcp|udp):/,"",ip)
            if (ip ~ /^\[/) { sub(/^\[/,"",ip); sub(/\]:?[0-9]*$/,"",ip) }
            else if (ip ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(:[0-9]+)?$/) sub(/:[0-9]+$/,"",ip)
            else next
            if (ip=="127.0.0.1" || ip=="::1") { loc++; next }
            u=$0; sub(/.*email: /,"",u); sub(/[ \t].*$/,"",u)
            if (u=="") next
            if (want!="") { if (u==want) c[ip]++; next }
            k=u SUBSEP ip
            if (!(k in seen)) { seen[k]=1; n[u]++ }
        }
        END {
            if (want!="") { for (ip in c) printf "%s|%d\n", ip, c[ip]; exit }
            for (u in n) printf "%s|%d\n", u, n[u]
            printf "#local|%d\n", loc+0
        }' | sort -t'|' -k2,2nr
}
t_kongsi() {
    local p rows loc i u n col who
    while true; do
        rows=$(kongsi_scan)
        clear; echo ""
        kn_top; kn_title "AKAUN DIKONGSI"; kn_mid
        if [ ! -s "$XLOG" ]; then
            printf '%b│%b Log akses xray kosong / tak aktif.\n' "$COLOR1" "$NC"
        else
            loc=$(printf '%s\n' "$rows" | awk -F'|' '$1=="#local" {print $2}')
            rows=$(printf '%s\n' "$rows" | grep -v '^#local|')
            if [ -z "$rows" ]; then
                printf '%b│%b Tiada IP pengguna dalam log.\n' "$COLOR1" "$NC"
                if [ "${loc:-0}" -gt 0 ]; then
                    printf '%b│%b Semua tunjuk 127.0.0.1: nginx tak hantar\n' "$COLOR1" "$NC"
                    printf '%b│%b IP sebenar, jadi tak boleh dikesan.\n' "$COLOR1" "$NC"
                fi
            else
                printf '%b│%b Akaun dengan banyak IP (log terkini)\n' "$COLOR1" "$NC"
                kn_mid
                i=0
                while IFS='|' read -r u n; do
                    [ -z "$u" ] && continue
                    i=$((i+1)); [ "$i" -gt 15 ] && break
                    if [ "$n" -ge 3 ]; then col="$RD"; elif [ "$n" -eq 2 ]; then col="$YL"; else col="$WH"; fi
                    printf '%b│%b %2d %-14.14s %b%s IP%b\n' "$COLOR1" "$NC" "$i" "$u" "$col" "$n" "$NC"
                done <<< "$rows"
                kn_mid
                printf '%b│%b Merah = 3 IP atau lebih (mungkin dikongsi).\n' "$COLOR1" "$NC"
                printf '%b│%b 2 IP biasa: tukar WiFi / data.\n' "$COLOR1" "$NC"
            fi
        fi
        kn_mid
        kn_item1 "01" "LIHAT IP SATU AKAUN"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                read -rp " Nama akaun: " who
                [ -z "$who" ] && continue
                clear; echo ""
                kn_top; kn_title "IP AKAUN"; kn_mid
                kn_row "Akaun" "$who"
                kn_mid
                p=$(kongsi_scan "$who")
                if [ -z "$p" ]; then printf '%b│%b Tiada rekod untuk akaun ni.\n' "$COLOR1" "$NC"
                else
                    while IFS='|' read -r u n; do
                        [ -z "$u" ] && continue
                        printf '%b│%b %-24s %s kali\n' "$COLOR1" "$NC" "$u" "$n"
                    done <<< "$p"
                fi
                kn_foot
                kn_pause ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 17) SIJIL & MASA ----------
SIJIL_CRT="/etc/xray/xray.crt"
SIJIL_KEY="/etc/xray/xray.key"
ACME_SH="/root/.acme.sh/acme.sh"
SIJIL_BAK="$KDIR/sijil-bak"
SIJIL_LOG="$KDIR/sijil.log"
SIJIL_LOCK="/run/kancil-sijil.lock"
SIJIL_CRON="/etc/cron.d/kancil-sijil"
SIJIL_WAIT=2
sijil_log() {
    echo "$(date '+%F %T') $*" >> "$SIJIL_LOG" 2>/dev/null
    if [ "$(wc -l < "$SIJIL_LOG" 2>/dev/null || echo 0)" -gt 100 ]; then
        tail -n 50 "$SIJIL_LOG" > "$SIJIL_LOG.t" 2>/dev/null && mv "$SIJIL_LOG.t" "$SIJIL_LOG"
    fi
}
sijil_days() {   # baki hari sijil; gagal = tiada output
    local e
    command -v openssl >/dev/null 2>&1 && [ -f "$SIJIL_CRT" ] || return 1
    e=$(openssl x509 -enddate -noout -in "$SIJIL_CRT" 2>/dev/null | cut -d= -f2)
    [ -n "$e" ] || return 1
    e=$(date -d "$e" +%s 2>/dev/null) || return 1
    echo $(( (e - $(date +%s)) / 86400 ))
}
sijil_padan() {   # kunci sepadan dengan sijil?   sijil_padan CRT KEY
    local a b
    a=$(openssl x509 -pubkey -noout -in "$1" 2>/dev/null | openssl md5 2>/dev/null)
    b=$(openssl pkey -pubout -in "$2" 2>/dev/null | openssl md5 2>/dev/null)
    [ -n "$a" ] && [ "$a" = "$b" ]
}
sijil_pulih() {   # pulihkan sijil lama dari backup
    cp -p "$SIJIL_BAK/$(basename "$SIJIL_CRT")" "$SIJIL_CRT" 2>/dev/null
    cp -p "$SIJIL_BAK/$(basename "$SIJIL_KEY")" "$SIJIL_KEY" 2>/dev/null
}
# Perbaharui sijil. $1 = force (manual) atau auto (cron: hanya bila baki 10 hari atau kurang).
# Servis web berhenti lebih kurang setengah minit (kaedah standalone). Gagal = sijil lama dipulihkan.
# Hasil: SIJIL_DID (1 = cuba), SIJIL_OK (1 = berjaya), SIJIL_MSG
SIJIL_DID=0; SIJIL_OK=0; SIJIL_MSG=""
sijil_run() {
    local mode="${1:-auto}" d0 d1 p80 other="" rc f
    SIJIL_DID=0; SIJIL_OK=0; SIJIL_MSG=""
    [ -z "$domain" ] && domain="$(cat /etc/xray/domain 2>/dev/null)"
    if command -v flock >/dev/null 2>&1; then
        exec 9>"$SIJIL_LOCK" 2>/dev/null
        flock -n 9 || { SIJIL_MSG="Sedang berjalan, cuba sebentar lagi."; return 1; }
    fi
    d0=$(sijil_days) || { SIJIL_MSG="Sijil tak dapat dibaca."; sijil_log "sijil tak dapat dibaca"; return 1; }
    if [ "$mode" != force ] && [ "$d0" -gt 10 ]; then SIJIL_MSG="Sijil masih ${d0} hari. Tak perlu."; return 0; fi
    [ -n "$domain" ] || { SIJIL_MSG="Domain tak jumpa."; return 1; }
    [ -x "$ACME_SH" ] || { SIJIL_MSG="acme.sh tiada. Guna: certv2ray"; sijil_log "acme.sh tiada"; return 1; }
    mkdir -p "$SIJIL_BAK" 2>/dev/null
    cp -p "$SIJIL_CRT" "$SIJIL_KEY" "$SIJIL_BAK/" 2>/dev/null || { SIJIL_MSG="Gagal backup sijil lama. Tiada apa diubah."; return 1; }
    SIJIL_DID=1
    p80=$(ss -ltnp 2>/dev/null | awk '$4 ~ /:80$/' | grep -o 'users:(("[^"]*"' | head -1 | cut -d'"' -f2)
    if [ -n "$p80" ] && [ "$p80" != nginx ] && systemctl is-active --quiet "$p80" 2>/dev/null; then other="$p80"; fi
    systemctl stop nginx >/dev/null 2>&1
    [ -n "$other" ] && systemctl stop "$other" >/dev/null 2>&1
    sleep 1
    "$ACME_SH" --set-default-ca --server letsencrypt >/dev/null 2>&1
    "$ACME_SH" --renew -d "$domain" --ecc --force > "$SIJIL_LOG.acme" 2>&1
    rc=$?
    if [ "$rc" -eq 0 ]; then
        "$ACME_SH" --installcert -d "$domain" --fullchainpath "$SIJIL_CRT" --keypath "$SIJIL_KEY" --ecc >> "$SIJIL_LOG.acme" 2>&1 || rc=1
    fi
    if [ "$rc" -eq 0 ]; then
        for f in "$SIJIL_CRT" "$SIJIL_KEY"; do   # kekalkan kebenaran fail asal
            chmod --reference="$SIJIL_BAK/$(basename "$f")" "$f" 2>/dev/null
            chown --reference="$SIJIL_BAK/$(basename "$f")" "$f" 2>/dev/null
        done
        d1=$(sijil_days)
        if [[ "$d1" =~ ^-?[0-9]+$ ]] && [ "$d1" -gt "$d0" ] && sijil_padan "$SIJIL_CRT" "$SIJIL_KEY"; then SIJIL_OK=1; fi
    fi
    [ "$SIJIL_OK" = 1 ] || sijil_pulih
    systemctl start nginx >/dev/null 2>&1
    sleep "$SIJIL_WAIT"
    if [ "$SIJIL_OK" = 1 ] && ! systemctl is-active --quiet nginx 2>/dev/null; then   # nginx tak mahu hidup dengan sijil baru
        SIJIL_OK=0; sijil_pulih
        systemctl start nginx >/dev/null 2>&1
    fi
    [ -n "$other" ] && systemctl start "$other" >/dev/null 2>&1
    [ "$SIJIL_OK" = 1 ] && systemctl restart xray >/dev/null 2>&1
    if [ "$SIJIL_OK" = 1 ]; then
        SIJIL_MSG="Sijil baru dipasang. Baki ${d1} hari."
        sijil_log "sijil diperbaharui, baki ${d1} hari"
    else
        d1=$(sijil_days)
        SIJIL_MSG="Gagal. Sijil lama dikekalkan (baki ${d1:-?} hari)."
        sijil_log "GAGAL perbaharui sijil: $(tail -n 2 "$SIJIL_LOG.acme" 2>/dev/null | tr '\n' ' ' | cut -c1-200)"
    fi
    [ "$SIJIL_OK" = 1 ]
}
sijil_cron_run() {
    sijil_run auto
    [ "$SIJIL_DID" = 1 ] || return 0
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 0
    if [ "$SIJIL_OK" = 1 ]; then
        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>SIJIL SSL DIPERBAHARUI</b>" "$(kn_esc "$SIJIL_MSG")" "Server : $(kn_esc "${domain:-$(hostname)}")" "Masa   : $(date '+%F %T')")"
    else
        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>SIJIL SSL GAGAL DIPERBAHARUI</b>" "$(kn_esc "$SIJIL_MSG")" "Semak domain (menu > 11 > 03) atau guna: certv2ray" "Server : $(kn_esc "${domain:-$(hostname)}")" "Masa   : $(date '+%F %T')")"
    fi
}

# --- masa ---
masa_remote() {   # epoch masa sebenar dari header Date; gagal = tiada output
    local u h d
    for u in https://www.cloudflare.com https://www.google.com; do
        h=$(curl -sI -m 6 "$u" 2>/dev/null | tr -d '\r' | awk -F': ' 'tolower($1)=="date" {print $2; exit}')
        [ -n "$h" ] || continue
        d=$(date -d "$h" +%s 2>/dev/null) || continue
        [ -n "$d" ] && { echo "$d"; return 0; }
    done
    return 1
}
masa_diff() {   # beza saat: VPS tolak masa sebenar
    local r; r=$(masa_remote) || return 1
    echo $(( $(date +%s) - r ))
}
MASA_DIFF=0
masa_fix() {   # 0 = akhirnya dalam lingkungan 5 saat
    local d r
    command -v chronyc >/dev/null 2>&1 && chronyc makestep >/dev/null 2>&1
    sleep "${MASA_WAIT:-3}"
    d=$(masa_diff) || return 1
    MASA_DIFF=$d; [ "${d#-}" -le 5 ] && return 0
    timedatectl set-ntp true >/dev/null 2>&1
    systemctl restart systemd-timesyncd >/dev/null 2>&1
    sleep "${MASA_WAIT:-3}"
    d=$(masa_diff) || return 1
    MASA_DIFF=$d; [ "${d#-}" -le 5 ] && return 0
    r=$(masa_remote) && date -u -s "@$r" >/dev/null 2>&1   # jalan terakhir: ikut header Date
    d=$(masa_diff) || return 1
    MASA_DIFF=$d; [ "${d#-}" -le 5 ]
}
masa_run() {   # cron: betulkan kalau tersasar lebih 30 saat. Telegram, dihadkan 1 kali sehari bila gagal.
    local d before t now
    d=$(masa_diff) || return 0
    [ "${d#-}" -le 30 ] && return 0
    before=$d
    [ -n "$CHATID" ] && [ -n "$KEY" ] || { masa_fix; return 0; }
    if masa_fix; then
        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>MASA VPS DIBETULKAN</b>" "Tersasar ${before} saat, kini ${MASA_DIFF} saat." "Server : $(kn_esc "${domain:-$(hostname)}")" "Masa   : $(date '+%F %T')")"
    else
        now=$(date +%s); t=0
        [ -f "$KDIR/masa.msg" ] && t=$(cat "$KDIR/masa.msg" 2>/dev/null); [[ "$t" =~ ^[0-9]+$ ]] || t=0
        if [ $(( now - t )) -ge 86400 ]; then
            echo "$now" > "$KDIR/masa.msg"
            kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>MASA VPS TERSASAR</b>" "Tersasar ${before} saat, gagal dibetulkan." "Mungkin jenis VPS tak benarkan tukar masa." "Server : $(kn_esc "${domain:-$(hostname)}")")"
        fi
    fi
}
sijil_on() {
    printf '%s\n' '20 3 * * * root /usr/bin/m-tools sijil >/dev/null 2>&1' '10 */6 * * * root /usr/bin/m-tools masa >/dev/null 2>&1' > "$SIJIL_CRON" 2>/dev/null && chmod 644 "$SIJIL_CRON"
}
sijil_off() { rm -f "$SIJIL_CRON"; }
t_sijil() {
    local p st d df yn
    while true; do
        [ -f "$SIJIL_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        [ -z "$domain" ] && domain="$(cat /etc/xray/domain 2>/dev/null)"
        clear; echo ""
        kn_top; kn_title "SIJIL & MASA"; kn_mid
        printf '%b│%b Semak masa sebenar...\n' "$COLOR1" "$NC"
        d=$(sijil_days); df=$(masa_diff)
        clear; echo ""
        kn_top; kn_title "SIJIL & MASA"; kn_mid
        kn_row "Domain" "${domain:--}"
        if [[ "$d" =~ ^-?[0-9]+$ ]]; then
            if [ "$d" -lt 0 ]; then kn_row "Sijil SSL" "TAMAT"
            elif [ "$d" -le 10 ]; then kn_row "Sijil SSL" "${d} hari lagi (hampir tamat)"
            else kn_row "Sijil SSL" "${d} hari lagi"; fi
        else kn_row "Sijil SSL" "tidak dapat disemak"; fi
        if [[ "$df" =~ ^-?[0-9]+$ ]]; then
            if [ "${df#-}" -le 30 ]; then kn_row "Masa VPS" "tepat (beza ${df#-} saat)"
            else kn_row "Masa VPS" "TERSASAR ${df#-} saat"; fi
        else kn_row "Masa VPS" "tak dapat semak (tiada internet?)"; fi
        printf '%b│%b Jaga auto: %b\n' "$COLOR1" "$NC" "$st"
        kn_mid
        printf '%b│%b Sijil disemak setiap hari, diperbaharui\n' "$COLOR1" "$NC"
        printf '%b│%b bila 10 hari atau kurang. Masa disemak\n' "$COLOR1" "$NC"
        printf '%b│%b setiap 6 jam. Hasil dihantar ke Telegram.\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "PERBAHARUI SIJIL SEKARANG"
        kn_item1 "02" "BETULKAN MASA SEKARANG"
        kn_item1 "03" "JAGA AUTO HIDUP / MATI"
        kn_item1 "04" "LOG SIJIL"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                echo " Servis web berhenti lebih kurang 30 saat."
                read -rp " Teruskan? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                echo " Sila tunggu..."
                if sijil_run force; then echo -e " ${GR}${SIJIL_MSG}${NC}"; else echo -e " ${RD}${SIJIL_MSG}${NC}"; fi
                kn_pause ;;
            2|02)
                echo " Sila tunggu..."
                if masa_fix; then echo -e " ${GR}Masa dibetulkan (beza ${MASA_DIFF#-} saat).${NC}"
                else echo -e " ${RD}Tak berjaya. VPS jenis OpenVZ/LXC biasanya tak boleh tukar masa.${NC}"; fi
                kn_pause ;;
            3|03)
                if [ -f "$SIJIL_CRON" ]; then sijil_off; echo -e " ${YL}Jaga auto dimatikan.${NC}"
                elif sijil_on; then echo -e " ${GR}Jaga auto dihidupkan.${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            4|04)
                clear; echo ""
                if [ -s "$SIJIL_LOG" ]; then tail -n 12 "$SIJIL_LOG"; else echo " Tiada rekod."; fi
                kn_pause ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- semak domain (UJI VPS 03) ----------
dns_a() {   # nama -> alamat A pertama (pandangan awam), kosong kalau tiada
    local r
    r=$(curl -s -m 6 -H 'accept: application/dns-json' "https://cloudflare-dns.com/dns-query?name=$1&type=A" 2>/dev/null | grep -o '"data":"[0-9.]*"' | head -1 | cut -d'"' -f4)
    [ -z "$r" ] && r=$(getent ahostsv4 "$1" 2>/dev/null | awk 'NR==1 {print $1}')
    echo "$r"
}
uji_domain() {
    local ip a sub sa cf names ok="" n cd d
    [ -z "$domain" ] && domain="$(cat /etc/xray/domain 2>/dev/null)"
    clear; echo ""
    kn_top; kn_title "SEMAK DOMAIN"; kn_mid
    if [ -z "$domain" ]; then
        printf '%b│%b Domain belum ditetapkan.\n' "$COLOR1" "$NC"
        kn_foot; kn_pause; return
    fi
    printf '%b│%b Sila tunggu...\n' "$COLOR1" "$NC"
    ip=$(curl -s4 -m 6 ipv4.icanhazip.com 2>/dev/null | tr -d '[:space:]')
    [ -z "$ip" ] && ip=$(curl -s4 -m 6 api.ipify.org 2>/dev/null | tr -d '[:space:]')
    a=$(dns_a "$domain")
    sub="uji-${RANDOM}.${domain}"; sa=$(dns_a "$sub")
    cf=0; curl -sI -m 6 "http://${domain}/" 2>/dev/null | tr -d '\r' | grep -qiE '^(server: cloudflare|cf-ray:)' && cf=1
    clear; echo ""
    kn_top; kn_title "SEMAK DOMAIN"; kn_mid
    kn_row "Domain" "$domain"
    kn_row "IP VPS" "${ip:-tak dapat semak}"
    kn_row "A record" "${a:-TIADA}"
    if [ -z "$a" ]; then printf '%b│%b %bDomain tak ada A record. Sambungan gagal.%b\n' "$COLOR1" "$NC" "$RD" "$NC"
    elif [ "$cf" = 1 ]; then printf '%b│%b %bCloudflare proxy (OK)%b\n' "$COLOR1" "$NC" "$GR" "$NC"
    elif [ -n "$ip" ] && [ "$a" = "$ip" ]; then printf '%b│%b %bTerus ke VPS ni (OK)%b\n' "$COLOR1" "$NC" "$GR" "$NC"
    elif [ -n "$ip" ]; then printf '%b│%b %bTAK PADAN: domain tak tunjuk ke VPS ni%b\n' "$COLOR1" "$NC" "$RD" "$NC"
    else printf '%b│%b %bIP VPS tak dapat disemak%b\n' "$COLOR1" "$NC" "$YL" "$NC"; fi
    kn_mid
    if [ -n "$sa" ]; then printf '%b│%b Wildcard  : %bOK (subdomain jalan)%b\n' "$COLOR1" "$NC" "$GR" "$NC"
    else printf '%b│%b Wildcard  : %bTIADA (subdomain bug-host tak jalan)%b\n' "$COLOR1" "$NC" "$RD" "$NC"; fi
    if [ -f "$SIJIL_CRT" ] && command -v openssl >/dev/null 2>&1; then
        names=$(openssl x509 -noout -text -in "$SIJIL_CRT" 2>/dev/null | grep -o 'DNS:[^, ]*' | sed 's/^DNS://')
        for n in $names; do
            if [ "$n" = "$domain" ]; then ok=1; fi
            case "$n" in '*.'*) cd="${n#\*.}"; [ "${domain#*.}" = "$cd" ] && ok=1 ;; esac
        done
        if [ -n "$ok" ]; then printf '%b│%b Sijil     : %bsah untuk domain ni%b\n' "$COLOR1" "$NC" "$GR" "$NC"
        else printf '%b│%b Sijil     : %bTAK sepadan dengan domain%b\n' "$COLOR1" "$NC" "$RD" "$NC"; fi
        d=$(sijil_days); [[ "$d" =~ ^-?[0-9]+$ ]] && printf '%b│%b Baki      : %s hari\n' "$COLOR1" "$NC" "$d"
    else
        printf '%b│%b Sijil     : tak dapat disemak\n' "$COLOR1" "$NC"
    fi
    kn_foot
    kn_pause
}

# ---------- mod cron ----------
if [ "$1" = "remind" ]; then
    remind_send
    exit 0
fi
if [ "$1" = "jaga" ]; then
    jaga_run
    exit 0
fi
if [ "$1" = "backup" ]; then
    bk_run
    exit $?
fi
if [ "$1" = "laporan" ]; then
    laporan_send
    exit 0
fi
if [ "$1" = "bersih" ]; then
    bersih_run
    if [ -n "$CHATID" ] && [ -n "$KEY" ] && [ "${BERSIH_FREED:-0}" -gt 0 ]; then
        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Bersih VPS</b>" "Dibebaskan : ${BERSIH_FREED} MB" "Ruang kosong : $(kn_esc "$BERSIH_FREE")" "Server : $(kn_esc "${domain:-$(hostname)}")")"
    fi
    exit 0
fi
if [ "$1" = "reboot" ]; then
    reboot_run
    exit 0
fi
if [ "$1" = "sijil" ]; then
    sijil_cron_run
    exit 0
fi
if [ "$1" = "masa" ]; then
    masa_run
    exit 0
fi
if [ "$1" = "loginalert" ]; then
    login_alert "$2"
    exit 0
fi

# ---------- menu ----------
while true; do
    [ -f "$CRON_FILE" ] && rs="${GR}ON${NC}" || rs="${RD}OFF${NC}"
    [ -f "$JAGA_CRON" ] && js="${GR}ON${NC}" || js="${RD}OFF${NC}"
    [ -f "$BK_CRON" ] && bs="${GR}ON${NC}" || bs="${RD}OFF${NC}"
    [ -f "$LOGIN_HOOK" ] && lgn="${GR}ON${NC}" || lgn="${RD}OFF${NC}"
    [ -f "$BERSIH_CRON" ] && cs="${GR}ON${NC}" || cs="${RD}OFF${NC}"
    [ -f "$LAPOR_CRON" ] && ps="${GR}ON${NC}" || ps="${RD}OFF${NC}"
    [ -f "$REBOOT_CRON" ] && rbs="${GR}ON${NC}" || rbs="${RD}OFF${NC}"
    [ -f "$SIJIL_CRON" ] && sjs="${GR}ON${NC}" || sjs="${RD}OFF${NC}"
    clear; echo ""
    kn_top; kn_title_r "TOOLS KANCIL"; kn_mid
    kn_item1 "01" "RINGKASAN AKAUN"
    kn_item1 "02" "CARI AKAUN"
    kn_item1 "03" "NOTA PELANGGAN"
    printf '%b│%b %b[%b04%b]%b PERINGATAN HARIAN %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$rs"
    kn_item1 "05" "KESIHATAN VPS"
    printf '%b│%b %b[%b06%b]%b PANTAU SERVIS %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$js"
    printf '%b│%b %b[%b07%b]%b BACKUP TELEGRAM %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$bs"
    kn_item1 "08" "PINDAH AKAUN"
    kn_item1 "09" "TAMBAH HARI SEMUA"
    printf '%b│%b %b[%b10%b]%b AMARAN LOGIN ROOT %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$lgn"
    kn_item1 "11" "UJI VPS (laju / laluan)"
    printf '%b│%b %b[%b12%b]%b BERSIH VPS %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$cs"
    printf '%b│%b %b[%b13%b]%b LAPORAN TELEGRAM %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$ps"
    printf '%b│%b %b[%b14%b]%b REBOOT AUTO %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$rbs"
    kn_item1 "15" "TRAFIK AKAUN (siapa guna banyak)"
    kn_item1 "16" "AKAUN DIKONGSI (banyak IP)"
    printf '%b│%b %b[%b17%b]%b SIJIL SSL & MASA %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$sjs"
    kn_item1 "00" "KEMBALI"
    kn_foot; echo ""
    echo -ne " ${WH}Pilih menu ${COLOR1}: ${WH}"
    read -r opt || break
    echo -ne "${NC}"
    case "$opt" in
        1|01) t_ringkasan ;;
        2|02) t_cari ;;
        3|03) t_nota ;;
        4|04) t_peringatan ;;
        5|05) t_kesihatan ;;
        6|06) t_jaga ;;
        7|07) t_backup ;;
        8|08) t_pindah ;;
        9|09) t_tambah ;;
        10) t_login ;;
        11) t_uji ;;
        12) t_bersih ;;
        13) t_laporan ;;
        14) t_reboot ;;
        15) t_trafik ;;
        16) t_kongsi ;;
        17) t_sijil ;;
        0|00|x|X) break ;;
    esac
done
clear
menu
