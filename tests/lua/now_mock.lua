-- NS.Now (Now.lua) and the level-up line (Alerts.lua) against the shared stand-in client, on the synthetic data of
-- fixtures_logic.lua, then once on the real shipped data. (The Now page, PageNow.lua, and the Settings cards,
-- PageSettings.lua, went with the old window on 2026-11-18: their checks went with them.)
--   luajit tests/lua/now_mock.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local F = dofile(here .. "fixtures_logic.lua")
local out = function(text) io.stdout:write(text, "\n") end

local t = { n = 0, fails = 0 }
local function ok(cond, name)
  t.n = t.n + 1
  if not cond then t.fails = t.fails + 1; out("FAIL: " .. tostring(name)) end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function has(list, x) for _, v in ipairs(list or {}) do if v == x then return true end end return false end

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

-- ============================================================ 1. the logic alone (fixtures)
local NS = F.load(dir, { "Rules", "Xp", "Labels", "Chains", "Model", "Now" })
local Now, R, X = NS.Now, NS.Rules, NS.Xp
local env = F.env()
local function brute(e, zoneKey, wanted)
  local outIds = {}
  for _, id in ipairs(NS.DB.zone(zoneKey).quests) do
    local q = NS.DB.quest(id, e.side)
    if R.state(q, e) == wanted then outIds[#outIds + 1] = id end
  end
  return outIds
end

local h = Now.here(env)
eq(h.zoneKey, "m1411", "Here: the zone the character stands in")
ok(has(h.ready, 104), "Here: 104 is ready to turn in")
ok(has(h.active, 105), "Here: 105 is in the log")
ok(has(h.soon, 116), "Here: 116 (level 22 needed, at 20, Soon window 3) is soon")
ok(not has(h.can, 117), "Here: 117 (level 30 needed) is not listed")
ok(not has(h.can, 106) and not has(h.can, 300), "Here: quests of another zone are not listed")
ok(has(h.can, 155), "Here: a quest that starts here and belongs elsewhere is listed")
local open = brute(env, "m1411", "open")
local startsHere = {}
for _, id in ipairs(NS.DB.zone("m1411").startsHere) do
  if R.state(NS.DB.quest(id, "H"), env) == "open" then startsHere[#startsHere + 1] = id end
end
eq(#h.can, #open + #startsHere, "Here: can take = every open quest of the zone and of those starting there")
for i = 2, #h.can do
  local a, b = NS.DB.quest(h.can[i - 1], "H"), NS.DB.quest(h.can[i], "H")
  if a.level > b.level then ok(false, "Here: can take is sorted by level") break end
end
local cave = Now.here(F.env({ map = 1500 }))
eq(cave.zoneKey, "m1411", "Here: a sub-map (a cave) belongs to its zone")
local nowhere = Now.here(F.env({ map = F.NIL }))
eq(nowhere.zoneKey, nil, "Here: where you stand not known")
eq(#nowhere.can + #nowhere.ready, 0, "Here: nothing listed when the zone is not known")
-- slices
local acc, nxt, slices = nil, 1, 0
repeat acc, nxt = Now.here(env, nxt, 4, acc); slices = slices + 1 until not nxt
ok(slices > 3, "Here in slices of 4 (" .. slices .. ")")
eq(#acc.can, #h.can, "Here in slices = Here whole")

-- At your level
local rows = Now.atLevel(env)
ok(#rows >= 1, "At your level: zones listed (" .. #rows .. ")")
for _, z in ipairs(rows) do
  local want, xp, est = 0, 0, false
  for _, id in ipairs(NS.DB.zone(z.zoneKey).quests) do
    local q = NS.DB.quest(id, "H")
    if R.state(q, env) == "open" and R.isGrey(q, env) ~= true then
      want = want + 1
      local x, e = X.at(q, env.level)
      if x then xp = xp + x end
      if e then est = true end
    end
  end
  eq(z.n, want, "At your level: " .. z.zoneKey .. " count = open and not grey")
  eq(z.xp, xp, "At your level: " .. z.zoneKey .. " XP = the sum of Xp.at")
  eq(z.estimate, est, "At your level: " .. z.zoneKey .. " estimate flag")
  ok(z.name and z.name ~= "", "At your level: the zone has a name")
end
for i = 2, #rows do ok(rows[i - 1].n >= rows[i].n, "At your level: sorted by count") end
-- each entry says its kind; categories are marked (the page lists real places first)
local low = Now.atLevel(F.env({ level = 8 }))
local kinds = {}
for _, z in ipairs(low) do
  local zk = NS.DB.zone(z.zoneKey).kind
  eq(z.kind, zk, "At your level: " .. z.zoneKey .. " carries its kind")
  eq(z.category, zk == "category", "At your level: " .. z.zoneKey .. " category flag")
  kinds[z.kind] = true
end
ok(kinds.zone and kinds.category and kinds.dungeon, "At your level at 8: zones, a dungeon and a category are listed")
local m1411
for _, z in ipairs(rows) do if z.zoneKey == "m1411" then m1411 = z end end
ok(m1411 and m1411.minLevel and m1411.maxLevel and m1411.minLevel <= m1411.maxLevel, "At your level: a level range")
local grey0 = 0
for _, z in ipairs(Now.atLevel(F.env({ trivial = F.NIL }))) do grey0 = grey0 + z.n end
local grey1 = 0
for _, z in ipairs(rows) do grey1 = grey1 + z.n end
ok(grey0 > grey1, "At your level: with no grey range from the game nothing is taken as grey (" .. grey0 .. " > " .. grey1 .. ")")
local hidden = Now.atLevel(F.env({ mark = { [101] = "ignore" }, level = 6 }), nil, nil, nil, { hideIgnored = true })
local shown = Now.atLevel(F.env({ mark = { [101] = "ignore" }, level = 6 }))
local function idsOf(list) local s = {} for _, z in ipairs(list) do for _, id in ipairs(z.ids) do s[id] = true end end return s end
ok(idsOf(shown)[101] and not idsOf(hidden)[101], "At your level: Hide ignored leaves out a quest marked ignore")
acc, nxt, slices = nil, 1, 0
local most = 0
repeat
  local before = acc and acc.judged or 0
  local res
  res, nxt = Now.atLevel(env, nxt, 7, acc)
  if nxt then acc = res end
  local judged = (nxt and res.judged or res.judged) - before
  if judged > most then most = judged end
  slices = slices + 1
  if not nxt then acc = res end
until not nxt
ok(slices > 5 and most <= 7, "At your level in slices of 7: " .. slices .. " slices, at most " .. most)
eq(#acc, #rows, "At your level in slices = whole")
for i, z in ipairs(rows) do eq(acc[i] and acc[i].n, z.n, "slice result row " .. i) end

-- level up: quests that open
local function bruteOpened(a, b)
  local n = 0
  for _, id in ipairs(NS.DB.questIds()) do
    local q = NS.DB.quest(id, "H")
    if R.state(q, b) == "open" and R.state(q, a) ~= "open" then n = n + 1 end
  end
  return n
end
for _, lv in ipairs({ { 7, 8 }, { 19, 20 }, { 21, 22 }, { 29, 30 }, { 40, 41 } }) do
  local a, b = Now.levelEnv(env, lv[1]), Now.levelEnv(env, lv[2])
  local n = Now.opened(a, b)
  eq(n, bruteOpened(a, b), "opened at " .. lv[2] .. " = brute force")
  local acc2, nx, sl, n2 = nil, 1, 0, 0
  repeat n2, nx, acc2 = Now.opened(a, b, nx, 9, acc2); sl = sl + 1 until not nx
  eq(n2, n, "opened at " .. lv[2] .. " in slices of 9 (" .. sl .. " slices)")
end
ok(Now.opened(Now.levelEnv(env, 21), Now.levelEnv(env, 22)) >= 1, "level 22 opens a fixture quest")
eq(Now.opened(Now.levelEnv(env, 40), Now.levelEnv(env, 41)), 0, "level 41 opens nothing in the fixtures")
eq(Now.levelEnv(env, 33).level, 33, "levelEnv changes the level")
eq(env.level, 20, "levelEnv leaves the env as it was")

-- plain lines
local cols = Now.plainColumns({ zone = true })
local keys = {}
for _, c in ipairs(cols) do keys[#keys + 1] = c.key end
eq(table.concat(keys, ","), "quest,zone,level,needs,xp,rewards,labels,starts,state", "plain columns: the QuestTable keys")
local pr = Now.plainRows({ 101, 149 }, env, { zone = true })
eq(#pr, 2, "plain rows: one per quest")
eq(pr[1].quest, 101, "plain row: row.quest is the id")
eq(#pr[1].cols, #cols, "plain row: one cell per column")
ok(plain(pr[1].cols[1]):find("Clear the Camp", 1, true), "plain row: the quest's name")
ok(plain(pr[2].cols[6]):find("1g 23s 45c", 1, true), "plain row: rewards")
local pd = Now.plainDetail(101, env)
ok(#pd > 5 and plain(pd[1].left):find("Clear the Camp", 1, true), "plain details: the quest's lines")

-- ============================================================ 2. the stand-in client (no page)
local queue = {}
local function takeTimers(ns)
  queue = {}
  ns.after = function(_, fn) queue[#queue + 1] = fn return true end
end
local function frames(limit)
  local n = 0
  while #queue > 0 and n < (limit or 100000) do
    local now = queue
    queue = {}
    for _, fn in ipairs(now) do fn() end
    n = n + 1
  end
  return n
end

local UIFILES = { "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Now.lua", "Game.lua",
  "Counts.lua", "Alerts.lua" }
local function boot(opts)
  opts = opts or {}
  local S = client.install()
  S.completed = { 102, 110, 212 }
  S.log = { { header = true, title = "Dusty Plains" }, { id = 104, title = "Ready One", level = 10, complete = true },
    { id = 105, title = "Active One", level = 10 } }
  S.player.level = opts.level or 20
  S.maps[1426] = { name = "Snowy Peaks", mapType = 3, parent = 1415 }
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  _G.KoboldsCandleNS = {}
  local ns = _G.KoboldsCandleNS
  if opts.pre then opts.pre(ns) end
  local files = {}
  for _, f in ipairs(UIFILES) do if not (opts.skip and opts.skip[f]) then files[#files + 1] = f end end
  local DB = F.makeDB()
  DB.raceSet = function(id) return ({ [1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5, [6] = 6, [7] = 7, [8] = 8 })[id] end
  DB.classSet = function(id) return id end
  ns.DB = DB
  client.load(dir, files)
  ns = _G.KoboldsCandleNS
  ns.DB = DB
  client.login()
  takeTimers(ns)
  return ns, S
end

NS = boot()

-- ============================================================ 3. the level-up line
local A = NS.Alerts
ok(type(A) == "table", "Alerts loaded")
local function levelUp(level)
  client.state.player.level = level
  client.chat = {}
  client.fire("PLAYER_LEVEL_UP", level, 0, 0, 0, 0, 0, 0, 0, 0)
  return frames()
end
A.BUDGET = 20
local f22 = levelUp(22)
local want = Now.opened(Now.levelEnv(NS.env(), 21), Now.levelEnv(NS.env(), 22))
ok(want >= 1, "the fixture opens quests at 22 (" .. want .. ")")
local line = client.said("Level 22:")
ok(line ~= nil, "the level-up line is said")
ok(line and plain(line):find("Level 22: " .. want .. " more quest" .. (want == 1 and "" or "s") .. " open to you (/candle)", 1, true),
  "the level-up line reads as PLAN M4: " .. plain(line))
ok(A.slices > 1 and A.most <= 20, "the count ran over frames, at most the budget a frame (" .. A.slices .. " slices, most " .. A.most .. ")")
ok(f22 > 1, "the level-up frame did not count everything (" .. f22 .. " frames)")
eq(A.line(27, 5), "Level 27: 5 more quests open to you (/candle)", "the line of PLAN M4 word for word")
eq(A.line(9, 1), "Level 9: 1 more quest open to you (/candle)", "one quest: singular")
-- nothing opens: nothing said
client.state.player.level = 40
NS.Game.changed()
client.fire("PLAYER_ENTERING_WORLD", false, true)
frames()
levelUp(41)
eq(client.said("Level 41"), nil, "nothing is said when no quest opens")
eq(A.last and A.last.n, 0, "the count was 0")
-- the setting off
NS.settings().levelUpLine = false
levelUp(23)
eq(client.said("Level 23"), nil, "the level-up line off: nothing said")
NS.settings().levelUpLine = true
-- nothing on a turn in
client.chat = {}
client.fire("QUEST_TURNED_IN", 101, 400, 0)
frames()
eq(client.said("more quest"), nil, "nothing is said on a turn in")
-- a jump from the last level seen (a fresh login at 20)
NS = boot()
A = NS.Alerts
client.fire("PLAYER_ENTERING_WORLD", false, true)
frames()
levelUp(22)
eq(A.last and A.last.from, 20, "two levels at once count from the level seen before")

-- Alerts without Core's timer: an OnUpdate frame runs the slices
NS = boot()
NS.after = function() return false end
client.state.player.level = 22
client.chat = {}
client.fire("PLAYER_LEVEL_UP", 22)
local driverRuns = 0
for _ = 1, 1000 do
  local any = false
  for _, fr in ipairs(client.frames) do
    if fr.scripts.OnUpdate then any = true; fr.scripts.OnUpdate(fr, 0.016) end
  end
  if not any then break end
  driverRuns = driverRuns + 1
end
ok(client.said("Level 22:") ~= nil, "without a timer the level-up line still comes (" .. driverRuns .. " frames)")

-- ============================================================ 6. the real data
local files = tocFiles({ "Now.lua", "Counts.lua", "Alerts.lua" })
client.install()
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "real data: the addon loads with M4's files: " .. tostring(err))
client.login()
NS = _G.KoboldsCandleNS
takeTimers(NS)
local real = NS.env()
ok(real and real.side == "H", "real data: the stand-in's Horde troll")
local t0 = os.clock()
local good, lrows = pcall(NS.Now.atLevel, real)
local secs = os.clock() - t0
ok(good and type(lrows) == "table" and #lrows >= 1, "real data: Now.atLevel completes (" .. tostring(good and #lrows or lrows) .. " zones)")
if good then
  local top = {}
  for i = 1, math.min(4, #lrows) do top[#top + 1] = lrows[i].name .. " " .. lrows[i].n end
  out(("  real data: At your level for the level 12 troll: %d zones in %.2f s (%s)"):format(#lrows, secs, table.concat(top, ", ")))
  local durotar = false
  for _, z in ipairs(lrows) do if z.zoneKey == "m1411" then durotar = true end end
  ok(durotar, "real data: Durotar is at the troll's level")
end
local acc3, nx3, sl3, most3 = nil, 1, 0, 0
repeat
  local before = acc3 and acc3.judged or 0
  local res
  res, nx3 = NS.Now.atLevel(real, nx3, 200, acc3)
  acc3 = res
  local j = res.judged - before
  if j > most3 then most3 = j end
  sl3 = sl3 + 1
until not nx3
ok(most3 <= 200, "real data: At your level in slices of 200 (" .. sl3 .. " slices, most " .. most3 .. ")")
eq(#acc3, good and #lrows or -1, "real data: sliced = whole")
local hh = NS.Now.here(real)
eq(hh.zoneKey, "m1411", "real data: Here is Durotar")
ok(#hh.can + #hh.active + #hh.ready + #hh.soon > 0, "real data: Here lists quests (" .. #hh.can .. " can take)")
local t1 = os.clock()
local nOpen = NS.Now.opened(NS.Now.levelEnv(real, 12), NS.Now.levelEnv(real, 13))
out(("  real data: level 13 opens %d quests for the troll (%.2f s whole)"):format(nOpen, os.clock() - t1))
client.state.player.level = 13
client.chat = {}
client.fire("PLAYER_LEVEL_UP", 13)
local nfr = frames()
ok(NS.Alerts.most <= 200, "real data: the level-up count judges at most 200 quests a frame (" .. NS.Alerts.most .. ", " .. nfr .. " frames)")
if nOpen > 0 then ok(client.said("Level 13: " .. nOpen) ~= nil, "real data: the level-up line") end
out(("now_mock: %d checks, %d failed"):format(t.n, t.fails))
os.exit(t.fails == 0 and 0 or 1)
