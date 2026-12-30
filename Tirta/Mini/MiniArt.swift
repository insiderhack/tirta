import CoreGraphics
import simd

/// Menggambar mesin air jendela mini dari keadaan airnya.
enum MiniArt {
    private typealias Point = Sketch.Point
    private typealias Paint = Sketch.Paint

    struct Look {
        fileprivate let water, hot, second, lit, hotLit, edge, inside, steel, steelLit, mark, plate: Sketch.Paint
        fileprivate let dark: Bool

        init(dark: Bool) {
            func paint(_ hex: UInt32, _ alpha: Float = 1) -> Sketch.Paint {
                SIMD4(Float(hex >> 16 & 0xFF) / 255, Float(hex >> 8 & 0xFF) / 255, Float(hex & 0xFF) / 255, alpha)
            }
            self.dark = dark
            (water, hot, second) = (Theme.liquid.vector(dark: dark), Theme.focus.vector(dark: dark), Theme.second.vector(dark: dark))
            lit = paint(dark ? 0xBFE0FF : 0xD8ECFF)
            hotLit = paint(dark ? 0xFFD0B0 : 0xFFE2CF)
            edge = dark ? paint(0x96ACC6, 0.42) : paint(0x465F7D, 0.42)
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

        init(_ plan: MiniPlan, _ look: Look, isHot: Bool) {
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
            stream(&sketch, plan, water, index, true, look, time)
            stream(&sketch, plan, water, index, false, look, time)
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
    private static func filled(_ flow: Float, _ height: Float) -> Float {
        flow < 0.004 ? 0 : min(max((0.26 + 0.72 * pow(flow, 0.8)) * pow(6 / max(height, 0.1), 0.35), 0), 0.94) * height
    }
    private static func jet(_ flow: Float) -> Float { flow < 0.004 ? 0 : (MiniPlan.mouth - 1) * min(1, 0.2 + 0.75 * pow(flow, 0.7)) }

    /// Air mengendap di dasar pipa, melandai ke hilir, lalu menyempit saat jatuh.
    private static func stream(_ sketch: inout Sketch, _ plan: MiniPlan, _ water: MiniWater, _ index: Int, _ isSupply: Bool, _ look: Look, _ time: Float) {
        let pipe = isSupply ? plan.supply[index] : plan.drain[index], belt = isSupply ? water.supply[index] : water.drain[index]
        let start = pipe.xs[0], lag = isSupply ? water.fraction : water.drainFraction(index), forward: Float = isSupply ? 1 : -1
        func flow(_ x: Float) -> SIMD2<Float> {
            func at(_ x: Float) -> SIMD2<Float> { belt.at((isSupply ? x - start : pipe.center - x) / MiniWater.cell - lag + (isSupply ? 0 : 1)) }
            return (at(x - 2) + 2 * at(x) + at(x + 2)) / 4
        }
        var surface: [Point] = [], middle: [Point] = [], bed: [Point] = [], heat: [Float] = []
        for (at, x) in pipe.xs.enumerated() {
            let part = flow(x), total = isSupply ? part.x : part.x + part.y, floor = pipe.bottom[at], roof = pipe.top[at]
            let depth = filled(total, floor - roof), phase = forward * time
            let wave = depth > 0 ? 0.42 * sin(x * 0.24 - phase * 6 + Float(index)) + 0.2 * sin(x * 0.51 - phase * 9) : 0
            surface.append(Point(x, min(max(floor - depth - wave, roof), floor)))
            middle.append(Point(x, min(max(floor - (total > 0 ? depth * part.x / total : 0) - wave, roof), floor)))
            bed.append(Point(x, floor))
            heat.append(isSupply && total > 0 ? simd_smoothstep(0.35, 0.55, part.y / total) : 0)
        }
        if isSupply {
            sketch.band(surface, bed, { look.water + (look.hot - look.water) * heat[$0] })
        } else {
            // Unggahan mengapung di atas air yang lain.
            sketch.band(surface, middle, look.second)
            sketch.band(middle, bed, look.water)
        }
        gleam(&sketch, surface, pipe.top, look, heat: heat)

        // Kilau yang terbawa arus menunjukkan arah alirnya.
        let length = pipe.center - start, spacing: Float = 19, lap = length + spacing
        let pace = forward * MiniWater.speed * 0.6 / (isSupply ? 1 : Float(water.slowness[index]).squareRoot())
        for number in 0..<Int(lap / spacing + 1) {
            var x = (Float(number) * spacing + time * pace).truncatingRemainder(dividingBy: lap)
            if x < 0 { x += lap }
            guard x + 4 < length, let a = blend(surface, bed, start + x), let b = blend(surface, bed, start + x + 4) else { continue }
            sketch.line([a, b], 0.8, Paint(1, 1, 1, 0.55))
        }

        let last = pipe.xs.count - 1, end = mouth(plan, index, isSupply), left = pipe.end - MiniPlan.mouth
        if isSupply {
            let half = jet(water.falling[index]) * 0.45, tone = look.water + (look.hot - look.water) * (heat[last]), y = pipe.bottom[last]
            guard half > 0 else { return }
            sketch.band([Point(left, y - 0.2), Point(pipe.end, y - 0.2)], [Point(pipe.center - half, y + 3), Point(pipe.center + half, y + 3)], tone)
            sketch.box(pipe.center - half, y + 3, half * 2, end - y - 2.5, tone)
        } else if plan.tanks.indices.contains(index) {
            let half = jet(water.leaving[index]) / 2
            sketch.box(pipe.center - half, end, half * 2, surface[last].y - end + 1, look.water)
        }
    }

    /// Titik di antara permukaan dan dasar air pada satu tempat, atau nil kalau airnya terlalu tipis.
    private static func blend(_ surface: [Point], _ bed: [Point], _ x: Float) -> Point? {
        guard let next = surface.firstIndex(where: { $0.x >= x }), next > 0 else { return nil }
        let share = (x - surface[next - 1].x) / (surface[next].x - surface[next - 1].x)
        let top = simd_mix(surface[next - 1], surface[next], Point(repeating: share)), floor = simd_mix(bed[next - 1], bed[next], Point(repeating: share))
        return floor.y - top.y < 2.4 ? nil : Point(x, top.y + (floor.y - top.y) * 0.45)
    }

    /// Garis cahaya di permukaan. Pendar neonnya hanya di mode gelap.
    private static func gleam(_ sketch: inout Sketch, _ surface: [Point], _ roof: [Float], _ look: Look, heat: [Float], glow: Float = 2.6) {
        if look.dark {
            let above = surface.indices.map { Point(surface[$0].x, max(surface[$0].y - glow, roof[$0])) }
            sketch.band(surface, above, { fade(look.water + (look.hot - look.water) * heat[$0], 0.5) }, fadingTo: fade(look.water + (look.hot - look.water) * heat[0], 0))
        }
        let upper = surface.indices.map { Point(surface[$0].x, max(surface[$0].y - 0.45, roof[$0])) }
        let lower = surface.map { Point($0.x, $0.y + 0.45) }
        sketch.band(upper, lower, { look.lit + (look.hotLit - look.lit) * heat[$0] })
    }

    // MARK: Tangki

    private static func tank(_ sketch: inout Sketch, _ plan: MiniPlan, _ water: MiniWater, _ index: Int, _ look: Look, _ time: Float) {
        let tank = plan.tanks[index], left = Float(tank.frame.minX) + 0.5, right = Float(tank.frame.maxX) - 0.5
        let top = Float(tank.frame.minY), bottom = Float(tank.frame.maxY), tall = bottom - top, center = plan.supply[index].center
        let level = water.levels[index], share = water.hots[index], falling = water.falling[index]
        let isBig = tank.frame.width > 30, hit = min(falling, 1), seed = Float(index)
        let still = top + tall * (1 - level), isHot = share > 0.45, tone = isHot ? look.hot : look.water
        let swell: Float = (isBig ? 0.4 : 0.3) + (isBig ? 1 : 0.5) * hit

        func corner(_ x: Float) -> Float { max(0, tank.cut - min(x - left, right - x)) }
        // Riak menyebar dari titik jatuhnya air.
        func ripple(_ x: Float, _ phase: Float) -> Float {
            let away = abs(x - center)
            return swell * 0.5 * sin(x * 0.15 + time * 1.6 + seed + phase) + swell * exp(-away / 13) * cos(away * 0.62 - time * 8)
        }
        var xs = Array(stride(from: left, to: right, by: 1.5))
        xs.append(right)

        // Pancaran: aliran kecil pecah menjadi tetesan sebelum sampai di permukaan (Plateau–Rayleigh).
        let width = jet(falling) * 0.9, drop = still - top
        if drop > 0, width > 0 {
            let solid = min(drop, falling > 0.34 ? 999 : 5 + falling * 50), breaks = solid < drop
            var l: [Point] = [], r: [Point] = []
            for step in 0...Int(solid.rounded(.up)) {
                let y = min(Float(step), solid)
                var half = width / 2 / pow(1 + y / 9, 0.25)
                if breaks {
                    half *= y / solid > 0.55 ? 1 + 0.35 * sin(y * 1.3 - time * 16) * (y / solid) : 1
                    half *= min(1, (solid - y) / 2.5 + 0.15)
                } else { half *= 1 + 0.05 * sin(y * 0.8 - time * 14) }
                l.append(Point(center - half, top + y))
                r.append(Point(center + half, top + y))
            }
            sketch.band(l, r, tone)
            if breaks {
                for number in 0..<3 {
                    let u = (time * 2.6 + Float(number) / 3).truncatingRemainder(dividingBy: 1), radius = max(0.8, width * 0.42)
                    let y = top + solid + (drop - solid) * (u * 0.45 + u * u * 0.55)
                    sketch.disc(Point(center, y), Point(radius * (1 - 0.12 * u), radius * (1 + 0.35 * u)), tone, sides: 10)
                }
            }
        }

        func layer(_ y: Float, _ phase: Float, _ strength: Float) -> [Point] {
            xs.map { x in Point(x, min(max(y + ripple(x, phase) * strength, top + corner(x)), bottom - corner(x))) }
        }
        let bed = xs.map { Point($0, bottom - corner($0)) }, surface = layer(still, 0, 1), hasHeat = share > 0.01
        if hasHeat { sketch.band(surface, bed, look.hot) }
        let calm = hasHeat ? layer(still + tall * level * share, 1.2, 0.45) : surface
        sketch.band(calm, bed, look.water)
        gleam(&sketch, surface, xs.map { top + corner($0) }, look, heat: Array(repeating: hasHeat ? 1 : 0, count: xs.count), glow: 3.6)
        guard isBig else { return }
        func inside(_ x: Float) -> Float { min(max(x, left + 2.5), right - 2.5) }

        // Percikan di titik jatuh, lalu gelembung yang terseret turun dan naik lagi.
        if still - top >= 6, width > 0 {
            for number in 0..<4 {
                let k = Float(number), u = (time * 1.9 + k * 0.27).truncatingRemainder(dividingBy: 1), side: Float = number % 2 == 0 ? -1 : 1
                let high = (3 + 5 * hit) * (0.6 + 0.13 * k)
                sketch.disc(Point(inside(center + side * (2 + u * (5 + k))), still - high * 4 * u * (1 - u)), 0.75, fade(tone, 1 - u * 0.5), sides: 8)
            }
        }
        let depth = bottom - still
        if depth > 7 {
            for number in 0..<4 {
                let k = Float(number), u = (time * (0.42 + 0.07 * k) + k * 0.29).truncatingRemainder(dividingBy: 1), side: Float = number % 2 == 0 ? -1 : 1
                let sunk = u < 0.3 ? u / 0.3 : 1 - (u - 0.3) / 0.7, reach = min(depth - 4, 8 + 14 * hit)
                let spot = Point(inside(center + side * (1 + u * (4 + 2 * k)) + sin(time * 4 + k) * 0.6 * u), still + 2 + sunk * reach)
                sketch.ring(spot, 0.7 + 0.3 * Float(number % 3), 0.7, Paint(1, 1, 1, 0.6 * min(1, 6 * u, 6 * (1 - u))))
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
