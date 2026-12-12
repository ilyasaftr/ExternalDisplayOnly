import Foundation

@MainActor
final class DisplayCoordinator {
    private let manager: DisplayManaging
    private let policy: DisplayPolicy
    private let statusDidChange: (AutomationStatus, DisplayInventory?) -> Void
    private let modeDidChange: (AutomationMode) -> Void
    private let debounceInterval: TimeInterval
    private let maxRetryAttempts: Int
    private let retryDelays: [TimeInterval]
    private var pendingReconciliation: DispatchWorkItem?
    private var pendingRetry: DispatchWorkItem?
    private var retryAttempt = 0

    private(set) var mode: AutomationMode
    private(set) var hardwareOptInRequired: Bool

    init(
        manager: DisplayManaging,
        policy: DisplayPolicy = DisplayPolicy(),
        debounceInterval: TimeInterval = 0.35,
        mode: AutomationMode = .automatic,
        hardwareOptInRequired: Bool = false,
        maxRetryAttempts: Int = 5,
        retryDelays: [TimeInterval] = [1, 2, 4, 8, 15],
        modeDidChange: @escaping (AutomationMode) -> Void = { _ in },
        statusDidChange: @escaping (AutomationStatus, DisplayInventory?) -> Void
    ) {
        self.manager = manager
        self.policy = policy
        self.debounceInterval = debounceInterval
        self.mode = mode
        self.hardwareOptInRequired = hardwareOptInRequired
        self.maxRetryAttempts = maxRetryAttempts
        self.retryDelays = retryDelays
        self.modeDidChange = modeDidChange
        self.statusDidChange = statusDidChange
    }

    func start() {
        reconcileNow()
    }

    func setMode(_ newMode: AutomationMode) {
        mode = newMode
        retryAttempt = 0
        reconcileNow()
    }

    func setHardwareOptInRequired(_ required: Bool) {
        hardwareOptInRequired = required
        retryAttempt = 0
        reconcileNow()
    }

    /// Manual escape hatch, available in every state including Error:
    /// reconnect the built-in display now.
    func restoreNow() {
        // Each user action gets a fresh retry budget; the retry
        // timer calls performManualRestore() directly so it does not
        // reset its own budget.
        retryAttempt = 0
        performManualRestore()
    }

    private func performManualRestore() {
        pendingReconciliation?.cancel()
        pendingReconciliation = nil
        pendingRetry?.cancel()
        pendingRetry = nil
        // Manual restore is an override: pause automation so the
        // reconfiguration callbacks from the restore itself cannot
        // immediately soft-disconnect again while still docked.
        if mode == .automatic {
            mode = .pausedUntilUndock
            modeDidChange(mode)
        }
        do {
            statusDidChange(.restoring, try? manager.currentInventory())
            try manager.restore(reason: .manual)
            retryAttempt = 0
            // Report the restore even if the inventory read fails, so
            // keyboard backlight recovery is not held hostage to it.
            statusDidChange(.builtInActive("restored"), try? manager.currentInventory())
        } catch {
            statusDidChange(.failed(error.localizedDescription), nil)
            scheduleRetry(manualRestore: true)
        }
    }

    func scheduleReconciliation() {
        // A fresh display event restarts the retry budget.
        retryAttempt = 0
        pendingReconciliation?.cancel()
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.reconcileNow()
            }
        }
        pendingReconciliation = item
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceInterval, execute: item)
    }

    func reconcileNow() {
        pendingReconciliation?.cancel()
        pendingReconciliation = nil
        pendingRetry?.cancel()
        pendingRetry = nil

        do {
            let inventory = try manager.currentInventory()
            resetPauseIfUndocked(inventory: inventory)
            let decision = policy.decision(
                inventory: inventory,
                capabilities: manager.capabilities,
                sessionIsActive: manager.sessionIsActive,
                mode: mode,
                hardwareOptInRequired: hardwareOptInRequired
            )
            try execute(decision, inventory: inventory)
            retryAttempt = 0
        } catch {
            statusDidChange(.failed(error.localizedDescription), nil)
            scheduleRetry()
        }
    }

    /// "Paused until undock" ends when no qualifying external display
    /// remains; the next dock is automatic again.
    private func resetPauseIfUndocked(inventory: DisplayInventory) {
        // A physical external that is online but inactive (sleeping,
        // mirrored) is still docked; only a real undock ends the pause.
        let hasOnlinePhysicalExternal = inventory.displays.contains {
            $0.kind == .physicalExternal && $0.isOnline
        }
        guard mode == .pausedUntilUndock, !hasOnlinePhysicalExternal else {
            return
        }
        mode = .automatic
        modeDidChange(mode)
    }

    /// Bounded watchdog: transient failures (monitor waking, input
    /// switching, arrangement settling) retry with backoff instead of
    /// waiting for the next display event. The dangerous case — a
    /// session is active but no external display remains — goes
    /// through the same path because reconciliation re-decides restore.
    private func scheduleRetry(manualRestore: Bool = false) {
        guard retryAttempt < maxRetryAttempts, !retryDelays.isEmpty else { return }
        let delay = retryDelays[min(retryAttempt, retryDelays.count - 1)]
        retryAttempt += 1
        let item = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                // A failed manual restore retries the restore itself;
                // reconciliation would decide standby while docked and
                // silently drop the request.
                if manualRestore {
                    self?.performManualRestore()
                } else {
                    self?.reconcileNow()
                }
            }
        }
        pendingRetry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func execute(_ decision: AutomationDecision, inventory: DisplayInventory) throws {
        switch decision {
        case .standby:
            if manager.sessionIsActive {
                let detail = inventory.preferredExternal?.name ?? "external connected"
                statusDidChange(.softDisconnectActive(detail), inventory)
            } else {
                statusDidChange(.builtInActive(standbyDetail), inventory)
            }
        case let .restore(reason):
            statusDidChange(.restoring, inventory)
            try manager.restore(reason: reason)
            statusDidChange(.builtInActive("restored"), try? manager.currentInventory())
        case .activateSoftDisconnect:
            guard let builtIn = inventory.builtIn else {
                throw DisplayManagerError.noBuiltInDisplay
            }
            try manager.applySoftDisconnect(builtIn: builtIn)
            let detail = inventory.preferredExternal?.name ?? "external connected"
            statusDidChange(.softDisconnectActive(detail), try manager.currentInventory())
        case let .unsupported(message):
            statusDidChange(.unsupported(message), inventory)
        }
    }

    private var standbyDetail: String {
        switch mode {
        case .automatic: "no wired external display"
        case .pausedUntilUndock: "paused until undock"
        case .off: "automation off"
        }
    }
}
