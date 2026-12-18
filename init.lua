-- Claude Hotkey: hotkey -> prompt -> headless claude + DeskDive, with a live floating panel and Stop.
local root = debug.getinfo(1, "S").source:match("^@(.*)/init%.lua$")
package.path = root .. "/?.lua;" .. package.path
for _, m in ipairs({ "stream", "runner", "hudmodel", "hud", "prompt", "logstore", "logwindow" }) do package.loaded[m] = nil end

local stream, runner, hud_mod, prompt, logstore, logwindow =
  require("stream"), require("runner"), require("hud"), require("prompt"), require("logstore"), require("logwindow")

local CLAUDE_PATH = "/opt/homebrew/bin/claude" -- resolved with `which claude`; Hammerspoon's PATH lacks Homebrew
local HOTKEY = { { "ctrl", "alt" }, "s" }       -- Task 4 spikes Fn+S

require("hs.ipc") -- lets `hs -c` drive Hammerspoon from a shell (used for verification)
stream.decode = hs.json.decode

local LOG_DIR = os.getenv("HOME") .. "/.claude-hotkey/logs"
local KEEP_RUNS = 20
local store = logstore.new(LOG_DIR, os.time)
store:prune(KEEP_RUNS)
local logs = logwindow.new(store)

local current -- live run handle, or nil
local last_session -- session of the last run that needs the user; Ctrl+Option+R replies to it
local run_log -- log of the live run, or nil

local run -- defined below; reply() needs it

local function reply()
  if current then return hs.alert.show("Claude is still running.") end
  local sid = last_session
  if not sid then return hs.alert.show("Nothing to reply to") end
  prompt.ask(function(text) run(text, sid) end, "Your reply to Claude:")
end

local hud = hud_mod.new(function() if current then current.stop() end end, function() logs.open() end, reply)

-- Anything other than a verified DONE must be impossible to miss.
local function alert_user(title, text)
  hs.notify.new({ title = title, informativeText = text:sub(1, 200), soundName = "Glass", withdrawAfter = 0 }):send()
end

local function finish(code, stopped)
  current = nil
  if stopped then
    if run_log then run_log:finish("stopped", "Stopped by user"); run_log = nil end
    return hud.stop() -- user stopped it: no panel, no notification
  end
  if hud.view().status == "running" then -- exited without a result or error event
    -- No result event means we cannot say the task finished, even on exit code 0.
    local why = code ~= 0 and ("Failed (exit code " .. tostring(code) .. ")") or "Claude ended without a final answer"
    last_session = nil
    hud.finish(why, "incomplete")
    if run_log then run_log:finish("failed", why); run_log = nil end
    alert_user("Claude did not finish", why)
  end
  if run_log then run_log:finish("failed", "Ended without a result"); run_log = nil end
end

---@param task string the task, or the user's reply when session_id is given
---@param session_id string? continue that earlier session
function run(task, session_id)
  if runner.is_blank(task) then return end
  hud.start()
  hud.add_step(session_id and "Sending your reply…" or "Starting…")
  run_log = store:begin(session_id and ("↩ " .. task) or task)
  store:prune(KEEP_RUNS)
  last_session = nil
  current = runner.start(task, session_id, CLAUDE_PATH, function(ev)
    if ev.kind == "step" then
      hud.add_step(ev.text)
      if run_log then run_log:event("step", ev.text) end
    elseif ev.kind == "result" then
      hud.finish(ev.text, ev.outcome, ev.session_id)
      if run_log then run_log:finish(ev.outcome, ev.text); run_log = nil end
      if ev.outcome == "done" then
        hs.notify.new({ title = "Claude finished", informativeText = ev.text:sub(1, 200) }):send()
      else
        last_session = ev.session_id
        alert_user(ev.outcome == "needs_input" and "Claude needs your input" or "Claude did not finish", ev.text)
      end
    elseif ev.kind == "error" then
      last_session = ev.session_id
      hud.finish("Failed: " .. ev.text, "incomplete", ev.session_id)
      if run_log then run_log:finish("failed", ev.text); run_log = nil end
      alert_user("Claude failed", ev.text)
    end
  end, finish, function(line) if run_log then run_log:event("raw", line) end end)
end

hs.hotkey.bind({ "ctrl", "alt" }, "l", function() logs.open() end)
hs.hotkey.bind({ "ctrl", "alt" }, "r", reply)

hs.hotkey.bind(HOTKEY[1], HOTKEY[2], function()
  if current then
    hs.alert.show("Claude is still running. Use Stop on the panel.")
    return
  end
  prompt.ask(run)
end)

hs.shutdownCallback = function() if current then current.stop() end end

hs.alert.show("Claude Hotkey loaded")

-- Exposed so `hs -c` can drive and inspect it during verification.
ClaudeHotkey = { run = run, hud = hud, logs = logs, store = store, current = function() return current end }
