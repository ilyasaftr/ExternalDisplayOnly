import XCTest
@testable import ExternalDisplayOnly

final class PreferencesStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "PreferencesStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    @MainActor
    func testLaunchAtLoginDefaultsOff() {
        let store = PreferencesStore(defaults: defaults)
        XCTAssertFalse(store.launchAtLogin)
    }

    @MainActor
    func testAutomationModeDefaultsToAutomaticAndPersists() {
        let first = PreferencesStore(defaults: defaults)
        XCTAssertEqual(first.automationMode, .automatic)
        first.automationMode = .pausedUntilUndock

        let second = PreferencesStore(defaults: defaults)
        XCTAssertEqual(second.automationMode, .pausedUntilUndock)
    }

    @MainActor
    func testLaunchAtLoginPersistsAcrossStoreInstances() {
        let first = PreferencesStore(defaults: defaults)
        first.launchAtLogin = true

        let second = PreferencesStore(defaults: defaults)
        XCTAssertTrue(second.launchAtLogin)
    }
}
