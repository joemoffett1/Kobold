-- Kobold's Candle: what is open to the character now (PLAN.md M4). Logic layer: plain Lua 5.1, no game call,
-- loads under LuaJIT with only KoboldsCandleNS defined, reads NS.DB / NS.Rules / NS.Xp / NS.Labels / NS.Model only
-- inside functions. Every function takes an env (PLAN 3.3). No route and no order of play: lists only.
--
--   Now.here(env [, start, budget, acc]) -> { zoneKey, can, active, ready, soon, judged }, next
--   Now.atLevel(env [, start, budget, acc]) -> rows, next
--       rows = { { zoneKey, name, n, minLevel, maxLevel, xp, estimate, xpUnknown, ids, kind, category }, ... } sorted
--       by n; kind = the zone's kind ("zone" | "dungeon" | "raid" | "category"), category = true for a category
--       (s0 "No zone recorded", class, profession, seasonal ...): the page lists real places first
--   NS.ZoneOffer.start(zoneKey, env) -> job              "At my level" including follow-ons, stepped by the caller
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
local function bucket()
  return { n = 0, ids = {}, xp = 0, xpUnknown = 0, estimate = false }
end

local function addQuest(t, q, env)
  t.n = t.n + 1
  t.ids[t.n] = q.id
  local xp, estimate
  if NS.Xp and NS.Xp.at then xp, estimate = NS.Xp.at(q, env.level) end
  if xp then t.xp = t.xp + xp else t.xpUnknown = t.xpUnknown + 1 end
  if estimate then t.estimate = true end
end

-- a quest at or near the character's level: within (range or 3); a scaling quest (level below 0) is at any level
function Now.isNear(q, L, range)
  if type(L) ~= "number" or not q then return false end
  local ql = q.level
  if type(ql) ~= "number" then return false end
  if ql < 0 then return true end
  if ql == 0 then return false end
  return math.abs(ql - L) <= (range or 3)
end

