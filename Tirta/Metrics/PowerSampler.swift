import Foundation
import IOKit
import IOKit.ps

/// Baterai dan daya yang sedang dipakai. Mac tanpa baterai hanya melaporkan dayanya.
struct PowerSampler {
    private let smc = SMC()
    private var steady = Steady()

    /// Sensor daya menghitung sejak terakhir dibaca, oleh aplikasi mana pun. Jadi angkanya bisa melonjak,
    /// atau 0 kalau baru saja dibaca aplikasi lain. Karena itu dirata-ratakan, dan pembacaan kosong yang sebentar dilewati.
    struct Steady {
        private var value: Double?, isWhole = false, misses = 0

        mutating func add(_ reading: Double?, isWhole: Bool) -> (watts: Double?, isWhole: Bool) {
            if let reading {
                // Daya chip dan daya seluruh Mac tidak boleh tercampur.
                let old = isWhole == self.isWhole ? value : nil
                (value, self.isWhole, misses) = (old.map { $0 + (reading - $0) * 0.3 } ?? reading, isWhole, 0)
            } else {
                misses += 1
                if misses > 5 { value = nil }
            }
            return (value, self.isWhole)
        }
    }

    mutating func sample() -> PowerUsage {
        let battery = Self.battery()
        var power = PowerUsage(battery: battery)
        // Daya seluruh Mac: dari SMC, atau dari arus baterai saat tidak dicolok.
        // Banyak Mac Intel hanya melaporkan daya chipnya.
        let whole = reading("PSTR") ?? (battery?.isPlugged == false ? Self.batteryDrain() : nil)
        let chip = whole == nil ? ["PCPT", "PCPR", "PC0R"].lazy.compactMap { [self] in reading($0) }.first : nil
        (power.watts, power.isWhole) = steady.add(whole ?? chip, isWhole: whole != nil)
        return power
    }

    private func reading(_ key: String) -> Double? {
        smc?.value(key).flatMap { (0.05..<1000).contains($0) ? $0 : nil }
    }

    /// macOS boleh tidak menjawab; itu sama dengan tidak ada baterai.
    private static func battery() -> PowerUsage.Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as [CFTypeRef]? else { return nil }
        return sources.lazy.compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }.compactMap(battery).first
    }

    static func battery(_ source: [String: Any]) -> PowerUsage.Battery? {
        guard source[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let current = source[kIOPSCurrentCapacityKey] as? Int,
              let most = source[kIOPSMaxCapacityKey] as? Int, most > 0 else { return nil }
        // -1 berarti macOS masih menghitung.
        let minutes = (source[kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
        let isPlugged = source[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        return .init(level: min(Double(current) / Double(most), 1), isCharging: source[kIOPSIsChargingKey] as? Bool ?? false,
                     isPlugged: isPlugged, minutesLeft: isPlugged ? nil : minutes)
    }

    /// Tegangan (mV) kali arus (mA). Arusnya negatif saat baterai dipakai.
    private static func batteryDrain() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        func number(_ key: String) -> Double? {
            (IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)
                .map { Double($0.int64Value) }
        }
        guard let voltage = number("Voltage"), let current = number("Amperage"), current < 0 else { return nil }
        let watts = -voltage * current / 1_000_000
        return (0.05..<1000).contains(watts) ? watts : nil
    }
}
