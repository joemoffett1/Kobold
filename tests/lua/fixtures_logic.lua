-- Synthetic NS.DB for the logic tests, returning exactly the shapes of PLAN.md 3.4, plus a tiny test harness.
--   local F = dofile("tests/lua/fixtures_logic.lua")
--   F.load(addonDir, {"Rules", "Xp", ...})   -- loads the files with KoboldsCandleNS defined, then installs NS.DB
--   F.env{...}, F.check(cond, name), F.eq(a, b, name), F.finish("rules_test")
-- Every name, id and coordinate here is made up for the tests; none is a game fact.
local F = {}

-- quest sorts used by the category quests (values from QuestieDB's sortKeys, see Labels.SORTS)
F.SORT = { class = -61, profession = -201, seasonal = -22, pvp = -25 }

-- ---------------------------------------------------------------- harness
F.pass, F.fail = 0, 0
function F.check(cond, name)
  if cond then F.pass = F.pass + 1 else F.fail = F.fail + 1; print("FAIL " .. name) end
end
local function show(v)
  if type(v) == "table" then
    local t = {}
    for k, x in pairs(v) do t[#t + 1] = tostring(k) .. "=" .. tostring(x) end
    return "{" .. table.concat(t, ",") .. "}"
  end
  return tostring(v)
end
function F.eq(a, b, name)
  if a == b then F.pass = F.pass + 1 else F.fail = F.fail + 1; print("FAIL " .. name .. ": got " .. show(a) .. ", want " .. show(b)) end
end
function F.finish(label)
  print(string.format("%s: %d checks, %d failed", label, F.pass + F.fail, F.fail))
  os.exit(F.fail == 0 and 0 or 1)
end

-- ---------------------------------------------------------------- data
local SKY_A, SKY_H = 4294967296, 8589934592
F.BIT = { human = 1, orc = 2, dwarf = 4, nightelf = 8, undead = 16, tauren = 32, gnome = 64, troll = 128,
          skyA = SKY_A, skyH = SKY_H }
-- env carries Candle's index, as Game.lua builds it from DB.raceSet / classSet
F.RACE = { human = 1, orc = 2, dwarf = 3, nightelf = 4, undead = 5, tauren = 6, gnome = 7, troll = 8, skyA = 9, skyH = 10 }
F.CLASS = { warrior = 1, paladin = 2, hunter = 3, rogue = 4, priest = 5, shaman = 7, mage = 8, warlock = 9, druid = 11 }
-- race sets by Candle index (Human 1 .. Troll 8, Skyborne A 9, Skyborne H 10)
local ALLY = { [1] = true, [3] = true, [4] = true, [7] = true, [9] = true }
local HORDE = { [2] = true, [5] = true, [6] = true, [8] = true, [10] = true }

local NPC = {
  [1] = { name = "Camp Leader", title = "Quartermaster", map = 1411, x = 40, y = 60 },
  [2] = { name = "Camp Scout", map = 1411, x = 42, y = 61 },
  [3] = { name = "Far Hermit", map = 1411, x = 80, y = 20 },
  [4] = { name = "Mountain Smith", map = 1426, x = 50, y = 50 },
  [5] = { name = "Visiting Envoy", map = 1411, x = 60, y = 70 },
  [6] = { name = "Camp Cook", map = 1411, x = 41, y = 58 },
  [7] = { name = "Camp Edge Guard", map = 1411, x = 47, y = 62 },
  [8] = { name = "Boar", map = 1411, x = 30, y = 30 },
  [9] = { name = "Deep Delver", map = 1426, x = 20, y = 80 },
}
local OBJECT = {
  [1] = { name = "Notice Board", map = 1411, x = 79, y = 22 },
}
local ITEM = {
  [1] = { name = "Strange Note", class = 12, startsQuest = 145 },
  [2] = { name = "Spiced Bread", class = 0, vendors = { 2 } },
  [3] = { name = "Rough Stone", class = 7 },
  [4] = { name = "Boar Tusk", class = 12, drops = { 8 } },
}

-- q(id, fields): defaults home m1411, starter npc 1, ender npc 1, level 10, minLevel 8, xp 500, side nil
local QUESTS, ALT = {}, { A = {}, H = {} }
local function q(id, t)
  t.id = id
  t.name = t.name or ("Quest " .. id)
  if t.level == nil then t.level = 10 end
  if t.minLevel == nil and not t.noMin then t.minLevel = 8 end
  t.noMin = nil
  if t.xp == nil and not t.noXp then t.xp = 500 end
  t.noXp = nil
  t.home = t.home or "m1411"
  t.zone = t.zone or (t.home:match("^m(%d+)$") and tonumber(t.home:match("^m(%d+)$")))
  if not t.starts then t.starts = { npc = { 1 }, object = {}, item = {} } end
  if not t.ends then t.ends = { npc = { 1 }, object = {} } end
  for _, k in ipairs({ "preAll", "preAny", "children", "group", "exclusive", "breadcrumbs", "opens", "suggest",
                        "untilDone", "startingWith", "disabledBy", "needItems", "objectives" }) do
    t[k] = t[k] or {}
  end
  t.src = t.src or { name = "base", level = "base", minLevel = "base" }
  t.xpSrc = t.xpSrc or "trace"
  t.flags = t.flags or 0
  t.special = t.special or 0
  QUESTS[id] = t
  return t
end

-- plain and done / log / mark
q(101, { name = "Clear the Camp", level = 5, minLevel = 3, xp = 400, objectives = { { kind = "npc", id = 8, n = 6 } } })
q(102, { name = "Done Before" })
q(103, { name = "Marked By Hand" })
q(104, { name = "Ready One" })
q(105, { name = "Active One" })
-- never
q(106, { name = "Alliance Errand", races = ALLY, side = "A", starts = { npc = { 4 } }, home = "m1426" })
q(107, { name = "Mage Lesson", classes = { [8] = true } })
q(108, { name = "Orc Rite", races = { [2] = true }, side = "H" })
-- lost
q(109, { name = "Choice Left", exclusive = { 110 } })
q(110, { name = "Choice Right", exclusive = { 109 } })
q(111, { name = "Skipped Step", next = 102 })
q(112, { name = "Breadcrumb Gone", breadcrumbFor = 105 })
q(113, { name = "Disabled While Active", disabledBy = { 105 } })
q(114, { name = "Until Done", untilDone = { 102 } })
q(115, { name = "Too Old", maxLevel = 15 })
-- soon / locked by level
q(116, { name = "Soon Enough", level = 24, minLevel = 22 })
q(117, { name = "Far Ahead", level = 32, minLevel = 30 })
-- relations
q(118, { name = "Needs Both", preAll = { 101, 102 } })
q(119, { name = "Needs One None", preAny = { 101, 120 } })
q(120, { name = "Alt Route", level = 6, minLevel = 4 })
q(121, { name = "Needs One Done", preAny = { 101, 102 } })
q(122, { name = "Starting With", startingWith = { 101 } })
q(123, { name = "Child Ok", parent = 105 })
q(124, { name = "Child Locked", parent = 101 })
q(125, { name = "Smithing Order", skill = { 164, 150 } })
q(126, { name = "Skill Unknown", skill = { 164, 50 } })
q(127, { name = "Two Ranks", ranks = { { 164, 150 }, { 186, 10 } } })
q(180, { name = "Negative Rank", ranks = { { 164, -50 } } })
q(181, { name = "Group Via Exclusive", preAll = { 109 } })
q(182, { name = "Group Negative Id", preAll = { -109 } })
q(183, { name = "Single Beats Group", preAny = { 102 }, preAll = { 101 } })
q(184, { name = "Breadcrumb Target", breadcrumbs = { 105 } })
q(185, { name = "Starting With Log", startingWith = { 105 } })
q(186, { name = "Disabled By Done", disabledBy = { 102 } })
q(128, { name = "Friendly Only", minRep = { 76, 3000 } })
q(129, { name = "Not Too Friendly", maxRep = { 76, 500 } })
q(130, { name = "Spell Known", spell = 1234 })
q(131, { name = "Spell Unknown", spell = -1234 })
q(132, { name = "Spec Needed", spec = 999 })
q(133, { name = "Exclusive In Log", exclusive = { 105 } })
-- new in Forever
q(134, { name = "New No Level", new = true, noMin = true })
q(135, { name = "New No Giver", new = true, starts = { npc = {}, object = {}, item = {} } })
q(136, { name = "New Plain", new = true })
q(137, { name = "Level And Prereq", level = 24, minLevel = 22, preAll = { 101 } })
-- labels and counting
q(138, { name = "Again And Again", special = 1 })
q(139, { name = "Festival Fun", sort = F.SORT.seasonal })
q(140, { name = "Old Grey", level = 3, minLevel = 1 })
q(141, { name = "Big Brute", level = 26, minLevel = 18 })
q(142, { name = "Daily Chore", flags = 4096 })
q(143, { name = "Weekly Chore", flags = 32768 })
q(144, { name = "Monthly Chore", flags = 65536 })
q(145, { name = "Note Found", starts = { npc = {}, object = {}, item = { 1 } } })
q(146, { name = "Supply Run", objectives = { { kind = "item", id = 2, n = 5 }, { kind = "item", id = 3, n = 10 } } })
q(147, { name = "Guard The Caravan", text = "Escort the caravan to the road." })
q(148, { name = "Elite Hunt", elite = true, groupSize = 3 })
q(149, { name = "Posted Bounty", starts = { npc = {}, object = { 1 }, item = {} },
         reward = { money = 12345, items = { { 4, 2 } }, choices = {} }, repReward = { { 76, 250 } } })
q(150, { name = "Into The Depths", home = "d717", starts = { npc = { 3 } } })
q(151, { name = "Raid Call", home = "d2717", flags = 64, starts = { npc = { 3 } } })
q(152, { name = "Warlock Pact", home = "s61", sort = F.SORT.class, classes = { [9] = true } })
q(153, { name = "Smithing Test", home = "s201", sort = F.SORT.profession, skill = { 202, 1 } })
q(154, { name = "Arena Call", home = "s25", sort = F.SORT.pvp })
q(155, { name = "Visitor's Plea", home = "m1426", starts = { npc = { 5 } }, side = "H", races = HORDE })
q(156, { name = "Scaling Task", level = -1, minLevel = 1 })
q(157, { name = "Unknown Xp", noXp = true })
q(158, { name = "Classic Leftover", src = { level = "classic", name = "classic" }, xpSrc = "classic" })
-- Skyborne
q(170, { name = "Sky Alliance Rite", races = { [9] = true }, side = "A", home = "m1426", starts = { npc = { 4 } } })
q(171, { name = "Sky Horde Rite", races = { [10] = true }, side = "H" })
-- side-dependent view (dynamic correction): Alliance sees a different starter and level
q(160, { name = "Shared Task", level = 12, minLevel = 10, starts = { npc = { 6 } } })
ALT.A[160] = { minLevel = 11, starts = { npc = { 9 }, object = {}, item = {} } }

-- chains: 200 -> 201 -> 202 (preAll); 203 needs one of {201, 210}; 210 needs 211; 204 parent 203; 205 next of 202
q(200, { name = "Chain Start", level = 12, minLevel = 10, starts = { npc = { 6 } }, next = 201 })
q(201, { name = "Chain Middle", level = 13, preAll = { 200 }, starts = { npc = { 6 } } })
q(202, { name = "Chain End", level = 14, preAll = { 201 }, starts = { npc = { 6 } }, next = 205 })
q(203, { name = "Fork Join", level = 15, preAny = { 210, 201 }, starts = { npc = { 7 } } })
q(204, { name = "Fork Part", level = 15, parent = 203, starts = { npc = { 7 } } })
q(205, { name = "After End", level = 15, starts = { npc = { 7 } } })
q(210, { name = "Side Path", level = 12, preAll = { 211 }, starts = { npc = { 2 } } })
q(211, { name = "Side Root", level = 11, starts = { npc = { 2 } } })
q(212, { name = "Done Alt", level = 11, starts = { npc = { 2 } } })
q(213, { name = "Join Done Alt", level = 13, preAny = { 201, 212 }, starts = { npc = { 2 } } })
-- a cycle the build cut: 220 needed 221 and 221 needed 220; the 220 -> 221 edge (220 before 221) was cut
q(220, { name = "Loop A", preAll = { 221 } })
q(221, { name = "Loop B" })
-- a loop the build missed (must not hang)
q(230, { name = "Uncut A", preAll = { 231 } })
q(231, { name = "Uncut B", preAll = { 230 } })
-- goals: 240 needs 241; 241 is a choice against 242; 243 is a breadcrumb for 241
q(240, { name = "Goal Quest", level = 15, preAll = { 241 } })
q(241, { name = "Goal Step", level = 14, exclusive = { 242 }, breadcrumbs = { 243 } })
q(242, { name = "Goal Rival", level = 14, exclusive = { 241 } })
q(243, { name = "Goal Breadcrumb", level = 13, breadcrumbFor = 241 })
q(250, { name = "Out Of Reach", preAll = { 106 } })
-- XP fixture of PLAN 4.2
q(300, { name = "Claw Fixture", level = 30, minLevel = 20, xp = 2450, home = "m1426", starts = { npc = { 4 } } })
-- two quests of Snowy Peaks given and handed in there (2026-11-19: which log quests of another zone count as "here"):
-- 301 has nothing on the camp's map; 302's objective, the Boar, lives on the camp's map
q(301, { name = "Peak Errand", level = 31, minLevel = 20, home = "m1426", starts = { npc = { 4 } },
  ends = { npc = { 4 }, object = {} } })
q(302, { name = "Peak Hunt", level = 32, minLevel = 20, home = "m1426", starts = { npc = { 4 } },
  ends = { npc = { 4 }, object = {} }, objectives = { { kind = "npc", id = 8, n = 3 } } })

F.CUTS = { { from = 220, to = 221 } }

-- reverse index (opens) as make_data builds it
for id, t in pairs(QUESTS) do
  local function op(p) if QUESTS[p] then table.insert(QUESTS[p].opens, id) end end
  for _, p in ipairs(t.preAll) do op(p) end
  for _, p in ipairs(t.preAny) do op(p) end
  if t.parent then op(t.parent) end
end
for _, t in pairs(QUESTS) do table.sort(t.opens) end

local ZONES = {
  m1411 = { name = "Dusty Plains", map = 1411, kind = "zone" },
  m1426 = { name = "Snowy Peaks", map = 1426, kind = "zone" },
  d717 = { name = "Old Mine", kind = "dungeon", entrance = { map = 1411, x = 30, y = 30 } },
  d2717 = { name = "Fire Hall", kind = "raid" },
  s61 = { name = "Warlock", kind = "category" },
  s201 = { name = "Engineering", kind = "category" },
  s22 = { name = "Seasonal", kind = "category" },
  s25 = { name = "Battlegrounds", kind = "category" },
}

local function copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = copy(v) end
  return o
end

local function spawnsOf(r)
  local sp = {}
  if r.map then sp[r.map] = { { r.x, r.y } } end
  return sp
end

function F.makeDB()
  local DB = {}
  function DB.quest(id, side)
    local base = QUESTS[id]
    if not base then return nil end
    local alt = side and ALT[side] and ALT[side][id]
    if not alt then return base end
    local o = copy(base)
    for k, v in pairs(alt) do o[k] = v end
    return o
  end
  function DB.npc(id)
    local r = NPC[id]
    if not r then return nil end
    return { id = id, name = r.name, title = r.title, minLevel = 10, maxLevel = 10, rank = 0, side = nil, flags = 0,
             spawns = spawnsOf(r), paths = {}, unmapped = nil }
  end
  function DB.object(id)
    local r = OBJECT[id]
    if not r then return nil end
    return { id = id, name = r.name, spawns = spawnsOf(r), unmapped = nil }
  end
  function DB.item(id)
    local r = ITEM[id]
    if not r then return nil end
    return { id = id, name = r.name, class = r.class, vendors = r.vendors or {}, drops = r.drops or {}, objects = {},
             startsQuest = r.startsQuest }
  end
  local zoneCache = {}
  function DB.zone(key)
    local z = ZONES[key]
    if not z then return nil end
    if zoneCache[key] then return zoneCache[key] end
    local out = { key = key, name = z.name, map = z.map, kind = z.kind, entrance = z.entrance, quests = {}, startsHere = {} }
    local ids = {}
    for id in pairs(QUESTS) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
      local t = QUESTS[id]
      if t.home == key then out.quests[#out.quests + 1] = id end
      -- starts here: the first npc starter stands on this zone's map and the quest belongs elsewhere
      local n = t.starts.npc and t.starts.npc[1]
      if n and NPC[n] and z.map and NPC[n].map == z.map and t.home ~= key then
        out.startsHere[#out.startsHere + 1] = id
      end
    end
    zoneCache[key] = out
    return out
  end
  function DB.zones()
    local keys = {}
    for k in pairs(ZONES) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
  end
  function DB.questIds()
    local ids = {}
    for id in pairs(QUESTS) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
  end
  -- every person and item id (the Search view's list reads a data layer that lists them: M1-038)
  function DB.npcIds() local ids = {} for id in pairs(NPC) do ids[#ids + 1] = id end table.sort(ids) return ids end
  function DB.itemIds() local ids = {} for id in pairs(ITEM) do ids[#ids + 1] = id end table.sort(ids) return ids end
  function DB.find(text)
    local t = text:lower()
    local res = { quests = {}, npcs = {}, items = {} }
    for _, id in ipairs(DB.questIds()) do
      if QUESTS[id].name:lower():find(t, 1, true) then res.quests[#res.quests + 1] = id end
    end
    for id, r in pairs(NPC) do if r.name:lower():find(t, 1, true) then res.npcs[#res.npcs + 1] = id end end
    for id, r in pairs(ITEM) do if r.name:lower():find(t, 1, true) then res.items[#res.items + 1] = id end end
    table.sort(res.npcs); table.sort(res.items)
    return res
  end
  DB.cuts = F.CUTS
  DB.meta = { built = "2026-11-15", questiedb = "fixture", questie = "fixture", counts = {} }
  function DB.faction(id) if id == 76 then return "Camp Traders" end return nil end
  return DB
end

-- A Horde Troll Warrior at level 20 with everything known, unless overridden.
function F.env(over)
  local e = {
    side = "H", race = F.RACE.troll, class = F.CLASS.warrior, level = 20,
    done = { [102] = true, [110] = true, [212] = true },
    log = { [104] = "ready", [105] = "active" },
    mark = { [103] = "done", [147] = "ignore" },
    skill = { [164] = 100 },
    rep = { [76] = 1000 },
    spell = function(id) if id == 1234 then return false end return nil end,
    spec = function() return nil end,
    isTrivial = nil, trivial = 5,
    mapInfo = function(m)
      if m == 1411 then return { name = "Dusty Plains", parent = 12, type = 3 } end
      if m == 1426 then return { name = "Snowy Peaks", parent = 13, type = 3 } end
      if m == 12 then return { name = "West Land", type = 2 } end
      if m == 13 then return { name = "East Land", type = 2 } end
      if m == 1500 then return { name = "A Cave", parent = 1411, type = 5 } end
      return nil
    end,
    soon = 3,
    map = 1411,
  }
  for k, v in pairs(over or {}) do
    if v == F.NIL then e[k] = nil else e[k] = v end
  end
  return e
end
F.NIL = {}

-- Load addon files (names without .lua) with only KoboldsCandleNS defined, then install the fixture DB.
function F.load(dir, files, noDB)
  KoboldsCandleNS = nil
  for _, f in ipairs(files) do
    local chunk, err = loadfile(dir .. "/" .. f .. ".lua")
    if not chunk then print("FAIL load " .. f .. ": " .. tostring(err)); os.exit(1) end
    chunk()
  end
  local NS = KoboldsCandleNS
  if not noDB then NS.DB = F.makeDB() end
  if NS.Chains then NS.Chains.reset() end
  if NS.Model then NS.Model.clearCache(); NS.Model.resetHubs() end
  return NS
end

F.LOGIC = { "Rules", "Xp", "Labels", "Chains", "Model" }

-- Added by the goals session (M6): extra quests for one test file only, laid over a DB made by F.makeDB() without
-- touching the shared set above (other sessions' tests count it). defs = { [id] = { name =, preAll =, ... } } with
-- the same defaults as the set above; `opens` is worked out among the extra quests. Returns the DB.
function F.extend(DB, defs)
  local extra = {}
  for id, d in pairs(defs) do
    local t = {}
    for k, v in pairs(d) do t[k] = v end
    t.id = id
    t.name = t.name or ("Quest " .. id)
    if t.level == nil then t.level = 10 end
    if t.minLevel == nil then t.minLevel = 8 end
    if t.xp == nil then t.xp = 500 end
    t.home = t.home or "m1411"
    t.zone = t.zone or (t.home:match("^m(%d+)$") and tonumber(t.home:match("^m(%d+)$")))
    t.starts = t.starts or { npc = { 1 }, object = {}, item = {} }
    t.ends = t.ends or { npc = { 1 }, object = {} }
    for _, k in ipairs({ "preAll", "preAny", "children", "group", "exclusive", "breadcrumbs", "opens", "suggest",
                          "untilDone", "startingWith", "disabledBy", "needItems", "objectives" }) do
      t[k] = t[k] or {}
    end
    t.src = t.src or { name = "base", level = "base", minLevel = "base" }
    t.xpSrc, t.flags, t.special = t.xpSrc or "trace", t.flags or 0, t.special or 0
    extra[id] = t
  end
  for id, t in pairs(extra) do
    local function op(p) if extra[p] then table.insert(extra[p].opens, id) end end
    for _, p in ipairs(t.preAll) do op(math.abs(p)) end
    for _, p in ipairs(t.preAny) do op(p) end
    if t.parent then op(t.parent) end
  end
  for _, t in pairs(extra) do table.sort(t.opens) end
  local baseQuest, baseIds = DB.quest, DB.questIds
  function DB.quest(id, side)
    if extra[id] then return extra[id] end
    return baseQuest(id, side)
  end
  function DB.questIds()
    local ids = baseIds()
    for id in pairs(extra) do ids[#ids + 1] = id end
    table.sort(ids)
    return ids
  end
  local baseFind = DB.find
  function DB.find(text)
    local cur = DB.questIds
    DB.questIds = baseIds              -- the shared set's find walks its own ids
    local okF, res = pcall(baseFind, text)
    DB.questIds = cur
    if not okF then error(res) end
    local t = tostring(text):lower()
    for id, q in pairs(extra) do
      if q.name:lower():find(t, 1, true) then res.quests[#res.quests + 1] = id end
    end
    table.sort(res.quests)
    return res
  end
  return DB
end

function F.dir()
  local d = arg and arg[1] or "KoboldsCandle"
  return (d:gsub("[/\\]$", ""))
end

return F
