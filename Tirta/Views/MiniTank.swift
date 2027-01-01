import SwiftUI

/// Tangki kecil untuk panel menu bar. Ombaknya dijalankan Core Animation, jadi app ini sendiri tidak ikut bekerja.
struct MiniTank: NSViewRepresentable {
    /// Tinggi air, 0...1.
    var level: Double
    /// Bagian dari `level` yang dipakai aplikasi teratas; digambar jingga di permukaan.
    var hot: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MiniTankView { MiniTankView() }
    func updateNSView(_ view: MiniTankView, context: Context) { view.update(level: level, hot: hot, moves: !reduceMotion) }
}

final class MiniTankView: NSView {
    private static let corner: CGFloat = 13
    private let glass = CALayer(), shine = CAGradientLayer(), rim = CALayer()
    private let hotWater = CAShapeLayer(), water = CAShapeLayer()
    private var level: CGFloat = 0, hot: CGFloat = 0
    private var moves = true, drawn = CGSize.zero

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        glass.masksToBounds = true
        for part in [glass, rim] {
            part.cornerRadius = Self.corner
            part.cornerCurve = .continuous
            layer?.addSublayer(part)
        }
        // Air jingga di belakang, air biru di depannya sampai batas aplikasi teratas.
        [hotWater, water, shine].forEach(glass.addSublayer)
        shine.startPoint = CGPoint(x: 0, y: 0.5)
        shine.endPoint = CGPoint(x: 1, y: 0.5)
        shine.locations = [0, 0.14, 0.3, 0.86, 1]
        rim.borderWidth = 1.5
        setAccessibilityElement(false)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func update(level: Double, hot: Double, moves: Bool) {
        let next = min(max(CGFloat(level), 0), 1), share = min(max(CGFloat(hot), 0), next)
        guard next != self.level || share != self.hot || moves != self.moves else { return }
        (self.level, self.hot, self.moves) = (next, share, moves)
        place(animated: moves)
        ripple()
    }

    override func layout() {
        super.layout()
        guard bounds.size != drawn, bounds.width > 0 else { return }
        drawn = bounds.size
        CATransaction.nest()
        CATransaction.setDisableActions(true)
        [glass, rim, shine].forEach { $0.frame = bounds }
        hotWater.path = wave(height: 1.6, phase: 0)
        water.path = wave(height: 1.6, phase: 1.9)
        CATransaction.commit()
        // Jarak geser ombak mengikuti lebar tangki, jadi dimulai lagi dengan lebar yang baru.
        [hotWater, water].forEach { $0.removeAnimation(forKey: "ripple") }
        place(animated: false)
        ripple()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        paint()
    }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        paint()
        ripple()
    }

    /// Permukaan berombak di y = 0, selebar dua kali tangki supaya bisa bergeser satu gelombang tanpa putus.
    private func wave(height: CGFloat, phase: CGFloat) -> CGPath {
        let path = CGMutablePath(), width = bounds.width
        path.move(to: CGPoint(x: 0, y: -bounds.height - 4))
        for x in stride(from: 0, through: width * 2, by: 2) {
            path.addLine(to: CGPoint(x: x, y: height * sin(x / width * 2 * .pi + phase)))
        }
        path.addLine(to: CGPoint(x: width * 2, y: -bounds.height - 4))
        path.closeSubpath()
        return path
    }

    private func place(animated: Bool) {
        // Di bawah satu titik airnya tidak terlihat, jadi disembunyikan sekalian ombaknya.
        func height(_ value: CGFloat) -> CGFloat { value < 0.005 ? -4 : value * bounds.height }
        CATransaction.nest()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.8)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.3, 0, 0.15, 1))
        hotWater.position.y = height(hot < 0.005 ? 0 : level)
        water.position.y = height(level - hot)
        CATransaction.commit()
    }

    private func ripple() {
        for (part, seconds) in [(hotWater, 3.4), (water, 4.6)] {
            guard moves, window != nil, bounds.width > 0 else { part.removeAnimation(forKey: "ripple"); continue }
            guard part.animation(forKey: "ripple") == nil else { continue }
            let motion = CABasicAnimation(keyPath: "transform.translation.x")
            motion.fromValue = 0
            motion.toValue = -bounds.width
            motion.duration = seconds
            motion.repeatCount = .infinity
            motion.isRemovedOnCompletion = false
            // Riaknya pelan, jadi 30 gambar per detik cukup dan layar tidak perlu disusun ulang 60 kali.
            motion.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            part.add(motion, forKey: "ripple")
        }
    }

    private func paint() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            CATransaction.nest()
            CATransaction.setDisableActions(true)
            glass.backgroundColor = Theme.glass.nsColor.withAlphaComponent(0.45).cgColor
            rim.borderColor = Theme.grid.nsColor.cgColor
            hotWater.fillColor = Theme.focus.nsColor.cgColor
            water.fillColor = Theme.liquid.nsColor.cgColor
            shine.colors = [0.05, 0.3, 0.02, 0, 0.14].map { NSColor.white.withAlphaComponent($0).cgColor }
            CATransaction.commit()
        }
    }
}

