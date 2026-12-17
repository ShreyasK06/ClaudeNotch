-- Menu-bar view: idle/running icon, last steps, final answer, Stop.
local M = {}
local MAX_STEPS = 10

---@param on_stop fun()
function M.new(on_stop)
  local item = hs.menubar.new()
  local state = { running = false, steps = {}, result = nil }
  local self = {}

  local function render()
    item:setTitle(state.running and "●" or "◦")
  end

  item:setMenu(function()
    local menu = {}
    if state.running then
      menu[#menu + 1] = { title = "Stop", fn = on_stop }
      menu[#menu + 1] = { title = "-" }
    end
    for i = #state.steps, 1, -1 do
      menu[#menu + 1] = { title = state.steps[i], disabled = true }
    end
    if state.result then
      menu[#menu + 1] = { title = "-" }
      menu[#menu + 1] = { title = "Result: " .. state.result:sub(1, 200), disabled = true }
    end
    if #menu == 0 then menu[1] = { title = "Idle", disabled = true } end
    return menu
  end)

  function self.set_idle() state.running = false; render() end
  function self.set_running(label)
    state = { running = true, steps = { label }, result = nil }
    render()
  end
  function self.push_step(text)
    state.steps[#state.steps + 1] = text
    if #state.steps > MAX_STEPS then table.remove(state.steps, 1) end
  end
  function self.set_result(text) state.result = text end
  function self.is_running() return state.running end
  function self.snapshot() return { running = state.running, steps = state.steps, result = state.result } end
  function self.popup() item:popupMenu(hs.mouse.absolutePosition()) end

  render()
  return self
end

return M
