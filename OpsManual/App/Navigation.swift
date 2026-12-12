import Foundation

// Where the window can be: plain values with no view code, so the tests that run without
// the app (OpsManualLogicTests) can use them too.

/// The sidebar row that is picked.
enum SidebarSelection: Hashable {
    case all, recent, inbox, drift, parked, mcp, category(String)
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
