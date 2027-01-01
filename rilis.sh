#!/bin/zsh
# Membuat file rilis: satu zip untuk Apple Silicon (M series) dan satu untuk Intel.
#   ./rilis.sh
# Nomor versinya diambil dari proyek Xcode. Hasilnya di build/rilis/, dan tidak ada yang diunggah.
cd ${0:A:h}
HASIL=$PWD/build/rilis
typeset -A CHIP=(arm64 AppleSilicon x86_64 Intel)

[[ -z $(git status --porcelain -- Tirta Tirta.xcodeproj) ]] || print "Perhatian: ada perubahan kode yang belum di-commit, dan ikut masuk ke hasilnya."
rm -rf $HASIL; mkdir -p $HASIL

gagal() { print -u2 "$1: $2"; return 1 }

# buat <arsitektur>: membangun, memeriksa, lalu membungkus satu versi.
buat() {
  local arsitektur=$1 kerja=$HASIL/.kerja/$1 app versi zip
  mkdir -p $kerja
  xcodebuild -project Tirta.xcodeproj -scheme Tirta -configuration Release -destination 'generic/platform=macOS' \
    ARCHS=$arsitektur ONLY_ACTIVE_ARCH=NO -derivedDataPath $kerja build > $kerja/log 2>&1 \
    || { grep error: $kerja/log | sort -u >&2; gagal $arsitektur "gagal dibangun, lihat $kerja/log"; return 1 }
  app=$kerja/Build/Products/Release/Tirta.app

  [[ $(lipo -archs $app/Contents/MacOS/Tirta) == $arsitektur ]] || { gagal $arsitektur "isinya bukan hanya $arsitektur"; return 1 }
  codesign --verify --deep --strict $app || { gagal $arsitektur "tanda tangannya rusak"; return 1 }
  [[ $(codesign -dv $app 2>&1) == *flags=*runtime* ]] || { gagal $arsitektur "hardened runtime mati"; return 1 }

  versi=$(plutil -extract CFBundleShortVersionString raw $app/Contents/Info.plist) || return 1
  [[ $versi == 0.* ]] && versi+=-beta
  zip=$HASIL/Tirta-$versi-$CHIP[$arsitektur].zip
  ditto -c -k --keepParent $app $zip || { gagal $arsitektur "gagal dibungkus"; return 1 }
}

print "Membangun untuk Apple Silicon dan Intel..."
buat arm64 & a=$!; buat x86_64 & b=$!
wait $a; hasilA=$?; wait $b; hasilB=$?
(( hasilA == 0 && hasilB == 0 )) || { print "Rilis tidak dibuat."; exit 1 }
rm -rf $HASIL/.kerja

print "\nSiap di build/rilis/. Untuk catatan rilis:\n"
print "| Mac Anda | File | SHA-256 |\n| --- | --- | --- |"
for arsitektur nama in arm64 "Apple Silicon (M1 atau lebih baru)" x86_64 Intel; do
  zip=($HASIL/Tirta-*-$CHIP[$arsitektur].zip)
  print "| $nama | \`${zip:t}\` | \`$(shasum -a 256 $zip | cut -d' ' -f1)\` |"
done
