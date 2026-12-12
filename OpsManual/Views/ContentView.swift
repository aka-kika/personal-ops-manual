import SwiftUI
import AppKit

struct ContentView: View {
    @Bindable var store: DocumentStore
    @Bindable var state: AppState
    var drift: DriftMonitor
    var github: GitHubMonitor
    var live: LiveStatusMonitor
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        NavigationSplitView(columnVisibility: Binding(
            get: { state.sidebarShown ? .all : .doubleColumn },
            set: { state.sidebarShown = $0 != .doubleColumn && $0 != .detailOnly }
        )) {
            SidebarView(store: store, state: state, drift: drift, github: github)
                .titleBarColumn()
                // The window's own toggle stands at 110.5 (below), not the system's.
                .toolbar(removing: .sidebarToggle)
                // One straight line to the list, the same as between list and reader
                // (Kika: "not framed but with a divider straight line").
                .overlay(alignment: .trailing) { columnDivider }
                // Last, so the split view reads it from the column's own root.
                .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 320)
        } content: {
            contentColumn
            // 280: two-word titles fit beside the date (macOS 27 opens the list at its minimum).
            .navigationSplitViewColumnWidth(min: 280, ideal: 300, max: 460)
            .titleBarColumn()
        } detail: { detailColumn }
        .navigationSplitViewStyle(.balanced)
        .background(OpsTheme.canvas)
        .background(MainWindowChromeConfigurator())
        .background(TitlebarOverlayGuard(dismiss: state.isSearchPresented ? { state.isSearchPresented = false } : nil))
        .frame(minWidth: 900, minHeight: 560)
        .overlay(alignment: .topLeading) {
            // Design Ops Manual, Sidebar: on the window, not the sidebar, so it stays put
            // when the sidebar closes; 38.5 after the green button's center.
            SidebarToggle {
                withAnimation(.easeOut(duration: 0.2)) {
                    state.sidebarShown.toggle()
                }
            }
            .position(x: 110.5, y: 26)
            .ignoresSafeArea()
        }
        .overlay {
            // A floating palette instead of a sheet: a click outside closes it, Escape too.
            if state.isSearchPresented {
                ZStack {
                    Color.black.opacity(0.18)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { state.isSearchPresented = false }
                    // In the middle of the window, both ways (Command palette rule).
                    SearchPalette(store: store, state: state)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(OpsTheme.separator))
                        .shadow(color: .black.opacity(0.3), radius: 24, y: 8)
                    // Esc closes it wherever the focus is.
                    Button("Close Search") { state.isSearchPresented = false }
                        .keyboardShortcut(.cancelAction)
                        .opacity(0)
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.12), value: state.isSearchPresented)
        .task {
            // Under unit tests the app is only the tests' host: no checks, no sheet, and
            // nothing written to the real settings (What's new would count as seen).
            guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
            // Picture switch: Drift still checks (nothing saved), no GitHub, no What's new.
            if ShotMode.isActive {
                drift.startSchedule { [store] in DriftMonitor.pages(from: store.documents) }
                await applyShot(ShotMode.current)
                return
            }
            drift.startSchedule { [store] in DriftMonitor.pages(from: store.documents) }
            github.startSchedule(documents: { [store] in store.documents }, interval: { [drift] in drift.interval })
            if WhatsNew.shouldShow() { state.whatsNew = WhatsNew.notes(for: WhatsNew.currentVersion) }
        }
        .onChange(of: state.selection) { _, selection in
            // Opening Drift checks right away (the timer only covers the rest of the day).
            if selection == .drift { Task { await drift.check(DriftMonitor.pages(from: store.documents)) } }
        }
        .onChange(of: store.documents) { _, docs in
            drift.prune(keeping: Set(docs.filter { !$0.checks.isEmpty && !$0.isParked }.map(\.id)))
            drift.setRepoResults(github.driftResults(for: docs))
        }
        .onChange(of: github.snapshot.refreshedAt) { _, _ in
            drift.setRepoResults(github.driftResults(for: store.documents))
            let sections = InboxSync.sections(checks: drift.checkResults, repo: drift.repoResults, githubRead: github.remoteKnown,
                                                 folderRead: store.loadError == nil)
            syncInbox(github: sections.github, mac: sections.mac)
        }
        .onChange(of: drift.lastChecked) { _, _ in
            let sections = InboxSync.sections(checks: drift.checkResults, repo: drift.repoResults, githubRead: false,
                                                 folderRead: store.loadError == nil)
            syncInbox(github: sections.github, mac: sections.mac)
        }
        .sheet(isPresented: Binding(get: { state.whatsNew != nil }, set: { if !$0 { state.whatsNew = nil; WhatsNew.markSeen() } })) {
            WhatsNewSheet(appName: "Personal Ops Manual", lines: state.whatsNew ?? []) {
                state.whatsNew = nil
                WhatsNew.markSeen()
            }
        }
    }

    /// What is out of date goes into the inbox by itself (never under unit tests).
    private func syncInbox(github: [InboxSync.Finding]?, mac: [InboxSync.Finding]?) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        // A picture run writes only the inbox of the folder it was given (-documentsPath).
        guard ShotMode.current.writesInbox else { return }
        // A folder that could not be read gives no pages: nothing in the inbox can be judged.
        guard store.loadError == nil else { return }
        do {
            try InboxSync.write(github: github, mac: mac, inboxURL: store.inboxFileURL)
            store.inboxWriteError = nil
        } catch {
            store.inboxWriteError = error.localizedDescription
        }
        store.load()
    }

    @ViewBuilder
    private var contentColumn: some View {
        switch state.selection {
        case .drift: DriftListView(store: store, state: state, drift: drift)
        case .inbox: InboxListView(store: store, state: state)
        case .mcp: MCPListView(store: store, state: state)
        case .category(GitHubMatcher.category): GitHubListView(store: store, state: state, github: github)
        default: DocumentListView(store: store, state: state)
        }
    }

    /// The sidebar has no divider of its own (macOS 26 and later lay the list under it), so
    /// it draws the line on its trailing edge, in the color the system uses between the
    /// list and the reader: every column boundary looks the same.
    /// Sets the window up for one README picture from the -shot… launch arguments (ShotMode).
    private func applyShot(_ shot: ShotMode) async {
        NSApp.activate()
        if let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) {
            if let size = shot.windowSize {
                let top = window.frame.maxY
                window.setFrame(NSRect(x: window.frame.minX, y: top - size.height, width: size.width, height: size.height), display: true)
            }
            window.makeKeyAndOrderFront(nil)
        }
        if let target = shot.sidebarSelection(categories: store.categories.map(\.name)) {
            state.select(target)
        }
        if let page = shot.page {
            switch state.selection {
            case .inbox:
                state.inboxReportID = store.inboxReports.first { $0.line.localizedCaseInsensitiveContains(page) }?.id
            case .drift:
                // The check runs as Drift opens; wait for its rows (up to 20 s).
                for _ in 0..<80 {
                    if let row = drift.driftedPages.first(where: { $0.title.localizedCaseInsensitiveContains(page) }) {
                        state.driftPageID = row.id
                        break
                    }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            default:
                let match = { (doc: OpsDocument) in doc.title.caseInsensitiveCompare(page) == .orderedSame }
                state.selectedDocID = (state.visibleDocuments(in: store).first(where: match) ?? store.documents.first(where: match))?.id
            }
        }
        if shot.search != nil { state.isSearchPresented = true }
        if shot.settings != nil { openSettings() }
        // Once more when everything has settled: an inactive window records grey traffic lights.
        try? await Task.sleep(for: .milliseconds(800))
        NSApp.activate()
    }

    private var columnDivider: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: 1)
            .frame(maxHeight: .infinity)
            .ignoresSafeArea()
    }

    @ViewBuilder
    private var detailColumn: some View {
        if state.selection == .drift && state.selectedDocID == nil {
            DriftDetailView(store: store, state: state, drift: drift, github: github).titleBarColumn()
        } else if state.selection == .inbox && state.selectedDocID == nil {
            InboxDetailView(store: store, state: state).titleBarColumn()
        } else if let id = state.selectedDocID, let doc = store.document(id: id) {
            ReaderView(doc: doc, store: store, state: state, github: github).titleBarColumn()
        } else if state.selection == .mcp {
            CategoryPaneView(title: "MCP", categories: MCPGroups.categories, store: store, state: state,
                             drift: drift, github: github, live: live).titleBarColumn()
        } else if case .category(let name) = state.selection {
            CategoryPaneView(title: name, categories: [name], store: store, state: state,
                             drift: drift, github: github, live: live).titleBarColumn()
        } else {
            EmptyState(text: "Select a document").titleBarColumn()
        }
    }

}
