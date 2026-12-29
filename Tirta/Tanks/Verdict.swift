import Foundation

/// Menyimpulkan kondisi Mac dalam satu kalimat, dari yang paling mendesak.
struct Verdict {
    var title: String
    var symbol: String
    /// Aplikasi yang disorot secara otomatis.
    var suspect: AppUsage?
    var suspectLabel = "Paling aktif"

    init(_ frame: Frame) {
        let now = frame.now
        let busiest = frame.list.apps.max { $0.trend < $1.trend }
        let largest = frame.list.apps.max { $0.memory < $1.memory }
        suspect = busiest

        guard frame.isReady else {
            (title, symbol, suspect) = ("Mengukur Mac Anda", "hourglass", nil)
            return
        }
        // Hanya menyebut nama bila satu aplikasi memang memakai porsi besar.
        let cause = busiest.flatMap { $0.trend > frame.recentCPU * 0.35 ? ", terutama karena \($0.name)" : nil } ?? ""

        if now.memory.pressure != .normal {
            title = "Memori hampir habis" + (largest.map { ", terbesar dipakai \($0.name)" } ?? "")
            symbol = "exclamationmark.triangle.fill"
            (suspect, suspectLabel) = (largest, "Pemakai memori terbesar")
        } else if now.thermal.isThrottling {
            (title, symbol) = ("Mac Anda kepanasan" + cause, "thermometer.high")
        } else if let battery = now.power.battery, !battery.isPlugged, battery.level <= 0.1 {
            (title, symbol) = ("Baterai tinggal \(Format.percent(battery.level)), segera isi daya", "battery.25percent")
        } else if frame.recentCPU > 0.8 {
            (title, symbol) = ("CPU hampir penuh" + cause, "exclamationmark.triangle.fill")
        } else if now.storage.total > 0, now.storage.fraction > 0.9 {
            title = "Penyimpanan hampir penuh, sisa \(Format.storage(now.storage.free))"
            symbol = "exclamationmark.triangle.fill"
        } else if frame.recentCPU > 0.35 {
            (title, symbol) = ("Mac Anda sedang sibuk" + cause, "flame.fill")
        } else {
            (title, symbol) = ("Mac Anda santai", "checkmark.circle.fill")
        }
    }
}
