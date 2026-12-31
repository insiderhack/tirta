import SwiftUI

/// Garis waktu 24 jam: tabung mendatar berisi riwayat CPU. Geser untuk memilih waktu.
struct Timeline: View {
    static let height: CGFloat = 74
    var replay: Replay
    @State private var showsEpisodes = false
    @State private var showsSessions = false
    /// Momen yang sedang ditunjuk di garis waktu.
    @State private var pointed: Episode?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button { replay.toggle() } label: {
                Image(systemName: replay.isPlaying ? "pause.fill" : "play.fill").font(.system(size: Lettering.size(14), weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Theme.glass.color, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.grid.color) }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(replay.moments.count < 2)
            .help(replay.isPlaying ? say("Berhenti", "Pause") : say("Putar dari waktu ini. Satu jam selesai dalam satu setengah menit.", "Play from this time. One hour takes a minute and a half."))
            .accessibilityLabel(replay.isPlaying ? say("Berhenti", "Pause") : say("Putar", "Play"))
            if replay.archive == nil || replay.moments.isEmpty {
                Group {
                    if replay.archive != nil, !Preferences.shared.keepsHistory { HistoryOff() } else {
                        Text(replay.archive == nil ? say("Membaca riwayat…", "Reading history…")
                             : say("Riwayat baru mulai dicatat. Tunggu sekitar satu menit, lalu buka lagi.", "History has only just started. Wait about a minute, then open this again."))
                    }
                }
                .font(.system(size: Lettering.size(12.5))).foregroundStyle(Theme.quiet.color)
                .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            } else {
                track
            }
            if !replay.episodes.isEmpty {
                Button { showsEpisodes.toggle() } label: {
                    Label(say("\(replay.episodes.count) momen", replay.episodes.count == 1 ? "1 moment" : "\(replay.episodes.count) moments"), systemImage: "flag.fill")
                        .font(.system(size: Lettering.size(12.5), weight: .semibold)).padding(.horizontal, 14).frame(height: 38)
                        .background(Theme.glass.color, in: Capsule())
                        .overlay { Capsule().strokeBorder(Theme.grid.color) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(say("Kejadian penting dalam 24 jam terakhir. Klik satu untuk melompat ke sana.", "Notable moments in the last 24 hours. Click one to jump there."))
                .popover(isPresented: $showsEpisodes, arrowEdge: .bottom) { EpisodeList(replay: replay) }
            }
            if !Sessions.shared.all.isEmpty {
                let sessions = Sessions.shared.all
                Button { showsSessions.toggle() } label: {
                    Text(say("\(sessions.count) rekaman", sessions.count == 1 ? "1 recording" : "\(sessions.count) recordings"))
                        .font(.system(size: Lettering.size(12.5), weight: .semibold)).padding(.horizontal, 14).frame(height: 38)
                        .background(Theme.glass.color, in: Capsule())
                        .overlay { Capsule().strokeBorder(Theme.grid.color) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(say("Bandingkan rekaman sesi Anda.", "Compare your recorded sessions."))
                .popover(isPresented: $showsSessions, arrowEdge: .bottom) { SessionList(sessions: sessions, opened: replay.session) { replay.open($0) } }
            }
        }
        .frame(height: Self.height, alignment: .top)
        // Keterangan momennya boleh menutupi area tangki di bawah.
        .zIndex(1)
    }

    private var track: some View {
        GeometryReader { area in
            let width = area.size.width
            ZStack(alignment: .topLeading) {
                line(width)
                ForEach(marks(width)) { episode in mark(episode, width) }
                // Momen yang sedang dibuka tetap berketerangan, jadi tidak perlu ditunjuk terus. Selama diputar, yang sekadar dilewati tidak.
                if let shown = pointed ?? (replay.isPlaying ? nil : replay.episodes.first { $0.worst == replay.index }) { note(shown, width) }
            }
        }
    }

    private func line(_ width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            TimelineChart(moments: replay.moments, start: replay.start, end: replay.end)
                .equatable()
                .frame(width: width, height: 38)
                .background(Theme.glass.color.opacity(0.7), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.grid.color) }
            if let session = replay.session, session.end > replay.start {
                let left = max(x(session.start, width), 0), wide = max(x(session.end, width) - left, 4)
                RoundedRectangle(cornerRadius: 3).fill(Theme.liquid.color.opacity(0.26))
                    .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.liquid.color, lineWidth: 1.5) }
                    .frame(width: wide, height: 38).offset(x: min(left, width - wide))
            }
            HourMarks(start: replay.start, end: replay.end).frame(height: 12).offset(y: 41)
            if let moment = replay.moment {
                Capsule().fill(Theme.ink.color).frame(width: 3, height: 46)
                    .overlay { Capsule().stroke(Theme.surface.color, lineWidth: 1.5) }
                    .offset(x: x(moment.t, width) - 1.5, y: -4)
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { replay.select(replay.start + min(max($0.location.x / width, 0), 1) * HistoryStore.span) })
        .spokenSlider(say("Garis waktu 24 jam", "24-hour timeline"), replay.moment.map { Format.moment($0.t) } ?? "") { replay.move($0 * 30) }
    }

