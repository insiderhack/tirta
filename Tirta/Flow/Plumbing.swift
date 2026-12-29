import os
import SwiftUI

/// Satu ruas pipa lurus. Susunannya sama dengan `Run` di Metal.
struct PipeRun {
    /// Ujung kiri atas lalu kanan bawah, dalam titik; y = 0 di batas antara kanvas tangki dan kanvas panel.
    var ends = SIMD4<Float>()
    /// Awal jalurnya di daftar sel dan panjang jalurnya, lalu geseran pola biru dan toska.
    var water = SIMD4<Float>()
    /// Biru dan toska berjalan dari ujung akhir (1) atau dari awal (0); lalu arah dan awal jarak dari hulu.
    var path = SIMD4<Float>()
    /// Mendatar atau tidak, isi minimum, kerah (1 = ujung awal, 2 = ujung akhir), umur langkah terakhir (0...1).
    var shape = SIMD4<Float>()
    /// Air yang bergabung di awal ruas ini (biru, toska), jumlah sel, dan panjang satu sel.
    var joining = SIMD4<Float>()
}

/// Peta kotak-kotak kecil: ruas mana saja yang bisa terlihat di tiap kotak, satu bit per ruas (paling banyak 32).
/// Berkat ini setiap piksel hanya memeriksa pipa di dekatnya, bukan semua pipa.
struct PipeMap {
    static let columns = 64, rows = 12
    /// Jarak terjauh pengaruh satu pipa (bayangan, kerah, sambungan), dari garis tengahnya. Sama dengan di `network`.
    static let reach: Float = 20
    /// Susunannya sama dengan `Map` di Metal: y paling atas, kotak per titik mendatar dan tegak, lalu bit setiap kotak.
    private(set) var words = [UInt32](repeating: 0, count: 4 + columns * rows)

    init() {}
    init(_ runs: [PipeRun], width: Float) {
        assert(runs.count <= 32)
        guard width > 0, let top = runs.map(\.ends.y).min(), let bottom = runs.map(\.ends.w).max() else { return }
        let origin = top - Self.reach
        let scale = SIMD2(Float(Self.columns) / width, Float(Self.rows) / (bottom + Self.reach - origin))
        words[0] = origin.bitPattern
        words[1] = scale.x.bitPattern
        words[2] = scale.y.bitPattern
        for (index, run) in runs.enumerated() {
            // Satu titik ekstra untuk pembulatan di tepi kotak.
            let near = (run.ends.lowHalf - Self.reach - 1 - SIMD2(0, origin)) * scale
            let far = (run.ends.highHalf + Self.reach + 1 - SIMD2(0, origin)) * scale
            func span(_ a: Float, _ b: Float, _ count: Int) -> ClosedRange<Int> {
                let low = min(max(Int(a), 0), count - 1)
                return low...min(max(Int(b), low), count - 1)
            }
            for row in span(near.y, far.y, Self.rows) {
                for column in span(near.x, far.x, Self.columns) { words[4 + row * Self.columns + column] |= 1 << UInt32(index) }
            }
        }
    }
}

/// Air yang sedang berjalan di satu jalur pipa, seperti ban berjalan. Yang masuk di hulu baru keluar di hilir
/// setelah menempuh seluruh panjangnya, jadi aliran punya ujung dan ekor dan tidak ada yang hilang di tengah jalan.
struct Conveyor {
    /// Sel 0 = air yang akan masuk pada langkah berikutnya.
    private(set) var cells: [SIMD2<Float>] = []
    private(set) var length: Float = 0
    private var cell: Float = 1

