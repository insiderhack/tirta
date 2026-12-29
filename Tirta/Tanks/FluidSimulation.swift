import Foundation
import simd

/// Air yang jatuh dari mulut pipa. Angkanya dipakai bersama oleh simulasi dan shader supaya keduanya selalu cocok.
enum Fall {
    static let speed: Float = 170, gravity: Float = 1300
    /// Laju ujung air di dalam pipa, titik per detik.
    static let pipeSpeed: Float = 1300
    static let samples = 72, rate: Float = 50

    /// Lama jatuh sejauh `distance` titik.
    static func time(_ distance: Float) -> Float {
        ((speed * speed + 2 * gravity * max(distance, 0)).squareRoot() - speed) / gravity
    }
}

/// Fisika satu tangki: isi yang bergerak halus, permukaan yang merambat, gelembung, dan percikan.
/// Satuan panjang adalah titik layar, y dihitung dari dasar tangki ke atas.
struct FluidSimulation {
    static let columns = 40

    /// Nilai yang menuju targetnya seperti pegas teredam: tanpa sentakan di awal maupun akhir.
    struct Spring {
        var value: Float
        var velocity: Float = 0
        mutating func step(to target: Float, stiffness: Float, _ dt: Float) {
            let decay = exp(-stiffness * dt), offset = value - target
            let drive = (velocity + stiffness * offset) * dt
            value = target + (offset + drive) * decay
            velocity = (velocity - stiffness * drive) * decay
        }
    }

    struct Layer {
        var id: String
        var kind: TankLayer.Kind
        var fraction = Spring(value: 0)
        var activity = Spring(value: 0)
        var focus = Spring(value: 0)
        /// Batas bawah dan atas dalam titik, dihitung ulang tiap frame.
        var bottom: Float = 0
        var top: Float = 0
        var spawn: Float = 0
        /// Urutan gelembung yang sudah lahir, untuk menggilir titik lahirnya.
        var born = 0
    }

    struct Particle {
        enum Kind { case bubble, rest, pop, drop }
        var kind: Kind
        var layer: String
        var x, y, radius: Float
        var velocity = SIMD2<Float>()
        /// Gerak menyamping dari jalur yang berkelok.
        var weave: Float = 0
        var age: Float = 0
        var phase: Float = .random(in: 0...6.28)
    }

    /// false untuk swap: airnya masuk lewat pipa samping, bukan jatuh dari atas.
    var hasNozzle = true
    /// Swap berubah pelan, jadi alirannya diperkuat supaya terlihat.
    var gain: Float = 1

    /// Dari permukaan ke dasar, sama seperti `Tank.layers`.
    private(set) var layers: [Layer] = []
    private(set) var particles: [Particle] = []
    /// Simpangan permukaan terhadap level sebenarnya; rata-ratanya selalu nol.
    private(set) var heights = [Float](repeating: 0, count: columns)
    /// 0...1: seberapa deras pipa masuk dan pipa buang.
    private(set) var inflow: Float = 0
    private(set) var outflow: Float = 0
    /// Riwayat derasnya pipa masuk, terbaru di depan. Dari sini shader tahu air mana yang sudah sampai di mana.
    private(set) var history = [Float](repeating: 0, count: Fall.samples)
    /// Umur data terbaru di `history`, dalam satuan data.
    private(set) var historyShift: Float = 0
    /// Derasnya air yang sedang menyentuh permukaan.
    private(set) var landing: Float = 0
    /// Isi yang ditampilkan menunggu air sampai; `source` langsung mengikuti data dan menentukan derasnya pipa.
    private var shown: Tank?
    private var latest: Tank?
    private var due: Float = 0
    private var source = Spring(value: 0)
    private var tankHeight: Float = 1
    private var speeds = [Float](repeating: 0, count: columns)
    private var width: Float = 1
    private var isFirst = true

    var level: Float { layers.first?.top ?? 0 }

