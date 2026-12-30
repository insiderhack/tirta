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

    init(_ frame: Frame) {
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
            title = say("Memori hampir habis", "Memory is almost full") + (largest.map { say(", terbesar dipakai \($0.name)", ", mostly used by \($0.name)") } ?? "")
            symbol = "exclamationmark.triangle.fill"
            (suspect, suspectLabel) = (largest, say("Pemakai memori terbesar", "Using the most memory"))
        } else if frame.recentSwapOut > Self.swapping {
            kind = .swap
            title = say("Memori sedang dipindah ke disk", "Memory is moving to disk")
                + (largest.map { say(", terbesar dipakai \($0.name)", ", mostly used by \($0.name)") } ?? "")
            symbol = "arrow.left.arrow.right.circle.fill"
            (suspect, suspectLabel) = (largest, say("Pemakai memori terbesar", "Using the most memory"))
        } else if now.thermal.isThrottling {
            kind = .heat
            (title, symbol) = (say("Mac Anda kepanasan", "Your Mac is overheating") + cause, "thermometer.high")
        } else if let battery = now.power.battery, !battery.isPlugged, battery.level <= 0.1 {
            kind = .battery
            (title, symbol) = (say("Baterai tinggal \(Format.percent(battery.level)), segera isi daya",
                                    "Battery down to \(Format.percent(battery.level)), plug in soon"), "battery.25percent")
        } else if max(frame.recentCPU, frame.recentLoad) > 0.8 {
            kind = .full
            (title, symbol) = (say("CPU hampir penuh", "CPU is almost maxed out") + cause, "exclamationmark.triangle.fill")
        } else if now.storage.total > 0, now.storage.fraction > 0.9 {
            kind = .storage
            title = say("Penyimpanan hampir penuh, sisa \(Format.storage(now.storage.free))",
                        "Storage is almost full, \(Format.storage(now.storage.free)) left")
            symbol = "exclamationmark.triangle.fill"
        } else if frame.recentLoad > Self.busy {
            kind = .busy
            (title, symbol) = (say("Mac Anda sedang sibuk", "Your Mac is busy") + cause, "flame.fill")
        } else if let rise = frame.rise, let app = frame.list.apps.first(where: { $0.id == rise.id }) {
            kind = .rise
            title = say("Mac Anda santai, tapi memori \(rise.name) terus naik, \(Format.memory(rise.bytes)) dalam \(Format.hours(rise.seconds))",
                        "Your Mac is relaxed, but \(rise.name) keeps using more memory, \(Format.memory(rise.bytes)) in \(Format.hours(rise.seconds))")
            symbol = "chart.line.uptrend.xyaxis"
            (suspect, suspectLabel) = (app, say("Memorinya terus naik", "Memory keeps rising"))
        } else if frame.recentCPU > Self.busy {
            kind = .background
            // Hanya core hemat yang sibuk, dan itu memang tempat kerja latar.
            (title, symbol) = (say("Mac Anda santai, hanya ada kerja latar", "Your Mac is relaxed, just background work"), "checkmark.circle.fill")
        } else {
            (title, symbol) = (say("Mac Anda santai", "Your Mac is relaxed"), "checkmark.circle.fill")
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
    static let wait = 3.0
    /// Kalau penyebabnya terus berganti, judulnya tetap menyusul setelah selama ini.
    static let longest = 9.0
    private var shown: Verdict?
    private var pending: (key: String, since: Date, first: Date)?

    mutating func reset() { (shown, pending) = (nil, nil) }

    mutating func update(_ next: Verdict, _ apps: [AppUsage], _ now: Date = .now) -> Verdict {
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
            if now.timeIntervalSince(waiting.first) >= Self.longest || waiting.key == next.key && now.timeIntervalSince(waiting.since) >= Self.wait { return accept() }
            if waiting.key != next.key { pending = (next.key, now, waiting.first) }
        } else { pending = (next.key, now, now) }
        shown = old
        return old
    }
}
