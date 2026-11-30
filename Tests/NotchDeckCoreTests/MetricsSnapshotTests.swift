import XCTest
import NotchDeckCore

final class MetricsSnapshotTests: XCTestCase {
    /// The exact contract the Rust side emits (see rust/src/model.rs).
    private let contract = """
    {"ts":12.35,"host":"runner","cores":10,"uptime_seconds":99,"load":{"one":1.5,"five":1.2,"fifteen":0.9},
     "cpu":{"user":10.5,"system":5.25,"idle":84.25,"busy":15.75},
     "memory":{"total":17179869184,"used":10200547328,"wired":2147483648,"compressed":536870912,"free":6442450944,"swap_total":2147483648,"swap_used":134217728},
     "disk":{"total":500000000000,"free":210000000000,"used":290000000000},
     "network":{"rx_bps":1250000.5,"tx_bps":240000.25,"rx_total":9000000000,"tx_total":700000000}}
    """

    func testDecodesTheRustContract() throws {
        let snapshot = try MetricsSnapshot.decode(contract)
        XCTAssertEqual(snapshot.host, "runner")
        XCTAssertEqual(snapshot.cores, 10)
        XCTAssertEqual(snapshot.cpu.busy, 15.75, accuracy: 0.0001)
        XCTAssertEqual(snapshot.memory.total, 17_179_869_184)
        XCTAssertEqual(snapshot.memory.swapUsed, 134_217_728)
        XCTAssertEqual(snapshot.disk.free, 210_000_000_000)
        XCTAssertEqual(snapshot.network.rxBps, 1_250_000.5, accuracy: 0.001)
        XCTAssertEqual(snapshot.load.fifteen, 0.9, accuracy: 0.0001)
    }

    func testFractionsStayInRange() throws {
        let snapshot = try MetricsSnapshot.decode(contract)
        XCTAssertEqual(snapshot.memory.usedFraction, Double(10_200_547_328) / Double(17_179_869_184), accuracy: 0.000001)
        XCTAssertLessThanOrEqual(snapshot.disk.usedFraction, 1.0)
        XCTAssertGreaterThanOrEqual(snapshot.disk.usedFraction, 0.0)
    }

    func testGarbageIsRejected() {
        XCTAssertThrowsError(try MetricsSnapshot.decode("not json"))
        XCTAssertThrowsError(try MetricsSnapshot.decode("{}"))
    }

    func testDemoReadingIsDeterministic() {
        let first = MetricsSnapshot.demo(index: 5)
        let second = MetricsSnapshot.demo(index: 5)
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first, MetricsSnapshot.demo(index: 6))
        XCTAssertGreaterThan(first.memory.total, 0)
    }
}
