-- Kobold's Candle: the Professions tab of the shelf under the map, design A (the owner picked it 2026-12-14: "Im cool
-- with A for all for now"): a row of the twelve profession icons, the number of things here above each, its name
-- under it; the player's own ringed with their skill; one with nothing here dimmed; the picked one lit. Under the row
-- the picked profession in two columns: "TRAINERS HERE n" and "RECIPES SOLD OR DROPPED HERE n" (or, for a gathering
-- profession, "TO GATHER HERE n"). DRAWING: the game only through type() checks and pcall, as the kit (Skin.lua) does.
-- The logic is HubTabProfsData.lua (no game call); the note is notes/hub-tab-profs.md. NOT SEEN IN GAME.
--
-- It is a BODY of the shelf (notes/hub-shelf.md "Bodies"): NS.HubShelfBodies.prof = { build, layout, paint, hide,
-- count, busy }. Nothing is made at load; the shelf builds it the first time the Professions tab shows (the hub on).
-- One slice of the zone's work a paint; the shelf paints a busy body once a frame (no ticker of ours).
--
-- Presses (no function is named `click`: noauto_test rule 6):
--   an icon            HubTabProfsData.pick(id): that profession shown; the shelf repainted (host.dirty("shelf"))
--   a trainer row      picked as a Monsters row is (an open quest closed, NS.Hub.select(row)): his dot on our map
--                      (HubPicks), his page small at the side (HubSidePage)
--   a recipe row       hover: the game's own item tooltip (QuestSheet.itemTip) with every seller and dropper under
--                      it; a click: its page (NS.HubShelf.pickFromBody: the row's link, the item); shift-click with
--                      the chat box open: its link put in the chat box (HubTabProfs.chatLink, a probe: refused = a
--                      click)
--   a gather row       its row or its "on map": NS.Hub.select(row): that herb's (ore's) places as dots on our map,
--                      the same layer the Gathering tab's rows use (HubPicks)
--   the wheel          each column scrolls by whole rows on its own
--
--   HubTabProfs.objOf(frame) / view(frame)     the drawn state (tests): cells, cols, message, slices, paints
--   HubTabProfs.pressCell(frame, i), pressRow(frame, col, i [, part]), wheel(frame, col, delta), enterRow(frame, col, i)
--   HubTabProfs.chatLink(itemId) -> ok, why     the shift-click's probe; HubTabProfs.known(spell, env) -> true | nil
--   HubTabProfs.probes                          what the game answered: { link, known, shift }

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local P = NS.HubTabProfs or {}
NS.HubTabProfs = P

