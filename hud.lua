-- Floating live panel (hs.canvas). Does not take focus. Renders hudmodel.
local hudmodel = require("hudmodel")
local M = {}

local WIDTH, MARGIN, TOP = 360, 16, 44
local LINE_H, PAD = 22, 14
local AUTO_HIDE_SECS = 10

---@param on_stop fun()
---@param on_details fun()? opens the big log window
---@param on_reply fun()? asks the user for a follow-up to a run that needs them
function M.new(on_stop, on_details, on_reply)
  local model = hudmodel.new()
  local self = {}
  local canvas, escape_key, timer
  local run_id, hovering = 0, false

  local function disarm() if timer then timer:stop(); timer = nil end end

  local function hide()
    disarm()
    hovering = false
    if canvas then canvas:hide() end
    if escape_key then escape_key:disable() end
  end

  local function arm_auto_hide()
    disarm()
    local mine = run_id
    timer = hs.timer.doAfter(AUTO_HIDE_SECS, function()
      timer = nil
      -- A newer run, or the mouse resting on the panel, keeps it open.
      if mine == run_id and not hovering then model:stop(); hide() end
    end)
  end

  local function text_el(str, y, size, color)
    return {
      type = "text", text = str, frame = { x = PAD, y = y, w = WIDTH - 2 * PAD - 70, h = LINE_H },
      textSize = size or 13, textColor = color or { white = 1, alpha = 0.92 },
      textFont = ".AppleSystemUIFont",
    }
  end

  local function render()
    local v = model:view()
    if not v.visible then return hide() end
    local attention = v.status == "attention"
    local result_rows = attention and 3 or 1
    local rows = #v.lines + (v.result and result_rows or 0) + (attention and 1 or 0)
    local height = PAD * 2 + 28 + rows * LINE_H
    local screen = hs.screen.mainScreen():frame()
    local frame = { x = screen.x + screen.w - WIDTH - MARGIN, y = screen.y + TOP, w = WIDTH, h = height }

    if not canvas then
      canvas = hs.canvas.new(frame)
      canvas:level(hs.canvas.windowLevels.floating)
      canvas:behavior({ "canJoinAllSpaces", "stationary" })
      canvas:mouseCallback(function(_, msg, id)
        if msg == "mouseEnter" then hovering = true
        elseif msg == "mouseExit" then
          hovering = false
          if model:view().status == "done" then arm_auto_hide() end -- attention never auto-hides
        elseif msg == "mouseUp" and id == "details" then
          if on_details then on_details() end
        elseif msg == "mouseUp" and id == "reply" then
          if on_reply then on_reply() end
        elseif msg == "mouseUp" and id == "button" then
          if model:view().status == "running" then on_stop() else model:stop(); hide() end
        end
      end)
    end
    canvas:frame(frame)

    local els = {
      { type = "rectangle", id = "bg", action = "fill", roundedRectRadii = { xRadius = 14, yRadius = 14 },
        fillColor = { red = 0.08, green = 0.08, blue = 0.1, alpha = 0.94 }, trackMouseEnterExit = true },
      text_el(v.status == "running" and "Claude is working…"
        or (attention and (v.outcome == "needs_input" and "Claude needs your input" or "Claude did NOT finish"))
        or "Claude finished", PAD, 14, attention and { red = 1, green = 0.75, blue = 0.3, alpha = 1 } or { white = 1 }),
      { type = "text", id = "button", text = v.status == "running" and "Stop" or "✕ Close", trackMouseUp = true,
        frame = { x = WIDTH - PAD - 64, y = PAD, w = 64, h = LINE_H },
        textSize = 13, textAlignment = "right", textFont = ".AppleSystemUIFont",
        textColor = v.status == "running" and { red = 1, green = 0.45, blue = 0.4, alpha = 1 } or { white = 1, alpha = 0.7 } },
    }
    if on_details then
      els[#els + 1] = { type = "text", id = "details", text = "Details", trackMouseUp = true,
        frame = { x = WIDTH - PAD - 64 - 70, y = PAD, w = 64, h = LINE_H },
        textSize = 13, textAlignment = "right", textFont = ".AppleSystemUIFont",
        textColor = { red = 0.5, green = 0.7, blue = 1, alpha = 1 } }
    end
    local y = PAD + 28
    for _, line in ipairs(v.lines) do els[#els + 1] = text_el("• " .. line, y); y = y + LINE_H end
    if v.result then
      local text = v.result:gsub("%s+", " ")
      if attention then
        els[#els + 1] = { type = "text", text = text:sub(1, 240), textSize = 13, textFont = ".AppleSystemUIFont",
          frame = { x = PAD, y = y, w = WIDTH - 2 * PAD, h = LINE_H * result_rows },
          textColor = { red = 1, green = 0.85, blue = 0.5, alpha = 1 } }
        y = y + LINE_H * result_rows
        if on_reply and v.session_id then
          els[#els + 1] = { type = "text", id = "reply", text = "↩ Reply (Ctrl+Option+R)", trackMouseUp = true,
            frame = { x = PAD, y = y, w = WIDTH - 2 * PAD, h = LINE_H }, textSize = 13, textFont = ".AppleSystemUIFont",
            textColor = { red = 0.5, green = 0.7, blue = 1, alpha = 1 } }
        end
      else
        els[#els + 1] = text_el(text:sub(1, 140), y, 13, { red = 0.55, green = 0.9, blue = 0.6, alpha = 1 })
      end
    end
    canvas:replaceElements(els)
    canvas:show()
    if not escape_key then
      escape_key = hs.hotkey.new({}, "escape", function() model:stop(); hide() end)
    end
    escape_key:enable()
  end

  function self.start() run_id = run_id + 1; disarm(); model:start(); render() end
  function self.add_step(text) model:add_step(text); render() end
  function self.finish(text, outcome, session_id)
    model:finish(text, outcome, session_id); render()
    if model:view().status == "done" then arm_auto_hide() else disarm() end -- unfinished work stays on screen until dismissed
  end
  function self.stop() run_id = run_id + 1; model:stop(); hide() end
  function self.view() return model:view() end

  return self
end

return M
