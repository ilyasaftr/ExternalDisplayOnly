import AppKit
import Darwin

/// Builds the status menu lazily: items are created when the menu is
/// about to open and released when it closes, so the idle process holds
/// no menu objects or localized title strings. Behavior beyond menu
/// layout is delegated through closures.
@MainActor
final class MenuBuilder: NSObject, NSMenuDelegate {
    private static let donateURL = URL(
        string: "https://github.com/sponsors/ilyasaftr"
    )!

    private let menu = NSMenu()
    private let statusMenuItem: NSMenuItem
    private let statusDetailMenuItem: NSMenuItem

    // Latest state, applied to items when the menu is built.
    private var mode: AutomationMode = .automatic
    private var hardwareOptInVisible = false
    private var launchAtLoginEnabled = true
    private var launchAtLoginChecked = false
    private var dimKeyboardEnabled = false
    private var dimKeyboardAvailable = true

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
        super.init()
        menu.delegate = self
    }

    /// The empty menu to attach at launch. Items appear on open.
    func buildMenu() -> NSMenu { menu }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu.numberOfItems == 0 else { return }
        buildItems(into: menu)
    }

    func menuDidClose(_ menu: NSMenu) {
        menu.removeAllItems()
        // Return freed menu pages to the OS so idle footprint drops
        // back after the menu closes.
        DispatchQueue.main.async {
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    private func buildItems(into menu: NSMenu) {
        statusMenuItem.isEnabled = true
        statusMenuItem.action = nil
        statusMenuItem.target = nil
        statusDetailMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(statusDetailMenuItem)
        menu.addItem(.separator())

        menu.addItem(modeItem(
            title: NSLocalizedString("Automatic", comment: ""),
            action: #selector(selectAutomatic),
            isOn: mode == .automatic
        ))
        let pausedItem = modeItem(
            title: NSLocalizedString("Paused until undock", comment: ""),
            action: #selector(selectPaused),
            isOn: mode == .pausedUntilUndock,
            keyEquivalent: "p"
        )
        pausedItem.keyEquivalentModifierMask = [.control, .option, .command]
        menu.addItem(pausedItem)
        menu.addItem(modeItem(
            title: NSLocalizedString("Off", comment: ""),
            action: #selector(selectOff),
            isOn: mode == .off
        ))
        menu.addItem(.separator())

        menu.addItem(actionItem(
            title: NSLocalizedString("Restore built-in display now", comment: ""),
            action: #selector(restoreNow)
        ))
        if hardwareOptInVisible {
            menu.addItem(actionItem(
                title: NSLocalizedString("Allow on this Mac…", comment: ""),
                action: #selector(allowHardware)
            ))
        }
        menu.addItem(.separator())

        if #available(macOS 13.0, *) {
            let item = actionItem(
                title: NSLocalizedString("Launch at Login", comment: ""),
                action: #selector(toggleLaunchAtLogin)
            )
            item.state = launchAtLoginChecked ? .on : .off
            item.isEnabled = launchAtLoginEnabled
            menu.addItem(item)
        }

        let dimItem = actionItem(
            title: dimKeyboardAvailable
                ? NSLocalizedString("Turn off keyboard backlight", comment: "")
                : NSLocalizedString(
                    "Turn off keyboard backlight (unavailable)", comment: ""
                ),
            action: #selector(toggleDimKeyboard)
        )
        dimItem.state = dimKeyboardAvailable && dimKeyboardEnabled ? .on : .off
        dimItem.isEnabled = dimKeyboardAvailable
        menu.addItem(dimItem)
        menu.addItem(.separator())

        menu.addItem(actionItem(
            title: NSLocalizedString("♥ Donate", comment: ""),
            action: #selector(openDonate)
        ))
        let version = Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "0.0.0"
        let versionItem = NSMenuItem(
            title: "v\(version)", action: nil, keyEquivalent: ""
        )
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(.separator())

        menu.addItem(actionItem(
            title: NSLocalizedString("Quit", comment: ""),
            action: #selector(quit),
            keyEquivalent: "q"
        ))
    }

    private func modeItem(
        title: String,
        action: Selector,
        isOn: Bool,
        keyEquivalent: String = ""
    ) -> NSMenuItem {
        let item = actionItem(
            title: title, action: action, keyEquivalent: keyEquivalent
        )
        item.state = isOn ? .on : .off
        return item
    }

    private func actionItem(
        title: String,
        action: Selector,
        keyEquivalent: String = ""
    ) -> NSMenuItem {
        let item = NSMenuItem(
            title: title, action: action, keyEquivalent: keyEquivalent
        )
        item.target = self
        return item
    }

    // MARK: - State sync (stored, applied on next open)

    func synchronizeMode(_ mode: AutomationMode) {
        self.mode = mode
    }

    func synchronizeHardwareOptIn(isVisible: Bool) {
        hardwareOptInVisible = isVisible
    }

    func synchronizeLaunchAtLogin(isEnabled: Bool, isChecked: Bool) {
        launchAtLoginEnabled = isEnabled
        launchAtLoginChecked = isChecked
    }

    func synchronizeDimKeyboard(enabled: Bool, isAvailable: Bool) {
        dimKeyboardEnabled = enabled
        dimKeyboardAvailable = isAvailable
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
