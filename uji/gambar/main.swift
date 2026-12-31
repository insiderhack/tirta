@testable import TirtaKit
import CoreImage
import CoreMedia
import ImageIO
import ScreenCaptureKit
import SwiftUI
import UniformTypeIdentifiers

/// Memotret Tirta yang berisi data contoh untuk README. Jendelanya ada di belakang wallpaper, jadi tidak terlihat.
private final class Jendela: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var occlusionState: NSWindow.OcclusionState { .visible }
}

private let tujuan = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
private let warna = CGColorSpace(name: CGColorSpace.sRGB)!

private func simpan(_ gambar: CGImage?, _ nama: String) {
    guard let gambar else { return cek("gambar \(nama)", false) }
    let berkas = CGImageDestinationCreateWithURL(tujuan.appending(path: nama + ".png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(berkas, gambar, nil)
    cek("gambar \(nama)", CGImageDestinationFinalize(berkas), "\(gambar.width) x \(gambar.height)")
}

@MainActor private func saring(_ w: NSWindow) async throws -> SCContentFilter {
    let isi = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
    return SCContentFilter(desktopIndependentWindow: isi.windows.first { $0.windowID == CGWindowID(w.windowNumber) }!)
}

@MainActor private func ukuran(_ w: NSWindow) -> SCStreamConfiguration {
    let c = SCStreamConfiguration()
    (c.width, c.height) = (Int(w.frame.width), Int(w.frame.height))
    c.showsCursor = false
    c.ignoreShadowsSingleWindow = true
    return c
}

/// Memotret terus, supaya macOS tetap menyusun jendela yang ada di belakang wallpaper.
@MainActor private final class Kamera {
    private(set) var terakhir: CGImage?
    private var putaran: Task<Void, Never>?

    init(_ w: NSWindow) async throws {
        let filter = try await saring(w), c = ukuran(w)
        putaran = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let gambar = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: c) { self?.terakhir = gambar }
                try? await Task.sleep(for: .milliseconds(10))
            }
        }
    }

    func berhenti() { putaran?.cancel() }
}

/// Merekam demo, sepuluh gambar per detik.
private final class Perekam: NSObject, SCStreamOutput, @unchecked Sendable {
    private let konteks = CIContext(), antrean = DispatchQueue(label: "rekam"), pojok: CGImage
    private var bingkai: [(CGImage, Double)] = [], berikutnya = Double.infinity
    private var aliran: SCStream!

    init(_ diam: CGImage) { pojok = diam.cropping(to: CGRect(x: 0, y: 0, width: 66, height: 28))! }

    @MainActor func siap(_ w: NSWindow) async throws {
        let c = ukuran(w)
        c.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        c.pixelFormat = kCVPixelFormatType_32BGRA
        aliran = SCStream(filter: try await saring(w), configuration: c, delegate: nil)
        try aliran.addStreamOutput(self, type: .screen, sampleHandlerQueue: antrean)
        try await aliran.startCapture()
    }

    func mulai() { antrean.sync { berikutnya = CACurrentMediaTime() } }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampel: CMSampleBuffer, of type: SCStreamOutputType) {
        let kini = CACurrentMediaTime()
        guard kini >= berikutnya, let isi = sampel.imageBuffer else { return }
        berikutnya = max(berikutnya + 0.1, kini - 0.05)
        let gambar = CIImage(cvPixelBuffer: isi)
        if let jadi = konteks.createCGImage(gambar, from: gambar.extent, format: .RGBA8, colorSpace: warna) { bingkai.append((jadi, kini)) }
    }

    /// Selama direkam, macOS mengganti tombol jendela dengan tanda berbagi layar. Pojoknya ditambal: latar selama pembuka, lalu tombol yang asli.
    func hasil(pembukaSelesai: Double) -> [CGImage] {
        antrean.sync { berikutnya = .infinity }
        return bingkai.map { gambar, waktu in
            let skala = 700 / Double(gambar.width), tinggi = (Double(gambar.height) * skala).rounded()
            let c = CGContext(data: nil, width: 700, height: Int(tinggi), bitsPerComponent: 8, bytesPerRow: 0, space: warna, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.interpolationQuality = .high
            c.draw(gambar, in: CGRect(x: 0, y: 0, width: 700, height: tinggi))
            c.draw(waktu < pembukaSelesai ? gambar.cropping(to: CGRect(x: 66, y: 0, width: 66, height: 28))! : pojok, in: CGRect(x: 0, y: tinggi - 28 * skala, width: 66 * skala, height: 28 * skala))
            return c.makeImage()!
        }
    }
}

@MainActor private func jendela(_ besar: NSSize, berbingkai: Bool) -> NSWindow {
    let w = Jendela(contentRect: NSRect(origin: NSPoint(x: 80, y: 40), size: besar), styleMask: berbingkai ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : [.borderless], backing: .buffered, defer: false)
    w.titlebarAppearsTransparent = true
    w.titleVisibility = .hidden
    w.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1)
    w.isReleasedWhenClosed = false
    w.ignoresMouseEvents = true
    w.colorSpace = .sRGB
    return w
}

