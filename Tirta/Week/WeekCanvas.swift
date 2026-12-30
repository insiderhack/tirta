import MetalKit
import os
import SwiftUI

/// Letak tujuh tangki, dipakai bersama oleh gambar Metal, papan nama, dan garis-garis di atasnya.
struct WeekLayout {
    static let axis: CGFloat = 44, plate: CGFloat = 70, corner: CGFloat = 17
    var size: CGSize
    /// Garis tengah pipa pemasok, atap dan dasar tangki, garis tengah pipa buang.
    var supply: CGFloat { Self.plate + 22 }
    var roof: CGFloat { supply + 24 }
    var base: CGFloat { size.height - 42 }
    var drain: CGFloat { base + 24 }
    var sink: CGPoint { CGPoint(x: size.width - 20, y: drain) }
    /// Papan selebar tangkinya; jaraknya sepertiga lebar tangki.
    var tank: CGFloat { max(size.width - Self.axis, 100) / 9 }

    func x(_ index: Int) -> CGFloat { Self.axis + CGFloat(index) * tank * 4 / 3 }
    func plate(_ index: Int) -> CGRect { CGRect(x: x(index), y: 1, width: tank, height: Self.plate - 1) }
    func frame(_ index: Int) -> CGRect { CGRect(x: x(index), y: roof, width: tank, height: max(base - roof, 10)) }
    func y(_ level: Double) -> CGFloat { base - (base - roof) * CGFloat(level) }
}

/// Tujuh tangki minggu ini, pipa dari chip ke tangki hari ini, dan pipa buang dari tangki tertua.
struct WeekCanvas: NSViewRepresentable {
    struct Level: Equatable {
        /// Tinggi air dan bagian jingganya, 0...1. nil = hari itu tidak tercatat.
        var total: Double, top: Double
    }
    var levels: [Level?]
    /// Pemakaian CPU sekarang; sebesar itulah air yang mengalir ke tangki hari ini.
    var load: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<WeekRenderer> { MetalAnimationView(rate: 40) }
    func updateNSView(_ view: MetalAnimationView<WeekRenderer>, context: Context) {
        let still = reduceMotion
        view.renderer?.input.withLock { [levels, load] in ($0.levels, $0.load, $0.still) = (levels, load, still) }
        view.still = still
    }
}

