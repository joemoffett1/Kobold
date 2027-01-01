-- Kobold's Candle: the hub's top bar (slice S02 of the one-window plan, 2026-12-13; S12 adds the crumbs' lists).
-- DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua) does. The contract is in notes/hub.md
-- ("The top bar's model"); how this file works is in notes/hub-bar.md. NOT SEEN IN GAME: nothing here has been tried
-- in the game.
--
-- It fills the slot "bar" (NS.Hub.slot{ key = "bar", build, layout, paint, hide }, registered at load) and draws what
-- NS.HubBarData.model(host) answers, left to right, as the mock-up's hub_0.png (hub-a-spec.md parts 2 to 7):
--   the book (Home), Back, Forward, Quest index on the map, the crumbs (with arrows for menus), the search box,
--   "About this zone" on the map or "Map" on a page or a view, a small Settings chip, Close.
--
--   NS.HubBar.onText(fn)     fn(text, userInput) on every change of the search box's text (S14 listens; userInput false
--                            when sync() or the state wrote it)
--   NS.HubBar.sync()         writes the state's search text into the box, never while the box has the keyboard
--                            (S01b calls it from the window's OnHide)
--   NS.HubBar.menuPress(crumb, arrowButton)   (S12) a crumb's small arrow pressed: its list opens under it, or closes
--   NS.HubBar.menuOpen / menuClose / menuShown / menuPick / menuSwap / menuScroll / menuPlace / menuFollow / menuTip
--                            the list (S12; notes/hub-bar.md)
--   NS.HubBar.menuView, menuLog                what the list last drew; its counts (tests, /candle view)
--   NS.HubBar.view           what the last paint drew (tests read it)
--   NS.HubBar.built()        the built parts (tests)
--
-- The rules this file keeps (CLAUDE.md, hard rules):
--   * The search box is NS.Panel.searchBox(parent, host.state, { commit = "enter", ... }): typing changes nothing on
--     the screen, Enter opens the Search view. It never takes the keyboard when the window opens (no focus call
--     anywhere here), and a paint never takes it away (a paint never sets its text, hides it or clears its focus).
--   * Never one text beside another by an estimated width: each crumb is anchored to the RIGHT edge of the one before
--     (as Compendium.lua's paintCrumb does), the buttons hug their labels, and the crumbs lie in a clipping frame whose
--     right edge is anchored to the search box's left: a long trail is cut, never drawn over the box. The only
--     arithmetic on widths is how wide the box is and how short each crumb is cut, from the client's own measure
--     (GetStringWidth through Skin.textWidth).
--   * Name no function `click` (tests/lua/noauto_test.lua, rule 6): presses are `press`.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubBar = NS.HubBar or {}
NS.HubBar = HubBar

local type, ipairs, pcall, tostring, tonumber, rawget = type, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

-- The mock-up's numbers (hub-a-spec.md part 2: 14 px padding, 12 between items; the search box 29 high). The height
-- was the mock-up's 52; since 2026-12-14 it is 38 (NS.Hub.SIZE.bar is the one the window lays out by): the owner asked
-- for a bigger map with the room taken "from the margins at the top", and the 14 it gave up are the strip under the
-- map. Everything in the bar is centred on its middle line, so nothing else moved; the Home button is 30 (was 32).
HubBar.SIZE = {
  h = 38, pad = 12, gap = 12, near = 8,          -- the bar's height; its padding; between items; between close neighbours
  homeW = 26, homeH = 30, book = 24,            -- Open pages, option D in map-books.html
  sq = 24, close = 30, cross = 9,            -- Back and Forward; Close (the mock-up's 31 px box) and its thin cross
  icon = 16, ruleH = 18,                     -- (M1-243) an icon button's glyph; the thin rule between Zoom and the icons
  boxH = 29, boxMin = 220, pageBox = 230, compactBox = 320,        -- the search box: its height, its least width on the map, its width on a page
  typeW = 100, textL = 132, glassX = 110, glass = 13,          -- the box's text inset past the magnifier; where the magnifier is; its ring
  crumbH = 26, crumbGap = 6, arrowGap = 5, arrowW = 9, arrowH = 14,   -- (M1-236) the gaps were 8 and 8: the wider small face
  crumbSize = 13,                                -- the crumbs' type: (M1-243, the hub's mix) 13 px in the text face, where you are too (was 14, where you are in Friz)
  crumbKeep = 90,                                -- (M1-238) what where-you-are keeps when it is cut for the coordinates' numbers
  crumbSlack = 8,                                -- (M1-238) air kept after the trail on the map: where you are never ends at the clip's very edge
  btnPadX = 12, btnPadY = 6, chipPadX = 8, chipPadY = 4,
}
HubBar.GLASS = "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga"   -- the magnifier's ring: our own art
HubBar.NAME = "KoboldsCandleHubSearch"
local BOOK_ART = "Interface\\AddOns\\KoboldsCandle\\Art\\book_"
HubBar.SEP = "\226\128\186"                                        -- the crumbs' separator, as the window's own crumb
HubBar.DOTS = "..."                                                -- (M1-238) the crumb that stands for the ones put away
HubBar.DOTS_TIP = "The places above this one: click for them."
HubBar.RESTORE = "Exit full screen"                                -- (M1-238) shown only while the window is full screen
HubBar.view = {}
-- (M1-241) the bar on the map narrower than all its buttons (a window cut at the map's right edge): these go into
-- the More list at the bar's right end, in this order, only as many as the bar needs (HubBar.arrange)
HubBar.OVER = { "settings", "about", "questIndex", "zoom", "marks", "floor", "note" }
HubBar.MORE_TIP = "More: what this narrow bar has no room for."
HubBar.COORDS_OVER = 3     -- the first this many of HubBar.OVER go into More before the coordinates go
HubBar.paints = 0

local o = nil            -- the built bar (one window, one bar)
-- One edit box and one set of buttons serve every view. Switch their ink in
-- place, including changes made while the wiki stays on the same page.
local warm
function HubBar.palette()
  local Sk=K()
  if not warm then
    warm=setmetatable({
      hubBar={.070,.056,.047},hubWell={.039,.032,.026},
      hubPanel={.115,.091,.073},hubPanel2={.145,.116,.090},
      hubLine={.30,.245,.16},hubLine2={.19,.154,.104},
      hubFrame={.49,.41,.25},hubDim={.72,.65,.52},
      hubFaint={.61,.55,.45},hubText={.92,.86,.76},
      hubGold={.91,.74,.43},close={.115,.095,.078},closeHover={.34,.18,.12}
    },{__index=Sk.C})
  end
  return warm
end
local function colours()
  return o and o.model and o.model.box == "wiki" and HubBar.palette() or K().C
end
local textFns = {}
local arrowPiece = setmetatable({}, { __mode = "k" })   -- a crumb's small arrow -> its piece (our own frames)
-- what each small arrow lists, its tooltip (S12 fix round: siblings, the spec's part 4)
HubBar.MENU_TIPS = { world = "Every place, by continent", continent = "The continents",
  zone = "The places of this continent" }
HubBar.MENU_TIP = HubBar.MENU_TIPS.zone
local function menuTip(c)
  local lv = isTable(c) and c.level or nil
  if lv == nil and isTable(c) then lv = (c.menu == "world" and "world") or (c.menu == "continents" and "continent") or "zone" end
  return HubBar.MENU_TIPS[lv] or HubBar.MENU_TIP
end
HubBar.menuTip = menuTip

function HubBar.built() return o end

---------------------------------------------------------------------------------------------------------------
-- Small parts
---------------------------------------------------------------------------------------------------------------

local function tip(owner, lines) if isTable(K()) then pcall(K().tipShow, owner, lines) end end
local function untip() if isTable(K()) then pcall(K().tipHide) end end

local function setScript(f, name, fn) if isTable(f) and isFn(f.SetScript) then pcall(f.SetScript, f, name, fn) end end
local function hook(f, name, fn) if isTable(f) and isFn(f.HookScript) then pcall(f.HookScript, f, name, fn) end end

-- the client's width of a font string's text (Skin.textWidth: GetStringWidth, else its estimate with no client; the
-- estimate is at the role's own size, so it is scaled when the text was given another size)
local function measure(fs, role, size)
  local Sk = K()
  if not (isTable(Sk) and isFn(Sk.textWidth)) then return 0 end
  local ok, wd, how = pcall(Sk.textWidth, fs, role)
  if not (ok and type(wd) == "number" and wd > 0) then return 0 end
  if how == "estimate" and type(size) == "number" and isFn(Sk.faceOf) then
    local okF, face = pcall(Sk.faceOf, role)
    if okF and isTable(face) and type(face[2]) == "number" and face[2] > 0 then wd = wd * size / face[2] end
  end
  return wd
end

-- A button of ours: a box with an edge, gold on hover; `on` false dims it and its press does nothing.
-- kind "square": a fixed size with its text centred; kind "hug": the button is drawn around its label (no width is
-- estimated: the label is placed, the button follows it). -> rec { b, fs, bg, edge, on, hover, paint, place, width }
local function button(parent, kind, text, role, onPress, tipLines, w, h)
  local Sk, C, Z = K(), K().C, HubBar.SIZE
  local rec = { on = true, hover = false, role = role, kind = kind }
  local b = CreateFrame("Button", nil, parent)
  rec.b = b
  rec.fs = Sk.text(b, role, C.hubText)
  call(rec.fs, "SetText", text or "")
  local padX = kind == "chip" and Z.chipPadX or Z.btnPadX
  local padY = kind == "chip" and Z.chipPadY or Z.btnPadY
  rec.padX, rec.padY = padX, padY
  local fixed = kind == "square" or kind == "icon"
  if kind == "icon" then call(rec.fs, "Hide") end           -- (M1-243) its word is kept for the More list and tests, never drawn
  if fixed then
    call(b, "SetSize", w, h)
    call(rec.fs, "SetJustifyH", "CENTER")
    call(rec.fs, "SetPoint", "CENTER", b, "CENTER", 0, 0)
  else
    call(b, "SetPoint", "TOPLEFT", rec.fs, "TOPLEFT", -padX, padY)
    call(b, "SetPoint", "BOTTOMRIGHT", rec.fs, "BOTTOMRIGHT", padX, -padY)
  end
  rec.bg = Sk.rect(b, C.hubPanel, "BACKGROUND")
  call(rec.bg, "SetAllPoints", b)
  rec.edge = Sk.edge(b, C.hubLine)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  function rec.paint()
    local C = colours()
    local lit = rec.on
    if kind == "icon" then
      -- (M1-243, the hub's mix) no edge and no fill; under the mouse the well's fill and the glyph in the title's colour
      Sk.edgeColour(rec.edge, C.hubLine, 0)
      Sk.fill(rec.bg, C.hubWell, (lit and rec.hover) and 1 or 0)
      if rec.glyph then
        local g = (lit and rec.hover) and (C.hubTitle or C.hubText) or (lit and C.hubDim or C.hubFaint)
        call(rec.glyph, "SetVertexColor", g[1], g[2], g[3], lit and 1 or 0.45)
      end
      return
    end
    Sk.edgeColour(rec.edge, (lit and rec.hover) and C.hubGold or C.hubLine, lit and 1 or 0.5)
    local bg = (lit and rec.hover) and C.hubPanel2 or C.hubPanel
    if rec == o.close and C.close then bg = rec.hover and C.closeHover or C.close end
    -- (M1-238) rec.lit: the button whose menu is open (Marks) wears the chosen chip's colours
    local chosen = lit and rec.lit == true
    if chosen then bg = C.hubAccent end
    Sk.fill(rec.bg, bg, lit and 1 or 0.5)
    local ink = lit and ((kind == "square") and C.hubDim or C.hubText) or C.hubFaint
    if chosen then
      ink = C.hubOnAccent
      Sk.edgeColour(rec.edge, C.hubGold, 1)
    end
    Sk.ink(rec.fs, ink, lit and 1 or 0.45)
    -- a mark drawn from textures in place of a letter (Close's cross): the label's colour, gold under the mouse
    for _, t in ipairs(rec.marks or {}) do Sk.fill(t, (lit and rec.hover) and C.hubGold or ink, lit and 1 or 0.45) end
    local soft = tonumber(HubBar.CROSS_SOFT) or 0
    for _, t in ipairs(rec.softMarks or {}) do Sk.fill(t, (lit and rec.hover) and C.hubGold or ink, (lit and 1 or 0.45) * soft) end
    -- (M1-238) a look of the button's own, painted over this one (the note mark's gold letter: HubMapTools.lua)
    if isFn(rec.after) then
      local ok, err = pcall(rec.after, rec, C)
      if not ok then caught("the hub's top bar (a button's own look)", err) end
    end
  end
  -- hug: where the BUTTON's edge goes; its label is put inside it by the padding
  function rec.place(point, rel, relPoint, x, y)
    if fixed then
      call(b, "ClearAllPoints")
      call(b, "SetPoint", point, rel, relPoint or point, x or 0, y or 0)
      return
    end
    local dx = point:find("LEFT") and padX or (point:find("RIGHT") and -padX or 0)
    call(rec.fs, "ClearAllPoints")
    call(rec.fs, "SetPoint", point, rel, relPoint or point, (x or 0) + dx, y or 0)
  end
  function rec.width()
    if fixed then return w end
    return measure(rec.fs, role) + 2 * padX
  end
  setScript(b, "OnClick", function()
    if not rec.on or not isFn(onPress) then return end
    local ok, err = pcall(onPress, rec)
    if not ok then caught("the hub's top bar (" .. tostring(text) .. ")", err) end
  end)
  setScript(b, "OnEnter", function(me)
    rec.hover = true
    rec.paint()
    local lines = isFn(tipLines) and tipLines(rec) or tipLines
    if isTable(lines) then tip(me, lines) end
  end)
  setScript(b, "OnLeave", function() rec.hover = false rec.paint() untip() end)
  rec.paint()
  return rec
end
HubBar.button = button     -- (M1-238) the map's tools on this bar are built from the same button (HubMapTools.lua)

-- (M1-243, the hub's mix) Quest index, About this zone and Settings are icon buttons: a square of SIZE.sq with a line
-- glyph of our own art (tools/make_art.py) in its middle, SIZE.icon big; its tooltip says what it is. The button's
-- word stays on rec.fs (hidden), so the More list, the tests and HubBar.action read it as before.
HubBar.ICONS = { questIndex = "icon_qindex", about = "icon_info", settings = "icon_cog" }
HubBar.ICON_ART = "Interface\\AddOns\\KoboldsCandle\\Art\\"
local function iconButton(parent, key, text, onPress, tipLines)
  local Z = HubBar.SIZE
  local rec = button(parent, "icon", text, "button", onPress, tipLines, Z.sq, Z.sq)
  local okT, g = pcall(rec.b.CreateTexture, rec.b, nil, "ARTWORK")
  if okT and g then
    rec.glyph = g
    call(g, "SetTexture", HubBar.ICON_ART .. HubBar.ICONS[key] .. ".tga")
    call(g, "SetSize", Z.icon, Z.icon)
    call(g, "SetPoint", "CENTER", rec.b, "CENTER", 0, 0)
  end
  rec.icon = HubBar.ICONS[key]
  rec.paint()
  return rec
end

-- A thin cross (the mock-up's Close) drawn from 1 px squares of ours, two diagonals of `size` steps on whole pixels:
-- the kit has no cross glyph and the letter X in our faces is not thin. Painted by rec.paint as the label would be.
-- S11: a bare 1 px stair reads as dotted (blotchy) beside the mock-up's smooth line; each step now also has a
-- softer square beside it (HubBar.CROSS_SOFT of the colour's alpha, toward the cross's middle), drawn on whole
-- pixels too, so the stroke reads as one line. Not seen in game.
HubBar.CROSS_SOFT = 0.45
local function crossOf(rec, size)
  local Sk = K()
  rec.marks, rec.softMarks = {}, {}
  -- whole pixels from the box's corner (the box is even, so it sits on whole pixels in the bar), and with an
  -- odd size both diagonals share the middle square
  local at = floor((HubBar.SIZE.close - size) / 2)
  local C = Sk.C.hubDim
  for i = 0, size - 1 do
    for k, x in ipairs({ i, size - 1 - i }) do
      local t = Sk.rect(rec.b, C, "ARTWORK")
      call(t, "SetSize", 1, 1)
      call(t, "SetPoint", "TOPLEFT", rec.b, "TOPLEFT", at + x, -(at + i))
      rec.marks[#rec.marks + 1] = t
      if i < size - 1 then                              -- the soft square: below the step, on the stroke's line
        local s = Sk.rect(rec.b, C, "ARTWORK", nil, HubBar.CROSS_SOFT)
        call(s, "SetSize", 1, 1)
        call(s, "SetPoint", "TOPLEFT", rec.b, "TOPLEFT", at + x, -(at + i + 1))
        rec.softMarks[#rec.softMarks + 1] = s
      end
    end
  end
  rec.paint()
end

local function setOn(rec, on)
  on = on == true
  if rec.on == on then return end
  rec.on = on
  rec.paint()
end

local function hub() local H = NS.Hub return isTable(H) and H or nil end

-- Hub's own ways to move: each press goes through NS.Hub (the one history), never to the window directly
local function hubCall(name, ...)
  local H = hub()
  if not (H and isFn(H[name])) then return false end
  local ok, res = pcall(H[name], ...)
  if not ok then caught("the hub's top bar (" .. name .. ")", res) return false end
  return res
end

---------------------------------------------------------------------------------------------------------------
-- The crumbs: a pool of pieces, each anchored to the right edge of the one before
---------------------------------------------------------------------------------------------------------------

-- the small arrow after a crumb: a down-pointing triangle of three rects (no glyph a font may lack, no game texture)
local function arrowOf(parent)
  local Sk, C, Z = K(), K().C, HubBar.SIZE
  local a = CreateFrame("Button", nil, parent)
  call(a, "SetSize", Z.arrowW, Z.arrowH)
  local parts = {}
  for i, wd in ipairs({ 5, 3, 1 }) do
    local t = Sk.rect(a, C.hubFaint, "ARTWORK")
    call(t, "SetSize", wd, 1)
    call(t, "SetPoint", "TOP", a, "TOP", 0, -(5 + i))
    parts[i] = t
  end
  call(a, "EnableMouse", isFn(HubBar.menuPress))
  return a, parts
end

HubBar.arrowOf = arrowOf

local function crumbPiece(i)
  local p = o.pieces[i]
  if p then return p end
  local Sk, C = K(), K().C
  p = { i = i }
  local Z = HubBar.SIZE
  p.sep = Sk.text(o.clip, "wkCrumb", C.hubFaint)
  Sk.font(p.sep, "wkCrumb", Z.crumbSize)
  call(p.sep, "SetText", HubBar.SEP)
  p.fs = Sk.text(o.clip, "wkCrumb", C.hubDim)
  Sk.font(p.fs, "wkCrumb", Z.crumbSize)
  p.role = "wkCrumb"
  p.b = CreateFrame("Button", nil, o.clip)
  call(p.b, "SetPoint", "TOPLEFT", p.fs, "TOPLEFT", -2, 2)
  call(p.b, "SetPoint", "BOTTOMRIGHT", p.fs, "BOTTOMRIGHT", 2, -2)
  call(p.b, "EnableMouse", true)
  if isFn(p.b.RegisterForClicks) then pcall(p.b.RegisterForClicks, p.b, "LeftButtonUp") end
  setScript(p.b, "OnClick", function()
    local ok, err = pcall(HubBar.pressCrumb, p.crumb)
    if not ok then caught("the hub's top bar (a crumb)", err) end
  end)
  setScript(p.b, "OnEnter", function(me)
    local c = p.crumb
    if not (isTable(c) and c.open) then return end
    Sk.ink(p.fs, colours().hubGold)
    tip(me, { { text = tostring(c.text) }, { text = c.zone and "Show this map." or "Open this page.", colour = C.hubDim } })
  end)
  setScript(p.b, "OnLeave", function()
    local c = p.crumb
    local ink = colours()
    if isTable(c) then Sk.ink(p.fs, c.current and ink.hubText or ink.hubDim) end
    untip()
  end)
  -- the small arrow: its list (S12, HubBar.menuPress); it takes the mouse only while HubBar.menuPress exists
  p.arrow, p.arrowParts = arrowOf(o.clip)
  arrowPiece[p.arrow] = p
  setScript(p.arrow, "OnEnter", function(me)
    if not isFn(HubBar.menuPress) then return end
    for _, t in ipairs(p.arrowParts or {}) do Sk.fill(t, C.hubGold) end
    tip(me, { { text = menuTip(p.crumb) } })
  end)
  setScript(p.arrow, "OnLeave", function()
    for _, t in ipairs(p.arrowParts or {}) do Sk.fill(t, C.hubFaint) end
    untip()
  end)
  setScript(p.arrow, "OnClick", function(me)
    local fn = HubBar.menuPress
    if not isFn(fn) then return end
    local ok, err = pcall(fn, p.crumb, me)
    if not ok then caught("the hub's top bar (a crumb's list)", err) end
  end)
  o.pieces[i] = p
  return p
end

-- A crumb pressed: on the map, a step of our map (the window shows that map); on a page, that page (Hub.go)
function HubBar.pressCrumb(c)
  if not (isTable(c) and c.open) then return false end
  if c.section then
    local page=NS.WikiView and NS.WikiView.page
    local model=page and page.model
    if not model or c.section~=model.sectionLabel or not model.sectionParent
      or c.visit~=NS.Wiki.visit() then return false end
    return NS.Redesign.activate(model.sectionParent)~=false
  end
  if c.zone and o and o.where == "hub" then
    local host = o.host
    if isTable(host) and isFn(host.openZone) then
      local ok, res = pcall(host.openZone, c.zone)
      if not ok then caught("the hub's top bar (a map step)", res) return false end
      return res == true
    end
    local ok, why = hubCall("showOnMap", { zone = c.zone, map = c.map, label = c.text })
    return ok == true, why
  end
  if isTable(c.link) and type(c.link.kind) == "string" then
    return hubCall("go", c.link.kind, c.link.id, c.link.variant, c.link.tab) == true
  end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- (S12) A crumb's list: what its small arrow drops (hub-a-spec.md part 4; notes/hub-bar.md "The crumbs' lists")
---------------------------------------------------------------------------------------------------------------
-- The lines come from NS.HubBarData.menu(crumb, host [, nil, into]). The list is a popup of the window's
-- (NS.Window.popup(frame, onClose, "crumbs")): one popup at a time, so it and the suggestions under the search box are
-- never open together (opening one closes the other through the window), a click outside or Escape closes it. Each
-- line is its own button a level above the list's frame, its hover a BACKGROUND fill shown on enter, the shelf's hover
-- tone on the shelf's ground (a HIGHLIGHT texture draws over the text in the game). Built on the first press only:
-- with the hub off nothing of it exists.
-- The narrowing box takes the keyboard only when the player clicks it: never when the list opens (a search box that has
-- the keyboard keeps it), never lost to a repaint (narrowing repaints the lines and the list's height only; nothing
-- here sets its text, hides it or clears its focus while it is typed in). Escape in it clears what was typed, then
-- gives the keyboard back and closes the list; Enter gives the keyboard back and picks the first place listed.
-- The list closing gives it back.
-- A line picked: on the map our map shows that place (host.openZone: the window's "pick", so one step on the history,
-- Back returns to the zone before); on a page that place's page (Hub.go). The place shown now (gold) does nothing. A
-- continent's line swaps the same list in place to that continent's places ("‹ Continents" swaps it back).
-- The map following the CHARACTER into a new zone (the state's zoneHow "follow") never closes an open list: the list
-- stays as it is, its gold line moves (review S12, MF1). A change the player made (a pick, a map click, Back, another
-- view) closes it.
HubBar.MENU = {
  w = 300, minW = 200,             -- the list's width (the mock-up's .crmenu: 200 at least)
  row = 22, pad = 6, boxH = 22, gap = 6,
  margin = 8, below = 2,           -- kept from the window's edges; under the bar
  thumb = 4, nameX = 14, headX = 8, countGap = 8, countR = 8,
}
HubBar.menuLog = { opened = 0, closed = 0, picks = 0, moved = 0, swaps = 0, follows = 0, narrowed = 0, paints = 0,
  refused = 0, last = "none yet" }
HubBar.menuView = { shown = false }

local mo = nil           -- the list (built on the first press)
local menuPaint

local function winFrame()
  local W = NS.Window
  return isTable(W) and isFn(W.frame) and W.frame() or nil
end
local function num(fr, m)
  if not isTable(fr) then return nil end
  local ok, v = call(fr, m)
  if ok and type(v) == "number" then return v end
  return nil
end
local function HD() local D = NS.HubBarData return isTable(D) and D or nil end

-- Where the list goes, in the window's units from its top left (y downwards): under the bar, its left edge at its
-- crumb's left (left: nil when the client cannot say), never past the window's right or bottom edge; as many whole
-- lines as the room holds (the rest scrolls). n: the lines to show. -> x, y, w, h, rows (h: for those rows)
function HubBar.menuPlace(left, winW, winH, n)
  local M = HubBar.MENU
  local H = NS.Hub
  local barH = ((isTable(H) and isTable(H.SIZE) and H.SIZE.bar) or HubBar.SIZE.h) + ((isTable(H) and tonumber(H.EDGE)) or 1)
  local y = barH + M.below
  local w = M.w
  if type(winW) == "number" and winW > 0 then w = max(M.minW, min(M.w, winW - 2 * M.margin)) end
  local x = floor(type(left) == "number" and left or M.margin)
  if type(winW) == "number" and winW > 0 then x = min(x, floor(winW - M.margin - w)) end
  x = max(M.margin, x)
  local top = M.pad + M.boxH + M.gap
  local room = ((type(winH) == "number" and winH > 0) and winH or 740) - y - M.margin
  local fit = max(1, floor((room - top - M.pad) / M.row))
  local rows = max(1, min(tonumber(n) or 1, fit))
  return x, y, w, top + rows * M.row + M.pad, rows
end

-- where the list's first line starts: under the narrowing box, or (M1-241) at the top for a list opened without one
-- (More: a handful of buttons, nothing to narrow)
local function linesTop()
  local M = HubBar.MENU
  if mo and mo.noBox then return M.pad end
  return M.pad + M.boxH + M.gap
end

-- the list's height for `rows` lines (its top stays where it is: the frame hangs from its TOPLEFT)
local function menuHeight(rows)
  local M = HubBar.MENU
  return linesTop() + max(1, rows) * M.row + M.pad
end

-- the list's parts (tests, scenes): its frame, its narrowing box, its line buttons, its thumb
function HubBar.menuFrame() return mo and mo.frame or nil end
function HubBar.menuBox() return mo and mo.box or nil end
function HubBar.menuRows() return mo and mo.rows or {} end
function HubBar.menuThumb() return mo and mo.thumb or nil end

function HubBar.menuShown()
  if not (mo and mo.frame) then return false end
  local W = NS.Window
  return isTable(W) and isFn(W.popupShown) and W.popupShown() == mo.frame or false
end

function HubBar.menuClose(why)
  if not HubBar.menuShown() then return false end
  return NS.Window.popupClose(mo.frame, why or "asked") == true
end

-- the list's own close, whatever closed it (the window calls it once): the keyboard goes back with it
local function menuOnClose(why)
  if mo then
    if mo.box then call(mo.box, "ClearFocus") end
    mo.piece, mo.crumb, mo.into = nil, nil, nil
  end
  local L = HubBar.menuLog
  L.closed = L.closed + 1
  L.last = "closed (" .. tostring(why) .. ")"
  HubBar.menuView.shown = false
end

local function menuRow(i)
  local r = mo.rows[i]
  if r then return r end
  local Sk, C, M = K(), K().C, HubBar.MENU
  r = {}
  local b = CreateFrame("Button", nil, mo.frame)
  r.b = b
  r.bg = Sk.rect(b, C.hubPanel2, "BACKGROUND")            -- the hover: the shelf's tone, under the text, shown on enter
  call(r.bg, "SetAllPoints", b)
  call(r.bg, "Hide")
  r.count = Sk.text(b, "pgSub", C.hubDim)                  -- done / total, in its own column at the right
  call(r.count, "SetJustifyH", "RIGHT")
  call(r.count, "SetPoint", "RIGHT", b, "RIGHT", -M.countR, 0)
  r.fs = Sk.text(b, "body", C.hubText)
  call(r.fs, "SetJustifyH", "LEFT")
  call(r.fs, "SetWordWrap", false)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  setScript(b, "OnClick", function()
    local l = r.line
    if not (isTable(l) and not l.head) then return end
    local ok, err = pcall(HubBar.menuPick, l)
    if not ok then caught("the hub's top bar (a place in a crumb's list)", err) end
  end)
  setScript(b, "OnEnter", function() if isTable(r.line) and not r.line.head then call(r.bg, "Show") end end)
  setScript(b, "OnLeave", function() call(r.bg, "Hide") end)
  mo.rows[i] = r
  return r
end

local function menuBuild()
  local Sk, C, M = K(), K().C, HubBar.MENU
  mo = { rows = {}, off = 0, typed = "", fit = 1 }
  local f = CreateFrame("Frame", nil, winFrame() or (o and o.frame) or UIParent)
  mo.frame = f
  call(f, "Hide")
  call(f, "SetSize", M.w, 100)
  call(f, "EnableMouse", true)                             -- a click on the list's own ground is not "outside"
  call(f, "EnableMouseWheel", true)
  call(f, "SetClipsChildren", true)
  mo.bg = Sk.rect(f, C.hubWin, "BACKGROUND")               -- the shelf's ground, so its hover tone reads the same
  call(mo.bg, "SetAllPoints", f)
  mo.edge = Sk.edge(f, C.hubGold)                          -- the mock-up's gold border
  setScript(f, "OnMouseWheel", function(_, d) HubBar.menuScroll(-(tonumber(d) or 0) * 3) end)
  setScript(f, "OnHide", function() if mo and mo.box then call(mo.box, "ClearFocus") end end)
  -- the narrowing box (the old zone list's filter box): the keyboard only on the player's click
  local b = CreateFrame("EditBox", nil, f)
  mo.box = b
  call(b, "SetAutoFocus", false)
  call(b, "SetMaxLetters", 40)
  call(b, "SetTextInsets", 8, 8, 0, 0)
  call(b, "SetHeight", M.boxH)
  call(b, "SetPoint", "TOPLEFT", f, "TOPLEFT", M.pad, -M.pad)
  call(b, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -M.pad, -M.pad)
  Sk.font(b, "input")
  call(b, "SetTextColor", C.hubText[1], C.hubText[2], C.hubText[3], 1)
  mo.boxBg = Sk.rect(b, C.hubWell, "BACKGROUND")
  call(mo.boxBg, "SetAllPoints", b)
  mo.boxEdge = Sk.edge(b, C.hubLine)
  mo.hint = Sk.text(b, "input", C.hubFaint, "ARTWORK")
  local D = HD()
  call(mo.hint, "SetText", D and D.FIND_HINT or "Type to narrow the list")
  call(mo.hint, "SetPoint", "LEFT", b, "LEFT", 8, 0)
  call(mo.hint, "SetPoint", "RIGHT", b, "RIGHT", -8, 0)
  setScript(b, "OnMouseDown", function(me) call(me, "SetFocus") end)
  hook(b, "OnEditFocusGained", function() Sk.edgeColour(mo.boxEdge, C.hubGold) end)
  hook(b, "OnEditFocusLost", function() Sk.edgeColour(mo.boxEdge, C.hubLine) end)
  setScript(b, "OnTextChanged", function(me, user)
    local ok, t = call(me, "GetText")
    t = (ok and type(t) == "string") and t or ""
    call(mo.hint, "SetShown", t == "")
    if user == false or t == mo.typed then return end
    mo.typed, mo.off = t, 0
    HubBar.menuLog.narrowed = HubBar.menuLog.narrowed + 1
    menuPaint()                                            -- the lines and the list's height only: the box untouched
  end)
  -- Escape: what was typed is cleared (the keyboard stays); with nothing typed the keyboard goes back and the list
  -- closes (the old zone list's way, notes/hub-open-close.md: the box answers Escape itself)
  setScript(b, "OnEscapePressed", function(me)
    local ok, t = call(me, "GetText")
    if ok and type(t) == "string" and t ~= "" then
      call(me, "SetText", "")
      call(mo.hint, "Show")
      mo.typed, mo.off = "", 0
      menuPaint()
    else
      call(me, "ClearFocus")
      HubBar.menuClose("escape")
    end
  end)
  -- Enter: the keyboard back; with something typed the first place listed is picked
  setScript(b, "OnEnterPressed", function(me)
    call(me, "ClearFocus")
    local Dd = HD()
    if not (Dd and mo.list and tostring(mo.typed):match("%S")) then return end
    local lines = Dd.narrow(mo.list, mo.typed)
    local l = mo.crumb and mo.crumb.options and lines[1] or Dd.first(lines)
    if l then HubBar.menuPick(l) end
  end)
  -- where in the list the lines shown are (no mouse; the wheel scrolls): a plain thumb on a faint track
  mo.track = Sk.rect(f, C.hubLine, "BORDER")
  call(mo.track, "SetWidth", M.thumb)
  call(mo.track, "Hide")
  mo.thumb = Sk.rect(f, C.hubDim, "ARTWORK")
  call(mo.thumb, "SetWidth", M.thumb)
  call(mo.thumb, "Hide")
  -- the counts arrive in Counts' own slices: the lines shown are painted again when one of theirs is done
  local Cn = NS.Counts
  if isTable(Cn) and isFn(Cn.onChange) then
    pcall(Cn.onChange, function(keys)
      if not (HubBar.menuShown() and isTable(keys)) then return end
      local want = {}
      for _, r in ipairs(mo.rows) do if isTable(r.line) and r.line.key then want[r.line.key] = true end end
      for _, k in ipairs(keys) do if want[k] then menuPaint() return end end
    end)
  end
end

local function placeRow(r, y, right, lv)
  local M = HubBar.MENU
  call(r.b, "ClearAllPoints")
  call(r.b, "SetPoint", "TOPLEFT", mo.frame, "TOPLEFT", M.pad, -y)
  call(r.b, "SetPoint", "TOPRIGHT", mo.frame, "TOPRIGHT", -right, -y)
  call(r.b, "SetHeight", M.row)
  if lv then call(r.b, "SetFrameLevel", lv + 2) end
  call(r.bg, "Hide")
  call(r.fs, "ClearAllPoints")
end

function menuPaint()
  if not (mo and mo.list) then return end
  local Sk, C, M = K(), K().C, HubBar.MENU
  local D = HD()
  local shown = D and D.narrow(mo.list, mo.typed) or mo.list
  -- as tall as its lines (a narrowed list shrinks, its top stays), at most what the window holds
  local rows = max(1, min(#shown, mo.fit))
  call(mo.frame, "SetHeight", menuHeight(rows))
  local maxOff = max(0, #shown - rows)
  mo.off = max(0, min(mo.off, maxOff))
  local okL, lv = call(mo.frame, "GetFrameLevel")
  lv = (okL and type(lv) == "number") and lv or nil
  if lv then call(mo.box, "SetFrameLevel", lv + 3) end     -- each part a level above the list's own (the popup rule)
  local top = linesTop()
  local scroll = #shown > rows
  local right = M.pad + (scroll and (M.thumb + 3) or 0)
  -- a heading never sits alone at the foot with its lines scrolled out of view: that row stays empty
  local upto = rows
  local foot = shown[mo.off + rows]
  if scroll and foot and foot.head and shown[mo.off + rows + 1] then upto = rows - 1 end
  local drawn, n = {}, 0
  local W = NS.WikiPage
  for i = 1, upto do
    local l = shown[mo.off + i]
    if not l then break end
    n = n + 1
    local r = menuRow(n)
    r.line = l
    if l.pick and not r.highlight then
      r.highlight = Sk.rect(r.b, C.hubGold, "HIGHLIGHT", nil, 0.09)
      call(r.highlight, "SetAllPoints", r.b)
    end
    if r.highlight then call(r.highlight, l.pick and "Show" or "Hide") end
    placeRow(r, top + (i - 1) * M.row, right, lv)
    local text = tostring(l.text or "")
    if isTable(W) and isFn(W.safe) then local okS, s = pcall(W.safe, text) if okS and type(s) == "string" then text = s end end
    local ct = nil
    if l.head then
      Sk.font(r.fs, "pgLabel", 11)
      Sk.ink(r.fs, l.top and C.hubTitle or C.hubDim)     -- a continent's heading (World's list) above its kinds'
      call(r.fs, "SetText", string.upper(text))
      call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", M.headX, -1)
      call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -M.countR, -1)
      call(r.b, "EnableMouse", false)
    else
      if l.swap ~= nil or l.more then ct = HubBar.SEP      -- a continent: its places come in this same list; (M1-238) a list of its own
      elseif D and not (l.back or l.about or l.pick or l.info) and l.kind ~= "continent" then ct = D.count(l.key) end
      Sk.font(r.fs, "body")
      Sk.ink(r.fs, l.cur and C.hubGold or ((l.back or l.about or l.info) and C.hubDim or C.hubText))
      call(r.fs, "SetText", text)
      call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", (l.back and M.headX) or M.nameX, 0)
      -- the name ends at the count's own left edge (never at an estimated width), else at the line's
      if ct then call(r.fs, "SetPoint", "RIGHT", r.count, "LEFT", -M.countGap, 0)
      else call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -M.countR, 0) end
      call(r.b, "EnableMouse", not l.info)            -- (M1-241) a line to read (a map's note in More): no press
    end
    call(r.count, "SetText", ct or "")
    call(r.count, "SetShown", ct ~= nil)
    call(r.fs, "Show")
    call(r.b, "Show")
    drawn[n] = { text = l.text, head = l.head == true, top = l.top == true, cur = l.cur == true, count = ct,
      zone = l.zone, link = l.link, key = l.key, kind = l.kind, swap = l.swap, back = l.back == true,
      about = l.about == true }
  end
  if #shown == 0 then                                      -- nothing matches: one dim line says so (no click)
    n = 1
    local r = menuRow(1)
    r.line = nil
    placeRow(r, top, M.pad, lv)
    Sk.font(r.fs, "body")
    Sk.ink(r.fs, C.hubDim)
    local none = mo.crumb and (mo.crumb.none or (mo.crumb.options and mo.crumb.menu ~= "folded" and "No matching filters")) or nil
    call(r.fs, "SetText", none or ((D and D.NONE) or "No place called \"%s\""):format(tostring(mo.typed)))
    call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", M.nameX, 0)
    call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -M.countR, 0)
    call(r.count, "Hide")
    call(r.b, "EnableMouse", false)
    call(r.fs, "Show")
    call(r.b, "Show")
  end
  for i = n + 1, #mo.rows do
    local r = mo.rows[i]
    r.line = nil
    call(r.b, "Hide")
  end
  if scroll then
    local area = rows * M.row
    local th = max(16, floor(area * rows / #shown))
    local ty = top + ((maxOff > 0) and floor((area - th) * mo.off / maxOff) or 0)
    call(mo.track, "ClearAllPoints")
    call(mo.track, "SetPoint", "TOPRIGHT", mo.frame, "TOPRIGHT", -M.pad, -top)
    call(mo.track, "SetHeight", area)
    call(mo.track, "Show")
    call(mo.thumb, "ClearAllPoints")
    call(mo.thumb, "SetPoint", "TOPRIGHT", mo.frame, "TOPRIGHT", -M.pad, -ty)
    call(mo.thumb, "SetHeight", th)
    call(mo.thumb, "Show")
  else
    call(mo.track, "Hide")
    call(mo.thumb, "Hide")
  end
  HubBar.menuLog.paints = HubBar.menuLog.paints + 1
  local v = HubBar.menuView
  v.lines, v.total, v.all, v.rows, v.off, v.typed, v.scroll = drawn, #shown, #mo.list, rows, mo.off, mo.typed, scroll
  v.none, v.into, v.h, v.box = #shown == 0, mo.into, menuHeight(rows), not mo.noBox
end

-- the lines scrolled by `by` (whole lines; the wheel: 3 a notch) -> true when they moved
function HubBar.menuScroll(by)
  if not (mo and HubBar.menuShown()) then return false end
  local before = mo.off
  mo.off = mo.off + (tonumber(by) or 0)
  menuPaint()
  return mo.off ~= before
end

-- a long list starts scrolled so its gold line is in view
local function offToCurrent(list)
  for i, l in ipairs(list) do
    if l.cur and i > mo.fit then return i - floor(mo.fit / 2) end
  end
  return 0
end

-- the list of a crumb opened under it (arrow: the crumb's small arrow, so the list hangs from that crumb)
-- -> true, or false and why
function HubBar.menuOpen(crumb, arrow)
  local W = NS.Window
  local D = HD()
  if not (o and isTable(crumb) and crumb.menu and D and isTable(W) and isFn(W.popup)) then
    HubBar.menuLog.refused = HubBar.menuLog.refused + 1
    return false, "no list"
  end
  if not winFrame() then                                   -- no window to hang a popup from (nothing is built)
    HubBar.menuLog.refused = HubBar.menuLog.refused + 1
    return false, "no window"
  end
  local list = crumb.options or D.menu(crumb, o.host)
  if not (isTable(list) and #list > 0) then
    HubBar.menuLog.refused = HubBar.menuLog.refused + 1
    return false, "an empty list"
  end
  if HubBar.menuShown() then HubBar.menuClose("another list") end
  if not mo then menuBuild() end
  mo.crumb, mo.list, mo.off, mo.typed, mo.where, mo.into = crumb, list, 0, "", o.where, nil
  mo.here = crumb.here
  mo.piece = arrow and arrowPiece[arrow] or nil
  -- every list opens with an empty box: it is hidden now, so nobody is typing in it (no keyboard taken or lost)
  local okF, has = call(mo.box, "HasFocus")
  local typing = okF and has == true
  if not typing then call(mo.box, "SetText", "") call(mo.hint, "Show") end
  -- (M1-241) a list of a handful of lines (More) has no narrowing box: hidden here, when the list opens, never in a
  -- repaint, and never while it is typed in
  mo.noBox = crumb.noBox == true and not typing
  call(mo.box, mo.noBox and "Hide" or "Show")
  -- under its crumb, inside the window (the crumb's left edge read from the client, as the window's own units)
  local wf = winFrame()
  local left
  local fl, wl = num(crumb.anchor or mo.piece and mo.piece.fs, "GetLeft"), num(wf, "GetLeft")
  if fl and wl then left = fl - wl end
  local x, y, w, _, fit = HubBar.menuPlace(left, num(wf, "GetWidth"), num(wf, "GetHeight"), 100000)
  if crumb.anchor then
    local below = NS.SearchView.TOP
    y, fit = y + below, max(1, fit - math.ceil(below / HubBar.MENU.row))
  end
  mo.fit = fit
  mo.off = offToCurrent(list)
  call(mo.frame, "ClearAllPoints")
  call(mo.frame, "SetPoint", "TOPLEFT", wf or o.frame, "TOPLEFT", x, -y)
  call(mo.frame, "SetSize", w, menuHeight(min(#list, fit)))
  local ok, why = W.popup(mo.frame, menuOnClose, "crumbs")
  if not ok then
    HubBar.menuLog.refused = HubBar.menuLog.refused + 1
    return false, why
  end
  local L = HubBar.menuLog
  L.opened = L.opened + 1
  L.last = "open: " .. tostring(crumb.text)
  local v = HubBar.menuView
  v.shown, v.crumb, v.menu, v.x, v.y, v.w, v.left = true, crumb.text, crumb.menu, x, y, w, left
  menuPaint()
  return true
end

-- (M1-236) An open list hung again under its crumb, where the crumb is NOW, and its lines drawn again (what is
-- typed, the scroll place and the keyboard untouched): the small face taken late moved the crumbs it hangs from and
-- changed its lines' letters. The same place menuOpen gives it. Shut: nothing.
function HubBar.menuAgain()
  if not (mo and mo.crumb and HubBar.menuShown()) then return false end
  local wf = winFrame()
  local left
  local fl, wl = num(mo.crumb.anchor or mo.piece and mo.piece.fs, "GetLeft"), num(wf, "GetLeft")
  if fl and wl then left = fl - wl end
  local x, y, w, _, fit = HubBar.menuPlace(left, num(wf, "GetWidth"), num(wf, "GetHeight"), 100000)
  if mo.crumb.anchor then
    local below = NS.SearchView.TOP
    y, fit = y + below, max(1, fit - math.ceil(below / HubBar.MENU.row))
  end
  mo.fit = fit
  call(mo.frame, "ClearAllPoints")
  call(mo.frame, "SetPoint", "TOPLEFT", wf or o.frame, "TOPLEFT", x, -y)
  call(mo.frame, "SetWidth", w)
  local v = HubBar.menuView
  v.x, v.y, v.w, v.left = x, y, w, left
  menuPaint()
  return true
end

-- the open list swapped in place: to a continent's places (into = its map number or "elsewhere"), or back to the
-- continents (into = nil). The player pressed a line, so the narrowing box gives the keyboard back and starts empty.
function HubBar.menuSwap(into)
  local D = HD()
  if not (mo and HubBar.menuShown() and D and mo.crumb) then return false end
  local list = D.menu(mo.crumb, o and o.host, nil, into)
  if not (isTable(list) and #list > 0) then return false end
  call(mo.box, "ClearFocus")
  call(mo.box, "SetText", "")
  call(mo.hint, "Show")
  mo.list, mo.into, mo.typed = list, into, ""
  mo.off = offToCurrent(list)
  local L = HubBar.menuLog
  L.swaps = L.swaps + 1
  L.last = "swapped to " .. tostring(into or "the continents")
  menuPaint()
  return true
end

-- a line picked from a list (the player's act)
function HubBar.menuPick(l)
  if not (isTable(l) and not l.head) then return false end
  local L = HubBar.menuLog
  L.picks = L.picks + 1
  HubBar.menuView.picked = l.text
  if l.swap ~= nil then return HubBar.menuSwap(l.swap) end -- a continent: the same list, its places
  if l.back then return HubBar.menuSwap(nil) end           -- "‹ Continents"
  if l.pick then return HubBar.menuClose("picked") and l.pick() end
  HubBar.menuClose("picked")
  if l.cur then return true end                            -- the place shown now: nothing moves, no step
  if l.zone then
    L.moved = L.moved + 1
    local host = o and o.host
    if isTable(host) and isFn(host.openZone) then
      local ok, res = pcall(host.openZone, l.zone)
      if not ok then caught("the hub's top bar (a place picked)", res) return false end
      return res == true
    end
    return hubCall("showOnMap", { zone = l.zone, label = l.text }) == true
  end
  if isTable(l.link) and type(l.link.kind) == "string" then
    L.moved = L.moved + 1
    return hubCall("go", l.link.kind, l.link.id, l.link.variant) == true
  end
  return false
end

-- a crumb's small arrow pressed (S02's seam): its list opens; the same arrow again closes it. In the game the
-- window's catcher lies over the bar while a list is open, so that second press is a click "outside" and closes it
-- the same way.
function HubBar.menuPress(crumb, arrow)
  local p = arrow and arrowPiece[arrow] or nil
  if mo and HubBar.menuShown() and p and mo.piece == p then
    HubBar.menuClose("its arrow again")
    return false
  end
  return HubBar.menuOpen(crumb, arrow)
end

-- the state's word for how the zone last changed ("follow": the map followed the character; "pick" ...)
local function zoneHow()
  local st = o and isTable(o.host) and o.host.state or nil
  return isTable(st) and st.zoneHow or nil
end

-- The bar painted while a list is open. The view changed (map, page, view): the list goes. The zone shown changed:
-- if the player did it (a pick, a map click, Back) the list goes; if the map followed the character (zoneHow
-- "follow") the list stays as it is, the box keeps its keyboard and its text, and only the gold line moves
-- (review S12, MF1: a follow taking the keyboard sends the next letters to the game).
function HubBar.menuFollow()
  if not (mo and HubBar.menuShown()) then return end
  local p = mo.piece
  if not (p and o) then return end
  local c = p.crumb
  if o.where ~= mo.where then HubBar.menuClose("another view") return end
  local now = isTable(c) and c.here or nil
  if now == mo.here then
    if not (isTable(c) and c.menu == mo.crumb.menu) then HubBar.menuClose("the bar changed") end
    return
  end
  if zoneHow() == "follow" then
    local D = HD()
    mo.here = now
    mo.crumb.here = now
    local host = o.host
    local okE, env = false, nil
    if isTable(host) and isFn(host.env) then okE, env = pcall(host.env) end
    if D then D.mark(mo.list, now, (okE and isTable(env)) and env or nil) end
    local L = HubBar.menuLog
    L.follows = L.follows + 1
    L.last = "followed to " .. tostring(now)
    menuPaint()
    return
  end
  HubBar.menuClose("the zone changed")
end

---------------------------------------------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------------------------------------------

-- the box's frame name is given once: a build tried again never makes a second frame of the same name
local function freeName() if rawget(_G, "KoboldsCandleHubSearch") == nil then return HubBar.NAME end return nil end

-- Keep the selector on the lifted edit box so it is still clickable above the popup catcher.
-- The pending scope belongs to this box. Only Enter or changing the type on the results view
-- submits it. A slash command or a search from another window does not inherit the pending filter.
local function searchText()
  local ok, text = call(o.box, "GetText")
  return NS.State.trim(ok and text or "")
end

-- The edit box is a draft. Keep an immutable submission for repaints and
-- history even if the player clears the text and resets the draft controls.
local function submit(text, scope, includeSide, fromBook, filters)
  o.submitted = { text = text, scope = scope, includeSide = includeSide, fromBook = fromBook, filters = filters }
  o.filters = filters
end

function HubBar.closeFilters()
  if mo and mo.crumb and mo.crumb.options then HubBar.menuClose("left results") end
end

function HubBar.filterResults(filters, text)
  if NS.CompendiumSearch.current() then return NS.CompendiumSearch.filter(filters,text) end
  local st, s = o.host.state, o.submitted
  if not (s and st.view == "search" and s.text == st.find) then return end
  text = text or s.text
  if text ~= s.text then
    call(o.box, "ClearFocus")
    NS.Hub.openResults(text, s.scope)
    o.restoring = true
    o.sb.sync(text)
    o.restoring = nil
  end
  submit(text, s.scope, s.includeSide, s.fromBook, filters)
  if text ~= s.text then st:setFind(text) end
  if text ~= "" then NS.SearchView.setText(text) end
  return true
end

-- Another text the player chose from a list of ours (M1-197: a name offered when a search found nothing): its
-- results, opened as Enter opens them. The page left is remembered first, while the box still holds the words the
-- player typed, so Back returns to them. On the results, with the box still holding the text they are for (an
-- offer pressed in the results themselves), it is filterResults' own step with the new text. With other words in
-- the box (typed over the results, the offer pressed in the list) it is Enter's path: the Type the bar shows now,
-- which is the one the list counted under, so the count the offer said is the count that opens (review F1).
function HubBar.searchFor(text)
  text = NS.State.trim(text or "")
  return NS.CompendiumSearch.open(text, o and o.scope)
end

function HubBar.openBookSearch(text)
  if not o then return end
  NS.Hub.openResults(text)
  o.fromBook, o.scope, o.includeSide = true, nil, nil
  submit(text, nil, nil, true)
  call(o.typeLabel, "SetText", NS.SearchKeys.SCOPES[1].label)
end

function HubBar.bookmark()
  if not o then return end
  local st, s = o.host.state, o.submitted
  -- The results, left for the text they are for. Not when a name offered in the list over them is being opened
  -- (M1-197, origin.draft): the box then holds other words the player typed, and Back returns to those and the list.
  local origin = NS.HubSuggest and NS.HubSuggest.bookmark()
  local current,scope=NS.CompendiumSearch.current()
  if current and not (origin and origin.draft and searchText()~=current.query) then
    return {text=current.query,scope=scope,includeSide=current.includeSide,filters=current.filters}
  end
  local draft = origin and origin.draft and s and searchText() ~= s.text
  if st and st.view == "search" and s and s.text == st.find and not draft then
    return { text = s.text, scope = s.scope, submitted = s, includeSide = s.includeSide, fromBook = s.fromBook }
  end
  return { text = searchText(), scope = o.scope, submitted = s,
    includeSide = o.includeSide, fromBook = o.fromBook,
    origin = NS.HubSuggest and NS.HubSuggest.bookmark() }
end

function HubBar.restore(b)
  if not o then return end
  local _, focus = call(o.box, "HasFocus")
  if focus then return end
  o.submitted, o.filters = b.submitted, b.filters or (b.submitted and b.submitted.filters)
  o.restoring = true
  o.sb.sync(b.text)
  o.restoring = nil
  local option = NS.SearchKeys.scope(b.scope) or NS.SearchKeys.SCOPES[1]
  o.scope = option.key
  o.includeSide, o.fromBook = b.includeSide, b.fromBook
  call(o.typeLabel, "SetText", option.label)
  -- A list open without the keyboard (one that Back opened again, M1-197) belongs to the visit that opened it: any
  -- visit restored shuts it, and only this visit's own bookmark opens one again (review R2-1: it stayed up, with the
  -- words of another visit, through Forward and Back between two results).
  if NS.HubSuggest and NS.HubSuggest.close then NS.HubSuggest.close("restore") end
  if b.origin then NS.HubSuggest.returnTo(b.origin) end
end

-- An explicit result or a correction is a new visit. Update the shared
-- search control once, keeping a focused draft intact on every repaint.
function HubBar.showQuery(text,scope,state)
  HubBar.restore({text=text,scope=scope,includeSide=state.includeSide,filters=state.filters})
end

function HubBar.searchScope(text)
  -- All types has a nil key. Keep the submission separate from the filter itself.
  local s = o and o.submitted
  if s and NS.Hub.on() and text == s.text then return s.scope, true, s.includeSide, s.fromBook, s.filters end
end

function HubBar.setResultSide(includeSide)
  local s = o and o.submitted
  if not s then return end
  if searchText() == s.text then o.includeSide = includeSide end
  submit(s.text, s.scope, includeSide, s.fromBook, s.filters)
end

function HubBar.setScope(scope, heading)
  local option = NS.SearchKeys.scope(scope)
  if not (o and option) then return end
  local state,old=NS.CompendiumSearch.current()
  if state and (heading or state.query==searchText()) then
    if scope==old then return true end
    call(o.box,"ClearFocus")
    if not scope and state.drill and state.drill==state.query then return NS.Hub.back() end
    return NS.CompendiumSearch.open(state.query,scope,{fromMap=state.fromMap,includeSide=state.includeSide,
      filters=state.filters,drill=not old and state.query or nil})
  end
  local st = o.host and o.host.state
  local s = o.submitted
  if heading then
    -- A results heading always acts on the query that produced its count.
    if not (s and st and st.view == "search" and s.text == st.find) then return false end
    call(o.box, "ClearFocus")
    HubBar.restore(HubBar.bookmark())
  end
  local apply = st and st.view == "search" and st.find == searchText()
  if apply and not scope and NS.SearchView.view.drill then return NS.Hub.back() end
  if apply and (not s or scope ~= s.scope) then NS.Hub.openResults(st.find, scope) end
  o.scope = option.key
  call(o.typeLabel, "SetText", option.label)
  if apply then
    submit(st.find, scope, o.includeSide, o.fromBook, o.filters)
    return NS.SearchView.setText(st.find)
  end
end

local function buildTypeButton()
  local Sk, Z, C = K(), HubBar.SIZE, K().C
  local b = CreateFrame("Button", nil, o.box)
  o.typeButton = b
  call(o.box, "Show")
  call(b, "Show")
  call(b, "SetSize", Z.typeW, Z.boxH - 2)
  call(b, "SetPoint", "LEFT", o.box, "LEFT", 1, 0)
  call(b, "EnableMouse", true)
  o.typeBg = Sk.rect(b, C.hubPanel2, "BACKGROUND")
  call(o.typeBg, "SetAllPoints", b)
  call(Sk.rect(b, C.hubGold, "HIGHLIGHT", 0, 0.12), "SetAllPoints", b)
  local edge = Sk.rect(b, C.hubLine, "BORDER")
  o.typeEdge = edge
  call(edge, "SetSize", 1, Z.boxH - 2)
  call(edge, "SetPoint", "RIGHT", b, "RIGHT")
  local arrow = arrowOf(b)
  call(arrow, "SetPoint", "RIGHT", b, "RIGHT", -7, 0)
  call(arrow, "EnableMouse", false)
  o.typeLabel = Sk.text(b, "pgBody", C.hubGold)
  call(o.typeLabel, "SetPoint", "LEFT", b, "LEFT", 8, 0)
  call(o.typeLabel, "SetPoint", "RIGHT", arrow, "LEFT", -3, 0)
  call(o.typeLabel, "SetText", NS.SearchKeys.SCOPES[1].label)
  setScript(b, "OnClick", function() NS.HubSuggest.toggleTypes() end)
  -- No frame keyboard hook. Only the focused edit box receives arrows, when supported.
  local function results()
    local st = o.host.state
    return st.view == "search" and st.find == searchText() and not NS.HubSuggest.shown() and NS.SearchView
  end
  local function nativeKey(me,key)
    local _,focused=call(me,"HasFocus")
    if focused and not NS.HubSuggest.shown() then
      return NS.CompendiumSearch.key(key,searchText(),me)
    end
  end
  local function browse(me, key)
    local view = NS.WikiView
    local page = view and view.page
    if not (page and page.model and isFn(page.model.homeKey) and view.shown()) then return false end
    if key ~= "CLEAR" then
      local _, focused = call(me, "HasFocus")
      if not focused or searchText() ~= "" or NS.HubSuggest.shown() then return false end
    end
    return page.model.homeKey(key)
  end
  setScript(o.box, "OnArrowPressed", function(me, key)
    if nativeKey(me,key) then return end
    local sv = results()
    if sv then sv.navigate(key)
    elseif not browse(me, key) then NS.HubSuggest.arrow(key) end
  end)
  setScript(o.box, "OnTabPressed", function(me) browse(me, "TAB") end)
  setScript(o.box, "OnKeyDown", function(me, key)
    if key == "HOME" or key == "END" or key == "PAGEUP" or key == "PAGEDOWN" then
      if nativeKey(me,key) then return end
      local sv = results()
      if sv then sv.navigate(key) else browse(me, key) end
    end
  end)
  hook(o.box, "OnEditFocusLost", function(me) browse(me, "CLEAR") end)
  hook(o.box, "OnTextChanged", function(me, user) if user then browse(me, "CLEAR") end end)
  local ok, enter = call(o.box, "GetScript", "OnEnterPressed")
  if ok and isFn(enter) then
    setScript(o.box, "OnEnterPressed", function(me, ...)
      if NS.HubSuggest.choose() then return end
      if nativeKey(me,"ENTER") then return end
      if browse(me, "ENTER") then call(me, "ClearFocus") return end
      local sv = results()
      if sv and sv.view.keyboard and sv.view.selected then
        call(me, "ClearFocus")
        sv.activate(sv.view.lines[sv.view.selected], "LeftButton")
        return
      end
      local text=searchText()
      call(me,"ClearFocus")
      NS.HubSuggest.close("all results")
      if text=="" then return end
      return NS.CompendiumSearch.open(text,o.scope)
    end)
  end
end

function HubBar.build(parent, host)
  local Sk, C, Z = K(), K().C, HubBar.SIZE
  o = { host = host, pieces = {}, w = nil, where = nil }
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  call(f, "SetAllPoints", parent)
  o.bg = Sk.rect(f, C.hubBar, "BACKGROUND")
  call(o.bg, "SetAllPoints", f)
  local rule = Sk.rect(f, C.hubLine2, "BORDER")
  o.rule = rule
  call(rule, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(rule, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(rule, "SetHeight", 1)

  -- at the left: the book (Home), Back, Forward
  local home = CreateFrame("Button", nil, f)
  o.home = home
  call(home, "SetSize", Z.homeW, Z.homeH)
  call(home, "SetPoint", "LEFT", f, "LEFT", Z.pad, 0)
  o.book = {}
  for i, layer in ipairs({ "cover", "pages", "ink", "ribbon" }) do
    local art = home:CreateTexture(nil, "ARTWORK", nil, i - 1)
    local colour = C["book_" .. layer]
    call(art, "SetTexture", BOOK_ART .. layer .. ".tga")
    call(art, "SetVertexColor", colour[1], colour[2], colour[3], 1)
    call(art, "SetSize", Z.book, Z.book)
    call(art, "SetPoint", "CENTER", home, "CENTER", 0, 0)
    o.book[i] = art
  end
  o.homeEdge = Sk.edge(home, C.hubGold)
  Sk.edgeColour(o.homeEdge, C.hubGold, 0)
  call(home, "EnableMouse", true)
  if isFn(home.RegisterForClicks) then pcall(home.RegisterForClicks, home, "LeftButtonUp") end
  setScript(home, "OnClick", function() hubCall("go", "home") end)
  setScript(home, "OnEnter", function(me)
    Sk.edgeColour(o.homeEdge, C.hubGold, 1)
    tip(me, { { text = "Home" }, { text = "The Compendium's home page.", colour = C.hubDim } })
  end)
  setScript(home, "OnLeave", function() Sk.edgeColour(o.homeEdge, C.hubGold, 0) untip() end)

  o.back = button(f, "square", "<", "button", function() hubCall("back") end, function(rec)
    return { { text = "Back" }, { text = rec.on and "Where you were before." or "Nowhere to go back to.", colour = C.hubDim } }
  end, Z.sq, Z.sq)
  o.back.place("LEFT", home, "RIGHT", 6, 0)
  o.fwd = button(f, "square", ">", "button", function() hubCall("forward") end, function(rec)
    return { { text = "Forward" }, { text = rec.on and "Where you came back from." or "Nowhere to go forward to.", colour = C.hubDim } }
  end, Z.sq, Z.sq)
  o.fwd.place("LEFT", o.back.b, "RIGHT", 4, 0)
  o.questIndex = iconButton(f, "questIndex", "All quests", function() hubCall("go", "quests", nil, nil, "all") end,
    { { text = "All quests" }, { text = "Filter quests across all zones by level, status and rewards.", colour = C.hubDim } })
  o.questIndex.place("LEFT", o.fwd.b, "RIGHT", Z.near, 0)
  call(o.questIndex.b, "Hide")

  -- at the right, right to left: Close, Settings, then "About this zone" or "Map"
  -- Close: the player's own act, so the keyboard goes back to the game first (the box may have it), then the window
  -- closes. The cross is drawn from textures (crossOf).
  o.close = button(f, "square", "", "button", function()
    if o.box then call(o.box, "ClearFocus") end
    local W = NS.Window
    if isTable(W) and isFn(W.toggle) then W.toggle(false) end
  end, { { text = "Close" } }, Z.close, Z.close)
  crossOf(o.close, Z.cross)
  o.close.place("RIGHT", f, "RIGHT", -Z.pad, 0)
  o.settings = iconButton(f, "settings", "Settings", function()
    local S = NS.Settings
    if isTable(S) and isFn(S.open) then S.open() end
  end, { { text = "Settings" }, { text = "Candle's settings.", colour = C.hubDim } })
  if isFn(rawget(_G, "KoboldsLoot_Open")) then
    o.loot = button(f, "chip", "Loot", "chip", function() pcall(KoboldsLoot_Open) end,
      { { text = "Personal loot by creature and session" } })
    o.loot.place("RIGHT", o.close.b, "LEFT", -Z.near, 0)
  end
  o.settings.place("RIGHT", o.loot and o.loot.b or o.close.b, "LEFT", -Z.near, 0)
  -- (M1-241) More: three short lines (a list), shown only while the bar has put buttons in it (HubBar.OVER)
  o.more = button(f, "square", "", "button", function() HubBar.pressMore() end, function()
    local rows = { { text = "More" }, { text = HubBar.MORE_TIP, colour = C.hubDim } }
    for _, l in ipairs(HubBar.moreList()) do rows[#rows + 1] = { text = l.text, colour = C.hubDim } end
    return rows
  end, Z.sq, Z.sq)
  -- its mark: the shelf's "More" arrow and the crumbs' (a down triangle of rows 5, 3 and 1 long, HubShelf.MORE_ARROW),
  -- so both "what did not fit" controls read the same; whole pixels from the box's corner
  o.more.marks = {}
  local aw = (isTable(NS.HubShelf) and isTable(NS.HubShelf.MORE_ARROW) and NS.HubShelf.MORE_ARROW.w) or 5
  local ax, ay = floor((Z.sq - aw) / 2), floor((Z.sq - 3) / 2)
  for i = 1, 3 do
    local t = Sk.rect(o.more.b, C.hubDim, "ARTWORK")
    call(t, "SetSize", aw - 2 * (i - 1), 1)
    call(t, "SetPoint", "TOPLEFT", o.more.b, "TOPLEFT", ax + (i - 1), -(ay + i - 1))
    o.more.marks[i] = t
  end
  o.more.paint()
  call(o.more.b, "Hide")
  o.morePiece = { fs = o.more.b, b = o.more.b, i = math.huge }
  arrowPiece[o.more.b] = o.morePiece
  o.over, o.overK = {}, 0
  o.about = iconButton(f, "about", "About this zone", function()
    local a = o.model and o.model.about
    if isTable(a) and isTable(a.link) then hubCall("go", a.link.kind, a.link.id, a.link.variant) end
  end, { { text = "About this zone" }, { text = "This zone's page in the Compendium.", colour = C.hubDim } })
  o.about.place("RIGHT", o.settings.b, "LEFT", -Z.near, 0)
  o.battleground = button(f, "hug", "", "button", function()
    local bg = o.model and o.model.battleground
    if bg and isFn(host.enterBattleground) then host.enterBattleground(bg.id) end
  end, { { text = "Open the battleground map" } })
  call(o.battleground.b, "Hide")
  o.mapB = button(f, "hug", "Map", "button", function() hubCall("go", "hub") end,
    { { text = "Map" }, { text = "Back to the map.", colour = C.hubDim } })
  o.mapB.place("RIGHT", o.settings.b, "LEFT", -Z.near, 0)
  call(o.mapB.b, "Hide")
  -- (M1-238) the way out of full screen. The hub has no full screen button any more (the owner, 2026-12-17), but a
  -- window can still BE full screen: saved so by the old button, or by `/candle view full`. The resize corner is
  -- hidden then, so this button is the way back that is on screen; it shows only while the window is full screen
  -- (fullSync), left of Settings.
  o.restore = button(f, "hug", HubBar.RESTORE, "button", function()
    local W = NS.Window
    if isTable(W) and isFn(W.setFull) then W.setFull(false) end
  end, { { text = HubBar.RESTORE }, { text = "The window goes back to its own size and place.", colour = C.hubDim } })
  o.restore.place("RIGHT", o.settings.b, "LEFT", -Z.near, 0)
  call(o.restore.b, "Hide")
  -- (M1-238) the map's tools: a note mark, the coordinates, Floor, Marks and Zoom, between the search box and
  -- "About this zone" on the map (HubMapTools.lua builds them on this frame; arrange() gives them their room,
  -- paint() their place)
  local T = NS.HubMapTools
  if isTable(T) and isFn(T.attach) then
    local okT, tools = pcall(T.attach, f, host, function() if o and o.model and isFn(HubBar.arrange) then HubBar.arrange() end end)
    if okT and isTable(tools) then o.tools = tools
    elseif not okT then caught("the hub's top bar (the map's tools)", tools) end
  end
  -- (M1-243, the hub's mix) a thin rule between Zoom (the map's tools) and the icon buttons, in the middle of the gap
  -- between them; on the map only, while the tools hang from an icon (ruleSync)
  o.iconRule = Sk.rect(f, C.hubLine, "ARTWORK")
  call(o.iconRule, "SetSize", 1, Z.ruleH)
  call(o.iconRule, "Hide")

  -- the search box: a second Panel.searchBox, waiting for Enter (notes/hub.md 3.3.3)
  local st = isTable(host) and isTable(host.state) and host.state or nil
  if not st and isTable(NS.State) and isFn(NS.State.new) then st = NS.State.new({}) end
  local HD = NS.HubBarData
  o.sb = NS.Panel.searchBox(f, st, { name = freeName(), commit = "enter", width = Z.boxMin, height = Z.boxH,
    hint = isTable(HD) and HD.HINT or nil })
  o.box = o.sb.box
  buildTypeButton()
  -- the magnifier (hub_0.png, hub-a-spec.md part 5): a ring of our own art and a handle of three small squares, at a
  -- fixed place in the box. The typed text and the empty text start at a fixed inset past it (SIZE.textL, a number,
  -- not a width estimated from any text) and the empty text ends at the box's right edge (cut, never drawn past it).
  call(o.box, "SetTextInsets", Z.textL, 9, 0, 0)
  if o.sb.hint then
    call(o.sb.hint, "ClearAllPoints")
    call(o.sb.hint, "SetPoint", "LEFT", o.box, "LEFT", Z.textL, 0)
    call(o.sb.hint, "SetPoint", "RIGHT", o.box, "RIGHT", -9, 0)
  end
  o.glass = o.box:CreateTexture(nil, "ARTWORK")
  call(o.glass, "SetTexture", HubBar.GLASS)
  call(o.glass, "SetVertexColor", C.hubDim[1], C.hubDim[2], C.hubDim[3], 1)
  call(o.glass, "SetSize", Z.glass, Z.glass)
  call(o.glass, "SetPoint", "LEFT", o.box, "LEFT", Z.glassX, 2)
  o.glassHandle = {}
  for i = 1, 3 do
    local t = Sk.rect(o.box, C.hubDim, "ARTWORK")
    call(t, "SetSize", 2, 2)
    call(t, "SetPoint", "TOPLEFT", o.glass, "BOTTOMRIGHT", i - 4, 2 - i)
    o.glassHandle[i] = t
  end
  -- the hub's look over the box's own (the well and its line; gold while it has the keyboard): textures of ours only
  o.boxBg = Sk.rect(o.box, C.hubWell, "BACKGROUND", 1)
  call(o.boxBg, "SetAllPoints", o.box)
  o.boxEdge = Sk.edge(o.box, C.hubLine, "BORDER", 1)
  hook(o.box, "OnEditFocusGained", function()
    Sk.edgeColour(o.boxEdge, colours().hubGold)
    local suggest=NS.HubSuggest
    if o.warm and not o.restoring and suggest and suggest.boxPressed and searchText()=="" then
      suggest.boxPressed()
    end
  end)
  hook(o.box, "OnEditFocusLost", function()
    Sk.edgeColour(o.boxEdge, colours().hubLine)
    if NS.SearchView and NS.SearchView.clearKeyTip then NS.SearchView.clearKeyTip() end
  end)
  -- what is typed, offered to whoever listens (S14's suggestions); the box itself is never touched here
  hook(o.box, "OnTextChanged", function(me, user)
    if #textFns == 0 or o.restoring then return end
    if user and NS.SearchView then NS.SearchView.view.keyboard = nil end
    local okT, t = call(me, "GetText")
    t = (okT and type(t) == "string") and t or ""
    if user == false or NS.State.trim(t) == "" then
      local st = o.host and o.host.state
      if not (st and st.view == "search" and o.submitted and st.find == o.submitted.text) then o.submitted = nil end
      o.scope, o.includeSide, o.filters = nil, nil, nil
      call(o.typeLabel, "SetText", NS.SearchKeys.SCOPES[1].label)
    end
    for _, fn in ipairs(textFns) do
      local ok, err = pcall(fn, t, user)
      if not ok then caught("the hub's search box (a listener)", err) end
    end
  end)

  -- The crumbs run from the last navigation button to the left edge of the search box.
  o.clip = CreateFrame("Frame", nil, f)
  call(o.clip, "SetHeight", Z.crumbH)
  -- Its two anchors are set on first paint and when the map shortcut appears or disappears.
  call(o.clip, "SetClipsChildren", true)
  -- (M1-238) the crumb that stands for the leading ones put away where the bar is narrow ("... > The Barrens"):
  -- pressed, a short list of them (HubBar.pressDots). It is its own piece: its list hangs from it as a crumb's does.
  do
    local d = {}
    d.fs = Sk.text(o.clip, "wkCrumb", C.hubDim)
    Sk.font(d.fs, "wkCrumb", Z.crumbSize)
    call(d.fs, "SetText", HubBar.DOTS)
    call(d.fs, "SetPoint", "LEFT", o.clip, "LEFT", 0, 0)
    d.b = CreateFrame("Button", nil, o.clip)
    call(d.b, "SetPoint", "TOPLEFT", d.fs, "TOPLEFT", 0, 4)
    call(d.b, "SetPoint", "BOTTOMRIGHT", d.fs, "BOTTOMRIGHT", 3, -4)
    call(d.b, "EnableMouse", true)
    if isFn(d.b.RegisterForClicks) then pcall(d.b.RegisterForClicks, d.b, "LeftButtonUp") end
    setScript(d.b, "OnClick", function()
      local ok, err = pcall(HubBar.pressDots)
      if not ok then caught("the hub's top bar (the crumbs put away)", err) end
    end)
    setScript(d.b, "OnEnter", function(me)
      Sk.ink(d.fs, C.hubGold)
      local names = {}
      for i = 1, o.skip or 0 do
        local c = o.model and o.model.crumbs and o.model.crumbs[i]
        if isTable(c) then names[#names + 1] = tostring(c.text) end
      end
      tip(me, { { text = table.concat(names, " " .. HubBar.SEP .. " ") }, { text = HubBar.DOTS_TIP, colour = C.hubDim } })
    end)
    setScript(d.b, "OnLeave", function() Sk.ink(d.fs, colours().hubDim) untip() end)
    call(d.fs, "Hide")
    call(d.b, "Hide")
    arrowPiece[d.b] = d
    o.dots = d
  end
  HubBar.anchorBox(o.about)
  return f
end

-- (M1-238) Is the window full screen now (what the window APPLIED, Win.view.full: a saved "full" it could not apply,
-- no screen size, is not full screen)? The way out shows with it, and "About this zone" / "Map" stand left of it.
-- (M1-241) the right end placed again from Close leftward: [Loot], More (while it holds something), Settings (unless
-- it is in More), the way out of full screen, then "About this zone" / "Map" left of the last of them
local function placeRight()
  local Z = HubBar.SIZE
  local at = o.loot or o.close
  local over = o.over or {}
  call(o.more.b, (o.overK or 0) > 0 and "Show" or "Hide")
  if (o.overK or 0) > 0 then o.more.place("RIGHT", at.b, "LEFT", -Z.near, 0) at = o.more end
  call(o.settings.b, over.settings and "Hide" or "Show")
  if not over.settings then o.settings.place("RIGHT", at.b, "LEFT", -Z.near, 0) at = o.settings end
  if o.full then o.restore.place("RIGHT", at.b, "LEFT", -Z.near, 0) at = o.restore end
  o.about.place("RIGHT", at.b, "LEFT", -Z.near, 0)
  o.mapB.place("RIGHT", at.b, "LEFT", -Z.near, 0)
  o.rightAt = at
end
local function fullSync()
  local W = NS.Window
  local full = isTable(W) and isTable(W.view) and W.view.full ~= nil
  if o.full ~= full then
    o.full = full
    call(o.restore.b, full and "Show" or "Hide")
    placeRight()
  end
  return full
end
-- (M1-243) the thin rule left of the icon the map's tools hang from (About this zone, else Settings); hidden where
-- the tools are not shown or hang from a word button (the way out of full screen, a battleground's, More)
local function ruleSync()
  local r = o and o.iconRule
  if not r then return end
  local at = o.toolsAt
  local show = o.model and o.model.where == "hub" and o.tools ~= nil and isTable(at) and at.kind == "icon"
  if show then
    call(r, "ClearAllPoints")
    call(r, "SetPoint", "CENTER", at.b, "LEFT", -floor(HubBar.SIZE.near / 2), 0)
    call(r, "Show")
  else
    call(r, "Hide")
  end
  HubBar.view.rule = show == true
end

-- the last button at the right that is always there: Settings, or the way out of full screen left of it (More, or
-- Close, while Settings is in More)
local function rightEnd() return o.rightAt or (o.full and o.restore or o.settings) end

-- (M1-238) The crumbs put away, as a short list under the "..." crumb: each one's name (pressed: that map, as the
-- crumb itself) and, under it, its own list (pressed: that list opens in this one's place, hung from the same
-- crumb). So nothing a crumb gave is lost while it is put away. -> list
function HubBar.dotsList()
  local list = {}
  local m = o and o.model
  for i = 1, (o and o.skip) or 0 do
    local c, p = m.crumbs[i], o.pieces[i]
    if isTable(c) and isTable(p) then
      if c.open then list[#list + 1] = { text = tostring(c.text), pick = function() return HubBar.pressCrumb(c) end } end
      if c.menu then
        list[#list + 1] = { text = menuTip(c), more = true, pick = function() return HubBar.menuOpen(c, p.arrow) end }
      end
    end
  end
  return list
end

-- the "..." crumb pressed: its list opens; pressed again, it closes -> true when it opened
function HubBar.pressDots()
  local d = o and o.dots
  if not (d and (o.skip or 0) > 0 and isTable(o.model)) then return false end
  if mo and HubBar.menuShown() and mo.piece == d then
    HubBar.menuClose("its crumb again")
    return false
  end
  local last = o.model.crumbs[#o.model.crumbs]
  -- (narrowed to nothing, the list says "No place called ...": menuPaint's own words, with what was typed)
  d.crumb = { text = HubBar.DOTS, menu = "folded", options = HubBar.dotsList(), here = isTable(last) and last.here or nil }
  return HubBar.menuOpen(d.crumb, d.b)
end

-- the button shown between the box and Settings: "About this zone" on the map (none when there is no zone, or the
-- zone is a quest category), "Map" on a page or a view
function HubBar.action(m)
  if not (o and isTable(m)) then return nil end
  if m.where == "hub" then return (isTable(m.about) and not (o.over and o.over.about)) and o.about or nil end
  return isTable(m.map) and o.mapB or nil
end

-- the box's right edge: the left of the button shown ("About this zone" or "Map"), else of Settings (no gap is left
-- where a hidden button would be)
function HubBar.anchorBox(rec)
  local Z = HubBar.SIZE
  call(o.box, "ClearAllPoints")
  call(o.box, "SetPoint", "RIGHT", rec.b, "LEFT", -Z.gap, 0)
  o.boxAt = rec
end

---------------------------------------------------------------------------------------------------------------
-- Layout: how wide the search box is and how short each crumb is cut
---------------------------------------------------------------------------------------------------------------

local function barWidth(frame)
  if o and type(o.w) == "number" and o.w > 0 then return o.w end
  local ok, wd = call(frame or (o and o.frame), "GetWidth")
  if ok and type(wd) == "number" and wd > 0 then return wd end
  return 1198
end

-- The search box's empty text, whole: its width as the client measures it on a ruler of ours (the same face, never
-- shown, one anchor and no width; the empty text itself is anchored at both ends, so its own measure is what it was
-- cut to). Measured once a text. -> width | nil (no measure)
local function hintWidth(text)
  -- (M1-236) the small face taken late (Skin.faceEpoch): the widths kept were measured in the fall back's letters
  local e = K().faceEpoch
  if o.hintEpoch ~= e then o.hintEpoch, o.hintW = e, nil end
  o.hintW = o.hintW or {}
  if o.hintW[text] == nil then
    if not o.hintRule then
      o.hintRule = K().text(o.box, "input", K().C.hubFaint, "ARTWORK")
      call(o.hintRule, "SetPoint", "LEFT", o.box, "LEFT", 0, 0)
      call(o.hintRule, "Hide")
    end
    call(o.hintRule, "SetText", text)
    local ok, wd = call(o.hintRule, "GetStringWidth")
    o.hintW[text] = (ok and type(wd) == "number" and wd > 0) and floor(wd + 0.999) or false
  end
  return o.hintW[text] or nil
end

-- (M1-238) "About this zone" as a button's width, and "About" (what it becomes where the bar is narrow): measured on
-- the button's own label, kept a text (and forgotten at a late take of the small face). -> width | 0 (no measure)
HubBar.ABOUT_SHORT = "About"
function HubBar.aboutWidth(text)
  if not o then return 0 end
  local e = K().faceEpoch
  if o.aboutEpoch ~= e then o.aboutEpoch, o.aboutW = e, {} end
  if o.aboutW[text] == nil then
    call(o.about.fs, "SetText", text)
    o.aboutW[text] = o.about.width()
    call(o.about.fs, "SetText", o.aboutText or text)
  end
  return o.aboutW[text] or 0
end

-- (M1-238) the first `skip` crumbs put away behind the "..." crumb (the bar on the map where it is narrow), the
-- next one after it; skip 0: every crumb back as paintCrumbs anchored it, no "...". Only when it changed. A crumb put
-- away keeps its place at the "..." crumb's left edge, so its own list (opened from the "..." list) hangs there.
function HubBar.foldCrumbs(m, skip)
  if not o then return end
  local Z, d = HubBar.SIZE, o.dots
  -- how many were put away the last time the bar was arranged (o.skip is 0 again after every paint of the crumbs):
  -- a list hung from a crumb that goes or comes back closes; a bar painted again with the same crumbs away keeps it
  -- (review 2) Not while the map follows the CHARACTER (zoneHow "follow"): the list's box may hold the keyboard, and
  -- closing the list would hand the next letters to the game. menuFollow decides then, as for every list.
  local was = o.skipWas or 0
  if skip ~= was then
    o.skipWas = skip
    if zoneHow() ~= "follow" and mo and HubBar.menuShown() and mo.piece and (mo.piece == d or (mo.piece.i or 0) <= max(skip, was)) then
      HubBar.menuClose("the bar changed")
    end
  end
  if (o.skip or 0) == skip then return end
  local prev = skip > 0 and d.fs or nil
  for i, c in ipairs(m.crumbs or {}) do
    local p = o.pieces[i]
    call(p.sep, "ClearAllPoints")
    call(p.fs, "ClearAllPoints")
    if i <= skip then
      for _, part in ipairs({ p.sep, p.fs, p.b, p.arrow }) do call(part, "Hide") end
      call(p.fs, "SetPoint", "LEFT", d.fs, "LEFT", 0, 0)
    else
      if prev then
        call(p.sep, "SetPoint", "LEFT", prev, "RIGHT", Z.crumbGap, 0)
        call(p.sep, "Show")
        call(p.fs, "SetPoint", "LEFT", p.sep, "RIGHT", Z.crumbGap, 0)
      else
        call(p.sep, "Hide")
        call(p.fs, "SetPoint", "LEFT", o.clip, "LEFT", 0, 0)
      end
      call(p.fs, "Show")
      call(p.b, "Show")
      call(p.arrow, c.menu and "Show" or "Hide")
      prev = c.menu and p.arrow or p.fs
    end
  end
  call(d.fs, skip > 0 and "Show" or "Hide")
  call(d.b, skip > 0 and "Show" or "Hide")
  o.skip = skip
end

-- the pieces' widths: each crumb's text as the client measures it, the separators, the arrows, the gaps
local function arrangeOnce()
  if not o then return end
  local Z, m = HubBar.SIZE, o.model or {}
  local w = barWidth()
  local action = HubBar.action(m)
  local leftEnd = Z.pad + Z.homeW + 6 + Z.sq + 4 + Z.sq + Z.gap
  local over = o.over or {}
  if o.showIndex and not over.questIndex then leftEnd = leftEnd + Z.near + o.questIndex.width() end
  local rightW = Z.pad + (o.warm and Z.sq or Z.close) + Z.gap
  if not over.settings then rightW = rightW + Z.near + o.settings.width() end
  if (o.overK or 0) > 0 then rightW = rightW + Z.near + o.more.width() end
  if o.loot then rightW = rightW + Z.near + o.loot.width() end
  if fullSync() then rightW = rightW + Z.near + o.restore.width() end   -- (M1-238) the way out of full screen
  if action then
    local aw = action.width()
    -- (M1-238) "About this zone" at its whole label's width, whatever it reads now (it may be short: below)
    if action == o.about and isTable(m.about) then
      local lw = HubBar.aboutWidth(tostring(m.about.label or HD().ABOUT))
      if lw > 0 then aw = lw end
    end
    rightW = rightW + Z.near + aw
  end
  if m.battleground then rightW = rightW + Z.near + o.battleground.width() end
  local room = max(0, w - leftEnd - rightW - Z.gap)          -- the crumbs, the gap, the box
  -- the trail's own width at its natural size
  -- (M1-238) on the map the trail keeps SIZE.crumbSlack of air after it (counted with the separators and arrows)
  local fixed, texts, sepW, arrowW = (m.where == "hub") and Z.crumbSlack or 0, {}, {}, {}
  for i, c in ipairs(m.crumbs or {}) do
    local p = o.pieces[i]
    call(p.fs, "SetWidth", 0)                                  -- natural width again before it is measured
    texts[i] = measure(p.fs, p.role, Z.crumbSize)
    sepW[i] = i > 1 and (2 * Z.crumbGap + measure(p.sep, "wkCrumb", Z.crumbSize)) or 0
    arrowW[i] = c.menu and (Z.arrowGap + Z.arrowW) or 0
    fixed = fixed + sepW[i] + arrowW[i]
  end
  local natural = fixed
  for _, t in ipairs(texts) do natural = natural + t end
  -- (M1-238) the map's tools stand between the box and "About this zone" on the map. What gives way as the bar
  -- narrows, in this order, each step by the client's own measures (none is estimated):
  --   1  the search box's long empty text becomes its short prompt: the box takes what is spare, and nothing below
  --      is given up for a placeholder (the box keeps SIZE.boxMin, its least width on the map)
  --   2  the first note written beside its mark goes (the mark and its tooltip stay), unless it is the writer's own
  --      short wording ("Pick the floor you are on."): that one stays through step 3
  --   3  the leading crumbs go behind a "..." crumb, World first (where you are always stays; "..." lists them, so
  --      this is cheap)
  --   4  the coordinates: both places ("You x, y  .  Cursor x, y"), then one ("short": the cursor's while it is
  --      over the map, else yours), then its two numbers alone ("bare"); each form is tried with the crumbs whole,
  --      then with them put away, before the next. Through all of this the coordinates' place is as wide as the
  --      widest town name of the map shown (need.town), so a town named there moves nothing.
  --   5  that room for a town's name goes (a name wider than the numbers is then cut by the client); the Floor
  --      button (a map with floors) reads "2 / 2" in place of "Floor 2 of 2"
  --   6  the box gives, from SIZE.boxMin down to what holds its short prompt after the type button, and only as
  --      much as is missing ("About this zone" stays whole as long as it can: the mock-up keeps it at 940 wide)
  --   7  "About this zone" becomes "About" (the box takes back what that frees, up to its share)
  --   8  where you are is cut for the numbers, never under SIZE.crumbKeep
  --   9  the coordinates go, only where even that leaves them no room; then 4 to 7 again without them, each only
  --      as far as is needed (the crumbs that fit come back, the Floor button's words, "About this zone", the box)
  --  10  a crumb is cut, as before (below)
  -- Room left at step 5 with the box still at SIZE.boxMin goes to the town's name first, then to the box.
  -- A map that gives no coordinates (T.need's forms empty: a dungeon's own tiles) starts at 4 with none to place.
  local boxFloor, form, aboutShort, floorShort, words, slot = Z.boxMin, nil, false, false, nil, nil
  local tools, T = (m.where == "hub") and o.tools or nil, NS.HubMapTools
  local wikiBox = o.warm
  local canFold = o.dots and (wikiBox or (tools and m.box ~= "wiki" and m.box ~= "small")) and max(0, #texts - 1) or 0
  local dotsW = canFold > 0 and measure(o.dots.fs, "wkCrumb", Z.crumbSize) or 0
  local function trail(k)                                      -- the trail's width with its first k crumbs behind "..."
    if k <= 0 then return natural end
    local wd = natural + dotsW
    for i = 1, k do wd = wd - texts[i] - arrowW[i] - (i > 1 and sepW[i] or 0) end
    return wd
  end
  local skip = 0
  if tools and isTable(T) and isFn(T.need) and isFn(T.setForm) then
    local need = T.need(tools)
    local save = 0                                             -- what "About" gives back
    if action == o.about and isTable(m.about) then
      local long, short = HubBar.aboutWidth(tostring(m.about.label or HD().ABOUT)), HubBar.aboutWidth(HubBar.ABOUT_SHORT)
      if long > 0 and short > 0 and short < long then save = long - short end
    end
    local base = room - Z.near - need.fixed                    -- the trail, the box, the coordinates and the note's words
    local promptW = hintWidth(HD().PAGE_HINT)
    local least = promptW and min(Z.boxMin, Z.textL + 9 + promptW) or Z.boxMin
    local floorSave = max(0, tonumber(need.floorSave) or 0)
    local nT = #texts
    local give = (nT > 0 and canFold == nT - 1) and max(0, texts[nT] - Z.crumbKeep) or 0
    local forms = isTable(need.forms) and need.forms or { "long", "short", "bare" }
    local town = max(0, tonumber(need.town) or 0)              -- the widest town name of this map, with its gap
    local function cost(f) return max(need[f], town) end       -- a form's place, wide enough for a town's name
    -- steps 4 to 8 for coordinates `cost` wide: the fewest that make room -> what was given up | nil (no room)
    local function rest(cost)
      local have = base - cost
      for k = 0, canFold do
        if have >= trail(k) + Z.boxMin then return { fold = k } end
      end
      local c = { fold = canFold }
      if floorSave > 0 then
        have, c.floorShort = have + floorSave, true
        if have >= trail(canFold) + Z.boxMin then return c end
      end
      c.boxFloor = least
      if have >= trail(canFold) + least then return c end
      if save > 0 then
        have, c.aboutShort = have + save, true
        if have >= trail(canFold) + least then return c end
      end
      if cost > 0 and give > 0 and have >= trail(canFold) - give + least then return c end
      return nil
    end
    local c = nil
    if not need.measured then                                  -- no measure (no client): nothing is decided on a guess
      form, c = forms[1] and "short" or "none", { fold = 0 }
    else
      local best = forms[1] or "none"
      local bestCost = forms[1] and cost(best) or 0
      local nw = isTable(need.words) and need.words or {}
      for i, ww in ipairs(nw) do                               -- everything whole, and the note's words
        if base - bestCost - ww >= natural + Z.boxMin then form, words, c = best, i, { fold = 0 } break end
      end
      local ws = tonumber(need.wordsShort)                     -- the writer's short wording outranks the leading crumbs
      if not c and ws and nw[ws] then
        for k = 1, canFold do
          if base - bestCost - nw[ws] >= trail(k) + Z.boxMin then form, words, c = best, ws, { fold = k } break end
        end
      end
      if not c then
        for _, f in ipairs(forms) do                           -- each form: the whole trail, then crumbs put away
          for k = 0, canFold do
            if base - cost(f) >= trail(k) + Z.boxMin then form, c = f, { fold = k } break end
          end
          if c then break end
        end
      end
      if c and #forms > 0 then slot = cost(form) end
      if not c and #forms > 0 then                             -- the narrowest form alone, and what must give for it
        form = forms[#forms]
        c = rest(need[form])
        if c then
          slot = need[form]
          if not c.boxFloor and town > slot then               -- what is left beside a box of boxMin: the town's name
            local spare = base + (c.floorShort and floorSave or 0) - trail(c.fold) - Z.boxMin - slot
            slot = slot + max(0, min(town - slot, floor(spare)))
          end
        end
      end
      if not c then                                            -- none: what must give without them
        form = "none"
        c = rest(0) or { fold = canFold, floorShort = floorSave > 0, aboutShort = save > 0, boxFloor = least }
      end
    end
    aboutShort, floorShort, boxFloor, skip = c.aboutShort == true, c.floorShort == true, c.boxFloor or Z.boxMin, c.fold or 0
    if form == "none" or not need.measured then slot = nil end
    room = max(0, base - (slot or need[form]) - (words and need.words[words] or 0) + (aboutShort and save or 0) + (floorShort and floorSave or 0))
    T.setForm(tools, form, floorShort, words, slot and (slot - (tonumber(T.SEP) or 0)) or nil)
    HubBar.view.need = need
    -- (M1-241) the least width this bar can be drawn at on this map: every step above taken (the coordinates gone,
    -- every leading crumb behind "...", where you are cut to SIZE.crumbKeep, the Floor button's short words, "About",
    -- the box at what holds "Search"). A window cut at the map's right edge (the column put away) is never narrower
    -- (NS.Window reads HubBar.least()). The client's own measures, as above; nil where none could be read.
    if need.measured then
      local lastW = nT > 0 and (min(texts[nT], Z.crumbKeep) + arrowW[nT] + ((nT > 1 and canFold > 0) and sepW[nT] or 0)) or 0
      local trailLeast = Z.crumbSlack + (canFold > 0 and dotsW or 0) + lastW
      HubBar.view.least = floor(leftEnd + rightW + Z.gap + Z.near + need.fixed - save - floorSave + trailLeast + least + 0.999)
    else
      HubBar.view.least = nil
    end
  end
  if isTable(m.about) then
    local label = aboutShort and HubBar.ABOUT_SHORT or tostring(m.about.label or HD().ABOUT)
    if o.aboutText ~= label then call(o.about.fs, "SetText", label) o.aboutText = label end
  end
  HubBar.view.form, HubBar.view.aboutShort, HubBar.view.boxFloor = form, aboutShort, boxFloor
  HubBar.view.floorShort, HubBar.view.words, HubBar.view.slot = floorShort, words, slot
  local wikiWidth = 320 + 140 * min(1, max(0, (w - 938) / 500))
  if wikiBox then
    -- Studio caps the input at 460 beside its 100-wide type selector.
    -- Spend spare width on the trail before folding any of its links.
    while skip < canFold and trail(skip) + 240 > room do skip = skip + 1 end
    wikiWidth = max(240,min(460 + Z.typeW,room-trail(skip)))
  end
  if skip > 0 then
    -- the crumbs put away go with their arrows and the separators between them; "..." stands in their place
    local folded = trail(skip)
    for i = 1, skip do fixed = fixed - arrowW[i] - (i > 1 and sepW[i] or 0) end
    fixed, natural = fixed + dotsW, folded
  end
  HubBar.foldCrumbs(m, skip)
  local boxW
  if m.box == "wiki" then
    -- The bar sits one unit inside the window on each side. Give the field its share
    -- before clipping measured crumbs. The same edit box stays focused across resizes.
    boxW = wikiWidth
  elseif m.box == "small" then
    boxW = min(Z.pageBox, max(120, room - 120))
  else
    boxW = max(boxFloor, room - natural)                       -- all the spare width (the mock-up's search box)
  end
  boxW = floor(max(80, min(boxW, room)))
  call(o.box, "SetWidth", boxW)
  local boxH = wikiBox and Z.boxH or (m.box == "wiki" and 30 or Z.boxH)
  call(o.box, "SetHeight", boxH)
  call(o.typeButton, "SetHeight", boxH - 2)
  call(o.typeEdge, "SetHeight", boxH - 2)
  -- The compact map bar has room for the type selector and a short prompt. Leave typed text alone.
  local hint = o.showIndex and boxW <= Z.compactBox and NS.HubBarData.PAGE_HINT or m.hint
  -- (M1-236) and by measure: the long words only where the box holds them whole, else the short prompt. The small
  -- face is wider than Arial Narrow, and a box a little over compactBox cut the long words.
  if o.sb.hint and hint and hint ~= NS.HubBarData.PAGE_HINT then
    local need = hintWidth(hint)
    if need and need > boxW - Z.textL - 9 then hint = NS.HubBarData.PAGE_HINT end
  end
  if o.sb.hint and hint and o.hint ~= hint then call(o.sb.hint, "SetText", hint) o.hint = hint end
  HubBar.view.hint = o.hint
  local crumbsW = max(0, room - boxW)
  -- cut: the room left for the texts, shared out. Where you are (the last crumb) keeps its width up to half the room;
  -- of the others a crumb shorter than its share keeps its width, the rest are cut to the share (the client draws the
  -- end as "..."). The clipping frame is the last guard.
  local budget = crumbsW - fixed
  local cut = {}
  if natural > crumbsW + 0.5 then
    local order = {}
    local nLast = #texts
    local left = max(0, budget)
    if nLast > skip + 1 then
      local keep = min(texts[nLast], floor(left / 2))
      if keep < texts[nLast] then cut[nLast] = max(1, keep) end
      left = left - keep
      for i = skip + 1, nLast - 1 do order[#order + 1] = i end
    else
      order[1] = nLast
    end
    table.sort(order, function(a, b) return texts[a] < texts[b] end)
    local n = #order
    for k, i in ipairs(order) do
      local share = left / (n - k + 1)
      if texts[i] <= share then
        left = left - texts[i]
      else
        cut[i] = max(1, floor(share))
        left = left - cut[i]
      end
    end
  end
  for i, c in ipairs(m.crumbs or {}) do
    local p = o.pieces[i]
    if cut[i] then call(p.fs, "SetWidth", cut[i]) end
    c.cut = cut[i] ~= nil
    c.width = cut[i] or texts[i]
    c.folded = i <= skip
    if c.folded then c.cut, c.width = false, 0 end
  end
  HubBar.view.skip = skip
  HubBar.view.room, HubBar.view.boxW, HubBar.view.crumbsW, HubBar.view.natural = room, boxW, crumbsW, natural
  HubBar.view.fixed = fixed                                    -- the separators, their gaps and the arrows (tests)
end

-- (M1-241) what each of HubBar.OVER gives back when it goes into the More list, at its narrowest (as the least width
-- counts it: "About", not "About this zone"), by the client's own measures; and what More itself costs
local function overSaves(m)
  local Z, T, tools = HubBar.SIZE, NS.HubMapTools, o.tools
  local saves = {}
  saves.settings = Z.near + o.settings.width()
  saves.about = (m.where == "hub" and isTable(m.about)) and (Z.near + HubBar.aboutWidth(HubBar.ABOUT_SHORT)) or 0
  saves.questIndex = o.showIndex and (Z.near + o.questIndex.width()) or 0
  local gap = isTable(T) and tonumber(T.GAP) or 4
  local zw = tools and tools.zoomR and isFn(T.buttonWidth) and T.buttonWidth(tools, tools.zoomR) or 0
  local mw = tools and tools.marksR and isFn(T.buttonWidth) and T.buttonWidth(tools, tools.marksR) or 0
  local floorOn = tools and tools.floorText ~= nil
  saves.zoom = zw + gap                                        -- Zoom and the gap Marks keeps from it
  saves.marks = mw + (floorOn and gap or 0)                    -- Marks (and the gap Floor keeps from it)
  -- Floor last, alone by then (Zoom and Marks are in More before it): its narrowest wording, no gap
  saves.floor = (floorOn and isFn(T.floorLeast)) and T.floorLeast(tools) or 0
  -- the note mark last (a map that says something: a dungeon's own tiles): the mark and the gap before it
  saves.note = (tools and (tools.noteText or "") ~= "") and ((tonumber(T.SEP) or 8) + (tonumber(T.NOTE_W) or 20)) or 0
  return saves, Z.near + o.more.width()
end

-- (M1-241) the first k of HubBar.OVER put in the More list: the buttons hidden, the right end and the map's tools
-- placed again -> changed
local function setOver(k)
  if (o.overK or 0) == k then return false end
  o.overK, o.over = k, {}
  for i = 1, k do o.over[HubBar.OVER[i]] = true end
  local T = NS.HubMapTools
  if o.tools and isTable(T) and isFn(T.setOver) then T.setOver(o.tools, { zoom = o.over.zoom, marks = o.over.marks, floor = o.over.floor, note = o.over.note }) end
  call(o.questIndex.b, (o.showIndex and not o.over.questIndex) and "Show" or "Hide")
  call(o.clip, "ClearAllPoints")
  call(o.clip, "SetPoint", "LEFT", (o.showIndex and not o.over.questIndex) and o.questIndex.b or o.fwd.b, "RIGHT", HubBar.SIZE.gap, 0)
  call(o.clip, "SetPoint", "RIGHT", o.box, "LEFT", -HubBar.SIZE.gap, 0)
  placeRight()
  -- "About this zone" in or out of More: the map's tools hang from the button left of it now, the box from them
  local m = o.model or {}
  if m.where == "hub" then
    call(o.about.b, (isTable(m.about) and not o.over.about) and "Show" or "Hide")
    local action = HubBar.action(m) or rightEnd()
    if m.battleground then
      o.battleground.place("RIGHT", action.b, "LEFT", -HubBar.SIZE.near, 0)
      action = o.battleground
    end
    if o.tools and o.toolsAt ~= action then
      call(o.tools.root, "ClearAllPoints")
      call(o.tools.root, "SetPoint", "RIGHT", action.b, "LEFT", -HubBar.SIZE.near, 0)
      o.toolsAt = action
    end
  end
  ruleSync()
  if mo and HubBar.menuShown() and mo.piece == o.morePiece then HubBar.menuClose("the bar changed") end
  return true
end

-- The bar arranged, and on the map as few buttons put in the More list as its width needs: arranged once with what
-- is in More now, then the least width with none and with all of them is worked out from the measures (overSaves),
-- and when another count fits better it is taken and the bar arranged again (once). HubBar.view.least is the least
-- with every one of them in More: what a window cut at the map's right edge needs (NS.Window, HubBar.least).
local function arrange()
  if not o then return end
  arrangeOnce()
  local m = o.model or {}
  local leastK = HubBar.view.least
  if not (m.where == "hub" and o.tools and type(leastK) == "number") then
    if (o.overK or 0) > 0 and m.where ~= "hub" then setOver(0) arrangeOnce() end
    HubBar.view.over = o.overK or 0
    return
  end
  local saves, moreCost = overSaves(m)
  local k0 = o.overK or 0
  local least0 = leastK - (k0 > 0 and moreCost or 0)
  for i = 1, k0 do least0 = least0 + saves[HubBar.OVER[i]] end
  local w = barWidth()
  local want, lk = #HubBar.OVER, least0
  for k = 0, #HubBar.OVER do
    lk = least0 + (k > 0 and moreCost or 0)
    for i = 1, k do lk = lk - saves[HubBar.OVER[i]] end
    if w >= lk then want = k break end
  end
  local all = least0 + moreCost
  for _, key in ipairs(HubBar.OVER) do all = all - saves[key] end
  if want ~= k0 then
    setOver(want)
    arrangeOnce()
  end
  -- the coordinates outrank Settings, "About this zone" and Quest index (not Zoom or Marks): where they went (form
  -- "none" on a map that gives some), one more of those three goes into More while that brings them back
  local need = HubBar.view.need
  local hasForms = isTable(need) and isTable(need.forms) and #need.forms > 0
  if HubBar.view.form == "none" and hasForms and (o.overK or 0) < HubBar.COORDS_OVER then
    local k = o.overK or 0
    while HubBar.view.form == "none" and k < HubBar.COORDS_OVER do
      k = k + 1
      setOver(k)
      arrangeOnce()
    end
    if HubBar.view.form == "none" and k ~= want then setOver(want) arrangeOnce() end
  end
  HubBar.view.leastNone = least0
  HubBar.view.least = floor(all + 0.999)
  HubBar.view.over = o.overK or 0
end
HubBar.arrange = arrange

-- (M1-241) the More list: what the bar put in it, in the bar's own order from left to right -> list of { text, pick }
function HubBar.moreList()
  local list = {}
  if not (o and (o.overK or 0) > 0) then return list end
  local over, m, T, tools = o.over, o.model or {}, NS.HubMapTools, o.tools
  if over.questIndex and o.showIndex then
    list[#list + 1] = { text = "All quests", pick = function() return hubCall("go", "quests", nil, nil, "all") end }
  end
  -- the note mark's words: lines to read, not to press (More's tooltip has them whole)
  if over.note and tools and (tools.noteText or "") ~= "" then
    list[#list + 1] = { text = (isTable(T) and T.WORDS and T.WORDS.note) or "About this map", head = true }
    for _, s in ipairs(tools.notes or {}) do list[#list + 1] = { text = s, info = true } end
  end
  if over.floor and tools and isTable(T) and tools.floorText ~= nil then
    list[#list + 1] = { text = "Next floor (now " .. tostring(tools.floorWhole or tools.floorText) .. ")",
      pick = function() return T.pressFloor(tools) end }
  end
  if over.marks and tools and isTable(T) then
    list[#list + 1] = { text = "Marks on this map", pick = function() return T.pressMarks(tools, o.more.b) end }
  end
  if over.zoom and tools and isTable(T) then
    local zoomed = isFn(T.zoomed) and T.zoomed() or false
    list[#list + 1] = { text = zoomed and "Zoom: back to the whole map" or "Zoom in one step",
      pick = function() return T.pressZoom(tools) end }
  end
  if over.about and isTable(m.about) and isTable(m.about.link) then
    local a = m.about
    list[#list + 1] = { text = tostring(a.label or HD().ABOUT), pick = function()
      return hubCall("go", a.link.kind, a.link.id, a.link.variant)
    end }
  end
  if over.settings then
    list[#list + 1] = { text = "Settings", pick = function()
      local S = NS.Settings
      if isTable(S) and isFn(S.open) then S.open() return true end
      return false
    end }
  end
  return list
end

-- (M1-241) More pressed: its list opens, hung from it (the crumbs' own list); pressed again, it closes -> opened
function HubBar.pressMore()
  if not (o and (o.overK or 0) > 0) then return false end
  if mo and HubBar.menuShown() and mo.piece == o.morePiece then
    HubBar.menuClose("its button again")
    return false
  end
  o.morePiece.crumb = { text = "More", menu = "more", options = HubBar.moreList(), noBox = true }
  return HubBar.menuOpen(o.morePiece.crumb, o.more.b)
end
-- (M1-241) the bar's least width on the map, as its last arrangement measured it (nil: not arranged on a map yet,
-- or no measure). The window cut for the column put away is never narrower.
function HubBar.least()
  local v = HubBar.view
  return isTable(v) and type(v.least) == "number" and v.least or nil
end

function HubBar.layout(frame, w, h)
  if not o then return end
  if type(w) == "number" and w > 0 then o.w = w end
  arrange()
  local S = NS.HubSuggest
  if S and S.layout and o.where == "page" then S.layout() end
end

---------------------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------------------

local function paintCrumbs(m)
  local Sk, C, Z = K(), colours(), HubBar.SIZE
  local prev = nil
  local drawn = {}
  for i, c in ipairs(m.crumbs or {}) do
    local p = crumbPiece(i)
    p.crumb = c
    if i > 1 then
      Sk.ink(p.sep, C.hubFaint)
      call(p.sep, "ClearAllPoints")
      call(p.sep, "SetPoint", "LEFT", prev, "RIGHT", Z.crumbGap, 0)
      call(p.sep, "Show")
      prev = p.sep
    else
      call(p.sep, "Hide")
    end
    -- (M1-243, the hub's mix) every crumb in the text face, where you are too (it was Friz, "crumbZone"); where you
    -- are stands out by its ink alone
    local role = "wkCrumb"
    if p.role ~= role then Sk.font(p.fs, role, Z.crumbSize) p.role = role end
    Sk.ink(p.fs, c.current and C.hubText or C.hubDim)
    local W = NS.WikiPage
    local text = tostring(c.text or "")
    if o.warm and text=="Browse the Compendium" then text="Compendium" end
    if isTable(W) and isFn(W.safe) then local ok, s = pcall(W.safe, text) if ok and type(s) == "string" then text = s end end
    call(p.fs, "SetText", text)
    call(p.fs, "ClearAllPoints")
    if prev then call(p.fs, "SetPoint", "LEFT", prev, "RIGHT", Z.crumbGap, 0)
    else call(p.fs, "SetPoint", "LEFT", o.clip, "LEFT", 0, 0) end
    call(p.fs, "Show")
    call(p.b, "Show")
    call(p.b, "EnableMouse", c.open == true)
    prev = p.fs
    if c.menu then
      call(p.arrow, "ClearAllPoints")
      call(p.arrow, "SetPoint", "LEFT", p.fs, "RIGHT", Z.arrowGap, 0)
      call(p.arrow, "EnableMouse", isFn(HubBar.menuPress))
      call(p.arrow, "Show")
      prev = p.arrow
    else
      call(p.arrow, "Hide")
    end
    drawn[i] = p
  end
  for i = #(m.crumbs or {}) + 1, #o.pieces do
    local p = o.pieces[i]
    p.crumb = nil
    call(p.sep, "Hide") call(p.fs, "Hide") call(p.b, "Hide") call(p.arrow, "Hide")
  end
  o.skip = 0                                                   -- (M1-238) every crumb is back: arrange() folds again
  if o.dots then
    call(o.dots.fs, "Hide")
    call(o.dots.b, "Hide")
    local last = (m.crumbs or {})[#(m.crumbs or {})]
    if o.dots.crumb then o.dots.crumb.here = isTable(last) and last.here or nil end   -- an open "..." list follows the zone
  end
  return drawn
end

function HubBar.paint(frame, scopes, env)
  if not o then return end
  local HD = NS.HubBarData
  if not (isTable(HD) and isFn(HD.model)) then return end
  local ok, m = pcall(HD.model, o.host)
  if not ok or not isTable(m) then caught("the hub's top bar (its model)", m) return end
  HubBar.paints = HubBar.paints + 1
  if m.where == "view" and o.host.state and o.host.state.view == "search" then m.box = "wiki" end
  local modern = m.box=="wiki" and HubBar.palette()~=K().MIDNIGHT
  -- Studio starts direct section entries at Compendium. Preserve the
  -- contextual trail on nested views such as Classes and races > Shaman.
  if modern and m.where=="page" and #m.crumbs==1 then
    local leaf=m.crumbs[1]
    if leaf.text~="Compendium" and leaf.text~="Browse the Compendium" and leaf.text~=NS.Wiki.TITLE then
      table.insert(m.crumbs,1,{text="Compendium",page=true,open=true,link={kind="home"}})
    end
  end
  if modern and m.where=="page" then
    local visit=NS.Wiki and isFn(NS.Wiki.visit) and NS.Wiki.visit()
    local parent=m.crumbs[#m.crumbs]
    local previous=m.crumbs[#m.crumbs-1]
    local page=NS.WikiView and NS.WikiView.page
    local model=page and page.model
    if parent and parent.text=="Gear Finder" then parent.text="Gear finder" end
    if previous and parent.text==previous.text.." loot" then parent.text="Loot" end
    if parent and visit and visit.sectionLabel and parent.text~=visit.sectionLabel then
      parent.current,parent.section,parent.visit=false,visit.sectionLabel,visit
      parent.open=model and model.navigationState==visit.redesign and model.sectionParent~=nil or false
      m.crumbs[#m.crumbs+1]={text=visit.sectionLabel,current=true,page=true,open=false}
    end
  end
  local changed = o.where ~= m.where or (o.model and o.model.box ~= m.box) or modern~=o.warm
  o.warm=modern
  o.model, o.where = m, m.where
  if changed then
    local Sk, C = K(), colours()
    if modern and not o.homeIcon then
      local ok,icon=call(o.home,"CreateTexture",nil,"ARTWORK")
      if ok and icon then
        call(icon,"SetSize",24,24)
        call(icon,"SetPoint","CENTER",o.home,"CENTER",0,0)
        local loaded,result=call(icon,"SetTexture","Interface\\Icons\\INV_Misc_Book_09")
        if loaded and result~=false then o.homeIcon=icon else call(icon,"Hide") end
      end
    end
    if o.homeIcon then
      call(o.homeIcon,modern and "Show" or "Hide")
      for _,tex in ipairs(o.book) do call(tex,modern and "Hide" or "Show") end
    end
    local size=modern and HubBar.SIZE.sq or HubBar.SIZE.close
    call(o.close.b,"SetSize",size,size)
    local ink=modern and C.hubDim or Sk.C.hubDim
    call(o.glass,"SetVertexColor",ink[1],ink[2],ink[3],1)
    for _,tex in ipairs(o.glassHandle) do Sk.fill(tex,ink) end
    Sk.fill(o.bg, C.hubBar)
    Sk.fill(o.rule, C.hubLine2)
    Sk.fill(o.boxBg, C.hubWell)
    Sk.fill(o.typeBg, modern and C.hubPanel or C.hubPanel2)
    Sk.fill(o.typeEdge, C.hubLine)
    Sk.ink(o.typeLabel, m.where == "page" and C.hubText or C.hubGold)
    if o.sb.hint then Sk.ink(o.sb.hint, m.where == "page" and C.hubFaint or C.faint) end
    local _, focus = call(o.box, "HasFocus")
    Sk.edgeColour(o.boxEdge, focus and C.hubGold or C.hubLine)
    for _, control in ipairs({o.back, o.fwd, o.settings, o.close, o.mapB, o.questIndex}) do control.paint() end
    if o.loot then o.loot.paint() end
  end
  setOn(o.back, m.canBack == true)
  setOn(o.fwd, m.canForward == true)
  local wiki = NS.Wiki
  local showIndex = (m.where == "hub" or modern) and isTable(wiki) and isFn(wiki.registered) and wiki.registered("quests") ~= nil
  if o.showIndex ~= showIndex then
    o.showIndex = showIndex
    local idx = showIndex and not (o.over and o.over.questIndex)
    call(o.questIndex.b, idx and "Show" or "Hide")
    call(o.clip, "ClearAllPoints")
    call(o.clip, "SetPoint", "LEFT", idx and o.questIndex.b or o.fwd.b, "RIGHT", HubBar.SIZE.gap, 0)
    call(o.clip, "SetPoint", "RIGHT", o.box, "LEFT", -HubBar.SIZE.gap, 0)
  end
  -- "About this zone" on the map, "Map" on a page or a view; the box's right edge follows the one shown
  local showAbout = m.where == "hub" and isTable(m.about) and not (o.over and o.over.about)
  fullSync()
  local action = HubBar.action(m) or rightEnd()
  call(o.about.b, showAbout and "Show" or "Hide")
  call(o.mapB.b, (m.where ~= "hub" and isTable(m.map)) and "Show" or "Hide")
  if isTable(m.map) then call(o.mapB.fs, "SetText", tostring(m.map.label or "Map")) end
  call(o.battleground.b, m.battleground and "Show" or "Hide")
  if m.battleground then
    call(o.battleground.fs, "SetText", m.battleground.name)
    o.battleground.place("RIGHT", action.b, "LEFT", -HubBar.SIZE.near, 0)
    action = o.battleground
  end
  -- (M1-238) the map's tools: on the map only, left of that button; the box ends at their left (arrange() gives
  -- them their room and writes "About this zone" whole or short)
  local tools = o.tools
  if tools then
    local showTools = m.where == "hub"
    call(tools.root, showTools and "Show" or "Hide")
    if showTools then
      if o.toolsAt ~= action then
        call(tools.root, "ClearAllPoints")
        call(tools.root, "SetPoint", "RIGHT", action.b, "LEFT", -HubBar.SIZE.near, 0)
        o.toolsAt = action
      end
      action = tools.rec
    end
  end
  ruleSync()
  if o.boxAt ~= action then HubBar.anchorBox(action) end
  paintCrumbs(m)
  arrange()
  -- (M1-238) an open "..." list names the crumbs of THIS paint (its lines press them)
  -- (with none put away any more, after a follow, the list keeps the lines it had: it is never emptied under a
  -- player who is typing in it)
  if mo and o.dots and mo.piece == o.dots and HubBar.menuShown() and isTable(mo.crumb) and mo.crumb == o.dots.crumb
      and (o.skip or 0) > 0 then
    mo.list = HubBar.dotsList()
    mo.crumb.options = mo.list
    menuPaint()
  end
  HubBar.menuFollow()
  -- what was drawn (tests)
  local v = HubBar.view
  v.where, v.back, v.forward = m.where, m.canBack == true, m.canForward == true
  v.about = showAbout and m.about.label or nil
  v.aboutText = showAbout and o.aboutText or nil               -- what the button reads ("About" where it is narrow)
  v.tools = (tools ~= nil and m.where == "hub") or false
  v.map = (m.where ~= "hub" and isTable(m.map)) and m.map.label or nil
  v.settings, v.paints = true, HubBar.paints
  v.restore = o.full == true                                   -- the way out of full screen shows
  v.crumbs = {}
  for i, c in ipairs(m.crumbs or {}) do
    v.crumbs[i] = { text = c.text, open = c.open == true, current = c.current == true, cut = c.cut == true,
      width = c.width, menu = c.menu, zone = c.zone, link = c.link, arrow = c.menu ~= nil, level = c.level, key = c.key,
      here = c.here, folded = c.folded == true }
  end
end

-- The window hides: the keyboard goes back to the game with it (the player closed it), no tooltip stays
function HubBar.hide(frame)
  untip()
  HubBar.menuClose("window hidden")
  if o and o.box then call(o.box, "ClearFocus") end
end

function HubBar.onText(fn) if isFn(fn) then textFns[#textFns + 1] = fn end end

function HubBar.sync()
  if not (o and o.sb and isFn(o.sb.sync)) then return false end
  local okF, has = call(o.box, "HasFocus")
  if okF and has == true then return false end              -- the box is the player's while it has the keyboard
  local ok, err = pcall(o.sb.sync)
  if not ok then caught("the hub's search box (sync)", err) return false end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- The slot (registered at load; the window builds it only while the hub is on)
---------------------------------------------------------------------------------------------------------------

do
  local H = NS.Hub
  if isTable(H) and isFn(H.slot) then
    H.slot({ key = "bar", build = function(parent, host) return HubBar.build(parent, host) end,
      layout = function(frame, w, h) HubBar.layout(frame, w, h) end,
      paint = function(frame, scopes, env) HubBar.paint(frame, scopes, env) end,
      hide = function(frame) HubBar.hide(frame) end })
  end
  -- (M1-236) the small face taken late: the crumbs and the buttons were measured in the fall back's letters, and the
  -- search box had what they left. A bar that was painted arranges ITSELF again from the model it last drew (its
  -- host may never do it: only a new width or a paint arranges). Once for the file: there is one bar.
  local Sk = K()
  if isTable(Sk) and isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function() if o and o.model then HubBar.layout(o.frame) end end)
    -- a crumb's open list is a popup, not painted by the window: hung again LAST, when the crumbs have their places
    Sk.onSmallFace(function() HubBar.menuAgain() end, true)
  end
end

-- The bar loads after both the search view and the hub.
if NS.Hub and NS.Hub.registerReturn and NS.SearchView then
  NS.Hub.registerReturn("search", NS.SearchView.capture, NS.SearchView.restore)
end
