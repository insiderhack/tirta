import Foundation

/// Tujuh hari terakhir, siap ditampilkan: tangki, judul, dan perbandingan dengan minggu lalu.
struct WeekReport {
    struct Tank: Identifiable {
        var day: Int
        /// nil bila hari itu tidak tercatat. Tidak pernah ditampilkan sebagai nol.
        var record: DayRecord?
        /// Lama sibuk di hari yang sama minggu lalu.
        var before: Double?
        var isToday: Bool

        var id: Int { day }
        var date: Date { DayRecord.date(day) }
        var busy: Double { record?.total ?? 0 }
        var name: String { isToday ? say("Hari ini", "Today") : Format.weekday(date, short: false) }
    }

    var tanks: [Tank]
    /// Aplikasi yang paling lama membuat Mac sibuk minggu ini; inilah yang jingga di semua tangki.
    var top: DayRecord.Cause?
    var total: Double
    /// Selisih dengan minggu lalu dalam detik; nil bila belum ada bandingannya.
    var change: Double?
    private var before = 0.0
    var since: Date
    /// Saat ketujuh tangki terisi, dan saat perbandingan mulai muncul.
    var fullOn: Date
    var comparesOn: Date
    var isFull: Bool
    /// Pencatatannya dimatikan di Pengaturan.
    var isOff: Bool

    init(_ book: WeekBook, now: Date = .now, isOff: Bool = false) {
        self.isOff = isOff
        let calendar = Calendar.current, today = DayRecord.key(now)
        func day(_ offset: Int) -> Int { DayRecord.key(calendar.date(byAdding: .day, value: offset, to: DayRecord.date(today))!) }
        since = DayRecord.date(book.since ?? today)
        fullOn = calendar.date(byAdding: .day, value: 6, to: since)!
        comparesOn = calendar.date(byAdding: .day, value: 13, to: since)!
        isFull = (book.since ?? today) <= day(-6)
        tanks = (-6...0).map { offset in
            // Hari ini selalu ada tangkinya, juga pada detik-detik pertama sebelum ada catatan.
            Tank(day: day(offset), record: book[day(offset)] ?? (offset == 0 && !isOff ? DayRecord(day: today) : nil), before: book[day(offset - 7)]?.total, isToday: offset == 0)
        }
        total = tanks.reduce(0) { $0 + $1.busy }

        var causes: [String: DayRecord.Cause] = [:]
        for cause in tanks.compactMap(\.record).flatMap(\.causes) {
            var sum = causes[cause.id] ?? cause
            if causes[cause.id] != nil { for hour in 0..<24 { sum.hours[hour] += cause.hours[hour] } }
            causes[cause.id] = sum
        }
        top = causes.values.max { ($0.total, $1.id) < ($1.total, $0.id) }

        guard (book.since ?? today) <= day(-13) else { return }
        // Hanya hari yang tercatat di kedua minggu. Hari ini belum selesai, jadi dibandingkan sampai jam yang sama.
        var pairs = 0, mine = 0.0
        for (index, tank) in tanks.enumerated() {
            guard let record = tank.record, let old = book[day(index - 13)] else { continue }
            pairs += 1
            mine += record.total
            if tank.isToday {
                let parts = calendar.dateComponents([.hour, .minute], from: now)
                before += old.busy[..<parts.hour!].reduce(0, +) + old.busy[parts.hour!] * Double(parts.minute!) / 60
            } else { before += old.total }
        }
        if pairs >= 4 { change = mine - before }
    }

    /// Hari yang dirinci: pilihan pengguna, atau yang terakhir tercatat.
    func chosen(_ day: Int?) -> Tank { tanks.first { $0.day == day && $0.record != nil } ?? tanks.last { $0.record != nil } ?? tanks[6] }

    /// Beda di bawah setengah jam atau sepersepuluh minggu lalu belum berarti apa-apa.
    private var isUsual: Bool { change.map { abs($0) < max(1800, before * 0.1) } ?? true }

    /// Bagian sebelum koma tampil besar, sesudahnya menyusul lebih ringan; sama dengan judul lain.
    var title: String {
        if isOff { return say("Catatan mingguan dimatikan", "Weekly notes are turned off") }
        guard isFull else { return say("Catatan mingguan baru dimulai", "Weekly notes have just started") }
        let cause = top.map { say(", terutama karena \($0.name)", ", mostly because of \($0.name)") } ?? ""
        guard total >= 60 else { return say("Minggu ini santai terus", "A relaxed week") }
        guard let change else { return say("Minggu ini sibuk \(Format.lasting(total, short: true))", "Busy for \(Format.lasting(total, short: true)) this week") + cause }
        if isUsual { return say("Minggu ini seperti biasa", "A week like any other") + cause }
        return (change > 0 ? say("Minggu ini lebih sibuk", "A busier week") : say("Minggu ini lebih santai", "A calmer week")) + cause
    }