/// Satu bagian saja, tanpa jendela di sekelilingnya.
@MainActor private func lepas(_ isi: some View, _ nama: String, tunggu lama: Double) async throws {
    let tampilan = NSHostingView(rootView: isi), w = jendela(tampilan.fittingSize, berbingkai: false)
    w.contentView = tampilan
    w.isOpaque = false
    w.backgroundColor = .clear
    w.orderFrontRegardless()
    await tunggu(lama)
    w.setContentSize(tampilan.fittingSize)
    let kamera = try await Kamera(w)
    await tunggu(3)
    simpan(kamera.terakhir, nama)
    kamera.berhenti()
    w.orderOut(nil)
}

@MainActor private func potret() async throws {
    let app = NSApplication.shared, terang = NSAppearance(named: .aqua), gelap = NSAppearance(named: .darkAqua)
    Preferences.shared.checksUpdates = false
    Preferences.shared.language = .indonesian
    app.appearance = terang
    bekuUji = true // README dilihat semua orang, jadi nama aplikasi di Mac ini tidak boleh ikut terpotret.
    let m = SystemMonitor()
    await contohRiwayat()
    pasangContoh(m)

    let w = jendela(NSSize(width: 1040, height: 860), berbingkai: true)
    w.contentView = NSHostingView(rootView: DashboardView(monitor: m))
    w.setFrame(NSRect(x: 80, y: 40, width: 1040, height: 860), display: true)
    w.orderFrontRegardless()
    let kamera = try await Kamera(w)
    await tunggu(9)
    simpan(kamera.terakhir, "dashboard-light")
    app.appearance = gelap
    await tunggu(2.5)
    simpan(kamera.terakhir, "dashboard-dark")
    app.appearance = terang

    WeekLog.shared.book = contohMinggu(14)
    m.show(.week)
    m.weekday = DayRecord.key(Calendar.current.date(byAdding: .day, value: -1, to: .now)!)
    await tunggu(5)
    simpan(kamera.terakhir, "week")
    m.show(.day)
    await tunggu(3)
    if let r = m.replay, let momen = r.episodes.last { r.open(momen) }
    await tunggu(6)
    simpan(kamera.terakhir, "replay")
    if let r = m.replay { try await lepas(EpisodeList(replay: r).foregroundStyle(Theme.ink.color).background(Theme.surface.color), "moments", tunggu: 0.5) }
    try await lepas(AppDetail(app: contohApps()[0]) { _ in }, "app-history", tunggu: 1.5)
    m.show(.now)
    try await lepas(MenuBarView(monitor: m), "menubar", tunggu: 1)

    // Demo: pembuka, santai, lalu Xcode mulai bekerja.
    func isi(_ f: Frame) { m.buffer = f; m.frame = f.matched; m.verdict = Verdict(f) }
    func bekerja(_ seberapa: Double) -> [AppUsage] { contohApps().map { var a = $0; a.cpu *= seberapa; return a } }
    app.appearance = gelap
    var f = contohFrame(busy: false)
    f.list.apps = bekerja(0.12)
    isi(f)
    await tunggu(3)
    kamera.berhenti()
    let perekam = Perekam(kamera.terakhir!)
    try await perekam.siap(w)
    await tunggu(2)
    Splash.shared.play()
    perekam.mulai()
    var selesaiPembuka = 0.0
    for _ in 0..<100 {
        await tunggu(0.05)
        if selesaiPembuka == 0, !Splash.shared.isPlaying { selesaiPembuka = CACurrentMediaTime() }
    }
    for seberapa in [0.45, 0.8, 0.95, 1] {
        f.append(contohFrame().now)
        f.list.apps = bekerja(seberapa)
        f.steadyCPU = f.now.cpu.total
        isi(f)
        await tunggu(1.25)
    }
    let bingkai = Array(perekam.hasil(pembukaSelesai: selesaiPembuka).prefix(100))
    cek("demo terekam utuh", bingkai.count >= 90, "\(bingkai.count) gambar")
    if !bingkai.isEmpty { tulisGIF(bingkai, 10, to: tujuan.appending(path: "demo.gif")) }
    cek("hanya data contoh yang terpotret", Set(m.buffer.list.apps.map(\.id)) == Set(contohApps().map(\.id)))
}

mulai()
NSApplication.shared.setActivationPolicy(.prohibited)
Task { @MainActor in
    guard CGPreflightScreenCaptureAccess() else {
        cek("izin merekam layar", false, "nyalakan untuk Terminal di System Settings → Privacy & Security → Screen & System Audio Recording")
        selesai()
    }
    do { try await potret() } catch { cek("memotret", false, error.localizedDescription) }
    selesai()
}
NSApplication.shared.run()
