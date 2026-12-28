import AppKit
import QuartzCore

/// Penggambar satu adegan Metal. Dipanggil dari thread animasi, bukan thread utama.
protocol SceneRenderer: CAMetalDisplayLinkDelegate {
    init?(device: MTLDevice)
    func resize(to size: CGSize, dark: Bool)
}

/// Animasi berjalan di thread sendiri, jadi gerakannya tetap mulus ketika thread utama sibuk memperbarui teks.
final class MetalAnimationView<Renderer: SceneRenderer>: NSView {
    let renderer: Renderer?
    private(set) var link: CAMetalDisplayLink?
    private var thread: Thread?
    private let metalLayer = CAMetalLayer()
    var still = false { didSet { if still != oldValue { updatePace() } } }

    init() {
        let device = MTLCreateSystemDefaultDevice()
        renderer = device.flatMap { Renderer(device: $0) }
        super.init(frame: .zero)
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.isOpaque = true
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

    private func updateSurface() {
        let scale = window?.backingScaleFactor ?? 1
        metalLayer.contentsScale = scale
        let size = bounds.size
        if size.width > 0, size.height > 0 {
            metalLayer.drawableSize = CGSize(width: size.width * scale, height: size.height * scale)
        }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        renderer?.resize(to: size, dark: dark)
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
        thread.name = "MacMons animasi"
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
    }

    /// 60 fps saat dipakai, 30 fps saat di latar, berhenti total saat tidak terlihat.
    @objc private func updatePace() {
        guard let window, let link else { return }
        let rate: Float = still ? 5 : window.isKeyWindow ? 60 : 30
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(rate, 24), maximum: rate, preferred: rate)
        link.isPaused = !window.occlusionState.contains(.visible)
    }
}
