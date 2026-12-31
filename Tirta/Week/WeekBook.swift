import Foundation

/// Ringkasan satu hari. Cukup kecil untuk disimpan dua minggu: hanya jumlah, tanpa catatan per detik.
struct DayRecord: Codable, Sendable, Equatable {
    /// Aplikasi yang membuat Mac sibuk, dalam detik per jam (0...23).
    struct Cause: Codable, Sendable, Equatable {
        var id: String, name: String, path: String?
        var hours = [Double](repeating: 0, count: 24)
        var total: Double { hours.reduce(0, +) }
    }
    struct Event: Codable, Sendable, Equatable {
        enum Kind: String, Codable, Sendable { case memory, heat }
        var kind: Kind
        var start: Double, end: Double
        var app: String?
        /// Suhu tertinggi selama kejadian.
        var peak: Double?
    }
    /// Memori satu aplikasi hari itu, untuk mengenali kebiasaannya.
    struct Habit: Codable, Sendable, Equatable {
        var sum = 0.0, count = 0.0
        var average: Double { count > 0 ? sum / count : 0 }
    }

    /// Tanggal setempat, misalnya 20261231.
    var day: Int
    /// Detik sibuk di setiap jam.
    var busy = [Double](repeating: 0, count: 24)
    var causes: [Cause] = []
    var events: [Event] = []
    var habits: [String: Habit] = [:]
    /// Lama Tirta mencatat hari itu.
    var recorded = 0.0

    var total: Double { busy.reduce(0, +) }
    var ranked: [Cause] { causes.sorted { $0.total > $1.total } }
    func share(of app: String?) -> Double { causes.first { $0.id == app }?.total ?? 0 }

    /// Berkas yang rusak bisa berisi jam yang kurang atau angka yang mustahil, dan itu menghentikan app saat dihitung.
    var isSound: Bool {
        func fits(_ value: Double, _ most: Double = 1e6) -> Bool { value >= 0 && value <= most }
        func fits(_ hours: [Double]) -> Bool { hours.count == 24 && hours.allSatisfy { fits($0) } }
        return Self.isKey(day) && fits(busy) && fits(recorded) && causes.allSatisfy { fits($0.hours) }
            && events.allSatisfy { fits($0.start, 1e11) && fits($0.end, 1e11) && fits($0.peak ?? 0) }
            && habits.values.allSatisfy { fits($0.sum, 1e20) && fits($0.count) }
    }
    static func isKey(_ day: Int) -> Bool { (1_00_00...9999_12_31).contains(day) && key(date(day)) == day }

    static func key(_ date: Date, _ calendar: Calendar = .current) -> Int {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return parts.year! * 10_000 + parts.month! * 100 + parts.day!
    }
    static func date(_ key: Int, _ calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100, hour: 12)) ?? .now
    }
}

/// Catatan harian dua minggu terakhir, diisi dari setiap catatan 10 detik.
struct WeekBook: Codable, Sendable {
    /// Minggu ini, ditambah hari-hari yang sama minggu lalu.
    static let kept = 14
    /// Sibuk baru dihitung setelah bertahan semenit; jeda sebentar tidak memutusnya. Sama dengan `Episode`.
    static let least = 60.0, gap = 60.0
    /// Kejadian sejenis yang berdekatan dihitung satu kali.
    static let merge = 600.0
    /// Hari lain baru boleh dihapus setelah hari ini tercatat selama ini. Tanggal yang sebentar salah jadi tidak menghapus apa pun.
    static let settling = 3600.0

    /// Hari pertama Tirta mencatat.
    private(set) var since: Int?
    /// Catatan terakhir yang sudah dihitung, jadi riwayat 24 jam bisa dipakai menambal tanpa menghitung dua kali.
    private(set) var last = 0.0
    private(set) var days: [DayRecord] = []

    private struct Beat { var time: Double, app: AppUsage? }
    private struct Run { var start: Double, last: Double, app: String?, peak: Double? }
    /// Yang belum cukup lama untuk disebut sibuk.
    private var waiting: [Beat] = []
    private var isBusy = false, lastBusy = 0.0
    private var runs: [DayRecord.Event.Kind: Run] = [:]

    private enum CodingKeys: String, CodingKey { case since, last, days }

    subscript(day: Int) -> DayRecord? { days.first { $0.day == day } }

    /// Membuang yang rusak. `false` berarti ada yang dibuang.
    mutating func mend() -> Bool {
        let count = days.count, isWhole = (0...1e11).contains(last) && since.map(DayRecord.isKey) ?? true
        days.removeAll { !$0.isSound }
        if !isWhole {
            last = Date.now.timeIntervalSince1970
            since = days.first?.day
        }
        return isWhole && days.count == count
    }

