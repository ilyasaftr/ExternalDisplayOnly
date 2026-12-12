import CoreGraphics
import Foundation

/// Dynamically loads and invokes `CGSConfigureDisplayEnabled` (or the SkyLight
/// equivalent `SLSConfigureDisplayEnabled`) to soft-disconnect or reconnect a
/// display through a runtime-resolved private API.
///
/// The adapter retains dlopen handles for its entire lifetime so symbol pointers
/// remain valid.  It probes both CoreGraphics and SkyLight and picks the first
/// successful resolution.
///
/// It also loads an all-display-list function (`CGSGetDisplayList` or
/// `SLSGetDisplayList`) that returns *all* displays including disabled ones —
/// unlike `CGGetOnlineDisplayList` which may omit soft-disconnected panels.
@MainActor
final class SoftDisconnectAdapter {
    // MARK: - Function pointer types

    typealias ConfigureDisplayEnabledFn = @convention(c) (
        OpaquePointer?,       // CGDisplayConfigRef
        CGDirectDisplayID,    // display ID
        Bool                  // true = enable, false = disable
    ) -> CGError

    /// `CGSGetDisplayList` / `SLSGetDisplayList`:
    /// (maxDisplays, displayArray, displayCount) -> CGError
    typealias GetDisplayListFn = @convention(c) (
        UInt32,                                    // maxDisplays
        UnsafeMutablePointer<CGDirectDisplayID>?,  // displayArray
        UnsafeMutablePointer<UInt32>?              // displayCount
    ) -> CGError

    // MARK: - Constants

    /// dlopen(nil) = main image + all loaded frameworks.
    private static let defaultImagePath: String? = nil
    private static let coreGraphicsFrameworkPath =
        "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"
    private static let skyLightFrameworkPath =
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
    private static let configureDisplayEnabledSymbols = [
        "CGSConfigureDisplayEnabled",
        "SLSConfigureDisplayEnabled",
    ]
    private static let getDisplayListSymbols = ["CGSGetDisplayList", "SLSGetDisplayList"]

    // MARK: - State

    /// Retained dlopen handles — kept open for adapter lifetime.
    ///
    /// `nonisolated(unsafe)` lets `deinit` close them without Sendable issues.
    /// Handles are only written in `init` and read in `deinit`, never
    /// concurrently, so bypassing Sendable checking is safe.
    nonisolated(unsafe) private let handles: [UnsafeMutableRawPointer]

    private let configureDisplayEnabled: ConfigureDisplayEnabledFn?
    private let getDisplayList: GetDisplayListFn?

    /// Whether the private symbol resolved successfully.
    var isAvailable: Bool { configureDisplayEnabled != nil }

    // MARK: - Init

    init() {
        handles = Self.openFrameworkHandles()
        configureDisplayEnabled = Self.resolveSymbol(
            from: handles,
            names: Self.configureDisplayEnabledSymbols,
            as: ConfigureDisplayEnabledFn.self
        )
        getDisplayList = Self.resolveSymbol(
            from: handles,
            names: Self.getDisplayListSymbols,
            as: GetDisplayListFn.self
        )
    }

    /// dlopen the main image plus both candidate frameworks, retaining every
    /// handle that opened so symbol pointers stay valid.
    private static func openFrameworkHandles() -> [UnsafeMutableRawPointer] {
        let paths = [
            defaultImagePath,
            coreGraphicsFrameworkPath,
            skyLightFrameworkPath,
        ]
        return paths.compactMap { path in
            dlopen(path, RTLD_LAZY | RTLD_LOCAL)
        }
    }

    /// Resolve the first matching symbol across all handles and cast it to
    /// the requested C function type.
    private static func resolveSymbol<Function>(
        from handles: [UnsafeMutableRawPointer],
        names: [String],
        as type: Function.Type
    ) -> Function? {
        for handle in handles {
            for name in names {
                if let sym = dlsym(handle, name) {
                    return unsafeBitCast(sym, to: type)
                }
            }
        }
        return nil
    }

