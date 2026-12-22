-- Kobold's Candle: "Needs and opens", what a quest needs and what it opens, as a small picture in the quest box
-- (wave C, GRAPH; notes/graphbox.md). The quest in the middle, what it needs to the left, what it opens to the right,
-- two steps each way (Graph.around + Graph.layout, fitted to the block's width); "Show the whole chain" swaps in
-- Graph.chain, dragged sideways when wider than the block. Draws only; it never acts on a quest (a click on a node
-- OPENS that quest in Candle's own box).
--
--   GraphBox.plan(id, env, w [, mode])     the picture as plain numbers (logic, no frame): mode "around" | "chain"
--   GraphBox.paint(parent, id, env, w)     the block painter (QuestSheet.block's contract) -> height
--   GraphBox.describe(id, env)             the neighbourhood as chat lines (/candle graph <quest id>)
--   GraphBox.register()                    the block on the quest page when QuestSheet.block exists (at load)
--   GraphBox.stats, GraphBox.statusLines() what was drawn, pool sizes, how lines are drawn (/candle graph status)
--
-- The block's parent is SHEET's frame (plan 3.1: QuestSheet.block(name, { order, title, paint })): drawn from its
-- top left, w wide; this file keeps one set of pooled frames per parent (weak keys), so a repaint with the same
-- quest, width, mode and character state places nothing (stats.skipped). Nothing runs every frame: an OnUpdate is
-- set only while the chain is being dragged and taken off at the release.
--
-- Lines: Graph.layout's edges are orthogonal (one or more bends), drawn as 1 px rects of the kit, or with the
-- frame's CreateLine when the client gives one (probed once with type() and pcall; GraphBox.LINES = "rects" skips
-- the probe; /candle graph lines auto|rects). Which was used is in /candle graph status.
-- "Needs ALL of" (two or more preAll edges into one quest) and "needs ONE of" (Graph.layout's junctions) are told
-- apart by colour (ink / red lines) and by a small label above the quest: "all of" / "one of"; a junction is a dot.
-- Names go through Model.taggedName and are cut by the font string's own width (two lines at most); the marks are
-- the list's (QuestSheet.markOf, Skin.mark) with a bar in the state's colour; the open quest's node is dark with a
-- gold name. Hover: Panel.questTip's lines (read only); a click: NS.Window.openQuest(id), else NS.Window.open(id).
-- No game call here but frame methods of our own frames (and GetCursorPosition while dragging), each behind pcall.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local GB = {}
NS.GraphBox = GB

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end

-- Field Guide links. Two fixed-height, independently scrolling WikiLists per
-- painter. Keep only the player's fold and position choices between visits.
local function makeLinks(parent, key, host)
  local K, side = Skin(), host.side
  -- Full wiki pages retain the giver column. Only the compact map view omits it.
  local C, chain = host.midnight and K.MIDNIGHT or K.C, key == "chain"
  assert(isFn(CreateFrame), "No button factory")
  local ok, b = pcall(CreateFrame, "Button", nil, parent)
  assert(ok and b, "Quest link controls unavailable")
  local link = { button = b, choices = {}, offsets = {} }
  link.title = K.text(b, side and "sheetHead" or "pgHead", side and C.hubGold or C.pgTitle)
  link.summary = K.text(b, "small", side and C.hubDim or C.pgDim)
  call(link.title, "SetPoint", "LEFT", b, "LEFT", 2, 0)
  call(link.summary, "SetPoint", "RIGHT", b, "RIGHT", -2, 0)
  call(link.summary, "SetPoint", "LEFT", link.title, "RIGHT", 6, 0)
  call(link.summary, "SetJustifyH", "RIGHT")
  call(link.summary, "SetWordWrap", false)
  local rule = K.rect(b, side and C.hubLine or C.pgLine, "BORDER")
  call(rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(rule, "SetHeight", 1)
  local hi = K.rect(b, side and C.hubGold or C.pgGold, "HIGHLIGHT", nil, 0.12)
  call(hi, "SetAllPoints", b)
  call(b, "SetScript", "OnClick", function()
    link.choices[link.id] = not link.folded
    host.changed()
  end)
  local cols = chain and NS.WikiQuest.CHAIN_COLUMNS or NS.WikiQuest.TREE_COLUMNS
  local columns = { cols[1], cols[2], cols[3] }
  if side then
    columns[2] = { key = "name", title = "Quest", kind = "link", min = 130, flex = 1,
      colour = function(r) if r.here then return C.hubGold end end }
    -- Preserve the full tagged title in the hover. At tight widths an ID
    -- distinguishes same-named lead-ins without crowding out the status.
    if chain then
      columns[2].fit = function(r)
        if not (NS.CompendiumMap and NS.CompendiumMap.enabled() and r.id and r.name) then return end
        local base = r.name:match("^(.-) %(")
        if base then return {r.name, base .. " #" .. r.id} end
      end
    end
  elseif chain then
    table.insert(columns, 3, cols[4])
  end
  link.list = NS.WikiList.create(parent, { columns = columns, look = (side or host.midnight) and "hub" or "parchment",
    midnight = host.midnight,
    header = false, footer = false, flush = true, rowH = 21,
    picked = function(r) return r.here end,
    tipHead = function(r) return r.name end,
    tip = function(r)
      local lines = { r.status }
      if r.step == "before" then lines[#lines + 1] = "Optional lead-in" end
      if r.joint then lines[#lines + 1] = "This quest is one of several required steps." end
      lines[#lines + 1] = r.here and "This quest" or "Click to open this quest"
      return lines
    end })
  local list = link.list
  call(list.body, "SetScript", "OnMouseWheel", function(_, d)
    if not list:Scroll(-d) then host.wheel(d) end
  end)
  return link
end

function GB.hideLinks(owner)
  for _, link in pairs(owner.questLinks) do
    local l = link.list
    if l.hoverP then l:rowLeave() end
    l.drag = false
    link.section, l.opts.onRow, l.opts.onCell = nil, nil, nil
    call(link.button, "Hide")
    call(l.frame, "Hide")
  end
end

function GB.compact(owner, section, x, y, width, host)
  local fold = section.questFold
  local key, id = fold.key, fold.id
  owner.questLinks = owner.questLinks or {}
  local link = owner.questLinks[key] or makeLinks(owner.content, key, host)
  owner.questLinks[key] = link
  local l, rows = link.list, section.rows
  if link.id and l.laid then link.offsets[link.id] = l.off end
  if host.bookmarks then
    local slot = "quest:" .. key
    local b = host.bookmarks[slot] or { choices = {}, offsets = {} }
    host.bookmarks[slot], link.choices, link.offsets = b, b.choices, b.offsets
  end
  link.id, link.section, link.y = id, section, y
  local function follow(r, column)
    if link.section ~= section or link.folded then return end
    local target = section.link(r, column)
    if target then host.open(target.kind, target.id, target.variant) end
  end
  l.opts.onRow, l.opts.onCell = function(r) follow(r) end, follow
  link.folded = link.choices[id]
  if link.folded == nil then link.folded = key == "graph" or #rows == 0 end
  local b, head = link.button, 28
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", owner.content, "TOPLEFT", x, -y)
  call(b, "SetSize", width, head)
  call(link.title, "SetText", (link.folded and "+  " or "-  ") .. section.title)
  call(link.summary, "SetText", fold.summary)
  call(b, "Show")
  link.h = head + 3
  if l.src ~= rows then
    l.opts.empty = section.empty
    l:SetRows(rows)
    local off = link.offsets[id]
    if not off then
      for i, r in ipairs(rows) do if r.here then off = max(0, i - 2) break end end
    end
    l:ScrollTo(off or 0)
  end
  if not link.folded then
    call(l.frame, "ClearAllPoints")
    call(l.frame, "SetPoint", "TOPLEFT", owner.content, "TOPLEFT", x, -(y + head))
    link.h = link.h + l:Layout(width, min(4, max(1, #rows)) * l.rowH)
    call(l.frame, "Show")
  else
    call(l.frame, "Hide")
  end
  return link
end

GB.NAME, GB.TITLE, GB.ORDER = "graph", "Needs and opens", 45   -- after "Turn in" (40), before "Quest chain" (50)
-- Sizes in UI units. nodeW is worked out per picture (the block's width over the layers), between minW and maxW;
-- under minW (90) the picture drops to one step each way. chainW: a node of the whole chain (it scrolls instead).
-- A node at least wideW wide has its mark at the left and two lines of name beside it; a narrower one (tall) has a
-- smaller mark in its top corner and up to three lines of name under it. The standard quest box (327 wide) shows one
-- step each way in three columns of about 100 (two steps would be five of about 55). Node heights follow the game's measured line height (GB.heights, GB.lineHeight);
-- lineH is the default when the game gives none.
GB.SIZE = { lineH = 14, wideW = 90, gapX = 12, gapY = 8, labelGap = 17, labelH = 13, pad = 1, minW = 90,
  maxW = 150, floorW = 36, chainW = 112, chainGapX = 22, mark = 12, tallMark = 10, bar = 3, line = 18, more = 16,
  link = 20, dot = 5, dummyH = 4, dragSlop = 4 }
-- review "also to settle" (2026-11-21): two steps each way only while their nodes are at least 90 wide (minW, was 50);
-- else one step each way with wider nodes and the "+N more" line. In the standard quest box (327 wide) that is one step
-- of three columns about 100 wide, the wide kind: a long name has the node's whole width beside its mark.
GB.LINES = "auto"            -- "auto": CreateLine when the client has it; "rects": always the kit's rects
GB.EMPTY = "Nothing needs to be done before this quest, and it opens nothing."
GB.MISSING = "Candle's data does not have this quest."
GB.stats = { paints = 0, built = 0, placed = 0, skipped = 0, blocks = 0, lineHow = nil, lineWhy = nil, last = nil }

-- colours of the line kinds (the sheet's inks); "any" is the link red, "all" the darkest ink
local function inkOf(kind)
  local C = Skin().C
  if kind == "any" then return C.link end
  if kind == "all" or kind == "next" then return C.ink end
  if kind == "parent" then return C.inkDim end
  return C.inkRule                                   -- breadcrumb, a loop's back edge
end
GB.inkOf = inkOf

---------------------------------------------------------------------------------------------------------------
-- The picture as numbers (logic)
---------------------------------------------------------------------------------------------------------------

local function quest(id, env)
  local d = NS.DB
  if not (isTable(d) and isFn(d.quest)) then return nil end
  local ok, q = pcall(d.quest, id, env and env.side)
  return ok and isTable(q) and q or nil
end

function GB.nameOf(id, env, fallback)
  local M = NS.Model
  if isTable(M) and isFn(M.taggedName) then
    local ok, n = pcall(M.taggedName, id, env)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return fallback or ("quest " .. tostring(id))
end

-- The list's mark of a quest: { mark, colour } (QuestSheet.markOf, which is View.mark), else from the graph's node
function GB.markOf(id, env, node)
  local Sh = NS.QuestSheet
  local q = quest(id, env)
  if q and isTable(Sh) and isFn(Sh.markOf) then
    local ok, m = pcall(Sh.markOf, q, env)
    if ok and isTable(m) and m.mark then return m end
  end
  local st = node and node.state
  local mk = (st == "done" and "done") or ((st == "never" or st == "lost") and "never") or (st == "ready" and "turnin")
    or (st == "active" and "progress") or ((st == "locked" or st == "soon") and "lock") or "take"
  return { mark = mk, colour = (node and node.colour) or "yellow" }
end

-- Which quests carry a label: "all" when two or more "all" lines come in, "any" for a junction of the layout
local function labelsOf(g, lay)
  local alls, out = {}, {}
  for _, e in ipairs(g.edges or {}) do
    if e.kind == "all" then alls[e.to] = (alls[e.to] or 0) + 1 end
  end
  local anyTo = {}
  for _, j in ipairs(lay and lay.junctions or {}) do anyTo[j.to] = true end
  for _, a in ipairs(g.any or {}) do if not lay then anyTo[a.to] = true end end
  for id, n in pairs(alls) do if n >= 2 then out[id] = { all = true } end end
  for id in pairs(anyTo) do out[id] = out[id] or {}; out[id].any = true end
  return out
end

local function layersOf(g)
  local G = NS.Graph
  local ok, lay = pcall(G.layout, g)
  return ok and isTable(lay) and lay or nil
end

-- A node's height from the height of one line of its name (the game's own reading, GB.lineHeight; S.lineH when
-- none): -> wide node, tall node
function GB.heights(lineH)
  local S = GB.SIZE
  lineH = tonumber(lineH) or S.lineH
  if lineH <= 0 then lineH = S.lineH end
  return math.ceil(2 * lineH) + 4, S.tallMark + 3 + math.ceil(3 * lineH) + 3
end

-- Lay g out with nodes as wide as w allows. -> layout, nodeW, fits (nodeW >= minW)
local function fit(g, w, chain, labelled, lineH)
  local S, G = GB.SIZE, NS.Graph
  local lay0 = layersOf(g)
  local L = max(1, lay0 and lay0.layers or 1)
  local gapX = chain and S.chainGapX or S.gapX
  local room = floor((w - 2 * S.pad - (L - 1) * gapX) / L)
  local nodeW, fits
  if chain then
    nodeW = max(S.chainW, min(S.maxW, room))
    fits = true
  else
    nodeW = min(S.maxW, room)
    fits = nodeW >= S.minW
    if nodeW < S.floorW then                          -- a very narrow block: tighter gaps, then the floor
      gapX = 8
      nodeW = max(S.floorW, min(S.maxW, floor((w - 2 * S.pad - (L - 1) * gapX) / L)))
    end
  end
  local wideH, tallH = GB.heights(lineH)
  local opts = { nodeW = nodeW, nodeH = nodeW >= S.wideW and wideH or tallH, gapX = gapX,
    gapY = labelled and S.labelGap or S.gapY, pad = S.pad, dummyH = S.dummyH }
  local ok, lay = pcall(G.layout, g, opts)
  if not (ok and isTable(lay)) then return nil, nodeW, false end
  return lay, nodeW, fits
end

-- Does g have a label (so the rows need room above each node)?
local function anyLabel(g)
  if #(g.any or {}) > 0 then return true end
  for _ in pairs(labelsOf(g, nil)) do return true end
  return false
end

-- The points of an edge as axis-aligned segments
local function segmentsOf(points, kind, back, out, ox, oy)
  for i = 2, #(points or {}) do
    local a, b = points[i - 1], points[i]
    out[#out + 1] = { x1 = a[1] + ox, y1 = a[2] + oy, x2 = b[1] + ox, y2 = b[2] + oy, kind = back and "back" or kind }
  end
end

-- -> spec (plain numbers): { mode, id, depth, empty, text, nodes, segs, dots, labels, width, height, picH, ox, oy,
--    before, after, capped, canChain, chainName, scroll, edges, junctions }
function GB.plan(id, env, w, mode, lineH)
  env = isTable(env) and env or {}
  id = tonumber(id)
  w = max(60, floor(tonumber(w) or 300))
  mode = mode == "chain" and "chain" or "around"
  local S, G = GB.SIZE, NS.Graph
  local spec = { mode = mode, id = id, w = w, nodes = {}, segs = {}, dots = {}, labels = {}, edges = 0, junctions = 0,
    before = 0, after = 0, width = w, height = S.line, picH = 0, ox = 0, oy = 0 }
  if not (isTable(G) and isFn(G.around) and isFn(G.layout)) or not id then
    spec.empty, spec.text = true, "The picture needs Graph.lua."
    return spec
  end
  local okA, g2 = pcall(G.around, id, env, 2)
  if not (okA and isTable(g2)) or g2.empty then
    spec.empty, spec.text = true, GB.MISSING
    return spec
  end
  spec.canChain = g2.key ~= nil
  spec.chainName = g2.chainName
  if mode == "around" and (g2.n or 0) <= 1 then
    spec.empty, spec.text = true, GB.EMPTY
    return spec
  end
  local g, lay, nodeW = g2, nil, nil
  if mode == "chain" then
    local okC, gc = pcall(G.chain, id, env)
    if okC and isTable(gc) and not gc.empty and (gc.n or 0) >= 1 then g = gc end
    lay, nodeW = fit(g, w, true, anyLabel(g), lineH)
    spec.depth = "chain"
  else
    local fits
    lay, nodeW, fits = fit(g2, w, false, anyLabel(g2), lineH)
    spec.depth = 2
    if not fits then
      local okB, g1 = pcall(G.around, id, env, 1)
      if okB and isTable(g1) and not g1.empty then
        -- what the cut left out, on the side it lies: by the layers of the two-step picture against the quest's
        local full = layersOf(g2)
        local rootL = full and full.byId[id] and full.byId[id].layer or 0
        for _, nd in ipairs(full and full.nodes or {}) do
          if not g1.nodes[nd.id] then
            if nd.layer < rootL then spec.before = spec.before + 1 else spec.after = spec.after + 1 end
          end
        end
        g = g1
        lay, nodeW = fit(g1, w, false, anyLabel(g1), lineH)
        spec.depth = 1
      end
    end
  end
  if not lay then
    spec.empty, spec.text = true, "The picture could not be laid out."
    return spec
  end
  spec.capped = g.capped
  local labels = labelsOf(g, lay)
  local labelled = false
  for _ in pairs(labels) do labelled = true break end
  local oy = labelled and S.labelH or 0
  local ox = 0
  if mode == "around" and lay.width < w then ox = floor((w - lay.width) / 2) end
  spec.ox, spec.oy, spec.nodeW = ox, oy, nodeW
  spec.width = max(w, lay.width + ox)
  spec.picH = oy + lay.height
  for _, nd in ipairs(lay.nodes) do
    local m = GB.markOf(nd.id, env, nd)
    local node = { id = nd.id, x = nd.x + ox, y = nd.y + oy, w = nd.w, h = nd.h, root = nd.id == id, layer = nd.layer,
      tall = nd.w < S.wideW,
      name = GB.nameOf(nd.id, env, nd.name), mark = m.mark, colour = m.colour or nd.colour or "yellow", level = nd.level,
      state = nd.state, more = nd.more, exclusive = nd.exclusive }
    spec.nodes[#spec.nodes + 1] = node
    local lb = labels[nd.id]
    if lb then
      local text = (lb.all and lb.any) and "all of, and one of" or (lb.all and "all of" or "one of")
      spec.labels[#spec.labels + 1] = { id = nd.id, x = node.x, y = node.y, text = text, kind = lb.all and "all" or "any" }
    end
  end
  for _, e in ipairs(lay.edges) do
    segmentsOf(e.points, e.kind, e.back, spec.segs, ox, oy)
    if type(e.from) == "number" then spec.edges = spec.edges + 1 end
  end
  for _, j in ipairs(lay.junctions) do
    spec.dots[#spec.dots + 1] = { x = j.x + ox, y = j.y + oy, to = j.to }
  end
  spec.junctions = #lay.junctions
  spec.scroll = spec.width > w
  local h = spec.picH
  if spec.before > 0 or spec.after > 0 or (spec.capped or 0) > 0 then h = h + S.more end
  if spec.canChain or mode == "chain" then h = h + S.link end
  spec.height = h
  return spec
end

---------------------------------------------------------------------------------------------------------------
-- The neighbourhood as text (/candle graph <id>)
---------------------------------------------------------------------------------------------------------------

function GB.describe(id, env)
  env = isTable(env) and env or {}
  id = tonumber(id)
  local G = NS.Graph
  if not id then return { "type /candle graph <quest id>" } end
  if not (isTable(G) and isFn(G.around)) then return { "the graph needs Graph.lua" } end
  local okA, g = pcall(G.around, id, env, 1)
  if not (okA and isTable(g)) or g.empty then return { GB.nameOf(id, env) .. " (" .. id .. "): " .. GB.MISSING } end
  local function named(x) return GB.nameOf(x, env) .. " (" .. x .. ")" end
  local groups = { all = {}, any = {}, after = {}, opens = {} }
  for _, e in ipairs(g.edges or {}) do
    if e.to == id then
      if e.kind == "all" then table.insert(groups.all, named(e.from))
      elseif e.kind == "any" then table.insert(groups.any, named(e.from))
      else table.insert(groups.after, named(e.from)) end
    elseif e.from == id then
      table.insert(groups.opens, named(e.to))
    end
  end
  local rivals = {}
  local node = g.nodes[id]
  for _, x in ipairs(node and node.lockouts or {}) do if g.nodes[x] then rivals[#rivals + 1] = named(x) end end
  local m = GB.markOf(id, env, node)
  local words = m.mark
  local Sh = NS.QuestSheet
  if isTable(Sh) and isFn(Sh.markWords) then
    local ok, wds = pcall(Sh.markWords, m)
    if ok and type(wds) == "string" and wds ~= "" then words = wds end
  end
  local out = { named(id) .. ": " .. tostring(words) }
  local function line(label, list) if #list > 0 then out[#out + 1] = "  " .. label .. ": " .. table.concat(list, ", ") end end
  line(#groups.all >= 2 and "Needs all of" or "Needs", groups.all)
  line(#groups.any >= 2 and "Needs one of" or "Needs (one of, the others not shown)", groups.any)
  line("Comes after", groups.after)
  line("Opens", groups.opens)
  line("Cannot be done with", rivals)
  if #out == 1 then out[#out + 1] = "  " .. GB.EMPTY end
  local okB, g2 = pcall(G.around, id, env, 2)
  local n2 = okB and isTable(g2) and g2.n or 0
  local tail = "  Two steps each way: " .. tostring(n2) .. " quests"
  if isFn(G.chain) and g.key then
    local okC, gc = pcall(G.chain, id, env)
    if okC and isTable(gc) then tail = tail .. "; the whole chain" .. (gc.name and (" (" .. tostring(gc.name) .. ")") or "") .. ": " .. tostring(gc.n) .. " quests" end
  end
  out[#out + 1] = tail
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------------------------------------------

local blocks = setmetatable({}, { __mode = "k" })   -- parent -> its pools and what it shows
GB.blocks = blocks
local nBlocks = 0

-- CreateLine, probed once: -> a line or nil (and the reason kept in the stats)
local lineProbed = nil      -- nil: not yet; true: lines work; false: rects
local function newLine(canvas)
  if GB.LINES == "rects" then
    GB.stats.lineHow, GB.stats.lineWhy = "rects", "set to rects (/candle graph lines)"
    return nil
  end
  if lineProbed == false then return nil end
  local f = isTable(canvas) and canvas.CreateLine or nil
  if not isFn(f) then
    lineProbed = false
    GB.stats.lineHow, GB.stats.lineWhy = "rects", "the frame has no CreateLine"
    return nil
  end
  local ok, l = pcall(f, canvas, nil, "ARTWORK")
  if ok and isTable(l) and isFn(l.SetStartPoint) and isFn(l.SetEndPoint) and isFn(l.SetThickness) then
    lineProbed = true
    GB.stats.lineHow, GB.stats.lineWhy = "CreateLine", nil
    return l
  end
  lineProbed = false
  GB.stats.lineHow = "rects"
  GB.stats.lineWhy = ok and "CreateLine gave no line" or ("CreateLine failed: " .. tostring(l))
  return nil
end
function GB.resetLines() lineProbed = nil; GB.stats.lineHow, GB.stats.lineWhy = nil, nil end

local function tipLines(id, env, isRoot)
  local K, C = Skin(), Skin().C
  local m = GB.markOf(id, env)
  local q = quest(id, env)
  local name = GB.nameOf(id, env)
  local lines
  local Pn = NS.Panel
  if isTable(Pn) and isFn(Pn.questTip) then
    local ok, l = pcall(Pn.questTip, { id = id, name = name, level = q and q.level or nil, mark = m, kinds = {} }, env)
    if ok and isTable(l) then
      lines = {}
      for _, x in ipairs(l) do
        if not (isTable(x) and type(x.text) == "string" and x.text:find("^Shift%-click")) then lines[#lines + 1] = x end
      end
    end
  end
  if not lines then
    local col = C.gold
    local okC, c = pcall(K.colour, m.colour or "yellow")
    if okC and isTable(c) then col = c end
    local words = tostring(m.mark)
    local Sh = NS.QuestSheet
    if isTable(Sh) and isFn(Sh.markWords) then
      local okW, wd = pcall(Sh.markWords, m)
      if okW and type(wd) == "string" then words = wd end
    end
    lines = { { text = name, colour = col }, { text = words, colour = { 1, 1, 1 } } }
  end
  lines[#lines + 1] = { text = isRoot and "This quest" or "Click to open this quest", colour = C.dim }
  return lines
end
GB.tipLines = tipLines

-- Called from a node's click only, inside that click's pcall (an error reaches NS.caught, never lost)
function GB.open(id)
  local W = NS.Window
  if not isTable(W) then return false end
  if isFn(W.openQuest) then W.openQuest(id) return true end
  if isFn(W.open) then W.open(id) return true end
  return false
end

-- the block's frames, made once per parent
local function blockOf(parent)
  local b = blocks[parent]
  if b then return b end
  local K = Skin()
  b = { parent = parent, nodes = {}, segs = {}, lines = {}, dots = {}, labels = {}, n = {}, key = false, mode = "around",
    modeFor = false, drag = false, height = 0 }
  local okV, view = pcall(CreateFrame, "ScrollFrame", nil, parent)
  if not (okV and isTable(view)) then view = CreateFrame("Frame", nil, parent) end
  b.view = view
  b.canvas = CreateFrame("Frame", nil, view)
  call(view, "SetScrollChild", b.canvas)
  b.empty = K.text(parent, "sheetSmall", K.C.inkDim)
  b.before = K.text(parent, "sheetSmall", K.C.inkDim)
  b.after = K.text(parent, "sheetSmall", K.C.inkDim)
  call(b.after, "SetJustifyH", "RIGHT")
  b.hint = K.text(parent, "sheetSmall", K.C.inkDim)
  call(b.hint, "SetJustifyH", "RIGHT")
  b.link, b.linkFs = K.link(parent, "sheetSmall", K.C.link, function()
    b.mode = b.mode == "chain" and "around" or "chain"
    b.modeFor = b.id
    GB.relayout(b)
  end)
  b.under = K.rect(parent, K.C.link, "ARTWORK", nil, 0.7)
  call(b.under, "SetPoint", "TOPLEFT", b.linkFs, "BOTTOMLEFT", 0, -1)
  call(b.under, "SetPoint", "TOPRIGHT", b.linkFs, "BOTTOMRIGHT", 0, -1)
  call(b.under, "SetHeight", 1)
  -- dragging the whole chain sideways: an OnUpdate only between the press and the release
  if isFn(view.SetScript) then
    local function cursorX()
      local gc = rawget(_G, "GetCursorPosition")
      if not isFn(gc) then return nil end
      local ok, x = pcall(gc)
      if not ok or type(x) ~= "number" then return nil end
      local okS, s = call(view, "GetEffectiveScale")
      s = (okS and tonumber(s)) or 1
      return x / (s > 0 and s or 1)
    end
    local function follow()
      local d = b.drag
      if not d then return end
      local x = cursorX()
      if not x then return end
      if abs(x - d.x0) > d.moved then d.moved = abs(x - d.x0) end
      local off = max(0, min(d.range, d.s0 - (x - d.x0)))
      if off ~= b.off then b.off = off; call(view, "SetHorizontalScroll", off) end
    end
    -- a press anywhere on the picture, nodes included (review L3), starts a drag of a chain wider than the block;
    -- a press that moved more than GB.SIZE.dragSlop is a drag, and the node's click that follows it opens nothing
    b.startDrag = function()
      local ok, err = pcall(function()
        b.dragged = false
        if not b.spec or not b.spec.scroll then return end
        local x = cursorX()
        if not x then return end
        b.drag = { x0 = x, s0 = b.off or 0, range = max(0, b.spec.width - b.spec.w), moved = 0 }
        view:SetScript("OnUpdate", function()
          local okF, e = pcall(follow)
          if not okF and isFn(NS.caught) then NS.caught("the graph's drag", e) b.drag = false end
        end)
      end)
      if not ok and isFn(NS.caught) then NS.caught("the graph's drag", err) end
    end
    b.stopDrag = function()
      local d = b.drag
      if d then pcall(follow) end
      b.dragged = d and d.moved > GB.SIZE.dragSlop or false
      b.drag = false
      pcall(view.SetScript, view, "OnUpdate", nil)
    end
    view:SetScript("OnMouseDown", function() b.startDrag() end)
    view:SetScript("OnMouseUp", function() b.stopDrag() end)
    if isFn(view.HookScript) then pcall(view.HookScript, view, "OnHide", function()
      b.drag = false
      pcall(view.SetScript, view, "OnUpdate", nil)
    end) end
  end
  blocks[parent] = b
  nBlocks = nBlocks + 1
  GB.stats.blocks = nBlocks
  return b
end

local function nodeOf(b, i)
  local p = b.nodes[i]
  if p then return p end
  local K, C = Skin(), Skin().C
  p = {}
  local f = CreateFrame("Button", nil, b.canvas)
  p.b = f
  p.bg = K.rect(f, C.paper, "BACKGROUND")
  call(p.bg, "SetAllPoints", f)
  p.edge = K.edge(f, C.inkRule)
  p.bar = K.rect(f, C.ink, "ARTWORK")
  call(p.bar, "SetPoint", "TOPLEFT", f, "TOPLEFT", 1, -1)
  call(p.bar, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
  call(p.bar, "SetWidth", GB.SIZE.bar)
  p.mark = K.mark(f)
  p.name = K.text(f, "sheetSmall", C.ink)
  call(p.name, "SetWordWrap", true)
  p.tall = nil                                       -- the style the anchors were set for (set at place)
  p.hl = f:CreateTexture(nil, "HIGHLIGHT")
  call(p.hl, "SetAllPoints", f)
  K.fill(p.hl, C.inkRule, 0.35)
  call(f, "EnableMouse", true)
  if isFn(f.RegisterForClicks) then pcall(f.RegisterForClicks, f, "LeftButtonUp") end
  if isFn(f.SetScript) then
    f:SetScript("OnClick", function()
      if b.dragged then b.dragged = false return end      -- the press moved the chain: a drag, not a click (L3)
      if not p.id or p.root then return end
      local ok, err = pcall(GB.open, p.id)
      if not ok and isFn(NS.caught) then NS.caught("a quest in the graph", err) end
    end)
    -- the whole chain is dragged from its nodes too (review L3: only the gaps between them took the press)
    f:SetScript("OnMouseDown", function() if isFn(b.startDrag) then b.startDrag() end end)
    f:SetScript("OnMouseUp", function() if isFn(b.stopDrag) then b.stopDrag() end end)
    f:SetScript("OnEnter", function(me)
      local ok, err = pcall(function()
        if not p.id then return end
        Skin().tipShow(me, tipLines(p.id, b.env or {}, p.root))
      end)
      if not ok and isFn(NS.caught) then NS.caught("the graph's tooltip", err) end
    end)
    f:SetScript("OnLeave", function() pcall(Skin().tipHide) end)
  end
  b.nodes[i] = p
  return p
end

local function segOf(b, i)
  local t = b.segs[i]
  if not t then t = b.canvas:CreateTexture(nil, "BORDER") b.segs[i] = t end
  return t
end
local function lineOf(b, i)
  local l = b.lines[i]
  if l then return l end
  l = newLine(b.canvas)
  if l then b.lines[i] = l end
  return l
end
local function dotOf(b, i)
  local t = b.dots[i]
  if not t then t = b.canvas:CreateTexture(nil, "ARTWORK") b.dots[i] = t end
  return t
end
local function labelOf(b, i)
  local fs = b.labels[i]
  if not fs then fs = Skin().text(b.canvas, "small", Skin().C.ink) b.labels[i] = fs end
  return fs
end

-- Draw spec into the block's frames
local function place(b, spec)
  local K, C, S = Skin(), Skin().C, GB.SIZE
  local parent, view, canvas = b.parent, b.view, b.canvas
  local used = { nodes = 0, segs = 0, lines = 0, dots = 0, labels = 0 }
  call(b.empty, "Hide"); call(b.before, "Hide"); call(b.after, "Hide"); call(b.hint, "Hide")
  call(b.link, "Hide"); call(b.linkFs, "Hide"); call(b.under, "Hide")
  if spec.empty then
    call(view, "Hide")
    call(b.empty, "ClearAllPoints")
    call(b.empty, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, -2)
    call(b.empty, "SetWidth", spec.w)
    call(b.empty, "SetWordWrap", true)
    call(b.empty, "SetText", spec.text)
    call(b.empty, "Show")
    -- as tall as the line wraps to (review L11: one line of height, a wrapped line ran over the next section)
    local okH, hh = call(b.empty, "GetStringHeight")
    if okH and type(hh) == "number" and hh > 0 then spec.height = max(S.line, math.ceil(hh) + 4) end
  else
    call(view, "ClearAllPoints")
    call(view, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, 0)
    call(view, "SetSize", spec.w, spec.picH)
    call(canvas, "SetSize", spec.width, spec.picH)
    call(view, "EnableMouse", spec.scroll == true)
    call(view, "Show")
    -- the open quest in view: the chain scrolled so its node is in the middle (clamped). Only when the open quest or
    -- the mode changed (review L5): a rebuild for the character's state (NS.envVersion) keeps where the player
    -- dragged it, and a drag under way goes on from where it is
    local off = 0
    local placedFor = tostring(spec.id) .. "|" .. tostring(spec.mode)
    local range = max(0, spec.width - spec.w)
    if spec.scroll then
      if b.placedFor == placedFor then
        off = max(0, min(range, b.off or 0))
      else
        for _, nd in ipairs(spec.nodes) do
          if nd.root then off = floor(nd.x + nd.w / 2 - spec.w / 2) end
        end
        off = max(0, min(range, off))
      end
      if b.drag then b.drag.range = range end
    end
    b.placedFor = placedFor
    b.off = off
    call(view, "SetHorizontalScroll", off)
    -- lines first (under the nodes)
    for _, s in ipairs(spec.segs) do
      local c = inkOf(s.kind)
      local a = s.kind == "back" and 0.6 or 1
      local l = nil
      if GB.LINES == "rects" then
        GB.stats.lineHow, GB.stats.lineWhy = "rects", "set to rects (/candle graph lines)"
      elseif lineProbed ~= false then
        l = lineOf(b, used.lines + 1)
      end
      if l then
        used.lines = used.lines + 1
        pcall(l.ClearAllPoints, l)
        pcall(l.SetStartPoint, l, "TOPLEFT", canvas, s.x1, -s.y1)
        pcall(l.SetEndPoint, l, "TOPLEFT", canvas, s.x2, -s.y2)
        pcall(l.SetThickness, l, 1)
        if isFn(l.SetColorTexture) then pcall(l.SetColorTexture, l, c[1], c[2], c[3], a) end
        call(l, "Show")
      else
        used.segs = used.segs + 1
        local t = segOf(b, used.segs)
        K.fill(t, c, a)
        call(t, "ClearAllPoints")
        local x, y = min(s.x1, s.x2), min(s.y1, s.y2)
        call(t, "SetPoint", "TOPLEFT", canvas, "TOPLEFT", x, -y)
        call(t, "SetSize", abs(s.x2 - s.x1) + 1, abs(s.y2 - s.y1) + 1)
        call(t, "Show")
      end
    end
    for _, d in ipairs(spec.dots) do
      used.dots = used.dots + 1
      local t = dotOf(b, used.dots)
      K.fill(t, C.link, 1)
      call(t, "ClearAllPoints")
      call(t, "SetPoint", "CENTER", canvas, "TOPLEFT", d.x, -d.y)
      call(t, "SetSize", S.dot, S.dot)
      call(t, "Show")
    end
    local byId = {}
    for _, nd in ipairs(spec.nodes) do
      used.nodes = used.nodes + 1
      local p = nodeOf(b, used.nodes)
      p.id, p.root = nd.id, nd.root == true
      byId[nd.id] = p
      call(p.b, "ClearAllPoints")
      call(p.b, "SetPoint", "TOPLEFT", canvas, "TOPLEFT", nd.x, -nd.y)
      call(p.b, "SetSize", nd.w, nd.h)
      K.fill(p.bg, nd.root and C.card or { 0.93, 0.86, 0.70 }, nd.root and 1 or 0.92)
      K.edgeColour(p.edge, nd.root and C.cardSelEdge or C.inkRule)
      local okC, col = pcall(K.colour, nd.colour)
      K.fill(p.bar, okC and isTable(col) and col or C.ink, 1)
      local tall = nd.tall == true
      if p.tall ~= tall then
        p.tall = tall
        call(p.mark.frame, "ClearAllPoints")
        call(p.name, "ClearAllPoints")
        if tall then         -- the mark in the top corner, the name under it (three lines at most)
          call(p.mark.frame, "SetPoint", "TOPLEFT", p.b, "TOPLEFT", S.bar + 2, -2)
          call(p.name, "SetPoint", "TOPLEFT", p.mark.frame, "BOTTOMLEFT", 0, -1)
          call(p.name, "SetPoint", "TOPRIGHT", p.b, "TOPRIGHT", -2, -(S.tallMark + 3))
          call(p.name, "SetMaxLines", 3)
          call(p.name, "SetJustifyV", "TOP")
        else                 -- the mark at the left, the name beside it (two lines at most)
          call(p.mark.frame, "SetPoint", "LEFT", p.b, "LEFT", S.bar + 3, 0)
          call(p.name, "SetPoint", "LEFT", p.mark.frame, "RIGHT", 3, 0)
          call(p.name, "SetPoint", "RIGHT", p.b, "RIGHT", -3, 0)
          call(p.name, "SetMaxLines", 2)
          call(p.name, "SetJustifyV", "MIDDLE")
        end
      end
      p.mark:Set(nd.mark == "progress" and "take" or nd.mark or "take", K.heldColour(nd.mark, nd.colour or "yellow"), tall and S.tallMark or S.mark)
      call(p.name, "SetHeight", math.ceil((tall and 3 or 2) * (spec.lineH or S.lineH)))
      call(p.name, "SetText", nd.name)
      K.ink(p.name, nd.root and C.gold or C.ink)
      call(p.b, "Show")
    end
    for _, lb in ipairs(spec.labels) do
      local p = byId[lb.id]
      if p then
        used.labels = used.labels + 1
        local fs = labelOf(b, used.labels)
        call(fs, "ClearAllPoints")
        call(fs, "SetPoint", "BOTTOMLEFT", p.b, "TOPLEFT", 1, 1)
        call(fs, "SetText", lb.text)
        K.ink(fs, lb.kind == "any" and C.link or C.ink)
        call(fs, "Show")
      end
    end
    -- under the picture: what the cut left out, then the chain link
    local y = spec.picH
    if spec.before > 0 or spec.after > 0 or (spec.capped or 0) > 0 then
      if spec.before > 0 then
        call(b.before, "ClearAllPoints")
        call(b.before, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, -(y + 2))
        call(b.before, "SetText", "+" .. spec.before .. " more before")
        call(b.before, "Show")
      end
      local right = spec.after > 0 and ("+" .. spec.after .. " more after") or nil
      if (spec.capped or 0) > 0 then right = (right and (right .. ", ") or "") .. spec.capped .. " not shown" end
      if right then
        call(b.after, "ClearAllPoints")
        call(b.after, "SetPoint", "TOPRIGHT", parent, "TOPLEFT", spec.w, -(y + 2))
        call(b.after, "SetText", right)
        call(b.after, "Show")
      end
      y = y + S.more
    end
    if spec.canChain or spec.mode == "chain" then
      call(b.linkFs, "ClearAllPoints")
      call(b.linkFs, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, -(y + 4))
      call(b.linkFs, "SetText", spec.mode == "chain" and "Back to this quest" or "Show the whole chain")
      call(b.link, "Show"); call(b.linkFs, "Show"); call(b.under, "Show")
      if spec.mode == "chain" and spec.scroll then
        call(b.hint, "ClearAllPoints")
        call(b.hint, "SetPoint", "TOPRIGHT", parent, "TOPLEFT", spec.w, -(y + 4))
        call(b.hint, "SetText", "drag sideways to see the rest")
        call(b.hint, "Show")
      end
    end
  end
  for i = used.nodes + 1, #b.nodes do local p = b.nodes[i] call(p.b, "Hide") p.id = nil end
  for i = used.segs + 1, #b.segs do call(b.segs[i], "Hide") end
  for i = used.lines + 1, #b.lines do call(b.lines[i], "Hide") end
  for i = used.dots + 1, #b.dots do call(b.dots[i], "Hide") end
  for i = used.labels + 1, #b.labels do call(b.labels[i], "Hide") end
  b.used = used
  if used.lines > 0 then GB.stats.lineHow, GB.stats.lineWhy = "CreateLine", nil end
  GB.stats.placed = GB.stats.placed + 1
end

-- One line of a node's name, as the game measures it (GetStringHeight of one line in the names' face), read once;
-- S.lineH when the game gives no height.
GB.metrics = { lineH = nil, how = nil }
function GB.lineHeight(b)
  local m = GB.metrics
  -- (M1-236) the small face taken late (Skin.faceEpoch): the line was read in the fall back's letters; read again
  local e = Skin().faceEpoch
  if m.faceEpoch ~= e then m.faceEpoch, m.lineH, m.how = e, nil, nil end
  if m.lineH then return m.lineH end
  local fs = b and b.probe
  if not fs and b then fs = Skin().text(b.parent, "sheetSmall", Skin().C.ink) b.probe = fs end
  call(fs, "Hide")
  call(fs, "SetWordWrap", true)
  call(fs, "SetText", "Ag\nAg\nAg")                 -- three lines: the spacing between lines is in the reading
  local ok, h = call(fs, "GetStringHeight")
  if ok and type(h) == "number" and h > 0 and h < 180 then m.lineH, m.how = h / 3, "measured"
  else m.lineH, m.how = GB.SIZE.lineH, "not measured: " .. GB.SIZE.lineH end
  return m.lineH
end

local function keyOf(id, env, w, mode)
  local v = 0
  if isFn(NS.envVersion) then
    local ok, x = pcall(NS.envVersion)
    if ok and x ~= nil then v = x end
  end
  -- the character is env.key (review L10: env.char is no field of the env)
  -- (M1-236) and the letters it was drawn in (Skin.faceEpoch): the same picture asked for again after the small
  -- face took late is built again, its nodes as tall as the new line
  return table.concat({ tostring(id), tostring(w), mode, tostring(v), tostring(env and env.side), tostring(env and env.key),
    tostring(Skin().faceEpoch) }, "|")
end

-- The block's painter: QuestSheet.block's paint(parent, id, env, w) -> height
function GB.paint(parent, id, env, w)
  GB.stats.paints = GB.stats.paints + 1
  if not isTable(parent) then return 0 end
  env = isTable(env) and env or {}
  w = floor(tonumber(w) or 300)
  local b = blockOf(parent)
  if b.modeFor ~= id then b.mode, b.modeFor = "around", id end      -- another quest: back to its neighbourhood
  local key = keyOf(id, env, w, b.mode)
  if b.key == key and b.spec then
    GB.stats.skipped = GB.stats.skipped + 1
    return b.height
  end
  b.id, b.env, b.w = id, env, w
  local lineH = GB.lineHeight(b)
  local spec = GB.plan(id, env, w, b.mode, lineH)
  spec.lineH = lineH
  GB.stats.built = GB.stats.built + 1
  b.spec = spec
  place(b, spec)
  b.key = key
  b.height = spec.height
  GB.stats.last = { id = id, mode = spec.mode, depth = spec.depth, nodes = #spec.nodes, edges = spec.edges,
    segs = #spec.segs, junctions = spec.junctions, labels = #spec.labels, width = spec.width, w = spec.w,
    height = spec.height, before = spec.before, after = spec.after, empty = spec.empty == true, scroll = spec.scroll == true }
  return spec.height
end

-- After the chain link's click: the page lays its blocks out again (the height changed). SHEET's own repaint when it
-- offers one (QuestSheet.changed), else the window's box signal, else this block alone in place.
function GB.relayout(b)
  b.key = false
  local Sh, W, St = NS.QuestSheet, NS.Window, NS.State
  if isTable(Sh) and isFn(Sh.changed) then
    if pcall(Sh.changed) then GB.stats.relayout = "QuestSheet.changed" return end
  end
  if isTable(W) and isTable(W.state) and isFn(W.state.emit) and isTable(St) and isFn(St.scopes) then
    local ok = pcall(W.state.emit, W.state, St.scopes("box"))
    if ok then GB.stats.relayout = "the window's box signal" return end
  end
  GB.stats.relayout = "in place"
  GB.paint(b.parent, b.id, b.env, b.w)
end

-- (M1-236) the small face taken late: a block that was painted draws itself again in place, with the quest, the
-- character and the width it was last given (a host may have painted it once and never again). Its height may
-- change with the line's: the quest page that stacks its blocks lays them out again in the window's own paint, which
-- comes after this and finds the block already drawn for these letters (the key above).
if isTable(NS.Skin) and isFn(NS.Skin.onSmallFace) then
  NS.Skin.onSmallFace(function()
    for _, b in pairs(blocks) do
      if b.spec and b.id ~= nil and b.w then
        local ok, err = pcall(GB.paint, b.parent, b.id, b.env, b.w)
        if not ok and isFn(NS.caught) then NS.caught("the graph, the small face taken late", err) end
      end
    end
  end)
end

---------------------------------------------------------------------------------------------------------------
-- The block on the quest page, and /candle graph
---------------------------------------------------------------------------------------------------------------

function GB.register()
  if GB.registered then return true end
  local Sh = NS.QuestSheet
  if not (isTable(Sh) and isFn(Sh.block)) then
    GB.why = "QuestSheet.block is not there: /candle graph <quest id> prints the neighbourhood"
    return false
  end
  local ok, err = pcall(Sh.block, GB.NAME, { order = GB.ORDER, title = GB.TITLE, paint = GB.paint })
  if not ok then GB.why = "QuestSheet.block refused it: " .. tostring(err) return false end
  GB.registered, GB.why = true, nil
  return true
end

function GB.statusLines()
  local s = GB.stats
  local out = {}
  out[#out + 1] = GB.registered and ("block: on the quest page (\"" .. GB.TITLE .. "\", order " .. GB.ORDER .. ")")
    or ("block: not on the quest page (" .. tostring(GB.why or "not registered") .. ")")
  out[#out + 1] = "lines: " .. tostring(s.lineHow or "none drawn yet") .. (s.lineWhy and (" (" .. s.lineWhy .. ")") or "")
    .. "; setting " .. GB.LINES
  local l = s.last
  if l then
    out[#out + 1] = "last picture: quest " .. tostring(l.id) .. ", " .. (l.empty and "nothing to draw" or (l.mode
      .. (l.mode == "around" and (", " .. tostring(l.depth) .. " step" .. (l.depth == 1 and "" or "s") .. " each way") or "")
      .. ", " .. l.nodes .. " nodes, " .. l.edges .. " edges (" .. l.segs .. " segments), " .. l.junctions .. " junctions, "
      .. l.labels .. " labels, " .. l.width .. " x " .. l.height .. " in a block " .. l.w .. " wide"
      .. ((l.before > 0 or l.after > 0) and (", cut: " .. l.before .. " before, " .. l.after .. " after") or "")
      .. (l.scroll and ", drags sideways" or "")))
  else
    out[#out + 1] = "last picture: none yet"
  end
  local pn, ps, pl, pd, pb = 0, 0, 0, 0, 0
  for _, b in pairs(blocks) do
    pb = pb + 1
    pn, ps, pl, pd = pn + #b.nodes, ps + #b.segs, pl + #b.lines, pd + #b.dots + #b.labels
  end
  out[#out + 1] = "pools: " .. pb .. " block" .. (pb == 1 and "" or "s") .. "; " .. pn .. " nodes, " .. ps .. " rects, "
    .. pl .. " lines, " .. pd .. " dots and labels"
  out[#out + 1] = "paints: " .. s.paints .. " (" .. s.built .. " built and placed, " .. s.skipped
    .. " the same quest and width: nothing placed)" .. (s.relayout and ("; the chain link repaints by " .. s.relayout) or "")
  return out
end

local function say(t) if isFn(NS.print) then pcall(NS.print, t) end end

function GB.command(rest)
  rest = tostring(rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local word, arg = rest:match("^(%S*)%s*(.-)$")
  word = (word or ""):lower()
  if word == "status" then
    for _, l in ipairs(GB.statusLines()) do say("graph " .. l) end
    return
  end
  if word == "lines" then
    arg = (arg or ""):lower()
    if arg == "rects" or arg == "auto" then
      GB.LINES = arg
      GB.resetLines()
      for _, b in pairs(blocks) do b.key = false end
      say("graph lines: " .. arg .. " (shown on the next paint of the quest box)")
    else
      say("graph lines auto | rects (now " .. GB.LINES .. ")")
    end
    return
  end
  local id = tonumber(word)
  if not id then
    say("graph <quest id>: what that quest needs and opens; graph status; graph lines auto | rects")
    return
  end
  local env = {}
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then env = e end
  end
  for _, l in ipairs(GB.describe(id, env)) do say(l) end
end

if isFn(NS.command) then
  NS.command("graph", function(rest) GB.command(rest) end,
    "<quest id> | status | lines auto|rects: what a quest needs and opens (the quest box's picture)")
end
GB.register()
