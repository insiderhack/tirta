import SwiftUI

/// Nama aplikasi di samping tangki, dengan garis penunjuk ke lapisannya.
struct TankLabels: View {
    static let rowHeight: CGFloat = 30
    var tank: Tank
    var frame: CGRect
    var focus: String?
    var onHover: (String?) -> Void
    var onSelect: (String) -> Void

    // Sengaja tanpa animasi: menggerakkan label lebih dari dua kali lipat beban CPU app ini.
    var body: some View {
        let rows = place()
        ForEach(rows, id: \.layer.id) { row in
            let highlighted = row.layer.id == focus
            Leader(from: row.anchor, to: row.y)
                .stroke(highlighted ? Theme.focus.color : Theme.quiet.color.opacity(0.55), lineWidth: highlighted ? 2 : 1)
                .frame(width: 22, height: frame.maxY)
                .offset(x: frame.maxX + 1)
            label(row.layer, highlighted)
                .frame(width: TankLayout.labels - 26, height: Self.rowHeight, alignment: .leading)
                .offset(x: frame.maxX + 27, y: row.y - Self.rowHeight / 2)
        }
    }

    @ViewBuilder private func label(_ layer: TankLayer, _ highlighted: Bool) -> some View {
        let content = HStack(spacing: 7) {
            icon(layer).frame(width: 20, height: 20)
            Text(layer.name).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 4)
            Text(layer.amount).monospacedDigit().fontWeight(.semibold)
        }
        .font(.system(size: 12.5))
        .foregroundStyle(layer.isApp ? Theme.ink.color : Theme.quiet.color)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())

        if layer.isApp {
            Button { onSelect(layer.id) } label: { content }
                .buttonStyle(.plain)
                .onHover { onHover($0 ? layer.id : nil) }
                .accessibilityAddTraits(highlighted ? .isSelected : [])
        } else {
            content.help(layer.help).accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func icon(_ layer: TankLayer) -> some View {
        switch layer.kind {
        case .app(let path?): Image(nsImage: AppIcons.icon(path)).resizable()
        case .app: Image(systemName: "gearshape")
        case .others: Image(systemName: "square.stack.3d.up")
        default: Image(systemName: "apple.logo")
        }
    }

    /// Label ditaruh sejajar lapisannya, lalu digeser seperlunya supaya tidak bertumpuk.
    private func place() -> [(layer: TankLayer, anchor: CGFloat, y: CGFloat)] {
        var bottom = tank.layers.reduce(0) { $0 + $1.fraction }
        var rows = tank.layers.map { layer in
            let middle = bottom - layer.fraction / 2
            bottom -= layer.fraction
            let y = frame.maxY - frame.height * CGFloat(middle)
            return (layer: layer, anchor: y, y: y)
        }
        let half = Self.rowHeight / 2
        for index in rows.indices {
            let least = index == 0 ? frame.minY + half : rows[index - 1].y + Self.rowHeight
            rows[index].y = max(rows[index].y, least)
        }
        for index in rows.indices.reversed() {
            let most = index == rows.count - 1 ? frame.maxY - half + 4 : rows[index + 1].y - Self.rowHeight
            rows[index].y = min(rows[index].y, most)
        }
        // Dibulatkan supaya label tidak bergetar karena perubahan kecil.
        return rows.map { ($0.layer, ($0.anchor / 3).rounded() * 3, ($0.y / 6).rounded() * 6) }
    }
}

private struct Leader: Shape {
    var from: CGFloat
    var to: CGFloat

    func path(in rect: CGRect) -> Path {
        Path {
            $0.move(to: CGPoint(x: 0, y: from))
            $0.addLine(to: CGPoint(x: 5, y: from))
            $0.addLine(to: CGPoint(x: 16, y: to))
            $0.addLine(to: CGPoint(x: 22, y: to))
        }
    }
}

@MainActor
enum AppIcons {
    private static var cache: [String: NSImage] = [:]

    /// Ikon diperkecil sekali di sini. Tanpa ini, gambar besarnya diolah ulang di setiap pembacaan.
    static func icon(_ path: String) -> NSImage {
        if let hit = cache[path] { return hit }
        let source = NSWorkspace.shared.icon(forFile: path)
        let size = NSSize(width: 20, height: 20)
        var result = source
        if let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 40, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            bitmap.size = size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            source.draw(in: NSRect(origin: .zero, size: size))
            NSGraphicsContext.restoreGraphicsState()
            result = NSImage(size: size)
            result.addRepresentation(bitmap)
        }
        cache[path] = result
        return result
    }
}
