import Carbon.HIToolbox
import SwiftUI

/// Jendela kecil yang selalu di atas. Isinya memakai pembacaan yang sudah ada,
/// jadi daftar aplikasi tidak ikut dibaca terus seperti saat dashboard terbuka.
@MainActor
final class MiniPanel: NSObject, NSWindowDelegate {
    static let shared = MiniPanel()
    private static let place = "mini"
    private var panel: NSPanel?
    private weak var monitor: SystemMonitor?
    /// `false` saat tertutup, layarnya mati, atau seluruhnya tertutup jendela lain.
    var isSeen: Bool {
        guard let panel, panel.occlusionState.contains(.visible) else { return false }
        // Saat layarnya mati, macOS belum tentu menganggap jendelanya tidak terlihat.
        let screen = panel.screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        return CGDisplayIsAsleep(screen ?? CGMainDisplayID()) == 0
    }

    func toggle(_ monitor: SystemMonitor) { if Preferences.shared.showsMini { close() } else { show(monitor) } }

    func show(_ monitor: SystemMonitor) {
        Preferences.shared.showsMini = true
        if let panel { panel.orderFrontRegardless(); return }
        monitor.updateMini()
        let size = MiniPlan(monitor.mini.items, Preferences.shared.miniShape).size
        // Tidak merebut keyboard dari aplikasi yang sedang dipakai.
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: MiniView(monitor: monitor, onResize: { [weak self] in self?.resize(to: $0) }, onClose: { [weak self] in self?.close() }))
        // Ukurannya diatur `resize`, supaya jendelanya tidak menjauh dari tepi layar.
        host.sizingOptions = []
        panel.contentView = host
        if let screen = NSScreen.main?.visibleFrame { panel.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 20, y: screen.minY + 20)) }
        (self.panel, self.monitor) = (panel, monitor)
        panel.delegate = self
        // Letaknya diingat. Kalau layarnya sudah tidak ada, kembali ke layar utama.
        panel.setFrameUsingName(Self.place)
        panel.setFrameAutosaveName(Self.place)
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }), let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - size.width - 20, y: screen.minY + 20))
        }
        resize(to: size)
        panel.orderFrontRegardless()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(catchUp), name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    func close() {
        Preferences.shared.showsMini = false
        // Namanya dilepas, karena macOS menolak nama yang masih dipegang jendela lama.
        panel?.saveFrame(usingName: Self.place)
        panel?.setFrameAutosaveName("")
        panel?.close()
        panel = nil
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    /// Isinya tidak diperbarui selama tidak terlihat, jadi disusulkan di sini.
    @objc private func catchUp() { if isSeen { monitor?.updateMini() } }
    func windowDidChangeOcclusionState(_ notification: Notification) { catchUp() }

    /// Sisi yang paling dekat dengan tepi layar tetap di tempatnya, dan jendelanya tidak pernah keluar layar.
    private func resize(to size: CGSize) {
        guard let panel else { return }
        let old = panel.frame
        guard old.size != size else { return }
        var next = NSRect(origin: old.origin, size: size)
        if let screen = (panel.screen ?? NSScreen.main)?.visibleFrame {
            if old.midX > screen.midX { next.origin.x = old.maxX - size.width }
            if old.midY > screen.midY { next.origin.y = old.maxY - size.height }
            next.origin.x = max(min(next.minX, screen.maxX - size.width), screen.minX)
            next.origin.y = max(min(next.minY, screen.maxY - size.height), screen.minY)
        }
        panel.setFrame(next, display: true)
    }
}

struct MiniView: View {
    var monitor: SystemMonitor
    /// Bentuk tetap, atau nil untuk mengikuti pilihan pengguna.
    var shape: Preferences.MiniShape?
    var onResize: (CGSize) -> Void
    var onClose: () -> Void
    private let preferences = Preferences.shared

