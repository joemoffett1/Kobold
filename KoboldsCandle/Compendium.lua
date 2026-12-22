-- Kobold's Candle: the Compendium's window (ticket M1-035, notes/wiki.md). ONE window of ours, laid out as the HTML
-- prototype the owner froze on 2026-12-12 (docs/work/kobolds-compendium/prototype/compendium.html): a dark top bar
-- (the flame, "Kobold's Compendium", back and forward, the breadcrumb, the search box, Map, close), the Browse tree of
-- sections at the left (collapsible to a thin strip), and the page at the right on parchment (WikiPage.lua draws it).
-- What it shows is Wiki.lua's: the page stack, the breadcrumb and the tree's model; it repaints when Wiki says so.
--
-- Its own frame, not a view in Candle's window (notes/wiki.md says why): Candle's window is the quest and map screen
-- with its own bar, list and state; the Compendium has another bar and no map. Window.lua's ways are followed: the
-- kit of Skin.lua, a frame name of ours in UISpecialFrames (Escape closes it), movable by the bar, its place saved
-- (settings.wikiWin through the typed readers), every game call behind type() and pcall. It has no popup yet; a later
-- one must go through a full-screen catcher as the hard rule says (NS.Window.popup serves Candle's window only).
--
--   NS.Compendium.toggle([show])     open / close (a fresh window opens on the home page)
--   NS.Compendium.open(kind [, id [, variant [, tab]]])  opens the window on that page (Wiki.open)
--   NS.Compendium.scrollTree(rows)   the Browse tree's scroll (the wheel over the tree does it); the page shown keeps
--                                    its line in view when a page opens
--   NS.Compendium.onKey(frame, key)  the window's own key handler: Escape closes the Compendium FIRST (before the
--                                    game's map), see "Strata and Escape" below
--   NS.Compendium.shown() / frame()
--   NS.Compendium.search(text)       the search seam: hands the text to Candle's search view for now
--   NS.Compendium.map()              the Map button and the tree's Map line: Candle's own map (never the game's)
--   NS.Compendium.view               what the last paint drew (tests read it): crumbs, back, forward, tree, shut,
--                                    page (WikiPage's view), search
--   NS.Compendium.log                opened, closed, searches, maps, last
--
-- With the hub on (the one window, slice S07, notes/hub-wiki-view.md) every name above answers for Candle's window
-- and its wiki view (WikiView.lua) and this frame never shows: see "The facade" below.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Comp = NS.Compendium or {}
NS.Compendium = Comp

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function W() return NS.Wiki end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

Comp.SIZE = { w = 1100, h = 680, bar = 40, tree = 200, shut = 26, row = 20, search = 230, crumbGap = 7, treeTop = 28,
  wheelRows = 3 }
-- Strata and Escape (review of M1-035). The game's map window is strata HIGH and its pins sit at frame levels 2000+ in
-- that strata, so a window of ours in HIGH can lose to a pin whatever level it is raised to. Frames of a higher strata
-- always draw above, so the Compendium is DIALOG, always (not only when opened from the map: one rule, the same
-- look from every way in). DIALOG, not FULLSCREEN: the game's own "are you sure" popups are DIALOG and toplevel too, so
-- they still come above it when raised; FULLSCREEN would cover them. A popup of the Compendium's own later needs its
-- catcher above it (FULLSCREEN). Escape: UISpecialFrames closes every listed frame at once (the map and this), so the
-- window takes the keyboard itself (EnableKeyboard, every key passed on to the game except Escape, which closes the
-- Compendium alone). Only out of combat (passing keys on may be refused in combat) and only when the client confirms
-- the keys are passed on; else the name in UISpecialFrames is the fallback (both close together).
Comp.STRATA = "DIALOG"
Comp.NAME = "KoboldsCompendiumWindow"
Comp.SEARCH_HINT = "Search"
Comp.log = { opened = 0, closed = 0, searches = 0, maps = 0, last = "none yet" }

local o = nil          -- the built window (frames), nil until first opened
local opening = false  -- while toggle / open run: Wiki's "page" news does not open the window a second time
local treeFirst = 0    -- the Browse tree's scroll: the rows above the first one shown
local keepCur = true   -- the next paint of the tree brings the page's own line into view

---------------------------------------------------------------------------------------------------------------
-- The facade (slice S07 of the one-window plan, ticket M1-066, 2026-12-13; notes/hub-wiki-view.md). With the hub
-- on (NS.Hub.on()) the wiki pages are a view of Candle's window (WikiView.lua) and THIS frame never shows: every
-- call below that names the Compendium answers for the window instead, so its callers (Chat.lua, WikiQuest.lua,
-- WikiMap.lua, Window.lua, WorldMap.lua) and the tests that read Comp.frame(), Comp.built.page and Comp.view keep
-- working. With the hub off nothing changes: each function's hub branch is its first lines, and the rest is the
-- frame's own code as it was. Comp.view and Comp.built are answered through the table's __index (the hub's or the
-- frame's), never stored: the frame's own code writes into Comp.view as before. Not seen in game.
---------------------------------------------------------------------------------------------------------------

local oldView = {}     -- what this frame's last paint drew (Comp.view with the hub off)

local function view() local V = NS.WikiView return isTable(V) and V or nil end
-- The hub answers for the Compendium only once its wiki view is registered with the window (review of S07, SF1):
-- the switch on with a view the window refused leaves the old frame working, never a page with nowhere to show.
local function hubOn()
  local H = NS.Hub
  if not (isTable(H) and isFn(H.on)) then return false end
  local ok, on = pcall(H.on)
  if not (ok and on == true) then return false end
  local V = view()
  if not V then return false end
  if V.registered == true then return true end
  if not isFn(V.register) then return false end
  local okR, res = pcall(V.register)
  return okR and res == true
end
Comp.hubOn = hubOn

-- Comp.view with the hub on: the wiki view's, with the crumbs' texts and back / forward as the hub lights them
local function hubView()
  local V = view()
  if not V then return {} end
  if isFn(V.fill) then pcall(V.fill) end
  return isTable(V.view) and V.view or {}
end
rawset(Comp, "view", nil)
rawset(Comp, "built", nil)
setmetatable(Comp, { __index = function(_, k)
  if k == "view" then if hubOn() then return hubView() end return oldView end
  if k == "built" then
    if hubOn() then local V = view() return V and V.built or nil end
    return o
  end
  return nil
end })

-- The old frame steps aside for good while the hub is on (it was open when the hub went on): one rule, called at
-- every way in with the hub on and when the wiki view shows. -> true when it hid it
function Comp.hideOld()
  if not o then return false end
  local ok, s = call(o.frame, "IsShown")
  if not (ok and s == true) then return false end
  call(o.frame, "Hide")
  return true
end

local function windowFrame()
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.frame)) then return nil end
  local ok, f = pcall(Win.frame)
  return ok and f or nil
end

local function hubGo(kind, id, variant, tab)
  local H = NS.Hub
  if not (isTable(H) and isFn(H.go)) then return false end
  local ok, res = pcall(H.go, kind, id, variant, tab)
  if not ok then caught("the Compendium (the hub)", res) return false end
  return res == true
end

local function inCombat()
  local f = rawget(_G, "InCombatLockdown")
  if not isFn(f) then return false end
  local ok, v = pcall(f)
  return ok and v == true
end

---------------------------------------------------------------------------------------------------------------
-- Saved place (settings.wikiWin = { x, y }, through the typed readers when Core offers them)
---------------------------------------------------------------------------------------------------------------

local function placeRec()
  local s = isFn(NS.settings) and NS.settings() or nil
  if not isTable(s) then return nil end
  local t
  if isFn(NS.rdObj) then t = NS.rdObj(s, "wikiWin") else
    if not isTable(s.wikiWin) then s.wikiWin = {} end
    t = s.wikiWin
  end
  return t
end
local function savedAt()
  local t = placeRec()
  if not isTable(t) then return nil end
  local function num(k)
    if isFn(NS.rdNum) then return NS.rdNum(t, k, nil, -4000, 8000) end
    local v = t[k]
    if type(v) ~= "number" or v < -4000 or v > 8000 then t[k] = nil return nil end
    return v
  end
  return num("x"), num("y")
end
local function savePlace()
  local t = placeRec()
  if not (o and isTable(t)) then return end
  local okL, l = call(o.frame, "GetLeft")
  local okT, tp = call(o.frame, "GetTop")
  if okL and okT and type(l) == "number" and type(tp) == "number" then t.x, t.y = floor(l + 0.5), floor(tp + 0.5) end
end

---------------------------------------------------------------------------------------------------------------
-- The seams to the rest of Candle
---------------------------------------------------------------------------------------------------------------

-- The search box hands its text to Candle's search view (SearchView.lua, being widened by another ticket; a result
-- opens a page through NS.Wiki.open, which shows this window again).
function Comp.search(text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return false end
  Comp.log.searches = Comp.log.searches + 1
  Comp.log.last = "search " .. text
  Comp.lastSearch = text
  if NS.CompendiumSearch and NS.Redesign.enabled() then return Comp.open("search", nil, text) end
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.openOn)) then return false end
  local key = isFn(Win.searchViewKey) and Win.searchViewKey() or nil
  -- the search view learns its host: a zone result of this search opens the Compendium's page (SV.host)
  local SV = NS.SearchView
  if isTable(SV) and isFn(SV.fromCompendium) then pcall(SV.fromCompendium, text) end
  local ok, res = pcall(Win.openOn, { view = key, find = text })
  -- the hub on: one window, the search view in it; nothing is closed
  if ok and res ~= false and not hubOn() then Comp.toggle(false) end
  return ok and res ~= false
