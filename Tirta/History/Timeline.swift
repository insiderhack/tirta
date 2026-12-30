import SwiftUI

/// Garis waktu 24 jam: tabung mendatar berisi riwayat CPU. Geser untuk memilih waktu.
struct Timeline: View {
    static let height: CGFloat = 74
    var replay: Replay
    var onClose: () -> Void
    @State private var showsEpisodes = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button { replay.toggle() } label: {
                Image(systemName: replay.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 14, weight: .bold))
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
                Text(replay.archive == nil ? say("Membaca riwayat…", "Reading history…")
                     : Preferences.shared.keepsHistory ? say("Riwayat baru mulai dicatat. Tunggu sekitar satu menit, lalu buka lagi.", "History has only just started. Wait about a minute, then open this again.")
                     : say("Pencatatan riwayat sedang dimatikan di Pengaturan.", "History is turned off in Settings."))
                    .font(.system(size: 12.5)).foregroundStyle(Theme.quiet.color)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            } else {
                track
            }
            if !replay.episodes.isEmpty {
                Button { showsEpisodes.toggle() } label: {
                    Label(say("\(replay.episodes.count) momen", replay.episodes.count == 1 ? "1 moment" : "\(replay.episodes.count) moments"), systemImage: "flag.fill")
                        .font(.system(size: 12.5, weight: .semibold)).padding(.horizontal, 14).frame(height: 38)
                        .background(Theme.glass.color, in: Capsule())
                        .overlay { Capsule().strokeBorder(Theme.grid.color) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(say("Kejadian penting dalam 24 jam terakhir. Klik satu untuk melompat ke sana.", "Notable moments in the last 24 hours. Click one to jump there."))
                .popover(isPresented: $showsEpisodes, arrowEdge: .bottom) { EpisodeList(replay: replay) }
            }
            Button(action: onClose) {
                Text(say("Kembali ke sekarang", "Back to now")).font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 14).frame(height: 38)
                    .background(Theme.glass.color, in: Capsule())
                    .overlay { Capsule().strokeBorder(Theme.grid.color) }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
        }
        .frame(height: Self.height, alignment: .top)
    }

    private var track: some View {
        GeometryReader { area in
            let width = area.size.width
            ZStack(alignment: .topLeading) {
                TimelineChart(moments: replay.moments, start: replay.start, end: replay.end)
                    .equatable()
                    .frame(width: width, height: 38)
                    .background(Theme.glass.color.opacity(0.7), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.grid.color) }
                HourMarks(start: replay.start, end: replay.end).frame(height: 12).offset(y: 41)
                if let moment = replay.moment {
                    Capsule().fill(Theme.ink.color).frame(width: 3, height: 46)
                        .overlay { Capsule().stroke(Theme.surface.color, lineWidth: 1.5) }
                        .offset(x: x(moment.t, width) - 1.5, y: -4)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { replay.select(replay.start + min(max($0.location.x / width, 0), 1) * HistoryStore.span) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(say("Garis waktu 24 jam", "24-hour timeline"))
            .accessibilityValue(replay.moment.map { Format.moment($0.t) } ?? "")
            .accessibilityAdjustableAction { replay.move($0 == .increment ? 30 : -30) }
        }
    }

    private func x(_ time: Double, _ width: CGFloat) -> CGFloat { CGFloat((time - replay.start) / HistoryStore.span) * width }
}

/// Daftar momen penting. Tetap terbuka setelah satu dipilih, supaya bisa dilihat satu per satu.
struct EpisodeList: View {
    var replay: Replay

    var body: some View {
        // Paling banyak `Episode.limit` baris, jadi tidak perlu digulir.
        VStack(alignment: .leading, spacing: 2) {
            Text(say("Momen penting", "Notable moments")).font(Lettering.title(14)).padding(.horizontal, 10).padding(.bottom, 6)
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
                Image(systemName: episode.symbol).font(.system(size: 14)).frame(width: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(episode.title).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text(Format.moment(episode.start) + say(", selama ", ", for ") + Format.duration(episode.seconds))
                        .font(.system(size: 11)).monospacedDigit().foregroundStyle(Theme.quiet.color)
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
