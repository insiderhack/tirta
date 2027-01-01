import Darwin
import Foundation
@testable import TirtaKit
/// Pembacaan yang mahal dijarangkan tanpa mengubah angkanya, dan penghitung jaringan tahan terhadap jawaban yang aneh.
mulai()

// --- Jeda pembacaan
do {
    var hemat = Paced<Int>(), kali = 0
    let awal = ContinuousClock.now
    func baca(_ detik: Double, _ jeda: Duration = .seconds(4)) -> Int { hemat.value(every: jeda, at: awal + .seconds(detik)) { kali += 1; return kali } }
    cek("pertama: langsung dibaca", baca(0) == 1)
    cek("sebelum jedanya habis: nilai lama", baca(2) == 1 && baca(3.9) == 1 && kali == 1)
    cek("tepat saat jedanya habis: dibaca lagi", baca(4) == 2)
    cek("jedanya dihitung dari pembacaan terakhir", baca(7.9) == 2 && baca(8) == 3)
    cek("jeda nol: selalu dibaca", baca(8.1, .zero) == 4 && baca(8.1, .zero) == 5)
    cek("jeda dipendekkan: yang sudah lama langsung dibaca", baca(40, .seconds(300)) == 5 && baca(40, .seconds(30)) == 6)
    var goyah = Paced<Int>(), ke = 0
    func coba(_ detik: Double) -> Int { goyah.value(every: .seconds(300), at: awal + .seconds(detik), isGood: { $0 > 0 }) { ke += 1; return ke < 3 ? 0 : ke } }
    cek("yang gagal tidak disimpan: dicoba lagi sampai berhasil", coba(0) == 0 && coba(2) == 0 && coba(4) == 3 && coba(6) == 3)
}

// --- Jaringan
/// Cara lama: nama setiap antarmuka ditanyakan satu per satu ke macOS.
func caraLama(_ raw: UnsafeRawBufferPointer) -> (UInt64, UInt64) {
    var masuk: UInt64 = 0, keluar: UInt64 = 0, at = 0
    while at + MemoryLayout<if_msghdr>.size <= raw.count {
        let kepala = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr.self)
        guard kepala.ifm_msglen > 0 else { break }
        if Int32(kepala.ifm_type) == RTM_IFINFO2, at + MemoryLayout<if_msghdr2>.size <= raw.count {
            let pesan = raw.loadUnaligned(fromByteOffset: at, as: if_msghdr2.self)
            var nama = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
            if if_indextoname(UInt32(pesan.ifm_index), &nama) != nil, String(cString: nama).hasPrefix("en") { masuk += pesan.ifm_data.ifi_ibytes; keluar += pesan.ifm_data.ifi_obytes }
        }
        at += Int(kepala.ifm_msglen)
    }
    return (masuk, keluar)
}
let jawaban = NetworkSampler.reply() ?? []
jawaban.withUnsafeBytes { raw in
    let baru = NetworkSampler.totals(in: raw), lama = caraLama(raw)
    cek("jaringan: sama persis dengan cara lama", baru == lama, "\(baru.0) masuk, \(baru.1) keluar")
    cek("jaringan: ada yang terbaca", baru.0 > 0)
    // Jawaban yang terpotong di mana pun tidak boleh membuat Tirta membaca di luar batasnya.
    var aman = true
    for panjang in stride(from: 0, through: raw.count, by: 7) { let t = NetworkSampler.totals(in: UnsafeRawBufferPointer(rebasing: raw[..<panjang])); aman = aman && t.0 <= baru.0 && t.1 <= baru.1 }
    cek("jaringan: jawaban terpotong aman", aman)
}
// Panjang nama yang mustahil: antarmukanya dilewati, bukan dibaca sampai ke pesan berikutnya.
var rusak = jawaban, at = 0
while at + MemoryLayout<if_msghdr2>.size + 8 <= rusak.count {
    let panjang = Int(rusak[at]) | Int(rusak[at + 1]) << 8
    guard panjang > 0 else { break }
    if Int32(rusak[at + 3]) == RTM_IFINFO2 { rusak[at + MemoryLayout<if_msghdr2>.size + 5] = 255 }
    at += panjang
}
cek("jaringan: panjang nama yang mustahil dilewati", rusak.withUnsafeBytes { NetworkSampler.totals(in: $0) } == (0, 0))

