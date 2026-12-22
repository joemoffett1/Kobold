-- DB.lua: Candle's reader of the shipped data. PLAN.md 3.4 / 3.5. Since 2026-11-17 (Kobold DB step 1) the data
-- itself is in the shared database addon: KoboldDB (zones, maps, factions) and KoboldDB_Quests (the packed quests,
-- NPCs, objects, items and chains, and their reader), plus KoboldDB_Text. All three are required, so the game loads
-- them first. This file is a thin layer over them that returns EXACTLY what it returned when the data was Candle's
-- own Data*.lua, and keeps what is Candle's: the player's own saved readings laid over a quest (below), the race
-- and class sets, the live hub names. Makes no game call. When the data addon is not loaded every reader answers
-- nil / empty, as with no data files. Every record returned is shared and cached: callers must not change it.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local DB = {}
NS.DB = DB

local type, tonumber, tostring, pairs, ipairs, pcall, floor = type, tonumber, tostring, pairs, ipairs, pcall, math.floor

-- the data addon: a global table its folders set when they loaded before this file
local K = type(KoboldDB) == "table" and type(KoboldDB.decode) == "function" and KoboldDB or nil
local KQ = K and type(K.part) == "function" and K.part("Quests") or nil
if type(KQ) ~= "table" then KQ = nil end
-- what was found at load: "KoboldDB" (core and quests), "KoboldDB only" (no KoboldDB_Quests) or "none"
DB.source = K and (KQ and "KoboldDB" or "KoboldDB only") or "none"
DB.api = K and K.api or nil

-- A mixed install with an older core can still read quests through the part.
function DB.mineIds() if K and K.mineIds then return K.mineIds() end end
function DB.credits() return K and K.credits and K.credits() or {} end

-- The field lists of the packed records (KoboldDB_Quests/Quests.lua's; tests/lua/db_test.lua checks the decode).
DB.QUEST_FIELDS = KQ and KQ.QUEST_FIELDS or {}
DB.QUEST_LISTS = KQ and KQ.QUEST_LISTS or {}
DB.NPC_FIELDS = KQ and KQ.NPC_FIELDS or {}
DB.OBJECT_FIELDS = KQ and KQ.OBJECT_FIELDS or {}
DB.ITEM_FIELDS = KQ and KQ.ITEM_FIELDS or {}
-- Where an item's raw quest estimate is from (item.chanceSrc[npcId]). Only DB.dropRate chooses a display value.
-- "server" a reconstructed server database, "observed" Wowhead's loot statistics, "fix" a hand correction in QuestieDB.
DB.CHANCE_SRC = { p = "server", w = "observed", m = "fix" }
DB.ZONE_FIELDS = { "name", "map", "kind", "quests", "startsHere", "entrance", "group", "only", "startsOnly" }
-- "giver": q.side inferred by the build from who gives the quest (stated by no source; shown ~)
DB.ORIGINS = { c = "classic", b = "base", t = "trace", f = "fix", w = "wowhead", g = "game", n = "giver" }

-- Candle's race and class indices (PLAN 3.4; the same order as NS.Rules.RACES / CLASSES).
-- Race index 1..8 = the game's race id; Skyborne: game race id 95 (Alliance) = 9, 96 (Horde) = 10
-- (QuestieDB src/corrections/enum/expansions.lua, raceMaskById). Class index = the game's class id.
local RACE_OF_GAME_ID = { [1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5, [6] = 6, [7] = 7, [8] = 8, [95] = 9, [96] = 10 }
local CLASS_IDS = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [7] = true, [8] = true, [9] = true,
  [11] = true }

---Candle's race index for a game race id (UnitRace's third value); nil = not known.
function DB.raceSet(gameRaceId) return RACE_OF_GAME_ID[gameRaceId] end
---Candle's class index for a game class id (UnitClass's third value); nil = not known.
function DB.classSet(gameClassId) if CLASS_IDS[gameClassId] then return gameClassId end return nil end
DB.raceIndex, DB.classIndex = DB.raceSet, DB.classSet

---Decode one packed string (exposed for the tests): the data addon's decoder; nil without it.
function DB.decode(str)
  if K then return K.decode(str) end
  return nil
end

-- the shipped record alone (decoded once and cached by KoboldDB_Quests)
local function shippedQuest(id, side)
  if not KQ then return nil end
  return (K.quest or KQ.quest)(id, side)
end

------------------------------------------------------------------------------------------------------------
-- The player's own readings, live (PLAN 3.2, M3): KoboldsCandleDB.collect (shapes of PLAN 3.6), read through
-- NS.saved() inside functions only. Laid over the shipped record as origin "game" (the game beats every
-- source). Nothing is applied that the collector did not read; an odd or corrupt saved table gives the shipped
-- record unchanged. The shipped record itself is never changed: a quest with a reading gets a merged copy.
--
-- The mining sweep's readings (KoboldsCandleDB.collect.mined[id], Mine.lua) are laid over the same way, under the
-- collector's: a collector reading (the player saw the quest) beats a mined one field by field, a mined one
-- beats every other source. Title, level, tag, group size, repeatable, objective text, reward items and choices
-- are taken whenever read. A mined XP is the quest's FULL XP only when the character that asked was not above
-- the quest's level (plv <= lv, lv > 0) and below level 60: the game answers the reward XP for the asking
-- character (notes/client-data.md). Any other mined XP never touches q.xp. Mined money only when plv < 60.
-- "No tag" and "not repeatable" from a sweep remove nothing the data has (tools/import_collected.py reports them).
------------------------------------------------------------------------------------------------------------

