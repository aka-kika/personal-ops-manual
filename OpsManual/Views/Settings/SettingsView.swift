import SwiftUI
import AppKit
import ServiceManagement

/// Settings as the Design Ops Manual draws it for every app of Kika's: one window of one
/// size (480 x 540) for every tab, the traffic lights at 26, 26 like the main window, a
/// strip of icon-over-name tabs (General first, About last), and the open pane under it.
struct SettingsView: View {
    @Bindable var store: DocumentStore
    @State private var tab = SettingsTab.general

    var body: some View {
        VStack(spacing: 0) {
            SettingsStrip(selection: $tab)
            Group {
                switch tab {
                case .general: GeneralPane(store: store)
                case .agents: AgentsPane()
                case .skills: SkillsPane()
                case .about: AboutPane()
                }
            }
            .frame(height: SettingsMetrics.paneHeight)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(.container, edges: .top)
        // macOS measures a window's content under its toolbar; the strip runs up into the
        // toolbar's band, so the content is that much shorter than the window.
        .frame(width: SettingsMetrics.width,
               height: SettingsMetrics.paneHeight + SettingsMetrics.stripHeight - SettingsMetrics.toolbarHeight)
        .background(SettingsWindowChrome())
        .toolbar(removing: .title)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .foregroundStyle(OpsTheme.text)
        .tint(OpsTheme.accent)
    }
}

enum SettingsMetrics {
    static let width: CGFloat = 480
    static let paneHeight: CGFloat = 440
    static let stripHeight: CGFloat = 100
    static let toolbarHeight: CGFloat = 52
    static let rowHeight: CGFloat = 44
    static let sideInset: CGFloat = 28
    static let tabWidth: CGFloat = 72
    static let tabHeight: CGFloat = 44
    static let tabGap: CGFloat = 4
    static let tabsTop: CGFloat = 48
    static let titleCenterY: CGFloat = 26
}

/// The Settings tabs. General first, About last; Agents and Skills between.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, agents, skills, about

    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: "General"
        case .agents: "Agents"
        case .skills: "Skills"
        case .about: "About"
        }
    }
    /// By meaning, from the manual's symbol list (no sparkles: Kika, 2026-12-12).
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .agents: "point.3.connected.trianglepath.dotted"
        case .skills: "text.page"
        case .about: "info.circle"
        }
    }
}

/// The band across the top: the open pane's name on the traffic lights' row, then one tab
/// per pane, the open one on a soft grey fill (never the accent), then a hairline.
struct SettingsStrip: View {
    @Binding var selection: SettingsTab

    var body: some View {
        VStack(spacing: 0) {
            Text(selection.title)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(OpsTheme.ink)
                .frame(height: SettingsMetrics.titleCenterY * 2)
            HStack(spacing: SettingsMetrics.tabGap) {
                ForEach(SettingsTab.allCases) { tab in
                    SettingsTabButton(tab: tab, open: tab == selection) { selection = tab }
                }
            }
            .padding(.top, SettingsMetrics.tabsTop - SettingsMetrics.titleCenterY * 2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: SettingsMetrics.stripHeight)
        .background(OpsTheme.sidebarCanvas)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

private struct SettingsTabButton: View {
    let tab: SettingsTab
    let open: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                // One step thicker than a row icon: a tab is a control.
                Image(systemName: tab.symbol)
                    .font(.system(size: 16, weight: .regular))
                    .frame(height: 18)
                Text(tab.title).font(.system(size: 11))
            }
            .foregroundStyle(open ? OpsTheme.ink : OpsTheme.muted)
            .frame(width: SettingsMetrics.tabWidth, height: SettingsMetrics.tabHeight)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(open ? OpsTheme.ink.opacity(0.085) : hover ? OpsTheme.ink.opacity(0.05) : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(open ? [.isSelected] : [])
        .help(tab.title)
    }
}

/// The Settings window as the main one: an empty unified toolbar, so macOS puts the traffic
/// lights at 26, 26, and no title.
private struct SettingsWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = ChromeView()
        DispatchQueue.main.async { Self.configure(view.window) }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        DispatchQueue.main.async { Self.configure(view.window) }
    }

