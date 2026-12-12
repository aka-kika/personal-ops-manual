import AppKit
import SwiftUI

/// Scroll bars are hidden everywhere (Design Ops Manual, Scroll bars: standard hidden);
/// Settings > General > Show scroll bars brings them back. Kika, 2026-12-12: "hide all
/// scroll bars [toggle hide unhide in settings]".
enum ScrollBarsSetting {
    static let key = "showScrollBars"
}

/// Turns the scroll bars of the surrounding AppKit scroll view off, next to
/// `.scrollIndicators(.never)`, so none shows even on a Mac set to always show them
/// (a mouse instead of a trackpad). Goes inside the scroll view's content.
struct NoScrollBars: NSViewRepresentable {
    @AppStorage(ScrollBarsSetting.key) private var show = false

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async { apply(view) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { apply(view) }
    }

    private func apply(_ view: NSView) {
        guard let scroll = view.enclosingScrollView else { return }
        scroll.hasVerticalScroller = show
        scroll.hasHorizontalScroller = false
    }
}

/// Hides a scroll view's bars, or shows them when the Settings switch is on. It goes on
/// the scroll view; `NoScrollBars` goes inside it.
struct QuietScrollBars: ViewModifier {
    @AppStorage(ScrollBarsSetting.key) private var show = false

    func body(content: Content) -> some View {
        content.scrollIndicators(show ? .automatic : .never)
    }
}

extension View {
    /// The manual's pair in one call: on a `ScrollView`, with its content inside.
    func quietScrollBars() -> some View { modifier(QuietScrollBars()) }
    /// Inside a scroll view's content.
    func noScrollBars() -> some View { background(NoScrollBars()) }
}
