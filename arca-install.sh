#!/bin/sh
# arca-install.sh v5 - pasang tunnel Arca ke satu VPS (jalankan kat ROUTER)
# Guna:  sh /root/arca-install.sh IP USER PASSWORD [PORT[,PORT2,...]] [PORT_BUNGKUS]      (tambah, yang lama kekal)
#        sh /root/arca-install.sh ganti IP USER PASSWORD [PORT[,PORT2,...]] [PORT_BUNGKUS]  (pusat baru; padam SEMUA pusat lain bila yang baru dah hidup)
#        sh /root/arca-install.sh buang IP [IP...]   (padam tunnel ke IP itu)
#        sh /root/arca-install.sh senarai            (tunjuk pusat yang Arca sambung)
# v5: mod ganti / buang / senarai untuk tukar pusat. Mod bungkus guna port setempat sendiri bagi setiap IP (dulu semua guna 2201,
#     jadi dua tunnel bungkus berlanggar). Pusat lama dipadam cuma selepas pusat baru TUNNEL_HIDUP; kalau tidak, pusat lama dibiarkan.
# v4: kalau PORT_BUNGKUS diberi, SSH dibungkus dalam Xray Shadowsocks (kata laluan sama dengan password akaun)
#     supaya tak dikesan dan disekat sebagai SSH oleh rangkaian. Pusat mesti jalankan pusat-sshwrap.sh dahulu.
# v3: boleh bagi beberapa port (contoh 2222,22). Kalau satu port tersangkut, tukar ke port seterusnya sendiri.
#     Sambungan yang tersangkut (data tak sampai) dikesan dan dimulakan semula tanpa tunggu selama-lamanya.
# Baris lengkap (IP dan password sebenar) dipaparkan oleh geo-vps.sh kat VPS.
R=${R:-/root}; RC=${RC:-/etc/rc.local}
MODE=pasang
case "$1" in ganti|buang|senarai) MODE=$1; shift;; esac
IPRE='^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'
ire() { printf '%s' "$1" | sed 's/\./\\./g'; }   # IP jadi regex (titik literal)

