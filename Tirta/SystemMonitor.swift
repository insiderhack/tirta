import Foundation
import Observation

/// Membaca semua sensor di luar main thread supaya UI tetap mulus.
private actor Sampler {
    private var cpu = CPUSampler()
    private var memory = MemorySampler()
    private let gpu = GPUSampler()
    private var network = NetworkSampler()
    private var disk = DiskSampler()
    private var processes = ProcessSampler()
    private let thermal = ThermalSampler()
    private var power = PowerSampler()
    private var storage = StorageUsage()
    private var storageDate = Date.distantPast
    private var awake: [AwakeKeeper] = []
    private var awakeDate = Date.distantPast

    func sample(includeProcesses: Bool) -> Snapshot {
        // Kapasitas disk jarang berubah, cukup dibaca tiap 30 detik.
        if Date.now.timeIntervalSince(storageDate) > 30 {
            storage = disk.storage()
            storageDate = .now
        }
        // Hanya untuk dashboard, dan tidak berubah tiap detik.
        if includeProcesses, Date.now.timeIntervalSince(awakeDate) > 15 {
            awake = AwakeSampler.sample()
            awakeDate = .now
        }
        return Snapshot(cpu: cpu.sample(), memory: memory.sample(), gpu: gpu.sample(),
                        network: network.sample(), disk: disk.sample(), storage: storage, thermal: thermal.sample(),
                        power: power.sample(), awake: awake,
                        apps: includeProcesses ? processes.sample() : nil)
    }

    /// Daftar aplikasi saat ini juga, tanpa menghitung waktu ketika tidak ada yang melihat.
    func freshApps() async -> AppList {
        _ = processes.sample()
        try? await Task.sleep(for: .milliseconds(400))
        return processes.sample()
    }
}

/// Semua yang dibutuhkan UI untuk menggambar satu frame.
struct Frame {
    static let capacity = 90

    var now = Snapshot()
    /// Jumlah pembacaan sejak awal, dipakai grafik yang bergeser untuk mengenali data baru.
    var samples = 0
    var cpu: [Double] = []
    /// Seperti `cpu`, tetapi hanya core cepat bila Mac ini membedakannya.
    var load: [Double] = []
    /// Memori yang dipindahkan ke disk, byte per detik.
    var swapOut: [Double] = []
    /// CPU seluruh Mac yang dilandaikan dengan cara yang sama seperti CPU per aplikasi, supaya jumlahnya cocok.
    var steadyCPU = 0.0
    var gpu: [Double] = []
    var download: [Double] = []
    var upload: [Double] = []
    var read: [Double] = []
    var write: [Double] = []
    var list = AppList()
    var rise: MemoryRise?

    /// CPU butuh dua pembacaan sebelum angkanya berarti.
    var isReady: Bool { cpu.count > 1 }
    /// Rata-rata 3 pembacaan terakhir, supaya kesimpulan tidak berubah karena lonjakan sesaat.
    var recentCPU: Double { Self.recent(cpu) }
    var recentLoad: Double { Self.recent(load) }
    var recentSwapOut: Double { Self.recent(swapOut) }
    private static func recent(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.suffix(3).reduce(0, +) / Double(values.suffix(3).count) }

    /// Aplikasi yang paling banyak memakai disk, hanya bila porsinya memang besar. Proses di balik layar tidak disebut, karena namanya tidak berarti bagi pengguna.
    var diskUser: AppUsage? {
        let total = Self.recent(read) + Self.recent(write)
        guard let app = list.apps.max(by: { $0.diskRate < $1.diskRate }), app.path != nil, app.diskRate >= max(100_000, total * 0.35) else { return nil }
        return app
    }

    private static func ease(_ old: Double, _ new: Double) -> Double { old + (new - old) * 0.5 }

    mutating func append(_ snapshot: Snapshot) {
        func push<T>(_ value: T, to history: inout [T]) {
            if history.count >= Self.capacity { history.removeFirst() }
            history.append(value)
        }
        now = snapshot
        steadyCPU = steadyCPU > 0 ? Self.ease(steadyCPU, snapshot.cpu.total) : snapshot.cpu.total
        samples += 1
        push(snapshot.cpu.total, to: &cpu)
        push(snapshot.cpu.load, to: &load)
        push(snapshot.memory.swapping.outgoing, to: &swapOut)
        push(snapshot.gpu ?? 0, to: &gpu)
        push(snapshot.network.incoming, to: &download)
        push(snapshot.network.outgoing, to: &upload)
        push(snapshot.disk.incoming, to: &read)
        push(snapshot.disk.outgoing, to: &write)
        if var next = snapshot.apps {
            // Dilandaikan di sini, jadi urutan, sorotan, dan angka yang tampil selalu memakai nilai yang sama.
            let earlier = Dictionary(list.apps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            for index in next.apps.indices {
                let app = next.apps[index]
                guard let old = earlier[app.id] else { continue }
                next.apps[index].cpu = Self.ease(old.cpu, app.cpu)
                next.apps[index].disk = Throughput(incoming: Self.ease(old.disk.incoming, app.disk.incoming), outgoing: Self.ease(old.disk.outgoing, app.disk.outgoing))
            }
            list = next
        }
    }
}

/// Tetes air dan angka di menu bar.
struct MenuBarReading: Equatable {
    /// Isi tetesnya, dalam persen.
    var level = 0
    var text: String? = "0%"
    var name = "CPU"

