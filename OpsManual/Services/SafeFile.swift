import Foundation

/// Reading and writing a file the user owns (the inbox, an agent's config) without
/// losing it: a file that cannot be read is never taken for an empty one, and a file
/// that is a link (dotfiles) stays a link, the change goes to the file it points at.
enum SafeFile {
    struct Unreadable: LocalizedError {
        var path: String
        var reason: String
        var errorDescription: String? { "\(path) could not be read (\(reason)), so it was left as it is." }
    }

    /// The text of the file, or nil when there is no file. Throws when the file is
    /// there but cannot be read or is not UTF-8.
    static func readText(_ url: URL) throws -> String? {
        let path = url.path
        guard FileManager.default.fileExists(atPath: path) || isLink(url) else { return nil }
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            throw Unreadable(path: path, reason: (error as NSError).localizedDescription)
        }
        guard var text = String(data: data, encoding: .utf8) else {
            throw Unreadable(path: path, reason: "not UTF-8 text")
        }
        // A leading byte order mark is not part of the text (Foundation drops it already; this
        // holds if it ever does not). hasBOM tells a writer to put it back.
        if text.unicodeScalars.first == "\u{FEFF}" { text.unicodeScalars.removeFirst() }
        return text
    }

    static let bom = Data([0xEF, 0xBB, 0xBF])

    /// The file starts with a UTF-8 byte order mark (some Windows editors write one).
    static func hasBOM(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: 3)) == bom
    }

    /// Writes the whole file in one step (atomic). A link is followed first, so the
    /// link stays and the file it points at gets the new text.
    static func write(_ data: Data, to url: URL) throws {
        try data.write(to: realURL(url), options: .atomic)
    }

    /// The file a link points at (through every link in the chain); the URL itself otherwise.
    static func realURL(_ url: URL) -> URL {
        guard isLink(url), let real = realpath(url.path, nil) else { return url }
        defer { free(real) }
        return URL(fileURLWithPath: String(cString: real))
    }

    static func isLink(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }
}
