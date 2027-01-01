import Foundation

/// Air di jendela mini. Setiap pipa adalah ban berjalan, jadi air yang masuk di hulu pasti keluar di hilir dan tidak pernah hilang di tengah jalan.
struct MiniWater {
    /// Panjang satu sel pipa dalam titik, dan lama satu langkah pada kecepatan alirnya.
    static let cell: Float = 2, speed: Float = 95, step = cell / speed
    private static let vent: Float = 0.3

    struct Goal: Equatable {
        /// Tinggi air 0...1, dan bagian yang dipakai aplikasi teratas.
        var level: Float = 0, hot: Float = 0
    }

    struct Belt {
        private(set) var cells: [SIMD2<Float>]
        var last: Int { cells.count - 1 }

        init(length: Float) { cells = Array(repeating: .zero, count: max(2, Int((length / MiniWater.cell).rounded())) + 1) }

        mutating func push(_ water: SIMD2<Float>) -> SIMD2<Float> {
            let out = cells[last]
            for index in stride(from: last, to: 0, by: -1) { cells[index] = cells[index - 1] }
            cells[0] = water
            return out
        }
        mutating func pour(_ water: SIMD2<Float>) { cells[0] += water }

        @inline(__always) func at(_ position: Float) -> SIMD2<Float> {
            let place = min(max(position, 0), Float(last)), index = Int(place)
            return cells[index] + (cells[min(index + 1, last)] - cells[index]) * (place - Float(index))
        }
    }

    private(set) var supply: [Belt], drain: [Belt]
    /// Derasnya air yang keluar dan yang jatuh ke setiap tangki.
    private(set) var leaving: [Float], falling: [Float]
    private(set) var levels: [Float], hots: [Float]
    /// Air yang baru saja jatuh, supaya pancarannya di udara membawa deras saat ia keluar dari pipa.
    private(set) var trail: [Belt]
    /// Derasnya air yang masuk pusaran, dan putarannya.
    private(set) var swallowed: Float = 0, spin: Float = 0
    /// Semua air yang keluar dari chip dan yang habis di pusaran.
    private(set) var given: Double = 0, gone: Double = 0
    /// Pipa yang membawa data jaringan lebih lebar, jadi alirannya lebih lambat dan gelombangnya sempat terbaca.
    let slowness: [Int]

    private let network: Bool, hasTanks: Bool
    /// Data jaringan ikut air ke tangki memori; sampainya setelah melewati pipa pasokan.
    private var courier: Belt
    /// Air yang sedang dikirim jingga atau biru. Batas naik dan turunnya berbeda supaya tidak bolak-balik di sekitar satu angka.
    private var warm: [Bool]
    private var planned: [Float], eased: [Goal], held: [Float], traffic = SIMD2<Float>()
    private var tick = 0, debt: Float = 0, time: Float = 0

    init(_ plan: MiniPlan, _ goals: [Goal], traffic: SIMD2<Float>) {
        (network, hasTanks) = (plan.carriesNetwork, !plan.tanks.isEmpty)
        supply = plan.supply.map { Belt(length: $0.center - $0.xs[0] + plan.spout - plan.upper.lowerBound) }
        drain = plan.drain.map { Belt(length: $0.center - $0.xs[0]) }
        courier = Belt(length: Float(supply[supply.count - 1].last) * Self.cell)
        let lanes = supply.count, isNetwork = network
        slowness = (0..<lanes).map { isNetwork && $0 == lanes - 1 ? 5 : 1 }
        (leaving, falling, held) = (Array(repeating: 0, count: lanes), Array(repeating: 0, count: lanes), Array(repeating: 0, count: lanes))
        warm = goals.map { $0.hot > 0.45 }
        trail = (0..<lanes).map { _ in Belt(length: 0.6 * Self.speed) }
        (levels, planned, hots, eased) = (goals.map(\.level), goals.map(\.level), goals.map(\.hot), goals)
        self.traffic = network ? traffic : .zero
        settle(goals, traffic: traffic)
    }

    /// Langsung ke keadaan akhirnya, tanpa menunggu air mengalir.
    mutating func settle(_ goals: [Goal], traffic: SIMD2<Float>) {
        self.traffic = network ? traffic : .zero
        eased = goals
        for _ in 0..<900 { advanceStep(goals, traffic) }
        for index in goals.indices { (levels[index], planned[index], hots[index]) = (goals[index].level, goals[index].level, goals[index].hot) }
    }

    /// Alirannya kecil dan tidak sedang berubah, jadi yang bergerak tinggal riak halusnya.
    func isCalm(_ goals: [Goal], traffic target: SIMD2<Float>) -> Bool {
        let isSteady = zip(levels, goals).allSatisfy { abs($0 - $1.level) < 0.04 }
        let change = network ? max(abs(traffic.x - target.x), abs(traffic.y - target.y)) : 0
        return isSteady && change < 0.03 && max(falling.max() ?? 0, leaving.max() ?? 0) < 0.45
    }

