-- Kobold's Candle: the Compendium's map look-ups, "Show on map" and the small map on a page (ticket M1-036;
-- notes/wiki.md, "The map"). Since the one-window plan (2026-12-13, slices S23 and S10) nothing of this file is on the
-- game's own map window any more: no strip above it, no panel under it, no border, no boss squares and no Herbs or
-- Ore dots on its canvas (the owner: "I still have 2 different maps"). "Show on map" and the small map's click open
-- OUR map: Candle's own window at the place, the spot marked (notes/hub-showonmap.md). This file makes no game call
-- that changes anything: it reads C_Map behind type() and pcall, and its frames are ours (a page's slot, the window's
-- layer host). None of it has been seen in game.
--
--   WikiMap.crumbs(id)              -> { { id, name }, ... } the map's parents from the top down, the map last
--   WikiMap.kindOf(id)              -> "dungeon" | "raid" | "zone" | "continent" | "world" | "unknown", zone key
--   WikiMap.summary(id, env)        -> { kind, key, title, crumbs, lines = { { head } | { text, link, note } }, noArt,
--                                   dungeon (the boss list's zone key), floor, orderOf = { [encounter] = number }:
--                                   plain data (it fed the panel on the game's map; kept as data for the hub's shelf)
--   WikiMap.dungeonOf(id)           -> the dungeon a map (a floor too) belongs to: zone key, floor number | nil
--   WikiMap.bossNpc(name, maps)     -> the boss's creature id (its page) by its exact name | nil (plain text then)
--   WikiMap.resolve(spec)           -> map id, zone key "m<id>" | nil
--   WikiMap.show(spec)              "Show on map": spec = { map, zone (key or name), x, y (0..100) }: Candle's window
--                                   on that zone, the spot marked (WikiMap.ours)
--   WikiMap.target(spec)            -> { map, zone (a zone key), x, y (0..100), floor, label, name } | nil
--   WikiMap.ours(target)            -> ok, why: NS.Hub.showOnMap when the hub is loaded, else NS.Window.openZone
--   WikiMap.spot()                  -> the place marked on Candle's map | nil, is it drawn now
--   WikiMap.thumb(frame, spec)      the info box's thumbnail (WikiPage.mapSlot calls it): a small CandleMap, one mark
--   WikiMap.stats()                 for the tests and the picture scenes
--   WikiMap.dungeonMaps(key), WikiMap.bossCreatures(key, rows)   the boss resolver's input built as the dungeon page's
local NS = KoboldsCandleNS
local WikiMap = {}
NS.WikiMap = WikiMap

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function C() return NS.Skin.C end
local function call(o, m, ...) if isTable(NS.Skin) then return NS.Skin.call(o, m, ...) end return false end
local function field(t, k)
  if not isTable(t) then return nil end
  local ok, v = pcall(function() return t[k] end)
  return ok and v or nil
end
local function get1(o, name, ...)
  local fn = field(o, name)
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, o, ...)
  return ok and v or nil
end
local function num(v) if type(v) == "number" and v == v and v > -1e9 and v < 1e9 then return v end return nil end
local function mapCall(name, ...)                -- C_Map.<name>(...) behind type() and pcall
  local t = rawget(_G, "C_Map")
  local fn = field(t, name)
  if not isFn(fn) then return nil end
  local ok, a, b, c, d = pcall(fn, ...)
  if ok then return a, b, c, d end
  return nil
end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

WikiMap.log = { shows = 0, showLast = "none yet", thumbs = 0 }

---------------------------------------------------------------------------------------------------------------
-- Reading the map (game calls behind type() and pcall)
---------------------------------------------------------------------------------------------------------------

local function mapInfo(id)
  local info = mapCall("GetMapInfo", id)
  return isTable(info) and info or nil
end

function WikiMap.crumbs(id)
  local out, seen = {}, {}
  id = num(id)
  while id and id > 0 and not seen[id] and #out < 8 do
    seen[id] = true
    local info = mapInfo(id)
    if not info then break end
    local t = num(field(info, "mapType"))
    if t ~= 0 then                                   -- the cosmic map (type 0) is left out of the crumbs
      table.insert(out, 1, { id = id, name = tostring(field(info, "name") or ("map " .. id)), type = t })
    end
    id = num(field(info, "parentMapID"))
  end
  return out
end

local function kdb() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local function kcall(name, ...)
  local k = kdb()
  local fn = field(k, name)
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, ...)
  return ok and v or nil
end

function WikiMap.kindOf(id)
  id = num(id)
  if not id then return "unknown", nil end
  local key = "m" .. id
  local z = kcall("zone", key)
  local zk = isTable(z) and z.kind or nil
  if zk == "dungeon" or zk == "raid" then return zk, key end
  local info = mapInfo(id)
  local t = num(field(info, "mapType"))
  if t and t <= 1 then return "world", isTable(z) and key or nil end
  if t == 2 then return "continent", isTable(z) and key or nil end
  if t == 4 then return "dungeon", key end
  if isTable(z) or t then return "zone", isTable(z) and key or nil end
  return "unknown", nil
end

