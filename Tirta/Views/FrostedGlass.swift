import SwiftUI

extension View {
    /// Bayangan lembut sewarna kaca di sekitar tulisan, supaya tetap terbaca di atas wallpaper apa pun.
    ///
    /// Digambar sekali menjadi satu gambar jadi. Tanpa itu macOS menghitung ulang kaburnya setiap kali air di dekatnya bergerak.
    /// Tidak bisa memuat tampilan AppKit; `FadingText` punya bayangannya sendiri lewat `hasHalo`.
    func frostHalo() -> some View {
        padding(FrostHalo.room).shadow(color: Theme.shade.color.opacity(FrostHalo.strength), radius: FrostHalo.radius)
            .drawingGroup().padding(-FrostHalo.room)
    }
}

enum FrostHalo {
    static let radius: CGFloat = 2.5, strength = 0.75
    /// Tempat untuk bayangan di luar tulisannya.
    static let room: CGFloat = 8
}

/// Kaca buram untuk panel menu bar: isi layar di belakangnya tampak kabur, diberi rona air dan butiran halus.
struct FrostedGlass: View {
    @Environment(\.accessibilityReduceTransparency) private var isSolid
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Setipis mungkin supaya warna di belakangnya tembus, tetapi teks terkecil tetap berkontras 4,5 di atas jendela putih.
        let tint = isSolid ? 1 : scheme == .dark ? 0.72 : 0.34
        ZStack {
            if !isSolid { Blur() }
            LinearGradient(colors: [Theme.current.color.opacity(tint), Theme.surface.color.opacity(tint)], startPoint: .topLeading, endPoint: .center)
            if !isSolid {
                Image(nsImage: Self.grain).resizable(resizingMode: .tile).opacity(scheme == .dark ? 0.022 : 0.03)
                // Cahaya yang jatuh di sudut atas kaca.
                LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.05 : 0.45), .white.opacity(0)], startPoint: .topLeading, endPoint: UnitPoint(x: 0.55, y: 0.3))
            }
        }
        .accessibilityHidden(true)
    }

    /// Bintik abu-abu acak, dibuat sekali lalu diulang sebagai ubin.
    private static let grain: NSImage = {
        let side = 128
        var pixels = (0..<side * side).map { _ in UInt8.random(in: 0...255) }
        let image = pixels.withUnsafeMutableBytes {
            CGContext(data: $0.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)?.makeImage()
        }
        return image.map { NSImage(cgImage: $0, size: NSSize(width: side / 2, height: side / 2)) } ?? NSImage()
    }()

    private struct Blur: NSViewRepresentable {
        func makeNSView(context: Context) -> NSVisualEffectView {
            let view = NSVisualEffectView()
            view.material = .hudWindow
            view.blendingMode = .behindWindow
            view.state = .active
            return view
        }
        func updateNSView(_ view: NSVisualEffectView, context: Context) {}
    }
}