local MAX_LEVEL = 60          -- PLAN 3.3's range: no XP is gained there
local HUB_RADIUS = 6          -- map units: the hub distance of PLAN M2 (Model.hubs)
local TAGS = { elite = true, dungeon = true, raid = true, pvp = true, ["world event"] = true, legendary = true,
  life = true }
local KIND = { n = "npc", o = "object", i = "item" }

local live = { A = {}, H = {} }  -- id -> { rec = merged record, r / m = copies of the collector's and the mined
                                 -- reading, xp = full XP }
local liveCollect                -- the collect table those belong to
local turnins, turninStamp       -- questId -> { {level, xp, time}, ... }; stamp = count .. last line
local liveHubs                   -- uiMapID -> { {x, y, text} } from the live readings
local wired = false

local function collectTable()
  local saved = NS.saved
  if type(saved) ~= "function" then return nil end
  local ok, db = pcall(saved)
  if not ok or type(db) ~= "table" then return nil end
  local c = db.collect
  if type(c) ~= "table" then return nil end
  if c ~= liveCollect then
    live, turnins, turninStamp, liveHubs, liveCollect = { A = {}, H = {} }, nil, nil, nil, c
  end
  if not wired then                -- the collector says when it changed something (PLAN 5b); wired once
    local C = NS.Collect
    if type(C) == "table" and type(C.onChange) == "function" then
      wired = true
      -- fn(questId, kind, key) (notes/collect.md): quest / unknown / turnin carry the quest id; npc changes only
      -- the hub texts; offer, explored, edge and taxi change nothing DB shows. No kind: refresh what it names.
      pcall(C.onChange, function(id, kind)
        if kind == "npc" then DB.refreshHubs()
        elseif kind == nil or kind == "quest" or kind == "unknown" or kind == "turnin" then
          DB.refresh(type(id) == "number" and id or nil)
        end
      end)
    end
  end
  return c
end

local function readingOf(c, id)
  local qs = c.quests
  local r = type(qs) == "table" and (qs[id] or qs[tostring(id)]) or nil
  return type(r) == "table" and r or nil
end

local function minedOf(c, id)
  local ms = c.mined
  local m = type(ms) == "table" and (ms[id] or ms[tostring(id)]) or nil
  return type(m) == "table" and m or nil
end

-- the full XP a mined reading holds: only when the asking character was not above the quest's level, and below
-- the level cap. Above the quest's level the game answers a reduced amount (50% was seen 13 levels above).
local function minedXp(m)
  if not m then return nil end
  local xp, plv, lv = m.xp, m.plv, m.lv
  if type(xp) == "number" and xp > 0 and type(plv) == "number" and type(lv) == "number" and lv > 0
      and plv <= lv and plv < MAX_LEVEL and m.scales ~= true then
    return xp
  end
  return nil
end

-- the collector's reading r laid over the mined reading m, field by field: one reading for merge(). The giver,
-- the ender and their places only ever come from the collector, so `side` is the collector's.
-- An empty answer from the sweep removes nothing (first sweep, 2026-11-16: for a quest that is not in the log the
-- game lists no choice items, sometimes no reward items or no money, and the asking character's own level for a
-- quest that scales). So: items / choices only when they name every item the shipped record has; money 0 never
-- over shipped money; a level equal to the asking character's level never over a different shipped level.
local MINED_FIELDS = { "t", "tagName", "group", "obj" }
local function listsAll(text, had)
  if type(text) ~= "string" or text == "" then return false end
  local got = {}
  for id in text:gmatch("(%d+):?%d*") do got[tonumber(id)] = true end
  if type(had) == "table" then
    for _, p in ipairs(had) do
      if type(p) == "table" and not got[tonumber(p[1])] then return false end
    end
  end
  return true
end
local function laid(m, r, q)
  if not m then return r end
  local e = {}
  for _, k in ipairs(MINED_FIELDS) do e[k] = m[k] end
  local had = type(q) == "table" and type(q.reward) == "table" and q.reward or {}
  if listsAll(m.items, had.items) then e.items = m.items end
  if listsAll(m.choices, had.choices) then e.choices = m.choices end
  -- m.scales: two characters of different levels were told different levels for this quest (Battle of Warsong
  -- Gulch 8389: 19 to a level 36, 10 to a level 1): the level follows the asker, the shipped one stays
  if type(m.lv) == "number" and m.scales ~= true
      and not (m.lv == m.plv and type(q) == "table" and q.level ~= nil and q.level ~= m.lv) then
    e.lv = m.lv
  end
  if type(m.money) == "number" and type(m.plv) == "number" and m.plv < MAX_LEVEL
      and not (m.money == 0 and (tonumber(had.money) or 0) > 0) then
    e.money = m.money
  end
  if m.rep == true then e.rep = true end
  if r then for k, v in pairs(r) do e[k] = v end end
  return e
