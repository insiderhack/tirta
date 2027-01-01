import CoreGraphics
import simd

/// Menggambar mesin air jendela mini dari keadaan airnya.
enum MiniArt {
    private typealias Point = Sketch.Point
    private typealias Paint = Sketch.Paint

    struct Look {
        fileprivate let water, hot, second, lit, hotLit, edge, inside, steel, steelLit, mark, plate: Sketch.Paint
        fileprivate let dark: Bool

        init(_ tone: Theme.Tone) {
            let dark = tone.dark, line: Float = tone.strong ? 1 : 0.42
            func paint(_ hex: UInt32, _ alpha: Float = 1) -> Sketch.Paint {
                SIMD4(Float(hex >> 16 & 0xFF) / 255, Float(hex >> 8 & 0xFF) / 255, Float(hex & 0xFF) / 255, alpha)
            }
            self.dark = dark
            (water, hot, second) = (Theme.liquid.vector(tone), Theme.focus.vector(tone), Theme.second.vector(tone))
            lit = paint(dark ? 0xBFE0FF : 0xD8ECFF)
            hotLit = paint(dark ? 0xFFD0B0 : 0xFFE2CF)
            edge = dark ? paint(0x96ACC6, line) : paint(0x465F7D, line)
            inside = dark ? paint(0x080D14, 0.42) : paint(0xFFFFFF, 0.42)
            steel = paint(dark ? 0x3C4B5E : 0x8496A9)
            steelLit = paint(dark ? 0x8CA3BC : 0xD5E0EB)
            mark = dark ? paint(0xFFFFFF, 0.4) : paint(0x12202E, 0.35)
            plate = paint(dark ? 0x16222F : 0xEAF1F8)
        }
    }

    /// Bagian yang diam: cukup dihitung sekali untuk setiap susunan, lalu disalin ke setiap gambar.
    struct Stage {
        fileprivate var back = Sketch(), front = Sketch()
        /// Faktor lebar pipa di setiap titiknya, untuk `filled`.
        fileprivate let supply: [[Float]], drain: [[Float]]

        init(_ plan: MiniPlan, _ look: Look, isHot: Bool) {
            func narrowing(_ pipe: MiniPlan.Pipe) -> [Float] { pipe.xs.indices.map { pow(6 / max(pipe.bottom[$0] - pipe.top[$0], 0.1), 0.35) } }
            (supply, drain) = (plan.supply.map(narrowing), plan.drain.map(narrowing))
            for index in plan.supply.indices { shell(&back, plan, index, look) }
            for tank in plan.tanks { back.shape(outline(tank), look.inside) }
            walls(&front, plan, look)
            house(&front, plan, look)
            chip(&front, plan, look, isHot: isHot)
        }
    }

    static func draw(_ sketch: inout Sketch, _ plan: MiniPlan, _ water: MiniWater, _ stage: Stage, _ look: Look, isHot: Bool, time: Float) {
        sketch.add(stage.back)
        for index in plan.supply.indices {
            stream(&sketch, plan, water, index, true, stage.supply[index], look, time)
            stream(&sketch, plan, water, index, false, stage.drain[index], look, time)
        }
        for index in plan.tanks.indices { tank(&sketch, plan, water, index, look, time) }
        sketch.add(stage.front)
        whirl(&sketch, plan, water, look)
        core(&sketch, plan, look, isHot: isHot, time: time)
    }

    private static func fade(_ paint: Paint, _ alpha: Float) -> Paint { Paint(paint.x, paint.y, paint.z, paint.w * alpha) }

    private static func outline(_ tank: MiniPlan.Tank) -> [Point] {
        let box = tank.frame
        return Sketch.plate(Float(box.minX) + 0.5, Float(box.minY) + 0.3, Float(box.width) - 1, Float(box.height) - 0.6, cut: tank.cut)
    }

    /// Ujung corong di seberang pipa: atas tangki untuk pasokan, bawah tangki untuk buangan.
    private static func mouth(_ plan: MiniPlan, _ index: Int, _ isSupply: Bool) -> Float {
        isSupply ? plan.spout : plan.tanks.indices.contains(index) ? Float(plan.tanks[index].frame.maxY) : plan.lower.lowerBound
    }

    // MARK: Pipa

