#!/bin/zsh
# Menjalankan uji Tirta. Tanpa nama, semuanya dijalankan.
#   uji/uji.sh              semua uji
#   uji/uji.sh klik panah   hanya yang disebut
setopt extended_glob
cd ${0:A:h}
LOGIKA=(catatan minggu saran jendela-mini panah)
BERGANTIAN=(klik tombol)
BERWAKTU=(gerak layar-mati)
for n in $@; do [[ -d kasus/$n ]] || { print "Tidak ada uji bernama $n. Yang ada: $LOGIKA $BERGANTIAN $BERWAKTU"; exit 2 }; done

HASIL=$PWD/.hasil; mkdir -p $HASIL/{log,plist,app}
RUMAH=$(mktemp -d -t tirta-uji) # catatan contoh ditulis di sini, bukan di Library Anda
SDK=(-swift-version 5 -target $(uname -m)-apple-macosx14.0)

# Kode aplikasinya dijadikan pustaka, dan hanya dibangun ulang kalau kodenya berubah.
# Beberapa isinya dibuka supaya ujinya bisa mengisi data contoh.
pustaka() {
  rsync -a --delete ../Tirta/ $HASIL/kode/
  cd $HASIL/kode
  sed -i '' -E 's/private\(set\) var (advice|mini|frame|verdict|replay|menuBar)([ :])/var \1\2/; s/private var (loop|pickedOn|buffer|isDark)([ :])/var \1\2/
    s/isDark = CGDisplayIsAsleep\(CGMainDisplayID\(\)\) != 0/isDark = gelapUji/; s/^private actor Sampler/var gelapUji = false\
private actor Sampler/' SystemMonitor.swift
  sed -i '' -E 's/private\(set\) var (archive|episodes)/var \1/' History/Replay.swift
  sed -i '' 's/private(set) var book/var book/' Week/WeekLog.swift
  swiftc -Onone -wmo -num-threads 8 -enable-testing -parse-as-library -module-name TirtaKit -emit-module -emit-module-path $HASIL/TirtaKit.swiftmodule \
    -emit-library -static -o $HASIL/libTirtaKit.a $SDK **/*.swift~TirtaApp.swift > $HASIL/log/pustaka 2>&1 || { grep error: $HASIL/log/pustaka | sort -u; return 1 }
  cd ../..
}
sidik=$({ cat uji.sh ../Tirta/**/*.swift; swiftc --version } 2>/dev/null | shasum)
if [[ ! -f $HASIL/libTirtaKit.a || $sidik != "$(cat $HASIL/sidik 2>/dev/null)" ]]; then
  print "Menyiapkan pustaka..."; : > $HASIL/sidik; pustaka || exit 1; print $sidik > $HASIL/sidik
fi

bangun() {
  local n=$1 p=$HASIL/plist/$1.plist
  print -r '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.tirta.uji-'$n'</string><key>CFBundleName</key><string>Uji Tirta</string><key>LSUIElement</key><true/></dict></plist>' > $p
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
