-- Kobold's Candle: chains and goals (PLAN.md 4.5). Logic layer: plain Lua 5.1, no game call.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Chains = {}
NS.Chains = Chains

local function list(t)
  if type(t) == "table" then return t end
  if type(t) == "number" and t ~= 0 then return { t } end
  return {}
end
-- preAll ids may be negative in QuestieDB (a marker for its exclusive check): the quest is the absolute id
local function qids(t)
  local o = {}
  for _, v in ipairs(list(t)) do if type(v) == "number" and v ~= 0 then o[#o + 1] = math.abs(v) end end
  return o
end
local function one(v) if type(v) == "number" and v ~= 0 then return v end return nil end

local function Q(id, side)
  local DB = NS.DB
  if not DB or not DB.quest then return nil end
  return DB.quest(id, side)
end

local function sideOf(env) return env and env.side or nil end

-- A quest's name with its tag (Rules.tagged -> Model.taggedName; review R14). With only a side, one env table per
-- side is kept, so Model's per-env cache holds across calls.
local sideEnvs = {}
local function tname(id, envOrSide)
  local R = NS.Rules
  if not R then return "quest " .. tostring(id) end
  local env = envOrSide
  if type(env) ~= "table" then
    local k = env == "H" and "H" or (env == "A" and "A" or "-")
    env = sideEnvs[k]
    if not env then env = { side = (k ~= "-") and k or nil }; sideEnvs[k] = env end
  end
  if type(R.tagged) == "function" then return R.tagged(id, env) end
  return R.questName(id, env.side)
end
Chains.tname = tname

local function stateOf(id, env)
  local q = Q(id, sideOf(env))
  if not q then return "missing" end
  if not NS.Rules then return nil end
  return (NS.Rules.state(q, env or {}))
end

-- Cut edges recorded by the build: set["from>to"] = true
local function cutSet()
  local DB = NS.DB
  local cuts = DB and DB.cuts
  local set, n = {}, 0
  if type(cuts) == "table" then
    for _, c in ipairs(cuts) do
      local f, t = c.from or c[1], c.to or c[2]
      if f and t then set[f .. ">" .. t] = true; n = n + 1 end
    end
  end
  return set, n
end

local function cutsTouching(ids)
  local DB = NS.DB
  local out = {}
  if not DB or type(DB.cuts) ~= "table" then return out end
  for _, c in ipairs(DB.cuts) do
    local f, t = c.from or c[1], c.to or c[2]
    if ids[f] or ids[t] then out[#out + 1] = { from = f, to = t } end
  end
  return out
end

-- The whole edge index, built once per side. Reset with Chains.reset() when the data changes.
local index = {}
local listCache = {}
local namedCache = {}
local rootNames = {}       -- [side .. root] = the unnamed group's name (its deepest quest, tagged)
local nextInCache = {}     -- [side] = reverse next edges, filled one connected group at a time when baked
local posCache = {}        -- [shape key] = { n, map = { [id] = pos | false } } (Chains.pos, M1-056)
local posBuckets = 0
local closedCache          -- [zone key] = true: a dungeon or raid the quest data marks closed (hiddenPlaceIn)
local prevMemo = {}        -- [side .. vside] = { [id] = the step before | false } (prevOf: data only)
local nextMemo = {}        -- [side] = { [id] = nextRaw | false }
local placeMemo = {}       -- [a name] = the closed place it names | false (hiddenPlaceIn)
local shapeMemo = {}       -- [side .. vside] = { [a line's last quest] = its shape | false } (lineCore)
local homeSide             -- the side the last walk read (closedByData reads the quests' homes on it)
function Chains.reset()
  index = {}; listCache = {}; namedCache = {}; rootNames = {}; sideEnvs = {}
  nextInCache = {}; posCache = {}; posBuckets = 0; closedCache = nil
  prevMemo = {}; nextMemo = {}; placeMemo = {}; shapeMemo = {}
  local M = NS.Model                                   -- quest names may have changed: the name index too
  if type(M) == "table" and type(M.resetNames) == "function" then pcall(M.resetNames) end
end

-- The groups tools/chain_names.py baked into DataChains.lua (each quest's group and depth, per side), used only
-- while DB.meta matches the stamp written with them, so a data file built at another time is never trusted.
-- Chains.useBaked(false) turns them off (the tests compare both ways).
local bakedOn = true
function Chains.useBaked(on) bakedOn = on ~= false; Chains.reset() end

local function chainData()
  local d = NS.DataChains
  return type(d) == "table" and d or nil
end

function Chains.bakedValid()
  local d, DB = chainData(), NS.DB
  if not d or type(d.stamp) ~= "table" or type(d.groups) ~= "table" or not DB or type(DB.meta) ~= "table" then
    return false
  end
  local m, s = DB.meta, d.stamp
  local c = type(m.counts) == "table" and m.counts or {}
  return s.built == m.built and s.questiedb == m.questiedb and s.quests == c.quests and s.questsH == c.questsH
end

local function bakedIndex(side)
  if not bakedOn or not Chains.bakedValid() then return nil end
  local str = chainData().groups[side == "H" and "H" or "A"]
  if type(str) ~= "string" then return nil end
  local ix = { nextIn = {}, comp = {}, members = {}, depth = {}, zone = {}, qside = {}, baked = true }
  for zone, body in str:gmatch("([^|;]*)|([^;]+)") do
    local members = {}
    for id, d, s in body:gmatch("(%-?%d+):(%d+)(%a?)") do
      id = tonumber(id)
      members[#members + 1] = id
      ix.depth[id] = tonumber(d)
      if s == "a" then ix.qside[id] = "A" elseif s == "h" then ix.qside[id] = "H" end
    end
    if #members > 0 then
      table.sort(members)
      local root = members[1]
      for _, m in ipairs(members) do ix.comp[m] = root end
      ix.members[root] = members
      ix.zone[root] = zone ~= "" and zone or nil
    end
  end
  return ix
end

local function build(side)
  local key = side or "-"
  if index[key] then return index[key] end
  local baked = bakedIndex(side)
  if baked then index[key] = baked; return baked end
  local DB = NS.DB
  local ix = { adj = {}, nextIn = {}, comp = {}, members = {}, depth = {}, zone = {}, qside = {} }
  local function link(a, b)
    if not a or not b or a == b then return end
    ix.adj[a] = ix.adj[a] or {}; ix.adj[a][b] = true
    ix.adj[b] = ix.adj[b] or {}; ix.adj[b][a] = true
  end
  local ids = (DB and DB.questIds and DB.questIds()) or {}
  for _, id in ipairs(ids) do
    local q = Q(id, side)
    if q then
      for _, p in ipairs(qids(q.preAll)) do link(id, p) end
      for _, p in ipairs(list(q.preAny)) do link(id, p) end
      link(id, one(q.parent))
      local nx = one(q.next)
      if nx then
        link(id, nx)
        ix.nextIn[nx] = ix.nextIn[nx] or {}
        table.insert(ix.nextIn[nx], id)
      end
      link(id, one(q.breadcrumbFor))
    end
  end
  -- connected groups (direction ignored)
  for _, id in ipairs(ids) do
    if ix.adj[id] and not ix.comp[id] then
      local stack, members = { id }, {}
      ix.comp[id] = id
      while #stack > 0 do
        local a = table.remove(stack)
        members[#members + 1] = a
        for b in pairs(ix.adj[a]) do
          if not ix.comp[b] then ix.comp[b] = id; stack[#stack + 1] = b end
        end
      end
      local low = id
      for _, m in ipairs(members) do if m < low then low = m end end
      for _, m in ipairs(members) do ix.comp[m] = low end
      table.sort(members)
      ix.members[low] = members
    end
  end
  index[key] = ix
  return ix
end
Chains.index = build

-- What a quest needs first: preAll (all), preAny (one of), parent.
local function needs(q)
  return qids(q.preAll), qids(q.preAny), one(q.parent)
end

-- Draw a straight path or two parallel paths until they meet. More complicated
-- graphs (including cycles) use explicit input lists instead of invented joins.
local function branches(g, by)
  local roots, rows, count = {}, {}, 0
  for _, n in ipairs(g.nodes) do
    if #n.before == 0 then roots[#roots + 1] = n.id end
  end
  while #roots > 0 do
    local row, nextId = {}, nil
    if #roots > 2 then return end
    for i, id in ipairs(roots) do
      local arm = {}
      row[i] = arm
      repeat
        local n = by[id]
        arm[#arm + 1], count = n, count + 1
        if count > #g.nodes then return end
        if #roots == 1 then
          nextId = n.after
          break
        end
        if #n.after > 1 then return end
        id = n.after[1]
      until not id or #by[id].before > 1
      if #roots == 2 then
        if i == 1 then nextId = id
        elseif nextId ~= id then return end
      end
    end
    if #roots == 2 then
      if nextId then
        local n = by[nextId]
        if #n.before ~= 2 or #n.any == 1 then return end
        row.join = #n.any == 2 and "either" or "both"
      end
      roots = nextId and { nextId } or {}
    else roots = nextId end
    rows[#rows + 1] = row
  end
  if count == #g.nodes then return rows end
end

-- Only real prerequisite edges belong in Quest trees. opens is the packed
-- reverse lookup. Confirm each candidate against its own prerequisites, so
-- next, breadcrumbs, missing quests and same-name steps never connect groups.
function Chains.forest(seeds, visibleQuest)
  local by, queue, groups = {}, {}, {}
  local function visit(id)
    if by[id] == nil then
      local q = visibleQuest(id)
      local n = q and { id = id, before = {}, any = {}, after = {} } or false
      by[id] = n
      if n then
        n.allIds, n.anyIds, n.parent = needs(q)
        n.opens = qids(q.opens)
        queue[#queue + 1] = n
      end
    end
    return by[id]
  end
  for _, id in ipairs(seeds) do visit(id) end
  for _, n in ipairs(queue) do
    local added = {}
    local function link(id, alt)
      local p = visit(id)
      if p and not added[id] then
        added[id] = true
        n.before[#n.before + 1], p.after[#p.after + 1] = id, n.id
        if alt then n.any[#n.any + 1] = id end
      end
    end
    for _, id in ipairs(n.allIds) do link(id) end
    if n.parent then link(n.parent) end
    for _, id in ipairs(n.anyIds) do link(id, #n.anyIds > 1) end
    for _, id in ipairs(n.opens) do visit(id) end
    n.opens, n.allIds, n.anyIds, n.parent = nil, nil, nil, nil
  end
  local seen = {}
  for _, seed in ipairs(seeds) do
    if by[seed] and not seen[seed] then
      local g = { key = seed, nodes = { by[seed] } }
      seen[seed] = true
      for _, n in ipairs(g.nodes) do
        g.key = math.min(g.key, n.id)
        for _, ids in ipairs({ n.before, n.after }) do
          table.sort(ids)
          for _, id in ipairs(ids) do
            if not seen[id] then
              seen[id] = true
              g.nodes[#g.nodes + 1] = by[id]
            end
          end
        end
      end
      -- Stable prerequisite order. Leave a loop's members in ID order.
      table.sort(g.nodes, function(a, b) return a.id < b.id end)
      local ordered, left = {}, {}
      for _, n in ipairs(g.nodes) do
        left[n.id] = #n.before
        if #n.before == 0 then ordered[#ordered + 1] = n end
      end
      for _, n in ipairs(ordered) do
        for _, id in ipairs(n.after) do
          left[id] = left[id] - 1
          if left[id] == 0 then ordered[#ordered + 1] = by[id] end
        end
      end
      for _, n in ipairs(g.nodes) do
        if left[n.id] > 0 then ordered[#ordered + 1] = n end
      end
      g.nodes = ordered
      g.rows = branches(g, by)
      g.complex = not g.rows
      groups[#groups + 1] = g
    end
  end
  return groups
end

-- Depth: 1 for a quest with nothing before it, else 1 + the deepest quest it needs
-- (an "any of" group counts as its shallowest alternative; a quest whose `next` names this one counts too).
function Chains.depth(id, side)
  local ix = build(side)
  local memo = ix.depth
  -- visiting[x] = x's place on the walk's stack. A loop the build did not cut stops where it is met (counts 0). A
  -- quest on such a loop is never kept in the memo (its depth is worked out from itself each time), so the depth of a
  -- quest never depends on which quest was asked first (the logic review's "call order" finding).
  local visiting, top = {}, 0
  local function d(x)
    if memo[x] then return memo[x], math.huge end
    if visiting[x] then return 0, visiting[x] end
    top = top + 1
    local pos = top
    visiting[x] = pos
    local q = Q(x, side)
    local best, low = 0, math.huge
    local function take(p)
      local v, l = d(p)
      if l < low then low = l end
      return v
    end
    if q then
      local all, any, parent = needs(q)
      for _, p in ipairs(all) do local v = take(p); if v > best then best = v end end
      if #any > 0 then
        local lo
        for _, p in ipairs(any) do local v = take(p); if not lo or v < lo then lo = v end end
        if lo > best then best = lo end
      end
      if parent then local v = take(parent); if v > best then best = v end end
      for _, p in ipairs(ix.nextIn[x] or {}) do local v = take(p); if v > best then best = v end end
    end
    visiting[x] = nil
    top = top - 1
    -- kept only when no loop was met below; a quest on a loop is worked out again each time (from itself)
    if low == math.huge then memo[x] = best + 1 end
    if low >= pos then low = math.huge end      -- the loop closed here: what is above does not depend on it
    return best + 1, low
  end
  return (d(id))
end

-- Chains.before(id, env) -> steps
--   steps[i] = { id, name, state }                                   one quest
--            | { any = { {id, name, state, missing}, ... }, id = <first alternative>, state }   an "any of" group
--   in an order that can be done top to bottom; the target itself is not a step.
--   steps.cuts = edges the build cut that touch these quests; steps.loops = loops found here and not cut.
function Chains.before(id, env)
  env = env or {}
  local side = sideOf(env)
  local steps, placed, loops = {}, {}, {}
  local visiting = {}
  local missingMemo = {}

  -- missing(x): steps still to do for x itself and everything it needs (choosing the cheapest "any of")
  local mvisit = {}
  local function missing(x)
    if missingMemo[x] then return missingMemo[x] end
    if mvisit[x] then return 0 end
    mvisit[x] = true
    local st = stateOf(x, env)
    local n = 0
    if st ~= "done" then
      n = 1
      local q = Q(x, side)
      if q then
        local all, any, parent = needs(q)
        for _, p in ipairs(all) do n = n + missing(p) end
        if parent then n = n + missing(parent) end
        if #any > 0 then
          local low
          for _, p in ipairs(any) do local v = missing(p); if not low or v < low then low = v end end
          n = n + low
        end
      end
    end
    mvisit[x] = nil
    missingMemo[x] = n
    return n
  end

  local function orderAny(any)
    local alts = {}
    for i, p in ipairs(any) do
      local st = stateOf(p, env)
      alts[#alts + 1] = { id = p, name = tname(p, env), state = st,
        missing = missing(p), pos = i }
    end
    table.sort(alts, function(a, b)
      local ad, bd = a.state == "done", b.state == "done"
      if ad ~= bd then return ad end
      if a.missing ~= b.missing then return a.missing < b.missing end
      return a.pos < b.pos
    end)
    return alts
  end

  local function visit(x, isTarget)
    if placed[x] then return end
    if visiting[x] then loops[#loops + 1] = x; return end
    visiting[x] = true
    local q = Q(x, side)
    if q then
      local all, any, parent = needs(q)
      for _, p in ipairs(all) do visit(p) end
      if parent then visit(parent) end
      if #any > 0 then
        local alts = orderAny(any)
        local first = alts[1]
        if not placed["any:" .. first.id] then
          visit(first.id, true)                    -- its own needs first; the group is the step
          placed["any:" .. first.id] = true
          local done = first.state == "done"
          steps[#steps + 1] = { any = alts, id = first.id, name = first.name, state = done and "done" or first.state }
          for _, a in ipairs(alts) do placed[a.id] = placed[a.id] or "group" end
        end
      end
    end
    visiting[x] = nil
    if not isTarget then
      placed[x] = true
      steps[#steps + 1] = { id = x, name = tname(x, env),
        state = stateOf(x, env) }
    end
  end

  -- the target's needs, then mark the target's own "any of" alternatives
  local q = Q(id, side)
  if q then visit(id, true) end
  -- the target was visited as a target: remove a step that is the target itself (loops back to it)
  for i = #steps, 1, -1 do if steps[i].id == id and not steps[i].any then table.remove(steps, i) end end
  -- groups whose chosen alternative was visited "as target" were not placed as single steps: correct order
  local ids = { [id] = true }
  for _, s in ipairs(steps) do
    ids[s.id] = true
    if s.any then for _, a in ipairs(s.any) do ids[a.id] = true end end
  end
  steps.cuts = cutsTouching(ids)
  steps.loops = loops
  return steps
end

-- Chains.after(id [, side]) -> ids: what completing it opens directly (q.opens)
function Chains.after(id, side)
  local q = Q(id, side)
  local out = {}
  for _, x in ipairs(list(q and q.opens)) do out[#out + 1] = x end
  return out
end

-- Chains.afterAll(id [, side]) -> ids: everything downstream, nearest first
function Chains.afterAll(id, side)
  local seen, out, queue = { [id] = true }, {}, { id }
  local h = 1
  while queue[h] do
    local x = queue[h]; h = h + 1
    for _, y in ipairs(Chains.after(x, side)) do
      if not seen[y] then seen[y] = true; out[#out + 1] = y; queue[#queue + 1] = y end
    end
  end
  return out
end

-- The named chains of DataChains.lua for one side: { byAnchor = { [id] = entry }, list = { entry, ... } }
-- entry = { key, name, kind, estimate, series, anchors = {ids} }; only entries with an anchor on that side.
local function namedFor(side)
  local key = side == "H" and "H" or "A"
  if namedCache[key] then return namedCache[key] end
  local out = { byAnchor = {}, list = {}, byKey = {} }
  local d = chainData()
  if d and type(d.named) == "table" then
    for _, e in ipairs(d.named) do
      if type(e) == "table" and type(e.key) == "string" and type(e.name) == "string" then
        local anchors = {}
        for _, id in ipairs(list(e[key])) do if type(id) == "number" then anchors[#anchors + 1] = id end end
        if #anchors > 0 then
          local entry = { key = e.key, name = e.name, kind = e.kind, estimate = e.estimate ~= false,
            series = e.series == true, anchors = anchors }
          out.list[#out.list + 1] = entry
          out.byKey[e.key] = entry
          for _, id in ipairs(anchors) do out.byAnchor[id] = out.byAnchor[id] or entry end
        end
      end
    end
  end
  namedCache[key] = out
  return out
end
Chains.namedFor = namedFor

-- A hand-given name for a group: DB.chainName / DB.chainNames first (tests, later data), then DataChains.lua.
-- -> name, entry (the DataChains entry, nil for a DB name)
local function handName(ids, side)
  local DB = NS.DB
  if DB then
    for _, x in ipairs(ids) do
      if type(DB.chainName) == "function" then
        local ok, n = pcall(DB.chainName, x)
        if ok and n then return n end
      elseif type(DB.chainNames) == "table" and DB.chainNames[x] then
        return DB.chainNames[x]
      end
    end
  end
  local named = namedFor(side)
  for _, x in ipairs(ids) do
    local e = named.byAnchor[x]
    if e then return e.name, e end
  end
  return nil
end

-- Chains.part(id [, side]) -> key, index | nil: the quest's group key and step, as Chains.of gives them, without the
-- group's name or order (what Model.distinct needs; it cannot ask for a name: naming a group tags its deepest quest,
-- which asks Model.distinct again).
function Chains.part(id, side)
  if type(side) == "table" then side = side.side end
  local ix = build(side)
  local root = ix.comp[id]
  if not root then return nil end
  local members = ix.members[root]
  if not members or #members < 2 then return nil end
  return "c" .. root, Chains.depth(id, side)
end

-- Chains.of(id [, side]) -> { key, name, ids, index, count, named } or nil for a quest in no chain
function Chains.of(id, side)
  if type(side) == "table" then side = side.side end
  local ix = build(side)
  local root = ix.comp[id]
  if not root then return nil end
  local members = ix.members[root]
  if not members or #members < 2 then return nil end
  local deepest, deep = nil, 0
  for _, m in ipairs(members) do
    local d = Chains.depth(m, side)
    if d > deep or (d == deep and m < deepest) then deep, deepest = d, m end
  end
  local given, entry = handName(members, side)
  local rk = tostring(side) .. ":" .. tostring(root)
  local plain = rootNames[rk]
  if not given and not plain then
    local R = NS.Rules
    plain = tname(deepest, side)
    -- named while a tag was being worked out (Rules.naming): the plain name, not kept
    if not (R and type(R.naming) == "function" and R.naming()) then rootNames[rk] = plain end
  end
  local ids = {}
  for _, m in ipairs(members) do ids[#ids + 1] = m end
  table.sort(ids, function(a, b)
    local da, db = Chains.depth(a, side), Chains.depth(b, side)
    if da ~= db then return da < db end
    return a < b
  end)
  -- the one title rule (Chains.title): a group's name never names a place not known in Forever either (the Chain
  -- filter's words, the chains list, /candle copy: second review of M1-056)
  local M = NS.Model
  local name, renamed = Chains.title(given or plain or tostring(deepest), ids, #ids, side, side, function(a)
    if type(M) ~= "table" or type(M.notInGameHidden) ~= "function" then return false end
    local okH, h = pcall(M.notInGameHidden, a)
    return okH and h == true
  end)
  if renamed then given, entry = nil, nil end
  return {
    key = "c" .. root,
    name = name, renamed = renamed,
    named = given ~= nil or renamed ~= nil,
    -- added in M6: a DataChains name is original-game knowledge (~) unless Wowhead's series backs it
    estimate = entry and entry.estimate or false, nameKey = entry and entry.key or nil, kind = entry and entry.kind or nil,
    ids = ids, index = Chains.depth(id, side), count = deep,
  }
end

-- ================================================================================================================
-- M1-056: a quest's line, the chain a quest page shows (Candle's quest page and the Compendium's, Box.chainBlocks).
-- The groups above join every quest that touches another (prerequisites, next, breadcrumbs, undirected): good for
-- the chains list, too wide for "step x of n" (Scarlet Diversions was step 4 of 26: three lead-ins, the key line,
-- the cauldron line and Alas, Andorhal). A line is the quest data's own line through one quest, as the approved
-- prototype draws it (compendium.html `chain`): back along the prerequisite, forward along `next`.
-- ================================================================================================================

-- in the data and not locked to the other faction (also Chains.steps' test)
local function viewable(id, side)
  local q = Q(id, side)
  if not q then return false end
  if q.side and side and q.side ~= side then return false end
  return true
end
local viewableOn = viewable

-- is p a lead-in (breadcrumb) of x: p's breadcrumbFor names x, or x lists p among its breadcrumbs
local function leadOf(p, x, side)
  local qp = Q(p, side)
  if qp and one(qp.breadcrumbFor) == x then return true end
  local qx = Q(x, side)
  local bs = qx and qx.breadcrumbs
  if type(bs) == "number" then return bs ~= 0 and math.abs(bs) == p end
  if type(bs) == "table" then
    for _, b in ipairs(bs) do if type(b) == "number" and b ~= 0 and math.abs(b) == p then return true end end
  end
  return false
end

-- Every next edge joins its endpoints in the baked component graph. Only
-- decode quests in the requested group, even for a quest without preAll.
-- The fallback keeps the raw scan for synthetic or unmatched data sets.
local function nextIn(side, target)
  local k = side or "-"
  local t = nextInCache[k]
  if not t then
    -- A substitute quest provider may inherit DB.meta without owning the
    -- stamped quest data. Its edges must come from its own questIds.
    local ix = NS.DB and rawget(NS.DB, "meta") and (index[k] or bakedIndex(side))
    if ix then index[k] = ix end
    t = { groups = ix and ix.baked and ix or nil, read = {}, edges = {} }
    nextInCache[k] = t
  end
  local root = t.groups and t.groups.comp[target]
  if t.groups and not root then return nil end
  local edges = t.edges
  if t.read[root or 0] then return edges[target] end
  local DB = NS.DB
  local ids = root and t.groups.members[root] or (DB and type(DB.questIds) == "function" and DB.questIds()) or {}
  for _, id in ipairs(ids) do
    local q = Q(id, side)
    local nx = q and one(q.next)
    if nx and nx ~= id then edges[nx] = edges[nx] or {}; table.insert(edges[nx], id) end
  end
  -- bakedIndex already sorts the member ids.
  if not root then
    for _, ys in pairs(edges) do table.sort(ys) end
  end
  t.read[root or 0] = true
  return edges[target]
end

-- the step before x on its line: the prerequisite whose `next` names x, else the first of preAll then preAny (the
-- prototype's pre[0]); with no prerequisite at all, a quest whose `next` names x (review of M1-056: Tome of Divinity
-- 1642 lists none, 1641's `next` names it; without this 1642 was step 2 on 1641's page and step 1 on its own).
-- Lead-ins and ids not in the data are never it. -> id | nil
-- With vside (the side the line is drawn for) a quest that side may take comes first, in the same order.
local function prevOfRaw(x, side, vside)
  local q = Q(x, side)
  if not q then return nil end
  local cands = {}
  for _, p in ipairs(qids(q.preAll)) do cands[#cands + 1] = p end
  for _, p in ipairs(qids(q.preAny)) do cands[#cands + 1] = p end
  local best, bestRank
  for _, p in ipairs(cands) do
    if p ~= x and Q(p, side) and not leadOf(p, x, side) then
      local rank = (one(Q(p, side).next) == x and 0 or 1) + ((vside and not viewable(p, vside)) and 2 or 0)
      if not bestRank or rank < bestRank then best, bestRank = p, rank end
    end
  end
  if best or #cands > 0 then return best end
  for _, p in ipairs(nextIn(side, x) or {}) do
    local qp = Q(p, side)
    if qp and not one(qp.breadcrumbFor) and not leadOf(p, x, side) then
      local rank = (vside and not viewable(p, vside)) and 1 or 0
      if not bestRank or rank < bestRank then best, bestRank = p, rank end
    end
  end
  return best
end
-- kept per quest (the data alone decides it; Chains.reset drops it): a page and Chains.pos walk the same steps
-- many times (second review of M1-056: Chains.pos over every quest cost 0.6 s)
local function prevOf(x, side, vside)
  local k = (side or "-") .. (vside or "-")
  local m = prevMemo[k]
  if not m then m = {}; prevMemo[k] = m end
  local v = m[x]
  if v == nil then v = prevOfRaw(x, side, vside) or false; m[x] = v end
  return v or nil
end
Chains.prevOf = prevOf

-- is x one of the alternatives (preAny) of n
local function altOf(x, n, side)
  local qn = Q(n, side)
  for _, p in ipairs(qids(qn and qn.preAny)) do if p == x then return true end end
  return false
end

-- the step after x: its `next`, unless x is a lead-in of it (a lead-in leads to a line, it is not one); with no
-- `next`, the one quest it opens when that quest needs it (the data names no line, but there is only one way on:
-- Necromancy 101, one of forty first steps, then Research Access). nextRaw: that quest; nextOf: the walk is
-- symmetric (review of M1-056): the quest after x is taken only when its own step before (prevOf) is x, else x's
-- line ends at x and the quest is linked as another chain ("Also opens"). So every quest's steps before it are its
-- prevOf walk on every page, and a step's number is the same wherever it shows. -> id | nil
local function nextRawOf(x, side)
  local q = Q(x, side)
  if not q then return nil end
  if one(q.breadcrumbFor) then return nil end
  local nx = one(q.next)
  if not nx then
    local o = list(q.opens)
    if #o ~= 1 then return nil end
    local qo = Q(o[1], side)
    if not qo then return nil end
    -- it needs x alone, or x as one of its alternatives (not x among several it needs ALL of: lines meet there)
    local all, any = qids(qo.preAll), qids(qo.preAny)
    local needs = (#all == 1 and all[1] == x and #any == 0)
    for _, p in ipairs(any) do if p == x and #all == 0 then needs = true end end
    if not needs then return nil end
    nx = o[1]
  end
  if nx == x or not Q(nx, side) then return nil end
  return nx
end
local function nextRaw(x, side)
  local k = side or "-"
  local m = nextMemo[k]
  if not m then m = {}; nextMemo[k] = m end
  local v = m[x]
  if v == nil then v = nextRawOf(x, side) or false; m[x] = v end
  return v or nil
end
local EMPTY = {}
-- the same-named quests whose `next` names t beside s, with the same step before as s: race or class variants of
-- one step the data links by `next` only (1794 The Tome of Valor, dwarf, beside 1793, human, both `next` 1649; 7670
-- Lord Grayson Shadowbreaker beside 7638, which 7637 lists alone). Second review of M1-056: they lost their chain.
-- -> ids (s not among them; EMPTY, shared, when none)
local function nextTwins(s, t, side, vside)
  local qs = t and Q(s, side)
  local ins = qs and nextIn(side, t)
  if not ins or type(qs.name) ~= "string" then return EMPTY end
  local out
  local ps = prevOf(s, side, vside)
  for _, p in ipairs(ins) do
    if p ~= s then
      local qp = Q(p, side)
      if qp and qp.name == qs.name and not one(qp.breadcrumbFor) and not leadOf(p, t, side)
        and prevOf(p, side, vside) == ps then
        out = out or {}
        out[#out + 1] = p
      end
    end
  end
  return out or EMPTY
end
local function nextOf(x, side, vside)
  local nx = nextRaw(x, side)
  if not nx or prevOf(nx, side, vside) ~= x then return nil end
  return nx
end
Chains.nextOf = nextOf

-- A dungeon or raid not known to be in WoW Forever, for a chain's title (M1-056 acceptance 4). With the Compendium
-- part installed (KoboldDB.hidden) its list decides, through Model.placeHidden (NS.WikiData.hidden). Without the part
-- Model.placeHidden hides nothing, so the quest data's own marks decide: a dungeon or raid with quests filed under it
-- (q.home) of which 9 in 10 or more are marked not in the game (DB.notInGame, kobold-db's rule from the game server's
-- answers). ASSUMPTION (PLAN.md section 7, not the owner's word): 9 in 10 marked means the place is closed. It needs
-- Chains.CLOSED_MIN quests or more (one marked quest must never close a raid: Onyxia's Lair has one quest), and a
-- place the owner ruled open (Chains.OPEN_PLACES, 2026-12-12, seen in game) is never closed, by the data or the part.
-- On the data of 2026-12-13: Naxxramas 91 of 91, Ahn'Qiraj 79 of 79, Zul'Gurub 85 of 86 (Confront Yeh'kinya is in
-- the game), Molten Core 7 of 7; Blackwing Lair 2 of 2 and Ruins of Ahn'Qiraj 1 of 1 are too few to judge (a name
-- holding "Ahn'Qiraj" is still caught by Ahn'Qiraj); Onyxia's Lair 0 of 1 and every dungeon (at most 1 marked) stay.
Chains.CLOSED_SHARE = 0.9
Chains.CLOSED_MIN = 5
Chains.OPEN_PLACES = { ["Onyxia's Lair"] = true, ["Hyjal Summit"] = true, ["The Barrow Deeps"] = true }
local function partHere()
  local K = KoboldDB
  return type(K) == "table" and type(K.hidden) == "function"
end
local function closedByData()
  if closedCache then return closedCache end
  local DB, M = NS.DB, NS.Model
  local out, n, marked = {}, {}, {}
  if DB and type(DB.questIds) == "function" and type(M) == "table" and type(M.notInGame) == "function" then
    -- read on the side the walks read (the other side's records are decoded only when asked: 130 ms and 30 MB)
    local s1 = homeSide or "A"
    local s2 = s1 == "A" and "H" or "A"
    for _, id in ipairs(DB.questIds()) do
      local q = Q(id, s1) or Q(id, s2)
      local h = q and q.home
      if type(h) == "string" then
        n[h] = (n[h] or 0) + 1
        if M.notInGame(id) then marked[h] = (marked[h] or 0) + 1 end
      end
    end
    for h, c in pairs(n) do
      local z = type(DB.zone) == "function" and DB.zone(h) or nil
      if type(z) == "table" and (z.kind == "dungeon" or z.kind == "raid") and c >= Chains.CLOSED_MIN
        and not Chains.OPEN_PLACES[z.name] and (marked[h] or 0) >= c * Chains.CLOSED_SHARE then
        out[h] = true
      end
    end
  end
  closedCache = out
  return out
end
function Chains.placeClosed(key, z)
  if type(key) ~= "string" then return false end
  local DB = NS.DB
  local zz = type(z) == "table" and z or (DB and type(DB.zone) == "function" and DB.zone(key)) or nil
  if type(zz) == "table" and Chains.OPEN_PLACES[zz.name] then return false end
  if partHere() then
    local M = NS.Model
    if type(M) ~= "table" or type(M.placeHidden) ~= "function" then return false end
    local ok, hid = pcall(M.placeHidden, key, z)
    return ok and hid == true
  end
  return closedByData()[key] == true
end

-- the name of a dungeon or raid not known to be in Forever (Chains.placeClosed) that `name` holds, or nil
local function hiddenPlaceOf(name)
  local DB = NS.DB
  if type(name) ~= "string" or not DB or type(DB.zones) ~= "function" then return nil end
  local low = name:lower()
  local okZ, keys = pcall(DB.zones)
  if not okZ or type(keys) ~= "table" then return nil end
  for _, k in ipairs(keys) do
    local z = type(DB.zone) == "function" and DB.zone(k) or nil
    if type(z) == "table" and (z.kind == "dungeon" or z.kind == "raid") and type(z.name) == "string" and #z.name >= 4
      and low:find(z.name:lower(), 1, true) and Chains.placeClosed(k, z) then
      return z.name
    end
  end
  return nil
end
-- kept per name (every zone is looked at for one name; Chains.reset drops it, as it does when the part comes or goes)
local function hiddenPlaceIn(name)
  if type(name) ~= "string" then return nil end
  local v = placeMemo[name]
  if v == nil then v = hiddenPlaceOf(name) or false; placeMemo[name] = v end
  return v or nil
end
Chains.hiddenPlaceIn = hiddenPlaceIn

-- Chains.title(name, steps, n, side, env [, hidden]) -> name, place | nil
--   THE title rule, wherever a chain is named (M1-056 acceptance 4): a line on the quest pages and the Compendium
--   (Chains.line), its "N of M" (Chains.pos: labels, badge, Chain column, /candle chain, the pane line), a group
--   (Chains.of: the Chain filter's words, the chains list, /candle copy, Chains.text). A name naming a dungeon or raid
--   not known in Forever (hiddenPlaceIn) gives way to the name of the first quest in the game (steps in order, each a
--   quest id or { id, any = {ids} }; hidden(id) -> true for a quest not in the game; a step of same-named alternatives
--   is named once, plain), and when that names such a place too, to "Chain of N quests". place: the place the name
--   named (nil: the name stands).
function Chains.title(name, steps, n, side, env, hidden)
  local place = hiddenPlaceIn(name)
  if not place then return name, nil end
  local nm
  for _, st in ipairs(type(steps) == "table" and steps or EMPTY) do
    local alts = type(st) == "table" and (st.any or { st.id }) or { st }
    for _, a in ipairs(alts) do
      if not nm and not (hidden and hidden(a)) then
        nm = tname(a, env or side)
        local qa = Q(a, side)
        if #alts > 1 and qa and type(qa.name) == "string" then
          local same = true
          for _, b in ipairs(alts) do
            local qb = Q(b, side)
            if not qb or qb.name ~= qa.name then same = false end
          end
          if same then nm = qa.name end
        end
      end
    end
    if nm then break end
  end
  if not nm or hiddenPlaceIn(nm) then nm = "Chain of " .. tostring(n) .. " quests" end
  return nm, place
end

-- Chains.line(id, env | side) -> line | nil (nil: no quest, or a line of one quest with no lead-in)
--   line = { key = "l<first>:<last>", steps = { { id, any = {ids} | nil } }, ids = {every step's quests},
--     index = the open quest's step (nil when the open quest is a lead-in), count = #steps,
--     leads = {ids} the lead-ins of the first step (and of the open quest), lead = id when the open quest is one,
--     opens = {ids} what the open quest opens off the line (another chain), needs = {ids} what it needs off the line,
--     name, named, estimate, nameKey, kind, renamed = the hidden place a hand-given name named,
--     seq = the line's quest ids, others = how many steps are the other faction's only (step.other) }
--   Rules (owner-approved prototype, M1-056, and its review): back from the quest along prevOf, forward along nextOf
--   (symmetric: every page of a line gives each step the same number); a step whose next quest needs one of several
--   (preAny, two or more, this step among them) is that "one of" set; a lead-in is never a step; a quest that is a
--   lead-in with nothing before it shows the line of the quest it leads to; a quest the other faction's only is a
--   step marked `other`. Not given when every quest of it is hidden as not in the game (Model.notInGameHidden).
--   Named when a quest of the line is a named chain's anchor (DataChains); a name naming a dungeon or raid not known
--   in Forever (Chains.placeClosed) gives way to the first quest in the game's name, else "Chain of N quests".
--   Chains.shown is the line as a page shows it; Chains.pos its "N of M".
--   A step's race or class variants the data links by `next` only (nextTwins) are that step's "one of" set too.
-- The walk (the data alone decides it; what Chains.line and Chains.pos share), in three parts:
--   lineStart: where a quest's walk starts (itself, or the line it leads into / the set it is one of)
--   lineWalk: back from the start along prevOf, then forward along nextOf -> seq
--   lineShape: seq -> the steps ("one of" sets, the other faction's steps), every quest, the key
-- A line's shape is kept per its last quest (shapeMemo): the walk is symmetric, so every quest at or after the start
-- of a seq walks back to the same steps from its end (second review of M1-056: Chains.pos over every quest cost
-- 0.6 s and 17 MB; now a quest costs a walk of memo lookups and no table). A walk that loops, or a shape that does
-- not hold the quest's start where its walk says, is worked out on its own, kept nowhere.
local function lineStart(id, q0, side, vs)
  -- a lead-in with nothing before it: the line of what it leads to
  local start, leadHere = id, nil
  local bf = one(q0.breadcrumbFor)
  if bf and Q(bf, side) and not prevOf(id, side, vs) then start, leadHere = bf, id end
  -- a quest with nothing before it that is one of a "one of" set whose own step before is another alternative: the
  -- line runs through that set (this quest one of it), as it does from the set's own page
  if not prevOf(start, side, vs) then
    local t = nextRaw(start, side)
    local tb = t and prevOf(t, side, vs)
    if tb and tb ~= start then
      local twin = false
      for _, p in ipairs(nextTwins(tb, t, side, vs)) do if p == start then twin = true end end
      if twin or (altOf(start, t, side) and altOf(tb, t, side)) then start = t end
    end
  end
  return start, leadHere
end

local function lineWalk(start, side, vs)
  local seen, back = { [start] = true }, {}
  local x = start
  while true do
    local p = prevOf(x, side, vs)
    if not p or seen[p] then break end
    seen[p] = true
    table.insert(back, 1, p)
    x = p
  end
  local seq = {}
  for _, b in ipairs(back) do seq[#seq + 1] = b end
  seq[#seq + 1] = start
  x = start
  while true do
    local nx = nextOf(x, side, vs)
    if not nx or seen[nx] then break end
    seen[nx] = true
    seq[#seq + 1] = nx
    x = nx
  end
  return seq
end

local function lineShape(seq, side, vs)
  local function viewable(x, _) return viewableOn(x, vs) end
  -- steps: a quest the next step needs as one of several is that set (the alternatives this side may take); a
  -- quest the other faction's only, with no alternative for this side, stays a step, `other` (shown greyed and
  -- numbered, as Candle shows the other side's quests elsewhere: review of M1-056, 13 lines skipped them)
  local steps, all, inLine, others = {}, {}, {}, 0
  for i, s in ipairs(seq) do
    local step
    local nq = seq[i + 1] and Q(seq[i + 1], side)
    local alts = {}
    local hasMe = false
    for _, p in ipairs(qids(nq and nq.preAny)) do
      if p == s then hasMe = true end
      if viewable(p, side) and not leadOf(p, seq[i + 1], side) then alts[#alts + 1] = p end
    end
    -- the step's same-named variants that name the next step by `next` (nextTwins): one set with it
    local tw = nq and nextTwins(s, seq[i + 1], side, vs) or EMPTY
    if #tw > 0 then
      if not hasMe then
        hasMe, alts = true, {}
        if viewable(s, side) then alts[1] = s end
      end
      local inA = {}
      for _, a in ipairs(alts) do inA[a] = true end
      for _, p in ipairs(tw) do
        if not inA[p] and viewable(p, side) then inA[p] = true; alts[#alts + 1] = p end
      end
    end
    if hasMe and #alts >= 2 then
      table.sort(alts, function(a, b) if a == s then return true elseif b == s then return false end return a < b end)
      step = { id = alts[1], any = alts }
    elseif hasMe and #alts == 1 and not viewable(s, side) then
      step = { id = alts[1] }                    -- the one alternative this side may take stands for it
    else
      step = { id = s }
      if not viewable(s, side) then step.other = true; others = others + 1 end
    end
    steps[#steps + 1] = step
    for _, a in ipairs(step.any or { step.id }) do if not inLine[a] then inLine[a] = true; all[#all + 1] = a end end
  end
  if #steps == 0 then return nil end
  -- at[quest] = its step (the last step naming it), seqAt[quest] = its place in seq
  local at, seqAt = {}, {}
  for i, s in ipairs(steps) do
    if s.any then for _, a in ipairs(s.any) do at[a] = i end else at[s.id] = i end
  end
  for i, s in ipairs(seq) do seqAt[s] = i end
  -- one key a line, whichever page asks (review of M1-056: a first step of alternatives keyed the line by the open
  -- quest, so 5627's line had 6 keys): the lowest id of the first step, then the last step's
  local low = steps[1].id
  for _, a in ipairs(steps[1].any or EMPTY) do if a < low then low = a end end
  return { seq = seq, steps = steps, all = all, inLine = inLine, others = others, at = at, seqAt = seqAt,
    key = "l" .. low .. ":" .. steps[#steps].id }
end

Chains.WALK_MAX = 200                -- a forward walk longer than this is taken for a loop (worked out on its own)
Chains.shapeStats = { kept = 0, own = 0 }
-- -> shape, index (the quest's step | nil), leadHere, q0, vs | nil
local function lineCore(id, side)
  local q0 = id and Q(id, side)
  if not q0 then return nil end
  -- drawn for the side asked (the env's), so every page of one line walks it the same way (review of M1-056); a
  -- page with no side asked takes the quest's own
  local vs = side or q0.side
  if side then homeSide = side end
  local start, leadHere = lineStart(id, q0, side, vs)
  -- forward to the line's last quest (memo lookups only)
  local x, n = start, 0
  while true do
    local nx = nextOf(x, side, vs)
    if not nx then break end
    n = n + 1
    if nx == start or n > Chains.WALK_MAX then x = nil break end
    x = nx
  end
  local shape
  if x then
    local mk = (side or "-") .. (vs or "-")
    local memo = shapeMemo[mk]
    if not memo then memo = {}; shapeMemo[mk] = memo end
    shape = memo[x]
    if shape == nil then
      local seq = lineWalk(x, side, vs)
      shape = (seq[#seq] == x and lineShape(seq, side, vs)) or false
      memo[x] = shape
    end
    -- the shape holds this walk: the start n quests before the end, and the same steps back from the start
    local at = shape and shape.seqAt[start]
    if at and at == #shape.seq - n then
      local y = start
      for j = at - 1, 1, -1 do
        local p = prevOf(y, side, vs)
        if p ~= shape.seq[j] then shape = nil break end
        y = p
      end
      if shape then
        local p = prevOf(y, side, vs)
        if p and p ~= start and not (shape.seqAt[p] and shape.seqAt[p] < at) then shape = nil end
      end
    else
      shape = nil
    end
  end
  if shape then
    Chains.shapeStats.kept = Chains.shapeStats.kept + 1
  else
    Chains.shapeStats.own = Chains.shapeStats.own + 1
    shape = lineShape(lineWalk(start, side, vs), side, vs)
    if not shape then return nil end
  end
  return shape, shape.at[id], leadHere, q0, vs
end
Chains.lineCore = lineCore

-- the quests of a line marked not in the game (Model.notInGame), with whether each is hidden for env
-- (Model.notInGameHidden: the game shows it when it is in the log or handed in) -> marked ids | nil, hidden set,
-- every quest hidden
local function lineHidden(all, env)
  local M = NS.Model
  if type(M) ~= "table" or type(M.notInGameHidden) ~= "function" then return nil, EMPTY, false end
  local marked, nig, any = nil, nil, false
  for _, a in ipairs(all) do
    local okM, m = pcall(M.notInGame, a)
    if okM and m then
      marked = marked or {}
      marked[#marked + 1] = a
      local ok, h = pcall(M.notInGameHidden, a, env)
      if ok and h then nig = nig or {}; nig[a] = true else any = true end
    else
      any = true
    end
  end
  return marked, nig or EMPTY, not any
end

function Chains.line(id, envOrSide)
  local env = type(envOrSide) == "table" and envOrSide or nil
  local side = env and env.side or envOrSide
  if type(side) ~= "string" then side = nil end
  id = tonumber(id)
  local c, index, leadHere, q0, vs = lineCore(id, side)
  if not c then return nil end
  local seq, steps, all, inLine, others = c.seq, c.steps, c.all, c.inLine, c.others
  local function viewable(x, _) return viewableOn(x, vs) end
  -- lead-ins: of the first step, and of the open quest
  local leads, lseen = {}, {}
  local function addLeads(x)
    local qx = Q(x, side)
    for _, b in ipairs(qids(qx and qx.breadcrumbs)) do
      if not lseen[b] and not inLine[b] and viewable(b, side) then lseen[b] = true; leads[#leads + 1] = b end
    end
  end
  addLeads(steps[1].id)
  if index then addLeads(id) end
  if leadHere and not lseen[leadHere] then lseen[leadHere] = true; leads[#leads + 1] = leadHere end
  table.sort(leads)
  if #steps < 2 and #leads == 0 then return nil end
  -- what the open quest opens and needs off the line (other chains: links, not steps)
  local opens, needsOff = {}, {}
  if index then
    local oseen = {}
    local outs = Chains.after(id, side)
    local nx = one(q0.next)
    if nx then outs[#outs + 1] = nx end
    for _, y in ipairs(outs) do
      if not inLine[y] and not oseen[y] and viewable(y, side) then oseen[y] = true; opens[#opens + 1] = y end
    end
    local nseen = {}
    local ins = qids(q0.preAll)
    for _, p in ipairs(qids(q0.preAny)) do ins[#ins + 1] = p end
    for _, p in ipairs(ins) do
      if not inLine[p] and not lseen[p] and not nseen[p] and viewable(p, side) and not leadOf(p, id, side) then
        nseen[p] = true; needsOff[#needsOff + 1] = p
      end
    end
    table.sort(opens); table.sort(needsOff)
  end
  local line = { key = c.key, steps = steps, ids = all, index = index, count = #steps,
    leads = leads, lead = leadHere, opens = opens, needs = needsOff, seq = seq, others = others }
  -- every quest of the line not in the game (Model.notInGameHidden, the one rule every list asks): no line
  local _, nig, allHidden = lineHidden(all, env)
  if allHidden then return nil end
  -- the name: a named chain anchored in this line, through the one title rule (Chains.title: 9122 "Naxxramas
  -- attunement" is "Chain of 4 quests", M1-056 acceptance 4)
  local given, entry = handName(all, side)
  if given then
    local nm, place = Chains.title(given, steps, #steps, side, env, function(a) return nig[a] end)
    if place then
      line.name, line.named, line.renamed = nm, true, place
    else
      line.name, line.named = given, true
      line.estimate = entry and entry.estimate or false
      line.nameKey, line.kind = entry and entry.key or nil, entry and entry.kind or nil
    end
  else
    line.named = false
  end
  return line
end

-- Chains.shown(id, env) -> the line as a quest page shows it, or nil (no line, or fewer than two steps shown)
--   { line, steps = { { id, ids = {quests}, here, other } }, here = the open quest's step | nil, count = #steps,
--     leads = {ids}, hidden = { [id] = true }, nHidden, key, name, named, estimate, renamed }
--   Alternatives of a "one of" step for another race or class are left out when one for this character is there
--   (Model.distinct's hidden; the open quest itself always stays); a step of one quest always stays, greyed by its
--   state when it is for someone else. THE one count: Candle's quest page (Box.chainBlocks), the
--   Compendium's (WikiQuest WQ.chain, through Box) and every "N of M" elsewhere (Chains.pos) read it.
function Chains.shown(id, env)
  env = type(env) == "table" and env or {}
  id = tonumber(id)
  local line = id and Chains.line(id, env)
  if type(line) ~= "table" then return nil end
  local M = NS.Model
  local ids = {}
  for _, s in ipairs(line.steps) do for _, x in ipairs(s.any or { s.id }) do ids[#ids + 1] = x end end
  local hidden = {}
  if type(M) == "table" and type(M.distinct) == "function" then
    local okD, _, info = pcall(M.distinct, ids, env)
    if okD and type(info) == "table" and type(info.hidden) == "table" then hidden = info.hidden end
  end
  -- only a "one of" set loses alternatives (the step stays, so every page counts the same steps): a step that is one
  -- quest is never left out, whoever it is for (The Platinum Discs 2279, for other races, is step 2 on every page of
  -- its line; it was left out on all but its own, so 2963 was step 3 there and step 2 on its own page)
  local steps, nHidden, here = {}, 0, nil
  for _, s in ipairs(line.steps) do
    local alts, cut = {}, 0
    for _, x in ipairs(s.any or { s.id }) do
      if s.any and hidden[x] and x ~= id then cut = cut + 1 else alts[#alts + 1] = x end
    end
    if #alts == 0 then alts, cut = s.any, 0 end
    nHidden = nHidden + cut
    local st = { id = alts[1], ids = alts, other = s.other }
    for _, x in ipairs(alts) do if x == id then st.here = true end end
    steps[#steps + 1] = st
    if st.here then here = #steps end
  end
  if #steps < 2 then return nil end
  local leads = {}
  for _, x in ipairs(list(line.leads)) do if not (hidden[x] and x ~= id) then leads[#leads + 1] = x end end
  return { line = line, steps = steps, here = here, count = #steps, leads = leads, hidden = hidden, nHidden = nHidden,
    key = line.key, name = line.name, named = line.named == true, estimate = line.estimate, renamed = line.renamed }
end

-- Chains.pos(id, env) -> { index, count, key, name, named, estimate } | nil: the open quest's step on its line as
-- the quest page shows it (Chains.shown), for every "N of M" outside the page: the Labels line, the quest detail's
-- chain row, the list's chain badge (View.chain), the All quests Chain column (Query), /candle chain, the pane line.
-- nil for a quest on no line of two steps or more, and for a lead-in (it is no step). name: the line's (named), else
-- its last quest's, tagged; one naming a place not known in Forever is "Chain of N quests".
-- Per-row callers ask it for thousands of quests: the answer is kept per quest id, at most Chains.POS_MAX quests a
-- bucket and Chains.POS_BUCKETS buckets (then dropped whole), and dropped with the data (Chains.reset). A bucket is
-- keyed by what a line's shape depends on besides the data: the side, race and class (the "one of" variants shown)
-- and the "show not in the game" switch; NOT the quest log, the done set or the level (second review of M1-056: the
-- env version in the key refilled the cache on every quest-log change, 0.6 s and 17 MB). The one way the log
-- reaches a line, a quest marked not in the game that the game shows (in the log or handed in: Model.notInGameHidden),
-- is checked per answer: an answer keeps its line's marked quests and whether each was hidden, and is worked out
-- again only when one of those changed. Worked out without Model.distinct (a page's hidden variants never change a
-- step's number or the count; only a last step of alternatives asks Chains.shown for its name).
Chains.POS_MAX, Chains.POS_BUCKETS = 8000, 4
local function posKey(env)
  local R = NS.Rules
  local ri = R and type(R.raceIndex) == "function" and select(2, pcall(R.raceIndex, env)) or nil
  local ci = R and type(R.classIndex) == "function" and select(2, pcall(R.classIndex, env)) or nil
  return tostring(env.side) .. "|" .. tostring(ri) .. "|" .. tostring(ci) .. "|" .. tostring(env.showNotInGame == true)
end
Chains.posKey = posKey
-- an unnamed line's name, worked out when first read: its last step as the page shows it (a "one of" step loses
-- other races' variants there: Chains.shown), tagged, through the title rule
local POS_MT = { __index = function(t, k)
  if k ~= "name" then return nil end
  local c, env = rawget(t, "nameShape"), rawget(t, "nameEnv")
  if not c then return nil end
  local n = #c.steps
  local last = c.steps[n]
  local lid = last.id
  if last.any then
    local okS, s = pcall(Chains.shown, rawget(t, "nameOf"), env)
    if okS and type(s) == "table" then lid = s.steps[s.count].id end
  end
  local nm = Chains.title(tname(lid, env), nil, n, env and env.side, env)
  rawset(t, "name", nm)
  return nm
end }
-- -> { index, count, key, name, sortName, named, estimate, deps } | { none = true, deps } | false (no line, whatever
-- the log)
local function posWork(id, env)
  local side = type(env.side) == "string" and env.side or nil
  local c, index = lineCore(id, side)
  if not c or #c.steps < 2 or not index then return false end
  local marked, nig, allHidden = lineHidden(c.all, env)
  local deps
  if marked and env.showNotInGame ~= true then
    local sig = {}
    for i, a in ipairs(marked) do sig[i] = nig[a] == true end
    deps = { ids = marked, sig = sig }
  end
  if allHidden then return deps and { none = true, deps = deps } or false end
  local n = #c.steps
  local given, entry = handName(c.all, side)
  if given then
    local nm, place = Chains.title(given, c.steps, n, side, env, function(a) return nig[a] end)
    return { index = index, count = n, key = c.key, name = nm, sortName = nm, named = true,
      estimate = (not place) and entry and entry.estimate or false, deps = deps }
  end
  -- unnamed: titled by its last quest, tagged (Rules.tagged costs ~18 us: worked out when first read, POS_MT);
  -- sortName, the plain name, is what the Chain column sorts by (a field read, no tag)
  local lq = Q(c.steps[n].id, side)
  return setmetatable({ index = index, count = n, key = c.key, named = false, estimate = false, deps = deps,
    sortName = (lq and lq.name) or "", nameOf = id, nameEnv = env, nameShape = c }, POS_MT)
end
Chains.posStats = { asked = 0, worked = 0 }
function Chains.pos(id, env)
  id = tonumber(id)
  if not id then return nil end
  env = type(env) == "table" and env or {}
  Chains.posStats.asked = Chains.posStats.asked + 1
  local k = posKey(env)
  local c = posCache[k]
  if not c then
    if posBuckets >= Chains.POS_BUCKETS then posCache, posBuckets = {}, 0 end
    c = { n = 0, map = {} }
    posCache[k] = c
    posBuckets = posBuckets + 1
  end
  local v = c.map[id]
  if v and v.deps then
    -- a marked quest of its line came into the log, or was handed in, or left: work it out again
    local M = NS.Model
    for i, a in ipairs(v.deps.ids) do
      local okH, h = pcall(M.notInGameHidden, a, env)
      if (okH and h == true) ~= v.deps.sig[i] then v = nil break end
    end
  end
  if v == nil then
    Chains.posStats.worked = Chains.posStats.worked + 1
    local ok, w = pcall(posWork, id, env)
    v = ok and w or false
    if c.n >= Chains.POS_MAX then c.map, c.n = {}, 0 end
    if c.map[id] == nil then c.n = c.n + 1 end
    c.map[id] = v
  end
  if not v or v.none then return nil end
  return v
end

-- Chains.goal(id, env) -> { id, name, steps, next, done, total, warnings, reachable, why }
--   steps = before(id) plus the goal itself as the last step.
--   warnings: { kind = "exclusive" | "breadcrumb" | "never" | "lost" | "loop", text, quest }
function Chains.goal(id, env)
  env = env or {}
  local side = sideOf(env)
  local steps = Chains.before(id, env)
  local goalQ = Q(id, side)
  local name = tname(id, env)
  steps[#steps + 1] = { id = id, name = name, state = stateOf(id, env), goal = true }

  local out = { id = id, name = name, steps = steps, warnings = {}, reachable = true }
  local done, total = 0, 0
  local onPath = {}
  for _, s in ipairs(steps) do onPath[s.id] = true end
  for _, s in ipairs(steps) do
    total = total + 1
    if s.state == "done" then done = done + 1
    elseif not out.next then out.next = s end
  end
  out.done, out.total = done, total

  local function warn(kind, text, quest)
    out.warnings[#out.warnings + 1] = { kind = kind, text = text, quest = quest, level = kind == "loop" and "info" or "warn" }
  end
  local R = NS.Rules
  for _, s in ipairs(steps) do
    if s.state ~= "done" then
      local alts = s.any or { s }
      local anyOk = false
      for _, a in ipairs(alts) do
        if a.state ~= "never" and a.state ~= "lost" and a.state ~= "missing" then anyOk = true end
      end
      if not anyOk then
        local st = alts[1].state
        local why
        local q = Q(alts[1].id, side)
        if q and R then
          local _, reasons = R.state(q, env)
          local f = reasons.fails and reasons.fails[1]
          why = f and f.text
        end
        local text = (st == "never" and "Cannot be taken: " or (st == "missing" and "Not in the data: " or "Locked out: "))
          .. alts[1].name .. (why and (" (" .. why .. ")") or "")
        warn(st == "never" and "never" or "lost", text, alts[1].id)
        out.reachable = false
        out.why = out.why or text
      end
      local q = Q(s.id, side)
      if q then
        for _, ex in ipairs(list(q.exclusive)) do
          warn("exclusive", "Taking " .. s.name .. " locks out " .. tname(ex, env), ex)
        end
        for _, b in ipairs(list(q.breadcrumbs)) do
          if stateOf(b, env) ~= "done" and not onPath[b] then
            warn("breadcrumb", "Do " .. tname(b, env) .. " before " .. s.name .. " or lose it", b)
          end
        end
      end
    end
  end
  if goalQ == nil then out.reachable = false; out.why = "Not in the data" end
  for _, l in ipairs(steps.loops or {}) do
    warn("loop", "The data loops back at " .. tname(l, env), l)
  end
  return out
end

-- ================================================================================================================
-- M6: chains as a list, a chain's checklist, warnings, copy text (PLAN.md 4.5, M6, 5b "Goals").
-- ================================================================================================================

local STATE_RANK = { ready = 1, active = 2, open = 3, soon = 4, unknown = 5, locked = 6, lost = 7, never = 8, missing = 9 }
Chains.STATE_RANK = STATE_RANK

local function qname(id, side)
  if type(side) == "table" then return tname(id, side) end
  return tname(id, side)
end

local function versionNow()
  if type(NS.envVersion) == "function" then
    local ok, v = pcall(NS.envVersion)
    if ok and v ~= nil then return v end
  end
  return 0
end

-- In the data and not locked to the other faction? (`viewable`, defined above Chains.line)

local function zoneLabel(key, env)
  if not key then return "No zone recorded" end
  if NS.Model and type(NS.Model.zoneName) == "function" then
    local ok, n = pcall(NS.Model.zoneName, key, env)
    if ok and type(n) == "string" then return n end
  end
  local DB = NS.DB
  local z = DB and type(DB.zone) == "function" and DB.zone(key)
  return (z and z.name) or tostring(key)
end
Chains.zoneLabel = zoneLabel

-- Chains.rootOf(key, side) -> the group's root id: key = a quest id, "c<root>", a DataChains key or "n:<key>"
function Chains.rootOf(key, side)
  local ix = build(side)
  if type(key) == "number" then return ix.comp[key] end
  if type(key) ~= "string" then return nil end
  local n = key:match("^c(%-?%d+)$")
  if n then
    n = tonumber(n)
    return ix.members[n] and n or nil
  end
  local e = namedFor(side).byKey[key:match("^n:(.+)$") or key]
  if e then return ix.comp[e.anchors[1]] end
  local num = tonumber(key)
  if num then return ix.comp[num] end
  return nil
end

-- The zone a group is listed under: the home most of its quests (this side may take) share; on a tie the deepest
-- quest's home, else the lowest key. Baked by chain_names.py with the same rule; worked out here otherwise.
function Chains.zoneOf(root, side)
  local ix = build(side)
  if ix.zone[root] ~= nil then return ix.zone[root] or nil end
  local members = ix.members[root] or {}
  local count, deepest, deep = {}, nil, 0
  for _, m in ipairs(members) do
    local q = Q(m, side)
    if q and q.home and (not q.side or not side or q.side == side) then count[q.home] = (count[q.home] or 0) + 1 end
    local d = Chains.depth(m, side)
    if d > deep or (d == deep and m < deepest) then deep, deepest = d, m end
  end
  if next(count) == nil then
    for _, m in ipairs(members) do
      local q = Q(m, side)
      if q and q.home then count[q.home] = (count[q.home] or 0) + 1 end
    end
  end
  local top, best = 0, {}
  for h, n in pairs(count) do
    if n > top then top, best = n, { h } elseif n == top then best[#best + 1] = h end
  end
  table.sort(best)
  local dq = deepest and Q(deepest, side)
  local zone = best[1]
  for _, h in ipairs(best) do if dq and dq.home == h then zone = h end end
  ix.zone[root] = zone or false
  return zone
end

-- Every quest a step names (an "any of" step names its alternatives)
local function stepIds(s)
  if s.any then
    local t = {}
    for _, a in ipairs(s.any) do t[#t + 1] = a.id end
    return t
  end
  return { s.id }
end
Chains.stepIds = stepIds

-- Chains.steps(key, env) -> steps or nil
--   steps[i] = { id, name, state, depth, opens = {ids}, any = { {id, name, state, depth}, ... } | nil }
--     ordered: depth (1 = needs nothing), then id. Quests locked to the other faction and ids not in the data are
--     left out. Alternatives of a "one of" requirement are ONE step when nothing else in the chain needs any of
--     them on its own (else each is a step). opens = what finishing the step opens (q.opens and q.next).
--   steps.key ("c<root>"), .root, .name, .estimate, .named, .nameKey, .kind, .zone, .n (= #steps), .done,
--   .next (the first step not done that can be taken, else the first not done), .state ("done" or next's state),
--   .started (a step is done), .blocked (every step left is never / lost)
function Chains.steps(key, env)
  env = env or {}
  local side = sideOf(env)
  local ix = build(side)
  local root = Chains.rootOf(key, side)
  if not root then return nil end
  local members = ix.members[root]
  if not members then return nil end
  local view, inView = {}, {}
  for _, m in ipairs(members) do
    if viewable(m, side) then view[#view + 1] = m; inView[m] = true end
  end
  table.sort(view, function(a, b)
    local da, db = Chains.depth(a, side), Chains.depth(b, side)
    if da ~= db then return da < db end
    return a < b
  end)
  -- "one of" sets that can be shown as one step
  local required, sets, setsOf = {}, {}, {}
  for _, m in ipairs(view) do
    local q = Q(m, side)
    for _, p in ipairs(qids(q.preAll)) do required[p] = true end
    local par = one(q.parent)
    if par then required[par] = true end
    local alts = {}
    for _, p in ipairs(qids(q.preAny)) do if inView[p] then alts[#alts + 1] = p end end
    if #alts >= 2 then
      table.sort(alts)
      local sk = table.concat(alts, ",")
      sets[sk] = sets[sk] or alts
      for _, a in ipairs(alts) do setsOf[a] = setsOf[a] or {}; setsOf[a][sk] = true end
    end
  end
  local collapse = {}
  for sk, alts in pairs(sets) do
    local ok = true
    for _, a in ipairs(alts) do
      if required[a] then ok = false end
      local n = 0
      for _ in pairs(setsOf[a]) do n = n + 1 end
      if n > 1 then ok = false end
    end
    if ok then for _, a in ipairs(alts) do collapse[a] = sk end end
  end
  local steps, placedSet = {}, {}
  for _, m in ipairs(view) do
    local sk = collapse[m]
    if sk then
      if not placedSet[sk] then
        placedSet[sk] = true
        local alts = {}
        for _, a in ipairs(sets[sk]) do
          alts[#alts + 1] = { id = a, name = qname(a, side), state = stateOf(a, env), depth = Chains.depth(a, side) }
        end
        table.sort(alts, function(a, b)
          local ad, bd = a.state == "done", b.state == "done"
          if ad ~= bd then return ad end
          local ra, rb = STATE_RANK[a.state] or 9, STATE_RANK[b.state] or 9
          if ra ~= rb then return ra < rb end
          if a.depth ~= b.depth then return a.depth < b.depth end
          return a.id < b.id
        end)
        local low = alts[1].depth
        for _, a in ipairs(alts) do if a.depth < low then low = a.depth end end
        steps[#steps + 1] = { any = alts, id = alts[1].id, name = alts[1].name, state = alts[1].state, depth = low }
      end
    else
      steps[#steps + 1] = { id = m, name = qname(m, side), state = stateOf(m, env), depth = Chains.depth(m, side) }
    end
  end
  -- the forward view
  for _, s in ipairs(steps) do
    local own, seen, opens = {}, {}, {}
    for _, x in ipairs(stepIds(s)) do own[x] = true end
    for _, x in ipairs(stepIds(s)) do
      local q = Q(x, side)
      local outs = Chains.after(x, side)
      local nx = q and one(q.next)
      if nx then outs[#outs + 1] = nx end
      for _, y in ipairs(outs) do
        if not own[y] and not seen[y] and viewable(y, side) then seen[y] = true; opens[#opens + 1] = y end
      end
    end
    table.sort(opens)
    s.opens = opens
  end
  -- summary
  local done, nextStep, firstLeft, firstLive = 0, nil, nil, nil
  for _, s in ipairs(steps) do
    if s.state == "done" then
      done = done + 1
    else
      firstLeft = firstLeft or s
      local r = STATE_RANK[s.state] or 9
      if r <= 3 and not nextStep then nextStep = s end
      if r <= 6 and not firstLive then firstLive = s end
    end
  end
  nextStep = nextStep or firstLive or firstLeft
  local c = Chains.of(members[1], side)
  steps.key, steps.root = "c" .. root, root
  steps.name = c and c.name or qname(root, side)
  steps.named, steps.estimate = c and c.named or false, c and c.estimate or false
  steps.nameKey, steps.kind = c and c.nameKey or nil, c and c.kind or nil
  steps.zone = Chains.zoneOf(root, side)
  steps.n, steps.done = #steps, done
  steps.next = nextStep
  steps.state = (#steps > 0 and done == #steps) and "done" or (nextStep and nextStep.state or "unknown")
  steps.started = done > 0
  steps.blocked = firstLeft ~= nil and firstLive == nil
  return steps
end

-- One list entry from a chain's steps (no step tables: the list stays small)
local function entryOf(st)
  local nx = st.next
  return {
    key = st.key, root = st.root, name = st.name, estimate = st.estimate, named = st.named, nameKey = st.nameKey,
    kind = st.kind, zone = st.zone, n = st.n, done = st.done, state = st.state, started = st.started,
    blocked = st.blocked,
    next = nx and { id = nx.id, name = nx.name, state = nx.state, any = nx.any and #nx.any or nil } or nil,
  }
end

-- The roots Chains.list goes through, in order: the named chains (in DataChains order), then every other group
-- of 3 or more quests.
local function rootsFor(side)
  local ix = build(side)
  local roots, seen = {}, {}
  for _, e in ipairs(namedFor(side).list) do
    local r = ix.comp[e.anchors[1]]
    if r and not seen[r] then seen[r] = true; roots[#roots + 1] = r end
  end
  local rest = {}
  for r, members in pairs(ix.members) do
    if not seen[r] and #members >= 3 then rest[#rest + 1] = r end
  end
  table.sort(rest)
  for _, r in ipairs(rest) do roots[#roots + 1] = r end
  return roots
end

local function listState(env)
  local side = sideOf(env) or "-"
  local c = listCache[side]
  local ver = versionNow()
  if not c or c.env ~= env or c.ver ~= ver then
    c = { env = env, ver = ver, roots = rootsFor(sideOf(env)), entries = {}, i = 1 }
    listCache[side] = c
  end
  return c
end

local function judgeRoot(c, root)
  if c.entries[root] ~= nil then return end
  local ok, st = pcall(Chains.steps, "c" .. root, c.env)
  if ok and st then
    local e = entryOf(st)
    -- listed: a named chain, or a group with at least 3 quests this side may take
    c.entries[root] = (e.named or e.n >= 3) and e or false
  else
    c.entries[root] = false
  end
end

-- Chains.listSlice(env, start, budget) -> next start index, or nil when every group is judged.
--   Judges groups start .. start + budget - 1 (start defaults to where the last slice stopped, budget to 25). The
--   result is kept per side until NS.envVersion() moves (or another env table is passed), so slices may be spread
--   over frames.
function Chains.listSlice(env, start, budget)
  env = env or {}
  local c = listState(env)
  local i = tonumber(start) or c.i
  local stop = i + (tonumber(budget) or 25) - 1
  while i <= #c.roots and i <= stop do
    judgeRoot(c, c.roots[i])
    i = i + 1
  end
  if i > c.i then c.i = i end
  while c.i <= #c.roots and c.entries[c.roots[c.i]] ~= nil do c.i = c.i + 1 end
  if c.i > #c.roots then return nil end
  return c.i
end

-- Chains.listProgress(env) -> judged, total
function Chains.listProgress(env)
  local c = listState(env or {})
  return math.min(c.i - 1, #c.roots), #c.roots
end

-- Chains.list(zoneKey | nil, env [, opts]) -> entries, pending
--   entries[i] = { key, root, name, estimate, named, nameKey, kind, zone, zoneName, n, done,
--                  next = { id, name, state, any }, state, started, blocked }
--   Named chains first (DataChains order), then every chain of 3 or more quests this side may take, by zone name
--   then chain name. With a zone key: only chains listed under that zone (judged at once: a zone has few). Without
--   one: what is judged so far, and pending = true while slices remain (opts.sync = true judges everything now).
function Chains.list(zoneKey, env, opts)
  env, opts = env or {}, opts or {}
  local side = sideOf(env)
  local c = listState(env)
  if opts.sync then
    while Chains.listSlice(env, nil, 200) do end
  end
  if zoneKey then
    for _, r in ipairs(c.roots) do
      if c.entries[r] == nil and Chains.zoneOf(r, side) == zoneKey then judgeRoot(c, r) end
    end
  end
  local order = {}
  for i, r in ipairs(c.roots) do order[r] = i end
  local named, rest = {}, {}
  for _, r in ipairs(c.roots) do
    local e = c.entries[r]
    if e and (not zoneKey or e.zone == zoneKey) then
      e.zoneName = e.zoneName or zoneLabel(e.zone, env)
      if e.named then named[#named + 1] = e else rest[#rest + 1] = e end
    end
  end
  table.sort(rest, function(a, b)
    if a.zoneName ~= b.zoneName then return a.zoneName < b.zoneName end
    if a.name ~= b.name then return a.name < b.name end
    return a.root < b.root
  end)
  local out = {}
  for _, e in ipairs(named) do out[#out + 1] = e end
  for _, e in ipairs(rest) do out[#out + 1] = e end
  local pending = (not zoneKey) and c.i <= #c.roots or false
  return out, pending
end

-- Chains.zones(env) -> { { key, name, n } } the zones chains are listed under, by name (n = groups there, before
-- the "3 or more quests you may take" filter). Cheap with the baked groups: nothing is judged.
function Chains.zones(env)
  env = env or {}
  local side = sideOf(env)
  local seen, out = {}, {}
  for _, r in ipairs(rootsFor(side)) do
    local k = Chains.zoneOf(r, side)
    if k then
      if not seen[k] then
        seen[k] = { key = k, name = zoneLabel(k, env), n = 0 }
        out[#out + 1] = seen[k]
      end
      seen[k].n = seen[k].n + 1
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Chains.named(side) -> { { key, name, kind, estimate, series, anchors, root } } for the side (DataChains order)
function Chains.named(side)
  if type(side) == "table" then side = side.side end
  local ix = build(side)
  local out = {}
  for _, e in ipairs(namedFor(side).list) do
    local name = e.name
    if hiddenPlaceIn(name) then                     -- the one title rule, as the group is titled (Chains.of)
      local g = Chains.of(e.anchors[1], side)
      name = g and g.name or Chains.title(name, nil, #e.anchors, side, side)
    end
    out[#out + 1] = { key = e.key, name = name, kind = e.kind, estimate = e.estimate, series = e.series,
      anchors = e.anchors, root = ix.comp[e.anchors[1]] }
  end
  return out
end

-- Chains.find(text, side) -> a key Chains.steps takes ("n:<key>" for a named chain, "c<root>"), or nil
--   A named chain by its key or name (exact first, then a part of the name).
function Chains.find(text, side)
  if type(text) ~= "string" then return nil end
  local t = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
  if t == "" then return nil end
  local named = namedFor(side).list
  -- a hand-given name naming a place not known in Forever is never matched by that name (the chain is titled
  -- otherwise everywhere: Chains.title); its key still finds it
  local function byName(e) return not hiddenPlaceIn(e.name) end
  for _, e in ipairs(named) do
    if e.key:lower() == t or (byName(e) and e.name:lower() == t) or ("n:" .. e.key:lower()) == t then return "n:" .. e.key end
  end
  for _, e in ipairs(named) do
    if byName(e) and e.name:lower():find(t, 1, true) then return "n:" .. e.key end
  end
  if t:match("^c%-?%d+$") and Chains.rootOf(t, side) then return t end
  return nil
end

-- Chains.warnings(id, env) -> { { kind, text, level = "warn" | "info", quest } } for one quest not done yet:
--   "Taking this locks out X"            an exclusive quest X that is not done and not in the log
--   "Do X first or lose it"              a breadcrumb X of this quest, not done and not already lost
--   "Leads to X: lost once you take X"   (info) this quest is itself a breadcrumb for X
-- The same rules as Chains.goal's warnings, said from the quest's own point of view.
function Chains.warnings(id, env)
  env = env or {}
  local side = sideOf(env)
  local out = {}
  local q = Q(id, side)
  if not q then return out end
  local st = stateOf(id, env)
  if st == "done" then return out end
  for _, ex in ipairs(qids(q.exclusive)) do
    local es = stateOf(ex, env)
    if es ~= "done" and es ~= "active" and es ~= "ready" and es ~= "missing" then
      out[#out + 1] = { kind = "exclusive", level = "warn", quest = ex, text = "Taking this locks out " .. qname(ex, side) }
    end
  end
  for _, b in ipairs(qids(q.breadcrumbs)) do
    local bs = stateOf(b, env)
    if bs ~= "done" and bs ~= "lost" and bs ~= "never" and bs ~= "missing" then
      out[#out + 1] = { kind = "breadcrumb", level = "warn", quest = b, text = "Do " .. qname(b, side) .. " first or lose it" }
    end
  end
  local t = one(q.breadcrumbFor)
  if t and st ~= "lost" and st ~= "never" then
    local ts = stateOf(t, env)
    if ts ~= "done" and ts ~= "missing" then
      out[#out + 1] = { kind = "leadsTo", level = "info", quest = t,
        text = "Leads to " .. qname(t, side) .. ": lost once you take " .. qname(t, side) }
    end
  end
  return out
end

-- Chains.paneLines(id, env) -> { { text, level, quest, chain, kind } } for the quest pane: the warnings, then
-- "Part of <chain> (n of m)" (the quest's step on its line and the line's steps, Chains.pos: the quest page's own
-- numbers; "~" after a hand-given name that is original-game knowledge).
function Chains.paneLines(id, env)
  env = env or {}
  local out = {}
  for _, w in ipairs(Chains.warnings(id, env)) do
    out[#out + 1] = { text = w.text, level = w.level, quest = w.quest, kind = w.kind }
  end
  local c = Chains.pos(id, env)
  if c then
    out[#out + 1] = { text = "Part of " .. c.name .. " (" .. c.index .. " of " .. c.count .. ")",
      level = "info", chain = c.key, kind = "chain", estimate = c.estimate }
  end
  return out
end

local function stateWord(s)
  local R = NS.Rules
  if s == "missing" then return "not in the data" end
  return (R and R.STATE_TEXT and R.STATE_TEXT[s]) or tostring(s)
end
Chains.stateWord = stateWord

local function stepText(s)
  if s.any then
    local names = {}
    for _, a in ipairs(s.any) do names[#names + 1] = a.name end
    return "One of: " .. table.concat(names, " or ")
  end
  return s.name
end
Chains.stepText = stepText

-- Chains.text(key, env) -> lines (plain text, no colour codes) for copying: the chain of `key` (a chain key, a
-- DataChains key or a quest id); a quest in no chain gives its own steps (what it needs, then itself).
function Chains.text(key, env)
  env = env or {}
  local side = sideOf(env)
  local lines = {}
  local st = Chains.steps(key, env)
  local warnIds = {}
  if st then
    lines[#lines + 1] = st.name
    local head = zoneLabel(st.zone, env) .. " - " .. st.done .. " / " .. st.n .. " done"
    if st.state == "done" then head = head .. " - finished"
    elseif st.next then head = head .. " - next: " .. stepText(st.next) end
    lines[#lines + 1] = head
    for i, s in ipairs(st) do
      lines[#lines + 1] = string.format("%d. [%s] %s (%s)", i, s.state == "done" and "x" or " ", stepText(s), stateWord(s.state))
      if #s.opens > 0 then
        local names = {}
        for _, o in ipairs(s.opens) do names[#names + 1] = qname(o, side) end
        lines[#lines + 1] = "     opens: " .. table.concat(names, ", ")
      end
      if s.state ~= "done" then for _, x in ipairs(stepIds(s)) do warnIds[#warnIds + 1] = x end end
    end
  else
    local id = tonumber(key)
    local q = id and Q(id, side)
    if not q then return { "Not a chain or quest in the data: " .. tostring(key) } end
    local g = Chains.goal(id, env)
    lines[#lines + 1] = g.name .. ": not part of a chain"
    lines[#lines + 1] = g.done .. " / " .. g.total .. " done"
    for i, s in ipairs(g.steps) do
      lines[#lines + 1] = string.format("%d. [%s] %s (%s)", i, s.state == "done" and "x" or " ", stepText(s), stateWord(s.state))
      if s.state ~= "done" then for _, x in ipairs(stepIds(s)) do warnIds[#warnIds + 1] = x end end
    end
  end
  local seen = {}
  for _, x in ipairs(warnIds) do
    for _, w in ipairs(Chains.warnings(x, env)) do
      local t = qname(x, side) .. ": " .. w.text
      if not seen[t] then seen[t] = true; lines[#lines + 1] = "! " .. t end
    end
  end
  return lines
end
