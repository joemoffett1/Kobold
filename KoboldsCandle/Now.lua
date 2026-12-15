-- Kobold's Candle: what is open to the character now (PLAN.md M4). Logic layer: plain Lua 5.1, no game call,
-- loads under LuaJIT with only KoboldsCandleNS defined, reads NS.DB / NS.Rules / NS.Xp / NS.Labels / NS.Model only
-- inside functions. Every function takes an env (PLAN 3.3). No route and no order of play: lists only.
--
--   Now.here(env [, start, budget, acc]) -> { zoneKey, can, active, ready, soon, judged }, next
--   Now.atLevel(env [, start, budget, acc]) -> rows, next
--       rows = { { zoneKey, name, n, minLevel, maxLevel, xp, estimate, xpUnknown, ids, kind, category }, ... } sorted
--       by n; kind = the zone's kind ("zone" | "dungeon" | "raid" | "category"), category = true for a category
--       (s0 "No zone recorded", class, profession, seasonal ...): the page lists real places first
--   Now.search(text, env [, opts]) -> { quests, npcs, items, zones, hidden, total = {...} }
--   Now.index(side [, start, budget]) -> next             the reverse index person / item -> quests
--   Now.opened(envBefore, envAfter [, start, budget, acc]) -> n, next, acc
--   Now.levelEnv(env, level) -> a copy of env at another level (for Now.opened)
--
-- Slices: every walk over many quests takes `start` (where to begin, 1 by default) and `budget` (how many quests
-- to judge at most; nil = all of them) and returns `next`: nil when the walk is whole, else the index to start the
-- next slice from. A partial result goes in `acc` (pass the same table back for the next slice). Walks keyed by a
-- side cache their flat lists until Now.reset().

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Now = {}
NS.Now = Now

local type, ipairs, pairs, tostring, tonumber = type, ipairs, pairs, tostring, tonumber
local floor = math.floor

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
local function DB() return NS.DB end
local function Q(id, side) local d = DB(); return d and type(d.quest) == "function" and d.quest(id, side) or nil end
local function Z(key, side) local d = DB(); return d and type(d.zone) == "function" and d.zone(key, side) or nil end

local function stateOf(q, env)
  local ok, st = pcall(NS.Rules.state, q, env)
  if ok then return st end
  return "unknown"
end

-- hidden as "not in the game yet" (Model.notInGameHidden, ticket P2-055)
local function notYet(id, env)
  local M = NS.Model
  return M ~= nil and type(M.notInGameHidden) == "function" and M.notInGameHidden(id, env) == true
end

-- ---------------------------------------------------------------- flat lists (cached per side)
local flat = {}
function Now.reset() flat = {} end

