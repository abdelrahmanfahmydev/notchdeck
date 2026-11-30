import XCTest
import NotchDeckCore

final class FormatTests: XCTestCase {
    func testBytesUsesBinaryFreeDecimalUnits() {
        XCTAssertEqual(Format.bytes(UInt64(0)), "0 B")
        XCTAssertEqual(Format.bytes(UInt64(999)), "999 B")
        XCTAssertEqual(Format.bytes(UInt64(1_500)), "1.5 KB")
        XCTAssertEqual(Format.bytes(UInt64(150_000_000)), "150 MB")
    }

    func testRatesAppendPerSecond() {
        XCTAssertEqual(Format.rate(2_500_000), "2.5 MB/s")
        XCTAssertEqual(Format.rate(-5), "0 B/s")
    }

    func testPercentIsClampedAndRounded() {
        XCTAssertEqual(Format.percent(12.34), "12%")
        XCTAssertEqual(Format.percent(-3), "0%")
        XCTAssertEqual(Format.percent(250), "100%")
        XCTAssertEqual(Format.percentFraction(0.5), "50%")
    }

    func testUptimeAndClock() {
        XCTAssertEqual(Format.uptime(59), "0m")
        XCTAssertEqual(Format.uptime(3_600 + 120), "1h 2m")
        XCTAssertEqual(Format.uptime(86_400 * 2 + 3_600 * 5), "2d 5h")
        XCTAssertEqual(Format.clock(125), "2:05")
        XCTAssertEqual(Format.clock(-10), "0:00")
    }

    func testLoadKeepsTwoDecimals() {
        XCTAssertEqual(Format.load(1.239), "1.24")
        XCTAssertEqual(Format.load(-1), "0.00")
    }
}
