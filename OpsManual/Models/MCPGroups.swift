import Foundation

/// The two MCP categories shown as one sidebar row (Kika, 2026-11-06). The categories
/// stay as they are on disk; the group comes from each page's category.
enum MCPGroups {
    static let mine = "MCP (mine)"
    static let thirdParty = "MCP (third-party)"
    static let categories: Set<String> = [mine, thirdParty]
}
