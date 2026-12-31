@testable import TirtaKit
import SwiftUI
/// Setiap tombol ditemukan lewat susunan aksesibilitasnya, lalu diklik di tempatnya.
mulai()
MainActor.assumeIsolated {
  Preferences.shared.language = .indonesian
  let j = JendelaUji(), m = j.m
  Task { @MainActor in
    await j.siapkan()
    m.show(.now); await j.buka(); pasangContoh(m); await tunggu(0.8)
    for app in Array(m.frame.list.apps.prefix(3)) { m.pinned = nil; await tunggu(0.2); await j.tekan(app.name + ","); cek("klik lapisan \(app.name.count) huruf menyorot", m.pinned == app.id) }
    m.pinned = nil; await j.tekan("24 jam"); cek("tombol 24 jam", m.page == .day); await j.buka(); await j.tekan("Putar"); cek("tombol putar", m.replay?.isPlaying == true); await j.tekan("Berhenti"); cek("tombol berhenti", m.replay?.isPlaying == false)
    let r = m.replay!; for e in r.episodes.prefix(4) { r.select(r.moments[0].t); await tunggu(0.2); await j.tekan(e.title + ", " + e.when); cek("klik tanda momen", r.index == e.worst, "\(r.index) \(e.worst)") }
    r.select(r.moments[0].t); await tunggu(0.4); cek("klik garis waktu", await j.klik(500, 100) { r.index > 1000 }, r.index)
    await j.tekan("Minggu ini"); cek("tombol Minggu ini", m.page == .week); m.weekday = WeekLog.shared.book.days.suffix(2).first!.day; await j.buka(); await j.tekan("dan 4 kejadian"); cek("balon semua kejadian", await j.sampai { NSApp.windows.contains { String(describing: type(of: $0)).contains("Popover") && $0.isVisible } })
    await j.buka(); await j.tekan("Sekarang"); cek("tombol Sekarang", m.page == .now)
    Preferences.shared.keepsHistory = false; m.show(.day); await j.buka(); await j.tekan("Nyalakan"); cek("tombol Nyalakan", Preferences.shared.keepsHistory)
    selesai()
  }
}
NSApplication.shared.run()