    private final class ChromeView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            SettingsWindowChrome.configure(window)
        }
    }

    @MainActor
    static func configure(_ window: NSWindow?) {
        guard let window else { return }
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = OpsTheme.nsPaper
        if window.toolbar == nil {
            let toolbar = NSToolbar(identifier: "settings")
            toolbar.displayMode = .iconOnly
            window.toolbar = toolbar
        }
        window.toolbarStyle = .unified
    }
}

/// A one-point line in the theme's line color.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(OpsTheme.separator).frame(height: 1)
    }
}

/// A small label in capitals over a group: 10.5 semibold.
private struct PaneLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(OpsTheme.sectionLabelFont)
            .tracking(0.5)
            .foregroundStyle(OpsTheme.faint)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A row of a pane: the label on the left, the control on the right, 44 high.
private struct PaneRow<Control: View>: View {
    let label: String
    @ViewBuilder var control: () -> Control

    var body: some View {
        HStack {
            Text(label).font(.system(size: 12.5))
            Spacer(minLength: 16)
            control()
        }
        .frame(height: SettingsMetrics.rowHeight)
    }
}

/// A small flat button on a soft grey fill, brighter under the pointer.
struct PaneButton: View {
    var title: String
    var enabled = true
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(enabled ? OpsTheme.text : OpsTheme.faint)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(OpsTheme.ink.opacity(hover && enabled ? 0.13 : 0.085))
                )
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(!enabled)
        .onHover { hover = $0 }
        .accessibilityLabel(title)
    }
}

// MARK: - General

/// The same three rows as every app (Open at login, Appearance, Show scroll bars), then the
/// manual's own: its pages folder, the frontmatter view, and how often Drift checks.
private struct GeneralPane: View {
    @Bindable var store: DocumentStore
    @AppStorage(AppSettings.appearanceKey) private var appearanceRaw = AppearancePreference.system.rawValue
    @AppStorage(AppSettings.documentsPathKey) private var documentsPath = ""
    @AppStorage(AppSettings.showYAMLKey) private var showYAML = false
    @AppStorage(ScrollBarsSetting.key) private var showScrollBars = false
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginNote: String?

    private var path: String { documentsPath.isEmpty ? AppSettings.defaultDocumentsPath : documentsPath }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PaneRow(label: "Open at login") {
                Toggle("Open at login", isOn: Binding(get: { openAtLogin }, set: setOpenAtLogin))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if let loginNote {
                Text(loginNote).font(OpsTheme.metaFont).foregroundStyle(OpsTheme.faint).padding(.bottom, 8)
            }
            Hairline()
            PaneRow(label: "Appearance") {
                Picker("Appearance", selection: $appearanceRaw) {
                    Text("Dark").tag(AppearancePreference.dark.rawValue)
                    Text("Light").tag(AppearancePreference.light.rawValue)
                    Text("System").tag(AppearancePreference.system.rawValue)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            Hairline()
            PaneRow(label: "Show scroll bars") {
                Toggle("Show scroll bars", isOn: $showScrollBars)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }

            PaneLabel(text: "Pages").padding(.top, 20).padding(.bottom, 2)
            PaneRow(label: "Folder") {
                HStack(spacing: 8) {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([store.folder])
                    } label: {
                        Text(Self.short(path))
                            .font(.system(size: 12))
                            .foregroundStyle(folderExists ? OpsTheme.muted : OpsTheme.peach)
                            .lineLimit(1).truncationMode(.middle)
                    }
                    .buttonStyle(.plain)
                    .help(folderExists ? "Show in Finder: \(path)" : "Folder not found: \(path)")
                    PaneButton(title: "Choose\u{2026}", action: chooseFolder)
                }
            }
            Hairline()
            PaneRow(label: "Frontmatter as raw YAML") {
                Toggle("Frontmatter as raw YAML", isOn: $showYAML)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Hairline()
            PaneRow(label: "Check pages") { DriftIntervalSlider() }
            Text("Drift compares each page's checks: lines with this Mac and never edits a page. Opening Drift checks right away.")
                .font(OpsTheme.metaFont)
                .foregroundStyle(OpsTheme.faint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.sideInset)
        .padding(.top, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(OpsTheme.paper)
        .onChange(of: documentsPath) { _, value in
            store.setFolder(URL(fileURLWithPath: value.isEmpty ? AppSettings.defaultDocumentsPath : value))
        }
    }

    /// `~/Documents/Personal Ops Manual`
    static func short(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private var folderExists: Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory) && isDirectory.boolValue
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = store.folder
        if panel.runModal() == .OK, let url = panel.url { documentsPath = url.path }
    }

    private func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginNote = nil
        } catch {
            loginNote = "macOS did not change it: \(error.localizedDescription)"
        }
        openAtLogin = SMAppService.mainApp.status == .enabled
    }
}

