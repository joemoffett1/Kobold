-- needs: kobold-db (every part built, the Compendium part too)
-- tests/lua/hubtabitems_test.lua: the Items tab's logic (HubTabItemsData.lua; notes/hub-tab-items.md): the categories,
-- what is left out until pressed, the counts, the order, a row's words, the choice, and the cost, on plain tables and
-- then on the shipped data through the zone job (HubZoneJob.lua), which makes this tab's part inside its own steps.
--   luajit tests/lua/hubtabitems_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
--
-- What it holds:
--   1. The file is logic: no game call, no goto, no bit.
--   2. Plain rows: each category's rule, each left-out group's rule and their order (one group a row), the tools kept,
--      the source a row names and its "+N", the order, the row's words (the "~" kept, a price, a rate, "not known"),
--      the tooltip's lines (every source, the cap), the choice (chip, groups), the model's chips and counts, a kind
--      with nothing not shown, the fall back to All, the empty lines.
--   3. The shipped data, four zones (Undercity, Orgrimmar, The Barrens, Western Plaguelands): every row of the job is
--      in exactly one group, each group's rows pass its rule and no other row does, the counts are the rows', a
--      listed row is a real item a creature of the zone sells or drops, never a vendor; the order holds; the numbers
--      are printed. A pressed group adds exactly its rows; a chip shows only its kind.
--   4. Cost (counted, no clock): no row step of the job hands this tab more than HubZoneJob.ROW_SLICE rows, no
--      ordering step sorts more than SORT_SLICE rows unless one bucket alone is larger, a model call looks at no more
--      rows than the kinds it lists hold, a second call for the same view looks at none; the working tables are let go.
--   5. The job without this file's part: a failing add costs the tab alone (profession lines as before).
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shownFails = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shownFails = shownFails + 1
    if shownFails <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say(("hubtabitems_test: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. logic only ------------------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/HubTabItemsData.lua", "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  for _, g in ipairs({ "CreateFrame", "UIParent", "GetTime", "C_Map", "C_Timer", "GameTooltip", "C_Item", "C_Spell",
    "GetItemInfo", "GetSpellInfo", "debugprofilestop", "SetScript", "OnUpdate", "NS.Game", "ChatEdit", "IsShiftKeyDown",
    "_G", "os.clock", "rawget" }) do
    ok(not code:find(g, 1, true), "HubTabItemsData.lua makes no game call (" .. g .. ")")
  end
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "HubTabItemsData.lua: no goto, no bit")
end

