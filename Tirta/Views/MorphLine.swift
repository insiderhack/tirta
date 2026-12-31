import SwiftUI

/// Satu baris kalimat yang berganti kata demi kata: kata yang sama tetap di tempatnya atau bergeser halus,
/// yang pergi terangkat lalu memudar, dan yang datang menyusul dari bawah. Angka hanya memudar di tempat.
///
/// Memakai Core Animation, jadi gerakannya tidak membebani CPU app ini.
struct MorphLine: NSViewRepresentable {
    struct Word {
        enum Content { case text, symbol, swatch, link(() -> Void) }
        var content = Content.text
        var text = ""
        var font = NSFont.systemFont(ofSize: 14)
        var color = Theme.ink
        /// Ruang kosong di depannya.
        var gap: CGFloat = 0
        /// Tempat yang tetap untuk isi yang sering berubah, misalnya angka CPU. Tanpa ini, kata dikenali dari isinya.
        var slot: String?
        /// Berganti seketika, untuk penghitung yang berjalan.
        var isInstant = false

        fileprivate var key: String {
            if let slot { return "#" + slot }
            if case .link = content { return "@" + text }
            return text
        }
        fileprivate var isNumber: Bool { text.first.map { $0.isNumber || $0 == "<" } ?? false }
    }

    var words: [Word]
    var height: CGFloat
    /// Jarak garis dasar huruf dari bawah.
    var baseline: CGFloat
    var moves = true
    /// Disebut sebagai judul oleh VoiceOver.
    var isHeading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> LineView { LineView() }
    func updateNSView(_ view: LineView, context: Context) {
        view.show(words, baseline: baseline, moves: moves && !reduceMotion)
        view.spoken.setAccessibilityRole(isHeading ? NSAccessibility.Role(rawValue: "AXHeading") : .staticText)
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: LineView, context: Context) -> CGSize? {
        CGSize(width: proposal.width.map { $0.isFinite ? $0 : nsView.idealWidth } ?? nsView.idealWidth, height: height)
    }

    final class LineView: NSView {
        private var pieces: [Piece] = []
        private var baseline: CGFloat = 0
        private var placed = CGSize.zero
        fileprivate let spoken = NSAccessibilityElement()
        private(set) var idealWidth: CGFloat = 0
        /// Kalimat panjang dikecilkan dulu sebelum dipotong.
        private static let smallest: CGFloat = 0.72

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            clipsToBounds = false
            spoken.setAccessibilityParent(self)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            if bounds.size != placed { place(from: nil) }
        }

        func show(_ words: [Word], baseline: CGFloat, moves: Bool) {
            self.baseline = baseline
            let isFirst = pieces.isEmpty
            let pairs = Self.match(pieces.map(\.word.key), words.map(\.key))
            var next: [Piece] = [], fresh: [(piece: Piece, order: Int)] = [], order = 0
            let starts = Dictionary(uniqueKeysWithValues: pieces.map { (ObjectIdentifier($0), $0.frame.minX) })
            for (index, word) in words.enumerated() {
                if let old = pairs[index] {
                    pieces[old].become(word, fades: moves && !word.isInstant)
                    next.append(pieces[old])
                } else {
                    let piece = Piece(word)
                    addSubview(piece)
                    next.append(piece)
                    fresh.append((piece, order))
                    if !word.isNumber { order = min(order + 1, 8) }
                }
            }
            let kept = Set(pairs.values)
            let leaving = pieces.indices.filter { !kept.contains($0) }.map { pieces[$0] }
            let hasChanged = !leaving.isEmpty || !fresh.isEmpty
            pieces = next
            place(from: moves && !isFirst ? starts : nil)
            for (index, piece) in leaving.enumerated() {
                if moves { piece.leave(Double(index)) } else { piece.removeFromSuperview() }
            }
            if moves, !isFirst { fresh.forEach { $0.piece.enter(Double($0.order)) } }
            if hasChanged || spoken.accessibilityLabel() == nil {
                NSAccessibility.post(element: self, notification: .layoutChanged)
            }
            spoken.setAccessibilityLabel(words.reduce("") { text, word in
                switch word.content {
                case .text: text + (word.gap > 0 && !text.isEmpty ? " " : "") + word.text
                default: text
                }
            })
        }

