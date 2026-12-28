import AppKit
import Combine
import SwiftUI
import ClaudeNotchCore

struct IslandActions {
    var send: (String) -> Void = { _ in }
    var stop: () -> Void = {}
    var close: () -> Void = {}
    var openChat: () -> Void = {}
    /// Esc: hand the keyboard back to the app the user was in.
    var release: () -> Void = {}
    /// While dictating, Return means "stop and send". True if it was handled that way.
    var sendDictation: () -> Bool = { false }
}

private let springy = Animation.spring(response: 0.4, dampingFraction: 0.82)

/// The floating agent: a round icon with a text box under it. The window has one fixed size, with room for the
/// extras (status or answer) both below and above the box. Its empty areas are transparent and let clicks through.
enum IslandMetrics {
    static let width: CGFloat = 340
    static let icon: CGFloat = 56
    static let box: CGFloat = 38
    static let gap: CGFloat = 8
    /// Icon plus text box.
    static let core = icon + gap + box
    /// Room for extras on one side of the core.
    static let slot: CGFloat = 132
    static let margin: CGFloat = 20
    static let window = CGSize(width: width + 2 * margin, height: core + 2 * slot)

    /// Keeps the icon and box on screen. `anchor` is the middle of the icon's top edge, y upwards.
    static func clamp(_ anchor: CGPoint, to screen: CGRect) -> CGPoint {
        CGPoint(x: min(max(anchor.x, screen.minX + width / 2), screen.maxX - width / 2),
                y: min(max(anchor.y, screen.minY + core), screen.maxY))
    }
}

/// Where the extras go: above the icon when there is no room under the box.
final class IslandLayout: ObservableObject {
    @Published var extrasAbove = false
}

struct IslandView: View {
    @ObservedObject var agent: Agent
    @ObservedObject var layout: IslandLayout
    var actions: IslandActions
    var drag: IslandDrag
    /// What is on screen right now. Lags `agent.island` by a beat so the spring plays after the window is up.
    @State private var shown: IslandMode
    @State private var hovering: Bool
    @FocusState private var focused: Bool

    init(agent: Agent, actions: IslandActions, layout: IslandLayout = IslandLayout(), drag: IslandDrag = IslandDrag(),
         initialShown: IslandMode = .hidden, showControls: Bool = false) {
        self.agent = agent
        self.actions = actions
        self.layout = layout
        self.drag = drag
        _shown = State(initialValue: initialShown)
        _hovering = State(initialValue: showControls)
    }

