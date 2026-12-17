package.path = "./?.lua;" .. package.path
local json = require("tests.json")
local stream = require("stream")
stream.decode = function(s) local ok, v = pcall(json.decode, s); if ok then return v end end

local function test(name, fn) fn(); print("ok - " .. name) end

test("assistant tool_use line -> step 'deskdive: desktop_act'", function()
  local line = '{"type":"assistant","message":{"content":[{"type":"text","text":"hi"},{"type":"tool_use","name":"mcp__deskdive__desktop_act","input":{}}]}}'
  local r = stream.parse(line)
  assert(r.kind == "step", r.kind)
  assert(r.text == "deskdive: desktop_act", r.text)
end)

test("result line -> result with text", function()
  local r = stream.parse('{"type":"result","is_error":false,"result":"Chrome is open"}')
  assert(r.kind == "result" and r.text == "Chrome is open")
end)

test("result with is_error -> error", function()
  local r = stream.parse('{"type":"result","is_error":true,"result":"boom"}')
  assert(r.kind == "error" and r.text == "boom")
end)

test("non-JSON line -> ignore", function()
  assert(stream.parse("not json at all").kind == "ignore")
end)

test("empty string -> ignore", function()
  assert(stream.parse("").kind == "ignore")
end)

test("assistant text-only line -> ignore", function()
  local r = stream.parse('{"type":"assistant","message":{"content":[{"type":"text","text":"thinking"}]}}')
  assert(r.kind == "ignore")
end)