    private static func shell(_ sketch: inout Sketch, _ plan: MiniPlan, _ index: Int, _ look: Look) {
        for isSupply in [true, false] {
            let pipe = isSupply ? plan.supply[index] : plan.drain[index], left = pipe.end - MiniPlan.mouth, last = pipe.xs.count - 1
            sketch.band(pipe.xs.indices.map { Point(pipe.xs[$0], pipe.top[$0]) }, pipe.xs.indices.map { Point(pipe.xs[$0], pipe.bottom[$0]) }, look.inside)
            let end = mouth(plan, index, isSupply)
            if isSupply { sketch.box(left, pipe.bottom[last], MiniPlan.mouth, end - pipe.bottom[last], look.inside) }
            else { sketch.box(left, end, MiniPlan.mouth, pipe.top[last] - end, look.inside) }
        }
    }

    /// Bagian pipa yang terisi. Pipa yang lebih lebar terisi lebih rendah untuk aliran yang sama.
    private static func filled(_ flow: Float, _ height: Float, _ narrow: Float, _ power: inout Power) -> Float {
        simd_smoothstep(0, 0.02, flow) * min(max((0.26 + 0.72 * power.of(flow)) * narrow, 0), 0.94) * height
    }
    /// Pangkat yang mengingat hasil terakhirnya. Aliran di titik yang bersebelahan sering sama persis, dan `pow` termasuk mahal.
    private struct Power {
        let exponent: Float
        private var base = Float.nan, result = Float.nan
        init(_ exponent: Float) { self.exponent = exponent }
        @inline(__always) mutating func of(_ value: Float) -> Float {
            if value != base { (base, result) = (value, pow(value, exponent)) }
            return result
        }
    }
    /// Seberapa jingga airnya. Peralihannya pendek: warnanya berganti lewat batas yang ikut hanyut, bukan memudar jadi kelabu.
    private static func warmth(_ flow: SIMD2<Float>) -> Float { flow.x > 0 ? simd_smoothstep(0.4, 0.6, flow.y / flow.x) : 0 }
    private static func jet(_ flow: Float) -> Float {
        var power = Power(0.7)
        return jet(flow, &power)
    }
    private static func jet(_ flow: Float, _ power: inout Power) -> Float { simd_smoothstep(0, 0.02, flow) * (MiniPlan.mouth - 1) * min(1, 0.2 + 0.75 * power.of(flow)) }

