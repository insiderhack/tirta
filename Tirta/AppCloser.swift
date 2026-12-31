import SwiftUI

/// Menutup aplikasi lain atas permintaan pengguna, selalu dengan bertanya dulu.
@MainActor
enum AppCloser {
    /// Bagian macOS yang langsung hidup lagi atau membuat Mac tidak bisa dipakai kalau ditutup.
    private static let essential: Set<String> = ["com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.systemuiserver",
                                                 "com.apple.controlcenter", "com.apple.notificationcenterui", "com.apple.WindowManager"]
    /// Yang sudah diminta menutup diri tetapi belum tertutup; baru untuk ini tutup paksa ditawarkan.
    private static var asked: Set<pid_t> = []

    static func running(_ path: String?) -> [NSRunningApplication] {
        guard let path else { return [] }
        return NSWorkspace.shared.runningApplications.filter {
            $0.bundleURL?.path == path && $0.activationPolicy != .prohibited && $0.processIdentifier != getpid()
                && !essential.contains($0.bundleIdentifier ?? "")
        }
    }
    static func canClose(_ path: String?) -> Bool { !running(path).isEmpty }

    static func confirm(_ name: String, _ path: String?) {
        let apps = running(path)
        guard !apps.isEmpty else { return }
        let isStuck = apps.contains { asked.contains($0.processIdentifier) }
        let alert = NSAlert()
        alert.messageText = say("Tutup \(name)?", "Quit \(name)?")
        alert.informativeText = isStuck
            ? say("\(name) sudah diminta menutup diri tetapi masih terbuka. Mungkin ia menunggu Anda menyimpan pekerjaan. Tutup paksa membuang semua yang belum disimpan.",
                  "\(name) was already asked to quit but is still open. It may be waiting for you to save your work. Force quitting discards anything unsaved.")
            : say("Kalau ada pekerjaan yang belum disimpan, \(name) biasanya akan bertanya dulu.",
                  "If you have unsaved work, \(name) will usually ask you first.")
        if let path { alert.icon = NSWorkspace.shared.icon(forFile: path) }
        alert.addButton(withTitle: say("Tutup", "Quit"))
        // macOS hanya memasangkan Esc dengan tombol bertulisan "Cancel".
        alert.addButton(withTitle: say("Batal", "Cancel")).keyEquivalent = "\u{1b}"
        if isStuck { alert.addButton(withTitle: say("Tutup Paksa", "Force Quit")).hasDestructiveAction = true }
        NSApp.activate(ignoringOtherApps: true)
        close(apps, alert.runModal())
    }

    static func close(_ apps: [NSRunningApplication], _ answer: NSApplication.ModalResponse) {
        // Selama pertanyaannya terbuka, aplikasinya bisa sudah tertutup sendiri.
        for app in apps where !app.isTerminated {
            switch answer {
            case .alertFirstButtonReturn:
                asked.insert(app.processIdentifier)
                app.terminate()
            case .alertThirdButtonReturn:
                app.forceTerminate()
            default: break
            }
        }
        asked.formIntersection(NSWorkspace.shared.runningApplications.map(\.processIdentifier))
    }
}

extension View {
    /// Menu klik kanan untuk satu aplikasi.
    func appMenu(_ app: AppUsage, onDetail: @escaping () -> Void) -> some View {
        let (name, path) = (app.name, app.path)
        return contextMenu {
            Button(say("Riwayat 24 jam", "24-hour history")) { onDetail() }
            if AppCloser.canClose(path) { Button(say("Tutup \(name)…", "Quit \(name)…")) { AppCloser.confirm(name, path) } }
            if let path {
                Button(say("Tampilkan di Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
            }
        }
    }
}
