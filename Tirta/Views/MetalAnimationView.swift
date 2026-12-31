import AppKit
import os
import QuartzCore

/// Letak kanvas di dalam jendela, dalam titik dari sudut kiri atas.
struct Surface {
    var origin = CGPoint.zero
    var size = CGSize.zero
    var tone = Theme.Tone()
}

/// Penggambar satu adegan Metal. Dipanggil dari thread animasi, bukan thread utama.
protocol SceneRenderer: CAMetalDisplayLinkDelegate {
    init?(device: MTLDevice)
    func place(on surface: Surface)
    /// Airnya sedang tenang, jadi lajunya boleh turun tanpa terlihat. Ditanyakan setelah setiap gambar.
    var isCalm: Bool { get }
}

extension SceneRenderer { var isCalm: Bool { false } }

/// Berdiri di antara pengatur bingkai dan penggambarnya: menurunkan laju saat airnya tenang, dan berhenti setelah
/// beberapa gambar kalau pengguna meminta gerakan dikurangi.
private final class Pacer: NSObject, CAMetalDisplayLinkDelegate {
    struct Pace {
        var rate: Float = 60, calm: Float = 60
        /// Sisa gambar sebelum berhenti; nil berarti terus.
        var left: Int?
        var isHidden = false
        fileprivate var isSlow = false
    }
    /// Beberapa gambar, karena kanvas yang satu memakai hasil kanvas yang lain.
    static let settling = 4
    private let renderer: any SceneRenderer
    private let pace = OSAllocatedUnfairLock(initialState: Pace())

    init(_ renderer: any SceneRenderer) { self.renderer = renderer }

    func set(_ link: CAMetalDisplayLink, _ next: Pace) {
        pace.withLockUnchecked {
            $0 = next
            Self.apply(next.rate, link)
            link.isPaused = next.isHidden
        }
    }

    /// Isinya berubah: yang sedang berhenti menggambar lagi sebentar.
    func wake(_ link: CAMetalDisplayLink) {
        pace.withLockUnchecked {
            guard $0.left != nil else { return }
            $0.left = Self.settling
            link.isPaused = $0.isHidden
        }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        renderer.metalDisplayLink(link, needsUpdate: update)
        let isCalm = renderer.isCalm
        pace.withLockUnchecked {
            if let left = $0.left {
                $0.left = max(left - 1, 0)
                if left <= 1 { link.isPaused = true }
            }
            guard isCalm != $0.isSlow else { return }
            $0.isSlow = isCalm
            if $0.calm < $0.rate { Self.apply(isCalm ? $0.calm : $0.rate, link) }
        }
    }

    private static func apply(_ rate: Float, _ link: CAMetalDisplayLink) {
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(rate, 24), maximum: rate, preferred: rate)
    }
}

/// Animasi berjalan di thread sendiri, jadi gerakannya tetap mulus ketika thread utama sibuk memperbarui teks.
final class MetalAnimationView<Renderer: SceneRenderer>: NSView {
    /// Kosong sampai kode gambarnya selesai disusun.
    private(set) var renderer: Renderer?
    private(set) var link: CAMetalDisplayLink?
    private var pacer: Pacer?
    /// Isi terbaru, untuk penggambar yang belum siap.
    private var latest: ((Renderer) -> Void)?
    private var thread: Thread?
    /// Di dalam lapisan biasa, supaya bisa dibuang selama jendelanya tidak terlihat.
    private var metalLayer: CAMetalLayer?
    private let isSolid: Bool
    private let rate: Float, calm: Float
    /// Lama tidak terlihat sebelum penyangga gambarnya dilepas; buka-tutup sebentar tidak terpengaruh.
    private static var patience: Double { 60 }
    private let device = MTLCreateSystemDefaultDevice()
    /// Penyangga gambarnya sudah dilepas karena jendelanya lama tidak terlihat.
    private var isResting = false
    var still = false { didSet { if still != oldValue { updatePace() } } }

