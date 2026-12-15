-- tools/research/xp_pool.lua: measures the "I want X XP" pool on the shipped data (PLAN.md M10 proposal,
-- notes/xp-planner-proposal.md). Research only: never run by the build, writes nothing, changes nothing.
--
--   "%LOCALAPPDATA%\Programs\LuaJIT\bin\luajit.exe" tools/research/xp_pool.lua [KoboldsCandle] [sources/dbc/UiMap.csv]
--
-- Run from the repo root. Loads the shipped Data*.lua through DB.lua the way tests/lua/db_test.lua does, then the
-- logic files (Rules, Xp, Labels, Chains, Model, Now), which make no game call. The saved table is an empty
-- stand-in, so nothing the collector recorded is used (collected/ is empty anyway).
--
-- Characters: an Orc Warrior (Horde) and a Human Warrior (Alliance), at levels 10, 20, 30, 40, 50, 60, each with
--   (a) nothing done, and (b) every quest of a lower level than the character marked done.
-- Everything the game would answer at run time is "not known" here: skills, reputation, spells, the grey range
-- (GetTrivialRange) and the game's own trivial answer. So:
--   * profession, reputation and spell quests come out "unknown" and are NOT in the pool;
--   * nothing is grey (what the addon does when the game gives no grey range). The script therefore reports two
--     pools: "every open quest" and "full XP only" (quest level >= character level - 5, the full bracket of
--     Xp.lua / PLAN 4.2). The real grey cut lies between them and is only known in game.

local ADDON = arg[1] or "KoboldsCandle"
local UIMAP = arg[2] or "sources/dbc/UiMap.csv"

KoboldsCandleNS = {}
local SAVED = { collect = {}, settings = {}, chars = {} }
KoboldsCandleNS.saved = function() return SAVED end
for _, f in ipairs({ "DataQuests.lua", "DataNpcs.lua", "DataObjects.lua", "DataItems.lua", "DataZones.lua",
    "DataChains.lua", "DB.lua", "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Now.lua" }) do
  dofile(ADDON .. "/" .. f)
end
local NS = KoboldsCandleNS
local DB, Rules, Xp, Labels, Chains, Now = NS.DB, NS.Rules, NS.Xp, NS.Labels, NS.Chains, NS.Now

local function out(...) io.write(table.concat({ ... }, "\t"), "\n") end
local function num(n) return Xp.num(n) end

-- ------------------------------------------------------------------ continents from the client's own UiMap table
-- (wago.tools, product wowf, build 1.60.1.70938; PLAN 7, U11). Optional: without the file the split is skipped.
local mapName, mapParent, mapType = {}, {}, {}
do
  local f = io.open(UIMAP, "r")
  if f then
    local first = true
    for line in f:lines() do
      line = line:gsub("\r", "")
      if first then first = false else
        -- Name_lang may contain commas inside quotes
        local name, rest
        if line:sub(1, 1) == '"' then
          name, rest = line:match('^"(.-)",(.*)$')
        else
          name, rest = line:match("^([^,]*),(.*)$")
        end
        local id, parent, _, _, typ = (rest or ""):match("^(%d+),(%d+),(%d+),(%d+),(%d+)")
        if id then
          id = tonumber(id)
          mapName[id], mapParent[id], mapType[id] = name, tonumber(parent), tonumber(typ)
        end
      end
    end
    f:close()
  end
end
local haveMaps = next(mapName) ~= nil
local function continentOf(map)
  local guard = 0
  while map and guard < 8 do
    if mapType[map] == 2 then return mapName[map] end
    map = mapParent[map]
    guard = guard + 1
  end
  return nil
end
local function placeOf(zoneKey, side)
  local z = DB.zone(zoneKey, side)
  if not z then return "other" end
  if z.kind == "dungeon" or z.kind == "raid" then return "dungeons and raids" end
  if z.kind == "category" then return "not tied to a zone" end
  local c = haveMaps and z.map and continentOf(z.map)
  return c or (haveMaps and "zone not in UiMap" or "zone")
