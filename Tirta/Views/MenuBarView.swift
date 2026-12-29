import SwiftUI

struct MenuBarView: View {
    var monitor: SystemMonitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let frame = monitor.frame
        let now = frame.now
        let verdict = Verdict(frame)
        VStack(alignment: .leading, spacing: 16) {
            Label(verdict.title, systemImage: verdict.symbol)
                .font(Lettering.title(14))
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 11) {
                bar("CPU", now.cpu.total)
                bar("Memori", now.memory.fraction)
                if now.memory.swapUsed > 0 {
                    row("Swap", Format.memory(now.memory.swapUsed))
                }
                if let gpu = now.gpu { bar("GPU", gpu) }
                bar("Penyimpanan", now.storage.fraction)
                if let battery = now.power.battery { bar("Baterai, " + battery.label, battery.level) }
                if let watts = now.power.watts { row(now.power.isWhole ? "Daya" : "Daya chip", Format.watts(watts)) }
                if let celsius = now.thermal.celsius { row("Suhu", Format.celsius(celsius)) }
                if let fan = now.thermal.fastest { row("Kipas", Format.speed(fan.speed)) }
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("Paling banyak bekerja").font(.system(size: 11.5)).foregroundStyle(Theme.quiet.color)
                ForEach(frame.list.apps.sorted { $0.trend > $1.trend }.prefix(3)) { app in
                    HStack(spacing: 8) {
                        if let path = app.path {
                            Image(nsImage: AppIcons.icon(path)).resizable().frame(width: 18, height: 18)
                        } else {
                            Image(systemName: "gearshape").frame(width: 18, height: 18)
                        }
                        Text(app.name).lineLimit(1)
                        Spacer()
                        Lettering.amount(Format.percent(app.cpu), 14)
                    }
                }
            }
            HStack {
                Button("Buka dashboard") {
                    openWindow(id: "dashboard")
                    NSApp.activate(ignoringOtherApps: true)
                }
                Spacer()
                Button("Keluar") { NSApp.terminate(nil) }
            }
            HStack {
                CreditLink("Tirta " + AppInfo.version, AppInfo.releases, help: "Lihat semua versi di GitHub")
                Spacer()
                CreditLink("GitHub @" + AppInfo.account, AppInfo.profile, help: "Buka profil GitHub")
            }
            .font(.system(size: 11))
        }
        .font(.system(size: 13))
        .padding(18)
        .frame(width: 300)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
        .background(VisibilityReader { monitor.setVisible($0, .menu) })
    }

    private func row(_ label: String, _ amount: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            Lettering.amount(amount, 14)
        }
        .accessibilityElement(children: .combine)
    }

    private func bar(_ label: String, _ value: Double) -> some View {
        VStack(spacing: 5) {
            HStack {
                Text(label)
                Spacer()
                Lettering.amount(Format.percent(value), 14)
            }
            GeometryReader { area in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.glass.color)
                    Capsule().fill(Theme.liquid.color).frame(width: max(area.size.width * min(value, 1), 6))
                        .animation(reduceMotion ? nil : .smooth(duration: 0.6), value: value)
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}
