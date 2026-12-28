import SwiftUI

/// Grafik riwayat dengan skala tertulis. Arahkan kursor untuk membaca nilai pada satu waktu.
struct HistoryChart: View {
    struct Series { var name: String; var values: [Double]; var color: Color }

    var title: String
    var series: [Series]
    /// Batas atas tetap; nil berarti mengikuti puncak data.
    var maximum: Double?
    var interval: Double
    var format: (Double) -> String
    @State private var cursor: CGFloat?

    var body: some View {
        let top = maximum ?? max(series.flatMap(\.values).max() ?? 0, 100_000)
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 13, weight: .semibold))
            HStack(spacing: 16) {
                ForEach(series, id: \.name) { item in
                    HStack(spacing: 5) {
                        if series.count > 1 {
                            RoundedRectangle(cornerRadius: 1).fill(item.color).frame(width: 10, height: 3)
                        }
                        Text(item.name).foregroundStyle(Theme.quiet.color)
                        Text(format(item.values.last ?? 0)).monospacedDigit()
                    }
                    .fixedSize()
                }
            }
            .font(.system(size: 11.5))
            GeometryReader { area in
                plot(top)
                    .overlay(alignment: .topLeading) {
                        Text(format(top)).font(.system(size: 10)).monospacedDigit()
                            .foregroundStyle(Theme.quiet.color).padding(.top, 3)
                    }
                    .overlay(alignment: .topLeading) { tooltip(area.size.width) }
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        if case .active(let point) = phase { cursor = point.x } else { cursor = nil }
                    }
            }
            HStack {
                Text("\(Format.span(interval)) lalu")
                Spacer()
                Text("sekarang")
            }
            .font(.system(size: 10)).foregroundStyle(Theme.quiet.color)
        }
        .accessibilityElement(children: .combine)
    }

    private func plot(_ top: Double) -> some View {
        Canvas { context, size in
            for y in [0.5, size.height - 0.5] {
                context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                               with: .color(Theme.grid.color), lineWidth: 1)
            }
            let step = size.width / CGFloat(Frame.capacity - 1)
            for item in series where item.values.count > 1 {
                let start = size.width - step * CGFloat(item.values.count - 1)
                var line = Path()
                line.addLines(item.values.enumerated().map { index, value in
                    CGPoint(x: start + step * CGFloat(index),
                            y: 1 + (size.height - 2) * (1 - min(max(value / top, 0), 1)))
                })
                if series.count == 1 {
                    var area = line
                    area.addLine(to: CGPoint(x: size.width, y: size.height))
                    area.addLine(to: CGPoint(x: start, y: size.height))
                    context.fill(area, with: .color(item.color.opacity(0.14)))
                }
                context.stroke(line, with: .color(item.color), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            if let cursor {
                context.stroke(Path { $0.move(to: CGPoint(x: cursor, y: 0)); $0.addLine(to: CGPoint(x: cursor, y: size.height)) },
                               with: .color(Theme.quiet.color), lineWidth: 1)
            }
        }
    }

    @ViewBuilder private func tooltip(_ width: CGFloat) -> some View {
        if let cursor, width > 0 {
            let back = Int((Double(1 - cursor / width) * Double(Frame.capacity - 1)).rounded())
            HistoryTooltip(back: back, interval: interval, format: format,
                           series: series.map { ($0.name == "Sekarang" ? title : $0.name, $0.values) })
                .offset(x: cursor > width / 2 ? cursor - 130 : cursor + 10, y: 4)
        }
    }
}

/// Nilai semua seri pada satu waktu di masa lalu.
struct HistoryTooltip: View {
    var back: Int
    var interval: Double
    var format: (Double) -> String
    var series: [(name: String, values: [Double])]

    var body: some View {
        let lines = series.compactMap { item -> String? in
            let index = item.values.count - 1 - back
            return item.values.indices.contains(index) ? "\(item.name) \(format(item.values[index]))" : nil
        }
        Text((["\(Int(Double(back) * interval)) detik lalu"] + (lines.isEmpty ? ["Belum ada data"] : lines)).joined(separator: "\n"))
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
        return seconds < 120 ? "\(seconds) detik"
            : "\(String(format: "%g", locale: Locale(identifier: "id_ID"), Double(seconds) / 60)) menit"
    }
}
