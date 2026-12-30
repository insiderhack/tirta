import Foundation
import IOKit

/// Apple Silicon punya core cepat dan core hemat. macOS menaruh kerja latar di core hemat, jadi core hemat yang penuh
/// tidak membuat Mac terasa lambat. Di Intel semua core sama.
struct CoreKinds {
    /// Nomor thread dengan core cepat lebih dulu, supaya kedua jenis berkelompok.
    let order: [Int]
    let fast: Int

    /// `kinds` = jenis tiap nomor CPU: "P" cepat, "E" hemat. nil kalau tidak lengkap atau hanya ada satu jenis.
    init?(_ kinds: [Int: Character]) {
        let count = kinds.count
        guard count > 1, (0..<count).allSatisfy({ kinds[$0] != nil }) else { return nil }
        let slow = (0..<count).filter { kinds[$0] == "E" }, quick = (0..<count).filter { kinds[$0] != "E" }
        guard !slow.isEmpty, !quick.isEmpty else { return nil }
        (order, fast) = (quick + slow, quick.count)
    }

    static func read() -> CoreKinds? {
        #if arch(arm64)
        let root = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/cpus")
        guard root != 0 else { return nil }
        defer { IOObjectRelease(root) }
        var children: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(root, "IODeviceTree", &children) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(children) }
        var kinds: [Int: Character] = [:]
        while case let cpu = IOIteratorNext(children), cpu != 0 {
            defer { IOObjectRelease(cpu) }
            func data(_ key: String) -> Data? {
                IORegistryEntryCreateCFProperty(cpu, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data
            }
            guard let kind = data("cluster-type")?.first, let number = data("logical-cpu-id") ?? data("cpu-id") ?? data("reg") else { return nil }
            kinds[number.prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }] = Character(UnicodeScalar(kind))
        }
        return CoreKinds(kinds)
        #else
        return nil
        #endif
    }
}
