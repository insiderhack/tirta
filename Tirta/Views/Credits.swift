import SwiftUI

/// Identitas app. Versinya dibaca dari project (MARKETING_VERSION), jadi cukup diubah di satu tempat.
enum AppInfo {
    static let author = "Muhammad Rizki Perdana Putra"
    static let account = "insiderhack"
    static let profile = URL(string: "https://github.com/insiderhack")!
    static let repository = URL(string: "https://github.com/insiderhack/tirta")!
    static let releases = URL(string: "https://github.com/insiderhack/tirta/releases")!

    /// Semua versi 0.x masih beta.
    static var version: String {
        guard let number = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return say("pengembangan", "development") }
        return number.hasPrefix("0.") ? number + " beta" : number
    }

    /// Jendela "Tentang Tirta" bawaan macOS, dengan tautan yang bisa diklik.
    @MainActor static func showAbout() {
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        center.paragraphSpacing = 4
        let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: center]
        let text = NSMutableAttributedString(string: say("Monitor Mac dalam bentuk tangki air.\nDibuat oleh \(author)\n", "Your Mac as tanks of water.\nMade by \(author)\n"), attributes: base)
        func link(_ title: String, _ url: URL) { text.append(NSAttributedString(string: title, attributes: base.merging([.link: url]) { $1 })) }
        link("GitHub @\(account)", profile)
        text.append(NSAttributedString(string: "\n", attributes: base))
        link(say("Kode sumber", "Source code"), repository)
        text.append(NSAttributedString(string: "\n" + say("Lisensi MIT", "MIT License"), attributes: base))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: text, .applicationVersion: version])
    }
}

/// Baris kredit di dasar dashboard: versi, beban Tirta sendiri, dan pembuatnya. Lisensinya ada di "Tentang Tirta".
struct CreditsLine: View {
    var awake: [AwakeKeeper]
    var own: (cpu: Double, memory: UInt64)

    var body: some View {
        HStack(spacing: 0) {
            Wordmark(height: 9)
            CreditLink("  " + AppInfo.version, AppInfo.releases, help: say("Lihat semua versi di GitHub", "See all versions on GitHub"))
            UpdateLink().padding(.leading, 10)
            Text(say("Memakai \(Format.finePercent(own.cpu)) CPU, \(Format.memory(own.memory))", "Using \(Format.finePercent(own.cpu)) CPU, \(Format.memory(own.memory))")).monospacedDigit().padding(.leading, 18)
                .help(say("Beban Tirta sendiri selama jendela ini terbuka.", "Tirta's own load while this window is open."))
            keepers.padding(.leading, 18)
            Spacer(minLength: 12)
            CreatorLink()
        }
        .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color)
        .lineLimit(1)
    }

    /// Aplikasi yang menahan Mac tetap menyala; rinciannya muncul saat ditunjuk.
    @ViewBuilder private var keepers: some View {
        if let first = awake.first {
            let others = awake.count > 1 ? " +\(awake.count - 1)" : ""
            let name = first.name.count > 18 ? first.name.prefix(17) + "…" : first.name
            Label(say("Ditahan menyala oleh \(name)\(others)", "Kept awake by \(name)\(others)"), systemImage: "cup.and.saucer")
                .help(say("Aplikasi ini meminta Mac supaya tidak tidur:\n", "These apps asked the Mac not to sleep:\n") + awake.map { keeper in
                    let since = Format.clock(keeper.since.timeIntervalSince1970)
                    return keeper.name + say(", sejak \(since)", ", since \(since)") + (keeper.holdsDisplay ? say(", layar juga", ", display too") : "")
                }.joined(separator: "\n"))
        }
    }
}

/// Muncul hanya saat ada versi baru. Membuka halaman unduhannya; tidak memasang apa pun sendiri.
struct UpdateLink: View {
    var body: some View {
        if let newer = Updates.shared.newer {
            Link(destination: newer.url) {
                Label(say("Versi \(newer.version) tersedia", "Version \(newer.version) available"), systemImage: "arrow.down.circle.fill")
                    .font(.system(size: Lettering.size(11), weight: .semibold)).foregroundStyle(Theme.ink.color)
                    .padding(.horizontal, 8).frame(height: 18)
                    .background(Theme.focus.color.opacity(0.28), in: Capsule())
                    .contentShape(Capsule())
            }
            .help(say("Buka halaman unduhan di GitHub. Untuk Mac ini, pilih file \(Updates.chip).",
                      "Open the download page on GitHub. For this Mac, choose the \(Updates.chip) file."))
        }
    }
}

/// Tautan yang tenang: bergaris bawah hanya saat ditunjuk.
struct CreditLink: View {
    var title: String
    var url: URL
    var help: String
    var tone: Color
    /// Untuk di atas kaca buram. Dipasang di tulisannya, karena tautan memakai tampilan AppKit yang tidak bisa dijadikan gambar.
    var hasHalo: Bool
    @State private var hovered = false

    init(_ title: String, _ url: URL, help: String, tone: Color = Theme.quiet.color, hasHalo: Bool = false) {
        (self.title, self.url, self.help, self.tone, self.hasHalo) = (title, url, help, tone, hasHalo)
    }

    var body: some View {
        Link(destination: url) { Group { if hasHalo { Text(title).underline(hovered).frostHalo() } else { Text(title).underline(hovered) } }.roomy() }
            .padding(.vertical, -Roomy.extra)
            .foregroundStyle(hovered ? Theme.ink.color : tone)
            .onHover { hovered = $0 }
            .help(help)
    }
}

/// Logo dan nama GitHub; membuka halaman Tirta di sana.
struct GitHubLink: View {
    @State private var hovered = false

    var body: some View {
        Link(destination: AppInfo.repository) {
            HStack(spacing: 3) {
                Image("GitHubMark").resizable().frame(width: 11, height: 11)
                Text("GitHub").fontWeight(.semibold).underline(hovered)
            }
            .roomy()
        }
        .padding(.vertical, -Roomy.extra)
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink.color)
        .onHover { hovered = $0 }
        .help(say("Buka Tirta di GitHub", "Open Tirta on GitHub"))
        .accessibilityLabel(say("Buka Tirta di GitHub", "Open Tirta on GitHub"))
    }
}

/// Tanda tangan pembuat: satu tautan ke profil GitHub-nya.
struct CreatorLink: View {
    @State private var hovered = false

    var body: some View {
        Link(destination: AppInfo.profile) {
            HStack(spacing: 6) {
                Image("GitHubMark").resizable().frame(width: 12, height: 12).foregroundStyle(hovered ? Theme.ink.color : Theme.quiet.color)
                Text(AppInfo.author).fontWeight(.semibold).foregroundStyle(Theme.ink.color).underline(hovered)
                Text("🇮🇩")
            }
            .roomy()
        }
        .padding(.vertical, -Roomy.extra)
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(say("Buka @\(AppInfo.account) di GitHub", "Open @\(AppInfo.account) on GitHub"))
        .accessibilityLabel(say("Dibuat oleh \(AppInfo.author), Indonesia. Buka profil GitHub", "Made by \(AppInfo.author), Indonesia. Open GitHub profile"))
    }
}
