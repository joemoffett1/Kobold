-- needs: kobold-db (part 3; parts 1 and 2 run on plain tables)
-- tests/lua/hubtabprofs_test.lua: the Professions tab's logic (HubTabProfsData.lua; notes/hub-tab-profs.md), design A.
--   luajit tests/lua/hubtabprofs_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
--   1. The file is logic: no game call, no goto, no bit.
--   2. Plain tables (a made-up zone job): the twelve and their order; what a number counts (trainers + distinct recipes
--      + kinds of herb or ore; a recipe sold by three vendors is ONE row "+2"; a recipe sold and dropped one row; two
--      objects of one herb one row); the ring and the tones from env.skill / skillAll; nothing red before the skills
--      are told; "you know it" only from an answer; which profession is open with no click (outdoors the one gathered
--      with, in a city the one with the most, no profession: the first with something); the pick kept over a zone
--      change and "Nothing for X in Y." the one line; the two columns' widths; whole rows; the wheel's clamp; the
--      job stepped once a frame by whoever steps it; a failing job.
--   3. The shipped data (Undercity, Western Plaguelands, The Barrens, Orgrimmar): the numbers equal the rows; every
--      slice within its bound (counted, no clock); the worst zone's numbers printed.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")

local checks, failed = 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then failed = failed + 1 say("FAIL: " .. tostring(what)) end
  return cond
end
local function isTable_(x) return type(x) == "table" end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end

-- ============================================================ 1. logic only
do
  local f = assert(io.open(ADDON .. "/HubTabProfsData.lua", "r"))
  local src = f:read("*a")
  f:close()
  local code = src:gsub("%-%-[^\n]*", "")
  for _, name in ipairs({ "CreateFrame", "GetItemInfo", "IsSpellKnown", "IsPlayerSpell", "ChatEdit", "GameTooltip",
      "SetScript", "OnUpdate", "debugprofilestop", "NS.Game", "C_TradeSkillUI", "GetProfessions" }) do
    ok(not code:find(name, 1, true), "HubTabProfsData.lua makes no game call: " .. name)
  end
  ok(not code:find("goto", 1, true), "no goto")
  ok(not code:find("bit%."), "no bit library")
end

-- ============================================================ 2. plain tables
local function fresh()
  _G.KoboldsCandleNS = nil
  _G.KoboldDB = nil
  local chunk = assert(loadfile(ADDON .. "/HubTabProfsData.lua"))
  chunk("KoboldsCandle", {})
  return _G.KoboldsCandleNS
end

