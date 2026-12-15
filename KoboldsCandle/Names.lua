-- Kobold's Candle: names in the client's own language, and one fold for matching (wave C, LANG; notes/names.md).
-- Candle's data names every quest, NPC, object, item and zone in English. On a client in another language the game
-- knows some of those names in its own language; this file gives the client's name when a call answers it NOW (no
-- wait for the server needed for a right answer), else the data's. It changes nothing any other file returns: views
-- read it when it exists (`NS.Names`), and without it they keep the data's names.
--
--   Names.quest(id [, side])     -> name, src   C_QuestLog.GetTitleForQuestID (the client's cached title), else the
--                                               data's (DB.quest(id, side).name; side "A" | "H" | an env, nil = "A")
--   Names.item(id [, opts])      -> name, src   C_Item.GetItemNameByID, C_Item.GetItemInfo, GetItemInfo; when none
--                                               answers, the client is asked to load the item ONCE
--                                               (C_Item.RequestLoadItemDataByID), and the data's name is answered
--                                               meanwhile; every call that can start a query is inside the budget
--                                               (LOAD_PER_SECOND ids a second). opts.noLoad = true: no call that
--                                               can start a query (only IsItemDataCachedByID, then the reads when it
--                                               says loaded); the id stays open for a later plain call. An item the
--                                               client said it cannot load is not asked again this session
--   Names.npc(id), Names.object(id) -> name, src   the name the collector saved when the game showed that NPC or
--                                               object (collect.npcs["n:<id>"] / ["o:<id>"]), else the data's. No
--                                               call names an NPC by id at once on Forever (PLAN.md 7: the tooltip
--                                               route answers 2 s later), so nothing is asked of the game for them
--   Names.zone(zoneKey)          -> name, src   C_Map.GetMapInfo(zone.map).name (NS.Game.mapInfo), else the data's
--     src is "client" when the game's name is used and differs from the data's, "data" otherwise (equal names:
--     "data"); nil, nil when neither knows the thing.
--   Names.both(kind, id [, side]) -> shown, other   the client's and the data's names when they differ (other =
--                                               the data's), else the one name and nil: a search matches either
--   Names.fold(text)             -> folded text | nil   one fold for search and filters (below)
--   Names.match(needle, hay)     -> rank | nil  Names.RANK: 1 exact, 2 start of the text, 3 start of a word, 4 inside
--   Names.matchFolded(fn, fh)    the same on texts already folded (no fold per call)
--   Names.folded(kind, id [, side]) -> folded shown, folded other (cached with the name)
--   Names.matchAny(needle, kind, id [, side]) -> best rank, "client" | "data" | nil
--   Names.questTagged(id, env)   Model.taggedName's text with the client's title (same-named quests)
--   Names.onChange(fn)           fn(kind, id) once when a cached name really changed (the item or quest arrived and
--                                               reads differently); never for an unchanged name or a failed load
--   Names.forget(kind [, id])    drop the cache of one id or of a kind; Names.reset() drops everything
--   Names.stats()                what was asked and answered, for /candle lang
--
-- Every game call is behind type() and pcall. Each id is asked of the game at most once until the client says its
-- data arrived (GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT for items, QUEST_DATA_LOAD_RESULT / QUEST_ACCEPTED
-- for quests) or the collector saved a new reading: a paint makes no game call for a name it showed before.
-- Names.stats(): these counts (read by the tests).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Names = NS.Names or {}
NS.Names = Names

local type, pairs, ipairs, pcall, tostring, tonumber, rawget, select = type, pairs, ipairs, pcall, tostring, tonumber,
  rawget, select
local floor, byte, find = math.floor, string.byte, string.find

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function text(v) if type(v) == "string" and v ~= "" then return v end return nil end

---------------------------------------------------------------------------------------------------------------
-- The fold
---------------------------------------------------------------------------------------------------------------
-- The escapes are those of TipIndex.fold (which stays as it is): an escaped bar ("||") is one "|" of text; colour
-- starts ("|cAARRGGBB", "|cnNAME:"), "|r", textures ("|T..|t") and atlases ("|A..|a") are taken out; a link
-- ("|H..|h<text>|h") becomes its visible text; a non-breaking space is a space. Then: A-Z lower case (by byte range,
-- never the C library's locale); Latin-1 letters lower case AND without their accents (e -> e for é, ß -> ss, æ -> ae,
-- œ -> oe); Cyrillic upper case to lower case, ё as е; the typographic apostrophe (U+2019) as "'"; runs of space
-- made one, none at the ends. Korean and Chinese letters are kept as they are (no case). For a text of ASCII only the
-- answer is TipIndex.fold's (tests/lua/names_mock.lua pins it).

local BAR = "\1"
local ASCII_LOWER = {}
for c = 65, 90 do ASCII_LOWER[string.char(c)] = string.char(c + 32) end

-- U+00C0 .. U+00FF (UTF-8 C3 80 .. C3 BF) -> base letters, lower case; × and ÷ kept
local LATIN = {}
do
  local bases = {
    "a", "a", "a", "a", "a", "a", "ae", "c", "e", "e", "e", "e", "i", "i", "i", "i",     -- C0 .. CF
    "d", "n", "o", "o", "o", "o", "o", false, "o", "u", "u", "u", "u", "y", "th", "ss",  -- D0 .. DF
    "a", "a", "a", "a", "a", "a", "ae", "c", "e", "e", "e", "e", "i", "i", "i", "i",     -- E0 .. EF
    "d", "n", "o", "o", "o", "o", "o", false, "o", "u", "u", "u", "u", "y", "th", "y",   -- F0 .. FF
  }
  for i = 0, 63 do
    if bases[i + 1] then LATIN["\195" .. string.char(128 + i)] = bases[i + 1] end
  end
  LATIN["\197\146"], LATIN["\197\147"], LATIN["\197\184"] = "oe", "oe", "y"     -- Œ œ Ÿ
end

-- Cyrillic: U+0400 .. U+040F (D0 80 .. 8F) -> U+0450 .. U+045F (D1 90 .. 9F); U+0410 .. U+041F (D0 90 .. 9F) ->
-- U+0430 .. U+043F (D0 B0 .. BF); U+0420 .. U+042F (D0 A0 .. AF) -> U+0440 .. U+044F (D1 80 .. 8F); Ё and ё -> е
local CYR = {}
do
  for i = 0, 15 do CYR["\208" .. string.char(128 + i)] = "\209" .. string.char(144 + i) end
  for i = 0, 15 do CYR["\208" .. string.char(144 + i)] = "\208" .. string.char(176 + i) end
  for i = 0, 15 do CYR["\208" .. string.char(160 + i)] = "\209" .. string.char(128 + i) end
  CYR["\208\129"], CYR["\209\145"] = "\208\181", "\208\181"
end

function Names.fold(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("||", BAR)
  s = s:gsub("|H.-|h(.-)|h", "%1")
  s = s:gsub("|cn[^:|]*:", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  s = s:gsub("\194\160", " ")
  s = s:gsub("[A-Z]", ASCII_LOWER)
  s = s:gsub("[\195\197][\128-\191]", LATIN)
  s = s:gsub("[\208\209][\128-\191]", CYR)
  s = s:gsub("\226\128\153", "'")
  s = s:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  s = s:gsub(BAR, "|")
  if s == "" then return nil end
  return s
end

---------------------------------------------------------------------------------------------------------------
-- Matching
---------------------------------------------------------------------------------------------------------------

Names.RANK = { exact = 1, start = 2, word = 3, inside = 4 }

-- a byte that ends a word: ASCII that is not a letter or a digit (UTF-8 letters are bytes >= 128: never a break)
local function isBreak(b)
  if not b then return true end
  if b >= 128 then return false end
  return not ((b >= 48 and b <= 57) or (b >= 65 and b <= 90) or (b >= 97 and b <= 122))
end

function Names.matchFolded(n, h)
  if type(n) ~= "string" or type(h) ~= "string" or n == "" then return nil end
  if n == h then return 1 end
  local s = find(h, n, 1, true)
  if not s then return nil end
  if s == 1 then return 2 end
  while s do
    if isBreak(byte(h, s - 1)) then return 3 end
    s = find(h, n, s + 1, true)
  end
  return 4
end

function Names.match(needle, hay)
  return Names.matchFolded(Names.fold(needle), Names.fold(hay))
end

---------------------------------------------------------------------------------------------------------------
-- Calling the client
---------------------------------------------------------------------------------------------------------------

local calls = 0          -- game calls made for names (the tests count them)
-- api(rawget(_G, "C_Item"), "GetItemNameByID") -> the function or nil (globals named by plain strings only)
local function api(t, name)
  if not isTable(t) then return nil end
  local f = t[name]
  return isFn(f) and f or nil
end
local function global(f) return isFn(f) and f or nil end
local function ask(f, ...)
  if not f then return nil end
  calls = calls + 1
  local ok, a = pcall(f, ...)
  if ok then return a end
  return nil
end

local function now()
  local f = rawget(_G, "GetTime")
  if isFn(f) then
    local ok, t = pcall(f)
    if ok and type(t) == "number" then return t end
  end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- The cache: cache[kind][key] = { name, src, data, client, miss, asked, retry, f1, f2 }
---------------------------------------------------------------------------------------------------------------

local KINDS = { "quest", "item", "npc", "object", "zone" }
local cache = {}
local counts = {}        -- kind -> { asked, client, data, none }
local loads = { asked = 0, arrived = 0, budget = 0, second = nil, skipped = 0, cannot = 0 }
local listeners = {}
local events = {}        -- event -> true (registered) | false (refused) | nil (not tried)

local function fresh()
  cache, counts = {}, {}
  for _, k in ipairs(KINDS) do cache[k] = {}; counts[k] = { asked = 0, client = 0, data = 0, none = 0 } end
end
fresh()

Names.LOAD_PER_SECOND = 30   -- item load requests at most this many a second (a search over thousands of items)
Names.LOAD_NO_CLOCK = 500    -- and at most this many in all when the client gives no clock

local DB = function() return NS.DB end

local function sideOf(side)
  if isTable(side) then side = side.side end
  return side == "H" and "H" or "A"
end

local function entry(kind, key, data, client)
  local e = { data = data, client = client }
  if client and client ~= data then e.name, e.src = client, "client"
  elseif data then e.name, e.src = data, "data"
  elseif client then e.name, e.src = client, "client"
  end
  local c = counts[kind]
  c.asked = c.asked + 1
  if e.src == "client" then c.client = c.client + 1 elseif e.src == "data" then c.data = c.data + 1 else c.none = c.none + 1 end
  cache[kind][key] = e
  return e
end

local function dataName(kind, id, side)
  local d = DB()
  if not isTable(d) then return nil end
  local f = d[kind]
  if not isFn(f) then return nil end
  local ok, r = pcall(f, id, side)
  if ok and isTable(r) then return text(r.name) end
  return nil
end

-- the name the collector saved for an NPC ("n:<id>") or an object ("o:<id>"): "name;uiMapID;x;y;sub-zone"
local function seenName(prefix, id)
  local f = NS.saved
  if not isFn(f) then return nil end
  local ok, db = pcall(f)
  if not ok or not isTable(db) or not isTable(db.collect) or not isTable(db.collect.npcs) then return nil end
  local line = db.collect.npcs[prefix .. id]
  if type(line) ~= "string" then return nil end
  local name = line:match("^([^;]*)")
  return text(name)
end

---------------------------------------------------------------------------------------------------------------
-- Events: when the client says data arrived, the cached name of that id goes
---------------------------------------------------------------------------------------------------------------

local function tell(kind, id)
  for i = 1, #listeners do pcall(listeners[i], kind, id) end
end

function Names.onChange(fn)
  if isFn(fn) then listeners[#listeners + 1] = fn end
end

-- the cache key of an id: zones by their key as text, the others by number (review F9: forget("zone", 1411) and
-- forget("item", "2589") find their entry)
local function keyOf(kind, id)
  if kind == "zone" then return id ~= nil and tostring(id) or nil end
  return tonumber(id)
end

function Names.forget(kind, id)
  if not cache[kind] then return false end
  if id == nil then cache[kind] = {} return true end
  local had = false
  if kind == "quest" then
    local n = tonumber(id)
    if not n then return false end
    for _, s in ipairs({ "A", "H" }) do
      local k = s .. ":" .. n
      if cache.quest[k] then had = true; cache.quest[k] = nil end
    end
  else
    local k = keyOf(kind, id)
    if k == nil then return false end
    if cache[kind][k] then had = true end
    cache[kind][k] = nil
  end
  return had
end

-- The data arrived for a cached id: its name is read again (calls that only read what the client now has) and the
-- entry is updated in place. -> true when the NAME changed (only then are listeners told: review F4, and the
-- SEARCH fix relies on one onChange per id per real change, never a storm for the same id).
local function renew(kind, key, data, client)
  local e = cache[kind][key]
  if not e then return false end
  local before = e.name
  e.data, e.client = data, client
  if client and client ~= e.data then e.name, e.src = client, "client"
  elseif e.data then e.name, e.src = e.data, "data"
  elseif client then e.name, e.src = client, "client"
  else e.name, e.src = nil, nil end
  e.f1, e.f2 = nil, nil
  return e.name ~= before
end

local onItem, onQuest      -- set below, once the calls they use are defined

local listening = false
local function listen()
  if listening then return end
  listening = true
  if isFn(NS.on) then
    for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do events[e] = NS.on(e, onItem) == true end
    for _, e in ipairs({ "QUEST_DATA_LOAD_RESULT", "QUEST_ACCEPTED" }) do events[e] = NS.on(e, onQuest) == true end
  end
  local C = NS.Collect
  if isTable(C) and isFn(C.onChange) then
    pcall(C.onChange, function(questId, kind, key)
      if kind == "npc" and type(key) == "string" then
        local p, n = key:match("^([no]):(%d+)$")
        n = tonumber(n)
        if n then
          local k = p == "n" and "npc" or "object"
          if renew(k, n, dataName(k, n), seenName(p .. ":", n)) then tell(k, n) end
        end
      end
      if questId then onQuest(nil, questId) end
    end)
    events["Collect.onChange"] = true
  else
    events["Collect.onChange"] = false
  end
end

---------------------------------------------------------------------------------------------------------------
-- The five kinds
---------------------------------------------------------------------------------------------------------------

function Names.quest(id, side)
  id = tonumber(id)
  if not id then return nil, nil end
  listen()
  side = sideOf(side)
  local key = side .. ":" .. id
  local e = cache.quest[key]
  if not e then
    local client = text(ask(api(rawget(_G, "C_QuestLog"), "GetTitleForQuestID"), id))
    e = entry("quest", key, dataName("quest", id, side), client)
  end
  return e.name, e.src
end

-- The client's item name now, without waiting. GetItemNameByID / GetItemInfo can themselves queue a server query
-- for an item the client has not loaded (review F5), so they are called only (a) when C_Item.IsItemDataCachedByID
-- says the item is loaded (a check documented as reading the client's cache only; probed: absent, it is never
-- assumed), or (b) as a real request, inside the load budget (mayLoad). -> name | nil
local function itemRead(id)
  local C = rawget(_G, "C_Item")
  local n = text(ask(api(C, "GetItemNameByID"), id))
  if n then return n end
  n = text(ask(api(C, "GetItemInfo"), id))
  if n then return n end
  return text(ask(global(rawget(_G, "GetItemInfo")), id))
end
-- true when the client says the item is loaded, false when it says not, nil when it has no such check
local function itemCached(id)
  local f = api(rawget(_G, "C_Item"), "IsItemDataCachedByID")
  if not f then return nil end
  calls = calls + 1
  local ok, v = pcall(f, id)
  if ok and v == true then return true end
  if ok and v == false then return false end
  return nil
end
local cannot = {}        -- item id -> true: the client said it cannot load it (this session; review F4)

local function mayLoad()
  local t = now()
  if not t then
    if loads.asked >= Names.LOAD_NO_CLOCK then return false, nil end
    return true, nil
  end
  local s = floor(t)
  if loads.second ~= s then loads.second, loads.budget = s, 0 end
  if loads.budget >= Names.LOAD_PER_SECOND then return false, s + 1 end
  loads.budget = loads.budget + 1
  return true, nil
end

-- Names.item(id [, { noLoad = true }]). The calls it makes (notes/names.md 2):
--   cannot[id] (the client said the load failed): none; the data's name.
--   noLoad: C_Item.IsItemDataCachedByID only; when it says loaded, GetItemNameByID / GetItemInfo (cached: no query);
--     else (not loaded, or no such check) none: the data's name, cached as `soft`, so a later plain call still asks.
--   plain: IsItemDataCachedByID when it exists; loaded -> the reads, no budget. Otherwise the id is one request
--     out of the budget (LOAD_PER_SECOND): the reads, then RequestLoadItemDataByID when they gave no name. Budget
--     spent: no call at all, `retry` at the next second.
function Names.item(id, opts)
  id = tonumber(id)
  if not id then return nil, nil end
  listen()
  local noLoad = isTable(opts) and opts.noLoad == true
  local e = cache.item[id]
  if e and not noLoad then
    if e.soft then cache.item[id] = nil; e = nil
    elseif e.retry then
      local t = now()
      if t and t >= e.retry then cache.item[id] = nil; e = nil end
    end
  end
  if not e then
    local data = dataName("item", id)
    if cannot[id] then
      e = entry("item", id, data, nil)
      e.miss, e.cannot = true, true
      return e.name, e.src
    end
    local cached = itemCached(id)
    if cached == true then
      e = entry("item", id, data, itemRead(id))
      if not e.client then e.miss = true end
    elseif noLoad then
      e = entry("item", id, data, nil)
      e.miss, e.soft = true, true
    else
      local can, retry = mayLoad()
      if not can then
        e = entry("item", id, data, nil)
        e.miss, e.retry = true, retry
        loads.skipped = loads.skipped + 1
      else
        local client = itemRead(id)
        e = entry("item", id, data, client)
        if not client then
          e.miss, e.asked = true, true
          local f = api(rawget(_G, "C_Item"), "RequestLoadItemDataByID")
          if f then ask(f, id) end
          loads.asked = loads.asked + 1
        end
      end
    end
  end
  return e.name, e.src
end

-- GET_ITEM_INFO_RECEIVED / ITEM_DATA_LOAD_RESULT (itemID, success). success == false: the client cannot load that
-- item: it is marked for the session (no further request), the data's name stays and nobody is told. Otherwise the
-- name is read again from what the client now holds (no request: the item is loaded) and listeners are told only
-- when it changed. An id nobody asked for is left alone.
function onItem(_, itemID, success)
  local id = tonumber(itemID)
  if not id then return end
  local e = cache.item[id]
  if not e then return end
  if e.asked and not e.arrived then loads.arrived = loads.arrived + 1; e.arrived = true end
  if success == false then
    if not cannot[id] then cannot[id] = true; loads.cannot = loads.cannot + 1 end
    e.cannot, e.retry, e.soft = true, nil, nil
    return
  end
  local client = itemRead(id)
  e.retry, e.soft = nil, nil
  e.miss = client == nil or nil
  if renew("item", id, e.data, client) then tell("item", id) end
end

-- QUEST_DATA_LOAD_RESULT / QUEST_ACCEPTED (any numeric payload taken as a quest id), and the collector's quest
-- readings: each cached side's title read again (GetTitleForQuestID reads the client's cache, PLAN 2.3); told once
-- per id when a name changed.
function onQuest(_, ...)
  for i = 1, select("#", ...) do
    local id = tonumber((select(i, ...)))
    if id then
      local changed = false
      for _, s in ipairs({ "A", "H" }) do
        local key = s .. ":" .. id
        if cache.quest[key] then
          local client = text(ask(api(rawget(_G, "C_QuestLog"), "GetTitleForQuestID"), id))
          if renew("quest", key, dataName("quest", id, s), client) then changed = true end
        end
      end
      if changed then tell("quest", id) end
    end
  end
end

function Names.npc(id)
  id = tonumber(id)
  if not id then return nil, nil end
  listen()
  local e = cache.npc[id]
  if not e then e = entry("npc", id, dataName("npc", id), seenName("n:", id)) end
  return e.name, e.src
end

function Names.object(id)
  id = tonumber(id)
  if not id then return nil, nil end
  listen()
  local e = cache.object[id]
  if not e then e = entry("object", id, dataName("object", id), seenName("o:", id)) end
  return e.name, e.src
end

local function mapName(map)
  local G = NS.Game
  if isTable(G) and isFn(G.mapInfo) then
    calls = calls + 1
    local ok, m = pcall(G.mapInfo, map)
    if ok and isTable(m) then return text(m.name) end
    return nil
  end
  local m = ask(api(rawget(_G, "C_Map"), "GetMapInfo"), map)
  if isTable(m) then return text(m.name) end
  return nil
end

function Names.zone(zoneKey)
  if type(zoneKey) ~= "string" and type(zoneKey) ~= "number" then return nil, nil end
  local key = tostring(zoneKey)
  local e = cache.zone[key]
  if not e then
    local d = DB()
    local z
    if isTable(d) and isFn(d.zone) then
      local ok, r = pcall(d.zone, key)
      if ok and isTable(r) then z = r end
    end
    local client = z and tonumber(z.map) and mapName(tonumber(z.map)) or nil
    e = entry("zone", key, z and text(z.name) or nil, client)
  end
  return e.name, e.src
end

local GET = { quest = Names.quest, item = Names.item, npc = Names.npc, object = Names.object, zone = Names.zone }

local function entryOf(kind, id, side)
  local get = GET[kind]
  if not get then return nil end
  if kind == "quest" then
    get(id, side)
    local n = tonumber(id)
    return n and cache.quest[sideOf(side) .. ":" .. n] or nil
  end
  if kind == "item" then get(id, { noLoad = isTable(side) and side.noLoad or nil }) else get(id) end
  if kind == "zone" then return cache.zone[tostring(id)] end
  local n = tonumber(id)
  return n and cache[kind][n] or nil
end

function Names.both(kind, id, side)
  local e = entryOf(kind, id, side)
  if not e or not e.name then return nil, nil end
  if e.src == "client" and e.data and e.data ~= e.name then return e.name, e.data end
  return e.name, nil
end

function Names.folded(kind, id, side)
  local e = entryOf(kind, id, side)
  if not e or not e.name then return nil, nil end
  if e.f1 == nil then
    e.f1 = Names.fold(e.name) or false
    local other = e.src == "client" and e.data and e.data ~= e.name and e.data or nil
    e.f2 = other and Names.fold(other) or false
    if e.f2 == e.f1 then e.f2 = false end
  end
  return e.f1 or nil, e.f2 or nil
end

function Names.matchAny(needle, kind, id, side)
  local n = Names.fold(needle)
  if not n then return nil, nil end
  local e = entryOf(kind, id, side)
  if not e or not e.name then return nil, nil end
  local f1, f2 = Names.folded(kind, id, side)
  local r1, r2 = Names.matchFolded(n, f1), Names.matchFolded(n, f2)
  if r1 and (not r2 or r1 <= r2) then return r1, e.src end
  if r2 then return r2, "data" end
  return nil, nil
end

function Names.questTagged(id, env)
  local name = Names.quest(id, env)
  if not name then name = "quest " .. tostring(id) end
  local M = NS.Model
  if isTable(M) and isFn(M.questTag) then
    local ok, t = pcall(M.questTag, id, env)
    if ok and type(t) == "string" and t ~= "" then return name .. " (" .. t .. ")", name, t end
  end
  return name, name, nil
end

function Names.reset()
  fresh()
  calls = 0
  loads.asked, loads.arrived, loads.budget, loads.second, loads.skipped, loads.cannot = 0, 0, 0, nil, 0, 0
  for k in pairs(cannot) do cannot[k] = nil end
end

function Names.stats()
  local out = { calls = calls, loads = {}, events = {}, kinds = {} }
  for k, v in pairs(loads) do out.loads[k] = v end
  for k, v in pairs(events) do out.events[k] = v end
  for _, k in ipairs(KINDS) do
    local c = counts[k]
    out.kinds[k] = { asked = c.asked, client = c.client, data = c.data, none = c.none }
  end
  return out
end

-- /candle lang (the fonts and these counts in chat) was removed on 2026-12-13 (M1-055); Names.stats() and
-- Skin.fontStatus() still say the same to the tests.

return Names
