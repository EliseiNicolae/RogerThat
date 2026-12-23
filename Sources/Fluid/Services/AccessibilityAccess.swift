import ApplicationServices
import Foundation

/// How much of other apps macOS lets this app read and control.
///
/// Until macOS 27.2 this is all or nothing. macOS 27.3 also lets people allow only the apps they
/// choose, and `AXIsProcessTrusted()` is true as soon as one app is chosen, so it can no longer tell
/// whether dictation works everywhere.
nonisolated enum AccessibilityAccess: Equatable, Sendable {
    case none
    case chosenApps
    case allApps

    static var current: Self {
        self.resolve(
            isTrusted: AXIsProcessTrusted(),
            isTrustedForAllApps: {
                guard let target = Self.allAppsTarget else { return nil }
                return AXIsProcessTrustedWithOptions([target.key: target.value] as CFDictionary)
            }
        )
    }

    /// `isTrustedForAllApps` returns nil on systems that can't limit access to chosen apps.
    static func resolve(isTrusted: Bool, isTrustedForAllApps: () -> Bool?) -> Self {
        guard isTrusted else { return .none }
        return isTrustedForAllApps() ?? true ? .allApps : .chosenApps
    }

    /// Asks macOS for access to every app. From macOS 27.3 this is what lists the app under
    /// "Recently Requested" in the menu of the + button, so people don't have to look for it.
    static func requestAllApps() {
        guard let target = self.allAppsTarget else { return }
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true, target.key: target.value] as CFDictionary)
    }

    /// The option of macOS 27.3 that asks about all apps. Looked up at run time: the SDK this app is
    /// built with doesn't declare it, and older systems don't have it.
    private static let allAppsTarget: (key: String, value: String)? = {
        guard let key = Self.stringConstant("kAXTrustedCheckOptionTargetBundleIdentifier"),
              let value = Self.stringConstant("kAXTrustedCheckTargetAllApplications")
        else { return nil }
        return (key, value)
    }()

    private static func stringConstant(_ name: String) -> String? {
        let anyLoadedImage = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let symbol = dlsym(anyLoadedImage, name) else { return nil }
        return symbol.assumingMemoryBound(to: Unmanaged<CFString>?.self).pointee?.takeUnretainedValue() as String?
    }
}

/// The list in System Settings > Privacy & Security that grants `AccessibilityAccess`.
nonisolated enum AccessibilitySettingsPane: Equatable, Sendable {
    /// Up to macOS 26.
    case accessibility
    /// macOS 27.0 to 27.2.
    case deviceControl
    /// macOS 27.3 and later. "Accessibility" still exists there, but only for assistive apps.
    case protectionOverride

    static let current = Self(version: ProcessInfo.processInfo.operatingSystemVersion)

    /// Opens the right list on every version.
    static let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")

    init(version: OperatingSystemVersion) {
        switch (version.majorVersion, version.minorVersion) {
        case (...26, _): self = .accessibility
        case (27, ..<3): self = .deviceControl
        default: self = .protectionOverride
        }
    }

    var name: String {
        switch self {
        case .accessibility: "Accessibility"
        case .deviceControl: "Device Control and Data Access"
        case .protectionOverride: "System & App Protection Override"
        }
    }

    /// macOS 27.3 ignores apps dropped on the list; they are added with its + button.
    var acceptsDraggedApps: Bool {
        self != .protectionOverride
    }

    /// What to do in the list, in Markdown. An app that was limited to chosen apps is added again
    /// the same way: its entry has no switch for all apps.
    func steps(appName: String) -> [String] {
        switch self {
        case .protectionOverride:
            [
                "Click **+** and pick **\(appName)**, or **Choose App…** if it isn't listed",
                "Click **Override System Protections**, so dictation works in every app",
                "Click **OK** on each item, then **Allow System & App Protection Override**",
            ]
        case .accessibility, .deviceControl:
            [
                "Click **+** below the list and select **\(appName)**",
                "Click **Open**, then turn **\(appName)** on in the list",
            ]
        }
    }
}
