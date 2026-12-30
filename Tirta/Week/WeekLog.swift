import Foundation
import Observation

/// Menjaga catatan harian: diisi terus selama Tirta menyala, ditulis ke disk sesekali, dan hanya ada di Mac ini.
@MainActor @Observable
final class WeekLog {
    static let shared = WeekLog(URL.applicationSupportDirectory.appending(path: (Bundle.main.bundleIdentifier ?? "Tirta") + "/Week", directoryHint: .isDirectory))

    private(set) var book = WeekBook()
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var saved = Date.distantPast
    /// Catatan yang datang selama berkasnya masih dibaca.
    @ObservationIgnored private var early: [(Moment, [AppUsage])]? = []

    init(_ folder: URL) { file = folder.appending(path: "days.json") }

    /// Membaca catatan lama, lalu menambal yang terlewat dari riwayat 24 jam. Karena itu dua hari pertama
    /// langsung terisi, dan catatan yang belum sempat ditulis saat Mac mati mendadak tidak hilang.
    func start(_ history: HistoryStore = .shared) {
        early = []
        Task {
            guard Preferences.shared.keepsWeek else { early = nil; return }
            let file = file
            let read = await Task.detached { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(WeekBook.self, from: $0) } }.value
            let past = await history.load()
            let ready = await Task.detached {
                var book = read ?? WeekBook()
                for moment in past.moments { book.add(moment, apps: past.apps(moment)) }
                return book
            }.value
            guard Preferences.shared.keepsWeek else { early = nil; return }
            book = ready
            early?.forEach { book.add($0.0, apps: $0.1) }
            early = nil
            save()
        }
    }

    func add(_ moment: Moment, apps: [AppUsage]) {
        guard Preferences.shared.keepsWeek else { return }
        if early != nil { early!.append((moment, apps)); return }
        book.add(moment, apps: apps)
        if Date.now.timeIntervalSince(saved) > 300 { save() }
    }

    private func save() {
        saved = .now
        let book = book, file = file
        Task.detached(priority: .utility) { Self.write(book, file) }
    }

    /// Dipanggil saat Tirta ditutup.
    func flush() { if early == nil, Preferences.shared.keepsWeek { Self.write(book, file) } }

    /// Mematikan catatan mingguan sekaligus menghapusnya.
    func erase() {
        (book, early) = (WeekBook(), nil)
        try? FileManager.default.removeItem(at: file)
    }

    private nonisolated static func write(_ book: WeekBook, _ file: URL) {
        guard let data = try? JSONEncoder().encode(book) else { return }
        // Perlakuannya sama dengan riwayat 24 jam: hanya bisa dibaca pemilik akun, dan tidak ikut Time Machine.
        var folder = file.deletingLastPathComponent(), values = URLResourceValues()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        try? data.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

extension HistoryStore.Archive {
    /// Aplikasi pada satu catatan, lengkap dengan namanya.
    func apps(_ moment: Moment) -> [AppUsage] {
        moment.apps.map { app in
            AppUsage(id: names[app.i].id, name: names[app.i].name, path: names[app.i].path, cpu: app.c, memory: app.m, processes: app.p)
        }
    }
}
