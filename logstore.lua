-- Per-run log files (plain text, one record per line) plus an HTML renderer for the log window.
local M = {}

local ESC = { ["\\"] = "\\\\", ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }
local UNESC = { n = "\n", t = "\t", r = "\r", ["\\"] = "\\" }
local function esc(s) return (tostring(s or ""):gsub("[\\\n\t\r]", ESC)) end
local function unesc(s) return (s:gsub("\\(.)", function(c) return UNESC[c] or c end)) end

local RAW_CAP = 4000 -- raw events can embed screenshots; keep only the start

local function shell_quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

---@param dir string  folder for log files (created if missing)
---@param now_fn fun(): number  clock, injected for tests
function M.new(dir, now_fn)
  os.execute("mkdir -p " .. shell_quote(dir))
  local self, seq = {}, 0

  local function path(id) return dir .. "/" .. id .. ".log" end

  function self:begin(task)
    seq = seq + 1
    local started = now_fn()
    local id = string.format("%012d-%04d", started, seq)
    local f = assert(io.open(path(id), "w"))
    f:write("T\t", esc(task), "\t", tostring(started), "\n"); f:flush()
    local run = { id = id }
    function run:event(kind, text)
      if kind == "raw" and #text > RAW_CAP then
        text = text:sub(1, RAW_CAP) .. string.format(" …[truncated %d chars]", #text - RAW_CAP)
      end
      f:write("E\t", tostring(now_fn()), "\t", kind, "\t", esc(text), "\n"); f:flush()
    end
    function run:finish(status, result)
      f:write("F\t", tostring(now_fn()), "\t", status, "\t", esc(result), "\n"); f:close()
    end
    return run
  end

  ---@return string[] ids newest first
  function self:list()
    local ids = {}
    local p = io.popen("ls " .. shell_quote(dir) .. " 2>/dev/null")
    if p then
      for name in p:lines() do local id = name:match("^(.+)%.log$"); if id then ids[#ids + 1] = id end end
      p:close()
    end
    table.sort(ids, function(a, b) return a > b end)
    return ids
  end

  ---@return table? run {id, task, started, status, result, entries}
  function self:read(id)
    local f = io.open(path(id), "r")
    if not f then return nil end
    local run = { id = id, status = "running", entries = {} }
    for line in f:lines() do
      local tag, a, b, c = line:match("^(%a)\t([^\t]*)\t?([^\t]*)\t?(.*)$")
      if tag == "T" then run.task, run.started = unesc(a), tonumber(b)
      elseif tag == "E" then run.entries[#run.entries + 1] = { ts = tonumber(a), kind = b, text = unesc(c) }
      elseif tag == "F" then run.status, run.result = b, unesc(c) end
    end
    f:close()
    return run
  end

  function self:prune(keep)
    local ids = self:list()
    for i = keep + 1, #ids do os.remove(path(ids[i])) end
  end

  return self
end

local function h(s)
  return (tostring(s or ""):gsub("[&<>\"]", { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;" }))
end

---@param run table from store:read
---@return string html
function M.html(run)
  local steps, raws = {}, {}
  for _, e in ipairs(run.entries) do
    if e.kind == "step" then steps[#steps + 1] = e elseif e.kind == "raw" then raws[#raws + 1] = e end
  end
  local out = {
    '<html><head><meta charset="utf-8"><style>',
    'body{font:14px -apple-system,sans-serif;background:#16171b;color:#e8e8ea;margin:20px;line-height:1.5}',
    'h2{margin:0 0 4px}.task{color:#9aa0aa;margin-bottom:14px;white-space:pre-wrap}',
    '.status{display:inline-block;padding:2px 10px;border-radius:10px;background:#2a2c33;font-size:12px}',
    '.done{background:#1f4d2e}.needs_input,.incomplete{background:#5a4a1a}.failed{background:#5a2323}.running{background:#4d4420}',
    'li{margin:4px 0}.ts{color:#7b8290;font-size:12px;margin-right:8px}',
    '.result{margin:14px 0;padding:10px 12px;background:#1d2a21;border-radius:8px;white-space:pre-wrap}',
    'pre{background:#101114;padding:10px;border-radius:8px;overflow:auto;font-size:12px;white-space:pre-wrap;word-break:break-all}',
    'summary{cursor:pointer;color:#9aa0aa;margin-top:14px}',
    '</style></head><body>',
    '<h2>Claude run <span class="status ', h(run.status), '">', h(run.status), '</span></h2>',
    '<div class="task">', h(run.task), '</div>',
    '<ol>',
  }
  for _, e in ipairs(steps) do
    out[#out + 1] = '<li><span class="ts">' .. h(os.date("%H:%M:%S", e.ts)) .. '</span>' .. h(e.text) .. '</li>'
  end
  out[#out + 1] = '</ol>'
  if run.result and run.result ~= "" then out[#out + 1] = '<div class="result">' .. h(run.result) .. '</div>' end
  out[#out + 1] = '<details><summary>Technical details (' .. #raws .. ' events)</summary>'
  for _, e in ipairs(raws) do out[#out + 1] = '<pre>' .. h(e.text) .. '</pre>' end
  out[#out + 1] = '</details></body></html>'
  return table.concat(out)
end

return M
