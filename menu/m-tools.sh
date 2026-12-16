#!/bin/bash
# m-tools - Tools tambahan (ringkasan, cari, nota, peringatan, kesihatan, pantau servis, backup, pindah akaun,
#           tambah hari semua, amaran login root, uji VPS, bersih VPS, laporan, reboot auto,
#           trafik akaun, akaun dikongsi, sijil & masa, kad baki pelanggan, tangguh akaun, jam senyap,
#           amaran kuota, buku jualan, akaun tidur, pulih akaun, doktor akaun, lagu kancil)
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
#   m-tools kad        -> jana semula kad baki pelanggan (untuk cron)
#   m-tools tangguh    -> sambung semula akaun ditangguh bila tarikhnya sampai (untuk cron)
#   m-tools senyap     -> rekod pengguna unik jam lepas (untuk cron)
#   m-tools kuota      -> hantar amaran kuota 80/95/100% ke Telegram (untuk cron)
#   m-tools tidur      -> rekod akaun yang masih digunakan (untuk cron)
#   m-tools arkib      -> simpan salinan akaun untuk dipulihkan (untuk cron)

THEME_DIR="/etc/phreakers/theme"
shopt -u patsub_replacement 2>/dev/null   # bash 5.2+: "&" dalam ${x//a/&b} jadi teks padanan dan merosakkan kn_esc (< dan >)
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
    if [ "$1" -gt 20000 ] 2>/dev/null; then printf 'ditangguh'; return; fi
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
bk_on()  { printf '%s\n' "$(senyap_when backup 3 30) * * * root /usr/bin/m-tools backup >/dev/null 2>&1" > "$BK_CRON" 2>/dev/null && chmod 644 "$BK_CRON"; }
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
        printf '%b│%b Waktu   : setiap hari %s\n' "$COLOR1" "$NC" "$(senyap_hm backup 3 30)"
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
                elif bk_on; then echo -e " ${GR}Backup harian dihidupkan ($(senyap_hm backup 3 30)).${NC}"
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
bersih_on()  { printf '%s\n' "$(senyap_when bersih 3 40) * * 0 root /usr/bin/m-tools bersih >/dev/null 2>&1" > "$BERSIH_CRON" 2>/dev/null && chmod 644 "$BERSIH_CRON"; }
bersih_off() { rm -f "$BERSIH_CRON"; }
t_bersih() {
    local p st yn
    while true; do
        [ -f "$BERSIH_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        clear; echo ""
        kn_top; kn_title "BERSIH VPS"; kn_mid
        kn_row "Disk" "$(df -h / 2>/dev/null | awk 'NR==2 {print $3"/"$2" ("$5")"}')"
        printf '%b│%b Jadual  : %b (Ahad %s)\n' "$COLOR1" "$NC" "$st" "$(senyap_hm bersih 3 40)"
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
                elif bersih_on; then echo -e " ${GR}Jadual dihidupkan (Ahad $(senyap_hm bersih 3 40)).${NC}"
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
    printf '%s\n' "$(senyap_when reboot 4 30) * * $1 root /usr/bin/m-tools reboot >/dev/null 2>&1" > "$REBOOT_CRON" 2>/dev/null && chmod 644 "$REBOOT_CRON"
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
        printf '%b│%b Jadual  : setiap %s %s\n' "$COLOR1" "$NC" "${HARI_NAMA[$d]}" "$(senyap_hm reboot 4 30)"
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
                elif reboot_on "$d"; then echo -e " ${GR}Reboot auto dihidupkan (${HARI_NAMA[$d]} $(senyap_hm reboot 4 30)).${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            2|02)
                echo " 0=Ahad 1=Isnin 2=Selasa 3=Rabu 4=Khamis 5=Jumaat 6=Sabtu"
                read -rp " Hari (0-6): " p
                if [[ "$p" =~ ^[0-6]$ ]] && reboot_on "$p"; then
                    echo -e " ${GR}Reboot auto hidup: setiap ${HARI_NAMA[$p]} $(senyap_hm reboot 4 30).${NC}"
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

# ======================================================================
# 18) KAD BAKI PELANGGAN  |  19) TANGGUH AKAUN  |  20) JAM SENYAP
# ======================================================================
KAD_DIR="/home/vps/public_html/baki"
KAD_SECRET="$KDIR/kad.secret"
KAD_HUBUNG="$KDIR/kad.hubung"
KAD_CRON="/etc/cron.d/kancil-kad"
KAD_PORT=81
TG_DIR="$KDIR/tangguh"
TG_LIST="$TG_DIR/list.tsv"
TG_FAR="2099-12-31"
TG_CRON="/etc/cron.d/kancil-tangguh"
SENYAP_F="$KDIR/senyap.hour"
SENYAP_LOG="$KDIR/senyap.log"
SENYAP_CRON="/etc/cron.d/kancil-senyap"

# ---- pembantu bersama ----
kn_urlenc() {   # teks -> peratus-kod (selamat untuk pautan)
    local s="$1" i c out="" LC_ALL=C
    for (( i=0; i<${#s}; i++ )); do
        c=${s:i:1}
        case "$c" in
            [A-Za-z0-9._~-]) out+="$c" ;;
            *) out+=$(printf '%%%02X' "'$c") ;;
        esac
    done
    printf '%s' "$out"
}
# cari nama (sebahagian pun boleh), pilih nombor. Hasil: KN_PJ (jenis) KN_PU (user) KN_PX (tarikh)
kn_pick() {
    local q res n i t u x
    read -rp " Nama (sebahagian pun boleh): " q
    q=$(echo "$q" | tr -cd 'A-Za-z0-9_.-')
    [ -z "$q" ] && return 1
    res=$(kn_rows | awk -F'|' -v q="$q" 'index(tolower($2),tolower(q))' | head -n 9)
    if [ -z "$res" ]; then echo -e " ${RD}Tiada padanan.${NC}"; return 1; fi
    n=$(printf '%s\n' "$res" | wc -l)
    if [ "$n" -gt 1 ]; then
        i=0
        while IFS='|' read -r t u x; do
            i=$((i+1)); printf ' %d) %-7s %-14.14s %s\n' "$i" "$t" "$u" "$x"
        done <<< "$res"
        read -rp " Pilih nombor: " i
        if ! [[ "$i" =~ ^[1-9]$ ]] || [ "$i" -gt "$n" ]; then echo -e " ${RD}Pilihan tak sah.${NC}"; return 1; fi
        res=$(printf '%s\n' "$res" | sed -n "${i}p")
    fi
    IFS='|' read -r KN_PJ KN_PU KN_PX <<< "$res"
    [ -n "$KN_PU" ]
}
# nombor telefon dari nota -> format antarabangsa (Malaysia 60..., Singapura 65..., Indonesia 62...)
kn_phone() {
    local n
    n=$(printf '%s' "$1" | grep -oE '\+?[0-9][0-9 -]{8,14}[0-9]' | head -n1 | tr -cd '0-9')
    [ -n "$n" ] || return 1
    case "$n" in
        60*) ;;
        0*) n="6$n" ;;
        1*) n="60$n" ;;
        6[25]*) ;;
        *) return 1 ;;
    esac
    [ "${#n}" -ge 10 ] && [ "${#n}" -le 14 ] && echo "$n"
}

# ---------- 18) KAD BAKI ----------
# Halaman statik tiap akaun di /home/vps/public_html/baki/<token>.html (dihidang nginx port 81).
# Pelanggan buka pautan sendiri: tarikh tamat, baki hari, kuota. Tiada UUID, kata laluan atau pautan akaun.
kad_secret() {
    if [ ! -s "$KAD_SECRET" ]; then
        mkdir -p "$KDIR" 2>/dev/null
        od -An -N16 -tx1 /dev/urandom 2>/dev/null | tr -d ' \n' > "$KAD_SECRET"
        chmod 600 "$KAD_SECRET" 2>/dev/null
    fi
    cat "$KAD_SECRET" 2>/dev/null
}
kad_token() { printf '%s' "${KAD_S:-$(kad_secret)}:$1:$2" | sha256sum | cut -c1-20; }
kad_host()  { echo "${domain:-$(hostname -I 2>/dev/null | awk '{print $1}')}"; }
kad_url()   { echo "http://$(kad_host):${KAD_PORT}/baki/$(kad_token "$1" "$2").html"; }
kad_wa()    { cat "$KAD_HUBUNG" 2>/dev/null | tr -cd '0-9' | cut -c1-15; }
kad_used() {   # JENIS USER -> bait digunakan (kosong kalau tiada rekod)
    local f b=""
    case "$1" in VMESS) f="/etc/limit/vmess/$2";; VLESS) f="/etc/limit/vless/$2";; TROJAN) f="/etc/limit/trojan/$2";; *) return 0;; esac
    [ -f "$f" ] && b=$(head -n1 "$f" | tr -cd '0-9')
    [ -n "$b" ] && echo "$b"
    return 0
}
kad_limit() {   # JENIS USER -> bait had (kosong = tanpa had)
    local f b=""
    case "$1" in VMESS) f="/etc/vmess/$2";; VLESS) f="/etc/vless/$2";; TROJAN) f="/etc/trojan/$2";; *) return 0;; esac
    [ -f "$f" ] && b=$(head -n1 "$f" | tr -cd '0-9')
    if [ -n "$b" ] && [ "${#b}" -le 15 ] && [ "$b" -gt 0 ] && [ "$b" -lt $((9999 * 1073741824)) ]; then echo "$b"; fi
    return 0
}
kad_page() {   # JENIS USER TARIKH_TAMAT  -> HTML di stdout
    local t="$1" u="$2" x="$3" d st cls big bigl tamat lim used pct qrow="" wa wabtn="" upd ue iplim paused=0 sisa notis nt
    ue=$(kn_esc "$u")
    if tg_has "$t" "$u"; then
        paused=1; sisa=$(tg_get "$t" "$u" 3); d=${sisa:-0}
        st="DITANGGUH"; cls="tg"; big="$d"; bigl="hari disimpan (sambung bila diaktifkan semula)"
        tamat="Ditangguhkan"
    else
        d=$(kn_days "$x")
        if [ "$d" -lt 0 ]; then st="TAMAT"; cls="bd"; big="0"; bigl="tamat $(( -d )) hari lalu"
        elif [ "$d" -eq 0 ]; then st="TAMAT HARI INI"; cls="wn"; big="0"; bigl="tamat hari ini"
        elif [ "$d" -le 3 ]; then st="HAMPIR TAMAT"; cls="wn"; big="$d"; bigl="hari lagi"
        else st="AKTIF"; cls="ok"; big="$d"; bigl="hari lagi"; fi
        tamat="$x"
    fi
    iplim=$(kn_iplim "$t" "$u")
    if [ "$t" = "SSH" ]; then
        qrow='<div class="r"><span>Kuota</span><span>Tiada had</span></div>'
    else
        lim=$(kad_limit "$t" "$u"); used=$(kad_used "$t" "$u")
        if [ -n "$lim" ]; then
            pct=$(awk -v a="${used:-0}" -v b="$lim" 'BEGIN{p=a*100/b; if(p>100)p=100; printf "%d", p}')
            qrow="<div class=\"r\"><span>Kuota</span><span>$(kn_size "${used:-0}") / $(kn_size "$lim")</span></div><div class=\"bar\"><i style=\"width:${pct}%\"></i></div>"
        elif [ -n "$used" ]; then
            qrow="<div class=\"r\"><span>Kuota</span><span>Tanpa had (guna $(kn_size "$used"))</span></div>"
        else
            qrow='<div class="r"><span>Kuota</span><span>Tanpa had</span></div>'
        fi
    fi
    wa=$(kad_wa)
    if [ -n "$wa" ]; then
        wabtn="<a class=\"w\" href=\"https://wa.me/${wa}?text=$(kn_urlenc "Salam, nak sambung akaun $t $u")\">Sambung / tanya di WhatsApp</a>"
    fi
    upd=$(date '+%Y-%m-%d %H:%M')
    notis=""
    nt=$(umum_get) && notis="<div class=\"nt\">$(kn_esc "$nt")</div>"
    cat <<EOF
<!DOCTYPE html>
<html lang="ms"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>Kad Akaun</title>
<style>
body{margin:0;background:#0f1420;color:#e8ecf4;font-family:system-ui,-apple-system,sans-serif;display:flex;justify-content:center;padding:16px}
.c{width:100%;max-width:420px;background:#171e2e;border-radius:16px;padding:20px;box-shadow:0 4px 24px #0006}
h1{font-size:13px;margin:0 0 4px;letter-spacing:.18em;color:#8fa3c8}
.u{font-size:22px;font-weight:700;word-break:break-all}
.b{display:inline-block;padding:3px 10px;border-radius:99px;font-size:12px;font-weight:700;margin:8px 0}
.ok{background:#12351f;color:#5be08a}.wn{background:#3a2e10;color:#ffc857}.bd{background:#3b1519;color:#ff6b78}.tg{background:#142a44;color:#6db8ff}
.n{font-size:56px;font-weight:800;line-height:1;margin:10px 0 0}
.l{color:#8fa3c8;font-size:13px;margin-bottom:12px}
.r{display:flex;justify-content:space-between;gap:12px;padding:10px 0;border-top:1px solid #243049;font-size:14px}
.bar{height:8px;background:#243049;border-radius:6px;overflow:hidden;margin-bottom:6px}.bar i{display:block;height:100%;background:#5b9dff}
.nt{background:#3a2e10;color:#ffc857;border-radius:10px;padding:10px 12px;font-size:13px;margin:0 0 12px}
a.w{display:block;text-align:center;background:#25d366;color:#062b14;font-weight:700;padding:12px;border-radius:12px;text-decoration:none;margin-top:14px}
.f{color:#5f6f8f;font-size:11px;text-align:center;margin-top:16px}
</style></head><body><div class="c">
<h1>KANCIL ECEM</h1>
${notis}
<div class="u">${ue}</div>
<span class="b ${cls}">${st}</span>
<div class="n">${big}</div><div class="l">${bigl}</div>
<div class="r"><span>Jenis</span><span>${t}</span></div>
<div class="r"><span>Tamat</span><span>${tamat}</span></div>
<div class="r"><span>Had peranti</span><span>${iplim}</span></div>
${qrow}
${wabtn}
<div class="f">Dikemaskini ${upd}<br>Developer by kancil ecem</div>
</div></body></html>
EOF
    return 0
}
kad_one() {   # JENIS USER TARIKH -> tulis satu kad
    local tok f
    mkdir -p "$KAD_DIR" 2>/dev/null || return 1
    tok=$(kad_token "$1" "$2"); f="$KAD_DIR/$tok.html"
    kad_page "$1" "$2" "$3" > "$f.tmp" && mv -f "$f.tmp" "$f" && chmod 644 "$f" 2>/dev/null
}
kad_gen() {   # tulis semua kad, buang kad akaun yang dah tiada. Jumlah di KAD_N
    local t u x tok keep f
    mkdir -p "$KAD_DIR" 2>/dev/null || return 1
    KAD_S=$(kad_secret)
    keep=$(mktemp) || return 1
    KAD_N=0
    # index.html kosong supaya nginx (autoindex on) tak senaraikan kad
    printf '%s\n' '<!DOCTYPE html><meta charset="utf-8"><meta name="robots" content="noindex"><title>Kancil Ecem</title>' > "$KAD_DIR/index.html"
    chmod 644 "$KAD_DIR/index.html" 2>/dev/null; chmod 755 "$KAD_DIR" 2>/dev/null
    echo "index.html" >> "$keep"
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || continue
        tok=$(kad_token "$t" "$u")
        kad_page "$t" "$u" "$x" > "$KAD_DIR/$tok.html.tmp" && mv -f "$KAD_DIR/$tok.html.tmp" "$KAD_DIR/$tok.html" && chmod 644 "$KAD_DIR/$tok.html" 2>/dev/null
        echo "$tok.html" >> "$keep"
        KAD_N=$((KAD_N+1))
    done < <(kn_rows)
    for f in "$KAD_DIR"/*.html "$KAD_DIR"/*.tmp; do
        [ -e "$f" ] || continue
        grep -qxF "${f##*/}" "$keep" || rm -f "$f"
    done
    rm -f "$keep"
    unset KAD_S
    return 0
}
kad_count() { ls -1 "$KAD_DIR"/*.html 2>/dev/null | grep -vc '/index\.html$'; }
kad_on()  { printf '%s\n' '*/30 * * * * root /usr/bin/m-tools kad >/dev/null 2>&1' > "$KAD_CRON" 2>/dev/null && chmod 644 "$KAD_CRON"; }
kad_off() { rm -f "$KAD_CRON"; }
kad_wa_list() {   # hantar senarai WhatsApp ingatan ke Telegram. 0 = dihantar, 1 = tiada akaun, 2 = tiada token
    local t u x d n ph url txt msg i=0 batch="" nophone="" cnt=0
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 2
    kad_secret >/dev/null
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        d=$(kn_days "$x")
        { [ "$d" -ge -3 ] && [ "$d" -le 3 ]; } || continue
        cnt=$((cnt+1))
        n=$(kn_nota "$u")
        ph=$(kn_phone "$n") || { nophone+="$u "; continue; }
        kad_one "$t" "$u" "$x"
        url=$(kad_url "$t" "$u")
        txt="Salam. Akaun $t $u $(kn_dtext "$d") (tarikh tamat $x). Semak baki di $url . Nak sambung? Balas mesej ni ya."
        batch+="$(printf '%s. <a href="https://wa.me/%s?text=%s">%s</a> (%s)' "$((i+1))" "$ph" "$(kn_urlenc "$txt")" "$(kn_esc "$u")" "$(kn_dtext "$d")")"$'\n'
        i=$((i+1))
        if [ $((i % 10)) -eq 0 ]; then
            kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>WA INGATAN</b> (tekan nama, WhatsApp terbuka siap mesej)" "━━━━━━━━━━━━━━━━" "$batch")"
            batch=""
        fi
    done < <(kn_rows)
    [ "$cnt" -eq 0 ] && return 1
    if [ -n "$batch" ] || [ -n "$nophone" ]; then
        msg=$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>WA INGATAN</b> (tekan nama, WhatsApp terbuka siap mesej)" "━━━━━━━━━━━━━━━━")
        [ -n "$batch" ] && msg+=$'\n'"$batch"
        [ -n "$nophone" ] && msg+=$'\n'"Tiada no. telefon dalam nota: $(kn_esc "$nophone")"
        kn_send "$msg"
    fi
    KAD_WA_N=$i; KAD_WA_NO=$(printf '%s' "$nophone" | wc -w)
    return 0
}
t_kad() {
    local p st n wa yn url code nt nd
    while true; do
        [ -f "$KAD_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        n=$(kad_count); wa=$(kad_wa)
        clear; echo ""
        kn_top; kn_title "KAD BAKI PELANGGAN"; kn_mid
        printf '%b│%b Auto    : %b (jana tiap 30 minit)\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Kad     : %s\n' "$COLOR1" "$NC" "${n:-0}"
        printf '%b│%b WhatsApp: %s\n' "$COLOR1" "$NC" "${wa:-belum ditetapkan}"
        printf '%b│%b Notis   : %s\n' "$COLOR1" "$NC" "$(umum_get >/dev/null && echo "ada (papar di semua kad)" || echo tiada)"
        printf '%b│%b Pelanggan buka pautan sendiri, tak payah tanya\n' "$COLOR1" "$NC"
        printf '%b│%b tamat / baki hari / kuota.\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP / MATI (jana auto)"
        kn_item1 "02" "PAUTAN SATU AKAUN"
        kn_item1 "03" "JANA SEKARANG"
        kn_item1 "04" "NO. WHATSAPP PENJUAL"
        kn_item1 "05" "WA INGATAN (hampir tamat > Telegram)"
        kn_item1 "06" "PADAM SEMUA KAD"
        kn_item1 "07" "TUKAR RAHSIA (pautan lama mati)"
        kn_item1 "08" "NOTIS UMUM (papar di semua kad)"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$KAD_CRON" ]; then kad_off; echo -e " ${YL}Jana auto dimatikan. Kad sedia ada kekal.${NC}"
                elif kad_on; then kad_gen; echo -e " ${GR}Dihidupkan. ${KAD_N:-0} kad dijana.${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            2|02)
                if ! kn_pick; then sleep 2; continue; fi
                kad_one "$KN_PJ" "$KN_PU" "$KN_PX" || { echo -e " ${RD}Gagal tulis kad (folder ${KAD_DIR}).${NC}"; sleep 2; continue; }
                url=$(kad_url "$KN_PJ" "$KN_PU")
                clear; echo ""
                kn_top; kn_title "PAUTAN PELANGGAN"; kn_mid
                kn_row "Jenis" "$KN_PJ"; kn_row "User" "$KN_PU"; kn_row "Tamat" "$KN_PX"
                kn_mid; kn_link "Salin pautan ni untuk pelanggan:" "$url"
                code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:${KAD_PORT}/baki/$(kad_token "$KN_PJ" "$KN_PU").html" 2>/dev/null)
                if [ "$code" = "200" ]; then printf '%b│%b %bPautan boleh dibuka (nginx OK)%b\n' "$COLOR1" "$NC" "$GR" "$NC"
                else printf '%b│%b %bUji pautan: kod %s. Semak nginx port %s%b\n' "$COLOR1" "$NC" "$YL" "${code:-tiada}" "$KAD_PORT" "$NC"; fi
                kn_foot
                if [ -n "$CHATID" ] && [ -n "$KEY" ]; then
                    read -rp " Hantar ke Telegram? (y/n): " yn
                    if [ "$yn" = y ] || [ "$yn" = Y ]; then
                        kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Kad baki</b> $(kn_esc "$KN_PJ") <code>$(kn_esc "$KN_PU")</code>" "$url")"
                        echo -e " ${GR}Dihantar.${NC}"; sleep 1
                    fi
                fi
                kn_pause ;;
            3|03)
                kad_gen && echo -e " ${GR}${KAD_N} kad dijana.${NC}" || echo -e " ${RD}Gagal. Folder ${KAD_DIR} tak boleh ditulis.${NC}"
                sleep 2 ;;
            4|04)
                echo " Nombor WhatsApp penjual (cth 60123456789). Pelanggan nampak butang"
                echo " 'Sambung / tanya di WhatsApp' di kad. Kosong = buang butang."
                read -rp " Nombor : " p
                if [ -z "$p" ]; then rm -f "$KAD_HUBUNG"; echo -e " ${YL}Butang dibuang.${NC}"
                else
                    p=$(kn_phone "$p") || { echo -e " ${RD}Nombor tak sah.${NC}"; sleep 2; continue; }
                    printf '%s\n' "$p" > "$KAD_HUBUNG"; echo -e " ${GR}Disimpan: $p${NC}"
                fi
                kad_gen >/dev/null 2>&1
                sleep 2 ;;
            5|05)
                kad_wa_list; case $? in
                    0) echo -e " ${GR}Dihantar: ${KAD_WA_N} pelanggan ada WhatsApp, ${KAD_WA_NO} tiada no. telefon dalam nota.${NC}" ;;
                    1) echo -e " ${YL}Tiada akaun tamat dalam 3 hari (atau dah tamat 3 hari lalu).${NC}" ;;
                    *) echo -e " ${RD}Token/ID Telegram belum ditetapkan (menu > 10 > 06).${NC}" ;;
                esac
                sleep 3 ;;
            6|06)
                read -rp " Padam semua kad dan matikan jana auto? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                kad_off; rm -rf "${KAD_DIR:?}"; echo -e " ${GR}Semua kad dipadam. Pautan lama tak berfungsi.${NC}"; sleep 2 ;;
            7|07)
                read -rp " Tukar rahsia? Semua pautan lama MATI, pelanggan perlu pautan baru. (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                rm -f "$KAD_SECRET"; kad_gen && echo -e " ${GR}Rahsia baru. ${KAD_N} kad dijana semula (pautan baru).${NC}"; sleep 2 ;;
            8|08)
                read -rp " Notis untuk semua pelanggan (kosong = padam notis): " nt
                nt=$(printf '%s' "$nt" | tr -d '\000-\037' | cut -c1-160)
                if [ -z "$nt" ]; then rm -f "$UMUM_F"; echo -e " ${YL}Notis dipadam.${NC}"
                else
                    read -rp " Papar berapa hari? (0 = sampai dipadam): " nd
                    [[ "$nd" =~ ^[0-9]{1,3}$ ]] || nd=0
                    if umum_set "$nt" "$nd"; then echo -e " ${GR}Notis disimpan.${NC}"; else echo -e " ${RD}Gagal simpan.${NC}"; fi
                fi
                [ "$(kad_count)" -gt 0 ] && kad_gen
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 19) TANGGUH AKAUN ----------
# Jeda akaun tanpa hilang baki hari. SSH: kunci kata laluan. Xray: kelayakan ditukar rawak, asal disimpan.
# Semasa jeda tarikh tamat jadi 2099-12-31 supaya tak dipadam xp.sh. Sambung semula: tamat = hari ini + baki.
tg_has() { [ -f "$TG_LIST" ] && awk -F'\t' -v t="$1" -v u="$2" '$1==t && $2==u {f=1} END{exit !f}' "$TG_LIST"; }
tg_get() { [ -f "$TG_LIST" ] && awk -F'\t' -v t="$1" -v u="$2" -v n="$3" '$1==t && $2==u {print $n; exit}' "$TG_LIST"; }
tg_count() { if [ -f "$TG_LIST" ]; then awk 'NF{n++} END{print n+0}' "$TG_LIST"; else echo 0; fi; }
tg_drop() {   # JENIS USER -> buang rekod
    local tmp
    [ -f "$TG_LIST" ] || return 0
    tmp=$(mktemp) || return 1
    awk -F'\t' -v t="$1" -v u="$2" '!($1==t && $2==u)' "$TG_LIST" > "$tmp"
    cat "$tmp" > "$TG_LIST"; rm -f "$tmp"
}
tg_clean() {   # buang rekod akaun yang dah dipadam
    local t u rest rows
    [ -f "$TG_LIST" ] || return 0
    rows=$(kn_rows)
    while IFS=$'\t' read -r t u rest; do
        [ -z "$u" ] && continue
        printf '%s\n' "$rows" | awk -F'|' -v t="$t" -v u="$u" '$1==t && $2==u {f=1} END{exit !f}' || { tg_drop "$t" "$u"; rm -f "$TG_DIR/cred/${t}_${u}"; }
    done < <(cat "$TG_LIST")
}
tg_pre() { case "$1" in VMESS) echo vm;; VLESS) echo vl;; TROJAN) echo tr;; *) return 1;; esac; }
# pulang: 0 ok | 1 penanda tak jumpa / gagal | 4 ujian xray gagal (config dipulihkan) | 5 xray tak hidup (dipulihkan)
tg_xray_swap() {   # MOD(pause|resume) JENIS USER TARIKH_BARU
    local mod="$1" t="$2" u="$3" nd="$4" pre cf tmp bk nc o
    pre=$(tg_pre "$t") || return 1
    mkdir -p "$TG_DIR/cred" "$TG_DIR/bak" 2>/dev/null || return 1
    cf="$TG_DIR/cred/${t}_${u}"
    tmp=$(mktemp) || return 1
    if [ "$mod" = pause ]; then
        nc=$(cat /proc/sys/kernel/random/uuid 2>/dev/null)
        [ -n "$nc" ] || { rm -f "$tmp"; return 1; }
        : > "$cf"
        awk -v pre="$pre" -v u="$u" -v nd="$nd" -v nc="$nc" -v cf="$cf" '
            flag != "" {
                print flag "\t" $0 >> cf
                s = $0
                if (match(s, /"id": "[^"]*"/)) { s = substr(s, 1, RSTART-1) "\"id\": \"" nc "\"" substr(s, RSTART+RLENGTH) }
                else if (match(s, /"password": "[^"]*"/)) { s = substr(s, 1, RSTART-1) "\"password\": \"" nc "\"" substr(s, RSTART+RLENGTH) }
                print s; flag = ""; next
            }
            ($1 == "#" pre || $1 == "#" pre "g") && $2 == u { flag = $1; $3 = nd; print; next }
            { print }
        ' "$XRAY_CFG" > "$tmp"
    else
        [ -s "$cf" ] || { rm -f "$tmp"; return 1; }
        awk -v pre="$pre" -v u="$u" -v nd="$nd" -v cf="$cf" '
            BEGIN { while ((getline l < cf) > 0) { i = index(l, "\t"); if (i > 0) orig[substr(l, 1, i-1)] = substr(l, i+1) } }
            flag != "" { if (flag in orig) print orig[flag]; else print $0; flag = ""; next }
            ($1 == "#" pre || $1 == "#" pre "g") && $2 == u { if ($1 in orig) flag = $1; $3 = nd; print; next }
            { print }
        ' "$XRAY_CFG" > "$tmp"
    fi
    if [ ! -s "$tmp" ] || { [ "$mod" = pause ] && [ ! -s "$cf" ]; }; then
        rm -f "$tmp"; [ "$mod" = pause ] && rm -f "$cf"; return 1
    fi
    bk="$TG_DIR/bak/config.$(date +%Y%m%d-%H%M%S).$$"
    cp -a "$XRAY_CFG" "$bk" || { rm -f "$tmp"; return 1; }
    cat "$tmp" > "$XRAY_CFG"; rm -f "$tmp"
    if ! bulk_xtest; then
        cat "$bk" > "$XRAY_CFG"; [ "$mod" = pause ] && rm -f "$cf"; return 4
    fi
    ls -1t "$TG_DIR/bak" 2>/dev/null | tail -n +6 | while read -r o; do rm -f "$TG_DIR/bak/$o"; done
    systemctl restart xray >/dev/null 2>&1
    sleep 1
    if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet xray 2>/dev/null; then
        cat "$bk" > "$XRAY_CFG"; systemctl restart xray >/dev/null 2>&1
        [ "$mod" = pause ] && rm -f "$cf"
        return 5
    fi
    return 0
}
# pulang: 0 ok | 1 gagal / tak jumpa | 2 baki kurang 1 hari atau dah tamat | 3 dah ditangguh | 4,5 xray gagal
tg_pause() {   # JENIS USER [TARIKH_SAMBUNG_AUTO]
    local t="$1" u="$2" auto="${3:--}" exp d ue rc
    [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    tg_has "$t" "$u" && return 3
    exp=$(kn_rows | awk -F'|' -v t="$t" -v u="$u" '$1==t && $2==u {print $3; exit}')
    kn_isdate "$exp" || return 1
    d=$(kn_days "$exp")
    [ "$d" -ge 1 ] 2>/dev/null || return 2
    ue=${u//./\\.}
    case "$t" in
        SSH)
            id "$u" >/dev/null 2>&1 || return 1
            [ "$(id -u "$u" 2>/dev/null)" -gt 0 ] 2>/dev/null || return 1
            usermod -L "$u" 2>/dev/null || return 1
            usermod -e "$TG_FAR" "$u" 2>/dev/null
            sed -i -E "s/^(### ${ue}) ${exp}( |\$)/\1 ${TG_FAR}\2/" "$SSH_LIST"
            pkill -KILL -u "$u" 2>/dev/null
            ;;
        VMESS|VLESS|TROJAN)
            tg_xray_swap pause "$t" "$u" "$TG_FAR"; rc=$?
            [ "$rc" -eq 0 ] || return "$rc"
            ;;
        *) return 1 ;;
    esac
    mkdir -p "$TG_DIR" 2>/dev/null
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$t" "$u" "$d" "$exp" "$(date +%F)" "$auto" >> "$TG_LIST"
    return 0
}
# pulang: 0 ok (TG_NEW = tarikh tamat baru) | 1 gagal / tak jumpa | 4,5 xray gagal
tg_resume() {   # JENIS USER
    local t="$1" u="$2" d nd ue rc
    tg_has "$t" "$u" || return 1
    d=$(tg_get "$t" "$u" 3); [[ "$d" =~ ^[0-9]+$ ]] || d=1
    nd=$(date -d "+${d} days" +%F)
    ue=${u//./\\.}
    case "$t" in
        SSH)
            id "$u" >/dev/null 2>&1 || return 1
            usermod -U "$u" 2>/dev/null || return 1
            usermod -e "$nd" "$u" 2>/dev/null
            sed -i -E "s/^(### ${ue}) ${TG_FAR}( |\$)/\1 ${nd}\2/" "$SSH_LIST"
            ;;
        VMESS|VLESS|TROJAN)
            tg_xray_swap resume "$t" "$u" "$nd"; rc=$?
            [ "$rc" -eq 0 ] || return "$rc"
            rm -f "$TG_DIR/cred/${t}_${u}"
            ;;
        *) return 1 ;;
    esac
    tg_drop "$t" "$u"
    TG_NEW="$nd"
    return 0
}
tg_msg() {   # kod pulangan -> teks
    case "$1" in
        0) echo "Berjaya." ;;
        2) echo "Baki kurang 1 hari atau dah tamat, tak perlu tangguh." ;;
        3) echo "Akaun tu dah ditangguh." ;;
        4) echo "Ujian config Xray gagal. Config dipulihkan, tiada perubahan." ;;
        5) echo "Xray tak hidup selepas ubah. Config dipulihkan." ;;
        *) echo "Gagal (akaun tak jumpa atau tak boleh diubah)." ;;
    esac
}
tg_auto() {   # cron: sambung semula akaun yang tarikh sambung auto dah sampai
    local t u d x tg auto today
    export PATH="$PATH:/usr/local/sbin:/usr/local/bin:/usr/sbin:/sbin"
    tg_clean
    [ -f "$TG_LIST" ] || return 0
    today=$(date +%F)
    while IFS=$'\t' read -r t u d x tg auto; do
        [ -z "$u" ] && continue
        kn_isdate "$auto" || continue
        [[ "$auto" > "$today" ]] && continue
        if tg_resume "$t" "$u"; then
            [ -n "$CHATID" ] && [ -n "$KEY" ] && kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Akaun disambung semula (auto)</b>" "━━━━━━━━━━━━━━━━" "User     : <code>$(kn_esc "$u")</code> ($t)" "Tamat    : $TG_NEW" "Baki     : ${d} hari")"
        fi
    done < <(cat "$TG_LIST")
}
tg_cron_on() { printf '%s\n' 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' '5 0 * * * root /usr/bin/m-tools tangguh >/dev/null 2>&1' > "$TG_CRON" 2>/dev/null && chmod 644 "$TG_CRON"; }
t_tangguh() {
    local p n i t u d x tg auto yn rc lst
    while true; do
        tg_clean
        n=$(tg_count)
        clear; echo ""
        kn_top; kn_title "TANGGUH AKAUN"; kn_mid
        printf '%b│%b Ditangguh : %s akaun\n' "$COLOR1" "$NC" "$n"
        printf '%b│%b Akaun dijeda, baki hari disimpan. Bila\n' "$COLOR1" "$NC"
        printf '%b│%b disambung, tamat = hari ini + baki.\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "TANGGUH SATU AKAUN"
        kn_item1 "02" "SAMBUNG SEMULA"
        kn_item1 "03" "SENARAI DITANGGUH"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if ! kn_pick; then sleep 2; continue; fi
                d=$(kn_days "$KN_PX")
                if tg_has "$KN_PJ" "$KN_PU"; then echo -e " ${YL}Akaun tu dah ditangguh.${NC}"; sleep 2; continue; fi
                if [ "$d" -lt 1 ] 2>/dev/null; then echo -e " ${RD}Baki kurang 1 hari atau dah tamat.${NC}"; sleep 2; continue; fi
                echo " $KN_PJ $KN_PU : tamat $KN_PX (baki $d hari)"
                read -rp " Sambung auto pada tarikh (YYYY-MM-DD, kosong = manual): " auto
                if [ -n "$auto" ]; then
                    if ! kn_isdate "$auto" || [[ ! "$auto" > "$(date +%F)" ]]; then echo -e " ${RD}Tarikh tak sah atau bukan masa depan.${NC}"; sleep 2; continue; fi
                fi
                read -rp " Tangguh $KN_PU sekarang? Sambungan pelanggan putus. (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                tg_pause "$KN_PJ" "$KN_PU" "${auto:--}"; rc=$?
                if [ "$rc" -eq 0 ]; then
                    [ -n "$auto" ] && tg_cron_on
                    echo -e " ${GR}Ditangguh. Baki $d hari disimpan.${NC}"
                    [ -n "$auto" ] && echo -e " Sambung auto : $auto (semak setiap tengah malam)"
                    [ -n "$CHATID" ] && [ -n "$KEY" ] && kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Akaun ditangguh</b>" "━━━━━━━━━━━━━━━━" "User  : <code>$(kn_esc "$KN_PU")</code> ($KN_PJ)" "Baki  : $d hari disimpan" "Auto  : $(kn_esc "${auto:-manual}")")"
                else echo -e " ${RD}$(tg_msg "$rc")${NC}"; fi
                sleep 3 ;;
            2|02)
                n=$(tg_count)
                if [ "$n" -eq 0 ]; then echo -e " ${YL}Tiada akaun ditangguh.${NC}"; sleep 2; continue; fi
                i=0
                while IFS=$'\t' read -r t u d x tg auto; do
                    [ -z "$u" ] && continue
                    i=$((i+1)); printf ' %d) %-7s %-14.14s baki %s hari\n' "$i" "$t" "$u" "$d"
                done < <(cat "$TG_LIST")
                read -rp " Pilih nombor: " i
                if ! [[ "$i" =~ ^[1-9][0-9]*$ ]] || [ "$i" -gt "$n" ]; then echo -e " ${RD}Pilihan tak sah.${NC}"; sleep 2; continue; fi
                IFS=$'\t' read -r t u d x tg auto <<< "$(sed -n "${i}p" "$TG_LIST")"
                tg_resume "$t" "$u"; rc=$?
                if [ "$rc" -eq 0 ]; then
                    echo -e " ${GR}Disambung. Tamat baru: $TG_NEW (baki $d hari).${NC}"
                    [ -n "$CHATID" ] && [ -n "$KEY" ] && kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Akaun disambung semula</b>" "━━━━━━━━━━━━━━━━" "User   : <code>$(kn_esc "$u")</code> ($t)" "Tamat  : $TG_NEW")"
                else echo -e " ${RD}$(tg_msg "$rc")${NC}"; fi
                sleep 3 ;;
            3|03)
                clear; echo ""
                kn_top; kn_title "SENARAI DITANGGUH"; kn_mid
                if [ "$(tg_count)" -eq 0 ]; then printf '%b│%b Tiada\n' "$COLOR1" "$NC"; else
                    while IFS=$'\t' read -r t u d x tg auto; do
                        [ -z "$u" ] && continue
                        printf '%b│%b %-6s %-12.12s baki %s hari\n' "$COLOR1" "$NC" "$t" "$u" "$d"
                        printf '%b│%b   %bsejak %s, auto: %s%b\n' "$COLOR1" "$NC" "$COLOR1" "$tg" "$auto" "$NC"
                    done < <(cat "$TG_LIST")
                fi
                kn_foot; kn_pause ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 20) JAM SENYAP ----------
