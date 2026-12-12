import Foundation

protocol RecoveryStoring: AnyObject {
    func load() throws -> DisplaySessionSnapshot?
    func save(_ snapshot: DisplaySessionSnapshot) throws
    func clear() throws
}

final class UserDefaultsRecoveryStore: RecoveryStoring {
    private let defaults: UserDefaults
    private let key: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard, key: String = "activeDisplaySession") {
        self.defaults = defaults
        self.key = key
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func load() throws -> DisplaySessionSnapshot? {
        guard let data = defaults.data(forKey: key) else { return nil }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["schemaVersion"] as? Int
        else {
            throw DisplayManagerError.snapshotFailed("Recovery snapshot is corrupt.")
        }
        guard (3...DisplaySessionSnapshot.currentSchemaVersion).contains(version) else {
            throw DisplayManagerError.snapshotFailed("Unsupported recovery snapshot version \(version).")
        }
        return try decoder.decode(DisplaySessionSnapshot.self, from: data)
    }

    func save(_ snapshot: DisplaySessionSnapshot) throws {
        defaults.set(try encoder.encode(snapshot), forKey: key)
    }

    func clear() throws {
        defaults.removeObject(forKey: key)
    }
}
