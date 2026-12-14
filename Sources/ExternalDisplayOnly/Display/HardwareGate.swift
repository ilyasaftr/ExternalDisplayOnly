import Darwin
import Foundation

/// Some hardware needs an explicit opt-in before the built-in display
/// is soft-disconnected. On base M3 MacBooks, reconnecting the built-in
/// display may require a restart, so automation stays off there until
/// the user allows it from the menu.
enum HardwareGate {
    static func requiresOptIn(brandString: String) -> Bool {
        // Exact match: "Apple M3" is the base chip; Pro/Max report
        // "Apple M3 Pro" / "Apple M3 Max" and are not affected.
        brandString.trimmingCharacters(in: .whitespacesAndNewlines) == "Apple M3"
    }

    static var currentRequiresOptIn: Bool {
        guard let brand = sysctlString("machdep.cpu.brand_string") else {
            return false
        }
        return requiresOptIn(brandString: brand)
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else {
            return nil
        }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else {
            return nil
        }
        return String(decoding: buffer.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }
}
