import AppKit

/// Satu saran di bawah judul dashboard, misalnya "Photos belum dibuka sejak 09.10 dan masih memakai 1,1 GB".
struct Advice: Equatable, Identifiable {
    /// Urutannya sekaligus urutan pentingnya.
    enum Kind: String, CaseIterable { case busy, habit, idle }
    var kind: Kind
    var app: String, name: String, path: String?
    /// Lama sibuknya, dan CPU rata-ratanya selama itu.
    var seconds = 0.0, cpu = 0.0
    var memory: UInt64 = 0
    /// Memori sekarang dibanding biasanya.
    var times = 0.0
    /// Terakhir dipakai.
    var since: Date?

    var id: String { kind.rawValue + ":" + app }
}

/// Mencari aplikasi yang layak ditegur dari catatan 10 detik: yang sibuk terlalu lama, yang memorinya
/// tidak seperti biasa, dan yang menganggur sambil memegang banyak memori.
struct Advisor {
    /// Bagian CPU yang disebut bandel, dari seluruh Mac.
    static let heavy = 0.25
    /// Turun sebentar tidak dianggap berhenti.
    static let rest = 45.0
    static let unused = 3 * 3600.0
    /// Di bawah ini aplikasi dianggap diam; memutar lagu atau mengunduh berada di atasnya.
    static let still = 0.004

    private struct Busy { var start: Double, last: Double, sum = 0.0, count = 0.0 }
    private struct Calm { var start: Double, last: Double, cpu: Double }
    private var busy: [String: Busy] = [:]
    private var calm: [String: Calm] = [:]
    /// Sejak kapan memorinya jauh di atas kebiasaan.
    private var high: [String: (start: Double, last: Double)] = [:]

    /// `lastUsed` = kapan aplikasi terakhir dipakai; nil untuk yang tidak punya jendela atau Dock.
    mutating func update(_ time: Double, _ apps: [AppUsage], total: UInt64, busyFor limit: Double,
                         usual: (String) -> Double?, lastUsed: (String) -> Date?) -> [Advice] {
        var found: [Advice] = []
        for app in apps {
            if app.cpu > Self.heavy {
                var track = busy[app.id].flatMap { time - $0.last <= Self.rest ? $0 : nil } ?? Busy(start: time - HistoryStore.pace, last: time)
                track.last = time
                track.sum += app.cpu
                track.count += 1
                busy[app.id] = track
            }
            if let track = busy[app.id], time - track.last <= Self.rest, time - track.start >= limit {
                found.append(Advice(kind: .busy, app: app.id, name: app.name, path: app.path, seconds: time - track.start, cpu: track.sum / track.count))
            }

            if let normal = usual(app.id), Double(app.memory) > max(normal * 2, normal + 1_073_741_824) {
                let start = high[app.id].flatMap { time - $0.last <= 60 ? $0.start : nil } ?? time
                high[app.id] = (start, time)
                if time - start >= 600 {
                    found.append(Advice(kind: .habit, app: app.id, name: app.name, path: app.path, memory: app.memory, times: Double(app.memory) / normal))
                }
            }

            var track = calm[app.id].flatMap { time - $0.last <= 120 ? $0 : nil } ?? Calm(start: time, last: time, cpu: app.cpu)
            track.cpu += (app.cpu - track.cpu) * min((time - track.last) / 300, 1)
            track.last = time
            calm[app.id] = track
            if app.memory >= max(805_306_368, total / 25), time - track.start >= 600, track.cpu < Self.still,
               let path = app.path, let used = lastUsed(path), time - used.timeIntervalSince1970 >= Self.unused {
                found.append(Advice(kind: .idle, app: app.id, name: app.name, path: path, memory: app.memory, since: used))
            }
        }
        busy = busy.filter { time - $0.value.last <= Self.rest }
        calm = calm.filter { time - $0.value.last <= 120 }
        high = high.filter { time - $0.value.last <= 60 }
        func order(_ advice: Advice) -> (Int, Double) {
            (Advice.Kind.allCases.firstIndex(of: advice.kind)!, -(advice.kind == .busy ? advice.cpu : Double(advice.memory)))
        }
        return found.sorted { order($0) < order($1) }
    }
}

/// Mengingat kapan setiap aplikasi terakhir berada di depan. Hanya di memori, tidak disimpan.
@MainActor
final class AppActivity {
    static let shared = AppActivity()
    private let started = Date.now
    private var used: [String: Date] = [:]
    private var front: String?

    private init() {
        front = NSWorkspace.shared.frontmostApplication?.bundleURL?.path
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @objc private func changed(_ note: Notification) {
        if let front { used[front] = .now }
        front = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleURL?.path
        if let front { used[front] = .now }
    }

    /// Aplikasi yang belum pernah terlihat di depan dihitung sejak Tirta atau aplikasinya dibuka, mana yang lebih akhir.
    func lastUsed(_ path: String) -> Date? {
        if path == front { return .now }
        guard let app = AppCloser.running(path).first(where: { $0.activationPolicy == .regular }) else { return nil }
        return used[path] ?? max(started, app.launchDate ?? started)
    }
}