-- Every (zone, quest) pair of the zones' own quests, in DB.zones() order: { {zoneKey, id}, ... }
function Now.zoneQuests(side)
  local ck = "zq" .. tostring(side)
  if flat[ck] then return flat[ck] end
  local out = {}
  local d = DB()
  for _, key in ipairs(d and type(d.zones) == "function" and d.zones() or {}) do
    local z = Z(key, side)
    for _, id in ipairs(z and list(z.quests) or {}) do out[#out + 1] = { key, id } end
  end
  flat[ck] = out
  return out
end

local function allIds()
  if flat.ids then return flat.ids end
  local d = DB()
  flat.ids = d and type(d.questIds) == "function" and d.questIds() or {}
  return flat.ids
end
Now.allIds = allIds

-- Runs fn(i) for i = start .. #n, at most `budget` of them. -> next (nil = whole)
local function walk(n, start, budget, fn)
  start = tonumber(start) or 1
  if start < 1 then start = 1 end
  local stop = n
  if type(budget) == "number" and budget >= 0 then stop = start + floor(budget) - 1 end
  if stop > n then stop = n end
  for i = start, stop do fn(i) end
  if stop < n then return stop + 1 end
  return nil
end
Now.walk = walk

local function byLevel(side)
  return function(a, b)
    local qa, qb = Q(a, side), Q(b, side)
    local la, lb = qa and qa.level or 0, qb and qb.level or 0
    if la ~= lb then return la < lb end
    return a < b
  end
end

-- ---------------------------------------------------------------- Here
-- The zone the character stands in (Model.hereZone): its own quests and the ones that start there, grouped by
-- state. can = open; active = in the log (active or failed); ready = ready to turn in; soon = only level is missing,
-- within env.soon levels. Other states are left out. zoneKey nil = where the character stands is not known.
function Now.here(env, start, budget, acc)
  env = env or {}
  local key = acc and acc.zoneKey
  if not acc then
    key = NS.Model and NS.Model.hereZone(env) or nil
    acc = { zoneKey = key, can = {}, active = {}, ready = {}, soon = {}, judged = 0, ids = {} }
    local z = key and Z(key, env.side)
    local seen = {}
    for _, field in ipairs({ "quests", "startsHere" }) do
      for _, id in ipairs(z and list(z[field]) or {}) do
        if not seen[id] then seen[id] = true; acc.ids[#acc.ids + 1] = id end
      end
    end
  end
  local nxt = walk(#acc.ids, start, budget, function(i)
    local id = acc.ids[i]
    local q = Q(id, env.side)
    if not q or notYet(id, env) then return end
    acc.judged = acc.judged + 1
    local st = stateOf(q, env)
    local into = (st == "open" and acc.can) or (st == "active" and acc.active) or (st == "ready" and acc.ready)
      or (st == "soon" and acc.soon) or nil
    if into then into[#into + 1] = id end
  end)
  if not nxt then
    for _, k in ipairs({ "can", "active", "ready", "soon" }) do table.sort(acc[k], byLevel(env.side)) end
  end
  return acc, nxt
end

-- ---------------------------------------------------------------- At your level
-- Every zone with quests the character can take (state open) that are not grey. Grey = Rules.isGrey == true; when
-- the game gave no grey answer nothing is taken as grey. opts (in acc on the first call, or Now.atLevel's 5th
-- argument): hideIgnored = true leaves out quests the player marked "ignore".
function Now.atLevel(env, start, budget, acc, opts)
  env = env or {}
  opts = opts or (acc and acc.opts) or {}
  acc = acc or { byZone = {}, order = {}, judged = 0, opts = opts }
  local pairsList = Now.zoneQuests(env.side)
  local R, X = NS.Rules, NS.Xp
  local marks = type(env.mark) == "table" and env.mark or {}
  local nxt = walk(#pairsList, start, budget, function(i)
    local key, id = pairsList[i][1], pairsList[i][2]
    local q = Q(id, env.side)
    if not q then return end
    acc.judged = acc.judged + 1
    if opts.hideIgnored and marks[id] == "ignore" then return end
    if notYet(id, env) then return end                -- not in the game yet (P2-055)
    if stateOf(q, env) ~= "open" then return end
    if R.isGrey(q, env) == true then return end
    local row = acc.byZone[key]
    if not row then
      local z = Z(key)
      local kind = z and z.kind or "zone"
      row = { zoneKey = key, n = 0, xp = 0, estimate = false, xpUnknown = 0, ids = {}, kind = kind,
              category = kind == "category" }
      acc.byZone[key] = row
      acc.order[#acc.order + 1] = key
    end
    row.n = row.n + 1
    row.ids[#row.ids + 1] = id
    if type(q.level) == "number" and q.level > 0 then
      if not row.minLevel or q.level < row.minLevel then row.minLevel = q.level end
      if not row.maxLevel or q.level > row.maxLevel then row.maxLevel = q.level end
    end
    local xp, est = nil, false
    if X and type(X.at) == "function" then xp, est = X.at(q, env.level) end
    if type(xp) == "number" then
      row.xp = row.xp + xp
      if est then row.estimate = true end
    else
      row.xpUnknown = row.xpUnknown + 1
    end
  end)
  if nxt then return acc, nxt end
  local rows = {}
  for _, key in ipairs(acc.order) do
    local row = acc.byZone[key]
    row.name = NS.Model and NS.Model.zoneName(key, env) or key
    rows[#rows + 1] = row
  end
  table.sort(rows, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    if a.name ~= b.name then return a.name < b.name end
    return a.zoneKey < b.zoneKey
  end)
  rows.judged = acc.judged
  return rows, nil
end

-- ---------------------------------------------------------------- the reverse index for Search
-- person -> quests it starts / ends / is an objective of; item -> quests it starts / is an objective of / is
-- needed for. Built per side over every quest, in slices: Now.index(side, start, budget) -> next | nil.
-- Now.indexReady(side) -> true when whole.
local function newIndex()
  return { npc = {}, object = {}, item = {}, pos = 1, ready = false }
end
local function addTo(map, id, role, qid)
  if type(id) ~= "number" then return end
  local e = map[id]
  if not e then e = { starts = {}, ends = {}, objective = {}, needed = {} }; map[id] = e end
  local l = e[role]
  if l[#l] ~= qid then l[#l + 1] = qid end
end
function Now.index(side, start, budget)
  side = side == "H" and "H" or "A"
  flat.index = flat.index or {}
  local ix = flat.index[side]
  if not ix then ix = newIndex(); flat.index[side] = ix end
  if ix.ready then return nil end
  local ids = allIds()
  local nxt = walk(#ids, start or ix.pos, budget, function(i)
    local qid = ids[i]
    local q = Q(qid, side)
    if not q then return end
    local st, en = q.starts or {}, q.ends or {}
    for _, n in ipairs(list(st.npc)) do addTo(ix.npc, n, "starts", qid) end
    for _, o in ipairs(list(st.object)) do addTo(ix.object, o, "starts", qid) end
    for _, it in ipairs(list(st.item)) do addTo(ix.item, it, "starts", qid) end
    for _, n in ipairs(list(en.npc)) do addTo(ix.npc, n, "ends", qid) end
    for _, o in ipairs(list(en.object)) do addTo(ix.object, o, "ends", qid) end
    for _, ob in ipairs(list(q.objectives)) do
      if type(ob) == "table" then
        if ob.kind == "npc" or ob.kind == "credit" then addTo(ix.npc, ob.id, "objective", qid)
        elseif ob.kind == "object" then addTo(ix.object, ob.id, "objective", qid)
        elseif ob.kind == "item" then addTo(ix.item, ob.id, "objective", qid) end
      end
    end
    for _, it in ipairs(list(q.needItems)) do addTo(ix.item, it, "needed", qid) end
    if type(q.sourceItem) == "number" then addTo(ix.item, q.sourceItem, "needed", qid) end
  end)
  ix.pos = nxt or (#ids + 1)
  ix.ready = nxt == nil
  return nxt
end
function Now.indexReady(side)
  side = side == "H" and "H" or "A"
  local ix = flat.index and flat.index[side]
  return ix ~= nil and ix.ready == true
end
local function indexOf(side)
  side = side == "H" and "H" or "A"
  if not Now.indexReady(side) then Now.index(side) end
  return flat.index[side]
end

-- ---------------------------------------------------------------- Search
local function uniq(...)
  local out, seen = {}, {}
  for i = 1, select("#", ...) do
    for _, id in ipairs(select(i, ...) or {}) do
      if not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
  end
  return out
end

-- Now.search(text, env [, opts]) -> {
--   quests = {ids},                                  by quest name (or a quest id typed as a number)
--   npcs = { { id, name, title, starts, ends, objective, quests } },   people by name, each with its quests
--   items = { { id, name, starts, objective, needed, quests } },       items by name, each with its quests
--   zones = {keys},                                  zones and categories by name
--   hidden = n,                                      quests left out because they are the other faction's
--   found = { quests = n, npcs = n, items = n, zones = n },          how many matched before the caps
-- }
-- opts: max (people and items listed at most, default 50), myFaction (true: leave out quests only the other
-- faction can take), noBuild (true: do not build the person / item index now; people and items are then listed
-- without quests and res.pending = true until Now.index has finished).
function Now.search(text, env, opts)
  env, opts = env or {}, opts or {}
  local res = { quests = {}, npcs = {}, items = {}, zones = {}, hidden = 0,
                found = { quests = 0, npcs = 0, items = 0, zones = 0 }, text = text }
  if type(text) ~= "string" then return res end
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  res.text = text
  if text == "" then return res end
  local d = DB()
  if not d then return res end
  local side = env.side
  local max = tonumber(opts.max) or 50
  local hidden = {}
  local function mine(id)
    if opts.myFaction then
      local q = Q(id, side)
      if q and q.side and side and q.side ~= side then
        if not hidden[id] then hidden[id] = true; res.hidden = res.hidden + 1 end
        return false
      end
    end
    return true
  end
  local function keep(ids)
    local out = {}
    for _, id in ipairs(ids) do if Q(id, side) and mine(id) then out[#out + 1] = id end end
    return out
  end

  local qids = NS.Model and NS.Model.findQuests(text, env) or {}
  res.found.quests = #qids
  res.quests = keep(qids)

  local found = type(d.find) == "function" and d.find(text) or {}
  local ix
  if opts.noBuild and not Now.indexReady(side) then res.pending = true else ix = indexOf(side) end
  local function role(map, id)
    local e = ix and map[id]
    if not e then return { starts = {}, ends = {}, objective = {}, needed = {} } end
    return { starts = keep(e.starts), ends = keep(e.ends), objective = keep(e.objective), needed = keep(e.needed) }
  end
  res.found.npcs = #list(found.npcs)
  for _, id in ipairs(list(found.npcs)) do
    if #res.npcs >= max then break end
    local rec = type(d.npc) == "function" and d.npc(id) or nil
    local r = role(ix and ix.npc or {}, id)
    res.npcs[#res.npcs + 1] = { id = id, name = rec and rec.name or ("npc " .. id), title = rec and rec.title,
      starts = r.starts, ends = r.ends, objective = r.objective, quests = uniq(r.starts, r.ends, r.objective) }
  end
  res.found.items = #list(found.items)
  for _, id in ipairs(list(found.items)) do
    if #res.items >= max then break end
    local rec = type(d.item) == "function" and d.item(id) or nil
    local r = role(ix and ix.item or {}, id)
    local starts = r.starts
    if rec and type(rec.startsQuest) == "number" and Q(rec.startsQuest, side) and mine(rec.startsQuest) then
      starts = uniq(starts, { rec.startsQuest })
    end
    res.items[#res.items + 1] = { id = id, name = rec and rec.name or ("item " .. id),
      starts = starts, objective = r.objective, needed = r.needed, quests = uniq(starts, r.objective, r.needed) }
  end

  local t = text:lower()
  for _, key in ipairs(type(d.zones) == "function" and d.zones() or {}) do
    local name = NS.Model and NS.Model.zoneName(key, env) or key
    if (name:lower():find(t, 1, true) or key:lower() == t)
        and not (NS.Model and NS.Model.placeHidden and NS.Model.placeHidden(key)) then   -- not known in Forever
      res.zones[#res.zones + 1] = key
    end
  end
  res.found.zones = #res.zones
  return res
end

-- ---------------------------------------------------------------- level up
-- A copy of env at another level (everything else shared): what Now.opened compares.
function Now.levelEnv(env, level)
  local e = {}
  for k, v in pairs(env or {}) do e[k] = v end
  e.level = level
  return e
end

-- How many quests become takeable (state open) at envAfter that were not open at envBefore. Walks every quest of
-- the data (DB.questIds), in slices. -> n (so far), next (nil = whole), acc (pass it back with next)
function Now.opened(envBefore, envAfter, start, budget, acc)
  acc = acc or { n = 0, ids = {}, judged = 0 }
  envBefore, envAfter = envBefore or {}, envAfter or {}
  local ids = allIds()
  local side = envAfter.side
  local nxt = walk(#ids, start, budget, function(i)
    local id = ids[i]
    local q = Q(id, side)
    if not q then return end
    -- only a quest whose level needed lies above the old level can open by levelling (also cheaper)
    local need = q.minLevel
    acc.judged = acc.judged + 1
    if type(need) ~= "number" or (type(envBefore.level) == "number" and need <= envBefore.level) then return end
    if notYet(id, envAfter) then return end           -- not in the game yet (P2-055): it did not open
    if stateOf(q, envAfter) == "open" and stateOf(q, envBefore) ~= "open" then
      acc.n = acc.n + 1
      acc.ids[#acc.ids + 1] = id
    end
  end)
  return acc.n, nxt, acc
end

-- ---------------------------------------------------------------- plain quest lines (when QuestTable is absent)
-- The pages list quests through NS.QuestTable (PLAN 5b) when it exists. Without it they use these: the same
-- column keys (quest, zone, level, needs, xp, rewards, labels, starts, state), plain row tables with `cols`, so a
-- quest still reads the same way everywhere. No UI here: column definitions and strings only.
Now.HEX = {
  dim = "ff808080", gold = "ffffd100", white = "ffffffff", red = "ffff2020", amber = "ffffa040",
  grey = "ff9d9d9d", green = "ff40c040", yellow = "ffffff00", orange = "ffff8040",
}
local function paint(colour, text)
  local h = Now.HEX[colour]
  if not h then return text end
  return "|c" .. h .. text .. "|r"
end
Now.paint = paint

-- column widths are for compact rows (the kit scales them); drop: the highest number gives way first
function Now.plainColumns(opts)
  opts = opts or {}
  local cols = {
    { key = "quest", title = "Quest", flex = 1, min = 150 },
  }
  if opts.zone then cols[#cols + 1] = { key = "zone", title = "Zone", width = 100, drop = 4 } end
  cols[#cols + 1] = { key = "level", title = "Level", width = 34, align = "RIGHT" }
  cols[#cols + 1] = { key = "needs", title = "Needs", width = 38, align = "RIGHT", drop = 5 }
  cols[#cols + 1] = { key = "xp", title = "XP", width = 50, align = "RIGHT", drop = 6 }
  cols[#cols + 1] = { key = "rewards", title = "Rewards", width = 120, drop = 9 }
  cols[#cols + 1] = { key = "labels", title = "Labels", width = 90, drop = 8 }
  cols[#cols + 1] = { key = "starts", title = "Starts at", width = 110, drop = 7 }
  cols[#cols + 1] = { key = "state", title = "State", width = 100 }
  return cols
end

-- One plain row per quest id: { key = id, quest = id, cols = {...}, tip = {...}, state, colour }
function Now.plainRows(ids, env, opts)
  env, opts = env or {}, opts or {}
  local out = {}
  local M = NS.Model
  for _, id in ipairs(ids or {}) do
    local q = Q(id, env.side)
    if q and M then
      local ok, r = pcall(M.questRow, q, env, q.home, "main")
      if ok and type(r) == "table" then
        local name = paint(r.colour, r.name) .. (r.marks ~= "" and (" " .. r.marks) or "")
        local lv = (type(r.level) == "number" and r.level >= 0) and tostring(r.level) or (r.level == -1 and "any" or "?")
        local xp = r.xp and ((r.xpEst and "~" or "") .. NS.Xp.num(r.xp)) or (r.xpNote == "max" and "-" or "?")
        local cells = { name }
        if opts.zone then cells[#cells + 1] = M.zoneName(q.home, env) end
        cells[#cells + 1] = lv
        cells[#cells + 1] = r.minLevel and tostring(r.minLevel) or "?"
        cells[#cells + 1] = xp
        cells[#cells + 1] = r.rewardsUnknown and paint("dim", "not known yet") or r.rewards
        cells[#cells + 1] = r.labelText or ""
        cells[#cells + 1] = (r.starts or "?") .. (r.hub and (" (" .. r.hub .. ")") or "")
        cells[#cells + 1] = r.stateText or ""
        local tip = { r.stateText or "" }
        if r.xpFull then tip[#tip + 1] = "Full XP: " .. NS.Xp.num(r.xpFull) end
        if r.labelText and r.labelText ~= "" then tip[#tip + 1] = r.labelText end
        tip[#tip + 1] = "Rewards: " .. (r.rewards or "")
        out[#out + 1] = { key = id, quest = id, cols = cells, tip = tip, state = r.state, colour = r.colour }
      end
    end
  end
  return out
end

-- The details pane as plain lines (when NS.QuestPane is absent): Model.questDetail's rows, a tick or cross on the
-- checklist lines, the mark at the right.
function Now.plainDetail(id, env)
  local M = NS.Model
  if not (M and id) then return {} end
  local ok, rows = pcall(M.questDetail, id, env or {})
  if not ok or type(rows) ~= "table" then return { { left = "This quest is not in the data." } } end
  local out = {}
  for _, r in ipairs(rows) do
    local t = r.text or ""
    if r.head then
      out[#out + 1] = { left = t, section = true, right = r.mark or "" }
    else
      if r.ok == true then t = paint("green", "+ ") .. t
      elseif r.ok == false then t = paint("red", "x " .. t)
      elseif r.kind == "req" then t = "? " .. t end
      if r.kind == "title" then t = paint(r.colour, t) end
      out[#out + 1] = { left = t, right = r.mark or "", quest = r.quest, wide = r.mark == nil }
    end
  end
  return out
end

return Now
