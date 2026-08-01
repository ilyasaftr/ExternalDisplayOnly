import XCTest
@testable import ExternalDisplayOnly

@MainActor
final class DisplayCoordinatorTests: XCTestCase {
    func testReportsUnsupportedWithoutMutatingWhenUnavailable() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.reconcileNow()

        XCTAssertEqual(manager.applySoftDisconnectCalls, [])
        XCTAssertEqual(
            statuses.values.last,
            .unsupported("Soft disconnect APIs are unavailable on this macOS version.")
        )
    }

    func testRoutesSoftDisconnectWhenAvailable() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        manager.stubCapabilities = .init(softDisconnectAvailable: true, limitation: nil)
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.reconcileNow()

        XCTAssertEqual(manager.applySoftDisconnectCalls, [1])
        XCTAssertEqual(statuses.values.last, .softDisconnectActive("External"))
    }

    func testInventoryFailureIsReportedAsFailedStatus() {
        let manager = FakeDisplayManager(inventory: .init(displays: []))
        manager.inventoryError = DisplayManagerError.snapshotFailed("stub")
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.reconcileNow()

        XCTAssertEqual(statuses.values.last, .failed("Display state could not be saved: stub"))
    }

    func testRestoresWhenExternalDisappears() {
        let manager = FakeDisplayManager(inventory: .init(displays: [builtIn]))
        manager.stubSessionIsActive = true
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.reconcileNow()

        XCTAssertEqual(manager.restoreCalls, [.noExternalDisplay])
        XCTAssertEqual(statuses.values.last, .builtInActive("restored"))
    }

    func testAbsentBuiltInWithExternalMaintainsSession() {
        let manager = FakeDisplayManager(
            inventory: .init(displays: [makeDisplay(id: 2, name: "External", kind: .physicalExternal)])
        )
        manager.stubSessionIsActive = true
        manager.stubCapabilities = .init(softDisconnectAvailable: true, limitation: nil)
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.reconcileNow()

        XCTAssertEqual(manager.restoreCalls, [])
        XCTAssertEqual(manager.applySoftDisconnectCalls, [])
        XCTAssertEqual(statuses.values.last, .softDisconnectActive("External"))
    }

    private func makeCoordinator(
        manager: FakeDisplayManager,
        statuses: StatusLog
    ) -> DisplayCoordinator {
        DisplayCoordinator(
            manager: manager,
            statusDidChange: { status, _ in statuses.values.append(status) }
        )
    }

    private var builtIn: DisplayRecord {
        makeDisplay(id: 1, name: "Built-in", kind: .builtIn, isMain: true)
    }

    private var inventoryWithExternal: DisplayInventory {
        .init(displays: [builtIn, makeDisplay(id: 2, name: "External", kind: .physicalExternal)])
    }
}

@MainActor
private final class FakeDisplayManager: DisplayManaging {
    var inventory: DisplayInventory
    var stubCapabilities = DisplayCapabilities.unavailable
    var stubSessionIsActive = false
    var inventoryError: Error?
    var applySoftDisconnectCalls: [UInt32] = []
    var restoreCalls: [RestoreReason] = []

    init(inventory: DisplayInventory) {
        self.inventory = inventory
    }

    var capabilities: DisplayCapabilities { stubCapabilities }
    var sessionIsActive: Bool { stubSessionIsActive }
    var hasPendingRecovery: Bool { false }

    func currentInventory() throws -> DisplayInventory {
        if let inventoryError { throw inventoryError }
        return inventory
    }

    func applySoftDisconnect(builtIn: DisplayRecord) throws {
        applySoftDisconnectCalls.append(builtIn.runtimeID)
        stubSessionIsActive = true
    }

    func restore(reason: RestoreReason) throws {
        restoreCalls.append(reason)
        stubSessionIsActive = false
    }
}

private final class StatusLog {
    var values: [AutomationStatus] = []
}
