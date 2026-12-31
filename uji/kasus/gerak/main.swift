@testable import TirtaKit
import SwiftUI
import Metal
import QuartzCore
/// Laju gambar mengikuti arus dan berhenti saat tidak terlihat, semua catatan benar-benar terhapus, dan saran bisa diurungkan.
mulai()
/// Penggambar tiruan: hanya menghitung berapa kali diminta menggambar.
final class Hitung: NSObject, SceneRenderer {
  nonisolated(unsafe) static var kali = 0, tenang = false
  let queue: MTLCommandQueue
  init?(device: MTLDevice) { queue = device.makeCommandQueue()! }
  func place(on surface: Surface) {}
  var isCalm: Bool { Self.tenang }
  func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) { Self.kali += 1; let b = queue.makeCommandBuffer()!; b.present(update.drawable); b.commit() }
}
let app = NSApplication.shared; app.setActivationPolicy(.prohibited)
MainActor.assumeIsolated {
  Task { @MainActor in
    let P = Preferences.shared; P.checksUpdates = false
    let fm = FileManager.default, root = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier!)
    func isi(_ u: URL) -> [String] { ((try? fm.contentsOfDirectory(atPath: u.path)) ?? []).sorted() }
    // --- Laju gambar
    let w = NSPanel(contentRect: NSRect(x: 40, y: 40, width: 60, height: 40), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.isOpaque = false; w.backgroundColor = .clear; w.alphaValue = 0.02; w.level = .statusBar; w.ignoresMouseEvents = true; w.hasShadow = false
    let v = MetalAnimationView<Hitung>(rate: 30, calm: 20, isOpaque: false); v.frame = NSRect(x: 0, y: 0, width: 60, height: 40); w.contentView = v; w.orderFrontRegardless()
    func laju(_ s: Double) async -> Double { let a = Hitung.kali, t = CACurrentMediaTime(); await tunggu(s); return Double(Hitung.kali - a) / (CACurrentMediaTime() - t) }
    await tunggu(1.5); let ramai = await laju(3); cek("arus deras: sekitar 30 gambar per detik", ramai > 26 && ramai < 36, String(format: "%.1f", ramai))
    Hitung.tenang = true; await tunggu(1); let sepi = await laju(3); cek("arus tenang: sekitar 20", sepi > 17 && sepi < 23, String(format: "%.1f", sepi))
    Hitung.tenang = false; await tunggu(1); let lagi = await laju(3); cek("deras lagi: kembali 30", lagi > 26, String(format: "%.1f", lagi))
    v.still = true; await tunggu(1.5); let diam = await laju(3); cek("kurangi gerakan: berhenti", diam == 0, String(format: "%.1f", diam))
    let a = Hitung.kali; v.feed { _ in }; await tunggu(1); cek("isi berubah: digambar beberapa kali lalu berhenti", (1...6).contains(Hitung.kali - a), "\(Hitung.kali - a)")
    v.still = false; await tunggu(1); let bangun = await laju(2); cek("gerakan dinyalakan lagi", bangun > 26, String(format: "%.1f", bangun))
    w.orderOut(nil); await tunggu(1); let tutup = await laju(2); cek("jendela ditutup: berhenti", tutup == 0, String(format: "%.1f", tutup)); w.contentView = nil
    // --- Riwayat yang dimatikan
    final class Pilihan: @unchecked Sendable { var nyala = true }
    let p = Pilihan(), folder = root.appending(path: "UjiHistory"), store = HistoryStore(folder) { p.nyala }
    func catat(_ t: Double) async { var m = Moment(t: t); m.cpu = 0.3; m.threads = [0.3]; await store.add(m, apps: contohApps()) }
    let now = Date().timeIntervalSince1970
    for k in 0..<20 { await catat(now - 300 + Double(k) * 10) }; await store.flush(); cek("riwayat tersimpan saat menyala", !isi(folder).isEmpty, "\(isi(folder))")
    p.nyala = false; await store.erase(); await catat(now); await store.flush(); cek("catatan yang terlambat tidak tersimpan", !fm.fileExists(atPath: folder.path))
    p.nyala = true; for k in 0..<5 { await catat(now + Double(k) * 10) }; await store.flush(); p.nyala = false; await store.flush(); cek("sisa berkas dihapus saat sudah dimatikan", !fm.fileExists(atPath: folder.path))
    // --- Hapus semua catatan
    P.keepsHistory = true; P.keepsWeek = true
    let m = SystemMonitor(); await tunggu(1); await contohRiwayat(); pasangContoh(m)
    WeekLog.shared.book = contohMinggu(14); WeekLog.shared.flush()
    for k in 0..<2 { Sessions.shared.begin(); for _ in 0..<5 { Sessions.shared.add(m.buffer.now) }; await tunggu(k == 0 ? 1.2 : 1.1); _ = Sessions.shared.finish() }; Sessions.shared.begin()
    cek("ada rekaman contoh", Sessions.shared.all.count == 2, "\(Sessions.shared.all.count)")
    let rusak = root.appending(path: "Week/days.rusak.json"); try! Data("x".utf8).write(to: rusak)
    print("   sebelum:", isi(root), isi(root.appending(path: "History")).count, isi(root.appending(path: "Week")), "rekaman", Sessions.shared.all.count)
    m.show(.day); await tunggu(1.5); m.detail = contohApps()[0]
    await m.eraseRecords(); await tunggu(0.5)
    print("   sesudah:", isi(root))
    cek("hapus semua: riwayat, minggu, dan yang disisihkan hilang", isi(root.appending(path: "History")).isEmpty && isi(root.appending(path: "Week")).filter { $0 != "days.json" }.isEmpty)
    cek("rekaman hilang, juga yang sedang berjalan", Sessions.shared.all.isEmpty && Sessions.shared.began == nil)
    cek("kembali ke Sekarang, buku minggu kosong", m.page == .now && m.detail == nil && WeekLog.shared.book.last == 0)
    // Dihapus selama berkas mingguannya masih dibaca saat Tirta dibuka.
    let lama = root.appending(path: "UjiWeek"), satu = WeekLog(lama); satu.book = contohMinggu(14); satu.start(HistoryStore(root.appending(path: "Kosong"))); await tunggu(0.5); satu.book = contohMinggu(14); satu.flush()
    cek("buku contoh tersimpan", isi(lama) == ["days.json"]); let dua = WeekLog(lama); dua.start(HistoryStore(root.appending(path: "Kosong"))); await Task.yield(); dua.erase(); await tunggu(1); cek("dihapus selama dibaca: tidak kembali", dua.book.last == 0 && isi(lama).isEmpty, "\(isi(lama))")
    // --- Urungkan saran
    let s1 = Advice(kind: .busy, app: "/Applications/Xcode.app", name: "Xcode", path: nil), s2 = Advice(kind: .idle, app: "/Applications/Docker.app", name: "Docker", path: nil); P.mutedAdvice = ["idle:lama"]
    m.advice = [s1, s2]; m.mute(s1); cek("saran dimatikan", m.advice == [s2] && P.mutedAdvice == ["idle:lama", s1.id] && m.muted == s1)
    m.unmute(s1); cek("diurungkan: hanya yang itu, dan di depan lagi", m.advice == [s1, s2] && P.mutedAdvice == ["idle:lama"] && m.muted == nil)
    m.mute(s1); await tunggu(2); m.mute(s2); await tunggu(8.7); cek("yang kedua masih bisa diurungkan setelah waktu yang pertama habis", m.muted == s2); await tunggu(2); cek("lalu hilang sendiri", m.muted == nil && P.mutedAdvice.count == 3)
    P.mutedAdvice = []
    selesai()
  }
}
app.run()