    /// Air yang sedang ada di pipa dan tangki.
    var stored: Double {
        var sum = levels.reduce(0) { $0 + Double($1) } / Double(Self.step)
        for belt in supply { sum += belt.cells.reduce(0) { $0 + Double($1.x) } }
        for (index, belt) in drain.enumerated() { sum += belt.cells.reduce(0) { $0 + Double($1.x + $1.y) } * Double(slowness[index]) }
        return sum
    }

    /// Bagian langkah yang sudah lewat, supaya gerakannya halus di antara dua langkah.
    var fraction: Float { debt / Self.step }
    /// Derasnya air yang keluar dari pipa `ago` detik yang lalu; y = bagian yang jingga.
    func fell(_ index: Int, _ ago: Float) -> SIMD2<Float> { trail[index].at(ago / Self.step + fraction) }
    func drainFraction(_ index: Int) -> Float { (Float((tick + slowness[index] - 1) % slowness[index]) + fraction) / Float(slowness[index]) }

    mutating func advance(_ dt: Float, _ goals: [Goal], traffic: SIMD2<Float>) {
        debt += dt
        while debt >= Self.step {
            debt -= Self.step
            advanceStep(goals, traffic)
        }
        spin = (spin + dt * (1 + 3.2 * min(swallowed, 1.8))).truncatingRemainder(dividingBy: 2 * .pi)
    }

    private mutating func advanceStep(_ goals: [Goal], _ target: SIMD2<Float>) {
        let dt = Self.step, last = supply.count - 1
        time = (time + dt).truncatingRemainder(dividingBy: 3600)
        // Data datang tiap beberapa detik, jadi derasnya berubah pelan supaya membentuk gelombang.
        if network { traffic += (target - traffic) * dt * 1.6 }
        let sent = traffic.x + traffic.y, arrived = courier.push(traffic)
        var poured = Array(repeating: SIMD2<Float>(), count: supply.count)
        for index in goals.indices {
            // Angka baru datang tiap detik; kerannya diputar pelan supaya alirannya membesar dan mengecil, tidak melompat.
            eased[index].level += (goals[index].level - eased[index].level) * dt * 5
            let goal = eased[index].level + 0.006 * sin(time * 0.9 + Float(index) * 2)
            let extra = index == last ? sent : 0, passing = index == last ? arrived.x + arrived.y : 0
            // Torricelli: makin tinggi airnya, makin deras keluarnya. Yang harus naik diberi air lebih, yang harus turun dibuka lebih lebar.
            func vent(_ level: Float) -> Float { Self.vent * level.squareRoot() + min(max((level - goal) * 3, 0), 1) }
            let plan = planned[index], out = vent(levels[index])
            // Sumbernya tidak pernah mati: saat tangki harus turun, alirannya mengecil dan sisanya dibuang lebih deras.
            let calm = Self.vent * plan.squareRoot(), need = min(max(calm + (goal - plan) * 3, 0.02 + calm * 0.35) + extra, 2.4)
            planned[index] = min(max(plan + (need - extra - vent(plan)) * dt, 0.005), 0.995)
            warm[index] = goals[index].hot > (warm[index] ? 0.38 : 0.5)
            let arriving = supply[index].push(SIMD2(need, warm[index] ? need : 0)), landed = arriving.x
            given += Double(need)
            _ = trail[index].push(arriving)
            levels[index] = min(max(levels[index] + (landed - passing - out) * dt, 0.005), 0.995)
            hots[index] += (goals[index].hot - hots[index]) * dt * 1.1
            (leaving[index], falling[index]) = (out + passing, landed)
            poured[index] = index == last ? SIMD2(out + arrived.x, arrived.y) : SIMD2(out, 0)
        }
        if !hasTanks {
            let landed = supply[0].push(SIMD2(0.2 + sent, 0)).x
            given += Double(0.2 + sent)
            (leaving[0], falling[0]) = (landed, landed)
            poured[0] = SIMD2(landed - arrived.y, arrived.y)
        }
        var total: Float = 0
        for index in drain.indices {
            let slow = slowness[index]
            if tick % slow == 0 {
                let out = drain[index].push(.zero)
                held[index] = out.x + out.y
                gone += Double(held[index]) * Double(slow)
            }
            total += held[index]
            drain[index].pour(poured[index] / Float(slow))
        }
        tick = (tick + 1) % 5000
        swallowed = total
    }

    /// Derasnya aliran untuk satu laju jaringan; akar membuat unduhan kecil tetap terlihat.
    static func flow(_ rate: Double) -> Float { 0.02 + 0.68 * Float(pow(min(max(rate, 0) / 1.2e7, 1), 0.55)) }
}
