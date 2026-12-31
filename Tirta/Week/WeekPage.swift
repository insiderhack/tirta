import SwiftUI

/// Halaman "Minggu ini": satu tangki untuk satu hari, setinggi lamanya Mac sibuk. Jingga adalah bagian aplikasi
/// yang paling lama membuat Mac sibuk minggu ini.
struct WeekPage: View {
    var week: WeekReport
    /// Menyimpan hari dan jam yang dipilih, supaya bisa juga digeser dengan panah.
    var monitor: SystemMonitor
    @State private var pointed: Int?
    /// Jam yang sedang ditunjuk di tabung per jam.
    @State private var pointedHour: Int?
    @State private var showsEvents = false

    var body: some View {
        let chosen = week.chosen(monitor.weekday)
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { area in tanks(WeekLayout(size: area.size), chosen) }
            // Tempatnya tetap ada walau pencatatannya dimatikan, supaya tangkinya tidak berubah ukuran.
            Group {
                if week.isOff { Color.clear } else {
                    VStack(alignment: .leading, spacing: 8) {
                        details(chosen).frame(height: 158, alignment: .top)
                        caption
                    }
                }
            }
            .frame(height: 180, alignment: .top).padding(.top, 12)
        }
    }

    private func tanks(_ layout: WeekLayout, _ chosen: WeekReport.Tank) -> some View {
        let scale = week.scale, missing = week.tanks.prefix { $0.record == nil }.count
        return ZStack(alignment: .topLeading) {
            WeekCanvas(levels: week.tanks.map { tank in tank.record.map { .init(total: $0.total / scale, top: $0.share(of: week.top?.id) / scale) } }, load: week.isOff ? 0 : monitor.frame.recentCPU)
                .frame(width: layout.size.width, height: layout.size.height)
                .accessibilityHidden(true)
            ForEach(week.isOff ? 0..<0 : 0..<5, id: \.self) { step in
                Text(Self.mark(scale * Double(step) / 4)).font(Lettering.note(11.5)).monospacedDigit().foregroundStyle(Theme.quiet.color)
                    .frame(width: WeekLayout.axis - 10, height: 14, alignment: .trailing)
                    .offset(y: layout.y(Double(step) / 4) - 7)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            if missing > 0, !week.isFull { empty(layout, missing) }
            ForEach(Array(week.tanks.enumerated()), id: \.element.id) { index, tank in
                if tank.record != nil { day(tank, index, layout, isChosen: tank.day == chosen.day, scale) } else { gap(tank, index, layout, hasFrame: week.isFull || index >= missing) }
            }
        }
    }

    /// Papan nama dan tangkinya menjadi satu tombol.
    private func day(_ tank: WeekReport.Tank, _ index: Int, _ layout: WeekLayout, isChosen: Bool, _ scale: Double) -> some View {
        let plate = layout.plate(index), frame = layout.frame(index), (value, unit) = Lettering.split(Format.plate(tank.busy))
        let isWide = plate.width > 96
        let column = Column(rects: [plate, frame])
        return Button { monitor.weekday = tank.day } label: { ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    // "Wednesday" tidak muat di sebelah tanda peringatan.
                    ViewThatFits(in: .horizontal) {
                        Text(tank.name).font(Lettering.title(12)).fixedSize()
                        Text(tank.name).font(.system(size: Lettering.size(11.5), weight: .bold)).fixedSize()
                        Text(Format.weekday(tank.date, short: true)).font(.system(size: Lettering.size(11.5), weight: .bold)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if tank.record?.events.isEmpty == false {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: Lettering.size(10.5))).foregroundStyle(Theme.inkHeat.color)
                    }
                }
                .frame(height: 13)
                HStack(alignment: .bottom, spacing: 6) {
                    FadingText(text: value, font: Lettering.numeral(34, .heavy), color: Theme.ink)
                    FadingText(text: unit, font: Lettering.numeral(15, .bold), color: Theme.quiet)
                }
                .fixedSize().frame(height: 25, alignment: .bottomLeading)
            }
            .padding(.horizontal, isWide ? 12 : 9)
            .frame(width: plate.width, height: plate.height, alignment: .leading)
            .overlay { outline(14, isChosen, pointed == tank.day) }
            .offset(x: plate.minX, y: plate.minY)
            Color.clear.frame(width: frame.width, height: frame.height)
                .overlay { outline(WeekLayout.corner, isChosen, pointed == tank.day) }
                .overlay(alignment: .top) {
                    if week.change != nil, let before = tank.before, before > scale * 0.01 {
                        Line().stroke(Theme.ink.color.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .frame(width: frame.width - 10, height: 2).offset(y: layout.y(before / scale) - frame.minY - 1)
                    }
                }
                .offset(x: frame.minX, y: frame.minY)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
        .contentShape([.interaction, .focusEffect, .accessibility], column).accessibilityHidden(true) }
        .buttonStyle(.plain)
        // Harus sebelum bentuknya: area `onHover` selebar halaman, dan di luar bentuk ia menutupi klik untuk hari yang lain.
        .onHover { inside in if inside { pointed = tank.day } else if pointed == tank.day { pointed = nil } }
        .contentShape([.interaction, .focusEffect, .accessibility], column)
        .accessibilityLabel(say("\(tank.name), sibuk \(Format.lasting(tank.busy))", "\(tank.name), busy for \(Format.lasting(tank.busy))") + warnings(tank))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// Tanda segitiga di papan harinya, dalam kata-kata.
    private func warnings(_ tank: WeekReport.Tank) -> String {
        let count = tank.record?.events.count ?? 0
        return count == 0 ? "" : say(", \(count) kejadian penting", count == 1 ? ", 1 notable event" : ", \(count) notable events")
    }

    @ViewBuilder private func outline(_ corner: CGFloat, _ isChosen: Bool, _ isPointed: Bool) -> some View {
        if isChosen || isPointed {
            RoundedRectangle(cornerRadius: corner, style: .circular).strokeBorder(Theme.ink.color.opacity(isChosen ? 1 : 0.45), lineWidth: isChosen ? 2.5 : 1.5)
        }
    }

    /// Hari yang tidak tercatat: hanya namanya, tanpa angka nol yang menyesatkan.
    private func gap(_ tank: WeekReport.Tank, _ index: Int, _ layout: WeekLayout, hasFrame: Bool) -> some View {
        let plate = layout.plate(index), frame = layout.frame(index)
        return ZStack(alignment: .topLeading) {
            Text(tank.name).font(Lettering.title(12)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Theme.quiet.color)
                .padding(.horizontal, 12)
                .frame(width: plate.width, height: plate.height, alignment: .leading)
                .overlay { dashed(14) }
                .offset(x: plate.minX, y: plate.minY)
            if hasFrame { dashed(WeekLayout.corner).frame(width: frame.width, height: frame.height).offset(x: frame.minX, y: frame.minY) }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say("\(tank.name), tidak tercatat", "\(tank.name), not recorded"))
    }

    private func dashed(_ corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner).strokeBorder(Theme.quiet.color.opacity(0.6), style: StrokeStyle(lineWidth: 1.2, dash: [5, 5]))
    }

    /// Selama tujuh harinya belum lengkap, yang kosong dijelaskan sekali saja, bukan di setiap tangki.
    private func empty(_ layout: WeekLayout, _ missing: Int) -> some View {
        let first = layout.frame(0), last = layout.frame(missing - 1), width = last.maxX - first.minX
        return VStack(spacing: 5) {
            Text(week.isOff ? say("Belum ada yang dicatat", "Nothing is being recorded") : say("Tirta mulai mencatat \(Format.longDay(week.since))", "Tirta started recording on \(Format.longDay(week.since))")).font(Lettering.title(15))
            Text(week.isOff ? say("Catatannya kecil, satu per hari, dan hanya disimpan di Mac ini.", "The notes are small, one per day, and stay on this Mac.") : say("Biarkan Tirta menyala. Tujuh tangki terisi penuh pada \(Format.day(week.fullOn)).", "Keep Tirta running. All seven tanks will be filled by \(Format.day(week.fullOn))."))
                .font(.system(size: Lettering.size(12.5))).foregroundStyle(Theme.quiet.color)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 12)
        .frame(width: width, height: first.height)
        .overlay { dashed(WeekLayout.corner) }
        .offset(x: first.minX, y: first.minY)
    }

    private static func mark(_ seconds: Double) -> String {
        let hours = seconds / 3600
        if hours > 0, hours < 1 { return "\(Int(seconds / 60)) " + say("mnt", "min") }
        return String(format: "%g", locale: Preferences.shared.locale, hours) + say(" jam", " h")
    }

    // MARK: Hari terpilih

    private func details(_ tank: WeekReport.Tank) -> some View {
        HStack(alignment: .top, spacing: 44) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Format.longDay(tank.date)).font(Lettering.title(14)).accessibilityAddTraits(.isHeader)
                dayline(tank)
                HourTubes(record: tank.record, top: week.top?.id, pointed: $pointedHour, held: Bindable(monitor).hour).padding(.top, 5)
            }
            .frame(maxWidth: 420, alignment: .leading).accessibilityElement(children: .contain)
            VStack(alignment: .leading, spacing: 5) {
                Text(say("Penyebab sibuk", "What kept it busy")).font(Lettering.title(14)).accessibilityAddTraits(.isHeader).padding(.bottom, 2)
                causes(tank)
            }
            .frame(maxWidth: 300, alignment: .leading).accessibilityElement(children: .contain)
            VStack(alignment: .leading, spacing: 0) {
                Text(say("Kejadian penting", "Notable events")).font(Lettering.title(14)).accessibilityAddTraits(.isHeader).padding(.bottom, 3)
                events(tank.record?.events ?? [])
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .contain)
        }
        .padding(.horizontal, 2)
    }

    private func dayline(_ tank: WeekReport.Tank) -> some View {
        Group {
            if let hour = pointedHour ?? monitor.hour, let record = tank.record {
                let start = String(format: "%02d", hour) + say(".00", ":00")
                let cause = record.causes.max { $0.hours[hour] < $1.hours[hour] }.flatMap { $0.hours[hour] > 0 ? $0.name : nil }
                Text(say("Pukul \(start) sibuk ", "At \(start) busy for ")) + Text(Format.lasting(record.busy[hour])).fontWeight(.bold).foregroundStyle(Theme.ink.color)
                    + Text(cause.map { say(", terutama \($0)", ", mostly \($0)") } ?? "")
            } else {
                Text(say("Sibuk ", "Busy for ")) + Text(Format.lasting(tank.busy)).fontWeight(.bold).foregroundStyle(Theme.ink.color) + Text(say(" per jam:", ", hour by hour:"))
            }
        }
        .font(.system(size: Lettering.size(12.5))).foregroundStyle(Theme.quiet.color).lineLimit(1)
        // Isinya sama dengan yang dibacakan tabung per jam di bawahnya.
        .accessibilityHidden(true)
    }

    @ViewBuilder private func causes(_ tank: WeekReport.Tank) -> some View {
        let ranked = (tank.record?.ranked ?? []).filter { $0.total >= 60 }, shown = ranked.prefix(ranked.count > 4 ? 3 : 4)
        let rest = tank.busy - shown.reduce(0) { $0 + $1.total }, most = max(shown.first?.total ?? 0, rest, 1)
        if tank.busy < 60 {
            Text(say("Belum ada. Mac Anda santai.", "Nothing yet. Your Mac has been relaxed.")).font(.system(size: Lettering.size(12.5))).foregroundStyle(Theme.quiet.color)
        }
        ForEach(shown, id: \.id) { bar($0.name, $0.total / most, Format.lasting($0.total), $0.id == week.top?.id ? Theme.focus : Theme.liquid) }
        if tank.busy >= 60, rest >= 60 { bar(say("Lainnya", "Other work"), rest / most, Format.lasting(rest), Theme.system) }
    }

    private func bar(_ name: String, _ share: Double, _ amount: String, _ tint: Theme.Pair) -> some View {
        HStack {
            Text(name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(amount).fontWeight(.semibold).monospacedDigit().fixedSize()
        }
        .font(.system(size: Lettering.size(12.5))).padding(.horizontal, 10).frame(height: 27)
        .background(alignment: .leading) {
            GeometryReader { area in
                RoundedRectangle(cornerRadius: 7).fill(tint.color.opacity(0.36)).frame(width: max(area.size.width * min(share, 1), 14))
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func events(_ all: [DayRecord.Event]) -> some View {
        if all.isEmpty {
            Text(say("Tidak ada. Memori dan suhu aman sepanjang hari.", "None. Memory and temperature were fine all day."))
                .font(.system(size: Lettering.size(12.5))).foregroundStyle(Theme.quiet.color).fixedSize(horizontal: false, vertical: true).padding(.top, 3)
        }
        let shown = all.suffix(all.count > 4 ? 3 : 4)
        EventRows(events: Array(shown), onOpen: open).frame(maxWidth: 340, alignment: .leading)
        if all.count > shown.count {
            Button { showsEvents = true } label: {
                HStack(spacing: 4) {
                    Text(say("dan \(all.count - shown.count) kejadian sebelumnya", "and \(all.count - shown.count) earlier")).underline()
                    Image(systemName: "chevron.down").font(.system(size: Lettering.size(9.5), weight: .bold)).accessibilityHidden(true)
                }
                .font(.system(size: Lettering.size(11.5))).foregroundStyle(Theme.quiet.color).roomy()
            }
            .buttonStyle(.plain).padding(.vertical, -Roomy.extra).padding(.top, 4)
            .popover(isPresented: $showsEvents, arrowEdge: .trailing) { allEvents(all) }
        }
    }

    private func allEvents(_ all: [DayRecord.Event]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(say("\(all.count) kejadian penting", "\(all.count) notable events")).font(Lettering.title(14)).accessibilityAddTraits(.isHeader)
            ScrollView { EventRows(events: all, onOpen: open) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(CGFloat(all.count), 10) * EventRows.height)
        }
        .padding(16).frame(width: 400)
        .foregroundStyle(Theme.ink.color)
        .background(Theme.surface.color)
    }

    /// Membuka halaman 24 jam di catatan pertama kejadiannya.
    private func open(_ event: DayRecord.Event) {
        showsEvents = false
        monitor.show(at: event.start + HistoryStore.pace)
    }

    private var caption: some View {
        var text = Text(say("Air hari ini masih mengalir dari chip.", "Today's water is still flowing from the chip."))
        if let top = week.top {
            text = text + Text(say(" Jingga adalah bagian ", " Orange is ")) + Text(top.name).fontWeight(.semibold) + Text(say(".", "."))
        }
        if week.change != nil { text = text + Text(say(" Garis putus-putus adalah hari yang sama minggu lalu.", " Dashed lines show the same day last week.")) }
        return text.font(.system(size: Lettering.size(11))).foregroundStyle(Theme.quiet.color).lineLimit(1).frame(height: 14).padding(.leading, 2)
    }
}

/// Kejadian satu hari. Yang masih ada di riwayat 24 jam bisa diklik untuk melihat seluruh Mac pada saat itu.
private struct EventRows: View {
    static let height: CGFloat = 28
    var events: [DayRecord.Event]
    var onOpen: (DayRecord.Event) -> Void
    @State private var pointed: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.offset) { index, event in
                if Preferences.shared.keepsHistory, event.start > Date.now.timeIntervalSince1970 - HistoryStore.span {
                    Button { onOpen(event) } label: { row(event, index, opens: true) }
                        .buttonStyle(.plain)
                        .onHover { inside in if inside { pointed = index } else if pointed == index { pointed = nil } }
                        .help(event.title + say(". Klik untuk melihat seluruh Mac saat itu.", ". Click to see the whole Mac at that time."))
                } else {
                    row(event, index, opens: false).help(event.title).accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func row(_ event: DayRecord.Event, _ index: Int, opens: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Format.clock(event.start)).fontWeight(.bold).monospacedDigit().frame(minWidth: 42, alignment: .leading).fixedSize()
            Text(event.title).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
            if opens { Image(systemName: "chevron.right").font(.system(size: Lettering.size(9.5), weight: .bold)).foregroundStyle(Theme.quiet.color).accessibilityHidden(true) }
        }
        .font(.system(size: Lettering.size(12.5))).frame(height: Self.height)
        .overlay(alignment: .top) { if index > 0 { Rectangle().fill(Theme.grid.color).frame(height: 1) } }
        .background { RoundedRectangle(cornerRadius: 7).fill(Theme.focus.color.opacity(pointed == index ? 0.14 : 0)).padding(.horizontal, -8) }
        .contentShape(Rectangle())
    }
}

private struct Line: Shape {
    func path(in rect: CGRect) -> Path { Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) } }
}