// --- Suhu
var suhu = ThermalSampler()
let satu = suhu.sample(isPrecise: false).celsius
cek("suhu: masuk akal", satu.map { (5..<130).contains($0) } ?? true, satu.map { "\(Int($0))°" } ?? "tidak dilaporkan")
#if arch(arm64)
// Suhu chip bergerak terus. Jadi nilai yang tetap berarti tidak dibaca ulang, dan yang berubah berarti dibaca.
if satu != nil {
    var tetap = true
    for _ in 0..<6 { usleep(300_000); tetap = tetap && suhu.sample(isPrecise: false).celsius == satu }
    cek("suhu: dalam jedanya tidak dibaca ulang", tetap)
    var berubah = false
    for _ in 0..<20 where !berubah { usleep(300_000); berubah = suhu.sample(isPrecise: true).celsius != satu }
    cek("suhu: saat merekam dibaca setiap kali", berubah)
}
#endif

// --- Menu bar: setiap perubahan membuat macOS menggambar ulang tombolnya, jadi yang tidak terlihat bedanya tidak boleh berubah.
func menu(_ cpu: Double, _ isi: Preferences.MenuBarItem) -> MenuBarReading { var s = Snapshot(); s.cpu.total = cpu; return MenuBarReading(s, isi) }
cek("menu bar, ikon saja: diam selama tetesnya sama", menu(0.21, .icon) == menu(0.29, .icon) && menu(0.29, .icon) != menu(0.31, .icon))
cek("menu bar, CPU: angkanya tetap tepat", menu(0.21, .cpu).text == "21%" && menu(0.22, .cpu).text == "22%")
MainActor.assumeIsolated {
    bekuUji = true
    let m = SystemMonitor(), pilihan = Preferences.shared, awal = ContinuousClock.now
    pilihan.menuBar = .cpu
    /// Satu pembacaan pada detik itu, lalu tulisan yang tampil di menu bar.
    @MainActor func baca(_ detik: Double, _ cpu: Double) -> String? { var s = Snapshot(); s.cpu.total = cpu; m.buffer.append(s); m.updateMenuBar(isRoutine: true, at: awal + .seconds(detik)); return m.menuBar.text }
    cek("menu bar: bawaannya mengikuti setiap pembacaan", !pilihan.slowsMenuBar && baca(0, 0) == "0%" && baca(2, 0.2) == "20%" && baca(4, 0.3) == "30%")
    pilihan.slowsMenuBar = true
    cek("menu bar jarang: pembacaan berikutnya dilewati", baca(6, 0.4) == "30%")
    cek("menu bar jarang: berganti setelah 4 detik", baca(8, 0.5) == "50%" && baca(10, 0.6) == "50%" && baca(12, 0.7) == "70%")
    var s = Snapshot(); s.cpu.total = 0.9; m.buffer.append(s); m.updateMenuBar()
    cek("menu bar jarang: layar menyala atau pilihan diganti langsung diperbarui", m.menuBar.text == "90%")
    pilihan.menuBar = .icon
    cek("menu bar jarang: ikon saja tidak ikut ditahan", baca(12.1, 0.05) == nil && m.menuBar.level == 10)
    pilihan.menuBar = .cpu
    // Pembacaan pertama selalu 0% karena CPU butuh pembanding, jadi tidak boleh bertahan 4 detik.
    m.buffer = Frame()
    cek("menu bar jarang: 0% saat baru dibuka tidak ditahan", baca(20, 0) == "0%" && baca(22, 0.2) == "20%" && baca(24, 0.3) == "20%")
}
selesai()
