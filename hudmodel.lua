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
  ---@param outcome "done"|"needs_input"|"incomplete"|nil  anything but done/nil needs the user's attention
  ---@param session_id string? lets the user reply to this run
  function self:finish(text, outcome, session_id)
    local attention = outcome == "needs_input" or outcome == "incomplete"
    state.status = attention and "attention" or "done"
    state.outcome = outcome
    state.session_id = session_id
    state.result = (text and text ~= "") and text or (attention and "Claude stopped without saying why" or "Done")
  end

  function self:stop()
    state = { visible = false, status = "running", lines = {}, result = nil }
  end

  ---@return {visible: boolean, status: "running"|"done"|"attention", lines: string[], result: string?, outcome: string?, session_id: string?}
  function self:view()
    local lines = {}
    for i, l in ipairs(state.lines) do lines[i] = l end
    return { visible = state.visible, status = state.status, lines = lines, result = state.result,
      outcome = state.outcome, session_id = state.session_id }
  end

  return self
end

return M
