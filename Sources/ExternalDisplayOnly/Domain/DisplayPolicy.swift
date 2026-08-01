import Foundation

struct DisplayPolicy: Sendable {
    func decision(
        inventory: DisplayInventory,
        capabilities: DisplayCapabilities,
        sessionIsActive: Bool
    ) -> AutomationDecision {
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

        guard capabilities.softDisconnectAvailable else {
            return .unsupported(
                capabilities.limitation ?? "Soft disconnect APIs are unavailable on this macOS version."
            )
        }

        return .activateSoftDisconnect
    }
}
