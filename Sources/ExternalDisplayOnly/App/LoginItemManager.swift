import Foundation
import ServiceManagement

/// Manages the "Launch at Login" preference via SMAppService.
/// SMAppService requires macOS 13.0; on older macOS the class is unavailable
/// and callers should guard with `#available(macOS 13.0, *)`.
@available(macOS 13.0, *)
@MainActor
final class LoginItemManager {
    enum State: Equatable {
        case enabled
        case disabled
        case requiresApproval
        case unavailable(String)
    }

    private let service: SMAppService

    init(service: SMAppService = .mainApp) {
        self.service = service
    }

    var state: State {
        switch service.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered: .disabled
        case .notFound: .unavailable("app must be installed in Applications")
        @unknown default: .unavailable("unknown ServiceManagement status")
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            guard service.status != .enabled else { return }
            try service.register()
        } else {
            guard service.status != .notRegistered else { return }
            try service.unregister()
        }
    }
}
