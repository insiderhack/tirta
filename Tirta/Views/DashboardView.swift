import SwiftUI

struct DashboardView: View {
    var monitor: SystemMonitor
    @State private var hovered: String?
    /// Tangki yang daftar "Aplikasi lain"-nya sedang terbuka, dan tempat munculnya.
    @State private var opened: Tank.Kind?
    @State private var anchor = CGRect.zero
    /// Terisi selama rincian baterai terbuka.
    @State private var health: BatteryHealth?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Muat di layar 1280 x 800 dengan Dock tampil, ukuran yang dipilih orang yang butuh tulisan lebih besar.
        GeometryReader { area in page(area.size.height) }
            .frame(minWidth: 1040, minHeight: FlowLayout.least)
            .foregroundStyle(Theme.ink.color)
            // Di baris tombol jendela, yang memang kosong.
            .overlay(alignment: .top) { Wordmark(height: 11).offset(y: -20).opacity(Splash.shared.isPlaying ? 0 : 1) }
            .background(Backdrop().ignoresSafeArea().accessibilityHidden(true))
            .background(Theme.surface.color)
            .overlay { if Splash.shared.isPlaying { SplashView().ignoresSafeArea() } }
            .background(VisibilityReader {
                monitor.setVisible($0, .dashboard)
                if !$0 { monitor.replay?.pause() }
            })
    }

    private func page(_ height: CGFloat) -> some View {
        // Selama riwayatnya belum terbaca atau masih kosong, yang tampil tetap keadaan sekarang.
        let replay = monitor.replay, past = replay?.moment
        let frame = past == nil ? monitor.frame : replay?.frame ?? monitor.frame
        let verdict = past == nil ? monitor.verdict : Verdict(frame, isPast: true)
        let chosen = [hovered, monitor.pinned].compactMap { id in frame.list.apps.first { $0.id == id } }.first
        let subject = chosen ?? verdict.suspect
        let week = WeekReport(WeekLog.shared.book, isOff: !Preferences.shared.keepsWeek)

        return VStack(alignment: .leading, spacing: 0) {
            DashboardHeader(monitor: monitor, verdict: verdict, subject: subject, chosen: chosen != nil, week: week)
            ZStack {
                if monitor.showsWeek {
                    WeekPage(week: week, monitor: monitor).padding(.top, 16).transition(.opacity)
                } else {
                    machine(frame, subject, replay, past, height).transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.38), value: monitor.showsWeek)
            CreditsLine(awake: monitor.frame.now.awake, own: monitor.frame.list.own).padding(.horizontal, 2).padding(.top, 7)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 12)
        .padding(.top, 6)
    }

    /// Keadaan Mac pada satu waktu: sekarang, atau di masa lalu.
    private func machine(_ frame: Frame, _ subject: AppUsage?, _ replay: Replay?, _ past: Moment?, _ height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let replay { Timeline(replay: replay).padding(.top, 14) }
            tankArea(Tank.all(frame, focus: subject?.id, named: replay != nil && height < FlowLayout.short ? 3 : 4), subject?.id, frame.now).padding(.top, replay == nil ? 16 : 6)
            FlowPanels(frame: frame, interval: past == nil ? monitor.interval : HistoryStore.pace, pace: past == nil ? monitor.interval : Replay.pace,
                       moment: past?.t, pin: monitor.chart, onPin: monitor.pin, onSelect: toggle)
                .frame(height: FlowLayout.height(height))
        }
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
                        .allowsHitTesting(false).accessibilityHidden(true)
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
                  water: battery.isLow ? Theme.inkHeat : Theme.inkWater, detail: battery.label, rect: layout.powerPlate(0)) { health = BatteryHealth.read() }
                .help(say("Isi baterai. Sisa waktunya perkiraan macOS, dan berubah mengikuti pemakaian. Klik untuk melihat kesehatannya.", "Battery level. The time left is macOS's estimate and changes with use. Click to see its health."))
                .popover(isPresented: Binding { health != nil } set: { if !$0 { health = nil } }, attachmentAnchor: .rect(.rect(layout.powerPlate(0))), arrowEdge: .bottom) {
                    if let health { HealthCard(health: health) }
                }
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

/// Kesehatan baterai, muncul saat papannya diklik.
struct HealthCard: View {
    var health: BatteryHealth

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(health.isHealthy ? say("Baterai masih sehat", "The battery is healthy") : say("Baterai perlu diperiksa", "The battery needs a check"))
                .font(Lettering.title(14)).padding(.bottom, 8)
            if let capacity = health.capacity { row(say("Kapasitas dibanding saat baru", "Capacity compared to new"), "\(Int((capacity * 100).rounded()))%") }
            if let cycles = health.cycles { row(say("Siklus pengisian", "Charge cycles"), "\(cycles)") }
            if !health.isHealthy {
                Text(say("Di bawah 80%, sekali isi daya terasa lebih cepat habis. Tempat servis Apple bisa mengeceknya.", "Below 80%, a charge runs out noticeably sooner. An Apple service provider can check it."))
                    .font(.system(size: Lettering.size(11.5))).foregroundStyle(Theme.quiet.color).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
        }
        .padding(16).frame(width: 280, alignment: .leading)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
    }

    private func row(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).foregroundStyle(Theme.quiet.color)
            Spacer()
            Text(value).fontWeight(.bold).monospacedDigit()
        }
        .font(.system(size: Lettering.size(12.5))).frame(height: 28)
        .overlay(alignment: .top) { Theme.grid.color.frame(height: 1) }
    }
}
