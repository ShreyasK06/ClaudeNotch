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
    case hidden, input, running, attention, done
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
    /// Island input continues the current conversation (true) or starts a fresh one (false).
    @Published var continuing = false

    private(set) var sessionID: String?
    private var process: Process?
    private var generation = 0
    private var stopped = false
    private var gotResult = false
    private let storeURL: URL?
    /// A task waiting for permissions; it starts by itself once both are granted.
    private var pending: (text: String, continuing: Bool)?
    /// Opens the chat window with the permissions card and asks macOS for whatever is missing.
    var onNeedsPermission: () -> Void = {}

    init(storeURL: URL?) {
        self.storeURL = storeURL
        load()
        PermissionModel.shared.onAllGranted = { [weak self] in
            guard let self, let p = self.pending else { return }
            self.pending = nil
            self.send(p.text, continuing: p.continuing)
        }
    }

    var isRunning: Bool { phase == .running }
    var canContinue: Bool { sessionID != nil }

    /// The last thing Claude said, for the island.
    var lastAnswer: String { messages.last(where: { $0.role == .assistant })?.text ?? "" }
    var lastOutcome: Outcome? { messages.last(where: { $0.role == .assistant })?.outcome }

    // MARK: Island control

    func showInput() {
        guard !isRunning else { island = .running; return }
        if case .attention = phase { continuing = true } else { continuing = false }
        island = .input
    }

    func dismissIsland() {
        if isRunning { return } // a running task is never hidden: no silent runs
        island = .hidden
    }

    // MARK: Conversation

    func send(_ text: String, continuing: Bool) {
        let task = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !task.isEmpty, !isRunning else { return }
        // Claude can only see and control the Mac if macOS has granted this app both permissions. Check first,
        // so a missing permission is explained here instead of failing deep inside DeskDive.
        let perm = PermissionModel.shared
        perm.refresh()
        if !perm.allGranted {
            pending = (task, continuing)
            if !continuing || sessionID == nil { sessionID = nil; messages = [] }
            messages.append(ChatMessage(role: .user, text: task))
            messages.append(ChatMessage(role: .assistant,
                text: "I can't see or control your screen yet. Claude Notch needs Screen Recording and Accessibility permission, once. I've opened the setup: turn both on and I'll start your task automatically.",
                outcome: .needsInput))
            phase = .attention(.needsInput)
            island = .attention
            save()
            onNeedsPermission()
            return
        }
        pending = nil
        if !continuing || sessionID == nil {
            sessionID = nil
            messages = []
        }
        messages.append(ChatMessage(role: .user, text: task))
        steps = []
        phase = .running
        island = .running
        gotResult = false
        stopped = false
        launch(task: task)
        save()
    }

    func newConversation() {
        guard !isRunning else { return }
        sessionID = nil
        messages = []
        steps = []
        phase = .idle
        island = .hidden
        save()
    }

    func stop() {
        guard isRunning else { return }
        stopped = true
        generation += 1
        process?.terminate()
        process = nil
        messages.append(ChatMessage(role: .note, text: "Stopped"))
        phase = .idle
        island = .hidden
        save()
    }

    func terminateForQuit() { stopped = true; process?.terminate() }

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

    private func launch(task: String) {
        generation += 1
        let gen = generation
        let p = Process()
        p.executableURL = URL(fileURLWithPath: Agent.claudePath)
        p.arguments = ClaudeCommand.arguments(task: task, sessionID: sessionID, deskdivePath: Agent.deskdivePath)
        var env = ProcessInfo.processInfo.environment
        // If this app was started from inside another Claude Code session, do not let the child inherit its identity.
        for key in env.keys where key.hasPrefix("CLAUDE_CODE_") || key == "CLAUDECODE" || key == "CLAUDE_PID" || key == "CLAUDE_EFFORT" {
            env.removeValue(forKey: key)
        }
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" + (env["PATH"] ?? "")
        p.environment = env
        p.currentDirectoryURL = ClaudeCommand.workingDirectory(home: FileManager.default.homeDirectoryForCurrentUser)
        p.standardInput = FileHandle.nullDevice // otherwise claude waits for stdin
        p.standardError = FileHandle.nullDevice
        let out = Pipe()
        p.standardOutput = out
        let buffer = LineBuffer()
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let chunk = h.availableData
            if chunk.isEmpty { h.readabilityHandler = nil; return }
            for line in buffer.append(chunk) {
                Task { @MainActor in self?.handle(line: line, gen: gen) }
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
        process = p
        do { try p.run() } catch {
            process = nil
            finish(text: "Could not start Claude: \(error.localizedDescription)", outcome: .incomplete)
        }
    }

    private func handle(line: String, gen: Int) {
        guard gen == generation, let event = StreamParser.parse(line) else { return }
        switch event {
        case .step(let s):
            steps.append(s)
            if steps.count > 6 { steps.removeFirst() }
        case .result(let text, let outcome, let sid):
            if let sid { sessionID = sid }
            gotResult = true
            finish(text: text.isEmpty ? (outcome == .done ? "Done" : "Claude stopped without saying why") : text, outcome: outcome)
        case .error(let text, let sid):
            if let sid { sessionID = sid }
            gotResult = true
            finish(text: "Failed: " + text, outcome: .incomplete)
        }
    }

    private func terminated(code: Int32, gen: Int) {
        guard gen == generation, !stopped, !gotResult, isRunning else { return }
        // No result event means we cannot say the task finished, even on exit code 0.
        let why = code != 0 ? "Claude failed (exit code \(code))" : "Claude ended without a final answer"
        finish(text: why, outcome: .incomplete)
    }

    private func finish(text: String, outcome: Outcome) {
        process = nil
        var text = text
        if outcome == .done {
            PermissionModel.shared.captureFailed = false
        } else if PermissionHints.looksLikePermissionError(text) {
            // DeskDive could not capture the screen: say so plainly and offer the one-click repair.
            text += "\n\nThis looks like a macOS permission problem. Open the chat window and press Repair permissions."
            PermissionModel.shared.refresh()
            if PermissionModel.shared.allGranted { PermissionModel.shared.captureFailed = true }
            onNeedsPermission()
        }
        messages.append(ChatMessage(role: .assistant, text: text, outcome: outcome))
        if outcome == .done {
            phase = .done
            island = .done
        } else {
            phase = .attention(outcome)
            island = .attention
            NSSound(named: "Glass")?.play()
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
        sessionID = "snapshot"
    }
}
