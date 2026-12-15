-- Kobold's Candle: the hub's top bar (slice S02 of the one-window plan, 2026-12-13; S12 adds the crumbs' lists).
-- DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua) does. The contract is in notes/hub.md
-- ("The top bar's model"); how this file works is in notes/hub-bar.md. NOT SEEN IN GAME: nothing here has been tried
-- in the game.
--
-- It fills the slot "bar" (NS.Hub.slot{ key = "bar", build, layout, paint, hide }, registered at load) and draws what
-- NS.HubBarData.model(host) answers, left to right, as the mock-up's hub_0.png (hub-a-spec.md parts 2 to 7):
--   the flame (Home), Back, Forward, the crumbs (a small arrow after each crumb that has a menu), the search box,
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

local type, ipairs, pcall, tostring, tonumber, rawget, unpack = type, ipairs, pcall, tostring, tonumber, rawget, unpack
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

-- The mock-up's numbers (hub-a-spec.md part 2: 14 px padding, 12 between items; the search box 29 high). The height
-- was the mock-up's 52; since 2026-12-14 it is 38 (NS.Hub.SIZE.bar is the one the window lays out by): the owner asked
-- for a bigger map with the room taken "from the margins at the top", and the 14 it gave up are the strip under the
-- map. Everything in the bar is centred on its middle line, so nothing else moved; the flame's button is 30 (was 32).
HubBar.SIZE = {
  h = 38, pad = 12, gap = 12, near = 8,          -- the bar's height; its padding; between items; between close neighbours
  flameW = 26, flameH = 30, artW = 18, artH = 24, -- the flame's button and its picture (the mock-up's 18 x 24)
  coreW = 9, coreH = 12,                         -- the flame's lighter heart (the mock-up's flame has two colours)
  sq = 24, close = 30, cross = 9,            -- Back and Forward; Close (the mock-up's 31 px box) and its thin cross
  boxH = 29, boxMin = 220, pageBox = 230,        -- the search box: its height, its least width on the map, its width on a page
  textL = 32, glassX = 10, glass = 13,          -- the box's text inset past the magnifier; where the magnifier is; its ring
  crumbH = 26, crumbGap = 8, arrowGap = 8, arrowW = 9, arrowH = 14,
  crumbSize = 14,                                -- the crumbs' type (the mock-up's 14 px; where you are in a heavier face)
  btnPadX = 12, btnPadY = 6, chipPadX = 8, chipPadY = 4,
}
HubBar.GLASS = "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga"   -- the magnifier's ring: our own art
HubBar.NAME = "KoboldsCandleHubSearch"
HubBar.FLAME = "Interface\\AddOns\\KoboldsCandle\\Art\\pin.tga"   -- our own art, tinted as the Compendium's flame
HubBar.FLAME_CROP = { 0.25, 0.75, 5 / 64, 56 / 64 }                -- pin.tga's drop: x 16-48, y 5-56 of its 64 x 64
HubBar.SEP = "\226\128\186"                                        -- the crumbs' separator, as the window's own crumb
HubBar.view = {}
HubBar.paints = 0