/// Ikon menu bar: tetes air yang terisi setinggi angka di sampingnya.
enum MenuBarIcon {
    @MainActor private static var cache: [Int: NSImage] = [:]

    /// Sepuluh tingkat cukup untuk ukuran sekecil ini.
    static func step(_ percent: Int) -> Int { min(max(Int((Double(percent) / 10).rounded(.up)), 0), 10) }

    @MainActor static func image(level percent: Int) -> NSImage {
        let step = step(percent)
        if let hit = cache[step] { return hit }
        let image = NSImage(size: NSSize(width: 14, height: 17), flipped: false) { _ in
            let shell = drop(center: NSPoint(x: 7, y: 6.6), radius: 5.2, tip: 15.9)
            shell.lineWidth = 1.4
            shell.lineJoinStyle = .round
            shell.stroke()
            guard step > 0 else { return true }
            // Celah tipis antara garis dan air, supaya bentuk tetesnya tetap terbaca saat penuh.
            drop(center: NSPoint(x: 7, y: 6.6), radius: 3.5, tip: 12.6).addClip()
            let top = 3.1 + 9.5 * CGFloat(step) / 10, dip: CGFloat = step == 10 ? 0 : 1.2
            let water = NSBezierPath()
            water.move(to: NSPoint(x: 0, y: 0))
            water.line(to: NSPoint(x: 0, y: top))
            water.curve(to: NSPoint(x: 14, y: top), controlPoint1: NSPoint(x: 6, y: top + dip * 2), controlPoint2: NSPoint(x: 8, y: top - dip * 2))
            water.line(to: NSPoint(x: 14, y: 0))
            water.close()
            water.fill()
            return true
        }
        image.isTemplate = true
        cache[step] = image
        return image
    }

    /// Lingkaran di bawah yang meruncing ke `tip` di atas.
    private static func drop(center: NSPoint, radius: CGFloat, tip: CGFloat) -> NSBezierPath {
        let path = NSBezierPath(), angle: CGFloat = 22
        path.appendArc(withCenter: center, radius: radius, startAngle: 180 - angle, endAngle: angle)
        let side = NSPoint(x: center.x + radius * cos(angle * .pi / 180), y: center.y + radius * sin(angle * .pi / 180))
        let top = NSPoint(x: center.x, y: tip), lean = (tip - side.y) * 0.42
        path.curve(to: top, controlPoint1: NSPoint(x: side.x - lean * 0.4, y: side.y + lean), controlPoint2: NSPoint(x: top.x + radius * 0.22, y: tip - lean * 0.55))
        path.curve(to: NSPoint(x: 2 * center.x - side.x, y: side.y),
                   controlPoint1: NSPoint(x: top.x - radius * 0.22, y: tip - lean * 0.55),
                   controlPoint2: NSPoint(x: 2 * center.x - side.x + lean * 0.4, y: side.y + lean))
        path.close()
        return path
    }
}