local type, pairs, ipairs, pcall, tostring, tonumber, rawget, setmetatable = type, pairs, ipairs, pcall, tostring,
  tonumber, rawget, setmetatable
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function D() return NS.HubTabProfsData end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function guard(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught("the Professions tab (" .. where .. ")", err) end
  return ok
end

-- The faces: the kit's roles (no role is added). The shelf's own sizes: names in body (Friz 13), cells in pgBody
-- (Arial Narrow 13), small words in pgNote (11), heads in pgLabel (10).
P.FONT = { count = { "pgNote", 11 }, label = { "pgNote", 11 }, head = { "pgLabel", 10 }, name = { "body", 13 },
  cell = { "pgBody", 13 }, small = { "pgNote", 11 }, line = { "pgBody", 13 } }
-- tones (HubTabProfsData) to the hub's colour tokens
P.TONE = { ok = "hubGreen", no = "hubRed", dim = "hubDim", faint = "hubFaint", plain = "hubDim" }
-- what a text box gets past its measured width (the measure is the client's; the slack keeps a rounding from cutting it)
P.SLACK = 6
-- a name next to a small word is given its measured width and a little more: a face drawn up to a fifth wider than
-- measured (the picture tool's Friz; the owner's wider face) still shows whole; the game cuts what is past the box
function P.nameRoom(w) return floor((tonumber(w) or 0) * 1.2 + P.SLACK) end
P.MIN_SUB = 30         -- a small word after a name (a rank title, "65 spots") only with this much room
P.WORDS = { onMap = "on map", reading = "reading...", cellTip = "Click: show it here." }

P.made = 0
P.log = { builds = 0, layouts = 0, paints = 0, hides = 0, slices = 0, rowsDrawn = 0, presses = 0, last = nil }
P.probes = { link = "not asked", known = "not asked", shift = "not asked" }

local objs = setmetatable({}, { __mode = "k" })
function P.objOf(frame) return objs[frame] end

local function make(o, kind, parent)
  local f = CreateFrame(kind, nil, parent)
  P.made = P.made + 1
  o.made = o.made + 1
  return f
end
local function text(parent, spec, colour)
  local Sk = K()
  local fs = Sk.text(parent, spec[1], colour or Sk.C.hubText)
  Sk.font(fs, spec[1], spec[2])
  return fs
end
local function ink(fs, key, a)
  local Sk = K()
  Sk.ink(fs, Sk.C[key] or Sk.C.hubText, a)
end
local function width(fs)
  local Sk = K()
  if isFn(Sk.textWidth) then
    local ok, w = pcall(Sk.textWidth, fs)
    if ok and tonumber(w) then return tonumber(w) end
  end
  local ok, w = pcall(fs.GetStringWidth, fs)
  return (ok and tonumber(w)) or 0
end

---------------------------------------------------------------------------------------------------------------
-- The game's answers (probes): the chat box's link, a known recipe, shift
---------------------------------------------------------------------------------------------------------------

function P.shiftDown()
  local f = rawget(_G, "IsShiftKeyDown")
  if not isFn(f) then P.probes.shift = "no IsShiftKeyDown" return false end
  local ok, v = pcall(f)
  P.probes.shift = ok and "IsShiftKeyDown" or "IsShiftKeyDown raised"
  return ok and v == true
end

-- Shift-click with the chat box open: the item's link put in the box the player already has open. -> ok, why.
-- Through NS.Game.chatLink, the ONE place (Game.lua; noauto_test allows it here, called only from P.pressRow): true
-- only on the game's own true. Refused, false or nil: false and why; the press is then a plain click (the item's page).
function P.chatLink(itemId)
  local G = NS.Game
  if not (isTable(G) and isFn(G.chatLink)) then P.probes.link = "no chat link helper" return false, P.probes.link end
  local okC, did, why = pcall(G.chatLink, itemId)
  if okC and did == true then P.probes.link = "the game took the link" return true end
  P.probes.link = okC and tostring(why) or ("the chat link helper raised: " .. tostring(did))
  return false, P.probes.link
end

-- Whether the character knows a recipe (its spell): the env's recipeKnown first (none has it today), else the game's
-- IsPlayerSpell / IsSpellKnown. Only a TRUE answer is believed ("you know it"); anything else is nil ("needs N"):
-- whether either call answers for a profession's recipe on Forever is not known (in-game checklist).
function P.known(spell, env)
  spell = tonumber(spell)
  if not spell then return nil end
  if isTable(env) and isFn(env.recipeKnown) then
    local ok, v = pcall(env.recipeKnown, spell)
    if ok and v == true then P.probes.known = "env.recipeKnown" return true end
    if ok and v == false then return nil end
  end
  for _, pair in ipairs({ { "IsPlayerSpell", rawget(_G, "IsPlayerSpell") }, { "IsSpellKnown", rawget(_G, "IsSpellKnown") } }) do
    local name, f = pair[1], pair[2]
    if isFn(f) then
      local ok, v = pcall(f, spell)
      if ok and v == true then P.probes.known = name .. " answered true (spell " .. spell .. ")" return true end
      if P.probes.known == "not asked" then P.probes.known = name .. ": no true answer yet" end
    end
  end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- Build: the twelve cells, two columns, the one line
---------------------------------------------------------------------------------------------------------------

local function hoverFill(o, b)
  local Sk = K()
  local t = Sk.rect(b, Sk.C.hubPanel2, "BACKGROUND", 1, 0.8)
  call(t, "SetAllPoints", b)
  call(t, "Hide")
  return t
end

local function buildCell(o, i)
  local Sk = K()
  local c = { i = i }
  local b = make(o, "Button", o.frame)
  c.b = b
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  c.lit = Sk.rect(b, Sk.C.hubPanel2, "BACKGROUND", 2)
  call(c.lit, "SetAllPoints", b)
  c.hover = hoverFill(o, b)
  c.under = Sk.rect(b, Sk.C.hubGold, "BORDER")
  call(c.under, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 2, 0)
  call(c.under, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 0)
  call(c.under, "SetHeight", 2)
  c.count = text(b, P.FONT.count, Sk.C.hubText)
  call(c.count, "SetJustifyH", "CENTER")
  c.ring = Sk.rect(b, Sk.C.hubGold, "BORDER", 1)
  c.ringIn = Sk.rect(b, Sk.C.hubShade, "BORDER", 2)
  c.icon = Sk.kind(b)
  o.made = o.made + 1
  P.made = P.made + 1
  c.label = text(b, P.FONT.label, Sk.C.hubDim)
  call(c.label, "SetJustifyH", "CENTER")
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button) if button == nil or button == "LeftButton" then guard("an icon", P.pressCell, o.frame, i) end end)
    b:SetScript("OnEnter", function() guard("an icon's tooltip", P.enterCell, o.frame, i) end)
    b:SetScript("OnLeave", function() call(c.hover, "Hide") pcall(Sk.tipHide) end)
  end
  return c
end

