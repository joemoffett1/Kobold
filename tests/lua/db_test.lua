-- tests/lua/db_test.lua: NS.DB over the data addon (Kobold DB, tests/lua/kdb.lua; no sources/ needed). PLAN.md M0 tests.
--   luajit tests/lua/db_test.lua KoboldsCandle
-- Fixtures as of QuestieDB 4dbb824. Exits non-zero on a failure; prints one summary line.

local ADDON = arg[1] or "KoboldsCandle"
KoboldsCandleNS = {}
-- NS.saved is a stand-in for Core's (PLAN 3.2: DB reads the saved table only inside functions): it counts calls,
-- so loading DB.lua can be shown to make none, and it serves an empty collect table until the overlay checks.
local savedCalls, SAVED = 0, { collect = {} }
KoboldsCandleNS.saved = function() savedCalls = savedCalls + 1 return SAVED end
assert(dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua").load())   -- the data addon (Kobold DB)
dofile(ADDON .. "/DB.lua")
local NS = KoboldsCandleNS
local DB = NS.DB
local loadCalls = savedCalls

local total, failed = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then
    failed = failed + 1
    io.write("  FAIL ", msg, "\n")
  end
end
local function has(list, x)
  for _, v in ipairs(list or {}) do if v == x then return true end end
  return false
end

-- the decoder on its own --------------------------------------------------------------------------------
do
  local v = DB.decode("[1,~,3,-2.5,5'a,b]c,[],{}]")
  check(v and v[1] == 1 and v[2] == nil and v[3] == 3 and v[4] == -2.5 and v[5] == "a,b]c", "decode list with nil, float, string")
  check(type(v[6]) == "table" and next(v[6]) == nil and type(v[7]) == "table", "decode empty list and map")
  local m = DB.decode("{1:2,4'name:[56.33,47.52]}")
  check(m and m[1] == 2 and m.name and m.name[1] == 56.33 and m.name[2] == 47.52, "decode map with number and string keys")
  check(DB.decode("~") == nil and DB.decode(nil) == nil and DB.decode("[") == nil, "decode nil and broken input")
  check(DB.decode("0'") == "", "decode empty string")
end

-- every view holds the fixtures where the quest exists for that side --------------------------------------
local function views(id)
  local out = {}
  for _, side in ipairs({ "A", "H" }) do
    local q = DB.quest(id, side)
    if q and (q.side == nil or q.side == side) then out[#out + 1] = q end
  end
  return out
end

do
  local vs = views(788)
  check(#vs >= 1, "788 exists in a view")
  for _, q in ipairs(vs) do
    check(q.name == "Cutting Teeth", "788 name")
    check(has(q.starts.npc, 3143) and has(q.ends.npc, 3143), "788 starter and ender NPC 3143")
    check(q.minLevel == 1 and q.level == 2, "788 min level 1, level 2")
    local found = false
    for _, o in ipairs(q.objectives) do if o.kind == "npc" and o.id == 3098 then found = true end end
    check(found, "788 creature objective 3098")
  end

  vs = views(2)
  check(#vs >= 1, "2 exists in a view")
  for _, q in ipairs(vs) do
    check(q.name == "Sharptalon's Claw" and q.level == 30 and q.minLevel == 20 and q.xp == 2450,
      "2 Sharptalon's Claw: level 30, min 20, XP 2450 (got " .. tostring(q.level) .. "/" .. tostring(q.minLevel) .. "/" .. tostring(q.xp) .. ")")
  end

  vs = views(16)
  check(#vs >= 1, "16 exists in a view")
  for _, q in ipairs(vs) do
    check(q.name == "Give Gerard a Drink", "16 name")
    check(q.side == "A" and q.races and q.races[9] == true, "16 Alliance, races include Skyborne Alliance")
    check(q.special and q.special % 2 == 1, "16 repeatable")
    local found = false
    for _, o in ipairs(q.objectives) do if o.kind == "item" and o.id == 159 then found = true end end
    check(found, "16 item objective 159")
  end
  check(DB.quest(16, "H") and DB.quest(16, "H").side == "A", "16 is in the Horde view as an Alliance quest")

  for _, side in ipairs({ "A", "H" }) do
    local n = DB.npc(234, side)
    check(n and n.name == "Gryan Stoutmantle" and n.side == "A", "NPC 234 Gryan Stoutmantle, side A (" .. side .. ")")
    local near = false
    for _, p in ipairs(n and n.spawns[1436] or {}) do
      if math.abs(p[1] - 56.33) <= 0.1 and math.abs(p[2] - 47.52) <= 0.1 then near = true end
    end
    check(near, "NPC 234 spawn near 56.33, 47.52 on Westfall (1436), " .. side)
  end

  local NEW = { [2482] = "Mount Hyjal", [2521] = "Zephras Isle", [2524] = "Darkspear Islands", [2548] = "Riverglades",
    [2652] = "Shen'dralas" }
  for map, name in pairs(NEW) do
    local z = DB.zone("m" .. map)
    check(z and z.name == name and z.kind == "zone" and z.map == map,
      "map " .. map .. " is a zone named " .. name .. " (got " .. tostring(z and z.name) .. ")")
  end
end

-- structure: opens is the exact reverse of preAll / preAny / parent; no prerequisite cycle; homes ------------
local ids = DB.questIds()
check(#ids > 5000, "more than 5,000 quests (" .. #ids .. ")")
for _, side in ipairs({ "A", "H" }) do
  local expect, edges = {}, {}
  local bad, decodeFail = 0, 0
  for _, id in ipairs(ids) do
    local q = DB.quest(id, side)
    if not q then decodeFail = decodeFail + 1 else
      local pre = {}
      for _, p in ipairs(q.preAll) do pre[math.abs(p)] = true end
      for _, p in ipairs(q.preAny) do pre[math.abs(p)] = true end
      if q.parent then pre[q.parent] = true end
      for p in pairs(pre) do
        if DB.quest(p, side) then
          expect[p] = expect[p] or {}
          expect[p][id] = true
        end
        edges[p] = edges[p] or {}
        edges[p][#edges[p] + 1] = id
      end
      for _, name in ipairs(DB.QUEST_LISTS) do
        if type(q[name]) ~= "table" then bad = bad + 1 end
      end
      if type(q.src) ~= "table" or type(q.starts) ~= "table" or type(q.home) ~= "string" then bad = bad + 1 end
    end
  end
  check(decodeFail == 0, side .. ": every quest decodes (" .. decodeFail .. " failed)")
  check(bad == 0, side .. ": list fields are tables, src / starts / home present (" .. bad .. " bad)")
  local mismatch = 0
  for _, id in ipairs(ids) do
    local q = DB.quest(id, side)
    local got = {}
    for _, o in ipairs(q.opens) do got[o] = true end
    for o in pairs(got) do if not (expect[id] and expect[id][o]) then mismatch = mismatch + 1 end end
    for o in pairs(expect[id] or {}) do if not got[o] then mismatch = mismatch + 1 end end
  end
  check(mismatch == 0, side .. ": opens is the exact reverse of preAll / preAny / parent (" .. mismatch .. " off)")
  -- no cycle left
  local color, cycles = {}, 0
  local function visit(n)
    color[n] = 1
    for _, m in ipairs(edges[n] or {}) do
      if color[m] == 1 then cycles = cycles + 1
      elseif not color[m] then visit(m) end
    end
    color[n] = 2
  end
  for n in pairs(edges) do if not color[n] then visit(n) end end
  check(cycles == 0, side .. ": no prerequisite cycle is left uncut (" .. cycles .. ")")
end
for _, c in ipairs(DB.cuts) do
  local q = DB.quest(c.to, "A")
  local still = q and (has(q.preAll, c.from) or has(q.preAny, c.from) or q.parent == c.from)
  check(not still, "cut edge " .. tostring(c.from) .. " -> " .. tostring(c.to) .. " is gone")
  check(c[1] == c.from and c[2] == c.to, "cut readable both ways")
end

-- zones
local keys = DB.zones()
check(#keys > 50, "more than 50 zones and categories")
local inZone, homeless = {}, 0
for _, k in ipairs(keys) do
  local z = DB.zone(k)
  check(z and z.key == k and type(z.name) == "string" and type(z.quests) == "table", "zone " .. k .. " decodes")
  for _, id in ipairs(z and z.quests or {}) do inZone[id] = true end
end
for _, id in ipairs(ids) do if not inZone[id] then homeless = homeless + 1 end end
check(homeless == 0, "every quest is listed in a zone (" .. homeless .. " not)")
check(DB.zone("nope") == nil and DB.quest(-5) == nil and DB.quest(99999999) == nil and DB.npc("x") == nil,
  "unknown keys give nil")

-- names, sets, meta, find
check(DB.raceSet(2) == 2 and DB.raceSet(95) == 9 and DB.raceSet(96) == 10 and DB.raceSet(10) == nil, "raceSet")
check(DB.classSet(11) == 11 and DB.classSet(6) == nil, "classSet")
check(type(DB.meta.built) == "string" and type(DB.meta.questiedb) == "string" and DB.meta.counts.quests == #ids,
  "meta: built, commits, counts")
local f = DB.find("cutting teeth")
check(has(f.quests, 788), "find quest by name")
check(has(DB.find("Gryan").npcs, 234), "find NPC by name")
check(DB.sortGroup(-81) == "class" and DB.sortGroup(-24) == "profession", "sortGroup")
check(DB.faction(81) == "Thunder Bluff", "faction name")
local it = DB.item(159)
check(it and type(it.name) == "string" and type(it.vendors) == "table", "item 159 decodes")

-- reward and choice items are shipped with their names (a reward-only item: name, class, empty lists)
do
  local q = DB.quest(11, "A")
  local named, total = 0, 0
  for _, p in ipairs(q and q.reward and q.reward.choices or {}) do
    total = total + 1
    local item = DB.item(p[1])
    if item and type(item.name) == "string" and type(item.vendors) == "table" and type(item.drops) == "table" then
      named = named + 1
    end
  end
  check(total == 3 and named == 3, "quest 11's three choice items are named (" .. named .. " of " .. total .. ")")
  check(DB.item(2249) and DB.item(2249).name == "Militia Buckler", "item 2249 Militia Buckler")
end

-- one home per faction's view: the library quests are Stormwind's for the Alliance, Undercity's for the Horde
do
  local function has2(l, x) for _, v in ipairs(l) do if v == x then return true end end return false end
  check(has2(DB.zone("m1453").quests, 78124) and has2(DB.zone("m1458").quests, 78124),
    "without a side both zones list 78124 (both factions' quests)")
  check(has2(DB.zone("m1453", "A").quests, 78124) and not has2(DB.zone("m1458", "A").quests, 78124),
    "Alliance view: 78124 in Stormwind only")
  check(has2(DB.zone("m1458", "H").quests, 78124) and not has2(DB.zone("m1453", "H").quests, 78124),
    "Horde view: 78124 in Undercity only")
  for _, side in ipairs({ "A", "H" }) do
    local seen, twice = {}, 0
    for _, k in ipairs(DB.zones()) do
      for _, id in ipairs(DB.zone(k, side).quests) do
        if seen[id] then twice = twice + 1 end
        seen[id] = true
      end
    end
    check(twice == 0, side .. " view: every quest has one home (" .. twice .. " in two zones)")
  end
  check(DB.zone("m1411", "H") == DB.zone("m1411"), "a zone with no one-view quest is the same record")
end

-- a faction inferred from the givers is marked as such. Until 2026-11-30 the origin was "giver" (Kobold DB's own
-- rule, on a quest only the second sweep knew). QuestieDB's data of 2026-11-29 lists the quest and works the side
-- out from the same Alliance-only giver itself, so the origin is QuestieDB's ("fix"); Kobold DB's rule now finds
-- no quest left to mark (kobold-db ticket P3-055).
check(DB.quest(84151, "H").side == "A" and (DB.quest(84151, "H").src.side == "giver" or DB.quest(84151, "H").src.side == "fix"),
  "84151: side A from its Alliance-only giver, origin giver or QuestieDB's")

-- the player's own readings laid over the data, live (PLAN 3.2, M3; saved shapes of PLAN 3.6) -----------------
check(loadCalls == 0, "loading DB.lua does not read the saved table (" .. loadCalls .. " calls)")
local shipped788 = DB.quest(788, "H")
check(shipped788 and type(shipped788.src.name) == "string" and shipped788.name == "Cutting Teeth",
  "empty collect: the shipped record")
local SHIPPED_NAME_SRC = shipped788.src.name   -- the shipped origin may itself be "game" since the mining sweep

-- the collector's change signal is wired by DB itself, once, when it first reads the saved table
local onChangeFn, onChangeCalls = nil, 0
NS.Collect = { onChange = function(fn) onChangeFn = fn; onChangeCalls = onChangeCalls + 1 end }
local resets = { hubs = 0, chains = 0 }
NS.Model = { resetHubs = function() resets.hubs = resets.hubs + 1 end }
NS.Chains = { reset = function() resets.chains = resets.chains + 1 end }

local R = {
  t = "Cutting Teeth (read in game)", lv = 3, tag = 1, tagName = "Elite", elite = true, group = 3, type = 1,
  obj = "Kill 10 boars.", desc = "A long text.", objs = { { "Mottled Boar slain: 0/10", "monster", 10 } },
  money = 123, items = "159:2", choices = "", spells = "",
  giver = "n:999", gmap = 1411, gx = 50, gy = 60, gsub = "Valley of Trials",
  ender = "o:55", emap = 1411, ex = 51, ey = 61, esub = "Valley of Trials",
  side = "H", build = 70938, day = 20000,
}
SAVED = { collect = { quests = { [788] = R }, turnins = {}, npcs = {} } }
DB.reset()
local q = DB.quest(788, "H")
check(onChangeCalls == 1 and type(onChangeFn) == "function", "DB registered with NS.Collect.onChange once")
check(q.name == R.t and q.src.name == "game", "title from the game, origin game")
check(q.level == 3 and q.src.level == "game", "level from the game")
check(q.tag == "elite" and q.src.tag == "game" and q.elite == true and q.groupSize == 3, "tag, elite, group size")
check(q.text == "Kill 10 boars." and q.src.text == "game" and q.desc == "A long text.", "texts from the game")
check(q.reward and q.reward.money == 123 and q.reward.items[1][1] == 159 and q.reward.items[1][2] == 2
  and #q.reward.choices == 0 and q.src.reward == "game", "rewards from the game (\"\" = no choices)")
check(q.starts.npc[1] == 999 and has(q.starts.npc, 3143) and q.src.starts == "game", "giver first, shipped kept")
check(q.ends.object[1] == 55 and has(q.ends.npc, 3143) and q.src.ends == "game", "ender from the game")
check(q.giverAt and q.giverAt.map == 1411 and q.giverAt.x == 50 and q.giverAt.sub == "Valley of Trials"
  and q.enderAt and q.enderAt.y == 61, "where the game showed giver and ender")
check(q.minLevel == shipped788.minLevel and q.src.minLevel == shipped788.src.minLevel, "fields not read keep origin")
check(shipped788.name == "Cutting Teeth" and shipped788.src.name == SHIPPED_NAME_SRC, "the shipped record is not changed")
check(DB.quest(788, "H") == q, "the merged record is cached")
local qa = DB.quest(788, "A")
check(qa.name == R.t and not has(qa.starts.npc, 999) and qa.giverAt == nil,
  "a Horde reading's giver is not laid over the Alliance view; its title is")
check(q.xp == shipped788.xp and q.src.xp == shipped788.src.xp, "no turn-in: XP stays shipped")

-- full XP from turn-ins: only at or below the quest's level (3 here) and below 60
SAVED.collect.turnins = { "1000;788;2;95;5;30", "1001;788;9;10;5;20", "garbage", 5 }
q = DB.quest(788, "H")
check(q.xp == 95 and q.src.xp == "game" and q.xpSrc == "game", "full XP from a turn-in at level 2 (" .. tostring(q.xp) .. ")")
SAVED.collect.turnins = { "1001;788;9;10;5;20" }
q = DB.quest(788, "H")
check(q.xp == shipped788.xp and q.src.xp == shipped788.src.xp, "a turn-in above the quest's level is not full XP")

-- a reading changed in place is seen without a refresh
R.t = "Renamed in place"
check(DB.quest(788, "H").name == "Renamed in place", "a reading changed in place is picked up")
DB.quest(788, "A")

-- refresh: Model's hubs always, Chains only when a title changed
resets.hubs, resets.chains = 0, 0
check(DB.refresh(788) == false and resets.hubs == 1 and resets.chains == 0, "refresh, nothing renamed")
R.t = "Renamed again"
onChangeFn(788)
check(resets.hubs == 2 and resets.chains == 1, "the collector's signal refreshes; a new title resets Chains")
check(DB.refresh() == false and resets.hubs == 3, "refresh of everything")
-- the collector's fn(questId, kind, key): npc = hub texts only; offer / explored / edge / taxi = nothing
resets.hubs, resets.chains = 0, 0
onChangeFn(nil, "npc", "n:3143")
check(resets.hubs == 1 and resets.chains == 0, "an NPC reading refreshes the hubs only")
onChangeFn(nil, "offer", "n:3143"); onChangeFn(nil, "explored", 1411); onChangeFn(nil, "edge", "1411>1412")
onChangeFn(nil, "taxi", 23)
check(resets.hubs == 1 and resets.chains == 0, "offers, map pieces, moves and flight points refresh nothing")
R.t = "Turned in"
onChangeFn(788, "turnin")
check(resets.hubs == 2 and resets.chains == 1 and DB.quest(788, "A").name == "Turned in",
  "a turn-in refreshes that quest")

-- a quest the shipped data lacks is still nil; another faction-split view unaffected
SAVED.collect.quests[99999999] = { t = "Not in the data" }
check(DB.quest(99999999) == nil, "a reading for a quest not in the data gives no record")

-- corrupt or odd saved tables never break DB.quest
local function sameAsShipped(label)
  DB.reset()
  local ok, qq = pcall(DB.quest, 788, "H")
  check(ok and qq and qq.name == "Cutting Teeth" and qq.src.name == SHIPPED_NAME_SRC, label)
end
SAVED = { collect = "x" }; sameAsShipped("collect not a table")
SAVED = { collect = { quests = 5 } }; sameAsShipped("collect.quests not a table")
SAVED = { collect = { quests = { [788] = "bad" } } }; sameAsShipped("a reading that is not a table")
SAVED = { collect = { quests = { [788] = { t = 5, lv = "x", items = 7, choices = {}, giver = "zzz", gmap = "a",
  elite = "yes", group = "3" } }, turnins = "no" } }
sameAsShipped("every field of the wrong type")
SAVED = nil; sameAsShipped("no saved table")
NS.saved = function() error("broken") end; sameAsShipped("NS.saved raises")
NS.saved = nil; sameAsShipped("NS.saved absent (plain LuaJIT)")
NS.saved = function() savedCalls = savedCalls + 1 return SAVED end

-- hub names: the live readings (collect.npcs, quest givers) and the shipped ones (misc.hubs)
SAVED = { collect = { npcs = { ["n:1"] = "Bob;1411;51;61;Valley of Trials", ["n:2"] = "Odd;Name;1411;20;20;Sen'jin Village",
  ["n:3"] = "Nobody;1411;80;80;", ["n:4"] = 7 }, quests = { [5] = { gmap = 1412, gx = 40, gy = 40, gsub = "Bloodhoof" } } } }
DB.reset()
check(DB.hubName(1411, 52, 60) == "Valley of Trials", "hub name from an NPC reading")
check(DB.hubName(1411, 22, 21) == "Sen'jin Village", "a name holding ';' still parses")
check(DB.hubName(1411, 80, 80) == nil, "an empty sub-zone text names nothing")
check(DB.hubName(1411, 60, 70) == nil, "more than 6 map units away: nil")
check(DB.hubName(1412, 41, 39) == "Bloodhoof", "hub name from a quest's giver reading")
check(DB.hubName(9999, 1, 1) == nil and DB.hubName(nil, 1, 1) == nil, "unknown map or bad arguments: nil")
KoboldDB.raw.core.world.hubs = "{1411:[[10,10,6'Shrine]]}"
DB.reset()
check(DB.hubName(1411, 11, 11) == "Shrine" and DB.hubName(1411, 51, 61) == "Valley of Trials", "shipped hub names too")
KoboldDB.raw.core.world.hubs = nil
SAVED = { collect = {} }
DB.reset()
check(DB.hubName(1411, 52, 60) == nil, "no readings: no hub name")

-- Flight points (KoboldDB core, DataFlight.lua: the client's TaxiNodes, 2026-11-21)
check(type(DB.flightPoints) == "function", "DB.flightPoints exists with this data addon")
if type(DB.flightPoints) == "function" then
  local fp = DB.flightPoints(1413)
  check(#fp == 3 and fp[1].id == 25 and fp[2].id == 77 and fp[3].id == 80, "The Barrens: nodes 25, 77, 80")
  local cr = fp[1] or {}
  check(cr.name == "Crossroads, The Barrens" and cr.x == 51.5 and cr.y == 30.41 and cr.side == "H" and cr.map == 1413,
    "Crossroads at 51.5, 30.41, Horde")
  check(fp[3] and fp[3].side == "both", "Ratchet: both sides")
  check(#DB.flightPoints(1411) == 0, "Durotar: none (Orgrimmar's node is on the city map)")
  local og = DB.flightPoints(1454)
  check(#og == 1 and og[1].id == 23 and og[1].side == "H", "Orgrimmar's city map: one node, 23, Horde")
  local none = DB.flightPoints(99999)
  check(type(none) == "table" and #none == 0, "unknown map: an empty list")
end
local n23 = DB.flightPoint(23)
check(n23 and n23.id == 23 and n23.name == "Orgrimmar, Durotar" and n23.map == 1454 and n23.side == "H"
  and n23.cmap == 1414, "DB.flightPoint(23): Orgrimmar, on Kalimdor too")
check(DB.flightPoint(99999) == nil, "DB.flightPoint of an unknown node: nil")

print(string.format("db_test: %d checks, %d failed", total, failed))
os.exit(failed == 0 and 0 or 1)
