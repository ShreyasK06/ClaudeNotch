-- Prompt box. Wispr Flow types into it like any text field.
local M = {}

---@param callback fun(text: string) called only if the user pressed Run
---@param message string? the question shown in the box
function M.ask(callback, message)
  hs.focus()
  local button, text = hs.dialog.textPrompt("Claude", message or "What should Claude do on your Mac?", "", "Run", "Cancel")
  if button == "Run" then callback(text) end
end

return M
