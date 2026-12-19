import AppKit
import ServiceManagement
import SwiftUI
import ClaudeNotchCore

/// Launch at login via the system login-item API (shows up in System Settings > General > Login Items).
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    static var status: String {
        switch SMAppService.mainApp.status {
        case .enabled: return "enabled"
        case .notRegistered: return "not registered"
        case .requiresApproval: return "requires approval in System Settings > General > Login Items"
        case .notFound: return "not found (run it from an installed .app)"
        @unknown default: return "unknown"
        }
    }
    @discardableResult static func set(_ on: Bool) -> Bool {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }; return true }
        catch { NSLog("ClaudeNotch login item: \(error)"); return false }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let agent = Agent()
    lazy var island = IslandController(agent: agent)
    lazy var chat = ChatWindowController(agent: agent)
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        island.openChat = { [weak self] in self?.chat.show() }
        _ = island
        agent.onNeedsPermission = { [weak self] in
            self?.chat.show()
            let perm = PermissionModel.shared
            if !perm.screen { perm.grant(.screenRecording) }
            else if !perm.accessibility { perm.grant(.accessibility) }
        }

        let okS = HotKey.register(keyCode: HotKey.keyS, modifiers: HotKey.controlOption, id: 1) { [weak self] in self?.island.toggleInput() }
        HotKey.register(keyCode: HotKey.keyC, modifiers: HotKey.controlOption, id: 2) { [weak self] in self?.chat.show() }
        if !okS { NSLog("ClaudeNotch: Ctrl+Option+S is taken by another app (Hammerspoon?)") }

        setupStatusItem()
        setupEditMenu()

        // First run: ask macOS for the permissions ourselves (so this app is the one listed) and show the checklist.
        let perm = PermissionModel.shared
        if !perm.allGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                if !CGPreflightScreenCaptureAccess() { _ = CGRequestScreenCaptureAccess() }
                self?.chat.show()
            }
        }
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(handleURL(_:reply:)),
                                                      forEventClass: AEEventClass(kInternetEventClass), andEventID: AEEventID(kAEGetURL))
    }

    func applicationWillTerminate(_ notification: Notification) { agent.terminateForQuit() }

    /// A menu-bar-only app has no Edit menu, so macOS never routes Cmd+V / Cmd+C / Cmd+A / Cmd+Z to its text
    /// boxes. Wispr Flow and other dictation tools insert text by pasting, so without this nothing arrives.
    private func setupEditMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "Quit Claude Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let editItem = NSMenuItem(); main.addItem(editItem)
        let edit = NSMenu(title: "Edit"); editItem.submenu = edit
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        NSApp.mainMenu = main
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "Claude")
        let menu = NSMenu()
        menu.addItem(withTitle: "Ask Claude…  (⌃⌥S)", action: #selector(askAction), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Chat  (⌃⌥C)", action: #selector(chatAction), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Permissions…", action: #selector(permAction), keyEquivalent: "").target = self
        menu.addItem(withTitle: "New Conversation", action: #selector(newAction), keyEquivalent: "").target = self
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(loginAction(_:)), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Claude Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    @objc private func askAction() { island.toggleInput() }
    @objc private func chatAction() { chat.show() }
    @objc private func loginAction(_ item: NSMenuItem) {
        LoginItem.set(!LoginItem.isEnabled)
        item.state = LoginItem.isEnabled ? .on : .off
    }
    @objc private func permAction() { PermissionModel.shared.forceShow = true; chat.show() }
    @objc private func newAction() { agent.newConversation() }

    /// claudenotch://ask?text=...  and claudenotch://chat
    @objc func handleURL(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let s = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: s) else { return }
        switch url.host {
        case "chat": chat.show()
        case "ask":
            let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            if let text = q?.first(where: { $0.name == "text" })?.value, !text.isEmpty {
                agent.send(text, continuing: q?.first(where: { $0.name == "continue" })?.value == "1")
            } else { island.toggleInput() }
        default: break
        }
    }
}

// MARK: Snapshot mode: render a state to a PNG without a display (for verification).
@MainActor
func snapshot(mode: String, path: String) {
    _ = NSApplication.shared
    let agent = Agent(storeURL: nil)
    let msgs = [ChatMessage(role: .user, text: "Sign me in to my school email"),
                ChatMessage(role: .assistant, text: "Which Google account should I use: personal or school?", outcome: .needsInput)]
    let doneMsgs = [ChatMessage(role: .user, text: "Open Chrome"), ChatMessage(role: .assistant, text: "Chrome is open on your main display.", outcome: .done)]
    let island: IslandMode
    switch mode {
    case "input": agent.seedForSnapshot(messages: [], phase: .idle, steps: [], island: .input); island = .input
    case "running": agent.seedForSnapshot(messages: [msgs[0]], phase: .running, steps: ["Opening Chrome", "Looking at the screen"], island: .running); island = .running
    case "attention": agent.seedForSnapshot(messages: msgs, phase: .attention(.needsInput), steps: [], island: .attention); island = .attention
    case "done": agent.seedForSnapshot(messages: doneMsgs, phase: .done, steps: [], island: .done); island = .done
    case "chat":
        agent.seedForSnapshot(messages: msgs, phase: .attention(.needsInput), steps: [], island: .hidden)
        let r = ImageRenderer(content: ChatView(agent: agent).frame(width: 520, height: 680))
        r.scale = 2
        if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: path)) }
        return
    default: island = .hidden
    }
    let size = IslandMetrics.size(for: island, inset: 32, notchW: 190)
    let view = ZStack(alignment: .top) {
        LinearGradient(colors: [Color(red: 0.25, green: 0.3, blue: 0.5), Color(red: 0.5, green: 0.35, blue: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
        IslandView(agent: agent, actions: IslandActions(), initialShown: island, inset: 32, notchW: 190)
    }.frame(width: size.width + 80, height: size.height + 50)
    let r = ImageRenderer(content: view)
    r.scale = 2
    if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: path)) }
}

let args = CommandLine.arguments
if args.count >= 2, args[1] == "--permissions" {
    // ClaudeNotch --permissions [outfile]: report what macOS says about THIS app's permissions.
    // Run it as `open -n ~/Applications/ClaudeNotch.app --args --permissions /tmp/out.json` so the answer is for the app
    // itself and not for the terminal you typed it in.
    let json = "{\"screenRecording\": \(CGPreflightScreenCaptureAccess()), \"accessibility\": \(AXIsProcessTrusted())}\n"
    if args.count >= 3 { try? json.write(toFile: args[2], atomically: true, encoding: .utf8) } else { print(json, terminator: "") }
} else if args.count >= 2, args[1] == "--login" {
    // ClaudeNotch --login on|off|status
    if args.count >= 3, args[2] == "on" || args[2] == "off" { LoginItem.set(args[2] == "on") }
    print("launch at login: \(LoginItem.status)")
} else if args.count >= 4, args[1] == "--snapshot" {
    MainActor.assumeIsolated { snapshot(mode: args[2], path: args[3]) }
} else {
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
