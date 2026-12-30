import Carbon.HIToolbox
import SwiftUI

/// Jendela kecil yang selalu di atas: satu tangki dan angkanya. Isinya memakai pembacaan yang sudah ada,
/// jadi daftar aplikasi tidak ikut dibaca terus seperti saat dashboard terbuka.
@MainActor
final class MiniPanel: NSObject, NSWindowDelegate {
    static let shared = MiniPanel()
    private var panel: NSPanel?

    func toggle(_ monitor: SystemMonitor) { if Preferences.shared.showsMini { close() } else { show(monitor) } }

    func show(_ monitor: SystemMonitor) {
        Preferences.shared.showsMini = true
        if let panel { panel.orderFrontRegardless(); return }
        // Tidak merebut keyboard dari aplikasi yang sedang dipakai.
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: MiniView.width, height: MiniView.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: MiniView(monitor: monitor) { [weak self] in self?.close() })
        if let screen = NSScreen.main?.visibleFrame { panel.setFrameOrigin(NSPoint(x: screen.maxX - MiniView.width - 20, y: screen.minY + 20)) }
        // Letaknya diingat. Kalau layarnya sudah tidak ada, macOS memindahkannya ke layar yang tampak.
        panel.setFrameAutosaveName("mini")
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }), let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - MiniView.width - 20, y: screen.minY + 20))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func close() {
        Preferences.shared.showsMini = false
        panel?.close()
        panel = nil
    }
}

struct MiniView: View {
    static let width: CGFloat = 104, height: CGFloat = 142
    var monitor: SystemMonitor
    var onClose: () -> Void

    var body: some View {
        let reading = monitor.mini, (value, unit) = Lettering.split(reading.text)
        VStack(spacing: 6) {
            MiniTank(level: reading.level, hot: reading.hot).frame(height: 82)
            HStack(alignment: .top, spacing: 2) {
                FadingText(text: value, font: Lettering.numeral(27, .heavy), color: Theme.ink, level: reading.level)
                FadingText(text: unit, font: Lettering.numeral(13, .bold), color: Theme.quietOnFrost)
            }
            .fixedSize().frame(height: 21).frostHalo()
            Text(reading.name).font(.system(size: 11.5, weight: .semibold)).lineLimit(1).frame(height: 14).frostHalo()
        }
        .padding(10)
        .frame(width: Self.width, height: Self.height)
        .foregroundStyle(Theme.ink.color)
        .background(FrostedGlass())
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.grid.color.opacity(0.9)) }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { Opener.shared.dashboard() }
        .contextMenu {
            Picker(say("Isi tangki", "Tank shows"), selection: Bindable(Preferences.shared).miniItem) {
                Text("CPU").tag(Preferences.MiniItem.cpu)
                Text(say("Memori", "Memory")).tag(Preferences.MiniItem.memory)
                if monitor.reportsGPU { Text("GPU").tag(Preferences.MiniItem.gpu) }
            }
            .pickerStyle(.inline)
            Button(say("Buka dashboard", "Open dashboard")) { Opener.shared.dashboard() }
            Button(say("Tutup jendela mini", "Close mini window"), action: onClose)
        }
        .help(say("Klik dua kali untuk membuka dashboard. Klik kanan untuk mengganti isinya.", "Double-click to open the dashboard. Right-click to change what it shows."))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(reading.name) \(reading.text)")
    }
}

/// Membuka jendela dashboard dari luar SwiftUI, misalnya dari notifikasi atau pintasan keyboard.
@MainActor
final class Opener {
    static let shared = Opener()
    /// Diisi scene yang selalu ada, karena hanya SwiftUI yang bisa membuka jendela yang sudah ditutup.
    var openWindow: (() -> Void)?

    var window: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue == "dashboard" } }

    func dashboard() {
        openWindow?()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Dari pintasan: dibuka, atau disembunyikan kalau sudah di depan.
    func toggle() {
        if let window, window.isVisible, window.isKeyWindow, NSApp.isActive { window.close(); NSApp.hide(nil) } else { dashboard() }
    }
}

/// Pilihan pintasan untuk memunculkan Tirta dari aplikasi mana pun.
enum Shortcut: String, CaseIterable {
    case off, controlOption, optionCommand, controlOptionCommand

    var name: String {
        switch self {
        case .off: say("Mati", "Off")
        case .controlOption: "⌃⌥T"
        case .optionCommand: "⌥⌘T"
        case .controlOptionCommand: "⌃⌥⌘T"
        }
    }
    fileprivate var modifiers: Int {
        switch self {
        case .off: 0
        case .controlOption: controlKey | optionKey
        case .optionCommand: optionKey | cmdKey
        case .controlOptionCommand: controlKey | optionKey | cmdKey
        }
    }
}

/// Mendaftarkan satu pintasan ke macOS. Cara ini tidak membaca ketikan apa pun, jadi tidak butuh izin khusus.
@MainActor
final class HotKey {
    static let shared = HotKey()
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    /// Pintasannya sudah dipakai aplikasi lain.
    private(set) var isTaken = false

    func use(_ shortcut: Shortcut) {
        if let key { UnregisterEventHotKey(key) }
        (key, isTaken) = (nil, false)
        guard shortcut != .off else { return }
        if handler == nil {
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { Opener.shared.toggle() } }
                return noErr
            }, 1, &kind, nil, &handler)
        }
        let id = EventHotKeyID(signature: OSType(0x54697274), id: 1)
        isTaken = RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(shortcut.modifiers), id, GetApplicationEventTarget(), 0, &key) != noErr
    }
}
