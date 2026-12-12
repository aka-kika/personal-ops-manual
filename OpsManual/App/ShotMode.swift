import AppKit
import Foundation

/// The picture switch, for the README pictures (`scripts/readme-pictures.sh` takes them with
/// Cap, which cannot click): launch arguments only, read once at start, nothing in the UI,
/// never written to settings.
///
///     -shotSidebar <row>        All Documents, Recent, Inbox, Drift, Parked, MCP or a category
///     -shotPage <text>          a page's exact title; in Inbox the report line that holds the
///                               text, in Drift the row whose page title holds it
///     -shotScrollTo <heading>   the reader scrolls so this heading is at the top
///     -shotFrontmatter YES      the Frontmatter disclosure opens and the reader scrolls to it
///     -shotSearch <text>        Cmd-K opens with the text typed
///     -shotSettings <tab>       the Settings window opens on general, agents, skills or about
///     -shotWindowSize <WxH>     the main window's size in points, e.g. 1440x900
///
/// While any of them is given, the app reads and writes none of its saved results (Drift,
/// GitHub snapshot, App Store status, pins), skips the GitHub and App Store checks and the
/// What's new sheet, and the category pane leaves out every status that reads this Mac
/// (Tailscale devices, launch jobs, ports, repos). The inbox is written only when the run
/// has its own folder (`-documentsPath`). A picture run leaves the owner's settings and
/// inbox as they were. Drift still checks the pages' claims against this Mac, so the
/// pages in that folder should only name things any Mac may show (the demo manual does).
struct ShotMode: Equatable {
    var sidebar: String?
    var page: String?
    var scrollTo: String?
    var frontmatter = false
    var search: String?
    var settings: SettingsTab?
    var windowSize: CGSize?
    private(set) var isActive = false
    /// `-documentsPath` was given too: the run reads a folder of its own (the demo manual).
    private(set) var hasOwnFolder = false

    /// The inbox may be written: always outside a picture run; in one only when it was
    /// pointed at its own folder, so the owner's real _inbox/reports.md is never touched.
    var writesInbox: Bool { !isActive || hasOwnFolder }

    static let current = ShotMode(arguments: ProcessInfo.processInfo.arguments)
    static var isActive: Bool { current.isActive }

    init(arguments: [String]) {
        var values: [String: String] = [:]
        var i = 0
        while i < arguments.count {
            let arg = arguments[i]
            if arg.hasPrefix("-shot"), arg.count > 5 {
                let value = i + 1 < arguments.count ? arguments[i + 1] : ""
                values[String(arg.dropFirst(5)).lowercased()] = value
                i += 2
            } else {
                i += 1
            }
        }
        isActive = !values.isEmpty
        func text(_ key: String) -> String? {
            values[key].map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        hasOwnFolder = arguments.contains("-documentsPath")
        sidebar = text("sidebar")
        page = text("page")
        scrollTo = text("scrollto")
        frontmatter = ["yes", "true", "1"].contains(text("frontmatter")?.lowercased() ?? "")
        search = text("search")
        settings = text("settings").flatMap { SettingsTab(rawValue: $0.lowercased()) }
        if let parts = text("windowsize")?.lowercased().split(separator: "x").compactMap({ Double($0) }), parts.count == 2,
           parts[0] > 0, parts[1] > 0 {
            windowSize = CGSize(width: parts[0], height: parts[1])
        }
    }

    /// The sidebar row for `-shotSidebar`, matched without case; a category must exist.
    func sidebarSelection(categories: [String]) -> SidebarSelection? {
        guard let sidebar else { return nil }
        switch sidebar.lowercased() {
        case "all documents", "all": return .all
        case "recent": return .recent
        case "inbox": return .inbox
        case "drift": return .drift
        case "parked": return .parked
        case "mcp": return .mcp
        default:
            return categories.first { $0.caseInsensitiveCompare(sidebar) == .orderedSame }.map { .category($0) }
        }
    }

    /// The scroll anchor a reader heading carries, so `-shotScrollTo` can find it.
    static func headingAnchor(_ text: String) -> String {
        "heading:" + text.trimmingCharacters(in: .whitespaces).lowercased()
    }

    static let pageEndAnchor = "shot:page-end"

    // MARK: The window's own saved frames

    /// AppKit saves the window frame and the column widths into the app's settings as the
    /// window moves. A picture run puts the owner's back as they were when it quits (Cmd-Q,
    /// or the SIGTERM the picture script sends), so her window opens as she left it.
    @MainActor static func keepWindowFramesAsTheyWere() {
        guard isActive, let id = Bundle.main.bundleIdentifier else { return }
        let defaults = UserDefaults.standard
        let isFrameKey = { (key: String) in key.hasPrefix("NSWindow Frame") || key.hasPrefix("NSSplitView Subview Frames") }
        let before = (defaults.persistentDomain(forName: id) ?? [:]).filter { isFrameKey($0.key) }
        // Runs on the main queue only (the observer's queue and the signal source's).
        nonisolated(unsafe) let putBack = {
            var domain = defaults.persistentDomain(forName: id) ?? [:]
            for key in domain.keys where isFrameKey(key) { domain.removeValue(forKey: key) }
            for (key, value) in before { domain[key] = value }
            defaults.setPersistentDomain(domain, forName: id)
            defaults.synchronize()
        }
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in putBack() }
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            putBack()
            exit(0)
        }
        source.resume()
        sigtermSource = source
    }

    nonisolated(unsafe) private static var terminateObserver: NSObjectProtocol?
    nonisolated(unsafe) private static var sigtermSource: DispatchSourceSignal?
}
