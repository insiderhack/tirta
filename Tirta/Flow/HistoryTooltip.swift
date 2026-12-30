import SwiftUI

/// Nilai semua seri pada satu waktu di masa lalu.
struct HistoryTooltip: View {
    var back: Int
    var interval: Double
    /// Waktu ujung kanan grafik saat putar ulang; nil berarti sekarang.
    var moment: Double?
    var format: (Double) -> String
    var series: [(name: String, values: [Double])]

    var body: some View {
        let lines = series.compactMap { item -> String? in
            let index = item.values.count - 1 - back
            return item.values.indices.contains(index) ? "\(item.name) \(format(item.values[index]))" : nil
        }
        Text(([moment.map { Format.clock($0 - Double(back) * interval) } ?? say("\(Int(Double(back) * interval)) detik lalu", "\(Int(Double(back) * interval)) seconds ago")] + (lines.isEmpty ? [say("Belum ada data", "No data yet")] : lines)).joined(separator: "\n"))
            .font(.system(size: 11)).monospacedDigit().fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(Theme.glass.color, in: RoundedRectangle(cornerRadius: 6))
            .allowsHitTesting(false)
    }
}

extension Format {
    /// Rentang waktu yang muat di grafik, misalnya "3 menit".
    static func span(_ interval: Double) -> String {
        let seconds = Int(interval) * Frame.capacity
        return seconds < 120 ? say("\(seconds) detik", "\(seconds) seconds")
            : String(format: "%g", locale: Preferences.shared.locale, Double(seconds) / 60) + say(" menit", " minutes")
    }
}
