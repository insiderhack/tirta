import Foundation

/// Kejadian yang layak dilihat lagi di putar ulang, misalnya "Xcode memakai 62% CPU selama 12 menit".
struct Episode: Identifiable, Sendable {
    enum Kind: Sendable { case busy, memory, swap, heat, rise }

    var kind: Kind
    var start: Double
    var end: Double
    /// Catatan saat keadaannya paling parah; ke sinilah pengguna dibawa.
    var worst: Int
    var app: String?
    /// Bagian CPU aplikasinya (atau seluruh CPU bila tidak ada satu penyebab), atau kenaikan memori dalam byte.
    var amount = 0.0
    /// Untuk memilih yang paling penting bila terlalu banyak.
    var weight = 0.0

    var id: String { "\(kind)\(start)" }
    var seconds: Double { end - start }

    /// Paling banyak sebanyak ini, supaya daftarnya tetap berupa ringkasan.
    static let limit = 12

    static func find(_ archive: HistoryStore.Archive, limit: Int = Episode.limit) -> [Episode] {
        let busy = runs(archive, least: 60) { $0.usage.load > Verdict.busy ? $0.usage.load : 0 }.map { run in
            let cause = archive.busiest(run)
            let average = archive.moments[run.range].reduce(0) { $0 + $1.cpu } / Double(run.range.count)
            let isCause = (cause?.share ?? 0) > average * 0.35
            return run.episode(.busy, archive, app: isCause ? cause?.name : nil, amount: isCause ? cause?.share ?? 0 : average, base: 0)
        }
        let memory = runs(archive, least: 20) { Double($0.pressure) }.map { $0.episode(.memory, archive, app: archive.largest($0.worst), base: 3000) }
        let heat = runs(archive, least: 20) { $0.throttled ? max($0.heat ?? 1, 1) : 0 }.map { $0.episode(.heat, archive, app: archive.busiest($0)?.name, base: 2000) }
        let swap = runs(archive, least: 20) { ($0.swapping?.last ?? 0) > Verdict.swapping ? $0.swapping!.last! : 0 }
            .map { $0.episode(.swap, archive, app: archive.largest($0.worst), base: 1000) }
        let all = busy + memory + heat + swap + rises(archive)
        return Array(all.sorted { $0.weight > $1.weight }.prefix(limit)).sorted { $0.start < $1.start }
    }

    fileprivate struct Run {
        var range: Range<Int>, worst: Int

        func episode(_ kind: Kind, _ archive: HistoryStore.Archive, app: String?, amount: Double = 0, base: Double) -> Episode {
            // Satu catatan mewakili 10 detik sebelumnya.
            let start = archive.moments[range.lowerBound].t - HistoryStore.pace, end = archive.moments[range.upperBound - 1].t
            return Episode(kind: kind, start: start, end: end, worst: worst, app: app, amount: amount,
                           weight: base + (end - start) / 60 * archive.moments[worst].usage.load)
        }
    }

    /// Rentang yang nilainya di atas nol. Jeda sebentar tidak memutusnya, tetapi celah saat Tirta tidak berjalan memutusnya.
    private static func runs(_ archive: HistoryStore.Archive, least: Double, _ value: (Moment) -> Double) -> [Run] {
        let moments = archive.moments
        var result: [Run] = [], first: Int?, last = 0, worst = 0, peak = 0.0
        func close() {
            if let start = first, moments[last].t - moments[start].t + HistoryStore.pace >= least { result.append(Run(range: start..<last + 1, worst: worst)) }
            first = nil
        }
        for index in moments.indices {
            if first != nil, moments[index].t - moments[last].t > 60 { close() }
            let now = value(moments[index])
            guard now > 0 else { continue }
            if first == nil { (first, peak) = (index, 0) }
            if now > peak { (peak, worst) = (now, index) }
            last = index
        }
        close()
        return result
    }

    private static func rises(_ archive: HistoryStore.Archive) -> [Episode] {
        var watch = MemoryWatch(), found: [Episode] = [], open: (id: String, episode: Episode)?
        for (index, moment) in archive.moments.enumerated() {
            watch.add(moment, archive.names)
            // Kenaikannya dihitung per sepuluh menit, jadi cukup diperiksa sesekali.
            guard index % 30 == 0 || index == archive.moments.count - 1 else { continue }
            let rise = watch.rise
            if let ended = open, rise?.id != ended.id { found.append(ended.episode); open = nil }
            guard let rise else { continue }
            let start = min(open?.episode.start ?? .infinity, moment.t - rise.seconds)
            if open == nil || Double(rise.bytes) >= open!.episode.amount {
                open = (rise.id, Episode(kind: .rise, start: start, end: moment.t, worst: index, app: rise.name, amount: Double(rise.bytes), weight: 1500))
            }
        }
        return found + (open.map { [$0.episode] } ?? [])
    }

    var symbol: String {
        switch kind {
        case .busy: "flame.fill"
        case .memory: "exclamationmark.triangle.fill"
        case .swap: "arrow.left.arrow.right.circle.fill"
        case .heat: "thermometer.high"
        case .rise: "chart.line.uptrend.xyaxis"
        }
    }

    var title: String {
        switch kind {
        case .busy:
            let load = Format.percent(amount)
            return app.map { say("\($0) memakai \(load) CPU", "\($0) used \(load) of the CPU") } ?? say("CPU terpakai \(load)", "CPU at \(load)")
        case .memory: return say("Memori hampir habis", "Memory almost full") + (app.map { say(", terbesar \($0)", ", mostly \($0)") } ?? "")
        case .swap: return say("Memori dipindah ke disk", "Memory moved to disk") + (app.map { say(", terbesar \($0)", ", mostly \($0)") } ?? "")
        case .heat: return say("Mac kepanasan", "Mac overheated") + (app.map { say(", paling aktif \($0)", ", most active \($0)") } ?? "")
        case .rise:
            let size = Format.memory(UInt64(amount))
            return say("Memori \(app ?? "") terus naik, \(size)", "\(app ?? "") kept using more memory, \(size)")
        }
    }
}

private extension HistoryStore.Archive {
    /// Aplikasi dengan CPU rata-rata terbesar selama satu rentang.
    func busiest(_ run: Episode.Run) -> (name: String, share: Double)? {
        var sums: [Int: Double] = [:]
        for moment in moments[run.range] { for app in moment.apps { sums[app.i, default: 0] += app.c } }
        return sums.max { $0.value < $1.value }.map { (names[$0.key].name, $0.value / Double(run.range.count)) }
    }
    func largest(_ index: Int) -> String? { moments[index].apps.max { $0.m < $1.m }.map { names[$0.i].name } }
}
