-- NS.Counts (Counts.lua) against the shared stand-in client: the synthetic data of fixtures_logic.lua first, then
-- the real shipped data. Pins: each zone's count equals Model.zoneCount; continent and overall figures are sums;
-- nil ("counting") until whole; at most Counts.BUDGET quests judged a frame; the cache holds until the env version
-- moves; another character has its own figures; the fallbacks when no timer or no frame exists.
--   luajit tests/lua/counts_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local F = dofile(here .. "fixtures_logic.lua")
local out = function(text) io.stdout:write(text, "\n") end   -- the stand-in takes over print

local t = { n = 0, fails = 0 }
local function ok(cond, name)
  t.n = t.n + 1
  if not cond then t.fails = t.fails + 1; out("FAIL: " .. tostring(name)) end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

local FIELDS = { "total", "done", "open", "active", "locked", "soon", "lost", "unknown", "never", "repeatable", "seasonal", "text", "lostText" }
local function sameCount(a, b, name)
  if not ok(type(a) == "table" and type(b) == "table", name .. ": both counts exist") then return end
  for _, f in ipairs(FIELDS) do eq(a[f], b[f], name .. "." .. f) end
end

-- the planned order of PLAN 5b, for files the .toc does not list yet
local PLANNED = { "Data", "DataChains.lua", "DB.lua", "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua",
  "Model.lua", "Now.lua", "Game.lua", "Goals.lua", "Counts.lua", "Collect.lua", "Survey.lua", "Alerts.lua", "Chat.lua",
  "CandleUI.lua", "CandleShell.lua", "CandleMap.lua", "Pins.lua", "QuestTable.lua", "PaneQuest.lua", "PageZones.lua",
  "PageNow.lua", "PageGoals.lua", "PageSearch.lua", "PageSettings.lua", "CandleEntry.lua" }
local function exists(name) local h = io.open(dir .. "/" .. name, "r"); if h then h:close() return true end return false end
local function tocFiles(want)
  local files, have = {}, {}
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line; have[line] = true end
  end
  f:close()
  local rank = {}
  for i, n in ipairs(PLANNED) do rank[n] = i end
  local function rankOf(n) if n:match("^Data") and not rank[n] then return 1 end return rank[n] or 99 end
  for _, n in ipairs(want) do
    if not have[n] and exists(n) then
      local at = #files + 1
      for i, m in ipairs(files) do if rankOf(m) > rankOf(n) then at = i break end end
      table.insert(files, at, n)
      have[n] = true
    end
  end
  return files
end