# Peta pengguna unik mengikut jam (dari log akses Xray, atau rekod jam-demi-jam kalau dihidupkan),
# cari jam paling lengang, alih jadual backup / bersih / reboot ke jam tu supaya pelanggan tak terganggu.
senyap_h() {   # jam pilihan (0-23) atau kosong
    local h
    h=$(head -n1 "$SENYAP_F" 2>/dev/null | tr -cd '0-9')
    if [ -n "$h" ] && [ "${#h}" -le 2 ] && [ "$((10#$h))" -le 23 ]; then echo $((10#$h)); fi
}
senyap_when() {   # JENIS JAM_ASAL MINIT_ASAL -> "MINIT JAM" (cron)
    local h
    h=$(senyap_h)
    if [ -n "$h" ]; then
        case "$1" in backup) echo "10 $h" ;; bersih) echo "25 $h" ;; reboot) echo "40 $h" ;; *) echo "$3 $2" ;; esac
    else
        echo "$3 $2"
    fi
}
senyap_hm() {   # JENIS JAM_ASAL MINIT_ASAL -> HH:MM
    local w
    w=$(senyap_when "$1" "$2" "$3")
    printf '%02d:%02d' "$((10#${w#* }))" "$((10#${w% *}))"
}
senyap_rekod() {   # cron tiap jam: simpan bilangan pengguna unik jam lepas
    local key stamp n tmp
    [ -f "$XLOG" ] || return 0
    key=$(date -d '1 hour ago' '+%Y/%m/%d %H')
    stamp=$(date -d '1 hour ago' '+%Y-%m-%d %H')
    mkdir -p "$KDIR" 2>/dev/null
    grep -q "^$stamp " "$SENYAP_LOG" 2>/dev/null && return 0
    n=$(tail -n 200000 "$XLOG" 2>/dev/null | awk -v key="$key" '
        / accepted / && /email: / { if (substr($0, 1, 13) != key) next; u = $0; sub(/.*email: /, "", u); sub(/[ \t].*$/, "", u); if (u != "") s[u] = 1 }
        END { n = 0; for (k in s) n++; print n }')
    printf '%s %s\n' "$stamp" "${n:-0}" >> "$SENYAP_LOG"
    tmp=$(mktemp) && tail -n 720 "$SENYAP_LOG" > "$tmp" && cat "$tmp" > "$SENYAP_LOG"; rm -f "$tmp"
}
# Isi SEN_AVG[0..23] (purata, 1 perpuluhan), SEN_SRC (rekod|log|tiada), SEN_N (bilangan sampel), SEN_OK (1 = cukup data), SEN_BEST (jam)
senyap_stat() {
    local h line lines full best bestv bd v dist o
    SEN_SRC="tiada"; SEN_N=0; SEN_OK=0; SEN_BEST=""
    for h in $(seq 0 23); do SEN_AVG[$h]="0.0"; done
    lines=$(awk 'NF>=3' "$SENYAP_LOG" 2>/dev/null | wc -l)
    lines=${lines:-0}
    if [ "$lines" -ge 48 ]; then
        SEN_SRC="rekod"; SEN_N=$lines; SEN_OK=1
    elif [ -s "$XLOG" ]; then
        local out
        out=$(tail -n 200000 "$XLOG" 2>/dev/null | awk '
            function dn(y, m, d,   era, yoe, doy, doe) {
                if (m <= 2) y--
                era = int(y / 400); yoe = y - era * 400
                doy = int((153 * (m > 2 ? m - 3 : m + 9) + 2) / 5) + d - 1
                doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
                return era * 146097 + doe - 719468
            }
            / accepted / && /email: / {
                u = $0; sub(/.*email: /, "", u); sub(/[ \t].*$/, "", u); if (u == "") next
                if (split($1, p, "/") != 3) next
                s = dn(p[1] + 0, p[2] + 0, p[3] + 0) * 24 + substr($2, 1, 2) + 0
                k = s SUBSEP u
                if (!(k in seen)) { seen[k] = 1; c[s]++ }
                if (mn == "" || s < mn) mn = s
                if (mx == "" || s > mx) mx = s
            }
            END {
                if (mn == "") exit
                lo = mn + 1; hi = mx - 1; full = hi - lo + 1
                if (full < 0) full = 0
                if (hi < lo) { lo = mn; hi = mx }
                print "S|" full
                for (s = lo; s <= hi; s++) { hh = s % 24; tot[hh] += c[s]; cnt[hh]++ }
                for (h = 0; h < 24; h++) printf "H|%d|%.1f\n", h, (cnt[h] ? tot[h] / cnt[h] : 0)
            }')
        if [ -n "$out" ]; then
            SEN_SRC="log"
            line=$(printf '%s\n' "$out" | grep '^S|' | head -n1)
            IFS='|' read -r o full <<< "$line"
            full=${full:-0}
            SEN_N=$(( full / 24 ))
            while IFS='|' read -r o h v; do SEN_AVG[$h]="$v"; done < <(printf '%s\n' "$out" | grep '^H|')
            [ "$full" -ge 24 ] && SEN_OK=1
        fi
    fi
    if [ "$SEN_SRC" = "tiada" ] && [ "$lines" -ge 1 ]; then SEN_SRC="rekod"; SEN_N=$lines; fi
    if [ "$SEN_SRC" = "rekod" ]; then
        while IFS='|' read -r h v; do SEN_AVG[$((10#$h))]="$v"; done < <(awk '{ h = $2 + 0; s[h] += $3; c[h]++ } END { for (h = 0; h < 24; h++) printf "%d|%.1f\n", h, (c[h] ? s[h] / c[h] : 0) }' "$SENYAP_LOG")
    fi
    if [ "$SEN_SRC" != "tiada" ]; then
        bestv=999999; best=""; bd=99
        for h in $(seq 0 23); do
            v=${SEN_AVG[$h]/./}; v=$((10#${v:-0}))
            dist=$(( h > 4 ? h - 4 : 4 - h )); [ "$dist" -gt 12 ] && dist=$((24 - dist))
            if [ "$v" -lt "$bestv" ] || { [ "$v" -eq "$bestv" ] && [ "$dist" -lt "$bd" ]; }; then bestv=$v; best=$h; bd=$dist; fi
        done
        SEN_BEST=$best
    fi
}
senyap_apply() {   # JAM -> tulis tetapan dan alih jadual yang sedang hidup
    local h="$1" pair f k m
    [[ "$h" =~ ^([01]?[0-9]|2[0-3])$ ]] || return 1
    h=$((10#$h))
    mkdir -p "$KDIR" 2>/dev/null
    printf '%s\n' "$h" > "$SENYAP_F" || return 1
    for pair in "$BK_CRON:backup" "$BERSIH_CRON:bersih" "$REBOOT_CRON:reboot"; do
        f=${pair%%:*}; k=${pair##*:}
        [ -f "$f" ] || continue
        m=$(senyap_when "$k" 0 0); m=${m% *}
        sed -i -E "s/^[0-9]+ [0-9]+ /${m} ${h} /" "$f"
    done
    return 0
}
senyap_reset() {   # balik ke jadual asal
    rm -f "$SENYAP_F"
    [ -f "$BK_CRON" ] && sed -i -E 's/^[0-9]+ [0-9]+ /30 3 /' "$BK_CRON"
    [ -f "$BERSIH_CRON" ] && sed -i -E 's/^[0-9]+ [0-9]+ /40 3 /' "$BERSIH_CRON"
    [ -f "$REBOOT_CRON" ] && sed -i -E 's/^[0-9]+ [0-9]+ /30 4 /' "$REBOOT_CRON"
    return 0
}
senyap_on()  { printf '%s\n' '3 * * * * root /usr/bin/m-tools senyap >/dev/null 2>&1' > "$SENYAP_CRON" 2>/dev/null && chmod 644 "$SENYAP_CRON"; }
senyap_off() { rm -f "$SENYAP_CRON"; }
t_senyap() {
    local p st h v mx n j bar mark cur
    while true; do
        senyap_stat
        [ -f "$SENYAP_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        cur=$(senyap_h)
        mx=0
        for h in $(seq 0 23); do v=${SEN_AVG[$h]/./}; v=$((10#${v:-0})); [ "$v" -gt "$mx" ] && mx=$v; done
        clear; echo ""
        kn_top; kn_title "JAM SENYAP"; kn_mid
        case "$SEN_SRC" in
            rekod) printf '%b│%b Sumber : rekod %s jam\n' "$COLOR1" "$NC" "$SEN_N" ;;
            log)   printf '%b│%b Sumber : log Xray (%s hari)\n' "$COLOR1" "$NC" "$SEN_N" ;;
            *)     printf '%b│%b Sumber : belum ada data\n' "$COLOR1" "$NC" ;;
        esac
        printf '%b│%b Rekod   : %b (simpan tiap jam)\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Pengguna unik purata ikut jam (waktu VPS)\n' "$COLOR1" "$NC"
        kn_mid
        if [ "$SEN_SRC" = "tiada" ]; then
            printf '%b│%b Tiada log akses Xray. Hidupkan REKOD dan\n' "$COLOR1" "$NC"
            printf '%b│%b cuba lagi esok.\n' "$COLOR1" "$NC"
        else
            for h in $(seq 0 23); do
                v=${SEN_AVG[$h]/./}; v=$((10#${v:-0}))
                n=0; [ "$mx" -gt 0 ] && n=$(( v * 16 / mx )); [ "$v" -gt 0 ] && [ "$n" -eq 0 ] && n=1
                bar=""; for (( j=0; j<n; j++ )); do bar+="█"; done
                mark=""
                [ "$SEN_OK" = 1 ] && [ "$h" = "$SEN_BEST" ] && mark=" ${GR}< senyap${NC}"
                [ "$v" -eq "$mx" ] && [ "$mx" -gt 0 ] && mark=" ${RD}< sibuk${NC}"
                printf '%b│%b %02d %-16s %5s%b\n' "$COLOR1" "$NC" "$h" "$bar" "${SEN_AVG[$h]}" "$mark"
            done
        fi
        kn_mid
        if [ "$SEN_OK" = 1 ]; then printf '%b│%b Jam senyap cadangan : %b%02d:00%b\n' "$COLOR1" "$NC" "$GR" "$SEN_BEST" "$NC"
        elif [ "$SEN_SRC" != "tiada" ]; then printf '%b│%b %bData belum cukup (perlu 24 jam log atau 48 jam rekod)%b\n' "$COLOR1" "$NC" "$YL" "$NC"; fi
        if [ -n "$cur" ]; then printf '%b│%b Jadual dipakai     : %02d:xx\n' "$COLOR1" "$NC" "$cur"
        else printf '%b│%b Jadual dipakai     : asal (03:30 / 03:40 / 04:30)\n' "$COLOR1" "$NC"; fi
        kn_mid
        kn_item1 "01" "PAKAI JAM SENYAP (backup, bersih, reboot)"
        kn_item1 "02" "TETAP JAM SENDIRI (0-23)"
        kn_item1 "03" "REKOD JAM HIDUP / MATI"
        kn_item1 "04" "BALIK KE JADUAL ASAL"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ "$SEN_OK" != 1 ]; then echo -e " ${YL}Data belum cukup. Guna menu 02 kalau nak tetapkan sendiri.${NC}"; sleep 3; continue; fi
                senyap_apply "$SEN_BEST" && echo -e " ${GR}Siap. Backup, bersih dan reboot (yang hidup) dialih ke jam $(printf '%02d' "$SEN_BEST").${NC}"
                sleep 3 ;;
            2|02)
                read -rp " Jam (0-23): " p
                if [[ "$p" =~ ^([01]?[0-9]|2[0-3])$ ]] && senyap_apply "$p"; then echo -e " ${GR}Jadual dialih ke jam $(printf '%02d' "$((10#$p))").${NC}"
                else echo -e " ${RD}Nombor tak sah.${NC}"; fi
                sleep 2 ;;
            3|03)
                if [ -f "$SENYAP_CRON" ]; then senyap_off; echo -e " ${YL}Rekod dimatikan.${NC}"
                elif senyap_on; then echo -e " ${GR}Rekod dihidupkan (tiap jam).${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            4|04) senyap_reset; echo -e " ${GR}Dikembalikan ke jadual asal.${NC}"; sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 21) AMARAN KUOTA ----------
# Semak akaun Xray yang berhad kuota. Hantar ke Telegram bila capai 80%, 95% dan 100% (sekali setiap tahap).
# Ada pautan WhatsApp siap mesej kalau nota pelanggan ada no. telefon.
KUOTA_STATE="$KDIR/kuota.state"
KUOTA_CRON="/etc/cron.d/kancil-kuota"
kuota_level() { local p="${1:-0}"; if [ "$p" -ge 100 ]; then echo 100; elif [ "$p" -ge 95 ]; then echo 95; elif [ "$p" -ge 80 ]; then echo 80; else echo 0; fi; }
kuota_scan() {   # JENIS|user|guna|had|peratus|tamat  (akaun Xray berhad sahaja, yang tak ditangguh)
    local t u x lim used pct
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        [ "$t" = SSH ] && continue
        tg_has "$t" "$u" && continue
        lim=$(kad_limit "$t" "$u"); [ -n "$lim" ] || continue
        used=$(kad_used "$t" "$u"); used=${used:-0}
        pct=$(awk -v a="$used" -v b="$lim" 'BEGIN{printf "%d", a*100/b}')
        printf '%s|%s|%s|%s|%s|%s\n' "$t" "$u" "$used" "$lim" "$pct" "$x"
    done < <(kn_rows)
}
# pulang: 0 = hantar amaran | 1 = tiada amaran baru | 2 = tiada token Telegram. Bilangan amaran di KUOTA_N
kuota_run() {
    local t u used lim pct x lv last tmp i=0 batch="" nm ph tag txt url="" line
    KUOTA_N=0
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 2
    mkdir -p "$KDIR" 2>/dev/null
    tmp=$(mktemp) || return 1
    [ -f "$KAD_CRON" ] && kad_secret >/dev/null
    while IFS='|' read -r t u used lim pct x; do
        lv=$(kuota_level "$pct")
        last=$(awk -F'\t' -v t="$t" -v u="$u" '$1==t && $2==u {print $3; exit}' "$KUOTA_STATE" 2>/dev/null)
        last=${last:-0}
        printf '%s\t%s\t%s\n' "$t" "$u" "$lv" >> "$tmp"
        [ "$lv" -gt "$last" ] || continue
        i=$((i+1))
        if [ "$lv" -ge 100 ]; then tag="HABIS"; else tag="${lv}%"; fi
        nm=$(kn_nota "$u"); ph=$(kn_phone "$nm") || ph=""
        line=$(printf '%s. <code>%s</code> %s %s (%s / %s) tamat %s' "$i" "$(kn_esc "$u")" "$t" "$tag" "$(kn_size "$used")" "$(kn_size "$lim")" "$x")
        if [ -n "$ph" ]; then
            url=""
            if [ -f "$KAD_CRON" ]; then kad_one "$t" "$u" "$x" && url=" Semak baki di $(kad_url "$t" "$u") ."; fi
            if [ "$lv" -ge 100 ]; then txt="Salam. Kuota akaun $t $u dah habis ($(kn_size "$used") / $(kn_size "$lim")).${url} Nak tambah kuota? Balas mesej ni ya."
            else txt="Salam. Kuota akaun $t $u dah ${lv}% ($(kn_size "$used") / $(kn_size "$lim")).${url} Nak tambah kuota? Balas mesej ni ya."; fi
            line+=$(printf ' <a href="https://wa.me/%s?text=%s">WA</a>' "$ph" "$(kn_urlenc "$txt")")
        fi
        batch+="$line"$'\n'
        if [ $((i % 10)) -eq 0 ]; then
            kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>AMARAN KUOTA</b> (tekan WA, mesej siap tersedia)" "━━━━━━━━━━━━━━━━" "$batch")"
            batch=""
        fi
    done < <(kuota_scan)
    cat "$tmp" > "$KUOTA_STATE"; rm -f "$tmp"
    KUOTA_N=$i
    [ "$i" -gt 0 ] || return 1
    [ -n "$batch" ] && kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>AMARAN KUOTA</b> (tekan WA, mesej siap tersedia)" "━━━━━━━━━━━━━━━━" "$batch")"
    return 0
}
kuota_on()  { printf '%s\n' 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' '*/30 * * * * root /usr/bin/m-tools kuota >/dev/null 2>&1' > "$KUOTA_CRON" 2>/dev/null && chmod 644 "$KUOTA_CRON"; }
kuota_off() { rm -f "$KUOTA_CRON"; }
t_kuota() {
    local p st n t u used lim pct x bar j nb rc
    while true; do
        [ -f "$KUOTA_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        n=$(kuota_scan | awk -F'|' '$5+0>=80' | wc -l)
        clear; echo ""
        kn_top; kn_title "AMARAN KUOTA"; kn_mid
        printf '%b│%b Auto  : %b (semak tiap 30 minit)\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Tahap : 80%%, 95%%, 100%% (sekali setiap tahap)\n' "$COLOR1" "$NC"
        printf '%b│%b Hampir habis sekarang : %s akaun\n' "$COLOR1" "$NC" "$n"
        kn_mid
        kn_item1 "01" "HIDUP / MATI (amaran auto)"
        kn_item1 "02" "SEMAK & HANTAR SEKARANG"
        kn_item1 "03" "SENARAI HAMPIR HABIS (80% ke atas)"
        kn_item1 "04" "KOSONGKAN INGATAN (hantar semula)"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$KUOTA_CRON" ]; then kuota_off; echo -e " ${YL}Amaran auto dimatikan.${NC}"
                elif kuota_on; then echo -e " ${GR}Amaran auto dihidupkan (tiap 30 minit).${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            2|02)
                kuota_run; rc=$?
                case $rc in
                    0) echo -e " ${GR}Dihantar: ${KUOTA_N} amaran baru ke Telegram.${NC}" ;;
                    1) echo -e " ${YL}Tiada amaran baru (semua tahap dah dihantar).${NC}" ;;
                    *) echo -e " ${RD}Telegram belum disetkan (/etc/per/id dan /etc/per/token).${NC}" ;;
                esac
                sleep 3 ;;
            3|03)
                clear; echo ""
                kn_top; kn_title "HAMPIR HABIS"; kn_mid
                if [ "$n" -eq 0 ]; then printf '%b│%b Tiada akaun 80%% ke atas\n' "$COLOR1" "$NC"; else
                    while IFS='|' read -r t u used lim pct x; do
                        nb=$(( pct > 100 ? 10 : pct / 10 )); bar=""
                        for (( j=0; j<nb; j++ )); do bar+="█"; done
                        printf '%b│%b %-6s %-12.12s %3s%%\n' "$COLOR1" "$NC" "$t" "$u" "$pct"
                        printf '%b│%b   %-10s %s / %s\n' "$COLOR1" "$NC" "$bar" "$(kn_size "$used")" "$(kn_size "$lim")"
                    done < <(kuota_scan | awk -F'|' '$5+0>=80' | sort -t'|' -k5,5nr)
                fi
                kn_bot; kn_pause ;;
            4|04)
                rm -f "$KUOTA_STATE"; echo -e " ${GR}Ingatan dikosongkan. Amaran dihantar semula pada semakan seterusnya.${NC}"; sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 22) BUKU JUALAN ----------
# Catat jualan/sambung (RM), ringkasan bulanan, pelanggan terbaik. Data: /etc/kancil/jualan.tsv
# Lajur: tarikh, jenis, user, RM, catatan
JUAL_F="$KDIR/jualan.tsv"
jual_add() {   # TARIKH JENIS USER RM CATATAN
    local d="$1" t="$2" u="$3" hg="$4" nt="$5"
    kn_isdate "$d" || return 1
    [[ "$t" =~ ^(SSH|VMESS|VLESS|TROJAN|LAIN)$ ]] || return 1
    [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    [[ "$hg" =~ ^[0-9]{1,6}(\.[0-9]{1,2})?$ ]] || return 1
    nt=$(printf '%s' "$nt" | tr -d '\000-\037' | cut -c1-60)
    mkdir -p "$KDIR" 2>/dev/null
    printf '%s\t%s\t%s\t%s\t%s\n' "$d" "$t" "$u" "$hg" "$nt" >> "$JUAL_F"
}
jual_month() {   # YYYY-MM -> "jumlah bilangan"
    if [ -s "$JUAL_F" ]; then awk -F'\t' -v m="$1" 'substr($1,1,7)==m {s+=$4; n++} END{printf "%.2f %d\n", s, n}' "$JUAL_F"; else echo "0.00 0"; fi
}
jual_report() {   # teks biasa, satu baris setiap rekod
    local m pm ct cn pt pn avg chg
    m=$(date +%Y-%m); pm=$(date -d "$(date +%Y-%m-01) -1 month" +%Y-%m)
    read -r ct cn <<< "$(jual_month "$m")"; read -r pt pn <<< "$(jual_month "$pm")"
    avg=$(awk -v t="$ct" -v n="$cn" 'BEGIN{ if (n>0) printf "%.2f", t/n; else print "0.00" }')
    echo "Bulan ini ($m)"
    echo "  RM $ct dari $cn jualan"
    echo "  Purata RM $avg sejualan"
    echo "Bulan lepas ($pm)"
    echo "  RM $pt dari $pn jualan"
    chg=$(awk -v a="$ct" -v b="$pt" 'BEGIN{ if (b>0) { d=(a-b)*100/b; printf "%s%.1f%%", (d>=0?"naik ":"turun "), (d>=0?d:-d) } else print "-" }')
    echo "  Perubahan: $chg"
    if [ -s "$JUAL_F" ]; then
        echo "Ikut jenis (bulan ini)"
        awk -F'\t' -v m="$m" 'substr($1,1,7)==m {s[$2]+=$4; c[$2]++} END{for (k in s) printf "%s|%.2f|%d\n", k, s[k], c[k]}' "$JUAL_F" | sort -t'|' -k2,2nr | awk -F'|' '{printf "  %s RM %s (%s)\n", $1, $2, $3}'
        awk -F'\t' -v m="$m" 'substr($1,1,7)==m {s[$1]+=$4} END{b=""; v=-1; for (k in s) if (s[k]>v) {v=s[k]; b=k}; if (b!="") printf "Hari terbaik: %s RM %.2f\n", b, v}' "$JUAL_F"
    fi
}
jual_top() {   # user|jumlah|bilangan  (10 teratas, semua masa)
    [ -s "$JUAL_F" ] || return 0
    awk -F'\t' '{s[$3]+=$4; c[$3]++} END{for (u in s) printf "%s|%.2f|%d\n", u, s[u], c[u]}' "$JUAL_F" | sort -t'|' -k2,2nr | head -n 10
}
jual_tg() {   # 0 = dihantar, 2 = tiada token
    local body
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 2
    body=$(jual_report | while IFS= read -r l; do printf '%s\n' "$(kn_esc "$l")"; done)
    kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>RINGKASAN JUALAN</b>" "━━━━━━━━━━━━━━━━" "$body" "━━━━━━━━━━━━━━━━" "$KN_BRAND")"
}
jual_csv() {   # 0 = dihantar, 1 = tiada data, 2 = tiada token
    local f="$KDIR/jualan.csv"
    [ -s "$JUAL_F" ] || return 1
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 2
    { echo 'tarikh,jenis,user,rm,catatan'
      awk -F'\t' '{ n = $5; gsub(/"/, "\"\"", n); if (n ~ /^[=+@-]/) n = "\047" n; printf "%s,%s,%s,%s,\"%s\"\n", $1, $2, $3, $4, n }' "$JUAL_F"; } > "$f"
    curl -s --max-time 30 -F "chat_id=$CHATID" -F "document=@$f" -F "caption=Buku jualan Kancil Ecem" "https://api.telegram.org/bot$KEY/sendDocument" >/dev/null 2>&1
    rm -f "$f"
    return 0
}
t_jual() {
    local p ct cn t u hg nt d yn def i m tot max n bar j mark l
    while true; do
        read -r ct cn <<< "$(jual_month "$(date +%Y-%m)")"
        clear; echo ""
        kn_top; kn_title "BUKU JUALAN"; kn_mid
        printf '%b│%b Bulan ini : RM %s (%s jualan)\n' "$COLOR1" "$NC" "$ct" "$cn"
        kn_mid
        kn_item1 "01" "CATAT JUALAN"
        kn_item1 "02" "RINGKASAN (+ hantar Telegram)"
        kn_item1 "03" "PELANGGAN TERBAIK"
        kn_item1 "04" "6 BULAN TERKINI"
        kn_item1 "05" "SENARAI TERKINI"
        kn_item1 "06" "HANTAR CSV KE TELEGRAM"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if kn_pick; then t="$KN_PJ"; u="$KN_PU"
                else
                    read -rp " Akaun dah dipadam? Catat juga (y/n): " yn
                    [ "$yn" = y ] || [ "$yn" = Y ] || continue
                    read -rp " Jenis (SSH/VMESS/VLESS/TROJAN/LAIN): " t; t=$(printf '%s' "$t" | tr 'a-z' 'A-Z')
                    read -rp " Nama user: " u
                fi
                def=$(awk -F'\t' -v t="$t" '$2==t {p=$4} END{print p}' "$JUAL_F" 2>/dev/null)
                read -rp " Harga RM${def:+ [$def]}: " hg; hg=${hg:-$def}
                read -rp " Tarikh (kosong = hari ini): " d; d=${d:-$(date +%F)}
                read -rp " Catatan (boleh kosong): " nt
                if jual_add "$d" "$t" "$u" "$hg" "$nt"; then echo -e " ${GR}Dicatat: $t $u RM $hg ($d)${NC}"
                else echo -e " ${RD}Tak sah. Semak jenis, nama, harga (cth 10 atau 12.50) dan tarikh.${NC}"; fi
                sleep 2 ;;
            2|02)
                clear; echo ""
                kn_top; kn_title "RINGKASAN JUALAN"; kn_mid
                while IFS= read -r l; do printf '%b│%b %s\n' "$COLOR1" "$NC" "$l"; done < <(jual_report)
                kn_bot
                read -rp " Hantar ke Telegram? (y/n): " yn
                if [ "$yn" = y ] || [ "$yn" = Y ]; then
                    if jual_tg; then echo -e " ${GR}Dihantar.${NC}"; else echo -e " ${RD}Telegram belum disetkan.${NC}"; fi
                    sleep 2
                fi ;;
            3|03)
                clear; echo ""
                kn_top; kn_title "PELANGGAN TERBAIK"; kn_mid
                n=0
                while IFS='|' read -r u tot i; do
                    n=$((n+1)); mark=""; [ "$i" -ge 3 ] && mark=" *"
                    printf '%b│%b %2d. %-12.12s RM %s (%sx)%s\n' "$COLOR1" "$NC" "$n" "$u" "$tot" "$i" "$mark"
                done < <(jual_top)
                [ "$n" -eq 0 ] && printf '%b│%b Belum ada jualan dicatat\n' "$COLOR1" "$NC"
                kn_mid; printf '%b│%b * = pelanggan setia (3 kali atau lebih)\n' "$COLOR1" "$NC"
                kn_bot; kn_pause ;;
            4|04)
                clear; echo ""
                kn_top; kn_title "6 BULAN TERKINI"; kn_mid
                max=0; declare -a MT=() MN=()
                for i in 5 4 3 2 1 0; do
                    m=$(date -d "$(date +%Y-%m-01) -$i month" +%Y-%m)
                    read -r tot n <<< "$(jual_month "$m")"
                    MT[$i]="$tot"; MN[$i]="$m"
                    j=$(awk -v t="$tot" 'BEGIN{printf "%d", t}'); [ "$j" -gt "$max" ] && max=$j
                done
                for i in 5 4 3 2 1 0; do
                    j=$(awk -v t="${MT[$i]}" -v mx="$max" 'BEGIN{ if (mx>0) printf "%d", t*16/mx; else print 0 }')
                    [ "$j" -eq 0 ] && awk -v t="${MT[$i]}" 'BEGIN{exit !(t>0)}' && j=1
                    bar=""; for (( n=0; n<j; n++ )); do bar+="█"; done
                    printf '%b│%b %s %-16s %s\n' "$COLOR1" "$NC" "${MN[$i]}" "$bar" "${MT[$i]}"
                done
                kn_bot; kn_pause ;;
            5|05)
                clear; echo ""
                kn_top; kn_title "SENARAI TERKINI"; kn_mid
                if [ -s "$JUAL_F" ]; then
                    while IFS=$'\t' read -r d t u hg nt; do
                        printf '%b│%b %s %-6s %-10.10s RM %s\n' "$COLOR1" "$NC" "$d" "$t" "$u" "$hg"
                        [ -n "$nt" ] && printf '%b│%b   %b↳ %s%b\n' "$COLOR1" "$NC" "$COLOR1" "$nt" "$NC"
                    done < <(tail -n 15 "$JUAL_F" | tac)
                else printf '%b│%b Belum ada jualan dicatat\n' "$COLOR1" "$NC"; fi
                kn_bot
                if [ -s "$JUAL_F" ]; then
                    read -rp " Padam entri paling atas (terbaru)? (y/n): " yn
                    if [ "$yn" = y ] || [ "$yn" = Y ]; then sed -i '$d' "$JUAL_F"; echo -e " ${GR}Dipadam.${NC}"; sleep 1; fi
                else kn_pause; fi ;;
            6|06)
                jual_csv; case $? in
                    0) echo -e " ${GR}CSV dihantar ke Telegram.${NC}" ;;
                    1) echo -e " ${YL}Belum ada jualan.${NC}" ;;
                    *) echo -e " ${RD}Telegram belum disetkan.${NC}" ;;
                esac
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 23) AKAUN TIDUR ----------
# Rekod harian: bila kali terakhir akaun Xray digunakan (guna kuota bertambah atau ada dalam log akses).
# Akaun yang senyap N hari = pelanggan yang mungkin tak sambung lagi. Data: /etc/kancil/tidur.tsv
TIDUR_F="$KDIR/tidur.tsv"
TIDUR_HARI_F="$KDIR/tidur.hari"
TIDUR_CRON="/etc/cron.d/kancil-tidur"
tidur_hari() {
    local v
    v=$(head -n1 "$TIDUR_HARI_F" 2>/dev/null | tr -cd '0-9')
    if [ -n "$v" ] && [ "$v" -ge 3 ] && [ "$v" -le 365 ]; then echo "$v"; else echo 14; fi
}
tidur_aktif() {   # pengguna dalam log akses Xray (satu setiap baris)
    [ -s "$XLOG" ] || return 0
    tail -n 200000 "$XLOG" 2>/dev/null | awk '/ accepted / && /email: / { u = $0; sub(/.*email: /, "", u); sub(/[ \t].*$/, "", u); if (u != "") print u }' | sort -u
}
tidur_rekod() {
    local t u x used old otb ols first today act tmp
    today=$(date +%F)
    mkdir -p "$KDIR" 2>/dev/null
    tmp=$(mktemp) || return 1
    act=$(tidur_aktif)
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        [ "$t" = SSH ] && continue
        tg_has "$t" "$u" && continue
        used=$(kad_used "$t" "$u"); used=${used:--}
        old=$(awk -F'\t' -v t="$t" -v u="$u" '$1==t && $2==u {print; exit}' "$TIDUR_F" 2>/dev/null)
        if [ -z "$old" ]; then
            printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$u" "$used" "$today" "$today" >> "$tmp"
            continue
        fi
        IFS=$'\t' read -r _ _ otb ols first <<< "$old"
        if [[ "$used" =~ ^[0-9]+$ && "$otb" =~ ^[0-9]+$ ]] && [ "$used" -gt "$otb" ]; then ols="$today"; fi
        if [ -n "$act" ] && printf '%s\n' "$act" | grep -qxF -- "$u"; then ols="$today"; fi
        printf '%s\t%s\t%s\t%s\t%s\n' "$t" "$u" "$used" "$ols" "${first:-$today}" >> "$tmp"
    done < <(kn_rows)
    cat "$tmp" > "$TIDUR_F"; rm -f "$tmp"
    return 0
}
tidur_list() {   # JENIS|user|hari_senyap|tamat|dijejak_sejak  (>= ambang, paling lama dahulu)
    local t u ob ols first x lim h rows
    [ -s "$TIDUR_F" ] || return 0
    lim=$(tidur_hari)
    rows=$(kn_rows)
    while IFS=$'\t' read -r t u ob ols first; do
        [ -z "$u" ] && continue
        kn_isdate "$ols" || continue
        h=$(( -$(kn_days "$ols") ))
        [ "$h" -ge "$lim" ] || continue
        x=$(printf '%s\n' "$rows" | awk -F'|' -v t="$t" -v u="$u" '$1==t && $2==u {print $3; exit}')
        printf '%s|%s|%s|%s|%s\n' "$t" "$u" "$h" "$x" "$first"
    done < <(cat "$TIDUR_F") | sort -t'|' -k3,3nr
}
tidur_on()  { printf '%s\n' 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' '20 5 * * * root /usr/bin/m-tools tidur >/dev/null 2>&1' > "$TIDUR_CRON" 2>/dev/null && chmod 644 "$TIDUR_CRON"; }
tidur_off() { rm -f "$TIDUR_CRON"; }
tidur_tg() {   # 0 = dihantar, 1 = tiada akaun tidur, 2 = tiada token
    local t u h x f nm ph txt i=0 batch="" line
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 2
    [ -f "$KAD_CRON" ] && kad_secret >/dev/null
    while IFS='|' read -r t u h x f; do
        [ -z "$u" ] && continue
        i=$((i+1))
        line=$(printf '%s. <code>%s</code> %s senyap %s hari' "$i" "$(kn_esc "$u")" "$t" "$h")
        [ -n "$x" ] && line+=" ($(kn_dtext "$(kn_days "$x")"))"
        nm=$(kn_nota "$u"); ph=$(kn_phone "$nm") || ph=""
        if [ -n "$ph" ]; then
            txt="Salam. Dah lama akaun $t $u tak digunakan. Ada masalah sambungan atau perlukan bantuan? Boleh balas mesej ni ya."
            line+=$(printf ' <a href="https://wa.me/%s?text=%s">WA</a>' "$ph" "$(kn_urlenc "$txt")")
        fi
        batch+="$line"$'\n'
        if [ $((i % 10)) -eq 0 ]; then
            kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>AKAUN TIDUR</b> (tekan WA, tanya khabar)" "━━━━━━━━━━━━━━━━" "$batch")"
            batch=""
        fi
    done < <(tidur_list)
    [ "$i" -gt 0 ] || return 1
    [ -n "$batch" ] && kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>AKAUN TIDUR</b> (tekan WA, tanya khabar)" "━━━━━━━━━━━━━━━━" "$batch")"
    TIDUR_N=$i
    return 0
}
t_tidur() {
    local p st n lim tr0 t u h x f nm rc yn v
    while true; do
        [ -f "$TIDUR_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        lim=$(tidur_hari)
        tr0=$(awk 'NF{n++} END{print n+0}' "$TIDUR_F" 2>/dev/null)
        n=$(tidur_list | awk 'NF{n++} END{print n+0}')
        clear; echo ""
        kn_top; kn_title "AKAUN TIDUR"; kn_mid
        printf '%b│%b Rekod harian : %b\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Dijejak      : %s akaun Xray\n' "$COLOR1" "$NC" "${tr0:-0}"
        printf '%b│%b Ambang       : senyap %s hari\n' "$COLOR1" "$NC" "$lim"
        printf '%b│%b Akaun tidur  : %s\n' "$COLOR1" "$NC" "$n"
        printf '%b│%b (SSH tak dijejak. Kira bermula bila mula rekod)\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP / MATI (rekod harian)"
        kn_item1 "02" "SENARAI AKAUN TIDUR"
        kn_item1 "03" "TETAP AMBANG HARI"
        kn_item1 "04" "HANTAR KE TELEGRAM (+ WA)"
        kn_item1 "05" "REKOD SEKARANG"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$TIDUR_CRON" ]; then tidur_off; echo -e " ${YL}Rekod harian dimatikan.${NC}"
                elif tidur_on; then tidur_rekod; echo -e " ${GR}Rekod harian dihidupkan (tiap pagi 05:20).${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            2|02)
                clear; echo ""
                kn_top; kn_title "AKAUN TIDUR"; kn_mid
                if [ "$n" -eq 0 ]; then printf '%b│%b Tiada akaun senyap %s hari ke atas\n' "$COLOR1" "$NC" "$lim"; else
                    while IFS='|' read -r t u h x f; do
                        printf '%b│%b %-6s %-12.12s senyap %s hari\n' "$COLOR1" "$NC" "$t" "$u" "$h"
                        nm=$(kn_nota "$u")
                        printf '%b│%b   %b%s%b\n' "$COLOR1" "$NC" "$COLOR1" "${x:+$(kn_dtext "$(kn_days "$x")")}${nm:+ | $nm}" "$NC"
                    done < <(tidur_list)
                fi
                kn_bot; kn_pause ;;
            3|03)
                read -rp " Senyap berapa hari dikira tidur? (3-365): " v
                if [[ "$v" =~ ^[0-9]{1,3}$ ]] && [ "$v" -ge 3 ] && [ "$v" -le 365 ]; then
                    mkdir -p "$KDIR" 2>/dev/null; printf '%s\n' "$v" > "$TIDUR_HARI_F"; echo -e " ${GR}Ambang ditetapkan: $v hari.${NC}"
                else echo -e " ${RD}Nombor tak sah.${NC}"; fi
                sleep 2 ;;
            4|04)
                tidur_tg; rc=$?
                case $rc in
                    0) echo -e " ${GR}Dihantar: ${TIDUR_N} akaun tidur.${NC}" ;;
                    1) echo -e " ${YL}Tiada akaun tidur.${NC}" ;;
                    *) echo -e " ${RD}Telegram belum disetkan.${NC}" ;;
                esac
                sleep 3 ;;
            5|05) tidur_rekod; echo -e " ${GR}Siap direkod.${NC}"; sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 24) PULIH AKAUN ----------
