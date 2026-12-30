import AppKit
import UserNotifications

/// Notifikasi saat memori kritis atau Mac kepanasan. Mati sampai dinyalakan pengguna di Pengaturan.
@MainActor
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    enum Kind: String, CaseIterable { case memory, heat }
    static let shared = Alerts()

    /// Memutuskan kapan perlu memberi tahu: keadaannya harus bertahan, dan tidak diulang terus.
    struct Gate {
        static let lasting = 10.0, pause = 1800.0
        private var began: [Kind: Date] = [:]
        private var told: [Kind: Date] = [:]

        mutating func due(_ kind: Kind, _ isBad: Bool, _ now: Date) -> Bool {
            guard isBad else { began[kind] = nil; return false }
            let start = began[kind] ?? now
            began[kind] = start
            guard now.timeIntervalSince(start) >= Self.lasting, told[kind].map({ now.timeIntervalSince($0) >= Self.pause }) ?? true else { return false }
            told[kind] = now
            return true
        }
    }
    private var gate = Gate()

    func check(_ snapshot: Snapshot, _ apps: [AppUsage], _ now: Date = .now) {
        guard Preferences.shared.notifies else { return }
        if gate.due(.memory, snapshot.memory.pressure == .critical, now) {
            let largest = apps.max { $0.memory < $1.memory }
            send(.memory, say("Memori Mac Anda hampir habis", "Your Mac is almost out of memory"),
                 largest.map { say("Terbesar dipakai \($0.name), \(Format.memory($0.memory)).", "\($0.name) uses the most, \(Format.memory($0.memory)).") } ?? "")
        }
        if gate.due(.heat, snapshot.thermal.isThrottling, now) {
            let busiest = apps.max { $0.trend < $1.trend }
            send(.heat, say("Mac Anda kepanasan", "Your Mac is overheating"),
                 say("macOS memperlambat kerjanya supaya dingin.", "macOS is slowing it down to cool off.")
                    + (busiest.map { say(" Paling aktif: \($0.name).", " Most active: \($0.name).") } ?? ""))
        }
    }

    private func send(_ kind: Kind, _ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        (content.title, content.body) = (title, body)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: kind.rawValue, content: content, trigger: nil))
    }

    /// Dipanggil sekali saat app dibuka, supaya klik pada notifikasi sampai ke sini.
    func start() { UNUserNotificationCenter.current().delegate = self }

    /// Meminta izin macOS. Hasilnya false kalau ditolak.
    func allow() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) ?? false }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list] }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.identifier?.rawValue == "dashboard" }?.makeKeyAndOrderFront(nil)
        }
    }
}
