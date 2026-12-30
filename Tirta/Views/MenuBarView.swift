import SwiftUI

/// Dashboard mini di menu bar: tangki, sensor, aliran data, lalu aplikasi teratas.
struct MenuBarView: View {
    var monitor: SystemMonitor
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let frame = monitor.frame
        let now = frame.now
        let verdict = Verdict(frame)
        let suspect = verdict.suspect
        VStack(alignment: .leading, spacing: 14) {
            header(verdict).frostHalo()
            HStack(spacing: 12) {
                tank("CPU", now.cpu.total, hot: suspect?.cpu ?? 0)
                tank(say("Memori", "Memory"), now.memory.fraction, hot: Double(suspect?.memory ?? 0) / Double(max(now.memory.total, 1)))
                if let gpu = now.gpu { tank("GPU", gpu) }
                tank(say("Penyimpanan", "Storage"), now.storage.fraction)
            }
            sensors(now)
            HStack(alignment: .top, spacing: 20) {
                flow(say("Jaringan", "Network"), say("Unduh", "Down"), now.network.incoming, say("Unggah", "Up"), now.network.outgoing)
                flow("Disk", say("Baca", "Read"), now.disk.incoming, say("Tulis", "Write"), now.disk.outgoing)
            }
            .frostHalo()
            apps(frame.list.apps, suspect?.id).frostHalo()
            if Preferences.shared.keepsHistory { TodayRow(today: monitor.today, onSelect: showToday) }
            footer
        }
        .font(.system(size: 12))
        .padding(16)
        .frame(width: 320)
        .foregroundStyle(Theme.ink.color)
        .background(FrostedGlass())
        .background(VisibilityReader { monitor.setVisible($0, .menu) })
    }

    /// Selalu dua baris, supaya panel tidak berubah tinggi saat kesimpulannya berganti.
    private func header(_ verdict: Verdict) -> some View {
        let parts = verdict.title.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        return HStack(spacing: 10) {
            Image(systemName: verdict.symbol).font(.system(size: 20, weight: .bold)).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(parts[0]).font(Lettering.title(15, .heavy)).lineLimit(1).minimumScaleFactor(0.7)
                Text(parts.count > 1 ? parts[1] : verdict.suspect.map { "\(verdict.suspectLabel): \($0.name)" } ?? " ")
                    .foregroundStyle(Theme.quietOnFrost.color).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func tank(_ name: String, _ level: Double, hot: Double = 0) -> some View {
        let (value, unit) = Lettering.split(Format.percent(level))
        return VStack(spacing: 5) {
            MiniTank(level: level, hot: hot).frame(height: 74)
            HStack(alignment: .top, spacing: 2) {
                FadingText(text: value, font: Lettering.numeral(27, .heavy), color: Theme.ink, level: level)
                FadingText(text: unit, font: Lettering.numeral(13, .bold), color: Theme.quietOnFrost)
            }
            .fixedSize().frame(height: 24).frostHalo()
            Text(name).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).frame(height: 14).frostHalo()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(Format.percent(level))")
    }

    /// Hanya sensor yang dilaporkan Mac ini.
    @ViewBuilder private func sensors(_ now: Snapshot) -> some View {
        let items: [(name: String, amount: String, hot: Bool)] = [
            now.power.battery.map { ($0.isPlugged || $0.minutesLeft == nil ? say("Baterai", "Battery") : $0.label, Format.percent($0.level), $0.isLow) },
            now.power.watts.map { (now.power.isWhole ? say("Daya", "Power") : say("Daya chip", "Chip power"), Format.watts($0), false) },
            now.thermal.celsius.map { (say("Suhu", "Temp"), Format.celsius($0), now.thermal.isHot) },
            now.thermal.fastest.map { (say("Kipas", "Fan"), Format.speed($0.speed), false) },
            now.memory.swapUsed > 0 ? ("Swap", Format.memory(now.memory.swapUsed), false) : nil
        ].compactMap { $0 }
        if !items.isEmpty {
            HStack(spacing: 0) {
                ForEach(items, id: \.name) { item in
                    VStack(spacing: 2) {
                        Lettering.amount(item.amount, 14, ink: item.hot ? Theme.inkHeat.color : Theme.ink.color, quiet: Theme.quietOnFrost.color)
                        Text(item.name).font(Lettering.note(11)).foregroundStyle(Theme.quietOnFrost.color)
                    }
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 4)
            .background(Theme.glass.color.opacity(0.45), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.grid.color.opacity(0.8)) }
        }
    }

    private func flow(_ title: String, _ first: String, _ incoming: Double, _ second: String, _ outgoing: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Lettering.title(11.5))
            ForEach([(first, incoming, Theme.liquid), (second, outgoing, Theme.second)], id: \.0) { name, rate, tint in
                HStack(spacing: 5) {
                    Capsule().fill(tint.color).frame(width: 4, height: 10)
                    Text(name).foregroundStyle(Theme.quietOnFrost.color)
                    Spacer(minLength: 2)
                    Lettering.amount(Format.rate(rate), 12, quiet: Theme.quietOnFrost.color)
                }
                .font(.system(size: 11)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func apps(_ all: [AppUsage], _ suspect: String?) -> some View {
        let top = all.sorted { $0.cpu > $1.cpu }.prefix(4)
        let most = max(top.map(\.cpu).max() ?? 0, 0.0001)
        return VStack(alignment: .leading, spacing: 3) {
            Text(say("Paling banyak bekerja", "Working hardest")).font(Lettering.title(11.5)).padding(.bottom, 2)
            VStack(spacing: 3) {
                ForEach(top) { app in
                    MiniAppRow(app: app, share: app.cpu / most, isSuspect: app.id == suspect) {
                        monitor.pinned = app.id
                        showDashboard()
                    } onDetail: {
                        showDashboard()
                        monitor.showDetail(app)
                    }
                }
            }
            // Tempatnya sudah disiapkan sejak awal, jadi panel tidak meloncat saat daftarnya terisi.
            .frame(height: 4 * MiniAppRow.height + 3 * 3, alignment: .top)
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Button { showDashboard() } label: { Text(say("Buka dashboard", "Open dashboard")).fontWeight(.semibold).frame(maxWidth: .infinity) }
                Button {
                    NSApp.activate(ignoringOtherApps: true)
                    openSettings()
                } label: { Image(systemName: "gearshape") }
                    .help(say("Pengaturan", "Settings")).accessibilityLabel(say("Pengaturan", "Settings"))
                Button(say("Keluar", "Quit")) { NSApp.terminate(nil) }
            }
            .buttonStyle(GlassButton())
            HStack {
                Wordmark(height: 9)
                CreditLink(AppInfo.version, AppInfo.releases, help: say("Lihat semua versi di GitHub", "See all versions on GitHub"), tone: Theme.quietOnFrost.color)
                Spacer()
                if Updates.shared.newer != nil { UpdateLink() } else {
                    CreditLink("GitHub @" + AppInfo.account, AppInfo.profile, help: say("Buka profil GitHub", "Open GitHub profile"), tone: Theme.quietOnFrost.color)
                }
            }
            .font(.system(size: 11)).frame(height: 18)
            .frostHalo()
        }
    }

    private func showToday() {
        showDashboard()
        monitor.replay = Replay(at: monitor.today?.highlight)
    }

    private func showDashboard() {
        // Panel ini selalu tentang sekarang.
        monitor.replay = nil
        openWindow(id: "dashboard")
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Ringkasan hari ini; diklik untuk membuka putar ulang di kejadian terpentingnya. Tingginya tetap, jadi panel tidak meloncat.
private struct TodayRow: View {
    var today: DaySummary?
    var onSelect: () -> Void
    @State private var pointed = false

    var body: some View {
        let parts = today?.text.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) } ?? []
        Button(action: onSelect) {
            HStack(spacing: 9) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 12, weight: .semibold))
                VStack(alignment: .leading, spacing: 1) {
                    Text(say("Hari ini ", "Today: ") + (parts.first ?? "…")).fontWeight(.bold)
                    // Penyebabnya di baris sendiri, supaya nama aplikasi yang panjang tetap muat.
                    Text(parts.count > 1 ? parts[1].prefix(1).uppercased() + parts[1].dropFirst() : say("Klik untuk memutar ulang", "Click to replay"))
                        .font(.system(size: 11)).foregroundStyle(Theme.quietOnFrost.color)
                }
                .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.quietOnFrost.color)
            }
            .padding(.horizontal, 10).frame(height: 40)
            .background(Theme.glass.color.opacity(pointed ? 0.8 : 0.45), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.grid.color.opacity(0.8)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { pointed = $0 }
        .help((today.map { say("Hari ini ", "Today: ") + $0.text + ". " } ?? "") + say("Klik untuk memutar ulang.", "Click to replay."))
    }
}

