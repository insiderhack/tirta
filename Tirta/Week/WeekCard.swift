import SwiftUI
import UniformTypeIdentifiers

/// Tujuh tangki kecil yang diam. Dipakai di panel menu bar dan di kartu gambar.
struct WeekStrip: View {
    var week: WeekReport
    var height: CGFloat = 52
    var quiet = Theme.quiet.color

    var body: some View {
        let scale = week.scale
        HStack(spacing: 7) {
            ForEach(week.tanks) { tank in
                VStack(spacing: 4) {
                    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                    if let record = tank.record {
                        let all = record.total > 0 ? max(record.total / scale, 0.04) : 0, hot = record.total > 0 ? record.share(of: week.top?.id) / record.total : 0
                        ZStack(alignment: .bottom) {
                            Theme.glass.color.opacity(0.5)
                            Theme.focus.color.frame(height: height * all)
                            Theme.liquid.color.frame(height: height * all * (1 - hot))
                            LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0), .white.opacity(0.1)], startPoint: .leading, endPoint: .trailing)
                        }
                        .frame(height: height).clipShape(shape).overlay { shape.strokeBorder(Theme.grid.color) }
                    } else {
                        shape.strokeBorder(quiet.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: height)
                    }
                    Text(Format.weekday(tank.date, short: true)).font(.system(size: 10.5, weight: tank.isToday ? .bold : .medium))
                        .foregroundStyle(tank.isToday ? Theme.ink.color : quiet).lineLimit(1).minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// Kartu di panel menu bar; diklik untuk membuka halaman Minggu ini. Tingginya tetap, jadi panel tidak meloncat.
struct WeekRow: View {
    var week: WeekReport
    var onSelect: () -> Void
    @State private var pointed = false

    var body: some View {
        let today = week.tanks[6].busy
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(today < 60 ? say("Hari ini santai", "Relaxed today") : say("Hari ini sibuk \(Format.lasting(today))", "Busy for \(Format.lasting(today)) today")).font(Lettering.title(12))
                        Text(note).font(.system(size: 11)).foregroundStyle(Theme.quietOnFrost.color)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.quietOnFrost.color)
                }
                WeekStrip(week: week, height: 40, quiet: Theme.quietOnFrost.color)
            }
            .padding(10)
            .background(Theme.glass.color.opacity(pointed ? 0.8 : 0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.grid.color.opacity(0.8)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { pointed = $0 }
        .help(say("Buka Minggu ini", "Open This week"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((today < 60 ? say("Hari ini santai", "Relaxed today") : say("Hari ini sibuk \(Format.lasting(today))", "Busy for \(Format.lasting(today)) today")) + ", " + note)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onSelect)
    }

    private var note: String {
        guard week.isFull else { return say("Tangki lainnya terisi mulai besok", "The other tanks start filling tomorrow") }
        return say("Minggu ini \(Format.lasting(week.total, short: true))", "This week \(Format.lasting(week.total, short: true))") + (week.top.map { say(", terutama \($0.name)", ", mostly \($0.name)") } ?? "")
    }
}

/// Isi gambar yang disimpan. Hanya digambar saat diminta.
struct WeekCard: View {
    static let width: CGFloat = 420
    var week: WeekReport
    var hidesApps: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Wordmark(height: 17).padding(.bottom, 20)
            Text(week.title.split(separator: ",")[0]).font(Lettering.title(21, .heavy))
            Text(say("Sibuk ", "Busy for ") + Format.lasting(week.total) + (hidesApps ? "" : week.top.map { say(", terutama karena \($0.name)", ", mostly because of \($0.name)") } ?? ""))
                .font(.system(size: 13.5)).foregroundStyle(Theme.quiet.color).padding(.top, 3).lineLimit(1).minimumScaleFactor(0.7)
            WeekStrip(week: week, height: 84).padding(.top, 20)
        }
        .padding(26)
        .frame(width: Self.width, alignment: .leading)
        .foregroundStyle(Theme.ink.color)
        .background(LinearGradient(colors: [Theme.current.color, Theme.surface.color], startPoint: .topLeading, endPoint: .center))
    }
}

/// Pratinjau kartu dan tombol simpannya.
struct WeekCardSheet: View {
    var week: WeekReport
    @State private var hidesApps = false
    @State private var isFailed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            WeekCard(week: week, hidesApps: hidesApps)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.grid.color) }
            Toggle(say("Sembunyikan nama aplikasi", "Hide app names"), isOn: $hidesApps).disabled(week.top == nil)
            if isFailed { Text(say("Gambarnya tidak bisa disimpan di sana. Pilih folder lain.", "The image could not be saved there. Choose another folder.")).font(.system(size: 12)).foregroundStyle(Theme.inkHeat.color) }
            HStack {
                Spacer()
                Button(say("Batal", "Cancel"), role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(say("Simpan gambar…", "Save image…")) { save() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .background(Theme.surface.color)
    }

    /// Dibuat tiga kali ukuran aslinya supaya tetap tajam saat dibagikan.
    @MainActor static func image(_ week: WeekReport, hidesApps: Bool, _ scheme: ColorScheme) -> Data? {
        let renderer = ImageRenderer(content: WeekCard(week: week, hidesApps: hidesApps).environment(\.colorScheme, scheme))
        renderer.scale = 3
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = say("Minggu ini di Tirta", "This week in Tirta") + ".png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            guard let data = Self.image(week, hidesApps: hidesApps, scheme) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url)
            dismiss()
        } catch { isFailed = true }
    }
}
