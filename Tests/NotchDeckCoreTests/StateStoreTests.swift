import XCTest
import NotchDeckCore

final class StateStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("notchdeck-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testFlushWritesAndReloads() {
        let url = directory.appendingPathComponent("state.json")
        let store = StateStore(url: url, debounce: 10)
        store.update {
            $0.selectedTab = .nowPlaying
            $0.isExpanded = true
        }
        store.flush()

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let reloaded = StateStore(url: url)
        XCTAssertEqual(reloaded.state.selectedTab, .nowPlaying)
        XCTAssertTrue(reloaded.state.isExpanded)
        XCTAssertNotNil(reloaded.state.lastSavedAt)
    }

    func testDebouncedSaveLandsWithoutFlush() {
        let url = directory.appendingPathComponent("state.json")
        let store = StateStore(url: url, debounce: 0.1)
        store.update { $0.isExpanded = true }

        let saved = expectation(description: "debounced write")
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.6) { saved.fulfill() }
        wait(for: [saved], timeout: 3)

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(StateStore(url: url).state.isExpanded)
    }

    func testBurstOfUpdatesCoalescesIntoTheLatestValue() {
        let url = directory.appendingPathComponent("state.json")
        let store = StateStore(url: url, debounce: 0.05)
        for tab in [DeckState.Tab.nowPlaying, .system, .nowPlaying] {
            store.update { $0.selectedTab = tab }
        }
        store.flush()
        XCTAssertEqual(StateStore(url: url).state.selectedTab, .nowPlaying)
    }

    func testCorruptFileFallsBackToDefaults() throws {
        let url = directory.appendingPathComponent("state.json")
        try Data("{ this is not json".utf8).write(to: url)
        let store = StateStore(url: url)
        XCTAssertEqual(store.state.selectedTab, DeckState.Tab.system)
        XCTAssertFalse(store.state.isExpanded)
        XCTAssertEqual(store.state.version, 1)
    }

    func testPartialStateFileIsTolerated() throws {
        let url = directory.appendingPathComponent("state.json")
        try Data(#"{"isExpanded":true}"#.utf8).write(to: url)
        let store = StateStore(url: url)
        XCTAssertTrue(store.state.isExpanded)
        XCTAssertEqual(store.state.selectedTab, DeckState.Tab.system)
        XCTAssertEqual(store.state.sampleInterval, 1.0, accuracy: 0.0001)
    }

    func testSampleIntervalIsSanitised() throws {
        let url = directory.appendingPathComponent("state.json")
        try Data(#"{"sampleInterval":0.01}"#.utf8).write(to: url)
        XCTAssertGreaterThanOrEqual(StateStore(url: url).state.sampleInterval, 0.25)
    }
}
