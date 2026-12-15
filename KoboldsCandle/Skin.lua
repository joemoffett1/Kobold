-- Kobold's Candle: the skin of the rebuilt window (notes/window.md). Window.lua draws with it; nothing else does.
-- Built 2026-11-18 after three look tests that did not converge on the mockup (notes/ui-mockups-v2.html): every
-- surface, face and symbol here is new. It knows nothing about quests: it draws what it is handed. Window.lua,
-- Panel.lua and QuestSheet.lua draw with it (since 2026-11-19).
--
--   Skin.C                       colour tokens (r, g, b) of the frame, the cards, the buttons, the sheet
--   Skin.FACES                   role -> { file, size, flags }: ONE place for every face and size
--   Skin.font(fs, role [, size]) gives a font string its face by FILE and size (SetFont); never a game font object;
--                                a face the client refuses falls back to the client's own file (Skin.clientFont);
--                                on a ruRU / koKR / zhCN / zhTW client the FILE of the game's own font object for
--                                that kind of text (Skin.FALLBACK_FONT_OBJECTS_FOR) at the role's size (wave C, LANG)
--   Skin.fontStatus()            lines: the locale, and per role the file in use and why (read by the tests)
--   Skin.text(parent, role, colour [, layer])   a new font string in that role, one line, left-aligned
--   Skin.rect(parent, colour [, layer, sub, alpha])   a flat texture
--   Skin.edge(frame, colour [, layer])          a 1 px line on each side of a frame
--   Skin.button(parent, text, onClick)          a red button of ours; it hugs its label (Skin.place, Skin.setLabel)
--   Skin.link(parent, role, colour, onClick)    a text that can be clicked (the button is drawn around the text)
--   Skin.chip(parent, text, onClick)            a small rounded-looking toggle (Skin.place, Skin.setOn)
--   Skin.colour(key)             r, g, b of a quest colour key (grey green yellow orange blue red, done, dim)
--   Skin.marksMode() / setMarksMode(k)          "art" | "glyph" (settings.candleMarks)
--   Skin.mark(parent)            a mark icon: obj:Set(mark, colourKey, size), obj:SetCount(n); "progress" (a held quest
--                                not finished) is the turn-in "?" in GREY whatever the colour key (MARKS2, 2026-11-19)
--   Skin.badge(frame)            an objective place's badge drawn on a frame of the caller's: obj:Set(kind, rgb, size
--                                [, mode]) (kind: Skin.BADGE_ORDER), obj:Ring(on), obj:Hide(), obj:Show()
--   Skin.corpse(parent)          the character's body on the map: obj:Set(size)
--   Skin.kind(parent)            a kind symbol: obj:Set(kindRow | key, size [, env])
--   Skin.resolve(key)            what draws an icon: { how = "atlas" | "file" | "glyph" | "badge" | "drawn", ... }
--   Skin.REGISTRY                every icon the window may use (the icon sheet, /candle icons, went on 2026-12-13)
--   Skin.probes()                "kind;name;what" lines of everything probed this session (read by the tests; the
--                                saved copy, collect.look, and /candle look parts were removed 2026-12-13, M1-055)
--   Skin.reset()                 forget every probe (tests)
--
-- Every game call is behind type() and pcall. In the tests' stand-in an unknown key of a frame answers with a
-- function, so our own state is kept in tables of ours, never on a frame.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Skin = NS.Skin or {}
NS.Skin = Skin

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

-- o:m(...) when the object has that method. -> ok, first return
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  local ok, r = pcall(f, o, ...)
  return ok, r
end
Skin.call = call

local function hex(s)
  return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255 }
end

---------------------------------------------------------------------------------------------------------------
-- Tokens (the mockup's values)
---------------------------------------------------------------------------------------------------------------

Skin.C = {
  panel = hex("2b2520"), bar = hex("201b17"), mapBg = hex("1a1714"), edge = hex("7a6236"), line = hex("3f3426"),
  card = hex("3a2d1c"), cardEdge = hex("4a3d2b"), cardHover = hex("44351f"), cardSel = hex("5a431f"),
  cardSelEdge = hex("a07c3a"),
  gold = hex("f3c552"), text = hex("e8dcc0"), dim = hex("a89877"), faint = hex("6f6350"),
  btn = hex("7c1712"), btnHover = hex("962019"), btnEdge = hex("c8a45a"), btnText = hex("ffd774"),
  chip = hex("2b2520"), chipOn = hex("e0a63a"), chipEdge = hex("6b5a3e"), chipText = hex("d8c8a4"), chipOnText = hex("2b1d0c"),
  input = hex("15120f"), inputEdge = hex("5a4a32"),
  ink = hex("2e1f0f"), inkTitle = hex("3b2410"), inkDim = hex("6e5638"), inkRule = hex("a88a5a"),
  paper = hex("dcc79d"), link = hex("7c1712"),
  badge = hex("4a3d2b"), badgeText = hex("f3e3b8"),
  scroll = hex("5a4a32"), track = hex("1f1a15"),
  flame = hex("f0a030"),
}

-- The Compendium's two surfaces (ticket M1-035), from the HTML prototype's "parch" palette (docs/work/
-- kobolds-compendium/prototype/compendium.html, PALS: `c` the dark frame, `p` the reading surface). Named wk* (the
-- frame: top bar, Browse tree) and pg* (the page). A see-through value of the prototype is kept as its colour here;
-- its alpha is in Skin.WIKI_ALPHA under the same name. The page's ground is the prototype's parchment with its light
-- wash (#d6be88 under rgba(244,230,190,.5)), worked out as one flat colour. Nothing else in Candle uses these.
Skin.C.wkWin = hex("1e1915"); Skin.C.wkBar = hex("191512"); Skin.C.wkPanel = hex("2a221b"); Skin.C.wkPanel2 = hex("332a20")
Skin.C.wkLine = hex("6b5a3a"); Skin.C.wkLine2 = hex("463a28"); Skin.C.wkGold = hex("f2c14e"); Skin.C.wkTitle = hex("fff3cf")
Skin.C.wkText = hex("e9dec3"); Skin.C.wkDim = hex("a39679"); Skin.C.wkFaint = hex("978b70"); Skin.C.wkFrame = hex("8a7445")
Skin.C.wkTree = hex("14100d"); Skin.C.wkWell = hex("0f0d0b")
Skin.C.pgPaper = hex("e5d2a3"); Skin.C.pgShade = hex("4a3210"); Skin.C.pgPanel = hex("fffae8"); Skin.C.pgPanel2 = hex("5a1509")
Skin.C.pgLine = hex("8e7340"); Skin.C.pgLine2 = hex("4a3210"); Skin.C.pgGold = hex("5a1509"); Skin.C.pgTitle = hex("3b1005")
Skin.C.pgText = hex("2b1d0e"); Skin.C.pgDim = hex("4a3619"); Skin.C.pgFaint = hex("523d1e"); Skin.C.pgLink = hex("083a7a")
Skin.C.pgGreen = hex("0f4a1a"); Skin.C.pgRed = hex("7d1109"); Skin.C.pgCard = hex("fffae8"); Skin.C.pgPic = hex("3a2f22")
Skin.C.pgOnAccent = hex("f6e7ba")
Skin.WIKI_ALPHA = { wkTree = 0.88, pgShade = 0.08, pgPanel = 0.42, pgPanel2 = 0.12, pgLine2 = 0.32, pgCard = 0.5,
  pgGild = 0.55, pgGild2 = 0.22 }

-- The hub's colour roles (the one window, slice S00, 2026-12-13; notes/hub.md): the same prototype's "parch" palette,
-- its dark set `c` (the hub is dark in every palette; hub-a-spec.md part 15, "Colour roles on the hub"). The base
-- palette only: the other four palettes are a later ticket. Named hub*; where the Compendium's frame already has the
-- value, the hub's name is the SAME table as the wk* one, so the two can never drift. A see-through value is kept as
-- its colour here, its alpha in Skin.HUB_ALPHA under the same name. Nothing but the hub's files uses these.
--   a quest you can take, at your level (its name)      hubYellow
--   a quest that is hard for you (its name)              hubOrange
--   a repeatable quest (its name); links                 hubBlue
--   done, ready to hand in, a tick                       hubGreen
--   experience                                           hubXp
--   money, headings, the chosen tab, chain marks, a card's left edge, the progress bar    hubGold
--   normal, second-rank and faintest text; a title       hubText, hubDim, hubFaint; hubTitle
--   a card or button fill; hover and the chosen row      hubPanel, hubPanel2
--   firm border; thin rule; the window's own border      hubLine, hubLine2; hubFrame
--   the window's ground; the top bar's band; the tab strip's band    hubWin; hubBar; hubShade
--   the chosen chip and its text; a chip not chosen      hubAccent, hubOnAccent; hubChip
--   the search box's fill, the empty part of a bar       hubWell;  a bar's track  hubTrack
--   "you cannot" (Professions)                           hubRed
--   item names by quality                                hubQ1 (poor), hubQ2 (common), hubGreen, hubBlue, hubPurple
--   every other row's stripe; a card's ground            hubZebra; hubCard
--   the legend on the map: its strip and its text (light on dark in every palette)        hubLegend, hubLegendText
Skin.C.hubWin = Skin.C.wkWin; Skin.C.hubBar = Skin.C.wkBar; Skin.C.hubPanel = Skin.C.wkPanel; Skin.C.hubPanel2 = Skin.C.wkPanel2
Skin.C.hubLine = Skin.C.wkLine; Skin.C.hubLine2 = Skin.C.wkLine2; Skin.C.hubGold = Skin.C.wkGold; Skin.C.hubTitle = Skin.C.wkTitle
Skin.C.hubText = Skin.C.wkText; Skin.C.hubDim = Skin.C.wkDim; Skin.C.hubFaint = Skin.C.wkFaint; Skin.C.hubFrame = Skin.C.wkFrame
Skin.C.hubWell = Skin.C.wkWell
Skin.C.hubYellow = hex("ffd83a"); Skin.C.hubOrange = hex("ff7a3c"); Skin.C.hubBlue = hex("5aa8ff"); Skin.C.hubGreen = hex("58c86a")
Skin.C.hubRed = hex("e0584d"); Skin.C.hubPurple = hex("b678ff"); Skin.C.hubXp = hex("c9a6ff")
Skin.C.hubQ1 = hex("9d9d9d"); Skin.C.hubQ2 = hex("ffffff")
Skin.C.hubShade = hex("14100d"); Skin.C.hubAccent = hex("f2c14e"); Skin.C.hubOnAccent = hex("000000"); Skin.C.hubChip = hex("1b1612")
Skin.C.hubZebra = hex("ffffff"); Skin.C.hubCard = hex("18130f"); Skin.C.hubTrack = hex("000000")
Skin.C.hubLegend = hex("0f0c09"); Skin.C.hubLegendText = hex("e3d6b3")
Skin.HUB_ALPHA = { hubShade = 0.72, hubZebra = 0.03, hubCard = 0.93, hubTrack = 0.35, hubLegend = 0.84 }

---------------------------------------------------------------------------------------------------------------
-- Faces: by FILE and size. These four files are recorded as accepted by Forever (PLAN.md 7, 2026-11-17).
---------------------------------------------------------------------------------------------------------------

local FRIZ, NARROW, MORPH = "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF", "Fonts\\MORPHEUS.TTF"
Skin.FACES = {
  title = { FRIZ, 17 }, zone = { FRIZ, 18 }, name = { FRIZ, 15 }, body = { FRIZ, 13 }, crumbZone = { FRIZ, 13 },
  line = { NARROW, 12 }, head = { NARROW, 12 }, count = { NARROW, 12 }, status = { NARROW, 12 }, crumb = { NARROW, 13 },
  button = { NARROW, 13 }, chip = { NARROW, 12 }, input = { NARROW, 13 }, key = { NARROW, 12 }, small = { NARROW, 11 },
  badge = { NARROW, 10 }, num = { NARROW, 11, "OUTLINE" }, chain = { NARROW, 11 }, tip = { NARROW, 12 },
  sheetTitle = { MORPH, 20 }, sheetHead = { MORPH, 15 }, sheetBody = { FRIZ, 13 }, sheetSmall = { NARROW, 12 },
  glyph = { FRIZ, 18, "OUTLINE" },
}

-- The Compendium's faces (ticket M1-035): the prototype's one small type scale (page title 22, section heading 15,
-- small capital labels 10.5, body 13) in the game's three files. Kept apart from Skin.FACES so the status line's
-- roles stay as they are (/candle lang lists Skin.FONT_ROLES); Skin.font takes either table's roles.
Skin.WIKI_FACES = {
  wkBrand = { FRIZ, 15 }, wkCrumb = { NARROW, 13 }, wkTree = { NARROW, 13 }, wkTreeHead = { NARROW, 10 },
  pgTitle = { FRIZ, 20 }, pgKind = { NARROW, 10 }, pgSub = { NARROW, 12 }, pgLead = { FRIZ, 13 },
  pgHead = { FRIZ, 14 }, pgBody = { NARROW, 13 }, pgFact = { NARROW, 13 }, pgLabel = { NARROW, 10 },
  pgNote = { NARROW, 11 }, pgBoxLabel = { NARROW, 11 }, pgBoxValue = { NARROW, 12 }, pgPic = { NARROW, 12 },
}

-- The roles in the order the status line lists them.
Skin.FONT_ROLES = { "title", "zone", "name", "body", "crumbZone", "line", "head", "count", "status", "crumb", "button",
  "chip", "input", "key", "small", "badge", "num", "chain", "tip", "sheetTitle", "sheetHead", "sheetBody", "sheetSmall",
  "glyph" }

-- When a face cannot be set (SetFont answers false or raises, or the font string has no font afterwards: a client
-- whose language lacks these files, review R15), the client's own font file is used at the same size: the global
-- STANDARD_TEXT_FONT, else the file a game font object READS back with GetFont (never assigned to our text).
Skin.FALLBACK_FONT_OBJECTS = { "GameFontNormal", "GameFontHighlight", "SystemFont_Shadow_Med1" }

-- On a client whose script our three files lack (Skin.SCRIPT_LOCALES), each role takes the FILE of the game's own
-- font object for that kind of text, read with GetFont, at the ROLE's size and flags (so every box keeps its size).
-- The object itself is never given to a font string: tests/lua/window_mock.lua pins that no game font object is given to our text (and the owner's
-- client replaces those objects' files with a wider face; on enUS nothing here is read). The object names are the
-- ones every client of the modern UI defines; none is recorded on Forever: a name the client lacks falls through to
-- the globals, then to Skin.clientFont(), then to our own face. A role not listed has no obvious object (name:
-- UNIT_NAME_FONT first). Symbol roles (Skin.SYMBOL_ROLES: digits, "!" and "?") keep our face on every client.
Skin.FALLBACK_FONT_OBJECTS_FOR = {}
local function forRoles(t, object, roles) for r in roles:gmatch("%S+") do t[r] = object end end
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "GameFontNormalLarge", "title zone")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "GameFontNormal", "crumbZone")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "GameFontHighlight", "body")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "QuestTitleFont", "sheetTitle sheetHead")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "QuestFont", "sheetBody")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "ChatFontNormal",
  "line head count status crumb button chip input key small badge chain tip sheetSmall")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "GameFontNormalLarge", "wkBrand pgTitle")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "GameFontHighlight", "pgLead pgHead")