// MARK: - Skills

/// The three files the app hands out, First setup first (Kika, 2026-12-12: "the first setup
/// skill need to be first"). Each: its name, one line on who it is for, Copy and Save.
private struct SkillsPane: View {
    @State private var status = ""

    private struct Item: Identifiable {
        let id: String
        let title: String
        let file: String
        let about: String
    }

    private let items = [
        Item(id: "first", title: "First setup", file: "FIRST-SETUP.md",
             about: "How to stand the manual up on a new machine and gather the setup into pages. Hand it to the agent doing the install."),
        Item(id: "reader", title: "Reader skill", file: "SKILL.md",
             about: "For every agent that reads the manual through the MCP. It also covers the inbox: an agent that changes something files a report, and the operator applies it."),
        Item(id: "operator", title: "Operator skill", file: "OPERATOR.md",
             about: "For the one agent allowed to create, edit and delete pages. Install it only in that agent's skills folder."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Hairline() }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(item.title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(OpsTheme.ink)
                        Text(item.file).font(.system(size: 11, design: .monospaced)).foregroundStyle(OpsTheme.faint)
                        Spacer(minLength: 12)
                        PaneButton(title: "Copy") { copy(item) }
                        PaneButton(title: "Save\u{2026}") { save(item) }
                    }
                    Text(item.about)
                        .font(OpsTheme.metaFont)
                        .foregroundStyle(OpsTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 14)
            }
            if !status.isEmpty {
                Text(status)
                    .font(OpsTheme.metaFont)
                    .foregroundStyle(OpsTheme.faint)
                    .textSelection(.enabled)
                    .lineLimit(2).truncationMode(.middle)
                    .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.sideInset)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(OpsTheme.paper)
    }

    private func text(_ item: Item) -> String {
        let name = (item.file as NSString).deletingPathExtension
        return Bundle.main.url(forResource: name, withExtension: "md", subdirectory: "skill")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }

    private func copy(_ item: Item) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text(item), forType: .string)
        status = "Copied \(item.file)."
    }

    private func save(_ item: Item) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = item.file
        if panel.runModal() == .OK, let url = panel.url {
            do { try text(item).write(to: url, atomically: true, encoding: .utf8); status = "Saved to \(url.path)" }
            catch { status = error.localizedDescription }
        }
    }
}

// MARK: - About

