import Foundation

/// Menyimpulkan kondisi Mac dalam satu kalimat, dari yang paling mendesak.
struct Verdict {
    /// Pemakaian CPU yang mulai disebut sibuk.
    static let busy = 0.35
    /// Laju memori ke disk yang mulai terasa lambat, byte per detik.
    static let swapping = 10e6

    enum Kind { case measuring, memory, swap, heat, battery, full, storage, busy, rise, background, calm }
    private(set) var kind = Kind.calm
    var title: String
    var symbol: String
    /// Aplikasi yang disorot secara otomatis.
    var suspect: AppUsage?
    var suspectLabel = say("Paling aktif", "Most active")

    /// `isPast` = keadaan di halaman 24 jam. Kalimatnya menyambung waktu yang ditulis di depannya: "Kemarin 21.13, Mac Anda sibuk".
    init(_ frame: Frame, isPast: Bool = false) {
        /// Kalimat untuk sekarang, atau untuk masa lalu.
        func tell(_ now: String, _ past: String) -> String { isPast ? past : now }
        let now = frame.now
        let busiest = frame.list.apps.max { $0.cpu < $1.cpu }
        let largest = frame.list.apps.max { $0.memory < $1.memory }
        suspect = busiest

        guard frame.isReady else {
            (title, symbol, suspect, kind) = (say("Mengukur Mac Anda", "Measuring your Mac"), "hourglass", nil, .measuring)
            return
        }
        // Hanya menyebut nama bila satu aplikasi memang memakai porsi besar.
        let cause = busiest.flatMap { $0.cpu > frame.recentCPU * 0.35 ? say(", terutama karena \($0.name)", ", mostly because of \($0.name)") : nil } ?? ""

        if now.memory.pressure != .normal {
            kind = .memory
            title = tell(say("Memori hampir habis", "Memory is almost full"), say("memori hampir habis", "memory was almost full")) + (largest.map { say(", terbesar dipakai \($0.name)", ", mostly used by \($0.name)") } ?? "")
            symbol = "exclamationmark.triangle.fill"
            (suspect, suspectLabel) = (largest, say("Pemakai memori terbesar", "Using the most memory"))
        } else if frame.recentSwapOut > Self.swapping {
            kind = .swap
            title = tell(say("Memori sedang dipindah ke disk", "Memory is moving to disk"), say("memori dipindah ke disk", "memory was moving to disk"))
                + (largest.map { say(", terbesar dipakai \($0.name)", ", mostly used by \($0.name)") } ?? "")
            symbol = "arrow.left.arrow.right.circle.fill"
            (suspect, suspectLabel) = (largest, say("Pemakai memori terbesar", "Using the most memory"))
        } else if now.thermal.isThrottling {
            kind = .heat
            (title, symbol) = (tell(say("Mac Anda kepanasan", "Your Mac is overheating"), say("Mac Anda kepanasan", "your Mac was overheating")) + cause, "thermometer.high")
        } else if let battery = now.power.battery, !battery.isPlugged, battery.level <= 0.1 {
            kind = .battery
            let level = Format.percent(battery.level)
            (title, symbol) = (tell(say("Baterai tinggal \(level), segera isi daya", "Battery down to \(level), plug in soon"),
                                    say("baterai tinggal \(level)", "the battery was down to \(level)")), "battery.25percent")
        } else if max(frame.recentCPU, frame.recentLoad) > 0.8 {
            kind = .full
            (title, symbol) = (tell(say("CPU hampir penuh", "CPU is almost maxed out"), say("CPU hampir penuh", "the CPU was almost maxed out")) + cause, "exclamationmark.triangle.fill")
        } else if now.storage.total > 0, now.storage.fraction > 0.9 {
            kind = .storage
            let free = Format.storage(now.storage.free)
            title = tell(say("Penyimpanan hampir penuh, sisa \(free)", "Storage is almost full, \(free) left"),
                         say("penyimpanan hampir penuh, sisa \(free)", "storage was almost full, \(free) left"))
            symbol = "exclamationmark.triangle.fill"
        } else if frame.recentLoad > Self.busy {
            kind = .busy
            (title, symbol) = (tell(say("Mac Anda sedang sibuk", "Your Mac is busy"), say("Mac Anda sibuk", "your Mac was busy")) + cause, "flame.fill")
        } else if let rise = frame.rise, let app = frame.list.apps.first(where: { $0.id == rise.id }) {
            kind = .rise
            let (bytes, hours) = (Format.memory(rise.bytes), Format.hours(rise.seconds))
            title = say("Mac Anda santai, tapi memori \(rise.name) terus naik, \(bytes) dalam \(hours)",
                        tell("Your Mac is relaxed, but \(rise.name) keeps using more memory, \(bytes) in \(hours)",
                             "your Mac was relaxed, but \(rise.name) kept using more memory, \(bytes) in \(hours)"))
            symbol = "chart.line.uptrend.xyaxis"
            (suspect, suspectLabel) = (app, say("Memorinya terus naik", "Memory keeps rising"))
        } else if frame.recentCPU > Self.busy {
            kind = .background
            // Hanya core hemat yang sibuk, dan itu memang tempat kerja latar.
            (title, symbol) = (say("Mac Anda santai, hanya ada kerja latar", tell("Your Mac is relaxed, just background work", "your Mac was relaxed, just background work")), "checkmark.circle.fill")
        } else {
            (title, symbol) = (say("Mac Anda santai", tell("Your Mac is relaxed", "your Mac was relaxed")), "checkmark.circle.fill")
        }
    }
}

extension Verdict {
    /// Berubah hanya bila kesimpulannya benar-benar lain, bukan saat angkanya bergerak atau bahasanya diganti.
    var key: String { "\(kind)|\(suspect?.id ?? "")" }
    var isUrgent: Bool { [.memory, .heat, .battery].contains(kind) }
}

/// Menahan judul sampai keadaan barunya bertahan sesaat, supaya kalimatnya tidak bolak-balik. Yang gawat langsung tampil.
struct VerdictHold {
    static let wait = Duration.seconds(3)
    /// Kalau penyebabnya terus berganti, judulnya tetap menyusul setelah selama ini.
    static let longest = Duration.seconds(9)
    private var shown: Verdict?
    private var pending: (key: String, since: ContinuousClock.Instant, first: ContinuousClock.Instant)?

    mutating func reset() { (shown, pending) = (nil, nil) }

    mutating func update(_ next: Verdict, _ apps: [AppUsage], _ now: ContinuousClock.Instant = .now) -> Verdict {
        func accept() -> Verdict {
            (shown, pending) = (next, nil)
            return next
        }
        guard var old = shown, old.key != next.key, !next.isUrgent, old.kind != .measuring, next.kind != .measuring else { return accept() }
        // Aplikasi yang disebut sudah tidak ada: tidak ada gunanya ditahan.
        if let suspect = old.suspect {
            guard let app = apps.first(where: { $0.id == suspect.id }) else { return accept() }
            old.suspect = app
        }
        if let waiting = pending {
            if now - waiting.first >= Self.longest || waiting.key == next.key && now - waiting.since >= Self.wait { return accept() }
            if waiting.key != next.key { pending = (next.key, now, waiting.first) }
        } else { pending = (next.key, now, now) }
        shown = old
        return old
    }
}
