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
        }

        Settings { SettingsView(monitor: monitor) }

        MenuBarExtra {
            MenuBarView(monitor: monitor)
        } label: {
            Image(nsImage: MenuBarIcon.image(level: monitor.menuBar.level)).accessibilityLabel(monitor.menuBar.name)
            if let text = monitor.menuBar.text { Text(text).monospacedDigit() }
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) { Preferences.shared.applyLook() }

    /// Saat dibuka otomatis ketika login, cukup hadir di menu bar.
    func applicationDidFinishLaunching(_ notification: Notification) {
        Alerts.shared.start()
        Updates.shared.start()
        guard LoginItem.isLaunching else { return }
        DispatchQueue.main.async { NSApp.windows.filter { $0.identifier?.rawValue == "dashboard" }.forEach { $0.close() } }
    }

    /// Catatan terakhir belum tentu sudah ditulis. Dibatasi sedetik supaya Tirta tidak pernah menahan Mac dimatikan.
    func applicationWillTerminate(_ notification: Notification) {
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
