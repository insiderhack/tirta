import Foundation

/// Satu lapisan cairan di dalam tangki.
struct TankLayer: Identifiable {
    enum Kind: Equatable { case app(path: String?), others, system, plain }

    var id: String
    var name: String
    var amount: String
    /// Tinggi lapisan sebagai bagian dari kapasitas tangki.
    var fraction: Double
    /// Seberapa kuat lapisan ini mendidih, 0...1.
    var activity: Double
    var kind: Kind
    var help = ""
    /// Isi "Aplikasi lain", dari yang terbesar.
    var members: [AppUsage] = []
    /// Aplikasi yang ikut dihitung tetapi rinciannya tidak dicatat.
    var unlisted = 0

    var isApp: Bool { if case .app = kind { true } else { false } }
    var path: String? { if case .app(let path) = kind { path } else { nil } }
    var opens: Bool { !members.isEmpty }
}

struct Tank: Identifiable {
    enum Kind { case cpu, memory, gpu, storage, swap }
    var id: Kind
    var level: Double?
    var detail: String
    /// Dari atas (permukaan) ke bawah (dasar).
    var layers: [TankLayer]
    var hasLabels: Bool { layers.count > 1 }
    var name: String {
        switch id {
        case .cpu: "CPU"
        case .memory: say("Memori", "Memory")
        case .gpu: "GPU"
        case .storage: say("Penyimpanan", "Storage")
        case .swap: "Swap"
        }
    }
    var symbol: String {
        switch id {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .gpu: "display"
        default: "internaldrive"
        }
    }
    /// Tangki yang tidak terpakai digambar redup.
    var isIdle = false

    /// CPU, memori, GPU, penyimpanan, lalu swap (urutannya sama dengan `TankLayout.frames`); `focus` selalu mendapat lapisannya sendiri.
    static func all(_ frame: Frame, focus: String?) -> [Tank] {
        let now = frame.now
        let total = Double(max(now.memory.total, 1))
        var cpu = layers(frame.list, used: frame.steadyCPU, focus: focus, rank: \.cpu,
                         share: \.cpu, amount: { Format.percent($0.cpu) }, format: Format.percent)
        // Isinya dilandaikan, tetapi permukaannya tetap mengikuti angka CPU saat ini.
        if frame.steadyCPU > 0 { for index in cpu.indices { cpu[index].fraction *= now.cpu.total / frame.steadyCPU } }
        let memory = layers(frame.list, used: now.memory.fraction, focus: focus, rank: { Double($0.memory) },
                            share: { Double($0.memory) / total }, amount: { Format.memory($0.memory) },
                            format: { Format.memory(UInt64(max($0, 0) * total)) })
        let gpu = now.gpu ?? 0
        let disk = boil(min((now.disk.incoming + now.disk.outgoing) / 200e6, 1))
        return [
            Tank(id: .cpu, level: now.cpu.total, detail: cpuDetail(now.cpu), layers: cpu),
            Tank(id: .memory, level: now.memory.fraction,
                 detail: "\(Format.memory(now.memory.used).replacingOccurrences(of: " GB", with: "")) \(say("dari", "of")) \(Format.memory(now.memory.total))", layers: memory),
            Tank(id: .gpu, level: now.gpu, detail: now.gpu == nil ? say("tidak terbaca", "not reported") : say("grafis", "graphics"), layers: [
                TankLayer(id: "gpu", name: "GPU", amount: "", fraction: gpu, activity: boil(gpu), kind: .plain)]),
            Tank(id: .storage, level: now.storage.fraction, detail: say("\(Format.storage(now.storage.free)) sisa", "\(Format.storage(now.storage.free)) left"), layers: [
                TankLayer(id: "disk", name: "", amount: "", fraction: now.storage.fraction,
                          activity: disk, kind: .plain)]),
            Tank(id: .swap, level: now.memory.swapFraction,
                 detail: now.memory.swapping.outgoing > 1e6 ? say("sedang diisi", "filling up") : now.memory.swapUsed == 0 ? say("kosong", "empty") : "\(Format.percent(now.memory.swapFraction)) RAM",
                 layers: [TankLayer(id: "swap", name: "Swap", amount: "", fraction: min(now.memory.swapFraction, 1),
                                    activity: 0, kind: .plain)],
                 isIdle: now.memory.swapUsed == 0)
        ]
    }

    private static func cpuDetail(_ cpu: CPUUsage) -> String {
        guard let fast = cpu.fast, let slow = cpu.slow else { return say("\(cpu.threads.count) thread", "\(cpu.threads.count) threads") }
        return say("cepat \(Format.percent(fast)), hemat \(Format.percent(slow))", "fast \(Format.percent(fast)), efficient \(Format.percent(slow))")
    }

    /// Dilandaikan supaya kerja ringan pun terlihat; di bawah 0,1% CPU dianggap diam.
    private static func boil(_ load: Double) -> Double { load < 0.001 ? 0 : pow(min(load, 1), 0.35) }