    init() {}
    /// Sensor yang tidak ada di Mac ini diganti CPU.
    init(_ now: Snapshot, _ item: Preferences.MenuBarItem) {
        let cpu = Int((now.cpu.total * 100).rounded())
        (level, text) = (cpu, "\(cpu)%")
        switch item {
        case .cpu: break
        case .icon: text = nil
        case .memory:
            level = Int((now.memory.fraction * 100).rounded())
            (text, name) = ("\(level)%", say("Memori", "Memory"))
        case .heat:
            guard let celsius = now.thermal.celsius else { return }
            level = Int(celsius.rounded())
            (text, name) = ("\(level)°", say("Suhu", "Temperature"))
        case .power:
            // Daya tidak punya batas penuh, jadi tetesnya tetap mengikuti CPU.
            guard let watts = now.power.watts else { return }
            (text, name) = ("\(Int(watts.rounded())) W", say("Daya", "Power"))
        }
    }
}

@MainActor @Observable
final class SystemMonitor {
    enum Surface { case dashboard, menu }

    /// Hanya diperbarui saat ada jendela yang terlihat, jadi tidak ada render sia-sia.
    private(set) var frame = Frame()
    /// Isi menu bar; terpisah supaya menu bar tidak ikut render ulang tiap tick.
    private(set) var menuBar = MenuBarReading()
    /// Sensor yang dilaporkan Mac ini, supaya Pengaturan hanya menawarkan yang ada.
    private(set) var reportsHeat = false
    private(set) var reportsPower = false
    /// Ringkasan untuk panel menu bar; dibaca dari riwayat saat panelnya dibuka.
    private(set) var today: DaySummary?
    /// Aplikasi yang disorot pengguna; dipilih di dashboard atau di panel menu bar.
    var pinned: String?
    /// Terisi selama dashboard menampilkan masa lalu.
    var replay: Replay?
    /// Aplikasi yang riwayat 24 jamnya sedang dibuka.
    var detail: AppUsage?

    var interval: Double = UserDefaults.standard.object(forKey: "interval") as? Double ?? 2 {
        didSet {
            UserDefaults.standard.set(interval, forKey: "interval")
            buffer = Frame() // Sumbu waktu berubah, jadi riwayat dimulai lagi.
            restart()
        }
    }

    @ObservationIgnored private var buffer = Frame()
    @ObservationIgnored private var visible: Set<Surface> = []
    @ObservationIgnored private let sampler = Sampler()
    @ObservationIgnored private var recorder = HistoryRecorder()
    @ObservationIgnored private var watch = MemoryWatch()
    @ObservationIgnored private var todayDate = Date.distantPast
    @ObservationIgnored private var loop: Task<Void, Never>?

    func showDetail(_ app: AppUsage) {
        pinned = app.id
        detail = app
    }

    init() {
        restart()
        // Supaya kenaikan memori yang dimulai sebelum Tirta dibuka ulang tetap terlihat.
        Task {
            guard Preferences.shared.keepsHistory else { return }
            let past = await HistoryStore.shared.load(span: MemoryWatch.span)
            var watch = MemoryWatch()
            for moment in past.moments { watch.add(moment, past.names) }
            self.watch = watch
        }
    }

    func setVisible(_ isVisible: Bool, _ surface: Surface) {
        if isVisible {
            let wasHidden = visible.isEmpty
            visible.insert(surface)
            frame = buffer
            if wasHidden { refreshApps() }
            if surface == .menu { refreshToday() }
        } else {
            visible.remove(surface)
        }
    }

    /// Membaca riwayat sehari butuh sesaat, jadi paling sering lima menit sekali.
    private func refreshToday() {
        guard Preferences.shared.keepsHistory else { (today, todayDate) = (nil, .distantPast); return }
        guard Date.now.timeIntervalSince(todayDate) > 300 || !Calendar.current.isDateInToday(todayDate) else { return }
        todayDate = .now
        Task { today = await DaySummary.today() }
    }

    /// Dipanggil tiap pembacaan, dan segera setelah pilihannya diganti di Pengaturan.
    func updateMenuBar() {
        let reading = MenuBarReading(buffer.now, Preferences.shared.menuBar)
        if reading != menuBar { menuBar = reading }
    }

    /// Selama jendela tertutup daftar aplikasi tidak dibaca. Tanpa ini, isinya sempat menunjuk aplikasi yang tadi sibuk.
    private func refreshApps() {
        Task {
            // Rata-ratanya dimulai lagi dari pembacaan ini.
            let list = await sampler.freshApps()
            buffer.list = list
            buffer.steadyCPU = buffer.now.cpu.total
            if !visible.isEmpty { (frame.list, frame.steadyCPU) = (list, buffer.steadyCPU) }
        }
    }

    private func restart() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.tick()
                let pause = Duration.seconds(self.interval)
                // Toleransi memberi macOS ruang menggabungkan wakeup (hemat energi).
                try? await Task.sleep(for: pause, tolerance: pause / 10)
            }
        }
    }

    private func tick() async {
        // Saat jendela tertutup, daftar aplikasi cukup dibaca sekali per catatan riwayat.
        let closing = Preferences.shared.keepsHistory && recorder.isDue(.now, interval: interval)
        let snapshot = await sampler.sample(includeProcesses: !visible.isEmpty || closing)
        guard !Task.isCancelled else { return }
        if Preferences.shared.keepsHistory, let (moment, apps) = recorder.add(snapshot, .now, closing: closing) {
            for app in apps { watch.add(moment.t, id: app.id, name: app.name, memory: app.memory) }
            buffer.rise = watch.rise
            await HistoryStore.shared.add(moment, apps: apps)
        }
        buffer.append(snapshot)
        if !Preferences.shared.keepsHistory { buffer.rise = nil }
        Alerts.shared.check(snapshot, buffer.list.apps)
        updateMenuBar()
        if reportsHeat != (snapshot.thermal.celsius != nil) { reportsHeat.toggle() }
        if reportsPower != (snapshot.power.watts != nil) { reportsPower.toggle() }
        if !visible.isEmpty { frame = buffer }
    }
}