    var body: some View {
        VStack(spacing: 0) {
            slot(above: true)
            if shown != .hidden {
                VStack(spacing: IslandMetrics.gap) {
                    iconRow
                    // One box for every mode, so typing is not interrupted when the mode changes.
                    inputRow
                }
                .frame(height: IslandMetrics.core)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                Color.clear.frame(height: IslandMetrics.core)
            }
            slot(above: false)
        }
        .frame(width: IslandMetrics.width)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: agent.island) { _, new in
            // The window is ordered front first; start the animation on the next beat.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { withAnimation(springy) { shown = new } }
        }
        .onChange(of: agent.focusRequest) { _, _ in
            // The box may not be on screen yet.
            DispatchQueue.main.asyncAfter(deadline: .now() + (shown == .hidden ? 0.2 : 0)) { focused = true }
        }
        .onAppear { if agent.island != shown { withAnimation(springy) { shown = agent.island } } }
    }

    // MARK: Icon

    private var listening: Bool { agent.voiceNote == "Listening\u{2026}" }

    private var iconRow: some View {
        ZStack {
            AgentIcon(mode: shown, listening: listening)
                .overlay(DragHandle(drag: drag))
                .help("Drag to move")
            HStack {
                if hovering { roundButton("bubble.left.and.bubble.right", action: actions.openChat) }
                Spacer()
                if hovering { roundButton("xmark", action: actions.close) }
            }
            .frame(width: IslandMetrics.icon + 68)
        }
        .frame(width: IslandMetrics.icon + 68, height: IslandMetrics.icon)
        .contentShape(Rectangle())
        .onHover { inside in withAnimation(.easeOut(duration: 0.15)) { hovering = inside } }
    }

    // MARK: Extras

    private func slot(above: Bool) -> some View {
        VStack(spacing: 0) {
            if layout.extrasAbove == above { extras.padding(above ? .bottom : .top, IslandMetrics.gap) }
        }
        .frame(width: IslandMetrics.width, height: IslandMetrics.slot, alignment: above ? .bottom : .top)
    }

    @ViewBuilder private var extras: some View {
        switch shown {
        case .hidden, .ready: EmptyView()
        case .running: runningStatus.transition(.opacity)
        case .attention: answerCard(attention: true).transition(.opacity)
        case .done: answerCard(attention: false).transition(.opacity)
        }
    }

    private var runningStatus: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.steps.last ?? "Starting\u{2026}")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
                Text((agent.queued.isEmpty ? "\u{203A} " : "Queued: ") + agent.lastRequest)
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { actions.openChat() }
            Button(action: actions.stop) {
                Text("Stop").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(red: 1, green: 0.45, blue: 0.4))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Color(red: 1, green: 0.45, blue: 0.4).opacity(0.16), in: Capsule())
            }.buttonStyle(.plain)
        }
        .card()
    }

    private func answerCard(attention: Bool) -> some View {
        let needs = agent.lastOutcome == .needsInput
        let amber = Color(red: 1, green: 0.78, blue: 0.35)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: !attention ? "checkmark.circle.fill" : needs ? "questionmark.bubble.fill" : "exclamationmark.triangle.fill")
                Text(!attention ? "Done" : needs ? "Needs you" : "Not finished")
            }
            .font(.system(size: 11, weight: .semibold)).foregroundStyle(attention ? amber : .green)
            Text(agent.lastAnswer)
                .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.92))
                .lineLimit(4).frame(maxWidth: .infinity, alignment: .leading)
        }
        .card()
        .contentShape(Rectangle())
        .onTapGesture { actions.openChat() }
    }

    // MARK: Input

    private var placeholder: String {
        if let note = agent.voiceNote { return note }
        switch shown {
        case .running: return "Add to the task\u{2026}"
        case .attention: return "Reply\u{2026}"
        default: return agent.canContinue ? "Ask a follow-up\u{2026}" : "Ask Claude to do something\u{2026}"
        }
    }

    private var inputRow: some View {
        HStack(spacing: 6) {
            TextField(placeholder, text: $agent.draft)
                .textFieldStyle(.plain).font(.system(size: 13))
                .foregroundStyle(.white).focused($focused)
                .onSubmit(submit)
                .onExitCommand(perform: release)
            Button(action: submit) {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 20, weight: .semibold))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
        }
        .padding(.leading, 14).padding(.trailing, 5).frame(height: IslandMetrics.box)
        .background(Color(white: 0.08).opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(.white.opacity(focused ? 0.28 : 0.12)))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }

    // MARK: Pieces

    private func submit() {
        if actions.sendDictation() { return }
        let t = agent.draft
        guard !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        agent.draft = ""
        focused = false
        actions.send(t)
    }

    private func release() { focused = false; actions.release() }

    private func roundButton(_ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.85))
                .frame(width: 26, height: 26)
                .background(Color(white: 0.08).opacity(0.96), in: Circle())
                .overlay(Circle().stroke(.white.opacity(0.14)))
                .contentShape(Circle())
        }.buttonStyle(.plain)
    }
}

