import Foundation

/// The app's `rogerthat://` link, shared with the widgets, and its app group.
enum AppLink {
    /// The app group container, where the diagnostics log is kept.
    static let appGroup = "group.com.fluidminimal.rogerthat"
    static let urlScheme = "rogerthat"

    /// Opens the app and starts recording a new note (the Home Screen and Lock Screen widgets).
    static let recordURL = URL(string: "\(urlScheme)://record")!
}

/// "Start a new note", sent by `StartNoteIntent` (the Lock Screen and Control Center button, Siri, Shortcuts, Back
/// Tap). iOS refuses to open a custom scheme like `rogerthat://` from an App Intent, so the intent sends a Darwin
/// notification instead: it reaches the app whether the intent runs in the app or in the widget extension.
enum RecordRequest {
    private static let name = "com.fluidminimal.rogerthat.record-request" as CFString
    nonisolated(unsafe) private static var handler: (@MainActor () -> Void)?

    static func post() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(self.name), nil, nil, true)
    }

    /// The app calls this once, at launch.
    @MainActor
    static func observe(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil,
            { _, _, _, _, _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { RecordRequest.handler?() }
                }
            },
            self.name, nil, .deliverImmediately)
    }
}
