import SwiftUI

/// Jaringan dan disk. Keduanya dibaca dengan aturan sama: ke atas = masuk ke Mac, ke bawah = keluar.
struct FlowPanels: View {
    struct Channel: Identifiable {
        var id: String
        var symbol: String
        var incoming: (name: String, values: [Double])
        var outgoing: (name: String, values: [Double])

        /// Satu skala untuk dua arah, dibulatkan ke 1, 2, atau 5 supaya mudah dibaca dan jarang berubah.
        var scale: Double {
            let peak = max(incoming.values.max() ?? 0, outgoing.values.max() ?? 0, 100_000)
            let unit = pow(10, floor(log10(peak)))
            return ([1, 2, 5, 10].first { $0 * unit >= peak * 0.999 } ?? 10) * unit
        }
    }

    var frame: Frame
    var interval: Double
    @State private var cursor: (channel: Int, x: CGFloat)?

    var body: some View {
        let channels = [
            Channel(id: "Jaringan", symbol: "globe", incoming: ("Unduh", frame.download), outgoing: ("Unggah", frame.upload)),
            Channel(id: "Disk", symbol: "internaldrive", incoming: ("Baca", frame.read), outgoing: ("Tulis", frame.write))
        ]
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: FlowLayout.gap) { ForEach(channels) { header($0) } }
            GeometryReader { area in
                let layout = FlowLayout(size: area.size)
                ZStack(alignment: .topLeading) {
                    FlowCanvas(channels: channels, samples: frame.samples, interval: interval)
                        .frame(width: area.size.width, height: area.size.height)
                        .accessibilityHidden(true)
                    ForEach(Array(channels.enumerated()), id: \.element.id) { index, channel in
                        overlay(channel, index, layout)
                    }
                }
            }
            HStack(spacing: FlowLayout.gap) {
                ForEach(channels) { _ in
                    HStack {
                        Text("\(Format.span(interval)) lalu")
                        Spacer()
                        Text("sekarang")
                    }
                    .padding(.trailing, FlowLayout.live)
                }
            }
            .font(.system(size: 10)).foregroundStyle(Theme.quiet.color)
        }
    }

    private func header(_ channel: Channel) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(channel.id).font(.system(size: 13, weight: .semibold))
            HStack(spacing: 16) {
                reading("arrow.up", channel.incoming, Theme.liquid.color)
                reading("arrow.down", channel.outgoing, Theme.second.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Kotak warna di sini memakai posisi yang sama dengan grafiknya: di atas atau di bawah garis tengah.
    private func reading(_ half: String, _ series: (name: String, values: [Double]), _ color: Color) -> some View {
        HStack(spacing: 5) {
            VStack(spacing: 1) {
                RoundedRectangle(cornerRadius: 1).fill(half == "arrow.up" ? color : Theme.grid.color)
                RoundedRectangle(cornerRadius: 1).fill(half == "arrow.up" ? Theme.grid.color : color)
            }
            .frame(width: 9, height: 11)
            Text(series.name).foregroundStyle(Theme.quiet.color)
            Text(Format.rate(series.values.last ?? 0)).monospacedDigit().fontWeight(.medium)
        }
        .font(.system(size: 12))
        .fixedSize()
    }

    @ViewBuilder private func overlay(_ channel: Channel, _ index: Int, _ layout: FlowLayout) -> some View {
        let plot = layout.plots[index], port = layout.port(index)
        Text(Format.rate(channel.scale))
            .font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.quiet.color)
            .padding(.horizontal, 3).background(Theme.surface.color.opacity(0.75), in: RoundedRectangle(cornerRadius: 3))
            .offset(x: plot.minX, y: 2)
            .allowsHitTesting(false)
        Image(systemName: channel.symbol)
            .font(.system(size: 15)).foregroundStyle(Theme.ink.color)
            .frame(width: 34, height: 34)
            .offset(x: port.x - 17, y: port.y - 17)
            .help(channel.id == "Disk" ? "Titik yang keluar dari sini sedang dibaca, yang masuk sedang ditulis."
                                       : "Titik yang keluar dari sini sedang diunduh, yang masuk sedang diunggah.")
        Color.clear.contentShape(Rectangle())
            .frame(width: plot.width, height: plot.height)
            .onContinuousHover { phase in
                if case .active(let point) = phase { cursor = (index, point.x) } else { cursor = nil }
            }
            .offset(x: plot.minX)
        if let cursor, cursor.channel == index {
            Rectangle().fill(Theme.quiet.color).frame(width: 1, height: plot.height)
                .offset(x: plot.minX + cursor.x).allowsHitTesting(false)
            HistoryTooltip(back: Int((1 - cursor.x / plot.width) * CGFloat(Frame.capacity)), interval: interval,
                           format: Format.rate, series: [channel.incoming, channel.outgoing])
                .offset(x: plot.minX + (cursor.x > plot.width / 2 ? cursor.x - 140 : cursor.x + 10), y: 6)
        }
    }
}

/// Posisi grafik dan ikon, dipakai bersama oleh Metal dan SwiftUI.
struct FlowLayout {
    static let gap: CGFloat = 34
    /// Lebar zona di kanan grafik tempat paket data terbang.
    static let live: CGFloat = 78
    var plots: [CGRect]

    init(size: CGSize) {
        let panel = max((size.width - Self.gap) / 2, Self.live + 20)
        plots = [0, 1].map { CGRect(x: CGFloat($0) * (panel + Self.gap), y: 0, width: panel - Self.live, height: size.height) }
    }
    func port(_ index: Int) -> CGPoint { CGPoint(x: plots[index].maxX + Self.live - 18, y: plots[index].midY) }
}