# Simpan salinan butiran tiap akaun (tiap jam). Akaun yang dah dipadam (tamat atau tersilap) boleh dipulihkan
# dengan UUID / kata laluan yang sama, supaya pelanggan tak perlu tukar config. Simpanan dibuang selepas 30 hari.
ARKIB_DIR="$KDIR/arkib"
ARKIB_CRON="/etc/cron.d/kancil-arkib"
ARKIB_HARI=30
arkib_qpath() { case "$1" in VMESS) echo "/etc/vmess/$2";; VLESS) echo "/etc/vless/$2";; TROJAN) echo "/etc/trojan/$2";; esac; }
arkib_ipath() { case "$1" in VMESS) echo "/etc/vmess/$2IP";; VLESS) echo "/etc/vless/$2IP";; TROJAN) echo "/etc/trojan/$2IP";; SSH) echo "/etc/xray/sshx/$2IP";; esac; }
arkib_upath() { case "$1" in VMESS) echo "/etc/limit/vmess/$2";; VLESS) echo "/etc/limit/vless/$2";; TROJAN) echo "/etc/limit/trojan/$2";; esac; }
arkib_xray() {   # DIR -> tulis DIR/JENIS_user.x (baris penanda dan baris JSON selepasnya)
    awk -v dir="$1" '
        flag != "" { f = dir "/" flag; print "J\t" $0 >> f; close(f); flag = ""; next }
        $1 ~ /^#(vl|vlg|vm|vmg|tr|trg)$/ && NF >= 3 && $2 ~ /^[A-Za-z0-9_.-]+$/ {
            t = ($1 ~ /^#vl/) ? "VLESS" : (($1 ~ /^#vm/) ? "VMESS" : "TROJAN")
            flag = t "_" $2 ".x"; f = dir "/" flag; print "M\t" $0 >> f; close(f)
        }
    ' "$XRAY_CFG" 2>/dev/null
}
arkib_snap() {   # simpan salinan semua akaun. Bilangan di ARKIB_N
    local w t u x f p q ip nt s n=0
    mkdir -p "$ARKIB_DIR/.w" 2>/dev/null || return 1
    chmod 700 "$ARKIB_DIR" 2>/dev/null
    w="$ARKIB_DIR/.w"; rm -f "$w"/* 2>/dev/null
    arkib_xray "$w"
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || continue
        tg_has "$t" "$u" && continue
        f="$ARKIB_DIR/${t}_${u}"
        p=""
        if [ "$t" = SSH ]; then
            p=$(awk -v u="$u" '$1=="###" && $2==u { s = $0; sub(/^### [^ ]+ [^ ]+ ?/, "", s); print s; exit }' "$SSH_LIST" 2>/dev/null)
            [ -n "$p" ] || continue
        else
            [ -s "$w/${t}_${u}.x" ] || continue
        fi
        {
            printf 'S\t%s\nD\t%s\n' "$(date +%F)" "$x"
            if [ "$t" = SSH ]; then printf 'P\t%s\n' "$p"
            else
                cat "$w/${t}_${u}.x"
                q=$(arkib_qpath "$t" "$u"); [ -f "$q" ] && printf 'Q\t%s\n' "$(head -n1 "$q" | tr -cd '0-9')"
            fi
            ip=$(arkib_ipath "$t" "$u"); [ -f "$ip" ] && printf 'I\t%s\n' "$(head -n1 "$ip" | tr -cd '0-9')"
            nt=$(kn_nota "$u"); [ -n "$nt" ] && printf 'N\t%s\n' "$nt"
            true
        } > "$f.new" && chmod 600 "$f.new" && mv -f "$f.new" "$f"
        n=$((n+1))
    done < <(kn_rows)
    rm -f "$w"/* 2>/dev/null
    for f in "$ARKIB_DIR"/*_*; do
        [ -f "$f" ] || continue
        s=$(awk -F'\t' '$1=="S" {print $2; exit}' "$f")
        if ! kn_isdate "$s"; then rm -f "$f"; continue; fi
        [ "$(kn_days "$s")" -lt "-$ARKIB_HARI" ] && rm -f "$f"
    done
    ARKIB_N=$n
    return 0
}
arkib_list() {   # JENIS|user|terakhir_dilihat|tamat_asal|nota  (yang tak ada lagi dalam sistem), terkini dahulu
    local f b t u s x nt rows
    rows=$(kn_rows | awk -F'|' '{print $1 "|" $2}')
    for f in "$ARKIB_DIR"/*_*; do
        [ -f "$f" ] || continue
        b=${f##*/}; t=${b%%_*}; u=${b#*_}
        printf '%s\n' "$rows" | grep -qxF -- "$t|$u" && continue
        s=$(awk -F'\t' '$1=="S" {print $2; exit}' "$f")
        x=$(awk -F'\t' '$1=="D" {print $2; exit}' "$f")
        nt=$(awk -F'\t' '$1=="N" {print $2; exit}' "$f"); nt=${nt//|/ }
        printf '%s|%s|%s|%s|%s\n' "$t" "$u" "$s" "$x" "$nt"
    done | sort -t'|' -k3,3r -k2,2
}
# pulang: 0 ok | 1 gagal atau tiada simpanan | 2 akaun dah wujud | 3 penanda config tak jumpa
#         4 ujian xray gagal (dipulihkan) | 5 xray tak hidup (dipulihkan) | 6 gagal cipta pengguna SSH
arkib_xray_put() {   # FAIL_ARKIB TARIKH_BARU
    local af="$1" nd="$2" tmp bk rc o
    mkdir -p "$ARKIB_DIR/bak" 2>/dev/null || return 1
    tmp=$(mktemp) || return 1
    awk -v af="$af" -v nd="$nd" '
        BEGIN {
            tg["#vl"] = "#vless"; tg["#vlg"] = "#vlessgrpc"; tg["#vm"] = "#vmess"; tg["#vmg"] = "#vmessgrpc"; tg["#tr"] = "#trojanws"; tg["#trg"] = "#trojangrpc"
            cur = 0
            while ((getline l < af) > 0) {
                i = index(l, "\t"); if (i < 1) continue
                k = substr(l, 1, i - 1); v = substr(l, i + 1)
                if (k == "M") {
                    nf = split(v, a, " ")
                    if (nf < 3 || !(a[1] in tg)) { cur = 0; continue }
                    a[3] = nd; s = a[1]; for (j = 2; j <= nf; j++) s = s " " a[j]
                    n++; cur = n; mk[n] = tg[a[1]]; ml[n] = s; jl[n] = ""
                } else if (k == "J" && cur > 0) { jl[cur] = v; cur = 0 }
            }
            for (j = 1; j <= n; j++) if (jl[j] != "") need++
        }
        { print }
        NF == 1 {
            for (j = 1; j <= n; j++) if ($1 == mk[j] && jl[j] != "" && !done[j]) { print ml[j]; print jl[j]; done[j] = 1; ins++ }
        }
        END { if (need == 0 || ins != need) exit 3 }
    ' "$XRAY_CFG" > "$tmp"
    rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$tmp" ]; then rm -f "$tmp"; return 3; fi
    bk="$ARKIB_DIR/bak/config.$(date +%Y%m%d-%H%M%S).$$"
    cp -a "$XRAY_CFG" "$bk" || { rm -f "$tmp"; return 1; }
    cat "$tmp" > "$XRAY_CFG"; rm -f "$tmp"
    if ! bulk_xtest; then cat "$bk" > "$XRAY_CFG"; return 4; fi
    ls -1t "$ARKIB_DIR/bak" 2>/dev/null | tail -n +6 | while read -r o; do rm -f "$ARKIB_DIR/bak/$o"; done
    systemctl restart xray >/dev/null 2>&1
    sleep 1
    if command -v systemctl >/dev/null 2>&1 && ! systemctl is-active --quiet xray 2>/dev/null; then
        cat "$bk" > "$XRAY_CFG"; systemctl restart xray >/dev/null 2>&1
        return 5
    fi
    return 0
}
arkib_restore() {   # JENIS USER HARI
    local t="$1" u="$2" days="$3" f nexp pw q ip nt qp ipp up rc
    [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || return 1
    [[ "$days" =~ ^[0-9]{1,4}$ ]] && [ "$days" -ge 1 ] || return 1
    f="$ARKIB_DIR/${t}_${u}"
    [ -s "$f" ] || return 1
    kn_rows | awk -F'|' -v t="$t" -v u="$u" '$1==t && $2==u {f=1} END{exit !f}' && return 2
    nexp=$(date -d "+$days days" +%F 2>/dev/null) || return 1
    q=$(awk -F'\t' '$1=="Q" {print $2; exit}' "$f")
    ip=$(awk -F'\t' '$1=="I" {print $2; exit}' "$f")
    nt=$(awk -F'\t' '$1=="N" {print $2; exit}' "$f")
    case "$t" in
        SSH)
            pw=$(awk -F'\t' '$1=="P" {print substr($0, 3); exit}' "$f")
            [ -n "$pw" ] || return 1
            id "$u" >/dev/null 2>&1 && return 2
            useradd -e "$nexp" -s /bin/false -M "$u" 2>/dev/null || return 6
            printf '%s:%s\n' "$u" "$pw" | chpasswd 2>/dev/null || { userdel "$u" 2>/dev/null; return 6; }
            printf '### %s %s %s\n' "$u" "$nexp" "$pw" >> "$SSH_LIST"
            ;;
        VMESS|VLESS|TROJAN)
            arkib_xray_put "$f" "$nexp"; rc=$?
            [ "$rc" -eq 0 ] || return "$rc"
            qp=$(arkib_qpath "$t" "$u")
            if [ -n "$q" ] && [ -n "$qp" ]; then mkdir -p "$(dirname "$qp")" 2>/dev/null; printf '%s\n' "$q" > "$qp"; fi
            up=$(arkib_upath "$t" "$u")
            if [ -n "$up" ]; then mkdir -p "$(dirname "$up")" 2>/dev/null; printf '0\n' > "$up"; fi
            ;;
        *) return 1 ;;
    esac
    ipp=$(arkib_ipath "$t" "$u")
    if [ -n "$ip" ] && [ -n "$ipp" ]; then mkdir -p "$(dirname "$ipp")" 2>/dev/null; printf '%s\n' "$ip" > "$ipp"; fi
    if [ -n "$nt" ] && [ ! -f "$NOTA_DIR/$u" ]; then printf '%s\n' "$nt" > "$NOTA_DIR/$u"; fi
    ARKIB_NEW="$nexp"
    return 0
}
arkib_msg() {
    case "$1" in
        1) echo "Gagal. Tiada simpanan atau data tak sah." ;;
        2) echo "Akaun dengan nama tu dah wujud." ;;
        3) echo "Penanda config Xray tak jumpa. Tiada apa diubah." ;;
        4) echo "Ujian config Xray gagal. Config dipulihkan." ;;
        5) echo "Xray tak hidup selepas ubah. Config dipulihkan." ;;
        6) echo "Gagal cipta pengguna SSH." ;;
        *) echo "Gagal." ;;
    esac
}
arkib_on()  { printf '%s\n' 'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin' '7 * * * * root /usr/bin/m-tools arkib >/dev/null 2>&1' > "$ARKIB_CRON" 2>/dev/null && chmod 644 "$ARKIB_CRON"; }
arkib_off() { rm -f "$ARKIB_CRON"; }
t_pulih() {
    local p st n i t u s x nt d yn hari rc cnt lst
    while true; do
        [ -f "$ARKIB_CRON" ] && st="${GR}ON${NC}" || st="${RD}OFF${NC}"
        lst=$(arkib_list); n=$(printf '%s\n' "$lst" | awk 'NF{n++} END{print n+0}')
        cnt=$(ls -1 "$ARKIB_DIR" 2>/dev/null | grep -c '_')
        clear; echo ""
        kn_top; kn_title "PULIH AKAUN"; kn_mid
        printf '%b│%b Simpanan auto : %b (tiap jam)\n' "$COLOR1" "$NC" "$st"
        printf '%b│%b Disimpan      : %s akaun (%s hari)\n' "$COLOR1" "$NC" "${cnt:-0}" "$ARKIB_HARI"
        printf '%b│%b Boleh dipulih : %s akaun dah dipadam\n' "$COLOR1" "$NC" "$n"
        printf '%b│%b UUID / kata laluan sama, config pelanggan kekal.\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP / MATI (simpanan auto)"
        kn_item1 "02" "SENARAI AKAUN DIPADAM"
        kn_item1 "03" "PULIHKAN AKAUN"
        kn_item1 "04" "SIMPAN SEKARANG"
        kn_item1 "05" "KOSONGKAN SIMPANAN"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                if [ -f "$ARKIB_CRON" ]; then arkib_off; echo -e " ${YL}Simpanan auto dimatikan.${NC}"
                elif arkib_on; then arkib_snap; echo -e " ${GR}Dihidupkan. ${ARKIB_N:-0} akaun disimpan sekarang.${NC}"
                else echo -e " ${RD}Gagal hidupkan.${NC}"; fi
                sleep 2 ;;
            2|02|3|03)
                clear; echo ""
                kn_top; kn_title "AKAUN DIPADAM"; kn_mid
                if [ "$n" -eq 0 ]; then printf '%b│%b Tiada. (simpanan hanya untuk akaun yang\n' "$COLOR1" "$NC"; printf '%b│%b pernah dilihat semasa simpanan auto hidup)\n' "$COLOR1" "$NC"; else
                    i=0
                    while IFS='|' read -r t u s x nt; do
                        [ -z "$u" ] && continue
                        i=$((i+1)); d=$(( -$(kn_days "$s") ))
                        printf '%b│%b %2d) %-6s %-12.12s\n' "$COLOR1" "$NC" "$i" "$t" "$u"
                        printf '%b│%b     dilihat %s hari lalu, tamat %s\n' "$COLOR1" "$NC" "$d" "$x"
                        [ -n "$nt" ] && printf '%b│%b     %b↳ %s%b\n' "$COLOR1" "$NC" "$COLOR1" "$nt" "$NC"
                    done <<< "$lst"
                fi
                kn_bot
                if [ "$p" = 2 ] || [ "$p" = 02 ] || [ "$n" -eq 0 ]; then kn_pause; continue; fi
                read -rp " Pulihkan nombor: " i
                if ! [[ "$i" =~ ^[1-9][0-9]*$ ]] || [ "$i" -gt "$n" ]; then echo -e " ${RD}Pilihan tak sah.${NC}"; sleep 2; continue; fi
                IFS='|' read -r t u s x nt <<< "$(printf '%s\n' "$lst" | sed -n "${i}p")"
                read -rp " Berapa hari aktif? [30]: " hari; hari=${hari:-30}
                if ! [[ "$hari" =~ ^[0-9]{1,4}$ ]] || [ "$hari" -lt 1 ]; then echo -e " ${RD}Nombor tak sah.${NC}"; sleep 2; continue; fi
                read -rp " Pulihkan $t $u untuk $hari hari? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                arkib_restore "$t" "$u" "$hari"; rc=$?
                if [ "$rc" -eq 0 ]; then
                    echo -e " ${GR}Dipulihkan. Tamat baru: $ARKIB_NEW. Config lama pelanggan masih sah.${NC}"
                    [ "$(kad_count)" -gt 0 ] && kad_gen
                    [ -n "$CHATID" ] && [ -n "$KEY" ] && kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>Akaun dipulihkan</b>" "━━━━━━━━━━━━━━━━" "User   : <code>$(kn_esc "$u")</code> ($t)" "Tamat  : $ARKIB_NEW")"
                else echo -e " ${RD}$(arkib_msg "$rc")${NC}"; fi
                sleep 3 ;;
            4|04) arkib_snap; echo -e " ${GR}${ARKIB_N:-0} akaun disimpan.${NC}"; sleep 2 ;;
            5|05)
                read -rp " Padam semua simpanan? Akaun dipadam tak boleh dipulih lagi. (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                rm -rf "${ARKIB_DIR:?}"/* 2>/dev/null; echo -e " ${GR}Dikosongkan.${NC}"; sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 25) DOKTOR AKAUN ----------
