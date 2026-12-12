import XCTest
@testable import ExternalDisplayOnly

final class DisplayPolicyTests: XCTestCase {
    private let policy = DisplayPolicy()
    private let builtIn = makeDisplay(id: 1, name: "Display 1", kind: .builtIn, isMain: true)
    private let external = makeDisplay(id: 2, name: "Display 2", kind: .physicalExternal)

    func testStandsByWithNoExternalDisplay() {
        XCTAssertEqual(
            decide(displays: [builtIn], capabilities: .unavailable),
            .standby
        )
    }

    func testActivatesSoftDisconnectWhenAvailable() {
        XCTAssertEqual(
            decide(
                displays: [builtIn, external],
                capabilities: .init(softDisconnectAvailable: true, limitation: nil)
            ),
            .activateSoftDisconnect
        )
    }

    func testReportsUnsupportedWhenSoftDisconnectUnavailable() {
        XCTAssertEqual(
            decide(displays: [builtIn, external], capabilities: .unavailable),
            .unsupported("Soft disconnect APIs are unavailable on this macOS version.")
        )
    }

    func testRestoresActiveSessionWhenNoExternalRemains() {
        XCTAssertEqual(
            decide(displays: [builtIn], sessionIsActive: true),
            .restore(.noExternalDisplay)
        )
    }

    func testAbsentBuiltInWithExternalMaintainsActiveSession() {
        XCTAssertEqual(
            decide(displays: [external], sessionIsActive: true),
            .standby
        )
    }

    func testAbsentBuiltInWithoutSessionReportsUnsupported() {
        XCTAssertEqual(
            decide(displays: [external]),
            .unsupported("No built-in display was detected.")
        )
    }

    func testIgnoresNonPhysicalDisplays() {
        let virtual = makeDisplay(id: 3, name: "Display 3", kind: .virtual)
        XCTAssertEqual(
            decide(
                displays: [builtIn, virtual],
                capabilities: .init(softDisconnectAvailable: true, limitation: nil)
            ),
            .standby
        )
    }

    func testPausedModeRestoresActiveSession() {
        XCTAssertEqual(
            decide(displays: [builtIn, external], sessionIsActive: true, mode: .pausedUntilUndock),
            .restore(.automationPaused)
        )
    }

    func testPausedModeStandsByWithoutSession() {
        XCTAssertEqual(
            decide(displays: [builtIn, external], mode: .pausedUntilUndock),
            .standby
        )
    }

    func testOffModeNeverActivates() {
        XCTAssertEqual(
            decide(displays: [builtIn, external], mode: .off),
            .standby
        )
        XCTAssertEqual(
            decide(displays: [builtIn, external], sessionIsActive: true, mode: .off),
            .restore(.automationPaused)
        )
    }

    func testHardwareOptInBlocksActivation() {
        let decision = decide(
            displays: [builtIn, external],
            hardwareOptInRequired: true
        )
        guard case .unsupported = decision else {
            return XCTFail("expected unsupported, got \(decision)")
        }
    }

    private func decide(
        displays: [DisplayRecord],
        capabilities: DisplayCapabilities = .init(softDisconnectAvailable: true, limitation: nil),
        sessionIsActive: Bool = false,
        mode: AutomationMode = .automatic,
        hardwareOptInRequired: Bool = false
    ) -> AutomationDecision {
        policy.decision(
            inventory: .init(displays: displays),
            capabilities: capabilities,
            sessionIsActive: sessionIsActive,
            mode: mode,
            hardwareOptInRequired: hardwareOptInRequired
        )
    }

}