    /// `strong` = yang dicetak tebal.
    var detail: (before: String, strong: String, after: String) {
        if isOff { return (say("Nyalakan supaya Tirta mencatat lama sibuk Mac Anda setiap hari.", "Turn them on and Tirta records how long your Mac is busy each day."), "", "") }
        guard isFull else {
            let days = tanks.count { $0.record != nil }
            return (say("Sibuk ", "Busy for "), Format.lasting(total),
                    say((days == 1 ? " sejauh ini" : " dalam \(days) hari") + ". Perbandingan dengan minggu lalu muncul mulai \(Format.day(comparesOn)).",
                        days == 1 ? " so far today. A comparison with last week appears from \(Format.day(comparesOn))." : " over \(days) days. A comparison with last week appears from \(Format.day(comparesOn))."))
        }
        guard let change else {
            // Totalnya sudah ada di judul.
            return (say("Rata-rata ", "About "), Format.lasting(total / Double(max(tanks.count { $0.record != nil }, 1))),
                    say(" sehari", " a day") + (comparesOn > .now ? say(". Perbandingan dengan minggu lalu muncul mulai \(Format.day(comparesOn)).", ". A comparison with last week appears from \(Format.day(comparesOn)).") : ""))
        }
        let gap = Format.lasting(abs(change))
        return (say("Sibuk selama ", "Busy for "), Format.lasting(total),
                abs(change) < 60 ? say(", sama dengan minggu lalu", ", the same as last week")
                    : change > 0 ? say(", \(gap) lebih lama dari minggu lalu", ", \(gap) more than last week")
                    : say(", \(gap) lebih singkat dari minggu lalu", ", \(gap) less than last week"))
    }

    /// Batas atas tangki dalam detik, dibulatkan supaya garis skalanya mudah dibaca.
    var scale: Double {
        let most = max(tanks.map(\.busy).max() ?? 0, tanks.compactMap(\.before).max() ?? 0) / 3600
        return ([1, 2, 4, 8, 12, 16, 24].first { $0 >= most * 1.05 } ?? 24) * 3600
    }
}

extension DayRecord.Event {
    var title: String {
        switch kind {
        case .memory: say("Memori hampir habis", "Memory almost full") + (app.map { say(", terbesar \($0)", ", mostly \($0)") } ?? "")
        case .heat: peak.map { say("Mac kepanasan, \(Int($0.rounded()))°", "Mac overheated, \(Int($0.rounded()))°") } ?? say("Mac kepanasan", "Mac overheated")
        }
    }
}

extension Format {
    /// "6 jam 30 menit"; `short` membulatkan ke jam bila sudah sepuluh jam lebih.
    static func lasting(_ seconds: Double, short: Bool = false) -> String {
        let minutes = Int((seconds / 60).rounded()), hours = minutes / 60, rest = minutes % 60
        func hour(_ count: Int) -> String { say("\(count) jam", count == 1 ? "1 hour" : "\(count) hours") }
        func minute(_ count: Int) -> String { say("\(count) menit", count == 1 ? "1 minute" : "\(count) minutes") }
        if hours == 0 { return minute(minutes) }
        if short, hours >= 10 { return hour(Int((seconds / 3600).rounded())) }
        return rest == 0 ? hour(hours) : hour(hours) + " " + minute(rest)
    }
    /// Untuk papan angka: "6,5 jam" atau "25 menit".
    static func plate(_ seconds: Double) -> String {
        guard seconds >= 3570 else { return "\(Int((seconds / 60).rounded())) " + say("menit", "min") }
        let hours = (seconds / 360).rounded() / 10
        return String(format: hours.truncatingRemainder(dividingBy: 1) == 0 ? "%.0f" : "%.1f", locale: Preferences.shared.locale, hours) + say(" jam", " h")
    }
    /// "Selasa" atau "Sel".
    static func weekday(_ date: Date, short: Bool) -> String {
        date.formatted(Date.FormatStyle().weekday(short ? .abbreviated : .wide).locale(Preferences.shared.locale))
    }
    /// "4 Januari".
    static func day(_ date: Date) -> String { date.formatted(Date.FormatStyle().day().month(.wide).locale(Preferences.shared.locale)) }
    /// "Selasa, 29 Des".
    static func longDay(_ date: Date) -> String { weekday(date, short: false) + ", " + date.formatted(Date.FormatStyle().day().month(.abbreviated).locale(Preferences.shared.locale)) }
}
