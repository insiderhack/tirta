import AppKit
@testable import TirtaKit
/// Selama layarnya dianggap mati, Tirta membaca lebih jarang; begitu menyala, semuanya langsung benar lagi. Layar Mac tidak ikut dimatikan.
mulai()
Task { @MainActor in
    Preferences.shared.checksUpdates = false; let m = SystemMonitor(); m.interval = 2
    m.setVisible(true, .dashboard)
    await tunggu(6.5)
    let a = m.frame.samples; cek("terang: dashboard terisi", a >= 3, "\(a)")
    gelapUji = true
    await tunggu(2.5)
    cek("gelap dikenali", m.isDark)
    let b = m.frame.samples, bar = m.buffer.samples, t0 = Date.now
    m.menuBar.level = -7
    // Sekali membaca bisa mengisi beberapa tempat di grafik, jadi yang dihitung perubahannya.
    var baca = 0, lalu = m.buffer.samples
    while Date.now.timeIntervalSince(t0) < 20.5 { await tunggu(0.1); if m.buffer.samples != lalu { baca += 1; lalu = m.buffer.samples } }
    let c = m.buffer.samples - bar, lama = Date.now.timeIntervalSince(t0)
    cek("gelap: sensor dibaca tiap 5 detik", (3...5).contains(baca), "\(baca) kali dalam 20 detik")
    cek("gelap: dashboard tidak disusun ulang", m.frame.samples == b)
    cek("gelap: menu bar tidak diganti", m.menuBar.level == -7)
    cek("gelap: sumbu waktu tetap benar", abs(Double(c) - lama / 2) <= 2, "\(c) tempat untuk \(Int(lama)) detik")
    gelapUji = false
    let d = Date.now
    NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
    await tunggu(0.02)
    cek("bangun: menu bar langsung benar", m.menuBar.level >= 0)
    cek("bangun: dashboard langsung terisi", m.frame.samples > b, "\(Int(Date.now.timeIntervalSince(d)*1000)) md")
    await tunggu(1)
    let e = m.buffer.samples; await tunggu(6.3)
    cek("bangun: laju kembali 2 detik", (3...4).contains(m.buffer.samples - e), "\(m.buffer.samples - e) dalam 6 detik")
    cek("daftar aplikasi terisi", !m.frame.list.apps.isEmpty)
    // Rekaman menahan laju penuh walau layarnya mati.
    Sessions.shared.begin(); gelapUji = true; await tunggu(2.5)
    let f = m.buffer.samples; await tunggu(6.3)
    cek("merekam: laju tetap 2 detik saat gelap", (3...4).contains(m.buffer.samples - f), "\(m.buffer.samples - f) dalam 6 detik")
    selesai()
}
NSApplication.shared.setActivationPolicy(.prohibited)
NSApplication.shared.run()
