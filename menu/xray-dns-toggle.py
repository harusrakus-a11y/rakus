#!/usr/bin/env python3
"""Toggle custom DNS (semua VLESS/VMESS/TROJAN ikut) dalam Xray config.
Guna: xray-dns-toggle.py status | on <dns> | off
<dns> boleh IP (1.1.1.1) atau DoH URL (https://freedns.controld.com/x-hagezi-ultimate)
Nota: Xray TAK support DoT (tls://host:853) - guna DoH (https://) je.
"""
import sys, re, subprocess, shutil, time

CFG = "/etc/xray/config.json"

def read():
    with open(CFG) as f:
        return f.read()

def write(txt):
    with open(CFG, "w") as f:
        f.write(txt)

def current_dns():
    m = re.search(r'"dns"\s*:\s*\{[^{}]*\}', read(), re.S)
    if not m:
        return None
    sm = re.search(r'"servers"\s*:\s*\[([^\]]*)\]', m.group(0), re.S)
    if not sm:
        return None
    servers = re.findall(r'"([^"]+)"', sm.group(1))
    servers = [s for s in servers if s != "localhost"]
    return servers[0] if servers else None

def remove_dns_block(txt):
    return re.sub(r'\n?[ \t]*"dns"\s*:\s*\{[^{}]*\},?', '', txt, count=1)

def insert_dns_block(txt, value):
    txt = remove_dns_block(txt)
    block = '  "dns": {\n    "servers": ["%s", "localhost"]\n  },\n' % value
    new_txt, n = re.subn(r'(\n[ \t]*"routing"\s*:\s*\{)', '\n' + block + r'  "routing": {', txt, count=1)
    if n == 0:
        print("ERR: tak jumpa routing dalam config")
        sys.exit(1)
    return new_txt

def backup():
    bak = CFG + ".dnsbak." + str(int(time.time()))
    shutil.copy2(CFG, bak)
    return bak

def validate_and_restart(bak):
    r = subprocess.run(["xray", "run", "-test", "-config", CFG], capture_output=True, text=True)
    if r.returncode != 0:
        shutil.copy2(bak, CFG)
        print("ERR: config x sah, dah rollback.")
        print(r.stderr[-600:])
        sys.exit(1)
    subprocess.run(["systemctl", "restart", "xray"])
    time.sleep(1)
    st = subprocess.run(["systemctl", "is-active", "xray"], capture_output=True, text=True).stdout.strip()
    if st != "active":
        shutil.copy2(bak, CFG)
        subprocess.run(["systemctl", "restart", "xray"])
        print("ERR: xray gagal start, dah rollback.")
        sys.exit(1)
    print("OK")

cmd = sys.argv[1] if len(sys.argv) > 1 else ""
if cmd == "status":
    v = current_dns()
    print(("ON (%s)" % v) if v else "OFF")
elif cmd == "on":
    if len(sys.argv) < 3 or not sys.argv[2].strip():
        print("ERR: xperlu DNS server")
        sys.exit(1)
    val = sys.argv[2].strip()
    bak = backup()
    write(insert_dns_block(read(), val))
    validate_and_restart(bak)
elif cmd == "off":
    bak = backup()
    write(remove_dns_block(read()))
    validate_and_restart(bak)
else:
    print("guna: status | on <dns> | off")
    sys.exit(1)
