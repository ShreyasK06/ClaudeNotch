import AppKit
import ApplicationServices
import CoreGraphics
import SwiftUI

enum PermissionKind: String { case screenRecording, accessibility }

/// Live state of the two macOS permissions Claude needs through DeskDive.
/// DeskDive runs as a child of this app, so macOS attributes its screen capture and input to *this* app:
/// granting here is what makes it work. The app asks for them itself so it shows up in System Settings.
@MainActor
final class PermissionModel: ObservableObject {
    static let shared = PermissionModel()

    @Published private(set) var screen = CGPreflightScreenCaptureAccess()
    @Published private(set) var accessibility = AXIsProcessTrusted()
    /// Show the card even when everything is granted (menu item "Permissions…").
    @Published var forceShow = false
    /// macOS says both are granted but a real capture still failed: a stale entry that needs repair.
    @Published var captureFailed = false

    var allGranted: Bool { screen && accessibility }
    var needsAttention: Bool { !allGranted || forceShow || captureFailed }
    /// Called once when both permissions flip from missing to granted (lets a waiting task start by itself).
    var onAllGranted: (() -> Void)?
    private var wasAll = false

    private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        let s = CGPreflightScreenCaptureAccess(), a = AXIsProcessTrusted()
        if s != screen { screen = s }
        if a != accessibility { accessibility = a }
        if allGranted && !wasAll { onAllGranted?() }
        wasAll = allGranted
    }

    /// One-click repair for a stale grant: forget this app's entries, then restart and ask again.
    func repair() {
        for service in ["ScreenCapture", "Accessibility"] {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", service, Bundle.main.bundleIdentifier ?? ""]
            try? p.run(); p.waitUntilExit()
        }
        captureFailed = false
        relaunch()
    }

    func granted(_ kind: PermissionKind) -> Bool { kind == .screenRecording ? screen : accessibility }

    /// Ask macOS (which lists this app in the right pane) and open that pane.
    func grant(_ kind: PermissionKind) {
        switch kind {
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
        case .accessibility:
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Self.openSettings(kind) }
    }

    static func openSettings(_ kind: PermissionKind) {
        let pane = kind == .screenRecording ? "Privacy_ScreenCapture" : "Privacy_Accessibility"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Quit and reopen this app (macOS sometimes only applies a new Screen Recording grant to a fresh process).
    func relaunch() {
        let path = Bundle.main.bundlePath
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "sleep 0.6; /usr/bin/open \"$1\"", "sh", path]
        try? p.run()
        NSApp.terminate(nil)
    }
}

struct PermissionsCard: View {
    @ObservedObject var perm: PermissionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: perm.allGranted ? "checkmark.shield.fill" : "lock.shield.fill")
                    .foregroundStyle(perm.allGranted ? .green : Color(red: 1, green: 0.72, blue: 0.3))
                Text(perm.captureFailed ? "Screen capture is blocked" : (perm.allGranted ? "You're all set" : "Two quick permissions to set up"))
                    .font(.system(size: 13.5, weight: .semibold))
                Spacer()
                if perm.allGranted {
                    Button("Done") { perm.forceShow = false }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            if perm.captureFailed {
                Text("macOS lists the permission as on, but capturing the screen still failed. That means the entry is stale. Repair forgets it, restarts the app and asks again, once.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                Button { perm.repair() } label: {
                    Text("Repair permissions").font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(Color(red: 1, green: 0.55, blue: 0.3), in: Capsule()).foregroundStyle(.white)
                }.buttonStyle(.plain)
            }
            if !perm.allGranted {
                Text("Claude controls your Mac through this app, so macOS needs your OK once. You only do this one time.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            row(.screenRecording, "Screen Recording", "lets Claude see your screen", "rectangle.dashed.badge.record")
            row(.accessibility, "Accessibility", "lets Claude click and type for you", "cursorarrow.click.2")
            if !perm.allGranted && !perm.captureFailed {
                HStack(spacing: 6) {
                    Text("Turned it on but it still says not granted?")
                    Button("Restart Claude Notch") { perm.relaunch() }.buttonStyle(.plain).foregroundStyle(Color(red: 0.5, green: 0.7, blue: 1))
                }.font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(perm.allGranted ? Color.green.opacity(0.4) : Color(red: 1, green: 0.72, blue: 0.3).opacity(0.5)))
    }

    private func row(_ kind: PermissionKind, _ title: String, _ sub: String, _ icon: String) -> some View {
        let ok = perm.granted(kind)
        return HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 22).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .medium))
                Text(sub).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            if ok {
                Label("Granted", systemImage: "checkmark.circle.fill").font(.system(size: 11.5, weight: .medium)).foregroundStyle(.green)
            } else {
                Button { perm.grant(kind) } label: {
                    Text("Allow…").font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.blue.opacity(0.85), in: Capsule()).foregroundStyle(.white)
                }.buttonStyle(.plain)
            }
        }
    }
}
