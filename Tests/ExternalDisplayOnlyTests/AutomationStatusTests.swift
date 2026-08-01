import XCTest
@testable import ExternalDisplayOnly

final class AutomationStatusTests: XCTestCase {
    func testMenuTitlesCollapseDetailIntoShortLabels() {
        let starting = AutomationStatusPresenter(status: .starting)
        XCTAssertEqual(starting.menuTitle, "Starting…")

        let idle = AutomationStatusPresenter(status: .builtInActive("no wired external display"))
        XCTAssertEqual(idle.menuTitle, "Idle")

        let active = AutomationStatusPresenter(status: .softDisconnectActive("External"))
        XCTAssertEqual(active.menuTitle, "Active")

        let restoring = AutomationStatusPresenter(status: .restoring)
        XCTAssertEqual(restoring.menuTitle, "Restoring…")

        let unsupported = AutomationStatusPresenter(status: .unsupported("missing API"))
        XCTAssertEqual(unsupported.menuTitle, "Unavailable")

        let failed = AutomationStatusPresenter(status: .failed("boom"))
        XCTAssertEqual(failed.menuTitle, "Error")
    }

    func testTooltipKeepsDetailWhenPresent() {
        XCTAssertEqual(
            AutomationStatusPresenter(status: .builtInActive("no wired external display")).tooltip,
            "Idle — no wired external display"
        )
        XCTAssertEqual(AutomationStatusPresenter(status: .restoring).tooltip, "Restoring…")
    }

    func testIndicatorsMatchStatusSeverity() {
        XCTAssertEqual(AutomationStatusPresenter(status: .softDisconnectActive("External")).indicator, .active)
        XCTAssertEqual(AutomationStatusPresenter(status: .builtInActive("idle")).indicator, .idle)
        XCTAssertEqual(AutomationStatusPresenter(status: .starting).indicator, .neutral)
        XCTAssertEqual(AutomationStatusPresenter(status: .restoring).indicator, .busy)
        XCTAssertEqual(AutomationStatusPresenter(status: .unsupported("missing")).indicator, .unavailable)
        XCTAssertEqual(AutomationStatusPresenter(status: .failed("boom")).indicator, .error)
    }

    func testDetailOnlyShownForUnsupportedAndFailed() {
        XCTAssertTrue(AutomationStatusPresenter(status: .unsupported("missing")).showsDetail)
        XCTAssertTrue(AutomationStatusPresenter(status: .failed("boom")).showsDetail)
        XCTAssertFalse(AutomationStatusPresenter(status: .starting).showsDetail)
        XCTAssertFalse(AutomationStatusPresenter(status: .builtInActive("idle")).showsDetail)
        XCTAssertFalse(AutomationStatusPresenter(status: .softDisconnectActive("External")).showsDetail)
        XCTAssertFalse(AutomationStatusPresenter(status: .restoring).showsDetail)
    }

    func testDisplayKindMenuLabelsAreShort() {
        XCTAssertEqual(DisplayKind.builtIn.menuLabel, "built-in")
        XCTAssertEqual(DisplayKind.physicalExternal.menuLabel, "external")
        XCTAssertEqual(DisplayKind.airPlay.menuLabel, "AirPlay")
        XCTAssertEqual(DisplayKind.virtual.menuLabel, "virtual")
        XCTAssertEqual(DisplayKind.displayLink.menuLabel, "DisplayLink")
        XCTAssertEqual(DisplayKind.unknown.menuLabel, "unknown")
    }
}