end

-- The Map button and the tree's Map line (slice S23 of the one-window plan, 2026-12-13; the owner the same day: "Yes
-- lets go back to our own window"): OUR map, Candle's own window on its zone view. Never the game's map: nothing
-- here calls a game function. The hub when its file is loaded (NS.Hub.go("hub"): the map is a place in the one
-- history), else the window's own Win.openOn{ view = "zone" } (a closed window opens fresh at the character's zone).
-- Neither answer is taken on trust: the map counts as opened only when Candle's window is SHOWN afterwards (review
-- of S23, SF3: the hub answers true as soon as it finds the window's showView, whatever that did), so this window
-- never steps aside for nothing.
-- Until the wiki pages are a view of Candle's window (slice S07) there are two windows and this one (strata DIALOG)
-- would cover Candle's (HIGH): it steps aside as the map opens, whenever its frame is not the window's own frame
-- (whatever the hub's switch says: SF2). The way back to the same page is the "Compendium" button in Candle's top
-- bar; /candle wiki opens the home page. Not seen in game.
local function windowShown()
  local Win = NS.Window
  if not (isTable(Win) and isFn(Win.frame)) then return false, nil end
  local okF, f = pcall(Win.frame)
  if not okF or f == nil then return false, nil end
  local okS, on = pcall(function() return f:IsShown() end)
  return okS and on == true, f
end
function Comp.map()
  Comp.log.maps = Comp.log.maps + 1
  Comp.log.last = "map"
  if hubOn() then                      -- one window: the map is a place in the one history, nothing steps aside
    Comp.hideOld()
    if hubGo("hub") then return true end
    Comp.log.last = "map: not opened"
    if isFn(NS.print) then NS.print("Map: Candle's map could not be opened.") end
    return false
  end
  local Hub, Win = NS.Hub, NS.Window
  local opened, frame = false, nil
  if isTable(Hub) and isFn(Hub.go) then
    local ok, res = pcall(Hub.go, "hub")
    if not ok then caught("the Compendium's Map (the hub)", res) end
    if ok and res == true then opened, frame = windowShown() end
  end
  if not opened and isTable(Win) and isFn(Win.openOn) then
    local ok, res = pcall(Win.openOn, { view = "zone" })
    if not ok then caught("the Compendium's Map (the window)", res) end
    if ok and res == true then opened, frame = windowShown() end
  end
  if not opened then
    Comp.log.last = "map: not opened"
    if isFn(NS.print) then NS.print("Map: Candle's map could not be opened.") end
    return false
  end
  if Comp.frame() ~= frame then Comp.toggle(false) end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------------------------------------------

local function tip(owner, lines) pcall(K().tipShow, owner, lines) end
local function untip() pcall(K().tipHide) end
local function hover(b, lines)
  if isTable(b) and isFn(b.HookScript) then
    pcall(b.HookScript, b, "OnEnter", function(me) tip(me, lines) end)
    pcall(b.HookScript, b, "OnLeave", function() untip() end)
  end
end

local paint

-- the frame's name is given once: a build tried again never makes a second frame of the same name
local function freeName() if rawget(_G, "KoboldsCompendiumWindow") == nil then return "KoboldsCompendiumWindow" end return nil end

local function build()
  local Sk, C, Z = K(), K().C, Comp.SIZE
  local b = { crumbLinks = {}, crumbSeps = {}, rows = {} }
  local f = CreateFrame("Frame", freeName(), UIParent)
  b.frame = f
  call(f, "Hide")
  -- the prototype's size, made smaller on a screen (UI scale) too small for it, so clamping can keep it all on screen
  local okW, uw = call(UIParent, "GetWidth")
  local okH, uh = call(UIParent, "GetHeight")
  local fw = (okW and type(uw) == "number" and uw > 200) and min(Z.w, floor(uw - 20)) or Z.w
  local fh = (okH and type(uh) == "number" and uh > 200) and min(Z.h, floor(uh - 20)) or Z.h
  call(f, "SetSize", fw, fh)
  local x, y = savedAt()
  if x and y then call(f, "SetPoint", "TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
  else call(f, "SetPoint", "CENTER", UIParent, "CENTER", 0, 0) end
  call(f, "SetFrameStrata", Comp.STRATA)
  call(f, "SetToplevel", true)
  call(f, "EnableMouse", true)
  call(f, "SetMovable", true)
  call(f, "SetClampedToScreen", true)
  call(Sk.rect(f, C.wkWin, "BACKGROUND", -8), "SetAllPoints", f)
  Sk.edge(f, C.wkFrame, "OVERLAY", 7)

  -- the top bar
  local bar = CreateFrame("Frame", nil, f)
  b.bar = bar
  call(bar, "SetPoint", "TOPLEFT", f, "TOPLEFT", 1, -1)
  call(bar, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -1, -1)
  call(bar, "SetHeight", Z.bar)
  call(Sk.rect(bar, C.wkBar, "BACKGROUND"), "SetAllPoints", bar)
  local under = Sk.rect(bar, C.wkLine2, "BORDER")
  call(under, "SetPoint", "BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
  call(under, "SetPoint", "BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
  call(under, "SetHeight", 1)
  call(bar, "EnableMouse", true)
  call(bar, "RegisterForDrag", "LeftButton")
  if isFn(bar.SetScript) then
    bar:SetScript("OnDragStart", function() call(f, "StartMoving") end)
    bar:SetScript("OnDragStop", function() call(f, "StopMovingOrSizing"); savePlace() end)
  end
  b.flame = bar:CreateTexture(nil, "ARTWORK")
  call(b.flame, "SetTexture", "Interface\\AddOns\\KoboldsCandle\\Art\\pin.tga")
  call(b.flame, "SetVertexColor", C.flame[1], C.flame[2], C.flame[3], 1)
  call(b.flame, "SetSize", 14, 18)
  call(b.flame, "SetPoint", "LEFT", bar, "LEFT", 14, 0)
  b.brand = Sk.text(bar, "wkBrand", C.wkGold)
  call(b.brand, "SetText", NS.Wiki.TITLE)
  call(b.brand, "SetPoint", "LEFT", b.flame, "RIGHT", 8, 0)
  -- back and forward: plain chips beside the title (their look dims when there is nowhere to go)
  b.back = Sk.chip(bar, "<", function() W().back() end)
  Sk.place(b.back, "LEFT", b.brand, "RIGHT", 16, 0)
  hover(b.back, { { text = "Back" }, { text = "The page before this one.", colour = C.dim } })
  b.fwd = Sk.chip(bar, ">", function() W().forward() end)
  Sk.place(b.fwd, "LEFT", b.back, "RIGHT", 4, 0)
  hover(b.fwd, { { text = "Forward" }, { text = "The page you came back from.", colour = C.dim } })
  -- at the right: close, Map, the search box
  b.close = Sk.chip(bar, "X", function() Comp.toggle(false) end)
  Sk.place(b.close, "RIGHT", bar, "RIGHT", -12, 0)
  hover(b.close, { { text = "Close" }, { text = "Escape closes it too.", colour = C.dim } })
  b.mapB = Sk.chip(bar, "Map", function() Comp.map() end)
  Sk.place(b.mapB, "RIGHT", b.close, "LEFT", -8, 0)
  hover(b.mapB, { { text = "Map" }, { text = "Opens Candle's own map.", colour = C.dim } })
  b.search = Sk.editBox(bar, "input", Z.search, 22)
  if b.search then
    call(b.search, "SetPoint", "RIGHT", b.mapB, "LEFT", -10, 0)
    call(b.search, "SetMaxLetters", 80)
    b.hint = Sk.text(b.search, "input", C.wkFaint)
    call(b.hint, "SetPoint", "LEFT", b.search, "LEFT", 6, 0)
    call(b.hint, "SetText", Comp.SEARCH_HINT)
    local focused = false
    local function hintPaint()
      local okT, t = call(b.search, "GetText")
      local empty = not (okT and type(t) == "string" and t ~= "")
      call(b.hint, (empty and not focused) and "Show" or "Hide")
    end
    b.hintPaint = hintPaint
    -- the keyboard: only the player gives it (a click) and takes it away (Enter, Escape, a click elsewhere); no
    -- repaint and no open of the window touches it (hard rule, review F1 / S4)
    if isFn(b.search.SetScript) then
      b.search:SetScript("OnEditFocusGained", function() focused = true hintPaint() end)
      b.search:SetScript("OnEditFocusLost", function() focused = false hintPaint() end)
      b.search:SetScript("OnTextChanged", function() hintPaint() end)
      b.search:SetScript("OnEscapePressed", function(me) call(me, "ClearFocus") end)
      b.search:SetScript("OnEnterPressed", function(me)
        local okT, t = call(me, "GetText")
        call(me, "ClearFocus")
        local ok, err = pcall(Comp.search, okT and t or "")
        if not ok then caught("the Compendium's search", err) end
      end)
    end
  end
  -- the breadcrumb: between forward and the search box, clipped (a long path is cut at the box)
  local crumb = CreateFrame("Frame", nil, bar)
  b.crumb = crumb
  call(crumb, "SetPoint", "LEFT", b.fwd, "RIGHT", 12, 0)
  if b.search then call(crumb, "SetPoint", "RIGHT", b.search, "LEFT", -12, 0)
  else call(crumb, "SetPoint", "RIGHT", b.mapB, "LEFT", -12, 0) end
  call(crumb, "SetHeight", 26)
  call(crumb, "SetClipsChildren", true)
  b.crumbCur = Sk.text(crumb, "wkCrumb", C.wkText)

  -- the body: the tree, the page
  local body = CreateFrame("Frame", nil, f)
  b.body = body
  call(body, "SetPoint", "TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
  call(body, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  local tree = CreateFrame("Frame", nil, body)
  b.tree = tree
  call(tree, "SetPoint", "TOPLEFT", body, "TOPLEFT", 0, 0)
  call(tree, "SetPoint", "BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
  call(tree, "SetWidth", Z.tree)
  call(tree, "SetClipsChildren", true)
  call(Sk.rect(tree, C.wkTree, "BACKGROUND", nil, (Sk.WIKI_ALPHA or {}).wkTree or 1), "SetAllPoints", tree)
  local tEdge = Sk.rect(tree, C.wkLine2, "BORDER")
  call(tEdge, "SetPoint", "TOPRIGHT", tree, "TOPRIGHT", 0, 0)
  call(tEdge, "SetPoint", "BOTTOMRIGHT", tree, "BOTTOMRIGHT", 0, 0)
  call(tEdge, "SetWidth", 1)
  b.treeHead = Sk.text(tree, "wkTreeHead", C.wkDim)
  call(b.treeHead, "SetText", "BROWSE")
  call(b.treeHead, "SetPoint", "TOPLEFT", tree, "TOPLEFT", 10, -10)
  b.shutB, b.shutFs = Sk.link(tree, "wkTree", C.wkDim, function() W().setTreeShut(true) end)
  call(b.shutFs, "SetText", NS.WikiPage.glyph("shut"))
  call(b.shutFs, "SetPoint", "TOPRIGHT", tree, "TOPRIGHT", -10, -7)
  hover(b.shutB, { { text = "Hide the side bar" } })
  -- the tree's rows: a clipped band under the heading; the wheel over it scrolls the rows (a row's button takes no
  -- wheel, so the wheel reaches the band); a thin bar of ours at its right shows where it is
  local tb = CreateFrame("Frame", nil, tree)
  b.treeBody = tb
  call(tb, "SetPoint", "TOPLEFT", tree, "TOPLEFT", 0, -Z.treeTop)
  call(tb, "SetPoint", "BOTTOMRIGHT", tree, "BOTTOMRIGHT", -1, 0)
  call(tb, "SetClipsChildren", true)
  call(tb, "EnableMouseWheel", true)
  if isFn(tb.SetScript) then
    tb:SetScript("OnMouseWheel", function(_, d)
      local ok, err = pcall(Comp.scrollTree, -(tonumber(d) or 0) * Z.wheelRows)
      if not ok then caught("the Compendium's tree wheel", err) end
    end)
  end
  b.treeTrack = Sk.rect(tb, C.wkLine2, "ARTWORK")
  b.treeThumb = Sk.rect(tb, C.wkDim, "OVERLAY", nil, 0.6)
  -- the strip the tree folds into: one button, all of it
  local strip = CreateFrame("Button", nil, body)
  b.strip = strip
  call(strip, "SetPoint", "TOPLEFT", body, "TOPLEFT", 0, 0)
  call(strip, "SetPoint", "BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
  call(strip, "SetWidth", Z.shut)
  call(Sk.rect(strip, C.wkTree, "BACKGROUND", nil, (Sk.WIKI_ALPHA or {}).wkTree or 1), "SetAllPoints", strip)
  local sEdge = Sk.rect(strip, C.wkLine2, "BORDER")
  call(sEdge, "SetPoint", "TOPRIGHT", strip, "TOPRIGHT", 0, 0)
  call(sEdge, "SetPoint", "BOTTOMRIGHT", strip, "BOTTOMRIGHT", 0, 0)
  call(sEdge, "SetWidth", 1)
  b.stripFs = Sk.text(strip, "wkTree", C.wkDim)
  call(b.stripFs, "SetText", NS.WikiPage.glyph("open"))
  call(b.stripFs, "SetPoint", "TOP", strip, "TOP", 0, -7)
  call(strip, "EnableMouse", true)
  if isFn(strip.RegisterForClicks) then pcall(strip.RegisterForClicks, strip, "LeftButtonUp") end
  if isFn(strip.SetScript) then strip:SetScript("OnClick", function() W().setTreeShut(false) end) end
  hover(strip, { { text = "Show the side bar" } })
  call(strip, "Hide")
  -- the page
  local host = CreateFrame("Frame", nil, body)
  b.host = host
  call(host, "SetPoint", "TOPLEFT", tree, "TOPRIGHT", 0, 0)
  call(host, "SetPoint", "BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
  call(host, "SetClipsChildren", true)
  b.page = NS.WikiPage.create(host)

  -- Escape closes it (our own frame's name in UISpecialFrames, the one exception the hard rule allows)
  local name = Comp.NAME
  local okN, got = call(f, "GetName")
  if okN and got == name and isTable(UISpecialFrames) then
    local listed = false
    for _, n in ipairs(UISpecialFrames) do if n == name then listed = true end end
    if not listed then table.insert(UISpecialFrames, name) end
  end
  -- Escape first: the window's own key handler (Comp.onKey); the keyboard is switched on at each open (Comp.keys)
  if isFn(f.SetScript) then
    f:SetScript("OnKeyDown", function(me, key)
      local ok, err = pcall(Comp.onKey, me, key)
      if not ok then caught("the Compendium's keys", err) end
    end)
  end
  -- a hidden measure for the glyphs (WikiPage.chooseGlyphs, once, at the first paint)
  b.glyphFs = Sk.text(bar, "wkCrumb", C.wkText)
  call(b.glyphFs, "SetPoint", "LEFT", bar, "LEFT", 0, 0)
  call(b.glyphFs, "SetAlpha", 0)
  if isFn(f.HookScript) then
    pcall(f.HookScript, f, "OnHide", function()
      untip()
      if b.search then call(b.search, "ClearFocus") end      -- the window went: the keyboard goes back to the game
      Comp.log.closed = Comp.log.closed + 1
      Comp.view.shown = false
    end)
  end
  return b
end

---------------------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------------------

local function paintCrumb()
  local Sk, C = K(), K().C
  local list = W().breadcrumb()
  local texts = {}
  local prev = nil
  local nl, ns = 0, 0
  for i, c in ipairs(list) do
    texts[#texts + 1] = c.text
    local fs
    if i > 1 then
      ns = ns + 1
      local sep = o.crumbSeps[ns]
      if not sep then sep = Sk.text(o.crumb, "wkCrumb", C.wkFaint) o.crumbSeps[ns] = sep end
      call(sep, "SetText", NS.WikiPage.glyph("sep"))
      call(sep, "ClearAllPoints")
      call(sep, "SetPoint", "LEFT", prev, "RIGHT", Comp.SIZE.crumbGap, 0)
      call(sep, "Show")
      prev = sep
    end
    if c.current then
      fs = o.crumbCur
      Sk.ink(fs, C.wkText)
    else
      -- a step of the path: a link (one with no page to open is drawn the same, and a click does nothing)
      nl = nl + 1
      local l = o.crumbLinks[nl]
      if not l then
        local rec = {}
        rec.b, rec.fs = Sk.link(o.crumb, "wkCrumb", C.wkDim, function()
          if rec.kind then W().open(rec.kind, rec.id, rec.variant) end
        end)
        o.crumbLinks[nl] = rec
        l = rec
      end
      l.kind, l.id, l.variant = c.kind, c.id, c.variant
      Sk.ink(l.fs, C.wkDim)
      call(l.b, "Show")
      fs = l.fs
    end
    call(fs, "SetText", NS.WikiPage.safe(c.text))
    call(fs, "ClearAllPoints")
    if prev then call(fs, "SetPoint", "LEFT", prev, "RIGHT", Comp.SIZE.crumbGap, 0)
    else call(fs, "SetPoint", "LEFT", o.crumb, "LEFT", 0, 0) end
    call(fs, "Show")
    prev = fs
  end
  local curUsed = false
  for _, c in ipairs(list) do if c.current then curUsed = true end end
  if not curUsed then call(o.crumbCur, "Hide") end
  for i = nl + 1, #o.crumbLinks do call(o.crumbLinks[i].b, "Hide") call(o.crumbLinks[i].fs, "Hide") end
  for i = ns + 1, #o.crumbSeps do call(o.crumbSeps[i], "Hide") end
  Comp.view.crumbs = texts
end

local function treeRow(i)
  local r = o.rows[i]
  if r then return r end
  local Sk, C, Z = K(), K().C, Comp.SIZE
  r = {}
  local b = CreateFrame("Button", nil, o.treeBody or o.tree)
  r.b = b
  call(b, "SetHeight", Z.row)
  r.sel = Sk.rect(b, C.wkPanel2, "BACKGROUND")
  call(r.sel, "SetAllPoints", b)
  r.bar = Sk.rect(b, C.wkGold, "BORDER")
  call(r.bar, "SetPoint", "TOPLEFT", b, "TOPLEFT", 0, 0)
  call(r.bar, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(r.bar, "SetWidth", 2)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  call(hl, "SetAllPoints", b)
  Sk.fill(hl, C.wkGold, 0.08)
  r.mark = Sk.text(b, "wkTree", C.wkFaint)
  r.fs = Sk.text(b, "wkTree", C.wkDim)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      local row = r.row
      if not row then return end
      local ok, err = pcall(function()
        if row.action == "map" then Comp.map() return end
        -- a section already shown: the click folds or unfolds it; else it opens the section's page
        if row.depth == 0 and row.cur and row.hasKids then W().toggleSection(row.key) return end
        if row.kind then W().open(row.kind, row.id, row.variant) end
      end)
      if not ok then caught("the Compendium's tree", err) end
    end)
  end
  -- the + / - in front of a section with lines: a click on it only folds or unfolds
  r.markB = CreateFrame("Button", nil, b)
  call(r.markB, "SetSize", 14, Z.row)
  call(r.markB, "EnableMouse", true)
  if isFn(r.markB.RegisterForClicks) then pcall(r.markB.RegisterForClicks, r.markB, "LeftButtonUp") end
  if isFn(r.markB.SetScript) then
    r.markB:SetScript("OnClick", function() if r.row and r.row.hasKids then W().toggleSection(r.row.key) end end)
  end
  o.rows[i] = r
  return r
end

local function paintTree()
  local Sk, C, Z = K(), K().C, Comp.SIZE
  local t = W().tree()
  call(o.tree, t.shut and "Hide" or "Show")
  call(o.strip, t.shut and "Show" or "Hide")
  call(o.host, "ClearAllPoints")
  call(o.host, "SetPoint", "TOPLEFT", t.shut and o.strip or o.tree, "TOPRIGHT", 0, 0)
  call(o.host, "SetPoint", "BOTTOMRIGHT", o.body, "BOTTOMRIGHT", 0, 0)
  local drawn = {}
  -- the scroll: whole rows; the rows that fit under the heading are shown, the others hidden (never half a row, so a
  -- hidden row can take no click). The page's own line is brought into view when a page opens.
  local n = #t.rows
  local visible = Comp.treeVisible()
  local maxFirst = math.max(0, n - visible)
  local curI
  for i, row in ipairs(t.rows) do if row.cur then curI = i end end
  if keepCur and curI then
    if curI <= treeFirst then treeFirst = curI - 1
    elseif curI > treeFirst + visible then treeFirst = curI - visible end
  end
  keepCur = false
  treeFirst = math.max(0, math.min(maxFirst, treeFirst))
  local shownRows = 0
  for i, row in ipairs(t.rows) do
    local r = treeRow(i)
    r.row = row
    local x = 10 + row.depth * 13
    local y = 2 + (i - 1 - treeFirst) * Z.row
    local inView = i > treeFirst and i <= treeFirst + visible
    call(r.b, "ClearAllPoints")
    call(r.b, "SetPoint", "TOPLEFT", o.treeBody, "TOPLEFT", 0, -y)
    call(r.b, "SetPoint", "TOPRIGHT", o.treeBody, "TOPRIGHT", -4, -y)
    call(r.mark, "ClearAllPoints")
    call(r.mark, "SetPoint", "LEFT", r.b, "LEFT", x, 0)
    call(r.mark, "SetText", row.hasKids and (row.open and "-" or "+") or "")
    call(r.markB, "ClearAllPoints")
    call(r.markB, "SetPoint", "LEFT", r.b, "LEFT", x - 3, 0)
    call(r.markB, row.hasKids and "Show" or "Hide")
    -- the name: at a fixed place after the mark's slot, cut at the tree's edge by the game
    call(r.fs, "ClearAllPoints")
    call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", x + 12, 0)
    call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -6, 0)
    call(r.fs, "SetText", row.title)
    Sk.ink(r.fs, row.cur and C.wkGold or C.wkDim)             -- the prototype's tree: dim, the current one gold
    call(r.sel, row.cur and "Show" or "Hide")
    call(r.bar, row.cur and "Show" or "Hide")
    call(r.b, inView and "Show" or "Hide")
    if inView then shownRows = shownRows + 1 end
    drawn[#drawn + 1] = { title = row.title, depth = row.depth, cur = row.cur == true, open = row.open == true,
      hasKids = row.hasKids == true, key = row.key, shown = inView }
  end
  for i = #t.rows + 1, #o.rows do call(o.rows[i].b, "Hide") end
  -- the bar: a thin track at the tree's right, a thumb as long as the share shown (only when it scrolls)
  local viewH = visible * Z.row
  if maxFirst > 0 and viewH > 0 then
    local th = math.max(16, floor(viewH * visible / n))
    local ty = floor((viewH - th) * treeFirst / maxFirst)
    call(o.treeTrack, "ClearAllPoints")
    call(o.treeTrack, "SetPoint", "TOPRIGHT", o.treeBody, "TOPRIGHT", -1, -2)
    call(o.treeTrack, "SetSize", 2, viewH)
    call(o.treeTrack, "Show")
    call(o.treeThumb, "ClearAllPoints")
    call(o.treeThumb, "SetPoint", "TOPRIGHT", o.treeBody, "TOPRIGHT", -1, -(2 + ty))
    call(o.treeThumb, "SetSize", 2, th)
    call(o.treeThumb, "Show")
  else
    call(o.treeTrack, "Hide")
    call(o.treeThumb, "Hide")
  end
  call(o.shutFs, "SetText", NS.WikiPage.glyph("shut"))
  call(o.stripFs, "SetText", NS.WikiPage.glyph("open"))
  Comp.view.tree, Comp.view.shut = drawn, t.shut
  Comp.view.treeFirst, Comp.view.treeVisible, Comp.view.treeMax, Comp.view.treeShown = treeFirst, visible, maxFirst,
    shownRows
end

-- the rows the tree shows at once: the window's height less the bar and the tree's heading (the frame's own size)
function Comp.treeVisible()
  local V = view()
  if hubOn() and V and isFn(V.treeVisible) then return V.treeVisible() end
  local Z = Comp.SIZE
  local h = Z.h
  if o then
    local ok, fh = call(o.frame, "GetHeight")
    if ok and type(fh) == "number" and fh > 0 then h = fh end
  end
  return math.max(1, floor((h - 2 - Z.bar - Z.treeTop - 4) / Z.row))
end

-- the wheel over the tree (rows: + down, - up); repaints the tree only
function Comp.scrollTree(rows)
  local V = view()
  if hubOn() then return V ~= nil and isFn(V.scrollTree) and V.scrollTree(rows) == true end
  if not o then return false end
  treeFirst = treeFirst + (tonumber(rows) or 0)
  paintTree()
  return true
end

-- the glyphs › « » · measured once in the faces they are drawn in (WikiPage.chooseGlyphs): a plain form for any the
-- client's font does not draw. Done at the first paint of a shown window (a font string is measured then).
local GLYPH_ROLE = { sep = "wkCrumb", shut = "wkTree", open = "wkTree", dot = "pgFact", times = "pgBoxValue" }
local function chooseGlyphs()
  local WP = NS.WikiPage
  if WP.glyphsChosen or not o.glyphFs then return end
  local Sk, fs = K(), o.glyphFs
  WP.chooseGlyphs(function(name, text)
    Sk.font(fs, GLYPH_ROLE[name] or "wkCrumb")
    call(fs, "SetText", text)
    local ok, w = call(fs, "GetStringWidth")
    call(fs, "SetText", "")
    return ok and w or nil
  end)
end
Comp.chooseGlyphs = function()
  local V = view()
  if hubOn() and V and isFn(V.chooseGlyphs) then V.chooseGlyphs() return end
  if o then chooseGlyphs() end
end

-- Escape first: Escape closes the Compendium alone (the key is not passed on, so the game's map stays); every other
-- key is passed on to the game. In combat the passing on is not touched (it may be refused there): Escape then reaches
-- the game, which closes every listed window (this one by its name in UISpecialFrames).
function Comp.onKey(fr, key)
  -- the hub on (review of S07, MF2): this frame is put away and its Escape never acts (it would close Candle's window)
  if hubOn() then call(fr, "SetPropagateKeyboardInput", true) return false end
  if inCombat() then return false end
  if key == "ESCAPE" then
    call(fr, "SetPropagateKeyboardInput", false)
    Comp.log.escapes = (Comp.log.escapes or 0) + 1
    Comp.toggle(false)
    return true
  end
  call(fr, "SetPropagateKeyboardInput", true)
  return false
end

-- at each open: the window takes the keyboard only when every key is passed on (else a key would stop at the window
-- and the character could not move): out of combat, and only when SetPropagateKeyboardInput(true) ran without an
-- error. Anything else: the keyboard stays off and UISpecialFrames closes it (with the map).
function Comp.keys()
  if not o then return false end
  if hubOn() then call(o.frame, "EnableKeyboard", false) return false end
  local f = o.frame
  local on = false
  if not inCombat() and isFn(f.EnableKeyboard) and isFn(f.SetPropagateKeyboardInput) then
    on = call(f, "SetPropagateKeyboardInput", true) == true
  end
  call(f, "EnableKeyboard", on)
  Comp.view.keys = on
  return on
end

local function paintBar()
  local can, fw = W().canBack(), W().canForward()
  call(o.back, "SetAlpha", can and 1 or 0.4)
  call(o.fwd, "SetAlpha", fw and 1 or 0.4)
  Comp.view.back, Comp.view.forward = can, fw
end

local function pageSize()
  local Z = Comp.SIZE
  local okW, fw = call(o.frame, "GetWidth")
  local okH, fh = call(o.frame, "GetHeight")
  local w = (okW and type(fw) == "number" and fw > 0) and fw or Z.w
  local h = (okH and type(fh) == "number" and fh > 0) and fh or Z.h
  local treeW = W().treeShut() and Z.shut or Z.tree
  return floor(w - 2 - treeW + 0.5), floor(h - 2 - Z.bar + 0.5)
end

function paint(why)
  if not o then return end
  local ok, err = pcall(function()
    chooseGlyphs()
    if why == "page" then keepCur = true end
    paintBar()
    paintCrumb()
    paintTree()
    local pw, ph = pageSize()
    local m = W().model()
    if why == "tree" and o.shownModel == m then
      o.page:Layout(pw, ph)            -- the tree folded or opened: the page keeps its scroll, only its width moved
    elseif why == "refresh" then
      o.shownModel = m                 -- the same page, its data filled in: keep its scroll and its lists' state
      o.page.w, o.page.h = pw, ph
      o.page:Show(m, true)
    else
      o.shownModel = m
      o.page.w, o.page.h = pw, ph
      o.page:Show(m)
    end
    Comp.view.page = o.page.view
    if o.hintPaint then o.hintPaint() end
  end)
  if not ok then caught("the Compendium's window", err) end
end
Comp.paint = function()
  local V = view()
  if hubOn() and V and isFn(V.repaint) then return V.repaint("page") end
  paint("page")
end

-- Wiki tells: a page opened elsewhere (a search result) shows the window; a shown window repaints.
-- The hub on (S07): this listener only repaints the wiki view when it is shown (WikiView.repaint); it never shows
-- this frame and never switches the window's view (Hub.lua's one listener does that, after this one).
if isTable(NS.Wiki) and isFn(NS.Wiki.listen) then
  NS.Wiki.listen(function(why)
    if hubOn() then
      Comp.hideOld()
      local V = view()
      if V and isFn(V.repaint) then V.repaint(why) end
      return
    end
    if opening then return end
    if Comp.shown() then paint(why)
    elseif why == "page" and o then Comp.toggle(true) end      -- a refresh never opens the window
  end)
end

---------------------------------------------------------------------------------------------------------------
-- Opening and closing
---------------------------------------------------------------------------------------------------------------

-- the hub on: the window shown on a page (Hub.where() == "page")
local function hubShown()
  local f = windowFrame()
  if f == nil then return false end
  local ok, s = call(f, "IsShown")
  if not (ok and s == true) then return false end
  local H = NS.Hub
  local okW, where = pcall(H.where)
  return okW and where == "page"
end

-- the page the player left: the history's current entry, else the last page before the map's entry (nil: none)
local function lastPage()
  local Wk = NS.Wiki
  if not (isTable(Wk) and isFn(Wk.history)) then return nil end
  local okH, list, pos = pcall(Wk.history)
  if not okH or not isTable(list) then return nil end
  local hub = isTable(NS.Hub) and NS.Hub.KIND or "hub"
  for i = tonumber(pos) or #list, 1, -1 do
    local e = list[i]
    if isTable(e) and e.kind ~= hub then return e end
  end
  return nil
end

-- the hub on: show or hide the one window. Shown, it is on the page the player left (the history's last page, so
-- "Show on map" and then the Compendium button bring that page back), else Home. Hidden: the window closes, only
-- while it shows a page (on the map or another view, "close the Compendium" leaves the window alone).
local function hubToggle(show)
  Comp.hideOld()
  if show == nil then show = not hubShown() end
  if not show then
    if hubShown() then
      local Win = NS.Window
      if isTable(Win) and isFn(Win.toggle) then pcall(Win.toggle, false) end
    end
    return false
  end
  local e = lastPage()
  if e then hubGo(e.kind, e.id, e.variant, e.tab) else hubGo("home") end
  return hubShown()
end

function Comp.shown()
  if hubOn() then return hubShown() end
  if not o then return false end
  local ok, s = call(o.frame, "IsShown")
  return ok and s == true
end
function Comp.frame()
  if hubOn() then return windowFrame() end
  return o and o.frame or nil
end

function Comp.toggle(show)
  if hubOn() then return hubToggle(show) end
  if not (isTable(K()) and isFn(CreateFrame) and isTable(NS.Wiki) and isTable(NS.WikiPage)) then return false end
  if show == nil then show = not Comp.shown() end
  if show then
    if not o then
      local ok, res = pcall(build)
      if not ok or not isTable(res) then caught("building the Compendium", res) return false end
      o = res                          -- Comp.built answers it (the facade's __index, above)
    end
    if not W().current() then
      opening = true
      pcall(W().open, "home")
      opening = false
    end
    if not Comp.shown() then
      Comp.log.opened = Comp.log.opened + 1
      call(o.frame, "Show")
      call(o.frame, "Raise")
      Comp.view.shown = true
      Comp.keys()
    end
    paint("page")
    return true
  end
  if o and Comp.shown() then call(o.frame, "Hide") end
  return false
end

function Comp.open(kind, id, variant, tab)
  if hubOn() then                      -- one window: the page in Candle's window, through the one way to move
    Comp.hideOld()
    return hubGo(kind, id, variant, tab)
  end
  if not isTable(NS.Wiki) then return false end
  opening = true
  local ok, res = pcall(NS.Wiki.open, kind, id, variant, tab)
  opening = false
  if not (ok and res) then return false end
  return Comp.toggle(true)
end

-- an item the client had not loaded has arrived (Skin.item asked for it): its icon can be drawn now. One repaint of
-- the page in place a moment later, however many arrive together.
local itemPending = false
function Comp.itemArrived()
  if hubOn() then                      -- the page lives in the wiki view: it lays itself out again
    local V = view()
    if V and isFn(V.itemArrived) then V.itemArrived() end
    return
  end
  if not (o and Comp.shown()) or itemPending then return end
  local T = rawget(_G, "C_Timer")
  local function run()
    itemPending = false
    if o and Comp.shown() then
      local ok, err = pcall(o.page.Layout, o.page)
      if not ok then caught("the Compendium's icons", err) end
    end
  end
  if isTable(T) and isFn(T.After) then
    itemPending = true
    if not pcall(T.After, 0.2, run) then run() end
  else
    run()
  end
end
if isTable(NS.Skin) and isFn(NS.Skin.onItem) then NS.Skin.onItem(function() Comp.itemArrived() end) end

-- (M1-236) the small face taken late: this frame is a window of its own, which the main window's full paint never
-- draws. Shown, it paints itself in full again after every part has laid itself out (last = true): the bar, the
-- crumbs, the tree, and the page in place (its scroll and its lists' state kept, as when its data fills in).
-- With the hub on the page lives in Candle's window, whose own paint draws it (WikiView.lua).
if isTable(NS.Skin) and isFn(NS.Skin.onSmallFace) then
  NS.Skin.onSmallFace(function()
    if hubOn() or not (o and Comp.shown()) then return end
    paint("refresh")
  end, true)
end
