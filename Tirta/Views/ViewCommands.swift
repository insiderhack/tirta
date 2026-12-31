import SwiftUI

/// Titik grafik yang keterangannya ditahan, dengan klik atau panah. Di halaman Sekarang titiknya ikut hanyut bersama airnya
/// sampai dibuang ke pusaran; saat putar ulang titiknya diam.
struct ChartPin: Equatable {
    var channel: FlowPanels.Channel.Kind
    /// Banyaknya data dari ujung kanan grafik.
    var back: Int
    /// `Frame.samples` saat ditahan; nil berarti ditahan di masa lalu.
    var samples: Int?

    /// Letaknya sekarang; nil bila sudah hanyut.
    func place(_ frame: Frame, isPast: Bool) -> Int? {
        guard (samples == nil) == isPast else { return nil }
        let place = back + (samples.map { frame.samples - $0 } ?? 0)
        return (0..<Frame.capacity).contains(place) ? place : nil
    }
}

/// Panah mengikuti arah airnya: ke bawah menuju hilir, yaitu grafik atau rincian per jam, dan ke atas kembali ke hulu.
/// Kiri dan kanan selalu bergeser dalam waktu.
extension SystemMonitor {
    enum Direction { case left, right, up, down }

    /// Yang sedang digeser oleh panah kiri dan kanan.
    enum Walk { case chart, time, day, hour }
    var walk: Walk? {
        if page == .week { return Preferences.shared.keepsWeek ? hour == nil ? .day : .hour : nil }
        return held != nil ? .chart : canReplay ? .time : nil
    }
    /// Letak keterangan grafik yang ditahan; nil bila tidak ada.
    var held: Int? { chart?.place(shown, isPast: isPast) }
    var canReplay: Bool { (replay?.moments.count ?? 0) > 1 }

    func step(_ direction: Direction) {
        switch direction {
        case .left, .right: slide(direction == .left ? -1 : 1)
        case .up, .down: page == .week ? turnHour(direction) : turnChart(direction)
        }
    }

    private func slide(_ way: Int) {
        switch walk {
        case .chart:
            guard let chart, let held else { return }
            pin(chart.channel, min(max(held - way, 0), max(shown.cpu.count - 1, 0)))
        // Tiga puluh catatan sama dengan lima menit.
        case .time: replay?.move(way * 30)
        case .day:
            let days = report.tanks.filter { $0.record != nil }.map(\.day)
            guard let index = days.firstIndex(of: report.chosen(weekday).day) else { return }
            weekday = days[min(max(index + way, 0), days.count - 1)]
        case .hour: hour = hour.map { min(max($0 + way, 0), 23) }
        case nil: break
        }
    }

    private func turnChart(_ direction: Direction) {
        let kinds = FlowPanels.Channel.Kind.allCases
        let now = held == nil ? nil : chart.flatMap { kinds.firstIndex(of: $0.channel) }, next = (now ?? -1) + (direction == .down ? 1 : -1)
        guard next < kinds.count else { return }
        guard next >= 0 else { chart = nil; return }
        pin(kinds[next], held ?? 0)
    }

    private func turnHour(_ direction: Direction) {
        guard direction == .down else { hour = nil; return }
        guard hour == nil, let busy = report.chosen(weekday).record?.busy else { return }
        // Langsung ke jam yang paling sibuk, karena itu yang biasanya dicari.
        hour = busy.indices.max { (busy[$0], $1) < (busy[$1], $0) }
    }

    /// Esc.
    func stepBack() {
        if held != nil { chart = nil } else if page == .week, hour != nil { hour = nil } else { show(.now) }
    }

    /// Menahan keterangan satu titik grafik; nil melepasnya.
    func pin(_ channel: FlowPanels.Channel.Kind, _ back: Int?) {
        chart = back.map { ChartPin(channel: channel, back: $0, samples: isPast ? nil : shown.samples) }
    }

    /// Yang sedang tampil di dashboard.
    private var isPast: Bool { replay?.moment != nil }
    private var shown: Frame { isPast ? replay?.frame ?? frame : frame }
    private var report: WeekReport { WeekReport(WeekLog.shared.book, isOff: !Preferences.shared.keepsWeek) }
}

/// Menu Tampilan: semua yang biasanya dilakukan dengan kursor, lengkap dengan tombolnya.
struct ViewCommands: Commands {
    var monitor: SystemMonitor

    var body: some Commands {
        let menu = ViewMenu(monitor: monitor, page: monitor.page, walk: monitor.walk, chart: monitor.held == nil ? nil : monitor.chart?.channel,
                            isPlaying: monitor.replay?.isPlaying == true)
        CommandGroup(before: .toolbar) { menu }
    }
}

private struct ViewMenu: View {
    var monitor: SystemMonitor
    var page: SystemMonitor.Page
    var walk: SystemMonitor.Walk?
    var chart: FlowPanels.Channel.Kind?
    var isPlaying: Bool

