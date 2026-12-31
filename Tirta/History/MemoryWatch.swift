import Foundation

/// Aplikasi yang memorinya terus naik tanpa pernah turun lagi.
struct MemoryRise: Sendable {
    var id: String
    var name: String
    var bytes: UInt64
    var seconds: Double
}

/// Mencari aplikasi yang memorinya naik terus selama berjam-jam. Dari setiap sepuluh menit yang diingat hanya nilai
/// terendahnya, jadi lonjakan sebentar yang dilepas lagi tidak dihitung sebagai kenaikan.
struct MemoryWatch {
    static let slot = 600.0, span = 3 * 3600.0
    /// Butuh sejam lebih sebelum berani menyimpulkan.
    private static let least = 7
    /// Kenaikan yang disebut: sekurangnya 1 GB dan separuh dari semula.
    private static let bytes: UInt64 = 1 << 30

    private struct Track { var name: String; var lows: [(slot: Int, memory: UInt64)]; var seen: Double }
    private var tracks: [String: Track] = [:]
    private var latest = 0.0

    mutating func add(_ time: Double, id: String, name: String, memory: UInt64) {
        latest = max(latest, time)
        let slot = Int(time / Self.slot)
        var track = tracks[id] ?? Track(name: name, lows: [], seen: time)
        // Setelah lama tidak terlihat, riwayatnya dimulai lagi: aplikasinya mungkin sudah ditutup dan dibuka ulang.
        if let last = track.lows.last, slot - last.slot > 1 { track.lows = [] }
        if track.lows.last?.slot == slot {
            track.lows[track.lows.count - 1].memory = min(track.lows[track.lows.count - 1].memory, memory)
        } else {
            track.lows.append((slot, memory))
            track.lows.removeAll { $0.slot <= slot - Int(Self.span / Self.slot) }
            if tracks.count > 40 { tracks = tracks.filter { latest - $0.value.seen < Self.slot * 2 } }
        }
        track.seen = time
        tracks[id] = track
    }

    mutating func add(_ moment: Moment, _ names: [HistoryStore.Name]) {
        for app in moment.apps { add(moment.t, id: names[app.i].id, name: names[app.i].name, memory: app.m) }
    }

    /// Kenaikan terbesar yang masih berlangsung.
    var rise: MemoryRise? {
        tracks.compactMap { id, track -> MemoryRise? in
            guard latest - track.seen < 60, let end = track.lows.last else { return nil }
            // Mundur selama setiap langkah sebelumnya tidak lebih tinggi; sedikit goyah dibiarkan.
            var first = track.lows.count - 1
            while first > 0, track.lows[first - 1].memory <= track.lows[first].memory + track.lows[first].memory / 50 { first -= 1 }
            guard end.memory > track.lows[first].memory else { return nil }
            // Bagian yang masih datar di awal bukan bagian dari kenaikannya.
            let whole = Double(end.memory - track.lows[first].memory)
            func step(_ index: Int) -> Double { Double(track.lows[index].memory) - Double(track.lows[index - 1].memory) }
            while first < track.lows.count - 1, step(first + 1) < whole * 0.03 { first += 1 }
            let run = track.lows[first...]
            guard run.count >= Self.least, let start = run.first, end.memory > start.memory else { return nil }
            let growth = end.memory - start.memory
            guard growth >= max(Self.bytes, start.memory / 2) else { return nil }
            // Lonjakan kerja naik dalam satu atau dua langkah; kebocoran terbagi di banyak langkah.
            let steps = (first + 1..<track.lows.count).map(step)
            guard steps.max()! <= Double(growth) * 0.4, steps.filter({ $0 > Double(growth) * 0.03 }).count * 2 >= steps.count else { return nil }
            // Naik sekali lalu diam bukan kebocoran: setengah jam terakhir harus masih ikut naik.
            let recent = run[run.index(run.endIndex, offsetBy: -4)].memory
            guard end.memory > recent, Double(end.memory - recent) > Double(growth) * 0.08 else { return nil }
            return MemoryRise(id: id, name: track.name, bytes: growth, seconds: Double(end.slot - start.slot) * Self.slot)
        }.max { $0.bytes < $1.bytes }
    }
}

/// Kenaikan memori sepanjang riwayat, dihitung sekali saat halaman 24 jam dibuka. Tanpa ini, setiap geseran garis waktu
/// menghitung ulang tiga jam catatan.
struct RiseLog: Sendable {
    /// Kenaikannya dihitung per sepuluh menit, jadi cukup diperiksa setiap lima menit dan di catatan terakhir.
    private static let step = 30
    private(set) var samples: [(index: Int, rise: MemoryRise?)] = []

    init(_ archive: HistoryStore.Archive) {
        var watch = MemoryWatch()
        for (index, moment) in archive.moments.enumerated() {
            watch.add(moment, archive.names)
            if index % Self.step == 0 || index == archive.moments.count - 1 { samples.append((index, watch.rise)) }
        }
    }

    /// Menurut pemeriksaan terakhir sebelum catatan itu, asal tidak terpisah oleh celah saat Tirta tidak berjalan.
    func rise(_ index: Int, _ archive: HistoryStore.Archive) -> MemoryRise? {
        guard let sample = samples.last?.index == index ? samples.last : samples.indices.contains(index / Self.step) ? samples[index / Self.step] : nil,
              archive.moments[index].t - archive.moments[sample.index].t < MemoryWatch.slot else { return nil }
        return sample.rise
    }
}