/// Satu aplikasi dengan air di belakangnya; diklik untuk membukanya di dashboard.
private struct MiniAppRow: View {
    static let height: CGFloat = 27
    var app: AppUsage
    /// Dibanding yang teratas, 0...1.
    var share: Double
    var isSuspect: Bool
    var onSelect: () -> Void
    var onDetail: () -> Void
    @State private var pointed = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Group {
                    if let path = app.path { Image(nsImage: AppIcons.icon(path)).resizable() } else { Image(systemName: "gearshape") }
                }
                .frame(width: 18, height: 18)
                Text(app.name).fontWeight(isSuspect ? .bold : .medium).lineLimit(1)
                Spacer(minLength: 4)
                Lettering.amount(Format.memory(app.memory), 11, ink: Theme.quietOnFrost.color, quiet: Theme.quietOnFrost.color)
                Lettering.amount(Format.percent(app.cpu), 13, quiet: Theme.quietOnFrost.color).frame(width: 40, alignment: .trailing)
            }
            .padding(.horizontal, 7)
            .frame(height: Self.height)
            .background(alignment: .leading) {
                GeometryReader { area in
                    RoundedRectangle(cornerRadius: 7).fill((isSuspect ? Theme.focus : Theme.liquid).color.opacity(0.24))
                        .frame(width: area.size.width * min(max(share, 0), 1))
                }
            }
            .background { RoundedRectangle(cornerRadius: 7).fill(Theme.grid.color.opacity(pointed ? 0.5 : 0)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { pointed = $0 }
        .appMenu(app, onDetail: onDetail)
        .help(say("Sorot \(app.name) di dashboard", "Highlight \(app.name) in the dashboard"))
    }
}

private struct GlassButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 14).frame(height: 28)
            .background(Theme.glass.color.opacity(configuration.isPressed ? 0.9 : 0.45), in: Capsule())
            .overlay { Capsule().strokeBorder(Theme.grid.color.opacity(0.8)) }
            .contentShape(Capsule())
    }
}
