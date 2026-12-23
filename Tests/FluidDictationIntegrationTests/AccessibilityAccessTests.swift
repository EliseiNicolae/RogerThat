import AppKit
import AVFoundation
@testable import Roger_That_Debug
import SwiftUI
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
        let laptop = NSRect(x: 0, y: 0, width: 1512, height: 944)
        let cases = [
            "room below": (laptop, NSRect(x: 400, y: 540, width: 720, height: 390)),
            "room above": (laptop, NSRect(x: 400, y: 20, width: 720, height: 390)),
            "room at the right": (laptop, NSRect(x: 40, y: 20, width: 740, height: 900)),
            "room at the left": (laptop, NSRect(x: 740, y: 20, width: 740, height: 900)),
            "centered": (laptop, NSRect(x: 386, y: 20, width: 740, height: 900)),
            "centered on a 13-inch screen": (NSRect(x: 0, y: 0, width: 1440, height: 816), NSRect(x: 350, y: 20, width: 740, height: 780)),
        ]
        for (name, (visible, settings)) in cases {
            let guide = AccessibilityGuidePlacement.frame(size: self.guideSize(settings: settings, visible: visible), settings: settings, visible: visible)
            XCTAssertFalse(guide.intersects(settings), name)
            XCTAssertTrue(visible.contains(guide), name)
        }
    }

    func testGuideGrowsWhereThereIsRoom() {
        let visible = NSRect(x: 0, y: 0, width: 2560, height: 1330)
        let settings = NSRect(x: 910, y: 300, width: 740, height: 833)
        XCTAssertEqual(AccessibilityGuidePlacement.width(settings: settings, visible: visible), 400)
        XCTAssertEqual(AccessibilityGuidePlacement.width(settings: visible, visible: visible), 320)
    }

    func testGuideVideoIsInTheAppAndHasTheExpectedShape() async throws {
        let url = try XCTUnwrap(AccessibilityStepsGuideView.videoURL)
        let asset = AVURLAsset(url: url)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(videoTracks.first)
        let size = try await track.load(.naturalSize)
        XCTAssertEqual(size.width / size.height, AccessibilityStepsGuideView.videoAspectRatio, accuracy: 0.001)
        // Sound would play over whatever the user is listening to.
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertTrue(audioTracks.isEmpty)
    }

    private func guideSize(settings: NSRect?, visible: NSRect) -> NSSize {
        let pane = AccessibilitySettingsPane.protectionOverride
        let guide = AccessibilityStepsGuideView(
            width: AccessibilityGuidePlacement.width(settings: settings, visible: visible),
            appIcon: NSImage(),
            title: "Add Roger That to \(pane.name)",
            steps: pane.steps(appName: "Roger That"),
            onClose: {}
        )
        return NSHostingView(rootView: guide).fittingSize
    }

    func testGuideStaysOnScreenWithoutAFreeSide() {
        let visible = NSRect(x: 0, y: 0, width: 1280, height: 720)
        for settings in [visible.insetBy(dx: 100, dy: 40), nil] {
            let size = self.guideSize(settings: settings, visible: visible)
            XCTAssertTrue(visible.contains(AccessibilityGuidePlacement.frame(size: size, settings: settings, visible: visible)))
        }
    }
}
