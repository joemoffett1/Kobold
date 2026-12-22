-- Kobold's Candle: the facts of the Compendium's place pages (ticket M1-043, notes/wiki-place.md). LOGIC ONLY: no
-- game call, no frame. It reads Kobold DB's parts through their readers (the core: zones, hubs, flight points; the
-- Quests part: zone lists, creatures, quests; the Compendium part when installed: named places, nearest place,
-- gathering nodes, fishing, flight times, the side fix) and answers plain rows. WikiPlace.lua words them.
--
-- The page id of a place (the ONE rule, the same as SearchView's SV.placeId and the links of the creature pages and
-- the map strip): a zone's map number when the data gives it one ("m1422" -> 1422), else the zone key itself
-- ("d2257", "d16597": a dungeon or zone with no map of its own). A town inside a zone is the zone's id with the
-- town's name as the page's variant: ("place", 1413, "The Crossroads").
--
--   PD.idOf(key) -> id                 PD.keyOf(id) -> key, zone (the core's record, else a bare one) | nil
--   PD.dungeonOf(map) -> the dungeon's zone key of a floor's ui map (the Maps part's painted floors) | nil
--   PD.bare(key) -> the record of a map no zone names but something stands on ("m1430") | nil;  PD.record(key)
--   PD.zone(key) -> the zone with its quest lists (the Quests part's)    PD.hidden(key): Model.placeHidden
--   PD.continentOf(key) -> 1415 | 1414 | nil (KoboldDB.mapLand of the zone's map, else of its entrance's map)
--   PD.contZones(cmap) -> { { key, id, name, map, kind } } the zones of a continent (cities included)
--   PD.offZones() -> zones on neither continent that have quests
--   PD.flights(map) -> the flight points standing on a map; PD.fpName(f) "Chillwind Camp"; PD.fpIs(f, name)
--   PD.doors(map) -> { { key, name, kind, x, y } } dungeons, raids and battlegrounds whose door is on the map (closed
--                    content and unconfirmed instances left out)
--   PD.towns(map) -> { { name, marks = { { x, y, how } }, x, y (the middle), hub, place, fps = { f }, placeIds } }
--   PD.town(map, name) -> one of them or nil
--   PD.scan(map) -> the zone's creatures, read in slices: { ready, rows, byId, step(), cancel() } (kept: PD.KEEP)
--   PD.levelIndex() -> { ready, byMap, step() }: the levels of every zone's hostile creatures (the landing's)
--   PD.levels(key [, scan]) -> { lo, hi, how [, quests] } | nil (still reading) | { none = true }: the hostile
--                    creatures' range, else (a city, a small zone, a zone with no map) the quests' (PD.questLevels)
--   PD.NOT_TOWNS     names that are no town ("Under Attack"), with the reason;  PD.onLand(map, x, y) a point on the
--                    map's explored pieces (a name-only creature off them is not listed)
--   PD.nodes(map) -> { { object, kind, name, spawns, items, skill } } | nil (no Compendium part)
--   PD.fishing(map) -> { { item, chance, n } } | nil
--   PD.here(map, town, scan, side) -> { people, monsters, objects, how = "place" | "near" | "none", places = { names } }
--   PD.standing(row, side) -> "foe" | "theirs" | "friend" | "unknown", guessed;  PD.split(rows, side) -> { foe,
--                    theirs, friend, folk, unknown }: who a creature is to the player (the rule above PD.standing)
--   PD.questsBy(ids, zoneKey, supplement) -> starts, limited to home zone
--   PD.flightsFrom(f) -> { { to (a flight point), seconds, flights, cost, yards, through } }
--   PD.free()  everything read let go (the place pages left a while)
--   PD.REFERENCE  false with an older Kobold DB (no reference call or no continents): the atlas says
--                 PD.UPDATE_NEEDED (M1-224)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local PD = NS.WikiPlaceData or {}
NS.WikiPlaceData = PD

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local find, sub, byte, gmatch, floor, min, max = string.find, string.sub, string.byte, string.gmatch, math.floor, math.min, math.max
local match = string.match

local function isTable(x) return type(x) == "table" end
local head          -- the packed-record reader (below)
local function isFn(x) return type(x) == "function" end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}

local function kcall(name, ...)
  local k = KDB()
  local fn = k and k[name]
  if not isFn(fn) then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  return nil
end
local function part(name)
  local k = KDB()
  if not (k and isFn(k.part)) then return nil end
  local ok, p = pcall(k.part, name)
  return (ok and isTable(p)) and p or nil
end
local function pcallOf(p, name, ...)
  local fn = p and p[name]
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, ...)
  return ok and v or nil
end
local function rawOf(partName, name)
  local k = KDB()
  local r = k and isTable(k.raw) and k.raw[partName] or nil
  return isTable(r) and isTable(r[name]) and r[name] or nil
end
local function hiddenOf(kind, id)
  local W = NS.Wiki
  if isTable(W) and isFn(W.hidden) then return W.hidden(kind, id) end
  return false
end

