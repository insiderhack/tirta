import AppKit
import UserNotifications

/// Notifikasi saat memori kritis, Mac kepanasan, atau satu aplikasi sibuk terlalu lama. Mati sampai dinyalakan di Pengaturan.
@MainActor
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    enum Kind: String, CaseIterable { case memory, heat }
    static let shared = Alerts()

    /// Memutuskan kapan perlu memberi tahu: keadaannya harus bertahan, dan tidak diulang terus.
    struct Gate {
        static let lasting = Duration.seconds(10), pause = Duration.seconds(1800)
        /// Diukur dengan jam yang tidak ikut berubah saat jam Mac dibetulkan.
        private var began: [Kind: ContinuousClock.Instant] = [:]
        private var told: [Kind: ContinuousClock.Instant] = [:]

        mutating func due(_ kind: Kind, _ isBad: Bool, _ now: ContinuousClock.Instant) -> Bool {
            guard isBad else { began[kind] = nil; return false }
            let start = began[kind] ?? now
            began[kind] = start
            guard now - start >= Self.lasting, told[kind].map({ now - $0 >= Self.pause }) ?? true else { return false }
            told[kind] = now
            return true
        }
    }
    private var gate = Gate()
    /// Kapan setiap aplikasi bandel terakhir diberitahukan; paling sering sekali sehari.
    private var told: [String: Int] = UserDefaults.standard.dictionary(forKey: "toldBusy") as? [String: Int] ?? [:]
    /// Membuka riwayat satu aplikasi di dashboard.
    var onHistory: ((AppUsage) -> Void)?

    /// Yang sudah ditegur hari ini tidak ditegur lagi.
    static func isDue(_ app: String, _ told: [String: Int], _ today: Int) -> Bool { told[app] != today }

    func busy(_ advice: Advice, _ now: Date = .now) {
        let today = DayRecord.key(now)
        guard Preferences.shared.notifiesBusy, Self.isDue(advice.app, told, today) else { return }
        told = told.filter { $0.value == today }
        told[advice.app] = today
        UserDefaults.standard.set(told, forKey: "toldBusy")
        let canClose = AppCloser.canClose(advice.path), id = "busy." + advice.app
        let content = UNMutableNotificationContent()
        content.title = say("\(advice.name) sibuk sudah \(Format.lasting(advice.seconds))", "\(advice.name) has been busy for \(Format.lasting(advice.seconds))")
        content.body = say("Memakai rata-rata \(Format.percent(advice.cpu)) CPU.", "It uses \(Format.percent(advice.cpu)) of the CPU on average.")
            + (canClose ? say(" Kalau tidak sedang dipakai, Anda bisa menutupnya.", " If you are not using it, you can quit it.") : "")
        content.categoryIdentifier = id
        content.userInfo = ["app": advice.app, "name": advice.name, "path": advice.path ?? ""]
        // Nama aplikasinya ada di tombol, jadi setiap aplikasi punya kategorinya sendiri.
        var actions = [UNNotificationAction(identifier: "history", title: say("Lihat riwayat", "See history"), options: .foreground)]
        if canClose { actions.append(UNNotificationAction(identifier: "close", title: say("Tutup \(advice.name)", "Quit \(advice.name)"), options: .foreground)) }
        let category = UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [])
        let center = UNUserNotificationCenter.current()
        Task {
            center.setNotificationCategories(await center.notificationCategories().union([category]))
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    func check(_ snapshot: Snapshot, _ apps: [AppUsage], _ now: ContinuousClock.Instant = .now) {
        guard Preferences.shared.notifies else { return }
        if gate.due(.memory, snapshot.memory.pressure == .critical, now) {
            let largest = apps.max { $0.memory < $1.memory }
            send(.memory, say("Memori Mac Anda hampir habis", "Your Mac is almost out of memory"),
                 largest.map { say("Terbesar dipakai \($0.name), \(Format.memory($0.memory)).", "\($0.name) uses the most, \(Format.memory($0.memory)).") } ?? "")
        }
        if gate.due(.heat, snapshot.thermal.isThrottling, now) {
            let busiest = apps.max { $0.cpu < $1.cpu }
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
        let info = response.notification.request.content.userInfo, action = response.actionIdentifier
        let app = (info["app"] as? String).map { AppUsage(id: $0, name: info["name"] as? String ?? "", path: (info["path"] as? String).flatMap { $0.isEmpty ? nil : $0 }) }
        await MainActor.run {
            // Menutup aplikasi tetap bertanya dulu, sama seperti dari dashboard.
            if action == "close", let app { AppCloser.confirm(app.name, app.path); return }
            guard action != UNNotificationDismissActionIdentifier else { return }
            Opener.shared.dashboard()
            if let app { onHistory?(app) }
        }
    }
}
