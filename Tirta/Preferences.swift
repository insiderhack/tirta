import AppKit
import Observation
import ServiceManagement

/// Pilihan pengguna. Bawaannya mengikuti Mac; semuanya bisa diganti di jendela Pengaturan.
@Observable
final class Preferences {
    enum Language: String, CaseIterable { case system, indonesian, english }
    enum Look: String, CaseIterable { case system, light, dark }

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

    /// Mati sampai pengguna menyalakannya dan macOS mengizinkan.
    var notifies: Bool { didSet { UserDefaults.standard.set(notifies, forKey: "notifies") } }

    var menuBar: MenuBarItem { didSet { UserDefaults.standard.set(menuBar.rawValue, forKey: "menuBar") } }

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
        checksUpdates = UserDefaults.standard.object(forKey: "checksUpdates") as? Bool ?? true
        notifies = UserDefaults.standard.bool(forKey: "notifies")
        keepsHistory = UserDefaults.standard.object(forKey: "keepsHistory") as? Bool ?? true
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
