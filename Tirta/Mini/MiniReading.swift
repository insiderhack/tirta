import Foundation

/// Isi jendela mini, sudah dalam bentuk yang akan tampil.
struct MiniReading: Equatable {
    struct Gauge: Equatable {
        /// Tinggi air 0...1; `hot` = bagian dari `level` yang dipakai aplikasi teratas.
        var level = 0.0, hot = 0.0
        var text = "0%"
    }
    /// Yang dipilih pengguna dan dilaporkan Mac ini.
    var items: [Preferences.MiniItem] = [.cpu]
    var gauges: [Preferences.MiniItem: Gauge] = [:]
    var heat = "–", power = "–"
    var isHot = false
    var network = Throughput()
    /// CPU butuh dua pembacaan sebelum angkanya berarti.
    var isReady = false

    init() {}
    init(_ frame: Frame, items: [Preferences.MiniItem]) {
        (self.items, isReady) = (items, frame.isReady)
        // Dibulatkan ke persen, jadi teksnya tidak digambar ulang untuk perubahan yang tidak terlihat.
        func gauge(_ value: Double, hot: Double = 0) -> Gauge {
            func short(_ value: Double) -> Double { (min(max(value, 0), 1) * 100).rounded() / 100 }
            return Gauge(level: short(value), hot: min(short(hot), short(value)), text: Format.percent(short(value)))
        }
        let now = frame.now, apps = frame.list.apps
        if items.contains(.cpu) { gauges[.cpu] = gauge(now.cpu.total, hot: apps.map(\.cpu).max() ?? 0) }
        if items.contains(.gpu) { gauges[.gpu] = gauge(now.gpu ?? 0) }
        if items.contains(.memory) {
            gauges[.memory] = gauge(now.memory.fraction, hot: Double(apps.map(\.memory).max() ?? 0) / Double(max(now.memory.total, 1)))
        }
        if items.contains(.network) { network = now.network }
        if items.contains(.heat), let celsius = now.thermal.celsius { heat = "\(Int(celsius.rounded()))°" }
        if items.contains(.power), let watts = now.power.watts { power = Format.watts(watts) }
        // Chipnya ikut jingga saat kepanasan, walau suhunya tidak ditampilkan.
        isHot = now.thermal.isHot
    }

    /// Kalimat untuk pembaca layar.
    var summary: String {
        items.map { item in
            switch item {
            case .cpu, .gpu, .memory: "\(item.name) \(gauges[item]?.text ?? "")"
            case .network: say("unduh \(Format.rate(network.incoming)), unggah \(Format.rate(network.outgoing))", "download \(Format.rate(network.incoming)), upload \(Format.rate(network.outgoing))")
            case .heat: "\(item.name) \(heat)"
            case .power: "\(item.name) \(power)"
            }
        }.joined(separator: ", ")
    }
}
