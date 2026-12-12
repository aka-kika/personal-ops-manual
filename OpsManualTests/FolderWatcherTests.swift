import XCTest
@testable import OpsManual

/// The 2.4.3 start crash: one open file per page ran a 251-page manual out of the app's 256
/// open files. The watcher must cost the same with 600 pages as with 6, and still see a page
/// edited in place, renamed or deleted, in a locked folder too.
@MainActor
final class FolderWatcherTests: XCTestCase {
    var dir: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("opsmanual-watch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("_inbox"), withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: dir.path)
        try? FileManager.default.removeItem(at: dir)
    }

    private func page(_ i: Int, body: String = "x") -> String {
        "---\ntitle: Page \(i)\ncategory: Ops\ntags:\n  []\ncreatedAt: 2026-12-01T10:00:00.000Z\nupdatedAt: 2026-12-01T10:00:00.000Z\nid: p-\(i)\n---\n\n\(body)\n"
    }

    private func writePages(_ count: Int) throws {
        for i in 0..<count {
            try page(i).write(to: dir.appendingPathComponent("page-\(i).md"), atomically: true, encoding: .utf8)
        }
    }

    /// This process's open file descriptors right now.
    private func openFileCount() -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count) ?? -1
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<60 where !condition() {
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    /// A watch has a small fixed cost in open files (FSEvents' own, about a dozen per stream);
    /// it must be the same for 600 pages as for 6, never one per page.
    func testSixHundredPagesCostNoMoreThanSix() throws {
        let small = dir.appendingPathComponent("small")
        try FileManager.default.createDirectory(at: small.appendingPathComponent("_inbox"), withIntermediateDirectories: true)
        for i in 0..<6 {
            try page(i).write(to: small.appendingPathComponent("page-\(i).md"), atomically: true, encoding: .utf8)
        }
        try writePages(600)

        let start = openFileCount()
        let smallStore = DocumentStore(folder: small, watch: true)
        let afterSmall = openFileCount()
        let bigStore = DocumentStore(folder: dir, watch: true)
        let afterBig = openFileCount()

        XCTAssertEqual(smallStore.documents.count, 6)
        XCTAssertEqual(bigStore.documents.count, 600)
        XCTAssertTrue(bigStore.isWatching)
        let smallCost = afterSmall - start, bigCost = afterBig - afterSmall
        XCTAssertLessThanOrEqual(bigCost, smallCost + 2, "600 pages cost \(bigCost) open files, 6 pages \(smallCost)")
        XCTAssertLessThan(bigCost, 64, "the watcher must not hold a file per page")
        withExtendedLifetime((smallStore, bigStore)) {}
    }

    func testEditInPlaceRenameAndDeleteReload() async throws {
        try writePages(3)
        let store = DocumentStore(folder: dir, watch: true)
        XCTAssertEqual(store.documents.count, 3)

        // Edited in place (same file, as an agent's editor does).
        let handle = try FileHandle(forWritingTo: dir.appendingPathComponent("page-1.md"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("\nedited in place\n".utf8))
        try handle.close()
        try await waitUntil { store.document(id: "p-1")?.body.contains("edited in place") == true }
        XCTAssertTrue(store.document(id: "p-1")?.body.contains("edited in place") == true)

        // Renamed: still there, under its new file name.
        try FileManager.default.moveItem(at: dir.appendingPathComponent("page-2.md"), to: dir.appendingPathComponent("renamed.md"))
        try await waitUntil { store.document(id: "p-2")?.filePath.hasSuffix("renamed.md") == true }
        XCTAssertTrue(store.document(id: "p-2")?.filePath.hasSuffix("renamed.md") == true)

        // Deleted.
        try FileManager.default.removeItem(at: dir.appendingPathComponent("page-0.md"))
        try await waitUntil { store.document(id: "p-0") == nil }
        XCTAssertNil(store.document(id: "p-0"))
    }

    func testLockedFolderIsStillWatched() async throws {
        try writePages(2)
        let store = DocumentStore(folder: dir, watch: true)
        // The operator unlocks, writes and locks again; the app only watches.
        try page(1, body: "operator wrote this").write(to: dir.appendingPathComponent("page-1.md"), atomically: false, encoding: .utf8)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: dir.path)
        try await waitUntil { store.document(id: "p-1")?.body.contains("operator wrote this") == true }
        XCTAssertTrue(store.document(id: "p-1")?.body.contains("operator wrote this") == true)
        XCTAssertTrue(store.isWatching)
    }

    func testOpenFileLimitIsRaised() {
        let now = OpenFileLimit.raise()
        var limit = rlimit()
        getrlimit(RLIMIT_NOFILE, &limit)
        XCTAssertGreaterThanOrEqual(now, min(OpenFileLimit.target, limit.rlim_max))
    }
}