local o = nil            -- the built bar (one window, one bar)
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
  if kind == "square" then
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
    local lit = rec.on
    Sk.edgeColour(rec.edge, (lit and rec.hover) and C.hubGold or C.hubLine, lit and 1 or 0.5)
    Sk.fill(rec.bg, (lit and rec.hover) and C.hubPanel2 or C.hubPanel, lit and 1 or 0.5)
    local ink = lit and ((kind == "square") and C.hubDim or C.hubText) or C.hubFaint
    Sk.ink(rec.fs, ink, lit and 1 or 0.45)
    -- a mark drawn from textures in place of a letter (Close's cross): the label's colour, gold under the mouse
    for _, t in ipairs(rec.marks or {}) do Sk.fill(t, (lit and rec.hover) and C.hubGold or ink, lit and 1 or 0.45) end
    local soft = tonumber(HubBar.CROSS_SOFT) or 0
    for _, t in ipairs(rec.softMarks or {}) do Sk.fill(t, (lit and rec.hover) and C.hubGold or ink, (lit and 1 or 0.45) * soft) end
  end
  -- hug: where the BUTTON's edge goes; its label is put inside it by the padding
  function rec.place(point, rel, relPoint, x, y)
    if kind == "square" then
      call(b, "ClearAllPoints")
      call(b, "SetPoint", point, rel, relPoint or point, x or 0, y or 0)
      return
    end
    local dx = point:find("LEFT") and padX or (point:find("RIGHT") and -padX or 0)
    call(rec.fs, "ClearAllPoints")
    call(rec.fs, "SetPoint", point, rel, relPoint or point, (x or 0) + dx, y or 0)
  end
  function rec.width()
    if kind == "square" then return w end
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
    Sk.ink(p.fs, C.hubGold)
    tip(me, { { text = tostring(c.text) }, { text = c.zone and "Show this map." or "Open this page.", colour = C.hubDim } })
  end)
  setScript(p.b, "OnLeave", function()
    local c = p.crumb
    if isTable(c) then Sk.ink(p.fs, c.current and C.hubText or C.hubDim) end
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
    return hubCall("go", c.link.kind, c.link.id, c.link.variant) == true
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

-- the list's height for `rows` lines (its top stays where it is: the frame hangs from its TOPLEFT)
local function menuHeight(rows)
  local M = HubBar.MENU
  return M.pad + M.boxH + M.gap + max(1, rows) * M.row + M.pad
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
    local l = Dd.first(Dd.narrow(mo.list, mo.typed))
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
  local top = M.pad + M.boxH + M.gap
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
      if l.swap ~= nil then ct = HubBar.SEP                -- a continent: its places come in this same list
      elseif D and not (l.back or l.about) and l.kind ~= "continent" then ct = D.count(l.key) end
      Sk.font(r.fs, "body")
      Sk.ink(r.fs, l.cur and C.hubGold or ((l.back or l.about) and C.hubDim or C.hubText))
      call(r.fs, "SetText", text)
      call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", (l.back and M.headX) or M.nameX, 0)
      -- the name ends at the count's own left edge (never at an estimated width), else at the line's
      if ct then call(r.fs, "SetPoint", "RIGHT", r.count, "LEFT", -M.countGap, 0)
      else call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -M.countR, 0) end
      call(r.b, "EnableMouse", true)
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
    call(r.fs, "SetText", ((D and D.NONE) or "No place called \"%s\""):format(tostring(mo.typed)))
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
  v.none, v.into, v.h = #shown == 0, mo.into, menuHeight(rows)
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
  local list = D.menu(crumb, o.host)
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
  if not (okF and has == true) then call(mo.box, "SetText", "") call(mo.hint, "Show") end
  -- under its crumb, inside the window (the crumb's left edge read from the client, as the window's own units)
  local wf = winFrame()
  local left
  local fl, wl = num(mo.piece and mo.piece.fs, "GetLeft"), num(wf, "GetLeft")
  if fl and wl then left = fl - wl end
  local x, y, w, _, fit = HubBar.menuPlace(left, num(wf, "GetWidth"), num(wf, "GetHeight"), 100000)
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

