import Foundation

/// Protocol so `KeyboardBrightnessPolicy` can be unit-tested with a fake.
@MainActor
protocol KeyboardBrightnessControlling: AnyObject {
    var isAvailable: Bool { get }
    func currentBrightness() -> Float?
    func setBrightness(_ value: Float)
    func isAutoBrightnessEnabled() -> Bool?
    @discardableResult func setAutoBrightness(_ enabled: Bool) -> Bool
}

/// Save-and-zero keyboard brightness when an external display takes over,
/// restore when the built-in panel is re-enabled. The saved state is
/// persisted, so a crash or force-quit while dimmed still restores the
/// original brightness and auto-brightness setting on next launch. All
/// operations are idempotent — calling dim twice won't double-save, and
/// restore is a one-shot.
///
/// If the adapter is unavailable (desktop Mac, missing framework), every
/// call is a silent no-op.
@MainActor
struct KeyboardBrightnessPolicy {
    private let adapter: KeyboardBrightnessControlling
    private let store: KeyboardStateStoring
    private var savedState: KeyboardBacklightState?
    private var appliedDim = false

    init(
        adapter: KeyboardBrightnessControlling,
        store: KeyboardStateStoring = UserDefaultsKeyboardStateStore()
    ) {
        self.adapter = adapter
        self.store = store
        savedState = store.load()
    }

    /// Whether the underlying hardware supports keyboard brightness control.
    /// `false` on desktop Macs or if CoreBrightness is unavailable.
    var isAvailable: Bool { adapter.isAvailable }

    /// Whether a dimmed state is waiting to be restored, including one
    /// recovered from a previous crashed session.
    var hasSavedState: Bool { savedState != nil }

    /// Save the current brightness and auto-brightness setting, then
    /// turn the backlight off. A recovered saved state is never
    /// overwritten; it is only re-applied once per launch.
    mutating func dim() {
        guard adapter.isAvailable else { return }
        if savedState != nil {
            if !appliedDim {
                if savedState?.autoBrightnessEnabled != nil {
                    adapter.setAutoBrightness(false)
                }
                adapter.setBrightness(0)
                appliedDim = true
            }
            return
        }
        guard let current = adapter.currentBrightness() else { return }
        let state = KeyboardBacklightState(
            brightness: current,
            autoBrightnessEnabled: adapter.isAutoBrightnessEnabled()
        )
        savedState = state
        store.save(state)
        // Only change auto-brightness when its original value was
        // captured; otherwise restore could not put it back.
        if state.autoBrightnessEnabled != nil {
            adapter.setAutoBrightness(false)
        }
        adapter.setBrightness(0)
        appliedDim = true
    }

    /// Restore the previously saved brightness and auto-brightness
    /// setting, if any were stored.
    mutating func restore() {
        guard let state = savedState else { return }
        // Keep the recovery record when the adapter is unavailable so
        // a later launch can still restore the original settings.
        guard adapter.isAvailable else { return }
        adapter.setBrightness(state.brightness)
        if let autoBrightnessEnabled = state.autoBrightnessEnabled,
           !adapter.setAutoBrightness(autoBrightnessEnabled) {
            // The setter is unsupported on this macOS; keep the
            // recovery record so a later launch can retry instead of
            // silently dropping the saved setting. Brightness was
            // restored, so a later dim must re-apply.
            appliedDim = false
            return
        }
        savedState = nil
        appliedDim = false
        store.clear()
    }
}
