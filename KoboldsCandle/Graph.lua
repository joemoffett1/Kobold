-- Kobold's Candle: the web view's graph (PLAN.md M7, 5c "Web"). Logic layer: plain Lua 5.1, no game call.
--
--   Graph.around(id, env [, depth])   one quest's neighbourhood, `depth` steps each way (default 2)
--   Graph.chain(id | chainKey, env)   the whole chain group of a quest, or of a key Chains.rootOf takes
--                                     ("c<root>", "n:<named key>", a named key)
--   Graph.expand(graph, [id,] env)    one level more from that node (no id: from every node with more beyond)
--   Graph.layout(graph [, opts])      -> { nodes, edges, junctions, capped, width, height, layers, crossings, ... }
--
-- A graph = { kind = "around" | "chain", root, key, name, estimate, side, cap, depth, level, n,
--             nodes = { [id] = node }, order = { ids in the order they were added },
--             edges = { { from, to, kind } }, any = { { to, from = { ids } } }, exclusive = { { ids } },
--             cut = { [id] = true } (left out by the cap), capped = n | nil, left = { missing = n, side = n } }
-- node = { id, name, state, colour, hard, level, dist, expanded, more (quests beyond it not shown), frontier,
--          exclusive (index into graph.exclusive), lockouts = { ids the data names as exclusive } }
--
-- Edges come from the quest records (PLAN 4.5): preAll -> "all", preAny -> "any" (one junction per quest's
-- "any of" group when two or more of its alternatives are shown), parent -> "parent", next -> "next",
-- breadcrumbFor -> "breadcrumb". Every edge points from the quest done first to the one it leads to. Neighbours
-- are found through the same fields and their reverse (`opens`, `children`, `breadcrumbs`, and who names a
-- quest as `next`, from its chain group), and through `exclusive`: a rival is shown beside its quest and its
-- exclusive group is marked on the nodes, never drawn as edges. Graph.chain adds the rivals of its quests too
-- (a rival is often outside the chain group, which is built without `exclusive`).
-- Quests locked to the other faction and ids not in the data are left out (counted in graph.left).
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Graph = {}
NS.Graph = Graph

local floor, max, min = math.floor, math.max, math.min

Graph.CAP = 150      -- nodes at most (PLAN M7)
Graph.DEPTH = 2      -- Graph.around's default
-- Layout sizes (pixels at zoom 1; the page scales them). gapX = between layers, gapY = between nodes of a layer,
-- dummyH = the height a long edge takes where it passes a layer, sweeps = barycentre passes each way.
Graph.SIZE = { nodeW = 150, nodeH = 22, gapX = 48, gapY = 10, dummyH = 4, pad = 12, sweeps = 6 }
Graph.KINDS = { "all", "any", "parent", "next", "breadcrumb" }
local RANK = { all = 1, any = 2, parent = 3, next = 4, breadcrumb = 5 }

-- ---------------------------------------------------------------- small helpers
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
local function one(v) if type(v) == "number" and v ~= 0 then return math.abs(v) end return nil end
local function round(v) return floor(v + 0.5) end

local function Q(id, side)
  local DB = NS.DB
  if type(DB) ~= "table" or type(DB.quest) ~= "function" then return nil end
  local ok, q = pcall(DB.quest, id, side)
  return ok and type(q) == "table" and q or nil
end

local function viewable(q, side) return q ~= nil and (not q.side or not side or q.side == side) end

local function judge(q, env)
  local R = NS.Rules
  if type(R) ~= "table" or type(R.state) ~= "function" then return nil, "white", false end
  local ok, st = pcall(R.state, q, env)
  if not ok then return nil, "white", false end
  local colour, hard = "white", false
  if type(R.colour) == "function" then
    local okC, c, h = pcall(R.colour, q, env, st)
    if okC and type(c) == "string" then colour, hard = c, h == true end
  end
  return st, colour, hard
end

local function questName(id, side, q)
  local R = NS.Rules
  if type(R) == "table" and type(R.questName) == "function" then
    local ok, n = pcall(R.questName, id, side)
    if ok and type(n) == "string" then return n end
  end
  return (q and q.name) or ("Quest " .. tostring(id))
