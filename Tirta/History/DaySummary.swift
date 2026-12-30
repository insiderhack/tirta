import Foundation

/// Hari ini dalam satu kalimat, untuk panel menu bar.
struct DaySummary: Sendable {
    /// Lama sibuknya dalam detik. Jumlah kejadiannya kurang berarti, karena jeda sebentar sudah memecahnya.
    var busy = 0.0
    var memory = 0, heat = 0
    /// Aplikasi yang paling lama membuat Mac sibuk.
    var app: String?
    /// Kejadian terpenting; ke sinilah putar ulang dibuka.
    var highlight: Double?
    /// Lama yang tercatat hari ini.
    var seconds = 0.0

    init(_ archive: HistoryStore.Archive) {
        let episodes = Episode.find(archive, limit: .max)
        func count(_ kind: Episode.Kind) -> Int { episodes.count { $0.kind == kind } }
        (memory, heat) = (count(.memory), count(.heat))
        var causes: [String: Double] = [:]
        for episode in episodes where episode.kind == .busy {
            busy += episode.seconds
            if let app = episode.app { causes[app, default: 0] += episode.seconds }
        }
        app = causes.max { $0.value < $1.value }?.key
        highlight = episodes.max { $0.weight < $1.weight }.map { archive.moments[$0.worst].t }
        seconds = Double(archive.moments.count) * HistoryStore.pace
    }

    static func today(_ store: HistoryStore = .shared, now: Date = .now) async -> DaySummary {
        let span = now.timeIntervalSince(Calendar.current.startOfDay(for: now))
        let archive = await store.load(now: now.timeIntervalSince1970, span: span)
        return await Task.detached { DaySummary(archive) }.value
    }

    /// Yang paling gawat disebut lebih dulu.
    var text: String {
        func times(_ count: Int) -> String { say("\(count) kali", count == 1 ? "once" : count == 2 ? "twice" : "\(count) times") }
        if memory > 0 { return say("memori hampir habis \(times(memory))", "memory almost full \(times(memory))") + (busy > 0 ? say(", sibuk \(Format.duration(busy))", ", busy for \(Format.duration(busy))") : "") }
        if heat > 0 { return say("kepanasan \(times(heat))", "overheated \(times(heat))") + (app.map { say(", terutama karena \($0)", ", mostly \($0)") } ?? "") }
        if busy > 0 { return say("sibuk \(Format.duration(busy))", "busy for \(Format.duration(busy))") + (app.map { say(", terutama karena \($0)", ", mostly \($0)") } ?? "") }
        return seconds < 600 ? say("riwayatnya baru mulai dicatat", "history has only just started") : say("santai terus", "relaxed all along")
    }
}
