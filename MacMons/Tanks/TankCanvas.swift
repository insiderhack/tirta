import MetalKit
import os
import SwiftUI

/// Menggambar tangki dan pipa dalam satu kanvas Metal.
struct TankCanvas: NSViewRepresentable {
    var tanks: [Tank]
    var focus: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<TankRenderer> { MetalAnimationView() }

    func updateNSView(_ view: MetalAnimationView<TankRenderer>, context: Context) {
        let still = reduceMotion
        view.renderer?.input.withLock { [tanks, focus] in ($0.tanks, $0.focus, $0.still) = (tanks, focus, still) }
        view.still = still
    }
}

final class TankRenderer: NSObject, SceneRenderer {
    /// Data dari thread utama. Selain ini, semua isi kelas hanya disentuh thread animasi.
    struct Input {
        var tanks: [Tank] = []
        var focus: String?
        var still = false
        var size = CGSize.zero
        var dark = true
    }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())

    private struct GPUTank { var rect = SIMD4<Float>(), info = SIMD4<Float>() }
    private struct Scene {
        var view, surface, glass, grid, liquid, inflow, outflow, travel, link: SIMD4<Float>
        var tanks: (GPUTank, GPUTank, GPUTank, GPUTank, GPUTank)
    }
    private struct GPULayer { var value, color: SIMD4<Float> }
    private struct Sprite { var place, color: SIMD4<Float> }
    private static let maxSprites = 480

    private let queue: MTLCommandQueue
    private let tankPipeline: MTLRenderPipelineState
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
    /// Jarak tempuh air di pipa atas, pipa bawah, dan putaran pusaran.
    private var travel = SIMD3<Float>()
    private var lastTime = CACurrentMediaTime()

    init?(device: MTLDevice) {
        do {
            let library = try device.makeLibrary(source: TankShader.source, options: nil)
            func pipeline(_ vertex: String, _ fragment: String, blended: Bool) throws -> MTLRenderPipelineState {
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = library.makeFunction(name: vertex)
                descriptor.fragmentFunction = library.makeFunction(name: fragment)
                let target = descriptor.colorAttachments[0]!
                target.pixelFormat = .bgra8Unorm
                target.isBlendingEnabled = blended
                target.sourceRGBBlendFactor = .one
                target.destinationRGBBlendFactor = .oneMinusSourceAlpha
                target.sourceAlphaBlendFactor = .one
                target.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: descriptor)
            }
            tankPipeline = try pipeline("fullscreen", "tanks", blended: false)
            spritePipeline = try pipeline("spriteVertex", "spriteFragment", blended: true)
        } catch {
            NSLog("MacMons: shader gagal dimuat: %@", String(describing: error))
            return nil
        }
        let length = MemoryLayout<Sprite>.stride * Self.maxSprites
        spriteBuffers = (0..<3).compactMap { _ in device.makeBuffer(length: length, options: .storageModeShared) }
        guard let queue = device.makeCommandQueue(), spriteBuffers.count == 3 else { return nil }
        self.queue = queue
    }

    func resize(to size: CGSize, dark: Bool) {
        input.withLock { ($0.size, $0.dark) = (size, dark) }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool { draw(update.drawable) }
    }

    private func draw(_ drawable: CAMetalDrawable) {
        let now = input.withLockUnchecked { $0 }
        let size = now.size, dark = now.dark
        guard now.tanks.count == fluids.count, size.width > 0, let commands = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        let frames = TankLayout(size: size).frames
        advance(now, frames)

        let accent = Theme.focus.vector(dark: dark)
        var layers: [GPULayer] = [], heights: [Float] = [], gpuTanks: [GPUTank] = []
        var sprites: [Sprite] = []
        for (index, fluid) in fluids.enumerated() {
            let frame = frames[index], height = Float(frame.height)
            gpuTanks.append(GPUTank(rect: SIMD4(Float(frame.minX), Float(frame.minY), Float(frame.width), height),
                                    info: SIMD4(Float(layers.count), Float(fluid.layers.count), now.tanks[index].isIdle ? 1 : 0, 0)))
            var crown = Theme.liquid.vector(dark: dark)
            // Data tersusun dari permukaan ke dasar; shader membaca dari dasar.
            for (order, layer) in fluid.layers.enumerated().reversed() {
                let base = color(layer.kind, order).vector(dark: dark)
                crown = base + (accent - base) * layer.focus.value
                layers.append(GPULayer(value: SIMD4(layer.top / height, 0, layer.focus.value, 0), color: crown))
            }
            heights += fluid.heights
            for particle in fluid.particles where sprites.count < Self.maxSprites {
                let look = fluid.appearance(of: particle)
                let sway = particle.kind == .drop ? 0 : fluid.sway(x: particle.x, y: particle.y)
                let kind: Float = switch particle.kind { case .bubble: 0; case .pop: 1; case .drop: 2 }
                sprites.append(Sprite(place: SIMD4(Float(frame.minX) + particle.x,
                                                   Float(frame.maxY) - particle.y - sway, look.radius, look.alpha),
                                      color: SIMD4(crown.x, crown.y, crown.z, kind)))
            }
        }

        let scale = Float(drawable.texture.width) / Float(max(size.width, 1))
        var scene = Scene(view: SIMD4(scale, time, Float(size.width), Float(size.height)),
                          surface: Theme.surface.vector(dark: dark), glass: Theme.glass.vector(dark: dark),
                          grid: Theme.grid.vector(dark: dark), liquid: Theme.liquid.vector(dark: dark),
                          inflow: SIMD4(fluids.prefix(4).map(\.inflow)), outflow: SIMD4(fluids.prefix(4).map(\.outflow)),
                          travel: SIMD4(travel, 0),
                          link: SIMD4(max(fluids[TankLayout.swapIndex].inflow, fluids[TankLayout.swapIndex].outflow), linkTravel, 0, 0),
                          tanks: (gpuTanks[0], gpuTanks[1], gpuTanks[2], gpuTanks[3], gpuTanks[4]))
        encoder.setRenderPipelineState(tankPipeline)
        encoder.setFragmentBytes(&scene, length: MemoryLayout<Scene>.stride, index: 0)
        encoder.setFragmentBytes(&layers, length: MemoryLayout<GPULayer>.stride * layers.count, index: 1)
        encoder.setFragmentBytes(&heights, length: MemoryLayout<Float>.stride * heights.count, index: 2)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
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

    private func advance(_ input: Input, _ frames: [CGRect]) {
        let now = CACurrentMediaTime()
        let dt = Float(min(max(now - lastTime, 0.001), 0.05))
        lastTime = now
        for index in fluids.indices {
            fluids[index].step(input.tanks[index], focus: input.focus, size: frames[index].size, still: input.still, dt)
        }
        guard !input.still else { return }
        time = (time + dt).truncatingRemainder(dividingBy: 3600)
        let inflow = fluids.prefix(4).map(\.inflow).max() ?? 0, outflow = fluids.prefix(4).map(\.outflow).max() ?? 0
        let swap = fluids[TankLayout.swapIndex]
        linkTravel += (swap.outflow - swap.inflow) * 110 * dt
        linkTravel.formTruncatingRemainder(dividingBy: 100_000)
        travel += SIMD3(60 + 130 * inflow, 60 + 130 * outflow, 0.4 + 9 * outflow) * dt
        if travel.x > 100_000 { travel.x = 0 }
        if travel.y > 100_000 { travel.y = 0 }
        travel.z.formTruncatingRemainder(dividingBy: 2 * .pi)
    }
}
