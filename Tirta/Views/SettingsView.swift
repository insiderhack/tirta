import SwiftUI

struct SettingsView: View {
    var monitor: SystemMonitor
    @Bindable private var preferences = Preferences.shared
    private let updates = Updates.shared
    // Diisi saat jendela ini tampil. Nilai awal @State dihitung ulang setiap kali scene diperbarui, juga saat jendelanya
    // tertutup, dan menanyakan status login ke macOS menahan thread utama.
    @State private var opensAtLogin = false
    @State private var needsApproval = false
    @State private var problem: String?
    @State private var isRefused = false
    @State private var isTaken = HotKey.shared.isTaken
    @State private var isErased = false

    var body: some View {
        TabView {
            general.tabItem { Label(say("Umum", "General"), systemImage: "gearshape") }
            mini.tabItem { Label(say("Jendela mini", "Mini window"), systemImage: "macwindow.on.rectangle") }
            records.tabItem { Label(say("Catatan", "Records"), systemImage: "calendar") }
            warnings.tabItem { Label(say("Peringatan", "Alerts"), systemImage: "bell") }
        }
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        // Pengguna bisa mengubahnya di System Settings selama jendela ini terbuka.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshLogin() }
        .onAppear { refreshLogin() }
    }

    private var general: some View {
        page {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 7) {
                        Wordmark(height: 20)
                        Text(AppInfo.version).font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(say("Dibuat oleh", "Made by")).font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color)
                        Text(AppInfo.author).font(.system(size: Lettering.size(12.5), weight: .semibold))
                        Text("🇮🇩 Indonesia").font(.system(size: Lettering.size(11.5))).foregroundStyle(Theme.quiet.color)
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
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
                Toggle(isOn: $preferences.hasLargeText) {
                    Text(say("Tulisan lebih besar", "Larger text"))
                    Text(say("Untuk tulisan kecil di dashboard dan panel menu bar.", "For the small text in the dashboard and the menu bar panel."))
                }
                Picker(say("Angka di menu bar", "Number in the menu bar"), selection: $preferences.menuBar) {
                    Text("CPU").tag(Preferences.MenuBarItem.cpu)
                    Text(say("Memori", "Memory")).tag(Preferences.MenuBarItem.memory)
                    if monitor.reportsHeat || preferences.menuBar == .heat { Text(say("Suhu", "Temperature")).tag(Preferences.MenuBarItem.heat) }
                    if monitor.reportsPower || preferences.menuBar == .power { Text(say("Daya", "Power")).tag(Preferences.MenuBarItem.power) }
                    Text(say("Ikon saja", "Icon only")).tag(Preferences.MenuBarItem.icon)
                }
                .onChange(of: preferences.menuBar) { monitor.updateMenuBar() }
                // Ikonnya sudah jarang berganti, dan jeda 5 detik sudah lebih panjang.
                if preferences.menuBar != .icon, monitor.interval < SystemMonitor.slowMenuBar {
                    Toggle(isOn: $preferences.slowsMenuBar) {
                        Text(say("Angkanya lebih jarang berganti", "Change the number less often"))
                        Text(say("Paling sering tiap 4 detik, supaya Tirta lebih hemat di latar belakang.", "At most every 4 seconds, so Tirta uses less in the background."))
                    }
                    .onChange(of: preferences.slowsMenuBar) { monitor.updateMenuBar() }
                }
            }
            Section {
                Picker(say("Perbarui tiap", "Update every"), selection: Bindable(monitor).interval) {
                    Text(say("1 detik", "1 second")).tag(1.0)
                    Text(say("2 detik", "2 seconds")).tag(2.0)
                    Text(say("5 detik", "5 seconds")).tag(5.0)
                }
                Picker(selection: $preferences.shortcut) {
                    ForEach(Shortcut.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: {
                    Text(say("Pintasan keyboard", "Keyboard shortcut"))
                    Text(isTaken ? say("Pintasan ini sudah dipakai aplikasi lain. Pilih yang lain.", "Another app already uses this shortcut. Choose a different one.")
                         : say("Memunculkan atau menyembunyikan Tirta dari aplikasi mana pun.", "Shows or hides Tirta from any app."))
                }
                // Pendaftarannya selesai sesaat setelah pilihannya berganti.
                .onChange(of: preferences.shortcut) { Task { isTaken = HotKey.shared.isTaken } }
            }
            Section {
                Toggle(isOn: Binding { opensAtLogin } set: { setLogin($0) }) {
                    Text(say("Buka Tirta saat login", "Open Tirta at login"))
                    Text(problem ?? say("Tirta langsung berjalan di menu bar, tanpa membuka jendela.", "Tirta starts in the menu bar, without opening its window."))
                }
                if needsApproval {
                    Button(say("Izinkan di System Settings…", "Allow in System Settings…")) { LoginItem.openSystemSettings() }
                }
            }
            Section {
                Toggle(isOn: $preferences.checksUpdates) {
                    Text(say("Cek versi baru", "Check for new versions"))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(say("Sekali sehari Tirta menanyakan versi terbaru ke", "Once a day Tirta checks for the latest version on"))
                            GitHubLink()
                        }
                        Text(say("Data Mac Anda tidak ikut dikirim. GitHub hanya melihat alamat internet Anda, sama seperti saat membuka situsnya.",
                                 "Nothing about your Mac is sent. GitHub only sees your internet address, just as when you open its website."))
                    }
                    .font(.system(size: Lettering.size(11))).foregroundStyle(.secondary)
                }
                if preferences.checksUpdates {
                    LabeledContent {
                        if let newer = updates.newer {
                            Link(say("Buka halaman unduhan", "Open download page"), destination: newer.url)
                        } else {
                            Button(say("Cek sekarang", "Check now")) { Task { await updates.check() } }.disabled(updates.state == .checking)
                        }
                    } label: {
                        Text(updateStatus)
                        if updates.newer != nil {
                            Text(say("Untuk Mac ini, pilih file \(Updates.chip).", "For this Mac, choose the \(Updates.chip) file."))
                                .font(.system(size: Lettering.size(11))).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private var mini: some View {
        page {
            Section {
                Toggle(isOn: Binding { preferences.showsMini } set: { if $0 != preferences.showsMini { MiniPanel.shared.toggle(monitor) } }) {
                    Text(say("Tampilkan jendela mini", "Show mini window"))
                    Text(say("Selalu di atas jendela lain. Geser ke mana saja; letaknya diingat.", "Stays above other windows. Drag it anywhere; its place is remembered."))
                }
                Picker(selection: $preferences.miniShape) { MiniShapeNames() } label: {
                    Text(say("Bentuk", "Shape"))
                    Text(say("Baris cocok untuk tepi atas atau bawah layar.", "Row fits along the top or bottom of the screen."))
                }
                .pickerStyle(.segmented)
            }
            Section {
                MiniChoices(monitor: monitor)
            } header: {
                Text(say("Yang ditampilkan", "What it shows"))
            } footer: {
                Text(say("Isi yang sama bisa diganti dengan klik kanan pada jendela mini. Klik dua kali untuk membuka dashboard.",
                         "You can also right-click the mini window to change this. Double-click it to open the dashboard."))
                    .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var records: some View {
        page {
            Section {
                Toggle(isOn: $preferences.keepsHistory) {
                    Text(say("Simpan riwayat 24 jam", "Keep a 24-hour history"))
                    Text(say("Dipakai untuk halaman 24 jam. Yang lewat 24 jam terhapus sendiri. Kalau dimatikan, riwayatnya langsung dihapus.",
                             "Used for the 24 hours page. Anything older than 24 hours is removed. Turning this off deletes the history right away."))
                }
                Toggle(isOn: $preferences.keepsWeek) {
                    Text(say("Simpan ringkasan mingguan", "Keep a weekly summary"))
                    Text(say("Satu catatan kecil per hari untuk halaman Minggu ini, disimpan 14 hari. Kalau dimatikan, catatannya langsung dihapus.",
                             "One small note per day for the This week page, kept for 14 days. Turning this off deletes the notes right away."))
                }
            } footer: {
                Text(say("Semua catatan hanya ada di Mac ini dan tidak pernah dikirim ke mana pun. Rekaman sesi disimpan sampai Anda menghapusnya, dan ikut dicadangkan Time Machine; riwayat dan ringkasan mingguan tidak.",
                         "All records stay on this Mac and are never sent anywhere. Session recordings are kept until you delete them, and Time Machine backs them up; the history and weekly summary are not backed up."))
                    .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            Section {
                LabeledContent {
                    Button(say("Hapus…", "Delete…"), role: .destructive) { eraseRecords() }
                } label: {
                    Text(say("Hapus semua catatan", "Delete all records"))
                    Text(isErased ? say("Sudah dihapus.", "Deleted.") : say("Riwayat 24 jam, ringkasan mingguan, dan rekaman sesi sekaligus.", "The 24-hour history, weekly summary and session recordings at once."))
                }
            }
        }
    }

    private var warnings: some View {
        page {
            Section {
                Toggle(isOn: Binding { preferences.notifies } set: { setNotifies($0, \.notifies) }) {
                    Text(say("Beri tahu saat gawat", "Notify me when it's serious"))
                    Text(isRefused
                         ? say("macOS belum mengizinkan. Nyalakan Tirta di System Settings, bagian Notifications.", "macOS has not allowed this. Turn on Tirta in System Settings, under Notifications.")
                         : say("Hanya saat memori hampir habis atau Mac kepanasan, paling sering setengah jam sekali.", "Only when memory is almost out or the Mac is overheating, at most every half hour."))
                }
                Toggle(isOn: Binding { preferences.notifiesBusy } set: { setNotifies($0, \.notifiesBusy) }) {
                    Text(say("Beri tahu kalau aplikasi bandel", "Notify me about runaway apps"))
                    Text(say("Saat satu aplikasi memakai lebih dari 25% CPU terus-menerus. Paling sering sekali sehari untuk setiap aplikasi.",
                             "When one app keeps using more than 25% of the CPU. At most once a day for each app."))
                }
                Picker(say("Dianggap bandel setelah", "Counts as runaway after"), selection: $preferences.busyMinutes) {
                    ForEach([10.0, 20, 30, 60], id: \.self) { Text(Format.lasting($0 * 60)).tag($0) }
                }
            }
            if !preferences.mutedAdvice.isEmpty {
                Section {
                    LabeledContent {
                        Button(say("Nyalakan lagi", "Turn back on")) { preferences.mutedAdvice = [] }
                    } label: {
                        let count = preferences.mutedAdvice.count
                        Text(say("\(count) saran dimatikan", count == 1 ? "1 suggestion turned off" : "\(count) suggestions turned off"))
                        Text(say("Yang Anda minta untuk tidak diingatkan lagi.", "The ones you asked not to be reminded about."))
                    }
                }
            }
        }
    }

    private func page<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        Form(content: content).formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
    }

    private var updateStatus: String {
        if let newer = updates.newer { return say("Versi \(newer.version) tersedia", "Version \(newer.version) is available") }
        return switch updates.state {
        case .checking: say("Mengecek…", "Checking…")
        case .failed: say("GitHub tidak bisa dihubungi", "Could not reach GitHub")
        case .idle: say("Belum ada versi yang lebih baru", "No newer version found")
        }
    }

    private func setNotifies(_ on: Bool, _ key: ReferenceWritableKeyPath<Preferences, Bool>) {
        isRefused = false
        guard on else { preferences[keyPath: key] = false; return }
        Task {
            let isAllowed = await Alerts.shared.allow()
            (preferences[keyPath: key], isRefused) = (isAllowed, !isAllowed)
        }
    }

    private func eraseRecords() {
        let alert = NSAlert()
        alert.messageText = say("Hapus semua catatan?", "Delete all records?")
        alert.informativeText = say("Riwayat 24 jam, ringkasan mingguan, dan semua rekaman sesi akan hilang dan tidak bisa dikembalikan. Pencatatan yang menyala mulai lagi dari kosong.",
                                    "The 24-hour history, weekly summary and all session recordings will be gone and cannot be brought back. Anything still turned on starts again from empty.")
        alert.addButton(withTitle: say("Hapus", "Delete")).hasDestructiveAction = true
        // macOS hanya memasangkan Esc dengan tombol bertulisan "Cancel".
        alert.addButton(withTitle: say("Batal", "Cancel")).keyEquivalent = "\u{1b}"
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            await monitor.eraseRecords()
            isErased = true
        }
    }

    private func setLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            problem = nil
        } catch {
            problem = say("macOS menolak: \(error.localizedDescription)", "macOS refused: \(error.localizedDescription)")
        }
        refreshLogin()
    }

    private func refreshLogin() {
        (opensAtLogin, needsApproval) = (LoginItem.isOn, LoginItem.needsApproval)
    }
}