# senarai IP yang ada fail tunnel (cuma nama yang sah IP)
ada_ip() {
  for _f in $R/tunnel-*.sh; do
    [ -f "$_f" ] || continue
    _i=${_f##*/tunnel-}; _i=${_i%.sh}
    echo "$_i" | grep -Eq "$IPRE" && echo "$_i"
  done
}
# port setempat mod bungkus untuk satu IP (baca dari failnya; kosong kalau bukan mod bungkus)
lp_ip() { sed -n '/^IP=/{s/.* LP=\([0-9][0-9]*\);.*/\1/p;q}' "$R/tunnel-$1.sh" 2>/dev/null; }
# hentikan semua proses tunnel untuk satu IP (tak sentuh failnya)
henti_ip() {
  _i=$1; _r=$(ire "$_i"); _lp=$(lp_ip "$_i")
  kill $(ps w | grep -E "[t]unnel-$_r\.sh" | awk '{print $1}') 2>/dev/null
  kill $(ps w | grep -E "[d]bclient.*@$_r( |\$)" | awk '{print $1}') 2>/dev/null
  kill $(ps w | grep -E "[w]rap-$_r\.json" | awk '{print $1}') 2>/dev/null
  [ -n "$_lp" ] && kill $(ps w | grep "[d]bclient" | grep -- " -p $_lp " | awk '{print $1}') 2>/dev/null
  return 0
}
# buang kunci host satu IP sahaja (tak kena IP lain yang awalannya sama, contoh 10.1.1.1 vs 10.1.1.11)
kunci_buang() { sed -E -i "/^\[?$(ire "$1")([]:, ]|\$)/d" $R/.ssh/known_hosts 2>/dev/null; return 0; }
# padam satu IP sepenuhnya: proses, fail tunnel, fail bungkus, log, kunci host
padam_ip() {
  _i=$1
  henti_ip "$_i"; sleep 1; henti_ip "$_i"
  rm -f "$R/tunnel-$_i.sh" "$R/wrap-$_i.json" "/tmp/tun-$_i.log"
  kunci_buang "$_i"
  echo "  dipadam: $_i"
}
bina_pulih() {   # fail pulih /root/arca-restore.sh (ada password, simpan elok-elok)
  O=$R/arca-restore.sh
  {
  echo '#!/bin/sh'
  echo 'opkg update >/dev/null 2>&1; opkg install sshpass >/dev/null 2>&1'
  for f in $R/tunnel-*.sh; do
    [ -f "$f" ] || continue
    echo "cat > $f <<'EOS'"
    cat $f
    echo "EOS"
    echo "chmod +x $f"
  done
  cat <<'EOT'
sed -i '/sleep 30; \/root\/tunnel/d' /etc/rc.local
grep -q 'for t in /root/tunnel' /etc/rc.local || sed -i '1a (sleep 20; for t in /root/tunnel-*.sh; do /bin/sh $t >/dev/null 2>&1 & done) >/dev/null 2>&1 &' /etc/rc.local
for t in /root/tunnel-*.sh; do (nohup /bin/sh $t >/dev/null 2>&1 &); done
sleep 20; ps w | grep "[d]bclient" | grep -v sshpass | grep -o "@[0-9.]*"
EOT
  } > $O
  chmod 600 $O
}
senarai_pusat() {
  _n=0
  for _i in $(ada_ip); do
    _n=$((_n+1)); _r=$(ire "$_i"); _lp=$(lp_ip "$_i")
    if [ -n "$_lp" ]; then _m="bungkus"; ps w | grep "[d]bclient" | grep -q -- " -p $_lp " && _s=SAMBUNG || _s="tak sambung"
    else _m="terus"; ps w | grep -E "[d]bclient.*@$_r( |\$)" >/dev/null && _s=SAMBUNG || _s="tak sambung"; fi
    echo "  $_i  ($_m)  $_s"
  done
  [ "$_n" = 0 ] && echo "  (tiada tunnel)"
  return 0
}

case "$MODE" in
  senarai) echo "Pusat yang Arca sambung:"; senarai_pusat; exit 0;;
  buang)
    [ $# -ge 1 ] || { echo "Guna: sh $R/arca-install.sh buang IP [IP...]"; exit 1; }
    for x in "$@"; do echo "$x" | grep -Eq "$IPRE" || { echo "RALAT: IP '$x' tak sah. Tiada apa dipadam."; exit 1; }; done
    for x in "$@"; do [ -f "$R/tunnel-$x.sh" ] || echo "  tak ada tunnel ke $x"; done
    for x in "$@"; do [ -f "$R/tunnel-$x.sh" ] && padam_ip "$x"; done
    bina_pulih
    echo "Pusat yang tinggal:"; senarai_pusat
    exit 0;;
esac

IP=$1; U=$2; PW=$3; DB=$(echo "${4:-109}" | tr ',' ' '); WP=$5

[ -n "$IP" ] && [ -n "$U" ] && [ -n "$PW" ] || { echo "Guna: sh $R/arca-install.sh [ganti] IP USER PASSWORD [PORT]"; exit 1; }
echo "$IP" | grep -Eq "$IPRE" || { echo "RALAT: IP '$IP' tak sah. Guna IP VPS sebenar."; exit 1; }
case "$PW" in PASSWORD|PASSWORD_*|*DARI_VPS*) echo "RALAT: password tu contoh. Guna password sebenar dari geo-vps.sh."; exit 1;; esac
for p in $DB; do echo "$p" | grep -Eq '^[0-9]+$' || { echo "RALAT: port '$p' tak sah."; exit 1; }; done
if [ -n "$WP" ]; then
  echo "$WP" | grep -Eq '^[0-9]+$' || { echo "RALAT: port bungkus '$WP' tak sah."; exit 1; }
  echo "$PW" | grep -Eq '^[A-Za-z0-9]+$' || { echo "RALAT: mod bungkus perlukan password huruf dan nombor sahaja."; exit 1; }
  [ "$(echo $DB | wc -w)" = 1 ] || { echo "RALAT: mod bungkus guna SATU port SSH sahaja (port SSH kat pusat)."; exit 1; }
fi

command -v xray >/dev/null 2>&1 || echo "AMARAN: xray tak ada kat router (tunnel perlukan dia)."
command -v dbclient >/dev/null 2>&1 || echo "AMARAN: dbclient tak ada kat router."

# port setempat bungkus: tetap untuk satu IP, lain untuk IP lain (jarak 22000-24999, bukan 2201 lama)
LP=2201
if [ -n "$WP" ]; then
  LP=$(echo "$IP" | awk -F. '{print 22000 + (($1*7 + $2*13 + $3*31 + $4*61) % 3000)}')
  for _k in 1 2 3 4 5 6 7 8; do   # elak sama dengan port bungkus atau tunnel bungkus IP lain
    _c=0; [ "$LP" = "$WP" ] && _c=1
    for _i in $(ada_ip); do [ "$_i" != "$IP" ] && [ "$(lp_ip "$_i")" = "$LP" ] && _c=1; done
    [ "$_c" = 0 ] && break; LP=$((LP+1))
  done