    mutating func step(_ tank: Tank, focus: String?, size: CGSize, still: Bool, reach: Float = 0, _ dt: Float) {
        width = Float(size.width)
        let height = Float(size.height)
        tankHeight = height
        // Jarak waktu dari chip ke permukaan air.
        let journey = hasNozzle ? reach / Fall.pipeSpeed + Fall.time(height - level) : 0
        moveLayers(still ? tank : arrived(tank, after: journey, dt), focus, height, still, dt)
        guard !still else {
            (particles, inflow, outflow, landing) = ([], 0, 0, 0)
            for index in history.indices { history[index] = 0 }
            for index in heights.indices { (heights[index], speeds[index]) = (0, 0) }
            return
        }

        // Kecepatan isi per detik menentukan pipa mana yang mengalir. Perubahan sangat kecil diabaikan.
        let oldFill = source.value
        source.step(to: tank.layers.reduce(0) { $0 + Float($1.fraction) }, stiffness: 3.2, dt)
        let rate = dt > 0 ? (source.value - oldFill) / dt : 0
        // Naik 1% per detik hanya menetes; 15% per detik mengucur penuh.
        func flow(_ value: Float) -> Float { pow(simd_smoothstep(0.004, 0.15, value * gain), 0.6) }
        func ease(_ now: Float, _ goal: Float) -> Float { now + (goal - now) * (1 - exp(-dt * (goal > now ? 16 : 2.4))) }
        // Saat app baru dibuka tangki terisi dari nol; itu bukan kenaikan beban.
        inflow = ease(inflow, isFirst ? 0 : flow(rate))
        outflow = ease(outflow, isFirst ? 0 : flow(-rate))
        if isFirst, !tank.layers.isEmpty, abs(rate) < 0.002, oldFill > 0.001 { isFirst = false }

        historyShift += dt * Fall.rate
        while historyShift >= 1 {
            historyShift -= 1
            history.removeLast()
            history.insert(inflow, at: 0)
        }
        let before = landing
        landing = hasNozzle ? past(journey) : 0
        // Sentuhan pertama: cipratan mahkota ke dua sisi.
        if before < 0.12, landing >= 0.12 { for _ in 0..<12 { splash(1) } }

        ripple(dt)
        spawn(dt)
        moveParticles(dt)
    }

    /// Derasnya pipa `lag` detik yang lalu.
    private func past(_ lag: Float) -> Float {
        let place = min(max(lag * Fall.rate - historyShift, 0), Float(Fall.samples) - 1.001)
        return simd_mix(history[Int(place)], history[Int(place) + 1], place - Float(Int(place)))
    }

    /// Kenaikan baru ditampilkan setelah airnya jatuh sampai ke permukaan. Penurunan langsung ditampilkan.
    private mutating func arrived(_ tank: Tank, after journey: Float, _ dt: Float) -> Tank {
        func total(_ tank: Tank?) -> Double { tank?.layers.reduce(0) { $0 + $1.fraction } ?? 0 }
        func same(_ a: Tank, _ b: Tank) -> Bool {
            a.layers.count == b.layers.count && zip(a.layers, b.layers).allSatisfy { $0.id == $1.id && $0.fraction == $1.fraction }
        }
        due -= dt
        if latest.map({ !same($0, tank) }) ?? true {
            // Data baru saat air masih jatuh tidak mengulang waktu tunggunya.
            due = !isFirst && total(tank) > total(shown) + 0.004 ? (due > 0 ? min(due, journey) : journey) : 0
            latest = tank
        }
        if due <= 0 || shown == nil { shown = tank }
        return shown ?? tank
    }

    func height(at x: Float) -> Float {
        let u = min(max(x / width, 0), 1) * Float(Self.columns - 1)
        let index = min(Int(u), Self.columns - 2)
        return simd_mix(heights[index], heights[index + 1], u - Float(index))
    }

