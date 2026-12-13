import Darwin
import Foundation

/// Bridges the private `KeyboardBrightnessClient` class from CoreBrightness
/// to read and set the keyboard backlight brightness (0.0–1.0) and its
/// auto-brightness setting.
///
/// Loaded dynamically via `dlopen` + `objc_msgSend` — the same pattern
/// already used by `SoftDisconnectAdapter` for CoreDisplay/SkyLight.
/// Every symbol and selector is checked before use: if anything is
/// missing (desktop Mac without keyboard backlight, or a future macOS
/// removes the class or a method), `isAvailable` is `false` and all
/// operations silently no-op instead of crashing.
@MainActor
final class KeyboardBrightnessAdapter: KeyboardBrightnessControlling {
    // MARK: - ObjC message function signatures

    /// Each call site casts `objc_msgSend` to a fixed-arity function pointer.
    /// Swift 6 disallows calling the variadic `objc_msgSend` symbol directly,
    /// so we resolve it from libobjc via `dlsym`.

    private typealias AllocFn = @convention(c) (AnyClass, Selector) -> AnyObject
    private typealias InitFn = @convention(c) (AnyObject, Selector) -> AnyObject
    private typealias FloatForIDFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias BoolForIDFn = @convention(c) (AnyObject, Selector, UInt64) -> Bool
    private typealias VoidBoolIDFn = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Void
    private typealias VoidFloatIDFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Void
    private typealias CopyIDsFn = @convention(c) (AnyObject, Selector) -> AnyObject?

    // MARK: - Constants

    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
    private static let className = "KeyboardBrightnessClient"
    private static let fallbackKeyboardID: UInt64 = 1

    private static let brightnessSelector = NSSelectorFromString("brightnessForKeyboard:")
    private static let setBrightnessSelector = NSSelectorFromString("setBrightness:forKeyboard:")
    private static let isAutoBrightnessSelector = NSSelectorFromString("isAutoBrightnessEnabledForKeyboard:")
    private static let enableAutoBrightnessSelector = NSSelectorFromString("enableAutoBrightness:forKeyboard:")
    private static let copyIDsSelector = NSSelectorFromString("copyKeyboardBacklightIDs")
    private static let isBuiltInSelector = NSSelectorFromString("isKeyboardBuiltIn:")

    // MARK: - State

    /// dlopen handles — `nonisolated(unsafe)` lets deinit close them without
    /// Sendable issues. Only written in init, never accessed concurrently.
    nonisolated(unsafe) private var frameworkHandle: UnsafeMutableRawPointer?
    nonisolated(unsafe) private var objcHandle: UnsafeMutableRawPointer?

    private let msgSend: UnsafeMutableRawPointer?
    private let client: AnyObject?
    private let keyboardID: UInt64

    var isAvailable: Bool { client != nil && msgSend != nil }

    // MARK: - Init

    init() {
        objcHandle = dlopen(nil, RTLD_LAZY | RTLD_LOCAL)
        frameworkHandle = dlopen(Self.frameworkPath, RTLD_NOW)

        guard let objcHandle,
              let msgSend = dlsym(objcHandle, "objc_msgSend"),
              frameworkHandle != nil,
              let cls = NSClassFromString(Self.className)
        else {
            self.msgSend = nil
            client = nil
            keyboardID = Self.fallbackKeyboardID
            return
        }
        self.msgSend = msgSend

        // Alloc-init the client: [[KeyboardBrightnessClient alloc] init]
        let allocFn = unsafeBitCast(msgSend, to: AllocFn.self)
        let initFn = unsafeBitCast(msgSend, to: InitFn.self)
        let instance = initFn(allocFn(cls, NSSelectorFromString("alloc")), NSSelectorFromString("init"))

        // Fail closed unless the client actually implements the methods
        // we call; a class existing is not enough.
        guard let object = instance as? NSObject,
              object.responds(to: Self.brightnessSelector),
              object.responds(to: Self.setBrightnessSelector)
        else {
            client = nil
            keyboardID = Self.fallbackKeyboardID
            return
        }
        client = instance
        keyboardID = Self.discoverKeyboardID(client: instance, msgSend: msgSend)
    }

    deinit {
        if let frameworkHandle { dlclose(frameworkHandle) }
        if let objcHandle { dlclose(objcHandle) }
    }

    /// Prefer the built-in keyboard's ID from CoreBrightness; fall back
    /// to the historical ID 1 when discovery is unavailable.
    private static func discoverKeyboardID(
        client: AnyObject,
        msgSend: UnsafeMutableRawPointer
    ) -> UInt64 {
        guard let object = client as? NSObject,
              object.responds(to: copyIDsSelector)
        else {
            return fallbackKeyboardID
        }
        let copyIDs = unsafeBitCast(msgSend, to: CopyIDsFn.self)
        guard let ids = copyIDs(client, copyIDsSelector) as? [NSNumber],
              !ids.isEmpty
        else {
            return fallbackKeyboardID
        }
        if object.responds(to: isBuiltInSelector) {
            let isBuiltIn = unsafeBitCast(msgSend, to: BoolForIDFn.self)
            for id in ids where isBuiltIn(client, isBuiltInSelector, id.uint64Value) {
                return id.uint64Value
            }
        }
        return ids[0].uint64Value
    }

    // MARK: - Public API

    /// Current keyboard brightness, 0.0–1.0. Returns `nil` when unavailable
    /// or if the ObjC call returns a sentinel value.
    func currentBrightness() -> Float? {
        guard let client, let msgSend else { return nil }
        let fn = unsafeBitCast(msgSend, to: FloatForIDFn.self)
        let value = fn(client, Self.brightnessSelector, keyboardID)
        // -1 or similar sentinel means "no data"; treat as unavailable
        guard value >= 0, value <= 1.1 else { return nil }
        return value
    }

    /// Set keyboard brightness to a value between 0.0 (off) and 1.0 (max).
    func setBrightness(_ value: Float) {
        guard let client, let msgSend else { return }
        let fn = unsafeBitCast(msgSend, to: VoidFloatIDFn.self)
        fn(client, Self.setBrightnessSelector, value, keyboardID)
    }

    /// Whether ambient-light auto-brightness is on, when the client
    /// supports reporting it.
    func isAutoBrightnessEnabled() -> Bool? {
        guard let client, let msgSend,
              (client as? NSObject)?.responds(to: Self.isAutoBrightnessSelector) == true
        else {
            return nil
        }
        let fn = unsafeBitCast(msgSend, to: BoolForIDFn.self)
        return fn(client, Self.isAutoBrightnessSelector, keyboardID)
    }

    /// Enable or disable auto-brightness so ambient-light adjustments
    /// don't override the dimmed state, and restore it afterwards.
    @discardableResult
    func setAutoBrightness(_ enabled: Bool) -> Bool {
        guard let client, let msgSend,
              (client as? NSObject)?.responds(to: Self.enableAutoBrightnessSelector) == true
        else {
            return false
        }
        let fn = unsafeBitCast(msgSend, to: VoidBoolIDFn.self)
        fn(client, Self.enableAutoBrightnessSelector, enabled, keyboardID)
        return true
    }
}
