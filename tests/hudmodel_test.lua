package.path = "./?.lua;" .. package.path
local hudmodel = require("hudmodel")

local function test(name, fn) fn(); print("ok - " .. name) end

test("start makes the panel visible and running with no lines", function()
  local m = hudmodel.new(); m:start()
  local v = m:view()
  assert(v.visible == true and v.status == "running" and #v.lines == 0 and v.result == nil)
end)

test("not visible before start", function()
  assert(hudmodel.new():view().visible == false)
end)

test("add_step keeps only the last 6 lines", function()
  local m = hudmodel.new(); m:start()
  for i = 1, 9 do m:add_step("step " .. i) end
  local v = m:view()
  assert(#v.lines == 6 and v.lines[1] == "step 4" and v.lines[6] == "step 9")
end)

test("finish with empty text gives done and result 'Done'", function()
  local m = hudmodel.new(); m:start(); m:finish("")
  local v = m:view()
  assert(v.status == "done" and v.result == "Done" and v.visible == true)
end)

test("finish with nil text gives result 'Done'", function()
  local m = hudmodel.new(); m:start(); m:finish(nil)
  assert(m:view().result == "Done")
end)

test("finish keeps the answer text", function()
  local m = hudmodel.new(); m:start(); m:finish("Chrome is open")
  assert(m:view().result == "Chrome is open")
end)

test("stop hides the panel and does not show a finished state", function()
  local m = hudmodel.new(); m:start(); m:add_step("x"); m:stop()
  local v = m:view()
  assert(v.visible == false and v.result == nil)
end)

test("start after finish clears old lines and result", function()
  local m = hudmodel.new(); m:start(); m:add_step("old"); m:finish("old answer"); m:start()
  local v = m:view()
  assert(#v.lines == 0 and v.result == nil and v.status == "running")
end)
