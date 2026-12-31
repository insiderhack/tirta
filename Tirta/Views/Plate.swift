import SwiftUI

/// Isi papan angka: nama, nilai besar dengan satuan kecil, lalu keterangan. Kacanya digambar kanvas tangki.
struct Plate: View {
    var name: String
    var symbol: String
    var amount: String
    var size: CGFloat
    /// Tinggi air di dalam angka, 0...1.
    var level: Double?
    var water = Theme.inkWater
    var detail: String
    var isIdle = false
    var rect: CGRect
    /// Terisi untuk papan yang bisa diklik.
    var action: (() -> Void)?

    var body: some View {
        Group {
            if let action { Button(action: action) { content }.buttonStyle(.plain) } else { content }
        }
        .offset(x: rect.minX, y: rect.minY)
    }

    @ViewBuilder private var content: some View {
        let isDegree = amount.hasSuffix("°")
        let (value, unit) = isDegree ? (String(amount.dropLast()), "°") : Lettering.split(amount)
        let hangs = isDegree || unit == "%"
        // Di jendela kecil, papan yang sempit mengutamakan namanya.
        let isWide = rect.width > 96
        VStack(alignment: .leading, spacing: 6) {
            // Nama yang panjang, misalnya "Penyimpanan", mendahulukan hurufnya daripada ikonnya.
            ViewThatFits(in: .horizontal) {
                if isWide {
                    HStack(spacing: 5) {
                        Image(systemName: symbol).font(.system(size: Lettering.size(11), weight: .medium)).foregroundStyle(Theme.quiet.color)
                        Text(name).font(Lettering.title(12)).fixedSize()
                    }
                    Text(name).font(Lettering.title(12)).fixedSize()
                }
                Text(name).font(.system(size: Lettering.size(11.5), weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(isIdle ? Theme.quiet.color : Theme.ink.color)
            .frame(height: 13)
            // Persen dan derajat menggantung di atas seperti pangkat; satuan lain duduk di garis dasar.
            HStack(alignment: hangs ? .top : .bottom, spacing: hangs ? 3 : 4) {
                FadingText(text: value, font: Lettering.numeral(size, .heavy), color: isIdle ? Theme.quiet : Theme.ink,
                           level: level, water: water)
                if !unit.isEmpty {
                    FadingText(text: unit, font: Lettering.numeral(size * (isDegree ? 0.7 : hangs ? 0.44 : 0.5), .bold), color: Theme.quiet)
                }
            }
            .fixedSize()
            .frame(height: 38, alignment: .bottomLeading)
            Text(detail).font(Lettering.note(11.5)).monospacedDigit()
                .foregroundStyle(Theme.quiet.color)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(height: 13)
        }
        .padding(.horizontal, isWide ? 11 : 7)
        .frame(width: rect.width, height: rect.height, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(amount), \(detail)")
        .accessibilityAddTraits(action == nil ? .isStaticText : [])
    }
}