-- Every zone with quests the character can take (state open) that are not grey. Grey = Rules.isGrey == true; when
-- the game gave no grey answer nothing is taken as grey. opts (in acc on the first call, or Now.atLevel's 5th
-- argument): hideIgnored = true leaves out quests the player marked "ignore".
function Now.atLevel(env, start, budget, acc, opts)
  env = env or {}
  opts = opts or (acc and acc.opts) or {}
  acc = acc or { byZone = {}, order = {}, judged = 0, opts = opts }
  local pairsList = Now.zoneQuests(env.side)
  local R = NS.Rules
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
      row = bucket()
      row.zoneKey, row.kind, row.category = key, kind, kind == "category"
      acc.byZone[key] = row
      acc.order[#acc.order + 1] = key
    end
    addQuest(row, q, env)
    if type(q.level) == "number" and q.level > 0 then
      if not row.minLevel or q.level < row.minLevel then row.minLevel = q.level end
      if not row.maxLevel or q.level > row.maxLevel then row.maxLevel = q.level end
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

-- ---------------------------------------------------------------- A zone's offers (M1-129)
-- At my level, by home zone. Logic only. ZoneOffer.start(zoneKey, env) -> job.
-- Call job:step([budget]) once a frame -> more, operations. Discard on character change.
-- When ready, now, near, reachable and shut each have n, ids, xp,
-- xpUnknown and estimate, at today's level. Each quest is considered independently:
-- alternatives can both appear, so this is not a prediction of XP from one playthrough.
-- routes[id] lists the steps to open it (empty for now). A step has id, zoneKey,
-- action ("take", "complete" or "turnIn" for one held) and turnIn zone when applicable.
-- lines groups shut quests by their outside work, with the shortest entry steps.
local ZoneOffer = { BUDGET = 32 }
NS.ZoneOffer = ZoneOffer

-- The giver and destination can both differ from the journal's filing zone.
local function stepFor(job, q, action)
  local _, _, _, map = NS.Model.starterOf(q, job.zone.map)
  local start = map and ("m" .. map) or q.home
  local receiver = q.endsIn
  if not receiver and job.targets and q.ends then
    local _, _, _, mapID = NS.Model.starterOf({ starts = q.ends }, job.zone.map)
    receiver = mapID
  end
  local finish = receiver and ("m" .. receiver) or start
  local step = { id = q.id, action = action, zoneKey = action == "turnIn" and finish or start }
  if action ~= "take" then
    step.turnIn = finish
    if job.targets then step.knownFinish = receiver ~= nil end
  end
  step.away = step.zoneKey ~= job.zoneKey or (step.turnIn ~= nil and step.turnIn ~= job.zoneKey)
  return step
end

-- Only quest work can remove these failures. Never assume a level-up, an unknown
-- requirement, a changed profession or abandoning an exclusive quest.
local needs = { preAll = "complete", preAny = "complete", startingWith = "take",
  parent = "take", breadcrumbActive = "turnIn", disabledBy = "turnIn" }

local function choices(q, reasons, side)
  if #reasons.unknowns > 0 then return end
  for _, r in ipairs(reasons.fails) do if not needs[r.kind] then return end end
  local r = reasons.fails[1]
  if r.kind ~= "preAll" then return r.quests or { r.quest }, needs[r.kind] end
  -- A positive preAll accepts a completed exclusive alternative (Rules.reasons).
  local ids = { r.quest }
  for _, raw in ipairs(list(q.preAll)) do
    if raw == r.quest then
      local p = Q(raw, side)
      for _, id in ipairs(list(p and p.exclusive)) do ids[#ids + 1] = id end
    end
  end
  return ids, "complete"
end

-- A branch plays its quest steps on private overlays. A turn-in must also hide
-- that id from the original log. Do not copy the character's whole done set.
local function search(env, q)
  local sim = setmetatable({}, { __index = env })
  if env.done then sim.done = setmetatable({}, { __index = env.done }) end
  if env.log then
    sim.log = setmetatable({}, { __index = function(_, id)
      if not (sim.done and rawget(sim.done, id)) then return env.log[id] end
    end })
  end
  return { env = sim, todo = { { id = q.id } }, target = q, depth = 0, away = 0, path = {} }
end

local function play(job, s, goal, q, held)
  local id = q.id
  local action = held and "turnIn" or goal.action
  local step = stepFor(job, q, action)
  local sim = s.env
  if action == "take" then
    if not sim.log then return end
    sim.log[id] = "active"
  else
    if not sim.done then return end
    sim.done[id] = true
    if sim.log then sim.log[id] = nil end
  end
  s.depth = s.depth + 1
  s.path[s.depth] = step
  if step.away then s.away = s.away + 1 end
  -- Recheck the entire parent after each completion. This both shares ancestors
  -- between branches of preAll and catches exclusions introduced by this step.
  s.todo[#s.todo + 1] = { undo = step, restore = held and not NS.Rules.inLog(job.env, id) }
  s.todo[#s.todo + 1] = goal.parent
end

local function undo(s, op)
  local step = op.undo
  if step.action == "take" then s.env.log[step.id] = nil
  else s.env.done[step.id] = nil end
  if op.restore then s.env.log[step.id] = "active" end
  if step.away then s.away = s.away - 1 end
  s.path[s.depth] = nil
  s.depth = s.depth - 1
end

-- One stack operation. Enumerate choices, not just the locally cheapest child:
-- a longer child can share work with another requirement. A local route always
-- beats a detour; amongst routes of the same kind keep the fewest steps.
local function visit(job, s)
  local goal = table.remove(s.todo)
  if goal.undo then undo(s, goal); return end
  if s.localBest and s.away > 0 then return end
  if s.best and (s.localBest or s.away > 0) and s.depth >= #s.best then return end
  local id = goal.id
  if notYet(id, job.env) then return end
  local sim = s.env
  local q = Q(id, sim.side)
  if not q then return end
  local state, reasons = NS.Rules.state(q, sim)
  if reasons.ignored or reasons.failed then return end
  if goal.parent and (state == "ready" or state == "active") then
    play(job, s, goal, q, true)
  elseif state == "open" then
    if goal.parent then
      if goal.action ~= "turnIn" then play(job, s, goal, q, false) end
    else
      s.best, s.localBest = {}, s.away == 0
      for i, step in ipairs(s.path) do s.best[i] = step end
    end
  elseif state == "locked" then
    local ids, action = choices(q, reasons, sim.side)
    if not ids then return end
    for i = #ids, 1, -1 do
      local parent = goal
      while parent and parent.id ~= ids[i] do parent = parent.parent end
      if not parent then s.todo[#s.todo + 1] = { id = ids[i], action = action, parent = goal } end
    end
  end
end

local function record(job, s)
  local route, q, env = s.best, s.target, job.env
  if not route then return end
  job.routes[q.id] = route
  if #route == 0 then
    addQuest(job.now, q, env)
    if Now.isNear(q, env.level) then addQuest(job.near, q, env) end
  end
  if s.localBest then
    -- Now and near use the journal's home zone. To pick up this quest locally
    -- its own giver must also be here, or have no known location. A remote
    -- pickup alone isn't an outside prerequisite that locks a quest line.
    if not stepFor(job, q, "take").away then addQuest(job.reachable, q, env) end
    return
  end
  addQuest(job.shut, q, env)
  local outside = {}
  for _, step in ipairs(route) do
    if step.away then outside[#outside + 1] = step.id .. step.action end
  end
  local key = table.concat(outside, ",")
  local line = job.bySteps[key]
  if not line then
    line = bucket()
    job.bySteps[key] = line
    job.lines[#job.lines + 1] = line
  end
  if not line.steps or #route < #line.steps then line.id, line.steps = q.id, route end
  addQuest(line, q, env)
end

local function advance(job)
  if job.search then
    visit(job, job.search)
    if #job.search.todo == 0 then
      record(job, job.search)
      job.search = nil
    end
    return
  end
  local ids = job.zone and (job.targets or job.zone.quests)
  local id = ids and ids[job.index]
  if not id then job.ready = true; return end
  job.index = job.index + 1
  if job.seen[id] then return end
  job.seen[id] = true
  local q = Q(id, job.env.side)
  -- Explicit comparison targets already passed the verified band test.
  if q and (job.targets or not NS.Rules.isGrey(q, job.env)) then job.search = search(job.env, q) end
end

local function step(job, budget)
  local used = 0
  budget = math.max(1, floor(tonumber(budget) or ZoneOffer.BUDGET))
  while not job.ready and used < budget do
    advance(job)
    used = used + 1
  end
  return not job.ready, used
end

function ZoneOffer.start(zoneKey, env, targets)
  -- Even the diagnostic "show not in game" switch cannot make these offers.
  env = setmetatable({ showNotInGame = false }, { __index = env })
  local zone = Z(zoneKey, env.side)
  if zone and NS.Model.placeHidden(zoneKey, zone) then zone = nil end
  return { zoneKey = zoneKey, zone = zone, targets = targets, env = env, index = 1, seen = {}, step = step, ready = false,
    now = bucket(), near = bucket(), reachable = bucket(), shut = bucket(), routes = {}, lines = {}, bySteps = {} }
end

-- Book comparison. Only the ordinary quest-level survey at 36 verified
-- a cutoff (notes/client-data.md). Do not extrapolate from GetTrivialRange.
local firstGreen = { [36] = 31 }
function ZoneOffer.band(level)
  local low = type(level) == "number" and firstGreen[level + 1]
  if low then return low, level + 3 end
end

function ZoneOffer.payout(q)
  local n = q.reward and q.reward.money
  if type(n) == "number" then return math.max(0, n) end
end

local function offerZone(job, key)
  local z = Z(key, job.env.side)
  if not z or NS.Model.placeHidden(key, z) then return end
  local group = z.kind == "raid" and "dungeon" or z.kind or "zone"
  local now = bucket()
  now.money, now.moneyUnknown = 0, 0
  local row = { key = key, group = group, name = NS.Model.zoneName(key, job.env), map = z.map,
    seen = {}, now = now, routes = {}, opens = {}, pending = {}, both = 0, reasons = {} }
  if job.low then row.range, row.level, row.earlier, row.other = bucket(), bucket(), bucket(), bucket() end
  return row
end

local function scanOffer(job, pair)
  local key, id, env = pair[1], pair[2], job.env
  local z = job.byZone[key]
  if z == nil then
    z = offerZone(job, key) or false
    job.byZone[key] = z
    if z then job.scan[#job.scan + 1] = z end
  end
  if not z or z.seen[id] or notYet(id, env) then return end
  z.seen[id] = true
  local q = Q(id, env.side)
  if not q then return end
  local state, why = NS.Rules.state(q, env)
  if why.ignored then return end
  local band = job.low and type(q.level) == "number" and q.level >= job.low and q.level <= job.high
  if state == "open" then
    addQuest(z.now, q, env)
    local money = ZoneOffer.payout(q)
    if money then z.now.money = z.now.money + money else z.now.moneyUnknown = z.now.moneyUnknown + 1 end
    if band then addQuest(z.range, q, env) end
  elseif band and (state == "soon" or state == "locked" or state == "unknown") then
    z.pending[#z.pending + 1] = id
    z.reasons[id] = NS.Rules.stateLine(q, env, state, why)
  end
end

-- Each target enters the first successful projection only. Keep the two
-- overlapping requirements separate. Count all XP at the current level.
local function classify(job, z, id, route)
  local q = Q(id, job.env.side)
  if not route then addQuest(z.other, q, job.env) return end
  z.opens[id], z.routes[id] = job.level, route
  if job.level > job.env.level then
    addQuest(z.level, q, job.env)
    if #route > 0 then z.both = z.both + 1 end
  end
  if #route > 0 then addQuest(z.earlier, q, job.env) end
end

local function advanceBook(job)
  if job.index <= #job.pairs then
    scanOffer(job, job.pairs[job.index])
    job.index = job.index + 1
    return
  end
  local z = job.scan[job.zone]
  if not z then job.ready = true return end
  if not job.path then
    if #z.pending == 0 then
      if z.now.n > 0 or next(z.reasons) then job.zones[#job.zones + 1] = z end
      z.pending, z.seen = nil, nil
      job.zone, job.level = job.zone + 1, job.env.level
      return
    end
    local env = Now.levelEnv(job.env, job.level)
    job.path = ZoneOffer.start(z.key, env, z.pending)
    z.pending, job.target = {}, 1
  end
  if not job.path.ready then job.path:step(1) return end
  local id = job.path.targets[job.target]
  if not id then job.level, job.path = job.level + 1, nil return end
  job.target = job.target + 1
  local route = job.path.routes[id]
  if route or job.level >= NS.Xp.MAX_LEVEL then classify(job, z, id, route)
  else z.pending[#z.pending + 1] = id end
end

local function bookStep(job, budget)
  local n = 0
  while not job.ready and n < (budget or ZoneOffer.BUDGET) do
    advanceBook(job)
    n = n + 1
  end
  return not job.ready, n
end

function ZoneOffer.compare(env)
  local low, high = ZoneOffer.band(env.level)
  local copy = Now.levelEnv(env, env.level)
  copy.showNotInGame = false
  return { low = low, high = high, env = copy, level = copy.level, step = bookStep, ready = false,
    pairs = Now.zoneQuests(copy.side), index = 1, zone = 1, scan = {}, byZone = {}, zones = {} }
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
  if e.level ~= level then
    -- The live client's answers describe this character right now, never the projected level.
    e.effectiveLevel, e.questDifficulty, e.questLevel, e.levelDifficulty = nil, nil, nil, nil
    e.isTrivial, e.trivial, e.logInfo = nil, nil, nil
  end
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
        local xp = r.xp and NS.Xp.num(r.xp) or (r.xpNote == "max" and "-" or "?")
        local cells = { name }
        if opts.zone then cells[#cells + 1] = M.zoneName(q.home, env) end
        cells[#cells + 1] = lv
        cells[#cells + 1] = r.minLevel and tostring(r.minLevel) or "?"
        cells[#cells + 1] = r.xp and NS.Skin and NS.Skin.rewardText and NS.Skin.rewardText("xp", xp) or xp
        cells[#cells + 1] = r.rewardsUnknown and paint("dim", "not known yet") or r.rewards
        cells[#cells + 1] = r.labelText or ""
        cells[#cells + 1] = (r.starts or "?") .. (r.hub and (" (" .. r.hub .. ")") or "")
        cells[#cells + 1] = r.stateText or ""
        local tip = { r.stateText or "" }
        if r.xpFull then
          local full = NS.Xp.num(r.xpFull)
          tip[#tip + 1] = "Full XP: " .. (NS.Skin and NS.Skin.rewardText and NS.Skin.rewardText("xp", full) or full)
        end
        if r.labelText and r.labelText ~= "" then tip[#tip + 1] = r.labelText end
        tip[#tip + 1] = "Rewards: " .. (r.rewards or "")
        out[#out + 1] = { key = id, quest = id, cols = cells, tip = tip, state = r.state, colour = r.colour }
      end
    end
  end
  return out
end

-- Without QuestPane the checklist still has ticks and crosses. Keep Model's diagnostic rows internal.
function Now.plainDetail(id, env)
  local M = NS.Model
  if not (M and id) then return {} end
  local ok, rows = pcall(M.questDetail, id, env or {})
  if not ok or type(rows) ~= "table" then return { { left = "This quest is not in the data." } } end
  local out = {}
  for _, r in ipairs(rows) do
    if r.kind ~= "data" and not (r.head and r.text == "Data") then
      local t = r.text or ""
      if r.ok == true then t = paint("green", "+ ") .. t
      elseif r.ok == false then t = paint("red", "x " .. t)
      elseif r.kind == "req" then t = "? " .. t end
      if r.kind == "title" then t = paint(r.colour, t) end
      out[#out + 1] = { left = t, right = "", section = r.head or nil, quest = r.quest, wide = true }
    end
  end
  return out
end

return Now
