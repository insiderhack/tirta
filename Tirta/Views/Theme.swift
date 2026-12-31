import SwiftUI

/// Semua warna app, sepasang untuk mode terang dan gelap.
/// Biru, jingga, dan toska sudah diuji tetap bisa dibedakan oleh penderita buta warna.
enum Theme {
    struct Pair {
        let light: UInt32, dark: UInt32
        /// Dibuat sekali per warna. Kalau dibuat ulang di setiap pemakaian, cache teks macOS menganggapnya
        /// warna berbeda dan terus menyimpan salinan baru, jadi memori naik perlahan.
        let nsColor: NSColor
        let color: Color

        init(light: UInt32, dark: UInt32) {
            (self.light, self.dark) = (light, dark)
            nsColor = NSColor(name: nil) { appearance in
                let rgb = Self.components(appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
                return NSColor(srgbRed: CGFloat(rgb.x), green: CGFloat(rgb.y), blue: CGFloat(rgb.z), alpha: 1)
            }
            color = Color(nsColor: nsColor)
        }
        func vector(dark isDark: Bool) -> SIMD4<Float> { SIMD4(Self.components(isDark ? dark : light), 1) }

        private static func components(_ hex: UInt32) -> SIMD3<Float> {
            SIMD3(Float(hex >> 16 & 0xFF), Float(hex >> 8 & 0xFF), Float(hex & 0xFF)) / 255
        }
    }

    static let surface = Pair(light: 0xEDF1F5, dark: 0x141A22)
    /// Arus terang dan bagian teduh di latar; keduanya dekat dengan `surface` supaya teks tetap terbaca.
    static let current = Pair(light: 0xCFE3F7, dark: 0x1A3048)
    static let shade = Pair(light: 0xF8FAFC, dark: 0x0E131A)
    static let glass = Pair(light: 0xDCE3EB, dark: 0x1E2732)
    static let grid = Pair(light: 0xBFCBD8, dark: 0x344254)
    static let ink = Pair(light: 0x12202E, dark: 0xEEF3F8)
    static let quiet = Pair(light: 0x536373, dark: 0x9BA9B8)
    /// `quiet` di atas kaca buram, yang bisa jadi lebih terang atau lebih gelap tergantung wallpaper.
    static let quietOnFrost = Pair(light: 0x2B3844, dark: 0xE4EAF1)

    static let liquid = Pair(light: 0x257DE0, dark: 0x338CED)
    static let liquidAlternate = Pair(light: 0x4B95E8, dark: 0x2672C6)
    static let others = Pair(light: 0x9BBFE6, dark: 0x2F527A)
    static let system = Pair(light: 0xA3AFBC, dark: 0x4B5866)
    /// Aplikasi yang sedang disorot, dan aliran beban ke CPU dan memori.
    static let focus = Pair(light: 0xF47230, dark: 0xE76624)
    /// Air di dalam angka besar: di antara `liquid` dan `ink`, supaya angkanya tetap terbaca utuh.
    static let inkWater = Pair(light: 0x1C5FAE, dark: 0x6FB1F6)
    static let inkHeat = Pair(light: 0xAD3F09, dark: 0xFF9A5C)
    static let second = Pair(light: 0x00B894, dark: 0x00A888)
}

enum Format {
    private static var locale: Locale { Preferences.shared.locale }
    private static func number(_ value: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", locale: locale, value)
    }

    static func percent(_ value: Double) -> String {
        value > 0 && value < 0.01 ? "<1%" : "\(Int((value * 100).rounded()))%"
    }
    static func finePercent(_ value: Double) -> String { number(value * 100, 1) + "%" }

    static func memory(_ bytes: UInt64) -> String {
        let gigabytes = Double(bytes) / 1_073_741_824
        return gigabytes >= 1 ? number(gigabytes, 1) + " GB" : number(Double(bytes) / 1_048_576, 0) + " MB"
    }

    static func storage(_ bytes: Int64) -> String { number(Double(bytes) / 1e9, 0) + " GB" }

    /// "2 jam" atau "1,5 jam".
    static func hours(_ seconds: Double) -> String {
        let hours = (seconds / 1800).rounded() / 2
        return String(format: "%g", locale: locale, hours) + (hours == 1 ? say(" jam", " hour") : say(" jam", " hours"))
    }

    static func celsius(_ value: Double) -> String { number(value, 0) + " °C" }
    static func watts(_ value: Double) -> String { number(value, value < 9.95 ? 1 : 0) + " W" }
    static func speed(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0)).locale(locale)) + " rpm" }

    private static var perSecond: String { say("/dtk", "/s") }
    static func rate(_ bytes: Double) -> String {
        switch bytes {
        case 1e9...: number(bytes / 1e9, 1) + " GB" + perSecond
        case 1e6...: number(bytes / 1e6, 1) + " MB" + perSecond
        default: number(bytes / 1e3, 0) + " KB" + perSecond
        }
    }
    /// Paling banyak tiga angka dan satu koma, untuk tempat yang sempit.
    static func shortRate(_ bytes: Double) -> String {
        let (value, unit) = bytes >= 999.5e6 ? (bytes / 1e9, " GB") : bytes >= 999.5e3 ? (bytes / 1e6, " MB") : (bytes / 1e3, " KB")
        return number(value, unit == " KB" || value >= 99.95 ? 0 : 1) + unit + perSecond
    }
}
