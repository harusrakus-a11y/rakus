#!/bin/bash
# arca-tool - urus domain yang ikut laluan Arca (list / add / del)
# Developer by kancil ecem
#
# Guna: arca-tool list
#       arca-tool add <domain>
#       arca-tool del <domain>
#
# Auto-detect lokasi config.json dan nama outboundTag Arca (beza ikut VPS):
# - boleh override dengan: CONFIG=/path/config.json arca-tool list
# - boleh override tag dengan: TAG=my_router arca-tool list

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
CYAN='\033[0;36m'
NC='\033[0m'

find_config() {
    if [ -n "$CONFIG" ] && [ -f "$CONFIG" ]; then
        echo "$CONFIG"
        return 0
    fi
    for p in /etc/xray/config.json /usr/local/etc/xray/config.json; do
        [ -f "$p" ] && { echo "$p"; return 0; }
    done
    return 1
}

find_tag() {
    local cfg="$1"
    if [ -n "$TAG" ]; then
        echo "$TAG"
        return 0
    fi
    for t in arca_out my_router; do
        grep -q "\"outboundTag\": \"$t\"" "$cfg" && { echo "$t"; return 0; }
    done
    return 1
}

CFG=$(find_config) || { echo -e "${RED}X jumpa config.json (/etc/xray/ atau /usr/local/etc/xray/). Set CONFIG=/path/config.json kalau lain.${NC}"; exit 1; }
TAGNAME=$(find_tag "$CFG") || { echo -e "${RED}X jumpa outboundTag arca_out/my_router dlm $CFG. Set TAG=nama_tag kalau lain.${NC}"; exit 1; }

CMD="$1"
DOMAIN="$2"

pyedit() {
    # $1=cmd(list/add/del) $2=domain(optional) - edit/baca blok domain tepat (betulkan koma last-item automatik)
    python3 - "$CFG" "$TAGNAME" "$1" "$2" << 'PYEOF'
import re, sys

path, tag, cmd, domain = sys.argv[1], sys.argv[2], sys.argv[3], (sys.argv[4] if len(sys.argv) > 4 else None)

with open(path, encoding="utf-8") as f:
    lines = f.readlines()

tag_pat = '"outboundTag": "%s"' % tag
tag_idx = next((i for i, l in enumerate(lines) if tag_pat in l), None)
if tag_idx is None:
    print("NOTAG", file=sys.stderr)
    sys.exit(2)

i = tag_idx - 1
while i >= 0 and lines[i].strip() not in ("],", "]"):
    i -= 1
if i < 0:
    print("NOCLOSE", file=sys.stderr)
    sys.exit(2)
close_idx = i
# jalan ke atas, terima line domain ATAU line comment/blank (layout autoscript ada # marker comment
# kadang2 terselit dalam senarai) - berhenti bila jumpa line lain (cth line pembuka "domain": [).
j = close_idx - 1
while j >= 0:
    s = lines[j].strip()
    if '"domain:' in lines[j] or s == "" or s.startswith("#"):
        j -= 1
        continue
    break
start = j + 1
end = close_idx - 1  # inclusive, last domain line index (boleh ada comment/blank lepas dia, ditapis bila guna)

def dom_of(line):
    m = re.search(r'"domain:(.*?)"', line)
    return m.group(1) if m else None

dom_idxs = [k for k in range(start, end + 1) if dom_of(lines[k]) is not None]
if not dom_idxs:
    print("NODOMAINS", file=sys.stderr)
    sys.exit(2)
last_dom_idx = dom_idxs[-1]
first_dom_idx = dom_idxs[0]

if cmd == "list":
    for k in dom_idxs:
        print(dom_of(lines[k]))
    sys.exit(0)

if cmd == "add":
    domains = [dom_of(lines[k]) for k in dom_idxs]
    if domain in domains:
        print("DUP")
        sys.exit(0)
    indent = re.match(r"\s*", lines[first_dom_idx]).group(0)
    if not lines[last_dom_idx].rstrip("\n").rstrip().endswith(","):
        lines[last_dom_idx] = lines[last_dom_idx].rstrip("\n").rstrip() + ",\n"
    lines.insert(last_dom_idx + 1, '%s"domain:%s"\n' % (indent, domain))
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(lines)
    print("OK")
    sys.exit(0)

if cmd == "del":
    idxs = [k for k in dom_idxs if dom_of(lines[k]) == domain]
    if not idxs:
        print("NOTFOUND")
        sys.exit(0)
    del_idx = idxs[0]
    was_last = (del_idx == last_dom_idx)
    del lines[del_idx]
    if was_last:
        remaining = [k for k in dom_idxs if k < del_idx]
        if remaining:
            new_last_idx = remaining[-1]
            stripped = lines[new_last_idx].rstrip("\n")
            if stripped.endswith(","):
                lines[new_last_idx] = stripped[:-1] + "\n"
    with open(path, "w", encoding="utf-8") as f:
        f.writelines(lines)
    print("OK")
    sys.exit(0)

print("BADCMD", file=sys.stderr)
sys.exit(2)
PYEOF
}

case "$CMD" in
list)
    echo -e "${CYAN}Domain yang ikut Arca ($TAGNAME, $CFG):${NC}"
    pyedit list
    ;;
add)
    [ -z "$DOMAIN" ] && { echo -e "${RED}Guna: arca-tool add <domain>${NC}"; exit 1; }
    cp "$CFG" "$CFG.bak-$(date +%s)"
    RES=$(pyedit add "$DOMAIN") || { echo -e "${RED}Gagal proses ($RES) - struktur config x macam dijangka.${NC}"; exit 1; }
    if [ "$RES" = "DUP" ]; then
        echo -e "${YELLOW}Dah ada: $DOMAIN${NC}"
        exit 0
    fi
    if xray run -test -c "$CFG" >/tmp/arca-tool-test.log 2>&1; then
        systemctl restart xray >/dev/null && sleep 1 && systemctl is-active xray
        echo -e "${GREEN}Tambah: $DOMAIN (ikut $TAGNAME sekarang)${NC}"
    else
        echo -e "${RED}Config rosak lepas tambah - revert. Log:${NC}"
        cat /tmp/arca-tool-test.log
        cp "$(ls -t "$CFG".bak-* | head -1)" "$CFG"
        exit 1
    fi
    ;;
del)
    [ -z "$DOMAIN" ] && { echo -e "${RED}Guna: arca-tool del <domain>${NC}"; exit 1; }
    cp "$CFG" "$CFG.bak-$(date +%s)"
    RES=$(pyedit del "$DOMAIN") || { echo -e "${RED}Gagal proses ($RES) - struktur config x macam dijangka.${NC}"; exit 1; }
    if [ "$RES" = "NOTFOUND" ]; then
        echo -e "${YELLOW}X jumpa: $DOMAIN${NC}"
        exit 0
    fi
    if xray run -test -c "$CFG" >/tmp/arca-tool-test.log 2>&1; then
        systemctl restart xray >/dev/null && sleep 1 && systemctl is-active xray
        echo -e "${GREEN}Buang: $DOMAIN (x ikut $TAGNAME lagi, exit direct)${NC}"
    else
        echo -e "${RED}Config rosak lepas buang - revert. Log:${NC}"
        cat /tmp/arca-tool-test.log
        cp "$(ls -t "$CFG".bak-* | head -1)" "$CFG"
        exit 1
    fi
    ;;
*)
    echo "Guna: arca-tool list | arca-tool add <domain> | arca-tool del <domain>"
    echo "Config dikesan: $CFG (tag: $TAGNAME)"
    ;;
esac
