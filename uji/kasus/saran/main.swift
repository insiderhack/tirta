@testable import TirtaKit
import AppKit
/// Kapan Tirta menegur, kapan diam, judul yang ditahan, rekaman, dan jarak antarkata.
mulai()
let G = 1_073_741_824.0
func a(_ n: String, _ c: Double, _ m: Double) -> AppUsage { AppUsage(id: n, name: n, path: "/\(n).app", cpu: c, memory: UInt64(m * G), processes: 1) }
MainActor.assumeIsolated {
  Preferences.shared.language = .indonesian
  let total = UInt64(64 * G), long = Date(timeIntervalSince1970: 0)
  func run(_ v: inout Advisor, from: Double, _ seconds: Double, _ apps: [AppUsage], usual: @escaping (String) -> Double? = { _ in nil }, used: @escaping (String) -> Date? = { _ in nil }) -> [Advice] { var r: [Advice] = []; for t in stride(from: from + 10, through: from + seconds, by: 10) { r = v.update(t, apps, total: total, busyFor: 1200, usual: usual, lastUsed: used) }; return r }
  let b = 1_000_000.0
  var v = Advisor(); cek("sibuk 19 menit: diam", run(&v, from: b, 1140, [a("Docker", 0.4, 1)]).isEmpty)
  let r = run(&v, from: b + 1140, 60, [a("Docker", 0.4, 1)]); cek("sibuk 20 menit", r.count == 1 && r[0].kind == .busy && r[0].seconds == 1200 && abs(r[0].cpu - 0.4) < 1e-6, "\(r.first?.seconds ?? 0)")
  _ = run(&v, from: b + 1200, 30, [a("Docker", 0.1, 1)]); cek("turun sebentar tetap dihitung", !run(&v, from: b + 1230, 10, [a("Docker", 0.4, 1)]).isEmpty)
  _ = run(&v, from: b + 1240, 60, [a("Docker", 0.1, 1)]); cek("berhenti", run(&v, from: b + 1300, 600, [a("Docker", 0.4, 1)]).isEmpty)
  v = Advisor(); cek("24% tidak pernah", run(&v, from: b, 3000, [a("X", 0.24, 1)]).isEmpty)
  v = Advisor(); cek("kebiasaan butuh 10 menit", run(&v, from: b, 500, [a("Safari", 0.1, 5)], usual: { _ in 2.4 * G }).isEmpty); let h = run(&v, from: b + 500, 200, [a("Safari", 0.1, 5)], usual: { _ in 2.4 * G }); cek("di luar kebiasaan", h.first?.kind == .habit && abs(h[0].times - 2.08) < 0.01)
  v = Advisor(); cek("kebiasaan: harus lebih 1 GB", run(&v, from: b, 1200, [a("Mini", 0.1, 0.9)], usual: { _ in 0.3 * G }).isEmpty)
  v = Advisor(); cek("menganggur", run(&v, from: b, 700, [a("Photos", 0, 3)], used: { _ in long }).first?.kind == .idle)
  v = Advisor(); cek("menganggur: yang kecil diabaikan", run(&v, from: b, 700, [a("Photos", 0, 1)], used: { _ in long }).isEmpty)
  v = Advisor(); cek("menganggur: yang bekerja diabaikan", run(&v, from: b, 700, [a("Music", 0.01, 3)], used: { _ in long }).isEmpty)
  v = Advisor(); cek("menganggur: dipakai sejam lalu", run(&v, from: b, 700, [a("Photos", 0, 3)], used: { _ in Date(timeIntervalSince1970: b - 3600) }).isEmpty)
  v = Advisor(); let all = run(&v, from: b, 1300, [a("Photos", 0, 3), a("Safari", 0.1, 5), a("Docker", 0.4, 1)], usual: { $0 == "Safari" ? 2 * G : nil }, used: { $0.contains("Photos") ? long : nil }); cek("urutan", all.map(\.kind) == [.busy, .habit, .idle], "\(all.map(\.kind))")
  // Judul yang ditahan
  func verdict(_ cpu: Double, _ apps: [AppUsage]) -> (Verdict, [AppUsage]) { var f = Frame(); for _ in 0..<4 { var s = Snapshot(); s.cpu = CPUUsage(total: cpu, threads: [cpu], fastCount: nil); s.memory.total = total; s.apps = AppList(apps: apps); f.append(s) }; return (Verdict(f), f.list.apps) }
  let calm = verdict(0.1, [a("A", 0.05, 1), a("B", 0.02, 1)]), busy = verdict(0.7, [a("A", 0.5, 1), a("B", 0.02, 1)]), other = verdict(0.7, [a("A", 0.05, 1), a("B", 0.5, 1)]), full = verdict(0.97, [a("A", 0.9, 1), a("B", 0.02, 1)])
  let z = ContinuousClock.now; var hold = VerdictHold(); print("    ", calm.0.title, "|", busy.0.title, "|", full.0.title)
  func up(_ v: (Verdict, [AppUsage]), _ s: Double) -> String { hold.update(v.0, v.1, z + .seconds(s)).title }
  cek("judul pertama langsung tampil", up(calm, 0) == calm.0.title); cek("judul ditahan", up(busy, 2) == calm.0.title); cek("kedipan dibuang", up(calm, 4) == calm.0.title && up(busy, 6) == calm.0.title)
  cek("tampil setelah 3 detik", up(busy, 9) == busy.0.title); _ = up(calm, 11); _ = up(other, 13); _ = up(calm, 15); _ = up(other, 17); cek("bolak-balik berhenti dalam 9 detik", up(calm, 20) == calm.0.title)
  // Rekaman
  let dir = FileManager.default.temporaryDirectory.appending(path: "sess-\(getpid())"); let s = Sessions(dir); s.begin()
  for i in 0..<10 { var n = Snapshot(); n.cpu = CPUUsage(total: i < 5 ? 0.5 : 0.9, threads: [], fastCount: nil); n.thermal = .init(celsius: 60 + Double(i), fans: [], isThrottling: false); if i % 5 == 0 { n.apps = AppList(apps: [a("Xcode", 0.5, 1), a("A", 0.1, 1)]) }; s.add(n) }
  let done = s.finish(at: .now + .seconds(250)); cek("rekaman", done.map { abs($0.cpu - 0.7) < 1e-9 && $0.peak == 0.9 && $0.heat == 69 && $0.app == "Xcode" } ?? false, done?.title ?? "")
  s.rename(done!, "  Ekspor  "); cek("ganti nama, baca lagi", Sessions(dir).all.first?.name == "Ekspor"); s.begin(); cek("rekaman kosong tidak disimpan", s.finish() == nil && s.all.count == 1); s.remove(s.all[0]); cek("dihapus", Sessions(dir).all.isEmpty); try? FileManager.default.removeItem(at: dir)
  cek("notifikasi sekali sehari", Alerts.isDue("d", [:], 1) && !Alerts.isDue("d", ["d": 1], 1) && Alerts.isDue("d", ["d": 1], 2))
  cek("mencocokkan kata", MorphLine.LineView.match(["Mac", "Anda", "santai"], ["Mac", "Anda", "sedang", "sibuk"]) == [0: 0, 1: 1] && MorphLine.LineView.match([], ["a"]).isEmpty)
  var p = Phrase(); p.quiet("Sibuk "); p.strong("9 jam"); p.quiet(", ya   "); p.strong("X"); let gaps = p.line.map { "\($0.text)[\(Int($0.gap.rounded()))]" }.joined(); cek("jarak kata", p.line[1].gap > 3 && p.line[3].gap == 0 && p.line[5].gap > p.line[1].gap * 2.5, gaps)
  cek("kesehatan baterai", BatteryHealth(["DesignCapacity": 4563, "NominalChargeCapacity": 3000, "CycleCount": 900]).map { !$0.isHealthy && abs($0.capacity! - 0.657) < 0.001 } ?? false)
  let sel = BatteryHealth.read(); cek("baterai Mac ini: tidak ada, atau angkanya masuk akal", sel.map { ($0.capacity ?? 1) > 0.2 && ($0.capacity ?? 1) < 1.3 } ?? true, sel.map { "\($0.capacity ?? -1)" } ?? "tidak ada")
  HotKey.shared.use(.controlOptionCommand); cek("pintasan terdaftar", !HotKey.shared.isTaken); HotKey.shared.use(.off)
  Preferences.shared.language = .system
}
selesai()
