#!/bin/bash
# Patch VPS lain/VPS baru yang dah ada autoscript (/usr/bin/menu) + xray:
# tambah menu [17] DNS CUSTOM + fix icanhazip (immune DNS ad-block)
# Guna: curl -fsSL https://raw.githubusercontent.com/harusrakus-a11y/rakus/main/apply-dns-feature.sh | bash
set -e
[ -f /usr/bin/menu ] || { echo "ERR: /usr/bin/menu tak jumpa - ni bukan VPS autoscript"; exit 1; }

cp -p /usr/bin/menu "/usr/bin/menu.bak-dns-$(date +%s)"

python3 - <<'PYEOF'
import re, glob
var_re = re.compile(r'^(\s*)(\w+)=')
for fp in glob.glob("/usr/bin/*"):
    if ".bak" in fp:
        continue
    try:
        with open(fp, encoding="utf-8", errors="replace") as f:
            lines = f.readlines()
    except (IsADirectoryError, PermissionError):
        continue
    if not any("icanhazip" in l for l in lines):
        continue
    new_lines, changed = [], False
    for line in lines:
        if "icanhazip" in line:
            m = var_re.match(line)
            if m:
                indent, var = m.group(1), m.group(2)
                newline = "%s%s=$(hostname -I | awk '{print $1}')\n" % (indent, var)
                if newline != line:
                    changed = True
                new_lines.append(newline)
                continue
        new_lines.append(line)
    if changed:
        with open(fp, "w", encoding="utf-8") as f:
            f.writelines(new_lines)
        print("FIXED:", fp)
PYEOF

python3 - <<'PYEOF'
p = "/usr/bin/menu"
with open(p) as f:
    t = f.read()
if "DNS CUSTOM" not in t:
    old_disp = 'kn_item2 "16" "PUSAT"    "00" "KELUAR"'
    if old_disp not in t:
        print("SKIP: struktur menu lain, tak jumpa anchor paparan"); raise SystemExit(0)
    t = t.replace(old_disp, old_disp + '\n    kn_item1 "17" "DNS CUSTOM"', 1)
    old_case = '16 | 16) clear ; kn_pusat ;;'
    if old_case not in t:
        print("SKIP: tak jumpa anchor case"); raise SystemExit(0)
    t = t.replace(old_case, old_case + '\n17 | 17) clear ; kn_dns ;;', 1)
    anchor_fn = "kn_pusat() {"
    if anchor_fn not in t:
        print("SKIP: tak jumpa anchor fungsi"); raise SystemExit(0)
    dns_fn = '''kn_dns() {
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
'''
    t = t.replace(anchor_fn, dns_fn + anchor_fn, 1)
    with open(p, "w") as f:
        f.write(t)
    print("MENU_PATCHED")
else:
    print("MENU_ALREADY_PATCHED")
PYEOF

curl -fsSL -o /usr/local/bin/xray-dns-toggle.py https://raw.githubusercontent.com/harusrakus-a11y/rakus/main/menu/xray-dns-toggle.py
chmod +x /usr/local/bin/xray-dns-toggle.py

# domainStrategy UseIP kat outbound freedom (direct) - tanpa ni DNS custom
# x terpakai utk banyak traffic (xray skip ke DNS sistem terus)
python3 - <<'PYEOF'
import re, subprocess, shutil, time

CFG = "/etc/xray/config.json"
with open(CFG) as f:
    t = f.read()

old = '"protocol": "freedom",\n      "settings": {}'
new = '"protocol": "freedom",\n      "settings": {"domainStrategy": "UseIP"}'
if old not in t:
    print("SKIP: anchor freedom-outbound tak jumpa/dah ada domainStrategy")
else:
    bak = CFG + ".domainstrat." + str(int(time.time()))
    shutil.copy2(CFG, bak)
    t = t.replace(old, new, 1)
    with open(CFG, "w") as f:
        f.write(t)
    r = subprocess.run(["xray", "run", "-test", "-config", CFG], capture_output=True, text=True)
    if r.returncode != 0:
        shutil.copy2(bak, CFG)
        print("ERR: config x sah lepas domainStrategy, rollback"); print(r.stderr[-500:])
    else:
        subprocess.run(["systemctl", "restart", "xray"])
        time.sleep(1)
        st = subprocess.run(["systemctl", "is-active", "xray"], capture_output=True, text=True).stdout.strip()
        print("domainStrategy UseIP applied, xray:", st)
PYEOF

bash -n /usr/bin/menu && echo "SYNTAX_OK - SIAP" || { cp -p /usr/bin/menu.bak-dns-* /usr/bin/menu 2>/dev/null; echo "SYNTAX_FAIL - DAH ROLLBACK"; }
