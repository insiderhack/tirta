import Foundation

/// Rata-rata keadaan Mac selama 10 detik. Nama kuncinya pendek karena ditulis ribuan kali.
struct Moment: Codable, Sendable {
    struct App: Codable, Sendable {
        /// Nomor aplikasi di `HistoryStore.Name`.
        var i: Int
        var c: Double
        var m: UInt64
        var p: Int
        /// Baca dan tulis disk; tidak ditulis kalau diam.
        var d: [Double]?
    }
    /// Detik sejak 1970.
    var t: Double
    var cpu = 0.0
    var threads: [Double] = []
    var fast: Int?
    /// App, wired, terkompresi, cache, swap, total.
    var memory: [UInt64] = []
    var pressure = 0
    /// Baca dari dan pindah ke disk; tidak ditulis kalau diam.
    var swapping: [Double]?
    var gpu: Double?
    /// Unduh, unggah, baca, tulis.
    var flow: [Double] = []
    /// Total dan sisa penyimpanan.
    var storage: [Int64] = []
    var heat: Double?
    var throttled = false
    /// Putaran dan batas setiap kipas, berurutan.
    var fans: [Double] = []
    var watts: Double?
    var whole = false
    /// Isi baterai, mengisi, dicolok, sisa menit (-1 = tidak diketahui).
    var battery: [Double]?
    var apps: [App] = []
    /// CPU, memori, dan jumlah aplikasi yang tidak masuk `apps`.
    var rest: [Double]?

    var usage: CPUUsage { CPUUsage(total: cpu, threads: threads, fastCount: fast) }

    private enum CodingKeys: String, CodingKey {
        case t, cpu = "c", threads = "n", memory = "m", pressure = "p", gpu = "g", flow = "f", storage = "s", heat = "h"
        case throttled = "x", fans = "k", watts = "w", whole = "l", battery = "b", apps = "a", rest = "r", fast = "q", swapping = "z"
    }
}