    /// `calm` = laju saat airnya tenang.
    init(rate: Float = 60, calm: Float? = nil, isOpaque: Bool = true) {
        (self.rate, self.calm, isSolid) = (rate, calm ?? rate, isOpaque)
        super.init(frame: .zero)
        wantsLayer = true
        load()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Pertama kali setelah dipasang, GPU butuh beberapa detik untuk menyusun kode gambarnya. Itu dikerjakan di luar thread
    /// utama, supaya animasi pembukanya tidak tertahan. Sesudahnya macOS mengingat hasilnya dan ini selesai seketika.
    private func load() {
        guard let device else { return }
        let began = CACurrentMediaTime()
        DispatchQueue.global(qos: .userInitiated).async {
            let made = Renderer(device: device)
            DispatchQueue.main.async { [weak self] in
                guard let self, let made else { return }
                renderer = made
                latest?(made)
                guard window != nil, link == nil else { return }
                start()
                if CACurrentMediaTime() - began > 0.15 { appear() }
            }
        }
    }

    /// Memberi penggambarnya isi yang baru.
    func feed(_ write: @escaping (Renderer) -> Void) {
        latest = write
        if let renderer { write(renderer) }
        wake()
    }

    private func wake() { if let link { pacer?.wake(link) } }

    private func makeMetalLayer() -> CAMetalLayer {
        let metal = CAMetalLayer()
        (metal.device, metal.pixelFormat, metal.isOpaque) = (device, .bgra8Unorm, isSolid)
        layer?.addSublayer(metal)
        metalLayer = metal
        return metal
    }

    override func layout() {
        super.layout()
        updateSurface()
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateSurface()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateSurface()
    }

    @objc private func windowResized() {
        // Kanvas bisa bergeser tanpa berubah ukuran, jadi letaknya dibaca lagi setelah tata letak selesai.
        DispatchQueue.main.async { [weak self] in self?.updateSurface() }
    }

    private func updateSurface() {
        let scale = window?.backingScaleFactor ?? 1
        let size = bounds.size
        if let metalLayer {
            CATransaction.nest()
            CATransaction.setDisableActions(true)
            metalLayer.frame = bounds
            metalLayer.contentsScale = scale
            CATransaction.commit()
            if size.width > 0, size.height > 0 { metalLayer.drawableSize = CGSize(width: size.width * scale, height: size.height * scale) }
        }
        let place = convert(bounds, to: nil)
        let top = window?.contentView?.frame.height ?? place.maxY
        renderer?.place(on: Surface(origin: CGPoint(x: place.minX, y: top - place.maxY), size: size, tone: Theme.Tone(effectiveAppearance)))
        wake()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rest), object: nil)
        stop()
        isResting = false
        guard let window else { return }
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updatePace), name: name, object: window)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(windowResized),
                                               name: NSWindow.didResizeNotification, object: window)
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(windowResized),
                                                          name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        windowResized()
        start()
    }

    private func start() {
        guard let renderer else { return }
        let metalLayer = metalLayer ?? makeMetalLayer()
        updateSurface()
        let link = CAMetalDisplayLink(metalLayer: metalLayer)
        let pacer = Pacer(renderer)
        link.delegate = pacer
        (self.link, self.pacer) = (link, pacer)
        updatePace()
        let thread = Thread {
            link.add(to: .current, forMode: .default)
            // Bangun tiap detik hanya untuk memeriksa apakah tampilannya sudah dibuang.
            while !Thread.current.isCancelled {
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 1))
            }
        }
        thread.name = "Tirta animasi"
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
    }

    private func stop() {
        thread?.cancel()
        link?.invalidate()
        (thread, link, pacer) = (nil, nil, nil)
    }

    /// Kabar ini bisa datang dari thread mana saja.
    @objc private nonisolated func powerChanged() {
        DispatchQueue.main.async { [weak self] in self?.updatePace() }
    }

    /// 60 fps saat dipakai, 30 fps saat di latar, hemat daya, atau kepanasan, dan berhenti total saat tidak terlihat.
    /// Dengan "Kurangi gerakan", gambarnya hanya dibuat ulang saat isinya berubah.
    @objc private func updatePace() {
        guard let window else { return }
        let isHidden = !window.occlusionState.contains(.visible)
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rest), object: nil)
        if isResting {
            guard !isHidden else { return }
            isResting = false
            // Memanggil fungsi ini lagi setelah pengatur bingkainya ada.
            start()
            return appear()
        }
        guard let link, let pacer else { return }
        if isHidden { perform(#selector(rest), with: nil, afterDelay: Self.patience) }
        let power = ProcessInfo.processInfo
        let saving = power.isLowPowerModeEnabled || power.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        // Kanvas yang memang berjalan 30 fps, yaitu jendela mini, turun lagi ke 20 saat perlu berhemat.
        let rate = still ? 30 : min(rate, saving ? (rate <= 30 ? 20 : 30) : window.isKeyWindow ? 60 : 30)
        pacer.set(link, .init(rate: rate, calm: min(rate, calm), left: still ? Pacer.settling : nil, isHidden: isHidden))
    }

    /// Bingkai pertama baru jadi sekitar sepersepuluh detik setelah jendelanya terlihat, jadi munculnya dihaluskan.
    private func appear() {
        guard let metalLayer else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.duration, fade.fillMode) = (0, 0.35, .backwards)
        fade.beginTime = metalLayer.convertTime(CACurrentMediaTime(), from: nil) + 0.12
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        metalLayer.add(fade, forKey: "muncul")
    }

    /// Penyangga gambar seukuran jendela memakan puluhan MB, lebih banyak lagi di layar Retina, dan baru lepas kalau lapisannya ikut dibuang.
    @objc private func rest() {
        guard let window, !window.occlusionState.contains(.visible) else { return }
        isResting = true
        stop()
        CATransaction.nest()
        CATransaction.setDisableActions(true)
        metalLayer?.removeFromSuperlayer()
        metalLayer = nil
        CATransaction.commit()
    }
}

extension CATransaction {
    /// Seperti `begin()`, tetapi selalu di dalam transaksi milik run loop. Tanpa itu, `commit()` langsung menggambar ulang
    /// jendela, dan SwiftUI yang sedang memperbarui tampilan dipanggil lagi di tengah jalan.
    static func nest() {
        setDisableActions(disableActions())
        begin()
    }
}
