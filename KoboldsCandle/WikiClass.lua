-- Kobold's Candle: the Compendium's class and race pages and the "Classes and races" landing (ticket M1-049,
-- notes/wiki-class.md). LOGIC ONLY: no game call, no frame. It words what WikiClassData.lua reads (Kobold DB's parts)
-- and what the game says of a spell (Wiki.spellName / Wiki.spellFacts: WikiPage's painters ask the client) into the
-- page model Wiki.lua defines; WikiPage.lua draws it. The layout is the HTML prototype's
-- (docs/work/kobolds-compendium/prototype/sections/classes.js, tools/shots/classes_0.png .. classes_2.png), frozen by
-- the owner: the same blocks in the same order with the same words.
--
-- Registered page kinds:
--   "classes"            the section's own page (the landing): Classes | Races (variant or the picker "view")
--   "class"  (class id)  a class: tabs in the header (Overview, Spells, Talents, Trainers, Quests, Items), kept on the
--                        page's history entry (Wiki.setTab; back / forward / refresh keep it)
--   "race"   (race id)   a race: racial traits, classes, other races of its side; the info box
-- A class or race that is not in the game's tables of Forever (a race with no class, a removed class) opens "Not in the
-- database" and "no data yet", as the prototype refuses them (cl_bad.png, cl_badrace.png).
--
--   WikiClass.landing(view, picks) / WikiClass.classModel(id, tab, picks) / WikiClass.raceModel(id) -> page models

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WCl = NS.WikiClass or {}
NS.WikiClass = WCl

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min
local format, concat, sort = string.format, table.concat, table.sort

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function CD() return NS.WikiClassData end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}
local function nd() return W().noData() end
local function num(n) return W().num(n) end

WCl.MISSING = "Kobold DB's Compendium part (KoboldDB_Compendium) is not installed: the classes and races come from it."
WCl.NOT_IN = "Not in the database"
WCl.SIDE = { H = "Horde", A = "Alliance" }
WCl.MARKS = { ["~"] = "the original game's (CMaNGOS), not seen in WoW Forever", F = "seen in WoW Forever (EG Link's players)",
  G = "read in WoW Forever from the trainer's own window" }
WCl.FEE_NOTE = "F after a fee: a WoW Forever source, no count; G: read in WoW Forever from the trainer's window;"
  .. " ~ the original game's number."
-- the race's picture: the game's character icons (the prototype's PORT, by the client's file name); a race with none
-- has its side's banner
WCl.PORTRAIT = { Human = "Human", Orc = "Orc", Dwarf = "Dwarf", NightElf = "NightElf", Scourge = "Undead",
  Tauren = "Tauren", Gnome = "Gnome", Troll = "Troll" }
WCl.BANNER = { H = "Interface\\Icons\\INV_BannerPVP_01", A = "Interface\\Icons\\INV_BannerPVP_02" }
function WCl.raceIcon(r, female)
  if not isTable(r) then return nil end
  local p = WCl.PORTRAIT[r.file]
  if p then return "Interface\\Icons\\Achievement_Character_" .. p .. (female and "_Female" or "_Male") end
  return WCl.BANNER[r.side] or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function classIcon(id) return { key = "class:" .. tostring(id) } end
-- in a list: the class icon's file (a list draws files, not atlases: Skin.CLASS_FILE, the game's class icon files)
local function classFile(id)
  local Sk = NS.Skin
  local f = isTable(Sk) and isTable(Sk.CLASS_FILE) and Sk.CLASS_FILE[tonumber(id)] or nil
  return f or classIcon(id)
end

