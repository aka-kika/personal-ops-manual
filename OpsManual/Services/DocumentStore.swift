import AppKit
import Foundation
import Observation

struct SearchHit: Identifiable, Hashable {
    let id: String
    let title: String
    let category: String
    let snippet: String
}

struct BacklinkRef: Identifiable, Hashable {
    let id: String
    let title: String
    let category: String
}

/// The folder is the source of truth. The store reads every `.md` with an `id` and
/// reloads when the folder changes. Since 2.4.0 the app only reads: pages change
/// through the operator, and the only write is a Report/Send line in the inbox.
@MainActor
@Observable
final class DocumentStore {
    private(set) var folder: URL
    private(set) var documents: [OpsDocument] = []
    private(set) var loadError: String?
    /// `.md` files that were not shown: no id, not UTF-8, or not readable (file names).
    private(set) var skippedFiles: [String] = []
    /// Set when writing what is out of date into the inbox failed; nil after a good write.
    var inboxWriteError: String?
    /// Every checkbox line in `_inbox/reports.md`: the reports readers filed through the MCP.
    private(set) var inboxReports: [InboxReport] = []
    /// Open lines in the inbox.
    var inboxOpenCount: Int { inboxReports.filter { !$0.handled }.count }
    var openInboxReports: [InboxReport] { inboxReports.filter { !$0.handled } }
    /// The inbox file's text without its frontmatter, shown as a page when no line is picked.
    private(set) var inboxMarkdown = ""
    @ObservationIgnored private var inboxWatcher: FolderWatcher?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private let shouldWatch: Bool
    @ObservationIgnored private var activateObserver: NSObjectProtocol?

