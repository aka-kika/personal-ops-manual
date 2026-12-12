import AppKit

/// The one link a page's menu offers, by category, from the page's own fields.
enum PageLinks {
    enum Link: Equatable { case repo(URL), site(URL) }

    static let repoCategories: Set<String> = [GitHubMatcher.category, MCPGroups.mine, MCPGroups.thirdParty, "CLI tools"]
    static let siteCategories: Set<String> = ["Accounts", "Domains"]

    static func link(for doc: OpsDocument) -> Link? {
        if repoCategories.contains(doc.category) { return repoURL(doc).map(Link.repo) }
        if siteCategories.contains(doc.category) { return siteURL(doc).map(Link.site) }
        return nil
    }

    /// `repo:` (owner/name or a URL), else the "Source:" line, else the first GitHub repo link on the page.
    static func repoURL(_ doc: OpsDocument) -> URL? {
        if let repo = GitHubMatcher.property(doc, "repo") {
            if repo.hasPrefix("https://") { return URL(string: repo) }
            if GitHubProbe.isRepoName(repo) { return URL(string: "https://github.com/\(repo)") }
        }
        let full = GitHubMatcher.sourceRepo(in: doc.body) ?? GitHubMatcher.firstGitHubRepo(in: doc.body)
        return full.flatMap { URL(string: "https://github.com/\($0)") }
    }

    /// `url:`, else the first https link on the page.
    static func siteURL(_ doc: OpsDocument) -> URL? {
        if let url = GitHubMatcher.property(doc, "url"), url.hasPrefix("http") { return URL(string: url) }
        guard let range = doc.body.range(of: #"https?://[^\s)>\]"'`]+"#, options: .regularExpression) else { return nil }
        return URL(string: String(doc.body[range]))
    }

    /// Accounts open in Safari, not the default browser (Kika).
    static func openInSafari(_ url: URL) {
        if let safari = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Safari") {
            NSWorkspace.shared.open([url], withApplicationAt: safari, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }
}
