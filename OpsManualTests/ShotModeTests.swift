import XCTest
@testable import OpsManual

/// The picture switch: launch arguments only, and nothing at all without them.
final class ShotModeTests: XCTestCase {
    func testNoShotArgumentsMeansOff() {
        let shot = ShotMode(arguments: ["/Applications/Personal Ops Manual.app/Contents/MacOS/Personal Ops Manual",
                                        "-documentsPath", "/tmp/x", "-appearance", "dark"])
        XCTAssertFalse(shot.isActive)
        XCTAssertNil(shot.sidebar)
        XCTAssertNil(shot.settings)
    }

    func testReadsEveryArgument() {
        let shot = ShotMode(arguments: ["app", "-documentsPath", "/tmp/x",
                                        "-shotSidebar", "Recovery", "-shotPage", "Restore Atlas from Time Machine",
                                        "-shotScrollTo", "Steps", "-shotFrontmatter", "YES",
                                        "-shotSearch", "vault", "-shotSettings", "Agents"])
        XCTAssertTrue(shot.isActive)
        XCTAssertEqual(shot.sidebar, "Recovery")
        XCTAssertEqual(shot.page, "Restore Atlas from Time Machine")
        XCTAssertEqual(shot.scrollTo, "Steps")
        XCTAssertTrue(shot.frontmatter)
        XCTAssertEqual(shot.search, "vault")
        XCTAssertEqual(shot.settings, .agents)
        XCTAssertEqual(ShotMode(arguments: ["app", "-shotWindowSize", "1440x900"]).windowSize, CGSize(width: 1440, height: 900))
        XCTAssertNil(ShotMode(arguments: ["app", "-shotWindowSize", "big"]).windowSize)
    }

    func testInboxIsWrittenOnlyWithItsOwnFolder() {
        XCTAssertTrue(ShotMode(arguments: ["app"]).writesInbox)
        XCTAssertFalse(ShotMode(arguments: ["app", "-shotSidebar", "Drift"]).writesInbox)
        XCTAssertTrue(ShotMode(arguments: ["app", "-documentsPath", "/Users/Shared/demo", "-shotSidebar", "Inbox"]).writesInbox)
    }

    func testSidebarRows() {
        let cats = ["Machines", "Recovery", "MCP (mine)"]
        func row(_ name: String) -> SidebarSelection? {
            ShotMode(arguments: ["app", "-shotSidebar", name]).sidebarSelection(categories: cats)
        }
        XCTAssertEqual(row("All Documents"), .all)
        XCTAssertEqual(row("drift"), .drift)
        XCTAssertEqual(row("Inbox"), .inbox)
        XCTAssertEqual(row("MCP"), .mcp)
        XCTAssertEqual(row("machines"), .category("Machines"))
        XCTAssertNil(row("No such category"))
    }

    func testMacStatusCategoriesAreKnown() {
        for title in ["Machines", "MCP", "Automations", "Services", "Self-hosted", "GitHub", "App Store"] {
            XCTAssertTrue(CategoryStatus.readsThisMac(title), title)
        }
        XCTAssertFalse(CategoryStatus.readsThisMac("Recovery"))
        XCTAssertFalse(CategoryStatus.readsThisMac("Accounts"))
    }

    func testHeadingAnchorIgnoresCaseAndSpaces() {
        XCTAssertEqual(ShotMode.headingAnchor(" Steps "), ShotMode.headingAnchor("steps"))
    }
}
