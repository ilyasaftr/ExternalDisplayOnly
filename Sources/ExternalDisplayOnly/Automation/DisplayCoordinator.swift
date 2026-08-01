import Foundation

@MainActor
final class DisplayCoordinator {
    private let manager: DisplayManaging
    private let policy: DisplayPolicy
    private let statusDidChange: (AutomationStatus, DisplayInventory?) -> Void
    private let debounceInterval: TimeInterval
    private var pendingReconciliation: DispatchWorkItem?

    init(
        manager: DisplayManaging,
        policy: DisplayPolicy = DisplayPolicy(),
        debounceInterval: TimeInterval = 0.35,
        statusDidChange: @escaping (AutomationStatus, DisplayInventory?) -> Void
    ) {
        self.manager = manager
        self.policy = policy
        self.debounceInterval = debounceInterval
        self.statusDidChange = statusDidChange
    }

    func start() {
        reconcileNow()
    }

    func scheduleReconciliation() {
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

        do {
            let inventory = try manager.currentInventory()
            let decision = policy.decision(
                inventory: inventory,
                capabilities: manager.capabilities,
                sessionIsActive: manager.sessionIsActive
            )
            try execute(decision, inventory: inventory)
        } catch {
            statusDidChange(.failed(error.localizedDescription), nil)
        }
    }

    private func execute(_ decision: AutomationDecision, inventory: DisplayInventory) throws {
        switch decision {
        case .standby:
            if manager.sessionIsActive {
                let detail = inventory.preferredExternal?.name ?? "external connected"
                statusDidChange(.softDisconnectActive(detail), inventory)
            } else {
                statusDidChange(.builtInActive("no wired external display"), inventory)
            }
        case let .restore(reason):
            statusDidChange(.restoring, inventory)
            try manager.restore(reason: reason)
            statusDidChange(.builtInActive("restored"), try manager.currentInventory())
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
}