private extension View {
    func card() -> some View {
        padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color(white: 0.08).opacity(0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

/// The round icon: a lit orb with a star. Its colours, glow and motion say what the agent is doing.
struct AgentIcon: View {
    var mode: IslandMode
    var listening: Bool

    private var working: Bool { mode == .running && !listening }

    /// Light, middle and deep shade of the orb for the current state.
    private var palette: [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        if listening { return [c(255, 150, 170), c(236, 64, 122), c(112, 20, 86)] }
        switch mode {
        case .attention: return [c(255, 214, 130), c(240, 140, 40), c(128, 58, 14)]
        case .done: return [c(150, 245, 205), c(24, 180, 140), c(8, 82, 92)]
        default: return [c(150, 190, 255), c(104, 86, 240), c(42, 22, 112)]
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !(listening || working || mode == .attention))) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let pulse = sin(t * 3.5) * 0.5 + 0.5
            let size = IslandMetrics.icon
            let colors = palette
            ZStack {
                // Glow around the orb.
                Circle().fill(colors[1]).blur(radius: 9)
                    .opacity(listening || mode == .attention ? 0.35 + 0.4 * pulse : 0.45)
                    .scaleEffect(listening ? 0.98 + 0.12 * pulse : 0.94)

                // The orb: lit from the upper left, deeper towards the lower edge.
                Circle().fill(RadialGradient(colors: colors, center: .init(x: 0.34, y: 0.26),
                                             startRadius: 1, endRadius: size * 0.86))
                // Colour moving inside it while it works.
                if working {
                    Circle().fill(AngularGradient(colors: [.cyan, .blue, .purple, .pink, .cyan], center: .center,
                                                  angle: .degrees(t.truncatingRemainder(dividingBy: 2.4) * 150)))
                        .blur(radius: 7).opacity(0.75).clipShape(Circle())
                }
                // Glassy highlight across the top.
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.64, height: size * 0.36)
                    .offset(y: -size * 0.27)
                // Rim.
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.08), .white.opacity(0.28)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)

                glyph(t: t)
                    .foregroundStyle(.white)
                    .shadow(color: colors[2].opacity(0.7), radius: 3, y: 1)
            }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.3), radius: 7, y: 4)
            .animation(.easeInOut(duration: 0.35), value: mode)
        }
    }

    @ViewBuilder private func glyph(t: Double) -> some View {
        let size = IslandMetrics.icon
        if listening {
            // Sound bars.
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { i in
                    let height = [0.16, 0.28, 0.42, 0.28, 0.16][i] * size
                    Capsule().frame(width: 3, height: height * (0.6 + 0.4 * abs(sin(t * 7 + Double(i) * 1.1))))
                }
            }
        } else {
            let turn = working ? t.truncatingRemainder(dividingBy: 4) * 90 : 0
            ZStack {
                Star().frame(width: size * 0.46, height: size * 0.46)
                    .rotationEffect(.degrees(turn))
                    .scaleEffect(working ? 0.9 + 0.1 * (sin(t * 4) * 0.5 + 0.5) : 1)
                Star().frame(width: size * 0.16, height: size * 0.16)
                    .offset(x: size * 0.2, y: -size * 0.19)
                    .opacity(working ? 0.4 + 0.6 * (sin(t * 5) * 0.5 + 0.5) : 0.9)
            }
        }
    }
}

/// A four-pointed star with curved sides.
struct Star: Shape {
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY)
        // How close the sides pass to the middle: smaller is sharper.
        let k = r.width * 0.07
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.maxY), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: r.minY), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }
}

struct BouncingDots: View {
    var size: CGFloat = 7
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: size * 0.7) {
                ForEach(0..<3, id: \.self) { i in
                    let w = max(0, sin(t * 6 - Double(i) * 0.7))
                    Circle().fill(.white).frame(width: size, height: size)
                        .offset(y: -size * 0.5 * w).opacity(0.5 + 0.5 * w)
                }
            }
        }
    }
}

/// What the icon does when the mouse drags or clicks it.
struct IslandDrag {
    var moved: (CGSize) -> Void = { _ in }
    var ended: () -> Void = {}
    var clicked: () -> Void = {}
}

/// Sits over the icon. Tracks the mouse in screen coordinates, which stay true while the window moves.
struct DragHandle: NSViewRepresentable {
    var drag: IslandDrag

    final class Handle: NSView {
        var drag = IslandDrag()
        private var last = CGPoint.zero
        private var travelled: CGFloat = 0
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { last = NSEvent.mouseLocation; travelled = 0 }
        override func mouseDragged(with event: NSEvent) {
            let now = NSEvent.mouseLocation
            let step = CGSize(width: now.x - last.x, height: now.y - last.y)
            last = now
            travelled += abs(step.width) + abs(step.height)
            drag.moved(step)
        }
        override func mouseUp(with event: NSEvent) { travelled > 4 ? drag.ended() : drag.clicked() }
    }

    func makeNSView(context: Context) -> Handle { let v = Handle(); v.drag = drag; return v }
    func updateNSView(_ v: Handle, context: Context) { v.drag = drag }
}

final class IslandPanel: NSPanel {
    var onClick: () -> Void = {}
    var onEscape: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    // The window is taller than what it shows, so its empty part may hang off the screen.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { onClick() }
        super.sendEvent(event)
    }
    override func cancelOperation(_ sender: Any?) { onEscape() }
}

/// Owns the floating panel, and remembers where the user dragged it.
@MainActor
final class IslandController {
    private let agent: Agent
    private let panel: IslandPanel
    private let layout = IslandLayout()
    private var hideWork: DispatchWorkItem?
    /// Middle of the icon's top edge, in screen coordinates.
    private var anchor = CGPoint.zero
    private static let anchorKey = "iconAnchor"
    private var bag = Set<AnyCancellable>()
    var openChat: () -> Void = {}
    var dictation: () -> Dictation? = { nil }

