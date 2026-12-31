import MetalKit
import os
import SwiftUI

/// Mesin air jendela mini. Digambar GPU di thread animasi, dan berhenti total saat jendelanya tidak terlihat.
struct MiniCanvas: NSViewRepresentable {
    var plan: MiniPlan
    var reading: MiniReading
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<MiniRenderer> { MetalAnimationView(rate: 30, calm: 20, isOpaque: false) }

    func updateNSView(_ view: MetalAnimationView<MiniRenderer>, context: Context) {
        let still = reduceMotion
        let goals = plan.tanks.map { tank -> MiniWater.Goal in
            guard let gauge = reading.gauges[tank.item] else { return MiniWater.Goal() }
            return MiniWater.Goal(level: Float(gauge.level), hot: gauge.level > 0 ? Float(gauge.hot / gauge.level) : 0)
        }
        view.feed { [plan, reading] in
            $0.input.withLock {
                ($0.plan, $0.goals, $0.still, $0.isReady, $0.isHot) = (plan, goals, still, reading.isReady, reading.isHot)
                $0.traffic = SIMD2(MiniWater.flow(reading.network.incoming), MiniWater.flow(reading.network.outgoing))
            }
        }
        view.still = still
    }
}

final class MiniRenderer: NSObject, SceneRenderer {
    struct Input {
        var plan: MiniPlan?
        var goals: [MiniWater.Goal] = []
        var traffic = SIMD2<Float>()
        var isHot = false, isReady = false, still = false
        var surface = Surface()
    }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())

    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex { float2 at; uchar4 color; };
    struct Corner { float4 position [[position]]; half4 color; };
    vertex Corner place(uint id [[vertex_id]], constant Vertex *list [[buffer(0)]], constant float2 &size [[buffer(1)]]) {
        float2 at = list[id].at / size * 2 - 1;
        return { float4(at.x, -at.y, 0, 1), half4(list[id].color) / 255 };
    }
    fragment half4 paint(Corner in [[stage_in]]) { return in.color; }
    """

    private let device: MTLDevice, queue: MTLCommandQueue, pipeline: MTLRenderPipelineState
    private let turns = DispatchSemaphore(value: 3)
    private var buffers: [MTLBuffer?] = [nil, nil, nil], turn = 0
    private var smooth: MTLTexture?
    private var sketch = Sketch(), water: MiniWater?, drawn: MiniPlan?, wasReady = false
    private var look = MiniArt.Look(Theme.Tone()), tone = Theme.Tone(), isHot = false
    private var stage: MiniArt.Stage?
    private var settled: [MiniWater.Goal] = [], flowing = SIMD2<Float>()
    private var time: Float = 0, lastTime = CACurrentMediaTime()
    /// Lama airnya tenang. Lajunya baru turun setelah dua detik, supaya tidak naik turun di setiap pembacaan.
    private var rest: Float = 0
    var isCalm: Bool { rest > 2 }

    init?(device: MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil), descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "place")
            descriptor.fragmentFunction = library.makeFunction(name: "paint")
            descriptor.rasterSampleCount = 4
            let target = descriptor.colorAttachments[0]!
            target.pixelFormat = .bgra8Unorm
            target.isBlendingEnabled = true
            (target.sourceRGBBlendFactor, target.sourceAlphaBlendFactor) = (.one, .one)
            (target.destinationRGBBlendFactor, target.destinationAlphaBlendFactor) = (.oneMinusSourceAlpha, .oneMinusSourceAlpha)
            pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            NSLog("Tirta: jendela mini gagal dimuat: %@", String(describing: error))
            return nil
        }
        guard let queue = device.makeCommandQueue() else { return nil }
        (self.device, self.queue) = (device, queue)
    }

    func place(on surface: Surface) { input.withLock { $0.surface = surface } }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        autoreleasepool { draw(update.drawable, at: update.targetPresentationTimestamp) }
    }

    private func draw(_ drawable: CAMetalDrawable, at moment: CFTimeInterval) {
        let input = input.withLockUnchecked { $0 }
        guard let plan = input.plan, input.goals.count == plan.tanks.count, input.surface.size.width > 0 else { return }
        advance(input, plan, moment)
        guard let water else { return }
        if tone != input.surface.tone || isHot != input.isHot {
            (tone, isHot, look, stage) = (input.surface.tone, input.isHot, MiniArt.Look(input.surface.tone), nil)
        }
        let stage = stage ?? MiniArt.Stage(plan, look, isHot: isHot)
        self.stage = stage
        sketch.clear()
        MiniArt.draw(&sketch, plan, water, stage, look, isHot: input.isHot, time: time)

        turns.wait()
        turn = (turn + 1) % buffers.count
        let count = sketch.vertices.count, bytes = count * MemoryLayout<Sketch.Vertex>.stride
        if (buffers[turn]?.length ?? 0) < bytes { buffers[turn] = device.makeBuffer(length: bytes * 5 / 4, options: .storageModeShared) }
        guard let buffer = buffers[turn], let layer = smoothing(drawable.texture), let commands = queue.makeCommandBuffer() else { turns.signal(); return }
        sketch.vertices.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: bytes) }
        let pass = MTLRenderPassDescriptor(), target = pass.colorAttachments[0]!
        (target.texture, target.resolveTexture) = (layer, drawable.texture)
        (target.loadAction, target.storeAction) = (.clear, .multisampleResolve)
        target.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        commands.addCompletedHandler { [turns] _ in turns.signal() }
        if let encoder = commands.makeRenderCommandEncoder(descriptor: pass) {
            var size = SIMD2(Float(input.surface.size.width), Float(input.surface.size.height))
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(buffer, offset: 0, index: 0)
            encoder.setVertexBytes(&size, length: MemoryLayout<SIMD2<Float>>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count)
            encoder.endEncoding()
        }
        commands.present(drawable)
        commands.commit()
    }

    /// Kanvas beresolusi empat kali lipat untuk tepi yang halus. Di Apple silicon tidak memakan memori sama sekali.
    private func smoothing(_ texture: MTLTexture) -> MTLTexture? {
        if let smooth, smooth.width == texture.width, smooth.height == texture.height { return smooth }
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: texture.width, height: texture.height, mipmapped: false)
        (shape.textureType, shape.sampleCount, shape.usage) = (.type2DMultisample, 4, .renderTarget)
        shape.storageMode = device.supportsFamily(.apple1) ? .memoryless : .private
        smooth = device.makeTexture(descriptor: shape)
        return smooth
    }

    private func advance(_ input: Input, _ plan: MiniPlan, _ moment: CFTimeInterval) {
        let dt = Float(min(max(moment - lastTime, 0), 0.1))
        lastTime = moment
        if water == nil || drawn != plan {
            water = MiniWater(plan, input.goals, traffic: input.traffic)
            (drawn, wasReady, stage) = (plan, input.isReady, nil)
        } else if (input.isReady && !wasReady) || (input.still && (input.goals != settled || input.traffic != flowing)) {
            // Pembacaan pertama langsung tampil benar, begitu juga kalau pengguna meminta gerakan dikurangi.
            water?.settle(input.goals, traffic: input.traffic)
            wasReady = input.isReady
        }
        (settled, flowing) = (input.goals, input.traffic)
        guard !input.still else { return }
        time = (time + dt).truncatingRemainder(dividingBy: 3600)
        water?.advance(dt, input.goals, traffic: input.traffic)
        rest = water?.isCalm(input.goals, traffic: input.traffic) == true ? rest + dt : 0
    }
}
