//
//  DockPresence.swift
//  Fluid
//

import AppKit

/// Roger That lives in the menu bar. Its Dock icon (and Cmd+Tab entry) shows
/// only while one of its windows is open or minimized, and goes when the last
/// one closes. "Hide from Dock & App Switcher" keeps it out even then.
///
/// The icon comes back at once and goes `removalDelay` after the last window
/// closes, so a window being swapped for another (a reopen, a recreated main
/// window) does not flip the tile. A tile also stays at least
/// `minimumTileLifetime` once added: one added and removed again within a few
/// hundred ms can stay in the Dock for good (see `StatusMenuSpaceFallback`).
@MainActor
final class DockPresence {
    static let shared = DockPresence()
    static let removalDelay: TimeInterval = 0.3
    static let minimumTileLifetime: TimeInterval = 1.0

    /// Set while the status menu has taken the icon away to open over a
    /// full-screen app (`StatusMenuSpaceFallback`). Clearing it re-applies.
    var isSuspended = false {
        didSet {
            guard oldValue != self.isSuspended else { return }
            if self.isSuspended {
                self.cancelRemoval()
            } else {
                self.apply()
            }
        }
    }

    private var observers: [NSObjectProtocol] = []
    private var refreshScheduled = false
    private var removalWorkItem: DispatchWorkItem?
    /// The bundle launches with a tile (LSUIElement is false).
    private var lastSeenPolicy: NSApplication.ActivationPolicy = .regular
    private var tileAddedAt = Date()

    private init() {}

    /// A window that keeps the Dock icon: a normal titled window (the main
    /// window), not a panel, overlay or menu. One shown at alpha 0 (booted
    /// hidden at login) does not count.
    static func keepsDockIcon(_ window: NSWindow) -> Bool {
        guard self.isCandidate(window) else { return false }
        return window.isMiniaturized || (window.isVisible && window.alphaValue > 0.01)
    }

    private static func isCandidate(_ window: NSWindow) -> Bool {
        !(window is NSPanel) && window.level == .normal && window.styleMask.contains(.titled)
    }

    var desiredPolicy: NSApplication.ActivationPolicy {
        if SettingsStore.shared.hideFromDockAndAppSwitcher { return .accessory }
        return NSApp.windows.contains(where: Self.keepsDockIcon) ? .regular : .accessory
    }

    func start() {
        guard self.observers.isEmpty else { return }
        self.notePolicy()
        let center = NotificationCenter.default
        let windowEvents: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.willCloseNotification,
            NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification,
            NSWindow.didChangeOcclusionStateNotification,
        ]
        for name in windowEvents {
            self.observers.append(center.addObserver(forName: name, object: nil, queue: .main) { notification in
                guard let window = notification.object as? NSWindow else { return }
                MainActor.assumeIsolated {
                    guard Self.isCandidate(window) else { return }
                    DockPresence.shared.refresh()
                }
            })
        }
        self.refresh()
    }

    /// Call before activating the app to show a window: the icon (and the
    /// app's menus) must be in place before the activation, or the menu bar
    /// can stay on the previous app's menus.
    func windowWillOpen() {
        guard !self.isSuspended else { return }
        guard !SettingsStore.shared.hideFromDockAndAppSwitcher else {
            self.refresh()
            return
        }
        self.cancelRemoval()
        if NSApp.activationPolicy() != .regular {
            self.setPolicy(.regular)
            DebugLogger.shared.debug("Dock icon shown for a window", source: "DockPresence")
        }
    }

    /// Re-checks on the next run-loop turn: a closing window is still visible
    /// while its `willClose` notification is delivered.
    func refresh() {
        guard !self.refreshScheduled else { return }
        self.refreshScheduled = true
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                DockPresence.shared.refreshScheduled = false
                DockPresence.shared.apply()
            }
        }
    }

    private func apply() {
        guard !self.isSuspended else { return }
        if self.desiredPolicy == .regular {
            self.cancelRemoval()
            if NSApp.activationPolicy() != .regular {
                self.setPolicy(.regular)
                DebugLogger.shared.debug("Dock icon shown for an open window", source: "DockPresence")
            }
        } else if NSApp.activationPolicy() != .accessory {
            self.scheduleRemoval()
        }
    }

    private func setPolicy(_ policy: NSApplication.ActivationPolicy) {
        NSApp.setActivationPolicy(policy)
        self.notePolicy()
    }

    /// Notes when a tile was added, including by LaunchServices, which puts
    /// the bundle's regular policy back when it reopens the running app.
    private func notePolicy() {
        let current = NSApp.activationPolicy()
        if current == .regular, self.lastSeenPolicy != .regular {
            self.tileAddedAt = Date()
        }
        self.lastSeenPolicy = current
    }

    private func scheduleRemoval() {
        guard self.removalWorkItem == nil else { return }
        self.notePolicy()
        let tileAge = Date().timeIntervalSince(self.tileAddedAt)
        let delay = max(Self.removalDelay, Self.minimumTileLifetime - tileAge)
        let workItem = DispatchWorkItem {
            MainActor.assumeIsolated {
                let presence = DockPresence.shared
                presence.removalWorkItem = nil
                guard !presence.isSuspended,
                      presence.desiredPolicy == .accessory,
                      NSApp.activationPolicy() != .accessory
                else { return }
                presence.setPolicy(.accessory)
                DebugLogger.shared.debug("Dock icon removed: no window open", source: "DockPresence")
            }
        }
        self.removalWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func cancelRemoval() {
        self.removalWorkItem?.cancel()
        self.removalWorkItem = nil
    }
}