    init(agent: Agent) {
        self.agent = agent
        panel = IslandPanel(contentRect: CGRect(origin: .zero, size: IslandMetrics.window),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.canHide = false

        let actions = IslandActions(
            send: { [weak self] text in
                // Hand the keyboard back first: while we hold it the agent's screen actions wait.
                Self.giveBackAfterClick()
                self?.agent.send(text)
            },
            stop: { [weak self] in Self.giveBackAfterClick(); self?.agent.stop() },
            close: { [weak self] in self?.close() },
            openChat: { [weak self] in self?.openChat() },
            release: { Focus.shared.giveBack() },
            sendDictation: { [weak self] in
                guard let dictation = self?.dictation(), dictation.isBusy else { return false }
                dictation.sendNow()
                return true
            })
        // Clicking the island makes us the frontmost app, so paste and dictation reach the box.
        panel.onClick = { NSApp.activate(ignoringOtherApps: true) }
        panel.onEscape = { Focus.shared.giveBack() }
        var drag = IslandDrag()
        drag.moved = { [weak self] step in
            guard let self else { return }
            self.move(to: CGPoint(x: self.anchor.x + step.width, y: self.anchor.y + step.height))
        }
        drag.ended = { [weak self] in
            guard let self else { return }
            UserDefaults.standard.set(NSStringFromPoint(self.anchor), forKey: Self.anchorKey)
            Self.giveBackAfterClick() // moving it is not typing in it
        }
        drag.clicked = { [weak self] in self?.focusInput() }
        let host = NSHostingView(rootView: IslandView(agent: agent, actions: actions, layout: layout, drag: drag))
        host.layer?.backgroundColor = .clear
        panel.contentView = host

        agent.$island.removeDuplicates().sink { [weak self] mode in
            // @Published fires before the value is set; hop so reads see the new value.
            DispatchQueue.main.async { self?.apply(mode) }
        }.store(in: &bag)
    }

    /// The click that pressed a button also asked to activate us, which can land after we let go.
    private static func giveBackAfterClick() {
        Focus.shared.giveBack()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Focus.shared.giveBack() }
    }

    /// The screen the icon was left on, or the main one if that display is gone.
    private func screen(for point: CGPoint) -> CGRect {
        let screens = NSScreen.screens
        let hit = screens.first { $0.frame.contains(CGPoint(x: point.x, y: point.y - 1)) }
        return (hit ?? NSScreen.main ?? screens[0]).visibleFrame
    }

    /// Bottom centre until the user has moved it.
    private func savedAnchor() -> CGPoint {
        if let text = UserDefaults.standard.string(forKey: Self.anchorKey) { return NSPointFromString(text) }
        let visible = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        return CGPoint(x: visible.midX, y: visible.minY + IslandMetrics.core + 24)
    }

    private func move(to point: CGPoint) {
        let visible = screen(for: point)
        anchor = IslandMetrics.clamp(point, to: visible)
        layout.extrasAbove = anchor.y - IslandMetrics.core - visible.minY < IslandMetrics.slot
        let size = IslandMetrics.window
        panel.setFrame(CGRect(x: anchor.x - size.width / 2, y: anchor.y + IslandMetrics.slot - size.height,
                              width: size.width, height: size.height), display: true)
    }

    private func apply(_ mode: IslandMode) {
        hideWork?.cancel()
        if mode == .hidden {
            if panel.isKeyWindow { Focus.shared.giveBack() }
            // Let it shrink away, then take the window down.
            let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
            return
        }
        if !panel.isVisible {
            move(to: savedAnchor())
            panel.orderFrontRegardless()
        }
    }

    /// Put the keyboard in the island's box. Only for the shortcut and dictation, never because a task ended.
    func focusInput() {
        // After the pending `apply`, so the window is already up.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.agent.isActive else { return }
            // Become the real frontmost app so dictation tools and paste go into the box, not the app behind.
            NSApp.activate(ignoringOtherApps: true)
            self.panel.orderFrontRegardless()
            self.panel.makeKey()
            self.agent.focusRequest += 1
        }
    }

    private func close() {
        let off: () -> Void = { [weak self] in
            Self.giveBackAfterClick()
            self?.agent.deactivate()
        }
        if let dictation = dictation() { dictation.discard(then: off) } else { off() }
    }

    /// Hotkey: the agent on, or off.
    func toggle() {
        if agent.isActive {
            close()
        } else {
            agent.activate()
            focusInput()
        }
    }
}