    /// Air mengendap di dasar pipa, melandai ke hilir, lalu menyempit saat jatuh.
    private static func stream(_ sketch: inout Sketch, _ plan: MiniPlan, _ water: MiniWater, _ index: Int, _ isSupply: Bool, _ narrow: [Float], _ look: Look, _ time: Float) {
        let pipe = isSupply ? plan.supply[index] : plan.drain[index], belt = isSupply ? water.supply[index] : water.drain[index]
        let start = pipe.xs[0], lag = isSupply ? water.fraction : water.drainFraction(index), forward: Float = isSupply ? 1 : -1
        // Sel pertama pipa lebar baru penuh setelah beberapa langkah, jadi yang digambar mulai dari sel yang sudah penuh.
        let ahead: Float = isSupply ? 0 : water.slowness[index] > 1 ? 2 : 1
        func flow(_ x: Float) -> SIMD2<Float> {
            func at(_ x: Float) -> SIMD2<Float> { belt.at((isSupply ? x - start : pipe.center - x) / MiniWater.cell - lag + ahead) }
            return (at(x - 2) + 2 * at(x) + at(x + 2)) / 4
        }
        var surface: [Point] = [], middle: [Point] = [], bed: [Point] = [], tones: [Tones] = []
        let count = pipe.xs.count
        surface.reserveCapacity(count)
        middle.reserveCapacity(count)
        bed.reserveCapacity(count)
        tones.reserveCapacity(count)
        // Kadar jingganya hampir selalu sama di sepanjang pipa, jadi warnanya hanya dihitung lagi kalau berubah.
        var heat: Float = 0, tone = Tones(0, look)
        var power = Power(0.8)
        for (at, x) in pipe.xs.enumerated() {
            let part = flow(x), total = isSupply ? part.x : part.x + part.y, floor = pipe.bottom[at], roof = pipe.top[at]
            let depth = filled(total, floor - roof, narrow[at], &power), phase = forward * time
            let seed = Float(index) * 2.1 + (isSupply ? 0 : 1)
            // Alun panjang yang pelan dan riak pendek yang lebih cepat. Air dangkal tidak bisa beralun tinggi.
            let wave = min(depth / 3.5, 1) * (0.5 * sin(x * 0.17 - phase * 5 + seed) + 0.26 * sin(x * 0.39 - phase * 13 + seed * 1.7) + 0.12 * sin(x * 0.8 - phase * 21))
            surface.append(Point(x, min(max(floor - depth - wave, roof), floor)))
            middle.append(Point(x, min(max(floor - (total > 0 ? depth * part.x / total : 0) - wave, roof), floor)))
            bed.append(Point(x, floor))
            let warm = isSupply ? warmth(part) : 0
            if warm != heat { (heat, tone) = (warm, Tones(warm, look)) }
            tones.append(tone)
        }
        if isSupply {
            sketch.band(count, { surface[$0] }, { bed[$0] }, { tones[$0].water }, fadingTo: { tones[$0].deep })
        } else {
            // Unggahan mengapung di atas air yang lain.
            sketch.band(surface, middle, look.second)
            sketch.band(count, { middle[$0] }, { bed[$0] }, { tones[$0].water }, fadingTo: { tones[$0].deep })
        }
        gleam(&sketch, surface, pipe.top, look, { tones[$0] })

        // Urat cahaya yang terbawa arus menunjukkan arah alirnya. Yang dekat permukaan lebih cepat daripada yang bergesekan dengan dasar.
        let length = pipe.center - start, spacing: Float = 15, strands = Int(length / spacing) + 1
        let pace = forward * MiniWater.speed * 0.62 / (isSupply ? 1 : Float(water.slowness[index]).squareRoot())
        for number in 0..<strands {
            let seed = (Float(number * 7 + index * 3) * 0.618).truncatingRemainder(dividingBy: 1), long = 5 + 7 * seed
            let deep = 0.24 + 0.44 * (Float(number) * 0.381 + seed).truncatingRemainder(dividingBy: 1), lap = length + long
            var x = (Float(number) * lap / Float(strands) + time * pace * (1.15 - 0.5 * deep)).truncatingRemainder(dividingBy: lap)
            if x < 0 { x += lap }
            var before: (Point, Float, Paint)?, near = 1
            for step in 0..<taper.count {
                let along = Float(step) / Float(taper.count - 1), at: Float = start + x - long * (1 - along)
                guard at >= start, at <= pipe.center else { continue }
                while near < surface.count - 1, surface[near].x < at { near += 1 }
                let a = surface[near - 1], b = surface[near], share: Float = (at - a.x) / (b.x - a.x)
                let top: Float = simd_mix(a.y, b.y, share), floor: Float = simd_mix(bed[near - 1].y, bed[near].y, share)
                // Memudar di kedua ujungnya dan di air yang tipis, jadi tidak ada yang muncul atau hilang tiba-tiba.
                let thick: Float = taper[step], shine: Float = 0.62 * thick * simd_smoothstep(1.4, 3.2, floor - top)
                let now = (Point(at, simd_mix(top, floor, deep)), thick / 2, Paint(1, 1, 1, shine))
                if let before { sketch.strand(before.0, before.1, before.2, now.0, now.1, now.2) }
                before = now
            }
        }

        let last = pipe.xs.count - 1, end = mouth(plan, index, isSupply), left = pipe.end - MiniPlan.mouth
        if isSupply {
            let half = jet(water.falling[index]) * 0.45, tone = look.water + (look.hot - look.water) * heat, y = pipe.bottom[last]
            guard half > 0 else { return }
            sketch.band([Point(left, y - 0.2), Point(pipe.end, y - 0.2)], [Point(pipe.center - half, y + 3), Point(pipe.center + half, y + 3)], tone)
            sketch.box(pipe.center - half, y + 3, half * 2, end - y - 2.5, tone)
        } else if plan.tanks.indices.contains(index) {
            let half = jet(water.leaving[index]) / 2
            sketch.box(pipe.center - half, end, half * 2, surface[last].y - end + 1, look.water)
        }
    }

    /// Bentuk urat cahaya: runcing di kedua ujungnya.
    private static let taper: [Float] = (0...5).map { sin(Float($0) / 5 * .pi) }
    /// Air di dasar pipa sedikit lebih gelap daripada di permukaan.
    private static func deep(_ paint: Paint, _ look: Look) -> Paint {
        let shade: Float = look.dark ? 0.72 : 0.84
        return Paint(paint.x * shade, paint.y * shade, paint.z * shade, paint.w)
    }

    /// Semua warna air pada satu kadar jingga: permukaan, dasar, pendar, dan garis cahayanya.
    private struct Tones {
        let water, deep, glow, clear, lit: Sketch.Ink

