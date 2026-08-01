import Foundation

@MainActor
protocol DisplayMutationServicing: AnyObject {
    var softDisconnectAvailable: Bool { get }

    func currentInventory() throws -> DisplayInventory
    func captureSnapshot() throws -> DisplaySessionSnapshot
    func softDisconnectBuiltIn(_ builtInID: UInt32) throws
    func reconnectBuiltIn(_ builtInID: UInt32) throws
    func verifySoftDisconnect(displayID: UInt32) -> Bool
    func verifyReconnect(displayID: UInt32) -> Bool
    func rediscoverDisabledDisplay(identity: DisplayIdentity) -> UInt32?
    func reconnectFromSnapshot(_ snapshot: DisplaySessionSnapshot) throws -> UInt32
}

@MainActor
final class TransactionalDisplayManager: DisplayManaging {
    private let backend: DisplayMutationServicing
    private let recoveryStore: RecoveryStoring
    private(set) var sessionIsActive: Bool

    init(backend: DisplayMutationServicing, recoveryStore: RecoveryStoring) {
        self.backend = backend
        self.recoveryStore = recoveryStore
        sessionIsActive = (try? recoveryStore.load()) != nil
    }

    var capabilities: DisplayCapabilities {
        DisplayCapabilities(
            softDisconnectAvailable: backend.softDisconnectAvailable,
            limitation: backend.softDisconnectAvailable
                ? nil
                : "Soft disconnect APIs are unavailable on this macOS version."
        )
    }

    var hasPendingRecovery: Bool {
        (try? recoveryStore.load()) != nil
    }

    func currentInventory() throws -> DisplayInventory {
        try backend.currentInventory()
    }

    func applySoftDisconnect(builtIn: DisplayRecord) throws {
        guard backend.softDisconnectAvailable else {
            throw DisplayManagerError.softDisconnectUnavailable
        }
        if sessionIsActive { return }

        let snapshot = try backend.captureSnapshot()
        try recoveryStore.save(snapshot)

        do {
            try backend.softDisconnectBuiltIn(builtIn.runtimeID)
            guard backend.verifySoftDisconnect(displayID: builtIn.runtimeID) else {
                throw DisplayManagerError.softDisconnectFailed(
                    "Display is still active after configuration."
                )
            }
            sessionIsActive = true
        } catch {
            try rollbackSoftDisconnect(builtInID: builtIn.runtimeID, originalError: error)
            throw error
        }
    }

    /// Undo a failed soft disconnect: reconnect the built-in, verify, and
    /// clear the recovery snapshot. If rollback itself fails, the snapshot is
    /// retained for the next launch and the original error is replaced.
    private func rollbackSoftDisconnect(builtInID: UInt32, originalError: Error) throws {
        do {
            try backend.reconnectBuiltIn(builtInID)
            guard backend.verifyReconnect(displayID: builtInID) else {
                throw DisplayManagerError.reconnectFailed(
                    "Display did not become active during rollback."
                )
            }
            try recoveryStore.clear()
            sessionIsActive = false
        } catch let rollbackError {
            sessionIsActive = true
            throw DisplayManagerError.restorationFailed(
                "Soft disconnect failed with \(originalError.localizedDescription); rollback also failed with \(rollbackError.localizedDescription)."
            )
        }
    }

    func restore(reason: RestoreReason) throws {
        guard let snapshot = try recoveryStore.load() else {
            sessionIsActive = false
            return
        }

        do {
            try restoreSoftDisconnect(snapshot)
            try recoveryStore.clear()
            sessionIsActive = false
        } catch {
            sessionIsActive = true
            throw DisplayManagerError.restorationFailed(error.localizedDescription)
        }
    }

    private func restoreSoftDisconnect(_ snapshot: DisplaySessionSnapshot) throws {
        let inventory = try backend.currentInventory()
        let inventoryBuiltIn = inventory.displays.first { $0.identity == snapshot.builtInIdentity }
            ?? inventory.displays.first { $0.kind == .builtIn }

        if let builtIn = inventoryBuiltIn {
            guard !builtIn.isActive else { return }
            try backend.reconnectBuiltIn(builtIn.runtimeID)
            guard backend.verifyReconnect(displayID: builtIn.runtimeID) else {
                throw DisplayManagerError.reconnectFailed(
                    "Display \(builtIn.runtimeID) did not become active after reconnect."
                )
            }
            return
        }

        let reconnectedID = try backend.reconnectFromSnapshot(snapshot)
        guard backend.verifyReconnect(displayID: reconnectedID) else {
            throw DisplayManagerError.reconnectFailed(
                "Display \(reconnectedID) did not become active after reconnect."
            )
        }
    }
}
