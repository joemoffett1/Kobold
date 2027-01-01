-- Shared presentation helpers for the quest sheet, hub and Compendium.
-- Page rendering belongs to CompendiumShell. The sheet keeps its own reward pool.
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

WP.SIZE = { secHead = 20 }
WP.NODATA = "no data yet"
---------------------------------------------------------------------------------------------------------------
-- Colours: Skin.C's pg* tokens only (Skin.WIKI_ALPHA for the see-through ones)
---------------------------------------------------------------------------------------------------------------

-- Quest sheet rewards follow the active map theme.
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
    local file
    if isFn(Sk.item) then
      local ok, it = pcall(Sk.item, tonumber(spec.item))
      if ok and isTable(it) then file = it.icon end
    end
    if spec.fallback and (not file or isFn(Sk.itemIconMissing) and Sk.itemIconMissing(file)) then
      file = spec.fallback
    end
    if type(file) == "string" or type(file) == "number" then return WP.icon(file) end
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
local P = {}
P.__index = P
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

local function heightOf(fs, role, width)
  local Sk = K()
  local ok, h = call(fs, "GetStringHeight")
  if ok and type(h) == "number" and h > 0 then return h end
  local line = Sk.textHeight(fs, role)
  if not width or width <= 0 then return line end
  local wdt = Sk.textWidth(fs, role)
  return line * max(1, math.ceil(wdt / width))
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
function P:sectionHead(title, x, y, width)
  local Z = WP.SIZE
  local dia = self:rect(C().pgGold, A("pgGild"), "ARTWORK")
  call(dia, "SetSize", 5, 5)
  call(dia, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 1, -(y + 6))
  call(dia, "SetRotation", math.pi / 4)
  local fs = self:fs("pgHead", C().pgGold)
  call(fs, "SetPoint", "TOPLEFT", self.content, "TOPLEFT", x + 12, -y)
  call(fs, "SetText", title)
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

local function readItemLines(id, variant, key)
  local out = { lines = {} }
  local TI = rawget(_G, "C_TooltipInfo")
  local read = isTable(TI) and TI.GetItemByID
  if variant then read = isTable(TI) and TI.GetHyperlink end
  if isFn(read) then
    local ok, data = pcall(read, key)
    if ok and isTable(data) and isTable(data.lines) then
      out.instance = tonumber(data.dataInstanceID)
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
      out = { lines = { { left = WP.TIP_GAVE_UP, lc = { 0.6, 0.6, 0.6 } } }, gaveUp = true, instance = out.instance }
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

-- A card can include the candidate and two equipped variants. Track the
-- reads on the rendered detail, never in history or on the shared tooltip.
local function visibleTips()
  local page = NS.WikiView and NS.WikiView.page
  local detail = page and page.model and page.model.detail
  return detail and detail.itemTips
end

-- -> { lines = { { left, lc, right, rc } }, from = "C_TooltipInfo" | nil, retrieving = true | nil }
function WP.itemLines(id, variant, watch)
  id = tonumber(id)
  if not id then return { lines = {} } end
  if variant and NS.Game and isFn(NS.Game.itemVariant) then variant = itemVariant(id, variant) end
  local key = variant or id
  if watch and watch[key] then return watch[key] end
  local hit = WP.tipLines[key]
  local visible = watch and visibleTips()
  local prior = visible and visible[key]
  -- A complete-looking read can still lack a spell that loaded off screen.
  -- Recheck on entry, but reuse it through scrolling, filtering and repaint.
  if hit and (hit.dirty or (watch and hit ~= prior)) then
    WP.tipLines[key] = nil
    tipKept = max(0, tipKept - 1)
    hit = nil
  end
  local tip = hit or readItemLines(id, variant, key)
  if watch then
    if prior and prior.dirty == "probe" and #prior.lines == #tip.lines then
      tip.wait = min(8, (prior.wait or .5) * 2)
    end
    tip.id, tip.key = id, key
    watch[key] = tip
  end
  return tip
end

-- Older clients can report a spell or tooltip change without saying which
-- card changed. Coalesce such events, back off on a storm, and never poll
-- without a new event. An identified update bypasses the wait.
local function probeLater(tip)
  if tip.pending or tip.dirty or tip.gaveUp then return end
  tip.pending = true
  local function refresh()
    tip.pending = nil
    local visible = visibleTips()
    if tip.dirty or not visible or visible[tip.key] ~= tip then return end
    tip.dirty = "probe"
    NS.Compendium.itemArrived()
  end
  if not NS.after or not NS.after(tip.wait or .5, refresh) then refresh() end
end

function WP.tipChanged(event, id, success)
  if success == false then return false end
  local tips = visibleTips()
  if not tips then return false end
  local changed = false
  for _, tip in pairs(tips) do
    local match
    if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
      match = tip.id == id
    elseif event == "TOOLTIP_DATA_UPDATE" and tip.instance and id then
      match = tip.instance == id
    elseif not tip.instance or (NS.refusedEvents and NS.refusedEvents.TOOLTIP_DATA_UPDATE) then
      probeLater(tip)
    end
    if match then
      tip.dirty, changed = true, true
    end
  end
  return changed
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
WP.PUMP = { ms = 4, steps = 40, every = 0.25 }
local pumpClock
function WP.pump(page, elapsed)
  local W = NS.Wiki
  if not (isTable(W) and isFn(W.work) and isFn(W.stepWork)) then return false end
  local visit = W.visit and W.visit()
  if page and page.model and page.model.visit and visit ~= page.model.visit then return false end
  local work = W.work()
  if not work then return false end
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
    return busy
  end
  page = isTable(page) and page or {}
  page.pumpT = (page.pumpT or 0) + (tonumber(elapsed) or 0)
  WP.pumped = (WP.pumped or 0) + n
  if not busy or page.pumpT >= WP.PUMP.every then
    page.pumpT = 0
    W.refresh()
  end
  return busy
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
