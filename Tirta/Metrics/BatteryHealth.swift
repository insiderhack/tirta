import Foundation
import IOKit

/// Kesehatan baterai, dibaca hanya saat pengguna membukanya.
struct BatteryHealth: Equatable, Sendable {
    /// Kapasitas penuh sekarang dibanding saat baru, 0...1.
    var capacity: Double?
    var cycles: Int?
    var isFailing = false

    /// Batas yang juga dipakai Apple untuk menyarankan servis.
    var isHealthy: Bool { !isFailing && (capacity ?? 1) >= 0.8 }

    init?(_ values: [String: Any]) {
        func number(_ key: String) -> Double? { (values[key] as? NSNumber)?.doubleValue }
        guard number("DesignCapacity") != nil || number("CycleCount") != nil else { return nil }
        // Mac Apple Silicon melaporkan MaxCapacity dalam persen, Mac Intel dalam mAh.
        let raw = number("NominalChargeCapacity") ?? number("AppleRawMaxCapacity") ?? number("MaxCapacity").flatMap { $0 > 100 ? $0 : nil }
        if let raw, let design = number("DesignCapacity"), design > 0, raw > 0 { capacity = min(raw / design, 1) }
        cycles = number("CycleCount").map { Int($0) }
        isFailing = (number("PermanentFailureStatus") ?? 0) != 0
    }

    static func read() -> BatteryHealth? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var values: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &values, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return nil }
        return (values?.takeRetainedValue() as? [String: Any]).flatMap(BatteryHealth.init)
    }
}
