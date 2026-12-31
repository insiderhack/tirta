import MetalKit
import os
import SwiftUI

/// Menggambar tangki dan pipa dalam satu kanvas Metal.
struct TankCanvas: NSViewRepresentable {
    var tanks: [Tank]
    var focus: String?
    var thermal: ThermalState
    var powerPlates: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<TankRenderer> { MetalAnimationView() }

    func updateNSView(_ view: MetalAnimationView<TankRenderer>, context: Context) {
        let still = reduceMotion
        view.renderer?.input.withLock { [tanks, focus, thermal, powerPlates] in
            ($0.tanks, $0.focus, $0.thermal, $0.powerPlates, $0.still) = (tanks, focus, thermal, powerPlates, still)
        }
        view.still = still
    }
}

final class TankRenderer: NSObject, SceneRenderer {
    /// Data dari thread utama. Selain ini, semua isi kelas hanya disentuh thread animasi.
    struct Input {
        var tanks: [Tank] = []
        var focus: String?
        var thermal = ThermalState()
        var powerPlates = 0
        var still = false
        var surface = Surface()
    }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())

    private struct GPUTank { var rect = SIMD4<Float>(), info = SIMD4<Float>() }
    private struct Scene {
        var view, surface, glass, grid, liquid, inflow, outflow, travel, link, hot, second, cooling: SIMD4<Float>
        var tanks: (GPUTank, GPUTank, GPUTank, GPUTank, GPUTank)
    }
    private struct GPULayer { var value, color: SIMD4<Float> }
    private struct Sprite { var place, color: SIMD4<Float>, motion = SIMD4<Float>() }
    private static let maxSprites = 480

    private let queue: MTLCommandQueue
    private let tankPipelines: [MTLRenderPipelineState]
    private let backdrop: BackdropField
    private let spritePipeline: MTLRenderPipelineState
    /// Tiga buffer bergantian supaya CPU tidak menimpa data yang sedang dibaca GPU.
    private let spriteBuffers: [MTLBuffer]
    private var frameIndex = 0
    private var fluids: [FluidSimulation] = {
        var list = [FluidSimulation](repeating: FluidSimulation(), count: 5)
        list[TankLayout.swapIndex].hasNozzle = false
        list[TankLayout.swapIndex].gain = 4
        return list
    }()
    /// Jarak tempuh air di pipa swap; negatif berarti menuju swap.
    private var linkTravel: Float = 0
    private var time: Float = 0
    /// Jarak tempuh air di pipa atas.
    private var travel: Float = 0
    private var fanAngle: Float = 0
    private var lastTime = CACurrentMediaTime()

    init?(device: MTLDevice) {
        do {
            let library = try device.makeLibrary(source: TankShader.source, options: nil)
            func pipeline(_ vertex: String, _ fragment: String, _ constants: MTLFunctionConstantValues? = nil, blended: Bool) throws -> MTLRenderPipelineState {
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = library.makeFunction(name: vertex)
                descriptor.fragmentFunction = try constants.map { try library.makeFunction(name: fragment, constantValues: $0) }
                    ?? library.makeFunction(name: fragment)
                let target = descriptor.colorAttachments[0]!
                target.pixelFormat = .bgra8Unorm
                target.isBlendingEnabled = blended
                target.sourceRGBBlendFactor = .one
                target.destinationRGBBlendFactor = .oneMinusSourceAlpha
                target.sourceAlphaBlendFactor = .one
                target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: descriptor)
            }
            backdrop = try BackdropField(device: device)
            tankPipelines = try TankShader.bands.map { try pipeline("fullscreen", "tanks", TankShader.constants($0), blended: false) }
            spritePipeline = try pipeline("spriteVertex", "spriteFragment", blended: true)
        } catch {
            NSLog("Tirta: shader gagal dimuat: %@", String(describing: error))
            return nil
        }
        let length = MemoryLayout<Sprite>.stride * Self.maxSprites
        spriteBuffers = (0..<3).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
        guard let queue = device.makeCommandQueue(), spriteBuffers.count == 3 else { return nil }
        self.queue = queue
    }

    func place(on surface: Surface) { input.withLock { $0.surface = surface } }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool { draw(update.drawable, at: update.targetPresentationTimestamp) }
    }

    /// `moment` = saat gambar ini benar-benar tampil di layar, jadi jarak geraknya rata di setiap frame.
    private func draw(_ drawable: CAMetalDrawable, at moment: CFTimeInterval) {
        let now = input.withLockUnchecked { $0 }
        let size = now.surface.size, dark = now.surface.dark
        guard now.tanks.count == fluids.count, size.width > 0, let commands = queue.makeCommandBuffer() else { return }
        var water = Backdrop.Water(now.surface, time: moment, still: now.still)
        guard let field = backdrop.draw(&water, size: size, in: commands) else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let frames = TankLayout(size: size).frames
        advance(now, frames, moment)

        let accent = Theme.focus.vector(dark: dark)
        var layers: [GPULayer] = [], heights: [Float] = [], flows: [Float] = [], gpuTanks: [GPUTank] = []
        var sprites: [Sprite] = []
        for (index, fluid) in fluids.enumerated() {
            let frame = frames[index], height = Float(frame.height)
            gpuTanks.append(GPUTank(rect: SIMD4(Float(frame.minX), Float(frame.minY), Float(frame.width), height),
                                    info: SIMD4(Float(layers.count), Float(fluid.layers.count), now.tanks[index].isIdle ? 1 : 0, fluid.landing)))
            var crown = Theme.liquid.vector(dark: dark)
            // Data tersusun dari permukaan ke dasar; shader membaca dari dasar.
            for (order, layer) in fluid.layers.enumerated().reversed() {
                let base = color(layer.kind, order).vector(dark: dark)
                crown = base + (accent - base) * layer.focus.value
                layers.append(GPULayer(value: SIMD4(layer.top / height, 0, layer.focus.value, 0), color: crown))
            }
            heights += fluid.heights
            if index < 4 { flows += fluid.history }
            for particle in fluid.particles where sprites.count < Self.maxSprites {
                let look = fluid.appearance(of: particle)
                let sway = particle.kind == .drop ? 0 : fluid.sway(x: particle.x, y: particle.y)
                let kind: Float = switch particle.kind { case .bubble, .rest: 0; case .pop: 1; case .drop: 2 }
                let motion = kind == 0 ? fluid.shape(of: particle) : SIMD2(particle.velocity.x, -particle.velocity.y)
                sprites.append(Sprite(place: SIMD4(Float(frame.minX) + particle.x,
                                                   Float(frame.maxY) - particle.y - sway, look.radius, look.alpha),
                                      color: SIMD4(crown.x, crown.y, crown.z, kind),
                                      motion: SIMD4(motion.x, motion.y, 0, 0)))
            }
        }

        let scale = Float(drawable.texture.width) / Float(max(size.width, 1))
        var pipes = Plumbing.shared.withLock { $0 }
        if pipes.runs.isEmpty { pipes = .init(runs: [PipeRun()], cells: [.zero]) }
        var scene = Scene(view: SIMD4(scale, time, Float(size.width), Float(size.height)),
                          surface: Theme.surface.vector(dark: dark), glass: Theme.glass.vector(dark: dark),
                          grid: Theme.grid.vector(dark: dark), liquid: Theme.liquid.vector(dark: dark),
                          inflow: SIMD4(fluids.prefix(4).map(\.inflow)), outflow: SIMD4(fluids.prefix(4).map(\.outflow)),
                          travel: SIMD4(travel, 0, 0, 0),
                          link: SIMD4(max(fluids[TankLayout.swapIndex].inflow, fluids[TankLayout.swapIndex].outflow), linkTravel, fluids[0].historyShift, 0),
                          hot: accent, second: Theme.second.vector(dark: dark),
                          cooling: SIMD4(now.thermal.celsius == nil ? 0 : 1, now.thermal.fans.isEmpty ? 0 : 1, fanAngle, Float(now.powerPlates)),
                          tanks: (gpuTanks[0], gpuTanks[1], gpuTanks[2], gpuTanks[3], gpuTanks[4]))
        encoder.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        encoder.setFragmentBytes(&layers, length: MemoryLayout<GPULayer>.stride * layers.count, index: 1)
        encoder.setFragmentBytes(&heights, length: MemoryLayout<Float>.stride * heights.count, index: 2)
        encoder.setFragmentBytes(&water, length: MemoryLayout<Backdrop.Water>.stride, index: 3)
        encoder.setFragmentTexture(field, index: 0)
        encoder.setFragmentBytes(&flows, length: MemoryLayout<Float>.stride * flows.count, index: 4)
        encoder.setFragmentBytes(&pipes.runs, length: MemoryLayout<PipeRun>.stride * pipes.runs.count, index: 5)
        encoder.setFragmentBytes(&pipes.cells, length: MemoryLayout<SIMD2<Float>>.stride * pipes.cells.count, index: 6)
        encoder.setFragmentBytes(pipes.map.words, length: 4 * pipes.map.words.count, index: 7)
        let width = drawable.texture.width, height = drawable.texture.height
        let bands = TankShader.rows(roof: frames[0].minY, base: frames[0].maxY, scale: CGFloat(scale), height: height)
        for (pipeline, rows) in zip(tankPipelines, bands) where !rows.isEmpty {
            encoder.setRenderPipelineState(pipeline)
            encoder.setScissorRect(MTLScissorRect(x: 0, y: rows.lowerBound, width: width, height: rows.count))
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: width, height: height))
        if !sprites.isEmpty {
            frameIndex = (frameIndex + 1) % spriteBuffers.count
            let buffer = spriteBuffers[frameIndex]
            buffer.contents().copyMemory(from: sprites, byteCount: MemoryLayout<Sprite>.stride * sprites.count)
            encoder.setRenderPipelineState(spritePipeline)
            encoder.setVertexBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
            encoder.setVertexBuffer(buffer, offset: 0, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: sprites.count)
        }
        encoder.endEncoding()
        commands.present(drawable)
        commands.commit()
    }

    private func color(_ kind: TankLayer.Kind, _ order: Int) -> Theme.Pair {
        switch kind {
        case .app: order.isMultiple(of: 2) ? Theme.liquid : Theme.liquidAlternate
        case .others: Theme.others
        case .system: Theme.system
        case .plain: Theme.liquid
        }
    }

    private func advance(_ input: Input, _ frames: [CGRect], _ moment: CFTimeInterval) {
        let dt = Float(min(max(moment - lastTime, 0.001), 0.05))
        lastTime = moment
        for index in fluids.indices {
            fluids[index].step(input.tanks[index], focus: input.focus, size: frames[index].size, still: input.still,
                               reach: Float(frames[index].midX) - TankLayout.port, dt)
        }
        let released = SIMD3(fluids[0].outflow, fluids[1].outflow, fluids[2].outflow)
        Plumbing.released.withLock { $0 = released }
        guard !input.still else { return }
        time = (time + dt).truncatingRemainder(dividingBy: 3600)
        let inflow = fluids.prefix(4).map(\.inflow).max() ?? 0
        let swap = fluids[TankLayout.swapIndex]
        linkTravel += (swap.outflow - swap.inflow) * 110 * dt
        linkTravel.formTruncatingRemainder(dividingBy: 100_000)
        if let fan = input.thermal.fastest, fan.speed > 0 {
            // Diperlambat dari putaran aslinya supaya mata masih bisa mengikutinya.
            fanAngle = (fanAngle + (1.5 + Float(fan.speed) / 500) * dt).truncatingRemainder(dividingBy: 2 * .pi)
        }
        travel = (travel + (60 + 130 * inflow) * Channel.speed(inflow) * dt).truncatingRemainder(dividingBy: 100_000)
    }
}
