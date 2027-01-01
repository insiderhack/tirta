import AppKit
import Observation
import ServiceManagement

/// Pilihan pengguna. Bawaannya mengikuti Mac; semuanya bisa diganti di jendela Pengaturan.
@Observable
final class Preferences {
    enum Language: String, CaseIterable { case system, indonesian, english }
    enum Look: String, CaseIterable { case system, light, dark }

    /// Isi jendela mini, dalam urutan tampilnya.
    enum MiniItem: String, CaseIterable {
        case cpu, gpu, memory, network, heat, power

        static let tanks: [MiniItem] = [.cpu, .gpu, .memory]
        var name: String {
            switch self {
            case .cpu: "CPU"
            case .gpu: "GPU"
            case .memory: say("Memori", "Memory")
            case .network: say("Jaringan", "Network")
            case .heat: say("Suhu", "Temperature")
            case .power: say("Daya", "Power")
            }
        }
    }
    enum MiniShape: String, CaseIterable { case box, row }

    /// Angka yang tampil di menu bar.
    enum MenuBarItem: String, CaseIterable { case cpu, memory, heat, power, icon }

    static let shared = Preferences()

    var language: Language { didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") } }
    var look: Look {
        didSet {
            UserDefaults.standard.set(look.rawValue, forKey: "look")
            applyLook()
        }
    }

    /// Mematikannya sekaligus menghapus riwayat yang sudah ada.
    var keepsHistory: Bool {
        didSet {
            UserDefaults.standard.set(keepsHistory, forKey: "keepsHistory")
            if !keepsHistory { Task { await HistoryStore.shared.erase() } }
        }
    }

    /// Satu ringkasan kecil per hari. Mematikannya sekaligus menghapus yang sudah ada.
    var keepsWeek: Bool {
        didSet {
            UserDefaults.standard.set(keepsWeek, forKey: "keepsWeek")
            Task { @MainActor in if keepsWeek { WeekLog.shared.start() } else { WeekLog.shared.erase() } }
        }
    }

    /// Mati sampai pengguna menyalakannya dan macOS mengizinkan.
    var notifies: Bool { didSet { UserDefaults.standard.set(notifies, forKey: "notifies") } }

    /// Memberi tahu kalau satu aplikasi terus sibuk selama `busyMinutes`.
    var notifiesBusy: Bool { didSet { UserDefaults.standard.set(notifiesBusy, forKey: "notifiesBusy") } }
    var busyMinutes: Double { didSet { UserDefaults.standard.set(busyMinutes, forKey: "busyMinutes") } }
    /// Saran yang tidak ingin dilihat lagi, dari `Advice.id`.
    var mutedAdvice: [String] { didSet { UserDefaults.standard.set(mutedAdvice, forKey: "mutedAdvice") } }

    /// Selalu berisi paling sedikit satu.
    private(set) var miniItems: Set<MiniItem> { didSet { UserDefaults.standard.set(miniItems.map(\.rawValue).sorted(), forKey: "miniItems") } }
    var miniShape: MiniShape { didSet { UserDefaults.standard.set(miniShape.rawValue, forKey: "miniShape") } }
    func setMini(_ item: MiniItem, _ isOn: Bool) {
        var next = miniItems
        if isOn { next.insert(item) } else { next.remove(item) }
        if !next.isEmpty { miniItems = next }
    }
    /// Jendela mini muncul lagi saat Tirta dibuka, kalau terakhir memang sedang tampil.
    var showsMini: Bool { didSet { UserDefaults.standard.set(showsMini, forKey: "showsMini") } }
    /// Mati sampai dipilih, supaya tidak merebut pintasan aplikasi lain.
    var shortcut: Shortcut {
        didSet {
            UserDefaults.standard.set(shortcut.rawValue, forKey: "shortcut")
            Task { @MainActor in HotKey.shared.use(shortcut) }
        }
    }

    /// Tulisan kecil di dashboard dan panel menu bar dibesarkan sedikit.
    var hasLargeText: Bool { didSet { UserDefaults.standard.set(hasLargeText, forKey: "hasLargeText") } }

    var menuBar: MenuBarItem { didSet { UserDefaults.standard.set(menuBar.rawValue, forKey: "menuBar") } }
    /// Angkanya berganti paling sering tiap `SystemMonitor.slowMenuBar`, bukan di setiap pembacaan.
    var slowsMenuBar: Bool { didSet { UserDefaults.standard.set(slowsMenuBar, forKey: "slowsMenuBar") } }

    /// Satu-satunya hal yang membuat Tirta memakai internet.
    var checksUpdates: Bool {
        didSet {
            UserDefaults.standard.set(checksUpdates, forKey: "checksUpdates")
            Task { @MainActor in if checksUpdates { await Updates.shared.check() } else { Updates.shared.stop() } }
        }
    }

    private init() {
        func saved<T: RawRepresentable>(_ key: String) -> T? where T.RawValue == String { UserDefaults.standard.string(forKey: key).flatMap(T.init) }
        language = saved("language") ?? .system
        look = saved("look") ?? .system
        menuBar = saved("menuBar") ?? .cpu
        slowsMenuBar = UserDefaults.standard.bool(forKey: "slowsMenuBar")
        hasLargeText = UserDefaults.standard.bool(forKey: "hasLargeText")
        // Sampai 0.3.0 isinya hanya satu, disimpan di "miniItem".
        let items = UserDefaults.standard.stringArray(forKey: "miniItems")?.compactMap(MiniItem.init) ?? []
        miniItems = items.isEmpty ? saved("miniItem").map { [$0] } ?? [.cpu, .memory] : Set(items)
        miniShape = saved("miniShape") ?? .box
        shortcut = saved("shortcut") ?? .off
        showsMini = UserDefaults.standard.bool(forKey: "showsMini")
        notifiesBusy = UserDefaults.standard.bool(forKey: "notifiesBusy")
        busyMinutes = UserDefaults.standard.object(forKey: "busyMinutes") as? Double ?? 20
        mutedAdvice = UserDefaults.standard.stringArray(forKey: "mutedAdvice") ?? []
        checksUpdates = UserDefaults.standard.object(forKey: "checksUpdates") as? Bool ?? true
        notifies = UserDefaults.standard.bool(forKey: "notifies")
        keepsHistory = UserDefaults.standard.object(forKey: "keepsHistory") as? Bool ?? true
        keepsWeek = UserDefaults.standard.object(forKey: "keepsWeek") as? Bool ?? true
    }

    /// Bahasa Indonesia untuk Mac berbahasa Indonesia, selain itu Inggris.
    private static let macIsIndonesian = Locale.preferredLanguages.first.map { $0 == "id" || $0.hasPrefix("id-") } ?? false
    var isIndonesian: Bool {
        switch language {
        case .system: Self.macIsIndonesian
        case .indonesian: true
        case .english: false
        }
    }
    var locale: Locale { isIndonesian ? Self.indonesia : Self.english }
    private static let indonesia = Locale(identifier: "id_ID")
    /// Mac berbahasa Inggris memakai aturan wilayahnya sendiri, misalnya jam 24.
    private static let english = Locale.current.language.languageCode == .english ? Locale.current : Locale(identifier: "en_US")

    func applyLook() {
        NSApp.appearance = switch look {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// Memilih kalimat sesuai bahasa yang dipakai. Kedua bahasa ditulis berdampingan, jadi tidak ada yang lupa diterjemahkan,
/// dan tampilan ikut berganti seketika karena pilihannya diamati SwiftUI.
func say(_ indonesian: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
    Preferences.shared.isIndonesian ? indonesian() : english()
}

/// Membuka Tirta saat login lewat layanan resmi macOS, jadi juga terlihat dan bisa dimatikan di System Settings.
@MainActor
enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    /// macOS menunggu izin pengguna di System Settings.
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    /// Dibuka macOS saat login, bukan oleh pengguna. Hanya benar selama app sedang dibuka.
    static var isLaunching: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent, event.eventID == kAEOpenApplication else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}
