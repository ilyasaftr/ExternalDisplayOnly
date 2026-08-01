import Foundation
@testable import ExternalDisplayOnly

/// Shared display-record factory for tests that need an inventory.
func makeDisplay(
    id: UInt32,
    name: String,
    kind: DisplayKind,
    isMain: Bool = false
) -> DisplayRecord {
    DisplayRecord(
        runtimeID: id,
        identity: .init(vendorID: id, modelID: id, serialNumber: id, unitNumber: id),
        name: name,
        kind: kind,
        isOnline: true,
        isActive: true,
        isMain: isMain,
        width: 1920,
        height: 1080
    )
}
