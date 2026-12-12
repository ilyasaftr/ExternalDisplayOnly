import XCTest
@testable import ExternalDisplayOnly

@MainActor
final class KeyboardBrightnessPolicyTests: XCTestCase {
    func testDimSavesAndZeros() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.75, autoBrightness: true)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()

        XCTAssertEqual(adapter.savedGetCount, 1, "should read current brightness once")
        XCTAssertEqual(adapter.setValues, [0.0])
        XCTAssertEqual(adapter.autoBrightnessValues, [false])
    }

    func testRestoreUsesSavedValueAndAutoBrightness() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.5, autoBrightness: true)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()
        policy.restore()

        XCTAssertEqual(adapter.setValues, [0.0, 0.5])
        XCTAssertEqual(adapter.autoBrightnessValues, [false, true])
    }

    func testDimIsIdempotent() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.8)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()
        policy.dim() // second call should no-op
        policy.dim()

        XCTAssertEqual(adapter.setValues, [0.0], "only one set call")
    }

    func testRestoreIsIdempotent() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.6)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()
        policy.restore()
        policy.restore() // second call should no-op

        XCTAssertEqual(adapter.setValues, [0.0, 0.6], "only one restore set")
    }

    func testDimWhenAlreadyZeroStillDisablesAutoBrightness() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.0, autoBrightness: true)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()

        XCTAssertEqual(adapter.autoBrightnessValues, [false])
        policy.restore()
        XCTAssertEqual(adapter.setValues, [0.0, 0.0])
        XCTAssertEqual(adapter.autoBrightnessValues, [false, true])
    }

    func testUnavailableAdapterNoOps() {
        let adapter = FakeKeyboardBrightnessAdapter(isAvailable: false)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()
        policy.restore()

        XCTAssertEqual(adapter.setValues, [])
        XCTAssertEqual(adapter.savedGetCount, 0)
    }

    func testDimOnlyReadsOncePerCycle() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.9)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()
        let afterDimGetCount = adapter.savedGetCount

        policy.dim()
        XCTAssertEqual(adapter.savedGetCount, afterDimGetCount, "second dim should not re-read")
    }

    func testSavedStateSurvivesRelaunchAndRestores() {
        let store = FakeKeyboardStateStore()
        let firstAdapter = FakeKeyboardBrightnessAdapter(current: 0.7, autoBrightness: true)
        var first = KeyboardBrightnessPolicy(adapter: firstAdapter, store: store)
        first.dim()
        XCTAssertNotNil(store.state)

        // Simulate a crash and relaunch: new policy, same store,
        // keyboard currently at zero.
        let secondAdapter = FakeKeyboardBrightnessAdapter(current: 0.0, autoBrightness: false)
        var second = KeyboardBrightnessPolicy(adapter: secondAdapter, store: store)
        XCTAssertTrue(second.hasSavedState)

        second.restore()

        XCTAssertEqual(secondAdapter.setValues, [0.7])
        XCTAssertEqual(secondAdapter.autoBrightnessValues, [true])
        XCTAssertNil(store.state)
    }

    func testRecoveredStateIsNotOverwrittenByDim() {
        let store = FakeKeyboardStateStore()
        store.state = KeyboardBacklightState(brightness: 0.7, autoBrightnessEnabled: true)
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.0, autoBrightness: false)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: store)

        policy.dim()

        XCTAssertEqual(store.state?.brightness, 0.7, "recovered state must not be overwritten")
        XCTAssertEqual(adapter.setValues, [0.0], "dim is re-applied once after relaunch")
        XCTAssertEqual(adapter.savedGetCount, 0, "current brightness is not re-read")
    }

    func testDimDoesNotTouchAutoBrightnessWhenValueUnknown() {
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.5, autoBrightness: nil)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: FakeKeyboardStateStore())

        policy.dim()
        policy.restore()

        XCTAssertEqual(adapter.autoBrightnessValues, [])
        XCTAssertEqual(adapter.setValues, [0.0, 0.5])
    }

    func testRestoreKeepsRecordWhenAdapterUnavailable() {
        let store = FakeKeyboardStateStore()
        store.state = KeyboardBacklightState(brightness: 0.7, autoBrightnessEnabled: true)
        let adapter = FakeKeyboardBrightnessAdapter(isAvailable: false)
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: store)

        policy.restore()

        XCTAssertNotNil(store.state)
        XCTAssertTrue(policy.hasSavedState)
    }

    func testRestoreKeepsRecordWhenAutoBrightnessSetterUnsupported() {
        let store = FakeKeyboardStateStore()
        store.state = KeyboardBacklightState(brightness: 0.7, autoBrightnessEnabled: true)
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.0, autoBrightness: false)
        adapter.autoBrightnessSetterSupported = false
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: store)

        policy.restore()

        XCTAssertEqual(adapter.setValues, [0.7])
        XCTAssertNotNil(store.state)
        XCTAssertTrue(policy.hasSavedState)
    }

    func testDimAfterUnsupportedAutoBrightnessRestoreReapplies() {
        let store = FakeKeyboardStateStore()
        let adapter = FakeKeyboardBrightnessAdapter(current: 0.7, autoBrightness: true)
        adapter.autoBrightnessSetterSupported = false
        var policy = KeyboardBrightnessPolicy(adapter: adapter, store: store)

        policy.dim()
        policy.restore()
        policy.dim()

        XCTAssertEqual(adapter.setValues, [0.0, 0.7, 0.0])
    }
}

// MARK: - Fakes

@MainActor
private final class FakeKeyboardBrightnessAdapter: KeyboardBrightnessControlling {
    let isAvailable: Bool
    let stubBrightness: Float?
    let stubAutoBrightness: Bool?

    init(current: Float, autoBrightness: Bool? = nil) {
        isAvailable = true
        stubBrightness = current
        stubAutoBrightness = autoBrightness
    }

    init(isAvailable: Bool) {
        self.isAvailable = isAvailable
        stubBrightness = nil
        stubAutoBrightness = nil
    }

    private(set) var setValues: [Float] = []
    private(set) var savedGetCount = 0
    private(set) var autoBrightnessValues: [Bool] = []

    func currentBrightness() -> Float? {
        savedGetCount += 1
        return stubBrightness
    }

    func setBrightness(_ value: Float) {
        setValues.append(value)
    }

    func isAutoBrightnessEnabled() -> Bool? {
        stubAutoBrightness
    }

    var autoBrightnessSetterSupported = true

    @discardableResult
    func setAutoBrightness(_ enabled: Bool) -> Bool {
        guard autoBrightnessSetterSupported else { return false }
        autoBrightnessValues.append(enabled)
        return true
    }
}

private final class FakeKeyboardStateStore: KeyboardStateStoring {
    var state: KeyboardBacklightState?

    func load() -> KeyboardBacklightState? { state }
    func save(_ state: KeyboardBacklightState) { self.state = state }
    func clear() { state = nil }
}
