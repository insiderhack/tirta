import Foundation
import Observation

/// Rekaman satu sesi kerja: hanya angka ringkasnya. Grafiknya memakai riwayat 24 jam.
struct Session: Codable, Identifiable, Equatable, Sendable {
    var start: Double, end: Double
    var name: String?
    /// CPU rata-rata dan tertinggi.
    var cpu = 0.0, peak = 0.0
    var heat: Double?
    /// Daya rata-rata.
    var watts: Double?
    /// Aplikasi yang paling banyak bekerja, bila memang ada yang menonjol.
    var app: String?

    var id: Double { start }
    var seconds: Double { end - start }
    /// Berkas yang rusak bisa berisi angka yang mustahil, dan itu menghentikan app saat ditampilkan.
    var isSound: Bool {
        func fits(_ value: Double, _ most: Double) -> Bool { value >= 0 && value <= most }
        return fits(start, 1e11) && fits(end, 1e11) && fits(seconds, 1e9) && fits(cpu, 1000) && fits(peak, 1000)
            && (heat.map { abs($0) <= 1000 } ?? true) && fits(watts ?? 0, 1e6)
    }
    var title: String { name ?? say("Rekaman ", "Recording, ") + Format.precise(seconds) }
}

/// Merekam sesi dan menyimpan hasilnya sampai dihapus pengguna.
@MainActor @Observable
final class Sessions {
    static let shared = Sessions(URL.applicationSupportDirectory.appending(path: (Bundle.main.bundleIdentifier ?? "Tirta") + "/Sessions", directoryHint: .isDirectory))
    private static let kept = 50

    /// Yang terbaru di depan.
    private(set) var all: [Session]
    /// Terisi selama merekam.
    private(set) var began: Date?
    /// Lamanya diukur dengan jam yang tidak ikut berubah saat jam Mac dibetulkan.
    @ObservationIgnored private var opened = ContinuousClock.now
    @ObservationIgnored private var sums = (count: 0.0, cpu: 0.0, peak: 0.0, watts: 0.0, wattCount: 0.0)
    @ObservationIgnored private var heat: Double?
    @ObservationIgnored private var apps: [String: (name: String, cpu: Double)] = [:]
    @ObservationIgnored private var lists = 0.0
    @ObservationIgnored private let file: URL

    init(_ folder: URL) {
        file = folder.appending(path: "sessions.json")
        Aside.tidy(file)
        guard let data = try? Data(contentsOf: file) else { all = []; return }
        let read = try? JSONDecoder().decode([Session].self, from: data)
        all = read?.filter(\.isSound) ?? []
        if all.count != read?.count {
            Aside.keep(file)
            save()
        }
    }

    func begin() {
        (sums, heat, apps, lists) = ((0, 0, 0, 0, 0), nil, [:], 0)
        (began, opened) = (.now, .now)
    }

    /// Setiap pembacaan sensor; daftar aplikasinya hanya ada sesekali.
    func add(_ snapshot: Snapshot) {
        guard began != nil else { return }
        sums.count += 1
        sums.cpu += snapshot.cpu.total
        sums.peak = max(sums.peak, snapshot.cpu.total)
        if let watts = snapshot.power.watts { (sums.watts, sums.wattCount) = (sums.watts + watts, sums.wattCount + 1) }
        if let now = snapshot.thermal.celsius { heat = max(heat ?? 0, now) }
        guard let list = snapshot.apps else { return }
        lists += 1
        for app in list.apps { apps[app.id] = (app.name, (apps[app.id]?.cpu ?? 0) + app.cpu) }
    }

    @discardableResult
    func finish(at instant: ContinuousClock.Instant = .now) -> Session? {
        guard began != nil else { return nil }
        began = nil
        // Belum ada satu pembacaan pun: tidak ada yang bisa disimpan.
        guard sums.count > 0 else { return nil }
        let average = sums.cpu / sums.count, busiest = apps.values.max { $0.cpu < $1.cpu }
        let end = Date.now.timeIntervalSince1970
        let session = Session(start: end - (instant - opened) / .seconds(1), end: end, cpu: average, peak: sums.peak, heat: heat,
                              watts: sums.wattCount > 0 ? sums.watts / sums.wattCount : nil,
                              app: busiest.flatMap { lists > 0 && $0.cpu / lists > average * 0.35 ? $0.name : nil })
        all = Array(([session] + all).prefix(Self.kept))
        save()
        return session
    }

    func rename(_ session: Session, _ name: String) {
        guard let index = all.firstIndex(where: { $0.id == session.id }) else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        all[index].name = name.isEmpty ? nil : String(name.prefix(60))
        save()
    }

    func remove(_ session: Session) {
        all.removeAll { $0.id == session.id }
        // Rekaman yang dihapus tidak boleh tertinggal di berkas yang disisihkan.
        Aside.erase(file)
        save()
    }

    /// Rekaman yang sedang berjalan ikut dibatalkan.
    func removeAll() {
        (all, began) = ([], nil)
        Aside.erase(file)
        save()
        rmdir(file.deletingLastPathComponent().path)
    }

    private func save() {
        let folder = file.deletingLastPathComponent(), files = FileManager.default
        if all.isEmpty { try? files.removeItem(at: file); return }
        try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let data = try? JSONEncoder().encode(all) else { return }
        try? data.write(to: file, options: .atomic)
        try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

extension Format {
    /// "4 menit 10 detik", untuk rekaman yang sering kali pendek.
    static func precise(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded()), rest = whole % 60
        if whole >= 3600 { return lasting(seconds) }
        let second = say("\(rest) detik", rest == 1 ? "1 second" : "\(rest) seconds")
        return whole < 60 ? second : rest == 0 ? lasting(seconds) : lasting(Double(whole - rest)) + " " + second
    }
    /// "0.04" atau "1.02.33", untuk penghitung yang berjalan.
    static func timer(_ seconds: Double) -> String {
        let whole = max(Int(seconds), 0), mark = say(".", ":")
        let tail = String(format: "%02d", whole % 60)
        return whole < 3600 ? "\(whole / 60)\(mark)\(tail)" : "\(whole / 3600)\(mark)\(String(format: "%02d", whole / 60 % 60))\(mark)\(tail)"
    }
}