fi
# LP lama (tunnel versi lama untuk IP ini) supaya prosesnya dihentikan sebelum ditulis ganti
OLDLP=$(lp_ip "$IP")

# 1. skrip tunnel untuk VPS ini
if [ -n "$WP" ]; then
cat > $R/tpl.$$ <<'EOS'
#!/bin/sh
IP=__IP__; U=__U__; P='__P__'; WP=__WP__; DB=__DB__; LP=__LP__; TP=1081
LOG=/tmp/tun-$IP.log; WC=/root/wrap-$IP.json
kxw() { kill $(ps w | grep "[w]rap-$IP.json" | awk '{print $1}') 2>/dev/null; }
mati() { kill $(ps w | grep "[d]bclient.* -p $LP " | awk '{print $1}') 2>/dev/null; kxw; }
tersangkut() { netstat -tn 2>/dev/null | awk -v a="$IP:$WP" -v b="127.0.0.1:$LP" '($5==a || $5==b) && ($3>0 || $6=="SYN_SENT"){f=1} END{exit !f}'; }
hidup() { ps w | grep "[d]bclient" | grep -q " -p $LP "; }
while true; do
  ps w | grep -q "[m]ysocks.json" || { echo '{"inbounds":[{"listen":"127.0.0.1","port":1080,"protocol":"socks"}],"outbounds":[{"protocol":"freedom"}]}' > /root/mysocks.json; (xray run -c /root/mysocks.json >/dev/null 2>&1 &); }
  ps w | grep -q "[w]rap-$IP.json" || { echo '{"log":{"loglevel":"warning"},"inbounds":[{"listen":"127.0.0.1","port":__LP__,"protocol":"dokodemo-door","settings":{"address":"127.0.0.1","port":__DB__,"network":"tcp"}}],"outbounds":[{"protocol":"shadowsocks","settings":{"servers":[{"address":"__IP__","port":__WP__,"method":"chacha20-ietf-poly1305","password":"__P__"}]}}]}' > $WC; (xray run -c $WC >/dev/null 2>&1 &); sleep 1; }
  sleep 2
  sshpass -p "$P" dbclient -y -N -K 20 -p $LP -R $TP:127.0.0.1:1080 $U@127.0.0.1 >$LOG 2>&1 &
  sleep 15
  if grep -qi "forward request failed" $LOG; then mati; sleep 10; continue; fi
  if ! hidup; then kxw; sleep 3; continue; fi
  if tersangkut; then mati; sleep 3; continue; fi
  S=0
  while hidup; do
    sleep 10
    if tersangkut; then S=$((S+1)); else S=0; fi
    [ $S -ge 2 ] && { mati; break; }
  done
  sleep 5
done
EOS
else
cat > $R/tpl.$$ <<'EOS'
#!/bin/sh
IP=__IP__; U=__U__; P='__P__'; PORTS="__DB__"; TP=1081
LOG=/tmp/tun-$IP.log; K=0
set -- $PORTS; N=$#
mati() { kill $(ps w | grep "[d]bclient.*@$IP" | awk '{print $1}') 2>/dev/null; }
tersangkut() { netstat -tn 2>/dev/null | awk -v t="$IP:$DB" '$5==t && ($3>0 || $6=="SYN_SENT"){f=1} END{exit !f}'; }
hidup() { ps w | grep "[d]bclient" | grep -q "@$IP"; }
while true; do
  ps w | grep -q "[m]ysocks.json" || { echo '{"inbounds":[{"listen":"127.0.0.1","port":1080,"protocol":"socks"}],"outbounds":[{"protocol":"freedom"}]}' > /root/mysocks.json; (xray run -c /root/mysocks.json >/dev/null 2>&1 &); }
  sleep 2
  DB=$(echo $PORTS | cut -d' ' -f$((K % N + 1)))
  sshpass -p "$P" dbclient -y -N -K 20 -p $DB -R $TP:127.0.0.1:1080 $U@$IP >$LOG 2>&1 &
  sleep 15
  if grep -qi "forward request failed" $LOG; then mati; sleep 10; continue; fi
  if ! hidup; then K=$((K+1)); sleep 3; continue; fi
  if tersangkut; then mati; K=$((K+1)); sleep 3; continue; fi
  S=0
  while hidup; do
    sleep 10
    if tersangkut; then S=$((S+1)); else S=0; fi
    [ $S -ge 2 ] && { mati; K=$((K+1)); break; }
  done
  sleep 5
