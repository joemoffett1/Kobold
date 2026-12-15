-- tests/lua/zonelist_data_test.lua: the zone list's Dungeons, Raids and Battlegrounds over the shipped data
-- (ticket P2-040, 2026-11-22). The owner saw Dire Maul four times, Blackrock Depths twice, Sunken Temple beside The
-- Temple of Atal'Hakkar, Gnomeregan among the raids, Molten Core among the dungeons and the battlegrounds among both.
--   luajit tests/lua/zonelist_data_test.lua KoboldsCandle
-- Holds: each instance is one line; its group follows the kind the data ships (the client's Map.InstanceType, set
-- in the kobold-db workshop); battlegrounds have a group of their own, after Unconfirmed dungeons (empty since
-- 2026-12-13, so after Raids in the list); a battleground's
-- quests are labelled PvP and never Dungeon or Raid by their zone; every quest is on some line of the list.

local ADDON = arg[1] or "KoboldsCandle"
local total, failed = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then failed = failed + 1; io.write("  FAIL ", tostring(msg), "\n") end
  return cond
end
local function eq(a, b, msg) return check(a == b, tostring(msg) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

KoboldsCandleNS = {}
NS = KoboldsCandleNS
assert(dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua").load())   -- the data addon (Kobold DB)
for _, f in ipairs({ "DB.lua", "Core.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua" }) do
  local h = io.open(ADDON .. "/" .. f, "r")
  if h then h:close(); dofile(ADDON .. "/" .. f) end
end
local DB, M, Lb = NS.DB, NS.Model, NS.Labels

-- the client's continents, as C_Map.GetMapInfo would answer for the two the data's zones sit on
local CONT = { [1414] = "Kalimdor", [1415] = "Eastern Kingdoms" }
local env = { side = "A", mapInfo = function(m)
  if CONT[m] then return { name = CONT[m], parent = 947 } end
  if m == 947 then return { name = "Azeroth" } end
  return nil                        -- no dungeon, raid or battleground map answers here: they are grouped by kind
end }
local rows = M.zoneList(env, { counts = false, ranges = false })
local by, groups = {}, {}
for _, r in ipairs(rows) do
  by[r.key] = r
  groups[r.group] = groups[r.group] or {}
  table.insert(groups[r.group], r)
end

-- 1. one line per instance
for _, g in ipairs({ "Dungeons", "Raids", "Unconfirmed dungeons", "Battlegrounds" }) do
  local seen, twice = {}, {}
  for _, r in ipairs(groups[g] or {}) do
    if seen[r.name] then twice[#twice + 1] = r.name .. " (" .. seen[r.name] .. ", " .. r.key .. ")" end
    seen[r.name] = r.key
  end
  check(#twice == 0, g .. ": no name is listed twice: " .. table.concat(twice, "; "))
end
for _, k in ipairs({ "m235", "m236", "m237", "m243", "d1477" }) do
  check(by[k] == nil and DB.zone(k) == nil, k .. " is no line of its own (a second record of one instance)")
end
local function named(group, name)
  local n = 0
  for _, r in ipairs(groups[group] or {}) do if r.name == name then n = n + 1 end end
  return n
end
eq(named("Dungeons", "Dire Maul"), 1, "Dire Maul is listed once, under Dungeons")
eq(named("Dungeons", "Blackrock Depths"), 1, "Blackrock Depths is listed once, under Dungeons")
eq(named("Dungeons", "Sunken Temple"), 1, "Sunken Temple is listed once, under Dungeons")
eq(named("Dungeons", "The Temple of Atal'Hakkar"), 0, "and not a second time under its other name")

-- 2. the groups
eq(by.m226 and by.m226.group, "Dungeons", "Gnomeregan is under Dungeons")
eq(by.m232 and by.m232.group, "Raids", "Molten Core is under Raids")
for k, name in pairs({ m1459 = "Alterac Valley", m1460 = "Warsong Gulch", m1461 = "Arathi Basin" }) do
  eq(by[k] and by[k].group, "Battlegrounds", name .. " is under Battlegrounds")
  eq(by[k] and by[k].kind, "battleground", name .. " is a battleground in the data")
end
eq(#(groups.Dungeons or {}), 28, "28 dungeons (23 of the original game, 5 new in Forever)")
-- 2026-12-13 (kobold-db refresh of 12-11 to 12-13): the owner saw Hyjal Summit (d16597) and The Barrow Deeps (d16871)
-- open in game, so they moved from Unconfirmed to Raids (7 -> 9); the 14 instances not known in WoW Forever are no
-- longer shipped, so the Unconfirmed dungeons group is empty (14 -> 0).
eq(#(groups.Raids or {}), 9, "9 raids (the 7 of before, Hyjal Summit and The Barrow Deeps)")
eq(#(groups["Unconfirmed dungeons"] or {}), 0, "0 unconfirmed (none shipped since 2026-12-13)")
eq(#(groups.Battlegrounds or {}), 3, "3 battlegrounds")
eq(by.d2257 and by.d2257.group, "Other", "the Deeprun Tram (no instance in the client's Map table) is under Other")
local order = {}
for i, g in ipairs(M.GROUP_ORDER) do order[g] = i end
check(order["Unconfirmed dungeons"] and order.Battlegrounds == order["Unconfirmed dungeons"] + 1
  and order.Classes == order.Battlegrounds + 1, "Battlegrounds come after Unconfirmed dungeons, before Classes")

-- 3. each instance with its quests; nothing lost
-- 2026-11-30 (kobold-db ticket P3-055, QuestieDB's data of 2026-11-29): Blackrock Depths 42 -> 43 (82062 is
-- filed there now), Gnomeregan 22 -> 21 (80325 is on Questie's leave-out list now), Warsong Gulch 30 -> 32 (96913
-- and 96914 moved in from Azshara), Arathi Basin 38 -> 39 (96915 is new)
-- 2026-12-13 (QuestieDB's data updated in kobold-db): Dire Maul 35 -> 36 (98685 is new), Arathi Basin 39 -> 40
-- (96916 is new)
local WANT = { m234 = 36, m242 = 43, m220 = 9, m226 = 21, m232 = 7, m230 = 29, m219 = 12, m301 = 6,
  m1459 = 66, m1460 = 32, m1461 = 40 }
for k, n in pairs(WANT) do
  local z = DB.zone(k)
  eq(z and #z.quests, n, k .. " (" .. tostring(z and z.name) .. ") lists its quests")
end
local listed, nq = {}, 0
for _, r in ipairs(rows) do
  local z = DB.zone(r.key)
  for _, id in ipairs(z and z.quests or {}) do if not listed[id] then listed[id] = true; nq = nq + 1 end end
end
local ids = DB.questIds()
local missing = 0
for _, id in ipairs(ids) do if not listed[id] then missing = missing + 1 end end
eq(missing, 0, "every shipped quest (" .. #ids .. ") is on some line of the zone list")
eq(nq, #ids, "and the list holds no quest the data does not ship")

-- 4. labels: a battleground's quests are PvP, not Dungeon or Raid by their zone
local bad, pvp, n = {}, 0, 0
for _, k in ipairs({ "m1459", "m1460", "m1461" }) do
  for _, id in ipairs(DB.zone(k).quests) do
    local q = DB.quest(id, "A")
    local has = {}
    for _, l in ipairs(Lb.of(q, "A")) do has[l.key] = true end
    n = n + 1
    if has.pvp then pvp = pvp + 1 end
    local flagRaid = type(q.flags) == "number" and math.floor(q.flags / Lb.FLAG_RAID) % 2 == 1
    if (has.dungeon and q.tag ~= "dungeon") or (has.raid and q.tag ~= "raid" and not flagRaid) then
      bad[#bad + 1] = id
    end
  end
end
eq(pvp, n, "every battleground quest (" .. n .. ") is labelled PvP")
check(#bad == 0, "no battleground quest is labelled Dungeon or Raid because of its zone: " .. table.concat(bad, ", "))

-- 5. only the dungeons and raids known to be in WoW Forever (owner, 2026-12-13: the open raids are Onyxia's Lair, Hyjal
-- Summit and The Barrow Deeps). Sections 1 to 4 ran WITHOUT the Compendium part (KoboldDB_Compendium not installed,
-- the owner's game until his next install): nothing hidden, 9 raids. Now with the part (snapshot 2026-12-13b):
-- Model.placeHidden asks KoboldDB.hidden("place", zone KEY).
local CLOSED = { m166 = "Naxxramas", m232 = "Molten Core", m233 = "Zul'Gurub", m247 = "Ruins of Ahn'Qiraj",
  m287 = "Blackwing Lair", m320 = "Ahn'Qiraj" }
local OPEN_RAIDS = { m248 = "Onyxia's Lair", d16597 = "Hyjal Summit", d16871 = "The Barrow Deeps" }
for k in pairs(CLOSED) do eq(M.placeHidden(k), false, k .. ": nothing hidden without the part") end
local kdb2 = dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua")
local okP, whyP = kdb2.part("KoboldDB_Compendium")
if check(okP, "the Compendium part loads (" .. tostring(whyP) .. ")") then
  -- the id: the zone key, not its map number (233 is Zul'Gurub's uiMapID; the part lists its instance as 309)
  eq(KoboldDB.hidden("place", "m233"), true, "the part hides Zul'Gurub by its zone key \"m233\"")
  eq(KoboldDB.hidden("place", 233), false, "and not by the uiMapID 233 (its instance map id is 309)")
  eq(KoboldDB.hidden("place", 309), true, "309, Zul'Gurub's instance map id, is the part's other name for it")
  local rows2 = M.zoneList(env, { counts = false, ranges = false })
  local by2, groups2 = {}, {}
  for _, r in ipairs(rows2) do
    by2[r.key] = r
    groups2[r.group] = groups2[r.group] or {}
    table.insert(groups2[r.group], r)
  end
  for k, name in pairs(CLOSED) do
    eq(DB.zone(k) and DB.zone(k).name, name, k .. " is " .. name .. " in the data")
    eq(M.placeHidden(k), true, name .. " is hidden")
    check(by2[k] == nil, name .. " has no line in the zone list")
    local fk = M.findZone(name, env)
    check(fk ~= k, name .. " is not found by name (got " .. tostring(fk) .. ")")   -- "Ahn'Qiraj" finds s365, the quest category
  end
  for k, name in pairs(OPEN_RAIDS) do
    eq(M.placeHidden(k), false, name .. " is not hidden")
    eq(by2[k] and by2[k].group, "Raids", name .. " is under Raids")
  end
  eq(#(groups2.Raids or {}), 3, "3 raids: Onyxia's Lair, Hyjal Summit, The Barrow Deeps")
  eq(#(groups2.Dungeons or {}), 28, "every one of the 28 dungeons stays")
  for _, r in ipairs(groups.Dungeons or {}) do eq(M.placeHidden(r.key), false, r.name .. " (5-player) is not hidden") end
  eq(#(groups2.Battlegrounds or {}), 3, "the 3 battlegrounds stay")
  eq(groups2["Unconfirmed dungeons"], nil, "no Unconfirmed group")
  eq(#rows2, #rows - 6, "the list is 6 lines shorter (" .. #rows .. " -> " .. #rows2 .. ")")
  -- a quest the data says IS in the game but filed under a hidden raid: Confront Yeh'kinya 8181 (home Zul'Gurub). It is
  -- not hidden itself; it is still listed where it starts: Tanaris (m1446), in the "starts here" section, its row
  -- saying it belongs to Zul'Gurub. (At my level lists by home zone, so it is not there; recorded, no rule invented.)
  eq(M.notInGameHidden(8181, env), false, "8181 is in the game (the collector recorded it)")
  eq(DB.quest(8181, "A").home, "m233", "8181 is filed under Zul'Gurub")
  local inStarts = false
  for _, id in ipairs(DB.zone("m1446").startsHere or {}) do if id == 8181 then inStarts = true end end
  check(inStarts and by2.m1446 ~= nil, "8181 starts in Tanaris (m1446), which is listed")
  local sec
  for _, r in ipairs(M.questRows("m1446", { side = "A", level = 60, done = {}, log = {} }) or {}) do
    if r.id == 8181 then sec = r.section end
  end
  eq(sec, "startsHere", "8181 is a row of Tanaris's list, under \"starts here\"")
end

-- 6. the part absent again: nothing hidden (the reader is asked at each call)
assert(dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua").load(true))
eq(KoboldDB.hidden, nil, "a fresh load without the part has no KoboldDB.hidden")
eq(M.placeHidden("m233"), false, "without the part Zul'Gurub is not hidden")

print(string.format("zonelist_data_test: %d checks, %d failed", total, failed))
os.exit(failed == 0 and 0 or 1)
