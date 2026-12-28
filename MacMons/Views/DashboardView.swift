import SwiftUI

struct DashboardView: View {
    @Bindable var monitor: SystemMonitor
    @State private var hovered: String?
    @State private var pinned: String?

    var body: some View {
        let frame = monitor.frame
        let verdict = Verdict(frame)
        let apps = frame.list.apps
        let chosen = [hovered, pinned].compactMap { id in apps.first { $0.id == id } }.first
        let subject = chosen ?? verdict.suspect
        let tanks = Tank.all(frame, focus: subject?.id)

        VStack(alignment: .leading, spacing: 0) {
            header(verdict, subject, chosen: chosen != nil, frame)
            tankArea(tanks, subject?.id, frame.now.memory).padding(.top, 22)
            Divider().overlay(Theme.grid.color).padding(.vertical, 18)
            history(frame).frame(height: 168)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 20)
        .padding(.top, 6)
        .frame(minWidth: 1040, minHeight: 790)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
        .background(VisibilityReader { monitor.setVisible($0, .dashboard) })
    }

    private func header(_ verdict: Verdict, _ subject: AppUsage?, chosen: Bool, _ frame: Frame) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Label(verdict.title, systemImage: verdict.symbol)
                    .font(.system(size: 27, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 7) {
                    if let subject {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.focus.color).frame(width: 12, height: 12)
                        Text("\(chosen ? "" : verdict.suspectLabel + ": ")\(subject.name), \(Format.percent(subject.cpu)) CPU dan \(Format.memory(subject.memory)) memori")
                            .monospacedDigit()
                        if pinned != nil {
                            Button("Lepas sorotan") { pinned = nil }
                                .buttonStyle(.plain).underline().foregroundStyle(Theme.ink.color)
                        }
                    } else {
                        Text("Sebentar, butuh dua pembacaan.")
                    }
                }
                .font(.system(size: 14)).foregroundStyle(Theme.quiet.color)
                .frame(height: 20)
            }
            Spacer(minLength: 20)
            VStack(alignment: .trailing, spacing: 6) {
                Picker("Perbarui tiap", selection: $monitor.interval) {
                    Text("1 detik").tag(1.0)
                    Text("2 detik").tag(2.0)
                    Text("5 detik").tag(5.0)
                }
                .pickerStyle(.menu).fixedSize()
                Text("MacMons: \(Format.finePercent(frame.list.own.cpu)) CPU, \(Format.memory(frame.list.own.memory))")
                    .monospacedDigit()
            }
            .font(.system(size: 11.5)).foregroundStyle(Theme.quiet.color)
        }
    }

    private func tankArea(_ tanks: [Tank], _ focus: String?, _ memory: MemoryUsage) -> some View {
        VStack(spacing: 6) {
            GeometryReader { area in
                let frames = TankLayout(size: area.size).frames
                ForEach(Array(zip(tanks, frames)), id: \.0.id) { tank, frame in
                    let isSwap = tank.id == "Swap"
                    VStack(alignment: .leading, spacing: 1) {
                        Text(tank.id).font(.system(size: 13, weight: .semibold))
                        Text(isSwap ? Format.memory(memory.swapUsed) : tank.level.map(Format.percent) ?? "n/a")
                            .font(.system(size: isSwap ? 17 : 34, weight: .semibold)).monospacedDigit()
                            .frame(height: 41, alignment: isSwap ? .bottom : .center)
                        Text(tank.detail).font(.system(size: isSwap ? 11 : 12)).monospacedDigit()
                            .foregroundStyle(Theme.quiet.color)
                            .frame(height: 15)
                    }
                    .foregroundStyle(tank.isIdle ? Theme.quiet.color : Theme.ink.color)
                    .help(isSwap ? "Isi memori yang dipindahkan macOS ke disk. Terisi itu wajar; yang perlu diperhatikan adalah peringatan memori di atas." : "")
                    .fixedSize()
                    .accessibilityElement(children: .combine)
                    .offset(x: frame.minX)
                }
            }
            .frame(height: 76)

            GeometryReader { area in
                let layout = TankLayout(size: area.size)
                ZStack(alignment: .topLeading) {
                    TankCanvas(tanks: tanks, focus: focus)
                        .frame(width: area.size.width, height: area.size.height)
                        .accessibilityHidden(true)
                    // Penangkap kursor terpisah, karena kanvas Metal bisa menelan klik.
                    Color.clear.contentShape(Rectangle())
                        .onContinuousHover { phase in
                            guard case .active(let point) = phase else { hovered = nil; return }
                            let layer = layout.layer(at: point, in: tanks)
                            hovered = layer?.isApp == true ? layer?.id : nil
                        }
                        .onTapGesture { point in
                            if let layer = layout.layer(at: point, in: tanks), layer.isApp { toggle(layer.id) }
                        }
                    ForEach([0, 50, 100], id: \.self) { mark in
                        Text("\(mark)%").font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.quiet.color)
                            .frame(width: TankLayout.axis - 12, height: 14, alignment: .trailing)
                            .offset(y: layout.frames[0].maxY - layout.frames[0].height * CGFloat(mark) / 100 - 7)
                            .allowsHitTesting(false)
                    }
                    ForEach(Array(zip(tanks, layout.frames)).filter(\.0.hasLabels), id: \.0.id) { tank, frame in
                        TankLabels(tank: tank, frame: frame, focus: focus, onHover: { hovered = $0 }, onSelect: toggle)
                    }
                }
            }
            Text("Pipa atas mengalir saat pemakaian naik, pipa bawah membuangnya saat turun. Lapisan bergelembung sedang bekerja; klik untuk menyorot aplikasinya.")
                .font(.system(size: 11.5)).foregroundStyle(Theme.quiet.color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, TankLayout.axis)
        }
    }

    private func history(_ frame: Frame) -> some View {
        HStack(alignment: .top, spacing: 34) {
            HistoryChart(title: "Riwayat CPU", series: [.init(name: "Sekarang", values: frame.cpu, color: Theme.liquid.color)],
                         maximum: 1, interval: monitor.interval, format: Format.percent)
                .frame(width: 210)
            FlowPanels(frame: frame, interval: monitor.interval)
        }
    }

    private func toggle(_ id: String) { pinned = pinned == id ? nil : id }
}
