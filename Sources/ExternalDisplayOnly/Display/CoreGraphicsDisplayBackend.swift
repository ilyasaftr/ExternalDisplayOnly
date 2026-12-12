import CoreGraphics
import Foundation

@MainActor
final class CoreGraphicsDisplayBackend: DisplayMutationServicing {
    private let inventoryProvider: DisplayInventoryProviding
    private let softDisconnect: SoftDisconnectAdapter

    init(
        inventoryProvider: DisplayInventoryProviding,
        softDisconnect: SoftDisconnectAdapter
    ) {
        self.inventoryProvider = inventoryProvider
        self.softDisconnect = softDisconnect
    }

    var softDisconnectAvailable: Bool { softDisconnect.isAvailable }

    func currentInventory() throws -> DisplayInventory {
        try inventoryProvider.currentInventory()
    }

    func captureSnapshot() throws -> DisplaySessionSnapshot {
        let inventory = try currentInventory()
        guard let builtIn = inventory.builtIn else { throw DisplayManagerError.noBuiltInDisplay }
        return DisplaySessionSnapshot(
            builtInIdentity: builtIn.identity,
            builtInLastRuntimeID: builtIn.runtimeID
        )
    }

    func softDisconnectBuiltIn(_ builtInID: UInt32) throws {
        try softDisconnect.disable(displayID: builtInID)
    }

    func reconnectBuiltIn(_ builtInID: UInt32, scope: DisplayConfigurationScope) throws {
        try softDisconnect.enable(displayID: builtInID, scope: scope)
    }

    func verifySoftDisconnect(displayID: UInt32) -> Bool {
        softDisconnect.verifyDisabled(displayID: displayID)
    }

    func verifyReconnect(displayID: UInt32) -> Bool {
        softDisconnect.verifyEnabled(displayID: displayID)
    }

    func rediscoverDisabledDisplay(identity: DisplayIdentity) -> UInt32? {
        for displayID in softDisconnect.allDisplayIDs() {
            let foundIdentity = DisplayIdentity(
                vendorID: CGDisplayVendorNumber(displayID),
                modelID: CGDisplayModelNumber(displayID),
                serialNumber: CGDisplaySerialNumber(displayID),
                unitNumber: CGDisplayUnitNumber(displayID)
            )
            if foundIdentity == identity {
                return displayID
            }
        }
        return nil
    }

    func reconnectFromSnapshot(
        _ snapshot: DisplaySessionSnapshot,
        scope: DisplayConfigurationScope
    ) throws -> UInt32 {
        if let discoveredID = rediscoverDisabledDisplay(identity: snapshot.builtInIdentity) {
            try reconnectBuiltIn(discoveredID, scope: scope)
            return discoveredID
        }

        guard snapshot.builtInLastRuntimeID != 0 else {
            throw DisplayManagerError.reconnectFailed(
                "Built-in display cannot be found by identity or saved runtime ID."
            )
        }
        try reconnectBuiltIn(snapshot.builtInLastRuntimeID, scope: scope)
        return snapshot.builtInLastRuntimeID
    }
}
