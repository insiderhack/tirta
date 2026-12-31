import SwiftUI

/// Nama aplikasi di samping tangki, dengan garis penunjuk ke lapisannya.
///
/// Gerakannya dijalankan Core Animation, bukan SwiftUI: label meluncur halus tanpa membebani CPU app ini.
struct TankLabels: NSViewRepresentable {
    /// Barisnya merapat di tangki yang pendek.
    private static func rowHeight(_ count: Int, _ frame: CGRect) -> CGFloat { min(30, max(20, ((frame.height + 4) / CGFloat(max(count, 1))).rounded(.down))) }
    var tank: Tank
    var frame: CGRect
    var focus: String?
    var onHover: (String?) -> Void
    var onSelect: (String) -> Void
    var onDetail: (AppUsage) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> LabelColumn { LabelColumn() }
    func updateNSView(_ view: LabelColumn, context: Context) {
        view.update(Self.places(tank, frame), focus: focus, moves: !reduceMotion, onHover: onHover, onSelect: onSelect, onDetail: onDetail)
    }

    /// Label ditaruh sejajar lapisannya, lalu digeser seperlunya supaya tidak bertumpuk.
    private static func places(_ tank: Tank, _ frame: CGRect) -> [LabelColumn.Place] {
        let rowHeight = rowHeight(tank.layers.count, frame)
        var bottom = tank.layers.reduce(0) { $0 + $1.fraction }
        var rows = tank.layers.map { layer in
            let middle = bottom - layer.fraction / 2
            bottom -= layer.fraction
            let y = frame.maxY - frame.height * CGFloat(middle)
            return LabelColumn.Place(layer: layer, anchor: y, y: y, height: rowHeight)
        }
        let half = rowHeight / 2
        for index in rows.indices {
            let least = index == 0 ? frame.minY + half : rows[index - 1].y + rowHeight
            rows[index].y = max(rows[index].y, least)
        }
        for index in rows.indices.reversed() {
            let most = index == rows.count - 1 ? frame.maxY - half + 4 : rows[index + 1].y - rowHeight
            rows[index].y = min(rows[index].y, most)
        }
        // Dibulatkan ke titik penuh supaya teksnya tajam.
        return rows.map { .init(layer: $0.layer, anchor: $0.anchor.rounded(), y: $0.y.rounded(), height: rowHeight) }
    }

    /// Tempat baris "Aplikasi lain" di area tangki; daftar isinya menunjuk ke sini.
    static func othersRow(_ tank: Tank, _ frame: CGRect) -> CGRect? {
        places(tank, frame).first { $0.layer.opens }.map {
            CGRect(x: frame.maxX + 1 + LabelColumn.leaderWidth, y: $0.y - $0.height / 2,
                   width: TankLayout.labels - LabelColumn.leaderWidth, height: $0.height)
        }
    }
}

