#!/bin/zsh
# Membuat ulang gambar README dari data contoh.
#   uji/gambar.sh             hasilnya di uji/.hasil/gambar, untuk dilihat dulu
#   uji/gambar.sh --pasang    menyalin hasil terakhir itu ke docs/
cd ${0:A:h}
source bantu/pustaka.sh
HASIL=$PWD/.hasil/cepat; GAMBAR=$PWD/.hasil/gambar; mkdir -p $HASIL $GAMBAR
if [[ $1 == --pasang ]]; then
  [[ -f $GAMBAR/lengkap ]] || { print "Belum ada gambar yang lengkap. Jalankan uji/gambar.sh dulu."; exit 1 }
  cp $GAMBAR/*.(png|gif) ../docs/ && print "Tersalin ke docs/. Lihat bedanya dengan: git status docs"; exit
fi

pustaka $HASIL -O || exit 1
identitas $HASIL/gambar.plist gambar $(sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' ../Tirta.xcodeproj/project.pbxproj | head -1)
swiftc -O -I $HASIL -L $HASIL -lTirtaKit $SDK -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker $HASIL/gambar.plist \
  gambar/*.swift bantu/{periksa,contoh}.swift -o $HASIL/gambar > $HASIL/log 2>&1 || { grep error: $HASIL/log; exit 1 }
print "Memotret, sekitar satu menit..."
rm -f $GAMBAR/lengkap
CFFIXED_USER_HOME=$(mktemp -d -t tirta-gambar) perl -e 'alarm 150; exec @ARGV' $HASIL/gambar $GAMBAR; s=$?
defaults delete test.tirta.uji-gambar 2>/dev/null
[[ $s == 0 ]] || { print "Belum lengkap."; exit 1 }
touch $GAMBAR/lengkap
print "Lihat dulu di uji/.hasil/gambar, lalu pasang dengan: uji/gambar.sh --pasang"
