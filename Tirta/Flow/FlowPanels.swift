import SwiftUI

/// Riwayat CPU, jaringan, dan disk dalam wadah kaca berisi air.
/// Jaringan dan disk dibaca dengan aturan sama: ke atas = masuk ke Mac, ke bawah = keluar.
struct FlowPanels: View {
    struct Channel: Identifiable {
        typealias Series = (name: String, values: [Double])
        var id: String
        var symbol: String?
        var incoming: Series
        var outgoing: Series?
        /// Batas atas tetap; nil berarti mengikuti puncak data.
        var maximum: Double?
        var format: (Double) -> String

        /// Satu skala untuk dua arah, dibulatkan ke 1, 2, atau 5 supaya mudah dibaca dan jarang berubah.
        var scale: Double {
            if let maximum { return maximum }
            let peak = max(incoming.values.max() ?? 0, outgoing?.values.max() ?? 0, 100_000)
            let unit = pow(10, floor(log10(peak)))
            return ([1, 2, 5, 10].first { $0 * unit >= peak * 0.999 } ?? 10) * unit
        }
        var series: [Series] { [incoming] + (outgoing.map { [$0] } ?? []) }
    }

    var frame: Frame
    var interval: Double
    @State private var cursor: (channel: Int, x: CGFloat)?

    var body: some View {
        let channels = [
            Channel(id: "Riwayat CPU", incoming: ("Sekarang", frame.cpu), maximum: 1, format: Format.percent),
            Channel(id: "Jaringan", symbol: "globe", incoming: ("Unduh", frame.download), outgoing: ("Unggah", frame.upload), format: Format.rate),
            Channel(id: "Disk", symbol: "internaldrive", incoming: ("Baca", frame.read), outgoing: ("Tulis", frame.write), format: Format.rate)
        ]
        GeometryReader { area in
            let layout = FlowLayout(size: area.size)
            ZStack(alignment: .topLeading) {
                FlowCanvas(channels: channels, threads: frame.now.cpu.threads, samples: frame.samples, interval: interval)
                    .frame(width: area.size.width, height: area.size.height)
                    .accessibilityHidden(true)
                Text("Air mengalir dari chip ke tangki, lalu ke panel di bawahnya. Yang dilepas dan riwayat yang lewat \(Format.span(interval)) dibuang ke pusaran. Klik lapisan atau namanya untuk rinciannya.")
                    .font(.system(size: 11)).foregroundStyle(Theme.quiet.color)
                    .offset(x: 2, y: layout.plots[0].maxY + FlowLayout.foot + 22)
                threads(layout.rack)
                ForEach(Array(channels.enumerated()), id: \.element.id) { index, channel in
                    let plot = layout.plots[index]
                    header(channel).offset(x: plot.minX, y: plot.minY - FlowLayout.head)
                    ZStack(alignment: .topLeading) { overlay(channel, index, layout) }
                    HStack {
                        Text("\(Format.span(interval)) lalu")
                        Spacer()
                        Text("sekarang")
                    }
                    .font(.system(size: 10)).foregroundStyle(Theme.quiet.color)
                    .padding(.leading, FlowLayout.outlet + 12).padding(.trailing, 2)
                    .frame(width: plot.width, height: FlowLayout.foot, alignment: .bottom)
                    .offset(x: plot.minX, y: plot.maxY)
                }
            }
        }
    }

    /// Keterangan rak thread; tabungnya sendiri digambar di kanvas.
    private func threads(_ rack: CGRect) -> some View {
        let loads = frame.now.cpu.threads
        let text = "Beban setiap thread CPU saat ini. Yang tersibuk \(Format.percent(loads.max() ?? 0))."
        return VStack(spacing: 0) {
            Color.clear.contentShape(Rectangle()).frame(height: rack.height)
            Text(loads.isEmpty ? "" : "\(loads.count) thread")
                .font(.system(size: 10)).foregroundStyle(Theme.quiet.color)
                .frame(height: FlowLayout.foot, alignment: .bottom)
        }
        .frame(width: rack.width)
        .help(text)
        .accessibilityElement().accessibilityLabel(text)
        .offset(x: rack.minX, y: rack.minY)
    }