/// The credit rule: the icon, the name, the version, one line, Made by Kika, her three
/// links as icons only, the copyright line.
private struct AboutPane: View {
    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? "Version \(short)" : "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Straight from the bundle: NSApp.applicationIconImage goes through the
            // system icon cache, which can still hold an older icon.
            Image(nsImage: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)
                .accessibilityHidden(true)
            Text("Personal Ops Manual")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(OpsTheme.ink)
                .padding(.top, 10)
            Text(version)
                .font(.system(size: 12)).monospacedDigit()
                .foregroundStyle(OpsTheme.faint)
                .padding(.top, 3)
            Text("Every machine, service and agent, written down once.")
                .font(.system(size: 12.5))
                .foregroundStyle(OpsTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.top, 10)
            Text("Made by Kika")
                .font(.system(size: 11, weight: .semibold))
                .textCase(.uppercase)
                .tracking(0.6)
                .foregroundStyle(OpsTheme.faint)
                .padding(.top, 22)
            HStack(spacing: 12) {
                SocialLink(mark: .symbol("globe"), name: "akakika.com", url: "https://akakika.com")
                SocialLink(mark: .asset("brand-x"), name: "X, @akakikaaa", url: "https://x.com/akakikaaa")
                SocialLink(mark: .asset("brand-github"), name: "GitHub, aka-kika", url: "https://github.com/aka-kika")
            }
            .padding(.top, 10)
            Text("\u{00A9} 2026 AKAKIKA.COM")
                .font(.system(size: 10))
                .tracking(0.4)
                .foregroundStyle(OpsTheme.faint)
                .padding(.top, 18)
        }
        .padding(.horizontal, SettingsMetrics.sideInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsTheme.paper)
    }
}

/// One of her links: the mark (18) in a rounded square (40, corners 10), brighter under the pointer.
private struct SocialLink: View {
    enum Mark { case symbol(String), asset(String) }
    let mark: Mark
    let name: String
    let url: String
    @State private var hover = false

    var body: some View {
        Button {
            if let url = URL(string: url) { NSWorkspace.shared.open(url) }
        } label: {
            markView
                .frame(width: 18, height: 18)
                .foregroundStyle(hover ? OpsTheme.ink : OpsTheme.muted)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(OpsTheme.ink.opacity(hover ? 0.13 : 0.085)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hover = $0 }
        .help(name)
        .accessibilityLabel(name)
    }

    @ViewBuilder
    private var markView: some View {
        switch mark {
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 16, weight: .regular))
        case .asset(let name):
            Image(name).renderingMode(.template).resizable().interpolation(.high).scaledToFit()
        }
    }
}


/// How often Drift checks by itself: the same kind of slider as mcpock's "Check servers".
/// Dots for the stops, the stop's name beside it, Manual at the right end. The knob
/// follows the pointer and snaps to the nearest stop on release, which is when it saves.
private struct DriftIntervalSlider: View {
    @AppStorage(AppSettings.driftIntervalKey) private var intervalRaw = DriftInterval.default.rawValue
    @State private var dragPosition: Double?
    @State private var isDragging = false

    private var stored: DriftInterval { DriftInterval.fromStored(intervalRaw) }
    private var shown: DriftInterval { dragPosition.map(DriftInterval.nearest(toSliderPosition:)) ?? stored }

    var body: some View {
        let stops = Double(DriftInterval.allCases.count - 1)
        HStack(spacing: 10) {
            Slider(
                value: Binding(
                    get: { dragPosition ?? Double(stored.sliderIndex) },
                    set: { moved(to: $0) }),
                in: 0...stops,
                label: { Text("Check pages") },
                ticks: {
                    SliderTickContentForEach(DriftInterval.allCases.map { Double($0.sliderIndex) }, id: \.self) { position in
                        SliderTick(position)
                    }
                },
                onEditingChanged: { editing in
                    isDragging = editing
                    if !editing, let position = dragPosition {
                        save(DriftInterval.nearest(toSliderPosition: position))
                        withAnimation(.easeOut(duration: 0.15)) { dragPosition = nil }
                    }
                })
                .labelsHidden()
                .tint(.secondary)
                .frame(width: 180)
                .accessibilityValue(shown.title)
            Text(shown.title)
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
        .fixedSize()
    }

    /// A drag only moves the knob; keyboard and VoiceOver steps move one whole stop and save.
    private func moved(to position: Double) {
        if isDragging || NSEvent.pressedMouseButtons & 1 != 0 {
            dragPosition = position
            return
        }
        dragPosition = nil
        save(DriftInterval.stepped(from: stored, toward: position))
    }

    private func save(_ stop: DriftInterval) {
        if stop.rawValue != intervalRaw { intervalRaw = stop.rawValue }
    }
}
