import SwiftUI

struct SettingsView: View {
    @Bindable private var preferences = Preferences.shared
    @State private var opensAtLogin = LoginItem.isOn
    @State private var problem: String?
    @State private var isRefused = false

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 7) {
                        Wordmark(height: 20)
                        Text(AppInfo.version).font(.system(size: 11)).foregroundStyle(Theme.quiet.color)
                    }
                }
            }
            Section {
                Picker(say("Bahasa", "Language"), selection: $preferences.language) {
                    Text(say("Ikuti Mac", "Follow Mac")).tag(Preferences.Language.system)
                    // Nama bahasa selalu ditulis dalam bahasanya sendiri, supaya tetap ketemu kalau salah pilih.
                    Text("Bahasa Indonesia").tag(Preferences.Language.indonesian)
                    Text("English").tag(Preferences.Language.english)
                }
                Picker(say("Tampilan", "Appearance"), selection: $preferences.look) {
                    Text(say("Ikuti Mac", "Follow Mac")).tag(Preferences.Look.system)
                    Text(say("Terang", "Light")).tag(Preferences.Look.light)
                    Text(say("Gelap", "Dark")).tag(Preferences.Look.dark)
                }
                .pickerStyle(.segmented)
            }
            Section {
                Toggle(isOn: $preferences.keepsHistory) {
                    Text(say("Simpan riwayat 24 jam", "Keep a 24-hour history"))
                    Text(say("Dipakai untuk putar ulang. Hanya ada di Mac ini, dan yang lewat 24 jam terhapus sendiri. Kalau dimatikan, riwayatnya langsung dihapus.",
                             "Used for replay. It stays on this Mac, and anything older than 24 hours is removed. Turning this off deletes the history right away."))
                }
            }
            Section {
                Toggle(isOn: Binding { preferences.notifies } set: { setNotifies($0) }) {
                    Text(say("Beri tahu saat gawat", "Notify me when it's serious"))
                    Text(isRefused
                         ? say("macOS belum mengizinkan. Nyalakan Tirta di System Settings, bagian Notifications.", "macOS has not allowed this. Turn on Tirta in System Settings, under Notifications.")
                         : say("Hanya saat memori hampir habis atau Mac kepanasan, paling sering setengah jam sekali.", "Only when memory is almost out or the Mac is overheating, at most every half hour."))
                }
            }
            Section {
                Toggle(isOn: Binding { opensAtLogin } set: { setLogin($0) }) {
                    Text(say("Buka Tirta saat login", "Open Tirta at login"))
                    Text(problem ?? say("Tirta langsung berjalan di menu bar, tanpa membuka jendela.", "Tirta starts in the menu bar, without opening its window."))
                }
                if LoginItem.needsApproval {
                    Button(say("Izinkan di System Settings…", "Allow in System Settings…")) { LoginItem.openSystemSettings() }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        // Pengguna bisa mengubahnya di System Settings selama jendela ini terbuka.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in opensAtLogin = LoginItem.isOn }
    }

    private func setNotifies(_ on: Bool) {
        isRefused = false
        guard on else { preferences.notifies = false; return }
        Task {
            let isAllowed = await Alerts.shared.allow()
            (preferences.notifies, isRefused) = (isAllowed, !isAllowed)
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            problem = nil
        } catch {
            problem = say("macOS menolak: \(error.localizedDescription)", "macOS refused: \(error.localizedDescription)")
        }
        opensAtLogin = LoginItem.isOn
    }
}
