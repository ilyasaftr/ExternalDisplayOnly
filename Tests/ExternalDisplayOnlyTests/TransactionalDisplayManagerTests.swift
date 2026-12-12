import XCTest
@testable import ExternalDisplayOnly

@MainActor
final class TransactionalDisplayManagerTests: XCTestCase {
    func testPersistsBeforeSoftDisconnectAndRestoresSuccessfully() throws {
        let backend = FakeMutationServicing()
        backend.stubSoftDisconnectAvailable = true
        let store = MemoryRecoveryStore(events: backend.events)
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        try manager.applySoftDisconnect(builtIn: backend.builtIn)

        XCTAssertEqual(
            backend.events.values,
            ["capture", "save", "softDisconnect:1", "verifyDisconnect:1"]
        )
        XCTAssertTrue(manager.sessionIsActive)

        backend.builtInIsActive = false
        try manager.restore(reason: .noExternalDisplay)

        XCTAssertEqual(
            backend.events.values.suffix(4),
            ["inventory", "reconnect:1", "verifyReconnect:1", "clear"]
        )
        XCTAssertFalse(manager.sessionIsActive)
    }

    func testSoftDisconnectIsIdempotent() throws {
        let backend = FakeMutationServicing()
        backend.stubSoftDisconnectAvailable = true
        let manager = TransactionalDisplayManager(
            backend: backend,
            recoveryStore: MemoryRecoveryStore(events: backend.events)
        )

        try manager.applySoftDisconnect(builtIn: backend.builtIn)
        let eventCount = backend.events.values.count
        try manager.applySoftDisconnect(builtIn: backend.builtIn)

        XCTAssertEqual(backend.events.values.count, eventCount)
    }

    func testVerificationFailureRollsBackAndClearsRecovery() {
        let backend = FakeMutationServicing()
        backend.stubSoftDisconnectAvailable = true
        backend.verifySoftDisconnectResult = false
        let store = MemoryRecoveryStore(events: backend.events)
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        XCTAssertThrowsError(try manager.applySoftDisconnect(builtIn: backend.builtIn))
        XCTAssertEqual(
            backend.events.values,
            ["capture", "save", "softDisconnect:1", "verifyDisconnect:1", "verifyDisconnect:1", "verifyDisconnect:1", "reconnect:1", "verifyReconnect:1", "clear"]
        )
        XCTAssertFalse(manager.sessionIsActive)
        XCTAssertFalse(manager.hasPendingRecovery)
    }

    func testRollbackVerificationFailureRetainsRecovery() {
        let backend = FakeMutationServicing()
        backend.stubSoftDisconnectAvailable = true
        backend.verifySoftDisconnectResult = false
        backend.verifyReconnectResult = false
        let store = MemoryRecoveryStore(events: backend.events)
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        XCTAssertThrowsError(try manager.applySoftDisconnect(builtIn: backend.builtIn)) { error in
            guard case DisplayManagerError.restorationFailed = error else {
                return XCTFail("Expected restorationFailed, got \(error)")
            }
        }
        XCTAssertTrue(manager.sessionIsActive)
        XCTAssertTrue(manager.hasPendingRecovery)
        XCTAssertFalse(backend.events.values.contains("clear"))
    }

    func testSoftDisconnectThrowsWhenUnavailable() {
        let backend = FakeMutationServicing()
        let manager = TransactionalDisplayManager(
            backend: backend,
            recoveryStore: MemoryRecoveryStore(events: backend.events)
        )

        XCTAssertThrowsError(try manager.applySoftDisconnect(builtIn: backend.builtIn)) { error in
            guard case DisplayManagerError.softDisconnectUnavailable = error else {
                return XCTFail("Expected softDisconnectUnavailable, got \(error)")
            }
        }
    }

    func testRestoreWithoutSnapshotIsSafeAndIdempotent() throws {
        let backend = FakeMutationServicing()
        let manager = TransactionalDisplayManager(
            backend: backend,
            recoveryStore: MemoryRecoveryStore(events: backend.events)
        )

        try manager.restore(reason: .noExternalDisplay)

        XCTAssertTrue(backend.events.values.isEmpty)
        XCTAssertFalse(manager.sessionIsActive)
    }

