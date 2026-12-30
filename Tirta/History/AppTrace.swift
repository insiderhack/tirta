import SwiftUI

/// Pemakaian satu aplikasi selama 24 jam, diambil dari riwayat.
struct AppTrace: Sendable {
    struct Point: Sendable { var t, cpu, memory, disk: Double }
    var points: [Point] = []
    var end = Date().timeIntervalSince1970
    var start: Double { end - HistoryStore.span }

    init(_ archive: HistoryStore.Archive, id: String) {
        // Satu aplikasi bisa punya beberapa nomor, misalnya setelah namanya berganti bahasa.
        let numbers = Set(archive.names.indices.filter { archive.names[$0].id == id })
        points = archive.moments.compactMap { moment in
            let mine = moment.apps.filter { numbers.contains($0.i) }
            guard !mine.isEmpty else { return nil }
            return Point(t: moment.t, cpu: mine.reduce(0) { $0 + $1.c }, memory: mine.reduce(0) { $0 + Double($1.m) },
                         disk: mine.reduce(0) { $0 + ($1.d?.reduce(0, +) ?? 0) })
        }
    }

    /// Nilai tertinggi di setiap kolom grafik; nil bila tidak tercatat.
    func columns(_ count: Int, _ value: KeyPath<Point, Double>) -> [Double?] {
        var result = [Double?](repeating: nil, count: max(count, 1))
        for point in points {
            let column = Int((point.t - start) / HistoryStore.span * Double(count))
            if result.indices.contains(column) { result[column] = max(result[column] ?? 0, point[keyPath: value]) }
        }
        return result
    }
}

/// Grafik 24 jam satu aplikasi: CPU, memori, dan disk pada sumbu waktu yang sama.
struct AppDetail: View {
    var app: AppUsage
    var onJump: (Double) -> Void
    @State private var trace: AppTrace?
    /// Letak kursor, 0...1, dipakai bersama ketiga grafik.
    @State private var cursor: Double?
    private static let width: CGFloat = 500, columns = 250

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                if let path = app.path { Image(nsImage: AppIcons.icon(path)).resizable().frame(width: 24, height: 24) }
                Text(app.name).font(Lettering.title(16, .heavy)).lineLimit(1)
                Spacer()
                Text(cursor.map { Format.moment((trace?.start ?? 0) + $0 * HistoryStore.span) } ?? say("24 jam terakhir", "Last 24 hours"))
                    .monospacedDigit().foregroundStyle(Theme.quiet.color)
            }
            if let trace, !trace.points.isEmpty {
                chart(trace, "CPU", \.cpu, Format.finePercent)
                chart(trace, say("Memori", "Memory"), \.memory) { Format.memory(UInt64($0)) }
                chart(trace, "Disk", \.disk, Format.rate)
                HourMarks(start: trace.start, end: trace.end).frame(height: 12).padding(.top, -8)
                Text(say("Klik grafik untuk melihat seluruh Mac pada waktu itu. Kosong berarti aplikasi ini tidak termasuk yang terbesar, atau Tirta tidak berjalan.",
                         "Click a chart to see the whole Mac at that time. Blank means this app was not among the largest, or Tirta was not running."))
                    .font(.system(size: 11)).foregroundStyle(Theme.quiet.color).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(trace == nil ? say("Membaca riwayat…", "Reading history…")
                     : Preferences.shared.keepsHistory ? say("Belum ada catatan untuk aplikasi ini. Yang dicatat hanya aplikasi terbesar di setiap waktu.", "Nothing recorded for this app yet. Only the largest apps at each moment are recorded.")
                     : say("Pencatatan riwayat sedang dimatikan di Pengaturan.", "History is turned off in Settings."))
                    .foregroundStyle(Theme.quiet.color).frame(maxWidth: .infinity, minHeight: 60)
            }
        }
        .font(.system(size: 12))
        .padding(18)
        .frame(width: Self.width + 36)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
        .task(id: app.id) {
            let archive = await HistoryStore.shared.load(), id = app.id
            trace = await Task.detached { AppTrace(archive, id: id) }.value
        }
    }

    private func chart(_ trace: AppTrace, _ title: String, _ value: KeyPath<AppTrace.Point, Double>, _ format: @escaping (Double) -> String) -> some View {
        let columns = trace.columns(Self.columns, value), peak = columns.compactMap { $0 }.max() ?? 0
        let pointed = cursor.map { columns[min(Int($0 * Double(Self.columns)), Self.columns - 1)] }
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(title).font(Lettering.title(12))
                Spacer()
                if let pointed {
                    pointed.map { Lettering.amount(format($0), 13) } ?? Text(say("tidak tercatat", "not recorded")).foregroundStyle(Theme.quiet.color)
                } else {
                    Text(say("Tertinggi", "Peak")).foregroundStyle(Theme.quiet.color)
                    Lettering.amount(format(peak), 13)
                }
            }
            .frame(height: 16)
            Canvas { context, size in
                let step = size.width / CGFloat(Self.columns)
                var water = Path()
                for (index, column) in columns.enumerated() {
                    guard let column else { continue }
                    let height = peak > 0 ? max(CGFloat(column / peak) * (size.height - 4), 1.5) : 1.5
                    water.addRect(CGRect(x: CGFloat(index) * step, y: size.height - height, width: step, height: height))
                }
                context.fill(water, with: .color(Theme.liquid.color))
            }
            .frame(height: 52)
            .background(Theme.glass.color.opacity(0.7))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.grid.color) }
            .overlay(alignment: .leading) {
                if let cursor { Rectangle().fill(Theme.ink.color.opacity(0.7)).frame(width: 1).offset(x: cursor * Self.width).allowsHitTesting(false) }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let point) = phase { cursor = min(max(point.x / Self.width, 0), 1) } else { cursor = nil }
            }
            .onTapGesture { point in onJump(trace.start + min(max(point.x / Self.width, 0), 1) * HistoryStore.span) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say("\(title), tertinggi \(format(peak)) dalam 24 jam", "\(title), peak \(format(peak)) in 24 hours"))
    }
}

/// Tanda setiap tiga jam pada jam bulat setempat; yang terlalu dekat tepi tidak ditulis.
struct HourMarks: View {
    var start: Double, end: Double

    var body: some View {
        GeometryReader { area in
            ForEach(marks(area.size.width), id: \.x) { mark in
                Text(mark.text).font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.quiet.color)
                    .fixedSize().position(x: mark.x, y: area.size.height / 2)
            }
        }
    }

    private func marks(_ width: CGFloat) -> [(x: CGFloat, text: String)] {
        let calendar = Calendar.current
        var time = calendar.dateInterval(of: .hour, for: Date(timeIntervalSince1970: start))?.end ?? .now
        var marks: [(CGFloat, String)] = []
        while time.timeIntervalSince1970 < end {
            if calendar.component(.hour, from: time) % 3 == 0 {
                let place = CGFloat((time.timeIntervalSince1970 - start) / (end - start)) * width
                if place > 18, place < width - 18 { marks.append((place, Format.clock(time.timeIntervalSince1970))) }
            }
            time += 3600
        }
        return marks
    }
}
