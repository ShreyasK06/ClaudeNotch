-- Large resizable log window (hs.webview). Shows one run at a time; follows the newest run live.
local logstore = require("logstore")
local M = {}

local function h(s)
  return (tostring(s):gsub("[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

---@param store table logstore instance
function M.new(store)
  local self = {}
  local web, refresher, current_id
  local follow_newest = true
  local last_html

  local function picker(ids, selected)
    local items = {}
    for _, id in ipairs(ids) do
      local r = store:read(id)
      local label = (r and r.task or id):gsub("%s+", " "):sub(1, 70)
      items[#items + 1] = string.format(
        '<a href="#" onclick="webkit.messageHandlers.pick.postMessage(\'%s\');return false" style="display:block;padding:3px 0;text-decoration:none;color:%s">%s</a>',
        id, id == selected and "#ffffff" or "#8fa3c0", h(label))
    end
    return '<div style="font:13px -apple-system;background:#101114;padding:10px 14px;border-bottom:1px solid #2a2c33;max-height:120px;overflow:auto">'
      .. '<b style="color:#9aa0aa">Runs</b>' .. table.concat(items) .. "</div>"
  end

  local function render()
    if not web then return end
    local ids = store:list()
    local run = follow_newest and ids[1] and store:read(ids[1]) or (current_id and store:read(current_id))
    if not run then
      return web:html('<html><body style="font:14px -apple-system;background:#16171b;color:#9aa0aa;margin:30px">No runs yet. Press Ctrl+Option+S to start one.</body></html>')
    end
    current_id = run.id
    local page = logstore.html(run)
    local bar = picker(ids, run.id)
    page = page:gsub("<body>", function() return "<body>" .. bar end, 1)
    if page ~= last_html then last_html = page; web:html(page) end
  end

  local function stop_refresh() if refresher then refresher:stop(); refresher = nil end end

  ---@param id string? run to show; nil follows the newest run
  function self.open(id)
    follow_newest = (id == nil)
    if id then current_id = id end
    if not web then
      local screen = hs.screen.mainScreen():frame()
      local rect = hs.geometry.rect(screen.x + screen.w * 0.15, screen.y + screen.h * 0.1, screen.w * 0.7, screen.h * 0.8)
      local uc = hs.webview.usercontent.new("pick")
      uc:setCallback(function(msg) follow_newest = false; current_id = msg.body; render() end)
      web = hs.webview.new(rect, {}, uc)
      web:windowStyle({ "titled", "closable", "resizable", "miniaturizable" })
      web:windowTitle("Claude Hotkey — logs")
      web:allowTextEntry(true)
      web:deleteOnClose(false)
    end
    last_html = nil
    render()
    web:show(); web:bringToFront()
    stop_refresh()
    refresher = hs.timer.doEvery(1, function()
      if not web or not web:hswindow() then return stop_refresh() end
      render()
    end)
  end

  function self.close() stop_refresh(); if web then web:hide() end end
  return self
end

return M