    func testInterruptedSessionReconnectsFromPersistedSnapshot() throws {
        let backend = FakeMutationServicing()
        backend.builtInIsActive = false
        let store = MemoryRecoveryStore(events: backend.events)
        try store.save(snapshot(for: backend.builtIn))
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        XCTAssertTrue(manager.sessionIsActive)
        try manager.restore(reason: .interruptedSession)

        XCTAssertTrue(backend.events.values.contains("reconnect:1"))
        XCTAssertTrue(backend.events.values.contains("verifyReconnect:1"))
        XCTAssertFalse(manager.sessionIsActive)
    }

    func testReconnectUsesAllDisplayListWhenBuiltInIsAbsent() throws {
        let backend = FakeMutationServicing()
        backend.includeBuiltInInInventory = false
        backend.rediscoverResult = backend.builtIn.runtimeID
        let store = MemoryRecoveryStore(events: backend.events)
        try store.save(snapshot(for: backend.builtIn))
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        try manager.restore(reason: .noExternalDisplay)

        XCTAssertTrue(backend.events.values.contains("reconnectFromSnapshot"))
        XCTAssertTrue(backend.events.values.contains("verifyReconnect:1"))
        XCTAssertFalse(manager.sessionIsActive)
    }

    func testReconnectFallsBackToSavedRuntimeID() throws {
        let backend = FakeMutationServicing()
        backend.includeBuiltInInInventory = false
        let store = MemoryRecoveryStore(events: backend.events)
        try store.save(snapshot(for: backend.builtIn))
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        try manager.restore(reason: .noExternalDisplay)

        XCTAssertTrue(backend.events.values.contains("reconnect:1"))
        XCTAssertFalse(manager.sessionIsActive)
    }

    func testReconnectVerificationFailureRetainsRecovery() throws {
        let backend = FakeMutationServicing()
        backend.builtInIsActive = false
        backend.verifyReconnectResult = false
        let store = MemoryRecoveryStore(events: backend.events)
        try store.save(snapshot(for: backend.builtIn))
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        XCTAssertThrowsError(try manager.restore(reason: .noExternalDisplay))
        XCTAssertTrue(manager.sessionIsActive)
        XCTAssertTrue(manager.hasPendingRecovery)
        XCTAssertFalse(backend.events.values.contains("clear"))
    }

    func testRestoreSkipsReconnectWhenBuiltInAlreadyActive() throws {
        let backend = FakeMutationServicing()
        let store = MemoryRecoveryStore(events: backend.events)
        try store.save(snapshot(for: backend.builtIn))
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        try manager.restore(reason: .noExternalDisplay)

        XCTAssertFalse(backend.events.values.contains("reconnect:1"))
        XCTAssertTrue(backend.events.values.contains("clear"))
        XCTAssertFalse(manager.sessionIsActive)
    }

    @MainActor
    func testLegacySnapshotReconnectsPermanently() throws {
        let backend = FakeMutationServicing()
        backend.builtInIsActive = false
        let store = MemoryRecoveryStore(events: backend.events)
        try store.save(
            DisplaySessionSnapshot(
                schemaVersion: 3,
                builtInIdentity: backend.builtIn.identity,
                builtInLastRuntimeID: backend.builtIn.runtimeID
            )
        )
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        try manager.restore(reason: .interruptedSession)

        XCTAssertTrue(backend.events.values.contains("reconnectPermanent:1"))
        XCTAssertFalse(manager.sessionIsActive)
    }

    private func snapshot(for display: DisplayRecord) -> DisplaySessionSnapshot {
        DisplaySessionSnapshot(
            builtInIdentity: display.identity,
            builtInLastRuntimeID: display.runtimeID
        )
    }

