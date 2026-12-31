import MetalKit
import os
import SwiftUI

struct FlowCanvas: NSViewRepresentable {
    var channels: [FlowPanels.Channel]
    var threads: [Double]
    var samples: Int
    var interval: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<FlowRenderer> { MetalAnimationView() }

    func updateNSView(_ view: MetalAnimationView<FlowRenderer>, context: Context) {
        let series = channels.flatMap { [$0.incoming.values] + ($0.outgoing.map { [$0.values] } ?? []) }
        let scales = channels.map { Float($0.scale) }
        let still = reduceMotion
        view.feed { [threads, samples, interval] in
            $0.input.withLock {
                $0.threads = threads
                ($0.series, $0.scales, $0.samples, $0.interval, $0.still) = (series, scales, samples, interval, still)
            }
        }
        view.still = still
    }
}

final class FlowRenderer: NSObject, SceneRenderer {
    struct Input {
        /// CPU, unduh, unggah, baca, tulis; dari yang terlama ke terbaru.
        var series: [[Double]] = []
        var scales: [Float] = []
        /// Beban setiap thread CPU saat ini, 0...1.
        var threads: [Double] = []
        var samples = 0
        var interval = 2.0
        var still = false
        var surface = Surface()
    }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())

    private struct Scene {
        var view, surface, glass, grid, first, second: SIMD4<Float>
        /// level = derasnya saat ini, travel = jarak tempuh air, masing-masing per seri.
        var level, travel, timing, lefts, widths, place, sink, rack, peak: SIMD4<Float>
    }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let backdrop: BackdropField
    private var level = SIMD4<Float>()
    private var travel = SIMD4<Float>()
    private var flows = Plumbing.Flows()
    private var plumbing = Plumbing()
    private var threads: [Float] = []
    private var scales = SIMD3<Float>(repeating: 1)
    private var time: Float = 0
    private var clock = SampleClock()
    private var lastTime = CACurrentMediaTime()

    init?(device: MTLDevice) {
        do {
            backdrop = try BackdropField(device: device)
            let library = try device.makeLibrary(source: FlowShader.source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "fullscreen")
            descriptor.fragmentFunction = library.makeFunction(name: "flow")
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

    /// `moment` = saat gambar ini benar-benar tampil di layar, jadi jarak geraknya rata di setiap frame.
    private func draw(_ drawable: CAMetalDrawable, at moment: CFTimeInterval) {
        let input = input.withLockUnchecked { $0 }
        guard input.series.count == 5, input.surface.size.width > 0, let commands = queue.makeCommandBuffer() else { return }
        let slide = advance(input, moment)

        // Indeks 0 = data terbaru; -1 menandai waktu sebelum app dibuka.
        var values: [Float] = []
        values.reserveCapacity(5 * Frame.capacity)
        for (index, series) in input.series.enumerated() {
            let scale = scales[(index + 1) / 2]
            for age in 0..<Frame.capacity {
                let position = series.count - 1 - age
                values.append(position >= 0 ? min(Float(series[position]) / scale, 1) : -1)
            }
        }

        var water = Backdrop.Water(input.surface, time: moment, still: input.still)
        guard let field = backdrop.draw(&water, size: input.surface.size, in: commands) else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let layout = FlowLayout(size: input.surface.size), tone = input.surface.tone
        var picture = plumbing.picture(layout, width: input.surface.size.width, live: travel)
        Plumbing.shared.withLock { [picture] in $0 = picture }
        let sink = Plumbing.sink(layout, input.surface.size.width)
        var scene = Scene(
            view: SIMD4(Float(drawable.texture.width) / Float(input.surface.size.width), time, Float(input.surface.size.width), Float(input.surface.size.height)),
            surface: Theme.surface.vector(tone), glass: Theme.glass.vector(tone), grid: Theme.grid.vector(tone),
            first: Theme.liquid.vector(tone), second: Theme.second.vector(tone),
            level: level, travel: travel, timing: SIMD4(slide, Float(input.samples % 1024), Float(FlowLayout.live), 0),
            lefts: SIMD4(layout.plots.map { Float($0.minX) } + [0]), widths: SIMD4(layout.plots.map { Float($0.width) } + [0]),
            place: SIMD4(Float(layout.plots[0].minY), Float(layout.plots[0].height), plumbing.cpuTravel, plumbing.cpuArrived),
            sink: SIMD4(Float(sink.x), Float(sink.y), plumbing.spin, plumbing.swallowed),
            rack: SIMD4(Float(layout.rack.minX), Float(layout.rack.width), Float(threads.count), threads.count > 14 ? 2 : 1),
            peak: peak(input.series[0]))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        encoder.setFragmentBytes(&values, length: MemoryLayout<Float>.stride * values.count, index: 1)
        encoder.setFragmentBytes(&water, length: MemoryLayout<Backdrop.Water>.stride, index: 2)
        encoder.setFragmentTexture(field, index: 0)
        var loads = threads.isEmpty ? [0] : threads
        encoder.setFragmentBytes(&loads, length: MemoryLayout<Float>.stride * loads.count, index: 3)
        encoder.setFragmentBytes(&picture.runs, length: MemoryLayout<PipeRun>.stride * picture.runs.count, index: 4)
        encoder.setFragmentBytes(&picture.cells, length: MemoryLayout<SIMD2<Float>>.stride * picture.cells.count, index: 5)
        encoder.setFragmentBytes(picture.map.words, length: 4 * picture.map.words.count, index: 6)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    /// Skala logaritmik untuk derasnya pipa: 1 KB/dtk mulai terlihat, 100 MB/dtk penuh.
    private func strength(_ rate: Double) -> Float {
        rate < 1_000 ? 0 : Float(min(log10(rate / 1_000) / 5, 1)) * 0.92 + 0.08
    }

    /// Data tertua yang sedang keluar dari wadah; nol selama wadahnya belum penuh.
    private func expired(_ series: [[Double]], _ index: Int) -> SIMD2<Float> {
        guard series[0].count >= Frame.capacity else { return .zero }
        if index == 0 { return SIMD2(0.12 + 0.75 * Float(series[0][0]), 0) }
        return SIMD2(strength(series[index * 2 - 1].first ?? 0), strength(series[index * 2].first ?? 0))
    }

    /// Umur dan nilai titik tertinggi; kalau ada beberapa yang sama, dipakai yang terbaru.
    private func peak(_ values: [Double]) -> SIMD4<Float> {
        guard let top = values.max(), let index = values.lastIndex(of: top) else { return SIMD4() }
        return SIMD4(Float(values.count - 1 - index), Float(top), 0, 0)
    }

    /// Mengembalikan pergeseran kolom sejak data terakhir datang.
    private func advance(_ input: Input, _ moment: CFTimeInterval) -> Float {
        let dt = Float(min(max(moment - lastTime, 0.001), 0.05))
        lastTime = moment
        let slide = clock.advance(to: input.samples, interval: input.interval, moment, Double(dt))

        let ease = input.still ? 1 : 1 - exp(-dt * 4)
        for index in 0..<4 {
            level[index] += (strength(input.series[index + 1].last ?? 0) - level[index]) * ease
        }
        if threads.count != input.threads.count { threads = input.threads.map { Float($0) } }
        for index in threads.indices { threads[index] += (Float(input.threads[index]) - threads[index]) * ease }
        let released = Plumbing.released.withLock { $0 }, cpu = Float(input.series[0].last ?? 0)
        flows.cpu += (max(cpu > 0 ? 0.12 + 0.75 * cpu : 0, released.x) - flows.cpu) * ease
        flows.live = level
        flows.released = SIMD2(released.y, released.z)
        for index in 0..<3 { flows.expired[index] += (expired(input.series, index) - flows.expired[index]) * ease }
        for index in 0..<3 { scales[index] += (input.scales[index] - scales[index]) * (scales[index] == 1 ? 1 : ease) }
        guard !input.still else { plumbing.advance(flows, dt, still: true); return 0 }
        time = (time + dt).truncatingRemainder(dividingBy: 3600)
        for index in 0..<4 {
            travel[index] += (18 + 95 * level[index]) * Channel.speed(level[index]) * dt
            travel[index].formTruncatingRemainder(dividingBy: 100_000)
        }
        plumbing.advance(flows, dt, still: false)
        return slide
    }
}

/// Jam grafik yang bergeser. Data datang dengan jeda yang tidak persis sama; jam ini belajar jeda sebenarnya
/// lalu mengoreksi kecepatannya sedikit demi sedikit, sehingga grafik tidak berhenti dan meloncat di setiap data baru.
struct SampleClock {
    private var seen = -1
    private var arrival: CFTimeInterval = 0
    private var period = 0.0
    private var position = 0.0

    /// Mengembalikan pergeseran kolom sejak data terakhir, -1...1.
    mutating func advance(to samples: Int, interval: Double, _ now: CFTimeInterval, _ dt: Double) -> Float {
        if samples != seen {
            if samples == seen + 1, period > 0 {
                period += (min(max(now - arrival, interval * 0.8), interval * 1.3) - period) * 0.3
            } else {
                (period, position) = (interval * 1.04, Double(samples))
            }
            (seen, arrival) = (samples, now)
        }
        // Sedikit tertinggal dengan sengaja, sebagai cadangan kalau data berikutnya terlambat.
        let goal = Double(samples) + (now - arrival) / period - 0.15
        position += dt / period
        position += (goal - position) * (1 - exp(-dt * 0.8))
        position = min(max(position, Double(samples) - 1), Double(samples) + 1)
        return Float(position - Double(samples))
    }
}
