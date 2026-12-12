import XCTest
@testable import OpsManual

@MainActor
final class PinStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    // A full path: the store is a file in the temp folder, never in ~/Library/Preferences.
    private let suite = FileManager.default.temporaryDirectory.appendingPathComponent("PinStoreTests").path

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    private func doc(_ id: String, pinned: String? = nil) -> OpsDocument {
        OpsDocument(id: id, title: id, category: "Ops", summary: "", tags: [], createdAt: "", updatedAt: "",
                    properties: pinned.map { [DocProperty(key: "pinned", value: $0)] } ?? [], body: "")
    }

    func testThePageKeyPins() {
        let pins = PinStore(defaults: defaults)
        XCTAssertTrue(pins.isPinned(doc("a", pinned: "true")))
        XCTAssertTrue(pins.isPinned(doc("b", pinned: "Yes")))
        XCTAssertFalse(pins.isPinned(doc("c", pinned: "false")))
        XCTAssertFalse(pins.isPinned(doc("d")))
    }

    func testRightClickWinsAndIsKeptOutsideThePage() {
        let indexPage = doc("index", pinned: "true")
        let plain = doc("plain")
        let pins = PinStore(defaults: defaults)
        pins.toggle(indexPage)
        pins.toggle(plain)
        XCTAssertFalse(pins.isPinned(indexPage))
        XCTAssertTrue(pins.isPinned(plain))
        // Kept across launches.
        let again = PinStore(defaults: defaults)
        XCTAssertFalse(again.isPinned(indexPage))
        XCTAssertTrue(again.isPinned(plain))
        // Back to what the page says: the app forgets its own choice.
        again.toggle(indexPage)
        XCTAssertNil(again.overrides["index"])
    }

    func testPinnedFirstKeepsEachGroupsOrder() {
        let pins = PinStore(defaults: defaults)
        let docs = [doc("1"), doc("2", pinned: "true"), doc("3"), doc("4", pinned: "true")]
        XCTAssertEqual(pins.pinnedFirst(docs).map(\.id), ["2", "4", "1", "3"])
    }
}