end

-- ------------------------------------------------------------------ characters
local function env(side, level, done)
  return {
    side = side, race = side == "H" and DB.raceSet(2) or DB.raceSet(1), class = DB.classSet(1), level = level,
    done = done or {}, log = {}, mark = {},
    skill = nil, rep = nil, spell = nil, spec = nil,       -- not known off-game
    isTrivial = nil, trivial = nil,                        -- the grey range comes from the game only
    soon = 3,
  }
end

local ids = DB.questIds()
local function doneBelow(level, side)
  local d = {}
  for _, id in ipairs(ids) do
    local q = DB.quest(id, side)
    if q and type(q.level) == "number" and q.level > 0 and q.level < level then d[id] = true end
  end
  return d
end

local GROUPISH = { dungeon = true, raid = true, elite = true, group = true, pvp = true }
local function labelSet(q, side)
  local s = {}
  local ok, list = pcall(Labels.of, q, side)
  if ok and type(list) == "table" then for _, l in ipairs(list) do if l.key then s[l.key] = true end end end
  return s
end

local function median(t)
  if #t == 0 then return nil end
  local c = {}
  for i, v in ipairs(t) do c[i] = v end
  table.sort(c)
  local m = math.floor((#c + 1) / 2)
  if #c % 2 == 1 then return c[m] end
  return math.floor((c[m] + c[m + 1]) / 2 + 0.5)
end

-- objective kind of a quest, for the time estimate
local function shapeOf(q)
  local kinds = {}
  for _, o in ipairs(type(q.objectives) == "table" and q.objectives or {}) do
    if type(o) == "table" and o.kind then kinds[o.kind] = true end
  end
  if next(kinds) == nil then return "none" end
  if kinds.npc or kinds.credit then
    if kinds.item or kinds.object then return "mixed" end
    return "kill"
  end
  if kinds.item then return "item" end
  if kinds.object then return "object" end
  return "other"
end

-- ------------------------------------------------------------------ one scenario
-- Buckets of the open quests (each open quest is in exactly one of the first four):
--   xpUnknown  open, but no XP figure (no XP entry, or a scaling quest of level -1)
--   hard       open, quest level 5 or more above the character (orange "hard", PLAN 4.3)
--   reduced    open, quest level more than 5 below (falloff of Xp.lua; the real grey cut is the game's)
--   core       open, within the full-XP bracket and not hard: level - 5 <= quest level <= level + 4
-- Inside core: group (dungeon / raid / elite / group / pvp label), item (started only by an item the character
-- has to find first), and the solo pool = core minus group minus item. Repeatable quests are counted once.
local function startsByItemOnly(q)
  local st = type(q.starts) == "table" and q.starts or {}
  local function n(t) return type(t) == "table" and #t or 0 end
  return n(st.item) > 0 and n(st.npc) == 0 and n(st.object) == 0
end

local function measure(side, level, doneMode)
  local e = env(side, level, doneMode == "below" and doneBelow(level, side) or {})
  local states = {}
  local function bucket() return { n = 0, xp = 0, xps = {} } end
  local P = {
    open = bucket(), xpUnknown = bucket(), hard = bucket(), reduced = bucket(), core = bucket(),
    group = bucket(), item = bucket(), solo = bucket(), rep = bucket(),
    zones = {}, places = {}, notInMap = {}, shapes = {}, xpsrc = {}, unknownBy = {}, lines = {},
    opens = { n = 0, behind = {} },
  }
  local function add(b, xp) b.n = b.n + 1; b.xp = b.xp + (xp or 0); if xp then b.xps[#b.xps + 1] = xp end end
  local seen = {}
  for _, pair in ipairs(Now.zoneQuests(side)) do
    local key, id = pair[1], pair[2]
    if not seen[id] then
      seen[id] = true
      local q = DB.quest(id, side)
      if q then
        local okS, st = pcall(Rules.state, q, e)
        st = okS and st or "error"
        states[st] = (states[st] or 0) + 1
        if st == "open" then
          local xp = Xp.at(q, level)
          if type(xp) ~= "number" then xp = nil end
          add(P.open, xp)
          if xp == nil then
            add(P.xpUnknown, nil)
            local z = DB.zone(key, side)
            local zn = z and z.name or key
            P.unknownBy[zn] = (P.unknownBy[zn] or 0) + 1
          elseif q.level >= level + 5 then add(P.hard, xp)
          elseif q.level < level - Xp.FULL_UPTO then add(P.reduced, xp)
          else
            add(P.core, xp)
            local L = labelSet(q, side)
            local groupish = false
            for k in pairs(GROUPISH) do if L[k] then groupish = true end end
            if groupish then add(P.group, xp)
            elseif startsByItemOnly(q) then add(P.item, xp)
            else
              add(P.solo, xp)
              local src = q.xpSrc or "none"
              P.xpsrc[src] = (P.xpsrc[src] or 0) + xp
              if L.repeatable or L.daily or L.weekly or L.monthly then add(P.rep, xp) end
              local zr = P.zones[key]
              if not zr then
                local z = DB.zone(key, side)
                zr = { key = key, name = z and z.name or key, n = 0, xp = 0 }
                P.zones[key] = zr
              end
              zr.n = zr.n + 1
              zr.xp = zr.xp + xp
              local pl = placeOf(key, side)
              P.places[pl] = (P.places[pl] or 0) + xp
              if pl == "zone not in UiMap" then P.notInMap[zr.name] = true end
              local sh = shapeOf(q)
              local s = P.shapes[sh] or { n = 0, counted = 0 }
              P.shapes[sh] = s
              s.n = s.n + 1
              if type(q.text) == "string" and q.text:match("%d") then s.counted = s.counted + 1 end
              -- what this quest opens behind it (quests naming it as a prerequisite, all the way down), at this
              -- character's level, leaving out quests done and quests this character can never take
              local behind, any = 0, false
              for _, nx in ipairs(Chains.afterAll(id, side)) do
                if not e.done[nx] then
                  local nq = DB.quest(nx, side)
                  local okN, nst = false, nil
                  if nq then okN, nst = pcall(Rules.state, nq, e) end
                  if okN and nst ~= "never" and nst ~= "lost" then
                    any = true
                    local x = Xp.at(nq, level)
                    if type(x) == "number" then behind = behind + x end
                  end
                end
              end
              if any then
                P.opens.n = P.opens.n + 1
                P.opens.behind[#P.opens.behind + 1] = behind
              end
              local giver
              local sn = q.starts and q.starts.npc
              if type(sn) == "table" and sn[1] and DB.npc then
                local okG, npc = pcall(DB.npc, sn[1])
                giver = okG and npc and npc.name or nil
              end
              local lk = {}
              for k in pairs(L) do lk[#lk + 1] = k end
              table.sort(lk)
              P.lines[#P.lines + 1] = { zone = key, id = id, name = q.name, level = q.level, xp = xp,
                giver = giver or "?", labels = table.concat(lk, ","), opens = #Chains.after(id, side),
                behind = any and behind or 0 }
            end
          end
        end
      end
    end
  end
  local zl = {}
  for _, z in pairs(P.zones) do zl[#zl + 1] = z end
  table.sort(zl, function(a, b) if a.xp ~= b.xp then return a.xp > b.xp end return a.name < b.name end)
  P.zoneList = zl
  P.states = states
  return P
end

-- ------------------------------------------------------------------ report
out("# xp_pool.lua: quests shipped " .. #ids .. "; UiMap continents " .. (haveMaps and "read" or "NOT read (file missing)"))
out("# see the comment above measure() for the buckets. XP by Xp.at at the character's level (0 at 60).")
local LEVELS = { 10, 20, 30, 40, 50, 60 }
local results = {}
for _, side in ipairs({ "H", "A" }) do
  for _, mode in ipairs({ "none", "below" }) do
    for _, level in ipairs(LEVELS) do
      Now.reset()
      local P = measure(side, level, mode)
      results[#results + 1] = { side = side, mode = mode, level = level, P = P }
    end
  end
end

out("")
out("## States of the zone lists' quests (each quest once)")
out("side", "done", "level", "open", "unknown", "soon", "locked", "never", "lost", "done")
for _, r in ipairs(results) do
  local s = r.P.states
  out(r.side, r.mode, r.level, s.open or 0, s.unknown or 0, s.soon or 0, s.locked or 0, s.never or 0, s.lost or 0, s.done or 0)
end

out("")
out("## Open quests split (count / XP at the character's level)")
out("side", "done", "level", "open", "XP unknown", "hard n/XP", "reduced n/XP", "core n/XP", "group n/XP",
  "item-start n/XP", "SOLO n", "SOLO XP", "solo median", "solo mean", "repeatable in solo", "zones")
for _, r in ipairs(results) do
  local P = r.P
  local mean = P.solo.n > 0 and math.floor(P.solo.xp / P.solo.n + 0.5) or 0
  out(r.side, r.mode, r.level, P.open.n, P.xpUnknown.n, P.hard.n .. "/" .. P.hard.xp, P.reduced.n .. "/" .. P.reduced.xp,
    P.core.n .. "/" .. P.core.xp, P.group.n .. "/" .. P.group.xp, P.item.n .. "/" .. P.item.xp,
    P.solo.n, P.solo.xp, median(P.solo.xps) or "-", mean, P.rep.n, #P.zoneList)
end

out("")
out("## Solo pool per zone: zones, zones holding half the XP, median zone, top 5 (zone: quests / XP)")
for _, r in ipairs(results) do
  local P = r.P
  local parts, med, acc, half = {}, {}, 0, 0
  for i, z in ipairs(P.zoneList) do
    med[#med + 1] = z.xp
    if acc < P.solo.xp / 2 then acc = acc + z.xp; half = i end
    if i <= 5 then parts[#parts + 1] = z.name .. ": " .. z.n .. " / " .. num(z.xp) end
  end
  out(r.side, r.mode, r.level, "zones " .. #P.zoneList, "half the XP in " .. half,
    "median zone " .. num(median(med) or 0), table.concat(parts, "; "))
end

out("")
out("## Solo pool XP by place (continent from the client's UiMap table; categories apart)")
for _, r in ipairs(results) do
  local parts, keys = {}, {}
  for k in pairs(r.P.places) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do parts[#parts + 1] = k .. " " .. num(r.P.places[k]) end
  local nm = {}
  for k in pairs(r.P.notInMap) do nm[#nm + 1] = k end
  table.sort(nm)
  out(r.side, r.mode, r.level, table.concat(parts, "; "), #nm > 0 and ("(not in UiMap: " .. table.concat(nm, ", ") .. ")") or "")
end

out("")
out("## Solo pool by objective shape (n / with a number in the objective text)")
for _, r in ipairs(results) do
  local parts = {}
  for _, k in ipairs({ "none", "kill", "item", "object", "mixed", "other" }) do
    local s = r.P.shapes[k]
    parts[#parts + 1] = k .. " " .. (s and (s.n .. "/" .. s.counted) or "0/0")
  end
  out(r.side, r.mode, r.level, table.concat(parts, "; "))
end

out("")
out("## Open quests with no XP figure, by zone (largest three)")
for _, r in ipairs(results) do
  local l = {}
  for k, v in pairs(r.P.unknownBy) do l[#l + 1] = { k, v } end
  table.sort(l, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local parts = {}
  for i = 1, math.min(3, #l) do parts[#parts + 1] = l[i][1] .. " " .. l[i][2] end
  out(r.side, r.mode, r.level, r.P.xpUnknown.n, table.concat(parts, "; "))
end

out("")
out("## Example lines: the three highest-XP quests of the top zone (nothing done, level 30)")
out("side", "zone", "id", "name", "level", "XP", "giver", "labels", "opens (next step)", "XP behind (all downstream)")
for _, r in ipairs(results) do
  if r.mode == "none" and r.level == 30 then
    local top = r.P.zoneList[1]
    local l = {}
    for _, x in ipairs(r.P.lines) do if x.zone == top.key then l[#l + 1] = x end end
    table.sort(l, function(a, b) if a.xp ~= b.xp then return a.xp > b.xp end return a.id < b.id end)
    for i = 1, math.min(3, #l) do
      local x = l[i]
      out(r.side, top.name, x.id, x.name, x.level, x.xp, x.giver, x.labels, x.opens, x.behind)
    end
  end
end

out("")
out("## Solo pool XP by where the XP figure comes from (q.xpSrc: trace = players' readings, wowhead, classic)")
for _, r in ipairs(results) do
  local parts, keys = {}, {}
  for k in pairs(r.P.xpsrc) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local pct = r.P.solo.xp > 0 and math.floor(100 * r.P.xpsrc[k] / r.P.solo.xp + 0.5) or 0
    parts[#parts + 1] = k .. " " .. num(r.P.xpsrc[k]) .. " (" .. pct .. "%)"
  end
  out(r.side, r.mode, r.level, table.concat(parts, "; "))
end

out("")
out("## Solo pool quests that open more quests behind them (n, median XP behind at this level, largest)")
for _, r in ipairs(results) do
  local b = r.P.opens.behind
  local mx = 0
  for _, v in ipairs(b) do if v > mx then mx = v end end
  out(r.side, r.mode, r.level, r.P.opens.n .. " of " .. r.P.solo.n, "median " .. num(median(b) or 0), "largest " .. num(mx))
end

-- ------------------------------------------------------------------ the data as a whole (for the time estimate)
out("")
out("## Every shipped quest of each view: objective shape, numbers in text, XP known")
for _, side in ipairs({ "H", "A" }) do
  local shapes, nums, xpk, total, withText = {}, 0, 0, 0, 0
  for _, id in ipairs(ids) do
    local q = DB.quest(id, side)
    if q then
      total = total + 1
      local sh = shapeOf(q)
      shapes[sh] = (shapes[sh] or 0) + 1
      if type(q.text) == "string" and q.text ~= "" then
        withText = withText + 1
        if q.text:match("%d") then nums = nums + 1 end
      end
      if Xp.known(q) then xpk = xpk + 1 end
    end
  end
  local parts = {}
  for _, k in ipairs({ "none", "kill", "item", "object", "mixed", "other" }) do parts[#parts + 1] = k .. " " .. (shapes[k] or 0) end
  out(side, "quests " .. total, "with objective text " .. withText, "text with a number " .. nums,
    "XP known " .. xpk, table.concat(parts, "; "))
end

-- objectives' own counts (QuestieDB carries none; PLAN 7)
do
  local withN, objs = 0, 0
  for _, id in ipairs(ids) do
    local q = DB.quest(id, "A") or DB.quest(id, "H")
    for _, o in ipairs(q and type(q.objectives) == "table" and q.objectives or {}) do
      objs = objs + 1
      if type(o) == "table" and type(o.n) == "number" then withN = withN + 1 end
    end
  end
  out("objectives in the data " .. objs, "with a count (o.n) " .. withN)
end

-- collected readings on disk (the time medians would come from these)
do
  local f = io.open("collected/turnins.json", "r")
  if f then
    local s = f:read("*a"); f:close()
    local n = 0
    for _ in s:gmatch("%d+;%d+;") do n = n + 1 end
    out("collected/turnins.json present, turn-in lines about " .. n)
  else
    out("collected/turnins.json: not present (no saved file has been imported)")
  end
end
