#!/bin/bash
# Menu utama - Developer by kancil ecem
clear

# =============================================
#           [ Warna asas ]
# =============================================
export RED='\033[0;31m'
export GREEN='\033[0;32m'
export YELLOW='\033[0;33m'
export BLUE='\033[0;34m'
export CYAN='\033[0;36m'
export NC='\033[0m'
export ORANGE='\033[0;91m'
WH='\033[1;37m'

# =============================================
#          [ Semakan lesen ]
# =============================================
check_ip_and_get_info() {
    local ip=$1
    while IFS= read -r line; do
        line=$(echo "$line" | tr -d '\r' | sed 's/[^[:print:]]//g' | xargs)
        read -ra fields <<< "$line"
        # Kolum 4 = IP
        if [[ "${fields[3]}" == "$ip" ]]; then
            client_name="${fields[1]}"
            exp_date="${fields[2]}"
            exp_date=$(echo "$exp_date" | sed 's/[^0-9-]//g' | xargs)
            return 0
        fi
    done <<< "$permission_file"
    return 1
}

permission_file=$(curl -s --connect-timeout 10 https://raw.githubusercontent.com/harusrakus-a11y/ijin/refs/heads/main/akses)
if [ -z "$permission_file" ]; then
    echo -e "${RED}Gagal ambil data lesen. Semak internet VPS.${NC}"
    exit 1
fi

IP_VPS=$(curl -s --connect-timeout 5 https://ifconfig.me 2>/dev/null)
[[ "$IP_VPS" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || IP_VPS=$(curl -s --connect-timeout 5 https://api.ipify.org 2>/dev/null)
[[ "$IP_VPS" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]] || IP_VPS=$(hostname -I | awk '{print $1}')

echo -e "${GREEN}Memeriksa lesen...${NC}"
if check_ip_and_get_info "$IP_VPS"; then
    if ! [[ "$exp_date" =~ ^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$ ]]; then
        echo -e "${RED}Format tarikh lesen tak betul: '$exp_date' (mesti YYYY-MM-DD)${NC}"
        exit 1
    fi
    if ! date -d "$exp_date" "+%s" &>/dev/null; then
        echo -e "${RED}Tarikh lesen tak sah: $exp_date${NC}"
        exit 1
    fi
else
    echo -e "${RED}IP VPS ini belum didaftar.${NC}"
    echo -e "Hubungi admin: ${CYAN}kancil ecem${NC}"
    exit 1
fi

current_epoch=$(date +%s)
exp_epoch=$(date -d "$exp_date" +%s)
if (( exp_epoch < current_epoch )); then
    echo -e "${RED}Tempoh lesen dah tamat.${NC}"
    exit 1
fi
days_remaining=$(( (exp_epoch - current_epoch) / 86400 ))

if ! command -v jq &>/dev/null; then
    echo -e "${YELLOW}Memasang jq...${NC}"
    apt-get install jq -y >/dev/null 2>&1
fi

# =============================================
#          [ Warna tema ]
# =============================================
# Tema baru (12 warna): tulis fail tema sekali sahaja selepas kemas kini
if [ ! -e /etc/phreakers/theme/.kn2 ]; then
    mkdir -p /etc/phreakers/theme 2>/dev/null
    for t in red:203:160 orange:215:166 yellow:227:136 lime:154:64 green:83:28 aqua:85:36 cyan:45:31 blue:75:25 purple:141:55 magenta:207:127 pink:218:168 silver:252:240; do
        IFS=: read -r tn tf tb <<< "$t"
        printf 'BG : \033[1;48;5;%sm\nTEXT : \033[38;5;%sm\n' "$tb" "$tf" > "/etc/phreakers/theme/${tn}" 2>/dev/null
    done
    [ -s /etc/phreakers/theme/color.conf ] || echo cyan > /etc/phreakers/theme/color.conf 2>/dev/null
    : > /etc/phreakers/theme/.kn2 2>/dev/null
fi
colornow=$(cat /etc/phreakers/theme/color.conf 2>/dev/null)
COLOR1="$(grep -w "TEXT" /etc/phreakers/theme/$colornow 2>/dev/null | cut -d: -f2 | sed 's/ //g')"
COLBG1="$(grep -w "BG" /etc/phreakers/theme/$colornow 2>/dev/null | cut -d: -f2 | sed 's/ //g')"
[ -z "$COLOR1" ] && COLOR1='\033[0;36m'
[ -z "$COLBG1" ] && COLBG1='\033[1;46m'
NC='\033[0m'

# =============================================
#          [ Fungsi paparan ]
# =============================================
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
kn_row()   { printf '%b│%b %b%-10s%b: %s%b\n' "$COLOR1" "$NC" "$COLOR1" "$1" "$WH" "$2" "$NC"; }
kn_cont()  { printf '%b│%b %-10s  %s%b\n' "$COLOR1" "$NC" "" "$1" "$NC"; }
kn_item2() { printf '%b│%b %b[%b%s%b]%b %-12s %b[%b%s%b]%b %s\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$1" "$WH" "$NC" "$2" "$WH" "$COLOR1" "$3" "$WH" "$NC" "$4"; }
kn_item1() { printf '%b│%b %b[%b%s%b]%b %s\n' "$COLOR1" "$NC" "$WH" "$COLOR1" "$1" "$WH" "$NC" "$2"; }
kn_onoff() { if [ "$1" = "running" ] || [ "$1" = "active" ]; then printf '\033[1;32mON\033[0m'; else printf '\033[1;31mOFF\033[0m'; fi; }

svc_state() { systemctl is-active "$1" 2>/dev/null | head -n1; }

# =============================================
#          [ Kumpul maklumat (laju, tempatan) ]
# =============================================
MODEL2=$(grep -w PRETTY_NAME /etc/os-release 2>/dev/null | head -n1 | cut -d= -f2 | tr -d '"')
CORE=$(nproc 2>/dev/null || echo 1)
RAM_USED=$(free -h 2>/dev/null | awk '/Mem:/ {print $3}')
RAM_TOT=$(free -h 2>/dev/null | awk '/Mem:/ {print $2}')
CPU_IDLE=$(top -bn1 2>/dev/null | awk '/Cpu/ {for(i=2;i<=NF;i++) if ($i ~ /^id,?$/) {v=$(i-1); sub(/.*,/,"",v); print v; exit}}')
if [[ "$CPU_IDLE" =~ ^[0-9.]+$ ]]; then
    CPU_USE=$(awk -v i="$CPU_IDLE" 'BEGIN{printf "%.0f%%", 100-i}')
else
    CPU_USE="-"
fi
SERONLINE=$(uptime -p 2>/dev/null | sed 's/^up //')
DOMAIN=$(cat /etc/xray/domain 2>/dev/null)
ISP=$(cat /etc/xray/isp 2>/dev/null)
CITY=$(cat /etc/xray/city 2>/dev/null)
[ -z "$DOMAIN" ] && DOMAIN="-"
[ -z "$ISP" ] && ISP="-"
[ -z "$CITY" ] && CITY="-"
[ -z "$MODEL2" ] && MODEL2="-"

# trafik hari ini / bulan ini (vnstat --oneline, jika ada)
T_DAY="-"; T_MON="-"
if command -v vnstat >/dev/null 2>&1; then
    vn=$(vnstat --oneline 2>/dev/null | head -n1)
    if [ -n "$vn" ]; then
        IFS=';' read -ra VN <<< "$vn"
        [ -n "${VN[5]}" ] && T_DAY="${VN[5]}"
        [ -n "${VN[10]}" ] && T_MON="${VN[10]}"
    fi
fi

# jumlah akaun
CFG=/etc/xray/config.json
n_vmess=$(grep -c -E "^#vmg " "$CFG" 2>/dev/null); n_vmess=${n_vmess:-0}
n_vless=$(grep -c -E "^#vlg " "$CFG" 2>/dev/null); n_vless=${n_vless:-0}
n_trojan=$(grep -c -E "^#trg " "$CFG" 2>/dev/null); n_trojan=${n_trojan:-0}
n_ssh=$(grep -c -E "^### " /etc/xray/ssh 2>/dev/null); n_ssh=${n_ssh:-0}

# Auto-betul: servis utama yang mati (tapi dipasang/enabled) dihidupkan semula sebelum paparan.
# Yang tak berjaya ditunjuk di bawah status. Cuma servis yang mati disentuh, yang hidup tak diganggu.
KN_FIXED=""; KN_FAILED=""
kn_fix() {
    local s
    for s in "$@"; do
        systemctl is-enabled --quiet "$s" 2>/dev/null || [ "$s" = nginx ] || continue
        systemctl is-active --quiet "$s" 2>/dev/null && continue
        timeout 25 systemctl restart "$s" >/dev/null 2>&1
        sleep 1
        if systemctl is-active --quiet "$s" 2>/dev/null; then KN_FIXED="$KN_FIXED $s"; else KN_FAILED="$KN_FAILED $s"; fi
    done
    KN_FIXED="${KN_FIXED# }"; KN_FAILED="${KN_FAILED# }"
}
kn_fix nginx xray dropbear ws-stunnel tbot

# status servis
st_ws=$(kn_onoff "$(svc_state ws-stunnel)")
st_nginx=$(kn_onoff "$(svc_state nginx)")
st_xray=$(kn_onoff "$(svc_state xray)")
st_db=$(kn_onoff "$(svc_state dropbear)")
if [ -x /usr/local/bin/tbot.py ]; then st_bot=$(kn_onoff "$(svc_state tbot)"); else st_bot="\033[0;90m-\033[0m"; fi

# =============================================
#          [ Menu bot Telegram ]
# =============================================
bot_menu() {
    local RAW="https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/menu/tbot-install.sh"
    local c
    clear
    kn_top
    kn_title "BOT TELEGRAM"
    kn_mid
    if [ -x /usr/local/bin/tbot.py ]; then
        kn_row "Status" "$(svc_state tbot)"
    else
        kn_row "Status" "belum dipasang"
    fi
    kn_mid
    kn_item1 "1" "Pasang / kemas kini bot"
    kn_item1 "2" "Tukar token / ID admin"
    kn_item1 "3" "Mula semula bot"
    kn_item1 "4" "Lihat log bot"
    kn_item1 "5" "Buang bot"
    kn_item1 "0" "Kembali"
    kn_mid
    kn_title_r "$KN_BRAND"
    kn_bot
    echo ""
    echo -ne " ${WH}Pilih ${COLOR1}: ${WH}"; read -r c
    case $c in
    1 | 2)
        if curl -fsSL --max-time 30 "$RAW" -o /root/tbot-install.sh; then
            if [ "$c" = 2 ]; then bash /root/tbot-install.sh ubah; else bash /root/tbot-install.sh; fi
        else
            echo "Gagal muat turun pemasang bot."
        fi ;;
    3) systemctl restart tbot 2>/dev/null && echo "Bot dimulakan semula." || echo "Bot belum dipasang." ;;
    4) journalctl -u tbot -n 25 --no-pager 2>/dev/null || echo "Tiada log." ;;
    5) if [ -s /root/tbot-install.sh ]; then bash /root/tbot-install.sh buang; else echo "Pemasang tiada. Pilih 1 dulu."; fi ;;
    *) return ;;
    esac
    echo ""
    read -n 1 -s -r -p " Tekan sebarang kekunci untuk kembali"
}

kn_reboot() {
    local a
    echo -ne " ${WH}Reboot VPS sekarang? (y/n) ${COLOR1}: ${WH}"; read -r a
    echo -ne "${NC}"
    if [ "$a" = "y" ] || [ "$a" = "Y" ]; then
        reboot
    else
        menu
    fi
}

# =============================================
#          [ Paparan menu ]
# =============================================
clear
kn_top
kn_title_r "KANCIL ECEM PREMIUM"
kn_title "$KN_BRAND"
kn_mid
kn_row "OS" "$MODEL2"
kn_row "RAM" "$RAM_USED / $RAM_TOT"
kn_row "CPU" "$CPU_USE ($CORE core)"
kn_row "IP VPS" "$IP_VPS"
kn_row "Domain" "$DOMAIN"
kn_row "Lokasi" "$CITY"
kn_row "ISP" "$ISP"
kn_row "Uptime" "$SERONLINE"
kn_mid
printf '%b│%b %bXRAY%b %b   %bNGINX%b %b   %bSSH-WS%b %b\n' "$COLOR1" "$NC" "$WH" "$NC" "$st_xray" "$WH" "$NC" "$st_nginx" "$WH" "$NC" "$st_ws"
printf '%b│%b %bDROPBEAR%b %b   %bBOT TG%b %b\n' "$COLOR1" "$NC" "$WH" "$NC" "$st_db" "$WH" "$NC" "$st_bot"
[ -n "$KN_FIXED" ] && printf '%b│%b %bDibetulkan (dihidupkan semula): %s%b\n' "$COLOR1" "$NC" '\033[1;32m' "$KN_FIXED" "$NC"
[ -n "$KN_FAILED" ] && printf '%b│%b %bGAGAL hidup: %s%b\n' "$COLOR1" "$NC" '\033[1;31m' "$KN_FAILED" "$NC" && printf '%b│%b Semak: systemctl status NAMA-SERVIS\n' "$COLOR1" "$NC"
kn_mid
kn_row "Akaun" "SSH $n_ssh | VMESS $n_vmess"
kn_cont "VLESS $n_vless | TROJAN $n_trojan"
kn_mid
kn_item2 "01" "SSH VPN"  "06" "RUNNING"
kn_item2 "02" "VMESS"    "07" "RESTART"
kn_item2 "03" "VLESS"    "08" "REBOOT"
kn_item2 "04" "TROJAN"   "09" "UPDATE"
kn_item2 "05" "BACKUP"   "10" "SETTING"
kn_item2 "11" "BOT TG"   "12" "ONLINE"
kn_item2 "13" "TOOLS"    "14" "ARCA"
kn_item2 "16" "PUSAT"    "00" "KELUAR"
    kn_item1 "17" "DNS CUSTOM"
kn_mid
kn_row "Trafik" "hari ini $T_DAY"
kn_cont "bulan ini $T_MON"
kn_row "Client" "$client_name"
kn_row "Lesen" "$days_remaining hari lagi ($exp_date)"
kn_row "Versi" "$(cat /opt/.ver 2>/dev/null || echo -)"
kn_mid
kn_title_r "$KN_BRAND"
kn_bot
echo ""
# TOOLS: pasang dan kemas kini sendiri (selamat: ganti hanya kalau muat turun sah, kalau gagal guna salinan sedia ada)
kn_tools() {
    rm -f /tmp/m-tools.new
    if wget -q -T 8 -t 1 -O /tmp/m-tools.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/menu/m-tools.sh" 2>/dev/null \
       && [ "$(head -c2 /tmp/m-tools.new 2>/dev/null)" = "#!" ] && bash -n /tmp/m-tools.new 2>/dev/null; then
        if ! cmp -s /tmp/m-tools.new /usr/bin/m-tools 2>/dev/null; then
            echo -e " ${COLOR1}Mengemas kini TOOLS...${NC}"
            mv /tmp/m-tools.new /usr/bin/m-tools && chmod +x /usr/bin/m-tools
        fi
    fi
    rm -f /tmp/m-tools.new
    if [ -x /usr/bin/m-tools ]; then
        m-tools
    else
        echo -e " Tak dapat muat turun TOOLS. Pastikan m-tools.sh dah diupload ke GitHub (folder menu)."
        sleep 3
        menu
    fi
}

# ARCA: urus domain yang ikut laluan Arca (list/add/del), pasang dan kemas kini sendiri macam TOOLS
kn_arca() {
    rm -f /tmp/arca-tool.new
    if wget -q -T 8 -t 1 -O /tmp/arca-tool.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/menu/arca-tool.sh" 2>/dev/null \
       && [ "$(head -c2 /tmp/arca-tool.new 2>/dev/null)" = "#!" ] && bash -n /tmp/arca-tool.new 2>/dev/null; then
        if ! cmp -s /tmp/arca-tool.new /usr/bin/arca-tool 2>/dev/null; then
            echo -e " ${COLOR1}Mengemas kini ARCA TOOL...${NC}"
            mv /tmp/arca-tool.new /usr/bin/arca-tool && chmod +x /usr/bin/arca-tool
        fi
    fi
    rm -f /tmp/arca-tool.new
    if [ ! -x /usr/bin/arca-tool ]; then
        echo -e " Tak dapat muat turun ARCA TOOL. Pastikan arca-tool.sh dah diupload ke GitHub (folder menu)."
        sleep 3
        menu
        return
    fi
    clear
    echo -e " ${WH}=== ARCA TOOL - domain yang ikut Arca ===${NC}"
    echo " 1) Senarai domain"
    echo " 2) Tambah domain (buat ikut Arca)"
    echo " 3) Buang domain (exit direct, x ikut Arca)"
    echo " 0) Kembali"
    echo -ne " ${WH}Pilih ${COLOR1}: ${WH}"; read -r a
    echo -ne "${NC}"
    case "$a" in
    1) clear ; arca-tool list ;;
    2) echo -ne " Domain nak tambah: "; read -r d; [ -n "$d" ] && arca-tool add "$d" ;;
    3) echo -ne " Domain nak buang: "; read -r d; [ -n "$d" ] && arca-tool del "$d" ;;
    *) menu ; return ;;
    esac
    echo ""
    read -n 1 -s -r -p " Tekan sebarang kekunci untuk kembali"
    menu
}