    private static let markSize: CGFloat = 17, targetSize: CGFloat = 24

    /// Yang berdempetan diwakili oleh yang terpenting; semuanya tetap ada di daftar.
    private func marks(_ width: CGFloat) -> [Episode] {
        var kept: [Episode] = []
        for episode in replay.episodes.sorted(by: { $0.weight > $1.weight })
        where !kept.contains(where: { abs(x(time($0), width) - x(time(episode), width)) < Self.markSize + 1 }) { kept.append(episode) }
        return kept
    }

    private func time(_ episode: Episode) -> Double { replay.moments[episode.worst].t }

    private func mark(_ episode: Episode, _ width: CGFloat) -> some View {
        let isOpen = replay.index == episode.worst
        return Button { replay.open(episode) } label: {
            Image(systemName: episode.symbol).font(.system(size: Lettering.size(9.5), weight: .bold))
                .foregroundStyle(isOpen ? Theme.surface.color : Theme.ink.color)
                .frame(width: Self.markSize, height: Self.markSize)
                .background(isOpen ? Theme.ink.color : Theme.surface.color, in: Circle())
                .overlay { Circle().strokeBorder(Theme.ink.color.opacity(pointed?.id == episode.id ? 1 : 0.45)) }
                // Sasaran kliknya lebih luas daripada gambarnya.
                .frame(width: Self.targetSize, height: Self.targetSize).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { inside in if inside { pointed = episode } else if pointed?.id == episode.id { pointed = nil } }
        .offset(x: min(max(x(time(episode), width) - Self.markSize / 2, 0), width - Self.markSize) - (Self.targetSize - Self.markSize) / 2, y: -Self.targetSize / 2)
        .accessibilityLabel(episode.title + ", " + episode.when)
    }

    private func note(_ episode: Episode, _ width: CGFloat) -> some View {
        let room: CGFloat = 340, middle = x(time(episode), width)
        return VStack(alignment: .leading, spacing: 1) {
            Text(episode.title).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
            Text(episode.when).monospacedDigit().foregroundStyle(Theme.quiet.color)
        }
        .font(.system(size: Lettering.size(11)))
        .padding(.horizontal, 9).padding(.vertical, 4)
        .background(Theme.surface.color, in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.grid.color) }
        .frame(width: room, alignment: middle < room / 2 ? .leading : middle > width - room / 2 ? .trailing : .center)
        .offset(x: min(max(middle - room / 2, 0), max(width - room, 0)), y: 41)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func x(_ time: Double, _ width: CGFloat) -> CGFloat { CGFloat((time - replay.start) / HistoryStore.span) * width }
}

/// Pengganti riwayat selama pencatatannya dimatikan, dengan jalan untuk menyalakannya di tempat.
struct HistoryOff: View {
    var body: some View {
        HStack(spacing: 14) {
            Text(say("Riwayat 24 jam sedang dimatikan. Catatannya kecil dan hanya disimpan di Mac ini.", "The 24-hour history is turned off. Its notes are small and stay on this Mac."))
            LinkText(text: say("Nyalakan", "Turn on")) { Preferences.shared.keepsHistory = true }
        }
    }
}

/// Daftar momen penting. Tetap terbuka setelah satu dipilih, supaya bisa dilihat satu per satu.
struct EpisodeList: View {
    var replay: Replay