        init(_ heat: Float, _ look: Look) {
            let paint = look.water + (look.hot - look.water) * heat
            (water, deep) = (Sketch.ink(paint), Sketch.ink(MiniArt.deep(paint, look)))
            (glow, clear) = (Sketch.ink(fade(paint, 0.5)), Sketch.ink(fade(paint, 0)))
            lit = Sketch.ink(look.lit + (look.hotLit - look.lit) * heat)
        }
    }

    /// Garis cahaya di permukaan. Pendar neonnya hanya di mode gelap.
    @inline(__always) private static func gleam(_ sketch: inout Sketch, _ surface: [Point], _ roof: [Float], _ look: Look, _ tones: (Int) -> Tones, glow: Float = 2.6) {
        if look.dark {
            sketch.band(surface.count, { surface[$0] }, { Point(surface[$0].x, max(surface[$0].y - glow, roof[$0])) }, { tones($0).glow }, fadingTo: { tones($0).clear })
        }
        sketch.band(surface.count, { Point(surface[$0].x, max(surface[$0].y - 0.45, roof[$0])) }, { Point(surface[$0].x, surface[$0].y + 0.45) }, { tones($0).lit })
    }

    // MARK: Tangki

    private static func tank(_ sketch: inout Sketch, _ plan: MiniPlan, _ water: MiniWater, _ index: Int, _ look: Look, _ time: Float) {
        let tank = plan.tanks[index], left = Float(tank.frame.minX) + 0.5, right = Float(tank.frame.maxX) - 0.5
        let top = Float(tank.frame.minY), bottom = Float(tank.frame.maxY), tall = bottom - top, center = plan.supply[index].center
        let level = water.levels[index], share = water.hots[index], falling = water.falling[index]
        let isBig = tank.frame.width > 30, hit = min(falling, 1), seed = Float(index)
        // Selalu ada selapis tipis air di dasar, tempat pancarannya jatuh.
        let still = min(top + tall * (1 - level), bottom - 1), depth = bottom - still
        func tone(_ flow: SIMD2<Float>) -> Paint { look.water + (look.hot - look.water) * warmth(flow) }
        // Air dangkal tidak bisa beriak lebih tinggi daripada dalamnya.
        let swell = ((isBig ? 0.4 : 0.3) + (isBig ? 1 : 0.5) * hit) * min(depth / 7, 1)

        func corner(_ x: Float) -> Float { max(0, tank.cut - min(x - left, right - x)) }
        // Riak menyebar dari titik jatuhnya air.
        func ripple(_ x: Float, _ phase: Float) -> Float {
            let away = abs(x - center)
            return swell * 0.5 * sin(x * 0.15 + time * 1.6 + seed + phase) + swell * exp(-away / 13) * cos(away * 0.62 - time * 8)
        }
        var xs = Array(stride(from: left, to: right, by: 1.5))
        xs.append(right)

        // Pancaran: setiap titiknya adalah air yang keluar beberapa saat lalu, makin cepat dan ramping saat jatuh. Tegangan
        // permukaan mencekiknya; yang kecil putus menjadi butiran sebelum sampai (Plateau–Rayleigh). Semuanya satu bentuk
        // yang berubah sinambung, jadi tidak pernah melompat antara utuh dan putus.
        let width = jet(falling) * 0.9, drop = still - top
        if drop > 0 {
            let start: Float = 55, pull: Float = 220, beats: Float = 9
            var l: [Point] = [], r: [Point] = [], inks: [Sketch.Ink] = [], power = Power(0.7)
            for step in 0...Int(drop.rounded(.up)) {
                let y = min(Float(step), drop), speed = (start * start + 2 * pull * y).squareRoot(), ago = (speed - start) / pull
                let parcel = water.fell(index, ago), flow = parcel.x, neck = jet(flow, &power) * 0.45 * pow(start / speed, 0.35)
                let whole = 7 + flow * 90 + max(flow - 0.2, 0) * 500, choke = simd_smoothstep(whole * 0.3, whole, y)
                let beat = ((time - ago) * beats + seed * 0.37 + 9).truncatingRemainder(dividingBy: 1), along = (beat - 0.5) / beats * speed / 1.35
                let bead = 0.95 + neck * 0.6, round = max(bead * bead - along * along, 0).squareRoot()
                let pinched = neck * (1 - (0.05 + 0.5 * choke) * cos(beat * 2 * .pi))
                let half = pinched + (round - pinched) * simd_smoothstep(0.45, 1, choke)
                l.append(Point(center - half, top + y))
                r.append(Point(center + half, top + y))
                inks.append(Sketch.ink(tone(parcel)))
            }
            sketch.band(l.count, { l[$0] }, { r[$0] }, { inks[$0] })
        }

        func layer(_ y: Float, _ phase: Float, _ strength: Float) -> [Point] {
            xs.map { x in Point(x, min(max(y + ripple(x, phase) * strength, top + corner(x)), bottom - corner(x))) }
        }
        let bed = xs.map { Point($0, bottom - corner($0)) }, surface = layer(still, 0, 1), hasHeat = share > 0.001
        if hasHeat { sketch.band(surface, bed, look.hot) }
        let calm = hasHeat ? layer(still + tall * level * share, 1.2, 0.45) : surface
        sketch.band(calm, bed, look.water)
        let shine = Tones(simd_smoothstep(0, 0.08, share), look)
        gleam(&sketch, surface, xs.map { top + corner($0) }, look, { _ in shine }, glow: 3.6)
        guard isBig else { return }
        func inside(_ x: Float) -> Float { min(max(x, left + 2.5), right - 2.5) }

        // Percikan di titik jatuh, lalu gelembung yang terseret turun dan naik lagi.
        let splash = simd_smoothstep(3, 8, drop) * simd_smoothstep(0, 1, width)
        if splash > 0 {
            let landing = tone(water.fell(index, 0.3))
            for number in 0..<4 {
                let k = Float(number), u = (time * 1.9 + k * 0.27).truncatingRemainder(dividingBy: 1), side: Float = number % 2 == 0 ? -1 : 1
                let high = (3 + 5 * hit) * (0.6 + 0.13 * k)
                sketch.disc(Point(inside(center + side * (2 + u * (5 + k))), still - high * 4 * u * (1 - u)), 0.75, fade(landing, splash * min(1, 8 * u) * (1 - u * u)), sides: 8)
            }
        }
        let room = simd_smoothstep(6, 11, depth)
        if room > 0 {
            for number in 0..<4 {
                let k = Float(number), u = (time * (0.42 + 0.07 * k) + k * 0.29).truncatingRemainder(dividingBy: 1), side: Float = number % 2 == 0 ? -1 : 1
                let sunk = u < 0.3 ? u / 0.3 : 1 - (u - 0.3) / 0.7, reach = min(depth - 4, 8 + 14 * hit)
                let spot = Point(inside(center + side * (1 + u * (4 + 2 * k)) + sin(time * 4 + k) * 0.6 * u), still + 2 + sunk * reach)
                sketch.ring(spot, 0.7 + 0.3 * Float(number % 3), 0.7, Paint(1, 1, 1, 0.6 * room * min(1, 6 * u, 6 * (1 - u))))
            }
        }
        // Garis ukur 25, 50, dan 75%.
        for mark: Float in [0.25, 0.5, 0.75] { sketch.box(left + 0.5, top + tall * mark - 0.4, mark == 0.5 ? 6 : 4, 0.9, look.mark) }
    }

