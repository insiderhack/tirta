import Foundation

/// Rumus air dan gelembung sungguhan, diperlambat supaya enak dilihat. Satu titik layar dianggap 0,35 mm.
enum Bubble {
    private static let metersPerPoint: Float = 0.35e-3
    /// Titik per detik untuk setiap m/dtk.
    static let pace: Float = 250
    private static let gravity: Float = 9.81, density: Float = 1000, tension: Float = 0.073, viscosity: Float = 1e-6

    /// Laju naik dalam m/dtk. Gelembung kecil ditahan kekentalan (Levich); yang besar mengikuti laju gelombang
    /// air seukurannya (Mendelson). Karena itu yang tercepat berukuran sedang, bukan yang terbesar.
    static func rise(_ radius: Float) -> Float {
        let r = radius * metersPerPoint
        let small = gravity * r * r / (9 * viscosity)
        let large = (tension / (density * r) + gravity * r).squareRoot()
        return small * large / (small * small + large * large).squareRoot()
    }

    /// Lebar dibanding tinggi: tekanan air memipihkan gelembung besar, tegangan permukaan membulatkan yang kecil.
    static func aspect(_ radius: Float) -> Float {
        let speed = rise(radius)
        return 1 + 0.16 * density * speed * speed * 2 * radius * metersPerPoint / tension
    }

    /// Di bawah jari-jari 0,926 mm gelembung naik lurus; di atasnya jalurnya berkelok (Herrada dan Eggers, 2023).
    static func unsteady(_ radius: Float) -> Float {
        let millimeters = radius * metersPerPoint * 1000
        let t = min(max((millimeters - 0.82) / 0.22, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// Aliran di pipa bundar yang terisi sebagian (Manning).
enum Channel {
    /// Laju air dibanding pipa penuh, untuk deras 0...1. Tercepat saat pipa terisi sekitar 81%, bukan saat penuh.
    static func speed(_ flow: Float) -> Float {
        let depth = acos(1 - 2 * min(max(flow, 0.04), 1)) / .pi
        let angle = 2 * acos(1 - 2 * depth)
        return pow((angle - sin(angle)) / angle, 2 / 3)
    }
}
