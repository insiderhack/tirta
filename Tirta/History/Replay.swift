import Foundation
import Observation

/// Putar ulang: dashboard menampilkan keadaan pada satu waktu di masa lalu, bukan sekarang.
@MainActor @Observable
final class Replay {
    /// Satu catatan 10 detik ditampilkan selama ini, jadi satu jam selesai dalam satu setengah menit.
    static let pace = 0.25

    /// nil selama masih dibaca dari disk.
    private(set) var archive: HistoryStore.Archive?
    private(set) var frame = Frame()
    private(set) var episodes: [Episode] = []
    private(set) var index = 0
    private(set) var isPlaying = false
    /// Rekaman yang sedang dilihat; lepas begitu pengguna berpindah waktu.
    private(set) var session: Session?
    /// Ujung kanan garis waktu: saat putar ulang dibuka.
    let end = Date().timeIntervalSince1970
    var start: Double { end - HistoryStore.span }
    var moments: [Moment] { archive?.moments ?? [] }
    var moment: Moment? { moments.indices.contains(index) ? moments[index] : nil }

    @ObservationIgnored private var player: Task<Void, Never>?
    /// Kenaikan memori sepanjang riwayat; nil selama masih dihitung.
    @ObservationIgnored private var rises: RiseLog?

    /// `time` = waktu yang langsung ditampilkan; nil berarti yang terbaru.
    init(_ store: HistoryStore = .shared, at time: Double? = nil, session: Session? = nil) {
        self.session = session
        Task {
            let loaded = await store.load()
            archive = loaded
            show(moments.count - 1, continues: false)
            if let session { open(session) } else if let time { select(time) }
            let (log, found) = await Task.detached {
                let log = RiseLog(loaded)
                return (log, Episode.find(loaded, log))
            }.value
            (rises, episodes) = (log, found)
            frame.rise = log.rise(index, loaded)
        }
    }

    func select(_ time: Double) {
        pause()
        session = nil
        go(to: time)
    }

    /// Membuka rekaman di saat CPU-nya paling sibuk.
    func open(_ session: Session) {
        pause()
        let inside = moments.filter { $0.t >= session.start && $0.t <= session.end + HistoryStore.pace }
        go(to: inside.max { $0.usage.load < $1.usage.load }?.t ?? session.end)
        self.session = session
    }

    /// Nama atau isinya berubah, atau rekamannya dihapus.
    func refresh(_ session: Session?) { self.session = session }

    private func go(to time: Double) {
        guard !moments.isEmpty else { return }
        // Catatan terdekat; di celah saat Mac mati, yang paling dekat dengan kursor.
        var low = 0, high = moments.count - 1
        while low < high {
            let middle = (low + high) / 2
            if moments[middle].t < time { low = middle + 1 } else { high = middle }
        }
        if low > 0, time - moments[low - 1].t < moments[low].t - time { low -= 1 }
        if low != index { show(low, continues: false) }
    }

    func open(_ episode: Episode) {
        pause()
        session = nil
        show(episode.worst, continues: false)
    }

    func move(_ steps: Int) {
        pause()
        session = nil
        show(index + steps, continues: steps == 1)
    }

    func toggle() { isPlaying ? pause() : play() }

    func pause() {
        player?.cancel()
        (player, isPlaying) = (nil, false)
    }

    private func play() {
        guard moments.count > 1 else { return }
        session = nil
        // Dari ujung kanan tidak ada lagi yang bisa diputar, jadi mundur satu jam.
        if index >= moments.count - 1 {
            select(moments[moments.count - 1].t - 3600)
        }
        isPlaying = true
        player = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.pace))
                guard let self, !Task.isCancelled else { return }
                show(index + 1, continues: true)
                if index >= moments.count - 1 { pause() }
            }
        }
    }

    /// `continues` = catatan berikutnya, jadi grafiknya bergeser; selain itu grafiknya langsung berpindah.
    private func show(_ target: Int, continues: Bool) {
        guard let archive, !archive.moments.isEmpty else { return }
        index = min(max(target, 0), archive.moments.count - 1)
        let samples = frame.samples + (continues ? 1 : 2)
        frame = Self.frame(archive, index, rises?.rise(index, archive))
        frame.samples = samples
    }

    /// Keadaan pada satu catatan, beserta grafik sebelum waktu itu. Grafiknya berhenti di celah saat Mac mati.
    static func frame(_ archive: HistoryStore.Archive, _ index: Int, _ rise: MemoryRise? = nil) -> Frame {
        let moments = archive.moments
        var first = index
        while first > 0, index - first < Frame.capacity - 1, moments[first].t - moments[first - 1].t < 60 { first -= 1 }
        var run = Array(moments[first...index])
        // Kesimpulan butuh dua pembacaan; catatan pertama setelah celah cukup diulang.
        if run.count == 1 { run.append(run[0]) }

        var frame = Frame()
        frame.cpu = run.map(\.cpu)
        frame.load = run.map(\.usage.load)
        frame.swapOut = run.map { $0.swapping?.last ?? 0 }
        frame.gpu = run.map { $0.gpu ?? 0 }
        (frame.download, frame.upload) = (run.map { $0.flow[0] }, run.map { $0.flow[1] })
        (frame.read, frame.write) = (run.map { $0.flow[2] }, run.map { $0.flow[3] })

        let moment = moments[index], memory = moment.memory
        frame.now = Snapshot(
            cpu: moment.usage,
            memory: .init(app: memory[0], wired: memory[1], compressed: memory[2], cached: memory[3], swapUsed: memory[4], total: memory[5],
                          pressure: moment.pressure == 2 ? .critical : moment.pressure == 1 ? .warning : .normal,
                          swapping: moment.swapping.flatMap { $0.count == 2 ? .init(incoming: $0[0], outgoing: $0[1]) : nil } ?? .init()),
            gpu: moment.gpu, network: .init(incoming: moment.flow[0], outgoing: moment.flow[1]), disk: .init(incoming: moment.flow[2], outgoing: moment.flow[3]),
            storage: .init(total: moment.storage[0], free: moment.storage[1]),
            thermal: .init(celsius: moment.heat, fans: stride(from: 0, to: moment.fans.count - 1, by: 2).map { .init(speed: moment.fans[$0], maximum: moment.fans[$0 + 1]) },
                           isThrottling: moment.throttled),
            power: .init(battery: moment.battery.flatMap { $0.count == 4 ? .init(level: $0[0], isCharging: $0[1] == 1, isPlugged: $0[2] == 1, minutesLeft: $0[3] < 0 ? nil : Int($0[3])) : nil },
                         watts: moment.watts, isWhole: moment.whole))
        frame.list.apps = moment.apps.map { app in
            let name = archive.names[app.i]
            let disk = app.d.flatMap { $0.count == 2 ? Throughput(incoming: $0[0], outgoing: $0[1]) : nil } ?? .init()
            return AppUsage(id: name.id, name: name.name, path: name.path, cpu: app.c, memory: app.m,
                            disk: disk, processes: app.p)
        }
        frame.rise = rise
        if let rest = moment.rest, rest.count == 3 {
            frame.list.rest = AppUsage(id: "#rest", name: "", cpu: rest[0], memory: UInt64(max(rest[1], 0)), processes: Int(rest[2]))
        }
        return frame
    }
}