# PUSAT: sambung VPS ni terus ke Arca (pasang/status/tambah/buang/senarai), pasang dan kemas kini sendiri macam TOOLS
kn_dns() {
    clear
    ST=$(python3 /usr/local/bin/xray-dns-toggle.py status 2>/dev/null)
    echo -e " ${WH}=== DNS CUSTOM (semua akaun VLESS/VMESS/TROJAN) ===${NC}"
    echo " Status sekarang: $ST"
    echo " Pasang kat VPS baru: curl -fsSL https://raw.githubusercontent.com/harusrakus-a11y/rakus/main/apply-dns-feature.sh | bash"
    echo " 1) ON - masuk/tukar DNS"
    echo " 2) OFF"
    echo " 0) Kembali"
    echo -ne " ${WH}Pilih ${COLOR1}: ${WH}"; read -r a
    echo -ne "${NC}"
    case "$a" in
    1) echo -ne " DNS server nak guna (contoh 1.1.1.1 atau https://...): "; read -r d
       if [ -n "$d" ]; then
           echo " Tengah proses..."
           python3 /usr/local/bin/xray-dns-toggle.py on "$d"
       fi
       ;;
    2) echo " Tengah proses..."
       python3 /usr/local/bin/xray-dns-toggle.py off
       ;;
    0) menu; return ;;
    *) ;;
    esac
    echo ""
    read -n 1 -s -r -p " Tekan sebarang kekunci untuk kembali"
    menu
}
kn_pusat() {
    rm -f /tmp/pusat-vps.new
    if wget -q -T 8 -t 1 -O /tmp/pusat-vps.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/pusat-vps.sh" 2>/dev/null \
       && [ "$(head -c2 /tmp/pusat-vps.new 2>/dev/null)" = "#!" ] && bash -n /tmp/pusat-vps.new 2>/dev/null; then
        if ! cmp -s /tmp/pusat-vps.new /usr/bin/pusat-vps 2>/dev/null; then
            echo -e " ${COLOR1}Mengemas kini PUSAT...${NC}"
            mv /tmp/pusat-vps.new /usr/bin/pusat-vps && chmod +x /usr/bin/pusat-vps
        fi
    fi
    rm -f /tmp/pusat-vps.new
    if [ ! -x /usr/bin/pusat-vps ]; then
        echo -e " Tak dapat muat turun PUSAT. Pastikan pusat-vps.sh dah diupload ke GitHub (root repo)."
        sleep 3
        menu
        return
    fi
    clear
    echo -e " ${WH}=== PUSAT - sambung VPS ni terus ke Arca ===${NC}"
    echo " 1) Pasang (VPS ni sambung terus ke Arca)"
    echo " 2) Status"
    echo " 3) Tambah domain"
    echo " 4) Buang domain"
    echo " 5) Senarai domain/IP"
    echo " 6) Papar balik command sambung Arca (bila Arca reset/kosong)"
    echo " 7) Scan - test domain betul2 ikut Arca ke tak"
    echo " 8) Backup config (xray + geo-pusat)"
    echo " 9) Restore config dari fail backup"
    echo "10) Cek reputasi IP VPS (proxy/hosting/blacklist)"
    echo "11) Speedtest VPS (latency + bandwidth)"
    echo "12) Scan trafik customer (domain yang dibuka)"
    echo "13) Settle gap VPS baru (arca-bootstrap: outbound/sniffing/rules/geoip/marker/nginx)"
    echo "14) Tambah DNS Custom + fix lesen (apply-dns-feature, immune DNS ad-block)"
    echo "15) SSH terus masuk Arca (guna tunnel sedia ada)"
    echo "16) Jana link aktivasi Smart DNS (pasang kat VPS orang lain, tiada GitHub disebut)"
    echo "17) Lulus (approve) request Smart DNS yang masuk"
    echo " 0) Kembali"
    echo -ne " ${WH}Pilih ${COLOR1}: ${WH}"; read -r a
    echo -ne "${NC}"
    case "$a" in
    1) clear
       echo -ne " IP awam VPS ni (kosongkan untuk auto-detect): "; read -r ip
       [ -z "$ip" ] && ip=$(curl -4 -s --max-time 6 ifconfig.me)
       [ -z "$ip" ] && ip=$(hostname -I | awk '{print $1}')
       [ -n "$ip" ] && pusat-vps pasang "$ip" || echo "Tak dapat detect IP. Masukkan manual: pusat-vps pasang IP"
       ;;
    2) clear ; pusat-vps status ;;
    3) echo -ne " Domain nak tambah (boleh lebih 1, space): "; read -r d; [ -n "$d" ] && pusat-vps tambah $d ;;
    4) echo -ne " Domain nak buang (boleh lebih 1, space): "; read -r d; [ -n "$d" ] && pusat-vps buang $d ;;
    5) clear ; pusat-vps senarai ;;
    6) clear ; pusat-vps papar ;;
    7) clear
       rm -f /tmp/scan-arca.new
       if wget -q -T 8 -t 1 -O /tmp/scan-arca.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/scan-arca.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/scan-arca.new 2>/dev/null)" = "#!" ] && bash -n /tmp/scan-arca.new 2>/dev/null; then
           mv /tmp/scan-arca.new /usr/local/bin/scan-arca && chmod +x /usr/local/bin/scan-arca
           scan-arca
       else
           rm -f /tmp/scan-arca.new
           echo " Tak dapat muat turun. Pastikan scan-arca.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    8) clear
       rm -f /tmp/backup-pusat.new
       if wget -q -T 8 -t 1 -O /tmp/backup-pusat.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/backup-pusat.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/backup-pusat.new 2>/dev/null)" = "#!" ] && bash -n /tmp/backup-pusat.new 2>/dev/null; then
           mv /tmp/backup-pusat.new /usr/local/bin/backup-pusat && chmod +x /usr/local/bin/backup-pusat
           backup-pusat
       else
           rm -f /tmp/backup-pusat.new
           echo " Tak dapat muat turun. Pastikan backup-pusat.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    9) clear
       rm -f /tmp/backup-pusat.new
       if wget -q -T 8 -t 1 -O /tmp/backup-pusat.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/backup-pusat.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/backup-pusat.new 2>/dev/null)" = "#!" ] && bash -n /tmp/backup-pusat.new 2>/dev/null; then
           mv /tmp/backup-pusat.new /usr/local/bin/backup-pusat && chmod +x /usr/local/bin/backup-pusat
           echo -ne " Nama fail backup nak restore: "; read -r bf
           [ -n "$bf" ] && backup-pusat restore "$bf"
       else
           rm -f /tmp/backup-pusat.new
           echo " Tak dapat muat turun. Pastikan backup-pusat.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    10) clear
       rm -f /tmp/cek-reputasi.new
       if wget -q -T 8 -t 1 -O /tmp/cek-reputasi.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/cek-reputasi.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/cek-reputasi.new 2>/dev/null)" = "#!" ] && bash -n /tmp/cek-reputasi.new 2>/dev/null; then
           mv /tmp/cek-reputasi.new /usr/local/bin/cek-reputasi && chmod +x /usr/local/bin/cek-reputasi
           cek-reputasi
       else
           rm -f /tmp/cek-reputasi.new
           echo " Tak dapat muat turun. Pastikan cek-reputasi.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    11) clear
       rm -f /tmp/speedtest-vps.new
       if wget -q -T 8 -t 1 -O /tmp/speedtest-vps.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/speedtest-vps.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/speedtest-vps.new 2>/dev/null)" = "#!" ] && bash -n /tmp/speedtest-vps.new 2>/dev/null; then
           mv /tmp/speedtest-vps.new /usr/local/bin/speedtest-vps && chmod +x /usr/local/bin/speedtest-vps
           speedtest-vps
       else
           rm -f /tmp/speedtest-vps.new
           echo " Tak dapat muat turun. Pastikan speedtest-vps.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    12) clear
       rm -f /tmp/scan-trafik.new
       if wget -q -T 8 -t 1 -O /tmp/scan-trafik.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/scan-trafik.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/scan-trafik.new 2>/dev/null)" = "#!" ] && bash -n /tmp/scan-trafik.new 2>/dev/null; then
           mv /tmp/scan-trafik.new /usr/local/bin/scan-trafik && chmod +x /usr/local/bin/scan-trafik
           scan-trafik
       else
           rm -f /tmp/scan-trafik.new
           echo " Tak dapat muat turun. Pastikan scan-trafik.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    13) clear
       rm -f /tmp/arca-bootstrap.new
       if wget -q -T 8 -t 1 -O /tmp/arca-bootstrap.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/arca-bootstrap.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/arca-bootstrap.new 2>/dev/null)" = "#!" ] && bash -n /tmp/arca-bootstrap.new 2>/dev/null; then
           mv /tmp/arca-bootstrap.new /usr/local/bin/arca-bootstrap && chmod +x /usr/local/bin/arca-bootstrap
           arca-bootstrap
       else
           rm -f /tmp/arca-bootstrap.new
           echo " Tak dapat muat turun. Pastikan arca-bootstrap.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    14) clear
       rm -f /tmp/apply-dns-feature.new
       if wget -q -T 8 -t 1 -O /tmp/apply-dns-feature.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/apply-dns-feature.sh" 2>/dev/null \
          && [ "$(head -c2 /tmp/apply-dns-feature.new 2>/dev/null)" = "#!" ] && bash -n /tmp/apply-dns-feature.new 2>/dev/null; then
           mv /tmp/apply-dns-feature.new /usr/local/bin/apply-dns-feature && chmod +x /usr/local/bin/apply-dns-feature
           apply-dns-feature
       else
           rm -f /tmp/apply-dns-feature.new
           echo " Tak dapat muat turun. Pastikan apply-dns-feature.sh dah ada kat GitHub (root repo)."
       fi
       ;;
    15) clear ; pusat-vps arca-ssh ;;
    16) clear
       mkdir -p /root/.rakus-tools && cd /root/.rakus-tools
       OK=1
       for f in arca-relay.sh pusat-vps.sh dns-geo.sh buat-link.sh geo-link.sh; do
           rm -f "$f.new"
           if wget -q -T 8 -t 1 -O "$f.new" "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/$f" 2>/dev/null \
              && [ "$(head -c2 "$f.new" 2>/dev/null)" = "#!" ] && bash -n "$f.new" 2>/dev/null; then
               mv "$f.new" "$f" && chmod +x "$f"
           else
               rm -f "$f.new"
               echo " Tak dapat muat turun $f."
               OK=0
           fi
       done
       rm -f register-server.py.new
       if wget -q -T 8 -t 1 -O register-server.py.new "https://raw.githubusercontent.com/harusrakus-a11y/rakus/refs/heads/main/register-server.py" 2>/dev/null \
          && python3 -m py_compile register-server.py.new 2>/dev/null; then
           mv register-server.py.new register-server.py
       else
           rm -f register-server.py.new
           echo " Tak dapat muat turun register-server.py."
           OK=0
       fi
       if [ "$OK" = 1 ]; then
           echo -ne " IP awam VPS orang lain (kosongkan untuk link auto-detect - dia kesan IP sendiri bila run): "; read -r tip
           bash buat-link.sh "$tip"
       fi
       cd - >/dev/null
       ;;
    17) clear
       mkdir -p /root/.rakus-tools && cd /root/.rakus-tools
       if [ -x geo-link.sh ]; then
           bash geo-link.sh menu
       else
           echo " geo-link.sh belum wujud - jana link dulu (pilihan 16) supaya tool dimuat turun."
       fi
       cd - >/dev/null
       ;;
    *) menu ; return ;;
    esac
    echo ""
    read -n 1 -s -r -p " Tekan sebarang kekunci untuk kembali"
    menu
}

echo -ne " ${WH}Pilih menu ${COLOR1}: ${WH}"; read -r opt
echo -ne "${NC}"
case $opt in
01 | 1) clear ; sshws ;;
02 | 2) clear ; m-vmess ;;
03 | 3) clear ; m-vless ;;
04 | 4) clear ; m-trojan ;;
05 | 5) clear ; menu-backup ;;
06 | 6) clear ; cekservice ;;
07 | 7) clear ; running ;;
08 | 8) clear ; kn_reboot ;;
09 | 9) clear ; m-update ;;
10 | 10) clear ; system ;;
11 | 11) bot_menu ; menu ;;
12 | 12) clear ; online ;;
13 | 13) clear ; kn_tools ;;
14 | 14) clear ; kn_arca ;;
16 | 16) clear ; kn_pusat ;;
17 | 17) clear ; kn_dns ;;
15 | 15) clear ; admin ;;
00 | 0 | x | X) clear ; exit 0 ;;
*) clear ; menu ;;
esac
