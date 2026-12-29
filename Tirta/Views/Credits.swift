import SwiftUI

/// Identitas app. Versinya dibaca dari project (MARKETING_VERSION), jadi cukup diubah di satu tempat.
enum AppInfo {
    static let author = "Muhammad Rizki Perdana Putra"
    static let account = "insiderhack"
    static let profile = URL(string: "https://github.com/insiderhack")!
    static let repository = URL(string: "https://github.com/insiderhack/tirta")!
    static let releases = URL(string: "https://github.com/insiderhack/tirta/releases")!

    /// Semua versi 0.x masih beta.
    static let version: String = {
        guard let number = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String else { return "pengembangan" }
        return number.hasPrefix("0.") ? number + " beta" : number
    }()

    /// Jendela "Tentang Tirta" bawaan macOS, dengan tautan yang bisa diklik.
    @MainActor static func showAbout() {
        let center = NSMutableParagraphStyle()
        center.alignment = .center
        center.paragraphSpacing = 4
        let base: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: center]
        let text = NSMutableAttributedString(string: "Monitor Mac dalam bentuk tangki air.\nDibuat oleh \(author)\n", attributes: base)
        func link(_ title: String, _ url: URL) { text.append(NSAttributedString(string: title, attributes: base.merging([.link: url]) { $1 })) }
        link("GitHub @\(account)", profile)
        text.append(NSAttributedString(string: "\n", attributes: base))
        link("Kode sumber", repository)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: text, .applicationVersion: version])
    }
}

/// Baris kredit di dasar dashboard: versi, pembuat, akun GitHub, dan lisensi.
struct CreditsLine: View {
    var body: some View {
        HStack(spacing: 0) {
            Text("Tirta").font(Lettering.title(11)).foregroundStyle(Theme.ink.color)
            CreditLink("  " + AppInfo.version, AppInfo.releases, help: "Lihat semua versi di GitHub")
            Spacer()
            Text("Dibuat oleh ") + Text(AppInfo.author).fontWeight(.semibold).foregroundStyle(Theme.ink.color)
            CreditLink("GitHub @" + AppInfo.account, AppInfo.profile, help: "Buka profil GitHub").padding(.leading, 18)
            CreditLink("Lisensi MIT", AppInfo.repository, help: "Buka kode sumber Tirta").padding(.leading, 18)
        }
        .font(.system(size: 11)).foregroundStyle(Theme.quiet.color)
        .lineLimit(1)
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