private struct Column: Shape {
    var rects: [CGRect]
    func path(in rect: CGRect) -> Path { Path { path in rects.forEach { path.addRect($0) } } }
}

/// Dua puluh empat tabung kecil, satu untuk setiap jam; penuh berarti sibuk sejam penuh.
private struct HourTubes: View {
    var record: DayRecord?
    var top: String?
    @Binding var pointed: Int?
    /// Jam yang ditahan, dengan klik atau panah.
    @Binding var held: Int?

    var body: some View {
        GeometryReader { area in
            let step = area.size.width / 24, chosen = pointed ?? held, small = Lettering.size(11)
            Canvas { context, size in
                let high = size.height - 16
                for hour in 0..<24 {
                    let tube = CGRect(x: CGFloat(hour) * step + 1, y: 0.5, width: step - 3, height: high - 1)
                    let shell = Path(roundedRect: tube, cornerRadius: min(tube.width / 2, 6), style: .continuous)
                    context.fill(shell, with: .color(Theme.glass.color.opacity(0.6)))
                    if let record, record.busy[hour] > 0 {
                        let hot = record.causes.first { $0.id == top }?.hours[hour] ?? 0
                        var inside = context
                        inside.clip(to: shell)
                        let all = max(CGFloat(record.busy[hour] / 3600) * tube.height, 3), blue = all * CGFloat(1 - hot / record.busy[hour])
                        inside.fill(Path(CGRect(x: tube.minX, y: tube.maxY - all, width: tube.width, height: all)), with: .color(Theme.focus.color))
                        inside.fill(Path(CGRect(x: tube.minX, y: tube.maxY - blue, width: tube.width, height: blue)), with: .color(Theme.liquid.color))
                    }
                    context.stroke(shell, with: .color(chosen == hour ? Theme.ink.color : Theme.grid.color), lineWidth: chosen == hour ? held == hour ? 2 : 1.5 : 1)
                }
                for hour in [0, 6, 12, 18] {
                    let text = Text(String(format: "%02d", hour) + say(".00", ":00")).font(.system(size: small)).foregroundStyle(Theme.quiet.color)
                    context.draw(text, at: CGPoint(x: CGFloat(hour) * step + 1, y: size.height), anchor: .bottomLeading)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                if case .active(let point) = phase { pointed = min(max(Int(point.x / step), 0), 23) } else { pointed = nil }
            }
            .onTapGesture { point in
                let hour = min(max(Int(point.x / step), 0), 23)
                held = held == hour ? nil : hour
            }
        }
        .spokenSlider(say("Sibuk per jam", "Busy time by hour"), spoken) { held = min(max((held ?? ($0 > 0 ? -1 : 24)) + $0, 0), 23) }
    }

    /// Jam yang dipilih, atau semua jam yang sibuknya semenit lebih.
    private var spoken: String {
        guard let record else { return "" }
        func tell(_ hour: Int) -> String { say("pukul \(hour), \(Format.lasting(record.busy[hour]))", "at \(hour):00, \(Format.lasting(record.busy[hour]))") }
        if let held { return tell(held) }
        let busy = record.busy.indices.filter { record.busy[$0] >= 60 }
        return busy.isEmpty ? say("santai sepanjang hari", "relaxed all day") : busy.map(tell).joined(separator: "; ")
    }
}
