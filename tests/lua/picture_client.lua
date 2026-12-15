-- tests/lua/picture_client.lua: a stand-in game client with REAL geometry, so a Candle window can be turned into a
-- picture off-game (notes/picture.md; tools/picture.py draws the display list this makes).
--
--   local PC = dofile(<tests/lua>/picture_client.lua)
--   PC.install(state, { w = 1417, h = 874, scale = 1.19 })   client.lua's install, then the UI part replaced by
--                                    frames that are laid out: screen of w x h PIXELS, UIParent's scale = scale
--                                    (so UIParent is w/scale x h/scale UI units)
--   PC.load(addonDir)                every file of the addon's .toc, as tests/lua/client.lua loads them
--   PC.client                        the shared stand-in (login, slash, tick, fire, state ...)
--   PC.settle([seconds])             timers for that long, then every visible frame's OnUpdate once
--   PC.displayList()                 -> items (draw order), report
--   PC.export(path, extra)           writes { screen, scale, items, report, ... } as JSON
--   PC.reportText(report)            the layout report as lines of text
--
-- Everything visual here is a STAND-IN, never a Forever fact: the font objects' files, sizes and colours are the
-- well-known retail defaults (PC.FONT_OBJECTS), the templates' sizes and parts are guesses shaped like Blizzard's
-- (PC.TEMPLATES), text widths are estimates (PC.TEXT). Positions are what the picture is for.
--
-- What it lays out: SetPoint (one point + size, two opposite points, SetAllPoints, relative to the parent, another
-- frame or region, by name, with relativePoint and offsets), effective scale, visibility through the parent chain,
-- frame strata and levels, draw layers and sublevels, clipping (SetClipsChildren, ScrollFrame), alpha.
-- Anything a frame, texture or font string is asked that is not implemented is a no-op that is COUNTED
-- (report.missing), and globals read that do not exist are counted (report.absent): nothing is swallowed silently.

local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local kdb = dofile(here .. "kdb.lua")

local PC = { client = client }
local G = _G
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs

---------------------------------------------------------------------------------------------------------------
-- Stand-in values (tune here; none is a Forever fact)
---------------------------------------------------------------------------------------------------------------

-- Text metrics: an average character width as a share of the font size, per font file; capitals and a few wide
-- letters wider, thin ones narrower; a line's height as a share of the size.
PC.TEXT = {
  em = { FRIZQT = 0.50, ARIALN = 0.42, MORPHEUS = 0.52, SKURRI = 0.50, default = 0.48 },
  caps = 1.30, wide = 1.45, thin = 0.50, space = 0.55, digit = 1.05,
  line = 1.2,
}
local THIN = { ["i"] = true, ["l"] = true, ["I"] = true, ["j"] = true, ["."] = true, [","] = true, [":"] = true,
  [";"] = true, ["'"] = true, ["|"] = true, ["!"] = true, ["`"] = true, ["t"] = true, ["f"] = true, ["r"] = true,
  ["("] = true, [")"] = true }
local WIDE = { m = true, w = true, M = true, W = true }

-- Font objects the addon looks up by name: file, size, flags, colour, drop shadow. The retail defaults as commonly
-- known (FRIZQT 12 / 10 / 16; QuestFont FRIZQT 13; QuestTitleFont MORPHEUS 18; NumberFontNormal ARIALN 14 outline):
-- STAND-IN values, not read from Forever.
local FRIZ, ARIALN, MORPH = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF", "Fonts\\MORPHEUS.TTF"
local GOLD, WHITE, GREYF = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }
PC.FONT_OBJECTS = {
  GameFontNormal = { FRIZ, 12, "", GOLD, true }, GameFontHighlight = { FRIZ, 12, "", WHITE, true },
  GameFontDisable = { FRIZ, 12, "", GREYF, true }, GameFontNormalSmall = { FRIZ, 10, "", GOLD, true },
  GameFontHighlightSmall = { FRIZ, 10, "", WHITE, true }, GameFontDisableSmall = { FRIZ, 10, "", GREYF, true },
  GameFontNormalLarge = { FRIZ, 16, "", GOLD, true }, GameFontHighlightLarge = { FRIZ, 16, "", WHITE, true },
  GameFontNormalHuge = { FRIZ, 20, "", GOLD, true }, GameFontWhite = { FRIZ, 12, "", WHITE, true },
  GameFontNormalMed3 = { FRIZ, 14, "", GOLD, true }, GameFontHighlightMedium = { FRIZ, 14, "", WHITE, true },
  QuestFont = { FRIZ, 13, "", { 0.18, 0.12, 0.06 }, false }, QuestTitleFont = { MORPH, 18, "", { 0, 0, 0 }, false },
  QuestFontNormalSmall = { FRIZ, 12, "", { 0.18, 0.12, 0.06 }, false },
  NumberFontNormal = { ARIALN, 14, "OUTLINE", WHITE, false }, ChatFontNormal = { ARIALN, 14, "", WHITE, true },
  GameTooltipText = { FRIZ, 12, "", WHITE, true }, GameTooltipHeaderText = { FRIZ, 14, "", WHITE, true },
  GameTooltipTextSmall = { FRIZ, 10, "", WHITE, true },
}
-- Atlases C_Texture.GetAtlasInfo answers for: only those PLAN.md section 7 records as found on Forever.
PC.ATLASES = { ["QuestBG-Parchment"] = { width = 512, height = 512 } }
-- The atlases the rebuilt window probes (PLAN.md 7, "The game's own icons for the symbols": the client's own atlas
-- table lists them; none is drawn in game yet). Answered here so the window's art path can be pictured; a scene
-- takes them away (pc.ATLASES[name] = nil) to picture every fallback. Sizes are the table's.
PC.CANDLE_ATLASES = {
  questnormal = { width = 64, height = 64 }, questturnin = { width = 32, height = 32 },
  ["quest-in-progress-icon-yellow"] = { width = 32, height = 32 },
  ["quest-repeatable-available"] = { width = 32, height = 32 }, ["quest-repeatable-turnin"] = { width = 32, height = 32 },
  ["questlog-questtypeicon-lock"] = { width = 18, height = 18 }, ["QuestSharing-Padlock"] = { width = 24, height = 29 },
  ["questlog-questtypeicon-dungeon"] = { width = 18, height = 18 }, ["questlog-questtypeicon-raid"] = { width = 18, height = 18 },
  ["questlog-questtypeicon-pvp"] = { width = 18, height = 18 }, ["questlog-questtypeicon-group"] = { width = 18, height = 18 },
  ["nameplates-icon-elite-gold"] = { width = 80, height = 80 },
  ["common-icon-checkmark"] = { width = 32, height = 32 }, ["common-icon-redx"] = { width = 32, height = 32 },
  minimaparrow = { width = 32, height = 32 }, ["ui-hud-minimap-arrow-player"] = { width = 32, height = 32 },
}
for _, c in ipairs({ "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid" }) do
  PC.CANDLE_ATLASES["classicon-" .. c] = { width = 128, height = 128 }
end
for k, v in pairs(PC.CANDLE_ATLASES) do PC.ATLASES[k] = v end
-- The item icon the stand-in item calls give (drawn as "an icon" by tools/picture.py)
PC.ICON_ID = 134400

