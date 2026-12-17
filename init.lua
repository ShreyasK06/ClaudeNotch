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
local run_log -- log of the live run, or nil

local hud = hud_mod.new(function() if current then current.stop() end end, function() logs.open() end)

local function finish(code, stopped)
  current = nil
  if stopped then
    if run_log then run_log:finish("stopped", "Stopped by user"); run_log = nil end
    return hud.stop() -- user stopped it: no panel, no notification
  end
  if hud.view().status == "running" then -- exited without a result or error event
    if code ~= 0 then
      hud.finish("Failed (exit code " .. tostring(code) .. ")")
      if run_log then run_log:finish("failed", "Exited with code " .. tostring(code)); run_log = nil end
      hs.notify.new({ title = "Claude failed", informativeText = "Exited with code " .. tostring(code) }):send()
    else
      hud.finish(nil)
      if run_log then run_log:finish("done", ""); run_log = nil end
    end
  end
  if run_log then run_log:finish("failed", "Ended without a result"); run_log = nil end
end

local function run(task)
  if runner.is_blank(task) then return end
  hud.start()
  hud.add_step("Starting…")
  run_log = store:begin(task)
  store:prune(KEEP_RUNS)
  current = runner.start(task, CLAUDE_PATH, function(ev)
    if ev.kind == "step" then
      hud.add_step(ev.text)
      if run_log then run_log:event("step", ev.text) end
    elseif ev.kind == "result" then
      hud.finish(ev.text)
      if run_log then run_log:finish("done", ev.text); run_log = nil end
      hs.notify.new({ title = "Claude finished", informativeText = ev.text:sub(1, 200) }):send()
    elseif ev.kind == "error" then
      hud.finish("Failed: " .. ev.text)
      if run_log then run_log:finish("failed", ev.text); run_log = nil end
      hs.notify.new({ title = "Claude failed", informativeText = ev.text:sub(1, 200) }):send()
    end
  end, finish, function(line) if run_log then run_log:event("raw", line) end end)
end

hs.hotkey.bind({ "ctrl", "alt" }, "l", function() logs.open() end)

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
