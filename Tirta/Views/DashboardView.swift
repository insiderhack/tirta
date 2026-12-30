import SwiftUI

struct DashboardView: View {
    @Bindable var monitor: SystemMonitor
    @Environment(\.openSettings) private var openSettings
    @State private var hovered: String?
    /// Tangki yang daftar "Aplikasi lain"-nya sedang terbuka, dan tempat munculnya.
    @State private var opened: Tank.Kind?
    @State private var anchor = CGRect.zero

    var body: some View {
        // Selama riwayatnya belum terbaca atau masih kosong, yang tampil tetap keadaan sekarang.
        let replay = monitor.replay, past = replay?.moment
        let frame = past == nil ? monitor.frame : replay?.frame ?? monitor.frame
        let verdict = Verdict(frame)
        let apps = frame.list.apps
        let chosen = [hovered, monitor.pinned].compactMap { id in apps.first { $0.id == id } }.first
        let subject = chosen ?? verdict.suspect
        let tanks = Tank.all(frame, focus: subject?.id)

        VStack(alignment: .leading, spacing: 0) {
            header(verdict, subject, chosen: chosen != nil, frame)
            if let replay {
                Timeline(replay: replay) { monitor.replay = nil }.padding(.top, 14)
            }
            tankArea(tanks, subject?.id, frame.now).padding(.top, replay == nil ? 18 : 6)
            FlowPanels(frame: frame, interval: past == nil ? monitor.interval : HistoryStore.pace, pace: past == nil ? monitor.interval : Replay.pace,
                       moment: past?.t, onSelect: toggle)
                .frame(height: 224)
            CreditsLine().padding(.horizontal, 2).padding(.top, 7)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .padding(.top, 6)
        .frame(minWidth: 1040, minHeight: 800)
        .foregroundStyle(Theme.ink.color)
        // Di baris tombol jendela, yang memang kosong.
        .overlay(alignment: .top) { Wordmark(height: 11).offset(y: -20) }
        .background(Backdrop().ignoresSafeArea().accessibilityHidden(true))
        .background(Theme.surface.color)
        .background(VisibilityReader { 
            monitor.setVisible($0, .dashboard)
            if !$0 { monitor.replay?.pause() }
        })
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
                            + Lettering.amount(Format.memory(subject.memory), 14) + Text(say(" memori", " memory")))
                            .lineLimit(1)
                        if monitor.pinned != nil {
                            Group {
                                Button(say("Lepas sorotan", "Clear highlight")) { monitor.pinned = nil }
                                if subject.id == monitor.pinned {
                                    Button(say("Riwayat 24 jam", "24-hour history")) { monitor.showDetail(subject) }.padding(.leading, 8)
                                }
                                if subject.id == monitor.pinned, AppCloser.canClose(subject.path) {
                                    Button(say("Tutup aplikasi…", "Quit app…")) { AppCloser.confirm(subject.name, subject.path) }.padding(.leading, 8)
                                }
                            }
                            .buttonStyle(.plain).underline().foregroundStyle(Theme.ink.color)
                        }
                    } else {
                        Text(say("Sebentar, butuh dua pembacaan.", "One moment, two readings are needed."))
                    }
                }
                .font(.system(size: 14)).foregroundStyle(Theme.quiet.color)
                .frame(height: 20)
                .popover(item: $monitor.detail, arrowEdge: .bottom) { app in
                    AppDetail(app: app) { time in
                        monitor.detail = nil
                        if let replay = monitor.replay { replay.select(time) } else { monitor.replay = Replay(at: time) }
                    }
                }
            }
            Spacer(minLength: 20)
            VStack(alignment: .trailing, spacing: 6) {
                if let replay = monitor.replay {
                    if let moment = replay.moment {
                        Text(Format.moment(moment.t)).font(Lettering.title(19, .heavy)).monospacedDigit().foregroundStyle(Theme.ink.color)
                        Text(say("Rata-rata 10 detik", "10-second average"))
                    }
                } else {
                    HStack(spacing: 8) {
                        Picker(say("Perbarui tiap", "Update every"), selection: $monitor.interval) {
                            Text(say("1 detik", "1 second")).tag(1.0)
                            Text(say("2 detik", "2 seconds")).tag(2.0)
                            Text(say("5 detik", "5 seconds")).tag(5.0)
                        }
                        .pickerStyle(.menu).fixedSize()
                        Button { monitor.replay = Replay() } label: { Label(say("Putar ulang", "Replay"), systemImage: "clock.arrow.circlepath") }
                            .help(say("Lihat keadaan Mac ini dalam 24 jam terakhir.", "See how this Mac was doing over the last 24 hours."))
                        Button { openSettings() } label: { Image(systemName: "gearshape") }
                            .help(say("Pengaturan", "Settings")).accessibilityLabel(say("Pengaturan", "Settings"))
                    }
                    HStack(spacing: 14) {
                        awake(frame.now.awake)
                        Text("Tirta: \(Format.finePercent(frame.list.own.cpu)) CPU, \(Format.memory(frame.list.own.memory))")
                            .monospacedDigit()
                    }
                    .lineLimit(1).fixedSize()
                }
            }
            .font(.system(size: 11.5)).foregroundStyle(Theme.quiet.color)
        }
    }

    /// Aplikasi yang menahan Mac tetap menyala; rinciannya muncul saat ditunjuk.
    @ViewBuilder private func awake(_ keepers: [AwakeKeeper]) -> some View {
        if let first = keepers.first {
            let others = keepers.count > 1 ? " +\(keepers.count - 1)" : ""
            let name = first.name.count > 18 ? first.name.prefix(17) + "…" : first.name
            Label(say("Ditahan menyala oleh \(name)\(others)", "Kept awake by \(name)\(others)"), systemImage: "cup.and.saucer")
                .help(say("Aplikasi ini meminta Mac supaya tidak tidur:\n", "These apps asked the Mac not to sleep:\n") + keepers.map { keeper in
                    let since = Format.clock(keeper.since.timeIntervalSince1970)
                    return keeper.name + say(", sejak \(since)", ", since \(since)") + (keeper.holdsDisplay ? say(", layar juga", ", display too") : "")
                }.joined(separator: "\n"))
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
                               onSelect: { $0 == tank.layers.first(where: \.opens)?.id ? open(tank, frame) : toggle($0) },
                               onDetail: monitor.showDetail)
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
                    } onDetail: { app in
                        opened = nil
                        monitor.showDetail(app)
                    }
                }
            }
        }
    }

    private func readout(_ tank: Tank, _ memory: MemoryUsage, _ rect: CGRect) -> some View {
        let isSwap = tank.id == .swap
        return Plate(name: tank.name, symbol: tank.symbol,
                     amount: isSwap ? Format.memory(memory.swapUsed) : tank.level.map(Format.percent) ?? "n/a",
                     // CPU dan memori paling menonjol, GPU dan penyimpanan di bawahnya, swap sebagai pendamping memori.
                     size: isSwap ? 25 : [.cpu, .memory].contains(tank.id) ? 54 : 43,
                     level: tank.isIdle ? nil : tank.level, detail: tank.detail, isIdle: tank.isIdle, rect: rect)
            .help(isSwap ? say("Isi memori yang dipindahkan macOS ke disk. Terisi itu wajar; yang perlu diperhatikan adalah peringatan memori di atas.", "Memory that macOS moved to disk. Some is normal; the memory warning at the top is what matters.") : "")
    }

    /// Hanya yang benar-benar dilaporkan Mac ini yang tampil.
    @ViewBuilder private func cooling(_ thermal: ThermalState, _ layout: TankLayout) -> some View {
        if let celsius = thermal.celsius {
            Plate(name: say("Suhu", "Temp"), symbol: "thermometer.medium", amount: "\(Int(celsius.rounded()))°", size: 43, level: celsius / 100,
                  water: thermal.isHot ? Theme.inkHeat : Theme.inkWater, detail: thermal.label, rect: layout.coolingPlate(0))
                .help(say("Bagian chip yang paling panas, dalam derajat Celsius. Naik saat bekerja itu wajar; macOS memperlambat Mac sendiri kalau terlalu panas.", "The hottest part of the chip, in degrees Celsius. Rising under load is normal; macOS slows the Mac down by itself if it gets too hot."))
        }
        if let fan = thermal.fastest {
            let several = thermal.fans.count > 1
            Plate(name: say("Kipas", "Fan"), symbol: "fanblades", amount: Lettering.split(Format.speed(fan.speed)).value, size: 32,
                  level: fan.maximum > 0 ? fan.speed / fan.maximum : nil,
                  detail: fan.speed < 1 ? say("diam", "stopped") : several ? say("rpm, \(thermal.fans.count) kipas", "rpm, \(thermal.fans.count) fans") : "rpm", rect: layout.coolingPlate(1))
                .help(several ? say("Kipas yang berputar paling cepat, dalam putaran per menit.", "The fastest fan, in revolutions per minute.") : say("Putaran kipas per menit.", "Fan revolutions per minute."))
        }
    }

    @ViewBuilder private func power(_ power: PowerUsage, _ layout: TankLayout) -> some View {
        if let battery = power.battery {
            Plate(name: say("Baterai", "Battery"), symbol: "battery.75percent", amount: Format.percent(battery.level), size: 43, level: battery.level,
                  water: battery.isLow ? Theme.inkHeat : Theme.inkWater, detail: battery.label, rect: layout.powerPlate(0))
                .help(say("Isi baterai. Sisa waktunya perkiraan macOS, dan berubah mengikuti pemakaian.", "Battery level. The time left is macOS's estimate and changes with use."))
        }
        if let watts = power.watts {
            Plate(name: say("Daya", "Power"), symbol: "bolt", amount: Format.watts(watts), size: watts >= 99.5 ? 32 : 40, level: nil,
                  detail: power.isWhole ? say("seluruh Mac", "whole Mac") : say("chip saja", "chip only"), rect: layout.powerPlate(power.battery == nil ? 0 : 1))
                .help(power.isWhole ? say("Listrik yang sedang dipakai seluruh Mac ini.", "Electricity this whole Mac is using right now.")
                      : say("Listrik yang sedang dipakai chip. Mac ini tidak melaporkan daya layar, disk, dan komponen lainnya.", "Electricity the chip is using right now. This Mac does not report power for the display, disk and other parts."))
        }
    }

    private func open(_ tank: Tank, _ frame: CGRect) {
        guard let row = TankLabels.othersRow(tank, frame) else { return }
        anchor = row
        opened = tank.id
    }

    private func toggle(_ id: String) { monitor.pinned = monitor.pinned == id ? nil : id }
}