---------------------------------------------------------------------------------------------------------------
-- Spell words (the game's numbers through Wiki.spellFacts; nil where the client did not answer)
---------------------------------------------------------------------------------------------------------------

local function facts(id) return (id and W().spellFacts(id)) or EMPTY end
function WCl.spellName(id) return W().spellName(id) end
local function spellLabel(id) return WCl.spellName(id) or ("spell " .. tostring(id)) end

function WCl.secs(ms)
  ms = tonumber(ms)
  if ms == nil then return nil end
  if ms == 0 then return "" end
  local s = ms / 1000
  local function short(v) return (format("%.1f", v):gsub("%.0$", "")) end
  if s >= 3600 then return short(s / 3600) .. " h" end
  if s >= 60 then return short(s / 60) .. " min" end
  return short(s) .. " s"
end
function WCl.cast(f)
  local ms = tonumber(f.castMs)
  if ms == nil then return nil end
  return ms > 0 and WCl.secs(ms) or "instant"
end
WCl.POWER_WORD = { [0] = "mana", [1] = "rage", [3] = "energy" }
function WCl.cost(f)
  if not isTable(f.costs) then return nil end
  local c = f.costs[1]
  if not c then return "none" end
  local word = WCl.POWER_WORD[c.type] or "power"
  if (c.pct or 0) > 0 then return c.pct .. "% of base " .. word end
  if (c.cost or 0) > 0 then return num(c.cost) .. " " .. word end
  return "none"
end
function WCl.range(f)
  local r = tonumber(f.maxRange)
  if r == nil then return nil end
  if r >= 50000 then return "any" end
  if r > 0 then return num(r) .. " yd" end
  return "none"
end
function WCl.text(id) return facts(id).text end
-- a spell's school in words (the prototype's SCHOOL, by the mask's bits), nil while no part ships the mask (CD.school)
WCl.SCHOOL = { { 1, "Physical" }, { 2, "Holy" }, { 4, "Fire" }, { 8, "Nature" }, { 16, "Frost" }, { 32, "Shadow" },
  { 64, "Arcane" } }
function WCl.school(spell)
  local m = CD().school(spell)
  if not m then return nil end
  local out = {}
  for _, b in ipairs(WCl.SCHOOL) do
    if floor(m / b[1]) % 2 == 1 then out[#out + 1] = b[2] end
  end
  return #out > 0 and concat(out, " and ") or nil
end
local function schoolCell(r) return WCl.school(r.spell) or nd() end
function WCl.kindOf(id)
  local sub = facts(id).subtext
  if not sub then return nil end
  return sub:lower():find("passive", 1, true) and "Passive" or "Active"
end

---------------------------------------------------------------------------------------------------------------
-- Counts the landing and the header share
---------------------------------------------------------------------------------------------------------------

-- the different spells a class's trainers teach (by the game's name; a spell the client does not name counts alone)
function WCl.spellCount(cid)
  local seen, n = {}, 0
  for _, l in ipairs(CD().lessons(cid)) do
    local k = WCl.spellName(l.spell) or ("#" .. tostring(l.spell))
    if not seen[k] then seen[k] = true n = n + 1 end
  end
  return n
end
function WCl.treeNames(cid)
  local out = {}
  for _, t in ipairs(CD().trees(cid)) do out[#out + 1] = t.name or ("tree " .. tostring(t.id)) end
  return #out > 0 and concat(out, ", ") or nil
end
local function racialNames(race)
  local seen, n = {}, 0
  for _, r in ipairs(CD().racials(race)) do
    local k = WCl.spellName(r.spell) or ("#" .. tostring(r.spell))
    if not seen[k] then seen[k] = true n = n + 1 end
  end
  return n
end
function WCl.startText(race)
  local out = {}
  for _, z in ipairs(CD().starts(race)) do
    if z.name then out[#out + 1] = z.name end
  end
  if #out == 0 then return nil end
  return "~ " .. concat(out, ", ")
end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once: a repaint makes no new table)
---------------------------------------------------------------------------------------------------------------

WCl.CLASS_COLUMNS = {
  { key = "name", title = "Class", kind = "link", min = 110, flex = 0.6, withIcon = function(r) return classFile(r.id) end },
  { key = "power", title = "Resource", min = 70, flex = 0.4, text = function(r) return CD().POWER[r.power] or nd() end,
    value = function(r) return CD().POWER[r.power] end },
  { key = "trees", title = "Talent trees", min = 150, flex = 1.2, text = function(r) return WCl.treeNames(r.id) or nd() end,
    value = function(r) return WCl.treeNames(r.id) end },
  { key = "talents", title = "Talents", kind = "number", width = 58, align = "RIGHT", value = function(r) return #CD().talents(r.id) end },
  { key = "spells", title = "Spells", kind = "number", width = 52, align = "RIGHT", value = function(r) return WCl.spellCount(r.id) end },
  { key = "lessons", title = "Lessons", kind = "number", width = 58, align = "RIGHT", value = function(r) return #CD().lessons(r.id) end },
  { key = "trainers", title = "Trainers", kind = "number", width = 60, align = "RIGHT", value = function(r) return #CD().trainers(r.id) end },
}

local function classNames(r)
  local out = {}
  for _, c in ipairs(CD().classesOfRace(r)) do out[#out + 1] = c.name end
  return #out > 0 and concat(out, ", ") or nil
end
WCl.RACE_COLUMNS = {
  { key = "name", title = "Race", kind = "link", min = 130, flex = 0.7, withIcon = function(r) return WCl.raceIcon(r) end },
  { key = "level", title = "Starts at level", kind = "number", width = 96, align = "RIGHT",
    value = function(r) return r.starting_level end },
  { key = "classes", title = "Classes it can be", min = 150, flex = 1.2, text = function(r) return classNames(r) or nd() end,
    value = function(r) return classNames(r) end },
  { key = "traits", title = "Racial traits", kind = "number", width = 80, align = "RIGHT", value = function(r) return racialNames(r.id) end },
  { key = "start", title = "Starts in", min = 110, flex = 0.7, text = function(r) return WCl.startText(r.id) or nd() end,
    value = function(r) return WCl.startText(r.id) end },
}

-- a column whose cell can say "no data yet" is at least this wide (the other pages' Level columns, WikiCreature's and
-- WikiDungeon's 70: the words fit there, review M1-049)
WCl.ND_W = 70
local ND_W = WCl.ND_W

local function levelsText(r) return r.lo and W().levels(r.lo, r.hi) or nd() end
local function textCell(r) return WCl.text(r.spell) or nd() end
WCl.OVER_COLUMNS = {
  { key = "name", title = "Spell", min = 140, flex = 0.6, text = function(r) return r.name end,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "school", title = "School", width = ND_W, text = schoolCell, value = function(r) return WCl.school(r.spell) end },
  { key = "levels", title = "Levels", kind = "number", width = ND_W, align = "RIGHT", value = function(r) return r.lo end,
    text = levelsText },
  { key = "ranks", title = "Ranks", kind = "number", width = 46, align = "RIGHT" },
  { key = "text", title = "What it does (lowest rank)", min = 160, flex = 1.4, text = textCell, sortable = false },
}

local function feeText(r) return tonumber(r.fee) and W().money(r.fee) or nd() end
WCl.SPELL_COLUMNS = {
  { key = "level", title = "Level", kind = "number", width = ND_W, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "name", title = "Spell", min = 130, flex = 1, text = function(r) return spellLabel(r.spell) end,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "school", title = "School", width = ND_W, text = schoolCell, value = function(r) return WCl.school(r.spell) end },
  { key = "cast", title = "Cast", width = ND_W, text = function(r) return WCl.cast(facts(r.spell)) or nd() end, sortable = false },
  { key = "cost", title = "Cost", width = 84, text = function(r) return WCl.cost(facts(r.spell)) or nd() end, sortable = false },
  { key = "range", title = "Range", width = ND_W, text = function(r) return WCl.range(facts(r.spell)) or nd() end, sortable = false },
  { key = "cd", title = "Cooldown", width = ND_W, align = "RIGHT", sortable = false,
    text = function(r) local v = WCl.secs(facts(r.spell).cooldownMs) if v == nil then return nd() end return v end },
  { key = "fee", title = "Fee to train", kind = "money", width = 78, align = "RIGHT", value = function(r) return r.fee end,
    text = feeText },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false, marks = WCl.MARKS },
}

WCl.TALENT_COLUMNS = {
  { key = "name", title = "Talent", min = 140, flex = 0.7, text = function(r) return r.name or spellLabel(r.spell) end,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "row", title = "Row", kind = "number", width = 40, align = "RIGHT", value = function(r) return r.y + 1 end },
  { key = "ranks", title = "Ranks", kind = "number", width = 46, align = "RIGHT", value = function(r) return r.max_rank end },
  { key = "cd", title = "Cooldown", width = ND_W, align = "RIGHT", sortable = false,
    text = function(r) local v = WCl.secs(facts(r.spell).cooldownMs) if v == nil then return nd() end return v end },
  { key = "text", title = "What it does (first rank)", min = 160, flex = 1.4, text = textCell, sortable = false },
}
-- the same without the text column: no talent's text came from the client (the prototype: "What a talent does: no
-- data yet.")
WCl.TALENT_COLUMNS_NOTEXT = { WCl.TALENT_COLUMNS[1], WCl.TALENT_COLUMNS[2], WCl.TALENT_COLUMNS[3], WCl.TALENT_COLUMNS[4] }
WCl.OVER_COLUMNS_NOTEXT = { WCl.OVER_COLUMNS[1], WCl.OVER_COLUMNS[2], WCl.OVER_COLUMNS[3], WCl.OVER_COLUMNS[4] }

local function trainerName(r)
  return r.name and (r.title and (r.name .. "  " .. W().faint("<" .. r.title .. ">")) or r.name) or (nd() .. "  npc " .. r.id)
end
WCl.TRAINER_COLUMNS = {
  { key = "name", title = "Trainer", kind = "link", min = 180, flex = 1, text = trainerName,
    value = function(r) return r.name or "" end },
  { key = "level", title = "Level", kind = "number", width = ND_W, align = "RIGHT", value = function(r) return r.minLevel end,
    text = function(r) return W().levels(r.minLevel, r.maxLevel) or nd() end },
  { key = "zone", title = "Zone", min = 110, flex = 0.6, text = function(r) return r.zone or nd() end,
    value = function(r) return r.zone end },
  { key = "lessons", title = "", kind = "link", width = 54, sortable = false,
    text = function(r) return r.open and "hide" or "lessons" end },
}
WCl.TEACH_COLUMNS = {
  { key = "level", title = "Level", kind = "number", width = ND_W, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "name", title = "Spell", min = 160, flex = 1, text = function(r) return spellLabel(r.spell) end,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "fee", title = "Fee", kind = "money", width = 78, align = "RIGHT", value = function(r) return r.fee end, text = feeText },
  { key = "mark", title = "", kind = "source", width = 18, sortable = false, marks = WCl.MARKS },
}

WCl.QUEST_COLUMNS = {
  { key = "level", title = "Level", kind = "number", width = ND_W, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "name", title = "Quest", kind = "link", min = 180, flex = 1 },
  { key = "zone", title = "Zone or quest log", min = 120, flex = 0.7, value = function(r) return r.zone end,
    text = function(r) return r.zone and (r.category and W().faint(r.zone) or r.zone) or nd() end },
  { key = "side", title = "Side", width = 64, value = function(r) return r.side end,
    text = function(r) return WCl.SIDE[r.side] or W().faint("both") end },
}

local function itemKind(r)
  local WI = NS.WikiItem
  local s = isTable(WI) and isTable(WI.SUBCLASS) and WI.SUBCLASS[tonumber(r.class) or -1] or nil
  return s and s[tonumber(r.subclass) or -1] or nil
end
WCl.ITEM_COLUMNS = {
  { key = "name", title = "Item", kind = "link", min = 180, flex = 1, quality = true },
  { key = "kind", title = "Kind", min = 90, flex = 0.5, text = function(r) return itemKind(r) or nd() end,
    value = function(r) return itemKind(r) end },
  { key = "itemLevel", title = "Item level", kind = "number", width = 66, align = "RIGHT",
    text = function(r) return (tonumber(r.itemLevel) or 0) > 0 and tostring(r.itemLevel) or nd() end },
  { key = "reqLevel", title = "Requires level", kind = "number", width = 92, align = "RIGHT",
    text = function(r) return (tonumber(r.reqLevel) or 0) > 0 and tostring(r.reqLevel) or W().faint("any") end },
}

WCl.TRAIT_COLUMNS = {
  { key = "name", title = "Trait", min = 140, flex = 0.6, text = function(r) return r.name end,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "kind", title = "Kind", width = 60, text = function(r) return WCl.kindOf(r.spell) or nd() end,
    value = function(r) return WCl.kindOf(r.spell) end },
  { key = "text", title = "What it does", min = 180, flex = 1.6, text = textCell, sortable = false },
}
WCl.RACE_CLASS_COLUMNS = {
  { key = "name", title = "Class", kind = "link", min = 160, flex = 1, withIcon = function(r) return classFile(r.id) end },
}
WCl.OTHER_RACE_COLUMNS = {
  { key = "name", title = "Race", kind = "link", min = 160, flex = 1, withIcon = function(r) return WCl.raceIcon(r) end },
  { key = "level", title = "Starts at level", kind = "number", width = 96, align = "RIGHT",
    value = function(r) return r.starting_level end },
}

-- A talent the game client does not know (no name for its spell: its tooltip would be empty, review M1-049): no game
-- tooltip; our own small one says the talent's name and ranks from the Compendium part (hover only, hidden on leave)
function WCl.talentKnown(t) return t.spell ~= nil and WCl.spellName(t.spell) ~= nil end
function WCl.talentTip(t)
  local n = tonumber(t.max_rank)
  return (t.name or ("talent " .. tostring(t.id))) .. (n and (", " .. n .. (n == 1 and " rank" or " ranks")) or "")
end
local function talentSpellOf(r) if WCl.talentKnown(r) then return r.spell end return nil end
local function talentTipLines(r) if WCl.talentKnown(r) then return nil end return { WCl.talentTip(r) } end

local function classLink(r) return { kind = "class", id = r.id } end
local function raceLink(r) return { kind = "race", id = r.id } end
local function spellOf(r) return r.spell end

---------------------------------------------------------------------------------------------------------------
-- The landing: Classes | Races
---------------------------------------------------------------------------------------------------------------

WCl.POW_KEY = { mana = 0, rage = 1, energy = 3 }

local function pickerOnly(p) return { kind = "facts", facts = {}, picker = p } end

function WCl.landing(view, picks)
  picks = picks or EMPTY
  view = picks.view or view
  if view ~= "races" then view = "classes" end
  local classes, races = CD().classes(), CD().races()
  local m = { title = "Classes and races", sub = num(#classes) .. " classes, " .. num(#races) .. " playable races",
    sections = { pickerOnly({ name = "view", options = { { "classes", "Classes" }, { "races", "Races" } }, selected = view }) } }
  if not CD().has() then
    m.lead = WCl.MISSING
    m.sections[#m.sections + 1] = { kind = "empty" }
    return m
  end
  local S = m.sections
  if view == "classes" then
    local pw = picks.pow or "all"
    S[#S + 1] = pickerOnly({ name = "pow", label = "Resource", options = { { "all", "All" }, { "mana", "Mana" },
      { "rage", "Rage" }, { "energy", "Energy" } }, selected = pw })
    local rows = {}
    for _, c in ipairs(classes) do
      if pw == "all" or c.power == WCl.POW_KEY[pw] then rows[#rows + 1] = c end
    end
    S[#S + 1] = { kind = "list", rows = rows, columns = WCl.CLASS_COLUMNS, limit = 20, link = classLink,
      empty = "No class fits that.",
      note = (#rows < #classes and ("Showing " .. #rows .. " of " .. #classes .. " classes. ") or "")
        .. "Spells: the different spells class trainers teach; lessons: every rank of them. Talent trees: the game"
        .. " client's talent tabs." }
    return m
  end
  -- races: grouped Horde, Alliance, neither side; the side and starting level pickers (only the sides there are; the
  -- level only when the races start at more than one)
  local sd, lv = picks.side or "all", picks.lvl or "all"
  local sideOpts, levels, seenL = { { "all", "All" } }, {}, {}
  for _, s in ipairs({ { "H", "Horde" }, { "A", "Alliance" }, { "N", "Neither" } }) do
    for _, r in ipairs(races) do
      if (r.side or "N") == s[1] then sideOpts[#sideOpts + 1] = s break end
    end
  end
  for _, r in ipairs(races) do
    local l = r.starting_level
    if l and not seenL[l] then seenL[l] = true levels[#levels + 1] = l end
  end
  sort(levels)
  S[#S + 1] = pickerOnly({ name = "side", label = "Side", options = sideOpts, selected = sd })
  if #levels > 1 then
    local o = { { "all", "All" } }
    for _, l in ipairs(levels) do o[#o + 1] = { tostring(l), tostring(l) } end
    S[#S + 1] = pickerOnly({ name = "lvl", label = "Starts at level", options = o, selected = lv })
  else
    lv = "all"
  end
  local groups, n = {}, 0
  for _, g in ipairs({ { "Horde", "H" }, { "Alliance", "A" }, { "Neither side", "N" } }) do
    local rows = {}
    for _, r in ipairs(races) do
      local side = r.side or "N"
      if side == g[2] and (sd == "all" or sd == side) and (lv == "all" or tostring(r.starting_level) == lv) then
        rows[#rows + 1] = r
      end
    end
    n = n + #rows
    groups[#groups + 1] = { title = g[1], rows = rows }
  end
  S[#S + 1] = { kind = "list", groups = groups, rows = {}, columns = WCl.RACE_COLUMNS, link = raceLink,
    empty = "No race fits that.",
    note = (n < #races and ("Showing " .. n .. " of " .. #races .. " races. ") or "") .. "The " .. #races
      .. " playable races: the ones the game client's race and class table holds. Classes are from that table; racial"
      .. " traits from the client's racial skill lines. Starting zones: ~ the original game's (CMaNGOS), not seen in"
      .. " WoW Forever; a race new in Forever has none." }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- A class
---------------------------------------------------------------------------------------------------------------

local function notIn(what)
  return { title = WCl.NOT_IN, sections = { { kind = "empty" } }, notIn = what }
end

-- one row per spell name (its lowest rank), the levels it is taught at, its ranks; sorted by the lowest level
function WCl.overRows(cid)
  local by, order = {}, {}
  for _, l in ipairs(CD().lessons(cid)) do
    local name = WCl.spellName(l.spell)
    local key = name or ("#" .. tostring(l.spell))
    local b = by[key]
    if not b then
      b = { name = name or ("spell " .. tostring(l.spell)), spell = l.spell, first = l, ranks = 0 }
      by[key] = b
      order[#order + 1] = key
    end
    b.ranks = b.ranks + 1
    if l.level then
      b.lo = b.lo and min(b.lo, l.level) or l.level
      b.hi = b.hi and max(b.hi, l.level) or l.level
      if b.first.level == nil or l.level < b.first.level then b.first = l b.spell = l.spell end
    end
  end
  local rows = {}
  for i, k in ipairs(order) do rows[i] = by[k] end
  sort(rows, function(a, b)
    local x, y = a.lo or -1, b.lo or -1
    if x ~= y then return x < y end
    return a.name < b.name
  end)
  return rows
end

-- the body armour learnt after the start, by skill line id (CD.armour), never by the client's spell name (localized:
-- review M1-049); the words are the client's SkillLine names CD.SKILL ships
function WCl.armour(cid)
  local out = {}
  for _, s in ipairs(CD().armour(cid)) do
    out[#out + 1] = (s.name or ("skill " .. tostring(s.skill))) .. (s.min_level and (" at level " .. s.min_level) or "")
  end
  return #out > 0 and concat(out, ", ") or nil
end

-- weapons: the prototype's (known at the start first; it drew those in bold, the page's text has no bold: they are said)
function WCl.weapons(cid)
  local start, later, unseen = {}, {}, false
  for _, s in ipairs(CD().skills(cid)) do
    if s.kind == "weapon" then
      local n = (s.mark == "~" and "~ " or "") .. (s.name or ("skill " .. tostring(s.skill)))
      if s.mark == "~" then unseen = true end
      if s.start then start[#start + 1] = n else later[#later + 1] = n end
    end
  end
  if #start + #later == 0 then return nil end
  local t = {}
  if #start > 0 then t[#t + 1] = "at the start: " .. concat(start, ", ") end
  if #later > 0 then t[#t + 1] = "later: " .. concat(later, ", ") end
  return concat(t, "; ") .. (unseen and " (~ in the game client's tables, not confirmed in WoW Forever)" or "")
end

local function scanWait()
  local s = CD().byClass()
  if not s.ready then
    W().wait({ step = CD().byClassStep, done = function() return CD().byClass().ready end })
  end
  return s
end

-- A link to one of this page's own tabs (the prototype's Trainers, Class quests, Class items: setA('cl_tab', ...)).
-- Wiki.linkOf keeps a link's `tab` and WikiPage's click opens Wiki.open(kind, id, variant, tab), which on the page
-- shown switches the tab in place (the shared seam, notes/wiki-class.md). The feature test stays: without the seam
-- the count is plain text (a link to the page it is on would do nothing).
function WCl.tabLinks()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.linkOf)) then return false end
  local ok, l = pcall(Wk.linkOf, { kind = "class", id = 1, tab = "over" })
  return ok and isTable(l) and l.tab == "over" or false
end
local function tabRow(label, value, cid, tab)
  if value ~= nil and value ~= "..." and WCl.tabLinks() then
    return { label = label, value = value, link = { kind = "class", id = cid, tab = tab } }
  end
  return { label, value }
end

local function infobox(c, scan)
  local nT = #CD().trees(c.id)
  local function counted(list) return scan.ready and num(#list) or "..." end
  local nq, ni = scan.quests[c.id] or EMPTY, scan.items[c.id] or EMPTY
  local classRows = {
    { "Resource", CD().POWER[c.power] },
    { "Talent trees", WCl.treeNames(c.id) },
    { "Armour taught", WCl.armour(c.id) },
    { "Weapons", WCl.weapons(c.id) },
  }
  -- Races: each a link to its race page (the prototype's links); an info box row holds one link, so a row each
  -- (WikiQuest's "Also needs" rows: the label said again)
  local races = CD().racesOfClass(c.id)
  if #races == 0 then classRows[#classRows + 1] = { "Races", nil } end
  for _, r in ipairs(races) do
    classRows[#classRows + 1] = { label = "Races", value = r.name, link = { kind = "race", id = r.id } }
  end
  return { portrait = classIcon(c.id), groups = {
    { title = "The class", rows = classRows },
    { title = "Learning", rows = {
      { "Spells", num(WCl.spellCount(c.id)) },
      { "Lessons", num(#CD().lessons(c.id)) },
      { "Talents", num(#CD().talents(c.id)) },
      tabRow("Trainers", num(#CD().trainers(c.id)), c.id, "trainers"),
      tabRow("Class quests", (scan.ready and #nq == 0) and nil or counted(nq), c.id, "quests"),
      tabRow("Class items", (scan.ready and #ni == 0) and nil or counted(ni), c.id, "items") } },
    { title = "Ids", rows = { { "Class id", tostring(c.id) }, { "Client name", c.file } } },
  }, nT = nT }
end

function WCl.overSections(c)
  local lessons = CD().lessons(c.id)
  local rows = WCl.overRows(c.id)
  local lo, hi
  for _, l in ipairs(lessons) do
    if l.level then lo = lo and min(lo, l.level) or l.level hi = hi and max(hi, l.level) or l.level end
  end
  local anyT = false
  for _, r in ipairs(rows) do if WCl.text(r.spell) then anyT = true break end end
  local trees = CD().trees(c.id)
  local lead = "The " .. c.name .. " is one of the " .. #CD().classes() .. " classes in the database. Its trainers teach "
    .. #rows .. " spells in " .. #lessons .. " lessons" .. (lo and (", from level " .. lo .. " to " .. hi) or "")
    .. "; its " .. #CD().talents(c.id) .. " talents fill " .. #trees .. " trees."
  return {
    { kind = "text", text = lead },
    { title = "Spells its trainers teach", kind = "list", rows = rows, limit = 15,
      columns = anyT and WCl.OVER_COLUMNS or WCl.OVER_COLUMNS_NOTEXT, spellOf = spellOf,
      note = "Levels: the lowest and highest level a rank of it is taught at. Ranks counted from the trainer lessons. "
        .. (anyT and "The text is the game client's, for the lowest rank." or "What each spell does: no data yet.") },
  }
end

WCl.BANDS = { { nil, "Level not stated" }, { 1, "Levels 1 to 10" }, { 2, "Levels 11 to 20" }, { 3, "Levels 21 to 30" },
  { 4, "Levels 31 to 40" }, { 5, "Levels 41 to 50" }, { 6, "Levels 51 to 60" } }
local function bandOf(lv) if lv == nil then return nil end return min(6, max(1, math.ceil(lv / 10))) end
function WCl.spellSections(c, picks)
  local all = CD().lessons(c.id)
  local band = picks.band or "all"
  local lo, hi = band:match("^(%d+)%-(%d+)$")
  lo, hi = tonumber(lo), tonumber(hi)
  local list = {}
  for _, l in ipairs(all) do
    if not lo or (l.level and l.level >= lo and l.level <= hi) then list[#list + 1] = l end
  end
  local groups = {}
  for _, b in ipairs(WCl.BANDS) do
    local rows = {}
    for _, l in ipairs(list) do if bandOf(l.level) == b[1] then rows[#rows + 1] = l end end
    groups[#groups + 1] = { title = b[2], rows = rows, limit = #rows }
  end
  return {
    { kind = "list", groups = groups, rows = {}, columns = WCl.SPELL_COLUMNS, spellOf = spellOf,
      picker = { name = "band", options = { { "all", "All levels" }, { "1-20", "1 to 20" }, { "21-40", "21 to 40" },
        { "41-60", "41 to 60" } }, selected = band },
      empty = "No lesson fits that.",
      note = #list .. " of " .. #all .. " lessons. What " .. c.name:lower() .. " trainers teach, one row a rank, at the"
        .. " lowest level any trainer teaches it. " .. WCl.FEE_NOTE .. " Cast, cost, range and cooldown are the game"
        .. " client's own numbers. What each spell does: the Overview tab." },
  }
end

function WCl.talentSections(c, picks)
  local trees = CD().trees(c.id)
  if #trees == 0 then return { { kind = "empty" } } end
  local k = tonumber(picks.tree)
  local tree
  for _, t in ipairs(trees) do if t.id == k then tree = t end end
  tree = tree or trees[1]
  local list = CD().talents(c.id, tree.id)
  local sel = tonumber(picks.tal) or 0
  local cells, anyT = {}, false
  for _, t in ipairs(list) do
    local known = WCl.talentKnown(t)
    cells[#cells + 1] = { x = t.x, y = t.y, icon = { spell = t.spell }, badge = tostring(t.max_rank or ""),
      spell = known and t.spell or nil, tip = (not known) and WCl.talentTip(t) or nil,
      cur = sel == t.id, link = { pick = "tal", key = sel == t.id and 0 or t.id } }
    if WCl.text(t.spell) then anyT = true end
  end
  local opts = {}
  for _, t in ipairs(trees) do opts[#opts + 1] = { t.id, t.name or ("tree " .. t.id) } end
  return {
    { kind = "grid", cells = cells, cols = 4, picker = { name = "tree", options = opts, selected = tree.id },
      note = #list .. " talents in this tree" },
    { kind = "list", rows = list, columns = anyT and WCl.TALENT_COLUMNS or WCl.TALENT_COLUMNS_NOTEXT, limit = 40,
      spellOf = talentSpellOf, tip = talentTipLines,
      note = "The number on an icon is how many ranks the talent has. Cooldown and text are the game client's, for the"
        .. " first rank." .. (anyT and "" or " What a talent does: no data yet.") },
  }
end

local function trainerRows(c, sel)
  local rows = {}
  for _, id in ipairs(CD().trainers(c.id)) do
    local n = CD().npc(id)
    local r = { id = id, open = sel == id }
    if n then r.name, r.title, r.minLevel, r.maxLevel, r.side, r.zone = n.name, n.title, n.minLevel, n.maxLevel, n.side, n.zone end
    rows[#rows + 1] = r
  end
  return rows
end
function WCl.trainerSections(c, picks)
  local ids = CD().trainers(c.id)
  if #ids == 0 then return { { kind = "empty" } } end
  local sel = tonumber(picks.trn) or 0
  local rows = trainerRows(c, sel)
  local by = { H = {}, A = {}, AH = {}, x = {} }
  local selRow
  for _, r in ipairs(rows) do
    local g = (r.name and r.side and by[r.side]) or by.x
    g[#g + 1] = r
    if r.open then selRow = r end
  end
  local groups = {}
  for _, g in ipairs({ { "Horde", by.H }, { "Alliance", by.A }, { "Friendly to both", by.AH }, { "Side not known", by.x } }) do
    groups[#groups + 1] = { title = g[1], rows = g[2], limit = #g[2] }
  end
  local out = {
    { kind = "list", groups = groups, rows = {}, columns = WCl.TRAINER_COLUMNS,
      link = function(r, key)
        if key == "lessons" then return { pick = "trn", key = r.open and 0 or r.id } end
        return { kind = "creature", id = r.id }
      end,
      note = #ids .. " " .. c.name:lower() .. " trainers in the database. A row opens the trainer's page; \"lessons\""
        .. " lists what that trainer teaches." },
  }
  if selRow then
    local L = CD().teaches(selRow.id)
    sort(L, function(a, b) return (a.level or 0) < (b.level or 0) end)
    out[#out + 1] = { title = "What " .. (selRow.name or ("npc " .. selRow.id)) .. " teaches", kind = "list", rows = L,
      columns = WCl.TEACH_COLUMNS, spellOf = spellOf, limit = 30,
      note = #L > 0 and (#L .. " lessons. " .. WCl.FEE_NOTE) or nil }
  end
  return out
end

-- the zone of a quest: its zone, else its quest log category (a class's: "Mage"), quieter
local function questZone(q)
  local k = KDB()
  -- not ipairs over { q.zone, q.home }: a quest with no zone (nil first) would never reach its home (review)
  for i = 1, 2 do
    local key = i == 1 and q.zone or q.home
    if type(key) == "string" and k and isFn(k.zone) then
      local ok, z = pcall(k.zone, key)
      if ok and isTable(z) and z.name then return z.name, z.kind == "category" end
    end
  end
  return nil
end

-- Same-named quests in one list told apart (CLAUDE.md: Model.taggedName, Model.distinct for a list). taggedName tags a
-- quest against its own side's same-named quests (the character's), so two Alliance "The Symbol of Life" (1789, 1790)
-- read alike to a Horde character, and quests the character's race cannot take are not told apart. Where names in
-- this list still collide, the group is tagged again by Model.distinct over the list's own ids, every side, none
-- hidden (a class page lists both sides).
function WCl.distinctNames(rows)
  local M = NS.Model
  if not (isTable(M) and isFn(M.distinct)) then return end
  local byShown = {}
  for _, r in ipairs(rows) do
    local l = byShown[r.name]
    if not l then l = {} byShown[r.name] = l end
    l[#l + 1] = r
  end
  for _, l in pairs(byShown) do
    if #l >= 2 then
      -- the whole family of plain names these rows share, from this list
      local plain = {}
      for _, r in ipairs(l) do plain[r.plain or r.name] = true end
      local ids, fam = {}, {}
      for _, r in ipairs(rows) do
        if plain[r.plain or r.name] then ids[#ids + 1] = r.id fam[#fam + 1] = r end
      end
      local ok, tags = pcall(M.distinct, ids, {}, { hide = false })
      if ok and isTable(tags) then
        for _, r in ipairs(fam) do
          local t = tags[r.id]
          if type(t) == "string" and t ~= "" then r.name = (r.plain or r.name) .. " (" .. t .. ")" end
        end
      end
    end
  end
end

local rowsKept = { quests = {}, items = {} }        -- the rows of the class shown, made once per scan
function WCl.questRows(cid)
  local s = CD().byClass()
  local hit = rowsKept.quests[cid]
  if hit and hit.scan == s then return hit.rows end
  local env
  if isFn(NS.env) then local ok, e = pcall(NS.env) if ok and isTable(e) then env = e end end
  local M, D = NS.Model, NS.DB
  local rows = {}
  for _, id in ipairs(s.quests[cid] or EMPTY) do
    local r = { id = id }
    if isTable(D) and isFn(D.quest) then
      local ok, q = pcall(D.quest, id, env and env.side)
      if ok and isTable(q) then
        r.level, r.side = q.level, q.side
        r.zone, r.category = questZone(q)
        r.name, r.plain = q.name, q.name
      end
    end
    if isTable(M) and isFn(M.taggedName) then
      local ok, n = pcall(M.taggedName, id, env)
      if ok and type(n) == "string" then r.name = n end
    end
    r.name = r.name or ("quest " .. tostring(id))
    rows[#rows + 1] = r
  end
  WCl.distinctNames(rows)
  sort(rows, function(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  rowsKept.quests[cid] = { scan = s, rows = rows }
  return rows
end
function WCl.itemRows(cid)
  local s = CD().byClass()
  local hit = rowsKept.items[cid]
  if hit and hit.scan == s then return hit.rows end
  local rows = {}
  for _, id in ipairs(s.items[cid] or EMPTY) do
    local it = CD().item(id)
    if it then
      rows[#rows + 1] = { id = id, name = it.name or ("item " .. id), quality = it.quality, class = it.class,
        subclass = it.subclass, itemLevel = it.itemLevel, reqLevel = it.reqLevel }
    end
  end
  sort(rows, function(a, b)
    if (a.reqLevel or 0) ~= (b.reqLevel or 0) then return (a.reqLevel or 0) < (b.reqLevel or 0) end
    if (a.itemLevel or 0) ~= (b.itemLevel or 0) then return (a.itemLevel or 0) < (b.itemLevel or 0) end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  rowsKept.items[cid] = { scan = s, rows = rows }
  return rows
end
function WCl.freeRows() rowsKept = { quests = {}, items = {} } end

function WCl.questSections(c, scan)
  if not scan.ready then return { { title = nil, kind = "list", rows = {}, columns = WCl.QUEST_COLUMNS, loading = true } } end
  local rows = WCl.questRows(c.id)
  if #rows == 0 then return { { kind = "empty" } } end
  local left = scan.left.quests[c.id] or 0
  return { { kind = "list", rows = rows, columns = WCl.QUEST_COLUMNS, limit = 50,
    link = function(r) return { kind = "quest", id = r.id } end,
    expandText = function(t) return "show all " .. num(t) end,
    note = "Quests only a " .. c.name:lower() .. " can take: the quest's class list names this class and not every"
      .. " class." .. (left > 0 and (" " .. left .. " more are marked not in the game yet and left out.") or "") } }
end
function WCl.itemSections(c, scan)
  if not scan.ready then return { { kind = "list", rows = {}, columns = WCl.ITEM_COLUMNS, loading = true } } end
  local rows = WCl.itemRows(c.id)
  if #rows == 0 then return { { kind = "empty" } } end
  local left = scan.left.items[c.id] or 0
  return { { kind = "list", rows = rows, columns = WCl.ITEM_COLUMNS, limit = 50,
    link = function(r) return { kind = "item", id = r.id, quality = r.quality } end,
    itemOf = function(r) return r.id end,
    expandText = function(t) return "show all " .. num(t) end,
    note = "Items only a " .. c.name:lower() .. " can use: the item's class list names this class and not every class."
      .. (left > 0 and (" " .. left .. " more are left out: not known to be in WoW Forever, or test rows.") or "") } }
end

WCl.TABS = { { "over", "Overview" }, { "spells", "Spells" }, { "talents", "Talents" }, { "trainers", "Trainers" },
  { "quests", "Quests" }, { "items", "Items" } }

function WCl.classModel(id, tab, picks)
  picks = picks or EMPTY
  if not CD().has() then return { title = "Class " .. tostring(id), tag = "Class", lead = WCl.MISSING,
    sections = { { kind = "empty" } } } end
  local c = CD().class(id)
  if not c then return notIn("class " .. tostring(id)) end
  tab = tab or "over"
  local scan = CD().byClass()
  if tab == "over" or tab == "quests" or tab == "items" then scan = scanWait() end
  local trees = CD().trees(c.id)
  local m = { title = c.name, tag = "Class", icon = classIcon(c.id), tabsAt = "head",
    sub = "Resource " .. (CD().POWER[c.power] or "not known"):lower() .. " \194\183 " .. WCl.spellCount(c.id)
      .. " spells in " .. #CD().lessons(c.id) .. " lessons \194\183 " .. #CD().talents(c.id) .. " talents in "
      .. #trees .. " trees \194\183 " .. #CD().trainers(c.id) .. " trainers",
    tabs = {} }
  local make = {
    over = function() return WCl.overSections(c) end,
    spells = function() return WCl.spellSections(c, picks) end,
    talents = function() return WCl.talentSections(c, picks) end,
    trainers = function() return WCl.trainerSections(c, picks) end,
    quests = function() return WCl.questSections(c, scan) end,
    items = function() return WCl.itemSections(c, scan) end,
  }
  for i, t in ipairs(WCl.TABS) do m.tabs[i] = { key = t[1], label = t[2], sections = make[t[1]] } end
  if tab == "over" then m.infobox = infobox(c, scan) end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- A race
---------------------------------------------------------------------------------------------------------------

function WCl.traitRows(race)
  local rows, seen = {}, {}
  for _, t in ipairs(CD().racials(race)) do
    local name = WCl.spellName(t.spell)
    local key = (name or ("#" .. tostring(t.spell))) .. "|" .. tostring(WCl.text(t.spell))
    if not seen[key] then
      seen[key] = true
      rows[#rows + 1] = { spell = t.spell, name = name or ("spell " .. tostring(t.spell)) }
    end
  end
  return rows
end

function WCl.raceModel(id)
  if not CD().has() then return { title = "Race " .. tostring(id), tag = "Race", lead = WCl.MISSING,
    sections = { { kind = "empty" } } } end
  local r = CD().race(id)
  if not r then return notIn("race " .. tostring(id)) end
  local races = CD().races()
  local side = WCl.SIDE[r.side]
  local classes = CD().classesOfRace(r)
  local traits = WCl.traitRows(r.id)
  local names = {}
  for _, t in ipairs(traits) do names[t.name] = true end
  local nT = 0
  for _ in pairs(names) do nT = nT + 1 end
  local same = {}
  for _, x in ipairs(races) do if x.side == r.side and x.id ~= r.id then same[#same + 1] = x end end
  local dup = 0
  for _, x in ipairs(races) do if x.name == r.name then dup = dup + 1 end end
  local starts = CD().starts(r.id)
  local z = starts[1]
  local startRow = { label = "Starting zone", value = WCl.startText(r.id) }
  if z and z.map and #starts == 1 then startRow.link = { kind = "place", id = z.map } end
  -- the capital (the part's raceCapital, fourth round): a link to its place page; "no data yet" without it
  local cap = isFn(CD().capital) and CD().capital(r.id) or nil
  local capRow = { label = "Capital", value = cap and cap.name or nil,
    link = (cap and cap.id) and { kind = "place", id = cap.id } or nil }
  local m = {
    title = r.name, tag = "Race" .. (dup > 1 and (", " .. (side or "neither side")) or ""), icon = WCl.raceIcon(r),
    sub = (side or "Neither side") .. " \194\183 starts at level " .. tostring(r.starting_level or "?") .. " \194\183 race id "
      .. r.id,
    lead = r.name .. " is one of the " .. #races .. " playable races (the game client's race and class table holds it)"
      .. (side and (", on the " .. side .. " side") or ", on neither side") .. ", starting at level "
      .. tostring(r.starting_level or "?") .. ".",
    sections = {
      { title = "Racial traits", kind = "list", rows = traits, columns = WCl.TRAIT_COLUMNS, spellOf = spellOf, limit = 20 },
      { title = "Classes", kind = "list", rows = classes, columns = WCl.RACE_CLASS_COLUMNS, link = classLink, limit = 12 },
    },
    infobox = { portrait = WCl.raceIcon(r), groups = {
      { title = "The race", rows = { { "Side", side or "neither side" }, { "Starts at level", r.starting_level },
        startRow, capRow, { "Playable", "yes" } } },
      { title = "Character", rows = { { "Classes", #classes > 0 and num(#classes) or nil },
        { "Racial traits", nT > 0 and num(nT) or nil } } },
      { title = "Ids", rows = { { "Race id", tostring(r.id) }, { "Client name", r.file } } },
    } },
    notes = { "~ the original game's (CMaNGOS), not seen in WoW Forever." },
  }
  if #same > 0 then
    m.sections[#m.sections + 1] = { title = "Other races of " .. (side and ("the " .. side) or "neither side"), kind = "list",
      rows = same, columns = WCl.OTHER_RACE_COLUMNS, link = raceLink, limit = 12 }
  end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- Registering; the lists are let go a while after the player leaves the section
---------------------------------------------------------------------------------------------------------------

WCl.KEEP = 30
local here = false
local function inSection(c) return c and (c.kind == "classes" or c.kind == "class" or c.kind == "race") end
function WCl.left(now)
  local function free()
    local Wk = W()
    local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
    if inSection(c) then return end
    CD().free()
    WCl.freeRows()
  end
  if now or not isFn(NS.after) then free() else NS.after(WCl.KEEP, free) end
end
local function onWiki(why)
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local now = inSection(c) and true or false
  if here and not now then WCl.left() end
  here = now
end

function WCl.children()
  local kids = { { title = "Classes", kind = "classes", variant = "classes" } }
  for _, c in ipairs(CD().classes()) do kids[#kids + 1] = { title = c.name, kind = "class", id = c.id } end
  kids[#kids + 1] = { title = "Races", kind = "classes", variant = "races" }
  for _, r in ipairs(CD().races()) do kids[#kids + 1] = { title = r.name, kind = "race", id = r.id } end
  return kids
end

-- the tree's lines are made when the kind is registered; a Compendium part that came after (a reload of Kobold DB)
-- has them made again at the next build of one of these pages
local kidsWith = nil
local function registerClass()
  local Wk = W()
  local kids = WCl.children()
  kidsWith = #kids
  Wk.register("class", { section = "classes",
    title = function(id) local c = CD().class(id) return c and c.name or WCl.NOT_IN end,
    build = function(id, variant, ctx)
      WCl.ensureKids()
      ctx = ctx or EMPTY
      return WCl.classModel(id, ctx.tab, ctx.picks)
    end,
    children = kids })
end
function WCl.ensureKids()
  if kidsWith ~= nil and kidsWith <= 2 and #CD().classes() > 0 then registerClass() end
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register) and isTable(CD())) then return false end
  registerClass()
  Wk.register("race", { section = "classes",
    title = function(id) local r = CD().race(id) return r and r.name or WCl.NOT_IN end,
    build = function(id) WCl.ensureKids() return WCl.raceModel(id) end })
  Wk.register("classes", { build = function(id, variant, ctx)
    WCl.ensureKids()
    return WCl.landing(variant, ctx and ctx.picks)
  end })
  if not WCl.listening and isFn(Wk.listen) then WCl.listening = true Wk.listen(onWiki) end
  return true
end
WCl.register = register
register()

return WCl
