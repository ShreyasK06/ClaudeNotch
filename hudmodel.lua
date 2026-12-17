-- Pure state for the live panel; hud.lua renders it.
local M = {}
local MAX_LINES = 6

---@return table model
function M.new()
  local self = {}
  local state = { visible = false, status = "running", lines = {}, result = nil }

  function self:start()
    state = { visible = true, status = "running", lines = {}, result = nil }
  end

  ---@param text string
  function self:add_step(text)
    state.lines[#state.lines + 1] = text
    if #state.lines > MAX_LINES then table.remove(state.lines, 1) end
  end

  ---@param text string?
  function self:finish(text)
    state.status = "done"
    state.result = (text and text ~= "") and text or "Done"
  end

  function self:stop()
    state = { visible = false, status = "running", lines = {}, result = nil }
  end

  ---@return {visible: boolean, status: "running"|"done", lines: string[], result: string?}
  function self:view()
    local lines = {}
    for i, l in ipairs(state.lines) do lines[i] = l end
    return { visible = state.visible, status = state.status, lines = lines, result = state.result }
  end

  return self
end

return M
