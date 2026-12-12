import AppKit

/// Builds and owns the status menu: status rows, automation mode,
/// manual restore, hardware opt-in, Launch at Login, Dim Keyboard,
/// and Quit. Behavior beyond menu layout is delegated through closures
/// so this type only knows how to arrange menu items.
@MainActor
final class MenuBuilder {
    // MARK: - Constants

    private static let automaticTitle = NSLocalizedString("Automatic", comment: "")
    private static let pausedTitle = NSLocalizedString("Paused until undock", comment: "")
    private static let offTitle = NSLocalizedString("Off", comment: "")
    private static let restoreNowTitle = NSLocalizedString(
        "Restore built-in display now", comment: ""
    )
    private static let allowHardwareTitle = NSLocalizedString(
        "Allow on this Mac…", comment: ""
    )
    private static let launchAtLoginTitle = NSLocalizedString("Launch at Login", comment: "")
    private static let dimKeyboardTitle = NSLocalizedString("Turn off keyboard backlight", comment: "")
    private static let dimKeyboardUnavailableTitle = NSLocalizedString(
        "Turn off keyboard backlight (unavailable)", comment: ""
    )
    private static let quitTitle = NSLocalizedString("Quit", comment: "")
    private static let donateTitle = NSLocalizedString("♥ Donate", comment: "")
    private static let donateURL = URL(
        string: "https://github.com/sponsors/ilyasaftr"
    )!

    // MARK: - State

    private let menu = NSMenu()
    private let statusMenuItem: NSMenuItem
    private let statusDetailMenuItem: NSMenuItem

    private let automaticItem = NSMenuItem(
        title: MenuBuilder.automaticTitle, action: nil, keyEquivalent: ""
    )
    private let pausedItem = NSMenuItem(
        title: MenuBuilder.pausedTitle, action: nil, keyEquivalent: "p"
    )
    private let offItem = NSMenuItem(
        title: MenuBuilder.offTitle, action: nil, keyEquivalent: ""
    )
    private let restoreNowItem = NSMenuItem(
        title: MenuBuilder.restoreNowTitle, action: nil, keyEquivalent: ""
    )
    private let allowHardwareItem = NSMenuItem(
        title: MenuBuilder.allowHardwareTitle, action: nil, keyEquivalent: ""
    )
    private let launchAtLoginItem = NSMenuItem(
        title: MenuBuilder.launchAtLoginTitle, action: nil, keyEquivalent: ""
    )
    private let dimKeyboardMenuItem = NSMenuItem(
        title: MenuBuilder.dimKeyboardTitle, action: nil, keyEquivalent: ""
    )

    private let onSelectMode: (AutomationMode) -> Void
    private let onRestoreNow: () -> Void
    private let onAllowHardware: () -> Void
    private let onToggleLaunchAtLogin: () -> Void
    private let onToggleDimKeyboard: () -> Void
    private let onQuit: () -> Void

    init(
        statusMenuItem: NSMenuItem,
        statusDetailMenuItem: NSMenuItem,
        onSelectMode: @escaping (AutomationMode) -> Void,
        onRestoreNow: @escaping () -> Void,
        onAllowHardware: @escaping () -> Void,
        onToggleLaunchAtLogin: @escaping () -> Void,
        onToggleDimKeyboard: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.statusMenuItem = statusMenuItem
        self.statusDetailMenuItem = statusDetailMenuItem
        self.onSelectMode = onSelectMode
        self.onRestoreNow = onRestoreNow
        self.onAllowHardware = onAllowHardware
        self.onToggleLaunchAtLogin = onToggleLaunchAtLogin
        self.onToggleDimKeyboard = onToggleDimKeyboard
        self.onQuit = onQuit
    }