-- the addon with every Kobold DB part
local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("hubtabitems_test: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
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
-- until the .toc lists it: the file loaded here, as the game would
if NS.HubTabItemsData == nil then dofile(ADDON .. "/HubTabItemsData.lua") end
local T, HZ, PD = NS.HubTabItemsData, NS.HubZoneJob, NS.WikiPlaceData
if not ok(type(T) == "table" and type(T.model) == "function", "HubTabItemsData.model exists") then finish() end
HZ.setClock(false)

-- 2. plain rows ------------------------------------------------------------------------------------------------------
local function row(t)
  t.from = t.from or {}
  local sellers, givers = 0, {}
  for _, f in ipairs(t.from) do
    if f.how == "sell" then sellers = sellers + 1 else givers[f.npc] = true end
    if f.how ~= "sell" and f.chance and (not t.best or f.chance > t.best) then t.best = f.chance end
  end
  local droppers = 0
  for _ in pairs(givers) do droppers = droppers + 1 end
  t.sellers, t.droppers = t.sellers or sellers, t.droppers or droppers
  t.kind = "item"
  return t
end
local function sold(name, npc) return { npc = npc or 1, name = name or "A Vendor", how = "sell", mark = "F" } end
local function drop(name, chance, how, mark, npc) return { npc = npc or 2, name = name or "A Monster", how = how or "kill", chance = chance, mark = mark or "C" } end

do
  local CASES = {
    { { class = 12, subclass = 0 }, "quest", "class 12 no vendor here sells is a quest item" },
    { { class = 15, subclass = 0, quest = true }, "quest", "the quest flag (binds as a quest item, or starts a quest) makes any class a quest item" },
    { { class = 12, subclass = 0, sellers = 1, bonding = 1, quest = true }, "other", "SI1: class 12 a vendor here sells (Mantle of the Dawn) is not a quest item" },
    { { class = 12, subclass = 0, sellers = 1, bonding = 4, quest = true }, "quest", "SI1: but one that binds as a quest item is" },
    { { class = 12, subclass = 0, sellers = 1, startsQuest = true, quest = true }, "quest", "SI1: and one that starts a quest is" },
    { { class = 7, subclass = 0, sellers = 1, bonding = 4 }, "quest", "SI1: bonding 4 alone makes a quest item" },
    { { class = 9, subclass = 1 }, "recipe", "a profession's recipe" },
    { { class = 9, subclass = 0 }, "book", "class 9 subclass 0 is a class book" },
    { { class = 7, subclass = 5 }, "trade", "trade goods" },
    { { class = 5, subclass = 0 }, "trade", "a reagent is a trade good" },
    { { class = 15, subclass = 1 }, "trade", "Miscellaneous, Reagent is a trade good" },
    { { class = 0, subclass = 5 }, "food", "food and drink" },
    { { class = 0, subclass = 1 }, "potion", "a potion" },
    { { class = 0, subclass = 4 }, "potion", "a scroll" },
    { { class = 0, subclass = 7 }, "potion", "a bandage" },
    { { class = 0, subclass = 8 }, "other", "Consumable, Other is Other" },
    { { class = 1, subclass = 0 }, "bag", "a bag" },
    { { class = 11, subclass = 2 }, "bag", "a quiver" },
    { { class = 6, subclass = 2 }, "bag", "arrows" },
    { { class = 2, subclass = 7 }, "gear", "a weapon" },
    { { class = 4, subclass = 1 }, "gear", "armour" },
    { { class = 13, subclass = 0 }, "other", "a key" },
    { { class = 15, subclass = 2 }, "other", "a pet" },
    { {}, "other", "an item with no class" },
  }
  for _, c in ipairs(CASES) do eq(T.catOf(c[1]), c[2], "category: " .. c[3]) end
  local seen = {}
  for _, c in ipairs(CASES) do seen[c[2]] = true end
  for _, k in ipairs(T.CATS) do ok(seen[k], "every category has a case (" .. k .. ")") ok(type(T.LABELS[k]) == "string", "and a label") end

  -- the left-out groups, each rule and their order
  local function out(t) return T.outOf(row(t)) end
  eq(out{ class = 7, quality = 1, from = { sold() } }, nil, "a white trade good a vendor sells is shown")
  eq(out{ class = 7, quality = 1, from = { drop(nil, 5) } }, nil, "a drop at exactly 5% is shown")
  eq(out{ class = 7, quality = 1, from = { drop(nil, 4.99) } }, "rare", "a drop under 5% is a rare drop")
  eq(out{ class = 7, quality = 1, from = { drop(nil, nil) } }, "rare", "a drop of no known rate is with the rare drops")
  eq(out{ class = 7, quality = 1, from = { drop(nil, 0.2), sold() } }, nil, "a rare drop a vendor here also sells is shown (sold)")
  eq(out{ class = 7, quality = 0, from = { drop(nil, 60) } }, "junk", "poor quality is junk")
  eq(out{ class = 7, quality = 0, from = { sold() } }, "junk", "poor quality a vendor sells is junk too")
  eq(out{ class = 2, subclass = 7, quality = 1, from = { sold() } }, "vgear", "a white weapon a vendor sells is plain vendor gear")
  eq(out{ class = 4, subclass = 1, quality = 1, from = { sold() } }, "vgear", "white armour a vendor sells is plain vendor gear")
  eq(out{ class = 4, subclass = 1, quality = 2, from = { sold() } }, nil, "green armour a vendor sells is shown")
  eq(out{ class = 4, subclass = 1, quality = 1, from = { sold(), drop(nil, 30) } }, nil, "white armour that also drops here is shown")
  eq(out{ class = 2, subclass = 14, quality = 1, from = { sold() } }, nil, "a tool (Weapon, Miscellaneous: a mining pick) is not plain gear")
  eq(out{ class = 2, subclass = 20, quality = 1, from = { sold() } }, nil, "a fishing pole is not plain gear")
  eq(out{ class = 4, subclass = 0, quality = 1, from = { sold() } }, "vgear", "Armor, Miscellaneous (a shirt) is plain gear")
  eq(out{ class = 9, subclass = 0, quality = 1, from = { sold() } }, "books", "a class book a vendor sells is left out")
  eq(out{ class = 9, subclass = 0, quality = 3, from = { drop(nil, 12) } }, nil, "a class book that drops here at 12% is shown")
  eq(out{ class = 9, subclass = 3, quality = 1, from = { sold() } }, nil, "a profession's recipe a vendor sells is shown")
  eq(out{ class = 7, quality = 2, world = true, from = { drop(nil, 40) } }, "world", "a world drop is left out whatever its rate")
  eq(out{ class = 7, quality = 0, world = true, from = { drop(nil, 40) } }, "world", "a grey world drop is a world drop first")
  eq(out{ class = 7, quality = 2, world = true, from = { drop(nil, 0.1), sold() } }, nil, "a world drop a vendor here sells is listed (sold)")
  eq(out{ class = 12, quality = 1, quest = true, from = { drop(nil, 1.2) } }, "rare", "a quest item under 5% is a rare drop like any other")
  eq(T.RARE, 5, "the rare line is 5 percent")

  -- the source a row names
  local r = T.mark(row{ id = 1, name = "A", class = 7, quality = 1, from = { drop("Low", 2, "kill", "C", 10), drop("High", 40, "skin", "C", 11), sold("Zed", 12), sold("Amy", 13) } })
  eq(r.src.name, "High", "the source named: the likeliest drop when it drops at 5% or more")
  eq(r.more, 3, "and the other three sources are +3")
  r = T.mark(row{ id = 2, name = "B", class = 7, quality = 1, from = { drop("Low", 2, "kill", "C", 10), sold("Zed", 12), sold("Amy", 13) } })
  eq(r.src.name, "Zed", "sold and a rare drop: the first vendor is named")
  eq(r.more, 2, "+2")
  r = T.mark(row{ id = 3, name = "C", class = 7, quality = 1, from = { drop("Only", nil, "pick", "~", 10) } })
  eq(r.src.name, "Only", "one source of no known rate is named")
  eq(r.more, 0, "no +N for one source")
  eq(r.cat, "trade", "mark sets the category") eq(r.out, "rare", "and the group")

  -- the row's words
  local s = T.show(T.mark(row{ id = 4, name = "D", class = 9, subclass = 3, quality = 3, buy = 20000, buyCount = 1, sell = 5000, from = { sold("Gishah") } }))
  eq(s.kind, "Engineering", "the kind is the subclass's word") eq(s.chip, "SOLD", "a sold row's chip")
  eq(s.who, "Gishah", "who sells it") eq(s.num, "2g", "the vendor's price") eq(s.numTone, "gold", "in gold")
  eq(s.tail, nil, "no tail for one source") eq(s.extra, nil, "no extra for a single item's price")
  s = T.show(T.mark(row{ id = 5, name = "E", class = 0, subclass = 5, quality = 1, buy = 4000, buyCount = 5, from = { { npc = 1, name = "Old Vendor", how = "sell", mark = "~" }, sold("B", 2) } }))
  eq(s.who, "~ Old Vendor", "a vendor only the original game records keeps its mark") eq(s.extra, "for 5", "a price for a stack says so")
  eq(s.tail, "+1", "the second vendor is +1") eq(s.kind, "Food & Drink", "food's kind")
  s = T.show(T.mark(row{ id = 6, name = "F", class = 12, quality = 1, sell = 20000, from = { drop("Foreman Marcrid", 100, "kill", "~") } }))
  eq(s.chip, "DROP", "a kill's chip") eq(s.num, "~ 100%", "the original game's rate keeps its mark") eq(s.who, "Foreman Marcrid", "the dropper's name is plain")
  eq(s.extra, "pays 2g", "what a vendor pays for a drop") eq(s.kind, "Quest", "a quest item's kind")
  s = T.show(T.mark(row{ id = 61, name = "F2", class = 12, quality = 1, bonding = 1, from = { sold("Lightspark") } }))
  eq(s.kind, "Item", "SI1: a vendor's class-12 goods are not called Quest in the kind column")
  -- a world drop pressed on: "world drop" and the data's level (MF2)
  local wr = T.mark(row{ id = 62, name = "Plans: Thorium Leggings", class = 9, subclass = 4, quality = 2, world = true,
    worldLevel = 48, from = { drop("Flesh Golem", 0.4, "kill", "C", 30), drop("Other Golem", 0.2, "kill", "C", 31) } })
  eq(wr.out, "world", "MF2: a world drop is in the world group")
  s = T.show(wr)
  eq(s.chip, "DROP", "MF2: its box says DROP") eq(s.who, "world drop, level 48", "MF2: and \"world drop\" with the data's level")
  eq(s.tail, "+1", "MF2: the other creature here is +1")
  s = T.show(T.mark(row{ id = 63, name = "Potion", class = 0, subclass = 1, quality = 1, world = true, worldLevel = 20, worldUp = true,
    from = { drop("Ogre", 1, "kill", "C", 32) } }))
  eq(s.who, "world drop, level 20 and up", "MF2: one the data says drops from its level up says so")
  s = T.show(T.mark(row{ id = 64, name = "Thing", class = 15, quality = 1, world = true, from = { drop("Ogre", 1, "kill", "C", 32) } }))
  eq(s.who, "world drop", "MF2: no level in the data: no level said")
  local wt = {}
  for _, l in ipairs(T.tip(wr)) do wt[#wt + 1] = l.text end
  ok(table.concat(wt, " | "):find("A world drop, level 48", 1, true), "MF2: the tooltip says it too: " .. table.concat(wt, " | "))
  -- same-named rows told apart (SI2)
  do
    local tb = T.begin({ map = 9 })
    local function sw(id, lvl, slot, who)
      local r0 = row{ id = id, name = "Legionnaire's Sword", class = 2, subclass = 7, quality = 3, reqLevel = lvl, slot = slot,
        from = { sold(who or "Kelm", 40) } }
      T.add(tb, r0)
      return r0
    end
    local a1, a2, a3 = sw(101, 30), sw(102, 40), sw(103, 50)
    local b1, b2 = sw(111, 30, 13, "Kelm"), sw(112, 30, 17, "Kelm")
    local c1, c2 = sw(121, 30, 13, "Same"), sw(122, 30, 13, "Same")
    local lone = row{ id = 130, name = "Lonely Ring", class = 4, subclass = 0, quality = 2, from = { sold() } }
    T.add(tb, lone)
    eq(tb.sameGroups, 1, "SI2: one name held by several rows is one group")
    T.show(a1)
    ok(a1.tag ~= nil and a2.tag ~= nil and a3.tag ~= nil, "SI2: every row of the group gets a tag")
    local all = { a1, a2, a3, b1, b2, c1, c2 }
    local seenTag, dup = {}, 0
    for _, r0 in ipairs(all) do if seenTag[r0.tag] then dup = dup + 1 end seenTag[r0.tag] = true end
    eq(dup, 0, "SI2: no two same-named rows carry the same tag")
    eq(T.show(c1).tag, c1.tag, "SI2: the row's words carry the tag")
    eq(lone.tag, nil, "SI2: a name no other row has gets no tag")
    eq(T.show(lone).tag, nil, "SI2: and its words none")
    local tb2 = T.begin({ map = 9 })
    local l1 = row{ id = 201, name = "Advisor's Ring", class = 4, subclass = 0, quality = 3, reqLevel = 25, from = { sold() } }
    local l2 = row{ id = 202, name = "Advisor's Ring", class = 4, subclass = 0, quality = 3, reqLevel = 35, from = { sold() } }
    T.add(tb2, l1) T.add(tb2, l2)
    T.show(l2)
    eq(l1.tag .. " / " .. l2.tag, "level 25 / level 35", "SI2: level variants are told apart by the level they need")
    local tb3 = T.begin({ map = 9 })
    local m1 = row{ id = 301, name = "Twin", class = 7, quality = 1, from = { sold() } }
    local m2 = row{ id = 302, name = "Twin", class = 7, quality = 1, from = { sold() } }
    T.add(tb3, m1) T.add(tb3, m2)
    T.show(m1)
    eq(m1.tag .. " / " .. m2.tag, "item 301 / item 302", "SI2: nothing differs: the item's id")
  end
  s = T.show(T.mark(row{ id = 7, name = "G", class = 7, subclass = 11, quality = 2, from = { drop("Scarlet Hunter", 5.62, "pick", "C") } }))
  eq(s.chip, "PICK", "a pocket's chip") eq(s.num, "5.6%", "a counted rate, the item page's words") eq(s.kind, "Trade Goods", "a generic subclass gives the class's word")
  s = T.show(T.mark(row{ id = 8, name = "H", class = 7, subclass = 6, quality = 1, from = { drop("A Bear", nil, "skin", "~") } }))
  eq(s.chip, "SKIN", "a skin's chip") eq(s.num, "not known", "a rate nobody counted says so") eq(s.numTone, "dim", "quietly")
  eq(s.who, "~ A Bear", "and the mark goes on the name")
  s = T.show(T.mark(row{ id = 9, name = "I", class = 4, subclass = 1, quality = 4, buy = 0, from = { sold("Sergeant") } }))
  eq(s.num, nil, "a price of nothing (honour gear) shows no price")
  local r9 = T.mark(row{ id = 10, name = "J", class = 7, quality = 1, from = { sold() } })
  ok(T.show(r9) == T.show(r9), "a row's words are made once")

  -- the tooltip's lines
  local from = {}
  for i = 1, 12 do from[i] = drop("Monster " .. i, 30 - i, "kill", i == 2 and "~" or "C", 100 + i) end
  from[13] = { npc = 200, name = "Vendor", how = "sell", mark = "F", stock = 2 }
  local tr = T.mark(row{ id = 11, name = "K", class = 7, quality = 1, buy = 150, sell = 37, from = from })
  local tip = T.tip(tr)
  eq(tip[1].text, "Drops from Monster 1 \194\183 29%", "the tooltip's first line is the row's own source")
  eq(tip[2].text, "~ Drops from Monster 2 \194\183 28%", "an original game's line keeps its mark")
  eq(tip[T.TIP_LINES + 1].text, "and " .. (13 - T.TIP_LINES) .. " more here", "the cap, then how many more")
  local joined = {}
  for _, l in ipairs(tip) do joined[#joined + 1] = l.text end
  joined = table.concat(joined, " | ")
  ok(joined:find("A vendor asks 1s 50c", 1, true), "the tooltip says the price: " .. joined)
  ok(joined:find("A vendor pays 37c", 1, true), "and what a vendor pays")
  ok(joined:find("~ the original game's, not seen in WoW Forever", 1, true), "and what ~ means")
  local t2 = T.tip(T.mark(row{ id = 12, name = "L", class = 7, quality = 1, from = { { npc = 1, name = "V", how = "sell", mark = "F", stock = 3 }, { npc = 2, name = "W", how = "sell", mark = "F", limited = true } } }))
  eq(t2[1].text, "Sold by V \194\183 3 in stock", "a vendor's stock") eq(t2[2].text, "Sold by W \194\183 limited stock", "a limited stock with no number")
  eq(#T.tip(nil), 0, "no row, no lines")

  -- the order
  local A = T.mark(row{ id = 20, name = "Zebra Key", class = 12, quality = 1, from = { drop(nil, 100) } })
  local B = T.mark(row{ id = 21, name = "Plans: A", class = 9, subclass = 4, quality = 3, from = { drop(nil, 10) } })
  local C2 = T.mark(row{ id = 22, name = "Plans: B", class = 9, subclass = 4, quality = 2, from = { drop(nil, 90) } })
  local D = T.mark(row{ id = 23, name = "Plans: C", class = 9, subclass = 4, quality = 2, from = { drop(nil, 20) } })
  local E = T.mark(row{ id = 24, name = "Plans: A sold", class = 9, subclass = 4, quality = 2, from = { sold() } })
  local F = T.mark(row{ id = 25, name = "Apple", class = 0, subclass = 5, quality = 4, from = { sold() } })
  local G = T.mark(row{ id = 26, name = "Plans: C", class = 9, subclass = 4, quality = 2, from = { drop(nil, 20) } })
  ok(T.less(A, B), "order: quest items before recipes, whatever the quality")
  ok(T.less(B, C2) and not T.less(C2, B), "order: the better quality first inside a kind")
  ok(T.less(C2, D), "order: the likelier drop first")
  ok(T.less(D, E), "order: what drops here before what is only sold")
  ok(T.less(E, F), "order: recipes before food though the food is epic")
  ok(T.less(D, G) and not T.less(G, D), "order: the same name falls back on the id")

  -- the choice and the model on a made-up job
  T.reset()
  local tab = T.begin({ map = 1 })
  local rows = {
    row{ id = 1, name = "Quest Thing", class = 12, quality = 1, from = { drop(nil, 80) } },
    row{ id = 2, name = "Thread", class = 7, subclass = 5, quality = 1, from = { sold() } },
    row{ id = 3, name = "Rare Gem", class = 7, subclass = 11, quality = 2, from = { drop(nil, 1) } },
    row{ id = 4, name = "Plain Sword", class = 2, subclass = 7, quality = 1, from = { sold() } },
    row{ id = 5, name = "Grimoire", class = 9, subclass = 0, quality = 1, from = { sold() } },
    row{ id = 6, name = "Broken Fang", class = 15, subclass = 0, quality = 0, from = { drop(nil, 50) } },
    row{ id = 7, name = "World Sword", class = 2, subclass = 7, quality = 2, world = true, from = { drop(nil, 0.1) } },
    row{ id = 8, name = "Bread", class = 0, subclass = 5, quality = 1, from = { sold() } },
  }
  for _, r2 in ipairs(rows) do T.add(tab, r2) end
  local steps = 0
  while T.step(tab) do steps = steps + 1 end
  ok(tab.ready, "the made-up tab is ordered")
  eq(tab.buckets, nil, "its working tables are let go")
  local job = { ready = true, map = 1, tab = tab }
  local m = T.model(job)
  eq(m.total, 8, "the model's total") eq(m.world, 1, "one world drop") eq(m.worldText, "+1 world drops", "said in words")
  eq(m.shown, 3, "All is what is shown by default (3 of 8)") eq(T.count(job), 3, "and the tab's number is All's")
  local keys = {}
  for _, c in ipairs(m.chips) do keys[#keys + 1] = c.key .. " " .. c.n .. (c.on and "*" or "") end
  eq(table.concat(keys, ", "), "all 3*, quest 1, trade 1, food 1", "the chips: All first, then only kinds with something, in order")
  keys = {}
  for _, c in ipairs(m.offs) do keys[#keys + 1] = c.key .. " " .. c.n .. (c.on and "*" or "") end
  eq(table.concat(keys, ", "), "vgear 1, books 1, rare 1, world 1, junk 1", "the left-out groups, each with its number, all off (MF2: World drops the fifth)")
  local names = {}
  for _, r2 in ipairs(m.rows) do names[#names + 1] = r2.name end
  eq(table.concat(names, ", "), "Quest Thing, Thread, Bread", "All's rows in the chips' order")
  ok(T.setChip("food"), "a chip pressed") eq(T.chip(), "food", "is the choice")
  ok(not T.setChip("food"), "the same chip again changes nothing") ok(not T.setChip("nonsense"), "an unknown chip is refused")
  m = T.model(job)
  eq(#m.rows, 1, "a chip shows only its kind") eq(m.rows[1].name, "Bread", "its row") eq(m.chip, "food", "the model says the chip")
  ok(T.setChip("gear"), "a kind with nothing shown here can still be the choice")
  m = T.model(job)
  eq(m.chip, "all", "a kind with nothing here falls back to All") eq(#m.rows, 3, "with All's rows")
  ok(T.toggle("vgear"), "a left-out group pressed") ok(T.isOn("vgear"), "is on")
  m = T.model(job)
  eq(m.chip, "gear", "and the chosen kind now has something") eq(#m.rows, 1, "the plain sword") eq(m.shown, 4, "All grew by the group")
  eq(T.count(job), 4, "and so did the tab's number")
  local onOff = {}
  for _, c in ipairs(m.offs) do onOff[#onOff + 1] = c.key .. (c.on and "*" or "") end
  eq(table.concat(onOff, ", "), "vgear*, books, rare, world, junk", "the pressed group shows as on")
  T.setChip("all")
  T.toggle("books") T.toggle("rare") T.toggle("junk")
  m = T.model(job)
  eq(#m.rows, 7, "every group on but World drops: everything but the world drop")
  T.toggle("world")
  m = T.model(job)
  eq(#m.rows, 8, "MF2: World drops pressed on too: everything, the world drop listed")
  T.toggle("world")
  m = T.model(job)
  names = {}
  for _, r2 in ipairs(m.rows) do names[#names + 1] = r2.name end
  eq(table.concat(names, ", "), "Quest Thing, Rare Gem, Thread, Bread, Plain Sword, Grimoire, Broken Fang", "in the chips' order, the better quality first")
  local hasBook = false
  for _, c in ipairs(m.chips) do if c.key == "book" then hasBook = true end end
  ok(hasBook, "the Books chip shows once the class books are listed")
  ok(not T.toggle("nonsense"), "an unknown group is refused")
  ok(T.toggle("junk", false), "a group switched off") ok(not T.toggle("junk", false), "twice changes nothing")
  T.reset()
  eq(T.chip(), "all", "reset: All") ok(not T.isOn("vgear"), "reset: nothing on")
  -- the empty lines and the other states
  eq(T.model(nil).wait, T.WORDS.noJob, "no job: said") eq(T.model(nil).ready, false, "and not ready")
  eq(T.model({ ready = false, done = 3, total = 9 }).wait, T.WAIT, "a running job: the wait line")
  eq(T.model({ ready = false, done = 3, total = 9 }).done, 3, "with how far it is")
  eq(T.model(job, { hidden = true }).empty, T.WORDS.hidden, "a zone not known to be in Forever")
  eq(T.model({ ready = true, map = 1, missing = "x" }).empty, T.WORDS.noData, "items that could not be read: no data yet")
  eq(T.model({ ready = true, map = 1 }).empty, T.WORDS.noData, "a job without this tab's part: no data yet")
  eq(T.model(job, { failed = true }).empty, T.WORDS.noData, "a job that failed: no data yet")
  eq(T.model({ ready = true }).empty, T.WORDS.none, "a place with no map: no items")
  local empty = T.begin({ map = 2 })
  T.step(empty)
  eq(T.model({ ready = true, map = 2, tab = empty }).empty, T.WORDS.none, "a zone with no item")
  eq(#T.model({ ready = true, map = 2, tab = empty }).chips, 0, "a zone with no item has no chip, not even All")
  eq(T.count({ ready = true, map = 2, tab = empty }), 0, "counts 0") eq(T.count({ ready = false }), nil, "a running job is not counted yet")
  local only = T.begin({ map = 3 })
  T.add(only, row{ id = 1, name = "Grey", class = 7, quality = 0, from = { drop(nil, 50) } })
  T.step(only)
  eq(T.model({ ready = true, map = 3, tab = only }).empty, T.WORDS.allOut, "everything left out: the line says to press a box")
end

-- 3. the shipped data ------------------------------------------------------------------------------------------------
local K = _G.KoboldDB
local Cp = K.part("Compendium")
if not ok(type(Cp) == "table" and Cp.listsCurrent() == true, "the Compendium part is installed and its lists current") then finish() end
local ZONES = { { 1458, "Undercity" }, { 1454, "Orgrimmar" }, { 1413, "The Barrens" }, { 1422, "Western Plaguelands" } }
local RULE = {
  world = function(r) return r.world and r.droppers > 0 and r.sellers == 0 end,
  junk = function(r) return r.quality == 0 end,
  books = function(r) return r.class == 9 and r.subclass == 0 and r.sellers > 0 and r.droppers == 0 end,
  vgear = function(r) return (r.class == 2 or r.class == 4) and (r.quality or 1) <= 1 and r.sellers > 0 and r.droppers == 0
    and not (r.class == 2 and (r.subclass == 14 or r.subclass == 20)) end,
  rare = function(r) return r.sellers == 0 and (r.best == nil or r.best < 5) end,
}
local ORDER = { "world", "junk", "books", "vgear", "rare" }
local CHANGED = {}
local barrens
for _, z in ipairs(ZONES) do
  HZ.reset() PD.reset() T.reset()
  local job = HZ.start(z[1])
  local maxAdd, lastTotal, maxSort, tabSteps = 0, 0, 0, 0
  local held = false
  while true do
    local phase = job.phase
    local more = job.step()
    if job.tab then
      if job.tab.total - lastTotal > maxAdd then maxAdd = job.tab.total - lastTotal end
      lastTotal = job.tab.total
      if phase == "tab" then
        tabSteps = tabSteps + 1
        if (job.tab.lastSorted or 0) > maxSort then maxSort = job.tab.lastSorted end
        if more and job.tab.buckets then held = true end
      end
    end
    if not more then break end
  end
  ok(job.ready, z[2] .. ": the job ends")
  local tab = job.tab
  if not ok(type(tab) == "table" and tab.ready, z[2] .. ": the job made this tab's part") then finish() end
  eq(job.tabFailed, nil, z[2] .. ": nothing failed")
  eq(tab.total, #job.all, z[2] .. ": every row of the job was handed to the tab")
  ok(maxAdd <= HZ.ROW_SLICE, z[2] .. ": no step handed the tab more than " .. HZ.ROW_SLICE .. " rows (most: " .. maxAdd .. ")")
  ok(maxSort <= math.max(T.SORT_SLICE, tab.biggest), z[2] .. ": no ordering step sorted more than " .. T.SORT_SLICE
    .. " rows or one bucket (most: " .. maxSort .. ", the biggest bucket " .. tab.biggest .. ")")
  eq(tab.buckets, nil, z[2] .. ": the tab's working tables are let go")
  -- every row in exactly one group, by the rules read back
  local n = { shown = 0, world = 0, junk = 0, books = 0, vgear = 0, rare = 0 }
  local bad, vendorRow, noSource = 0, 0, 0
  for _, r in ipairs(job.all) do
    local want
    for _, g in ipairs(ORDER) do if RULE[g](r) then want = g break end end
    if r.out ~= want then bad = bad + 1 if bad <= 3 then say("  " .. r.name .. ": group " .. tostring(r.out) .. ", want " .. tostring(want)) end end
    n[r.out or "shown"] = n[r.out or "shown"] + 1
    if r.kind ~= "item" or r.vendor then vendorRow = vendorRow + 1 end
    if not (type(r.src) == "table" and (r.sellers > 0 or r.droppers > 0)) then noSource = noSource + 1 end
  end
  eq(bad, 0, z[2] .. ": every row is in the group its rule says")
  -- SI1: "Quest" by the quest flag, not by class 12 alone; the rows whose category the old rule gave otherwise
  local wrongQuest, changed, changedNames = 0, 0, {}
  for _, r in ipairs(job.all) do
    local wantQuest = r.bonding == 4 or r.startsQuest == true or (r.class == 12 and r.sellers == 0)
      or (r.class ~= 12 and r.quest == true)
    if (r.cat == "quest") ~= (wantQuest == true) then wrongQuest = wrongQuest + 1 end
    local old = (r.quest == true or r.class == 12) and "quest" or r.cat
    if old ~= r.cat then
      changed = changed + 1
      if #changedNames < 8 then changedNames[#changedNames + 1] = r.name .. " -> " .. r.cat end
    end
  end
  eq(wrongQuest, 0, z[2] .. ": SI1: Quest is the quest flag, or class 12 no vendor here sells")
  CHANGED[z[2]] = changed
  if changed > 0 then say("  " .. z[2] .. ": " .. changed .. " rows no longer Quest: " .. table.concat(changedNames, "; ")) end
  -- SI2: no two rows show the same words for their name (name and tag), every view on
  for _, g in ipairs(T.OUTS) do T.toggle(g, true) end
  local shownAs, twins, tagged = {}, 0, 0
  for _, r in ipairs(T.model(job).rows) do
    local w = T.show(r)
    local key = r.name .. (w.tag and (" (" .. w.tag .. ")") or "")
    if w.tag then
      tagged = tagged + 1
      if tagged <= 6 then say("    " .. key) end
    end
    if shownAs[key] then twins = twins + 1 if twins <= 3 then say("  twin: " .. key) end end
    shownAs[key] = true
  end
  T.reset()
  eq(twins, 0, z[2] .. ": SI2: no two rows shown under the same words (" .. tagged .. " rows tagged)")
  say("  " .. z[2] .. ": " .. tagged .. " rows tagged (same-named), " .. changed .. " rows changed category (SI1)")
  eq(vendorRow, 0, z[2] .. ": every row is an item, never a vendor")
  eq(noSource, 0, z[2] .. ": every row names a creature of the zone that sells or drops it")
  eq(n.shown + n.world + n.junk + n.books + n.vgear + n.rare, #job.all, z[2] .. ": the groups add up to every row")
  local m = T.model(job)
  eq(m.shown, n.shown, z[2] .. ": All is the rows shown by default") eq(#m.rows, n.shown, z[2] .. ": and lists them")
  eq(m.world, n.world, z[2] .. ": the world drops counted") eq(m.total, #job.all, z[2] .. ": the total")
  eq(T.count(job), n.shown, z[2] .. ": the tab's number")
  local offs = {}
  for _, o in ipairs(m.offs) do offs[o.key] = o.n end
  for _, g in ipairs(T.OUTS) do eq(offs[g] or 0, n[g], z[2] .. ": the left-out group " .. g .. " counted") end
  -- the order holds, and nothing left out is listed
  local unordered, leaked = 0, 0
  for i, r in ipairs(m.rows) do
    if r.out ~= nil then leaked = leaked + 1 end
    if i > 1 and T.less(r, m.rows[i - 1]) then unordered = unordered + 1 end
  end
  eq(unordered, 0, z[2] .. ": All's rows are in order") eq(leaked, 0, z[2] .. ": nothing left out is listed by default")
  -- the chips: the numbers add up, a chip lists only its kind
  local sum, chipText = 0, {}
  for i, c in ipairs(m.chips) do
    if i > 1 then
      sum = sum + c.n
      chipText[#chipText + 1] = c.label .. " " .. c.n
      T.setChip(c.key)
      local v0 = T.visits
      local cm = T.model(job)
      local wrong = 0
      for _, r in ipairs(cm.rows) do if r.cat ~= c.key then wrong = wrong + 1 end end
      eq(#cm.rows, c.n, z[2] .. ": the chip " .. c.key .. " lists its number") eq(wrong, 0, z[2] .. ": and only its kind")
      ok(T.visits - v0 <= #tab.cats[c.key], z[2] .. ": that press looked at no more rows than its kind holds ("
        .. (T.visits - v0) .. " of " .. #tab.cats[c.key] .. ")")
      ok(c.n > 0, z[2] .. ": no chip with nothing")
    end
  end
  eq(sum, m.shown, z[2] .. ": the kinds add up to All")
  T.setChip("all")
  -- each group pressed adds exactly its rows
  local groupText = {}
  for _, g in ipairs(T.OUTS) do
    T.toggle(g, true)
    local gm = T.model(job)
    local extra = 0
    for _, r in ipairs(gm.rows) do if r.out == g then extra = extra + 1 elseif r.out ~= nil then extra = -99999 end end
    eq(extra, n[g], z[2] .. ": pressing " .. g .. " adds exactly its rows") eq(#gm.rows, n.shown + n[g], z[2] .. ": to All's")
    T.toggle(g, false)
    groupText[#groupText + 1] = g .. " " .. n[g]
  end
  for _, g in ipairs(T.OUTS) do T.toggle(g, true) end
  local v0 = T.visits
  local am = T.model(job)
  local listable = #job.all
  eq(#am.rows, listable, z[2] .. ": every group on (World drops too, MF2) lists every row")
  ok(T.visits - v0 <= listable, z[2] .. ": the largest list looked at " .. (T.visits - v0) .. " rows, no more than it holds (" .. listable .. ")")
  v0 = T.visits
  T.model(job)
  eq(T.visits - v0, 0, z[2] .. ": the same view asked again looks at no row")
  T.reset()
  say(("%s: %d rows; shown by default %d (%s); left out: %s; world drops %d; %d ordering steps, the biggest bucket %d rows")
    :format(z[2], #job.all, n.shown, table.concat(chipText, ", "), table.concat(groupText, ", "), n.world, tabSteps, tab.biggest))
  if z[1] == 1413 then barrens = { job = job, n = n } end
end

-- 5. a failing part costs the tab alone ------------------------------------------------------------------------------
do
  HZ.reset() PD.reset()
  local profsBefore = #barrens.job.profs
  local realAdd = T.add
  local calls = 0
  T.add = function(tab, r) calls = calls + 1 if calls == 5 then error("made to fail") end return realAdd(tab, r) end
  local job = HZ.start(1413)
  while job.step() do end
  T.add = realAdd
  ok(job.ready, "a job whose Items-tab part fails still ends")
  eq(job.tab, nil, "its tab part is dropped") ok(tostring(job.tabFailed):find("made to fail", 1, true), "and the reason kept")
  eq(#job.profs, profsBefore, "its profession lines are as before") eq(#job.all, #barrens.job.all, "and its item rows")
  eq(T.model(job).empty, T.WORDS.noData, "the tab then says no data yet")
  HZ.reset() PD.reset()
end

finish()
