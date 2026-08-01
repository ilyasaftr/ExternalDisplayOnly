import AppKit
import CoreGraphics
import Darwin
import Foundation

/// Bridges the private `CoreDisplay` framework's per-display metadata
/// dictionary into the domain-safe `DisplayMetadata` type.
///
/// `@unchecked Sendable`: the class holds a dlopen handle that Swift's
/// Sendable rules cannot model. The handle is only written in `init` and
/// closed in `deinit`; `metadata(for:)` only touches the resolved function
/// pointer, so there is no concurrent access to share.
final class CoreDisplayMetadataProvider: @unchecked Sendable {
    private typealias CreateInfoFunction = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    // MARK: - Constants

    private static let coreDisplayFrameworkPath =
        "/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay"
    private static let createInfoSymbolName = "CoreDisplay_DisplayCreateInfoDictionary"

    // Keys in the CoreDisplay info dictionary.
    private static let productNameKey = "DisplayProductName"
    private static let fallbackLocale = "en_US"
    private static let isVirtualDeviceKey = "kCGDisplayIsVirtualDevice"
    private static let isAirPlayKey = "kCGDisplayIsAirPlay"

    // MARK: - State

    private let frameworkHandle: UnsafeMutableRawPointer?
    private let createInfo: CreateInfoFunction?

    init() {
        frameworkHandle = dlopen(Self.coreDisplayFrameworkPath, RTLD_LAZY | RTLD_LOCAL)
        if let frameworkHandle, let symbol = dlsym(frameworkHandle, Self.createInfoSymbolName) {
            createInfo = unsafeBitCast(symbol, to: CreateInfoFunction.self)
        } else {
            createInfo = nil
        }
    }

    deinit {
        if let frameworkHandle { dlclose(frameworkHandle) }
    }

    func metadata(for displayID: CGDirectDisplayID) -> DisplayMetadata? {
        guard let dictionary = createInfo?(displayID)?.takeRetainedValue() as? [String: Any] else {
            return nil
        }

        let names = dictionary[Self.productNameKey] as? [String: String]
        let localizedName = names?[Locale.current.identifier]
            ?? names?[Self.fallbackLocale]
            ?? names?.values.first
        return DisplayMetadata(
            isVirtual: dictionary[Self.isVirtualDeviceKey] as? Bool,
            isAirPlay: dictionary[Self.isAirPlayKey] as? Bool,
            productName: localizedName
        )
    }
}

/// Enumerates the online display list through CoreGraphics and maps each
/// display into a `DisplayRecord`.
///
/// `@unchecked Sendable`: the class is a read-only facade over C APIs; all
/// state is immutable after `init`, so there is no shared mutable state to
/// protect.
final class CoreGraphicsDisplayInventory: DisplayInventoryProviding, @unchecked Sendable {
    private static let screenNumberKey = NSDeviceDescriptionKey("NSScreenNumber")

    private let metadataProvider: CoreDisplayMetadataProvider
    private let classifier: DisplayClassifier

    init(
        metadataProvider: CoreDisplayMetadataProvider = CoreDisplayMetadataProvider(),
        classifier: DisplayClassifier = DisplayClassifier()
    ) {
        self.metadataProvider = metadataProvider
        self.classifier = classifier
    }

    func currentInventory() throws -> DisplayInventory {
        var count: UInt32 = 0
        let countResult = CGGetOnlineDisplayList(0, nil, &count)
        guard countResult == .success else {
            throw DisplayManagerError.inventoryFailed("CGGetOnlineDisplayList count returned \(countResult.rawValue).")
        }

        var identifiers = [CGDirectDisplayID](repeating: 0, count: Int(count))
        let listResult = CGGetOnlineDisplayList(count, &identifiers, &count)
        guard listResult == .success else {
            throw DisplayManagerError.inventoryFailed("CGGetOnlineDisplayList returned \(listResult.rawValue).")
        }

        let records = identifiers.prefix(Int(count)).map(makeRecord)
        return DisplayInventory(displays: records)
    }

    private func makeRecord(displayID: CGDirectDisplayID) -> DisplayRecord {
        let metadata = metadataProvider.metadata(for: displayID)
        let name = screenName(for: displayID) ?? metadata?.productName ?? "Display \(displayID)"
        let vendorID = CGDisplayVendorNumber(displayID)
        let bounds = CGDisplayBounds(displayID)
        let kind = classifier.classify(
            isBuiltIn: CGDisplayIsBuiltin(displayID) != 0,
            vendorID: vendorID,
            name: name,
            metadata: metadata
        )

        return DisplayRecord(
            runtimeID: displayID,
            identity: DisplayIdentity(
                vendorID: vendorID,
                modelID: CGDisplayModelNumber(displayID),
                serialNumber: CGDisplaySerialNumber(displayID),
                unitNumber: CGDisplayUnitNumber(displayID)
            ),
            name: name,
            kind: kind,
            isOnline: CGDisplayIsOnline(displayID) != 0,
            isActive: CGDisplayIsActive(displayID) != 0,
            isMain: displayID == CGMainDisplayID(),
            width: Int(bounds.width),
            height: Int(bounds.height)
        )
    }

    private func screenName(for displayID: CGDirectDisplayID) -> String? {
        NSScreen.screens.first { screen in
            (screen.deviceDescription[Self.screenNumberKey] as? NSNumber)?.uint32Value == displayID
        }?.localizedName
    }
}
