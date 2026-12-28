import AppKit
import Combine
import SwiftUI
import ClaudeNotchCore

struct ChatMessage: Identifiable, Codable, Equatable {
    enum Role: String, Codable { case user, assistant, note }
    var id = UUID()
    var role: Role
    var text: String
    var outcome: Outcome?
    var date: Date? = Date()
}

enum Phase: Equatable {
    case idle, running, attention(Outcome), done
}

/// What the island shows. Driven by the agent, rendered by IslandView.
enum IslandMode: Equatable {
    case hidden, ready, running, attention, done
}

/// The app can die without quitting (a crash, a force quit). The next launch stops the `claude` it left behind.
enum Orphan {
    private static var file: URL? { Hold.url?.deletingLastPathComponent().appendingPathComponent("claude.pid") }

    static func record(_ pid: Int32) {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? String(pid).write(to: file, atomically: true, encoding: .utf8)
    }

    static func stop() {
        guard let file, let text = try? String(contentsOf: file, encoding: .utf8), let pid = Int32(text), pid > 1 else { return }
        // Process ids get reused: only stop it if it is still one of ours.
        let ps = Process(), out = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-ww", "-p", String(pid), "-o", "command="]
        ps.standardOutput = out
        guard (try? ps.run()) != nil else { return }
        let command = String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if command.contains("--replay-user-messages"), command.contains("ClaudeNotch") { kill(pid, SIGTERM) }
        try? FileManager.default.removeItem(at: file)
    }
}

/// Collects raw process output into complete lines. Output arrives on a background queue.
final class LineBuffer: @unchecked Sendable {
    private var data = Data()
    private let lock = NSLock()
    func append(_ chunk: Data) -> [String] {
        lock.lock(); defer { lock.unlock() }
        data.append(chunk)
        var lines: [String] = []
        while let nl = data.firstIndex(of: 0x0A) {
            if let s = String(data: data[data.startIndex..<nl], encoding: .utf8), !s.isEmpty { lines.append(s) }
            data.removeSubrange(data.startIndex...nl)
        }
        return lines
    }
}

