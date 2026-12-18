-- Builds the `claude -p` command and runs it as a child process (Hammerspoon only for start()).
local stream = require("stream")
local M = {}

local SYSTEM_PROMPT = "You are controlling the user's Mac through DeskDive. "
  .. "If a DeskDive call fails because the session is paused, call session_resume and retry. "
  .. "Keep the final answer short. "
  .. "Your final message MUST begin with exactly one status line, then the answer. "
  .. "'STATUS: DONE' only if you verified the task is fully complete on screen. "
  .. "'STATUS: NEEDS_INPUT' if you need a decision, login, permission or any answer from the user: "
  .. "ask the specific question right after the line, and never guess past a blocker. "
  .. "If your message asks the user anything or waits on them, it is NEEDS_INPUT, never DONE. "
  .. "'STATUS: INCOMPLETE' if you could not finish for any other reason: say what is done, what is not, and why."

---@param task string the task, or the user's follow-up reply when session_id is given
---@param session_id string? continue this earlier session instead of starting fresh
---@return string[] args  arguments after the claude executable (hs.task takes the path separately)
function M.build_args(task, session_id)
  local args = {
    "-p",
    "--output-format", "stream-json",
    "--verbose",
    "--allowedTools=mcp__deskdive__*",
    "--append-system-prompt", SYSTEM_PROMPT,
  }
  if session_id and session_id ~= "" then args[#args + 1] = "--resume"; args[#args + 1] = session_id end
  args[#args + 1] = "--"
  args[#args + 1] = task
  return args
end

---@param task string?
---@return boolean
function M.is_blank(task)
  return task == nil or task:match("^%s*$") ~= nil
end

---@param task string
---@param session_id string? resume this session (follow-up reply)
---@param claude_path string absolute path to the claude executable
---@param on_event fun(ev: table) receives stream.parse results (never "ignore")
---@param on_exit fun(code: integer, stopped: boolean)
---@param on_raw fun(line: string)? receives every complete output line, for the log
---@return {stop: fun()}
function M.start(task, session_id, claude_path, on_event, on_exit, on_raw)
  local stopped, buffer = false, ""

  local function feed(chunk)
    buffer = buffer .. chunk
    while true do
      local nl = buffer:find("\n", 1, true)
      if not nl then break end
      local line = buffer:sub(1, nl - 1)
      buffer = buffer:sub(nl + 1)
      if on_raw and line ~= "" then on_raw(line) end
      local ev = stream.parse(line)
      if ev.kind ~= "ignore" then on_event(ev) end
    end
  end

  local t = hs.task.new(claude_path, function(code)
    if buffer ~= "" then feed("\n") end -- flush a final unterminated line
    on_exit(code, stopped)
  end, function(_, out)
    if out and out ~= "" then feed(out) end
    return true
  end, M.build_args(task, session_id))

  local env = t:environment()
  env.PATH = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:" .. (env.PATH or "")
  t:setEnvironment(env)
  t:start()

  return {
    stop = function()
      stopped = true
      if t:isRunning() then t:terminate() end
    end,
  }
end

return M