    deinit {
        for handle in handles {
            dlclose(handle)
        }
    }

    // MARK: - All Display List

    /// Returns all display IDs including soft-disconnected (disabled) ones.
    /// Falls back to `CGGetOnlineDisplayList` if the private function is unavailable.
    func allDisplayIDs() -> [CGDirectDisplayID] {
        if let getDisplayList {
            var count: UInt32 = 0
            let countResult = getDisplayList(0, nil, &count)
            guard countResult == .success, count > 0 else {
                return onlineDisplayIDsFallback()
            }
            var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
            let listResult = getDisplayList(count, &ids, &count)
            guard listResult == .success else {
                return onlineDisplayIDsFallback()
            }
            return Array(ids.prefix(Int(count)))
        }
        return onlineDisplayIDsFallback()
    }

    private func onlineDisplayIDsFallback() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    // MARK: - Soft Disconnect

    /// Soft-disconnect a display: it becomes online but inactive.
    /// Session-scoped (see `configure`) so logout/reboot always
    /// restores the built-in display.
    func disable(displayID: CGDirectDisplayID) throws {
        try configure(
            displayID: displayID,
            enabled: false,
            scope: .session,
            symbolName: "CGSConfigureDisplayEnabled",
            unavailableError: .softDisconnectUnavailable,
            failure: DisplayManagerError.softDisconnectFailed
        )
    }

    /// Re-enable a soft-disconnected display. Session-scoped, except
    /// when repairing a permanent configuration left by an older
    /// version.
    func enable(
        displayID: CGDirectDisplayID,
        scope: DisplayConfigurationScope = .session
    ) throws {
        try configure(
            displayID: displayID,
            enabled: true,
            scope: scope,
            symbolName: "CGSConfigureDisplayEnabled",
            unavailableError: .reconnectFailed("CGSConfigureDisplayEnabled symbol is unavailable."),
            failure: DisplayManagerError.reconnectFailed
        )
    }

    /// Shared driver for the configure transaction used by both `disable` and
    /// `enable`: begin a display configuration, apply the private-API change,
    /// then complete it for the current login session only. Session scope
    /// means logout or reboot always restores the built-in display, even
    /// if the app crashed, was deleted, or its recovery snapshot is lost.
    private func configure(
        displayID: CGDirectDisplayID,
        enabled: Bool,
        scope: DisplayConfigurationScope,
        symbolName: String,
        unavailableError: DisplayManagerError,
        failure: (String) -> DisplayManagerError
    ) throws {
        guard let fn = configureDisplayEnabled else {
            throw unavailableError
        }

        var config: CGDisplayConfigRef?
        let beginResult = CGBeginDisplayConfiguration(&config)
        guard beginResult == .success else {
            throw failure(
                "CGBeginDisplayConfiguration returned error \(beginResult.rawValue)."
            )
        }

        let configureResult = fn(config, displayID, enabled)
        guard configureResult == .success else {
            CGCancelDisplayConfiguration(config)
            throw failure(
                "\(symbolName)(\(enabled)) returned error \(configureResult.rawValue)."
            )
        }

        let completeResult = CGCompleteDisplayConfiguration(
            config,
            scope == .permanent ? .permanently : .forSession
        )
        guard completeResult == .success else {
            // config is consumed by CGCompleteDisplayConfiguration even on failure — do not cancel.
            throw failure(
                "CGCompleteDisplayConfiguration returned error \(completeResult.rawValue)."
            )
        }
    }

    // MARK: - Verification

    /// Verify the display actually transitioned to the expected state.
    func verifyDisabled(displayID: CGDirectDisplayID) -> Bool {
        CGDisplayIsActive(displayID) == 0
    }

    /// Verify the display is active again after reconnect.
    func verifyEnabled(displayID: CGDirectDisplayID) -> Bool {
        CGDisplayIsActive(displayID) != 0
    }
}
