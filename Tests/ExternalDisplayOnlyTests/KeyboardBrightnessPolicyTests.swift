import XCTest
@testable import ExternalDisplayOnly

@MainActor
final class KeyboardBrightnessPolicyTests: XCTestCase {
    func testDimSavesAndZeros() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.75)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()

        XCTAssertEqual(adapter.savedGetCount, 1, "should read current brightness once")
        XCTAssertEqual(adapter.setValues, [0.0])
        XCTAssertEqual(adapter.autoBrightnessDisabled, true)
    }

    func testRestoreUsesSavedValue() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.5)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()
        policy.restore()

        XCTAssertEqual(adapter.setValues, [0.0, 0.5])
    }

    func testDimIsIdempotent() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.8)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()
        policy.dim() // second call should no-op
        policy.dim()

        XCTAssertEqual(adapter.setValues, [0.0], "only one set call")
    }

    func testRestoreIsIdempotent() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.6)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()
        policy.restore()
        policy.restore() // second call should no-op

        XCTAssertEqual(adapter.setValues, [0.0, 0.6], "only one restore set")
    }

    func testDimWhenAlreadyZeroDoesNotSave() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.0)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()

        XCTAssertEqual(adapter.setValues, [], "no set when already zero")
        // Restore is a no-op because nothing was saved.
        policy.restore()
        XCTAssertEqual(adapter.setValues, [])
    }

    func testUnavailableAdapterNoOps() {
        let adapter = FakeKeyboardBrightnessAdapter(isAvailable: false)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()
        policy.restore()

        XCTAssertEqual(adapter.setValues, [])
        XCTAssertEqual(adapter.savedGetCount, 0)
    }

    func testDimOnlyReadsOncePerCycle() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.9)
        var policy = KeyboardBrightnessPolicy(adapter: adapter)

        policy.dim()
        let afterDimGetCount = adapter.savedGetCount

        policy.dim()
        XCTAssertEqual(adapter.savedGetCount, afterDimGetCount, "second dim should not re-read")
    }
}

// MARK: - Fake

@MainActor
private final class FakeKeyboardBrightnessAdapter: KeyboardBrightnessControlling {
    let isAvailable: Bool
    let stubBrightness: Float?

    init(current: Float) {
        isAvailable = true
        stubBrightness = current
    }

    init(isAvailable: Bool) {
        self.isAvailable = isAvailable
        stubBrightness = nil
    }

    private(set) var setValues: [Float] = []
    private(set) var savedGetCount = 0
    private(set) var autoBrightnessDisabled = false

    func currentBrightness() -> Float? {
        savedGetCount += 1
        return stubBrightness
    }

    func setBrightness(_ value: Float) {
        setValues.append(value)
    }

    func disableAutoBrightness() {
        autoBrightnessDisabled = true
    }
}