-- a dungeon or raid not known to be in WoW Forever (closed content): the one rule every zone list asks
-- (Model.placeHidden: the Compendium part's left-out list); it gets no boss list, no boss marks, no entrance line
local function closed(key)
  local M = NS.Model
  if not (type(key) == "string" and isTable(M) and isFn(M.placeHidden)) then return false end
  local ok, h = pcall(M.placeHidden, key)
  return ok and h == true
end
WikiMap.closed = closed

-- the dungeons and raids whose entrance stands on this map (KoboldDB.zones walked once, kept)
local entrances
local function entrancesOn(id)
  if not entrances then
    entrances = {}
    local keys = kcall("zones")
    for _, k in ipairs(isTable(keys) and keys or {}) do
      local z = kcall("zone", k)
      local e = isTable(z) and z.entrance or nil
      if isTable(e) and num(e.map) and (z.kind == "dungeon" or z.kind == "raid") and z.group ~= "unconfirmed"
        and not closed(k) then
        local l = entrances[e.map] or {}
        l[#l + 1] = { key = k, name = tostring(z.name or k), kind = z.kind, x = num(e.x), y = num(e.y) }
        entrances[e.map] = l
      end
    end
    for _, l in pairs(entrances) do table.sort(l, function(a, b) return a.name < b.name end) end
  end
  return entrances[id] or {}
end
function WikiMap.forget() entrances = nil end

local function questTotal(key, env)
  local M = NS.Model
  if not (key and isTable(M) and isFn(M.zoneCount)) then return nil end
  local ok, c = pcall(M.zoneCount, key, env)
  return ok and isTable(c) and num(c.total) or nil
end

local function hasArt(id)
  local layers = mapCall("GetMapArtLayers", id)
  return isTable(layers) and #layers > 0
end

-- the boss list of a zone key (Dungeon.bossList) when it has at least one row
local function bossesOf(key)
  local D = NS.Dungeon
  if not (type(key) == "string" and isTable(D) and isFn(D.bossList)) then return nil end
  local ok, r = pcall(D.bossList, key)
  if not (ok and isTable(r) and isTable(r.rows) and #r.rows > 0) then return nil end
  -- the fights' order when the Compendium part gives it (WikiData.orderBosses: the dungeon page's own order)
  local WD = NS.WikiData
  if isTable(WD) and isFn(WD.orderBosses) then pcall(WD.orderBosses, r.rows) end
  return r
end
WikiMap.bossesOf = bossesOf

-- the floors of a map's group by height (C_Map.GetMapGroupID / GetMapGroupMembersInfo) -> { map ids } | nil
local function groupOf(id)
  local gid = num(mapCall("GetMapGroupID", id))
  if not gid or gid <= 0 then return nil end
  local list = mapCall("GetMapGroupMembersInfo", gid)
  if not isTable(list) then return nil end
  local out = {}
  for i, m in ipairs(list) do
    local mid = num(field(m, "mapID"))
    if mid then out[#out + 1] = { map = mid, h = num(field(m, "relativeHeightIndex")) or i } end
  end
  table.sort(out, function(a, b) if a.h ~= b.h then return a.h < b.h end return a.map < b.map end)
  return #out > 0 and out or nil
end

-- The dungeon a map belongs to, for its boss list (review 2026-12-13: on a dungeon's second floor the panel said "no
-- boss list"; the list follows the dungeon, not the floor). In this order: the map's own zone key; a member of the
-- map's floor group; a dungeon or raid of Candle's zones with the map's exact name. -> key, floor (the map's place in
-- its group by height; 1 for the dungeon's own map with no group; nil when not known), the list | nil
local byName
function WikiMap.dungeonOf(id)
  id = num(id)
  if not id then return nil end
  local group = groupOf(id)
  local fl
  for i, m in ipairs(group or {}) do if m.map == id then fl = i end end
  local own = "m" .. id
  local l = bossesOf(own)
  if l then return own, fl or 1, l end
  for _, m in ipairs(group or {}) do
    local k = "m" .. m.map
    l = bossesOf(k)
    if l then return k, fl, l end
  end
  local nm = field(mapInfo(id), "name")
  if type(nm) == "string" and nm ~= "" then
    if not byName then
      byName = {}
      local keys = kcall("zones")
      for _, k in ipairs(isTable(keys) and keys or {}) do
        local z = kcall("zone", k)
        if isTable(z) and (z.kind == "dungeon" or z.kind == "raid") and type(z.name) == "string" and not byName[z.name] then
          byName[z.name] = k
        end
      end
    end
    local k = byName[nm]
    l = k and bossesOf(k) or nil
    if l then return k, fl, l end
  end
  return nil
end

-- A boss's creature page (review 2026-12-13: links of kind "boss" opened no page). The boss data (KoboldDB_Maps) carries
-- the game's ENCOUNTER numbers, not creature ids, so the creature is found by the boss's exact name among the
-- creatures of the Quests part (with their spawn maps) and of the Compendium part; several of one name: the one that
-- spawns on the dungeon's map; still several, or none: nil, and the boss is plain text. Found once per name, kept.
WikiMap.npcOf = {}
local function nameOfRec(str)
  if type(str) ~= "string" then return nil end
  local a, b = str:find("^%[%d+'")
  if not a then return nil end
  local len = tonumber(str:sub(2, b - 1))
  return len and str:sub(b + 1, b + len) or nil
end
local function scanNames(want)
  local K = kdb()
  local raw = isTable(K) and K.raw or nil
  local tabs = {}
  local q = isTable(raw) and raw.quests or nil
  if isTable(q) then tabs[#tabs + 1] = { t = q.npcs, q = true } tabs[#tabs + 1] = { t = q.npcsH, q = true } end
  local c = isTable(raw) and raw.compendium or nil
  if isTable(c) then tabs[#tabs + 1] = { t = c.creature } end
  local found = {}
  for _, tb in ipairs(tabs) do
    if isTable(tb.t) then
      for id, str in pairs(tb.t) do
        local n = nameOfRec(str)
        if n and want[n] and type(id) == "number" then
          local l = found[n] or {}
          if not l[id] then l[id] = { q = tb.q, str = str } end
          found[n] = l
        end
      end
    end
  end
  return found
end
-- where a candidate is known to stand: "on" one of the dungeon's maps, "elsewhere" (known places, none of them the
-- dungeon's), or nil (no place known). The Quests part's spawns, else the Compendium part's creature record's map.
-- maps.door (optional): the map the dungeon's door is on: "door", a lesser "on" (sources that place an instance's
-- creature at its door: Fel Ancient 246003 of City of Dalaran in Alterac Mountains)
local function standsOn(id, maps, fromQuests)
  local DB = NS.DB
  local door = tonumber(maps.door)
  local rec = fromQuests and isTable(DB) and isFn(DB.npc) and select(2, pcall(DB.npc, id)) or nil
  local sp = isTable(rec) and rec.spawns or nil
  if isTable(sp) and next(sp) ~= nil then
    for _, m in ipairs(maps) do if sp[m] then return "on" end end
    if door and sp[door] then return "door" end
    return "elsewhere"
  end
  if not fromQuests then
    local C = kcall("part", "Compendium")
    local cr = isTable(C) and isFn(C.creature) and select(2, pcall(C.creature, id)) or nil
    local m = isTable(cr) and tonumber(cr.map) or nil
    if m then
      for _, x in ipairs(maps) do if x == m then return "on" end end
      if door and m == door then return "door" end
      return "elsewhere"
    end
  end
  return nil
end
WikiMap.standsOn = standsOn
-- The database's own tie (M1-046 fix round): KoboldDB.Compendium.bossNpc(encounter) -> creature id | nil, asked
-- first when the part has it (type()-checked, pcall). A creature the Compendium calls not in Forever is not taken.
local function tiedNpc(enc)
  local K = kdb()
  local C = isTable(K) and (isTable(K.Compendium) and K.Compendium or kcall("part", "Compendium")) or nil
  local fn = isTable(C) and C.bossNpc or nil
  if not isFn(fn) then return nil end
  for _, e in ipairs(isTable(enc) and enc or { enc }) do
    local ok, id = pcall(fn, tonumber(e) or e)
    id = ok and tonumber(id) or nil
    if id then
      local W = NS.Wiki
      local hid = isTable(W) and isFn(W.hidden) and select(2, pcall(W.hidden, "creature", id)) or false
      if hid ~= true then return id end
    end
  end
  return nil
end
WikiMap.tiedNpc = tiedNpc
-- names: the boss names wanted together (one scan for a dungeon's list); maps: the dungeon's map ids; encs (optional,
-- M1-046 fix round): { [name] = encounter number | { numbers } }: the database's tie is asked first (tiedNpc). Then
-- the exact name: a creature known to stand on the dungeon's map before any other; one known to stand only
-- elsewhere is never taken (City of Dalaran's Mana Elemental is not the world's 240352); two or more left: nil.
function WikiMap.bossNpcs(names, maps, encs)
  local tag = "|" .. tostring(isTable(maps) and maps[1] or "")       -- kept per name and dungeon
  local want, any = {}, false
  for _, n in ipairs(names) do
    if type(n) == "string" and WikiMap.npcOf[n .. tag] == nil then want[n], any = true, true end
  end
  if any then
    local found = scanNames(want)
    for n in pairs(want) do
      local l = found[n]
      local ids = {}
      for id in pairs(l or {}) do ids[#ids + 1] = id end
      table.sort(ids)
      local on, door, unknown = {}, {}, {}
      for _, id in ipairs(ids) do
        local w = standsOn(id, maps or {}, l[id].q)
        if w == "on" then on[#on + 1] = id elseif w == "door" then door[#door + 1] = id
        elseif w == nil then unknown[#unknown + 1] = id end
      end
      local pick = false
      if #on == 1 then pick = on[1]
      elseif #on == 0 and #door == 1 then pick = door[1]
      elseif #on == 0 and #door == 0 and #unknown == 1 then pick = unknown[1] end
      WikiMap.npcOf[n .. tag] = pick
    end
  end
  local out = {}
  for _, n in ipairs(names) do
    out[n] = (isTable(encs) and encs[n] ~= nil and tiedNpc(encs[n])) or WikiMap.npcOf[n .. tag] or nil
  end
  return out
end
function WikiMap.bossNpc(name, maps, enc)
  return WikiMap.bossNpcs({ name }, maps, enc ~= nil and { [name] = enc } or nil)[name]
end

-- The dungeon's maps for the resolver, built as the dungeon page builds them (WikiDungeon.lua resolveNpcs; M1-045 fix
-- round: the panel and the page must resolve a boss the same way, and the resolver keeps its answers per name and
-- first map): the zone number, the instance's map, its painted floors' map ids, the door's map as `door`.
function WikiMap.dungeonMaps(key)
  local maps = {}
  local WDg = NS.WikiDungeon
  local rec
  if isTable(WDg) and isFn(WDg.instances) then
    local ok, I = pcall(WDg.instances)
    rec = ok and isTable(I) and isTable(I.byKey) and I.byKey[key] or nil
  end
  if not isTable(rec) then
    local n = tonumber(tostring(key):match("^[md](%d+)$"))
    if n then maps[1] = n end
    return maps
  end
  if rec.zoneNo then maps[#maps + 1] = rec.zoneNo end
  if rec.map and rec.map ~= rec.zoneNo then maps[#maps + 1] = rec.map end
  local DB = NS.DB
  local fr
  if rec.map and isTable(DB) and isFn(DB.dungeonFloors) then
    local ok, r = pcall(DB.dungeonFloors, rec.map)
    fr = ok and r or nil
  end
  local seen = {}
  for _, m in ipairs(maps) do seen[m] = true end
  for _, f in ipairs(isTable(fr) and isTable(fr.floors) and fr.floors or {}) do
    local u = isTable(f) and tonumber(f.ui) or nil
    if u and not seen[u] then seen[u] = true maps[#maps + 1] = u end
  end
  maps.door = isTable(rec.entrance) and rec.entrance.map or nil
  return maps
end

-- the creatures of a dungeon's boss rows (Dungeon.bossList's rows): the encounter numbers handed in, so the database's
-- tie (KoboldDB.Compendium.bossNpc) is asked first, as on the dungeon page. -> { [boss name] = creature id }
function WikiMap.bossCreatures(key, rows)
  local names, encs = {}, {}
  for _, r in ipairs(isTable(rows) and rows or {}) do
    if type(r.name) == "string" then
      names[#names + 1] = r.name
      encs[r.name] = isTable(r.ids) and r.ids or r.id
    end
  end
  if #names == 0 then return {} end
  return WikiMap.bossNpcs(names, WikiMap.dungeonMaps(key), encs)
end

-- -> the panel's model for the map shown. Plain data; a line is { head = text } or { text, link = { kind, id },
-- note, dim }. A page kind nobody registered yet opens the Compendium's placeholder: the links are already right.
function WikiMap.summary(id, env)
  id = num(id)
  local kind, key = WikiMap.kindOf(id)
  local info = id and mapInfo(id) or nil
  local title = tostring(field(info, "name") or (key and isTable(kcall("zone", key)) and kcall("zone", key).name) or "The map")
  local s = { id = id, kind = kind, key = key, title = title, crumbs = WikiMap.crumbs(id), lines = {}, noArt = id ~= nil and not hasArt(id) }
  local L = s.lines
  local function head(t) L[#L + 1] = { head = t } end
  local function line(t, link, note, dim) L[#L + 1] = { text = t, link = link, note = note, dim = dim } end
  -- a dungeon or raid, or a floor of one: the list is the whole dungeon's (WikiMap.dungeonOf), numbered in the game's
  -- order as the marks are; with the floor known, the bosses of the floor shown come first, under their own heading
  local dkey, dfloor, list
  if kind == "dungeon" or kind == "raid" then
    dkey, dfloor, list = WikiMap.dungeonOf(id)
    local z = dkey and kcall("zone", dkey) or nil
    if isTable(z) and (z.kind == "dungeon" or z.kind == "raid") then kind = z.kind s.kind = kind end
    s.dungeon, s.floor = dkey, dfloor
  end
  local which = kind == "raid" and "Bosses of the raid" or "Bosses of the dungeon"
  if (kind == "dungeon" or kind == "raid") and (closed(key) or closed(dkey)) then
    s.closed, s.bosses = true, 0
    head(which)
    line("Not known to be in WoW Forever: no boss list.", nil, nil, true)
    return s
  end
  if kind == "dungeon" or kind == "raid" then
    local D = NS.Dungeon
    s.orderOf = {}
    if list then
      -- the encounter numbers and the dungeon's maps as the dungeon page hands them (M1-045 fix round)
      local npcs = WikiMap.bossCreatures(dkey, list.rows)
      s.npcOf = npcs
      local fit = isTable(D) and isFn(D.floorFit) and select(2, pcall(D.floorFit, dkey)) or nil
      s.floors = isTable(fit) and num(fit.n) or nil
      local split = dfloor and s.floors and s.floors > 1
      local function onFloor(r)
        if not isTable(r.floors) then return false end
        for _, f in ipairs(r.floors) do if f == dfloor then return true end end
        return false
      end
      local function add(r)
        for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do s.orderOf[e] = r.order end
        local npc = npcs[r.name]
        line(tostring(r.order) .. ". " .. tostring(r.name), npc and { kind = "creature", id = npc } or nil, r.note, r.dim)
      end
      if split then
        local here, other = {}, {}
        for _, r in ipairs(list.rows) do
          if onFloor(r) then here[#here + 1] = r else other[#other + 1] = r end
        end
        head(which .. ": floor " .. dfloor)
        if #here == 0 then line("None placed on this floor.", nil, nil, true) end
        for _, r in ipairs(here) do add(r) end
        if #other > 0 then
          head("Other floors")
          for _, r in ipairs(other) do add(r) end
        end
      else
        head(which)
        for _, r in ipairs(list.rows) do add(r) end
      end
      s.bosses, s.shownFloor = #list.rows, split and dfloor or nil
    else
      head(which)
      line("No boss list for this map in Candle's data.", nil, nil, true)
      s.bosses = 0
    end
    if s.floors and s.floors > 1 then
      local parts = {}
      for i = 1, s.floors do parts[i] = tostring(i) end
      head("Floors")
      line("Floors " .. table.concat(parts, ", "), nil, dfloor and ("shown: floor " .. dfloor) or "shown: floor not known", true)
    end
    if s.noArt then line("The game's map has no picture of this place.", nil, nil, true) end
    return s
  end
  if kind == "zone" then
    local q = questTotal(key, env)
    head("Quests")
    if q then line(q .. " quests in this zone", key and { kind = "place", id = id } or nil)
    else line("Candle has no quests for this map.", nil, nil, true) end
    local fps = kcall("flightPoints", id)
    head("Flight points")
    if isTable(fps) and #fps > 0 then
      for _, f in ipairs(fps) do
        line(tostring(f.name or ("flight point " .. tostring(f.id))), { kind = "flight", id = f.id },
          (num(f.x) and num(f.y)) and string.format("%.1f, %.1f", f.x, f.y) or nil)
      end
    else line("None on this map.", nil, nil, true) end
    local ins = entrancesOn(id)
    if #ins > 0 then
      head("Dungeons and raids")
      for _, e in ipairs(ins) do line(e.name, { kind = "dungeon", id = e.key }, e.kind == "raid" and "raid" or nil) end
    end
    local hubs = kcall("hubs")
    local here = isTable(hubs) and hubs[id] or nil
    if isTable(here) and #here > 0 then
      head("Places")
      local seen, n = {}, 0
      for _, h in ipairs(here) do
        local t = isTable(h) and h[3] or nil
        if type(t) == "string" and t ~= "" and not seen[t] and n < 12 then
          seen[t], n = true, n + 1
          line(t, nil, (num(h[1]) and num(h[2])) and string.format("%.0f, %.0f", h[1], h[2]) or nil)
        end
      end
    end
    return s
  end
  head(kind == "continent" and "A continent" or "The map")
  line("Pick a zone on the map: this panel then lists its quests, flight points, dungeons and places.", nil, nil, true)
  return s
end

---------------------------------------------------------------------------------------------------------------
-- "Show on map" and the info box's thumbnail
---------------------------------------------------------------------------------------------------------------

-- a spec's map id: spec.map, a zone key "m<id>", else a zone name looked up in Candle's zones (first match)
local nameIndex
function WikiMap.resolve(spec)
  if not isTable(spec) then return nil end
  local id = num(spec.map)
  if id then return id, "m" .. id end
  local z = spec.zoneKey or spec.zone
  if type(z) == "string" then
    local n = tonumber(z:match("^m(%d+)$"))
    if n then return n, z end
    if not nameIndex then
      nameIndex = {}
      local keys = kcall("zones")
      for _, k in ipairs(isTable(keys) and keys or {}) do
        local rec = kcall("zone", k)
        local nm = isTable(rec) and type(rec.name) == "string" and rec.name:lower() or nil
        if nm and not nameIndex[nm] then nameIndex[nm] = { map = num(rec.map) or tonumber(k:match("^m(%d+)$")), key = k } end
      end
    end
    local hit = nameIndex[z:lower()]
    if hit then return hit.map, hit.key end
  end
  return nil
end

-- "Show on map" since slice S23 of the one-window plan (2026-12-13; notes/hub-showonmap.md): OUR map. Candle's own
-- window opens on the place's zone, zoomed about the spot, and the spot is marked. Nothing here opens the game's map
-- or turns it: no game call at all (our frames only, through NS.Window). None of it has been seen in game.

-- What a spec asks for, as the hub's contract takes it (Hub.showOnMap, as corrected by the plan's review, MF1):
-- { zone = the zone key, map = the map number, x, y (the data's units, 0..100), floor, label }, and for our own chat
-- lines name (the zone's own name). WikiMap.resolve answers two values, id and key, not this table.
-- The zone keys of the data have three forms (counted 2026-12-13: 81 "m<map number>", 12 "d<number>", 29
-- "s<number>"). The "d" ones are the dungeons and raids new in Forever (and the Deeprun Tram): a zone record and a
-- map of Candle's own, but NO map number, so WikiMap.resolve (map numbers and names) does not know them. A key
-- that has a zone record is therefore taken as it is, with map = nil (review of S23, must-fix 1: the dungeon page's
-- own map hands in zone = "d16554"). An "s" key (a quest category) has a record and no map: the window opens on it
-- and the chat line says there is no map to draw.
-- -> nil when the spec names no map and no zone of ours
function WikiMap.target(spec)
  if not isTable(spec) then return nil end
  local id, key = WikiMap.resolve(spec)
  local rec
  if type(key) ~= "string" then
    id, key = nil, nil
    for i = 1, 2 do
      local z = (i == 1) and spec.zoneKey or spec.zone
      if key == nil and type(z) == "string" and z ~= "" then
        local r = kcall("zone", z)
        if isTable(r) then key, rec = z, r end
      end
    end
    if not key then return nil end
    id = num(rec.map)
  end
  rec = rec or kcall("zone", key)
  local name = isTable(rec) and type(rec.name) == "string" and rec.name or nil
  if not name and type(spec.zone) == "string" and spec.zone ~= key and not spec.zone:match("^m%d+$") then name = spec.zone end
  if not name and type(spec.label) == "string" and spec.label ~= "" then name = spec.label end
  return { map = id, zone = key, x = num(spec.x), y = num(spec.y), floor = spec.floor,
    layer = type(spec.layer) == "string" and spec.layer or nil,
    label = type(spec.label) == "string" and spec.label or nil, name = name or (id and ("map " .. id)) or key }
end

-- The spot on Candle's map: a layer of the window's layer host (NS.Window.mapLayer; People.lua and Dungeon.lua draw
-- through the same host), in the small map's colours (red, edged pale). A hollow square AROUND the place, not a dot
-- on it: a quest giver's own mark stands on the very spot and must stay readable, and the layer takes no mouse, so
-- that mark keeps its click. It shows while the window's map shows the spot's zone, and is forgotten when the map
-- is turned to another zone (the plan's Revision 2: "until the zone changes or the window hides"; going back to the
-- zone does not bring it back) and when the window closes through NS.Window.toggle(false), which is the only close
-- that tells Win.onShown's listeners (every close of today ends there).
-- level: above the quest marks, under the character; box: the square's side; line: the red line; edge: the pale edge
WikiMap.SPOT = { key = "wikiSpot", level = 205, box = 38, line = 2, edge = 1 }
local spot = { at = nil, ui = nil, host = nil, shown = false }

-- four rects along the sides of box, `inset` in from its edge, `thick` wide
local function squareOf(box, colour, sub, inset, thick)
  local Sk = K()
  for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local r = Sk.rect(box, colour, "OVERLAY", sub)
    local a = (side == "BOTTOM" and "BOTTOMLEFT") or (side == "RIGHT" and "TOPRIGHT") or "TOPLEFT"
    local b = (side == "TOP" and "TOPRIGHT") or (side == "LEFT" and "BOTTOMLEFT") or "BOTTOMRIGHT"
    local function off(corner)
      return corner:find("LEFT") and inset or -inset, corner:find("TOP") and -inset or inset
    end
    local ax, ay = off(a)
    local bx, by = off(b)
    call(r, "SetPoint", a, box, a, ax, ay)
    call(r, "SetPoint", b, box, b, bx, by)
    if side == "TOP" or side == "BOTTOM" then call(r, "SetHeight", thick) else call(r, "SetWidth", thick) end
  end
end

local function spotPlace(holder, ctx)
  local u, s = spot.ui, spot.at
  spot.shown = false
  if not u then return 0 end
  local px, py
  if s and isTable(ctx) then
    local here = ctx.zoneKey == s.zone or (s.map ~= nil and ctx.mapID == s.map)
    if not here and (ctx.zoneKey ~= nil or ctx.mapID ~= nil) then
      spot.at, s = nil, nil                    -- the map shows another zone: the spot is forgotten
    elseif here and not ctx.art and isFn(ctx.toPixel) then
      local ok, a, b = pcall(ctx.toPixel, s.x, s.y)
      if ok and num(a) and num(b) then px, py = a, b end
    end
  end
  if not px then call(u.box, "Hide") return 0 end
  call(u.box, "ClearAllPoints")
  call(u.box, "SetPoint", "CENTER", holder, "TOPLEFT", px, -py)
  call(u.box, "Show")
  spot.shown = true
  return 1
end

-- the layer, registered once with the window that is loaded -> true when there is a layer host to draw on
local function spotHost()
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.mapLayer)) then return false end
  if spot.host == Win then return true end
  local Z = WikiMap.SPOT
  local ok, res = pcall(Win.mapLayer, { key = Z.key, level = Z.level,
    build = function(holder)
      local box = CreateFrame("Frame", nil, holder)
      call(box, "SetSize", Z.box, Z.box)
      call(box, "EnableMouse", false)          -- the marks under it keep their clicks and tooltips
      squareOf(box, C().pgOnAccent, 6, 0, Z.line + 2 * Z.edge)
      squareOf(box, C().pgRed, 7, Z.edge, Z.line)
      call(box, "Hide")
      spot.ui = { box = box }
    end,
    place = spotPlace,
    hide = function() spot.shown = false end })
  if not (ok and res) then return false end
  spot.host = Win
  -- A side page's square belongs to its selection. A full page's square remains
  -- independent and keeps the original zone / window lifetime.
  local H = NS.Hub
  if isTable(H) and isFn(H.listen) and isFn(H.selected) then
    H.listen(function(why)
      if why == "pick" and spot.at and spot.at.owner and spot.at.owner ~= H.selected() then
        spot.at, spot.shown = nil, false
        if isFn(Win.layerDirty) then Win.layerDirty(Z.key) end
      end
    end)
  end
  if isFn(Win.onShown) then
    pcall(Win.onShown, function(on) if not on then spot.at, spot.shown = nil, false end end)
  end
  return true
end

-- marks the target's spot on Candle's map (nil x or y: the mark is cleared) -> marked, mapShown (nil: not known, the
-- window has no layer host). Read straight after the open: the window paints its map as it opens.
local function markSpot(target, owner)
  spot.at, spot.shown = nil, false
  if not spotHost() then return false, nil end
  local Win = NS.Window
  local x, y = num(target.x), num(target.y)
  if x and y then
    -- the units as the window reads them when it zooms (Window.lua, zoomAt): the data's 0..100 when the place has a
    -- map number or a value is above 1, else 0..1 (only a zone without a map number can hand that in)
    if target.map ~= nil or x > 1 or y > 1 then x, y = x / 100, y / 100 end
    if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      spot.at = { zone = target.zone, map = target.map, x = x, y = y, name = target.name, owner = owner }
    end
  end
  if isFn(Win.layerDirty) then pcall(Win.layerDirty, WikiMap.SPOT.key) end
  local okC, ctx = false, nil
  if isFn(Win.layerCtx) then okC, ctx = pcall(Win.layerCtx) end
  local mapShown = okC and isTable(ctx)
  local marked = false
  if spot.at and mapShown and not ctx.art and isFn(ctx.toPixel)
    and (ctx.zoneKey == target.zone or (target.map ~= nil and ctx.mapID == target.map)) then
    local okP, px = pcall(ctx.toPixel, spot.at.x, spot.at.y)
    marked = okP and num(px) ~= nil
  end
  return marked, mapShown
end

-- -> the place marked ({ zone, map, x, y (0..1), name }) | nil, whether the mark is drawn now, and the mark's own
-- frame { box } once the layer is built (the tests read where it is put)
function WikiMap.spot() return spot.at, spot.shown == true, spot.ui end

-- Candle's own window on the target's zone, about its spot. The hub when its file is loaded (Hub.showOnMap: the
-- window's zone view and, with the hub on, the one history moved to the map); when it is absent, or does not open
-- it, the window's own NS.Window.openZone (x and y with their map: read as the data's 0..100). The window answers
-- false for a map no zone record of ours names (Deadwind Pass, a continent): why says so, for the chat line.
-- -> ok, why
function WikiMap.ours(target)
  if not (isTable(target) and type(target.zone) == "string") then return false, "no map" end
  local Hub, Win = NS.Hub, NS.Window
  local why = "Candle's window is not loaded"
  if isTable(Hub) and isFn(Hub.showOnMap) then
    local ok, res, said = pcall(Hub.showOnMap, target)
    if ok and res == true then return true, "the hub" end
    if not ok then caught("Show on map (the hub)", res) end
    why = ok and tostring(said or "the hub did not open it") or "the hub raised an error"
  end
  if isTable(Win) and isFn(Win.openZone) then
    local at = (target.x and target.y) and { x = target.x, y = target.y, map = target.map } or nil
    local ok, res = pcall(Win.openZone, target.zone, at)
    if ok and res == true then return true, "the window" end
    if not ok then caught("Show on map (the window)", res) why = "the window raised an error"
    else why = "Candle has no map to open for " .. tostring(target.name or target.label or target.zone) end
  end
  return false, why
end

-- -> true while the Compendium has a frame of its own that is not Candle's window: with S07's facade, the hub off
function WikiMap.twoWindows()
  local Cp, Win = NS.Compendium, NS.Window
  if not (isTable(Cp) and isFn(Cp.frame)) then return false end
  local okC, cf = pcall(Cp.frame)
  if not okC or cf == nil then return false end
  local okW, wf = false, nil
  if isTable(Win) and isFn(Win.frame) then okW, wf = pcall(Win.frame) end
  return not (okW and wf == cf)
end

-- The hub on: the old Compendium frame, open from before the hub went on, steps aside (NS.Compendium.hideOld, a no-op
-- when nothing is shown). -> true when it hid it
function WikiMap.hideOld()
  local Hub, Cp = NS.Hub, NS.Compendium
  if not (isTable(Hub) and isFn(Hub.on) and isTable(Cp) and isFn(Cp.hideOld)) then return false end
  local okOn, on = pcall(Hub.on)
  if not (okOn and on == true) then return false end
  local ok, hid = pcall(Cp.hideOld)
  if not ok then caught("Show on map (the old Compendium)", hid) return false end
  return hid == true
end

-- spec: a page's map spec. The game's map is never opened here. spec.layer (a gathering profession's nodes, M1-045) is
-- handed on to Hub.showOnMap, which hands it to HubPicks.showLayer (S13): the dots' home is our map.
local function liveMap()
  if NS.Hub and isFn(NS.Hub.liveMap) then return NS.Hub.liveMap() end
  return (NS.Hub and isFn(NS.Hub.showOnMap)) or (NS.Window and isFn(NS.Window.openZone))
end

function WikiMap.show(spec, owner)
  if not liveMap() then return false end
  spec = isTable(spec) and spec or {}
  local L = WikiMap.log
  local function say(text) if isFn(NS.print) then NS.print("Show on map: " .. text) end end
  L.shows = L.shows + 1
  local target = WikiMap.target(spec)
  if not target then
    L.showLast = "no map known: nothing opened"
    say("no map is known for " .. tostring(spec.label or spec.zone or "this place") .. ".")
    return false
  end
  local name = tostring(target.name)
  local ok, why = WikiMap.ours(target)
  if not ok then
    -- not opened (no map of ours for the place): said in chat; the Compendium stays open, the game's map stays shut
    L.showLast = "not opened: " .. tostring(why)
    say(tostring(why) .. ".")
    return false
  end
  -- Use the selected floor only when the thumbnail and the open map
  -- actually use the same artwork. Alternate picture sets can differ.
  local state = NS.Window and NS.Window.state
  local floor = num(spec.floor)
  if isTable(spec.art) and spec.art.art and floor and floor >= 1 and state and isFn(state.artNow) and isFn(state.setFloor) then
    local art = state:artNow()
    if art and art.art == spec.art.art and art.zoneKey == target.zone and art.n >= floor then
      state:setFloor(floor)
    end
  end
  -- The hub off: the Compendium is a window of its own (strata DIALOG) and would cover Candle's window, so it steps
  -- aside. The hub on: Compendium.frame() IS Candle's window (S07's facade), so twoWindows() is false; the old frame,
  -- if it was open when the hub went on, is hidden by Compendium.hideOld() (review of S10, Should 1).
  if WikiMap.twoWindows() and isFn(NS.Compendium.toggle) then pcall(NS.Compendium.toggle, false) end
  WikiMap.hideOld()
  local marked, mapShown = markSpot(target, owner)
  local at = (target.x and target.y) and string.format(" at %.1f, %.1f", target.x, target.y) or ""
  L.showLast = "Candle's map (" .. tostring(why) .. "): " .. target.zone .. at .. (marked and ", marked" or ", not marked")
  if marked then return true end
  -- what could not be shown is said, once, in chat
  if mapShown == false then
    say("Candle has no map of " .. name .. " to draw" .. (at ~= "" and (" (the place is" .. at .. ")") or "") .. "; its zone is opened.")
  elseif at ~= "" then
    say(name .. at .. (mapShown and ": the spot could not be marked on Candle's map." or "."))
  elseif mapShown and not (isTable(spec.art) or isTable(spec.marks)) then
    say(name .. ": no spot is known, the whole map is shown.")
  end
  return true
end

-- Embedded book maps keep only choices on the visit. Rows, links and points
-- come from the rebuilt page. Outdoor x/y are percentages, art marks fractions.
function WikiMap.validPoint(x, y, scale)
  return num(x) and num(y) and x >= 0 and y >= 0 and x <= scale and y <= scale
end

-- The acquisition table is the selector for this map. Its marks are the
-- selected holder's positions only, never the instance's boss index.
function WikiMap.itemSource(row, choice)
  local map, loc = row.map, row.location
  if not map then return end
  local instance = loc.instances[map]
  local spec = { label = row.zone, zone = instance or "m" .. map, marks = {},
    embed = { source = true, zoom = 1 } }
  if instance then
    spec.link = { kind = "dungeon", id = instance }
    local d = NS.Dungeon
    local info = d and d.artFor and d.artFor(instance)
    if info then
      local n = info.floors or 1
      local floor = choice and choice.key == row.key and choice.map == map and choice.floor
        or (loc.floors and loc.floors[map]) or 1
      if floor < 1 or floor > n then floor = 1 end
      spec.floor, spec.art = floor, d.artMap(info.key, floor, instance)
      if n > 1 then
        spec.options = {}
        for i = 1, n do
          spec.options[i] = { key = i, label = (info.fallback and i == n) and "Minimap" or ("Floor " .. i) }
        end
      end
    end
  else
    spec.map, spec.link = map, { kind = "place", id = map }
    local cap = NS.HubPicks.cap()
    for _, p in ipairs(loc.spawns[map] or {}) do
      if NS.Model.goodSpot(p) then
        if #spec.marks < cap then
          spec.marks[#spec.marks+1] = { x = p[1] / 100, y = p[2] / 100, active = true, text = "" }
        else spec.extra = (spec.extra or 0) + 1 end
      end
    end
  end
  return spec
end

-- (M1-192) A gathered material's nodes in one zone, for the page's own small map: the zone's map as an item's source
-- gets it (WikiMap.itemSource: the place link, a dungeon's floors), marked with the zone's distinct recorded places
-- when `on`, with none when the player hid them or none is known. z: a zone row of WikiItem's "Where to gather"
-- ({ map, name, points = { { x, y } 0..100 }, source }). Every recorded place of the zone is marked: the page's own
-- map is not a map layer and does not take the layers' cap. WikiMap.NODE_MARKS is only a net far above what the data
-- holds (371 places in the fullest zone on the data of 2026-12-16; wikiitem_test.lua fails when a zone passes the
-- net): past it the marks are an even spread over the zone's places and the rest are counted in spec.extra.
-- ink: the palette colour of the marks (the hub's own for the kind of node), gold without.
WikiMap.NODE_MARKS = 600
function WikiMap.itemNodes(z, on, choice, ink)
  local spec = WikiMap.itemSource(z.source, choice)
  if not spec then return nil end
  spec.label = z.name
  spec.marks, spec.extra = {}, nil
  if on and spec.map then
    local n, cap = #z.points, WikiMap.NODE_MARKS
    local shown = math.min(n, cap)
    for i = 1, shown do
      local p = z.points[n > cap and (1 + math.floor((i - 1) * n / cap)) or i]
      spec.marks[i] = { x = p[1] / 100, y = p[2] / 100, active = true, text = "", ink = ink }
    end
    if n > shown then spec.extra = n - shown end
  end
  return spec
end

-- (M1-192) The enlarged view: Candle's own map at the zone, and the same places as the hub's one pick (HubPicks draws
-- its dots, the shelf's line names it). Hidden nodes stay hidden there. Back returns to the page as it was left.
-- Only with the hub on: the places are the hub's pick, and without it the map would open bare (WikiMap.canShowNodes).
-- g: WikiItem's gather record ({ item, name, kind }). -> true when the map was opened
function WikiMap.canShowNodes()
  local H = NS.Hub
  return liveMap() == true and isTable(H) and isFn(H.on) and H.on() == true and isFn(H.select)
end
function WikiMap.showNodes(z, g, on)
  if not WikiMap.canShowNodes() or not tonumber(z.map) then return false end
  local zone = "m" .. tostring(z.map)
  if not WikiMap.show({ map = z.map, zone = zone, label = z.name, marks = {} }) then return false end
  if on ~= false then
    NS.Hub.select({ kind = "layer", id = "item:" .. tostring(g.item) .. "@" .. zone, name = g.name, inkKind = g.kind,
      nodes = #z.points, at = { zone = zone, points = z.points }, link = { kind = "item", id = g.item } })
  end
  return true
end

function WikiMap.embed(spec, rows, picks, title)
  local choice = picks.mapChoice or {}
  local group = choice.group
  local view = { zoom = tonumber(picks.mapZoom) or 1, rows = {}, title = title, door = choice.door,
    visit = NS.Wiki.visit(), floor = spec.floor, inside = choice.id }
  spec.embed = view
  local first, match
  for i, r in ipairs(rows) do
    r.number = r.number or i
    if r.id == choice.id then match = r end
    if not first and ((spec.floor and r.floor == spec.floor)
        or (not spec.floor and WikiMap.validPoint(r.x, r.y, 100))) then first = r end
    if group and group[r.id] then view.rows[#view.rows + 1] = r end
  end
  if #view.rows > 1 then
    local ids = {}
    for i, r in ipairs(view.rows) do ids[i] = r.id end
    view.group, view.groupKey = true, table.concat(ids, "\001")
  else view.rows = rows end
  if spec.atlas then
    view.atlas = true
    -- The atlas only highlights a visited zone or the player's own zone.
    if match and (not view.group or group[match.id]) then view.selected = match end
  elseif not choice.door and not view.group then view.selected = match or first or (not spec.floor and rows[1]) end
  local selected = view.selected
  if view.group then view.cx, view.cy = choice.cx, choice.cy end
  local marks = {}
  if spec.art then
    for _, mark in ipairs(spec.marks or {}) do
      local r = rows[mark.text]
      if r and WikiMap.validPoint(mark.x, mark.y, 1) then
        marks[#marks + 1] = { x = mark.x, y = mark.y, id = r.id, text = r.number, unsure = mark.unsure, name = r.name }
      end
    end
  elseif spec.map and not choice.door then
    for _, r in ipairs(rows) do
      if WikiMap.validPoint(r.x, r.y, 100) then
        marks[#marks + 1] = { x = r.x / 100, y = r.y / 100, id = r.id, text = r.number, name = r.name, tip = r.tip }
      end
    end
  end
  for _, mark in ipairs(marks) do
    if selected and selected.id == mark.id then
      mark.active = true
      view.cx, view.cy = mark.x, mark.y
    end
  end
  -- A solitary landmark or door supplies a point even without a selected row.
  if not WikiMap.validPoint(view.cx, view.cy, 1) and WikiMap.validPoint(spec.x, spec.y, 100) then
    view.cx, view.cy = spec.x / 100, spec.y / 100
  end
  spec.marks = marks
  local S = { { kind = "map", map = spec } }
  local facts = {}
  if selected then
    facts[1] = { label = tostring(selected.number), value = selected.name, link = selected.link }
    facts[2] = { "Location", selected.where }
  elseif choice.door then
    facts[1] = { label = "Entrance", value = spec.zone, link = { kind = "place", id = spec.map } }
    facts[2] = { "At", view.cx and string.format("%.1f, %.1f", spec.x, spec.y) or nil }
  end
  if #facts > 0 then S[2] = { kind = "facts", facts = { facts } }
  elseif view.group then S[2] = { kind = "text", text = "Select one of the numbered locations in the list." } end
  return S, selected
end

-- Test intersections in the current view, after zoom and edge clamping.
-- A group stores member ids, never offsets into a sorted list.
function WikiMap.pinGroups(m, spec, size)
  local v, pins = m:View(), {}
  local half = size / 2
  for _, mk in ipairs(spec.marks) do
    local x, y = m:toView(mk.x, mk.y)
    if x and y then
      x = math.max(half, math.min(v.w - half, x))
      y = math.max(half, math.min(v.h - half, y))
      local pin
      for _, other in ipairs(pins) do
        if math.abs(other.px-x) < size+2 and math.abs(other.py-y) < size+2 then pin = other break end
      end
      if not pin then
        pin = { px = x, py = y, id = mk.id, text = mk.text, group = {}, count = 0,
          unsure = mk.unsure, tip = "" }
        pins[#pins + 1] = pin
      end
      if not pin.group[mk.id] then
        pin.group[mk.id] = true
        pin.count = pin.count + 1
        pin.active = pin.active or mk.active
        if pin.count <= 5 then
          pin.tip = pin.tip .. (pin.count > 1 and "\n" or "") .. mk.text .. ". " .. (mk.tip or mk.name)
            .. (mk.unsure and " (floor uncertain)" or "")
        elseif pin.count == 6 then pin.tip = pin.tip .. "\nClick to see the full list." end
        if pin.count > 1 then pin.text = "+" .. pin.count end
      end
    end
  end
  return pins
end

local thumbs = setmetatable({}, { __mode = "k" })
WikiMap.THUMB = { mark = 9, markN = 14 }
-- -> the thumbnail's record { map, key } | nil (no map id for the spec, or no CandleMap: the placeholder stays)
function WikiMap.thumb(frame, spec)
  if not isTable(frame) or not isTable(NS.Map) or not isFn(rawget(_G, "CreateFrame")) then return nil end
  local id, key = WikiMap.resolve(spec)
  local t = thumbs[frame]
  -- M1-046 (additive): spec.art = an art map (NS.Dungeon.artMap's answer: a dungeon's painted floor or its pieces) is
  -- drawn in place of the map id; spec.marks = { { x, y (0..1 of the art), text, unsure } }: numbered boss marks
  local art = isTable(spec) and isTable(spec.art) and spec.art or nil
  if (not id and not art) or (isTable(spec) and spec.embed and not spec.map and not art) then
    if t then
      t.spec = {}
      call(t.m.frame, "Hide") call(t.btn, "Hide")
      if t.over then call(t.over, "Hide") end
      t.shownMarks, t.pins = 0, {}
    end
    return nil
  end
  local ok, res = pcall(function()
    local Sk = K()
    if not t then
      t = {}
      t.m = NS.Map.create(frame, { why = "thumb" })
      local m = t.m
      call(m.frame, "SetAllPoints", frame)
      call(m.canvas, "EnableMouse", false)
      call(m.canvas, "EnableMouseWheel", false)
      for _, k in ipairs({ "title", "note", "up", "clear", "legend", "empty" }) do if m[k] then call(m[k], "Hide") end end
      m.markers = false
      t.dot = Sk.rect(m.canvas, C().pgRed, "OVERLAY", 7)
      t.ring = Sk.rect(m.canvas, C().pgOnAccent, "OVERLAY", 6)
      t.btn = CreateFrame("Button", nil, frame)
      call(t.btn, "SetAllPoints", frame)
      call(t.btn, "EnableMouse", true)
      -- the coordinates over the map's foot, on a dark band (above the map: the button is a level over it)
      t.band = Sk.rect(t.btn, C().wkWell, "ARTWORK", 0, 0.75)
      call(t.band, "SetPoint", "BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
      call(t.band, "SetPoint", "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
      call(t.band, "SetHeight", 18)
      t.at = Sk.text(t.btn, "pgNote", C().wkText, "OVERLAY")
      call(t.at, "SetJustifyH", "CENTER")
      call(t.at, "SetPoint", "BOTTOM", frame, "BOTTOM", 0, 4)
      if isFn(t.btn.SetScript) then
        -- the click is "Show on map": Candle's own window at the place (never the game's map)
        t.btn:SetScript("OnClick", function()
          if not next(t.spec) then return end
          if t.spec.profile then
            if NS.Wiki.visit() == t.spec.visit then NS.WikiPage.openLink("place", t.spec.map) end
            return
          end
          if t.spec.preview then
            if t.spec.preview == "floor" then
              NS.Wiki.pick("mapChoice", { floor = t.spec.floor })
            elseif t.spec.preview == "door" then
              local last = NS.Wiki.picks().mapChoice or {}
              NS.Wiki.pick("mapChoice", { door = true, floor = last.floor, id = last.id })
            end
            NS.Wiki.setTab("map")
            return
          end
          local okS, err = pcall(WikiMap.show, t.spec)
          if not okS then caught("Show on map (the small map's click)", err) end
        end)
        t.btn:SetScript("OnEnter", function(me)
          pcall(Sk.tipShow, me, { { text = tostring(t.spec and (t.spec.label or t.spec.zone) or "Map") },
            { text = t.spec.profile and "Click to open the zone." or t.spec.preview and "Click to open the Map tab." or "Click: show it on Candle's map.", colour = Sk.C.dim } })
        end)
        t.btn:SetScript("OnLeave", function() pcall(Sk.tipHide) end)
      end
      thumbs[frame] = t
    end
    t.spec = spec
    call(t.band, spec.profile and "Hide" or "Show")
    call(t.at, spec.profile and "Hide" or "Show")
    call(t.btn, "EnableMouse", spec.profile or spec.preview ~= nil or (not spec.embed and liveMap() == true))
    local m = t.m
    local fw, fh = num(get1(frame, "GetWidth")), num(get1(frame, "GetHeight"))
    m:Layout(fw or 240, fh or 160)
    m:Show(art or id, true)
    local view = spec.embed
    local marks = spec.marks or {}
    if view then view.canShow = liveMap() == true and (spec.map or art) ~= nil end
    if (view or spec.preview or spec.profile) and (not m.model or m.model.kind ~= "map" or (art and not m:Art())) then
      call(m.frame, "Hide")
      call(t.btn, (spec.preview or spec.profile) and "Show" or "Hide")
      if t.over then call(t.over, "Hide") end
      t.shownMarks, t.pins = 0, {}
      call(t.at, "SetText", spec.preview == "door" and "Show entrance" or "Open map")
      return nil
    end
    -- Numbered pins replace the continent labels on this thumbnail only.
    if view and view.atlas and m.model.labels then
      m.model.labels = false
      m:paint()
    end
    if view or (m.zoom or 1) > 1 then
      m:SetView(view and view.zoom or 1, view and view.cx or 0.5, view and view.cy or 0.5)
    end
    call(m.canvas, "EnableMouseWheel", false)
    if view and not view.source then marks = WikiMap.pinGroups(m, spec, 24) end
    t.pins = marks
    for _, k in ipairs({ "title", "note", "up", "clear", "legend", "empty" }) do if m[k] then call(m[k], "Hide") end end
    -- the numbered marks (M1-046): a red square with the number, pooled per thumbnail; faint when the floor is unsure
    t.marks = t.marks or {}
    local shownMarks = 0
    if isTable(spec.marks) and #spec.marks > 0 and not t.over then
      -- a frame of ours over the map's canvas (its level above the canvas's): the squares and their numbers
      t.over = CreateFrame("Frame", nil, frame)
      call(t.over, "SetAllPoints", frame)
      call(t.over, "EnableMouse", false)
    end
    if t.over then
      local lv = num(get1(m.canvas, "GetFrameLevel")) or num(get1(frame, "GetFrameLevel")) or 1
      call(t.over, "SetFrameLevel", lv + 5)
      call(t.over, "Show")
    end
    -- A creature's spawn cloud needs small points. Draw the chosen one
    -- last so a dense cluster cannot cover it.
    if spec.profile then
      local pts, chosen = {}
      for _, mk in ipairs(marks) do
        if mk.id == spec.point then chosen = mk else pts[#pts + 1] = mk end
      end
      if chosen then pts[#pts + 1] = chosen end
      marks = pts
    end
    for i, mk in ipairs(marks) do
      local mx, my = num(mk.x), num(mk.y)
      local vx, vy = mk.px, mk.py
      if mx and my then vx, vy = m:toView(mx, my) end
      if vx and vy then
        local v = m:View()
        local r = t.marks[i]
        if not r then
          r = { sq = Sk.rect(t.over, C().pgRed, "ARTWORK", 2), fs = Sk.text(t.over, "pgNote", C().wkText, "OVERLAY") }
          call(r.fs, "SetJustifyH", "CENTER")
          t.marks[i] = r
        end
        local active = spec.profile and mk.id == spec.point
        local d = spec.profile and (active and 8 or 4) or view and (view.source and (view.mark or 7) or 24) or WikiMap.THUMB.markN
        -- Keep the entire numbered square inside even a small edge room.
        local x, y = v.x + vx, v.y + vy
        if fw and fh then
          x = math.max(d / 2, math.min(fw - d / 2, x))
          y = math.max(d / 2, math.min(fh - d / 2, y))
        end
        Sk.fill(r.sq, spec.profile and (active and C().hubGold or C().pgLink)
          or view and ((mk.ink and C()[mk.ink]) or mk.active and C().hubGold or C().hubPanel2) or C().pgRed)
        -- a mark with no number (an item's source, a gathering node) has nothing to write: its text is left alone,
        -- which is a third of the work of a zone's several hundred places
        local label = spec.profile and "" or tostring(mk.text or i)
        call(r.sq, "ClearAllPoints") call(r.sq, "SetSize", d, d)
        call(r.sq, "SetPoint", "CENTER", m.frame, "TOPLEFT", x, -y)
        if view and view.source then
          if not r.edge then
            r.edge = Sk.rect(t.over, C().wkWell, "ARTWORK", 1)
            call(r.edge, "SetPoint", "TOPLEFT", r.sq, "TOPLEFT", -1, 1)
            call(r.edge, "SetPoint", "BOTTOMRIGHT", r.sq, "BOTTOMRIGHT", 1, -1)
          end
          call(r.edge, "Show")
        elseif r.edge then call(r.edge, "Hide") end
        call(r.sq, "SetAlpha", mk.unsure and 0.55 or 1)
        if label == "" then
          call(r.fs, "Hide")
        else
          Sk.ink(r.fs, view and mk.active and C().wkWell or C().wkText)
          call(r.fs, "ClearAllPoints")
          call(r.fs, "SetPoint", "CENTER", m.frame, "TOPLEFT", x, -y)
          call(r.fs, "SetText", label)
          call(r.fs, "Show")
        end
        call(r.sq, "Show")
        shownMarks = shownMarks + 1
      elseif t.marks[i] then
        if t.marks[i].edge then call(t.marks[i].edge, "Hide") end
        call(t.marks[i].sq, "Hide") call(t.marks[i].fs, "Hide")
      end
    end
    for i = #marks + 1, #t.marks do
      if t.marks[i].edge then call(t.marks[i].edge, "Hide") end
      call(t.marks[i].sq, "Hide") call(t.marks[i].fs, "Hide")
    end
    t.shownMarks = shownMarks
    local x, y = num(spec.x), num(spec.y)
    local nm = tostring(spec.label or spec.zone or "")
    if spec.floor ~= nil then nm = nm .. ", floor " .. tostring(spec.floor) end
    call(t.at, "SetText", (nm ~= "" and (nm .. "  ") or "") .. ((x and y) and string.format("%.1f, %.1f", x, y) or ""))
    if not spec.profile and WikiMap.validPoint(x, y, 100) then
      local vx, vy = m:toView(x / 100, y / 100)
      local v = m:View()
      if vx and vy then
        local d, r = WikiMap.THUMB.mark, WikiMap.THUMB.mark + 4
        vx = math.max(r/2, math.min(v.w - r/2, vx))
        vy = math.max(r/2, math.min(v.h - r/2, vy))
        call(t.ring, "ClearAllPoints") call(t.ring, "SetSize", r, r)
        call(t.ring, "SetPoint", "CENTER", m.frame, "TOPLEFT", v.x + vx, -(v.y + vy))
        -- (M1-191) a hand-in's spot comes with its own colours (the page's, which its key square shares)
        Sk.fill(t.ring, isTable(spec.spotEdge) and spec.spotEdge or C().pgOnAccent)
        Sk.fill(t.dot, isTable(spec.spotInk) and spec.spotInk or C().pgRed)
        call(t.dot, "ClearAllPoints") call(t.dot, "SetSize", d, d)
        call(t.dot, "SetPoint", "CENTER", m.frame, "TOPLEFT", v.x + vx, -(v.y + vy))
        call(t.ring, "Show") call(t.dot, "Show")
      else
        call(t.ring, "Hide") call(t.dot, "Hide")
      end
    else
      call(t.ring, "Hide") call(t.dot, "Hide")
    end
    call(m.frame, "Show")
    call(t.btn, view and "Hide" or "Show")
    return { map = id, key = key, art = art and true or nil, marks = t.shownMarks }
  end)
  WikiMap.log.thumbs = WikiMap.log.thumbs + 1
  if not ok then caught("the info box's map", res) return nil end
  return res
end

function WikiMap.thumbOf(frame) return thumbs[frame] end

function WikiMap.stats()
  local L = WikiMap.log
  return { shows = L.shows, showLast = L.showLast, thumbs = L.thumbs, spot = spot.at, spotShown = spot.shown == true }
end
