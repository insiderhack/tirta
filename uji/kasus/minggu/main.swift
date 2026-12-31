@testable import TirtaKit
import Foundation
/// Hitungan halaman Minggu ini: jam sibuk, penyebab, kejadian, dan perbandingan dengan minggu lalu.
mulai()
Preferences.shared.language = .indonesian
let cal = Calendar.current, G = 1_073_741_824.0
func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { cal.date(byAdding: .minute, value: h * 60 + m, to: cal.startOfDay(for: DayRecord.date(day)))! }
func app(_ n: String, _ c: Double, _ m: Double) -> AppUsage { AppUsage(id: n, name: n, path: "/\(n).app", cpu: c, memory: UInt64(m * G), processes: 1) }
func beat(_ d: Date, load: Double, _ a: [AppUsage], pressure: Int = 0, hot: Double? = nil) -> (Moment, [AppUsage]) { var x = Moment(t: d.timeIntervalSince1970); x.cpu = load; x.threads = [load, load]; x.pressure = pressure; x.heat = hot; x.throttled = hot != nil; return (x, a) }
/// Mengisi satu rentang dengan catatan 10 detik.
func fill(_ b: inout WeekBook, _ from: Date, _ minutes: Double, load: Double, _ a: [AppUsage], pressure: Int = 0, hot: Double? = nil) { for k in 0..<Int(minutes * 6) { let (m, l) = beat(from.addingTimeInterval(Double(k + 1) * 10), load: load, a, pressure: pressure, hot: hot); b.add(m, apps: l) } }
let calm = [app("Safari", 0.02, 2)], xc = [app("Xcode", 0.6, 4), app("Safari", 0.02, 2)], dk = [app("Docker", 0.4, 3)]
let D = 20261229
var b = WeekBook()
fill(&b, at(D, 9), 5, load: 0.05, calm); cek("tenang: 0 jam sibuk", b[D]!.total == 0 && b[D]!.recorded == 300)
fill(&b, at(D, 9, 10), 0.5, load: 0.9, xc); cek("lonjakan 30 detik diabaikan", b[D]!.total == 0)
fill(&b, at(D, 9, 20), 30, load: 0.8, xc); cek("30 menit Xcode pukul 9", b[D]!.total == 1800 && b[D]!.busy[9] == 1800 && b[D]!.ranked[0].name == "Xcode", "\(b[D]!.total)")
fill(&b, at(D, 9, 55), 10, load: 0.8, dk); cek("dibagi ke dua jam", b[D]!.busy[9] == 2100 && b[D]!.busy[10] == 300, "\(b[D]!.busy[9]) \(b[D]!.busy[10])")
fill(&b, at(D, 11), 3, load: 0.9, [app("A", 0.1, 1), app("B", 0.1, 1)]); cek("tanpa penyebab tunggal", b[D]!.total == 2580 && b[D]!.causes.reduce(0) { $0 + $1.total } == 2400)
let before = b; b.add(beat(at(D, 9, 30), load: 0.9, xc).0, apps: xc); cek("catatan lama tidak dihitung dua kali", b.days == before.days)
fill(&b, at(D, 12), 2, load: 0.1, calm, pressure: 1); fill(&b, at(D, 12, 8), 2, load: 0.1, calm, pressure: 2); fill(&b, at(D, 14, 0), 1, load: 0.1, calm, hot: 97)
cek("kejadian digabung", b[D]!.events.count == 2, b[D]!.events.map(\.title).joined(separator: "; "))
fill(&b, at(D, 15), 0.17, load: 0.1, calm, pressure: 1); cek("memori sempit 10 detik diabaikan", b[D]!.events.count == 2)
fill(&b, at(D, 23, 50), 20, load: 0.8, xc); cek("dibagi di tengah malam", b[D]!.busy[23] == 600, "\(b[D]!.busy[23]) \(b[20261230]!.busy[0])")
cek("jumlah di tengah malam", b[D]!.busy[23] + b[20261230]!.busy[0] == 1200)
let data = try! JSONEncoder().encode(b), back = try! JSONDecoder().decode(WeekBook.self, from: data); cek("disimpan lalu dibaca lagi", back.days == b.days && back.last == b.last && back.since == D, "\(data.count) bita")
var early = WeekReport(b, now: at(20261230, 14)); cek("minggu pertama", !early.isFull && early.tanks.filter { $0.record != nil }.count == 2 && early.change == nil, early.title)
print("    ", early.detail, Format.longDay(early.since), Format.day(early.fullOn), Format.day(early.comparesOn))
cek("tanggal", Format.day(early.fullOn) == "4 Januari" && Format.day(early.comparesOn) == "11 Januari")
// Dua minggu penuh.
var w = WeekBook(); let first = 20261215
func plus(_ n: Int) -> Int { DayRecord.key(cal.date(byAdding: .day, value: n, to: DayRecord.date(first))!) }
for n in 0..<14 { fill(&w, at(plus(n), 8), 60, load: 0.05, calm); let m: Double = n < 7 ? 60 : 120; if n < 13 { fill(&w, at(plus(n), 9), m, load: 0.8, n % 2 == 0 ? xc : dk) } else { fill(&w, at(plus(n), 9), 60, load: 0.8, xc) } }
let r = WeekReport(w, now: at(plus(13), 10)); cek("dua minggu penuh", r.isFull && r.tanks.allSatisfy { $0.record != nil && $0.before != nil }, r.title + " | " + r.detail.before + r.detail.strong + r.detail.after)
cek("perbandingan adil: 6 x 60 menit lebih, hari ini sama", r.change == 6 * 3600, "\(r.change ?? -1)")
let half = WeekReport(w, now: at(plus(13), 9, 30)); cek("hari ini dibandingkan sampai 9.30 saja", half.change == 6 * 3600 + 1800, "\(half.change ?? -1)")
cek("skala", r.scale == 4 * 3600, "\(r.scale)"); cek("ukuran berkas", try! JSONEncoder().encode(w).count < 60_000, "\(try! JSONEncoder().encode(w).count)")
fill(&w, at(plus(14), 8), 10, load: 0.05, calm); cek("hari ke-15: sejam pertama belum ada yang dibuang", w.days.count == 15); fill(&w, at(plus(14), 8, 10), 60, load: 0.05, calm); cek("disimpan 14 hari", w.days.count == 14 && w.days.first!.day == plus(1) && w.since == first)
let mid = WeekReport(w, now: at(plus(16), 9)); cek("hari tanpa catatan kosong, bukan 0", mid.tanks.filter { $0.record == nil }.count == 1 && mid.tanks[5].record == nil && mid.tanks[6].record?.total == 0 && mid.isFull); cek("dimatikan: hari ini tanpa tangki", WeekReport(WeekBook(), isOff: true).tanks.allSatisfy { $0.record == nil })
cek("memori yang biasa", abs((w.usualMemory("Safari", before: plus(14)) ?? 0) / G - 2) < 0.01 && w.usualMemory("Safari", before: plus(5)) == nil && w.usualMemory("Nope", before: plus(14)) == nil)
var y = WeekBook(); for n in 0..<9 { fill(&y, at(plus(n), 9), 60, load: 0.8, xc) }; let y9 = WeekReport(y, now: at(plus(8), 12)); cek("hari ke-9: belum ada perbandingan", y9.isFull && y9.change == nil, y9.title + " | " + y9.detail.strong + y9.detail.after)
for s in [30.0, 600, 3600, 5400, 23400, 72000.0] as [Double] { print("    ", Format.lasting(s), "|", Format.lasting(s, short: true), "|", Format.plate(s)) }
Preferences.shared.language = .english; print("    ", early.title, early.detail, "|", r.title, r.detail, "|", y9.title, "|", Format.lasting(3660), Format.plate(23400), Format.longDay(early.since))
Preferences.shared.language = .system
selesai()
