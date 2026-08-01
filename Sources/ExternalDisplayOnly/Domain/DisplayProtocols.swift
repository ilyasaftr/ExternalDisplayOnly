import Foundation

protocol DisplayInventoryProviding: Sendable {
    func currentInventory() throws -> DisplayInventory
}

/// Read-only view of the display session, for clients that only query state.
@MainActor
protocol DisplayStateQuerying: AnyObject {
    var capabilities: DisplayCapabilities { get }
    var sessionIsActive: Bool { get }
    var hasPendingRecovery: Bool { get }

    func currentInventory() throws -> DisplayInventory
}

/// Full display management: state querying plus session mutation.
@MainActor
protocol DisplayManaging: DisplayStateQuerying {
    func applySoftDisconnect(builtIn: DisplayRecord) throws
    func restore(reason: RestoreReason) throws
}

enum DisplayManagerError: LocalizedError, Equatable {
    case unsupported(String)
    case noBuiltInDisplay
    case inventoryFailed(String)
    case softDisconnectUnavailable
    case softDisconnectFailed(String)
    case reconnectFailed(String)
    case snapshotFailed(String)
    case restorationFailed(String)

    var errorDescription: String? {
        switch self {
        case let .unsupported(message): message
        case .noBuiltInDisplay: "No built-in display was found."
        case let .inventoryFailed(message): "Display inventory failed: \(message)"
        case .softDisconnectUnavailable: "Soft disconnect is unavailable on this system."
        case let .softDisconnectFailed(message): "Soft disconnect failed: \(message)"
        case let .reconnectFailed(message): "Reconnect failed: \(message)"
        case let .snapshotFailed(message): "Display state could not be saved: \(message)"
        case let .restorationFailed(message): "Display state could not be restored: \(message)"
        }
    }
}