        /// `starts` = letak lama setiap potongan; nil berarti langsung di tempatnya tanpa bergerak.
        private func place(from starts: [ObjectIdentifier: CGFloat]?) {
            placed = bounds.size
            func width(_ scale: CGFloat) -> CGFloat { pieces.reduce(0) { $0 + $1.word.gap * scale + $1.measure(scale) } }
            idealWidth = width(1)
            let room = bounds.width
            var scale: CGFloat = 1, wide = idealWidth
            // Huruf kecil sedikit lebih lebar dari perbandingannya, jadi diukur ulang sampai benar-benar muat.
            for _ in 0..<4 where room > 0 && wide > room && scale > Self.smallest {
                scale = max(scale * (room - 2) / wide, Self.smallest)
                wide = width(scale)
            }
            var x: CGFloat = 0
            CATransaction.nest()
            CATransaction.setDisableActions(true)
            for piece in pieces {
                x += piece.word.gap * scale
                let wide = piece.measure(scale), left = room > 0 ? room - x : wide
                // Yang tidak muat dipotong dengan titik-titik; yang sama sekali di luar disembunyikan.
                piece.isHidden = left < min(wide, 18)
                piece.place(x: x, width: min(wide, max(left, 0)), baseline: baseline)
                if let start = starts?[ObjectIdentifier(piece)], abs(start - x) > 0.5 { piece.glide(start - x) }
                x += wide
            }
            CATransaction.commit()
        }

        /// Pasangan kata lama dan baru yang urutannya sama (urutan bersama terpanjang). Kuncinya letak baru.
        static func match(_ old: [String], _ new: [String]) -> [Int: Int] {
            guard !old.isEmpty, !new.isEmpty else { return [:] }
            var best = [[Int]](repeating: [Int](repeating: 0, count: new.count + 1), count: old.count + 1)
            for i in old.indices.reversed() {
                for j in new.indices.reversed() { best[i][j] = old[i] == new[j] ? best[i + 1][j + 1] + 1 : max(best[i + 1][j], best[i][j + 1]) }
            }
            var pairs: [Int: Int] = [:], i = 0, j = 0
            while i < old.count, j < new.count {
                if old[i] == new[j] { pairs[j] = i; i += 1; j += 1 } else if best[i + 1][j] >= best[i][j + 1] { i += 1 } else { j += 1 }
            }
            return pairs
        }

