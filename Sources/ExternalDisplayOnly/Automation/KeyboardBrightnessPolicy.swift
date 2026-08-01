import Foundation

/// Protocol so `KeyboardBrightnessPolicy` can be unit-tested with a fake.
@MainActor
protocol KeyboardBrightnessControlling: AnyObject {
    var isAvailable: Bool { get }
    func currentBrightness() -> Float?
    func setBrightness(_ value: Float)
    func disableAutoBrightness()
}

/// Save-and-zero keyboard brightness when an external display takes over,
/// restore when the built-in panel is re-enabled. All operations are
/// idempotent — calling dim twice won't double-save, and restore is a
/// one-shot.
///
/// If the adapter is unavailable (desktop Mac, missing framework), every
/// call is a silent no-op.
@MainActor
struct KeyboardBrightnessPolicy {
    private let adapter: KeyboardBrightnessControlling
    private var savedBrightness: Float?

    init(adapter: KeyboardBrightnessControlling) {
        self.adapter = adapter
        savedBrightness = nil
    }

    /// Whether the underlying hardware supports keyboard brightness control.
    /// `false` on desktop Macs or if CoreBrightness is unavailable.
    var isAvailable: Bool { adapter.isAvailable }

    /// Save the current brightness (if any) and set it to zero.
    mutating func dim() {
        guard adapter.isAvailable, savedBrightness == nil else { return }
        guard let current = adapter.currentBrightness(), current > 0 else { return }
        savedBrightness = current
        adapter.disableAutoBrightness()
        adapter.setBrightness(0)
    }

    /// Restore the previously saved brightness, if one was stored.
    mutating func restore() {
        guard let saved = savedBrightness else { return }
        adapter.setBrightness(saved)
        savedBrightness = nil
    }
}
