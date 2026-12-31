import SwiftUI

/// Bagian atas dashboard: satu judul yang bicara, satu baris keterangan atau saran, dan pilihan halaman.
struct DashboardHeader: View {
    var monitor: SystemMonitor
    var verdict: Verdict
    var subject: AppUsage?
    /// Pengguna sendiri yang memilih atau menunjuk aplikasinya.
    var chosen: Bool
    var week: WeekReport
    @State private var isNaming = false
    @State private var showsCard = false

    var body: some View {
        // Penghitung rekaman berjalan tiap detik; selain itu bagian ini hanya berubah bersama datanya.
        if let began = Sessions.shared.began {
            TimelineView(.periodic(from: began, by: 1)) { time in content(recording: time.date.timeIntervalSince(began)) }
        } else { content(recording: nil) }
    }

    private func content(recording: Double?) -> some View {
        let isScrubbing = monitor.page == .day && monitor.replay?.session == nil
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                MorphLine(words: title(recording), height: 34, baseline: 8, isHeading: true)
                PageSwitch(monitor: monitor)
                MoreMenu(monitor: monitor, isWeekFull: week.isFull) { showsCard = true }
            }
            .frame(height: 34)
            MorphLine(words: detail(recording), height: 22, baseline: 6, moves: !isScrubbing)
                .popover(item: Bindable(monitor).detail, arrowEdge: .bottom) { app in AppDetail(app: app) { monitor.show(at: $0) } }
                .popover(isPresented: $isNaming, arrowEdge: .bottom) {
                    if let session = monitor.replay?.session { SessionName(session: session) { rename(session, $0) } }
                }
        }
        .sheet(isPresented: $showsCard) { WeekCardSheet(week: week) }
    }

    /// Kesimpulannya lebar dan tegas, penyebabnya menyusul lebih ringan di baris yang sama.
    private func title(_ recording: Double?) -> [MorphLine.Word] {
        var line = Phrase()
        let strong = NSFont.systemFont(ofSize: 26, weight: .heavy, width: .expanded)
        if let recording {
            line.symbol("record.circle.fill", 24)
            line.add(say("Merekam ", "Recording "), strong, Theme.ink)
            line.add(Format.timer(recording), strong, Theme.ink, slot: "timer", isInstant: true)
            return line.line
        }
        let text: String
        if monitor.page == .week { text = week.title } else if let session = monitor.replay?.session {
            text = session.title + (session.name == nil ? "" : ", " + Format.precise(session.seconds))
        } else {
            text = verdict.title
            line.symbol(verdict.symbol, 24)
            // Masa lalu dimulai dengan waktunya, supaya tidak terbaca seperti keadaan sekarang.
            if let moment = monitor.replay?.moment {
                line.add(Format.moment(moment.t) + ",", Lettering.steady(strong), Theme.ink, slot: "time", isInstant: true)
                line.add(" ", strong, Theme.ink)
            }
        }
        let parts = text.split(separator: ",", maxSplits: 1).map(String.init)
        line.add(parts[0], strong, Theme.ink)
        if parts.count > 1 { line.add(" " + parts[1], .systemFont(ofSize: 21, weight: .regular), Theme.quiet) }
        return line.line
    }

    /// Satu suara saja: yang sedang berlangsung, lalu pilihan pengguna, lalu saran terpenting, lalu aplikasi paling aktif.
    private func detail(_ recording: Double?) -> [MorphLine.Word] {
        var line = Phrase()
        if recording != nil {
            line.quiet(say("Kerjakan seperti biasa. Tirta mencatat CPU, suhu, dan dayanya.", "Carry on as usual. Tirta is recording CPU, temperature and power."))
            line.link(say("Selesai", "Finish")) { monitor.toggleRecording() }
        } else if monitor.page == .week {
            let text = week.detail
            line.quiet(text.before)
            line.strong(text.strong)
            line.quiet(text.after)
            if week.isOff { line.link(say("Nyalakan", "Turn on")) { Preferences.shared.keepsWeek = true } }
        } else if let session = monitor.replay?.session {
            describe(session, &line)
        } else if monitor.page == .now, !chosen, let muted = monitor.muted {
            line.quiet(say("Saran ini tidak akan muncul lagi.", "This suggestion will not appear again."))
            line.link(say("Urungkan", "Undo")) { monitor.unmute(muted) }
        } else if monitor.page == .now, !chosen, let advice = monitor.advice.first {
            describe(advice, &line)
        } else if let subject {
            line.swatch()
            if !chosen { line.quiet(verdict.suspectLabel + " ") }
            line.strong(Self.short(subject.name))
            line.quiet("   ")
            line.amount(Format.percent(subject.cpu), slot: "cpu")
            line.quiet(" CPU   ")
            line.amount(Format.memory(subject.memory), slot: "memory")
            line.quiet(say(" memori", " memory"))
            if monitor.pinned != nil {
                line.link(say("Lepas sorotan", "Clear highlight")) { monitor.pinned = nil }
                if subject.id == monitor.pinned {
                    line.link(say("Riwayat 24 jam", "24-hour history")) { monitor.showDetail(subject) }
                    if AppCloser.canClose(subject.path) { line.link(say("Tutup aplikasi…", "Quit app…")) { AppCloser.confirm(subject.name, subject.path) } }
                }
            }
        } else {
            line.quiet(say("Sebentar, butuh dua pembacaan.", "One moment, two readings are needed."))
        }
        return line.line
    }

    private static func short(_ name: String) -> String { name.count > 28 ? name.prefix(27).trimmingCharacters(in: .whitespaces) + "…" : name }

    private func describe(_ advice: Advice, _ line: inout Phrase) {
        let name = Self.short(advice.name)
        line.strong(name)
        switch advice.kind {
        case .busy:
            line.quiet(say(" sudah sibuk ", " has been busy for "))
            line.strong(Format.lasting(advice.seconds), slot: "busy")
            line.quiet(say(" tanpa henti.", " without a break."))
        case .habit:
            let times = String(format: advice.times >= 9.95 ? "%.0f" : "%.1f", locale: Preferences.shared.locale, advice.times)
            line.quiet(say(" memakai memori ", " is using "))
            line.strong(say("\(times) kali", "\(times) times"), slot: "times")
            line.quiet(say(" lebih banyak dari biasanya.", " its usual memory."))
        case .idle:
            line.quiet(say(" belum dibuka sejak ", " has not been used since "))
            line.strong(advice.since.map { Format.since($0) } ?? "")
            line.quiet(say(" dan masih memakai ", " and still holds "))
            line.amount(Format.memory(advice.memory), slot: "memory")
            line.quiet(say(".", " of memory."))
        }
        let app = AppUsage(id: advice.app, name: advice.name, path: advice.path)
        if advice.kind == .idle {
            line.link(say("Tutup \(name)", "Quit \(name)")) { AppCloser.confirm(advice.name, advice.path) }
        } else {
            line.link(say("Lihat riwayat", "See history")) { monitor.showDetail(app) }
        }
        line.link(say("Jangan ingatkan", "Don't remind me")) { monitor.mute(advice) }
    }

    private func describe(_ session: Session, _ line: inout Phrase) {
        line.quiet(say("Rata-rata CPU ", "Average CPU "))
        line.strong(Format.percent(session.cpu))
        if let heat = session.heat {
            line.quiet(say(", suhu tertinggi ", ", peak temperature "))
            line.strong("\(Int(heat.rounded()))°")
        }
        if let watts = session.watts {
            line.quiet(say(", daya ", ", power "))
            line.strong(Format.watts(watts))
        }
        if let app = session.app {
            line.quiet(say(", terutama karena ", ", mostly because of "))
            line.strong(Self.short(app))
        }
        line.link(session.name == nil ? say("Beri nama", "Name it") : say("Ganti nama", "Rename")) { isNaming = true }
        line.link(say("Hapus", "Delete")) {
            guard SessionList.confirm(session) else { return }
            Sessions.shared.remove(session)
            monitor.replay?.refresh(nil)
        }
    }

    private func rename(_ session: Session, _ name: String) {
        isNaming = false
        Sessions.shared.rename(session, name)
        monitor.replay?.refresh(Sessions.shared.all.first { $0.id == session.id })
    }
}