    var body: some View {
        let reading = monitor.mini, plan = MiniPlan(reading.items, shape ?? preferences.miniShape)
        ZStack(alignment: .topLeading) {
            MiniCanvas(plan: plan, reading: reading).allowsHitTesting(false)
            ForEach(plan.slots) { slot in
                text(slot.kind, reading, isRow: plan.shape == .row).fixedSize()
                    // Hanya yang rata kanan butuh lebar; di tempat lain lebarnya bisa menjadi negatif.
                    .frame(width: slot.trailing ? plan.size.width - 2 * slot.x : nil, alignment: .trailing)
                    .offset(x: slot.x, y: slot.y)
            }
        }
        .frame(width: plan.size.width, height: plan.size.height, alignment: .topLeading)
        .foregroundStyle(Theme.ink.color)
        // Hanya kacanya yang dipotong. Isinya tidak pernah sampai ke sudut, dan memotong semuanya berarti menyusun ulang jendela di setiap gambar.
        .background(FrostedGlass().clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)))
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.grid.color.opacity(0.9)) }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { Opener.shared.dashboard() }
        .contextMenu {
            Section(say("Yang ditampilkan", "Show")) { MiniChoices(monitor: monitor) }
            Picker(say("Bentuk", "Shape"), selection: Bindable(preferences).miniShape) { MiniShapeNames() }.pickerStyle(.inline)
            Button(say("Buka dashboard", "Open dashboard")) { Opener.shared.dashboard() }
            Button(say("Tutup jendela mini", "Close mini window"), action: onClose)
        }
        .onChange(of: plan.size) { onResize(plan.size) }
        .help(say("Klik dua kali untuk membuka dashboard. Klik kanan untuk mengganti isinya.", "Double-click to open the dashboard. Right-click to change what it shows."))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.summary)
        .accessibilityAction(named: say("Buka dashboard", "Open dashboard")) { Opener.shared.dashboard() }
    }

    @ViewBuilder private func text(_ kind: MiniPlan.Slot.Kind, _ reading: MiniReading, isRow: Bool) -> some View {
        switch kind {
        case .number(let item):
            let (value, unit) = Lettering.split(reading.gauges[item]?.text ?? "0%")
            HStack(alignment: .top, spacing: 3.5) {
                FadingText(text: value, font: Lettering.numeral(isRow ? 18 : 23, .heavy), color: Theme.ink, hasHalo: true)
                FadingText(text: unit, font: Lettering.numeral(isRow ? 10 : 11, .bold), color: Theme.quietOnFrost, hasHalo: true)
            }
            .fixedSize().padding(.top, isRow ? 2.5 : 3.5)
        case .name(let item):
            Text(item.name).font(.system(size: isRow ? 10 : 10.5, weight: .semibold)).foregroundStyle(Theme.quietOnFrost.color).frame(height: 13).frostHalo()
        case .heat:
            amount(reading.heat).foregroundStyle(reading.isHot ? Theme.inkHeat.color : Theme.ink.color).frostHalo()
        case .power: amount(reading.power).frostHalo()
        case .download: rate("arrow.down", Theme.liquid, reading.network.incoming)
        case .upload: rate("arrow.up", Theme.second, reading.network.outgoing)
        case .brand: Wordmark(height: MiniPlan.brand.height, ink: Theme.quietOnFrost.color).frostHalo()
        }
    }

    private func amount(_ text: String) -> some View {
        let (value, unit) = Lettering.split(text)
        return (Text(value).font(.system(size: 11.5, weight: .bold)).monospacedDigit()
            + Text(unit.isEmpty ? "" : "\u{2009}" + unit).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(Theme.quietOnFrost.color)).frame(height: 15)
    }

    private func rate(_ symbol: String, _ color: Theme.Pair, _ bytes: Double) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 9, weight: .heavy)).foregroundStyle(color.color)
            amount(Format.shortRate(bytes))
        }
        .frostHalo()
    }
}

/// Sakelar isi jendela mini, dipakai di klik kanan dan di Pengaturan. Yang terakhir menyala tidak bisa dimatikan.
struct MiniChoices: View {
    var monitor: SystemMonitor
    private let preferences = Preferences.shared

    var body: some View {
        let choices = monitor.miniChoices, chosen = choices.filter(preferences.miniItems.contains)
        ForEach(choices, id: \.self) { item in
            Toggle(item.name, isOn: Binding { preferences.miniItems.contains(item) } set: {
                preferences.setMini(item, $0)
                monitor.updateMini()
            })
            .disabled(chosen == [item])
        }
    }
}

struct MiniShapeNames: View {
    var body: some View {
        Text(say("Kotak", "Box")).tag(Preferences.MiniShape.box)
        Text(say("Baris", "Row")).tag(Preferences.MiniShape.row)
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
