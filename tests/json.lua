-- Minimal JSON decoder for tests only (Hammerspoon uses hs.json in production).
local M = {}
local function skip(s, i) return s:find("%S", i) or #s + 1 end
local value
local function str(s, i)
  local out, j = {}, i + 1
  while true do
    local c = s:sub(j, j)
    if c == '"' then return table.concat(out), j + 1 end
    if c == "\\" then
      local n = s:sub(j + 1, j + 1)
      local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f" }
      if n == "u" then out[#out + 1] = utf8.char(tonumber(s:sub(j + 2, j + 5), 16)); j = j + 6
      else out[#out + 1] = map[n] or n; j = j + 2 end
    elseif c == "" then error("unterminated string")
    else out[#out + 1] = c; j = j + 1 end
  end
end
function value(s, i)
  i = skip(s, i)
  local c = s:sub(i, i)
  if c == "{" then
    local t = {}; i = skip(s, i + 1)
    if s:sub(i, i) == "}" then return t, i + 1 end
    while true do
      local k; k, i = str(s, skip(s, i)); i = skip(s, i)
      assert(s:sub(i, i) == ":", "expected :"); t[k], i = value(s, i + 1); i = skip(s, i)
      local d = s:sub(i, i); i = i + 1
      if d == "}" then return t, i end
      assert(d == ",", "expected ,")
    end
  elseif c == "[" then
    local t = {}; i = skip(s, i + 1)
    if s:sub(i, i) == "]" then return t, i + 1 end
    while true do
      t[#t + 1], i = value(s, i); i = skip(s, i)
      local d = s:sub(i, i); i = i + 1
      if d == "]" then return t, i end
      assert(d == ",", "expected ,")
    end
  elseif c == '"' then return str(s, i)
  elseif s:sub(i, i + 3) == "true" then return true, i + 4
  elseif s:sub(i, i + 4) == "false" then return false, i + 5
  elseif s:sub(i, i + 3) == "null" then return nil, i + 4
  else
    local n = s:match("^-?%d+%.?%d*[eE]?[+-]?%d*", i)
    assert(n and #n > 0, "bad json at " .. i)
    return tonumber(n), i + #n
  end
end
function M.decode(s)
  local v, i = value(s, 1)
  assert(skip(s, i) > #s, "trailing garbage")
  return v
end
return M
