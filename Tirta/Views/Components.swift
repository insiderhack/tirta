import SwiftUI

/// Tautan setinggi satu baris tulisan terlalu tipis untuk diklik. Daerah kliknya diperluas ke atas dan ke bawah, lalu pemakainya
/// memotong ruang tambahan itu lagi dari tata letak, jadi gambarnya tidak berubah.
enum Roomy { static let extra: CGFloat = 5 }

extension View {
    func roomy() -> some View { padding(.vertical, Roomy.extra).contentShape(Rectangle()) }
}

/// Memberi tahu apakah jendela benar-benar terlihat (tidak ditutup, diminimalkan, atau tertutup jendela lain).
struct VisibilityReader: NSViewRepresentable {
    var onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackerView { TrackerView(onChange: onChange) }
    func updateNSView(_ view: TrackerView, context: Context) {}

    final class TrackerView: NSView {
        private let onChange: (Bool) -> Void

        init(onChange: @escaping (Bool) -> Void) {
            self.onChange = onChange
            super.init(frame: .zero)
        }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            if let window {
                NotificationCenter.default.addObserver(self, selector: #selector(report),
                                                       name: NSWindow.didChangeOcclusionStateNotification, object: window)
            }
            // Ditunda agar tidak mengubah state di tengah update SwiftUI.
            DispatchQueue.main.async { [weak self] in self?.report() }
        }

        @objc private func report() { onChange(window?.occlusionState.contains(.visible) ?? false) }
    }
}
