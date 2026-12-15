-- tests/lua/wikiclass_test.lua: the Compendium's class and race pages and the Classes and races landing (WikiClass.lua,
-- WikiClassData.lua, ticket M1-049, notes/wiki-class.md) through the stand-in client, the whole addon in .toc order with
-- every Kobold DB part loaded (the Compendium part too, then without it).
--   luajit tests/lua/wikiclass_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. Both files are logic: no game call in either.
--   2. The 9 classes and the 10 playable races against the prototype's data (tests/lua/wikiclass_expect.lua, made by
--      tools/wikiclass_expect.py): trainers, lessons, spells, talents, trees, class quests and items per class; side,
--      classes, starting zone and racial traits per race. A race or class not playable in Forever is refused ("Not in
--      the database"). Shamans have no Dual Wield (the owner's ruling; the part ships no such row); warriors do.
--   3. The page models: the landing (Classes | Races, the pickers), the class page's six tabs in the header (Overview with
--      the info box, Spells grouped by level band, Talents as a grid and a list, Trainers grouped by side with a
--      trainer's lessons, Quests, Items), the race page (Racial traits, Classes, Other races, the info box), links of
--      every kind (class, race, creature, quest, item, place).
--   4. The window: the page opens at once, the class quests and items fill in slices (Wiki.wait), the tab and the
--      scroll are kept over the refreshes and over back / forward; leaving the page stops its work.
--   5. The game's own spell tooltip on a spell row and a talent cell (SetOwner, SetSpellByID), hidden on leave; the
--      spell's text from the game (Wiki.spellFacts) in the "What it does" columns.
--   6. Without the Compendium part: the pages say so, nothing breaks.
--   7. Memory and time of the scan; the lists let go after leaving.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local EXPECT = dofile(here .. "wikiclass_expect.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say(("wikiclass_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
for _, name in ipairs({ "WikiClass.lua", "WikiClassData.lua" }) do
  local h = assert(io.open(ADDON .. "/" .. name, "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_TooltipInfo",
    "C_Item", "C_Spell", "GetItemInfo", "GetSpellInfo", "GetSpellDescription", "UnitFactionGroup", "debugprofilestop",
    "SetScript", "SetSpellByID" }) do
    ok(not code:find(g, 1, true), name .. " makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), name .. ": no goto, no bit")
end

-- the addon with every Kobold DB part and the Compendium part (a part mid-rebuild: wait and retry)
local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
local function loadDb(withCompendium)
  local loadedDb, why
  for attempt = 1, 6 do
    loadedDb, why = client.kdb.load(true)
    if loadedDb and withCompendium then loadedDb, why = client.kdb.part("KoboldDB_Compendium") end
    if loadedDb then break end
    say("wikiclass_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
    local t = os.clock() + 10
    while os.clock() < t do end
  end
  return loadedDb, why
end
local loadedDb, why = loadDb(true)
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end

-- the game's spell names, texts and tooltip: stand-ins (the prototype's names; a text "Does <name>." for a few)
local NAMES = EXPECT.names
local TEXTS = {}
_G.C_Spell = {
  GetSpellName = function(id) return NAMES[id] end,
  GetSpellDescription = function(id) return TEXTS[id] end,
  GetSpellSubtext = function(id) return NAMES[id] and "Racial Passive" or nil end,
}
_G.GetSpellBaseCooldown = function(id) return id == 12042 and 180000 or 0 end
_G.GetSpellPowerCost = function() return { { type = 0, cost = 25 } } end
local tipLog = {}
local function newTooltip()
  local T = { shown = false, lines = {} }
  function T:SetOwner(owner, anchor) tipLog[#tipLog + 1] = "owner" self.owner = owner self.lines = {} end
  function T:SetSpellByID(id) tipLog[#tipLog + 1] = "spell " .. tostring(id) self.spell = id end
  function T:SetItemByID(id) tipLog[#tipLog + 1] = "item " .. tostring(id) self.item = id end
  function T:AddLine(t) self.lines[#self.lines + 1] = t end
  function T:Show() self.shown = true end
  function T:Hide() self.shown = false tipLog[#tipLog + 1] = "hide" end
  function T:IsShown() return self.shown end
  return T
end

client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
_G.GameTooltip = newTooltip()
local NS = _G.KoboldsCandleNS
local Wiki, WP, Comp, WCl, CD = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiClass, NS.WikiClassData
if not ok(type(WCl) == "table" and type(CD) == "table", "WikiClass and WikiClassData exist") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end
ok(Wiki.registered("class") and Wiki.registered("race") and Wiki.registered("classes"), "the three page kinds are registered")
eq(Wiki.registered("class").section, "classes", "a class page is in Classes and races")
eq(Wiki.registered("race").section, "classes", "a race page is in Classes and races")

-- helpers ------------------------------------------------------------------------------------------------------------
local function normal(m, tab, picks) return Wiki.normalise(m, nil, { tab = tab, picks = picks or {} }) end
local function sectionsBy(m)
  local by, titles = {}, {}
  for _, s in ipairs(m.sections or {}) do
    titles[#titles + 1] = s.title or "-"
    if s.title and not by[s.title] then by[s.title] = s end
  end
  return by, titles
end
local function cell(col, row)
  if type(col.text) == "function" then return col.text(row) end
  if type(col.value) == "function" then return col.value(row) end
  return row[col.key]
end
local function infoRow(m, group, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.title == group then for _, r in ipairs(g.rows) do if r.label == label then return r end end end
  end
  return nil
end
local function firstList(m)
  for _, s in ipairs(m.sections) do if s.kind == "list" then return s end end
end
local function set(list) local s = {} for _, v in ipairs(list or {}) do s[v] = true end return s end
local function sameSet(a, b)
  local A, B = set(a), set(b)
  for k in pairs(A) do if not B[k] then return false, k end end
  for k in pairs(B) do if not A[k] then return false, k end end
  return true
end
-- a class's trainers as the parts' own rows give them, read here apart from WikiClassData (fifth round of Kobold DB,
-- 2026-12-13): every Crafts trainer row of kind "class", not hidden, whose Quests-part record's title begins with the
-- class's name. Snapshot 13f: Warrior 32, Paladin 13, Hunter 33, Rogue 25, Priest 30, Shaman 14, Mage 25, Warlock 21,
-- Druid 20 (the prototype counted fewer: 20, 9, 21, 18, 22, 10, 19, 9, 14; the part's flight masters and trainers
-- added titles since). The class trainers the Quests part lacks (the original game's "World ... Trainer" stand-ins,
-- no place) are not class trainers on the page.
local AT_LEAST = { [1] = 32, [2] = 13, [3] = 33, [4] = 25, [5] = 30, [7] = 14, [8] = 25, [9] = 21, [11] = 20 }
local partTrainersMemo
local function partTrainers(cid, name)
  if not partTrainersMemo then
    partTrainersMemo = {}
    local K = rawget(_G, "KoboldDB")
    local Cr, Qp = K and K.part("Crafts"), K and K.part("Quests")
    local Cp = K and K.part("Compendium")
    for _, n in ipairs(Cr and Cr.trainerIds() or {}) do
      local tr = Cr.trainer(n)
      local q = Qp and Qp.npc(n)
      local title = q and q.title or nil
      local hid = Cp and Cp.hidden("creature", n)
      if tr and tr.kind == "class" and not hid and type(title) == "string" then
        partTrainersMemo[#partTrainersMemo + 1] = { id = n, title = title }
      end
    end
  end
  local c = 0
  for _, r in ipairs(partTrainersMemo) do if r.title:sub(1, #name) == name then c = c + 1 end end
  return c
end
local function scanAll()
  local n = 0
  while CD.byClassStep() do n = n + 1 if n > 10000 then break end end
  return n
end

-- 2. the data against the prototype ---------------------------------------------------------------------------------
eq(#CD.classes(), 9, "9 classes")
eq(#CD.races(), 10, "10 playable races")
local t0 = os.clock()
local steps = scanAll()
local scanSecs = os.clock() - t0
ok(steps > 5, "the class quests and items are read in slices (" .. steps .. " slices)")
local scan = CD.byClass()
ok(scan.ready, "the scan finishes")
for _, e in ipairs(EXPECT.classes) do
  local c = CD.class(e.id)
  local tag = "class " .. e.id .. " (" .. e.name .. ")"
  if ok(c ~= nil, tag .. " is in the game's table") then
    eq(c.name, e.name, tag .. " name")
    eq(c.power, e.power, tag .. " resource")
    local nT = #CD.trainers(e.id)
    eq(nT, partTrainers(e.id, e.name), tag .. " trainers: what the parts' trainer rows give")
    ok(nT >= (AT_LEAST[e.id] or e.trainers), tag .. " trainers: at least " .. tostring(AT_LEAST[e.id] or e.trainers) .. " (" .. nT .. ")")
    eq(#CD.lessons(e.id), e.lessons, tag .. " lessons")
    eq(WCl.spellCount(e.id), e.spells, tag .. " different spells")
    eq(#CD.talents(e.id), e.talents, tag .. " talents")
    local names = {}
    for _, t in ipairs(CD.trees(e.id)) do names[#names + 1] = t.name end
    ok(sameSet(names, e.trees), tag .. " talent trees: " .. table.concat(names, ", "))
    -- the prototype counted every class quest and item; the pages leave out what is not in Forever and say how many
    eq(#scan.quests[e.id] + scan.left.quests[e.id], e.quests, tag .. " class quests, shown and left out")
    -- items: Kobold DB now packs its Items part without the left-out items (build/left_out.py, 2026-12-13), so fewer
    -- than the prototype's snapshot counted: loosely, 75 % or more of them
    local ni = #scan.items[e.id] + scan.left.items[e.id]
    ok(ni <= e.items and ni * 100 >= e.items * 75, tag .. " class items, near the prototype's: " .. ni .. " of " .. e.items)
    ok(scan.left.quests[e.id] > 0, tag .. " some class quests are left out (not in the game yet)")
    local w = {}
    for _, s in ipairs(CD.skills(e.id)) do if s.kind == "weapon" then w[#w + 1] = s.name end end
    local same, diff = sameSet(w, e.weapons)
    ok(same, tag .. " weapon skills as the prototype's (" .. tostring(diff) .. ")")
  end
end
-- the owner's ruling: shamans cannot dual wield (the part does not ship the row); warriors, hunters and rogues can
local function hasSkill(cid, name)
  for _, s in ipairs(CD.skills(cid)) do if s.name == name then return true end end
  return false
end
ok(not hasSkill(7, "Dual Wield"), "a shaman has no Dual Wield (owner's ruling)")
ok(hasSkill(1, "Dual Wield") and hasSkill(3, "Dual Wield") and hasSkill(4, "Dual Wield"), "warriors, hunters, rogues have Dual Wield")
ok(not (WCl.weapons(7) or ""):find("Dual Wield", 1, true), "the shaman page's Weapons row names no Dual Wield")
ok((WCl.weapons(1) or ""):find("Dual Wield", 1, true) ~= nil, "the warrior page's Weapons row names Dual Wield")
ok(CD.class(6) == nil and CD.class(10) == nil, "classes 6 and 10 (not in Forever) are not in the table")

local playable, refused = 0, 0
for _, e in ipairs(EXPECT.races) do
  local r = CD.race(e.id)
  local tag = "race " .. e.id .. " (" .. e.name .. ")"
  if e.playable then
    playable = playable + 1
    if ok(r ~= nil, tag .. " is playable") then
      eq(r.name, e.name, tag .. " name")
      eq(r.side, e.side, tag .. " side")
      eq(r.starting_level, e.level, tag .. " starting level")
      ok(sameSet(r.classes, e.classes), tag .. " classes")
      local zs = {}
      for _, z in ipairs(CD.starts(e.id)) do zs[#zs + 1] = z.name end
      ok(sameSet(zs, e.start), tag .. " starting zone: " .. table.concat(zs, ", ") .. " (prototype: " .. table.concat(e.start, ", ") .. ")")
      local tn = {}
      for _, t in ipairs(WCl.traitRows(e.id)) do tn[#tn + 1] = t.name end
      local same, diff = sameSet(tn, e.traits)
      ok(same, tag .. " racial traits (" .. tostring(diff) .. ")")
    end
  else
    if r == nil then refused = refused + 1 end
    local m = normal(WCl.raceModel(e.id))
    if m.title ~= WCl.NOT_IN then ok(false, tag .. ": a race not playable in Forever is refused") end
  end
end
eq(playable, 10, "the prototype's 10 playable races")
eq(refused, #EXPECT.races - 10, "every race that is not playable is refused")

-- 3. the page models -------------------------------------------------------------------------------------------------
-- the landing
local L = normal(WCl.landing(nil, {}))
eq(L.title, "Classes and races", "the landing's title")
eq(L.sub, "9 classes, 10 playable races", "the landing's sub line")
eq(L.sections[1].picker and L.sections[1].picker.selected, "classes", "the landing opens on Classes")
local lc = firstList(L)
eq(lc and #lc.rows, 9, "nine class rows")
eq(lc and lc.link(lc.rows[1]).kind, "class", "a class row opens its class")
local mage
for _, r in ipairs(lc and lc.rows or {}) do if r.id == 8 then mage = r end end
local ccols = {}
for _, c in ipairs(lc.columns) do ccols[c.key] = c end
eq(cell(ccols.talents, mage), 49, "the Mage row's talents")
eq(cell(ccols.spells, mage), 40, "the Mage row's spells")
eq(cell(ccols.lessons, mage), 164, "the Mage row's lessons")
local mageTrainers = partTrainers(8, "Mage")
ok(mageTrainers >= AT_LEAST[8], "the parts give the Mage at least " .. AT_LEAST[8] .. " trainers (" .. mageTrainers .. ")")
eq(cell(ccols.trainers, mage), mageTrainers, "the Mage row's trainers")
local Lr = normal(WCl.landing(nil, { pow = "rage" }))
eq(#firstList(Lr).rows, 1, "the Resource picker: Rage leaves the warrior")
local LR = normal(WCl.landing("races", {}))
local rl = firstList(LR)
ok(rl and rl.groups and #rl.groups == 2, "the races view: two groups (Horde, Alliance; no race of neither side)")
eq(rl.groups[1].title, "Horde", "Horde first")
eq(#rl.groups[1].rows + #rl.groups[2].rows, 10, "ten races")
local rcols = {}
for _, c in ipairs(rl.columns) do rcols[c.key] = c end
local undead
for _, r in ipairs(rl.rows) do if r.id == 5 then undead = r end end
eq(cell(rcols.start, undead), "~ Tirisfal Glades", "Undead start in Tirisfal Glades (~ the original game's)")
eq(cell(rcols.classes, undead), "Warrior, Paladin, Rogue, Priest, Mage, Warlock", "Undead classes")
local LRa = normal(WCl.landing("races", { side = "A" }))
eq(#firstList(LRa).rows, 5, "the Side picker: Alliance, five races")

-- the class page: Mage
local M = normal(WCl.classModel(8, "over", {}), nil, nil)
M = normal(WCl.classModel(8, "over", {}), "over")
eq(M.title, "Mage", "the Mage page's title")
eq(M.tag, "Class", "its tag")
eq(M.sub, "Resource mana \194\183 40 spells in 164 lessons \194\183 49 talents in 3 trees \194\183 " .. mageTrainers .. " trainers", "its sub line (the prototype's wording; the parts' count)")
eq(M.tabsAt, "head", "the tabs are in the header (classes_1.png)")
local labels = {}
for _, t in ipairs(M.tabs) do labels[#labels + 1] = t.label end
eq(table.concat(labels, ","), "Overview,Spells,Talents,Trainers,Quests,Items", "the six tabs")
eq(M.tab, "over", "Overview first")
local by = sectionsBy(M)
ok(M.sections[1].kind == "text" and M.sections[1].text:find("^The Mage is one of the 9 classes in the database. Its trainers teach 40 spells in 164 lessons, from level 4 to 60; its 49 talents fill 3 trees%.") ~= nil,
  "the Overview's lead is the prototype's: " .. tostring(M.sections[1].text))
local sp = by["Spells its trainers teach"]
ok(sp and #sp.rows == 40, "Spells its trainers teach: 40 spells (" .. tostring(sp and #sp.rows) .. ")")
ok(sp and sp.rows[1].name == "Conjure Water" or sp.rows[1].name == "Frostbolt", "the first spell is taught at level 4 (" .. tostring(sp and sp.rows[1].name) .. ")")
ok(sp and sp.spellOf ~= nil and sp.spellOf(sp.rows[1]) == sp.rows[1].spell, "a spell row's tooltip is the game's own spell")
eq(infoRow(M, "The class", "Resource").value, "Mana", "info box: Resource")
eq(infoRow(M, "The class", "Talent trees").value, "Arcane, Fire, Frost", "info box: Talent trees")
-- review fix 1: each race is a link to its race page (one row each: an info box row holds one link)
do
  local names, links = {}, 0
  for _, g in ipairs(M.infobox.groups) do
    for _, r in ipairs(g.rows) do
      if r.label == "Races" then
        names[#names + 1] = r.value
        if r.link and r.link.kind == "race" and CD.race(r.link.id) and CD.race(r.link.id).name == r.value then links = links + 1 end
      end
    end
  end
  eq(table.concat(names, ", "), "Human, Orc, Undead, Gnome, Troll, High Order Skyborne", "info box: Races")
  eq(links, 6, "info box: every race is a link to its race page")
end
-- Trainers, Class quests, Class items link to the page's own tab (the prototype's setA('cl_tab', ...)): the shared
-- seam (Wiki.linkOf keeps a tab, WikiPage's click opens Wiki.open(kind, id, variant, tab)) exists now
eq(WCl.tabLinks(), true, "Wiki.linkOf keeps a tab: the tab links are given")
do
  local want = { Trainers = "trainers", ["Class quests"] = "quests", ["Class items"] = "items" }
  local tabKeys = {}
  for _, t in ipairs(M.tabs) do tabKeys[t.key] = true end
  local got = 0
  for _, g in ipairs(M.infobox.groups) do        -- the normalised model: the tab survives Wiki.normalise
    for _, r in ipairs(g.rows) do
      local w = want[r.label]
      if w and r.link and r.link.kind == "class" and r.link.id == 8 and r.link.tab == w and tabKeys[w] then got = got + 1 end
    end
  end
  eq(got, 3, "Trainers, Class quests, Class items link to their own tabs (normalised, each a tab of the page)")
end
eq(infoRow(M, "Learning", "Class quests").value, tostring(#scan.quests[8]), "info box: Class quests (those in Forever)")
eq(infoRow(M, "Learning", "Class items").value, tostring(#scan.items[8]), "info box: Class items (those in Forever)")
eq(infoRow(M, "Ids", "Client name").value, "MAGE", "info box: Client name")
ok((infoRow(M, "The class", "Weapons").value or ""):find("Wands", 1, true) ~= nil, "info box: Weapons names Wands")
-- review fix 4: Armour taught from the skill line ids, the same with the client's names in another language
do
  local english = {}
  for _, e in ipairs(EXPECT.classes) do english[e.id] = WCl.armour(e.id) end
  eq(english[1], "Plate Mail at level 40", "Armour taught: warrior")
  eq(english[2], "Plate Mail at level 40", "Armour taught: paladin")
  eq(english[3], "Mail at level 40", "Armour taught: hunter")
  eq(english[7], "Mail at level 40", "Armour taught: shaman")
  eq(english[8], nil, "Armour taught: mage, none")
  local realName = Wiki.spellNameOf
  Wiki.spellNameOf = function(id) local n = realName(id) return n and ("Zauber " .. n) or nil end
  for _, e in ipairs(EXPECT.classes) do
    eq(WCl.armour(e.id), english[e.id], "Armour taught does not hang on the client's language (" .. e.name .. ")")
  end
  Wiki.spellNameOf = realName
end
-- review fix 3: a column whose cell can say "no data yet" is wide enough for it (the other pages' 70)
do
  local narrow = {}
  for _, set in ipairs({ { "spells", WCl.SPELL_COLUMNS }, { "teach", WCl.TEACH_COLUMNS }, { "quests", WCl.QUEST_COLUMNS },
    { "trainers", WCl.TRAINER_COLUMNS }, { "over", WCl.OVER_COLUMNS }, { "talents", WCl.TALENT_COLUMNS } }) do
    for _, c in ipairs(set[2]) do
      if type(c.text) == "function" and tonumber(c.width) then
        local okT, t = pcall(c.text, { spell = 999999999 })
        if okT and t == Wiki.noData() and c.width < WCl.ND_W then narrow[#narrow + 1] = set[1] .. "." .. c.key .. " " .. c.width end
      end
    end
  end
  eq(table.concat(narrow, ", "), "", "no fixed column narrower than \"no data yet\" needs")
end
-- review fix 6: the school from the Compendium part when it offers one; "no data yet" while it does not
do
  local sc
  for _, c in ipairs(WCl.SPELL_COLUMNS) do if c.key == "school" then sc = c end end
  local C = CD.part("Compendium")
  local realSchool = rawget(C, "spellSchool")
  -- the shipped part (fourth round): spellSchool of a spell a trainer teaches; Frostbolt 116 is Frost (mask 16)
  ok(type(realSchool) == "function", "School: the part ships spellSchool")
  eq(realSchool and realSchool(116), 16, "School: the part's Frostbolt 116 is mask 16")
  eq(cell(sc, { spell = 116 }), "Frost", "School: Frostbolt reads Frost from the shipped part")
  -- every mage lesson the part has a school for shows it in words
  local shown, asked = 0, 0
  for _, l in ipairs(CD.lessons(8)) do
    if realSchool(l.spell) then asked = asked + 1 if cell(sc, l) ~= Wiki.noData() then shown = shown + 1 end end
  end
  ok(asked > 0 and shown == asked, "School: every mage lesson with a school shows it (" .. shown .. " of " .. asked .. ")")
  rawset(C, "spellSchool", function(id) if id == 133 then return 4 elseif id == 1 then return 20 end return nil end)
  eq(cell(sc, { spell = 133 }), "Fire", "School: read from the part's spellSchool (mask 4)")
  eq(WCl.school(1), "Fire and Frost", "School: two bits")
  eq(cell(sc, { spell = 2 }), Wiki.noData(), "School: a spell the part has none for")
  rawset(C, "spellSchool", nil)
  eq(cell(sc, { spell = 116 }), Wiki.noData(), "School: without the call, no data yet")
  rawset(C, "spellSchool", function() error("broken") end)
  eq(cell(sc, { spell = 116 }), Wiki.noData(), "School: a failing call is caught, no data yet")
  rawset(C, "spellSchool", realSchool)
end
-- Spells tab
local S = normal(WCl.classModel(8, "spells", {}), nil, { tab = "spells", picks = {} })
S = Wiki.normalise(WCl.classModel(8, "spells", {}), nil, { tab = "spells", picks = {} })
local sl = firstList(S)
ok(sl and sl.groups and #sl.groups == 7, "Spells: grouped by level band (" .. tostring(sl and sl.groups and #sl.groups) .. " groups)")
eq(sl and #sl.rows, 164, "Spells: every lesson")
eq(sl and sl.picker and #sl.picker.options, 4, "Spells: the level picker")
local S2 = Wiki.normalise(WCl.classModel(8, "spells", { band = "41-60" }), nil, { tab = "spells", picks = { band = "41-60" } })
local sl2 = firstList(S2)
ok(sl2 and #sl2.rows < 164 and #sl2.rows > 0, "Spells: the 41 to 60 band filters (" .. tostring(sl2 and #sl2.rows) .. ")")
for _, r in ipairs(sl2 and sl2.rows or {}) do if not (r.level and r.level >= 41) then ok(false, "a lesson outside the band") break end end
local scols = {}
for _, c in ipairs(sl.columns) do scols[c.key] = c end
eq(cell(scols.cost, sl.rows[2]), "25 mana", "the cost is the game's number")
eq(cell(scols.cd, sl.rows[2]), "", "no cooldown: blank, as the prototype")
eq(sl.rows[1].mark ~= nil, true, "a lesson carries its source mark")
-- Talents tab
local T = Wiki.normalise(WCl.classModel(8, "talents", {}), nil, { tab = "talents", picks = {} })
local grid
for _, s in ipairs(T.sections) do if s.kind == "grid" then grid = s end end
ok(grid ~= nil, "Talents: a grid section")
eq(grid and #grid.cells, 16, "Talents: Arcane's 16 talents on the grid")
eq(grid and grid.picker and #grid.picker.options, 3, "Talents: a picker of the three trees")
eq(grid and grid.picker.options[1].label, "Arcane", "Arcane first (the game's tab order)")
eq(grid and grid.cells[1].badge, "2", "a cell's badge is its ranks")
ok(grid and grid.cells[1].spell ~= nil and grid.cells[1].icon and grid.cells[1].icon.spell == grid.cells[1].spell, "a cell's icon is its spell's")
local tl = firstList(T)
eq(tl and #tl.rows, 16, "Talents: the list of the tree")
-- review fix 5: a talent the client does not know: no game tooltip (it would be empty), our own name and ranks
do
  local t1 = tl.rows[1]
  local saved = NAMES[t1.spell]
  NAMES[t1.spell] = nil
  local Tu = Wiki.normalise(WCl.classModel(8, "talents", {}), nil, { tab = "talents", picks = {} })
  local gu
  for _, s in ipairs(Tu.sections) do if s.kind == "grid" then gu = s end end
  local c1
  for _, c in ipairs(gu.cells) do if c.x == t1.x and c.y == t1.y then c1 = c end end
  ok(c1 and c1.spell == nil, "an unknown talent's cell asks for no game tooltip")
  eq(c1 and c1.tip, t1.name .. ", " .. t1.max_rank .. (t1.max_rank == 1 and " rank" or " ranks"), "its own tooltip: name and ranks")
  local lu = firstList(Tu)
  eq(lu.spellOf(t1), nil, "its list row asks for no game tooltip")
  local lines = lu.tip(t1)
  eq(lines and lines[1], c1 and c1.tip, "its list row's own tooltip: name and ranks")
  NAMES[t1.spell] = saved
  eq(firstList(Wiki.normalise(WCl.classModel(8, "talents", {}), nil, { tab = "talents", picks = {} })).tip(t1), nil,
    "a known talent: the game's tooltip only")
end
local T2 = Wiki.normalise(WCl.classModel(8, "talents", { tree = 41 }), nil, { tab = "talents", picks = { tree = 41 } })
local fire = firstList(T2)
ok(fire and fire.rows[1].treeName == "Fire", "the tree picker: Fire")
-- Trainers tab
local R = Wiki.normalise(WCl.classModel(8, "trainers", {}), nil, { tab = "trainers", picks = {} })
local trl = firstList(R)
ok(trl and trl.groups and #trl.groups >= 2, "Trainers: grouped by side")
eq(trl and #trl.rows, mageTrainers, "Trainers: the parts' Mage trainers")
local tr1 = trl.rows[1]
eq(trl.link(tr1).kind, "creature", "a trainer row opens the creature page")
local pk = trl.link(tr1, "lessons")
ok(pk and pk.pick == "trn" and pk.key == tr1.id, "\"lessons\" is a choice of the page")
local R2 = Wiki.normalise(WCl.classModel(8, "trainers", { trn = tr1.id }), nil, { tab = "trainers", picks = { trn = tr1.id } })
local _, rt = sectionsBy(R2)
ok(rt[2] and rt[2]:find("^What ") ~= nil and rt[2]:find(" teaches$") ~= nil, "the chosen trainer's lessons: " .. tostring(rt[2]))
-- Quests and Items tabs
local Q = Wiki.normalise(WCl.classModel(8, "quests", {}), nil, { tab = "quests", picks = {} })
local ql = firstList(Q)
eq(ql and #ql.rows, #scan.quests[8], "Quests: the mage quests in Forever")
ok(ql and ql.note:find(scan.left.quests[8] .. " more are marked not in the game yet", 1, true) ~= nil, "Quests: the note says how many are left out")
eq(ql and ql.link(ql.rows[1]).kind, "quest", "a quest row opens the quest page")
-- a quest with no zone shows its quest log category, quieter (the prototype's "Paladin"; review: Consecrated Letter 3101)
local palQ
for _, r in ipairs(WCl.questRows(2)) do if r.id == 3101 then palQ = r end end
ok(palQ and palQ.zone == "Paladin" and palQ.category == true, "a class quest with no zone: its quest log category (" .. tostring(palQ and palQ.zone) .. ")")
-- review fix 2: same-named class quests are told apart (The Symbol of Life 1789 and 1790, both Alliance)
do
  local n1789, n1790
  for _, r in ipairs(WCl.questRows(2)) do
    if r.id == 1789 then n1789 = r.name elseif r.id == 1790 then n1790 = r.name end
  end
  ok(n1789 and n1790 and n1789 ~= n1790 and n1789:find("^The Symbol of Life %(") ~= nil,
    "The Symbol of Life told apart: " .. tostring(n1789) .. " / " .. tostring(n1790))
  local collide = {}
  for _, e in ipairs(EXPECT.classes) do
    local seen = {}
    for _, r in ipairs(WCl.questRows(e.id)) do
      if seen[r.name] then collide[#collide + 1] = e.name .. ": " .. r.name end
      seen[r.name] = true
    end
  end
  eq(#collide, 0, "no two quests of a class page read alike (" .. tostring(collide[1]) .. ")")
end
local I = Wiki.normalise(WCl.classModel(8, "items", {}), nil, { tab = "items", picks = {} })
local il = firstList(I)
eq(il and #il.rows, #scan.items[8], "Items: the mage items in Forever")
eq(il and il.link(il.rows[1]).kind, "item", "an item row opens the item page")
eq(il and il.itemOf(il.rows[1]), il.rows[1].id, "an item row's tooltip is the game's own item")
-- every class builds every tab without error
for _, e in ipairs(EXPECT.classes) do
  for _, t in ipairs(WCl.TABS) do
    local okB, m = pcall(function() return Wiki.normalise(WCl.classModel(e.id, t[1], {}), nil, { tab = t[1], picks = {} }) end)
    ok(okB and m and m.title == e.name, "class " .. e.id .. " tab " .. t[1] .. " builds")
  end
end
-- a class not in Forever
local B = normal(WCl.classModel(6, "over", {}))
eq(B.title, WCl.NOT_IN, "class 6: Not in the database")
local Bx = normal(WCl.classModel("Death Knight", "over", {}))
eq(Bx.title, WCl.NOT_IN, "a class by an unknown name: Not in the database")

-- the race page: Undead
local U = normal(WCl.raceModel(5))
eq(U.title, "Undead", "the Undead page's title")
eq(U.tag, "Race", "its tag")
eq(U.sub, "Horde \194\183 starts at level 1 \194\183 race id 5", "its sub line (the prototype's)")
eq(U.lead, "Undead is one of the 10 playable races (the game client's race and class table holds it), on the Horde side, starting at level 1.",
  "its lead (the prototype's)")
local ub, ut = sectionsBy(U)
eq(table.concat(ut, " | "), "Racial traits | Classes | Other races of the Horde", "the blocks in the prototype's order")
ok(ub["Racial traits"] and #ub["Racial traits"].rows == 4, "four racial traits (Touch of the Grave once) (" .. tostring(ub["Racial traits"] and #ub["Racial traits"].rows) .. ")")
ok(ub["Racial traits"].spellOf ~= nil, "a trait's tooltip is the game's own spell")
eq(#ub.Classes.rows, 6, "six classes")
eq(ub.Classes.link(ub.Classes.rows[1]).kind, "class", "a class opens its page")
eq(#ub["Other races of the Horde"].rows, 4, "four other Horde races")
eq(ub["Other races of the Horde"].link(ub["Other races of the Horde"].rows[1]).kind, "race", "another race opens its page")
local sz = infoRow(U, "The race", "Starting zone")
eq(sz and sz.value, "~ Tirisfal Glades", "info box: Starting zone")
ok(sz and sz.link and sz.link.kind == "place" and sz.link.id == 1420, "the starting zone links to its place page")
-- the capital: the part's raceCapital (fourth round), a link to its place page
do
  local C = CD.part("Compendium")
  local area = C.raceCapital and C.raceCapital(5)
  local an = area and C.area(area) and C.area(area).name
  local cr = infoRow(U, "The race", "Capital")
  eq(cr and cr.value, an, "info box: Capital is the part's (" .. tostring(an) .. ")")
  eq(an, "Undercity", "the Undead's capital is Undercity")
  local z = cr and cr.link and KoboldDB.zone(NS.WikiPlaceData.keyOf(cr.link.id))
  ok(cr and cr.link and cr.link.kind == "place" and z and z.name == "Undercity", "the capital links to its place page")
  for _, rid in ipairs({ 1, 2, 3, 4, 5, 6, 7, 8 }) do
    local a = C.raceCapital(rid)
    local row = infoRow(normal(WCl.raceModel(rid)), "The race", "Capital")
    ok(a == nil or (row and row.value == C.area(a).name and row.link ~= nil),
      "race " .. rid .. ": Capital " .. tostring(row and row.value) .. " linked")
  end
  eq(infoRow(normal(WCl.raceModel(95)), "The race", "Capital").value, nil, "a race with no capital line: no data yet")
  local real = rawget(C, "raceCapital")
  rawset(C, "raceCapital", nil)
  eq(infoRow(normal(WCl.raceModel(5)), "The race", "Capital").value, nil, "without raceCapital: Capital no data yet")
  rawset(C, "raceCapital", real)
end
eq(infoRow(U, "The race", "Side").value, "Horde", "info box: Side")
eq(infoRow(U, "Character", "Racial traits").value, "4", "info box: 4 racial traits")
local SK = normal(WCl.raceModel(95))
eq(infoRow(SK, "The race", "Starting zone").value, nil, "a race new in Forever has no starting zone (no data yet)")
local G = normal(WCl.raceModel(9))
eq(G.title, WCl.NOT_IN, "Goblin (not playable): Not in the database")
local G2 = normal(WCl.raceModel(999))
eq(G2.title, WCl.NOT_IN, "an unknown race: Not in the database")

-- 4. the window: slices, tabs kept, leaving --------------------------------------------------------------------------
CD.free()
WCl.freeRows()
Wiki.reset()
local function page() return Comp.built and Comp.built.page end
local function pumpAll(maxN)
  local n = 0
  for i = 1, maxN or 4000 do
    if not Wiki.work() then return n end
    WP.pump(page(), 0.3)
    n = n + 1
  end
  return n
end
ok(Comp.open("class", 8), "the Mage page opens in the window")
Wiki.setTab("quests")
local v = Comp.view.page
eq(v.title, "Mage", "it opens at once with its name")
ok((v.loading or 0) > 0, "the quests tab shows the quiet loading line while the quests are read (" .. tostring(v.loading) .. ")")
ok(Wiki.work() ~= nil, "the page has work waiting")
local pumps = pumpAll()
ok(pumps >= 1 and CD.byClass().ready, "the class quests fill in through the pump (" .. pumps .. " pumps)")
eq(Wiki.current().tab, "quests", "the tab is kept over the refreshes")
eq(Comp.view.page.loading, 0, "no loading line once read")
local p = page()
local listRec
for _, r in ipairs(p.view.sections) do if r.list then listRec = r end end
ok(listRec ~= nil, "the quest list is drawn")
p:ScrollTo(80)
local sc = p.scroll
Wiki.refresh()
eq(page().scroll, sc, "a refresh keeps the scroll")
-- back and forward keep the tab
Comp.open("race", 5)
eq(Comp.view.page.title, "Undead", "the race page opens")
Wiki.back()
eq(Wiki.current().tab, "quests", "back returns to the class page on its Quests tab")
Wiki.forward()
eq(Wiki.current().kind, "race", "forward to the race")
-- leaving during the scan: its work is not stepped any more; coming back resumes it
CD.free()
Comp.open("class", 1, nil, "items")
Wiki.setTab("items")
WP.pump(page(), 0.01)
local s1 = CD.byClass()
local pos = s1.pos
local stage = s1.stage
Comp.open("race", 2)
pumpAll()
ok(s1.pos == pos and s1.stage == stage, "the scan does not go on while another page is shown")
eq(Comp.view.page.title, "Orc", "the other page is shown, nothing late reached it")
Wiki.back()
pumpAll()
ok(CD.byClass().ready, "coming back finishes the scan")
eq(Wiki.current().tab, "items", "on the Items tab")
-- the info box's Trainers / Class quests / Class items: a click picks the page's own tab, in place
do
  Comp.open("class", 8)
  Wiki.setTab("over")
  pumpAll()
  local depth = #Wiki.history()
  local function boxBtn(label)
    for _, lr in ipairs(Comp.view.page.linkRows) do
      if lr.where == "box" and lr.label == label and lr.tab then return lr.button, lr.tab end
    end
  end
  local function curTab()
    for _, t in ipairs(Comp.view.page.tabs or {}) do if t.cur then return t.key or t.label end end
  end
  for label, key in pairs({ Trainers = "trainers", ["Class quests"] = "quests", ["Class items"] = "items" }) do
    Wiki.setTab("over")
    local b, t = boxBtn(label)
    ok(b ~= nil and t == key, "the info box's " .. label .. " is drawn as a link to the " .. key .. " tab")
    if b then b:Click() end
    pumpAll()
    eq(Wiki.current().kind .. ":" .. tostring(Wiki.current().id) .. ":" .. tostring(Wiki.current().tab),
      "class:8:" .. key, label .. "'s click picks its tab on the same page")
    eq(#Wiki.history(), depth, label .. ": no page pushed")
  end
  Wiki.setTab("over")
  local b = boxBtn("Trainers")
  if b then b:Click() end
  ok(Comp.view.page.tabs and curTab() ~= nil, "a tab is drawn chosen")
  Wiki.refresh()
  eq(Wiki.current().tab, "trainers", "a refresh keeps the tab the link picked")
  Comp.open("race", 5)
  Wiki.back()
  eq(Wiki.current().kind .. ":" .. tostring(Wiki.current().tab), "class:trainers", "back returns on the tab the link picked")
  Wiki.forward()
  eq(Wiki.current().kind, "race", "forward to the race")
  Wiki.back()
end
-- the talent grid drawn, the tree picker and a cell's choice
Comp.open("class", 8)
Wiki.setTab("talents")
p = page()
ok(p.view.grids and p.view.grids[1] and #p.view.grids[1].cells == 16, "the talent grid is drawn with 16 cells")
local cellRec = p.view.grids and p.view.grids[1] and p.view.grids[1].cells[1]
local btn = cellRec and cellRec.button
if btn and btn.scripts and btn.scripts.OnEnter then
  tipLog = {}
  btn.scripts.OnEnter(btn)
  ok(_G.GameTooltip.spell == cellRec.spell and _G.GameTooltip.shown, "a talent's hover: the game's own spell tooltip")
  btn.scripts.OnLeave(btn)
  ok(not _G.GameTooltip.shown, "hidden on leave")
  -- an unknown talent drawn: our own tooltip on hover, hidden on leave
  local saved = NAMES[cellRec.spell]
  NAMES[cellRec.spell] = nil
  Wiki.refresh()
  local ub = page().view.grids[1].cells[1].button
  tipLog = {}
  ub.scripts.OnEnter(ub)
  local asked = false
  for _, l in ipairs(tipLog) do if l:find("^spell ") then asked = true end end
  ok(not asked and _G.GameTooltip.shown and (_G.GameTooltip.lines[1] or ""):find(" rank", 1, true) ~= nil,
    "an unknown talent's hover: our name and ranks (" .. tostring(_G.GameTooltip.lines[1]) .. ")")
  ub.scripts.OnLeave(ub)
  ok(not _G.GameTooltip.shown, "our talent tooltip hidden on leave")
  NAMES[cellRec.spell] = saved
  Wiki.refresh()
  btn = page().view.grids[1].cells[1].button
  btn.scripts.OnClick(btn)
  ok((tonumber(Wiki.picks().tal) or 0) > 0, "a click chooses the talent (" .. tostring(Wiki.picks().tal) .. ")")
  ok(page().view.grids[1].cells[1].cur == true, "the chosen talent is marked")
else
  ok(false, "the grid cell has a button with scripts")
end
-- 5. a spell row's tooltip through the list
Wiki.setTab("over")
p = page()
local list
for _, r in ipairs(p.view.sections) do if r.title == "Spells its trainers teach" then list = r.list end end
if ok(list ~= nil, "the spell list is drawn") then
  local rowP = list.rowsP and list.rowsP[1] or nil
  local pr = { row = list.rows and list.rows[1], index = 1, b = {} }
  if not pr.row then
    for _, r in ipairs(list.view and list.view.rows or {}) do pr.row = r.row break end
  end
  tipLog = {}
  list:rowEnter({ row = pr.row or (firstList(Wiki.model()).rows[1]), index = 1, txt = {}, cutc = {}, b = {} }, {})
  local spellShown = false
  for _, l in ipairs(tipLog) do if l:find("^spell ") then spellShown = true end end
  ok(spellShown and _G.GameTooltip.shown, "a spell row's hover: SetOwner then SetSpellByID")
  list:rowLeave()
  ok(not _G.GameTooltip.shown, "the game's tooltip is hidden on leave")
end
-- the text column from the game: none of the stand-in's texts (the column is left out, the prototype's rule)
local Mo = Wiki.model()
local spl
for _, s in ipairs(Mo.sections) do if s.title == "Spells its trainers teach" then spl = s end end
ok(spl and #spl.columns == 4, "no spell text from the game: the text column is left out (the prototype's)")
TEXTS[10] = "Ice shards pelt the target area doing 41 Frost damage over 8 sec."
for _, r in ipairs(CD.lessons(8)) do TEXTS[r.spell] = TEXTS[r.spell] or ("Does " .. tostring(NAMES[r.spell]) .. ".") end
local Mt = normal(WCl.classModel(8, "over", {}), "over")
local spt = sectionsBy(Mt)["Spells its trainers teach"]
ok(spt and #spt.columns == 5, "with the game's text: the What it does column")
local tc
for _, c in ipairs(spt.columns) do if c.key == "text" then tc = c end end
local blizzard
for _, r in ipairs(spt.rows) do if r.name == "Blizzard" then blizzard = r end end
eq(blizzard and cell(tc, blizzard), "Ice shards pelt the target area doing 41 Frost damage over 8 sec.", "the text is the game's (numbers filled)")

-- 6. without the Compendium part ------------------------------------------------------------------------------------
local K = rawget(_G, "KoboldDB")
local saved = K.Compendium
local savedPart = K.parts and K.parts.Compendium
K.Compendium = nil
if K.parts then K.parts.Compendium = nil end
CD.free()
WCl.freeRows()
local N1 = normal(WCl.landing(nil, {}))
eq(N1.lead, WCl.MISSING, "no Compendium part: the landing says so")
local N2 = normal(WCl.classModel(8, "over", {}))
eq(N2.lead, WCl.MISSING, "no Compendium part: the class page says so")
local N3 = normal(WCl.raceModel(5))
eq(N3.lead, WCl.MISSING, "no Compendium part: the race page says so")
Wiki.reset()
ok(Comp.open("class", 8) and Comp.view.page.title ~= nil, "the page still opens in the window")
K.Compendium = saved
if K.parts then K.parts.Compendium = savedPart end
CD.free()

-- 7. memory and time -------------------------------------------------------------------------------------------------
CD.free()
collectgarbage() collectgarbage()
if jit and jit.flush then jit.flush() end
local m0 = collectgarbage("count")
t0 = os.clock()
scanAll()
local t1 = os.clock() - t0
collectgarbage() collectgarbage()
local kept = collectgarbage("count") - m0
say(("wikiclass_test: the scan of quests and items %.0f ms, %.0f KB kept; trainers and lessons of 9 classes read once"):format(t1 * 1000, kept))
ok(kept < 1024, "the scan keeps under 1 MB (" .. math.floor(kept) .. " KB)")
-- leaving the section lets the lists go
Wiki.reset()
Comp.open("class", 8)
Comp.open("creature", 113)
WCl.left(true)
ok(not CD.byClass().ready, "after leaving the section the lists are let go")

ok(#caughtLog == 0, "no error caught (" .. tostring(caughtLog[1]) .. ")")
finish()
