import Foundation

struct DisplayIdentity: Codable, Equatable, Hashable, Sendable {
    let vendorID: UInt32
    let modelID: UInt32
    let serialNumber: UInt32
    let unitNumber: UInt32
}

enum DisplayKind: String, Codable, Equatable, Sendable {
    case builtIn
    case physicalExternal
    case airPlay
    case virtual
    case displayLink
    case unknown
}

struct DisplayRecord: Codable, Equatable, Sendable, Identifiable {
    let runtimeID: UInt32
    let identity: DisplayIdentity
    let name: String
    let kind: DisplayKind
    let isOnline: Bool
    let isActive: Bool
    let isMain: Bool
    let width: Int
    let height: Int

    var id: UInt32 { runtimeID }
    var pixelArea: Int { width * height }
    var isQualifyingExternal: Bool {
        kind == .physicalExternal && isOnline && isActive
    }
}

struct DisplayInventory: Equatable, Sendable {
    let displays: [DisplayRecord]

    var builtIn: DisplayRecord? {
        displays.first { $0.kind == .builtIn }
    }

    var qualifyingExternals: [DisplayRecord] {
        displays.filter(\.isQualifyingExternal)
    }

    var preferredExternal: DisplayRecord? {
        qualifyingExternals.sorted {
            if $0.isMain != $1.isMain { return $0.isMain }
            if $0.pixelArea != $1.pixelArea { return $0.pixelArea > $1.pixelArea }
            return $0.runtimeID < $1.runtimeID
        }.first
    }
}

struct DisplayCapabilities: Equatable, Sendable {
    let softDisconnectAvailable: Bool
    let limitation: String?

    static let unavailable = DisplayCapabilities(
        softDisconnectAvailable: false,
        limitation: "Soft disconnect APIs are unavailable on this macOS version."
    )
}

enum RestoreReason: String, Codable, Equatable, Sendable {
    case noExternalDisplay
    case applicationTermination
    case interruptedSession
    case automationPaused
    case manual
}

/// How automation behaves when a qualifying external display is connected.
enum AutomationMode: String, Codable, Equatable, Sendable {
    /// Soft-disconnect the built-in display whenever a qualifying
    /// external display is connected.
    case automatic
    /// Keep the built-in display on until the external display is
    /// unplugged; the next dock returns to `automatic`.
    case pausedUntilUndock
    /// Never soft-disconnect.
    case off
}

enum AutomationDecision: Equatable, Sendable {
    case standby
    case restore(RestoreReason)
    case activateSoftDisconnect
    case unsupported(String)
}

enum AutomationStatus: Equatable, Sendable {
    case starting
    case builtInActive(String)
    case softDisconnectActive(String)
    case restoring
    case unsupported(String)
    case failed(String)
}

extension DisplayKind {
    var menuLabel: String {
        switch self {
        case .builtIn: NSLocalizedString("built-in", comment: "")
        case .physicalExternal: NSLocalizedString("external", comment: "")
        case .airPlay: NSLocalizedString("AirPlay", comment: "")
        case .virtual: NSLocalizedString("virtual", comment: "")
        case .displayLink: NSLocalizedString("DisplayLink", comment: "")
        case .unknown: NSLocalizedString("unknown", comment: "")
        }
    }
}

enum StatusIndicator: Equatable, Hashable, Sendable {
    case active
    case idle
    case neutral
    case busy
    case unavailable
    case error
}

struct DisplaySessionSnapshot: Codable, Equatable, Sendable {
    /// Schema 4 snapshots were created with a session-scoped display
    /// configuration. Schema 3 snapshots come from versions that used
    /// a permanent configuration, so restoring one must also repair
    /// the permanent baseline.
    static let currentSchemaVersion = 4

    let schemaVersion: Int
    let createdAt: Date
    let builtInIdentity: DisplayIdentity
    let builtInLastRuntimeID: UInt32

    init(
        schemaVersion: Int = DisplaySessionSnapshot.currentSchemaVersion,
        createdAt: Date = Date(),
        builtInIdentity: DisplayIdentity,
        builtInLastRuntimeID: UInt32
    ) {
        self.schemaVersion = schemaVersion
        self.createdAt = createdAt
        self.builtInIdentity = builtInIdentity
        self.builtInLastRuntimeID = builtInLastRuntimeID
    }
}

/// Scope of a display configuration change.
enum DisplayConfigurationScope: Equatable, Sendable {
    /// Current login session only; logout/reboot reverts it.
    case session
    /// Written to the permanent configuration. Only used to repair
    /// state left by versions that disabled the display permanently.
    case permanent
}
