-- Kobold's Candle: where a quest's objectives are (PLAN.md M8, contract in 5c "Where"). Pure logic over NS.DB: no
-- game call, nothing read from another module at load.
--
--   Where.targets(q, side) -> { { objective = i | nil, role = "objective" | "need" | "given", kind = "npc" |
--       "object" | "item", id, name, n, sources = { source, ... } } }
--     a source = { how = "kill" | "use" | "drop" | "vendor" | "object" | "credit", kind = "npc" | "object", id, name,
--       level, levelMax, rank, side, places = { { map, zoneKey, zone, spots = n } }, spots = total, unmapped = n,
--       chance = percent | nil, chanceFrom = "server" | "observed" | "fix" | nil }   (a "drop" source only)
--     An NPC or object objective is its own one source ("kill" / "use"; a kill credit's NPC is "credit"). An item
--     objective lists the NPCs it drops from ("drop", with the mob's level), its vendors ("vendor") and the objects
--     it is found in ("object"). `needItems` (role "need") and `sourceItem` (role "given") are listed the same way.
--     Reputation, area and spell objectives have no target and are not listed. Sources come home zone first (the
--     quest's own map), then those with a known spot, then the highest drop chance first (sources with no chance
--     after those with one), then by the number of known spots, then by id; places by home, spots, map.
--     DB.questChances resolves a rate before any ranking. A source with no usable rate keeps its places.
--   Where.vendorItem(itemId, env) -> the item id if sold, nil otherwise (for objective rows).
--   Where.auctionItem(itemId) -> the item id if players can trade it (auction house), nil otherwise.
--   Where.buyItem(itemId, env) -> the item id if sold by a vendor or tradable, nil otherwise.
--   Where.vendor(itemId, env) -> { id, name, side, zone, at, price, count, sale } or nil (on demand).
--   Where.drops(item) -> { { id, chance, from }, ... }   an item record's droppers, the highest chance first, those
--     without a chance last in the data's order
--   Where.spots(kind, id [, map]) -> { { map, x, y } }   every known spot of an NPC or object (x, y 0 to 100; a
--     (-1, -1) spawn, "on this map, place not known", is never one: a place's `spots` counts only these)
--   Where.thin(spots, max) -> spots   at most max (25 by default) of the given spots, spread over the area: the one
--     nearest the middle first, then each time the one farthest from those already kept (farthest-point sampling).
--     Ties go to the earlier spot, so the same input always gives the same result; the result keeps the input's
--     order and its own tables (no spot is made up).
--   Where.pinEntry(source, map, quest [, text]) -> the table NS.Pins.add takes: { kind = "objective" | "source",
--     map, x, y, spots = { {x, y}, ... } (at most Where.MAX), text, quest, key = "n:<id>" | "o:<id>" } | nil
--   Where.summary(side) -> counts over every shipped quest (the M8 report: objectives with a spot, item objectives
--     with a source, nothing known, the largest spot count before thinning)
--
-- The spots are QuestieDB's (2.1), the same data Questie draws from; Forever's new content is still being filled in,
-- so many objectives have none: the pane says so ("place not known"), it never guesses. The NPC and object records
-- carry no origin of their own, so a target is marked `~` when the quest's objectives are the original game's
-- (`q.src.objectives == "classic"`); the pane and Model do that, not this file.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Where = {}
NS.Where = Where

Where.MAX = 25

local type, pairs, ipairs, tonumber, floor = type, pairs, ipairs, tonumber, math.floor

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
local function DB() return NS.DB end
local function rec(kind, id, side)
  local d = DB()
  local fn = d and d[kind]
  if type(fn) ~= "function" then return nil end
  local ok, r = pcall(fn, id, side)
  return ok and type(r) == "table" and r or nil
end

-- The quest's own map: its zone, else its home zone's map
local function homeMap(q)
  if type(q) ~= "table" then return nil end
  if type(q.zone) == "number" then return q.zone end
  if type(q.home) == "string" then
    local m = tonumber(q.home:match("^m(%d+)$"))
    if m then return m end
    local d = DB()
    local z = d and type(d.zone) == "function" and d.zone(q.home) or nil
    if type(z) == "table" and type(z.map) == "number" then return z.map end
  end
  return nil
end
Where.homeMap = homeMap

local function zoneOf(map)
  local key = "m" .. map
  local d = DB()
  local z = d and type(d.zone) == "function" and d.zone(key) or nil
  if type(z) == "table" then return key, z.name or ("map " .. map) end
  return nil, "map " .. map
end

-- A spot is a pair of numbers in 0..100. The data writes (-1, -1) for "on this map, place not known" (dungeon, raid
-- and unlisted maps; review R19 / LG5): such a spawn says which map, never where on it.
local function goodSpot(p)
  if type(p) ~= "table" then return nil end
  local x, y = tonumber(p[1] or p.x), tonumber(p[2] or p.y)
  if not x or not y or x < 0 or x > 100 or y < 0 or y > 100 then return nil end
  return x, y
end
Where.goodSpot = goodSpot

-- A vendor is evidence of a sale. A buy value by itself or an item category is not.
-- The quest list and Crafts each have sellers the other lacks. The visitor may stop
-- after the first match when painting. Only a hover or a press needs all the spots.
local function read(t, key, ...)
  if type(t) ~= "table" or type(t[key]) ~= "function" then return nil end
  local ok, a, b, c = pcall(t[key], ...)
  if ok then return a, b, c end
  return nil
end
local function sellers(item, side, visit)
  if type(item) ~= "number" or item <= 0 or read(NS.Wiki, "hidden", "item", item) then return end
  local k = rawget(_G, "KoboldDB")
  local cp = read(k, "part", "Compendium")
  local seen = {}
  local function one(id, sale)
    if type(id) ~= "number" or id <= 0 or seen[id] then return end
    seen[id] = true
    if read(NS.Wiki, "hidden", "creature", id) then return end
    return visit(id, sale, cp)
  end
  for _, sale in ipairs(list(read(k, "sellers", item))) do
    if type(sale) == "table" and one(sale.npc, sale) then return true end
  end
  local q = rec("item", item, side)
  for _, id in ipairs(list(q and q.vendors)) do if one(id) then return true end end
end

function Where.vendorItem(item, env)
  if sellers(item, env and env.side, function() return true end) then return item end
  return nil
end

-- An item players can sell each other: the Items part's record is unbound (0) or binds only when equipped (2) or
-- used (3). The owner, 2026-12-27: "buyable would be tradable on ah". nil without the Items part: no guess.
function Where.auctionItem(item)
  if type(item) ~= "number" or item <= 0 or read(NS.Wiki, "hidden", "item", item) then return nil end
  local it = read(rawget(_G, "KoboldDB"), "item", item)
  local b = type(it) == "table" and tonumber(it.bonding) or nil
  if b == 0 or b == 2 or b == 3 then return item end
  return nil
end

-- Sold by a vendor or tradable on the auction house: the objective rows' coin and the quest's "Buyable".
function Where.buyItem(item, env)
  return Where.vendorItem(item, env) or Where.auctionItem(item)
end

-- Compare positions in yards, including a closer vendor over a zone boundary. When
-- positions cannot be compared, prefer this map, then another known map, then a name.
-- A seller for the other faction is only shown if there is no other choice.
function Where.vendor(item, env)
  env = env or {}
  local map, x, y = read(env, "spot")
  local land, north, west
  if map and x and y then land, north, west = read(DB(), "mapWorld", map, x, y) end
  local best, rank, dist
  local function consider(id, npc, sale, team, m, point)
    local a, b = goodSpot(point)
    local key = m and ("m" .. m)
    local z = key and rec("zone", key)
    if m and (not a or not z or read(NS.Model, "placeHidden", key, z)) then return end
    local r, d = 3, 0
    if m then
      local continent, n, w = read(DB(), "mapWorld", m, a, b)
      if land and continent == land and n and w and north and west then
        r, d = 0, (n - north)^2 + (w - west)^2
      elseif m == (map or env.map) then
        r = 1
        if x and y then d = (a - x)^2 + (b - y)^2 end
      else r = 2 end
    end
    if (team == "H" or team == "A") and env.side and env.side ~= team then r = r + 4 end
    if best and (r > rank or (r == rank and (d > dist or (d == dist and id >= best.id)))) then return end
    rank, dist = r, d
    local name = npc.name or ("Vendor " .. id)
    best = { id = id, name = name, sale = sale, side = team, zone = z and z.name,
      at = m and { map = m, zone = key, x = a, y = b, label = name } }
  end
  sellers(item, env.side, function(id, sale, cp)
    local npc = rec("npc", id, env.side) or read(cp, "creature", id) or {}
    local kind = read(cp, "kind", id)
    local team = (kind and kind.side) or npc.side
    consider(id, npc, sale, team)
    if npc.map then consider(id, npc, sale, team, npc.map, npc) end
    for _, p in ipairs(Where.spots("npc", id)) do consider(id, npc, sale, team, p.map, p) end
  end)
  if not best then return nil end
  -- A (-1, -1) spawn inside a dungeon identifies the floor but cannot support a marker.
  if not best.at then
    local npc = rec("npc", best.id, env.side)
    local floors = read(NS.Model, "dungeonMaps") or {}
    for m in pairs(npc and npc.spawns or {}) do
      local key = floors[m] or ("m" .. m)
      local z = rec("zone", key)
      if z and not read(NS.Model, "placeHidden", key, z) and (not best.zone or z.name < best.zone) then
        best.zone, best.area = z.name, { zone = key, label = best.name }
      end
    end
  end
  local it = read(rawget(_G, "KoboldDB"), "item", item)
  if it and type(it.buy) == "number" and it.buy > 0 then
    best.price, best.count = it.buy, tonumber(it.buy_count) or 1
  end
  return best
end

-- The places of one NPC or object: { { map, zoneKey, zone, spots } }, total, unmapped. `spots` counts the good spots
-- only: a map whose spawns are all (-1, -1) is a place with spots = 0 (the map is known, the place on it is not).
local function placesOf(r, home)
  local out, total = {}, 0
  for map, pts in pairs(type(r.spawns) == "table" and r.spawns or {}) do
    local any = type(pts) == "table" and #pts > 0
    local n = 0
    if any then for _, p in ipairs(pts) do if goodSpot(p) then n = n + 1 end end end
    if type(map) == "number" and any then
      local key, name = zoneOf(map)
      out[#out + 1] = { map = map, zoneKey = key, zone = name, spots = n }
      total = total + n
    end
  end
  local unmapped = 0
  for _, pts in pairs(type(r.unmapped) == "table" and r.unmapped or {}) do
    unmapped = unmapped + (type(pts) == "table" and #pts or 0)
  end
  table.sort(out, function(a, b)
    if (a.map == home) ~= (b.map == home) then return a.map == home end
    if a.spots ~= b.spots then return a.spots > b.spots end
    return a.map < b.map
  end)
  return out, total, unmapped
end

local function source(how, kind, id, side, home)
  local r = rec(kind, id, side)
  local s = { how = how, kind = kind, id = id, name = (r and r.name) or (kind .. " " .. id), known = r ~= nil }
  if r and kind == "npc" then
    s.level, s.levelMax, s.rank, s.side = r.minLevel, r.maxLevel, r.rank, r.side
  end
  if r then s.places, s.spots, s.unmapped = placesOf(r, home)
  else s.places, s.spots, s.unmapped = {}, 0, 0 end
  s.home = s.places[1] ~= nil and s.places[1].map == home or false
  return s
end

local HOW_ORDER = { kill = 1, use = 1, credit = 1, drop = 2, object = 3, vendor = 4 }
local function sortSources(srcs)
  table.sort(srcs, function(a, b)
    if a.home ~= b.home then return a.home end
    if (a.spots > 0) ~= (b.spots > 0) then return a.spots > 0 end
    local ca, cb = a.chance or -1, b.chance or -1
    if ca ~= cb then return ca > cb end
    if a.spots ~= b.spots then return a.spots > b.spots end
    if HOW_ORDER[a.how] ~= HOW_ORDER[b.how] then return HOW_ORDER[a.how] < HOW_ORDER[b.how] end
    return a.id < b.id
  end)
  return srcs
end

local function dropChances(it)
  local d = DB()
  if d and type(d.questChances) == "function" then return d.questChances(it) end
  return it and type(it.chance) == "table" and it.chance or {}, it and type(it.chanceSrc) == "table" and it.chanceSrc or {}
end

local function itemSources(id, side, home)
  local it = rec("item", id, side)
  local srcs, seen = {}, {}
  local chance, from = dropChances(it)
  local function add(how, kind, sid)
    sid = tonumber(sid)
    local k = how .. kind .. tostring(sid)
    if sid and not seen[k] then
      seen[k] = true
      local s = source(how, kind, sid, side, home)
      if how == "drop" and type(chance[sid]) == "number" then s.chance, s.chanceFrom = chance[sid], from[sid] end
      srcs[#srcs + 1] = s
    end
  end
  if it then
    for _, n in ipairs(list(it.drops)) do add("drop", "npc", n) end
    for _, o in ipairs(list(it.objects)) do add("object", "object", o) end
    for _, n in ipairs(list(it.vendors)) do add("vendor", "npc", n) end
  end
  return sortSources(srcs), it
end

function Where.drops(it)
  local out = {}
  if type(it) ~= "table" then return out end
  local chance, from = dropChances(it)
  for i, n in ipairs(list(it.drops)) do
    n = tonumber(n)
    if n then
      local c = chance[n]
      out[#out + 1] = { id = n, chance = type(c) == "number" and c or nil, from = from[n], order = i }
    end
  end
  table.sort(out, function(a, b)
    local ca, cb = a.chance or -1, b.chance or -1
    if ca ~= cb then return ca > cb end
    return a.order < b.order
  end)
  return out
end

function Where.targets(q, side)
  local out = {}
  if type(q) ~= "table" then return out end
  side = side == "H" and "H" or (side == "A" and "A" or nil)
  local home = homeMap(q)
  for i, o in ipairs(list(q.objectives)) do
    if type(o) == "table" and tonumber(o.id) then
      local id = tonumber(o.id)
      if o.kind == "npc" or o.kind == "credit" then
        local s = source(o.kind == "credit" and "credit" or "kill", "npc", id, side, home)
        out[#out + 1] = { objective = i, role = "objective", kind = "npc", id = id, name = s.name, n = o.n,
          text = o.text, credit = o.kind == "credit" or nil, sources = { s } }
      elseif o.kind == "object" then
        local s = source("use", "object", id, side, home)
        out[#out + 1] = { objective = i, role = "objective", kind = "object", id = id, name = s.name, n = o.n,
          text = o.text, sources = { s } }
      elseif o.kind == "item" then
        local srcs, it = itemSources(id, side, home)
        out[#out + 1] = { objective = i, role = "objective", kind = "item", id = id,
          name = (it and it.name) or ("item " .. id), n = o.n, text = o.text, sources = srcs }
      end
    end
  end
  local function extra(id, role)
    id = tonumber(id)
    if not id then return end
    local srcs, it = itemSources(id, side, home)
    out[#out + 1] = { role = role, kind = "item", id = id, name = (it and it.name) or ("item " .. id), sources = srcs }
  end
  for _, id in ipairs(list(q.needItems)) do extra(id, "need") end
  if q.sourceItem then extra(q.sourceItem, "given") end
  -- An item objective with no source of its own (the player makes it, "Fetch 'n' Fletch": seen in game 2026-12-22)
  -- is found through the items the quest needs: their sources stand in, each naming its item (`through`).
  local lent = nil
  for _, t in ipairs(out) do
    -- (never the item the giver hands over: that one is carried, not looked for)
    if t.role == "objective" and t.kind == "item" and #t.sources == 0 and t.id ~= tonumber(q.sourceItem) then
      if not lent then
        lent = {}
        for _, n in ipairs(out) do
          if n.role == "need" then
            for _, s in ipairs(n.sources) do
              local c = {}
              for k, v in pairs(s) do c[k] = v end
              c.through, c.throughId = n.name, n.id
              lent[#lent + 1] = c
            end
          end
        end
      end
      if #lent > 0 then t.sources, t.lent = sortSources(lent), true end
    end
  end
  return out
end

function Where.spots(kind, id, map)
  local out = {}
  if kind ~= "npc" and kind ~= "object" then return out end
  local r = rec(kind, tonumber(id))
  if not r or type(r.spawns) ~= "table" then return out end
  local maps = {}
  for m in pairs(r.spawns) do
    if type(m) == "number" and (map == nil or m == map) then maps[#maps + 1] = m end
  end
  table.sort(maps)
  for _, m in ipairs(maps) do
    for _, p in ipairs(list(r.spawns[m])) do
      local x, y = goodSpot(p)            -- (-1, -1) is "place not known", never a spot (review LG5)
      if x then out[#out + 1] = { map = m, x = x, y = y } end
    end
  end
  return out
end

local function xyOf(s)
  if type(s) ~= "table" then return nil end
  local x, y = tonumber(s.x or s[1]), tonumber(s.y or s[2])
  if not x or not y then return nil end
  return x, y, s.map
end

function Where.thin(spots, max)
  max = tonumber(max) or Where.MAX
  max = floor(max)
  local pts = {}
  for _, s in ipairs(type(spots) == "table" and spots or {}) do
    local x, y, m = xyOf(s)
    if x then pts[#pts + 1] = { s = s, x = x, y = y, m = m } end
  end
  if max < 1 then return {} end
  if #pts <= max then
    local out = {}
    for i, p in ipairs(pts) do out[i] = p.s end
    return out
  end
  local FAR = 1e12
  local function d2(a, b)
    if a.m ~= b.m then return FAR end
    local dx, dy = a.x - b.x, a.y - b.y
    return dx * dx + dy * dy
  end
  -- start: the spot nearest the middle of them all (a pin's spots are on one map)
  local sx, sy = 0, 0
  for _, p in ipairs(pts) do sx, sy = sx + p.x, sy + p.y end
  local mid = { x = sx / #pts, y = sy / #pts, m = pts[1].m }
  local first, best = 1, nil
  for i, p in ipairs(pts) do
    local dx, dy = p.x - mid.x, p.y - mid.y
    local d = dx * dx + dy * dy
    if best == nil or d < best then first, best = i, d end
  end
  local kept, near = { [first] = true }, {}
  for i, p in ipairs(pts) do near[i] = d2(p, pts[first]) end
  local n = 1
  while n < max do
    local pick, far = nil, -1
    for i = 1, #pts do
      if not kept[i] and near[i] > far then pick, far = i, near[i] end
    end
    if not pick then break end
    kept[pick] = true
    n = n + 1
    for i, p in ipairs(pts) do
      if not kept[i] then
        local d = d2(p, pts[pick])
        if d < near[i] then near[i] = d end
      end
    end
  end
  local out = {}
  for i, p in ipairs(pts) do if kept[i] then out[#out + 1] = p.s end end
  return out
end

function Where.pinEntry(src, map, quest, text)
  if type(src) ~= "table" or (src.kind ~= "npc" and src.kind ~= "object") then return nil end
  map = tonumber(map)
  if not map then return nil end
  local thin = Where.thin(Where.spots(src.kind, src.id, map), Where.MAX)
  if #thin == 0 then return nil end
  local spots = {}
  for i, s in ipairs(thin) do spots[i] = { s.x, s.y } end
  return { kind = src.how == "vendor" and "source" or "objective", map = map, x = spots[1][1], y = spots[1][2],
    spots = spots, text = text or src.name, quest = tonumber(quest), key = (src.kind == "npc" and "n:" or "o:") .. src.id }
end

-- Counts over every shipped quest for one side (the report of M8; tests/lua/where_test.lua prints it).
function Where.summary(side)
  local d = DB()
  local c = { quests = 0, objectives = 0, withSpot = 0, items = 0, itemsWithSource = 0, itemsWithSpot = 0,
    nothing = 0, noTarget = 0, targets = 0, largest = 0, largestKey = false, sources = 0, errors = 0,
    byKind = {}, extra = 0, extraWithSource = 0 }
  if not d or type(d.questIds) ~= "function" then return c end
  for _, id in ipairs(d.questIds()) do
    local q = d.quest(id, side)
    if q then
      c.quests = c.quests + 1
      for _, o in ipairs(list(q.objectives)) do
        c.objectives = c.objectives + 1
        c.byKind[o.kind or "?"] = (c.byKind[o.kind or "?"] or 0) + 1
      end
      local ok, ts = pcall(Where.targets, q, side)
      if not ok then
        c.errors = c.errors + 1
      else
        local targeted = {}
        for _, t in ipairs(ts) do
          c.targets = c.targets + 1
          local any, spot = #t.sources > 0, false
          for _, s in ipairs(t.sources) do
            c.sources = c.sources + 1
            for _, p in ipairs(s.places) do
              if p.spots > 0 then spot = true end
              if p.spots > c.largest then c.largest, c.largestKey = p.spots, s.kind .. ":" .. s.id .. "@" .. p.map end
            end
          end
          if t.role == "objective" then
            targeted[t.objective] = true
            if spot then c.withSpot = c.withSpot + 1 end
            if t.kind == "item" then
              c.items = c.items + 1
              if any then c.itemsWithSource = c.itemsWithSource + 1 end
              if spot then c.itemsWithSpot = c.itemsWithSpot + 1 end
            end
            if not spot then c.nothing = c.nothing + 1 end
          else
            c.extra = c.extra + 1
            if any then c.extraWithSource = c.extraWithSource + 1 end
          end
        end
        for i in ipairs(list(q.objectives)) do if not targeted[i] then c.noTarget = c.noTarget + 1 end end
      end
    end
  end
  return c
end