    mutating func resize(_ length: Float, cell: Float) {
        guard length != self.length || cell != self.cell else { return }
        let count = Int((length / cell).rounded(.up)) + 3, last = cells.last ?? .zero
        cells = Array((cells + [SIMD2<Float>](repeating: last, count: max(count - cells.count, 0))).prefix(count))
        (self.length, self.cell) = (length, cell)
    }
    mutating func push(_ input: SIMD2<Float>) {
        guard !cells.isEmpty else { return }
        cells.removeLast()
        cells.insert(input, at: 0)
    }
    /// Air yang sampai di hilir, `age` = umur langkah terakhir. Umur 1 berarti yang keluar pada langkah berikutnya.
    func outlet(_ age: Float) -> SIMD2<Float> {
        guard cells.count > 1 else { return .zero }
        let place = min(max(length / cell + 1 - age, 0), Float(cells.count) - 1.001), index = Int(place)
        return cells[index] + (cells[index + 1] - cells[index]) * (place - Float(index))
    }
}

/// Jalur air dari hulu ke hilir, mengikuti hubungan sebenarnya antar komponen:
/// - tangki CPU → rak thread → riwayat: beban dikerjakan thread, lalu tercatat;
/// - tangki memori ↔ jaringan: data unduhan dan unggahan lewat memori;
/// - tangki penyimpanan ↔ disk: baca keluar dari tangki, tulis masuk ke tangki;
/// - memori dan GPU yang turun, serta riwayat yang sudah lewat → pipa buang di dasar → pusaran.
///
/// Airnya berasal dari chip dan hanya habis di pusaran. Pipa tanpa sumber memang kosong.
struct Plumbing {
    /// Derasnya setiap aliran, 0...1.
    struct Flows {
        var cpu: Float = 0
        /// Unduh, unggah, baca, tulis.
        var live = SIMD4<Float>()
        /// Yang dilepas tangki memori dan GPU.
        var released = SIMD2<Float>()
        /// Data tertua (masuk, keluar) yang keluar dari wadah CPU, jaringan, dan disk.
        var expired = [SIMD2<Float>](repeating: .zero, count: 3)
    }

    /// Semua ruas beserta air di dalamnya.
    struct Picture {
        var runs: [PipeRun] = []
        var cells: [SIMD2<Float>] = []
        var map = PipeMap()
    }
    /// Ditulis kanvas panel, dibaca kanvas tangki.
    static let shared = OSAllocatedUnfairLock(initialState: Picture())
    /// Yang sedang dilepas CPU, memori, dan GPU. Ditulis kanvas tangki, dibaca kanvas panel.
    static let released = OSAllocatedUnfairLock(initialState: SIMD3<Float>())

    /// Jalur air. Tiga saluran ke panel, dua buangan yang bertemu di pipa tegak, tiga riwayat, lalu empat ruas pipa dasar.
    private enum Path: Int, CaseIterable { case cpu, network, disk, memory, graphics, shaft, oldCPU, oldNetwork, oldDisk, floor0, floor1, floor2, floor3 }
    /// Laju ujung air, titik per detik.
    static let speed: Float = 190
    private static let maxCells: Float = 400

    private var belts = [Conveyor](repeating: Conveyor(), count: Path.allCases.count)
    private var cell: Float = 10, age: Float = 0
    /// Jarak alir pola air di setiap jalur.
    private var travel = [Float](repeating: 0, count: Path.allCases.count)
    private(set) var spin: Float = 0
    private var map = PipeMap()
    private var mapped: [SIMD4<Float>] = []
    private var mappedWidth: CGFloat = 0
    private var spinSpeed: Float = 0

    var cpuTravel: Float { travel[Path.cpu.rawValue] }
    /// Air CPU yang sudah sampai di rak thread.
    var cpuArrived: Float { self[.cpu].outlet(age).x }
    /// Air yang sedang ditelan pusaran.
    var swallowed: Float { min(self[.floor3].outlet(age).sum(), 1) }

    private subscript(path: Path) -> Conveyor { belts[path.rawValue] }

    static func sink(_ layout: FlowLayout, _ width: CGFloat) -> CGPoint {
        CGPoint(x: width - FlowLayout.edge, y: layout.plots[0].maxY + FlowLayout.foot + 9)
    }

