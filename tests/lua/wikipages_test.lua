-- tests/lua/wikipages_test.lua: the Compendium's creature and item pages (WikiCreature.lua, WikiItem.lua, ticket M1-039,
-- notes/wiki-pages.md) through the stand-in client, the whole addon in .toc order with every Kobold DB part loaded.
--   luajit tests/lua/wikipages_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
-- needs: kobold-db (every part built)
--
-- What it holds:
--   1. Both files are logic: no game call in either.
--   2. 12 creatures and 12 items (tests/lua/wikipages_expect.lua, made by tools/wikipages_expect.py from the HTML
--      prototype's data files) built at once (WD opts.now): the page model's title, level, kind, the blocks in the
--      prototype's order and on its terms (review of M1-039: one Drops block grouped by way, one line per item, 15
--      lines then "show all N drops"; Sells, Teaches, Quests hidden when empty; the gear page and the lockbox's
--      "What opening it gives"; the merge rule on made-up lines), the drop / sell / vendor / quest lines with their rate,
--      price and source mark against the prototype's (loose: the prototype's snapshot is older than Kobold DB today;
--      the documented differences of notes/wikidata.md: the prototype's "n 120" is WikiData's C), the info box's
--      counts, the worth of an item, links of every name.
--   3. Data that fills in slices: the page opens at once with loading lines; the pump fills it in several refreshes;
--      the page's scroll, a list's sort and "show all" are kept over the refreshes; leaving the page cancels its work
--      (WD.cancel) and nothing late reaches the next page; coming back gathers anew.
--   4. A hidden thing (WikiData.hidden / KoboldDB.hidden): "Not known to be in WoW Forever" and nothing else.
--   5. The item's own tooltip in the info box, an uncached item first ("Retrieving item information"), then the lines.
--   6. The creature's figure: asked once, gone when the game drew none.
--   7. The section pages (NPCs and monsters, Items and gear) fill in slices; search results open the pages.
--   8. Memory and time of a page and of each list (reported; a page must not build a whole index).
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local EXPECT = dofile(here .. "wikipages_expect.lua")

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
  say(("wikipages_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
for _, name in ipairs({ "WikiCreature.lua", "WikiItem.lua" }) do
  local h = assert(io.open(ADDON .. "/" .. name, "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_TooltipInfo",
    "C_Item", "C_Spell", "GetItemInfo", "GetSpellInfo", "UnitFactionGroup", "debugprofilestop", "SetScript" }) do
    ok(not code:find(g, 1, true), name .. " makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), name .. ": no goto, no bit")
end

-- the addon with every Kobold DB part (a part mid-rebuild: wait and retry)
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
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("wikipages_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Wiki, WP, Comp, WD, WC, WI = NS.Wiki, NS.WikiPage, NS.Compendium, NS.WikiData, NS.WikiCreature, NS.WikiItem
if not ok(type(WC) == "table" and type(WI) == "table" and type(WD) == "table", "WikiCreature, WikiItem and WikiData exist") then finish() end
local caughtLog = {}
do
  local real = NS.caught
  NS.caught = function(where, e) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(e) return real(where, e) end
end
ok(Wiki.registered("creature") and Wiki.registered("item") and Wiki.registered("creatures") and Wiki.registered("items"),
  "the four page kinds are registered")
eq(Wiki.registered("creature").section, "creatures", "a creature page is in NPCs and monsters")
eq(Wiki.registered("item").section, "items", "an item page is in Items and gear")

-- helpers ------------------------------------------------------------------------------------------------------------
local function sectionsOf(m)
  local out, by = {}, {}
  for _, s in ipairs(m.sections or {}) do
    out[#out + 1] = s.title or "-"
    if s.title and not by[s.title] then by[s.title] = s end
  end
  return out, by
end
local function cell(col, row)
  if type(col.text) == "function" then return col.text(row) end
  if type(col.value) == "function" then return col.value(row) end
  return row[col.key]
end
local function colOf(s, key) for _, c in ipairs(s.columns or {}) do if c.key == key then return c end end end
local function rowsBy(s, key)
  local by = {}
  for _, r in ipairs(s.rows or {}) do
    local k = key(r)
    if k ~= nil and by[k] == nil then by[k] = r end
  end
  return by
end
local function infoRow(m, group, label)
  for _, g in ipairs(m.infobox and m.infobox.groups or {}) do
    if g.title == group then
      for _, r in ipairs(g.rows) do if r.label == label then return r end end
    end
  end
  return nil
end
local function close(a, b)
  if a == nil or b == nil then return a == b end
  return math.abs(a - b) < 0.011
end
-- every row of a key (WikiData keeps one line per source, so an item can stand on several lines: the counted one,
-- the original game's; the prototype showed one of them)
local function rowsAll(s, key)
  local by = {}
  for _, r in ipairs(s and s.rows or {}) do
    local k = key(r)
    if k ~= nil then by[k] = by[k] or {} table.insert(by[k], r) end
  end
  return by
end
-- the line of those rows that matches the prototype's (rate and mark): -> found, rate ok, mark ok. A line counted in
-- WoW Forever (C) that the prototype's older snapshot did not have beats its line by the merge rule (notes/wiki-pages.md:
-- Stonetusk Boar's skinning, counted under the skinning spells): it counts as matching.
local function matchLine(list, x)
  if not list then return false, false, false end
  local rate, marked = false, false
  for _, r in ipairs(list) do
    if r.mark == "C" and x.mark ~= "C" then return true, true, true end
    if close(r.chance, x.chance) and r.mark == x.mark then return true, true, true end
    if close(r.chance, x.chance) then rate = true end
    if r.mark == x.mark then marked = true end
  end
  return true, rate, marked
end
-- a loose sample: at least 80 % of the prototype's lines are on the page
local function most(found, total) return total == 0 or found * 5 >= total * 4 end

-- the prototype's creature blocks, in order (creatures.js page()): which may show, and which always does
local CREATURE_ORDER = { "Abilities", "Drops", "Quests", "Sells", "Teaches", "Where it stands", "Dialogue" }
local GROUP_OF = { kill = "When killed", skin = "Skinning", pick = "Pickpocket" }
-- the titles of a model's sections are a sub-sequence of the order, each at most once (review must-fix 2 and 3)
local function inOrder(titles, order)
  local at, seen = 1, {}
  for _, t in ipairs(titles) do
    if seen[t] then return false, t .. " twice" end
    seen[t] = true
    local found = false
    while at <= #order do
      if order[at] == t then found = true break end
      at = at + 1
    end
    if not found then return false, t .. " out of order or not the prototype's" end
  end
  return true
end
local function groupRows(s, title)
  for _, g in ipairs(s and s.groups or {}) do if g.title == title then return g.rows end end
  return nil
end
-- every key at most once in a list (must-fix 1: one line per item)
local function oneEach(rows, key)
  local seen, dup = {}, nil
  for _, r in ipairs(rows or {}) do
    local k = key(r)
    if seen[k] then dup = k end
    seen[k] = true
  end
  return dup == nil, dup
end

-- 2. creatures against the prototype's data ------------------------------------------------------------------------
local function creatureModel(id, side, opts)
  local f = WD.creature(id, { now = true, side = side or "A" })
  local raw = WC.model(f, WC.extra(f), opts)
  return Wiki.normalise(raw), f, raw
end
local seenKinds = {}
for _, e in ipairs(EXPECT.creatures) do
  local m, f, rawM = creatureModel(e.id, e.side == "H" and "H" or "A", { all = true })
  local tag = "creature " .. e.id .. " (" .. e.why .. ")"
  eq(m.title, e.name, tag .. ": title")
  seenKinds[m.tag or "?"] = true
  if e.minLevel then
    local lv = Wiki.levels(e.minLevel, e.maxLevel)
    ok(m.sub and m.sub:find("Level " .. lv, 1, true), tag .. ": the sub line says the level (" .. tostring(m.sub) .. ")")
    ok(m.lead and m.lead:find("level " .. lv, 1, true), tag .. ": the lead says the level (" .. tostring(m.lead) .. ")")
  end
  if e.title then ok(m.sub and m.sub:find(e.title, 1, true), tag .. ": the sub line has the title") end
  -- the blocks: the prototype's order, each once; which show (must-fix 2 and 3)
  local order, by = sectionsOf(m)
  local good, why = inOrder(order, CREATURE_ORDER)
  ok(good, tag .. ": blocks in the prototype's order (" .. table.concat(order, ", ") .. "): " .. tostring(why))
  local _, nd = WC.dropGroups(f.drops)
  local monsterish = rawM.monsterish == true
  ok(by["Where it stands"] ~= nil, tag .. ": Where it stands is always shown")
  eq(by.Drops ~= nil, monsterish or nd > 0, tag .. ": Drops shown exactly for a monster or with drops")
  ok(by.Abilities == nil or monsterish or #by.Abilities.rows > 0, tag .. ": Abilities only for a monster or with casts")
  if monsterish then ok(by.Abilities ~= nil, tag .. ": a monster has Abilities") end
  eq(by.Sells ~= nil, #(f.sells or {}) > 0, tag .. ": Sells only when it sells something")
  eq(by.Teaches ~= nil, #(f.teaches or {}) > 0, tag .. ": Teaches only when it teaches something")
  eq(by.Quests ~= nil, #(f.quests or {}) > 0, tag .. ": Quests only with quests")
  for _, gone in ipairs({ "Skinning", "Pickpocketing", "Gathering", "Mining", "Herb gathering" }) do
    ok(by[gone] == nil, tag .. ": no " .. gone .. " block of its own (one Drops block)")
  end
  if monsterish then
    ok(#m.facts == 2, tag .. ": a monster has two fact lines")
    eq(m.facts[2] and m.facts[2][1].label, "Armour", tag .. ": the second fact line is the original game's")
  end
  -- drops: ONE block, a sub-head a way, one line per item, the rate and mark of the prototype's line
  local D = by.Drops
  if nd > 0 then
    ok(D and D.groups and #D.groups > 0, tag .. ": Drops is one grouped block")
    local good1, dup = oneEach(D.rows, function(r) return (GROUP_OF[r.how] or r.how) .. ":" .. r.item end)
    ok(good1, tag .. ": one line per item and way (" .. tostring(dup) .. " twice)")
    local want = (e.nKill or 0) + (e.nSkin or 0) + (e.nPick or 0)
    ok(nd >= math.floor(want * 0.8), tag .. ": the drops counted (" .. nd .. ", prototype " .. want .. ")")
  end
  for how, title in pairs(GROUP_OF) do
    local rows = groupRows(D, title)
    local byItem = rowsAll({ rows = rows }, function(r) return r.item end)
    local found, rate, marked = 0, 0, 0
    for _, x in ipairs(e[how] or {}) do
      local a, b, c = matchLine(byItem[x.item], x)
      if a then found = found + 1 end
      if b then rate = rate + 1 end
      if c then marked = marked + 1 end
    end
    local n = #(e[how] or {})
    ok(most(found, n), tag .. ": " .. title .. " holds the prototype's lines (" .. found .. " of " .. n .. ")")
    ok(most(rate, found), tag .. ": " .. title .. " rates as the prototype's (" .. rate .. " of " .. found .. ")")
    ok(most(marked, found), tag .. ": " .. title .. " marks as the prototype's (" .. marked .. " of " .. found .. ")")
  end
  if D and #D.rows > 0 then
    local r1 = D.rows[1]
    eq(type(D.link) == "function" and D.link(r1).kind, "item", tag .. ": a drop's name links to its item page")
    ok(cell(colOf(D, "chance"), r1):find("%%") or r1.chance == nil, tag .. ": a rate is drawn in percent")
    ok(type(D.itemOf) == "function" and D.itemOf(r1) == r1.item, tag .. ": a drop's row shows the game's item tooltip")
    -- without "all": 15 lines of them all, the sub-head "15 of N" where a group is cut, "show all N drops"
    local m15 = Wiki.normalise(WC.model(f, WC.extra(f)))
    local _, by15 = sectionsOf(m15)
    local D15 = by15.Drops
    ok(#D15.rows == math.min(15, nd), tag .. ": 15 lines before show all (" .. #D15.rows .. ")")
    if nd > 15 then
      eq(D15.more and D15.more.text, "show all " .. Wiki.num(nd) .. " drops", tag .. ": show all N drops counts them all")
      eq(D15.more and D15.more.name, "drops", tag .. ": a choice of the page")
      local last = D15.groups[#D15.groups]
      ok(last.sub and last.sub:find(" of ", 1, true), tag .. ": the cut group says how many it shows (" .. tostring(last.sub) .. ")")
      eq(D.more and D.more.text, "show fewer", tag .. ": with all shown, show fewer")
    else
      ok(D15.more == nil, tag .. ": no show all when 15 or fewer")
    end
  end
  -- sells: item, list price and mark; one line per good
  local srows = rowsBy(by.Sells or {}, function(r) return r.item end)
  ok(oneEach(by.Sells and by.Sells.rows, function(r) return r.item end), tag .. ": one line per good sold")
  local found, priced, marked = 0, 0, 0
  for _, x in ipairs(e.sells or {}) do
    local r = srows[x.item]
    if r then
      found = found + 1
      if r.price == x.price then priced = priced + 1 end
      if r.mark == x.mark then marked = marked + 1 end
    end
  end
  ok(most(found, #(e.sells or {})), tag .. ": Sells holds the prototype's goods (" .. found .. " of " .. #(e.sells or {}) .. ")")
  ok(most(priced, found) and most(marked, found), tag .. ": Sells prices and marks (" .. priced .. ", " .. marked .. " of " .. found .. ")")
  if e.nTeaches > 0 then
    ok(by.Teaches and #by.Teaches.rows > 0, tag .. ": Teaches lists the lessons (" .. #(by.Teaches and by.Teaches.rows or {}) .. ", prototype " .. e.nTeaches .. ")")
  end
  -- quests: grouped Starts / Ends / Part of the objective, the role as the group
  local qrows = {}
  for _, g in ipairs(by.Quests and by.Quests.groups or {}) do
    for _, r in ipairs(g.rows) do qrows[r.quest .. ":" .. r.role] = g.title end
  end
  local GROUP_ROLE = { starts = "Starts", ends = "Ends", objective = "Part of the objective" }
  for _, role in ipairs({ "starts", "ends", "objective" }) do
    local got = 0
    for _, q in ipairs(e[role] or {}) do if qrows[q .. ":" .. role] == GROUP_ROLE[role] then got = got + 1 end end
    ok(most(got, #(e[role] or {})), tag .. ": Quests " .. role .. " under its sub-head (" .. got .. " of " .. #(e[role] or {}) .. ")")
  end
  if by.Quests and #by.Quests.rows > 0 then
    eq(by.Quests.link(by.Quests.rows[1]).kind, "quest", tag .. ": a quest's name links to its page")
    local side = cell(colOf(by.Quests, "side"), by.Quests.rows[1])
    ok(side == "Horde" or side == "Alliance" or side == "both", tag .. ": a quest says its side (" .. tostring(side) .. ")")
    ok(colOf(by.Quests, "role") == nil, tag .. ": no How column: the role is the sub-head (the prototype's)")
  end
  -- the info box
  local qr = infoRow(m, "Does", "Quests")
  local nq = #(e.starts or {}) + #(e.ends or {})
  ok(qr and (nq == 0 and qr.value == "none" or (qr.value or ""):find("starts")), tag .. ": Does / Quests (" .. tostring(qr and qr.value) .. ")")
  local dr = infoRow(m, "Does", "Drops")
  ok(dr and (dr.value ~= nil), tag .. ": Does / Drops has a value (" .. tostring(dr and dr.value) .. ")")
  if nd > 0 then eq(dr and dr.value, Wiki.num(nd) .. " item" .. (nd == 1 and "" or "s"), tag .. ": Does / Drops counts one line per item and way") end
  local h = infoRow(m, "Reaction", "Horde")
  ok(h and (h.value == "friendly" or h.value == "not friendly" or h.value == "neutral"), tag .. ": the Horde's reaction")
  local fs = WC.sideOf(f)
  if fs == "AH" or fs == "H" then eq(h and h.value, "friendly", tag .. ": friendly to the Horde") end
  if fs == nil and f.name then eq(h and h.value, "not friendly", tag .. ": hostile: the Horde") end
  if e.side ~= f.side then say("wikipages_test: note: creature " .. e.id .. " side " .. tostring(f.side) .. " today, " .. tostring(e.side) .. " in the prototype") end
  local z = infoRow(m, "Where", "Zone")
  if e.zones > 0 then
    ok(z and z.link and z.link.kind == "place", tag .. ": the zone links to its place page")
    ok(by["Where it stands"] and #by["Where it stands"].rows == e.zones, tag .. ": Where it stands lists its zones")
    ok(m.infobox.picture and m.infobox.picture.map, tag .. ": the info box's picture is the map of its first zone")
  end
  ok(m.infobox.model and m.infobox.model.creature == e.id, tag .. ": the info box asks for the figure")
  if e.dialogue then ok(by.Dialogue and by.Dialogue.text, tag .. ": the dialogue is shown") end
  ok(f.ready, tag .. ": the page facts finished")
end
for _, k in ipairs({ "Monster", "Quest giver", "Vendor", "Trainer", "Elite" }) do
  ok(seenKinds[k], "the creatures' tags include " .. k)
end
-- the merge rule, on made-up lines (must-fix 1): a counted Forever line beats an uncounted one and the original game's,
-- whatever their rates; one line per item and way; the winner's rate and mark stand
do
  local f = { id = 1, name = "Test", ready = true, wait = {}, why = {}, drops = {
    { item = 10, how = "skin", chance = 39.3, label = "open-old", mark = "~" },
    { item = 10, how = "skin", chance = 34.72, n = 72, label = "open", mark = "C" },
    { item = 10, how = "skin", chance = 43.75, n = 64, label = "open", mark = "C" },
    { item = 10, how = "kill", chance = 1.02, label = "open", mark = "F" },
    { item = 11, how = "kill", chance = 5, label = "open-old", mark = "~" },
    { item = 11, how = "kill", chance = 2, label = "open", mark = "F" } } }
  local m = Wiki.normalise(WC.model(f, {}))
  local _, by = sectionsOf(m)
  local skin = groupRows(by.Drops, "Skinning")
  eq(skin and #skin, 1, "merge: Light Leather's three skinning lines are one")
  eq(skin and skin[1].chance, 43.75, "merge: the counted line with the highest rate wins")
  eq(skin and skin[1].mark, "C", "merge: its mark is shown")
  local kill = groupRows(by.Drops, "When killed")
  eq(kill and #kill, 2, "merge: the kill lines stay apart from the skinning ones")
  eq(kill and kill[1].item, 11, "merge: two Forever lines: the higher rate first")
  eq(kill and kill[1].mark, "F", "merge: Forever's line beats the original game's higher rate (the prototype's rule)")
  eq(kill and kill[1].chance, 2, "merge: and its rate is the one shown")
  eq(Wiki.pct(34.6), "35%", "a chance of 10 and up is whole")
  eq(Wiki.pct(5.06), "5.1%", "1 to 10: one decimal")
  eq(Wiki.pct(0.754), "0.75%", "below 1: two decimals")
  eq(Wiki.pct(0.0007), "0.0007%", "below 0.005: two digits")
  eq(Wiki.pct(0.5), "0.5%", "no trailing zero")
end
-- a creature with no data at all: Where it stands alone, "no data yet"; nothing the prototype hides
do
  local m = creatureModel(999999)
  local order = sectionsOf(m)
  eq(table.concat(order, ", "), "Where it stands", "an unknown creature: Where it stands alone (" .. table.concat(order, ", ") .. ")")
  eq(m.title, "Creature 999999", "an unknown creature: a plain title")
end
-- a vendor: no Abilities, no Drops (it drops nothing), no Quests block when it has none
do
  local m, f = creatureModel(12943)
  local _, by = sectionsOf(m)
  ok(by.Sells and #by.Sells.rows > 0, "a vendor: Sells")
  ok(by.Abilities == nil and (by.Drops == nil or #(f.drops or {}) > 0), "a vendor: no empty Abilities or Drops")
end

-- 2b. items against the prototype's data ---------------------------------------------------------------------------
local function siblingsDone(id)
  local st = WI.siblings(id)
  local n = 0
  while st and not st.ready and n < 1000 do WI.siblingStep(st) n = n + 1 end
  return st
end
local function itemModel(id, picks)
  local f = WD.item(id, { now = true })
  if WI.isGear(f.class) then siblingsDone(id) end
  local raw = WI.model(f, WI.record(id), { picks = picks })
  return Wiki.normalise(raw), f, raw
end
-- an item's carry limit (the part's limitOf, fourth round): "Unique-Equipped" / "Unique" in the info box's Item group.
-- Called once the Compendium part is loaded (section with the part below)
local function limitChecks()
  local Cp = KoboldDB.part and KoboldDB.part("Compendium")
  ok(Cp and type(Cp.limitOf) == "function", "the Compendium part has limitOf")
  if Cp and type(Cp.limitOf) == "function" then
    local l = Cp.limitOf(19024)
    local m = itemModel(19024)
    local want = ((l.flags or 0) % 2 == 1) and "Unique-Equipped" or "Unique"
    local r = infoRow(m, "Item", want)
    eq(r and r.value, l.name .. " (" .. l.quantity .. ")", "Arena Master 19024: " .. want .. " in the info box")
    local ml = itemModel(2589)
    eq(infoRow(ml, "Item", "Unique") or infoRow(ml, "Item", "Unique-Equipped"), nil, "Linen Cloth: no carry limit line")
    local real = rawget(Cp, "limitOf")
    rawset(Cp, "limitOf", nil)
    eq(infoRow(itemModel(19024), "Item", want), nil, "without limitOf: no limit line")
    rawset(Cp, "limitOf", real)
  end
end
local GOOD_ORDER = { "Where it drops", "Sold by", "Made and used", "Quests", "What opening it gives" }
local GEAR_FIRST = { "How to get it", "Used in" }
local tags = {}
for _, e in ipairs(EXPECT.items) do
  local m, f = itemModel(e.id)
  local tag = "item " .. e.id .. " (" .. e.why .. ")"
  local gear = e.class == 2 or e.class == 4
  eq(m.title, e.name, tag .. ": title")
  eq(m.quality, e.quality, tag .. ": quality colours the title")
  ok(type(m.icon) == "table" and m.icon.item == e.id, tag .. ": the title has the item's icon")
  tags[m.tag or "?"] = true
  local order, by = sectionsOf(m)
  for _, gone in ipairs({ "Gathered from", "Contained in", "Made by" }) do
    ok(by[gone] == nil, tag .. ": no " .. gone .. " block of its own")
  end
  if gear then
    eq(order[1], "How to get it", tag .. ": the gear page starts with How to get it (" .. table.concat(order, ", ") .. ")")
    ok(by["Where it drops"] == nil and by["Made and used"] == nil, tag .. ": the gear page, not the trade good's")
    local last = order[#order] or ""
    ok(last:find("^Other .* pieces, level "), tag .. ": the other pieces of its slot close the page (" .. last .. ")")
  else
    local good, why = inOrder(order, GOOD_ORDER)
    ok(good, tag .. ": blocks in the prototype's order (" .. table.concat(order, ", ") .. "): " .. tostring(why))
    eq(by["Sold by"] ~= nil, #(f.soldBy or {}) > 0, tag .. ": Sold by only when sold")
    eq(by["Made and used"] ~= nil, #(f.madeBy or {}) + #(f.usedIn or {}) > 0, tag .. ": Made and used only when made or used")
  end
  -- dropped by (and containers, chests): one list, one line per source and way, rate and mark
  local D = by["Where it drops"]
  local drows = D and D.rows or {}
  if gear then
    drows = {}
    for _, r in ipairs(groupRows(by["How to get it"], "Drops") or {}) do drows[#drows + 1] = r.src end
  end
  ok(oneEach(drows, function(r) return r.how .. ":" .. tostring(r.holder) .. ":" .. r.id end), tag .. ": one line per source and way")
  local rows = rowsAll({ rows = drows }, function(r) return r.how .. ":" .. r.id end)
  local found, rate, marked = 0, 0, 0
  for _, x in ipairs(e.drops or {}) do
    local a, b, c = matchLine(rows[x.how .. ":" .. x.id], x)
    if a then found = found + 1 end
    if b then rate = rate + 1 end
    if c then marked = marked + 1 end
  end
  local n = #(e.drops or {})
  ok(most(found, n), tag .. ": Where it drops holds the prototype's lines (" .. found .. " of " .. n .. ")")
  ok(most(rate, found) and most(marked, found), tag .. ": rates and marks (" .. rate .. ", " .. marked .. " of " .. found .. ")")
  if D then
    local d1 = D.rows[1]
    if d1 and d1.holder == "creature" and d1.nameKnown ~= false then
      eq(D.link(d1).kind, "creature", tag .. ": a dropper links to its creature page")
    end
    ok(colOf(D, "zone") and colOf(D, "how") == nil, tag .. ": Where it drops has a Zone column, the way in the source's cell")
  end
  -- sold by: one line per vendor
  local V = by["Sold by"] and by["Sold by"].rows or {}
  if gear then
    V = {}
    for _, r in ipairs(groupRows(by["How to get it"], "Sold by") or {}) do V[#V + 1] = { npc = r.link.id, mark = r.mark } end
  end
  ok(oneEach(V, function(r) return r.npc end), tag .. ": one line per vendor")
  local vrows = rowsBy({ rows = V }, function(r) return r.npc end)
  local vf, vm = 0, 0
  for _, x in ipairs(e.sold or {}) do
    local r = vrows[x.npc]
    if r then vf = vf + 1 if r.mark == x.mark then vm = vm + 1 end end
  end
  ok(most(vf, #(e.sold or {})) and most(vm, vf), tag .. ": Sold by holds the prototype's vendors (" .. vf .. ", " .. vm .. " of " .. #(e.sold or {}) .. ")")
  if not gear and by["Sold by"] and #by["Sold by"].rows > 0 then
    eq(by["Sold by"].link(by["Sold by"].rows[1]).kind, "creature", tag .. ": a vendor links to its creature page")
  end
  -- made by: the trade good's "Made and used" (a group "Made by ..."), the gear's "How to get it" (a group a recipe)
  if #(e.made or {}) > 0 then
    local mf = 0
    if gear then
      for _, g in ipairs(by["How to get it"] and by["How to get it"].groups or {}) do
        if g.title:find("^Made by ") and #g.rows > 0 then mf = mf + 1 end
      end
      ok(mf >= #e.made, tag .. ": How to get it, Made by with the materials (" .. mf .. " of " .. #e.made .. ")")
      local g1 = by["How to get it"].groups[1]
      ok(g1 and g1.rows[1] and g1.rows[1].what == "material" and g1.rows[1].link and g1.rows[1].link.kind == "item",
        tag .. ": a material links to its item page")
    else
      local made = {}
      for _, g in ipairs(by["Made and used"] and by["Made and used"].groups or {}) do
        if g.title:find("^Made by ") then for _, r in ipairs(g.rows) do made[r.spell] = true end end
      end
      for _, s in ipairs(e.made) do if made[s] then mf = mf + 1 end end
      ok(most(mf, #e.made), tag .. ": Made by (" .. mf .. " of " .. #e.made .. ")")
    end
  end
  if e.nUsed > 0 then
    local nu = 0
    local blk = gear and by["Used in"] or by["Made and used"]
    for _, g in ipairs(blk and blk.groups or {}) do if g.title:find("^Used in ") then nu = nu + #g.rows end end
    ok(nu >= math.floor(e.nUsed * 0.75), tag .. ": Used in (" .. nu .. ", prototype " .. e.nUsed .. ")")
  end
  -- quests: one line per quest, every way it is tied
  local Q = gear and {} or (by.Quests and by.Quests.rows or {})
  ok(oneEach(Q, function(r) return r.quest end), tag .. ": one line per quest")
  local qr = rowsBy({ rows = Q }, function(r) return r.quest end)
  local rf, rn = 0, 0
  if not gear then
    for _, q in ipairs(e.reward or {}) do rn = rn + 1 if qr[q] and qr[q].how:find("reward", 1, true) then rf = rf + 1 end end
    for _, q in ipairs(e.need or {}) do rn = rn + 1 if qr[q] and qr[q].how:find("needs it", 1, true) then rf = rf + 1 end end
  end
  ok(most(rf, rn), tag .. ": Quests (" .. rf .. " of " .. rn .. ")")
  -- the info box: the tooltip, the worth
  ok(m.infobox.tooltip and m.infobox.tooltip.item == e.id, tag .. ": the info box carries the game's tooltip")
  local pays = infoRow(m, "Worth", "A vendor pays")
  if e.sell and e.sell > 0 then eq(pays and pays.value, Wiki.money(e.sell), tag .. ": a vendor pays") end
  eq(infoRow(m, "Worth", "Item id").value, tostring(e.id), tag .. ": the item id")
  if (e.stack or 1) > 1 then eq(infoRow(m, "Item", "Stacks to").value, tostring(e.stack), tag .. ": stacks to") end
  eq(infoRow(m, "Worth", "Disenchants into") ~= nil, gear and (e.quality or 0) >= 2, tag .. ": Disenchants into only for gear of uncommon and up")
end
for _, k in ipairs({ "Gear", "Recipe", "Trade good", "Container", "Quest item", "Consumable" }) do ok(tags[k], "the items' tags include " .. k) end
-- the reputation item: who can use it says the faction and the standing
do
  local f = WD.item(13482, { now = true })
  local m = Wiki.normalise(WI.model(f, WI.record(13482)))
  local r = infoRow(m, "Who can use it", "Reputation")
  ok(f.repFaction == nil or (r and r.value and r.value:find(",", 1, true)), "a reputation item names the faction and standing (" .. tostring(r and r.value) .. ")")
end
-- the gear page (must-fix 4): Robe of the Archmage, items_1.png
do
  local m, _, rawR = itemModel(14152)
  local _, by = sectionsOf(m)
  local H = by["How to get it"]
  local g1 = H and H.groups[1]
  ok(g1 and g1.title:find("^Made by Tailoring"), "the Robe: How to get it opens with Made by Tailoring (" .. tostring(g1 and g1.title) .. ")")
  local mats = {}
  for _, r in ipairs(g1 and g1.rows or {}) do mats[r.plain or "?"] = r.value end
  eq(mats["Bolt of Runecloth"], "12", "the Robe: 12 Bolt of Runecloth (items_1.png)")
  eq(mats["Essence of Earth"], "8", "the Robe: 8 Essence of Earth")
  local sib
  for t, s in pairs(by) do if t:find("^Other chest pieces, level 54 to 57") then sib = s end end
  ok(sib ~= nil, "the Robe: Other chest pieces, level 54 to 57 (items_1.png)")
  local cur
  for _, r in ipairs(sib and sib.rows or {}) do if r.cur then cur = r end end
  ok(cur and cur.item == 14152, "the Robe stands among them, marked")
  ok(sib and #sib.rows <= 13 and #sib.rows >= 9, "twelve pieces or so (" .. tostring(sib and #sib.rows) .. ")")
  eq(infoRow(m, "Item", "Slot").value, "Chest", "the Robe's slot in the info box")
  eq(rawR.layout, "gear", "the Robe takes the gear layout")
  -- durability (review of M1-053): WikiData's counted number, in the info box's Item group (the prototype's card line)
  local fr = WD.item(14152, { now = true })
  local dr = infoRow(m, "Item", "Durability")
  if fr.durability then
    eq(dr and dr.value, Wiki.num(fr.durability) .. " / " .. Wiki.num(fr.durability) .. " C" .. (fr.durabilityPlayers and (" " .. Wiki.num(fr.durabilityPlayers)) or ""), "the Robe's durability, counted")
  else
    ok(dr == nil, "no durability row without the Compendium part")
  end
end
-- the lockbox without the Compendium part: What opening it gives, "no data yet" (the part that has it is missing)
do
  local m, _, rawL = itemModel(4632)
  local _, by = sectionsOf(m)
  local c = by["What opening it gives"]
  ok(c ~= nil and #c.rows == 0 and c.empty == nil, "a lockbox without the Compendium part: What opening it gives, no data yet")
  eq(rawL.layout, "good", "a lockbox takes the trade good's layout")
end

-- 3. the pages in the window, data in slices ------------------------------------------------------------------------
local function page() return Comp.built and Comp.built.page end
local function pumpAll(max)
  local refreshes = 0
  for i = 1, max or 4000 do
    if not Wiki.work() then return refreshes, i end
    local before = WP.pumped
    WP.pump(page(), 0.3)
    refreshes = refreshes + 1
  end
  return refreshes, max
end
WD.reset()
Wiki.reset()
ok(Comp.open("creature", 3715), "a creature page opens in the window")
local v = Comp.view.page
eq(v.title, "Wrathtail Sea Witch", "it opens at once with its name")
ok((v.loading or 0) > 0, "blocks still gathering show the quiet loading line (" .. tostring(v.loading) .. ")")
local facts1 = WD.creature(3715, { side = WC.side() })
ok(not facts1.ready, "its facts are not ready at open")
ok(Wiki.work() ~= nil, "the page has work waiting")
-- pump until the drops are in, then scroll, open the drops list and sort it
local steps = 0
while facts1.wait.drops and steps < 2000 do WP.pump(page(), 0.3) steps = steps + 1 end
ok(not facts1.wait.drops and not facts1.ready, "the drops land before the page is done (" .. steps .. " pumps)")
local p = page()
local function secRec(title)
  for _, r in ipairs(p.view.sections) do if r.title == title then return r end end
end
local dropsRec = secRec("Drops")
local shownRows = 0
for _, g in ipairs(dropsRec and dropsRec.groups or {}) do shownRows = shownRows + g.rows end
ok(dropsRec and dropsRec.groups and shownRows == 15, "the Drops block is drawn grouped, 15 lines (" .. shownRows .. ")")
ok(p.view.more and p.view.more[1] and p.view.more[1].text:find("^show all"), "and its show all link")
-- the show all link is a choice of the page: every line, kept over the refreshes
if p.view.more and p.view.more[1] then
  local b = p.view.more[1].button
  if b and b.scripts and b.scripts.OnClick then b.scripts.OnClick(b, "LeftButton") else Wiki.pick("drops", "all") end
end
eq(Wiki.picks().drops, "all", "a click on show all picks every drop")
p = page()
local whereRec = secRec("Where it stands")
local wl = whereRec and whereRec.list
if wl then wl:Sort("count", true) end
p:ScrollTo(120)
local before = p.scroll
local refreshes = pumpAll()
ok(steps + refreshes >= 2, "the page fills in over several pumps (" .. (steps + refreshes) .. ")")
ok(facts1.ready, "the page's facts are done")
eq(Wiki.work(), nil, "no work left")
eq(p.scroll, before, "the page's scroll is kept over the refreshes")
dropsRec = secRec("Drops")
shownRows = 0
for _, g in ipairs(dropsRec and dropsRec.groups or {}) do shownRows = shownRows + g.rows end
local _, allDrops = WC.dropGroups(facts1.drops)
eq(shownRows, allDrops, "every drop line is shown once picked, kept over the refreshes")
whereRec = secRec("Where it stands")
ok(whereRec and whereRec.list and whereRec.list.sortKey == "count" and whereRec.list.desc == true, "a list's sort is kept")
eq(Comp.view.page.loading, 0, "no loading line once done")
-- leaving the page cancels its work; nothing late reaches the next page
WD.reset()
Wiki.reset()
Comp.open("creature", 3715)
local fA = WD.creature(3715, { side = WC.side() })
WP.pump(page(), 0.01)
local progA = fA.progress
Comp.open("item", 7909)
ok(fA.cancelled, "leaving the creature page cancels its work")
local w = Wiki.work()
ok(w and w.facts and w.facts.kind == "item", "the work now is the item page's")
pumpAll()
eq(fA.progress, progA, "the cancelled page was never filled further")
eq(Comp.view.page.title, "Aquamarine", "the item page is shown")
eq(Wiki.current().kind, "item", "and stays the current page")
-- back to the creature: gathered anew
Wiki.back()
local fB = WD.creature(3715, { side = WC.side() })
ok(fB ~= fA and not fB.cancelled, "coming back gathers anew (a new table)")
pumpAll()
ok(fB.ready, "and finishes")
eq(Comp.view.page.title, "Wrathtail Sea Witch", "the creature page is shown again")
-- the OnUpdate pump of the shown window (client.run runs every frame's OnUpdate)
WD.reset()
Comp.open("item", 2589)
local fL = WD.item(2589)
client.run(3, 0.05)
ok(fL.ready, "the window's own OnUpdate pump finishes an item page (" .. tostring(fL.progress) .. ")")
-- links: a drop's name opens the item page, a vendor the creature page, the zone a place
WD.reset()
Comp.open("creature", 113)
pumpAll()
local cm = Wiki.model()
local _, cby = sectionsOf(cm)
local r1 = cby.Drops.rows[1]
WP.openLink(cby.Drops.link(r1).kind, cby.Drops.link(r1).id)
eq(Wiki.current().kind, "item", "a drop's link opens the item page")
eq(Wiki.current().id, r1.item, "of that item")
pumpAll()
local im = Wiki.model()
local _, iby = sectionsOf(im)
local d1 = iby["Where it drops"].rows[1]
ok(d1 ~= nil, "the item page lists who drops it")
-- 4. hidden: "Not known to be in WoW Forever" and nothing else
-- (WikiData and Kobold DB have hidden() of their own: each stand-in is put back as it was, never left nil)
local realWDHidden, realKHidden = WD.hidden, _G.KoboldDB.hidden
WD.hidden = function(kind, id) return kind == "creature" and id == 4494 end
Wiki.open("creature", 4494)
local hm = Wiki.model()
eq(hm.lead, Wiki.HIDDEN, "a hidden creature says it is not known to be in Forever")
eq(#hm.sections + #hm.facts, 0, "and shows nothing else")
ok(hm.infobox == nil, "no info box")
WD.hidden = realWDHidden
_G.KoboldDB.hidden = function(kind, id) return kind == "item" and id == 884 end
Wiki.open("item", 884)
eq(Wiki.model().lead, Wiki.HIDDEN, "KoboldDB.hidden hides an item the same way")
_G.KoboldDB.hidden = realKHidden

-- 5. the item's own tooltip: retrieving first, then the game's lines --------------------------------------------------
local retrieving = true
_G.C_TooltipInfo = _G.C_TooltipInfo or {}
_G.C_TooltipInfo.GetItemByID = function(id)
  if retrieving then return { lines = { { leftText = "Retrieving item information", leftColor = { r = 1, g = 0.1, b = 0.1 } } } } end
  return { lines = { { leftText = "Runecloth", leftColor = { r = 1, g = 1, b = 1 } },
    { leftText = "Sell Price: 4s", leftColor = { r = 1, g = 1, b = 1 } } } }
end
WP.tipLines = {}
WD.reset()
Comp.open("item", 14047)
local tv = page().view.tooltip
ok(tv and tv.retrieving, "an uncached item's tooltip says it is being retrieved")
retrieving = false
page():Layout()
tv = page().view.tooltip
ok(tv and not tv.retrieving and tv.lines[1] == "Runecloth", "once it arrives the card shows the game's lines")
eq(tv and #tv.lines, 2, "every line of the game's tooltip")

-- 6. the creature's figure ----------------------------------------------------------------------------------------------
WP.models = {}
Comp.open("creature", 10837)
local mv = page().view.model
ok(mv and mv.state == "asked", "the figure is asked for (" .. tostring(mv and mv.state) .. ")")
local frameH = page().view.box and page().view.box.height
client.tick(1.5)
eq(WP.models[10837], "absent", "the stand-in draws no model: the figure is gone")
local after = page().view.box and page().view.box.height
ok(after and frameH and after < frameH, "and the info box is laid out without its band (" .. tostring(frameH) .. " -> " .. tostring(after) .. ")")
-- a figure the game draws: hidden as soon as any of it leaves the body's view (a model frame ignores the scroll
-- frame's clipping), shown again when it is back; cleared when another page is shown (must-fix 5)
do
  WP.models = {}
  client.modelFiles = client.modelFiles or {}
  WD.reset()
  Comp.open("creature", 3715)
  pumpAll()
  local pg = page()
  local mdl = pg.mdl
  WP.models[3715] = "shown"
  pg:Layout()
  ok(mdl and mdl.shown, "the figure is shown at the top of the page")
  pg:ScrollTo(40)
  ok(mdl and not mdl.shown and pg.view.modelClipped, "scrolled so part of it leaves the view: the figure is hidden")
  pg:ScrollTo(0)
  ok(mdl and mdl.shown and not pg.view.modelClipped, "scrolled back: shown again")
  Comp.open("item", 14047)
  pumpAll()
  ok(mdl and not mdl.shown and rawget(mdl, "creature") == nil, "another page: the figure is cleared and hidden ("
    .. tostring(mdl and mdl.shown) .. ", " .. tostring(mdl and rawget(mdl, "creature")) .. ", " .. tostring(page() == pg) .. ")")
end

-- 7. the section pages, in slices; search results -------------------------------------------------------------------
WC.resetList()
WI.resetList()
local slices = { c = 0, i = 0 }
do
  local c, i = WC.listStep, WI.listStep
  WC.listStep = function() slices.c = slices.c + 1 return c() end
  WI.listStep = function() slices.i = slices.i + 1 return i() end
end
-- in a coroutine of its own: its stack (the rows it read) is gone with it, so the freeing below can be measured
local function listsShown()
  local t0 = os.clock()
  collectgarbage("collect")
  local m0 = collectgarbage("count")
  Comp.open("creatures")
  ok(Comp.view.page.title == "NPCs and monsters", "NPCs and monsters opens its list")
  local n1 = pumpAll()
  local cl = WC.list()
  ok(cl.ready and #cl.rows > 5000, "every creature is listed (" .. #cl.rows .. ") after " .. n1 .. " pumps")
  ok(slices.c > 3, "read in slices (" .. slices.c .. ")")
  local first = cl.rows[1]
  ok(first and first.name and (first.zone or first.map == nil), "a row has its name and zone")
  local mCre = collectgarbage("count") - m0
  Comp.open("items")
  local n2 = pumpAll()
  local il = WI.list()
  ok(il.ready and #il.rows > 20000, "every item is listed (" .. #il.rows .. ") after " .. n2 .. " pumps")
  ok(slices.i > 10, "read in slices (" .. slices.i .. ")")
  collectgarbage("collect")
  local mAll = collectgarbage("count") - m0
  say(("wikipages_test: lists %.0f ms (LuaJIT), memory kept %.1f MB (creatures %.1f MB before the items)"):format(
    (os.clock() - t0) * 1000, mAll / 1024, mCre / 1024))
  local lv = Comp.view.page.lists and Comp.view.page.lists[1]
  ok(lv and lv.view.total == #il.rows, "the items list shows every row")
  ok(type(NS.SearchView) == "table" and NS.SearchView.hasWiki("people") and NS.SearchView.hasWiki("items"),
    "search results of creatures and items now open these pages")
  do
    local sorted = true
    for i = 2, #il.rows do
      local a, b = il.rows[i - 1], il.rows[i]
      if a.name > b.name or (a.name == b.name and a.item > b.item) then sorted = false break end
    end
    ok(sorted, "the items list is sorted by name (sorted in slices)")
    local cs = true
    for i = 2, #cl.rows do if cl.rows[i - 1].name > cl.rows[i].name then cs = false break end end
    ok(cs, "the creatures list is sorted by name (sorted in slices)")
  end
  ok(NS.SearchView.wikiOpen("people", 448), "a search result opens the creature page")
  eq(Wiki.current().kind, "creature", "it is the creature page")
  -- leaving the lists frees them a while later (should-fix 6): WikiCreature/WikiItem.LIST_KEEP seconds. Measured in a
  -- function of its own (listsShown read the rows in another: a dead stack slot of this chunk would keep them)
  ok(#il.rows > 0 and #cl.rows > 0, "the lists are still kept just after leaving")
  return m0
end
local listsThread = coroutine.create(listsShown)
local _, m0 = coroutine.resume(listsThread)
listsThread = nil                   -- its stack, with the rows it read, goes with it
local function measureFree()
  collectgarbage("collect")
  local shown = collectgarbage("count") - m0
  client.tick(WI.LIST_KEEP + 1)
  if rawget(_G, "jit") and jit.flush then jit.flush() end   -- LuaJIT's compiled traces hold tables they saw
  collectgarbage("collect")
  collectgarbage("collect")
  local freed = collectgarbage("count") - m0
  return shown, freed
end
do
  local shown, freed = measureFree()
  eq(#WI.list().rows + #WC.list().rows, 0, "both lists are freed " .. WI.LIST_KEEP .. " s after leaving")
  say(("wikipages_test: lists kept %.1f MB while shown, %.1f MB after leaving (freed)"):format(shown / 1024, freed / 1024))
  ok(freed < shown - 4 * 1024, "the memory comes back (" .. math.floor(shown / 1024) .. " -> " .. math.floor(freed / 1024) .. " MB)")
  -- coming back to a list reads it again
  Comp.open("items")
  pumpAll()
  ok(WI.list().ready and #WI.list().rows > 20000, "coming back to the items list reads it again")
  Comp.open("creature", 448)
end

-- 8. memory and time of one page (no whole index built) -----------------------------------------------------------
WD.reset()
collectgarbage("collect")
collectgarbage("stop")
local g0 = collectgarbage("count")
local c0 = os.clock()
local fx = WD.creature(3715, { now = true })
local mx = WC.model(fx, WC.extra(fx))
local garbage = collectgarbage("count") - g0
collectgarbage("restart")
say(("wikipages_test: a creature page (187 drops) %.0f ms, %.1f MB made"):format((os.clock() - c0) * 1000, garbage / 1024))
ok(garbage < 40 * 1024, "a creature page makes far less than a whole drop index (" .. math.floor(garbage / 1024) .. " MB)")
eq(WD.index("drops"), "none", "no drop index was built for a page")

-- 9. with the Compendium part installed (the owner installs it): its side fix and its empty lists (review of M1-039)
do
  local okP, whyP = client.kdb.part("KoboldDB_Compendium")
  if okP then
    WD.reset()
    WC.resetExtra()
    local fb = WD.creature(113, { now = true, side = "A" })
    local mb = Wiki.normalise(WC.model(fb, WC.extra(fb)))
    eq(mb.tag, "Monster", "Stonetusk Boar with the part's side fix: a monster, not a person")
    eq(infoRow(mb, "Reaction", "Alliance").value, "not friendly", "Stonetusk Boar: not friendly to the Alliance")
    -- the prototype's word (creatures.js: the creature type when known and not humanoid, else "creature"): the
    -- database now ships creature types, so "beast"; without the type, "creature". Both ways, a monster's "found in"
    local xb = WC.extra(fb)
    local ty = type(xb) == "table" and type(xb.kind) == "table" and xb.kind.type or nil
    local word = (type(ty) == "string" and ty ~= "Humanoid") and ty:lower() or "creature"
    -- a type the part read from the original game (type_from "original", fourth round) carries the "~" mark
    if word ~= "creature" and xb.kind.type_mark == "~" then word = word .. " ~" end
    eq(mb.lead, "Stonetusk Boar is a level 5 to 6 " .. word .. " found in Elwynn Forest.",
      "Stonetusk Boar's lead, the prototype's wording (" .. word .. ")")
    ok(word == "creature" or word == "beast" or word == "beast ~", "Stonetusk Boar's type, when known, is Beast (" .. word .. ")")
    local kd = KoboldDB.part("Compendium").kind(113)
    eq(xb.kind.type_mark, kd and kd.type and NS.WikiData.kindMark(kd.type_mark, kd.type_from) or nil,
      "Stonetusk Boar's type mark follows the part's source (" .. tostring(kd and kd.type_from) .. ")")
    limitChecks()
    -- the part's seenItem (fifth round): an item seen in WoW Forever that the client has no record of opens with
    -- what is known (Goblin "Boom" Box 10580: its name, mark F, the craft), never "not in the data"
    do
      local Cp = KoboldDB.part("Compendium")
      local si = Cp.seenItem and Cp.seenItem(10580)
      ok(si and si.name == "Goblin \"Boom\" Box", "the part's seenItem names 10580")
      WD.reset()
      local mi, fi = itemModel(10580)
      eq(fi.name, "Goblin \"Boom\" Box", "a seen item's page takes the part's name")
      eq(fi.nameMark, "F", "its name is marked F")
      eq(mi.title, "Goblin \"Boom\" Box", "its title")
      ok(mi.lead and mi.lead:find("seen in WoW Forever", 1, true) and not mi.lead:find("not in the data", 1, true),
        "its lead says what is known (" .. tostring(mi.lead) .. ")")
      ok(mi.sub and mi.sub:find("seen in WoW Forever F", 1, true), "its sub line carries the mark (" .. tostring(mi.sub) .. ")")
      local real = rawget(Cp, "seenItem")
      rawset(Cp, "seenItem", nil)
      WD.reset()
      local m0, f0 = itemModel(10580)
      ok(f0.name == nil and m0.lead:find("not in the data", 1, true), "without seenItem: as before (" .. tostring(m0.lead) .. ")")
      rawset(Cp, "seenItem", real)
      WD.reset()
    end
    -- serviceInfo (fifth round): a trainer the Quests part lacks has its level, title and side (Murak Winterborn 373)
    do
      local ft = WD.creature(373, { now = true, side = "A" })
      local si = KoboldDB.part("Compendium").serviceInfo(373)
      ok(si and ft.title == si.title and ft.minLevel == si.level_lo and ft.serviceMark == "F",
        "serviceInfo: Murak Winterborn's title and level (" .. tostring(ft.title) .. ", " .. tostring(ft.minLevel) .. ")")
      local mt = Wiki.normalise(WC.model(ft, WC.extra(ft)))
      local lr = infoRow(mt, "About", "Level")
      ok(lr and type(lr.value) == "string" and lr.value:find(" F", 1, true), "its Level carries the mark F (" .. tostring(lr and lr.value) .. ")")
      WD.reset()
    end
    local kr = infoRow(mb, "About", "Kind")
    eq(kr and type(kr.value) == "string" and xb.kind.type_mark ~= nil and kr.value:find(" " .. xb.kind.type_mark, 1, true) ~= nil,
      true, "and the info box's Kind carries the same mark (" .. tostring(kr and kr.value) .. ")")
    local fs = WD.creature(4494, { now = true, side = "A" })
    local ms = Wiki.normalise(WC.model(fs, WC.extra(fs)))
    local _, bys = sectionsOf(ms)
    eq(#bys.Abilities.rows, 0, "no cast seen: Abilities has no empty row")
    -- durability with the part (review of M1-053): shown on the gear page
    local md = itemModel(14152)
    ok(WD.item(14152, { now = true }).durability == nil or infoRow(md, "Item", "Durability") ~= nil, "with the part: the Robe's durability is shown")
    local anyDur = false
    for _, gid in ipairs({ 14152, 12784, 2961, 6070, 15226 }) do
      local fg = WD.item(gid, { now = true })
      if fg.durability then anyDur = true ok(infoRow(itemModel(gid), "Item", "Durability") ~= nil, "durability shown for " .. gid) end
    end
    ok(anyDur, "with the part: some sampled gear has a counted durability")
    -- the lockbox with the part: its world-drop band, the prototype's line, the list behind "show the list"
    WI.resetKept()
    local ml = itemModel(4632)
    local _, byl = sectionsOf(ml)
    local c = byl["What opening it gives"]
    ok(c and c.kind == "text" and (c.text or ""):find("^World drops for levels 16 to 20"), "the lockbox: World drops for levels 16 to 20 (" .. tostring(c and c.text) .. ")")
    eq(c and c.more and c.more.text, "show the list", "the lockbox: show the list")
    local mo = itemModel(4632, { pool = "open" })
    local _, byo = sectionsOf(mo)
    local band
    for _, s in ipairs(mo.sections) do if s.kind == "list" and s.columns == WI.POOL_COLUMNS then band = s end end
    ok(band and #band.rows > 100, "the lockbox: the band's items listed once opened (" .. tostring(band and #band.rows) .. ")")
    eq(byo["What opening it gives"].more.text, "hide the list", "and the link hides it again")
    -- a container with its own list: one line per item (the Compendium part's list)
    local cnt = 0
    for _, id in ipairs({ 4632, 5523, 6351, 6352, 6357, 11024, 20708, 5335 }) do
      local cx = WI.contents(id)
      if cx and #cx.rows > 0 then
        cnt = cnt + 1
        ok(oneEach(cx.rows, function(r) return r.item end), "contents of " .. id .. ": one line per item")
      end
    end
    say("wikipages_test: note: " .. cnt .. " sampled containers have a list of their own in the part")
  else
    say("wikipages_test: note: the Compendium part did not load (" .. tostring(whyP) .. "); section 9 skipped")
  end
end

-- 10. Every kept list follows the ONE check (NS.WikiData.dataOf / stale; fix round of the wiring review, 2026-12-13):
-- built before the Compendium part (hidden by a stand-in KoboldDB.part), the part arrives, the next read is fresh.
-- Each check fails when its cache's key is dropped (the review's mutations: the dungeon list, the profession state,
-- the class cache, WikiData's page cache; and the three that survived: the dungeon scan, the place level index, the
-- faction rows).
do
  local K = KoboldDB
  local realPart = K.part
  local Cp = realPart("Compendium")
  if Cp then
    local WD0 = NS.WikiData
    local function without() K.part = function(name) if name == "Compendium" then return nil end return realPart(name) end end
    local function with() K.part = realPart end
    -- the helper itself
    without()
    local core = WD0.dataOf()
    ok(core == K, "dataOf without the part: Kobold DB's core")
    with()
    ok(WD0.dataOf() == Cp, "dataOf with the part: the part's table")
    ok(WD0.stale({ of = core }) and not WD0.stale({ of = Cp }) and not WD0.stale(nil), "stale: read from other data")
    -- each cache: built without, read with
    local CDx, DGx, FDx, PLx, PRx, PVx = NS.WikiClassData, NS.WikiDungeon, NS.WikiFactionData, NS.WikiPlaceData,
      NS.WikiProfData, NS.WikiPvpData
    without()
    local cls0 = CDx.classes()
    local inst0 = DGx.instances()
    DGx.resetScan()
    DGx.scanAll()
    local scanOf0 = DGx.scanState.of
    local land0 = DGx.landRows()
    local listed0 = FDx.listed(true)
    FDx.free()
    FDx.buildNow()
    local idx0 = FDx.index()
    local towns0 = PLx.towns(1429)
    PLx.levelIndexNow()
    local prof0 = PRx.data()
    local pvp0 = PVx.list()
    WD.reset()
    local page0 = WD.creature(113, { now = true, side = "A" })
    with()
    eq(#cls0, 0, "classes without the part: none")
    ok(CDx.classes() ~= cls0 and #CDx.classes() > 0, "classes: read again once the part arrives (" .. #CDx.classes() .. ")")
    ok(DGx.instances() ~= inst0, "the dungeon list: read again once the part arrives")
    ok(scanOf0 == K, "the dungeon scan was read from the core")
    DGx.scanFresh()
    eq(DGx.scanState.done, false, "the dungeon scan: begun again once the part arrives")
    DGx.scanAll()
    ok(DGx.scanState.done and DGx.scanState.of == Cp, "... and read with the part")
    ok(DGx.landRows() ~= land0, "the dungeons' landing rows: made again")
    ok(FDx.listed(true) ~= listed0, "the faction list: made again")
    ok(idx0 ~= nil and FDx.index() == nil, "the faction index (and the rows kept by it): dropped once the part arrives")
    ok(PLx.towns(1429) ~= towns0, "the place towns: read again")
    ok(not PLx.levelIndex().ready, "the place level index: read again")
    PLx.levelIndexNow()
    ok(PRx.data() ~= prof0, "the profession state: made again")
    ok(PVx.list() ~= pvp0, "the battleground list: made again")
    local page1 = WD.creature(113, { now = true, side = "A" })
    ok(page1 ~= page0 and page1.of == Cp, "a page's facts: read again once the part arrives")
    -- and with the same data, each is kept (the check does not throw away what is current)
    ok(CDx.classes() == CDx.classes() and DGx.instances() == DGx.instances() and FDx.listed(true) == FDx.listed(true)
      and PLx.towns(1429) == PLx.towns(1429) and PRx.data() == PRx.data() and PVx.list() == PVx.list()
      and WD.creature(113, { now = true, side = "A" }) == page1, "with the same data every kept list is kept")
    FDx.free()
    WD.reset()
  else
    say("wikipages_test: note: the Compendium part is not loaded; section 10 skipped")
  end
end

-- no error caught but the expected
local stray = {}
for _, l in ipairs(caughtLog) do stray[#stray + 1] = l end
ok(#stray == 0, "no error caught: " .. table.concat(stray, " | "))
finish()