    var body: some View {
        // Paling banyak `Episode.limit` baris, jadi tidak perlu digulir.
        VStack(alignment: .leading, spacing: 2) {
            Text(say("Momen penting", "Notable moments")).font(Lettering.title(14)).accessibilityAddTraits(.isHeader).padding(.horizontal, 10).padding(.bottom, 6)
            ForEach(replay.episodes) { episode in EpisodeRow(episode: episode, isOpen: replay.index == episode.worst) { replay.open(episode) } }
        }
        .padding(.horizontal, 8).padding(.vertical, 14)
        .frame(width: 430)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
    }
}

private struct EpisodeRow: View {
    static let height: CGFloat = 42
    var episode: Episode
    var isOpen: Bool
    var onSelect: () -> Void
    @State private var pointed = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                Image(systemName: episode.symbol).font(.system(size: Lettering.size(14))).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(episode.title).font(.system(size: Lettering.size(12.5), weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text(episode.when)
                        .font(.system(size: Lettering.size(11))).monospacedDigit().foregroundStyle(Theme.quiet.color)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: Self.height)
            .background { RoundedRectangle(cornerRadius: 8).fill(Theme.focus.color.opacity(isOpen ? 0.2 : pointed ? 0.1 : 0)) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { pointed = $0 }
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// Grafiknya terpisah supaya tidak digambar ulang saat hanya penunjuknya yang bergeser.
private struct TimelineChart: View, Equatable {
    var moments: [Moment]
    var start: Double, end: Double
    /// Supaya digambar ulang saat tampilannya berganti.
    @Environment(\.colorScheme) private var scheme

    static func == (a: Self, b: Self) -> Bool { a.start == b.start && a.moments.count == b.moments.count }

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 2, count = Int(size.width / step)
            guard count > 0 else { return }
            var tops = [Double](repeating: -1, count: count)
            for moment in moments {
                let slot = Int((moment.t - start) / (end - start) * Double(count))
                if tops.indices.contains(slot) { tops[slot] = max(tops[slot], moment.usage.load) }
            }
            var calm = Path(), busy = Path()
            for (slot, top) in tops.enumerated() where top >= 0 {
                let height = max(CGFloat(top) * (size.height - 4), 1.5)
                let bar = CGRect(x: CGFloat(slot) * step, y: size.height - height, width: step, height: height)
                // Batasnya sama dengan kesimpulan "sedang sibuk" di atas.
                if top > Verdict.busy { busy.addRect(bar) } else { calm.addRect(bar) }
            }
            context.fill(calm, with: .color(Theme.liquid.color))
            context.fill(busy, with: .color(Theme.focus.color))
        }
    }
}

extension Episode {
    /// "Hari ini 9.40, selama 54 menit".
    var when: String { Format.moment(start) + say(", selama ", ", for ") + Format.duration(seconds) }
}

extension Format {
    static func duration(_ seconds: Double) -> String {
        if seconds >= 5400 { return hours(seconds) }
        let minutes = Int((seconds / 60).rounded())
        return minutes < 1 ? say("\(Int(seconds)) detik", "\(Int(seconds)) seconds") : say("\(minutes) menit", minutes == 1 ? "1 minute" : "\(minutes) minutes")
    }
    static func clock(_ time: Double) -> String {
        Date(timeIntervalSince1970: time).formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(Preferences.shared.locale))
    }
    /// "Hari ini 14.32" atau "Kemarin 22.10".
    static func moment(_ time: Double) -> String {
        let isToday = Calendar.current.isDateInToday(Date(timeIntervalSince1970: time))
        return (isToday ? say("Hari ini", "Today") : say("Kemarin", "Yesterday")) + " " + clock(time)
    }
}
