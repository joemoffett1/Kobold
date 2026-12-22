-- Kobold's Candle: the wiki pages and the Browse tree as a view of Candle's window (slice S07 of the one-window plan,
-- ticket M1-066, 2026-12-13; notes/hub-wiki-view.md). DRAWING: the game only through type() checks and pcall, as the
-- kit (Skin.lua) does. The contract is in notes/hub.md, "The wiki view and the facade":
--
--   NS.WikiView.register() -> true once the view is registered with the window:
--                             NS.Window.view{ key = "wiki" (NS.Hub.WIKI_VIEW), title = "Compendium", bar = false,
--                                             build, layout, paint, onShow, onHide }
--                             Asked again: true, and nothing is registered twice.
--   NS.WikiView.registered    true after that
--   NS.WikiView.page          the WikiPage component (nil until the view is first built)
--   NS.WikiView.view          { shown, page, tree, treeShown, treeFirst, treeVisible, treeMax, shut, noTree, crumbs,
--                               back, forward }   what the last paint drew (the fields the Compendium's tests read)
--   NS.WikiView.built         the view's frames: { frame, tree, strip, host, page, ... }
--   NS.WikiView.repaint(why)  Wiki's news ("page", "refresh", "tab", "tree") while the view is shown: the page and the
--                             tree drawn again. Called by the Compendium's own listener on Wiki's news (the facade,
--                             Compendium.lua): THIS FILE LISTENS TO NOTHING. -> true when it drew
--   NS.WikiView.shown()       the window shown on this view
--   NS.WikiView.itemArrived() an item's data arrived: the page laid out again a moment later (one for many)
--   NS.WikiView.scrollTree(rows) / treeVisible() / chooseGlyphs()     as the Compendium's own
--
-- Registered LATE: this file does NOT call NS.Window.view at load. Hub.lua calls NS.WikiView.register() from
-- Hub.set(true), from a starter (NS.onStart) when the setting is on, and again just before it shows the wiki view,
-- until register() has answered true once. With the hub off, Win.views() and the old bar are exactly as today: a
-- registered view gets a chip in the old top bar and cannot be taken out again (tests/lua/wavec_mock.lua holds the
-- views to "zone,all,level,search"). bar = false (a seam of S01a's: such a view gets no chip) keeps the chip away.
--
-- This view only paints. Hub.lua's ONE listener switches the window to it (and away from it); its onHide pushes
-- nothing on the history. The page's own machinery runs as in the Compendium's frame: WikiPage's OnUpdate pump (its
-- frame is the page's, shown only while this view shows), its wheel, its links (Wiki.open, followed by the hub's
-- listener), the small maps (WikiMap.thumb). Back to a page from the map keeps its scroll: the same history entry
-- shown again is drawn with WikiPage's keep (its scroll and its lists' state), another entry starts at the top.
-- The tree: 200 wide, "Home" its first line (Wiki.SECTIONS), shut to a 26 strip; only the map has no tree
-- (hub-a-spec.md part 6). Escape and the window's opening and closing are not here (slice S01b).
--
-- Loaded after WikiPage.lua and Window.lua. NOT SEEN IN GAME.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WikiView = NS.WikiView or {}
NS.WikiView = WikiView

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function W() return NS.Wiki end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

WikiView.KEY = "wiki"
WikiView.TITLE = "Compendium"
WikiView.ORDER = 500           -- after every view of today's bar (it has no chip: bar = false)
WikiView.SIZE = { tree = 200, shut = 26, row = 20, treeTop = 28, wheelRows = 3 }
-- Full Book keeps Browse on Home.
WikiView.NO_TREE = { hub = true }
WikiView.registered = WikiView.registered == true
WikiView.page = WikiView.page
WikiView.view = WikiView.view or {}
WikiView.log = { builds = 0, paints = 0, repaints = 0, shows = 0, hides = 0, skipped = 0, late = 0, drawn = 0, last = "none yet" }

local b = nil                  -- the built view (frames); WikiView.built
local size = { w = 0, h = 0 }  -- the view frame's size, from the window's layout
local treeFirst, keepCur = 0, true
local shownEntry = nil         -- the history entry the page last drew: shown again, it keeps its scroll