@MainActor
final class Agent: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var steps: [String] = []
    @Published var island: IslandMode = .hidden
    /// On from the shortcut until it is pressed again (or ✕, "stop", "close").
    @Published private(set) var isActive = false
    /// The island's text box. Dictation watches it to know when the pasted text has landed.
    @Published var draft = ""
    /// Shown as the island box's placeholder: "Listening…" and why dictation failed.
    @Published var voiceNote: String?
    /// Bumped to put the cursor in the island's box.
    @Published var focusRequest = 0
    /// Sent to Claude but not read yet, oldest first.
    @Published private(set) var queued: [ChatMessage] = []

    private(set) var sessionID: String?
    private var process: Process?
    private var input: FileHandle?
    private var generation = 0
    private let storeURL: URL?
    /// A screen task that failed for lack of permissions; it re-runs by itself once both are granted.
    private var pending: String?
    /// Did this run use DeskDive? Only then can a macOS screen permission be the reason it failed.
    private var ranDesktop = false
    /// Everything sent since the agent was last idle, for the permission retry.
    private var turnTexts: [String] = []
    /// This process was started with `--resume`, and whether it ever got going.
    private var resumed = false
    private var sawStart = false
    /// Opens the chat window with the permissions card and asks macOS for whatever is missing.
    var onNeedsPermission: () -> Void = {}

    init(storeURL: URL?) {
        self.storeURL = storeURL
        load()
        PermissionModel.shared.onAllGranted = { [weak self] in
            guard let self, let task = self.pending else { return }
            self.pending = nil
            self.send(task)
        }
    }

    var isRunning: Bool { phase == .running }
    var canContinue: Bool { isActive && sessionID != nil }

    /// The last thing Claude said, for the island.
    var lastAnswer: String { messages.last(where: { $0.role == .assistant })?.text ?? "" }
    var lastOutcome: Outcome? { messages.last(where: { $0.role == .assistant })?.outcome }
    /// The last thing the user said, so the island shows an addition the moment it is sent.
    var lastRequest: String { messages.last(where: { $0.role == .user })?.text ?? "" }

    // MARK: On and off

    /// Turn the agent on with a fresh session.
    func activate() {
        guard !isActive else { return }
        turnOn(resume: false)
        launch()
    }

    /// `resume` keeps the saved thread and session (claudenotch://ask?continue=1).
    func turnOn(resume: Bool) {
        guard !isActive else { return }
        if !resume {
            sessionID = nil
            messages = []
            phase = .idle
        }
        steps = []
        isActive = true
        island = .ready
        save()
    }

    func deactivate() {
        guard isActive else { return }
        isActive = false
        killProcess()
        if isRunning {
            messages.append(ChatMessage(role: .note, text: "Stopped"))
            phase = .idle
        }
        queued = []
        steps = []
        pending = nil
        draft = ""
        voiceNote = nil
        island = .hidden
        save()
    }

    // MARK: Conversation

    /// A new task, or an addition to the one running. Turns the agent on if it is off.
    func send(_ text: String) {
        let task = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty else { return }
        if ClaudeCommand.isCloseCommand(task) { deactivate(); return }
        turnOn(resume: false) // the write below starts the process
        pending = nil
        voiceNote = nil
        if !isRunning {
            steps = []
            ranDesktop = false
            turnTexts = []
        }
        let message = ChatMessage(role: .user, text: task)
        messages.append(message)
        queued.append(message)
        turnTexts.append(task)
        phase = .running
        island = .running
        write(task)
        save()
    }

    func newConversation() {
        guard !isRunning else { return }
        killProcess()
        pending = nil
        sessionID = nil
        messages = []
        steps = []
        phase = .idle
        if isActive {
            island = .ready
            launch()
        }
        save()
    }

    /// End the current task. The agent stays on; the next message resumes the session.
    func stop() {
        guard isRunning else { return }
        killProcess()
        messages.append(ChatMessage(role: .note, text: queued.isEmpty ? "Stopped" : "Stopped. Claude had not read your last message."))
        queued = []
        pending = nil
        steps = []
        phase = .idle
        island = .ready
        save()
    }

    func terminateForQuit() { killProcess() }

    // MARK: Process

    static var claudePath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = ["/opt/homebrew/bin/claude", "/usr/local/bin/claude", home + "/.local/bin/claude", home + "/.claude/local/claude"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) } ?? candidates[0]
    }

    static var deskdivePath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [home + "/.local/bin/deskdive", "/opt/homebrew/bin/deskdive", "/usr/local/bin/deskdive"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Starts one `claude` that lives for the whole session and reads messages from stdin.
    @discardableResult
    private func launch() -> Bool {
        generation += 1
        let gen = generation
        let p = Process()
        p.executableURL = URL(fileURLWithPath: Agent.claudePath)
        p.arguments = ClaudeCommand.arguments(sessionID: sessionID, deskdivePath: Agent.deskdivePath, holdFile: Hold.url?.path)
        var env = ProcessInfo.processInfo.environment
        // If this app was started from inside another Claude Code session, do not let the child inherit its identity.
        for key in env.keys where key.hasPrefix("CLAUDE_CODE_") || key == "CLAUDECODE" || key == "CLAUDE_PID" || key == "CLAUDE_EFFORT" {
            env.removeValue(forKey: key)
        }
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
        p.environment = env
        p.currentDirectoryURL = ClaudeCommand.workingDirectory(home: FileManager.default.homeDirectoryForCurrentUser)
        let stdin = Pipe()
        p.standardInput = stdin
        // Writing to a process that has died must be an error we can handle, not a SIGPIPE that kills the app.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        p.standardError = FileHandle.nullDevice
        let out = Pipe()
        p.standardOutput = out
        let buffer = LineBuffer()
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let chunk = h.availableData
            if chunk.isEmpty { h.readabilityHandler = nil; return }
            for line in buffer.append(chunk) {
                // The main queue keeps lines in order: "consumed" must be seen before its result.
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.handle(line: line, gen: gen) } }
            }
        }
        p.terminationHandler = { [weak self] proc in
            let code = proc.terminationStatus
            Task { @MainActor in
                // Let any last output lines land before judging the exit.
                try? await Task.sleep(nanoseconds: 400_000_000)
                self?.terminated(code: code, gen: gen)
            }
        }
        do { try p.run() } catch {
            queued = []
            finish(text: "Could not start Claude: \(error.localizedDescription)", outcome: .incomplete)
            return false
        }
        process = p
        input = stdin.fileHandleForWriting
        resumed = sessionID != nil
        sawStart = false
        Orphan.record(p.processIdentifier)
        return true
    }

    private func killProcess() {
        generation += 1 // whatever the old process still says is ignored
        try? input?.close()
        if let p = process, p.isRunning {
            p.terminate()
            // If it ignores that, do not leave it driving the Mac.
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
        }
        input = nil
        process = nil
    }

    private func put(_ text: String) -> Bool {
        guard let input, process?.isRunning == true else { return false }
        do { try input.write(contentsOf: ClaudeCommand.userMessage(text)); return true } catch { return false }
    }

    private func write(_ text: String) {
        if put(text) { return }
        // No process (stopped, or it died): resume the session and hand over everything it has not read.
        killProcess()
        guard launch() else { return }
        for message in queued { _ = put(message.text) }
    }

    private func handle(line: String, gen: Int) {
        guard gen == generation else { return }
        if !ranDesktop, StreamParser.usesDesktop(line: line) { ranDesktop = true }
        guard let event = StreamParser.parse(line) else { return }
        switch event {
        case .started(let sid):
            sawStart = true
            sessionID = sid
            save()
        case .consumed(let text):
            queued.removeFirst(ClaudeCommand.consumedCount(replay: text, queued: queued.map(\.text)))
            resumeRunning()
        case .step(let s):
            resumeRunning()
            steps.append(s)
            if steps.count > 6 { steps.removeFirst() }
        case .result(let text, let outcome, let sid):
            if let sid { sessionID = sid }
            finish(text: text.isEmpty ? (outcome == .done ? "Done" : "Claude stopped without saying why") : text, outcome: outcome)
        case .error(let text, let sid):
            if let sid { sessionID = sid }
            finish(text: "Failed: " + text, outcome: .incomplete)
        }
    }

    private func resumeRunning() {
        guard !isRunning else { return }
        phase = .running
        island = .running
    }

    private func terminated(code: Int32, gen: Int) {
        guard gen == generation else { return } // we killed it ourselves
        input = nil
        process = nil
        // The saved session is gone: start fresh once instead of failing on every message.
        if code != 0, resumed, !sawStart {
            sessionID = nil
            messages.append(ChatMessage(role: .note, text: "Couldn't resume the earlier session, so this is a new one."))
            if launch() {
                for message in queued { _ = put(message.text) }
                save()
                return
            }
        }
        queued = []
        let why = code != 0 ? "Claude quit unexpectedly (exit code \(code))" : "Claude quit unexpectedly"
        finish(text: why + ". Your next message picks the session up again.", outcome: .incomplete)
    }

    private func finish(text: String, outcome: Outcome) {
        var text = text
        if outcome == .done {
            PermissionModel.shared.captureFailed = false
        } else if ranDesktop, PermissionHints.looksLikePermissionError(text) {
            // DeskDive could not capture the screen: say so plainly and offer the one-click repair.
            PermissionModel.shared.refresh()
            if PermissionModel.shared.allGranted {
                PermissionModel.shared.captureFailed = true
                text += "\n\nThis looks like a macOS permission problem. Open the chat window and press Repair permissions."
            } else {
                pending = turnTexts.joined(separator: "\n")
                text += "\n\nClaude Notch needs Screen Recording and Accessibility permission, once. I've opened the setup: turn both on and I'll retry this task automatically."
            }
            onNeedsPermission()
        }
        messages.append(ChatMessage(role: .assistant, text: text, outcome: outcome))
        // A message Claude has not read yet gets its own answer: keep working.
        if queued.isEmpty {
            if outcome == .done {
                phase = .done
                island = .done
            } else {
                phase = .attention(outcome)
                island = .attention
                NSSound(named: "Glass")?.play()
            }
        }
        save()
    }

    // MARK: Persistence (so you can quit, reopen and keep talking)

    nonisolated static var defaultStoreURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("ClaudeNotch", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("conversation.json")
    }

    private struct Saved: Codable { var sessionID: String?; var messages: [ChatMessage]; var cwd: String? }

    private static var currentCwd: String {
        ClaudeCommand.workingDirectory(home: FileManager.default.homeDirectoryForCurrentUser).path
    }

    private func save() {
        guard let url = storeURL else { return }
        let saved = Saved(sessionID: sessionID, messages: messages, cwd: Agent.currentCwd)
        if let data = try? JSONEncoder().encode(saved) { try? data.write(to: url, options: .atomic) }
    }

    private func load() {
        guard let url = storeURL, let data = try? Data(contentsOf: url),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        // Sessions live per working directory: one saved from another directory cannot be resumed.
        sessionID = ClaudeCommand.sessionStillValid(savedCwd: saved.cwd, currentCwd: Agent.currentCwd) ? saved.sessionID : nil
        messages = saved.messages
        if let last = messages.last(where: { $0.role == .assistant }), let o = last.outcome {
            phase = o == .done ? .done : .attention(o)
        }
    }

    convenience init() { self.init(storeURL: Agent.defaultStoreURL) }

    // MARK: Test / snapshot support

    func seedForSnapshot(messages: [ChatMessage], phase: Phase, steps: [String], island: IslandMode) {
        self.messages = messages; self.phase = phase; self.steps = steps; self.island = island
        isActive = island != .hidden
        sessionID = "snapshot"
    }
}
