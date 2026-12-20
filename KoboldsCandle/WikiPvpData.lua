-- Kobold's Candle: the Compendium's PvP pages, their facts and their page models (ticket M1-048, notes/wiki-pvp.md).
-- LOGIC ONLY: no game call, no frame. WikiPvp.lua registers the page kinds and reads the character's own numbers from
-- the game (its env); this file gathers the database's facts (in slices) and words the pages.
-- Rewards and seller stock use the same full list and item filters (M1-207).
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
local ref = KoboldDB and type(KoboldDB.reference) == "function" and KoboldDB.reference() or {}
PD.FORCES = ref.forces or {}
PD.MARKS = ref.marks or {}
PD.SHORT = { ["Warsong Gulch"] = "WSG", ["Arathi Basin"] = "AB", ["Alterac Valley"] = "AV", ["Darkspear Islands"] = "DSI" }
PD.CONTINENT = {}
for _, c in ipairs(ref.continents or {}) do PD.CONTINENT[c.map], PD.CONTINENT[c.instance] = c.name, c.name end
PD.STANDING = ref.standing or {}
PD.REP_STEPS = {}
local edges = ref.boundaries or {}
for i = 1, #edges - 1 do PD.REP_STEPS[i] = { edges[i], edges[i + 1], i - 1 } end
PD.TITLE_MASK = ref.titles or {}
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
  local items = part("Items")
  if WD.stale(kept) or kept.items ~= items then
    if kept.of ~= nil then PD.reset() end
    kept = { of = WD.dataOf(), items = items }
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
  local key = NS.Model.questVisibilityKey(env())
  if st and st.visibility == key then return st end
  st = { b = b, visibility = key, pos = 1, quests = {}, facN = {}, gives = {}, ends = {}, ready = false }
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
        local giver = isTable(starts) and starts[1]
        if giver and hidden("creature", giver) then giver = nil end
        local npc, other
        if giver then npc, other = npcOf(giver) end
        local gate = isTable(q.minRep) and q.minRep or nil
        local requirement
        if gate and gate[1] and not hidden("faction", gate[1]) then
          local K = KDB()
          local name = K and try(K.faction, gate[1])
          local threshold = PD.repText(gate[2])
          requirement = (name or "Unknown faction") .. " " .. (threshold and threshold:gsub(", 0 of .*$", "") or "Unknown")
        end
        local rewards = {}
        local K = KDB()
        for _, r in ipairs(isTable(q.repReward) and q.repReward or EMPTY) do
          local fid = isTable(r) and tonumber(r[1])
          if fid then
            st.facN[fid] = (st.facN[fid] or 0) + 1
            local name = K and not hidden("faction", fid) and try(K.faction, fid)
            local amount = tonumber(r[2])
            if name and amount then rewards[#rewards + 1] = string.format("%+d %s", amount, name) end
          end
        end
        for _, r in ipairs(q.reward and q.reward.items or EMPTY) do
          local item = K and isTable(r) and r[1] and not hidden("item", r[1]) and try(K.item, r[1])
          if item and item.name then rewards[#rewards + 1] = item.name end
        end
        st.quests[#st.quests + 1] = { quest = id, name = taggedName(id, q.name) or ("quest " .. id), level = q.level,
          minLevel = q.minLevel, maxLevel = q.maxLevel, side = q.side, giver = giver,
          giverName = (npc or other or EMPTY).name, objective = try(NS.WikiQuest.firstObjective, q, env()),
          goal = q.text, repeatable = NS.Labels.isRepeatable(q), requirement = requirement,
          xp = NS.Xp.full(q), money = q.reward and q.reward.money, rewards = concat(rewards, DOT) }
        addNpc(st.gives, starts)
        addNpc(st.ends, ends)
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

-- The item table's buy amount alone is not evidence of a sale. A quest
-- tabard, for example, can have a buy amount and no known seller.
local function rewardFields(r, faction)
  local I, C, WI = part("Items"), part("Compendium"), NS.WikiItem
  local it = I and try(I.item, r.item) or EMPTY
  local numbers = C and try(C.itemNumbers, r.item) or EMPTY
  r.name, r.quality = r.name or it.name, r.quality or it.quality
  r.reqLevel, r.itemLevel = r.reqLevel or it.required_level, it.item_level
  r.factionName, r.side = faction and faction.name or r.factionName, faction and faction.side
  r.rank = r.faction and PD.STANDING[r.standing] or nil
  r.slotName = WI.SLOT[it.slot]
  local sub = WI.SUBCLASS[it.class]
  r.itemType = sub and sub[it.subclass] or WI.CLASS[it.class]
  if it.slot == 19 then r.category = "Tabards"
  elseif it.slot == 12 then r.category = "Trinkets"
  elseif it.class == 2 then r.category = "Weapons"
  elseif it.class == 4 then r.category = "Armor"
  elseif it.class then r.category = "Supplies" end
  if (tonumber(numbers.armor) or 0) > 0 then r.armor = numbers.armor end
  if (tonumber(numbers.dps) or 0) > 0 then r.dps = numbers.dps end
  local price = tonumber(r.price or it.buy)
  r.price = r.sold and price and price > 0 and price or nil
  r.buyCount = r.price and (r.buyCount or it.buy_count) or nil
  r.search = NS.Names.fold(concat({ r.name or "", r.item, r.factionName or "", PD.SIDE_WORD[r.side] or "",
    r.rank or "", r.category or "", r.slotName or "", r.itemType or "" }, " "))
  return r
end

-- facs: { [factionId] = { faction row } } of every battleground
function PD.goods(facs)
  fresh()
  local items, crafts = part("Items"), part("Crafts")
  if goodsKept and goodsKept.items == items and goodsKept.crafts == crafts then return goodsKept end
  goodsKept = { ready = false, pos = 1, found = {}, facs = facs or {}, rows = {}, items = items, crafts = crafts }
  return goodsKept
end
function PD.goodsStep(st)
  if not st or st.ready then return false end
  local K = KDB()
  local raw = K and isTable(K.raw) and isTable(K.raw.items) and K.raw.items.item or nil
  if not (st.items and isTable(raw) and isFn(K.decode)) then st.ready, st.missing = true, true return false end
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
    rewardFields(r, st.facs[r.faction])
  end
  st.pos = stop + 1
  if st.pos <= #st.found then return true end
  local rows = st.found
  sort(rows, function(a, b)
    if a.side ~= b.side then return (a.side or "") < (b.side or "") end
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
    if m and PD.TITLE_MASK[1] and m >= PD.TITLE_MASK[1] and m <= PD.TITLE_MASK[2] and not hidden("title", id) and type(t.name) == "string" then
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
local function priceText(r)
  if not r.price then return "" end
  local count = tonumber(r.buyCount)
  return W().money(r.price) .. (count and count > 1 and (" for " .. count) or "")
end
PD.REWARD_COLUMNS = {
  { key = "name", title = "Reward", kind = "link", min = 164, flex = 1, quality = true,
    text = function(r) return PD.withLimit(r.item, r.name or ("Item " .. r.item)) end },
  { key = "reqLevel", title = "Lv", kind = "number", width = 34,
    value = function(r) return r.reqLevel and r.reqLevel > 0 and r.reqLevel or nil end },
  { key = "itemLevel", title = "iLvl", kind = "number", width = 39, drop = 1 },
  { key = "slotName", title = "Slot", width = 75, drop = 2,
    text = function(r) return r.slotName == "Held in off hand" and "Held off hand" or r.slotName end },
  { key = "itemType", title = "Type", width = 84, drop = 3 },
  { key = "armor", title = "Armor", width = 53, kind = "number", drop = 4 },
  { key = "dps", title = "DPS", width = 41, kind = "number", drop = 5,
    format = function(n) return string.format("%.1f", n) end },
  { key = "side", title = "Side", width = 59, text = function(r) return PD.SIDE_WORD[r.side] end },
  { key = "factionName", title = "Faction", kind = "link", min = 151, flex = 0.55 },
  { key = "standing", title = "Standing", width = 75, text = function(r) return r.rank end },
  { key = "price", title = "Base price", width = 105, kind = "money", text = priceText },
}
PD.GOODS_COLUMNS = {}
for _, c in ipairs(PD.REWARD_COLUMNS) do
  if c.key ~= "side" then PD.GOODS_COLUMNS[#PD.GOODS_COLUMNS + 1] = c end
end
local function sideOfPerson(r)
  return PD.SIDE_WORD[r.side] or "Unknown"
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
local CATEGORIES = { "Armor", "Weapons", "Trinkets", "Supplies", "Tabards" }
local function choice(key, width, options)
  return { key = key, kind = "choice", width = width, options = options }
end

local function rewardLink(r, key)
  if key == "factionName" and r.faction then return { kind = "faction", id = r.faction } end
  return { kind = "item", id = r.item }
end

local function rewardTip(r)
  local lines = {}
  local function line(label, value)
    if value then lines[#lines + 1] = label .. "  " .. value end
  end
  line("Faction", r.factionName)
  line("Standing", r.rank or (r.faction and "Unknown"))
  line("Required level", not r.reqLevel and "Unknown" or (r.reqLevel > 0 and r.reqLevel))
  line("Item level", r.itemLevel)
  line("Slot", r.slotName)
  line("Type", r.itemType)
  line("Armor", r.armor)
  line("DPS", r.dps and string.format("%.1f", r.dps))
  if r.price then line("Base price", priceText(r))
  elseif r.sold then line("Base price", "Unknown")
  else line("Seller", "Unknown") end
  return lines
end

local function optionList(rows, key, label)
  local seen, names = {}, {}
  for _, r in ipairs(rows) do
    local value = r[key]
    if value and not seen[value] then names[#names + 1], seen[value] = value, true end
  end
  sort(names)
  local out = { { key = "", label = label } }
  for _, name in ipairs(names) do out[#out + 1] = { key = name, label = name } end
  return out
end

-- One uninterrupted list, grouped by side and faction in its default
-- order. The counts above the table refer to the selected side. Each
-- seller gets the same filters over just their stock, never every unlock.
function PD.rewardList(rows, picks, seller, loading, missing)
  local v = {}
  for key, value in pairs(isTable(picks.goods) and picks.goods or EMPTY) do v[key] = value end
  if not seller then v.side = v.side or picks.rside or "all" end
  local pool, counts, armor, dps = {}, {}, false, false
  for _, r in ipairs(rows) do
    if seller or v.side == "all" or v.side == r.side then
      pool[#pool + 1] = r
      if r.category then counts[r.category] = (counts[r.category] or 0) + 1 end
      armor, dps = armor or r.armor, dps or r.dps
    end
  end
  local tabs = { { key = "", label = "All " .. #pool } }
  for _, name in ipairs(CATEGORIES) do
    if counts[name] then tabs[#tabs + 1] = { key = name, label = name .. " " .. counts[name] } end
  end
  if not counts[v.category] and not loading then v.category = nil end
  local controls = {}
  local function add(c) controls[#controls + 1] = c end
  if #tabs > 1 then add({ kind = "tabs", key = "category", options = tabs }) end
  add({ key = "q", kind = "edit", hint = "Item, ID or faction", width = 127 })
  if not seller then
    add(choice("side", 81, { { key = "all", label = "Both sides" }, { key = "H", label = "Horde" },
      { key = "A", label = "Alliance" } }))
  end
  local function field(key, label, width)
    local options = optionList(pool, key, label)
    if v[key] and v[key] ~= "" then
      local seen = false
      for _, option in ipairs(options) do if option.key == v[key] then seen = true break end end
      if not seen then options[#options + 1] = { key = v[key], label = v[key] } end
    end
    if #options > 1 then add(choice(key, width, options)) end
  end
  if not seller then field("factionName", "All factions", 126) end
  add({ key = "lo", kind = "edit", hint = "Min Lv", width = 49 })
  add({ key = "hi", kind = "edit", hint = "Max Lv", width = 49 })
  field("rank", "All standings", 97)
  field("slotName", "All slots", 77)
  field("itemType", "All types", 97)
  local stats = { { key = "", label = "All stats" } }
  if armor then stats[#stats + 1] = { key = "Armor", label = "Armor" } end
  if dps then stats[#stats + 1] = { key = "DPS", label = "DPS" } end
  if #stats > 1 then
    add(choice("stat", 74, stats))
    if not loading and ((v.stat == "Armor" and not armor) or (v.stat == "DPS" and not dps)) then v.stat = nil end
  elseif not loading then v.stat = nil end
  add({ kind = "button", key = "reset", label = "Reset" })

  local function change(key, value)
    local nextValues = {}
    if key ~= "reset" then
      for k, x in pairs(v) do nextValues[k] = x end
      if key == "side" then nextValues.factionName = nil end
      if key == "category" then nextValues.slotName, nextValues.itemType, nextValues.stat = nil, nil, nil end
      nextValues[key] = value
    end
    W().pick("goods", nextValues)
  end

  local issue
  local function level(n)
    if n == nil or n == "" then return end
    if not tostring(n):match("^%d+$") then issue = "Enter whole levels." return end
    return tonumber(n)
  end
  local lo, hi = level(v.lo), level(v.hi)
  if lo and hi and lo > hi then issue = "Minimum exceeds maximum." end
  local q = NS.Names.fold(v.q or "") or ""
  local function accepts(key, value) return not v[key] or v[key] == "" or v[key] == value end
  local filtered, total = {}, 0
  for _, r in ipairs(pool) do
    if accepts("category", r.category) then
      total = total + 1
      if not issue and (q == "" or find(r.search, q, 1, true))
          and accepts("factionName", r.factionName) and accepts("rank", r.rank)
          and accepts("slotName", r.slotName) and accepts("itemType", r.itemType)
          and (not lo or r.reqLevel and r.reqLevel >= lo) and (not hi or r.reqLevel and r.reqLevel <= hi)
          and (not v.stat or v.stat == "" or (v.stat == "Armor" and r.armor) or (v.stat == "DPS" and r.dps)) then
        filtered[#filtered + 1] = r
      end
    end
  end
  local noun = seller and "goods" or "rewards"
  return { kind = "list", key = "pvpGoods", rows = filtered, loading = loading, total = #pool,
    columns = seller and PD.GOODS_COLUMNS or PD.REWARD_COLUMNS,
    empty = missing and "Reward data unavailable." or issue or (#pool == 0 and ("No known " .. noun .. ".")
      or ("No matching " .. noun .. ".")),
    link = rewardLink, itemOf = function(r) return r.item end, tip = rewardTip,
    toolbar = { values = v, controls = controls, change = change,
      status = loading and "Loading..." or (#filtered .. " / " .. total) } }
end
local function questSide(r) return PD.SIDE_WORD[r.side] or "both" end
-- (M1-236) the small face is wider: the name's least width 174 (170) with Level 46 wide (50), and Given by's least
-- width 117 (115) with Requires 78 wide (80). "Darkspear's Standard Care Package" and "Frostwolf Stable Master" were
-- newly cut by a pixel or three; each pair leaves every other column where it was.
PD.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 174, flex = 1 },
  { key = "level", title = "Level", kind = "number", width = 46 },
  { key = "minLevel", title = "Requires", width = 78, text = function(r)
      return r.minLevel and W().levels(r.minLevel, r.maxLevel) or "Unknown" end },
  { key = "side", title = "Side", width = 64, value = questSide },
  { key = "giverName", title = "Given by", kind = "link", min = 117, flex = 0.65 },
  { key = "objective", title = "Objective", min = 130, flex = 0.8 },
  { key = "xp", title = "Base XP", kind = "number", width = 65, drop = 1 },
  { key = "money", title = "Money", kind = "money", width = 98, drop = 2 },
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
    S[#S + 1] = { kind = "facts", facts = { { { "Not known to be open", others } } } }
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
  bms.note = "Individual battlemasters' battlegrounds are unknown. How to win and scoring: " .. nd() .. ". Marks held are yours."
  S[#S + 1] = bms
  return S
end

function PD.rewardsSections(L, ctx)
  local picks, goods = ctx.picks or EMPTY, ctx.goods
  local ready = goods and goods.ready
  local rewards = PD.rewardList(ready and goods.rows or EMPTY, picks, false, not ready, ready and goods.missing)
  local S = { rewards }
  local gaps = { { { "Rank rewards", nil } }, { { "Mark costs", nil } } }
  if ready and not goods.missing and L.withPart then
    local seen, side = {}, rewards.toolbar.values.side
    for _, r in ipairs(goods.rows) do seen[r.faction] = true end
    for _, b in ipairs(L) do
      local st = ctx.sts and ctx.sts[b.id]
      for _, f in ipairs(st and st.factions or EMPTY) do
        if (side == "all" or side == f.side) and not seen[f.id] then
          gaps[#gaps + 1] = { { f.name, nil } }
          seen[f.id] = true
        end
      end
    end
  end
  S[#S + 1] = { kind = "facts", facts = gaps }
  local T = PD.titles()
  local names
  if T then
    local n = {}
    for i, t in ipairs(T) do n[i] = t.name end
    names = concat(n, ", ")
  end
  S[#S + 1] = { title = "Rank titles", kind = "text", text = names,
    note = T and (#T .. " PvP titles. Rank numbers and sides are unavailable.") or nil }
  return S
end

function PD.hub(L, ctx)
  ctx = ctx or {}
  local me = ctx.me or PD.me()
  local rewards = ctx.tab == "rewards" and PD.rewardsSections(L, ctx) or nil
  local box, count
  if rewards then
    local section = rewards[1]
    count = not section.loading and section.total or nil
    local rows = {}
    for _, b in ipairs(L) do
      local st = ctx.sts and ctx.sts[b.id]
      local mine = st and st.ready and myFaction(st.factions, me.side)
      local side = section.toolbar.values.side
      local rep = mine and (side == "all" or side == me.side) and repOf(me, mine.id)
      rows[#rows + 1] = { label = PD.levels(b) or "Levels", value = b.name, link = bgLink(b) }
      if rep then rows[#rows + 1] = { label = mine.name, value = rep } end
    end
    box = { title = "PvP rewards", groups = { { title = "Battlegrounds", rows = rows } } }
    rewards[#rewards + 1] = { title = "Your character", kind = "facts", facts = PD.band(me, L) }
  end
  return {
    title = "PvP", tag = PD.SIDE_WORD[me.side],
    sub = "Your rank and honor, the battlegrounds and their factions' goods",
    bare = rewards ~= nil, infobox = box, facts = not rewards and PD.band(me, L) or nil,
    tabsAt = "body",
    tabs = {
      { key = "bgs", label = "Battlegrounds", count = #L, sections = function() return PD.bgsSections(L, ctx) end },
      { key = "rewards", label = "Rewards", count = count, sections = rewards or function() return PD.rewardsSections(L, ctx) end },
    },
    notes = { "Rank, kills, honor and marks refresh when you open this page." },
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

-- Resolve the visit's side once for both the seller read and all three tables.
-- A saved seller from another side cannot supply the current table.
function PD.selection(st, hst, me, picks)
  local side = picks.side == "H" and "H" or picks.side == "A" and "A" or "all"
  local ready = st and st.ready and (not hst or hst.ready)
  local people = {}
  if ready then
    for _, p in ipairs(PD.people(st, hst)) do
      -- An unrestricted quest may have no side. A contact is known to
      -- serve both sides only when the creature record explicitly says AH.
      if side == "all" or p.side == side or p.side == "AH" then people[#people + 1] = p end
    end
  end
  local vendors = PD.vendors(st, me.side, hst, people)
  local seller = vendors[1]
  for _, v in ipairs(vendors) do if tostring(v.npc) == tostring(picks.seller) then seller = v end end
  return { side = side, ready = ready, people = people, vendors = vendors, seller = seller }
end

local function sideControl()
  return choice("side", 86, { { key = "all", label = "Both sides" }, { key = "H", label = "Horde" },
    { key = "A", label = "Alliance" } })
end

local function questTip(r)
  local lines = { r.goal or r.objective or "Objective unknown" }
  if r.giverName then lines[#lines + 1] = "Given by  " .. r.giverName end
  if r.requirement then lines[#lines + 1] = "Requires  " .. r.requirement end
  if r.repeatable then lines[#lines + 1] = "Repeatable" end
  if r.rewards and r.rewards ~= "" then lines[#lines + 1] = r.rewards end
  return lines
end

local function directory(quests, rows, side, picks, loading)
  local key = quests and "quests" or "people"
  local values = picks[key] or EMPTY
  local q = NS.Names.fold(values.q or "") or ""
  local role = values.role
  local filtered = {}
  for _, r in ipairs(rows) do
    local matches
    if quests then
      matches = not role or role == "" or (role == "repeatable") == r.repeatable
    else
      matches = not role or role == "" or role == "seller" and r.sells
        or role == "giver" and r.gives > 0 or role == "ends" and r.ends > 0
    end
    if matches and q ~= "" then
      local text = quests and { r.name, r.quest, r.giverName or "", r.goal or "", r.objective or "", r.requirement or "" }
        or { r.name or "", r.npc, r.title or "", r.zones or "", doesOf(r) or "" }
      matches = find(NS.Names.fold(concat(text, " ")), q, 1, true)
    end
    if matches then filtered[#filtered + 1] = r end
  end
  local options = quests and { { key = "", label = "All quests" }, { key = "repeatable", label = "Repeatable" },
    { key = "once", label = "Once" } }
    or { { key = "", label = "All roles" }, { key = "seller", label = "Vendors" },
      { key = "giver", label = "Quest givers" }, { key = "ends", label = "Turn-ins" } }
  return { kind = "list", key = key, title = quests and "Quests" or "People", rows = filtered,
    loading = loading, columns = quests and PD.QUEST_COLUMNS or PD.PEOPLE_COLUMNS,
    empty = (#rows == 0 and "No known " or "No matching ") .. key .. ".",
    rowKey = function(r) return r.quest or r.npc end,
    tip = quests and questTip or nil,
    link = function(r, column)
      if column == "giverName" and r.giver then return { kind = "creature", id = r.giver } end
      return r.npc and { kind = "creature", id = r.npc } or { kind = "quest", id = r.quest }
    end,
    toolbar = { values = { q = values.q, role = role, side = side },
      controls = { { kind = "edit", key = "q", width = 215, hint = quests and "Quest, giver or objective" or "Name, role or zone" },
        sideControl(), choice("role", 110, options), { kind = "button", key = "reset", label = "Reset" } },
      change = function(k, v)
        if k == "side" then W().pick("side", v) return end
        local nextValues = { q = values.q, role = role }
        nextValues[k] = v
        W().pick(key, k == "reset" and {} or nextValues)
      end,
      status = loading and "Loading..." or (#filtered .. " / " .. #rows) } }
end

local function sellerList(sel, picks, sells)
  local loading = not sel.ready or sells and sells.loading
  local missing = not part("Compendium") or sel.seller and (not part("Items") or not sells or sells.missing)
  local rows = not missing and not loading and sel.seller and sells.rows or EMPTY
  local stock = PD.rewardList(rows, picks, true, loading, missing)
  stock.title = "Goods"
  local bar = stock.toolbar
  local i = bar.controls[1].kind == "tabs" and 3 or 2
  table.insert(bar.controls, i, sideControl())
  bar.values.side = sel.side
  if sel.seller then
    local opts = {}
    for j, v in ipairs(sel.vendors) do opts[j] = { key = tostring(v.npc), label = v.name or ("Creature " .. v.npc) } end
    bar.values.seller = tostring(sel.seller.npc)
    if #opts > 1 then table.insert(bar.controls, i + 1, choice("seller", 175, opts)) end
  elseif sel.ready and not missing then stock.empty = "No known seller for this side." end
  local change = bar.change
  bar.change = function(k, v)
    if k == "side" or k == "seller" then W().pick(k, v) else change(k, v) end
  end
  return stock
end

-- Use a single recorded seller location only. A map parent or a vendor
-- position is never evidence of a battleground entrance.
local function sellerMap(v)
  local npc = npcOf(v.npc)
  local spawns = npc and npc.spawns
  if not isTable(spawns) then return end
  local map, points = next(spawns)
  if not tonumber(map) or next(spawns, map) or not isTable(points) or #points ~= 1
    or not isTable(points[1]) or hidden("place", "m" .. map) then return end
  local x, y = tonumber(points[1][1]), tonumber(points[1][2])
  if x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
    return { map = map, zone = zoneName(map), x = x, y = y, label = v.name }
  end
end

function PD.page(b, ctx)
  ctx = ctx or {}
  local me, picks, st = ctx.me or PD.me(), ctx.picks or EMPTY, ctx.st
  local ready = st and st.ready
  local sel = ctx.selection or PD.selection(st, ctx.here, me, picks)
  local cont = PD.continent(b, ctx)
  local lv = PD.levels(b)
  local qrows = {}
  for _, q in ipairs(ready and st.quests or EMPTY) do
    if sideOk(q.side, sel.side) then qrows[#qrows + 1] = q end
  end
  local sub = { "Battleground" }
  if cont then sub[#sub + 1] = cont end
  sub[#sub + 1] = "levels " .. (lv or "unknown")
  if ready then sub[#sub + 1] = num(#qrows) .. " quests" end
  local quests = directory(true, qrows, sel.side, picks, not ready)
  quests.note = b.desc
  local people = directory(false, sel.people, sel.side, picks, not sel.ready)
  local stock = sellerList(sel, picks, ctx.sells)
  local function tab(s, count)
    return { key = s.title:lower(), label = s.title, count = not s.loading and count or nil, sections = { s } }
  end
  local m = { title = b.name, tag = "Battleground", icon = b.mark and { item = b.mark } or nil, sub = concat(sub, DOT),
    tabs = { tab(quests, #qrows), tab(people, #sel.people), tab(stock, stock.total) } }
  local way, wayMap = PD.wayIn(b)
  local access = { way and { label = "Entrance", value = way, link = { kind = "place", id = wayMap } }
    or { "Entrance", "Unverified" } }
  local bm = ctx.bm
  if bm and bm.ready and not bm.missing and #bm.rows > 0 then
    access[#access + 1] = { label = "Battlemasters", value = #bm.rows .. " in the cities", link = { kind = "pvp" } }
  end
  local picture = tonumber(b.map) and { zone = b.name, map = b.map, label = b.name } or nil
  local ven = sel.seller
  if ven then
    access[#access + 1] = { label = "Seller", value = ven.name or ("Creature " .. ven.npc),
      link = { kind = "creature", id = ven.npc } }
    local location = sellerMap(ven)
    if location then
      access[#access + 1] = { label = "Location", value = (location.zone or ven.zones or "Unknown")
        .. string.format(" (%.2f, %.2f)", location.x, location.y), link = { kind = "place", id = location.map } }
      if ctx.tab == "goods" then picture = location end
    elseif ven.zones then access[#access + 1] = { "Location", ven.zones } end
  end
  local facRows = {}
  for _, f in ipairs(ready and mineFirst(st.factions, me.side) or EMPTY) do
    if sideOk(f.side, sel.side) then
      facRows[#facRows + 1] = { label = PD.SIDE_WORD[f.side] or "", value = f.name, link = { kind = "faction", id = f.id } }
      if f.side == me.side then facRows[#facRows + 1] = { "Standing", repOf(me, f.id) or "Unknown" } end
    end
  end
  if #facRows == 0 then facRows[1] = { "Faction", ready and "Unknown" or "Loading..." } end
  local K = KDB()
  local markIt = b.mark and K and try(K.item, b.mark) or nil
  local limits = { { "Players", PD.team(b) or "Unknown" }, { "Group", PD.group(b) or "Unknown" },
    { "Brackets", PD.brackets(b) or "Unknown" } }
  local level = tonumber((env() or EMPTY).level)
  for _, bracket in ipairs(b.brackets or EMPTY) do
    local lo, hi = tonumber(bracket.min_level), tonumber(bracket.max_level)
    if level and lo and hi and level >= lo and level <= hi then
      limits[#limits + 1] = { "Your bracket", W().levels(lo, hi) }
      break
    end
  end
  m.infobox = {
    picture = picture,
    groups = {
      { title = "Match details", rows = limits },
      { title = "Getting in", rows = access },
      { title = "Factions", rows = facRows },
      { title = "The game", rows = {
        markIt and { label = "Mark", value = "Mark of Honor", link = { kind = "item", id = b.mark, quality = markIt.quality } }
          or { "Mark", "Unknown" }, { "Marks held", marksHeld(me, b) or "Unknown" },
        { "Mark costs", "Unknown" }, { "Scoring", "Unknown" } } },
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
  for _, r in ipairs(rows) do
    if not hidden("item", r.item) then
      -- oneSell's rows are shared with the creature page. Keep private
      -- seller provenance out of the reward table and its tooltip.
      local visible = r.faction and not hidden("faction", r.faction)
      out[#out + 1] = rewardFields({ item = r.item, name = r.name, quality = r.quality, sold = true,
        faction = visible and r.faction, factionName = visible and r.factionName, standing = visible and r.standing,
        price = r.price, buyCount = r.buyCount }, nil)
    end
  end
  -- the prototype's order: its sells list as the database gives it, by item id (export_db.py: "order by npc,item");
  -- a copy is sorted (oneSell's answer is shared)
  sort(out, function(a, b) return (tonumber(a.item) or 0) < (tonumber(b.item) or 0) end)
  return out
end

return PD