    @MainActor
    func testVerificationPollsUntilWindowServerSettles() throws {
        let backend = FakeMutationServicing()
        backend.stubSoftDisconnectAvailable = true
        backend.verifySoftDisconnectQueue = [false, false, true]
        let store = MemoryRecoveryStore(events: backend.events)
        let manager = TransactionalDisplayManager(backend: backend, recoveryStore: store, verifyAttempts: 3, sleeper: { _ in })

        try manager.applySoftDisconnect(builtIn: backend.builtIn)

        XCTAssertTrue(manager.sessionIsActive)
        XCTAssertEqual(
            backend.events.values.filter { $0 == "verifyDisconnect:1" }.count, 3
        )
    }
}

@MainActor
private final class FakeMutationServicing: DisplayMutationServicing {
    let events = EventLog()
    var stubSoftDisconnectAvailable = false
    var builtInIsActive = true
    var includeBuiltInInInventory = true
    var verifySoftDisconnectResult = true
    var verifyReconnectResult = true
    var verifySoftDisconnectQueue: [Bool] = []
    var rediscoverResult: UInt32?

    var softDisconnectAvailable: Bool { stubSoftDisconnectAvailable }

    let builtIn = makeDisplay(id: 1, name: "Built-in", kind: .builtIn, isMain: true)
    let external = makeDisplay(id: 2, name: "External", kind: .physicalExternal)

    func currentInventory() throws -> DisplayInventory {
        events.values.append("inventory")
        guard includeBuiltInInInventory else {
            return .init(displays: [external])
        }
        let currentBuiltIn = DisplayRecord(
            runtimeID: builtIn.runtimeID,
            identity: builtIn.identity,
            name: builtIn.name,
            kind: builtIn.kind,
            isOnline: true,
            isActive: builtInIsActive,
            isMain: builtIn.isMain,
            width: builtIn.width,
            height: builtIn.height
        )
        return .init(displays: [currentBuiltIn, external])
    }

    func captureSnapshot() throws -> DisplaySessionSnapshot {
        events.values.append("capture")
        return DisplaySessionSnapshot(
            builtInIdentity: builtIn.identity,
            builtInLastRuntimeID: builtIn.runtimeID
        )
    }

    func softDisconnectBuiltIn(_ builtInID: UInt32) throws {
        events.values.append("softDisconnect:\(builtInID)")
    }

    func reconnectBuiltIn(_ builtInID: UInt32, scope: DisplayConfigurationScope) throws {
        events.values.append(
            scope == .permanent ? "reconnectPermanent:\(builtInID)" : "reconnect:\(builtInID)"
        )
    }

    func verifySoftDisconnect(displayID: UInt32) -> Bool {
        events.values.append("verifyDisconnect:\(displayID)")
        if !verifySoftDisconnectQueue.isEmpty {
            return verifySoftDisconnectQueue.removeFirst()
        }
        return verifySoftDisconnectResult
    }

    func verifyReconnect(displayID: UInt32) -> Bool {
        events.values.append("verifyReconnect:\(displayID)")
        return verifyReconnectResult
    }

    func rediscoverDisabledDisplay(identity: DisplayIdentity) -> UInt32? {
        events.values.append("rediscover:\(identity.vendorID)")
        return rediscoverResult
    }

    func reconnectFromSnapshot(
        _ snapshot: DisplaySessionSnapshot,
        scope: DisplayConfigurationScope
    ) throws -> UInt32 {
        events.values.append("reconnectFromSnapshot")
        let displayID = rediscoverResult ?? snapshot.builtInLastRuntimeID
        guard displayID != 0 else {
            throw DisplayManagerError.reconnectFailed("Built-in display cannot be found.")
        }
        try reconnectBuiltIn(displayID, scope: scope)
        return displayID
    }

}

private final class EventLog {
    var values: [String] = []
}

private final class MemoryRecoveryStore: RecoveryStoring {
    private var snapshot: DisplaySessionSnapshot?
    private let events: EventLog

    init(events: EventLog) {
        self.events = events
    }

    func load() throws -> DisplaySessionSnapshot? { snapshot }

    func save(_ snapshot: DisplaySessionSnapshot) throws {
        events.values.append("save")
        self.snapshot = snapshot
    }

    func clear() throws {
        events.values.append("clear")
        snapshot = nil
    }
}