forRoles(Skin.FALLBACK_FONT_OBJECTS_FOR, "ChatFontNormal",
  "wkCrumb wkTree wkTreeHead pgKind pgSub pgBody pgFact pgLabel pgNote pgBoxLabel pgBoxValue pgPic")
Skin.SYMBOL_ROLES = { glyph = true, num = true }
Skin.SCRIPT_LOCALES = { ruRU = "Cyrillic", koKR = "Korean", zhCN = "Simplified Chinese", zhTW = "Traditional Chinese" }

local fontLog = {}      -- file -> "took" | "refused" | "refused, the client's font used"
local clientFont = nil  -- the client's own file (false: none found)
local objFile = {}      -- game font object name -> the file it reads back (false: none); cleared with Skin.latin's answer
local roleLog = {}      -- role -> { file, size, via, why } of the last Skin.font call for it (no game call: a note)

-- Skin.clientFont() -> the client's own text file (STANDARD_TEXT_FONT, else a FALLBACK_FONT_OBJECTS entry's file).
-- Skin.clientFont(objectName) -> the file that game font object reads back (GetFont), nil when it has none. Read only.
function Skin.clientFont(objectName)
  if objectName ~= nil then
    if type(objectName) ~= "string" then return nil end
    local known = objFile[objectName]
    if known ~= nil then return known or nil end
    objFile[objectName] = false
    local o = rawget(_G, objectName)
    if isTable(o) and isFn(o.GetFont) then
      local ok, file = pcall(o.GetFont, o)
      if ok and type(file) == "string" and file ~= "" then objFile[objectName] = file return file end
    end
    return nil
  end
  if clientFont ~= nil then return clientFont or nil end
  clientFont = false
  local s = rawget(_G, "STANDARD_TEXT_FONT")
  if type(s) == "string" and s ~= "" then clientFont = s; Skin.parts.font = "STANDARD_TEXT_FONT" return s end
  for _, name in ipairs(Skin.FALLBACK_FONT_OBJECTS) do
    local o = rawget(_G, name)
    if isTable(o) and isFn(o.GetFont) then
      local ok, file = pcall(o.GetFont, o)
      if ok and type(file) == "string" and file ~= "" then clientFont = file; Skin.parts.font = name .. ":GetFont()" return file end
    end
  end
  Skin.parts.font = "none found"
  return nil
end

local function setFont(fs, file, sz, flags)
  local ok, ret = pcall(fs.SetFont, fs, file, sz, flags)
  if not ok or ret == false then return false end
  if isFn(fs.GetFont) then
    local okG, got = pcall(fs.GetFont, fs)
    if okG and got == nil then return false end
  end
  return true
end

-- A face that LOADS but lacks the client's letters is not refused (review LG11, the case R15 names): on a Russian,
-- Korean or Chinese client our three files would draw names as boxes. So the client's language decides first: on the
-- locales of Skin.SCRIPT_LOCALES every role but the symbol roles starts from the client's own file for that kind of
-- text (scriptFont below) at the role's size, and our file is used only when the client gives none. Every other
-- locale (and no answer) keeps our faces, exactly as before wave C. GetLocale is read once, guarded. Which files
-- Forever's non-English clients ship, and whether FRIZQT__ there has the letters, is not recorded: only seen in game.
-- Skin.parts.locale says what was read (in the probes); /candle lang says per role what is in use.
local latin = nil
local localeRead = nil
function Skin.latin()
  if latin ~= nil then return latin end
  latin = true
  objFile, roleLog = {}, {}
  local fn = rawget(_G, "GetLocale")
  local loc
  if isFn(fn) then
    local ok, v = pcall(fn)
    if ok and type(v) == "string" and v ~= "" then loc = v end
  end
  localeRead = loc
  Skin.parts.locale = loc or "not read"
  if loc and Skin.SCRIPT_LOCALES[loc] then latin = false end
  return latin
end

-- The locale read (nil = the client did not say) and the script our faces lack there (nil = none).
function Skin.locale()
  Skin.latin()
  return localeRead, localeRead and Skin.SCRIPT_LOCALES[localeRead] or nil
end

-- The client's file for a role on a script locale. -> file, via (what gave it) | nil
local function scriptFont(role)
  local object = Skin.FALLBACK_FONT_OBJECTS_FOR[role]
  if object then
    local f = Skin.clientFont(object)
    if f then return f, object .. ":GetFont()" end
  end
  local unit, std = rawget(_G, "UNIT_NAME_FONT"), rawget(_G, "STANDARD_TEXT_FONT")
  if role == "name" and type(unit) == "string" and unit ~= "" then return unit, "UNIT_NAME_FONT" end
  if type(std) == "string" and std ~= "" then return std, "STANDARD_TEXT_FONT" end
  if type(unit) == "string" and unit ~= "" then return unit, "UNIT_NAME_FONT" end
  local own = Skin.clientFont()
  if own then return own, Skin.parts.font or "the client's font" end
  return nil
end

-- one record per role, written in place (review F11: Skin.font runs for every text drawn; no table per call)
local function noteRole(role, file, sz, via, why)
  local r = roleLog[role]
  if not r then r = {} roleLog[role] = r end
  r.file, r.size, r.via, r.why = file, sz, via, why
end

local function faceOf(role) return Skin.FACES[role] or Skin.WIKI_FACES[role] end
Skin.faceOf = faceOf

function Skin.font(fs, role, size)
  local f = faceOf(role) or Skin.FACES.body
  local file, sz, flags = f[1], size or f[2], f[3] or ""
  if not isTable(fs) or not isFn(fs.SetFont) then return false end
  local key = faceOf(role) and role or "body"
  if not Skin.latin() and not Skin.SYMBOL_ROLES[key] then
    local own, via = scriptFont(key)
    if own and setFont(fs, own, sz, flags) then
      fontLog[file] = "not used: the client's font for its language"
      noteRole(key, own, sz, via, "the client's font for " .. tostring(Skin.SCRIPT_LOCALES[localeRead]))
      return true
    end
  end
  local took = setFont(fs, file, sz, flags)
  local how = took and "took" or "refused"
  if not took then
    local other = Skin.clientFont()
    if other and other ~= file and setFont(fs, other, sz, flags) then how = "refused, the client's font used" end
    noteRole(key, how == "refused" and file or other, sz, how == "refused" and "Candle's face" or (Skin.parts.font or "the client's font"),
      how)
  else
    noteRole(key, file, sz, "Candle's face", latin and "Candle's own face" or "a symbol role, or the client gave no font")
  end
  if fontLog[file] == nil or (took and fontLog[file] ~= "took") then fontLog[file] = how end
  return took
end

