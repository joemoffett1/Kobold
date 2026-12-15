-- Kobold's Candle: the collector (PLAN.md M3, game side). Quiet and always on: it records what the game shows
-- about quests, their givers, offers, turn-ins, explored map pieces and flight points into
-- KoboldsCandleDB.collect, in the shapes of PLAN.md 3.6 exactly (tools/import_collected.py reads them).
-- It records silently: the count (/candle collect), its chat lines, the zone moves on foot (collect.edges) and the
-- escort walks (collect.trails) were removed on 2026-12-13 (M1-055); Kobold DB Collect records the escort walks.
--
-- It only reads. Nothing here accepts, completes, abandons, tracks or shares a quest, or touches a Blizzard frame.
-- Every game call is checked with type() and wrapped in pcall; a missing call or a refused event means that
-- reading is absent, never an error.
--
--   NS.Collect.unknownIn(zoneKey) -> { { id, t, lv, giver, x, y } }   quests the game showed that DB lacks, seen there
--   NS.Collect.onChange(fn)       fn(questId, kind, key) after every saved reading. questId = the quest's id for
--                                 kind "quest" | "unknown" | "turnin", nil for "offer" | "npc" | "explored" |
--                                 "taxi"; key = what changed (giver key, uiMapID, nil for taxi)
--
-- Where PLAN.md 3.6 is silent (also in notes/collect.md):
--   build = the client build as a number (2nd return of GetBuildInfo); time = time(); day = floor(time / 86400);
--   coordinates 0 to 100 on that uiMapID's map (as DB.npc().spawns), at most 2 decimals; objs entries positional
--   { text, kind, n }; in a quest record an absent field = not read, "" = read and empty (no reward items); in a
--   ";" string an empty field = not known; ";" and "," inside names are replaced by a space.
--   A collect table whose v is newer than this file's is left alone (the collector stays off).
--   /candle mine (PLAN M3) is Mine.lua: the sweep that asks the game about every quest (collect.mined).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Collect = NS.Collect or {}
NS.Collect = Collect

local type, pairs, ipairs, pcall, tostring, tonumber, select = type, pairs, ipairs, pcall, tostring, tonumber, select
local floor, format, concat = math.floor, string.format, table.concat

local VERSION = 1
local TURNINS_MAX = 2000
local OFFERS_MAX = 3000
local TEXT_MAX = 2000          -- a quest's description or objective text, cut beyond this
local ITEMS_MAX = 10           -- reward or choice items read per window
local OFFER_REPEAT = 60        -- seconds: the same giver showing the same lists again is not a new offer
local ENDER_KEEP = 600         -- seconds a progress / complete window's NPC is remembered for the turn in
local EXPLORE_DELAY = 2        -- seconds after a zone change before the explored pieces are read
Collect.TURNINS_MAX, Collect.OFFERS_MAX = TURNINS_MAX, OFFERS_MAX

---------------------------------------------------------------------------------------------------------------
-- Calling the client (the same rule as Game.lua: type() then pcall)
---------------------------------------------------------------------------------------------------------------

