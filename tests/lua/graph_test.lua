-- M7: the web view's graph (Graph.lua). Fixed small graphs give fixed layers and no overlapping nodes; an
-- "any of" group is one junction; exclusive groups are marked on nodes, not drawn; the cap of 150 holds; the
-- same input gives the same layout; loops and missing quests do not break it; Expand adds a level. Then, on the
-- REAL shipped data, every chain of three or more quests of both factions is laid out (no error, no overlap,
-- every edge orthogonal) and the largest is reported.
--   luajit tests/lua/graph_test.lua KoboldsCandle
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")

local out = io.stdout
local function say(s) out:write(s, string.char(10)) end
local n, fails = 0, 0
local function ok(cond, name)
  n = n + 1
  if not cond then fails = fails + 1; say("FAIL: " .. tostring(name)) end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. " (got " .. tostring(a) .. ", wanted " .. tostring(b) .. ")") end

local FILES = { "Rules", "Xp", "Labels", "Chains", "Model", "Graph" }

-- extra quests for this file only
local ALLY = { [1] = true, [3] = true, [4] = true, [7] = true, [9] = true }
local EXTRA = {
  -- a diamond: 700 -> 701, 702 -> 703
  [700] = { name = "Dia Top" },
  [701] = { name = "Dia Left", preAll = { 700 } },
  [702] = { name = "Dia Right", preAll = { 700 } },
  [703] = { name = "Dia Bottom", preAll = { 701, 702 } },
  -- two strands that cross when taken in id order: 710 -> 713, 711 -> 712
  [710] = { name = "Cross A" },
  [711] = { name = "Cross B" },
  [712] = { name = "Cross B2", preAll = { 711 } },
  [713] = { name = "Cross A2", preAll = { 710 } },
  [714] = { name = "Cross End", preAll = { 712, 713 } },
  -- the other faction and a missing quest
  [720] = { name = "Mixed Start" },
  [721] = { name = "Mixed Ally", side = "A", races = ALLY, preAll = { 720 } },
  [722] = { name = "Mixed Gap", preAll = { 720, 99999 } },
  -- a long edge: 730 -> 731 -> 732 -> 733, and 730 -> 733 directly
  [730] = { name = "Long Root" },
  [731] = { name = "Long One", preAll = { 730 } },
  [732] = { name = "Long Two", preAll = { 731 } },
  [733] = { name = "Long End", preAll = { 732, 730 } },
}
-- a fan of 200 quests after one: the cap
EXTRA[800] = { name = "Fan Root" }
for i = 1, 200 do EXTRA[800 + i] = { name = "Fan " .. i, preAll = { 800 } } end

local function load()
  local NS = F.load(F.dir(), FILES)
  F.extend(NS.DB, EXTRA)
  NS.Chains.reset()
  return NS
end

local function orthogonal(lay)
  for _, e in ipairs(lay.edges) do
    for i = 2, #e.points do
      local a, b = e.points[i - 1], e.points[i]
      if a[1] ~= b[1] and a[2] ~= b[2] then return false, e end
    end
    if #e.points < 2 then return false, e end
  end
  return true
end

