package.path = "./?.lua;" .. package.path
local json = require("tests.json")
local stream = require("stream")
stream.decode = function(s) local ok, v = pcall(json.decode, s); if ok then return v end end

local function test(name, fn) fn(); print("ok - " .. name) end

test("assistant tool_use line with no usable input -> generic 'Working…' step", function()
  local line = '{"type":"assistant","message":{"content":[{"type":"text","text":"hi"},{"type":"tool_use","name":"mcp__deskdive__desktop_act","input":{}}]}}'
  local r = stream.parse(line)
  assert(r.kind == "step", r.kind)
  assert(r.text == "Working…", r.text)
end)

test("result line -> result with text", function()
  local r = stream.parse('{"type":"result","is_error":false,"result":"Chrome is open"}')
  assert(r.kind == "result" and r.text == "Chrome is open")
end)

test("result with is_error -> error", function()
  local r = stream.parse('{"type":"result","is_error":true,"result":"boom"}')
  assert(r.kind == "error" and r.text == "boom")
end)

test("non-JSON line -> ignore", function()
  assert(stream.parse("not json at all").kind == "ignore")
end)

test("empty string -> ignore", function()
  assert(stream.parse("").kind == "ignore")
end)

test("assistant text-only line -> ignore", function()
  local r = stream.parse('{"type":"assistant","message":{"content":[{"type":"text","text":"thinking"}]}}')
  assert(r.kind == "ignore")
end)

local D = function(name, input) return stream.describe(name, input) end
local SA = function(intent, target) return { update = { semantic_action = { intent = intent, target = target } } } end

test("describe launch_app -> Opening <target>", function() assert(D("mcp__deskdive__desktop_act", SA("launch_app", "Google Chrome")) == "Opening Google Chrome") end)
test("describe open_url -> Opening <url>", function() assert(D("mcp__deskdive__desktop_act", SA("open_url", "https://instagram.com")) == "Opening https://instagram.com") end)
test("describe focus_window -> Switching to <target>", function() assert(D("mcp__deskdive__desktop_act", SA("focus_window", "Chrome")) == "Switching to Chrome") end)
test("describe click -> Clicking", function() assert(D("mcp__deskdive__desktop_act", { action = { click = {} } }) == "Clicking") end)
test("describe text -> Typing", function() assert(D("mcp__deskdive__desktop_act", { action = { text = "hi" } }) == "Typing") end)
test("describe key -> Pressing keys", function() assert(D("mcp__deskdive__desktop_act", { action = { key = {} } }) == "Pressing keys") end)
test("describe scroll -> Scrolling", function() assert(D("mcp__deskdive__desktop_act", { action = { scroll = {} } }) == "Scrolling") end)
test("describe desktop_observe -> Looking at the screen", function() assert(D("mcp__deskdive__desktop_observe", {}) == "Looking at the screen") end)
test("describe session_resume -> Resuming DeskDive", function() assert(D("mcp__deskdive__session_resume", {}) == "Resuming DeskDive") end)
test("describe session_status -> nil", function() assert(D("mcp__deskdive__session_status", {}) == nil) end)
test("describe ToolSearch -> nil", function() assert(D("ToolSearch", {}) == nil) end)
test("describe desktop_act with nil input -> Working…", function() assert(D("mcp__deskdive__desktop_act", nil) == "Working…") end)

test("assistant line whose only tool_use is session_status -> ignore", function()
  local line = '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"mcp__deskdive__session_status","input":{}}]}}'
  assert(stream.parse(line).kind == "ignore")
end)

test("parse reads input from the tool_use block", function()
  local line = '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"mcp__deskdive__desktop_act","input":{"update":{"semantic_action":{"intent":"launch_app","target":"Google Chrome"}}}}]}}'
  assert(stream.parse(line).text == "Opening Google Chrome")
end)

-- Outcome protocol: the final message starts with a STATUS line.
local function result_line(text, extra)
  return '{"type":"result","is_error":false,"subtype":"success","session_id":"abc-123","result":' .. string.format("%q", text):gsub("\\\n", "\\n") .. (extra or "") .. "}"
end

test("STATUS: DONE is stripped and reported as done, with session id", function()
  local r = stream.parse(result_line("STATUS: DONE\nChrome is open"))
  assert(r.kind == "result" and r.outcome == "done", tostring(r.outcome))
  assert(r.text == "Chrome is open", r.text)
  assert(r.session_id == "abc-123")
end)

test("STATUS: NEEDS_INPUT is reported so the panel can ask the user", function()
  local r = stream.parse(result_line("STATUS: NEEDS_INPUT\nWhich account should I use?"))
  assert(r.outcome == "needs_input" and r.text == "Which account should I use?", r.text)
end)

test("STATUS: INCOMPLETE is reported", function()
  local r = stream.parse(result_line("STATUS: INCOMPLETE\nStopped at the login page"))
  assert(r.outcome == "incomplete" and r.text == "Stopped at the login page")
end)

test("no STATUS marker counts as incomplete, never as silently done", function()
  local r = stream.parse(result_line("All good"))
  assert(r.outcome == "incomplete" and r.text == "All good")
end)

test("hitting the turn limit is incomplete even if the text claims DONE", function()
  local line = '{"type":"result","is_error":false,"subtype":"error_max_turns","session_id":"s","result":"STATUS: DONE\\nok"}'
  assert(stream.parse(line).outcome == "incomplete")
end)

test("error result keeps the session id so it can be resumed", function()
  local r = stream.parse('{"type":"result","is_error":true,"session_id":"s9","result":"boom"}')
  assert(r.kind == "error" and r.session_id == "s9")
end)
