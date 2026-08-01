import AppKit

/// Builds and owns the status menu: status rows, Launch at Login items,
/// Dim Keyboard, the display diagnostics submenu, and Quit. Behavior
/// beyond menu layout is delegated through closures so this type only
/// knows how to arrange menu items.
@MainActor
final class MenuBuilder {
    // MARK: - Constants

    private static let launchAtLoginTitle = NSLocalizedString("Launch at Login", comment: "")
    private static let launchAtLoginEnabledTitle = NSLocalizedString("Enabled", comment: "")
    private static let launchAtLoginAutoQuitTitle = NSLocalizedString("Auto-quit when no external display", comment: "")
    private static let dimKeyboardTitle = NSLocalizedString("Turn off keyboard backlight", comment: "")
    private static let dimKeyboardUnavailableTitle = NSLocalizedString("Turn off keyboard backlight (unavailable)", comment: "")
    private static let quitTitle = NSLocalizedString("Quit", comment: "")
    private static let donateTitle = NSLocalizedString("♥ Donate", comment: "")
    private static let donateURL = URL(
        string: "https://github.com/sponsors/ilyasaftr"
    )!

    // MARK: - State

    private let menu = NSMenu()
    private let statusMenuItem: NSMenuItem
    private let statusDetailMenuItem: NSMenuItem

    private let launchAtLoginEnabledItem = NSMenuItem(
        title: MenuBuilder.launchAtLoginTitle,
        action: nil,
        keyEquivalent: ""
    )
    private let launchAtLoginAutoQuitItem = NSMenuItem(
        title: MenuBuilder.launchAtLoginAutoQuitTitle,
        action: nil,
        keyEquivalent: ""
    )
    private let dimKeyboardMenuItem = NSMenuItem(
        title: MenuBuilder.dimKeyboardTitle,
        action: nil,
        keyEquivalent: ""
    )
    private let onToggleLaunchAtLogin: () -> Void
    private let onToggleAutoQuit: () -> Void
    private let onToggleDimKeyboard: () -> Void
    private let onQuit: () -> Void

    init(
        statusMenuItem: NSMenuItem,
        statusDetailMenuItem: NSMenuItem,
        onToggleLaunchAtLogin: @escaping () -> Void,
        onToggleAutoQuit: @escaping () -> Void,
        onToggleDimKeyboard: @escaping () -> Void,
        onQuit: @escaping () -> Void
    ) {
        self.statusMenuItem = statusMenuItem
        self.statusDetailMenuItem = statusDetailMenuItem
        self.onToggleLaunchAtLogin = onToggleLaunchAtLogin
        self.onToggleAutoQuit = onToggleAutoQuit
        self.onToggleDimKeyboard = onToggleDimKeyboard
        self.onQuit = onQuit
    }

    /// Assemble the full menu (status rows, launch-at-login items, dim
    /// keyboard, diagnostics, quit) and return it for attachment.
    /// Launch at Login items are only added on macOS 13+ (SMAppService).
    func buildMenu() -> NSMenu {
        statusMenuItem.isEnabled = true
        statusMenuItem.action = nil
        statusMenuItem.target = nil
        statusDetailMenuItem.isEnabled = false
        statusDetailMenuItem.isHidden = true
        menu.addItem(statusMenuItem)
        menu.addItem(statusDetailMenuItem)
        menu.addItem(.separator())

        if #available(macOS 13.0, *) {
            launchAtLoginEnabledItem.target = self
            launchAtLoginEnabledItem.action = #selector(toggleLaunchAtLogin)
            menu.addItem(launchAtLoginEnabledItem)

            launchAtLoginAutoQuitItem.target = self
            launchAtLoginAutoQuitItem.action = #selector(toggleAutoQuit)
            menu.addItem(launchAtLoginAutoQuitItem)
            menu.addItem(.separator())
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

        let quitItem = NSMenuItem(title: Self.quitTitle, action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    /// Reflect the Launch at Login toggle state. No-op on macOS < 13
    /// (the item was never added).
    func synchronizeLaunchAtLogin(isEnabled: Bool, isChecked: Bool) {
        guard #available(macOS 13.0, *) else { return }
        launchAtLoginEnabledItem.state = isChecked ? .on : .off
        launchAtLoginEnabledItem.isEnabled = isEnabled
    }

    /// Reflect the auto-quit toggle state. No-op on macOS < 13.
    /// The item is hidden when Launch at Login is off.
    func synchronizeAutoQuit(enabled: Bool, isVisible: Bool) {
        guard #available(macOS 13.0, *) else { return }
        launchAtLoginAutoQuitItem.state = enabled ? .on : .off
        launchAtLoginAutoQuitItem.isEnabled = true
        launchAtLoginAutoQuitItem.isHidden = !isVisible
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

    @objc private func toggleLaunchAtLogin() {
        onToggleLaunchAtLogin()
    }

    @objc private func toggleAutoQuit() {
        onToggleAutoQuit()
    }

    @objc private func toggleDimKeyboard() {
        onToggleDimKeyboard()
    }

    @objc private func quit() {
        onQuit()
    }

    @objc private func openDonate() {
        NSWorkspace.shared.open(Self.donateURL)
    }
}
