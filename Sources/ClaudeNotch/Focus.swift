import AppKit

/// Remembers the app the user was in, so the keyboard can be handed back to it.
@MainActor
final class Focus {
    static let shared = Focus()
    private var previous: NSRunningApplication?

    func start() {
        remember(NSWorkspace.shared.frontmostApplication)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { Focus.shared.remember(app) }
        }
    }

    private func remember(_ app: NSRunningApplication?) {
        if let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous = app }
    }

    func giveBack() {
        if NSApp.isActive {
            if let previous, !previous.isTerminated {
                NSApp.yieldActivation(to: previous)
                previous.activate()
            } else {
                NSApp.hide(nil)
            }
        }
        // The island can hold the keyboard without us being the active app; reordering it lets go.
        for window in NSApp.windows where window is IslandPanel && window.isKeyWindow {
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
    }
}

/// The hold file exists exactly while one of our windows has the keyboard. A PreToolUse hook makes
/// DeskDive wait while it does, so the agent's typing does not cross with the user's.
@MainActor
enum Hold {
    nonisolated static var url: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("ClaudeNotch/hold")
    }

    static func start() {
        set(false) // left over from a crash
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { update() }
                // Again once AppKit has settled which window is key.
                DispatchQueue.main.async { MainActor.assumeIsolated { update() } }
            }
        }
    }

    private static func update() { set(NSApp.windows.contains { $0.isKeyWindow }) }

    static func set(_ held: Bool) {
        guard let url else { return }
        if held {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: url.path, contents: nil)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
