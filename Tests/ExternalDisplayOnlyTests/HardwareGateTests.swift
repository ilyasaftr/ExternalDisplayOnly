import XCTest
@testable import ExternalDisplayOnly

final class HardwareGateTests: XCTestCase {
    func testBaseM3RequiresOptIn() {
        XCTAssertTrue(HardwareGate.requiresOptIn(brandString: "Apple M3"))
        XCTAssertTrue(HardwareGate.requiresOptIn(brandString: " Apple M3\n"))
    }

    func testProAndMaxDoNotRequireOptIn() {
        XCTAssertFalse(HardwareGate.requiresOptIn(brandString: "Apple M3 Pro"))
        XCTAssertFalse(HardwareGate.requiresOptIn(brandString: "Apple M3 Max"))
    }

    func testOtherChipsDoNotRequireOptIn() {
        XCTAssertFalse(HardwareGate.requiresOptIn(brandString: "Apple M1"))
        XCTAssertFalse(HardwareGate.requiresOptIn(brandString: "Apple M4"))
        XCTAssertFalse(HardwareGate.requiresOptIn(brandString: "Intel(R) Core(TM) i7"))
        XCTAssertFalse(HardwareGate.requiresOptIn(brandString: ""))
    }
}