    // MARK: Logam

    private static func walls(_ sketch: inout Sketch, _ plan: MiniPlan, _ look: Look) {
        for index in plan.supply.indices {
            for isSupply in [true, false] {
                let pipe = isSupply ? plan.supply[index] : plan.drain[index], left = pipe.end - MiniPlan.mouth, end = mouth(plan, index, isSupply)
                var upper = pipe.xs.indices.map { Point(pipe.xs[$0], pipe.top[$0]) }, lower = pipe.xs.indices.map { Point(pipe.xs[$0], pipe.bottom[$0]) }
                if isSupply {
                    lower.removeAll { $0.x > left + 0.1 }
                    lower.append(Point(left, end))
                    upper.append(Point(pipe.end, end))
                } else {
                    upper.removeAll { $0.x > left + 0.1 }
                    upper.append(Point(left, end))
                    lower.append(Point(pipe.end, end))
                }
                sketch.line(upper, 0.9, look.edge)
                sketch.line(lower, 0.9, look.edge)
            }
        }
        for tank in plan.tanks { sketch.line(outline(tank), 0.9, closed: true, look.edge) }

        // Klem mengikat blok pipa di ruas lurusnya.
        func clamp(_ x: Float) {
            for block in [plan.upper, plan.lower] {
                sketch.box(x, block.lowerBound - 1.4, 2.6, block.upperBound - block.lowerBound + 2.8, look.steel)
                sketch.box(x, block.lowerBound - 1.4, 0.8, block.upperBound - block.lowerBound + 2.8, look.steelLit)
            }
        }
        let start = plan.supply[0].xs[0]
        for (index, pipe) in plan.supply.enumerated() {
            let to = pipe.end - MiniPlan.mouth - 3
            if index == 0 {
                if to - start > 16 { clamp((start + to) / 2) }
            } else {
                let from = plan.supply[index - 1].end + 8
                guard to - from > 5 else { continue }
                for x in stride(from: from + (to - from).truncatingRemainder(dividingBy: 24) / 2, through: to, by: 24) { clamp(x) }
            }
        }
        // Kerah di sambungan pipa dan tangki.
        for (index, tank) in plan.tanks.enumerated() {
            let left = plan.supply[index].center - MiniPlan.mouth / 2 - 2.2
            for y in [Float(tank.frame.minY) - 1.6, Float(tank.frame.maxY) - 1.2] {
                sketch.box(left, y, MiniPlan.mouth + 4.4, 2.8, look.steel)
                sketch.box(left, y, MiniPlan.mouth + 4.4, 0.8, look.steelLit)
            }
        }
    }

