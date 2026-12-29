import SwiftUI

struct DashboardView: View {
    @Bindable var monitor: SystemMonitor
    @State private var hovered: String?
    /// Tangki yang daftar "Aplikasi lain"-nya sedang terbuka, dan tempat munculnya.
    @State private var opened: String?
    @State private var anchor = CGRect.zero

    var body: some View {
        let frame = monitor.frame
        let verdict = Verdict(frame)
        let apps = frame.list.apps
        let chosen = [hovered, monitor.pinned].compactMap { id in apps.first { $0.id == id } }.first
        let subject = chosen ?? verdict.suspect
        let tanks = Tank.all(frame, focus: subject?.id)

        VStack(alignment: .leading, spacing: 0) {
            header(verdict, subject, chosen: chosen != nil, frame)
            tankArea(tanks, subject?.id, frame.now).padding(.top, 18)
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
                        if monitor.pinned != nil {
                            Button("Lepas sorotan") { monitor.pinned = nil }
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

    private func tankArea(_ tanks: [Tank], _ focus: String?, _ now: Snapshot) -> some View {
        GeometryReader { area in
            let layout = TankLayout(size: area.size)
            ZStack(alignment: .topLeading) {
                TankCanvas(tanks: tanks, focus: focus, thermal: now.thermal, powerPlates: now.power.plates)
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
                        guard let layer = layout.layer(at: point, in: tanks) else { return }
                        if layer.isApp { toggle(layer.id) }
                        if layer.opens, let index = layout.frames.firstIndex(where: { $0.contains(point) }) { open(tanks[index], layout.frames[index]) }
                    }
                ForEach(Array(tanks.enumerated()), id: \.element.id) { index, tank in
                    readout(tank, now.memory, layout.plate(index))
                }
                cooling(now.thermal, layout)
                power(now.power, layout)
                ForEach([0, 50, 100], id: \.self) { mark in
                    Text("\(mark)%").font(Lettering.note(11.5)).monospacedDigit().foregroundStyle(Theme.quiet.color)
                        .frame(width: TankLayout.axis - 12, height: 14, alignment: .trailing)
                        .offset(y: layout.frames[0].maxY - layout.frames[0].height * CGFloat(mark) / 100 - 7)
                        .allowsHitTesting(false)
                }
                ForEach(Array(zip(tanks, layout.frames)).filter(\.0.hasLabels), id: \.0.id) { tank, frame in
                    TankLabels(tank: tank, frame: frame, focus: focus, onHover: { hovered = $0 },
                               onSelect: { $0 == tank.layers.first(where: \.opens)?.id ? open(tank, frame) : toggle($0) })
                        .frame(width: TankLayout.labels, height: area.size.height)
                        .offset(x: frame.maxX + 1)
                }
            }
            .popover(isPresented: Binding { opened != nil } set: { if !$0 { opened = nil } },
                     attachmentAnchor: .rect(.rect(anchor)), arrowEdge: .trailing) {
                if let tank = tanks.first(where: { $0.id == opened }), let layer = tank.layers.first(where: \.opens) {
                    OthersList(tank: tank.id, layer: layer) { id in
                        opened = nil
                        monitor.pinned = id
                    }
                }
            }
        }
    }

    private func readout(_ tank: Tank, _ memory: MemoryUsage, _ rect: CGRect) -> some View {
        let isSwap = tank.id == "Swap"
        return Plate(name: tank.id, symbol: tank.symbol,
                     amount: isSwap ? Format.memory(memory.swapUsed) : tank.level.map(Format.percent) ?? "n/a",
                     // CPU dan memori paling menonjol, GPU dan penyimpanan di bawahnya, swap sebagai pendamping memori.
                     size: isSwap ? 25 : ["CPU", "Memori"].contains(tank.id) ? 54 : 43,
                     level: tank.isIdle ? nil : tank.level, detail: tank.detail, isIdle: tank.isIdle, rect: rect)
            .help(isSwap ? "Isi memori yang dipindahkan macOS ke disk. Terisi itu wajar; yang perlu diperhatikan adalah peringatan memori di atas." : "")
    }

    /// Hanya yang benar-benar dilaporkan Mac ini yang tampil.
    @ViewBuilder private func cooling(_ thermal: ThermalState, _ layout: TankLayout) -> some View {
        if let celsius = thermal.celsius {
            Plate(name: "Suhu", symbol: "thermometer.medium", amount: "\(Int(celsius.rounded()))°", size: 43, level: celsius / 100,
                  water: thermal.label == "panas" ? Theme.inkHeat : Theme.inkWater, detail: thermal.label, rect: layout.coolingPlate(0))
                .help("Bagian chip yang paling panas, dalam derajat Celsius. Naik saat bekerja itu wajar; macOS memperlambat Mac sendiri kalau terlalu panas.")
        }
        if let fan = thermal.fastest {
            let several = thermal.fans.count > 1
            Plate(name: "Kipas", symbol: "fanblades", amount: Lettering.split(Format.speed(fan.speed)).value, size: 32,
                  level: fan.maximum > 0 ? fan.speed / fan.maximum : nil,
                  detail: fan.speed < 1 ? "diam" : several ? "rpm, \(thermal.fans.count) kipas" : "rpm", rect: layout.coolingPlate(1))
                .help(several ? "Kipas yang berputar paling cepat, dalam putaran per menit." : "Putaran kipas per menit.")
        }
    }

    @ViewBuilder private func power(_ power: PowerUsage, _ layout: TankLayout) -> some View {
        if let battery = power.battery {
            Plate(name: "Baterai", symbol: "battery.75percent", amount: Format.percent(battery.level), size: 43, level: battery.level,
                  water: battery.isLow ? Theme.inkHeat : Theme.inkWater, detail: battery.label, rect: layout.powerPlate(0))
                .help("Isi baterai. Sisa waktunya perkiraan macOS, dan berubah mengikuti pemakaian.")
        }
        if let watts = power.watts {
            Plate(name: "Daya", symbol: "bolt", amount: Format.watts(watts), size: watts >= 99.5 ? 32 : 40, level: nil,
                  detail: power.isWhole ? "seluruh Mac" : "chip saja", rect: layout.powerPlate(power.battery == nil ? 0 : 1))
                .help(power.isWhole ? "Listrik yang sedang dipakai seluruh Mac ini."
                      : "Listrik yang sedang dipakai chip. Mac ini tidak melaporkan daya layar, disk, dan komponen lainnya.")
        }
    }

    private func open(_ tank: Tank, _ frame: CGRect) {
        guard let row = TankLabels.othersRow(tank, frame) else { return }
        anchor = row
        opened = tank.id
    }

    private func toggle(_ id: String) { monitor.pinned = monitor.pinned == id ? nil : id }
}
