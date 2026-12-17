-- Claude Hotkey: hotkey -> prompt -> headless claude + DeskDive, with a live floating panel and Stop.
local root = debug.getinfo(1, "S").source:match("^@(.*)/init%.lua$")
package.path = root .. "/?.lua;" .. package.path
for _, m in ipairs({ "stream", "runner", "hudmodel", "hud", "prompt" }) do package.loaded[m] = nil end

local stream, runner, hud_mod, prompt =
  require("stream"), require("runner"), require("hud"), require("prompt")

local CLAUDE_PATH = "/opt/homebrew/bin/claude" -- resolved with `which claude`; Hammerspoon's PATH lacks Homebrew
local HOTKEY = { { "ctrl", "alt" }, "s" }       -- Task 4 spikes Fn+S

require("hs.ipc") -- lets `hs -c` drive Hammerspoon from a shell (used for verification)
stream.decode = hs.json.decode

local current -- live run handle, or nil

local hud = hud_mod.new(function() if current then current.stop() end end)

local function finish(code, stopped)
  current = nil
  if stopped then return hud.stop() end -- user stopped it: no panel, no notification
  if hud.view().status == "running" then -- exited without a result or error event
    if code ~= 0 then
      hud.finish("Failed (exit code " .. tostring(code) .. ")")
      hs.notify.new({ title = "Claude failed", informativeText = "Exited with code " .. tostring(code) }):send()
    else
      hud.finish(nil)
    end
  end
end

local function run(task)
  if runner.is_blank(task) then return end
  hud.start()
  hud.add_step("Starting…")
  current = runner.start(task, CLAUDE_PATH, function(ev)
    if ev.kind == "step" then
      hud.add_step(ev.text)
    elseif ev.kind == "result" then
      hud.finish(ev.text)
      hs.notify.new({ title = "Claude finished", informativeText = ev.text:sub(1, 200) }):send()
    elseif ev.kind == "error" then
      hud.finish("Failed: " .. ev.text)
      hs.notify.new({ title = "Claude failed", informativeText = ev.text:sub(1, 200) }):send()
    end
  end, finish)
end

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
ClaudeHotkey = { run = run, hud = hud, current = function() return current end }
