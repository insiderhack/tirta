import SwiftUI

/// Tulisan "TIRTA" milik Tirta sendiri, bukan dari font. Hurufnya setebal pipa; titik huruf I adalah tetesan air,
/// dan huruf A adalah tangki dengan permukaan air sebagai palangnya.
/// Bentuk yang sama ada di `docs/brand/wordmark.svg`.
struct Wordmark: View {
    /// Tinggi huruf dalam titik.
    var height: CGFloat
    var ink = Theme.ink.color
    var water = Theme.liquid.color

    static let size = CGSize(width: 400, height: 100)
    private static let pipe: CGFloat = 16

    var body: some View {
        let scale = height / Self.size.height
        ZStack {
            Self.waves.applying(.init(scaleX: scale, y: scale)).fill(water)
            Self.letters.applying(.init(scaleX: scale, y: scale)).fill(ink)
        }
        .frame(width: Self.size.width * scale, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tirta").accessibilityAddTraits(.isImage)
    }

    private static func pipes(_ draw: (inout Path) -> Void) -> Path {
        Path(draw).strokedPath(StrokeStyle(lineWidth: pipe, lineCap: .round, lineJoin: .round))
    }

    static let letters = pipes { path in
        func line(_ points: (CGFloat, CGFloat)...) { path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
        // T
        line((8, 8), (74, 8))
        line((41, 8), (41, 92))
        // I, tetesannya ada di `waves`
        line((104, 44), (104, 92))
        // R
        path.move(to: CGPoint(x: 142, y: 92))
        path.addLine(to: CGPoint(x: 142, y: 8))
        path.addLine(to: CGPoint(x: 170, y: 8))
        path.addArc(center: CGPoint(x: 170, y: 31), radius: 23, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: 142, y: 54))
        line((172, 54), (194, 92))
        // T
        line((222, 8), (288, 8))
        line((255, 8), (255, 92))
        // A
        path.move(to: CGPoint(x: 324, y: 92))
        path.addLine(to: CGPoint(x: 324, y: 42))
        path.addArc(center: CGPoint(x: 358, y: 42), radius: 34, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: 392, y: 92))
    }

    /// Tetesan di atas huruf I, dan air di palang huruf A.
    static let parts: (drop: Path, wave: Path) = {
        var drop = Path()
        drop.move(to: CGPoint(x: 104, y: -2))
        drop.addCurve(to: CGPoint(x: 115, y: 17), control1: CGPoint(x: 107, y: 5), control2: CGPoint(x: 115, y: 10))
        drop.addArc(center: CGPoint(x: 104, y: 17), radius: 11, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        drop.addCurve(to: CGPoint(x: 104, y: -2), control1: CGPoint(x: 93, y: 10), control2: CGPoint(x: 101, y: 5))
        // Palang huruf A: menempel di kedua dinding, rata di bawah dan beriak di atas.
        var wave = Path()
        wave.move(to: CGPoint(x: 331, y: 77))
        wave.addLine(to: CGPoint(x: 331, y: 61))
        wave.addCurve(to: CGPoint(x: 358, y: 61), control1: CGPoint(x: 340, y: 53), control2: CGPoint(x: 349, y: 53))
        wave.addCurve(to: CGPoint(x: 385, y: 61), control1: CGPoint(x: 367, y: 69), control2: CGPoint(x: 376, y: 69))
        wave.addLine(to: CGPoint(x: 385, y: 77))
        wave.closeSubpath()
        return (drop, wave)
    }()
    static let waves: Path = {
        var both = parts.drop
        both.addPath(parts.wave)
        return both
    }()
}
