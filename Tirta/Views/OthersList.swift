import SwiftUI

/// Isi "Aplikasi lain" di satu tangki. Klik satu baris untuk menyorot aplikasinya di semua tangki.
struct OthersList: View {
    /// "CPU" atau "Memori"; menentukan angka mana yang diutamakan.
    var tank: String
    var layer: TankLayer
    var onSelect: (String) -> Void
    /// Urutan ditahan selama kursor ada di daftar, supaya baris tidak pindah saat mau diklik.
    @State private var held: [String]?

    var body: some View {
        let apps = ordered
        let isCPU = tank == "CPU"
        let most = apps.map { value($0, isCPU) }.max() ?? 0
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Aplikasi lain").font(Lettering.title(14))
                    Spacer()
                    Lettering.amount(layer.amount, 16)
                }
                Text("\(apps.count) aplikasi dan proses. Klik satu untuk menyorotnya.")
                    .font(.system(size: 11)).foregroundStyle(Theme.quiet.color)
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
            Divider()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(apps) { app in
                        OthersRow(app: app, isCPU: isCPU, share: most > 0 ? value(app, isCPU) / most : 0) { onSelect(app.id) }
                    }
                }
                .padding(.vertical, 6).padding(.horizontal, 8)
            }
            .onHover { held = $0 ? layer.members.map(\.id) : nil }
        }
        .frame(width: 330, height: min(CGFloat(apps.count) * OthersRow.height + 82, 420))
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
    }

    private var ordered: [AppUsage] {
        guard let held else { return layer.members }
        let rank = Dictionary(held.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        return layer.members.enumerated().sorted {
            (rank[$0.element.id] ?? held.count + $0.offset) < (rank[$1.element.id] ?? held.count + $1.offset)
        }.map(\.element)
    }
    private func value(_ app: AppUsage, _ isCPU: Bool) -> Double { isCPU ? app.cpu : Double(app.memory) }
}

private struct OthersRow: View {
    static let height: CGFloat = 38
    var app: AppUsage
    var isCPU: Bool
    /// Dibanding yang terbesar di daftar, 0...1.
    var share: Double
    var onSelect: () -> Void
    @State private var pointed = false

    var body: some View {
        // Isinya kecil-kecil, jadi CPU ditulis dengan satu desimal supaya bisa dibandingkan.
        let cpu = Format.finePercent(app.cpu), memory = Format.memory(app.memory)
        Button(action: onSelect) {
            HStack(spacing: 9) {
                Group {
                    if let path = app.path { Image(nsImage: AppIcons.icon(path)).resizable() } else { Image(systemName: "gearshape") }
                }
                .frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.name).font(.system(size: 12.5, weight: .medium)).lineLimit(1).truncationMode(.middle)
                    Text("\(app.processes) proses, \(isCPU ? memory + " memori" : cpu + " CPU")")
                        .font(.system(size: 10.5)).monospacedDigit().foregroundStyle(Theme.quiet.color).lineLimit(1)
                }
                Spacer(minLength: 6)
                Lettering.amount(isCPU ? cpu : memory, 13.5).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, 8)
            .frame(height: Self.height)
            // Air di belakang baris: makin lebar, makin besar pemakaiannya.
            .background(alignment: .leading) {
                GeometryReader { area in
                    RoundedRectangle(cornerRadius: 7).fill(Theme.liquid.color.opacity(0.22)).frame(width: area.size.width * share)
                }
                .padding(.vertical, 2)
            }
            .background { RoundedRectangle(cornerRadius: 7).fill(Theme.focus.color.opacity(pointed ? 0.18 : 0)).padding(.vertical, 2) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { pointed = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(app.name), \(cpu) CPU, \(memory) memori")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onSelect() }
    }
}