    /// Memajukan air di semua jalur. `still` langsung mengisi keadaan akhirnya tanpa gerakan.
    mutating func advance(_ flows: Flows, _ dt: Float, still: Bool) {
        if still {
            for _ in 0..<Int(Self.maxCells) { step(flows) }
            age = 0
            return
        }
        age += dt * Self.speed / cell
        while age >= 1 {
            age -= 1
            step(flows)
        }
        for path in Path.allCases {
            let belt = self[path], flow = min(max((belt.cells.first ?? .zero).sum(), belt.outlet(age).sum()), 1)
            travel[path.rawValue] = (travel[path.rawValue] + (45 + 115 * flow) * Channel.speed(flow) * dt).truncatingRemainder(dividingBy: 100_000)
        }
        // Pusaran punya kelembaman: makin cepat selama air masuk, lalu melambat perlahan.
        spinSpeed += (0.25 + 9 * swallowed - spinSpeed) * (1 - exp(-dt * 1.6))
        spin = (spin + spinSpeed * dt).truncatingRemainder(dividingBy: 2 * .pi)
    }

    /// Satu langkah ban berjalan, dari hulu ke hilir. Hasil setiap jalur menjadi masukan jalur berikutnya.
    private mutating func step(_ flows: Flows) {
        func push(_ path: Path, _ input: SIMD2<Float>) { belts[path.rawValue].push(input) }
        push(.cpu, SIMD2(flows.cpu, 0))
        push(.network, SIMD2(flows.live.x, flows.live.y))
        push(.disk, SIMD2(flows.live.z, flows.live.w))
        push(.memory, SIMD2(flows.released.x, 0))
        push(.graphics, SIMD2(flows.released.y, 0))
        push(.shaft, self[.memory].outlet(1) + self[.graphics].outlet(1))
        push(.oldCPU, flows.expired[0])
        push(.oldNetwork, flows.expired[1])
        push(.oldDisk, flows.expired[2])
        push(.floor0, self[.oldCPU].outlet(1))
        push(.floor1, self[.floor0].outlet(1) + self[.oldNetwork].outlet(1))
        push(.floor2, self[.floor1].outlet(1) + self[.shaft].outlet(1))
        push(.floor3, self[.floor2].outlet(1) + self[.oldDisk].outlet(1))
    }

