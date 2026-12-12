import AppKit
import SwiftUI

enum OpsChrome {
    /// The traffic lights' row: an empty unified toolbar, so macOS puts the buttons at
    /// 26, 26 (Design Ops Manual, Traffic lights). Column titles sit on this row.
    static let titleRowHeight: CGFloat = 52
    /// The click router under the title bar covers the same row.
    static let columnHeaderHeight: CGFloat = titleRowHeight
    /// Where a column's content starts (Titles: content.top).
    static let contentTop: CGFloat = 84
    /// The window's first line: subtitles and the sidebar's first label stand on it.
    static let firstBaseline: CGFloat = 72
    /// How far below the title row a 12.5 pt subtitle starts so it stands on that line.
    @MainActor static let subtitleTop: CGFloat = firstBaseline - titleRowHeight - NSFont.systemFont(ofSize: 12.5).ascender
    /// The sidebar's rows start below the traffic lights (Sidebar: content.topInset).
    static let sidebarTopInset: CGFloat = 54
    /// The red button's center from the window's left edge: sidebar icons start on it.
    static let trafficLightCenterX: CGFloat = 26
    static let sidebarRowInset: CGFloat = 10
    static let sidebarRowHeight: CGFloat = 28
    static let sidebarRowGap: CGFloat = 2
    /// Sidebar labels start at x 16; the first one stands on the first line (72).
    static let sidebarLabelX: CGFloat = 16
    @MainActor static let sidebarLabelTop: CGFloat = firstBaseline - sidebarTopInset - NSFont.systemFont(ofSize: 10.5, weight: .semibold).ascender
    static let columnHeaderHorizontalPadding: CGFloat = 16
    /// Clear traffic lights on the leftmost column.
    static let trafficLightHeaderInset: CGFloat = 64
    static let chromeIconSize: CGFloat = 13.5
    static let chromeButtonSize: CGFloat = 24
}

/// Quiet header icon button (reshelf sizing). Clicks under a merged title bar
/// need the reshelf click router — see Docs/HANDOFF_TITLEBAR_CLICKS.md (Fable).
struct HeaderChromeButton: View {
    let systemImage: String
    var help: String = ""
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: OpsChrome.chromeIconSize, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: OpsChrome.chromeButtonSize, height: OpsChrome.chromeButtonSize)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(isHovering ? 0.08 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(help)
        .accessibilityLabel(help.isEmpty ? systemImage : help)
        .titlebarClickable(action: action)
    }
}

/// The sidebar's toggle on the traffic lights' row: sidebar.left, 13.5 light, no frame,
/// dim (0.46) and a little brighter under the pointer (0.72). Design Ops Manual, Icons.
struct SidebarToggle: View {
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "sidebar.left")
                .font(.system(size: 13.5, weight: .light))
                .foregroundStyle(OpsTheme.ink.opacity(hover ? 0.72 : 0.46))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
        .help("Show or hide the sidebar (⌃⌘S)")
        .accessibilityLabel("Toggle Sidebar")
        .titlebarClickable(action: action)
    }
}

/// Applies reshelf-style transparent title bar and continuously hides the system
/// glass strip that otherwise sits on top of column headers.
struct MainWindowChromeConfigurator: NSViewRepresentable {
    final class ChromeView: NSView {
        nonisolated(unsafe) private var windowTokens: [NSObjectProtocol] = []

        deinit {
            windowTokens.forEach(NotificationCenter.default.removeObserver)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            windowTokens.forEach(NotificationCenter.default.removeObserver)
            windowTokens = []
            guard let window else { return }

            Task { @MainActor in
                OpsWindowChrome.apply(to: window)
            }

            // AppKit recreates title-bar glass lazily — re-hide on every draw.
            // SwiftUI toolbar rebuilds can also drop the click-router accessory,
            // so re-assert it here too (cheap contains check inside).
            // An empty unified toolbar stays on the window, so macOS keeps the
            // traffic lights at 26, 26; its glass is hidden below.
            let token = NotificationCenter.default.addObserver(
                forName: NSWindow.didUpdateNotification,
                object: window,
                queue: .main
            ) { [weak window] _ in
                guard let window else { return }
                Task { @MainActor in
                    OpsWindowChrome.ensureToolbar(in: window)
                    OpsWindowChrome.hideTitlebarBackdrops(in: window)
                    OpsWindowChrome.installTitlebarClickRouter(in: window)
                }
            }
            windowTokens.append(token)

            DispatchQueue.main.async {
                Task { @MainActor in
                    OpsWindowChrome.apply(to: window)
                }
            }
        }
    }

    func makeNSView(context: Context) -> NSView {
        ChromeView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

extension View {
    /// Deployment target is macOS 26.0, so the API is always available here —
    /// no `#available` guard needed (the file this was adapted from targets an earlier minimum).
    func hidesTopScrollEdgeEffect() -> some View {
        scrollEdgeEffectHidden(true, for: .top)
    }

    /// Column lays out from the window top edge (under traffic lights).
    func titleBarColumn() -> some View {
        ignoresSafeArea(.container, edges: .top)
            .hidesTopScrollEdgeEffect()
    }
}

