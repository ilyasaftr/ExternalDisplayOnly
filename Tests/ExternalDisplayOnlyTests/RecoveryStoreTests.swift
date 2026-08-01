import XCTest
@testable import ExternalDisplayOnly

final class RecoveryStoreTests: XCTestCase {
    func testSnapshotRoundTripAndClear() throws {
        let suite = "RecoveryStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsRecoveryStore(defaults: defaults, key: "recovery")
        let snapshot = DisplaySessionSnapshot(
            createdAt: Date(timeIntervalSince1970: 100),
            builtInIdentity: .init(vendorID: 1, modelID: 2, serialNumber: 3, unitNumber: 4),
            builtInLastRuntimeID: 42
        )

        try store.save(snapshot)
        XCTAssertEqual(try store.load(), snapshot)
        try store.clear()
        XCTAssertNil(try store.load())
    }

    func testRejectsUnsupportedSnapshotSchema() throws {
        let suite = "RecoveryStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "recovery"
        let store = UserDefaultsRecoveryStore(defaults: defaults, key: key)
        let snapshot = DisplaySessionSnapshot(
            builtInIdentity: .init(vendorID: 1, modelID: 2, serialNumber: 3, unitNumber: 4),
            builtInLastRuntimeID: 1
        )
        try store.save(snapshot)
        let data = try XCTUnwrap(defaults.data(forKey: key))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["schemaVersion"] = 2
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: key)

        XCTAssertThrowsError(try store.load())
    }

    func testRejectsCorruptSnapshot() throws {
        let suite = "RecoveryStoreTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not-json".utf8), forKey: "recovery")
        let store = UserDefaultsRecoveryStore(defaults: defaults, key: "recovery")

        XCTAssertThrowsError(try store.load())
    }
}