/// Riwayat 24 jam terakhir, hanya di Mac ini. Satu berkas per jam berisi baris JSON; yang lewat 24 jam dihapus.
actor HistoryStore {
    struct Name: Codable, Hashable, Sendable {
        var id: String, name: String, path: String?
    }
    struct Archive: Sendable {
        var moments: [Moment] = []
        var names: [Name] = []
    }
    /// Baris yang memperkenalkan nomor aplikasi. Nomor yang sama boleh diperkenalkan ulang; yang terakhir berlaku.
    private struct Entry: Codable { var i: Int; var name: Name }

    static let shared = HistoryStore(URL.applicationSupportDirectory.appending(path: (Bundle.main.bundleIdentifier ?? "Tirta") + "/History", directoryHint: .isDirectory))
    static let span = 86_400.0, pace = 10.0
    /// Catatan ditulis bersama-sama tiap menit, supaya disk tidak dibangunkan terus.
    private static let batch = 6

    private let folder: URL
    private var pending: [Moment] = []
    private var hour = -1
    /// Aplikasi yang sudah diperkenalkan di berkas jam ini.
    private var introduced: Set<Int> = []
    private var numbers: [Name: Int] = [:]
    private var names: [Name] = []

    init(_ folder: URL) { self.folder = folder }

    /// `apps` = aplikasi yang tercatat beserta namanya; nomornya ditentukan di sini.
    func add(_ moment: Moment, apps: [AppUsage]) {
        var moment = moment
        moment.apps = apps.map { app in
            let name = Name(id: app.id, name: app.name, path: app.path)
            let number = numbers[name] ?? {
                names.append(name)
                numbers[name] = names.count - 1
                return names.count - 1
            }()
            return .init(i: number, c: (app.cpu * 10_000).rounded() / 10_000, m: app.memory, p: app.processes,
                         d: app.disk.incoming + app.disk.outgoing < 1000 ? nil : [app.disk.incoming.rounded(), app.disk.outgoing.rounded()])
        }
        pending.append(moment)
        if pending.count >= Self.batch { flush() }
    }

    func flush() {
        guard !pending.isEmpty else { return }
        let encoder = JSONEncoder(), files = FileManager.default
        var chunks: [(hour: Int, data: Data)] = []
        for moment in pending {
            let now = Int(moment.t / 3600)
            var data = Data()
            if now != hour {
                (hour, introduced) = (now, [])
                prune(before: moment.t - Self.span)
                // Berkasnya mungkin sudah ada dan baris terakhirnya terpotong; jangan sampai baris ini ikut menempel di sana.
                data.append(10)
            }
            for app in moment.apps where introduced.insert(app.i).inserted {
                if let line = try? encoder.encode(Entry(i: app.i, name: names[app.i])) { data += line + [10] }
            }
            if let line = try? encoder.encode(moment) { data += line + [10] }
            if chunks.last?.hour == now { chunks[chunks.count - 1].data += data } else { chunks.append((now, data)) }
        }
        pending = []
        // Nama aplikasi yang dipakai termasuk hal pribadi, jadi hanya bisa dibaca pemilik akun.
        try? files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Riwayatnya hanya berguna sehari dan hanya untuk Mac ini, jadi tidak ikut Time Machine.
        var place = folder, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? place.setResourceValues(values)
        for chunk in chunks {
            let file = folder.appending(path: "\(chunk.hour).jsonl")
            if let handle = try? FileHandle(forWritingTo: file) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: chunk.data)
            } else {
                files.createFile(atPath: file.path, contents: chunk.data, attributes: [.posixPermissions: 0o600])
            }
        }
    }

    private func files() -> [(hour: Int, url: URL)] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.compactMap { url in
            url.pathExtension == "jsonl" ? Int(url.deletingPathExtension().lastPathComponent).map { ($0, url) } : nil
        }.sorted { $0.0 < $1.0 }
    }

    private func prune(before time: Double) {
        for file in files() where Double(file.hour + 1) * 3600 < time { try? FileManager.default.removeItem(at: file.url) }
    }

    func erase() {
        pending = []
        (hour, introduced) = (-1, [])
        for file in files() { try? FileManager.default.removeItem(at: file.url) }
    }

    /// Membaca semuanya dari disk. Dipanggil hanya saat putar ulang dibuka, jadi riwayatnya tidak memenuhi memori.
    func load(now: Double = Date().timeIntervalSince1970, span: Double = HistoryStore.span) -> Archive {
        flush()
        let decoder = JSONDecoder()
        var archive = Archive(), numbers: [Name: Int] = [:]
        for file in files() where Double(file.hour + 1) * 3600 > now - span {
            guard let data = try? Data(contentsOf: file.url) else { continue }
            var local: [Int: Int] = [:]
            // Baris terakhir bisa terpotong kalau Mac mati mendadak; baris yang rusak dilewati saja.
            for line in data.split(separator: 10) {
                if var moment = try? decoder.decode(Moment.self, from: line) {
                    guard moment.t > now - span, moment.t <= now, moment.memory.count == 6, moment.flow.count == 4, moment.storage.count == 2 else { continue }
                    moment.apps = moment.apps.compactMap { app in
                        local[app.i].map { .init(i: $0, c: app.c, m: app.m, p: app.p, d: app.d) }
                    }
                    archive.moments.append(moment)
                } else if let entry = try? decoder.decode(Entry.self, from: line) {
                    local[entry.i] = numbers[entry.name] ?? {
                        archive.names.append(entry.name)
                        numbers[entry.name] = archive.names.count - 1
                        return archive.names.count - 1
                    }()
                }
            }
        }
        archive.moments.sort { $0.t < $1.t }
        return archive
    }
}

/// Mengumpulkan pembacaan menjadi satu catatan setiap 10 detik.
struct HistoryRecorder {
    /// Aplikasi yang disimpan per catatan: yang paling sibuk dan yang memorinya terbesar.
    private static let kept = 10
    private var sums: Snapshot?
    private var count = 0.0
    private var apps: [String: AppUsage] = [:]
    private var lists = 0.0
    private var opened: Date?

