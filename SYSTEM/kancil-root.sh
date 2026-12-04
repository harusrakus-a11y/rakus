#!/bin/bash
# kancil-root: buat path / dan /vless sama-sama boleh guna VLESS (SSH WS di / tak diusik). Selamat dijalankan berulang kali.
fs=$(grep -rlE 'location[[:space:]]+[=~^*]*[[:space:]]*/vless([[:space:]]*\{)?[[:space:]]*$' /etc/nginx 2>/dev/null)
[ -z "$fs" ] && { echo "TAK JUMPA location /vless dalam nginx"; exit 1; }
b=/root/nginx-bak-$(date +%H%M%S); mkdir -p $b; chg=0
export ROOT='    location = / {
        # kancil-root
        rewrite ^ /vless last;
    }'
for f in $fs; do
  k="$b/$(echo $f | tr / _)"; cp "$f" "$k"
  if grep -q kancil-root "$k"; then echo "OK   $f: / dah siap sebelum ni"; continue; fi
  claim=$(awk '
  function cnt(s,  o,c,t){t=s;o=gsub(/\{/,"{",t);t=s;c=gsub(/\}/,"}",t);return o-c}
  function chk(){ if(blk ~ /proxy_pass/){match(blk,/proxy_pass[^;]*;/);print substr(blk,RSTART,RLENGTH);exit} inb=0 }
  { if(inb){blk=blk $0 "\n"; d+=cnt($0); if($0 ~ /\{/) seen=1; if(seen && d<=0) chk(); next}
    if($0 ~ /location[ \t]+(\^~[ \t]+)?\/[ \t]*(\{)?[ \t]*$/){inb=1;blk=$0 "\n";d=cnt($0);seen=($0 ~ /\{/); if(seen && d<=0) chk(); next} }' "$k")
  export HR=$(grep -cE 'location[[:space:]]+=[[:space:]]+/([[:space:]]*\{)?[[:space:]]*$' "$k")
  dom=$(grep -hoE 'server_name[^;]*' "$k" | tr ' ' '\n' | grep -E '^\*\.' | sed 's/^\*\.//' | sort -u | sed 's/\./\\./g' | paste -sd'|')
  export CLAIMED=0 INS=""
  if [ -n "$claim" ]; then
    [ -z "$dom" ] && { echo "SKIP $f: / dipakai servis lain ($claim) dan tak jumpa server_name *.domain"; continue; }
    CLAIMED=1
    INS=$(printf '        # kancil-root\n        set $kv 0;\n        if ($host ~* "^.+\\.(%s)$") { set $kv 1; }\n        if ($http_sec_websocket_key = "") { set $kv 0; }\n        if ($kv = 1) { rewrite ^/$ /vless last; }' "$dom")
  elif [ "$HR" -gt 0 ]; then echo "OK   $f: / dah ada VLESS"; continue; fi
  res=$(awk '
  function cnt(s,  o,c,t){t=s;o=gsub(/\{/,"{",t);t=s;c=gsub(/\}/,"}",t);return o-c}
  function done(  n,i,L,ok){
    if(kind==1){
      if(CL==1 && blk ~ /proxy_pass/ && blk !~ /kancil-root/){
        n=split(blk,L,"\n"); ok=0
        for(i=1;i<n;i++){print L[i]; if(!ok && L[i] ~ /\{/){print ins; ok=1; ni++}}
      } else printf "%s",blk
    } else if(kind==2){
      if(CL==1 && blk ~ /proxy_pass[^;]*\/vless;/ && blk !~ /kancil-root/) nd++
      else printf "%s",blk
    } else {
      printf "%s",blk
      if(CL!=1 && ENVIRON["HR"]==0){print root; na++}
    }
  }
  function start(){inb=1;blk=$0 "\n";d=cnt($0);seen=($0 ~ /\{/); if(seen && d<=0){done();inb=0}}
  BEGIN{ins=ENVIRON["INS"];root=ENVIRON["ROOT"];CL=ENVIRON["CLAIMED"]}
  { if(inb){blk=blk $0 "\n"; d+=cnt($0); if($0 ~ /\{/) seen=1; if(seen && d<=0){done();inb=0} next}
    if($0 ~ /location[ \t]+(\^~[ \t]+)?\/[ \t]*(\{)?[ \t]*$/){kind=1;start();next}
    if($0 ~ /location[ \t]+=[ \t]+\/[ \t]*(\{)?[ \t]*$/){kind=2;start();next}
    if($0 ~ /location[ \t]+[=~^*]*[ \t]*\/vless([ \t]*\{)?[ \t]*$/){kind=3;start();next}
    print }
  END{print "ni=" ni+0 " nd=" nd+0 " na=" na+0 > "/dev/stderr"}' "$k" 2>&1 >/tmp/ng.new)
  case "$res" in
    "ni=0 nd=0 na=0") echo "TAK UBAH $f: tiada apa nak diubah";;
    *) cat /tmp/ng.new > "$f"; chg=1
       if [ "$CLAIMED" = 1 ]; then echo "BARU $f: / ke VLESS ikut host *.$(echo "$dom" | tr -d '\\') (SSH WS di / tak diusik) [$res]"
       else echo "BARU $f: / ditambah ke VLESS [$res]"; fi;;
  esac
done
[ $chg = 0 ] && exit 0
if nginx -t 2>/tmp/ng.err; then
  systemctl reload nginx 2>/dev/null || nginx -s reload
  echo "SIAP: nginx reload (backup: $b)"
else
  cat /tmp/ng.err
  for f in $fs; do cat "$b/$(echo $f | tr / _)" > "$f"; done
  echo "GAGAL, nginx dipulangkan macam asal"
fi