# Semak kesihatan data akaun: config Xray, pasangan baris rosak, nama berganda, akaun tamat tak dipadam,
# pengguna SSH hantu, fail kuota yatim, tangguh tanpa fail asal. "Baiki" hanya buat yang selamat.
DOK_L=(); DOK_BAD=0; DOK_WARN=0; DOK_GHOST=(); DOK_ORPH=()
dok_add() { DOK_L+=("$1|$2"); case "$1" in BAD) DOK_BAD=$((DOK_BAD+1));; WARN) DOK_WARN=$((DOK_WARN+1));; esac; }
dok_scan() {
    local o n names t u x d lim dd f rows k xb
    DOK_L=(); DOK_BAD=0; DOK_WARN=0; DOK_GHOST=(); DOK_ORPH=()
    # 1) config xray
    xb=$(command -v xray 2>/dev/null || ls /usr/local/bin/xray 2>/dev/null | head -n1)
    if [ -z "$xb" ]; then dok_add WARN "Xray tiada untuk diuji"
    elif bulk_xtest; then dok_add OK "Config Xray sah (ujian lulus)"
    else dok_add BAD "Config Xray GAGAL ujian"; fi
    # 2) pasangan penanda dan baris JSON
    o=$(awk '
        flag != "" { if (index($0, "\"email\": \"" flag "\"") == 0 && index($0, "\"email\":\"" flag "\"") == 0) { bad++; names = names " " flag }; flag = ""; next }
        $1 ~ /^#(vl|vlg|vm|vmg|tr|trg)$/ && NF >= 3 { flag = $2 }
        END { print bad + 0 "|" names }' "$XRAY_CFG" 2>/dev/null)
    n=${o%%|*}; names=${o#*|}
    if [ "${n:-0}" -gt 0 ]; then dok_add BAD "$n pasangan baris rosak:${names:0:40}"; else dok_add OK "Pasangan baris akaun semua padan"; fi
    # 3) nama berganda dalam jenis yang sama
    o=$(awk '$1 ~ /^#(vl|vlg|vm|vmg|tr|trg)$/ && NF >= 3 { k = $1 " " $2; c[k]++ } END { for (k in c) if (c[k] > 1) { split(k, a, " "); print a[2] } }' "$XRAY_CFG" 2>/dev/null | sort -u | tr '\n' ' ')
    o=$(printf '%s' "$o" | sed 's/ *$//')
    if [ -n "$o" ]; then dok_add BAD "Nama berganda: ${o:0:40}"; else dok_add OK "Tiada nama berganda"; fi
    # 4) tamat lama tak dipadam
    n=0; names=""
    while IFS='|' read -r t u x; do
        [ -z "$u" ] && continue
        d=$(kn_days "$x")
        if [ "$d" -lt -3 ] 2>/dev/null; then n=$((n+1)); names+="$u "; fi
    done < <(kn_rows)
    if [ "$n" -gt 0 ]; then dok_add WARN "$n akaun tamat >3 hari belum dipadam: ${names:0:30}"; else dok_add OK "Tiada akaun tamat tertinggal"; fi
    # 5) pengguna SSH hantu (ada dalam senarai, tiada dalam sistem)
    n=0; names=""
    if [ -f "$SSH_LIST" ]; then
        while read -r _ u _; do
            [ -z "$u" ] && continue
            id "$u" >/dev/null 2>&1 && continue
            n=$((n+1)); names+="$u "; DOK_GHOST+=("$u")
        done < <(grep -E '^### ' "$SSH_LIST")
    fi
    if [ "$n" -gt 0 ]; then dok_add WARN "$n SSH hantu (boleh dibaiki): ${names:0:28}"; else dok_add OK "Senarai SSH padan dengan sistem"; fi
    # 6) fail guna kuota yatim
    n=0; rows=$(kn_rows)
    for k in vless vmess trojan; do
        for f in /etc/limit/$k/*; do
            [ -f "$f" ] || continue
            u=${f##*/}
            t=$(printf '%s' "$k" | tr 'a-z' 'A-Z')
            printf '%s\n' "$rows" | awk -F'|' -v t="$t" -v u="$u" '$1==t && $2==u {f=1} END{exit !f}' && continue
            n=$((n+1)); DOK_ORPH+=("$f")
        done
    done
    if [ "$n" -gt 0 ]; then dok_add WARN "$n fail rekod guna yatim (boleh dibaiki)"; else dok_add OK "Tiada fail rekod guna yatim"; fi
    # 7) tangguh tanpa fail asal
    n=0; names=""
    if [ -s "$TG_LIST" ]; then
        while IFS=$'\t' read -r t u _; do
            [ -z "$u" ] && continue
            [ "$t" = SSH ] && continue
            [ -s "$TG_DIR/cred/${t}_${u}" ] || { n=$((n+1)); names+="$u "; }
        done < <(cat "$TG_LIST")
    fi
    if [ "$n" -gt 0 ]; then dok_add BAD "$n tangguh hilang fail asal: ${names:0:28}"; else dok_add OK "Akaun ditangguh selamat"; fi
    # 8) tetapan asas
    if [ -z "$CHATID" ] || [ -z "$KEY" ]; then dok_add WARN "Telegram belum disetkan"; else dok_add OK "Telegram disetkan"; fi
    if [ -z "$domain" ]; then dok_add WARN "Domain tiada (/etc/xray/domain)"; else dok_add OK "Domain: ${domain:0:28}"; fi
}
dok_fix() {   # baiki yang selamat. Bilangan dibaiki di DOK_FIXED
    local u f ue
    DOK_FIXED=0
    for u in "${DOK_GHOST[@]}"; do
        [[ "$u" =~ ^[A-Za-z0-9_.-]+$ ]] || continue
        ue=${u//./\\.}
        sed -i -E "/^### ${ue} /d" "$SSH_LIST" && DOK_FIXED=$((DOK_FIXED+1))
    done
    for f in "${DOK_ORPH[@]}"; do
        [ -f "$f" ] && rm -f "$f" && DOK_FIXED=$((DOK_FIXED+1))
    done
    return 0
}
dok_tg() {   # 0 = dihantar, 2 = tiada token
    local l body=""
    [ -n "$CHATID" ] && [ -n "$KEY" ] || return 2
    for l in "${DOK_L[@]}"; do
        case "${l%%|*}" in OK) body+="✔ ";; WARN) body+="⚠ ";; BAD) body+="✘ ";; esac
        body+="$(kn_esc "${l#*|}")"$'\n'
    done
    kn_send "$(printf '%s\n' "✦ <b>KANCIL ECEM</b> ✦" "<b>DOKTOR AKAUN</b>" "━━━━━━━━━━━━━━━━" "$body" "Masalah: $DOK_BAD | Amaran: $DOK_WARN")"
}
t_doktor() {
    local p l tag col mark yn rc
    dok_scan
    while true; do
        clear; echo ""
        kn_top; kn_title "DOKTOR AKAUN"; kn_mid
        for l in "${DOK_L[@]}"; do
            tag=${l%%|*}
            case "$tag" in OK) col="$GR"; mark="✔";; WARN) col="$YL"; mark="!";; *) col="$RD"; mark="✘";; esac
            printf '%b│%b %b%s%b %s\n' "$COLOR1" "$NC" "$col" "$mark" "$NC" "${l#*|}"
        done
        kn_mid
        if [ "$DOK_BAD" -eq 0 ] && [ "$DOK_WARN" -eq 0 ]; then printf '%b│%b %bSemua sihat.%b\n' "$COLOR1" "$NC" "$GR" "$NC"
        else printf '%b│%b Masalah: %s   Amaran: %s\n' "$COLOR1" "$NC" "$DOK_BAD" "$DOK_WARN"; fi
        kn_mid
        kn_item1 "01" "IMBAS SEMULA"
        kn_item1 "02" "BAIKI YANG SELAMAT (SSH hantu, fail yatim)"
        kn_item1 "03" "HANTAR LAPORAN KE TELEGRAM"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01) dok_scan ;;
            2|02)
                if [ "${#DOK_GHOST[@]}" -eq 0 ] && [ "${#DOK_ORPH[@]}" -eq 0 ]; then echo -e " ${YL}Tiada yang perlu dibaiki secara selamat.${NC}"; sleep 2; continue; fi
                read -rp " Buang ${#DOK_GHOST[@]} baris SSH hantu dan ${#DOK_ORPH[@]} fail yatim? (y/n): " yn
                [ "$yn" = y ] || [ "$yn" = Y ] || continue
                dok_fix; echo -e " ${GR}Dibaiki: ${DOK_FIXED}.${NC}"; sleep 2; dok_scan ;;
            3|03)
                dok_tg; rc=$?
                if [ "$rc" -eq 0 ]; then echo -e " ${GR}Dihantar.${NC}"; else echo -e " ${RD}Telegram belum disetkan.${NC}"; fi
                sleep 2 ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- 26) LAGU KANCIL ----------
# Panel web untuk tukar lagu pembuka app Kancil (hanya pemilik boleh tukar, guna password).
# Dipasang di /opt/kancil-lagu, arahan terus: lagu. Hidupkan di SATU VPS sahaja.
lagu_on() { systemctl is-active --quiet kancil-lagu 2>/dev/null; }
lagu_pasang_ok() { [ -x /usr/local/bin/lagu ] && [ -f /opt/kancil-lagu/server.py ]; }
lagu_install() {
    local f="/tmp/lagu-panel.$$.sh" rc
    cat > "$f" <<'KANCIL_LAGU_PANEL_EOF'
#!/bin/bash
# lagu-panel.sh : pasang panel web (v2) untuk senarai lagu intro app Kancil
# Guna:  bash lagu-panel.sh            (pasang + ON, default port 8088)
#        bash lagu-panel.sh off        (pasang tapi biar MATI)
#        bash lagu-panel.sh 8088 off   (port + MATI)
# Lepas pasang, kawal dengan arahan:  lagu   (menu)  atau  lagu on | off | info
set -e
[ "$(id -u)" = 0 ] || { echo "Jalankan sebagai root"; exit 1; }
D=/opt/kancil-lagu
PORT=$(cat "$D/port" 2>/dev/null || echo 8088)
START=1
for a in "$@"; do
  case "$a" in
    off|mati) START=0 ;;
    ''|*[!0-9]*) ;;
    *) PORT="$a" ;;
  esac
