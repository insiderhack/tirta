import simd

/// Buku gambar sederhana: bentuk dua dimensi menjadi segitiga berwarna untuk GPU. Tepinya dihaluskan GPU (MSAA).
struct Sketch {
    typealias Paint = SIMD4<Float>
    typealias Point = SIMD2<Float>

    struct Vertex {
        var at: Point
        /// Sudah dikali transparansinya, jadi bisa langsung ditumpuk.
        var color: SIMD4<UInt8>
    }

    private(set) var vertices: [Vertex] = []

    init() { vertices.reserveCapacity(16_000) }
    mutating func clear() { vertices.removeAll(keepingCapacity: true) }
    mutating func add(_ other: Sketch) { vertices.append(contentsOf: other.vertices) }

    private static func ink(_ paint: Paint) -> SIMD4<UInt8> {
        let alpha = min(max(paint.w, 0), 1)
        // Diubah satu per satu, karena konversi sekaligus milik SIMD jauh lebih lambat.
        func byte(_ value: Float) -> UInt8 { UInt8(min(max(value * alpha, 0), 1) * 255 + 0.5) }
        return SIMD4(byte(paint.x), byte(paint.y), byte(paint.z), byte(1))
    }

    private mutating func triangle(_ a: Vertex, _ b: Vertex, _ c: Vertex) {
        vertices.append(a)
        vertices.append(b)
        vertices.append(c)
    }

    /// Bidang di antara dua garis yang titiknya berpasangan. Warnanya boleh berbeda di tiap titik dan memudar ke `lower`.
    mutating func band(_ upper: [Point], _ lower: [Point], _ paint: (Int) -> Paint, fadingTo end: ((Int) -> Paint)? = nil) {
        guard upper.count > 1 else { return }
        var ink = Self.ink(paint(0)), low = end.map { Self.ink($0(0)) } ?? ink
        for index in 1..<upper.count {
            let next = Self.ink(paint(index)), nextLow = end.map { Self.ink($0(index)) } ?? next
            let a = Vertex(at: upper[index - 1], color: ink), b = Vertex(at: upper[index], color: next)
            let c = Vertex(at: lower[index - 1], color: low), d = Vertex(at: lower[index], color: nextLow)
            triangle(a, b, c)
            triangle(b, d, c)
            (ink, low) = (next, nextLow)
        }
    }

    mutating func band(_ upper: [Point], _ lower: [Point], _ paint: Paint) {
        let ink = Self.ink(paint)
        for index in 1..<max(upper.count, 1) {
            let b = Vertex(at: upper[index], color: ink), c = Vertex(at: lower[index - 1], color: ink)
            triangle(Vertex(at: upper[index - 1], color: ink), b, c)
            triangle(b, Vertex(at: lower[index], color: ink), c)
        }
    }

    /// Seutas garis tegak-datar dari satu titik ke titik berikutnya; tebal dan warnanya boleh berubah di sepanjang jalan.
    mutating func strand(_ a: Point, _ thickA: Float, _ paintA: Paint, _ b: Point, _ thickB: Float, _ paintB: Paint) {
        let one = Self.ink(paintA), two = Self.ink(paintB)
        let right = Vertex(at: Point(b.x, b.y - thickB), color: two), low = Vertex(at: Point(a.x, a.y + thickA), color: one)
        triangle(Vertex(at: Point(a.x, a.y - thickA), color: one), right, low)
        triangle(right, Vertex(at: Point(b.x, b.y + thickB), color: two), low)
    }

    mutating func box(_ x: Float, _ y: Float, _ width: Float, _ height: Float, _ paint: Paint) {
        guard width > 0, height > 0 else { return }
        let ink = Self.ink(paint), b = Vertex(at: Point(x + width, y), color: ink), c = Vertex(at: Point(x, y + height), color: ink)
        triangle(Vertex(at: Point(x, y), color: ink), b, c)
        triangle(b, Vertex(at: Point(x + width, y + height), color: ink), c)
    }

    /// Bentuk cembung.
    mutating func shape(_ points: [Point], _ paint: Paint) {
        let ink = Self.ink(paint)
        for index in 2..<points.count {
            triangle(Vertex(at: points[0], color: ink), Vertex(at: points[index - 1], color: ink), Vertex(at: points[index], color: ink))
        }
    }

    mutating func line(_ points: [Point], _ width: Float, closed: Bool = false, _ paint: Paint) {
        guard points.count > 1 else { return }
        let count = points.count
        func direction(_ a: Int, _ b: Int) -> Point {
            let step = points[b] - points[a], size = simd_length(step)
            return size > 0 ? step / size : .zero
        }
        var left: [Point] = [], right: [Point] = []
        left.reserveCapacity(count + 1)
        right.reserveCapacity(count + 1)
        for index in 0..<(closed ? count + 1 : count) {
            let at = index % count
            let before = closed || at > 0 ? direction((at + count - 1) % count, at) : .zero, after = closed || at < count - 1 ? direction(at, (at + 1) % count) : .zero
            var along = before + after
            along = simd_length(along) > 0.01 ? simd_normalize(along) : after
            // Di sudut, garisnya dilebarkan sedikit supaya tebalnya tetap sama.
            let bend = max(simd_dot(along, simd_length(after) > 0 ? after : before), 0.5)
            let across = Point(-along.y, along.x) * (width / 2 / bend)
            left.append(points[at] + across)
            right.append(points[at] - across)
        }
        band(left, right, paint)
    }

    mutating func disc(_ center: Point, _ radius: Point, _ paint: Paint, edge: Paint? = nil, sides: Int = 14) {
        let middle = Vertex(at: center, color: Self.ink(paint)), rim = Self.ink(edge ?? paint)
        var last = Vertex(at: center + Point(radius.x, 0), color: rim)
        for index in 1...sides {
            let angle = Float(index) / Float(sides) * 2 * .pi
            let next = Vertex(at: center + Point(cos(angle), sin(angle)) * radius, color: rim)
            triangle(middle, last, next)
            last = next
        }
    }

    mutating func disc(_ center: Point, _ radius: Float, _ paint: Paint, edge: Paint? = nil, sides: Int = 14) {
        disc(center, Point(radius, radius), paint, edge: edge, sides: sides)
    }

    private static let compass: [Point] = (0..<12).map { step in
        let angle = Float(step) * Float.pi / 6
        return Point(cos(angle), sin(angle))
    }
    mutating func ring(_ center: Point, _ radius: Float, _ width: Float, _ paint: Paint) {
        let ink = Self.ink(paint)
        func rim(_ way: Point, _ size: Float) -> Vertex { Vertex(at: center + way * size, color: ink) }
        var last = Self.compass[11]
        for way in Self.compass {
            let a = rim(last, radius + width / 2), b = rim(way, radius + width / 2), c = rim(last, radius - width / 2)
            triangle(a, b, c)
            triangle(b, rim(way, radius - width / 2), c)
            last = way
        }
    }

    /// Kotak dengan sudut terpotong 45°.
    static func plate(_ x: Float, _ y: Float, _ width: Float, _ height: Float, cut: Float) -> [Point] {
        let right = x + width, bottom = y + height
        return [Point(x + cut, y), Point(right - cut, y), Point(right, y + cut), Point(right, bottom - cut),
                Point(right - cut, bottom), Point(x + cut, bottom), Point(x, bottom - cut), Point(x, y + cut)]
    }
}
