-- Kobold's Candle: the Compendium's page drawing (ticket M1-035, notes/wiki.md). Draws ONE page model (Wiki.lua's,
-- plain data) into a Midnight wiki page in the hub, or the original parchment frame (docs/work/kobolds-compendium/prototype/compendium.html,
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
--   infobox.tooltip = { item }              the game's own tooltip of the item: since M1-225 a GameTooltip of ours from the
--                                          game's template (P:gameTipCard, notes/wiki-pages.md); without one, its
--                                          lines (C_TooltipInfo.GetItemByID) drawn on a dark card;
--                                          "Retrieving item information" is shown as it is until the item arrives
--                                          (Compendium.itemArrived lays the page out again); WikiPage.itemLines(id)
--   a section's `loading` flag              the quiet line WikiPage.LOADING in place of its rows (WikiPage.loading());
--                                          page.view.loading counts them. An empty list draws its one line, no head
--   a list section's `tip(row)` / `itemOf(row)`  extra tooltip lines / the item whose game tooltip a row shows
--   WikiPage.pump(page, elapsed)            the page frame's OnUpdate: the current page's work (Wiki.wait) a few ms a
--                                          frame (WikiPage.PUMP), Wiki.refresh as it fills; a hidden window pauses it
--   WikiPage.spellName(id)                  the client's spell name (guarded), Wiki.spellName's painter
-- Added by the review of M1-039: a list section's `groups` (P:groupedList: a sub-head and table for each
-- group, independently sorted) and `more` (P:moreLink: Wiki.pick); the figure hidden while any of it is outside the
-- body's view (P:clipModel, view.modelClipped) and cleared when another page is shown; the tooltip card gives up
-- after WP.TIP_TRIES reads still "Retrieving" (WP.TIP_GAVE_UP); WP.faint (Wiki.faint's painter)
--
-- Shift-left links items in active chat. Ctrl-left on a quest reward asks for a dressing-room preview.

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

---------------------------------------------------------------------------------------------------------------
-- Colours: Skin.C's pg* tokens only (Skin.WIKI_ALPHA for the see-through ones)
---------------------------------------------------------------------------------------------------------------

-- The same painters serve the original parchment window and the hub wiki. Do not
-- recolour Skin.C globally: the shelf and other windows can remain alive underneath.
local function midnight()
  return NS.WikiView and NS.WikiView.registered and NS.Hub and isFn(NS.Hub.on) and NS.Hub.on()
end
local function C() return midnight() and K().MIDNIGHT or K().C end
local function A(name)
  if midnight() then return name == "pgGild2" and 0.55 or 1 end
  return (K().WIKI_ALPHA or {})[name] or 1
end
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

WP.GLYPHS = { sep = "\226\128\186", shut = "\194\171", open = "\194\187", dot = "\194\183", times = "\195\151" }
WP.ASCII = { sep = ">", shut = "<<", open = ">>", dot = "-", times = "x" }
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
  WP.glyphMeasure = measure
  return WP.glyphs
end
-- (M1-236) the small face taken late: the glyphs were measured in the fall back, another font file, which may draw
-- one the small face lacks (or the other way round). They are measured again, with the measure last given, before
-- any page lays itself out again (this listener is the file's first: registered as the file loads).
if isTable(NS.Skin) and isFn(NS.Skin.onSmallFace) then
  NS.Skin.onSmallFace(function()
    if not (WP.glyphsChosen and isFn(WP.glyphMeasure)) then return end
    WP.glyphsChosen = false
    WP.chooseGlyphs(WP.glyphMeasure)
  end)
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
  if midnight() then return { r, g, b } end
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
    if spec.fallback then return { file = spec.fallback } end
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
        out[#out + 1] = { key = tostring(c.key) .. ":icon", title = "", kind = "icon",
          width = c.iconSize and c.iconSize + 8 or WP.SIZE.listIcon, iconSize = c.iconSize,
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
  if (kind == "level" or kind == "offers") and NS.WikiHome then return NS.WikiHome.openLevel(id) end
  local W = NS.Wiki
  if NS.Hub and isFn(NS.Hub.go) and W and isFn(W.current) then
    local current = W.current()
    if current and current.kind == "offers" then return NS.Hub.go(kind, id, variant, tab) end
  end
  if isTable(W) and isFn(W.open) then return W.open(kind, id, variant, tab) end
  return false
end

-- A link: its own clickable text. -> button, font string (the caller places the font string; the button hugs it).
-- A click opens the link's CURRENT target (a pooled link is retargeted): kind, id, variant and tab.
local function itemVariant(id, variant)
  if variant and NS.Game and isFn(NS.Game.itemVariant) then return NS.Game.itemVariant(id, variant) end
end

function WP.link(parent, text, kind, id, role, variant, quality, tab)
  local Sk = K()
  local st = { kind = kind, id = id, variant = variant, text = text, quality = quality, tab = tab }
  local b, fs = Sk.link(parent, role or "pgFact", WP.linkInk(quality), function(_, button)
    if not st.kind or (st.kind == "item" and Sk.itemPress(button, st.id, st.questReward, itemVariant(st.id, st.variant))) then return end
    if st.besideMap then NS.Hub.go(st.kind, st.id, st.variant, st.tab)
    else WP.openLink(st.kind, st.id, st.variant, st.tab) end
  end)
  call(fs, "SetText", WP.safe(tostring(text or "")))
  WP.linksMade = WP.linksMade + 1
  WP.linkOf = WP.linkOf or setmetatable({}, { __mode = "k" })
  WP.linkOf[b] = st
  if isFn(b.HookScript) then
    st.enter = function(me)
      st.over = true
      local rows = { { text = tostring(st.text or "") }, { text = "Click: open its page.", colour = Sk.C.dim } }
      -- an item's link: the game's own tooltip of the item (M1-039), our line under it
      local QS = NS.QuestSheet
      if st.kind == "item" and tonumber(st.id) and isTable(QS) and isFn(QS.itemTip) then
        local ok, drew = pcall(QS.itemTip, me, tonumber(st.id), rows, itemVariant(st.id, st.variant))
        if ok and drew then return end
      end
      pcall(Sk.tipShow, me, rows)
    end
    pcall(b.HookScript, b, "OnEnter", st.enter)
    pcall(b.HookScript, b, "OnLeave", function() st.over = nil pcall(Sk.tipHide) end)
    pcall(b.HookScript, b, "OnHide", function() if st.over then st.over = nil pcall(Sk.tipHide) end end)
  end
  return b, fs
end
-- a pooled link: the same button given another target (and its quality's colour)
function WP.retarget(b, fs, text, kind, id, variant, quality, tab, questReward)
  call(fs, "SetText", WP.safe(tostring(text or "")))
  K().ink(fs, WP.linkInk(quality))
  local st = WP.linkOf and WP.linkOf[b]
  if st then
    local refresh = st.over and (st.kind ~= kind or st.id ~= id or st.variant ~= variant)
    st.kind, st.id, st.variant, st.text, st.quality, st.tab = kind, id, variant, text, quality, tab
    st.questReward = questReward == true and variant == nil
    if refresh then pcall(K().tipHide) st.enter(b) end
  end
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
  local name = (spec.embed or spec.preview) and spec.label or (zone and tostring(zone) or "Map")
  if spec.floor ~= nil then name = name .. ", floor " .. tostring(spec.floor) end
  call(s.name, "SetText", name)
  local at
  if tonumber(spec.x) and tonumber(spec.y) then at = string.format("%.1f, %.1f", spec.x, spec.y)
  else at = (spec.embed or spec.profile) and "No picture available" or "the map comes later" end
  call(s.at, "SetText", at)
  s.spec = { zone = zone, at = at, floor = spec.floor, name = name }
  -- M1-036: a small map of the place over the placeholder (WikiMap.thumb: a CandleMap, one mark, the coordinates; a
  -- click is "Show on map"). The placeholder stays under it, and alone when the place has no map id.
  local WM = NS.WikiMap
  if isTable(WM) and isFn(WM.thumb) then
    local ok, r = pcall(WM.thumb, frame, spec)
    if ok and isTable(r) then s.spec.map, s.spec.thumb = r.map, true end
  end
  local hide = (spec.embed or spec.preview or spec.profile) and s.spec.thumb
  call(s.name, hide and "Hide" or "Show")
  call(s.at, hide and "Hide" or "Show")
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
    tab = {}, htab = {}, pick = {}, factTip = {} }, used = {}, w = 700, h = 500, scroll = 0, view = {}, headH = Z.headH }, P)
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
  o.gild1 = Sk.rect(hd, midnight() and C().pgLine or C().pgGold, "BORDER", nil, A("pgGild"))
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
  if midnight() then call(o.tag, "SetPoint", "TOPRIGHT", hd, "TOPRIGHT", -Z.pad, -14)
  else call(o.tag, "SetPoint", "BOTTOMLEFT", o.title, "BOTTOMRIGHT", 12, 2) end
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
    f:SetScript("OnHide", function()
      if not o.model or not o.model.gear then return end
      if o.model.visit == NS.Wiki.visit() then
        NS.WikiItem.releaseGear()
        NS.Wiki.suspend(o.model)
      end
      o:Show(nil)
      o:freeLists()
    end)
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
  -- (M1-236) the small face taken late: every height, width, wrap and cut of the page was measured in the fall
  -- back's letters. A page that was laid out and is on the screen lays ITSELF out again, with the model and the size
  -- it was last given (its scroll and its lists' state kept, as at any layout in place): a scene or a host may have
  -- laid it out once and never again. A page a host has laid out since (its faceEpoch is the kit's) is left alone,
  -- and a hidden one waits for its host's next layout (WikiView.lua compares the same number).
  if isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function()
      if o.faceEpoch == nil or o.faceEpoch == Sk.faceEpoch then return end
      local okV, vis = call(f, "IsVisible")
      if not okV or vis ~= true then return end
      local ok, err = pcall(o.Layout, o)
      if not ok then caught("the Compendium page, the small face taken late", err) end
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

function P:linkOf(text, kind, id, role, variant, quality, tab, questReward)
  local x = self:take("link", function()
    local b, fs = WP.link(self.content, text, kind, id, role, variant, quality, tab)
    return { b = b, fs = fs }
  end)
  K().font(x.fs, role or "pgFact")
  call(x.b, "ClearAllPoints")
  call(x.b, "SetPoint", "TOPLEFT", x.fs, "TOPLEFT", -2, 2)
  call(x.b, "SetPoint", "BOTTOMRIGHT", x.fs, "BOTTOMRIGHT", 2, -2)
  call(x.fs, "SetWordWrap", false)
  WP.retarget(x.b, x.fs, text, kind, id, variant, quality, tab, questReward)
  call(x.fs, "ClearAllPoints")
  call(x.fs, "SetJustifyH", "LEFT")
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
  if self.gtip and not self.used.gtip then WP.tipDrop(self.gtip) end   -- the item card's tooltip (M1-225)
  for kind, pool in pairs(self.pools) do
    local n = self.used[kind] or 0
    for i = n + 1, #pool do
      local x = pool[i]
      if kind == "link" then
        call(x.b, "Hide"); call(x.fs, "Hide")
        local st = WP.linkOf and WP.linkOf[x.b]
        if st then st.kind, st.id = nil, nil end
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
    if f.change or f.icon ~= nil or (l and not inline and not WP.isEmpty(f.value)) then
      linked[#linked + 1] = f
    else
      local value = inline or WP.val(f.value)
      if not inline and f.value and f.value:find("%d") then
        value = K().rewardText(K().factReward[f.label], value, not midnight())
      end
      parts[#parts + 1] = paint(WP.safe(f.label), dim) .. " " .. value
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
    b, fs = self:linkOf(f.value, l.kind, l.id, valueRole or "pgFact", l.variant, l.quality, nil, l.questReward)
    if l.kind == "item" and f.icon ~= nil then
      -- The reward icon and its label are a single hit area. Restore normal anchors on reuse.
      call(b, "SetPoint", "TOPLEFT", before, "TOPLEFT", -1, 1)
      call(b, "SetPoint", "BOTTOMRIGHT", fs, "BOTTOMRIGHT", 2, -2)
    end
  else
    fs = self:fs(valueRole or "pgFact", C().pgText)
    call(fs, "SetText", WP.val(f.value))
  end
  call(fs, "SetPoint", "LEFT", before, "RIGHT", f.icon ~= nil and 4 or 6, 0)
  -- held to the main column (the client's measures of both texts): a long name is cut, never drawn into the info box
  local okL, labW = call(label, "GetStringWidth")
  local okV, valW = call(fs, "GetStringWidth")
  if width and okL and okV and type(labW) == "number" and type(valW) == "number" and labW + used + valW > width then
    -- (M1-236) a value too long for the row first stands 2 closer to its label, and is cut only if it is still too
    -- long: the small face is wider, and "Handstitched Leather Pants" after "Makes" was newly cut by a pixel
    if f.icon == nil then
      used = 4
      call(fs, "SetPoint", "LEFT", before, "RIGHT", used, 0)
    end
    if labW + used + valW > width then call(fs, "SetWidth", max(20, width - labW - used)) end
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
  local dx = 0
  for _, line in ipairs(lines) do
    if line[1] and line[1].change then
      local f = line[1]
      local l = f.link
      local button, label = self:linkOf(f.factionName, l.kind, l.id, "line")
      local w = min(width, max(80, math.ceil(K().textWidth(label, "line") * 1.15) + 10))
      if dx + w > width then y, dx = y + K().rewardHeight + 2, 0 end
      K().factionPair(self.content, self:fs("body", C().pgText), label,
        (f.change > 0 and "+" or "") .. f.change, f.factionName, x + dx, y, w, not midnight())
      self.view.linkRows[#self.view.linkRows + 1] = { label = f.label, text = f.value, kind = l.kind, id = l.id, button = button }
      dx = dx + w + 12
    else
      if dx > 0 then y, dx = y + K().rewardHeight + 2, 0 end
      local text, linked = factText(line)
      if text ~= "" then
        local fs = self:fs(K().factReward[line[1].label] and "body" or "pgFact", C().pgText)
        call(fs, "SetWordWrap", true)
        call(fs, "SetWidth", width)
        call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
        call(fs, "SetText", text)
        if line[1].tip then
          local hover = self:take("factTip", function()
            local frame = CreateFrame("Frame", nil, self.content)
            call(frame, "EnableMouse", true)
            call(frame, "SetScript", "OnEnter", function(me) pcall(K().tipShow, me, me.lines) end)
            call(frame, "SetScript", "OnLeave", WP.tipHide)
            return frame
          end)
          hover.lines = line[1].tip
          call(hover, "ClearAllPoints")
          call(hover, "SetAllPoints", fs)
          call(hover, "Show")
        end
        self.view.facts[#self.view.facts + 1] = text
        y = y + heightOf(fs, "pgFact", width) + WP.SIZE.factGap + 2
      end
      for _, f in ipairs(linked) do y = y + self:linkRow(x, y, f, nil, nil, width) end
    end
  end
  return dx > 0 and y + K().rewardHeight + 2 or y
end

-- The book and the sheet beside the map share the same links, icon hit areas
-- and grouping. Keep the two pools independent so Back never retargets one
-- view's buttons while the other is visible.
function WP.sheetRewards(sheet, facts, y, width)
  local p = sheet.guide
  if not p and not facts then return end
  if not p then
    p = setmetatable({ content = sheet.content, besideMap = true, pools = { link = {}, fs = {}, rect = {}, icon = {} } }, P)
    sheet.guide = p
  end
  p.used, p.view = {}, { midnight = midnight(), linkRows = {}, icons = {} }
  local bottom = facts and p:questRewards(facts, 0, y, width)
  p:hideRest()
  return bottom and bottom - y
end

function P:questRewards(facts, x, top, width)
  local Sk, ink = K(), C()
  local y = self:sectionHead("Rewards", x, top, width)
  local function place(region, dx, dy)
    call(region, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + dx, -dy)
  end
  local function measure(fs)
    local ok, w = call(fs, "GetStringWidth")
    return ok and tonumber(w) and w > 0 and math.ceil(w) or width
  end
  local function link(f, name)
    local l = f.link
    local b, fs = self:linkOf(name, l.kind, l.id, "line", l.variant, l.quality, nil, l.questReward)
    WP.linkOf[b].besideMap = self.besideMap
    self.view.linkRows[#self.view.linkRows+1] = { label = f.label, text = f.value, kind = l.kind,
      id = l.id, variant = l.variant, quality = l.quality, button = b }
    return b, fs
  end
  local band = self:rect(ink.pgShade, A("pgShade"))
  place(band, 0, y)
  local dx, start = 0, y
  y = y + 6
  for i, f in ipairs(facts[1]) do
    local faction = f.factionName
    local value = f.value
    if faction then
      value = f.change and ((f.change > 0 and "+" or "") .. f.change) or "Unknown"
    end
    local b, label
    if faction then b, label = link(f, faction)
    else
      label = self:fs("line", ink.pgDim)
      call(label, "SetText", f.label == "Experience" and "XP" or f.label)
    end
    local amount = self:fs("body", Sk.rewardColour(i == 1 and "xp" or f.label == "Cost" and "loss" or "money", not midnight()))
    Sk.font(amount, "body", 14)
    call(amount, "SetText", value)
    local w = min(width, max(60, measure(label) + 16, measure(amount) + 16))
    if dx + w > width then dx, y = 0, y + Sk.rewardHeight + 6 end
    if faction then
      Sk.factionPair(self.content, amount, label, value, faction, x + dx, y, w, not midnight())
      call(b, "SetPoint", "TOPLEFT", amount, "TOPLEFT", 0, 0)
    else
      for _, fs in ipairs({label, amount}) do
        call(fs, "SetWidth", w)
        call(fs, "SetJustifyH", "CENTER")
        place(fs, dx, y + (fs == amount and 15 or 0))
      end
      local rule = self:rect(ink.pgLine)
      place(rule, dx + w - 1, y)
      call(rule, "SetSize", 1, Sk.rewardHeight)
    end
    dx = dx + w
  end
  y = y + Sk.rewardHeight + 6
  call(band, "SetSize", width, y - start)
  for i = 2, #facts do
    local group = facts[i]
    local choice = group[1].label == "Choice of"
    local title = self:fs("pgFact", group[1].link and ink.pgGold or ink.pgDim)
    call(title, "SetText", not group[1].link and group[1].value or choice and ("Choose 1 of " .. #group) or "Guaranteed")
    local inset = measure(title) + 14
    local stacked = width < 500 or inset > width / 3
    y = y + 5
    place(title, 0, y + (stacked and 0 or 7))
    if stacked then y, inset = y + 19, 0 end
    dx = inset
    local h = 0
    for _, f in ipairs(group) do
      if f.link then
        local b, fs = link(f, f.value)
        local w = min(width - inset, math.ceil(measure(fs) * 1.1) + 46)
        if dx + w > width then dx, y, h = inset, y + h + 4, 0 end
        local icon = self:iconOf(f.icon, 24)
        place(icon, dx + 2, y + 2)
        call(fs, "SetWidth", max(20, w - 36))
        call(fs, "SetWordWrap", true)
        local textH = heightOf(fs, "line", w - 36)
        local rowH = max(28, textH + 6)
        local bg = self:rect(ink.pgCard, A("pgCard"))
        place(bg, dx, y)
        call(bg, "SetSize", w, rowH)
        place(fs, dx + 30, y + floor((rowH - textH) / 2))
        call(b, "SetPoint", "TOPLEFT", bg, "TOPLEFT", 0, 0)
        call(b, "SetPoint", "BOTTOMRIGHT", bg, "BOTTOMRIGHT", 0, 0)
        h, dx = max(h, rowH), dx + w + 5
      end
    end
    y = y + max(h, stacked and 0 or 26) + 4
    local rule = self:rect(ink.pgLine)
    place(rule, 0, y)
    call(rule, "SetSize", width, 1)
  end
  return y + 2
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
  if self.view.midnight then
    local rule = self:rect(C().pgLine)
    call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(y + Z.secHead - 1))
    call(rule, "SetSize", width, 1)
    return y + Z.secHead + 4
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

-- Search only player-facing cells and explicit search terms (e.g. item IDs).
-- A query never matches hidden provider or
-- debugging fields. Keep source order for stable ties after a heading sort.
WP.FILTER_STEP = 400

local function scan(job)
  local stop = min(#job.rows, job.pos + WP.FILTER_STEP - 1)
  for n = job.pos, stop do
    local row = job.rows[n]
    for i, c in ipairs(job.cols) do
      job.cells[i] = c.searchable == false and "" or (c.searchField and row[c.searchField]) or NS.WikiList.cell(c, row)
    end
    if isTable(row) and type(row.searchText) == "string" then
      job.cells[#job.cols + 1] = row.searchText
    else
      job.cells[#job.cols + 1] = nil
    end
    -- Fold once per row, keeping a separator that cannot match typed spaces.
    local text = job.fold(table.concat(job.cells, "\001"))
    if text and text:find(job.q, 1, true) then job.out[#job.out + 1] = row end
  end
  job.pos = stop + 1
  return stop == #job.rows
end

local function restoreList(l)
  if l.section.loading or l.filter then return end
  local b = l.opts.bookmark
  local function identity(row) return row and NS.WikiList.identity(l.section, row) end
  if b.index and b.id and identity(l.rows[b.index]) ~= b.id then
    -- A data refresh can move the selected item. Retain its relative
    -- position inside the viewport when the new order allows it.
    local old = b.index
    local near = min(old, #l.rows)
    for i, row in ipairs(l.rows) do
      if identity(row) == b.id then
        near = i
        break
      end
    end
    if near > 0 then
      if l.rows[near].dropHead and l.rows[near + 1] then near = near + 1 end
      l:choose(near)
      if b.visible then b.offset = (b.offset or 0) + near - old end
    else
      b.index, b.id, b.offset, b.visible = nil, nil, 0, false
    end
    l:paintRows()
  elseif b.index and b.index > #l.rows then
    b.index = #l.rows > 0 and #l.rows or nil
    l:paintRows()
  end
  l:ScrollTo(b.offset or 0)
  if b.visible and b.index and not l:selected() then l:ScrollTo(b.index - 1) end
end

local function showCount(l)
  if not l.count then return end
  local num = NS.WikiList.num
  local matches = l.filter and "..." or num(#l.rows - (l.section.headCount or 0))
  local a = l.section.acquisition
  call(l.count, "SetText", matches .. " / " .. num(a and a.total or #l.section.rows))
end

-- One job per active list. Changing the query, replacing the model or
-- recycling the frame drops that job. Its partial matches never become rows.
local function startFilter(l, section, query)
  local rows = section.rows
  if not l.filter and l.section == section and l.query and query and query:sub(1, #l.query) == l.query then
    rows = l.src
  end
  l.section, l.query, l.filter = section, query, nil
  local fold = NS.Names and NS.Names.fold or string.lower
  local q = fold(query or "")
  if not section.acquisition and q and q ~= "" and #rows > 0 then
    local job = { rows = rows, cols = section.searchColumns or l.cols, fold = fold, q = q, pos = 1, out = {}, cells = {} }
    if #rows <= WP.FILTER_STEP then
      scan(job)
      rows = job.out
    else
      l.filter, rows = job, {}
    end
  end
  l:SetRows(rows)
end

local function pumpFilter(page)
  for _, l in ipairs(page and page.view and page.view.lists or {}) do
    local job = l.filter
    if job then
      if scan(job) then
        l.filter = nil
        l.opts.empty = "No matching rows."
        l:SetRows(job.out)
        showCount(l)
        restoreList(l)
        if l.section.profile then page:Layout() end
      end
      return true
    end
  end
  return false
end

-- The leading role may change while creature facts arrive. Only an
-- untouched visit should adopt a new default. Never rebuild from a focus event.
local function keepRole(page)
  local p = page.view.profile
  if p then p.state.role = p.key end
end

local function previewRow(page, list)
  local p = page.view.profile
  if not p or not list or list.section ~= p.roles[p.key] then return end
  page:Layout()
end

-- One visit bookmark per acquisition list. Search temporarily opens all types
-- and locations so it can find folded loot. Clearing restores the old selection.
local function dropQuery(list, text)
  local b = list.opts.bookmark
  b.fromCompact = nil
  if (b.query or "") == "" and text ~= "" then
    b.before = { kind = b.kind, index = b.index, id = b.id, offset = list.off, visible = list:selected() ~= nil,
      rail = b.rail, method = b.method, sort = b.sort, desc = b.desc }
    b.kind, b.rail, b.method = "all", 0, "all"
  end
  b.query, b.index, b.id, b.visible, b.offset = text, nil, nil, false, 0
  if text == "" and b.before then
    for k, v in pairs(b.before) do b[k] = v end
    b.before = nil
  end
end

local function dropRows(s, b)
  local a = s.acquisition
  -- Compact may set its pick just after a cached full page has painted.
  if not b.kind or (a.compact and a.compactKey ~= b.compactApplied) then
    b.kind, b.method, b.sort, b.desc = a.default, "all", "chance", true
    if a.instance then b.sort, b.desc = nil, nil end  -- quest needs, starters, other drops
    local c = a.compact
    if c then
      b.compactApplied, b.offset, b.index, b.id = a.compactKey, 0, nil, nil
      b.rail, b.before, b.visible, b.fromCompact = 0, nil, false, true
      b.kind, b.query = a.groups[c.kind] and c.kind or "all", c.query or ""
      for _, r in ipairs(s.rows) do
        if r.item == c.item and r.how == c.how and r.group == c.group and r.difficulty == c.difficulty
          and r.quest == c.quest then
          if not r.belongs[b.kind] then b.kind = "all" end
          b.id, b.index, b.visible = r.key, 1, true
          break
        end
      end
    end
  end
  if not a.groups[b.kind] then b.kind = "all" end
  -- (M1-204 review) Arriving from a drop row (Wiki.from, a.from = { holder, id, how }): the list opens on that row's
  -- own source, by the same method when it has one. Once a visit; the player's later choice is kept.
  if a.from and not b.fromDone then
    b.fromDone = true
    local hit
    for _, r in ipairs(s.rows) do
      if r.holder == a.from.holder and r.id == a.from.id then
        if r.how == a.from.how then hit = r break end
        hit = hit or r
      end
    end
    if hit then b.id, b.index, b.offset, b.visible = hit.key, 1, 0, true end
  end
  local query = NS.Names.fold(b.query or "") or ""
  local last = a.filtered
  if last and last.kindKey == b.kind and last.method == b.method and last.text == query
    and last.fromCompact == b.fromCompact and last.sort == b.sort then return last end
  local out = { rows = {}, kindKey = b.kind, method = b.method, text = query, fromCompact = b.fromCompact,
    sort = b.sort, empty = "No matching rows." }
  setmetatable(out, { __index = s })
  -- (M1-204 review) a.heads: a heading over each run of rows of one priority ("Quest needs", "Starts a quest",
  -- "Other drops": places-a-drops.png), with the count of its rows, while the table keeps its own order. A table
  -- sorted by a column has none.
  local heads, head, headCount = (not b.sort) and a.heads or nil, nil, 0
  for _, r in ipairs(s.rows) do
    if r.belongs[b.kind] and (b.method == "all" or b.method == r.how)
      and (query == "" or (b.fromCompact and r.compactMatch) or (not b.fromCompact and r.search:find(query, 1, true))) then
      local row = r
      if r.maps and r.maps[b.kind] and b.kind ~= r.map then
        row = NS.WikiItem.sourceAt(r, b.kind)
      end
      if heads and heads[r.priority] and (not head or head.priority ~= r.priority) then
        head = { dropHead = true, key = "head:" .. r.priority, priority = r.priority, name = heads[r.priority], count = 0 }
        headCount = headCount + 1
        out.rows[#out.rows+1] = head
      end
      if head then head.count = head.count + 1 end
      out.rows[#out.rows+1] = row
    end
  end
  out.headCount = headCount
  a.filtered = out
  return out
end

local function putText(page, x, y, w, text, colour)
  local fs = page:fs("small", colour or C().pgText)
  call(fs, "SetPoint", "TOPLEFT", page.content, "TOPLEFT", x, -y)
  call(fs, "SetWidth", w)
  call(fs, "SetText", text)
  return fs
end

local function dropPins(page, a, x, y, width)
  for _, pin in ipairs(a.pins or {}) do
    local bg = page:rect(C().pgLink, .12)
    call(bg, "SetPoint", "TOPLEFT", page.content, "TOPLEFT", x, -y)
    call(bg, "SetSize", width, 22)
    local progress = pin.have and (pin.have .. "/" .. (pin.need or "?")) or ("Need " .. (pin.need or "?"))
    local split = floor(width * .60)
    local y0 = y + 3
    page:linkRow(x + 4, y0, { label = "In your log · " .. progress, icon = { item = pin.item }, value = pin.name,
      link = { kind = "item", id = pin.item } }, "small", "small", split - 10)
    local _, q = page:linkOf(pin.title, "quest", pin.quest, "small")
    call(q, "SetPoint", "TOPLEFT", page.content, "TOPLEFT", x + split, -(y0 + 1))
    call(q, "SetWidth", width - split - 4)
    y = y + 25
  end
  return y
end

local function sourceMap(page, rec, x, y, width)
  local row, W = rec.selected, NS.Wiki
  local spec = NS.WikiMap.itemSource(row, W.picks().itemFloor)
  rec.sourceMap = spec
  local parts = { row.name }
  local level = row.side or W.levels(row.minLevel, row.maxLevel)
  if level then parts[#parts+1] = level end
  parts[#parts+1] = NS.WikiItem.sourceDetail(row)
  if spec and #spec.marks > 0 then
    parts[#parts+1] = #spec.marks == 1 and "1 location" or (#spec.marks .. " locations")
    if spec.extra then parts[#parts+1] = spec.extra .. " more off map" end
    parts[#parts+1] = row.coordinates
  elseif row.holder ~= "item" then parts[#parts+1] = "Position unknown" end
  y = page:noteLine(table.concat(parts, " · "), x, y, width)
  y = page:alsoFound(rec.data, x, y, width)
  -- (M1-191) the hand-in the player asked to see takes this map: on it when it is in the source's zone
  local turn = rec.data and rec.data.turnIn
  if turn then return page:turnInMap(turn, rec, spec, x, y, width) end
  if not spec then return y end
  y = page:sectionHead(row.zone, x, y + 4, width, nil, spec.link)
  if spec.options then
    y = y + page:picker({ name = "itemFloor", selected = spec.floor, options = spec.options,
      onPick = function(floor)
        if page.view.drops == rec and W.visit() == page.model.visit then
          W.pick("itemFloor", { key = row.key, map = row.map, floor = floor })
        end
      end }, x, y, width)
  end
  local h = min(floor(width * 2/3), max(180, page.h - page.headH - y - 20))
  return page:mapBlock({ map = spec, height = h }, x, y, width)
end

-- (M1-191) A line under a map that says what one colour of mark is: a square of that colour, then the words. The
-- words start a fixed step after the square (the square's own size is fixed), and wrap inside the column.
function P:mapKey(colour, text, x, y, width)
  local sq = self:rect(colour, 1)
  call(sq, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -(y + 3))
  call(sq, "SetSize", 7, 7)
  return self:noteLine(text, x + 14, y, width - 14), sq
end

-- (M1-191) "Show turn-in on map" (WikiItem.questBox: t = { quest, title, text, map, x, y, zone }): where the quest
-- is handed in, as a blue spot. In the zone of the source picked in the list it is drawn on that source's own
-- map, beside its gold marks; in any other zone (or with no source that has a map) the map shows the hand-in's
-- zone instead, until the player hides it or picks a source elsewhere. The key under the map names each colour.
function P:turnInMap(t, rec, spec, x, y, width)
  local row = rec.selected
  local same = isTable(spec) and spec.map ~= nil and spec.map == t.map
  if not same then
    spec = { zone = "m" .. tostring(t.map), map = t.map, marks = {}, link = { kind = "place", id = t.map },
      embed = { source = true, zoom = 1 } }
  end
  -- (review) A key square is the very colour of the mark it explains. The map paints from its own palette (the
  -- parchment's, whatever the page's is), so the hand-in's blue is handed to it as a COLOUR, the page's bright link
  -- blue with a dark edge that keeps it readable on the map's gold; and the source's key square takes the gold the
  -- map paints a source's marks with (WikiMap.thumb: the base palette's hubGold), not the page's own gold.
  local blue, gold = C().pgLink, K().C.hubGold
  spec.label, spec.x, spec.y, spec.spotInk, spec.spotEdge = "Turn-in", t.x, t.y, blue, K().C.wkWell
  local keys = (same and #spec.marks > 0) and 2 or 1
  rec.turnIn = { quest = t.quest, map = t.map, x = t.x, y = t.y, withSource = same or nil, spec = spec, keys = {},
    squares = {} }
  y = self:sectionHead(WP.safe(tostring(same and row.zone or t.zone)), x, y + 4, width, nil, spec.link)
  -- the key's lines are kept on the first screen with the map
  local h = min(floor(width * 2/3), max(180, self.h - self.headH - y - 20 - keys * 17))
  y = self:mapBlock({ map = spec, height = h }, x, y, width)
  rec.turnIn.slot = self.pools.slot[self.used.slot or 0]           -- the map's frame (WikiMap.thumbOf reads its marks)
  if keys == 2 then
    rec.turnIn.keys[1] = tostring(row.name)
    y, rec.turnIn.squares[1] = self:mapKey(gold, rec.turnIn.keys[1], x, y, width)
  end
  local words = tostring(t.title or "Quest") .. " " .. WP.GLYPHS.dot .. " " .. tostring(t.text or "Turn-in")
  rec.turnIn.keys[keys] = words
  y, rec.turnIn.squares[keys] = self:mapKey(blue, words, x, y, width)
  return y
end

function P:dropList(s, rec, x, y, width)
  local a, tables = s.acquisition, self.model.tables or {}
  self.model.tables = tables
  local b = tables[s.slotKey] or {}
  tables[s.slotKey] = b
  y = dropPins(self, a, x, y, width)
  local side = min(a.reverse and 188 or 151, max(s.profile and 118 or 127, floor(width * .24)))
  if a.zone then side = min(195, floor(width * .28)) end
  local start = y
  local filtered = dropRows(s, b)
  local list
  local cap = a.reverse and max(4, floor(self.h / 90)) or nil
  y, list = self:list(filtered, x + side + 6, y, width - side - 6, cap)
  self.view.lists[#self.view.lists+1] = list
  self.view.drops, rec.list = rec, list
  rec.data = a
  local function active()
    return self.view.drops == rec and (not self.model.visit or NS.Wiki.visit() == self.model.visit)
  end
  local function change()
    if a.reverse and rec.selected and rec.selected.belongs[b.kind]
      and (b.method == "all" or b.method == rec.selected.how) then
      b.index, b.id, b.offset, b.visible = 1, rec.selected.key, 0, true
    else b.index, b.id, b.offset, b.visible = nil, nil, 0, false end
    tables.focus = s.slotKey                      -- (M1-192) a filter chosen here takes the map from a gather table
    -- (M1-191) another zone or method of the list: the hand-in shown on the map is put away with the old choice,
    -- unless the list still lands in the hand-in's own zone (the rail is now on that zone, or the source picked is
    -- kept and is there): the same rule as a row pressed in the list
    local turn, kept = a.turnIn, b.visible and rec.selected or nil
    if turn and not (b.kind == turn.map or (isTable(kept) and kept.map == turn.map)) then
      NS.Wiki.pick("turnIn", false)
      return
    end
    self:Layout()
  end
  local rail = self.dropRail
  if not rail then
    rail = NS.WikiList.create(self.content, { look = list.look, midnight = self.view.midnight,
      footer = false, header = false, flush = true, rowRule = true, rowH = 22 })
    self.dropRail = rail
  end
  rec.rail = rail
  rail.opts = { header = false, footer = false, flush = true, rowRule = true, midnight = self.view.midnight,
    picked = function(g) return g.key == b.kind end,
    onRow = function(g)
      if active() and b.kind ~= g.key then b.kind, b.rail = g.key, rail.off; change() end
    end,
    wheel = function(l, delta)
      if l:Scroll(-delta * 3) then b.rail = l.off else self:Scroll(-delta * WP.SIZE.wheel) end
    end }
  -- (M1-236) the count 36 wide (38: "1,733" needs 34 with its padding): "Alterac Mountains" was newly cut by a pixel
  rail.cols = { { key = "name", min = 66, flex = 1 }, { key = "count", width = 36, kind = "number" } }
  rail:SetHeader(false)
  rail:SetRows(a.filters)
  call(rail.frame, "ClearAllPoints")
  call(rail.frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(start + list.controls))
  call(rail.frame, "Show")
  local h = max(22 * min(#a.filters, min(cap or 8, 8)), list.h)
  rail:Layout(side, h)
  rail:ScrollTo(b.rail or 0)
  local methodIndex = 1
  for i, v in ipairs(a.methods) do if v.key == b.method then methodIndex = i end end
  if not self.methodChoice then
    self.methodChoice = K().chip(self.content, "", function()
      local current = self.view.drops
      if current and current.cycle then current.cycle() end
    end)
  end
  rec.cycle = function()
    if active() and #a.methods > 2 then b.method = a.methods[methodIndex % #a.methods + 1].key; change() end
  end
  local label = a.methods[methodIndex].name
  if #a.methods == 2 then label = a.methods[2].name end
  K().setLabel(self.methodChoice, label .. (#a.methods > 2 and "  >" or ""))
  K().place(self.methodChoice, "TOPLEFT", self.content, "TOPLEFT", x, -start)
  call(self.methodChoice, "EnableMouse", #a.methods > 2)
  call(self.methodChoice, "Show")
  if not b.index and #list.rows > 0 then
    local first = 1
    while list.rows[first] and list.rows[first].dropHead do first = first + 1 end
    if list.rows[first] then
      b.index, b.id = first, list.rows[first].key
      list:paintRows()
    end
  end
  local selected = list:selected()
  rec.selected = selected and selected.row or list.rows[b.index or 1] or list.rows[1]
  local info = rec.selected and rec.selected.quests
  if info and info.scan then
    if not self.questScan or self.questScan.info ~= info then self.questScan = { info = info, step = info.scan() } end
  else self.questScan = nil end
  local bottom = max(y, start + list.controls + h + 4)
  -- (M1-192) while the gather table above is the map's selector this table marks no row and draws no map
  local gather = self.view.gather
  if gather and gather.drives and gather.selected then
    list.opts.picked = function() return false end
    list:paintRows()
    return self:alsoFound(a, x, bottom, width)
  end
  if a.reverse and rec.selected then return sourceMap(self, rec, x, bottom, width) end
  return self:alsoFound(a, x, bottom, width)
end

-- (M1-192) "Where to gather": the zones of a gathered material's nodes, and under the table the chosen zone's map
-- with its distinct recorded places. The table is this map's selector while the player's last choice was made here
-- (the model's tables.focus); a row chosen in the sources table under it takes the map there, as on every item page.
-- The zone chosen is the list's own bookmark and "nodes shown" a pick of the visit, so Back restores both. A click
-- on the map opens Candle's own map at the zone with the same places (the enlarged view).
WP.NODE_MAP_SMALL = 330        -- a gather map lower than this draws its marks at 5 px, not 7
function P:gatherList(s, rec, x, y, width)
  local g, W = s.gather, NS.Wiki
  local tables = self.model.tables or {}
  self.model.tables = tables
  local b = tables[s.slotKey] or {}
  tables[s.slotKey] = b
  local drives = tables.focus == nil or tables.focus == s.slotKey
  local list
  y, list = self:list(s, x, y, width, max(4, floor(self.h / 90)))
  self.view.lists[#self.view.lists + 1] = list
  rec.list = list
  local selected
  if drives then
    if not b.index and #list.rows > 0 then b.index, b.id = 1, list.rows[1].key end
    local p = list:selected()
    selected = p and p.row or (b.index and list.rows[b.index]) or list.rows[1]
    if selected and selected.key ~= b.id then selected = list.rows[1] end
    if selected and (b.id ~= selected.key or list.rows[b.index or 0] ~= selected) then
      for i, r in ipairs(list.rows) do if r == selected then b.index, b.id = i, r.key break end end
    end
  else
    list.opts.picked = function() return false end          -- the map is the other table's: no row marked here
  end
  local pick = W.picks().gatherNodes
  local on = not (selected and isTable(pick) and pick.map == selected.map and pick.on == false)
  -- (beside M1-191) "Show turn-in on map" while this table has the map: a hand-in in the zone chosen joins the
  -- nodes on their map; one in another zone takes the map to its own zone, until a zone or a source is chosen
  -- elsewhere, it is hidden, or the page is left. No row then offers to hide nodes: none is on the map.
  local turn = drives and selected and isTable(g.turnIn) and g.turnIn or nil
  local away = turn ~= nil and selected.map ~= turn.map
  -- the words of the Map column follow the choice: painted again when it changed without new rows
  g.drives, g.shownMap, g.shownOn = drives, (selected and not away) and selected.map or nil, on
  local state = tostring(drives) .. ":" .. tostring(g.shownMap) .. ":" .. tostring(on)
  if list.gatherState ~= state or list.gatherRows ~= list.src then
    list.gatherState, list.gatherRows = state, list.src
    list:resort()
  end
  list:paintRows()
  local view = { list = list, selected = selected, on = on, drives = drives, data = g }
  self.view.gather = view
  if not (drives and selected) then return y end
  -- the marks in the hub's own colour for the kind of node, so the enlarged view shows the same dots
  local inkKey = NS.HubPicks.INK[g.kind or ""]
  local spec = (not away) and NS.WikiMap.itemNodes(selected, on, W.picks().itemFloor, inkKey) or nil
  view.map = spec
  local note = "Recorded gathering locations"
  if g.profName then note = note .. " \194\183 " .. g.profName .. (selected.skillN and (" (" .. selected.skillN .. ")") or "") end
  y = self:noteLine(note, x, y, width)
  if turn and not (spec and spec.map == turn.map) then
    -- the hand-in's own zone, drawn as the sources' map draws it (the zone chosen stays marked in the table)
    y = self:turnInMap(turn, view, nil, x, y, width)
    view.map, rec.turnIn = view.turnIn.spec, view.turnIn
    return y + 4
  end
  if not spec then return y end
  local headY = y + 4
  y = self:sectionHead(selected.name, x, headY, width, nil, spec.link)
  local words = g.name .. " \194\183 " .. (not selected.count and "Position unknown" or not on and "Nodes hidden"
    or (NS.Wiki.num(selected.count) .. (selected.count == 1 and " node" or " nodes")))
  local fs = self:fs("small", C().pgDim)
  call(fs, "SetWidth", floor(width * 0.5))
  call(fs, "SetJustifyH", "RIGHT")
  call(fs, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + width, -(headY + 4))
  call(fs, "SetText", WP.safe(words))
  view.words = words
  if spec.options then
    y = y + self:picker({ name = "itemFloor", selected = spec.floor, options = spec.options,
      onPick = function(floor)
        if self.view.gather == view and W.visit() == self.model.visit then
          W.pick("itemFloor", { key = selected.source.key, map = selected.map, floor = floor })
        end
      end }, x, y, width)
  end
  local top = y
  -- the hand-in on the nodes' own map: the blue spot of P:turnInMap, with the same key under the map
  local keys = 0
  if turn then
    spec.label, spec.x, spec.y, spec.spotInk, spec.spotEdge = "Turn-in", turn.x, turn.y, C().pgLink, K().C.wkWell
    keys = #spec.marks > 0 and 2 or 1
    view.turnIn = { quest = turn.quest, map = turn.map, x = turn.x, y = turn.y, withSource = true, spec = spec,
      keys = {}, squares = {} }
    rec.turnIn = view.turnIn
  end
  -- (the key's lines are kept on the first screen with the map)
  local h = min(floor(width * 2/3), max(180, self.h - self.headH - y - 44 - keys * 17))
  -- a small map (the minimum window) takes a smaller mark, so a zone's many places do not run together
  if spec.embed then spec.embed.mark = h < WP.NODE_MAP_SMALL and 5 or nil end
  y = self:mapBlock({ map = spec, height = h }, x, y, width)
  if turn then view.turnIn.slot = self.pools.slot[self.used.slot or 0] end
  -- the enlarged view: a button of ours over the map (the small map of a sources page takes no click of its own)
  self.pools.nodeMap = self.pools.nodeMap or {}
  local big = self:take("nodeMap", function()
    local btn = CreateFrame("Button", nil, self.content)
    call(btn, "SetScript", "OnClick", function(me)
      if me.open then me.open() end
    end)
    call(btn, "SetScript", "OnEnter", function(me) pcall(K().tipShow, me, { "Enlarge " .. tostring(me.zone) .. " map" }) end)
    call(btn, "SetScript", "OnLeave", function() WP.tipHide() end)
    return btn
  end)
  local visit = self.model.visit
  big.zone = selected.name
  big.open = function()
    if self.view.gather ~= view or (visit and W.visit() ~= visit) then return false end
    return NS.WikiMap.showNodes(selected, g, on)
  end
  view.enlarge = big.open
  if spec.embed and spec.embed.canShow and spec.map and NS.WikiMap.canShowNodes() then
    call(big, "ClearAllPoints")
    call(big, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -top)
    call(big, "SetSize", width, max(1, y - top - 6))
    local okL, lv = call(self.content, "GetFrameLevel")
    if okL and type(lv) == "number" then call(big, "SetFrameLevel", lv + 12) end
    call(big, "Show")
    view.canEnlarge = true
  else
    call(big, "Hide")
  end
  -- under the map: how many places are drawn, and the same switch as the row's
  if selected.count then
    local n = #spec.marks
    local line = not on and "Locations hidden"
      or spec.extra and (NS.Wiki.num(n) .. " of " .. NS.Wiki.num(selected.count) .. " recorded locations shown")
      or (NS.Wiki.num(n) .. (n == 1 and " recorded location" or " recorded locations"))
    local left = self:fs("small", C().pgDim)
    call(left, "SetWidth", floor(width * 0.6))
    call(left, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(y + 2))
    call(left, "SetText", line)
    view.line = line
    local bottom = self:moreLink({ text = on and "Hide nodes" or "Show nodes", name = "gatherNodes",
      key = { map = selected.map, on = not on } }, x, y)
    local link = self.pools.more[self.used.more]
    call(link.fs, "ClearAllPoints")
    call(link.fs, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + width, -(y + 2))
    view.toggle = link.b
    y = bottom
  end
  if turn then
    -- a key square is the very colour of the mark it explains: the nodes' is the base palette's, as the map paints
    local shown = view.turnIn
    if keys == 2 then
      shown.keys[1] = tostring(g.name)
      y, shown.squares[1] = self:mapKey(K().C[inkKey or ""] or K().C.hubGold, shown.keys[1], x, y, width)
    end
    local text = tostring(turn.title or "Quest") .. " " .. WP.GLYPHS.dot .. " " .. tostring(turn.text or "Turn-in")
    shown.keys[keys] = text
    y, shown.squares[keys] = self:mapKey(C().pgLink, text, x, y, width)
  end
  return y + 4
end

function P:dropSummary(rec, x, y, width, hasTitle)
  local r = rec.selected
  if not r or rec.data.reverse or rec.data.instance then return y end
  local inner = width
  if not hasTitle then
    local head = self:sectionHead("Selected drop", x, y, width)
    inner = width - 8
    x, y = x + 4, head
    y = y + self:linkRow(x, y, { label = "", icon = { item = r.item }, value = r.name, link = r.link },
      "small", "pgFact", inner)
  end
  local function line(text)
    local fs = putText(self, x, y, inner, text, C().pgDim)
    call(fs, "SetWordWrap", true)
    y = y + heightOf(fs, "small", inner) + 4
  end
  line(r.type .. " · " .. r.method .. (r.conditions or ""))
  line(r.pool and "No individual chance" or ("Chance  " .. (NS.Wiki.pct(r.chance) or "Unknown")))
  local stats = {}
  if r.level then stats[#stats+1] = "Item level " .. r.level end
  if r.use and r.use > 1 then stats[#stats+1] = "Use level " .. r.use end
  if r.stack then stats[#stats+1] = "Stack " .. r.stack end
  if #stats > 0 then line(table.concat(stats, " · ")) end
  if r.sell and r.sell > 0 then line("Sell each  " .. NS.Wiki.money(r.sell)) end
  for i, name in ipairs(r.quests.names) do
    y = y + self:linkRow(x, y, { label = "Needed for", value = name,
      link = { kind = "quest", id = r.quests.ids[i] } }, "small", "small", inner)
  end
  return y + 10
end

-- The field and count are above the fixed heading. Keep the same EditBox
-- through layout, filtering and late data. Never assign it typing focus.
local function makeSearch(page, l)
  local eb = K().editBox(l.frame, "input", 220, 22, l.opts.midnight and C() or nil)
  if not eb then return end
  l.find = eb
  call(eb, "SetMaxLetters", 64)
  call(eb, "SetPoint", "BOTTOMLEFT", l.frame, "TOPLEFT", 0, 4)
  l.hint = K().text(eb, "small", l.opts.midnight and C().hubDim or K().C.dim)
  call(l.hint, "SetPoint", "LEFT", eb, "LEFT", 5, 0)
  l.count = K().text(l.frame, "small", l.pal.dim)
  call(l.count, "SetPoint", "BOTTOMRIGHT", l.frame, "TOPRIGHT", -4, 8)
  local function release()
    l.typing = false
    if l.keyTip then l:rowLeave() end
  end
  call(eb, "SetScript", "OnEditFocusGained", function()
    l.typing = true
    keepRole(page)
  end)
  call(eb, "SetScript", "OnEditFocusLost", release)
  call(eb, "SetScript", "OnEscapePressed", function() call(eb, "ClearFocus") end)
  call(eb, "SetScript", "OnTextChanged", function(_, user)
    if not user or not l.section or l.section.toolbar then return end
    keepRole(page)
    local ok, text = call(eb, "GetText")
    if not ok or type(text) ~= "string" then return end
    if page.model.gear then page.gearRail.query(text) return end
    local b = l.opts.bookmark
    if l.section.acquisition then
      b.rail = page.dropRail and page.dropRail.off
      dropQuery(l, text)
    else
      if l.section.clearPickOnFilter and text == (b.query or "") then return end
      b.query, b.index, b.id, b.offset, b.visible = text, nil, nil, 0, false
      -- Discard details and actions for the prior query without replacing this visit's edit box.
      if l.section.clearPickOnFilter and page.model.visit == NS.Wiki.visit() then
        l:ScrollTo(0)
        NS.Wiki.pick(l.section.clearPickOnFilter, nil)
        return
      end
    end
    page:Layout()
  end)
  local function move(_, key)
    if not l.typing or not l.section or l.section.toolbar then return end
    page:reveal(l)
    -- Selection in a profile changes its preview without following the link.
    l:navigate(key)
    if l.section.acquisition or l.section.gather then page:Layout()
    elseif l.section.profile then previewRow(page, l) end
  end
  call(eb, "SetScript", "OnKeyDown", function(me, key)
    if key == "HOME" or key == "END" or key == "PAGEUP" or key == "PAGEDOWN" then move(me, key) end
  end)
  call(eb, "SetScript", "OnArrowPressed", function(me, key)
    if key == "UP" or key == "DOWN" then move(me, key) end
  end)
  call(eb, "SetScript", "OnTabPressed", function(me) move(me, "DOWN") end)
  call(eb, "SetScript", "OnEnterPressed", function()
    if not l.typing or not l.section or l.section.toolbar then return end
    local p = l:selected() or l.rowPool[1]
    call(eb, "ClearFocus")
    if p and p.row then
      if l.section.acquisition or (l.section.profile and l.section.link) then l:linkPressed(p, "name", "LeftButton")
      else l:rowPressed(p, "LeftButton") end
    end
  end)
end

-- Let a nested list use its entire viewport, including when the section
-- starts below a map. Wheel past either end to continue through the page.
-- (M1-236) scrollPin: what the page last scrolled ITSELF to, and how ({ l = the list or door, d = pixels from its
-- top | bottom = true: its end at the view's end, door = true }). Such a scroll is a place of the layout, measured
-- in the letters of then: the first layout after the small face took late scrolls to the same thing again
-- (P:Layout). Any other scroll (the wheel, a caller's own number) forgets it (P:ScrollTo).
local function pinScroll(page, l, d, bottom)
  local v = page.view
  page.scrollPin = { l = l, d = d, bottom = bottom,
    door = v.doors ~= nil and v.doorFocus ~= nil and v.doors[v.doorFocus] == l }
end
function P:reveal(l)
  local top, bottom = l.top, l.top + l.h + l.controls
  local room = self.h - self.headH
  if top < self.scroll then
    self:ScrollTo(top)
    pinScroll(self, l, 0)
  elseif bottom > self.scroll + room then
    self:ScrollTo(bottom - room)
    pinScroll(self, l, nil, true)
  end
end

local function backTexture()
  local probe = rawget(_G, "GetInventorySlotInfo")
  if isFn(probe) then
    local ok, _, icon = pcall(probe, "BackSlot")
    if ok then return icon end
  end
end

-- Opt-in toolbar for lists filtered by their model. Keep fields alive while
-- their list repaints, even with no matches. Only an explicit Tab moves focus.
-- controls: edit {key,hint,width}, choice or tabs {key,options={{key,label}}},
-- button {key,label}. values[key] is the active value. change(key,value) updates
-- the page's picks. Only those picks and the usual list bookmark survive Back.
local function makeToolbar(page, l)
  local sk, ink = K(), C()
  local bar = { edits = {}, buttons = {}, hints = {}, order = {} }
  local frame = CreateFrame("Frame", nil, l.frame)
  call(frame, "SetPoint", "BOTTOMLEFT", l.frame, "TOPLEFT", 0, 0)
  local status = sk.text(frame, "small", ink.pgDim)
  local proxy = sk.editBox(frame, "input", 1, 1)
  call(proxy, "EnableMouse", false)
  call(proxy, "SetPoint", "TOPLEFT", frame, "TOPLEFT")
  call(proxy, "SetAlpha", 0)
  call(proxy, "SetMaxLetters", 1)
  local function active()
    return bar.model and page.model and page.model.visit == bar.visit
      and (not bar.visit or NS.Wiki.visit() == bar.visit)
  end
  local function change(key, value)
    if not active() then return end
    local b = l.opts.bookmark
    b.resetPosition = true -- consumed after Show saves the previous position
    if l.keyTip then l:rowLeave() end
    local ok, err = pcall(bar.model.change, key, value)
    if not ok then b.resetPosition = nil caught("a list filter", err) end
  end

  local function close()
    if bar.choice then
      NS.Window.popupClose(bar.menu.frame)
      bar.choice = nil
      bar.menu:SetRows({})
    end
  end
  local function open(entry)
    close()
    if not bar.menu then
      local menu = NS.WikiList.create(frame, { look = "hub", midnight = l.opts.midnight,
        header = false, footer = false, columns = { { key = "label", min = 100, flex = 1 } },
        picked = function(row) return bar.choice and row.key == bar.choice.value end,
        onRow = function(row)
          local chosen = bar.choice
          close()
          if chosen then change(chosen.def.key, row.key) end
        end })
      bar.menu = menu
      call(menu.frame, "Hide")
      call(sk.rect(menu.frame, ink.hubPanel, "BACKGROUND"), "SetAllPoints", menu.frame)
      sk.edge(menu.frame, ink.hubLine)
      call(menu.frame, "SetClampedToScreen", true)
    end
    local m, options = bar.menu, entry.def.options
    bar.choice = entry
    call(m.frame, "ClearAllPoints")
    call(m.frame, "SetPoint", "TOPLEFT", entry.widget, "BOTTOMLEFT", 0, -2)
    if not NS.Window.popup(m.frame, function() bar.choice = nil m:SetRows({}) end) then
      bar.choice = nil
      return false
    end
    m:SetRows(options)
    m:Layout(220, math.min(#options, 9) * m.rowH)
    m:ScrollTo(entry.index - 1)
    return true
  end

  local function activate(entry, mouse, delta)
    if not active() or not entry then return end
    local def = entry.def
    if def.kind == "choice" then
      if #def.options == 0 then return end
      if mouse and open(entry) then return end
      local i = (entry.index - 1 + (delta or 1)) % #def.options + 1
      change(def.key, def.options[i].key)
    else
      change(def.key, entry.value)
    end
  end
  local function highlight(entry)
    if bar.cursor then sk.edgeColour(sk.state[bar.cursor.widget].edge, ink.pgLine) end
    bar.cursor = entry
    if entry then sk.edgeColour(sk.state[entry.widget].edge, ink.pgGold) end
  end
  local function release()
    if bar.focus then call(bar.focus, "ClearFocus") end
    highlight(nil)
    bar.focus = nil
  end
  local function tab(box)
    if not active() or box ~= bar.focus then return end
    for i, entry in ipairs(bar.order) do
      if entry == bar.cursor or entry.widget == box then
        local nextEntry = bar.order[i % #bar.order + 1]
        if nextEntry.def.kind == "edit" then call(nextEntry.widget, "SetFocus")
        else call(proxy, "SetFocus") highlight(nextEntry) end
        return
      end
    end
  end
  local function keyboard(box)
    call(box, "SetScript", "OnTabPressed", tab)
    call(box, "SetScript", "OnEscapePressed", release)
    call(box, "SetScript", "OnEditFocusGained", function() bar.focus = box keepRole(page) end)
    call(box, "SetScript", "OnEditFocusLost", function()
      if box == proxy then highlight(nil) end
      if bar.focus == box then bar.focus = nil end
      if l.keyTip then l:rowLeave() end
    end)
    local function move(_, key)
      if not active() or box ~= bar.focus then return end
      if box == proxy then
        if key == "SPACE" then activate(bar.cursor)
        elseif bar.cursor and bar.cursor.def.kind == "choice" and (key == "UP" or key == "DOWN") then
          activate(bar.cursor, false, key == "UP" and -1 or 1)
        end
      elseif key == "UP" or key == "DOWN" or key == "PAGEUP" or key == "PAGEDOWN" or key == "HOME" or key == "END" then
        page:reveal(l)
        l:navigate(key)
        if l.section and l.section.profile then previewRow(page, l) end
      end
    end
    call(box, "SetScript", "OnArrowPressed", move)
    call(box, "SetScript", "OnKeyDown", function(me, key)
      if key ~= "UP" and key ~= "DOWN" then move(me, key) end
    end)
    call(box, "SetScript", "OnEnterPressed", function()
      if not active() or box ~= bar.focus then return end
      if box == proxy then activate(bar.cursor) return end
      local p = l:selected() or (l.section.profile and l.rowPool[1])
      release()
      if p and p.row then
        if l.section.profile and l.section.link then l:linkPressed(p, "name", "LeftButton")
        else l:rowPressed(p, "LeftButton") end
      end
    end)
  end
  keyboard(proxy)
  local function edit(key)
    local box = sk.editBox(frame, "input", 150, 22, l.opts.midnight and ink or nil)
    keyboard(box)
    local hint = sk.text(box, "small", ink.pgDim)
    call(hint, "SetPoint", "LEFT", box, "LEFT", 5, 0)
    call(box, "SetMaxLetters", 80)
    call(box, "SetScript", "OnTextChanged", function(me, user)
      if not user or not active() or bar.focus ~= me then return end
      local ok, text = call(me, "GetText")
      if ok then change(key, text) end
    end)
    bar.edits[key], bar.hints[key] = box, hint
    return box
  end
  local function button(i)
    local b = sk.chip(frame, "", function()
      if active() then release() activate(bar.entries[i], true) end
    end)
    local s = sk.state[b]
    call(s.fs, "ClearAllPoints")
    call(s.fs, "SetPoint", "CENTER", b, "CENTER")
    call(s.fs, "SetWordWrap", false)
    function s.paint()
      sk.fill(s.bg, s.on and ink.hubPanel or (s.hover and ink.hubWin or ink.pgPaper))
      sk.ink(s.fs, s.on and ink.pgGold or ink.pgLink)
      sk.edgeColour(s.edge, (bar.cursor and bar.cursor.widget == b) and ink.pgGold or ink.pgLine)
    end
    bar.buttons[i] = b
    return b
  end

  function bar.clear()
    close()
    release()
    bar.model, bar.entries, bar.order = nil, {}, {}
    call(frame, "Hide")
  end
  call(frame, "SetScript", "OnHide", function() close() release() end)
  function bar.layout(model, width)
    if bar.model ~= model then close() end
    bar.model, bar.visit, bar.entries, bar.order = model, page.model.visit, {}, {}
    local values, used, cursor = model.values or {}, {}, bar.cursor
    local x, y = 0, 0
    local function newline() if x > 0 then x, y = 0, y + 26 end end
    local function place(widget, w)
      w = min(w, width)
      if x + w > width then newline() end
      call(widget, "ClearAllPoints")
      call(widget, "SetPoint", "TOPLEFT", frame, "TOPLEFT", x, -y)
      call(widget, "SetSize", w, 22)
      call(widget, "Show")
      x = x + w + 4
    end
    local function add(def, option)
      local entry = { def = def, value = option and option.key or values[def.key] }
      bar.order[#bar.order + 1] = entry
      if def.kind == "edit" then
        local key = def.key
        local eb = bar.edits[key] or edit(key)
        used[key], entry.widget = true, eb
        if bar.focus ~= eb then call(eb, "SetText", tostring(values[key] or "")) end
        local _, text = call(eb, "GetText")
        call(bar.hints[key], "SetText", def.hint or "")
        call(bar.hints[key], text == "" and "Show" or "Hide")
        place(eb, def.width or 180)
      else
        local i = #bar.entries + 1
        local b = bar.buttons[i] or button(i)
        local s = sk.state[b]
        bar.entries[i], entry.widget = entry, b
        local label = option and option.label or def.label
        local selected = option and option.key == (values[def.key] or "")
        if def.kind == "choice" then
          entry.index = 1
          for j, o in ipairs(def.options) do if o.key == entry.value then entry.index = j end end
          label = ((def.options[entry.index] or {}).label or label or "") .. "  v"
          selected = entry.index > 1
        end
        if cursor and cursor.widget == b then highlight(entry) cursor = nil end
        call(s.fs, "SetWidth", 0)
        call(s.fs, "SetText", WP.safe(label or ""))
        local w = min(width, def.width or math.ceil(sk.textWidth(s.fs, "chip") + 16))
        call(s.fs, "SetWidth", max(1, w - 8))
        sk.setOn(b, selected == true)
        place(b, w)
      end
    end
    for _, def in ipairs(model.controls) do
      if def.kind == "tabs" then
        newline()
        for _, option in ipairs(def.options) do add(def, option) end
        newline()
      else add(def) end
    end
    if cursor then release() end
    for key, eb in pairs(bar.edits) do if not used[key] then call(eb, "Hide") end end
    for i = #bar.entries + 1, #bar.buttons do call(bar.buttons[i], "Hide") end
    if model.status then
      call(status, "SetWidth", 0)
      call(status, "SetText", WP.safe(model.status))
      place(status, math.ceil(sk.textWidth(status, "small") + 8))
    else call(status, "Hide") end
    newline()
    call(frame, "SetSize", width, y)
    call(frame, "Show")
    return y
  end
  return bar
end

-- (M1-204 review) A heading among the rows of an instance's Drops table: its words at the left, the count of its
-- rows at the right (the list's opts.wide). Not a choice (opts.inert).
local function dropHeadRow(parent, r, w, h, rec)
  if not rec.name then
    -- the picture's heading (places-a-drops.png): a tinted band across the whole row, the words in the accent ink,
    -- the count at the right. The band is on the row's own frame, over its stripe and hover: a heading does not
    -- light up as a choice does.
    rec.band = K().rect(parent, C().pgShade, "BACKGROUND", nil, A("pgShade"))
    call(rec.band, "SetAllPoints", parent)
    rec.name = K().text(parent, "pgSub", C().pgAccent or C().pgGold)
    rec.count = K().text(parent, "pgSub", C().pgDim)
    call(rec.count, "SetJustifyH", "RIGHT")
  end
  call(rec.name, "ClearAllPoints")
  call(rec.name, "SetPoint", "LEFT", parent, "LEFT", 5, 0)
  call(rec.name, "SetWidth", max(20, w - 76))
  call(rec.count, "ClearAllPoints")
  call(rec.count, "SetPoint", "RIGHT", parent, "RIGHT", -6, 0)
  call(rec.count, "SetWidth", 60)
  call(rec.name, "SetText", r.name)
  call(rec.count, "SetText", NS.WikiList.num(r.count))
end

function P:list(s, x, y, width, maxVisible)
  local WL = NS.WikiList
  if not (isTable(WL) and isFn(WL.create)) then
    local fs = self:fs("pgBody", C().pgDim)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(fs, "SetText", "The list widget (WikiList.lua) is not loaded.")
    return y + 18
  end
  local page = self
  -- Stable keys keep state with the correct section as other blocks load.
  local slot = s.slotKey or ((self.used.list or 0) + 1)
  self.used.list = (self.used.list or 0) + 1
  self.optsOf = self.optsOf or {}
  local opts = self.optsOf[slot]
  if not opts then
    local function active()
      return page.optsOf and page.optsOf[slot] == opts and
        (not page.model.visit or NS.Wiki.visit() == page.model.visit)
    end
    opts = { look = (self.view.midnight or self.model.questIndex) and "hub" or "parchment", midnight = self.view.midnight,
      footer = false, flush = true, rowRule = self.view.midnight,
      wide = function(row) return row.dropHead and dropHeadRow or nil end,
      inert = function(row) return isTable(row) and row.dropHead == true end,
      -- a table with headings (the instance Drops table) gets them back on the third click of one title
      sortBack = function()
        local a = isTable(opts.section) and opts.section.acquisition
        return isTable(a) and isTable(a.heads)
      end,
      wheel = function(l, delta)
        local d = -(tonumber(delta) or 0)
        if l:Scroll(d * min(WL.WHEEL_ROWS, max(1, #l.view.rows))) then page:reveal(l)
        else page:Scroll(d * WP.SIZE.wheel) end
      end,
      onCell = function(row, key)
        if not active() or row.dropHead then return end
        local sec = opts.section
        if sec and sec.open then return sec.open(row.id) end
        if not (sec and isFn(sec.link)) then return end
        local ok, l = pcall(sec.link, row, key)
        -- { pick = name, key = k }: a choice of the page (Wiki.pick), not a page (M1-049: a trainer's "lessons")
        if ok and isTable(l) and l.pick ~= nil and isTable(NS.Wiki) and isFn(NS.Wiki.pick) then
          if isTable(l.with) and isFn(NS.Wiki.pickSet) then
            -- (M1-192 beside M1-191) a second choice made by the same press, in the same build
            local set = { [l.pick] = l.key }
            for name, choice in pairs(l.with) do set[name] = choice end
            NS.Wiki.pickSet(set)
          else
            NS.Wiki.pick(l.pick, l.key)
          end
          -- A trainer's lessons can start well below the clicked row. Bring
          -- the requested heading into view only on this explicit action.
          if l.reveal then
            for _, list in ipairs(page.view.lists) do
              if list.section.key == l.reveal then
                page:ScrollTo(list.top - WP.SIZE.secHead - 8)
                pinScroll(page, list, -(WP.SIZE.secHead + 8))
                break
              end
            end
          end
        elseif ok and isTable(l) and l.dropSource and sec.acquisition then
          -- Keep the clicked row's compound identity, query and method.
          -- restoreList relocates it when the source narrows the results.
          for i, filter in ipairs(sec.acquisition.filters) do
            if filter.key == l.dropSource then
              local b = opts.bookmark
              b.kind, b.rail, b.visible = filter.key, i - 1, true
              page:Layout()
              break
            end
          end
        elseif ok and isTable(l) and (l.kind or l[1]) then
          -- (M1-204 review) a drop row's item opens on that row's own source (l.source; Wiki.from)
          local from = isTable(l.source) and isTable(NS.Wiki) and isFn(NS.Wiki.from) and NS.Wiki.from or nil
          -- the source is withdrawn whatever the move does: a move that fails before Wiki.open must not leave it
          -- for the next item opened from somewhere else (review round 2). The failure itself is still reported.
          if from then from(l.source) end
          local okOpen, errOpen = pcall(WP.openLink, l.kind or l[1], l.id ~= nil and l.id or l[2],
            l.variant ~= nil and l.variant or l[3], l.tab)
          if from then from(nil) end
          if not okOpen then error(errOpen, 0) end
        elseif sec.acquisition and sec.acquisition.reverse then
          page:Layout() -- an object may have positions but no page of its own
        end
      end,
      onRow = function(row)
        if not active() then return end
        local sec = opts.section
        -- A source row (M1-188) or a drop row selects it in place; a dungeon's
        -- drop list (M1-202) still opens the row.
        if sec and sec.acquisition and not sec.acquisition.instance then
          -- (M1-191) a source picked in another zone takes the map back from the hand-in shown on it
          local turn = sec.acquisition.turnIn
          if turn and isTable(row) and row.map ~= turn.map then NS.Wiki.pick("turnIn", false) return end
          page:Layout() return
        end
        if sec and sec.profile then previewRow(page, page.keyed[slot])
        else opts.onCell(row) end
      end,
      tip = function(row)
        local sec = opts.section
        if not (sec and isFn(sec.tip)) then return nil end
        local ok, l = pcall(sec.tip, row)
        return ok and l or nil
      end,
      itemOf = function(row, key)
        local sec = opts.section
        -- A cell can name another item (recipe vs output) or a different subject entirely.
        if sec and isFn(sec.link) then
          local ok, l = pcall(sec.link, row, key)
          if ok and isTable(l) and (l.kind or l[1]) == "item" then
            local id, variant = tonumber(l.id or l[2]), l.variant or l[3]
            return id, l.questReward == true and variant == nil, itemVariant(id, variant)
          end
          if key then return nil end
        end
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
  local index, gear = self.model.questIndex, self.model.gear
  local tables = self.model.tables or {}
  self.model.tables = tables
  local bookmark = index and index.bookmark or tables[slot] or {}
  if bookmark.resetPosition then
    bookmark.resetPosition, bookmark.index, bookmark.id, bookmark.offset, bookmark.visible = nil, nil, nil, 0, false
  end
  -- A name-only place enters its parent's list on that row. A later visit
  -- through Back, a filter or a sort should keep the player's own choice.
  if not tables[slot] and s.initialId then
    for i, row in ipairs(s.rows) do
      if WL.identity(s, row) == s.initialId then
        bookmark.index, bookmark.id, bookmark.visible = i, s.initialId, true
        break
      end
    end
  end
  tables[slot] = bookmark
  opts.bookmark = bookmark
  opts.rememberOffset = s.roster ~= nil or gear ~= nil or (s.profile and not s.acquisition)
  if not gear then
    opts.onSort = (s.acquisition or s.profile) and function()
      keepRole(page)
      local p = page.view.profile
      if p and p.key == "Sells" and p.selected then
        local l = page.keyed[slot]
        for i, row in ipairs(l.rows) do
          if row.item == p.selected.item then
            l:choose(i)
            l:ScrollTo(max(0, i - l.visible))
            break
          end
        end
      end
      page:Layout()
    end or nil
  end
  local selectedEncounter = s.roster and s.roster.selected
  opts.choose = function()
    tables.focus = slot
    keepRole(page)
  end
  opts.picked = function(row, i)
    if index then return bookmark.id ~= nil and row.id == bookmark.id end
    if opts.section and opts.section.profile and not opts.section.acquisition and not bookmark.index then return i == 1 end
    if selectedEncounter and not bookmark.index then return row.id == selectedEncounter end
    return i == bookmark.index and (not bookmark.id or WL.identity(opts.section, row) == bookmark.id)
  end
  -- with no row: the loading line while the block is gathered, else the caller's words, else "no data yet" (M1-039)
  local empty = s.empty
  if s.loading then empty = WP.loading() elseif empty == nil then empty = WP.nodata() end
  if #s.rows == 0 then
    if s.loading then self.view.loading = (self.view.loading or 0) + 1
    elseif s.empty == nil then self.view.nodata = self.view.nodata + 1 end
  end
  opts.section, opts.columns, opts.empty = s, WP.columns(s.columns), empty
  local list = self:listFor(slot, function()
    local l = WL.create(self.content, opts)
    call(l.frame, "SetScript", "OnHide", function()
      if l.hoverP then l:rowLeave() end
      if l.typing then call(l.find, "ClearFocus") end
      l.drag = false
    end)
    return l
  end, opts.look)
  local fresh = list.opts ~= opts
  if fresh then
    if list.hoverP then list:rowLeave() end
    if list.typing then call(list.find, "ClearFocus") end
  end
  if s.profile and s.key == "Locations" and not bookmark.index and not bookmark.query and not bookmark.sort then
    bookmark.index = page.view.profile.point
    bookmark.id, bookmark.visible = s.rows[bookmark.index].id, true
  end
  -- A refresh can replace the default field with a toolbar on the same
  -- section. Its rows are already filtered. Keep the default query dormant.
  local query = not s.toolbar and bookmark.query or nil
  local changed = fresh or list.section ~= s or (not gear and list.query ~= query)
  list.opts, list.cols = opts, opts.columns
  list.top = y
  local compact = self.model.encounter and not s.itemOf
    or self.model.fieldGuide and #s.rows <= 4 and not list.typing and not bookmark.query
  local search = not index and not compact and not s.toolbar
    and (gear or s.roster or #s.rows > 0 or s.kindKey or s.filterHint or bookmark.query ~= nil or list.typing)
  if search and not list.find then makeSearch(page, list) end
  if list.find then
    if gear then
      self.gearRail = self.gearRail or NS.Filters.gearFinder(self.content, C(), backTexture())
      self.gearRail.layout(gear, list, x, y, width)
    elseif search then
      call(list.find, "ClearAllPoints")
      call(list.find, "SetPoint", "BOTTOMLEFT", list.frame, "TOPLEFT", 0, 4)
      call(list.find, "SetHeight", 22)
      if not list.typing and changed then call(list.find, "SetText", bookmark.query or "") end
      call(list.hint, (bookmark.query or "") == "" and "Show" or "Hide")
      local prompt = s.profile and ({ Locations = "Find locations", Teaches = "Find lessons", Sells = "Find goods",
        Quests = "Find quests", Abilities = "Find abilities", Drops = "Find drops" })[s.key]
      call(list.hint, "SetText", s.roster and "Fight, spell or gear"
        or s.acquisition and (s.acquisition.instance and "Find item or source" or s.acquisition.reverse and (s.acquisition.hint or "Find a source") or "Find drops") or prompt or s.filterHint or "Filter rows")
      call(list.find, "SetWidth", s.roster and (width - 72) or min(270, floor(width * 0.6)))
    end
    call(list.find, search and "Show" or "Hide")
    call(list.count, search and not gear and "Show" or "Hide")
  end
  list.rowH = gear and 30 or s.profile and 22 or WL.SIZE.rowH
  list.controls = gear and self.gearRail.height or search and list.find and 26 or 0
  if list.toolbar and (fresh or not s.toolbar) then list.toolbar.clear() end
  if s.toolbar then
    list.toolbar = list.toolbar or makeToolbar(page, list)
    list.controls = list.toolbar.layout(s.toolbar, width)
  end
  y = y + list.controls
  call(list.frame, "ClearAllPoints")
  call(list.frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(list.frame, "Show")
  list:SetHeader(not s.roster and not compact and (#s.rows > 0 or s.kindKey ~= nil))
  if changed then
    if gear then
      -- GearSources already searched and sorted over every acquisition in slices.
      list.section, list.query, list.filter = s, gear.picks.query, nil
      list.sortKey, list.desc = gear.picks.sort or "itemLevel", not gear.picks.asc
      opts.sortRows, opts.onSort = function(rows) return rows end, self.gearRail.sort
      list:SetRows(s.rows)
    else
      list.sortKey, list.desc = bookmark.sort, bookmark.desc or false
      startFilter(list, s, query)
    end
  end
  if list.filter or (s.roster and s.roster.work and #list.rows == 0 and bookmark.query) then opts.empty = "Filtering..."
  elseif #list.rows == 0 and #s.rows > 0 then opts.empty = "No matching rows." end
  if search and not gear then showCount(list) end
  -- Use the remaining page height, or a new viewport for a section
  -- starting below the fold. Only allocate complete, readable rows.
  local room = self.h - self.headH - list.controls - list.headH - 28
  local available = room - list.top
  if gear then available = self.h - self.headH - y - list.headH - 28
  elseif available < 4 * list.rowH then available = room end
  local total = s.kindKey and s.acquisition.total or #s.rows
  local n = max(1, min(maxVisible or s.maxVisible or total, total, floor(available / list.rowH)))
  -- A wrapped list can need the whole viewport even with fewer records
  -- than the default single-line capacity.
  if not maxVisible and not s.maxVisible and total > 0 then
    for _, c in ipairs(s.columns) do
      if c.wrap then n = max(1, floor(available / list.rowH)) break end
    end
  end
  if s.roster then n = max(1, min(#list.rows, floor(self.h * 0.36 / list.rowH))) end
  if s.mapHeight then n = max(1, min(#s.rows, floor((s.mapHeight - list.headH - list.controls) / list.rowH))) end
  local h = list:Layout(width, self.indexHeight or (list.headH + n * list.rowH))
  if index and self.indexRail then self.indexRail.results = list end
  if changed then
    if s.roster and bookmark.offset == nil then
      for i, row in ipairs(list.rows) do
        if row.id == s.roster.selected then bookmark.offset = max(0, i - n) break end
      end
    end
    restoreList(list)
  end
  return y + h + 4, list
end

-- A list is kept by key across repaints. A list no key asks for this paint
-- goes back to the free ones (P:freeLists, at the end of a paint) and is taken again by another key
function P:listFor(key, make, look)
  self.keyed = self.keyed or {}
  self.spare = self.spare or {}
  self.keysUsed = self.keysUsed or {}
  local l = self.keyed[key]
  if not l then
    for i = #self.spare, 1, -1 do
      if self.spare[i].look == look then l = table.remove(self.spare, i) break end
    end
    l = l or make()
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
      if l.toolbar then l.toolbar.clear() end
      -- let go of its rows (a landing list's 25,000 must not stay alive in a spare list: should-fix 6)
      if isFn(l.SetRows) then pcall(l.SetRows, l, {}) end
      l.section, l.filter = nil, nil
      if isTable(l.opts) then l.opts.section = nil end
      if self.optsOf then self.optsOf[key] = nil end
      self.spare[#self.spare + 1] = l
    end
  end
  self.keysUsed = {}
end

-- Give each independently scrolling group its own sticky, sortable header.
function P:groupedList(s, x, y, width, rec)
  rec.groups = {}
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
      gs = { rows = g.rows, columns = s.columns, link = s.link, tip = s.tip, itemOf = s.itemOf,
        spellOf = s.spellOf,
        empty = s.empty,
        rowKey = s.rowKey, slotKey = "g:" .. tostring(s.slotKey or s.title) .. "/" .. tostring(g.key or g.title or i) }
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

-- A section choice, such as including unlisted factions: Wiki.pick(name, key)
function P:moreLink(more, x, y)
  local Sk = K()
  local m = self:take("more", function()
    local r = {}
    r.b, r.fs = Sk.link(self.content, "pgFact", C().pgLink, function()
      local cur = r.more
      local W = NS.Wiki
      if cur and isTable(W) and isFn(W.pick) then W.pick(cur.name, cur.key, cur.tab) end
    end)
    return r
  end)
  m.more = more
  call(m.fs, "ClearAllPoints")
  call(m.fs, "SetWidth", 0)
  call(m.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 4, -(y + 2))
  call(m.fs, "SetText", WP.safe(more.text))
  Sk.ink(m.fs, more.active and C().pgGold or C().pgLink)
  call(m.b, "Show")
  call(m.fs, "Show")
  self.view.more = self.view.more or {}
  self.view.more[#self.view.more + 1] = { text = more.text, name = more.name, key = more.key, button = m.b }
  return y + heightOf(m.fs, "pgFact") + 8
end

-- a tab bar (a page's tabs, in the body or in the header): each tab a label and its count, anchored to the one before
-- (never an estimated width); the chosen one in title ink with a gilt underline; a hairline under them all.
-- -> the height used
-- A template can exist but have no artwork, or have trim taller than a 26-unit tab.
-- Only probe Candle-owned buttons. The fallback keeps the same click and measured label.
local function raisedTab(parent)
  local Sk, Z, ink = K(), WP.SIZE, C()
  local r = {}
  local function selectTab()
    if r.key ~= nil and NS.Wiki and isFn(NS.Wiki.setTab) then NS.Wiki.setTab(r.key) end
  end
  local template = "PanelTabButtonTemplate"
  if Sk.template(template, "Button") then
    local made, b = pcall(CreateFrame, "Button", nil, parent, template)
    if made and isTable(b) then
      call(b, "Hide")
      local _, h = call(b, "GetHeight")
      local _, art = call(b, "GetNormalTexture")
      local _, fs = call(b, "GetFontString")
      if type(h) == "number" and h > 0 and h <= Z.tabH and isTable(art) and isTable(fs)
          and Sk.font(fs, "pgFact") and call(b, "SetScript", "OnClick", selectTab) then
        r.b, r.fs = b, fs
      end
    end
  end
  if not r.b then
    r.b = Sk.button(parent, "", selectTab)
    local s = Sk.state[r.b]
    r.fs = s.fs
    Sk.font(r.fs, "pgFact")
    function s.paint()
      Sk.fill(s.bg, (s.hover or r.cur) and ink.hubWin or ink.hubPanel)
      Sk.edgeColour(s.edge, (s.hover or r.cur) and ink.hubLine or ink.hubLine2)
      Sk.ink(r.fs, r.cur and ink.pgGold or ink.pgText)
    end
    r.paint = s.paint
  end
  call(r.b, "ClearAllPoints")
  call(r.fs, "ClearAllPoints")
  call(r.fs, "SetPoint", "CENTER", r.b, "CENTER")
  call(r.fs, "SetJustifyH", "CENTER")
  call(r.fs, "SetWordWrap", false)
  r.under = Sk.rect(r.b, ink.pgGold, "OVERLAY")
  call(r.under, "SetPoint", "BOTTOMLEFT", r.b, "BOTTOMLEFT", 1, 0)
  call(r.under, "SetPoint", "BOTTOMRIGHT", r.b, "BOTTOMRIGHT", -1, 0)
  call(r.under, "SetHeight", 2)
  return r
end

local function raisedTabs(page, parent, pool, tabs, x, y, width)
  local Sk, h, dx, dy = K(), WP.SIZE.tabH, 0, 0
  for i,t in ipairs(tabs) do
    local tb = page:take(pool, function() return raisedTab(parent) end)
    tb.key, tb.cur = t.key, t.cur
    call(tb.fs, "SetWidth", 0)
    call(tb.fs, "SetText", WP.safe(t.label) .. (t.count and "  " .. t.count or ""))
    local natural, how = Sk.textWidth(tb.fs, "pgFact")
    local w = min(width, how == "client" and math.ceil(natural) + 22 or max(90, floor(width / #tabs) - 4))
    if dx > 0 and dx + w > width then dx, dy = 0, dy + h end
    call(tb.b, "ClearAllPoints")
    call(tb.b, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x + dx, -(y + dy))
    call(tb.b, "SetSize", w, h - 1)
    call(tb.fs, "SetWidth", max(1, w - 12))
    if tb.paint then tb.paint() else Sk.ink(tb.fs, t.cur and C().pgGold or C().pgText) end
    call(tb.under, t.cur and "Show" or "Hide")
    call(tb.b, "Show")
    call(tb.fs, "Show")
    page.view.tabs[i] = { key = t.key, label = t.label, count = t.count, cur = t.cur, button = tb.b,
      x = dx, y = dy, width = w }
    dx = dx + w + 4
  end
  return dy + h
end

function P:tabBar(parent, pool, tabs, x, y, width)
  if self.view.midnight then return raisedTabs(self, parent, pool, tabs, x, y, width) end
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
function P:picker(p, x, y, width)
  local Sk, Z = K(), WP.SIZE
  local rec = { name = p.name, selected = p.selected, options = {} }
  local prev, gap, used, height = nil, 14, 0, 0
  if p.label then
    local lab = self:fs("pgLabel", C().pgDim)
    call(lab, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -(y + 6))
    call(lab, "SetText", WP.safe(p.label):upper())
    if width then used = Sk.textWidth(lab, "pgLabel") + 10 end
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
    call(pk.fs, "SetText", WP.safe(opt.label))
    if width then
      local len = Sk.textWidth(pk.fs, "pgFact") + 15
      if used > 0 and used + len > width then
        height, y, used, prev = height + Z.pickH + 4, y + Z.pickH + 4, 0, nil
      end
      used = used + len
    end
    call(pk.fs, "ClearAllPoints")
    if prev then call(pk.fs, "SetPoint", "LEFT", prev, "RIGHT", gap, 0)
    else call(pk.fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 7, -(y + 4)) end
    Sk.ink(pk.fs, on and C().pgOnAccent or C().pgText)
    Sk.fill(pk.bg, on and C().pgGold or C().pgCard, on and 1 or A("pgCard"))
    call(pk.b, "Show")
    call(pk.fs, "Show")
    prev, gap = pk.fs, 15
    rec.options[#rec.options + 1] = { key = opt.key, label = opt.label, on = on, button = pk.b }
  end
  self.view.pickers[#self.view.pickers + 1] = rec
  return height + Z.pickH + 8, used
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

-- Classes and races. Choices and page buttons are pooled separately so the
-- button under a pointer never becomes a different kind of action on refresh.
local function characterIcon(page)
  local Sk = K()
  local b = CreateFrame("Button", nil, page.content)
  local box = { name = Sk.text(b, "pgBody", C().pgText), icon = b:CreateTexture(nil, "ARTWORK"),
    edge = Sk.edge(b, C().pgGold), bg = Sk.rect(b, C().pgGold, "BACKGROUND"),
    cross = Sk.text(b, "pgHead", C().pgFaint), tick = Sk.tick(b, 15).frame }
  b.choice = box
  call(box.bg, "SetAllPoints", b)
  call(box.icon, "SetPoint", "TOP", b, "TOP", 0, -5)
  call(box.name, "SetPoint", "TOP", box.icon, "BOTTOM", 0, -3)
  call(box.name, "SetWordWrap", true)
  call(box.name, "SetJustifyH", "CENTER")
  call(box.tick, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", -3, -4)
  call(box.cross, "SetPoint", "TOPRIGHT", b, "TOPRIGHT", -6, -3)
  call(box.cross, "SetText", "x")
  local light = Sk.rect(b, C().pgLink, "HIGHLIGHT", 0, 0.12)
  call(light, "SetAllPoints", b)
  call(b, "SetScript", "OnEnter", function()
    if box.opt then box.hover = true Sk.tipShow(b, { box.opt.tip }) end
  end)
  call(b, "SetScript", "OnLeave", function() box.hover = false Sk.tipHide() end)
  call(b, "SetScript", "OnHide", function()
    if box.hover then box.hover = false Sk.tipHide() end
  end)
  call(b, "SetScript", "OnClick", function()
    local link = box.opt and box.opt.link
    if link and page.model and box.visit == NS.Wiki.visit() then
      Sk.tipHide()
      NS.Wiki.pick(link.pick, link.key)
    end
  end)
  return b
end

function P:characters(s, x, y, width)
  local Sk, ink = K(), C()
  self.pools.charIcon = self.pools.charIcon or {}
  self.pools.charAction = self.pools.charAction or {}
  local view = { race = {}, class = {}, stacked = width < 830 }
  self.view.characters = view
  local function panel(left, top, w, h, colour)
    local bg = self:rect(colour, A("pgCard"))
    call(bg, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", left, -top)
    call(bg, "SetSize", w, h)
  end
  local function label(text, left, top, w, role, colour)
    local fs = self:fs(role or "pgBody", colour or ink.pgText)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", left, -top)
    call(fs, "SetWidth", w)
    call(fs, "SetText", WP.safe(text))
    return fs
  end
  local function action(text, right, top, link)
    local b = self:take("charAction", function()
      return Sk.button(self.content, "", function(me)
        if not self.model or me.visit ~= NS.Wiki.visit() then return end
        if me.dest then
          if midnight() then NS.Hub.go(me.dest.kind, me.dest.id)
          else WP.openLink(me.dest.kind, me.dest.id) end
        else NS.Wiki.pick("pair", nil) end
      end)
    end)
    b.dest, b.visit = link or false, self.model.visit
    local style = Sk.state[b]
    if self.view.midnight then
      function style.paint()
        Sk.fill(style.bg, style.hover and ink.hubWin or ink.hubPanel2)
        Sk.edgeColour(style.edge, style.hover and ink.pgGold or ink.hubLine)
        Sk.ink(style.fs, style.hover and ink.pgGold or ink.pgText)
      end
      style.paint()
    end
    Sk.setLabel(b, text)
    Sk.place(b, "TOPRIGHT", self.content, "TOPLEFT", right, -top)
    call(b, "Show")
    return b
  end
  local function row(side, buttons)
    local race = side == s.race
    local size = view.stacked and 29 or 39
    local pitch = size + (race and 49 or 30)
    local room = width - 78
    local n = #side.options
    local rows = math.ceil(n / max(1, floor(room / (race and 91 or 69))))
    local cols = math.ceil(n / rows)
    local w = floor(room / cols)
    panel(x, y, width, pitch * rows + 4, ink.pgCard)
    label(side.label, x + 8, y + 14, 68, "pgHead", ink.pgGold)
    label(side.available .. " of " .. n, x + 8, y + 34, 68, "pgSub", ink.pgDim)
    for i, opt in ipairs(side.options) do
      local b = self:take("charIcon", function() return characterIcon(self) end)
      local box = b.choice
      box.opt, box.visit = opt, self.model.visit
      buttons[opt.id] = b
      call(b, "ClearAllPoints")
      call(b, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 76 + (i-1) % cols * w, -(y + 2 + floor((i-1) / cols) * pitch))
      call(b, "SetSize", w - 3, pitch - 2)
      call(box.icon, "SetSize", size, size)
      WP.paintIcon(box.icon, opt.icon)
      call(box.icon, "SetDesaturated", not opt.link)
      call(box.icon, "SetAlpha", opt.link and 1 or 0.35)
      call(box.name, "SetText", opt.name)
      call(box.name, "SetWidth", w - 6)
      Sk.ink(box.name, opt.selected and ink.pgGold or opt.link and ink.pgText or ink.pgFaint)
      Sk.fill(box.bg, ink.pgGold, opt.selected and 0.13 or 0)
      Sk.edgeColour(box.edge, ink.pgGold, opt.selected and 1 or 0)
      call(box.tick, opt.selected and "Show" or "Hide")
      call(box.cross, opt.link and "Hide" or "Show")
      call(b, "Show")
    end
    y = y + pitch * rows + 5
  end
  row(s.race, view.race)
  row(s.class, view.class)
  label(s.summary, x + 5, y + 10, width - 130, "pgHead", ink.pgGold)
  view.clear = action("Clear both", x + width - 4, y + 4)
  y = y + 38
  local w = view.stacked and width or floor((width - 14) / 2)
  local function preview(side, controls, left, top)
    local h = side.open and 49 or 32
    panel(left, top, w, h, ink.pgShade)
    local b
    if side.open then
      b = action("Open " .. side.open.kind .. " page", left + w - 9, top + 10, side.open)
      controls.open = b
    end
    local inset = 9
    if side.icon then
      local sq = self:iconOf(side.icon, 34)
      call(sq, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", left + 8, -(top + 7))
      inset = 50
    end
    local title = label(side.title, left + inset, top + 7, w - inset - 9, "pgHead", ink.pgGold)
    if b then
      call(title, "SetWidth", 0)
      call(title, "SetPoint", "TOPRIGHT", b, "TOPLEFT", -8, 3)
      local sub = label(side.sub, left + inset, top + 26, w - inset - 9, "pgSub", ink.pgDim)
      call(sub, "SetWidth", 0)
      call(sub, "SetPoint", "TOPRIGHT", b, "TOPLEFT", -8, -16)
    end
    top = top + h + 6
    if side.facts then
      local dx = floor((w - 12) / #side.facts)
      for i, fact in ipairs(side.facts) do
        local fx = left + 8 + (i-1) * dx
        label(fact.label, fx, top, dx - 5, "pgSub", ink.pgDim)
        label(fact.value, fx, top + 16, dx - 5)
      end
      label(side.heading, left + 2, top + 43, w - 4, "pgBody", ink.pgGold)
      top = top + 65
    end
    local bottom, list = self:list(side.list, left, top, w, view.stacked and 6 or nil)
    self.view.lists[#self.view.lists + 1] = list
    return bottom
  end
  local bottom = preview(s.race, view.race, x, y)
  if view.stacked then return preview(s.class, view.class, x, bottom + 10) end
  return max(bottom, preview(s.class, view.class, x + w + 14, y))
end

-- The home page's picture doors (M1-050; the prototype's Home A, homeA in compendium.html): three a row, each a
-- picture filling the door (the game's loading screen, cropped to the door: `focus` is where the crop sits, 0 top ..
-- 1 bottom; or rows of the game's icons near its top on a dark ground), and over its lower part a dark band with a
-- 44 icon badge, the title (pgTitle, light) beside it and the line under the title; the count (M1-050's own addition,
-- the prototype has none) faint at the band's right top. The whole door is one button: its section's landing. Every
-- text anchored to the badge, the door or the text above it (never an estimated width).
-- foot: the room under the badge (the line's second row wraps into it)
WP.DOORS = { cols = 3, gap = 12, badge = 44, icon = 34, ratio = 0.62, band = 76, foot = 28 }
local BOOK_DOORS = { gap = 12, badge = 34, ratio = 0.56, band = 60, foot = 18 }

-- Only the focused, empty Book search hands keys to the grid. Keep the
-- identity during a late count or resize, never a recycled button.
function P:doorKey(key)
  local v = self.view
  local doors = v and v.doors
  if not doors or #doors == 0 then return false end
  local i = v.doorFocus
  if key == "ENTER" then
    if not i then return false end
    local kind = doors[i].kind
    self:doorKey("CLEAR")
    WP.openLink(kind)
    return true
  end
  local at
  if key == "HOME" or key == "PAGEUP" then at = 1
  elseif key == "END" or key == "PAGEDOWN" then at = #doors
  elseif key == "TAB" then at = (i or 0) % #doors + 1
  elseif key == "RIGHT" then at = min(#doors, (i or 0) + 1)
  elseif key == "LEFT" then at = i and max(1, i - 1) or #doors
  elseif key == "DOWN" then at = i and min(#doors, i + v.doorColumns) or 1
  elseif key == "UP" then at = i and max(1, i - v.doorColumns) or #doors
  elseif key ~= "CLEAR" then return false end
  if i then K().fill(doors[i].edge, C().pgLine) end
  v.doorFocus, self.doorKind = at, at and doors[at].kind
  if at then
    K().fill(doors[at].edge, C().hubGold)
    self:reveal(doors[at])
  end
  return true
end

function P:doors(s, x, y, width)
  local book = self.view.midnight
  local D = book and BOOK_DOORS or WP.DOORS
  local cols = D.cols or min(3, max(1, floor((width + D.gap) / 256)))
  self.view.doorColumns = cols
  local dw = floor((width - (cols - 1) * D.gap) / cols)
  local dh = max(150, floor(dw * D.ratio))
  self.view.doors = {}
  self.pools.dbtn = self.pools.dbtn or {}
  self.pools.dpic = self.pools.dpic or {}
  for i, d in ipairs(s.doors) do
    local col, row = (i - 1) % cols, floor((i - 1) / cols)
    local dx, dy = x + col * (dw + D.gap), y + row * (dh + D.gap)
    local focused = book and d.kind == self.doorKind
    if focused then self.view.doorFocus = i end
    local frame = self:rect(book and not focused and C().pgLine or C().pgGold, 1)
    call(frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx - 1, -(dy - 1))
    call(frame, "SetSize", dw + 2, dh + 2)
    local bg = self:rect(C().wkWell, 1, "ARTWORK")
    call(bg, "SetDrawLayer", "ARTWORK", 0)
    call(bg, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", dx, -dy)
    call(bg, "SetSize", dw, dh)
    local rec = { title = d.title, line = d.line, kind = d.kind, count = d.count, nodata = d.nodata, picture = d.picture,
      icons = 0, edge = frame, top = dy - 1, h = dh + 2, controls = 0 }
    -- Keep a single piece of art in the Book. Where there is no loading
    -- screen, use a cropped game icon from that subject's old mosaic.
    local art = d.picture
    if book and not art and d.icons and d.icons[1] then art = "Interface\\Icons\\" .. d.icons[1][1] end
    if art then
      local t = self:take("dpic", function() return self.content:CreateTexture(nil, "ARTWORK", nil, 2) end)
      call(t, "ClearAllPoints")
      call(t, "SetPoint", "TOPLEFT", bg, "TOPLEFT", 0, 0)
      call(t, "SetSize", dw, dh)
      local ok, result = call(t, "SetTexture", art)
      local shown = ok and result ~= false
      -- a loading screen is 4:3: the door's band of it, `focus` down the picture
      local span = min(1, (d.picture and 4 / 3 or 1) / (dw / dh))
      local top = (d.focus or 0.4) * (1 - span)
      call(t, "SetTexCoord", 0, 1, top, top + span)
      call(t, "SetAlpha", d.picture and 1 or 0.56)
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
    local title = self:fs(book and "pgHead" or "pgTitle", C().wkTitle)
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
        if me.door then WP.openLink(me.door.kind) end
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

-- Pins and the searchable, keyboard-driven rail make the same choice.
local function mapChoice(row)
  return { pick = "mapChoice", key = { id = row.id, floor = row.floor } }
end

function P:mapRail(view, x, y, width, height)
  local slot = view.group and "mapGroup" or "mapRows"
  -- A previously filtered group must not hide the next group's members.
  local tables = self.model.tables
  if view.group and tables and (not tables[slot] or tables[slot].groupKey ~= view.groupKey) then
    tables[slot] = { groupKey = view.groupKey }
  end
  local rail = { slotKey = slot, mapHeight = height, rows = view.rows, link = mapChoice, open = view.open,
    empty = "No recorded locations.", columns = {
      -- (M1-236) the number 30 wide (34: two digits need 18 with their padding) and the name's least width 104
      -- (100): "Sylvestris and Stormwraith" was newly cut at the smallest window
      { key = "number", title = "#", kind = "number", width = 30 },
      { key = "name", title = view.group and "Choose here" or view.title, kind = "link", min = 104, flex = 1 },
      { key = "where", title = view.whereTitle or "Location", width = 82, drop = 1 },
    } }
  local bottom, list = self:list(rail, x, y, width)
  if not list then return bottom end
  self.view.lists[#self.view.lists + 1] = list
  local b = list.opts.bookmark
  local id = view.selected and view.selected.id
  if b.mapSelection ~= id or b.mapGroup ~= view.group then
    b.mapSelection, b.mapGroup = id, view.group
    b.index, b.id = nil, nil
    if not view.group or view.open then
      for i, row in ipairs(list.rows) do
        if row.id == id then
          b.id, b.index = id, i
          if i <= list.off or i > list.off + list.visible then list:ScrollTo(i-1) end
          break
        end
      end
    end
    list:paintRows()
  end
  return bottom
end

function P:mapTools(spec, x, y)
  local v = spec.embed
  local buttons = { { key = 1, label = "1x" }, { key = 2, label = "2x" }, { key = 4, label = "4x" } }
  if v.group then buttons[#buttons+1] = { key = "all", label = "All locations" } end
  if v.canShow then buttons[#buttons+1] = { key = "show", label = "Full map" } end
  return self:picker({ name = "mapZoom", label = "Zoom", selected = v.zoom, options = buttons,
    onPick = function(key)
      if v.visit ~= NS.Wiki.visit() then return end
      if key == "show" then
        local r = v.selected
        NS.WikiMap.show({ map = spec.map, zone = spec.zone, art = spec.art, floor = spec.floor,
          x = r and r.x or spec.x, y = r and r.y or spec.y, label = r and r.name or spec.label })
      elseif key == "all" then
        NS.Wiki.pick("mapChoice", { id = v.inside, floor = v.floor })
      else NS.Wiki.pick("mapZoom", key) end
    end }, x, y)
end

function P:mapBlock(s, x, y, width)
  local slot = self:take("slot", function() return CreateFrame("Frame", nil, self.content) end)
  call(slot, "ClearAllPoints")
  call(slot, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  local h = s.height or WP.SIZE.mapH
  local v = s.map.embed
  if v and v.source then v = nil end -- the source list already serves as the map's selector
  local rail = v and width >= 600 and min(330, floor(width * .36)) or nil
  local w = rail and width - rail - 12 or width
  if v then
    h = max(180, min(floor(w * 2/3), self.h - self.headH - y - 104))
  end
  call(slot, "SetSize", w, h)
  call(slot, "Show")
  local spec = WP.mapSlot(slot, s.map)
  if s.map.embed and s.map.embed.source and not spec.thumb then
    h = 56
    call(slot, "SetHeight", h)
  end
  self.view.maps[#self.view.maps + 1] = spec
  self.activeMap = v
  self:markTips(slot, s.map)
  if not v then return y + h + 6 end
  local bottom = y + h + 8
  bottom = bottom + self:mapTools(s.map, x, bottom)
  local endRail = self:mapRail(v, rail and x + w + 12 or x, rail and y or bottom, rail or width, rail and h+28 or 160)
  return max(bottom, endRail)
end

-- M1-043 (additive): a map block's marks that carry `tip` (and optionally `link`) get a hover of their own, a button
-- laid exactly over the square WikiMap.thumb drew for the mark (WikiMap.thumbOf: no position worked out here). The
-- hover shows the tip; a click opens the link. Marks with no tip, or no square drawn, get none.
function P:markTips(slot, mapSpec)
  local WM = NS.WikiMap
  local t = (isTable(WM) and isFn(WM.thumbOf)) and WM.thumbOf(slot) or nil
  local marks = isTable(mapSpec) and isTable(mapSpec.marks) and mapSpec.marks or nil
  local v = mapSpec and mapSpec.embed
  if v then marks = t and t.pins end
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
          if isTable(me.embed) then
            if NS.Wiki.visit() ~= me.embed.visit or self.activeMap ~= me.embed then return end
            WP.tipHide()
            local group = me.mark.count > 1 and me.mark.group or nil
            if not group and me.embed.open then return me.embed.open(me.mark.id, true) end
            NS.Wiki.pick("mapChoice", { id = group and me.embed.inside or me.mark.id,
              floor = me.embed.floor, group = group, cx = me.embed.cx, cy = me.embed.cy })
            return
          end
          local l = me.mark and me.mark.link
          if isTable(l) and (l.kind or l[1]) then WP.openLink(l.kind or l[1], l.id ~= nil and l.id or l[2], l.variant) end
        end)
        return btn
      end)
      b.mark, b.embed = mk, v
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
function P:modelBand(spec, x, y, width, header)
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
  local h = header and 62 or WP.SIZE.modelH
  if self.mdlParent ~= header then call(f, "SetParent", header or self.content) self.mdlParent = header end
  call(f, "ClearAllPoints")
  call(f, "SetPoint", "TOPLEFT", header or self.content, "TOPLEFT", x, -y)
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
-- Since M1-225 this drawn card is the FALLBACK: the card is the game's own tooltip (P:gameTipCard, below) wherever the
-- client makes one from its template. A read is kept for the session only when the item's data is loaded
-- (C_Item.IsItemDataCachedByID, else Skin.item) AND every line has text (seen in game 2026-12-15: Hexcalibur's card
-- lacked its Chance on hit line for the whole session).
---------------------------------------------------------------------------------------------------------------

WP.TIP_KEEP = 64
WP.tipLines = {}           -- [item ID or exact item string] = { lines, from } once read whole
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
function WP.itemLines(id, variant)
  id = tonumber(id)
  if not id then return { lines = {} } end
  local key = variant or id
  local hit = WP.tipLines[key]
  if hit then return hit end
  local out = { lines = {} }
  local TI = rawget(_G, "C_TooltipInfo")
  local read = isTable(TI) and TI.GetItemByID
  if variant then read = isTable(TI) and TI.GetHyperlink end
  if isFn(read) then
    local ok, data = pcall(read, key)
    if ok and isTable(data) and isTable(data.lines) then
      for _, l in ipairs(data.lines) do
        if isTable(l) then
          out.lines[#out.lines + 1] = { left = type(l.leftText) == "string" and l.leftText or nil, lc = rgbOf(l.leftColor),
            right = (type(l.rightText) == "string" and l.rightText ~= "") and l.rightText or nil, rc = rgbOf(l.rightColor),
            price = tonumber(l.price) }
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
  if not out.retrieving and #out.lines > 0 and not WP.tipWhole(id, out.lines) then
    -- M1-225: shown as read, kept for nothing: the next layout reads it again (no try counted, nothing given up)
    out.partial = true
    return out
  end
  if out.retrieving or #out.lines == 0 then
    -- asked for: its arrival lays the page out again (Compendium.itemArrived), and this reads it anew. Bounded (M1-039
    -- review, should-fix 7): after WP.TIP_TRIES reads that still say "Retrieving" the card stops asking and says so
    -- (kept for the session like a whole answer); the tries count only while the page is drawn (leaving stops them)
    local n = (WP.tipTries[key] or 0) + 1
    WP.tipTries[key] = n
    if n > WP.TIP_TRIES then
      out = { lines = { { left = WP.TIP_GAVE_UP, lc = { 0.6, 0.6, 0.6 } } }, gaveUp = true }
      if tipKept >= WP.TIP_KEEP then WP.tipLines, tipKept = {}, 0 end
      WP.tipLines[key], WP.tipTries[key], tipKept = out, nil, tipKept + 1
      return out
    end
    local Sk = K()
    if isFn(Sk.item) then pcall(Sk.item, id) end
    return out
  end
  if tipKept >= WP.TIP_KEEP then WP.tipLines, tipKept = {}, 0 end
  WP.tipLines[key], WP.tipTries[key], tipKept = out, nil, tipKept + 1
  return out
end

-- Whether a read may be kept for the session (M1-225): the item's data is loaded and every line has text (a line the
-- game gave with a price and no words, the sell price, counts as text). C_Item.IsItemDataCachedByID answers where the
-- client has it, else Skin.item (which asks for the item, as the card did before).
function WP.tipWhole(id, lines)
  for _, l in ipairs(lines or {}) do
    if (l.left == nil or l.left == "") and not l.price then return false end
  end
  local CI = rawget(_G, "C_Item")
  if isTable(CI) and isFn(CI.IsItemDataCachedByID) then
    local ok, yes = pcall(CI.IsItemDataCachedByID, id)
    if ok and type(yes) == "boolean" then return yes end
  end
  local Sk = K()
  if isFn(Sk.item) then
    local ok, it = pcall(Sk.item, id)
    return ok and isTable(it) and it.loaded == true
  end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- The card as the game's own tooltip (M1-225, seen in game 2026-12-15: the drawn card lacked Hexcalibur's Chance on
-- hit line and its wrapped Equip line ran into itself). Each page that shows an item card owns ONE tooltip frame of
-- ours, CreateFrame("GameTooltip", "KoboldsCandleWikiTip<n>", page.content, "GameTooltipTemplate"), owned by the page's
-- content with ANCHOR_NONE and filled by the game (SetItemByID, or SetHyperlink for an exact item string), so its
-- lines, colours, wrapping, money and late lines are the game's work, and other addons' lines come as on any item
-- tooltip. Never the game's GameTooltip; no Blizzard frame is hooked or written.
--   * Blizzard's GameTooltipTemplate (classic_era UI source, read 2026-12-15) has no OnTooltipSetItem: comparison
--     tooltips come from the GameTooltip frame's own script, never from a tooltip of the template. Its OnLoad gives
--     ours shoppingTooltips = { ShoppingTooltip1, ShoppingTooltip2 }, which its OnHide would hide (the game's
--     comparison of another tooltip, each time ours refills): ours gets two hidden tooltips of its own there instead
--     (<name>Shop1 / 2, hidden again whenever anything shows them), so no script of the template finds nil.
--   * Width: the tooltip's minimum width is the box's room, so it fills the box like the old card and the game wraps
--     what it wraps at that width. One still wider (a long line of another addon, the client's own wrap width) is
--     scaled to the room: never cut at the right. Below WP.tipFloor() (the box's text size over GameTooltipText's;
--     1 at the game's default sizes) only as that last resort, and page.view.tooltip.belowFloor says so.
--   * Height: the page is laid out with the tooltip's real height once filled (GetHeight x its scale). Its size
--     changing later (the client refreshing it as data arrives) lays the page out again (OnSizeChanged on ours).
--   * Filled again, never on a mere repaint: when the item or the exact string changes, when it is not shown (it
--     hides with its owner: the page hidden; the content's OnShow asks), at a layout while the item was not loaded
--     (WP.TIP_REFILLS a showing), and on the client's data events (WP.TIP_EVENTS, each registered under pcall),
--     claimed by WP.tipClaim and paced by WP.tipAsk (below): unrelated events cost nothing, the card's own late data
--     always lands. A tooltip the client keeps hiding (WP.TIP_REFILLS times) gives way to the drawn card.
--   * Without the template or its calls (no NumLines, no lines, no size: the off-game stand-in, an older client) the
--     drawn card below. WP.NATIVE_TIP = false forces the drawn card (the picture scene that shows both).
---------------------------------------------------------------------------------------------------------------

WP.NATIVE_TIP = true
WP.TIP_REFILLS = 12
WP.TIP_EVENTS = { "TOOLTIP_DATA_UPDATE", "GET_ITEM_INFO_RECEIVED", "SPELL_DATA_LOAD_RESULT" }
WP.tipEventsHeard = {}
local tipSerial = 0
local liveTips = setmetatable({}, { __mode = "k" })   -- card record -> true
local tipEvents

-- the smallest scale of the card: the box's text size (pgBoxValue) over the tooltip's (GameTooltipText); 1 unknown
function WP.tipFloor()
  local fo = rawget(_G, "GameTooltipText")
  local face = (K().WIKI_FACES or {}).pgBoxValue
  local box = face and tonumber(face[2])
  if not (isTable(fo) and isFn(fo.GetFont) and box) then return 1 end
  local ok, _, size = pcall(fo.GetFont, fo)
  size = ok and tonumber(size) or nil
  if not size or size <= 0 then return 1 end
  return min(1, box / size)
end

local function num(f, m)
  local ok, v = call(f, m)
  return ok and type(v) == "number" and v or nil
end

-- the tooltip's lines as drawn, read back from its own regions (<name>TextLeft<i> / TextRight<i>) for the view
local function tipTexts(g, n)
  local out, right = {}, {}
  local f = g.f
  if not (isTable(f) and isFn(f.GetRegions)) then return out end
  local regions = { pcall(f.GetRegions, f) }
  if not regions[1] then return out end
  local lead = #g.name
  for i = 2, #regions do
    local r = regions[i]
    local okN, nm = call(r, "GetName")
    local okS, shown = call(r, "IsShown")
    if okN and type(nm) == "string" and nm:sub(1, lead) == g.name and okS and shown then
      local side, at = nm:sub(lead + 1):match("^Text(%a+)(%d+)$")
      at = tonumber(at)
      local okT, text = call(r, "GetText")
      if at and at <= n and okT and type(text) == "string" then
        if side == "Left" then out[at] = text elseif side == "Right" and text ~= "" then right[at] = text end
      end
    end
  end
  for i = 1, n do
    out[i] = out[i] or ""
    if right[i] then out[i] = out[i] .. " | " .. right[i] end
  end
  return out
end

-- lay the page out again a moment later (one for many); only while the card is wanted and its page is shown
function WP.tipRelayout(g)
  if g.pending or not g.key then return end
  local function run()
    g.pending = nil
    local page = g.page
    if not g.key or page.laying then return end
    local okV, vis = call(page.content, "IsVisible")
    if okV and vis == false then return end
    local ok, err = pcall(page.Layout, page)
    if not ok then caught("the item card's tooltip", err) end
  end
  local okA, did = false, false
  if isFn(NS.after) then
    g.pending = true
    okA, did = pcall(NS.after, 0.1, run)
  end
  if not (okA and did) then
    g.pending = nil
    if not g.page.laying then run() end
  end
end

-- The client's data events (review of M1-225, must-fix 1). Each is claimed by a card only as far as the client lets
-- that be told: "own" when it names the card's item (GET_ITEM_INFO_RECEIVED), the tooltip's own data
-- (TOOLTIP_DATA_UPDATE against GetPrimaryTooltipData / GetTooltipData, else against the dataInstanceID C_TooltipInfo
-- gave for the same item at the fill: an assumption, a mismatch is only "maybe") or one of the item's spells
-- (SPELL_DATA_LOAD_RESULT against GetItemSpell and Kobold DB's proc rows); "maybe" when the client cannot say whose it
-- is; nothing when it is provably another's. Nothing counts against a budget:
--   own    filled again in place at the next frame (a burst: one refill);
--   maybe  filled again after a wait, WP.TIP_MAYBE s after the last refill, doubling up to WP.TIP_MAYBE_MAX s while
--          refills change nothing, back to WP.TIP_MAYBE when one changes something; the last event of a burst is
--          always followed by a refill, so a late line lands within that wait;
--   loop   after WP.TIP_LOOP refills in a row that changed nothing, own events wait like maybe ones (a client whose
--          refill fires its own data event cannot spin). A refill that changes the lines or the height lays the page
--          out again; one that changes nothing only puts the tooltip back in place.
WP.TIP_MAYBE, WP.TIP_MAYBE_MAX, WP.TIP_LOOP = 1, 8, 12

local function clock()
  local f = rawget(_G, "GetTime")
  if isFn(f) then
    local ok, t = pcall(f)
    if ok and type(t) == "number" then return t end
  end
  return 0
end

-- the dataInstanceID the tooltip says it shows, or nil when the client does not say
local function ownData(f)
  for _, m in ipairs({ "GetPrimaryTooltipData", "GetTooltipData" }) do
    local ok, d = call(f, m)
    if ok and isTable(d) and d.dataInstanceID ~= nil then return d.dataInstanceID end
  end
  return nil
end

-- the spells of an item, as far as the client and Kobold DB know them -> { [spellID] = true }
local function itemSpells(id)
  local out = {}
  local CI = rawget(_G, "C_Item")
  for _, fn in ipairs({ isTable(CI) and CI.GetItemSpell or nil, rawget(_G, "GetItemSpell") }) do
    if isFn(fn) then
      local ok, _, spell = pcall(fn, id)
      if ok and tonumber(spell) then out[tonumber(spell)] = true end
      break
    end
  end
  local DB = NS.DB
  if isTable(DB) and isFn(DB.procRates) then
    local ok, rows = pcall(DB.procRates, id)
    if ok and isTable(rows) then
      for _, r in ipairs(rows) do if isTable(r) and tonumber(r.spell) then out[tonumber(r.spell)] = true end end
    end
  end
  return out
end

-- "own" | "maybe" | nil
function WP.tipClaim(g, event, a1)
  if event == "GET_ITEM_INFO_RECEIVED" then return tonumber(a1) == g.id and "own" or nil end
  local named = ownData(g.f)
  if event == "TOOLTIP_DATA_UPDATE" then
    if named ~= nil then return (a1 ~= nil and a1 == named) and "own" or nil end
    if a1 ~= nil and a1 == g.apiData then return "own" end
    return "maybe"
  end
  if event == "SPELL_DATA_LOAD_RESULT" then
    if named ~= nil then return nil end           -- the tooltip's own data update follows when its spell arrives
    return (g.spells and g.spells[tonumber(a1)]) and "own" or "maybe"
  end
  return nil
end

-- fill the shown card again in place; lay the page out again only when that changed something
local function tipRefill(g)
  g.due, g.timer = nil, nil
  if not g.key or g.filling or g.page.laying then return end
  local okV, vis = call(g.page.content, "IsVisible")
  if okV and vis == false then g.stale = true return end      -- the content's OnShow fills it again
  local n0, h0 = g.n, g.h
  local drew = WP.tipFill(g)
  g.lastAt = clock()
  local changed = not drew or g.n ~= n0 or math.abs((g.h or 0) - (h0 or 0)) > 0.5
  if changed then
    g.idle, g.wait = 0, WP.TIP_MAYBE
    local ok, err = pcall(g.page.Layout, g.page)
    if not ok then caught("the item card's tooltip", err) end
  else
    g.idle = (g.idle or 0) + 1
    g.wait = min(WP.TIP_MAYBE_MAX, (g.wait or WP.TIP_MAYBE) * 2)
    local s = g.scale or 1
    call(g.f, "ClearAllPoints")
    call(g.f, "SetPoint", "TOPLEFT", g.page.content, "TOPLEFT", (g.x or 0) / s, -(g.y or 0) / s)
  end
end

-- ask for a refill: at the next frame ("own"), or after the card's wait ("maybe"); one pending refill a card
function WP.tipAsk(g, how)
  local now = clock()
  local at = now
  if how ~= "own" or (g.idle or 0) >= WP.TIP_LOOP then at = max(now, (g.lastAt or 0) + (g.wait or WP.TIP_MAYBE)) end
  if g.due and g.due <= at then return end                       -- one already comes as soon or sooner
  g.due = at
  local token = {}
  g.timer = token
  local function run() if g.timer == token then tipRefill(g) end end
  local okA, did = false, false
  if isFn(NS.after) then okA, did = pcall(NS.after, max(0, at - now), run) end
  if not (okA and did) then g.due, g.timer = nil, nil run() end
end

function WP.tipEvent(event, a1)
  for g in pairs(liveTips) do
    if g.key then
      local how = WP.tipClaim(g, event, a1)
      if how then WP.tipAsk(g, how) end
    end
  end
end

local function tipListen()
  if tipEvents ~= nil or not isFn(CreateFrame) then return end
  tipEvents = false
  local ok, ef = pcall(CreateFrame, "Frame")
  if not ok or not isTable(ef) or not isFn(ef.RegisterEvent) then return end
  for _, e in ipairs(WP.TIP_EVENTS) do
    if pcall(ef.RegisterEvent, ef, e) then WP.tipEventsHeard[e] = true end
  end
  call(ef, "SetScript", "OnEvent", function(_, event, a1)
    local okE, err = pcall(WP.tipEvent, event, a1)
    if not okE then caught("the item card's tooltip", err) end
  end)
  tipEvents = ef
end

-- the page's tooltip frame (made once; false when the client cannot make one) -> the card record or nil
function P:gameTip()
  if self.gtip ~= nil then return self.gtip or nil end
  self.gtip = false
  if not isFn(CreateFrame) then return nil end
  tipSerial = tipSerial + 1
  local name = "KoboldsCandleWikiTip" .. tipSerial
  local ok, f = pcall(CreateFrame, "GameTooltip", name, self.content, "GameTooltipTemplate")
  if not ok or not isTable(f) then caught("the item card's tooltip", f) return nil end
  local g = { f = f, name = name, page = self, refills = 0 }
  -- the template's comparison slots: two tooltips of our own, kept hidden (review of M1-225, should-fix 3), so the
  -- template's scripts always find frames and never show or hide the game's ShoppingTooltip1 / 2
  local shop = {}
  for i = 1, 2 do
    local okT, t = pcall(CreateFrame, "GameTooltip", name .. "Shop" .. i, f)
    if okT and isTable(t) then
      call(t, "Hide")
      call(t, "HookScript", "OnShow", function(me) call(me, "Hide") end)
      shop[#shop + 1] = t
    end
  end
  rawset(f, "shoppingTooltips", #shop == 2 and shop or nil)
  call(f, "Hide")
  call(f, "EnableMouse", false)
  call(f, "SetClampedToScreen", false)
  local okS, strata = call(self.content, "GetFrameStrata")
  if okS and type(strata) == "string" then call(f, "SetFrameStrata", strata) end
  local okL, level = call(self.content, "GetFrameLevel")
  if okL and type(level) == "number" then call(f, "SetFrameLevel", level + 2) end
  call(f, "HookScript", "OnSizeChanged", function()
    if g.filling or not g.key or not g.laidH then return end
    local h, s = num(f, "GetHeight"), num(f, "GetScale") or 1
    if h and math.abs(h * s - g.laidH) > 0.5 then WP.tipRelayout(g) end
  end)
  call(f, "HookScript", "OnHide", function()
    if g.filling or not g.key then return end
    g.stale = true
    local okV, vis = call(self.content, "IsVisible")
    if okV and vis then WP.tipRelayout(g) end
  end)
  call(self.content, "HookScript", "OnShow", function()
    if not g.key then return end
    g.refills, g.reshows, g.stale = 0, 0, true
    WP.tipRelayout(g)
  end)
  tipListen()
  liveTips[g] = true
  self.gtip = g
  return g
end

-- the width: at least the box's room; wider, scaled down to it but never below the floor. -> width, height (page units)
local function tipFit(g, room)
  local f = g.f
  call(f, "SetScale", 1)
  call(f, "SetMinimumWidth", room)
  call(f, "Show")
  local w, h = num(f, "GetWidth"), num(f, "GetHeight")
  if not (w and h) then return nil end
  local s = 1
  if w > room + 0.5 then
    -- the minimum width already lets the game wrap what it wraps at the box's room; what is still wider is scaled to
    -- the room (review of M1-225, should-fix 2: never cut at the right), below the box's text size only as this last
    -- resort (view.tooltip.belowFloor)
    s = room / w
    call(f, "SetScale", s)
    call(f, "SetMinimumWidth", room / s)
    call(f, "Show")
    w, h = num(f, "GetWidth") or w, num(f, "GetHeight") or h
  end
  g.scale, g.room = s, room
  return w * s, h * s
end

-- the game fills the tooltip with the item. -> true when it drew lines and has a size
function WP.tipFill(g)
  if not (g and g.id) then return false end
  local f = g.f
  g.filling = true
  local ok = call(f, "SetOwner", g.page.content, "ANCHOR_NONE")
  local okF = false
  if ok then
    if g.variant then okF = call(f, "SetHyperlink", g.variant) else okF = call(f, "SetItemByID", g.id) end
  end
  local n = okF and num(f, "NumLines") or nil
  local w, h
  if n and n > 0 then w, h = tipFit(g, g.room or 0) end
  g.filling = false
  g.n, g.w, g.h = n, w, h
  if g.spellsOf ~= g.id then g.spells, g.spellsOf = itemSpells(g.id), g.id end
  g.apiData = nil
  local TI = rawget(_G, "C_TooltipInfo")
  local ask = isTable(TI) and (g.variant and TI.GetHyperlink or TI.GetItemByID) or nil
  if isFn(ask) then
    local okD, d = pcall(ask, g.variant or g.id)
    if okD and isTable(d) then g.apiData = d.dataInstanceID end
  end
  -- an item the client has not loaded yet: filled again at the next layout (its arrival lays the page out again)
  g.loaded = WP.tipWhole(g.id, {})
  if not g.loaded then g.stale = true end
  return n ~= nil and n > 0 and w ~= nil and w > 0 and h ~= nil and h > 0
end

local function tipDrop(g)
  if not g then return end
  g.key, g.laidH = nil, nil
  g.filling = true
  call(g.f, "Hide")
  g.filling = false
end
WP.tipDrop = tipDrop

-- -> the y under the card, or nil: the drawn card instead
function P:gameTipCard(id, x, y, width, variant)
  if WP.NATIVE_TIP == false then tipDrop(self.gtip or nil) return nil end
  local g = self:gameTip()
  if not g then return nil end
  local key = variant or id
  self.used.gtip = 1
  -- g.want: the item last asked for (kept when the card is dropped); a tooltip that drew nothing for it is not asked
  -- again until another item is shown (an older client, an item the game does not know)
  if g.want ~= key then g.want, g.gaveUp, g.fails = key, nil, 0 end
  if g.key ~= key then g.refills, g.reshows, g.stale, g.idle, g.wait, g.lastAt = 0, 0, false, 0, nil, clock() end
  if g.gaveUp == key then tipDrop(g) return nil end
  local okV, shown = call(g.f, "IsShown")
  local hidden = g.key == key and not (okV and shown)
  -- a data event or an item still loading: filled again, at most WP.TIP_REFILLS times a showing
  local stale = g.key == key and g.stale and g.refills < WP.TIP_REFILLS
  if hidden then
    -- hidden while its page is drawn (the page was hidden, or the client cleared it): shown again, bounded; a
    -- tooltip the client keeps hiding gives way to the drawn card for this item
    g.reshows = (g.reshows or 0) + 1
    if g.reshows > WP.TIP_REFILLS then g.gaveUp = key tipDrop(g) return nil end
  elseif stale then
    g.refills = g.refills + 1
  end
  local need = g.key ~= key or hidden or stale
  g.id, g.variant, g.key, g.stale = id, variant, key, false
  local drew
  if need then
    g.room = width
    drew = WP.tipFill(g)
  else
    if g.room ~= width then
      g.filling = true
      g.w, g.h = tipFit(g, width)
      g.filling = false
    else
      local s = num(g.f, "GetScale") or 1
      g.w, g.h = (num(g.f, "GetWidth") or 0) * s, (num(g.f, "GetHeight") or 0) * s
    end
    drew = (g.w or 0) > 0 and (g.h or 0) > 0
  end
  if not drew then
    -- nothing drawn: tried again at the next layout while the item may still be loading (bounded), else not again
    g.fails = (g.fails or 0) + 1
    if g.fails > WP.TIP_REFILLS or WP.tipWhole(id, {}) then g.gaveUp = key end
    tipDrop(g)
    return nil
  end
  local s = g.scale or 1
  g.x, g.y = x, y
  call(g.f, "ClearAllPoints")
  call(g.f, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x / s, -y / s)
  g.laidH = g.h
  if NS.QuestSheet and NS.QuestSheet.itemTarget then
    self.cardTarget = NS.QuestSheet.itemTarget(self.content, self.cardTarget, g.f, id, self.model.title, nil, variant)
  end
  local n = num(g.f, "NumLines") or g.n or 0
  g.n = n
  self.view.tooltip = { item = id, native = true, frame = g.name, numLines = n, lines = tipTexts(g, n), width = g.w,
    height = g.h, scale = s, room = width, x = x, overflow = g.w > width + 0.5 or nil, loaded = g.loaded,
    belowFloor = s < WP.tipFloor() - 1e-9 or nil,
    events = WP.tipEventsHeard }
  return y + g.h
end

-- the card: -> the y under it
function P:itemTipCard(id, x, y, width, variant)
  local native = self:gameTipCard(id, x, y, width, variant)
  if native then return native end
  local Sk = K()
  local got = WP.itemLines(id, variant)
  local top = y
  local pad = 7
  local inner = width - 2 * pad
  y = y + pad
  local rec = { item = id, from = got.from, retrieving = got.retrieving, partial = got.partial, lines = {} }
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
    local h = heightOf(left, i == 1 and "pgBoxValue" or "tip", l.right and floor(inner * 0.62) or inner)
    if l.right then
      local right = self:fs("tip", l.rc or { 1, 1, 1 })
      call(right, "SetJustifyH", "RIGHT")
      call(right, "SetWordWrap", true)
      call(right, "SetWidth", inner - floor(inner * 0.62) - 4)
      call(right, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + width - pad, -y)
      call(right, "SetText", tostring(l.right))
      h = max(h, heightOf(right, "tip", inner - floor(inner * 0.62) - 4))
    end
    y = y + h + 2
    rec.lines[#rec.lines + 1] = l.right and (tostring(l.left or "") .. " | " .. l.right) or tostring(l.left or "")
  end
  y = y + pad - 2
  call(bg, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -top)
  call(bg, "SetSize", width, y - top)
  if NS.QuestSheet and NS.QuestSheet.itemTarget then
    self.cardTarget = NS.QuestSheet.itemTarget(self.content, self.cardTarget, bg, id, self.model.title, nil, variant)
  end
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
  local visit = W.visit and W.visit()
  if page and page.model and page.model.visit and visit ~= page.model.visit then return false end
  if page and page.creatureUI and page.creatureUI.index and not page.creatureUI.index.ready then
    page.creatureUI.pump()
    if visit ~= W.visit() then return false end
  end
  local offers = page and page.model and page.model.offers
  if offers then
    page.offerTime = (page.offerTime or 0) + (tonumber(elapsed) or 0)
    if page.offerTime >= .5 then
      page.offerTime = 0
      if offers.version ~= NS.WikiQuest.version() then W.refresh() return true end
    end
  end
  local filtering = pumpFilter(page)
  local drops = page and page.view and page.view.drops
  local revision = page and page.view and page.view.dropLogRevision
  if revision and revision ~= NS.HubDrops.logRevision then
    W.refresh()
    return true
  end
  if drops and page.questScan and not W.work() then
    if page.questScan.step() then
      page.questScan = nil
      drops.data.filtered = nil
      page:savePlace()
      page:Layout()
    end
    return true
  end
  local work = W.work()
  if not work then return filtering end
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
    if visit and W.visit() ~= visit then return false end
    n = n + 1
    -- Only batch independent slices when the client can measure the budget.
    -- These jobs publish a complete index, never a partially built list.
    if work.oneSlice and (not work.batch or not t0) then break end
    local over = false
    if t0 then
      local ok, t = pcall(pumpClock)
      over = not ok or type(t) ~= "number" or t < t0 or t - t0 >= WP.PUMP.ms
    end
  until not busy or n >= WP.PUMP.steps or over
  if work.oneSlice then
    if not busy and W.visit() == visit then W.refresh() end
    return busy or filtering
  end
  page = isTable(page) and page or {}
  page.pumpT = (page.pumpT or 0) + (tonumber(elapsed) or 0)
  WP.pumped = (WP.pumped or 0) + n
  if not busy or page.pumpT >= WP.PUMP.every then
    page.pumpT = 0
    W.refresh()
  end
  return busy or filtering
end

-- Compact tally links share the page's picker history. In a stacked box the
-- same rows flow across the width to keep the first results on screen.
function P:progressBars(rows, x, y, width)
  local columns = max(1, floor(width / 200))
  local cell = floor((width + 12) / columns)
  local w = cell - 12
  for i, r in ipairs(rows) do
    local left = x + (i - 1) % columns * cell
    if columns == 1 and r.heading then
      local fs = self:fs("pgHead", C().pgGold)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", left, -y)
      call(fs, "SetText", r.heading)
      y = y + heightOf(fs, "pgHead") + 6
    end
    local amount = self:fs("pgFact", C().pgText)
    call(amount, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", left + w, -(y + 2))
    call(amount, "SetText", (r.done or "?") .. " / " .. r.total)
    if r.name then
      local key = r.key
      if r.active then key = nil end
      self:moreLink({ text = r.label, name = r.name, key = key, active = r.active }, left - 4, y)
    else
      local fs = self:fs("pgFact", C().pgGold)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", left, -(y + 2))
      call(fs, "SetText", r.label)
    end
    local filled = r.done and r.total > 0 and floor(w * r.done / r.total + 0.5) or 0
    local function segment(start, span, colour)
      if span <= 0 then return end
      local part = self:rect(colour, 1)
      call(part, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", left + start, -(y + 20))
      call(part, "SetSize", span, 5)
    end
    segment(0, filled, self.view.midnight and C().hubGreen or C().pgGold)
    segment(filled, w - filled, C().pgLine)
    if i % columns == 0 or i == #rows then y = y + 34 end
  end
  return y
end

-- the info box at the right: a picture slot, a title, groups of label / value rows
local function itemPrice(row)
  if row.auction then
    local game = NS.Game
    if isTable(game) and isFn(game.auctionPrice) then
      local ok, price = pcall(game.auctionPrice, row.auction)
      if ok and type(price) == "number" and price > 0 and price % 1 == 0 then return K().coins(price) end
    end
  elseif row.copper and row.copper > 0 then
    return K().coins(row.copper)
  end
end

function P:itemIdentity(tip, x, y, width)
  local icon = self:iconOf(tip.icon or { item = tip.item }, 44)
  call(icon, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  local qs = NS.QuestSheet
  if qs and qs.itemTarget then
    self.artTarget = qs.itemTarget(self.content, self.artTarget, icon, tip.item, self.model.title, nil, self.itemVariant)
  end
  local label = self:fs("pgBoxValue", C().pgText)
  call(label, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 52, -(y + 4))
  call(label, "SetWidth", width - 52)
  call(label, "SetWordWrap", true)
  call(label, "SetText", tip.kind)
  local n = self:fs("pgBoxLabel", C().pgDim)
  call(n, "SetPoint", "TOPLEFT", label, "BOTTOMLEFT", 0, -4)
  call(n, "SetText", "Item " .. tip.item)
  return y + max(44, 8 + heightOf(label, "pgBoxValue", width - 52) + heightOf(n, "pgBoxLabel")) + 8
end

-- (M1-191) An info box group of entries (an item's quests: items-a-quest.png). An entry is its name as a link at
-- the left, a short word at the right ("× 5"), wrapped lines under it and a choice of the page as a link
-- (P:moreLink, Wiki.pick). The right word hangs from the box's right edge and the name is held to what the
-- client measures as left over: nothing is placed by an estimated width.
function P:boxEntries(entries, x, y, width, grec, rec)
  local Z = WP.SIZE
  for i, e in ipairs(entries) do
    local name = WP.safe(tostring(e.name or ""))
    local shownRight
    local room = width - 8
    if not WP.isEmpty(e.right) then
      shownRight = WP.safe(tostring(e.right))
      local rfs = self:fs("pgBoxValue", C().pgText)
      call(rfs, "SetJustifyH", "RIGHT")
      call(rfs, "SetPoint", "TOPRIGHT", self.content, "TOPLEFT", x + width - 4, -(y + 2))
      call(rfs, "SetText", shownRight)
      room = room - K().textWidth(rfs, "pgBoxValue") - 10        -- the client's own measure of the word
    end
    room = max(40, room)
    local l, nfs = e.link, nil
    if isTable(l) and l.kind ~= nil then
      local b
      b, nfs = self:linkOf(name, l.kind, l.id, "pgBoxValue", l.variant, l.quality, l.tab)
      self.view.linkRows[#self.view.linkRows + 1] = { label = grec.title, text = name, kind = l.kind, id = l.id,
        variant = l.variant, quality = l.quality, tab = l.tab, where = "box", button = b }
    else
      nfs = self:fs("pgBoxValue", C().pgText)
      call(nfs, "SetText", name)
    end
    call(nfs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 4, -(y + 2))
    -- a long name wraps inside its room; a short one keeps its own width (the link is the words, not the row)
    local okN, nw = call(nfs, "GetStringWidth")
    local wide = not (okN and type(nw) == "number") or nw > room
    if wide then
      call(nfs, "SetWordWrap", true)
      call(nfs, "SetWidth", room)
    end
    y = y + heightOf(nfs, "pgBoxValue", wide and room or nil) + Z.boxRow
    local body = 0
    for j, text in ipairs(isTable(e.lines) and e.lines or {}) do
      -- the first e.bodyLines lines are body text (the hand-in's sentence), the rest small and dim (the levels)
      local role = j <= (tonumber(e.bodyLines) or 0) and "pgBoxValue" or "pgBoxLabel"
      if role == "pgBoxValue" then body = body + 1 end
      local fs = self:fs(role, role == "pgBoxValue" and C().pgText or C().pgDim)
      call(fs, "SetWordWrap", true)
      call(fs, "SetWidth", width - 8)
      call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 4, -y)
      call(fs, "SetText", WP.safe(tostring(text)))
      y = y + heightOf(fs, role, width - 8) + 3
    end
    if isTable(e.more) and e.more.name ~= nil and not WP.isEmpty(e.more.text) then
      y = self:moreLink(e.more, x, y - 1) - 5
    end
    y = y + 2
    if i < #entries then
      local dot = self:rect(C().pgLine2, A("pgLine2") * 0.8)
      call(dot, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(dot, "SetSize", width, 1)
    end
    y = y + 1
    grec.rows[#grec.rows + 1] = { label = name, value = shownRight, lines = e.lines, more = isTable(e.more) and e.more.text or nil,
      quest = e.quest, body = body }
    rec.rows = rec.rows + 1
  end
  return y
end

function P:infobox(box, x, y, width)
  local Sk, Z = K(), WP.SIZE
  local top = y
  local frame = self:frameOf()
  call(frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(frame, "SetWidth", width)
  local rec = { groups = {}, rows = 0, x = x, width = width }
  local inner = width - 2 * Z.boxPad
  if box.model then
    local mh = self:modelBand(box.model, x + 1, y + 1, width - 2)
    if mh > 0 then
      y = y + 1 + mh
      local rule = self:rect(self.view.midnight and C().pgLine or C().pgGold, A("pgGild"))
      call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(rule, "SetSize", width, 1)
      y = y + 1
    end
  elseif self.mdl then
    call(self.mdl, "Hide")
    self.mdlY = nil
  end
  if box.tooltip then
    y = y + Z.boxPad
    if box.tooltip.kind then y = self:itemIdentity(box.tooltip, x + Z.boxPad, y, inner) end
    y = self:itemTipCard(box.tooltip.item, x + Z.boxPad, y, inner, self.itemVariant)
  end
  -- Above a narrow dungeon page the entrance and facts share a single band.
  local doorWidth = box.picture and box.picture.preview == "door" and width >= 530 and 240 or nil
  local doorBottom
  if box.picture and (self.kind ~= "home" or x > Z.pad) then
    local slot = self:take("slot", function() return CreateFrame("Frame", nil, self.content) end)
    call(slot, "ClearAllPoints")
    call(slot, "Show")
    call(slot, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -(y + 1))
    local picH = self.model and self.model.fieldGuide and floor(width * 0.65) or box.picture.preview and max(Z.picH, 160) or Z.picH
    call(slot, "SetSize", doorWidth or width - 2, picH)
    rec.picture = WP.mapSlot(slot, box.picture)
    local wm = NS.WikiMap
    local thumb = self.kind == "home" and rec.picture and rec.picture.thumb
      and wm and isFn(wm.thumbOf) and wm.thumbOf(slot)
    if self.kind == "home" and not (thumb and thumb.m.model and thumb.m.model.kind == "map") then
      rec.picture = nil
      call(slot, "Hide")
    elseif doorWidth then
      x, inner, doorBottom = x + doorWidth, inner - doorWidth, y + picH + 2
    else
      y = y + 1 + picH
      local rule = self:rect(self.view.midnight and C().pgLine or C().pgGold, A("pgGild"))
      call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
      call(rule, "SetSize", width, 1)
      y = y + 1
    end
  end
  if box.portrait ~= nil then
    -- a portrait (a boss's): its square centred in a band of its own, a gilt rule under it
    local sq = self:iconOf(box.portrait, Z.portrait)
    call(sq, "SetPoint", "TOP", self.content, "TOPLEFT", x + floor(width / 2), -(y + floor((Z.portraitH - Z.portrait) / 2)))
    rec.portrait = self.view.icons[#self.view.icons]
    y = y + Z.portraitH
    local rule = self:rect(self.view.midnight and C().pgLine or C().pgGold, A("pgGild"))
    call(rule, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(rule, "SetSize", width, 1)
    y = y + 1
  end
  if box.title then
    local band = self:rect(self.view.midnight and C().hubWin or C().pgGold, 1, "ARTWORK")
    call(band, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -y)
    call(band, "SetSize", width - 2, 26)
    local fs = self:fs("pgHead", self.view.midnight and C().pgGold or C().pgOnAccent)
    call(fs, "SetWidth", inner)
    call(fs, "SetJustifyH", "CENTER")
    call(fs, "SetPoint", "TOP", band, "TOP", 0, -6)
    call(fs, "SetText", box.title)
    rec.title = box.title
    y = y + 26
  end
  y = y + Z.boxPad
  if box.progress then y = self:progressBars(box.progress, x + Z.boxPad, y, inner) end
  if box.note then y = self:noteLine(box.note, x + Z.boxPad, y, inner) end
  -- (M1-236) labelShare: a box may name its own share for the labels (a writ's detail: its labels are short and its
  -- quest's name long)
  local labelW = floor(inner * (tonumber(box.labelShare) or (box.detail and 0.32 or Z.labelW)))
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
      local rule = self:rect(self.view.midnight and C().pgLine or C().pgGold, A("pgGild2"))
      call(rule, "SetPoint", "LEFT", fs, "RIGHT", 8, 0)
      if g.count then
        -- (M1-189) words at the line's end ("13 recipes"): the hairline stops before them
        local words = self:fs("pgLabel", C().pgDim)
        call(words, "SetPoint", "RIGHT", holder, "RIGHT", 0, 0)
        call(words, "SetText", WP.safe(g.count))
        call(rule, "SetPoint", "RIGHT", words, "LEFT", -8, 0)
      else
        call(rule, "SetPoint", "RIGHT", holder, "RIGHT", 0, 0)
      end
      call(rule, "SetHeight", 1)
      y = y + 12 + 5
    end
    local grec = { title = g.title, rows = {}, count = g.count }
    if g.entries then y = self:boxEntries(g.entries, x + Z.boxPad, y, inner, grec, rec) end   -- (M1-191)
    for ri, r in ipairs(g.rows) do
      local lh
      -- A linked item keeps its own value button, with the choice on the label.
      if r.choice and r.link then
        lh = self:moreLink(r.choice, x + Z.boxPad, y) - y - 8
      else
        local lab = self:fs("pgBoxLabel", C().pgDim)
        call(lab, "SetWordWrap", true)
        call(lab, "SetWidth", labelW - 4)
        call(lab, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + Z.boxPad + 4, -(y + 2))
        call(lab, "SetText", WP.safe(r.label))
        lh = heightOf(lab, "pgBoxLabel", labelW - 4)
      end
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
      if r.choice and not l then
        vh = self:moreLink(r.choice, vx - 4, y) - y - 8
        shown = r.choice.text
      elseif l and not WP.isEmpty(r.value) and not WP.linkText(r.value, l.kind, l.id, l.variant, l.quality) then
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
        if box.tooltip then call(vfs, "SetJustifyH", "RIGHT") end
        shown = itemPrice(r) or (l and WP.linkText(r.value, l.kind, l.id, l.variant, l.quality) or WP.val(r.value))
        call(vfs, "SetText", not l and K().rewardText(K().factReward[r.label], shown, not midnight()) or shown)
        if not r.copper and WP.isEmpty(r.value) then self.view.nodata = self.view.nodata + 1 end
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
    if g.lines then y = self:boxLines(g.lines, grec, x + Z.boxPad, y, inner) end
    rec.groups[#rec.groups + 1] = grec
  end
  y = y + Z.boxPad
  if doorBottom then x, y = x - doorWidth, max(y, doorBottom) end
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

-- Quest trees. Keep the chain index fixed beside the page's own scroll frame.
-- At minimum width the same rows open from a picker in the header.
local function at(frame, parent, x, y, w, h)
  call(frame, "ClearAllPoints")
  call(frame, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, -y)
  if h then call(frame, "SetSize", w, h) elseif w then call(frame, "SetWidth", w) end
  call(frame, "Show")
end

-- (M1-189) A list of link rows of a block's own (an item's "Used in", "Made with", "Ingredients", "Also found in"):
-- a row is { name, sub (a second, dim line), right (words at the right: a count, a chance), icon, link, item,
-- quality }. Every text has its own fixed place and width in the row, so a long name is cut by the game and nothing
-- is set beside another by a measured width. The list shows lines.cap rows and scrolls slim inside its block; the
-- wheel goes on to the page at either end; where it was scrolled to is kept with the visit (Back restores it).
local function boxLine(parent, r, w, h, row)
  local Sk = K()
  if not row.name then
    row.bg = Sk.rect(parent, C().pgLine2, "ARTWORK")
    row.icon = parent:CreateTexture(nil, "OVERLAY")
    row.name = Sk.text(parent, "pgBoxValue", C().pgText)
    row.sub = Sk.text(parent, "pgBoxLabel", C().pgDim)
    row.right = Sk.text(parent, "pgBoxValue", C().pgText)
    row.go = Sk.text(parent, "pgBoxValue", C().pgDim)
    call(row.right, "SetJustifyH", "RIGHT")
    call(row.go, "SetJustifyH", "RIGHT")
    for _, k in ipairs({ "name", "sub", "right", "go" }) do call(row[k], "SetWordWrap", false) end
  end
  local tx, side = 4, r.rightW or 44
  if r.icon ~= nil then
    local d = 18
    at(row.bg, parent, 3, floor((h - d) / 2), d, d)
    Sk.fill(row.bg, C().pgLine2, A("pgLine2"))
    call(row.icon, "ClearAllPoints")
    call(row.icon, "SetPoint", "TOPLEFT", row.bg, "TOPLEFT", 1, -1)
    call(row.icon, "SetPoint", "BOTTOMRIGHT", row.bg, "BOTTOMRIGHT", -1, 1)
    row.found = WP.paintIcon(row.icon, r.icon) ~= nil
    tx = 27
  else
    call(row.bg, "Hide")
    call(row.icon, "Hide")
    row.found = nil
  end
  local textW = max(20, w - tx - side - 18)
  local two = h >= 34
  at(row.name, parent, tx, (two and r.sub) and 4 or floor((h - 12) / 2), textW)
  Sk.ink(row.name, r.link and WP.linkInk(r.quality) or C().pgText)
  call(row.name, "SetText", WP.safe(r.name or ""))
  if two and r.sub then
    at(row.sub, parent, tx, 20, textW)
    call(row.sub, "SetText", WP.safe(r.sub))
  else call(row.sub, "Hide") end
  at(row.right, parent, w - side - 16, floor((h - 12) / 2), side)
  call(row.right, "SetText", r.right or "")
  at(row.go, parent, w - 14, floor((h - 12) / 2), 10)
  call(row.go, "SetText", r.link and WP.glyph("sep") or "")
  row.texts = { name = r.name, sub = (two and r.sub) or nil, right = r.right, go = r.link ~= nil }
end

function P:boxLines(lines, grec, x, y, width)
  local tables = self.model.tables or {}
  self.model.tables = tables
  if lines.loading then
    -- the recipes are still being read: one quiet line, the page's own loading word
    local fs = self:fs("pgBoxLabel", C().pgDim)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 4, -(y + 2))
    call(fs, "SetText", WP.loading())
    self.view.loading = (self.view.loading or 0) + 1
    grec.loading = true
    return y + 18
  end
  local slot = "lines:" .. tostring(lines.slot)
  local b = tables[slot] or {}
  tables[slot] = b
  self.boxLists = self.boxLists or {}
  local list = self.boxLists[lines.slot]
  if not list then
    list = NS.WikiList.create(self.content, { look = (self.view.midnight or self.model.questIndex) and "hub" or "parchment",
      midnight = self.view.midnight, footer = false, header = false, flush = true, rowRule = true, rowH = lines.rowH })
    self.boxLists[lines.slot] = list
  end
  local page, visit = self, self.model.visit
  local side = 44
  for _, r in ipairs(lines.rows) do if r.right and #r.right > 7 then side = 86 break end end
  for _, r in ipairs(lines.rows) do r.rightW = side end
  list.rowH = lines.rowH or 36
  list.opts = { header = false, footer = false, flush = true, rowRule = true, midnight = self.view.midnight,
    bookmark = b, rememberOffset = true,
    wide = function() return boxLine end,
    itemOf = function(r) return r.item end,
    tip = function(r) if not r.item then return { r.name, r.sub } end end,
    onRow = function(r)
      b.index, b.id = nil, nil                    -- a row here is a link, never a choice kept on the page
      if not r.link or (visit and NS.Wiki.visit() ~= visit) then return end
      WP.openLink(r.link.kind, r.link.id, r.link.variant, r.link.tab)
    end,
    wheel = function(l, delta)
      local d = -(tonumber(delta) or 0)
      if not l:Scroll(d * 2) then page:Scroll(d * WP.SIZE.wheel) end
    end }
  list.cols = { { key = "name", min = 40, flex = 1 } }
  list:SetHeader(false)
  list:SetRows(lines.rows)
  call(list.frame, "ClearAllPoints")
  call(list.frame, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  call(list.frame, "Show")
  local shown = min(#lines.rows, lines.cap or 5)
  list:Layout(width, shown * list.rowH)
  list:ScrollTo(b.offset or 0)
  list.paintedFor = self.view
  grec.list, grec.lines = list, lines.rows
  return y + shown * list.rowH
end
-- the lists of the last layout that this one did not draw
function P:hideBoxLists()
  for _, list in pairs(self.boxLists or {}) do
    if list.paintedFor ~= self.view then
      list.paintedFor = nil
      call(list.frame, "Hide")
      list.opts = {}
      list:SetRows({})
    end
  end
end
-- "Also found in" (M1-189): the containers that are items, under the sources table and above its map
function P:alsoFound(a, x, y, width)
  local also = a and a.also
  if not (also and #also.rows > 0) then return y end
  y = self:sectionHead(also.title, x, y + 6, width)
  local grec = { title = also.title, rows = {} }
  y = self:boxLines({ slot = "also", rows = also.rows, cap = also.cap, rowH = 24 }, grec, x, y, width)
  self.view.also = grec
  return y + 6
end

local function groupRow(parent, g, w, h, row)
  if not row.name then
    row.name = K().text(parent, "pgFact", C().pgText)
    row.giver = K().text(parent, "pgSub", C().pgDim)
    row.level = K().text(parent, "pgSub", C().pgDim)
    row.count = K().text(parent, "pgFact", C().pgGold)
    call(row.level, "SetJustifyH", "RIGHT")
    call(row.count, "SetJustifyH", "RIGHT")
  end
  at(row.name, parent, 7, 5, w - 106)
  at(row.giver, parent, 7, 22, w - 106)
  at(row.level, parent, w - 99, 13, 49)
  at(row.count, parent, w - 44, 13, 36)
  call(row.name, "SetText", g.name)
  call(row.giver, "SetText", g.giver)
  call(row.level, "SetText", g.levels)
  call(row.count, "SetText", #g.nodes)
end

local function treeList(parent, zones, onRow, picked)
  local list = NS.WikiList.create(parent, {
    look = midnight() and "hub" or "parchment", midnight = midnight(), rowH = zones and 23 or 42,
    rowRule = true, footer = false, flush = true, onRow = onRow, picked = picked,
    empty = "No matches", columns = zones and {
      { key = "text", title = "Choose a zone", min = 80, flex = 1, sortable = false }
    } or {
      { key = "name", title = "Quest chain", min = 90, flex = 1, sortable = false },
      { key = "levels", title = "Level", width = 49, sortable = false, align = "RIGHT" },
      { key = "count", title = "Quests", width = 50, sortable = false, align = "RIGHT" }
    },
  })
  if not zones then
    list.opts.wide = function() return groupRow end
    list.opts.tip = function(g) return { g.name, g.giver } end
  end
  return list
end

local function revealMatch(page, id)
  for _, card in ipairs(page.view.tree.cards) do
    if (not id and page.treeUI.matches[card.id]) or card.id == id then
      local room = page.h - page.headH
      if card.y < page.scroll then page:ScrollTo(card.y - 6)
      elseif card.y + card.h > page.scroll + room then page:ScrollTo(card.y + card.h - room + 6) end
      return
    end
  end
end

local function chooseGroup(page, g)
  local t = page.model.questTrees
  t.mark.group, t.mark.focus = g.key, nil
  page:ScrollTo(0)
  page:Layout()
  revealMatch(page)
end

local function treeMenu(page, zones)
  local ui, t = page.treeUI, page.model.questTrees
  local key = zones and "places" or "chains"
  local button = zones and ui.zone or ui.jump
  if not ui[key] then
    local menu = treeList(page.frame, zones, function(r)
      NS.Window.popupClose(ui[key].frame)
      call(ui[key].frame, "Hide")
      if zones then WP.openLink("questTrees", r.value) else chooseGroup(page, r) end
    end, function(r)
      local mark = page.model.questTrees.mark
      return (zones and mark.zone == r.value) or (not zones and mark.group == r.key)
    end)
    call(K().rect(menu.frame, C().pgPaper, "BACKGROUND", -8), "SetAllPoints", menu.frame)
    K().edge(menu.frame, C().pgLine)
    ui[key] = menu
  end
  local menu = ui[key]
  local rows = zones and t.zones or ui.groups
  menu:SetRows(rows)
  menu:Layout(zones and 248 or 360, min(page.h - 86, (#rows * menu.rowH) + menu.headH))
  for i, row in ipairs(rows) do
    if menu.opts.picked(row) then menu:ScrollTo(i - 2) break end
  end
  call(menu.frame, "ClearAllPoints")
  call(menu.frame, "SetPoint", "TOPLEFT", button, "BOTTOMLEFT", 0, -3)
  call(menu.frame, "Show")
  NS.Window.popup(menu.frame)
end

local function openStep(page, id)
  local t = page.model.questTrees
  t.mark.focus = id
  call(page.treeUI.find, "ClearFocus")
  WP.openLink("quest", id)
end

-- The edit box owns these keys only after a click. Enter first selects a
-- match in context, then opens it. Never capture the game's keyboard.
function P:treeKey(key)
  local ui, t = self.treeUI, self.model.questTrees
  local b, g = t.mark, ui.groups[ui.index]
  if not g then return end
  local step = (key == "UP" or key == "PAGEUP") and -1 or 1
  if key == "LEFT" then b.focus = nil self:Layout() return end
  if not b.focus and key ~= "ENTER" and key ~= "RIGHT" then
    local i = key == "HOME" and 1 or key == "END" and #ui.groups or ui.index + step
    if ui.groups[i] then chooseGroup(self, ui.groups[i]) end
    return
  end
  local cards = self.view.tree.cards
  local index
  for i, card in ipairs(cards) do if card.id == b.focus then index = i break end end
  if index and key == "ENTER" then return openStep(self, b.focus) end
  if key == "HOME" then index = 1
  elseif key == "END" then index = #cards
  elseif index then index = max(1, min(#cards, index + step))
  else
    for i, card in ipairs(cards) do if ui.matches[card.id] then index = i break end end
  end
  local card = cards[index or 1]
  b.focus = card.id
  self:Layout()
  revealMatch(self, b.focus)
end

local function treeControls(page)
  local ui = { frame = CreateFrame("Frame", nil, page.head) }
  call(ui.frame, "SetAllPoints", page.head)
  ui.zone = K().chip(ui.frame, "", function() treeMenu(page, true) end)
  ui.jump = K().chip(ui.frame, "", function() treeMenu(page, false) end)
  ui.list = treeList(page.frame, false, function(g) chooseGroup(page, g) end,
    function(g) return page.model.questTrees.mark.group == g.key end)
  local eb = K().editBox(ui.frame, "input", 202, 22, midnight() and C() or nil)
  ui.find = eb
  ui.hint = K().text(eb, "pgSub", C().pgDim)
  call(ui.hint, "SetPoint", "LEFT", eb, "LEFT", 6, 0)
  call(ui.hint, "SetText", "Quest, giver, zone or ID")
  call(eb, "SetMaxLetters", 64)
  call(eb, "SetScript", "OnEscapePressed", function() call(eb, "ClearFocus") end)
  call(eb, "SetScript", "OnTextChanged", function(_, user)
    local t = page.model.questTrees
    if not user or not t then return end
    local ok, text = call(eb, "GetText")
    if ok then
      t.mark.query, t.mark.group, t.mark.focus, t.mark.offset = text, nil, nil, 0
      page:ScrollTo(0)
      page:Layout()
      revealMatch(page)
    end
  end)
  call(eb, "SetScript", "OnArrowPressed", function(_, key) page:treeKey(key) end)
  call(eb, "SetScript", "OnKeyDown", function(_, key)
    if key == "HOME" or key == "END" or key == "PAGEUP" or key == "PAGEDOWN" then page:treeKey(key) end
  end)
  call(eb, "SetScript", "OnEnterPressed", function() page:treeKey("ENTER") end)
  return ui
end

local function treeChip(b, text, x, width, frame)
  local fs = K().state[b].fs
  call(fs, "SetWidth", width - 18)
  call(fs, "SetWordWrap", false)
  K().setLabel(b, text)
  if midnight() then
    local s = K().state[b]
    function s.paint()
      K().fill(s.bg, s.hover and C().hubPanel2 or C().hubWell)
      K().edgeColour(s.edge, s.hover and C().pgGold or C().pgLine)
      K().ink(s.fs, C().pgText)
    end
    s.paint()
  end
  local s = K().state[b]
  if not s.arrow then
    s.arrow = {}
    for j = 1, 3 do
      local bar = K().rect(b, C().pgGold, "ARTWORK")
      call(bar, "SetPoint", "RIGHT", b, "RIGHT", -10 + j, j - 2)
      call(bar, "SetSize", j * 2 + 1, 1)
      s.arrow[j] = bar
    end
  end
  call(fs, "SetJustifyH", "LEFT")
  K().place(b, "TOPLEFT", frame, "TOPLEFT", x, -8)
  call(b, "Show")
end

local function treeCard(page, n, x, y, w, explicit)
  local view, b = page.view.tree, page.model.questTrees.mark
  local btn = page:take("step", function()
    local button = CreateFrame("Button", nil, page.content)
    local r = { edge = K().edge(button, C().pgLine), bg = K().rect(button, C().pgCard) }
    page.steps[button] = r
    call(r.bg, "SetAllPoints", button)
    call(K().rect(button, C().pgLink, "HIGHLIGHT", nil, .13), "SetAllPoints", button)
    r.level = K().text(button, "pgFact", C().pgGold)
    r.title = K().text(button, "pgHead", C().pgText)
    r.giver = K().text(button, "pgSub", C().pgDim)
    r.extra = K().text(button, "pgSub", C().pgGold)
    call(button, "SetScript", "OnClick", function() openStep(page, r.id) end)
    call(button, "SetScript", "OnEnter", function()
      K().tipShow(button, { r.name .. "  #" .. r.id, "Open quest" })
    end)
    call(button, "SetScript", "OnLeave", K().tipHide)
    call(button, "SetScript", "OnHide", K().tipHide)
    return button
  end)
  local r = page.steps[btn]
  r.id, r.name = n.id, n.name
  local hit = b.query and b.query ~= "" and page.treeUI.matches[n.id]
  K().edgeColour(r.edge, b.focus == n.id and C().pgGold or (hit and C().pgLink or C().pgLine))
  local selected = midnight() and C().hubPanel2 or C().pgPanel
  K().fill(r.bg, b.focus == n.id and selected or C().pgCard)
  local function line(fs, role, text, top)
    at(fs, btn, 37, top, w - 44)
    call(fs, "SetWordWrap", true)
    call(fs, "SetText", text)
    return top + heightOf(fs, role, w - 44) + 2
  end
  at(r.level, btn, 6, 8, 25)
  call(r.level, "SetJustifyH", "CENTER")
  call(r.level, "SetText", n.level or "?")
  local title = n.name
  if explicit then title = title .. "  #" .. n.id
  elseif n.number then title = title .. "  " .. n.number end
  local h = line(r.title, "pgHead", title, 6)
  local giver = (n.side and (n.side .. " · ") or "") .. n.giver .. (n.start and (" · " .. n.start) or "")
  if n.outside then giver = giver .. paint(" · Filed in " .. n.outside, C().pgLink) end
  h = line(r.giver, "pgSub", giver, h)
  if explicit and #n.before > 0 then
    local needed, alt = {}, {}
    for _, id in ipairs(n.any) do alt[id] = true end
    for _, id in ipairs(n.before) do if not alt[id] then needed[#needed+1] = "#" .. id end end
    if #n.any > 0 then needed[#needed+1] = "one of #" .. table.concat(n.any, ", #") end
    h = line(r.extra, "pgSub", "Needs " .. table.concat(needed, " and "), h)
  else call(r.extra, "Hide") end
  h = max(48, h + 4)
  at(btn, page.content, x, y, w, h)
  view.cards[#view.cards+1] = { id = n.id, x = x, y = y, w = w, h = h, button = btn }
  return h
end

local function drawTree(page, g, x, width)
  local mid = x + floor(width / 2)
  local paired, single = min(305, floor((width - 16) / 2)), min(395, width)
  local gap = floor(paired / 2) + 8
  local y = 8
  local function bar(left, top, w, h, ink)
    if h > 0 and w > 0 then at(page:rect(ink, 1), page.content, left, top, w, h) end
  end
  local function down(center, top, h, ink)
    bar(center, top, 1, h, ink)
    for j = 1, 3 do bar(center - j, top + h - j - 1, j * 2 + 1, 1, ink) end
  end
  local function fork(label, join)
    local ink, height = C().pgGold, 32
    local fs = page:fs("pgSub", ink)
    call(fs, "SetText", label)
    local span = math.ceil(K().textWidth(fs, "pgSub") / 2)
    local half = floor(height / 2)
    at(fs, page.content, mid - span, y + half - floor(heightOf(fs, "pgSub") / 2))
    for _, side in ipairs({ -1, 1 }) do
      local center = mid + side * gap
      bar(side < 0 and center or mid + span + 6, y + half, gap - span - 6, 1, ink)
      if join then bar(center, y, 1, half, ink)
      else down(center, y + half, half, ink) end
    end
    if join then down(mid, y + half + 7, half - 7, ink)
    else bar(mid, y, 1, half - 7, ink) end
    y = y + height
  end
  local heading = page:fs("pgHead", C().pgGold)
  at(heading, page.content, x, y, width)
  call(heading, "SetWordWrap", true)
  local elsewhere = g and #g.nodes - g.home or 0
  call(heading, "SetText", g and (g.name .. paint(" · " .. g.home .. " in " .. page.model.questTrees.zone
    .. (elsewhere > 0 and (" · " .. elsewhere .. " elsewhere") or ""), C().pgDim)) or "No matching quests")
  y = y + heightOf(heading, "pgHead", width) + 12
  if not g then return y end
  if not g.rows then
    for _, n in ipairs(g.nodes) do
      y = y + treeCard(page, n, mid - floor(single / 2), y, single, g.complex) + 6
    end
    return y
  end
  for i, row in ipairs(g.rows) do
    if #row == 1 then
      if i > 1 and #g.rows[i - 1] == 1 then down(mid, y, 16, C().pgLink) y = y + 16 end
      y = y + treeCard(page, row[1][1], mid - floor(single / 2), y, single)
    else
      if i > 1 then fork(row.join == "both" and "Complete both paths" or "Opens both", false) end
      local ends = {}
      for j, arm in ipairs(row) do
        local center, top = mid + (j == 1 and -gap or gap), y
        for k, n in ipairs(arm) do
          if k > 1 then down(center, top, 16, C().pgLink) top = top + 16 end
          top = top + treeCard(page, n, center - floor(paired / 2), top, paired)
        end
        ends[j] = top
      end
      y = max(ends[1], ends[2])
      if row.join then
        for j, bottom in ipairs(ends) do bar(mid + (j == 1 and -gap or gap), bottom, 1, y - bottom, C().pgGold) end
        fork(row.join == "both" and "Both required" or "Either start", true)
      end
    end
  end
  return y
end

function P:questTrees(t, width)
  self.treeUI = self.treeUI or treeControls(self)
  self.steps = self.steps or {}
  self.pools.step = self.pools.step or {}
  local ui, b = self.treeUI, t.mark
  local wide = width >= 925
  local indexW = wide and min(384, floor(width * .32)) or 0
  local groups, matches = NS.WikiQuest.treeMatches(t, b.query)
  local index = 1
  for i, g in ipairs(groups) do if g.key == b.group then index = i break end end
  local g = groups[index]
  local changed = ui.mark ~= b or ui.query ~= b.query
  local moved = ui.index ~= index and not changed
  local off = changed and (b.offset or 0) or ui.list.off
  ui.groups, ui.matches, ui.index, ui.mark, ui.query = groups, matches, index, b, b.query
  if b.focus then
    local found
    for _, n in ipairs(g and g.nodes or {}) do if n.id == b.focus then found = true break end end
    if not found then b.focus = nil end
  end
  b.group = g and g.key
  self.view.tree = { cards = {}, compact = not wide, group = b.group, focus = b.focus, matches = matches }
  call(ui.frame, "Show")
  call(self.title, "SetWidth", 132)
  local field = min(252, floor(width * .28))
  at(ui.find, ui.frame, width - field - 6, 7, field, 23)
  local _, text = call(ui.find, "GetText")
  if text ~= (b.query or "") then call(ui.find, "SetText", b.query or "") end
  call(ui.hint, b.query and b.query ~= "" and "Hide" or "Show")
  local free = width - field - 170
  local zw = wide and 204 or floor(free * .40)
  treeChip(ui.zone, t.zone, 150, zw, ui.frame)
  if wide then
    call(ui.jump, "Hide")
    at(ui.list.frame, self.frame, 0, self.headH)
    ui.list:SetRows(groups)
    ui.list:Layout(indexW, self.h - self.headH)
    if moved then
      off = min(off, index - 1)
      off = max(off, index - ui.list:tailFit())
    end
    ui.list:ScrollTo(off)
  else
    call(ui.list.frame, "Hide")
    treeChip(ui.jump, g and g.name or "Choose a chain", 158 + zw, free - zw - 8, ui.frame)
  end
  return drawTree(self, g, indexW + 12, width - indexW - 24)
end

-- A second clipped column lives beside the page, never in its scroll child.
-- Reuse the page's pooled table, search field, map and fact painters. Only
-- the host page pumps data. Repainting either column keeps its own focus.
local function rosterControls(rail, data, x, y, width)
  local Sk = K()
  local b = data.book
  if not rail.menus then
    rail.values = {}
    rail.menus = NS.Filters.create(rail.content, {
      keys = { "instance", "floor" }, values = rail.values, single = { instance = true, floor = true }, beside = true,
      anyText = { instance = "All instances", floor = "All floors" },
      defs = { instance = { key = "instance", title = "Instance", kind = "set" },
        floor = { key = "floor", title = "Floor", kind = "set" } },
      beforeOpen = function()
        if rail.results and rail.results.typing then call(rail.results.find, "ClearFocus") end
      end,
      onChange = function(spec)
        local m = rail.model
        if not m or NS.Wiki.model().encounter ~= m.data then return end
        local state, scope = m.data.book, spec.filters.instance or "all"
        if scope == state.scope then state.floor = spec.filters.floor else state.floor = nil end
        state.scope, state.offset, state.index, state.id, state.visible = scope, 0, nil, nil, false
        rail.results:ScrollTo(0)
        rail.menus.close()
        NS.Wiki.refresh()
      end,
    })
  end
  local menus = rail.menus
  rail.values.instance, rail.values.floor = data.scope, data.floors
  menus.set({ filters = { instance = not data.all and b.scope or nil, floor = b.floor } })
  call(menus.frame, "ClearAllPoints")
  call(menus.frame, "SetPoint", "TOPLEFT", rail.content, "TOPLEFT", x, -y)
  call(menus.frame, "SetSize", width, 24)
  local function chip(key, left, w, value, fallback)
    local ch = menus.chip(key)
    local text = fallback
    for _, opt in ipairs(rail.values[key]) do if opt.value == value then text = opt.text end end
    Sk.setLabel(ch.b, text)
    Sk.setOn(ch.b, value ~= nil and value ~= "all")
    call(ch.fs, "SetWidth", w - 18)
    call(ch.fs, "SetJustifyH", "LEFT")
    call(ch.fs, "SetWordWrap", false)
    Sk.place(ch.b, "TOPLEFT", menus.frame, "TOPLEFT", left, 0)
    call(ch.b, "Show")
    call(ch.fs, "Show")
  end
  chip("instance", 0, width - 84, b.scope, "All instances")
  chip("floor", width - 80, 80, b.floor, "All floors")
end

local function rosterLayout(rail)
  local m = rail.model
  if not m then return end
  local data, width = m.data, rail.w - WP.SIZE.scrollW - 16
  rail.used = {}
  rail.view = { midnight = midnight() == true, lists = {}, maps = {}, linkRows = {}, icons = {}, pickers = {}, nodata = 0 }
  rail.headH = 1
  call(rail.head, "Hide")
  call(rail.head, "SetHeight", 1)
  call(rail.content, "SetWidth", rail.w - WP.SIZE.scrollW)
  local y = rail:sectionHead("Encounters", 8, 8, width)
  rosterControls(rail, data, 8, y, width)
  local sec = m.section
  y, rail.results = rail:list(sec, 8, y + 28, width)
  rail.view.lists[1] = rail.results
  if m.map then
    local map = m.map
    if map.picker then y = y + rail:picker(map.picker, 8, y, width) end
    y = rail:mapBlock({ map = map.map, height = max(NS.Map.MIN_H, min(170, floor(width * 0.66))) }, 8, y, width)
    local live = not (NS.Hub and NS.Hub.liveMap and not NS.Hub.liveMap())
    y = rail:noteLine(live and "Click map to open  ·  Approximate" or "Approximate", 8, y, width)
  end
  rail.contentH = rail:infobox(m.box, 8, y, width) + 8
  call(rail.content, "SetHeight", rail.contentH)
  rail:hideRest()
  rail:freeLists()
  rail:ScrollTo(rail.scroll)
end

function P:encounterColumn(m)
  if not (m and m.encounter) then
    if self.rail and self.rail.model then
      local rail = self.rail
      rail.menus.close()
      rail:Show(nil)
      rail:freeLists()
      call(rail.frame, "Hide")
    end
    return 0
  end
  local width = max(NS.Map.MIN_W + WP.SIZE.scrollW + 16, min(328, floor(self.w * 0.27)))
  if not self.rail then
    self.rail = WP.create(self.frame)
    self.rail.Layout = rosterLayout
    call(self.rail.frame, "SetScript", "OnUpdate", nil)
  end
  local rail, data = self.rail, m.encounter
  rail.w, rail.h = width, self.h
  call(rail.frame, "ClearAllPoints")
  call(rail.frame, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", 0, 0)
  call(rail.frame, "SetSize", width, self.h)
  call(rail.frame, "Show")
  local cols = {
    { key = "floor", width = 30, text = function(r) return r.floor == "-" and "" or ("F" .. r.floor) end },
    { key = "name", min = 150, flex = 1, text = function(r) return r.order .. ". " .. r.name end },
  }
  if width >= 310 then
    cols[3] = { key = data.all and "instance" or "hint", width = 106, align = "RIGHT" }
  end
  local section = { slotKey = "roster", roster = data, rows = data.rows, columns = cols,
    searchColumns = { { key = "words", text = function(r) return r.words or r.name end } },
    link = NS.WikiDungeon.bossLink, tip = function(r) return { r.instance, r.hint } end,
    empty = "No matching fights." }
  -- Show uses table identity to distinguish a refresh from a new visit.
  -- Keep the editor active while indexing adds matches or the window resizes.
  local same = rail.model and rail.model.visit == m.visit and rail.model.data.book == data.book
  local tables = same and rail.model.tables or { roster = data.book, scroll = data.book.scroll }
  if not same and rail.menus then rail.menus.close() end
  local map = m.sections[1].kind == "map" and m.sections[1] or nil
  rail:Show({ data = data, section = section, sections = {}, map = map, box = m.infobox,
    visit = m.visit, tables = tables }, same)
  self.view.encounter = rail.view
  return width
end

-- A fixed creature header. Reuse the edit box even across data refreshes.
local function profileHeader(page)
  local Sk, ink = K(), C()
  local root = CreateFrame("Frame", nil, page.head)
  local ui = { root = root, cells = {}, slot = CreateFrame("Frame", nil, root) }
  call(root, "SetAllPoints", page.head)
  local function line(parent, role, colour)
    local fs = Sk.text(parent, role, colour)
    call(fs, "SetWordWrap", false)
    return fs
  end
  ui.name = line(root, "pgTitle", ink.pgTitle)
  ui.role = line(root, "pgBody", ink.pgText)
  ui.line = line(root, "pgSub", ink.pgDim)
  ui.count = line(root, "pgNote", ink.pgText)
  call(ui.count, "SetJustifyH", "RIGHT")
  ui.zone, ui.zoneText = WP.link(root, "", nil, nil, "pgFact")
  for i = 1, 6 do
    local b = CreateFrame("Frame", nil, root)
    local c = { frame = b, label = line(b, "pgNote", ink.pgDim), value = line(b, "pgFact", ink.pgText) }
    local rule = Sk.rect(b, ink.hubLine)
    at(rule, b, 0, 0, 1, 37)
    call(b, "SetScript", "OnEnter", function() if c.tip then Sk.tipShow(b, c.tip) end end)
    call(b, "SetScript", "OnLeave", Sk.tipHide)
    ui.cells[i] = c
  end
  -- Lift the editor and both arrows together, so all three remain clickable
  -- above the window's outside-click catcher while matches are open.
  local controls = CreateFrame("Frame", nil, root)
  ui.controls = controls
  local box = Sk.editBox(controls, "input", 180, 23, ink)
  ui.find = box
  ui.hint = line(box, "small", ink.pgDim)
  ui.match = line(root, "small", ink.pgLink)
  local function live()
    return ui.profile and page.view.profile == ui.profile and NS.Wiki.visit() == ui.visit
  end
  local function dismiss()
    NS.Window.liftSearchBox(controls, false)
    ui.matches, ui.index, ui.pending = nil, nil, nil
    if ui.menu then ui.menu:SetRows({}) end
    call(ui.match, "SetText", "")
    call(box, "ClearFocus")
  end
  function ui.close()
    if ui.menu and NS.Window.popupClose(ui.menu.frame) then return end
    if ui.index then dismiss() end
  end
  local function open()
    local row = ui.matches and ui.matches[ui.which]
    if not live() or not row then return end
    ui.close()
    if row.id ~= ui.profile.id then NS.Hub.go("creature", row.id, "m" .. ui.map) end
  end
  local function showMatches()
    if not ui.menu then
      local list = NS.WikiList.create(controls, { look = "hub", midnight = true, header = false, footer = false,
        rowH = 22, columns = {
          { key = "name", title = "Name", min = 168, flex = 1 },
          { key = "family", title = "Family", width = 95 },
          { key = "rank", title = "Rank", width = 70 },
          { key = "level", title = "Level", width = 66, align = "RIGHT" },
        },
        picked = function(_, i) return i == ui.which end,
        onRow = function(row, i)
          if ui.matches and ui.matches[i] == row then ui.which = i open() end
        end })
      ui.menu = list
      call(list.frame, "Hide")
      call(Sk.rect(list.frame, ink.hubPanel, "BACKGROUND"), "SetAllPoints", list.frame)
      Sk.edge(list.frame, ink.hubLine)
      call(list.frame, "SetClampedToScreen", true)
      call(list.frame, "SetPoint", "TOPLEFT", controls, "BOTTOMLEFT", 0, -23)
    end
    local list = ui.menu
    if NS.Window.popupShown() ~= list.frame then
      if not NS.Window.popup(list.frame, dismiss) then return end
      NS.Window.liftSearchBox(controls, true)
    end
    local rows = ui.matches or {}
    if list.rows ~= rows then
      list:SetRows(rows)
      list:Layout(448, max(1, min(#rows, 8) * list.rowH))
    end
    if #rows == 0 then return end
    if ui.which <= list.off then list:ScrollTo(ui.which - 1)
    elseif ui.which > list.off + list.visible then list:ScrollTo(ui.which - list.visible) end
    list:paintRows()
  end
  local function highlight(delta, cycle)
    if not live() or not ui.map then return end
    if not ui.index or not ui.index.ready then
      ui.pending = cycle and delta or nil
      call(ui.match, "SetText", "Reading zone...")
      if not ui.index then ui.index = NS.WikiCreature.localIndex(ui.map, ui.profile.person) end
      if not ui.index then call(ui.match, "SetText", "Zone unavailable") end
      if not cycle then showMatches() end
      return
    end
    if not ui.matches or cycle then
      ui.matches = ui.index.matches(ui.query)
      ui.which = 1
      if cycle or ui.query == "" then
        for i, r in ipairs(ui.matches) do if r.id == ui.profile.id then ui.which = i break end end
      end
      if cycle and ui.matches[ui.which] and ui.matches[ui.which].id ~= ui.profile.id then
        ui.which = delta > 0 and 0 or 1
      end
    end
    if #ui.matches == 0 then
      call(ui.match, "SetText", "No matches")
      if not cycle then showMatches() end
      return
    end
    ui.which = (ui.which - 1 + delta) % #ui.matches + 1
    call(ui.match, "SetText", ui.which .. " / " .. #ui.matches .. "   " .. (ui.profile.person and "People" or "Monsters"))
    if cycle then open() else showMatches() end
  end
  function ui.pump()
    if not live() or not ui.index or ui.index.ready then return end
    if not ui.index.step() then
      local delta = ui.pending
      ui.pending = nil
      if ui.index.ready then highlight(delta or 0, delta ~= nil)
      else ui.index = nil call(ui.match, "SetText", "Zone unavailable") end
    end
  end
  ui.prev = Sk.chip(controls, "<", function() highlight(-1, true) end)
  ui.next = Sk.chip(controls, ">", function() highlight(1, true) end)
  call(box, "SetMaxLetters", 48)
  call(box, "SetScript", "OnEditFocusGained", function() highlight(0) end)
  call(box, "SetScript", "OnTextChanged", function(_, user)
    if not live() or not user then return end
    local _, query = call(box, "GetText")
    ui.query, ui.matches = query or "", nil
    ui.profile.state.localQuery = ui.query
    call(ui.hint, ui.query == "" and "Show" or "Hide")
    highlight(0)
  end)
  call(box, "SetScript", "OnArrowPressed", function(_, key)
    if key == "UP" or key == "DOWN" then highlight(key == "UP" and -1 or 1) end
  end)
  call(box, "SetScript", "OnKeyDown", function(_, key)
    if not ui.matches or #ui.matches == 0 then return end
    local i = ui.which
    if key == "HOME" then i = 1
    elseif key == "END" then i = #ui.matches
    elseif key == "PAGEUP" then i = max(1, i - ui.menu.visible)
    elseif key == "PAGEDOWN" then i = min(#ui.matches, i + ui.menu.visible)
    else return end
    highlight(i - ui.which)
  end)
  call(box, "SetScript", "OnEnterPressed", open)
  call(box, "SetScript", "OnEscapePressed", function()
    -- Escape always hands the keyboard back, even with no match list open
    -- (no map row yet, or a page that has since been left).
    if live() then
      ui.close()
      ui.query, ui.profile.state.localQuery = "", nil
      call(box, "SetText", "")
      call(ui.hint, "Show")
    end
    call(box, "ClearFocus")
  end)
  ui.more = Sk.chip(root, "Preview", function()
    if not live() then return end
    page.model.tables.detail = not page.model.tables.detail
    page:Layout()
  end)
  return ui
end

function P:profileHead(p, mapOnly)
  self.creatureUI = self.creatureUI or profileHeader(self)
  local ui, width = self.creatureUI, self.w
  local row = p.points[p.point]
  local map = row and row.map
  if ui.pending and ui.profile and ui.profile.key ~= p.key and NS.Wiki.current().tab then ui.close() end
  local changed = ui.visit ~= self.model.visit or ui.map ~= map or (ui.profile and ui.profile.person ~= p.person)
  if changed then
    ui.close()
    if ui.visit == self.model.visit and ui.map ~= map then p.state.localQuery = nil end
    ui.query = p.state.localQuery or ""
    call(ui.find, "SetText", ui.query)
    call(ui.match, "SetText", "")
  end
  ui.visit, ui.map, ui.profile = self.model.visit, map, p
  call(ui.root, "Show")
  local mapW = row and min(286, floor(width * .285)) or 0
  local left = min(410, floor((width - mapW) * .46))
  if #p.stats == 0 then left = min(480, width - mapW - 12) end
  local x = 12
  if left > 315 and self.model.infobox.model then
    local h = self:modelBand(self.model.infobox.model, x, 15, 60, ui.root)
    if h > 0 then x = x + 68 end
  else self.mdlY = nil end
  at(ui.name, ui.root, x, 12, left - x - 6)
  at(ui.role, ui.root, x, 42, left - x - 6)
  at(ui.line, ui.root, x, 62, left - x - 6)
  call(ui.name, "SetText", WP.safe(self.model.title))
  call(ui.role, "SetText", WP.safe(p.role))
  call(ui.line, "SetText", WP.safe(p.line))
  local cols = #p.stats > 4 and 3 or 2
  local cw = floor((width - left - mapW - 16) / cols)
  local small = cw < 107 and #p.stats > 4
  if small then cols, cw = 2, floor((width - left - mapW - 16) / 2) end
  for i, c in ipairs(ui.cells) do
    local a = p.stats[i]
    if a then
      local cy = (small and 6 or 20) + floor((i - 1) / cols) * (small and 44 or 54)
      at(c.frame, ui.root, left + (i - 1) % cols * cw, cy, cw, 38)
      at(c.label, c.frame, 8, 1, cw - 10)
      at(c.value, c.frame, 8, 18, cw - 10)
      call(c.label, "SetText", a.label)
      call(c.value, "SetText", WP.safe(tostring(a.value)))
      c.tip = a.tip or { { text = a.label }, { text = tostring(a.value) } }
      call(c.frame, "EnableMouse", true)
    end
    call(c.frame, a and "Show" or "Hide")
  end
  for _, k in ipairs({ "slot", "zone", "zoneText", "count", "find", "match", "prev", "next" }) do
    call(ui[k], row and "Show" or "Hide")
  end
  p.map = nil
  if row then
    p.map = { map = map, zone = row.zone, label = row.zone, profile = true, marks = row.marks,
      visit = ui.visit }
    if not p.noPoint then p.map.point, p.map.x, p.map.y = row.id, row.x, row.y end
    at(ui.slot, ui.root, width - mapW - 9, 6, mapW, 111)
    if changed or ui.point ~= p.map.point or ui.mapW ~= mapW or ui.marks ~= row.marks then
      WP.mapSlot(ui.slot, p.map)
      ui.point, ui.mapW, ui.marks = p.map.point, mapW, row.marks
    end
    self.view.maps[1] = p.map
    WP.retarget(ui.zone, ui.zoneText, row.zone, "place", map)
    at(ui.zoneText, ui.slot, 0, 115, mapW - 94)
    at(ui.count, ui.slot, mapW - 93, 115, 93)
    call(ui.count, "SetText", row.count == 1 and row.at or row.count .. " locations")
    at(ui.controls, ui.root, 12, 87, left - 20, 23)
    K().place(ui.prev, "TOPLEFT", ui.controls, "TOPLEFT", 0, -1)
    K().place(ui.next, "TOPRIGHT", ui.controls, "TOPRIGHT", 0, -1)
    at(ui.find, ui.controls, 30, 0, left - 80)
    at(ui.hint, ui.find, 5, 5, left - 90)
    call(ui.hint, "SetText", "Find in " .. row.zone)
    call(ui.hint, ui.query == "" and "Show" or "Hide")
    at(ui.match, ui.root, 12, 115, left - 16)
  elseif changed then
    if NS.WikiMap then NS.WikiMap.thumb(ui.slot, {}) end
    WP.retarget(ui.zone, ui.zoneText, "", nil, nil)
  end
  if mapOnly then return end
  local narrow = width < 700 and p.roles[p.key]
  call(ui.more, narrow and "Show" or "Hide")
  if narrow then
    K().setLabel(ui.more, self.model.tables.detail and "Close" or "Preview")
    K().place(ui.more, "TOPRIGHT", ui.root, "TOPRIGHT", -8, -146)
  end
  return 146 + self:tabBar(self.head, "htab", p.tabs, 8, 146, width - (narrow and 102 or 16))
end

local selectionTitle = { Drops = "Selected drop", Quests = "Selected quest", Locations = "Selected location",
  Sells = "Selected item", Teaches = "Selected lesson", Abilities = "Selected ability" }

function P:profileSummary(p, x, y, width)
  local rec = self.view.sections[1]
  local list = rec and rec.list
  local s = p.roles[p.key]
  local ui = self.creatureUI
  local reset = list and not s.acquisition and list.query and list.query ~= ""
  if reset then
    if not ui.clearFilter then
      ui.clearFilter = K().chip(self.content, "Clear", function()
        local current = self.view.profile and self.view.lists[1]
        if not current or self.model.visit ~= NS.Wiki.visit() then return end
        local b = current.opts.bookmark
        b.query, b.index, b.id, b.offset, b.visible = "", nil, nil, 0, false
        call(current.find, "SetText", "")
        self:Layout()
      end)
    end
    K().place(ui.clearFilter, "LEFT", list.find, "RIGHT", 6, 0)
  end
  if ui.clearFilter then call(ui.clearFilter, reset and "Show" or "Hide") end
  local row = rec and rec.selected or (list and list.rows[list.opts.bookmark.index or 1])
  p.selected = row
  if p.key == "Locations" and not p.loading then
    local id = row and row.id
    if (p.map and p.map.point) ~= id then
      p.state.point = id
      for i, point in ipairs(p.points) do if point == row then p.point = i break end end
      p.noPoint = not row
      self:profileHead(p, true)
    end
  end
  if not row or not s or width <= 0 then return y end
  local bg = self:rect(C().hubPanel)
  at(bg, self.content, x, y, width, max(10, self.h - self.headH - y))
  local rule = self:rect(C().hubLine)
  at(rule, self.content, x, y, 1, max(10, self.h - self.headH - y))
  x, y, width = x + 10, y + 8, width - 20
  local heading = self:fs("pgLabel", C().pgDim)
  at(heading, self.content, x, y, width)
  call(heading, "SetText", selectionTitle[p.key]:upper())
  y = y + 24
  local link = s.link and s.link(row, "name")
  local icon = row.item and { item = row.item } or (row.spell and { spell = row.spell })
  local name = NS.WikiList.cell(s.columns[1], row)
  if icon then
    local sq = self:iconOf(icon, 28)
    call(sq, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
  end
  local dx = icon and 34 or 0
  local title
  if link and link.kind == "item" then
    local button
    button, title = self:linkOf(name, "item", link.id, "pgHead", link.variant, row.quality)
    call(button, "SetPoint", "TOPLEFT", title, "TOPLEFT", -dx, 1)
    if rec.data then
      self.view.linkRows[#self.view.linkRows + 1] = { label = "", text = name, kind = "item", id = link.id,
        variant = link.variant, button = button }
    end
  else title = self:fs("pgHead", C().pgGold) end
  at(title, self.content, x + dx, y, width - dx)
  call(title, "SetWordWrap", true)
  call(title, "SetText", WP.safe(name))
  y = y + max(32, heightOf(title, "pgHead", width - dx)) + 8
  if rec.data then return self:dropSummary(rec, x, y, width, true) end
  if p.key == "Quests" then
    if not row.details then row.details = NS.WikiQuest.npcDetails(row, s.env) end
    for _, line in ipairs(row.details) do
      local l = line.link
      if line.label ~= "" then
        local label = self:fs("pgBoxLabel", C().pgDim)
        at(label, self.content, x, y + 3, width)
        call(label, "SetText", line.label)
        y = y + 20
      end
      local value
      if l then
        local b
        b, value = self:linkOf(line.value, l.kind, l.id, "pgFact", nil, l.quality, nil, l.questReward)
        self.view.linkRows[#self.view.linkRows + 1] = { label = line.label, text = line.value,
          kind = l.kind, id = l.id, button = b }
      else
        value = self:fs("pgFact", C().pgText)
        call(value, "SetText", WP.safe(line.value))
      end
      at(value, self.content, x, y, width)
      call(value, "SetWordWrap", true)
      y = y + heightOf(value, "pgFact", width) + 5
    end
    return y
  end
  local function field(labelText, text)
    if text ~= "" then
      local line = self:rect(C().hubLine)
      at(line, self.content, x, y + 20, width, 1)
      local label, value = self:fs("pgBoxLabel", C().pgDim), self:fs("pgBoxValue", C().pgText)
      at(label, self.content, x, y + 3, floor(width * .44))
      call(label, "SetText", labelText)
      at(value, self.content, x + floor(width * .44), y + 3, floor(width * .56))
      call(value, "SetJustifyH", "RIGHT")
      call(value, "SetText", WP.safe(text))
      y = y + 23
    end
  end
  if p.key == "Teaches" then
    local cols = NS.WikiCreature.TEACH_COLUMNS
    field("Skill", NS.WikiList.cell(cols[3], row))
    if row.level then field("Level", tostring(row.level)) end
    field("Fee", NS.WikiList.cell(cols[4], row))
    if row.yellow then field("Yellow", tostring(row.yellow)) end
    if row.grey then field("Grey", tostring(row.grey)) end
    if row.itemLevel then field("Item level", tostring(row.itemLevel)) end
    if row.useLevel then field("Use level", tostring(row.useLevel)) end
    local item = row.product and NS.WikiProfData.item(row.product)
    if item and item.sell then field("Sells for", NS.Wiki.money(item.sell)) end
    if row.materials and #row.materials > 0 then
      y = self:sectionHead("Materials", x, y + 6, width)
      local sold = {}
      for _, good in ipairs(p.roles.Sells and p.roles.Sells.rows or {}) do sold[good.item] = true end
      for _, mat in ipairs(row.materials) do
        y = y + self:linkRow(x, y, { label = mat.count and mat.count .. " ×" or "", value = mat.name,
          link = { kind = "item", id = mat.item, quality = mat.quality } }, nil, "pgFact", width)
        if sold[mat.item] then y = self:noteLine("Sold here", x, y, width) end
      end
    end
    if row.description and not row.product then y = self:noteLine(row.description, x, y + 6, width) end
    if row.product then
      y = y + 8
      y = y + self:linkRow(x, y, { label = "Makes", value = row.productName or name,
        link = { kind = "item", id = row.product, quality = row.quality } }, nil, "pgFact", width)
    end
    if row.base then
      y = y + 8
      y = y + self:linkRow(x, y, { label = "", value = "Open spell", link = link }, nil, "pgFact", width)
    end
    return y
  end
  for i = 2, #s.columns do
    local col = s.columns[i]
    local text = NS.WikiList.cell(col, row)
    if p.key == "Sells" and col.key == "standing" and text ~= "" then
      local needs = self:fs("pgFact", C().pgText)
      at(needs, self.content, x, y + 3, width)
      call(needs, "SetWordWrap", true)
      call(needs, "SetText", WP.safe("Requires " .. text))
      y = y + heightOf(needs, "pgFact", width) + 6
    else field(col.title, text) end
  end
  local item = p.key ~= "Sells" and row.item and NS.WikiItem and NS.WikiItem.head(row.item)
  if item then
    if item.itemLevel then field("Item level", tostring(item.itemLevel)) end
    if item.reqLevel and item.reqLevel > 1 then field("Use level", tostring(item.reqLevel)) end
  end
  if link then
    local words = { item = "Open item", spell = "Open spell", quest = "Open quest", place = "Open zone" }
    y = y + 12
    y = y + self:linkRow(x, y, { label = "", value = words[link.kind] or name, link = link }, nil, "pgFact", width)
  end
  return y
end

-- Use the ordinary clipped page, wheel and fact painters for a second column.
-- Only its bookmark survives navigation. Never pump the same item job twice.
function P:itemColumn(m, tip)
  local pane = self.itemPane
  local sources = m and m.sections and m.sections[1] and m.sections[1].acquisition
  if self.factsOnly or not (tip and tip.kind and self.view.midnight and self.w > 700)
      or (sources and self.w < 735) then
    if pane and pane.model then
      pane:Show(nil)
      call(pane.frame, "Hide")
    end
    return 0
  end
  if not pane then
    pane = WP.create(self.frame)
    self.itemPane = pane
    pane.factsOnly = true
    call(pane.frame, "SetScript", "OnUpdate", nil)
    call(pane.frame, "ClearAllPoints")
    call(pane.frame, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", 0, 0)
  end
  pane.w, pane.h = max(270, min(339, floor(self.w * 0.27))), self.h
  call(pane.frame, "SetSize", pane.w, pane.h)
  call(pane.frame, "Show")
  local tables = m.tables or {}
  tables.itemFacts = tables.itemFacts or {}
  pane:Show({ bare = true, title = m.title, infobox = m.infobox, sections = {}, notes = {}, facts = {},
    tables = tables.itemFacts, visit = m.visit }, pane.model and pane.model.tables == tables.itemFacts)
  self.view.box, self.view.tooltip = pane.view.box, pane.view.tooltip
  self.view.box.stacked, self.view.box.x = nil, self.w - pane.w
  return pane.w
end

-- Capture small per-entry bookmarks before any list frame can be reused.
function P:savePlace()
  if self.treeUI and self.model and self.model.questTrees and not self.view.tree.compact then
    self.model.questTrees.mark.offset = self.treeUI.list.off
  end
  if self.model and self.model.tables then
    local drops = self.view.drops
    if drops then drops.list.opts.bookmark.rail = drops.rail.off end
    self.model.tables.scroll = self.pendingScroll or self.scroll
    for _, l in ipairs(self.view.lists) do
      local b = l.opts.bookmark
      if b and l.section and not l.section.loading and not l.filter then
        b.sort, b.desc, b.offset = l.sortKey, l.desc, l.off
        b.visible = b.index ~= nil and b.index > l.off and b.index <= l.off + #l.view.rows
      end
    end
  end
end

function P:Show(model, keep)
  local W = NS.Wiki
  if isTable(model) and model.sections == nil and isTable(W) and isFn(W.normalise) then model = W.normalise(model) end
  self:savePlace()
  if not model or not self.model or self.model.tables ~= model.tables then self.doorKind = nil end
  self.recoverFocus = model and model.tables and model.tables.focus
  if self.model and model and self.model.tables ~= model.tables then keep = false end
  if self.model ~= model and not keep then
    self.pendingScroll = nil
    self.scrollAsked, self.scrollPin = nil, nil     -- (M1-236) a place asked for on the last page is not this page's
    self.scroll = model and model.tables and model.tables.scroll or 0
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
  -- (M1-236) the letters this layout is measured in (WP.create's listener; WikiView.lua compares it). The first
  -- layout after the small face took late: the page's end was the fall back's, so a scroll that was cut at that end
  -- is asked for again as it was asked (P:ScrollTo), and cut at the end these letters give. And the list or door
  -- the page had scrolled itself to (scrollPin) is scrolled to again at the end of this layout, when the scroll is
  -- still where that put it in the layout before (the list has not changed under it since).
  local pin = nil
  if self.faceEpoch ~= Sk.faceEpoch then
    if self.faceEpoch ~= nil then
      if self.scrollAsked and not self.pendingScroll then self.pendingScroll = self.scrollAsked end
      local p = self.scrollPin
      local l = p and p.l
      if l and l.top and l.h and l.controls then
        local was = p.bottom and (l.top + l.h + l.controls - (self.h - (self.headH or Z.headH))) or (l.top + (p.d or 0))
        if self.scroll == max(0, min(self:maxScroll(), floor(was))) then pin = p end
      end
    end
    self.faceEpoch = Sk.faceEpoch
  end
  self.w, self.h = tonumber(w) or self.w, tonumber(h) or self.h
  local m = self.model
  self.used = {}
  self.activeMap = nil
  self.laying = true
  if self.questLinks then NS.GraphBox.hideLinks(self) end
  if self.gearRail and not (m and m.gear) then self.gearRail.hide() end
  self.view = { facts = {}, linkRows = {}, sections = {}, notes = {}, nodata = 0, loading = 0, lists = {}, icons = {},
    tabs = {}, pickers = {}, maps = {} }
  self.view.midnight = midnight() == true
  local tip = m and m.infobox and m.infobox.tooltip
  self.itemVariant = tip and itemVariant(tip.item, tip.variant)
  if self.treeUI and self.treeUI.mark and not (m and m.questTrees) then
    local ui = self.treeUI
    call(ui.find, "ClearFocus")
    call(ui.frame, "Hide")
    call(ui.list.frame, "Hide")
    ui.list:SetRows({})
    for _, key in ipairs({ "places", "chains" }) do
      if ui[key] then
        NS.Window.popupClose(ui[key].frame)
        call(ui[key].frame, "Hide")
        ui[key]:SetRows({})
      end
    end
    ui.groups, ui.matches, ui.mark = nil, nil, nil
  end
  local right = self:encounterColumn(m)
  local factsW = self:itemColumn(m, tip)
  right = right + factsW
  local qs = NS.QuestSheet
  if qs and qs.itemTarget then
    -- Some other pages borrow an item icon (a battleground's mark) only as art.
    local id = m and m.titleItem
    self.titleTarget = qs.itemTarget(self.head, self.titleTarget, self.title, id, m and m.title, nil, self.itemVariant)
    self.iconTarget = qs.itemTarget(self.head, self.iconTarget, self.ticonBg, id, m and m.title, nil, self.itemVariant)
    if self.cardTarget and (not tip or factsW > 0) then qs.itemTarget(self.content, self.cardTarget) end
    if self.artTarget and (not tip or not tip.kind or factsW > 0) then qs.itemTarget(self.content, self.artTarget) end
  end
  local profile = m and m.profile
  if self.creatureUI and self.creatureUI.profile and not profile then
    self.creatureUI.close()
    self.creatureUI.profile, self.creatureUI.index, self.creatureUI.pending = nil, nil, nil
    self.creatureUI.matches, self.creatureUI.marks, self.creatureUI.visit = nil, nil, nil
    WP.retarget(self.creatureUI.zone, self.creatureUI.zoneText, "", nil, nil)
    if self.creatureUI.clearFilter then call(self.creatureUI.clearFilter, "Hide") end
    call(self.creatureUI.root, "Hide")
  end
  self.view.profile = profile
  call(self.title, profile and "Hide" or "Show")
  call(self.sub, profile and "Hide" or "Show")
  if profile then
    -- Render one role. HubSidePage and the original page retain every section.
    m = { title = m.title, sections = profile.sections, facts = {}, notes = {} }
  end
  if self.right ~= right then
    self.right = right
    call(self.head, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", -right, 0)
    call(self.body, "SetPoint", "BOTTOMRIGHT", self.frame, "BOTTOMRIGHT", -right, 0)
  end
  if self.questLevel then call(self.questLevel, "Hide") end
  if not isTable(m) then
    call(self.ticonBg, "Hide")
    call(self.ticon, "Hide")
    if self.htabLine then call(self.htabLine, "Hide") end
    self:hideBoxLists()
    self:hideRest()
    self.laying = false
    return
  end
  -- the header: the title's icon (a blank square when it is not found), the title in its quality's colour
  local tx = Z.pad
  if m.fieldGuide and tonumber(m.fieldGuide) then
    self.questLevel = self.questLevel or Sk.text(self.head, "pgTitle", C().pgGold, "OVERLAY")
    call(self.questLevel, "SetPoint", "CENTER", self.ticonBg, "CENTER", 0, 0)
    call(self.questLevel, "SetText", m.fieldGuide)
    call(self.questLevel, "Show")
    call(self.ticonBg, "Show")
    call(self.ticon, "Hide")
    tx = Z.pad + Z.titleIcon + 8
  elseif m.icon ~= nil then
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
  Sk.fill(self.bg, m.questIndex and not self.view.midnight and C().hubWin or C().pgPaper)
  Sk.ink(self.sub, m.questIndex and C().hubDim or C().pgDim)
  local tcol = m.titleColour or WP.qualityInk(m.quality) or (m.questIndex and C().hubGold or C().pgTitle)
  Sk.ink(self.title, tcol)
  self.view.titleColour = tcol
  call(self.tag, "SetText", m.tag and WP.safe(m.tag):upper() or "")
  call(self.tag, m.tag and "Show" or "Hide")
  -- a title too long for the row is cut by the game (the client's own measure, never an estimate)
  local okT, tw = call(self.title, "GetStringWidth")
  local okK, kw = call(self.tag, "GetStringWidth")
  local room = self.w - right - tx - Z.pad - ((m.tag and okK and type(kw) == "number") and (kw + 12) or 0)
  if okT and type(tw) == "number" and tw > room then call(self.title, "SetWidth", max(40, room)) end
  call(self.sub, "SetWidth", max(40, self.w - right - tx - Z.pad))
  local sub = WP.safe(m.sub or "")
  call(self.sub, "SetText", m.levelColour and K().questLevelLine(sub, m.levelColour, not midnight()) or sub)
  self.view.title, self.view.tag, self.view.sub = m.title, m.tag, m.sub
  -- the tabs in the header (a class's page): under the title and sub line; the header grows by a tab bar
  local headH = Z.headH
  if profile then
    headH = self:profileHead(profile)
    call(self.gild1, "Show")
    call(self.gild2, "Hide")
    if self.htabLine then call(self.htabLine, "Hide") end
  elseif m.tabs and m.tabsAt == "head" then
    headH = Z.headH + self:tabBar(self.head, "htab", m.tabs, Z.pad, Z.headH - 4, self.w - 2 * Z.pad)
    call(self.gild1, "Hide")
    call(self.gild2, "Hide")
  else
    if self.htabLine then call(self.htabLine, "Hide") end
    call(self.gild1, "Show")
    call(self.gild2, midnight() and "Hide" or "Show")
  end
  -- a bare page (M1-050: the home page, the prototype's Home A has no page header): the header hidden, the body at
  -- the top (the header frame stays as the body's anchor, one pixel high)
  local bare = m.bare or (tip and tip.kind and self.view.midnight)
  if bare then
    headH = 1
    call(self.head, "Hide")
  else
    call(self.head, "Show")
  end
  self.view.bare = bare and true or nil
  if m.offers then
    headH = NS.LevelView.offerHeader(self, m.offers)
  elseif self.offers then
    call(self.offers.frame, "Hide")
  end
  self.headH = headH
  call(self.head, "SetHeight", headH)
  self.view.headH = headH
  -- the body's columns
  local cw = self.w - right - Z.scrollW
  call(self.content, "SetWidth", cw)
  local box = factsW == 0 and not m.encounter and m.infobox
  local details, stackedDetails
  local mainW, boxW = cw - 2 * Z.pad, Z.boxW
  local x, y, boxBottom = Z.pad, Z.top, 0
  local summaryW = 0
  if profile then
    x, y = 8, 6
    local role = profile.roles[profile.key]
    if role and self.w >= 700 then
      summaryW = max(role.acquisition and 176 or 196, min(247, floor(self.w * .24)))
    end
    mainW = cw - x * 2 - summaryW
  end
  if self.factsOnly then x, y, mainW = 0, 0, cw end
  if m.tradeTabs then
    local h, used = self:picker(m.tradeTabs, x, y, mainW)
    self.view.tradeTabs = table.remove(self.view.pickers)
    if m.ribbon then
      local shift = used + 20
      if mainW - shift < 300 then y, shift = y + h, 0 end
      h = max(h, (self:picker(m.ribbon, x + shift, y, mainW - shift)))
    end
    y = y + h + 4
  elseif m.ribbon then y = y + self:picker(m.ribbon, x, y) + 4 end
  local boxTop = y
  if box then
    -- Item A keeps its tooltip alongside sources even at minimum game size. Other
    -- pages stack their facts before results when the central column gets narrow.
    local item = self.kind == "item" or box.tooltip ~= nil
    local breakpoint = self.kind == "home" and 1020 or (item or box.detail or self.kind == "creature") and 700 or 800
    -- Field Guide keeps its map and facts beside the rewards at every width.
    local stacked = self.factsOnly or (not m.fieldGuide and ((self.view.midnight and self.w <= breakpoint)
      or (m.sections[1] and m.sections[1].acquisition and self.w < 735)))
    if stacked and self.kind == "battleground" and box.groups[1] then
      -- Keep the match limits above the table. The map and links follow
      -- the results, so a small window still opens on usable controls.
      y = self:factLines({ box.groups[1].rows }, x, y, mainW)
      stackedDetails = { picture = box.picture, groups = {} }
      for i = 2, #box.groups do stackedDetails.groups[i - 1] = box.groups[i] end
    elseif stacked then
      -- Keep the summary above the table and its secondary facts below it.
      if box.stackedNote then
        box = { title = box.title, note = box.stackedNote, groups = { box.groups[#box.groups] } }
      elseif box.summaryFirst and not self.factsOnly and #box.groups > 1 then
        details = { picture = box.picture, groups = {} }
        for i = 2, #box.groups do details.groups[i-1] = box.groups[i] end
        box = { groups = { box.groups[1] } }
      end
      y = self:infobox(box, x, y, mainW) + Z.gap
      self.view.box.stacked = true
    else
      if self.view.midnight then
        boxW = item and max(270, min(339, floor(self.w * 0.27))) or max(224, min(280, floor(self.w * 0.20)))
      end
      if box.detail then boxW = max(246, min(314, floor(self.w * 0.26))) end
      if m.fieldGuide then boxW = min(465, floor(cw * 0.38)) end
      if box.picture and box.picture.preview then boxW = max(242, boxW) end
      mainW = max(120, mainW - boxW - Z.gap)
    end
  end
  self.indexHeight = nil
  if m.questIndex and NS.Filters and NS.Filters.questIndex then
    local index = m.questIndex
    local b = index.bookmark
    if b.signature ~= index.signature then b.signature, b.offset, b.id, b.index = index.signature, 0, nil, nil end
    local width = self.w >= 950 and 246 or 220
    self.indexHeight = max(360, self.h - headH - y - 28)
    self.indexRail = self.indexRail or NS.Filters.questIndex(self.content)
    self.indexRail.layout(index, cw - Z.pad - width, y, width, self.indexHeight)
    mainW = max(120, mainW - width - Z.gap)
    local line = self:rect(C().hubLine, 1)
    call(line, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + mainW + 8, -y)
    call(line, "SetSize", 1, self.indexHeight)
  elseif self.indexRail then
    self.indexRail.hide()
  end
  if m.offers then
    y = NS.LevelView.offerRows(self, m.offers)
  end
  local any = false
  if m.questTrees then y = self:questTrees(m.questTrees, cw) end
  if m.fieldGuide then
    y = self:questRewards(m.facts, x, y, mainW)
    any = true
  elseif m.lead then
    local fs = self:fs("pgLead", C().pgText)
    call(fs, "SetWordWrap", true)
    call(fs, "SetWidth", mainW)
    call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x, -y)
    call(fs, "SetText", WP.safe(m.lead))
    self.view.lead = m.lead
    y = y + heightOf(fs, "pgLead", mainW) + 9
    any = true
  end
  if not m.fieldGuide and #m.facts > 0 then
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
  local treeBottom, treeWidth
  for i, s in ipairs(m.sections) do
    -- A quest pin can be the only content when source data is absent.
    if s.acquisition then self.view.dropLogRevision = s.acquisition.logRevision
    elseif s.logRevision then self.view.dropLogRevision = s.logRevision end
    if bodyTabs and i == m.tabFrom then tabsHere() end
    local top = y
    -- (M1-189) an item whose only sources are containers: "Also found in" alone, no empty table over it
    local alsoOnly = s.acquisition and s.acquisition.alsoOnly and #s.rows == 0 and not s.loading
    if alsoOnly then
      if any then y = y + Z.secGap - 13 end
    elseif s.title and not s.questFold and self.kind ~= "battleground" then
      if any then y = y + Z.secGap - 7 end
      local title = s.title
      if s.acquisition and s.acquisition.summary then title = title .. "   " .. s.acquisition.summary end
      y = self:sectionHead(WP.safe(title), x, y, mainW, s.headLink, s.titleLink)
    end
    if s.picker and not (m.encounter and s.kind == "map") then
      y = y + self:picker(s.picker, x, y, s.picker.name == "actor" and mainW or nil)
    end
    local rec = { title = s.title, kind = s.kind, picker = s.picker and s.picker.selected }
    if s.kind == "list" then
      local k = "s:" .. tostring(s.key or s.title or ("#" .. i))
      keyN[k] = (keyN[k] or 0) + 1
      s.slotKey = m.questIndex and "questIndex" or (keyN[k] > 1 and (k .. "#" .. keyN[k]) or k)
    end
    if s.questFold then
      local link = NS.GraphBox.compact(self, s, x, y, mainW, {
        midnight = self.view.midnight, bookmarks = m.tables,
        changed = function() self:Layout() end,
        open = function(kind, id, variant)
          if not m.visit or NS.Wiki.visit() == m.visit then WP.openLink(kind, id, variant) end
        end,
        wheel = function(d) self:Scroll(-d * Z.wheel) end })
      self.view.questLinks = self.questLinks
      rec.folded, rec.list = link.folded, link.list
      y = y + link.h
    elseif s.kind == "map" then
      if not m.encounter then y = self:mapBlock(s, x, y, mainW) end
    elseif alsoOnly then
      y = dropPins(self, s.acquisition, x, y, mainW)
      y = self:alsoFound(s.acquisition, x, y, mainW)
    elseif s.acquisition and #s.rows > 0 then
      y = self:dropList(s, rec, x, y, mainW)
    elseif s.gather then
      y = self:gatherList(s, rec, x, y, mainW)
    elseif m.fieldGuide and s.kind == "list" and #s.rows == 0 and not s.loading then
      -- The objective sentence can be the entire instruction.
    elseif s.kind == "list" and s.groups then
      y = self:groupedList(s, x, y, mainW, rec)
    elseif s.kind == "list" then
      local list
      if s.acquisition then y = dropPins(self, s.acquisition, x, y, mainW) end
      y, list = self:list(s, x, y, mainW - (treeWidth or 0), m.fieldGuide and 4 or nil)
      if treeBottom then
        y = max(y, treeBottom)
        treeBottom, treeWidth = nil, nil
      end
      rec.list = list
      self.view.lists[#self.view.lists + 1] = list
      -- (M1-189) an item with no source row still lists the containers that hold it
      if s.acquisition and not s.loading then y = self:alsoFound(s.acquisition, x, y, mainW) end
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
    elseif s.kind == "characters" then
      y = self:characters(s, x, y, mainW)
    elseif s.kind == "grid" then
      -- Keep the class talent tree next to its rows when both fit.
      local nextSection = m.sections[i + 1]
      if mainW >= 780 and nextSection and nextSection.kind == "list" then
        local G = WP.GRID
        local w = 2 * G.pad + ((s.cols or 4) - 1) * G.pitch + G.cell
        local gx = x + mainW - w
        treeWidth = w + Z.gap
        treeBottom = self:grid(s, gx, y, w)
        if s.note then treeBottom = self:noteLine(s.note, gx, treeBottom, w) end
      else
        y = self:grid(s, x, y, mainW)
      end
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
    -- (M1-191) the hand-in asked for, when the sources' list drew no map of its own to carry it
    -- ((M1-192) nor when "Where to gather" above has the map and drew it there: one map, not two)
    if s.acquisition and s.acquisition.turnIn and not rec.turnIn
        and not (self.view.gather and self.view.gather.turnIn) then
      y = self:turnInMap(s.acquisition.turnIn, rec, nil, x, y, mainW)
    end
    if s.more then y = self:moreLink(s.more, x, y) end
    if s.note and not treeBottom and not (m.encounter and s.kind == "map") then y = self:noteLine(s.note, x, y, mainW) end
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
  if not self.view.drops and self.dropRail then
    self.questScan = nil
    call(self.methodChoice, "Hide")
    call(self.dropRail.frame, "Hide")
    self.dropRail.opts = {}
    self.dropRail:SetRows({})
  end
  if stackedDetails then
    boxBottom = self:infobox(stackedDetails, x, y + Z.gap, mainW)
    self.view.box.stacked = true
  elseif box then
    if not self.view.box then
      local left, top = cw - Z.pad - boxW, boxTop
      if self.view.drops then top = self:dropSummary(self.view.drops, left, top, boxW) end
      -- Field Guide names the hand-in zone above its map.
      if m.fieldGuide and box.picture then top = self:sectionHead(box.picture.zone, left, top, boxW) end
      boxBottom = self:infobox(box, left, top, boxW)
    end
  elseif profile then
    local narrow = self.w < 700 and self.model.tables.detail and profile.roles[profile.key]
    boxBottom = self:profileSummary(profile, narrow and x or cw - summaryW, narrow and y or 0, narrow and mainW or summaryW)
    if narrow then self.scroll = y end
  elseif self.mdl then call(self.mdl, "Hide") self.mdlY = nil end
  if details then
    local summary = self.view.box
    y = self:infobox(details, x, y + Z.gap, mainW)
    self.view.details, self.view.box = self.view.box, summary
  end
  self:hideBoxLists()
  -- A standalone facts column has no following section and already has padding.
  local contentH = self.factsOnly and self.view.box.height or max(y, boxBottom) + 24
  call(self.content, "SetHeight", contentH)
  self:hideRest()
  self:freeLists()
  self.contentH = contentH
  self.view.contentH = contentH
  self.view.mainW = mainW
  local wanted = self.pendingScroll or self.scroll
  self:ScrollTo(wanted)
  -- A loading placeholder is shorter than the finished page. Defer
  -- clamping the remembered position until the real layout is available.
  self.pendingScroll = wanted > self.scroll and (self.view.loading or 0) > 0 and wanted or nil
  self.laying = false
  if self.view.doorFocus then self:reveal(self.view.doors[self.view.doorFocus]) end
  local focus = self.recoverFocus and self.keyed and self.keyed[self.recoverFocus]
  if focus and focus.opts.bookmark.visible and focus:selected() then
    local y = focus.top + focus.controls + focus.headH + (focus:selected().index - focus.off - 1) * focus.rowH
    if y < self.scroll or y + focus.rowH > self.scroll + self.h - self.headH then self:reveal(focus) end
    self.recoverFocus = nil
  end
  -- (M1-236) the first layout after the small face took late: the list or the door the page had scrolled itself to
  -- (P:reveal's scrollPin) stands a few pixels from where the fall back's letters put it. Scrolled to again, the
  -- same way, when this layout still draws it.
  if pin then
    local l = pin.l
    if pin.door then
      l = self.view.doors and self.view.doorFocus and self.view.doors[self.view.doorFocus] or nil
    else
      local drawn = false
      for _, x in ipairs(self.view.lists) do if x == l then drawn = true end end
      if not drawn then l = nil end
    end
    if l and l.top and l.h and l.controls then
      self:ScrollTo(pin.bottom and (l.top + l.h + l.controls - (self.h - self.headH)) or (l.top + (pin.d or 0)))
      pin.l = l
      self.scrollPin = pin
    end
  end
  return contentH
end

function P:maxScroll()
  local bodyH = self.h - (self.headH or WP.SIZE.headH)
  return max(0, floor((self.contentH or 0) - bodyH))
end

function P:ScrollTo(v)
  if not self.laying then self.pendingScroll, self.recoverFocus = nil, nil end
  local mx = self:maxScroll()
  -- (M1-236) a place asked for past the end is cut at the end, and the end is a measure of the letters: the place
  -- asked for is kept (only then), for the layout that follows a late take of the small face (P:Layout). And a
  -- scroll that is not the page's own to a list or a door forgets that one (scrollPin, P:reveal).
  if not self.laying then
    local asked = floor(tonumber(v) or 0)
    self.scrollAsked = asked > mx and asked or nil
    self.scrollPin = nil
  end
  v = max(0, min(mx, floor(tonumber(v) or 0)))
  self.scroll = v
  if self.model and self.model.section and self.model.section.roster then self.model.data.book.scroll = v end
  call(self.body, "SetVerticalScroll", v)
  self.view.scroll, self.view.maxScroll = v, mx
  self:clipModel()
  -- the bar: a thin track at the right, a thumb as long as the share shown
  local bodyH = self.h - (self.headH or WP.SIZE.headH)
  if mx > 0 and bodyH > 0 then
    local th = max(16, floor(bodyH * bodyH / (self.contentH or bodyH)))
    local ty = floor((bodyH - th) * v / mx)
    call(self.track, "ClearAllPoints")
    call(self.track, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", -1 - (self.right or 0), -(self.headH or WP.SIZE.headH))
    call(self.track, "SetSize", WP.SIZE.scrollW - 2, bodyH)
    call(self.track, "Show")
    call(self.thumb, "ClearAllPoints")
    call(self.thumb, "SetPoint", "TOPRIGHT", self.frame, "TOPRIGHT", -1 - (self.right or 0), -((self.headH or WP.SIZE.headH) + ty))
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
  if self.mdlParent and self.mdlY then return end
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