    /// Gelombang makin lemah di kedalaman, jadi lapisan bawah hanya bergoyang sedikit.
    func sway(x: Float, y: Float) -> Float { height(at: x) * exp(-max(level - y, 0) / 55) }

    // MARK: - Langkah simulasi

    private mutating func moveLayers(_ tank: Tank, _ focus: String?, _ height: Float, _ still: Bool, _ dt: Float) {
        let old = Dictionary(layers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var next = tank.layers.map { target in
            var layer = old[target.id] ?? Layer(id: target.id, kind: target.kind)
            layer.kind = target.kind
            if still {
                layer.fraction = Spring(value: Float(target.fraction))
                layer.focus = Spring(value: target.id == focus ? 1 : 0)
            } else {
                layer.fraction.step(to: Float(target.fraction), stiffness: 3.2, dt)
                layer.activity.step(to: Float(target.activity), stiffness: 3, dt)
                layer.focus.step(to: target.id == focus ? 1 : 0, stiffness: 9, dt)
            }
            return layer
        }
        // Lapisan yang hilang menyusut dulu, tidak lenyap mendadak.
        let current = Set(tank.layers.map(\.id))
        for var layer in layers where !current.contains(layer.id) && layer.fraction.value > 0.001 && next.count < 12 {
            layer.fraction.step(to: 0, stiffness: 5, dt)
            layer.activity.step(to: 0, stiffness: 5, dt)
            layer.focus.step(to: 0, stiffness: 9, dt)
            next.insert(layer, at: max(next.count - 2, 0))
        }
        var top: Float = 0
        for index in next.indices.reversed() {
            next[index].bottom = top
            top += max(next[index].fraction.value, 0) * height
            next[index].top = top
        }
        layers = next
    }

    /// Gelombang permukaan satu dimensi. Tegangan permukaan membuat riak pendek merambat lebih cepat,
    /// dan kekentalan membuatnya lebih cepat hilang daripada ayunan yang panjang.
    private mutating func ripple(_ dt: Float) {
        let count = Self.columns, center = Float(count - 1) / 2
        let steps = max(Int((dt * 100).rounded(.up)), 1), h = dt / Float(steps)
        let push = landing * 300, pull = hasNozzle ? outflow * 120 : 0
        let limit = min(level * 0.5, 11)
        heights.withUnsafeMutableBufferPointer { y in
            speeds.withUnsafeMutableBufferPointer { v in
                for _ in 0..<steps {
                    let jitter = Float.random(in: 0.4...1.6)
                    for i in 0..<count {
                        let a = max(i - 1, 0), b = min(i + 1, count - 1)
                        let curve = y[a] + y[b] - 2 * y[i]
                        let stiff = y[max(i - 2, 0)] - 4 * y[a] + 6 * y[i] - 4 * y[b] + y[min(i + 2, count - 1)]
                        var force = 1900 * curve - 260 * stiff - 14 * y[i] - 1.7 * v[i] + 5 * (v[a] + v[b] - 2 * v[i])
                        if push + pull > 1 {
                            let d = (Float(i) - center) / 2.6
                            force -= (push * jitter + pull) * exp(-d * d)
                        }
                        v[i] += force * h
                    }
                    var mean: Float = 0
                    for i in 0..<count { y[i] += v[i] * h; mean += y[i] }
                    mean /= Float(count)
                    for i in 0..<count { y[i] = min(max(y[i] - mean, -limit), limit) }
                }
            }
        }
    }

    private mutating func disturb(at x: Float, _ amount: Float) {
        let index = min(max(Int(x / width * Float(Self.columns - 1)), 1), Self.columns - 2)
        speeds[index] += amount
        speeds[index - 1] += amount * 0.5
        speeds[index + 1] += amount * 0.5
    }

    private mutating func spawn(_ dt: Float) {
        for index in layers.indices {
            let layer = layers[index], thickness = layer.top - layer.bottom, activity = layer.activity.value
            guard thickness > 5, activity > 0.03, particles.count < 110 else { continue }
            layers[index].spawn += pow(activity, 1.2) * thickness * width / 900 * dt
            while layers[index].spawn > 1, particles.count < 110 {
                layers[index].spawn -= 1
                layers[index].born += 1
                let turn = layers[index].born
                // Seperti di gelas soda: kebanyakan gelembung lahir berurutan dari beberapa titik tetap di dasar,
                // dan setiap titik punya ukuran khasnya. Sisanya muncul di mana saja, sesekali besar.
                let isTrain = turn % 3 != 0, site = Float((turn / 3 * 2 + turn % 3) % 7)
                func scatter(_ seed: Float) -> Float { (site * 0.618 + seed + Float(index) * 0.27).truncatingRemainder(dividingBy: 1) }
                let size = isTrain ? 1.1 + 1.9 * scatter(0.4) : 1.3 + 4.6 * pow(Float.random(in: 0...1), 2.1)
                let radius = min(size, thickness * 0.3), room = max(width - 2 * radius - 6, 1)
                particles.append(Particle(kind: .bubble, layer: layer.id,
                                          x: radius + 3 + room * (isTrain ? scatter(0.13) : .random(in: 0...1)),
                                          y: layer.bottom + radius + (isTrain ? 0 : .random(in: 0...0.6) * thickness), radius: radius))
            }
        }
        // Percikan di titik jatuhnya air.
        guard landing > 0.06 else { return }
        if Float.random(in: 0...1) < (6 + 44 * landing) * dt { splash(landing) }
        // Udara yang ikut terseret masuk: melebar seperti kerucut, dan sedalam dorongan airnya, lalu naik lagi.
        if let top = layers.first, top.top - top.bottom > 16, particles.count < 150,
           Float.random(in: 0...1) < 24 * landing * dt {
            var bubble = Particle(kind: .bubble, layer: top.id, x: width / 2 + .random(in: -5...5), y: level - 9,
                                  radius: 0.9 + 2.4 * pow(.random(in: 0...1), 2))
            let plunge = .random(in: 90...260) * (0.35 + 0.65 * landing)
            bubble.velocity = SIMD2(plunge * .random(in: -0.24...0.24), -plunge)
            particles.append(bubble)
        }
    }

    /// Satu butir cipratan yang terlempar ke samping atas.
    private mutating func splash(_ strength: Float) {
        guard particles.count < 170, level > 1 else { return }
        let side: Float = Bool.random() ? 1 : -1, force = 0.45 + 0.55 * strength
        var drop = Particle(kind: .drop, layer: "", x: width / 2 + side * .random(in: 3...8), y: level + 1,
                            radius: 1.0 + 2.1 * pow(.random(in: 0...1), 2.2))
        // Butir kecil terlempar lebih jauh.
        let light = 1.28 - drop.radius * 0.17
        drop.velocity = SIMD2(side * .random(in: 18...105), .random(in: 70...205)) * force * light
        particles.append(drop)
    }

    private mutating func moveParticles(_ dt: Float) {
        var bounds: [String: (bottom: Float, top: Float)] = [:]
        for layer in layers { bounds[layer.id] = (layer.bottom, layer.top) }
        let surface = level
        var hits: [(Float, Float)] = [], jets: [Particle] = []
        for index in particles.indices {
            var p = particles[index]
            p.age += dt
            switch p.kind {
            case .bubble:
                guard let layer = bounds[p.layer] else { p.age = 99; break }
                // Gas terlarut terus masuk, jadi gelembung membesar sambil naik.
                p.radius = min(p.radius + 0.32 * dt, max(p.radius, min(6.4, (layer.top - layer.bottom) * 0.3)))
                let rise = Bubble.rise(p.radius) * Bubble.pace
                p.velocity.y += (rise - p.velocity.y) * (1 - exp(-dt * 3.5))
                // Yang kecil naik lurus, yang besar berkelok sampai sekitar 27 derajat.
                p.weave = cos(p.age * (7.2 - p.radius * 0.45) + p.phase) * max(p.velocity.y, 0) * 0.5 * Bubble.unsteady(p.radius)
                let suction = (width / 2 - p.x) * outflow * 0.5
                p.velocity.x *= exp(-dt * 3)
                p.x += (p.weave + suction + p.velocity.x) * dt
                p.y += p.velocity.y * dt
                if p.y < layer.bottom + p.radius + 1 { p.y = layer.bottom + p.radius + 1; p.velocity.y = max(p.velocity.y, 0) }
                p.x = min(max(p.x, p.radius + 1), width - p.radius - 1)
                if p.y + p.radius * 0.6 >= layer.top {
                    if layer.top >= surface - 0.5 {
                        p.kind = .rest
                        p.age = 0
                    } else if let above = layers.last(where: { $0.top > layer.top + 0.01 }) {
                        // Menembus ke lapisan di atasnya; gelembung hanya habis di permukaan.
                        p.layer = above.id
                    }
                }
            case .rest:
                // Mengapung sebentar sampai selaputnya menipis dan pecah.
                p.y = surface - p.radius * 0.35
                p.weave *= exp(-dt * 12)
                guard p.age > 0.08 + 0.05 * p.phase else { break }
                p.kind = .pop
                p.age = 0
                hits.append((p.x, p.radius * 5))
                // Rongga bekasnya menutup dan melontarkan sebutir tetes kecil ke atas.
                if p.radius > 1.3, p.phase < 3.6 {
                    var drop = Particle(kind: .drop, layer: "", x: p.x, y: surface + 1, radius: 0.65 + p.radius * 0.1)
                    drop.velocity = SIMD2(.random(in: -9...9), 175 - p.radius * 14)
                    jets.append(drop)
                }
            case .pop:
                p.y = surface
                if p.age > 0.22 { p.age = 99 }
            case .drop:
                p.velocity.y -= 560 * dt
                p.x += p.velocity.x * dt
                p.y += p.velocity.y * dt
                if p.y > tankHeight - 4 { p.y = tankHeight - 4; p.velocity.y = min(p.velocity.y, 0) }
                if p.x < 3 || p.x > width - 3 { p.velocity.x *= -0.4; p.x = min(max(p.x, 3), width - 3) }
                if p.y < surface, p.velocity.y < 0 { hits.append((p.x, -p.radius * 9)); p.age = 99 }
            }
            particles[index] = p
        }
        particles.removeAll { $0.age >= 99 }
        particles += jets
        for (x, amount) in hits { disturb(at: x, amount) }
    }

    /// Kemiringan (radian) dan lebar dibanding tinggi. Gelembung besar pipih, tegak lurus arah geraknya, dan sedikit berdenyut.
    func shape(of p: Particle) -> SIMD2<Float> {
        let pulse = 0.07 * sin(p.age * 12 + p.phase) * Bubble.unsteady(p.radius)
        return SIMD2(atan2(p.weave, max(p.velocity.y, 20)), p.kind == .rest ? 1.1 : Bubble.aspect(p.radius) + pulse)
    }

    /// Transparansi dan radius untuk digambar: lahir kecil, memudar di batas lapisan.
    func appearance(of p: Particle) -> (radius: Float, alpha: Float) {
        switch p.kind {
        case .bubble:
            let birth = simd_smoothstep(0, 0.55, p.age)
            return (p.radius * (0.25 + 0.75 * birth), birth)
        case .rest: return (p.radius, 1)
        case .pop:
            let t = p.age / 0.22
            return (p.radius * (1 + 0.7 * t), (1 - t) * (1 - t))
        case .drop:
            return (p.radius, 1)
        }
    }
}
