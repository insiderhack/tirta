import Foundation
import Observation

/// Menjaga catatan harian: diisi terus selama Tirta menyala, ditulis ke disk sesekali, dan hanya ada di Mac ini.
@MainActor @Observable
final class WeekLog {
    static let shared = WeekLog(URL.applicationSupportDirectory.appending(path: (Bundle.main.bundleIdentifier ?? "Tirta") + "/Week", directoryHint: .isDirectory))

    private(set) var book = WeekBook()
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var saved: ContinuousClock.Instant?
    /// Berkasnya ditulis dan dihapus bergiliran, supaya tulisan yang terlambat tidak menghidupkan lagi yang sudah dihapus.
    @ObservationIgnored private let desk = DispatchQueue(label: "Tirta catatan mingguan", qos: .utility)
    /// Catatan yang datang selama berkasnya masih dibaca.
    @ObservationIgnored private var early: [(Moment, [AppUsage])]? = []

    init(_ folder: URL) { file = folder.appending(path: "days.json") }

    /// Membaca catatan lama, lalu menambal yang terlewat dari riwayat 24 jam. Karena itu dua hari pertama
    /// langsung terisi, dan catatan yang belum sempat ditulis saat Mac mati mendadak tidak hilang.
    func start(_ history: HistoryStore = .shared) {
        early = []
        Task {
            // Sisa dari sebelum dimatikan, misalnya kalau Tirta berhenti mendadak saat itu.
            guard Preferences.shared.keepsWeek else { erase(); return }
            let file = file
            let read = await Task.detached { Self.read(file) }.value
            // Yang sudah dihitung tidak perlu dibaca lagi. Biasanya tinggal beberapa menit terakhir sebelum Tirta ditutup.
            let now = Date.now.timeIntervalSince1970
            let past = await history.load(now: now, span: min(max(now - (read?.last ?? 0), 0), HistoryStore.span))
            let ready = await Task.detached {
                var book = read ?? WeekBook()
                for moment in past.moments { book.add(moment, apps: past.apps(moment)) }
                return book
            }.value
            guard Preferences.shared.keepsWeek else { early = nil; return }
            // Kosong berarti catatannya dihapus selama dibaca, jadi isi lamanya tidak boleh kembali.
            guard early != nil else { return }
            book = ready
            // Bisa saja sudah ikut terbaca dari riwayat, kecuali catatan lamanya bertanggal masa depan karena jam Mac sempat salah.
            let wentBack = early?.last.map { $0.0.t < book.last } ?? false
            early?.forEach { book.add($0.0, apps: $0.1, isLive: wentBack) }
            early = nil
            save()
        }
    }

    func add(_ moment: Moment, apps: [AppUsage]) {
        guard Preferences.shared.keepsWeek else { return }
        if early != nil { early!.append((moment, apps)); return }
        book.add(moment, apps: apps, isLive: true)
        if saved.map({ .now - $0 > .seconds(300) }) ?? true { save() }
    }

    private func save() {
        saved = .now
        let book = book, file = file
        desk.async { Self.write(book, file) }
    }

    /// Dipanggil saat Tirta ditutup.
    func flush() { if early == nil, Preferences.shared.keepsWeek { desk.sync { Self.write(book, file) } } }

    /// Mematikan catatan mingguan sekaligus menghapusnya.
    func erase() {
        (book, early) = (WeekBook(), nil)
        desk.sync {
            try? FileManager.default.removeItem(at: file)
            Aside.erase(file)
            // Hanya berhasil kalau sudah kosong.
            rmdir(file.deletingLastPathComponent().path)
        }
    }

    /// Berkas yang rusak disisihkan, dan hari yang masih utuh tetap dipakai.
    private nonisolated static func read(_ file: URL) -> WeekBook? {
        Aside.tidy(file)
        guard let data = try? Data(contentsOf: file) else { return nil }
        var book = try? JSONDecoder().decode(WeekBook.self, from: data)
        if book?.mend() != true { Aside.keep(file) }
        return book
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

/// Berkas yang rusak tidak ditimpa, tetapi dipindah ke sebelahnya: "days.json" menjadi "days.rusak.json".
/// Isinya sama pribadinya dengan catatan biasa, jadi ikut terhapus bersamanya, dan paling lama disimpan dua minggu.
enum Aside {
    private static func place(_ file: URL) -> URL { file.deletingPathExtension().appendingPathExtension("rusak.json") }
    static func erase(_ file: URL) { try? FileManager.default.removeItem(at: place(file)) }

    static func keep(_ file: URL) {
        erase(file)
        var kept = place(file)
        try? FileManager.default.moveItem(at: file, to: kept)
        // Umurnya dihitung sejak disisihkan.
        var values = URLResourceValues()
        values.contentModificationDate = .now
        try? kept.setResourceValues(values)
    }

    static func tidy(_ file: URL) {
        guard let date = try? FileManager.default.attributesOfItem(atPath: place(file).path)[.modificationDate] as? Date else { return }
        if abs(date.timeIntervalSinceNow) > Double(WeekBook.kept) * 86_400 { erase(file) }
    }
}
