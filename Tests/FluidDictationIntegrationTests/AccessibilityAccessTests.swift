import AppKit
@testable import Roger_That_Debug
import XCTest

@MainActor
final class AccessibilityAccessTests: XCTestCase {
    func testAccessToChosenAppsIsNotReportedAsAccessToAllApps() {
        XCTAssertEqual(AccessibilityAccess.resolve(isTrusted: true, isTrustedForAllApps: { false }), .chosenApps)
        XCTAssertEqual(AccessibilityAccess.resolve(isTrusted: true, isTrustedForAllApps: { true }), .allApps)
        XCTAssertEqual(AccessibilityAccess.resolve(isTrusted: false, isTrustedForAllApps: { true }), .none)
    }

    func testTrustMeansAllAppsWhereMacOSCannotLimitIt() {
        XCTAssertEqual(AccessibilityAccess.resolve(isTrusted: true, isTrustedForAllApps: { nil }), .allApps)
    }

    func testPaneFollowsTheMacOSVersion() {
        func pane(_ major: Int, _ minor: Int) -> AccessibilitySettingsPane {
            .init(version: OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0))
        }
        XCTAssertEqual(pane(15, 0), .accessibility)
        XCTAssertEqual(pane(26, 4), .accessibility)
        XCTAssertEqual(pane(27, 0), .deviceControl)
        XCTAssertEqual(pane(27, 2), .deviceControl)
        XCTAssertEqual(pane(27, 3), .protectionOverride)
        XCTAssertEqual(pane(28, 0), .protectionOverride)
    }

    func testOnlyTheOldPanesAskForADrag() {
        XCTAssertTrue(AccessibilitySettingsPane.accessibility.acceptsDraggedApps)
        XCTAssertTrue(AccessibilitySettingsPane.deviceControl.acceptsDraggedApps)
        XCTAssertFalse(AccessibilitySettingsPane.protectionOverride.acceptsDraggedApps)
    }

    func testSettingsFrameIgnoresSheetsAndWorksOnOtherScreens() {
        let sheet = CGRect(x: 1181, y: 532, width: 460, height: 343)
        let main = CGRect(x: 1041, y: 287, width: 740, height: 833)
        XCTAssertEqual(
            AccessibilityGuidePlacement.settingsFrame(windows: [sheet, main], primaryScreenHeight: 1440),
            NSRect(x: 1041, y: 320, width: 740, height: 833)
        )
        // A display below the primary one has negative coordinates in AppKit.
        XCTAssertEqual(
            AccessibilityGuidePlacement.settingsFrame(windows: [main.offsetBy(dx: 0, dy: 1440)], primaryScreenHeight: 1440)?.minY,
            -1120
        )
        XCTAssertNil(AccessibilityGuidePlacement.settingsFrame(windows: [], primaryScreenHeight: 1440))
    }

    func testStepsLeadToAllApps() {
        let steps = AccessibilitySettingsPane.protectionOverride.steps(appName: "Roger That").joined(separator: " ")
        XCTAssertTrue(steps.contains("Override System Protections"))
        XCTAssertFalse(steps.contains("Drag"))
    }

    func testGuideStaysClearOfSystemSettings() {
        let visible = NSRect(x: 0, y: 0, width: 1512, height: 944)
        let size = NSSize(width: 560, height: 170)
        let windows = [
            "room below": NSRect(x: 400, y: 260, width: 720, height: 600),
            "room above": NSRect(x: 400, y: 20, width: 720, height: 600),
            "room at the right": NSRect(x: 40, y: 20, width: 720, height: 900),
            "room at the left": NSRect(x: 760, y: 20, width: 720, height: 900),
        ]
        for (name, settings) in windows {
            let guide = AccessibilityGuidePlacement.frame(size: size, settings: settings, visible: visible)
            XCTAssertFalse(guide.intersects(settings), name)
            XCTAssertTrue(visible.contains(guide), name)
        }
    }

    func testGuideStaysOnScreenWithoutAFreeSide() {
        let visible = NSRect(x: 0, y: 0, width: 1280, height: 720)
        let size = NSSize(width: 560, height: 170)
        for settings in [visible.insetBy(dx: 100, dy: 40), nil] {
            XCTAssertTrue(visible.contains(AccessibilityGuidePlacement.frame(size: size, settings: settings, visible: visible)))
        }
    }
}