    var body: some View {
        open(.now, say("Sekarang", "Now"), "1")
        open(.day, say("24 jam", "24 Hours"), "2")
        open(.week, say("Minggu ini", "This Week"), "3")
        Divider()
        // Tombolnya ditulis di nama, bukan didaftarkan ke menu: spasi dan panah harus tetap berfungsi biasa di kolom isian.
        Button((isPlaying ? say("Berhenti", "Pause") : say("Putar", "Play")) + say(" (spasi)", " (Space)")) { monitor.replay?.toggle() }.disabled(page != .day || !monitor.canReplay)
        Button(name(isLeft: true) + " (←)") { monitor.step(.left) }.disabled(walk == nil)
        Button(name(isLeft: false) + " (→)") { monitor.step(.right) }.disabled(walk == nil)
        Button((page == .week ? say("Rincian per jam", "Hour by Hour") : say("Grafik berikutnya", "Next Chart")) + " (↓)") { monitor.step(.down) }
            .disabled(page == .week ? walk != .day : chart == .disk)
        Button((page == .week ? say("Kembali ke hari", "Back to Days") : say("Grafik sebelumnya", "Previous Chart")) + " (↑)") { monitor.step(.up) }
            .disabled(page == .week ? walk != .hour : chart == nil)
        Divider()
    }

    private func open(_ page: SystemMonitor.Page, _ name: String, _ key: KeyEquivalent) -> some View {
        Button(name) {
            Opener.shared.dashboard()
            monitor.show(page)
        }
        .keyboardShortcut(key)
    }

    private func name(isLeft: Bool) -> String {
        switch walk {
        case .time, nil: isLeft ? say("Mundur 5 menit", "Back 5 Minutes") : say("Maju 5 menit", "Forward 5 Minutes")
        case .chart: isLeft ? say("Data sebelumnya", "Earlier Reading") : say("Data berikutnya", "Later Reading")
        case .day: isLeft ? say("Hari sebelumnya", "Previous Day") : say("Hari berikutnya", "Next Day")
        case .hour: isLeft ? say("Jam sebelumnya", "Previous Hour") : say("Jam berikutnya", "Next Hour")
        }
    }
}

/// Spasi dan panah di dashboard. Hanya ketikan untuk jendela itu sendiri yang diterima; kolom isian di balon, lembar, dan jendela
/// lain tidak terpengaruh. Selama riwayat satu aplikasi terbuka, tombolnya milik grafik di sana.
@MainActor
final class DashboardKeys {
    static let shared = DashboardKeys()
    private var listener: Any?
    /// Riwayat satu aplikasi yang sedang terbuka.
    var detail: (owner: UUID, press: (NSEvent.SpecialKey) -> Bool)?

    func listen(_ monitor: SystemMonitor) {
        guard listener == nil else { return }
        listener = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { Self.takes(event, monitor) } ? nil : event
        }
    }

    /// `true` berarti ketikannya sudah dipakai.
    private static func takes(_ event: NSEvent, _ monitor: SystemMonitor) -> Bool {
        func isDashboard(_ window: NSWindow?) -> Bool { window?.identifier?.rawValue == "dashboard" }
        guard let window = event.window, window.attachedSheet == nil, !(window.firstResponder is NSText),
              event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) else { return false }
        if monitor.detail != nil {
            guard isDashboard(window) || isDashboard(window.parent), let key = event.specialKey else { return false }
            return shared.detail?.press(key) ?? false
        }
        guard isDashboard(window) else { return false }
        switch event.specialKey {
        case .leftArrow where monitor.walk != nil: monitor.step(.left)
        case .rightArrow where monitor.walk != nil: monitor.step(.right)
        case .downArrow: monitor.step(.down)
        case .upArrow: monitor.step(.up)
        default:
            // Dengan navigasi keyboard, spasi menekan tombol yang sedang difokuskan.
            let isFree = !NSApp.isFullKeyboardAccessEnabled || window.firstResponder === window
            guard event.charactersIgnoringModifiers == " ", isFree, monitor.page == .day, monitor.canReplay else { return false }
            if !event.isARepeat { monitor.replay?.toggle() }
        }
        return true
    }
}

/// Kabar yang diucapkan VoiceOver tanpa menunggu kursornya sampai di sana.
@MainActor
enum Spoken {
    static func tell(_ text: String, isUrgent: Bool = false) {
        guard NSWorkspace.shared.isVoiceOverEnabled else { return }
        var words = AttributedString(text)
        words.accessibilitySpeechAnnouncementPriority = isUrgent ? .high : .default
        AccessibilityNotification.Announcement(words).post()
    }
}

extension View {
    /// Dikenali VoiceOver sebagai penggeser. `slide` menerima 1 untuk maju dan -1 untuk mundur.
    func spokenSlider(_ label: String, _ value: String, slide: @escaping (Int) -> Void) -> some View {
        accessibilityRepresentation {
            Slider(value: Binding { 0 } set: { slide($0 > 0 ? 1 : -1) }, in: -1...1, step: 1) { Text(label) }.accessibilityValue(value)
        }
    }
}

/// Tautan bergaris bawah, sama dengan yang ada di baris keterangan dashboard.
struct LinkText: View {
    var text: String
    var action: () -> Void
    @State private var pointed = false

    var body: some View {
        Button(action: action) { Text(text).fontWeight(.semibold).underline().foregroundStyle(Theme.ink.color).roomy() }
            .buttonStyle(.plain).padding(.vertical, -Roomy.extra)
            .onHover(perform: point)
            // Tautannya bisa hilang begitu diklik, tanpa sempat ditinggalkan kursor.
            .onDisappear { point(false) }
    }

    private func point(_ inside: Bool) {
        guard inside != pointed else { return }
        pointed = inside
        if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
    }
}