    init(folder: URL, watch: Bool = true) {
        self.folder = folder
        self.shouldWatch = watch
        load()
        startWatching()
        if watch {
            activateObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadIfNotWatching() }
            }
        }
    }

    /// True while both folder watches run. When one could not start, the app reloads each
    /// time it comes to the front instead: quieter, never a crash.
    var isWatching: Bool {
        let inboxMissing = !FileManager.default.fileExists(atPath: folder.appendingPathComponent(Self.inboxFolderName).path)
        return watcher?.isActive == true && (inboxWatcher?.isActive == true || inboxMissing)
    }

    func reloadIfNotWatching() {
        guard shouldWatch, !isWatching else { return }
        load()
        if watcher?.isActive != true { watcher = FolderWatcher(url: folder) { [weak self] in self?.load() } }
    }

    /// Pages that are not parked or archived: what the category lists show.
    var activeDocuments: [OpsDocument] { documents.filter { !$0.isParked } }
    var parkedDocuments: [OpsDocument] { documents.filter(\.isParked) }

    var categories: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        // A category's overview page is not one of its pages (it shows as the list's footer).
        for doc in activeDocuments where !CategoryOverviewPage.isOverview(doc) { counts[doc.category, default: 0] += 1 }
        return counts.keys.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { ($0, counts[$0]!) }
    }

    func document(id: String) -> OpsDocument? { documents.first { $0.id == id } }

    func document(filePath: String) -> OpsDocument? { documents.first { $0.filePath == filePath } }

    func fileURL(for doc: OpsDocument) -> URL {
        if !doc.filePath.isEmpty {
            return URL(fileURLWithPath: doc.filePath)
        }
        if let existing = document(id: doc.id), !existing.filePath.isEmpty {
            return URL(fileURLWithPath: existing.filePath)
        }
        return folder.appendingPathComponent(doc.fileName)
    }

    func excerpt(for doc: OpsDocument) -> String {
        doc.summary.isEmpty ? MarkdownText.excerpt(of: doc.body) : doc.summary
    }

    func setFolder(_ url: URL) {
        watcher?.stop()
        inboxWatcher?.stop()
        folder = url
        load()
        startWatching()
    }

    func load() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
            var docs: [OpsDocument] = []
            var skipped: [String] = []
            for name in names where name.hasSuffix(".md") {
                let url = folder.appendingPathComponent(name)
                let fileDate = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
                guard let raw = try? String(contentsOf: url, encoding: .utf8),
                      var doc = FrontmatterCodec.document(from: raw, fileDate: fileDate) else { skipped.append(name); continue }
                doc.filePath = url.path
                docs.append(doc)
            }
            documents = docs.sorted {
                if $0.updatedDate != $1.updatedDate { return $0.updatedDate > $1.updatedDate }
                return $0.filePath < $1.filePath
            }
            loadError = nil
            skippedFiles = skipped
            inboxReports = readInbox()
            inboxMarkdown = (try? String(contentsOf: inboxFileURL, encoding: .utf8)).map { FrontmatterCodec.parse($0).body } ?? ""
            if shouldWatch, inboxWatcher?.isActive != true {
                let inboxDir = folder.appendingPathComponent(Self.inboxFolderName)
                if FileManager.default.fileExists(atPath: inboxDir.path) {
                    inboxWatcher = FolderWatcher(url: inboxDir) { [weak self] in self?.load() }
                }
            }
        } catch {
            documents = []
            skippedFiles = []
            loadError = error.localizedDescription
        }
    }

    static let inboxFolderName = "_inbox"
    static let inboxFileName = "reports.md"
    var inboxFileURL: URL { folder.appendingPathComponent(Self.inboxFolderName).appendingPathComponent(Self.inboxFileName) }

    private func readInbox() -> [InboxReport] {
        guard let raw = try? String(contentsOf: inboxFileURL, encoding: .utf8) else { return [] }
        return InboxReport.parse(raw)
    }

    /// The page a report names: by id first, then by title (case-insensitive).
    func document(forReportPage page: String) -> OpsDocument? {
        let key = page.trimmingCharacters(in: .whitespaces)
        if let doc = document(id: key) { return doc }
        return documents.first { $0.title.caseInsensitiveCompare(key) == .orderedSame }
    }

    private func startWatching() {
        guard shouldWatch else { watcher = nil; inboxWatcher = nil; return }
        let inboxDir = folder.appendingPathComponent(Self.inboxFolderName)
        try? FileManager.default.createDirectory(at: inboxDir, withIntermediateDirectories: true)
        inboxWatcher = FolderWatcher(url: inboxDir) { [weak self] in self?.load() }
        watcher = FolderWatcher(url: folder) { [weak self] in self?.load() }
    }

    func search(_ query: String) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        // Pages with the words in the title first, then in the summary or tags, then the rest;
        // A to Z inside each group.
        var hits: [(rank: Int, hit: SearchHit)] = []
        for doc in documents {
            let haystack = "\(doc.title)\n\(doc.category)\n\(doc.tags.joined(separator: " "))\n\(doc.summary)\n\(doc.body)".lowercased()
            guard haystack.contains(q) else { continue }
            let rank = doc.title.lowercased().contains(q) ? 0
                : (doc.summary.lowercased().contains(q) || doc.tags.contains { $0.lowercased().contains(q) }) ? 1 : 2
            let body = doc.body
            var snippet: String
            // The summary when it says it (or the title matched); else the words around the match.
            if !doc.summary.isEmpty, rank == 0 || doc.summary.lowercased().contains(q) {
                snippet = doc.summary
            } else if let r = body.range(of: q, options: [.caseInsensitive]) {
                // The range must come from `body` itself: lowercasing can change a string's
                // length (U+0130 becomes two characters), so a range from the lowercased copy
                // can point past the end of `body`.
                snippet = Self.window(around: r, in: body)
            } else if !doc.summary.isEmpty {
                snippet = doc.summary
            } else {
                snippet = MarkdownText.excerpt(of: body)
            }
            // One line in the palette: a line break inside the snippet would hide the rest.
            let plain = MarkdownText.strip(snippet).replacing(/\s+/, with: " ")
            hits.append((rank, SearchHit(id: doc.id, title: doc.title, category: doc.category, snippet: plain)))
        }
        return hits.sorted {
            $0.rank != $1.rank ? $0.rank < $1.rank
                : $0.hit.title.localizedCaseInsensitiveCompare($1.hit.title) == .orderedAscending
        }.map(\.hit)
    }

    /// About 40 characters before the match and 80 after, widened to whole words.
    nonisolated static func window(around r: Range<String.Index>, in body: String) -> String {
        var start = body.index(r.lowerBound, offsetBy: -40, limitedBy: body.startIndex) ?? body.startIndex
        var end = body.index(r.upperBound, offsetBy: 80, limitedBy: body.endIndex) ?? body.endIndex
        while start > body.startIndex, !body[body.index(before: start)].isWhitespace { start = body.index(before: start) }
        while end < body.endIndex, !body[end].isWhitespace { end = body.index(after: end) }
        let text = body[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
        return (start > body.startIndex ? "…" : "") + text + (end < body.endIndex ? "…" : "")
    }

    func idForTitle(_ title: String) -> String? {
        let wanted = title.trimmingCharacters(in: .whitespaces).lowercased()
        return documents.first { $0.title.trimmingCharacters(in: .whitespaces).lowercased() == wanted }?.id
    }

    func backlinks(for id: String) -> [BacklinkRef] {
        guard let target = document(id: id) else { return [] }
        let wanted = target.title.trimmingCharacters(in: .whitespaces).lowercased()
        return documents
            .filter { $0.id != id && WikiLinks.linkedTitles(in: $0.body).contains { $0.lowercased() == wanted } }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
            .map { BacklinkRef(id: $0.id, title: $0.title, category: $0.category) }
    }

}
