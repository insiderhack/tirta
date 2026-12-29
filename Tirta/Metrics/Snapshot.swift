import Foundation

/// Satu "foto" kondisi sistem pada satu waktu.
struct Snapshot: Sendable {
    var cpu = CPUUsage()
    var memory = MemoryUsage()
    /// 0...1, atau nil bila driver GPU tidak melaporkan pemakaian.
    var gpu: Double?
    var network = Throughput()
    var disk = Throughput()
    var storage = StorageUsage()
    var thermal = ThermalState()
    var power = PowerUsage()
    /// nil bila daftar proses tidak diambil (tidak ada jendela yang terlihat).
    var apps: AppList?
}

struct CPUUsage: Sendable {
    var total: Double = 0
    var threads: [Double] = []
}

struct MemoryUsage: Sendable {
    enum Pressure: Sendable { case normal, warning, critical }

    var app: UInt64 = 0
    var wired: UInt64 = 0
    var compressed: UInt64 = 0
    var cached: UInt64 = 0
    var swapUsed: UInt64 = 0
    var total: UInt64 = ProcessInfo.processInfo.physicalMemory
    var pressure: Pressure = .normal

    /// Swap dibanding memori fisik. Bukan persen dari total swap, karena macOS mengubah ukurannya sendiri.
    var swapFraction: Double { total > 0 ? Double(swapUsed) / Double(total) : 0 }
    var used: UInt64 { app + wired + compressed }
    var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

/// Laju dua arah dalam byte per detik (unduh/unggah atau baca/tulis).
struct Throughput: Sendable {
    var incoming: Double = 0
    var outgoing: Double = 0
}

struct ThermalState: Sendable {
    struct Fan: Sendable {
        /// Putaran per menit; `maximum` 0 bila tidak dilaporkan.
        var speed: Double, maximum: Double
    }
    /// Bagian chip yang paling panas, atau nil bila sensornya tidak terbaca.
    var celsius: Double?
    /// Kosong bila Mac tidak punya kipas atau tidak melaporkannya.
    var fans: [Fan] = []
    /// macOS sedang memperlambat kerja karena panas.
    var isThrottling = false

    var fastest: Fan? { fans.max { $0.speed < $1.speed } }
    var label: String {
        guard let celsius else { return "" }
        return isThrottling || celsius >= 90 ? "panas" : celsius >= 70 ? "hangat" : "normal"
    }
}

struct PowerUsage: Sendable {
    struct Battery: Sendable {
        /// 0...1.
        var level: Double
        var isCharging: Bool, isPlugged: Bool
        /// nil saat dicolok atau masih dihitung macOS.
        var minutesLeft: Int?

        var isLow: Bool { level <= 0.2 && !isPlugged }
        var label: String {
            if isCharging { return "mengisi" }
            if isPlugged { return level > 0.99 ? "penuh" : "dicolok" }
            guard let minutesLeft else { return "dipakai" }
            return minutesLeft >= 60 ? "\(minutesLeft / 60) jam lagi" : "\(minutesLeft) menit lagi"
        }
    }
    /// nil bila Mac ini tidak punya baterai.
    var battery: Battery?
    /// nil bila tidak dilaporkan.
    var watts: Double?
    /// Daya seluruh Mac; bila salah, hanya daya chipnya.
    var isWhole = false

    /// Papan yang tampil di dashboard.
    var plates: Int { (battery == nil ? 0 : 1) + (watts == nil ? 0 : 1) }
}

struct StorageUsage: Sendable {
    var total: Int64 = 0
    var free: Int64 = 0
    var fraction: Double { total > 0 ? Double(total - free) / Double(total) : 0 }
}

struct AppUsage: Identifiable, Sendable {
    var id: String
    var name: String
    /// Lokasi .app untuk mengambil ikon; nil untuk proses tanpa aplikasi.
    var path: String?
    /// Bagian dari seluruh CPU Mac, 0...1. Berbeda dari Activity Monitor yang menghitung per thread.
    var cpu: Double = 0
    /// CPU yang dirata-ratakan, dipakai untuk urutan supaya daftar tidak melompat-lompat.
    var trend: Double = 0
    var memory: UInt64 = 0
    /// Jumlah proses yang digabung di sini.
    var processes = 0
}

struct AppList: Sendable {
    var apps: [AppUsage] = []
    /// Beban Tirta sendiri.
    var own: (cpu: Double, memory: UInt64) = (0, 0)
}
