@testable import TirtaKit
import SwiftUI
/// Klik di setiap hari dan jam di Minggu ini, hari yang tetap terpilih, dan keterangan momen yang tidak berkedip.
mulai()
MainActor.assumeIsolated {
  Preferences.shared.language = .indonesian
  let j = JendelaUji(), m = j.m, w = j.w
  Task { @MainActor in
    await j.siapkan()
    let days = WeekLog.shared.book.days.suffix(7).map(\.day)
    for (i, day) in days.enumerated() { let x = 124 + Double(i) * 139.3; for y in [100.0, 140, 210, 400, 585] { m.weekday = i == 0 ? days[3] : days[0]; await j.klik(x, y); cek("klik hari ke-\(i + 1) di y \(Int(y))", m.weekday == day, m.weekday ?? 0) } }
    m.weekday = days[2]; await j.klik(193, 400); cek("sela antarhari tidak memilih apa pun", m.weekday == days[2])
    m.hour = nil; await tunggu(0.8); cek("tabung per jam", await j.klik(160, 730) { m.hour != nil }); cek("tabung per jam dilepas", await j.klik(160, 730) { m.hour == nil })
    // Pilihan hari
    m.weekday = days[5]; m.show(.day); m.show(.week); cek("lewat 24 jam: tetap di hari pilihan", m.weekday == days[5])
    m.show(.now); m.show(.week); cek("lewat Sekarang: kembali ke hari ini", m.weekday == nil)
    m.weekday = days[5]; m.hour = 9; m.setVisible(false, .dashboard); m.setVisible(true, .dashboard); cek("jendela ditutup lalu dibuka di hari yang sama: tetap", m.weekday == days[5] && m.hour == 9)
    m.pickedOn = days[5]; m.setVisible(false, .dashboard); m.setVisible(true, .dashboard); cek("dibuka lagi besoknya: kembali ke hari ini", m.weekday == nil && m.hour == nil)
    m.weekday = days[5]; m.pickedOn = days[5]; m.show(.day); m.show(.week); cek("besoknya lewat 24 jam: kembali ke hari ini", m.weekday == nil)
    // Kejadian di hari Rabu
    m.weekday = days[5]; await tunggu(0.8); await j.klik(850, 685); cek("klik kejadian membuka 24 jam", m.page == .day, m.page)
    // Kedipan keterangan
    j.pasang(); await tunggu(2.5); let h = w.contentView!, r = m.replay!, e = r.episodes[1]
    func potret() -> [UInt8] { let b = NSRect(x: 0, y: h.isFlipped ? 124 : h.bounds.height - 160, width: 900, height: 22), i = h.bitmapImageRepForCachingDisplay(in: b)!; h.cacheDisplay(in: b, to: i); return Array(UnsafeBufferPointer(start: i.bitmapData!, count: i.bytesPerRow * i.pixelsHigh)) }
    func beda(_ a: [UInt8], _ b: [UInt8]) -> Int { zip(a, b).reduce(0) { $0 + (abs(Int($1.0) - Int($1.1)) > 24 ? 1 : 0) } }
    r.select(r.moments[e.worst - 40].t); await tunggu(0.6); let kosong = potret(); r.open(e); await tunggu(0.6); let diam = beda(kosong, potret())
    r.select(r.moments[e.worst - 3].t); r.toggle(); var most = 0, passed = 0; for _ in 0..<40 { await tunggu(0.04); if r.index == e.worst { passed += 1; most = max(most, beda(kosong, potret())) } }; let playing = r.isPlaying; r.pause()
    cek("dibuka: keterangan tampil", diam > 2000, diam); cek("diputar: tidak berkedip", playing && passed > 0 && most < diam / 10, "\(most), terlihat \(passed) kali"); r.open(e); await tunggu(0.5); cek("dijeda lalu dibuka: tampil lagi", beda(kosong, potret()) > 2000)
    selesai()
  }
}
NSApplication.shared.run()
