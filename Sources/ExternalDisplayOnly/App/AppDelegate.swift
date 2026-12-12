import AppKit

/// Composition root and application lifecycle handler. Everything else is
/// delegated: the menu bar UI lives in `StatusItemController`/`MenuBuilder`,
/// and the display subsystem is assembled in `startDisplayObservation()`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItemController = StatusItemController()
    private var menuBuilder: MenuBuilder?
    private let preferencesStore = PreferencesStore()
    private var coordinator: DisplayCoordinator?
    private var eventMonitor: DisplayEventMonitor?
    private var displayManager: TransactionalDisplayManager?
    private var hotKeyManager: HotKeyManager?
    private var keyboardBrightness = KeyboardBrightnessPolicy(
        adapter: KeyboardBrightnessAdapter()
    )
    private var currentStatus: AutomationStatus = .starting
    private var loginItemError: String?

    private var hardwareOptInRequired: Bool {
        HardwareGate.currentRequiresOptIn && !preferencesStore.riskyHardwareOptIn
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setUpMenuBar()
        configureLoginItemFromPreference()
        startDisplayObservation()
        let hotKeyManager = HotKeyManager { [weak self] in
            self?.togglePause()
        }
        hotKeyManager.register()
        self.hotKeyManager = hotKeyManager
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard displayManager?.sessionIsActive == true else {
            keyboardBrightness.restore()
            return .terminateNow
        }
        do {
            keyboardBrightness.restore()
            try displayManager?.restore(reason: .applicationTermination)
            return .terminateNow
        } catch {
            // Quit is cancelled; re-dim so the still-docked state is
            // consistent.
            if preferencesStore.dimKeyboard {
                keyboardBrightness.dim()
            }
            update(
                status: .failed(
                    "Quit cancelled because restoration failed: \(error.localizedDescription)"
                ),
                inventory: nil
            )
            showError(
                title: "Built-in Display Could Not Be Restored",
                message: "External Display Only will remain open so you can try Quit again. "
                    + error.localizedDescription
            )
            return .terminateCancel
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager?.unregister()
        eventMonitor?.stop()
    }

    // MARK: - Menu bar

    private func setUpMenuBar() {
        let menuBuilder = MenuBuilder(
            statusMenuItem: statusItemController.statusMenuItem,
            statusDetailMenuItem: statusItemController.statusDetailMenuItem,
            onSelectMode: { [weak self] mode in
                self?.selectMode(mode)
            },
            onRestoreNow: { [weak self] in
                self?.coordinator?.restoreNow()
            },
            onAllowHardware: { [weak self] in
                self?.allowHardware()
            },
            onToggleLaunchAtLogin: { [weak self] in
                if #available(macOS 13.0, *) {
                    self?.toggleLaunchAtLogin()
                }
            },
            onToggleDimKeyboard: { [weak self] in
                self?.toggleDimKeyboard()
            },
            onQuit: { [weak self] in
                self?.quit()
            }
        )
        self.menuBuilder = menuBuilder
        statusItemController.setUp()
        statusItemController.attach(menu: menuBuilder.buildMenu())
        menuBuilder.synchronizeMode(preferencesStore.automationMode)
        menuBuilder.synchronizeHardwareOptIn(isVisible: hardwareOptInRequired)
    }

    /// System Settings is the source of truth for the login item.
    /// First launch asks; later external changes are respected instead
    /// of being re-registered over.
    private func configureLoginItemFromPreference() {
        defer { preferencesStore.hasCompletedFirstLaunch = true }
        guard #available(macOS 13.0, *) else { return }
        let manager = LoginItemManager()
        switch manager.state {
        case .enabled, .requiresApproval:
            preferencesStore.launchAtLogin = true
        case .disabled:
            if !preferencesStore.hasCompletedFirstLaunch {
                askAboutLaunchAtLogin(manager: manager)
            } else if preferencesStore.launchAtLogin {
                // Disabled in System Settings; respect it.
                preferencesStore.launchAtLogin = false
            }
        case .unavailable:
            break
        }
        synchronizeLaunchAtLoginState(with: manager)
    }

    @available(macOS 13.0, *)
    private func askAboutLaunchAtLogin(manager: LoginItemManager) {
        let alert = NSAlert()
        alert.messageText = "Launch External Display Only at login?"
        alert.informativeText = "The app can start automatically when you log in "
            + "so docking just works. You can change this anytime from the menu."
        alert.addButton(withTitle: "Launch at Login")
        alert.addButton(withTitle: "Not Now")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            try manager.setEnabled(true)
            preferencesStore.launchAtLogin = true
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
        }
    }

    // MARK: - Display observation

    private func startDisplayObservation() {
        let inventory = CoreGraphicsDisplayInventory()
        let backend = CoreGraphicsDisplayBackend(
            inventoryProvider: inventory,
            softDisconnect: SoftDisconnectAdapter()
        )
        let manager = TransactionalDisplayManager(
            backend: backend,
            recoveryStore: UserDefaultsRecoveryStore()
        )
        displayManager = manager

        if !manager.hasPendingRecovery {
            // A keyboard recovery record can outlive the display
            // snapshot (crash between clearing it and reporting the
            // restore). It belongs to no live session, so restore it.
            keyboardBrightness.restore()
        }
        if manager.hasPendingRecovery {
            do {
                try manager.restore(reason: .interruptedSession)
                // The keyboard state saved before the crash belongs to
                // the interrupted session; restore it now even if
                // automation cannot run. If still docked and automation
                // re-disconnects, dimming saves the restored values.
                keyboardBrightness.restore()
            } catch {
                update(
                    status: .failed(
                        "Interrupted-session recovery failed: \(error.localizedDescription)"
                    ),
                    inventory: nil
                )
            }
        }

        coordinator = DisplayCoordinator(
            manager: manager,
            mode: preferencesStore.automationMode,
            hardwareOptInRequired: hardwareOptInRequired,
            modeDidChange: { [weak self] mode in
                self?.preferencesStore.automationMode = mode
                self?.menuBuilder?.synchronizeMode(mode)
            },
            statusDidChange: { [weak self] status, inventory in
                self?.update(status: status, inventory: inventory)
            }
        )
        let eventMonitor = DisplayEventMonitor()
        eventMonitor.start { [weak self] in
            self?.coordinator?.scheduleReconciliation()
        }
        self.eventMonitor = eventMonitor
        coordinator?.start()
    }

    // MARK: - Status updates

    private func update(status: AutomationStatus, inventory: DisplayInventory?) {
        currentStatus = status
        statusItemController.apply(status: status)
        synchronizeLaunchAtLoginState()
        menuBuilder?.synchronizeHardwareOptIn(isVisible: hardwareOptInRequired)
        applyKeyboardBrightness()
        synchronizeDimKeyboardState()
    }

    private func applyKeyboardBrightness() {
        guard preferencesStore.dimKeyboard else {
            keyboardBrightness.restore()
            return
        }
        switch currentStatus {
        case .softDisconnectActive:
            keyboardBrightness.dim()
        case .builtInActive:
            // Covers undock, pause/off, manual restore, and startup
            // recovery of a state saved before a crash.
            keyboardBrightness.restore()
        case .starting, .restoring, .unsupported, .failed:
            break
        }
    }

    @available(macOS 13.0, *)
    private func synchronizeLaunchAtLoginState(with manager: LoginItemManager) {
        let state = manager.state
        let isUnavailable: Bool
        switch state {
        case .unavailable: isUnavailable = true
        case .enabled, .disabled, .requiresApproval: isUnavailable = false
        }
        menuBuilder?.synchronizeLaunchAtLogin(
            isEnabled: !isUnavailable,
            isChecked: state == .enabled || state == .requiresApproval
        )
    }

    /// No-op fallback for macOS < 13.
    private func synchronizeLaunchAtLoginState() {
        if #available(macOS 13.0, *) {
            synchronizeLaunchAtLoginState(with: LoginItemManager())
        }
    }

    private func synchronizeDimKeyboardState() {
        menuBuilder?.synchronizeDimKeyboard(
            enabled: preferencesStore.dimKeyboard,
            isAvailable: keyboardBrightness.isAvailable
        )
    }

    // MARK: - Actions

    private func selectMode(_ mode: AutomationMode) {
        preferencesStore.automationMode = mode
        menuBuilder?.synchronizeMode(mode)
        coordinator?.setMode(mode)
    }

    private func togglePause() {
        selectMode(
            preferencesStore.automationMode == .pausedUntilUndock
                ? .automatic
                : .pausedUntilUndock
        )
    }

    private func allowHardware() {
        let alert = NSAlert()
        alert.messageText = "Allow turning off the built-in display on this Mac?"
        alert.informativeText = "On this Mac, turning the built-in display back on "
            + "after it has been turned off may require a restart. "
            + "External Display Only will not turn it off until you allow it."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        preferencesStore.riskyHardwareOptIn = true
        menuBuilder?.synchronizeHardwareOptIn(isVisible: false)
        coordinator?.setHardwareOptInRequired(false)
    }

    @available(macOS 13.0, *)
    private func toggleLaunchAtLogin() {
        let manager = LoginItemManager()
        if manager.state == .requiresApproval {
            // The user must approve in System Settings; take them there.
            if let url = URL(
                string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension"
            ) {
                NSWorkspace.shared.open(url)
            }
            return
        }
        let desired = manager.state != .enabled
        do {
            try manager.setEnabled(desired)
            preferencesStore.launchAtLogin = desired
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
            showError(
                title: "Launch at Login Could Not Be Changed",
                message: error.localizedDescription
            )
        }
        synchronizeLaunchAtLoginState(with: manager)
    }

    private func toggleDimKeyboard() {
        preferencesStore.dimKeyboard.toggle()
        synchronizeDimKeyboardState()
        applyKeyboardBrightness()
    }

    private func quit() {
        NSApp.terminate(nil)
    }

    private func showError(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .critical
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
