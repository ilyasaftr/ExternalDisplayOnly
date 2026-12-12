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

    func testPausedModeRestoresAndDoesNotReactivate() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        manager.stubSessionIsActive = true
        manager.stubCapabilities = .init(softDisconnectAvailable: true, limitation: nil)
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.setMode(.pausedUntilUndock)

        XCTAssertEqual(manager.restoreCalls, [.automationPaused])
        coordinator.reconcileNow()
        XCTAssertEqual(manager.applySoftDisconnectCalls, [])
    }

    func testPauseResetsToAutomaticOnUndock() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        manager.stubCapabilities = .init(softDisconnectAvailable: true, limitation: nil)
        let statuses = StatusLog()
        var modeChanges: [AutomationMode] = []
        let coordinator = DisplayCoordinator(
            manager: manager,
            mode: .pausedUntilUndock,
            modeDidChange: { modeChanges.append($0) },
            statusDidChange: { status, _ in statuses.values.append(status) }
        )

        coordinator.reconcileNow()
        XCTAssertEqual(manager.applySoftDisconnectCalls, [])

        manager.inventory = .init(displays: [builtIn])
        coordinator.reconcileNow()
        XCTAssertEqual(modeChanges, [.automatic])
        XCTAssertEqual(coordinator.mode, .automatic)

        manager.inventory = inventoryWithExternal
        coordinator.reconcileNow()
        XCTAssertEqual(manager.applySoftDisconnectCalls, [1])
    }

    func testManualRestoreWorksFromAnyState() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        manager.stubSessionIsActive = true
        let statuses = StatusLog()
        let coordinator = makeCoordinator(manager: manager, statuses: statuses)

        coordinator.restoreNow()

        XCTAssertEqual(manager.restoreCalls, [.manual])
        XCTAssertEqual(statuses.values.last, .builtInActive("restored"))
    }

    func testFailedRestoreRetriesWithBackoff() {
        let manager = FakeDisplayManager(inventory: .init(displays: [builtIn]))
        manager.stubSessionIsActive = true
        manager.restoreFailuresRemaining = 1
        let statuses = StatusLog()
        let coordinator = DisplayCoordinator(
            manager: manager,
            retryDelays: [0.05],
            statusDidChange: { status, _ in statuses.values.append(status) }
        )

        coordinator.reconcileNow()
        XCTAssertEqual(manager.restoreCalls, [.noExternalDisplay])

        waitUntil { manager.restoreCalls.count == 2 }
        XCTAssertEqual(statuses.values.last, .builtInActive("restored"))
    }

    func testManualRestorePausesAutomationWhileDocked() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        manager.stubSessionIsActive = true
        manager.stubCapabilities = .init(softDisconnectAvailable: true, limitation: nil)
        let statuses = StatusLog()
        var modeChanges: [AutomationMode] = []
        let coordinator = DisplayCoordinator(
            manager: manager,
            modeDidChange: { modeChanges.append($0) },
            statusDidChange: { status, _ in statuses.values.append(status) }
        )

        coordinator.restoreNow()
        coordinator.reconcileNow()

        XCTAssertEqual(modeChanges, [.pausedUntilUndock])
        XCTAssertEqual(manager.applySoftDisconnectCalls, [])
    }

    func testFailedManualRestoreRetriesRestoreWhileDocked() {
        let manager = FakeDisplayManager(inventory: inventoryWithExternal)
        manager.stubSessionIsActive = true
        manager.restoreFailuresRemaining = 1
        let statuses = StatusLog()
        let coordinator = DisplayCoordinator(
            manager: manager,
            retryDelays: [0.05],
            statusDidChange: { status, _ in statuses.values.append(status) }
        )

        coordinator.restoreNow()
        XCTAssertEqual(manager.restoreCalls, [.manual])

        waitUntil { manager.restoreCalls.count == 2 }
        XCTAssertEqual(manager.restoreCalls, [.manual, .manual])
        XCTAssertEqual(statuses.values.last, .builtInActive("restored"))
    }

    /// Polls a condition on the main run loop instead of checking
    /// once after a fixed delay.
    private func waitUntil(
        timeout: TimeInterval = 2,
        condition: @escaping () -> Bool
    ) {
        let done = expectation(description: "condition met")
        func check(deadline: Date) {
            if condition() {
                done.fulfill()
            } else if Date() < deadline {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                    check(deadline: deadline)
                }
            }
        }
        check(deadline: Date().addingTimeInterval(timeout))
        wait(for: [done], timeout: timeout + 1)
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
    var restoreFailuresRemaining = 0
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
        if restoreFailuresRemaining > 0 {
            restoreFailuresRemaining -= 1
            throw DisplayManagerError.reconnectFailed("stub")
        }
        stubSessionIsActive = false
    }
}

private final class StatusLog {
    var values: [AutomationStatus] = []
}
