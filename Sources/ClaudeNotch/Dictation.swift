import AppKit
import Combine

/// Tap to talk through Wispr Flow: it listens, then pastes into the island's box, and we send that.
/// The `wispr-flow://` links are registered by Wispr Flow but not officially documented.
@MainActor
final class Dictation {
    private enum State { case idle, listening, waiting }

    private let agent: Agent
    private let focusInput: () -> Void
    private var state = State.idle
    private var task: Task<Void, Never>?
    /// What was in the box before talking; only a change from this counts as dictated text.
    private var before = ""
    /// Set when the user closed while we were talking: swallow the paste, then do this.
    private var afterDiscard: (() -> Void)?
    var isBusy: Bool { state != .idle }
    private var bag = Set<AnyCancellable>()

    private static let startURL = URL(string: "wispr-flow://start-hands-free")!
    private static let stopURL = URL(string: "wispr-flow://stop-hands-free")!

    init(agent: Agent, focusInput: @escaping () -> Void) {
        self.agent = agent
        self.focusInput = focusInput
        // Turning the agent off also turns the microphone off.
        agent.$isActive.removeDuplicates().filter { !$0 }.sink { [weak self] _ in self?.cancel() }.store(in: &bag)
    }

    func toggle() {
        switch state {
        case .idle: start()
        case .listening: stop()
        case .waiting: break
        }
    }

    /// Return while talking: the same as tapping the shortcut again.
    func sendNow() {
        if state == .listening { stop() }
    }

    /// Closing while talking. Flow still pastes what it heard, so keep the keyboard until it has,
    /// throw the text away, and only then close. Otherwise it lands in whatever the user was in.
    func discard(then close: @escaping () -> Void) {
        guard state != .idle else { return close() }
        afterDiscard = close
        if state == .listening { stop() }
        agent.voiceNote = "Discarding…"
    }

    func cancel() {
        task?.cancel()
        if state != .idle { open(Self.stopURL) }
        state = .idle
        afterDiscard = nil
        agent.voiceNote = nil
    }

    private func start() {
        agent.activate()
        focusInput()
        guard NSWorkspace.shared.urlForApplication(toOpen: Self.startURL) != nil else {
            agent.voiceNote = "Wispr Flow isn't installed. Type instead."
            return
        }
        state = .listening
        before = agent.draft
        agent.voiceNote = "Listening…"
        task = Task {
            // Let the box take the keyboard before Flow looks for it.
            try? await Task.sleep(nanoseconds: 350_000_000)
            if !Task.isCancelled { open(Self.startURL) }
        }
    }

    private func stop() {
        task?.cancel()
        state = .waiting
        focusInput() // Flow pastes into whatever has the keyboard
        task = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            open(Self.stopURL)
            var last = before
            var changed = Date()
            let deadline = Date().addingTimeInterval(20) // long dictations take a while to transcribe
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
                let now = agent.draft
                if now != last { last = now; changed = Date() }
                let arrived = now != before && !now.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if arrived, Date().timeIntervalSince(changed) >= 1 { return finish(sending: now) }
                if !arrived, Date() > deadline { return finish(sending: nil) }
            }
        }
    }

    private func finish(sending text: String?) {
        state = .idle
        Focus.shared.giveBack()
        if let close = afterDiscard {
            afterDiscard = nil
            agent.draft = before
            agent.voiceNote = nil
            close()
        } else if let text {
            agent.draft = ""
            agent.voiceNote = nil
            agent.send(text)
        } else {
            agent.voiceNote = "Didn't hear anything. Nothing sent."
        }
    }

    private func open(_ url: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false // Flow stays in the background so the box keeps the keyboard
        NSWorkspace.shared.open(url, configuration: config, completionHandler: nil)
    }
}
