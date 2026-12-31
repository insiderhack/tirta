import SwiftUI

@main
struct TirtaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var monitor = SystemMonitor()

    var body: some Scene {
        Window("Tirta", id: "dashboard") {
            DashboardView(monitor: monitor)
        }
        .defaultSize(width: 1040, height: 860)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .appInfo) { Button(say("Tentang Tirta", "About Tirta")) { AppInfo.showAbout() } }
            ViewCommands(monitor: monitor)
        }

        Settings { SettingsView(monitor: monitor) }

        MenuBarExtra {
            MenuBarView(monitor: monitor)
        } label: {
            Image(nsImage: MenuBarIcon.image(level: monitor.menuBar.level)).accessibilityLabel(monitor.menuBar.name)
                .background(Connector(monitor: monitor))
            if let text = monitor.menuBar.text { Text(text).monospacedDigit() }
        }
        .menuBarExtraStyle(.window)
    }
}

/// Menghubungkan bagian di luar SwiftUI ke dashboard. Dipasang di menu bar karena hanya itu yang selalu ada.
private struct Connector: View {
    var monitor: SystemMonitor
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear.onAppear {
            Opener.shared.openWindow = { openWindow(id: "dashboard") }
            Alerts.shared.onHistory = { monitor.showDetail($0) }
            DashboardKeys.shared.listen(monitor)
            if Preferences.shared.showsMini { MiniPanel.shared.show(monitor) }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) { Preferences.shared.applyLook() }

    /// Saat dibuka otomatis ketika login, cukup hadir di menu bar.
    func applicationDidFinishLaunching(_ notification: Notification) {
        Alerts.shared.start()
        Updates.shared.start()
        HotKey.shared.use(Preferences.shared.shortcut)
        guard LoginItem.isLaunching else { Splash.shared.play(); return }
        DispatchQueue.main.async { NSApp.windows.filter { $0.identifier?.rawValue == "dashboard" }.forEach { $0.close() } }
    }

    /// Catatan terakhir belum tentu sudah ditulis. Dibatasi sedetik supaya Tirta tidak pernah menahan Mac dimatikan.
    func applicationWillTerminate(_ notification: Notification) {
        // Rekaman yang masih berjalan disimpan sampai di sini.
        Sessions.shared.finish()
        WeekLog.shared.flush()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            await HistoryStore.shared.flush()
            done.signal()
        }
        _ = done.wait(timeout: .now() + 1)
    }

    /// Menutup jendela tidak mematikan app; pemantauan lanjut di menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
