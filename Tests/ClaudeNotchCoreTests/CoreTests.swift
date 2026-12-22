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
    @Test func argumentsKeepTaskIntactAndResume() {
        let task = "say \"hi\" $HOME `ls`\nline2 -x"
        let a = ClaudeCommand.arguments(task: task, sessionID: nil)
        #expect(a.last == task)
        #expect(a[a.count - 2] == "--")
        #expect(!a.contains("--resume"))
        #expect(a.contains("--dangerously-skip-permissions"))
        #expect(!a.contains { $0.hasPrefix("--allowedTools") })
        let b = ClaudeCommand.arguments(task: "blue", sessionID: "abc")
        let i = b.firstIndex(of: "--resume")!
        #expect(b[i + 1] == "abc")
        #expect(i < b.count - 2)
        #expect(!ClaudeCommand.arguments(task: "x", sessionID: "").contains("--resume"))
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

    @Test func resumeStillWorksWithBypass() {
        let a = ClaudeCommand.arguments(task: "x", sessionID: "abc")
        let i = a.firstIndex(of: "--resume")!
        #expect(a[i + 1] == "abc")
        #expect(a.contains("--dangerously-skip-permissions"))
    }

    @Test func permissionErrorsAreRecognised() {
        #expect(PermissionHints.looksLikePermissionError("Desktop unavailable: CGPreflightScreenCaptureAccess"))
        #expect(PermissionHints.looksLikePermissionError("STATUS INCOMPLETE: DeskDive could not capture the screen, Screen Recording permission is missing"))
        #expect(PermissionHints.looksLikePermissionError("macOS has not authorized accessibility control"))
        #expect(!PermissionHints.looksLikePermissionError("Chrome is open on your main display."))
        #expect(!PermissionHints.looksLikePermissionError("Which Google account should I use: personal or school?"))
    }

    @Test func fastLaunchLoadsOnlyDeskDive() {
        let fast = ClaudeCommand.arguments(task: "x", sessionID: nil, deskdivePath: "/bin/deskdive")
        #expect(fast.contains("--strict-mcp-config"))
        #expect(fast.contains { $0.contains("\"deskdive\"") && $0.contains("/bin/deskdive") })
        #expect(!ClaudeCommand.arguments(task: "x", sessionID: nil).contains("--strict-mcp-config"))
        let plain = ClaudeCommand.arguments(task: "x", sessionID: nil)
        let i = plain.firstIndex(of: "--setting-sources")
        #expect(i != nil && plain[i! + 1] == "project")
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
}
