import AppKit
import Combine
import SwiftUI
import ClaudeNotchCore

struct IslandActions {
    var send: (String, Bool) -> Void = { _, _ in }
    var stop: () -> Void = {}
    var dismiss: () -> Void = {}
    var openChat: () -> Void = {}
    var hover: (Bool) -> Void = { _ in }
}

private let springy = Animation.spring(response: 0.5, dampingFraction: 0.78)

enum IslandMetrics {
    /// How far the top corners flare outward, like the real notch meeting the screen edge.
    static let flare: CGFloat = 9

    static var notchWidth: CGFloat {
        guard let s = NSScreen.main, s.safeAreaInsets.top > 0,
              let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea else { return 0 }
        return s.frame.width - l.width - r.width
    }
    static var notchInset: CGFloat {
        (NSScreen.main ?? NSScreen.screens.first)?.safeAreaInsets.top ?? 0
    }
    /// Height of the row that sits level with the notch.
    static func rowHeight(inset: CGFloat) -> CGFloat { inset > 0 ? inset : 30 }

    /// Body size of the island for a mode (without the flare).
    static func size(for mode: IslandMode, inset: CGFloat, notchW: CGFloat) -> CGSize {
        let row = rowHeight(inset: inset)
        let gap = max(notchW, 150)
        switch mode {
        case .hidden: return CGSize(width: max(notchW, 150), height: row)
        case .input: return CGSize(width: max(gap + 150, 340), height: row + 46)
        case .running: return CGSize(width: gap + 150, height: row + 28)
        case .attention: return CGSize(width: max(gap + 190, 400), height: row + 118)
        case .done: return CGSize(width: max(gap + 150, 340), height: row + 46)
        }
    }
}

