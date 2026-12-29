import os
import SwiftUI

/// Satu ruas pipa lurus. Susunannya sama dengan `Run` di Metal.
struct PipeRun {
    /// Ujung kiri atas lalu kanan bawah, dalam titik; y = 0 di batas antara kanvas tangki dan kanvas panel.
    var ends = SIMD4<Float>()
    /// Derasnya aliran biru dan toska, lalu geseran polanya.
    var water = SIMD4<Float>()
    /// Aliran di ruas sebelumnya (biru, toska), supaya tinggi air tidak meloncat di sambungan.
    var before = SIMD4<Float>()
    /// Mendatar atau tidak, isi minimum, kerah (1 = ujung awal, 2 = ujung akhir).
    var shape = SIMD4<Float>()
}

/// Jalur air dari hulu ke hilir, mengikuti hubungan sebenarnya antar komponen:
/// - tangki CPU → rak thread → riwayat: beban dikerjakan thread, lalu tercatat;
/// - tangki memori ↔ jaringan: data unduhan dan unggahan lewat memori;
/// - tangki penyimpanan ↔ disk: baca keluar dari tangki, tulis masuk ke tangki;
/// - memori dan GPU yang turun, serta riwayat yang sudah lewat → pipa buang di dasar → pusaran.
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

    /// Ditulis kanvas panel, dibaca kanvas tangki.
    static let shared = OSAllocatedUnfairLock(initialState: [PipeRun]())
    /// Yang sedang dilepas CPU, memori, dan GPU. Ditulis kanvas tangki, dibaca kanvas panel.
    static let released = OSAllocatedUnfairLock(initialState: SIMD3<Float>())

    /// Jarak alir per aliran: CPU, memori, GPU, gabungan keduanya, tiga riwayat, lalu pipa dasar.
    private var travel = [Float](repeating: 0, count: 8)
    private(set) var spin: Float = 0
    var cpuTravel: Float { travel[0] }

    static func sink(_ layout: FlowLayout, _ width: CGFloat) -> CGPoint {
        CGPoint(x: width - FlowLayout.edge, y: layout.plots[0].maxY + FlowLayout.foot + 9)
    }

    mutating func advance(_ flows: Flows, _ dt: Float) {
        let released = max(flows.released.x, flows.released.y)
        let expired = flows.expired.map { $0.max() }
        let total = max(released, expired.max() ?? 0)
        for (index, flow) in ([flows.cpu, flows.released.x, flows.released.y, released] + expired + [total]).enumerated() {
            travel[index] = (travel[index] + (14 + 110 * flow) * dt).truncatingRemainder(dividingBy: 100_000)
        }
        spin = (spin + (0.3 + 8 * total) * dt).truncatingRemainder(dividingBy: 2 * .pi)
    }

    /// Menyusun semua ruas. `live` = jarak alir unduh, unggah, baca, tulis.
    func runs(_ layout: FlowLayout, width: CGFloat, _ flows: Flows, live: SIMD4<Float>) -> (runs: [PipeRun], total: SIMD2<Float>) {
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

        var runs: [PipeRun] = []
        /// `shift` = geseran pola biru dan toska; negatif berarti mengalir ke bawah atau ke kanan.
        func down(_ x: Float, _ from: Float, _ to: Float, _ flow: SIMD2<Float>, _ shift: SIMD2<Float>, least: Float, collar: Float = 0) {
            runs.append(PipeRun(ends: SIMD4(x, from, x, to), water: SIMD4(lowHalf: flow, highHalf: shift), before: SIMD4(lowHalf: flow, highHalf: .zero),
                                shape: SIMD4(0, least, collar, 0)))
        }
        func across(_ from: Float, _ to: Float, _ y: Float, _ flow: SIMD2<Float>, _ shift: SIMD2<Float>, least: Float, before: SIMD2<Float>? = nil) {
            let turn: Float = to >= from ? 1 : -1
            runs.append(PipeRun(ends: SIMD4(min(from, to), y, max(from, to), y), water: SIMD4(lowHalf: flow, highHalf: shift * turn),
                                before: SIMD4(lowHalf: before ?? flow, highHalf: .zero), shape: SIMD4(1, least, 0, 0)))
        }
        let always: Float = 0.16

        let load = SIMD2(flows.cpu, 0), fall = SIMD2(-travel[0], 0)
        down(cpu, base, low, load, fall, least: always, collar: 1)
        across(cpu, rack, low, load, fall, least: always)
        down(rack, low, top + 2, load, fall, least: always, collar: 2)

        // Unduhan naik dari jaringan ke memori, unggahan turun.
        let net = SIMD2(flows.live.x, flows.live.y), netShift = SIMD2(live.x, -live.y)
        down(data, base, low, net, netShift, least: always, collar: 1)
        across(data, globe, low, net, netShift, least: always)
        down(globe, low, icon, net, netShift, least: always)

        // Yang dibaca turun dari penyimpanan, yang ditulis naik ke sana.
        down(disk, base, icon, SIMD2(flows.live.z, flows.live.w), SIMD2(-live.z, live.w), least: always, collar: 1)

        let memory = SIMD2(flows.released.x, 0), graphics = SIMD2(flows.released.y, 0)
        let released = SIMD2(flows.released.max(), 0)
        down(spill, base, high, memory, SIMD2(-travel[1], 0), least: 0, collar: 1)
        across(spill, shaft, high, memory, SIMD2(-travel[1], 0), least: 0)
        down(gpu, base, high, graphics, SIMD2(-travel[2], 0), least: 0, collar: 1)
        across(gpu, shaft, high, graphics, SIMD2(-travel[2], 0), least: 0)
        down(shaft, high, floor - 6, released, SIMD2(-travel[3], 0), least: 0)

        // Air tertua ada di ujung kiri setiap wadah, jadi dari situlah ia keluar.
        let outlets = layout.plots.map { Float($0.minX) + Float(FlowLayout.outlet) }
        for index in 0..<3 {
            down(outlets[index], bottom, floor - 6, flows.expired[index], SIMD2(repeating: -travel[4 + index]), least: 0, collar: 1)
        }
        // Pipa dasar mengumpulkan semuanya dari kiri ke kanan.
        let stops = [(outlets[0], flows.expired[0]), (outlets[1], flows.expired[1]), (shaft, released), (outlets[2], flows.expired[2])]
        var carried = SIMD2<Float>()
        for (index, stop) in stops.enumerated() {
            let before = carried
            carried = pointwiseMax(carried, stop.1)
            across(stop.0, index + 1 < stops.count ? stops[index + 1].0 : Float(sink.x), floor, carried,
                   SIMD2(repeating: -travel[7]), least: always, before: index == 0 ? carried : before)
        }
        return (runs, carried)
    }
}
