import CoreGraphics
import Foundation
/// GIF dengan palet bersama; piksel yang hampir sama dengan bingkai sebelumnya dibuat tembus pandang.
func tulisGIF(_ images: [CGImage], _ delay: Int, to url: URL) {
  let w = images[0].width, h = images[0].height
  func raw(_ i: CGImage) -> [UInt8] { var d = [UInt8](repeating: 255, count: w * h * 4); d.withUnsafeMutableBytes { let c = CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!; c.draw(i, in: CGRect(x: 0, y: 0, width: w, height: h)) }; return d }
  let data = images.map(raw)
  var hist = [Int](repeating: 0, count: 32768); for (k, d) in data.enumerated() where k % 4 == 0 { for p in stride(from: 0, to: d.count, by: 4) { hist[Int(d[p] >> 3) << 10 | Int(d[p + 1] >> 3) << 5 | Int(d[p + 2] >> 3)] += 1 } }
  struct Box { var c: [Int]; var n: Double }
  func ch(_ v: Int, _ a: Int) -> Int { v >> (10 - 5 * a) & 31 }
  let weight = hist.map { pow(Double($0), 0.6) }
  func box(_ c: [Int]) -> Box { Box(c: c, n: c.reduce(0) { $0 + weight[$1] }) }
  func spread(_ b: Box) -> (Int, Int) { var best = (0, -1); for a in 0..<3 { let v = b.c.map { ch($0, a) }, s = v.max()! - v.min()!; if s > best.1 { best = (a, s) } }; return best }
  var boxes = [box(hist.indices.filter { hist[$0] > 0 })]
  while boxes.count < 255 {
    guard let i = boxes.indices.filter({ boxes[$0].c.count > 1 }).max(by: { boxes[$0].n * Double(spread(boxes[$0]).1) < boxes[$1].n * Double(spread(boxes[$1]).1) }) else { break }
    let b = boxes[i], a = spread(b).0, s = b.c.sorted { ch($0, a) < ch($1, a) }; var run = 0.0, cut = 1; for (k, v) in s.enumerated() { run += weight[v]; if run >= b.n / 2 { cut = min(max(k, 1), s.count - 1); break } }
    boxes[i] = box(Array(s[..<cut])); boxes.append(box(Array(s[cut...])))
  }
  let pal = boxes.map { b in (0..<3).map { a in Int(b.c.reduce(0.0) { $0 + weight[$1] * (Double(ch($1, a)) * 8 + 4) } / b.n) } }
  var near = [Int16](repeating: -1, count: 1 << 18)
  func find(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> UInt8 { let k = Int(r >> 2) << 12 | Int(g >> 2) << 6 | Int(b >> 2); if near[k] >= 0 { return UInt8(near[k]) }; var best = 0, d = Int.max; for (i, p) in pal.enumerated() { let x = p[0] - Int(r), y = p[1] - Int(g), z = p[2] - Int(b), e = x * x * 2 + y * y * 4 + z * z * 3; if e < d { (best, d) = (i, e) } }; near[k] = Int16(best); return UInt8(best) }
  var out = Data("GIF89a".utf8); func u16(_ v: Int) { out.append(UInt8(v & 255)); out.append(UInt8(v >> 8)) }
  u16(w); u16(h); out.append(contentsOf: [0xF7, 0, 0]); for i in 0..<256 { out.append(contentsOf: (i < pal.count ? pal[i] : [0, 0, 0]).map(UInt8.init)) }
  out.append(contentsOf: [0x21, 0xFF, 11]); out.append(Data("NETSCAPE2.0".utf8)); out.append(contentsOf: [3, 1, 0, 0, 0])
  var shown = [UInt8](repeating: 0, count: w * h * 3)
  for (k, d) in data.enumerated() {
    var px = [UInt8](repeating: 255, count: w * h), x0 = w, y0 = h, x1 = -1, y1 = -1
    for y in 0..<h { for x in 0..<w { let i = y * w + x, p = i * 4, q = i * 3
      if k > 0, abs(Int(d[p]) - Int(shown[q])) + abs(Int(d[p + 1]) - Int(shown[q + 1])) + abs(Int(d[p + 2]) - Int(shown[q + 2])) < 11 { continue }
      px[i] = find(d[p], d[p + 1], d[p + 2]); (shown[q], shown[q + 1], shown[q + 2]) = (d[p], d[p + 1], d[p + 2]); x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
    if x1 < 0 { (x0, y0, x1, y1) = (0, 0, 0, 0) }
    out.append(contentsOf: [0x21, 0xF9, 4, 0x05]); u16(delay); out.append(contentsOf: [255, 0, 0x2C]); u16(x0); u16(y0); u16(x1 - x0 + 1); u16(y1 - y0 + 1); out.append(contentsOf: [0, 8])
    var body: [UInt8] = [], acc = 0, bits = 0; func put(_ c: Int, _ n: Int) { acc |= c << bits; bits += n; while bits >= 8 { body.append(UInt8(acc & 255)); acc >>= 8; bits -= 8 } }
    var dict: [Int: Int] = [:], next = 258, size = 9, cur = -1; put(256, 9)
    for y in y0...y1 { for x in x0...x1 { let c = Int(px[y * w + x]); if cur < 0 { cur = c; continue }; if let n = dict[cur << 8 | c] { cur = n; continue }; put(cur, size); if next < 4096 { dict[cur << 8 | c] = next; if next == 1 << size { size += 1 }; next += 1 } else { put(256, size); dict.removeAll(keepingCapacity: true); (next, size) = (258, 9) }; cur = c } }
    put(cur, size); put(257, size); if bits > 0 { body.append(UInt8(acc & 255)) }
    for s in stride(from: 0, to: body.count, by: 255) { let e = min(s + 255, body.count); out.append(UInt8(e - s)); out.append(contentsOf: body[s..<e]) }; out.append(0)
  }
  out.append(0x3B); try! out.write(to: url)
}
