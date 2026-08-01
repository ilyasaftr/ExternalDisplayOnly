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
    private var keyboardBrightness = KeyboardBrightnessPolicy(
        adapter: KeyboardBrightnessAdapter()
    )
    private var currentStatus: AutomationStatus = .starting
    private var loginItemError: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setUpMenuBar()
        configureLoginItemFromPreference()
        startDisplayObservation()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard displayManager?.sessionIsActive == true else { return .terminateNow }
        do {
            keyboardBrightness.restore()
            try displayManager?.restore(reason: .applicationTermination)
            return .terminateNow
        } catch {
            update(status: .failed("Quit cancelled because restoration failed: \(error.localizedDescription)"), inventory: nil)
            showError(
                title: "Built-in Display Could Not Be Restored",
                message: "External Display Only will remain open so you can try Quit again. \(error.localizedDescription)"
            )
            return .terminateCancel
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        eventMonitor?.stop()
    }

    // MARK: - Menu bar

    private func setUpMenuBar() {
        let menuBuilder = MenuBuilder(
            statusMenuItem: statusItemController.statusMenuItem,
            statusDetailMenuItem: statusItemController.statusDetailMenuItem,
            onToggleLaunchAtLogin: { [weak self] in
                if #available(macOS 13.0, *) {
                    self?.toggleLaunchAtLogin()
                }
            },
            onToggleAutoQuit: { [weak self] in
                if #available(macOS 13.0, *) {
                    self?.toggleAutoQuit()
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
    }

    private func configureLoginItemFromPreference() {
        if #available(macOS 13.0, *) {
            let manager = LoginItemManager()
            guard preferencesStore.launchAtLogin else {
                synchronizeLaunchAtLoginState(with: manager)
                return
            }
            do {
                try manager.setEnabled(true)
                loginItemError = nil
            } catch {
                loginItemError = error.localizedDescription
            }
            synchronizeLaunchAtLoginState(with: manager)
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

        if manager.hasPendingRecovery {
            do {
                try manager.restore(reason: .interruptedSession)
            } catch {
                update(
                    status: .failed("Interrupted-session recovery failed: \(error.localizedDescription)"),
                    inventory: nil
                )
            }
        }

        coordinator = DisplayCoordinator(
            manager: manager,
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

        scheduleAutoQuitIfNeeded()
    }

    private func scheduleAutoQuitIfNeeded() {
        // Only auto-quit when launched at login by launchd/SMAppService.
        // A manual launch (Finder, Terminal, etc.) has a different parent.
        guard getppid() == 1,
              #available(macOS 13.0, *),
              preferencesStore.advancedLaunchAtLogin
        else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.preferencesStore.advancedLaunchAtLogin else { return }
            let externals = (try? self.displayManager?.currentInventory())?
                .qualifyingExternals ?? []
            if externals.isEmpty {
                NSApp.terminate(nil)
            }
        }
    }

    // MARK: - Status updates

    private func update(status: AutomationStatus, inventory: DisplayInventory?) {
        currentStatus = status
        statusItemController.apply(status: status)
        synchronizeLaunchAtLoginState()
        applyKeyboardBrightness()
        synchronizeDimKeyboardState()
    }

    private func applyKeyboardBrightness() {
        if preferencesStore.dimKeyboard {
            if case .softDisconnectActive = currentStatus {
                keyboardBrightness.dim()
            }
        } else {
            keyboardBrightness.restore()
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
        let isEnabled = !isUnavailable && loginItemError == nil
        let isChecked = state == .enabled
        menuBuilder?.synchronizeLaunchAtLogin(
            isEnabled: isEnabled,
            isChecked: isChecked
        )
        // Auto-quit only makes sense when Launch at Login is on.
        menuBuilder?.synchronizeAutoQuit(
            enabled: preferencesStore.advancedLaunchAtLogin,
            isVisible: isChecked && isEnabled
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

    private func toggleLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            let manager = LoginItemManager()
            let desired = manager.state != .enabled
            do {
                try manager.setEnabled(desired)
                preferencesStore.launchAtLogin = desired
                loginItemError = nil
            } catch {
                loginItemError = error.localizedDescription
                showError(title: "Launch at Login Could Not Be Changed", message: error.localizedDescription)
            }
            synchronizeLaunchAtLoginState(with: manager)
        }
    }

    private func toggleDimKeyboard() {
        preferencesStore.dimKeyboard.toggle()
        synchronizeDimKeyboardState()
        applyKeyboardBrightness()
    }

    @available(macOS 13.0, *)
    private func toggleAutoQuit() {
        preferencesStore.advancedLaunchAtLogin.toggle()
        synchronizeLaunchAtLoginState(with: LoginItemManager())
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