final class LabelColumn: NSView {
    struct Place { var layer: TankLayer, anchor, y, height: CGFloat }
    private final class Row {
        let host: NSHostingView<TankLabelRow>
        let leader = CAShapeLayer()
        var place: Place
        init(host: NSHostingView<TankLabelRow>, place: Place) { (self.host, self.place) = (host, place) }
    }
    static let leaderWidth: CGFloat = 22
    private var rows: [String: Row] = [:]
    private var focus: String?
    /// Selalu versi terbaru, karena baris yang isinya sama tidak dibuat ulang.
    private var onSelect: (String) -> Void = { _ in }
    private var onDetail: (AppUsage) -> Void = { _ in }

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Area kosong diteruskan ke kanvas tangki di bawahnya.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rows.values.forEach(paint)
    }

    func update(_ places: [Place], focus: String?, moves: Bool, onHover: @escaping (String?) -> Void, onSelect: @escaping (String) -> Void,
                onDetail: @escaping (AppUsage) -> Void) {
        self.focus = focus
        (self.onSelect, self.onDetail) = (onSelect, onDetail)
        CATransaction.nest()
        CATransaction.setDisableActions(true)
        let current = Set(places.map(\.layer.id))
        for (id, row) in rows where !current.contains(id) {
            rows[id] = nil
            leave(row, moves)
        }
        for place in places {
            let content = TankLabelRow(layer: place.layer, highlighted: place.layer.id == focus, onHover: onHover,
                                       onSelect: { [weak self] in self?.onSelect($0) }, onDetail: { [weak self] in self?.onDetail($0) })
            let spot = NSRect(x: Self.leaderWidth, y: place.y - place.height / 2,
                              width: TankLayout.labels - Self.leaderWidth + 4, height: place.height)
            if let row = rows[place.layer.id] {
                if !row.host.rootView.looksSame(as: content) { row.host.rootView = content }
                if row.host.frame != spot {
                    let old = row.host.frame.origin.y
                    row.host.frame = spot
                    if moves, old != spot.minY { glide(row.host, by: old - spot.minY) }
                }
                if row.place.anchor != place.anchor || row.place.y != place.y {
                    let from = row.leader.presentation()?.path ?? row.leader.path
                    row.leader.path = path(place)
                    if moves { animate(row.leader, "path", from: from, seconds: 0.9) }
                }
                row.place = place
                paint(row)
            } else {
                let host = NSHostingView(rootView: content)
                host.sizingOptions = []
                host.frame = spot
                host.wantsLayer = true
                addSubview(host)
                let row = Row(host: host, place: place)
                row.leader.fillColor = nil
                row.leader.path = path(place)
                layer?.addSublayer(row.leader)
                rows[place.layer.id] = row
                paint(row)
                if moves {
                    animate(row.leader, "opacity", from: 0, seconds: 0.45)
                    if let layer = host.layer { animate(layer, "opacity", from: 0, seconds: 0.45) }
                }
            }
        }
        CATransaction.commit()
    }

    /// Posisi sebenarnya langsung berpindah (jadi klik selalu tepat); yang meluncur hanya gambarnya.
    /// Aditif: gerakan baru menumpuk di atas gerakan yang belum selesai, tanpa sentakan.
    private func glide(_ view: NSView, by offset: CGFloat) {
        let motion = CABasicAnimation(keyPath: "position.y")
        motion.fromValue = offset
        motion.toValue = 0
        motion.isAdditive = true
        motion.duration = 0.9
        motion.timingFunction = Self.curve
        view.layer?.add(motion, forKey: nil)
    }

    private func animate(_ layer: CALayer, _ key: String, from: Any?, seconds: Double) {
        let motion = CABasicAnimation(keyPath: key)
        motion.fromValue = from
        motion.duration = seconds
        motion.timingFunction = Self.curve
        layer.add(motion, forKey: key)
    }
    private static let curve = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.15, 1)

    private func leave(_ row: Row, _ moves: Bool) {
        guard moves else { row.leader.removeFromSuperlayer(); row.host.removeFromSuperview(); return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            row.host.animator().alphaValue = 0
        } completionHandler: {
            row.host.removeFromSuperview()
            row.leader.removeFromSuperlayer()
        }
        row.leader.opacity = 0
        animate(row.leader, "opacity", from: 1, seconds: 0.3)
    }

    private func paint(_ row: Row) {
        let highlighted = row.place.layer.id == focus
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let color = (highlighted ? Theme.focus.nsColor : Theme.quiet.nsColor.withAlphaComponent(0.55)).cgColor
            let width: CGFloat = highlighted ? 2 : 1
            guard row.leader.strokeColor != color || row.leader.lineWidth != width else { return }
            let from = row.leader.strokeColor
            (row.leader.strokeColor, row.leader.lineWidth) = (color, width)
            if from != nil { animate(row.leader, "strokeColor", from: from, seconds: 0.25) }
        }
    }

    private func path(_ place: Place) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: place.anchor))
        path.addCurve(to: CGPoint(x: Self.leaderWidth, y: place.y),
                      control1: CGPoint(x: 13, y: place.anchor), control2: CGPoint(x: 9, y: place.y))
        return path
    }
}

struct TankLabelRow: View {
    var layer: TankLayer
    var highlighted: Bool
    var onHover: (String?) -> Void
    var onSelect: (String) -> Void
    var onDetail: (AppUsage) -> Void
    @State private var pointed = false

    /// Baris yang tidak berubah tidak perlu digambar ulang.
    func looksSame(as other: TankLabelRow) -> Bool {
        layer.name == other.layer.name && layer.amount == other.layer.amount && highlighted == other.highlighted
    }

    var body: some View {
        let content = HStack(spacing: 7) {
            icon.frame(width: 20, height: 20)
            Text(layer.name).fontWeight(highlighted ? .bold : .medium).lineLimit(1).truncationMode(.tail)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            Lettering.amount(layer.amount, 13.5, ink: layer.isApp ? Theme.ink.color : Theme.quiet.color).lineLimit(1).fixedSize()
        }
        .font(.system(size: Lettering.size(12.5)))
        .foregroundStyle(layer.isApp || pointed ? Theme.ink.color : Theme.quiet.color)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 7).fill(Theme.focus.color.opacity(highlighted ? 0.16 : 0))
                .padding(.vertical, 2)
                .animation(.easeOut(duration: 0.25), value: highlighted)
        }
        .contentShape(Rectangle())

        if layer.isApp {
            Button { onSelect(layer.id) } label: { content }
                .buttonStyle(.plain)
                .onHover { onHover($0 ? layer.id : nil) }
                .help(layer.name)
                .appMenu(AppUsage(id: layer.id, name: layer.name, path: layer.path)) { onDetail(AppUsage(id: layer.id, name: layer.name, path: layer.path)) }
                .accessibilityAddTraits(highlighted ? .isSelected : [])
        } else if layer.opens {
            Button { onSelect(layer.id) } label: { content }
                .buttonStyle(.plain)
                .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { pointed = inside } }
                .help(layer.help)
        } else {
            content.help(layer.help).accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var icon: some View {
        switch layer.kind {
        case .app(let path?): Image(nsImage: AppIcons.icon(path)).resizable()
        case .app: Image(systemName: "gearshape")
        case .others: Image(systemName: pointed ? "chevron.right.circle.fill" : "chevron.right.circle").font(.system(size: Lettering.size(15)))
        default: Image(systemName: "apple.logo")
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