-- Lines for /candle lang: the locale, then per role (Skin.FONT_ROLES) the file and size in use and why. A role not
-- drawn yet says what it would take (on a script locale that reads the game's font objects: a command, not a paint).
function Skin.fontStatus()
  local lat = Skin.latin()
  local loc, script = Skin.locale()
  local out = {}
  if lat then
    out[1] = "locale: " .. (loc or "not read (GetLocale gave nothing)") .. ": Candle's own faces (Friz Quadrata,"
      .. " Arial Narrow, Morpheus), as on the owner's client"
  else
    out[1] = "locale: " .. loc .. " (" .. script .. "): Candle's faces lack these letters, so each kind of text"
      .. " takes the client's own font file at Candle's size; digits and the ! ? signs keep Candle's face"
  end
  for _, role in ipairs(Skin.FONT_ROLES) do
    local face = Skin.FACES[role]
    local r = roleLog[role]
    if r then
      out[#out + 1] = ("  %s: %s %s, %s (%s)"):format(role, tostring(r.file), tostring(r.size), r.via, r.why)
    else
      local file, via = face[1], "Candle's face"
      if not lat and not Skin.SYMBOL_ROLES[role] then
        local f2, v2 = scriptFont(role)
        if f2 then file, via = f2, v2 end
      end
      out[#out + 1] = ("  %s: not drawn yet; would take %s %d, %s"):format(role, tostring(file), face[2], via)
    end
  end
  return out
end

function Skin.text(parent, role, colour, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  Skin.font(fs, role)
  call(fs, "SetJustifyH", "LEFT")
  call(fs, "SetJustifyV", "MIDDLE")
  call(fs, "SetWordWrap", false)
  Skin.ink(fs, colour or Skin.C.text)
  return fs
end

function Skin.ink(fs, c, a)
  c = c or Skin.C.text
  call(fs, "SetTextColor", c[1], c[2], c[3], a or 1)
end

function Skin.fill(tex, c, a)
  c = c or Skin.C.panel
  if isFn(tex and tex.SetColorTexture) then pcall(tex.SetColorTexture, tex, c[1], c[2], c[3], a or 1) end
end

function Skin.rect(parent, c, layer, sub, a)
  local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
  Skin.fill(t, c, a)
  return t
end

-- A 1 px line on each side. -> { top, bottom, left, right }
function Skin.edge(frame, c, layer, sub)
  local e = {}
  for _, side in ipairs({ "top", "bottom", "left", "right" }) do
    local t = Skin.rect(frame, c, layer or "BORDER", sub)
    if side == "top" or side == "bottom" then
      local p = side == "top" and "TOP" or "BOTTOM"
      call(t, "SetPoint", p .. "LEFT", frame, p .. "LEFT", 0, 0)
      call(t, "SetPoint", p .. "RIGHT", frame, p .. "RIGHT", 0, 0)
      call(t, "SetHeight", 1)
    else
      local p = side == "left" and "LEFT" or "RIGHT"
      call(t, "SetPoint", "TOP" .. p, frame, "TOP" .. p, 0, 0)
      call(t, "SetPoint", "BOTTOM" .. p, frame, "BOTTOM" .. p, 0, 0)
      call(t, "SetWidth", 1)
    end
    e[side] = t
  end
  return e
end
function Skin.edgeColour(e, c, a)
  for _, t in pairs(e or {}) do Skin.fill(t, c, a) end
end

---------------------------------------------------------------------------------------------------------------
-- Buttons that hug their label: the label is placed, the button is drawn around it (no width is estimated)
---------------------------------------------------------------------------------------------------------------

local state = setmetatable({}, { __mode = "k" })   -- our own fields of a frame, never written on the frame
Skin.state = state

local function hugger(parent, text, onClick, role, padX, padY)
  local b = CreateFrame("Button", nil, parent)
  local s = { padX = padX, padY = padY, on = false, hover = false }
  state[b] = s
  s.fs = Skin.text(b, role, Skin.C.btnText)
  call(s.fs, "SetText", text or "")
  call(b, "ClearAllPoints")
  call(b, "SetPoint", "TOPLEFT", s.fs, "TOPLEFT", -padX, padY)
  call(b, "SetPoint", "BOTTOMRIGHT", s.fs, "BOTTOMRIGHT", padX, -padY)
  s.bg = Skin.rect(b, Skin.C.btn, "BACKGROUND")
  call(s.bg, "SetAllPoints", b)
  s.edge = Skin.edge(b, Skin.C.btnEdge)
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(self, button)
      if not isFn(onClick) then return end
      local ok, err = pcall(onClick, self, button)      -- a failing click is kept and said, never lost (NS.caught)
      if not ok and isFn(NS.caught) then NS.caught("a button's click", err) end
    end)
    b:SetScript("OnEnter", function() s.hover = true; if s.paint then s.paint() end end)
    b:SetScript("OnLeave", function() s.hover = false; if s.paint then s.paint() end end)
  end
  -- Place(point, rel, relPoint, x, y): where the BUTTON's edge goes; the label is put inside it by the padding
  function s.place(point, rel, relPoint, x, y)
    local dx = point:find("LEFT") and padX or (point:find("RIGHT") and -padX or 0)
    local dy = point:find("TOP") and -padY or (point:find("BOTTOM") and padY or 0)
    call(s.fs, "ClearAllPoints")
    call(s.fs, "SetPoint", point, rel, relPoint or point, (x or 0) + dx, (y or 0) + dy)
  end
  return b, s
end

function Skin.button(parent, text, onClick)
  local b, s = hugger(parent, text, onClick, "button", 10, 6)
  function s.paint()
    Skin.fill(s.bg, (s.hover or s.on) and Skin.C.btnHover or Skin.C.btn)
    Skin.ink(s.fs, Skin.C.btnText)
  end
  s.paint()
  return b
end

function Skin.chip(parent, text, onClick)
  local b, s = hugger(parent, text, onClick, "chip", 9, 4)
  Skin.edgeColour(s.edge, Skin.C.chipEdge)
  function s.paint()
    Skin.fill(s.bg, s.on and Skin.C.chipOn or (s.hover and Skin.C.cardHover or Skin.C.chip))
    Skin.ink(s.fs, s.on and Skin.C.chipOnText or Skin.C.chipText)
    Skin.edgeColour(s.edge, s.on and Skin.C.chipOn or Skin.C.chipEdge)
  end
  s.paint()
  return b
end

function Skin.place(b, point, rel, relPoint, x, y) local s = state[b] if s then s.place(point, rel, relPoint, x, y) end end
function Skin.setLabel(b, text) local s = state[b] if s then call(s.fs, "SetText", text or "") end end
function Skin.setOn(b, on) local s = state[b] if s then s.on = on == true; s.paint() end end

-- A text that can be clicked: the button is drawn around the text (no width is estimated). -> button, font string
function Skin.link(parent, role, colour, onClick)
  local b = CreateFrame("Button", nil, parent)
  local fs = Skin.text(b, role, colour)
  call(b, "SetPoint", "TOPLEFT", fs, "TOPLEFT", -2, 2)
  call(b, "SetPoint", "BOTTOMRIGHT", fs, "BOTTOMRIGHT", 2, -2)
  call(b, "EnableMouse", true)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(self, button)
      if not onClick then return end
      local ok, err = pcall(onClick, self, button)      -- a failing click is kept and said, never lost (NS.caught)
      if not ok and isFn(NS.caught) then NS.caught("a link's click", err) end
    end)
  end
  return b, fs
end

---------------------------------------------------------------------------------------------------------------
-- Quest colours: the game's own table when the client has one (QuestDifficultyColors), else ours
---------------------------------------------------------------------------------------------------------------

Skin.QCOLOUR = { grey = hex("9d9d9d"), green = hex("40c040"), yellow = hex("ffd100"), orange = hex("ff8040"),
  blue = hex("4aa3ff"), red = hex("e0453a"), done = hex("8a8170"), never = hex("8a8170") }
Skin.GAME_KEY = { grey = "trivial", green = "standard", yellow = "difficult", orange = "verydifficult" }

-- The colour of a quest's "!" or "?" where it stands beside the quest's name (a row, the quest page, a chain box),
-- from the quest's mark and its colour key. A low level (grey) quest the character HAS, not finished ("progress") or
-- ready ("turnin"), gets the game's yellow; grey is left only on a low level quest that is not taken (the owner,
-- 2026-11-24, decision P2-043-D1: "Yellow once you have it: a grey quest in your log gets a yellow !, and a yellow ?
-- when ready to hand in; grey icons are left only on low level quests you have not taken"). Every other colour and
-- every other mark comes back as it is. The NAME keeps the quest's own colour: this is for the icon only. Not for
-- the map's grey "?" (a person who takes a quest that is not finished: MarkProto:Set draws that one grey itself).
function Skin.heldColour(mark, colourKey)
  if colourKey == "grey" and (mark == "progress" or mark == "turnin") then return "yellow" end
  return colourKey
end
local colourSrc, colourCache = nil, {}
function Skin.colour(key)
  local hit = colourCache[key]
  if hit then return hit end
  local c = Skin.QCOLOUR[key] or Skin.QCOLOUR.yellow
  local gk = Skin.GAME_KEY[key]
  if gk then
    local t = rawget(_G, "QuestDifficultyColors")
    local e = isTable(t) and t[gk] or nil
    if isTable(e) and type(e.r) == "number" and type(e.g) == "number" and type(e.b) == "number" then
      c = { e.r, e.g, e.b }
      colourSrc = "QuestDifficultyColors"
    elseif colourSrc == nil then
      colourSrc = isTable(t) and "ours (QuestDifficultyColors without " .. gk .. ")" or "ours (no QuestDifficultyColors)"
    end
  end
  colourCache[key] = c
  return c
end
function Skin.colourSource()
  Skin.colour("green")
  return colourSrc or "ours"
end

---------------------------------------------------------------------------------------------------------------
-- Icons: the game's own art, each probed, each with a fallback of ours (PLAN.md 7, "The game's own icons")
---------------------------------------------------------------------------------------------------------------

-- Seen in game 2026-11-18 (build 70959): the tinted "!" art reads well; the padlock art tinted comes out as a dark
-- blob and quest-in-progress-icon-yellow is a row of tiny dots. So "lock" is OUR padlock; the two game pictures
-- stay on the icon sheet as "lockArt" / "progressDots" (not used). "progress" was the "?" art at half strength
-- for an hour; the owner the same evening: "Id also like for in progress to be ... instead of ? unless they can
-- be turned in": it was three dots of OURS (the game's are too small to read), in the mark's colour, until:
-- MARKS2 (owner, 2026-11-19, after looking at the window in game: "the ... should just be a grey ? like when you
-- cant turn a quest in"): "progress" is the game's turn-in "?" (questturnin) DESATURATED and drawn grey at FULL
-- strength (the hour's half-strength "?" is what did not read), the game's own look for a quest not finished. The
-- saved probes recorded SetDesaturated as used on this client and questturnin as found (PLAN.md 7). A client without
-- either draws OUR grey "?" glyph; the glyph mode draws it too. A ready quest keeps the yellow "?".
Skin.PROGRESS_GREY = { 0.70, 0.70, 0.70 }
Skin.MARK_ATLAS = {
  take = { "questnormal" }, turnin = { "questturnin" }, progress = { "questturnin" },
  lock = {}, lockArt = { "questlog-questtypeicon-lock", "QuestSharing-Padlock" },
  progressDots = { "quest-in-progress-icon-yellow" },
  takeBlue = { "quest-repeatable-available" }, turninBlue = { "quest-repeatable-turnin" },
  done = { "common-icon-checkmark" }, never = { "common-icon-redx" },
}
Skin.GLYPH = { take = "!", turnin = "?", progress = "?", progressDots = "...", done = "v", never = "x" }
Skin.KIND_ATLAS = { dungeon = "questlog-questtypeicon-dungeon", raid = "questlog-questtypeicon-raid",
  pvp = "questlog-questtypeicon-pvp", group = "questlog-questtypeicon-group", elite = "nameplates-icon-elite-gold" }
Skin.KIND_LETTER = { dungeon = "D", raid = "R", pvp = "P", group = "G", elite = "E" }
Skin.KIND_WORD = { dungeon = "Dungeon", raid = "Raid", pvp = "PvP", group = "Group", elite = "Elite",
  class = "Class", profession = "Profession" }
-- ChrClasses.IconFileDataID by Candle's class index (Rules.CLASSES; PLAN.md 7)
Skin.CLASS_FILE = { [1] = 626008, [2] = 626003, [3] = 626000, [4] = 626005, [5] = 626004, [7] = 626006,
  [8] = 626001, [9] = 626007, [11] = 625999 }
-- SkillLine.SpellIconFileID of the 12 skills quests ask for (PLAN.md 7)
Skin.SKILL_FILE = { [164] = 136241, [165] = 136247, [171] = 136240, [182] = 136246, [185] = 133971, [186] = 136248,
  [197] = 136249, [202] = 136243, [333] = 136244, [356] = 136245, [393] = 134366, [129] = 135966 }
Skin.SKILL_NAME = { [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy", [182] = "Herbalism",
  [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering", [333] = "Enchanting",
  [356] = "Fishing", [393] = "Skinning", [129] = "First Aid" }
Skin.SKILL_ORDER = { 164, 165, 171, 182, 185, 186, 197, 202, 333, 356, 393, 129 }
-- A creature's KIND as an icon (the hub's Monsters tab, HubTabMonsters.lua, 2026-12-14; notes/hub-tab-monsters.md):
-- one of the game's own icon files per creature type the Compendium part names (C.kind(npc).type, the client's
-- CreatureType words), and per family for a beast or a demon (its hunter pet / warlock pet icon). NOT SEEN ON FOREVER:
-- a file cannot be probed and a wrong name draws a green square, so every name here is on the in-game checklist. The
-- names are the original game's icon files. "Mechanical" is Engineering's own icon by the file id PLAN.md 7 records.
-- A kind that is not here, and a creature with no kind, get CREATURE_NEUTRAL (the icon the quest page already uses).
-- Keys: "creature:<Type>" and "creature:<Type>/<Family>" (Skin.resolve; a family not listed falls back to its type).
Skin.CREATURE_NEUTRAL = "Interface\\Icons\\INV_Misc_QuestionMark"
-- (M1-096) the wiki spot's letter (Skin.resolve("wiki:spot")): the corner mark on our item rows (WikiMenu.lua)
Skin.WIKI_GLYPH = "i"
Skin.CREATURE_KINDS = { "Beast", "Critter", "Demon", "Dragonkin", "Elemental", "Giant", "Humanoid", "Mechanical",
  "Non-combat Pet", "Totem", "Undead" }
Skin.CREATURE_ICON = {
  Beast = "Interface\\Icons\\Ability_Hunter_BeastCall", Critter = "Interface\\Icons\\Spell_Nature_Polymorph",
  Demon = "Interface\\Icons\\Spell_Shadow_SummonInfernal", Dragonkin = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
  Elemental = "Interface\\Icons\\Spell_Frost_SummonWaterElemental", Giant = "Interface\\Icons\\Ability_WarStomp",
  Humanoid = "Interface\\Icons\\INV_Misc_Head_Human_01", Mechanical = 136243, ["Non-combat Pet"] = "Interface\\Icons\\INV_Box_PetCarrier_01",
  Totem = "Interface\\Icons\\Spell_Nature_StoneSkinTotem", Undead = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
}
Skin.CREATURE_FAMILY_ICON = {
  ["Beast/Bat"] = "Interface\\Icons\\Ability_Hunter_Pet_Bat", ["Beast/Bear"] = "Interface\\Icons\\Ability_Hunter_Pet_Bear",
  ["Beast/Bird of Prey"] = "Interface\\Icons\\Ability_Hunter_Pet_Owl", ["Beast/Boar"] = "Interface\\Icons\\Ability_Hunter_Pet_Boar",
  ["Beast/Carrion Bird"] = "Interface\\Icons\\Ability_Hunter_Pet_Vulture", ["Beast/Cat"] = "Interface\\Icons\\Ability_Hunter_Pet_Cat",
  ["Beast/Crab"] = "Interface\\Icons\\Ability_Hunter_Pet_Crab", ["Beast/Crocolisk"] = "Interface\\Icons\\Ability_Hunter_Pet_Crocolisk",
  ["Beast/Gorilla"] = "Interface\\Icons\\Ability_Hunter_Pet_Gorilla", ["Beast/Hyena"] = "Interface\\Icons\\Ability_Hunter_Pet_Hyena",
  ["Beast/Raptor"] = "Interface\\Icons\\Ability_Hunter_Pet_Raptor", ["Beast/Scorpid"] = "Interface\\Icons\\Ability_Hunter_Pet_Scorpid",
  ["Beast/Spider"] = "Interface\\Icons\\Ability_Hunter_Pet_Spider", ["Beast/Tallstrider"] = "Interface\\Icons\\Ability_Hunter_Pet_TallStrider",
  ["Beast/Turtle"] = "Interface\\Icons\\Ability_Hunter_Pet_Turtle", ["Beast/Wind Serpent"] = "Interface\\Icons\\Ability_Hunter_Pet_WindSerpent",
  ["Beast/Wolf"] = "Interface\\Icons\\Ability_Hunter_Pet_Wolf",
  ["Demon/Felhunter"] = "Interface\\Icons\\Spell_Shadow_SummonFelHunter", ["Demon/Imp"] = "Interface\\Icons\\Spell_Shadow_SummonImp",
  ["Demon/Succubus"] = "Interface\\Icons\\Spell_Shadow_SummonSuccubus", ["Demon/Voidwalker"] = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker",
}
-- The player's own marker: atlases tried in order, then the file (Interface\Minimap\MinimapArrow, file id 136431 in the
-- client's tables; a file cannot be probed). Skin.playerFile = false skips the file (tests, a client where it shows
-- as a green square).
Skin.PLAYER_ATLAS = { "minimaparrow", "ui-hud-minimap-arrow-player" }
Skin.PLAYER_FILE = "Interface\\Minimap\\MinimapArrow"

local atlasLog, fileLog = {}, {}
local resolved = {}

function Skin.atlasOk(name)
  local known = atlasLog[name]
  if known ~= nil then return known == "found" end
  local res = "no GetAtlasInfo"
  local CT = rawget(_G, "C_Texture")
  if isTable(CT) and isFn(CT.GetAtlasInfo) then
    local ok, info = pcall(CT.GetAtlasInfo, name)
    res = (ok and info ~= nil) and "found" or "missing"
  end
  atlasLog[name] = res
  return res == "found"
end

local function firstAtlas(list)
  for _, a in ipairs(list or {}) do if Skin.atlasOk(a) then return a end end
  return nil
end

local function classToken(idx)
  local R = NS.Rules
  local c = isTable(R) and isTable(R.CLASSES) and R.CLASSES[idx] or nil
  return c and type(c.name) == "string" and c.name:lower():gsub("%s", "") or nil, c and c.name or nil
end

-- key: "mark:take" ... | "kind:dungeon" ... | "class:<index>" | "skill:<id>"
-- -> { key, how, atlas, file, letter, glyph, found = bool, fallback = text, label }
-- the first UTF-8 character of a name (a Cyrillic or CJK class name is more than one byte), "?" when there is none
local function firstChar(name)
  if type(name) ~= "string" or name == "" then return "?" end
  return name:match("^[%z\1-\127\194-\244][\128-\191]*") or "?"
end

function Skin.resolve(key)
  local hit = resolved[key]
  if hit then return hit end
  local kind, k = tostring(key):match("^(%a+):(.+)$")
  local r = { key = key, found = false }
  if kind == "mark" then
    r.label = k
    local a = firstAtlas(Skin.MARK_ATLAS[k])
    if k == "lock" then r.how, r.fallback, r.ours = "drawn", "a padlock of ours (the game's tinted padlock is unreadable)", true
    elseif k == "progress" then
      r.grey = true
      if a then r.how, r.atlas, r.found, r.fallback = "atlas", a, true, "a grey \"?\" of ours without SetDesaturated"
      else r.how, r.glyph, r.fallback = "glyph", "?", "a grey \"?\" of ours" end
    elseif a then r.how, r.atlas, r.found = "atlas", a, true
    elseif k == "lockArt" then r.how, r.fallback = "drawn", "a padlock of ours"
    else
      r.how, r.glyph, r.fallback = "glyph", Skin.GLYPH[k] or "?", "the glyph \"" .. (Skin.GLYPH[k] or "?") .. "\""
    end
  elseif kind == "kind" then
    r.label = Skin.KIND_WORD[k] or k
    local a = Skin.KIND_ATLAS[k]
    -- the badge's letter on the atlas branch too (review L3, M1-102): an atlas the client lists but SetAtlas refuses
    -- falls back to the badge, which then says P / E / D / R / G, not "?"
    r.letter = Skin.KIND_LETTER[k] or k:sub(1, 1):upper()
    if a and Skin.atlasOk(a) then r.how, r.atlas, r.found = "atlas", a, true
    else r.how, r.fallback = "badge", "a letter badge" end
  elseif kind == "class" then
    local idx = tonumber(k)
    local token, name = classToken(idx)
    r.label = name or ("class " .. k)
    local a = token and ("classicon-" .. token) or nil
    if a and Skin.atlasOk(a) then r.how, r.atlas, r.found = "atlas", a, true
    elseif Skin.CLASS_FILE[idx] then r.how, r.file, r.fallback = "file", Skin.CLASS_FILE[idx], "file " .. Skin.CLASS_FILE[idx]
      r.letter = firstChar(name)
    else r.how, r.letter, r.fallback = "badge", firstChar(name), "a letter badge" end
  elseif kind == "player" then
    -- the character's own position marker on the map, as the game's world map draws it: the minimap's player arrow
    -- (atlas minimaparrow, listed in the client's atlas table, PLAN.md 7), another arrow atlas, the arrow file (it
    -- cannot be probed), else a gold dot of ours (no facing)
    r.label = "You (your character)"
    local a = firstAtlas(Skin.PLAYER_ATLAS)
    if a then r.how, r.atlas, r.found, r.turns = "atlas", a, true, true
    elseif Skin.playerFile ~= false then
      r.how, r.file, r.turns, r.noTrim, r.fallback = "file", Skin.PLAYER_FILE, true, true, "the file " .. Skin.PLAYER_FILE
    else r.how, r.fallback = "dot", "a gold dot of ours (no facing)" end
  elseif kind == "skill" then
    local id = tonumber(k)
    local name = Skin.SKILL_NAME[id]
    local d = NS.DB
    if isTable(d) and isFn(d.skillName) then
      local ok, n = pcall(d.skillName, id)
      if ok and type(n) == "string" and n ~= "" then name = n end
    end
    r.label = name or ("skill " .. k)
    r.letter = (name or "?"):sub(1, 2)
    if Skin.SKILL_FILE[id] then r.how, r.file, r.fallback = "file", Skin.SKILL_FILE[id], "file " .. Skin.SKILL_FILE[id]
    else r.how, r.fallback = "badge", "a letter badge" end
  elseif kind == "spot" then
    -- an objective place's sign (MARKS2): the game's small cursor icon for that action when the client has the atlas
    -- (names from the client's atlas table, build 1.60.1.70938; NOT seen on Forever), else our own sign (Art/sign_*)
    local kk = Skin.BADGE_WORD[k] and k or "go"
    r.label = Skin.BADGE_WORD[kk]
    local a = firstAtlas(Skin.SPOT_ATLAS[kk])
    if a then r.how, r.atlas, r.found = "atlas", a, true
    elseif not Skin.SIGN_OWN[kk] then r.how, r.fallback = "none", "the bare disc (no sign of ours for this kind)"
    else r.how, r.file, r.ours, r.fallback = "file", Skin.SIGN_FILE .. kk, true, "our sign (Art/sign_" .. kk .. ")" end
  elseif kind == "corpse" then
    -- the character's body (MARKS2): a headstone atlas from the client's table (NOT seen on Forever), else ours
    r.label = "Your body"
    local a = firstAtlas(Skin.CORPSE_ATLAS)
    if a then r.how, r.atlas, r.found = "atlas", a, true
    else r.how, r.file, r.ours, r.fallback = "file", Skin.TOMB_FILE, true, "a headstone of ours (Art/tomb)" end
  elseif kind == "creature" then
    -- a creature's kind (the hub's Monsters tab): its family's icon, else its type's, else the neutral one. Always a
    -- file (it cannot be probed): r.neutral says the kind had no icon of its own
    local ty = k:match("^([^/]+)") or k
    local file = Skin.CREATURE_FAMILY_ICON[k] or Skin.CREATURE_ICON[ty]
    r.label = k
    r.how, r.file, r.neutral = "file", file or Skin.CREATURE_NEUTRAL, file == nil or nil
    r.fallback = file and "the kind's icon file" or "the neutral icon (no icon for this kind)"
  elseif kind == "wiki" then
    -- (M1-096) the small spot in an item icon's corner that opens the wiki menu (WikiMenu.lua): a letter of ours on a
    -- dark square, no file and no atlas (nothing to probe; a plain ASCII letter is in every face)
    r.label = "Wiki page or copy name"
    r.how, r.glyph, r.ours, r.fallback = "glyph", Skin.WIKI_GLYPH, true, "the letter \"" .. Skin.WIKI_GLYPH .. "\" of ours"
  else
    r.how, r.letter, r.fallback = "badge", "?", "a letter badge"
  end
  resolved[key] = r
  return r
end

-- A texture that takes a file id. Whether Forever's SetTexture does is NOT known: an error falls back to the badge.
-- (A wrong id draws a green square; that cannot be detected.)
local function setFile(tex, id)
  if not isFn(tex and tex.SetTexture) then return false end
  local ok, ret = pcall(tex.SetTexture, tex, id)
  local good = ok and ret ~= false
  if fileLog[id] == nil or not good then fileLog[id] = good and "set" or ("refused" .. (ok and "" or (": " .. tostring(ret)))) end
  return good
end

local function setAtlas(tex, a)
  if not isFn(tex and tex.SetAtlas) then return false end
  local ok = pcall(tex.SetAtlas, tex, a)
  return ok
end

-- tint: yellow art drawn as it is; any other colour desaturated, then coloured (both behind type checks)
local desatHow = nil
local function tint(tex, colourKey, keepArt)
  local c = Skin.colour(colourKey)
  local desat = not keepArt and colourKey ~= "yellow"
  if isFn(tex.SetDesaturated) then
    pcall(tex.SetDesaturated, tex, desat)
    desatHow = desatHow or "SetDesaturated"
  else
    desatHow = "no SetDesaturated (vertex colour only)"
  end
  if desat then call(tex, "SetVertexColor", c[1], c[2], c[3], 1) else call(tex, "SetVertexColor", 1, 1, 1, 1) end
end

---------------------------------------------------------------------------------------------------------------
-- Marks
---------------------------------------------------------------------------------------------------------------

Skin.MARKS_MODES = { "art", "glyph" }
local memSettings = {}
local function settings()
  if isFn(NS.settings) then
    local ok, s = pcall(NS.settings)
    if ok and isTable(s) then return s end
  end
  return memSettings
end
Skin.settings = settings
function Skin.marksMode()
  local s = settings()
  if isFn(NS.rdEnum) then return NS.rdEnum(s, "candleMarks", "art", Skin.MARKS_MODES) end
  local v = s.candleMarks
  if v ~= "art" and v ~= "glyph" then return "art" end
  return v
end
function Skin.setMarksMode(k)
  k = type(k) == "string" and k:lower() or ""
  if k ~= "art" and k ~= "glyph" then return false end
  settings().candleMarks = k
  return true
end

-- A small padlock of ours (body and shackle), for a client without the lock atlas
local function drawnLock(obj)
  if obj.lock then return obj.lock end
  local f = obj.frame
  local l = {}
  l.body = Skin.rect(f, Skin.C.text, "ARTWORK", 1)
  l.top = Skin.rect(f, Skin.C.text, "ARTWORK", 1)
  l.left = Skin.rect(f, Skin.C.text, "ARTWORK", 1)
  l.right = Skin.rect(f, Skin.C.text, "ARTWORK", 1)
  obj.lock = l
  return l
end
local function layoutLock(obj, s, c)
  local l = drawnLock(obj)
  local f = obj.frame
  local bw, bh = floor(s * 0.7 + 0.5), floor(s * 0.45 + 0.5)
  local sw = floor(s * 0.44 + 0.5)
  local th = max(1, floor(s / 9))
  for _, t in pairs(l) do call(t, "ClearAllPoints"); Skin.fill(t, c); call(t, "Show") end
  call(l.body, "SetPoint", "BOTTOM", f, "BOTTOM", 0, floor(s * 0.08))
  call(l.body, "SetSize", bw, bh)
  call(l.top, "SetPoint", "BOTTOM", l.body, "TOP", 0, floor(s * 0.28))
  call(l.top, "SetSize", sw, th)
  call(l.left, "SetPoint", "TOPLEFT", l.top, "TOPLEFT", 0, 0)
  call(l.left, "SetPoint", "BOTTOMLEFT", l.body, "TOPLEFT", floor((bw - sw) / 2), 0)
  call(l.left, "SetWidth", th)
  call(l.right, "SetPoint", "TOPRIGHT", l.top, "TOPRIGHT", 0, 0)
  call(l.right, "SetPoint", "BOTTOMRIGHT", l.body, "TOPRIGHT", -floor((bw - sw) / 2), 0)
  call(l.right, "SetWidth", th)
end

-- Our dot (a white disc to tint): the badges' disc and rim, the body's rim, the player's fallback. The three dots that
-- stood for "in progress" until MARKS2 are gone (the grey "?" replaced them).
local DOT = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"

local MarkProto = {}
MarkProto.__index = MarkProto

function Skin.mark(parent)
  local f = CreateFrame("Frame", nil, parent)
  local o = setmetatable({ frame = f, size = 20 }, MarkProto)
  o.tex = f:CreateTexture(nil, "ARTWORK")
  call(o.tex, "SetAllPoints", f)
  o.glyph = f:CreateFontString(nil, "OVERLAY")
  Skin.font(o.glyph, "glyph")
  call(o.glyph, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  call(o.glyph, "SetJustifyH", "CENTER")
  call(o.glyph, "SetWordWrap", false)
  o.count = f:CreateFontString(nil, "OVERLAY")
  Skin.font(o.count, "num")
  call(o.count, "SetPoint", "BOTTOMLEFT", f, "BOTTOMRIGHT", -5, -3)
  call(o.count, "SetJustifyH", "LEFT")
  call(o.count, "SetWordWrap", false)
  call(o.count, "SetTextColor", 1, 1, 1, 1)
  call(o.count, "Hide")
  return o
end

-- what = "art" | "glyph" | nil (the setting). -> how it was drawn ("atlas:<name>" | "glyph" | "drawn")
function MarkProto:Set(mark, colourKey, size, what)
  local f, s = self.frame, tonumber(size) or self.size
  self.size, self.mark, self.colourKey = s, mark, colourKey
  call(f, "SetSize", s, s)
  local mode = what or Skin.marksMode()
  local c = Skin.colour(colourKey or "yellow")
  call(self.tex, "Hide"); call(self.glyph, "Hide")
  if self.lock then for _, t in pairs(self.lock) do call(t, "Hide") end end
  call(self.tex, "SetAlpha", 1)
  if mark == "progress" then            -- a grey "?" in both modes (MARKS2), never the mark's colour
    local g = Skin.PROGRESS_GREY
    local r = Skin.resolve("mark:progress")
    if mode ~= "glyph" and r.how == "atlas" and isFn(self.tex.SetDesaturated) then
      local okD = pcall(self.tex.SetDesaturated, self.tex, true)
      if okD and setAtlas(self.tex, r.atlas) then
        desatHow = desatHow or "SetDesaturated"
        call(self.tex, "SetVertexColor", g[1], g[2], g[3], 1)
        call(self.tex, "SetAlpha", 1)
        call(self.tex, "Show")
        self.how = "atlas:" .. r.atlas
        return self.how
      end
    end
    if mode ~= "glyph" and not isFn(self.tex.SetDesaturated) then desatHow = "no SetDesaturated (vertex colour only)" end
    Skin.font(self.glyph, "glyph", max(8, floor(s * 0.85 + 0.5)))
    call(self.glyph, "SetText", "?")
    call(self.glyph, "SetTextColor", g[1], g[2], g[3], 1)
    call(self.glyph, "Show")
    self.how = "glyph"
    return self.how
  end
  -- a ready quest's "?" is always yellow, whatever the quest's level (owner, 2026-11-20: "lets not have the turn in
  -- question marks on the map green or orange even if the quest is. we can keep it yellow or grey like the quest
  -- giver would have over their head"); the quest's level colour stays on its name. Grey says "not finished"
  -- (mark "progress", above). Blue (a repeatable quest's "?") is the game's own and is kept.
  if mark == "turnin" and colourKey ~= "blue" and colourKey ~= "yellow" then
    colourKey = "yellow"
    self.colourKey = colourKey
    c = Skin.colour(colourKey)
  end
  local r
  if colourKey == "blue" and mode == "art" and (mark == "take" or mark == "turnin") then
    local blue = Skin.resolve("mark:" .. mark .. "Blue")
    if blue.found then r = blue end
  end
  if not r then r = Skin.resolve("mark:" .. tostring(mark)) end
  local useGlyph = mode == "glyph" and mark ~= "lock" and mark ~= "lockArt" and mark ~= "done" and mark ~= "never"
  if not useGlyph and r.how == "atlas" and setAtlas(self.tex, r.atlas) then
    tint(self.tex, colourKey or "yellow", r.key == "mark:takeBlue" or r.key == "mark:turninBlue")
    call(self.tex, "SetAlpha", r.alpha or 1)
    call(self.tex, "Show")
    self.how = "atlas:" .. r.atlas
    return self.how
  end
  if mark == "lock" or mark == "lockArt" then
    layoutLock(self, s, c)
    self.how = "drawn"
    return self.how
  end
  local g = Skin.GLYPH[mark] or "?"
  Skin.font(self.glyph, "glyph", max(8, floor(s * 0.85 + 0.5)))
  call(self.glyph, "SetText", g)
  call(self.glyph, "SetTextColor", c[1], c[2], c[3], 1)
  call(self.glyph, "Show")
  self.how = "glyph"
  return self.how
end

function MarkProto:SetCount(n)
  if type(n) == "number" and n > 1 then
    call(self.count, "SetText", tostring(n))
    call(self.count, "Show")
  else
    call(self.count, "Hide")
  end
end

-- A tick for a finished objective: the game's common-icon-checkmark (found on Forever, PLAN.md 7), else ours
-- (two green bars: an upright corner, no rotation). -> frame, how
function Skin.tick(parent, size)
  local s = tonumber(size) or 14
  local f = CreateFrame("Frame", nil, parent)
  call(f, "SetSize", s, s)
  local o = { frame = f }
  if Skin.atlasOk("common-icon-checkmark") then
    local t = f:CreateTexture(nil, "ARTWORK")
    call(t, "SetAllPoints", f)
    if setAtlas(t, "common-icon-checkmark") then o.tex, o.how = t, "atlas:common-icon-checkmark" return o end
  end
  local g = Skin.colour("green")
  local a = Skin.rect(f, g, "ARTWORK")
  local b = Skin.rect(f, g, "ARTWORK")
  local th = max(2, floor(s / 6))
  call(a, "SetSize", th, floor(s * 0.45))
  call(a, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", floor(s * 0.22), floor(s * 0.15))
  call(b, "SetSize", floor(s * 0.62), th)
  call(b, "SetPoint", "BOTTOMLEFT", a, "BOTTOMLEFT", 0, 0)
  o.how = "ours"
  return o
end

---------------------------------------------------------------------------------------------------------------
-- Objective badges (MARKS2, 2026-11-19): a disc in the quest's colour with a dark rim and a sign for what the player
-- does there. Drawn on a frame the host owns (Window.lua's and WorldMarks.lua's pools); no frame of its own.
---------------------------------------------------------------------------------------------------------------

-- "dungeon" / "raid" (2026-12-14): a dungeon quest's objective marked at the instance's entrance (Marks.spotsOf,
-- Model.dungeonOf). Its sign is the quest log's own kind symbol (the atlases PLAN.md 7 records as found on Forever,
-- build 70959); there is no sign file of ours for it (SIGN_OWN), so the glyph mode draws the same atlas, and a client
-- without the atlas draws the bare disc.
Skin.BADGE_ORDER = { "kill", "loot", "object", "talk", "go", "dungeon", "raid" }
Skin.BADGE_WORD = { kill = "kill", loot = "loot", object = "use or open", talk = "talk to", go = "go to",
  dungeon = "dungeon entrance", raid = "raid entrance" }
Skin.SPOT_ATLAS = {
  kill = { "crosshair_attack_32", "cursor_attack_32" }, loot = { "crosshair_lootall_32", "cursor_lootall_32" },
  object = { "crosshair_interact_32", "cursor_interact_32" }, talk = { "crosshair_speak_32", "cursor_speak_32" },
  go = { "crosshair_directions_32", "cursor_directions_32" },
  dungeon = { "questlog-questtypeicon-dungeon" }, raid = { "questlog-questtypeicon-raid" },
}
Skin.SIGN_OWN = { kill = true, loot = true, object = true, talk = true, go = true }   -- Art/sign_<kind>.tga exists
Skin.SIGN_FILE = "Interface\\AddOns\\KoboldsCandle\\Art\\sign_"
Skin.TOMB_FILE = "Interface\\AddOns\\KoboldsCandle\\Art\\tomb"
Skin.CORPSE_ATLAS = { "Navigation-Tombstone-Icon", "deathrecap-icon-tombstone" }
-- The game's own body mark on its map (Blizzard's UI source, classic branch, DeathMapDataProvider.xml,
-- CorpsePinTemplate: 24 x 24, this file and these coordinates; read 2026-11-20, NOT compared in game yet). A file
-- cannot be probed: if Forever's sheet differs the wrong picture shows, and `Skin.CORPSE_GAME = false` goes back.
Skin.CORPSE_POI = { file = "Interface\\Minimap\\POIIcons", 0.875, 1.0, 0.0, 0.125 }
Skin.CORPSE_GAME = true
Skin.SIGN_INK = { 0.10, 0.07, 0.04 }           -- our sign, dark on the disc
local RING = "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga"

local BadgeProto = {}
BadgeProto.__index = BadgeProto
function Skin.badge(f)
  local o = setmetatable({ frame = f, size = 18, ringOn = false, how = "none" }, BadgeProto)
  o.ring = f:CreateTexture(nil, "ARTWORK", nil, 0)
  call(o.ring, "SetTexture", RING)
  call(o.ring, "SetVertexColor", Skin.C.gold[1], Skin.C.gold[2], Skin.C.gold[3], 1)
  call(o.ring, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  call(o.ring, "Hide")
  o.rim = f:CreateTexture(nil, "ARTWORK", nil, 1)
  call(o.rim, "SetTexture", DOT)
  call(o.rim, "SetVertexColor", 0.08, 0.06, 0.04, 0.95)
  call(o.rim, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  o.disc = f:CreateTexture(nil, "ARTWORK", nil, 2)
  call(o.disc, "SetTexture", DOT)
  call(o.disc, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  o.sign = f:CreateTexture(nil, "ARTWORK", nil, 3)
  call(o.sign, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  return o
end

-- size: the badge's size (its rim); the disc is 3 less, the sign two thirds. mode: "art" | "glyph" | nil (the
-- setting): the glyph mode always draws our sign. -> how the sign was drawn ("atlas:<name>" | "file:<path>" | "none")
function BadgeProto:Set(kind, rgb, size, mode)
  local s = tonumber(size) or self.size
  self.size, self.kind = s, Skin.BADGE_WORD[kind] and kind or "go"
  local c = isTable(rgb) and rgb or Skin.C.gold
  call(self.rim, "SetSize", s, s)
  call(self.disc, "SetSize", s - 3, s - 3)
  call(self.disc, "SetVertexColor", c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1, 1)
  call(self.ring, "SetSize", s + 9, s + 9)
  local sg = max(6, floor(s * 0.66 + 0.5))
  call(self.sign, "SetSize", sg, sg)
  local r = Skin.resolve("spot:" .. self.kind)
  mode = mode or Skin.marksMode()
  local own = Skin.SIGN_OWN[self.kind] == true
  if (mode ~= "glyph" or not own) and r.how == "atlas" and setAtlas(self.sign, r.atlas) then
    call(self.sign, "SetVertexColor", 1, 1, 1, 1)
    self.how = "atlas:" .. r.atlas
  elseif not own then
    self.how = "none"                                  -- no sign of ours for this kind: the bare disc
  else
    local file = Skin.SIGN_FILE .. self.kind
    if setFile(self.sign, file) then
      call(self.sign, "SetVertexColor", Skin.SIGN_INK[1], Skin.SIGN_INK[2], Skin.SIGN_INK[3], 1)
      self.how = "file:" .. file
    else
      self.how = "none"
    end
  end
  self:Show()
  if self.how == "none" then call(self.sign, "Hide") end
  return self.how
end
function BadgeProto:Ring(on)
  self.ringOn = on == true
  if self.ringOn then call(self.ring, "Show") else call(self.ring, "Hide") end
  return self.ringOn
end
function BadgeProto:Hide()
  for _, t in ipairs({ self.ring, self.rim, self.disc, self.sign }) do call(t, "Hide") end
end
function BadgeProto:Show()
  call(self.rim, "Show"); call(self.disc, "Show")
  if self.how ~= "none" then call(self.sign, "Show") end
  if self.ringOn then call(self.ring, "Show") else call(self.ring, "Hide") end
end

-- The character's body (MARKS2): the game's headstone atlas when the client has it, else ours (light on a dark disc).
-- No mouse.
local CorpseProto = {}
CorpseProto.__index = CorpseProto
function Skin.corpse(parent)
  local f = CreateFrame("Frame", nil, parent)
  call(f, "EnableMouse", false)
  local o = setmetatable({ frame = f, size = 22 }, CorpseProto)
  o.rim = f:CreateTexture(nil, "ARTWORK", nil, 1)
  call(o.rim, "SetTexture", DOT)
  call(o.rim, "SetVertexColor", 0.08, 0.06, 0.04, 0.9)
  call(o.rim, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  o.tex = f:CreateTexture(nil, "ARTWORK", nil, 2)
  call(o.tex, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  return o
end
function CorpseProto:Set(size)
  local s = tonumber(size) or self.size
  self.size = s
  call(self.frame, "SetSize", s, s)
  local r = Skin.resolve("corpse:you")
  local poi = Skin.CORPSE_POI
  call(self.tex, "SetTexCoord", 0, 1, 0, 1)
  if Skin.CORPSE_GAME and isFn(self.tex.SetTexCoord) and setFile(self.tex, poi.file) then
    call(self.rim, "Hide")
    call(self.tex, "SetTexCoord", poi[1], poi[2], poi[3], poi[4])
    call(self.tex, "SetSize", s, s)
    call(self.tex, "SetVertexColor", 1, 1, 1, 1)
    self.how = "game:" .. poi.file
  elseif r.how == "atlas" and setAtlas(self.tex, r.atlas) then
    call(self.rim, "Hide")
    call(self.tex, "SetSize", s, s)
    call(self.tex, "SetVertexColor", 1, 1, 1, 1)
    self.how = "atlas:" .. r.atlas
  else
    call(self.rim, "SetSize", s + 2, s + 2)
    call(self.rim, "Show")
    setFile(self.tex, Skin.TOMB_FILE)
    call(self.tex, "SetSize", s - 6, s - 6)
    call(self.tex, "SetVertexColor", 0.88, 0.86, 0.80, 1)
    self.how = "file:" .. Skin.TOMB_FILE
  end
  call(self.tex, "Show")
  return self.how
end

---------------------------------------------------------------------------------------------------------------
-- Kind symbols (and class / profession icons)
---------------------------------------------------------------------------------------------------------------

local KindProto = {}
KindProto.__index = KindProto

function Skin.kind(parent)
  local f = CreateFrame("Frame", nil, parent)
  local o = setmetatable({ frame = f, size = 16 }, KindProto)
  o.tex = f:CreateTexture(nil, "ARTWORK")
  call(o.tex, "SetAllPoints", f)
  o.bg = Skin.rect(f, Skin.C.badge, "BORDER")
  call(o.bg, "SetAllPoints", f)
  o.edge = Skin.edge(f, Skin.C.btnEdge, "BORDER", 1)
  o.letter = f:CreateFontString(nil, "OVERLAY")
  Skin.font(o.letter, "badge")
  call(o.letter, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  call(o.letter, "SetJustifyH", "CENTER")
  call(o.letter, "SetWordWrap", false)
  call(o.letter, "SetTextColor", Skin.C.badgeText[1], Skin.C.badgeText[2], Skin.C.badgeText[3], 1)
  return o
end

-- The resolve key of a kind row of View.kinds: class rows by class index, profession rows by skill.
function Skin.kindKey(k)
  if type(k) == "string" then return k:find(":") and k or ("kind:" .. k) end
  if not isTable(k) then return "kind:?" end
  if k.key == "class" and k.class then return "class:" .. tostring(k.class) end
  if k.key == "profession" and k.skill then return "skill:" .. tostring(k.skill) end
  return "kind:" .. tostring(k.key)
end

function KindProto:Set(k, size)
  local s = tonumber(size) or self.size
  self.size = s
  call(self.frame, "SetSize", s, s)
  local r = Skin.resolve(Skin.kindKey(k))
  self.resolved = r
  call(self.tex, "Hide"); call(self.bg, "Hide"); call(self.letter, "Hide")
  for _, t in pairs(self.edge) do call(t, "Hide") end
  call(self.tex, "SetDesaturated", false)
  call(self.tex, "SetVertexColor", 1, 1, 1, 1)
  if r.how == "atlas" and setAtlas(self.tex, r.atlas) then
    call(self.tex, "SetTexCoord", 0, 1, 0, 1)
    call(self.tex, "Show")
    self.how = "atlas:" .. r.atlas
    return self.how
  end
  if r.how == "file" and setFile(self.tex, r.file) then
    if r.noTrim then call(self.tex, "SetTexCoord", 0, 1, 0, 1)
    else call(self.tex, "SetTexCoord", 0.08, 0.92, 0.08, 0.92) end  -- an icon's own border trimmed, as the game's lists do
    call(self.tex, "Show")
    self.how = "file:" .. tostring(r.file)
    return self.how
  end
  if r.how == "dot" then
    call(self.tex, "SetTexture", DOT)
    call(self.tex, "SetTexCoord", 0, 1, 0, 1)
    call(self.tex, "SetVertexColor", Skin.C.gold[1], Skin.C.gold[2], Skin.C.gold[3], 1)
    call(self.tex, "Show")
    self.how = "dot"
    return self.how
  end
  call(self.bg, "Show")
  for _, t in pairs(self.edge) do call(t, "Show") end
  Skin.font(self.letter, "badge", max(8, floor(s * 0.62)))
  call(self.letter, "SetText", r.letter or "?")
  call(self.letter, "Show")
  self.how = "badge"
  return self.how
end

-- The character's own marker on the map: obj:Set(size) picks the art once (Skin.resolve("player:you")),
-- obj:Face(radians | nil) turns it when the art turns and the texture has SetRotation (0 = north, counter-clockwise,
-- as GetPlayerFacing gives it); nil = upright. Our dot has a dark rim and never turns. No mouse.
local PlayerProto = {}
PlayerProto.__index = PlayerProto
function Skin.player(parent)
  local f = CreateFrame("Frame", nil, parent)
  call(f, "EnableMouse", false)
  local o = setmetatable({ frame = f, size = 24 }, PlayerProto)
  o.rim = f:CreateTexture(nil, "ARTWORK", nil, 1)
  call(o.rim, "SetTexture", DOT)
  call(o.rim, "SetVertexColor", 0.08, 0.06, 0.04, 1)
  call(o.rim, "SetAllPoints", f)
  o.tex = f:CreateTexture(nil, "ARTWORK", nil, 2)
  return o
end
function PlayerProto:Set(size)
  local s = tonumber(size) or self.size
  self.size = s
  call(self.frame, "SetSize", s, s)
  local r = Skin.resolve("player:you")
  self.resolved = r
  call(self.tex, "ClearAllPoints")
  call(self.tex, "SetVertexColor", 1, 1, 1, 1)
  call(self.rim, "Hide")
  if r.how == "atlas" and setAtlas(self.tex, r.atlas) then
    call(self.tex, "SetAllPoints", self.frame)
    self.how, self.turns = "atlas:" .. r.atlas, true
  elseif r.how == "file" and setFile(self.tex, r.file) then
    call(self.tex, "SetAllPoints", self.frame)
    call(self.tex, "SetTexCoord", 0, 1, 0, 1)
    self.how, self.turns = "file:" .. tostring(r.file), true
  else
    call(self.tex, "SetTexture", DOT)
    call(self.tex, "SetVertexColor", Skin.C.gold[1], Skin.C.gold[2], Skin.C.gold[3], 1)
    local inner = max(4, s - 8)
    call(self.tex, "SetSize", inner, inner)
    call(self.tex, "SetPoint", "CENTER", self.frame, "CENTER", 0, 0)
    call(self.rim, "SetSize", inner + 4, inner + 4)
    call(self.rim, "ClearAllPoints")
    call(self.rim, "SetPoint", "CENTER", self.frame, "CENTER", 0, 0)
    call(self.rim, "Show")
    self.how, self.turns = "dot", false
  end
  call(self.tex, "Show")
  return self.how
end
function PlayerProto:Face(facing)
  local rot = (self.turns and type(facing) == "number") and facing or 0
  if isFn(self.tex.SetRotation) then
    pcall(self.tex.SetRotation, self.tex, rot)
    self.facing = (self.turns and type(facing) == "number") and facing or nil
    Skin.parts.rotation = "SetRotation"
  else
    self.facing = nil
    Skin.parts.rotation = "none (no SetRotation: drawn upright)"
  end
  return self.facing
end

---------------------------------------------------------------------------------------------------------------
-- The game's parts the window uses, probed: templates, items, quality colours, the tick / cross atlases, tooltips.
-- What each probe found is kept in Skin.parts (this session only).
---------------------------------------------------------------------------------------------------------------

Skin.parts = { templates = {}, item = {}, marks = {} }

local function gfn(ns, name)
  local t = ns and rawget(_G, ns) or _G
  if ns and not isTable(t) then return nil end
  local f = ns and t[name] or rawget(_G, name)
  return isFn(f) and f or nil
end

-- Does this client have the frame template? Tried once on a frame that is hidden at once.
function Skin.template(name, kind)
  local known = Skin.parts.templates[name]
  if known ~= nil then return known == "found" end
  local ok = false
  if isFn(CreateFrame) then
    local okC, f = pcall(CreateFrame, kind or "Frame", nil, UIParent, name)
    ok = okC and isTable(f)
    if ok then call(f, "Hide") end
  end
  Skin.parts.templates[name] = ok and "found" or "missing"
  return ok
end

-- Item quality colours of ours, used only when the game gives none: 0 poor .. 5 legendary.
Skin.QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }
local function rgbOf(c)
  if not isTable(c) then return nil end
  local r, g, b = c[1] or c.r, c[2] or c.g, c[3] or c.b
  if type(r) == "number" and type(g) == "number" and type(b) == "number" then return { r, g, b } end
  return nil
end
function Skin.qualityColour(q)
  if type(q) ~= "number" then return 1, 1, 1 end
  for _, c in ipairs({ { "C_Item", "GetItemQualityColor" }, { nil, "GetItemQualityColor" } }) do
    local f = gfn(c[1], c[2])
    if f then
      local ok, r, g, b = pcall(f, q)
      if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
        Skin.parts.item.colour = (c[1] and (c[1] .. ".") or "") .. c[2]
        return r, g, b
      end
    end
  end
  local t = rawget(_G, "ITEM_QUALITY_COLORS")
  local c = isTable(t) and rgbOf(t[q]) or nil
  if c then
    Skin.parts.item.colour = "ITEM_QUALITY_COLORS"
    return c[1], c[2], c[3]
  end
  Skin.parts.item.colour = "ours"
  c = Skin.QUALITY[q] or Skin.QUALITY[1]
  return c[1], c[2], c[3]
end

local itemSeen, itemAsked, itemFns = {}, {}, {}
local itemEvents = nil
-- fn(id) is called when an item that was asked for has arrived (the window paints again).
function Skin.onItem(fn) if isFn(fn) then itemFns[#itemFns + 1] = fn end end
local function itemArrived(id)
  itemAsked[id] = nil
  for _, fn in ipairs(itemFns) do pcall(fn, id) end
end

-- What the game says about an item: { name, quality, icon } (any may be nil), loaded = the name is there.
-- An item the client has not loaded is asked for once; Skin.onItem's functions run when it arrives.
function Skin.item(id)
  if type(id) ~= "number" then return { loaded = false } end
  local hit = itemSeen[id]
  if hit then return hit end
  local out = { loaded = false }
  for _, c in ipairs({ { "C_Item", "GetItemInfo" }, { nil, "GetItemInfo" } }) do
    local f = gfn(c[1], c[2])
    if f then
      local ok, name, _, quality, _, _, _, _, _, _, icon = pcall(f, id)
      Skin.parts.item.info = (c[1] and (c[1] .. ".") or "") .. c[2]
      if ok and type(name) == "string" and name ~= "" then
        out.name, out.quality, out.icon, out.loaded = name, tonumber(quality), icon, true
      end
      break
    end
  end
  if out.icon == nil then
    for _, c in ipairs({ { "C_Item", "GetItemIconByID" }, { nil, "GetItemIcon" } }) do
      local f = gfn(c[1], c[2])
      if f then
        local ok, icon = pcall(f, id)
        if ok and icon ~= nil then
          out.icon = icon
          Skin.parts.item.icon = (c[1] and (c[1] .. ".") or "") .. c[2]
        end
        break
      end
    end
  end
  if out.loaded then
    itemSeen[id] = out
    return out
  end
  if not itemAsked[id] then
    itemAsked[id] = true
    local I = rawget(_G, "Item")
    local asked = false
    if isTable(I) and isFn(I.CreateFromItemID) then
      local ok, it = pcall(I.CreateFromItemID, I, id)
      if ok and isTable(it) and isFn(it.ContinueOnItemLoad) then
        asked = pcall(it.ContinueOnItemLoad, it, function() itemArrived(id) end)
        if asked then Skin.parts.item.load = "Item:CreateFromItemID" end
      end
    end
    if not asked then
      local f = gfn("C_Item", "RequestLoadItemDataByID")
      if f then
        asked = pcall(f, id)
        if asked then
          Skin.parts.item.load = "C_Item.RequestLoadItemDataByID"
          -- the answer comes as an event; whether this client has it is only known by trying to register it
          if itemEvents == nil and isFn(CreateFrame) then
            itemEvents = false
            local okF, ef = pcall(CreateFrame, "Frame")
            if okF and isTable(ef) and isFn(ef.RegisterEvent) then
              local okE = pcall(ef.RegisterEvent, ef, "GET_ITEM_INFO_RECEIVED")
              Skin.parts.item.event = okE and "GET_ITEM_INFO_RECEIVED" or "none (the event was refused)"
              if okE then
                itemEvents = ef
                ef:SetScript("OnEvent", function(_, _, itemID)
                  if type(itemID) == "number" and itemAsked[itemID] then itemArrived(itemID) end
                end)
              end
            end
          end
        end
      end
    end
    if not asked and Skin.parts.item.load == nil then Skin.parts.item.load = "none" end
  end
  return out
end

-- The game's tick and cross for a checklist: several likely atlas names are tried; the first this client has is
-- used, else nil and the caller writes a sign of its own. common-icon-checkmark and common-icon-redx were found on
-- Forever (PLAN.md 7); the other names are from other clients.
Skin.CHECK_ATLAS = {
  check = { "common-icon-checkmark", "Tracker-Check", "ui-questtracker-tracker-check", "checkmark-minimal",
    "UI-LFG-ReadyMark", "auctionhouse-icon-checkmark" },
  cross = { "common-icon-redx", "UI-LFG-DeclineMark", "communities-icon-redx", "Radial_Wheel_Icon_Close" },
}
local markFound = {}
function Skin.markAtlas(kind)
  if markFound[kind] ~= nil then return markFound[kind] or nil end
  markFound[kind] = false
  for _, name in ipairs(Skin.CHECK_ATLAS[kind] or {}) do
    if Skin.atlasOk(name) then markFound[kind] = name break end
  end
  Skin.parts.marks[kind] = markFound[kind] or "none (a sign of ours)"
  return markFound[kind] or nil
end

-- Our own lines on the game's tooltip: SetOwner, AddLine (and ClearLines / Show) only, each probed; nothing about a
-- quest is ever asked of the tooltip. Without them, a small frame of ours shows the same lines.
-- rows: { "text" | { text = "...", colour = { r, g, b } } }; the first line is gold. -> "game" | "ours" | nil
local tipFrame = nil
local function tipRows(rows)
  local out = {}
  for i, r in ipairs(rows) do
    local text, c = r, nil
    if isTable(r) then text, c = r.text, r.colour end
    if type(text) == "string" and text ~= "" then
      out[#out + 1] = { text = text, c = c or (i == 1 and { 1, 0.82, 0 } or { 1, 1, 1 }) }
    end
  end
  return out
end
function Skin.tipShow(owner, rows)
  local lines = tipRows(rows or {})
  if #lines == 0 then return nil end
  local T = rawget(_G, "GameTooltip")
  if isTable(T) and isFn(T.SetOwner) and isFn(T.AddLine) and isFn(T.Show) then
    local ok = pcall(T.SetOwner, T, owner, "ANCHOR_RIGHT")
    if ok then
      call(T, "ClearLines")
      for _, l in ipairs(lines) do pcall(T.AddLine, T, l.text, l.c[1], l.c[2], l.c[3], true) end
      call(T, "Show")
      Skin.parts.tooltip = "GameTooltip"
      Skin.tipLast = lines
      return "game"
    end
  end
  -- ours: a dark box beside the owner, one line under another (each wraps at 320)
  if tipFrame == nil and isFn(CreateFrame) then
    local okF, fr = pcall(CreateFrame, "Frame", nil, UIParent)
    if okF and isTable(fr) then
      call(fr, "SetFrameStrata", "TOOLTIP")
      call(Skin.rect(fr, { 0.06, 0.05, 0.04 }, "BACKGROUND", nil, 0.95), "SetAllPoints", fr)
      tipFrame = { frame = fr, fs = {} }
    else
      tipFrame = false
    end
  end
  if not tipFrame then return nil end
  local prev
  for i, l in ipairs(lines) do
    local fs = tipFrame.fs[i]
    if not fs then fs = Skin.text(tipFrame.frame, "tip") tipFrame.fs[i] = fs end
    call(fs, "ClearAllPoints")
    call(fs, "SetWordWrap", true)
    call(fs, "SetWidth", 320)
    if prev then call(fs, "SetPoint", "TOPLEFT", prev, "BOTTOMLEFT", 0, -2)
    else call(fs, "SetPoint", "TOPLEFT", tipFrame.frame, "TOPLEFT", 8, -6) end
    call(fs, "SetText", l.text)
    call(fs, "SetTextColor", l.c[1], l.c[2], l.c[3], 1)
    call(fs, "Show")
    prev = fs
  end
  for i = #lines + 1, #tipFrame.fs do call(tipFrame.fs[i], "Hide") end
  call(tipFrame.frame, "ClearAllPoints")
  call(tipFrame.frame, "SetPoint", "TOPLEFT", owner, "TOPRIGHT", 6, 0)
  call(tipFrame.frame, "SetPoint", "BOTTOMRIGHT", prev, "BOTTOMRIGHT", 8, -6)
  call(tipFrame.frame, "Show")
  Skin.parts.tooltip = "ours (no GameTooltip with SetOwner and AddLine)"
  Skin.tipLast = lines
  return "ours"
end
function Skin.tipHide()
  local T = rawget(_G, "GameTooltip")
  if Skin.parts.tooltip == "GameTooltip" and isTable(T) then call(T, "Hide") end
  if tipFrame then call(tipFrame.frame, "Hide") end
end

---------------------------------------------------------------------------------------------------------------
-- The registry and the probes
---------------------------------------------------------------------------------------------------------------

function Skin.registry()
  local out = {}
  for _, m in ipairs({ "take", "turnin", "progress", "lock", "takeBlue", "turninBlue", "lockArt", "progressDots" }) do
    out[#out + 1] = "mark:" .. m
  end
  for _, k in ipairs({ "dungeon", "raid", "pvp", "group", "elite" }) do out[#out + 1] = "kind:" .. k end
  local R = NS.Rules
  local idx = {}
  for i in pairs(isTable(R) and isTable(R.CLASSES) and R.CLASSES or Skin.CLASS_FILE) do idx[#idx + 1] = i end
  table.sort(idx)
  for _, i in ipairs(idx) do out[#out + 1] = "class:" .. i end
  for _, id in ipairs(Skin.SKILL_ORDER) do out[#out + 1] = "skill:" .. id end
  for _, k in ipairs(Skin.CREATURE_KINDS) do out[#out + 1] = "creature:" .. k end
  out[#out + 1] = "creature:none"
  out[#out + 1] = "player:you"
  return out
end

local function clean(v) return (tostring(v == nil and "" or v):gsub("[;|\n\r]", " ")) end

-- Keys the icon sheet does not draw but the probes record (MARKS2: the badges' signs and the body's headstone)
function Skin.extraKeys()
  local out = {}
  for _, k in ipairs(Skin.BADGE_ORDER) do out[#out + 1] = "spot:" .. k end
  out[#out + 1] = "corpse:you"
  return out
end

function Skin.probes()
  for _, key in ipairs(Skin.registry()) do Skin.resolve(key) end
  for _, key in ipairs(Skin.extraKeys()) do Skin.resolve(key) end
  local out = {}
  local function add(t, kind)
    local names = {}
    for k in pairs(t) do names[#names + 1] = k end
    table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
    for _, k in ipairs(names) do out[#out + 1] = kind .. ";" .. clean(k) .. ";" .. clean(t[k]) end
  end
  add(atlasLog, "atlas")
  add(fileLog, "file")
  add(fontLog, "fontfile")
  out[#out + 1] = "colours;difficulty;" .. clean(Skin.colourSource())
  out[#out + 1] = "tint;desaturate;" .. clean(desatHow or "not used yet")
  out[#out + 1] = "marks;mode;" .. Skin.marksMode()
  local keys = {}
  for k in pairs(resolved) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local r = resolved[k]
    out[#out + 1] = "icon;" .. clean(k) .. ";" .. clean(r.how .. (r.atlas and (" " .. r.atlas) or "")
      .. (r.file and (" " .. r.file) or "") .. (r.fallback and (" (fallback: " .. r.fallback .. ")") or ""))
  end
  local G = NS.Game
  if isTable(G) and isTable(G.probes) then add(G.probes, "env") end
  return out
end

function Skin.reset()
  atlasLog, fileLog, resolved, colourCache, fontLog = {}, {}, {}, {}, {}
  colourSrc, desatHow, clientFont, latin = nil, nil, nil, nil
end

---------------------------------------------------------------------------------------------------------------
-- Measuring a text and a small edit box (added for Filters.lua, wave C FILTERS, 2026-11-21)
---------------------------------------------------------------------------------------------------------------

-- The width of a font string's text as the client measures it (GetStringWidth). When the client answers no
-- positive number for a text that is not empty (the tests' stand-in answers nothing), an ESTIMATE is used: the
-- characters x the role's size x Skin.EST_CHAR (0.5), and the second value says so. -> width, "client" | "estimate"
Skin.EST_CHAR = 0.5
local function textOf(fs)
  local ok, t = call(fs, "GetText")
  return (ok and type(t) == "string") and t or ""
end
function Skin.textWidth(fs, role)
  local ok, wd = call(fs, "GetStringWidth")
  if ok and type(wd) == "number" and wd > 0 then return wd, "client" end
  local t = textOf(fs)
  if t == "" then return 0, "client" end
  local n = #(t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", ""))
  local f = faceOf(role or "body") or Skin.FACES.body
  return n * f[2] * Skin.EST_CHAR, "estimate"
end
-- The height of one line of a font string (GetStringHeight), else the role's size x 1.2 (an estimate).
function Skin.textHeight(fs, role)
  local ok, h = call(fs, "GetStringHeight")
  if ok and type(h) == "number" and h > 0 then return h, "client" end
  local f = faceOf(role or "body") or Skin.FACES.body
  return f[2] * 1.2, "estimate"
end

-- A small edit box of ours: the input colours, a 1 px edge, the role's face, no auto focus. Scripts are the
-- caller's (wrap them as NS.caught asks). -> the EditBox, or nil when the client cannot make one
function Skin.editBox(parent, role, width, height)
  if not isFn(CreateFrame) then return nil end
  local ok, eb = pcall(CreateFrame, "EditBox", nil, parent)
  if not ok or not isTable(eb) then return nil end
  call(eb, "SetAutoFocus", false)
  call(eb, "SetSize", width or 44, height or 18)
  call(eb, "SetTextInsets", 4, 4, 0, 0)
  Skin.font(eb, role or "input")
  call(eb, "SetTextColor", Skin.C.text[1], Skin.C.text[2], Skin.C.text[3], 1)
  call(eb, "EnableMouse", true)
  call(Skin.rect(eb, Skin.C.input, "BACKGROUND"), "SetAllPoints", eb)
  Skin.edge(eb, Skin.C.inputEdge)
  return eb
end