        override func isAccessibilityElement() -> Bool { false }
        override func accessibilityChildren() -> [Any]? {
            spoken.setAccessibilityFrameInParentSpace(bounds)
            return [spoken] + pieces.compactMap(\.button)
        }
    }

    /// Satu kata, ikon, atau tautan.
    fileprivate final class Piece: NSView {
        private(set) var word: Word
        private var label: NSTextField?
        private var icon: NSImageView?
        private(set) var button: LinkButton?
        private var scale: CGFloat = 1
        private var size: NSSize = .zero

        init(_ word: Word) {
            self.word = word
            super.init(frame: .zero)
            wantsLayer = true
            clipsToBounds = false
            switch word.content {
            case .text:
                let field = NSTextField(labelWithString: "")
                field.lineBreakMode = .byTruncatingTail
                field.setAccessibilityElement(false)
                addSubview(field)
                label = field
            case .symbol:
                let view = NSImageView()
                view.setAccessibilityElement(false)
                addSubview(view)
                icon = view
            case .swatch: layer?.cornerRadius = 3
            case .link:
                let view = LinkButton()
                addSubview(view)
                button = view
            }
            fill()
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        func become(_ next: Word, fades: Bool) {
            let changed = next.text != word.text, restyled = next.font != word.font || next.color.light != word.color.light
            if changed, fades {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.26
                fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
                layer?.add(fade, forKey: "text")
            }
            word = next
            if changed || restyled { fill() } else if case .link(let action) = next.content { button?.onPress = action }
        }

        private func fill() {
            // `withSize` membuang lebar hurufnya, jadi judul yang diperkecil ikut menyempit.
            let font = scale == 1 ? word.font : NSFont(descriptor: word.font.fontDescriptor, size: word.font.pointSize * scale) ?? word.font
            switch word.content {
            case .text:
                label?.font = font
                label?.textColor = word.color.nsColor
                label?.stringValue = word.text
                size = NSSize(width: ceil((word.text as NSString).size(withAttributes: [.font: font]).width), height: label?.intrinsicContentSize.height ?? 0)
            case .symbol:
                icon?.image = NSImage(systemSymbolName: word.text, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: font.pointSize, weight: .bold))
                icon?.contentTintColor = word.color.nsColor
                size = icon?.image?.size ?? .zero
            case .swatch: size = NSSize(width: 12, height: 12)
            case .link(let action):
                button?.show(word.text, font, word.color.nsColor)
                button?.onPress = action
                size = button?.intrinsicContentSize ?? .zero
            }
        }

        func measure(_ scale: CGFloat) -> CGFloat {
            if scale != self.scale {
                self.scale = scale
                fill()
            }
            return size.width
        }

        func place(x: CGFloat, width: CGFloat, baseline: CGFloat) {
            // Ruang ekstra supaya kabur dan ekor huruf tidak terpotong.
            switch word.content {
            case .text:
                guard let label else { return }
                let drop = label.lastBaselineOffsetFromBottom
                frame = NSRect(x: x, y: baseline - drop, width: width, height: size.height)
                // NSTextField menyisakan 2 titik di kiri dan kanan. Kata yang muat diberi ruang lebih,
                // karena selisih sepersekian titik saja sudah membuatnya dipotong.
                label.frame = NSRect(x: -2, y: 0, width: width + (width < size.width ? 4 : 10), height: size.height)
            case .symbol:
                frame = NSRect(x: x, y: baseline + word.font.capHeight * scale / 2 - size.height / 2, width: size.width, height: size.height)
                icon?.frame = bounds
            case .swatch: frame = NSRect(x: x, y: baseline - 1, width: 12, height: 12)
            case .link:
                guard let button else { return }
                frame = NSRect(x: x, y: baseline - button.lastBaselineOffsetFromBottom, width: width, height: size.height)
                button.frame = bounds
            }
        }

        override func updateLayer() { if case .swatch = word.content { layer?.backgroundColor = word.color.nsColor.cgColor } }
        override var wantsUpdateLayer: Bool { if case .swatch = word.content { true } else { false } }

        // MARK: Gerakan

        private func ease(_ a: Float, _ b: Float, _ c: Float, _ d: Float) -> CAMediaTimingFunction { CAMediaTimingFunction(controlPoints: a, b, c, d) }

        private func animate(_ key: String, _ from: Any, _ to: Any, _ seconds: Double, after delay: Double = 0, _ curve: CAMediaTimingFunction, additive: Bool = false) {
            let motion = CABasicAnimation(keyPath: key)
            (motion.fromValue, motion.toValue, motion.duration) = (from, to, seconds)
            motion.beginTime = (layer?.convertTime(CACurrentMediaTime(), from: nil) ?? CACurrentMediaTime()) + delay
            motion.timingFunction = curve
            motion.isAdditive = additive
            // Selama menunggu giliran, keadaan awalnya sudah berlaku.
            motion.fillMode = .both
            // Gerakan bergeser boleh bertumpuk, jadi yang terputus di tengah jalan tetap mulus.
            layer?.add(motion, forKey: additive ? nil : key)
        }

        /// Kabur yang hanya terpasang selama kata bergerak.
        private func blur(_ from: Double, _ to: Double, _ seconds: Double, after delay: Double, _ curve: CAMediaTimingFunction) {
            guard let filter = CIFilter(name: "CIGaussianBlur") else { return }
            filter.name = "blur"
            filter.setValue(to, forKey: kCIInputRadiusKey)
            layerUsesCoreImageFilters = true
            layer?.masksToBounds = false
            layer?.filters = [filter]
            animate("filters.blur.inputRadius", from, to, seconds, after: delay, curve)
        }

        func glide(_ distance: CGFloat) {
            animate("position.x", distance, 0, 0.46, ease(0.3, 0, 0.1, 1), additive: true)
        }

        func enter(_ order: Double) {
            if word.isNumber { animate("opacity", 0, 1, 0.26, after: 0.09, CAMediaTimingFunction(name: .easeOut)); return }
            let delay = 0.11 + order * 0.028, curve = ease(0.16, 1, 0.3, 1)
            animate("opacity", 0, 1, 0.38, after: delay, curve)
            animate("position.y", -9, 0, 0.38, after: delay, curve, additive: true)
            blur(5, 0, 0.38, after: delay, curve)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.45) { [weak self] in self?.layer?.filters = nil }
        }

        func leave(_ order: Double) {
            let from = layer?.presentation()?.opacity ?? 1, delay = word.isNumber ? 0 : min(order, 8) * 0.014, curve = ease(0.4, 0, 1, 1)
            button?.isEnabled = false
            animate("opacity", from, 0, 0.21, after: delay, curve)
            if !word.isNumber {
                animate("position.y", 0, 7, 0.21, after: delay, curve, additive: true)
                blur(0, 4, 0.21, after: delay, curve)
            }
            layer?.opacity = 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.24) { [weak self] in self?.removeFromSuperview() }
        }
    }

    /// Tautan bergaris bawah di dalam kalimat; bisa dicapai dengan keyboard dan VoiceOver seperti tombol biasa.
    fileprivate final class LinkButton: NSButton {
        var onPress: () -> Void = {}

        init() {
            super.init(frame: .zero)
            isBordered = false
            setButtonType(.momentaryChange)
            target = self
            action = #selector(press)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        func show(_ text: String, _ font: NSFont, _ color: NSColor) {
            attributedTitle = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .underlineStyle: NSUnderlineStyle.single.rawValue])
        }
        @objc private func press() { onPress() }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}

