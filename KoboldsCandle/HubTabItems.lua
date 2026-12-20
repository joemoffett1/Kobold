-- Kobold's Candle: the Items tab of the shelf under the map, design A (category chips, one-line rows): its DRAWING.
-- The logic is HubTabItemsData.lua; the note is notes/hub-tab-items.md. NOT SEEN IN GAME.
--
-- The owner, 2026-12-14: "It should represent the actual item thats available. You should easily be able to see the
-- item its icon and the tooltip. A shift click with chat open linking the item would be great if possible."
--
-- A BODY of the shelf (notes/hub-shelf.md "Bodies"): registered at load in NS.HubShelfBodies.item (a plain table:
-- nothing is made, shown or listened to before the shelf calls build, so with the hub off nothing of this exists).
--   top     the category chips with their counts (All first; a kind with nothing is not shown); a press filters
--   rows    one item a row, 18 high: its icon (a plain square in its quality's colour until the game has it), its name
--           in its quality's colour, its kind (wide shelf only), a SOLD / DROP / SKIN / PICK box with who sells or
--           drops it here and "+N" other sources, the price or the chance, what a vendor pays (wide shelf only)
--   foot    the hint line, then "left out:" and the five groups off until pressed (each with its count; World drops
--           the fifth, review MF2); the counts are never cut, the hint gives way first (review SI4)
-- Hover: the game's own tooltip of the item (QuestSheet.itemTip, as WikiList's item rows) with every source here under
-- it; Click: the item's page (HubShelf.pickFromBody: the shelf's own path for an item row, Hub.go); Shift-click with
-- the chat box open: the item's link put in that chat box through NS.Game.chatLink (the ONE place, Game.lua; only
-- from HubTabItems.pressRow, noauto_test), else what a click does. NOT SEEN IN GAME.
-- Scrolled by the wheel, whole rows only; only the rows in view have frames (pooled) and only they ask the game for an
-- icon (Skin.item); an item that arrives later repaints its row if it is still in view, nothing is polled.
--
--   HubTabItems.build(parent, host) -> frame; layout(frame, w, h); paint(frame, ctx); hide(frame); count(ctx); busy(ctx)
--   HubTabItems.view(frame) -> what was drawn (tests, scenes): { rows = { { id, name, tag, kind, chip, who, tail, num,
--     extra, icon = "game" | "square", y } }, chips = { { key, text, on, x, y, w, line } }, offs = { ... }, offsRight,
--     offsShort, hint,
--     message, first, total, fit, lines, live, paints, iconAsks, chat }
--   HubTabItems.chat                  why the last shift-click did or did not put the link in the chat box
--   HubTabItems.scroll(frame, rows)   the wheel's work (tests)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local HubTabItems = NS.HubTabItems or {}
NS.HubTabItems = HubTabItems

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function D() return NS.HubTabItemsData end
local function call(o, m, ...) return K().call(o, m, ...) end
local function caught(what, err) if isFn(NS.caught) then pcall(NS.caught, what, err) end end
local function guarded(what, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(what, err) end
end

-- Compact rows keep five items in the small window and eight at the default size, including the heading.
HubTabItems.SIZE = { row = 18, head = 18, bar = 24, foot = 18, pad = 6, icon = 16, chipH = 18, chipPadX = 6, chipGap = 4,
  kind = 112, num = 96, extra = 114, numNarrow = 91, gap = 8, nameGap = 6, srcPadX = 3, track = 3, wheel = 3, boxSq = 7 }
-- faces: the shelf's (the name in body, Friz 13, as the table's names; the rest Arial Narrow)
HubTabItems.FONT = { name = { "body", 13 }, cell = { "pgBody", 13 }, chip = { "small", 11 }, src = { "badge", 9 },
  foot = { "pgNote", 11 }, line = { "pgBody", 13 } }
