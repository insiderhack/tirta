@testable import TirtaKit
import SwiftUI

/// Dashboard berisi data contoh di jendela yang tembus pandang, jadi tidak terlihat dan tidak mengganggu yang sedang dikerjakan.
@MainActor final class JendelaUji {
    private final class Panel: NSPanel {
        override var canBecomeKey: Bool { true }
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
        private(set) var aktif = false
        override func becomeKey() { super.becomeKey(); aktif = true }
        override func resignKey() { super.resignKey(); aktif = false }
    }

    let m: SystemMonitor
    let w: NSPanel
    private var nomor = 0

    init() {
        let app = NSApplication.shared, pilihan = Preferences.shared
        app.setActivationPolicy(.accessory)
        app.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        pilihan.checksUpdates = false
        pilihan.keepsHistory = true
        pilihan.keepsWeek = true
        bekuUji = true
        m = SystemMonitor()
        w = Panel(contentRect: NSRect(x: 200, y: 80, width: 1040, height: 860), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.alphaValue = 0
        w.isReleasedWhenClosed = false
    }

    func pasang() { w.contentView = NSHostingView(rootView: DashboardView(monitor: m)) }

    /// Dua klik pertama di tempat kosong hanya membangunkan jendelanya.
    func buka() async { pasang(); await tunggu(2.2); await klik(520, 5); await klik(520, 5) }

    func klik(_ x: Double, _ y: Double) async {
        // Jendela yang tidak aktif menelan klik pertamanya, dan jendela lain bisa merebut status itu kapan saja.
        if (w as? Panel)?.aktif != true { w.makeKey(); await tunggu(0.1) }
        nomor += 1
        let titik = NSPoint(x: x, y: w.contentView!.bounds.height - y)
        for jenis in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            w.sendEvent(NSEvent.mouseEvent(with: jenis, location: titik, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: nomor, clickCount: 1, pressure: 1)!)
            await tunggu(0.05)
        }
        await tunggu(0.5)
    }

    /// Mencari tombol lewat susunan aksesibilitas, seperti VoiceOver, lalu mengkliknya di tengah.
    func tekan(_ nama: String) async {
        for _ in 0..<30 {
            if let kotak = Self.cari(nama, AXUIElementCreateApplication(getpid()), 0) {
                return await klik(kotak.midX - w.frame.minX, kotak.midY - (NSScreen.screens[0].frame.maxY - w.frame.maxY))
            }
            await tunggu(0.1)
        }
        cek("ada tombol \(nama)", false)
    }

    private static func cari(_ nama: String, _ unsur: AXUIElement, _ dalam: Int) -> CGRect? {
        func isi(_ kunci: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(unsur, kunci as CFString, &v) == .success ? v : nil }
        if ["AXButton", "AXMenuButton", "AXLink"].contains(isi("AXRole") as? String ?? ""), ["AXDescription", "AXTitle"].contains(where: { (isi($0) as? String)?.hasPrefix(nama) == true }),
           let tempat = isi("AXPosition"), let ukuran = isi("AXSize") {
            var titik = CGPoint.zero, besar = CGSize.zero
            AXValueGetValue(tempat as! AXValue, .cgPoint, &titik)
            AXValueGetValue(ukuran as! AXValue, .cgSize, &besar)
            return CGRect(origin: titik, size: besar)
        }
        // Susunannya bisa berputar kembali ke aplikasinya, jadi kedalamannya dibatasi.
        guard dalam < 40 else { return nil }
        for anak in isi("AXChildren") as? [AXUIElement] ?? [] { if let kotak = cari(nama, anak, dalam + 1) { return kotak } }
        return nil
    }

    /// Untuk yang dibaca sebagai gerakan, bukan tombol: kliknya hilang kalau jendela lain merebut status aktif di saat yang sama, jadi boleh diulang dua kali.
    func klik(_ x: Double, _ y: Double, sampai syarat: () -> Bool) async -> Bool {
        for _ in 0..<3 {
            await klik(x, y)
            for _ in 0..<10 { if syarat() { return true }; await tunggu(0.05) }
        }
        return false
    }

    /// Menunggu sampai syaratnya terpenuhi, paling lama tiga detik.
    func sampai(_ syarat: () -> Bool) async -> Bool {
        for _ in 0..<60 { if syarat() { return true }; await tunggu(0.05) }
        return syarat()
    }

    /// Mengisi 24 jam dan dua minggu contoh, lalu membuka Minggu ini.
    func siapkan() async {
        await contohRiwayat()
        pasangContoh(m)
        pasang()
        w.orderBack(nil)
        await tunggu(2)
        await klik(520, 5)
        let folder = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier! + "/Week")
        try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try! JSONEncoder().encode(denganKejadian(contohMinggu(14))).write(to: folder.appending(path: "days.json"))
        WeekLog.shared.start()
        await tunggu(4)
        cek("dua minggu contoh terbaca", WeekLog.shared.book.days.count == 14, WeekLog.shared.book.days.count)
        m.show(.week)
        await buka()
    }

    /// Tujuh kejadian kemarin, lebih banyak daripada yang muat di layar.
    private func denganKejadian(_ buku: WeekBook) -> WeekBook {
        var isi = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(buku)) as! [String: Any], hari = isi["days"] as! [[String: Any]]
        let kemarin = Calendar.current.startOfDay(for: .now).timeIntervalSince1970 - 86400
        hari[hari.count - 2]["events"] = [(8.2, "memory"), (11.3, "heat"), (13.1, "memory"), (18.4, "memory"), (20.2, "heat"), (21.6, "memory"), (22.9, "memory")].map {
            ["kind": $0.1, "start": kemarin + $0.0 * 3600, "end": kemarin + $0.0 * 3600 + 400, "app": "Xcode", "peak": 96.0] as [String: Any]
        }
        isi["days"] = hari
        return try! JSONDecoder().decode(WeekBook.self, from: JSONSerialization.data(withJSONObject: isi))
    }
}