done
mkdir -p "$D/files"
if ! command -v python3 >/dev/null 2>&1; then
  apt-get update -y >/dev/null 2>&1 || true
  apt-get install -y python3 >/dev/null 2>&1 || true
fi
command -v python3 >/dev/null 2>&1 || { echo "python3 tak ada"; exit 1; }
cat > "$D/server.py" <<'PYEOF'
#!/usr/bin/env python3
# Panel lagu Kancil v2: /lagu.json (awam, dibaca app), /nota (awam, nota ikut cap jari UUID ATAU cap jari peranti sendiri - supaya boleh target peranti walaupun x pakai UUID pemilik, boleh ada gambar/video), /dev (app lapor peranti, jawab sekat atau tidak) dan /admin (log masuk, urus lagu, nota dan peranti).
import os, re, json, time, datetime, secrets, hmac, hashlib, ssl, html, mimetypes, threading, subprocess, shutil, glob, urllib.request, urllib.parse
from concurrent.futures import ThreadPoolExecutor
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from email.parser import BytesParser
from email.policy import HTTP

VER = 19
BASE = os.environ.get("KL_DIR", "/opt/kancil-lagu")
PORT_FILE = BASE + "/port"
PORT = int(os.environ.get("KL_PORT") or (open(PORT_FILE).read().strip() if os.path.exists(PORT_FILE) else "8088"))
PASS_FILE = BASE + "/pass"
SONG_FILE = BASE + "/lagu.json"
GEO_FILE = BASE + "/geocache.json"
NOTE_FILE = BASE + "/nota.json"
DEV_FILE = BASE + "/dev.json"
DEVCFG_FILE = BASE + "/devcfg.json"
UUID_FILE = BASE + "/uuid-blocks.json"
XRAY_CFG = os.environ.get("KL_XRAY", "/etc/xray/config.json")
FILES = BASE + "/files"
MAX_UPLOAD = 30 * 1024 * 1024
MAX_FORM = 200 * 1024
MAX_SONGS = 40
MAX_NOTES = 500
MAX_DEV = 3000
MAX_NOTE_LEN = 300
MAX_SCAN = 200 * 1024
AUDIO = (".mp3", ".m4a", ".aac", ".ogg", ".opus", ".wav", ".flac")
IMAGE = (".jpg", ".jpeg", ".png", ".webp", ".gif")
VIDEO = (".mp4", ".webm", ".3gp", ".mov")
MEDIA = IMAGE + VIDEO
UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36"
os.makedirs(FILES, exist_ok=True)
lock = threading.Lock()
fails = {}
sessions = {}
nonces = {}
USE_TLS = False

# ---------------------------------------------------------------- bahasa
T = {
    "ms": {
        "title": "Lagu Kancil",
        "sub": "Lagu ini keluar bila sesiapa buka app, tak kira config VLESS mana. Tukar di sini, app tukar sendiri.",
        "pass": "Kata laluan", "login": "Masuk", "logout": "Keluar",
        "now": "Sekarang", "on": "AKTIF", "off": "MATI", "n_songs": "lagu", "ver": "Versi",
        "playlist": "Senarai lagu", "empty": "Belum ada lagu. Tambah di bawah.",
        "up": "Naik", "down": "Turun", "del": "Buang", "clear": "Buang semua", "sure": "Buang semua lagu?",
        "opts": "Tetapan", "active": "Lagu aktif", "loop": "Ulang senarai", "shuffle": "Rawak", "dl": "Muat turun dulu (tak patah, tapi lambat mula)", "save": "Simpan tetapan",
        "search": "Cari di YouTube", "search_ph": "Nama lagu atau artis", "search_btn": "Cari",
        "results": "Hasil carian", "pick_add": "Tambah yang dipilih",
        "no_results": "Tiada hasil, atau carian YouTube gagal. Cuba lagi atau tampal pautan.",
        "links": "Tampal pautan", "links_ph": "Satu baris satu: pautan YouTube, pautan playlist YouTube, pautan mp3 atau nama lagu",
        "add": "Tambah", "upload": "Upload fail lagu", "upload_btn": "Upload",
        "yt": "YouTube", "url": "Pautan mp3", "search_t": "Carian",
        "m_saved": "Siap disimpan. App tukar lagu sendiri dalam beberapa saat.",
        "m_added": "lagu ditambah.", "m_none": "Tiada lagu ditambah.", "m_removed": "Lagu dibuang.",
        "m_cleared": "Semua lagu dibuang.", "m_badfile": "Fail mesti lagu (mp3, m4a, aac, ogg, wav, flac).",
        "m_toobig": "Fail terlalu besar (maksimum 30MB).", "m_full": "Senarai penuh (maksimum 40 lagu).",
        "m_wrong": "Password salah.", "m_many": "Terlalu banyak cubaan salah. Tunggu 10 minit.",
        "nav_notes": "Nota pelanggan", "nav_songs": "Lagu", "ntitle": "Nota Kancil",
        "nsub": "Hantar nota atau tarikh tamat ke skrin utama app pelanggan: untuk semua orang, atau untuk UUID tertentu sahaja. App ambil bila dibuka.",
        "n_all": "Nota untuk semua pelanggan", "n_all_ph": "Tulis nota. Kosongkan dan simpan untuk buang.", "n_save": "Simpan",
        "n_one": "Nota untuk pelanggan tertentu", "n_uuid": "UUID, satu baris satu pelanggan (boleh letak nama selepas UUID)",
        "n_uuid_ph": "aaaa-bbbb-cccc-dddd Ali", "n_text": "Nota", "n_text_ph": "Contoh: Akaun tamat 30 Dis, sila hubungi admin.",
        "n_send": "Hantar nota", "n_list": "Nota pelanggan", "n_empty": "Belum ada nota untuk pelanggan tertentu.",
        "n_clear": "Buang semua nota pelanggan", "n_sure": "Buang semua nota pelanggan?", "n_rm": "Buang",
        "m_nsaved": "Nota untuk semua disimpan.", "m_nremoved": "Nota dibuang.", "m_ncleared": "Semua nota pelanggan dibuang.",
        "m_nadded": "pelanggan dapat nota. App tunjuk bila dibuka.", "m_nbad": "Letak sekurang-kurangnya satu UUID, dan tulis nota atau pilih tarikh tamat.",
        "m_nfull": "Terlalu banyak nota (maksimum 500).",
        "n_scan": "Cari UUID dari VPS lain", "n_scan_ph": "Tampal baris akaun dari mana-mana VPS (baris #vl/#vm/#tr + baris id/password selepasnya)",
        "n_scan_btn": "Jana", "n_scan_res": "Dijumpai, tekan untuk guna", "n_scan_none": "Tiada akaun dijumpai dalam teks itu.",
        "n_media": "Gambar / video (pilihan, 30MB)", "n_rmimg": "Buang gambar/video sedia ada", "n_rmimg_btn": "Buang gambar", "n_watch": "Tonton video",
        "m_nbadfile": "Fail mesti gambar atau video (jpg, png, webp, gif, mp4, webm, 3gp, mov).",
        "n_exp": "Tarikh tamat akaun (pilihan, app tunjuk baki hari)", "n_exp_is": "Tamat",
        "n_auto": "Akaun dikesan automatik dari VPS ni (tarikh tamat terus dibaca dari xray):",
        "nav_dev": "Peranti", "dtitle": "Peranti Kancil",
        "dsub": "Peranti yang pakai app. Block = app peranti itu crash sendiri. Peranti root: pemilik pilih polisinya sendiri di bawah, atau Block dan Benarkan satu-satu.",
        "d_total": "Jumlah", "d_root": "Root", "d_blk": "Disekat", "d_f_all": "Semua", "d_f_root": "Root sahaja", "d_f_nr": "Tak root sahaja", "d_f_blk": "Disekat sahaja",
        "d_empty": "Tiada peranti. Ia muncul bila pelanggan buka app versi baru.", "d_root_yes": "ROOT", "d_root_maybe": "MUNGKIN ROOT",
        "d_root_no": "tak root", "d_blocked": "DISEKAT", "d_new": "BARU", "d_block": "Block", "d_unblock": "Unblock", "d_del": "Buang",
        "d_acc": "Akaun", "d_first": "Mula", "d_last": "Terakhir", "d_app": "App", "d_sure_block": "Block peranti ini? App dia akan crash.",
        "d_sure_del": "Buang peranti ini dari senarai?", "d_never": "tadi", "d_min": "min lalu", "d_hour": "jam lalu", "d_day": "hari lalu",
        "m_dblocked": "Peranti disekat. App dia crash dalam beberapa saat (atau bila dibuka).", "m_dunblocked": "Peranti dibuka semula.",
        "m_ddeleted": "Peranti dibuang dari senarai.",
        "d_cfg": "Tetapan root", "d_rd": "Kesan root dalam app (kalau dimatikan, app tak periksa dan senarai tunjuk tak diperiksa)",
        "d_pol": "Polisi peranti root", "d_pol_allow": "Benarkan semua (root cuma ditunjuk di senarai)",
        "d_pol_root": "Block peranti ROOT", "d_pol_maybe": "Block peranti ROOT dan MUNGKIN ROOT",
        "d_pol_note": "Peranti yang dibenarkan atau di-Block satu-satu tak kena polisi ini. Kesan root tak sempurna (Magisk yang disorok boleh lepas).",
        "d_save": "Simpan", "d_allow": "Benarkan", "d_reset": "Ikut polisi", "d_allowed": "DIBENARKAN", "d_by_pol": "polisi root",
        "d_root_off": "root tak diperiksa", "m_dcfg": "Tetapan root disimpan.", "m_dreset": "Peranti ikut polisi semula.",
        "m_dallowed": "Peranti dibenarkan.",
        "d_f_tool": "Magisk/KernelSU/USB debug", "d_k_mg": "MAGISK", "d_k_ks": "KERNELSU", "d_k_ap": "APATCH", "d_k_su": "SU",
        "d_k_bb": "BUSYBOX", "d_k_sw": "/SYSTEM BOLEH TULIS",
        "d_k_usb": "USB DEBUG ON", "d_k_dev": "MOD PEMBANGUN ON", "d_k_wd": "DEBUG WAYARLES ON",
        "d_telco": "Telco", "d_ip": "IP", "d_bat": "Bateri", "d_loc": "Lokasi", "d_loc_on": "ON", "d_loc_off": "OFF",
        "d_using": "Guna server", "d_map": "Peta peranti (anggaran drpd IP)", "d_note": "Hantar nota", "n_dv": "peranti",
        "d_uuid": "UUID/password", "d_hold": "Hold/Block UUID", "d_unhold": "Buka balik", "d_hrs": "jam (0 = tetap)",
        "d_ublocked": "UUID DISEKAT", "d_uuid_sec": "UUID/akaun di-hold atau block",
        "d_uuid_add_ph": "UUID/password nak hold/block", "d_uuid_add_btn": "Hold/Block",
        "d_uuid_none": "Tiada UUID di-hold/block buat masa ini.",
        "d_uuid_perm": "tetap", "d_uuid_left": "baki",
        "m_uheld": "UUID di-hold/block. Mana-mana peranti guna UUID ni akan disekat macam biasa.",
        "m_uunheld": "UUID dibuka semula.",
    },
    "en": {
        "title": "Kancil Song",
        "sub": "This song plays when anyone opens the app, whichever VLESS config they use. Change it here and the app switches by itself.",
        "pass": "Password", "login": "Log in", "logout": "Log out",
        "now": "Now", "on": "ON", "off": "OFF", "n_songs": "songs", "ver": "Version",
        "playlist": "Playlist", "empty": "No songs yet. Add some below.",
        "up": "Up", "down": "Down", "del": "Remove", "clear": "Remove all", "sure": "Remove all songs?",
        "opts": "Settings", "active": "Song active", "loop": "Repeat playlist", "shuffle": "Shuffle", "dl": "Download first (no stutter, slower start)", "save": "Save settings",
        "search": "Search YouTube", "search_ph": "Song or artist name", "search_btn": "Search",
        "results": "Search results", "pick_add": "Add selected",
        "no_results": "No results, or the YouTube search failed. Try again or paste a link.",
        "links": "Paste links", "links_ph": "One per line: YouTube link, YouTube playlist link, mp3 link or a song name",
        "add": "Add", "upload": "Upload a song file", "upload_btn": "Upload",
        "yt": "YouTube", "url": "mp3 link", "search_t": "Search",
        "m_saved": "Saved. The app switches song by itself in a few seconds.",
        "m_added": "songs added.", "m_none": "No songs added.", "m_removed": "Song removed.",
        "m_cleared": "All songs removed.", "m_badfile": "File must be a song (mp3, m4a, aac, ogg, wav, flac).",
        "m_toobig": "File too large (30MB maximum).", "m_full": "Playlist is full (40 songs maximum).",
        "m_wrong": "Wrong password.", "m_many": "Too many wrong attempts. Wait 10 minutes.",
        "nav_notes": "Customer notes", "nav_songs": "Songs", "ntitle": "Kancil Notes",
        "nsub": "Send a note or an expiry date to the app home screen: to everyone, or only to a specific UUID. The app fetches it when opened.",
        "n_all": "Note for all customers", "n_all_ph": "Write a note. Leave empty and save to remove it.", "n_save": "Save",
        "n_one": "Note for specific customers", "n_uuid": "UUIDs, one per line (a name may follow the UUID)",
        "n_uuid_ph": "aaaa-bbbb-cccc-dddd Ali", "n_text": "Note", "n_text_ph": "Example: Account expires 30 Dec, please contact admin.",
        "n_send": "Send note", "n_list": "Customer notes", "n_empty": "No notes for specific customers yet.",
        "n_clear": "Remove all customer notes", "n_sure": "Remove all customer notes?", "n_rm": "Remove",
        "m_nsaved": "Note for everyone saved.", "m_nremoved": "Note removed.", "m_ncleared": "All customer notes removed.",
        "m_nadded": "customers got the note. The app shows it when opened.", "m_nbad": "Enter at least one UUID, and write a note or pick an expiry date.",
        "m_nfull": "Too many notes (500 maximum).",
        "n_scan": "Find UUID from another VPS", "n_scan_ph": "Paste account lines from any VPS (#vl/#vm/#tr line + the id/password line after it)",
        "n_scan_btn": "Generate", "n_scan_res": "Found, tap to use", "n_scan_none": "No accounts found in that text.",
        "n_media": "Image / video (optional, 30MB)", "n_rmimg": "Remove existing image/video", "n_rmimg_btn": "Remove image", "n_watch": "Watch video",
        "m_nbadfile": "File must be an image or video (jpg, png, webp, gif, mp4, webm, 3gp, mov).",
        "n_exp": "Account expiry date (optional, the app shows days left)", "n_exp_is": "Expires",
        "n_auto": "Accounts detected automatically on this VPS (expiry read straight from xray):",
        "nav_dev": "Devices", "dtitle": "Kancil Devices",
        "dsub": "Devices using the app. Block = the app on that device crashes by itself. Rooted devices: the owner picks the policy below, or blocks and allows one by one.",
        "d_total": "Total", "d_root": "Rooted", "d_blk": "Blocked", "d_f_all": "All", "d_f_root": "Rooted only", "d_f_nr": "Not rooted only", "d_f_blk": "Blocked only",
        "d_empty": "No devices. They appear when customers open the new app version.", "d_root_yes": "ROOTED", "d_root_maybe": "MAYBE ROOTED",
        "d_root_no": "not rooted", "d_blocked": "BLOCKED", "d_new": "NEW", "d_block": "Block", "d_unblock": "Unblock", "d_del": "Remove",
        "d_acc": "Accounts", "d_first": "First seen", "d_last": "Last seen", "d_app": "App", "d_sure_block": "Block this device? Its app will crash.",
        "d_sure_del": "Remove this device from the list?", "d_never": "just now", "d_min": "min ago", "d_hour": "h ago", "d_day": "d ago",
        "m_dblocked": "Device blocked. Its app crashes within seconds (or when opened).", "m_dunblocked": "Device unblocked.",
        "m_ddeleted": "Device removed from the list.",
        "d_cfg": "Root settings", "d_rd": "Detect root in the app (if off, the app does not check and the list shows not checked)",
        "d_pol": "Policy for rooted devices", "d_pol_allow": "Allow all (rooted devices are only shown in the list)",
        "d_pol_root": "Block ROOTED devices", "d_pol_maybe": "Block ROOTED and MAYBE ROOTED devices",
        "d_pol_note": "Devices you allowed or blocked one by one are not affected by this policy. Root detection is not perfect (hidden Magisk can slip through).",
        "d_save": "Save", "d_allow": "Allow", "d_reset": "Follow policy", "d_allowed": "ALLOWED", "d_by_pol": "root policy",
        "d_root_off": "root not checked", "m_dcfg": "Root settings saved.", "m_dreset": "Device follows the policy again.",
        "m_dallowed": "Device allowed.",
        "d_f_tool": "Magisk/KernelSU/USB debug", "d_k_mg": "MAGISK", "d_k_ks": "KERNELSU", "d_k_ap": "APATCH", "d_k_su": "SU",
        "d_k_bb": "BUSYBOX", "d_k_sw": "/SYSTEM WRITABLE",
        "d_k_usb": "USB DEBUG ON", "d_k_dev": "DEV OPTIONS ON", "d_k_wd": "WIRELESS DEBUG ON",
        "d_telco": "Carrier", "d_ip": "IP", "d_bat": "Battery", "d_loc": "Location", "d_loc_on": "ON", "d_loc_off": "OFF",
        "d_using": "Using server", "d_map": "Device map (approx. from IP)", "d_note": "Send note", "n_dv": "device",
        "d_uuid": "UUID/password", "d_hold": "Hold/Block UUID", "d_unhold": "Unhold", "d_hrs": "hours (0 = permanent)",
        "d_ublocked": "UUID BLOCKED", "d_uuid_sec": "Held/blocked UUIDs (accounts)",
        "d_uuid_add_ph": "UUID/password to hold/block", "d_uuid_add_btn": "Hold/Block",
        "d_uuid_none": "No UUID currently held/blocked.",
        "d_uuid_perm": "permanent", "d_uuid_left": "left",
        "m_uheld": "UUID held/blocked. Any device using this UUID will be blocked as usual.",
        "m_uunheld": "UUID unheld.",
    },
}


def esc(x):
    return html.escape(str(x), quote=True)


# ---------------------------------------------------------------- keadaan
def blank():
    return {"on": False, "v": 0, "loop": True, "shuffle": False, "dl": False, "songs": []}


def load():
    try:
        d = json.load(open(SONG_FILE))
    except Exception:
        return blank()
    if not isinstance(d, dict):
        return blank()
    songs = d.get("songs")
    if not isinstance(songs, list):
        songs = []
        if d.get("src"):
            songs = [{"type": d.get("type", "yt"), "src": d["src"], "title": d.get("title", "")}]
    clean = []
    for s in songs:
        if isinstance(s, dict) and s.get("src") and s.get("type") in ("yt", "url", "search"):
            clean.append({"type": s["type"], "src": str(s["src"])[:500], "title": str(s.get("title", ""))[:150]})
    try:
        v = int(d.get("v", 0))
    except (TypeError, ValueError):
        v = 0
    return {"on": bool(d.get("on")), "v": v, "loop": bool(d.get("loop", True)), "shuffle": bool(d.get("shuffle", False)),
            "dl": bool(d.get("dl", False)), "songs": clean[:MAX_SONGS]}


def save(d):
    d["v"] = int(d.get("v", 0)) + 1
    out = dict(d)
    out["ts"] = int(time.time())
    first = d["songs"][0] if d["songs"] else {}
    # salinan lagu pertama untuk app lama
    out["type"] = first.get("type", "yt")
    out["src"] = first.get("src", "")
    out["title"] = first.get("title", "")
    if not d["songs"]:
        out["on"] = False
        d["on"] = False
    tmp = SONG_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(out, f, ensure_ascii=False)
    os.replace(tmp, SONG_FILE)
    used = set()
    for s in d["songs"]:
        m = re.search(r"/f/([A-Za-z0-9._-]+)$", s["src"])
        if m:
            used.add(m.group(1))
    for old in os.listdir(FILES):
        if old not in used:
            try:
                os.remove(os.path.join(FILES, old))
            except OSError:
                pass


# ---------------------------------------------------------------- nota
UU_RX = re.compile(r"^[A-Za-z0-9._:@-]{4,80}$")


def uhash(u):
    """Cap jari UUID (32 hex). App hantar cap jari, bukan UUID, supaya UUID tak terdedah."""
    return hashlib.sha256(u.strip().lower().encode("utf-8")).hexdigest()[:32]


_xc = {"m": None, "d": {}}
XR_MARK = re.compile(r"^#(?:vl|vlg|vm|vmg|tr|trg) (\S+) (\d{4}-\d{2}-\d{2})\s*$")
XR_ID = re.compile(r'"(?:id|password)"\s*:\s*"([^"]{4,80})"')
DATE_RX = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def okdate(x):
    if not DATE_RX.match(x or ""):
        return False
    try:
        datetime.date.fromisoformat(x)
        return True
    except ValueError:
        return False


def xray_exp():
    """cap jari UUID -> tarikh tamat, dibaca terus dari config xray VPS ni (baris '#vl user 2026-12-31' dan baris klien selepasnya)."""
    return {h: v[0] for h, v in xray_info().items()}


def parse_account_lines(text):
    """Baca baris '#vl nama 2026-12-31' + baris id/password selepasnya, dari mana-mana teks (fail xray
    atau tampalan pemilik dari VPS lain). Pulangkan senarai (nama, tarikh_atau_kosong, uuid)."""
    out = []
    pend = None
    for line in (text or "").splitlines():
        if pend:
            mm = XR_ID.search(line)
            if mm:
                out.append((pend[0][:40], pend[1] if okdate(pend[1]) else "", mm.group(1)))
            pend = None
            continue
        mk = XR_MARK.match(line.strip())
        if mk:
            pend = (mk.group(1), mk.group(2))
    return out[:200]


def xray_info():
    """cap jari UUID -> (tarikh tamat, nama akaun), dibaca terus dari config xray VPS ni."""
    try:
        m = os.stat(XRAY_CFG).st_mtime
    except OSError:
        return {}
    if _xc["m"] == m:
        return _xc["d"]
    d = {}
    try:
        text = open(XRAY_CFG, errors="replace").read()
    except OSError:
        return {}
    for name, date, uuid in parse_account_lines(text):
        if date:
            d[uhash(uuid)] = (date, name)
    _xc["m"], _xc["d"] = m, d
    return d


# ---------------------------------------------------------------- peranti
devs = {}
dev_dirty = [False]
cfg = {"rd": 1, "pol": "allow"}
FIELD_RX = re.compile(r"[^\w .+/():-]")
ID32 = re.compile(r"^[0-9a-f]{32}$")


def clean(v, n=40):
    return FIELD_RX.sub("", str(v))[:n].strip()


def cfg_load():
    try:
        c = json.load(open(DEVCFG_FILE))
        cfg["rd"] = 0 if c.get("rd") == 0 else 1
        cfg["pol"] = c.get("pol") if c.get("pol") in ("allow", "root", "maybe") else "allow"
    except Exception:
        pass


def cfg_save():
    tmp = DEVCFG_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(cfg, f)
    os.chmod(tmp, 0o600)
    os.replace(tmp, DEVCFG_FILE)


uuid_blocks = {}   # uuid (password/id VLESS-VMess) -> {"until": epoch atau 0 = tetap, "since": epoch}
uuid_dirty = [False]


def uuid_load():
    try:
        d = json.load(open(UUID_FILE))
    except Exception:
        d = {}
    out = {}
    if isinstance(d, dict):
        for k, v in d.items():
            if isinstance(v, dict) and isinstance(k, str) and 1 <= len(k) <= 48:
                try:
                    out[k] = {"until": int(v.get("until") or 0), "since": int(v.get("since") or 0)}
                except (TypeError, ValueError):
                    pass
    uuid_blocks.clear()
    uuid_blocks.update(out)


def uuid_save():
    tmp = UUID_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(uuid_blocks, f)
    os.chmod(tmp, 0o600)
    os.replace(tmp, UUID_FILE)


def uuid_blocked(u):
    """UUID ni sedang di-hold/block? Buang sendiri kalau dah luput tempoh (simpan disk dibuat kemudian
    oleh dev_flusher - elak tulis fail dalam laluan panas setiap kali app report masuk)."""
    if not u:
        return False
    v = uuid_blocks.get(u)
    if v is None:
        return False
    if v["until"] and int(time.time()) > v["until"]:
        uuid_blocks.pop(u, None)
        uuid_dirty[0] = True
        return False
    return True


def uflush():
    with lock:
        if not uuid_dirty[0]:
            return
        uuid_dirty[0] = False
        data = json.dumps(uuid_blocks)
    tmp = UUID_FILE + ".tmp"
    with open(tmp, "w") as f:
        f.write(data)
    os.chmod(tmp, 0o600)
    os.replace(tmp, UUID_FILE)