local function buildRow(o, col, i)
  local Sk = K()
  local r = { i = i, col = col }
  local b = make(o, "Button", col.frame)
  r.b = b
  call(b, "EnableMouse", true)
  -- (M1-096) the right button too: a right-click opens the wiki menu (Open wiki page, Copy name); the left one is unchanged
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  r.hover = hoverFill(o, b)
  r.pick = Sk.rect(b, Sk.C.hubPanel2, "BACKGROUND", 2)
  call(r.pick, "SetAllPoints", b)
  r.pickEdge = Sk.edge(b, Sk.C.hubGold, "BORDER", 1)
  r.rule = Sk.rect(b, Sk.C.hubLine2, "BORDER")
  call(r.rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
  call(r.rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
  call(r.rule, "SetHeight", 1)
  r.icon = b:CreateTexture(nil, "ARTWORK")
  r.name = text(b, P.FONT.name)
  r.sub = text(b, P.FONT.small, Sk.C.hubDim)
  r.need = text(b, P.FONT.cell)
  r.price = text(b, P.FONT.cell, Sk.C.hubGold)
  call(r.price, "SetJustifyH", "RIGHT")
  r.who = text(b, P.FONT.cell, Sk.C.hubDim)
  r.chip = Sk.chip(b, P.WORDS.onMap, function() guard("on map", P.pressRow, o.frame, col.key, i, "map") end)
  Sk.font(Sk.state[r.chip].fs, "small", 9)
  -- (M1-097) the person a row names (a recipe's seller or dropper, a trainer): a small box over the name, a level up
  local HS = NS.HubShelf
  if isTable(HS) and isFn(HS.personBox) then
    r.personBox = HS.personBox(b, function(fs) Sk.font(fs, P.FONT.cell[1], P.FONT.cell[2]) end)
    local pb = r.personBox.b
    -- (review M1) only a plain left click picks the person; the right button and a shift-click are the row's (one line)
    if isFn(pb.SetScript) then
      pb:SetScript("OnClick", function(_, button) if button == "RightButton" then guard("a row's menu", P.menuRow, o.frame, col.key, i) elseif button == "LeftButton" and NS.HubShelf.linkHeld() then guard("a row", P.pressRow, o.frame, col.key, i) elseif button == nil or button == "LeftButton" then guard("a person's name", P.pressPerson, o.frame, col.key, i) end end)
    end
  end
  o.made = o.made + 1
  P.made = P.made + 1
  if isFn(b.SetScript) then
    -- (M1-096) the right button: the wiki menu (P.menuRow); the left: as before (one line: noauto_test rule 10)
    b:SetScript("OnClick", function(_, button) if button == "RightButton" then guard("a row's menu", P.menuRow, o.frame, col.key, i) elseif button == "LeftButton" then guard("a row", P.pressRow, o.frame, col.key, i) end end)
    b:SetScript("OnEnter", function() r.over = true guard("a row's tooltip", P.enterRow, o.frame, col.key, i) end)
    local function leave()
      if r.over then pcall(Sk.tipHide) end
      r.over = nil
      call(r.hover, "Hide")
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
  end
  -- (M1-096) the wiki key's subject (a trainer, a recipe's item, a herb or ore), and on a recipe the corner spot
  local WM = NS.WikiMenu
  if isTable(WM) and isFn(WM.spot) then
    local function subject() return WM.subjectOfRow("prof", r.data) end
    WM.tag(b, subject)
    r.spot = WM.spot(b, r.icon, function()
      local d = r.data
      return isTable(d) and d.kind == "recipe" and subject() or nil
    end)
  end
  return r
end

local function buildCol(o, key)
  local Sk = K()
  local col = { key = key, rows = {}, top = 0, list = {}, fit = 0 }
  col.frame = make(o, "Frame", o.frame)
  col.header = NS.WikiList.headingStrip(col.frame, function()
    NS.HubShelf.dropEvery("a profession heading")
    col.top = 0
    P.drawColumn(o, col, o.m)
  end)
  local okClip = isFn(col.frame.SetClipsChildren) and pcall(col.frame.SetClipsChildren, col.frame, true)
  col.clips = okClip == true
  col.headBg = Sk.rect(col.frame, Sk.C.hubShade, "BACKGROUND", nil, (Sk.HUB_ALPHA or {}).hubShade)
  col.headRule = Sk.rect(col.frame, Sk.C.hubLine2, "BORDER")
  col.head = text(col.frame, P.FONT.head, Sk.C.hubDim)
  col.note = text(col.frame, P.FONT.head, Sk.C.hubFaint)
  call(col.note, "SetJustifyH", "RIGHT")
  col.line = text(col.frame, P.FONT.line, Sk.C.hubDim)
  call(col.line, "SetWordWrap", true)
  call(col.line, "SetJustifyV", "TOP")
  call(col.frame, "EnableMouseWheel", true)
  if isFn(col.frame.SetScript) then
    col.frame:SetScript("OnMouseWheel", function(_, d) guard("the wheel", P.wheel, o.frame, key, -(tonumber(d) or 0)) end)
  end
  return col
end

local function build(parent, host)
  local Sk = K()
  local o = { host = host, made = 0, cells = {}, w = 900, h = 218, paints = 0, slices = 0, zone = nil, open = nil }
  local f = make(o, "Frame", parent)
  o.frame = f
  objs[f] = o
  call(f, "SetPoint", "TOPLEFT", parent, "TOPLEFT", 0, 0)
  call(f, "SetSize", o.w, o.h)
  o.band = Sk.rect(f, Sk.C.hubShade, "BACKGROUND", nil, 0.35)
  o.bandRule = Sk.rect(f, Sk.C.hubLine2, "BORDER")
  for i = 1, 12 do o.cells[i] = buildCell(o, i) end
  o.colL, o.colR = buildCol(o, "left"), buildCol(o, "right")
  o.split = Sk.rect(f, Sk.C.hubLine2, "BORDER")
  o.msg = text(f, P.FONT.line, Sk.C.hubDim)
  call(o.msg, "SetWordWrap", true)
  P.log.builds = P.log.builds + 1
  return f
end

---------------------------------------------------------------------------------------------------------------
-- Layout: the cells (whole box width / 12); the columns are placed by paint (their widths follow the model)
---------------------------------------------------------------------------------------------------------------

local function layout(frame, w, h)
  local o = objs[frame]
  if not o then return end
  local Z = D().SIZE
  o.w, o.h = floor(tonumber(w) or o.w), floor(tonumber(h) or o.h)
  call(o.frame, "SetSize", o.w, o.h)
  call(o.band, "ClearAllPoints")
  call(o.band, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, 0)
  call(o.band, "SetSize", o.w, Z.band)
  call(o.bandRule, "ClearAllPoints")
  call(o.bandRule, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 0, -Z.band)
  call(o.bandRule, "SetSize", o.w, 1)
  local x0 = 0
  for i, c in ipairs(o.cells) do
    local x1 = floor(o.w * i / 12 + 0.5)
    local cw = x1 - x0
    c.w = cw
    call(c.b, "ClearAllPoints")
    call(c.b, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", x0, 0)
    call(c.b, "SetSize", cw, Z.band)
    call(c.count, "ClearAllPoints")
    call(c.count, "SetPoint", "TOP", c.b, "TOP", 0, -2)
    call(c.count, "SetSize", cw - 2, Z.count)
    local ic = Z.icon
    call(c.icon.frame, "ClearAllPoints")
    call(c.icon.frame, "SetPoint", "TOP", c.b, "TOP", 0, -(Z.count + 3))
    c.icon:Set("skill:0", ic)
    call(c.ring, "ClearAllPoints")
    call(c.ring, "SetPoint", "CENTER", c.icon.frame, "CENTER", 0, 0)
    call(c.ring, "SetSize", ic + 4, ic + 4)
    call(c.ringIn, "ClearAllPoints")
    call(c.ringIn, "SetPoint", "CENTER", c.icon.frame, "CENTER", 0, 0)
    call(c.ringIn, "SetSize", ic + 2, ic + 2)
    call(c.label, "ClearAllPoints")
    call(c.label, "SetPoint", "TOP", c.icon.frame, "BOTTOM", 0, -2)
    call(c.label, "SetSize", cw - 2, Z.label)
    c.set = nil
    x0 = x1
  end
  o.fit = D().rowsFit(o.h)
  o.laid = nil
  P.log.layouts = P.log.layouts + 1
end

---------------------------------------------------------------------------------------------------------------
-- Paint
---------------------------------------------------------------------------------------------------------------

local DASH = "-"

local function cellLabel(c, d, cw)
  -- the whole name with the skill ("Alchemy 212"); when the client's measure says it does not fit, the short name
  -- with the skill, then the short name alone; what is still too long the game cuts (it is whole in the tooltip)
  local tries = {}
  if d.mine and d.rank then
    tries[#tries + 1] = d.name .. " " .. d.rank
    tries[#tries + 1] = d.short .. " " .. d.rank
  end
  tries[#tries + 1] = d.name
  tries[#tries + 1] = d.short
  for _, t in ipairs(tries) do
    call(c.label, "SetText", t)
    if width(c.label) <= cw - 4 then return t end
  end
  return tries[#tries]
end

local function paintCells(o, m)
  local Sk = K()
  for i, c in ipairs(o.cells) do
    local d = m.cells[i]
    c.data = d
    if not d then
      call(c.b, "Hide")
    else
      call(c.b, "Show")
      call(c.count, "SetText", d.n == nil and "" or (d.zero and DASH or tostring(d.n)))
      ink(c.count, d.zero and "hubFaint" or (d.on and "hubGold" or "hubText"))
      if c.set ~= d.icon then c.icon:Set(d.icon, D().SIZE.icon) c.set = d.icon end
      call(c.icon.tex, "SetDesaturated", d.zero == true)
      call(c.icon.frame, "SetAlpha", d.zero and 0.35 or 1)
      if d.mine then call(c.ring, "Show") call(c.ringIn, "Show") else call(c.ring, "Hide") call(c.ringIn, "Hide") end
      if d.on then call(c.lit, "Show") call(c.under, "Show") else call(c.lit, "Hide") call(c.under, "Hide") end
      c.text = cellLabel(c, d, c.w or 60)
      ink(c.label, (d.on or d.mine) and "hubGold" or (d.zero and "hubFaint" or "hubDim"))
    end
  end
end

local function toneInk(fs, tone) ink(fs, P.TONE[tone] or "hubDim") end

local function recipePrice(row)
  if not row.drop then return row.buy end
  local best = row.droppers and row.droppers[1]
  return best and tonumber(best.chance)
end

-- The profession banner keeps its count, note and search. Each list has its own heading strip and order.
-- Lay out the titles and the cells from the same slots so they stay together while the player scrolls.
local function headings(col, m)
  local w = col.w
  local name = { key = "name", title = "NAME", x = 0, w = w }
  if col.key == "left" then
    name.w = w - min(125, floor(w / 2))
    return { name, { key = "upTo", title = "TEACHES", x = name.w, w = w - name.w, align = "RIGHT" } }
  end
  local nodes, recipes = m.rightKind ~= "recipes", m.rightKind ~= "nodes"
  local whoW = recipes and w >= 560 and min(150, max(90, floor(w * 0.22))) + 10 or 0
  local priceW = recipes and w >= 380 and 102 or 0
  local mapW = nodes and priceW == 0 and 82 or 0
  local spotsW = nodes and 72 or 0
  local needW = min(100, floor(w / 4))
  name.x = D().SIZE.rowIcon + 6
  name.w = w - name.x - whoW - priceW - mapW - spotsW - needW
  local out = { name }
  local x = name.x + name.w
  if nodes then
    out[#out+1] = { key = "count", title = "SPOTS", x = x, w = spotsW }
    x = x + spotsW
  end
  out[#out+1] = { key = "level", title = "SKILL", x = x, w = needW }
  if priceW > 0 then
    out[#out+1] = { key = "price", title = "PRICE / %", x = x + needW, w = priceW, align = "RIGHT",
      sort = recipePrice, sortGroup = function(r) return r.drop and 2 or 1 end }
  end
  if whoW > 0 then out[#out+1] = { key = "who", title = "FROM", x = w - whoW, w = whoW } end
  return out
end

-- the rows of one column (whole rows from col.top), each drawn by its kind
local function paintRows(o, col, m)
  local Sk = K()
  local Z = D().SIZE
  local cw = col.w or 0
  local list = col.list
  local fit = o.fit
  col.top = D().scrollTo(col.top, #list, fit, 0)
  local rank = m.rank
  local slots = col.slots
  local shown = {}
  for k = 1, fit do
    local row = list[col.top + k]
    if not row then break end
    shown[k] = row
  end
  for k = 1, max(fit, #col.rows) do
    local r = col.rows[k]
    local row = shown[k]
    if k <= fit and not r then r = buildRow(o, col, k) col.rows[k] = r end
    if r then
      r.data = row
      if r.over and row then guard("a row's tooltip", P.enterRow, o.frame, col.key, k) end
      if not row then
        call(r.b, "Hide")
        r.person = nil
      else
        call(r.b, "Show")
        call(r.b, "ClearAllPoints")
        call(r.b, "SetPoint", "TOPLEFT", col.frame, "TOPLEFT", 0, -(Z.head + Z.titles + (k - 1) * Z.row))
        call(r.b, "SetSize", cw, Z.row)
        for _, t in ipairs({ r.icon, r.name, r.sub, r.need, r.price, r.who }) do call(t, "ClearAllPoints") call(t, "Hide") end
        r.person = nil
        if NS.HubShelf and isFn(NS.HubShelf.hidePerson) then NS.HubShelf.hidePerson(r.personBox, r.who) NS.HubShelf.hidePerson(r.personBox, r.name) end
        call(r.chip, "Hide")
        local picked = (row.kind == "creature" or row.kind == "node") and NS.HubShelf and isFn(NS.HubShelf.isPickedInBody)
          and NS.HubShelf.isPickedInBody(o.frame, row) == true
        if picked then call(r.pick, "Show") else call(r.pick, "Hide") end
        for _, t in pairs(r.pickEdge) do if picked then call(t, "Show") else call(t, "Hide") end end
        P.log.rowsDrawn = P.log.rowsDrawn + 1
        if row.kind == "creature" then
          local words, tone = D().teaches(row, rank)
          call(r.need, "SetText", words)
          toneInk(r.need, tone)
          call(r.need, "SetPoint", "RIGHT", r.b, "RIGHT", -6, 0)
          call(r.need, "Show")
          call(r.name, "SetText", row.name or "")
          ink(r.name, "hubText")
          call(r.name, "SetPoint", "LEFT", r.b, "LEFT", 6, 0)
          local room = cw - 12 - width(r.need) - 8
          local nameW = max(20, min(P.nameRoom(width(r.name)), room))
          call(r.name, "SetWidth", nameW)
          call(r.name, "Show")
          r.person = P.personOf(o, row)
          if r.person then NS.HubShelf.showPerson(r.personBox, r.name, row.name or "", row.name, nameW) end
          -- the rank title, small, between the name and "teaches to": only with room for a readable piece of it
          if row.title and room - nameW - 10 >= P.MIN_SUB then
            call(r.sub, "SetText", row.title)
            call(r.sub, "SetPoint", "LEFT", r.name, "RIGHT", 4, 0)
            call(r.sub, "SetPoint", "RIGHT", r.need, "LEFT", -6, 0)
            call(r.sub, "Show")
          end
        else
          -- the icon: the recipe item's (the herb's or ore's item for a node)
          if row.icon ~= nil then
            local ok = pcall(r.icon.SetTexture, r.icon, row.icon)
            if ok then
              call(r.icon, "SetTexCoord", 0.08, 0.92, 0.08, 0.92)
              call(r.icon, "SetSize", Z.rowIcon, Z.rowIcon)
              call(r.icon, "SetPoint", "LEFT", r.b, "LEFT", 6, 0)
              call(r.icon, "Show")
            end
          end
          if row.kind == "node" then
            Sk.place(r.chip, "RIGHT", r.b, "RIGHT", -6, 0)
            call(r.chip, "Show")
          else
            if slots.who then
              call(r.who, "SetText", row.who or "")
              call(r.who, "SetPoint", "LEFT", r.b, "LEFT", slots.who.x + 5, 0)
              local whoW = slots.who.w - 10
              call(r.who, "SetWidth", whoW)
              call(r.who, "Show")
              r.person = P.personOf(o, row)
              if r.person then NS.HubShelf.showPerson(r.personBox, r.who, row.who or "", r.person.name, whoW) end
            end
            if slots.price then
              call(r.price, "SetText", row.price or "")
              ink(r.price, row.drop and "hubDim" or "hubGold")
              call(r.price, "SetPoint", "LEFT", r.b, "LEFT", slots.price.x + 5, 0)
              call(r.price, "SetWidth", slots.price.w - 10)
              call(r.price, "Show")
            end
          end
          local words, tone = D().need(row, rank, function(spell) return P.known(spell, o.env) end)
          call(r.need, "SetText", words)
          toneInk(r.need, tone)
          call(r.need, "SetPoint", "LEFT", r.b, "LEFT", slots.level.x + 5, 0)
          call(r.need, "SetWidth", slots.level.w - 10)
          call(r.need, "Show")
          call(r.name, "SetText", row.name or "")
          if row.kind == "recipe" then
            local q = tonumber(row.quality)
            local cr, cg, cb = 1, 1, 1
            if isFn(Sk.qualityColour) then
              local okQ, a, b2, c2 = pcall(Sk.qualityColour, q or 1)
              if okQ and a then cr, cg, cb = a, b2, c2 end
            end
            call(r.name, "SetTextColor", cr, cg, cb, 1)
          else
            ink(r.name, "hubText")
          end
          call(r.name, "SetPoint", "LEFT", r.b, "LEFT", slots.name.x + 5, 0)
          call(r.name, "SetWidth", max(1, slots.name.w - 10))
          call(r.name, "Show")
          if slots.count and row.kind == "node" and row.spots ~= "" then
            call(r.sub, "SetText", row.spots)
            call(r.sub, "SetPoint", "LEFT", r.b, "LEFT", slots.count.x + 5, 0)
            call(r.sub, "SetWidth", slots.count.w - 10)
            call(r.sub, "Show")
          end
        end
      end
    end
  end
  col.shown = shown
end

function P.drawColumn(o, col, m)
  local Z = D().SIZE
  local cols = headings(col, m)
  col.slots = {}
  for _, c in ipairs(cols) do col.slots[c.key] = c end
  col.header:Layout(cols, Z.head, m.loading and 0 or Z.titles)
  col.list = col.header:ordered(col.filtered)
  paintRows(o, col, m)
end

local function placeCol(o, col, x, w, m, title, n, note, clear)
  local Z = D().SIZE
  clear = clear or 0                                   -- (M1-088) the shelf's search box at the head's right end
  col.w = w
  if w <= 0 then call(col.frame, "Hide") return end
  call(col.frame, "Show")
  call(col.frame, "ClearAllPoints")
  call(col.frame, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", x, -(Z.band + 1))
  call(col.frame, "SetSize", w, o.h - Z.band - 1)
  call(col.headBg, "ClearAllPoints")
  call(col.headBg, "SetPoint", "TOPLEFT", col.frame, "TOPLEFT", 0, 0)
  call(col.headBg, "SetSize", w, Z.head)
  call(col.headRule, "ClearAllPoints")
  call(col.headRule, "SetPoint", "TOPLEFT", col.frame, "TOPLEFT", 0, -(Z.head - 1))
  call(col.headRule, "SetSize", w, 1)
  call(col.head, "ClearAllPoints")
  call(col.head, "SetPoint", "LEFT", col.frame, "TOPLEFT", 6, -floor(Z.head / 2))
  call(col.head, "SetText", title .. (n ~= nil and ("  " .. n) or ""))
  call(col.head, "SetWidth", max(20, min(width(col.head) + P.SLACK, w - 12 - clear)))
  call(col.note, "ClearAllPoints")
  if note and note ~= "" then
    call(col.note, "SetText", note)
    call(col.note, "SetPoint", "LEFT", col.head, "RIGHT", 12, 0)
    call(col.note, "SetPoint", "RIGHT", col.frame, "TOPRIGHT", -6 - clear, -floor(Z.head / 2))
    call(col.note, "Show")
  else
    call(col.note, "Hide")
  end
  call(col.line, "Hide")
end

local function colLine(col, words)
  local Z = D().SIZE
  call(col.line, "ClearAllPoints")
  call(col.line, "SetPoint", "TOPLEFT", col.frame, "TOPLEFT", 8, -(Z.head + 4))
  call(col.line, "SetPoint", "TOPRIGHT", col.frame, "TOPRIGHT", -8, -(Z.head + 4))
  call(col.line, "SetText", words)
  call(col.line, "Show")
end

local function paintCols(o, m)
  local Z, Dd = D().SIZE, D()
  local L, R = o.colL, o.colR
  call(o.msg, "Hide")
  if m.state ~= "ready" or not m.open or (m.empty and m.empty.all) then
    call(L.frame, "Hide") call(R.frame, "Hide") call(o.split, "Hide")
    L.list, R.list, L.w, R.w = {}, {}, 0, 0
    call(o.msg, "ClearAllPoints")
    call(o.msg, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", 10, -(Z.band + 10))
    call(o.msg, "SetPoint", "TOPRIGHT", o.frame, "TOPRIGHT", -10, -(Z.band + 10))
    call(o.msg, "SetText", (m.empty and m.empty.all) or m.line or Dd.WORDS.reading)
    call(o.msg, "Show")
    o.message = (m.empty and m.empty.all) or m.line or Dd.WORDS.reading
    return
  end
  o.message = nil
  local leftHas = m.head.leftN > 0
  local rightHas = m.head.rightN > 0
  local lw, rw = Dd.columns(o.w, leftHas, rightHas)
  L.list, R.list = m.trainers or {}, m.right or {}
  -- (M1-088) the shelf's search for this tab: both columns narrowed (a trainer by name and title, a recipe by name and
  -- who has it, a node by name); the tab's number is the matches of both columns' lines
  o.found = nil
  if o.find and not m.loading then
    local H = NS.HubShelfData
    local ln, lof, rn, rof
    L.list, ln, lof = H.narrow(L.list, o.find, P.findTest, "body:prof:left", m.open)
    R.list, rn, rof = H.narrow(R.list, o.find, P.findTest, "body:prof:right", m.open)
    o.found = { n = ln + rn, of = lof + rof }
  end
  P.lastFound = o.found
  if lw > 0 and rw > 0 then
    call(o.split, "ClearAllPoints")
    call(o.split, "SetPoint", "TOPLEFT", o.frame, "TOPLEFT", lw, -(Z.band + 1))
    call(o.split, "SetSize", 1, o.h - Z.band - 1)
    call(o.split, "Show")
  else
    call(o.split, "Hide")
  end
  -- the head's quiet right part: the sentence of the column that gave its width away, else the colours' key
  local gone = (lw == 0 and m.empty and m.empty.left) or (rw == 0 and m.empty and m.empty.right) or nil
  local key = nil
  if m.legend and m.legend.rank and not gone then key = "green: you can use it now, red: your skill (" .. m.legend.rank .. ") is too low" end
  -- the world drops left out ("3 world-drop recipes not listed"): first in the recipes' head, else the one shown
  local function join(a, b) if a and b then return a .. "  -  " .. b end return a or b end
  placeCol(o, L, 0, lw, m, Dd.WORDS.trainers, m.head.leftN, rw == 0 and join(m.world, gone) or nil, rw == 0 and o.findW or 0)
  local rightTitle = rw >= 480 and m.head.right or m.head.rightShort
  placeCol(o, R, lw > 0 and (lw + Z.gap) or 0, rw, m, rightTitle, m.head.rightN, join(m.world, lw == 0 and gone or key),
    o.findW)
  if m.loading then
    if lw > 0 then colLine(L, P.WORDS.reading) end
    if rw > 0 then colLine(R, P.WORDS.reading) end
    L.list, R.list = {}, {}
  end
  L.filtered, R.filtered = L.list, R.list
  if lw > 0 then P.drawColumn(o, L, m) else L.shown = {} end
  if rw > 0 then P.drawColumn(o, R, m) else R.shown = {} end
end

local function paint(frame, ctx)
  local o = objs[frame]
  if not o then return end
  local Dd = D()
  ctx = isTable(ctx) and ctx or {}
  o.env = ctx.env
  o.find = type(ctx.find) == "string" and ctx.find or nil   -- (M1-088) the shelf's search for this tab
  o.findW = tonumber(ctx.findW) or 0
  if not o.find then P.lastFound = nil end
  if ctx.host then o.host = ctx.host end
  if ctx.zone ~= o.zone then
    o.zone = ctx.zone
    o.colL.top, o.colR.top = 0, 0
  end
  if not o.fit then o.fit = Dd.rowsFit(o.h) end
  local g, why = nil, nil
  if o.zone then g, why = Dd.open(o.zone) end
  if g then
    Dd.model(g, o.env, { why = why })          -- the open profession first (its lists are the work left)
    if Dd.busy(g) then
      Dd.work(g)
      o.slices = o.slices + 1
      P.log.slices = P.log.slices + 1
    end
  end
  local m = Dd.model(g, o.env, { why = why })
  if m.open ~= o.open then o.open = m.open o.colL.top, o.colR.top = 0, 0 end
  o.m, o.g = m, g
  paintCells(o, m)
  paintCols(o, m)
  o.paints = o.paints + 1
  P.log.paints = P.log.paints + 1
end

local function hide(frame)
  local o = objs[frame]
  if not o then return end
  for _, c in ipairs(o.cells) do call(c.hover, "Hide") end
  for _, col in ipairs({ o.colL, o.colR }) do
    for _, r in ipairs(col.rows) do call(r.hover, "Hide") end
  end
  pcall(K().tipHide)
  P.log.hides = P.log.hides + 1
end

-- the tab's label, shown or not: the zone job's group of this file (the job only if the zone job keeps one: no job
-- is started from here), worked out whole once the job is done; nil while it runs (the shelf's count is nil then too)
local function count(ctx)
  -- (M1-088) while the tab's search is on: the matches of the open profession's lines, of those lines (the last paint's)
  if isTable(ctx) and type(ctx.find) == "string" and P.lastFound then return P.lastFound.n, P.lastFound.of end
  local Dd = D()
  local g = isTable(ctx) and Dd.open(ctx.zone, true) or nil
  return Dd.count(g)
end

local function busy(ctx)
  local Dd = D()
  local g = isTable(ctx) and Dd.peek(ctx.zone) or nil
  return g ~= nil and Dd.busy(g) == true
end

-- (M1-088) the search's test: a line's name, a trainer's title, a recipe's "who has it"
function P.findTest(row, needle)
  local H = NS.HubShelfData
  if not isTable(row) then return false end
  return H.holds(needle, row.name) or H.holds(needle, row.title) or H.holds(needle, row.who)
end
-- (M1-088) the shelf's search box: on the columns' head (under the band); the lines start under the head
local function findSpot()
  local Z = D().SIZE
  return Z.band + 1, Z.head, Z.band + 1 + Z.head + Z.titles
end
P.findSpot = findSpot

P.build, P.layout, P.paint, P.hide, P.count, P.busy = build, layout, paint, hide, count, busy

-- (M1-236) the small face taken late: a cell's label (the whole name, or its short form) and a column's head were
-- chosen and cut by the fall back's widths. Every body that was painted draws ITSELF again from the model it last
-- drew (no slice of work, nothing read): its host may never paint it again. Once for the file, over its bodies.
do
  local Sk = K()
  if isTable(Sk) and isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function()
      for _, o in pairs(objs) do
        if isTable(o.m) then
          paintCells(o, o.m)
          paintCols(o, o.m)
        end
      end
    end)
  end
end

---------------------------------------------------------------------------------------------------------------
-- Presses, hover, the wheel
---------------------------------------------------------------------------------------------------------------

local function repaint(o)
  local h = o.host
  if isTable(h) and isFn(h.dirty) then
    local ok = pcall(h.dirty, "shelf")
    if ok then return end
  end
  paint(o.frame, { zone = o.zone, env = o.env, host = o.host })
end

function P.pressCell(frame, i)
  local o = objs[frame]
  local c = o and o.cells[i]
  local d = c and c.data
  if not d then return false end
  D().pick(d.id)
  o.colL.top, o.colR.top = 0, 0
  P.log.presses = P.log.presses + 1
  P.log.last = "profession " .. tostring(d.id)
  repaint(o)
  return true
end

function P.enterCell(frame, i)
  local o = objs[frame]
  local c = o and o.cells[i]
  local d = c and c.data
  if not d then return end
  call(c.hover, "Show")
  local Sk = K()
  local lines = { d.name }
  if d.n ~= nil then lines[#lines + 1] = { text = D().countWords(d), colour = { 1, 1, 1 } } end
  if d.mine then lines[#lines + 1] = { text = "Your skill: " .. tostring(d.rank), colour = Sk.rewardColour("skill") } end
  lines[#lines + 1] = { text = P.WORDS.cellTip, colour = { 1, 0.82, 0 } }
  pcall(Sk.tipShow, c.b, lines)
end

local function colOf(o, key) return key == "left" and o.colL or o.colR end

-- a trainer is picked as a Monsters row is: an open quest closed first, then Hub.select (his dot, his page at the
-- side); a herb or ore: Hub.select (its places as dots); a recipe: the shelf's own press (its page) unless the
-- shift-click put its link in the chat box
function P.pressRow(frame, key, i, part)
  local o = objs[frame]
  local col = o and colOf(o, key)
  local r = col and col.rows[i]
  local row = r and r.data
  if not row then return false end
  P.log.presses = P.log.presses + 1
  local H = NS.Hub
  if row.kind == "recipe" then
    if part == nil then   -- only a recipe row, never a map chip
      local ok = P.chatLink(row.id)
      if ok then P.log.last = "link " .. tostring(row.id) return true end
    end
    P.log.last = "page item " .. tostring(row.id)
    local HS = NS.HubShelf
    if HS and isFn(HS.pickFromBody) and HS.pickFromBody(frame, row) then return true end
    if isTable(H) and isFn(H.go) and isTable(row.link) then return H.go(row.link.kind, row.link.id) end
    return false
  end
  if row.kind == "creature" then
    local st = isTable(o.host) and o.host.state or nil
    if isTable(st) and st.open == true and isFn(st.back) then st:back() end
  end
  P.log.last = "pick " .. tostring(row.kind) .. " " .. tostring(row.id)
  if isTable(H) and isFn(H.select) then H.select(row) end
  return true
end

-- (M1-097) the person a row names, as the press picks it: a trainer (its own place in this zone), else a recipe's first
-- seller (its first dropper when none sells it): the name the row shows. nil: no known place (the name stays plain)
function P.personOf(o, row)
  local HS = NS.HubShelf
  if not (isTable(row) and isTable(HS) and isFn(HS.person)) then return nil end
  if row.kind == "creature" then
    if isTable(row.at) and type(row.at.zone) == "string" and isTable(row.at.points) and #row.at.points > 0 then return row end
    return HS.person(row.id, row.name, o.zone)
  end
  if row.kind ~= "recipe" then return nil end
  local f = (isTable(row.sellers) and row.sellers[1]) or (isTable(row.droppers) and row.droppers[1]) or nil
  if not (isTable(f) and tonumber(f.npc)) then return nil end
  return HS.person(f.npc, f.name, o.zone)
end

-- (M1-097) a press on that name: the person on the map (HubShelf's one path: the map goes to their zone when it shows
-- another, then they are picked); the row's own click, shift-click and right-click stay the row's
function P.pressPerson(frame, key, i)
  local o = objs[frame]
  local col = o and colOf(o, key)
  local r = col and col.rows[i]
  if not (r and r.person) then return false end
  P.log.last = "person " .. tostring(r.person.id)
  return NS.HubShelf.pickFromBody(frame, r.person, "person")
end

-- (M1-096) a right-click on a row: the wiki menu at the mouse (a trainer, a recipe's item, a herb or ore: an object,
-- which has no page of ours, so its "Open wiki page" is greyed); nothing picked, nothing linked
function P.menuRow(frame, key, i)
  local o = objs[frame]
  local col = o and colOf(o, key)
  local r = col and col.rows[i]
  local row = r and r.data
  local WM = NS.WikiMenu
  if not (row and isTable(WM) and isFn(WM.openForRow)) then return false end
  P.log.last = "menu " .. tostring(row.kind) .. " " .. tostring(row.id)
  return WM.openForRow("prof", row, r.b) == true
end

function P.enterRow(frame, key, i)
  local o = objs[frame]
  local col = o and colOf(o, key)
  local r = col and col.rows[i]
  local row = r and r.data
  if not row then return end
  call(r.hover, "Show")
  local Sk = K()
  local lines = D().tip(row, o.m and o.m.rank)
  if row.kind == "recipe" then
    local QS = NS.QuestSheet
    if isTable(QS) and isFn(QS.itemTip) then
      local ok, drew = pcall(QS.itemTip, r.b, tonumber(row.id), lines)
      if ok and drew then P.log.tip = "item" return end
    end
  end
  pcall(Sk.tipShow, r.b, lines)
  P.log.tip = "ours"
end

function P.wheel(frame, key, delta)
  local o = objs[frame]
  local col = o and colOf(o, key)
  if not col or not o.m then return false end
  local before = col.top
  col.top = D().scrollTo(col.top, #col.list, o.fit, (tonumber(delta) or 0) * D().SIZE.wheel)
  if col.top ~= before then
    pcall(K().tipHide)
    paintRows(o, col, o.m)
  end
  return col.top ~= before
end

-- what is drawn (tests, scenes)
function P.view(frame)
  local o = objs[frame]
  if not o then return nil end
  local v = { cells = {}, message = o.message, open = o.m and o.m.open, state = o.m and o.m.state, fit = o.fit,
    paints = o.paints, slices = o.slices, made = o.made, cols = {} }
  for i, c in ipairs(o.cells) do
    local d = c.data or {}
    v.cells[i] = { id = d.id, n = d.n, label = c.text, count = c.count:GetText(), ring = d.mine == true, lit = d.on == true,
      zero = d.zero == true }
  end
  for _, col in ipairs({ o.colL, o.colR }) do
    local rows = {}
    for k, row in ipairs(col.shown or {}) do
      local r = col.rows[k]
      rows[k] = { name = row.name, kind = row.kind, need = r and r.need:GetText(), price = r and r.price:IsShown() and r.price:GetText() or nil,
        who = r and r.who:IsShown() and r.who:GetText() or nil }
    end
    v.cols[col.key] = { w = col.w, top = col.top, n = #(col.list or {}), rows = rows, head = col.head:GetText(),
      note = col.note:IsShown() and col.note:GetText() or nil, frame = col.frame }
  end
  return v
end

-- the shelf builds us in its body box; our build's frame is the one its pickFromBody knows (o.frame)
NS.HubShelfBodies = NS.HubShelfBodies or {}
NS.HubShelfBodies.prof = { build = build, layout = layout, paint = paint, hide = hide, count = count, busy = busy,
  findSpot = findSpot }