final class WeekRenderer: NSObject, SceneRenderer {
    struct Input {
        var levels: [WeekCanvas.Level?] = []
        var load = 0.0
        var still = false
        var surface = Surface()
    }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())

    private struct Day { var rect = SIMD4<Float>(), level = SIMD4<Float>() }
    private struct Scene {
        var view, surface, glass, grid, liquid, focus, pipes, flow: SIMD4<Float>
        var days: (Day, Day, Day, Day, Day, Day, Day)
    }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var shown = [SIMD2<Float>](repeating: .zero, count: 7)
    private var inflow: Float = 0, travel: Float = 0, drained: Float = 0, spin: Float = 0, time: Float = 0
    private var lastTime = CACurrentMediaTime()

    init?(device: MTLDevice) {
        do {
            let library = try device.makeLibrary(source: WeekShader.source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "fullscreen")
            descriptor.fragmentFunction = library.makeFunction(name: "week")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            NSLog("Tirta: shader gagal dimuat: %@", String(describing: error))
            return nil
        }
        guard let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
    }

    func place(on surface: Surface) { input.withLock { $0.surface = surface } }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool { draw(update.drawable, at: update.targetPresentationTimestamp) }
    }

    private func draw(_ drawable: CAMetalDrawable, at moment: CFTimeInterval) {
        let input = input.withLockUnchecked { $0 }
        guard input.levels.count == 7, input.surface.size.width > 0, let commands = queue.makeCommandBuffer() else { return }
        let dt = Float(min(max(moment - lastTime, 0.001), 0.05))
        lastTime = moment
        // Air naik ke tingginya saat halaman dibuka, lalu mengikuti datanya.
        let ease = input.still ? 1 : 1 - exp(-dt * 4.5)
        for (index, level) in input.levels.enumerated() {
            let goal = level.map { SIMD2(Float(min($0.total, 1)), Float(min($0.top, 1))) } ?? .zero
            shown[index] += (goal - shown[index]) * ease
        }
        // Hari tertua hanya mengalir keluar kalau memang ada isinya.
        let isDraining = (input.levels[0]?.total ?? 0) > 0
        inflow += (Float(input.load > 0 ? 0.12 + 0.75 * min(input.load, 1) : 0) - inflow) * ease
        drained += ((isDraining ? 0.34 : 0) - drained) * ease
        if !input.still {
            time = (time + dt).truncatingRemainder(dividingBy: 3600)
            travel = (travel + (45 + 115 * inflow) * Channel.speed(inflow) * dt).truncatingRemainder(dividingBy: 100_000)
            spin = (spin + drained * 9 * dt).truncatingRemainder(dividingBy: 2 * .pi)
        }

        let layout = WeekLayout(size: input.surface.size), dark = input.surface.dark, width = Float(input.surface.size.width)
        var days = [Day]()
        for index in 0..<7 {
            let frame = layout.frame(index)
            days.append(Day(rect: SIMD4(Float(frame.minX), Float(frame.minY), Float(frame.width), Float(frame.height)),
                            level: SIMD4(shown[index].x, shown[index].y, input.levels[index] == nil ? 0 : 1, index == 6 ? inflow : 0)))
        }
        let start = input.levels.firstIndex { $0 != nil } ?? 7
        var scene = Scene(
            view: SIMD4(Float(drawable.texture.width) / width, time, width, Float(input.surface.size.height)),
            surface: Theme.surface.vector(dark: dark), glass: Theme.glass.vector(dark: dark), grid: Theme.grid.vector(dark: dark),
            liquid: Theme.liquid.vector(dark: dark), focus: Theme.focus.vector(dark: dark),
            pipes: SIMD4(Float(layout.supply), Float(layout.sink.x), Float(layout.sink.y), spin),
            flow: SIMD4(inflow, drained, start == 0 ? Float(WeekLayout.axis) - 6 : Float(layout.x(start)) - 14, 0),
            days: (days[0], days[1], days[2], days[3], days[4], days[5], days[6]))
        var (runs, cells, map) = pipes(layout, width)

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        var water = Backdrop.Water(input.surface, time: moment, still: input.still)
        encoder.setFragmentBytes(&water, length: MemoryLayout<Backdrop.Water>.stride, index: 1)
        encoder.setFragmentBytes(&runs, length: MemoryLayout<PipeRun>.stride * runs.count, index: 2)
        encoder.setFragmentBytes(&cells, length: MemoryLayout<SIMD2<Float>>.stride * cells.count, index: 3)
        encoder.setFragmentBytes(map.words, length: 4 * map.words.count, index: 4)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    private var mapped: [SIMD4<Float>] = [], cached = PipeMap()

    /// Dua jalur: chip ke tangki hari ini, dan tangki tertua ke pusaran. Derasnya sama di sepanjang jalur.
    private func pipes(_ layout: WeekLayout, _ width: Float) -> ([PipeRun], [SIMD2<Float>], PipeMap) {
        let supply = Float(layout.supply), today = Float(layout.frame(6).midX), oldest = Float(layout.frame(0).midX)
        let roof = Float(layout.roof), base = Float(layout.base), drain = Float(layout.drain), sink = Float(layout.sink.x)
        func run(_ ends: SIMD4<Float>, level: Bool, from start: Float, collar: Float, path: Int, length: Float) -> PipeRun {
            PipeRun(ends: ends, water: SIMD4(Float(path * 3), length, -travel, 0), path: SIMD4(0, 0, 1, start - (level ? ends.x : ends.y)),
                    shape: SIMD4(level ? 1 : 0, 0, collar, 0), joining: SIMD4(0, 0, 3, length))
        }
        let across = today - 32, whole = across + roof + 4 - supply, down = drain - base, all = down + sink - oldest
        let runs = [
            run(SIMD4(32, supply, today, supply), level: true, from: 0, collar: 0, path: 0, length: whole),
            run(SIMD4(today, supply, today, roof + 4), level: false, from: across, collar: 2, path: 0, length: whole),
            run(SIMD4(oldest, base, oldest, drain), level: false, from: 0, collar: 1, path: 1, length: all),
            run(SIMD4(oldest, drain, sink, drain), level: true, from: down, collar: 0, path: 1, length: all)
        ]
        let cells = [SIMD2<Float>](repeating: SIMD2(inflow, 0), count: 3) + [SIMD2<Float>](repeating: SIMD2(drained, 0), count: 3)
        let ends = runs.map(\.ends)
        if ends != mapped { (mapped, cached) = (ends, PipeMap(runs, width: width)) }
        return (runs, cells, cached)
    }
}