HubTabItems.GOLD_AT = 25           -- a chance of this much or more is drawn in gold (the prototype's)

local views = setmetatable({}, { __mode = "k" })    -- frame -> our record (nothing is written on a frame)

local function hideGameTip(o)
  if o.gameTip then
    o.gameTip = nil
    local T = rawget(_G, "GameTooltip")
    if isTable(T) then call(T, "Hide") end
  end
  pcall(K().tipHide)
end

---------------------------------------------------------------------------------------------------------------
-- Small parts
---------------------------------------------------------------------------------------------------------------

local function text(parent, font, colour, layer)
  local Sk = K()
  local fs = Sk.text(parent, font[1], colour, layer)
  Sk.font(fs, font[1], font[2])
  return fs
end
local function rect(parent, c, layer, sub, a) return K().rect(parent, c, layer, sub, a) end
local function width(fs, font) local w = K().textWidth(fs, font[1]) return floor((tonumber(w) or 0) + 0.5) end

-- a chip: a button around its label (placed by the label's measured width), optional little square before the label
local function newChip(o, withBox)
  local Sk, C, Z = K(), K().C, HubTabItems.SIZE
  local b = CreateFrame("Button", nil, o.frame)
  o.made = o.made + 1
  local c = { b = b }
  c.bg = rect(b, C.hubChip, "BACKGROUND")
  call(c.bg, "SetAllPoints", b)
  c.edge = Sk.edge(b, C.hubLine)
  c.fs = text(b, HubTabItems.FONT.chip, C.hubDim)
  if withBox then
    c.box = rect(b, C.hubWell, "ARTWORK")
    call(c.box, "SetSize", Z.boxSq, Z.boxSq)
    c.boxEdge = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
      local t = rect(b, C.hubDim, "OVERLAY")
      c.boxEdge[i] = t
      if side == "TOP" or side == "BOTTOM" then
        call(t, "SetPoint", side .. "LEFT", c.box, side .. "LEFT", 0, 0)
        call(t, "SetPoint", side .. "RIGHT", c.box, side .. "RIGHT", 0, 0)
        call(t, "SetHeight", 1)
      else
        call(t, "SetPoint", "TOP" .. side, c.box, "TOP" .. side, 0, 0)
        call(t, "SetPoint", "BOTTOM" .. side, c.box, "BOTTOM" .. side, 0, 0)
        call(t, "SetWidth", 1)
      end
    end
  end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() guarded("the Items tab: a chip", HubTabItems.pressChip, o, c) end)
    b:SetScript("OnEnter", function(me)
      c.hover = true
      HubTabItems.paintChip(c)
      if c.tip then pcall(K().tipShow, me, { c.label, c.tip }) end
    end)
    b:SetScript("OnLeave", function() c.hover = false HubTabItems.paintChip(c) pcall(K().tipHide) end)
  end
  return c
end

function HubTabItems.paintChip(c)
  local Sk, C = K(), K().C
  if c.box then
    -- a left-out group: quiet until pressed, its little square filled while its rows are listed
    Sk.fill(c.bg, (c.hover and C.hubPanel2) or C.hubChip)
    Sk.edgeColour(c.edge, c.on and C.hubGold or C.hubLine2)
    Sk.ink(c.fs, c.on and C.hubText or C.hubDim)
    Sk.fill(c.box, c.on and C.hubAccent or C.hubWell)
  else
    Sk.fill(c.bg, c.on and C.hubAccent or ((c.hover and C.hubPanel2) or C.hubChip))
    Sk.edgeColour(c.edge, c.on and C.hubAccent or C.hubLine)
    Sk.ink(c.fs, c.on and C.hubOnAccent or C.hubDim)
  end
end

-- place a chip with its left edge at x, its top at y (relative to the body); -> its width
local function placeChip(o, c, x, y, label)
  local Z = HubTabItems.SIZE
  call(c.fs, "SetText", label)
  local tw = width(c.fs, HubTabItems.FONT.chip)
  local lead = c.box and (Z.boxSq + 4) or 0
  local w = tw + lead + 2 * Z.chipPadX + 2
  call(c.b, "ClearAllPoints")
  call(c.b, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", x, -y)
  call(c.b, "SetSize", w, Z.chipH)
  if c.box then
    call(c.box, "ClearAllPoints")
    call(c.box, "SetPoint", "LEFT", c.b, "LEFT", Z.chipPadX, 0)
  end
  -- the label at its own width (the box was sized by the client's measure of it): never cut
  call(c.fs, "ClearAllPoints")
  call(c.fs, "SetPoint", "LEFT", c.b, "LEFT", Z.chipPadX + lead, 0)
  call(c.b, "Show")
  return w
end

-- a chip's width for a label: placeChip's own sum (every width that places chips uses it)
local function chipWidth(o, c, label)
  local Z = HubTabItems.SIZE
  call(c.fs, "SetText", label)
  local lead = c.box and (Z.boxSq + 4) or 0
  return width(c.fs, HubTabItems.FONT.chip) + lead + 2 * Z.chipPadX + 2       -- placeChip's own sum
end
HubTabItems.chipWidth = chipWidth

---------------------------------------------------------------------------------------------------------------
-- A row
---------------------------------------------------------------------------------------------------------------

local function newRow(o)
  local C, Z, F = K().C, HubTabItems.SIZE, HubTabItems.FONT
  local b = CreateFrame("Button", nil, o.rowsBox)
  o.made = o.made + 1
  local w = { b = b }
  w.stripe = rect(b, C.hubZebra, "BACKGROUND", 0, K().HUB_ALPHA.hubZebra)
  call(w.stripe, "SetAllPoints", b)
  -- the hover: a BACKGROUND fill under the text (a HIGHLIGHT texture draws above text in the game)
  w.hoverFill = rect(b, C.hubPanel2, "BACKGROUND", 1)
  call(w.hoverFill, "SetAllPoints", b)
  call(w.hoverFill, "Hide")
  w.rule = rect(b, C.hubLine2, "BORDER")
  call(w.rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(w.rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(w.rule, "SetHeight", 1)
  w.pickEdge = K().edge(b, C.hubGold, "OVERLAY")
  K().edgeColour(w.pickEdge, C.hubGold, 0)
  w.icon = b:CreateTexture(nil, "ARTWORK")
  call(w.icon, "SetSize", Z.icon, Z.icon)
  call(w.icon, "SetPoint", "LEFT", b, "LEFT", Z.pad, 0)
  w.name = text(b, F.name, C.hubText)
  w.tag = text(b, F.cell, C.hubDim)            -- "(level 45)": tells a same-named row apart (review SI2)
  call(w.tag, "SetJustifyH", "RIGHT")
  w.kind = text(b, F.cell, C.hubDim)
  -- the source: a small box around SOLD / DROP / SKIN / PICK, who after it, "+N" after who
  w.srcBox = CreateFrame("Frame", nil, b)
  o.made = o.made + 1
  w.srcBg = rect(w.srcBox, C.hubShade, "BACKGROUND")
  call(w.srcBg, "SetAllPoints", w.srcBox)
  w.srcEdge = K().edge(w.srcBox, C.hubLine)
  w.srcFs = text(w.srcBox, F.src, C.hubDim)
  w.who = text(b, F.cell, C.hubText)
  -- (M1-097) who sells or drops it: a small box over the name, a level above the row (the row keeps its own clicks)
  local HS = NS.HubShelf
  if isTable(HS) and isFn(HS.personBox) then
    w.personBox = HS.personBox(b, function(fs) K().font(fs, F.cell[1], F.cell[2]) end)
    local pb = w.personBox.b
    -- (review M1) only a plain left click picks the person; the right button and a shift-click are the row's (one line)
    if isFn(pb.SetScript) then
      pb:SetScript("OnClick", function(_, button) if button == "RightButton" then guarded("the Items tab: a row's menu", HubTabItems.menuRow, o, w) elseif button == "LeftButton" and NS.HubShelf.linkHeld() then guarded("the Items tab: a row", HubTabItems.pressRow, o, w, "LeftButton") elseif button == nil or button == "LeftButton" then guarded("the Items tab: a person's name", HubTabItems.pressPerson, o, w) end end)
    end
  end
  w.tail = text(b, F.cell, C.hubFaint)
  w.num = text(b, F.cell, C.hubText)
  call(w.num, "SetJustifyH", "RIGHT")
  w.extra = text(b, F.cell, C.hubDim)
  call(w.extra, "SetJustifyH", "RIGHT")
  call(b, "EnableMouse", true)
  -- (M1-096) the right button too: a right-click opens the wiki menu (Open wiki page, Copy name); the left one is unchanged
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  if isFn(b.SetScript) then
    -- (M1-096) the right button: the wiki menu (menuRow); the left: as before (one line: noauto_test rule 10)
    b:SetScript("OnClick", function(_, button) if button == "RightButton" then guarded("the Items tab: a row's menu", HubTabItems.menuRow, o, w) else guarded("the Items tab: a row", HubTabItems.pressRow, o, w, button) end end)
    b:SetScript("OnEnter", function(me) guarded("the Items tab: a row's tooltip", HubTabItems.enterRow, o, w, me) end)
    b:SetScript("OnLeave", function() guarded("the Items tab: a row's tooltip", HubTabItems.leaveRow, o, w) end)
  end
  -- (M1-096) the corner spot on the icon (shown while the pointer is on the row) and the wiki key's subject
  local WM = NS.WikiMenu
  if isTable(WM) and isFn(WM.spot) then
    local function subject() return w.shown ~= false and HubTabItems.subjectOf(w) or nil end
    -- Use the gap before the name and the one pixel below the icon. Only 3 x 8 of the 9 px button covers the icon.
    w.spot = WM.spot(b, w.icon, subject, nil, Z.nameGap, (Z.row - Z.icon) / 2)
    WM.tag(b, subject)
  end
  return w
end

local function qualityRgb(q)
  local ok, r, g, b = pcall(K().qualityColour, tonumber(q) or 1)
  if ok and type(r) == "number" then return { r, g, b } end
  return { 1, 1, 1 }
end

-- the icon: the game's (Skin.item, the item page's own call) or a plain square in the quality's colour until it has it
local function paintIcon(o, w, row)
  local Sk = K()
  local okI, it = pcall(Sk.item, tonumber(row.id))
  o.view.iconAsks = (o.view.iconAsks or 0) + 1
  local icon = okI and isTable(it) and it.icon or nil
  if icon ~= nil then
    call(w.icon, "SetTexture", icon)
    call(w.icon, "SetTexCoord", 0.07, 0.93, 0.07, 0.93)
    call(w.icon, "SetVertexColor", 1, 1, 1, 1)
    w.iconHow = "game"
  else
    local c = qualityRgb(row.quality)
    call(w.icon, "SetTexCoord", 0, 1, 0, 1)
    call(w.icon, "SetColorTexture", c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 1)
    w.iconHow = "square"
  end
  -- a name the data lacks: the game's when it has it
  local name = row.name
  if not row.nameKnown and okI and isTable(it) and type(it.name) == "string" and it.name ~= "" then name = it.name end
  return name
end

-- one row drawn in widget w, at slot i (1 = the top)
local function paintRow(o, w, row, i)
  local Sk, C, Z, F, T = K(), K().C, HubTabItems.SIZE, HubTabItems.FONT, D()
  local L = o.cols
  w.row = row
  local b = w.b
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", o.rowsBox, "TOPLEFT", 0, -((i - 1) * Z.row))
  call(b, "SetSize", L.rowW, Z.row)
  call(b, "Show")
  call(w.stripe, (((o.first + i) % 2) == 0) and "Show" or "Hide")
  call(w.hoverFill, (o.hover == w) and "Show" or "Hide")
  local picked = false
  local HS = NS.HubShelf
  if isTable(HS) and isFn(HS.isPickedInBody) then
    local ok, p = pcall(HS.isPickedInBody, o.frame, row)
    picked = ok and p == true
  end
  Sk.edgeColour(w.pickEdge, C.hubGold, picked and 1 or 0)
  local name = paintIcon(o, w, row)
  local s = T.show(row)
  -- the name, in its quality's colour, cut by the game at its column's end; a same-named row's tag at the column's
  -- end, never cut: the name's box ends before it (the tag's width is the client's measure), so the game cuts the
  -- name, never the tag, and the two never meet whatever the face
  call(w.name, "ClearAllPoints")
  call(w.name, "SetPoint", "LEFT", b, "LEFT", L.nameX, 0)
  call(w.name, "SetText", name or "")
  if s.tag then
    call(w.tag, "SetText", "(" .. s.tag .. ")")
    local tw = width(w.tag, F.cell)
    call(w.name, "SetWidth", max(1, L.nameW - tw - 8))
    call(w.tag, "ClearAllPoints")
    call(w.tag, "SetPoint", "RIGHT", b, "LEFT", L.nameX + L.nameW, 0)
    call(w.tag, "Show")
  else
    call(w.name, "SetWidth", L.nameW)
    call(w.tag, "Hide")
  end
  local q = qualityRgb(row.quality)
  Sk.ink(w.name, q)
  -- the kind (wide shelf only)
  if L.kindW > 0 then
    call(w.kind, "ClearAllPoints")
    call(w.kind, "SetPoint", "LEFT", b, "LEFT", L.kindX, 0)
    call(w.kind, "SetWidth", L.kindW)
    call(w.kind, "SetText", s.kind or "")
    call(w.kind, "Show")
  else
    call(w.kind, "Hide")
  end
  -- the source box and who: placed by the box's measured width, who cut by the game, "+N" hung from who's own edge
  local rec = { id = row.id, name = name, tag = s.tag, kind = L.kindW > 0 and s.kind or nil, chip = s.chip, who = s.who, tail = s.tail,
    num = s.num, extra = L.extraW > 0 and s.extra or nil, y = (i - 1) * Z.row }
  if s.chip then
    call(w.srcFs, "SetText", s.chip)
    local cw = width(w.srcFs, F.src) + 2 * Z.srcPadX
    call(w.srcBox, "ClearAllPoints")
    call(w.srcBox, "SetPoint", "LEFT", b, "LEFT", L.srcX, 0)
    call(w.srcBox, "SetSize", cw, 12)
    call(w.srcFs, "ClearAllPoints")
    call(w.srcFs, "SetPoint", "CENTER", w.srcBox, "CENTER", 0, 0)
    local drop = s.chip ~= T.CHIP.sell
    Sk.ink(w.srcFs, drop and C.hubRed or C.hubDim)
    Sk.edgeColour(w.srcEdge, drop and C.hubRed or C.hubLine)
    call(w.srcBox, "Show")
    local whoX = L.srcX + cw + 5
    local room = L.srcX + L.srcW - whoX
    local tailW = 0
    if s.tail then
      call(w.tail, "SetText", s.tail)
      tailW = width(w.tail, F.cell) + 4
    end
    call(w.who, "ClearAllPoints")
    call(w.who, "SetPoint", "LEFT", b, "LEFT", whoX, 0)
    call(w.who, "SetText", s.who or "")
    -- at its own width when it fits (never cut by a rounding), else the room left and the game's "..."
    local ww = width(w.who, F.cell)
    local whoRoom = ww <= room - tailW and ww or max(1, room - tailW)
    call(w.who, "SetWidth", ww <= room - tailW and 0 or whoRoom)
    call(w.who, "Show")
    w.person = HubTabItems.personOf(o, row)
    if w.person then
      NS.HubShelf.showPerson(w.personBox, w.who, s.who or "", w.person.name, whoRoom)
      rec.person = w.person.id
    elseif NS.HubShelf and isFn(NS.HubShelf.hidePerson) then
      NS.HubShelf.hidePerson(w.personBox, w.who)
    end
    if s.tail and room - tailW > 20 then
      call(w.tail, "ClearAllPoints")
      call(w.tail, "SetPoint", "LEFT", w.who, "RIGHT", 4, 0)
      call(w.tail, "Show")
    else
      call(w.tail, "Hide")
      rec.tail = nil
    end
  else
    call(w.srcBox, "Hide")
    call(w.who, "Hide")
    call(w.tail, "Hide")
    w.person = nil
    if NS.HubShelf and isFn(NS.HubShelf.hidePerson) then NS.HubShelf.hidePerson(w.personBox, w.who) end
  end
  -- the number: a price in gold, a chance (gold from GOLD_AT), "not known" dim
  call(w.num, "ClearAllPoints")
  call(w.num, "SetPoint", "LEFT", b, "LEFT", L.numX, 0)
  call(w.num, "SetWidth", L.numW)
  call(w.num, "SetText", s.num or "")
  local tone = C.hubText
  if s.numTone == "gold" then tone = C.hubGold
  elseif s.numTone == "dim" then tone = C.hubDim
  elseif isTable(row.src) and (tonumber(row.src.chance) or 0) >= HubTabItems.GOLD_AT then tone = C.hubGold end
  Sk.ink(w.num, tone)
  if L.extraW > 0 then
    call(w.extra, "ClearAllPoints")
    call(w.extra, "SetPoint", "LEFT", b, "LEFT", L.extraX, 0)
    call(w.extra, "SetWidth", L.extraW)
    call(w.extra, "SetText", s.extra or "")
    call(w.extra, "Show")
  else
    call(w.extra, "Hide")
  end
  rec.icon = w.iconHow
  return rec
end

---------------------------------------------------------------------------------------------------------------
-- The body
---------------------------------------------------------------------------------------------------------------

function HubTabItems.build(parent, host)
  local C, Z, F = K().C, HubTabItems.SIZE, HubTabItems.FONT
  local f = CreateFrame("Frame", nil, parent)
  local o = { frame = f, host = host, made = 1, w = 900, h = 218, first = 0, rows = {}, chips = {}, offs = {},
    view = { rows = {}, chips = {}, offs = {}, paints = 0, iconAsks = 0 } }
  views[f] = o
  o.header = NS.WikiList.headingStrip(f, function()
    NS.HubShelf.dropEvery("an item heading")
    o.first = 0
    HubTabItems.drawTable(o)
    HubTabItems.refreshTip(o)
  end)
  o.ground = rect(f, C.hubWin, "BACKGROUND")
  call(o.ground, "SetAllPoints", f)
  -- the rows' box: clipped, the wheel
  o.rowsBox = CreateFrame("Frame", nil, f)
  o.made = o.made + 1
  if isFn(o.rowsBox.SetClipsChildren) then pcall(o.rowsBox.SetClipsChildren, o.rowsBox, true) end
  call(o.rowsBox, "EnableMouseWheel", true)
  if isFn(o.rowsBox.SetScript) then
    o.rowsBox:SetScript("OnMouseWheel", function(_, d)
      guarded("the Items tab: the wheel", HubTabItems.scroll, f, -(tonumber(d) or 0) * Z.wheel)
    end)
  end
  o.message = text(o.rowsBox, F.line, C.hubDim)
  call(o.message, "SetPoint", "TOPLEFT", o.rowsBox, "TOPLEFT", Z.pad + 4, 0)
  call(o.message, "SetPoint", "TOPRIGHT", o.rowsBox, "TOPRIGHT", -Z.pad, 0)
  call(o.message, "SetHeight", Z.row)
  call(o.message, "Hide")
  -- a thin place marker at the right of the rows (no control: the wheel scrolls)
  o.track = rect(f, C.hubShade, "BORDER")
  o.thumb = rect(f, C.hubLine, "ARTWORK")
  -- the bar's rule and the foot
  o.barRule = rect(f, C.hubLine2, "BORDER")
  o.footBg = rect(f, C.hubShade, "BORDER", nil, K().HUB_ALPHA.hubShade)
  o.footRule = rect(f, C.hubLine2, "BORDER")
  o.hint = text(f, F.foot, C.hubDim)
  o.leftOut = text(f, F.foot, C.hubFaint)
  call(o.leftOut, "SetText", D().LEFT_OUT)
  -- an item that arrives later repaints its row, if the body shows and the row is in view (no polling)
  local Sk = K()
  if isFn(Sk.onItem) then
    Sk.onItem(function(id)
      if not o.live then return end
      for i, w in ipairs(o.rows) do
        if w.shown and w.row and w.row.id == id then
          local ok, rec = pcall(paintRow, o, w, w.row, i)
          if ok then o.view.rows[i] = rec end
          o.view.arrived = (o.view.arrived or 0) + 1
        end
      end
    end)
  end
  call(f, "Show")
  return f
end

-- the columns at a width: wide (T.WIDE or more): icon, name, kind, source, number, pays; else icon, name, source, number
local function columns(w)
  local Z = HubTabItems.SIZE
  local wide = w >= D().WIDE
  local x0 = Z.pad + Z.icon + Z.nameGap
  local right = w - Z.pad - Z.track - 2
  local L = { wide = wide, rowW = w - Z.track - 2, nameX = x0 }
  if wide then
    local flex = max(120, right - x0 - Z.kind - Z.num - Z.extra - 4 * Z.gap)
    L.nameW = floor(flex * 1.15 / 2.35)
    L.kindX, L.kindW = x0 + L.nameW + Z.gap, Z.kind
    L.srcX = L.kindX + Z.kind + Z.gap
    L.srcW = flex - L.nameW
    L.numX, L.numW = L.srcX + L.srcW + Z.gap, Z.num
    L.extraX, L.extraW = L.numX + Z.num + Z.gap, Z.extra
  else
    local flex = max(100, right - x0 - Z.numNarrow - 2 * Z.gap)
    L.nameW = floor(flex * 1.1 / 2.1)
    L.kindX, L.kindW = 0, 0
    L.srcX = x0 + L.nameW + Z.gap
    L.srcW = flex - L.nameW
    L.numX, L.numW = L.srcX + L.srcW + Z.gap, Z.numNarrow
    L.extraX, L.extraW = 0, 0
  end
  return L
end
HubTabItems.columns = columns

-- The last two columns each carry two different units. Compare prices in copper, chances in percent and stacks by
-- count, keeping like units together. Missing numbers (including "not known") go last either way.
local function sourceGroup(row) return row.src and row.src.how == "sell" and 1 or 2 end
local function amount(row)
  if not row.src then return nil end
  if row.src.how ~= "sell" then return tonumber(row.src.chance) end
  local price = tonumber(row.buy)
  return price and price > 0 and price or nil
end
local function extra(row)
  if not row.src then return nil end
  if row.src.how == "sell" then
    local count = tonumber(row.buyCount)
    return amount(row) and count and count > 1 and count or nil
  end
  local price = tonumber(row.sell)
  return price and price > 0 and price or nil
end
local function headings(L)
  local out = { { key = "name", title = "ITEM", x = L.nameX - 5, w = L.nameW + 5 } }
  if L.wide then
    out[#out + 1] = { key = "kind", title = "KIND", x = L.kindX - 5, w = L.kindW + 5, sort = D().kindWord }
  end
  out[#out + 1] = { key = "who", title = "FROM", x = L.srcX - 5, w = L.srcW + 5,
    sort = function(row) return D().show(row).who end }
  out[#out + 1] = { key = "amount", title = "PRICE / %", x = L.numX, w = L.numW + 5, align = "RIGHT",
    sort = amount, sortGroup = sourceGroup }
  if L.wide then
    out[#out + 1] = { key = "extra", title = "SALE / QTY", x = L.extraX, w = L.extraW + 5, align = "RIGHT",
      sort = extra, sortGroup = sourceGroup }
  end
  return out
end

function HubTabItems.layout(frame, w, h)
  local o = views[frame]
  if not o then return end
  o.w, o.h = max(1, tonumber(w) or o.w), max(1, tonumber(h) or o.h)
  o.cols = columns(o.w)
  o.heads = headings(o.cols)
  o.laid = true
end

-- the chips: full labels, else the short ones, else on two lines. -> the bar's height
local function drawChips(o, m)
  local Z = HubTabItems.SIZE
  local list = m.ready and m.chips or {}
  local avail = o.w - 2 * Z.pad
  local function total(short)
    local sum = 0
    for i, cd in ipairs(list) do
      local c = o.chips[i]
      sum = sum + chipWidth(o, c, (short and cd.short or cd.label) .. " " .. tostring(cd.n)) + Z.chipGap
    end
    return sum
  end
  for i = 1, #list do if not o.chips[i] then o.chips[i] = newChip(o, false) end end
  -- (M1-088) the shelf's search box: at the chips line's right end when the chips still fit on one line beside it;
  -- else on the foot line's left, in the hint's place (the hint gives way: the box costs no row)
  o.findFoot = false
  if (o.findW or 0) > 0 then
    if total(true) <= avail - o.findW then avail = avail - o.findW
    elseif total(true) <= avail then o.findFoot = true
    else avail = avail - o.findW end
  end
  local short = total(false) > avail
  local x, y, line = Z.pad, 3, 1
  o.view.chips = {}
  for i, cd in ipairs(list) do
    local c = o.chips[i]
    c.key, c.on, c.label, c.tip = cd.key, cd.on, cd.label, nil
    local label = (short and cd.short or cd.label) .. " " .. tostring(cd.n)
    local cw = chipWidth(o, c, label)
    if x > Z.pad and x + cw > Z.pad + avail and line == 1 then x, y, line = Z.pad, y + Z.chipH + 3, 2 end
    cw = placeChip(o, c, x, y, label)
    HubTabItems.paintChip(c)
    o.view.chips[i] = { key = cd.key, text = label, on = cd.on, x = x, y = y, w = cw, line = line }
    x = x + cw + Z.chipGap
  end
  for i = #list + 1, #o.chips do call(o.chips[i].b, "Hide") end
  o.view.lines = #list > 0 and line or 0
  if #list == 0 then return 0 end
  return y + Z.chipH + 3
end

-- the foot: the hint at the left, "left out:" and the groups at the right. The groups' counts are never cut: their
-- boxes are sized by the client's measure (placeChip, the same sum here), and the hint gives way first: the full
-- hint, the short hint, the groups' short labels, then no hint (review SI4, 2026-12-14).

local function drawFoot(o, m)
  local Sk, Z, F, T = K(), HubTabItems.SIZE, HubTabItems.FONT, D()
  local fy = o.h - Z.foot
  call(o.footBg, "ClearAllPoints")
  call(o.footBg, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -fy)
  call(o.footBg, "SetSize", o.w, Z.foot)
  call(o.footRule, "ClearAllPoints")
  call(o.footRule, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -fy)
  call(o.footRule, "SetSize", o.w, 1)
  local list = m.ready and m.offs or {}
  for i = 1, #list do if not o.offs[i] then o.offs[i] = newChip(o, true) end end
  local function labelOf(od, short) return (short and od.short or od.label) .. " " .. tostring(od.n) end
  -- the groups' room: every box and the gaps between them, at full or short labels
  local function need(short)
    local s = 0
    for i, od in ipairs(list) do s = s + chipWidth(o, o.offs[i], labelOf(od, short)) + (i > 1 and Z.chipGap or 0) end
    return s
  end
  local labelW = #list > 0 and (width(o.leftOut, F.foot) + 6) or 0
  -- the hint only under rows (still reading, empty: the one sentence alone)
  local hasRows = m.ready and #(m.rows or {}) > 0
  local function hintW(h)
    if not h then return 0 end
    if o.findFoot then return 1e6 end                   -- (M1-088) the search box stands in the hint's place
    call(o.hint, "SetText", h)
    return width(o.hint, F.foot) + 12
  end
  local room = o.w - 2 * Z.pad - (o.findFoot and o.findW or 0)
  -- { short labels, hint }: the first that fits; the last is taken whatever
  local wide = o.w >= T.WIDE
  local tries
  if hasRows and wide then
    tries = { { false, T.HINT }, { false, T.HINT_SHORT }, { true, T.HINT_SHORT }, { true, nil } }
  elseif hasRows then
    tries = { { true, T.HINT_SHORT }, { true, nil } }
  elseif wide then
    tries = { { false, nil }, { true, nil } }
  else
    tries = { { true, nil } }
  end
  local short, hint, offsW
  for _, t in ipairs(tries) do
    local nw = need(t[1])
    short, hint, offsW = t[1], t[2], nw
    if hintW(t[2]) + labelW + nw <= room then break end
  end
  local x = max(Z.pad + labelW, o.w - Z.pad - offsW)
  o.view.offs = {}
  for i, od in ipairs(list) do
    local c = o.offs[i]
    c.key, c.on, c.label, c.tip, c.out = od.key, od.on, od.label, od.tip, true
    local label = labelOf(od, short)
    local cw = placeChip(o, c, x, fy + 1, label)
    call(c.b, "SetHeight", Z.foot - 2)
    HubTabItems.paintChip(c)
    o.view.offs[i] = { key = od.key, text = label, on = od.on, x = x, w = cw }
    x = x + cw + Z.chipGap
  end
  o.view.offsRight = #list > 0 and (x - Z.chipGap) or nil
  for i = #list + 1, #o.offs do call(o.offs[i].b, "Hide") end
  local hintRight
  call(o.leftOut, "ClearAllPoints")
  if #list > 0 then
    local first = o.offs[1].b
    call(o.leftOut, "SetPoint", "RIGHT", first, "LEFT", -6, 0)
    call(o.leftOut, "Show")
    hintRight = o.leftOut
  else
    call(o.leftOut, "Hide")
  end
  call(o.hint, "ClearAllPoints")
  call(o.hint, "SetPoint", "LEFT", o.frame, "TOPLEFT", Z.pad, -(fy + Z.foot / 2))
  if hintRight then call(o.hint, "SetPoint", "RIGHT", hintRight, "LEFT", -12, 0)
  else call(o.hint, "SetPoint", "RIGHT", o.frame, "TOPRIGHT", -Z.pad, -(fy + Z.foot / 2)) end
  call(o.hint, "SetText", hint or "")
  call(o.hint, hint and "Show" or "Hide")
  o.view.hint = hint
  o.view.offsShort = short
  Sk.ink(o.hint, Sk.C.hubDim)
end

-- The action hangs from the text's own edge. Keep both out of the scrolling rows and the Include controls.
local function drawNotice(o, found)
  local w, Z, Sk = o.notice, HubTabItems.SIZE, K()
  if not (found and found.summary) then
    if w then call(w.bg, "Hide") call(w.fs, "Hide") call(w.b, "Hide") end
    o.view.notice = nil
    return
  end
  if not w then
    w = { bg = rect(o.frame, Sk.C.hubPanel2, "BACKGROUND"), fs = text(o.frame, HubTabItems.FONT.cell, Sk.C.hubText) }
    w.b, w.action = Sk.link(o.frame, "small", Sk.C.hubGold, function(_, button)
      if button == nil or button == "LeftButton" then HubTabItems.pressMatches(o) end
    end)
    call(w.fs, "SetPoint", "LEFT", w.bg, "LEFT", Z.pad + 4, 0)
    call(w.action, "SetPoint", "LEFT", w.fs, "RIGHT", 22, 0)
    o.made, o.notice = o.made + 1, w
  end
  call(w.bg, "ClearAllPoints")
  call(w.bg, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -o.barH)
  call(w.bg, "SetSize", o.w, Z.row)
  call(w.fs, "SetText", found.summary)
  call(w.action, "SetText", found.action)
  call(w.bg, "Show") call(w.fs, "Show") call(w.b, "Show")
  o.view.notice = { text = found.summary, action = found.action, b = w.b }
end

local function drawRows(o, m)
  local Z = HubTabItems.SIZE
  local top, bottom = o.barH + (o.view.notice and Z.row or 0), o.h - Z.foot
  local rh = max(0, bottom - top)
  call(o.rowsBox, "ClearAllPoints")
  call(o.rowsBox, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -top)
  call(o.rowsBox, "SetSize", o.w, rh)
  call(o.rowsBox, "Show")
  call(o.barRule, "ClearAllPoints")
  if top > 0 then
    call(o.barRule, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -(top - 1))
    call(o.barRule, "SetSize", o.w, 1)
    call(o.barRule, "Show")
  else
    call(o.barRule, "Hide")
  end
  local fit = floor(rh / Z.row)
  local rows = m.ready and m.rows or {}
  local total = #rows
  o.first = max(0, min(o.first, total - fit))
  o.fit, o.total = fit, total
  -- the line instead of rows: still reading, empty, nothing of this kind
  local message = nil
  if not m.ready then
    message = m.wait or ""
    if tonumber(m.creatures) and m.creatures > 0 then
      message = message .. " (" .. tostring(m.done or 0) .. " of " .. tostring(m.creatures) .. " creatures read)"
    end
  elseif total == 0 then
    message = m.empty or D().WORDS.none
    if m.found then message = "" end                    -- the filter notice or the shelf's "nothing matches" line
  end
  if message then
    call(o.message, "SetText", message)
    call(o.message, "Show")
  else
    call(o.message, "Hide")
  end
  o.view.message = message
  o.view.rows = {}
  local n = message and 0 or min(fit, total - o.first)
  for i = 1, n do
    local w = o.rows[i]
    if not w then w = newRow(o) o.rows[i] = w end
    w.shown = true
    o.view.rows[i] = paintRow(o, w, rows[o.first + i], i)
  end
  for i = n + 1, #o.rows do
    local w = o.rows[i]
    w.shown, w.row = false, nil
    call(w.b, "Hide")
  end
  o.view.first, o.view.total, o.view.fit, o.view.frames = o.first, total, fit, o.made
  -- the place marker: only when there is more than fits
  if total > fit and fit > 0 and rh > 0 then
    local x = o.w - Z.track - 1
    call(o.track, "ClearAllPoints")
    call(o.track, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", x, -top)
    call(o.track, "SetSize", Z.track, fit * Z.row)
    call(o.track, "Show")
    local th = max(8, floor(fit * Z.row * fit / total))
    local ty = floor((fit * Z.row - th) * o.first / max(1, total - fit))
    call(o.thumb, "ClearAllPoints")
    call(o.thumb, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", x, -(top + ty))
    call(o.thumb, "SetSize", Z.track, th)
    call(o.thumb, "Show")
  else
    call(o.track, "Hide")
    call(o.thumb, "Hide")
  end
end

function HubTabItems.drawTable(o)
  local m = o.filtered
  local h = m.ready and HubTabItems.SIZE.head or 0
  o.header:Layout(o.heads, o.chipH, h)
  o.barH = o.chipH + h
  drawNotice(o, m.found)
  if m.ready and o.header.sortKey then
    m = setmetatable({ rows = o.header:ordered(m.rows) }, { __index = m })
  end
  o.m = m
  drawRows(o, m)
end

-- the model of the zone shown: the zone job's Items-tab part (the shelf's data starts and steps that job while this
-- tab shows; a running one is only read here)
local function modelOf(o, ctx)
  local T, HZ = D(), NS.HubZoneJob
  local zone = isTable(ctx) and ctx.zone or nil
  local map, hidden = T.zoneOf(zone)
  local job = nil
  if map and not hidden and isTable(HZ) and isFn(HZ.start) and not HZ.STUB then
    local ok, j = pcall(HZ.start, map)
    job = ok and isTable(j) and j or nil
  end
  if zone and not hidden and map == nil then job = { ready = true } end  -- a place with no map: no items
  local key = T.viewKey()
  local char = isTable(ctx.env) and ctx.env.key or nil
  -- A reveal lives on this body, never in a kept zone job, chip or Include setting. Even edits batched into
  -- one frame end it when the final text happens to be the same as before.
  if job ~= o.job or zone ~= o.zone or key ~= o.viewKey or char ~= o.char or ctx.find ~= o.find
      or ctx.findRevision ~= o.findRevision then
    o.first, o.reveal = 0, false
  end
  o.job, o.zone, o.viewKey, o.char, o.find, o.findRevision = job, zone, key, char, ctx.find, ctx.findRevision
  return T.model(job, { hidden = hidden, zone = zone, failed = ctx.jobFailed or (map and not job),
    find = ctx.find, reveal = o.reveal })
end

function HubTabItems.paint(frame, ctx)
  local o = views[frame]
  if not o then return end
  if not o.laid then HubTabItems.layout(frame, o.w, o.h) end
  o.live = true
  local m = modelOf(o, isTable(ctx) and ctx or {})
  o.filtered, o.reveal = m, m.found and m.found.revealed or false
  o.findW = isTable(ctx) and tonumber(ctx.findW) or 0
  o.chipH = drawChips(o, m)
  drawFoot(o, m)
  HubTabItems.drawTable(o)
  o.view.paints = o.view.paints + 1
  o.view.live = true
  HubTabItems.refreshTip(o)
end

-- (M1-236) the small face taken late: the chips (long or short labels, one line or two), the foot's groups and hint
-- and the headings were chosen and placed by the fall back's widths. Every body that shows draws ITSELF again from
-- the model it last drew (nothing read again): its host may never paint it again. Once for the file, over its bodies.
do
  local Sk = K()
  if isTable(Sk) and isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function()
      for _, o in pairs(views) do
        if o.live and isTable(o.filtered) then
          o.chipH = drawChips(o, o.filtered)
          drawFoot(o, o.filtered)
          HubTabItems.drawTable(o)
        end
      end
    end)
  end
end

function HubTabItems.hide(frame)
  local o = views[frame]
  if not o then return end
  o.live, o.view.live = false, false
  if o.reveal then o.reveal, o.first = false, 0 end
  if o.hover then call(o.hover.hoverFill, "Hide") end
  o.hover = nil
  hideGameTip(o)
end

function HubTabItems.findTest(row, needle) return D().findTest(row, needle) end
-- (M1-088) the shelf's search box sits on the chips' first line (y, h); the rows start under the bar
function HubTabItems.findSpot(frame)
  local o = views[frame]
  local Z = HubTabItems.SIZE
  if o and o.findFoot then return o.h - Z.foot, Z.foot, (o.barH or Z.bar) + 2, Z.pad end
  return 0, Z.bar, (o and o.barH or Z.bar) + 2
end

-- the tab's label: All's number once the zone job is done (nil while it runs: the shelf's own count stays)
-- (M1-088) while the tab's search is on: the matches of the chip's rows, of those rows (the last paint's)
function HubTabItems.count(ctx, frame)
  if isTable(ctx) and type(ctx.find) == "string" then
    local o = views[frame]
    local found = o and o.live and o.zone == ctx.zone and o.find == ctx.find and o.m and o.m.found
    if not found then return nil, nil, true end
    return found.n, found.of, found.hidden > 0
  end
  local T, HZ = D(), NS.HubZoneJob
  local map, hidden = T.zoneOf(isTable(ctx) and ctx.zone or nil)
  if hidden or not map or not (isTable(HZ) and isFn(HZ.peek)) then return nil end
  local job = HZ.peek(map)
  if not job or job.tabFailed then return nil end
  return T.count(job)
end

function HubTabItems.busy(ctx)
  if isTable(ctx) and ctx.jobFailed then return false end
  local T, HZ = D(), NS.HubZoneJob
  local map, hidden = T.zoneOf(isTable(ctx) and ctx.zone or nil)
  if hidden or not map or not (isTable(HZ) and isFn(HZ.peek)) then return false end
  local job = HZ.peek(map)
  return job ~= nil and not job.ready and not job.cancelled
end

---------------------------------------------------------------------------------------------------------------
-- Presses, the wheel, the tooltip
---------------------------------------------------------------------------------------------------------------

local function repaintAll(o)
  local h = o.host
  if isTable(h) and isFn(h.dirty) then
    local ok, err = pcall(h.dirty, "shelf")
    if not ok then caught("the Items tab's repaint", err) end
    if o.frame and o.view.paintsAt ~= o.view.paints then return end
  end
  -- no host (or one that did not paint us): keep the local search too
  HubTabItems.paint(o.frame, { zone = o.zone, env = { key = o.char }, find = o.find,
    findW = o.findW, findRevision = o.findRevision })
end

function HubTabItems.pressMatches(o)
  if not (o.live and o.view.notice) then return end
  o.first, o.reveal = 0, not o.reveal
  local HS = NS.HubShelf
  if not (isTable(HS) and isFn(HS.bodyChanged) and HS.bodyChanged(o.frame, true)) then
    o.view.paintsAt = o.view.paints
    repaintAll(o)
  end
end

function HubTabItems.pressChip(o, c)
  local T = D()
  local changed
  o.view.paintsAt = o.view.paints
  if c.out then changed = T.toggle(c.key) else changed = T.setChip(c.key) end
  o.view.lastPress = (c.out and "group " or "chip ") .. tostring(c.key)
  if changed then o.first = 0 repaintAll(o) end
  return changed
end

-- (M1-097) the person a row names (its source: who sells it, or the creature it drops from), as a press picks it; nil
-- for a world drop, an object's source, or a person with no known place (the name stays plain)
function HubTabItems.personOf(o, row)
  local HS = NS.HubShelf
  local src = isTable(row) and row.src or nil
  if not (isTable(src) and tonumber(src.npc) and row.out ~= "world" and isTable(HS) and isFn(HS.person)) then return nil end
  return HS.person(src.npc, src.name, o.zone)
end

-- (M1-097) a press on that name: the person on the map (HubShelf's one path); the row keeps its click, shift-click
-- and right-click
function HubTabItems.pressPerson(o, w)
  if not (isTable(w) and w.person) then return false end
  return NS.HubShelf.pickFromBody(o.frame, w.person, "person")
end

function HubTabItems.pressRow(o, w, button)
  if button ~= nil and button ~= "LeftButton" then return false end
  local row = w.row
  if not isTable(row) then return false end
  -- shift-click with the chat box open: the link in the box (Game.chatLink: true only on the game's own true)
  local G = NS.Game
  if button == "LeftButton" and isTable(G) and isFn(G.chatLink) then
    local okC, did, why = pcall(G.chatLink, row.id)
    HubTabItems.chat = okC and (did == true and "inserted" or tostring(why)) or ("raised: " .. tostring(did))
    if okC and did == true then o.view.lastPress = "link " .. tostring(row.id) return true end
  end
  o.view.lastPress = "page " .. tostring(row.id)
  local HS = NS.HubShelf
  if isTable(HS) and isFn(HS.pickFromBody) then
    local ok, did = pcall(HS.pickFromBody, o.frame, row, "row")
    if ok and did then return true end
  end
  -- not inside the shelf (a scene, a test box): the item's page through the hub
  local Hub = NS.Hub
  if isTable(Hub) and isFn(Hub.go) and isTable(row.link) then
    local ok, did = pcall(Hub.go, row.link.kind, row.link.id)
    return ok and did == true
  end
  return false
end

-- (M1-096) the row's item as a subject of the wiki menu; a right-click on the row opens the menu (its page, its name to
-- copy) at the mouse: nothing else happens (no page, no link, no pick)
function HubTabItems.subjectOf(w)
  local WM = NS.WikiMenu
  if not (isTable(WM) and isFn(WM.subjectOfRow) and isTable(w) and isTable(w.row)) then return nil end
  return WM.subjectOfRow("item", w.row)
end
function HubTabItems.menuRow(o, w)
  local WM = NS.WikiMenu
  local s = HubTabItems.subjectOf(w)
  if not (s and isTable(WM) and isFn(WM.open)) then return false end
  o.view.lastPress = "menu " .. tostring(s.id)
  return WM.open(s, w.b) == true
end

-- every source here under the game's own tooltip (QuestSheet.itemTip: rows[1] is the name, the game has it); no game
-- tooltip: Skin's own lines, the name first
function HubTabItems.tipLines(row)
  local C = K().C
  local lines = { { text = tostring(row.name or "") } }
  for _, l in ipairs(D().tip(row)) do
    lines[#lines + 1] = { text = l.text, colour = l.dim and C.hubDim or C.hubText }
  end
  return lines
end

function HubTabItems.enterRow(o, w, owner)
  if o.hover and o.hover ~= w then call(o.hover.hoverFill, "Hide") end
  o.hover, o.hoverRow, o.hoverOwner = w, w.row, owner or w.b
  if not w.row then hideGameTip(o) return end
  call(w.hoverFill, "Show")
  local lines = HubTabItems.tipLines(w.row)
  local QS = NS.QuestSheet
  if isTable(QS) and isFn(QS.itemTip) then
    local ok, drew = pcall(QS.itemTip, owner or w.b, tonumber(w.row.id), lines)
    if ok and drew then o.gameTip = w.row.id o.view.tip = "game" return end
  end
  pcall(K().tipShow, owner or w.b, lines)
  o.view.tip = "ours"
end

function HubTabItems.leaveRow(o, w)
  if w then call(w.hoverFill, "Hide") end
  o.hover, o.hoverRow, o.hoverOwner = nil, nil, nil
  o.view.tip = nil
  hideGameTip(o)
end

-- after the wheel or a repaint under a still pointer: the row under it may hold another item now
function HubTabItems.refreshTip(o)
  local w = o.hover
  if not w then return end
  if w.row == o.hoverRow then return end
  local ok, over = call(w.b, "IsMouseOver")
  if (ok and over == false) or not w.shown or not w.row then return HubTabItems.leaveRow(o, w) end
  HubTabItems.enterRow(o, w, o.hoverOwner)
end

function HubTabItems.scroll(frame, rows)
  local o = views[frame]
  if not (o and o.m) then return end
  local before = o.first
  o.first = max(0, min(o.first + (tonumber(rows) or 0), (o.total or 0) - (o.fit or 0)))
  if o.first == before then return end
  drawRows(o, o.m)
  HubTabItems.refreshTip(o)
end

function HubTabItems.view(frame)
  local o = views[frame]
  return o and o.view or nil
end
-- tests: the widgets behind a frame
function HubTabItems.record(frame) return views[frame] end

---------------------------------------------------------------------------------------------------------------
-- The body, registered (a plain table: nothing is made until the shelf calls build)
---------------------------------------------------------------------------------------------------------------

NS.HubShelfBodies = NS.HubShelfBodies or {}
NS.HubShelfBodies.item = {
  build = function(parent, host) return HubTabItems.build(parent, host) end,
  layout = function(frame, w, h) return HubTabItems.layout(frame, w, h) end,
  paint = function(frame, ctx) return HubTabItems.paint(frame, ctx) end,
  hide = function(frame) return HubTabItems.hide(frame) end,
  count = HubTabItems.count,
  busy = function(ctx) return HubTabItems.busy(ctx) end,
  findSpot = function(frame) return HubTabItems.findSpot(frame) end,
}

return HubTabItems