/// Menyusun kata untuk `MorphLine` dari potongan kalimat. Spasi ditulis seperti biasa di dalam teksnya.
struct Phrase {
    private(set) var words: [MorphLine.Word] = []
    var size: CGFloat = 14
    /// Banyaknya spasi yang menunggu kata berikutnya.
    private var spaces = 0

    init(_ size: CGFloat = 14) { self.size = Lettering.size(size) }

    mutating func add(_ text: String, _ font: NSFont, _ color: Theme.Pair, slot: String? = nil, isInstant: Bool = false) {
        let blank = (" " as NSString).size(withAttributes: [.font: font]).width
        // Isi bertempat tetap tidak dipecah, supaya "4,6 GB" berganti sebagai satu kesatuan.
        let parts = slot == nil ? text.split(separator: " ", omittingEmptySubsequences: false).map(String.init) : [text]
        for (index, part) in parts.enumerated() {
            if index > 0 { spaces += 1 }
            guard !part.isEmpty else { continue }
            words.append(.init(text: part, font: font, color: color, gap: blank * CGFloat(spaces), slot: slot, isInstant: isInstant))
            spaces = 0
        }
    }
    mutating func quiet(_ text: String) { add(text, .systemFont(ofSize: size), Theme.quiet) }
    mutating func strong(_ text: String, slot: String? = nil, isInstant: Bool = false) { add(text, .systemFont(ofSize: size, weight: .bold), Theme.ink, slot: slot, isInstant: isInstant) }

    /// Angka tebal dengan satuan kecil. `slot` menjaga tempatnya saat nilainya berubah.
    mutating func amount(_ text: String, slot: String) {
        let (value, unit) = Lettering.split(text)
        add(value, .monospacedDigitSystemFont(ofSize: size, weight: .bold), Theme.ink, slot: slot)
        if !unit.isEmpty {
            words.append(.init(text: unit, font: .systemFont(ofSize: size * 0.78, weight: .medium), color: Theme.quiet, gap: unit == "%" ? 0 : 2, slot: slot + ".unit"))
        }
    }
    mutating func link(_ text: String, _ action: @escaping () -> Void) {
        words.append(.init(content: .link(action), text: text, font: .systemFont(ofSize: size, weight: .semibold), color: Theme.ink, gap: 14))
        spaces = 0
    }
    mutating func swatch() {
        words.append(.init(content: .swatch, color: Theme.focus, gap: words.isEmpty ? 0 : 14, slot: "swatch"))
        spaces = 0
    }
    mutating func symbol(_ name: String, _ size: CGFloat) {
        words.append(.init(content: .symbol, text: name, font: .systemFont(ofSize: size, weight: .bold)))
    }
    /// Kata berikutnya mulai setelah jarak yang diminta ikon atau kotak warna.
    var line: [MorphLine.Word] {
        var result = words
        for index in result.indices.dropFirst() {
            switch result[index - 1].content {
            case .symbol: result[index].gap = 11
            case .swatch: result[index].gap = 7
            default: break
            }
        }
        return result
    }
}
