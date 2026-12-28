import MetalKit
import os
import SwiftUI

struct FlowCanvas: NSViewRepresentable {
    var channels: [FlowPanels.Channel]
    var samples: Int
    var interval: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<FlowRenderer> { MetalAnimationView() }

    func updateNSView(_ view: MetalAnimationView<FlowRenderer>, context: Context) {
        let series = channels.flatMap { [$0.incoming.values, $0.outgoing.values] }
        let scales = channels.map { Float($0.scale) }
        let still = reduceMotion
        view.renderer?.input.withLock { [samples, interval] in
            ($0.series, $0.scales, $0.samples, $0.interval, $0.still) = (series, scales, samples, interval, still)
        }
        view.still = still
    }
}

final class FlowRenderer: NSObject, SceneRenderer {
    struct Input {
        /// Unduh, unggah, baca, tulis; dari yang terlama ke terbaru.
        var series: [[Double]] = []
        var scales: [Float] = []
        var samples = 0
        var interval = 2.0
        var still = false
        var size = CGSize.zero
        var dark = true
    }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())

    private struct Scene {
        var view, surface, glass, grid, first, second: SIMD4<Float>
        /// level = derasnya saat ini, travel = jarak tempuh paket, masing-masing per seri.
        var level, travel, timing, plots: SIMD4<Float>
    }

    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private var level = SIMD4<Float>()
    private var travel = SIMD4<Float>()
    private var scales = SIMD2<Float>(repeating: 1)
    private var time: Float = 0
    private var seen = -1
    private var arrival = CACurrentMediaTime()
    private var lastTime = CACurrentMediaTime()

    init?(device: MTLDevice) {
        do {
            let library = try device.makeLibrary(source: FlowShader.source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "fullscreen")
            descriptor.fragmentFunction = library.makeFunction(name: "flow")
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            NSLog("MacMons: shader gagal dimuat: %@", String(describing: error))
            return nil
        }
        guard let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
    }

    func resize(to size: CGSize, dark: Bool) {
        input.withLock { ($0.size, $0.dark) = (size, dark) }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool { draw(update.drawable) }
    }

    private func draw(_ drawable: CAMetalDrawable) {
        let input = input.withLockUnchecked { $0 }
        guard input.series.count == 4, input.size.width > 0, let commands = queue.makeCommandBuffer() else { return }
        let slide = advance(input)

        // Indeks 0 = data terbaru; -1 menandai waktu sebelum app dibuka.
        var values: [Float] = []
        values.reserveCapacity(4 * Frame.capacity)
        for (index, series) in input.series.enumerated() {
            let scale = scales[index / 2]
            for age in 0..<Frame.capacity {
                let position = series.count - 1 - age
                values.append(position >= 0 ? min(Float(series[position]) / scale, 1) : -1)
            }
        }

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let layout = FlowLayout(size: input.size), dark = input.dark
        var scene = Scene(
            view: SIMD4(Float(drawable.texture.width) / Float(input.size.width), time, Float(input.size.width), Float(input.size.height)),
            surface: Theme.surface.vector(dark: dark), glass: Theme.glass.vector(dark: dark), grid: Theme.grid.vector(dark: dark),
            first: Theme.liquid.vector(dark: dark), second: Theme.second.vector(dark: dark),
            level: level, travel: travel, timing: SIMD4(slide, Float(input.samples % 1024), Float(FlowLayout.live), 0),
            plots: SIMD4(Float(layout.plots[0].minX), Float(layout.plots[0].width),
                         Float(layout.plots[1].minX), Float(layout.plots[1].width)))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        encoder.setFragmentBytes(&values, length: MemoryLayout<Float>.stride * values.count, index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    /// Mengembalikan pergeseran 0...1 kolom sejak data terakhir datang.
    private func advance(_ input: Input) -> Float {
        let now = CACurrentMediaTime()
        let dt = Float(min(max(now - lastTime, 0.001), 0.05))
        lastTime = now
        if input.samples != seen { (seen, arrival) = (input.samples, now) }

        let ease = input.still ? 1 : 1 - exp(-dt * 4)
        for index in 0..<4 {
            // Skala logaritmik untuk jumlah paket: 1 KB/dtk mulai terlihat, 100 MB/dtk penuh.
            let rate = input.series[index].last ?? 0
            let goal = rate < 1_000 ? 0 : Float(min(log10(rate / 1_000) / 5, 1)) * 0.92 + 0.08
            level[index] += (goal - level[index]) * ease
        }
        for index in 0..<2 { scales[index] += (input.scales[index] - scales[index]) * (scales[index] == 1 ? 1 : ease) }
        guard !input.still else { return 0 }
        time = (time + dt).truncatingRemainder(dividingBy: 3600)
        travel += (0.35 + 0.75 * level) * dt
        for index in 0..<4 { travel[index].formTruncatingRemainder(dividingBy: 1024) }
        return Float(min((now - arrival) / input.interval, 1))
    }
}
