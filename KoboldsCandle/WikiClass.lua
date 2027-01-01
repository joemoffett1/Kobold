-- Kobold's Candle: the Compendium's class and race pages and the "Classes and races" landing (ticket M1-049,
-- notes/wiki-class.md). LOGIC ONLY: no game call, no frame. It words what WikiClassData.lua reads (Kobold DB's parts)
-- and what the game says of a spell (Wiki.spellName / Wiki.spellFacts: WikiPage's painters ask the client) into the
-- page model Wiki.lua defines; WikiPage.lua draws it.
-- Registered page kinds:
--   "classes"            the section's own page (the landing): playable pair picker (M1-215)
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
local function classTalents(id, tree)
  return (NS.CompendiumShaman or CD()).talents(id, tree)
end
local function KDB() local k = rawget(_G, "KoboldDB") return isTable(k) and k or nil end
local EMPTY = {}
local function nd() return W().noData() end
local function num(n) return W().num(n) end

WCl.MISSING = "Class and race information is unavailable."
WCl.NOT_IN = "Not in the database"
WCl.SIDE = { H = "Horde", A = "Alliance" }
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
function WCl.startText(race, cid)
  local starts = CD().starts(race, cid)
  local out = {}
  for _, z in ipairs(starts) do
    if z.name then out[#out + 1] = z.name end
  end
  if #out == 0 then return nil end
  return concat(out, ", "), #starts == 1 and starts[1].map or nil
end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once: a repaint makes no new table)
---------------------------------------------------------------------------------------------------------------

WCl.CLASS_COLUMNS = {
  { key = "name", title = "Class", kind = "link", min = 110, flex = 0.6, withIcon = function(r) return classFile(r.id) end },
  { key = "power", title = "Resource", min = 70, flex = 0.4, text = function(r) return CD().POWER[r.power] or nd() end,
    value = function(r) return CD().POWER[r.power] end },
}

WCl.RACE_COLUMNS = {
  { key = "name", title = "Race", kind = "link", min = 155, flex = 1, withIcon = function(r) return WCl.raceIcon(r) end },
  { key = "start", title = "Starting zone", min = 110, flex = 1, text = function(r) return r.start or "Unknown" end },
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

local function lessonLink(r)
  if r.member then return { kind = "spell", id = r.member.base, variant = tostring(r.spell) } end
end
local function lessonColour(r, palette)
  if r.member then return (palette or NS.Skin.C).pgLink end
end
local function lessonRows(cid, lessons)
  local members, rows = CD().lessonMembers(cid), {}
  for i, l in ipairs(lessons) do
    local m = members[l.spell]
    local name = WCl.spellName(l.spell) or (m and m.name) or ("spell " .. l.spell)
    rows[i] = { id = l.spell, spell = l.spell, level = l.level, fee = l.fee, mark = l.mark, member = m,
      name = name .. (m and m.rank and m.rank ~= "" and (" · " .. m.rank) or "") }
  end
  return rows
end
local function feeText(r) return tonumber(r.fee) and W().money(r.fee) or "—" end
local function castText(r)
  return WCl.cast(facts(r.spell)) or (r.member and WCl.cast(r.member)) or "—"
end
local function cooldownText(r)
  return WCl.secs(facts(r.spell).cooldownMs or (r.member and r.member.cooldownMs)) or "—"
end
WCl.SPELL_COLUMNS = {
  { key = "level", title = "Level", kind = "number", width = 46, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or "—" end },
  { key = "name", title = "Spell", min = 130, flex = 1, text = function(r) return r.name end, colour = lessonColour,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "school", title = "School", width = ND_W, text = schoolCell, value = function(r) return WCl.school(r.spell) end },
  { key = "cast", title = "Cast", width = 52, text = castText, sortable = false },
  { key = "cost", title = "Cost", width = 84, text = function(r) return WCl.cost(facts(r.spell)) or "—" end, sortable = false },
  { key = "range", title = "Range", width = 54, text = function(r) return WCl.range(facts(r.spell)) or "—" end, sortable = false },
  { key = "cd", title = "Cooldown", width = ND_W, align = "RIGHT", sortable = false,
    text = cooldownText },
  { key = "fee", title = "Fee to train", kind = "money", width = 78, align = "RIGHT", value = function(r) return r.fee end,
    text = feeText },
}

WCl.TALENT_COLUMNS = {
  { key = "name", title = "Talent", min = 140, flex = 0.7, text = function(r) return r.name or spellLabel(r.spell) end,
    withIcon = function(r) return { spell = r.spell } end },
  { key = "row", title = "Row", kind = "number", width = 40, align = "RIGHT", value = function(r) return r.y + 1 end },
  { key = "ranks", title = "Ranks", kind = "number", width = 46, align = "RIGHT", value = function(r) return r.max_rank end },
  { key = "cd", title = "Cooldown", width = ND_W, align = "RIGHT", sortable = false,
    text = cooldownText },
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
WCl.TEACH_COLUMNS = { WCl.SPELL_COLUMNS[1], WCl.SPELL_COLUMNS[2], WCl.SPELL_COLUMNS[8] }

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
  { key = "kind", title = "Kind", width = ND_W, text = function(r) return WCl.kindOf(r.spell) or nd() end,
    value = function(r) return WCl.kindOf(r.spell) end },
  { key = "text", title = "What it does", min = 180, flex = 1.6, text = textCell, sortable = false },
}
WCl.RACE_CLASS_COLUMNS = {
  WCl.CLASS_COLUMNS[1], WCl.CLASS_COLUMNS[2],
  { key = "start", title = "Starting zone", min = 145, flex = 1, kind = "link",
    text = function(r) return r.start or "Unknown" end,
    colour = function(r, palette) if not r.map then return (palette or NS.Skin.C).pgDim end end },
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
  local start, later = {}, {}
  for _, s in ipairs(CD().skills(cid)) do
    if s.kind == "weapon" then
      local n = s.name or ("skill " .. tostring(s.skill))
      if s.start then start[#start + 1] = n else later[#later + 1] = n end
    end
  end
  if #start + #later == 0 then return nil end
  local t = {}
  if #start > 0 then t[#t + 1] = "at the start: " .. concat(start, ", ") end
  if #later > 0 then t[#t + 1] = "later: " .. concat(later, ", ") end
  return concat(t, "; ")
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
  if value ~= nil and value ~= "..." and value ~= "Unknown" and WCl.tabLinks() then
    return { label = label, value = value, link = { kind = "class", id = cid, tab = tab } }
  end
  return { label, value }
end

local function classCount(scan, key, cid)
  if scan.missing or scan[key .. "Missing"] then return "Unknown" end
  return scan.ready and num(#scan[key][cid]) or "..."
end

local function infobox(c, scan)
  local nT = #CD().trees(c.id)
  local missing = CD().trainersMissing()
  local classRows = {
    { "Resource", CD().POWER[c.power] },
    { "Talent trees", WCl.treeNames(c.id) },
    { "Starting armour", CD().startArmour(c.id) },
    { "Armour taught", WCl.armour(c.id) or "None" },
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
      tabRow("Spells", missing and "Unknown" or num(WCl.spellCount(c.id)), c.id, "spells"),
      tabRow("Lessons", missing and "Unknown" or num(#CD().lessons(c.id)), c.id, "spells"),
      tabRow("Talents", num(#classTalents(c.id)), c.id, "talents"),
      tabRow("Trainers", missing and "Unknown" or num(#CD().trainers(c.id)), c.id, "trainers"),
      tabRow("Class quests", classCount(scan, "quests", c.id), c.id, "quests"),
      tabRow("Class items", classCount(scan, "items", c.id), c.id, "items") } },
    { title = "Ids", rows = { { "Class id", tostring(c.id) }, { "Client name", c.file } } },
  }, nT = nT }
end

function WCl.overSections(c)
  if CD().trainersMissing() then return { { kind = "text", text = "Training information is unavailable." } } end
  local rows = WCl.overRows(c.id)
  local anyT = false
  for _, r in ipairs(rows) do if WCl.text(r.spell) then anyT = true break end end
  return {
    { title = "Spells its trainers teach", kind = "list", rows = rows, rowKey = spellOf,
      columns = anyT and WCl.OVER_COLUMNS or WCl.OVER_COLUMNS_NOTEXT, spellOf = spellOf,
      note = "Levels give the lowest and highest levels at which a rank is taught. "
        .. (anyT and "Descriptions show the lowest rank." or "Spell descriptions are unavailable.") },
  }
end

-- One search and scrollbar across all levels, including lessons of unknown level.
function WCl.spellSections(c, picks)
  local all = CD().lessons(c.id)
  local band = picks.band or "all"
  local lo, hi = band:match("^(%d+)%-(%d+)$")
  lo, hi = tonumber(lo), tonumber(hi)
  local list, unknown = {}, false
  for _, l in ipairs(all) do
    if not l.level then unknown = true end
    if band == "all" or (band == "unknown" and not l.level)
        or (lo and l.level and l.level >= lo and l.level <= hi) then list[#list + 1] = l end
  end
  local opts = { { "all", "All levels" }, { "1-20", "1 to 20" }, { "21-40", "21 to 40" }, { "41-60", "41 to 60" } }
  if unknown then opts[#opts + 1] = { "unknown", "Unknown level" } end
  return {
    { kind = "list", key = "lessons:" .. band, rows = lessonRows(c.id, list), columns = WCl.SPELL_COLUMNS,
      spellOf = spellOf, link = lessonLink,
      picker = { name = "band", options = opts, selected = band },
      empty = CD().trainersMissing() and "Training information is unavailable." or "No lessons at these levels.",
      note = #all > 0 and "Each rank shows its lowest recorded training level. A dash means unknown." or nil },
  }
end

function WCl.talentSections(c, picks)
  local trees = CD().trees(c.id)
  if #trees == 0 then return { { kind = "empty" } } end
  local k = tonumber(picks.tree)
  local tree
  for _, t in ipairs(trees) do if t.id == k then tree = t end end
  tree = tree or trees[1]
  local list = classTalents(c.id, tree.id)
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
    { kind = "list", key = "talents:" .. tree.id, rows = list, columns = anyT and WCl.TALENT_COLUMNS or WCl.TALENT_COLUMNS_NOTEXT,
      spellOf = talentSpellOf, tip = talentTipLines,
      note = "The number on an icon gives the number of ranks. Cooldowns and descriptions refer to the first rank."
        .. (anyT and "" or " Talent descriptions are unavailable.") },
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
  if #ids == 0 then return { { kind = "text", text = "No trainer information available." } } end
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
    groups[#groups + 1] = { title = g[1], rows = g[2] }
  end
  local out = {
    { kind = "list", groups = groups, rows = {}, columns = WCl.TRAINER_COLUMNS,
      link = function(r, key)
        if key == "lessons" then return { pick = "trn", key = r.open and 0 or r.id, reveal = "trainer:" .. r.id } end
        return { kind = "creature", id = r.id }
      end,
    },
  }
  if selRow then
    local rows = lessonRows(c.id, CD().teaches(selRow.id))
    sort(rows, function(a, b)
      if a.level ~= b.level then return (a.level or 0) < (b.level or 0) end
      return a.spell < b.spell
    end)
    out[#out + 1] = { title = "What " .. (selRow.name or ("npc " .. selRow.id)) .. " teaches",
      titleLink = { kind = "creature", id = selRow.id }, kind = "list", key = "trainer:" .. selRow.id,
      rows = rows, columns = WCl.TEACH_COLUMNS, spellOf = spellOf, link = lessonLink,
      empty = "No lessons recorded for this trainer." }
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
        subclass = it.subclass, itemLevel = it.itemLevel, reqLevel = it.reqLevel, icon = it.icon,
        setId = it.setId, tier = it.tier, classSet = it.classSet }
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
  if scan.missing or scan.questsMissing then return { { kind = "text", text = "Class quests are unavailable." } } end
  local rows = WCl.questRows(c.id)
  if #rows == 0 then return { { kind = "empty" } } end
  local left = scan.left.quests[c.id] or 0
  return { { kind = "list", rows = rows, columns = WCl.QUEST_COLUMNS,
    link = function(r) return { kind = "quest", id = r.id } end,
    note = left > 0 and (left .. " more are marked not in the game yet and left out.") or nil } }
end
function WCl.itemSections(c, scan)
  if not scan.ready then return { { kind = "list", rows = {}, columns = WCl.ITEM_COLUMNS, loading = true } } end
  if scan.missing or scan.itemsMissing then return { { kind = "text", text = "Class items are unavailable." } } end
  local rows = WCl.itemRows(c.id)
  if #rows == 0 then return { { kind = "empty" } } end
  return { { kind = "list", rows = rows, columns = WCl.ITEM_COLUMNS,
    link = function(r) return { kind = "item", id = r.id, quality = r.quality } end,
    itemOf = function(r) return r.id end } }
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
  local missing = CD().trainersMissing()
  local m = { title = c.name, tag = "Class", icon = classIcon(c.id), tabsAt = "head",
    sub = "Resource " .. (CD().POWER[c.power] or "not known"):lower() .. " · "
      .. (missing and "Lessons unknown" or (WCl.spellCount(c.id) .. " spells in " .. #CD().lessons(c.id) .. " lessons"))
      .. " · " .. #classTalents(c.id) .. " talents in " .. #trees .. " trees · "
      .. (missing and "Trainers unknown" or (#CD().trainers(c.id) .. " trainers")),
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

function WCl.traitRows(race, cid)
  local rows, seen = {}, {}
  for _, t in ipairs(CD().racials(race, cid)) do
    local name = WCl.spellName(t.spell)
    local key = (name or ("#" .. tostring(t.spell))) .. "|" .. tostring(WCl.text(t.spell))
    if not seen[key] then
      seen[key] = true
      rows[#rows + 1] = { spell = t.spell, name = name or ("spell " .. tostring(t.spell)) }
    end
  end
  return rows
end

-- A visit holds only two ids. Every enabled icon or preview row makes one
-- atomic choice in that visit. A disabled icon never receives a destination.
local function pickerSide(kind, all, allowed, selected, other)
  local race = kind == "race"
  local side = { label = race and "Race" or "Class", options = {}, available = #allowed }
  local links = {}
  for _, entry in ipairs(allowed) do
    local pair = {}
    if other then pair[race and "class" or "race"] = other.id end
    if selected ~= entry then pair[kind] = entry.id end
    links[entry.id] = { pick = "pair", key = pair }
  end
  for _, entry in ipairs(all) do
    local opt = { id = entry.id, name = entry.name, link = links[entry.id], selected = entry == selected,
      icon = race and WCl.raceIcon(entry) or classFile(entry.id) }
    if not opt.link then
      local r, c = race and entry or other, race and other or entry
      opt.tip = r.name .. " cannot be a " .. c.name .. ". Clear " .. other.name .. " first."
    else
      opt.tip = (opt.selected and "Clear " or "Select ") .. entry.name
    end
    side.options[#side.options + 1] = opt
  end
  if selected then
    side.title, side.open = selected.name, { kind = kind, id = selected.id }
    side.icon = race and WCl.raceIcon(selected) or classFile(selected.id)
  else
    side.title = (race and "Races" or "Classes") .. (other and " for " .. other.name or "") .. " · " .. #allowed
    local rows = allowed
    if race then
      rows = {}
      for i, r in ipairs(allowed) do
        rows[i] = { id = r.id, name = r.name, file = r.file, side = r.side, start = WCl.startText(r.id, other and other.id) }
      end
    end
    side.list = { slotKey = "pick:" .. kind, rows = rows, columns = race and WCl.RACE_COLUMNS or WCl.CLASS_COLUMNS,
      link = function(row) return links[row.id] end }
  end
  return side
end

local function racePreview(side, r, c, n)
  local capital = CD().capital(r.id)
  side.sub = (WCl.SIDE[r.side] or "Unknown") .. " · Level " .. (r.starting_level or "?")
  side.facts = { { label = "Starting zone", value = WCl.startText(r.id, c and c.id) or "Unknown" },
    { label = "Capital", value = capital and capital.name or "Unknown" }, { label = "Classes", value = num(n) } }
  side.heading = "Racial traits" .. (c and " · " .. c.name or "")
  side.list = { slotKey = "traits:" .. r.id .. ":" .. (c and c.id or 0), rows = WCl.traitRows(r.id, c and c.id),
    columns = { WCl.TRAIT_COLUMNS[1], WCl.TRAIT_COLUMNS[3] }, spellOf = spellOf }
end

local treeColumns = {
  { key = "name", title = "Tree", min = 130, flex = 1 },
  { key = "count", title = "Talents", kind = "number", width = 74, align = "RIGHT" },
}
local function classPreview(side, c)
  local id, scan = c.id, scanWait()
  local later = WCl.armour(id)
  side.sub = (CD().POWER[c.power] or "Unknown") .. " · " .. (CD().startArmour(id) or "Unknown")
    .. (later and " · " .. later or "")
  local missing = CD().trainersMissing()
  side.facts = { { label = "Trainers", value = missing and "Unknown" or num(#CD().trainers(id)) },
    { label = "Lessons", value = missing and "Unknown" or num(#CD().lessons(id)) },
    { label = "Class quests", value = classCount(scan, "quests", id) }, { label = "Class items", value = classCount(scan, "items", id) } }
  local trees = {}
  for _, t in ipairs(CD().trees(id)) do
    trees[#trees + 1] = { id = t.id, name = t.name, count = #classTalents(id, t.id) }
  end
  side.heading = "Talent trees · " .. #classTalents(id) .. " talents"
  side.list = { slotKey = "trees:" .. id, rows = trees, columns = treeColumns }
end

function WCl.landing(view, picks)
  local pair = picks and isTable(picks.pair) and picks.pair or EMPTY
  local r, c = CD().race(pair.race), CD().class(pair.class)
  local classes, races = CD().classes(), {}
  local count = 0
  for _, race in ipairs(CD().races()) do
    races[#races + 1] = race
    count = count + #CD().classesOfRace(race)
  end
  sort(races, function(a, b)
    if a.side ~= b.side then return (a.side or "") < (b.side or "") end
    return a.id < b.id
  end)
  local m = { title = "Classes and races" }
  local eligible = r and CD().classesOfRace(r) or classes
  local valid = not (r and c)
  for _, possible in ipairs(eligible) do if possible == c then valid = true end end
  if not CD().has() or #races == 0 or #classes == 0 or (pair.race and not r) or (pair.class and not c) or not valid then
    m.lead, m.sections = WCl.MISSING, { { kind = "empty" } }
    return m
  end
  m.sub = "Start with either row. Select a checked icon again to clear it."
  local s = { kind = "characters", summary = r and c and ("Playable pair · " .. r.name .. " " .. c.name)
      or r and r.name or c and c.name or (count .. " playable pairs"),
    race = pickerSide("race", races, c and CD().racesOfClass(c.id) or races, r, c),
    class = pickerSide("class", classes, eligible, c, r) }
  if r then racePreview(s.race, r, c, #eligible) end
  if c then classPreview(s.class, c) end
  m.sections = { s }
  return m
end

local function raceClassLink(row, key)
  if key == "start" then return row.map and { kind = "place", id = row.map } or nil end
  return classLink(row)
end

function WCl.raceModel(id)
  if not CD().has() then return { title = "Race " .. tostring(id), tag = "Race", lead = WCl.MISSING,
    sections = { { kind = "empty" } } } end
  local r = CD().race(id)
  if not r then return notIn("race " .. tostring(id)) end
  local races = CD().races()
  local side = WCl.SIDE[r.side]
  local classes = {}
  for i, c in ipairs(CD().classesOfRace(r)) do
    local start, map = WCl.startText(r.id, c.id)
    classes[i] = { id = c.id, name = c.name, power = c.power, start = start, map = map }
  end
  local traits = WCl.traitRows(r.id)
  local same = {}
  for _, x in ipairs(races) do if x.side == r.side and x.id ~= r.id then same[#same + 1] = x end end
  local dup = 0
  for _, x in ipairs(races) do if x.name == r.name then dup = dup + 1 end end
  local start, map = WCl.startText(r.id)
  local startRow = { label = "Starting zone", value = start }
  if map then startRow.link = { kind = "place", id = map } end
  -- the capital (the part's raceCapital, fourth round): a link to its place page; "no data yet" without it
  local cap = isFn(CD().capital) and CD().capital(r.id) or nil
  local capRow = { label = "Capital", value = cap and cap.name or nil,
    link = (cap and cap.id) and { kind = "place", id = cap.id } or nil }
  local m = {
    title = r.name, tag = "Race" .. (dup > 1 and (", " .. (side or "neither side")) or ""), icon = WCl.raceIcon(r),
    sub = (side or "Neither side") .. " \194\183 starts at level " .. tostring(r.starting_level or "?") .. " \194\183 race id "
      .. r.id,
    lead = r.name .. " is one of the " .. #races .. " playable races"
      .. (side and (", on the " .. side .. " side") or ", on neither side") .. ", starting at level "
      .. tostring(r.starting_level or "?") .. ".",
    sections = {
      { title = "Racial traits", kind = "list", rows = traits, columns = WCl.TRAIT_COLUMNS, spellOf = spellOf },
      { title = "Classes", kind = "list", rows = classes, columns = WCl.RACE_CLASS_COLUMNS, link = raceClassLink },
    },
    infobox = { portrait = WCl.raceIcon(r), groups = {
      { title = "The race", rows = { { "Side", side or "neither side" }, { "Starts at level", r.starting_level },
        startRow, capRow, { "Playable", "yes" } } },
      { title = "Character", rows = { { "Classes", #classes > 0 and num(#classes) or nil },
        { "Racial traits", #traits > 0 and num(#traits) or nil } } },
      { title = "Ids", rows = { { "Race id", tostring(r.id) }, { "Client name", r.file } } },
    } },
  }
  if #same > 0 then
    m.sections[#m.sections + 1] = { title = "Other races of " .. (side and ("the " .. side) or "neither side"), kind = "list",
      rows = same, columns = WCl.OTHER_RACE_COLUMNS, link = raceLink }
  end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- Registering; the lists are let go a while after the player leaves the section
---------------------------------------------------------------------------------------------------------------

WCl.KEEP = 30
local here = false
local function inSection(c) return c and (c.kind == "classes" or c.kind == "class" or c.kind == "race" or c.kind == "spell") end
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

-- One result per class and ability. A row selects an actual member, including
-- named variants and gaps. Never infer a rank from its place in the list.
local function rankLabel(m)
  return m.subtext or (m.rank and ("Rank " .. m.rank)) or "Unranked"
end

function WCl.abilityDetail(a)
  local first, last = a.members[1], a.members[#a.members]
  local label = NS.SearchKeys.CLASS[a.class]
  if #a.members == 1 then return label .. (first.subtext and (" · " .. first.subtext) or "") end
  if first.rank and last.rank and last.rank - first.rank == #a.members - 1 then
    return label .. " · Ranks " .. first.rank .. "–" .. last.rank
  end
  return label .. " · " .. #a.members .. " variants"
end

function WCl.abilityModel(id, variant)
  local a, m = CD().ability(id, variant)
  if not a then return { title = "Spell", tag = "Spell", placeholder = true, lead = "This ability is unavailable." } end
  local f, sub = facts(m.id), { NS.SearchKeys.CLASS[a.class] }
  if m.subtext then sub[#sub + 1] = m.subtext end
  if m.level then sub[#sub + 1] = "Level " .. m.level end
  local lines = {}
  local function fact(label, value)
    if value and value ~= "" then lines[#lines + 1] = { label, value } end
  end
  fact("School", WCl.school(m.id))
  fact("Cast", WCl.cast(f) or WCl.cast({ castMs = m.cast_ms }))
  fact("Cost", WCl.cost(f))
  fact("Range", WCl.range(f))
  fact("Cooldown", WCl.secs(f.cooldownMs or m.cooldown_ms))
  fact("Shared cooldown", WCl.secs(m.category_cooldown_ms))
  local sections = {}
  if type(f.text) == "string" and f.text:find("%S") and not f.text:find("$", 1, true) then
    sections[1] = { kind = "text", title = "Effect", text = f.text }
  end
  local rows = {}
  for _, r in ipairs(a.members) do
    rows[#rows + 1] = { id = r.id, level = r.level, name = rankLabel(r), selected = r.id == m.id }
  end
  sections[#sections + 1] = { kind = "list", title = "Supported ranks", rows = rows,
    columns = {
      { key = "name", title = "Rank or variant", kind = "link", min = 118, flex = 1,
        text = function(r) return r.name .. (r.selected and "  (selected)" or "") end },
      WCl.SPELL_COLUMNS[1],
      { key = "id", title = "Spell ID", width = 80, align = "RIGHT", text = function(r) return tostring(r.id) end },
    },
    link = function(r) return { kind = "spell", id = a.id, variant = tostring(r.id) } end,
    spellOf = function(r) return r.id end }
  local teachers, loading = CD().abilityTeachers(m.id)
  sections[#sections + 1] = { kind = "list", title = "Training", rows = teachers, loading = loading,
    empty = loading and "Looking up trainers..." or "No trainer listed for this spell.",
    columns = { WCl.TRAINER_COLUMNS[1], WCl.SPELL_COLUMNS[8] },
    link = function(r) return { kind = "creature", id = r.id } end }
  return { title = f.name or a.name, tag = "Spell", icon = m.icon, sub = concat(sub, " · "),
    facts = lines, sections = sections }
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register) and isTable(CD())) then return false end
  registerClass()
  Wk.register("spell", { section = "classes",
    title = function(id) local a = CD().ability(id) return a and a.name or "Spell" end,
    build = WCl.abilityModel })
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