local function hubKind() return isTable(NS.Hub) and NS.Hub.KIND or "hub" end
local function current()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.current)) then return nil end
  local ok, e = pcall(Wk.current)
  return ok and isTable(e) and e or nil
end
local function sameEntry(a, b2)
  return isTable(a) and isTable(b2) and a.kind == b2.kind and a.id == b2.id and a.variant == b2.variant
    and a.tab == b2.tab
end

local function tip(owner, lines) pcall(K().tipShow, owner, lines) end
local function untip() pcall(K().tipHide) end
local function hover(btn, lines)
  if isTable(btn) and isFn(btn.HookScript) then
    pcall(btn.HookScript, btn, "OnEnter", function(me) tip(me, lines) end)
    pcall(btn.HookScript, btn, "OnLeave", function() untip() end)
  end
end

-- the Compendium's "Map": the facade's Comp.map, which is Hub.go("hub") with the hub on
local function goMap()
  local Cp = NS.Compendium
  if isTable(Cp) and isFn(Cp.map) then return Cp.map() end
  local H = NS.Hub
  if isTable(H) and isFn(H.go) then return H.go(hubKind()) end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- Building (the Browse tree as the Compendium's frame draws it, lifted; the page by WikiPage.create)
---------------------------------------------------------------------------------------------------------------

local function build(parent)
  local Sk, C, Z = K(), K().MIDNIGHT, WikiView.SIZE
  local o = { rows = {} }
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  call(f, "SetClipsChildren", true)
  call(Sk.rect(f, C.hubWin, "BACKGROUND", -8), "SetAllPoints", f)
  -- the tree
  local tree = CreateFrame("Frame", nil, f)
  o.tree = tree
  call(tree, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(tree, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(tree, "SetWidth", Z.tree)
  call(tree, "SetClipsChildren", true)
  call(Sk.rect(tree, C.hubShade, "BACKGROUND"), "SetAllPoints", tree)
  local tEdge = Sk.rect(tree, C.hubLine2, "BORDER")
  call(tEdge, "SetPoint", "TOPRIGHT", tree, "TOPRIGHT", 0, 0)
  call(tEdge, "SetPoint", "BOTTOMRIGHT", tree, "BOTTOMRIGHT", 0, 0)
  call(tEdge, "SetWidth", 1)
  local header = Sk.rect(tree, C.hubPanel, "BACKGROUND", 1)
  call(header, "SetPoint", "TOPLEFT", tree, "TOPLEFT")
  call(header, "SetSize", Z.tree - 1, Z.treeTop)
  o.treeHead = Sk.text(tree, "wkTreeHead", C.hubGold)
  call(o.treeHead, "SetText", "BROWSE")
  call(o.treeHead, "SetPoint", "TOPLEFT", tree, "TOPLEFT", 10, -10)
  o.shutB, o.shutFs = Sk.link(tree, "wkTree", C.hubDim, function() W().setTreeShut(true) end)
  call(o.shutFs, "SetText", NS.WikiPage.glyph("shut"))
  call(o.shutFs, "SetPoint", "TOPRIGHT", tree, "TOPRIGHT", -10, -7)
  hover(o.shutB, { { text = "Hide the side bar" } })
  local tb = CreateFrame("Frame", nil, tree)
  o.treeBody = tb
  call(tb, "SetPoint", "TOPLEFT", tree, "TOPLEFT", 0, -Z.treeTop)
  call(tb, "SetPoint", "BOTTOMRIGHT", tree, "BOTTOMRIGHT", -1, 0)
  call(tb, "SetClipsChildren", true)
  call(tb, "EnableMouseWheel", true)
  if isFn(tb.SetScript) then
    tb:SetScript("OnMouseWheel", function(_, d)
      local ok, err = pcall(WikiView.scrollTree, -(tonumber(d) or 0) * Z.wheelRows)
      if not ok then caught("the wiki view's tree wheel", err) end
    end)
  end
  o.treeTrack = Sk.rect(tb, C.hubLine2, "ARTWORK")
  o.treeThumb = Sk.rect(tb, C.hubDim, "OVERLAY", nil, 0.6)
  -- the strip the tree folds into: one button, all of it
  local strip = CreateFrame("Button", nil, f)
  o.strip = strip
  call(strip, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(strip, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(strip, "SetWidth", Z.shut)
  call(Sk.rect(strip, C.hubShade, "BACKGROUND"), "SetAllPoints", strip)
  local sEdge = Sk.rect(strip, C.hubLine2, "BORDER")
  call(sEdge, "SetPoint", "TOPRIGHT", strip, "TOPRIGHT", 0, 0)
  call(sEdge, "SetPoint", "BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
  call(sEdge, "SetWidth", 1)
  o.stripFs = Sk.text(strip, "wkTree", C.hubDim)
  call(o.stripFs, "SetText", NS.WikiPage.glyph("open"))
  call(o.stripFs, "SetPoint", "TOP", strip, "TOP", 0, -7)
  call(strip, "EnableMouse", true)
  if isFn(strip.RegisterForClicks) then pcall(strip.RegisterForClicks, strip, "LeftButtonUp") end
  if isFn(strip.SetScript) then strip:SetScript("OnClick", function() W().setTreeShut(false) end) end
  hover(strip, { { text = "Show the side bar" } })
  call(strip, "Hide")
  -- the page
  local host = CreateFrame("Frame", nil, f)
  o.host = host
  call(host, "SetPoint", "TOPLEFT", tree, "TOPRIGHT", 0, 0)
  call(host, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(host, "SetClipsChildren", true)
  o.page = NS.WikiPage.create(host)
  -- a hidden measure for the glyphs (WikiPage.chooseGlyphs, once, at the first paint)
  o.glyphFs = Sk.text(f, "wkCrumb", C.hubText)
  call(o.glyphFs, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(o.glyphFs, "SetAlpha", 0)
  b = o
  WikiView.built = o
  WikiView.page = o.page
  WikiView.log.builds = WikiView.log.builds + 1
  return f
end

---------------------------------------------------------------------------------------------------------------
-- The tree
---------------------------------------------------------------------------------------------------------------

local function treeRow(i)
  local r = b.rows[i]
  if r then return r end
  local Sk, C, Z = K(), K().MIDNIGHT, WikiView.SIZE
  r = {}
  local btn = CreateFrame("Button", nil, b.treeBody)
  r.b = btn
  call(btn, "SetHeight", Z.row)
  r.sel = Sk.rect(btn, C.hubPanel2, "BACKGROUND")
  call(r.sel, "SetAllPoints", btn)
  r.bar = Sk.rect(btn, C.hubGold, "BORDER")
  call(r.bar, "SetPoint", "TOPLEFT", btn, "TOPLEFT", 0, 0)
  call(r.bar, "SetPoint", "BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
  call(r.bar, "SetWidth", 2)
  local hl = btn:CreateTexture(nil, "HIGHLIGHT")
  call(hl, "SetAllPoints", btn)
  Sk.fill(hl, C.hubGold, 0.08)
  r.mark = Sk.text(btn, "wkTree", C.hubFaint)
  r.fs = Sk.text(btn, "wkTree", C.hubDim)
  call(btn, "EnableMouse", true)
  if isFn(btn.RegisterForClicks) then pcall(btn.RegisterForClicks, btn, "LeftButtonUp") end
  if isFn(btn.SetScript) then
    btn:SetScript("OnClick", function()
      local row = r.row
      if not row then return end
      local ok, err = pcall(function()
        if row.action == "map" then goMap() return end
        if row.kind == "level" or row.kind == "offers" then NS.WikiHome.openLevel(row.id) return end
        -- a section already shown: the click folds or unfolds it; else it opens the section's page
        if row.depth == 0 and row.cur and row.hasKids then W().toggleSection(row.key) return end
        if row.kind then W().open(row.kind, row.id, row.variant) end
      end)
      if not ok then caught("the wiki view's tree", err) end
    end)
  end
  -- the + / - in front of a section with lines: a click on it only folds or unfolds
  r.markB = CreateFrame("Button", nil, btn)
  call(r.markB, "SetSize", 14, Z.row)
  call(r.markB, "EnableMouse", true)
  if isFn(r.markB.RegisterForClicks) then pcall(r.markB.RegisterForClicks, r.markB, "LeftButtonUp") end
  if isFn(r.markB.SetScript) then
    r.markB:SetScript("OnClick", function() if r.row and r.row.hasKids then W().toggleSection(r.row.key) end end)
  end
  b.rows[i] = r
  return r
end

-- the rows the tree shows at once: the view's height less the tree's heading
function WikiView.treeVisible()
  local Z = WikiView.SIZE
  local h = size.h > 0 and size.h or 600
  return max(1, floor((h - Z.treeTop - 4) / Z.row))
end

-- the tree for the entry shown; noTree: the map has none
local function paintTree(noTree)
  local Sk, C, Z = K(), K().MIDNIGHT, WikiView.SIZE
  local V = WikiView.view
  local t = W().tree()
  local e = current()
  if NS.WikiHome then t.rows = NS.WikiHome.browse(t.rows, e and e.kind == "home") end
  if NS.Hub and NS.Hub.liveMap and not NS.Hub.liveMap() then
    for i = #t.rows, 1, -1 do
      if t.rows[i].action == "map" then table.remove(t.rows, i) end
    end
  end
  local shut = t.shut == true
  call(b.tree, (noTree or shut) and "Hide" or "Show")
  call(b.strip, (shut and not noTree) and "Show" or "Hide")
  V.shut, V.noTree = shut, noTree == true
  if noTree then
    V.tree, V.treeShown, V.treeFirst, V.treeVisible, V.treeMax = {}, 0, treeFirst, 0, 0
    return
  end
  local drawn = {}
  local n = #t.rows
  local visible = WikiView.treeVisible()
  local maxFirst = max(0, n - visible)
  local curI
  for i, row in ipairs(t.rows) do if row.cur then curI = i end end
  if keepCur and curI then
    if curI <= treeFirst then treeFirst = curI - 1
    elseif curI > treeFirst + visible then treeFirst = curI - visible end
  end
  keepCur = false
  treeFirst = max(0, min(maxFirst, treeFirst))
  local shownRows = 0
  for i, row in ipairs(t.rows) do
    local r = treeRow(i)
    r.row = row
    local x = 10 + row.depth * 13
    local y = 2 + (i - 1 - treeFirst) * Z.row
    local inView = i > treeFirst and i <= treeFirst + visible
    call(r.b, "ClearAllPoints")
    call(r.b, "SetPoint", "TOPLEFT", b.treeBody, "TOPLEFT", 0, -y)
    call(r.b, "SetPoint", "TOPRIGHT", b.treeBody, "TOPRIGHT", -4, -y)
    call(r.mark, "ClearAllPoints")
    call(r.mark, "SetPoint", "LEFT", r.b, "LEFT", x, 0)
    call(r.mark, "SetText", row.hasKids and (row.open and "-" or "+") or "")
    call(r.markB, "ClearAllPoints")
    call(r.markB, "SetPoint", "LEFT", r.b, "LEFT", x - 3, 0)
    call(r.markB, row.hasKids and "Show" or "Hide")
    call(r.fs, "ClearAllPoints")
    call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", x + 12, 0)
    -- (M1-236) 3 from the row's edge (6; the row itself ends 4 from the tree's): the small face is wider, and the
    -- leaf "Recipe: Brilliant Smallfish" was newly cut by 2
    call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -3, 0)
    call(r.fs, "SetText", row.title)
    Sk.ink(r.fs, row.cur and C.hubGold or C.hubDim)
    call(r.sel, row.cur and "Show" or "Hide")
    call(r.bar, row.cur and "Show" or "Hide")
    call(r.b, inView and "Show" or "Hide")
    if inView then shownRows = shownRows + 1 end
    drawn[#drawn + 1] = { title = row.title, depth = row.depth, cur = row.cur == true, open = row.open == true,
      hasKids = row.hasKids == true, key = row.key, shown = inView, action = row.action }
  end
  for i = #t.rows + 1, #b.rows do call(b.rows[i].b, "Hide") end
  local viewH = visible * Z.row
  if maxFirst > 0 and viewH > 0 then
    local th = max(16, floor(viewH * visible / n))
    local ty = floor((viewH - th) * treeFirst / maxFirst)
    call(b.treeTrack, "ClearAllPoints")
    call(b.treeTrack, "SetPoint", "TOPRIGHT", b.treeBody, "TOPRIGHT", -1, -2)
    call(b.treeTrack, "SetSize", 2, viewH)
    call(b.treeTrack, "Show")
    call(b.treeThumb, "ClearAllPoints")
    call(b.treeThumb, "SetPoint", "TOPRIGHT", b.treeBody, "TOPRIGHT", -1, -(2 + ty))
    call(b.treeThumb, "SetSize", 2, th)
    call(b.treeThumb, "Show")
  else
    call(b.treeTrack, "Hide")
    call(b.treeThumb, "Hide")
  end
  call(b.shutFs, "SetText", NS.WikiPage.glyph("shut"))
  call(b.stripFs, "SetText", NS.WikiPage.glyph("open"))
  V.tree = drawn
  V.treeFirst, V.treeVisible, V.treeMax, V.treeShown = treeFirst, visible, maxFirst, shownRows
end

---------------------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------------------

-- the glyphs › « » · measured once in the faces they are drawn in (as the Compendium's frame does)
local GLYPH_ROLE = { sep = "wkCrumb", shut = "wkTree", open = "wkTree", dot = "pgFact", times = "pgBoxValue" }
function WikiView.chooseGlyphs()
  local WP = NS.WikiPage
  if not b or WP.glyphsChosen or not b.glyphFs then return false end
  local Sk, fs = K(), b.glyphFs
  WP.chooseGlyphs(function(name, text)
    Sk.font(fs, GLYPH_ROLE[name] or "wkCrumb")
    call(fs, "SetText", text)
    local ok, w = call(fs, "GetStringWidth")
    call(fs, "SetText", "")
    return ok and w or nil
  end)
  return true
end

-- the words the facade hands on as Comp.view: the crumbs' texts, back and forward as the hub lights them
function WikiView.fill()
  local V = WikiView.view
  local Wk, H = W(), NS.Hub
  local texts = {}
  if isTable(Wk) and isFn(Wk.breadcrumb) then
    local ok, list = pcall(Wk.breadcrumb)
    if ok and isTable(list) then for _, c in ipairs(list) do texts[#texts + 1] = c.text end end
  end
  V.crumbs = texts
  if isTable(H) and isFn(H.canBack) then V.back, V.forward = H.canBack() == true, H.canForward() == true
  elseif isTable(Wk) then V.back, V.forward = Wk.canBack() == true, Wk.canForward() == true end
  V.page = b and (b.redesignActive and b.redesign.view or b.page.view) or nil
  return V
end

-- mode: "page" (another entry), "refresh" (its data filled in), "tab", "tree" (folded or opened), "layout" (a new
-- size), "state" (the window's own paint: State's news). The page is shown afresh only for another history entry;
-- the same entry with a new model (data filled in, Back from the map) keeps its scroll.
local itemLate = false     -- an item's data came in while the view was hidden: the next render lays the page out
local function render(mode)
  if not b then return false end
  local e = current()
  if e and e.kind == hubKind() then                 -- the map's entry: the hub's listener puts the map up
    WikiView.log.skipped = WikiView.log.skipped + 1
    return false
  end
  WikiView.chooseGlyphs()
  local visit = W().visit and W().visit()
  if visit ~= b.visit then
    b.visit = visit
    if visit and visit.treeFirst then treeFirst, keepCur = visit.treeFirst, false
    else keepCur = true end
  elseif mode == "page" then keepCur = true end
  local Z = WikiView.SIZE
  local modern = NS.Redesign and NS.Redesign.handles(e)
  local started,sample
  if modern and NS.Redesign.beginTiming then started,sample=NS.Redesign.beginTiming(e.kind,visit) end
  local noTree = modern or e == nil or WikiView.NO_TREE[e.kind] == true
  paintTree(noTree)
  local treeW = noTree and 0 or (WikiView.view.shut and Z.shut or Z.tree)
  call(b.host, "ClearAllPoints")
  if noTree then call(b.host, "SetPoint", "TOPLEFT", b.frame, "TOPLEFT", 0, 0)
  else call(b.host, "SetPoint", "TOPLEFT", WikiView.view.shut and b.strip or b.tree, "TOPRIGHT", 0, 0) end
  call(b.host, "SetPoint", "BOTTOMRIGHT", b.frame, "BOTTOMRIGHT", 0, 0)
  local pw, ph = max(1, floor(size.w - treeW + 0.5)), max(1, floor(size.h + 0.5))
  -- Even on the same visit, a character update can change the zone,
  -- available packs or offer summary. Reuse the sliced counts.
  if e and e.kind == "home" and (mode == "state" or mode == "page") then W().rebuild() end
  -- The selected stack's shortfall follows the window's bag update.
  if e and mode == "state" and (e.kind == "writs" or e.kind == "crate") then
    local picks = W().picks()
    if picks.tradeTab == "crates" and picks.crate then W().rebuild() end
  end
  local m = W().model()
  local page = b.page
  page.kind = e and e.kind
  b.redesignActive = false
  if modern and m then
    local ok, result = pcall(function()
      local model = NS.Redesign.build(e, m, pw, ph)
      if not model then return false end
      if not b.redesign then
        b.redesign = NS.CompendiumShell.create(b.host, NS.Redesign.activate)
        -- A hidden original page loses its OnUpdate. Keep incremental wiki work alive.
        call(b.redesign.frame, "HookScript", "OnUpdate", function(_, elapsed)
          if b.redesignActive and W().work() then NS.WikiPage.pump(b.redesign, elapsed) end
        end)
      end
      b.redesign:Layout(pw, ph, true)
      b.redesign:Show(model)
      return true
    end)
    if not ok then caught("the redesigned Compendium", result) end
    b.redesignActive = ok and result or false
  end
  if b.redesignActive then
    call(page.frame, "Hide")
    WikiView.log.drawn = WikiView.log.drawn + 1
  elseif b.redesign then
    b.redesign:Hide()
    call(page.frame, "Show")
  end
  if not b.redesignActive and m ~= nil and m ~= page.model then
    page.w, page.h = pw, ph
    page:Show(m, sameEntry(e, shownEntry))
    WikiView.log.drawn = WikiView.log.drawn + 1
  elseif not b.redesignActive and m ~= nil and (itemLate or page.w ~= pw or page.h ~= ph or page.faceEpoch ~= K().faceEpoch) then
    -- folded tree, new size, a late icon: the page keeps its scroll. (M1-236) And the small face taken late since
    -- the page's last layout (Skin.faceEpoch): the same model at the same size, in other letters
    page:Layout(pw, ph)
    if itemLate then WikiView.log.late = WikiView.log.late + 1 end
  end
  itemLate = false
  shownEntry = e
  WikiView.view.shown = true
  WikiView.fill()
  WikiView.log.paints = WikiView.log.paints + 1
  if started and b.redesignActive then NS.Redesign.endTiming(started,sample,W().work()) end
  WikiView.log.last = tostring(mode) .. " " .. tostring(e and e.kind) .. " " .. tostring(e and e.id)
  return true
end

local function safeRender(mode)
  local ok, res = pcall(render, mode)
  if not ok then caught("the wiki view", res) return false end
  return res
end

-- the window shown, on this view, its frame built
function WikiView.shown()
  if not b then return false end
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.frame)) then return false end
  local okF, f = pcall(Win.frame)
  if not okF or f == nil then return false end
  local okS, on = call(f, "IsShown")
  if not (okS and on == true) then return false end
  local okV, vs = call(b.frame, "IsShown")
  if not (okV and vs == true) then return false end
  if isFn(Win.currentView) then
    local okC, cur = pcall(Win.currentView)
    if okC and isTable(cur) and cur.key ~= WikiView.KEY then return false end
  end
  return true
end

-- Wiki's news, handed on by the Compendium's own listener (the facade): drawn only while this view is shown; a
-- page asked for while the window shows the map is drawn when the hub's listener shows this view.
function WikiView.repaint(why)
  WikiView.log.repaints = WikiView.log.repaints + 1
  if not WikiView.shown() then return false end
  if why == "page" then return safeRender("page") end
  if why == "tree" then return safeRender("tree") end
  return safeRender(why == "tab" and "tab" or "refresh")
end

function WikiView.scrollTree(rows)
  if not b then return false end
  treeFirst = treeFirst + (tonumber(rows) or 0)
  local e = current()
  local ok, err = pcall(paintTree, e == nil or WikiView.NO_TREE[e.kind] == true)
  if not ok then caught("the wiki view's tree", err) return false end
  return true
end

-- an item the client had not loaded has arrived: one layout of the page in place a moment later
local itemPending
function WikiView.itemArrived()
  if not b then return false end
  if not WikiView.shown() then itemLate = true return false end   -- review of S07, SF2: laid out at the next render
  local model = b.redesignActive and b.redesign.model or b.page.model
  if itemPending and itemPending == model then return false end
  local T = rawget(_G, "C_Timer")
  local function run()
    if itemPending == model then itemPending = nil end
    if not b then return end
    if b.redesignActive then
      if b.redesign.model == model and WikiView.shown() then safeRender("icons") end
      return
    end
    if b.page.model ~= model then return end
    if b and WikiView.shown() then
      local ok, err = pcall(b.page.Layout, b.page)
      if not ok then caught("the wiki view's icons", err) end
    end
  end
  if isTable(T) and isFn(T.After) then
    itemPending = model
    if not pcall(T.After, 0.2, run) then run() end
  else
    run()
  end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The view's own calls (Window.lua's host)
---------------------------------------------------------------------------------------------------------------

local function layout(frame, w, h, paintingNext)
  size.w, size.h = tonumber(w) or size.w, tonumber(h) or size.h
  -- The window immediately calls paint with the new dimensions. Building
  -- a complete redesigned page here would draw all its widgets twice.
  if paintingNext and NS.Redesign and NS.Redesign.handles(current()) then return true end
  return safeRender("layout")
end

local function paint(frame, scopes, env)
  return safeRender("state")
end

local function onShow(frame)
  WikiView.log.shows = WikiView.log.shows + 1
  keepCur = true
  -- the old Compendium frame never shows beside the window (the facade hides it when it was open)
  local Cp = NS.Compendium
  if isTable(Cp) and isFn(Cp.hideOld) then pcall(Cp.hideOld) end
end

-- the view hidden (another view, the window closed): nothing is put on the history. Its tooltip goes.
local function onHide(frame)
  WikiView.log.hides = WikiView.log.hides + 1
  WikiView.view.shown = false
  local rail = b and b.page.indexRail
  if rail and rail.results then
    rail.leave()
    -- Temporary views keep the same visit. Rebuild on return to bind the
    -- controls again and apply any draft saved by leave().
    if b.visit == W().visit() then W().rebuild() end
  end
  untip()
end

function WikiView.register()
  if WikiView.registered then return true end
  local Win = NS.Window
  if not (isTable(Win) and Win.view ~= nil) then return false end
  if not (isTable(NS.WikiPage) and isFn(NS.WikiPage.create) and isTable(W())) then return false end
  local ok, res = pcall(Win.view, { key = WikiView.KEY, title = WikiView.TITLE, order = WikiView.ORDER, bar = false,
    build = build, layout = layout, paint = paint, onShow = onShow, onHide = onHide })
  if not ok then caught("the wiki view (registering)", res) return false end
  if res == true and W().beforeLeave then
    W().beforeLeave(function(visit)
      if b and not b.redesignActive and visit == b.visit and WikiView.shown() then
        visit.treeFirst = treeFirst
        b.page:savePlace()
        if b.page.indexRail and b.page.indexRail.leave then b.page.indexRail.leave() end
      end
    end)
  end
  WikiView.registered = res == true
  return WikiView.registered
end
