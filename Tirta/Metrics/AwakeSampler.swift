import Foundation
import IOKit.pwr_mgt

/// Aplikasi yang meminta macOS supaya Mac atau layarnya tidak tidur, misalnya saat memutar video.
struct AwakeKeeper: Identifiable, Sendable {
    /// Lokasi aplikasinya.
    var id: String
    var name: String
    var since: Date
    /// Layarnya juga ikut ditahan menyala.
    var holdsDisplay: Bool
}

enum AwakeSampler {
    private static let display: Set<String> = ["NoDisplaySleepAssertion", "PreventUserIdleDisplaySleep"]
    private static let system: Set<String> = ["NoIdleSleepAssertion", "PreventUserIdleSystemSleep", "PreventSystemSleep"]

    static func sample() -> [AwakeKeeper] {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let all = result?.takeRetainedValue() as? [Int: [[String: Any]]] else { return [] }
        return keepers(all) { ProcessSampler.app(of: $0) }
    }

    static func keepers(_ all: [Int: [[String: Any]]], app: (Int32) -> (path: String, name: String)?) -> [AwakeKeeper] {
        var found: [String: AwakeKeeper] = [:]
        for (pid, assertions) in all where pid != Int(getpid()) {
            for assertion in assertions {
                guard let kind = assertion["AssertType"] as? String, display.contains(kind) || system.contains(kind),
                      (assertion["AssertLevel"] as? Int ?? 255) > 0 else { continue }
                // Layanan macOS (misalnya pemutar suara) sering bertindak atas nama aplikasi lain.
                let real = assertion["AssertionOnBehalfOfPID"] as? Int ?? pid
                // Layanan macOS sendiri datang dan pergi terus; yang berguna untuk pengguna hanya aplikasi.
                // Nomor prosesnya ditulis oleh program lain, jadi bisa berisi apa saja.
                guard let app = Int32(exactly: real).flatMap(app), !app.path.hasPrefix("/System/Library/") else { continue }
                let since = assertion["AssertStartWhen"] as? Date ?? .now
                var keeper = found[app.path] ?? AwakeKeeper(id: app.path, name: app.name, since: since, holdsDisplay: false)
                keeper.since = min(keeper.since, since)
                keeper.holdsDisplay = keeper.holdsDisplay || display.contains(kind)
                found[app.path] = keeper
            }
        }
        return found.values.sorted { $0.since < $1.since }
    }
}