def blocked(e):
    """Disekat? Pilihan pemilik (ov: 1 block, 2 benar) menang atas polisi root."""
    if e["ov"] == 1:
        return True
    if e["ov"] == 2:
        return False
    return (cfg["pol"] == "root" and e["x"] == 2) or (cfg["pol"] == "maybe" and e["x"] in (1, 2))


def dload():
    cfg_load()
    uuid_load()
    try:
        d = json.load(open(DEV_FILE))
    except Exception:
        d = {}
    out = {}
    if isinstance(d, dict):
        for k, e in d.items():
            if ID32.match(str(k)) and isinstance(e, dict):
                try:
                    out[k] = {"m": clean(e.get("m", "")), "b": clean(e.get("b", "")), "s": int(e.get("s") or 0), "r": clean(e.get("r", ""), 12),
                              # & 255 dulu potong bit baru (128 busybox, 256 system-writable) - lebarkan mask
                              # supaya flag baru ni x hilang senyap2 setiap kali server restart.
                              "x": min(3, max(0, int(e.get("x") or 0))), "k": int(e.get("k") or 0) & 0xFFFF, "v": clean(e.get("v", ""), 16),
                              "t": clean(e.get("t", ""), 30), "ip": clean(e.get("ip", ""), 46),
                              "cc": clean(e.get("cc", ""), 4), "bt": min(100, max(-1, int(e.get("bt") if e.get("bt") is not None else -1))),
                              "lo": 1 if e.get("lo") else 0,
                              "f": [h for h in (e.get("f") or []) if ID32.match(str(h))][:40],
                              "ah": clean(e.get("ah", ""), 80),
                              "au": clean(e.get("au", ""), 48),
                              "fs": int(e.get("fs") or 0), "ls": int(e.get("ls") or 0),
                              "ov": int(e["ov"]) if e.get("ov") in (0, 1, 2) else (1 if e.get("blk") else 0)}
                except (TypeError, ValueError):
                    pass
    devs.clear()
    devs.update(out)


def dflush():
    with lock:
        if not dev_dirty[0]:
            return
        dev_dirty[0] = False
        data = json.dumps(devs, ensure_ascii=False)
    tmp = DEV_FILE + ".tmp"
    with open(tmp, "w") as f:
        f.write(data)
    os.chmod(tmp, 0o600)
    os.replace(tmp, DEV_FILE)


def dev_flusher():
    while True:
        time.sleep(20)
        try:
            dflush()
        except Exception:
            pass
        try:
            uflush()
        except Exception:
            pass


def dev_report(f, ip=""):
    """Terima laporan app. Jawapan JSON: b = 1 kalau peranti disekat; rd = 1 kalau app patut kesan root; need = 1 kalau app patut hantar laporan penuh."""
    i = one(f, "i")
    if not ID32.match(i):
        return None
    now = int(time.time())
    full = bool(one(f, "m") or one(f, "x"))
    with lock:
        e = devs.get(i)
        if e is None:
            if not full:
                return {"b": 0, "rd": cfg["rd"], "need": 1}
            if len(devs) >= MAX_DEV:
                old = [k for k, v in devs.items() if v["ov"] != 1]
                if not old:
                    return {"b": 0, "rd": cfg["rd"]}
                devs.pop(min(old, key=lambda k: devs[k]["ls"]), None)
            e = devs[i] = {"m": "", "b": "", "s": 0, "r": "", "x": 0, "k": 0, "v": "", "t": "", "ip": "", "cc": "", "bt": -1, "lo": 0, "f": [], "ah": "", "au": "", "fs": now, "ls": now, "ov": 0}
        if full:
            e["m"], e["b"], e["r"], e["v"] = clean(one(f, "m")), clean(one(f, "b")), clean(one(f, "r"), 12), clean(one(f, "v"), 16)
            try:
                e["s"] = int(one(f, "s") or 0)
            except ValueError:
                e["s"] = 0
            xv = one(f, "x")
            e["x"] = 3 if xv == "3" else (2 if xv == "2" else (1 if xv == "1" else 0))
            try:
                # & 255 dulu potong bit baru (128 busybox, 256 system-writable) yg app Kancil
                # hantar skrg - lebarkan mask supaya flag baru ni x hilang senyap2.
                e["k"] = int(one(f, "k") or 0) & 0xFFFF
            except ValueError:
                e["k"] = 0
            e["t"] = clean(one(f, "t"), 30)
            e["cc"] = clean(one(f, "cc"), 4)
            try:
                e["bt"] = min(100, max(-1, int(one(f, "bt") or -1)))
            except ValueError:
                e["bt"] = -1
            e["lo"] = 1 if one(f, "lo") == "1" else 0
            e["f"] = [h for h in one(f, "f").lower().split(",") if ID32.match(h)][:40]
            # "ah" = host:port server yg AKTIF dalam app sekarang (bukan uuid/password, bukan rahsia) —
            # supaya owner nampak device ni betul2 sambung ke VPS/server mana, walaupun config tu bukan
            # account yg owner kenal (selesaikan kekeliruan "ikut VPS lain").
            e["ah"] = clean(one(f, "ah"), 80)
            # "au" = UUID/password profile VLESS/VMess/Trojan yg AKTIF skrg — bantu pemilik padan config ni
            # dgn akaun sendiri, ATAU hold/block akaun yg dikesan dikongsi/bocor (lihat uuid_blocks).
            e["au"] = clean(one(f, "au"), 48)
        if ip:
            e["ip"] = clean(ip, 46)
        e["ls"] = now
        dev_dirty[0] = True
        return {"b": 1 if (blocked(e) or uuid_blocked(e["au"])) else 0, "rd": cfg["rd"]}


def dev_names(e):
    info = xray_info()
    names = []
    for h in e["f"]:
        n = info.get(h, ("", ""))[1]
        if n and n not in names:
            names.append(n)
    return names[:4]


MEDIA_URL_RX = re.compile(r"^https?://[^\s\"'<>]{1,300}$")


def media_of(e):
    """(url, jenis) yang sah daripada entri nota, atau ("", "") kalau tiada/tak sah."""
    img = str(e.get("img", ""))
    ik = str(e.get("ik", ""))
    if ik in ("i", "v") and MEDIA_URL_RX.match(img):
        return img, ik
    return "", ""


def nblank():
    return {"all": None, "list": []}


def nload():
    try:
        d = json.load(open(NOTE_FILE))
    except Exception:
        return nblank()
    if not isinstance(d, dict):
        return nblank()
    a = d.get("all")
    alln = None
    if isinstance(a, dict):
        img, ik = media_of(a)
        if str(a.get("t", "")).strip() or img:
            alln = {"t": str(a.get("t", ""))[:MAX_NOTE_LEN], "ts": int(a.get("ts") or 0), "img": img, "ik": ik}
    out = []
    for e in d.get("list") or []:
        if not isinstance(e, dict) or not UU_RX.match(str(e.get("u", ""))):
            continue
        x = str(e.get("x", "")) if okdate(str(e.get("x", ""))) else ""
        t = str(e.get("t", "")).strip()[:MAX_NOTE_LEN]
        img, ik = media_of(e)
        if t or x or img:
            u = str(e["u"]).strip().lower()
            # dv=1: [u] ialah cap jari PERANTI sendiri (ID32, bukan UUID) - target terus tanpa hash
            # lagi, supaya peranti yg x pakai UUID/config drpd pemilik pun boleh kena nota.
            dv = 1 if (e.get("dv") == 1 and ID32.match(u)) else 0
            h = u if dv else uhash(u)
            out.append({"u": u, "h": h, "dv": dv, "n": str(e.get("n", ""))[:40], "t": t, "x": x, "img": img, "ik": ik, "ts": int(e.get("ts") or 0)})
    return {"all": alln, "list": out[:MAX_NOTES]}


def nsave(d):
    tmp = NOTE_FILE + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"all": d["all"], "list": [{k: e.get(k, 0 if k == "dv" else "") for k in ("u", "n", "t", "x", "img", "ik", "ts", "dv")} for e in d["list"]]}, f, ensure_ascii=False)
    os.chmod(tmp, 0o600)
    os.replace(tmp, NOTE_FILE)


def nota_for(hs):
    """Nota untuk semua + nota yang padan dengan cap jari [hs]. Tak pernah pulangkan UUID."""
    d = nload()
    want = {h for h in hs if re.fullmatch(r"[0-9a-f]{32}", h)}
    mine = sorted(({"t": e["t"], "img": e["img"], "ik": e["ik"], "ts": e["ts"]} for e in d["list"] if e["h"] in want and (e["t"] or e["img"])), key=lambda x: -x["ts"])
    auto = xray_exp()
    ex = {h: auto[h] for h in want if h in auto}
    for e in d["list"]:  # tarikh yang pemilik taip menggantikan yang dibaca automatik
        if e["h"] in want and e["x"]:
            ex[e["h"]] = e["x"]
    a = d["all"]
    return {"all": a["t"] if a else "", "aimg": a["img"] if a else "", "aik": a["ik"] if a else "",
            "ats": a["ts"] if a else 0, "mine": mine[:5], "exp": sorted(set(ex.values()))[:10]}


def save_media(f, mkurl):
    """Upload (borang [f], medan "f"). Pulangkan (url, jenis) atau ("", "") kalau tiada/tak sah fail."""
    up = f.get("f", [None])[0]
    if not isinstance(up, tuple) or not up[1]:
        return "", "", None
    fn, data = up
    ext = os.path.splitext(fn or "")[1].lower()
    if ext not in MEDIA:
        return "", "", "nbadfile"
    name = secrets.token_hex(6) + ext
    with open(os.path.join(FILES, name), "wb") as w:
        w.write(data)
    return mkurl(name), ("v" if ext in VIDEO else "i"), None


def nact(d, f, a, mkurl):
    """Ubah nota [d] ikut tindakan [a]. Pulangkan (kod mesej, bilangan)."""
    now = int(time.time())
    img, ik, err = save_media(f, mkurl)
    if err:
        return err, 0
    rmimg = one(f, "rmimg") == "1"
    if a == "all":
        txt = one(f, "t").strip()[:MAX_NOTE_LEN]
        cur = d["all"] or {}
        if not img and not rmimg:
            img, ik = cur.get("img", ""), cur.get("ik", "")
        d["all"] = {"t": txt, "ts": now, "img": img, "ik": ik} if (txt or img) else None
        return ("nsaved" if (txt or img) else "nremoved"), 0
    if a == "add":
        txt = one(f, "t").strip()[:MAX_NOTE_LEN]
        xd = one(f, "x").strip()
        if xd and not okdate(xd):
            return "nbad", 0
        idx = {e["h"]: e for e in d["list"]}
        n = 0
        for line in one(f, "u").splitlines():
            parts = line.strip().split(None, 1)
            if not parts:
                continue
            raw = parts[0].lower()
            if ID32.match(raw):
                # cap jari PERANTI terus (bukan UUID) - boleh target walaupun peranti ni
                # guna config/UUID yg bukan drpd pemilik (x kena recognize sbg akaun sendiri).
                u, h, dv = raw, raw, 1
            elif UU_RX.match(parts[0]):
                u = parts[0].lower()
                h, dv = uhash(u), 0
            else:
                continue
            name = parts[1].strip()[:40] if len(parts) > 1 else ""
            if h in idx:
                e = idx[h]
                if txt:
                    e["t"], e["ts"] = txt, now
                if xd:
                    e["x"] = xd
                if name:
                    e["n"] = name
                if img:
                    e["img"], e["ik"] = img, ik
                elif rmimg:
                    e["img"], e["ik"] = "", ""
                e["dv"] = dv
            else:
                if len(d["list"]) >= MAX_NOTES:
                    return ("nfull", n) if n == 0 else ("nadded", n)
                e = {"u": u, "h": h, "n": name, "t": txt, "x": xd, "img": img, "ik": ik, "ts": now, "dv": dv}
                d["list"].append(e)
                idx[h] = e
            n += 1
        if (not txt and not xd and not img) or n == 0:
            return "nbad", 0
        return "nadded", n
    if a.startswith("delimg:"):
        h = a[7:]
        for e in d["list"]:
            if e["h"] == h:
                e["img"], e["ik"] = "", ""
        return "nremoved", 0
    if a.startswith("del:"):
        h = a[4:]
        d["list"] = [e for e in d["list"] if e["h"] != h]
        return "nremoved", 0
    if a == "clear":
        d["list"] = []
        return "ncleared", 0
    return "nsaved", 0


# ---------------------------------------------------------------- YouTube
YT_KEY = "AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8"  # kunci awam klien web YouTube
ID_RX = re.compile(r"^[A-Za-z0-9_-]{11}$")


def http_get(url, timeout=8, limit=3_000_000, data=None, headers=None):
    h = {"User-Agent": UA, "Accept-Language": "en-US,en;q=0.9", "Cookie": "CONSENT=YES+cb; SOCS=CAI"}
    h.update(headers or {})
    req = urllib.request.Request(url, data=data, headers=h)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read(limit).decode("utf-8", "replace")


_geo_cache = None
_geo_lock = threading.Lock()
PRIV_IP_RX = re.compile(r"^(127\.|10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|::1$|f[cd])")


def _geo_load():
    global _geo_cache
    if _geo_cache is None:
        try:
            _geo_cache = json.load(open(GEO_FILE))
        except Exception:
            _geo_cache = {}
    return _geo_cache


def _geo_save():
    try:
        tmp = GEO_FILE + ".tmp"
        json.dump(_geo_cache, open(tmp, "w"))
        os.replace(tmp, GEO_FILE)
    except Exception:
        pass


def geoip(ip):
    """Anggaran lokasi (city-level) drpd IP awam guna geoIP pihak ketiga (ip-api.com) — bukan GPS,
    tiada apa2 dikumpul drpd app. IP peranti memang dah direkod (medan 'ip' sedia ada); fungsi ni
    cuma cari kasar kedudukan IP tu utk paparan peta, dengan cache supaya tak query berulang-ulang."""
    if not ip or PRIV_IP_RX.match(ip):
        return None
    with _geo_lock:
        c = _geo_load()
        hit = c.get(ip)
        if hit and (time.time() - hit.get("_t", 0)) < 14 * 86400:
            return hit or None
        try:
            raw = http_get("http://ip-api.com/json/%s?fields=status,lat,lon,city,country" % urllib.parse.quote(ip, safe=""), timeout=4)
            j = json.loads(raw)
        except Exception:
            j = {}
        if j.get("status") == "success" and j.get("lat") is not None:
            hit = {"lat": j["lat"], "lon": j["lon"], "city": j.get("city", ""), "country": j.get("country", ""), "_t": time.time()}
        else:
            hit = {"_t": time.time()}
        c[ip] = hit
        _geo_save()
        return hit if "lat" in hit else None


def yt_ctx():
    return {"client": {"clientName": "WEB", "clientVersion": "2.20250101.00.00", "hl": "en", "gl": "MY"}}


def yt_api(endpoint, payload):
    body = json.dumps(dict(payload, context=yt_ctx())).encode()
    raw = http_get("https://www.youtube.com/youtubei/v1/%s?prettyPrint=false&key=%s" % (endpoint, YT_KEY), 9, 4_000_000, body,
                   {"Content-Type": "application/json", "Origin": "https://www.youtube.com",
                    "X-Youtube-Client-Name": "1", "X-Youtube-Client-Version": "2.20250101.00.00"})
    return json.loads(raw)


