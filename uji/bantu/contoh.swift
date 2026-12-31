@testable import TirtaKit
import SwiftUI
let GB = 1_073_741_824.0
/// Data contoh; tidak ada satu pun yang diambil dari Mac ini.
func contohApps() -> [AppUsage] {
  [("Xcode", "/Applications/Xcode.app", 0.49, 3.4, 31e6, 62e6, 9), ("Safari", "/Applications/Safari.app", 0.05, 1.9, 0, 0, 36), ("Music", "/System/Applications/Music.app", 0.012, 0.6, 0, 0, 2), ("Photos", "/System/Applications/Photos.app", 0.004, 1.1, 0, 0, 4), ("Mail", "/System/Applications/Mail.app", 0.003, 0.4, 0, 0, 3), ("Notes", "/System/Applications/Notes.app", 0.002, 0.3, 0, 0, 1), ("kernel_task", "", 0.02, 0.2, 0, 0, 1)]
    .map { AppUsage(id: $0.0 == "kernel_task" ? $0.0 : $0.1, name: $0.0, path: $0.1.isEmpty ? nil : $0.1, cpu: $0.2, memory: UInt64($0.3 * GB), disk: .init(incoming: $0.4, outgoing: $0.5), processes: $0.6) }
}
func contohFrame(battery: Bool = true, busy: Bool = true) -> Frame {
  var f = Frame()
  for k in 0..<90 {
    let w = busy ? min(0.35 + 0.3 * abs(sin(Double(k) / 9)) + Double(k) / 700, 0.95) : 0.08 + 0.04 * abs(sin(Double(k) / 7))
    let s = Snapshot(cpu: CPUUsage(total: w, threads: (0..<10).map { min(max(w + 0.25 * sin(Double($0) * 1.7 + Double(k) / 5), 0.03), 1) }, fastCount: nil),
      memory: .init(app: UInt64(8.6 * GB), wired: UInt64(2.1 * GB), compressed: UInt64(1.2 * GB), cached: UInt64(3 * GB), swapUsed: UInt64(1.4 * GB), total: UInt64(16 * GB), pressure: .normal, swapping: .init()),
      gpu: 0.31, network: .init(incoming: 2.2e6 + 1.8e6 * sin(Double(k) / 8), outgoing: 5e5 + 3e5 * cos(Double(k) / 6)), disk: .init(incoming: 3.1e7 * abs(sin(Double(k) / 11)), outgoing: 6.2e7 * abs(cos(Double(k) / 13))),
      storage: .init(total: 512_000_000_000, free: 236_000_000_000), thermal: .init(celsius: busy ? 78 : 49, fans: [.init(speed: busy ? 3120 : 1200, maximum: 6000)], isThrottling: false),
      power: .init(battery: battery ? .init(level: 0.64, isCharging: false, isPlugged: false, minutesLeft: 215) : nil, watts: 31, isWhole: true))
    f.append(s)
  }
  f.list.apps = contohApps(); f.steadyCPU = f.now.cpu.total; f.list.own = (0.012, 62 * 1_048_576)
  return f
}
@MainActor func pasangContoh(_ m: SystemMonitor, battery: Bool = true, busy: Bool = true) { m.loop?.cancel(); m.buffer = contohFrame(battery: battery, busy: busy); m.frame = m.buffer.matched; m.verdict = Verdict(m.buffer) }

/// Dua minggu contoh; `days` = berapa hari yang sudah tercatat.
func contohMinggu(_ days: Int) -> WeekBook {
  let cal = Calendar.current, zero = cal.startOfDay(for: .now); var b = WeekBook()
  func a(_ n: String, _ c: Double, _ m: Double) -> AppUsage { AppUsage(id: "/Applications/\(n).app", name: n, path: "/Applications/\(n).app", cpu: c, memory: UInt64(m * GB), processes: 1) }
  let plan: [[(Double, Double, String)]] = [[(9, 40, "Xcode"), (10, 35, "Xcode"), (14, 30, "Docker")], [(20, 25, "Safari")], [(13, 45, "Xcode"), (14, 50, "Xcode"), (15, 30, "Docker"), (21, 20, "Safari")], [(10, 35, "Safari")],
    [(9, 45, "Xcode"), (10, 55, "Xcode"), (11, 40, "Docker"), (14, 50, "Xcode"), (15, 35, "Docker"), (16, 30, "Safari")], [(9, 50, "Xcode"), (10, 60, "Xcode"), (11, 55, "Xcode"), (13, 40, "Docker"), (14, 60, "Xcode"), (15, 55, "Docker"), (16, 45, "Xcode"), (20, 25, "Safari")], [(0, 1, "Xcode")]]
  for back in stride(from: days - 1, through: 0, by: -1) {
    let day = cal.date(byAdding: .day, value: -back, to: zero)!, p = plan[6 - back % 7], f = back >= 7 ? 0.8 : 1.0
    func put(_ at: Double, _ load: Double, _ apps: [AppUsage], pressure: Int = 0, hot: Double? = nil) { let t = day.timeIntervalSince1970 + at; guard t < Date().timeIntervalSince1970 else { return }; var x = Moment(t: t); x.cpu = load; x.threads = [load]; x.pressure = pressure; x.throttled = hot != nil; x.heat = hot; b.add(x, apps: apps) }
    put(10, 0.05, [a("Safari", 0.01, 2)])
    for (h, m, n) in p { for k in 1...Int(m * 6 * f) { put(h * 3600 + Double(k) * 10, 0.8, [a(n, 0.6, 4)], pressure: back == 1 && h == 11 && k > 120 && k < 160 ? 2 : 0, hot: (back == 1 && h == 14 && k > 200 && k < 240) || (back == 2 && h == 15 && k < 40) ? 94 : nil) } }
    if back == 0 { for k in 1...280 { put(9 * 3600 + Double(k) * 10, 0.7, [a(k > 90 ? "Xcode" : "Docker", 0.5, 4)]) } }
  }
  return b
}
/// Riwayat 24 jam contoh dengan beberapa puncak dan satu celah.
func contohRiwayat() async {
  let store = HistoryStore.shared, end = Date().timeIntervalSince1970
  for k in stride(from: 0, to: 8640, by: 1) where !(k > 3300 && k < 4700) {
    let t = end - Double(8640 - k) * 10, hour = Double(k) / 360, peak = [(3.2, 0.7, 0.5), (6.1, 0.3, 0.45), (8.6, 1.2, 0.55), (17.2, 0.9, 0.6), (18.9, 0.4, 0.5), (20.6, 0.5, 0.6)].reduce(0.0) { max($0, abs(hour - $1.0) < $1.1 ? $1.2 : 0) }
    let w = 0.05 + 0.03 * sin(Double(k) / 40) + peak; var x = Moment(t: t); x.cpu = w; x.threads = (0..<10).map { min(max(w + 0.2 * sin(Double($0) * 1.7 + Double(k) / 9), 0.02), 1) }
    x.memory = [8.6, 2.1, 1.2, 3, 1.4, 16].map { UInt64($0 * GB) }; x.gpu = 0.1 + w * 0.3; x.flow = [2.2e6 + 1.8e6 * sin(Double(k) / 30), 5e5, 3e7 * w, 5e7 * w]; x.storage = [512_000_000_000, 236_000_000_000]; x.heat = 46 + w * 48; x.fans = [1200 + 3000 * w, 6000]; x.watts = 9 + 40 * w; x.whole = true; x.battery = [0.92, 0, 1, -1]
    await store.add(x, apps: contohApps().map { var a = $0; a.cpu *= w / 0.6; return a })
  }
  await store.flush()
}
