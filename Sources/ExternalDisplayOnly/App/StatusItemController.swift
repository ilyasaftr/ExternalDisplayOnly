import AppKit

/// Owns the menu bar status item: its icon, the status title/detail menu
/// items, and the tooltip. Rendering decisions live here, so `AppDelegate`
/// only has to say *what* the status is.
@MainActor
final class StatusItemController {
    // MARK: - Constants

    private static let tooltipTitle = "External Display Only"
    private static let statusIconSymbolName = "display.2"
    private static let indicatorSize = NSSize(width: 12, height: 12)
    private static let indicatorInset: CGFloat = 2

    // MARK: - State

    private let statusItem: NSStatusItem

    /// Status title and detail rows, added to the menu by `MenuBuilder`.
    let statusMenuItem: NSMenuItem
    let statusDetailMenuItem: NSMenuItem

    init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusMenuItem = NSMenuItem(
            title: AutomationStatusPresenter(status: .starting).menuTitle,
            action: nil,
            keyEquivalent: ""
        )
        statusDetailMenuItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    }

    /// Apply the menu bar icon.
    func setUp() {
        if #available(macOS 11.0, *) {
            statusItem.button?.image = NSImage(
                systemSymbolName: Self.statusIconSymbolName,
                accessibilityDescription: Self.tooltipTitle
            )
        } else {
            statusItem.button?.image = fallbackStatusIcon()
        }
    }

    /// Simple monitor glyph for macOS 10.15 (no SF Symbols).
    private func fallbackStatusIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { bounds in
            let inset: CGFloat = 2
            let screen = bounds.insetBy(dx: inset, dy: inset + 1)
            let stand = NSRect(
                x: bounds.midX - 2,
                y: bounds.minY + 1,
                width: 4,
                height: 3
            )
            let path = NSBezierPath(
                roundedRect: screen,
                xRadius: 2,
                yRadius: 2
            )
            path.append(NSBezierPath(rect: stand))
            NSColor.labelColor.setFill()
            path.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Attach the pop-up menu to the status item.
    func attach(menu: NSMenu) {
        statusItem.menu = menu
    }

    /// Reflect a new automation status in the menu bar.
    func apply(status: AutomationStatus) {
        let presenter = AutomationStatusPresenter(status: status)
        statusMenuItem.title = presenter.menuTitle
        statusMenuItem.image = statusIndicatorImage(for: presenter.indicator)
        statusMenuItem.image?.isTemplate = false

        if let detail = presenter.detail, presenter.showsDetail {
            statusDetailMenuItem.title = "  \(detail)"
            statusDetailMenuItem.isHidden = false
        } else {
            statusDetailMenuItem.title = ""
            statusDetailMenuItem.isHidden = true
        }

        statusItem.button?.toolTip = "\(Self.tooltipTitle)\n\(presenter.tooltip)"
    }

    private var indicatorImageCache: [StatusIndicator: NSImage] = [:]

    private func statusIndicatorImage(for indicator: StatusIndicator) -> NSImage? {
        if let cached = indicatorImageCache[indicator] { return cached }
        let color: NSColor
        switch indicator {
        case .active: color = .systemGreen
        case .idle: color = .systemGray
        case .neutral: color = .secondaryLabelColor
        case .busy: color = .systemOrange
        case .unavailable: color = .systemYellow
        case .error: color = .systemRed
        }

        let image = NSImage(size: Self.indicatorSize, flipped: false) { bounds in
            color.setFill()
            NSBezierPath(
                ovalIn: bounds.insetBy(dx: Self.indicatorInset, dy: Self.indicatorInset)
            ).fill()
            return true
        }
        image.isTemplate = false
        indicatorImageCache[indicator] = image
        return image
    }
}
