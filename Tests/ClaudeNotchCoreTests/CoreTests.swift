import Testing
import Foundation
@testable import ClaudeNotchCore

private func result(_ text: String, subtype: String = "success", error: Bool = false) -> String {
    let o: [String: Any] = ["type": "result", "is_error": error, "subtype": subtype, "session_id": "s1", "result": text]
    return String(data: try! JSONSerialization.data(withJSONObject: o), encoding: .utf8)!
}

@Suite struct CoreTests {
    @Test func doneIsStripped() {
        #expect(StreamParser.parse(result("STATUS: DONE\nChrome is open")) == .result(text: "Chrome is open", outcome: .done, sessionID: "s1"))
    }
    @Test func needsInput() {
        #expect(StreamParser.parse(result("STATUS: NEEDS_INPUT\n\nWhich account?")) == .result(text: "Which account?", outcome: .needsInput, sessionID: "s1"))
    }
    @Test func incomplete() {
        #expect(StreamParser.parse(result("STATUS: INCOMPLETE\nStopped at login")) == .result(text: "Stopped at login", outcome: .incomplete, sessionID: "s1"))
    }
    @Test func missingMarkerIsIncomplete() {
        #expect(StreamParser.parse(result("All good")) == .result(text: "All good", outcome: .incomplete, sessionID: "s1"))
    }
    @Test func unknownMarkerIsIncomplete() {
        #expect(StreamParser.parse(result("STATUS: GREAT\nyes")) == .result(text: "STATUS: GREAT\nyes", outcome: .incomplete, sessionID: "s1"))
    }
    @Test func sameLineAnswer() {
        #expect(StreamParser.parse(result("STATUS: DONE all set")) == .result(text: "all set", outcome: .done, sessionID: "s1"))
    }
    @Test func turnLimitIsIncompleteEvenIfTextSaysDone() {
        #expect(StreamParser.parse(result("STATUS: DONE\nok", subtype: "error_max_turns")) == .result(text: "ok", outcome: .incomplete, sessionID: "s1"))
    }
    @Test func errorKeepsSession() {
        #expect(StreamParser.parse(result("boom", error: true)) == .error(text: "boom", sessionID: "s1"))
    }
    @Test func nonJSONIgnored() {
        #expect(StreamParser.parse("not json") == nil)
        #expect(StreamParser.parse("") == nil)
    }
    @Test func stepDescriptions() {
        let line = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"mcp__deskdive__desktop_act","input":{"update":{"semantic_action":{"intent":"launch_app","target":"Chrome"}}}}]}}"#
        #expect(StreamParser.parse(line) == .step("Opening Chrome"))
        #expect(StreamParser.describe(tool: "mcp__deskdive__desktop_observe", input: nil) == "Looking at the screen")
        #expect(StreamParser.describe(tool: "mcp__deskdive__session_status", input: nil) == nil)
    }
    @Test func autonomousStepDescriptions() {
        #expect(StreamParser.describe(tool: "Agent", input: ["description": "Build the API"]) == "Delegating: Build the API")
        #expect(StreamParser.describe(tool: "Task", input: ["description": "Fix bug"]) == "Delegating: Fix bug")
        #expect(StreamParser.describe(tool: "Agent", input: nil) == "Delegating")
        #expect(StreamParser.describe(tool: "TodoWrite", input: nil) == "Planning")
        #expect(StreamParser.describe(tool: "Bash", input: ["command": "ls"]) == "Running a command")
        #expect(StreamParser.describe(tool: "Edit", input: ["file_path": "/a/b/main.swift"]) == "Editing main.swift")
        #expect(StreamParser.describe(tool: "Write", input: ["file_path": "/a/b/index.html"]) == "Editing index.html")
        #expect(StreamParser.describe(tool: "Write", input: nil) == "Editing a file")
        #expect(StreamParser.describe(tool: "Edit", input: ["file_path": 5]) == "Editing a file")
        #expect(StreamParser.describe(tool: "Read", input: ["file_path": "/a"]) == nil)
        let line = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"mkdir x"}}]}}"#
        #expect(StreamParser.parse(line) == .step("Running a command"))
    }
    @Test func initEventStartsSession() {
        let line = #"{"type":"system","subtype":"init","session_id":"abc","tools":[]}"#
        #expect(StreamParser.parse(line) == .started(sessionID: "abc"))
        #expect(StreamParser.parse(#"{"type":"system","subtype":"hook_started","session_id":"abc"}"#) == nil)
        #expect(StreamParser.parse(#"{"type":"system","subtype":"init"}"#) == nil)
    }

    @Test func replayedUserMessageIsConsumed() {
        let plain = #"{"type":"user","isReplay":true,"message":{"role":"user","content":"open chrome"}}"#
        #expect(StreamParser.parse(plain) == .consumed(text: "open chrome"))
        let blocks = #"{"type":"user","isReplay":true,"message":{"content":[{"type":"text","text":"and safari"}]}}"#
        #expect(StreamParser.parse(blocks) == .consumed(text: "and safari"))
    }

    @Test func toolResultsAreNotConsumedMessages() {
        let tool = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t","content":"ok"}]}}"#
        let notReplay = #"{"type":"user","isReplay":false,"message":{"content":"hi"}}"#
        let replayedTool = #"{"type":"user","isReplay":true,"message":{"content":[{"type":"tool_result","content":"ok"}]}}"#
        #expect(StreamParser.parse(tool) == nil)
        #expect(StreamParser.parse(notReplay) == nil)
        #expect(StreamParser.parse(replayedTool) == nil)
    }

    @Test func oneProcessCanReturnSeveralResults() {
        let events = [result("STATUS: DONE\none"), result("STATUS: DONE\ntwo")].map(StreamParser.parse)
        #expect(events == [.result(text: "one", outcome: .done, sessionID: "s1"), .result(text: "two", outcome: .done, sessionID: "s1")])
    }

    private func value(after flag: String, in args: [String]) -> String? {
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    @Test func argumentsStreamBothWays() {
        let a = ClaudeCommand.arguments(sessionID: nil, deskdivePath: nil, holdFile: nil)
        #expect(a.contains("-p"))
        #expect(value(after: "--input-format", in: a) == "stream-json")
        #expect(value(after: "--output-format", in: a) == "stream-json")
        #expect(a.contains("--verbose"))
        #expect(a.contains("--replay-user-messages"))
        #expect(a.contains("--dangerously-skip-permissions"))
        #expect(value(after: "--append-system-prompt", in: a) == ClaudeCommand.systemPrompt)
        #expect(!a.contains("--mcp-config"))
        #expect(!a.contains("--settings"))
        #expect(!a.contains("--resume"))
        #expect(!a.contains { $0.hasPrefix("--allowedTools") })
    }

    @Test func argumentsKeepTheUsersSetup() {
        for a in [ClaudeCommand.arguments(sessionID: "abc", deskdivePath: "/bin/deskdive", holdFile: "/tmp/hold"),
                  ClaudeCommand.arguments(sessionID: nil, deskdivePath: nil, holdFile: nil)] {
            for banned in ["--strict-mcp-config", "--disable-slash-commands", "--setting-sources", "--"] {
                #expect(!a.contains(banned))
            }
        }
    }

    @Test func argumentsAddDeskDiveHoldAndResume() throws {
        let a = ClaudeCommand.arguments(sessionID: "abc", deskdivePath: "/bin/deskdive", holdFile: "/tmp/hold")
        let json = try #require(value(after: "--mcp-config", in: a))
        let config = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let server = try #require((config["mcpServers"] as? [String: Any])?["deskdive"] as? [String: Any])
        #expect(server["command"] as? String == "/bin/deskdive")
        #expect(server["args"] as? [String] == ["mcp", "--headless"])
        #expect(value(after: "--settings", in: a) == ClaudeCommand.holdSettings(holdFile: "/tmp/hold"))
        #expect(value(after: "--resume", in: a) == "abc")
        let empty = ClaudeCommand.arguments(sessionID: "", deskdivePath: "", holdFile: "")
        #expect(!empty.contains("--resume"))
        #expect(!empty.contains("--mcp-config"))
        #expect(!empty.contains("--settings"))
    }

    @Test func userMessageIsOneJSONLine() throws {
        let text = "say \"hi\" $HOME `ls`\nline2 -x a/b"
        let data = ClaudeCommand.userMessage(text)
        #expect(data.last == 0x0A)
        #expect(data.filter { $0 == 0x0A }.count == 1)
        let o = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(o["type"] as? String == "user")
        let m = try #require(o["message"] as? [String: Any])
        #expect(m["role"] as? String == "user")
        #expect(m["content"] as? String == text)
    }

    @Test func closeWords() {
        for t in ["stop", "close", "Stop.", "  CLOSE!  ", "stop!.\n", "Close ."] {
            #expect(ClaudeCommand.isCloseCommand(t), "\(t)")
        }
        for t in ["stop the music", "close the tab", "", ".", "stopped", "stop?", "please stop"] {
            #expect(!ClaudeCommand.isCloseCommand(t), "\(t)")
        }
    }

    private func hook(_ holdFile: String) throws -> [String: Any] {
        let json = ClaudeCommand.holdSettings(holdFile: holdFile)
        let o = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let pre = try #require((o["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]])
        #expect(pre.count == 1)
        #expect(pre[0]["matcher"] as? String == "mcp__deskdive__.*")
        let h = try #require((pre[0]["hooks"] as? [[String: Any]])?.first)
        #expect(h["type"] as? String == "command")
        #expect(h["timeout"] as? Int == 150)
        return h
    }

    private func shell(_ command: String) throws -> (Process, Pipe) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        let err = Pipe()
        p.standardError = err
        try p.run()
        return (p, err)
    }

    /// A hold file whose path has spaces, a quote and shell metacharacters.
    private func holdFixture() throws -> (dir: URL, file: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("it's a $HOME `dir` \(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, dir.appendingPathComponent("hold"))
    }

    @Test func holdHookPassesWithoutHoldFile() throws {
        let f = try holdFixture()
        defer { try? FileManager.default.removeItem(at: f.dir) }
        let command = try #require(try hook(f.file.path)["command"] as? String)
        let (p, _) = try shell(command)
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
    }

    @Test func holdHookWaitsUntilFileIsRemoved() throws {
        let f = try holdFixture()
        defer { try? FileManager.default.removeItem(at: f.dir) }
        try Data().write(to: f.file)
        let command = try #require(try hook(f.file.path)["command"] as? String)
        let (p, _) = try shell(command)
        Thread.sleep(forTimeInterval: 0.6)
        #expect(p.isRunning)
        try FileManager.default.removeItem(at: f.file)
        p.waitUntilExit()
        #expect(p.terminationStatus == 0)
    }

    @Test func holdHookGivesUp() throws {
        let f = try holdFixture()
        defer { try? FileManager.default.removeItem(at: f.dir) }
        try Data().write(to: f.file)
        let command = try #require(try hook(f.file.path)["command"] as? String)
        #expect(command.contains("-ge 500"))
        #expect(command.contains("sleep 0.2"))
        // Same script with a short limit, so the test does not take 100 s.
        let (p, err) = try shell(command.replacingOccurrences(of: "-ge 500", with: "-ge 2"))
        let message = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        #expect(p.terminationStatus == 2)
        #expect(message.contains("The user is typing. Try again shortly."))
    }

    @Test func promptExpectsMessagesMidTask() {
        let p = ClaudeCommand.systemPrompt
        #expect(p.contains("while you are working"))
        #expect(p.contains("additions or corrections"))
        #expect(p.contains("still begins with the STATUS line"))
    }

    @Test func promptPlansDelegatesAndAllowsQuestions() {
        let p = ClaudeCommand.systemPrompt
        #expect(p.contains("plan briefly"))
        #expect(!p.contains("complete on screen"))
        #expect(p.contains("DeskDive"))
        #expect(p.contains("subagent"))
        #expect(p.contains("~/Projects"))
        #expect(p.contains("NEEDS_INPUT"))
        #expect(p.contains("test it yourself"))
        #expect(p.contains("headless Chrome"))
    }

    @Test func workingDirectoryCreatesProjects() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let d = ClaudeCommand.workingDirectory(home: home)
        #expect(d == home.appendingPathComponent("Projects"))
        var isDir: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: d.path, isDirectory: &isDir) && isDir.boolValue)
        #expect(ClaudeCommand.workingDirectory(home: home) == d)
    }

    @Test func workingDirectoryFallsBackToHomeWhenProjectsIsAFile() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try Data().write(to: home.appendingPathComponent("Projects"))
        #expect(ClaudeCommand.workingDirectory(home: home) == home)
    }

    @Test func sessionValidityDependsOnWorkingDirectory() {
        #expect(!ClaudeCommand.sessionStillValid(savedCwd: nil, currentCwd: "/a"))
        #expect(!ClaudeCommand.sessionStillValid(savedCwd: "/b", currentCwd: "/a"))
        #expect(ClaudeCommand.sessionStillValid(savedCwd: "/a", currentCwd: "/a"))
    }

    @Test func moreToolsAreDescribed() {
        #expect(StreamParser.describe(tool: "TaskCreate", input: nil) == "Planning")
        #expect(StreamParser.describe(tool: "TaskUpdate", input: nil) == "Planning")
        #expect(StreamParser.describe(tool: "MultiEdit", input: ["file_path": "/a/x.swift"]) == "Editing x.swift")
        #expect(StreamParser.describe(tool: "NotebookEdit", input: ["notebook_path": "/a/n.ipynb"]) == "Editing n.ipynb")
        #expect(StreamParser.describe(tool: "NotebookEdit", input: ["file_path": "/a/m.ipynb"]) == "Editing m.ipynb")
        #expect(StreamParser.describe(tool: "NotebookEdit", input: nil) == "Editing a file")
    }

    @Test func permissionErrorsAreRecognised() {
        #expect(PermissionHints.looksLikePermissionError("Desktop unavailable: CGPreflightScreenCaptureAccess"))
        #expect(PermissionHints.looksLikePermissionError("STATUS INCOMPLETE: DeskDive could not capture the screen, Screen Recording permission is missing"))
        #expect(PermissionHints.looksLikePermissionError("macOS has not authorized accessibility control"))
        #expect(!PermissionHints.looksLikePermissionError("Chrome is open on your main display."))
        #expect(!PermissionHints.looksLikePermissionError("Which Google account should I use: personal or school?"))
    }

    @Test func usesDesktopOnlyForDeskDiveTools() {
        let desk = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"mcp__deskdive__desktop_observe","input":{}}]}}"#
        let bash = #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{}}]}}"#
        let text = #"{"type":"assistant","message":{"content":[{"type":"text","text":"hi"}]}}"#
        #expect(StreamParser.usesDesktop(line: desk))
        #expect(!StreamParser.usesDesktop(line: bash))
        #expect(!StreamParser.usesDesktop(line: text))
        #expect(!StreamParser.usesDesktop(line: "not json"))
        #expect(!StreamParser.usesDesktop(line: ""))
    }

    @Test func oneReplayCanCoverSeveralQueuedMessages() {
        #expect(ClaudeCommand.consumedCount(replay: "a\nb", queued: ["a", "b", "c"]) == 2)
        #expect(ClaudeCommand.consumedCount(replay: "a", queued: ["a", "b"]) == 1)
        #expect(ClaudeCommand.consumedCount(replay: "line1\nline2", queued: ["line1\nline2"]) == 1)
        #expect(ClaudeCommand.consumedCount(replay: "reworded", queued: ["a", "b"]) == 1)
        #expect(ClaudeCommand.consumedCount(replay: "a", queued: []) == 0)
    }
}
