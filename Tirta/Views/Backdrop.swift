import MetalKit
import os
import SwiftUI

/// Latar berupa arus air yang bergerak pelan. Tangki dan grafik memakai rumus dan jam yang sama,
/// jadi latarnya menyambung tanpa garis batas walau digambar di kanvas berbeda.
struct Backdrop: NSViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MetalAnimationView<BackdropRenderer> {
        // Arusnya pelan, jadi 20 fps sudah tidak bisa dibedakan dari 60.
        MetalAnimationView(rate: 20)
    }
    func updateNSView(_ view: MetalAnimationView<BackdropRenderer>, context: Context) {
        view.renderer?.input.withLock { [reduceMotion] in $0.still = reduceMotion }
        view.still = reduceMotion
    }

    /// Data untuk fungsi `backdrop` di shader.
    struct Water {
        var place, surface, current, shade: SIMD4<Float>

        init(_ surface: Surface, time: CFTimeInterval, still: Bool) {
            // Semua kecepatan di shader kelipatan 0,01, jadi satu putaran penuh menyambung lagi dengan mulus.
            let phase = still ? 0 : Float(time.truncatingRemainder(dividingBy: 200 * .pi))
            place = SIMD4(Float(surface.origin.x), Float(surface.origin.y), phase, 0)
            self.surface = Theme.surface.vector(dark: surface.dark)
            current = Theme.current.vector(dark: surface.dark)
            shade = Theme.shade.vector(dark: surface.dark)
        }
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Water { float4 place, surface, current, shade; };    // place = letak kanvas di jendela, waktu

    vertex float4 fullscreen(uint id [[vertex_id]]) {
        return float4(id == 1 ? 3 : -1, id == 2 ? 3 : -1, 0, 1);
    }
    float hash(float2 p) {
        float3 q = fract(float3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }
    // Arus yang saling membelokkan. Rentang warnanya sengaja sempit supaya teks tetap mudah dibaca.
    float3 currents(float2 local, constant Water &w) {
        float2 p = (local + w.place.xy) / 430;
        float t = w.place.z;
        float2 q = p;
        q += 0.42 * sin(q.yx * float2(1.7, 1.3) + t * float2(0.17, -0.13) + float2(0.0, 1.9));
        q += 0.27 * sin(q.yx * float2(2.9, 2.3) + t * float2(-0.21, 0.19) + float2(4.1, 0.7));
        q += 0.13 * sin(q.yx * float2(5.3, 4.7) + t * float2(0.29, 0.23) + float2(2.2, 5.3));
        float swell = 0.5 + 0.5 * sin(q.x * 1.5 + q.y * 2.1 + t * 0.11);
        float fold = 0.5 + 0.5 * sin(q.x * 2.6 - q.y * 3.4 + swell * 2.2 - t * 0.15);
        float3 color = mix(w.surface.rgb, w.shade.rgb, smoothstep(0.55, 0.0, swell) * 0.8);
        color = mix(color, w.current.rgb, smoothstep(0.35, 1.0, swell) * (0.35 + 0.45 * fold));
        // Lipatan tipis yang menangkap cahaya.
        return mix(color, w.current.rgb, pow(fold, 7.0) * 0.5);
    }
    // Sedikit derau menghilangkan garis bertingkat pada gradasi gelap.
    float3 grain(float2 local, constant Water &w) { return (hash(floor((local + w.place.xy) * 2)) - 0.5) / 255; }
    float3 backdrop(float2 local, constant Water &w) { return currents(local, w) + grain(local, w); }

    // Arus yang sama dari gambar kecil buatan `BackdropField`. `local` boleh sampai \(Int(BackdropField.margin)) titik di luar kanvas.
    float3 backdrop(float2 local, constant Water &w, texture2d<float> field) {
        constexpr sampler smooth_(filter::linear, address::clamp_to_edge);
        float2 size = float2(field.get_width(), field.get_height()) * \(BackdropField.step).0;
        return field.sample(smooth_, (local + \(BackdropField.margin)) / size).rgb + grain(local, w);
    }
    """

    static let shader = source + """

    fragment float4 water(float4 at [[position]], constant float &scale [[buffer(0)]], constant Water &w [[buffer(1)]]) {
        return float4(backdrop(at.xy / scale, w), 1);
    }
    fragment float4 field(float4 at [[position]], constant Water &w [[buffer(0)]]) {
        return float4(currents(at.xy * \(BackdropField.step) - \(BackdropField.margin), w), 1);
    }
    """
}

/// Arus latar sebuah kanvas dalam ukuran kecil. Arusnya sangat halus, jadi cukup dihitung sekali setiap beberapa titik
/// lalu dibaca berkali-kali: untuk latarnya sendiri dan untuk pantulannya di tepi kaca.
final class BackdropField {
    /// Jarak antar titik yang dihitung, dan ruang di luar kanvas untuk pantulan (tepi kaca membelokkan paling jauh 120 titik).
    static let step = 8
    static let margin: Float = 128
    private let pipeline: MTLRenderPipelineState
    private var picture: MTLTexture?

    init(device: MTLDevice) throws {
        let library = try device.makeLibrary(source: Backdrop.shader, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullscreen")
        descriptor.fragmentFunction = library.makeFunction(name: "field")
        descriptor.colorAttachments[0].pixelFormat = .rgba16Float
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    func draw(_ water: inout Backdrop.Water, size: CGSize, in commands: MTLCommandBuffer) -> MTLTexture? {
        // Dibulatkan ke atas, supaya tidak dibuat ulang di setiap titik saat jendelanya ditarik.
        func cells(_ length: CGFloat) -> Int { (Int((Float(length) + 2 * Self.margin) / Float(Self.step)) / 16 + 1) * 16 }
        let width = cells(size.width), height = cells(size.height)
        if picture?.width != width || picture?.height != height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .private
            picture = commands.device.makeTexture(descriptor: descriptor)
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = picture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let picture, let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&water, length: MemoryLayout<Backdrop.Water>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return picture
    }
}

final class BackdropRenderer: NSObject, SceneRenderer {
    struct Input { var still = false, surface = Surface() }
    let input = OSAllocatedUnfairLock(uncheckedState: Input())
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    init?(device: MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Backdrop.shader, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "fullscreen")
            descriptor.fragmentFunction = library.makeFunction(name: "water")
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
        autoreleasepool {
            let now = input.withLockUnchecked { $0 }
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = update.drawable.texture
            pass.colorAttachments[0].loadAction = .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard now.surface.size.width > 0, let commands = queue.makeCommandBuffer(),
                  let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            var scale = Float(update.drawable.texture.width) / Float(now.surface.size.width)
            var water = Backdrop.Water(now.surface, time: update.targetPresentationTimestamp, still: now.still)
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentBytes(&scale, length: 4, index: 0)
            encoder.setFragmentBytes(&water, length: MemoryLayout<Backdrop.Water>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            commands.present(update.drawable)
            commands.commit()
        }
    }
}
