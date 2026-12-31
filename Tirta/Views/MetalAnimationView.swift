import AppKit
import QuartzCore

/// Letak kanvas di dalam jendela, dalam titik dari sudut kiri atas.
struct Surface {
    var origin = CGPoint.zero
    var size = CGSize.zero
    var dark = true
}

/// Penggambar satu adegan Metal. Dipanggil dari thread animasi, bukan thread utama.
protocol SceneRenderer: CAMetalDisplayLinkDelegate {
    init?(device: MTLDevice)
    func place(on surface: Surface)
}

/// Animasi berjalan di thread sendiri, jadi gerakannya tetap mulus ketika thread utama sibuk memperbarui teks.
final class MetalAnimationView<Renderer: SceneRenderer>: NSView {
    let renderer: Renderer?
    private(set) var link: CAMetalDisplayLink?
    private var thread: Thread?
    /// Di dalam lapisan biasa, supaya bisa dibuang selama jendelanya tidak terlihat.
    private var metalLayer: CAMetalLayer?
    private let isSolid: Bool
    private let rate: Float
    /// Lama tidak terlihat sebelum penyangga gambarnya dilepas; buka-tutup sebentar tidak terpengaruh.
    private static var patience: Double { 60 }
    private let device = MTLCreateSystemDefaultDevice()
    /// Penyangga gambarnya sudah dilepas karena jendelanya lama tidak terlihat.
    private var isResting = false
    var still = false { didSet { if still != oldValue { updatePace() } } }

    init(rate: Float = 60, isOpaque: Bool = true) {
        self.rate = rate
        renderer = device.flatMap { Renderer(device: $0) }
        isSolid = isOpaque
        super.init(frame: .zero)
        wantsLayer = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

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
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let place = convert(bounds, to: nil)
        let top = window?.contentView?.frame.height ?? place.maxY
        renderer?.place(on: Surface(origin: CGPoint(x: place.minX, y: top - place.maxY), size: size, dark: dark))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(rest), object: nil)
        stop()
        isResting = false
        guard let window, renderer != nil else { return }
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updatePace), name: name, object: window)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(windowResized),
                                               name: NSWindow.didResizeNotification, object: window)
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
        }
        windowResized()
        start()
    }

    private func start() {
        guard let renderer else { return }
        let metalLayer = metalLayer ?? makeMetalLayer()
        updateSurface()
        let link = CAMetalDisplayLink(metalLayer: metalLayer)
        link.delegate = renderer
        self.link = link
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
        (thread, link) = (nil, nil)
    }

    /// Kabar ini bisa datang dari thread mana saja.
    @objc private nonisolated func powerChanged() {
        DispatchQueue.main.async { [weak self] in self?.updatePace() }
    }

    /// 60 fps saat dipakai, 30 fps saat di latar, hemat daya, atau kepanasan, dan berhenti total saat tidak terlihat.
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
        guard let link else { return }
        if isHidden { perform(#selector(rest), with: nil, afterDelay: Self.patience) }
        let power = ProcessInfo.processInfo
        let saving = power.isLowPowerModeEnabled || power.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        // Kanvas yang memang berjalan 30 fps, yaitu jendela mini, turun lagi ke 20 saat perlu berhemat.
        let rate = still ? 5 : min(rate, saving ? (rate <= 30 ? 20 : 30) : window.isKeyWindow ? 60 : 30)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(rate, 24), maximum: rate, preferred: rate)
        link.isPaused = isHidden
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
