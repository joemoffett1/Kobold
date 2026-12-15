-- NS.Query (work item Q1) on the REAL shipped data through the stand-in client: a few fixed queries pinned by their
-- counts, cross-checked against Model.zoneCount and Rules.state, every label key the data carries known to the
-- query, and the time a whole pass takes under LuaJIT. The pinned counts move when the data is rebuilt: re-read
-- them from this test's output and update PIN below (they are the shipped data's, not game facts).
--   luajit tests/lua/query_mock.lua KoboldsCandle
local dir = arg[1] or "KoboldsCandle"
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end   -- the stand-in takes over print
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 25 then say("FAIL: " .. what) end
  end
end
local function eq(a, b, what) ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end

local files, hasQuery = {}, false
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then
    files[#files + 1] = line
    if line == "Query.lua" then hasQuery = true end
  end
end
f:close()
if not hasQuery then          -- before the .toc lists it: load it where it will go, after the other logic files
  for i, name in ipairs(files) do
    if name == "Now.lua" then table.insert(files, i + 1, "Query.lua"); break end
  end
end

client.install()
client.load(dir, files)
client.login()
local NS = _G.KoboldsCandleNS
local DB, Rules, Model, Query = NS.DB, NS.Rules, NS.Model, NS.Query
ok(type(Query) == "table" and type(Query.run) == "function", "Query loads in the stand-in game")
Query.strict = true

-- the stand-in's Horde troll (level 12), and an Alliance human of level 13 with nothing done (as real_mock builds it)
local horde = NS.env()
local alliance = {}
for k, v in pairs(horde) do alliance[k] = v end
alliance.side, alliance.race, alliance.raceIndex = "A", DB.raceSet(1), DB.raceSet(1)
alliance.class, alliance.classIndex = DB.classSet(1), DB.classSet(1)
alliance.level, alliance.done, alliance.log, alliance.mark = 13, {}, {}, {}

local all = DB.questIds()

-- ---------------------------------------------------------------- timing: a whole pass, step by step
local function timed(spec, env, budget)
  local t0 = os.clock()
  local job = Query.start(spec, env, { keep = true })
  local worst, steps, sortT = 0, 0, 0
  while true do
    local s0 = os.clock()
    local judging = job.pos <= #job.queue
    local done = job:step(budget)
    local dt = os.clock() - s0
    steps = steps + 1
    if judging then
      if dt > worst then worst = dt end
    else
      sortT = dt
    end
    if done then break end
  end
  return job, os.clock() - t0, worst, steps, sortT
end
local B = Query.BUDGET
local jobCold, tCold, worstCold, stepsCold = timed({}, alliance, B)
local jobAll, tAll, worstAll, stepsAll, sortAll = timed({ sort = { key = "xpNow", desc = true } }, alliance, B)
local _, tZone, worstZone = timed({ filters = { zone = "m1436" } }, alliance, B)
local _, tState, worstState = timed({ filters = { state = "open" } }, alliance, B)
local _, tText, worstText = timed({ filters = { text = "boar" } }, alliance, B)
local shownN = 0
for _, id in ipairs(all) do if not Model.notInGameHidden(id, alliance) then shownN = shownN + 1 end end
eq(#jobAll:rows(), shownN, "no filter: one row per quest that is in the game (P2-055: " .. (#all - shownN) .. " are not)")
eq(jobAll.stats.notInGame, #all - shownN, "... and the job counts the ones it left out")
eq(#jobCold.errors + #jobAll.errors, 0, "no rule failed on any quest")
for _, e in ipairs(jobAll.errors) do say("  error " .. e.id .. ": " .. e.error) end
ok(stepsAll == math.ceil(#all / B) + 1, "a pass is ceil(quests / budget) steps plus the sort (" .. stepsAll .. ")")
say(("  timing (LuaJIT, os.clock, %d quests, %d a step):"):format(#all, B))
say(("    first pass, nothing cached:  %.0f ms in %d steps, worst step %.1f ms"):format(tCold * 1000, stepsCold, worstCold * 1000))
say(("    whole pass, every row:       %.0f ms, worst step %.1f ms, sort step %.1f ms (%.3f ms a quest)")
  :format(tAll * 1000, worstAll * 1000, sortAll * 1000, tAll * 1000 / #all))
say(("    zone filter (Westfall):      %.0f ms, worst step %.1f ms"):format(tZone * 1000, worstZone * 1000))
say(("    state filter (Can take):     %.0f ms, worst step %.1f ms"):format(tState * 1000, worstState * 1000))
say(("    text filter (\"boar\"):        %.0f ms, worst step %.1f ms"):format(tText * 1000, worstText * 1000))

-- the chain memo inside a step gives exactly what Chains.of and Labels.of give outside it (the row's group); the
-- row's chain numbers are the quest page's (Chains.pos, M1-056)
local diff, pdiff = 0, 0
for _, r in ipairs(jobAll:rows()) do
  local c = NS.Chains.of(r.id, alliance.side)
  local a1 = r.group and (r.group.key .. r.group.index .. "/" .. r.group.count .. r.group.name) or ""
  local a2 = c and (c.key .. c.index .. "/" .. c.count .. c.name) or ""
  if a1 ~= a2 then diff = diff + 1 end
  local p = NS.Chains.pos(r.id, alliance)
  local b1 = r.chain and (r.chain.key .. r.chain.index .. "/" .. r.chain.count) or ""
  local b2 = p and (p.key .. p.index .. "/" .. p.count) or ""
  if b1 ~= b2 then pdiff = pdiff + 1 end
end
eq(diff, 0, "the chain group of every row equals Chains.of called outside a job")
eq(pdiff, 0, "the chain numbers of every row equal Chains.pos (the quest page's)")
local ldiff = 0
for i = 1, #jobAll:rows(), 7 do
  local r = jobAll:rows()[i]
  local l = NS.Labels.of(DB.quest(r.id, "A"), "A")
  local plain = {}
  for _, x in ipairs(r.labels) do if x.key ~= "hard" then plain[#plain + 1] = x end end
  if NS.Labels.text(plain) ~= NS.Labels.text(l) then ldiff = ldiff + 1 end
end
eq(ldiff, 0, "labels inside a job equal Labels.of outside it (every 7th quest)")

-- ---------------------------------------------------------------- every label key the data carries is a known one
local known = {}
for _, l in ipairs(Query.labels()) do known[l.key] = true end
local unknownKeys = {}
for _, r in ipairs(jobAll:rows()) do
  for k in pairs(r.labelKeys) do if not known[k] then unknownKeys[k] = true end end
end
local uk = {}
for k in pairs(unknownKeys) do uk[#uk + 1] = k end
eq(table.concat(uk, ","), "", "every label key on the real data is in Query.labels()")

-- every column gives text for every row
local bad = 0
for _, c in ipairs(Query.columns()) do
  for _, r in ipairs(jobAll:rows()) do
    local good, t = pcall(c.cell, r)
    local good2, s = pcall(c.sort, r)
    if not (good and type(t) == "string" and good2 and (s == nil or type(s) == "number" or type(s) == "string")) then
      bad = bad + 1
    end
  end
end
eq(bad, 0, "every column's cell and sort key for every real quest")
-- the sort by XP is in order, unknowns last
local rows, prev, nilSeen, outOfOrder = jobAll:rows(), math.huge, false, 0
for _, r in ipairs(rows) do
  if r.xp == nil then nilSeen = true
  elseif nilSeen or r.xp > prev then outOfOrder = outOfOrder + 1
  else prev = r.xp end
end
eq(outOfOrder, 0, "XP down: in order, quests without a figure last")

-- ---------------------------------------------------------------- fixed queries, pinned
local westfall = Model.findZone("Westfall", alliance)
eq(westfall, "m1436", "Westfall's zone key")
local function count(filters, env) local r = Query.run({ filters = filters }, env); return #r end
-- Since ticket P2-055 a query leaves out the quests the data marks "not in the game yet" (612 on 2026-11-29), as
-- every list does: the counts over the whole data fell (reputation 450 -> 442, any reputation 3,343 -> 2,901,
-- "boar" 43 -> 42, not yet seen 556 -> 98, in a chain 4,181 -> 3,764). PIN_ALL is the same queries with the
-- settings' switch on (env.showNotInGame): the counts of before.
-- 2026-11-30 (kobold-db ticket P3-055): QuestieDB's data of 2026-11-29 came in (35 quests new, 17 gone, 603
-- marked "not in the game yet" instead of 612, reputation changed on 85 quests, the next quest on 85). The
-- counts moved with it: reputation 442 -> 454 (all shown: 450 -> 462), any reputation 2,901 -> 2,944 (3,343 ->
-- 3,385), in a chain 3,764 -> 3,796 (4,181 -> 4,205), not yet seen with all shown 556 -> 551. The others held.
-- 2026-12-13: the kobold-db refreshes of 2026-12-11 to 12-13 (QuestieDB's data updated, the game's records of build
-- 71346, three raids opened, the "not in the game yet" marks redone: 586 -> 579 marked) moved them again: reputation
-- with Stormwind 454 -> 456 (all shown: 462 held), any reputation 2,944 -> 2,960 (3,385 -> 3,389), in a chain
-- 3,796 -> 3,911 (4,205 -> 4,301), not yet seen 98 -> 71 (551 -> 505; more quests have a reading of the game's).
-- 2026-12-13, Kobold DB's fifth round (data 2026121308): one quest more ships (936; the Quests part's proof copy +1)
-- and a few more are marked "not in the game yet" (presence L3 now counts the creatures the owner held out, 7781,
-- 7783, 8446, and Nefarian's): reputation with Stormwind 456 -> 455, any reputation 2,960 -> 2,958 (all shown 3,389
-- -> 3,390), in a chain 3,911 -> 3,909 (4,301 -> 4,302). The others held.
local PIN = {
  westfall = 52, westfallCan = 17, westfallCanNotRepeat = 16, stormwindRep = 455, anyRep = 2958, boar = 42,
  durotarCan = 19, unseen = 71, collectWestfall = 23, chainAlliance = 3909,
}
local PIN_ALL = { stormwindRep = 462, anyRep = 3390, boar = 43, unseen = 505, chainAlliance = 4302 }
local got = {
  westfall = count({ zone = westfall }, alliance),
  westfallCan = count({ zone = westfall, state = "open" }, alliance),
  westfallCanNotRepeat = count({ zone = westfall, state = "open",
    labels = { none = { "repeatable", "daily", "weekly", "monthly", "seasonal" } } }, alliance),
  stormwindRep = count({ rep = 72 }, alliance),
  anyRep = count({ rep = true }, alliance),
  boar = count({ text = "boar" }, alliance),
  durotarCan = count({ zone = "m1411", state = "open" }, horde),
  unseen = count({ unseen = true }, alliance),
  collectWestfall = count({ zone = westfall, labels = "collect" }, alliance),
  chainAlliance = count({ chain = true }, alliance),
}
local keys = {}
for k in pairs(PIN) do keys[#keys + 1] = k end
table.sort(keys)
say("  pinned counts (real data):")
for _, k in ipairs(keys) do
  say(("    %-22s %5d"):format(k, got[k]))
  eq(got[k], PIN[k], "pinned count " .. k)
end
eq(DB.faction(72), "Stormwind", "faction 72 is Stormwind")
do
  local shown = {}
  for k, v in pairs(alliance) do shown[k] = v end
  shown.showNotInGame = true
  local gotAll = {
    stormwindRep = count({ rep = 72 }, shown), anyRep = count({ rep = true }, shown),
    boar = count({ text = "boar" }, shown), unseen = count({ unseen = true }, shown),
    chainAlliance = count({ chain = true }, shown),
  }
  for _, k in ipairs(keys) do
    if PIN_ALL[k] then eq(gotAll[k], PIN_ALL[k], "pinned count " .. k .. " with the quests not in the game yet shown") end
  end
end

-- cross-checks against what other parts already count
local z = DB.zone(westfall, "A")
eq(got.westfall, #z.quests, "Westfall: the query's count is the zone's own list (Alliance view)")
local zc = Model.zoneCount(westfall, alliance)
eq(got.westfallCanNotRepeat, zc.open, "Westfall can take (repeatable and seasonal left out) = Model.zoneCount's open")
local brute = 0
for _, id in ipairs(all) do
  local q = DB.quest(id, "A")
  if q and q.home == westfall and Rules.state(q, alliance) == "open" then brute = brute + 1 end
end
eq(got.westfallCan, brute, "Westfall can take = Rules.state over every quest")
local withStarts = count({ zone = { westfall, startsHere = true } }, alliance)
eq(withStarts, #z.quests + #z.startsHere, "Westfall with the quests that start there")
local bruteRep = 0
for _, id in ipairs(all) do
  local q = DB.quest(id, "A")
  if Model.notInGameHidden(id, alliance) then q = nil end       -- in no result (P2-055)
  for _, rr in ipairs(q and q.repReward or {}) do if rr[1] == 72 and (rr[2] or 0) ~= 0 then bruteRep = bruteRep + 1; break end end
end
eq(got.stormwindRep, bruteRep, "reputation with Stormwind = a plain scan of repReward")
local found = DB.find("boar").quests
ok(got.boar >= #found, "text search finds at least every quest whose name has \"boar\" (" .. got.boar .. " >= " .. #found .. ")")

-- the step-wise job equals run on real data
local spec = { filters = { zone = westfall, state = { "open", "soon" } }, sort = { key = "level" } }
local ids1 = {}
for i, r in ipairs(Query.run(spec, alliance)) do ids1[i] = r.id end
local job = Query.start(spec, alliance)
while not job:step(37) do end
eq(table.concat(job:ids(), ","), table.concat(ids1, ","), "a job stepped 37 at a time gives the same rows as run")
eq((Query.describe(spec, alliance)), "Zone: Westfall \194\183 Can take or Soon", "describe on the real data")
-- opts.ids on the real data: the same filter over a few of its own rows gives just those
do
  local some = { ids1[1], ids1[2], ids1[3] }
  local jid = Query.start(spec, alliance, { keep = true, ids = some })
  while not jid:step(37) do end
  local got3 = jid:ids()
  table.sort(got3); table.sort(some)
  eq(table.concat(got3, ","), table.concat(some, ","), "opts.ids on the real data: the rows are the ids given")
  eq(jid.stats.judged, #some, "and only they were judged")
end
ok(Query.filter("consider") == nil, "no Consider module in this tree: the filter is absent")

say(("query_mock: %d quests, %d checks, %d failed"):format(#all, checks, failed))
os.exit(failed == 0 and 0 or 1)
