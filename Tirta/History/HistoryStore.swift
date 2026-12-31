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

    /// Berkas yang rusak bisa berisi angka yang mustahil, dan itu menghentikan app saat ditampilkan.
    var isSound: Bool {
        func fits(_ values: [Double], _ most: Double, from least: Double = 0) -> Bool { values.allSatisfy { $0 >= least && $0 <= most } }
        let most: UInt64 = 1 << 50, share = 1000.0, rate = 1e15
        return memory.count == 6 && memory.allSatisfy { $0 <= most } && memory[5] > 0
            && flow.count == 4 && fits(flow, rate) && storage.count == 2 && storage.allSatisfy { (0...(1 << 60)).contains($0) }
            && fits([cpu, gpu ?? 0] + threads, share) && (0...threads.count).contains(fast ?? 0) && fits(swapping ?? [], rate)
            && fits([heat ?? 0], 1000, from: -1000) && fits(fans + [watts ?? 0], 1e6) && fits(battery ?? [], 1e6, from: -1)
            && fits(rest ?? [], Double(most)) && apps.allSatisfy { fits([$0.c], share) && $0.m <= most && fits($0.d ?? [], rate) }
    }
}

/// Memastikan jam Mac tidak baru saja berubah, dengan membandingkannya dengan jam yang tidak bisa diubah siapa pun.
/// Jam yang salah biasanya dibetulkan lagi, jadi selama itu tidak ada catatan yang boleh dihapus karena tanggalnya.
struct ClockWatch {
    static let settling = Duration.seconds(3600)
    private var start: (time: Double, instant: ContinuousClock.Instant)?

