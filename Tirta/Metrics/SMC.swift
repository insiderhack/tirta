import Foundation
import IOKit

/// Sambungan baca ke AppleSMC. Pesannya 80 byte; letak isinya mengikuti struktur driver.
final class SMC {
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
