-- Kobold's Candle: the Compendium's PvP pages, their facts and their page models (ticket M1-048, notes/wiki-pvp.md).
-- LOGIC ONLY: no game call, no frame. WikiPvp.lua registers the page kinds and reads the character's own numbers from
-- the game (its env); this file gathers the database's facts (in slices) and words the pages. The layout is the HTML
-- prototype's (docs/work/kobolds-compendium/prototype/sections/pvp.js; tools/shots/pvp_0.png, pvp_rw.png, pvp_1.png,
-- pvp_2.png), frozen by the owner: the same blocks in the same order with the same words.
--
--   PD.list() -> { b, ... , others = { { id, name, arena } }, withPart }   the battlegrounds known to be in WoW Forever:
--        a row of the game's battleground table (the Compendium part's C.battleground) whose name is a shipped zone not
--        left out; without the part, the zones of kind "battleground". b = { id, bgId, name, desc, key, map, inst,
--        minLevel, maxLevel, minPlayers, maxPlayers, maxGroup, entrance, continent, brackets, mark }
--   PD.find(id) -> b | nil       by the table's id (2), a zone key ("m1460"), a ui map (1460) or an instance map (489)
--   PD.gather(b) -> st           the battleground's quests, factions and people, filled by PD.gatherStep(st) in slices
--   PD.here(b) -> st             who stands inside the battleground's own map, PD.hereStep(st) in slices; PD.people(st, here)
--                                merges them with the quest givers (the People block), PD.vendors(st, side, here) the sellers
--   PD.battlemasters() -> st     the creatures marked battlemaster (the part's kind table), PD.bmStep(st)
--   PD.goods(sts) -> st          every item a battleground faction's standing opens (the Items part, scanned in
--                                slices: PD.goodsStep(st)); needs the factions of every battleground gathered
--   PD.hub(L, ctx) / PD.page(b, ctx) -> page model    ctx = { me, sts, bm, goods, sells, picks, tab }
--   PD.me(raw) -> me             the character's numbers in one shape (WikiPvp.read gives raw; nil values: not known)
--   PD.reset()                   drop every cache (tests; leaving the section a while)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local PD = NS.WikiPvpData or {}
NS.WikiPvpData = PD

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local floor, max, min = math.floor, math.max, math.min
local concat, sort, find = table.concat, table.sort, string.find

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}
local DOT = " \194\183 "
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
-- a guarded call: its first answer, or nil when it is missing or raised an error
local function try(fn, ...)
  if not isFn(fn) then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  return nil
end
local function hidden(kind, id) local Wk = W() return isTable(Wk) and isFn(Wk.hidden) and Wk.hidden(kind, id) or false end
local function num(n) return W().num(n) end
local function nd() return W().noData() end