    /// `isLive` = baru saja terjadi, bukan tambalan dari riwayat. Kalau waktunya lebih awal dari yang terakhir, berarti jam Mac baru dibetulkan.
    mutating func add(_ moment: Moment, apps: [AppUsage], isLive: Bool = false) {
        if moment.t <= last {
            guard isLive else { return }
            (waiting, isBusy, lastBusy, runs) = ([], false, 0, [:])
        }
        last = moment.t
        // Satu catatan mewakili 10 detik sebelumnya, jadi harinya dan jamnya dihitung dari awalnya.
        let day = DayRecord.key(Date(timeIntervalSince1970: moment.t - HistoryStore.pace))
        tidy(day)
        let today = open(day)
        days[today].recorded += HistoryStore.pace
        for app in apps where app.path != nil {
            days[today].habits[app.id, default: .init()].sum += Double(app.memory)
            days[today].habits[app.id]!.count += 1
        }

        if moment.usage.load > Verdict.busy {
            if moment.t - lastBusy > Self.gap { (waiting, isBusy) = ([], false) }
            lastBusy = moment.t
            // Aplikasinya hanya disebut bila memang memakai porsi besar, sama dengan kesimpulan di dashboard.
            let cause = apps.max { $0.cpu < $1.cpu }.flatMap { $0.cpu > moment.cpu * 0.35 ? $0 : nil }
            waiting.append(Beat(time: moment.t, app: cause))
            if !isBusy, let first = waiting.first { isBusy = moment.t - first.time + HistoryStore.pace >= Self.least }
            if isBusy {
                waiting.forEach { count($0) }
                waiting = []
            }
        }
        watch(.memory, moment.pressure > 0, moment.t, apps.max { $0.memory < $1.memory }?.name, nil)
        watch(.heat, moment.throttled, moment.t, apps.max { $0.cpu < $1.cpu }?.name, moment.heat)
    }

    /// Letak catatan hari itu; dibuat bila belum ada.
    private mutating func open(_ day: Int) -> Int {
        if let index = days.lastIndex(where: { $0.day == day }) { return index }
        // Hari yang sudah lewat dirapikan: yang terlalu kecil tidak akan pernah ditampilkan.
        for index in days.indices {
            days[index].causes = Array(days[index].ranked.prefix(12))
            if days[index].habits.count > 30 {
                days[index].habits = Dictionary(uniqueKeysWithValues: days[index].habits.sorted { $0.value.sum > $1.value.sum }.prefix(30).map { ($0.key, $0.value) })
            }
        }
        if since == nil { since = day }
        days.append(DayRecord(day: day))
        days.sort { $0.day < $1.day }
        return days.lastIndex { $0.day == day } ?? days.count - 1
    }

    /// Menyisakan dua minggu terakhir. Besok ikut disisakan, karena tanggalnya mundur saat pindah ke zona waktu di barat.
    private mutating func tidy(_ day: Int) {
        if days.count > Self.kept * 3 { days.removeFirst() }
        guard let first = days.first?.day, let last = days.last?.day, first <= day - Self.kept || last > day, (self[day]?.recorded ?? 0) >= Self.settling else { return }
        let calendar = Calendar.current, noon = DayRecord.date(day)
        guard let oldest = calendar.date(byAdding: .day, value: 1 - Self.kept, to: noon).map({ DayRecord.key($0) }),
              let newest = calendar.date(byAdding: .day, value: 1, to: noon).map({ DayRecord.key($0) }) else { return }
        days.removeAll { $0.day < oldest || $0.day > newest }
        if let start = since, start > newest { since = days.first?.day }
    }

    private mutating func count(_ beat: Beat) {
        let date = Date(timeIntervalSince1970: beat.time - HistoryStore.pace)
        let index = open(DayRecord.key(date)), hour = Calendar.current.component(.hour, from: date)
        // Sejam yang terulang karena jamnya dibetulkan tidak boleh melebihi sejam.
        func more(_ seconds: Double) -> Double { min(seconds + HistoryStore.pace, 3600) }
        days[index].busy[hour] = more(days[index].busy[hour])
        guard let app = beat.app else { return }
        if let place = days[index].causes.firstIndex(where: { $0.id == app.id }) {
            days[index].causes[place].hours[hour] = more(days[index].causes[place].hours[hour])
        } else {
            var cause = DayRecord.Cause(id: app.id, name: app.name, path: app.path)
            cause.hours[hour] = HistoryStore.pace
            days[index].causes.append(cause)
        }
    }

    private mutating func watch(_ kind: DayRecord.Event.Kind, _ isBad: Bool, _ time: Double, _ app: String?, _ heat: Double?) {
        if let run = runs[kind], time - run.last > Self.gap { runs[kind] = nil }
        guard isBad else { return }
        var run = runs[kind] ?? Run(start: time - HistoryStore.pace, last: time, app: app, peak: heat)
        run.last = time
        if let heat, heat > run.peak ?? 0 { run.peak = heat }
        runs[kind] = run
        guard time - run.start >= 20 else { return }
        let index = open(DayRecord.key(Date(timeIntervalSince1970: run.start)))
        if let place = days[index].events.lastIndex(where: { $0.kind == kind }), run.start >= days[index].events[place].start,
           run.start - days[index].events[place].end < Self.merge {
            days[index].events[place].end = time
            days[index].events[place].peak = [days[index].events[place].peak, run.peak].compactMap { $0 }.max()
        } else {
            days[index].events.append(.init(kind: kind, start: run.start, end: time, app: run.app, peak: run.peak))
        }
    }

    /// Memori yang biasanya dipakai satu aplikasi: nilai tengah dari rata-rata harian. nil selama kebiasaannya belum dikenal.
    func usualMemory(_ app: String, before day: Int) -> Double? {
        let past = days.filter { $0.day < day }
        guard past.count >= 10 else { return nil }
        // Sekurangnya sepuluh menit terbuka di hari itu.
        let averages = past.compactMap { $0.habits[app] }.filter { $0.count >= 60 }.map(\.average).sorted()
        return averages.count >= 6 ? averages[averages.count / 2] : nil
    }
}
