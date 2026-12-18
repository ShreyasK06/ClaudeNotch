-- Parses one line of `claude -p --output-format stream-json` into a UI event.
local M = {}

-- Injected: hs.json.decode in Hammerspoon, a test decoder in tests.
-- Must return a table, or nil on invalid JSON.
M.decode = function() return nil end

local ACTION_WORDS = {
  click = "Clicking", text = "Typing", key = "Pressing keys", scroll = "Scrolling",
  drag = "Dragging", move = "Moving the mouse", wait = "Waiting", inspect = "Inspecting",
}
local INTENT_WORDS = {
  launch_app = "Opening ", open_url = "Opening ", focus_window = "Switching to ",
  clipboard_paste = "Pasting ",
}

---Plain-words description of one tool call, or nil when it is not worth showing.
---@param name string
---@param input table?
---@return string?
function M.describe(name, input)
  local tool = name:match("^mcp__.-__(.+)$") or name
  if tool == "desktop_observe" then return "Looking at the screen" end
  if tool == "session_resume" then return "Resuming DeskDive" end
  if tool == "desktop_act" then
    local update = type(input) == "table" and input.update
    local sa = type(update) == "table" and update.semantic_action
    if type(sa) == "table" and INTENT_WORDS[sa.intent] then
      return INTENT_WORDS[sa.intent] .. tostring(sa.target or "")
    end
    local action = type(input) == "table" and input.action
    if type(action) == "table" then
      for key, word in pairs(ACTION_WORDS) do
        if action[key] ~= nil then return word end
      end
    end
    return "Working…"
  end
  if tool:match("^desktop_") or tool:match("^overlay_") then return "Working…" end
  return nil
end

local OUTCOMES = { DONE = "done", NEEDS_INPUT = "needs_input", INCOMPLETE = "incomplete" }

---Splits the leading "STATUS: X" line off the final message.
---A missing or unknown marker counts as "incomplete": never silently "done".
---@param text string
---@return "done"|"needs_input"|"incomplete" outcome, string body
function M.split_status(text)
  local word, rest = text:match("^%s*STATUS:%s*([%w_]+)[ \t]*\n?(.*)$")
  local outcome = word and OUTCOMES[word:upper()]
  if not outcome then return "incomplete", text end
  return outcome, (rest:gsub("^%s+", ""))
end

---@param line string
---@return {kind: "step"|"result"|"error"|"ignore", text: string?, outcome: string?, session_id: string?}
function M.parse(line)
  local ev = (line ~= "") and M.decode(line) or nil
  if type(ev) ~= "table" then return { kind = "ignore" } end

  if ev.type == "result" then
    local text = type(ev.result) == "string" and ev.result or ""
    local sid = type(ev.session_id) == "string" and ev.session_id or nil
    if ev.is_error then return { kind = "error", text = text, session_id = sid } end
    local outcome, body = M.split_status(text)
    -- Ran out of turns/budget: whatever the text claims, the work is not finished.
    if ev.subtype ~= nil and ev.subtype ~= "success" then outcome = "incomplete" end
    return { kind = "result", text = body, outcome = outcome, session_id = sid }
  end

  if ev.type == "assistant" and type(ev.message) == "table" and type(ev.message.content) == "table" then
    for _, block in ipairs(ev.message.content) do
      if type(block) == "table" and block.type == "tool_use" and type(block.name) == "string" then
        local text = M.describe(block.name, block.input)
        if text then return { kind = "step", text = text } end
      end
    end
  end

  return { kind = "ignore" }
end

return M