    private static func layers(_ list: AppList, used: Double, focus: String?, rank: (AppUsage) -> Double,
                               share: (AppUsage) -> Double, amount: (AppUsage) -> String,
                               format: (Double) -> String) -> [TankLayer] {
        let apps = list.apps, sorted = apps.sorted { rank($0) > rank($1) }
        var named = Array(sorted.prefix(4)).filter { rank($0) > 0 }
        if let focus, !named.contains(where: { $0.id == focus }), let app = apps.first(where: { $0.id == focus }) {
            named.append(app)
        }
        let namedIDs = Set(named.map(\.id))
        let rest = sorted.filter { !namedIDs.contains($0.id) }
        let restShare = rest.reduce(list.rest.map(share) ?? 0) { $0 + share($1) }
        let namedShare = named.reduce(0) { $0 + share($1) }

        // Jumlah aplikasi bisa sedikit melebihi total karena memori bersama; jangan sampai cairan meluap.
        let sum = namedShare + restShare
        let scale = sum > used && sum > 0 ? used / sum : 1
        let system = max(used - sum, 0)

        var result = named.map { app in
            TankLayer(id: app.id, name: app.name, amount: amount(app), fraction: share(app) * scale,
                      activity: boil(app.cpu), kind: .app(path: app.path))
        }
        result.append(TankLayer(id: "#others", name: say("Aplikasi lain", "Other apps"), amount: format(restShare),
                                fraction: restShare * scale, activity: boil(rest.reduce(list.rest?.cpu ?? 0) { $0 + $1.cpu }), kind: .others,
                                help: say("Klik untuk melihat \(rest.count) aplikasi dan proses di dalamnya.",
                                          "Click to see the \(rest.count) apps and processes inside."), members: rest, unlisted: list.rest?.processes ?? 0))
        result.append(TankLayer(id: "#system", name: say("Sistem", "System"), amount: format(system), fraction: system, activity: 0,
                                kind: .system, help: say("macOS dan proses di luar akun Anda.", "macOS and processes outside your account.")))
        return result
    }
}

/// Posisi tangki, dipakai bersama oleh gambar Metal, label, dan deteksi kursor.
struct TankLayout {
    static let axis: CGFloat = 44
    static let labels: CGFloat = 206
    static let gap: CGFloat = 26
    /// Tangki swap yang ramping dan pipa pendek ke tangki memori di kanannya.
    static let swap: CGFloat = 44
    static let link: CGFloat = 28
    static let swapIndex = 4
    /// Tinggi papan angka kaca yang terpasang di pipa atas, dan lebar minimumnya (tangki swap lebih ramping dari angkanya).
    static let plate: CGFloat = 86
    static let plateWidth: CGFloat = 66
    static let corner: Float = 17
    /// Ruang pipa di atas dan di bawah tangki, serta garis tengah pipa atas.
    static let above: CGFloat = plate + 36
    static let below: CGFloat = 46
    static let supply: Float = Float(plate) + 14
    /// Tempat pipa atas bertemu chip di kolom kiri.
    static let port: Float = 34
    var frames: [CGRect]

    init(size: CGSize) {
        // Lebar relatif: dua tangki utama lebih lebar karena berisi banyak lapisan.
        let weights: [CGFloat] = [3, 3, 2, 2]
        let free = size.width - Self.axis - 2 * Self.labels - 3 * Self.gap - Self.swap - Self.link
        let unit = max(free, 100) / weights.reduce(0, +)
        var x = Self.axis
        let height = max(size.height - Self.above - Self.below, 10)
        var swapX: CGFloat = 0
        frames = weights.enumerated().map { index, weight in
            if index == 1 {
                swapX = x
                x += Self.swap + Self.link
            }
            defer { x += unit * weight + Self.gap + (index < 2 ? Self.labels : 0) }
            return CGRect(x: x, y: Self.above, width: unit * weight, height: height)
        }
        // Tinggi dan skalanya sama dengan tangki memori, jadi keduanya bisa dibandingkan langsung.
        frames.append(CGRect(x: swapX, y: Self.above, width: Self.swap, height: height))
    }

    /// Papan angka di atas tangki, lurus dengan tangkinya.
    func plate(_ index: Int) -> CGRect {
        let width = max(frames[index].width, Self.plateWidth)
        return CGRect(x: frames[index].midX - width / 2, y: 1, width: width, height: Self.plate - 1)
    }

    /// Papan suhu dan kipas, di ruang kosong antara papan CPU dan swap.
    static let coolingWidth: CGFloat = 83
    func coolingPlate(_ index: Int) -> CGRect {
        CGRect(x: frames[0].maxX + 8 + CGFloat(index) * (Self.coolingWidth + 8), y: 1, width: Self.coolingWidth, height: Self.plate - 1)
    }

    /// Papan baterai dan daya, di ruang kosong antara papan memori dan GPU.
    func powerPlate(_ index: Int) -> CGRect {
        CGRect(x: frames[1].maxX + 8 + CGFloat(index) * (Self.coolingWidth + 8), y: 1, width: Self.coolingWidth, height: Self.plate - 1)
    }

    func layer(at point: CGPoint, in tanks: [Tank]) -> TankLayer? {
        guard let index = frames.firstIndex(where: { $0.contains(point) }), index < tanks.count else { return nil }
        let height = (frames[index].maxY - point.y) / frames[index].height
        var top = 0.0
        for layer in tanks[index].layers.reversed() {
            top += layer.fraction
            if height < top { return layer }
        }
        return nil
    }
}