    /// `time` = detik sejak 1970 menurut jam Mac. Tidur tidak dihitung sebagai perubahan.
    mutating func isSettled(_ time: Double, _ now: ContinuousClock.Instant) -> Bool {
        guard let start, abs((time - start.time) - (now - start.instant) / .seconds(1)) < 60 else {
            start = (time, now)
            return false
        }
        return now - start.instant >= Self.settling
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

    static let shared = HistoryStore(URL.applicationSupportDirectory.appending(path: (Bundle.main.bundleIdentifier ?? "Tirta") + "/History", directoryHint: .isDirectory)) {
        UserDefaults.standard.object(forKey: "keepsHistory") as? Bool ?? true
    }
    static let span = 86_400.0, pace = 10.0
    /// Catatan ditulis bersama-sama tiap menit, supaya disk tidak dibangunkan terus.
    private static let batch = 6
    /// Selama gagal ditulis, misalnya karena disk penuh, catatan satu jam terakhir tetap ditunggu di memori.
    private static let most = 360

    private let folder: URL
    /// Ditanyakan lagi tepat sebelum menyimpan. Pilihannya bisa saja dimatikan selama sensornya dibaca, dan catatan yang
    /// menyusul setelah penghapusan tidak akan pernah dibersihkan.
    private let isKept: @Sendable () -> Bool
    private var pending: [Moment] = []
    /// Catatan baru sejak penulisan terakhir dicoba.
    private var fresh = 0
    private var hour = -1
    /// Berkas yang selalu boleh disimpan, dua kali kebutuhan. Lebih dari ini yang tertua dibuang walau jamnya belum dipastikan,
    /// supaya catatan tidak menumpuk pada Mac yang selalu dinyalakan sebentar.
    private static let spare = 48
    /// Jam terakhir berkas lama dibersihkan.
    private var pruned = -1
    private var clock = ClockWatch()
    private var isSettled = false
    /// Aplikasi yang sudah diperkenalkan di berkas jam ini.
    private var introduced: Set<Int> = []
    private var numbers: [Name: Int] = [:]
    private var names: [Name] = []

    init(_ folder: URL, isKept: @escaping @Sendable () -> Bool = { true }) { (self.folder, self.isKept) = (folder, isKept) }

    /// `apps` = aplikasi yang tercatat beserta namanya; nomornya ditentukan di sini.
    func add(_ moment: Moment, apps: [AppUsage], at instant: ContinuousClock.Instant = .now) {
        guard isKept() else { return }
        isSettled = clock.isSettled(moment.t, instant)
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
        fresh += 1
        if fresh >= Self.batch { flush() }
    }

    func flush() {
        guard isKept() else { return erase() }
        fresh = 0
        guard let last = pending.last else { return }
        let encoder = JSONEncoder()
        // Nama aplikasi yang dipakai termasuk hal pribadi, jadi hanya bisa dibaca pemilik akun.
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Riwayatnya hanya berguna sehari dan hanya untuk Mac ini, jadi tidak ikut Time Machine.
        var place = folder, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? place.setResourceValues(values)
        while let first = pending.first {
            let now = Int(first.t / 3600), chunk = pending.prefix { Int($0.t / 3600) == now }
            var data = Data()
            if now != hour {
                (hour, introduced) = (now, [])
                // Berkasnya mungkin sudah ada dan baris terakhirnya terpotong; jangan sampai baris ini ikut menempel di sana.
                data.append(10)
            }
            for moment in chunk {
                for app in moment.apps where introduced.insert(app.i).inserted {
                    if let line = try? encoder.encode(Entry(i: app.i, name: names[app.i])) { data += line + [10] }
                }
                if let line = try? encoder.encode(moment) { data += line + [10] }
            }
            guard Self.append(data, to: folder.appending(path: "\(now).jsonl")) else {
                // Dicoba lagi bersama catatan berikutnya. Nama aplikasinya ikut gagal ditulis, jadi harus diperkenalkan ulang.
                (hour, introduced) = (-1, [])
                pending = pending.suffix(Self.most)
                return
            }
            pending.removeFirst(chunk.count)
        }
        if pruned != hour { prune(around: last.t) }
    }

    /// Menambah di ujung berkas. Kalau gagal, berkasnya kembali seperti semula.
    private static func append(_ data: Data, to file: URL) -> Bool {
        let files = FileManager.default
        guard files.fileExists(atPath: file.path) else {
            if files.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600]) { return true }
            try? files.removeItem(at: file)
            return false
        }
        guard let handle = try? FileHandle(forWritingTo: file) else { return false }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { return false }
        do { try handle.write(contentsOf: data) } catch {
            try? handle.truncate(atOffset: end)
            return false
        }
        return true
    }

    private func files() -> [(hour: Int, url: URL)] {
        let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return all.compactMap { url in
            url.pathExtension == "jsonl" ? Int(url.deletingPathExtension().lastPathComponent).map { ($0, url) } : nil
        }.sorted { $0.0 < $1.0 }
    }

    /// Membuang yang lewat 24 jam, juga yang bertanggal masa depan karena jam Mac sempat salah.
    private func prune(around time: Double) {
        let all = files()
        let old = isSettled ? all.filter { Double($0.hour + 1) * 3600 < time - Self.span || Double($0.hour) * 3600 > time } : all.dropLast(Self.spare)
        for file in old { try? FileManager.default.removeItem(at: file.url) }
        if isSettled { pruned = hour }
    }

    func erase() {
        (pending, fresh) = ([], 0)
        (hour, introduced) = (-1, [])
        for file in files() { try? FileManager.default.removeItem(at: file.url) }
        // Hanya berhasil kalau sudah kosong.
        rmdir(folder.path)
    }

    /// Membaca dari disk. Dipanggil hanya saat dibutuhkan, jadi riwayatnya tidak memenuhi memori.
    /// Setiap berkas bisa dimengerti sendiri, jadi semuanya dibaca bersamaan.
    func load(now: Double = Date().timeIntervalSince1970, span: Double = HistoryStore.span) async -> Archive {
        flush()
        let range = now - span..<now, wanted = files().filter { Double($0.hour + 1) * 3600 > range.lowerBound && Double($0.hour) * 3600 <= now }
        let parts = await withTaskGroup(of: (Int, Archive).self) { group in
            for (index, file) in wanted.enumerated() { group.addTask { (index, Self.read(file.url, range)) } }
            return await group.reduce(into: [Archive](repeating: Archive(), count: wanted.count)) { $0[$1.0] = $1.1 }
        }
        // Nomor aplikasi hanya berlaku di berkasnya sendiri, jadi disamakan dulu.
        var archive = Archive(), numbers: [Name: Int] = [:]
        archive.moments.reserveCapacity(parts.reduce(0) { $0 + $1.moments.count })
        for part in parts {
            let places = part.names.map { name in
                numbers[name] ?? {
                    archive.names.append(name)
                    numbers[name] = archive.names.count - 1
                    return archive.names.count - 1
                }()
            }
            for var moment in part.moments {
                for index in moment.apps.indices { moment.apps[index].i = places[moment.apps[index].i] }
                archive.moments.append(moment)
            }
        }
        archive.moments.sort { $0.t < $1.t }
        return archive
    }

    private static func read(_ file: URL, _ range: Range<Double>) -> Archive {
        guard let data = try? Data(contentsOf: file) else { return Archive() }
        let decoder = JSONDecoder()
        var part = Archive(), places: [Int: Int] = [:]
        // Baris terakhir bisa terpotong kalau Mac mati mendadak; baris yang rusak dilewati saja.
        for line in data.split(separator: 10) {
            if introduces(line) {
                guard let entry = try? decoder.decode(Entry.self, from: line) else { continue }
                part.names.append(entry.name)
                places[entry.i] = part.names.count - 1
            } else if var moment = try? decoder.decode(Moment.self, from: line), moment.t > range.lowerBound, moment.t <= range.upperBound, moment.isSound {
                moment.apps = moment.apps.compactMap { app in
                    places[app.i].map { .init(i: $0, c: app.c, m: app.m, p: app.p, d: app.d) }
                }
                part.moments.append(moment)
            }
        }
        return part
    }

    /// Apakah barisnya memperkenalkan aplikasi. Terlihat dari kunci pertamanya, karena catatan tidak punya kunci "i" maupun "name".
    private static func introduces(_ line: Data.SubSequence) -> Bool {
        line.starts(with: Array("{\"i\"".utf8)) || line.starts(with: Array("{\"na".utf8))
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
    /// Diukur dengan jam yang tidak ikut berubah saat jam Mac dibetulkan.
    private var opened: ContinuousClock.Instant?

    /// Apakah pembacaan berikutnya menutup catatan, jadi daftar aplikasinya perlu ikut dibaca.
    func isDue(interval: Double, at instant: ContinuousClock.Instant = .now) -> Bool {
        opened.map { instant - $0 >= .seconds(HistoryStore.pace - interval / 2) } ?? false
    }

    mutating func add(_ snapshot: Snapshot, _ now: Date, closing: Bool, at instant: ContinuousClock.Instant = .now) -> (Moment, [AppUsage])? {
        if opened == nil { opened = instant }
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
        defer { (sums, count, apps, lists, opened) = (nil, 0, [:], 0, instant) }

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