    /// Apakah pembacaan berikutnya menutup catatan, jadi daftar aplikasinya perlu ikut dibaca.
    func isDue(_ now: Date, interval: Double) -> Bool { opened.map { now.timeIntervalSince($0) >= HistoryStore.pace - interval / 2 } ?? false }

    mutating func add(_ snapshot: Snapshot, _ now: Date, closing: Bool) -> (Moment, [AppUsage])? {
        if opened == nil { opened = now }
        count += 1
        var sum = snapshot
        if let old = sums {
            sum.cpu.total += old.cpu.total
            if old.cpu.threads.count == sum.cpu.threads.count { for index in sum.cpu.threads.indices { sum.cpu.threads[index] += old.cpu.threads[index] } }
            sum.gpu = sum.gpu.map { $0 + (old.gpu ?? 0) }
            sum.network.incoming += old.network.incoming
            sum.network.outgoing += old.network.outgoing
            sum.disk.incoming += old.disk.incoming
            sum.disk.outgoing += old.disk.outgoing
            sum.memory.swapping.incoming += old.memory.swapping.incoming
            sum.memory.swapping.outgoing += old.memory.swapping.outgoing
        }
        sums = sum
        if let list = snapshot.apps {
            lists += 1
            for app in list.apps {
                var next = app
                next.cpu += apps[app.id]?.cpu ?? 0
                next.disk.incoming += apps[app.id]?.disk.incoming ?? 0
                next.disk.outgoing += apps[app.id]?.disk.outgoing ?? 0
                apps[app.id] = next
            }
        }
        guard closing else { return nil }
        defer { (sums, count, apps, lists, opened) = (nil, 0, [:], 0, now) }

        func short(_ value: Double) -> Double { (value * 10_000).rounded() / 10_000 }
        let memory = snapshot.memory, battery = snapshot.power.battery
        var moment = Moment(
            t: now.timeIntervalSince1970.rounded(), cpu: short(sum.cpu.total / count), threads: sum.cpu.threads.map { short(min($0 / count, 1)) },
            memory: [memory.app, memory.wired, memory.compressed, memory.cached, memory.swapUsed, memory.total],
            pressure: memory.pressure == .critical ? 2 : memory.pressure == .warning ? 1 : 0, gpu: sum.gpu.map { short($0 / count) },
            flow: [sum.network.incoming, sum.network.outgoing, sum.disk.incoming, sum.disk.outgoing].map { ($0 / count).rounded() },
            storage: [snapshot.storage.total, snapshot.storage.free], heat: snapshot.thermal.celsius.map(short), throttled: snapshot.thermal.isThrottling,
            fans: snapshot.thermal.fans.flatMap { [$0.speed.rounded(), $0.maximum.rounded()] }, watts: snapshot.power.watts.map(short), whole: snapshot.power.isWhole,
            battery: battery.map { [short($0.level), $0.isCharging ? 1 : 0, $0.isPlugged ? 1 : 0, Double($0.minutesLeft ?? -1)] })
        let average = apps.values.map { app in
            var app = app
            app.cpu /= max(lists, 1)
            app.disk.incoming /= max(lists, 1)
            app.disk.outgoing /= max(lists, 1)
            return app
        }
        let busy = average.sorted { $0.cpu > $1.cpu }.prefix(Self.kept), large = average.sorted { $0.memory > $1.memory }.prefix(Self.kept)
        let writers = average.sorted { $0.disk.incoming + $0.disk.outgoing > $1.disk.incoming + $1.disk.outgoing }.prefix(2)
        var seen = Set<String>()
        let kept = (busy + large + writers).filter { seen.insert($0.id).inserted }
        let rest = average.filter { !seen.contains($0.id) }
        moment.fast = snapshot.cpu.fastCount
        if sum.memory.swapping.incoming + sum.memory.swapping.outgoing > 0 {
            moment.swapping = [sum.memory.swapping.incoming, sum.memory.swapping.outgoing].map { ($0 / count).rounded() }
        }
        if !rest.isEmpty { moment.rest = [short(rest.reduce(0) { $0 + $1.cpu }), Double(rest.reduce(0) { $0 + $1.memory }), Double(rest.count)] }
        return (moment, kept)
    }
}
