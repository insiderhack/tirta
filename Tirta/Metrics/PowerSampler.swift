import Foundation
import IOKit
import IOKit.ps

/// Baterai dan daya yang sedang dipakai. Mac tanpa baterai hanya melaporkan dayanya.
struct PowerSampler {
    private let smc = SMC()

    func sample() -> PowerUsage {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        let battery = sources.lazy.compactMap {
            IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
        }.compactMap(Self.battery).first

        var power = PowerUsage(battery: battery)
        // Daya seluruh Mac: dari SMC, atau dari arus baterai saat tidak dicolok.
        // Banyak Mac Intel hanya melaporkan daya chipnya.
        if let whole = reading("PSTR") ?? (battery?.isPlugged == false ? Self.batteryDrain() : nil) {
            (power.watts, power.isWhole) = (whole, true)
        } else {
            power.watts = ["PCPT", "PCPR", "PC0R"].lazy.compactMap(reading).first
        }
        return power
    }

    private func reading(_ key: String) -> Double? {
        smc?.value(key).flatMap { (0.05..<1000).contains($0) ? $0 : nil }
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
