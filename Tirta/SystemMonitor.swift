import AppKit
import Observation

/// Membaca semua sensor di luar main thread supaya UI tetap mulus.
private actor Sampler {
    private var cpu = CPUSampler()
    private var memory = MemorySampler()
    private let gpu = GPUSampler()
    private var network = NetworkSampler()
    private var disk = DiskSampler()
    private var processes = ProcessSampler()
    private var thermal = ThermalSampler()
    private var power = PowerSampler()
    private var storage = Paced<StorageUsage>()
    private var awake: [AwakeKeeper] = []
    private var awakeRead: ContinuousClock.Instant?

    /// `isWatched` = ada yang sedang melihat dashboard atau panel menu bar.
    func sample(includeProcesses: Bool, isWatched: Bool, isRecording: Bool) -> Snapshot {
        // Menghitung ruang yang bisa dikosongkan macOS termasuk pembacaan termahal, padahal jarang berubah.
        let room = storage.value(every: .seconds(isWatched ? 30 : 300), isGood: { $0.total > 0 }) { disk.storage() }
        let now = ContinuousClock.now
        // Hanya untuk dashboard, dan tidak berubah tiap detik.
        if includeProcesses, awakeRead.map({ now - $0 > .seconds(15) }) ?? true {
            awake = AwakeSampler.sample()
            awakeRead = now
        }
        return Snapshot(cpu: cpu.sample(), memory: memory.sample(), gpu: gpu.sample(),
                        network: network.sample(), disk: disk.sample(), storage: room, thermal: thermal.sample(isPrecise: isRecording),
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

    /// Untuk ditampilkan: CPU per aplikasi disesuaikan dengan CPU saat ini, supaya rinciannya selalu berjumlah sama dengan angka
    /// besarnya. Urutan dan perbandingan antaraplikasi tetap dari nilai yang dilandaikan, jadi tidak ikut melompat.
    var matched: Frame {
        var frame = self
        let whole = max(steadyCPU, list.apps.reduce(0) { $0 + $1.cpu })
        guard whole > 0 else { return frame }
        // Tidak pernah sampai nol, supaya urutannya tetap ada saat CPU sesaat diam.
        let scale = max(now.cpu.total, 0.0005) / whole
        for index in frame.list.apps.indices { frame.list.apps[index].cpu *= scale }
        return frame
    }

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
    /// Isi tetesnya dalam persen, sudah dibulatkan ke tingkat yang digambar. Kalau tidak, "Ikon saja" ikut digambar ulang
    /// setiap kali angkanya berubah, padahal tetesnya tetap sama.
    var level = 0
    var text: String? = "0%"
    var name = "CPU"

    init() {}
    /// Sensor yang tidak ada di Mac ini diganti CPU.
    init(_ now: Snapshot, _ item: Preferences.MenuBarItem) {
        let cpu = Int((now.cpu.total * 100).rounded())
        (level, text) = (MenuBarIcon.step(cpu) * 10, "\(cpu)%")
        switch item {
        case .cpu: break
        case .icon: text = nil
        case .memory:
            let used = Int((now.memory.fraction * 100).rounded())
            (level, text, name) = (MenuBarIcon.step(used) * 10, "\(used)%", say("Memori", "Memory"))
        case .heat:
            guard let celsius = now.thermal.celsius else { return }
            let heat = Int(celsius.rounded())
            (level, text, name) = (MenuBarIcon.step(heat) * 10, "\(heat)°", say("Suhu", "Temperature"))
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
    /// Halaman yang sedang tampil di dashboard.
    enum Page: Hashable { case now, day, week }

    /// Hanya diperbarui saat ada jendela yang terlihat, jadi tidak ada render sia-sia.
    private(set) var frame = Frame()
    /// Kesimpulan tentang `frame`, ditahan sesaat supaya judulnya tidak bolak-balik.
    private(set) var verdict = Verdict(Frame())
    /// Saran yang sedang berlaku; yang terpenting di depan.
    private(set) var advice: [Advice] = []
    /// Saran yang baru saja dimatikan; selama beberapa detik masih bisa diurungkan.
    private(set) var muted: Advice?
    /// Isi jendela mini; terpisah karena alasan yang sama dengan menu bar.
    private(set) var mini = MiniReading()
    /// Isi menu bar; terpisah supaya menu bar tidak ikut render ulang tiap tick.
    private(set) var menuBar = MenuBarReading()
    /// Sensor yang dilaporkan Mac ini, supaya Pengaturan hanya menawarkan yang ada.
    private(set) var reportsHeat = false
    private(set) var reportsPower = false
    private(set) var reportsGPU = false
    private var hasRead = false
    /// Aplikasi yang disorot pengguna; dipilih di dashboard atau di panel menu bar.
    var pinned: String?
    /// Terisi selama dashboard menampilkan masa lalu.
    private(set) var replay: Replay?
    private(set) var showsWeek = false
    var page: Page { showsWeek ? .week : replay != nil ? .day : .now }
    /// Aplikasi yang riwayat 24 jamnya sedang dibuka.
    var detail: AppUsage?
    /// Keterangan yang ditahan di grafik CPU, jaringan, atau disk.
    var chart: ChartPin?
    /// Hari dan jam yang dipilih di halaman Minggu ini; nil berarti hari terakhir, dan sepanjang hari.
    var weekday: Int? { didSet { pickedOn = DayRecord.key(.now) } }
    /// Tanggal saat harinya dipilih. Pilihannya bertahan selama ditelusuri, dan dilepas di Sekarang atau saat tanggalnya berganti.
    @ObservationIgnored private var pickedOn = 0
    var hour: Int?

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
    @ObservationIgnored private var hold = VerdictHold()
    @ObservationIgnored private var advisor = Advisor()
    @ObservationIgnored private var noted = 0.0
    /// Semua layar mati, jadi tidak ada yang melihat dashboard, jendela mini, maupun menu bar.
    @ObservationIgnored private var isDark = false
    /// Jeda pembacaan selama layarnya mati. Setiap catatan riwayat tetap mewakili 10 detik.
    private static let darkPace = 5.0
    /// Jeda angka menu bar kalau pengguna memilih yang lebih jarang.
    static let slowMenuBar = 4.0
    /// Kapan angka di menu bar terakhir diperbarui.
    @ObservationIgnored private var menuBarShown: ContinuousClock.Instant?
    /// Bagian pembacaan yang belum masuk grafik, karena jedanya tidak selalu kelipatan `interval`.
    @ObservationIgnored private var owed = 0.0
    /// Rekaman mencatat puncaknya, jadi selama merekam jedanya tidak pernah berubah.
    private var pace: Double { isDark && Sessions.shared.began == nil ? max(interval, Self.darkPace) : interval }
    @ObservationIgnored private var loop: Task<Void, Never>?

    func showDetail(_ app: AppUsage) {
        showsWeek = false
        chart = nil
        pinned = app.id
        detail = app
    }

    func show(_ page: Page) {
        guard page != self.page else { return }
        (detail, chart, hour) = (nil, nil, nil)
        if page == .now { weekday = nil }
        dropOldDay()
        showsWeek = page == .week
        replay?.pause()
        replay = page == .day ? Replay() : nil
    }

    private func dropOldDay() { if weekday != nil, pickedOn != DayRecord.key(.now) { (weekday, hour) = (nil, nil) } }

    /// Membuka riwayat pada satu waktu.
    func show(at time: Double) {
        (detail, chart) = (nil, nil)
        showsWeek = false
        if let replay { replay.select(time) } else { replay = Replay(at: time) }
    }

    func show(_ session: Session) {
        (detail, chart) = (nil, nil)
        showsWeek = false
        if let replay { replay.open(session) } else { replay = Replay(session: session) }
    }

    /// Mulai merekam, atau selesai dan langsung membuka hasilnya.
    func toggleRecording() {
        if Sessions.shared.began == nil { Sessions.shared.begin() } else if let session = Sessions.shared.finish() { show(session) }
    }

    func mute(_ advice: Advice) {
        Preferences.shared.mutedAdvice.append(advice.id)
        self.advice.removeAll { $0.id == advice.id }
        muted = advice
        Spoken.tell(say("Saran ini tidak akan muncul lagi. Bisa diurungkan sebentar.", "This suggestion will not appear again. You can undo this for a moment."))
        Task {
            try? await Task.sleep(for: .seconds(10))
            if muted == advice { muted = nil }
        }
    }

    func unmute(_ advice: Advice) {
        Preferences.shared.mutedAdvice.removeAll { $0 == advice.id }
        muted = nil
        if !self.advice.contains(where: { $0.id == advice.id }) { self.advice.insert(advice, at: 0) }
    }

    /// Menghapus riwayat, catatan mingguan, dan rekaman. Yang pencatatannya menyala mulai lagi dari kosong.
    func eraseRecords() async {
        show(.now)
        detail = nil
        (watch, advisor, advice, muted) = (MemoryWatch(), Advisor(), [], nil)
        buffer.rise = nil
        Sessions.shared.removeAll()
        WeekLog.shared.erase()
        await HistoryStore.shared.erase()
    }

    init() {
        updateMini()
        restart()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wake() }
        }
        _ = AppActivity.shared
        WeekLog.shared.start()
        // Supaya kenaikan memori yang dimulai sebelum Tirta dibuka ulang tetap terlihat.
        Task {
            // Sisa dari sebelum dimatikan, misalnya kalau Tirta berhenti mendadak saat itu.
            guard Preferences.shared.keepsHistory else { return await HistoryStore.shared.erase() }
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
            if surface == .dashboard { dropOldDay() }
            // Yang tampil terakhir kali sudah basi, jadi judulnya tidak perlu ditahan.
            if wasHidden { hold.reset() }
            publish()
            if wasHidden { refreshApps() }
        } else {
            visible.remove(surface)
        }
    }

    private func publish() {
        frame = buffer.matched
        // Kesimpulannya dari nilai yang dilandaikan, tetapi angka yang disebut sama dengan yang ada di tangki.
        var next = hold.update(Verdict(buffer), buffer.list.apps)
        if let suspect = next.suspect { next.suspect = frame.list.apps.first { $0.id == suspect.id } ?? suspect }
        // Yang gawat perlu diketahui juga oleh pengguna yang mendengarkan, bukan hanya yang melihat judulnya.
        if next.isUrgent, next.kind != verdict.kind { Spoken.tell(next.title, isUrgent: true) }
        verdict = next
        if let chart, replay?.moment == nil, chart.place(frame, isPast: false) == nil { self.chart = nil }
    }

    /// Dipanggil tiap pembacaan (`isRoutine`), dan segera setelah pilihannya diganti di Pengaturan atau layarnya menyala.
    /// Menggambar ulang menu bar lebih mahal daripada membaca semua sensor, jadi pengguna bisa memilih yang lebih jarang.
    func updateMenuBar(isRoutine: Bool = false, at now: ContinuousClock.Instant = .now) {
        let preferences = Preferences.shared
        // Setengah detik lebih awal, karena jarak antarpembacaan tidak pernah tepat.
        if isRoutine, preferences.slowsMenuBar, preferences.menuBar != .icon, let menuBarShown,
           now - menuBarShown < .seconds(Self.slowMenuBar - 0.5) { return }
        menuBarShown = buffer.isReady ? now : nil
        let reading = MenuBarReading(buffer.now, preferences.menuBar)
        if reading != menuBar { menuBar = reading }
    }

    /// Dipanggil tiap pembacaan selama jendelanya terlihat, begitu terlihat lagi, dan segera setelah isinya diganti.
    func updateMini() {
        let chosen = miniChoices.filter(Preferences.shared.miniItems.contains)
        let reading = MiniReading(buffer.matched, items: chosen.isEmpty ? [.cpu] : chosen)
        if reading != mini { mini = reading }
    }

    /// Isi jendela mini yang dilaporkan Mac ini. Sebelum pembacaan pertama semuanya dianggap ada, supaya ukurannya tidak berubah-ubah.
    var miniChoices: [Preferences.MiniItem] {
        Preferences.MiniItem.allCases.filter {
            switch $0 {
            case .cpu, .memory, .network: true
            case .gpu: reportsGPU || !hasRead
            case .heat: reportsHeat || !hasRead
            case .power: reportsPower || !hasRead
            }
        }
    }

    /// Selama jendela tertutup daftar aplikasi tidak dibaca. Tanpa ini, isinya sempat menunjuk aplikasi yang tadi sibuk.
    private func refreshApps() {
        Task {
            // Rata-ratanya dimulai lagi dari pembacaan ini.
            let list = await sampler.freshApps()
            buffer.list = list
            buffer.steadyCPU = buffer.now.cpu.total
            hold.reset()
            if !visible.isEmpty { publish() }
        }
    }

    /// Layarnya menyala lagi: semuanya langsung diperbarui, tanpa menunggu jeda yang panjang selesai.
    private func wake() {
        guard isDark else { return }
        isDark = false
        updateMenuBar()
        // Kabar bahwa jendelanya sempat tidak terlihat belum tentu datang, jadi judul dan daftarnya disegarkan di sini juga.
        if !visible.isEmpty {
            hold.reset()
            publish()
            refreshApps()
        }
        restart()
    }

    private func restart() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.tick()
                let pause = Duration.seconds(self.pace)
                // Toleransi memberi macOS ruang menggabungkan wakeup (hemat energi).
                try? await Task.sleep(for: pause, tolerance: pause / 10)
            }
        }
    }

    private func tick() async {
        let pace = pace
        isDark = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        let isWatched = !visible.isEmpty && !isDark
        // Saat tidak ada yang melihat, daftar aplikasi cukup dibaca sekali per catatan riwayat.
        let keeps = Preferences.shared.keepsHistory, isWatching = keeps || Preferences.shared.keepsWeek || Preferences.shared.notifiesBusy || Sessions.shared.began != nil
        let closing = isWatching && recorder.isDue(interval: pace)
        let snapshot = await sampler.sample(includeProcesses: isWatched || closing, isWatched: isWatched, isRecording: Sessions.shared.began != nil)
        guard !Task.isCancelled else { return }
        Sessions.shared.add(snapshot)
        if isWatching, let (moment, apps) = recorder.add(snapshot, .now, closing: closing) {
            // Jam Mac baru dibetulkan ke belakang: lama sibuk dan kenaikan memori yang sedang dihitung tidak berarti lagi.
            if moment.t < noted { (watch, advisor) = (MemoryWatch(), Advisor()) }
            noted = moment.t
            for app in apps { watch.add(moment.t, id: app.id, name: app.name, memory: app.memory) }
            buffer.rise = watch.rise
            advise(moment, apps, snapshot.memory.total)
            WeekLog.shared.add(moment, apps: apps)
            if keeps { await HistoryStore.shared.add(moment, apps: apps) }
        }
        // Setelah jeda yang panjang, nilainya mengisi semua tempat yang diwakilinya, supaya sumbu waktu grafiknya tetap benar.
        owed += pace / interval
        for _ in 0..<max(Int(owed), 1) { buffer.append(snapshot) }
        owed = max(owed - Double(Int(owed)), 0)
        if !Preferences.shared.keepsHistory { buffer.rise = nil }
        Alerts.shared.check(snapshot, buffer.list.apps)
        if !isDark { updateMenuBar(isRoutine: true) }
        if reportsHeat != (snapshot.thermal.celsius != nil) { reportsHeat.toggle() }
        if reportsGPU != (snapshot.gpu != nil) { reportsGPU.toggle() }
        if reportsPower != (snapshot.power.watts != nil) { reportsPower.toggle() }
        if !hasRead { hasRead = true }
        if MiniPanel.shared.isSeen { updateMini() }
        if isWatched { publish() }
    }

    private func advise(_ moment: Moment, _ apps: [AppUsage], _ total: UInt64) {
        let book = WeekLog.shared.book, muted = Preferences.shared.mutedAdvice, day = DayRecord.key(.now)
        // Aplikasi yang menahan Mac tetap menyala sedang bekerja walau diam, misalnya memutar video.
        lazy var keepers = Set(AwakeSampler.sample().map(\.id))
        let found = advisor.update(moment.t, apps.filter { $0.id != Bundle.main.bundlePath }, total: total, busyFor: Preferences.shared.busyMinutes * 60,
                                   usual: { book.usualMemory($0, before: day) },
                                   lastUsed: { path in keepers.contains(path) ? nil : AppActivity.shared.lastUsed(path) })
            .filter { !muted.contains($0.id) }
        found.filter { $0.kind == .busy }.forEach { Alerts.shared.busy($0) }
        if found != advice { advice = found }
    }
}
