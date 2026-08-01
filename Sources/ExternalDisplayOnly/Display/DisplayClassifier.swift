import Foundation

struct DisplayMetadata: Equatable, Sendable {
    var isVirtual: Bool?
    var isAirPlay: Bool?
    var productName: String?
}

/// Everything a classification rule needs to know about a display.
struct DisplayClassificationContext: Sendable {
    let isBuiltIn: Bool
    let vendorID: UInt32
    let name: String
    let metadata: DisplayMetadata?

    /// Lowercased display name plus metadata product name, used for
    /// substring-based classification.
    var normalizedName: String {
        "\(name) \(metadata?.productName ?? "")".lowercased()
    }
}

/// One display-kind classification rule. Returns a kind when the rule
/// matches, or `nil` to fall through to the next rule.
///
/// Adding a new display kind means adding a new rule — no changes to the
/// classifier itself (Open/Closed).
protocol DisplayClassificationRule: Sendable {
    func kind(for context: DisplayClassificationContext) -> DisplayKind?
}

/// Classifies a display into a `DisplayKind` by running an ordered pipeline
/// of rules. Rules are evaluated first-match-wins; the order is meaningful:
/// built-in beats everything, and the physical-external rule is terminal.
struct DisplayClassifier: Sendable {
    static let displayLinkVendorID: UInt32 = 0x17E9

    private let rules: [DisplayClassificationRule]

    init(rules: [DisplayClassificationRule] = DisplayClassifier.defaultRules) {
        self.rules = rules
    }

    static var defaultRules: [DisplayClassificationRule] {
        [
            BuiltInRule(),
            AirPlayRule(),
            DisplayLinkRule(),
            VirtualRule(),
            PhysicalExternalRule(),
        ]
    }

    func classify(
        isBuiltIn: Bool,
        vendorID: UInt32,
        name: String,
        metadata: DisplayMetadata?
    ) -> DisplayKind {
        let context = DisplayClassificationContext(
            isBuiltIn: isBuiltIn,
            vendorID: vendorID,
            name: name,
            metadata: metadata
        )
        return rules.lazy.compactMap { $0.kind(for: context) }.first ?? .unknown
    }
}

// MARK: - Rules

/// The built-in panel always classifies as `.builtIn`.
private struct BuiltInRule: DisplayClassificationRule {
    func kind(for context: DisplayClassificationContext) -> DisplayKind? {
        context.isBuiltIn ? .builtIn : nil
    }
}

/// AirPlay displays, flagged by CoreDisplay metadata or by name.
private struct AirPlayRule: DisplayClassificationRule {
    func kind(for context: DisplayClassificationContext) -> DisplayKind? {
        if context.metadata?.isAirPlay == true || context.normalizedName.contains("airplay") {
            return .airPlay
        }
        return nil
    }
}

/// DisplayLink adapters, identified by vendor ID or by name.
private struct DisplayLinkRule: DisplayClassificationRule {
    func kind(for context: DisplayClassificationContext) -> DisplayKind? {
        if context.vendorID == DisplayClassifier.displayLinkVendorID
            || context.normalizedName.contains("displaylink")
        {
            return .displayLink
        }
        return nil
    }
}

/// Sidecar and virtual displays, identified by name or CoreDisplay metadata.
private struct VirtualRule: DisplayClassificationRule {
    func kind(for context: DisplayClassificationContext) -> DisplayKind? {
        if context.normalizedName.contains("sidecar")
            || context.normalizedName.contains("virtual")
            || context.metadata?.isVirtual == true
        {
            return .virtual
        }
        return nil
    }
}

/// Terminal rule: CoreDisplay metadata is intentionally required before
/// treating an external display as physical. This avoids a false trigger if
/// private metadata disappears on a future macOS release.
private struct PhysicalExternalRule: DisplayClassificationRule {
    func kind(for context: DisplayClassificationContext) -> DisplayKind? {
        guard context.metadata != nil else { return .unknown }
        return .physicalExternal
    }
}
