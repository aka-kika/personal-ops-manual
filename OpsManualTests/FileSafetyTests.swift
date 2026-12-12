import XCTest
@testable import OpsManual

/// 2.5.1 review fixes that keep a user's file safe: the inbox and agent configs.
final class FileSafetyTests: XCTestCase {
    var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("opsmanual-safety-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private let mac = [InboxSync.Finding(page: "Feed", what: "page says \"Port 4329 node listening\"; now nothing listening", evidence: "lsof")]

    // A2: a reports.md that is not UTF-8 is left alone, not replaced by an empty inbox.
    func testInboxThatIsNotUTF8IsLeftAsItIs() throws {
        let url = dir.appendingPathComponent("reports.md")
        let bytes = Data([0x2D, 0x20, 0x5B, 0x20, 0x5D, 0x20, 0xFF, 0xFE, 0x0A])   // "- [ ] " + invalid UTF-8
        try bytes.write(to: url)
        XCTAssertThrowsError(try InboxSync.write(github: nil, mac: mac, inboxURL: url))
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    // A2: no file yet is still the normal start: the inbox is made with its header.
    func testMissingInboxIsCreated() throws {
        let url = dir.appendingPathComponent("_inbox/reports.md")
        try InboxSync.write(github: nil, mac: mac, inboxURL: url)
        let text = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("# Reports for the operator"))
        XCTAssertTrue(text.contains("page: Feed"))
    }

    // A3: an inbox that is a link stays a link; the file it points at gets the lines.
    func testLinkedInboxStaysALink() throws {
        let real = dir.appendingPathComponent("dotfiles-reports.md")
        try InboxReport.header.write(to: real, atomically: true, encoding: .utf8)
        let link = dir.appendingPathComponent("reports.md")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)
        try InboxSync.write(github: nil, mac: mac, inboxURL: link)
        XCTAssertTrue(SafeFile.isLink(link))
        XCTAssertTrue(try String(contentsOf: real, encoding: .utf8).contains("page: Feed"))
    }

    // A5: a reader's open line under an Out of date heading moves to the readers, never dropped.
    func testReadersLineUnderOutOfDateHeadingIsKept() {
        let reader = "- [ ] 2026-12-01 10:00 UTC · goose · page: SSH · page says \"x\"; now y"
        let old = InboxReport.header + "\n## Out of date: this Mac\n" + reader + "\n\n## From readers\n"
        let out = InboxSync.apply(to: old, github: nil, mac: [], at: Date())
        let readers = try! XCTUnwrap(out.range(of: "## From readers"))
        XCTAssertTrue(out[readers.upperBound...].contains(reader), out)
        // The app's own fixed line is still dropped.
        let own = "- [ ] 2026-12-01 10:00 UTC · drift · page: Feed · page says \"a\"; now b"
        let cleared = InboxSync.apply(to: InboxReport.header + "\n## Out of date: this Mac\n" + own + "\n\n## From readers\n", github: nil, mac: [], at: Date())
        XCTAssertFalse(cleared.contains(own))
    }

    // A20: a check while the folder cannot be read leaves the open Mac lines alone.
    // Second review 8: a folder that was read, with no checks left, clears them.
    func testACheckOverNoPagesKeepsTheOpenMacLinesOnlyWhenTheFolderWasNotRead() {
        let open = "- [ ] 2026-12-01 10:00 UTC · drift · page: Feed · page says \"Port 4329 node listening\"; now nothing listening"
        let text = InboxReport.header + "\n## Out of date: this Mac\n" + open + "\n\n## From readers\n"
        let unread = InboxSync.sections(checks: [], repo: [], githubRead: false, folderRead: false)
        XCTAssertNil(unread.mac)
        XCTAssertTrue(InboxSync.apply(to: text, github: unread.github, mac: unread.mac, at: Date()).contains(open))
        let read = InboxSync.sections(checks: [], repo: [], githubRead: false, folderRead: true)
        XCTAssertEqual(read.mac?.count, 0)
        XCTAssertFalse(InboxSync.apply(to: text, github: read.github, mac: read.mac, at: Date()).contains(open))
    }
}