/// The notch silhouette: flat top that flares outward into the screen edge, rounded bottom.
struct NotchShape: Shape {
    var flare: CGFloat
    var bottom: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, bottom) }
        set { flare = newValue.first; bottom = newValue.second }
    }
    func path(in r: CGRect) -> Path {
        var p = Path()
        let f = flare, b = min(bottom, r.height - f)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + f, y: r.minY + f), control: CGPoint(x: r.minX + f, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + f, y: r.maxY - b))
        p.addQuadCurve(to: CGPoint(x: r.minX + f + b, y: r.maxY), control: CGPoint(x: r.minX + f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f - b, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - f, y: r.maxY - b), control: CGPoint(x: r.maxX - f, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - f, y: r.minY + f))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.maxX - f, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct IslandView: View {
    @ObservedObject var agent: Agent
    var actions: IslandActions
    var inset: CGFloat
    var notchW: CGFloat
    /// What is on screen right now. Lags `agent.island` by a beat so the spring plays after the window is up.
    @State private var shown: IslandMode
    @State private var draft = ""
    @FocusState private var focused: Bool

    init(agent: Agent, actions: IslandActions, initialShown: IslandMode = .hidden,
         inset: CGFloat = IslandMetrics.notchInset, notchW: CGFloat = IslandMetrics.notchWidth) {
        self.agent = agent
        self.actions = actions
        self.inset = inset
        self.notchW = notchW
        _shown = State(initialValue: initialShown)
    }

    private var flare: CGFloat { IslandMetrics.flare }
    private var row: CGFloat { IslandMetrics.rowHeight(inset: inset) }
    private var gap: CGFloat { max(notchW, 150) }
    private var body_: CGSize { IslandMetrics.size(for: shown, inset: inset, notchW: notchW) }
    private var bottomRadius: CGFloat { shown == .hidden ? 8 : (shown == .attention ? 24 : 18) }

    var body: some View {
        ZStack(alignment: .top) {
            GlowShape(mode: shown, flare: flare, bottom: bottomRadius)
                .frame(width: body_.width + 2 * flare, height: body_.height)
            content
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .frame(width: body_.width, height: body_.height, alignment: .top)
                .clipShape(Rectangle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onHover { actions.hover($0) }
        .onChange(of: agent.island) { _, new in
            // The window is ordered front first; start the morph on the next beat.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                withAnimation(springy) { shown = new }
                if new == .input || new == .attention {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { focused = true }
                }
            }
        }
        .onAppear { if agent.island != shown { withAnimation(springy) { shown = agent.island } } }
    }

    @ViewBuilder private var content: some View {
        switch shown {
        case .hidden: Color.clear
        case .input: inputBlock.transition(fade)
        case .running: runningBlock.transition(fade)
        case .attention: attentionBlock.transition(fade)
        case .done: doneBlock.transition(fade)
        }
    }

    private var fade: AnyTransition {
        .opacity.animation(.easeOut(duration: 0.2).delay(0.1)).combined(with: .scale(scale: 0.97, anchor: .top))
    }

    /// Left and right items level with the notch, with the notch itself in the middle.
    private func wings<L: View, R: View>(@ViewBuilder left: () -> L, @ViewBuilder right: () -> R) -> some View {
        HStack(spacing: 0) {
            left().frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: gap)
            right().frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: row)
    }

    // MARK: Modes

    private var inputBlock: some View {
        VStack(spacing: 0) {
            wings(left: { Image(systemName: "sparkles").font(.system(size: 12)).foregroundStyle(.white.opacity(0.75)) },
                  right: {
                if agent.canContinue {
                    Button { agent.continuing.toggle() } label: {
                        Text(agent.continuing ? "↩ Continuing" : "New task")
                            .font(.system(size: 10.5, weight: .medium))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.white.opacity(0.14), in: Capsule())
                    }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.85))
                }
            })
            TextField(agent.continuing ? "Reply to Claude…" : "Ask Claude to do something…", text: $draft)
                .textFieldStyle(.plain).font(.system(size: 13.5))
                .foregroundStyle(.white).focused($focused)
                .padding(.horizontal, 12).frame(height: 30)
                .background(.white.opacity(0.1), in: Capsule())
                .onSubmit(submit)
                .onExitCommand { actions.dismiss() }
        }
    }

    private var runningBlock: some View {
        VStack(spacing: 0) {
            wings(left: { BouncingDots(size: 5) },
                  right: { pillButton("Stop", color: Color(red: 1, green: 0.45, blue: 0.4), action: actions.stop) })
            Text(agent.steps.last ?? "Starting…")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
                .id(agent.steps.last ?? "start")
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
                .frame(maxWidth: .infinity)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: agent.steps.last)
        .contentShape(Rectangle())
        .onTapGesture { actions.openChat() }
    }

    private var attentionBlock: some View {
        let needs = agent.lastOutcome == .needsInput
        return VStack(alignment: .leading, spacing: 6) {
            wings(left: {
                HStack(spacing: 5) {
                    Image(systemName: needs ? "questionmark.bubble.fill" : "exclamationmark.triangle.fill")
                    Text(needs ? "Needs you" : "Not finished").font(.system(size: 11.5, weight: .semibold))
                }.foregroundStyle(Color(red: 1, green: 0.78, blue: 0.35))
            }, right: {
                HStack(spacing: 2) {
                    iconButton("bubble.left.and.bubble.right", action: actions.openChat)
                    iconButton("xmark", action: actions.dismiss)
                }
            })
            Text(agent.lastAnswer)
                .font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.92))
                .lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                TextField("Reply…", text: $draft).textFieldStyle(.plain).font(.system(size: 13))
                    .foregroundStyle(.white).focused($focused).onSubmit(submitReply)
                    .onExitCommand { actions.dismiss() }
                iconButton("arrow.up.circle.fill", size: 18, action: submitReply)
            }
            .padding(.leading, 12).padding(.trailing, 4).frame(height: 30)
            .background(.white.opacity(0.1), in: Capsule())
        }
    }

    private var doneBlock: some View {
        VStack(spacing: 0) {
            wings(left: { CheckBadge() },
                  right: {
                HStack(spacing: 2) {
                    iconButton("bubble.left.and.bubble.right", action: actions.openChat)
                    iconButton("xmark", action: actions.dismiss)
                }
            })
            Text(agent.lastAnswer).font(.system(size: 12)).foregroundStyle(.white.opacity(0.9))
                .lineLimit(2).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }

    // MARK: Pieces

    private func submit() { let t = draft; draft = ""; actions.send(t, agent.continuing) }
    private func submitReply() { let t = draft; draft = ""; actions.send(t, true) }

    private func pillButton(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(color.opacity(0.16), in: Capsule())
        }.buttonStyle(.plain)
    }

    private func iconButton(_ name: String, size: CGFloat = 12, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: size, weight: .semibold))
                .frame(width: size + 10, height: size + 10).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(.white.opacity(0.7))
    }
}

