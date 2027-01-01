#!/bin/zsh
# Menjalankan uji Tirta. Tanpa nama, semuanya dijalankan.
#   uji/uji.sh              semua uji
#   uji/uji.sh klik panah   hanya yang disebut
cd ${0:A:h}
source bantu/pustaka.sh
LOGIKA=(catatan minggu saran jendela-mini panah sensor)
BERGANTIAN=(klik tombol)
BERWAKTU=(gerak layar-mati)
for n in $@; do [[ -d kasus/$n ]] || { print "Tidak ada uji bernama $n. Yang ada: $LOGIKA $BERGANTIAN $BERWAKTU"; exit 2 }; done

HASIL=$PWD/.hasil; mkdir -p $HASIL/{log,plist,app}
RUMAH=$(mktemp -d -t tirta-uji) # catatan contoh ditulis di sini, bukan di Library Anda

pustaka $HASIL -Onone || exit 1

bangun() {
  local n=$1 p=$HASIL/plist/$1.plist
  identitas $p $n 0
  nice swiftc -Onone -I $HASIL -L $HASIL -lTirtaKit $SDK -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker $p kasus/$n/main.swift bantu/*.swift -o $HASIL/app/$n > $HASIL/log/$n.bangun 2>&1
  print $? > $HASIL/log/$n.status
}

jalan() {
  local n=$1; [[ $(<$HASIL/log/$n.status) == 0 ]] || return
  mkdir -p $RUMAH/$n/isi
  CFFIXED_USER_HOME=$RUMAH/$n perl -e 'alarm 120; exec @ARGV' $HASIL/app/$n $RUMAH/$n/isi > $HASIL/log/$n 2>&1
  print $? > $HASIL/log/$n.status
  defaults delete test.tirta.uji-$n 2>/dev/null
}

PILIH=($@); (( $#PILIH )) || PILIH=($LOGIKA $BERGANTIAN $BERWAKTU)
for n in $PILIH; do bangun $n & done; wait
print "Menjalankan..."
# Dua jendela uji yang terbuka bersamaan saling merebut klik, jadi keduanya bergantian. Yang mengukur waktu menunggu uji logika selesai.
{ for n in ${PILIH:*BERGANTIAN}; do jalan $n; done } &
{ for n in ${PILIH:*LOGIKA}; do jalan $n & done; wait; for n in ${PILIH:*BERWAKTU}; do jalan $n & done; wait } &
wait

salah=0
for n in $PILIH; do
  s=$(<$HASIL/log/$n.status)
  if [[ $s == 0 ]]; then print "ok     $n ($(grep -c '^ok' $HASIL/log/$n) pemeriksaan)"; continue; fi
  salah=1; print "GAGAL  $n"; grep error: $HASIL/log/$n.bangun; grep '^GAGAL' $HASIL/log/$n 2>/dev/null
  [[ $s == 142 ]] && print "       tidak selesai dalam 2 menit"
  print "       selengkapnya: uji/.hasil/log/$n"
done
exit $salah