end

-- ---------------------------------------------------------------- the chain index (Chains.lua), behind checks
local function chainIndex(side)
  local C = NS.Chains
  if type(C) ~= "table" or type(C.index) ~= "function" then return nil end
  local ok, ix = pcall(C.index, side)
  return ok and type(ix) == "table" and ix or nil
end

-- The members of id's chain group (nil when it is in none)
local function groupOf(id, side)
  local ix = chainIndex(side)
  if not ix or type(ix.comp) ~= "table" then return nil, nil end
  local root = ix.comp[id]
  local members = root and type(ix.members) == "table" and ix.members[root] or nil
  return members, root
end

-- Who names `id` as their `next`: worked out once per chain group and kept on the graph
local function revNext(g, id)
  local members, root = groupOf(id, g.side)
  if not members then return {} end
  g.rev = g.rev or {}
  local map = g.rev[root]
  if not map then
    map = {}
    for _, m in ipairs(members) do
      local q = Q(m, g.side)
      local nx = q and one(q.next)
      if nx then map[nx] = map[nx] or {}; table.insert(map[nx], m) end
    end
    g.rev[root] = map
  end
  return map[id] or {}
end

-- Every quest linked to id by an edge kind, either direction, sorted, without id itself
local function neighbours(g, id)
  local q = Q(id, g.side)
  local out, seen = {}, { [id] = true }
  local function add(x) if type(x) == "number" and x ~= 0 and not seen[x] then seen[x] = true; out[#out + 1] = x end end
  if q then
    for _, p in ipairs(qids(q.preAll)) do add(p) end
    for _, p in ipairs(qids(q.preAny)) do add(p) end
    add(one(q.parent))
    for _, p in ipairs(qids(q.breadcrumbs)) do add(p) end
    for _, x in ipairs(qids(q.opens)) do add(x) end
    for _, x in ipairs(qids(q.children)) do add(x) end
    add(one(q.next))
    add(one(q.breadcrumbFor))
    for _, x in ipairs(revNext(g, id)) do add(x) end
    for _, x in ipairs(qids(q.exclusive)) do add(x) end   -- a rival is shown (marked, not linked)
  end
  table.sort(out)
  return out
end
Graph.neighbours = function(id, side) return neighbours({ side = side }, id) end

-- ---------------------------------------------------------------- building a graph
local function newGraph(kind, env)
  return { kind = kind, side = env and env.side or nil, cap = Graph.CAP, nodes = {}, order = {}, n = 0, cut = {},
    edges = {}, any = {}, exclusive = {}, left = { missing = 0, side = 0 }, seenLeft = {}, level = 0, depth = 0 }
end

-- -> "added" | "cut" | "out"
local function admit(g, id, env, dist)
  if g.nodes[id] then return "in" end
  local q = Q(id, g.side)
  if not q or not viewable(q, g.side) then
    if not g.seenLeft[id] then
      g.seenLeft[id] = true
      if not q then g.left.missing = g.left.missing + 1 else g.left.side = g.left.side + 1 end
    end
    return "out"
  end
  if g.n >= g.cap then g.cut[id] = true; return "cut" end
  g.cut[id] = nil
  local st, colour, hard = judge(q, env or {})
  g.n = g.n + 1
  g.order[#g.order + 1] = id
  g.nodes[id] = { id = id, name = questName(id, g.side, q), state = st, colour = colour, hard = hard,
    level = q.level, minLevel = q.minLevel, dist = dist or 0, expanded = false, more = 0, frontier = false,
    exclusive = false, lockouts = qids(q.exclusive), rank = g.n }
  return "added"
end

-- Try every neighbour of each id; -> the ids added (sorted), for the next level
local function grow(g, ids, env, dist)
  local nextIds = {}
  for _, id in ipairs(ids) do
    local node = g.nodes[id]
    if node then
      node.expanded = true
      for _, nb in ipairs(neighbours(g, id)) do
        if admit(g, nb, env, dist) == "added" then nextIds[#nextIds + 1] = nb end
      end
    end
  end
  return nextIds
end

local function addEdge(g, seen, from, to, kind)
  if from == to or not g.nodes[from] or not g.nodes[to] then return end
  local k = from .. ">" .. to
  local old = seen[k]
  if old then
    if RANK[kind] < RANK[old.kind] then old.kind = kind end   -- the stronger relation is the one drawn
    return
  end
  local e = { from = from, to = to, kind = kind }
  seen[k] = e
  g.edges[#g.edges + 1] = e
end

-- The edges, "any of" groups, exclusive groups and frontier counts of what is in the graph now
local function finish(g)
  g.edges, g.any, g.exclusive = {}, {}, {}
  local seen = {}
  local ids = {}
  for _, id in ipairs(g.order) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local q = Q(id, g.side)
    if q then
      for _, p in ipairs(qids(q.preAll)) do addEdge(g, seen, p, id, "all") end
      local alts = {}
      for _, p in ipairs(qids(q.preAny)) do
        if g.nodes[p] and p ~= id then alts[#alts + 1] = p end
      end
      table.sort(alts)
      for _, p in ipairs(alts) do addEdge(g, seen, p, id, "any") end
      if #alts >= 2 then g.any[#g.any + 1] = { to = id, from = alts } end
      local par = one(q.parent)
      if par then addEdge(g, seen, par, id, "parent") end
      for _, c in ipairs(qids(q.children)) do addEdge(g, seen, id, c, "parent") end
    end
  end
  for _, id in ipairs(ids) do
    local q = Q(id, g.side)
    if q then
      local nx = one(q.next)
      if nx then addEdge(g, seen, id, nx, "next") end
      local bf = one(q.breadcrumbFor)
      if bf then addEdge(g, seen, id, bf, "breadcrumb") end
      for _, b in ipairs(qids(q.breadcrumbs)) do addEdge(g, seen, b, id, "breadcrumb") end
    end
  end
  -- an "any of" group keeps its junction only while its edges are still "any" (not overridden by preAll)
  local keep = {}
  for _, a in ipairs(g.any) do
    local live = {}
    for _, p in ipairs(a.from) do
      local e = seen[p .. ">" .. a.to]
      if e and e.kind == "any" then live[#live + 1] = p end
    end
    if #live >= 2 then keep[#keep + 1] = { to = a.to, from = live } end
  end
  g.any = keep
  -- exclusive groups among the nodes shown (union of every pair the data names)
  local parentOf = {}
  local function find(x)
    while parentOf[x] and parentOf[x] ~= x do x = parentOf[x] end
    return x
  end
  for _, id in ipairs(ids) do
    for _, x in ipairs(g.nodes[id].lockouts) do
      if g.nodes[x] and x ~= id then
        parentOf[id] = parentOf[id] or id
        parentOf[x] = parentOf[x] or x
        local a, b = find(id), find(x)
        if a ~= b then if a < b then parentOf[b] = a else parentOf[a] = b end end
      end
    end
  end
  local byRoot, roots = {}, {}
  for _, id in ipairs(ids) do
    g.nodes[id].exclusive = false
    if parentOf[id] then
      local r = find(id)
      if not byRoot[r] then byRoot[r] = {}; roots[#roots + 1] = r end
      table.insert(byRoot[r], id)
    end
  end
  table.sort(roots)
  for i, r in ipairs(roots) do
    g.exclusive[i] = byRoot[r]
    for _, id in ipairs(byRoot[r]) do g.nodes[id].exclusive = i end
  end
  -- what lies beyond each node: neighbours in the data, on this side, not shown
  local capped = 0
  for id in pairs(g.cut) do if not g.nodes[id] then capped = capped + 1 end end
  g.capped = capped > 0 and capped or nil
  for _, id in ipairs(ids) do
    local node, more = g.nodes[id], 0
    for _, nb in ipairs(neighbours(g, id)) do
      if not g.nodes[nb] and viewable(Q(nb, g.side), g.side) then more = more + 1 end
    end
    node.more, node.frontier = more, more > 0
  end
  g.seenLeft = g.seenLeft or {}
  return g
end
Graph.finish = finish

function Graph.around(id, env, depth)
  env = type(env) == "table" and env or {}
  id = tonumber(id)
  depth = tonumber(depth) or Graph.DEPTH
  if depth < 0 then depth = 0 end
  local g = newGraph("around", env)
  g.root, g.depth, g.level = id, depth, depth
  if not id or admit(g, id, env, 0) ~= "added" then
    g.empty = true
    return finish(g)
  end
  local front = { id }
  for d = 1, depth do
    if #front == 0 then break end
    front = grow(g, front, env, d)
  end
  finish(g)
  local c = NS.Chains
  if type(c) == "table" and type(c.of) == "function" then
    local ok, ch = pcall(c.of, id, g.side)
    if ok and type(ch) == "table" then g.key, g.chainName, g.estimate = ch.key, ch.name, ch.estimate == true end
  end
  g.name = g.nodes[id].name
  return g
end

function Graph.chain(key, env)
  env = type(env) == "table" and env or {}
  local g = newGraph("chain", env)
  local C = NS.Chains
  local root
  if type(C) == "table" and type(C.rootOf) == "function" then
    local ok, r = pcall(C.rootOf, tonumber(key) or key, g.side)
    if ok then root = r end
  end
  local ix = chainIndex(g.side)
  local members = root and ix and type(ix.members) == "table" and ix.members[root] or nil
  if not members then
    -- a quest in no chain: the chain view of it is the quest alone (with what lies beyond, if anything)
    local id = tonumber(key)
    if id and admit(g, id, env, 0) == "added" then
      g.root = id
      g.name = g.nodes[id].name
      return finish(g)
    end
    g.empty = true
    return finish(g)
  end
  g.key = "c" .. root
  local inGroup = {}
  for _, m in ipairs(members) do inGroup[m] = true end
  -- where the walk starts (what the cap keeps nearest): the quest asked for, else the chain's next step
  local focus = tonumber(key)
  if not focus or not inGroup[focus] then
    focus = nil
    if type(C.steps) == "function" then
      local ok, st = pcall(C.steps, g.key, env)
      if ok and type(st) == "table" and type(st.next) == "table" then focus = st.next.id end
    end
  end
  local starts = {}
  if focus then starts[1] = focus end
  for _, m in ipairs(members) do starts[#starts + 1] = m end
  -- breadth first from the focus, inside the group; quests left unreached (linked only through the other
  -- faction's quests) start walks of their own, in id order
  for _, s in ipairs(starts) do
    if not g.nodes[s] and admit(g, s, env, 0) == "added" then
      if not g.root then g.root = s end
      local front, d = { s }, 0
      while #front > 0 do
        d = d + 1
        local nextIds = {}
        for _, id in ipairs(front) do
          g.nodes[id].expanded = true
          for _, nb in ipairs(neighbours(g, id)) do
            if inGroup[nb] and admit(g, nb, env, d) == "added" then nextIds[#nextIds + 1] = nb end
          end
        end
        front = nextIds
      end
    end
  end
  -- the rivals of the chain's quests (outside the group when nothing else links them)
  local rivals = {}
  for _, id in ipairs(g.order) do
    for _, x in ipairs(g.nodes[id].lockouts) do
      if not g.nodes[x] then rivals[#rivals + 1] = { x, g.nodes[id].dist + 1 } end
    end
  end
  for _, r in ipairs(rivals) do
    if admit(g, r[1], env, r[2]) == "added" then g.nodes[r[1]].expanded = true end
  end
  g.level = 0
  finish(g)
  if type(C.of) == "function" and g.root then
    local ok, ch = pcall(C.of, g.root, g.side)
    if ok and type(ch) == "table" then g.name, g.estimate, g.chainName = ch.name, ch.estimate == true, ch.name end
  end
  g.name = g.name or (g.root and g.nodes[g.root] and g.nodes[g.root].name) or "Chain"
  return g
end

-- Graph.expand(graph, id, env) or Graph.expand(graph, env): one level more
function Graph.expand(g, id, env)
  if type(g) ~= "table" then return g end
  if type(id) == "table" and env == nil then id, env = nil, id end
  env = type(env) == "table" and env or {}
  id = tonumber(id)
  local from = {}
  if id then
    if g.nodes[id] then from[1] = id end
  else
    for _, x in ipairs(g.order) do
      local node = g.nodes[x]
      if node.frontier == true or node.expanded ~= true then from[#from + 1] = x end
    end
    table.sort(from)
  end
  local dist = 0
  for _, x in ipairs(from) do dist = max(dist, (g.nodes[x].dist or 0) + 1) end
  grow(g, from, env, dist)
  if not id then g.level = (g.level or 0) + 1 end
  return finish(g)
end

-- The states and colours again (the character moved on: a quest done, one taken); nothing else changes
function Graph.restate(g, env)
  if type(g) ~= "table" or type(g.nodes) ~= "table" then return g end
  env = type(env) == "table" and env or {}
  if env.side ~= g.side then return g end            -- another faction's view: build it again instead
  for _, id in ipairs(g.order) do
    local q = Q(id, g.side)
    if q then
      local node = g.nodes[id]
      node.state, node.colour, node.hard = judge(q, env)
    end
  end
  return g
end

-- ---------------------------------------------------------------- layout
-- Isotonic regression (pool adjacent violators): the nondecreasing z nearest the targets t
local function isotonic(t)
  local blocks = {}
  for _, v in ipairs(t) do
    blocks[#blocks + 1] = { s = v, n = 1 }
    while #blocks > 1 and blocks[#blocks - 1].s / blocks[#blocks - 1].n > blocks[#blocks].s / blocks[#blocks].n do
      local b = table.remove(blocks)
      local a = blocks[#blocks]
      a.s, a.n = a.s + b.s, a.n + b.n
    end
  end
  local z = {}
  for _, b in ipairs(blocks) do
    local m = b.s / b.n
    for _ = 1, b.n do z[#z + 1] = m end
  end
  return z
end

-- Crossings between the links of two adjacent layers: links = { {pa, pb} } (positions above, below)
local function crossingsOf(links)
  local n = 0
  for i = 1, #links do
    local a = links[i]
    for j = i + 1, #links do
      local b = links[j]
      if (a[1] - b[1]) * (a[2] - b[2]) < 0 then n = n + 1 end
    end
  end
  return n
end

function Graph.layout(g, opts)
  opts = type(opts) == "table" and opts or {}
  local S = {}
  for k, v in pairs(Graph.SIZE) do S[k] = (type(opts[k]) == "number") and opts[k] or v end
  local out = { nodes = {}, edges = {}, junctions = {}, byId = {}, capped = g and g.capped or nil, width = S.pad * 2,
    height = S.pad * 2, layers = 0, crossings = 0, dummies = 0, size = S }
  if type(g) ~= "table" or type(g.order) ~= "table" or #g.order == 0 then return out end

  local ids = {}
  for _, id in ipairs(g.order) do ids[#ids + 1] = id end
  table.sort(ids, function(a, b) return g.nodes[a].rank < g.nodes[b].rank end)
  local rankOf = {}
  for i, id in ipairs(ids) do rankOf[id] = i end

  -- 1. layers: longest path from the quests with nothing before them (back edges of a loop are ignored)
  local preds, succs = {}, {}
  for _, id in ipairs(ids) do preds[id], succs[id] = {}, {} end
  for _, e in ipairs(g.edges) do
    table.insert(preds[e.to], e.from)
    table.insert(succs[e.from], e.to)
  end
  for _, id in ipairs(ids) do
    table.sort(preds[id], function(a, b) return rankOf[a] < rankOf[b] end)
    table.sort(succs[id], function(a, b) return rankOf[a] < rankOf[b] end)
  end
  local L, onStack = {}, {}
  local function layerOf(v)
    if L[v] then return L[v] end
    onStack[v] = true
    local best = -1
    for _, p in ipairs(preds[v]) do
      if not onStack[p] then
        local lp = layerOf(p)
        if lp > best then best = lp end
      end
    end
    onStack[v] = nil
    L[v] = best + 1
    return L[v]
  end
  for _, id in ipairs(ids) do layerOf(id) end
  -- a quest with nothing before it sits just before the first quest it leads to (a breadcrumb beside its target)
  for _, id in ipairs(ids) do
    local forward = false
    for _, p in ipairs(preds[id]) do if L[p] < L[id] then forward = true end end
    if not forward and #succs[id] > 0 then
      local low
      for _, s in ipairs(succs[id]) do
        if L[s] > L[id] and (not low or L[s] < low) then low = L[s] end
      end
      if low and low - 1 > L[id] then L[id] = low - 1 end
    end
  end
  -- a quest linked to nothing shown but a rival of one that is: in its rival's layer
  for _, id in ipairs(ids) do
    local x = g.nodes[id].exclusive
    if x and #preds[id] == 0 and #succs[id] == 0 then
      local low
      for _, m in ipairs(g.exclusive[x] or {}) do
        if m ~= id and (#preds[m] > 0 or #succs[m] > 0) and (not low or L[m] < low) then low = L[m] end
      end
      if low then L[id] = low end
    end
  end
  local maxL = 0
  for _, id in ipairs(ids) do if L[id] > maxL then maxL = L[id] end end

  -- 2. every edge as a path of elements, one per layer (dummies where it passes a layer)
  local anyOf = {}       -- [to] = the "any of" group drawn with a junction
  for _, a in ipairs(g.any) do anyOf[a.to] = a end
  local layerList = {}   -- [l] = { keys }
  for l = 0, maxL do layerList[l] = {} end
  local elem = {}        -- [key] = { key, layer, real, h, rank }
  for _, id in ipairs(ids) do
    elem[id] = { key = id, layer = L[id], real = true, h = S.nodeH, rank = rankOf[id] }
    table.insert(layerList[L[id]], id)
  end
  local paths = {}       -- [edge index] = { keys from the first to the last element } (in layer order)
  local up, down = {}, {}
  local function link(a, b)
    up[b] = up[b] or {}; table.insert(up[b], a)
    down[a] = down[a] or {}; table.insert(down[a], b)
  end
  local nd = 0
  for i, e in ipairs(g.edges) do
    local la, lb = L[e.from], L[e.to]
    local a, b, back = e.from, e.to, false
    if la > lb then a, b, la, lb, back = e.to, e.from, lb, la, true end
    local path = { a }
    if la < lb then
      for l = la + 1, lb - 1 do
        nd = nd + 1
        local key = "d" .. i .. ":" .. l
        elem[key] = { key = key, layer = l, real = false, h = S.dummyH, rank = #ids + nd, edge = i }
        table.insert(layerList[l], key)
        path[#path + 1] = key
      end
      path[#path + 1] = b
      for k = 2, #path do link(path[k - 1], path[k]) end
    else
      path[#path + 1] = b            -- both in one layer: no link between layers
    end
    paths[i] = { keys = path, back = back, flat = la == lb }
  end
  out.dummies = nd

  -- 3. order inside each layer: barycentre sweeps, keeping the order with the fewest crossings
  local pos = {}
  local function setPos(l) for i, k in ipairs(layerList[l]) do pos[k] = i end end
  for l = 0, maxL do
    table.sort(layerList[l], function(a, b) return elem[a].rank < elem[b].rank end)
    setPos(l)
  end
  local function sortBy(l, nb)
    local bary = {}
    for _, k in ipairs(layerList[l]) do
      local ns = nb[k]
      if ns and #ns > 0 then
        local s = 0
        for _, x in ipairs(ns) do s = s + pos[x] end
        bary[k] = s / #ns
      else
        bary[k] = pos[k]
      end
    end
    table.sort(layerList[l], function(a, b)
      if bary[a] ~= bary[b] then return bary[a] < bary[b] end
      if pos[a] ~= pos[b] then return pos[a] < pos[b] end
      return elem[a].rank < elem[b].rank
    end)
    setPos(l)
  end
  local function totalCrossings()
    local n = 0
    for l = 0, maxL - 1 do
      local links = {}
      for _, a in ipairs(layerList[l]) do
        for _, b in ipairs(down[a] or {}) do links[#links + 1] = { pos[a], pos[b] } end
      end
      n = n + crossingsOf(links)
    end
    return n
  end
  local function snapshot()
    local s = {}
    for l = 0, maxL do
      s[l] = {}
      for i, k in ipairs(layerList[l]) do s[l][i] = k end
    end
    return s
  end
  local best, bestN = snapshot(), totalCrossings()
  out.crossings0 = bestN
  for _ = 1, S.sweeps do
    if bestN == 0 then break end
    for l = 1, maxL do sortBy(l, up) end
    for l = maxL - 1, 0, -1 do sortBy(l, down) end
    local n = totalCrossings()
    if n < bestN then best, bestN = snapshot(), n end
  end
  for l = 0, maxL do
    layerList[l] = best[l]
    setPos(l)
  end
  out.crossings = bestN

  -- 4. coordinates: x by layer; y by layer order, each element as near the centre of its neighbours as the order
  -- and the gaps allow (least squares under the order: isotonic regression)
  local X, Y = {}, {}
  local function xOf(l) return S.pad + l * (S.nodeW + S.gapX) end
  local tallest = 0
  for l = 0, maxL do
    local y = 0
    for _, k in ipairs(layerList[l]) do
      Y[k] = y
      y = y + elem[k].h + S.gapY
    end
    tallest = max(tallest, y - S.gapY)
  end
  for l = 0, maxL do                                   -- each layer centred against the tallest to start
    local lst = layerList[l]
    if #lst > 0 then
      local last = lst[#lst]
      local hgt = Y[last] + elem[last].h
      local shift = (tallest - hgt) / 2
      for _, k in ipairs(lst) do Y[k] = Y[k] + shift end
    end
  end
  local function centre(k) return Y[k] + elem[k].h / 2 end
  local function place(l, nb)
    local lst = layerList[l]
    if #lst == 0 then return end
    local t, off, o = {}, {}, 0
    for i, k in ipairs(lst) do
      local ns, want = nb[k], centre(k)
      if ns and #ns > 0 then
        local s = 0
        for _, x in ipairs(ns) do s = s + centre(x) end
        want = s / #ns
      end
      off[i] = o
      t[i] = (want - elem[k].h / 2) - o
      o = o + elem[k].h + S.gapY
    end
    local z = isotonic(t)
    for i, k in ipairs(lst) do Y[k] = z[i] + off[i] end
  end
  for pass = 1, 4 do
    if pass % 2 == 1 then
      for l = 1, maxL do place(l, up) end
    else
      for l = maxL - 1, 0, -1 do place(l, down) end
    end
  end
  local top = math.huge
  for k in pairs(elem) do if Y[k] < top then top = Y[k] end end
  local bottom = 0
  for k, e in pairs(elem) do
    X[k] = xOf(e.layer)
    Y[k] = round(Y[k] - top + S.pad)
    bottom = max(bottom, Y[k] + e.h)
  end
  out.width = xOf(maxL) + S.nodeW + S.pad
  out.height = bottom + S.pad
  out.layers = maxL + 1

  -- 5. nodes
  for l = 0, maxL do
    local row = 0
    for _, k in ipairs(layerList[l]) do
      if elem[k].real then
        row = row + 1
        local n = g.nodes[k]
        local node = { id = k, layer = l + 1, row = row, x = X[k], y = Y[k], w = S.nodeW, h = S.nodeH, state = n.state,
          colour = n.colour, hard = n.hard, name = n.name, level = n.level, exclusive = n.exclusive or nil,
          frontier = n.frontier == true, more = n.more, root = k == g.root, cut = false }
        out.nodes[#out.nodes + 1] = node
        out.byId[k] = node
      end
    end
  end

  -- 6. edge points: orthogonal, out of a node's right side, into its left side. The edges into one quest come in
  -- at their own height and turn at their own place in the gap, top to bottom; an "any of" group is one of
  -- those entries, met at its junction.
  local entry = {}           -- [to] = { [groupKey] = { x, y } }
  for _, id in ipairs(ids) do
    local groups, gy, seenG = {}, {}, {}
    for i, e in ipairs(g.edges) do
      local p = paths[i]
      if e.to == id and not p.back and not p.flat then
        local gk = (anyOf[id] and e.kind == "any") and "any" or ("e" .. i)
        local before = p.keys[#p.keys - 1]
        if not seenG[gk] then seenG[gk] = true; groups[#groups + 1] = gk; gy[gk] = { s = 0, n = 0 } end
        gy[gk].s, gy[gk].n = gy[gk].s + centre(before), gy[gk].n + 1
      end
    end
    table.sort(groups, function(a, b)
      local ya, yb = gy[a].s / gy[a].n, gy[b].s / gy[b].n
      if ya ~= yb then return ya < yb end
      return a < b
    end)
    local k = #groups
    entry[id] = {}
    for i, gk in ipairs(groups) do
      entry[id][gk] = { x = round(X[id] - S.gapX * i / (k + 1)), y = round(Y[id] + S.nodeH * i / (k + 1)) }
    end
  end
  local function addPoint(pts, x, y)
    local n = #pts
    if n > 0 and pts[n][1] == x and pts[n][2] == y then return end
    if n > 1 then                                  -- drop a point in the middle of a straight run
      local a, b = pts[n - 1], pts[n]
      if (a[1] == b[1] and b[1] == x) or (a[2] == b[2] and b[2] == y) then pts[n] = { x, y }; return end
    end
    pts[n + 1] = { x, y }
  end
  local junctionOf = {}
  for i, e in ipairs(g.edges) do
    local p = paths[i]
    local keys = p.keys
    local pts = {}
    local a = keys[1]
    if p.flat then                                  -- same layer: out to the right, down or up, back in
      local b = keys[2]
      local gx = X[a] + S.nodeW + round(S.gapX / 3)
      addPoint(pts, X[a] + S.nodeW, round(centre(a)))
      addPoint(pts, gx, round(centre(a)))
      addPoint(pts, gx, round(centre(b)))
      addPoint(pts, X[b] + S.nodeW, round(centre(b)))
    else
      addPoint(pts, X[a] + S.nodeW, round(centre(a)))
      for k = 2, #keys do
        local prev, b = keys[k - 1], keys[k]
        local last = k == #keys
        local en = (last and not p.back) and entry[b] and entry[b][(anyOf[b] and e.kind == "any") and "any" or ("e" .. i)]
        local mx = en and en.x or round(X[b] - S.gapX / 2)
        local by = en and en.y or round(centre(b))
        addPoint(pts, mx, round(centre(prev)))
        addPoint(pts, mx, by)
        if last then
          if not (en and anyOf[b] and e.kind == "any") then addPoint(pts, X[b], by) end
        else
          addPoint(pts, X[b] + S.nodeW, by)        -- through the layer it passes
        end
      end
      if p.back then                                 -- drawn from the later quest back: reverse to keep from -> to
        local r = {}
        for k = #pts, 1, -1 do r[#r + 1] = pts[k] end
        pts = r
      end
    end
    local edge = { from = e.from, to = e.to, kind = e.kind, points = pts, back = p.back or nil, flat = p.flat or nil }
    if anyOf[e.to] and e.kind == "any" and not p.back and not p.flat then
      local j = junctionOf[e.to]
      if not j then
        local en = entry[e.to]["any"]
        j = { key = "j:" .. e.to, to = e.to, from = anyOf[e.to].from, x = en.x, y = en.y, edges = 0 }
        junctionOf[e.to] = j
        out.junctions[#out.junctions + 1] = j
        j.index = #out.junctions
      end
      j.edges = j.edges + 1
      edge.junction = j.index
    end
    out.edges[#out.edges + 1] = edge
  end
  for _, j in ipairs(out.junctions) do               -- the junction's one line into the quest
    out.edges[#out.edges + 1] = { from = j.key, to = j.to, kind = "any", junction = j.index,
      points = { { j.x, j.y }, { X[j.to], j.y } } }
  end
  return out
end

-- How many nodes of a layout overlap (should be 0); for the tests and the build report
function Graph.overlaps(lay)
  local n = 0
  local ns = lay and lay.nodes or {}
  for i = 1, #ns do
    local a = ns[i]
    for j = i + 1, #ns do
      local b = ns[j]
      if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then n = n + 1 end
    end
  end
  return n
end