function HubBar.build(parent, host)
  local Sk, C, Z = K(), K().C, HubBar.SIZE
  o = { host = host, pieces = {}, w = nil, where = nil }
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  call(f, "SetAllPoints", parent)
  o.bg = Sk.rect(f, C.hubBar, "BACKGROUND")
  call(o.bg, "SetAllPoints", f)
  local rule = Sk.rect(f, C.hubLine2, "BORDER")
  call(rule, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  call(rule, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(rule, "SetHeight", 1)

  -- at the left: the flame (Home), Back, Forward
  local flame = CreateFrame("Button", nil, f)
  o.flame = flame
  call(flame, "SetSize", Z.flameW, Z.flameH)
  call(flame, "SetPoint", "LEFT", f, "LEFT", Z.pad, 0)
  o.flameArt = flame:CreateTexture(nil, "ARTWORK")
  call(o.flameArt, "SetTexture", HubBar.FLAME)
  local fc = C.flame or C.hubGold
  call(o.flameArt, "SetVertexColor", fc[1], fc[2], fc[3], 1)
  call(o.flameArt, "SetSize", Z.artW, Z.artH)
  call(o.flameArt, "SetTexCoord", unpack(HubBar.FLAME_CROP))   -- the drop alone, without the art's empty border
  call(o.flameArt, "SetPoint", "CENTER", flame, "CENTER", 0, 0)
  -- its lighter heart: the same art of ours, smaller, low in the flame (the mock-up's flame has two colours)
  o.flameCore = flame:CreateTexture(nil, "ARTWORK", nil, 1)
  call(o.flameCore, "SetTexture", HubBar.FLAME)
  local hc = C.gold or C.hubGold
  call(o.flameCore, "SetVertexColor", hc[1], hc[2], hc[3], 1)
  call(o.flameCore, "SetSize", Z.coreW, Z.coreH)
  call(o.flameCore, "SetTexCoord", unpack(HubBar.FLAME_CROP))
  call(o.flameCore, "SetPoint", "BOTTOM", o.flameArt, "BOTTOM", 0, 2)
  o.flameEdge = Sk.edge(flame, C.hubGold)
  Sk.edgeColour(o.flameEdge, C.hubGold, 0)
  call(flame, "EnableMouse", true)
  if isFn(flame.RegisterForClicks) then pcall(flame.RegisterForClicks, flame, "LeftButtonUp") end
  setScript(flame, "OnClick", function() hubCall("go", "home") end)
  setScript(flame, "OnEnter", function(me)
    Sk.edgeColour(o.flameEdge, C.hubGold, 1)
    tip(me, { { text = "Home" }, { text = "The Compendium's home page.", colour = C.hubDim } })
  end)
  setScript(flame, "OnLeave", function() Sk.edgeColour(o.flameEdge, C.hubGold, 0) untip() end)

  o.back = button(f, "square", "<", "button", function() hubCall("back") end, function(rec)
    return { { text = "Back" }, { text = rec.on and "Where you were before." or "Nowhere to go back to.", colour = C.hubDim } }
  end, Z.sq, Z.sq)
  o.back.place("LEFT", flame, "RIGHT", 6, 0)
  o.fwd = button(f, "square", ">", "button", function() hubCall("forward") end, function(rec)
    return { { text = "Forward" }, { text = rec.on and "Where you came back from." or "Nowhere to go forward to.", colour = C.hubDim } }
  end, Z.sq, Z.sq)
  o.fwd.place("LEFT", o.back.b, "RIGHT", 4, 0)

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
  o.settings = button(f, "chip", "Settings", "chip", function()
    local S = NS.Settings
    if isTable(S) and isFn(S.open) then S.open() end
  end, { { text = "Settings" }, { text = "Candle's settings.", colour = C.hubDim } })
  o.settings.place("RIGHT", o.close.b, "LEFT", -Z.near, 0)
  o.about = button(f, "hug", "About this zone", "button", function()
    local a = o.model and o.model.about
    if isTable(a) and isTable(a.link) then hubCall("go", a.link.kind, a.link.id, a.link.variant) end
  end, { { text = "About this zone" }, { text = "This zone's page in the Compendium.", colour = C.hubDim } })
  o.about.place("RIGHT", o.settings.b, "LEFT", -Z.near, 0)
  o.mapB = button(f, "hug", "Map", "button", function() hubCall("go", "hub") end,
    { { text = "Map" }, { text = "Back to the map.", colour = C.hubDim } })
  o.mapB.place("RIGHT", o.settings.b, "LEFT", -Z.near, 0)
  call(o.mapB.b, "Hide")

  -- the search box: a second Panel.searchBox, waiting for Enter (notes/hub.md 3.3.3)
  local st = isTable(host) and isTable(host.state) and host.state or nil
  if not st and isTable(NS.State) and isFn(NS.State.new) then st = NS.State.new({}) end
  local HD = NS.HubBarData
  o.sb = NS.Panel.searchBox(f, st, { name = freeName(), commit = "enter", width = Z.boxMin, height = Z.boxH,
    hint = isTable(HD) and HD.HINT or nil })
  o.box = o.sb.box
  -- Escape with the suggestions open closes them first; the box keeps the keyboard; a second Escape is the box's own
  -- (gives the keyboard back). The window's Escape order (notes/hub-open-close.md) starts with the box: unchanged.
  -- (S14's line, notes/hub-suggest.md, added by S11's fix round)
  do
    local own = isFn(o.box.GetScript) and o.box:GetScript("OnEscapePressed") or nil
    setScript(o.box, "OnEscapePressed", function(me, ...)
      local S = NS.HubSuggest
      if isTable(S) and isFn(S.escape) then
        local okE, took = pcall(S.escape)
        if okE and took == true then return end
      end
      if isFn(own) then return own(me, ...) end
    end)
  end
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
  hook(o.box, "OnEditFocusGained", function() Sk.edgeColour(o.boxEdge, C.hubGold) end)
  hook(o.box, "OnEditFocusLost", function() Sk.edgeColour(o.boxEdge, C.hubLine) end)
  -- what is typed, offered to whoever listens (S14's suggestions); the box itself is never touched here
  hook(o.box, "OnTextChanged", function(me, user)
    if #textFns == 0 then return end
    local okT, t = call(me, "GetText")
    t = (okT and type(t) == "string") and t or ""
    for _, fn in ipairs(textFns) do
      local ok, err = pcall(fn, t, user)
      if not ok then caught("the hub's search box (a listener)", err) end
    end
  end)

  -- the crumbs: a clipping frame from Forward to the search box (its right edge IS the box's left, less the gap)
  o.clip = CreateFrame("Frame", nil, f)
  call(o.clip, "SetHeight", Z.crumbH)
  call(o.clip, "SetPoint", "LEFT", o.fwd.b, "RIGHT", Z.gap, 0)
  call(o.clip, "SetPoint", "RIGHT", o.box, "LEFT", -Z.gap, 0)
  call(o.clip, "SetClipsChildren", true)
  HubBar.anchorBox(o.about)
  return f
end

-- the button shown between the box and Settings: "About this zone" on the map (none when there is no zone, or the
-- zone is a quest category), "Map" on a page or a view
function HubBar.action(m)
  if not (o and isTable(m)) then return nil end
  if m.where == "hub" then return isTable(m.about) and o.about or nil end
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

-- the pieces' widths: each crumb's text as the client measures it, the separators, the arrows, the gaps
local function arrange()
  if not o then return end
  local Z, m = HubBar.SIZE, o.model or {}
  local w = barWidth()
  local action = HubBar.action(m)
  local leftEnd = Z.pad + Z.flameW + 6 + Z.sq + 4 + Z.sq + Z.gap
  local rightW = Z.pad + Z.close + Z.near + o.settings.width() + Z.gap
  if action then rightW = rightW + Z.near + action.width() end
  local room = max(0, w - leftEnd - rightW - Z.gap)          -- the crumbs, the gap, the box
  -- the trail's own width at its natural size
  local fixed, texts = 0, {}
  for i, c in ipairs(m.crumbs or {}) do
    local p = o.pieces[i]
    call(p.fs, "SetWidth", 0)                                  -- natural width again before it is measured
    texts[i] = measure(p.fs, p.role, Z.crumbSize)
    if i > 1 then fixed = fixed + 2 * Z.crumbGap + measure(p.sep, "wkCrumb", Z.crumbSize) end
    if c.menu then fixed = fixed + Z.arrowGap + Z.arrowW end
  end
  local natural = fixed
  for _, t in ipairs(texts) do natural = natural + t end
  local boxW
  if m.box == "small" then
    boxW = min(Z.pageBox, max(120, room - 120))
  else
    boxW = max(Z.boxMin, room - natural)                       -- all the spare width (the mock-up's search box)
  end
  boxW = floor(max(80, min(boxW, room)))
  call(o.box, "SetWidth", boxW)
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
    if nLast > 1 then
      local keep = min(texts[nLast], floor(left / 2))
      if keep < texts[nLast] then cut[nLast] = max(1, keep) end
      left = left - keep
      for i = 1, nLast - 1 do order[i] = i end
    else
      order[1] = 1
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
  end
  HubBar.view.room, HubBar.view.boxW, HubBar.view.crumbsW, HubBar.view.natural = room, boxW, crumbsW, natural
  HubBar.view.fixed = fixed                                    -- the separators, their gaps and the arrows (tests)
end
HubBar.arrange = arrange

function HubBar.layout(frame, w, h)
  if not o then return end
  if type(w) == "number" and w > 0 then o.w = w end
  arrange()
end

---------------------------------------------------------------------------------------------------------------
-- Painting
---------------------------------------------------------------------------------------------------------------

local function paintCrumbs(m)
  local Sk, C, Z = K(), K().C, HubBar.SIZE
  local prev = nil
  local drawn = {}
  for i, c in ipairs(m.crumbs or {}) do
    local p = crumbPiece(i)
    p.crumb = c
    if i > 1 then
      call(p.sep, "ClearAllPoints")
      call(p.sep, "SetPoint", "LEFT", prev, "RIGHT", Z.crumbGap, 0)
      call(p.sep, "Show")
      prev = p.sep
    else
      call(p.sep, "Hide")
    end
    local role = c.current and "crumbZone" or "wkCrumb"
    if p.role ~= role then Sk.font(p.fs, role, Z.crumbSize) p.role = role end
    Sk.ink(p.fs, c.current and C.hubText or C.hubDim)
    local W = NS.WikiPage
    local text = tostring(c.text or "")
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
  return drawn
end

function HubBar.paint(frame, scopes, env)
  if not o then return end
  local HD = NS.HubBarData
  if not (isTable(HD) and isFn(HD.model)) then return end
  local ok, m = pcall(HD.model, o.host)
  if not ok or not isTable(m) then caught("the hub's top bar (its model)", m) return end
  HubBar.paints = HubBar.paints + 1
  o.model, o.where = m, m.where
  setOn(o.back, m.canBack == true)
  setOn(o.fwd, m.canForward == true)
  -- "About this zone" on the map, "Map" on a page or a view; the box's right edge follows the one shown
  local showAbout = m.where == "hub" and isTable(m.about)
  local action = HubBar.action(m) or o.settings
  call(o.about.b, showAbout and "Show" or "Hide")
  call(o.mapB.b, (m.where ~= "hub" and isTable(m.map)) and "Show" or "Hide")
  if isTable(m.map) then call(o.mapB.fs, "SetText", tostring(m.map.label or "Map")) end
  if isTable(m.about) then call(o.about.fs, "SetText", tostring(m.about.label or "About this zone")) end
  if o.boxAt ~= action then HubBar.anchorBox(action) end
  -- the box's empty text (a font string of the box's own maker; the box's own text is never set by a paint)
  local hintFs = o.sb and o.sb.hint
  if hintFs and m.hint and o.hint ~= m.hint then call(hintFs, "SetText", m.hint) o.hint = m.hint end
  paintCrumbs(m)
  arrange()
  HubBar.menuFollow()
  -- what was drawn (tests)
  local v = HubBar.view
  v.where, v.back, v.forward = m.where, m.canBack == true, m.canForward == true
  v.about = showAbout and m.about.label or nil
  v.map = (m.where ~= "hub" and isTable(m.map)) and m.map.label or nil
  v.hint, v.settings, v.paints = m.hint, true, HubBar.paints
  v.crumbs = {}
  for i, c in ipairs(m.crumbs or {}) do
    v.crumbs[i] = { text = c.text, open = c.open == true, current = c.current == true, cut = c.cut == true,
      width = c.width, menu = c.menu, zone = c.zone, link = c.link, arrow = c.menu ~= nil, level = c.level, key = c.key,
      here = c.here }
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
end
