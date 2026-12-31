#!/bin/zsh
# Membandingkan CPU dan memori dua versi Tirta di latar belakang, pada waktu yang sama.
#   uji/banding.sh                  kode sekarang dibanding rilis terakhir
#   uji/banding.sh v0.5.0-beta      dibanding versi itu
#   DETIK=300 uji/banding.sh        diukur lebih lama
# Tirta yang terpasang dan catatan Anda tidak disentuh.
cd ${0:A:h}
LAMA=${1:-$(git describe --tags --abbrev=0)}; DETIK=${DETIK:-60}
git rev-parse -q --verify "$LAMA^{commit}" > /dev/null || { print "Tidak ada versi bernama $LAMA. Coba: git fetch --tags"; exit 2 }
HASIL=$PWD/.hasil/banding; RUMAH=$(mktemp -d -t tirta-banding)
mkdir -p $HASIL/{sekarang,lama}/kode
rsync -a --delete ../Tirta ../Tirta.xcodeproj $HASIL/sekarang/kode/
kode=$(mktemp -d -t tirta-kode); git -C .. archive $LAMA Tirta Tirta.xcodeproj | tar -x -C $kode; rsync -a --delete $kode/ $HASIL/lama/kode/

bangun() {
  xcodebuild -project $HASIL/$1/kode/Tirta.xcodeproj -scheme Tirta -configuration Release -destination "platform=macOS,arch=$(uname -m)" ARCHS=$(uname -m) -derivedDataPath $HASIL/$1/bangun build > $HASIL/$1/log 2>&1 || { grep error: $HASIL/$1/log | sort -u; return 1 }
  ditto $HASIL/$1/bangun/Build/Products/Release/Tirta.app $RUMAH/$1.app
  plutil -replace CFBundleIdentifier -string test.tirta.banding-$1 $RUMAH/$1.app/Contents/Info.plist
  codesign -f -s - -o runtime $RUMAH/$1.app 2>/dev/null
}
print "Membangun kode sekarang dan $LAMA..."
bangun sekarang & a=$!; bangun lama & b=$!
wait $a && wait $b || { print "Gagal dibangun."; exit 1 }

# Dibuka tersembunyi, masing-masing dengan salinan riwayat Anda di folder sementara.
ASLI="$HOME/Library/Application Support/io.github.insiderhack.Tirta"
typeset -A PROSES
for v in sekarang lama; do
  isi="$RUMAH/rumah-$v/Library/Application Support/test.tirta.banding-$v"; mkdir -p $isi
  for f in History Week; do [[ -d $ASLI/$f ]] && cp -R $ASLI/$f $isi/; done
  open -g -j -n --env CFFIXED_USER_HOME=$RUMAH/rumah-$v $RUMAH/$v.app --args -checksUpdates NO -showsMini NO
done
sleep 3
for v in sekarang lama; do PROSES[$v]=$(pgrep -f "$RUMAH/$v.app/Contents/MacOS/Tirta" | head -1); [[ -n $PROSES[$v] ]] || { print "Versi $v tidak terbuka."; gagal=1 }; done

detik() { ps -o time= -p $1 | awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; print s }' }
if [[ -z $gagal ]]; then
  print "Menunggu 20 detik sampai tenang, lalu mengukur $DETIK detik..."
  sleep 20
  typeset -A AWAL; for v in sekarang lama; do AWAL[$v]=$(detik $PROSES[$v]); done
  sleep $DETIK
  for v in sekarang lama; do
    printf '%-14s CPU %.2f%% dari satu thread, memori %s\n' ${${v/lama/$LAMA}/sekarang/kode sekarang} $(( ($(detik $PROSES[$v]) - AWAL[$v]) * 100.0 / DETIK )) "$(footprint $PROSES[$v] | sed -n 's/.*Footprint: \(.*B\) .*/\1/p' | head -1)"
  done
fi
for v in sekarang lama; do [[ -n $PROSES[$v] ]] && kill $PROSES[$v]; defaults delete test.tirta.banding-$v 2>/dev/null; done
exit ${gagal:-0}
