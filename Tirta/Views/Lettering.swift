import SwiftUI

/// Gaya huruf app: seperti papan di ruang mesin. Judul lebar dan tegas, angka tinggi dan ramping, satuan kecil.
/// Semuanya dari keluarga huruf bawaan macOS, jadi tidak ada font yang perlu dibawa.
enum Lettering {
    static func title(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight).width(.expanded) }
    static func note(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight).width(.condensed) }

    /// "4,6 GB" menjadi angka tebal dan satuan kecil yang redup, supaya angkanya terbaca lebih dulu.
    static func amount(_ text: String, _ size: CGFloat, ink: Color = Theme.ink.color, quiet: Color = Theme.quiet.color) -> Text {
        let (value, unit) = split(text)
        return Text(value).font(.system(size: size, weight: .bold)).monospacedDigit().foregroundStyle(ink)
            + Text(unit.isEmpty ? "" : (unit == "%" ? unit : "\u{2009}" + unit))
                .font(.system(size: size * 0.78, weight: .medium)).foregroundStyle(quiet)
    }

    static func split(_ text: String) -> (value: String, unit: String) {
        if text.hasSuffix("%") { return (String(text.dropLast()), "%") }
        guard let space = text.firstIndex(of: " ") else { return (text, "") }
        return (String(text[..<space]), String(text[text.index(after: space)...]))
    }

    /// Angka besar: ramping dan sangat tebal, dengan lebar digit yang sama supaya tidak bergoyang.
    static func numeral(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        steady(.systemFont(ofSize: size, weight: weight, width: .compressed))
    }
    static func steady(_ font: NSFont) -> NSFont {
        let digits: [NSFontDescriptor.FeatureKey: Int] = [.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]
        return NSFont(descriptor: font.fontDescriptor.addingAttributes([.featureSettings: [digits]]), size: font.pointSize) ?? font
    }
}
