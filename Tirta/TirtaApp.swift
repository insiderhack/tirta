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
            CommandGroup(replacing: .appInfo) { Button("Tentang Tirta") { AppInfo.showAbout() } }
        }

        MenuBarExtra {
            MenuBarView(monitor: monitor)
        } label: {
            Image(nsImage: MenuBarIcon.image(cpu: monitor.menuBarCPU))
            Text("\(monitor.menuBarCPU)%").monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Menutup jendela tidak mematikan app; pemantauan lanjut di menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
