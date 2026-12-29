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
            tankArea(tanks, subject?.id, frame.now.memory).padding(.top, 18)
            FlowPanels(frame: frame, interval: monitor.interval).frame(height: 224)
            CreditsLine().padding(.horizontal, 2).padding(.top, 7)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .padding(.top, 6)
        .frame(minWidth: 1040, minHeight: 800)
        .foregroundStyle(Theme.ink.color)
        .background(Backdrop().ignoresSafeArea().accessibilityHidden(true))
        .background(Theme.surface.color)
        .background(VisibilityReader { monitor.setVisible($0, .dashboard) })
    }

    private func header(_ verdict: Verdict, _ subject: AppUsage?, chosen: Bool, _ frame: Frame) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Label { headline(verdict.title) } icon: { Image(systemName: verdict.symbol).font(.system(size: 25, weight: .bold)) }
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.25), value: verdict.title)
                HStack(spacing: 7) {
                    if let subject {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.focus.color).frame(width: 12, height: 12)
                        (Text(chosen ? "" : verdict.suspectLabel + "  ")
                            + Text(subject.name).fontWeight(.bold).foregroundStyle(Theme.ink.color) + Text("   ")
                            + Lettering.amount(Format.percent(subject.cpu), 14) + Text(" CPU   ")
                            + Lettering.amount(Format.memory(subject.memory), 14) + Text(" memori"))
                            .lineLimit(1)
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
                Text("Tirta: \(Format.finePercent(frame.list.own.cpu)) CPU, \(Format.memory(frame.list.own.memory))")
                    .monospacedDigit()
            }
            .font(.system(size: 11.5)).foregroundStyle(Theme.quiet.color)
        }
    }

    /// Kesimpulannya lebar dan tegas, penyebabnya menyusul lebih ringan di baris yang sama.
    private func headline(_ title: String) -> Text {
        let parts = title.split(separator: ",", maxSplits: 1).map(String.init)
        return Text(parts[0]).font(Lettering.title(26, .heavy)).tracking(-0.4)
            + Text(parts.count > 1 ? "  " + parts[1].trimmingCharacters(in: .whitespaces) : "")
                .font(.system(size: 22, weight: .regular)).foregroundStyle(Theme.quiet.color)
    }

    private func tankArea(_ tanks: [Tank], _ focus: String?, _ memory: MemoryUsage) -> some View {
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
                ForEach(Array(tanks.enumerated()), id: \.element.id) { index, tank in
                    readout(tank, memory, layout.plate(index))
                }
                ForEach([0, 50, 100], id: \.self) { mark in
                    Text("\(mark)%").font(Lettering.note(11.5)).monospacedDigit().foregroundStyle(Theme.quiet.color)
                        .frame(width: TankLayout.axis - 12, height: 14, alignment: .trailing)
                        .offset(y: layout.frames[0].maxY - layout.frames[0].height * CGFloat(mark) / 100 - 7)
                        .allowsHitTesting(false)
                }
                ForEach(Array(zip(tanks, layout.frames)).filter(\.0.hasLabels), id: \.0.id) { tank, frame in
                    TankLabels(tank: tank, frame: frame, focus: focus, onHover: { hovered = $0 }, onSelect: toggle)
                        .frame(width: TankLayout.labels, height: area.size.height)
                        .offset(x: frame.maxX + 1)
                }
            }
        }
    }

    /// Isi papan angka: nama, nilai besar dengan satuan kecil, lalu keterangan. Kacanya digambar kanvas tangki.
    private func readout(_ tank: Tank, _ memory: MemoryUsage, _ plate: CGRect) -> some View {
        let isSwap = tank.id == "Swap"
        // CPU dan memori paling menonjol, GPU dan penyimpanan di bawahnya, swap sebagai pendamping memori.
        let size: CGFloat = isSwap ? 25 : ["CPU", "Memori"].contains(tank.id) ? 54 : 43
        let (value, unit) = Lettering.split(isSwap ? Format.memory(memory.swapUsed) : tank.level.map(Format.percent) ?? "n/a")
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                // Di jendela kecil, papan yang sempit mengutamakan namanya.
                if plate.width > 110 {
                    Image(systemName: tank.symbol).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.quiet.color)
                }
                Text(tank.id).font(plate.width > 110 ? Lettering.title(12) : .system(size: 11.5, weight: .bold))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(tank.isIdle ? Theme.quiet.color : Theme.ink.color)
            .frame(height: 13)
            // Persen menggantung di atas seperti pangkat; satuan lain duduk di garis dasar.
            HStack(alignment: unit == "%" ? .top : .bottom, spacing: unit == "%" ? 3 : 4) {
                FadingText(text: value, font: Lettering.numeral(size, .heavy), color: tank.isIdle ? Theme.quiet : Theme.ink,
                           level: tank.isIdle ? nil : tank.level)
                FadingText(text: unit, font: Lettering.numeral(size * (isSwap ? 0.5 : 0.44), .bold), color: Theme.quiet)
            }
            .fixedSize()
            .frame(height: 38, alignment: .bottomLeading)
            Text(tank.detail).font(Lettering.note(11.5)).monospacedDigit()
                .foregroundStyle(Theme.quiet.color)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(height: 13)
        }
        .padding(.horizontal, plate.width > 110 ? 11 : 8)
        .frame(width: plate.width, height: plate.height, alignment: .leading)
        .contentShape(Rectangle())
        .help(isSwap ? "Isi memori yang dipindahkan macOS ke disk. Terisi itu wajar; yang perlu diperhatikan adalah peringatan memori di atas." : "")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(tank.id) \(value) \(unit), \(tank.detail)")
        .offset(x: plate.minX, y: plate.minY)
    }

    private func toggle(_ id: String) { pinned = pinned == id ? nil : id }
}
