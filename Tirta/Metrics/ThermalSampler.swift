import CoreFoundation
import Darwin
import Foundation
import IOKit

/// Suhu chip dan putaran kipas. Hanya membaca; tidak pernah mengatur kipas.
/// Mac Intel menyimpan keduanya di SMC. Di Apple Silicon suhu dibaca dari sensor chip, kipas tetap dari SMC.
struct ThermalSampler {
    private let smc = SMC()
    private let chip = ChipSensors()
    private let temperatureKeys: [String]
    private let fanCount: Int

    init() {
        // Inti dan paket CPU Intel. Kunci yang tidak ada di Mac ini disaring sekali di awal.
        let cores = "0123456789".map { "TC\($0)C" } + "0123456789".map { "TC\($0)c" }
        temperatureKeys = (["TC0D", "TC0E", "TC0F", "TCXC", "TC0P"] + cores).filter { [smc] in smc?.value($0) != nil }
        fanCount = min(Int(smc?.value("FNum") ?? 0), 8)
    }

    func sample() -> ThermalState {
        let candidates = chip?.temperatures() ?? temperatureKeys.compactMap { smc?.value($0) }
        let fans = (0..<fanCount).compactMap { index -> ThermalState.Fan? in
            guard let speed = smc?.value("F\(index)Ac"), (0..<20_000).contains(speed) else { return nil }
            return .init(speed: speed, maximum: smc?.value("F\(index)Mx") ?? 0)
        }
        let pressure = ProcessInfo.processInfo.thermalState
        return ThermalState(celsius: candidates.filter { (5..<130).contains($0) }.max(), fans: fans,
                            isThrottling: pressure == .serious || pressure == .critical)
    }
}

/// Sambungan baca ke AppleSMC. Pesannya 80 byte; letak isinya mengikuti struktur driver.
private final class SMC {
    private enum Offset { static let key = 0, size = 28, type = 32, result = 40, command = 42, data = 48 }
    private enum Command { static let read: UInt8 = 5, info: UInt8 = 9 }
    private var connection: io_connect_t = 0
    /// Ukuran dan jenis setiap kunci tidak berubah, jadi cukup ditanyakan sekali.
    private var known: [String: (size: UInt32, type: String)] = [:]

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }
    deinit { IOServiceClose(connection) }

    func value(_ key: String) -> Double? {
        var message = [UInt8](repeating: 0, count: 80)
        put(key.utf8.reduce(0) { $0 << 8 | UInt32($1) }, at: Offset.key, in: &message)
        if known[key] == nil {
            message[Offset.command] = Command.info
            guard let reply = send(message) else { return nil }
            let code = number(at: Offset.type, in: reply)
            let type = String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
            known[key] = (number(at: Offset.size, in: reply), type)
        }
        guard let (size, type) = known[key], (1...32).contains(size) else { return nil }
        put(size, at: Offset.size, in: &message)
        message[Offset.command] = Command.read
        guard let reply = send(message) else { return nil }
        return Self.decode(Array(reply[Offset.data..<Offset.data + Int(size)]), type)
    }

    private static func decode(_ bytes: [UInt8], _ type: String) -> Double? {
        switch (type, bytes.count) {
        case ("ui8 ", 1): return Double(bytes[0])
        case ("flt ", 4): return Double(bytes.withUnsafeBytes { $0.loadUnaligned(as: Float.self) })
        case (_, 2) where type.hasPrefix("sp") || type.hasPrefix("fp"):
            // Bilangan titik tetap: angka terakhir namanya adalah jumlah bit pecahan.
            guard let fraction = type.last?.hexDigitValue else { return nil }
            let raw = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
            return (type.hasPrefix("sp") ? Double(Int16(bitPattern: raw)) : Double(raw)) / Double(1 << fraction)
        default: return nil
        }
    }

    private func send(_ message: [UInt8]) -> [UInt8]? {
        var reply = [UInt8](repeating: 0, count: 80), length = reply.count
        let status = IOConnectCallStructMethod(connection, 2, message, message.count, &reply, &length)
        return status == KERN_SUCCESS && reply[Offset.result] == 0 ? reply : nil
    }
    private func put(_ value: UInt32, at offset: Int, in message: inout [UInt8]) {
        message.withUnsafeMutableBytes { $0.storeBytes(of: value, toByteOffset: offset, as: UInt32.self) }
    }
    private func number(at offset: Int, in message: [UInt8]) -> UInt32 {
        message.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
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
