-- Kobold's Candle: the Compendium's page drawing (ticket M1-035, notes/wiki.md). Draws ONE page model (Wiki.lua's,
-- plain data) into a frame in the prototype's parchment look (docs/work/kobolds-compendium/prototype/compendium.html,
-- tools/shots/creatures_1.png): the header (title, kind tag, sub line, a gilt double hairline), then a scrolling body
-- with the main column (lead, fact lines, sections with a diamond and a hairline, lists through WikiList's parchment
-- look, text blocks, "no data yet", the footnote) and the info box column at the right (a picture slot, grouped label
-- and value rows). It knows nothing about creatures or items: it draws the model it is handed.
--
--   WikiPage.create(parent) -> page        page.frame fills the parent (the caller anchors nothing)
--     page:Show(model)                     model: Wiki.normalise's shape (a raw one is normalised here)
--     page:Layout(w, h)                    the page's size; Show and Layout both repaint
--     page:Scroll(dy) / page:ScrollTo(y)   the body's scroll (the wheel does it too)
--     page.view                            what the last paint drew (tests read it): title, tag, sub, lead, facts
--                                          (texts), linkRows, sections { title, kind, height }, box { picture, groups,
--                                          rows }, notes, nodata (count), contentH, scroll, maxScroll, links (made)
--   WikiPage.nodata()                      "no data yet" in its ONE style (a coloured text); WikiPage.val(v) -> v or it
--   WikiPage.NODATA                        the words
--   WikiPage.icon(spec) -> { file } | { atlas } | nil   an icon: a path or file id, { item = id } (Skin.item),
--                                          { spell = id } (the client's spell texture), { key = "class:8" } (Skin.resolve),
--                                          { atlas = name } (Skin.atlasOk). Every lookup guarded; nil draws a blank square
--   WikiPage.qualityInk(q) -> { r, g, b }  an item quality's colour on the paper: Skin.qualityColour darkened (common:
--                                          the page's ink), for item titles and item links everywhere
--   WikiPage.glyph(name) / WikiPage.safe(text)   the glyphs › « » · (sep, shut, open, dot), or their plain forms
--                                          > << >> - when the client's font did not draw them (WikiPage.chooseGlyphs,
--                                          measured once by the window); safe() swaps them in any text drawn
--   WikiPage.columns(columns)              a list's columns with `withIcon` (fn(row) -> icon spec, or true: row.icon)
--                                          and `quality` (fn(row) -> q, or true: row.quality) made into WikiList's
-- Two seams the probe (ticket M1-032) decides, each in one place:
--   WikiPage.link(parent, text, kind, id [, role [, variant [, quality]]]) -> button, font string
--                                          today each link is its own clickable text (a button around a font string);
--                                          a click opens Wiki.open(kind, id, variant). WikiPage.LINKS = "rows".
--   WikiPage.linkText(text, kind, id [, variant [, quality]])  -> nil while LINKS is "rows"; when the probe shows that |H links in a line
--                                          of text can be clicked on Forever, LINKS = "inline" makes it answer the
--                                          coded text and the fact lines put links inline (WikiPage.onLink reads them)
--   WikiPage.mapSlot(frame, spec)          the info box's picture: today a placeholder panel with the zone's name and
--                                          the coordinates (spec = { zone, x, y, label }); the map ticket (M1-036) fills it
--
-- Added by the creature and item pages (M1-039, notes/wiki-pages.md):
--   infobox.model = { creature | display }  a figure band at the top of the info box (a PlayerModel of ours: SetCreature,
--                                          else SetDisplayInfo); after WikiPage.MODEL_WAIT s GetModelFileID says whether
--                                          the game drew one; none: the band goes and the box is laid out without it
--                                          (WikiPage.models[key] = "asked" | "shown" | "absent", kept for the session)
--   infobox.tooltip = { item }              the game's own tooltip of the item (C_TooltipInfo.GetItemByID) on a dark card;
--                                          "Retrieving item information" is shown as it is until the item arrives
--                                          (Compendium.itemArrived lays the page out again); WikiPage.itemLines(id)
--   a section's `loading` flag              the quiet line WikiPage.LOADING in place of its rows (WikiPage.loading());
--                                          page.view.loading counts them. An empty list draws its one line, no head
--   a list section's `tip(row)` / `itemOf(row)`  extra tooltip lines / the item whose game tooltip a row shows
--   WikiPage.pump(page, elapsed)            the page frame's OnUpdate: the current page's work (Wiki.wait) a few ms a
--                                          frame (WikiPage.PUMP), Wiki.refresh as it fills; a hidden window pauses it
--   WikiPage.spellName(id)                  the client's spell name (guarded), Wiki.spellName's painter
-- Added by the review of M1-039: a list section's `groups` (P:groupedList: the column head once, a sub-head over each
-- group, the columns fixed) and `more` (P:moreLink: Wiki.pick); the figure hidden while any of it is outside the
-- body's view (P:clipModel, view.modelClipped) and cleared when another page is shown; the tooltip card gives up
-- after WP.TIP_TRIES reads still "Retrieving" (WP.TIP_GAVE_UP); WP.faint (Wiki.faint's painter)
--
-- Every game call is behind type() and pcall (Skin.call). It never acts: a click only opens another page.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WP = NS.WikiPage or {}
NS.WikiPage = WP

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

WP.SIZE = { pad = 16, boxW = 264, gap = 18, headH = 52, picH = 128, scrollW = 6, wheel = 48, top = 12,
  secGap = 18, secHead = 20, factGap = 4, boxPad = 9, boxRow = 4, labelW = 0.38, icon = 14, titleIcon = 32,
  tabH = 26, pickH = 20, mapH = 220, portraitH = 96, portrait = 64, listIcon = 22, modelH = 150 }
WP.NODATA = "no data yet"
WP.LINKS = "rows"              -- "inline" once the probe (M1-032) shows |H links work in a font string on Forever
WP.LIST_LIMIT = 15             -- a list section shows this many rows, then "show all N" (WikiList's embedded form)

---------------------------------------------------------------------------------------------------------------
-- Colours: Skin.C's pg* tokens only (Skin.WIKI_ALPHA for the see-through ones)
---------------------------------------------------------------------------------------------------------------

local function C() return K().C end
local function A(name) return (K().WIKI_ALPHA or {})[name] or 1 end
-- a colour over the paper, made flat (for text codes, which take no alpha)
local function over(c, a)
  local p = C().pgPaper
  return { c[1] * a + p[1] * (1 - a), c[2] * a + p[2] * (1 - a), c[3] * a + p[3] * (1 - a) }
end
local function code(c)
  return string.format("ff%02x%02x%02x", floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5))
end
local function paint(text, c) return "|c" .. code(c) .. tostring(text) .. "|r" end
WP.code = code

-- "no data yet": the ONE style (the prototype's faint italic; the game's three files have no italic, so faint ink)
function WP.nodata(text) return paint(text ~= nil and text or WP.NODATA, over(C().pgFaint, 0.75)) end   -- text: other words in the same style (additive, 2026-12-13)
function WP.isEmpty(v) return v == nil or v == "" end
-- a block still being gathered (WikiData's slices): one quiet line in the same faint ink, never "no data yet"
WP.LOADING = "gathering..."
function WP.loading() return paint(WP.LOADING, over(C().pgFaint, 0.6)) end
function WP.val(v)
  if WP.isEmpty(v) then return WP.nodata() end
  return WP.safe(tostring(v))
end

---------------------------------------------------------------------------------------------------------------
-- The glyphs the replaced font may lack (› « » ·): each measured once; a plain form when it is not drawn
---------------------------------------------------------------------------------------------------------------

WP.GLYPHS = { sep = "\226\128\186", shut = "\194\171", open = "\194\187", dot = "\194\183" }
WP.ASCII = { sep = ">", shut = "<<", open = ">>", dot = "-" }
WP.glyphs, WP.glyphWhy = {}, {}
function WP.glyph(name) return WP.glyphs[name] or WP.GLYPHS[name] or "" end

-- measure(name, text) -> the client's width of text in the role that name is drawn in (or nil). A glyph is kept when
-- its width is a number above 0 (the game draws nothing, width 0, for a letter its font lacks: assumed, not seen on
-- the owner's font); else (no answer, 0, a failing measure) the plain form. Once a session.
function WP.chooseGlyphs(measure)
  if WP.glyphsChosen then return WP.glyphs end
  if not isFn(measure) then return WP.glyphs end
  for name, g in pairs(WP.GLYPHS) do
    local okW, w = pcall(measure, name, g)
    w = okW and tonumber(w) or nil
    local drawn = w ~= nil and w > 0
    WP.glyphs[name] = drawn and g or WP.ASCII[name]
    WP.glyphWhy[name] = w == nil and "no measure" or (drawn and ("drawn, " .. w .. " px") or ("not drawn (" .. w .. " px)"))
  end
  WP.glyphsChosen = true
  return WP.glyphs
end

-- any text drawn: a glyph the font lacks becomes its plain form (texts from the data carry the middle dot too)
function WP.safe(t)
  if type(t) ~= "string" then return t end
  for name, g in pairs(WP.GLYPHS) do
    local now = WP.glyphs[name]
    if now and now ~= g and t:find(g, 1, true) then t = t:gsub(g, now) end
  end
  return t
end

---------------------------------------------------------------------------------------------------------------
-- Item quality and icons
---------------------------------------------------------------------------------------------------------------

-- the game's quality colour (Skin.qualityColour) made dark enough to read on the paper; quality 1 (common, white) is
-- the page's ink. nil for a quality that is not a number.
function WP.qualityInk(q)
  q = tonumber(q)
  if not q then return nil end
  if q == 1 then return C().pgText end
  local Sk = K()
  local r, g, b = 0.62, 0.62, 0.62
  if isFn(Sk.qualityColour) then
    local ok, r2, g2, b2 = pcall(Sk.qualityColour, q)
    if ok and type(r2) == "number" and type(g2) == "number" and type(b2) == "number" then r, g, b = r2, g2, b2 end
  end
  return { r * 0.55, g * 0.55, b * 0.55 }
end
function WP.linkInk(q) return WP.qualityInk(q) or C().pgLink end

local function spellIcon(id)
  local CS = rawget(_G, "C_Spell")
  if isTable(CS) and isFn(CS.GetSpellTexture) then
    local ok, v = pcall(CS.GetSpellTexture, id)
    if ok and v ~= nil then return v end
  end
  local f = rawget(_G, "GetSpellTexture")
  if isFn(f) then
    local ok, v = pcall(f, id)
    if ok and v ~= nil then return v end
  end
  local gi = rawget(_G, "GetSpellInfo")
  if isFn(gi) then
    local ok, _, _, v = pcall(gi, id)
    if ok and v ~= nil then return v end
  end
  return nil
end

-- an icon spec -> { file = path or id } | { atlas = name } | nil (guarded: a lookup that fails is nil)
function WP.icon(spec)
  local t = type(spec)
  if t == "string" then return spec ~= "" and { file = spec } or nil end
  if t == "number" then return spec > 0 and { file = spec } or nil end
  if t ~= "table" then return nil end
  local Sk = K()
  if tonumber(spec.item) then
    if not isFn(Sk.item) then return nil end
    local ok, it = pcall(Sk.item, tonumber(spec.item))
    if ok and isTable(it) and it.icon ~= nil then return { file = it.icon } end
    return nil
  end
  if tonumber(spec.spell) then
    local v = spellIcon(tonumber(spec.spell))
    return v ~= nil and { file = v } or nil
  end
  if type(spec.key) == "string" and isFn(Sk.resolve) then
    local ok, r = pcall(Sk.resolve, spec.key)
    if ok and isTable(r) then
      if r.atlas then return { atlas = r.atlas } end
      if r.file then return { file = r.file } end
    end
    return nil
  end
  if type(spec.atlas) == "string" then
    local ok, has = pcall(Sk.atlasOk, spec.atlas)
    return (ok and has) and { atlas = spec.atlas } or nil
  end
  if spec.file ~= nil then return WP.icon(spec.file) end
  return nil
end

-- paints an icon into a texture (its blank square is the caller's): -> the resolved record (nil: none, hidden)
function WP.paintIcon(tex, spec)
  local r = WP.icon(spec)
  local shown = false
  if r and r.atlas then
    shown = call(tex, "SetAtlas", r.atlas) and true or false
  elseif r and r.file then
    shown = call(tex, "SetTexture", r.file) and true or false
    call(tex, "SetTexCoord", 0.07, 0.93, 0.07, 0.93)
  end
  call(tex, shown and "Show" or "Hide")
  return shown and r or nil
end

-- A list's columns for WikiList: a column with `withIcon` gets a narrow icon column in front of it (a file only:
-- WikiList sets textures, never atlases; none: the square stays blank), one with `quality` its rows' quality colour.
local adapted = setmetatable({}, { __mode = "k" })
function WP.columns(cols)
  if not isTable(cols) then return {} end
  if adapted[cols] then return adapted[cols] end
  local out, any = {}, false
  for _, c in ipairs(cols) do
    if isTable(c) and (c.withIcon ~= nil or c.quality ~= nil) then
      any = true
      local get, qual = c.withIcon, c.quality
      if get ~= nil and get ~= false then
        out[#out + 1] = { key = tostring(c.key) .. ":icon", title = "", kind = "icon", width = WP.SIZE.listIcon,
          sortable = false, text = function() return "" end,
          icon = function(r)
            local spec
            if get == true then spec = isTable(r) and r.icon or nil
            elseif isFn(get) then local ok, v = pcall(get, r) spec = ok and v or nil end
            local res = WP.icon(spec)
            return res and res.file or nil
          end }
      end
      local cc = {}
      for k, v in pairs(c) do cc[k] = v end
      cc.withIcon, cc.quality = nil, nil
      if qual ~= nil and qual ~= false and not isFn(c.colour) then
        cc.colour = function(r)
          local q
          if qual == true then q = isTable(r) and r.quality or nil
          elseif isFn(qual) then local ok, v = pcall(qual, r) q = ok and v or nil end
          return WP.qualityInk(q)
        end
      end
      out[#out + 1] = cc
    else
      out[#out + 1] = c
    end
  end
  local res = any and out or cols
  adapted[cols] = res
  return res
end

---------------------------------------------------------------------------------------------------------------
-- The two seams
---------------------------------------------------------------------------------------------------------------

WP.linksMade = 0
-- tab (additive, notes/wiki-class.md): a link to a page's own tab; on the page shown Wiki.open only picks the tab
function WP.openLink(kind, id, variant, tab)
  local W = NS.Wiki
  if isTable(W) and isFn(W.open) then return W.open(kind, id, variant, tab) end
  return false
end

-- A link: its own clickable text. -> button, font string (the caller places the font string; the button hugs it).
-- A click opens the link's CURRENT target (a pooled link is retargeted): kind, id, variant and tab.
function WP.link(parent, text, kind, id, role, variant, quality, tab)
  local Sk = K()
  local st = { kind = kind, id = id, variant = variant, text = text, quality = quality, tab = tab }
  local b, fs = Sk.link(parent, role or "pgFact", WP.linkInk(quality), function() WP.openLink(st.kind, st.id, st.variant, st.tab) end)
  call(fs, "SetText", WP.safe(tostring(text or "")))
  WP.linksMade = WP.linksMade + 1
  WP.linkOf = WP.linkOf or setmetatable({}, { __mode = "k" })
  WP.linkOf[b] = st
  if isFn(b.HookScript) then
    pcall(b.HookScript, b, "OnEnter", function(me)
      local rows = { { text = tostring(st.text or "") }, { text = "Click: open its page.", colour = Sk.C.dim } }
      -- an item's link: the game's own tooltip of the item (M1-039), our line under it
      local QS = NS.QuestSheet
      if st.kind == "item" and tonumber(st.id) and isTable(QS) and isFn(QS.itemTip) then
        local ok, drew = pcall(QS.itemTip, me, tonumber(st.id), rows)
        if ok and drew then return end
      end
      pcall(Sk.tipShow, me, rows)
    end)
    pcall(b.HookScript, b, "OnLeave", function() pcall(Sk.tipHide) end)
  end
  return b, fs
end
-- a pooled link: the same button given another target (and its quality's colour)
function WP.retarget(b, fs, text, kind, id, variant, quality, tab)
  call(fs, "SetText", WP.safe(tostring(text or "")))
  K().ink(fs, WP.linkInk(quality))
  local st = WP.linkOf and WP.linkOf[b]
  if st then st.kind, st.id, st.variant, st.text, st.quality, st.tab = kind, id, variant, text, quality, tab end
end

-- The inline form: nil today. With LINKS = "inline": the text coded as a link of ours, for a font string whose frame
-- has hyperlinks enabled (WikiPage.onLink).
function WP.linkText(text, kind, id, variant, quality)
  if WP.LINKS ~= "inline" then return nil end
  return "|Hkcwiki:" .. tostring(kind) .. ":" .. tostring(id == nil and "" or id)
    .. (variant ~= nil and (":" .. tostring(variant)) or "") .. "|h"
    .. paint(WP.safe(tostring(text)), WP.linkInk(quality)) .. "|h"
end
-- "kcwiki:kind:id[:variant]" -> kind, id, variant (numbers where they read as one)
function WP.parseLink(link)
  local kind, id, variant = tostring(link or ""):match("^kcwiki:([^:]+):([^:]*):?(.*)$")
  if not kind then return nil end
  local function v(x) if x == nil or x == "" then return nil end return tonumber(x) or x end
  return kind, v(id), v(variant)
end
-- a frame of ours whose font strings carry inline links: a click opens the page (used only with LINKS = "inline")
function WP.onLink(frame)
  if not isTable(frame) then return end
  call(frame, "SetHyperlinksEnabled", true)
  if isFn(frame.SetScript) then
    frame:SetScript("OnHyperlinkClick", function(_, link)
      local kind, id, variant = WP.parseLink(link)
      if kind then WP.openLink(kind, id, variant) end
    end)
  end
end

-- The picture slot of the info box: a placeholder panel (the zone's name, the coordinates). frame: the slot, sized by
-- the caller. A second call repaints the same regions.
local slots = setmetatable({}, { __mode = "k" })
function WP.mapSlot(frame, spec)
  if not isTable(frame) then return nil end
  local Sk = K()
  local s = slots[frame]
  if not s then
    s = {}
    s.bg = Sk.rect(frame, C().pgPic, "BACKGROUND")
    call(s.bg, "SetAllPoints", frame)
    s.name = Sk.text(frame, "pgPic", C().wkText)
    call(s.name, "SetJustifyH", "CENTER")
    call(s.name, "SetPoint", "LEFT", frame, "LEFT", 8, 8)
    call(s.name, "SetPoint", "RIGHT", frame, "RIGHT", -8, 8)
    s.at = Sk.text(frame, "pgNote", C().wkDim)
    call(s.at, "SetJustifyH", "CENTER")
    call(s.at, "SetPoint", "TOP", s.name, "BOTTOM", 0, -4)
    slots[frame] = s
  end
  spec = isTable(spec) and spec or {}
  local zone = spec.zone or spec.label
  local name = zone and tostring(zone) or "Map"
  if spec.floor ~= nil then name = name .. ", floor " .. tostring(spec.floor) end
  call(s.name, "SetText", name)
  local at
  if tonumber(spec.x) and tonumber(spec.y) then at = string.format("%.1f, %.1f", spec.x, spec.y)
  else at = "the map comes later" end
  call(s.at, "SetText", at)
  s.spec = { zone = zone, at = at, floor = spec.floor, name = name }
  -- M1-036: a small map of the place over the placeholder (WikiMap.thumb: a CandleMap, one mark, the coordinates; a
  -- click is "Show on map"). The placeholder stays under it, and alone when the place has no map id.
  local WM = NS.WikiMap
  if isTable(WM) and isFn(WM.thumb) then
    local ok, r = pcall(WM.thumb, frame, spec)
    if ok and isTable(r) then s.spec.map, s.spec.thumb = r.map, true end
  end
  return s.spec
end

---------------------------------------------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------------------------------------------

local P = {}
P.__index = P
WP.proto = P

function WP.create(parent)
  local Sk, Z = K(), WP.SIZE
  local o = setmetatable({ pools = { fs = {}, rect = {}, link = {}, list = {}, frame = {}, icon = {}, slot = {}, more = {},
    tab = {}, htab = {}, pick = {} }, used = {}, w = 700, h = 500, scroll = 0, view = {}, headH = Z.headH }, P)
  local f = CreateFrame("Frame", nil, parent)
  o.frame = f
  call(f, "SetAllPoints", parent)
  o.bg = Sk.rect(f, C().pgPaper, "BACKGROUND", -8)
  call(o.bg, "SetAllPoints", f)
  -- the header: a soft band, a gilt double hairline under it
  local hd = CreateFrame("Frame", nil, f)
  o.head = hd
  call(hd, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(hd, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", 0, 0)
  call(hd, "SetHeight", Z.headH)
  call(Sk.rect(hd, C().pgShade, "BACKGROUND", nil, A("pgShade")), "SetAllPoints", hd)
  o.gild1 = Sk.rect(hd, C().pgGold, "BORDER", nil, A("pgGild"))
  call(o.gild1, "SetPoint", "BOTTOMLEFT", hd, "BOTTOMLEFT", 8, 3)
  call(o.gild1, "SetPoint", "BOTTOMRIGHT", hd, "BOTTOMRIGHT", -8, 3)
  call(o.gild1, "SetHeight", 1)
  o.gild2 = Sk.rect(hd, C().pgGold, "BORDER", nil, A("pgGild2"))
  call(o.gild2, "SetPoint", "BOTTOMLEFT", hd, "BOTTOMLEFT", 8, 0)
  call(o.gild2, "SetPoint", "BOTTOMRIGHT", hd, "BOTTOMRIGHT", -80, 0)
  call(o.gild2, "SetHeight", 1)
  -- the title's icon (an item's, a class's): a blank square when it cannot be found
  o.ticonBg = Sk.rect(hd, C().pgLine2, "ARTWORK", nil, A("pgLine2"))
  call(o.ticonBg, "SetPoint", "TOPLEFT", hd, "TOPLEFT", Z.pad, -9)
  call(o.ticonBg, "SetSize", Z.titleIcon, Z.titleIcon)
  o.ticon = hd:CreateTexture(nil, "OVERLAY")
  call(o.ticon, "SetPoint", "TOPLEFT", o.ticonBg, "TOPLEFT", 1, -1)
  call(o.ticon, "SetPoint", "BOTTOMRIGHT", o.ticonBg, "BOTTOMRIGHT", -1, 1)
  o.title = Sk.text(hd, "pgTitle", C().pgTitle)
  call(o.title, "SetPoint", "TOPLEFT", hd, "TOPLEFT", Z.pad, -8)
  o.tag = Sk.text(hd, "pgKind", C().pgGold)
  call(o.tag, "SetPoint", "BOTTOMLEFT", o.title, "BOTTOMRIGHT", 12, 2)
  o.sub = Sk.text(hd, "pgSub", C().pgDim)
  call(o.sub, "SetPoint", "TOPLEFT", o.title, "BOTTOMLEFT", 0, -3)     -- its width: the header's, set by Layout
  -- the body: a scroll frame of the content; the wheel scrolls it; a thin bar of ours shows where it is
  local okS, sf = pcall(CreateFrame, "ScrollFrame", nil, f)
  if not okS or not isTable(sf) then sf = CreateFrame("Frame", nil, f) end
  o.body = sf
  call(sf, "SetPoint", "TOPLEFT", hd, "BOTTOMLEFT", 0, 0)
  call(sf, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  call(sf, "SetClipsChildren", true)
  local content = CreateFrame("Frame", nil, sf)
  o.content = content
  call(content, "SetSize", 600, 400)
  if not call(sf, "SetScrollChild", content) then call(content, "SetPoint", "TOPLEFT", sf, "TOPLEFT", 0, 0) end
  call(sf, "EnableMouseWheel", true)
  if isFn(sf.SetScript) then
    sf:SetScript("OnMouseWheel", function(_, d)
      local ok, err = pcall(o.Scroll, o, -(tonumber(d) or 0) * Z.wheel)
      if not ok then caught("the Compendium page's wheel", err) end
    end)
  end
  o.track = Sk.rect(f, C().pgLine2, "ARTWORK", nil, A("pgLine2"))
  o.thumb = Sk.rect(f, C().pgDim, "OVERLAY", nil, 0.55)
  -- the pump of the page's data that fills in later (WP.pump): runs only while the page is shown
  if isFn(f.SetScript) then
    f:SetScript("OnUpdate", function(me, elapsed)
      -- the game runs no OnUpdate on a hidden frame; this guard holds even where a client or a stand-in does
      if type(me) == "table" and isFn(me.IsVisible) then
        local okV, vis = pcall(me.IsVisible, me)
        if okV and vis == false then return end
      end
      local ok, err = pcall(WP.pump, o, elapsed)
      if not ok then caught("the Compendium page's data", err) end
    end)
  end
  return o
end

-- ---- pools: every region of the last page is taken again in order, the rest hidden ------------------------------------

function P:take(kind, make)
  local pool = self.pools[kind]
  self.used[kind] = (self.used[kind] or 0) + 1
  local i = self.used[kind]
  local x = pool[i]
  if not x then
    x = make()
    pool[i] = x
  end
  return x, i
end

function P:fs(role, colour)
  local Sk = K()
  local fs = self:take("fs", function() return Sk.text(self.content, role, colour) end)
  Sk.font(fs, role)
  Sk.ink(fs, colour)
  call(fs, "ClearAllPoints")
  call(fs, "SetWidth", 0)
  call(fs, "SetWordWrap", false)
  call(fs, "SetJustifyH", "LEFT")
  call(fs, "SetJustifyV", "TOP")
  call(fs, "Show")
  return fs
end

function P:rect(c, a, layer)
  local Sk = K()
  local t = self:take("rect", function() return Sk.rect(self.content, c, layer or "BORDER") end)
  Sk.fill(t, c, a)
  call(t, "ClearAllPoints")
  call(t, "SetRotation", 0)
  call(t, "Show")
  return t
end

function P:frameOf()
  local fr = self:take("frame", function() return CreateFrame("Frame", nil, self.content) end)
  call(fr, "ClearAllPoints")
  call(fr, "Show")
  return fr
end

function P:linkOf(text, kind, id, role, variant, quality, tab)
  local x = self:take("link", function()
    local b, fs = WP.link(self.content, text, kind, id, role, variant, quality, tab)
    return { b = b, fs = fs }
  end)
  K().font(x.fs, role or "pgFact")
  WP.retarget(x.b, x.fs, text, kind, id, variant, quality, tab)
  call(x.fs, "ClearAllPoints")
  call(x.fs, "SetWidth", 0)            -- a pooled link may carry the width of its last place
  call(x.b, "Show")
  call(x.fs, "Show")
  return x.b, x.fs
end

-- an icon of the page: a blank square (always) with the icon over it (when found). -> the square (the caller places it)
function P:iconOf(spec, size)
  local Sk = K()
  local x = self:take("icon", function()
    local bg = Sk.rect(self.content, C().pgLine2, "ARTWORK")
    local t = self.content:CreateTexture(nil, "OVERLAY")
    return { bg = bg, t = t }
  end)
  Sk.fill(x.bg, C().pgLine2, A("pgLine2"))
  call(x.bg, "ClearAllPoints")
  call(x.bg, "SetSize", size, size)
  call(x.bg, "Show")
  call(x.t, "ClearAllPoints")
  call(x.t, "SetPoint", "TOPLEFT", x.bg, "TOPLEFT", 1, -1)
  call(x.t, "SetPoint", "BOTTOMRIGHT", x.bg, "BOTTOMRIGHT", -1, 1)
  local r = WP.paintIcon(x.t, spec)
  self.view.icons[#self.view.icons + 1] = { found = r ~= nil, file = r and r.file, atlas = r and r.atlas, size = size }
  return x.bg, x.t
end

function P:hideRest()
  for kind, pool in pairs(self.pools) do
    local n = self.used[kind] or 0
    for i = n + 1, #pool do
      local x = pool[i]
      if kind == "link" then call(x.b, "Hide"); call(x.fs, "Hide")
      elseif kind == "list" then call(x.frame, "Hide")
      elseif kind == "icon" then call(x.bg, "Hide"); call(x.t, "Hide")
      elseif kind == "tab" or kind == "htab" or kind == "pick" or kind == "more" then call(x.b, "Hide"); call(x.fs, "Hide")
        if x.count then call(x.count, "Hide") end
      else call(x, "Hide") end
    end
  end
end

-- the height a font string takes at its width: the client's measure, else lines by the role's size (stacking only)
local function heightOf(fs, role, width)
  local Sk = K()
  local ok, h = call(fs, "GetStringHeight")
  if ok and type(h) == "number" and h > 0 then return h end
  local line = Sk.textHeight(fs, role)
  if not width or width <= 0 then return line end
  local wdt = Sk.textWidth(fs, role)
  return line * max(1, math.ceil(wdt / width))
end
WP.heightOf = heightOf

-- ---- the parts ------------------------------------------------------------------------------------------------------


-- a fact line's text: label in dim ink, the value, a gilt dot between; a linked fact is left out (its own row) unless
-- the inline form answers; a fact with an icon always gets its own row (the icon is a texture of ours, never a |T
-- code in the line). -> text, { facts on rows of their own }
local function factText(line)
  local parts, linked = {}, {}
  local dim, gild = C().pgDim, over(C().pgGold, A("pgGild"))
  for _, f in ipairs(line) do
    local l = f.link
    local inline = l and WP.linkText(f.value ~= nil and f.value or f.label, l.kind, l.id, l.variant, l.quality) or nil
    if f.icon ~= nil or (l and not inline and not WP.isEmpty(f.value)) then
      linked[#linked + 1] = f
    else
      parts[#parts + 1] = paint(WP.safe(f.label), dim) .. " " .. (inline or WP.val(f.value))
    end
  end
  local sep = paint("  " .. WP.glyph("dot") .. "  ", gild)
  return table.concat(parts, sep), linked
end
WP.factText = factText

-- a row of one fact of its own: its label, the icon (if any) and the value (a link when it has one), each anchored to
-- the one before's right edge (never an estimated width)
function P:linkRow(x, y, f, labelRole, valueRole, width)
  local Z = WP.SIZE
  local label = self:fs(labelRole or "pgFact", C().pgDim)
  call(label, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(label, "SetText", WP.safe(f.label))
  local before, used = label, 6
  if f.icon ~= nil then
    local sq = self:iconOf(f.icon, Z.icon)
    call(sq, "SetPoint", "LEFT", label, "RIGHT", 6, 0)
    before, used = sq, 6 + Z.icon + 4
  end
  local l = f.link
  local b, fs
  if l and not WP.isEmpty(f.value) then
    b, fs = self:linkOf(f.value, l.kind, l.id, valueRole or "pgFact", l.variant, l.quality)
  else
    fs = self:fs(valueRole or "pgFact", C().pgText)
    call(fs, "SetText", WP.val(f.value))
  end
  call(fs, "SetPoint", "LEFT", before, "RIGHT", f.icon ~= nil and 4 or 6, 0)
  -- held to the main column (the client's measures of both texts): a long name is cut, never drawn into the info box
  local okL, labW = call(label, "GetStringWidth")
  local okV, valW = call(fs, "GetStringWidth")
  if width and okL and okV and type(labW) == "number" and type(valW) == "number" and labW + used + valW > width then
    call(fs, "SetWidth", max(20, width - labW - used))
  end
  if b then
    self.view.linkRows[#self.view.linkRows + 1] = { label = f.label, text = f.value, kind = l.kind, id = l.id,
      variant = l.variant, quality = l.quality, button = b }
  end
  local h = heightOf(label, labelRole or "pgFact")
  if f.icon ~= nil then h = max(h, Z.icon) end
  return h + Z.factGap
end

function P:factLines(lines, x, y, width)
  for _, line in ipairs(lines) do
    local text, linked = factText(line)
    if text ~= "" then
      local fs = self:fs("pgFact", C().pgText)
      call(fs, "SetWordWrap", true)
      call(fs, "SetWidth", width)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(fs, "SetText", text)
      self.view.facts[#self.view.facts + 1] = text
      y = y + heightOf(fs, "pgFact", width) + WP.SIZE.factGap + 2
    end
    for _, f in ipairs(linked) do y = y + self:linkRow(x, y, f, nil, nil, width) end
  end
  return y
end

-- a section's heading: a small gilt lozenge, the title, a hairline that fades (two lines, the second fainter)
function P:sectionHead(title, x, y, width, headLink, titleLink)
  local Z = WP.SIZE
  -- M1-045 (additive): the block's head link ("all recipes ›") at the head's right end, anchored to the column's edge
  if isTable(headLink) then
    local b, lf = self:linkOf(headLink.text, headLink.kind, headLink.id, "pgNote", headLink.variant)
    call(lf, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + width, -(y + 2))
    self.view.headLinks = self.view.headLinks or {}
    self.view.headLinks[#self.view.headLinks + 1] = { text = headLink.text, kind = headLink.kind, id = headLink.id,
      variant = headLink.variant, button = b }
  end
  local dia = self:rect(C().pgGold, A("pgGild"), "ARTWORK")
  call(dia, "SetSize", 5, 5)
  call(dia, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -(y + 6))
  call(dia, "SetRotation", math.pi / 4)
  if isTable(titleLink) then
    -- the title itself is the link (additive: the battleground cards), in the heading's font
    local b, tf = self:linkOf(title, titleLink.kind, titleLink.id, "pgHead", titleLink.variant, titleLink.quality,
      titleLink.tab)
    call(tf, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 12, -y)
    -- held to the column (the client's measure): a long name is cut, never drawn past the head link or the box
    local okW, tw = call(tf, "GetStringWidth")
    if okW and type(tw) == "number" and tw > width - 12 then call(tf, "SetWidth", max(20, width - 12)) end
    self.view.titleLinks = self.view.titleLinks or {}
    self.view.titleLinks[#self.view.titleLinks + 1] = { text = title, kind = titleLink.kind, id = titleLink.id,
      variant = titleLink.variant, button = b }
  else
    local fs = self:fs("pgHead", C().pgGold)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 12, -y)
    call(fs, "SetText", title)
  end
  local r1 = self:rect(C().pgGold, A("pgGild"))
  call(r1, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(y + Z.secHead - 1))
  call(r1, "SetSize", max(1, floor(width * 0.45)), 1)
  local r2 = self:rect(C().pgGold, A("pgGild2"))
  call(r2, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + floor(width * 0.45), -(y + Z.secHead - 1))
  call(r2, "SetSize", max(1, width - floor(width * 0.45)), 1)
  return y + Z.secHead + 7
end

function P:noteLine(text, x, y, width)
  local fs = self:fs("pgNote", C().pgFaint)
  call(fs, "SetWordWrap", true)
  call(fs, "SetWidth", width)
  call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(fs, "SetText", WP.safe(text))
  return y + heightOf(fs, "pgNote", width) + 4
end

function P:list(s, x, y, width)
  local WL = NS.WikiList
  if not (isTable(WL) and isFn(WL.create)) then
    local fs = self:fs("pgBody", C().pgDim)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(fs, "SetText", "The list widget (WikiList.lua) is not loaded.")
    return y + 18
  end
  local page = self
  -- one options table per list of the page shown, by its place on the page (the first list, the second...): a repaint
  -- (the list opened, the page scrolled, the page's data filled in: Wiki.refresh) keeps its state; another page
  -- starts afresh (Show)
  -- the list's place on the page is its key (the section's title and group, M1-039 review): a block that appears or
  -- goes above it (a loading line turning into a grouped list) does not hand its sort and "show all" to another
  local slot = s.slotKey or ((self.used.list or 0) + 1)
  self.used.list = (self.used.list or 0) + 1
  self.optsOf = self.optsOf or {}
  local opts = self.optsOf[slot]
  if not opts then
    opts = { look = "parchment",
      onCell = function(row, key)
        local sec = opts.section
        if not (sec and isFn(sec.link)) then return end
        local ok, l = pcall(sec.link, row, key)
        -- { pick = name, key = k }: a choice of the page (Wiki.pick), not a page (M1-049: a trainer's "lessons")
        if ok and isTable(l) and l.pick ~= nil and isTable(NS.Wiki) and isFn(NS.Wiki.pick) then
          NS.Wiki.pick(l.pick, l.key)
        elseif ok and isTable(l) and (l.kind or l[1]) then
          WP.openLink(l.kind or l[1], l.id ~= nil and l.id or l[2], l.variant ~= nil and l.variant or l[3])
        end
      end,
      onRow = function(row)
        local sec = opts.section
        if not (sec and isFn(sec.link)) then return end
        local ok, l = pcall(sec.link, row)
        if ok and isTable(l) and (l.kind or l[1]) then
          WP.openLink(l.kind or l[1], l.id ~= nil and l.id or l[2], l.variant ~= nil and l.variant or l[3])
        end
      end,
      onHeight = function() if not page.laying then page:Layout() end end,
      tip = function(row)
        local sec = opts.section
        if not (sec and isFn(sec.tip)) then return nil end
        local ok, l = pcall(sec.tip, row)
        return ok and l or nil
      end,
      itemOf = function(row)
        local sec = opts.section
        if not (sec and isFn(sec.itemOf)) then return nil end
        local ok, id = pcall(sec.itemOf, row)
        return ok and tonumber(id) or nil
      end,
      spellOf = function(row)               -- the game's own spell tooltip (M1-049)
        local sec = opts.section
        if not (sec and isFn(sec.spellOf)) then return nil end
        local ok, id = pcall(sec.spellOf, row)
        return ok and tonumber(id) or nil
      end }
    self.optsOf[slot] = opts
  end
  local fresh = opts.section == nil
  -- with no row: the loading line while the block is gathered, else the caller's words, else "no data yet" (M1-039)
  local empty = s.empty
  if s.loading then empty = WP.loading() elseif empty == nil then empty = WP.nodata() end
  if #s.rows == 0 then
    if s.loading then self.view.loading = (self.view.loading or 0) + 1
    elseif s.empty == nil then self.view.nodata = self.view.nodata + 1 end
  end
  opts.section, opts.columns, opts.limit, opts.empty, opts.expandText = s, WP.columns(s.columns),
    s.limit or WP.LIST_LIMIT, empty, s.expandText
  local list = self:listFor(slot, function()
    local l = WL.create(self.content, opts)
    -- the wheel over a list that has nothing to scroll scrolls the page (our own frame: HookScript)
    if isFn(l.body.HookScript) then
      pcall(l.body.HookScript, l.body, "OnMouseWheel", function(_, d)
        if not l.reserve then pcall(page.Scroll, page, -(tonumber(d) or 0) * WP.SIZE.wheel) end
      end)
    end
    return l
  end)
  call(list.frame, "ClearAllPoints")
  call(list.frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(list.frame, "Show")
  -- an empty block: its one line (loading, "no data yet") without the column head (M1-039)
  if isFn(list.SetHeader) then pcall(list.SetHeader, list, #s.rows > 0 and not s.noHead) end
  -- a pooled list takes another page's columns, options and rows (its frames are kept) and starts afresh; the same
  -- list of the same page keeps its sort and its "show all"; with its data filled in (a new section of the same
  -- slot: Wiki.refresh) it takes the new rows and keeps both
  if list.opts ~= opts or fresh then
    list.section = s
    list.opts, list.cols, list.limit = opts, opts.columns or {}, tonumber(opts.limit)
    list.sortKey, list.desc, list.open = nil, false, false
    list:SetRows(s.rows)
  elseif list.section ~= s then
    list.section = s
    list.cols, list.limit = opts.columns or {}, tonumber(opts.limit)
    list:SetRows(s.rows)
  end
  local h = list:Layout(width) or 0
  return y + h + 4, list
end

-- the list kept for a key over repaints of the page (its sort and "show all" with it); one no key asks for this paint
-- goes back to the free ones (P:freeLists, at the end of a paint) and is taken again by another key
function P:listFor(key, make)
  self.keyed = self.keyed or {}
  self.spare = self.spare or {}
  self.keysUsed = self.keysUsed or {}
  local l = self.keyed[key]
  if not l then
    l = table.remove(self.spare) or make()
    self.keyed[key] = l
  end
  self.keysUsed[key] = true
  return l
end
function P:freeLists()
  for key, l in pairs(self.keyed or {}) do
    if not (self.keysUsed and self.keysUsed[key]) then
      call(l.frame, "Hide")
      self.keyed[key] = nil
      -- let go of its rows (a landing list's 25,000 must not stay alive in a spare list: should-fix 6)
      if isFn(l.SetRows) then pcall(l.SetRows, l, {}) end
      l.section = nil
      if isTable(l.opts) then l.opts.section = nil end
      if self.optsOf then self.optsOf[key] = nil end
      self.spare[#self.spare + 1] = l
    end
  end
  self.keysUsed = {}
end

-- A grouped list (the prototype's gdt, M1-039 review): the column head once, then over each group a small sub-head
-- ("WHEN KILLED  15 of 101") and its rows (one embedded list a group, laid at the same width so the columns line up).
-- The columns do not sort (a sort would reorder one group alone). -> the y under it
local unsorted = setmetatable({}, { __mode = "k" })
local function fixedColumns(cols)
  local hit = unsorted[cols]
  if hit then return hit end
  local out = {}
  for i, c in ipairs(cols) do
    local cc = {}
    for k, v in pairs(c) do cc[k] = v end
    cc.sortable = false
    out[i] = cc
  end
  unsorted[cols] = out
  return out
end
function P:groupedList(s, x, y, width, rec)
  rec.groups = {}
  local cols = fixedColumns(s.columns)
  for i, g in ipairs(s.groups) do
    if g.title then
      if i > 1 then y = y + 2 end
      local lab = self:fs("pgLabel", C().pgDim)
      call(lab, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 4, -(y + (i == 1 and 0 or 2)))
      call(lab, "SetText", WP.safe(g.title):upper())
      local hh = heightOf(lab, "pgLabel")
      if g.sub then
        local sub = self:fs("pgNote", C().pgFaint)
        call(sub, "SetPoint", "LEFT", lab, "RIGHT", 8, 0)        -- anchored to the label, never an estimated width
        call(sub, "SetText", WP.safe(g.sub))
      end
      y = y + hh + (i == 1 and 4 or 6)
    end
    -- the group's own section (kept on the group, so a repaint of the same model takes the same table)
    local gs = g.sec
    if not gs then
      gs = { rows = g.rows, columns = cols, limit = g.limit or #g.rows, link = s.link, tip = s.tip, itemOf = s.itemOf,
        spellOf = s.spellOf,
        expandText = s.expandText, empty = s.empty, noHead = i > 1,
        slotKey = "g:" .. tostring(s.slotKey or s.title) .. "/" .. tostring(g.title or i) }
      g.sec = gs
    end
    local list
    y, list = self:list(gs, x, y, width)
    self.view.lists[#self.view.lists + 1] = list
    rec.groups[#rec.groups + 1] = { title = g.title, sub = g.sub, rows = #g.rows, list = list }
    rec.list = rec.list or list
  end
  return y
end

-- the link under a block that is a choice of the page ("show all 108 drops", "show fewer"): Wiki.pick(name, key)
function P:moreLink(more, x, y)
  local Sk = K()
  local m = self:take("more", function()
    local r = {}
    r.b, r.fs = Sk.link(self.content, "pgFact", C().pgLink, function()
      local cur = r.more
      local W = NS.Wiki
      if cur and isTable(W) and isFn(W.pick) then W.pick(cur.name, cur.key) end
    end)
    return r
  end)
  m.more = more
  call(m.fs, "ClearAllPoints")
  call(m.fs, "SetWidth", 0)
  call(m.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 4, -(y + 2))
  call(m.fs, "SetText", WP.safe(more.text))
  Sk.ink(m.fs, C().pgLink)
  call(m.b, "Show")
  call(m.fs, "Show")
  self.view.more = self.view.more or {}
  self.view.more[#self.view.more + 1] = { text = more.text, name = more.name, key = more.key, button = m.b }
  return y + heightOf(m.fs, "pgFact") + 8
end

-- a tab bar (a page's tabs, in the body or in the header): each tab a label and its count, anchored to the one before
-- (never an estimated width); the chosen one in title ink with a gilt underline; a hairline under them all.
-- -> the height used
function P:tabBar(parent, pool, tabs, x, y, width)
  local Sk, Z = K(), WP.SIZE
  local line
  if pool == "htab" then
    line = self.htabLine
    if not line then
      line = Sk.rect(parent, C().pgLine2, "BORDER", nil, A("pgLine2"))
      self.htabLine = line
    end
    call(line, "ClearAllPoints")
    call(line, "Show")
  else
    line = self:rect(C().pgLine2, A("pgLine2"))
  end
  call(line, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, -(y + Z.tabH - 1))
  call(line, "SetSize", max(1, width), 1)
  local prev
  self.view.tabs = {}
  for _, t in ipairs(tabs) do
    local tb = self:take(pool, function()
      local r = {}
      r.b, r.fs = Sk.link(parent, "pgFact", C().pgDim, function()
        local W = NS.Wiki
        if r.key ~= nil and isTable(W) and isFn(W.setTab) then W.setTab(r.key) end
      end)
      r.count = Sk.text(r.b, "pgNote", C().pgFaint)
      r.under = Sk.rect(r.b, C().pgGold, "ARTWORK")
      -- the button covers the label and its count
      call(r.b, "ClearAllPoints")
      call(r.b, "SetPoint", "TOPLEFT", r.fs, "TOPLEFT", -6, 4)
      call(r.b, "SetPoint", "BOTTOMRIGHT", r.count, "BOTTOMRIGHT", 6, -6)
      return r
    end)
    tb.key = t.key
    call(tb.fs, "ClearAllPoints")
    -- on the previous tab's baseline (its count sits 1 above it): a tab with no count has an empty count, whose middle
    -- is not the label's (anchoring LEFT to RIGHT stepped each tab down; M1-049)
    if prev then call(tb.fs, "SetPoint", "BOTTOMLEFT", prev, "BOTTOMRIGHT", 18, -1)
    else call(tb.fs, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x + 8, -(y + 6)) end
    call(tb.fs, "SetText", WP.safe(t.label))
    Sk.ink(tb.fs, t.cur and C().pgTitle or C().pgDim)
    call(tb.count, "ClearAllPoints")
    call(tb.count, "SetPoint", "BOTTOMLEFT", tb.fs, "BOTTOMRIGHT", t.count and 4 or 0, 1)
    call(tb.count, "SetText", t.count or "")
    call(tb.under, "ClearAllPoints")
    call(tb.under, "SetPoint", "TOPLEFT", tb.fs, "BOTTOMLEFT", -6, -4)
    call(tb.under, "SetPoint", "TOPRIGHT", tb.count, "BOTTOMRIGHT", 6, -5)
    call(tb.under, "SetHeight", 2)
    Sk.fill(tb.under, C().pgGold, 1)
    call(tb.under, t.cur and "Show" or "Hide")
    call(tb.b, "Show")
    call(tb.fs, "Show")
    call(tb.count, "Show")
    prev = tb.count
    self.view.tabs[#self.view.tabs + 1] = { key = t.key, label = t.label, count = t.count, cur = t.cur, button = tb.b }
  end
  return Z.tabH
end

-- a picker row above a block (a dungeon's floors): its label, then a small box per choice, each anchored to the one
-- before; the chosen one filled. A click calls the picker's onPick(key), else Wiki.pick(name, key). -> the height used
function P:picker(p, x, y)
  local Sk, Z = K(), WP.SIZE
  local rec = { name = p.name, selected = p.selected, options = {} }
  local prev, gap = nil, 14
  if p.label then
    local lab = self:fs("pgLabel", C().pgDim)
    call(lab, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(y + 6))
    call(lab, "SetText", WP.safe(p.label):upper())
    prev, gap = lab, 16
  end
  for _, opt in ipairs(p.options) do
    local pk = self:take("pick", function()
      local r = {}
      r.b, r.fs = Sk.link(self.content, "pgFact", C().pgText, function()
        local cur = r.p
        if not cur then return end
        if cur.onPick then
          local ok, err = pcall(cur.onPick, r.key)
          if not ok then caught("a Compendium picker", err) end
        else
          local W = NS.Wiki
          if isTable(W) and isFn(W.pick) then W.pick(cur.name, r.key) end
        end
      end)
      -- the box hugs the text: the button is drawn around the font string, 7 px each side
      call(r.b, "ClearAllPoints")
      call(r.b, "SetPoint", "TOPLEFT", r.fs, "TOPLEFT", -7, 4)
      call(r.b, "SetPoint", "BOTTOMRIGHT", r.fs, "BOTTOMRIGHT", 7, -4)
      r.bg = Sk.rect(r.b, C().pgCard, "BACKGROUND")
      call(r.bg, "SetAllPoints", r.b)
      Sk.edge(r.b, C().pgLine, "BORDER")
      return r
    end)
    pk.p, pk.key = p, opt.key
    local on = opt.key == p.selected
    call(pk.fs, "ClearAllPoints")
    if prev then call(pk.fs, "SetPoint", "LEFT", prev, "RIGHT", gap, 0)
    else call(pk.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 7, -(y + 4)) end
    call(pk.fs, "SetText", WP.safe(opt.label))
    Sk.ink(pk.fs, on and C().pgOnAccent or C().pgText)
    Sk.fill(pk.bg, on and C().pgGold or C().pgCard, on and 1 or A("pgCard"))
    call(pk.b, "Show")
    call(pk.fs, "Show")
    prev, gap = pk.fs, 15
    rec.options[#rec.options + 1] = { key = opt.key, label = opt.label, on = on, button = pk.b }
  end
  self.view.pickers[#self.view.pickers + 1] = rec
  return Z.pickH + 8
end

-- a map block in the main column (a dungeon's floor): the map seam's placeholder at the column's width
-- A grid of icons (a talent tree, M1-049; the prototype's classes.js tabTalents: icons on a 44 px pitch, the rank
-- count on each). Each cell: its icon (a blank square when not found), its badge at the bottom right corner (anchored
-- to the icon), and a button over it: the hover shows the game's own spell tooltip (WP.spellTip), a click opens its
-- link or makes its choice ({ pick, key }: Wiki.pick). -> y under the grid.
WP.GRID = { cell = 36, pitch = 44, pad = 8 }
function P:grid(s, x, y, width)
  local G = WP.GRID
  self.pools.gbtn = self.pools.gbtn or {}         -- the cells' buttons (hideRest hides the ones not used)
  local cols, rows = s.cols or 4, s.rows or 0
  for _, c in ipairs(s.cells) do if c.y + 1 > rows then rows = c.y + 1 end end
  local w, h = 2 * G.pad + (cols - 1) * G.pitch + G.cell, 2 * G.pad + max(0, rows - 1) * G.pitch + G.cell
  local bg = self:rect(C().pgLine2, A("pgLine2") * 0.5)
  call(bg, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(bg, "SetSize", w, h)
  self.view.grids = self.view.grids or {}
  local rec = { cells = {}, w = w, h = h }
  self.view.grids[#self.view.grids + 1] = rec
  for _, c in ipairs(s.cells) do
    local cx, cy = x + G.pad + c.x * G.pitch, y + G.pad + c.y * G.pitch
    if c.cur then
      local ring = self:rect(C().pgLink, 1)
      call(ring, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", cx - 2, -(cy - 2))
      call(ring, "SetSize", G.cell + 4, G.cell + 4)
    end
    local sq = self:iconOf(c.icon, G.cell)
    call(sq, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", cx, -cy)
    if c.badge then
      local fs = self:fs("pgNote", C().pgTitle)
      call(fs, "SetPoint", "BOTTOMRIGHT", sq, "BOTTOMRIGHT", 2, -2)
      call(fs, "SetText", WP.safe(c.badge))
    end
    local b = self:take("gbtn", function()
      local btn = CreateFrame("Button", nil, self.content)
      call(btn, "SetScript", "OnEnter", function(me)
        local cell = me.cell
        if not cell then return end
        if cell.spell and WP.spellTip(me, cell.spell, cell.tip and { { text = cell.tip } } or nil) then return end
        if cell.tip then pcall(K().tipShow, me, { cell.tip }) end
      end)
      call(btn, "SetScript", "OnLeave", function() WP.tipHide() end)
      call(btn, "SetScript", "OnClick", function(me)
        local l = me.cell and me.cell.link
        if not isTable(l) then return end
        if l.pick ~= nil and isTable(NS.Wiki) and isFn(NS.Wiki.pick) then NS.Wiki.pick(l.pick, l.key)
        elseif l.kind or l[1] then WP.openLink(l.kind or l[1], l.id ~= nil and l.id or l[2], l.variant) end
      end)
      return btn
    end)
    b.cell = c
    call(b, "ClearAllPoints")
    call(b, "SetPoint", "TOPLEFT", sq, "TOPLEFT", 0, 0)
    call(b, "SetSize", G.cell, G.cell)
    call(b, "Show")
    rec.cells[#rec.cells + 1] = { x = c.x, y = c.y, badge = c.badge, spell = c.spell, cur = c.cur, button = b }
  end
  return y + h + 8
end

-- The home page's picture doors (M1-050; the prototype's Home A, homeA in compendium.html): three a row, each a
-- picture filling the door (the game's loading screen, cropped to the door: `focus` is where the crop sits, 0 top ..
-- 1 bottom; or rows of the game's icons near its top on a dark ground), and over its lower part a dark band with a
-- 44 icon badge, the title (pgTitle, light) beside it and the line under the title; the count (M1-050's own addition,
-- the prototype has none) faint at the band's right top. The whole door is one button: its section's landing. Every
-- text anchored to the badge, the door or the text above it (never an estimated width).
-- foot: the room under the badge (the line's second row wraps into it)
WP.DOORS = { cols = 3, gap = 12, badge = 44, icon = 34, ratio = 0.62, band = 76, foot = 28 }
function P:doors(s, x, y, width)
  local D = WP.DOORS
  local cols = D.cols
  local dw = floor((width - (cols - 1) * D.gap) / cols)
  local dh = max(150, floor(dw * D.ratio))
  D.pic = dh
  self.view.doors = {}
  self.pools.dbtn = self.pools.dbtn or {}
  self.pools.dpic = self.pools.dpic or {}
  for i, d in ipairs(s.doors) do
    local col, row = (i - 1) % cols, floor((i - 1) / cols)
    local dx, dy = x + col * (dw + D.gap), y + row * (dh + D.gap)
    local frame = self:rect(C().pgGold, 0.9)
    call(frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx - 1, -(dy - 1))
    call(frame, "SetSize", dw + 2, dh + 2)
    local bg = self:rect(C().wkWell, 1, "ARTWORK")
    call(bg, "SetDrawLayer", "ARTWORK", 0)
    call(bg, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx, -dy)
    call(bg, "SetSize", dw, dh)
    local rec = { title = d.title, line = d.line, kind = d.kind, count = d.count, nodata = d.nodata, picture = d.picture,
      icons = 0 }
    if d.picture then
      local t = self:take("dpic", function() return self.content:CreateTexture(nil, "ARTWORK", nil, 2) end)
      call(t, "ClearAllPoints")
      call(t, "SetPoint", "TOPLEFT", bg, "TOPLEFT", 0, 0)
      call(t, "SetSize", dw, D.pic)
      local shown = call(t, "SetTexture", d.picture)
      -- a loading screen is 4:3: the door's band of it, `focus` down the picture
      local span = min(1, (4 / 3) / (dw / D.pic))
      local top = (d.focus or 0.4) * (1 - span)
      call(t, "SetTexCoord", 0, 1, top, top + span)
      call(t, shown and "Show" or "Hide")
      rec.pictureShown = shown and true or false
    elseif d.icons then
      local sz = d.iconSize or D.icon
      local per = max(1, floor((dw - 8) / (sz + 2)))
      local oy = 28                       -- under the count's chip
      for r, names in ipairs(d.icons) do
        local n = min(per, #names)
        local ox = floor((dw - n * (sz + 2)) / 2)
        for c = 1, n do
          local sq = self:iconOf("Interface\\Icons\\" .. tostring(names[c]), sz)
          call(sq, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx + ox + (c - 1) * (sz + 2), -(dy + oy + (r - 1) * (sz + 2)))
          rec.icons = rec.icons + 1
        end
      end
    end
    -- the dark band over the picture's foot (the prototype's gradient, as two steps of shade)
    local band = self:rect(C().wkWell, 0.45, "ARTWORK")
    call(band, "SetDrawLayer", "ARTWORK", 5)
    call(band, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx, -(dy + dh - D.band - 16))
    call(band, "SetSize", dw, 16)
    local band2 = self:rect(C().wkWell, 0.78, "ARTWORK")
    call(band2, "SetDrawLayer", "ARTWORK", 5)
    call(band2, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx, -(dy + dh - D.band))
    call(band2, "SetSize", dw, D.band)
    local badge = self:iconOf(d.icon, D.badge)
    call(badge, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx + 12, -(dy + dh - D.badge - D.foot))
    local title = self:fs("pgTitle", C().wkTitle)
    call(title, "SetPoint", "TOPLEFT", badge, "TOPRIGHT", 10, 2)
    call(title, "SetWidth", dw - (D.badge + 34))
    call(title, "SetText", WP.safe(d.title))
    -- the line wraps as the prototype's does (white-space normal): a box from under the title to the door's foot, two
    -- lines at most, the font string's own word wrap at the box's width (review M1-050: "sell or teach" lost "teach")
    local line = self:fs("pgSub", C().wkText)
    call(line, "SetWordWrap", true)
    call(line, "SetMaxLines", 2)
    call(line, "SetJustifyV", "TOP")
    call(line, "SetPoint", "TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    call(line, "SetPoint", "BOTTOMRIGHT", self.content, "TOPLEFT", dx + dw - 12, -(dy + dh - 4))
    call(line, "SetText", WP.safe(d.line or ""))
    -- the count: the picture's top right corner, on a dark chip that hugs the text (anchored to it, no width guessed)
    local cnt = self:fs("pgNote", C().wkText)
    call(cnt, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", dx + dw - 10, -(dy + 9))
    call(cnt, "SetJustifyH", "RIGHT")
    local chip = self:rect(C().wkWell, 0.8, "ARTWORK")
    call(chip, "SetDrawLayer", "ARTWORK", 6)
    call(chip, "SetPoint", "TOPLEFT", cnt, "TOPLEFT", -6, 4)
    call(chip, "SetPoint", "BOTTOMRIGHT", cnt, "BOTTOMRIGHT", 6, -4)
    local ctext = d.count and WP.safe(d.count) or (d.nodata and WP.nodata()) or (d.counting and WP.loading()) or ""
    call(cnt, "SetText", ctext)
    if ctext == "" then call(chip, "Hide") end
    if d.nodata then self.view.nodata = self.view.nodata + 1 end
    rec.countText = d.count or (d.nodata and WP.NODATA) or (d.counting and "counting") or ""
    local b = self:take("dbtn", function()
      local btn = CreateFrame("Button", nil, self.content)
      local hl = btn.CreateTexture and btn:CreateTexture(nil, "HIGHLIGHT") or nil
      if hl then
        call(hl, "SetAllPoints", btn)
        call(hl, "SetColorTexture", 1, 0.85, 0.4, 0.12)
      end
      call(btn, "SetScript", "OnClick", function(me)
        if me.door then WP.openLink(me.door.kind, 0) end
      end)
      call(btn, "SetScript", "OnEnter", function(me)
        if me.door then pcall(K().tipShow, me, { me.door.title, "Click: open " .. tostring(me.door.title) .. "." }) end
      end)
      call(btn, "SetScript", "OnLeave", function() WP.tipHide() end)
      return btn
    end)
    b.door = d
    call(b, "ClearAllPoints")
    call(b, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx, -dy)
    call(b, "SetSize", dw, dh)
    call(b, "Show")
    rec.button = b
    self.view.doors[i] = rec
  end
  local rows = floor((#s.doors + cols - 1) / cols)
  return y + rows * dh + max(0, rows - 1) * D.gap + 8
end

function P:mapBlock(s, x, y, width)
  local slot = self:take("slot", function() return CreateFrame("Frame", nil, self.content) end)
  call(slot, "ClearAllPoints")
  call(slot, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  local h = s.height or WP.SIZE.mapH
  call(slot, "SetSize", width, h)
  call(slot, "Show")
  local spec = WP.mapSlot(slot, s.map)
  self.view.maps[#self.view.maps + 1] = spec
  self:markTips(slot, s.map)
  return y + h + 6
end

-- M1-043 (additive): a map block's marks that carry `tip` (and optionally `link`) get a hover of their own, a button
-- laid exactly over the square WikiMap.thumb drew for the mark (WikiMap.thumbOf: no position worked out here). The
-- hover shows the tip; a click opens the link. Marks with no tip, or no square drawn, get none.
function P:markTips(slot, mapSpec)
  local WM = NS.WikiMap
  local t = (isTable(WM) and isFn(WM.thumbOf)) and WM.thumbOf(slot) or nil
  local marks = isTable(mapSpec) and isTable(mapSpec.marks) and mapSpec.marks or nil
  if not (isTable(t) and isTable(t.marks) and marks) then return end
  self.pools.mtip = self.pools.mtip or {}
  local _, lv = call(t.btn, "GetFrameLevel")
  self.view.markTips = self.view.markTips or {}
  for i, mk in ipairs(marks) do
    local r = t.marks[i]
    local shown = false
    if isTable(r) and r.sq then
      local ok, v = call(r.sq, "IsShown")
      shown = not ok or v ~= false
    end
    if isTable(mk) and mk.tip and shown then
      local b = self:take("mtip", function()
        local btn = CreateFrame("Button", nil, self.content)
        call(btn, "SetScript", "OnEnter", function(me)
          if me.mark then pcall(K().tipShow, me, { tostring(me.mark.tip) }) end
        end)
        call(btn, "SetScript", "OnLeave", function() WP.tipHide() end)
        call(btn, "SetScript", "OnClick", function(me)
          local l = me.mark and me.mark.link
          if isTable(l) and (l.kind or l[1]) then WP.openLink(l.kind or l[1], l.id ~= nil and l.id or l[2], l.variant) end
        end)
        return btn
      end)
      b.mark = mk
      call(b, "ClearAllPoints")
      call(b, "SetAllPoints", r.sq)
      if type(lv) == "number" then call(b, "SetFrameLevel", lv + 3) end
      call(b, "Show")
      self.view.markTips[#self.view.markTips + 1] = { tip = mk.tip, link = mk.link, button = b }
    end
  end
end

---------------------------------------------------------------------------------------------------------------
-- A creature's figure in the info box (M1-039): one model frame of ours per page, QuestSheet's way (notes/faces.md:
-- SetCreature draws a creature the game has loaded and nothing for one it has not; GetModelFileID a second later
-- tells the two apart). No model: the band goes and the page is laid out without it.
---------------------------------------------------------------------------------------------------------------

WP.models = {}             -- [creature id or "d" .. display id] = "asked" | "shown" | "absent" (kept for the session)
WP.MODEL_WAIT = 1          -- seconds before the game is asked whether it drew a model

local function modelKey(spec) return spec.creature or ("d" .. tostring(spec.display)) end

function P:modelFrame()
  if self.mdl ~= nil then return self.mdl or nil end
  self.mdl = false
  if not isFn(CreateFrame) then return nil end
  local ok, f = pcall(CreateFrame, "PlayerModel", nil, self.content)
  if not ok or not isTable(f) then caught("the Compendium's figure", f) return nil end
  call(f, "EnableMouse", false)
  self.mdl = f
  return f
end

-- -> the band's height (0: no figure: the frame is hidden)
function P:modelBand(spec, x, y, width)
  local key = modelKey(spec)
  local state = WP.models[key]
  local rec = { creature = spec.creature, display = spec.display, state = state or "none" }
  self.view.model = rec
  local f = (state ~= "absent") and self:modelFrame() or nil
  self.mdlY = nil
  if not f then
    if self.mdl then call(self.mdl, "Hide") end
    rec.state = state or "none"
    return 0
  end
  local h = WP.SIZE.modelH
  call(f, "ClearAllPoints")
  call(f, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(f, "SetSize", width, h)
  call(f, "Show")
  self.mdlY, self.mdlH = y, h          -- ScrollTo hides it once any of it leaves the body (clipModel)
  if self.mdlKey ~= key then
    self.mdlKey = key
    call(f, "ClearModel")
    local asked
    if spec.creature then asked = call(f, "SetCreature", spec.creature) end
    if not asked and spec.display then asked = call(f, "SetDisplayInfo", spec.display) end
    if not asked then
      WP.models[key] = "absent"
      call(f, "Hide")
      self.mdlY = nil
      rec.state = "absent"
      return 0
    end
    if state ~= "shown" then
      WP.models[key] = "asked"
      rec.state = "asked"
      local page, run = self, (self.mdlRun or 0) + 1
      self.mdlRun = run
      local function check()
        if page.mdlRun ~= run or page.mdlKey ~= key then return end
        local okF, file = call(f, "GetModelFileID")
        local drew = okF and type(file) == "number" and file > 0
        WP.models[key] = drew and "shown" or "absent"
        if not drew then pcall(page.Layout, page) end
      end
      if isFn(NS.after) then NS.after(WP.MODEL_WAIT, check) else check() end
    end
  end
  return h
end

---------------------------------------------------------------------------------------------------------------
-- An item's own tooltip in the info box (M1-039): the game's lines (C_TooltipInfo.GetItemByID; without it the card
-- says the game gave none) drawn on a dark card in the game's colours. An item the client has not
-- loaded answers "Retrieving item information": that is shown as it is, Skin.item asks for the item, and when it
-- arrives the page is laid out again (Compendium.itemArrived) and the card reads the lines anew. Lines are kept per
-- item once read whole.
---------------------------------------------------------------------------------------------------------------

WP.TIP_KEEP = 64
WP.tipLines = {}           -- [item] = { lines, from } once read whole
local tipKept = 0
WP.RETRIEVING = "Retrieving item information"
WP.TIP_TRIES = 8           -- reads of a card that still says "Retrieving" before it gives up (should-fix 7)
WP.TIP_GAVE_UP = "The game did not send this item's tooltip."
WP.tipTries = {}

local function rgbOf(c)
  if not isTable(c) then return nil end
  local r, g, b = c.r or c[1], c.g or c[2], c.b or c[3]
  if type(r) == "number" and type(g) == "number" and type(b) == "number" then return { r, g, b } end
  return nil
end

-- -> { lines = { { left, lc, right, rc } }, from = "C_TooltipInfo" | nil, retrieving = true | nil }
function WP.itemLines(id)
  id = tonumber(id)
  if not id then return { lines = {} } end
  local hit = WP.tipLines[id]
  if hit then return hit end
  local out = { lines = {} }
  local TI = rawget(_G, "C_TooltipInfo")
  if isTable(TI) and isFn(TI.GetItemByID) then
    local ok, data = pcall(TI.GetItemByID, id)
    if ok and isTable(data) and isTable(data.lines) then
      for _, l in ipairs(data.lines) do
        if isTable(l) then
          out.lines[#out.lines + 1] = { left = type(l.leftText) == "string" and l.leftText or nil, lc = rgbOf(l.leftColor),
            right = (type(l.rightText) == "string" and l.rightText ~= "") and l.rightText or nil, rc = rgbOf(l.rightColor) }
        end
      end
      if #out.lines > 0 then out.from = "C_TooltipInfo" end
    end
  end
  local first = out.lines[1] and out.lines[1].left
  local word = rawget(_G, "RETRIEVING_ITEM_INFO")
  if type(first) == "string" and ((type(word) == "string" and first == word) or first:find(WP.RETRIEVING, 1, true)) then
    out.retrieving = true
  end
  if out.retrieving or #out.lines == 0 then
    -- asked for: its arrival lays the page out again (Compendium.itemArrived), and this reads it anew. Bounded (M1-039
    -- review, should-fix 7): after WP.TIP_TRIES reads that still say "Retrieving" the card stops asking and says so
    -- (kept for the session like a whole answer); the tries count only while the page is drawn (leaving stops them)
    local n = (WP.tipTries[id] or 0) + 1
    WP.tipTries[id] = n
    if n > WP.TIP_TRIES then
      out = { lines = { { left = WP.TIP_GAVE_UP, lc = { 0.6, 0.6, 0.6 } } }, gaveUp = true }
      if tipKept >= WP.TIP_KEEP then WP.tipLines, tipKept = {}, 0 end
      WP.tipLines[id], tipKept = out, tipKept + 1
      return out
    end
    local Sk = K()
    if isFn(Sk.item) then pcall(Sk.item, id) end
    return out
  end
  if tipKept >= WP.TIP_KEEP then WP.tipLines, tipKept = {}, 0 end
  WP.tipLines[id], tipKept = out, tipKept + 1
  return out
end

-- the card: -> the y under it
function P:itemTipCard(id, x, y, width)
  local Sk = K()
  local got = WP.itemLines(id)
  local top = y
  local pad = 7
  local inner = width - 2 * pad
  y = y + pad
  local rec = { item = id, from = got.from, retrieving = got.retrieving, lines = {} }
  local lines = got.lines
  if #lines == 0 then lines = { { left = "The game gave no tooltip for this item.", lc = { 0.6, 0.6, 0.6 } } } end
  local bg = self:rect(WP.TIP_BG, 0.96, "ARTWORK")
  for i, l in ipairs(lines) do
    local lc = l.lc or { 1, 1, 1 }
    local left = self:fs(i == 1 and "pgBoxValue" or "tip", lc)
    call(left, "SetWordWrap", true)
    call(left, "SetWidth", l.right and floor(inner * 0.62) or inner)
    call(left, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + pad, -y)
    call(left, "SetText", tostring(l.left or " "))
    local h = heightOf(left, "tip", inner)
    if l.right then
      local right = self:fs("tip", l.rc or { 1, 1, 1 })
      call(right, "SetJustifyH", "RIGHT")
      call(right, "SetWidth", inner - floor(inner * 0.62) - 4)
      call(right, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + width - pad, -y)
      call(right, "SetText", tostring(l.right))
      h = max(h, heightOf(right, "tip"))
    end
    y = y + h + 2
    rec.lines[#rec.lines + 1] = l.right and (tostring(l.left or "") .. " | " .. l.right) or tostring(l.left or "")
  end
  y = y + pad - 2
  call(bg, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -top)
  call(bg, "SetSize", width, y - top)
  for _, e in ipairs({ { 0, 0, width, 1 }, { 0, y - top - 1, width, 1 }, { 0, 0, 1, y - top }, { width - 1, 0, 1, y - top } }) do
    local r = self:rect(WP.TIP_EDGE, 1, "OVERLAY")
    call(r, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + e[1], -(top + e[2]))
    call(r, "SetSize", e[3], e[4])
  end
  self.view.tooltip = rec
  return y
end
WP.TIP_BG = { 0.04, 0.04, 0.10 }       -- the prototype's tooltip card (items_1.png): a dark blue-black
WP.TIP_EDGE = { 0.55, 0.55, 0.62 }

---------------------------------------------------------------------------------------------------------------
-- The pump (M1-039): the current page's work (Wiki.wait) a little each frame while the window is shown (the
-- OnUpdate of the page's frame: a hidden window pauses it, it is not cancelled); Wiki.refresh as it fills, at most
-- every WP.PUMP.every seconds and once when it is done.
---------------------------------------------------------------------------------------------------------------

WP.PUMP = { ms = 4, steps = 40, every = 0.25 }
local pumpClock
function WP.pump(page, elapsed)
  local W = NS.Wiki
  if not (isTable(W) and isFn(W.work) and isFn(W.stepWork)) then return false end
  if not W.work() then return false end
  if pumpClock == nil then
    local f = rawget(_G, "debugprofilestop")
    pumpClock = isFn(f) and f or false
    local WD = NS.WikiData
    if pumpClock and isTable(WD) and isFn(WD.setClock) then WD.setClock(pumpClock) end
  end
  local t0
  if pumpClock then local ok, t = pcall(pumpClock) t0 = ok and tonumber(t) or nil end
  local n, busy = 0, false
  repeat
    busy = W.stepWork()
    n = n + 1
    local over = false
    if t0 then
      local ok, t = pcall(pumpClock)
      over = ok and type(t) == "number" and t - t0 >= WP.PUMP.ms
    end
  until not busy or n >= WP.PUMP.steps or over
  page = isTable(page) and page or {}
  page.pumpT = (page.pumpT or 0) + (tonumber(elapsed) or 0)
  WP.pumped = (WP.pumped or 0) + n
  if not busy or page.pumpT >= WP.PUMP.every then
    page.pumpT = 0
    W.refresh()
  end
  return busy
end

-- the info box at the right: a picture slot, a title, groups of label / value rows
function P:infobox(box, x, y, width)
  local Sk, Z = K(), WP.SIZE
  local top = y
  local frame = self:frameOf()
  call(frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(frame, "SetWidth", width)
  local rec = { groups = {}, rows = 0 }
  local inner = width - 2 * Z.boxPad
  if box.model then
    local mh = self:modelBand(box.model, x + 1, y + 1, width - 2)
    if mh > 0 then
      y = y + 1 + mh
      local rule = self:rect(C().pgGold, A("pgGild"))
      call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(rule, "SetSize", width, 1)
      y = y + 1
    end
  elseif self.mdl then
    call(self.mdl, "Hide")
    self.mdlY = nil
  end
  if box.tooltip then
    y = self:itemTipCard(box.tooltip.item, x + Z.boxPad, y + Z.boxPad, inner)
  end
  if box.picture then
    local slot = self:take("slot", function() return CreateFrame("Frame", nil, self.content) end)
    call(slot, "ClearAllPoints")
    call(slot, "Show")
    call(slot, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -(y + 1))
    call(slot, "SetSize", width - 2, Z.picH)
    rec.picture = WP.mapSlot(slot, box.picture)
    y = y + 1 + Z.picH
    local rule = self:rect(C().pgGold, A("pgGild"))
    call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(rule, "SetSize", width, 1)
    y = y + 1
  end
  if box.portrait ~= nil then
    -- a portrait (a boss's): its square centred in a band of its own, a gilt rule under it
    local sq = self:iconOf(box.portrait, Z.portrait)
    call(sq, "SetPoint", "TOP", self.content, "TOPLEFT", x + floor(width / 2), -(y + floor((Z.portraitH - Z.portrait) / 2)))
    rec.portrait = self.view.icons[#self.view.icons]
    y = y + Z.portraitH
    local rule = self:rect(C().pgGold, A("pgGild"))
    call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(rule, "SetSize", width, 1)
    y = y + 1
  end
  if box.title then
    local band = self:rect(C().pgGold, 1, "ARTWORK")
    call(band, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -y)
    call(band, "SetSize", width - 2, 26)
    local fs = self:fs("pgHead", C().pgOnAccent)
    call(fs, "SetJustifyH", "CENTER")
    call(fs, "SetPoint", "TOP", band, "TOP", 0, -6)
    call(fs, "SetText", box.title)
    rec.title = box.title
    y = y + 26
  end
  y = y + Z.boxPad
  local labelW = floor(inner * Z.labelW)
  for gi, g in ipairs(box.groups) do
    if g.title then
      if gi > 1 then y = y + 6 end
      -- a line of its own: the group's name at its left, a hairline from the name's right edge to the line's end
      local holder = self:frameOf()
      call(holder, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + Z.boxPad, -y)
      call(holder, "SetSize", inner, 12)
      local fs = self:fs("pgLabel", C().pgGold)
      call(fs, "SetPoint", "LEFT", holder, "LEFT", 0, 0)
      call(fs, "SetText", WP.safe(g.title):upper())
      local rule = self:rect(C().pgGold, A("pgGild2"))
      call(rule, "SetPoint", "LEFT", fs, "RIGHT", 8, 0)
      call(rule, "SetPoint", "RIGHT", holder, "RIGHT", 0, 0)
      call(rule, "SetHeight", 1)
      y = y + 12 + 5
    end
    local grec = { title = g.title, rows = {} }
    for ri, r in ipairs(g.rows) do
      local lab = self:fs("pgBoxLabel", C().pgDim)
      call(lab, "SetWordWrap", true)
      call(lab, "SetWidth", labelW - 4)
      call(lab, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + Z.boxPad + 4, -(y + 2))
      call(lab, "SetText", WP.safe(r.label))
      local lh = heightOf(lab, "pgBoxLabel", labelW - 4)
      local vx = x + Z.boxPad + labelW + 4
      local vw = inner - labelW - 8
      local vh, shown
      if r.icon ~= nil then
        -- the row's icon at the value column's left; the value after it, at a fixed place
        local sq = self:iconOf(r.icon, Z.icon)
        call(sq, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", vx, -(y + 2))
        vx, vw = vx + Z.icon + 4, vw - Z.icon - 4
      end
      local l = r.link
      if l and not WP.isEmpty(r.value) and not WP.linkText(r.value, l.kind, l.id, l.variant, l.quality) then
        local vb, vfs = self:linkOf(r.value, l.kind, l.id, "pgBoxValue", l.variant, l.quality, l.tab)
        call(vfs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", vx, -(y + 2))
        -- held to the value column: a long name is cut by the game at the box's edge, never drawn past it
        local okW, lw = call(vfs, "GetStringWidth")
        if okW and type(lw) == "number" and lw > vw then call(vfs, "SetWidth", max(20, vw)) end
        vh = heightOf(vfs, "pgBoxValue")
        shown = r.value
        self.view.linkRows[#self.view.linkRows + 1] = { label = r.label, text = r.value, kind = l.kind,
          id = l.id, variant = l.variant, quality = l.quality, tab = l.tab, where = "box", button = vb }
      else
        local vfs = self:fs("pgBoxValue", C().pgText)
        call(vfs, "SetWordWrap", true)
        call(vfs, "SetWidth", vw)
        call(vfs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", vx, -(y + 2))
        shown = l and WP.linkText(r.value, l.kind, l.id, l.variant, l.quality) or WP.val(r.value)
        call(vfs, "SetText", shown)
        if WP.isEmpty(r.value) then self.view.nodata = self.view.nodata + 1 end
        vh = heightOf(vfs, "pgBoxValue", vw)
      end
      if r.icon ~= nil then vh = max(vh, Z.icon) end
      local rowH = max(lh, vh) + Z.boxRow
      y = y + rowH
      if ri < #g.rows then
        local dot = self:rect(C().pgLine2, A("pgLine2") * 0.8)
        call(dot, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + Z.boxPad, -y)
        call(dot, "SetSize", inner, 1)
      end
      y = y + 1
      grec.rows[#grec.rows + 1] = { label = r.label, value = shown }
      rec.rows = rec.rows + 1
    end
    rec.groups[#rec.groups + 1] = grec
  end
  y = y + Z.boxPad
  local h = y - top
  call(frame, "SetHeight", h)
  -- the box: a faint card on the paper, a thin frame, a gilt inner hairline
  local card = self:rect(C().pgCard, A("pgCard"), "BACKGROUND")
  call(card, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -top)
  call(card, "SetSize", width, h)
  for _, e in ipairs({ { 0, 0, width, 1 }, { 0, h - 1, width, 1 }, { 0, 0, 1, h }, { width - 1, 0, 1, h } }) do
    local r = self:rect(C().pgLine, 1)
    call(r, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + e[1], -(top + e[2]))
    call(r, "SetSize", e[3], e[4])
  end
  rec.height = h
  self.view.box = rec
  return y
end

-- ---- show and layout ------------------------------------------------------------------------------------------------

-- keep: the same page with its data filled in (Wiki.refresh): its scroll and its lists' sort and "show all" stay
function P:Show(model, keep)
  local W = NS.Wiki
  if isTable(model) and model.sections == nil and isTable(W) and isFn(W.normalise) then model = W.normalise(model) end
  if self.model ~= model and not keep then
    self.scroll = 0
    self.optsOf = nil                 -- another page: its lists start afresh
    -- another page: the figure of the last is cleared, not left drawn (M1-039 review, must-fix 5)
    if self.mdl then
      call(self.mdl, "ClearModel")
      call(self.mdl, "Hide")
      self.mdlKey, self.mdlY = nil, nil
    end
  end
  self.model = model
  return self:Layout()
end

function P:Layout(w, h)
  local Z, Sk = WP.SIZE, K()
  self.w, self.h = tonumber(w) or self.w, tonumber(h) or self.h
  local m = self.model
  self.used = {}
  self.laying = true
  self.view = { facts = {}, linkRows = {}, sections = {}, notes = {}, nodata = 0, loading = 0, lists = {}, icons = {},
    tabs = {}, pickers = {}, maps = {} }
  if not isTable(m) then
    call(self.ticonBg, "Hide")
    call(self.ticon, "Hide")
    if self.htabLine then call(self.htabLine, "Hide") end
    self:hideRest()
    self.laying = false
    return
  end
  -- the header: the title's icon (a blank square when it is not found), the title in its quality's colour
  local tx = Z.pad
  if m.icon ~= nil then
    call(self.ticonBg, "Show")
    local r = WP.paintIcon(self.ticon, m.icon)
    self.view.titleIcon = { found = r ~= nil, file = r and r.file, atlas = r and r.atlas }
    tx = Z.pad + Z.titleIcon + 8
  else
    call(self.ticonBg, "Hide")
    call(self.ticon, "Hide")
  end
  call(self.title, "ClearAllPoints")
  call(self.title, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", tx, -8)
  call(self.title, "SetWidth", 0)
  call(self.title, "SetText", WP.safe(m.title or ""))
  local tcol = m.titleColour or WP.qualityInk(m.quality) or C().pgTitle
  Sk.ink(self.title, tcol)
  self.view.titleColour = tcol
  call(self.tag, "SetText", m.tag and WP.safe(m.tag):upper() or "")
  call(self.tag, m.tag and "Show" or "Hide")
  -- a title too long for the row is cut by the game (the client's own measure, never an estimate)
  local okT, tw = call(self.title, "GetStringWidth")
  local okK, kw = call(self.tag, "GetStringWidth")
  local room = self.w - tx - Z.pad - ((m.tag and okK and type(kw) == "number") and (kw + 12) or 0)
  if okT and type(tw) == "number" and tw > room then call(self.title, "SetWidth", max(40, room)) end
  call(self.sub, "SetWidth", max(40, self.w - tx - Z.pad))      -- a long sub line is cut by the game at the edge
  call(self.sub, "SetText", WP.safe(m.sub or ""))
  self.view.title, self.view.tag, self.view.sub = m.title, m.tag, m.sub
  -- the tabs in the header (a class's page): under the title and sub line; the header grows by a tab bar
  local headH = Z.headH
  if m.tabs and m.tabsAt == "head" then
    self:tabBar(self.head, "htab", m.tabs, Z.pad, Z.headH - 4, self.w - 2 * Z.pad)
    headH = Z.headH + Z.tabH
    call(self.gild1, "Hide")
    call(self.gild2, "Hide")
  else
    if self.htabLine then call(self.htabLine, "Hide") end
    call(self.gild1, "Show")
    call(self.gild2, "Show")
  end
  -- a bare page (M1-050: the home page, the prototype's Home A has no page header): the header hidden, the body at
  -- the top (the header frame stays as the body's anchor, one pixel high)
  if m.bare then
    headH = 1
    call(self.head, "Hide")
  else
    call(self.head, "Show")
  end
  self.view.bare = m.bare and true or nil
  self.headH = headH
  call(self.head, "SetHeight", headH)
  self.view.headH = headH
  -- the body's columns
  local cw = self.w - Z.scrollW
  call(self.content, "SetWidth", cw)
  local box = m.infobox
  local mainW = cw - 2 * Z.pad - (box and (Z.boxW + Z.gap) or 0)
  mainW = max(120, mainW)
  local x, y = Z.pad, Z.top
  local any = false
  if m.lead then
    local fs = self:fs("pgLead", C().pgText)
    call(fs, "SetWordWrap", true)
    call(fs, "SetWidth", mainW)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(fs, "SetText", WP.safe(m.lead))
    self.view.lead = m.lead
    y = y + heightOf(fs, "pgLead", mainW) + 9
    any = true
  end
  if #m.facts > 0 then
    y = self:factLines(m.facts, x, y, mainW)
    any = true
  end
  local bodyTabs = m.tabs and m.tabsAt ~= "head"
  local function tabsHere()
    if any then y = y + 6 end
    y = y + self:tabBar(self.content, "tab", m.tabs, x, y, mainW) + 10
    bodyTabs = false
    any = false                    -- the first section under the bar needs no gap of its own
  end
  local keyN = {}
  for i, s in ipairs(m.sections) do
    if bodyTabs and i == m.tabFrom then tabsHere() end
    local top = y
    if s.title then
      if any then y = y + Z.secGap - 7 end
      y = self:sectionHead(WP.safe(s.title), x, y, mainW, s.headLink, s.titleLink)
    end
    if s.picker then y = y + self:picker(s.picker, x, y) end
    local rec = { title = s.title, kind = s.kind, picker = s.picker and s.picker.selected }
    if s.kind == "list" then
      local k = "s:" .. tostring(s.title or ("#" .. i))
      keyN[k] = (keyN[k] or 0) + 1
      s.slotKey = keyN[k] > 1 and (k .. "#" .. keyN[k]) or k
    end
    if s.kind == "map" then
      y = self:mapBlock(s, x, y, mainW)
    elseif s.kind == "list" and s.groups then
      y = self:groupedList(s, x, y, mainW, rec)
    elseif s.kind == "list" then
      local list
      y, list = self:list(s, x, y, mainW)
      rec.list = list
      self.view.lists[#self.view.lists + 1] = list
    elseif s.kind == "loading" or (s.loading and s.kind ~= "list") then
      -- still being gathered: one quiet line (Wiki.refresh repaints it when the data lands)
      local fs = self:fs("pgBody", C().pgText)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(fs, "SetText", WP.loading())
      self.view.loading = (self.view.loading or 0) + 1
      rec.loading = true
      y = y + heightOf(fs, "pgBody") + 6
    elseif s.kind == "text" then
      local fs = self:fs("pgBody", C().pgText)
      call(fs, "SetWordWrap", true)
      call(fs, "SetWidth", mainW)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(fs, "SetText", WP.val(s.text))
      if WP.isEmpty(s.text) then self.view.nodata = self.view.nodata + 1 end
      rec.text = s.text
      y = y + heightOf(fs, "pgBody", mainW) + 6
    elseif s.kind == "grid" then
      y = self:grid(s, x, y, mainW)
      rec.cells = #s.cells
    elseif s.kind == "doors" then
      y = self:doors(s, x, y, mainW)
      rec.doors = #s.doors
    elseif s.kind == "facts" then
      y = self:factLines(s.facts, x, y, mainW)
    else
      local fs = self:fs("pgBody", C().pgText)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(fs, "SetText", WP.nodata())
      self.view.nodata = self.view.nodata + 1
      y = y + heightOf(fs, "pgBody") + 6
    end
    if s.more then y = self:moreLink(s.more, x, y) end
    if s.note then y = self:noteLine(s.note, x, y, mainW) end
    rec.height = y - top
    self.view.sections[#self.view.sections + 1] = rec
    any = true
  end
  if bodyTabs then tabsHere() end          -- the chosen tab has no section: the bar still shows
  -- the footnote: the source marks and the like, under a faint rule
  if #m.notes > 0 then
    y = y + 10
    local rule = self:rect(C().pgLine2, A("pgLine2"))
    call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(rule, "SetSize", max(1, floor(mainW * 0.4)), 1)
    y = y + 6
    for _, n in ipairs(m.notes) do
      y = self:noteLine(n, x, y, mainW)
      self.view.notes[#self.view.notes + 1] = n
    end
  end
  for _, l in ipairs(m.facts) do for _, f in ipairs(l) do if WP.isEmpty(f.value) then self.view.nodata = self.view.nodata + 1 end end end
  for _, s in ipairs(m.sections) do
    if s.kind == "facts" then for _, l in ipairs(s.facts) do for _, f in ipairs(l) do
      if WP.isEmpty(f.value) then self.view.nodata = self.view.nodata + 1 end end end end
  end
  local boxBottom = 0
  if box then boxBottom = self:infobox(box, cw - Z.pad - Z.boxW, Z.top, Z.boxW)
  elseif self.mdl then call(self.mdl, "Hide") self.mdlY = nil end
  local contentH = max(y, boxBottom) + 24
  call(self.content, "SetHeight", contentH)
  self:hideRest()
  self:freeLists()
  self.contentH = contentH
  self.view.contentH = contentH
  self.view.mainW = mainW
  self.laying = false
  self:ScrollTo(self.scroll)
  return contentH
end

function P:maxScroll()
  local bodyH = self.h - (self.headH or WP.SIZE.headH)
  return max(0, floor((self.contentH or 0) - bodyH))
end

function P:ScrollTo(v)
  local mx = self:maxScroll()
  v = max(0, min(mx, floor(tonumber(v) or 0)))
  self.scroll = v
  call(self.body, "SetVerticalScroll", v)
  self.view.scroll, self.view.maxScroll = v, mx
  self:clipModel()
  -- the bar: a thin track at the right, a thumb as long as the share shown
  local bodyH = self.h - (self.headH or WP.SIZE.headH)
  if mx > 0 and bodyH > 0 then
    local th = max(16, floor(bodyH * bodyH / (self.contentH or bodyH)))
    local ty = floor((bodyH - th) * v / mx)
    call(self.track, "ClearAllPoints")
    call(self.track, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", -1, -(self.headH or WP.SIZE.headH))
    call(self.track, "SetSize", WP.SIZE.scrollW - 2, bodyH)
    call(self.track, "Show")
    call(self.thumb, "ClearAllPoints")
    call(self.thumb, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", -1, -((self.headH or WP.SIZE.headH) + ty))
    call(self.thumb, "SetSize", WP.SIZE.scrollW - 2, th)
    call(self.thumb, "Show")
  else
    call(self.track, "Hide")
    call(self.thumb, "Hide")
  end
  return v
end

function P:Scroll(dy) return self:ScrollTo(self.scroll + (tonumber(dy) or 0)) end

-- A model frame ignores its scroll frame's clipping in some clients (M1-039 review, must-fix 5): the figure is shown
-- only while all of it lies inside the body's view, else hidden (each call guarded). page.view.modelClipped says so.
function P:clipModel()
  local f = self.mdl
  if not f then return end
  if not self.mdlY then call(f, "Hide") return end
  local bodyH = (self.h or 0) - (self.headH or WP.SIZE.headH)
  local top, bottom = self.mdlY - (self.scroll or 0), self.mdlY + (self.mdlH or 0) - (self.scroll or 0)
  local inside = top >= 0 and bottom <= bodyH
  call(f, inside and "Show" or "Hide")
  if self.view then self.view.modelClipped = not inside end
end

-- The painters the logic files ask through Wiki (M1-039): "no data yet" in its one style for a list cell, and the
-- client's name of a spell (C_Spell.GetSpellName, else GetSpellInfo; every call guarded; nil when none answers).
function WP.spellName(id)
  local CS = rawget(_G, "C_Spell")
  if isTable(CS) and isFn(CS.GetSpellName) then
    local ok, n = pcall(CS.GetSpellName, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  if isTable(CS) and isFn(CS.GetSpellInfo) then
    local ok, info = pcall(CS.GetSpellInfo, id)
    if ok and isTable(info) and type(info.name) == "string" and info.name ~= "" then return info.name end
  end
  local gi = rawget(_G, "GetSpellInfo")
  if isFn(gi) then
    local ok, n = pcall(gi, id)
    if ok and type(n) == "string" and n ~= "" then return n end
  end
  return nil
end
-- The game's own tooltip of a spell (M1-049; seen working in game 2026-12-13: SetOwner, SetSpellByID, hidden on leave),
-- with the caller's lines under it (rows[1] is the spell's name: the game has it). -> true when the game drew it.
function WP.spellTip(owner, spellId, rows)
  local T = rawget(_G, "GameTooltip")
  if not (type(spellId) == "number" and isTable(T) and isFn(T.SetOwner) and isFn(T.SetSpellByID)) then return false end
  if not pcall(T.SetOwner, T, owner, "ANCHOR_RIGHT") then return false end
  if not pcall(T.SetSpellByID, T, spellId) then return false end
  if isFn(T.AddLine) then
    local any = false
    for i, r in ipairs(rows or {}) do
      if i > 1 and isTable(r) and type(r.text) == "string" then
        if not any then pcall(T.AddLine, T, " ") any = true end
        local c = isTable(r.colour) and r.colour or { 1, 0.82, 0 }
        pcall(T.AddLine, T, r.text, c[1], c[2], c[3], true)
      end
    end
  end
  call(T, "Show")
  WP.tipSpell = spellId
  return true
end
-- hides the game's tooltip a row or cell of ours showed (and ours)
function WP.tipHide()
  local T = rawget(_G, "GameTooltip")
  if WP.tipSpell and isTable(T) then call(T, "Hide") end
  WP.tipSpell = nil
  pcall(K().tipHide)
end

-- The client's facts of a spell (Wiki.spellFacts' painter, M1-049): every call guarded; a field nil when no call
-- answers. The text is the game's own description, its numbers filled (not kept while the client answers "").
local spellFactsKept = {}
function WP.spellFacts(id)
  id = tonumber(id)
  if not id then return nil end
  local hit = spellFactsKept[id]
  if hit then return hit end
  local f = { name = WP.spellName(id) }
  local CS = rawget(_G, "C_Spell")
  local function try(fn, ...)
    if not isFn(fn) then return false end
    return pcall(fn, ...)
  end
  local ok, info = try(isTable(CS) and CS.GetSpellInfo, id)
  if ok and isTable(info) then
    f.castMs, f.minRange, f.maxRange = tonumber(info.castTime), tonumber(info.minRange), tonumber(info.maxRange)
  else
    local okG, _, _, _, cast, lo, hi = try(rawget(_G, "GetSpellInfo"), id)
    if okG then f.castMs, f.minRange, f.maxRange = tonumber(cast), tonumber(lo), tonumber(hi) end
  end
  local okC, costs = try(isTable(CS) and CS.GetSpellPowerCost or rawget(_G, "GetSpellPowerCost"), id)
  if okC and isTable(costs) then
    f.costs = {}
    for _, c in ipairs(costs) do
      if isTable(c) then f.costs[#f.costs + 1] = { type = tonumber(c.type), cost = tonumber(c.cost), pct = tonumber(c.costPercent) } end
    end
  end
  local okD, cd = try(rawget(_G, "GetSpellBaseCooldown"), id)
  if okD then f.cooldownMs = tonumber(cd) end
  local okT, text = try(isTable(CS) and CS.GetSpellDescription or rawget(_G, "GetSpellDescription"), id)
  if okT and type(text) == "string" and text ~= "" then f.text = text end
  local okS, sub = try(isTable(CS) and CS.GetSpellSubtext or rawget(_G, "GetSpellSubtext"), id)
  if okS and type(sub) == "string" and sub ~= "" then f.subtext = sub end
  if f.text and f.name then spellFactsKept[id] = f end      -- a text not loaded yet is asked again next paint
  return f
end

function WP.faint(t) return paint(t, over(C().pgFaint, 0.85)) end
if isTable(NS.Wiki) then
  NS.Wiki.spellFactsOf = WP.spellFacts
  NS.Wiki.faintPaint = WP.faint
  NS.Wiki.nodataPaint = WP.nodata
  NS.Wiki.spellNameOf = WP.spellName
end
