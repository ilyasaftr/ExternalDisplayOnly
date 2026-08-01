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
    func testDefaultsEnableLaunchAtLogin() {
        let store = PreferencesStore(defaults: defaults)
        XCTAssertTrue(store.launchAtLogin)
    }

    @MainActor
    func testLaunchAtLoginPersistsAcrossStoreInstances() {
        let first = PreferencesStore(defaults: defaults)
        first.launchAtLogin = false

        let second = PreferencesStore(defaults: defaults)
        XCTAssertFalse(second.launchAtLogin)
    }
}
