import SwiftUI
import AppKit

@main
struct OpsManualApp: App {
    @State private var store: DocumentStore
    @State private var state = AppState()
    @State private var drift = DriftMonitor()
    @State private var github = GitHubMonitor()
    @State private var live = LiveStatusMonitor()
    @AppStorage(AppSettings.appearanceKey) private var appearanceRaw = AppearancePreference.system.rawValue

    init() {
        // First, before SwiftUI loads anything: room for plenty of open files (see OpenFileLimit).
        OpenFileLimit.raise()
        // Picture switch (-shot… arguments): the owner's window frames stay as they were.
        ShotMode.keepWindowFramesAsTheyWere()
        // `--check` / `check`: the daily check without a window, then exit.
        if HeadlessCheck.isRequested { exit(HeadlessCheck.run()) }
        // Set the Dock tile from the bundle so a stale system icon cache can never show an old icon.
        if let icon = NSImage(named: "AppIcon") { NSApplication.shared.applicationIconImage = icon }
        _store = State(initialValue: DocumentStore(folder: AppSettings.documentsURL))
    }

    var body: some Scene {
        WindowGroup {
            ContentView(store: store, state: state, drift: drift, github: github, live: live)
                // Linen & Ink: body text is the ink at 0.85 (never pure white), the accent its blue.
                .foregroundStyle(OpsTheme.text)
                .tint(OpsTheme.accent)
                .preferredColorScheme((AppearancePreference(rawValue: appearanceRaw) ?? .system).colorScheme)
        }
        // A real, empty unified toolbar: macOS places the traffic lights at 26, 26.
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1180, height: 720)
        .commands { OpsCommands(state: state, store: store, drift: drift, live: live) }

        Settings {
            SettingsView(store: store)
                .preferredColorScheme((AppearancePreference(rawValue: appearanceRaw) ?? .system).colorScheme)
        }
    }
}
