@testable import TirtaKit
import Foundation
/// Semua susunan jendela mini: muat, pipanya tidak bersilangan, selalu menurun, dan airnya tidak ada yang hilang.
mulai()
typealias I = Preferences.MiniItem
let all = I.allCases
// semua 63 susunan x 2 bentuk
// lebar terbesar setiap tulisan, supaya mereknya tidak pernah tertindih
func size(_ k: MiniPlan.Slot.Kind, _ row: Bool) -> CGSize { switch k { case .number: CGSize(width: row ? 34 : 44, height: 17); case .name(let i): CGSize(width: i == .memory ? 40 : 24, height: 13); case .heat: CGSize(width: 30, height: 15); case .power: CGSize(width: 34, height: 15); case .download, .upload: CGSize(width: 74, height: 15); case .brand: MiniPlan.brand } }
var tanpa = 0, tindih = 0
for shape in Preferences.MiniShape.allCases { for mask in 1..<64 {
  let items = all.enumerated().filter { mask >> $0.offset & 1 == 1 }.map(\.element), p = MiniPlan(items, shape)
  func rect(_ s: MiniPlan.Slot) -> CGRect { let z = size(s.kind, shape == .row); return CGRect(origin: CGPoint(x: s.trailing ? p.size.width - s.x - z.width : s.x, y: s.y + (s.kind == .brand ? 0 : 2)), size: CGSize(width: z.width, height: z.height - (s.kind == .brand ? 0 : 4))) }
  guard let b = p.slots.first(where: { $0.kind == .brand }).map(rect) else { tanpa += 1; print("tanpa merek", items, shape); continue }
  let hits = p.slots.filter { $0.kind != .brand && rect($0).intersects(b) }.map { "\($0.kind)" }
  let pipes = zip([p.upper, p.lower], [p.supply, p.drain]).contains { y, q in b.maxY > CGFloat(y.lowerBound) && b.minY < CGFloat(y.upperBound) && b.minX < CGFloat(q.map(\.end).max() ?? 0) + 3 }
  if !hits.isEmpty || pipes || p.tanks.contains(where: { $0.frame.intersects(b) }) || b.maxX > p.size.width - 7 || b.maxY > p.size.height - 5 { tindih += 1; print("tindih", items, shape, p.size, b, hits, pipes) }
} }
cek("merek di semua susunan", tanpa == 0 && tindih == 0)
var worst = 0.0, combos = 0, overlaps = 0, outside = 0, crossing = 0, uphill = 0
for shape in Preferences.MiniShape.allCases { for mask in 1..<64 {
  let items = all.enumerated().filter { mask >> $0.offset & 1 == 1 }.map(\.element), p = MiniPlan(items, shape); combos += 1
  if p.slots.contains(where: { $0.x < 0 || $0.y < 0 || $0.y + 13 > p.size.height || $0.x > p.size.width - 20 }) || p.size.width > 360 || p.size.height > 200 { outside += 1; print("luar", items, shape, p.size) }
  if p.supply.contains(where: { $0.end > Float(p.size.width) - 8 }) || Float(p.sink.maxY) > Float(p.size.height) { outside += 1; print("pipa luar", items, shape) }
  // tumpukan: di setiap x, pipa tidak boleh saling menindih
  for k in 0..<max(p.supply.count - 1, 0) { for (n, x) in p.supply[k].xs.enumerated() { let o = p.supply[k + 1]; if let i = o.xs.firstIndex(where: { abs($0 - x) < 0.01 }), o.bottom[i] > p.supply[k].top[n] + 0.01, x <= p.supply[k].end - 5 { crossing += 1 } } }
  // melandai ke hilir: lantai pasokan tidak pernah naik ke kanan, lantai buangan tidak pernah naik ke kiri
  for q in p.supply { for i in 1..<q.xs.count where q.bottom[i] < q.bottom[i-1] - 0.01 { uphill += 1 } }
  for q in p.drain { for i in 1..<q.xs.count where q.xs[i] < q.end - 5 && q.bottom[i] > q.bottom[i-1] + 0.01 { uphill += 1 } }
  let g = { (l: [Float]) in p.tanks.indices.map { MiniWater.Goal(level: l[$0 % 3], hot: 0.4) } }
  var w = MiniWater(p, g([0.15, 0.16, 0.42]), traffic: SIMD2(0.05, 0.03))
  let a = w.stored, g0 = w.given, d0 = w.gone
  for k in 0..<1200 { let burst = k > 500 && k < 700; w.advance(1 / 60, g(k < 200 ? [0.15, 0.16, 0.42] : [0.78, 0.46, 0.81]), traffic: burst ? SIMD2(0.7, 0.3) : SIMD2(0.05, 0.03)) }
  let lost = abs((w.given - g0) - (w.gone - d0) - (w.stored - a)) / (w.given - g0); worst = max(worst, lost)
  for (i, l) in w.levels.enumerated() where abs(l - [0.78, 0.46, 0.81][i % 3]) > 0.015 { cek("tinggi akhir", false, "\(items) \(shape) \(w.levels)") }
} }
cek("\(combos) susunan muat", outside == 0); cek("pipa tidak bersilangan", crossing == 0, "\(crossing)"); cek("selalu menurun", uphill == 0, "\(uphill)")
cek("air tidak hilang", worst < 0.002, String(format: "%.4f%%", worst * 100))
// kecepatan mengejar + ekstrem
let p = MiniPlan(all, .box); var w = MiniWater(p, [.init(level: 0.15), .init(level: 0.16), .init(level: 0.42)], traffic: .zero); var t = 0.0
while t < 20, abs(w.levels[0] - 0.78) > 0.02 || abs(w.levels[2] - 0.81) > 0.02 { w.advance(1 / 60, [.init(level: 0.78), .init(level: 0.46), .init(level: 0.81)], traffic: .zero); t += 1 / 60 }
cek("mengejar angka", t < 8, String(format: "%.1f dtk", t))
for e: Float in [0, 1] { var x = MiniWater(p, Array(repeating: .init(level: e, hot: e), count: 3), traffic: SIMD2(0.7, 0.7)); for _ in 0..<600 { x.advance(1 / 30, Array(repeating: .init(level: e, hot: e), count: 3), traffic: SIMD2(0.7, 0.7)) }; cek("ekstrem \(e)", x.levels.allSatisfy { abs($0 - e) < 0.03 }, "\(x.levels)"); var s = Sketch(); MiniArt.draw(&s, p, x, .init(p, .init(Theme.Tone()), isHot: true), .init(Theme.Tone()), isHot: true, time: 1); cek("gambar sah", s.vertices.allSatisfy { $0.at.x.isFinite && $0.at.y.isFinite }, "\(s.vertices.count) titik") }
let st = MiniArt.Stage(p, .init(Theme.Tone()), isHot: true); var s = Sketch(); let c0 = clock(); for k in 0..<300 { s.clear(); w.advance(1 / 30, [.init(level: 0.78), .init(level: 0.46), .init(level: 0.81)], traffic: .zero); MiniArt.draw(&s, p, w, st, .init(Theme.Tone()), isHot: true, time: Float(k) / 30) }
let v = Sketch.Vertex(at: SIMD2(1.5, -2), color: SIMD4(1, 2, 3, 4))
withUnsafeBytes(of: v) { b in cek("susunan titik sama dengan kode Metal: letak, lalu warna, 16 byte", MemoryLayout<Sketch.Vertex>.stride == 16 && b.load(as: SIMD2<Float>.self) == SIMD2(1.5, -2) && b.load(fromByteOffset: 8, as: SIMD4<UInt8>.self) == SIMD4(1, 2, 3, 4)) }
print("gambar", s.vertices.count, "titik,", Double(clock() - c0) / 1e6 / 300 * 1000, "ms")
// Bacaan & teks
Preferences.shared.language = .indonesian
print([0, 999, 531_000, 999_600, 13_600_000, 99_960_000, 123_400_000, 1_250_000_000].map(Format.shortRate))
var f = Frame(); var n = Snapshot(); n.cpu.total = 0.784; n.gpu = nil; n.thermal.celsius = 93; n.power.watts = 58; f.append(n); f.append(n)
let r = MiniReading(f, items: [.cpu, .memory, .heat, .power]); cek("bacaan", r.heat == "93°" && r.power == "58 W" && r.isHot && r.gauges[.cpu]?.text == "78%" && r.isReady, r.summary)
let P = Preferences.shared; for i in all { P.setMini(i, false) }; cek("tersisa satu", P.miniItems.count == 1)
selesai()