    /// Assemble the full menu and return it for attachment.
    /// Launch at Login is only added on macOS 13+ (SMAppService).
    func buildMenu() -> NSMenu {
        statusMenuItem.isEnabled = true
        statusMenuItem.action = nil
        statusMenuItem.target = nil
        statusDetailMenuItem.isEnabled = false
        statusDetailMenuItem.isHidden = true
        menu.addItem(statusMenuItem)
        menu.addItem(statusDetailMenuItem)
        menu.addItem(.separator())

        automaticItem.target = self
        automaticItem.action = #selector(selectAutomatic)
        menu.addItem(automaticItem)

        pausedItem.target = self
        pausedItem.action = #selector(selectPaused)
        pausedItem.keyEquivalentModifierMask = [.control, .option, .command]
        menu.addItem(pausedItem)

        offItem.target = self
        offItem.action = #selector(selectOff)
        menu.addItem(offItem)
        menu.addItem(.separator())

        restoreNowItem.target = self
        restoreNowItem.action = #selector(restoreNow)
        menu.addItem(restoreNowItem)

        allowHardwareItem.target = self
        allowHardwareItem.action = #selector(allowHardware)
        allowHardwareItem.isHidden = true
        menu.addItem(allowHardwareItem)
        menu.addItem(.separator())

        if #available(macOS 13.0, *) {
            launchAtLoginItem.target = self
            launchAtLoginItem.action = #selector(toggleLaunchAtLogin)
            menu.addItem(launchAtLoginItem)
        }

        dimKeyboardMenuItem.target = self
        dimKeyboardMenuItem.action = #selector(toggleDimKeyboard)
        menu.addItem(dimKeyboardMenuItem)
        menu.addItem(.separator())

        let donateItem = NSMenuItem(
            title: Self.donateTitle,
            action: #selector(openDonate),
            keyEquivalent: ""
        )
        donateItem.target = self
        menu.addItem(donateItem)

        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.0.0"
        let versionItem = NSMenuItem(
            title: "v\(version)",
            action: nil,
            keyEquivalent: ""
        )
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: Self.quitTitle, action: #selector(quit), keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    func synchronizeMode(_ mode: AutomationMode) {
        automaticItem.state = mode == .automatic ? .on : .off
        pausedItem.state = mode == .pausedUntilUndock ? .on : .off
        offItem.state = mode == .off ? .on : .off
    }

    func synchronizeHardwareOptIn(isVisible: Bool) {
        allowHardwareItem.isHidden = !isVisible
    }

    /// Reflect the Launch at Login toggle state. No-op on macOS < 13
    /// (the item was never added).
    func synchronizeLaunchAtLogin(isEnabled: Bool, isChecked: Bool) {
        guard #available(macOS 13.0, *) else { return }
        launchAtLoginItem.state = isChecked ? .on : .off
        launchAtLoginItem.isEnabled = isEnabled
    }

    /// Reflect the Dim Keyboard toggle state. When the hardware has no
    /// backlight (`isAvailable == false`), the item is greyed out.
    func synchronizeDimKeyboard(enabled: Bool, isAvailable: Bool) {
        if isAvailable {
            dimKeyboardMenuItem.title = Self.dimKeyboardTitle
            dimKeyboardMenuItem.state = enabled ? .on : .off
            dimKeyboardMenuItem.isEnabled = true
        } else {
            dimKeyboardMenuItem.title = Self.dimKeyboardUnavailableTitle
            dimKeyboardMenuItem.state = .off
            dimKeyboardMenuItem.isEnabled = false
        }
    }

    @objc private func selectAutomatic() { onSelectMode(.automatic) }
    @objc private func selectPaused() { onSelectMode(.pausedUntilUndock) }
    @objc private func selectOff() { onSelectMode(.off) }
    @objc private func restoreNow() { onRestoreNow() }
    @objc private func allowHardware() { onAllowHardware() }
    @objc private func toggleLaunchAtLogin() { onToggleLaunchAtLogin() }
    @objc private func toggleDimKeyboard() { onToggleDimKeyboard() }
    @objc private func quit() { onQuit() }

    @objc private func openDonate() {
        NSWorkspace.shared.open(Self.donateURL)
    }
}
