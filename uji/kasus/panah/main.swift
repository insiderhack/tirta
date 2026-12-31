@testable import TirtaKit
import AppKit
/// Tombol panah dan Esc di setiap halaman, pengawas memori, dan membaca berkas riwayat yang cacat.
mulai()
let root = FileManager.default.temporaryDirectory.appending(path: "langkah-\(UUID())", directoryHint: .isDirectory)
Task { @MainActor in
  // Kenaikan memori buatan: satu aplikasi naik 6 jam, dengan celah satu jam.
  let now = (Date().timeIntervalSince1970).rounded(), store = HistoryStore(root)
  var moments: [Moment] = [], names = [HistoryStore.Name(id: "bocor", name: "Bocor", path: "/b"), .init(id: "tenang", name: "Tenang", path: "/t")]
  for k in 0..<8000 {
    let t = now - 86000 + Double(k) * 10 + (k > 5000 ? 3600 : 0); if t > now { break }
    var m = Moment(t: t); m.cpu = 0.1; m.memory = [1, 1, 1, 1, 0, 1 << 34]; m.flow = [0, 0, 0, 0]; m.storage = [100, 50]
    let up = k > 2000 && k < 4400 ? UInt64(k - 2000) * 2_000_000 : 0
    m.apps = [.init(i: 0, c: 0.05, m: 1_000_000_000 + up, p: 1), .init(i: 1, c: 0.01, m: 500_000_000, p: 1)]; moments.append(m)
  }
  let a = HistoryStore.Archive(moments: moments, names: names), log = RiseLog(a)
  // Cara lama: tiga jam sebelum setiap catatan dihitung ulang.
  func old(_ i: Int) -> MemoryRise? { var w = MemoryWatch(), p = i; while p > 0, moments[i].t - moments[p - 1].t < MemoryWatch.span { p -= 1 }; for m in moments[p...i] { w.add(m, names) }; return w.rise }
  var same = 0, seen = 0, late = 0, tries = 0
  for i in stride(from: 0, to: moments.count, by: 30) { let x = old(i), y = log.rise(i, a); tries += 1; if x?.id == y?.id { same += 1 }; if x != nil { seen += 1; if let x, let y, abs(Double(x.bytes) - Double(y.bytes)) > 1 { late += 1 } } }
  cek("kenaikan sama dengan cara lama", same == tries && late == 0, "\(same)/\(tries), naik \(seen), beda besar \(late)")
  var mid = 0, n = 0; for i in stride(from: 17, to: moments.count, by: 41) { n += 1; if old(i)?.id == log.rise(i, a)?.id { mid += 1 } }
  cek("di antara pemeriksaan hampir selalu sama", Double(mid) / Double(n) > 0.98, "\(mid)/\(n)")
  cek("setelah celah tidak menyebut kenaikan lama", log.rise(5001, a) == nil)
  cek("momen kenaikan ada", Episode.find(a, log).contains { $0.kind == .rise })
  names = []
  // Berkas: nomor sama diperkenalkan ulang, baris rusak, berkas masa depan.
  let h = Int(now / 3600); try! FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
  func m(_ t: Double, _ i: Int) -> String { "{\"t\":\(t),\"c\":0.1,\"n\":[],\"m\":[1,1,1,1,0,9],\"p\":0,\"f\":[0,0,0,0],\"s\":[9,1],\"x\":false,\"k\":[],\"l\":false,\"a\":[{\"i\":\(i),\"c\":0.1,\"m\":5,\"p\":1}]}" }
  func e(_ i: Int, _ s: String) -> String { "{\"name\":{\"id\":\"\(s)\",\"name\":\"\(s)\"},\"i\":\(i)}" }
  let p = Double(h - 1) * 3600
  try! ["", e(0, "a"), m(p + 10, 0), "{\"t\":12,\"c\"", e(0, "b"), m(p + 20, 0), "{\"i\":5,\"na", m(p + 30, 5), m(p + 5, 0)].joined(separator: "\n").write(to: root.appending(path: "\(h - 1).jsonl"), atomically: true, encoding: .utf8)
  try! [e(3, "b"), m(p - 100, 3)].joined(separator: "\n").write(to: root.appending(path: "\(h - 2).jsonl"), atomically: true, encoding: .utf8)
  try! [e(0, "z"), m(Double(h + 3) * 3600 + 1, 0)].joined(separator: "\n").write(to: root.appending(path: "\(h + 3).jsonl"), atomically: true, encoding: .utf8)
  let r = await store.load(now: now)
  let who = r.moments.map { x in x.apps.map { r.names[$0.i].name }.joined() }
  cek("nomor, baris rusak, dan urutan", who == ["b", "b", "a", "b", ""], who); cek("nama tidak ganda", Set(r.names).count == r.names.count, r.names.count)
  let zero = await store.load(now: now, span: 0); cek("rentang nol", zero.moments.isEmpty)
  // Panah.
  let P = Preferences.shared; P.checksUpdates = false; P.language = .indonesian; P.keepsHistory = true; P.keepsWeek = true
  let s = SystemMonitor(); s.loop?.cancel(); try? await Task.sleep(for: .seconds(1))
  var f = Frame(); f.cpu = Array(repeating: 0.2, count: 90); f.load = f.cpu; f.samples = 100; s.frame = f
  cek("Sekarang: kiri dan kanan mati", s.walk == nil)
  s.step(.down); cek("turun ke CPU", s.chart?.channel == .cpu && s.held == 0)
  s.step(.left); s.step(.left); cek("dua data ke kiri", s.held == 2)
  s.frame.samples += 5; cek("hanyut bersama airnya", s.held == 7, s.held as Any)
  s.step(.right); cek("ke kanan", s.held == 6); s.step(.down); cek("turun ke jaringan di waktu yang sama", s.chart?.channel == .network && s.held == 6)
  s.step(.down); s.step(.down); cek("berhenti di disk", s.chart?.channel == .disk)
  s.frame.samples += 85; cek("hanyut habis", s.held == nil && s.walk == nil); s.step(.down); cek("mulai lagi dari CPU", s.chart?.channel == .cpu && s.held == 0)
  s.stepBack(); cek("Esc melepas", s.chart == nil && s.page == .now)
  let rp = Replay(store); rp.archive = a; s.replay = rp; try? await Task.sleep(for: .seconds(1)); rp.archive = a; rp.move(100000)
  let i0 = rp.index; cek("24 jam: panah menggeser waktu", s.walk == .time); s.step(.left); cek("mundur 5 menit", rp.index == i0 - 30, rp.index - i0)
  s.step(.down); cek("grafik masa lalu", s.walk == .chart && s.chart?.samples == nil); s.step(.left); rp.move(-60); cek("masa lalu diam di tempat", s.held == 1)
  s.stepBack(); cek("Esc pertama melepas grafik", s.page == .day && s.chart == nil); s.stepBack(); cek("Esc kedua ke Sekarang", s.page == .now)
  s.show(.week); cek("minggu: hari", s.walk == .day); s.step(.left); s.step(.down); cek("jam", s.walk == .hour && s.hour != nil, s.hour as Any); s.hour = 0; s.step(.left); cek("jam tidak lewat 0", s.hour == 0); s.hour = 23; s.step(.right); cek("jam tidak lewat 23", s.hour == 23)
  s.stepBack(); cek("Esc kembali ke hari", s.hour == nil && s.page == .week); s.stepBack(); cek("Esc ke Sekarang", s.page == .now)
  P.keepsWeek = false; s.show(.week); cek("minggu mati: panah mati", s.walk == nil); s.step(.down); s.step(.left)
  try? FileManager.default.removeItem(at: root); selesai()
}
RunLoop.main.run()
