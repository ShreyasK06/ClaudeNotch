import AppKit
import SwiftUI
import ClaudeNotchCore

/// Translucent window material.
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .underWindowBackground
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material; v.blendingMode = .behindWindow; v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) { v.material = material }
}

private enum Theme {
    static let accent = LinearGradient(colors: [Color(red: 0.35, green: 0.55, blue: 1), Color(red: 0.55, green: 0.4, blue: 1)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
    static let amber = Color(red: 1, green: 0.72, blue: 0.3)
    static let surface = Color.white.opacity(0.06)
    static let stroke = Color.white.opacity(0.08)
}

struct ChatView: View {
    @ObservedObject var agent: Agent
    @ObservedObject private var perm = PermissionModel.shared
    @State private var draft = ""
    @FocusState private var focused: Bool

    private let suggestions = [
        ("note.text", "Open Notes and start a new note"),
        ("calendar", "Show me what's on my calendar today"),
        ("moon.fill", "Turn on Do Not Disturb"),
    ]

    var body: some View {
        ZStack {
            VisualEffect().ignoresSafeArea()
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if perm.needsAttention {
                    PermissionsCard(perm: perm).padding(.horizontal, 18).padding(.top, 12)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                messages
                composer
            }
        }
        .frame(minWidth: 440, minHeight: 520)
        .preferredColorScheme(.dark)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: perm.needsAttention)
        .onAppear { focused = true }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Theme.accent).frame(width: 24, height: 24)
                Image(systemName: "sparkles").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Claude").font(.system(size: 13.5, weight: .semibold))
                statusLabel
            }
            Spacer()
            Button { agent.newConversation() } label: {
                Label("New chat", systemImage: "square.and.pencil").font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Theme.surface, in: Capsule()).overlay(Capsule().stroke(Theme.stroke))
            }
            .buttonStyle(.plain).disabled(agent.isRunning).opacity(agent.isRunning ? 0.4 : 1)
        }
        .padding(.leading, 18).padding(.trailing, 16).padding(.top, 4).padding(.bottom, 12)
        .background(alignment: .bottom) { Divider().opacity(0.25) }
    }

    private var statusLabel: some View {
        HStack(spacing: 5) {
            Circle().fill(statusColor).frame(width: 6, height: 6)
            Text(statusText).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }
    private var statusText: String {
        switch agent.phase {
        case .idle: return agent.isActive ? "Ready" : "Off"
        case .running: return "Working…"
        case .done: return "Done"
        case .attention(let o): return o == .needsInput ? "Needs your input" : "Did not finish"
        }
    }
    private var statusColor: Color {
        switch agent.phase {
        case .idle: return .gray
        case .running: return Color(red: 0.4, green: 0.6, blue: 1)
        case .done: return .green
        case .attention: return Theme.amber
        }
    }

    // MARK: Messages

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if agent.messages.isEmpty { emptyState }
                    ForEach(agent.messages) { bubble($0).id($0.id) }
                    if agent.isRunning { liveActivity.id("live").transition(.opacity.combined(with: .move(edge: .bottom))) }
                }
                .padding(.horizontal, 18).padding(.vertical, 16)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: agent.messages.count)
            }
            .onChange(of: agent.messages.count) { _, _ in scroll(proxy) }
            .onChange(of: agent.steps) { _, _ in scroll(proxy) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if agent.isRunning { proxy.scrollTo("live", anchor: .bottom) }
            else if let last = agent.messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.accent).frame(width: 52, height: 52).shadow(color: .purple.opacity(0.4), radius: 14)
                Image(systemName: "sparkles").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
            }
            Text("What can I do on your Mac?").font(.system(size: 17, weight: .semibold))
            Text("I keep the thread, so you can follow up any time.").font(.system(size: 12.5)).foregroundStyle(.secondary)
            VStack(spacing: 8) {
                ForEach(suggestions, id: \.1) { icon, text in
                    Button { draft = text; focused = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: icon).frame(width: 18).foregroundStyle(.secondary)
                            Text(text).font(.system(size: 12.5))
                            Spacer()
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity).padding(.top, 50)
    }

    private func markdown(_ s: String) -> Text {
        let opts = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let a = try? AttributedString(markdown: s, options: opts) { return Text(a) }
        return Text(s)
    }

    private func time(_ d: Date?) -> some View {
        Group {
            if let d { Text(d.formatted(date: .omitted, time: .shortened)).font(.system(size: 10)).foregroundStyle(.tertiary) }
        }
    }

    @ViewBuilder private func bubble(_ m: ChatMessage) -> some View {
        switch m.role {
        case .user:
            VStack(alignment: .trailing, spacing: 3) {
                markdown(m.text).font(.system(size: 13.5)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .textSelection(.enabled)
                if agent.queued.contains(where: { $0.id == m.id }) {
                    Text("Queued").font(.system(size: 10)).foregroundStyle(.tertiary)
                } else {
                    time(m.date)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 50)
        case .assistant:
            let attention = m.outcome != nil && m.outcome != .done
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    Circle().fill(Theme.accent).frame(width: 24, height: 24)
                    Image(systemName: "sparkles").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 6) {
                    if let o = m.outcome { badge(o) }
                    markdown(m.text).font(.system(size: 13.5)).lineSpacing(2).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    time(m.date)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(attention ? Theme.amber.opacity(0.08) : Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(attention ? Theme.amber.opacity(0.45) : Theme.stroke))
            }
            .padding(.trailing, 30)
        case .note:
            Text(m.text).font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
        }
    }

    private func badge(_ o: Outcome) -> some View {
        let (icon, text, color): (String, String, Color) = {
            switch o {
            case .done: return ("checkmark.circle.fill", "Done", .green)
            case .needsInput: return ("questionmark.bubble.fill", "Needs your input", Theme.amber)
            case .incomplete: return ("exclamationmark.triangle.fill", "Did not finish", Theme.amber)
            }
        }()
        return Label(text, systemImage: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
    }

    private var liveActivity: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                BouncingDots(size: 5)
                Text("Working on it").font(.system(size: 12, weight: .semibold))
            }
            ForEach(Array(agent.steps.enumerated()), id: \.offset) { i, s in
                let last = i == agent.steps.count - 1
                HStack(spacing: 8) {
                    Image(systemName: last ? "circle.dotted" : "checkmark.circle.fill")
                        .font(.system(size: 11)).foregroundStyle(last ? Color.blue : Color.green.opacity(0.8))
                    Text(s).font(.system(size: 12)).foregroundStyle(last ? .primary : .secondary)
                }
                .opacity(last ? 1 : 0.7)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.stroke))
        .padding(.leading, 34)
    }

    // MARK: Composer

    private var composer: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField(agent.isRunning ? "Add to the task…" : (agent.canContinue ? "Follow up…" : "Ask Claude to do something…"), text: $draft, axis: .vertical)
                    .textFieldStyle(.plain).font(.system(size: 13.5)).lineLimit(1...6).focused($focused)
                    .onKeyPress(.return, phases: .down) { press in
                        if press.modifiers.contains(.shift) { return .ignored }
                        send(); return .handled
                    }
                    .padding(.vertical, 8).padding(.leading, 6)
                if agent.isRunning {
                    Button(action: agent.stop) {
                        Image(systemName: "stop.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 28, height: 28).background(Color(red: 1, green: 0.4, blue: 0.35), in: Circle())
                    }.buttonStyle(.plain)
                }
                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(canSend ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.white.opacity(0.15)), in: Circle())
                }.buttonStyle(.plain).disabled(!canSend)
            }
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(focused ? Color.white.opacity(0.22) : Theme.stroke))
            Text("↩ send  ·  ⇧↩ new line").font(.system(size: 10)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 8)
    }

    private var canSend: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func send() {
        guard canSend else { return }
        let t = draft; draft = ""
        // Hand the keyboard back: while this window has it the agent's screen actions wait.
        Focus.shared.giveBack()
        agent.send(t)
    }
}

@MainActor
final class ChatWindowController {
    private var window: NSWindow?
    private let agent: Agent
    init(agent: Agent) { self.agent = agent }

    /// `focus: false` shows the window without taking the keyboard from the user.
    func show(focus: Bool = true) {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 700),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Claude"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.isOpaque = false
            w.backgroundColor = .clear
            w.appearance = NSAppearance(named: .darkAqua)
            w.contentView = NSHostingView(rootView: ChatView(agent: agent))
            w.center()
            window = w
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                MainActor.assumeIsolated {
                    guard w.isKeyWindow else { return }
                    // Otherwise AppKit may pass the keyboard to the island and leave the agent held.
                    DispatchQueue.main.async { Focus.shared.giveBack() }
                }
            }
        }
        guard focus else { window?.orderFrontRegardless(); return }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