extension Format {
    /// "09.10", "kemarin 22.10", atau "Senin".
    static func since(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) { return clock(date.timeIntervalSince1970) }
        return Calendar.current.isDateInYesterday(date) ? say("kemarin ", "yesterday ") + clock(date.timeIntervalSince1970) : weekday(date, short: false)
    }
}

/// Sekarang, 24 jam, atau Minggu ini. Pil penandanya meluncur ke pilihan yang baru.
private struct PageSwitch: View {
    var monitor: SystemMonitor
    @Namespace private var space
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let page = monitor.page
        HStack(spacing: 0) {
            ForEach([(SystemMonitor.Page.now, say("Sekarang", "Now")), (.day, say("24 jam", "24 hours")), (.week, say("Minggu ini", "This week"))], id: \.0) { item, name in
                Button { monitor.show(item) } label: {
                    Text(name).font(.system(size: Lettering.size(12.5), weight: .semibold))
                        .foregroundStyle(item == page ? Theme.ink.color : Theme.quiet.color)
                        .padding(.horizontal, 13).frame(height: 28)
                        .background {
                            if item == page {
                                Capsule().fill(Theme.surface.color).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1).matchedGeometryEffect(id: "pill", in: space)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item == page ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.glass.color.opacity(0.75), in: Capsule())
        .overlay { Capsule().strokeBorder(Theme.grid.color) }
        .fixedSize()
        .animation(reduceMotion ? nil : .timingCurve(0.3, 0, 0.1, 1, duration: 0.32), value: page)
        .background {
            // Esc melepas yang ditahan dulu, lalu kembali ke keadaan sekarang.
            if page != .now || monitor.held != nil { Button("") { monitor.stepBack() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
        }
    }
}

/// Fitur yang jarang dipakai, dalam satu tombol.
private struct MoreMenu: View {
    var monitor: SystemMonitor
    var isWeekFull: Bool
    var onCard: () -> Void
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Menu {
            Button(Sessions.shared.began == nil ? say("Rekam sesi", "Record a session") : say("Selesai merekam", "Finish recording")) { monitor.toggleRecording() }
            Button(Preferences.shared.showsMini ? say("Tutup jendela mini", "Close mini window") : say("Tampilkan jendela mini", "Show mini window")) { MiniPanel.shared.toggle(monitor) }
            if monitor.page == .week {
                Button(action: onCard) {
                    Text(say("Simpan sebagai gambar…", "Save as image…"))
                    if !isWeekFull { Text(say("Tersedia setelah 7 hari tercatat", "Available after 7 recorded days")) }
                }
                .disabled(!isWeekFull)
            }
            Divider()
            Button(say("Pengaturan…", "Settings…")) { openSettings() }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: Lettering.size(13), weight: .bold)).foregroundStyle(Theme.ink.color)
                .frame(width: 34, height: 34)
                .background(Theme.glass.color.opacity(0.75), in: Circle())
                .overlay { Circle().strokeBorder(Theme.grid.color) }
                .contentShape(Circle())
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize()
        .help(say("Lainnya", "More")).accessibilityLabel(say("Lainnya", "More"))
    }
}

private struct SessionName: View {
    var session: Session
    var onDone: (String) -> Void
    @State private var name = ""

    var body: some View {
        HStack(spacing: 8) {
            TextField(say("Misalnya Ekspor video", "For example, Video export"), text: $name).frame(width: 220).onSubmit { onDone(name) }
            Button(say("Simpan", "Save")) { onDone(name) }.keyboardShortcut(.defaultAction)
        }
        .padding(14)
        .onAppear { name = session.name ?? "" }
    }
}

/// Semua rekaman dalam satu tabel, supaya mudah dibandingkan.
struct SessionList: View {
    var sessions: [Session]
    var opened: Session?
    var onOpen: (Session) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                Text(say("Rekaman", "Recordings")).font(Lettering.title(14)).foregroundStyle(Theme.ink.color).accessibilityAddTraits(.isHeader)
                Spacer()
                ForEach(["CPU", say("Suhu", "Temp"), say("Daya", "Power")], id: \.self) { Text($0).frame(width: 58, alignment: .trailing) }
            }
            .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color)
            .padding(.horizontal, 10).padding(.bottom, 6)
            ScrollView {
                VStack(spacing: 2) { ForEach(sessions) { session in SessionRow(session: session, isOpen: session.id == opened?.id) { onOpen(session) } } }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(CGFloat(sessions.count), 8) * (SessionRow.height + 2))
        }
        .padding(.horizontal, 8).padding(.vertical, 14)
        .frame(width: 450)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
    }

    @MainActor static func confirm(_ session: Session) -> Bool {
        let alert = NSAlert()
        alert.messageText = say("Hapus \(session.title)?", "Delete \(session.title)?")
        alert.informativeText = say("Rekaman yang dihapus tidak bisa dikembalikan.", "A deleted recording cannot be brought back.")
        alert.addButton(withTitle: say("Hapus", "Delete")).hasDestructiveAction = true
        // macOS hanya memasangkan Esc dengan tombol bertulisan "Cancel".
        alert.addButton(withTitle: say("Batal", "Cancel")).keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
}