    /// Rumah segi delapan untuk pusaran.
    private static func house(_ sketch: inout Sketch, _ plan: MiniPlan, _ look: Look) {
        let side = Float(plan.sink.width), house = Sketch.plate(Float(plan.sink.minX), Float(plan.sink.minY), side, side, cut: side * 0.29)
        sketch.shape(house, look.plate)
        sketch.line(house, 1, closed: true, look.edge)
    }

    /// Pusaran, tempat airnya habis.
    private static func whirl(_ sketch: inout Sketch, _ plan: MiniPlan, _ water: MiniWater, _ look: Look) {
        let radius = Float(plan.sink.width) / 2, center = Point(Float(plan.sink.midX), Float(plan.sink.midY)), pool = radius - 1.8
        sketch.disc(center, pool, fade(look.water, min(0.5 + water.swallowed * 0.4, 1)), sides: 28)
        for arm in 0..<3 {
            let curve = (0...14).map { step -> Point in
                let u = Float(step) / 14, angle = Float(arm) * 2.094 - water.spin - u * 3
                return center + Point(cos(angle), sin(angle)) * pool * (1 - u * 0.8)
            }
            sketch.line(curve, 0.9, Paint(1, 1, 1, 0.65))
        }
        let hole = Paint(0.016, 0.047, 0.094, 1)
        sketch.disc(center, pool * 0.55, fade(hole, 0.95), edge: fade(hole, 0), sides: 20)
        sketch.disc(center, pool * 0.25, hole, edge: fade(hole, 0.5), sides: 16)
    }

    /// Chip, sumber airnya. Jingga saat Mac kepanasan.
    private static func chip(_ sketch: inout Sketch, _ plan: MiniPlan, _ look: Look, isHot: Bool) {
        let x = Float(plan.chip.minX), y = Float(plan.chip.minY), side = Float(plan.chip.width), tone = isHot ? look.hot : look.water
        for pin in 0..<3 {
            let at = side * (0.27 + 0.23 * Float(pin))
            sketch.line([Point(x + at, y - 2), Point(x + at, y + side + 2)], 1.1, tone)
            sketch.line([Point(x - 2, y + at), Point(x + side / 2, y + at)], 1.1, tone)
        }
        let body = Sketch.plate(x, y, side, side, cut: side * 0.2)
        sketch.shape(body, look.plate)
        sketch.line(body, 1.1, closed: true, tone)
    }

    /// Inti chip yang berdenyut pelan.
    private static func core(_ sketch: inout Sketch, _ plan: MiniPlan, _ look: Look, isHot: Bool, time: Float) {
        let x = Float(plan.chip.minX), y = Float(plan.chip.minY), side = Float(plan.chip.width), tone = isHot ? look.hot : look.water
        let inset = side * 0.28, core = side - 2 * inset
        if look.dark { sketch.disc(Point(x + side / 2, y + side / 2), side * 0.46, fade(tone, 0.55), edge: fade(tone, 0), sides: 20) }
        sketch.shape(Sketch.plate(x + inset, y + inset, core, core, cut: side * 0.09), fade(tone, 0.85 + 0.15 * sin(time * 2.4)))
    }
}
