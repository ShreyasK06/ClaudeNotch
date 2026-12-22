import Foundation

/// How a run ended. Anything but `.done` needs the user.
public enum Outcome: String, Codable, Sendable, Equatable {
    case done
    case needsInput = "needs_input"
    case incomplete
}

public enum StreamEvent: Equatable, Sendable {
    case step(String)
    case result(text: String, outcome: Outcome, sessionID: String?)
    case error(text: String, sessionID: String?)
}

public enum StreamParser {
    /// Splits the leading "STATUS: X" line off the final message.
    /// A missing or unknown marker is `.incomplete`: never silently "done".
    public static func splitStatus(_ text: String) -> (Outcome, String) {
        let t = text.drop(while: { $0.isWhitespace })
        guard t.uppercased().hasPrefix("STATUS:") else { return (.incomplete, text) }
        let afterColon = t.dropFirst("STATUS:".count)
        let lineEnd = afterColon.firstIndex(of: "\n") ?? afterColon.endIndex
        let firstLine = afterColon[..<lineEnd].trimmingCharacters(in: .whitespaces)
        let rest = afterColon[lineEnd...]
        let parts = firstLine.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard let word = parts.first?.uppercased() else { return (.incomplete, text) }
        let outcome: Outcome
        switch word {
        case "DONE": outcome = .done
        case "NEEDS_INPUT": outcome = .needsInput
        case "INCOMPLETE": outcome = .incomplete
        default: return (.incomplete, text)
        }
        let sameLine = parts.count > 1 ? String(parts[1]) + "\n" : ""
        return (outcome, (sameLine + rest).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static let actionWords: [(String, String)] = [
        ("click", "Clicking"), ("text", "Typing"), ("key", "Pressing keys"), ("scroll", "Scrolling"),
        ("drag", "Dragging"), ("move", "Moving the mouse"), ("wait", "Waiting"), ("inspect", "Inspecting"),
    ]
    private static let intentWords: [String: String] = [
        "launch_app": "Opening ", "open_url": "Opening ", "focus_window": "Switching to ", "clipboard_paste": "Pasting ",
    ]

    /// Plain-words description of one tool call, or nil when it is not worth showing.
    public static func describe(tool name: String, input: [String: Any]?) -> String? {
        var tool = name
        if name.hasPrefix("mcp__"),
           let r = name.range(of: "__", range: name.index(name.startIndex, offsetBy: 5)..<name.endIndex) {
            tool = String(name[r.upperBound...])
        }
        if tool == "desktop_observe" { return "Looking at the screen" }
        if tool == "session_resume" { return "Resuming DeskDive" }
        if tool == "desktop_act" {
            if let update = input?["update"] as? [String: Any],
               let sa = update["semantic_action"] as? [String: Any],
               let intent = sa["intent"] as? String, let word = intentWords[intent] {
                return word + (sa["target"] as? String ?? "")
            }
            if let action = input?["action"] as? [String: Any] {
                for (key, word) in actionWords where action[key] != nil { return word }
            }
            return "Working…"
        }
        if tool.hasPrefix("desktop_") || tool.hasPrefix("overlay_") { return "Working…" }
        switch name {
        case "Agent", "Task":
            if let d = input?["description"] as? String, !d.isEmpty { return "Delegating: " + d }
            return "Delegating"
        case "TodoWrite", "TaskCreate", "TaskUpdate": return "Planning"
        case "Bash": return "Running a command"
        case "Write", "Edit", "MultiEdit", "NotebookEdit":
            let key = name == "NotebookEdit" ? "notebook_path" : "file_path"
            if let path = (input?[key] as? String).flatMap({ $0.isEmpty ? nil : $0 })
                ?? (input?["file_path"] as? String), !path.isEmpty {
                return "Editing " + (path as NSString).lastPathComponent
            }
            return "Editing a file"
        default: return nil
        }
    }

    /// Does this stream line call a DeskDive (screen control) tool? Only those runs need macOS screen permissions.
    public static func usesDesktop(line: String) -> Bool {
        guard let data = line.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              obj["type"] as? String == "assistant",
              let msg = obj["message"] as? [String: Any],
              let content = msg["content"] as? [[String: Any]] else { return false }
        return content.contains { $0["type"] as? String == "tool_use" && ($0["name"] as? String)?.hasPrefix("mcp__deskdive__") == true }
    }

    /// One line of `claude -p --output-format stream-json`. Nil when it is not worth showing.
    public static func parse(_ line: String) -> StreamEvent? {
        guard let data = line.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let type = obj["type"] as? String else { return nil }
        if type == "result" {
            let text = obj["result"] as? String ?? ""
            let sid = obj["session_id"] as? String
            if obj["is_error"] as? Bool == true { return .error(text: text, sessionID: sid) }
            var (outcome, body) = splitStatus(text)
            // Out of turns or budget: whatever the text claims, the work is not finished.
            if let subtype = obj["subtype"] as? String, subtype != "success" { outcome = .incomplete }
            return .result(text: body, outcome: outcome, sessionID: sid)
        }
        if type == "assistant", let msg = obj["message"] as? [String: Any],
           let content = msg["content"] as? [[String: Any]] {
            for block in content where block["type"] as? String == "tool_use" {
                if let name = block["name"] as? String,
                   let text = describe(tool: name, input: block["input"] as? [String: Any]) {
                    return .step(text)
                }
            }
        }
        return nil
    }
}

public enum ClaudeCommand {
    public static let systemPrompt =
        "You run tasks on the user's Mac: code and files through your tools, apps through DeskDive. "
        + "If a DeskDive call fails because the session is paused, call session_resume and retry. "
        + "Keep the final answer short. "
        + "Work autonomously: plan briefly before acting, and delegate independent pieces of work to subagents. "
        + "Never ask for permission. "
        + "Create new projects in ~/Projects/<short-name>. "
        + "Before reporting a project done, test it yourself: run its tests or start it, and for a web page load it "
        + "(for example with headless Chrome and a small script that clicks through the main feature) and check it works. "
        + "Say in one line what you tested. "
        + "Your final message MUST begin with exactly one status line, then the answer. "
        + "'STATUS: DONE' only if you verified the result (tests or a run for code; on screen for desktop tasks). "
        + "'STATUS: NEEDS_INPUT' only for a genuine design decision, a login, or information only the user has "
        + "(never permission or routine implementation choices): "
        + "ask the specific question right after the line, and never guess past a blocker. "
        + "If your message asks the user anything or waits on them, it is NEEDS_INPUT, never DONE. "
        + "'STATUS: INCOMPLETE' if you could not finish for any other reason: say what is done, what is not, and why."

    /// The directory Claude runs in: `home/Projects`, created if missing. Falls back to `home` if that is impossible.
    public static func workingDirectory(home: URL) -> URL {
        let dir = home.appendingPathComponent("Projects", isDirectory: true)
        do { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) } catch { return home }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue else { return home }
        return dir
    }

    /// Claude Code stores sessions per working directory, so a saved session can only be resumed from the same one.
    public static func sessionStillValid(savedCwd: String?, currentCwd: String) -> Bool {
        guard let saved = savedCwd else { return false }
        return saved == currentCwd
    }

    /// Arguments after the claude executable. All permission prompts are bypassed (autonomous mode).
    /// With `deskdivePath`, Claude starts with only DeskDive loaded (no other MCP servers, plugins or slash
    /// commands). That cuts startup from about 4s to about 1.5s. Without it, the default setup is used.
    public static func arguments(task: String, sessionID: String?, deskdivePath: String? = nil) -> [String] {
        var args = [
            "-p", "--output-format", "stream-json", "--verbose",
            "--dangerously-skip-permissions",
            "--append-system-prompt", systemPrompt,
        ]
        // Project settings only: user hooks must not block headless runs.
        args += ["--setting-sources", "project"]
        if let path = deskdivePath, !path.isEmpty {
            let config: [String: Any] = ["mcpServers": ["deskdive": ["type": "stdio", "command": path, "args": ["mcp", "--headless"], "env": [String: String]()]]]
            if let data = try? JSONSerialization.data(withJSONObject: config, options: [.withoutEscapingSlashes]), let json = String(data: data, encoding: .utf8) {
                args += ["--strict-mcp-config", "--mcp-config", json, "--disable-slash-commands"]
            }
        }
        if let sid = sessionID, !sid.isEmpty { args += ["--resume", sid] }
        args += ["--", task]
        return args
    }
}

public enum PermissionHints {
    /// Does this Claude/DeskDive message look like a macOS permission failure (screen capture or accessibility)?
    public static func looksLikePermissionError(_ text: String) -> Bool {
        let t = text.lowercased()
        let signals = ["cgpreflightscreencaptureaccess", "desktop unavailable", "screencapturekit",
                       "screen recording", "screen capture", "not authorized", "permission"]
        let topics = ["screen", "capture", "desktop", "accessib"]
        return signals.contains { t.contains($0) } && topics.contains { t.contains($0) }
    }
}