done
EOS
fi
PE=$(printf '%s' "$PW" | sed 's/[&/\\]/\\&/g')
sed -e "s/__IP__/$IP/" -e "s/__U__/$U/" -e "s/__P__/$PE/" -e "s/__DB__/$DB/" -e "s/__WP__/$WP/" -e "s/__LP__/$LP/g" $R/tpl.$$ > $R/tunnel-$IP.sh
rm -f $R/tpl.$$
chmod +x $R/tunnel-$IP.sh

# 2. mula sendiri bila router hidup (sekali sahaja)
sed -i '/sleep 30; \/root\/tunnel/d' $RC
grep -q 'for t in /root/tunnel' $RC || sed -i '1a (sleep 20; for t in /root/tunnel-*.sh; do /bin/sh $t >/dev/null 2>&1 & done) >/dev/null 2>&1 &' $RC

# 3. matikan Localhost Proxy Passwall kalau ada
[ "$(uci -q get passwall.@global[0].localhost_proxy)" = 1 ] && { uci set passwall.@global[0].localhost_proxy=0; uci commit passwall; [ -x /etc/init.d/passwall ] && /etc/init.d/passwall restart; }

# 4. buang kunci host lama, hentikan tunnel lama untuk IP ini sahaja, mula
kunci_buang "$IP"
henti_ip "$IP"
[ -n "$OLDLP" ] && kill $(ps w | grep "[d]bclient" | grep -- " -p $OLDLP " | awk '{print $1}') 2>/dev/null
(nohup sh $R/tunnel-$IP.sh >/dev/null 2>&1 &)

# 5. pasang sshpass sendiri bila internet ada
if ! command -v sshpass >/dev/null 2>&1; then
  (nohup sh -c 'while ! command -v sshpass >/dev/null 2>&1; do ping -c1 -W3 8.8.8.8 >/dev/null 2>&1 && { opkg update >/dev/null 2>&1; opkg install sshpass >/dev/null 2>&1; }; sleep 20; done' >/dev/null 2>&1 &)
  echo "sshpass belum ada. Dipasang sendiri di latar bila internet ada."
fi

# 6. bina fail pulih /root/arca-restore.sh (ada password, simpan elok-elok)
bina_pulih

echo "Tunnel ke $IP dimulakan (port: $DB${WP:+, bungkus: $WP}). Menunggu 30 saat..."
sleep 30
RES=gagal
if [ -n "$WP" ]; then ps w | grep "[d]bclient" | grep -q -- " -p $LP " && RES=ada
else ps w | grep -E "[d]bclient.*@$(ire "$IP")( |\$)" >/dev/null && RES=ada; fi
if [ "$RES" = ada ]; then
  BAD=$(netstat -tn 2>/dev/null | awk -v ip="$IP" -v lo="127.0.0.1:$LP" -v wp="$WP" '{n=split($5,a,":"); if ((a[1]==ip || ($5==lo && wp != "")) && ($3>0 || $6=="SYN_SENT")) f=1} END{print f+0}')
  if [ "$BAD" = 1 ]; then RES=tersangkut; echo "TUNNEL_TERSANGKUT (data tak sampai ke pusat). Dia akan cuba lagi sendiri. Tunggu 30 saat dan semak status kat pusat."
  else RES=hidup; echo "TUNNEL_HIDUP"; fi
else
  echo "TUNNEL_GAGAL. Semak: cat /tmp/tun-$IP.log"
  if [ -n "$WP" ]; then xray run -test -c $R/wrap-$IP.json 2>&1 | tail -3; fi
fi
echo "Fail pulih: $O (download guna SFTP dan simpan, ada password)."

# 7. mod ganti: padam pusat lain, tapi cuma bila pusat baru dah hidup
if [ "$MODE" = ganti ]; then
  LAIN=$(ada_ip | grep -vxF "$IP")
  if [ "$RES" = hidup ]; then
    if [ -n "$LAIN" ]; then
      echo "Pusat baru dah hidup. Padam sambungan ke pusat lama:"
      for x in $LAIN; do padam_ip "$x"; done
      bina_pulih
    else
      echo "Tiada pusat lain untuk dipadam."
    fi
    echo "Pusat yang Arca sambung sekarang:"; senarai_pusat
    echo "SIAP_GANTI"
  else
    echo "Pusat baru BELUM hidup, jadi pusat lama TAK dipadam (supaya Arca tak terputus)."
    echo "Betulkan dulu (IP, port, firewall pusat baru), lepas tu jalankan baris yang sama lagi."
    echo "Nak padam pusat lama sekarang juga: sh $R/arca-install.sh buang IP_LAMA"
    [ -n "$LAIN" ] && { echo "Pusat lama yang masih ada:"; for x in $LAIN; do echo "  $x"; done; }
  fi
fi
