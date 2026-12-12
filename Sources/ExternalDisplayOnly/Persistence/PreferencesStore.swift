import Foundation

@MainActor
final class PreferencesStore {
    private enum Key {
        static let launchAtLogin = "launchAtLogin"
        static let dimKeyboard = "dimKeyboard"
        static let automationMode = "automationMode"
        static let hasCompletedFirstLaunch = "hasCompletedFirstLaunch"
        static let riskyHardwareOptIn = "riskyHardwareOptIn"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            // Launch at Login is opt-in: the app asks on first launch
            // instead of registering itself silently.
            Key.launchAtLogin: false,
            Key.dimKeyboard: true,
            Key.automationMode: AutomationMode.automatic.rawValue,
            Key.hasCompletedFirstLaunch: false,
            Key.riskyHardwareOptIn: false,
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

    var automationMode: AutomationMode {
        get {
            AutomationMode(rawValue: defaults.string(forKey: Key.automationMode) ?? "")
                ?? .automatic
        }
        set { defaults.set(newValue.rawValue, forKey: Key.automationMode) }
    }

    var hasCompletedFirstLaunch: Bool {
        get { defaults.bool(forKey: Key.hasCompletedFirstLaunch) }
        set { defaults.set(newValue, forKey: Key.hasCompletedFirstLaunch) }
    }

    /// The user explicitly allowed soft-disconnect on hardware where
    /// reconnecting the built-in display may require a restart.
    var riskyHardwareOptIn: Bool {
        get { defaults.bool(forKey: Key.riskyHardwareOptIn) }
        set { defaults.set(newValue, forKey: Key.riskyHardwareOptIn) }
    }
}