def ytdlp_flat(target, timeout):
    exe = shutil.which("yt-dlp")
    if not exe:
        return []
    try:
        out = subprocess.run([exe, "--flat-playlist", "-J", target], capture_output=True, timeout=timeout)
        j = json.loads(out.stdout.decode("utf-8", "replace"))
    except Exception:
        return []
    res = []
    for e in j.get("entries", []):
        if ID_RX.match(str(e.get("id", ""))):
            d = int(e.get("duration") or 0)
            res.append({"id": e["id"], "title": str(e.get("title", ""))[:150], "by": str(e.get("uploader") or "")[:60],
                        "dur": ("%d:%02d" % (d // 60, d % 60)) if d else ""})
    return res


def initial_data(htm):
    m = re.search(r"var ytInitialData\s*=\s*(\{.*?\});\s*</script>", htm, re.S)
    if not m:
        return None
    try:
        return json.loads(m.group(1))
    except ValueError:
        return None


def walk(o, key, out):
    if isinstance(o, dict):
        for k, v in o.items():
            if k == key and isinstance(v, dict):
                out.append(v)
            else:
                walk(v, key, out)
    elif isinstance(o, list):
        for v in o:
            walk(v, key, out)


def txt(x):
    if not isinstance(x, dict):
        return ""
    if x.get("simpleText"):
        return str(x["simpleText"])
    r = x.get("runs")
    if isinstance(r, list):
        return "".join(str(i.get("text", "")) for i in r if isinstance(i, dict))
    return ""


def parse_videos(data, key="videoRenderer", limit=15):
    vs = []
    walk(data, key, vs)
    out, seen = [], set()
    for v in vs:
        vid = v.get("videoId")
        if not isinstance(vid, str) or not re.fullmatch(r"[A-Za-z0-9_-]{11}", vid) or vid in seen:
            continue
        dur = txt(v.get("lengthText"))
        if not dur:
            continue  # siaran langsung / tiada tempoh
        seen.add(vid)
        by = txt(v.get("ownerText") or v.get("shortBylineText") or v.get("longBylineText"))
        out.append({"id": vid, "title": txt(v.get("title"))[:150] or vid, "by": by[:60], "dur": dur})
        if len(out) >= limit:
            break
    return out


def yt_search(q, limit=15):
    """Cari video: API dalaman YouTube, kemudian halaman carian, kemudian yt-dlp kalau ada."""
    q = q.strip()[:120]
    if not q:
        return []
    try:
        vs = parse_videos(yt_api("search", {"query": q, "params": "EgIQAQ=="}), "videoRenderer", limit)
        if vs:
            return vs
    except Exception:
        pass
    try:
        u = "https://www.youtube.com/results?search_query=" + urllib.parse.quote(q) + "&sp=EgIQAQ%3D%3D&hl=en"
        d = initial_data(http_get(u))
        vs = parse_videos(d, "videoRenderer", limit) if d else []
        if vs:
            return vs
    except Exception:
        pass
    return ytdlp_flat("ytsearch%d:%s" % (limit, q), 40)[:limit]


def yt_playlist(lid, limit=50):
    try:
        vs = parse_videos(yt_api("browse", {"browseId": "VL" + lid}), "playlistVideoRenderer", limit)
        if vs:
            return vs
    except Exception:
        pass
    try:
        d = initial_data(http_get("https://www.youtube.com/playlist?list=" + urllib.parse.quote(lid) + "&hl=en"))
        vs = parse_videos(d, "playlistVideoRenderer", limit) if d else []
        if vs:
            return vs
    except Exception:
        pass
    return ytdlp_flat("https://www.youtube.com/playlist?list=" + lid, 60)[:limit]


def yt_title(vid):
    try:
        q = "https://www.youtube.com/oembed?format=json&url=" + urllib.parse.quote("https://www.youtube.com/watch?v=" + vid, safe="")
        return json.loads(http_get(q, 5, 100000)).get("title", "")[:150]
    except Exception:
        return ""


YT_ID = re.compile(r"(?:[?&]v=|youtu\.be/|shorts/|embed/|live/)([A-Za-z0-9_-]{11})")


def classify(line):
    s = line.strip()
    if not s:
        return None
    m = YT_ID.search(s)
    if m:
        return ("yt", m.group(1))
    if "youtu" in s:
        p = re.search(r"[?&]list=([A-Za-z0-9_-]{10,})", s)
        if p:
            return ("pl", p.group(1))
    if re.fullmatch(r"[A-Za-z0-9_-]{11}", s) and re.search(r"[0-9_-]", s):
        return ("yt", s)
    if s.startswith(("http://", "https://")):
        return ("url", s)
    return ("q", s)


def name_of_url(u):
    p = urllib.parse.unquote(urllib.parse.urlparse(u).path.rsplit("/", 1)[-1])
    return os.path.splitext(p)[0][:80] or "Lagu"


def songs_from_lines(text, room):
    """Tukar baris pautan / nama kepada senarai lagu (paling banyak [room])."""
    items = []
    for line in text.splitlines()[:30]:
        c = classify(line)
        if c:
            items.append(c)
    out = []
    with ThreadPoolExecutor(6) as ex:
        futs = []
        for kind, val in items:
            if kind == "yt":
                futs.append(("yt", val, ex.submit(yt_title, val)))
            elif kind == "pl":
                futs.append(("pl", val, ex.submit(yt_playlist, val)))
            elif kind == "q":
                futs.append(("q", val, ex.submit(yt_search, val, 1)))
            else:
                futs.append(("url", val, None))
        for kind, val, fut in futs:
            if kind == "yt":
                out.append({"type": "yt", "src": val, "title": fut.result() or val})
            elif kind == "pl":
                for v in fut.result():
                    out.append({"type": "yt", "src": v["id"], "title": v["title"]})
            elif kind == "q":
                r = fut.result()
                if r:
                    out.append({"type": "yt", "src": r[0]["id"], "title": r[0]["title"]})
            else:
                out.append({"type": "url", "src": val, "title": name_of_url(val)})
    return out[:room]


# ---------------------------------------------------------------- borang
def parse_form(ct, body):
    if ct.startswith("multipart/form-data"):
        msg = BytesParser(policy=HTTP).parsebytes(b"Content-Type: " + ct.encode() + b"\r\n\r\n" + body)
        out = {}
        for part in msg.iter_parts():
            name = part.get_param("name", header="content-disposition")
            if not name:
                continue
            fn = part.get_filename()
            data = part.get_payload(decode=True) or b""
            val = (fn, data) if fn is not None else data.decode("utf-8", "replace")
            out.setdefault(name, []).append(val)
        return out
    q = urllib.parse.parse_qs(body.decode("utf-8", "replace"), keep_blank_values=True)
    return {k: list(v) for k, v in q.items()}


def one(f, k, d=""):
    v = f.get(k)
    return v[0] if v else d


# ---------------------------------------------------------------- HTML
CSS = """body{margin:0;background:#0b0805;color:#ffd9a0;font:16px/1.5 system-ui,sans-serif}
main{max-width:560px;margin:0 auto;padding:16px}h1{font-size:22px;color:#ffb347;margin:0}
h2{font-size:17px;color:#ffb347;margin:22px 0 8px}.s{color:#c79a57;font-size:14px;margin:4px 0 0}
.card{background:#181108;border:1px solid #4a3418;border-radius:12px;padding:12px;margin-top:10px}
select,input[type=text],input[type=password],textarea,input[type=file]{width:100%;box-sizing:border-box;padding:12px;border-radius:10px;border:1px solid #4a3418;background:#120d06;color:#ffd9a0;font-size:16px}
textarea{min-height:110px}button{padding:11px 14px;border:0;border-radius:10px;background:#ffb347;color:#0b0805;font-size:15px;font-weight:700;margin-top:10px}
button.x{background:#6b2a1a;color:#ffd9a0;margin:0}button.g{background:#2b1e0f;color:#ffd9a0;border:1px solid #4a3418;margin:0;padding:8px 11px}
.r{display:flex;gap:8px;align-items:center;padding:8px 0;border-top:1px solid #2b1e0f}.r:first-child{border-top:0}
.i{width:24px;color:#c79a57}.t{flex:1;min-width:0}.t b{display:block;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.t small{color:#c79a57}.b{display:flex;gap:6px}.m{background:#2a1d0e;border:1px solid #8a6a3a;padding:10px 12px;border-radius:10px;margin-top:12px}
.lg{float:right;font-size:14px}.lg a{color:#c79a57;text-decoration:none;margin-left:10px}
a.nv{display:inline-block;margin-top:12px;margin-right:14px;color:#ffb347;font-weight:700;text-decoration:none}
.bd{display:inline-block;padding:2px 8px;border-radius:8px;font-size:12px;font-weight:700;margin-right:6px;background:#2b1e0f;color:#c79a57}
.bd.rt{background:#7a4a10;color:#ffe0a8}.bd.bl{background:#8a2a1a;color:#ffe0d8}.bd.nw{background:#1f4a2a;color:#d8ffe0}
a.fl{color:#c79a57;margin-right:12px}a.fl.on{color:#ffb347;font-weight:700}
.nt{white-space:pre-wrap;word-break:break-word;color:#ffd9a0}
img{width:64px;height:48px;border-radius:6px;object-fit:cover;background:#2b1e0f}label.c{display:flex;gap:10px;align-items:center;margin:8px 0}
label.c input{width:20px;height:20px}.row2{display:flex;gap:8px}.row2 input{flex:1}.row2 button{margin-top:0}"""


def page(lang, body, authed=False, path="/admin", tk="title", sk="sub"):
    t = T[lang]
    other = "en" if lang == "ms" else "ms"
    top = '<div class="lg"><a href="%s?l=%s">%s</a>%s</div>' % (
        path, other, "English" if lang == "ms" else "Bahasa Melayu",
        ('<a href="/logout">%s</a>' % esc(t["logout"])) if authed else "")
    return ('<!doctype html><html lang="%s"><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width,initial-scale=1"><title>%s</title><style>%s</style></head>'
            '<body><main>%s<h1>%s</h1><p class="s">%s</p>%s</main></body></html>') % (
        lang, esc(t[tk]), CSS, top, esc(t[tk]), esc(t[sk]), body)


def navbar(lang, cur):
    t = T[lang]
    items = (("songs", "/admin", t["nav_songs"]), ("notes", "/admin/nota", t["nav_notes"]), ("dev", "/admin/dev", t["nav_dev"]))
    return "".join('<a class="nv" href="%s"%s>%s</a>' % (u, ' style="color:#ffd9a0"' if k == cur else "", esc(n)) for k, u, n in items if k != cur)


def msg_text(lang, code, n):
    t = T[lang]
    if code == "added":
        return "%s %s" % (n, t["m_added"])
    if code == "nadded":
        return "%s %s" % (n, t["m_nadded"])
    return t.get("m_" + code, "")


def login_html(lang, m=""):
    t = T[lang]
    return page(lang, ('<div class="m">%s</div>' % esc(m) if m else "") +
                '<form class="card" method="post" action="/login"><label>%s</label>'
                '<input type="password" name="password" autocomplete="current-password" required autofocus>'
                '<button type="submit">%s</button></form>' % (esc(t["pass"]), esc(t["login"])))


def kind_label(lang, s):
    t = T[lang]
    return {"yt": t["yt"], "url": t["url"], "search": t["search_t"]}.get(s["type"], s["type"])


def dash_html(lang, st, q="", results=None, m=""):
    t = T[lang]
    h = []
    h.append(navbar(lang, "songs"))
    if m:
        h.append('<div class="m">%s</div>' % esc(m))
    h.append('<div class="card"><b>%s:</b> %s &middot; %d %s &middot; %s %d</div>' % (
        esc(t["now"]), esc(t["on"] if st["on"] and st["songs"] else t["off"]), len(st["songs"]), esc(t["n_songs"]),
        esc(t["ver"]), st["v"]))
    # senarai
    h.append("<h2>%s</h2>" % esc(t["playlist"]))
    h.append('<form class="card" method="post" action="/do"><input type="hidden" name="flags" value="1">')
    if not st["songs"]:
        h.append('<p class="s">%s</p>' % esc(t["empty"]))
    for i, s in enumerate(st["songs"]):
        label = s["title"] or s["src"]
        h.append('<div class="r"><div class="i">%d</div><div class="t"><b>%s</b><small>%s</small></div><div class="b">'
                 '<button class="g" name="a" value="up:%d" title="%s">&uarr;</button>'
                 '<button class="g" name="a" value="down:%d" title="%s">&darr;</button>'
                 '<button class="x" name="a" value="del:%d">%s</button></div></div>' % (
                     i + 1, esc(label), esc(kind_label(lang, s)), i, esc(t["up"]), i, esc(t["down"]), i, esc(t["del"])))
    h.append('<label class="c"><input type="checkbox" name="aktif" value="1"%s>%s</label>' % (" checked" if st["on"] else "", esc(t["active"])))
    h.append('<label class="c"><input type="checkbox" name="ulang" value="1"%s>%s</label>' % (" checked" if st["loop"] else "", esc(t["loop"])))
    h.append('<label class="c"><input type="checkbox" name="rawak" value="1"%s>%s</label>' % (" checked" if st["shuffle"] else "", esc(t["shuffle"])))
    h.append('<label class="c"><input type="checkbox" name="muat" value="1"%s>%s</label>' % (" checked" if st["dl"] else "", esc(t["dl"])))
    h.append('<button type="submit" name="a" value="set">%s</button> ' % esc(t["save"]))
    if st["songs"]:
        h.append('<button class="x" style="margin-top:10px" type="submit" name="a" value="clear" onclick="return confirm(\'%s\')">%s</button>' % (
            esc(t["sure"]).replace("'", ""), esc(t["clear"])))
    h.append("</form>")
    # cari
    h.append("<h2>%s</h2>" % esc(t["search"]))
    h.append('<form class="card" method="get" action="/admin"><div class="row2"><input type="text" name="q" value="%s" placeholder="%s">'
             '<button type="submit">%s</button></div></form>' % (esc(q), esc(t["search_ph"]), esc(t["search_btn"])))
    if q:
        h.append("<h2>%s</h2>" % esc(t["results"]))
        if not results:
            h.append('<div class="card s">%s</div>' % esc(t["no_results"]))
        else:
            h.append('<form class="card" method="post" action="/do"><input type="hidden" name="a" value="add">')
            for v in results:
                h.append('<label class="r"><input type="checkbox" name="pick" value="%s" style="width:22px;height:22px">'
                         '<img loading="lazy" src="https://i.ytimg.com/vi/%s/default.jpg" alt=""><span class="t"><b>%s</b>'
                         '<small>%s &middot; %s</small></span><input type="hidden" name="t_%s" value="%s"></label>' % (
                             esc(v["id"]), esc(v["id"]), esc(v["title"]), esc(v["by"]), esc(v["dur"]), esc(v["id"]), esc(v["title"])))
            h.append('<button type="submit">%s</button></form>' % esc(t["pick_add"]))
    # pautan
    h.append("<h2>%s</h2>" % esc(t["links"]))
    h.append('<form class="card" method="post" action="/do"><input type="hidden" name="a" value="addlinks">'
             '<textarea name="links" placeholder="%s"></textarea><button type="submit">%s</button></form>' % (esc(t["links_ph"]), esc(t["add"])))
    # upload
    h.append("<h2>%s</h2>" % esc(t["upload"]))
    h.append('<form class="card" method="post" action="/do" enctype="multipart/form-data"><input type="hidden" name="a" value="upload">'
             '<input type="file" name="fail" accept="audio/*" required><button type="submit">%s</button></form>' % esc(t["upload_btn"]))
    return page(lang, "".join(h), True)


def ago(lang, sec):
    t = T[lang]
    if sec < 90:
        return t["d_never"]
    if sec < 3600 * 2:
        return "%d %s" % (sec // 60, t["d_min"])
    if sec < 86400 * 2:
        return "%d %s" % (sec // 3600, t["d_hour"])
    return "%d %s" % (sec // 86400, t["d_day"])


def dur_txt(sec):
    """Tempoh ringkas tanpa label 'lalu'/'ago' - untuk baki masa (bukan masa lampau)."""
    sec = max(0, sec)
    if sec < 3600:
        return "%d min" % max(1, sec // 60)
    if sec < 86400:
        return "%d j" % (sec // 3600)
    return "%d h" % (sec // 86400)


def dev_html(lang, filt="all", m=""):
    t = T[lang]
    now = int(time.time())
    with lock:
        items = [dict(e, id=k) for k, e in devs.items()]
    n_root = sum(1 for e in items if e["x"] in (1, 2))
    n_blk = sum(1 for e in items if blocked(e))
    if filt == "root":
        items = [e for e in items if e["x"] in (1, 2)]
    elif filt == "nr":
        items = [e for e in items if e["x"] not in (1, 2)]
    elif filt == "blk":
        items = [e for e in items if blocked(e)]
    elif filt == "tool":
        items = [e for e in items if e["k"]]
    items.sort(key=lambda e: -e["ls"])
    geo_pts = []
    for e in items[:300]:
        g = geoip(e["ip"]) if e["ip"] else None
        if g:
            ttl = " ".join(x for x in (e["b"], e["m"]) if x) or e["id"][:8]
            geo_pts.append({"lat": g["lat"], "lon": g["lon"], "t": ttl, "c": g.get("city") or g.get("country") or ""})
    h = [navbar(lang, "dev")]
    if m:
        h.append('<div class="m">%s</div>' % esc(m))
    h.append('<div class="card"><b>%s:</b> %d &middot; <b>%s:</b> %d &middot; <b>%s:</b> %d</div>' % (
        esc(t["d_total"]), len(devs), esc(t["d_root"]), n_root, esc(t["d_blk"]), n_blk))
    if geo_pts:
        h.append('<div class="card s">%s</div><div id="dmap" class="card" style="height:260px;padding:0;overflow:hidden"></div>'
                  '<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css">'
                  '<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>'
                  '<script>(function(){var pts=%s;var m0=L.map("dmap").setView([pts[0].lat,pts[0].lon],4);'
                  'L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",{maxZoom:18,attribution:"&copy; OpenStreetMap"}).addTo(m0);'
                  'var grp=[];pts.forEach(function(p){var mk=L.marker([p.lat,p.lon]).addTo(m0).bindPopup(p.t+(p.c?(" &middot; "+p.c):""));grp.push(mk);});'
                  'if(grp.length>1){m0.fitBounds(L.featureGroup(grp).getBounds().pad(0.3));}'
                  '})();</script>' % (esc(t["d_map"]), json.dumps(geo_pts)))
    sel = lambda v: " selected" if cfg["pol"] == v else ""
    h.append('<form class="card" method="post" action="/devdo"><input type="hidden" name="a" value="cfg"><b>%s</b>'
             '<label class="c"><input type="checkbox" name="rd" value="1"%s>%s</label><label>%s</label>'
             '<select name="pol"><option value="allow"%s>%s</option><option value="root"%s>%s</option><option value="maybe"%s>%s</option></select>'
             '<p class="s">%s</p><button type="submit">%s</button></form>' % (
                 esc(t["d_cfg"]), " checked" if cfg["rd"] else "", esc(t["d_rd"]), esc(t["d_pol"]),
                 sel("allow"), esc(t["d_pol_allow"]), sel("root"), esc(t["d_pol_root"]), sel("maybe"), esc(t["d_pol_maybe"]),
                 esc(t["d_pol_note"]), esc(t["d_save"])))
    h.append('<form class="card" method="post" action="/devdo"><b>%s</b>'
             '<input type="text" name="uuidtxt" placeholder="%s" style="width:100%%;margin:4px 0">'
             '<input type="number" name="hrs" value="24" min="0" style="width:70px" title="%s">'
             '<button class="x" type="submit" name="a" value="holduuid:_form_">%s</button></form>' % (
                 esc(t["d_uuid_sec"]), esc(t["d_uuid_add_ph"]), esc(t["d_hrs"]), esc(t["d_uuid_add_btn"])))
    if uuid_blocks:
        rows = []
        for u, v in sorted(uuid_blocks.items(), key=lambda kv: -kv[1]["since"]):
            left = ("%s %s" % (dur_txt(v["until"] - now), esc(t["d_uuid_left"]))) if v["until"] else esc(t["d_uuid_perm"])
            rows.append('<div class="r"><code>%s</code> <small>(%s)</small> '
                        '<button class="g" name="a" value="unholduuid:%s">%s</button></div>' % (
                            esc(u), left, esc(u), esc(t["d_unhold"])))
        h.append('<form class="card" method="post" action="/devdo">%s</form>' % "".join(rows))
    else:
        h.append('<div class="card s">%s</div>' % esc(t["d_uuid_none"]))
    h.append('<p>%s</p>' % "".join('<a class="fl%s" href="/admin/dev?f=%s">%s</a>' % (" on" if filt == k else "", k, esc(t[lbl]))
                                    for k, lbl in (("all", "d_f_all"), ("root", "d_f_root"), ("nr", "d_f_nr"), ("blk", "d_f_blk"), ("tool", "d_f_tool"))))
    if not items:
        h.append('<div class="card s">%s</div>' % esc(t["d_empty"]))
    for e in items[:300]:
        title = " ".join(x for x in (e["b"], e["m"]) if x) or "?"
        sub = ("Android %s" % e["r"]) if e["r"] else ""
        badges = ""
        isb = blocked(e)
        uheld = uuid_blocked(e.get("au", ""))
        if isb:
            badges += '<span class="bd bl">%s%s</span>' % (esc(t["d_blocked"]), (" (%s)" % esc(t["d_by_pol"])) if e["ov"] == 0 else "")
        elif e["ov"] == 2:
            badges += '<span class="bd nw">%s</span>' % esc(t["d_allowed"])
        if uheld:
            badges += '<span class="bd bl">%s</span>' % esc(t["d_ublocked"])
        if e["x"] == 3:
            badges += '<span class="bd">%s</span>' % esc(t["d_root_off"])
        elif e["x"] == 2:
            badges += '<span class="bd rt">%s</span>' % esc(t["d_root_yes"])
        elif e["x"] == 1:
            badges += '<span class="bd rt">%s</span>' % esc(t["d_root_maybe"])
        else:
            badges += '<span class="bd">%s</span>' % esc(t["d_root_no"])
        for bit, key in ((1, "d_k_mg"), (2, "d_k_ks"), (4, "d_k_ap"), (64, "d_k_su"), (128, "d_k_bb"), (256, "d_k_sw")):
            if e["k"] & bit:
                badges += '<span class="bd rt">%s</span>' % esc(t[key])
        for bit, key in ((8, "d_k_usb"), (32, "d_k_wd"), (16, "d_k_dev")):
            if e["k"] & bit:
                badges += '<span class="bd">%s</span>' % esc(t[key])
        if now - e["fs"] < 86400:
            badges += '<span class="bd nw">%s</span>' % esc(t["d_new"])
        names = dev_names(e)
        acc = ('<br><small>%s: %s</small>' % (esc(t["d_acc"]), esc(", ".join(names)))) if names else ""
        extra2 = []
        if e["t"]:
            extra2.append("%s: %s" % (esc(t["d_telco"]), esc(e["t"])))
        if e["ip"]:
            extra2.append("%s: %s" % (esc(t["d_ip"]), esc(e["ip"])))
        if e.get("ah"):
            extra2.append("%s: %s" % (esc(t["d_using"]), esc(e["ah"])))
        if e.get("au"):
            extra2.append("%s: <code>%s</code>" % (esc(t["d_uuid"]), esc(e["au"])))
        if e["bt"] >= 0:
            extra2.append("%s: %d%%" % (esc(t["d_bat"]), e["bt"]))
        extra2.append("%s: %s" % (esc(t["d_loc"]), esc(t["d_loc_on"] if e["lo"] else t["d_loc_off"])))
        if e["cc"]:
            extra2.append(esc(e["cc"].upper()))
        acc += ("<br><small>%s</small>" % " &middot; ".join(extra2)) if extra2 else ""
        btn = ('<button class="g" name="a" value="allow:%s">%s</button>' % (e["id"], esc(t["d_allow"]))) if isb else (
            '<button class="x" name="a" value="block:%s" onclick="return confirm(\'%s\')">%s</button>' % (
                e["id"], esc(t["d_sure_block"]).replace("'", ""), esc(t["d_block"])))
        if e["ov"] != 0:
            btn += ' <button class="g" name="a" value="reset:%s">%s</button>' % (e["id"], esc(t["d_reset"]))
        # pautan "Hantar nota" sentiasa ada (bukan hanya bila "au" ada) - target ikut cap jari
        # peranti [e["id"]] sendiri, supaya boleh nota peranti walaupun x pakai UUID pemilik.
        btn += (' <a href="/admin/nota?u=%s&n=%s" style="background:#2b1e0f;color:#ffd9a0;border:1px solid #4a3418;'
                'padding:8px 11px;border-radius:10px;text-decoration:none;display:inline-block;font-size:15px">%s</a>') % (
            esc(e["id"]), esc((e["b"] or e["m"])[:40]), esc(t["d_note"]))
        if e.get("au"):
            if uheld:
                btn += ' <button class="g" name="a" value="unholduuid:%s">%s</button>' % (esc(e["au"]), esc(t["d_unhold"]))
            else:
                btn += (' <input type="number" name="hrs" value="24" min="0" style="width:56px" title="%s">'
                        ' <button class="x" name="a" value="holduuid:%s">%s</button>') % (
                    esc(t["d_hrs"]), esc(e["au"]), esc(t["d_hold"]))
        h.append('<form class="card" method="post" action="/devdo"><div><b>%s</b> <small>%s</small></div><div style="margin:6px 0">%s</div>'
                 '<small>%s: %s &middot; %s: %s &middot; %s %s</small>%s<div class="b" style="margin-top:10px">%s '
                 '<button class="g" name="a" value="del:%s" onclick="return confirm(\'%s\')">%s</button></div></form>' % (
                     esc(title), esc(sub), badges, esc(t["d_first"]), esc(time.strftime("%Y-%m-%d", time.localtime(e["fs"]))),
                     esc(t["d_last"]), esc(ago(lang, now - e["ls"])), esc(t["d_app"]), esc(e["v"]), acc, btn,
                     e["id"], esc(t["d_sure_del"]).replace("'", ""), esc(t["d_del"])))
    return page(lang, "".join(h), True, "/admin/dev", "dtitle", "dsub")


def media_html(t, img, ik):
    if not img:
        return ""
    if ik == "v":
        return '<div><a class="nv" style="margin:4px 0 0" href="%s">&#9654; %s</a></div>' % (esc(img), esc(t["n_watch"]))
    return '<div><img loading="lazy" src="%s" alt="" style="width:120px;height:90px;margin-top:4px"></div>' % esc(img)


def nota_html(lang, d, m="", pairs=None, prefill_u=""):
    t = T[lang]
    h = [navbar(lang, "notes")]
    if m:
        h.append('<div class="m">%s</div>' % esc(m))
    a = d["all"]
    h.append("<h2>%s</h2>" % esc(t["n_all"]))
    h.append('<form class="card" method="post" action="/nota" enctype="multipart/form-data"><input type="hidden" name="a" value="all">'
             '<textarea name="t" maxlength="%d" placeholder="%s">%s</textarea>' % (
                 MAX_NOTE_LEN, esc(t["n_all_ph"]), esc(a["t"]) if a else ""))
    h.append(media_html(t, a["img"], a["ik"]) if a else "")
    h.append('<label>%s</label><input type="file" name="f" accept="image/*,video/*">' % esc(t["n_media"]))
    if a and a["img"]:
        h.append('<label class="c"><input type="checkbox" name="rmimg" value="1">%s</label>' % esc(t["n_rmimg"]))
    h.append('<button type="submit">%s</button></form>' % esc(t["n_save"]))
    h.append("<h2>%s</h2>" % esc(t["n_one"]))
    h.append('<form class="card" method="post" action="/nota" enctype="multipart/form-data"><input type="hidden" name="a" value="add">'
             '<label>%s</label><textarea name="u" placeholder="%s" required>%s</textarea>'
             '<label>%s</label><textarea name="t" maxlength="%d" placeholder="%s"></textarea>'
             '<label>%s</label><input type="date" name="x" style="width:100%%;box-sizing:border-box;padding:12px;border-radius:10px;'
             'border:1px solid #4a3418;background:#120d06;color:#ffd9a0;font-size:16px">'
             '<label>%s</label><input type="file" name="f" accept="image/*,video/*">'
             '<label class="c"><input type="checkbox" name="rmimg" value="1">%s</label>'
             '<button type="submit">%s</button></form>' % (
                 esc(t["n_uuid"]), esc(t["n_uuid_ph"]), esc(prefill_u), esc(t["n_text"]), MAX_NOTE_LEN, esc(t["n_text_ph"]),
                 esc(t["n_exp"]), esc(t["n_media"]), esc(t["n_rmimg"]), esc(t["n_send"])))
    h.append('<p class="s">%s <b>%d</b></p>' % (esc(t["n_auto"]), len(xray_exp())))
    h.append("<h2>%s</h2>" % esc(t["n_scan"]))
    h.append('<form class="card" method="post" action="/nota"><input type="hidden" name="a" value="scan">'
             '<textarea name="raw" placeholder="%s"></textarea><button type="submit">%s</button></form>' % (
                 esc(t["n_scan_ph"]), esc(t["n_scan_btn"])))
    if pairs is not None:
        if not pairs:
            h.append('<div class="card s">%s</div>' % esc(t["n_scan_none"]))
        else:
            h.append('<div class="card"><b>%s</b><br>' % esc(t["n_scan_res"]))
            for name, date, uuid in pairs:
                label = ((esc(name) + " &middot; ") if name else "") + esc(uuid[:8]) + "&hellip;" + esc(uuid[-4:]) + (
                    " (%s)" % esc(date) if date else "")
                h.append('<div><a href="/admin/nota?u=%s&n=%s">%s</a></div>' % (esc(uuid), esc(name), label))
            h.append("</div>")
    h.append("<h2>%s (%d)</h2>" % (esc(t["n_list"]), len(d["list"])))
    h.append('<form class="card" method="post" action="/nota">')
    if not d["list"]:
        h.append('<p class="s">%s</p>' % esc(t["n_empty"]))
    for e in sorted(d["list"], key=lambda x: -x["ts"]):
        tag = ('<small>[%s]</small> ' % esc(t["n_dv"])) if e.get("dv") == 1 else ""
        who = tag + (esc(e["n"]) + " &middot; " if e["n"] else "") + esc(e["u"][:8]) + "&hellip;" + esc(e["u"][-4:])
        extra = ('<br><small>%s: %s</small>' % (esc(t["n_exp_is"]), esc(e["x"]))) if e["x"] else ""
        imgbtn = ('<button class="g" name="a" value="delimg:%s">%s</button>' % (esc(e["h"]), esc(t["n_rmimg_btn"]))) if e["img"] else ""
        h.append('<div class="r"><div class="t"><b>%s</b><span class="nt">%s</span>%s%s</div><div class="b">%s'
                 '<button class="x" name="a" value="del:%s">%s</button></div></div>' % (
                     who, esc(e["t"]), extra, media_html(t, e["img"], e["ik"]), imgbtn, esc(e["h"]), esc(t["n_rm"])))
    if d["list"]:
        h.append('<button class="x" style="margin-top:10px" type="submit" name="a" value="clear" onclick="return confirm(\'%s\')">%s</button>' % (
            esc(t["n_sure"]).replace("'", ""), esc(t["n_clear"])))
    h.append("</form>")
    return page(lang, "".join(h), True, "/admin/nota", "ntitle", "nsub")


# ---------------------------------------------------------------- pelayan
class H(BaseHTTPRequestHandler):
    server_version = "kl"
    timeout = 60

    def log_message(self, *a):
        pass

    def _cookies(self):
        try:
            return SimpleCookie(self.headers.get("Cookie", ""))
        except Exception:
            return SimpleCookie()

    def _lang(self):
        l = self._cookies().get("l")
        return l.value if l and l.value in T else "ms"

    def _authed(self):
        c = self._cookies().get("kl")
        if not c:
            return False
        exp = sessions.get(c.value)
        return bool(exp and exp > time.time())

    def _send(self, code, body, ctype="text/html; charset=utf-8", extra=None, cookies=None):
        if isinstance(body, str):
            body = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        for ck in (cookies or []):
            self.send_header("Set-Cookie", ck)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _redirect(self, loc, cookies=None):
        self._send(303, "", extra={"Location": loc}, cookies=cookies)

    def _ck(self, name, val, age=43200):
        s = "%s=%s; Path=/; Max-Age=%d; SameSite=Strict; HttpOnly" % (name, val, age)
        return s + ("; Secure" if USE_TLS else "")

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        path = u.path
        qs = urllib.parse.parse_qs(u.query)
        if path == "/lagu.json":
            d = json.dumps(self._public(), ensure_ascii=False)
            return self._send(200, d, "application/json", {"Access-Control-Allow-Origin": "*"})
        if path == "/nota":
            hs = ((qs.get("h") or [""])[0])[:1500].split(",")[:40]
            d = json.dumps(nota_for([x.strip().lower() for x in hs]), ensure_ascii=False)
            return self._send(200, d, "application/json", {"Access-Control-Allow-Origin": "*"})
        if path.startswith("/f/"):
            return self._file(path[3:])
        if path == "/nonce":
            return self._nonce()
        if path == "/logout":
            c = self._cookies().get("kl")
            if c:
                sessions.pop(c.value, None)
            return self._redirect("/admin", [self._ck("kl", "", 0)])
        if path == "/admin/dev":
            lang = self._lang()
            cks = []
            if qs.get("l") and qs["l"][0] in T:
                lang = qs["l"][0]
                cks.append(self._ck("l", lang, 31536000))
            if not self._authed():
                return self._send(200, login_html(lang), cookies=cks)
            m = ""
            if qs.get("m"):
                m = msg_text(lang, qs["m"][0], "0")
            filt = (qs.get("f") or ["all"])[0]
            return self._send(200, dev_html(lang, filt if filt in ("all", "root", "blk", "tool") else "all", m), cookies=cks)
        if path == "/admin/nota":
            lang = self._lang()
            cks = []
            if qs.get("l") and qs["l"][0] in T:
                lang = qs["l"][0]
                cks.append(self._ck("l", lang, 31536000))
            if not self._authed():
                return self._send(200, login_html(lang), cookies=cks)
            m = ""
            if qs.get("m"):
                n = (qs.get("n") or ["0"])[0]
                m = msg_text(lang, qs["m"][0], n if n.isdigit() else "0")
            u = (qs.get("u") or [""])[0].strip()[:80]
            nm = (qs.get("n") or [""])[0].strip()[:40] if u else ""
            prefill = ("%s %s" % (u, nm)).strip() if UU_RX.match(u) else ""
            with lock:
                d = nload()
            return self._send(200, nota_html(lang, d, m, prefill_u=prefill), cookies=cks)
        if path in ("/", "/admin"):
            lang = self._lang()
            cks = []
            if qs.get("l") and qs["l"][0] in T:
                lang = qs["l"][0]
                cks.append(self._ck("l", lang, 31536000))
            if not self._authed():
                return self._send(200, login_html(lang), cookies=cks)
            q = (qs.get("q") or [""])[0].strip()[:100]
            results = yt_search(q) if q else None
            m = ""
            if qs.get("m"):
                n = (qs.get("n") or ["0"])[0]
                m = msg_text(lang, qs["m"][0], n if n.isdigit() else "0")
            with lock:
                st = load()
            return self._send(200, dash_html(lang, st, q, results, m), cookies=cks)
        self._send(404, "tiada")

    def _public(self):
        try:
            return json.load(open(SONG_FILE))
        except Exception:
            d = blank()
            d.update(type="yt", src="", title="")
            return d

    def _file(self, name):
        if not re.fullmatch(r"[A-Za-z0-9._-]{1,80}", name):
            return self._send(404, "tiada")
        p = os.path.join(FILES, name)
        if not os.path.isfile(p):
            return self._send(404, "tiada")
        size = os.path.getsize(p)
        start, end, code = 0, size - 1, 200
        rng = self.headers.get("Range")
        if rng:
            m = re.fullmatch(r"bytes=(\d*)-(\d*)", rng.strip())
            if m:
                a, b = m.groups()
                if a == "" and b != "":
                    start = max(0, size - int(b))
                else:
                    start = int(a or 0)
                    if b != "":
                        end = min(int(b), size - 1)
                if start > end or start >= size:
                    self.send_response(416)
                    self.send_header("Content-Range", "bytes */%d" % size)
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return
                code = 206
        self.send_response(code)
        self.send_header("Content-Type", mimetypes.guess_type(p)[0] or "audio/mpeg")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", "public, max-age=86400")
        self.send_header("Content-Length", str(end - start + 1))
        if code == 206:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.end_headers()
        if self.command == "HEAD":
            return
        with open(p, "rb") as f:
            f.seek(start)
            left = end - start + 1
            while left > 0:
                chunk = f.read(min(65536, left))
                if not chunk:
                    break
                self.wfile.write(chunk)
                left -= len(chunk)

    def _body(self, limit):
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            n = 0
        if n <= 0 or n > limit:
            return None
        return self.rfile.read(n)

    def do_POST(self):
        path = urllib.parse.urlparse(self.path).path
        lang = self._lang()
        if path == "/login":
            return self._login(lang)
        if path == "/auth":
            return self._auth()
        if path == "/dev":
            body = self._body(8192)
            if body is None:
                return self._send(400, "{}", "application/json")
            r = dev_report(parse_form(self.headers.get("Content-Type", ""), body), self.client_address[0])
            if r is None:
                return self._send(400, "{}", "application/json")
            return self._send(200, json.dumps(r), "application/json")
        if path == "/devdo":
            if not self._authed():
                return self._redirect("/admin")
            body = self._body(MAX_FORM)
            f = parse_form(self.headers.get("Content-Type", ""), body or b"")
            op, _, i = one(f, "a").partition(":")
            code = "dallowed"
            if op == "cfg":
                with lock:
                    cfg["rd"] = 1 if one(f, "rd") == "1" else 0
                    cfg["pol"] = one(f, "pol") if one(f, "pol") in ("allow", "root", "maybe") else "allow"
                    cfg_save()
                return self._redirect("/admin/dev?m=dcfg")
            with lock:
                e = devs.get(i) if ID32.match(i) else None
                if e is not None:
                    if op == "block":
                        e["ov"], code = 1, "dblocked"
                    elif op in ("allow", "unblock"):
                        e["ov"], code = 2, "dallowed"
                    elif op == "reset":
                        e["ov"], code = 0, "dreset"
                    elif op == "del":
                        devs.pop(i, None)
                        code = "ddeleted"
                    dev_dirty[0] = True
                elif op == "holduuid":
                    u = clean(one(f, "uuidtxt"), 48) if i == "_form_" else clean(i, 48)
                    if u:
                        try:
                            hrs = max(0, min(24 * 365, int(one(f, "hrs") or 0)))
                        except ValueError:
                            hrs = 0
                        now2 = int(time.time())
                        uuid_blocks[u] = {"until": (now2 + hrs * 3600) if hrs else 0, "since": now2}
                        uuid_save()
                        code = "uheld"
                elif op == "unholduuid":
                    u = clean(i, 48)
                    if uuid_blocks.pop(u, None) is not None:
                        uuid_save()
                    code = "uunheld"
            dflush()
            return self._redirect("/admin/dev?m=%s" % code)
        if path == "/nota":
            if not self._authed():
                return self._redirect("/admin")
            ct = self.headers.get("Content-Type", "")
            body = self._body(MAX_UPLOAD if ct.startswith("multipart/") else MAX_SCAN)
            if body is None:
                return self._redirect("/admin/nota?m=nbad")
            f = parse_form(ct, body)
            a = one(f, "a")
            if a == "scan":
                lang = self._lang()
                pairs = parse_account_lines(one(f, "raw"))
                with lock:
                    d = nload()
                return self._send(200, nota_html(lang, d, "", pairs=pairs))

            def mkurl(name):
                host = self.headers.get("Host") or ("127.0.0.1:%d" % PORT)
                return "%s://%s/f/%s" % ("https" if USE_TLS else "http", host, name)

            with lock:
                d = nload()
                code, n = nact(d, f, a, mkurl)
                nsave(d)
            return self._redirect("/admin/nota?m=%s&n=%d" % (code, n))
        if path != "/do":
            return self._send(404, "tiada")
        if not self._authed():
            return self._redirect("/admin")
        ct = self.headers.get("Content-Type", "")
        body = self._body(MAX_UPLOAD if ct.startswith("multipart/") else MAX_FORM)
        if body is None:
            return self._redirect("/admin?m=toobig")
        f = parse_form(ct, body)
        a = one(f, "a")
        with lock:
            st = load()
            code, n = self._act(st, f, a)
            save(st)
        self._redirect("/admin?m=%s&n=%d" % (code, n))

    def _nonce(self):
        """Cabaran sekali guna (60 saat) untuk app Kancil menyemak password tanpa menghantarnya."""
        now = time.time()
        with lock:
            for k in [k for k, v in nonces.items() if v < now]:
                nonces.pop(k, None)
            if len(nonces) >= 500:
                return self._send(429, "{}", "application/json")
            n = secrets.token_hex(16)
            nonces[n] = now + 60
        self._send(200, json.dumps({"n": n}), "application/json")

    def _auth(self):
        """Semak jawapan HMAC (kunci = PBKDF2 password + nonce). Password tak pernah lalu rangkaian;
        pelayan bukti balik supaya app tahu ini panel sebenar, bukan pelayan palsu."""
        ip = self.client_address[0]
        now = time.time()
        with lock:
            recent = [t for t in fails.get(ip, []) if now - t < 600]
            fails[ip] = recent
            blocked = len(recent) >= 5
        if blocked:
            return self._send(429, '{"ok":false}', "application/json")
        f = parse_form(self.headers.get("Content-Type", ""), self._body(MAX_FORM) or b"")
        n = one(f, "n")
        r = one(f, "r")
        with lock:
            exp = nonces.pop(n, 0)
        try:
            real = open(PASS_FILE).read().strip()
        except OSError:
            real = ""
        ok = False
        key = b""
        if real and exp > now and re.fullmatch(r"[0-9a-f]{32}", n) and re.fullmatch(r"[0-9a-f]{64}", r):
            key = hashlib.pbkdf2_hmac("sha256", real.encode(), n.encode(), 100000, 32)
            ok = hmac.compare_digest(hmac.new(key, n.encode(), "sha256").hexdigest(), r)
        if not ok:
            with lock:
                fails.setdefault(ip, []).append(now)
            time.sleep(1.0)
            return self._send(403, '{"ok":false}', "application/json")
        proof = hmac.new(key, ("srv" + n).encode(), "sha256").hexdigest()
        self._send(200, json.dumps({"ok": True, "p": proof}), "application/json")

    def _login(self, lang):
        ip = self.client_address[0]
        now = time.time()
        with lock:
            recent = [t for t in fails.get(ip, []) if now - t < 600]
            fails[ip] = recent
            blocked = len(recent) >= 5
        if blocked:
            return self._send(429, login_html(lang, T[lang]["m_many"]))
        body = self._body(MAX_FORM)
        f = parse_form(self.headers.get("Content-Type", ""), body or b"")
        pw = one(f, "password")
        try:
            real = open(PASS_FILE).read().strip()
        except OSError:
            real = ""
        if not real or not hmac.compare_digest(pw.encode(), real.encode()):
            with lock:
                fails.setdefault(ip, []).append(now)
            time.sleep(1.5)
            return self._send(403, login_html(lang, T[lang]["m_wrong"]))
        tok = secrets.token_hex(24)
        with lock:
            for k in [k for k, v in sessions.items() if v < now]:
                sessions.pop(k, None)
            sessions[tok] = now + 43200
        self._redirect("/admin", [self._ck("kl", tok)])

    def _act(self, st, f, a):
        """Ubah [st] ikut tindakan [a]. Pulangkan (kod mesej, bilangan)."""
        if one(f, "flags"):
            st["on"] = one(f, "aktif") == "1"
            st["loop"] = one(f, "ulang") == "1"
            st["shuffle"] = one(f, "rawak") == "1"
            st["dl"] = one(f, "muat") == "1"
        songs = st["songs"]
        code, n = "saved", 0
        if ":" in a:
            op, _, idx = a.partition(":")
            try:
                i = int(idx)
            except ValueError:
                i = -1
            if 0 <= i < len(songs):
                if op == "del":
                    songs.pop(i)
                    code = "removed"
                elif op == "up" and i > 0:
                    songs[i - 1], songs[i] = songs[i], songs[i - 1]
                elif op == "down" and i < len(songs) - 1:
                    songs[i + 1], songs[i] = songs[i], songs[i + 1]
        elif a == "clear":
            songs.clear()
            code = "cleared"
        elif a in ("add", "addlinks", "upload"):
            room = MAX_SONGS - len(songs)
            new = []
            if room <= 0:
                return "full", 0
            if a == "add":
                for vid in f.get("pick", [])[:room]:
                    if re.fullmatch(r"[A-Za-z0-9_-]{11}", vid):
                        new.append({"type": "yt", "src": vid, "title": one(f, "t_" + vid)[:150] or vid})
            elif a == "addlinks":
                new = songs_from_lines(one(f, "links"), room)
            else:
                up = f.get("fail", [None])[0]
                if not isinstance(up, tuple) or not up[1]:
                    return "none", 0
                fn, data = up
                ext = os.path.splitext(fn or "")[1].lower()
                if ext not in AUDIO:
                    return "badfile", 0
                name = secrets.token_hex(6) + ext
                with open(os.path.join(FILES, name), "wb") as w:
                    w.write(data)
                host = self.headers.get("Host") or ("127.0.0.1:%d" % PORT)
                new = [{"type": "url", "src": "%s://%s/f/%s" % ("https" if USE_TLS else "http", host, name),
                        "title": os.path.splitext(fn or "Lagu")[0][:80]}]
            have = {(s["type"], s["src"]) for s in songs}
            added = [s for s in new if (s["type"], s["src"]) not in have]
            if not songs and added:
                st["on"] = True  # lagu pertama: terus aktif
            songs.extend(added)
            code, n = ("added", len(added)) if added else ("none", 0)
        st["songs"] = songs[:MAX_SONGS]
        return code, n


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        pass


def main():
    global USE_TLS
    dload()
    threading.Thread(target=dev_flusher, daemon=True).start()
    httpd = Server(("0.0.0.0", PORT), H)
    # Guna cert Let's Encrypt (sah, dipercayai app) kalau ada. SENGAJA tak guna cert self-signed xray
    # (/etc/xray/xray.crt) — app Kancil ikut pengesahan TLS standard Android dan tak terima self-signed,
    # jadi HTTPS dengan cert tu gagal senyap dari app (panel ni macam "hilang", app fallback VPS lain).
    # Kata laluan admin tetap selamat walaupun http sebab /auth guna cabaran HMAC (kata laluan tak
    # pernah dihantar mentah) — cert LE ni untuk data lagu/nota disulitkan di talian sahaja.
    crt = key = None
    for fc in sorted(glob.glob("/etc/letsencrypt/live/*/fullchain.pem")):
        pk = os.path.join(os.path.dirname(fc), "privkey.pem")
        if os.path.exists(pk):
            crt, key = fc, pk
            break
    if crt and key:
        try:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(crt, key)
            httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True, do_handshake_on_connect=False)
            USE_TLS = True
        except Exception as ex:
            print("TLS (LE) tak boleh dipakai, guna http:", ex, flush=True)
    try:
        open(BASE + "/mode", "w").write("https" if USE_TLS else "http")
    except Exception:
        pass
    print("panel lagu v%d jalan, port %d %s" % (VER, PORT, "tls" if USE_TLS else "http"), flush=True)
    httpd.serve_forever()


if __name__ == "__main__":
    main()

PYEOF
chmod 700 "$D/server.py"
echo 18 > "$D/ver"
echo "$PORT" > "$D/port"
if [ ! -s "$D/pass" ]; then
  tr -dc 'A-Za-z0-9' </dev/urandom | head -c 14 > "$D/pass"
fi
chmod 600 "$D/pass"
cat > /usr/local/bin/lagu <<'LAGUEOF'
#!/bin/bash
# lagu : hidup / matikan panel lagu Kancil di VPS ni
D="${KL_DIR:-/opt/kancil-lagu}"
S=kancil-lagu
[ "$(id -u)" = 0 ] || { echo "Guna root"; exit 1; }
[ -d "$D" ] || { echo "Panel belum dipasang"; exit 1; }
PORT=$(cat "$D/port" 2>/dev/null || echo 8088)

is_on() { systemctl is-active --quiet "$S"; }

fw_open() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "$PORT"/tcp >/dev/null 2>&1 || true
  fi
  if command -v iptables >/dev/null 2>&1; then
    iptables -C INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
  fi
}

fw_close() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw delete allow "$PORT"/tcp >/dev/null 2>&1 || true
  fi
  if command -v iptables >/dev/null 2>&1; then
    while iptables -C INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null; do
      iptables -D INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || break
    done
  fi
}

song_line() {
  python3 -c 'import json,sys
s=json.load(open(sys.argv[1]))
l=s.get("list") or ([{"title":s.get("title"),"src":s.get("src")}] if s.get("src") else [])
t=(l[0].get("title") or l[0].get("src") or "-") if l else "-"
print("%s | %d lagu | %s | v%s" % ("AKTIF" if s.get("on") and l else "MATI", len(l), t, s.get("v",0)))' "$D/lagu.json" 2>/dev/null || echo "belum ditetapkan lagi"
}

show() {
  if ! is_on; then
    echo "Status  : MATI (VPS ni)"
    echo "Lagu    : $(song_line)"
    echo "Hidupkan: lagu on"
    return
  fi
  local host mode
  host=$(cat /etc/xray/domain 2>/dev/null || curl -s4 --max-time 5 ifconfig.me || echo IP-VPS)
  mode=$(cat "$D/mode" 2>/dev/null || echo http)
  echo "Status  : ON"
  echo "Admin   : $mode://$host:$PORT/admin"
  echo "Password: $(cat "$D/pass")"
  echo "App baca: $mode://$host:$PORT/lagu.json"
  echo "Lagu    : $(song_line)"
  echo "Port    : $PORT (buka di firewall cloud)"
}

info() {
  echo
  echo "=== PANEL LAGU KANCIL ==="
  show
  if is_on; then echo "Pastikan VPS lain dimatikan: lagu off"; fi
}

on() { systemctl is-active --quiet "$S"; }

fw_open() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "$PORT"/tcp >/dev/null 2>&1 || true
  fi
  if command -v iptables >/dev/null 2>&1; then
    iptables -C INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || iptables -I INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || true
  fi
}

fw_close() {
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw delete allow "$PORT"/tcp >/dev/null 2>&1 || true
  fi
  if command -v iptables >/dev/null 2>&1; then
    while iptables -C INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null; do
      iptables -D INPUT -p tcp --dport "$PORT" -j ACCEPT 2>/dev/null || break
    done
  fi
}

info() {
  if ! is_on; then
    echo "Panel lagu: MATI di VPS ni. Hidupkan: lagu on"
    return
  fi
  local host mode
  host=$(cat /etc/xray/domain 2>/dev/null || curl -s4 --max-time 5 ifconfig.me || echo IP-VPS)
  mode=$(cat "$D/mode" 2>/dev/null || echo http)
  echo
  echo "=== PANEL LAGU: ON ==="
  echo "Admin   : $mode://$host:$PORT/admin"
  echo "Password: $(cat "$D/pass")"
  echo "App baca: $mode://$host:$PORT/lagu.json"
  echo
  echo "Port $PORT (TCP) mesti dibuka di firewall cloud (Tencent: Security Group)."
  echo "Pastikan VPS lain yang ada panel ni dimatikan: lagu off"
}

on() {
  systemctl daemon-reload
  systemctl enable "$S" >/dev/null 2>&1
  systemctl restart "$S"
  fw_open
  sleep 1.5
  if is_on; then
    info
  else
    echo "Gagal hidup. Semak: journalctl -u $S -n 20"
  fi
}

off() {
  systemctl stop "$S" >/dev/null 2>&1
  systemctl disable "$S" >/dev/null 2>&1
  fw_close
  echo "Panel lagu MATI di VPS ni."
}

newpass() {
  tr -dc 'A-Za-z0-9' </dev/urandom | head -c 14 > "$D/pass"
  chmod 600 "$D/pass"
  if is_on; then systemctl restart "$S"; fi
  echo "Password baru: $(cat "$D/pass")"
}

buang() {
  off
  rm -rf "$D" "/etc/systemd/system/$S.service" /usr/local/bin/lagu
  systemctl daemon-reload
  echo "Panel lagu dibuang."
}

menu() {
  echo
  echo "=== PANEL LAGU KANCIL ==="
  show
  echo "-------------------------"
  echo "1) ON   (hidupkan, tunjuk URL + password)"
  echo "2) OFF  (matikan)"
  echo "3) Info (paparan penuh)"
  echo "4) Tukar password"
  echo "5) Buang terus"
  echo "0) Keluar"
  read -rp "Pilih: " n
  case "$n" in
    1) on ;;
    2) off ;;
    3) info ;;
    4) newpass ;;
    5) read -rp "Pasti buang? (y/N) " y; [ "$y" = y ] && buang ;;
    *) ;;
  esac
}

