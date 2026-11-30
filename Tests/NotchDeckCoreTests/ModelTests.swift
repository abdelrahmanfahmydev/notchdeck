import XCTest
import NotchDeckCore

final class RingBufferTests: XCTestCase {
    func testCapacityDropsOldest() {
        var buffer = RingBuffer<Int>(capacity: 3)
        for value in 1...5 { buffer.append(value) }
        XCTAssertEqual(buffer.values, [3, 4, 5])
        XCTAssertEqual(buffer.latest, 5)
        XCTAssertTrue(buffer.isFull)
    }

    func testEmptyBuffer() {
        let buffer = RingBuffer<Double>(capacity: 4)
        XCTAssertTrue(buffer.values.isEmpty)
        XCTAssertNil(buffer.latest)
        XCTAssertFalse(buffer.isFull)
    }
}

final class SparklineTests: XCTestCase {
    func testPointsSpanTheWidth() {
        let points = Sparkline.points(values: [0, 50, 100], in: CGSize(width: 100, height: 20), ceiling: 100)
        XCTAssertEqual(points.count, 3)
        XCTAssertEqual(points.first?.x, 0)
        XCTAssertEqual(Double(points.last?.x ?? .nan), 100, accuracy: 0.0001)
        XCTAssertEqual(Double(points.last?.y ?? .nan), 0, accuracy: 0.0001)
        XCTAssertEqual(Double(points.first?.y ?? .nan), 20, accuracy: 0.0001)
    }

    func testValuesAboveTheCeilingClamp() {
        let points = Sparkline.points(values: [500], in: CGSize(width: 10, height: 10), ceiling: 100)
        XCTAssertTrue(points.isEmpty, "a single value has no line")
        let two = Sparkline.points(values: [500, 500], in: CGSize(width: 10, height: 10), ceiling: 100)
        XCTAssertEqual(two.map(\.y), [0, 0])
    }

    func testDegenerateSizesAreSafe() {
        XCTAssertTrue(Sparkline.points(values: [1, 2], in: .zero).isEmpty)
        XCTAssertTrue(Sparkline.points(values: [], in: CGSize(width: 10, height: 10)).isEmpty)
    }
}

final class AppModelTests: XCTestCase {
    private func makeModel() -> (AppModel, StateStore, URL) {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("notchdeck-model-" + UUID().uuidString + ".json")
        let store = StateStore(url: url, debounce: 10)
        return (AppModel(store: store), store, url)
    }

    func testSnapshotFeedsEveryHistory() {
        let (model, _, _) = makeModel()
        for index in 0..<3 {
            model.apply(snapshot: MetricsSnapshot.demo(index: index))
        }
        XCTAssertEqual(model.cpuHistory.count, 3)
        XCTAssertEqual(model.memoryHistory.count, 3)
        XCTAssertEqual(model.diskHistory.count, 3)
        XCTAssertEqual(model.networkHistory.count, 3)
        XCTAssertNotNil(model.snapshot)
    }

    func testHistoryIsCappedAtCapacity() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("notchdeck-cap-" + UUID().uuidString + ".json")
        let model = AppModel(store: StateStore(url: url, debounce: 10), historyCapacity: 4)
        for index in 0..<10 {
            model.apply(snapshot: MetricsSnapshot.demo(index: index))
        }
        XCTAssertEqual(model.cpuHistory.count, 4)
    }

    func testTabSelectionIsPersisted() {
        let (model, _, url) = makeModel()
        model.select(tab: .nowPlaying)
        model.flush()
        XCTAssertEqual(StateStore(url: url).state.selectedTab, .nowPlaying)
        XCTAssertEqual(model.state.selectedTab, .nowPlaying)
    }

    func testExpansionIsPersisted() {
        let (model, _, url) = makeModel()
        model.setExpanded(true)
        model.flush()
        XCTAssertTrue(StateStore(url: url).state.isExpanded)
        model.toggleExpanded()
        XCTAssertFalse(model.state.isExpanded)
    }

    func testObserversFireOnEveryChange() {
        let (model, _, _) = makeModel()
        var notifications = 0
        model.observe { notifications += 1 }
        model.apply(snapshot: MetricsSnapshot.demo(index: 1))
        model.apply(nowPlaying: NowPlaying(title: "x"))
        model.select(tab: .nowPlaying)
        XCTAssertEqual(notifications, 3)
    }

    func testNowPlayingProgressIsBounded() {
        var playing = NowPlaying()
        playing.elapsed = 500
        playing.duration = 100
        XCTAssertEqual(playing.progress, 1.0)
        playing.duration = 0
        XCTAssertEqual(playing.progress, 0.0)
    }

    func testNowPlayingDecodesBridgeJSON() {
        let json = #"{"title":"Song","artist":"Artist","album":"Album","playing":true,"elapsed":12.5,"duration":200,"source":"MediaRemote"}"#
        let playing = NowPlaying.decode(json)
        XCTAssertEqual(playing?.title, "Song")
        XCTAssertEqual(playing?.isPlaying, true)
        XCTAssertEqual(playing?.elapsed ?? 0, 12.5, accuracy: 0.001)
        XCTAssertEqual(playing?.progress ?? 0, 0.0625, accuracy: 0.0001)
    }
}