/// Pure black notch body. The edge glow is faint and fades out toward the top so the island still reads as part of the notch.
struct GlowShape: View {
    var mode: IslandMode
    var flare: CGFloat
    var bottom: CGFloat

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let shape = NotchShape(flare: flare, bottom: bottom)
            let fadeTop = LinearGradient(colors: [.clear, .black], startPoint: .init(x: 0.5, y: 0.15), endPoint: .init(x: 0.5, y: 0.7))
            ZStack {
                shape.fill(Color.black)
                switch mode {
                case .running:
                    let angle = Angle.degrees(t.truncatingRemainder(dividingBy: 3.5) / 3.5 * 360)
                    let g = AngularGradient(colors: [.cyan, .blue, .purple, .pink, .orange, .cyan], center: .center, angle: angle)
                    shape.stroke(g, lineWidth: 3).blur(radius: 5).opacity(0.5).mask(shape.fill(fadeTop))
                    shape.stroke(g, lineWidth: 1).opacity(0.85).mask(shape.fill(fadeTop))
                case .attention:
                    let pulse = 0.35 + 0.35 * (sin(t * 3) * 0.5 + 0.5)
                    let amber = Color(red: 1, green: 0.72, blue: 0.25)
                    shape.stroke(amber, lineWidth: 3).blur(radius: 5).opacity(pulse).mask(shape.fill(fadeTop))
                    shape.stroke(amber.opacity(0.8), lineWidth: 1).mask(shape.fill(fadeTop))
                case .done:
                    shape.stroke(Color.green.opacity(0.7), lineWidth: 1).mask(shape.fill(fadeTop))
                case .input, .hidden:
                    EmptyView()
                }
            }
            .shadow(color: .black.opacity(mode == .hidden ? 0 : 0.5), radius: 9, y: 4)
        }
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

struct CheckBadge: View {
    @State private var on = false
    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 15)).foregroundStyle(.green)
            .scaleEffect(on ? 1 : 0.2).opacity(on ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.15)) { on = true } }
    }
}

final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Owns the floating panel at the top-centre of the screen and keeps it sized to the island.
@MainActor
final class IslandController {
    private let agent: Agent
    private let panel: IslandPanel
    private var current: IslandMode = .hidden
    private var sizeWork: DispatchWorkItem?
    private var hideTimer: Timer?
    private var previousApp: NSRunningApplication?
    private var hovering = false
    private var bag = Set<AnyCancellable>()
    var openChat: () -> Void = {}

    init(agent: Agent) {
        self.agent = agent
        panel = IslandPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 40),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false

        let actions = IslandActions(
            send: { [weak self] text, cont in self?.agent.send(text, continuing: cont) },
            stop: { [weak self] in self?.agent.stop() },
            dismiss: { [weak self] in self?.agent.dismissIsland() },
            openChat: { [weak self] in self?.openChat() },
            hover: { [weak self] in self?.setHover($0) })
        let host = NSHostingView(rootView: IslandView(agent: agent, actions: actions))
        host.layer?.backgroundColor = .clear
        panel.contentView = host

        agent.$island.removeDuplicates().sink { [weak self] mode in
            // @Published fires before the value is set; hop so reads see the new value.
            DispatchQueue.main.async { self?.apply(mode) }
        }.store(in: &bag)
    }

    private func frame(for mode: IslandMode) -> NSRect {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let size = IslandMetrics.size(for: mode, inset: IslandMetrics.notchInset, notchW: IslandMetrics.notchWidth)
        // Slightly larger than the island so the glow and shadow are not clipped.
        let w = size.width + 2 * IslandMetrics.flare + 40, h = size.height + 30
        return NSRect(x: screen.frame.midX - w / 2, y: screen.frame.maxY - h, width: w, height: h)
    }

    private func apply(_ mode: IslandMode) {
        let previous = current
        current = mode
        sizeWork?.cancel()
        hideTimer?.invalidate()

        // Typing box: become the real frontmost app so dictation tools (Wispr Flow, macOS Dictation) and paste
        // go into it instead of the app behind. Remember who had focus and hand it back when the box goes away.
        if mode == .input, previous != .input {
            let front = NSWorkspace.shared.frontmostApplication
            if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
            NSApp.activate(ignoringOtherApps: true)
        } else if previous == .input, mode != .input {
            if NSApp.isActive { previousApp?.activate() }
            previousApp = nil
        }

        if mode == .hidden {
            // Let the island collapse into the notch, then take the window away.
            let work = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
            sizeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
            return
        }

        let target = frame(for: mode)
        let grows = target.width >= panel.frame.width && target.height >= panel.frame.height
        let reveal = { [weak self] in
            guard let self else { return }
            self.panel.setFrame(target, display: true)
            if !self.panel.isVisible { self.panel.orderFrontRegardless() }
            if mode == .input || mode == .attention { self.panel.makeKey() }
        }
        if grows || previous == .hidden || !panel.isVisible {
            reveal()
        } else {
            // Shrinking: wait for the content to finish morphing first.
            let work = DispatchWorkItem(block: reveal)
            sizeWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
        }
        if mode == .done { armAutoHide() }
    }

    private func armAutoHide() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.current == .done, !self.hovering else { return }
                self.agent.dismissIsland()
            }
        }
    }

    private func setHover(_ h: Bool) {
        hovering = h
        if !h, current == .done { armAutoHide() }
    }

    /// Hotkey: show the input, or hide it if it is already up.
    func toggleInput() {
        if agent.isRunning { agent.island = .running; return }
        if agent.island == .input { agent.dismissIsland() } else { agent.showInput() }
    }
}
