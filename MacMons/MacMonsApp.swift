import SwiftUI

@main
struct MacMonsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var monitor = SystemMonitor()

    var body: some Scene {
        Window("MacMons", id: "dashboard") {
            DashboardView(monitor: monitor)
        }
        .defaultSize(width: 1040, height: 860)
        .windowStyle(.hiddenTitleBar)

        MenuBarExtra {
            MenuBarView(monitor: monitor)
        } label: {
            Image(systemName: "waveform.path.ecg")
            Text("\(monitor.menuBarCPU)%").monospacedDigit()
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Menutup jendela tidak mematikan app; pemantauan lanjut di menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