local function fnAt(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    if type(t) ~= "table" then return nil end
    t = t[part]
  end
  return type(t) == "function" and t or nil
end

local function pass(ok, ...)
  if ok then return ... end
  return nil
end

local function call(path, ...)
  local fn = fnAt(path)
  if not fn then return nil end
  return pass(pcall(fn, ...))
end
Collect.call = call

local function num(v)
  v = tonumber(v)
  if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
  return v
end

local function posInt(v)
  v = num(v)
  if v and v > 0 and v == floor(v) then return v end
  return nil
end

-- A name or sub-zone for a ";" string: no ";" or ",", no line breaks, trimmed; nil when empty.
local function clean(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("[;,\r\n|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  return s
end

-- Free text for the table form: kept as the game gave it, cut at TEXT_MAX; nil when empty.
local function text(s)
  if type(s) ~= "string" or s == "" then return nil end
  if #s > TEXT_MAX then s = s:sub(1, TEXT_MAX) end
  return s
end

local function round2(v) return floor(v * 100 + 0.5) / 100 end

-- 45.2 -> "45.2", 100 -> "100", nil -> ""
local function fmt(v)
  if type(v) ~= "number" then return "" end
  local s = format("%.2f", v):gsub("0+$", ""):gsub("%.$", "")
  return s
end
Collect.fmt = fmt

local function now() return posInt(call("time")) or 0 end
local function clock() return num(call("GetTime")) or 0 end

local function side()
  local f = call("UnitFactionGroup", "player")
  return f == "Horde" and "H" or f == "Alliance" and "A" or nil
end

local function build()
  local _, b = call("GetBuildInfo")
  return posInt(b)
end

local function playerLevel()
  return posInt(call("UnitLevel", "player"))
end

---------------------------------------------------------------------------------------------------------------
-- The saved table: collect, read through Core's typed readers; a corrupt part is healed once a session
---------------------------------------------------------------------------------------------------------------

local healed = nil          -- the collect table last healed
local exploredSets = {}     -- uiMapID -> { [piece string] = true }, for the table healed

local NUMBER_FIELDS = { lv = true, tag = true, group = true, type = true, xp = true, money = true, gmap = true,
  gx = true, gy = true, emap = true, ex = true, ey = true, build = true, day = true }
local STRING_FIELDS = { t = true, tagName = true, obj = true, desc = true, items = true, choices = true,
  spells = true, giver = true, gsub = true, ender = true, esub = true, side = true }

local function healRecord(r)
  for k, v in pairs(r) do
    if NUMBER_FIELDS[k] then
      if type(v) ~= "number" or v ~= v then r[k] = nil end
    elseif STRING_FIELDS[k] then
      if type(v) ~= "string" then r[k] = nil end
    elseif k == "elite" then
      if type(v) ~= "boolean" then r[k] = nil end
    elseif k == "objs" then
      if type(v) ~= "table" then r[k] = nil
      else
        local out = {}
        for _, o in ipairs(v) do
          if type(o) == "table" and type(o[1]) == "string" then out[#out + 1] = { o[1], type(o[2]) == "string" and o[2] or nil, num(o[3]) } end
        end
        r[k] = #out > 0 and out or nil
      end
    end
  end
end

local function keepStrings(t)
  for k, v in pairs(t) do if type(v) ~= "string" then t[k] = nil end end
end

-- Keeps the strings of an array that look like the line they should be (pattern), the newest `max`.
local function trim(c, name, max, pattern)
  local arr = NS.rdArr(c, name)
  local clean, bad = {}, false
  for _, v in ipairs(arr) do
    if type(v) == "string" and v:match(pattern) then clean[#clean + 1] = v else bad = true end
  end
  if bad or #clean > max then
    local out = {}
    for i = math.max(1, #clean - max + 1), #clean do out[#out + 1] = clean[i] end
    c[name] = out
    return out
  end
  return arr
end

local function heal(c)
  for _, name in ipairs({ "quests", "unknown" }) do
    local t = NS.rdObj(c, name)
    for id, r in pairs(t) do
      if type(id) ~= "number" or type(r) ~= "table" then t[id] = nil else healRecord(r) end
    end
  end
  keepStrings(NS.rdObj(c, "npcs"))
  keepStrings(NS.rdObj(c, "taxi"))
  local explored = NS.rdObj(c, "explored")
  exploredSets = {}
  for map, list in pairs(explored) do
    if type(map) ~= "number" or type(list) ~= "table" then explored[map] = nil
    else
      local out, set = {}, {}
      for _, s in ipairs(list) do
        if type(s) == "string" and s:match("^[%d.]+;[%d.]+;[%d.]+;[%d.]+;%d") and not set[s] then
          set[s] = true
          out[#out + 1] = s
        end
      end
      explored[map] = #out > 0 and out or nil
      exploredSets[map] = set
    end
  end
  trim(c, "turnins", TURNINS_MAX, "^%d+;%d+;")
  trim(c, "offers", OFFERS_MAX, "^%d+;")
end

-- The collect table, healed, or nil when the collector must not write (saved file not loaded, or newer).
local function store()
  if type(NS.saved) ~= "function" then return nil end
  local db = NS.saved()
  local c = NS.rdObj(db, "collect")
  local v = NS.rdNum(c, "v", nil, 1, nil, true)
  if v and v > VERSION then return nil end
  c.v = VERSION
  if healed ~= c then
    heal(c)
    healed = c
  end
  local b = build()
  if b then c.build = b end
  return c
end
Collect.store = store

function Collect.writable() return store() ~= nil end

---------------------------------------------------------------------------------------------------------------
-- Listeners
---------------------------------------------------------------------------------------------------------------

local listeners = {}

function Collect.onChange(fn)
  if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

-- line: what the reading was, in words (said nowhere since the chat lines went, M1-055; kept for the reader of the code)
local function changed(kind, id, line)
  local questId = (kind == "quest" or kind == "unknown" or kind == "turnin") and id or nil
  for _, fn in ipairs(listeners) do pcall(fn, questId, kind, id) end
end

---------------------------------------------------------------------------------------------------------------
-- Where the player stands, and who is in front of them
---------------------------------------------------------------------------------------------------------------

local function mapInfo(id)
  if type(id) ~= "number" then return nil end
  local G = NS.Game
  if type(G) == "table" and type(G.mapInfo) == "function" then
    local ok, m = pcall(G.mapInfo, id)
    if ok then return m end
    return nil
  end
  local m = call("C_Map.GetMapInfo", id)
  if type(m) ~= "table" then return nil end
  return { name = m.name, parent = num(m.parentMapID), type = num(m.mapType) }
end

-- The zone a map belongs to: itself for a zone (map type 3) or a map whose type is not known; the zone above a
-- dungeon (4), micro (5) or orphan (6) map; nil for a continent, the world or the cosmos (types 0 to 2).
local function zoneOf(map)
  for _ = 1, 6 do
    if type(map) ~= "number" then return nil end
    local m = mapInfo(map)
    if not m or type(m.type) ~= "number" or m.type == 3 then return map end
    if m.type < 3 then return nil end
    map = m.parent
  end
  return nil
end
Collect.zoneOf = zoneOf

local function positionOn(map)
  local pos = call("C_Map.GetPlayerMapPosition", map, "player")
  if type(pos) ~= "table" then return nil end
  local x, y
  if type(pos.GetXY) == "function" then
    local ok, a, b = pcall(pos.GetXY, pos)
    if ok then x, y = a, b end
  end
  x, y = num(x) or num(pos.x), num(y) or num(pos.y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil end
  return round2(x * 100), round2(y * 100)
end

-- map, x, y, sub-zone of the player. A micro map (a cave) is replaced by its zone when the zone gives a position,
-- so places compare with the shipped spawns, which are on zone maps.
local function where()
  local map = posInt(call("C_Map.GetBestMapForUnit", "player"))
  local x, y
  if map then
    local m = mapInfo(map)
    if m and (m.type == 5 or m.type == 6) then
      local z = zoneOf(map)
      if z and z ~= map then
        local zx, zy = positionOn(z)
        if zx then map, x, y = z, zx, zy end
      end
    end
    if not x then x, y = positionOn(map) end
  end
  local sub = clean(call("GetSubZoneText"))
  return map, x, y, sub
end
Collect.where = where

-- "Creature-0-1465-0-2105-3143-000043F59F" -> "n", 3143. "GameObject-..." -> "o", id. "Item-..." -> "i", nil
-- (an item's GUID does not carry its item id). Anything else (Player, Pet) -> nil.
function Collect.parseGUID(guid)
  if type(guid) ~= "string" or guid == "" then return nil end
  local parts = {}
  for p in (guid .. "-"):gmatch("([^%-]*)%-") do parts[#parts + 1] = p end
  local kind = parts[1]
  if kind == "Creature" or kind == "Vehicle" then return "n", posInt(parts[6]) end
  if kind == "GameObject" then return "o", posInt(parts[6]) end
  if kind == "Item" then return "i", nil end
  return nil
end

-- The item a quest started from, when the game's GUID does not say: the only starting item DB knows for it.
local function startItem(questId)
  local db = NS.DB
  if type(db) ~= "table" or type(db.quest) ~= "function" then return nil end
  local ok, q = pcall(db.quest, questId, side())
  if not ok or type(q) ~= "table" or type(q.starts) ~= "table" or type(q.starts.item) ~= "table" then return nil end
  if #q.starts.item == 1 then return posInt(q.starts.item[1]) end
  return nil
end

-- Who the quest window or gossip belongs to: { key = "n:3143" | "o:123" | "i:456" | nil, kind, name, place }.
-- place is false for an item or a player (where the player stands is not where the item or player "is").
local function whoIsThere(questId, itemId)
  itemId = posInt(itemId)
  if itemId then return { key = "i:" .. itemId, kind = "i", place = false } end
  for _, unit in ipairs({ "npc", "questnpc" }) do
    local guid = call("UnitGUID", unit)
    if type(guid) == "string" and guid ~= "" then
      local kind, id = Collect.parseGUID(guid)
      if kind == "i" then
        id = posInt(call("C_Item.GetItemIDByGUID", guid)) or (questId and startItem(questId))
        return { key = id and ("i:" .. id) or nil, kind = "i", place = false }
      end
      if kind and id then
        return { key = kind .. ":" .. id, kind = kind, name = clean(call("UnitName", unit)), place = true }
      end
      return { place = false }   -- a player sharing a quest, or a GUID of a kind not known
    end
  end
  return nil
end
Collect.whoIsThere = whoIsThere

---------------------------------------------------------------------------------------------------------------
-- NPCs and objects: collect.npcs["n:3143"] = "name;uiMapID;x;y;sub-zone"
---------------------------------------------------------------------------------------------------------------

local function splitSemi(s)
  local out = {}
  for p in ((s or "") .. ";"):gmatch("([^;]*);") do out[#out + 1] = p end
  return out
end
Collect.split = splitSemi

local function noteNpc(c, who, map, x, y, sub)
  if not who or not who.key or (who.kind ~= "n" and who.kind ~= "o") then return end
  local npcs = NS.rdObj(c, "npcs")
  local old = splitSemi(npcs[who.key])
  local name = who.name or clean(old[1])
  local line
  if map then
    line = concat({ name or "", tostring(map), fmt(x), fmt(y), sub or "" }, ";")
  else
    line = concat({ name or "", old[2] or "", old[3] or "", old[4] or "", old[5] or "" }, ";")
  end
  if npcs[who.key] ~= line then
    npcs[who.key] = line
    changed("npc", who.key)
  end
end

---------------------------------------------------------------------------------------------------------------
-- Quest records: collect.quests[id] (or collect.unknown[id] when DB lacks the quest)
---------------------------------------------------------------------------------------------------------------

-- true = DB has the quest for this side, false = it does not, nil = no DB to ask.
local function known(id)
  local db = NS.DB
  if type(db) ~= "table" or type(db.quest) ~= "function" then return nil end
  local ok, q = pcall(db.quest, id, side())
  if not ok then return nil end
  return type(q) == "table"
end
Collect.known = known

-- The record to write for this quest, moved between quests and unknown when DB's answer changed.
local function record(c, id)
  local isUnknown = known(id) == false
  local quests, unknown = NS.rdObj(c, "quests"), NS.rdObj(c, "unknown")
  local target, other = quests, unknown
  if isUnknown then target, other = unknown, quests end
  local r = target[id]
  if type(r) ~= "table" then
    r = nil
    if type(other[id]) == "table" then r = other[id] other[id] = nil end
    r = r or {}
    target[id] = r
  end
  return r, isUnknown
end

-- The saved record of a quest (either table), or an empty table.
local function existing(c, id)
  if not c then return {} end
  local q, u = NS.rdObj(c, "quests")[id], NS.rdObj(c, "unknown")[id]
  return type(q) == "table" and q or type(u) == "table" and u or {}
end

-- Lays the fields read over the record (a field not read leaves the older reading in place) and stamps it.
local function save(id, fields, line)
  local c = store()
  id = posInt(id)
  if not c or not id then return nil end
  local r, isUnknown = record(c, id)
  for k, v in pairs(fields) do
    if v ~= nil then r[k] = v end
  end
  r.side = side() or r.side
  r.build = build() or r.build
  local t = now()
  if t > 0 then r.day = floor(t / 86400) end
  if isUnknown then
    changed("unknown", id, (line or ("quest " .. id)) .. " (not in Candle's data)")
  else
    changed("quest", id, line)
  end
  return r
end
Collect.save = save

-- "id:n,id:n" for the reward or choice items of the open quest window; "" when the window has none; nil when
-- the window could not be read.
local function itemList(kind, countFn)
  local n = posInt(call(countFn))
  if n == nil then
    local zero = num(call(countFn))
    if zero == 0 then return "" end
    return nil
  end
  local parts = {}
  for i = 1, math.min(n, ITEMS_MAX) do
    local info = { call("GetQuestItemInfo", kind, i) }
    local count = posInt(info[3]) or 1
    local id = posInt(info[6])
    if not id then
      local link = call("GetQuestItemLink", kind, i)
      if type(link) == "string" then id = posInt(link:match("item:(%d+)")) end
    end
    if id then parts[#parts + 1] = id .. ":" .. count end
  end
  if #parts == 0 then return nil end
  return concat(parts, ",")
end

local function spellList(id)
  local list = call("C_QuestInfoSystem.GetQuestRewardSpells", id)
  if type(list) ~= "table" then return nil end
  local parts = {}
  for _, s in ipairs(list) do
    local sid = posInt(type(s) == "table" and (s.spellID or s.id) or s)
    if sid then parts[#parts + 1] = tostring(sid) end
  end
  return concat(parts, ",")
end

-- Facts asked by quest id (C_QuestLog). inLog: the quest is in the log, so "no tag" means it has none.
local function readById(id, f)
  local inLog = call("C_QuestLog.IsOnQuest", id) == true
  local t = call("C_QuestLog.GetTitleForQuestID", id)
  if type(t) == "string" and t ~= "" and f.t == nil then f.t = t end
  local lv = posInt(call("C_QuestLog.GetQuestDifficultyLevel", id))
  if lv then f.lv = lv end
  local tag = call("C_QuestLog.GetQuestTagInfo", id)
  if type(tag) == "table" then
    f.tag = num(tag.tagID)
    f.tagName = clean(tag.tagName)
    if type(tag.isElite) == "boolean" then f.elite = tag.isElite end
  elseif inLog and fnAt("C_QuestLog.GetQuestTagInfo") then
    f.elite = false
  end
  if inLog then
    local g = num(call("C_QuestLog.GetSuggestedGroupSize", id))
    if g and g >= 0 then f.group = g end
  end
  local qt = num(call("C_QuestLog.GetQuestType", id))
  if qt then f.type = qt end
  local objs = call("C_QuestLog.GetQuestObjectives", id)
  if type(objs) == "table" and #objs > 0 then
    local out = {}
    for _, o in ipairs(objs) do
      if type(o) == "table" and type(o.text) == "string" then
        out[#out + 1] = { text(o.text) or "", type(o.type) == "string" and o.type or nil, num(o.numRequired) }
      end
    end
    if #out > 0 then f.objs = out end
  end
  return inLog
end

-- The open quest window's own globals (QuestFrame).
local function readWindow(event, id, f)
  local t = call("GetTitleText")
  if type(t) == "string" and t ~= "" then f.t = t end
  if event == "QUEST_DETAIL" then
    f.desc = text(call("GetQuestText"))
    f.obj = text(call("GetObjectiveText"))
  end
  if event == "QUEST_DETAIL" or event == "QUEST_COMPLETE" then
    local xp = num(call("GetRewardXP"))
    if xp and xp >= 0 then f.xp = xp end
    local money = num(call("GetRewardMoney"))
    if money and money >= 0 then f.money = money end
    f.items = itemList("reward", "GetNumQuestRewards")
    f.choices = itemList("choice", "GetNumQuestChoices")
    f.spells = spellList(id)
  end
end

---------------------------------------------------------------------------------------------------------------
-- Offers: collect.offers = { "time;giverKey;uiMapID;available ids;active ids" }, newest 3,000
---------------------------------------------------------------------------------------------------------------

local lastOffer = nil   -- { key, map, avail, active, at = clock(), ids = set }

local function push(c, name, line, max)
  local arr = NS.rdArr(c, name)
  arr[#arr + 1] = line
  if #arr > max then
    local out = {}
    for i = #arr - max + 1, #arr do out[#out + 1] = arr[i] end
    c[name] = out
  end
end

local function idText(ids)
  local parts = {}
  for i, id in ipairs(ids) do parts[i] = tostring(id) end
  return concat(parts, ",")
end

local function offer(who, map, avail, active, fromDetail)
  local c = store()
  if not c then return end
  local key = who and who.key or ""
  local a, b = idText(avail), idText(active)
  local t = clock()
  if lastOffer and lastOffer.key == key and t - lastOffer.at < OFFER_REPEAT then
    if fromDetail then
      local all = true
      for _, id in ipairs(avail) do if not lastOffer.ids[id] then all = false end end
      if all then return end
    elseif lastOffer.avail == a and lastOffer.active == b then
      return
    end
  end
  local ids = {}
  for _, id in ipairs(avail) do ids[id] = true end
  lastOffer = { key = key, avail = a, active = b, at = t, ids = ids }
  push(c, "offers", concat({ tostring(now()), key, map and tostring(map) or "", a, b }, ";"), OFFERS_MAX)
  changed("offer", key, (key ~= "" and key or "someone") .. " offers " .. #avail .. ", has " .. #active .. " active")
end

-- One gossip or greeting window: the giver, every quest it offers and has active.
local function readOffers(avail, active)
  local c = store()
  if not c then return end
  local who = whoIsThere(nil)
  local map, x, y, sub = where()
  if who and who.place then noteNpc(c, who, map, x, y, sub) end
  local a, b = {}, {}
  for _, q in ipairs(avail) do
    a[#a + 1] = q.id
    local f = { t = q.t, lv = q.lv }
    if who and who.key and who.place then f.giver, f.gmap, f.gx, f.gy, f.gsub = who.key, map, x, y, sub end
    if known(q.id) == false or f.giver then save(q.id, f) end
  end
  for _, q in ipairs(active) do
    b[#b + 1] = q.id
    if known(q.id) == false then save(q.id, { t = q.t, lv = q.lv }) end
  end
  offer(who, map, a, b, false)
end

local function gossipList(path)
  local out = {}
  local list = call(path)
  if type(list) ~= "table" then return out end
  for _, q in ipairs(list) do
    if type(q) == "table" then
      local id = posInt(q.questID)
      if id then out[#out + 1] = { id = id, t = type(q.title) == "string" and q.title ~= "" and q.title or nil, lv = posInt(q.questLevel) } end
    end
  end
  return out
end

local function onGossip()
  readOffers(gossipList("C_GossipInfo.GetAvailableQuests"), gossipList("C_GossipInfo.GetActiveQuests"))
end

-- The greeting window (QUEST_GREETING): GetAvailableQuestInfo(i) -> isTrivial, frequency, isRepeatable,
-- isLegendary, questID (Blizzard's documented returns); GetActiveQuestID(i).
local function greetingList(countFn, idOf, titleFn)
  local out = {}
  local n = num(call(countFn))
  for i = 1, n and math.min(n, 32) or 32 do
    local id = idOf(i)
    if not id then break end
    local t = call(titleFn, i)
    out[#out + 1] = { id = id, t = type(t) == "string" and t ~= "" and t or nil }
  end
  return out
end

local function onGreeting()
  local avail = greetingList("GetNumAvailableQuests", function(i)
    return posInt((select(5, call("GetAvailableQuestInfo", i))))
  end, "GetAvailableTitle")
  local active = greetingList("GetNumActiveQuests", function(i)
    return posInt(call("GetActiveQuestID", i))
  end, "GetActiveTitle")
  readOffers(avail, active)
end

---------------------------------------------------------------------------------------------------------------
-- The quest window: QUEST_DETAIL (giver), QUEST_PROGRESS and QUEST_COMPLETE (ender)
---------------------------------------------------------------------------------------------------------------

local lastEnder = nil   -- { id, key, map, x, y, sub, at = clock() }

local function onWindow(event, startItemID)
  local c = store()
  if not c then return end
  local id = posInt(call("GetQuestID"))
  if not id then return end
  local f = {}
  readWindow(event, id, f)
  readById(id, f)
  local who = whoIsThere(id, event == "QUEST_DETAIL" and startItemID or nil)
  local map, x, y, sub
  if who and who.place then map, x, y, sub = where() end
  if event == "QUEST_DETAIL" then
    if who and who.key then
      f.giver = who.key
      if who.place then f.gmap, f.gx, f.gy, f.gsub = map, x, y, sub end
    end
  else
    if who and who.key and who.kind ~= "i" then
      f.ender = who.key
      if who.place then f.emap, f.ex, f.ey, f.esub = map, x, y, sub end
      lastEnder = { id = id, key = who.key, map = map, x = x, y = y, sub = sub, at = clock() }
    end
  end
  if who and who.place then noteNpc(c, who, map, x, y, sub) end
  local words = event == "QUEST_DETAIL" and "read" or event == "QUEST_PROGRESS" and "progress window of" or "reward window of"
  save(id, f, words .. " " .. id .. (f.t and (" " .. f.t) or "") .. (who and who.key and (" at " .. who.key) or ""))
  if event == "QUEST_DETAIL" and who and who.place and who.key then offer(who, map, { id }, {}, true) end
end

---------------------------------------------------------------------------------------------------------------
-- Accept and turn in
---------------------------------------------------------------------------------------------------------------

local accepted = {}   -- questId -> { at = clock(), level } this session

-- QUEST_ACCEPTED's payload is (questID) on the current client and (questLogIndex, questID) on older ones.
local function acceptedId(a, b)
  if posInt(b) then return posInt(b) end
  return posInt(a)
end
Collect.acceptedId = acceptedId

local function onAccepted(_, a, b)
  if not store() then return end
  local id = acceptedId(a, b)
  if not id then return end
  accepted[id] = { at = clock(), level = playerLevel() }
  local f = {}
  readById(id, f)
  local idx = posInt(call("C_QuestLog.GetLogIndexForQuestID", id))
  local info = idx and call("C_QuestLog.GetInfo", idx)
  if type(info) == "table" then
    if type(info.title) == "string" and info.title ~= "" and f.t == nil then f.t = info.title end
    local lv = posInt(info.level)
    if lv and f.lv == nil then f.lv = lv end
    local g = num(info.suggestedGroup)
    if g and g >= 0 and f.group == nil then f.group = g end
  end
  local old = existing(store(), id)
  if old.xp == nil then
    local xp = num(call("GetQuestLogRewardXP", id))
    if xp and xp >= 0 then f.xp = xp end
  end
  if old.money == nil then
    local money = num(call("GetQuestLogRewardMoney", id))
    if money and money >= 0 then f.money = money end
  end
  save(id, f, "accepted " .. id .. (f.t and (" " .. f.t) or "") .. " at level " .. tostring(accepted[id].level or "?"))
end

local function onTurnedIn(_, questID, xpReward, moneyReward)
  local c = store()
  local id = posInt(questID)
  if not c or not id then return end
  local level = playerLevel()
  local xp, money = num(xpReward), num(moneyReward)
  local secs = ""
  local acc = accepted[id]
  if acc then
    local d = clock() - acc.at
    if d >= 0 then secs = tostring(floor(d + 0.5)) end
    accepted[id] = nil
  end
  push(c, "turnins", concat({ tostring(now()), tostring(id), level and tostring(level) or "", xp and tostring(xp) or "",
    money and tostring(money) or "", secs }, ";"), TURNINS_MAX)
  changed("turnin", id, nil)
  -- the ender: the NPC of this quest's progress or reward window, else whoever the game says is in front of us
  local f = {}
  local e = lastEnder
  if e and e.id == id and clock() - e.at < ENDER_KEEP then
    f.ender, f.emap, f.ex, f.ey, f.esub = e.key, e.map, e.x, e.y, e.sub
  else
    local who = whoIsThere(id)
    if who and who.key and who.kind ~= "i" then
      f.ender = who.key
      if who.place then f.emap, f.ex, f.ey, f.esub = where() end
    end
  end
  local r = existing(c, id)
  if r.xp == nil and xp and xp > 0 then f.xp = xp end
  save(id, f, "turned in " .. id .. ": " .. (xp and (xp .. " XP") or "XP not given") .. ", "
    .. (money and (money .. " copper") or "money not given") .. (secs ~= "" and (", " .. secs .. " s after accepting") or ""))
end

---------------------------------------------------------------------------------------------------------------
-- Maps: explored pieces, flight points
---------------------------------------------------------------------------------------------------------------

-- "w;h;offsetX;offsetY;fileID,fileID,..." for one GetExploredMapTextures entry, nil when a number is missing.
function Collect.pieceText(e)
  if type(e) ~= "table" then return nil end
  local w, h, ox, oy = num(e.textureWidth), num(e.textureHeight), num(e.offsetX), num(e.offsetY)
  if not (w and h and ox and oy) or type(e.fileDataIDs) ~= "table" then return nil end
  local ids = {}
  for _, fid in ipairs(e.fileDataIDs) do
    local n = num(fid)
    if not n then return nil end
    ids[#ids + 1] = fmt(n)
  end
  if #ids == 0 then return nil end
  return concat({ fmt(w), fmt(h), fmt(ox), fmt(oy), concat(ids, ",") }, ";")
end

local function readExplored(map)
  local c = store()
  map = posInt(map)
  if not c or not map then return 0 end
  local list = call("C_MapExplorationInfo.GetExploredMapTextures", map)
  if type(list) ~= "table" then return 0 end
  local explored = NS.rdObj(c, "explored")
  local arr = explored[map]
  if type(arr) ~= "table" then arr = {} exploredSets[map] = {} end
  local set = exploredSets[map]
  if not set then
    set = {}
    for _, s in ipairs(arr) do set[s] = true end
    exploredSets[map] = set
  end
  local added = 0
  for _, e in ipairs(list) do
    local s = Collect.pieceText(e)
    if s and not set[s] then
      set[s] = true
      arr[#arr + 1] = s
      added = added + 1
    end
  end
  if added > 0 then explored[map] = arr end
  if added > 0 then changed("explored", map, added .. " new map piece" .. (added == 1 and "" or "s") .. " on map " .. map) end
  return added
end
Collect.readExplored = readExplored

-- collect.taxi[nodeID] = "name;uiMapID;x;y" for every node the client lists on that map. A reading on a zone map
-- is kept over one from a continent or another map. It says nothing about which nodes the character knows: the
-- node's `isUndiscovered` is false for every node on Forever, the other faction's included (PLAN.md 7, U5; and the
-- owner's saved file of 2026-11-22 held 15 Alliance-only nodes as "known" by a Horde character through it, P2-035).
local function readTaxiMap(c, map)
  local nodes = call("C_TaxiMap.GetTaxiNodesForMap", map)
  if type(nodes) ~= "table" then return 0, {}, {} end
  local taxi = NS.rdObj(c, "taxi")
  local m = mapInfo(map)
  local isZone = m and m.type == 3
  local n, knownIds, changedIds = 0, {}, {}
  for _, node in ipairs(nodes) do
    if type(node) == "table" then
      local id = posInt(node.nodeID)
      if id then
        local x, y
        if type(node.position) == "table" then
          local px, py = num(node.position.x), num(node.position.y)
          if (px == nil or py == nil) and type(node.position.GetXY) == "function" then
            local ok, a, b = pcall(node.position.GetXY, node.position)
            if ok then px, py = num(a), num(b) end
          end
          if px and py then x, y = round2(px * 100), round2(py * 100) end
        end
        local line = concat({ clean(node.name) or "", tostring(map), fmt(x), fmt(y) }, ";")
        local old = taxi[id]
        local keep = false
        if type(old) == "string" and old ~= line then
          local oldMap = posInt(splitSemi(old)[2])
          local om = oldMap and mapInfo(oldMap)
          if oldMap ~= map and om and om.type == 3 and not isZone then keep = true end
        end
        if not keep and old ~= line then
          taxi[id] = line
          n = n + 1
          changedIds[#changedIds + 1] = id
        end
      end
    end
  end
  return n, knownIds, changedIds
end

-- Every map to read flight points on: the flight map's own (when the client says), the player's zone and the
-- continent above it, continent first so the zone's readings win.
local function taxiMaps()
  local list, seen = {}, {}
  local function add(m) m = posInt(m) if m and not seen[m] then seen[m] = true list[#list + 1] = m end end
  local zone = zoneOf(posInt(call("C_Map.GetBestMapForUnit", "player")))
  local cont = nil
  local m = zone and mapInfo(zone)
  if m and m.parent then
    local p = mapInfo(m.parent)
    if p and p.type == 2 then cont = m.parent end
  end
  add(call("GetTaxiMapID"))
  add(cont)
  add(zone)
  return list
end

-- atMaster: the flight map is open, so which nodes the character knows may be saved for it. Known = the nodes
-- C_TaxiMap.GetAllTaxiNodes gives the state Current or Reachable (the client's own Enum.FlightPathState); nothing
-- else counts (P2-035). NOT seen in game that Forever fills `state`: when it does not, nothing is saved and
-- "Getting there" keeps asking for a flight map.
local function readTaxi(atMaster)
  local c = store()
  if not c then return end
  local written, knownIds, seen, wrote = 0, {}, {}, {}
  for _, map in ipairs(taxiMaps()) do
    local _, ids, changedIds = readTaxiMap(c, map)
    for _, id in ipairs(changedIds) do if not wrote[id] then wrote[id] = true written = written + 1 end end
    if atMaster then
      local all = call("C_TaxiMap.GetAllTaxiNodes", map)
      if type(all) == "table" then
        for _, node in ipairs(all) do
          local id = type(node) == "table" and posInt(node.nodeID)
          -- Enum.FlightPathState: 0 Current, 1 Reachable, 2 Unreachable
          if id and (node.state == 0 or node.state == 1) and not seen[id] then seen[id] = true knownIds[#knownIds + 1] = id end
        end
      end
    end
  end
  local added = 0
  if atMaster and #knownIds > 0 and type(NS.Game) == "table" and type(NS.Game.noteTaxi) == "function" then
    local ok, n = pcall(NS.Game.noteTaxi, knownIds)
    added = ok and tonumber(n) or 0
  end
  if written > 0 or added > 0 then
    changed("taxi", nil, written .. " flight point" .. (written == 1 and "" or "s") .. " read"
      .. (atMaster and (", " .. #knownIds .. " known to this character") or ""))
  end
end
Collect.readTaxi = readTaxi

local exploreDue = false
local function scheduleExplore()
  local function run()
    exploreDue = false
    local map = posInt(call("C_Map.GetBestMapForUnit", "player"))
    if map then
      readExplored(map)
      local z = zoneOf(map)
      if z and z ~= map then readExplored(z) end
    end
    readTaxi(false)
  end
  if exploreDue then return end
  exploreDue = true
  if not (type(NS.after) == "function" and NS.after(EXPLORE_DELAY, run)) then run() end
end

---------------------------------------------------------------------------------------------------------------
-- Reading back: unknown quests per zone
---------------------------------------------------------------------------------------------------------------

local function mapOfZoneKey(zoneKey)
  if type(zoneKey) == "number" then return zoneKey end
  if type(zoneKey) ~= "string" then return nil end
  local m = posInt(zoneKey:match("^m(%d+)$"))
  if m then return m end
  local db = NS.DB
  if type(db) == "table" and type(db.zone) == "function" then
    local ok, z = pcall(db.zone, zoneKey)
    if ok and type(z) == "table" then return posInt(z.map) end
  end
  return nil
end

function Collect.unknownIn(zoneKey)
  local out = {}
  local map = mapOfZoneKey(zoneKey)
  local c = store()
  if not map or not c then return out end
  for id, r in pairs(NS.rdObj(c, "unknown")) do
    if type(id) == "number" and type(r) == "table" then
      local m, x, y = r.gmap, r.gx, r.gy
      if m == nil then m, x, y = r.emap, r.ex, r.ey end
      if m == map or (m and zoneOf(m) == map) then
        out[#out + 1] = { id = id, t = r.t, lv = r.lv, giver = r.giver or r.ender, x = x, y = y }
      end
    end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------------------------------------------

local function on(event, fn)
  if type(NS.on) == "function" then return NS.on(event, fn) end
  return false
end

on("QUEST_DETAIL", function(event, startItemID) onWindow(event, startItemID) end)
on("QUEST_PROGRESS", function(event) onWindow(event) end)
on("QUEST_COMPLETE", function(event) onWindow(event) end)
on("QUEST_ACCEPTED", onAccepted)
on("QUEST_TURNED_IN", onTurnedIn)
on("GOSSIP_SHOW", function() onGossip() end)
on("QUEST_GREETING", function() onGreeting() end)
on("TAXIMAP_OPENED", function() readTaxi(true) end)
on("PLAYER_ENTERING_WORLD", function() scheduleExplore() end)
on("ZONE_CHANGED_NEW_AREA", function() scheduleExplore() end)
on("ZONE_CHANGED", function() scheduleExplore() end)

if type(NS.onStart) == "function" then
  NS.onStart(function()
    store()   -- heal a corrupt table once, at load
  end)
end