local NAMES = { [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering",
  [182] = "Herbalism", [165] = "Leatherworking", [186] = "Mining", [393] = "Skinning", [197] = "Tailoring",
  [185] = "Cooking", [129] = "First Aid", [356] = "Fishing" }
local PROFS = {
  { id = 171, kind = "primary" }, { id = 164, kind = "primary" }, { id = 333, kind = "primary" },
  { id = 202, kind = "primary" }, { id = 182, kind = "primary", src = "node", node = "herb" },
  { id = 165, kind = "primary" }, { id = 186, kind = "primary", src = "node", node = "ore" },
  { id = 393, kind = "primary", src = "creature" }, { id = 197, kind = "primary" },
  { id = 185, kind = "secondary" }, { id = 129, kind = "secondary" }, { id = 356, kind = "secondary", src = "water" },
}

-- a made-up zone: m9001 (wild: herbs) and m9002 (a city: no nodes)
local function trainer(id, prof, name, upTo) return { id = id, kind = "creature", profId = prof, prof = NAMES[prof], what = "Trainer", name = name, upTo = upTo, recipes = 5, at = { zone = "m9002", points = { { 40, 50 } } } } end
local function recipe(id, prof, name, level, what, from) return { id = id, kind = "recipe", profId = prof, prof = NAMES[prof], what = what, name = name, level = level, levelText = tostring(level), spell = id + 50000, quality = 1, from = from, link = { kind = "item", id = id } } end
local function node(id, prof, name, level, count) return { id = id, kind = "node", profId = prof, prof = NAMES[prof], what = "Herb node", name = name, level = level, levelText = "~ " .. level, count = count, link = { kind = "profession", id = prof } } end

local JOBS = {}
local function job(map, profs, all, steps)
  local j = { map = map, ready = (steps or 0) == 0, steps = 0, profs = profs, all = all or {} }
  local left = steps or 0
  j.step = function()
    j.steps = j.steps + 1
    left = left - 1
    if left <= 0 then j.ready = true end
    return not j.ready
  end
  JOBS[map] = j
  return j
end

local function stubs(NS, opts)
  opts = opts or {}
  NS.WikiProfData = {
    PROFS = PROFS,
    name = function(id) return NAMES[id] end,
    npc = function(id) return { title = "Artisan Made-up" } end,
    zoneName = function(map) return map == 9001 and "Wildlands" or "Cityville" end,
    nodePoints = function(prof, map)
      opts.nodeReads = (opts.nodeReads or 0) + 1
      if prof ~= 182 or map ~= 9001 then return {} end
      return { { object = 501, points = { { 10, 10 }, { 11, 11 } } }, { object = 502, points = { { 20, 20 } } },
        { object = 503, points = { { 30, 30 } } } }
    end,
  }
  NS.HubZoneJob = { start = function(map) return JOBS[map] end, peek = function(map) return JOBS[map] end }
  _G.KoboldDB = { part = function(name)
    if name == "Items" then return { item = function(id) return { icon = 1000 + id, buy = id == 7001 and 12000 or 40, buy_count = 1 } end } end
    if name == "Compendium" then return { node = function(o) return { items = { 8000 + o } } end } end
  end }
end

local function work(D, g)
  local n = 0
  while D.work(g) do n = n + 1 if n > 5000 then break end end
  return n
end
local function settle(D, g, env)
  local n = 0
  for _ = 1, 50 do
    D.model(g, env)                       -- the open profession first, as the drawing file's paint does
    if not D.busy(g) then break end
    n = n + work(D, g)
  end
  return D.model(g, env), n
end

do
  local NS = fresh()
  local D = NS.HubTabProfsData
  stubs(NS)
  -- the twelve, in the prototype's order: six crafts, three gathering, three secondary
  local t = D.twelve()
  local ids = {}
  for i, p in ipairs(t) do ids[i] = p.id end
  eq(table.concat(ids, ","), "171,164,333,202,165,197,182,186,393,185,129,356", "the twelve's order (Alchemy .. Fishing)")
  eq(t[1].icon, "skill:171", "an icon is the kit's skill key (Skin.SKILL_FILE)")
  eq(D.prof(164).short, "Smithing", "Blacksmithing's short name")

  -- a wild zone: Alchemy one recipe sold by three vendors (ONE line, count 3) and one both sold and dropped; two
  -- objects of Peacebloom (one row); Mining nothing
  local wild = {
    trainer(1, 171, "Made-up Alchemist", 150),
    recipe(7001, 171, "Recipe: One", 60, "Recipe sold", "3 vendors here"),
    recipe(7002, 171, "Recipe: Two", 260, "Recipe sold", "Vendor X"),
    recipe(7002, 171, "Recipe: Two", 260, "Recipe that drops", "~ Ogre"),
    node(501, 182, "Peacebloom", 1, 2), node(502, 182, "Peacebloom", 1, 1), node(503, 182, "Silverleaf", 300, 1),
    recipe(7003, 185, "Recipe: Fish", 1, "Recipe sold", "Cook"),
    -- a world drop (the job's item row: world, dropped here, no vendor here): not here, not counted, said in one line
    recipe(7005, 171, "Recipe: World", 100, "Recipe that drops", "~ Ogre"),
    -- a world drop a vendor here sells: here (listed as sold, as the Items tab lists it)
    recipe(7006, 171, "Recipe: Sold Anyway", 280, "Recipe sold", "Vendor Y"),
  }
  local all = {
    { id = 7001, from = { { name = "Vendor A", how = "sell" }, { name = "Vendor B", how = "sell" }, { name = "Vendor C", how = "sell", mark = "~" } } },
    { id = 7002, from = { { name = "Vendor X", how = "sell" }, { name = "Ogre", how = "drop", chance = 2.5, mark = "~" } } },
    { id = 7003, from = { { name = "Cook", how = "sell" } } },
    { id = 7005, world = true, droppers = 1, sellers = 0, from = { { name = "Ogre", how = "drop", chance = 0.1, mark = "~" } } },
    { id = 7006, world = true, droppers = 1, sellers = 1, from = { { name = "Vendor Y", how = "sell" }, { name = "Ogre", how = "drop", chance = 0.1 } } },
  }
  job(9001, wild, all, 3)
  local env = { skill = { [171] = 212, [182] = 245 }, skillAll = true }
  local g = D.open("m9001")
  ok(g ~= nil, "a group for a zone")
  eq(D.count(g), nil, "not counted while the job runs (the tab's own count stays)")
  local m = D.model(g, env)
  eq(m.state, "reading", "the job still running: the reading state")
  ok(m.cells[1].n == nil and #m.cells == 12, "twelve cells, no numbers yet")
  -- the job is stepped by the tab only when nobody else stepped it since (the shelf's pump)
  D.work(g)
  local s1 = JOBS[9001].steps
  JOBS[9001].steps = JOBS[9001].steps + 1         -- the shelf stepped it
  D.work(g)
  eq(JOBS[9001].steps, s1 + 1, "a job stepped by another reader since is not stepped again in the same frame")
  m = settle(D, g, env)
  eq(m.state, "ready", "ready")
  local by = {}
  for _, c in ipairs(m.cells) do by[c.id] = c end
  eq(by[171].n, 4, "Alchemy here: 1 trainer + 3 distinct recipes (one sold by three, one sold AND dropped, a world drop a vendor here sells); the world drop not")
  eq(by[171].worldN, 1, "Alchemy: one world-drop recipe left out")
  eq(by[182].n, 2, "Herbalism here: 2 kinds of herb (two Peacebloom objects are one)")
  eq(by[186].n, 0, "Mining: nothing")
  ok(by[186].zero and not by[171].zero, "nothing here: dimmed")
  eq(D.count(g), 4 + 2 + 1, "the tab's number: the twelve added (the world drop not in it)")
  eq(g.world, 1, "one world drop left out in the zone")
  ok(by[171].mine and by[182].mine and not by[185].mine, "ringed: the player's own (skill > 0)")
  eq(m.open, 182, "outdoors: the profession the player gathers with here opens with no click")
  eq(m.why, "mine", "why: mine")
  eq(#m.right, 2, "two herb rows")
  local pb = m.right[1]
  eq(pb.name, "Peacebloom", "herbs by need: Peacebloom first")
  eq(pb.count, 3, "Peacebloom's places added over its two objects")
  eq(pb.at and #pb.at.points, 3, "its places: both objects' points")
  eq(pb.type, "Herb", "a herb row's type (HubPicks inks it green)")
  eq(pb.icon, 1000 + 8501, "a herb's icon: its first item's")
  local w1, t1 = D.need(m.right[1], m.rank)
  local w2, t2 = D.need(m.right[2], m.rank)
  eq(w1 .. "/" .. t1, "needs ~ 1/ok", "a herb the player can gather: green, the ~ kept")
  eq(w2 .. "/" .. t2, "needs ~ 300/no", "a herb above the skill: red")
  ok(m.empty and m.empty.left == "No Herbalism trainer in Wildlands.", "no trainer: its sentence (" .. tostring(m.empty and m.empty.left) .. ")")
  eq(m.head.right, "TO GATHER HERE", "a gathering profession's column head")

  -- Alchemy picked
  D.pick(171)
  m = settle(D, g, env)
  eq(m.open, 171, "the pick shows")
  eq(#m.right, 3, "three recipe rows (the world drop not listed)")
  for _, rr in ipairs(m.right) do ok(rr.id ~= 7005, "the world drop is not a row") end
  eq(m.right[3].id, 7006, "a world drop a vendor here sells: listed")
  eq(m.world, "1 world-drop recipe not listed", "the column head's one line")
  ok(D.countWords(by[171]):find("1 world-drop recipe not listed", 1, true), "the icon's words say it too: " .. D.countWords(by[171]))
  eq(D.worldWords(0), nil, "none left out: no line")
  eq(D.worldWords(3), "3 world-drop recipes not listed", "the plural")
  local r1, r2 = m.right[1], m.right[2]
  eq(r1.who, "Vendor A +2", "a recipe sold by three vendors: ONE row, \"+2\"")
  eq(r1.price, "1g 20s", "its price from the item")
  ok(r2.sold and r2.dropped, "a recipe sold and dropped here: one row holding both")
  eq(r2.who, "Vendor X", "sold and dropped: the seller named")
  eq(#m.trainers, 1, "one trainer")
  eq(m.trainers[1].title, "Artisan Made-up", "the trainer's rank title")
  local tw, tt = D.teaches(m.trainers[1], m.rank)
  eq(tw .. "/" .. tt, "to 150, below you/faint", "a trainer who teaches less than the player has")
  local tip = D.tip(r1, m.rank)
  local tipText = {}
  for _, l in ipairs(tip) do tipText[#tipText + 1] = type(l) == "table" and l.text or l end
  tipText = table.concat(tipText, "|")
  ok(tipText:find("Vendor A", 1, true) and tipText:find("Vendor B", 1, true) and tipText:find("~ Vendor C", 1, true),
    "the tooltip names every seller (the ~ kept): " .. tipText)
  local tip2 = {}
  for _, l in ipairs(D.tip(r2, m.rank)) do tip2[#tip2 + 1] = type(l) == "table" and l.text or l end
  ok(table.concat(tip2, "|"):find("~ Ogre, 2.5%", 1, true), "the tooltip names the dropper with its rate and mark")

  -- "you know it" only from an answer; never "no data yet"
  local w, tone = D.need(r1, 212)
  eq(w .. "/" .. tone, "needs 60/ok", "no answer: \"needs 60\"")
  w = D.need(r1, 212, function() return true end)
  eq(w, "you know it", "an answer true: \"you know it\"")
  w = D.need(r1, 212, function() return false end)
  eq(w, "needs 60", "an answer false: \"needs 60\"")
  w = D.need(r1, 212, function() error("refused") end)
  eq(w, "needs 60", "a probe that raises: \"needs 60\"")
  -- (review P3) only TRUE is believed: an answer that is merely not false is a guess
  for _, v in ipairs({ 1, "yes", 0, {} }) do
    w = D.need(r1, 212, function() return v end)
    eq(w, "needs 60", "an answer " .. tostring(v) .. " (not true): \"needs 60\"")
  end
  -- (review P2) the green / red boundary: a skill EQUAL to the need is green
  eq(D.needTone(260, 260), "ok", "skill 260, needs 260: green")
  eq(D.needTone(259, 260), "no", "skill 259, needs 260: red")
  eq(D.needTone(261, 260), "ok", "skill 261, needs 260: green")
  eq(select(2, D.need(r2, 260)), "ok", "a recipe needing 260 at skill 260: green")
  eq(select(2, D.need(r2, 259)), "no", "a recipe needing 260 at skill 259: red")
  for _, rr in ipairs(m.right) do ok(not tostring(D.need(rr, 212)):find("no data", 1, true), "never \"no data yet\" on a row") end

  -- skills not told: no ring, nothing red or green
  m = D.model(g, {})
  local anyRing = false
  for _, c in ipairs(m.cells) do if c.mine then anyRing = true end end
  ok(not anyRing, "skills not told: no ring")
  eq(select(2, D.need(r2, m.rank)), "plain", "skills not told: a recipe needing 260 is NOT red")
  eq(select(2, D.teaches(m.trainers[1], m.rank)), "plain", "skills not told: a trainer not coloured")
  -- skillAll false and the profession not listed: not known (no red)
  eq(D.rank({ skill = { [182] = 10 }, skillAll = false }, 171), nil, "skillAll false, not listed: not known")
  eq(D.rank({ skill = { [182] = 10 }, skillAll = true }, 171), 0, "skillAll true, not listed: 0 (not the player's)")
  eq(select(2, D.need(r2, 0)), "dim", "not the player's profession: dim, not red")

  -- the pick kept over a zone change; nothing there: the one line
  job(9002, { trainer(2, 185, "Made-up Cook", 200), recipe(7003, 185, "Recipe: Fish", 1, "Recipe sold", "Cook"),
    recipe(7004, 185, "Recipe: Stew", 300, "Recipe sold", "Cook"), trainer(3, 164, "Made-up Smith", 50) },
    { { id = 7003, from = { { name = "Cook", how = "sell" } } }, { id = 7004, from = { { name = "Cook", how = "sell" } } } })
  local g2 = D.open("m9002")
  m = settle(D, g2, env)
  eq(m.open, 171, "the pick kept over a zone change")
  eq(m.empty and m.empty.all, "Nothing for Alchemy in Cityville.", "nothing for it there: one calm line")
  D.pick(nil)
  local envC = { skill = { [171] = 212, [185] = 130, [164] = 10 }, skillAll = true }
  m = settle(D, g2, envC)
  eq(m.open, 185, "a city (no nodes): the player's profession with the most here")
  eq(m.legend and m.legend.rank, 130, "the colours' key names the player's skill")
  eq(#m.trainers, 1, "the Cooking trainer")
  m = settle(D, g2, { skill = {}, skillAll = true })
  eq(m.open, 164, "no profession: the first in the row's order with something here (Blacksmithing before Cooking)")
  eq(m.why, "first", "why: first")
  ok(not m.legend, "no profession: no colours' key")

  -- (review 2026-12-14: 133 on the label, 132 once picked) the label's number, asked with the tab never opened: the
  -- body's own from the first ask once the job is done, the same after the tab is opened; no job is started for it
  do
    local realStart, starts = NS.HubZoneJob.start, 0
    NS.HubZoneJob.start = function(map) starts = starts + 1 return job(map, {}, {}) end
    eq(D.open("m9999", true), nil, "no job kept for the zone: no group")
    eq(starts, 0, "the label's ask starts no job")
    NS.HubZoneJob.start = realStart
    JOBS[9999] = nil
  end
  job(9004, { trainer(4, 171, "Made-up Two", 300), recipe(7001, 171, "Recipe: One", 60, "Recipe sold", "Vendor A"),
    recipe(7005, 171, "Recipe: World", 100, "Recipe that drops", "~ Ogre") }, all)
  local g4 = D.open("m9004", true)
  ok(g4 ~= nil, "a job kept: its group")
  eq(g4.works or 0, 0, "not worked yet")
  local first = D.count(g4)
  eq(first, 2, "the first ask, the tab never painted: the body's number (the world drop out), not nil")
  eq(#JOBS[9004].profs, 3, "(the job's line count is another number: 3)")
  settle(D, g4, env)
  eq(D.count(g4), first, "the same number once the tab is opened")

  -- a job that raises
  job(9003, {}, {}, 2)
  JOBS[9003].step = function() error("made-up failure") end
  local g3 = D.open("m9003")
  D.work(g3)
  m = D.model(g3, env)
  eq(m.state, "failed", "a job that raises: the failed state, its one line")
  ok(not D.busy(g3), "a failed job is not busy")
  eq(select(2, D.open(nil)), "none", "no zone: none")

  -- the geometry
  local lw, rw = D.columns(900, true, true)
  eq(lw .. "+" .. rw, "288+611", "900 wide: the two columns share (288, 611)")
  lw, rw = D.columns(738, true, true)
  eq(lw .. "+" .. rw, "236+501", "738 wide: 236, 501")
  lw, rw = D.columns(900, false, true)
  eq(lw .. "+" .. rw, "0+900", "no trainer: the other column takes the whole width")
  lw, rw = D.columns(738, true, false)
  eq(lw .. "+" .. rw, "738+0", "nothing on the right: the trainers take the whole width")
  eq(D.rowsFit(218), 6, "900 x 218: six whole rows")
  eq(D.rowsFit(152), 3, "738 x 152: three whole rows")
  eq(D.scrollTo(0, 10, 6, 3), 3, "the wheel: three rows")
  eq(D.scrollTo(3, 10, 6, 9), 4, "never past the last whole page")
  eq(D.scrollTo(2, 10, 6, -9), 0, "never before the first")
  eq(D.scrollTo(0, 2, 6, 3), 0, "fewer rows than fit: no scroll")
end

-- ============================================================ 3. the shipped data
do
  local client = dofile(here .. "client.lua")
  local files = {}
  for line in io.lines(ADDON .. "/KoboldsCandle.toc") do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  local has = {}
  for _, f in ipairs(files) do has[f] = true end
  for _, f in ipairs({ "HubTabProfsData.lua" }) do if not has[f] then files[#files + 1] = f end end
  client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }
  local okK, why = client.kdb.load(true)
  ok(okK, "kobold-db loads: " .. tostring(why))
  client.install()
  _G.UISpecialFrames = {}
  local loaded, err = pcall(client.load, ADDON, files)
  ok(loaded, "the addon loads: " .. tostring(err))
  client.login()
  local NS = _G.KoboldsCandleNS
  local D = NS.HubTabProfsData
  NS.HubZoneJob.setClock(false)
  local env = { skill = { [171] = 212, [182] = 245, [185] = 130, [129] = 225 }, skillAll = true }
  local worst = { most = 0 }
  for _, zone in ipairs({ "m1458", "m1422", "m1413", "m1454" }) do
    D.reset()
    local g = D.open(zone)
    ok(g ~= nil, zone .. ": a group")
    local m, slices = settle(D, g, env)
    eq(m.state, "ready", zone .. ": ready")
    -- the twelve numbers are the rows: for every profession picked, its rows are its number
    local sum, rowsOk = 0, true
    for _, c in ipairs(m.cells) do
      sum = sum + c.n
      D.pick(c.id)
      local mm = settle(D, g, env)
      local rows = #mm.trainers + #mm.right
      if rows ~= c.n then rowsOk = false say(("  %s %s: number %d, rows %d"):format(zone, c.name, c.n, rows)) end
      -- distinct rows: no recipe twice, no herb name twice
      local seen, dup = {}, false
      for _, r in ipairs(mm.right) do
        local k = r.kind .. ":" .. tostring(r.kind == "node" and r.name or r.id)
        if seen[k] then dup = true end
        seen[k] = true
      end
      ok(not dup, zone .. " " .. c.name .. ": every row once")
    end
    ok(rowsOk, zone .. ": each icon's number is the rows it shows")
    eq(D.count(g), sum, zone .. ": the tab's number is the twelve added")
    local bound = 400                       -- a detail slice: 30 rows, or one profession's node places read at once
    ok(g.most <= bound, zone .. ": no slice touched more than " .. bound .. " rows (most " .. g.most .. ")")
    -- the count's one whole read: each job line and each item row at most once
    local whole = #(g.job.profs or {}) + #(g.job.all or {})
    ok(g.whole > 0 and g.whole <= whole, zone .. ": the count read each line and item row at most once (" .. g.whole .. " of " .. whole .. ")")
    -- the world drops: none listed, the same rule as the Items tab (HubTabItemsData.outOf "world")
    local T = NS.HubTabItemsData
    local items, worldItems = 0, 0
    for _, r in ipairs(g.job.all or {}) do
      if T.catOf(r) == "recipe" and T.outOf(r) == nil then items = items + 1 end
    end
    local listedWorld, worldSum, recipesHere, otherOut = 0, 0, 0, 0
    for _, c in ipairs(m.cells) do
      worldSum = worldSum + (c.worldN or 0)
      recipesHere = recipesHere + (c.soldN or 0) + (c.dropN or 0)
      D.pick(c.id)
      local mm = settle(D, g, env)
      for _, r in ipairs(mm.right) do
        if r.kind == "recipe" and isTable_(r.item) and T.outOf(r.item) == "world" then listedWorld = listedWorld + 1 end
        if r.kind == "recipe" and isTable_(r.item) and T.outOf(r.item) ~= nil then otherOut = otherOut + 1 end
      end
    end
    D.pick(nil)
    eq(listedWorld, 0, zone .. ": no recipe the Items tab calls a world drop is listed")
    eq(worldSum, g.world, zone .. ": the icons' world drops add to the zone's")
    eq(recipesHere - otherOut, items, zone .. ": the recipes here are the Items tab's Recipes, but for the drops under 5% it leaves out")
    say(("  %s: %d things here, %d of them recipes (%d world-drop recipes not listed; the Items tab's Recipes %d; listed here that the Items tab leaves out under 5%%: %d), %d works to settle, %d detail slices, the most rows a detail slice touched %d, the count's one read %d rows (of %d lines + %d item rows)"):format(zone, sum, recipesHere, g.world, items, otherOut, slices, g.slices, g.most, g.whole, #(g.job.profs or {}), #(g.job.all or {})))
    if g.most > worst.most then worst = { zone = zone, most = g.most, slices = slices } end
  end
  say(("  the worst zone: %s, %d rows in one slice"):format(tostring(worst.zone), worst.most))
end

say(("hubtabprofs_test: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