PD.NONE = "none known"
-- names: the quests a slice adds to Model's same-name index (Model.warmNames) before the first taggedName (fix round
-- M1-048: the whole index at once was ~80 ms and ~34 MB in one slice); npcs / creatures: the raw records a slice of
-- the "who stands on the map" scan looks at (a plain find each; only a hit is decoded)
PD.SLICE = { quests = 30, items = 1500, kinds = 400, sellers = 120, names = 250, npcs = 1500, creatures = 1500, on = 40 }
-- here: at most this many creatures standing inside one battleground are kept (Alterac Valley has about 180 in all)
PD.LIMIT = { goods = 20, quests = 25, rewards = 50, here = 400 }
-- Alliance Forces and Horde Forces: a battleground's factions are their children (the prototype's rule)
PD.FORCES = { [891] = "A", [892] = "H" }
-- the four marks (the game's item ids; the name is checked against the Items part before one is used)
PD.MARKS = { ["Warsong Gulch"] = 20558, ["Arathi Basin"] = 20559, ["Alterac Valley"] = 20560,
  ["Darkspear Islands"] = 274895 }
PD.SHORT = { ["Warsong Gulch"] = "WSG", ["Arathi Basin"] = "AB", ["Alterac Valley"] = "AV", ["Darkspear Islands"] = "DSI" }
PD.CONTINENT = { [0] = "Eastern Kingdoms", [1] = "Kalimdor", [1414] = "Kalimdor", [1415] = "Eastern Kingdoms" }
PD.STANDING = { [0] = "Hated", [1] = "Hostile", [2] = "Unfriendly", [3] = "Neutral", [4] = "Friendly", [5] = "Honored",
  [6] = "Revered", [7] = "Exalted" }
-- a reputation value -> its standing: { from, to, standing }
PD.REP_STEPS = { { -42000, -6000, 0 }, { -6000, -3000, 1 }, { -3000, 0, 2 }, { 0, 3000, 3 }, { 3000, 9000, 4 },
  { 9000, 21000, 5 }, { 21000, 42000, 6 }, { 42000, 43000, 7 } }
-- the PvP rank titles in the game's title table: mask ids 8 to 35 (Private .. High Warlord, Knight-Captain)
PD.TITLE_MASK = { 8, 35 }
PD.SIDE_WORD = { H = "Horde", A = "Alliance", AH = "both" }

---------------------------------------------------------------------------------------------------------------
-- The battlegrounds
---------------------------------------------------------------------------------------------------------------

local listKept
local function zoneByName()
  local K = KDB()
  local by = {}
  local keys = K and try(K.zones) or nil
  for _, key in ipairs(isTable(keys) and keys or EMPTY) do
    local z = try(K.zone, key)
    if isTable(z) and type(z.name) == "string" then
      local o = by[z.name]
      if not o or (o.kind ~= "battleground" and z.kind == "battleground") then by[z.name] = z end
    end
  end
  return by
end

local function markOf(name)
  local id = PD.MARKS[name]
  local K = KDB()
  if not id or not K then return nil end
  local it = try(K.item, id)
  if isTable(it) and it.name == name .. " Mark of Honor" and not hidden("item", id) then return id end
  return nil
end

local function continentOfMap(map)
  local K = KDB()
  if not (K and tonumber(map)) then return nil end
  local inst = try(K.mapLand, tonumber(map))
  return PD.CONTINENT[tonumber(inst) or -1]
end

local function entry(id, g, z, C)
  local K = KDB()
  g = g or EMPTY
  local inst = K and try(K.mapLand, z.map) or nil
  local br = {}
  if C and isFn(C.brackets) and tonumber(inst) then
    for _, r in ipairs(try(C.brackets, inst) or EMPTY) do br[#br + 1] = r end
    sort(br, function(a, b) return (a.min_level or 0) < (b.min_level or 0) end)
  end
  local e = isTable(z.entrance) and z.entrance or nil
  return { id = id or z.key, bgId = id, name = g.name or z.name, desc = g.description, key = z.key, map = z.map,
    inst = tonumber(inst), minLevel = g.min_level, maxLevel = g.max_level, minPlayers = g.min_players,
    maxPlayers = g.max_players, maxGroup = g.max_group_size, entrance = e,
    continent = e and continentOfMap(e.map) or nil, brackets = br, mark = markOf(g.name or z.name),
    zoneKind = z.kind }
end

-- What the kept lists were read from: the Compendium part, else Kobold DB's core (WikiClassData's fresh(): a part
-- that loads later, on demand, or a reload is another table). The list made before the part arrived named the
-- battlegrounds by zone key only, so Darkspear Islands (a zone of kind "zone") was no battleground and its search
-- result opened the place page (bug of the wiring round, 2026-12-13): a change drops every kept list.
-- (NS.WikiData.stale / dataOf: the one check of every kept list, fix round of the wiring review)
local kept = {}
local function fresh()
  local WD = NS.WikiData
  if WD.stale(kept) then
    if kept.of ~= nil then PD.reset() end
    kept = { of = WD.dataOf() }
  end
end
PD.fresh = fresh

function PD.list()
  fresh()
  if listKept then return listKept end
  local C = part("Compendium")
  local by = zoneByName()
  local out, others = {}, {}
  if C and isFn(C.battlegroundIds) then
    for _, id in ipairs(try(C.battlegroundIds) or EMPTY) do
      local g = try(C.battleground, id)
      if isTable(g) and not hidden("battleground", id) then
        local z = g.name and by[g.name]
        if z and g.instance_type == 3 and not hidden("place", z.key) then out[#out + 1] = entry(id, g, z, C)
        else others[#others + 1] = { id = id, name = g.name or ("battleground " .. id), arena = g.instance_type == 4 } end
      end
    end
  else
    for _, z in pairs(by) do
      if z.kind == "battleground" and not hidden("place", z.key) then out[#out + 1] = entry(nil, nil, z, nil) end
    end
  end
  sort(out, function(a, b) return a.name < b.name end)
  out.others, out.withPart = others, C ~= nil
  listKept = out
  return out
end

function PD.find(id)
  local L = PD.list()
  local n = tonumber(id)
  local key = type(id) == "string" and id or nil
  for _, b in ipairs(L) do if n and b.bgId == n then return b end end
  for _, b in ipairs(L) do
    if (key and b.key == key) or (n and (b.map == n or b.inst == n)) then return b end
  end
  return nil
end
-- a row of the game's table that is not in the list (another battleground, an arena, junk): its record or nil
function PD.other(id)
  for _, o in ipairs(PD.list().others) do if o.id == tonumber(id) then return o end end
  return nil
end

-- the words of the battleground table
function PD.levels(b) return b and W().levels(b.minLevel, b.maxLevel) or nil end
function PD.team(b)
  local mx = b and tonumber(b.maxPlayers)
  if not mx or mx <= 0 then return nil end
  local mn = tonumber(b.minPlayers)
  return ((mn and mn ~= mx) and (mn .. " to ") or "") .. mx .. " a side"
end
function PD.group(b)
  local g = b and tonumber(b.maxGroup)
  return (g and g > 0) and ("up to " .. g) or nil
end
function PD.brackets(b)
  if not b or not b.brackets or #b.brackets == 0 then return nil end
  local out = {}
  for i, r in ipairs(b.brackets) do out[i] = W().levels(r.min_level, r.max_level) end
  return concat(out, ", ")
end
-- the way in: the zone of the entrance and its coordinates -> text, its ui map
function PD.wayIn(b)
  local e = b and b.entrance
  if not e or not tonumber(e.map) then return nil end
  local K = KDB()
  local z = K and try(K.zone, "m" .. tostring(e.map)) or nil
  local name = isTable(z) and z.name or ("map " .. tostring(e.map))
  if hidden("place", "m" .. tostring(e.map)) then return nil end
  local at = (tonumber(e.x) and tonumber(e.y)) and (" (" .. floor(e.x + 0.5) .. ", " .. floor(e.y + 0.5) .. ")") or ""
  return name .. at, tonumber(e.map)
end

---------------------------------------------------------------------------------------------------------------
-- One battleground's quests, factions and people (in slices)
---------------------------------------------------------------------------------------------------------------

local gathered = {}

local function env()
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return nil
end

local function questOf(id)
  local D = NS.DB
  if isTable(D) and isFn(D.quest) then return try(D.quest, id) end
  local Q = part("Quests")
  return Q and try(Q.quest, id) or nil
end
local function npcOf(id)
  local D = NS.DB
  local r = isTable(D) and isFn(D.npc) and try(D.npc, id) or nil
  if isTable(r) then return r, nil end
  local C = part("Compendium")
  local c = C and try(C.creature, id) or nil
  return nil, isTable(c) and c or nil
end
local function zoneName(map)
  local K = KDB()
  local z = K and tonumber(map) and try(K.zone, "m" .. tostring(map)) or nil
  return isTable(z) and z.name or nil
end
local function taggedName(id, name)
  local M = NS.Model
  if isTable(M) and isFn(M.taggedName) then
    local n = try(M.taggedName, id, env())
    if type(n) == "string" and n ~= ("quest " .. tostring(id)) then return n end
  end
  return name
end
-- where a creature stands: up to two zone names, its spawn maps in map order (the prototype's slice(0, 2)), left-out
-- places skipped -> "Orgrimmar, Durotar" | nil
local function zonesOf(r, c)
  local zones = {}
  if r and isTable(r.spawns) then
    local maps = {}
    for map in pairs(r.spawns) do if tonumber(map) then maps[#maps + 1] = tonumber(map) end end
    sort(maps)
    for _, map in ipairs(maps) do
      local zn = zoneName(map)
      if zn and not hidden("place", "m" .. tostring(map)) then zones[#zones + 1] = zn end
      if #zones >= 2 then break end
    end
  elseif c and tonumber(c.map) and not hidden("place", "m" .. tostring(c.map)) then
    zones[1] = zoneName(c.map)
  end
  return #zones > 0 and concat(zones, ", ") or nil
end

function PD.gather(b)
  if not b then return nil end
  local st = gathered[b.id]
  if st then return st end
  st = { b = b, pos = 1, quests = {}, facN = {}, gives = {}, ends = {}, ready = false }
  gathered[b.id] = st
  return st
end

local function addNpc(t, list)
  for _, id in ipairs(isTable(list) and list or EMPTY) do
    if tonumber(id) then t[id] = (t[id] or 0) + 1 end
  end
end

-- who gives or ends a battleground's quests (a giver who sells is marked); who stands inside its map is PD.here's,
-- merged by PD.people. The prototype's factions' supply officers: the faction record ships no vendors.
local function peopleOf(st)
  local C = part("Compendium")
  local ids, seen = {}, {}
  for id in pairs(st.gives) do if not seen[id] then seen[id] = true ids[#ids + 1] = id end end
  for id in pairs(st.ends) do if not seen[id] then seen[id] = true ids[#ids + 1] = id end end
  local rows = {}
  for _, id in ipairs(ids) do
    if not hidden("creature", id) then
      local r, c = npcOf(id)
      local name = (r and r.name) or (c and c.name)
      local sells = false
      if C and isFn(C.sellsBy) then
        local s = try(C.sellsBy, id)
        sells = isTable(s) and #s > 0 or false
      end
      rows[#rows + 1] = { npc = id, name = name, title = r and r.title or nil, side = r and r.side or nil,
        known = name ~= nil, gives = st.gives[id] or 0, ends = st.ends[id] or 0, sells = sells,
        zones = zonesOf(r, c) }
    end
  end
  sort(rows, function(x, y)
    if x.sells ~= y.sells then return x.sells end
    if x.gives ~= y.gives then return x.gives > y.gives end
    local a, c = x.name or "~", y.name or "~"
    if a ~= c then return a < c end
    return x.npc < y.npc
  end)
  return rows
end

local function factionsOf(st)
  local C = part("Compendium")
  local K = KDB()
  local hits, top = {}, 0
  for fid, n in pairs(st.facN) do
    local rec = C and try(C.faction, fid) or nil
    local ok = true
    if C then ok = isTable(rec) and PD.FORCES[rec.parent] ~= nil end
    if ok and not hidden("faction", fid) then
      local name = (isTable(rec) and rec.name) or (K and try(K.faction, fid)) or ("faction " .. fid)
      hits[#hits + 1] = { id = fid, name = name, side = isTable(rec) and (rec.side or PD.FORCES[rec.parent]) or nil, n = n }
      if n > top then top = n end
    end
  end
  local out = {}
  for _, h in ipairs(hits) do if h.n * 2 >= top then out[#out + 1] = h end end
  sort(out, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
  return out
end

-- one slice -> busy
function PD.gatherStep(st)
  if not st or st.ready then return false end
  if not st.ids then
    local D = NS.DB
    local ids, seen = {}, {}
    for _, side in ipairs({ "A", "H" }) do
      local z = isTable(D) and isFn(D.zone) and try(D.zone, st.b.key, side) or nil
      if not isTable(z) then
        local Q = part("Quests")
        z = Q and try(Q.zone, st.b.key) or nil
      end
      for _, q in ipairs(isTable(z) and isTable(z.quests) and z.quests or EMPTY) do
        if tonumber(q) and not seen[q] then seen[q] = true ids[#ids + 1] = q end
      end
    end
    sort(ids)
    st.ids = ids
    return true
  end
  -- Model's same-name index (taggedName needs it whole) is built a slice at a time first (fix round M1-048); nothing
  -- to do when Game.lua's warming after login already finished it
  if not st.warm then
    local M = NS.Model
    local e = env()
    local whole = true
    if isTable(M) and isFn(M.warmNames) then whole = try(M.warmNames, e and e.side or nil, PD.SLICE.names) end
    st.warmSlices = (st.warmSlices or 0) + 1
    -- false: more to add (an error or a missing Model ends the warming: taggedName then builds the rest itself)
    if whole == false and st.warmSlices < 200 then return true end
    st.warm = true
  end
  local ids = st.ids
  local stop = min(#ids, st.pos + PD.SLICE.quests - 1)
  for i = st.pos, stop do
    local id = ids[i]
    if not hidden("quest", id) then
      local q = questOf(id)
      if isTable(q) then
        local starts = isTable(q.starts) and q.starts.npc or nil
        local ends = isTable(q.ends) and q.ends.npc or nil
        st.quests[#st.quests + 1] = { quest = id, name = taggedName(id, q.name) or ("quest " .. id), level = q.level,
          minLevel = q.minLevel, side = q.side, giver = isTable(starts) and starts[1] or nil, new = q.new and true or nil }
        addNpc(st.gives, starts)
        addNpc(st.ends, ends)
        for _, r in ipairs(isTable(q.repReward) and q.repReward or EMPTY) do
          local fid = isTable(r) and tonumber(r[1])
          if fid then st.facN[fid] = (st.facN[fid] or 0) + 1 end
        end
      end
    end
  end
  st.pos = stop + 1
  if st.pos <= #ids then return true end
  sort(st.quests, function(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.quest < b.quest
  end)
  st.factions = factionsOf(st)
  st.people = peopleOf(st)
  st.ids, st.ready = nil, true
  return false
end

---------------------------------------------------------------------------------------------------------------
-- Who stands inside a battleground's own map (fix round M1-048; Alterac Valley: about 180 creatures, 13 sellers,
-- among them Grunnda Wolfheart <Frostwolf Supply Officer>). The Compendium part's creaturesOn(map) is that index
-- (fifth round: whole); without it the raw records are read in slices with a resumable next() (no list of every key is made): the Quests part's creatures
-- (their spawns keyed by ui map: a plain find of "{1459:" or ",1459:"), then the Compendium part's (one map each:
-- ",1459,"). Only a hit is decoded, and kept only when the decoded record really stands on the map. The prototype's
-- rule: kept when it sells, trains or gives / ends quests (roles & 7). At most PD.LIMIT.here; freed with PD.free.
---------------------------------------------------------------------------------------------------------------

local hereKept = {}
function PD.here(b)
  if not (b and tonumber(b.map)) then return nil end
  local st = hereKept[b.id]
  if st then return st end
  st = { b = b, map = tonumber(b.map), phase = 1, rows = {}, seen = {}, scanned = 0, ready = false }
  -- the part's creaturesOn(map) when it answers a non-empty list: those ids alone (phase 0, PD.SLICE.on a slice).
  -- Since the part's fifth round (2026121308) the reader holds the name-only creatures' places too (Gaelden
  -- Hammersmith 13216, whom the fourth round's lacked), and on all four battlegrounds it gives exactly the scan's
  -- rows (Alterac Valley 71 = 71, the others 0 = 0; measured 2026-12-13), so the scan merge of the wiring review's
  -- fix round is dropped: PD.here reads about 190 ids instead of every one of ~10,250 records. An empty list, nil (a
  -- map the reader does not know), a missing or failing call: the scan of the raw records below, as before
  local C = part("Compendium")
  if C and isFn(C.creaturesOn) then
    local on = try(C.creaturesOn, st.map)
    if isTable(on) and #on > 0 then st.phase, st.on, st.pos, st.how = 0, on, 1, "creaturesOn" end
  end
  st.how = st.how or "scan"
  hereKept[b.id] = st
  return st
end

local function bitSet(flags, bitv) flags = tonumber(flags) return flags ~= nil and floor(flags / bitv) % 2 == 1 end
-- the creature's roles (the prototype's bits: sells, trains, quests) -> sells, trains, quests | nil when none
local function rolesOf(id, r)
  local C = part("Compendium")
  local sells, trains, quests = false, false, false
  if C and isFn(C.sellsBy) then
    local s = try(C.sellsBy, id)
    sells = isTable(s) and #s > 0 or false
  end
  if r then trains, quests = bitSet(r.flags, 16), bitSet(r.flags, 2) end
  if not quests and C and isFn(C.questsOf) then
    for _, q in ipairs(try(C.questsOf, "npc", id) or EMPTY) do
      if isTable(q) and (q.role == "starts" or q.role == "ends") and not hidden("quest", q.quest) then quests = true break end
    end
  end
  return sells, trains, quests
end

local function hereAdd(st, id, r, c)
  if st.seen[id] or #st.rows >= PD.LIMIT.here or hidden("creature", id) then return end
  st.seen[id] = true
  local sells, trains, quests = rolesOf(id, r)
  if not (sells or trains or quests) then return end
  local name = (r and r.name) or (c and c.name)
  local side = r and r.side or nil
  if not r then
    local C = part("Compendium")
    local k = C and isFn(C.kind) and try(C.kind, id) or nil
    side = isTable(k) and k.side or nil
  end
  st.rows[#st.rows + 1] = { npc = id, name = name, title = r and r.title or nil, side = side, known = name ~= nil,
    sells = sells, trains = trains, quests = quests, here = true, zones = zonesOf(r, c) }
end

-- one slice -> busy
function PD.hereStep(st)
  if not st or st.ready then return false end
  local K = KDB()
  local raw = K and isTable(K.raw) and K.raw or EMPTY
  local map = st.map
  if st.phase == 0 then
    local on = st.on
    local stop = min(#on, st.pos + PD.SLICE.on - 1)
    for i = st.pos, stop do
      local id = tonumber(on[i])
      st.scanned = st.scanned + 1
      if id and not st.seen[id] then
        local r, c = npcOf(id)            -- the Quests part's record, else the Compendium part's name-only one
        if r or c then hereAdd(st, id, r, c) end
      end
    end
    st.pos = stop + 1
    if st.pos <= #on then return true end
    -- the reader's list read: done (fifth round: it is whole; no scan after it)
    st.ready, st.on, st.key, st.seen = true, nil, nil, nil
    return false
  end
  if st.phase == 1 then
    local t = isTable(raw.quests) and raw.quests.npcs or nil
    if not isTable(t) then st.phase, st.key = 2, nil return true end
    local p1, p2 = "{" .. map .. ":", "," .. map .. ":"
    local k = st.key
    for _ = 1, PD.SLICE.npcs do
      local s
      k, s = next(t, k)
      if k == nil then break end
      st.scanned = st.scanned + 1
      if type(s) == "string" and (find(s, p1, 1, true) or find(s, p2, 1, true)) then
        local r = npcOf(k)
        if isTable(r) and isTable(r.spawns) and r.spawns[map] then hereAdd(st, k, r, nil) end
      end
    end
    st.key = k
    if k == nil then st.phase = 2 end
    return true
  end
  if st.phase == 2 then
    local t = isTable(raw.compendium) and raw.compendium.creature or nil
    local C = part("Compendium")
    local k = st.key
    if isTable(t) and C and isFn(C.creature) then
      local p = "," .. map .. ","
      for _ = 1, PD.SLICE.creatures do
        local s
        k, s = next(t, k)
        if k == nil then break end
        st.scanned = st.scanned + 1
        if type(s) == "string" and find(s, p, 1, true) and not st.seen[k] then
          local c = try(C.creature, k)
          if isTable(c) and tonumber(c.map) == map then hereAdd(st, k, nil, c) end
        end
      end
    else
      k = nil
    end
    st.key = k
    if k ~= nil then return true end
  end
  st.ready, st.key, st.seen = true, nil, nil
  return false
end

-- the people of a battleground's page: who gives or ends its quests (the gather) and who stands inside its map (PD.here),
-- one row a creature, in the prototype's order (sellers first, then by quests given, then by name)
-- a seller's title naming one of the factions: "Frostwolf Supply Officer", "Warsong Supply Officer" (the prototype's
-- rule, export_db.py: the client's item table gives Warsong Gulch and Alterac Valley goods no standing)
local function titleNames(title, facs)
  if type(title) ~= "string" then return false end
  local head
  for _, w in ipairs({ "Supply Officer", "Quartermaster" }) do
    if title:sub(-#w) == w then head = title:sub(1, #title - #w):gsub("^%s+", ""):gsub("%s+$", "") break end
  end
  if not head or head == "" or head == "Alliance Cloth" or head == "Horde Cloth" then return false end
  for _, name in pairs(facs) do
    local fw = tostring(name):gsub("The ", "")
    if fw == head or fw:match("^(%S+)") == head or fw:sub(1, #head + 1) == head .. " " then return true end
  end
  return false
end

-- is this seller one of the factions' (the prototype's "sells" weight: its title names one, or it sells goods that
-- need standing with one: the Items part's rep_faction, field 24)? Kept on the gathered row: asked once a visit, a
-- few dozen goods for each of a few sellers.
local function supplyOf(row, facs)
  if row.supply ~= nil then return row.supply end
  row.supply = false
  if row.sells and titleNames(row.title, facs) then row.supply = true return true end
  local K, C = KDB(), part("Compendium")
  local raw = K and isTable(K.raw) and isTable(K.raw.items) and K.raw.items.item or nil
  if not (row.sells and facs and isTable(raw) and isFn(K.decode) and C and isFn(C.sellsBy)) then return false end
  for _, s in ipairs(try(C.sellsBy, row.npc) or EMPTY) do
    local str = isTable(s) and raw[s.item]
    local v = type(str) == "string" and try(K.decode, str) or nil
    if isTable(v) and facs[tonumber(v[24]) or -1] then row.supply = true break end
  end
  return row.supply
end

function PD.people(st, hst)
  local facs = {}
  for _, f in ipairs(st and st.ready and st.factions or EMPTY) do facs[f.id] = f.name or true end
  local out, by = {}, {}
  for _, p in ipairs(st and st.ready and st.people or EMPTY) do
    supplyOf(p, facs)
    local r = {}
    for k, v in pairs(p) do r[k] = v end
    out[#out + 1] = r
    by[p.npc] = r
  end
  for _, h in ipairs(hst and hst.rows or EMPTY) do
    supplyOf(h, facs)
    local r = by[h.npc]
    if r then
      r.here, r.sells, r.trains, r.quests, r.supply = true, r.sells or h.sells, h.trains, h.quests, r.supply or h.supply
    else
      r = {}
      for k, v in pairs(h) do r[k] = v end
      r.gives, r.ends = 0, 0
      out[#out + 1] = r
    end
  end
  -- the prototype's order: who sells the factions' goods first, then by quests given, then by name
  sort(out, function(x, y)
    if x.supply ~= y.supply then return x.supply end
    if x.gives ~= y.gives then return x.gives > y.gives end
    local a, c = x.name or "~", y.name or "~"
    if a ~= c then return a < c end
    return x.npc < y.npc
  end)
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The battlemasters (the part's kind table, field 7)
---------------------------------------------------------------------------------------------------------------

local bmKept
function PD.battlemasters()
  fresh()
  if not bmKept then bmKept = { ready = false, pos = 1, rows = {} } end
  return bmKept
end
function PD.bmStep(st)
  if not st or st.ready then return false end
  local K = KDB()
  local C = part("Compendium")
  local raw = K and isTable(K.raw) and isTable(K.raw.compendium) and K.raw.compendium.kind or nil
  if not (C and isTable(raw) and isFn(K.decode)) then st.ready, st.missing = true, true return false end
  if not st.keys then
    local keys = {}
    for id in pairs(raw) do keys[#keys + 1] = id end
    st.keys = keys
    return true
  end
  local keys = st.keys
  local stop = min(#keys, st.pos + PD.SLICE.kinds - 1)
  for i = st.pos, stop do
    local id = keys[i]
    local s = raw[id]
    -- the battlemaster flag is the 7th field; a cheap look first: most records have no 1 there
    if type(s) == "string" and find(s, "1", 1, true) then
      local v = try(K.decode, s)
      if isTable(v) and v[7] == 1 and not hidden("creature", id) then
        local r, c = npcOf(id)
        local name = (r and r.name) or (c and c.name)
        -- review M1-048: was the first map pairs() gave (any of its spawns, a different one run to run)
        st.rows[#st.rows + 1] = { npc = id, name = name or ("creature " .. id), known = name ~= nil, zone = zonesOf(r, c) }
      end
    end
  end
  st.pos = stop + 1
  if st.pos <= #keys then return true end
  sort(st.rows, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.npc < b.npc end)
  st.keys, st.ready = nil, true
  return false
end

---------------------------------------------------------------------------------------------------------------
-- The goods a battleground faction's standing opens (the Items part's rep_faction, field 24): scanned in slices
---------------------------------------------------------------------------------------------------------------

local goodsKept
-- facs: { [factionId] = { faction row } } of every battleground
function PD.goods(facs)
  fresh()
  if goodsKept then return goodsKept end
  goodsKept = { ready = false, pos = 1, found = {}, facs = facs or {}, rows = {} }
  return goodsKept
end
function PD.goodsStep(st)
  if not st or st.ready then return false end
  local K = KDB()
  local raw = K and isTable(K.raw) and isTable(K.raw.items) and K.raw.items.item or nil
  if not (isTable(raw) and isFn(K.decode)) then st.ready, st.missing = true, true return false end
  if not st.keys then
    local keys, pats = {}, {}
    for id in pairs(raw) do keys[#keys + 1] = id end
    for fid in pairs(st.facs) do pats[#pats + 1] = "," .. fid .. "," end
    st.keys, st.pats = keys, pats
    return true
  end
  if not st.selling then
    local keys, pats = st.keys, st.pats
    local stop = min(#keys, st.pos + PD.SLICE.items - 1)
    for i = st.pos, stop do
      local id = keys[i]
      local s = raw[id]
      if type(s) == "string" then
        for _, p in ipairs(pats) do
          if find(s, p, 1, true) then
            local v = try(K.decode, s)
            local fid = isTable(v) and tonumber(v[24])
            if fid and st.facs[fid] and not hidden("item", id) then
              st.found[#st.found + 1] = { item = id, name = v[1], quality = v[3], reqLevel = v[8], standing = v[25],
                faction = fid }
            end
            break
          end
        end
      end
    end
    st.pos = stop + 1
    if st.pos <= #keys then return true end
    st.keys, st.selling, st.pos = nil, true, 1
    return true
  end
  -- who sells each (the Crafts part's sellers): "a vendor", else not known
  local stop = min(#st.found, st.pos + PD.SLICE.sellers - 1)
  for i = st.pos, stop do
    local r = st.found[i]
    local s = isFn(K.sellers) and try(K.sellers, r.item) or nil
    r.sold = isTable(s) and #s > 0 or false
  end
  st.pos = stop + 1
  if st.pos <= #st.found then return true end
  local rows = st.found
  sort(rows, function(a, b)
    if a.faction ~= b.faction then
      local fa, fb = st.facs[a.faction], st.facs[b.faction]
      return (fa and fa.name or "") < (fb and fb.name or "")
    end
    if (a.standing or 0) ~= (b.standing or 0) then return (a.standing or 0) < (b.standing or 0) end
    if a.name ~= b.name then return tostring(a.name) < tostring(b.name) end
    if (a.reqLevel or 0) ~= (b.reqLevel or 0) then return (a.reqLevel or 0) > (b.reqLevel or 0) end
    return a.item < b.item
  end)
  st.rows, st.found, st.ready = rows, nil, true
  return false
end

-- the PvP rank titles (names only, the table's own order)
function PD.titles()
  local C = part("Compendium")
  if not (C and isFn(C.titleIds)) then return nil end
  local out = {}
  for _, id in ipairs(try(C.titleIds) or EMPTY) do
    local t = try(C.title, id)
    local m = isTable(t) and tonumber(t.mask_id)
    if m and m >= PD.TITLE_MASK[1] and m <= PD.TITLE_MASK[2] and not hidden("title", id) and type(t.name) == "string" then
      out[#out + 1] = { id = id, mask = m, name = (t.name:gsub("%%s", ""):gsub("^%s+", ""):gsub("%s+$", "")) }
    end
  end
  sort(out, function(a, b) return a.id < b.id end)
  return out
end

function PD.reset()
  listKept, bmKept, goodsKept = nil, nil, nil
  gathered, hereKept = {}, {}
end
-- the gathered lists only (left a while after leaving the section); the battleground list is small and stays
function PD.free() bmKept, goodsKept, gathered, hereKept = nil, nil, {}, {} end

---------------------------------------------------------------------------------------------------------------
-- The character's own numbers (WikiPvp.read gives them from the game; each nil when the game did not answer)
---------------------------------------------------------------------------------------------------------------

local function n0(v) v = tonumber(v) return v end
function PD.me(raw)
  raw = isTable(raw) and raw or {}
  local me = { side = (raw.side == "H" or raw.side == "A") and raw.side or nil, rank = n0(raw.rank),
    title = type(raw.title) == "string" and raw.title ~= "" and raw.title or nil, progress = n0(raw.progress),
    hk = n0(raw.hk), hkWeek = n0(raw.hkWeek), dk = n0(raw.dk), deaths = n0(raw.deaths),
    honorWeek = n0(raw.honorWeek), standing = n0(raw.standing), rankPoints = n0(raw.rankPoints),
    marks = isTable(raw.marks) and raw.marks or {}, rep = isFn(raw.rep) and raw.rep or nil }
  return me
end
-- a reputation value -> "Neutral, 60 of 3,000"
function PD.repText(v)
  v = tonumber(v)
  if not v then return nil end
  for _, s in ipairs(PD.REP_STEPS) do
    if v >= s[1] and v < s[2] then
      return PD.STANDING[s[3]] .. ", " .. num(v - s[1]) .. " of " .. num(s[2] - s[1])
    end
  end
  return nil
end
local function repOf(me, fid)
  if not (me and me.rep and fid) then return nil end
  return PD.repText(try(me.rep, fid))
end
local function marksHeld(me, b)
  if not (b and b.mark) then return nil end
  local v = me and me.marks[b.mark]
  return tonumber(v) and num(v) or nil
end
local function myFaction(facs, side)
  for _, f in ipairs(facs or EMPTY) do if f.side == side then return f end end
  return nil
end

-- the band of the hub: the character's rank, kills and honour (fact lines)
function PD.band(me, L)
  me = me or PD.me()
  local side = PD.SIDE_WORD[me.side]
  local rank, title, prog
  if me.rank then
    rank = me.rank > 0 and (me.rank .. (side and (DOT .. side) or "")) or "none"
    title = me.rank > 0 and me.title or (me.rank == 0 and "none" or nil)
    if me.rank > 0 and me.rank < 14 and me.progress then
      prog = floor(me.progress * 100 + 0.5) .. "% to rank " .. (me.rank + 1)
    elseif me.rank >= 14 then prog = "the highest rank" end
  end
  local hk = me.hk and (num(me.hk) .. (me.hkWeek and (DOT .. num(me.hkWeek) .. " this week") or "")) or nil
  local kd = (me.hk and me.deaths and me.deaths > 0) and string.format("%.1f", me.hk / me.deaths) or nil
  local honor = me.honorWeek and (num(me.honorWeek) .. (me.standing and (DOT .. "standing " .. num(me.standing)) or "")) or nil
  local mk = {}
  local anyMark = false
  for _, b in ipairs(L or EMPTY) do
    if b.mark then
      local v = me.marks[b.mark]
      if tonumber(v) then
        anyMark = true
        mk[#mk + 1] = (PD.SHORT[b.name] or b.name) .. " " .. num(v)
      end
    end
  end
  return {
    { { "Rank", rank }, { "Title", title }, { "Progress", prog } },
    { { "Honorable kills", hk }, { "Deaths", me.deaths and num(me.deaths) or nil }, { "Kills a death", kd },
      { "Honor this week", honor } },
    { { "Rank points", me.rankPoints and num(me.rankPoints) or nil }, { "Dishonorable kills", me.dk and num(me.dk) or nil },
      { "Marks of honor", anyMark and concat(mk, ", ") or nil } },
  }
end

---------------------------------------------------------------------------------------------------------------
-- Columns (module constants: a repaint makes no new table)
---------------------------------------------------------------------------------------------------------------

local function itemIcon(r) return { item = r.item } end
local function bgLink(r) return { kind = "battleground", id = r.b and r.b.id or r.id } end
PD.bgLink = bgLink
local function textOr(v) return v or nd() end

PD.MARK_COLUMNS = {
  { key = "name", title = "Mark", kind = "link", min = 170, flex = 1, quality = true, withIcon = itemIcon,
    value = function(r) return r.name end },
  { key = "bg", title = "Battleground", min = 120, flex = 0.7, value = function(r) return r.b.name end },
  { key = "held", title = "Held", width = 70, align = "RIGHT", value = function(r) return r.held end,
    text = function(r) return r.held or nd() end },
}
PD.BM_COLUMNS = {
  { key = "name", title = "Battlemaster", kind = "link", min = 160, flex = 1, value = function(r) return r.name end },
  { key = "zone", title = "Stands in", min = 120, flex = 0.8, value = function(r) return r.zone end,
    text = function(r) return textOr(r.zone) end },
}
-- an item's name with its carry limit after it, the prototype's lim() ("Talisman of Battle  Unique-Equipped: ...
-- (1)"; the part's limitOf through WikiData, fourth round); the name alone without it. One string in one cell.
function PD.withLimit(id, name)
  local WDx = NS.WikiData
  local l = id and isTable(WDx) and isFn(WDx.itemLimit) and WDx.itemLimit(id) or nil
  return l and (name .. "  " .. l.text) or name
end
PD.REWARD_COLUMNS = {
  { key = "name", title = "Reward", kind = "link", min = 170, flex = 1, quality = true, withIcon = itemIcon,
    value = function(r) return r.name or ("item " .. r.item) end,
    text = function(r) return PD.withLimit(r.item, r.name or ("item " .. r.item)) end },
  { key = "standing", title = "Needs", min = 70, flex = 0.4, value = function(r) return r.standing end,
    text = function(r) return PD.STANDING[r.standing] or nd() end },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT", value = function(r) return r.reqLevel end,
    text = function(r) return (tonumber(r.reqLevel) or 0) > 0 and tostring(r.reqLevel) or nd() end },
  { key = "got", title = "Got from", min = 80, flex = 0.4, value = function(r) return r.sold and "a vendor" or nil end,
    text = function(r) return r.sold and "a vendor" or nd() end },
}
local function sideOfPerson(r)
  if not r.known then return nil end
  return PD.SIDE_WORD[r.side] or "hostile"
end
-- the prototype's words: sells, trains, gives / ends N quests, else "quests"
local function doesOf(r)
  local d = {}
  if r.sells then d[#d + 1] = "sells" end
  if r.trains then d[#d + 1] = "trains" end
  local gives, ends = r.gives or 0, r.ends or 0
  if gives > 0 then d[#d + 1] = "gives " .. gives .. " quest" .. (gives > 1 and "s" or "")
  elseif ends > 0 then d[#d + 1] = "ends " .. ends .. " quest" .. (ends > 1 and "s" or "") end
  if #d == 0 and r.quests then d[1] = "quests" end
  return #d > 0 and concat(d, ", ") or nil
end
PD.doesOf = doesOf
PD.PEOPLE_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 170, flex = 1,
    value = function(r) return (r.name or ("creature " .. r.npc)) .. (r.title and (" <" .. r.title .. ">") or "") end },
  { key = "side", title = "Side", width = 64, value = sideOfPerson, text = function(r) return sideOfPerson(r) or nd() end },
  { key = "does", title = "Does", min = 100, flex = 0.6, value = doesOf, text = function(r) return doesOf(r) or nd() end },
  { key = "zones", title = "Stands in", min = 100, flex = 0.7, drop = 1, value = function(r) return r.zones end,
    text = function(r) return textOr(r.zones) end },
}
local function itemReq(id)
  local K = KDB()
  local it = K and try(K.item, id) or nil
  return isTable(it) and tonumber(it.required_level) or nil
end
local function needOf(r)
  if r.faction and r.standing then return PD.STANDING[r.standing] or ("standing " .. tostring(r.standing)) end
  return "anyone"
end
PD.GOODS_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 160, flex = 1, quality = true, withIcon = itemIcon,
    value = function(r) return r.name or ("item " .. tostring(r.item)) end,
    text = function(r) return PD.withLimit(r.item, r.name or ("item " .. tostring(r.item))) end },
  { key = "need", title = "Needs", min = 64, flex = 0.4, value = needOf },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT", value = function(r) return itemReq(r.item) end,
    text = function(r) local l = itemReq(r.item) return (l and l > 0) and tostring(l) or "" end },
  { key = "price", title = "Price", kind = "money", width = 70, align = "RIGHT", value = function(r) return r.price end,
    text = function(r) return tonumber(r.price) and W().money(r.price) or nd() end },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false },
}
local function questSide(r) return PD.SIDE_WORD[r.side] or "both" end
local function giverName(r)
  if not r.giver then return nil end
  local q, c = npcOf(r.giver)
  return (q and q.name) or (c and c.name) or nil
end
PD.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1,
    value = function(r) return r.name end,
    text = function(r) return r.name .. (r.new and (" " .. W().faint("new in Forever")) or "") end },
  { key = "level", title = "Level", kind = "number", width = 64, align = "RIGHT", value = function(r) return r.level end,
    text = function(r) return W().levels(r.minLevel, r.level) or nd() end },
  { key = "side", title = "Side", width = 64, value = questSide },
  { key = "giver", title = "Given by", min = 110, flex = 0.7, drop = 1, value = giverName,
    text = function(r) return giverName(r) or nd() end },
}

---------------------------------------------------------------------------------------------------------------
-- The hub: the band, the battlegrounds, the rewards
---------------------------------------------------------------------------------------------------------------

local function factionText(facs)
  if not facs or #facs == 0 then return nil end
  local out = {}
  for i, f in ipairs(facs) do out[i] = f.name .. (PD.SIDE_WORD[f.side] and (" (" .. PD.SIDE_WORD[f.side] .. ")") or "") end
  return concat(out, ", ")
end
-- my side's faction first (the prototype's order)
local function mineFirst(facs, side)
  local out = {}
  for _, f in ipairs(facs or EMPTY) do if f.side == side then out[#out + 1] = f end end
  for _, f in ipairs(facs or EMPTY) do if f.side ~= side then out[#out + 1] = f end end
  return out
end
PD.mineFirst = mineFirst

-- one card's lines (PD.bgRows' row): the card's sub line (the prototype's "Battleground, Eastern Kingdoms": the
-- continent), then the prototype's card facts in its order. The name is the block's heading, a link to the page
-- (section titleLink), so it is not said again here.
function PD.cardFacts(r)
  local cont = r.continent
  local function v(x) return x or (r.loading and "..." or nil) end
  return {
    { { "Battleground", cont } },
    { { "Levels", r.levels } },
    { { "Players", r.players } },
    { { "Way in", r.way } },
    { { "Factions", v(r.factions) } },
    { { "Quests", r.quests and num(r.quests) or v(nil) } },
    { { "Standing", r.standing } },
    { { "Marks", r.marks and (r.marks .. " held") or nil } },
  }
end

function PD.bgRows(L, ctx)
  local rows = {}
  local me = ctx.me or PD.me()
  for i, b in ipairs(L) do
    local st = ctx.sts and ctx.sts[b.id]
    local ready = st and st.ready
    local facs = ready and mineFirst(st.factions, me.side) or nil
    local mine = ready and myFaction(st.factions, me.side) or nil
    rows[i] = { b = b, id = b.id, levels = PD.levels(b), players = PD.team(b), way = (PD.wayIn(b)),
      continent = b.continent or (ctx.continents and ctx.continents[b.id]) or nil,
      factions = ready and factionText(facs) or nil, quests = ready and #st.quests or nil, loading = not ready or nil,
      standing = mine and repOf(me, mine.id) or nil, marks = marksHeld(me, b) }
  end
  return rows
end

local function othersLine(L)
  if not L.others or #L.others == 0 then return nil end
  local out = {}
  for i, o in ipairs(L.others) do out[i] = o.name .. (o.arena and " (arena)" or "") end
  return concat(out, ", ")
end

function PD.bgsSections(L, ctx)
  local me = ctx.me or PD.me()
  local S = {}
  -- the prototype's cards (the owner liked these): one facts block a battleground, every card line kept (fix round
  -- M1-048: the table cut Way in and Factions off). The block's heading is the name and the link to the page
  -- (titleLink, as the prototype's card), then "Battleground  <continent>", then Levels .. Marks, one a line
  for _, r in ipairs(PD.bgRows(L, ctx)) do
    S[#S + 1] = { title = r.b.name, titleLink = bgLink(r), kind = "facts", card = r.id, facts = PD.cardFacts(r) }
  end
  local others = othersLine(L)
  if others then
    S[#S + 1] = { kind = "facts", facts = { { { "In the game's table, not known to be open", others } } } }
  end
  local marks = {}
  for _, b in ipairs(L) do
    if b.mark then
      local K = KDB()
      local it = K and try(K.item, b.mark) or nil
      marks[#marks + 1] = { item = b.mark, name = isTable(it) and it.name or (b.name .. " Mark of Honor"),
        quality = isTable(it) and it.quality or nil, b = b, held = marksHeld(me, b) }
    end
  end
  S[#S + 1] = { title = "Marks of honor", kind = "list", columns = PD.MARK_COLUMNS, rows = marks, limit = 10,
    link = function(r) return { kind = "item", id = r.item } end, itemOf = function(r) return r.item end }
  local bm = ctx.bm
  local bms = { title = "Battlemasters", kind = "list", columns = PD.BM_COLUMNS, rows = bm and bm.rows or EMPTY,
    limit = 12, link = function(r) return { kind = "creature", id = r.npc } end,
    loading = (bm and not bm.ready) or nil,
    expandText = function(t) return "show all " .. num(t) end }
  if bm and bm.ready and not bm.missing and #bm.rows == 0 then bms.empty = PD.NONE end
  bms.note = "Levels and players a side are the game's battleground table. Battlemasters: the database marks who"
    .. " offers a battleground, not which one. How to win and scoring: " .. nd() .. ". Marks held are yours."
  S[#S + 1] = bms
  return S
end

function PD.rewardsSections(L, ctx)
  local me = ctx.me or PD.me()
  local picks = ctx.picks or EMPTY
  local side = (picks.rside == "A" or picks.rside == "H") and picks.rside or (me.side or "H")
  local S = {}
  -- the factions of this side, in the battlegrounds' order
  local F, seen = {}, {}
  local ready = true
  for _, b in ipairs(L) do
    local st = ctx.sts and ctx.sts[b.id]
    if st and st.ready then
      for _, f in ipairs(st.factions) do
        if f.side == side and not seen[f.id] then seen[f.id] = true F[#F + 1] = { f = f, b = b } end
      end
    else ready = false end
  end
  local goods = ctx.goods
  local gready = ready and goods and goods.ready
  local byF, count = {}, {}
  for _, r in ipairs(gready and goods.rows or EMPTY) do
    if seen[r.faction] then
      byF[r.faction] = byF[r.faction] or {}
      local t = byF[r.faction]
      t[#t + 1] = r
    end
  end
  local gaps = { { { "Rank rewards", nil } }, { { "Mark costs", nil } } }
  if gready then
    for _, x in ipairs(F) do
      if not byF[x.f.id] then gaps[#gaps + 1] = { { x.f.name, nil } } end
    end
  end
  S[#S + 1] = { kind = "facts", facts = gaps,
    picker = { name = "rside", label = "Side", options = { { key = "H", label = "Horde" }, { key = "A", label = "Alliance" } },
      selected = side } }
  if not gready then
    S[#S + 1] = { title = "Rewards", kind = "list", columns = PD.REWARD_COLUMNS, rows = EMPTY, loading = true }
  else
    local all = picks.rewards == "all"
    local G, shown, total = {}, 0, 0
    for _, x in ipairs(F) do total = total + #(byF[x.f.id] or EMPTY) end
    for _, x in ipairs(F) do
      local rows = byF[x.f.id]
      if rows then
        local cut = rows
        if not all then
          local room = max(0, PD.LIMIT.rewards - shown)
          if room < #rows then cut = {} for i = 1, room do cut[i] = rows[i] end end
        end
        shown = shown + #cut
        if #cut > 0 then
          G[#G + 1] = { title = x.f.name, sub = x.b.name .. " reputation" .. (#cut < #rows and (DOT .. #cut .. " of " .. num(#rows)) or ""),
            rows = cut }
        end
      end
    end
    local more
    if not all and total > shown then more = { text = "show all " .. num(total) .. " rewards", name = "rewards", key = "all" }
    elseif all and total > PD.LIMIT.rewards then more = { text = "show fewer", name = "rewards", key = "few" } end
    S[#S + 1] = { title = "Rewards", kind = "list", columns = PD.REWARD_COLUMNS, groups = G, more = more,
      link = function(r) return { kind = "item", id = r.item } end, itemOf = function(r) return r.item end,
      empty = (#G == 0) and PD.NONE or nil,
      note = "Goods are the items each faction's standing opens, from the database. Prices: open a vendor on a battleground page." }
  end
  local T = PD.titles()
  local names
  if T then
    local n = {}
    for i, t in ipairs(T) do n[i] = t.name end
    names = concat(n, ", ")
  end
  S[#S + 1] = { title = "Rank titles", kind = "text", text = names,
    note = "The game's " .. (T and #T or 28) .. " PvP rank titles, as its title table holds them: names only. No rank number or"
      .. " side is held, so they stand in the table's own order, not split by side." }
  return S
end

function PD.hub(L, ctx)
  ctx = ctx or {}
  local me = ctx.me or PD.me()
  return {
    title = "PvP", tag = PD.SIDE_WORD[me.side],
    sub = "Your rank and honor, the battlegrounds and their factions' goods",
    facts = PD.band(me, L),
    tabsAt = "body",
    tabs = {
      { key = "bgs", label = "Battlegrounds", count = #L, sections = function() return PD.bgsSections(L, ctx) end },
      { key = "rewards", label = "Rewards", sections = function() return PD.rewardsSections(L, ctx) end },
    },
    notes = { "Your rank, kills, honor and marks are read from the game when the page opens; a value the game did not"
      .. " give says so." },
  }
end

---------------------------------------------------------------------------------------------------------------
-- One battleground's page
---------------------------------------------------------------------------------------------------------------

local function sideOk(s, want) return not want or want == "all" or s == nil or s == "AH" or s == want end
PD.sideOk = sideOk

-- the sellers among the people (PD.people: given, or st and hst), my side's first, else in the people's order (the
-- prototype's stable sort) -> list of rows
function PD.vendors(st, side, hst, people)
  people = people or PD.people(st, hst)
  local v, at = {}, {}
  for i, p in ipairs(people) do if p.sells then v[#v + 1] = p at[p] = i end end
  sort(v, function(a, b)
    local x, y = a.side == side and 0 or 1, b.side == side and 0 or 1
    if x ~= y then return x < y end
    return at[a] < at[b]
  end)
  return v
end

function PD.continent(b, ctx)
  return b.continent or (ctx and ctx.continent) or nil
end

function PD.page(b, ctx)
  ctx = ctx or {}
  local me = ctx.me or PD.me()
  local picks = ctx.picks or EMPTY
  local st = ctx.st
  local ready = st and st.ready
  local cont = PD.continent(b, ctx)
  local lv, team = PD.levels(b), PD.team(b)
  local nq = ready and #st.quests or nil
  local facs = ready and mineFirst(st.factions, me.side) or nil
  local sub = { "Battleground" }
  if cont then sub[#sub + 1] = cont end
  if lv then sub[#sub + 1] = "levels " .. lv end
  if nq then sub[#sub + 1] = num(nq) .. " quests" end
  local m = { title = b.name, tag = "Battleground", icon = b.mark and { item = b.mark } or nil, sub = concat(sub, DOT),
    sections = {} }
  -- the lead (the prototype's sentence)
  local lead = b.name .. " is a battleground in " .. (cont or "an unknown land") .. (lv and (", for levels " .. lv) or "")
    .. (team and (", " .. team) or "") .. "."
  if ready then
    local names = {}
    for i, f in ipairs(facs) do names[i] = f.name end
    lead = lead .. " The database holds " .. num(nq) .. " quests for it" .. (#names > 0 and (", giving standing with "
      .. concat(names, " and ")) or "") .. "."
  end
  m.lead = lead
  local S = m.sections
  if type(b.desc) == "string" and b.desc ~= "" then
    S[#S + 1] = { kind = "text", text = b.desc, note = "The game's own description, from its battleground table." }
  end
  local side = (picks.side == "H" or picks.side == "A") and picks.side or "all"
  local sidePicker = { name = "side", label = "Side", selected = side,
    options = { { key = "all", label = "Both sides" }, { key = "H", label = "Horde" }, { key = "A", label = "Alliance" } } }
  -- People: who gives or ends its quests and who stands inside its map (ctx.here, PD.here); both gathered first
  local hst = ctx.here
  local pready = ready and (hst == nil or hst.ready) or false
  local all = pready and PD.people(st, hst) or EMPTY
  local people = {}
  for _, p in ipairs(all) do if sideOk(p.known and p.side or nil, side) then people[#people + 1] = p end end
  S[#S + 1] = { title = "People", kind = "list", columns = PD.PEOPLE_COLUMNS, rows = people, limit = 15, picker = sidePicker,
    link = function(r) return { kind = "creature", id = r.npc } end, loading = (not pready) or nil,
    empty = (pready and #people == 0) and PD.NONE or nil,
    note = "Who stands here, who gives or ends its quests, and which of them sells." }
  -- Goods: what the picked seller sells
  local vend = pready and PD.vendors(st, me.side, hst, all) or EMPTY
  local ven
  for _, v in ipairs(vend) do if tostring(v.npc) == tostring(picks.seller) then ven = v end end
  ven = ven or vend[1]
  if ven then
    local opts = {}
    for i, v in ipairs(vend) do opts[i] = { key = tostring(v.npc), label = v.name or ("creature " .. v.npc) } end
    local sells = ctx.sells
    local rows = sells and sells.rows or EMPTY
    S[#S + 1] = { title = "Goods", kind = "list", columns = PD.GOODS_COLUMNS, rows = rows, limit = PD.LIMIT.goods,
      picker = #opts > 1 and { name = "seller", label = "Seller", options = opts, selected = tostring(ven.npc) } or nil,
      link = function(r) return { kind = "item", id = r.item } end, itemOf = function(r) return r.item end,
      loading = (sells and sells.loading) or nil, empty = (sells and sells.done and #rows == 0) and PD.NONE or nil,
      expandText = function(t) return "show all " .. num(t) .. " goods" end,
      note = "Sold by " .. (ven.name or ("creature " .. ven.npc)) .. "." .. (#vend > 1 and " Pick another seller above." or "")
        .. " ~ the original game's price" .. DOT .. "F a WoW Forever source" .. DOT .. "seen in game by our addons."
        .. " \"Anyone\": no standing needed in the database." }
  end
  -- Quests
  local qrows = {}
  for _, q in ipairs(ready and st.quests or EMPTY) do if sideOk(q.side, side) then qrows[#qrows + 1] = q end end
  S[#S + 1] = { title = "Quests", kind = "list", columns = PD.QUEST_COLUMNS, rows = qrows, limit = PD.LIMIT.quests,
    link = function(r) return { kind = "quest", id = r.quest } end, loading = (not ready) or nil,
    empty = (ready and #qrows == 0) and PD.NONE or nil,
    expandText = function(t) return "show all " .. num(t) .. " quests" end }
  -- the info box
  local way, wayMap = PD.wayIn(b)
  local bm = ctx.bm
  local bmRow
  if bm and bm.ready and not bm.missing and #bm.rows > 0 then
    bmRow = { label = "Battlemasters", value = #bm.rows .. " in the cities", link = { kind = "pvp" } }
  else
    bmRow = { "Battlemasters", (bm and not bm.ready) and "..." or nil }
  end
  local facRows = {}
  for _, f in ipairs(facs or EMPTY) do
    facRows[#facRows + 1] = { label = PD.SIDE_WORD[f.side] or "", value = f.name, link = { kind = "faction", id = f.id } }
  end
  if #facRows == 0 then facRows[1] = { "Factions", (not ready) and "..." or nil } end
  local mine = ready and myFaction(st.factions, me.side) or nil
  local K = KDB()
  local markIt = b.mark and K and try(K.item, b.mark) or nil
  m.infobox = {
    picture = tonumber(b.map) and { zone = b.name, map = b.map, label = b.name } or nil,
    groups = {
      { title = "The record", rows = { { "Kind", "Battleground" }, { "Continent", cont }, { "Levels", lv },
        { "Brackets", PD.brackets(b) }, { "Players", team }, { "Group", PD.group(b) },
        { "Zone id", b.map and tostring(b.map) or nil } } },
      { title = "The game", rows = { { "To win", nil }, { "Scoring", nil }, { "Map places", nil }, { "Mark costs", nil },
        markIt and { label = "Mark", value = markIt.name, link = { kind = "item", id = b.mark, quality = markIt.quality } }
          or { "Mark", nil } } },
      { title = "Getting in", rows = {
        way and { label = "Entrance", value = way, link = { kind = "place", id = wayMap } } or { "Entrance", nil },
        bmRow } },
      { title = "Factions", rows = facRows },
      { title = "You", rows = { { "Standing", mine and repOf(me, mine.id) or nil }, { "Marks held", marksHeld(me, b) } } },
    },
  }
  return m
end

-- the WikiData sells rows of a vendor, merged to one line a good (the better mark wins)
function PD.sellRows(f)
  if not isTable(f) then return nil end
  local WC = NS.WikiCreature
  local rows = isTable(f.sells) and f.sells or EMPTY
  if isTable(WC) and isFn(WC.oneSell) then
    local r = try(WC.oneSell, rows)
    if isTable(r) then rows = r end
  end
  local out = {}
  for _, r in ipairs(rows) do if not hidden("item", r.item) then out[#out + 1] = r end end
  -- the prototype's order: its sells list as the database gives it, by item id (export_db.py: "order by npc,item");
  -- a copy is sorted (oneSell's answer is shared)
  sort(out, function(a, b) return (tonumber(a.item) or 0) < (tonumber(b.item) or 0) end)
  return out
end

return PD
