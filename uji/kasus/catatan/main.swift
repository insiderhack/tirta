@testable import TirtaKit
import AppKit
/// Riwayat, catatan mingguan, dan rekaman tetap selamat saat jam Mac berubah, berkasnya rusak, atau foldernya tidak bisa ditulis.
mulai()
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true), files = FileManager.default
try? files.removeItem(at: root); try! files.createDirectory(at: root, withIntermediateDirectories: true)
let G = 1_073_741_824.0, now = Date().timeIntervalSince1970.rounded(), I = ContinuousClock.now
func app(_ n: String, _ c: Double = 0.6) -> AppUsage { AppUsage(id: "/\(n).app", name: n, path: "/\(n).app", cpu: c, memory: UInt64(2 * G), processes: 1) }
func moment(_ t: Double, _ load: Double = 0.8) -> Moment { var m = Moment(t: t); m.cpu = load; m.threads = [load]; m.memory = [1, 1, 1, 1, 0, 16].map { UInt64(Double($0) * G) }; m.flow = [0, 0, 0, 0]; m.storage = [1_000_000_000_000, 500_000_000_000]; return m }
func sub(_ n: String) -> URL { let u = root.appending(path: n, directoryHint: .isDirectory); try! files.createDirectory(at: u, withIntermediateDirectories: true); return u }
func names(_ u: URL) -> [String] { (try? files.contentsOfDirectory(atPath: u.path))?.sorted() ?? [] }
func put(_ s: String, _ u: URL) { try! Data(s.utf8).write(to: u) }
Task { @MainActor in
  // ---- K1: pencatat 24 jam saat jam mundur 7 jam
  var r = HistoryRecorder(), sec = 0.0, notes: [Double] = []
  func step(_ wall: Double) { let at = I + .seconds(sec); let due = r.isDue(interval: 2, at: at); if r.add(Snapshot(), Date(timeIntervalSince1970: wall), closing: due, at: at) != nil { notes.append(sec) }; sec += 2 }
  for k in 0..<3600 { step(now + 7 * 3600 + Double(k) * 2) }
  let fixed = sec, before = notes.count; for k in 0..<3600 { step(now + 7200 + Double(k) * 2) }
  cek("jam mundur 7 jam: catatan berikutnya", (notes.first { $0 > fixed }! - fixed) <= 20, "\(notes.first { $0 > fixed }! - fixed) detik; 2 jam sebelum \(before), sesudah \(notes.count - before)")
  // ---- K1: peringatan
  var gate = Alerts.Gate(); cek("peringatan belum", !gate.due(.memory, true, I)); cek("peringatan 9 detik belum", !gate.due(.memory, true, I + .seconds(9))); cek("peringatan 10 detik", gate.due(.memory, true, I + .seconds(10))); cek("tidak diulang 29 menit", !gate.due(.memory, true, I + .seconds(1700))); cek("diulang 30 menit", gate.due(.memory, true, I + .seconds(1815)))
  // ---- ClockWatch
  var w = ClockWatch(); cek("belum tenang", !w.isSettled(now, I) && !w.isSettled(now + 3500, I + .seconds(3500))); cek("tenang setelah sejam", w.isSettled(now + 3605, I + .seconds(3605))); cek("loncat 40 hari", !w.isSettled(now + 40 * 86400, I + .seconds(3615))); cek("mundur lagi", !w.isSettled(now + 3625, I + .seconds(3625))); cek("tenang lagi", w.isSettled(now + 7300, I + .seconds(7300)))
  // ---- K1: riwayat 24 jam, jam maju 40 hari selama 30 menit, lalu dibetulkan, lalu sejam berjalan
  for ahead in [7 * 3600.0, 40 * 86400.0] as [Double] {
    let u = sub("maju-\(Int(ahead / 3600))"), s = HistoryStore(u); var t = 0.0
    for k in 0..<1440 { await s.add(moment(now - 86400 + Double(k) * 60), apps: [app("A")], at: I + .seconds(t)) ; t += 60 }
    await s.flush(); let full = await s.load(now: now).moments.count
    for _ in 0..<180 { t += 10; await s.add(moment(now + ahead + t), apps: [app("A")], at: I + .seconds(t)) }; await s.flush()
    cek("maju \(Int(ahead / 3600)) jam: tidak ada yang hilang", await s.load(now: now).moments.count == full, "\(full) catatan, \(names(u).count) berkas")
    let base = t; for _ in 0..<800 { t += 10; await s.add(moment(now + t - base), apps: [app("A")], at: I + .seconds(t)) }; await s.flush()
    let hours = names(u).compactMap { Int($0.dropLast(6)) }, end = now + t - base
    cek("  setelah dibetulkan 2 jam: baru tercatat, masa depan terbuang", await s.load(now: end).moments.filter { $0.t > now }.count == 800 && hours.allSatisfy { Double($0) * 3600 <= end }, "\(hours.count) berkas")
    cek("  yang lewat 24 jam terbuang", hours.allSatisfy { Double($0 + 1) * 3600 >= end - 86400 - 3600 })
  }
  // Mac yang selalu dinyalakan sebentar: berkas lama tidak menumpuk
  do { let u = sub("sebentar"); for k in 0..<200 { put("\n", u.appending(path: "\(Int(now / 3600) - 300 + k).jsonl")) }; let s = HistoryStore(u); for k in 0..<6 { await s.add(moment(now + Double(k) * 10), apps: [], at: I + .seconds(Double(k) * 10)) }; cek("paling banyak 48 berkas", names(u).count == 48, "\(names(u).count)") }
  // ---- K3: folder tidak bisa ditulis
  do {
    let u = sub("gagal"), s = HistoryStore(u); for k in 0..<6 { await s.add(moment(now - 5000 + Double(k) * 10), apps: [app("Lama")]) }
    let f = u.appending(path: names(u)[0]); chmod(f.path, 0o400); chmod(u.path, 0o500)
    for k in 6..<300 { await s.add(moment(now - 5000 + Double(k) * 10), apps: [app(k < 100 ? "Lama" : "Baru\(k % 3)")]) }
    chmod(u.path, 0o700); chmod(f.path, 0o600); for k in 300..<306 { await s.add(moment(now - 5000 + Double(k) * 10), apps: [app("Baru0")]) }
    let a = await s.load(); cek("gagal 49 menit lalu pulih", a.moments.count == 306 && Set(a.moments.map(\.t)).count == 306, "\(a.moments.count) dari 306, tanpa ganda"); cek("  nama aplikasinya ikut", a.moments.allSatisfy { $0.apps.count == 1 }, a.names.map(\.name).sorted().joined(separator: ","))
    let b = await HistoryStore(u).load(); cek("  dibaca ulang dari disk", b.moments.count == 306 && b.names.count == 4)
    chmod(f.path, 0o400); chmod(u.path, 0o500); for k in 0..<1000 { await s.add(moment(now + 90000 + Double(k) * 10), apps: []) }; chmod(u.path, 0o700); chmod(f.path, 0o600); await s.flush(); let c = await s.load(now: now + 110000); cek("paling banyak sejam ditunggu", (350...372).contains(c.moments.count), "\(c.moments.count)")
  }
  // ---- K2: angka mustahil di riwayat
  do {
    let edits: [(String, (inout Moment) -> Void)] = [("cpu 1e300", { $0.cpu = 1e300 }), ("cpu -1", { $0.cpu = -1 }), ("gpu", { $0.gpu = 1e300 }), ("memori", { $0.memory = [.max, .max, 1, 1, 0, 16] }), ("memori total 0", { $0.memory[5] = 0 }), ("aliran", { $0.flow = [1e300, 0, 0, 0] }), ("rest", { $0.rest = [0.1, 1e300, 3] }), ("rest jumlah", { $0.rest = [0.1, 1, 1e300] }), ("baterai", { $0.battery = [0.5, 0, 0, 1e300] }), ("suhu", { $0.heat = 1e300 }), ("kipas", { $0.fans = [1e300, 1] }), ("daya", { $0.watts = 1e300 }), ("core cepat", { $0.fast = -4 }), ("penyimpanan", { $0.storage = [-1, 5] })]
    let u = sub("angka"), s = HistoryStore(u); var k = 0.0; for e in edits { var m = moment(now - 1000 + k); e.1(&m); await s.add(m, apps: [app("A")]); k += 10 }
    await s.add(moment(now - 1000 + k), apps: [app("A")]); let a = await s.load(); cek("angka mustahil dilewati, yang sehat tetap", a.moments.count == 1, "\(a.moments.count)")
    let f = Replay.frame(a, 0); cek("bingkai jadi", Format.percent(f.now.cpu.total) == "80%", Verdict(f, isPast: true).title)
    var healthy = moment(now - 5); healthy.battery = [0.5, 0, 1, -1]; healthy.rest = [0.1, 5e9, 700]; healthy.fast = 1; healthy.gpu = 0.4; healthy.heat = 95; healthy.fans = [1200, 6000]; healthy.watts = 200; healthy.swapping = [1e6, 2e9]; healthy.cpu = 1.0000001; cek("catatan biasa tetap lolos", healthy.isSound)
  }
  // ---- K2: catatan mingguan rusak
  let k0 = DayRecord.key(.now), k1 = DayRecord.key(.now.addingTimeInterval(-86400)), full = "[" + Array(repeating: "60", count: 24).joined(separator: ",") + "]"
  func day(_ k: Int, _ h: String) -> String { "{\"day\":\(k),\"busy\":\(h),\"causes\":[{\"id\":\"x\",\"name\":\"x\",\"hours\":\(h)}],\"events\":[],\"habits\":{},\"recorded\":7200}" }
  func book(_ d: String, last: String = "0") -> String { "{\"last\":\(last),\"since\":\(k1),\"days\":[\(d)]}" }
  let many = "[" + Array(repeating: "1e300", count: 24).joined(separator: ",") + "]"
  for (n, text, left, aside) in [("jam kurang", book(day(k1, "[1,2,3]") + "," + day(k0, full)), 1, true), ("bukan JSON", "{{{", 0, true), ("kosong", "", 0, true), ("angka mustahil", book(day(k1, many) + "," + day(k0, full)), 1, true), ("tanggal mustahil", book(day(99999999, full) + "," + day(-5, full) + "," + day(k0, full)), 1, true), ("waktu mustahil", book(day(k0, full), last: "1e300"), 1, true), ("sehat", book(day(k1, full) + "," + day(k0, full)), 2, false)] {
    let u = sub("minggu-" + n.replacingOccurrences(of: " ", with: "-")), h = HistoryStore(sub("kosong")), f = u.appending(path: "days.json"); put(text, f)
    let log = WeekLog(u); log.start(h); try? await Task.sleep(for: .seconds(0.4)); _ = WeekReport(log.book).title; log.add(moment(now), apps: [app("A")]); log.flush()
    let kept = names(u).contains("days.rusak.json"); cek("minggu \(n)", log.book.days.filter { $0.day != k0 || $0.recorded > 100 }.count == left && kept == aside && names(u).contains("days.json"), "\(log.book.days.count) hari, disisihkan: \(kept)")
    if kept { cek("  isinya utuh", (try? String(contentsOf: u.appending(path: "days.rusak.json"), encoding: .utf8)) == text); log.erase(); cek("  terhapus bersama catatannya", names(u).isEmpty) }
  }
  // ---- K1: buku mingguan
  let zero = Calendar.current.startOfDay(for: .now).timeIntervalSince1970
  func two() -> WeekBook { var b = WeekBook(); for back in stride(from: 13, through: 1, by: -1) { for k in 0..<180 { b.add(moment(zero - Double(back) * 86400 + 36000 + Double(k) * 10), apps: [app("A")]) } }; return b }
  for ahead in [7 / 24.0, 3, 40, -40] {
    var b = two(); let old = b.days; for k in 0..<180 { b.add(moment(zero + 300 + ahead * 86400 + Double(k) * 10), apps: [app("A")], isLive: true) }
    let same = old.allSatisfy { b[$0.day] != nil }; for k in 0..<500 { b.add(moment(zero + 300 + Double(k) * 10), apps: [app("A")], isLive: true) }
    let next = DayRecord.key(.now.addingTimeInterval(86400))
    cek("minggu, jam meleset \(String(format: "%.1f", ahead)) hari", same && old.allSatisfy { b[$0.day] != nil } && b.days.allSatisfy { $0.day <= next } && b[k0]!.total >= 3600, "\(old.count) hari asli utuh, kini \(b.days.count) hari; hari ini \(Format.lasting(b[k0]!.total)); \(WeekReport(b).title)")
    if ahead == -40 { cek("  mulai mencatat", b.since == old.first!.day || b.since! < old.first!.day, "\(b.since!)") }
  }
  do { var b = two(); for d in 1...3 { for k in 0..<400 { b.add(moment(zero + Double(d) * 86400 + 30000 + Double(k) * 10), apps: [app("A")], isLive: true) } }; cek("hari ke-15 ke atas dibuang seperti biasa", b.days.count <= 14 && b.days.last!.day == DayRecord.key(Date(timeIntervalSince1970: zero + 3 * 86400 + 30000)), "\(b.days.count)") }
  do { var b = two(); let c = b.days; b.add(moment(zero - 5 * 86400 + 36000), apps: [app("A")]); cek("tambalan lama tidak dihitung dua kali", b.days == c) }
  // ---- K2 dan K1: rekaman
  for (n, text, left) in [("rusak", "[{\"start\":1", 0), ("mustahil", "[{\"start\":0,\"end\":1e300,\"cpu\":0.5,\"peak\":0.5},{\"start\":\(now - 100),\"end\":\(now),\"cpu\":0.5,\"peak\":0.6}]", 1), ("sehat", "[{\"start\":\(now - 100),\"end\":\(now),\"cpu\":0.5,\"peak\":0.6}]", 1)] {
    let u = sub("sesi-" + n); put(text, u.appending(path: "sessions.json")); let s = Sessions(u); _ = s.all.map(\.title); cek("rekaman \(n)", s.all.count == left && names(u).contains("sessions.rusak.json") == (n != "sehat"), "\(names(u))")
    if let x = s.all.first { s.remove(x); cek("  dihapus tanpa sisa", names(u).isEmpty) }
  }
  do { let s = Sessions(sub("sesi-baru")); s.begin(); var x = Snapshot(); x.cpu.total = 0.5; s.add(x); let d = s.finish(at: .now + .seconds(120))!; cek("lama rekaman", abs(d.seconds - 120) < 1, d.title) }
  do { let u = sub("umur"), f = u.appending(path: "days.json"); put("{", f); try! files.setAttributes([.modificationDate: Date.now.addingTimeInterval(-30 * 86400)], ofItemAtPath: f.path); Aside.keep(f); Aside.tidy(f); cek("yang baru disisihkan tetap ada", names(u) == ["days.rusak.json"]); try! files.setAttributes([.modificationDate: Date.now.addingTimeInterval(-15 * 86400)], ofItemAtPath: u.appending(path: "days.rusak.json").path); Aside.tidy(f); cek("setelah dua minggu dibuang", names(u).isEmpty) }
  // ---- K8
  let odd: [Int: [[String: Any]]] = [500: [["AssertType": "PreventUserIdleSystemSleep", "AssertLevel": 255, "AssertionOnBehalfOfPID": 99_999_999_999]]]; cek("nomor proses mustahil dilewati", AwakeSampler.keepers(odd) { _ in nil }.isEmpty)
  selesai()
}
RunLoop.main.run()