end

-- turn-ins: "time;questId;playerLevel;xp;money;secondsSinceAccept"
local function turninIndex(c)
  local list = type(c.turnins) == "table" and c.turnins or {}
  local n = #list
  local stamp = n .. "|" .. tostring(list[n])
  if turnins and stamp == turninStamp then return turnins end
  turnins, turninStamp = {}, stamp
  for i = 1, n do
    local line = list[i]
    if type(line) == "string" then
      local t, q, lv, xp = line:match("^(%-?%d+);(%d+);(%d*);(%d*)")
      t, q, lv, xp = tonumber(t), tonumber(q), tonumber(lv), tonumber(xp)
      if q and lv and xp and xp > 0 then
        local l = turnins[q] or {}
        l[#l + 1] = { level = lv, xp = xp, time = t or 0 }
        turnins[q] = l
      end
    end
  end
  return turnins
end

-- the full XP the game gave: a turn-in at or below the quest's level and below MAX_LEVEL (the newest wins).
-- Above the quest's level the amount may be reduced (PLAN 4.2), so those turn-ins never count as full.
local function fullXp(c, id, level)
  if type(level) ~= "number" or level < 1 then return nil end
  local best
  for _, t in ipairs(turninIndex(c)[id] or {}) do
    if t.level <= level and t.level < MAX_LEVEL and (not best or t.time >= best.time) then best = t end
  end
  return best and best.xp or nil
end

-- "id:n,id:n" -> { {id, n} }; "" -> {} (the game showed none); not a string -> nil (not read).
-- An item without a count ("4598": the sweep read which item, not how many) takes the count `old` (the shipped
-- list) has for that item, else 1.
local function pairsOf(text, old)
  if type(text) ~= "string" then return nil end
  local out = {}
  for part in text:gmatch("[^,]+") do
    local a, b = part:match("^%s*(%d+):?(%d*)%s*$")
    if a then
      local id, n = tonumber(a), tonumber(b)
      if not n and type(old) == "table" then
        for _, o in ipairs(old) do
          if type(o) == "table" and o[1] == id then n = tonumber(o[2]) end
        end
      end
      out[#out + 1] = { id, n or 1 }
    end
  end
  return out
end

local function copyReading(r)
  local c, n = {}, 0
  for k, v in pairs(r) do c[k] = v; n = n + 1 end
  c[" n"] = n
  return c
end
local function sameReading(r, c)
  local n = 0
  for k, v in pairs(r) do
    if c[k] ~= v then return false end
    n = n + 1
  end
  return n == c[" n"]
end

local function place(map, x, y, sub)
  if type(map) == "number" and type(x) == "number" and type(y) == "number" then
    return { map = map, x = x, y = y, sub = type(sub) == "string" and sub ~= "" and sub or nil }
  end
  return nil
end

-- the game's giver "n:3143" put first in the list of its kind; the other kinds and ids are kept
local function giverList(old, kinds, key)
  local kindKey, gid = key:match("^([noi]):(%d+)$")
  local kind = KIND[kindKey or ""]
  gid = tonumber(gid)
  if not kind or not gid or not kinds[kind] then return nil end
  local out = {}
  for k in pairs(kinds) do
    local l = {}
    if k == kind then l[1] = gid end
    for _, v in ipairs(old and old[k] or {}) do if v ~= gid then l[#l + 1] = v end end
    out[k] = l
  end
  return out
end

-- shipped record q + reading r (may be nil) + full XP (may be nil) -> a new record
local function merge(q, side, r, xp)
  local o = {}
  for k, v in pairs(q) do o[k] = v end
  local src = {}
  for k, v in pairs(q.src or {}) do src[k] = v end
  o.src = src
  local function put(f, v) o[f] = v; src[f] = "game" end
  if r then
    if type(r.t) == "string" and r.t ~= "" then put("name", r.t) end
    if type(r.lv) == "number" and r.lv > 0 and q.level ~= -1 then put("level", r.lv) end   -- -1 = scales: kept
    local tag = type(r.tagName) == "string" and r.tagName:lower():match("^%s*(.-)%s*$") or nil
    if tag and TAGS[tag] then put("tag", tag) end
    if type(r.elite) == "boolean" then put("elite", r.elite) end
    if type(r.group) == "number" and r.group > 1 then put("groupSize", r.group) end
    if r.rep == true then                              -- the game calls it repeatable: specialFlags bit 1
      local sp = type(q.special) == "number" and q.special or 0
      if floor(sp) % 2 == 0 then put("special", sp + 1) end
    end
    if type(r.obj) == "string" and r.obj ~= "" then put("text", r.obj) end
    if type(r.desc) == "string" and r.desc ~= "" then put("desc", r.desc) end
    local money = type(r.money) == "number" and r.money or nil
    local had = type(q.reward) == "table" and q.reward or {}
    local items, choices = pairsOf(r.items, had.items), pairsOf(r.choices, had.choices)
    if money or items or choices then
      local old = q.reward or {}
      put("reward", { money = money or old.money, items = items or old.items or {},
                      choices = choices or old.choices or {} })
    end
    if r.side == nil or r.side == side then     -- a giver read by the other faction is not laid over this view
      if type(r.giver) == "string" then
        local st = giverList(q.starts, { npc = true, object = true, item = true }, r.giver)
        if st then put("starts", st) end
      end
      if type(r.ender) == "string" then
        local en = giverList(q.ends, { npc = true, object = true }, r.ender)
        if en then put("ends", en) end
      end
      o.giverAt = place(r.gmap, r.gx, r.gy, r.gsub)
      o.enderAt = place(r.emap, r.ex, r.ey, r.esub)
    end
  end
  if xp then put("xp", xp); o.xpSrc = "game" end
  return o
end

---A quest as seen by one faction ("A" | "H"); nil side gives the Alliance view. nil = not in the data.
---The player's own readings (KoboldsCandleDB.collect.quests[id]; full XP from collect.turnins) are laid over the
---shipped record as origin "game"; `giverAt` / `enderAt` = { map, x, y, sub } where the game showed them, `desc`
---the long text the game showed. Under them, the mining sweep's readings (collect.mined[id]); a mined XP only
---when it is the full amount (plv <= lv). Records are shared and cached: callers must not change them.
function DB.quest(id, side)
  id = tonumber(id)
  if not id then return nil end
  side = side == "H" and "H" or "A"
  local q = shippedQuest(id, side)
  if not q then return nil end
  local c = collectTable()
  if not c then return q end
  local r = readingOf(c, id)
  local m = minedOf(c, id)
  local lv = q.level
  if q.level ~= -1 then
    if r and type(r.lv) == "number" and r.lv > 0 then lv = r.lv
    elseif m and type(m.lv) == "number" and m.lv > 0 then lv = m.lv end
  end
  local ok, xp = pcall(fullXp, c, id, lv)
  xp = ok and xp or nil
  if not xp and q.level ~= -1 then xp = minedXp(m) end     -- a turn-in's XP first, then a mined full XP
  -- The game shows the rounded figure; the shipped one may be the finer base it is rounded from (Xp.lua). When the
  -- game's full XP is what the shipped base rounds to, the base stays (it also gives the reduced amounts exactly).
  if xp and type(q.xp) == "number" then
    local X = NS.Xp
    if type(X) == "table" and type(X.round) == "function" and X.round(q.xp) == xp then xp = q.xp end
  end
  if not r and not m and not xp then return q end
  local e = live[side][id]
  if e and e.xp == xp and ((not r and not e.r) or (r and e.r and sameReading(r, e.r)))
      and ((not m and not e.m) or (m and e.m and sameReading(m, e.m))) then
    return e.rec
  end
  local ok2, rec = pcall(merge, q, side, laid(m, r, q), xp)
  if not ok2 or type(rec) ~= "table" then return q end
  live[side][id] = { rec = rec, r = r and copyReading(r) or nil, m = m and copyReading(m) or nil, xp = xp }
  return rec
end

---Every quest id in the data, ascending (a new table each call).
function DB.questIds()
  if KQ then return (K.questIds or KQ.questIds)() end
  return {}
end

-- The name index needs only the initial length-prefixed string, just like
-- Quests.find. Respect Horde overrides, live/mined titles and custom readers.
local originalQuest = DB.quest
function DB.questIndexName(id, side)
  local raw = KQ and K.raw and K.raw.quests
  if raw and DB.quest == originalQuest then
    local s = (side == "H" and raw.questsH and raw.questsH[id]) or (raw.quests and raw.quests[id])
    if type(s) == "string" then
      local c = collectTable()
      if not c or not (readingOf(c,id) or minedOf(c,id)) then
        local len, start = s:match("^%[(%d+)'()")
        if start then
          local stop = start + tonumber(len)
          if s:sub(stop,stop) == "," then return s:sub(start,stop-1) end
        end
      end
    end
  end
  local q = DB.quest(id,side)
  return q and q.name
end

---Is the quest marked "not in the game yet" by the data's build (KoboldDB_Quests/DataPresence.lua, kobold-db ticket
---P3-053)? -> "certain" | "likely" | nil, the reason in plain words, the reason's code. The mark is the build's and
---knows nothing about this player (NS.Model.notInGameHidden holds the rule). An older data addon without the mark
---answers nil for every quest.
function DB.notInGame(id)
  if not KQ or type(KQ.notInGame) ~= "function" then return nil end
  local ok, level, why, code = pcall(KQ.notInGame, id)
  if not ok or (level ~= "certain" and level ~= "likely") then return nil end
  return level, type(why) == "string" and why or nil, code
end

---{ certain, likely, build, source } of the mark, or nil when the data addon ships none.
-- A sorted list for supplements to optional indexes. Older readers have no presence list.
local markedIds, markedReader
function DB.notInGameIds()
  local reader = KQ and KQ.notInGameIds
  if reader ~= markedReader then
    markedIds, markedReader = nil, reader
    if type(reader) == "function" then
      local ok, ids = pcall(reader)
      if ok and type(ids) == "table" then markedIds = ids end
    end
  end
  return markedIds or {}
end

function DB.notInGameMeta()
  local m = KQ and KQ.notInGameMeta or nil
  return type(m) == "table" and m or nil
end

------------------------------------------------------------------------------------------------------------
-- NPCs, objects, items, zones, meta, cuts, names: straight from KoboldDB_Quests
------------------------------------------------------------------------------------------------------------

---An NPC: { id, name, title, minLevel, maxLevel, rank, side ("A" | "H" | "AH" | nil = hostile to both), flags,
---spawns = {[uiMapID] = {{x, y}}}, paths = {[uiMapID] = {{{x, y}}}}, unmapped = {[areaId] = {{x, y}}} | nil }
function DB.npc(id, side) if KQ then return (K.npc or KQ.npc)(id, side) end return nil end
---An object: { id, name, spawns = {[uiMapID] = {{x, y}}}, unmapped }
function DB.object(id, side) if KQ then return (K.object or KQ.object)(id, side) end return nil end
---An item: { id, name, class, vendors = {npcIds}, drops = {npcIds}, objects = {objectIds}, startsQuest,
---chance = { [npcId] = percent }, chanceSrc = { [npcId] = "server" | "observed" | "fix" } } (chance only for the
---NPCs of `drops` that have a figure)
function DB.item(id, side) if KQ then return (K.questItem or KQ.item)(id, side) end return nil end

-- Keep DB.item and the data addon's records untouched. World and its Compendium reverse index already
-- resolve to one record per method, creature and item. Quests carries a second, older estimate for kills.
-- Neither pack currently distinguishes quest eligibility, difficulty or party. A more specific request
-- must match all three fields exactly and must never fall back to the unqualified estimate.
local UNSPECIFIED = {}
function DB.dropRate(item, npc, how, record, conditions)
  local r, c = record or UNSPECIFIED, conditions or UNSPECIFIED
  local id = type(item) == "table" and item.id or item
  if (r.id and r.id ~= npc) or (r.item and r.item ~= id) or (r.how and r.how ~= how)
      or r.quest ~= c.quest or r.difficulty ~= c.difficulty or r.group ~= c.group then return nil end
  local value, count = tonumber(r.chance), tonumber(r.n)
  if value and not (value >= 0 and value <= 100) then return nil end
  if count or r.source == "eg-link" or r.source == "droptables" then
    if count and count >= 50 then return value, r.source end
    return nil
  end
  if how ~= "kill" or c.quest ~= nil or c.difficulty ~= nil or c.group ~= nil then return value, r.source end
  local it = type(item) == "table" and item or DB.item(item)
  local old = it and it.chance and it.chance[npc]
  local from = it and it.chanceSrc and it.chanceSrc[npc]
  if value and old and value ~= old then return nil end
  if value then return value, r.source end
  -- For a quest item, raw loot observations alone have no count of eligible attempts. Removing the
  -- optional World and Compendium parts must not make an unsupported figure reappear.
  if it and it.class == 12 and from == "observed" then return nil end
  if old and old >= 0 and old <= 100 then return old, from end
  return nil
end

-- The quest reader only considers the NPCs named on its own item. Read World once per item, never
-- dropsFrom (which indexes the whole database). With only Compendium present use its current index.
function DB.questChances(it)
  if not it or type(it.drops) ~= "table" or #it.drops == 0 then return UNSPECIFIED, UNSPECIFIED end
  local world = K and K.part("World")
  local comp = not world and K and K.part("Compendium")
  local byNpc, chance, from = {}, {}, {}
  if world and type(world.drops) == "function" then
    for _, r in ipairs(K.drops(it.id) or UNSPECIFIED) do
      if r.how == "kill" and not (r.quest or r.difficulty or r.group) then byNpc[r.id] = r end
    end
  end
  for _, npc in ipairs(it.drops) do
    local record = byNpc[npc]
    if comp and type(comp.dropsBy) == "function" then
      for _, r in ipairs(comp.dropsBy("kill", npc) or UNSPECIFIED) do
        if r.item == it.id then record = r break end
      end
    end
    chance[npc], from[npc] = DB.dropRate(it, npc, "kill", record)
  end
  return chance, from
end

---Selected item effect rates, grouped by spell. The optional Items part owns the rows, including source and seen.
function DB.procRates(id)
  local p = K and type(K.part) == "function" and K.part("Items") or nil
  if type(p) == "table" and type(p.procRates) == "function" then return p.procRates(id) end
  return nil
end

---A zone or category: { key, name, map, kind = "zone"|"dungeon"|"raid"|"battleground"|"category" (dungeon, raid and
---battleground are what the client's own Map table calls the instance: kobold-db, P2-040), quests, startsHere, entrance,
---group = "class"|"profession"|"seasonal"|"pvp" (categories) | "unconfirmed" (a dungeon or raid in the client's
---instance table not confirmed live on Forever: the zone list's "Unconfirmed dungeons") | nil, only, startsOnly }.
---With a side ("A" | "H") the lists are that faction's view: a quest each faction files under a different zone
---(43 library quests: Stormwind for the Alliance, Undercity for the Horde) is listed in its own view's home only,
---so it has one home per view. Without a side, both factions' quests are listed (`only[id]` / `startsOnly[id]`
---name the one view that puts a quest there).
function DB.zone(key, side) if KQ then return (K.questZone or KQ.zone)(key, side) end return nil end

---Every zone key, in key order ("d..." then "m..." then "s...", numbers ascending).
function DB.zones() if KQ then return K.zones() end return {} end

DB.meta = KQ and KQ.meta or { counts = {} }
DB.cuts = KQ and KQ.cuts or {}

---English faction name (from QuestieDB's faction enum), or nil.
function DB.faction(id) if K then return K.faction(id) end return nil end
---English skill name (QuestieDB's profession enum), or nil.
function DB.skillName(id) if K then return K.skillName(id) end return nil end
---The flight points the data addon ships for one uiMapID (KoboldDB core, DataFlight.lua: the client's TaxiNodes):
---{ { id, name, map, x, y (percent), side = "A" | "H" | "both" }, ... } in node id order, the nodes a faction's
---flight map shows (People.lua's flight layer reads it). Defined only when the data addon has flight points, so
---People.lua's log says "none" with an older one.
if K and type(K.flightPoints) == "function" then
  function DB.flightPoints(mapID) return K.flightPoints(mapID) end
end
---The minimap pieces of a dungeon new in Forever laid out as one picture (the optional data folder KoboldDB_Maps,
---ticket P2-030): by instance id (a number) or zone key -> { map, zone, w, h, tiles = { { file, x, y, w, h, quarter,
---turn, level } }, ground } | nil. nil too when that folder is not installed. DB.QUARTER_COORDS[0..3] are the eight
---SetTexCoord numbers of a picture turned by that many quarter turns.
function DB.dungeonTiles(id)
  if K and type(K.dungeonTiles) == "function" then return K.dungeonTiles(id) end
  return nil
end
DB.QUARTER_COORDS = K and type(K.QUARTER_COORDS) == "table" and K.QUARTER_COORDS or nil
---The boss fights of a dungeon or raid in the game's own order (the same optional folder, KoboldDB_Maps; ticket
---P2-050): by instance id (a number) or zone key -> { map, zone, bosses = { { id, ids, name, order, place = table |
---nil } } } | nil. nil too when that folder is not installed, or is an older one with no boss lists. The record is
---the data addon's own and shared: do not change it.
function DB.dungeonBosses(id)
  if K and type(K.dungeonBosses) == "function" then return K.dungeonBosses(id) end
  return nil
end
---The bosses of one dungeon that have a place, each as a spot on that dungeon's box of map pieces (the same
---optional folder; ticket P2-051): a list in the game's order of { boss, x, y, inside }, x and y in yards from the
---box's top left like a piece's; an empty list when no boss has a place; nil when the dungeon has no boss list or
---no box, and without the folder (or with an older one). Shared: do not change it.
function DB.dungeonBossSpots(id)
  if K and type(K.dungeonBossSpots) == "function" then return K.dungeonBossSpots(id) end
  return nil
end
---The same optional folder's data for the 26 ORIGINAL dungeons and raids (tickets P2-052, P2-053, P2-054). Each is the
---data addon's own reader, passed straight through (its own head says the shapes: KoboldDB_Maps/Maps.lua); nil
---without the folder or with an older one. Shared records: do not change them.
---  DB.dungeonFloors(id)                the painted floors and the ground each shows
---  DB.dungeonBossFloorSpots(id, n)     the bosses in the n-th painted floor's box, as spots on that picture (0..1)
---  DB.dungeonFallback(id)              the dungeon drawn from minimap pieces, where the painted floors fall short
---  DB.dungeonFallbackSpot(id, north, west)   a world position on that map: x, y (yards), inside
---  DB.dungeonFallbackBossSpots(id)     the bosses on it
---  DB.dungeonQuests(id)                the quest places inside the dungeon (the original game's, not seen in Forever)
---  DB.dungeonQuestFloorSpots(id, n)    the quest places in the n-th painted floor's box
---  DB.dungeonQuestBosses(id)           a NEW dungeon: { [quest id] = { encounter numbers } }
for _, name in ipairs({ "dungeonFloors", "dungeonBossFloorSpots", "dungeonFallback", "dungeonFallbackSpot",
                        "dungeonFallbackBossSpots", "dungeonQuests", "dungeonQuestFloorSpots", "dungeonQuestBosses" }) do
  DB[name] = function(...)
    if K and type(K[name]) == "function" then return K[name](...) end
    return nil
  end
end
---(2026-12-14) every instance id that has painted floors (the same optional folder's own reader; nil without it):
---DB.dungeonFloors(id) of each names its zone key and each floor's ui map (Model.dungeonOf counts a floor as inside)
function DB.dungeonFloorMaps()
  local p = K and type(K.part) == "function" and K.part("Maps") or nil
  if type(p) == "table" and type(p.dungeonFloorMaps) == "function" then return p.dungeonFloorMaps() end
  return nil
end
---The detailed map's data (the same optional folder, KoboldDB_Maps; ticket P2-031). Defined only when that folder is
---installed and has the ground, so that without it Candle's map is exactly the map it was (nothing asks, nothing
---is drawn): DB.ground(continent) -> { [column * 64 + row] = file } | nil; DB.caves(zoneMap) -> the caves made of
---minimap pictures that touch a zone; DB.caveMaps(zoneMap) -> the painted cave maps that touch it. Shared records:
---nothing may change them.
if K and type(K.ground) == "function" and type(K.groundMeta) == "table" then
  function DB.ground(continent) return K.ground(continent) end
  function DB.caves(zoneMap) if type(K.caves) == "function" then return K.caves(zoneMap) end return {} end
  function DB.caveMaps(zoneMap)
    local M = K.Maps
    if type(M) == "table" and type(M.caveMaps) == "function" then return M.caveMaps(zoneMap) end
    return {}
  end
  function DB.caveFlagged(file)
    local M = K.Maps
    return type(M) == "table" and type(M.flagged) == "function" and M.flagged(file)
  end
  -- A neighbouring floor may not itself touch the current zone.
  local painted, outside
  function DB.allCaveMaps()
    if painted then return painted end
    local M = K.Maps
    painted = {}
    if type(M) == "table" and type(M.caveMapIds) == "function" and type(M.caveMap) == "function" then
      for _, id in ipairs(M.caveMapIds()) do painted[#painted + 1] = M.caveMap(id) end
    end
    return painted
  end
  -- Two caves have no zone map. Find them from the public lists once, when zooming into a continent.
  function DB.outsideCaves(continent)
    local M = K.Maps
    if not (type(M) == "table" and type(M.cavesOn) == "function" and type(K.zones) == "function") then return {} end
    if not outside then
      local seen = {}
      for _, key in ipairs(K.zones()) do
        local z = K.zone(key)
        if z and z.map then
          for _, c in ipairs(DB.caves(z.map)) do seen[c.id] = true end
        end
      end
      outside = {}
      for _, land in ipairs({0, 1}) do
        local list = {}
        for _, c in ipairs(M.cavesOn(land)) do if not seen[c.id] then list[#list + 1] = c end end
        outside[land] = list
      end
    end
    return outside[continent] or {}
  end
end
---One taxi node { id, name, map, x, y, side, cmap, cx, cy }, or nil.
function DB.flightPoint(id) if K and type(K.flightPoint) == "function" then return K.flightPoint(id) end return nil end
---The flights that leave one taxi node (the client's TaxiPath legs between two nodes a flight map shows):
---{ { to = node id, cost = copper, yards }, ... }; DB.mapWorld(map, x, y) -> instance, yards north, yards west for
---a map position in percent; DB.mapLand(map) -> instance, its continent uiMapID. Travel.lua ("Getting there")
---reads them. Defined only when the data addon has them, so Travel says nothing with an older one.
if K and type(K.flightRoutes) == "function" and type(K.mapWorld) == "function" then
  function DB.flightRoutes(id) return K.flightRoutes(id) end
  function DB.mapWorld(mapID, x, y) return K.mapWorld(mapID, x, y) end
  function DB.mapLand(mapID) if type(K.mapLand) == "function" then return K.mapLand(mapID) end return nil end
end
---The walk of the person an escort quest follows (KoboldDB_Quests, DataEscorts.lua; ticket P2-032):
---DB.escortRoute(questId) -> { quest, instance, points = { { yards north, yards west }, ... }, source } or nil, in
---walking order, ending at the quest's end point. It is the ORIGINAL game's walk (source "cmangos"), not read in WoW
---Forever; or, for a quest the original game's data has no walk for, a walk RECORDED in Forever (recorded = true,
---source "kobold-collector": one player's own trail while the quest ran, ticket P2-047). DB.worldMap(mapID, instance, north, west) -> x, y in percent on that map (outside 0..100: off its
---picture; nil: the map shows another world). Marks.lua draws from them. Defined only when the data addon has both,
---so nothing is drawn with an older one.
if K and KQ and type(KQ.escortRoute) == "function" and type(K.worldMap) == "function" then
  function DB.escortRoute(id) return KQ.escortRoute(id) end
  function DB.worldMap(mapID, instance, north, west) return K.worldMap(mapID, instance, north, west) end
end
---"class" | "profession" | "seasonal" | "pvp" for a negative quest sort, else nil.
function DB.sortGroup(sort) if KQ then return KQ.sortGroup(sort) end return nil end

---Quests, NPCs and items whose English name contains `text` (plain, case-insensitive).
function DB.find(text)
  if KQ then return (K.find or KQ.find)(text) end
  return { quests = {}, npcs = {}, items = {} }
end

-- The tables other Candle files read by their old names: the map reveal table (CandleMap.lua) and the named
-- chains (Chains.lua). They are the data addon's own tables, shared: nothing may change them.
-- Set only when the data addon has them (as the old files set them only when they were loaded).
if K and type(K.revealTable) == "function" and K.revealTable() then
  NS.DataMaps, NS.DataMapsMeta = K.revealTable(), K.revealMeta
end
if KQ and type(KQ.chains) == "function" and KQ.chains() then NS.DataChains = KQ.chains() end

------------------------------------------------------------------------------------------------------------
-- Hub names: sub-zone texts the game showed at a place (shipped by KoboldDB from collected/, plus the live readings)
------------------------------------------------------------------------------------------------------------

local shippedHubs
local function hubTables()
  if shippedHubs == nil then shippedHubs = K and K.hubs() or false end
  local c = collectTable()
  if c and not liveHubs then
    liveHubs = {}
    local function add(map, x, y, text)
      map, x, y = tonumber(map), tonumber(x), tonumber(y)
      if map and x and y and type(text) == "string" and text:match("%S") then
        local l = liveHubs[map] or {}
        l[#l + 1] = { x, y, text }
        liveHubs[map] = l
      end
    end
    if type(c.npcs) == "table" then          -- "name;uiMapID;x;y;sub-zone"
      for _, line in pairs(c.npcs) do
        if type(line) == "string" then
          local _, map, x, y, sub = line:match("^(.*);(%-?%d+);([^;]*);([^;]*);([^;]*)$")
          add(map, x, y, sub)
        end
      end
    end
    if type(c.quests) == "table" then
      for _, r in pairs(c.quests) do
        if type(r) == "table" then
          add(r.gmap, r.gx, r.gy, r.gsub)
          add(r.emap, r.ex, r.ey, r.esub)
        end
      end
    end
  end
  return shippedHubs or {}, c and liveHubs or {}
end

---The sub-zone text the game showed nearest to (x, y) on that uiMapID, within 6 map units; nil when none is known.
function DB.hubName(map, x, y)
  map, x, y = tonumber(map), tonumber(x), tonumber(y)
  if not (map and x and y) then return nil end
  local ok, shipped, own = pcall(hubTables)
  if not ok then return nil end
  local best, bestD = nil, HUB_RADIUS * HUB_RADIUS
  for _, t in ipairs({ own, shipped }) do         -- the player's own readings first on a tie
    for _, p in ipairs(type(t[map]) == "table" and t[map] or {}) do
      local px, py = tonumber(p[1]), tonumber(p[2])
      if px and py and type(p[3]) == "string" then
        local dx, dy = px - x, py - y
        local d = dx * dx + dy * dy
        if d < bestD or (d == bestD and not best) then best, bestD = p[3], d end
      end
    end
  end
  return best
end

---The collector changed what it saved: drop the merged records (of one quest, or all with nil) and the live hub
---texts, then ask Model to rebuild its hubs and, when a quest's title changed, Chains its index (its chain names
---come from quest names). Returns true when a title changed.
function DB.refresh(id)
  id = tonumber(id)
  local c = collectTable()
  local renamed = false
  local function nameNow(qid, side)
    local e = live[side][qid]
    if e then return e.rec.name end
    local q = shippedQuest(qid, side)
    return q and q.name
  end
  local function check(qid)
    for _, side in ipairs({ "A", "H" }) do
      local before = nameNow(qid, side)
      live[side][qid] = nil
      local after = DB.quest(qid, side)
      if after and after.name ~= before then renamed = true end
    end
  end
  if not id then turnins, turninStamp = nil, nil end
  if id then
    check(id)
  else
    local ids = {}
    for _, side in ipairs({ "A", "H" }) do for qid in pairs(live[side]) do ids[qid] = true end end
    if c and type(c.quests) == "table" then
      for k in pairs(c.quests) do local n = tonumber(k) if n then ids[n] = true end end
    end
    for qid in pairs(ids) do check(qid) end
  end
  liveHubs = nil
  local M, Ch = NS.Model, NS.Chains
  if type(M) == "table" and type(M.resetHubs) == "function" then pcall(M.resetHubs) end
  if renamed and type(Ch) == "table" and type(Ch.reset) == "function" then pcall(Ch.reset) end
  return renamed
end

---Only the hub texts changed (a new NPC reading): drop the live ones and let Model rebuild its hubs.
function DB.refreshHubs()
  liveHubs = nil
  local M = NS.Model
  if type(M) == "table" and type(M.resetHubs) == "function" then pcall(M.resetHubs) end
end

---Drop every decoded record (after collector data changes them, M3): Candle's own and the data addon's.
function DB.reset()
  if K and type(K.reset) == "function" then pcall(K.reset) end
  live, turnins, turninStamp, liveHubs, liveCollect, shippedHubs = { A = {}, H = {} }, nil, nil, nil, nil, nil
end

return DB
