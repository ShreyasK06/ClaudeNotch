-- Claude Hotkey: hotkey -> prompt -> headless claude + DeskDive, with menu-bar status and Stop.
local root = debug.getinfo(1, "S").source:match("^@(.*)/init%.lua$")
package.path = root .. "/?.lua;" .. package.path
for _, m in ipairs({ "stream", "runner", "menubar", "prompt" }) do package.loaded[m] = nil end

local stream, runner, menubar, prompt =
  require("stream"), require("runner"), require("menubar"), require("prompt")

local CLAUDE_PATH = "/opt/homebrew/bin/claude" -- resolved with `which claude`; Hammerspoon's PATH lacks Homebrew
local HOTKEY = { { "ctrl", "alt" }, "s" }       -- Task 4 spikes Fn+S

require("hs.ipc") -- lets `hs -c` drive Hammerspoon from a shell (used for verification)
stream.decode = hs.json.decode

local current -- live run handle, or nil

local bar = menubar.new(function() if current then current.stop() end end)

local function finish(code, stopped)
  current = nil
  bar.set_idle()
  if stopped then return end -- user stopped it: no notification
  if code ~= 0 then
    hs.notify.new({ title = "Claude failed", informativeText = "Exited with code " .. tostring(code) }):send()
  end
end

local function run(task)
  if runner.is_blank(task) then return end
  bar.set_running("Starting…")
  current = runner.start(task, CLAUDE_PATH, function(ev)
    if ev.kind == "step" then
      bar.push_step(ev.text)
    elseif ev.kind == "result" then
      bar.set_result(ev.text)
      hs.notify.new({ title = "Claude finished", informativeText = ev.text:sub(1, 200) }):send()
    elseif ev.kind == "error" then
      bar.set_result(ev.text)
      hs.notify.new({ title = "Claude failed", informativeText = ev.text:sub(1, 200) }):send()
    end
  end, finish)
end

hs.hotkey.bind(HOTKEY[1], HOTKEY[2], function()
  if current then
    hs.alert.show("Claude is still running. Stop it from the ● menu.")
    bar.popup()
    return
  end
  prompt.ask(run)
end)

hs.shutdownCallback = function() if current then current.stop() end end

hs.alert.show("Claude Hotkey loaded")

-- Exposed so `hs -c` can drive and inspect it during verification.
ClaudeHotkey = { run = run, bar = bar, current = function() return current end }
