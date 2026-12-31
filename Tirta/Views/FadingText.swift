import SwiftUI

/// Angka besar yang terisi air setinggi nilainya, dan berganti dengan memudar halus.
/// Ukurannya pas setinggi angkanya (tanpa ruang kosong bawaan huruf), jadi mudah disejajarkan.
///
/// Memakai Core Animation karena transisi angka bawaan SwiftUI membuat beban CPU app ini lebih dari dua kali lipat.
struct FadingText: NSViewRepresentable {
    var text: String
    var font: NSFont
    var color: Theme.Pair
    /// 0...1, atau nil untuk teks tanpa air.
    var level: Double?
    var water = Theme.inkWater
    /// Bayangan lembut di sekitar angka, untuk di atas kaca buram.
    var hasHalo = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> WaterText { WaterText() }
    func updateNSView(_ view: WaterText, context: Context) {
        view.hasHalo = hasHalo
        view.show(text, font, color.nsColor, level: level, water: water.nsColor, fades: !reduceMotion)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WaterText, context: Context) -> CGSize? { nsView.intrinsicContentSize }

    final class WaterText: NSView {
        private let dry = NSTextField(labelWithString: ""), wet = NSTextField(labelWithString: "")
        private let water = NSView()
        var hasHalo = false { didSet { if hasHalo != oldValue { castHalo() } } }

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            water.wantsLayer = true
            water.clipsToBounds = true
            water.addSubview(wet)
            addSubview(dry)
            addSubview(water)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            castHalo()
        }
        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            castHalo()
        }

        /// Hasilnya disimpan sebagai gambar jadi, dan baru dihitung lagi saat angkanya berubah.
        private func castHalo() {
            guard let layer else { return }
            layer.shadowOpacity = hasHalo ? Float(FrostHalo.strength) : 0
            layer.shadowRadius = FrostHalo.radius
            layer.shadowOffset = .zero
            effectiveAppearance.performAsCurrentDrawingAppearance { layer.shadowColor = Theme.shade.nsColor.cgColor }
            layer.shouldRasterize = hasHalo
            layer.rasterizationScale = window?.backingScaleFactor ?? 2
        }

        /// NSTextField menyisakan 2 titik di kiri dan kanan.
        override var intrinsicContentSize: NSSize {
            NSSize(width: ceil(dry.intrinsicContentSize.width) - 4, height: ceil(dry.font?.capHeight ?? 0))
        }

        func show(_ text: String, _ font: NSFont, _ color: NSColor, level: Double?, water tint: NSColor, fades: Bool) {
            let changed = dry.stringValue != text
            if changed, fades, !dry.stringValue.isEmpty {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.35
                fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                layer?.add(fade, forKey: "text")
            }
            dry.textColor = color
            wet.textColor = tint
            for field in [dry, wet] where changed || field.font != font {
                field.font = font
                field.stringValue = text
                // Sedikit lebih lebar, karena huruf terakhir font rapat melewati lebar yang dihitung.
                let size = field.intrinsicContentSize
                field.setFrameSize(NSSize(width: size.width + 4, height: size.height))
            }
            // Garis dasar angka tepat di y = 0; ekor koma boleh turun sedikit di bawahnya.
            let drop = dry.lastBaselineOffsetFromBottom, tail: CGFloat = 12
            dry.setFrameOrigin(NSPoint(x: -2, y: -drop))
            water.isHidden = level == nil
            water.frame = NSRect(x: -2, y: -tail, width: dry.frame.width, height: tail + font.capHeight * CGFloat(min(level ?? 0, 1)))
            wet.setFrameOrigin(NSPoint(x: 0, y: tail - drop))
            if changed { invalidateIntrinsicContentSize() }
        }
    }
}