local function layersOf(lay)
  local t = {}
  for _, nd in ipairs(lay.nodes) do t[#t + 1] = nd.id .. ":" .. nd.layer end
  table.sort(t)
  return table.concat(t, ",")
end

local function serial(lay)
  local parts = {}
  for _, nd in ipairs(lay.nodes) do parts[#parts + 1] = table.concat({ nd.id, nd.layer, nd.row, nd.x, nd.y }, "/") end
  for _, e in ipairs(lay.edges) do
    local p = {}
    for _, pt in ipairs(e.points) do p[#p + 1] = pt[1] .. "." .. pt[2] end
    parts[#parts + 1] = tostring(e.from) .. ">" .. tostring(e.to) .. ":" .. e.kind .. ":" .. table.concat(p, ";")
  end
  return table.concat(parts, "|")
end

-- =============================================================================================== 1. fixed graphs
do
  local NS = load()
  local G = NS.Graph
  local env = F.env({ done = {}, log = {}, mark = {} })
  ok(type(G) == "table", "NS.Graph exists")
  for _, f in ipairs({ "around", "chain", "expand", "layout" }) do ok(type(G[f]) == "function", "Graph." .. f) end

  -- the diamond
  local g = G.chain(700, env)
  eq(g.n, 4, "diamond: 4 nodes")
  local lay = G.layout(g)
  eq(layersOf(lay), "700:1,701:2,702:2,703:3", "diamond: fixed layers")
  eq(G.overlaps(lay), 0, "diamond: no overlapping nodes")
  eq(#lay.edges, 4, "diamond: 4 edges")
  eq(lay.layers, 3, "diamond: 3 layers")
  eq(lay.crossings, 0, "diamond: no crossings")
  ok(orthogonal(lay), "diamond: every edge is straight lines across and down")
  local n701, n702 = lay.byId[701], lay.byId[702]
  ok(n701.x == n702.x and n701.y ~= n702.y, "diamond: the middle two share a column, one above the other")
  ok(lay.byId[700].x < n701.x and n701.x < lay.byId[703].x, "diamond: left to right")
  for _, e in ipairs(lay.edges) do
    local a, b = lay.byId[e.from], lay.byId[e.to]
    local p1, p2 = e.points[1], e.points[#e.points]
    ok(p1[1] == a.x + a.w and p1[2] >= a.y and p1[2] <= a.y + a.h, "diamond edge " .. e.from .. ">" .. e.to .. " leaves its quest's right side")
    ok(p2[1] == b.x and p2[2] >= b.y and p2[2] <= b.y + b.h, "diamond edge " .. e.from .. ">" .. e.to .. " enters its quest's left side")
  end
  eq(lay.byId[700].root, true, "the quest asked for is the root")

  -- the fixture chain 200: preAll, next (folded into preAll), any of (two junctions), parent
  g = G.chain(200, env)
  eq(g.n, 10, "chain 200: every quest of the group")
  lay = G.layout(g)
  eq(layersOf(lay), "200:1,201:2,202:3,203:3,204:4,205:4,210:2,211:1,212:2,213:3", "chain 200: fixed layers")
  eq(G.overlaps(lay), 0, "chain 200: no overlap")
  eq(#lay.junctions, 2, "chain 200: one junction per any-of group (203, 213)")
  local kinds = {}
  for _, e in ipairs(g.edges) do kinds[e.from .. ">" .. e.to] = e.kind end
  eq(kinds["200>201"], "all", "200 > 201 is preAll (the next link with it is not drawn twice)")
  eq(kinds["202>205"], "next", "202 > 205 is next")
  eq(kinds["203>204"], "parent", "203 > 204 is parent")
  eq(kinds["210>203"], "any", "210 > 203 is any")
  eq(kinds["211>210"], "all", "211 > 210")
  local j203
  for _, j in ipairs(lay.junctions) do if j.to == 203 then j203 = j end end
  ok(j203 ~= nil, "a junction for 203")
  if j203 then
    eq(table.concat(j203.from, ","), "201,210", "203's junction gathers both alternatives")
    eq(j203.edges, 2, "two lines meet at it")
    local into, srcEnds = 0, 0
    for _, e in ipairs(lay.edges) do
      if e.to == 203 and e.kind == "any" then
        local last = e.points[#e.points]
        if e.from == j203.key then
          into = into + 1
          eq(last[1], lay.byId[203].x, "the junction's one line enters 203")
          eq(e.points[1][1], j203.x, "... from the junction")
        else
          srcEnds = srcEnds + 1
          ok(last[1] == j203.x and last[2] == j203.y, "the line from " .. tostring(e.from) .. " ends at the junction")
        end
      end
    end
    eq(into, 1, "ONE line from the junction into the quest")
    eq(srcEnds, 2, "both alternatives end at the junction")
    ok(j203.x < lay.byId[203].x and j203.x > lay.byId[201].x + lay.byId[201].w, "the junction sits in the gap before the quest")
  end
  ok(orthogonal(lay), "chain 200: orthogonal edges")

  -- the same input gives the same layout
  local s1 = serial(G.layout(G.chain(200, env)))
  NS.Chains.reset()
  local s2 = serial(G.layout(G.chain(200, env)))
  eq(s1, s2, "the same input gives the same layout")
  eq(serial(G.layout(G.chain("c700", env))), serial(G.layout(G.chain("c700", env))), "a chain key gives the same layout each time")

  -- crossings: the barycentre ordering untangles two strands taken in id order
  lay = G.layout(G.chain("c710", env))
  eq(lay.crossings, 0, "two strands: no crossing after ordering")
  eq(G.overlaps(lay), 0, "two strands: no overlap")

  -- a long edge passes the layers between through dummies and stays orthogonal
  lay = G.layout(G.chain(730, env))
  eq(layersOf(lay), "730:1,731:2,732:3,733:4", "long edge: fixed layers")
  ok(lay.dummies >= 2, "long edge: placeholders in the layers it passes (" .. lay.dummies .. ")")
  ok(orthogonal(lay), "long edge: orthogonal")
  for _, e in ipairs(lay.edges) do
    if e.from == 730 and e.to == 733 then
      ok(e.points[#e.points][1] == lay.byId[733].x, "long edge ends at 733's left side")
      ok(#e.points >= 2, "long edge has points")
    end
  end

  -- exclusive groups are marked, not drawn; a breadcrumb is an edge
  g = G.chain(240, env)
  lay = G.layout(g)
  eq(#g.exclusive, 1, "one exclusive group")
  eq(table.concat(g.exclusive[1], ","), "241,242", "241 and 242 exclude each other")
  ok(lay.byId[241].exclusive == 1 and lay.byId[242].exclusive == 1, "both nodes carry the group")
  ok(lay.byId[240].exclusive == nil, "240 is in no exclusive group")
  local drawn = false
  for _, e in ipairs(g.edges) do
    if (e.from == 241 and e.to == 242) or (e.from == 242 and e.to == 241) then drawn = true end
  end
  ok(not drawn, "no edge drawn between exclusive quests")
  eq(kinds and (function() for _, e in ipairs(g.edges) do if e.from == 243 then return e.kind .. ">" .. e.to end end end)(), "breadcrumb>241", "243 is a breadcrumb edge into 241")
  ok(lay.byId[243].layer == lay.byId[241].layer - 1, "a breadcrumb sits just before its target")
  eq(lay.byId[242].layer, lay.byId[241].layer, "a rival linked to nothing else sits beside its quest")
  eq(G.overlaps(lay), 0, "exclusive: no overlap")
  g = G.around(241, env, 1)
  ok(g.nodes[242] ~= nil, "around a quest shows its rival")
  eq(g.nodes[242].exclusive, g.nodes[241].exclusive, "... in one exclusive group")

  -- loops: a cycle the build missed lays out without hanging; a back edge is marked
  g = G.chain(230, env)
  lay = G.layout(g)
  eq(#lay.nodes, 2, "uncut loop: 2 nodes")
  eq(G.overlaps(lay), 0, "uncut loop: no overlap")
  local back = 0
  for _, e in ipairs(lay.edges) do if e.back or e.flat then back = back + 1 end end
  eq(back, 1, "uncut loop: one edge drawn backwards")
  ok(orthogonal(lay), "uncut loop: orthogonal")

  -- the other faction and quests not in the data are left out and counted
  g = G.around(720, env)
  eq(g.n, 2, "mixed: the Horde view shows 720 and 722")
  ok(g.nodes[721] == nil, "the Alliance quest is left out")
  eq(g.left.side, 1, "one left out for the other faction")
  eq(g.left.missing, 1, "one left out: not in the data")
  local ga = G.around(720, F.env({ side = "A", race = 1, done = {}, log = {}, mark = {} }))
  ok(ga.nodes[721] ~= nil, "the Alliance view shows it")

  -- states and colours from Rules
  local envDone = F.env({ done = { [200] = true }, log = { [201] = "active" }, mark = {} })
  g = G.chain(200, envDone)
  eq(g.nodes[200].state, "done", "a node carries Rules.state (done)")
  eq(g.nodes[201].state, "active", "... (in the log)")
  eq(g.nodes[200].colour, "dim", "and Rules.colour")
  eq(g.nodes[201].colour, "white", "white for in the log")
  lay = G.layout(g)
  eq(lay.byId[201].state, "active", "the layout's nodes carry the state")

  -- around: depth, frontier, expand one level at a time
  g = G.around(200, env, 1)
  eq(g.n, 2, "around 200 at depth 1: 200 and 201")
  ok(g.nodes[201].frontier, "201 has more beyond")
  ok(not g.nodes[200].frontier, "200 has nothing beyond")
  eq(g.nodes[201].more, 3, "201 has 3 beyond (202, 203, 213)")
  G.expand(g, env)
  eq(g.n, 5, "Expand: one level more (202, 203, 213)")
  eq(g.level, 2, "level counts")
  G.expand(g, 203, env)
  ok(g.nodes[204] ~= nil and g.nodes[210] ~= nil, "Expand from one quest: its neighbours")
  ok(g.nodes[205] == nil, "... and nothing else")
  g = G.around(200, env)
  eq(g.depth, 2, "around's default depth is 2")
  eq(g.n, 5, "around 200 at depth 2")
  eq(g.key, "c200", "around knows its chain")
  ok(G.around(200, env, 0).n == 1, "depth 0: the quest alone")

  -- a quest in no chain, a quest not in the data, nothing
  g = G.around(300, env)
  eq(g.n, 1, "a quest with no neighbours: one node")
  lay = G.layout(g)
  eq(#lay.nodes, 1, "... laid out")
  eq(#lay.edges, 0, "... no edges")
  g = G.chain(300, env)
  eq(g.n, 1, "chain of a quest in no chain: itself")
  ok(G.around(99999, env).empty, "a quest not in the data: an empty graph")
  eq(#G.layout(G.around(99999, env)).nodes, 0, "... lays out as nothing")
  ok(G.chain("nothing", env).empty, "a chain key that resolves to nothing: empty")
  eq(#G.layout(nil).nodes, 0, "layout of nil: nothing")

  -- the cap
  g = G.around(800, env)
  eq(g.n, 150, "around a fan of 201: 150 nodes at most")
  eq(g.capped, 51, "capped = how many were left out")
  lay = G.layout(g)
  eq(#lay.nodes, 150, "the layout has 150 nodes")
  eq(lay.capped, 51, "the layout says how many were cut")
  eq(G.overlaps(lay), 0, "the fan: no overlap")
  ok(g.nodes[800].frontier, "the root has more beyond")
  local before = g.n
  G.expand(g, env)
  eq(g.n, before, "Expand at the cap adds nothing")
  eq(g.capped, 51, "and still says how many")
  g = G.chain(800, env)
  eq(g.n, 150, "the chain view holds the cap too")
  eq(g.capped, 51, "chain capped")
  ok(g.nodes[800] ~= nil, "the cap keeps the quest asked for")
  local small = G.chain(700, env)
  ok(small.capped == nil, "a small chain is not capped")
  ok(G.layout(small).capped == nil, "its layout says nothing about a cap")

  -- named chain keys
  NS.DataChains = { v = 1, named = { { key = "dia", name = "The Diamond", kind = "story", estimate = true, A = { 703 }, H = { 703 } } } }
  NS.Chains.reset()
  g = G.chain("n:dia", env)
  eq(g.n, 4, "a named chain key")
  eq(g.name, "The Diamond", "the graph carries the chain's name")
  ok(g.estimate == true, "and its ~")
  eq(G.chain("dia", env).n, 4, "a bare named key")

  -- logic layer: loads alone, no game call
  KoboldsCandleNS = nil
  local chunk = loadfile(dir .. "/Graph.lua")
  ok(chunk ~= nil, "Graph.lua loads")
  local okLoad = pcall(chunk)
  ok(okLoad and type(KoboldsCandleNS.Graph) == "table", "Graph.lua runs with nothing else defined")
  local G2 = KoboldsCandleNS.Graph
  ok(G2.around(1, {}).empty == true, "without DB: an empty graph, no error")
  eq(#G2.layout(G2.chain(1, {})).nodes, 0, "without DB or Chains: lays out as nothing")
  local src = io.open(dir .. "/Graph.lua", "r"):read("*a")
  for _, bad in ipairs({ "CreateFrame", "C_QuestLog", "GetTime", "UnitLevel", "_G%.", "goto ", "bit%." }) do
    ok(not src:find(bad), "Graph.lua names no " .. bad)
  end
end

-- =============================================================================================== 2. the real data
do
  local function exists(name)
    local h = io.open(dir .. "/" .. name, "r")
    if h then h:close() return true end
    return false
  end
  local kdb = dofile(here .. "kdb.lua")
  if not kdb.exists() or not exists("DB.lua") then
    say("  real data: skipped (no data addon in " .. kdb.dir .. " / DB.lua)")
  else
    KoboldsCandleNS = { saved = function() return { collect = {} } end }
    assert(kdb.load())
    for _, f in ipairs({ "DB.lua",
        "Rules.lua", "Xp.lua", "Labels.lua", "Chains.lua", "Model.lua", "Graph.lua" }) do
      if exists(f) then dofile(dir .. "/" .. f) end
    end
    local NS = KoboldsCandleNS
    local G, C, DB = NS.Graph, NS.Chains, NS.DB
    local envs = {
      H = { side = "H", race = 8, class = 3, level = 12, done = {}, log = {}, mark = {}, trivial = 5, soon = 3 },
      A = { side = "A", race = 1, class = 1, level = 30, done = {}, log = {}, mark = {}, trivial = 5, soon = 3 },
    }
    local t0 = os.clock()
    local report = {}
    for _, side in ipairs({ "A", "H" }) do
      local env = envs[side]
      local ix = C.index(side)
      local roots = {}
      for root in pairs(ix.members) do roots[#roots + 1] = root end
      table.sort(roots)
      local count, errors, overlapping, crooked, cappedN = 0, 0, 0, 0, 0
      local biggest, deepest, mostCross = { n = 0 }, { layers = 0 }, { crossings = -1 }
      for _, root in ipairs(roots) do
        local mine = 0
        for _, m in ipairs(ix.members[root]) do
          local q = DB.quest(m, side)
          if q and (not q.side or q.side == side) then mine = mine + 1 end
        end
        if mine >= 3 then
          count = count + 1
          local okRun, g, lay = pcall(function()
            local gg = G.chain("c" .. root, env)
            return gg, G.layout(gg)
          end)
          if not okRun then
            errors = errors + 1
            if errors <= 3 then say("  error on chain c" .. root .. " [" .. side .. "]: " .. tostring(g)) end
          else
            if G.overlaps(lay) > 0 then overlapping = overlapping + 1 end
            if not orthogonal(lay) then crooked = crooked + 1 end
            if g.capped then cappedN = cappedN + 1 end
            if #lay.nodes > biggest.n then biggest = { n = #lay.nodes, root = root, name = g.name, layers = lay.layers, w = lay.width, h = lay.height, capped = g.capped } end
            if lay.layers > deepest.layers then deepest = { layers = lay.layers, root = root, name = g.name } end
            if lay.crossings > mostCross.crossings then mostCross = { crossings = lay.crossings, before = lay.crossings0, root = root, name = g.name } end
          end
        end
      end
      ok(count > 100, side .. ": chains of three or more quests found (" .. count .. ")")
      eq(errors, 0, side .. ": every chain lays out without an error")
      eq(overlapping, 0, side .. ": no chain has overlapping nodes")
      eq(crooked, 0, side .. ": every edge of every chain is orthogonal")
      report[side] = { count = count, biggest = biggest, deepest = deepest, cross = mostCross, capped = cappedN }
    end
    local secs = os.clock() - t0
    for _, side in ipairs({ "A", "H" }) do
      local r = report[side]
      say(string.format("  real data [%s]: %d chains laid out, %d capped; largest %s (c%s) %d nodes, %d layers, %dx%d px%s; deepest %s, %d layers; most crossings %d (from %d) in %s",
        side, r.count, r.capped, tostring(r.biggest.name), tostring(r.biggest.root), r.biggest.n, r.biggest.layers or 0,
        r.biggest.w or 0, r.biggest.h or 0, r.biggest.capped and (", " .. r.biggest.capped .. " cut") or "",
        tostring(r.deepest.name), r.deepest.layers, r.cross.crossings, r.cross.before or 0, tostring(r.cross.name)))
    end
    say(string.format("  real data: both sides in %.2f s", secs))
    -- one quest's neighbourhood on the real data: Cutting Teeth (788)
    local g = G.around(788, envs.H)
    ok(g.n >= 1, "around 788 on the real data")
    eq(G.overlaps(G.layout(g)), 0, "around 788: no overlap")
  end
end

say(string.format("graph_test: %d checks, %d failed", n, fails))
os.exit(fails == 0 and 0 or 1)
