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
    private let metalLayer = CAMetalLayer()
    private let rate: Float
    var still = false { didSet { if still != oldValue { updatePace() } } }

    init(rate: Float = 60, isOpaque: Bool = true) {
        self.rate = rate
        let device = MTLCreateSystemDefaultDevice()
        renderer = device.flatMap { Renderer(device: $0) }
        super.init(frame: .zero)
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.isOpaque = isOpaque
        wantsLayer = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func makeBackingLayer() -> CALayer { metalLayer }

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
        metalLayer.contentsScale = scale
        let size = bounds.size
        if size.width > 0, size.height > 0 {
            metalLayer.drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
        }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let place = convert(bounds, to: nil)
        let top = window?.contentView?.frame.height ?? place.maxY
        renderer?.place(on: Surface(origin: CGPoint(x: place.minX, y: top - place.maxY), size: size, dark: dark))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        thread?.cancel()
        link?.invalidate()
        (thread, link) = (nil, nil)
        guard let window, let renderer else { return }
        for name in [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                     NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(updatePace), name: name, object: window)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(windowResized),
                                               name: NSWindow.didResizeNotification, object: window)
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(powerChanged), name: name, object: nil)
        }
        updateSurface()
        windowResized()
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

    /// Kabar ini bisa datang dari thread mana saja.
    @objc private nonisolated func powerChanged() {
        DispatchQueue.main.async { [weak self] in self?.updatePace() }
    }

    /// 60 fps saat dipakai, 30 fps saat di latar, hemat daya, atau kepanasan, dan berhenti total saat tidak terlihat.
    @objc private func updatePace() {
        guard let window, let link else { return }
        let power = ProcessInfo.processInfo
        let saving = power.isLowPowerModeEnabled || power.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        // Kanvas yang memang berjalan 30 fps, yaitu jendela mini, turun lagi ke 20 saat perlu berhemat.
        let rate = still ? 5 : min(rate, saving ? (rate <= 30 ? 20 : 30) : window.isKeyWindow ? 60 : 30)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(rate, 24), maximum: rate, preferred: rate)
        link.isPaused = !window.occlusionState.contains(.visible)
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