local STRATA = { "WORLD", "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local STRATA_I = {}
for i, s in ipairs(STRATA) do STRATA_I[s] = i end
local LAYER_I = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local FRAME_TYPES = { Frame = true, Button = true, CheckButton = true, EditBox = true, ScrollFrame = true, Slider = true,
  StatusBar = true, GameTooltip = true, PlayerModel = true, ModelScene = true, Cooldown = true, DropdownButton = true,
  MessageFrame = true, SimpleHTML = true }

---------------------------------------------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------------------------------------------

local P = {}            -- region -> its state
local regions = {}      -- every region, in creation order
local gen = 0           -- bumped on any change that can move a rectangle
local missing, absent, templatesUsed = {}, {}, {}
local screen = { w = 1417, h = 874, scale = 1 }
local uiParent
local function bump() gen = gen + 1 end
local function note(t, k) t[k] = (t[k] or 0) + 1 end

---------------------------------------------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------------------------------------------

local function fileKey(file)
  local b = tostring(file or ""):upper():match("([^\\/]+)$") or ""
  for k in pairs(PC.TEXT.em) do if k ~= "default" and b:find(k, 1, true) then return k end end
  return "default"
end

-- The visible text: colour codes out, |T..|t as one square (marked "\1"), |n a line break, || a bar.
local function visible(text)
  local s = tostring(text or "")
  s = s:gsub("||", "\2")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|T.-|t", "\1"):gsub("|A.-|a", "\1")
  s = s:gsub("|H.-|h(.-)|h", "%1")
  s = s:gsub("|n", "\n"):gsub("\2", "|")
  return s
end

local function textWidth(s, file, size)
  local em = PC.TEXT.em[fileKey(file)] * size
  local w = 0
  for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
    if ch == "\1" then w = w + size
    elseif ch == " " then w = w + em * PC.TEXT.space
    elseif THIN[ch] then w = w + em * PC.TEXT.thin
    elseif WIDE[ch] then w = w + em * PC.TEXT.wide
    elseif ch:match("^%u$") then w = w + em * PC.TEXT.caps
    elseif ch:match("^%d$") then w = w + em * PC.TEXT.digit
    else w = w + em end
  end
  return w
end
PC.textWidth = function(text, file, size) return textWidth(visible(text), file, size) end

-- Lines of a text at a width (nil = no wrapping): explicit breaks, then greedy word wrap.
local function wrapLines(s, file, size, width)
  local out = {}
  for para in (s .. "\n"):gmatch("(.-)\n") do
    if not width or width <= 0 then out[#out + 1] = para
    else
      local line = ""
      for word in para:gmatch("%S+") do
        local try = line == "" and word or (line .. " " .. word)
        if line ~= "" and textWidth(try, file, size) > width + 0.5 then
          out[#out + 1] = line
          line = word
        else line = try end
      end
      out[#out + 1] = line
    end
  end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Geometry
---------------------------------------------------------------------------------------------------------------

local H_OF = { TOPLEFT = "l", LEFT = "l", BOTTOMLEFT = "l", TOP = "cx", CENTER = "cx", BOTTOM = "cx",
  TOPRIGHT = "r", RIGHT = "r", BOTTOMRIGHT = "r" }
local V_OF = { TOPLEFT = "t", TOP = "t", TOPRIGHT = "t", LEFT = "cy", CENTER = "cy", RIGHT = "cy",
  BOTTOMLEFT = "b", BOTTOM = "b", BOTTOMRIGHT = "b" }

local function frameOf(o) local s = P[o] return s.isFrame and o or s.parent end

local function scaleOf(o)
  local s = P[o]
  if not s.isFrame then return s.parent and scaleOf(s.parent) or screen.scale end
  if o == uiParent then return screen.scale end
  -- a frame without a parent is taken as scaled like UIParent (simplification)
  return s.scale * (s.parent and scaleOf(s.parent) or screen.scale)
end
PC.scaleOf = scaleOf

local function pointXY(r, point)
  local h, v = H_OF[point] or "cx", V_OF[point] or "cy"
  local x = h == "l" and r[1] or h == "r" and r[3] or (r[1] + r[3]) / 2
  local y = v == "t" and r[2] or v == "b" and r[4] or (r[2] + r[4]) / 2
  return x, y
end

local memo, memoGen, busy = {}, -1, {}
local solve
local function rectOf(o)
  if memoGen ~= gen then memo, memoGen = {}, gen end
  local m = memo[o]
  if m ~= nil then return m or nil end
  if busy[o] then return nil end
  busy[o] = true
  local r, why = solve(o)
  busy[o] = nil
  memo[o] = r or false
  if not r then P[o].why = why end
  return r
end
PC.rectOf = rectOf

local function fontOf(s)
  if s.font then return s.font[1], s.font[2], s.font[3] end
  return FRIZ, 12, ""
end

-- A font string's text box at a width: lines, natural width, height (pixels at scale sc)
local function textBox(s, sc, widthPx)
  local file, size = fontOf(s)
  local vis = visible(s.text)
  if vis == "" then return {}, 0, 0 end
  local wrapAt = (s.wrap ~= false and widthPx and widthPx > 0) and widthPx / sc or nil
  local lines = wrapLines(vis, file, size, wrapAt)
  if s.maxLines and s.maxLines > 0 and #lines > s.maxLines then
    local cut = {}
    for i = 1, s.maxLines do cut[i] = lines[i] end
    lines = cut
  end
  local nat = 0
  for _, l in ipairs(lines) do nat = max(nat, textWidth(l, file, size)) end
  return lines, nat * sc, #lines * size * PC.TEXT.line * sc
end

function solve(o)
  local s = P[o]
  if o == uiParent then return { 0, 0, screen.w, screen.h } end
  local sc = scaleOf(o)
  if s.scrollOf then          -- a scroll child: placed by its scroll frame
    local sr = rectOf(s.scrollOf)
    if not sr then return nil, "its scroll frame is not placed" end
    local ss = P[s.scrollOf]
    local l, t = sr[1] - (ss.hscroll or 0) * sc, sr[2] - (ss.vscroll or 0) * sc
    return { l, t, l + s.w * sc, t + s.h * sc }
  end
  if #s.points == 0 then return nil, "no anchor" end
  local h, v = {}, {}
  for _, p in ipairs(s.points) do
    local rel = p.rel
    if rel == nil then rel = s.parent or uiParent end
    if type(rel) == "string" then rel = rawget(G, rel) end
    if type(rel) ~= "table" or not P[rel] then return nil, "anchored to something that is not a region" end
    local rr = rectOf(rel)
    if not rr then return nil, "anchored to a region that is not placed" end
    local ax, ay = pointXY(rr, p.relPoint)
    h[H_OF[p.point] or "cx"] = ax + p.x * sc
    v[V_OF[p.point] or "cy"] = ay - p.y * sc
  end
  local w = (s.w and s.w > 0) and s.w * sc or nil
  local hgt = (s.h and s.h > 0) and s.h * sc or nil
  local l, r
  s.autoW = nil
  if h.l and h.r then l, r = h.l, h.r
  elseif h.l and h.cx then l, r = h.l, 2 * h.cx - h.l
  elseif h.r and h.cx then l, r = 2 * h.cx - h.r, h.r
  else
    if not w and s.kind == "FontString" then   -- sized by its text: the game never cuts such a string
      local _, nat = textBox(s, sc, nil)
      w = nat
      s.autoW = h.l and "l" or h.r and "r" or "cx"
    end
    w = w or 0
    if h.l then l, r = h.l, h.l + w
    elseif h.r then l, r = h.r - w, h.r
    elseif h.cx then l, r = h.cx - w / 2, h.cx + w / 2
    else return nil, "no horizontal anchor" end
  end
  local t, b
  if v.t and v.b then t, b = v.t, v.b
  elseif v.t and v.cy then t, b = v.t, 2 * v.cy - v.t
  elseif v.b and v.cy then t, b = 2 * v.cy - v.b, v.b
  else
    if not hgt and s.kind == "FontString" then local _, _, th = textBox(s, sc, r - l) hgt = th end
    hgt = hgt or 0
    if v.t then t, b = v.t, v.t + hgt
    elseif v.b then t, b = v.b - hgt, v.b
    elseif v.cy then t, b = v.cy - hgt / 2, v.cy + hgt / 2
    else return nil, "no vertical anchor" end
  end
  return { l, t, r, b }
end

local function isVisible(o)
  local s = P[o]
  while s do
    if not s.shown then return false end
    if s.obj == uiParent then return true end
    if not s.parent then return s.isFrame end
    s = P[s.parent]
  end
  return false
end
PC.isVisible = isVisible

local function strataOf(o)
  local s = P[o]
  if s.strata then return s.strata end
  if s.parent then return strataOf(s.parent) end
  return "MEDIUM"
end
local function levelOf(o)
  local s = P[o]
  if s.level then return s.level end
  if s.parent then return levelOf(s.parent) + 1 end
  return 0
end
local function alphaOf(o)
  local a, s = 1, P[o]
  while s do
    a = a * (s.alpha or 1)
    local ig = s.flags and s.flags.SetIgnoreParentAlpha   -- (2026-12-14, the fade) a frame that ignores its parents' alpha
    if ig and ig[1] == true then break end
    s = s.parent and P[s.parent] or nil
  end
  return a
end

---------------------------------------------------------------------------------------------------------------
-- Regions and their methods
---------------------------------------------------------------------------------------------------------------

local M = { common = {}, frame = {}, button = {}, check = {}, edit = {}, scroll = {}, slider = {}, tooltip = {},
  texture = {}, fontstring = {}, model = {} }
local stubs = {}
local MT = {}
local makeFrame, makeTexture, makeFontString

local function stub(kind, key)
  stubs[kind] = stubs[kind] or {}
  local f = stubs[kind][key]
  if not f then
    f = function() note(missing, kind .. ":" .. key) end
    stubs[kind][key] = f
  end
  return f
end

local function methodsFor(kind)
  if kind == "Texture" then return { M.texture, M.common } end
  if kind == "FontString" then return { M.fontstring, M.common } end
  local t = { M.frame, M.common }
  if kind == "Button" or kind == "CheckButton" or kind == "DropdownButton" then table.insert(t, 1, M.button) end
  if kind == "CheckButton" then table.insert(t, 1, M.check) end
  if kind == "EditBox" then table.insert(t, 1, M.edit) end
  if kind == "ScrollFrame" then table.insert(t, 1, M.scroll) end
  if kind == "Slider" or kind == "StatusBar" then table.insert(t, 1, M.slider) end
  if kind == "GameTooltip" then table.insert(t, 1, M.tooltip) end
  if kind == "PlayerModel" then table.insert(t, 1, M.model) end
  return t
end

local function metaFor(kind)
  if MT[kind] then return MT[kind] end
  local chain = methodsFor(kind)
  MT[kind] = { __index = function(_, k)
    for _, m in ipairs(chain) do local f = m[k] if f then return f end end
    if type(k) == "string" and k:match("^%u") then return stub(kind, k) end
    return nil
  end }
  return MT[kind]
end

local function newRegion(kind, name, parent)
  local o = {}
  local s = { obj = o, kind = kind, name = name, parent = parent, shown = true, points = {}, w = 0, h = 0, scale = 1,
    alpha = 1, id = #regions + 1, isFrame = FRAME_TYPES[kind] == true, scripts = {}, events = {}, kids = {} }
  P[o] = s
  regions[#regions + 1] = o
  if parent and P[parent] then local ps = P[parent] ps.kids[#ps.kids + 1] = o end
  setmetatable(o, metaFor(kind))
  if type(name) == "string" and name ~= "" then
    if parent and P[parent] and name:find("$parent", 1, true) then
      name = name:gsub("%$parent", tostring(P[parent].name or ""))
      s.name = name
    end
    rawset(G, name, o)
  end
  bump()
  return o, s
end

-- common to every region
local C = M.common
function C:GetName() return P[self].name end
function C:GetParent() return P[self].parent end
function C:GetObjectType() return P[self].kind end
function C:IsObjectType(t) return P[self].kind == t or (t == "Frame" and P[self].isFrame) or t == "Region" or t == "Object" end
function C:SetParent(p)
  local s = P[self]
  if type(p) == "string" then p = rawget(G, p) end
  if s.parent and P[s.parent] then
    local ks = P[s.parent].kids
    for i = #ks, 1, -1 do if ks[i] == self then table.remove(ks, i) end end
  end
  s.parent = p
  if p and P[p] then local ks = P[p].kids ks[#ks + 1] = self end
  bump()
end
function C:SetPoint(point, a, b, c, d)
  local s = P[self]
  if type(point) ~= "string" then error("SetPoint: bad point", 2) end
  point = point:upper()
  local rel, relPoint, x, y
  if type(a) == "number" then x, y = a, b
  else
    rel = a
    if type(b) == "string" then relPoint, x, y = b, c, d
    else x, y = b, c end
  end
  local p = { point = point, rel = rel, relPoint = (relPoint or point):upper(), x = tonumber(x) or 0, y = tonumber(y) or 0 }
  for i, q in ipairs(s.points) do
    if q.point == point then s.points[i] = p bump() return end
  end
  s.points[#s.points + 1] = p
  bump()
end
function C:ClearAllPoints() P[self].points = {} bump() end
C.ClearPoints = C.ClearAllPoints
function C:SetAllPoints(rel)
  local s = P[self]
  if rel == true or rel == nil then rel = s.parent end
  s.points = { { point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
    { point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 } }
  bump()
end
function C:GetNumPoints() return #P[self].points end
function C:GetPoint(i)
  local p = P[self].points[i or 1]
  if not p then return nil end
  return p.point, p.rel or P[self].parent, p.relPoint, p.x, p.y
end
local function sizeChanged(o)
  local s = P[o]
  if s.isFrame and s.scripts.OnSizeChanged then s.scripts.OnSizeChanged(o, s.w, s.h) end
end
function C:SetSize(w, h)
  local s = P[self]
  local was = s.w .. ":" .. s.h
  s.w, s.h = tonumber(w) or 0, tonumber(h or w) or 0
  bump()
  if was ~= s.w .. ":" .. s.h then sizeChanged(self) end
end
function C:SetWidth(w) local s = P[self] local was = s.w s.w = tonumber(w) or 0 bump() if was ~= s.w then sizeChanged(self) end end
function C:SetHeight(h) local s = P[self] local was = s.h s.h = tonumber(h) or 0 bump() if was ~= s.h then sizeChanged(self) end end
local function units(o, px) return px / scaleOf(o) end
function C:GetWidth()
  local r = rectOf(self)
  if r then return units(self, r[3] - r[1]) end
  local s = P[self]
  if s.kind == "FontString" and s.w == 0 then local _, nat = textBox(s, 1, nil) return nat end
  return s.w
end
function C:GetHeight()
  local r = rectOf(self)
  if r then return units(self, r[4] - r[2]) end
  local s = P[self]
  if s.kind == "FontString" and s.h == 0 then local _, _, th = textBox(s, 1, s.w > 0 and s.w or nil) return th end
  return s.h
end
function C:GetSize() return self:GetWidth(), self:GetHeight() end
function C:GetLeft() local r = rectOf(self) return r and units(self, r[1]) or nil end
function C:GetRight() local r = rectOf(self) return r and units(self, r[3]) or nil end
function C:GetTop() local r = rectOf(self) return r and units(self, screen.h - r[2]) or nil end
function C:GetBottom() local r = rectOf(self) return r and units(self, screen.h - r[4]) or nil end
function C:GetCenter()
  local r = rectOf(self)
  if not r then return nil end
  return units(self, (r[1] + r[3]) / 2), units(self, screen.h - (r[2] + r[4]) / 2)
end
function C:GetRect()
  local r = rectOf(self)
  if not r then return nil end
  return units(self, r[1]), units(self, screen.h - r[4]), units(self, r[3] - r[1]), units(self, r[4] - r[2])
end
function C:Show()
  local s = P[self]
  local was = s.shown
  s.shown = true
  bump()
  if not was and s.scripts.OnShow then s.scripts.OnShow(self) end
end
function C:Hide()
  local s = P[self]
  local was = s.shown
  s.shown = false
  bump()
  if was and s.scripts.OnHide then s.scripts.OnHide(self) end
end
function C:SetShown(v) if v then self:Show() else self:Hide() end end
function C:IsShown() return P[self].shown == true end
function C:IsVisible() return isVisible(self) end
function C:SetAlpha(a) P[self].alpha = tonumber(a) or 1 end
function C:GetAlpha() return P[self].alpha end
function C:GetEffectiveAlpha() return alphaOf(self) end
function C:GetEffectiveScale() return scaleOf(self) end
function C:SetDrawLayer(layer, sub) local s = P[self] s.layer = layer or s.layer s.sub = tonumber(sub) or s.sub or 0 end
function C:GetDrawLayer() local s = P[self] return s.layer, s.sub or 0 end
function C:IsMouseOver() return false end
function C:IsForbidden() return false end
function C:IsProtected() return false end
function C:IsDragging() return false end

-- frames
local F = M.frame
function F:CreateTexture(name, layer, template, sub)
  return makeTexture(self, name, layer, template, sub)
end
function F:CreateFontString(name, layer, template)
  return makeFontString(self, name, layer, template)
end
function F:CreateMaskTexture(name, layer) return makeTexture(self, name, layer) end
function F:SetScript(k, fn) P[self].scripts[k] = fn end
function F:GetScript(k) return P[self].scripts[k] end
function F:HasScript() return true end
function F:HookScript(k, fn)
  local sc = P[self].scripts
  local old = sc[k]
  sc[k] = old and function(...) old(...) fn(...) end or fn
end
function F:RegisterEvent(e)
  if not client.events[e] then error("Attempt to register unknown event \"" .. tostring(e) .. "\"", 2) end
  P[self].events[e] = true
end
function F:RegisterUnitEvent(e) return F.RegisterEvent(self, e) end
function F:UnregisterEvent(e) P[self].events[e] = nil end
function F:UnregisterAllEvents() P[self].events = {} end
function F:IsEventRegistered(e) return P[self].events[e] == true end
function F:SetFrameStrata(st) if STRATA_I[st] then P[self].strata = st end end
function F:GetFrameStrata() return strataOf(self) end
function F:SetFrameLevel(l) P[self].level = tonumber(l) end
function F:GetFrameLevel() return levelOf(self) end
function F:SetScale(v) P[self].scale = tonumber(v) or 1 bump() end
function F:GetScale() return P[self].scale end
function F:SetClipsChildren(v) P[self].clips = v and true or false end
function F:DoesClipChildren() return P[self].clips == true end
function F:SetID(i) P[self].fid = i end
function F:GetID() return P[self].fid or 0 end
function F:GetChildren()
  local out = {}
  for _, k in ipairs(P[self].kids) do if P[k].isFrame then out[#out + 1] = k end end
  return unpack(out)
end
function F:GetRegions()
  local out = {}
  for _, k in ipairs(P[self].kids) do if not P[k].isFrame then out[#out + 1] = k end end
  return unpack(out)
end
function F:GetNumChildren() return select("#", self:GetChildren()) end
for _, k in ipairs({ "EnableMouse", "EnableMouseWheel", "SetMovable", "SetResizable", "SetClampedToScreen", "SetToplevel",
  "RegisterForDrag", "SetHitRectInsets", "SetMouseClickEnabled", "SetMouseMotionEnabled", "EnableKeyboard",
  "SetPropagateKeyboardInput", "SetFixedFrameStrata", "SetFixedFrameLevel", "SetDontSavePosition", "SetUserPlaced",
  "Raise", "Lower", "StartMoving", "StartSizing", "StopMovingOrSizing", "SetClampRectInsets", "SetFlattensRenderLayers",
  "SetIgnoreParentAlpha", "SetIgnoreParentScale", "SetMinResize", "SetMaxResize", "SetPassThroughButtons" }) do
  F[k] = function(self, ...) local s = P[self] s.flags = s.flags or {} s.flags[k] = { ... } end
end
function F:SetResizeBounds(a, b, c, d) P[self].bounds = { a, b, c, d } end
function F:IsMouseEnabled() return true end
function F:IsMovable() return true end
-- backdrops (BackdropTemplate): a fill and a one-pixel edge of textures of ours
function F:SetBackdrop(bd)
  local s = P[self]
  if not s.bd then
    s.bd = { bg = makeTexture(self, nil, "BACKGROUND", nil, -8) }
    s.bd.bg:SetAllPoints(self)
    s.bd.edges = {}
    for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
      local t = makeTexture(self, nil, "BORDER", nil, -8)
      t:SetPoint(e[1]) t:SetPoint(e[2])
      if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
      s.bd.edges[i] = t
    end
  end
  s.bd.bg:SetTexture(type(bd) == "table" and bd.bgFile or nil)
  for _, t in ipairs(s.bd.edges) do t:SetTexture(type(bd) == "table" and bd.edgeFile or nil) end
  s.bd.bg:SetShown(type(bd) == "table")
  for _, t in ipairs(s.bd.edges) do t:SetShown(type(bd) == "table" and bd.edgeFile ~= nil) end
end
function F:SetBackdropColor(r, g, b, a) local s = P[self] if s.bd then s.bd.bg:SetVertexColor(r, g, b, a) end end
function F:SetBackdropBorderColor(r, g, b, a)
  local s = P[self]
  if s.bd then for _, t in ipairs(s.bd.edges) do t:SetVertexColor(r, g, b, a) end end
end
function F:ApplyBackdrop() end

-- buttons
local B = M.button
local function buttonText(self)
  local s = P[self]
  if not s.fs then
    s.fs = makeFontString(self, nil, "OVERLAY", s.fontObj or "GameFontNormal")
    s.fs:SetPoint("CENTER", self, "CENTER", 0, 0)
  end
  return s.fs
end
function B:SetText(t) buttonText(self):SetText(t) end
function B:SetFormattedText(fmt, ...) buttonText(self):SetText(string.format(fmt, ...)) end
function B:GetText() return P[self].fs and P[self].fs:GetText() or nil end
function B:GetFontString() return P[self].fs end
function B:SetFontString(fs) P[self].fs = fs end
function B:SetNormalFontObject(o) P[self].fontObj = o if P[self].enabled ~= false and P[self].fs then P[self].fs:SetFontObject(o) end end
function B:SetHighlightFontObject() end
function B:SetDisabledFontObject(o) P[self].offFont = o end
function B:GetTextWidth() return P[self].fs and P[self].fs:GetStringWidth() or 0 end
local function artFor(self, key, tex, layer)
  local s = P[self]
  if type(tex) == "table" and P[tex] then s[key] = tex if not P[tex].points[1] then tex:SetAllPoints(self) end return end
  if not s[key] then
    s[key] = makeTexture(self, nil, layer or "ARTWORK")
    s[key]:SetAllPoints(self)
  end
  if tex ~= nil then s[key]:SetTexture(tex) end
end
function B:SetNormalTexture(t) artFor(self, "normalTex", t) end
function B:SetPushedTexture(t) artFor(self, "pushedTex", t) if P[self].pushedTex then P[self].pushedTex:Hide() end end
function B:SetHighlightTexture(t) artFor(self, "hlTex", t, "HIGHLIGHT") end
function B:SetDisabledTexture(t) artFor(self, "offTex", t) if P[self].offTex then P[self].offTex:SetShown(P[self].enabled == false) end end
function B:SetNormalAtlas(a) artFor(self, "normalTex") P[self].normalTex:SetAtlas(a) end
function B:SetHighlightAtlas(a) artFor(self, "hlTex", nil, "HIGHLIGHT") P[self].hlTex:SetAtlas(a) end
function B:SetPushedAtlas(a) artFor(self, "pushedTex") P[self].pushedTex:SetAtlas(a) P[self].pushedTex:Hide() end
function B:SetDisabledAtlas(a) artFor(self, "offTex") P[self].offTex:SetAtlas(a) end
function B:GetNormalTexture() return P[self].normalTex end
function B:GetPushedTexture() return P[self].pushedTex end
function B:GetHighlightTexture() return P[self].hlTex end
function B:GetDisabledTexture() return P[self].offTex end
local function setEnabled(self, on)
  local s = P[self]
  s.enabled = on and true or false
  if s.offTex then s.offTex:SetShown(not on) end
  if s.normalTex and s.offTex then s.normalTex:SetShown(on) end
  if s.fs then
    local o = on and s.fontObj or s.offFont
    if o then s.fs:SetFontObject(o) end
  end
  if s.onEnabled then s.onEnabled(self, on) end
end
function B:Enable() setEnabled(self, true) end
function B:Disable() setEnabled(self, false) end
function B:SetEnabled(v) setEnabled(self, v) end
function B:IsEnabled() return P[self].enabled ~= false end
function B:Click(button) local fn = P[self].scripts.OnClick if fn then fn(self, button or "LeftButton", false) end end
function B:RegisterForClicks(...) P[self].clicks = { ... } end
function B:LockHighlight() P[self].lit = true end
function B:UnlockHighlight() P[self].lit = false end
function B:SetButtonState(st) P[self].state = st end
function B:GetButtonState() return P[self].state or "NORMAL" end
function B:SetMotionScriptsWhileDisabled() end
function B:SetPushedTextOffset() end
local K = M.check
function K:SetChecked(v) local s = P[self] s.checked = v and true or false if s.checkTex then s.checkTex:SetShown(s.checked) end end
function K:GetChecked() return P[self].checked == true end
function K:SetCheckedTexture(t) artFor(self, "checkTex", t, "OVERLAY") P[self].checkTex:SetShown(P[self].checked == true) end
function K:GetCheckedTexture() return P[self].checkTex end

-- edit boxes: the text is shown through a font string of ours, inset by SetTextInsets
local E = M.edit
local function editText(self)
  local s = P[self]
  if not s.fs then
    s.fs = makeFontString(self, nil, "OVERLAY", s.fontObj or "ChatFontNormal")
    s.fs:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
    s.fs:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
    s.fs:SetJustifyH("LEFT")
    s.fs:SetWordWrap(false)
  end
  return s.fs
end
function E:SetText(t) P[self].etext = tostring(t or "") editText(self):SetText(t) end
function E:GetText() return P[self].etext or "" end
function E:GetNumber() return tonumber(P[self].etext) or 0 end
function E:SetNumber(n) self:SetText(tostring(n)) end
function E:SetFontObject(o) P[self].fontObj = o editText(self):SetFontObject(o) end
function E:SetFont(...) editText(self):SetFont(...) return true end
function E:GetFont() return editText(self):GetFont() end
function E:SetTextColor(...) editText(self):SetTextColor(...) end
function E:SetJustifyH(j) editText(self):SetJustifyH(j) end
function E:SetTextInsets(l, r, t, b)
  local fs = editText(self)
  fs:ClearAllPoints()
  fs:SetPoint("TOPLEFT", self, "TOPLEFT", l or 0, -(t or 0))
  fs:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -(r or 0), b or 0)
end
function E:HasFocus() return false end
for _, k in ipairs({ "SetAutoFocus", "ClearFocus", "SetFocus", "SetNumeric", "SetMaxLetters", "SetMultiLine",
  "SetCursorPosition", "HighlightText", "SetCountInvisibleLetters", "SetHistoryLines", "SetAltArrowKeyMode",
  "SetBlinkSpeed", "Insert" }) do
  E[k] = function(self, ...) local s = P[self] s.flags = s.flags or {} s.flags[k] = { ... } end
end

-- scroll frames
local SF = M.scroll
function SF:SetScrollChild(c)
  local s = P[self]
  if s.child and P[s.child] then P[s.child].scrollOf = nil end
  s.child = c
  if c and P[c] then C.SetParent(c, self) P[c].scrollOf = self end
  bump()
end
function SF:GetScrollChild() return P[self].child end
function SF:SetVerticalScroll(v) P[self].vscroll = tonumber(v) or 0 bump() end
function SF:GetVerticalScroll() return P[self].vscroll or 0 end
function SF:SetHorizontalScroll(v) P[self].hscroll = tonumber(v) or 0 bump() end
function SF:GetHorizontalScroll() return P[self].hscroll or 0 end
function SF:GetVerticalScrollRange()
  local s = P[self]
  if not s.child then return 0 end
  return max(0, P[s.child].h - (self:GetHeight() or 0))
end
function SF:GetHorizontalScrollRange()
  local s = P[self]
  if not s.child then return 0 end
  return max(0, P[s.child].w - (self:GetWidth() or 0))
end
function SF:UpdateScrollChildRect() end

-- sliders and status bars
-- A model frame (the quest giver's picture, QuestSheet.lua). No figure can be drawn off-game: the frame draws only its
-- own textures. PC.modelFiles = { [npc id] = file id } says for whom GetModelFileID answers a number (a person the
-- game has loaded); for anyone else it answers nothing, as the game did for a person in another zone.
local MD = M.model
PC.modelFiles = {}
function MD:SetCreature(id) P[self].creature = id end
function MD:SetUnit(u) P[self].unit = u end
function MD:SetDisplayInfo(id) P[self].displayInfo = id end
function MD:ClearModel() P[self].creature = nil end
function MD:GetModelFileID() local c = P[self].creature return c and PC.modelFiles[c] or nil end

local SL = M.slider
function SL:SetMinMaxValues(a, b) local s = P[self] s.min, s.max = a, b end
function SL:GetMinMaxValues() local s = P[self] return s.min or 0, s.max or 0 end
function SL:SetValue(v)
  local s = P[self]
  local was = s.value
  s.value = v
  if was ~= v and s.scripts.OnValueChanged then s.scripts.OnValueChanged(self, v, true) end
end
function SL:GetValue() return P[self].value or 0 end
function SL:SetValueStep(v) P[self].step = v end
function SL:GetValueStep() return P[self].step or 0 end
function SL:SetObeyStepOnDrag() end
function SL:SetOrientation(o) P[self].orient = o end
function SL:GetOrientation() return P[self].orient or "HORIZONTAL" end
function SL:SetThumbTexture(t) artFor(self, "thumb", t, "OVERLAY") end
function SL:GetThumbTexture() return P[self].thumb end
function SL:SetStatusBarTexture(t) artFor(self, "bar", t, "ARTWORK") end
function SL:GetStatusBarTexture() return P[self].bar end
function SL:SetStatusBarColor(r, g, b, a) local s = P[self] if s.bar then s.bar:SetVertexColor(r, g, b, a) end end

-- the tooltip: lines as font strings of ours under a backdrop
local T = M.tooltip
function T:SetOwner(owner, anchor) local s = P[self] s.owner, s.anchor = owner, anchor s.lines = {} end
function T:ClearLines() P[self].lines = {} end
function T:AddLine(text, r, g, b, wrap)
  local s = P[self]
  s.lines = s.lines or {}
  s.lines[#s.lines + 1] = { text = tostring(text or ""), c = { r or 1, g or 0.82, b or 0 }, wrap = wrap }
end
function T:AddDoubleLine(a, b2, r, g, b) T.AddLine(self, tostring(a) .. "    " .. tostring(b2), r, g, b) end
function T:SetText(text, r, g, b) P[self].lines = {} T.AddLine(self, text, r or 1, g or 1, b or 1) end
function T:NumLines() return #(P[self].lines or {}) end
function T:IsOwned(o) return P[self].owner == o end
function T:GetOwner() return P[self].owner end
for _, k in ipairs({ "SetHyperlink", "SetItemByID", "SetSpellByID", "SetMinimumWidth", "SetPadding", "AddTexture" }) do
  T[k] = function(self, ...) local s = P[self] s.flags = s.flags or {} s.flags[k] = { ... } end
end

-- textures
local X = M.texture
function X:SetTexture(t, ...)
  local s = P[self]
  if type(t) == "number" and select("#", ...) >= 2 and type((...)) == "number" then   -- the old SetTexture(r, g, b, a)
    s.colour, s.file, s.atlas = { t, (...), (select(2, ...)), (select(3, ...)) or 1 }, nil, nil
    return true
  end
  s.file, s.atlas, s.colour = t, nil, nil
  return true
end
function X:GetTexture() local s = P[self] return s.file or s.atlas end
function X:GetTextureFileID() local s = P[self] return type(s.file) == "number" and s.file or nil end
function X:SetColorTexture(r, g, b, a) local s = P[self] s.colour, s.file, s.atlas = { r or 1, g or 1, b or 1, a or 1 }, nil, nil end
function X:SetAtlas(a, useSize)
  local s = P[self]
  s.atlas, s.file, s.colour = a, nil, nil
  local info = PC.ATLASES[a]
  if useSize and info then s.w, s.h = info.width, info.height bump() end
  if not info then note(missing, "atlas:" .. tostring(a)) end
end
function X:GetAtlas() return P[self].atlas end
function X:SetTexCoord(a, b, c, d, ...)
  local s = P[self]
  if select("#", ...) >= 4 then s.coords = { a, c, b, ... } else s.coords = { a, b, c, d } end
end
function X:GetTexCoord() local c = P[self].coords or { 0, 1, 0, 1 } return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4] end
function X:SetVertexColor(r, g, b, a) P[self].vertex = { r or 1, g or 1, b or 1, a or 1 } end
function X:GetVertexColor() local v = P[self].vertex or { 1, 1, 1, 1 } return v[1], v[2], v[3], v[4] end
function X:SetDesaturated(v) P[self].desat = v and true or false end
function X:SetBlendMode(m) P[self].blend = m end
function X:SetRotation(r) P[self].rot = r end
function X:SetHorizTile() end
function X:SetVertTile() end
function X:SetSnapToPixelGrid() end
function X:SetTexelSnappingBias() end

-- font strings
local FS = M.fontstring
local function fontObject(o)
  if type(o) == "string" then o = rawget(G, o) end
  if type(o) == "table" and type(o.GetFont) == "function" then return o end
  return nil
end
function FS:SetFont(file, size, flags)
  local s = P[self]
  if type(file) ~= "string" or type(size) ~= "number" or size <= 0 then return false end
  s.font = { file, size, flags or "" }
  bump()
  return true
end
function FS:GetFont()
  local s = P[self]
  if s.font then return s.font[1], s.font[2], s.font[3] end
  return nil
end
function FS:SetFontObject(o)
  local s = P[self]
  local fo = fontObject(o)
  if not fo then note(missing, "font object:" .. tostring(o)) return end
  s.fontObj = fo
  local f, z, fl = fo:GetFont()
  s.font = { f, z, fl or "" }
  local okC, r, g, b = pcall(fo.GetTextColor, fo)
  if okC and type(r) == "number" and not s.colourSet then s.colour = { r, g, b, 1 } end
  local sh = rawget(fo, "__shadow")
  if s.shadowSet == nil then s.shadow = sh and { 1, -1 } or nil end
  bump()
end
function FS:GetFontObject() return P[self].fontObj end
function FS:SetText(t)
  local s = P[self]
  t = t ~= nil and tostring(t) or ""
  if s.text ~= t then s.text = t bump() end
end
function FS:SetFormattedText(fmt, ...) FS.SetText(self, string.format(fmt, ...)) end
function FS:GetText() local t = P[self].text return t ~= "" and t or nil end
function FS:SetTextColor(r, g, b, a) local s = P[self] s.colour, s.colourSet = { r or 1, g or 1, b or 1, a or 1 }, true end
function FS:GetTextColor() local c = P[self].colour or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end
function FS:SetJustifyH(j) P[self].jh = j end
function FS:GetJustifyH() return P[self].jh or "CENTER" end
function FS:SetJustifyV(j) P[self].jv = j end
function FS:GetJustifyV() return P[self].jv or "MIDDLE" end
function FS:SetWordWrap(v) P[self].wrap = v and true or false bump() end
function FS:GetWordWrap() return P[self].wrap ~= false end
function FS:CanWordWrap() return P[self].wrap ~= false end
function FS:SetNonSpaceWrap(v) P[self].nonSpace = v end
function FS:SetMaxLines(n) P[self].maxLines = tonumber(n) or 0 bump() end
function FS:GetMaxLines() return P[self].maxLines or 0 end
function FS:SetShadowOffset(x, y) local s = P[self] s.shadowSet = true s.shadow = ((x or 0) ~= 0 or (y or 0) ~= 0) and { x, y } or nil end
function FS:GetShadowOffset() local sh = P[self].shadow return sh and sh[1] or 0, sh and sh[2] or 0 end
function FS:SetShadowColor(r, g, b, a) P[self].shadowColour = { r, g, b, a } end
function FS:SetSpacing(v) P[self].spacing = v end
function FS:SetIndentedWordWrap() end
function FS:SetTextHeight(h) local s = P[self] if s.font then s.font[2] = h bump() end end
function FS:SetTextScale(v) P[self].tscale = v end
function FS:GetStringWidth() local _, nat = textBox(P[self], 1, nil) return nat end
function FS:GetUnboundedStringWidth() return FS.GetStringWidth(self) end
local function boxWidth(self)
  local s = P[self]
  local r = rectOf(self)
  if r and (#s.points >= 2 or s.w > 0) then return units(self, r[3] - r[1]) end
  return s.w > 0 and s.w or nil
end
function FS:GetStringHeight()
  local s = P[self]
  local w = boxWidth(self)
  local _, _, h = textBox(s, 1, w)
  return h
end
function FS:GetWrappedWidth() local _, nat = textBox(P[self], 1, boxWidth(self)) return nat end
function FS:GetNumLines() local lines = textBox(P[self], 1, boxWidth(self)) return #lines end
function FS:IsTruncated()
  local s = P[self]
  local w = boxWidth(self)
  local _, nat = textBox(s, 1, nil)
  return w ~= nil and nat > w + 0.5
end

function makeTexture(parent, name, layer, template, sub)
  local o, s = newRegion("Texture", name, parent)
  s.layer, s.sub, s.template = layer or "ARTWORK", tonumber(sub) or 0, template
  return o
end
function makeFontString(parent, name, layer, template)
  local o, s = newRegion("FontString", name, parent)
  s.layer, s.sub, s.text = layer or "ARTWORK", 0, ""
  if template then
    if fontObject(template) then FS.SetFontObject(o, template)
    else note(missing, "font template:" .. tostring(template)) end
  end
  return o
end

---------------------------------------------------------------------------------------------------------------
-- Templates (stand-ins shaped like Blizzard's; sizes and parts are guesses)
---------------------------------------------------------------------------------------------------------------

-- A texture of ours named "template:<what>" (tools/picture.py's stand-in table gives it a colour)
local function part(f, what, layer, sub)
  local t = makeTexture(f, nil, layer or "BACKGROUND", nil, sub or 0)
  t:SetTexture("template:" .. what)
  return t
end
local function edgeFrame(f, what, inset, level)
  local nine = makeFrame("Frame", nil, f)
  nine:SetAllPoints(f)
  P[nine].level = levelOf(f) + (level or 0)
  P[nine].levelFrom = f
  local th = inset or 3
  for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = part(nine, what, "BORDER")
    t:SetPoint(e[1]) t:SetPoint(e[2])
    if i <= 2 then t:SetHeight(th) else t:SetWidth(th) end
  end
  return nine
end

local function portraitFrame(f, name, withInset, withPortrait)
  rawset(f, "Bg", part(f, "Frame.Bg", "BACKGROUND", -6))
  f.Bg:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
  f.Bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  local tb = part(f, "Frame.TitleBg", "BACKGROUND", -5)
  tb:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
  tb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2)
  tb:SetHeight(21)
  rawset(f, "TitleBg", tb)
  local tc = makeFrame("Frame", nil, f)
  tc:SetPoint("TOPLEFT", f, "TOPLEFT", withPortrait and 58 or 0, -1)
  tc:SetPoint("TOPRIGHT", f, "TOPRIGHT", -24, -1)
  tc:SetHeight(20)
  local tt = makeFontString(tc, name and (name .. "TitleText") or nil, "OVERLAY", "GameFontNormal")
  tt:SetPoint("TOP", f, "TOP", 0, -5)
  tt:SetPoint("LEFT", tc, "LEFT", 0, 0)
  tt:SetPoint("RIGHT", tc, "RIGHT", 0, 0)
  tt:SetWordWrap(false)
  rawset(tc, "TitleText", tt)
  rawset(f, "TitleContainer", tc)
  rawset(f, "NineSlice", edgeFrame(f, "Frame.Edge", 3, 400))
  if withPortrait then
    local pc = makeFrame("Frame", nil, f)
    pc:SetSize(62, 62)
    pc:SetPoint("TOPLEFT", f, "TOPLEFT", -5, 7)
    P[pc].level = levelOf(f) + 401
    local p = makeTexture(pc, name and (name .. "Portrait") or nil, "OVERLAY", nil, -1)
    p:SetPoint("TOPLEFT", pc, "TOPLEFT", 3, -3)
    p:SetPoint("BOTTOMRIGHT", pc, "BOTTOMRIGHT", -3, 3)
    p:SetTexture("template:Portrait.Empty")
    rawset(pc, "portrait", p)
    local ring = part(pc, "Portrait.Ring", "OVERLAY", 2)
    ring:SetAllPoints(pc)
    rawset(f, "PortraitContainer", pc)
    rawset(f, "SetPortraitToAsset", function(self, tex) p:SetTexture(tex) end)
    rawset(f, "SetPortraitTextureRaw", function(self, tex) p:SetTexture(tex) end)
  end
  rawset(f, "SetTitle", function(self, t) tt:SetText(t) end)
  local close = makeFrame("Button", name and (name .. "CloseButton") or nil, f, "UIPanelCloseButton")
  rawset(f, "CloseButton", close)
  if withInset then
    local inset = makeFrame("Frame", name and (name .. "Inset") or nil, f, "InsetFrameTemplate")
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -60)
    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 26)
    rawset(f, "Inset", inset)
  end
end

PC.TEMPLATES = {
  ButtonFrameTemplate = function(f, name) portraitFrame(f, name, true, true) end,
  PortraitFrameTemplate = function(f, name) portraitFrame(f, name, false, true) end,
  BasicFrameTemplate = function(f, name) portraitFrame(f, name, false, false) end,
  BasicFrameTemplateWithInset = function(f, name)
    portraitFrame(f, name, false, false)
    local inset = makeFrame("Frame", name and (name .. "Inset") or nil, f, "InsetFrameTemplate")
    inset:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -24)
    inset:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 4)
    rawset(f, "Inset", inset)
  end,
  InsetFrameTemplate = function(f)
    rawset(f, "Bg", part(f, "Inset.Bg", "BACKGROUND", -6))
    f.Bg:SetAllPoints(f)
    rawset(f, "NineSlice", edgeFrame(f, "Inset.Edge", 1, 1))
  end,
  UIPanelCloseButton = function(f)
    f:SetSize(24, 24)
    f:SetPoint("TOPRIGHT", P[f].parent, "TOPRIGHT", 1, 0)
    P[f].level = levelOf(P[f].parent) + 402
    B.SetNormalTexture(f, "template:CloseButton")
  end,
  UIPanelButtonTemplate = function(f)
    f:SetSize(40, 22)
    rawset(f, "Left", part(f, "PanelButton.Up", "BACKGROUND"))
    f.Left:SetAllPoints(f)
    local off = part(f, "PanelButton.Disabled", "BACKGROUND", 1)
    off:SetAllPoints(f)
    off:Hide()
    P[f].offTex, P[f].normalTex = off, f.Left
    P[f].fontObj, P[f].offFont = "GameFontNormal", "GameFontDisable"
    rawset(f, "Text", buttonText(f))
  end,
  UICheckButtonTemplate = function(f)
    f:SetSize(26, 26)
    B.SetNormalTexture(f, "template:CheckButton.Up")
    K.SetCheckedTexture(f, "template:CheckButton.Check")
    local t = makeFontString(f, nil, "ARTWORK", "GameFontNormalSmall")
    t:SetPoint("LEFT", f, "RIGHT", 0, 1)
    rawset(f, "Text", t)
  end,
  InputBoxTemplate = function(f)
    local bg = part(f, "InputBox", "BACKGROUND")
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", -5, 0)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    E.SetFontObject(f, "ChatFontNormal")
  end,
  SearchBoxTemplate = function(f) PC.TEMPLATES.InputBoxTemplate(f) end,
  PanelTabButtonTemplate = function(f)
    f:SetSize(80, 32)
    B.SetNormalTexture(f, "template:Tab")
    rawset(f, "Text", buttonText(f))
  end,
  LargeItemButtonTemplate = function(f, name)
    f:SetSize(147, 41)
    local icon = makeTexture(f, name and (name .. "IconTexture") or nil, "BORDER")
    icon:SetSize(39, 39)
    icon:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    rawset(f, "Icon", icon)
    local nf = part(f, "LargeItemButton.NameFrame", "BACKGROUND")
    nf:SetSize(130, 64)
    nf:SetPoint("LEFT", icon, "RIGHT", -10, 0)
    rawset(f, "NameFrame", nf)
    local nm = makeFontString(f, name and (name .. "Name") or nil, "BORDER", "GameFontHighlight")
    nm:SetSize(90, 38)
    nm:SetPoint("LEFT", nf, "LEFT", 15, 0)
    nm:SetJustifyH("LEFT")
    rawset(f, "Name", nm)
    local ct = makeFontString(f, name and (name .. "Count") or nil, "BORDER", "NumberFontNormal")
    ct:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -5, 2)
    ct:SetJustifyH("RIGHT")
    rawset(f, "Count", ct)
  end,
  BackdropTemplate = function() end,
  TooltipBackdropTemplate = function(f) F.SetBackdrop(f, { bgFile = "template:Tooltip.Bg", edgeFile = "template:Tooltip.Edge" }) end,
  UIPanelScrollBarTemplate = function(f)
    f:SetWidth(16)
    local tr = part(f, "ScrollBar.Track", "BACKGROUND")
    tr:SetAllPoints(f)
    SL.SetThumbTexture(f, "template:ScrollBar.Thumb")
  end,
  OptionsSliderTemplate = function(f) f:SetSize(144, 17) part(f, "Slider.Track"):SetAllPoints(f) end,
  UISliderTemplate = function(f) f:SetSize(144, 17) part(f, "Slider.Track"):SetAllPoints(f) end,
  WowStyle1DropdownTemplate = function(f)
    f:SetSize(150, 26)
    part(f, "Dropdown.Bg"):SetAllPoints(f)
    rawset(f, "Text", buttonText(f))
    P[f].fontObj = "GameFontHighlightSmall"
    f.Text:SetFontObject("GameFontHighlightSmall")
  end,
  MinimalSliderWithSteppersTemplate = function(f)
    f:SetSize(200, 20)
    local s = makeFrame("Slider", nil, f)
    s:SetAllPoints(f)
    rawset(f, "Slider", s)
  end,
}

function makeFrame(kind, name, parent, template)
  if not FRAME_TYPES[kind] then error("CreateFrame: Unknown frame type '" .. tostring(kind) .. "'", 3) end
  if type(parent) == "string" then parent = rawget(G, parent) end
  local o, s = newRegion(kind, name, parent)
  s.template = template
  if kind == "Button" or kind == "CheckButton" then s.enabled = true end
  if type(template) == "string" then
    for t in template:gmatch("[^,%s]+") do
      local fn = PC.TEMPLATES[t]
      templatesUsed[t] = (templatesUsed[t] or 0) + 1
      if fn then fn(o, name) else note(missing, "template:" .. t) end
    end
  end
  return o
end
PC.makeFrame = makeFrame

---------------------------------------------------------------------------------------------------------------
-- Install: client.lua's world, then the UI part replaced
---------------------------------------------------------------------------------------------------------------

local function fontObj(name, def)
  local fo = { __shadow = def[5] }
  local font, colour = { def[1], def[2], def[3] }, { def[4][1], def[4][2], def[4][3], 1 }
  function fo:GetFont() return font[1], font[2], font[3] end
  function fo:SetFont(f, z, fl) font = { f, z, fl or "" } return true end
  function fo:GetTextColor() return colour[1], colour[2], colour[3], colour[4] end
  function fo:SetTextColor(r, g, b, a) colour = { r, g, b, a or 1 } end
  function fo:GetName() return name end
  function fo:CopyFontObject(other)
    other = fontObject(other)
    if other then font = { other:GetFont() } colour = { other:GetTextColor() } fo.__shadow = rawget(other, "__shadow") end
  end
  function fo:SetShadowOffset(x, y) fo.__shadow = (x or 0) ~= 0 or (y or 0) ~= 0 end
  function fo:SetJustifyH() end
  function fo:SetJustifyV() end
  function fo:SetShadowColor() end
  function fo:SetSpacing() end
  return fo
end

function PC.install(state, o)
  o = o or {}
  screen = { w = tonumber(o.w) or 1417, h = tonumber(o.h) or 874, scale = tonumber(o.scale) or 1 }
  P, regions, gen, missing, absent, templatesUsed = {}, {}, 0, {}, {}, {}
  memo, memoGen, busy, MT, stubs = {}, -1, {}, {}, {}
  setmetatable(G, nil)
  local S = client.install(state)
  client.frameTypes = client.frameTypes or {}
  for k in pairs(FRAME_TYPES) do client.frameTypes[k] = true end

  uiParent = makeFrame("Frame", "UIParent", nil)
  P[uiParent].level = 1
  rawset(G, "WorldFrame", uiParent)
  rawset(G, "CreateFrame", function(kind, name, parent, template)
    if not client.frameTypes[kind] then error("CreateFrame: Unknown frame type '" .. tostring(kind) .. "'", 2) end
    return makeFrame(kind, name, parent, template)
  end)
  rawset(G, "GetScreenWidth", function() return screen.w / screen.scale end)
  rawset(G, "GetScreenHeight", function() return screen.h / screen.scale end)
  rawset(G, "GetCursorPosition", function() return 0, 0 end)
  rawset(G, "UISpecialFrames", {})
  for _, k in ipairs({ "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown", "IsModifierKeyDown", "InCombatLockdown" }) do
    rawset(G, k, function() return false end)
  end
  rawset(G, "PlaySound", function() end)
  rawset(G, "hooksecurefunc", function(t, name, fn)
    if type(t) == "string" then t, name, fn = G, t, name end
    local old = t[name]
    if type(old) == "function" then t[name] = function(...) local r = { old(...) } fn(...) return unpack(r) end end
  end)
  for name, def in pairs(PC.FONT_OBJECTS) do rawset(G, name, fontObj(name, def)) end
  rawset(G, "CreateFont", function(name)
    local fo = fontObj(name, { FRIZ, 12, "", WHITE, false })
    if name then rawset(G, name, fo) end
    return fo
  end)
  rawset(G, "C_Texture", { GetAtlasInfo = function(a) local i = PC.ATLASES[a] if i then return { width = i.width, height = i.height } end return nil end })
  rawset(G, "GetMaterialTextColors", function() return { 0.18, 0.12, 0.06 }, { 0, 0, 0 } end)   -- stand-in colours
  rawset(G, "SetPortraitToTexture", function(tex, file) if type(tex) == "table" and P[tex] then tex:SetTexture(file) end end)
  -- items: the name from Candle's own data (the stand-in has no other), the stand-in icon
  local function itemName(id)
    local NS = rawget(G, "KoboldsCandleNS")
    local ok, r = pcall(function() return NS.DB.item(id) end)
    if not (ok and type(r) == "table" and r.name) then          -- the Items part's name, when a scene loaded it (M1-038)
      local K = rawget(G, "KoboldDB")
      ok, r = pcall(function() return K.item(id) end)
    end
    return ok and type(r) == "table" and r.name or ("Item " .. tostring(id))
  end
  local ci = rawget(G, "C_Item") or {}
  ci.GetItemInfo = function(id) id = tonumber(id) if not id then return nil end
    return itemName(id), "|cffffffff|Hitem:" .. id .. "|h[" .. itemName(id) .. "]|h|r", 1, 10, 1, "Quest", "Quest", 20, "", PC.ICON_ID, 0, 12, 0, 1 end
  ci.GetItemIconByID = function() return PC.ICON_ID end
  ci.GetItemQualityByID = function() return 1 end
  ci.GetItemNameByID = function(id) return itemName(id) end
  ci.GetItemQualityColor = function() return 1, 1, 1, "ffffffff" end
  ci.RequestLoadItemDataByID = function() end
  -- facing: state.facing (radians, default 0.8); state.noFacing = true: no GetPlayerFacing; state.noPosition = true:
  -- no C_Map.GetPlayerMapPosition (the position itself is client.lua's: the player's map only)
  if not (state and state.noFacing) then
    rawset(G, "GetPlayerFacing", function() if state and state.facing == false then return nil end return state and state.facing or 0.8 end)
  end
  if state and state.noPosition then local cm = rawget(G, "C_Map") if type(cm) == "table" then cm.GetPlayerMapPosition = nil end end
  -- bags: state.bags = { [itemID] = count } (none = 0); state.noItemCount = true: no item count call at all
  if not (state and state.noItemCount) then
    ci.GetItemCount = function(id) local b = state and state.bags return type(b) == "table" and tonumber(b[tonumber(id)]) or 0 end
  end
  ci.IsItemDataCachedByID = function() return true end
  rawset(G, "C_Item", ci)
  rawset(G, "C_CurrencyInfo", { GetCoinTextureString = function(c)
    c = tonumber(c) or 0
    local g, s, cc = floor(c / 10000), floor(c / 100) % 100, c % 100
    local out = {}
    if g > 0 then out[#out + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t" end
    if s > 0 then out[#out + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t" end
    if cc > 0 or #out == 0 then out[#out + 1] = cc .. "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" end
    return table.concat(out, " ")
  end })
  local tip = makeFrame("GameTooltip", "GameTooltip", uiParent, "TooltipBackdropTemplate")
  P[tip].strata = "TOOLTIP"
  tip:Hide()
  rawset(G, "Item", { CreateFromItemID = function(_, id)
    return { ContinueOnItemLoad = function(_, fn) fn() end, IsItemEmpty = function() return false end,
      GetItemID = function() return id end, GetItemName = function() return itemName(id) end }
  end })
  -- the world map: our frame, with a canvas (client.lua's had none of the geometry)
  local wm = makeFrame("Frame", "WorldMapFrame", uiParent)
  wm:Hide()
  local canvas = makeFrame("Frame", nil, wm)
  rawset(wm, "GetCanvas", function() return canvas end)
  rawset(wm, "AddDataProvider", function() end)
  rawset(wm, "GetMapID", function() return S.map end)
  -- the game's pin frame levels (Blizzard's UI source, classic_era: absolute, from 2000; the numbers as in
  -- tests/lua/world_stand.lua): Candle's frames on the canvas take their levels from here
  local PIN_LEVEL = { PIN_FRAME_LEVEL_MAP_EXPLORATION = 2001, PIN_FRAME_LEVEL_FOG_OF_WAR = 2003,
    PIN_FRAME_LEVEL_MAP_HIGHLIGHT = 2006, PIN_FRAME_LEVEL_DUNGEON_ENTRANCE = 2012, PIN_FRAME_LEVEL_FLIGHT_POINT = 2013,
    PIN_FRAME_LEVEL_GOSSIP = 2017, PIN_FRAME_LEVEL_AREA_POI = 2018, PIN_FRAME_LEVEL_GROUP_MEMBER = 2749,
    PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER = 2750, PIN_FRAME_LEVEL_CORPSE = 2751, PIN_FRAME_LEVEL_AREA_POI_BANNER = 2752 }
  local pinLevels = { GetValidFrameLevel = function(_, kind)
    if kind == "PIN_FRAME_LEVEL_TOPMOST" then error("attempt to index field 'topMostDefinition' (a nil value)") end
    return PIN_LEVEL[kind] or 2000
  end }
  rawset(wm, "GetPinFrameLevelsManager", function() return pinLevels end)
  client.canvas = canvas

  -- events and frames of ours too (client.lua's own widgets are still in client.frames)
  client.fire = function(event, ...)
    local list = {}
    for _, f in ipairs(client.frames) do list[#list + 1] = f end
    for _, f in ipairs(list) do
      if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
    local mine = {}
    for _, r in ipairs(regions) do local s = P[r] if s.isFrame and s.events[event] then mine[#mine + 1] = r end end
    for _, r in ipairs(mine) do
      local fn = P[r].scripts.OnEvent
      if fn then fn(r, event, ...) end
    end
  end
  -- globals read that do not exist (names starting with a capital: the game's), counted
  setmetatable(G, { __index = function(_, k)
    if type(k) == "string" and k:match("^%u") then note(absent, k) end
    return nil
  end })
  return S
end

-- Every file of the addon's .toc, then ADDON_LOADED (tests/lua/client.lua's load).
function PC.tocFiles(dir)
  local files = {}
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
  return files
end
function PC.load(dir)
  dir = dir:gsub("[/\\]$", "")
  client.load(dir, PC.tocFiles(dir))
end

function PC.settle(seconds)
  client.tick(seconds or 1)
  local list = {}
  for _, r in ipairs(regions) do if P[r].isFrame and P[r].scripts.OnUpdate and isVisible(r) then list[#list + 1] = r end end
  for _, r in ipairs(list) do pcall(P[r].scripts.OnUpdate, r, 0.05) end
end

---------------------------------------------------------------------------------------------------------------
-- The display list and the layout report
---------------------------------------------------------------------------------------------------------------

local pathMemo = {}
local function pathOf(o)
  if pathMemo[o] then return pathMemo[o] end
  local s = P[o]
  local p
  if s.name then p = s.name
  elseif not s.parent then p = "(" .. s.kind .. " " .. s.id .. ")"
  else
    local key
    for k, v in pairs(s.parent) do if v == o and type(k) == "string" then key = k break end end
    if not key then
      local n = 0
      for i, k in ipairs(P[s.parent].kids) do if P[k].kind == s.kind then n = n + 1 end if k == o then key = s.kind .. n break end end
    end
    p = pathOf(s.parent) .. "." .. tostring(key or s.kind)
  end
  pathMemo[o] = p
  return p
end
PC.pathOf = pathOf

local function topOf(o)
  local s = P[o]
  local f = frameOf(o)
  while f and P[f].parent and P[f].parent ~= uiParent do f = P[f].parent end
  return f
end

local function clipOf(o)
  local c
  local f = P[o].parent
  while f do
    local s = P[f]
    if s.clips or s.kind == "ScrollFrame" then
      local r = rectOf(f)
      if r then
        if not c then c = { r[1], r[2], r[3], r[4] }
        else c = { max(c[1], r[1]), max(c[2], r[2]), min(c[3], r[3]), min(c[4], r[4]) } end
      end
    end
    f = s.parent
  end
  return c
end

local function mul(a, b)
  return { (a[1] or 1) * (b[1] or 1), (a[2] or 1) * (b[2] or 1), (a[3] or 1) * (b[3] or 1), (a[4] or 1) * (b[4] or 1) }
end
local function r2(v) return floor(v * 100 + 0.5) / 100 end
local function short(t) t = tostring(t or ""):gsub("\n", " ") if #t > 60 then t = t:sub(1, 57) .. "..." end return t end

function PC.displayList()
  pathMemo = {}
  local items, report = {}, { unresolved = {}, overflow = {}, outsideParent = {}, outsideWindow = {}, zero = {},
    clippedAway = 0, counts = {} }
  local keyed = {}
  for _, o in ipairs(regions) do
    local s = P[o]
    if not s.isFrame and s.layer ~= "HIGHLIGHT" and isVisible(o) then
      local content = (s.kind == "FontString" and visible(s.text) ~= "") or (s.kind == "Texture" and (s.colour or s.file or s.atlas))
      if content then
        local r = rectOf(o)
        if not r then
          report.unresolved[#report.unresolved + 1] = { owner = pathOf(o), kind = s.kind, why = s.why or "?",
            text = s.kind == "FontString" and short(s.text) or nil }
        else
          local f = frameOf(o)
          local sc = scaleOf(o)
          local w, h = r[3] - r[1], r[4] - r[2]
          local clip = clipOf(o)
          local away = clip and (r[1] >= clip[3] or r[3] <= clip[1] or r[2] >= clip[4] or r[4] <= clip[2])
          if away then report.clippedAway = report.clippedAway + 1
          else
            local a = alphaOf(o)
            local it = { kind = s.kind == "FontString" and "text" or (s.colour and "rect" or "texture"),
              x = r2(r[1]), y = r2(r[2]), w = r2(w), h = r2(h), owner = pathOf(o), layer = s.layer, sub = s.sub or 0,
              strata = strataOf(f), level = levelOf(f) }
            if clip then it.clip = { r2(clip[1]), r2(clip[2]), r2(clip[3] - clip[1]), r2(clip[4] - clip[2]) } end
            if s.kind == "Texture" then
              local v = s.vertex or { 1, 1, 1, 1 }
              if s.colour then it.rgba = mul(s.colour, v) else it.rgba = { v[1], v[2], v[3], v[4] } end
              it.rgba[4] = (it.rgba[4] or 1) * a
              it.texture = s.atlas or s.file
              it.atlas = s.atlas ~= nil or nil
              it.texcoord = s.coords
              it.desat = s.desat
              it.rot = s.rot
            else
              local file, size, flags = fontOf(s)
              local c = s.colour or { 1, 1, 1, 1 }
              it.text, it.font, it.size, it.flags = s.text, file, r2(size * sc), flags
              it.rgba = { c[1], c[2], c[3], (c[4] or 1) * a }
              it.justifyH, it.justifyV = s.jh or "CENTER", s.jv or "MIDDLE"
              it.wrap = s.wrap ~= false
              it.maxLines = s.maxLines
              it.auto = s.autoW              -- "l" | "r" | "cx": its width is its text's (nothing to cut)
              it.shadow = s.shadow and true or nil
              it.lineH = r2(size * PC.TEXT.line * sc)
              local lines, nat, th = textBox(s, sc, w)
              local _, natural = textBox(s, sc, nil)
              -- (2026-12-15, review of M1-095 M2) a scene that sets PC.TEXT.fit asks the PNG to draw each one-line
              -- text exactly as wide as this stand-in measured it (picture.py spaces its letters to `nat`), so what
              -- the PNG cuts is what the layout cut; no other scene changes
              if PC.TEXT.fit and not it.wrap then it.nat = r2(natural) end
              local cut = false
              if not it.wrap and natural > w + 1 then cut = true end
              if it.wrap and th > h + 1 and h > 0 then cut = true end
              if s.maxLines and s.maxLines > 0 then
                local all = textBox({ text = s.text, font = s.font, wrap = s.wrap }, sc, w)
                if #all > s.maxLines then cut = true end
              end
              if cut then
                it.overflow = true
                report.overflow[#report.overflow + 1] = { owner = it.owner, text = short(s.text),
                  need = r2(it.wrap and th or natural), have = r2(it.wrap and h or w), axis = it.wrap and "height" or "width" }
              end
              -- (M1-102 fix round) a fit scene's wrapped text: the PNG draws the stand-in's own lines (the browser's
              -- narrower face would put a two-line title on one), each spaced to the widest line's measure
              if PC.TEXT.fit and it.wrap and #lines > 1 and not cut then
                it.text, it.wrap, it.nat = table.concat(lines, "\n"), false, r2(nat)
              end
            end
            if w < 1 or h < 1 then report.zero[#report.zero + 1] = { owner = it.owner, kind = it.kind, w = it.w, h = it.h,
              text = it.text and short(it.text) or nil, texture = it.texture and tostring(it.texture) or nil } end
            local pr = f and rectOf(f)
            if pr and f ~= uiParent and (r[1] < pr[1] - 2 or r[2] < pr[2] - 2 or r[3] > pr[3] + 2 or r[4] > pr[4] + 2) and not clip then
              report.outsideParent[#report.outsideParent + 1] = { owner = it.owner, kind = it.kind, rect = { it.x, it.y, it.w, it.h },
                parent = { r2(pr[1]), r2(pr[2]), r2(pr[3] - pr[1]), r2(pr[4] - pr[2]) } }
            end
            local top = topOf(o)
            local tr = top and top ~= uiParent and rectOf(top)
            -- a region cut by a clipping parent is judged by the part that is drawn (a list row scrolled half out
            -- of a list that cuts its children is not "outside the window"; 2026-11-19)
            local vr = r
            if clip then vr = { max(r[1], clip[1]), max(r[2], clip[2]), min(r[3], clip[3]), min(r[4], clip[4]) } end
            local drawn = vr[3] > vr[1] and vr[4] > vr[2]
            if tr and drawn and (vr[1] < tr[1] - 2 or vr[2] < tr[2] - 2 or vr[3] > tr[3] + 2 or vr[4] > tr[4] + 2) then
              local ci = clip or tr
              if not (clip and r[1] >= ci[1] - 2 and r[3] <= ci[3] + 2 and r[2] >= ci[2] - 2 and r[4] <= ci[4] + 2) then
                report.outsideWindow[#report.outsideWindow + 1] = { owner = it.owner, kind = it.kind, window = pathOf(top),
                  rect = { it.x, it.y, it.w, it.h } }
              end
            end
            items[#items + 1] = it
            keyed[it] = { STRATA_I[it.strata] or 4, it.level, P[f].id, LAYER_I[s.layer] or 3, s.sub or 0, s.id }
          end
        end
      end
    end
  end
  table.sort(items, function(a, b)
    local ka, kb = keyed[a], keyed[b]
    for i = 1, 6 do if ka[i] ~= kb[i] then return ka[i] < kb[i] end end
    return false
  end)
  local n = { text = 0, rect = 0, texture = 0 }
  for i, it in ipairs(items) do it.z = i n[it.kind] = n[it.kind] + 1 end
  report.counts = n
  local miss = {}
  for k, v in pairs(missing) do miss[#miss + 1] = { name = k, n = v } end
  table.sort(miss, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
  report.missing = miss
  local abs = {}
  for k, v in pairs(absent) do abs[#abs + 1] = { name = k, n = v } end
  table.sort(abs, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
  report.absent = abs
  local tpl = {}
  for k, v in pairs(templatesUsed) do tpl[#tpl + 1] = { name = k, n = v, standIn = PC.TEMPLATES[k] ~= nil } end
  table.sort(tpl, function(a, b) return a.name < b.name end)
  report.templates = tpl
  report.regions = #regions
  return items, report
end

-- The report as text lines (tools/picture.py prints its own from the JSON; this is for a Lua caller).
function PC.reportText(rep)
  local out = {}
  local function add(s) out[#out + 1] = s end
  add(string.format("items: %d text, %d rect, %d texture (%d regions made, %d clipped away)", rep.counts.text,
    rep.counts.rect, rep.counts.texture, rep.regions, rep.clippedAway))
  add("unresolved: " .. #rep.unresolved)
  for i, u in ipairs(rep.unresolved) do if i <= 20 then add("  " .. u.owner .. " (" .. u.kind .. "): " .. u.why) end end
  add("overflow: " .. #rep.overflow)
  for i, u in ipairs(rep.overflow) do if i <= 20 then add(string.format("  %s: %q needs %s, has %s (%s)", u.owner, u.text, u.need, u.have, u.axis)) end end
  add("zero size with content: " .. #rep.zero)
  add("outside parent: " .. #rep.outsideParent .. ", outside window: " .. #rep.outsideWindow)
  local m = {}
  for _, x in ipairs(rep.missing) do m[#m + 1] = x.name .. " x" .. x.n end
  add("not implemented: " .. (#m > 0 and table.concat(m, ", ") or "none"))
  return out
end

---------------------------------------------------------------------------------------------------------------
-- JSON
---------------------------------------------------------------------------------------------------------------

local function enc(v, out)
  local t = type(v)
  if t == "nil" then out[#out + 1] = "null"
  elseif t == "boolean" then out[#out + 1] = v and "true" or "false"
  elseif t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "null"
    elseif v == floor(v) and abs(v) < 1e15 then out[#out + 1] = string.format("%d", v)
    else out[#out + 1] = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", "") end
  elseif t == "string" then
    out[#out + 1] = '"' .. v:gsub('[%c"\\]', function(c)
      if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n"
      elseif c == "\t" then return "\\t" elseif c == "\r" then return "\\r" end
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif t == "table" then
    if #v > 0 or next(v) == nil then
      out[#out + 1] = "["
      for i, x in ipairs(v) do if i > 1 then out[#out + 1] = "," end enc(x, out) end
      out[#out + 1] = "]"
    else
      out[#out + 1] = "{"
      local keys = {}
      for k in pairs(v) do keys[#keys + 1] = tostring(k) end
      table.sort(keys)
      for i, k in ipairs(keys) do
        if i > 1 then out[#out + 1] = "," end
        enc(k, out)
        out[#out + 1] = ":"
        enc(v[k], out)
      end
      out[#out + 1] = "}"
    end
  else out[#out + 1] = "null" end
end
function PC.json(v) local out = {} enc(v, out) return table.concat(out) end

function PC.export(path, extra)
  local items, report = PC.displayList()
  local doc = { screen = { w = screen.w, h = screen.h, scale = screen.scale }, items = items, report = report }
  for k, v in pairs(extra or {}) do doc[k] = v end
  local f = assert(io.open(path, "wb"))
  f:write(PC.json(doc))
  f:close()
  return items, report
end

PC.kdb = kdb
PC.P = function(o) return P[o] end
return PC
