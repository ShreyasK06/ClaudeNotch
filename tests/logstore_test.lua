package.path = "./?.lua;" .. package.path
local logstore = require("logstore")

local function test(name, fn) fn(); print("ok - " .. name) end

local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p '" .. dir .. "'")
local clock = 1000
local function new_store() return logstore.new(dir, function() clock = clock + 1; return clock end) end

test("a finished run can be read back with task, steps, result and status", function()
  local s = new_store()
  local run = s:begin("open chrome")
  run:event("step", "Opening Google Chrome")
  run:event("raw", '{"type":"assistant"}')
  run:finish("done", "Chrome is open")
  local r = s:read(run.id)
  assert(r.task == "open chrome" and r.status == "done" and r.result == "Chrome is open")
  assert(#r.entries == 2 and r.entries[1].kind == "step" and r.entries[1].text == "Opening Google Chrome")
  assert(r.entries[2].kind == "raw")
end)

test("newlines, tabs and quotes in task and text survive the round trip", function()
  local s = new_store()
  local task = 'say "hi"\n\tsecond $HOME `x`'
  local run = s:begin(task)
  run:event("step", "line1\nline2\ttab")
  run:finish("done", "a\nb")
  local r = s:read(run.id)
  assert(r.task == task, r.task)
  assert(r.entries[1].text == "line1\nline2\ttab")
  assert(r.result == "a\nb")
end)

test("a run that never finished reads as running", function()
  local s = new_store()
  local run = s:begin("x")
  assert(s:read(run.id).status == "running")
end)

test("list returns newest first", function()
  local s = new_store()
  local a = s:begin("a"); a:finish("done", "")
  local b = s:begin("b"); b:finish("done", "")
  local ids = s:list()
  assert(ids[1] == b.id and ids[2] == a.id, "newest first")
end)

test("prune keeps only the newest N runs", function()
  local s = new_store()
  for i = 1, 25 do local r = s:begin("t" .. i); r:finish("done", "") end
  s:prune(20)
  assert(#s:list() == 20)
end)

test("read of an unknown id returns nil", function()
  assert(new_store():read("nope") == nil)
end)

test("html escapes task and result text", function()
  local html = logstore.html({ id = "1", task = "<script>alert(1)</script>", status = "done",
    result = "a & b", entries = { { ts = 1, kind = "step", text = "<b>x</b>" } } })
  assert(not html:find("<script>alert", 1, true), "task must be escaped")
  assert(html:find("&lt;script&gt;", 1, true))
  assert(html:find("a &amp; b", 1, true))
  assert(not html:find("<b>x</b>", 1, true))
end)

test("html shows steps in the main list and raw events under details", function()
  local html = logstore.html({ id = "1", task = "t", status = "done", result = "r",
    entries = { { ts = 1, kind = "step", text = "Opening Chrome" }, { ts = 2, kind = "raw", text = "RAWJSON" } } })
  assert(html:find("Opening Chrome", 1, true) and html:find("RAWJSON", 1, true))
  assert(html:find("<details", 1, true))
end)

test("raw events are capped so screenshots never fill the log", function()
  local s = new_store()
  local run = s:begin("x")
  run:event("raw", string.rep("A", 100000))
  run:finish("done", "")
  local text = s:read(run.id).entries[1].text
  assert(#text < 5000, "raw text must be capped, got " .. #text)
  assert(text:find("truncated", 1, true), "must say it was truncated")
end)

test("step text is not capped", function()
  local s = new_store()
  local run = s:begin("x")
  run:event("step", string.rep("B", 6000))
  run:finish("done", "")
  assert(#s:read(run.id).entries[1].text == 6000)
end)
