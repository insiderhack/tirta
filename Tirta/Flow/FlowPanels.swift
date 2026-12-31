import SwiftUI

/// Riwayat CPU, jaringan, dan disk dalam wadah kaca berisi air.
/// Jaringan dan disk dibaca dengan aturan sama: ke atas = masuk ke Mac, ke bawah = keluar.
struct FlowPanels: View {
    struct Channel: Identifiable {
        typealias Series = (name: String, values: [Double])
        enum Kind: CaseIterable { case cpu, network, disk }
        var id: Kind
        var title: String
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
    /// Jarak waktu antara dua data.
    var interval: Double
    /// Jeda datangnya data; berbeda dari `interval` saat putar ulang, karena waktunya dipercepat.
    var pace: Double
    /// Waktu yang ditampilkan saat putar ulang; nil berarti sekarang.
    var moment: Double?
    /// Keterangan yang ditahan, dan cara menahannya.
    var pin: ChartPin?
    var onPin: (Channel.Kind, Int?) -> Void
    var onSelect: (String) -> Void
    /// Titik yang sedang ditunjuk kursor.
    @State private var cursor: (channel: Channel.Kind, back: Int)?

    var body: some View {
        let channels = [
            Channel(id: .cpu, title: say("Riwayat CPU", "CPU history"), incoming: (moment == nil ? say("Sekarang", "Now") : say("Saat itu", "Then"), frame.cpu), maximum: 1, format: Format.percent),
            Channel(id: .network, title: say("Jaringan", "Network"), symbol: "globe",
                    incoming: (say("Unduh", "Down"), frame.download), outgoing: (say("Unggah", "Up"), frame.upload), format: Format.rate),
            Channel(id: .disk, title: "Disk", symbol: "internaldrive",
                    incoming: (say("Baca", "Read"), frame.read), outgoing: (say("Tulis", "Write"), frame.write), format: Format.rate)
        ]
        GeometryReader { area in
            let layout = FlowLayout(size: area.size)
            ZStack(alignment: .topLeading) {
                FlowCanvas(channels: channels, threads: frame.now.cpu.threads, samples: frame.samples, interval: pace)
                    .frame(width: area.size.width, height: area.size.height)
                    .accessibilityHidden(true)
                if FlowLayout.hasCaption(area.size) {
                    Text(say("Air mengalir dari chip ke tangki, lalu ke panel di bawahnya. Yang dilepas dan riwayat yang lewat \(Format.span(interval)) dibuang ke pusaran. Klik lapisan, nama, atau grafik untuk rinciannya.",
                             "Water flows from the chip to the tanks, then the panels below. What is released, and history older than \(Format.span(interval)), drains into the whirlpool. Click a layer, name or chart for details."))
                        .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color)
                        .lineLimit(1).minimumScaleFactor(0.8).offset(x: 2, y: layout.plots[0].maxY + FlowLayout.foot + 22)
                }
                threads(layout.rack)
                ForEach(Array(channels.enumerated()), id: \.element.id) { index, channel in
                    let plot = layout.plots[index]
                    // Satu kelompok untuk VoiceOver: judul, lalu grafiknya, sebelum pindah ke panel berikutnya.
                    ZStack(alignment: .topLeading) {
                    header(channel).offset(x: plot.minX, y: plot.minY - FlowLayout.head)
                    if channel.id == .disk, let app = frame.diskUser {
                        diskUser(app).frame(width: plot.width - 48, alignment: .trailing)
                            .offset(x: plot.minX + 48, y: plot.minY - FlowLayout.head)
                    }
                    ZStack(alignment: .topLeading) { overlay(channel, index, layout) }
                    HStack {
                        Text(moment.map { Format.clock($0 - interval * Double(Frame.capacity)) } ?? say("\(Format.span(interval)) lalu", "\(Format.span(interval)) ago"))
                        Spacer()
                        Text(moment.map { Format.clock($0) } ?? say("sekarang", "now"))
                    }
                    .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color)
                    .padding(.leading, FlowLayout.outlet + 12).padding(.trailing, 2)
                    .frame(width: plot.width, height: FlowLayout.foot, alignment: .bottom)
                    .offset(x: plot.minX, y: plot.maxY).accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .contain)
                }
            }
        }
    }

    /// Aplikasi yang paling banyak memakai disk, di ujung kanan judulnya.
    private func diskUser(_ app: AppUsage) -> some View {
        Button { onSelect(app.id) } label: {
            HStack(spacing: 4) {
                if let path = app.path { Image(nsImage: AppIcons.icon(path)).resizable().frame(width: 15, height: 15) }
                Text(app.name).font(.system(size: Lettering.size(12), weight: .medium)).lineLimit(1).truncationMode(.tail)
            }
            .frame(height: 16).roomy()
        }
        .buttonStyle(.plain).padding(.vertical, -Roomy.extra)
        .help(say("Paling banyak memakai disk: baca \(Format.rate(app.disk.incoming)), tulis \(Format.rate(app.disk.outgoing)). Klik untuk menyorotnya.",
                  "Using the disk the most: reading \(Format.rate(app.disk.incoming)), writing \(Format.rate(app.disk.outgoing)). Click to highlight it."))
        .accessibilityLabel(say("Paling banyak memakai disk: \(app.name)", "Using the disk the most: \(app.name)"))
    }

    /// Keterangan rak thread; tabungnya sendiri digambar di kanvas.
    private func threads(_ rack: CGRect) -> some View {
        let loads = frame.now.cpu.threads
        let fast = frame.now.cpu.fastCount
        let kinds = fast.map { say(" \($0) tabung pertama core cepat, sisanya core hemat untuk kerja latar.", " The first \($0) tubes are fast cores, the rest are efficiency cores for background work.") } ?? ""
        let text = say("Beban setiap thread CPU saat ini. Yang tersibuk \(Format.percent(loads.max() ?? 0)).",
                       "The load on each CPU thread right now. The busiest is at \(Format.percent(loads.max() ?? 0)).") + kinds
        return VStack(spacing: 0) {
            Color.clear.contentShape(Rectangle()).frame(height: rack.height)
            Text(loads.isEmpty ? "" : fast.map { say("\($0) cepat, \(loads.count - $0) hemat", "\($0) fast, \(loads.count - $0) efficient") }
                 ?? say("\(loads.count) thread", "\(loads.count) threads"))
                .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color).lineLimit(1).minimumScaleFactor(0.8)
                .frame(height: FlowLayout.foot, alignment: .bottom)
        }
        .frame(width: rack.width)
        .help(text)
        .accessibilityElement().accessibilityLabel(text).accessibilityAddTraits(.isStaticText)
        .offset(x: rack.minX, y: rack.minY)
    }

    private func header(_ channel: Channel) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(channel.title).font(Lettering.title(13))
            HStack(spacing: Lettering.scale > 1 ? 11 : 16) {
                if let outgoing = channel.outgoing {
                    reading(channel, channel.incoming, Theme.liquid.color, above: true)
                    reading(channel, outgoing, Theme.second.color, above: false)
                } else {
                    reading(channel, channel.incoming, nil, above: true)
                    HStack(spacing: 5) {
                        // Bentuknya sama dengan pelampung di dalam grafik.
                        Circle().fill(Theme.liquid.color.opacity(0.55)).frame(width: 7, height: 7)
                        Text(say("Tertinggi", "Peak")).foregroundStyle(Theme.quiet.color)
                        Lettering.amount(channel.format(channel.incoming.values.max() ?? 0), 14)
                    }
                    .font(.system(size: Lettering.size(12))).lineLimit(1).fixedSize()
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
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
            // Angkanya sudah besar, dan di sebelah kanannya ada pipa, jadi tidak ikut "Tulisan lebih besar".
            Lettering.amount(channel.format(series.values.last ?? 0), 14 / Lettering.scale)
        }
        .font(.system(size: Lettering.size(12)))
    }

    @ViewBuilder private func overlay(_ channel: Channel, _ index: Int, _ layout: FlowLayout) -> some View {
        let plot = layout.plots[index]
        Text(channel.format(channel.scale))
            .font(.system(size: Lettering.size(11))).monospacedDigit().foregroundStyle(Theme.ink.color)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(Theme.surface.color.opacity(0.72), in: Capsule())
            .offset(x: plot.minX + 7, y: plot.minY + 6)
            .allowsHitTesting(false).accessibilityHidden(true)
        if let symbol = channel.symbol {
            let port = layout.port(index)
            Image(systemName: symbol)
                .font(.system(size: Lettering.size(15))).foregroundStyle(Theme.ink.color)
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
                .offset(x: port.x - 17, y: port.y - 17)
                .help(channel.id == .disk ? say("Air di pipa atas sedang dibaca, di pipa bawah sedang ditulis.", "The upper pipe is being read, the lower one written.")
                                           : say("Air di pipa atas sedang diunduh, di pipa bawah sedang diunggah.", "The upper pipe is downloading, the lower one uploading."))
        }
        let held = pin?.channel == channel.id ? pin?.place(frame, isPast: moment != nil) : nil
        let pointed = cursor?.channel == channel.id ? cursor?.back : nil
        Color.clear.contentShape(Rectangle())
            .frame(width: plot.width, height: plot.height)
            .onContinuousHover { phase in
                if case .active(let point) = phase { cursor = (channel.id, back(point.x, plot)) } else { cursor = nil }
            }
            // Klik menahan keterangannya; klik lagi di tempat yang sama melepasnya.
            .onTapGesture { point in
                let place = back(point.x, plot)
                onPin(channel.id, held.map { abs($0 - place) <= 2 } == true ? nil : place)
            }
            .spokenSlider(say("Grafik \(channel.title)", "\(channel.title) chart"), note(channel, held ?? 0).lines.joined(separator: ", ")) {
                onPin(channel.id, min(max((held ?? 0) - $0, 0), Frame.capacity - 1))
            }
            .onChange(of: pin) { if let held { Spoken.tell(note(channel, held).lines.joined(separator: ", ")) } }
            .offset(x: plot.minX, y: plot.minY)
        if let held { marker(held, plot, isHeld: true) }
        if let pointed { marker(pointed, plot, isHeld: false) }
        if let shown = pointed ?? held {
            let x = x(shown, plot), isRight = x > plot.width / 2
            note(channel, shown).frame(width: 130, alignment: isRight ? .trailing : .leading)
                .offset(x: plot.minX + (isRight ? x - 138 : x + 8), y: plot.minY + 6).allowsHitTesting(false)
        }
    }

    private func back(_ x: CGFloat, _ plot: CGRect) -> Int { min(max(Int((1 - x / plot.width) * CGFloat(Frame.capacity)), 0), Frame.capacity - 1) }
    private func x(_ back: Int, _ plot: CGRect) -> CGFloat { (1 - (CGFloat(back) + 0.5) / CGFloat(Frame.capacity)) * plot.width }

    private func note(_ channel: Channel, _ back: Int) -> HistoryTooltip {
        HistoryTooltip(back: back, interval: interval, moment: moment, format: channel.format,
                       series: channel.series.map { (channel.id == .cpu ? "CPU" : $0.name, $0.values) })
    }

    /// Garis penunjuk. Yang ditahan berkepala, seperti tongkat ukur yang ditancapkan di air.
    private func marker(_ back: Int, _ plot: CGRect, isHeld: Bool) -> some View {
        Rectangle().fill(Theme.ink.color.opacity(isHeld ? 1 : 0.7)).frame(width: isHeld ? 1.5 : 1, height: plot.height)
            .overlay(alignment: .top) {
                if isHeld { Circle().fill(Theme.ink.color).stroke(Theme.surface.color, lineWidth: 1.5).frame(width: 8, height: 8).offset(y: -4) }
            }
            .offset(x: plot.minX + x(back, plot) - (isHeld ? 0.75 : 0.5), y: plot.minY)
            .allowsHitTesting(false).accessibilityHidden(true)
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
    private static let note: CGFloat = 38, caption: CGFloat = 17
    /// Tinggi panel di jendela biasa, dan tinggi jendela yang mulai dianggap pendek.
    static let height: CGFloat = 224, short: CGFloat = 780, least: CGFloat = 672
    /// Di jendela pendek kalimat di dasarnya hilang, lalu grafiknya memendek, supaya tangkinya tetap mendapat tempat.
    static func height(_ window: CGFloat) -> CGFloat {
        window >= short ? height : height - caption - 23 * min((short - window) / (short - least), 1)
    }
    static func hasCaption(_ size: CGSize) -> Bool { size.height > height - caption }
    /// Jarak lubang keluar riwayat dari tepi kiri wadahnya.
    static let outlet: CGFloat = 18
    var plots: [CGRect]
    var rack: CGRect

    init(size: CGSize) {
        let panel = max((size.width - Self.history - 2 * Self.gap) / 2, Self.live + 20)
        let top = 4 + Self.head, height = max(size.height - top - Self.foot - (Self.hasCaption(size) ? Self.note : Self.note - Self.caption), 10)
        plots = [CGRect(x: 2, y: top, width: Self.history - Self.rack - 16, height: height)] + [0, 1].map {
            CGRect(x: Self.history + Self.gap + CGFloat($0) * (panel + Self.gap), y: top, width: panel - Self.live, height: height)
        }
        rack = CGRect(x: Self.history - Self.rack, y: top, width: Self.rack, height: height)
    }
    func port(_ index: Int) -> CGPoint { CGPoint(x: plots[index].maxX + Self.live - Self.edge, y: plots[index].midY) }
}
