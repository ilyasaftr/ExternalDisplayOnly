import Foundation

/// Formats an `AutomationStatus` for presentation in the menu bar.
///
/// Kept separate from the domain enum so UI wording can evolve without
/// touching the state model — the status describes *what happened*, this
/// type decides *how it reads*.
struct AutomationStatusPresenter: Sendable {
    let status: AutomationStatus

    var menuTitle: String {
        switch status {
        case .starting: NSLocalizedString("Starting…", comment: "")
        case .builtInActive: NSLocalizedString("Idle", comment: "")
        case .softDisconnectActive: NSLocalizedString("Active", comment: "")
        case .restoring: NSLocalizedString("Restoring…", comment: "")
        case .unsupported: NSLocalizedString("Unavailable", comment: "")
        case .failed: NSLocalizedString("Error", comment: "")
        }
    }

    var detail: String? {
        switch status {
        case .starting, .restoring:
            nil
        case let .builtInActive(detail),
             let .softDisconnectActive(detail),
             let .unsupported(detail),
             let .failed(detail):
            detail
        }
    }

    var tooltip: String {
        if let detail {
            return "\(menuTitle) — \(detail)"
        }
        return menuTitle
    }

    var indicator: StatusIndicator {
        switch status {
        case .softDisconnectActive: .active
        case .builtInActive: .idle
        case .starting: .neutral
        case .restoring: .busy
        case .unsupported: .unavailable
        case .failed: .error
        }
    }

    /// Whether the detail line is worth showing in the menu.
    var showsDetail: Bool {
        switch status {
        case .unsupported, .failed:
            true
        case .starting, .builtInActive, .softDisconnectActive, .restoring:
            false
        }
    }
}
