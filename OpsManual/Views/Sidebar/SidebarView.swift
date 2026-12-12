import SwiftUI
import AppKit

struct SidebarView: View {
    @Bindable var store: DocumentStore
    @Bindable var state: AppState
    var drift: DriftMonitor
    var github: GitHubMonitor

    /// One sidebar row per category, except the two MCP categories, which share one "MCP" row.
    private enum Row: Identifiable {
        case category(String, Int)
        case mcp(Int)
        var id: String {
            switch self {
            case .category(let name, _): name
            case .mcp: "MCP"
            }
        }
    }

    private var rows: [Row] {
        var out: [Row] = []
        var mcpCount = 0
        var mcpIndex: Int?
        for cat in store.categories {
            if MCPGroups.categories.contains(cat.name) {
                mcpCount += cat.count
                if mcpIndex == nil { mcpIndex = out.count; out.append(.mcp(0)) }
            } else {
                out.append(.category(cat.name, cat.count))
            }
        }
        if let mcpIndex { out[mcpIndex] = .mcp(mcpCount) }
        return out
    }

    var body: some View {
        // Search is Cmd-K and Settings is in the app menu (Kika, 2026-11-06): no buttons here.
        // Design Ops Manual, Sidebar: rows start under the traffic lights (54), the first
        // label stands on the window's first line (72) with every column's subtitle, and
        // each icon's drawing starts on the red button's center line (26).
        ScrollView {
            VStack(alignment: .leading, spacing: OpsChrome.sidebarRowGap) {
                SidebarLabel(text: "MANUAL")
                navRow(.all, label: "All Documents", icon: .symbol("books.vertical"), count: store.activeDocuments.count)
                navRow(.recent, label: "Recent", icon: .symbol("clock.arrow.trianglehead.2.counterclockwise.rotate.90"), count: nil)
                navRow(.inbox, label: "Inbox", icon: .symbol("tray"),
                       count: store.inboxOpenCount > 0 ? store.inboxOpenCount : nil)
                    .help("Reports from readers, in _inbox/reports.md")
                    .contextMenu {
                        Button("Open in Finder") {
                            let url = store.inboxFileURL
                            let exists = FileManager.default.fileExists(atPath: url.path)
                            NSWorkspace.shared.activateFileViewerSelecting([exists ? url : url.deletingLastPathComponent()])
                        }
                    }
                navRow(.drift, label: "Drift", icon: .symbol("gauge.with.dots.needle.67percent"),
                       count: drift.driftedPages.isEmpty ? nil : drift.driftedPages.count)
                    .help("Pages whose claims no longer match this Mac")
                    .contextMenu {
                        Button("Check Now") { Task { await drift.check(DriftMonitor.pages(from: store.documents)) } }
                            .disabled(drift.isChecking)
                    }
                SidebarLabel(text: "CATEGORIES").padding(.top, 10)
                ForEach(rows) { row in
                    switch row {
                    case .mcp(let count):
                        navRow(.mcp, label: "MCP", icon: .symbol("server.rack"), count: count)
                    case .category(let name, let count):
                        if name == GitHubMatcher.category {
                            navRow(.category(name), label: name, icon: CategoryIcons.icon(for: name), count: count)
                                .contextMenu { githubMenu }
                        } else {
                            navRow(.category(name), label: name, icon: CategoryIcons.icon(for: name), count: count)
                        }
                    }
                }
                if !store.parkedDocuments.isEmpty {
                    // Parked and archived pages: one quiet row at the bottom.
                    navRow(.parked, label: "Parked", icon: .symbol("archivebox"), count: store.parkedDocuments.count)
                        .opacity(state.selection == .parked ? 1 : 0.6)
                        .padding(.top, 10)
                        .help("Pages with status parked or archived")
                }
            }
            .padding(.top, OpsChrome.sidebarTopInset)
            .padding(.bottom, 12)
            .noScrollBars()
        }
        .quietScrollBars()
        .hidesTopScrollEdgeEffect()
        .ignoresSafeArea(.container, edges: .top)
        .background(OpsTheme.sidebarCanvas)
    }

    /// Kika's words, in her order: "refresh, copy path, open github".
    @ViewBuilder
    private var githubMenu: some View {
        Button("Refresh") {
            Task {
                await github.refresh(store.documents)
                drift.setRepoResults(github.driftResults(for: store.documents))
            }
        }
        .disabled(github.isRefreshing)
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(store.folder.path, forType: .string)
        }
        Button("Open on GitHub") {
            let login = github.snapshot.login ?? ""
            if let url = URL(string: "https://github.com/\(login)") { NSWorkspace.shared.open(url) }
        }
    }

    private func navRow(_ target: SidebarSelection, label: String, icon: CategoryIcons.Icon, count: Int?) -> some View {
        SidebarRow(label: label, icon: icon, count: count, selected: state.selection == target) {
            state.select(target)
        }
    }
}

/// A small label in capitals over a group of rows: 10.5 semibold, at x 16; the first one
/// stands on the window's first line (72).
private struct SidebarLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(OpsTheme.sectionLabelFont)
            .tracking(0.5)
            .foregroundStyle(OpsTheme.faint)
            .padding(.top, OpsChrome.sidebarLabelTop)
            .frame(height: OpsChrome.sidebarRowHeight, alignment: .top)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, OpsChrome.sidebarLabelX)
            .accessibilityAddTraits(.isHeader)
    }
}

/// One sidebar row: 28 high, inset 10 from the column's edges, its icon's drawing on the
/// red button's center line, the open row in the accent.
private struct SidebarRow: View {
    let label: String
    let icon: CategoryIcons.Icon
    let count: Int?
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                iconView
                    .frame(width: 18, alignment: .leading)
                    .foregroundStyle(selected ? OpsTheme.link : OpsTheme.muted)
                Text(label)
                    .font(.system(size: 12.5, weight: selected ? .medium : .regular))
                    .foregroundStyle(selected ? OpsTheme.link : OpsTheme.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let count {
                    Text("\(count)")
                        .font(OpsTheme.metaFont)
                        .monospacedDigit()
                        .foregroundStyle(selected ? OpsTheme.link.opacity(0.7) : OpsTheme.faint)
                }
            }
            .padding(.leading, OpsChrome.trafficLightCenterX - OpsChrome.sidebarRowInset)
            .padding(.trailing, 8)
            .frame(height: OpsChrome.sidebarRowHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(selected ? OpsTheme.selection : hover ? OpsTheme.soft : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .padding(.horizontal, OpsChrome.sidebarRowInset)
        .onHover { hover = $0 }
    }

    @ViewBuilder
    private var iconView: some View {
        switch icon {
        case .symbol(let name):
            Image(systemName: name)
                .font(OpsTheme.sidebarIcon)
                .padding(.leading, -SymbolInk.leadingGap(name, pointSize: OpsTheme.iconSize, weight: .light))
        case .asset(let name):
            Image(name).renderingMode(.template).resizable().interpolation(.high)
                .scaledToFit()
                .frame(width: 14, height: 14)
        }
    }
}

/// The two MCP categories shown as one sidebar row (Kika, 2026-11-06). The categories
/// stay as they are on disk; the group comes from each page's category.
enum MCPGroups {
    static let mine = "MCP (mine)"
    static let thirdParty = "MCP (third-party)"
    static let categories: Set<String> = [mine, thirdParty]
}
