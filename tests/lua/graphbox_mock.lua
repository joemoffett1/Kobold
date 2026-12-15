-- "Needs and opens" (KoboldsCandle/GraphBox.lua, notes/graphbox.md) on the shared stand-in client with the real data:
-- a level 11 Undead in Tirisfal Glades. The block registers with QuestSheet.block when it exists (builder SHEET's;
-- stood in here) and not otherwise; /candle graph <id> prints the neighbourhood; the plan of the picture (two steps
-- each way fitted to the width, one step with "+N more" when too narrow, "all of" / "one of" labels, junction dots,
-- the whole chain wider than the block, nothing to show in one line, same-named quests tagged); the painter (pools
-- per block, a repaint with the same quest and width places nothing, hidden leftovers, rects or CreateLine, the
-- drag's OnUpdate only between press and release, clicks open through NS.Window.openQuest / open and lose no
-- error, hover through Panel.questTip without the shift-click line); the chain link and its repaint; the status.
-- Tests read what GraphBox recorded, never pixels (tools/picture.py draws them: scenes graph-*).
--   luajit tests/lua/graphbox_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function has(list, text)
  for _, l in ipairs(list or {}) do if tostring(l):find(text, 1, true) then return l end end
  return nil
end

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

-- o.sheet = true: QuestSheet.block stood in before GraphBox.lua loads; o.lines = true: frames offer CreateLine
local blocksSeen
local function boot(o)
  o = o or {}
  local S = client.defaultState()
  S.player.side, S.player.race, S.player.raceFile, S.player.raceID, S.player.level = "Horde", "Undead", "Scourge", 5, 11
  S.map, S.pos, S.zoneText = 1420, { 0.55, 0.62 }, "Tirisfal Glades"
  client.install(S)
  _G.UISpecialFrames = {}
  if o.lines then
    local CF = _G.CreateFrame
    _G.CreateFrame = function(...)
      local fr = CF(...)
      rawset(fr, "CreateLine", function(self)
        local l = { pts = {} }
        l.SetStartPoint = function(me, p, rel, x, y) me.pts[1] = { x, y } end
        l.SetEndPoint = function(me, p, rel, x, y) me.pts[2] = { x, y } end
        l.SetThickness = function(me, t) me.thick = t end
        l.SetColorTexture = function(me, r, g, b, a) me.rgba = { r, g, b, a } end
        l.ClearAllPoints = function(me) me.pts = {} end
        l.Show = function(me) me.shown = true end
        l.Hide = function(me) me.shown = false end
        return l
      end)
      return fr
    end
  end
  -- every file in .toc order; just before GraphBox.lua: o.sheet stands QuestSheet.block in, o.noSheet takes the real
  -- one away from what later files read (a partial install: SHEET's contract absent; QuestSheet.lua keeps its own)
  blocksSeen = {}
  local ok, err = pcall(client.loadAround, dir, files, "GraphBox.lua", function(NS0)
    if o.sheet then
      NS0.QuestSheet.block = function(name, def) blocksSeen[#blocksSeen + 1] = { name = name, def = def } end
    elseif o.noSheet then
      client.hide(NS0, "QuestSheet", { "block" })
    end
  end)
  check(ok, "every file loads: " .. tostring(err))
  local NS = KoboldsCandleNS
  client.login()
  return NS, NS.GraphBox
end

local function overlaps(nodes)
  local n = 0
  for i = 1, #nodes do
    for j = i + 1, #nodes do
      local a, b = nodes[i], nodes[j]
      if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then n = n + 1 end
    end
  end
  return n
end
local function byId(spec, id) for _, nd in ipairs(spec.nodes) do if nd.id == id then return nd end end end
local function shownCount(list, key)
  local n = 0
  for _, p in ipairs(list) do local fr = key and p[key] or p if fr.shown then n = n + 1 end end
  return n
end

---------------------------------------------------------------------------------------------------------------
-- 1. No QuestSheet.block: nothing registered, the text command works
---------------------------------------------------------------------------------------------------------------
do
  local NS, GB = boot({ noSheet = true })
  check(type(GB) == "table", "NS.GraphBox exists")
  check(GB.registered ~= true, "without QuestSheet.block nothing is registered")
  check(type(GB.why) == "string" and GB.why:find("/candle graph", 1, true) ~= nil, "and it says the command is the way in")
  client.chat = {}
  client.slash("graph 96899")
  check(has(client.chat, "Bandarion Keep (96899)") ~= nil, "/candle graph 96899 names the quest")
  check(has(client.chat, "Needs all of: The Cult of the Damned (96897), Remnants of War (96898)") ~= nil,
    "... what it needs, ALL of them")
  check(has(client.chat, "Opens: A Righteous Cause (96896)") ~= nil, "... what it opens")
  check(has(client.chat, "Two steps each way: 8 quests") ~= nil, "... how many two steps each way")
  client.chat = {}
  client.slash("graph 1821")
  check(has(client.chat, "Needs one of:") ~= nil, "a quest with alternatives: Needs one of")
  client.chat = {}
  client.slash("graph 375")
  check(has(client.chat, GB.EMPTY) ~= nil, "a quest with nothing: says so")
  client.chat = {}
  client.slash("graph 99999999")
  check(has(client.chat, GB.MISSING) ~= nil, "a quest not in the data: says so")
  client.chat = {}
  client.slash("graph")
  check(has(client.chat, "graph <quest id>") ~= nil, "/candle graph alone: the help line")
  client.chat = {}
  client.slash("graph status")
  check(has(client.chat, "block: not on the quest page") ~= nil, "status: not on the page, and why")
end

---------------------------------------------------------------------------------------------------------------
-- 2. The block registers with QuestSheet.block (stood in), once
---------------------------------------------------------------------------------------------------------------
do
  local NS, GB = boot({ sheet = true })
  check(#blocksSeen == 1, "registered once at load (" .. #blocksSeen .. ")")
  local b = blocksSeen[1] or { def = {} }
  check(b.name == "graph", "under the name graph")
  check(b.def.title == "Needs and opens", "titled Needs and opens")
  check(type(b.def.order) == "number", "with an order")
  check(b.def.paint == GB.paint, "painted by GraphBox.paint")
  check(GB.register() == true and #blocksSeen == 1, "a second register does nothing")
  client.chat = {}
  client.slash("graph status")
  check(has(client.chat, "block: on the quest page") ~= nil, "status: on the page")
end

---------------------------------------------------------------------------------------------------------------
-- 3. The plan of the picture
---------------------------------------------------------------------------------------------------------------
do
  local NS, GB = boot()
  local env = NS.env()
  local function axisAligned(spec)
    for _, s in ipairs(spec.segs) do if s.x1 ~= s.x2 and s.y1 ~= s.y2 then return false end end
    return #spec.segs > 0
  end
  local function inside(spec, w)
    for _, nd in ipairs(spec.nodes) do if nd.x < 0 or nd.x + nd.w > w then return false end end
    return true
  end
  -- a block 520 wide: two steps each way (five columns of 94, at least GB.SIZE.minW = 90)
  local s = GB.plan(96899, env, 520, "around", 14)
  check(s.depth == 2, "520 wide: two steps each way (" .. tostring(s.depth) .. ")")
  check(#s.nodes == 8, "8 quests (" .. #s.nodes .. ")")
  local root = byId(s, 96899)
  check(root and root.root == true, "the quest itself is marked as the open one")
  check(inside(s, 520), "every node inside the block's width")
  check(overlaps(s.nodes) == 0, "no node overlaps another")
  check(axisAligned(s), "every line straight or bent at right angles")
  local leftOf, rightOf = 0, 0
  for _, nd in ipairs(s.nodes) do
    if nd.x + nd.w <= root.x then leftOf = leftOf + 1 elseif nd.x >= root.x + root.w then rightOf = rightOf + 1 end
  end
  check(leftOf == 3 and rightOf == 4, "needs to the left (3), opens to the right (4): " .. leftOf .. ", " .. rightOf)
  local lab
  for _, l in ipairs(s.labels) do if l.id == 96899 then lab = l end end
  check(lab and lab.text == "all of" and lab.kind == "all", "an \"all of\" label on the quest that needs both")
  check(#s.dots == 0, "no junction dot for an all-of group")
  local alls = 0
  for _, sg in ipairs(s.segs) do if sg.kind == "all" then alls = alls + 1 end end
  check(alls >= 2, "the all-of lines are drawn as kind all (" .. alls .. ")")
  check(s.canChain == true, "a quest in a chain offers the whole chain")
  check(s.height > s.picH, "the link line is under the picture")
  check(GB.SIZE.minW >= 90 and s.nodeW >= GB.SIZE.minW and root.tall == false, "two steps only with nodes of 90 or more, "
    .. "the wide kind (" .. tostring(s.nodeW) .. ")")
  -- review "also to settle": the standard quest box (327 wide) would give two-step nodes of about 55: one step each
  -- way with wider nodes (the name has the node's whole width beside its mark), and the "+N more" line
  local q = GB.plan(96899, env, 327, "around", 14)
  check(q.depth == 1 and #q.nodes == 4 and q.nodeW >= 90, "327 wide: one step each way, nodes " .. tostring(q.nodeW) .. " wide")
  check(byId(q, 96899).tall == false, "327 wide: the wide kind, the mark beside the name")
  check(q.before == 1 and q.after == 3 and inside(q, 327), "327 wide: +1 more before, +3 more after, inside the block")
  -- narrower still: one step, the tall kind
  local tn = GB.plan(96899, env, 240, "around", 14)
  check(byId(tn, 96899).tall == true, "240 wide: narrow nodes are the tall kind (mark on top, three lines)")
  -- too narrow for two steps: one step each way, the rest counted on its side
  local n = GB.plan(96899, env, 240, "around", 14)
  check(n.depth == 1, "240 wide: one step each way (" .. tostring(n.depth) .. ")")
  check(#n.nodes == 4, "4 quests (" .. #n.nodes .. ")")
  check(n.before == 1 and n.after == 3, "+1 more before, +3 more after (" .. n.before .. ", " .. n.after .. ")")
  check(inside(n, 240), "inside 240")
  check(n.height == n.picH + GB.SIZE.more + GB.SIZE.link, "the \"+N more\" line and the link line under it")
  -- a wide block: two steps, nodes as wide as maxW at most, centred
  local wd = GB.plan(96899, env, 900, "around", 14)
  check(wd.depth == 2 and wd.nodeW == GB.SIZE.maxW, "900 wide: two steps, nodes " .. GB.SIZE.maxW .. " wide (" .. tostring(wd.nodeW) .. ")")
  check(byId(wd, 96899).tall == false, "wide nodes: the mark beside the name")
  check(wd.ox > 0, "and the picture centred in the block")
  -- "one of": junction dots and labels
  local a = GB.plan(1821, env, 520, "around", 14)
  check(a.junctions >= 2 and #a.dots == a.junctions, "1821: a dot per junction (" .. a.junctions .. ", " .. #a.dots .. ")")
  local ones = 0
  for _, l in ipairs(a.labels) do if l.text == "one of" and l.kind == "any" then ones = ones + 1 end end
  check(ones == a.junctions, "one \"one of\" label per junction (" .. ones .. ")")
  -- nothing before, nothing after: one line
  local e = GB.plan(375, env, 327, "around", 14)
  check(e.empty == true and e.text == GB.EMPTY, "375: the one line")
  check(e.height == GB.SIZE.line, "... one line of height")
  check(GB.plan(99999999, env, 520).text == GB.MISSING, "a quest not in the data: its own line")
  -- the whole chain: wider than the block, so it scrolls
  local c = GB.plan(437, env, 327, "chain", 14)
  check(c.mode == "chain" and #c.nodes == 11, "437's whole chain: 11 quests (" .. #c.nodes .. ")")
  check(c.scroll == true and c.width > 327, "wider than the block: it scrolls (" .. c.width .. ")")
  check(overlaps(c.nodes) == 0 and axisAligned(c), "laid out like the rest")
  -- same-named quests are told apart (Model.taggedName)
  local fg = GB.plan(365, env, 520, "around", 14)
  local n1, n2 = byId(fg, 365), byId(fg, 407)
  check(n1 and n2 and n1.name ~= n2.name, "two Fields of Grief are named apart: " .. tostring(n1 and n1.name) .. " / " .. tostring(n2 and n2.name))
  check(n1 and n1.name == NS.Model.taggedName(365, env), "... by Model.taggedName")
  -- the line height decides the node heights
  local w1, t1 = GB.heights(14)
  local w2, t2 = GB.heights(20)
  check(w2 > w1 and t2 > t1, "a taller line makes taller nodes")
end

---------------------------------------------------------------------------------------------------------------
-- 4. The painter: pools, same quest and width, clicks, hover, the chain link, the drag
---------------------------------------------------------------------------------------------------------------
do
  local NS, GB = boot()
  local env = NS.env()
  local parent = CreateFrame("Frame", nil, UIParent)
  local h = GB.paint(parent, 96899, env, 520)
  local b = GB.blocks[parent]
  check(type(b) == "table", "a block of frames for this parent")
  check(h == b.spec.height and h > 100, "paint returns the picture's height (" .. tostring(h) .. ")")
  check(GB.metrics.how ~= nil, "the line height was read or defaulted (" .. tostring(GB.metrics.how) .. ")")
  check(shownCount(b.nodes, "b") == 8, "8 node frames shown")
  check(b.used.segs > 0 and b.used.lines == 0, "lines are rects without CreateLine (" .. b.used.segs .. ")")
  check(GB.stats.lineHow == "rects", "and the status says rects (" .. tostring(GB.stats.lineHow) .. ")")
  check(b.view.scripts.OnUpdate == nil, "nothing runs every frame")
  local built, placed = GB.stats.built, GB.stats.placed
  local segsMade = #b.segs
  check(GB.paint(parent, 96899, env, 520) == h, "the same height again")
  check(GB.stats.built == built and GB.stats.placed == placed and GB.stats.skipped >= 1, "same quest and width: nothing placed")
  GB.paint(parent, 96899, env, 240)
  check(GB.stats.placed == placed + 1, "another width: placed again")
  check(#b.segs == segsMade, "the rects came from the pool (" .. #b.segs .. ")")
  check(shownCount(b.nodes, "b") == 4, "4 shown, the other node frames hidden")
  -- nothing to show: every node hidden, one line
  check(GB.paint(parent, 375, env, 520) == GB.SIZE.line, "375: one line")
  check(shownCount(b.nodes, "b") == 0 and b.view.shown == false, "... nothing of the picture shown")
  check(b.empty.shown == true and b.empty.text == GB.EMPTY, "... the line")
  -- review L11: the line is as tall as it wraps to (the game's GetStringHeight)
  rawset(b.empty, "GetStringHeight", function() return 40 end)
  GB.paint(parent, 96899, env, 520)
  check(GB.paint(parent, 375, env, 240) == 44, "L11: a line that wraps to 40: the block is 44 high")
  GB.paint(parent, 96899, env, 520)
  -- the tooltip: Panel.questTip's lines, without the shift-click line
  local shown
  local tipShow = NS.Skin.tipShow
  NS.Skin.tipShow = function(owner, lines) shown = lines end
  local nodeP
  for _, p in ipairs(b.nodes) do if p.id == 96897 then nodeP = p end end
  nodeP.b.scripts.OnEnter(nodeP.b)
  NS.Skin.tipShow = tipShow
  check(type(shown) == "table" and #shown >= 3, "hover shows the quest's lines")
  local texts = {}
  for _, l in ipairs(shown or {}) do texts[#texts + 1] = l.text end
  check(has(texts, "Click to open this quest") ~= nil, "... and what a click does")
  check(has(texts, "Shift-click") == nil, "... never the list's shift-click line")
  -- a click opens the quest: NS.Window.openQuest when there, else NS.Window.open
  local opened = {}
  local W = NS.Window
  local oldOpen = W.open
  W.open = function(id) opened[#opened + 1] = "open:" .. id end
  W.openQuest = nil
  nodeP.b.scripts.OnClick(nodeP.b, "LeftButton")
  check(opened[1] == "open:96897", "a click opens it through Window.open (" .. tostring(opened[1]) .. ")")
  W.openQuest = function(id) opened[#opened + 1] = "openQuest:" .. id end
  nodeP.b.scripts.OnClick(nodeP.b, "LeftButton")
  check(opened[2] == "openQuest:96897", "... through Window.openQuest when it exists")
  local rootP
  for _, p in ipairs(b.nodes) do if p.id == 96899 then rootP = p end end
  rootP.b.scripts.OnClick(rootP.b, "LeftButton")
  check(#opened == 2, "the open quest's own node opens nothing")
  W.openQuest = function() error("boom") end
  local okC = pcall(nodeP.b.scripts.OnClick, nodeP.b, "LeftButton")
  local said = KoboldsCandleDB and KoboldsCandleDB.collect and KoboldsCandleDB.collect.said
  local errs = said and said["(errors)"]
  check(okC and errs and has(errs.lines, "boom") ~= nil, "a failing click is caught and kept, never lost")
  W.openQuest, W.open = nil, oldOpen
  -- the chain link: the page lays out again (SHEET's QuestSheet.changed when there)
  local asked = 0
  NS.QuestSheet.changed = function() asked = asked + 1; GB.paint(parent, 96899, env, 520) end
  check(b.linkFs.text == "Show the whole chain", "the link reads Show the whole chain")
  b.link.scripts.OnClick(b.link, "LeftButton")
  check(asked == 1 and GB.stats.relayout == "QuestSheet.changed", "the page is asked to lay out again")
  check(b.spec.mode == "chain" and b.linkFs.text == "Back to this quest", "the whole chain, and the way back")
  check(b.hint.shown == true, "a chain wider than the block says it drags")
  check(b.view.mouse ~= false, "the picture takes the mouse to be dragged")
  -- the drag: an OnUpdate only between the press and the release
  local cx = 500
  _G.GetCursorPosition = function() return cx, 300 end
  local scrolled
  rawset(b.view, "SetHorizontalScroll", function(_, v) scrolled = v end)
  local off0 = b.off
  b.view.scripts.OnMouseDown(b.view, "LeftButton")
  check(type(b.view.scripts.OnUpdate) == "function", "pressed: the drag follows the cursor")
  cx = 440
  b.view.scripts.OnUpdate(b.view, 0.02)
  check(b.off == math.min(off0 + 60, b.spec.width - b.spec.w) and scrolled == b.off, "dragged 60 left: the chain moved 60 (" .. tostring(b.off) .. ")")
  cx = 5000
  b.view.scripts.OnUpdate(b.view, 0.02)
  check(b.off == 0, "never past the start")
  b.view.scripts.OnMouseUp(b.view, "LeftButton")
  check(b.view.scripts.OnUpdate == nil, "released: nothing runs every frame")
  -- review L3: the chain is dragged from a node too; a press that moved is a drag, a still press is the click
  local pn
  for _, p in ipairs(b.nodes) do if p.id and not p.root and p.b.shown ~= false then pn = p break end end
  local opened3 = {}
  local oldOpen3 = W.open
  W.open = function(id) opened3[#opened3 + 1] = id end
  cx = 500
  local offA = b.off
  pn.b.scripts.OnMouseDown(pn.b, "LeftButton")
  check(type(b.view.scripts.OnUpdate) == "function", "L3: a press on a node starts the drag")
  cx = 470
  b.view.scripts.OnUpdate(b.view, 0.02)
  pn.b.scripts.OnMouseUp(pn.b, "LeftButton")
  pn.b.scripts.OnClick(pn.b, "LeftButton")
  check(b.off == math.min(offA + 30, b.spec.width - b.spec.w) and #opened3 == 0 and b.view.scripts.OnUpdate == nil,
    "L3: dragged 30 from a node: the chain moved, nothing opened (" .. tostring(b.off) .. ")")
  pn.b.scripts.OnMouseDown(pn.b, "LeftButton")
  pn.b.scripts.OnMouseUp(pn.b, "LeftButton")
  pn.b.scripts.OnClick(pn.b, "LeftButton")
  check(opened3[1] == pn.id, "L3: a still press on a node is the click: it opens (" .. tostring(opened3[1]) .. ")")
  W.open = oldOpen3
  -- review L5: a rebuild for the character's state keeps where the chain was dragged (no recentre)
  local offKeep = b.off
  local built5 = GB.stats.built
  if NS.Game and NS.Game.changed then NS.Game.changed() end
  GB.paint(parent, 96899, env, 520)
  check(GB.stats.built == built5 + 1 and b.off == offKeep and b.spec.mode == "chain", "L5: a new env version rebuilds, the drag "
    .. "position kept (" .. tostring(b.off) .. " of " .. tostring(offKeep) .. ")")
  cx = 500
  b.view.scripts.OnMouseDown(b.view, "LeftButton")
  if NS.Game and NS.Game.changed then NS.Game.changed() end
  GB.paint(parent, 96899, env, 520)
  check(b.drag and b.off == offKeep, "L5: under an active drag: no jump")
  b.view.scripts.OnMouseUp(b.view, "LeftButton")
  -- review L10: the repaint key follows the character (env.key)
  local env2 = {}
  for k, v in pairs(env) do env2[k] = v end
  env2.key = "Someone-Else"
  local built10 = GB.stats.built
  GB.paint(parent, 96899, env2, 520)
  check(GB.stats.built == built10 + 1, "L10: another character (env.key): built again")
  GB.paint(parent, 96899, env, 520)
  -- back: the same quest goes back to its neighbourhood; another quest always starts there
  b.link.scripts.OnClick(b.link, "LeftButton")
  check(b.spec.mode == "around", "Back to this quest")
  b.link.scripts.OnClick(b.link, "LeftButton")
  GB.paint(parent, 1821, env, 520)
  check(b.spec.mode == "around", "another quest opens on its neighbourhood")
  NS.QuestSheet.changed = nil
  -- without QuestSheet.changed and without the window's state: the block repaints in place
  local st = W.state
  W.state = nil
  b.link.scripts.OnClick(b.link, "LeftButton")
  check(GB.stats.relayout == "in place" and b.spec.mode == "chain", "no page signal: painted in place")
  W.state = st
  -- two blocks keep their own pools
  local other = CreateFrame("Frame", nil, UIParent)
  GB.paint(other, 96899, env, 520)
  check(GB.blocks[other] ~= b and #GB.blocks[other].nodes == 8, "a second block has its own frames")
  client.chat = {}
  client.slash("graph status")
  check(has(client.chat, "lines: rects") ~= nil, "status: how lines are drawn")
  check(has(client.chat, "last picture: quest 96899") ~= nil, "status: the last picture")
  check(has(client.chat, "pools: 2 blocks") ~= nil, "status: the pools")
  check(has(client.chat, "the same quest and width: nothing placed") ~= nil, "status: the paints")
end

---------------------------------------------------------------------------------------------------------------
-- 5. CreateLine when the client has it; "rects" when set
---------------------------------------------------------------------------------------------------------------
do
  local NS, GB = boot({ lines = true })
  local env = NS.env()
  GB.resetLines()
  local parent = CreateFrame("Frame", nil, UIParent)
  GB.paint(parent, 96899, env, 520)
  local b = GB.blocks[parent]
  check(GB.stats.lineHow == "CreateLine", "a client with CreateLine: lines (" .. tostring(GB.stats.lineHow) .. ")")
  check(b.used.lines == #b.spec.segs and b.used.segs == 0, "every segment a line (" .. b.used.lines .. ")")
  local l = b.lines[1]
  check(l and l.pts[1] and l.pts[2] and l.thick == 1, "a line has both ends and is 1 thick")
  client.chat = {}
  client.slash("graph lines rects")
  GB.paint(parent, 96899, env, 520)
  check(GB.stats.lineHow == "rects" and b.used.segs == #b.spec.segs and b.used.lines == 0, "set to rects: rects")
  check(l.shown == false, "... and the lines hidden")
  client.slash("graph lines auto")
  GB.paint(parent, 96899, env, 520)
  check(GB.stats.lineHow == "CreateLine", "back to auto: lines again")
end

io.stdout:write(string.format("graphbox_mock: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