/// Tangki di halaman Minggu ini. Kaca dan airnya memakai rumus yang sama dengan tangki di dashboard,
/// tetapi permukaannya hanya beriak pelan: isinya berubah per hari, bukan per detik.
enum WeekShader {
    static let source = Liquid.source + """

    struct Day { float4 rect; float4 level; };       // level: tinggi air, bagian jingga, tercatat (1), deras yang jatuh
    struct Scene {
        float4 view;                                 // piksel per titik, waktu, lebar, tinggi
        float4 surface, glass, grid, liquid, focus;
        float4 pipes;                                // garis pipa atas, letak pusaran, putarannya
        float4 flow;                                 // deras masuk, deras keluar, awal garis skala
        Day days[7];
    };

    // Isi satu tangki. `q` dihitung dari sudut kiri bawah.
    float3 fluid(float3 body, constant Scene &s, constant Day &day, float2 q, float time, float seed) {
        float high = day.level.x * day.rect.w, falling = day.level.w;
        if (high > 0) high = max(high, 3.0);
        float blue = high * (1 - saturate(day.level.y / max(day.level.x, 0.0001)));
        float wide = day.rect.z, lift = min(high * 0.12, 1.0);
        float wave = lift * (1.3 * sin(q.x * 0.062 + time * 1.5 + seed * 2.1) + 0.8 * sin(q.x * 0.031 - time * 1.1 + seed));
        wave += min(high * 0.2, 2.2) * exp(-max(min(q.x, wide - q.x), 0.0) / 3.5);
        float middle = q.x - wide / 2;
        // Air yang jatuh dari pipa hanya ada di tangki hari ini.
        if (falling > 0.02 && q.y > high - 2 && abs(middle) < 16) {
            float drop = day.rect.w - q.y;
            float bend = (noise(float2(time * 2.4 - drop * 0.012, 5)) - 0.5) * 5 * saturate(drop / 150);
            float neck = (1.4 + 4.0 * sqrt(falling)) * mix(1.0, 0.62, saturate(drop / 220));
            neck *= 1 + (noise(float2(time * 11 - drop * 0.055, 11)) - 0.5) * 0.34;
            neck += 7 * falling * exp(-max(q.y - high, 0.0) * 0.30);
            float x = (middle - bend) / neck;
            float strand = sin(x * 2.4 + time * 19 - drop * 0.09);
            float3 tone = s.liquid.rgb * (1.02 + 0.10 * strand - 0.16 * smoothstep(0.35, 1.0, x)) + 0.38 * smoothstep(0.30, 0.0, abs(x + 0.42));
            body = mix(body, tone, smoothstep(1.12, 0.88, abs(x)));
        }
        float depth = high + wave - q.y;
        if (high <= 0 || depth < -1) return body;
        float seam = blue + wave * 0.6;
        float hot = blue < 0.5 ? 1.0 : smoothstep(-0.6, 0.6, q.y - seam);
        if (day.level.y < 0.0005) hot = 0;
        float3 tone = mix(s.liquid.rgb, s.focus.rgb, hot) * (0.90 + 0.16 * sin(q.x / wide * M_PI_F));
        float2 w = q * 0.022 + seed * 7;
        tone *= 0.955 + 0.09 * smoothstep(0.15, 0.85, noise(w + float2(time * 0.08, -time * 0.13) + 1.6 * noise(w * 1.4 - time * 0.07)));
        if (hot > 0 && blue > 0.5) tone = mix(tone, s.surface.rgb, smoothstep(1.6, 0.3, abs(q.y - seam)));
        tone = mix(tone, float3(1), smoothstep(2.4, 0.6, depth) * 0.42 + 0.10 * exp(-max(depth, 0.0) * 0.16));
        // Gelembung jarang yang naik pelan.
        float2 at = q - float2(1.6 * sin(time * 1.3 + q.y * 0.05), time * 11), cell = at / 34, id = floor(cell);
        float luck = hash(id + 3 + seed * 13);
        if (luck < 0.34) {
            float r = 1.0 + 1.9 * hash(id + 17);
            float ring = length((cell - id - 0.25 - 0.5 * float2(hash(id + 31), hash(id + 47))) * 34) - r;
            tone += 0.34 * smoothstep(0.9, 0.1, abs(ring)) * smoothstep(r + 0.5, r + 5, depth);
        }
        if (falling > 0.02) {
            float under = max(depth, 0.0), cone = middle / (6 + under * 0.3);
            tone = mix(tone, float3(1), falling * exp(-cone * cone) * exp(-under / 20) * (0.2 + 0.4 * noise(float2(middle * 0.12, under * 0.08 - time * 3))));
        }
        return mix(body, tone, smoothstep(-0.7, 0.7, depth));
    }

    fragment float4 week(float4 at [[position]], constant Scene &s [[buffer(0)]], constant Water &water [[buffer(1)]],
                         constant Run *runs [[buffer(2)]], constant float2 *cells [[buffer(3)]], constant Map &map [[buffer(4)]]) {
        float2 p = at.xy / s.view.x;
        float time = s.view.y;
        float3 back = backdrop(p, water), color = back;
        float4 r0 = s.days[0].rect;
        float base = r0.y + r0.w, mark = (base - p.y) / r0.w * 4;
        // Garis skala menembus semua tangki yang tercatat.
        if (mark > -0.1 && mark < 4.1 && p.x > s.flow.z) {
            float d = abs(mark - round(mark)) * r0.w / 4;
            color = mix(color, s.grid.rgb, smoothstep(0.9, 0.3, d) * (fmod(round(mark), 2.0) == 0 ? 1.0 : 0.5));
        }
        color = network(color, runs, cells, map, p, s.glass.rgb, s.grid.rgb, s.liquid.rgb, s.liquid.rgb, water.place.z);
        color = chip(color, p - float2(18, s.pipes.x), s.flow.x, s.liquid.rgb, s.glass.rgb, s.grid.rgb, time);
        color = whirl(color, p - s.pipes.yz, s.pipes.w, s.flow.y, s.glass.rgb, s.grid.rgb, s.liquid.rgb, s.surface.rgb);

        for (int t = 0; t < 7; t++) {
            if (s.days[t].level.z < 0.5) continue;
            // Papan angka di atasnya, lalu tangkinya; keduanya kaca yang sama.
            for (int part = 0; part < 2; part++) {
                float4 r = s.days[t].rect;
                if (part == 0) r = float4(r.x, 1, r.z, \(WeekLayout.plate) - 1);
                float corner = part == 0 ? 14 : \(WeekLayout.corner);
                float2 center = p - r.xy - r.zw / 2;
                if (abs(center.x) > r.z / 2 + 9 || abs(center.y) > r.w / 2 + 9) continue;
                float d = box(center, r.zw / 2, corner);
                if (d > 9) continue;
                float2 n = boxNormal(center, r.zw / 2, corner);
                if (d > 1.5) { color = glassShadow(color, d, n); continue; }
                float3 body = clearGlass(p, back, d, n, 12, s.glass.rgb, water);
                float2 q = float2(p.x - r.x, r.y + r.w - p.y);
                if (part == 1) {
                    float quarter = q.y / r.w * 4, line = abs(quarter - round(quarter)) * r.w / 4;
                    if (round(quarter) > 0 && round(quarter) < 4) body = mix(body, s.grid.rgb, smoothstep(0.9, 0.3, line) * 0.8);
                    body = fluid(body, s, s.days[t], q, time, t);
                    float tall = saturate(q.y / r.w);
                    body += 0.10 * smoothstep(6.0, 9.0, q.x) * smoothstep(15.0, 10.0, q.x) * smoothstep(0.03, 0.30, tall) * smoothstep(0.98, 0.72, tall);
                }
                body = glassEdge(body, s.grid.rgb, d, n, 12, 1);
                color = mix(color, body, smoothstep(0.9, -0.3, d));
            }
        }
        return float4(color, 1);
    }
    """
}
