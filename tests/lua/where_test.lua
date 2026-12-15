-- tests/lua/where_test.lua: NS.Where (PLAN.md M8, 5c "Where") on small made-up records and on the real shipped
-- data, both factions.   luajit tests/lua/where_test.lua KoboldsCandle
-- Exits non-zero on a failure; prints the coverage report and one summary line.

local ADDON = arg[1] or "KoboldsCandle"
local total, failed = 0, 0
local function check(cond, msg)
  total = total + 1
  if not cond then
    failed = failed + 1
    io.write("  FAIL ", msg, "\n")
  end
end

-- ---- 1. made-up records (no game fact: ids and names invented) ------------------------------------------------
do
  KoboldsCandleNS = {}
  local NS = KoboldsCandleNS
  local npcs = {
    [1] = { id = 1, name = "Boar", minLevel = 3, maxLevel = 4, rank = 0, side = "AH",
            spawns = { [10] = { { 10, 10 }, { 12, 11 }, { 50, 50 } }, [20] = { { 5, 5 } } } },
    [2] = { id = 2, name = "Trader", minLevel = 20, maxLevel = 20, side = "H", spawns = { [20] = { { 40, 40 } } } },
    [3] = { id = 3, name = "Ghost", spawns = {}, unmapped = { [999] = { { 1, 1 } } } },
    [4] = { id = 4, name = "Home wolf", spawns = { [30] = { { 1, 2 } } } },
  }
  local objects = { [7] = { id = 7, name = "Crate", spawns = { [10] = { { 30, 30 }, { 31, 31 } } } } }
  local items = {
    [100] = { id = 100, name = "Tusk", drops = { 1, 3 }, objects = { 7 }, vendors = { 2 } },
    [101] = { id = 101, name = "Letter", drops = {}, objects = {}, vendors = {} },
    [102] = { id = 102, name = "Rod", drops = {}, objects = {}, vendors = { 2 } },
  }
  local zones = { m10 = { key = "m10", name = "Tenland", map = 10 }, m30 = { key = "m30", name = "Home", map = 30 } }
  NS.DB = {
    npc = function(id) return npcs[id] end, object = function(id) return objects[id] end,
    item = function(id) return items[id] end, zone = function(k) return zones[k] end,
  }
  dofile(ADDON .. "/Where.lua")
  local W = NS.Where
  local q = { id = 5, zone = 30, objectives = { { kind = "npc", id = 1 }, { kind = "item", id = 100 },
    { kind = "object", id = 7 }, { kind = "rep", id = 87, n = 3000 }, { kind = "area", text = "Scout" },
    { kind = "item", id = 101 }, { kind = "credit", id = 4 }, { kind = "npc", id = 999 } },
    needItems = { 102 }, sourceItem = 101 }
  local t = W.targets(q, "H")
  check(#t == 8, "eight targets: 6 objectives with an id and a target kind, need, given (" .. #t .. ")")
  check(t[1].objective == 1 and t[1].kind == "npc" and t[1].name == "Boar" and #t[1].sources == 1
    and t[1].sources[1].how == "kill", "an NPC objective is its own source")
  local s1 = t[1].sources[1]
  check(s1.level == 3 and s1.levelMax == 4 and s1.spots == 4, "the mob's level and its spot count")
  check(#s1.places == 2 and s1.places[1].map == 10 and s1.places[1].spots == 3 and s1.places[1].zone == "Tenland"
    and s1.places[1].zoneKey == "m10", "places: most spots first, with zone and zone key")
  check(s1.places[2].zoneKey == nil and s1.places[2].zone == "map 20", "a map with no zone in the data")
  local it = t[2]
  check(it.kind == "item" and it.name == "Tusk" and #it.sources == 4, "an item lists drops, objects and vendors")
  local hows = {}
  for _, s in ipairs(it.sources) do hows[#hows + 1] = s.how .. ":" .. s.id end
  check(table.concat(hows, ",") == "drop:1,object:7,vendor:2,drop:3", "sources by spots, then kind: " .. table.concat(hows, ","))
  check(it.sources[4].spots == 0 and it.sources[4].unmapped == 1, "a source with only unmapped spots counts them apart")
  check(t[3].kind == "object" and t[3].sources[1].how == "use" and t[3].sources[1].kind == "object", "an object objective")
  check(t[4].objective == 6 and #t[4].sources == 0, "an item nobody drops or sells: no source")
  check(t[5].credit == true and t[5].sources[1].how == "credit", "a kill credit")
  check(t[5].sources[1].home == true and t[5].sources[1].places[1].map == 30, "the quest's own map marks home")
  check(t[6].name == "npc 999" and #t[6].sources[1].places == 0, "an NPC not in the data: no place, no error")
  check(t[7].role == "need" and t[7].sources[1].how == "vendor", "needItems listed the same way")
  check(t[8].role == "given" and t[8].name == "Letter", "sourceItem listed the same way")
  -- home first among sources
  items[103] = { id = 103, name = "Fur", drops = { 1, 4 }, objects = {}, vendors = {} }
  local t2 = W.targets({ zone = 30, objectives = { { kind = "item", id = 103 } } }, "A")
  check(t2[1].sources[1].id == 4, "a source in the quest's own zone comes first")
  -- drop chances: among sources of the same standing the highest chance first, those without one after
  npcs[5] = { id = 5, name = "Rare wolf", spawns = { [10] = { { 1, 1 } } } }
  npcs[6] = { id = 6, name = "Common wolf", spawns = { [10] = { { 2, 2 }, { 3, 3 } } } }
  npcs[8] = { id = 8, name = "Odd wolf", spawns = { [10] = { { 4, 4 }, { 5, 5 }, { 6, 6 } } } }
  items[104] = { id = 104, name = "Pelt", drops = { 5, 6, 8, 4, 3 }, objects = {}, vendors = { 2 },
    chance = { [5] = 2.5, [6] = 40, [4] = 1, [3] = 99 }, chanceSrc = { [5] = "observed", [6] = "server", [4] = "fix", [3] = "server" } }
  local t3 = W.targets({ zone = 30, objectives = { { kind = "item", id = 104 } } }, "A")
  local order = {}
  for _, s in ipairs(t3[1].sources) do order[#order + 1] = s.how .. ":" .. s.id end
  check(table.concat(order, ",") == "drop:4,drop:6,drop:5,drop:8,vendor:2,drop:3",
    "home first, then the highest chance, then no chance by spots, a source without a spot last: " .. table.concat(order, ","))
  local s3 = t3[1].sources
  check(s3[2].chance == 40 and s3[2].chanceFrom == "server" and s3[3].chance == 2.5 and s3[3].chanceFrom == "observed"
    and s3[1].chance == 1 and s3[1].chanceFrom == "fix", "a drop carries its chance and where the figure is from")
  check(s3[4].chance == nil and s3[4].chanceFrom == nil and s3[5].chance == nil, "no figure: no chance; a vendor never has one")
  local dr = W.drops(items[104])
  check(#dr == 5 and dr[1].id == 3 and dr[2].id == 6 and dr[3].id == 5 and dr[4].id == 4 and dr[5].id == 8
    and dr[5].chance == nil and dr[2].from == "server", "Where.drops: the highest chance first, those without last")
  check(#W.drops(nil) == 0 and #W.drops(items[101]) == 0 and #W.drops({ drops = { 1 } }) == 1, "Where.drops on nothing, no drops, no chances")
  check(t[2].sources[1].chance == nil, "an item record without chances works as before")
  -- spots
  local sp = W.spots("npc", 1)
  check(#sp == 4 and sp[1].map == 10 and sp[4].map == 20, "spots on every map, maps in order")
  check(#W.spots("npc", 1, 20) == 1 and #W.spots("item", 100) == 0 and #W.spots("npc", 12345) == 0, "one map; no spots for an item or unknown")
  -- pin entry
  local e = W.pinEntry(s1, 10, 5)
  check(e and e.kind == "objective" and e.map == 10 and #e.spots == 3 and e.key == "n:1" and e.quest == 5
    and e.x == e.spots[1][1], "pinEntry: one entry with its spots")
  local v = W.pinEntry(it.sources[3], 20, 5)
  check(v and v.kind == "source" and #v.spots == 1, "a vendor's entry is of kind source")
  check(W.pinEntry(s1, 99, 5) == nil and W.pinEntry({ kind = "item", id = 1 }, 10) == nil, "no entry without spots")
  -- thin on made-up points
  local grid = {}
  for i = 0, 29 do for j = 0, 29 do grid[#grid + 1] = { map = 1, x = i * 3, y = j * 3 } end end
  local a = W.thin(grid, 25)
  local b = W.thin(grid, 25)
  check(#a == 25, "thin keeps 25 of 900")
  local same = #a == #b
  for i = 1, #a do if a[i] ~= b[i] then same = false end end
  check(same, "thin is stable")
  local inGrid = true
  local set = {}
  for _, s in ipairs(grid) do set[s] = true end
  for _, s in ipairs(a) do if not set[s] then inGrid = false end end
  check(inGrid, "thin returns the input's own spots")
  local minX, maxX = 100, 0
  for _, s in ipairs(a) do minX, maxX = math.min(minX, s.x), math.max(maxX, s.x) end
  check(minX <= 6 and maxX >= 81, "thin spreads over the area (x " .. minX .. " to " .. maxX .. ")")
  check(#W.thin(grid, 1) == 1 and #W.thin(grid, 0) == 0 and #W.thin({}, 25) == 0 and #W.thin(nil) == 0, "edge sizes")
  check(#W.thin({ { 1, 2 }, { 3, 4 } }) == 2, "positional spots and the default max")
  local cluster = { { x = 1, y = 1 }, { x = 1, y = 1 }, { x = 1, y = 1 }, { x = 90, y = 90 } }
  local c2 = W.thin(cluster, 2)
  check(#c2 == 2 and (c2[1].x == 90 or c2[2].x == 90), "the far spot is kept")
  check(#W.targets(nil) == 0 and #W.targets({}) == 0, "no quest, no targets")
end

-- ---- 2. the real shipped data, both factions -----------------------------------------------------------------
do
  KoboldsCandleNS = {}
  KoboldsCandleNS.saved = function() return { collect = {} } end
  assert(dofile((debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./") .. "kdb.lua").load())   -- the data addon (Kobold DB)
  for _, f in ipairs({ "DB.lua",
                       "Where.lua" }) do
    dofile(ADDON .. "/" .. f)
  end
  local NS = KoboldsCandleNS
  local W, DB = NS.Where, NS.DB
  local t0 = os.clock()
  local reports = {}
  for _, side in ipairs({ "A", "H" }) do
    local c = W.summary(side)
    reports[side] = c
    check(c.errors == 0, side .. ": every quest's targets build (" .. c.errors .. " errors)")
    check(c.quests > 3000, side .. ": quests swept (" .. c.quests .. ")")
    check(c.targets > 0 and c.withSpot > 0 and c.itemsWithSource > 0, side .. ": some targets are placed")
    local pct = function(a, b) return b > 0 and string.format("%.0f%%", 100 * a / b) or "-" end
    local tgt = c.objectives - c.noTarget
    io.write(string.format(
      "  %s: %d quests, %d objectives (%s); %d have a target kind (npc / object / item / credit), %d do not "
      .. "(rep, area, spell).\n      With at least one known spot: %d of %d (%s); nothing known: %d (%s).\n"
      .. "      Item objectives: %d, with a source %d (%s), with a spot %d (%s).\n"
      .. "      Items needed or given: %d, with a source %d. Sources listed: %d. Largest spot count on one map before"
      .. " thinning: %d (%s).\n",
      side, c.quests, c.objectives, (function()
        local parts = {}
        for k, v in pairs(c.byKind) do parts[#parts + 1] = k .. " " .. v end
        table.sort(parts)
        return table.concat(parts, ", ")
      end)(), tgt, c.noTarget, c.withSpot, tgt, pct(c.withSpot, tgt), c.nothing, pct(c.nothing, tgt), c.items,
      c.itemsWithSource, pct(c.itemsWithSource, c.items), c.itemsWithSpot, pct(c.itemsWithSpot, c.items), c.extra,
      c.extraWithSource, c.sources, c.largest, tostring(c.largestKey)))
  end
  io.write(string.format("  sweep of both factions: %.2f s\n", os.clock() - t0))

  -- thin on the largest real set and a few others: at most 25, never invented, stable
  local worst = reports.A.largest >= reports.H.largest and reports.A.largestKey or reports.H.largestKey
  local kind, id, map = tostring(worst):match("^(%a+):(%d+)@(%d+)$")
  local all = W.spots(kind, tonumber(id), tonumber(map))
  check(#all == math.max(reports.A.largest, reports.H.largest), "the largest set read back (" .. #all .. ")")
  local t1 = os.clock()
  local a = W.thin(all, 25)
  local dt = os.clock() - t1
  local b = W.thin(all, 25)
  check(#a == 25, "the largest set thinned to 25")
  local set = {}
  for _, s in ipairs(all) do set[s] = true end
  local own, same = true, #a == #b
  for i, s in ipairs(a) do
    if not set[s] then own = false end
    if b[i] ~= s then same = false end
  end
  check(own and same, "thinned spots are the NPC's own, and the same twice")
  io.write(string.format("  thinning %d spots to 25: %.3f s\n", #all, dt))
  local over, invented, unstable = 0, 0, 0
  local n = 0
  for _, qid in ipairs(DB.questIds()) do
    local q = DB.quest(qid, "H")
    for _, tg in ipairs(W.targets(q, "H")) do
      for _, s in ipairs(tg.sources) do
        for _, p in ipairs(s.places) do
          if n < 400 then
            n = n + 1
            local sp = W.spots(s.kind, s.id, p.map)
            local th = W.thin(sp, 25)
            if #th > 25 or #th > #sp then over = over + 1 end
            local own2 = {}
            for _, x in ipairs(sp) do own2[x] = true end
            for _, x in ipairs(th) do if not own2[x] then invented = invented + 1 end end
            local th2 = W.thin(sp, 25)
            for i = 1, #th do if th[i] ~= th2[i] then unstable = unstable + 1 end end
            if #sp ~= p.spots then over = over + 1 end
            local e = W.pinEntry(s, p.map, qid)
            if p.spots == 0 then
              if e ~= nil then over = over + 1 end            -- (-1, -1) only: the map is known, no spot, no pin (LG5)
            elseif not e or #e.spots > 25 or #e.spots ~= math.min(25, p.spots) then over = over + 1 end
          end
        end
      end
    end
  end
  check(n == 400 and over == 0 and invented == 0 and unstable == 0,
    string.format("400 real places: never over 25 or the count (%d), none invented (%d), stable (%d)", over, invented, unstable))
  -- drop chances as shipped: QuestieDB e1652ce, support/Forever/DropTables (the ORIGINAL game's figures). If
  -- upstream changed one, check upstream and update the fixture, do not weaken the test.
  local paw, ear, hide = DB.item(725), DB.item(3110), DB.item(269715)
  check(paw and paw.name == "Gnoll Paw" and paw.chance[98] == 14.17 and paw.chanceSrc[98] == "observed",
    "Gnoll Paw from NPC 98: 14.17, Wowhead's statistics (the correction file points there, away from the server's 80)")
  check(ear and ear.chance[1172] == 50 and ear.chanceSrc[1172] == "server", "Tunnel Rat Ear from NPC 1172: 50, the server figure by default")
  check(hide and hide.chance[3241] == 31.42 and hide.chanceSrc[3241] == "fix", "Savannah Lion Hide from NPC 3241: 31.42, a hand correction")
  check(W.drops(paw)[1] and W.drops(paw)[1].chance and W.drops(paw)[1].chance >= (W.drops(paw)[2].chance or 0), "Where.drops on real data")
  local buckler = DB.item(2249)
  check(buckler and next(buckler.chance) == nil and next(buckler.chanceSrc) == nil, "a reward-only item: empty chance tables")
  local nItems, nPairs, bad, nAll, leftIn = 0, 0, 0, 0, 0
  -- the part's left-out list when it is loaded (closed content filtered at the source must not come back here)
  local hid = type(KoboldDB.hidden) == "function" and KoboldDB.hidden or function() return false end
  for id in pairs(KoboldDB.raw.quests.items) do   -- the data addon's packed items (was NS.Data.items)
    nAll = nAll + 1
    local it = DB.item(id)
    local inDrops = {}
    for _, n in ipairs(it.drops) do inDrops[n] = true end
    local any = false
    for n, v in pairs(it.chance) do
      any = true
      nPairs = nPairs + 1
      if hid("item", id) or hid("creature", n) then leftIn = leftIn + 1 end
      local src = it.chanceSrc[n]
      if type(v) ~= "number" or v < 0 or v > 100 or not inDrops[n]
          or not (src == "server" or src == "observed" or src == "fix") then bad = bad + 1 end
    end
    if any then nItems = nItems + 1 end
  end
  check(bad == 0, "every chance is 0 to 100, for an NPC in drops, with a source (" .. bad .. " bad)")
  -- by rule, not an exact count (re-pinned 2026-12-13: the shipped drops shrink when closed content is filtered at
  -- the source, and move with each data round): non-empty, nothing left out, within a sane range
  check(nItems >= 500 and nItems <= nAll and nPairs >= 4000 and nPairs <= 40000 and nPairs >= nItems,
    "chances shipped: " .. nItems .. " items, " .. nPairs .. " item and NPC pairs (500+ items, 4,000 to 40,000 pairs)")
  check(leftIn == 0, "no chance names a left-out item or creature (" .. leftIn .. ")")
  io.write(string.format("  drop chances: %d items, %d pairs\n", nItems, nPairs))
  -- a known quest: Kobold Camp Cleanup (7) asks to kill npc 6 (made-up nothing: read back from the data)
  local q7 = DB.quest(7, "A")
  local t7 = q7 and W.targets(q7, "A")
  check(t7 and t7[1] and t7[1].kind == "npc" and t7[1].id == 6 and t7[1].sources[1].how == "kill", "quest 7: its NPC objective")
  -- review LG5: (-1, -1) is "on this map, place not known", never a spot; such a map is a place with 0 spots
  local badSpot, zeroPlaces, srcN, sumOff = 0, 0, 0, 0
  for _, side in ipairs({ "H", "A" }) do
    for _, qid in ipairs(DB.questIds()) do
      local q = DB.quest(qid, side)
      for _, tg in ipairs(q and W.targets(q, side) or {}) do
        for _, s in ipairs(tg.sources) do
          srcN = srcN + 1
          local sum = 0
          for _, p in ipairs(s.places) do
            sum = sum + p.spots
            if p.spots == 0 then zeroPlaces = zeroPlaces + 1 end
            for _, sp in ipairs(W.spots(s.kind, s.id, p.map)) do
              if sp.x < 0 or sp.y < 0 or sp.x > 100 or sp.y > 100 then badSpot = badSpot + 1 end
            end
          end
          if sum ~= s.spots then sumOff = sumOff + 1 end
        end
      end
    end
  end
  io.write(string.format("  LG5: %d places with the map known and no spot\n", zeroPlaces))
  check(badSpot == 0 and sumOff == 0 and zeroPlaces > 100, string.format("LG5: no (-1, -1) handed out as a spot (%d), "
    .. "a source's spots = its places' (%d off), %d places with the map known and no spot", badSpot, sumOff, zeroPlaces))
  local q387 = DB.quest(387, "H")
  local only = 0
  for _, tg in ipairs(q387 and W.targets(q387, "H") or {}) do
    for _, s in ipairs(tg.sources) do for _, p in ipairs(s.places) do if p.spots > 0 then only = only + 1 end end end
  end
  check(q387 ~= nil and only == 0, "LG5: Quell the Uprising (387): no known spot claimed (" .. only .. ")")
end

io.write(string.format("where_test: %d checks, %d failed\n", total, failed))
os.exit(failed == 0 and 0 or 1)
