import SwiftUI

/// Pembuka saat Tirta dinyalakan. Hanya sekali, hanya kalau jendelanya memang terbuka, dan pembacaan sensor tetap berjalan di belakangnya.
@MainActor @Observable
final class Splash {
    static let shared = Splash()
    private(set) var isPlaying = false
    @ObservationIgnored private var hasPlayed = false

    func play() {
        guard !hasPlayed, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        (hasPlayed, isPlaying) = (true, true)
    }
    func end() { isPlaying = false }
}

/// Tetesan jatuh dan menjadi titik huruf I, huruf lain tergambar seperti pipa, air mengisi huruf A,
/// lalu logonya meluncur ke tempatnya di atas jendela. Klik untuk melewati.
struct SplashView: NSViewRepresentable {
    func makeNSView(context: Context) -> Stage { Stage() }
    func updateNSView(_ view: Stage, context: Context) {}

    final class Stage: NSView {
        private let paper = CAGradientLayer(), glow = CAGradientLayer(), logo = CALayer(), cut = CAShapeLayer()
        private let drop = CAShapeLayer(), ring = CAShapeLayer(), wave = CAShapeLayer()
        private var letters: [(layer: CAShapeLayer, order: Double)] = []
        private var hasStarted = false
        /// Lebar logo di tengah jendela, dan di tempat akhirnya.
        private static let wide: CGFloat = 340, small: CGFloat = 44

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            // Dibalik, supaya koordinatnya sama dengan huruf di `Wordmark`.
            glow.type = .radial
            (glow.startPoint, glow.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1))
            for part in [paper, glow, logo] { layer?.addSublayer(part) }
            logo.anchorPoint = .zero
            for (path, order) in Self.strokes {
                let part = CAShapeLayer()
                (part.path, part.fillColor, part.lineWidth, part.lineCap, part.lineJoin) = (path, nil, 16, .round, .round)
                logo.addSublayer(part)
                letters.append((part, order))
            }
            let shapes = Wordmark.parts
            ring.path = CGPath(ellipseIn: CGRect(x: -30, y: -9, width: 60, height: 18), transform: nil)
            (ring.position, ring.fillColor, ring.lineWidth, ring.opacity) = (CGPoint(x: 104, y: 24), nil, 3, 0)
            drop.path = shapes.drop.cgPath
            wave.path = shapes.wave.cgPath
            // Air hanya terlihat di dalam huruf A.
            cut.path = CGPath(rect: CGRect(x: 320, y: 50, width: 76, height: 30), transform: nil)
            let tank = CALayer()
            tank.mask = cut
            tank.addSublayer(wave)
            for part in [ring, drop, tank] { logo.addSublayer(part) }
            setAccessibilityElement(true)
            setAccessibilityRole(.image)
            setAccessibilityLabel("Tirta")
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override var isFlipped: Bool { true }
        override func makeBackingLayer() -> CALayer { let layer = CALayer(); layer.masksToBounds = true; return layer }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            paper.frame = bounds
            glow.frame = bounds.insetBy(dx: bounds.width * 0.1, dy: bounds.height * 0.1)
            logo.position = start.0
            logo.setAffineTransform(CGAffineTransform(scaleX: start.1, y: start.1))
            paint()
            CATransaction.commit()
            if !hasStarted, window != nil, bounds.width > 0 { hasStarted = true; run() }
        }

        private var start: (CGPoint, CGFloat) { (CGPoint(x: bounds.midX - Self.wide / 2, y: bounds.midY - Self.wide / 8), Self.wide / 400) }
        /// Tempat `Wordmark` di baris tombol jendela.
        private var end: (CGPoint, CGFloat) {
            let inset = (window?.contentView?.safeAreaInsets.top ?? 28)
            return (CGPoint(x: bounds.midX - Self.small / 2, y: inset - 20), Self.small / 400)
        }

        private func paint() {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                paper.colors = [Theme.surface.nsColor.cgColor, Theme.shade.nsColor.cgColor]
                glow.colors = [Theme.current.nsColor.cgColor, Theme.current.nsColor.withAlphaComponent(0).cgColor]
                letters.forEach { $0.layer.strokeColor = Theme.ink.nsColor.cgColor }
                ring.strokeColor = Theme.liquid.nsColor.cgColor
                drop.fillColor = Theme.liquid.nsColor.cgColor
                wave.fillColor = Theme.liquid.nsColor.cgColor
            }
        }

        private func run() {
            let now = CACurrentMediaTime()
            func go(_ layer: CALayer, _ key: String, _ values: [Any], _ times: [NSNumber]? = nil, _ seconds: Double, at delay: Double, _ curve: (Float, Float, Float, Float)) {
                let motion = CAKeyframeAnimation(keyPath: key)
                (motion.values, motion.keyTimes, motion.duration, motion.fillMode) = (values, times, seconds, .both)
                motion.beginTime = layer.convertTime(now, from: nil) + delay
                motion.timingFunction = CAMediaTimingFunction(controlPoints: curve.0, curve.1, curve.2, curve.3)
                motion.isRemovedOnCompletion = false
                layer.add(motion, forKey: key)
            }
            let fall = (Float(0.55), Float(0), Float(0.9), Float(0.45)), draw = (Float(0.3), Float(0), Float(0.15), Float(1)), even = (Float(0), Float(0), Float(1), Float(1))
            go(drop, "transform.translation.y", [-240, 0], nil, 0.4, at: 0.06, fall)
            go(drop, "opacity", [0, 1, 1], [0, 0.25, 1], 0.4, at: 0.06, even)
            go(ring, "transform.scale", [0.2, 2.6], nil, 0.52, at: 0.455, (0.1, 0.7, 0.3, 1))
            go(ring, "opacity", [0, 0.9, 0], [0, 0.02, 1], 0.52, at: 0.455, even)
            for (letter, order) in letters {
                go(letter, "strokeEnd", [0, 1], nil, 0.52, at: 0.45 + order * 0.085, draw)
                go(letter, "opacity", [0, 1, 1], [0, 0.04, 1], 0.52, at: 0.45 + order * 0.085, draw)
            }
            go(wave, "position", [NSValue(point: CGPoint(x: -7, y: 30)), NSValue(point: .zero)], nil, 0.42, at: 0.96, (0.2, 0.8, 0.3, 1))
            let away = (Float(0.6), Float(0), Float(0.1), Float(1))
            go(logo, "position", [NSValue(point: start.0), NSValue(point: end.0)], nil, 0.56, at: 1.4, away)
            go(logo, "transform.scale", [start.1, end.1], nil, 0.56, at: 1.4, away)
            for part in [paper, glow] { go(part, "opacity", [1, 0], nil, 0.44, at: 1.72, (0.42, 0, 0.58, 1)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.18) { Splash.shared.end() }
        }

        override func mouseDown(with event: NSEvent) { Splash.shared.end() }
        override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }

        /// Garis tengah setiap huruf, digambar dari bawah seperti pipa yang dialiri. Urutannya dari I ke luar.
        private static let strokes: [(CGPath, Double)] = {
            func path(_ draw: (CGMutablePath) -> Void) -> CGPath { let path = CGMutablePath(); draw(path); return path }
            func line(_ path: CGMutablePath, _ points: [(CGFloat, CGFloat)]) { path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) }) }
            return [
                (path { line($0, [(41, 92), (41, 8)]); line($0, [(41, 8), (8, 8)]); line($0, [(41, 8), (74, 8)]) }, 1),
                (path { line($0, [(104, 92), (104, 44)]) }, 0),
                (path {
                    line($0, [(142, 92), (142, 8), (170, 8)])
                    $0.addArc(center: CGPoint(x: 170, y: 31), radius: 23, startAngle: -.pi / 2, endAngle: .pi / 2, clockwise: false)
                    $0.addLine(to: CGPoint(x: 142, y: 54))
                    line($0, [(172, 54), (194, 92)])
                }, 1),
                (path { line($0, [(255, 92), (255, 8)]); line($0, [(255, 8), (222, 8)]); line($0, [(255, 8), (288, 8)]) }, 2),
                (path {
                    line($0, [(324, 92), (324, 42)])
                    $0.addArc(center: CGPoint(x: 358, y: 42), radius: 34, startAngle: .pi, endAngle: 0, clockwise: false)
                    $0.addLine(to: CGPoint(x: 392, y: 92))
                }, 3)
            ]
        }()
    }
}
