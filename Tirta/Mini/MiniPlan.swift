import CoreGraphics

/// Susunan jendela mini: chip sebagai sumber, pipa pasokan bertumpuk, tangki, pipa buangan bertumpuk, lalu pusaran.
/// Setiap kali satu pipa turun ke tangkinya, pipa yang tersisa melebar mengisi tempatnya, jadi tidak ada ruang kosong.
struct MiniPlan {
    typealias Item = Preferences.MiniItem

    struct Tank {
        var item: Item
        var frame: CGRect
        /// Sudutnya dipotong 45° sepanjang ini.
        var cut: Float
    }

    /// Dinding atas dan bawah satu pipa, dicatat di beberapa titik dari kiri ke kanan.
    struct Pipe {
        var xs: [Float] = [], top: [Float] = [], bottom: [Float] = []
        /// Sumbu corong yang menyambung ke tangki, dan ujung kanan pipa.
        var center: Float = 0, end: Float = 0
    }

    struct Slot: Identifiable {
        enum Kind: Hashable { case number(Item), name(Item), heat, power, download, upload }
        var kind: Kind
        var x: CGFloat, y: CGFloat
        /// `x` diukur dari tepi kanan.
        var trailing = false
        var id: Kind { kind }
    }

    static let mouth: Float = 7
    private static let pad: CGFloat = 12

    let items: [Item], shape: Preferences.MiniShape
    private(set) var size = CGSize.zero
    private(set) var tanks: [Tank] = []
    private(set) var slots: [Slot] = []
    private(set) var supply: [Pipe] = [], drain: [Pipe] = []
    /// Blok pipa atas dan bawah, dari tepi ke tepi.
    private(set) var upper: ClosedRange<Float> = 0...1, lower: ClosedRange<Float> = 0...1
    private(set) var chip = CGRect.zero, sink = CGRect.zero
    /// Tempat air pasokan jatuh keluar dari pipa.
    private(set) var spout: Float = 0
    var carriesNetwork: Bool { items.contains(.network) }

    init(_ items: [Item], _ shape: Preferences.MiniShape) {
        (self.items, self.shape) = (items, shape)
        let filled = Item.tanks.filter(items.contains), count = filled.count, lanes = max(count, 1), pad = Self.pad
        let heat = items.contains(.heat), power = items.contains(.power), side = heat || power, network = items.contains(.network)
        let isRow = shape == .row
        let thick: CGFloat = isRow ? [8, 12, 15][lanes - 1] : [10, 14, 18][lanes - 1]
        // Pipa buangan sedikit lebih tebal kalau ikut membawa data jaringan.
        let thickBelow = thick + (network ? 3 : 0)
        let top: CGFloat = isRow ? 9 : side ? 26 : 12, tankTop = top + thick + 4, tall: CGFloat = isRow ? 26 : 44
        var centers: [CGFloat] = [], bottom: CGFloat = 0

        if isRow {
            // Tanpa tangki, jarak kedua pipa cukup untuk suhu dan daya di antaranya.
            bottom = count > 0 ? tankTop + tall + 4 : top + thick + (heat && power ? 31 : 18)
            var x: CGFloat = side ? 69 : 38
            let middle = count > 0 ? tankTop : top + thick + 3
            if heat { slots.append(Slot(kind: .heat, x: 33, y: middle + (power ? -2 : count > 0 ? 5 : -1))) }
            if power { slots.append(Slot(kind: .power, x: 33, y: middle + (heat ? 11 : count > 0 ? 5 : -1))) }
            for item in filled {
                tanks.append(Tank(item: item, frame: CGRect(x: x, y: tankTop, width: 18, height: tall), cut: 4))
                slots.append(Slot(kind: .number(item), x: x + 23, y: tankTop - 2))
                slots.append(Slot(kind: .name(item), x: x + 23, y: tankTop + 13))
                x += item == .memory ? 70 : 60
            }
            if count == 0 { x += 6 }
            if network {
                let left = x + (count > 0 ? 2 : 6)
                slots.append(Slot(kind: .download, x: left, y: middle - 2))
                slots.append(Slot(kind: .upload, x: left, y: middle + 12))
                x += count > 0 ? 90 : 94
            }
            size = CGSize(width: x + (network ? 0 : count > 0 ? 2 : 20), height: bottom + thickBelow + 9)
            centers = count > 0 ? tanks.map(\.frame.midX) : [x - (network ? 100 : 0)]
        } else {
            let gap: CGFloat = 6
            let width: CGFloat = count == 3 ? 180 : network ? (count == 2 ? 148 : 138) : count == 2 ? 128 : count == 1 ? 104 : 122
            let each = count > 0 ? (width - 2 * pad - gap * CGFloat(count - 1)) / CGFloat(count) : 0
            if heat { slots.append(Slot(kind: .heat, x: pad, y: 7)) }
            if power { slots.append(Slot(kind: .power, x: pad, y: 7, trailing: heat)) }
            for (index, item) in filled.enumerated() {
                tanks.append(Tank(item: item, frame: CGRect(x: pad + CGFloat(index) * (each + gap), y: tankTop, width: each, height: tall), cut: 5))
            }
            bottom = count > 0 ? tankTop + tall + 4 : top + thick + 5
            centers = count > 0 ? tanks.map { $0.frame.maxX - 9 } : [width - pad - 5]
            var y = bottom + thickBelow + 7
            for tank in tanks {
                slots.append(Slot(kind: .number(tank.item), x: tank.frame.minX, y: y))
                slots.append(Slot(kind: .name(tank.item), x: tank.frame.minX, y: y + 22))
            }
            if count > 0 { y += 39 }
            if network {
                let fitsOneLine = width > 170
                slots.append(Slot(kind: .download, x: pad, y: y))
                slots.append(Slot(kind: .upload, x: pad, y: fitsOneLine ? y : y + 15, trailing: fitsOneLine))
                y += fitsOneLine ? 17 : 32
            }
            size = CGSize(width: width, height: (y + (count > 0 || network ? 7 : 5)).rounded())
        }

        let side2 = thick + 5, radius = thickBelow / 2 + 2.5
        chip = CGRect(x: pad, y: top - 2.5, width: side2, height: side2)
        sink = CGRect(x: pad, y: bottom + thickBelow / 2 - radius, width: radius * 2, height: radius * 2)
        upper = Float(top)...Float(top + thick)
        lower = Float(bottom)...Float(bottom + thickBelow)
        spout = Float(count > 0 ? tankTop : bottom)
        let ends = centers.map { Float($0) + Self.mouth / 2 }
        for index in ends.indices {
            supply.append(pipe(index, ends, from: Float(chip.maxX), isSupply: true))
            drain.append(pipe(index, ends, from: Float(sink.midX), isSupply: false))
        }
    }