-- frames under our control: NS.after(0, fn) queues fn; one call of frame() runs what was queued for one frame
local queue = {}
local function takeTimers(NS)
  queue = {}
  NS.after = function(_, fn) queue[#queue + 1] = fn return true end
end
local function frame()
  local now = queue
  queue = {}
  for _, fn in ipairs(now) do fn() end
  return #now
end
local function frames(limit)
  local n = 0
  while #queue > 0 and n < (limit or 100000) do frame(); n = n + 1 end
  return n
end

-- ============================================================ synthetic data
local S = client.install()
S.completed = { 102, 110, 212 }
S.log = {
  { header = true, title = "Dusty Plains" },
  { id = 104, title = "Ready One", level = 10, complete = true },
  { id = 105, title = "Active One", level = 10 },
}
S.player.level = 20
S.maps[1426] = { name = "Snowy Peaks", mapType = 3, parent = 1415 }
S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
client.load(dir, { "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Now.lua", "Game.lua", "Counts.lua" })
local NS = _G.KoboldsCandleNS
local DB = F.makeDB()
DB.raceSet = function(id) return ({ [1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5, [6] = 6, [7] = 7, [8] = 8 })[id] end
DB.classSet = function(id) return id end
NS.DB = DB
client.login()
local C, M = NS.Counts, NS.Model
ok(type(C) == "table" and type(C.zone) == "function", "NS.Counts is loaded")
local env = NS.env()
ok(type(env) == "table" and env.side == "H" and env.level == 20, "the stand-in's character is read (Horde, level 20)")

takeTimers(NS)
C.reset()
C.BUDGET = 5
local changes, whole = 0, false
C.onChange(function(keys, w) changes = changes + 1; if w then whole = true end end)
eq(C.zone("m1411"), nil, "a zone not yet counted is nil (counting)")
eq(C.total(), nil, "the total is nil while counting")
ok(#queue == 1, "one slice is waiting for the next frame")
frame()
eq(C.total(), nil, "after one frame the total is still nil")
local n = frames()
ok(n > 3, "the pass took several frames at 5 quests a frame (" .. n .. ")")
ok(C.stats.most <= 5, "no frame judged more than the budget (" .. C.stats.most .. ")")
ok(whole and changes > 1, "onChange said when zones were finished and when the pass was whole")

local zones = DB.zones()
local sum = {}
for _, f in ipairs(FIELDS) do if f ~= "text" and f ~= "lostText" then sum[f] = 0 end end
for _, key in ipairs(zones) do
  local c = C.zone(key)
  local m = M.zoneCount(key, env)
  sameCount(c, m, "zone " .. key)
  for f in pairs(sum) do sum[f] = sum[f] + (m[f] or 0) end
end
local total = C.total()
ok(type(total) == "table", "the total is whole after the pass")
for f, v in pairs(sum) do eq(total and total[f], v, "total." .. f .. " = the sum of Model.zoneCount") end
eq(total and total.text, sum.done .. " / " .. sum.total, "total.text")

local k = C.continent(1414)
sameCount(k, M.zoneCount("m1411", env), "continent 1414 (Kalimdor) = its one zone")
sameCount(C.continent(1415), M.zoneCount("m1426", env), "continent 1415 = Snowy Peaks")
eq(C.continent(9999), nil, "a map with no zone under it has no figure")

local groups = C.groups()
local names = {}
for _, g in ipairs(groups) do names[#names + 1] = g.name; ok(g.count ~= nil, "group " .. g.name .. " is counted") end
local joined = table.concat(names, ",")
eq(joined, "Eastern Kingdoms,Kalimdor,Dungeons,Raids,Classes,Professions,Seasonal,Other",
  "groups: continents by name, then the Zones list's groups")

local lost = C.lost(nil)
local lostSet = {}
for _, id in ipairs(lost) do lostSet[id] = true end
eq(#lost, total.lost, "Counts.lost lists every quest locked out")
ok(lostSet[109] and lostSet[111], "the locked-out quests are named (Choice Left, Skipped Step)")
ok(not lostSet[106], "a quest for the other faction is not 'locked out' (it is never)")
eq(#C.lost("m1426"), M.zoneCount("m1426", env).lost, "lost of one zone")

local done0, all0 = C.progress()
eq(done0, #zones, "progress: every zone counted")
eq(all0, #zones, "progress: of every zone")

-- the cache: nothing is judged again until the env version moves
local judged = C.stats.judged
C.zone("m1411"); C.total(); C.groups()
eq(C.stats.judged, judged, "a counted figure is not judged again")
NS.Game.changed()
eq(C.zone("m1411"), nil, "a new env version: counting again")
frames()
sameCount(C.zone("m1411"), M.zoneCount("m1411", NS.env()), "counted again after the version moved")
ok(C.stats.judged > judged, "the second pass judged quests")

-- a zone asked for first is counted first
C.reset()
NS.Game.changed()
C.zone("s25")
frame()
ok(C.zone("s25") ~= nil, "a zone asked for is counted in the first frame")

-- another character: its own figures
NS.saved().chars["Alty-Stand In"] = { side = "A", race = 1, class = 8, level = 20, done = "102,110", doneN = 2, mark = {}, taxi = {} }
NS.Game.changed()
C.reset()
eq(C.zone("m1411", "Alty-Stand In"), nil, "another character's zone: counting")
frames()
local alt = NS.env("Alty-Stand In")
ok(type(alt) == "table" and alt.side == "A", "the saved character's env is Alliance")
sameCount(C.zone("m1411", "Alty-Stand In"), M.zoneCount("m1411", alt), "another character's count = Model.zoneCount")
sameCount(C.zone("m1426", "Alty-Stand In"), M.zoneCount("m1426", alt), "another character's Snowy Peaks")
C.zone("m1411"); frames()
ok(C.zone("m1411").text ~= C.zone("m1411", "Alty-Stand In").text, "the two characters' figures differ: "
  .. C.zone("m1411").text .. " and " .. C.zone("m1411", "Alty-Stand In").text)
-- the viewed character (NS.viewChar) is the default
NS.viewChar = function() return "Alty-Stand In" end
sameCount(C.zone("m1411"), M.zoneCount("m1411", alt), "no charKey = the character the window shows")
NS.viewChar = nil

-- no timer: an OnUpdate frame of ours runs the slices
C.reset()
NS.after = function() return false end
NS.Game.changed()
eq(C.total(), nil, "without a timer the total starts counting")
local driver
for _, f in ipairs(client.frames) do if f.scripts.OnUpdate then driver = f end end
ok(driver ~= nil, "an OnUpdate frame waits for the next frame")
local guard = 0
while driver and driver.scripts.OnUpdate and guard < 10000 do driver.scripts.OnUpdate(driver, 0.016); guard = guard + 1 end
ok(C.total() ~= nil, "the OnUpdate frame finished the pass (" .. guard .. " frames)")

-- no timer and no frame: everything is counted at once (a fresh Counts.lua: the OnUpdate frame above is kept)
_G.CreateFrame = nil
assert(loadfile(dir .. "/Counts.lua"))("KoboldsCandle", {})
C = NS.Counts
NS.Game.changed()
C.total()
ok(C.total() ~= nil, "with neither a timer nor a frame the pass runs whole at once")
sameCount(C.zone("m1426"), M.zoneCount("m1426", NS.env()), "and still equals Model.zoneCount")

-- without Labels the counters still count (no repeatable / seasonal split)
local labels = NS.Labels
NS.Labels = nil
takeTimers(NS)
C.reset()
NS.Game.changed()
C.total()
frames()
ok(C.total() ~= nil and C.total().repeatable == 0, "without NS.Labels: counted, nothing set apart")
NS.Labels = labels

-- ============================================================ the real data
local files = tocFiles({ "Now.lua", "Counts.lua" })
client.install()
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "the real addon files load: " .. tostring(err))
client.login()
NS = _G.KoboldsCandleNS
C, M = NS.Counts, NS.Model
ok(type(C) == "table" and type(NS.DB) == "table" and type(NS.DB.questIds) == "function", "real data and Counts loaded")
if C and NS.DB and NS.DB.questIds then
  takeTimers(NS)
  C.reset()
  C.BUDGET = 200
  local real = NS.env()
  local t0 = os.clock()
  local first = C.total()
  eq(first, nil, "real data: counting at first")
  local nf = frames()
  local secs = os.clock() - t0
  local tot = C.total()
  ok(type(tot) == "table", "real data: the full pass completes")
  ok(C.stats.most <= 200, "real data: no frame judged more than 200 quests (" .. C.stats.most .. ")")
  local keys = NS.DB.zones()
  local s2 = { total = 0, done = 0, lost = 0, repeatable = 0, seasonal = 0, never = 0 }
  local bad = 0
  for _, key in ipairs(keys) do
    local m = M.zoneCount(key, real)
    for f in pairs(s2) do s2[f] = s2[f] + m[f] end
    local c = C.zone(key)
    for _, f in ipairs(FIELDS) do if not c or c[f] ~= m[f] then bad = bad + 1 break end end
  end
  eq(bad, 0, "real data: every zone's count equals Model.zoneCount")
  for f, v in pairs(s2) do eq(tot and tot[f], v, "real data: total." .. f .. " = the sum over the zones") end
  local quests = #NS.DB.questIds()
  out(("  real data: %d zones, %d quests judged in %d frames (most %d a frame), %.2f s under LuaJIT; Horde troll %s, %d locked out, %d repeatable, %d seasonal")
    :format(#keys, C.stats.judged, nf, C.stats.most, secs, tot and tot.text or "?", tot and tot.lost or 0, tot and tot.repeatable or 0, tot and tot.seasonal or 0))
  local listed = 0
  -- the faction's own view of each zone (DB.zone(key, side)): a quest has one home per faction
  local side = (NS.env() or {}).side
  for _, key in ipairs(keys) do listed = listed + #(NS.DB.zone(key, side).quests or {}) end
  eq(C.stats.judged, listed, "real data: each zone's quests judged once in the pass (" .. quests .. " quests, "
    .. (listed - quests) .. " listed under two zones)")
  local kal = C.continent(1414)
  ok(kal ~= nil and kal.total > 0, "real data: Kalimdor (1414) has a figure: " .. tostring(kal and kal.text))
  local gs = C.groups()
  ok(#gs >= 3, "real data: groups for the summary (" .. #gs .. ")")
  -- 2026-12-13 (owner: only the dungeons and raids known in WoW Forever): without the Compendium part 9 raids, with it
  -- 3 (the six closed ones, Model.placeHidden by zone key, are in no group)
  local function raids()
    for _, g in ipairs(C.groups()) do if g.name == "Raids" then return g.keys end end
    return {}
  end
  eq(#raids(), 9, "real data, no Compendium part: 9 raids in Raids")
  local K = KoboldDB
  local keep, nParts = {}, #K.meta.parts
  for k in pairs(K) do keep[k] = true end
  if ok(dofile(here .. "kdb.lua").part("KoboldDB_Compendium"), "the Compendium part loads") then
    local r = raids()
    table.sort(r)
    eq(table.concat(r, ","), "d16597,d16871,m248", "with the part: Hyjal Summit, The Barrow Deeps, Onyxia's Lair")
    local seen = {}
    for _, g in ipairs(C.groups()) do for _, k in ipairs(g.keys) do seen[k] = true end end
    local gone = 0
    for _, k in ipairs({ "m166", "m232", "m233", "m247", "m287", "m320" }) do if not seen[k] then gone = gone + 1 end end
    eq(gone, 6, "the six closed raids are in no group")
  end
  for k in pairs(K) do if not keep[k] then K[k] = nil end end
  K.parts.Compendium = nil
  while #K.meta.parts > nParts do table.remove(K.meta.parts) end
end

out(("counts_mock: %d checks, %d failed"):format(t.n, t.fails))
os.exit(t.fails == 0 and 0 or 1)
