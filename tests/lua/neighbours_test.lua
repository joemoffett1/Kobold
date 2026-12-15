-- needs: kobold-db
-- Neighbouring zones' marks, the logic (Marks.lua: Marks.rect, Marks.toMap, Marks.neighbours, Marks.nearJob; owner
-- 2026-12-14, notes/neighbours.md). On the REAL map rectangles of the data addon (KoboldDB.mapWorld / worldMap: the
-- client's UiMapAssignment rectangles), with stand-in quests for the job. What these checks hold:
--   * a place converted from one map to another lands where the thing stands: round trips on every map; a creature
--     the data records on BOTH Arathi Highlands and The Hinterlands lands on its other record; every flight point the
--     data places on a zone lands on its continent record;
--   * the neighbours come from the rectangles and the reveal table (overlap, same world, outdoor maps only: no city,
--     continent or indoor map is a source or has neighbours), Alterac's six;
--   * the job: slices with a counted budget, only the part inside the picture read, the reads kept for the session (a
--     Track click reads nothing again), the same layers, tracked rule and open quest, the quest's own colour, nothing
--     drawn twice (against the shown map and between neighbours), the cap ranked over every neighbour, the hover.
--   luajit tests/lua/neighbours_test.lua KoboldsCandle
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local kdb = dofile(here .. "kdb.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function eq(got, want, name)
  return check(got == want, name .. " (got " .. string.format("%q", tostring(got)) .. ", wanted " .. string.format("%q", tostring(want)) .. ")")
end

local okLoad, why = kdb.load()
if not okLoad then io.stdout:write("neighbours_test: skipped, " .. tostring(why) .. "\n") os.exit(0) end
local K = KoboldDB
local KQ = K.part("Quests")

KoboldsCandleNS = {}
local NS = KoboldsCandleNS
-- the data as DB.lua hands it on (its zone list and records, its two map calls)
NS.DB = { mapWorld = K.mapWorld, worldMap = K.worldMap, mapLand = K.mapLand, zones = KQ.zones, zone = KQ.zone,
  quest = function() return nil end }
-- the shipped map reveal table, as DB.lua hands it on (NS.DataMaps): an outdoor map is one with reveal pieces
NS.DataMaps = K.revealTable()
local function outdoorData(m) local t = NS.DataMaps[m] return type(t) == "table" and #t > 0 and m ~= 2652 end
assert(loadfile(dir .. "/Marks.lua"))("KoboldsCandle", NS)
local Mk = NS.Marks

-- ================================================================ the conversion
local maps = {}
for _, key in ipairs(KQ.zones()) do
  local z = KQ.zone(key)
  if z and z.map and Mk.rect(z.map) then maps[#maps + 1] = z.map end
end
check(#maps >= 50, "the data has a rectangle for " .. #maps .. " zone maps")
check(Mk.rect(1416) ~= nil, "Alterac Mountains (1416) has a rectangle")
eq(Mk.rect(999999), nil, "an unknown map has none")
local worst, trips = 0, 0
for _, a in ipairs(maps) do
  for _, b in ipairs(maps) do
    if Mk.rect(a)[1] == Mk.rect(b)[1] then
      for _, p in ipairs({ { 0, 0 }, { 37.5, 62.25 }, { 100, 100 } }) do
        local x, y = Mk.toMap(a, p[1], p[2], b)
        local x2, y2 = Mk.toMap(b, x, y, a)
        trips = trips + 1
        local d = math.max(math.abs(x2 - p[1]), math.abs(y2 - p[2]))
        if d > worst then worst = d end
      end
    end
  end
end
check(worst < 1e-6, "round trips A -> B -> A over " .. trips .. " pairs and points come back (worst " .. worst .. " percent)")
eq(Mk.toMap(1416, 50, 50, 1414), nil, "a place on another world's map: nil (Alterac on Kalimdor)")

-- a creature the data records on two maps at the same spot: Horde Warbringer (15350), Arathi Highlands 73.5, 29.1 and
-- The Hinterlands 50.3, 89.6 (the data's own two records; 0.13 yards apart in the world)
do
  local r = KQ.npc(15350)
  local a = r and r.spawns and r.spawns[1417] and r.spawns[1417][1]
  local b = r and r.spawns and r.spawns[1425] and r.spawns[1425][1]
  check(a and b, "Horde Warbringer is recorded on Arathi Highlands and The Hinterlands")
  if a and b then
    local x, y = Mk.toMap(1417, a[1], a[2], 1425)
    check(math.abs(x - b[1]) < 0.1 and math.abs(y - b[2]) < 0.1, string.format(
      "its Arathi record put on The Hinterlands lands on its Hinterlands record (%.2f, %.2f against %.2f, %.2f)", x, y, b[1], b[2]))
  end
end
-- every flight point the data places on a zone and on its continent (the client's own two positions, 2 decimals)
do
  local n, bad, worstF = 0, 0, 0
  for id = 1, 4000 do
    local f = K.flightPoint(id)
    if f and f.map and f.x and f.cmap and f.cx and Mk.rect(f.map) and Mk.rect(f.cmap) then
      local x, y = Mk.toMap(f.map, f.x, f.y, f.cmap)
      n = n + 1
      local d = math.max(math.abs(x - f.cx), math.abs(y - f.cy))
      if d > worstF then worstF = d end
      if d > 0.06 then bad = bad + 1 end
    end
  end
  check(n >= 50 and bad == 0, string.format("%d flight points: zone place put on the continent lands on the continent record (worst %.3f percent)", n, worstF))
end


-- ================================================================ which maps: outdoor ones only, from the data
local nbs = Mk.neighbours(1416, { side = "H" })
local names = {}
for _, nb in ipairs(nbs) do names[#names + 1] = nb.name end
table.sort(names)
eq(table.concat(names, ", "), "Arathi Highlands, Hillsbrad Foothills, Silverpine Forest, The Hinterlands, Tirisfal Glades, Western Plaguelands",
  "Alterac Mountains' neighbours (Undercity is a city: none of its people)")
for _, nb in ipairs(nbs) do
  local c = nb.clip
  check(c[1] >= 0 and c[2] >= 0 and c[3] <= 100 and c[4] <= 100 and c[3] > c[1] and c[4] > c[2], nb.name .. ": its clip is a part of its map")
  local x, y = Mk.toMap(nb.map, (c[1] + c[3]) / 2, (c[2] + c[4]) / 2, 1416)
  check(x >= 0 and x <= 100 and y >= 0 and y <= 100, nb.name .. ": the clip's middle is on Alterac's picture")
end
-- the six capitals have no reveal pieces in the data (the client's own flag), nor the continents
for _, m in ipairs({ 1453, 1454, 1455, 1456, 1457, 1458, 1414, 1415 }) do
  eq(Mk.outdoor(m), false, "map " .. m .. " is not outdoor by the data")
  eq(#Mk.neighbours(m, {}), 0, "map " .. m .. " shown: no neighbours")
end
eq(Mk.outdoor(1420), true, "Tirisfal Glades is outdoor by the data")
eq(Mk.outdoor(2652), false, "Shen'dralas is left out (Marks.NEAR_NOT: the owner's ruling; the data cannot tell it)")
do
  local function has(map, name) for _, nb in ipairs(Mk.neighbours(map, {})) do if nb.name == name then return true end end return false end
  eq(has(1420, "Undercity"), false, "Tirisfal Glades: Undercity is no neighbour")
  eq(has(1411, "Orgrimmar"), false, "Durotar: Orgrimmar is no neighbour")
  local all = true
  for _, nb in ipairs(Mk.neighbours(1413, {})) do if not outdoorData(nb.map) then all = false end end
  check(all and has(1413, "Mulgore"), "The Barrens' neighbours are outdoor zones only, Mulgore among them")
  eq(has(1413, "Shen'dralas"), false, "The Barrens: Shen'dralas is no neighbour")
end
-- the rule over every map
do
  local wrong = 0
  for _, a in ipairs(maps) do
    local listed = {}
    for _, nb in ipairs(Mk.neighbours(a, {})) do listed[nb.map] = true end
    local ra = Mk.rect(a)
    for _, b in ipairs(maps) do
      if b ~= a then
        local rb = Mk.rect(b)
        local want = false
        if ra[1] == rb[1] then
          local aT, aB, aL, aR = math.max(ra[2], ra[4]), math.min(ra[2], ra[4]), math.max(ra[3], ra[5]), math.min(ra[3], ra[5])
          local bT, bB, bL, bR = math.max(rb[2], rb[4]), math.min(rb[2], rb[4]), math.max(rb[3], rb[5]), math.min(rb[3], rb[5])
          local over = math.min(aT, bT) > math.max(aB, bB) and math.min(aL, bL) > math.max(aR, bR)
          local holds = bT >= aT and bB <= aB and bL >= aL and bR <= aR
          want = over and not holds and outdoorData(a) and outdoorData(b)
        end
        if (listed[b] == true) ~= want then wrong = wrong + 1 end
      end
    end
  end
  eq(wrong, 0, "every map's neighbours follow the rule (overlap, one world, both outdoor, not the map around it)")
end
do   -- without the reveal table nothing is told apart: no neighbours at all
  local was = NS.DataMaps
  NS.DataMaps = nil
  Mk.forgetNeighbours()
  eq(#Mk.neighbours(1416, {}), 0, "no reveal table: no neighbours")
  NS.DataMaps = was
  Mk.forgetNeighbours()
end

-- ================================================================ the job, on stand-in quests
-- Alterac Mountains shown (1416, "A"); Hillsbrad Foothills (1424, "B") and Silverpine Forest (1421, "C") its
-- neighbours; Undercity (1458, "U") a city. Places are in each map's own units.
local ax, ay = Mk.toMap(1424, 50, 10, 1416)
check(ax and ax >= 0 and ax <= 100 and ay >= 0 and ay <= 100, "Hillsbrad 50, 10 lies on Alterac's picture")
local _, by = Mk.toMap(1424, 50, 80, 1416)
check(by > 100, "Hillsbrad 50, 80 does not")
-- a place of Alterac's picture that both Hillsbrad's and Silverpine's pictures show (for one person in two zones)
local both
for gx = 2, 98, 2 do for gy = 2, 98, 2 do
  if not both then
    local hx, hy = Mk.toMap(1416, gx, gy, 1424)
    local sx, sy = Mk.toMap(1416, gx, gy, 1421)
    if hx >= 5 and hx <= 95 and hy >= 5 and hy <= 95 and sx >= 5 and sx <= 95 and sy >= 5 and sy <= 95 then
      both = { a = { gx, gy }, b = { hx, hy }, c = { sx, sy } }
    end
  end
end end
check(both ~= nil, "a place of Alterac's picture shows both Hillsbrad and Silverpine")

local ZONES = { A = { key = "A", name = "Alterac Mountains", map = 1416, kind = "zone" },
  B = { key = "B", name = "Hillsbrad Foothills", map = 1424, kind = "zone" },
  C = { key = "C", name = "Silverpine Forest", map = 1421, kind = "zone" },
  U = { key = "U", name = "Undercity", map = 1458, kind = "zone" } }
local MAPZONE = { [1416] = "A", [1424] = "B", [1421] = "C", [1458] = "U" }
local calls
local function g(key, x, y, mark, ids, rank)
  return { key = key, keys = { key }, x = x, y = y, name = key, givers = { key }, ids = ids or { 11 }, mark = mark or "take", rank = rank or 1 }
end
local function job(opts)
  opts = opts or {}
  calls = { markers = 0, rows = 0, targets = 0, spots = 0 }
  NS.DB = { mapWorld = K.mapWorld, worldMap = K.worldMap, zones = function() return { "A", "B", "C", "U" } end,
    zone = function(k) return ZONES[k] end, quest = function(id) return { id = id } end }
  NS.DataMaps = { [1416] = { 1 }, [1424] = { 1 }, [1421] = { 1 } }      -- Undercity: none (a city)
  NS.Model = { taggedName = function(id) return "Quest " .. id end }
  local G = opts.givers or { B = { g("n1", 50, 10), g("n2", 50, 80) } }
  NS.View = {
    markers = function(zone)
      calls.markers = calls.markers + 1
      if zone == "A" then return opts.ownGivers or {} end
      return G[zone] or {}
    end,
    rows = function(zone)
      calls.rows = calls.rows + 1
      local r = {}
      for _, m in ipairs(G[zone] or {}) do for _, id in ipairs(m.ids) do r[#r + 1] = { id = id, mark = { mark = m.mark, rank = m.rank } } end end
      return { { rows = r } }
    end,
    objectives = function() return {} end,
  }
  local SP = opts.spots or { [1424] = { [21] = { { map = 1424, x = 40, y = 12 }, { map = 1424, x = 60, y = 90 } } } }
  NS.Where = {
    targets = function(q)
      calls.targets = calls.targets + 1
      return { { role = "objective", objective = 1, kind = "npc", id = q.id, name = "Thing " .. q.id,
        sources = { { kind = "npc", id = q.id, name = "Thing " .. q.id, how = "kill" } } } }
    end,
    spots = function(kind, id, map)
      calls.spots = calls.spots + 1
      if map == 1416 then return opts.ownSpots and opts.ownSpots[id] or {} end
      return (SP[map] or {})[id] or {}
    end,
    thin = function(pts) return pts end,
  }
  Mk.forgetNeighbours()
  if not opts.keep then Mk.forgetNear() end
  local env = opts.env or { side = "H", log = { [21] = "active" }, tracked = { [21] = true } }
  local L = opts.layers or Mk.defaults("window")
  local shown = opts.shown or Mk.build("A", env, { map = 1416, layers = L, open = opts.open })
  local j = Mk.nearJob("A", env, { map = 1416, layers = L, shown = shown, open = opts.open })
  return j, shown, env
end

local j, shown = job()
eq(#j.list, 2, "the stand-in world: two neighbours (Hillsbrad, Silverpine), not the city")
eq(j.done, false, "a new job is not done")
j.run()
eq(j.done, true, "then the job is done")
eq(#j.givers, 1, "the giver inside the picture is kept, the one outside is not")
eq(j.givers[1] and j.givers[1].name, "n1", "the giver kept is the one inside")
check(j.givers[1] and math.abs(j.givers[1].x - ax) < 1e-9 and math.abs(j.givers[1].y - ay) < 1e-9,
  "it is placed on Alterac's map at its converted place")
eq(j.givers[1] and j.givers[1].near.name, "Hillsbrad Foothills", "it carries its real zone")
eq(j.givers[1] and j.givers[1].near.x, 50, "and its place on its own map")
eq(#j.spots, 1, "the objective spot inside the picture is kept, the one outside is not read")
eq(j.spots[1] and j.spots[1].quest, 21, "the spot is the held quest's")
check(j.spots[1] and j.spots[1].colour == shown.colours[21], "the spot's colour is the quest's on the shown map")
check(j.spots[1] and j.spots[1].colour == Mk.SPOT_COLOURS[1], "a quest with places only across the border takes the next free colour")
-- the work, counted: the people reads count the zone's rows and markers; the spot reads count calls and spawn points
local kinds = {}
for _, s in ipairs(j.stepLog) do kinds[#kinds + 1] = s.kind .. ":" .. s.used end
eq(table.concat(kinds, " "), "people:3 spots:4 people:0 spots:2 finish:2", "the steps and their counted work (" .. table.concat(kinds, " ") .. ")")
-- the hover's first line
local tipG = Mk.giverTip(j.givers[1], {})
eq(tipG[1].text, "In Hillsbrad Foothills", "a giver's hover: the first line names its zone")
eq(tipG[2].text, "n1", "then the people")
local tipS = Mk.spotTip(j.spots[1], {})
eq(tipS[1].text, "In Hillsbrad Foothills", "a spot's hover: the first line names its zone")
eq(tipS[3].text, "Quest 21", "then its quest, named by Model.taggedName")
eq(Mk.spotTip({ name = "x", quest = 1 }, {})[1].text, "x", "a zone's own spot: no zone line")

-- the reads are kept for the session: a Track click (a new env with the same contents but the tracked set) reads
-- nothing again and only filters again
do
  local c0 = { markers = calls.markers, rows = calls.rows, targets = calls.targets, spots = calls.spots }
  local env2 = { side = "H", log = { [21] = "active" }, tracked = {} }
  local j2 = Mk.nearJob("A", env2, { map = 1416, layers = Mk.defaults("window"), shown = Mk.build("A", env2, { map = 1416, layers = Mk.defaults("window") }) })
  eq(j2.tasks, 0, "a Track click: nothing to read")
  eq(j2.done, true, "the job is done at once (the last step only)")
  eq(j2.reads.people + j2.reads.quests, 0, "no neighbour read again")
  eq(#j2.spots, 0, "the quest no longer tracked: its spot across the border goes")
  eq(#j2.givers, 1, "the people stay")
  local again = 0
  for k, v in pairs(c0) do if k ~= "markers" and k ~= "rows" then again = again + (calls[k] - v) end end
  eq(again, 0, "no targets or spawn list read for the neighbours")
  -- a quest accepted (the log moved): read again
  local env3 = { side = "H", log = { [21] = "active", [22] = "active" }, tracked = { [21] = true } }
  local j3 = Mk.nearJob("A", env3, { map = 1416, layers = Mk.defaults("window"), shown = Mk.build("A", env3, { map = 1416, layers = Mk.defaults("window") }) })
  check(j3.tasks > 0, "a quest accepted: the reads are done again (" .. j3.tasks .. ")")
end

-- the same layers: spots off, no spot across the border; take off, no giver
local L = Mk.defaults("window")
L.spots, L.take = false, false
j = job({ layers = L })
j.run()
eq(#j.spots + #j.givers, 0, "the layers switched off: nothing across the border either")
-- the tracked rule: a held quest not tracked shows no spot across the border
j = job({ env = { side = "H", log = { [21] = "active" }, tracked = {} } })
j.run()
eq(#j.spots, 0, "the tracked rule: an untracked held quest has no spot across the border")
-- the open quest: shown across the border while it is open, tracked or not (opts.open passed on)
j = job({ env = { side = "H", log = { [21] = "active" }, tracked = {} }, open = 21 })
j.run()
eq(#j.spots, 1, "the open quest's spot shows across the border though it is not tracked")
-- nothing twice: the shown map's own spot of the same quest and thing at the same place
do
  local ownX, ownY = Mk.toMap(1424, 40, 12, 1416)
  j = job({ ownSpots = { [21] = { { map = 1416, x = ownX, y = ownY } } } })
  j.run()
  eq(#j.spots, 0, "a spot the shown map already draws (same quest, thing and place) is not drawn again")
  j, shown = job({ env = { side = "H", log = { [20] = "active", [21] = "active" }, tracked = { [20] = true, [21] = true } },
    ownSpots = { [20] = { { map = 1416, x = 10, y = 10 } }, [21] = { { map = 1416, x = 20, y = 20 } } } })
  j.run()
  check(shown.colours[21] == Mk.SPOT_COLOURS[2], "the shown map handed quest 21 its colour (the second)")
  check(j.spots[1] and j.spots[1].colour == shown.colours[21], "its spot across the border has that same colour")
end
-- nothing twice: the shown map's own giver (same person, same place)
do
  local own = g("n1", ax, ay)
  j = job({ ownGivers = { own } })
  j.run()
  eq(#j.givers, 0, "a person the shown map already draws at that place is not drawn again")
end
-- nothing twice: one person recorded in two neighbours, landing at one place
do
  j = job({ givers = { B = { g("n9", both.b[1], both.b[2]) }, C = { g("n9", both.c[1], both.c[2]) } } })
  j.run()
  eq(#j.givers, 1, "one person in two neighbours at one place: drawn once")
  j = job({ givers = { B = { g("n9", both.b[1], both.b[2]) }, C = { g("n8", both.c[1], both.c[2]) } } })
  j.run()
  eq(#j.givers, 2, "two people at one place: both drawn")
end
-- the cap ranks every neighbour's marks together: spots, then hand-ins, then take, then the rest; nearer first
do
  local B, C = {}, {}
  for i = 1, 6 do B[i] = g("lock" .. i, 20 + i * 8, 5, "lock", { 11 }, 0) end
  C[1] = g("handin", both.c[1], both.c[2], "progress", { 21 }, 5)
  C[2] = g("take", both.c[1] + 3, both.c[2] + 3, "take", { 11 }, 1)
  local was = Mk.NEAR_CAP
  Mk.NEAR_CAP = 4
  j = job({ givers = { B = B, C = C } })
  j.run()
  local names2 = {}
  for _, x in ipairs(j.givers) do names2[x.name] = true end
  eq(#j.spots, 1, "the cap: the held quest's spot is kept first")
  check(names2.handin and names2.take, "a held quest's hand-in and a giver you can take, from the LAST neighbour, are kept")
  local locks = 0
  for k in pairs(names2) do if k:find("^lock") then locks = locks + 1 end end
  eq(locks, 1, "one 'not yet' giver fills the last place")
  eq(j.cut, 5, "the rest counted as cut (5)")
  local worstKept, bestCut = 0, 9
  for _, r in ipairs(j.keptRanks) do if r > worstKept then worstKept = r end end
  for _, r in ipairs(j.cutRanks) do if r < bestCut then bestCut = r end end
  check(worstKept <= bestCut, "no mark cut outranks one kept")
  -- inside a rank, the nearer to the shown zone first
  local keptLock
  for k in pairs(names2) do if k:find("^lock") then keptLock = k end end
  local best, bestName = nil, nil
  for _, x in ipairs(B) do
    local px, py = Mk.toMap(1424, x.x, x.y, 1416)
    local d = (px - 50) ^ 2 + (py - 50) ^ 2
    if px >= 0 and px <= 100 and py >= 0 and py <= 100 and (not best or d < best) then best, bestName = d, x.name end
  end
  eq(keptLock, bestName, "the 'not yet' giver kept is the one nearest the shown zone")
  Mk.NEAR_CAP = was
end
-- never past Marks.CAP with the shown map's own marks
do
  local was = Mk.CAP
  local ownG = {}
  for i = 1, 5 do ownG[i] = g("o" .. i, 10 * i, 50) end
  Mk.CAP = 6
  j = job({ ownGivers = ownG })
  j.run()
  eq(#j.spots + #j.givers, 1, "with Marks.CAP 6 and 5 own marks: one mark across the border")
  Mk.CAP = was
end
-- the budget: a spots step stops once Marks.NEAR_BUDGET work units are spent (one read at least)
do
  local log, sp = { }, { [1424] = {} }
  local tracked = {}
  for id = 30, 59 do
    log[id], tracked[id] = "active", true
    local pts = {}
    for k = 1, 20 do pts[k] = { map = 1424, x = 10 + k * 4, y = 8 } end
    sp[1424][id] = pts
  end
  local was = Mk.NEAR_BUDGET
  Mk.NEAR_BUDGET = 50
  j = job({ env = { side = "H", log = log, tracked = tracked }, spots = sp })
  j.run()
  local over, spotsSteps = 0, 0
  for _, s in ipairs(j.stepLog) do
    if s.kind == "spots" then
      spotsSteps = spotsSteps + 1
      if s.reads > 1 and s.used - 22 >= Mk.NEAR_BUDGET then over = over + 1 end    -- one read here is 22 units
    end
  end
  check(spotsSteps >= 10, "thirty quests' spots are read over several steps (" .. spotsSteps .. ")")
  eq(over, 0, "no spots step goes on past the budget")
  Mk.NEAR_BUDGET = was
end
-- a zone with no neighbour: a job done at once, no work
do
  NS.DB.zones = function() return { "A" } end
  Mk.forgetNeighbours()
  local j0 = Mk.nearJob("A", {}, { map = 1416 })
  eq(j0.done, true, "no neighbour: the job is done at once")
  eq(j0.step(), false, "and has no step")
end

io.stdout:write(string.format("neighbours_test: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
