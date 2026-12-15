-- tools/research/time_guess.lua: how much a GUESSED time per quest would reorder the "I want X XP" pool
-- (notes/xp-planner-proposal.md, alternative C). Research only: never run by the build, writes nothing.
--
--   "%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe" tools/research/time_guess.lua [KoboldsCandle]
--
-- The minutes below are NOT game facts and NOT measured: they are placeholder guesses, written here only to see
-- whether a guess by objective shape would change which quests come first. Nobody has timed a Forever quest
-- (collected/ is empty). The pool is xp_pool.lua's "solo" pool: open, quest level within the full-XP bracket and
-- under "hard", no dungeon / raid / elite / group / pvp label, not started only by an item.

local ADDON = arg[1] or "KoboldsCandle"
KoboldsCandleNS = {}
local SAVED = { collect = {}, settings = {}, chars = {} }
KoboldsCandleNS.saved = function() return SAVED end
for _, f in ipairs({ "DataQuests.lua", "DataNpcs.lua", "DataObjects.lua", "DataItems.lua", "DataZones.lua",
    "DataChains.lua", "DB.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Now.lua" }) do
  dofile(ADDON .. "/" .. f)
end
local NS = KoboldsCandleNS
local DB, Rules, Xp, Labels, Now = NS.DB, NS.Rules, NS.Xp, NS.Labels, NS.Now
local function out(...) io.write(table.concat({ ... }, "\t"), "\n") end

-- PLACEHOLDER GUESSES (minutes). base = walking to the giver and back is NOT in here (travel is apart).
local GUESS = {
  base = 2,                                   -- talk, read, turn in
  kind = { npc = 6, credit = 6, item = 8, object = 5, rep = 6, spell = 4, area = 4 },
  perCount = { npc = 0.5, credit = 0.5, item = 0.75, object = 0.5 },   -- a minute per unit counted in the text
}

local GROUPISH = { dungeon = true, raid = true, elite = true, group = true, pvp = true }

-- the sum of the small numbers (1 to 30) in the objective text: "Kill 10 boars and 8 wolves" -> 18
local function countsIn(text)
  local n = 0
  if type(text) ~= "string" then return 0 end
  for d in text:gmatch("%d+") do
    local v = tonumber(d)
    if v and v >= 1 and v <= 30 then n = n + v end
  end
  return n
end

local function minutes(q, g)
  local m = g.base
  local kinds, main = {}, nil
  for _, o in ipairs(type(q.objectives) == "table" and q.objectives or {}) do
    if type(o) == "table" and o.kind then
      m = m + (g.kind[o.kind] or 5)
      kinds[#kinds + 1] = o.kind
      main = main or o.kind
    end
  end
  local c = countsIn(q.text)
  if main and g.perCount[main] then m = m + c * g.perCount[main] end
  return m
end

local function pool(side, level, below)
  local done = {}
  if below then
    for _, id in ipairs(DB.questIds()) do
      local q = DB.quest(id, side)
      if q and type(q.level) == "number" and q.level > 0 and q.level < level then done[id] = true end
    end
  end
  local e = { side = side, race = side == "H" and DB.raceSet(2) or DB.raceSet(1), class = DB.classSet(1),
    level = level, done = done, log = {}, mark = {}, soon = 3 }
  local list, seen = {}, {}
  for _, pair in ipairs(Now.zoneQuests(side)) do
    local id = pair[2]
    if not seen[id] then
      seen[id] = true
      local q = DB.quest(id, side)
      if q then
        local ok, st = pcall(Rules.state, q, e)
        local xp = ok and st == "open" and Xp.at(q, level) or nil
        if type(xp) == "number" and q.level < level + 5 and q.level >= level - Xp.FULL_UPTO then
          local okL, labels = pcall(Labels.of, q, side)
          local groupish = false
          for _, l in ipairs(okL and labels or {}) do if GROUPISH[l.key] then groupish = true end end
          local st2 = q.starts or {}
          local itemOnly = type(st2.item) == "table" and #st2.item > 0 and #(st2.npc or {}) == 0 and #(st2.object or {}) == 0
          if not groupish and not itemOnly then list[#list + 1] = { id = id, q = q, xp = xp } end
        end
      end
    end
  end
  return list
end

local function topSet(list, key, n)
  table.sort(list, function(a, b) if a[key] ~= b[key] then return a[key] > b[key] end return a.id < b.id end)
  local s = {}
  for i = 1, math.min(n, #list) do s[list[i].id] = true end
  return s
end
local function overlap(a, b)
  local n = 0
  for k in pairs(a) do if b[k] then n = n + 1 end end
  return n
end

local function scaled(g, itemFactor)
  local c = { base = g.base, kind = {}, perCount = {} }
  for k, v in pairs(g.kind) do c.kind[k] = v end
  for k, v in pairs(g.perCount) do c.perCount[k] = v end
  c.kind.item = g.kind.item * itemFactor
  c.perCount.item = g.perCount.item * itemFactor
  return c
end

out("# time_guess.lua: placeholder minutes (not facts). Top 20 of the solo pool by XP vs by XP a guessed minute.")
out("side", "done", "level", "pool", "top20 kept (guess)", "top20 kept (item x0.5)", "top20 kept (item x2)",
  "guess minutes total", "guess min / quest (median)", "XP a guessed minute (median)")
for _, side in ipairs({ "H", "A" }) do
  for _, below in ipairs({ false, true }) do
    for _, level in ipairs({ 10, 20, 30, 40, 50 }) do
      Now.reset()
      local list = pool(side, level, below)
      local byXp = topSet(list, "xp", 20)
      local res = {}
      local mins, rates, total = {}, {}, 0
      for vi, g in ipairs({ GUESS, scaled(GUESS, 0.5), scaled(GUESS, 2) }) do
        for _, r in ipairs(list) do r.m = minutes(r.q, g); r.rate = r.xp / r.m end
        if vi == 1 then
          for _, r in ipairs(list) do mins[#mins + 1] = r.m; rates[#rates + 1] = r.rate; total = total + r.m end
        end
        res[vi] = overlap(byXp, topSet(list, "rate", 20))
      end
      table.sort(mins); table.sort(rates)
      local mid = math.floor((#mins + 1) / 2)
      out(side, below and "below" or "none", level, #list, res[1] .. " of 20", res[2] .. " of 20", res[3] .. " of 20",
        math.floor(total + 0.5), mins[mid] or 0, math.floor((rates[mid] or 0) + 0.5))
    end
  end
end
