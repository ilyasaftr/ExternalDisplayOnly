import Foundation
import Darwin

/// Bridges the private `KeyboardBrightnessClient` class from CoreBrightness
/// to read and set the keyboard backlight brightness (0.0–1.0).
///
/// Loaded dynamically via `dlopen` + `objc_msgSend` — the same pattern
/// already used by `SoftDisconnectAdapter` for CoreDisplay/SkyLight.
///
/// If CoreBrightness isn't available (desktop Mac without keyboard backlight,
/// or future macOS removes the class), `isAvailable` is `false` and all
/// operations silently no-op.
@MainActor
final class KeyboardBrightnessAdapter: KeyboardBrightnessControlling {
    // MARK: - ObjC message function signatures

    /// Each call site casts `objc_msgSend` to a fixed-arity function pointer.
    /// Swift 6 disallows calling the variadic `objc_msgSend` symbol directly,
    /// so we resolve it from libobjc via `dlsym`.

    private typealias AllocFn = @convention(c) (AnyClass, Selector) -> AnyObject
    private typealias InitFn = @convention(c) (AnyObject, Selector) -> AnyObject
    private typealias FloatForIntFn = @convention(c) (
        AnyObject, Selector, Int
    ) -> Float
    private typealias VoidBoolIntFn = @convention(c) (
        AnyObject, Selector, Bool, Int
    ) -> Void
    private typealias VoidFloatIntFn = @convention(c) (
        AnyObject, Selector, Float, Int
    ) -> Void

    // MARK: - Constants

    private static let frameworkPath =
        "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
    private static let className = "KeyboardBrightnessClient"
    private static let keyboardID: Int = 1

    // MARK: - State

    /// dlopen handles — `nonisolated(unsafe)` lets deinit close them without
    /// Sendable issues. Only written in init, never accessed concurrently.
    nonisolated(unsafe) private var frameworkHandle: UnsafeMutableRawPointer?
    nonisolated(unsafe) private var objcHandle: UnsafeMutableRawPointer?

    private let client: AnyObject?

    var isAvailable: Bool { client != nil }

    // MARK: - Init

    init() {
        // Resolve objc_msgSend from libobjc so we can cast it to fixed-arity
        // function pointers (Swift 6 disallows calling it as a variadic).
        objcHandle = dlopen(nil, RTLD_LAZY | RTLD_LOCAL)
        guard let objcHandle else { client = nil; return }

        frameworkHandle = dlopen(Self.frameworkPath, RTLD_NOW)
        guard let cls = NSClassFromString(Self.className) else {
            client = nil
            return
        }

        // Alloc-init the client: [[KeyboardBrightnessClient alloc] init]
        let allocSel = sel_registerName("alloc")
        let initSel = sel_registerName("init")
        let allocFn = Self.resolveSymbol(
            from: objcHandle, name: "objc_msgSend", as: AllocFn.self
        )!
        let initFn = Self.resolveSymbol(
            from: objcHandle, name: "objc_msgSend", as: InitFn.self
        )!
        client = initFn(allocFn(cls, allocSel), initSel)
    }

    deinit {
        if let frameworkHandle { dlclose(frameworkHandle) }
        if let objcHandle { dlclose(objcHandle) }
    }

    // MARK: - Public API

    /// Current keyboard brightness, 0.0–1.0. Returns `nil` when unavailable
    /// or if the ObjC call returns a sentinel value.
    func currentBrightness() -> Float? {
        guard let client, let objcHandle else { return nil }
        let sel = sel_registerName("brightnessForKeyboard:")
        let fn = Self.resolveSymbol(
            from: objcHandle, name: "objc_msgSend", as: FloatForIntFn.self
        )!
        let value = fn(client, sel, Self.keyboardID)
        // -1 or similar sentinel means "no data"; treat as unavailable
        guard value >= 0, value <= 1.1 else { return nil }
        return value
    }

    /// Set keyboard brightness to a value between 0.0 (off) and 1.0 (max).
    func setBrightness(_ value: Float) {
        guard let client, let objcHandle else { return }
        let sel = sel_registerName("setBrightness:forKeyboard:")
        let fn = Self.resolveSymbol(
            from: objcHandle, name: "objc_msgSend", as: VoidFloatIntFn.self
        )!
        fn(client, sel, value, Self.keyboardID)
    }

    /// Disable auto-brightness so ambient-light adjustments don't override
    /// our zero setting.
    func disableAutoBrightness() {
        guard let client, let objcHandle else { return }
        let sel = sel_registerName("enableAutoBrightness:forKeyboard:")
        let fn = Self.resolveSymbol(
            from: objcHandle, name: "objc_msgSend", as: VoidBoolIntFn.self
        )!
        fn(client, sel, false, Self.keyboardID)
    }

    // MARK: - Helpers

    /// Resolve a symbol and cast it to the requested function type.
    private static func resolveSymbol<Function>(
        from handle: UnsafeMutableRawPointer,
        name: String,
        as type: Function.Type
    ) -> Function? {
        guard let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: type)
    }
}
