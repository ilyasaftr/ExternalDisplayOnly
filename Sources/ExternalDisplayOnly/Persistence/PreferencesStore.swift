import Foundation

@MainActor
final class PreferencesStore {
    private enum Key {
        static let launchAtLogin = "launchAtLogin"
        static let dimKeyboard = "dimKeyboard"
        static let advancedLaunchAtLogin = "advancedLaunchAtLogin"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.launchAtLogin: true,
            Key.dimKeyboard: true,
            Key.advancedLaunchAtLogin: false,
        ])
    }

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: Key.launchAtLogin) }
        set { defaults.set(newValue, forKey: Key.launchAtLogin) }
    }

    var dimKeyboard: Bool {
        get { defaults.bool(forKey: Key.dimKeyboard) }
        set { defaults.set(newValue, forKey: Key.dimKeyboard) }
    }

    var advancedLaunchAtLogin: Bool {
        get { defaults.bool(forKey: Key.advancedLaunchAtLogin) }
        set { defaults.set(newValue, forKey: Key.advancedLaunchAtLogin) }
    }
}