local okRef, ref = false, nil
if KoboldDB and type(KoboldDB.reference) == "function" then okRef, ref = pcall(KoboldDB.reference) end
ref = (okRef and type(ref) == "table") and ref or {}
-- M1-224: an older Kobold DB has no reference call, or one with no tables: the continents, towns and people rules
-- below are then empty, and the atlas says an update is needed (WikiPlace.atlas) instead of drawing blank tabs
PD.REFERENCE = type(ref.continents) == "table" and #ref.continents > 0
PD.UPDATE_NEEDED = "The atlas needs a newer Kobold DB. Update the Kobold DB folders and reload."
PD.CONTINENTS = ref.continents or {}
PD.CONT_NAME, PD.WORLD = {}, {}
if ref.world then PD.WORLD[ref.world] = true end
for _, c in ipairs(PD.CONTINENTS) do PD.CONT_NAME[c.map], PD.WORLD[c.map] = c.name, true end
PD.CITIES = ref.cities or {}
PD.SLICE = 600        -- creature records a zone's scan looks at a slice (a plain find each; only the zone's are read)
PD.INDEX_SLICE = 250  -- creature records the level index reads a slice (each one's spawn maps)
PD.KEEP = 2           -- zones whose creature lists are kept (the page and the one before)
PD.NEAR = 4           -- the prototype's rough rule: a spawn this close to a place's mark (percent of the map's width)

---------------------------------------------------------------------------------------------------------------
-- Ids and zones
---------------------------------------------------------------------------------------------------------------

-- Map numbers the shipped parts link with no zone record of their own (fix round of 2026-12-13): a creature, object
-- or item page links the map its point stands on. Two kinds:
--   a dungeon floor (Dire Maul 235 to 240, Blackrock Depths 243, ...): the Maps part's painted floors name the ui map
--     of each floor and the dungeon's zone key; such a map opens its DUNGEON's page (PD.dungeonOf; WikiPlace's
--     redirect sends Wiki.open on to kind "dungeon")
--   a map that something stands on but that no zone record names (Deadwind Pass 1430, the honour halls 2917 / 2918):
--     a bare record { key = "m<map>", name, map, kind = "zone", quests = {}, bare = true } (PD.bare), its name the
--     game's own (env.mapInfo) else "Map <n>"; its page is the zone page drawn from what the parts hold for the map
--     (creatures, gathering, named places, doors, the continent)
local floorKey     -- [ui map of a floor] = the dungeon's zone key
function PD.dungeonOf(map)
  map = tonumber(map)
  if not map then return nil end
  if not floorKey then
    floorKey = {}
    local Mp = part("Maps")
    for _, inst in ipairs(pcallOf(Mp, "dungeonFloorMaps") or EMPTY) do
      local r = pcallOf(Mp, "dungeonFloors", inst)
      if isTable(r) and type(r.zone) == "string" then
        for _, f in ipairs(isTable(r.floors) and r.floors or EMPTY) do
          local ui = isTable(f) and tonumber(f.ui) or nil
          if ui and floorKey[ui] == nil then floorKey[ui] = r.zone end
        end
      end
    end
  end
  local k = floorKey[map]
  if k and isTable(kcall("zone", k)) then return k end
  return nil
end

-- does any shipped record stand on the map (a creature or object of the Quests part, a creature or named place of
-- the Compendium part), or does the core know it (its continent, its explored pieces, a flight point, a hub)?
local knownMaps = {}
local function mapKnown(map)
  local hit = knownMaps[map]
  if hit ~= nil then return hit end
  local yes = false
  local _, cm = kcall("mapLand", map)
  if cm or isTable(kcall("reveal", map)) or #(kcall("flightPoints", map) or EMPTY) > 0 then yes = true end
  local hubs = not yes and kcall("hubs") or nil
  if isTable(hubs) and isTable(hubs[map]) then yes = true end
  if not yes then
    local n1, n2 = "{" .. map .. ":[", "," .. map .. ":["
    for _, name in ipairs({ "npcs", "objects" }) do
      for _, s in pairs(rawOf("quests", name) or EMPTY) do
        if type(s) == "string" and (find(s, n1, 1, true) or find(s, n2, 1, true)) then yes = true break end
      end
      if yes then break end
    end
  end
  if not yes then
    local n3 = "," .. map .. ","
    for _, s in pairs(rawOf("compendium", "creature") or EMPTY) do
      if type(s) == "string" and find(s, n3, 1, true) then
        local h = head(s, 3)
        if tonumber(h[3]) == map then yes = true break end
      end
    end
  end
  knownMaps[map] = yes
  return yes
end

local bareKept = {}
local function mapName(map)
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    local mi = ok and isTable(e) and e.mapInfo or nil
    if isFn(mi) then
      local ok2, m = pcall(mi, map)
      if ok2 and isTable(m) and type(m.name) == "string" and m.name ~= "" then return m.name end
    end
  end
  return "Map " .. map
end
function PD.bare(key)
  local map = type(key) == "string" and tonumber(key:match("^m(%d+)$")) or nil
  if not map or PD.WORLD[map] or isTable(kcall("zone", key)) or PD.dungeonOf(map) then return nil end
  local b = bareKept[map]
  if b ~= nil then return b or nil end
  b = mapKnown(map) and { key = key, name = mapName(map), map = map, kind = "zone", quests = {}, bare = true } or false
  bareKept[map] = b
  return b or nil
end
-- the core's zone record, else the bare record of a map no zone names
local function record(key)
  local z = kcall("zone", key)
  if isTable(z) then return z end
  return PD.bare(key)
end
PD.record = record

function PD.idOf(key)
  if type(key) ~= "string" then return key end
  local z = kcall("zone", key)
  if isTable(z) and type(z.map) == "number" then return z.map end
  return tonumber(key:match("^m(%d+)$")) or key
end

local byMapKey
function PD.keyOf(id)
  if type(id) == "string" then
    if id:match("^%d+$") then id = tonumber(id) else
      local z = record(id)
      return isTable(z) and id or nil, z
    end
  end
  id = tonumber(id)
  if not id then return nil end
  if not byMapKey then
    byMapKey = {}
    for _, k in ipairs(kcall("zones") or EMPTY) do
      local z = kcall("zone", k)
      if isTable(z) and type(z.map) == "number" and not byMapKey[z.map] then byMapKey[z.map] = k end
    end
  end
  local k = byMapKey[id] or ("m" .. id)
  local z = kcall("zone", k)
  if not isTable(z) then
    -- a map number that is a zone key's number ("d2257", "d16544": spawns name them so), else a bare map
    local dz = kcall("zone", "d" .. id)
    if isTable(dz) then return "d" .. id, dz end
    z = PD.bare(k)
    if not z then return nil end
  end
  return k, z
end

function PD.zone(key)
  local D = NS.DB
  if isTable(D) and isFn(D.zone) then
    local ok, z = pcall(D.zone, key)
    if ok and isTable(z) then return z end
  end
  local z = kcall("zone", key)
  if isTable(z) then return z end
  return PD.bare(key)
end

function PD.hidden(key)
  local M = NS.Model
  if not (type(key) == "string" and isTable(M) and isFn(M.placeHidden)) then return false end
  local ok, h = pcall(M.placeHidden, key)
  return ok and h == true
end

local contKept = {}
function PD.continentOf(key)
  if key == nil then return nil end
  local hit = contKept[key]
  if hit ~= nil then return hit or nil end
  local z = record(key)
  local c
  if isTable(z) then
    local map = type(z.map) == "number" and z.map or (isTable(z.entrance) and tonumber(z.entrance.map)) or nil
    if map and PD.CONT_NAME[map] then c = map
    elseif map then
      local _, cm = kcall("mapLand", map)
      if PD.CONT_NAME[cm] then c = cm end
    end
  end
  contKept[key] = c or false
  return c
end

local function zoneRow(k, z)
  return { key = k, id = PD.idOf(k), name = tostring(z.name or k), map = type(z.map) == "number" and z.map or nil,
    kind = z.kind }
end

-- the zones of one continent (kind "zone", the continent's own record and Azeroth left out), by name
function PD.contZones(cmap)
  local out = {}
  for _, k in ipairs(kcall("zones") or EMPTY) do
    local z = kcall("zone", k)
    if isTable(z) and z.kind == "zone" and not PD.WORLD[z.map or -1] and PD.continentOf(k) == cmap then
      out[#out + 1] = zoneRow(k, z)
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- zones on neither continent that have quests (the prototype's "Not on either continent in the data")
function PD.offZones()
  local out = {}
  for _, k in ipairs(kcall("zones") or EMPTY) do
    local z = kcall("zone", k)
    if isTable(z) and z.kind == "zone" and not PD.WORLD[z.map or -1] and not PD.continentOf(k) then
      local q = PD.zone(k)
      if q and isTable(q.quests) and #q.quests > 0 then out[#out + 1] = zoneRow(k, z) end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- dungeons and raids of a continent (open ones), and battlegrounds
function PD.instances()
  local out = { dungeon = 0, raid = 0, battleground = 0 }
  for _, k in ipairs(kcall("zones") or EMPTY) do
    local z = kcall("zone", k)
    if isTable(z) and out[z.kind] and z.group ~= "unconfirmed" and not PD.hidden(k) then out[z.kind] = out[z.kind] + 1 end
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Flight points, doors
---------------------------------------------------------------------------------------------------------------

function PD.flights(map)
  local l = map and kcall("flightPoints", map) or nil
  local out = {}
  for _, f in ipairs(isTable(l) and l or EMPTY) do
    if isTable(f) and not tostring(f.name or ""):match("^Quest Path") then out[#out + 1] = f end
  end
  return out
end
function PD.fpName(f) return (tostring(isTable(f) and f.name or ""):match("^([^,]+)")) or "" end
function PD.fpIs(f, name) local n = PD.fpName(f) return name == n or name == ("The " .. n) end

local doorsBy
function PD.doors(map)
  if not doorsBy then
    doorsBy = {}
    for _, k in ipairs(kcall("zones") or EMPTY) do
      local z = kcall("zone", k)
      local e = isTable(z) and z.entrance or nil
      if isTable(e) and tonumber(e.map) and z.kind ~= "zone" and z.kind ~= "category" and z.group ~= "unconfirmed"
        and not PD.hidden(k) then
        local l = doorsBy[e.map] or {}
        l[#l + 1] = { key = k, name = tostring(z.name or k), kind = z.kind, x = tonumber(e.x), y = tonumber(e.y),
          map = type(z.map) == "number" and z.map or nil }
        doorsBy[e.map] = l
      end
    end
    for _, l in pairs(doorsBy) do table.sort(l, function(a, b) return a.name < b.name end) end
  end
  return doorsBy[map] or EMPTY
end

---------------------------------------------------------------------------------------------------------------
-- Towns: the sub-zone texts the game showed (KoboldDB.hubs), the Compendium part's named places, the flight points
---------------------------------------------------------------------------------------------------------------

-- What the kept lists were read from: the Compendium part, else Kobold DB's core (WikiClassData's fresh()). The
-- named places, towns, areas and zone scans read before the part loaded (late, on demand) lacked its places and
-- creatures and were kept so (the "cached before the part loaded" bug of the wiring round, 2026-12-13): a change
-- lets every kept list go (PD.free).
-- The one check (NS.WikiData.stale, fix round of the wiring review): a change lets everything go, the ready level
-- index too (PD.free keeps a ready one; it survived the part's arrival)
local kept = {}
local function fresh()
  local WD = NS.WikiData
  if WD.stale(kept) then
    if kept.of ~= nil and isFn(PD.reset) then PD.reset() end
    kept = { of = WD.dataOf() }
  end
end
PD.fresh = fresh

local placesBy     -- [map] = { { id, name, x, y } } (the Compendium part's named places)
local function namedPlaces(map)
  fresh()
  if not placesBy then
    placesBy = {}
    local C = part("Compendium")
    local raw = rawOf("compendium", "place")
    if C and raw then
      for id in pairs(raw) do
        local p = pcallOf(C, "place", id)
        if isTable(p) and tonumber(p.map) and type(p.name) == "string" then
          local l = placesBy[p.map] or {}
          l[#l + 1] = { id = id, name = p.name, x = tonumber(p.x), y = tonumber(p.y) }
          placesBy[p.map] = l
        end
      end
    end
  end
  return placesBy[map] or EMPTY
end
PD.namedPlaces = namedPlaces

---------------------------------------------------------------------------------------------------------------
-- Areas: the client's AreaTable through the Compendium part's area(id) / areasIn(zone) (its fourth round,
-- 2026-12-13): a zone's side, its towns and named places with their area level and side. Without the part or the
-- calls every answer is nil and the pages say "no data yet" as before.
---------------------------------------------------------------------------------------------------------------

local function areaCalls()
  local C = part("Compendium")
  if C and isFn(C.area) and isFn(C.areasIn) then return C end
  return nil
end
function PD.hasAreas() return areaCalls() ~= nil end
function PD.area(id)
  local C = areaCalls()
  local a = C and id and pcallOf(C, "area", id) or nil
  return isTable(a) and type(a.name) == "string" and a or nil
end
local topByName    -- [name] = { area ids with no parent } (about 140 rows: one pass over the part's area keys)
-- the pass in slices of n areas (a scan's first steps: review-monsters.md SF4, the whole pass was 1,220 part calls in
-- one step); -> true when the index is whole
local topIds, topPos, topBuild
PD.AREA_SLICE = 200
function PD.areaIndexStep(n)
  if topByName then return true end
  if not topIds then
    topIds, topPos, topBuild = {}, 1, {}
    for id in pairs(rawOf("compendium", "area") or EMPTY) do topIds[#topIds + 1] = id end
    table.sort(topIds)
  end
  local stop = min(#topIds, topPos + (n or #topIds) - 1)
  for i = topPos, stop do
    local id = topIds[i]
    local a = PD.area(id)
    if a and a.parent == nil then
      local l = topBuild[a.name] or {}
      l[#l + 1] = id
      topBuild[a.name] = l
    end
  end
  topPos = stop + 1
  if topPos <= #topIds then return false end
  for _, l in pairs(topBuild) do table.sort(l) end
  topByName, topIds, topBuild = topBuild, nil, nil
  return true
end
local function topAreas(name)
  if not topByName then PD.areaIndexStep(nil) end
  return topByName[name] or EMPTY
end
local function kidsOf(id)
  local C = areaCalls()
  local l = C and pcallOf(C, "areasIn", id) or nil
  return isTable(l) and l or EMPTY
end
local zoneAreaKept = {}
-- the zone's own area (no parent): "d<area>" keys are area ids already; else the top area of the zone's name, the one
-- on the zone's own instance map (KoboldDB.mapLand), else on a continent (0 / 1), else the one with the most places
-- ("Elwynn Forest" is 12 on map 0 and 16510 on another map)
function PD.zoneArea(key)
  fresh()
  if not areaCalls() or key == nil then return nil end
  local hit = zoneAreaKept[key]
  if hit ~= nil then return hit or nil end
  local a
  local d = type(key) == "string" and tonumber(key:match("^d(%d+)$")) or nil
  if d then a = PD.area(d) end
  if not a then
    local z = record(key)
    local name = isTable(z) and type(z.name) == "string" and z.name or nil
    local cands = name and topAreas(name) or EMPTY
    local inst = isTable(z) and type(z.map) == "number" and (kcall("mapLand", z.map)) or nil
    local best, bestScore
    for _, id in ipairs(cands) do
      local r = PD.area(id)
      if r then
        local score = (inst and r.map == inst and 3000 or 0) + ((r.map == 0 or r.map == 1) and 2000 or 0) + #kidsOf(id)
        if not bestScore or score > bestScore then best, bestScore = r, score end
      end
    end
    a = best
  end
  zoneAreaKept[key] = a or false
  return a
end
-- the side the game files give the zone: "A" | "H" | "neither" (an area with none) | nil (no area data)
function PD.zoneSide(key)
  local a = PD.zoneArea(key)
  if not a then return nil end
  return a.side or "neither"
end
-- every area inside the zone (its towns and named places, theirs too), the prototype's descendants(): { area records }
local subsKept = {}
function PD.subAreas(key)
  local za = PD.zoneArea(key)
  if not za then return nil end
  local hit = subsKept[za.id]
  if hit then return hit end
  local out, stack, seen = {}, { za.id }, { [za.id] = true }
  while #stack > 0 do
    local id = table.remove(stack)
    for _, k in ipairs(kidsOf(id)) do
      if not seen[k] then
        seen[k] = true
        local a = PD.area(k)
        if a and not PD.NOT_TOWNS[a.name] then out[#out + 1] = a stack[#stack + 1] = k end
      end
    end
  end
  subsKept[za.id] = out
  return out
end
-- one area inside the zone by name (a town page's variant): the one with the lowest id when two share it
function PD.subArea(key, name)
  local best
  for _, a in ipairs(PD.subAreas(key) or EMPTY) do
    if a.name == name and (not best or a.id < best.id) then best = a end
  end
  return best
end

-- Names that are no town, left out of every zone's places and towns (one rule, with its reason):
PD.NOT_TOWNS = ref.notTowns or {}

local townsKept = {}
function PD.towns(map)
  fresh()
  map = tonumber(map)
  if not map then return EMPTY end
  local hit = townsKept[map]
  if hit then return hit end
  local by, order = {}, {}
  local function town(name)
    if PD.NOT_TOWNS[name] then return { marks = {}, fps = {}, placeIds = {} } end   -- read, then dropped
    local t = by[name]
    if not t then t = { name = name, marks = {}, fps = {}, placeIds = {} } by[name] = t order[#order + 1] = t end
    return t
  end
  local hubs = kcall("hubs")
  for _, h in ipairs(isTable(hubs) and isTable(hubs[map]) and hubs[map] or EMPTY) do
    if isTable(h) and type(h[3]) == "string" and h[3] ~= "" then
      local t = town(h[3])
      t.hub = true
      t.marks[#t.marks + 1] = { tonumber(h[1]), tonumber(h[2]), "hub" }
    end
  end
  for _, p in ipairs(namedPlaces(map)) do
    local t = town(p.name)
    t.place = true
    t.placeIds[#t.placeIds + 1] = p.id
    t.placeMarks = t.placeMarks or {}
    if p.x and p.y then t.placeMarks[#t.placeMarks + 1] = { p.x, p.y, "place" } end
  end
  for _, f in ipairs(PD.flights(map)) do
    local hitTown
    for _, t in ipairs(order) do if PD.fpIs(f, t.name) then hitTown = t break end end
    local t = hitTown or town(PD.fpName(f))
    t.fps[#t.fps + 1] = f
  end
  -- the marks: the quest hub's points, else the named places', else the flight point's (the prototype's marks())
  for _, t in ipairs(order) do
    if #t.marks == 0 and t.placeMarks then t.marks = t.placeMarks end
    if #t.marks == 0 then
      for _, f in ipairs(t.fps) do
        if tonumber(f.x) and tonumber(f.y) then t.marks[#t.marks + 1] = { f.x, f.y, "flight" } end
      end
    end
    t.placeMarks = nil
    if #t.marks > 0 then
      local x, y = 0, 0
      for _, m in ipairs(t.marks) do x, y = x + m[1], y + m[2] end
      t.x, t.y = x / #t.marks, y / #t.marks
    end
  end
  table.sort(order, function(a, b) return a.name < b.name end)
  townsKept[map] = order
  return order
end
function PD.town(map, name)
  for _, t in ipairs(PD.towns(map)) do if t.name == name then return t end end
  return nil
end
-- every town of a continent: { { town, zone (PD.contZones row) } } by name
function PD.contTowns(cmap)
  local out = {}
  for _, z in ipairs(PD.contZones(cmap)) do
    if z.map then for _, t in ipairs(PD.towns(z.map)) do out[#out + 1] = { town = t, zone = z } end end
  end
  table.sort(out, function(a, b)
    if a.town.name ~= b.town.name then return a.town.name < b.town.name end
    return a.zone.name < b.zone.name
  end)
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Reading packed records in place (no decode): the first scalar fields, and the spawn map of a creature
---------------------------------------------------------------------------------------------------------------

local B_TILDE, B_LBRACK, B_LBRACE, B_COMMA, B_QUOTE = byte("~"), byte("["), byte("{"), byte(","), byte("'")
-- the first n top-level scalar fields of "[a,b,..." and the position of field n + 1 (nil when it stopped early)
head = function(str, n)
  local out = {}
  if type(str) ~= "string" or byte(str, 1) ~= B_LBRACK then return out, nil end
  local pos = 2
  for i = 1, n do
    local c = byte(str, pos)
    if c == B_TILDE then pos = pos + 1
    elseif c == B_LBRACK or c == B_LBRACE or c == nil then return out, nil
    else
      local a, b = find(str, "^[%-%d%.eE+]+", pos)
      if not a then return out, nil end
      if byte(str, b + 1) == B_QUOTE then
        local len = tonumber(sub(str, a, b))
        out[i] = sub(str, b + 2, b + 1 + len)
        pos = b + 2 + len
      else
        out[i] = tonumber(sub(str, a, b))
        pos = b + 1
      end
    end
    if byte(str, pos) ~= B_COMMA then return out, nil end
    pos = pos + 1
  end
  return out, pos
end
PD.head = head

-- the spawn field of a creature record (field 8: "{map:[[x,y],...],...}") as its first and last position
local function spawnField(s)
  local h, pos = head(s, 7)
  if not pos or byte(s, pos) ~= B_LBRACE then return h, nil end
  local e = find(s, "}", pos, true)
  return h, pos, e
end
-- the points of one map in a creature record: a flat list x1, y1, x2, y2, ... and how many (nil: none on it)
local function pointsOn(s, a, e, map)
  local p = find(s, "[{,]" .. map .. ":%[", a)
  if not p or (e and p > e) then return nil end
  local q = find(s, "]]", p, true)
  local flat, n = {}, 0
  local seg = sub(s, p, q or e)
  for x, y in gmatch(seg, "%[(%-?[%d%.]+),(%-?[%d%.]+)%]") do
    flat[2 * n + 1], flat[2 * n + 2] = tonumber(x), tonumber(y)
    n = n + 1
  end
  return flat, n
end
PD.pointsOn = pointsOn

-- the Compendium part's kind record of a creature, read in place: side, side_fix, battlemaster, lv_lo, lv_hi, lv_n
local function kindOf(id)
  local raw = rawOf("compendium", "kind")
  local s = raw and raw[id]
  if type(s) ~= "string" then return nil end
  local h = head(s, 10)
  return { type = type(h[1]) == "string" and h[1] or nil, reactSide = h[3], react = h[4], side = h[5],
    fix = h[6] == 1, battlemaster = h[7] == 1, lvLo = h[8], lvHi = h[9], lvN = h[10] }
end
PD.kindOf = kindOf

-- a person: friendly to a side, unless the workshop's side fix says the "both sides" was an attackable beast (the
-- prototype's person(); the creature pages' WC.sideOf). Kept for old readers: what a list shows is PD.standing's.
local function personOf(side, k)
  if side == nil or side == "" then return false end
  if k and k.fix then return false end
  return true
end
PD.personOf = personOf

---------------------------------------------------------------------------------------------------------------
-- Who a creature is to the player (owner, 2026-12-14, seen in Undercity: "Monsters 116", nearly all of them the
-- city's own people; fix round after review-monsters.md: "a wrong name is worse than a missing one"). The 114 were
-- creatures the Quests part lacks, named by the Compendium part with no side. The rule:
--   1. the side the data states is used as it is: the Quests part's side (nil there: hostile to both), the part's
--      side fix, its kind side, a trainer's serviceInfo side;
--   2. what the player's OWN side saw in Forever beats it: reaction 5 and up friendly, below 4 attackable; 4 (neutral)
--      decides nothing, except that a neutral creature with a role is an NPC. A sighting by one side says nothing of
--      the other side;
--   3. a creature with no side in the data gets a guess, marked "~" (r.sideGuess, r.sideHow), in this order:
--      "city"  standing in a capital: the capital's side (never for a critter, pet or totem);
--      "role"  it serves players: friendly to the zone's side when the game files give the zone one, else both;
--      "guard" a kill list or kill XP on a person named like a guard (PD.GUARD_WORDS) in a one-side zone: that zone's
--              side (someone of the other side fights it: a kill says who fights it, not who it serves);
--      "kills" a kill list or kill XP on anything else, but a person standing at a town (PD.NEAR of a quest hub's or
--              flight point's mark: a townsperson the other side kills): hostile;
--      else no guess: "side not known" (a guard in a zone with no side, a person at a town, a critter, anything
--      without evidence). Never a monster for that alone.
--   4. a creature the Quests part lists with no side, standing in a capital, serving nobody and with no kill list
--      (the riding mounts on show: review SF2) is no monster: r.display, left out with the critters.
-- PD.standing(r, side) -> "foe" (a monster to this side), "theirs" (a person of the other side: attackable, counted,
-- not listed among the monsters), "friend" (friendly to this side or both), "unknown"; and true when that rests on a
-- guess. side nil (not known yet): a creature of either side counts as a friend, nobody is "theirs".
---------------------------------------------------------------------------------------------------------------

-- Service flags and name-based classifications belong to the shared data. The logic
-- below still treats a role inferred from a name as a guess.
PD.ROLE_FLAGS = ref.serviceFlags or {}
PD.CRITTER = ref.critters or {}
PD.PERSON_KIND = ref.people or {}
PD.ROLE_NAMES = ref.services or {}
PD.GUARD_WORDS = ref.guardWords or {}
local function flagged(f, bit) return floor((tonumber(f) or 0) / bit) % 2 == 1 end
local function flagRole(flags)
  for _, b in ipairs(PD.ROLE_FLAGS) do if flagged(flags, b) then return true end end
  return false
end
PD.flagRole = flagRole
local function nameRole(name)
  if type(name) ~= "string" then return nil end
  for _, p in ipairs(PD.ROLE_NAMES) do if find(name, p[1]) then return p[2] end end
  return nil
end
PD.nameRole = nameRole
local function guardName(name)
  if type(name) ~= "string" then return false end
  for _, w in ipairs(PD.GUARD_WORDS) do
    if find(name, "%f[%w]" .. w .. "%f[%W]") then return true end
  end
  return false
end
PD.guardName = guardName

-- the side the data states for a row: "A" | "H" | "AH" | "none" (hostile) | nil (not known), and true for a guess
function PD.sideOfRow(r)
  if not isTable(r) then return nil end
  if r.sideFixed then return "none", false end
  if r.side ~= nil and r.side ~= "" then return r.side, false end
  if r.display then return nil, false end
  if not r.nameOnly then return "none", false end      -- the Quests part: no side is hostile to both
  if r.sideGuess then return r.sideGuess, true end
  return nil, false
end

-- -> standing, guessed, seen (true when this side's sighting decided)
function PD.standing(r, side)
  if side ~= "A" and side ~= "H" then side = nil end
  if not isTable(r) then return "unknown", false end
  local s, guess = PD.sideOfRow(r)
  local react = side and r.reactSide == side and tonumber(r.react) or nil
  if react then
    if react >= 5 then return "friend", false, true end
    if react < 4 then
      if (s == "A" or s == "H") and s ~= side then return "theirs", false, true end
      return "foe", false, true
    end
    -- 4, neutral: decides nothing, but a neutral creature that serves players is an NPC
    if r.role then return "friend", false, true end
  end
  if s == nil then return "unknown", false end
  if s == "none" then return "foe", guess end
  if s == "AH" or side == nil or s == side then return "friend", guess end
  return "theirs", guess
end

-- does it do something for a player (a creature with no service flag): what the Compendium and Crafts parts say it
-- does (sells, trains, gives or takes quests), else what its name says ("~"). -> list of words | nil; calls counted
local lookups = 0
local function doesOf(id, name)
  local C, Cr = part("Compendium"), part("Crafts")
  local w = {}
  lookups = lookups + 4
  for _, q in ipairs(isTable(C) and pcallOf(C, "questsOf", "npc", id) or EMPTY) do
    if isTable(q) and (q.role == "starts" or q.role == "ends") then w[#w + 1] = "quest giver" break end
  end
  if (isTable(Cr) and pcallOf(Cr, "trainer", id)) or (isTable(C) and pcallOf(C, "serviceInfo", id)) then
    w[#w + 1] = "trainer"
  end
  local sells = isTable(C) and pcallOf(C, "sellsBy", id) or nil
  if isTable(sells) and #sells > 0 then w[#w + 1] = "vendor" end
  local nr = nameRole(name)
  if nr then w[#w + 1] = nr end
  return #w > 0 and w or nil
end
-- attackable by what the data counts: a kill list (the part's dropsBy "k" lines, read in place: its dropsBy call also
-- reads the shared Drop Tables file) or XP counted for a kill in Forever
local function killedOf(id)
  local d = rawOf("compendium", "dropsBy")
  local k = d and isTable(d.k) and d.k[id]
  if type(k) == "string" and k ~= "" then return true end
  lookups = lookups + 1
  local xp = pcallOf(part("Compendium"), "xp", id)
  return isTable(xp) and #xp > 0
end
PD.killedOf = killedOf

-- the side the game files give the zone of a map, kept per map ("A" | "H" | false); a capital, kept per map
local mapSideKept, cityKept = {}, {}
local rowForKept
local function mapSide(map)
  local hit = mapSideKept[map]
  if hit ~= nil then return hit end
  local key = "m" .. tostring(map)
  local ok, s = pcall(PD.zoneSide, key)
  hit = ok and (s == "A" or s == "H") and s or false
  mapSideKept[map] = hit
  return hit
end
local function isCity(map)
  local hit = cityKept[map]
  if hit == nil then
    local z = record("m" .. tostring(map))
    hit = isTable(z) and PD.CITIES[z.name] == true
    cityKept[map] = hit
  end
  return hit
end
-- a point at a town (a quest hub or a flight point: PD.NEAR of one of its marks)
local function atTown(map, x, y)
  x, y = tonumber(x), tonumber(y)
  if not (x and y) then return false end
  for _, t in ipairs(PD.towns(map)) do
    if t.hub or #(t.fps or EMPTY) > 0 then
      for _, m in ipairs(t.marks or EMPTY) do
        local dx, dy = x - m[1], (y - m[2]) * 0.6667
        if dx * dx + dy * dy <= PD.NEAR * PD.NEAR then return true end
      end
    end
  end
  return false
end

-- the cheap fields every row carries at once (side-independent): reactSide / react (the sighting), critter, the flag
-- role; r.pending when the part lookups (enrichMore) are still to do
local function enrich(r, k, map)
  r.reactSide = k and k.reactSide or nil
  r.react = k and tonumber(k.react) or nil
  r.critter = (k and PD.CRITTER[k.type]) and true or nil
  r.kind = k and k.type or nil
  r.role = (flagRole(r.flags) or (k and k.battlemaster)) and true or nil
  -- the lookups (enrichMore): every creature the Quests part lacks (its side and guess: a battlemaster with no side
  -- too), one friendly by the data with no service flag, one with no side in a capital (a mount on show?)
  local noSide = (r.side == nil or r.side == "") and not r.sideFixed
  if r.nameOnly or (not r.role and ((not noSide and not r.sideFixed) or (noSide and map and isCity(map)))) then
    r.pending = true
  end
  r.person = PD.standing(r, nil) == "friend"
  return r
end
-- the part lookups of one row and the guess (rule 3)
local function enrichMore(r, map)
  if not r.pending then return r end
  r.pending = nil
  if r.nameOnly and (r.side == nil or r.side == "") and not r.sideFixed then
    lookups = lookups + 1
    local si = pcallOf(part("Compendium"), "serviceInfo", r.id)
    if isTable(si) and (si.side == "A" or si.side == "H" or si.side == "AH") then r.side = si.side end
  end
  r.does = doesOf(r.id, r.name)
  if r.does then r.role = true end
  -- the Quests part's creature with no side in a capital, serving nobody and with no kill list: the riding mounts on
  -- show (review SF2), not a monster
  if not r.nameOnly and not r.role and (r.side == nil or r.side == "") and not r.sideFixed and map and isCity(map)
    and not killedOf(r.id) then
    r.display = true
  end
  if r.nameOnly and PD.sideOfRow(r) == nil and map and not r.critter then
    local zs = mapSide(map)
    local p = r.pts or EMPTY
    if zs and isCity(map) then r.sideGuess, r.sideHow = zs, "city"
    elseif r.role then r.sideGuess, r.sideHow = zs or "AH", "role"
    elseif killedOf(r.id) then
      local person = r.kind == nil or PD.PERSON_KIND[r.kind]
      if person and guardName(r.name) then
        if zs then r.sideGuess, r.sideHow = zs, "guard" end
      elseif not (person and atTown(map, p[1], p[2])) then
        r.sideGuess, r.sideHow = "none", "kills"
      end
    end
  end
  r.person = PD.standing(r, nil) == "friend"
  return r
end
PD.enrich = function(r, k, map) enrich(r, k, map) return enrichMore(r, map) end
-- the part calls made by the lookups since the counter was last read (tests: the work a step does)
function PD.lookups() local n = lookups lookups = 0 return n end

-- one list's split for the player's side: { foe, theirs, friend (with a role), folk (friendly with no role, a critter,
-- a mount on show), unknown (no side, no guess, no role) }; every row in exactly one
function PD.split(rows, side)
  local out = { foe = {}, theirs = {}, friend = {}, folk = {}, unknown = {} }
  for _, r in ipairs(rows or EMPTY) do
    local st = PD.standing(r, side)
    local l
    if r.critter and not r.role and st ~= "foe" then l = out.folk   -- never "theirs", never an NPC: a critter, pet
    elseif st == "foe" then l = out.foe
    elseif st == "theirs" then l = out.theirs
    elseif st == "friend" then l = r.role and out.friend or out.folk
    elseif r.display then l = out.folk
    elseif r.role then l = out.friend
    else l = out.unknown end
    l[#l + 1] = r
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The zone's creatures, in slices (every creature with a spawn point on the map; the Compendium part's creatures
-- the Quests part lacks, by name only)
---------------------------------------------------------------------------------------------------------------

local allIds          -- every creature id of the Quests part (shared by the scans; let go when none runs)
local function npcIds()
  if allIds then return allIds end
  local raw = rawOf("quests", "npcs")
  if not raw then return nil end
  local ids = {}
  for id in pairs(raw) do ids[#ids + 1] = id end
  table.sort(ids)
  allIds = ids
  return ids
end

local scans, scanOrder = {}, {}
local function rowOf(id, s, map, metadataOnly)
  local h, a, e = spawnField(s)
  if not a then return nil end
  local flat, n
  if metadataOnly then
    -- Classification needs a matching map, never the coordinate array.
    local p = find(s, "[{,]" .. map .. ":%[", a)
    if not p or (e and p > e) then return nil end
  else
    flat, n = pointsOn(s, a, e, map)
    if not flat then return nil end
  end
  local k = kindOf(id)
  local r = { id = id, name = h[1], title = h[2], minLevel = h[3], maxLevel = h[4], rank = h[5], side = h[6],
    flags = h[7] or 0, points = n, pts = flat }
  r.sideFixed = k and k.fix or nil
  r.battlemaster = k and k.battlemaster or nil
  if k and k.lvLo then r.seen = { k.lvLo, k.lvHi, k.lvN } end
  enrich(r, k, map)
  return r
end
PD.rowOf = rowOf
PD.enrichRow = function(r, map) return enrichMore(r, map) end

-- a creature the Quests part lacks (the Compendium part names it, with one point): no level, no flags; its side from
-- the part's kind record (a sighting is the seeing side's only: PD.standing), else a trainer's serviceInfo side, else
-- the guess (enrichMore: sideGuess, "~"). now: the part lookups at once (a town's or the creature page's few rows);
-- else they wait for the scan's sliced pass (r.pending)
local function nameOnlyRow(id, name, pts, map, now)
  local k = kindOf(id)
  local side = k and k.side
  if side == "" then side = nil end
  local r = { id = id, name = name, nameOnly = true, points = #pts > 0 and 1 or 0, pts = pts, flags = 0, side = side }
  r.sideFixed = k and k.fix or nil
  if k and k.lvLo then r.seen = { k.lvLo, k.lvHi, k.lvN } end
  enrich(r, k, map)
  if now then enrichMore(r, map) end
  return r
end
PD.nameOnlyRow = nameOnlyRow

-- A creature known by name only (the Compendium part: one point) is left out of a map's lists when that point lies
-- outside every explored piece of the map (KoboldDB.reveal: the game's own pieces of the zone's land, on the map's
-- 1002 x 668 canvas; every point of the Quests part's creatures on Durotar lies inside them). The part's choice of
-- map is sometimes wrong (about 115 creatures on Durotar, many of them The Barrens': reported to Kobold DB, review
-- 2026-12-13). A map with no pieces (the cities) cannot tell: its name-only creatures stay.
PD.CANVAS = { 1002, 668 }
local revealKept = {}
function PD.onLand(map, x, y)
  local R = revealKept[map]
  if R == nil then
    R = {}
    for _, s in ipairs(kcall("reveal", map) or EMPTY) do
      local w, h, ox, oy = match(tostring(s), "^(%d+);(%d+);(%-?%d+);(%-?%d+)")
      if w then R[#R + 1] = { tonumber(ox), tonumber(oy), tonumber(w), tonumber(h) } end
    end
    revealKept[map] = R
  end
  x, y = tonumber(x), tonumber(y)
  if #R == 0 or not (x and y) then return true end
  local X, Y = x / 100 * PD.CANVAS[1], y / 100 * PD.CANVAS[2]
  for _, r in ipairs(R) do
    if X >= r[1] and X <= r[1] + r[3] and Y >= r[2] and Y <= r[2] + r[4] then return true end
  end
  return false
end

-- The same local record for a single search hit or the zone scan. A place in the one-point
-- table cannot override an actual spawn list, even when that list is for other zones.
local function namedOn(id, s, map)
  local h = head(s, 5)
  if tonumber(h[3]) == map and type(h[1]) == "string" and PD.onLand(map, h[4], h[5]) then
    return nameOnlyRow(id, h[1], { tonumber(h[4]), tonumber(h[5]) }, map)
  end
end

function PD.creatureAt(id, map, metadataOnly)
  if not id or not map or hiddenOf("creature", id) then return nil end
  local raw = rawOf("quests", "npcs")
  if not raw then return nil end
  if type(raw[id]) == "string" then return rowOf(id, raw[id], map, metadataOnly) end
  local names = rawOf("compendium", "creature")
  if names and type(names[id]) == "string" then return namedOn(id, names[id], map) end
end

local compIds        -- every creature id of the Compendium part's creature table, sorted (shared by the scans)
local function creatureIds()
  if compIds then return compIds end
  local craw = rawOf("compendium", "creature")
  if not craw then return EMPTY end
  local ids = {}
  for id in pairs(craw) do ids[#ids + 1] = id end
  table.sort(ids)
  compIds = ids
  return ids
end
PD.ENRICH = 30        -- rows whose part lookups (at most 7 calls each) a scan step does

-- phases, a step each at most: "side" (the zone's side and towns: the area index's one pass the first time, 8 to 15
-- ms), "quests" (PD.SLICE records of the Quests part), "comp" (PD.SLICE records of the Compendium part's creatures),
-- "more" (PD.ENRICH rows' lookups and guesses), then the sort
local function newScan(map)
  local S = { map = map, rows = {}, byId = {}, pos = 1, ready = false, phase = "side" }
  local needle1, needle2 = "{" .. map .. ":[", "," .. map .. ":["
  function S.step()
    if S.ready or S.cancelled then return false end
    local raw = rawOf("quests", "npcs")
    local ids = npcIds()
    if not raw or not ids then S.ready, S.missing = true, true return false end
    if S.phase == "side" then
      -- the area index in slices (once a session), then the zone's side and towns in a step of their own
      if not PD.areaIndexStep(PD.AREA_SLICE) then return true end
      S.phase = "quests"
      if mapSideKept[map] == nil or not townsKept[map] then mapSide(map) PD.towns(map) return true end
    end
    if S.phase == "quests" then
      local stop = min(#ids, S.pos + PD.SLICE - 1)
      for i = S.pos, stop do
        local id = ids[i]
        local s = raw[id]
        if type(s) == "string" and (find(s, needle1, 1, true) or find(s, needle2, 1, true)) and not hiddenOf("creature", id) then
          local r = rowOf(id, s, map)
          if r and type(r.name) == "string" then S.rows[#S.rows + 1] = r S.byId[id] = r end
        end
      end
      S.pos = stop + 1
      if S.pos > #ids then S.phase, S.pos = "comp", 1 end
      return true
    end
    if S.phase == "comp" then
      -- the creatures the Quests part lacks (named by the Compendium part): one point, no level, no side
      local craw = rawOf("compendium", "creature")
      local cids = creatureIds()
      local needle = "," .. map .. ","
      local stop = min(#cids, S.pos + PD.SLICE - 1)
      for i = S.pos, stop do
        local id = cids[i]
        local s = craw and craw[id]
        if type(s) == "string" and find(s, needle, 1, true) and not S.byId[id] and not raw[id] then
          local r = not hiddenOf("creature", id) and namedOn(id, s, map)
          if r then
            S.rows[#S.rows + 1] = r
            S.byId[id] = r
          end
        end
      end
      S.pos = stop + 1
      if S.pos > #cids then S.phase, S.pos = "more", 1 end
      return true
    end
    if S.phase == "more" then
      local done = 0
      while S.pos <= #S.rows and done < PD.ENRICH do
        local r = S.rows[S.pos]
        if r.pending then enrichMore(r, map) done = done + 1 end
        S.pos = S.pos + 1
      end
      if S.pos <= #S.rows then return true end
      table.sort(S.rows, function(a, b)
        local x, y = a.minLevel or 999, b.minLevel or 999
        if x ~= y then return x < y end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
      end)
      S.ready = true
      return false
    end
    return false
  end
  function S.cancel()
    if S.ready then return end
    S.cancelled = true
    scans[map] = nil
    for i, m in ipairs(scanOrder) do if m == map then table.remove(scanOrder, i) break end end
  end
  return S
end

function PD.scan(map)
  fresh()
  map = tonumber(map)
  if not map then return nil end
  local S = scans[map]
  if S and not S.cancelled then
    for i, m in ipairs(scanOrder) do if m == map then table.remove(scanOrder, i) break end end
    table.insert(scanOrder, map)
    return S
  end
  S = newScan(map)
  scans[map] = S
  table.insert(scanOrder, map)
  while #scanOrder > PD.KEEP do
    local old = table.remove(scanOrder, 1)
    scans[old] = nil
  end
  return S
end
function PD.scanNow(map)
  local S = PD.scan(map)
  while S and S.step() do end
  return S
end

---------------------------------------------------------------------------------------------------------------
-- Level ranges, worked out as the prototype's export did: the 15th to 85th percentile of the minimum levels of a
-- zone's hostile creatures (level 2 to 62, normal or elite, five at least, cities left out); else of its quests
---------------------------------------------------------------------------------------------------------------

local function hostileLevel(side, fix, lv, rank)
  return (side == nil or side == "" or fix) and tonumber(lv) and lv > 1 and lv < 63 and (rank == 0 or rank == 1 or rank == nil)
end

local LI = { ready = false, byMap = {}, pos = 1 }
-- Quest counts and quest-derived ranges follow the same visibility rules
-- as the zone's Quests tab. A Settings change can reuse the creature scan.
local questLv, counts, visibility = {}, {}, nil
function PD.levelIndex()
  fresh()
  local key = NS.Model.questVisibilityKey()
  if key ~= visibility then
    questLv, counts, visibility = {}, {}, key
    if LI.creatures then LI.queue, LI.ready, LI.step = nil, false, LI.questStep end
  end
  return LI
end
function PD.questCount(key) return counts[key] end
function LI.step()
  if LI.ready then return false end
  local raw = rawOf("quests", "npcs")
  local ids = npcIds()
  if not raw or not ids then LI.ready = true LI.missing = true return false end
  local stop = min(#ids, LI.pos + PD.INDEX_SLICE - 1)
  for i = LI.pos, stop do
    local id = ids[i]
    local s = raw[id]
    if type(s) == "string" then
      local h, a, e = spawnField(s)
      -- a creature inside an instance stands on its map with no point ("unmapped", field 10: {16554:[[-1,-1]]}): the
      -- prototype's export counts it in that zone too (M1-050 fix round: Blackmaw Hold had no levels without it)
      local un = find(s, "[-1,-1]", 1, true)
      if a or un then
        local k = kindOf(id)
        if hostileLevel(h[6], k and k.fix, h[3], h[5]) and not hiddenOf("creature", id) then
          LI.stamp = (LI.stamp or 0) + 1
          local seen, st = LI.seen, LI.stamp
          if not seen then seen = {} LI.seen = seen end
          for pass = 1, 2 do
            local src, pat
            if pass == 1 then src, pat = a and sub(s, a, e), "[{,](%d+):%["
            else src, pat = un and s, "[{,](%d+):%[%[%-1,%-1%]" end
            if src then
              for m in gmatch(src, pat) do
                m = tonumber(m)
                if seen[m] ~= st then
                  seen[m] = st
                  local l = LI.byMap[m]
                  if not l then l = {} LI.byMap[m] = l end
                  l[#l + 1] = h[3]
                end
              end
            end
          end
        end
      end
    end
  end
  LI.pos = stop + 1
  if LI.pos > #ids then
    for _, l in pairs(LI.byMap) do table.sort(l) end
    LI.creatures = true
    LI.step = LI.questStep
    return true
  end
  return true
end
-- the second part: the quest levels of every zone the creatures give no range (the cities, small zones, zones with
-- no map), PD.QUEST_SLICE zones a slice
PD.QUEST_SLICE = 4
local creatureStep = LI.step
local questLevels
function LI.questStep()
  if LI.ready then return false end
  if not LI.queue then
    LI.queue, LI.qpos = {}, 1
    for _, k in ipairs(kcall("zones") or EMPTY) do
      local z = kcall("zone", k)
      if isTable(z) and z.kind ~= "category" then
        local map = type(z.map) == "number" and z.map or nil
        if z.kind == "zone" or not map or PD.CITIES[z.name] or #(LI.byMap[map] or EMPTY) < 5 then
          LI.queue[#LI.queue + 1] = k
        end
      end
    end
  end
  local stop = min(#LI.queue, LI.qpos + PD.QUEST_SLICE - 1)
  for i = LI.qpos, stop do questLevels(LI.queue[i]) end
  LI.qpos = stop + 1
  if LI.qpos > #LI.queue then
    LI.ready = true
    LI.queue = nil
    LI.step = creatureStep
    return false
  end
  return true
end
function PD.levelIndexNow() PD.levelIndex() while LI.step() do end return LI end

-- Include visible quests without a numeric level in the total only.
questLevels = function(key)
  local hit = questLv[key]
  if hit then return hit end
  local z = PD.zone(key)
  local raw, rawH = rawOf("quests", "quests"), rawOf("quests", "questsH")
  local l, count, env = {}, 0, NS.env()
  for _, id in ipairs(z and isTable(z.quests) and z.quests or EMPTY) do
    if not NS.Wiki.hidden("quest", id, env) then
      count = count + 1
      local s = (raw and raw[id]) or (rawH and rawH[id])
      local lv = tonumber(head(s, 2)[2])
      if lv and lv > 0 then l[#l + 1] = lv end
    end
  end
  table.sort(l)
  questLv[key], counts[key] = l, count
  return l
end
PD.questLevels = function(key) return questLevels(key) end

local function pctPair(l, a, b)
  local n = #l
  return l[min(n, floor(n * a) + 1)], l[min(n, floor(n * b) + 1)]
end

-- scan: the zone's own creature scan (its levels are the same as the index's for that map)
function PD.levels(key, scan)
  local z = record(key)
  if not isTable(z) then return { none = true } end
  local map = type(z.map) == "number" and z.map or nil
  if map and not PD.CITIES[z.name] then
    local l
    if scan and scan.ready and scan.map == map then
      l = {}
      for _, r in ipairs(scan.rows) do
        if not r.nameOnly and hostileLevel(r.side, r.sideFixed, r.minLevel, r.rank) then l[#l + 1] = r.minLevel end
      end
      table.sort(l)
    elseif LI.ready or LI.creatures then
      l = LI.byMap[map] or EMPTY
    else
      return nil
    end
    if #l >= 5 then
      local lo, hi = pctPair(l, 0.15, 0.85)
      return { lo = lo, hi = hi, how = "worked out from the levels of the zone's hostile creatures" }
    end
  end
  -- the prototype's page (places.js levels()): a zone the creatures give no range (a city, a small zone, a zone with no
  -- map) is worked out from the 15th to 85th percentile of its quests' levels, "~" ("~ 20 to 60" for Stormwind City)
  local q = questLevels(key)
  if #q == 0 then return { none = true } end
  local lo, hi = pctPair(q, 0.15, 0.85)
  return { lo = lo, hi = hi, quests = #q, how = "worked out from the levels of the zone's " .. #q .. " quests" }
end

---------------------------------------------------------------------------------------------------------------
-- Gathering (the Compendium part)
---------------------------------------------------------------------------------------------------------------

local function objectName(id)
  local raw = rawOf("quests", "objects")
  local h = raw and head(raw[id], 1) or EMPTY
  return type(h[1]) == "string" and h[1] or nil
end
PD.objectName = objectName

function PD.itemOf(id)
  local it = kcall("item", id)
  if isTable(it) then return it.name, tonumber(it.quality) end
  return nil
end

function PD.nodes(map)
  local C = part("Compendium")
  if not (C and isFn(C.nodesIn)) then return nil end
  local list = pcallOf(C, "nodesIn", map)
  local out = {}
  for _, n in ipairs(isTable(list) and list or EMPTY) do
    if isTable(n) and not hiddenOf("object", n.object) then
      local node = pcallOf(C, "node", n.object)
      local lock = pcallOf(C, "objectLock", n.object)
      local items = {}
      for _, it in ipairs(isTable(node) and isTable(node.items) and node.items or EMPTY) do
        if not hiddenOf("item", it) then items[#items + 1] = it end
      end
      out[#out + 1] = { object = n.object, kind = n.kind or (isTable(node) and node.kind) or nil, spawns = tonumber(n.spawns),
        name = objectName(n.object), items = items, skill = isTable(lock) and tonumber(lock.skill) or nil,
        doubtful = isTable(node) and node.doubtful == 1 or nil, mark = n.mark }
    end
  end
  table.sort(out, function(a, b) return (a.spawns or 0) > (b.spawns or 0) end)
  return out
end

function PD.fishing(map)
  local C = part("Compendium")
  if not (C and isFn(C.dropsBy)) then return nil end
  local list = pcallOf(C, "dropsBy", "fish", map)
  if not isTable(list) then return nil end
  local out = {}
  for _, d in ipairs(list) do if isTable(d) and not hiddenOf("item", d.item) then out[#out + 1] = d end end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Who is here: each creature and object counted at its nearest named place (the Compendium part), else the rough
-- rule (a spawn within PD.NEAR of one of the town's marks) for a town that clearly has people
---------------------------------------------------------------------------------------------------------------

local function nearTo(rawName, ids)
  local raw = rawOf("compendium", rawName)
  local out = {}
  if not raw then return out end
  for id, s in pairs(raw) do
    local h = head(s, 1)
    if ids[h[1]] then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

local function creatureRow(id, map, scan)
  if scan and scan.byId[id] then return scan.byId[id] end
  if hiddenOf("creature", id) then return nil end
  local raw = rawOf("quests", "npcs")
  local s = raw and raw[id]
  if type(s) == "string" then
    local h, a, e = spawnField(s)
    local flat, n
    if a then flat, n = pointsOn(s, a, e, map) end
    local k = kindOf(id)
    local r = { id = id, name = h[1], title = h[2], minLevel = h[3], maxLevel = h[4], rank = h[5], side = h[6],
      flags = h[7] or 0, points = n or 0, pts = flat or {} }
    if type(r.name) ~= "string" then return nil end
    r.sideFixed = k and k.fix or nil
    r.battlemaster = k and k.battlemaster or nil
    if k and k.lvLo then r.seen = { k.lvLo, k.lvHi, k.lvN } end
    enrich(r, k, map)
    return enrichMore(r, map)
  end
  local craw = rawOf("compendium", "creature")
  local cs = craw and craw[id]
  if type(cs) == "string" then
    local h = head(cs, 5)
    if type(h[1]) == "string" then
      local p = (tonumber(h[3]) == map) and { tonumber(h[4]), tonumber(h[5]) } or {}
      return nameOnlyRow(id, h[1], p, map, true)
    end
  end
  return nil
end

-- the creature page's row of a creature the Compendium part names (WikiCreature: the same rule and the same guess as
-- the lists, review SF5), on the map its record gives; kept per id
rowForKept = {}
function PD.rowFor(id)
  id = tonumber(id)
  if not id then return nil end
  local hit = rowForKept[id]
  if hit ~= nil then return hit or nil end
  local craw = rawOf("compendium", "creature")
  local cs = craw and craw[id]
  local r
  if type(cs) == "string" then
    local h = head(cs, 5)
    local map = tonumber(h[3])
    if map then r = creatureRow(id, map) end
  end
  rowForKept[id] = r or false
  return r
end

-- -> nil while the zone's creatures are being read, else { people, monsters, objects, how, places } (kept per town
-- while its zone's creatures are: a repaint reads nothing again)
-- side: the player's ("A" | "H" | nil): People are the creatures friendly to it (PD.standing "friend", the ones the
-- data gives no side with them, marked by their Friendly to cell), then the other side's people (their side under
-- Does); Monsters the ones this side can attack that are nobody's people
local function whoSplit(list, side)
  local sp = PD.split(list, side)
  local people, monsters, theirs = {}, {}, {}
  for _, k in ipairs({ "friend", "folk", "unknown" }) do for _, r in ipairs(sp[k]) do people[#people + 1] = r end end
  for _, r in ipairs(sp.foe) do monsters[#monsters + 1] = r end
  for _, r in ipairs(sp.theirs) do theirs[#theirs + 1] = r end
  table.sort(people, function(a, b)
    local fa, fb = (a.flags or 0) > 0 or a.role == true, (b.flags or 0) > 0 or b.role == true
    if fa ~= fb then return fa end
    return a.name < b.name
  end)
  table.sort(monsters, function(a, b)
    if (a.minLevel or 0) ~= (b.minLevel or 0) then return (a.minLevel or 0) < (b.minLevel or 0) end
    return a.name < b.name
  end)
  table.sort(theirs, function(a, b) return a.name < b.name end)
  -- the other side's people are not listed among the monsters (coordinator's ruling 6, after review-monsters.md):
  -- they close the people list, their side in the Does column
  for _, r in ipairs(theirs) do people[#people + 1] = r end
  return people, monsters, #theirs
end
PD.whoSplit = whoSplit

local hereKept = setmetatable({}, { __mode = "k" })
local hereOf
function PD.here(map, t, scan, side)
  if not t then return { people = {}, monsters = {}, objects = {}, how = "none" } end
  local hit = hereKept[t]
  if hit and hit.scan == scan and hit.side == tostring(side) then return hit.res end
  local res = hereOf(map, t, scan, side)
  if res then hereKept[t] = { scan = scan, res = res, side = tostring(side) } end
  return res
end
hereOf = function(map, t, scan, side)
  local ids, names = {}, {}
  for _, p in ipairs(t.placeIds or EMPTY) do ids[p] = true end
  for _, p in ipairs(namedPlaces(map)) do if ids[p.id] then names[#names + 1] = p.name end end
  local list, how = {}, "place"
  local objs = {}
  if next(ids) then
    for _, id in ipairs(nearTo("near", ids)) do
      local r = creatureRow(id, map, scan)
      if r then list[#list + 1] = r end
    end
    for _, id in ipairs(nearTo("nearObject", ids)) do
      if not hiddenOf("object", id) then
        local n = objectName(id)
        if n then objs[#objs + 1] = { id = id, name = n } end
      end
    end
  end
  local busy = t.hub or #(t.fps or EMPTY) > 0
  if #list == 0 and busy and #(t.marks or EMPTY) > 0 then
    if not (scan and scan.ready) then return nil end
    how = "near"
    for _, r in ipairs(scan.rows) do
      local best = math.huge
      local p = r.pts or EMPTY
      for i = 1, #p - 1, 2 do
        for _, m in ipairs(t.marks) do
          local dx, dy = p[i] - m[1], (p[i + 1] - m[2]) * 0.6667
          local d = dx * dx + dy * dy
          if d < best then best = d end
        end
      end
      if best <= PD.NEAR * PD.NEAR then list[#list + 1] = r end
    end
  elseif #list == 0 and not next(ids) then
    how = #(t.marks or EMPTY) > 0 and "near" or "none"
  end
  local people, monsters = whoSplit(list, side)
  table.sort(objs, function(a, b) return a.name < b.name end)
  return { people = people, monsters = monsters, objects = objs, how = how, places = names }
end

-- The people of an area the data gives no town for (Goldshire 87, Valley of Trials 363, Hearthglen 190: no hub and no
-- placed named place; fix round of the wiring review): the Compendium part's areaPeople(areaId) when it offers that
-- call (not shipped on 2026-12-13; asked of the workshop). Its answer is read as a list of creature ids or of records
-- with id / npc. -> the shape of PD.here, how = "area"; nil when the part has no such call or answers nothing
function PD.areaHere(map, area, scan, side)
  local C = part("Compendium")
  if not (C and isFn(C.areaPeople) and isTable(area) and area.id) then return nil end
  local got = pcallOf(C, "areaPeople", area.id)
  if not isTable(got) or #got == 0 then return nil end
  local list, seen = {}, {}
  for _, e in ipairs(got) do
    local id = tonumber(isTable(e) and (e.id or e.npc) or e)
    if id and not seen[id] then
      seen[id] = true
      local r = creatureRow(id, map, scan)
      if r then list[#list + 1] = r end
    end
  end
  if #list == 0 then return nil end
  local people, monsters = whoSplit(list, side)
  return { people = people, monsters = monsters, objects = {}, how = "area", places = {} }
end

-- the client's own marker of an area the data gives no town for (the part's areaPoint(area), shipped 2026-12-13 late:
-- Goldshire has one, Valley of Trials and Hearthglen none) -> x, y on the zone's map | nil (another map, or none)
function PD.areaPoint(map, area)
  local C = part("Compendium")
  if not (C and isFn(C.areaPoint) and isTable(area) and area.id) then return nil end
  local ok, m, x, y = pcall(C.areaPoint, area.id)
  if not ok or tonumber(m) ~= tonumber(map) or not (tonumber(x) and tonumber(y)) then return nil end
  return tonumber(x), tonumber(y)
end

-- The cursor's smaller targets (M1-106, research/place-names.md). One unit on a 0..100 map.
-- Keep the readings separate. A town's average or a flight point could name the wrong ground.
local function validPoint(x, y)
  return type(x) == "number" and x >= 0 and x <= 100 and type(y) == "number" and y >= 0 and y <= 100
end
local function inRange(x, y, px, py)
  local dx, dy = x - px, y - py
  return dx * dx + dy * dy <= 1
end
function PD.cursorPoints(map, zoneName)
  local points = {}
  local function add(x, y, name)
    if not validPoint(x, y) or type(name) ~= "string" or not name:find("%S")
        or name == zoneName or PD.NOT_TOWNS[name] then return end
    local p = { x = x, y = y, name = name }
    for _, q in ipairs(points) do
      if name ~= q.name and inRange(x, y, q.x, q.y) then
        -- Suppress the entire neighbourhood of BOTH readings, even outside their overlap.
        p.conflict, q.conflict = true, true
      end
    end
    points[#points + 1] = p
  end
  local hubs = kcall("hubs")
  for _, h in ipairs(isTable(hubs) and isTable(hubs[map]) and hubs[map] or EMPTY) do
    if isTable(h) then add(h[1], h[2], h[3]) end
  end
  if PD.hasAreas() then
    local key = "m" .. map
    for _, town in ipairs(PD.towns(map)) do
      local mark = not town.hub and #town.marks == 1 and town.marks[1]
      if mark and mark[3] == "place" and validPoint(mark[1], mark[2]) then
        local x, y = PD.areaPoint(map, PD.subArea(key, town.name))
        if validPoint(x, y) and inRange(x, y, mark[1], mark[2]) then add(x, y, town.name) end
      end
    end
  end
  return points
end

-- Just the displayed zone's short list. No data reads, allocations or tie-breaking on mouse movement.
function PD.cursorName(points, x, y)
  if not points or not validPoint(x, y) then return nil end
  local name
  for _, p in ipairs(points) do
    if inRange(x, y, p.x, p.y) then
      if p.conflict or (name and name ~= p.name) then return nil end
      name = p.name
    end
  end
  return name
end

local function startIndex()
  local C = part("Compendium")
  return C and isFn(C.questsOf) and pcallOf(C, "listsCurrent") == true and C or nil
end

-- The reverse index omits marked quests. Read just those once, in slices,
-- if Settings or the character's history can make any of them visible.
-- Store relationships only. Visibility is checked on each page build.
local marked
function PD.markedStarts(env)
  local _, supplement = NS.Model.questVisibilityKey(env)
  if not supplement or not startIndex() then return nil end
  fresh()
  local side = env and env.side
  if marked and not marked.cancelled and marked.side == side then return marked end
  local ids, pos = NS.DB.notInGameIds(), 1
  local work = { side = side, byGiver = {} }
  marked = work
  function work.step()
    if work.cancelled or work.ready then return false end
    local stop = min(#ids, pos + 39)
    for i = pos, stop do
      local q = NS.DB.quest(ids[i], side)
      for _, id in ipairs(q and q.starts and q.starts.npc or EMPTY) do
        local list = work.byGiver[id] or {}
        work.byGiver[id] = list
        list[#list + 1] = ids[i]
      end
    end
    pos = stop + 1
    work.ready = pos > #ids
    return not work.ready
  end
  function work.done() return work.ready or work.cancelled end
  function work.cancel() if not work.ready then work.cancelled = true end end
  return work
end

-- Keep one row per quest and all of its local givers. The second return
-- value warns callers when only home quests could be checked.
function PD.questsBy(ids, zoneKey, supplement)
  local out, seen = {}, {}
  local function add(qid, id)
    if not qid then return end
    local row = seen[qid]
    if not row then
      row = { quest = qid, giver = id, givers = {} }
      out[#out + 1], seen[qid] = row, row
    end
    row.givers[id] = true
  end
  local C = startIndex()
  if C then
    for _, id in ipairs(ids) do
      for _, q in ipairs(pcallOf(C, "questsOf", "npc", id) or EMPTY) do
        if isTable(q) and q.role == "starts" then add(q.quest, id) end
      end
      if supplement and supplement.ready then
        for _, qid in ipairs(supplement.byGiver[id] or EMPTY) do add(qid, id) end
      end
    end
    return out, false
  end
  local want = {}
  for _, id in ipairs(ids) do want[id] = true end
  local D = NS.DB
  local z = PD.zone(zoneKey)
  for _, qid in ipairs(z and isTable(z.quests) and z.quests or EMPTY) do
    local q = isTable(D) and isFn(D.quest) and D.quest(qid) or nil
    local st = isTable(q) and isTable(q.starts) and q.starts.npc or EMPTY
    for _, g in ipairs(st) do
      if want[g] then add(qid, g) end
    end
  end
  return out, true
end

---------------------------------------------------------------------------------------------------------------
-- Flights: the game's routes (cost, length) with the times measured in WoW Forever (the Compendium part), then the
-- timed trips that pass through other points
---------------------------------------------------------------------------------------------------------------

function PD.flightsFrom(f)
  local out, on = {}, {}
  local C = part("Compendium")
  for _, r in ipairs(kcall("flightRoutes", f.id) or EMPTY) do
    local to = kcall("flightPoint", r.to)
    if isTable(to) then
      on[r.to] = true
      local t = C and pcallOf(C, "flightTime", f.id, r.to) or nil
      out[#out + 1] = { to = to, cost = r.cost, yards = r.yards, seconds = isTable(t) and t.seconds or nil,
        flights = isTable(t) and t.flights or nil, sk = tonumber(r.yards) or 0 }
    end
  end
  table.sort(out, function(a, b) return a.sk < b.sk end)
  local more = {}
  for _, t in ipairs(C and pcallOf(C, "flightTimes", f.id) or EMPTY) do
    if isTable(t) and not on[t.to] then
      local to = kcall("flightPoint", t.to)
      if isTable(to) then
        more[#more + 1] = { to = to, seconds = t.seconds, flights = t.flights, through = true, sk = tonumber(t.seconds) or 0 }
      end
    end
  end
  table.sort(more, function(a, b) return a.sk < b.sk end)
  for _, r in ipairs(more) do out[#out + 1] = r end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Letting go
---------------------------------------------------------------------------------------------------------------

function PD.free()
  if marked then marked.cancel() marked = nil end
  for _, S in pairs(scans) do if not S.ready then S.cancelled = true end end
  scans, scanOrder = {}, {}
  allIds = nil
  townsKept, contKept = {}, {}
  placesBy, doorsBy, byMapKey = nil, nil, nil
  topByName, zoneAreaKept, subsKept = nil, {}, {}
  topIds, topBuild = nil, nil
  if not LI.ready then LI.byMap, LI.pos, LI.creatures, LI.queue, LI.step = {}, 1, nil, nil, creatureStep end
  knownMaps, bareKept, revealKept, floorKey = {}, {}, {}, nil
  mapSideKept, cityKept, compIds, rowForKept = {}, {}, nil, {}
end
-- the level index too (tests)
function PD.reset()
  PD.free()
  LI.ready, LI.byMap, LI.pos, LI.missing, LI.creatures, LI.queue = false, {}, 1, nil, nil, nil
  LI.step = creatureStep
  questLv, counts, visibility = {}, {}, nil
  knownMaps, bareKept, revealKept, floorKey = {}, {}, {}, nil
end
function PD.scansKept() local n = 0 for _ in pairs(scans) do n = n + 1 end return n end

return PD
