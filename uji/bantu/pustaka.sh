# Dipakai uji.sh dan gambar.sh, dari dalam folder uji/.
#   pustaka <folder hasil> <-Onone atau -O>
# Kode aplikasinya dijadikan pustaka, dan hanya dibangun ulang kalau kodenya berubah.
setopt extended_glob
SDK=(-swift-version 5 -target $(uname -m)-apple-macosx14.0)

pustaka() {
  local h=$1 mode=$2 sidik
  sidik=$({ cat bantu/pustaka.sh ../Tirta/**/*.swift; swiftc --version } 2>/dev/null | shasum)
  [[ -f $h/libTirtaKit.a && $sidik == "$(cat $h/sidik 2>/dev/null)" ]] && return
  print "Menyiapkan pustaka..."
  mkdir -p $h; : > $h/sidik
  rsync -a --delete ../Tirta/ $h/kode/
  (
    cd $h/kode
    # Beberapa isinya dibuka supaya bisa diisi data contoh.
    sed -i '' -E 's/private\(set\) var (advice|mini|frame|verdict|replay|menuBar)([ :])/var \1\2/; s/private var (loop|pickedOn|buffer|isDark)([ :])/var \1\2/' SystemMonitor.swift
    sed -i '' -E 's/private\(set\) var (archive|episodes)/var \1/' History/Replay.swift
    sed -i '' 's/private(set) var book/var book/' Week/WeekLog.swift
    # gelapUji: layarnya dianggap mati. bekuUji: Mac ini tidak dibaca sama sekali, jadi data contohnya tidak mungkin tertimpa.
    sed -i '' -E 's/isDark = CGDisplayIsAsleep\(CGMainDisplayID\(\)\) != 0/isDark = gelapUji/; s/func (restart|refreshApps)\(\) \{/&\
        if bekuUji { return }/; s/^private actor Sampler/var gelapUji = false, bekuUji = false\
private actor Sampler/' SystemMonitor.swift
    [[ $(grep -c 'if bekuUji { return }' SystemMonitor.swift) == 2 && $(grep -c 'isDark = gelapUji' SystemMonitor.swift) == 1 ]] || { print "SystemMonitor.swift sudah berubah; sesuaikan bantu/pustaka.sh."; exit 1 }
    swiftc $mode -wmo -num-threads 8 -enable-testing -parse-as-library -module-name TirtaKit -emit-module -emit-module-path $h/TirtaKit.swiftmodule \
      -emit-library -static -o $h/libTirtaKit.a $SDK **/*.swift~TirtaApp.swift > $h/log-pustaka 2>&1 || { grep error: $h/log-pustaka | sort -u; exit 1 }
  ) || return 1
  print $sidik > $h/sidik
}

# identitas <berkas> <nama> <versi>: Info.plist yang ditanam ke program uji.
identitas() {
  print -r '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>test.tirta.uji-'$2'</string><key>CFBundleName</key><string>Uji Tirta</string><key>CFBundleShortVersionString</key><string>'$3'</string><key>LSUIElement</key><true/></dict></plist>' > $1
}
