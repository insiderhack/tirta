import CoreFoundation
import Darwin
import Foundation
import IOKit

/// Suhu chip dan putaran kipas. Hanya membaca; tidak pernah mengatur kipas.
/// Mac Intel menyimpan keduanya di SMC. Di Apple Silicon suhu dibaca dari sensor chip, kipas tetap dari SMC.
struct ThermalSampler {
    private let smc = SMC()
    private let chip = ChipSensors()
    private var chipHeat = Paced<[Double]>()
    /// Chip Apple Silicon punya puluhan sensor, dan masing-masing ditanyakan sendiri ke macOS.
    private static let chipPace = Duration.seconds(4)
    private let temperatureKeys: [String]
    private let fanCount: Int

    init() {
        // Inti dan paket CPU Intel. Kunci yang tidak ada di Mac ini disaring sekali di awal.
        let cores = "0123456789".map { "TC\($0)C" } + "0123456789".map { "TC\($0)c" }
        temperatureKeys = (["TC0D", "TC0E", "TC0F", "TCXC", "TC0P"] + cores).filter { [smc] in smc?.value($0) != nil }
        fanCount = min(Int(smc?.value("FNum") ?? 0), 8)
    }

    /// `isPrecise` = suhu chipnya dibaca sekarang juga, untuk rekaman yang mencatat puncaknya.
    mutating func sample(isPrecise: Bool) -> ThermalState {
        let candidates: [Double]
        if let chip {
            candidates = chipHeat.value(every: isPrecise ? .zero : Self.chipPace, isGood: { !$0.isEmpty }) { chip.temperatures() }
        } else {
            candidates = temperatureKeys.compactMap { smc?.value($0) }
        }
        let fans = (0..<fanCount).compactMap { index -> ThermalState.Fan? in
            guard let speed = smc?.value("F\(index)Ac"), (0..<20_000).contains(speed) else { return nil }
            return .init(speed: speed, maximum: smc?.value("F\(index)Mx") ?? 0)
        }
        let pressure = ProcessInfo.processInfo.thermalState
        return ThermalState(celsius: candidates.filter { (5..<130).contains($0) }.max(), fans: fans,
                            isThrottling: pressure == .serious || pressure == .critical)
    }
}

/// Sensor suhu di dalam chip Apple Silicon. Fungsinya tidak didokumentasikan Apple, jadi dicari saat app berjalan:
/// kalau suatu saat hilang, suhu cukup tidak tampil dan app tetap jalan.
private final class ChipSensors {
    private typealias Create = @convention(c) (CFAllocator?) -> UnsafeMutableRawPointer?
    private typealias Match = @convention(c) (UnsafeMutableRawPointer, CFDictionary) -> Int32
    private typealias Services = @convention(c) (UnsafeMutableRawPointer) -> Unmanaged<CFArray>?
    private typealias Property = @convention(c) (UnsafeRawPointer, CFString) -> Unmanaged<CFTypeRef>?
    private typealias Event = @convention(c) (UnsafeRawPointer, Int64, Int32, Int64) -> UnsafeRawPointer?
    private typealias Value = @convention(c) (UnsafeRawPointer, Int32) -> Double

    private let client: UnsafeMutableRawPointer
    private let services: CFArray
    private let sensors: [UnsafeRawPointer]
    private let event: Event
    private let value: Value

    init?() {
        #if arch(arm64)
        guard let library = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW) else { return nil }
        func find<T>(_ name: String, _: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: T.self) } }
        guard let create = find("IOHIDEventSystemClientCreate", Create.self),
              let match = find("IOHIDEventSystemClientSetMatching", Match.self),
              let list = find("IOHIDEventSystemClientCopyServices", Services.self),
              let property = find("IOHIDServiceClientCopyProperty", Property.self),
              let event = find("IOHIDServiceClientCopyEvent", Event.self),
              let value = find("IOHIDEventGetFloatValue", Value.self),
              let client = create(kCFAllocatorDefault) else { return nil }
        // Halaman dan jenis sensor suhu milik Apple.
        _ = match(client, ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5] as CFDictionary)
        guard let services = list(client)?.takeRetainedValue() else { return nil }
        // "tdie" adalah suhu di dalam chip; sensor baterai dan penyimpanan dilewati.
        let sensors = (0..<CFArrayGetCount(services)).compactMap { CFArrayGetValueAtIndex(services, $0) }.filter {
            (property($0, "Product" as CFString)?.takeRetainedValue() as? String)?.contains("tdie") == true
        }
        guard !sensors.isEmpty else { return nil }
        (self.client, self.services, self.sensors, self.event, self.value) = (client, services, sensors, event, value)
        #else
        return nil
        #endif
    }

    func temperatures() -> [Double] {
        let kind: Int64 = 15
        return sensors.compactMap { sensor in
            guard let reading = event(sensor, kind, 0, 0) else { return nil }
            defer { Unmanaged<AnyObject>.fromOpaque(reading).release() }
            return value(reading, Int32(kind << 16))
        }
    }
}