    /// Jatah satu pipa di dalam blok, 0 di atas dan 1 di dasar pasokan. Makin sedikit pipa yang tersisa, makin lebar jatahnya.
    private static func share(_ index: Int, _ x: Float, _ ends: [Float]) -> SIMD2<Float> {
        func slot(_ gone: Int) -> SIMD2<Float> {
            SIMD2(Float(ends.count - 1 - index), Float(ends.count - index)) / Float(ends.count - gone)
        }
        var gone = 0
        while gone < index, x > ends[gone] { gone += 1 }
        guard gone > 0 else { return slot(0) }
        let blend = min((x - ends[gone - 1]) / 5, 1)
        return slot(gone - 1) + (slot(gone) - slot(gone - 1)) * blend
    }

    private func pipe(_ index: Int, _ ends: [Float], from start: Float, isSupply: Bool) -> Pipe {
        let end = ends[index], block = isSupply ? upper : lower, height = block.upperBound - block.lowerBound
        func walls(_ x: Float) -> SIMD2<Float> {
            let part = Self.share(index, x, ends)
            // Pasokan paling atas untuk tangki terjauh; buangan dicerminkan, jadi tidak ada pipa yang bersilangan.
            return isSupply ? SIMD2(block.lowerBound + part.x * height, block.lowerBound + part.y * height)
                : SIMD2(block.lowerBound + (1 - part.y) * height, block.lowerBound + (1 - part.x) * height)
        }
        let last = walls(end), cut = min(5, (last.y - last.x) * 0.7)
        var marks = Array(stride(from: start, to: end, by: 2)) + [end - cut, end - Self.mouth, end]
        for other in ends.prefix(index) { marks += [other, other + 5] }
        var pipe = Pipe(center: end - Self.mouth / 2, end: end)
        for x in marks.sorted() where x >= start && x - (pipe.xs.last ?? -1) > 0.05 {
            var wall = walls(x)
            let corner = max(0, x - (end - cut))
            if isSupply { wall.x += corner } else { wall.y -= corner }
            pipe.xs.append(x)
            pipe.top.append(wall.x)
            pipe.bottom.append(wall.y)
        }
        return pipe
    }
}

extension MiniPlan: Equatable {
    static func == (a: MiniPlan, b: MiniPlan) -> Bool { a.items == b.items && a.shape == b.shape }
}
