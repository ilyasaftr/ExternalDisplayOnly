import Foundation

/// Keyboard backlight state captured before dimming, persisted so a
/// crash or force-quit while dimmed can still restore it on next launch.
struct KeyboardBacklightState: Codable, Equatable, Sendable {
    var brightness: Float
    var autoBrightnessEnabled: Bool?
}

protocol KeyboardStateStoring: AnyObject {
    func load() -> KeyboardBacklightState?
    func save(_ state: KeyboardBacklightState)
    func clear()
}

final class UserDefaultsKeyboardStateStore: KeyboardStateStoring {
    private let defaults: UserDefaults
    private let key: String
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard, key: String = "savedKeyboardBacklightState") {
        self.defaults = defaults
        self.key = key
    }

    func load() -> KeyboardBacklightState? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(KeyboardBacklightState.self, from: data)
    }

    func save(_ state: KeyboardBacklightState) {
        guard let data = try? encoder.encode(state) else { return }
        defaults.set(data, forKey: key)
    }

    func clear() {
        defaults.removeObject(forKey: key)
    }
}
