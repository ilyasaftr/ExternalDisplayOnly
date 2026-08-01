import XCTest
@testable import ExternalDisplayOnly

final class DisplayClassifierTests: XCTestCase {
    private let classifier = DisplayClassifier()

    func testBuiltInAlwaysWins() {
        XCTAssertEqual(
            classifier.classify(isBuiltIn: true, vendorID: 0, name: "Internal", metadata: .init(isVirtual: true, isAirPlay: true, productName: nil)),
            .builtIn
        )
    }

    func testPhysicalExternalRequiresMetadata() {
        XCTAssertEqual(
            classifier.classify(isBuiltIn: false, vendorID: 123, name: "USB-C Monitor", metadata: .init(isVirtual: false, isAirPlay: false, productName: "Monitor")),
            .physicalExternal
        )
        XCTAssertEqual(
            classifier.classify(isBuiltIn: false, vendorID: 123, name: "USB-C Monitor", metadata: nil),
            .unknown
        )
    }

    func testExcludesAirPlaySidecarVirtualAndDisplayLink() {
        XCTAssertEqual(classifier.classify(isBuiltIn: false, vendorID: 1, name: "AirPlay Display", metadata: nil), .airPlay)
        XCTAssertEqual(classifier.classify(isBuiltIn: false, vendorID: 1, name: "Sidecar", metadata: nil), .virtual)
        XCTAssertEqual(classifier.classify(isBuiltIn: false, vendorID: 1, name: "Monitor", metadata: .init(isVirtual: true, isAirPlay: false, productName: nil)), .virtual)
        XCTAssertEqual(classifier.classify(isBuiltIn: false, vendorID: DisplayClassifier.displayLinkVendorID, name: "Dock", metadata: .init(isVirtual: false, isAirPlay: false, productName: nil)), .displayLink)
    }
}
