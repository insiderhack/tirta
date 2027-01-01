import simd

/// Buku gambar sederhana: bentuk dua dimensi menjadi segitiga berwarna untuk GPU. Tepinya dihaluskan GPU (MSAA).
struct Sketch {
    typealias Paint = SIMD4<Float>
    typealias Point = SIMD2<Float>

    /// Warna yang sudah dikali transparansinya, jadi bisa langsung ditumpuk.
    typealias Ink = SIMD4<UInt8>

    /// Letak, warna, lalu empat byte kosong. Disimpan sebagai satu nilai supaya ditulis ke memori dalam satu langkah;
    /// susunannya harus sama dengan `Vertex` di kode Metal.
    struct Vertex {
        private let whole: SIMD4<UInt32>
        var at: Point { unsafeBitCast(whole.lowHalf, to: Point.self) }
        var color: Ink { unsafeBitCast(whole.z, to: Ink.self) }
        @inline(__always) init(at: Point, color: Ink) { whole = SIMD4(lowHalf: unsafeBitCast(at, to: SIMD2<UInt32>.self), highHalf: SIMD2(unsafeBitCast(color, to: UInt32.self), 0)) }
    }

    /// Tempat semua titik. Hanya `count` yang pertama terpakai; sisanya dipakai lagi oleh gambar berikutnya.
    private var store: [Vertex] = []
    private(set) var count = 0
    var vertices: ArraySlice<Vertex> { store[..<count] }

    mutating func clear() { count = 0 }
    mutating func add(_ other: Sketch) {
        write(other.count) { spot in
            other.store.withUnsafeBufferPointer { if let first = $0.baseAddress { spot.update(from: first, count: other.count) } }
        }
    }
    /// Menyalin semua titiknya ke memori milik GPU.
    func copy(to place: UnsafeMutableRawPointer) {
        store.withUnsafeBytes { if let first = $0.baseAddress { place.copyMemory(from: first, byteCount: count * MemoryLayout<Vertex>.stride) } }
    }

    /// Menyediakan tempat sekali untuk seluruh bentuk, lalu titiknya ditulis langsung. Jendela mini menggambar belasan ribu
    /// titik setiap kali, jadi menambahkannya satu per satu dulu memakan lebih banyak CPU daripada menghitung airnya.
    /// `fill` wajib mengisi tepat `more` titik.
    @inline(__always) private mutating func write(_ more: Int, _ fill: (UnsafeMutablePointer<Vertex>) -> Void) {
        guard more > 0 else { return }
        let need = count + more
        if need > store.count {
            store.append(contentsOf: repeatElement(Vertex(at: .zero, color: .zero), count: max(need * 2, 1024) - store.count))
        }
        store.withUnsafeMutableBufferPointer { fill($0.baseAddress! + count) }
        count = need
    }

    @inline(__always) static func ink(_ paint: Paint) -> Ink {
        let alpha = min(max(paint.w, 0), 1), full = Paint(paint.x, paint.y, paint.z, 1) * alpha
        // `simd_int` satu instruksi di kedua jenis chip; konversi SIMD milik Swift jauh lebih lambat.
        let whole = simd_int(simd_min(simd_max(full, Paint(repeating: 0)), Paint(repeating: 1)) * 255 + 0.5)
        return Ink(UInt8(truncatingIfNeeded: whole.x), UInt8(truncatingIfNeeded: whole.y), UInt8(truncatingIfNeeded: whole.z), UInt8(truncatingIfNeeded: whole.w))
    }

    @inline(__always) private static func triangle(_ spot: UnsafeMutablePointer<Vertex>, _ a: Vertex, _ b: Vertex, _ c: Vertex) {
        (spot[0], spot[1], spot[2]) = (a, b, c)
    }

    /// Bidang di antara dua garis yang titiknya berpasangan. Warnanya boleh berbeda di tiap titik dan memudar ke `end`.
    @inline(__always) mutating func band(_ points: Int, _ upper: (Int) -> Point, _ lower: (Int) -> Point, _ ink: (Int) -> Ink, fadingTo end: (Int) -> Ink) {
        write((points - 1) * 6) { spot in
            var a = Vertex(at: upper(0), color: ink(0)), c = Vertex(at: lower(0), color: end(0))
            for index in 1..<points {
                let b = Vertex(at: upper(index), color: ink(index)), d = Vertex(at: lower(index), color: end(index))
                Self.triangle(spot + (index - 1) * 6, a, b, c)
                Self.triangle(spot + (index - 1) * 6 + 3, b, d, c)
                (a, c) = (b, d)
            }
        }
    }

