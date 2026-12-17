-- Parses one line of `claude -p --output-format stream-json` into a UI event.
local M = {}

-- Injected: hs.json.decode in Hammerspoon, a test decoder in tests.
-- Must return a table, or nil on invalid JSON.
M.decode = function() return nil end

-- "mcp__deskdive__desktop_act" -> "deskdive: desktop_act"
local function label(name)
  local server, tool = name:match("^mcp__(.-)__(.+)$")
  if server then return server .. ": " .. tool end
  return name
end

---@param line string
---@return {kind: "step"|"result"|"error"|"ignore", text: string?}
function M.parse(line)
  local ev = (line ~= "") and M.decode(line) or nil
  if type(ev) ~= "table" then return { kind = "ignore" } end

  if ev.type == "result" then
    local text = type(ev.result) == "string" and ev.result or ""
    return { kind = ev.is_error and "error" or "result", text = text }
  end

  if ev.type == "assistant" and type(ev.message) == "table" and type(ev.message.content) == "table" then
    for _, block in ipairs(ev.message.content) do
      if type(block) == "table" and block.type == "tool_use" and type(block.name) == "string" then
        return { kind = "step", text = label(block.name) }
      end
    end
  end

  return { kind = "ignore" }
end

return M
