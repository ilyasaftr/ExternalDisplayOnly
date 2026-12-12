import Foundation

struct DisplayPolicy: Sendable {
    func decision(
        inventory: DisplayInventory,
        capabilities: DisplayCapabilities,
        sessionIsActive: Bool,
        mode: AutomationMode = .automatic,
        hardwareOptInRequired: Bool = false
    ) -> AutomationDecision {
        // A manual override always wins: restore any active session and
        // never start a new one while paused or off.
        guard mode == .automatic else {
            return sessionIsActive ? .restore(.automationPaused) : .standby
        }

        let hasQualifyingExternal = !inventory.qualifyingExternals.isEmpty

        // A soft-disconnected built-in may be absent from the standard inventory.
        // Restore an active session before requiring a visible built-in display.
        if sessionIsActive {
            guard hasQualifyingExternal else {
                return .restore(.noExternalDisplay)
            }
            if inventory.builtIn == nil {
                return .standby
            }
        }

        guard inventory.builtIn != nil else {
            return .unsupported("No built-in display was detected.")
        }

        guard hasQualifyingExternal else {
            return sessionIsActive ? .restore(.noExternalDisplay) : .standby
        }

        guard !hardwareOptInRequired else {
            return .unsupported(
                "This Mac needs your approval before the built-in display can be turned off. "
                    + "Use \"Allow on this Mac\" in the menu."
            )
        }

        guard capabilities.softDisconnectAvailable else {
            return .unsupported(
                capabilities.limitation ?? "Soft disconnect APIs are unavailable on this macOS version."
            )
        }

        return .activateSoftDisconnect
    }
}
