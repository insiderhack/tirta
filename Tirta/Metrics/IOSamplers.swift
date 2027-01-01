import Darwin
import Foundation
import IOKit

/// Membaca satu properti dictionary dari semua service IOKit pada kelas tertentu.
private func ioProperties(ofClass name: String, key: String) -> [[String: Any]] {
    var iterator: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(name), &iterator) == KERN_SUCCESS else { return [] }
    defer { IOObjectRelease(iterator) }

    var results: [[String: Any]] = []
    while case let service = IOIteratorNext(iterator), service != 0 {
        defer { IOObjectRelease(service) }
        if let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [String: Any] {
            results.append(value)
        }
    }
    return results
}

struct GPUSampler {
    /// Bila ada lebih dari satu GPU, ambil yang paling sibuk.
    func sample() -> Double? {
        ioProperties(ofClass: "IOAccelerator", key: "PerformanceStatistics")
            .compactMap { ($0["Device Utilization %"] as? NSNumber)?.doubleValue }
            .max()
            .map { min(max($0 / 100, 0), 1) }
    }
}

/// Mengubah counter yang terus naik menjadi laju per detik.
struct RateCounter {
    private var last: (incoming: UInt64, outgoing: UInt64, time: ContinuousClock.Instant)?

    mutating func rate(incoming: UInt64, outgoing: UInt64) -> Throughput {
        let now = ContinuousClock.now
        defer { last = (incoming, outgoing, now) }
        guard let last else { return Throughput() }
        let elapsed = (now - last.time) / .seconds(1)
        guard elapsed > 0 else { return Throughput() }
        // Counter bisa turun saat perangkat dicabut; anggap 0, bukan lonjakan.
        func speed(_ new: UInt64, _ old: UInt64) -> Double { new >= old ? Double(new - old) / elapsed : 0 }
        return Throughput(incoming: speed(incoming, last.incoming), outgoing: speed(outgoing, last.outgoing))
    }
}

struct DiskSampler {
    private var counter = RateCounter()

    mutating func sample() -> Throughput {
        var read: UInt64 = 0, written: UInt64 = 0
        for stats in ioProperties(ofClass: "IOBlockStorageDriver", key: "Statistics") {
            read += (stats["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
            written += (stats["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
        }
        return counter.rate(incoming: read, outgoing: written)
    }

    func storage() -> StorageUsage {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) else { return StorageUsage() }
        let important = values.volumeAvailableCapacityForImportantUsage ?? 0
        return StorageUsage(total: Int64(values.volumeTotalCapacity ?? 0),
                            free: important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0))
    }
}

struct NetworkSampler {
    private var counter = RateCounter()

    mutating func sample() -> Throughput {
        guard let reply = Self.reply() else { return Throughput() }
        let total = reply.withUnsafeBytes(Self.totals)
        return counter.rate(incoming: total.incoming, outgoing: total.outgoing)
    }

    /// Penghitung semua interface, langsung dari kernel.
    static func reply() -> [UInt8]? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var length = 0
        guard sysctl(&mib, 6, nil, &length, nil, 0) == 0 else { return nil }
        length += 4096 // Ruang cadangan bila ada interface baru di antara dua panggilan.
        var buffer = [UInt8](repeating: 0, count: length)
        guard sysctl(&mib, 6, &buffer, &length, nil, 0) == 0 else { return nil }
        buffer.removeLast(buffer.count - length)
        return buffer
    }

    /// Hanya menghitung interface fisik (en0, en1, ...) agar trafik VPN tidak terhitung dua kali.
    static func totals(in raw: UnsafeRawBufferPointer) -> (incoming: UInt64, outgoing: UInt64) {
        var received: UInt64 = 0, sent: UInt64 = 0, offset = 0
        while offset + MemoryLayout<if_msghdr>.size <= raw.count {
            let header = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
            guard header.ifm_msglen > 0 else { break }
            let end = min(offset + Int(header.ifm_msglen), raw.count)
            if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= end {
                let message = raw.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                if message.ifm_addrs & RTA_IFP != 0, isPhysical(raw[(offset + MemoryLayout<if_msghdr2>.size)..<end]) {
                    received += message.ifm_data.ifi_ibytes
                    sent += message.ifm_data.ifi_obytes
                }
            }
            offset += Int(header.ifm_msglen)
        }
        return (received, sent)
    }

    /// Namanya sudah ada di belakang setiap penghitung, dalam `sockaddr_dl`. Menanyakannya lagi lewat `if_indextoname`
    /// berarti membaca seluruh daftar interface sekali untuk setiap interface.
    private static func isPhysical(_ address: Slice<UnsafeRawBufferPointer>) -> Bool {
        let bytes = UnsafeRawBufferPointer(rebasing: address), name = 8
        guard bytes.count >= name, Int32(bytes[1]) == AF_LINK else { return false }
        let length = Int(bytes[5])
        return length >= 2 && name + length <= bytes.count && bytes[name] == UInt8(ascii: "e") && bytes[name + 1] == UInt8(ascii: "n")
    }
}
