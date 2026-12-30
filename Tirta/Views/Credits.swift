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
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: text, .applicationVersion: version])
    }
}

/// Baris kredit di dasar dashboard: versi, beban Tirta sendiri, pembuat, akun GitHub, dan lisensi.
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
            Text(say("Dibuat oleh ", "Made by ")) + Text(AppInfo.author).fontWeight(.semibold).foregroundStyle(Theme.ink.color)
            CreditLink("GitHub @" + AppInfo.account, AppInfo.profile, help: say("Buka profil GitHub", "Open GitHub profile")).padding(.leading, 18)
            CreditLink(say("Lisensi MIT", "MIT License"), AppInfo.repository, help: say("Buka kode sumber Tirta", "Open Tirta's source code")).padding(.leading, 18)
        }
        .font(.system(size: 11)).foregroundStyle(Theme.quiet.color)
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
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.ink.color)
                    .padding(.horizontal, 8).frame(height: 18)
                    .background(Theme.focus.color.opacity(0.28), in: Capsule())
                    .contentShape(Capsule())
            }
            .help(say("Buka halaman unduhan di GitHub", "Open the download page on GitHub"))
        }
    }
}

/// Tautan yang tenang: bergaris bawah hanya saat ditunjuk.
struct CreditLink: View {
    var title: String
    var url: URL
    var help: String
    var tone: Color
    @State private var hovered = false

    init(_ title: String, _ url: URL, help: String, tone: Color = Theme.quiet.color) { (self.title, self.url, self.help, self.tone) = (title, url, help, tone) }

    var body: some View {
        Link(destination: url) { Text(title).underline(hovered) }
            .foregroundStyle(hovered ? Theme.ink.color : tone)
            .onHover { hovered = $0 }
            .help(help)
    }
}