    /// Menyusun semua ruas beserta airnya. `live` = jarak alir unduh, unggah, baca, tulis.
    mutating func picture(_ layout: FlowLayout, width: CGFloat, live: SIMD4<Float>) -> Picture {
        let tanks = TankLayout(size: CGSize(width: width, height: 400)).frames
        let base = -Float(TankLayout.below)
        // Dua ketinggian di bawah tangki: buangan lewat atas, saluran ke panel lewat bawah, jadi tidak ada yang berpotongan.
        let high = base + 17, low = base + 37
        let top = Float(layout.plots[0].minY), bottom = Float(layout.plots[0].maxY)
        let icon = Float(layout.plots[1].midY) - 12
        let sink = Self.sink(layout, width), floor = Float(sink.y)
        let cpu = Float(tanks[0].midX), rack = Float(layout.rack.midX)
        let data = Float(tanks[1].midX) - 30, spill = Float(tanks[1].midX) + 30
        let globe = Float(layout.port(1).x), disk = Float(layout.port(2).x), gpu = Float(tanks[2].midX)
        // Pipa buang turun lewat celah di antara panel jaringan dan disk.
        let shaft = Float(layout.plots[2].minX - FlowLayout.gap / 2)

        var runs: [PipeRun] = [], owners: [Path] = []
        var lengths = [Float](repeating: 0, count: Path.allCases.count)
        /// Menambah satu ruas di ujung jalurnya.
        func add(_ path: Path, _ ends: SIMD4<Float>, _ span: Float, _ coordinate: Float, turn: Float, level: Bool, least: Float, collar: Float) {
            let start = lengths[path.rawValue], shift: SIMD2<Float>
            var reversed = SIMD2<Float>()
            switch path {
            // Unduhan naik dari jaringan ke memori, unggahan turun. Yang dibaca turun dari penyimpanan, yang ditulis naik.
            case .network: (shift, reversed) = (SIMD2(live.x, -live.y), SIMD2(1, 0))
            case .disk: (shift, reversed) = (SIMD2(-live.z, live.w), SIMD2(0, 1))
            default: shift = SIMD2(repeating: -travel[path.rawValue])
            }
            runs.append(PipeRun(ends: ends, water: SIMD4(lowHalf: .zero, highHalf: shift),
                                path: SIMD4(lowHalf: reversed, highHalf: SIMD2(turn, start - turn * coordinate)),
                                shape: SIMD4(level ? 1 : 0, least, collar, age)))
            owners.append(path)
            lengths[path.rawValue] += span
        }
        func down(_ path: Path, _ x: Float, _ from: Float, _ to: Float, least: Float = 0, collar: Float = 0) {
            add(path, SIMD4(x, from, x, to), to - from, from, turn: 1, level: false, least: least, collar: collar)
        }
        func across(_ path: Path, _ from: Float, _ to: Float, _ y: Float, least: Float = 0) {
            add(path, SIMD4(min(from, to), y, max(from, to), y), abs(to - from), from, turn: to >= from ? 1 : -1, level: true, least: least, collar: 0)
        }
        let always: Float = 0.16

        down(.cpu, cpu, base, low, least: always, collar: 1)
        across(.cpu, cpu, rack, low, least: always)
        down(.cpu, rack, low, top + 2, least: always, collar: 2)

        down(.network, data, base, low, least: always, collar: 1)
        across(.network, data, globe, low, least: always)
        down(.network, globe, low, icon, least: always)
        down(.disk, disk, base, icon, least: always, collar: 1)

        down(.memory, spill, base, high, collar: 1)
        across(.memory, spill, shaft, high)
        down(.graphics, gpu, base, high, collar: 1)
        across(.graphics, gpu, shaft, high)
        down(.shaft, shaft, high, floor - 6)

        // Air tertua ada di ujung kiri setiap wadah, jadi dari situlah ia keluar.
        let outlets = layout.plots.map { Float($0.minX) + Float(FlowLayout.outlet) }
        for (path, x) in zip([Path.oldCPU, .oldNetwork, .oldDisk], outlets) { down(path, x, bottom, floor - 6, collar: 1) }
        // Pipa dasar mengumpulkan semuanya dari kiri ke kanan, sampai ke pusaran.
        across(.floor0, outlets[0], outlets[1], floor)
        across(.floor1, outlets[1], shaft, floor)
        across(.floor2, shaft, outlets[2], floor)
        across(.floor3, outlets[2], Float(sink.x), floor)

        let size = max(10, lengths.reduce(0, +) / Self.maxCells)
        if size != cell { cell = size }
        var cells: [SIMD2<Float>] = [], starts: [Float] = []
        for index in belts.indices {
            belts[index].resize(lengths[index], cell: cell)
            starts.append(Float(cells.count))
            cells += belts[index].cells
        }
        let joining: [Path: Path] = [.floor1: .oldNetwork, .floor2: .shaft, .floor3: .oldDisk]
        for (index, path) in owners.enumerated() {
            runs[index].water.x = starts[path.rawValue]
            runs[index].water.y = lengths[path.rawValue]
            runs[index].joining = SIMD4(lowHalf: joining[path].map { self[$0].outlet(age) } ?? .zero,
                                        highHalf: SIMD2(Float(self[path].cells.count), cell))
        }
        // Letak pipa hanya berubah kalau jendelanya berubah ukuran.
        let ends = runs.map(\.ends)
        if ends != mapped || width != mappedWidth {
            map = PipeMap(runs, width: Float(width))
            (mapped, mappedWidth) = (ends, width)
        }
        return Picture(runs: runs, cells: cells, map: map)
    }
}
