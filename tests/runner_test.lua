package.path = "./?.lua;" .. package.path
local runner = require("runner")

local function test(name, fn) fn(); print("ok - " .. name) end
local function has(args, v) for _, a in ipairs(args) do if a == v then return true end end return false end

test("build_args keeps task as one element even with quotes/$/newlines", function()
  local task = "say \"hi\" $HOME `ls`\nsecond 'line' -x"
  local args = runner.build_args(task)
  local n = 0
  for _, a in ipairs(args) do if a == task then n = n + 1 end end
  assert(n == 1, "task must appear exactly once, intact")
  assert(args[#args] == task, "task is the last element")
  assert(args[#args - 1] == "--", "task follows -- so a leading dash is not a flag")
end)

test("build_args includes -p, stream-json, --verbose and DeskDive-only tools", function()
  local args = runner.build_args("x")
  assert(has(args, "-p"))
  assert(has(args, "--verbose"))
  assert(has(args, "--output-format") and has(args, "stream-json"))
  assert(has(args, "--allowedTools=mcp__deskdive__*"), "equals form so the variadic flag cannot swallow the task")
end)

test("build_args appends a system prompt about resuming a paused DeskDive session", function()
  local args = runner.build_args("x")
  local found
  for i, a in ipairs(args) do
    if a == "--append-system-prompt" then found = args[i + 1] end
  end
  assert(found and found:find("session_resume", 1, true), "system prompt must mention session_resume")
end)

test("is_blank true for empty and whitespace-only", function()
  assert(runner.is_blank("") == true)
  assert(runner.is_blank("  \n\t") == true)
  assert(runner.is_blank(nil) == true)
  assert(runner.is_blank(" open chrome ") == false)
end)

test("build_args with a session id resumes it, before the -- separator", function()
  local args = runner.build_args("my answer", "sess-1")
  local at
  for i, a in ipairs(args) do if a == "--resume" then at = i end end
  assert(at and args[at + 1] == "sess-1", "--resume <id> present")
  assert(args[#args] == "my answer" and args[#args - 1] == "--")
  assert(at + 1 < #args - 1, "resume comes before --")
end)

test("build_args without a session id does not resume", function()
  assert(not has(runner.build_args("x"), "--resume"))
end)

test("system prompt requires a STATUS line and forbids guessing past a blocker", function()
  local args, p = runner.build_args("x"), nil
  for i, a in ipairs(args) do if a == "--append-system-prompt" then p = args[i + 1] end end
  for _, w in ipairs({ "STATUS: DONE", "STATUS: NEEDS_INPUT", "STATUS: INCOMPLETE" }) do
    assert(p:find(w, 1, true), "prompt mentions " .. w)
  end
end)

test("empty session id is treated as no session", function()
  assert(not has(runner.build_args("x", ""), "--resume"))
end)