    private func header(_ channel: Channel) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(channel.id).font(Lettering.title(13))
            HStack(spacing: 16) {
                if let outgoing = channel.outgoing {
                    reading(channel, channel.incoming, Theme.liquid.color, above: true)
                    reading(channel, outgoing, Theme.second.color, above: false)
                } else {
                    reading(channel, channel.incoming, nil, above: true)
                    HStack(spacing: 5) {
                        // Bentuknya sama dengan pelampung di dalam grafik.
                        Circle().fill(Theme.liquid.color.opacity(0.55)).frame(width: 7, height: 7)
                        Text("Tertinggi").foregroundStyle(Theme.quiet.color)
                        Lettering.amount(channel.format(channel.incoming.values.max() ?? 0), 14)
                    }
                    .font(.system(size: 12)).lineLimit(1).fixedSize()
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    /// Kotak warna di sini memakai posisi yang sama dengan grafiknya: di atas atau di bawah garis tengah.
    private func reading(_ channel: Channel, _ series: Channel.Series, _ color: Color?, above: Bool) -> some View {
        HStack(spacing: 5) {
            if let color {
                VStack(spacing: 1) {
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3).fill(above ? color : Theme.grid.color)
                    UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3).fill(above ? Theme.grid.color : color)
                }
                .frame(width: 8, height: 13)
            }
            Text(series.name).foregroundStyle(Theme.quiet.color)
            Lettering.amount(channel.format(series.values.last ?? 0), 14)
        }
        .font(.system(size: 12))
    }

    @ViewBuilder private func overlay(_ channel: Channel, _ index: Int, _ layout: FlowLayout) -> some View {
        let plot = layout.plots[index]
        Text(channel.format(channel.scale))
            .font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.ink.color)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Theme.surface.color.opacity(0.72), in: Capsule())
            .offset(x: plot.minX + 7, y: plot.minY + 6)
            .allowsHitTesting(false)
        if let symbol = channel.symbol {
            let port = layout.port(index)
            Image(systemName: symbol)
                .font(.system(size: 15)).foregroundStyle(Theme.ink.color)
                .frame(width: 34, height: 34)
                .offset(x: port.x - 17, y: port.y - 17)
                .help(channel.id == "Disk" ? "Air di pipa atas sedang dibaca, di pipa bawah sedang ditulis."
                                           : "Air di pipa atas sedang diunduh, di pipa bawah sedang diunggah.")
        }
        Color.clear.contentShape(Rectangle())
            .frame(width: plot.width, height: plot.height)
            .onContinuousHover { phase in
                if case .active(let point) = phase { cursor = (index, point.x) } else { cursor = nil }
            }
            .offset(x: plot.minX, y: plot.minY)
        if let cursor, cursor.channel == index {
            Rectangle().fill(Theme.ink.color.opacity(0.7)).frame(width: 1, height: plot.height)
                .offset(x: plot.minX + cursor.x, y: plot.minY).allowsHitTesting(false)
            HistoryTooltip(back: Int((1 - cursor.x / plot.width) * CGFloat(Frame.capacity)), interval: interval,
                           format: channel.format, series: channel.series.map { ($0.name == "Sekarang" ? "CPU" : $0.name, $0.values) })
                .offset(x: plot.minX + (cursor.x > plot.width / 2 ? cursor.x - 140 : cursor.x + 10), y: plot.minY + 6)
        }
    }
}

/// Posisi wadah dan ikon, dipakai bersama oleh Metal dan SwiftUI. Urutannya CPU, jaringan, disk.
struct FlowLayout {
    static let gap: CGFloat = 30
    /// Lebar riwayat CPU beserta rak thread di kanannya.
    static let history: CGFloat = 300
    static let rack: CGFloat = 88
    /// Lebar zona di kanan wadah tempat pipa menuju ikon.
    static let live: CGFloat = 84
    /// Jarak ikon dan pipa turunnya dari tepi kanan panel; pipa disk jadi lurus dengan tangki penyimpanan.
    static let edge: CGFloat = 24
    /// Tinggi judul, keterangan waktu, dan penjelasan di dasar.
    static let head: CGFloat = 41
    static let foot: CGFloat = 18
    static let note: CGFloat = 38
    /// Jarak lubang keluar riwayat dari tepi kiri wadahnya.
    static let outlet: CGFloat = 18
    var plots: [CGRect]
    var rack: CGRect

    init(size: CGSize) {
        let panel = max((size.width - Self.history - 2 * Self.gap) / 2, Self.live + 20)
        let top = 4 + Self.head, height = max(size.height - top - Self.foot - Self.note, 10)
        plots = [CGRect(x: 2, y: top, width: Self.history - Self.rack - 16, height: height)] + [0, 1].map {
            CGRect(x: Self.history + Self.gap + CGFloat($0) * (panel + Self.gap), y: top, width: panel - Self.live, height: height)
        }
        rack = CGRect(x: Self.history - Self.rack, y: top, width: Self.rack, height: height)
    }
    func port(_ index: Int) -> CGPoint { CGPoint(x: plots[index].maxX + Self.live - Self.edge, y: plots[index].midY) }
}