case "${1:-}" in
  on) on ;;
  off) off ;;
  info) info ;;
  show) show ;;
  pass) newpass ;;
  buang) buang ;;
  "") menu ;;
  *) echo "Guna: lagu [on|off|info|pass|buang]" ;;
esac
LAGUEOF
chmod 755 /usr/local/bin/lagu
cat > /etc/systemd/system/kancil-lagu.service <<EOF
[Unit]
Description=Panel lagu Kancil
After=network.target

[Service]
ExecStart=/usr/bin/python3 $D/server.py
Restart=always
RestartSec=3
User=root

[Install]
WantedBy=multi-user.target
EOF
mkdir -p /etc/letsencrypt/renewal-hooks/deploy
cat > /etc/letsencrypt/renewal-hooks/deploy/kancil-lagu.sh <<'HOOKEOF'
#!/bin/bash
systemctl restart kancil-lagu
HOOKEOF
chmod +x /etc/letsencrypt/renewal-hooks/deploy/kancil-lagu.sh
systemctl daemon-reload
if [ "$START" = 1 ]; then
  /usr/local/bin/lagu on
else
  /usr/local/bin/lagu off
  echo "Dipasang tapi MATI. Hidupkan bila nak guna:  lagu on"
fi
echo
echo "Arahan kawal: lagu (menu) | lagu on | lagu off | lagu info"
KANCIL_LAGU_PANEL_EOF
    bash "$f" "${1:-off}"
    rc=$?
    rm -f "$f"
    return $rc
}
t_lagu() {
    local p out l pw y was
    # panel versi lama: kemas kini senyap, kekalkan ON/OFF, password dan senarai lagu
    # NOTA: angka ni kena update SETIAP kali "VER = N" dalam server.py (dalam fungsi lagu_install)
    # ditukar, kalau tak upgrade senyap ni takkan detect versi baru.
    if lagu_pasang_ok && [ "$(cat /opt/kancil-lagu/ver 2>/dev/null)" != "19" ]; then
        was=off; lagu_on && was=on
        lagu_install "$was" >/dev/null 2>&1
    fi
    while true; do
        clear; echo ""
        kn_top; kn_title "LAGU KANCIL"; kn_mid
        if ! lagu_pasang_ok; then
            printf '%b│%b Panel lagu belum dipasang di VPS ni\n' "$COLOR1" "$NC"
            printf '%b│%b Dipasang dalam keadaan MATI dahulu\n' "$COLOR1" "$NC"
            kn_mid
            kn_item1 "01" "PASANG PANEL"
            kn_item1 "00" "KEMBALI"
            kn_foot; echo ""
            read -rp " Pilih : " p
            case "$p" in
                1|01)
                    echo " Memasang..."
                    if lagu_install >/dev/null 2>&1 && lagu_pasang_ok; then echo -e " ${GR}Siap dipasang (MATI). Pilih HIDUP bila nak guna.${NC}"
                    else echo -e " ${RD}Gagal pasang (semak python3 dan internet).${NC}"; fi
                    sleep 2 ;;
                0|00|x|X) return ;;
            esac
            continue
        fi
        /usr/local/bin/lagu show 2>/dev/null | while IFS= read -r l; do printf '%b│%b %s\n' "$COLOR1" "$NC" "$l"; done
        printf '%b│%b Hidupkan di satu VPS sahaja\n' "$COLOR1" "$NC"
        kn_mid
        kn_item1 "01" "HIDUP (ON)"
        kn_item1 "02" "MATI (OFF)"
        kn_item1 "03" "TUKAR PASSWORD"
        kn_item1 "04" "BUANG PANEL"
        kn_item1 "00" "KEMBALI"
        kn_foot; echo ""
        read -rp " Pilih : " p
        case "$p" in
            1|01)
                out=$(/usr/local/bin/lagu on 2>&1)
                if ! lagu_on; then echo "$out" | tail -5; kn_pause; fi ;;
            2|02)
                /usr/local/bin/lagu off >/dev/null 2>&1
                echo -e " ${YL}Panel lagu dimatikan.${NC}"; sleep 1 ;;
            3|03)
                pw=$(/usr/local/bin/lagu pass 2>&1)
                echo -e " ${GR}${pw}${NC}"; kn_pause ;;
            4|04)
                read -rp " Pasti buang panel lagu? (y/N) " y
                if [ "$y" = y ] || [ "$y" = Y ]; then /usr/local/bin/lagu buang >/dev/null 2>&1; echo -e " ${YL}Panel dibuang.${NC}"; sleep 1; fi ;;
            0|00|x|X) return ;;
        esac
    done
}

# ---------- notis umum pada kad baki ----------
# Satu notis (cth selenggara server) dipaparkan pada semua kad baki pelanggan. Format: TARIKH_AKHIR<TAB>TEKS ("-" = kekal)
UMUM_F="$KDIR/kad.umum"
umum_get() {   # cetak teks notis kalau masih sah
    local l ut txt
    [ -s "$UMUM_F" ] || return 1
    l=$(head -n1 "$UMUM_F")
    ut=${l%%$'\t'*}; txt=${l#*$'\t'}
    [ -n "$txt" ] && [ "$txt" != "$l" ] || return 1
    if [ "$ut" != "-" ]; then
        kn_isdate "$ut" || return 1
        [[ "$ut" < "$(date +%F)" ]] && return 1
    fi
    printf '%s' "$txt"
}
umum_set() {   # TEKS HARI (0 = kekal)
    local txt nd="$2" ut="-"
    txt=$(printf '%s' "$1" | tr -d '\000-\037' | cut -c1-160)
    [ -n "$txt" ] || return 1
    [[ "$nd" =~ ^[0-9]{1,3}$ ]] || return 1
    [ "$nd" -gt 0 ] && ut=$(date -d "+$nd days" +%F)
    mkdir -p "$KDIR" 2>/dev/null
    printf '%s\t%s\n' "$ut" "$txt" > "$UMUM_F"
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
if [ "$1" = "kad" ]; then
    kad_gen
    exit 0
fi
if [ "$1" = "tangguh" ]; then
    tg_auto
    exit 0
fi
if [ "$1" = "senyap" ]; then
    senyap_rekod
    exit 0
fi
if [ "$1" = "kuota" ]; then
    kuota_run
    exit 0
fi
if [ "$1" = "tidur" ]; then
    tidur_rekod
    exit 0
fi
if [ "$1" = "arkib" ]; then
    arkib_snap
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
    [ -f "$KAD_CRON" ] && kds="${GR}ON${NC}" || kds="${RD}OFF${NC}"
    tgn=$(tg_count); [ "${tgn:-0}" -gt 0 ] && tgs="${YL}${tgn}${NC}" || tgs=""
    [ -f "$SENYAP_CRON" ] && sns="${GR}ON${NC}" || sns="${RD}OFF${NC}"
    [ -f "$KUOTA_CRON" ] && kqs="${GR}ON${NC}" || kqs="${RD}OFF${NC}"
    [ -f "$TIDUR_CRON" ] && tds="${GR}ON${NC}" || tds="${RD}OFF${NC}"
    [ -f "$ARKIB_CRON" ] && pls="${GR}ON${NC}" || pls="${RD}OFF${NC}"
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
    printf '%b│%b %b[%b18%b]%b KAD BAKI PELANGGAN %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$kds"
    printf '%b│%b %b[%b19%b]%b TANGGUH AKAUN %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$tgs"
    printf '%b│%b %b[%b20%b]%b JAM SENYAP %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$sns"
    printf '%b│%b %b[%b21%b]%b AMARAN KUOTA %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$kqs"
    kn_item1 "22" "BUKU JUALAN"
    printf '%b│%b %b[%b23%b]%b AKAUN TIDUR %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$tds"
    printf '%b│%b %b[%b24%b]%b PULIH AKAUN (undo padam) %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$pls"
    kn_item1 "25" "DOKTOR AKAUN"
    if lagu_on; then lgs="${GR}ON${NC}"; elif lagu_pasang_ok; then lgs="${RD}OFF${NC}"; else lgs=""; fi
    printf '%b│%b %b[%b26%b]%b LAGU KANCIL %b\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$WH" "$NC" "$lgs"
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
        18) t_kad ;;
        19) t_tangguh ;;
        20) t_senyap ;;
        21) t_kuota ;;
        22) t_jual ;;
        23) t_tidur ;;
        24) t_pulih ;;
        25) t_doktor ;;
        26) t_lagu ;;
        0|00|x|X) break ;;
    esac
done
clear
menu