private struct SessionRow: View {
    static let height: CGFloat = 42
    var session: Session
    var isOpen: Bool
    var onOpen: () -> Void
    @State private var pointed = false

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title).font(.system(size: Lettering.size(12.5), weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text([when, session.name == nil ? nil : Format.precise(session.seconds), session.app].compactMap { $0 }.joined(separator: ", "))
                        .font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color).lineLimit(1)
                }
                Spacer(minLength: 8)
                ForEach(Array([Format.percent(session.cpu), session.heat.map { "\(Int($0.rounded()))°" }, session.watts.map(Format.watts)].enumerated()), id: \.offset) { _, text in
                    Lettering.amount(text ?? "", 13).frame(width: 58, alignment: .trailing)
                }
            }
            .padding(.horizontal, 10).frame(height: Self.height)
            .background { RoundedRectangle(cornerRadius: 8).fill(Theme.focus.color.opacity(isOpen ? 0.2 : pointed ? 0.1 : 0)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { pointed = $0 }
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }

    private var when: String {
        let date = Date(timeIntervalSince1970: session.start)
        return (Calendar.current.isDateInToday(date) || Calendar.current.isDateInYesterday(date) ? Format.moment(session.start) : Format.longDay(date) + " " + Format.clock(session.start))
    }
}