    @inline(__always) mutating func band(_ points: Int, _ upper: (Int) -> Point, _ lower: (Int) -> Point, _ ink: (Int) -> Ink) {
        band(points, upper, lower, ink, fadingTo: ink)
    }

    mutating func band(_ upper: [Point], _ lower: [Point], _ paint: Paint) {
        let ink = Self.ink(paint)
        write((upper.count - 1) * 6) { spot in
            var a = Vertex(at: upper[0], color: ink), c = Vertex(at: lower[0], color: ink)
            for index in 1..<upper.count {
                let b = Vertex(at: upper[index], color: ink), d = Vertex(at: lower[index], color: ink)
                Self.triangle(spot + (index - 1) * 6, a, b, c)
                Self.triangle(spot + (index - 1) * 6 + 3, b, d, c)
                (a, c) = (b, d)
            }
        }
    }

    /// Seutas garis tegak-datar dari satu titik ke titik berikutnya; tebal dan warnanya boleh berubah di sepanjang jalan.
    mutating func strand(_ a: Point, _ thickA: Float, _ paintA: Paint, _ b: Point, _ thickB: Float, _ paintB: Paint) {
        let one = Self.ink(paintA), two = Self.ink(paintB)
        let right = Vertex(at: Point(b.x, b.y - thickB), color: two), low = Vertex(at: Point(a.x, a.y + thickA), color: one)
        write(6) {
            Self.triangle($0, Vertex(at: Point(a.x, a.y - thickA), color: one), right, low)
            Self.triangle($0 + 3, right, Vertex(at: Point(b.x, b.y + thickB), color: two), low)
        }
    }

    mutating func box(_ x: Float, _ y: Float, _ width: Float, _ height: Float, _ paint: Paint) {
        guard width > 0, height > 0 else { return }
        let ink = Self.ink(paint), b = Vertex(at: Point(x + width, y), color: ink), c = Vertex(at: Point(x, y + height), color: ink)
        write(6) {
            Self.triangle($0, Vertex(at: Point(x, y), color: ink), b, c)
            Self.triangle($0 + 3, b, Vertex(at: Point(x + width, y + height), color: ink), c)
        }
    }

    /// Bentuk cembung.
    mutating func shape(_ points: [Point], _ paint: Paint) {
        let ink = Self.ink(paint)
        write((points.count - 2) * 3) { spot in
            for index in 2..<points.count {
                Self.triangle(spot + (index - 2) * 3, Vertex(at: points[0], color: ink), Vertex(at: points[index - 1], color: ink), Vertex(at: points[index], color: ink))
            }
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
        write(sides * 3) { spot in
            var last = Vertex(at: center + Point(radius.x, 0), color: rim)
            for index in 1...sides {
                let angle = Float(index) / Float(sides) * 2 * .pi
                let next = Vertex(at: center + Point(cos(angle), sin(angle)) * radius, color: rim)
                Self.triangle(spot + (index - 1) * 3, middle, last, next)
                last = next
            }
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
        write(Self.compass.count * 6) { spot in
            var last = Self.compass[11]
            for (index, way) in Self.compass.enumerated() {
                let a = rim(last, radius + width / 2), b = rim(way, radius + width / 2), c = rim(last, radius - width / 2)
                Self.triangle(spot + index * 6, a, b, c)
                Self.triangle(spot + index * 6 + 3, b, rim(way, radius - width / 2), c)
                last = way
            }
        }
    }

    /// Kotak dengan sudut terpotong 45°.
    static func plate(_ x: Float, _ y: Float, _ width: Float, _ height: Float, cut: Float) -> [Point] {
        let right = x + width, bottom = y + height
        return [Point(x + cut, y), Point(right - cut, y), Point(right, y + cut), Point(right, bottom - cut),
                Point(right - cut, bottom), Point(x + cut, bottom), Point(x, bottom - cut), Point(x, y + cut)]
    }
}
