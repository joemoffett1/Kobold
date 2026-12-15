-- HubCardsData.lua (slice S05, ticket M1-064): the model behind "Your quests", the hub's right-hand column.
-- Made-up quests only (tests/lua/fixtures_logic.lua plus the quests below): no name, id or place here is a game fact.
-- The real logic files are loaded (Rules .. View, Panel, State), so the rows come through View.rows, Panel.logSplit,
-- Panel.groups and Panel.logCount exactly as in the addon. No client, no frame.
--   luajit tests/lua/hubcards_test.lua KoboldsCandle      (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")
local ok, eq = F.check, F.eq

local NS = F.load(dir, { "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View", "State", "Panel", "HubCardsData" })
local H, V, M, Panel, State = NS.HubCardsData, NS.View, NS.Model, NS.Panel, NS.State
ok(type(H) == "table" and H.STUB == nil, "HubCardsData is filled: STUB is gone")

-- ---------------------------------------------------------------- the made-up quests
-- "Dusty Plains" (m1411) is the zone shown. Npc 1 (Camp Leader) stands there at 40, 60; npc 4 (Mountain Smith) in
-- Snowy Peaks (m1426). A quest handed in to npc 1 is "here"; one handed in to npc 4 with nothing on this map is
-- "elsewhere" (View.lua's rule).
local HERE_ENDS = { npc = { 1 }, object = {} }
local AWAY = { home = "m1426", starts = { npc = { 4 }, object = {}, item = {} }, ends = { npc = { 4 }, object = {} } }
local defs = {
  [6001] = { name = "Clear the Ridge", level = 18, reward = { money = 7500 } },
  [6002] = { name = "Count the Crates", level = 19 },
  [6003] = { name = "Five Errands", level = 20, reward = { money = 120 },
             objectives = { { kind = "npc", id = 8, n = 6 }, { kind = "item", id = 4, n = 15 }, { kind = "object", id = 1, n = 1 },
                            { kind = "npc", id = 2, n = 1 }, { kind = "npc", id = 3, n = 2 } } },
  [6004] = { name = "Nothing To Do", level = 17 },                                  -- no objective at all
  [6005] = { name = "Lost Receiver", level = 16, ends = { npc = {}, object = {} } },  -- the data knows no hand-in
  [6011] = { name = "Peak Delivery", level = 21, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends },
  [6012] = { name = "Peak Patrol", level = 22, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends },
  -- elsewhere, with three objectives none of which is on this zone's map (npc 4 stands in Snowy Peaks; the data has
  -- no npc 9904 and no item 9905); the game's lines below say one is finished
  [6013] = { name = "Peak Tally", level = 23, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends,
             objectives = { { kind = "npc", id = 4, n = 4 }, { kind = "item", id = 9905, n = 2 }, { kind = "npc", id = 9904, n = 1 } } },
  -- two quests of one name, one here and one elsewhere
  [6101] = { name = "Twin Trouble", level = 15 },
  [6102] = { name = "Twin Trouble", level = 25, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends },
  -- a quest the data marks "not in the game yet"
  [6300] = { name = "Marked Missing", level = 14 },
  -- handed in to npc 4, who stands in Snowy Peaks only; the game's log files it under Dusty Plains (so it is "here")
  [6006] = { name = "Far Receiver", level = 18, ends = { npc = { 4 }, object = {} } },
  -- an objective whose count the data does not know (no n) and the game gives no line for
  [6008] = { name = "Count Unknown", level = 18, objectives = { { kind = "npc", id = 8 } } },
  -- two quests of one name the data has for the other side's view only (Alliance), held by this Horde character
  [6401] = { name = "Other Twins", level = 15, side = "A", races = { [1] = true, [3] = true } },
  [6402] = { name = "Other Twins", level = 17, side = "A", races = { [1] = true, [3] = true } },
}
-- forty for the full log: twenty here (ten ready), twenty elsewhere (five ready)
for i = 0, 39 do
  local d = { name = "Forty " .. i, level = 10 + (i % 10) }
  if i >= 20 then d.home, d.starts, d.ends = AWAY.home, AWAY.starts, AWAY.ends end
  defs[6200 + i] = d
end
F.extend(NS.DB, defs)
NS.DB.notInGame = function(id) if id == 6300 then return "certain" end return nil end
NS.Chains.reset(); M.clearCache(); M.resetHubs(); V.reset()
-- Panel reads a quest through the quest page's reader (QuestSheet.lua, a drawing file not loaded here): its stand-in
NS.QuestSheet = { quest = function(id, e) return NS.DB.quest(id, e and e.side) end }

-- the game's own objective lines for 6003 (env.objectives): Boar 6 / 6 done, Boar Tusk 14 / 15, Notice Board 0 / 1,
-- Camp Scout 1 / 1 done, Far Hermit 0 / 2
local GAME = {
  [6003] = {
    { text = "Boar slain: 6/6", type = "monster", need = 6, have = 6, finished = true },
    { text = "Boar Tusk: 14/15", type = "item", need = 15, have = 14, finished = false },
    { text = "Notice Board: 0/1", type = "object", need = 1, have = 0, finished = false },
    { text = "Camp Scout slain: 1/1", type = "monster", need = 1, have = 1, finished = true },
    { text = "Far Hermit slain: 0/2", type = "monster", need = 2, have = 0, finished = false },
  },
  [6013] = {
    { text = "Mountain Smith spoken to: 4/4", type = "monster", need = 4, have = 4, finished = true },
    { text = "Peak Ore: 1/2", type = "item", need = 2, have = 1, finished = false },
    { text = "Peak Lynx slain: 0/1", type = "monster", need = 1, have = 0, finished = false },
  },
}
local function envWith(log, over)
  local e = F.env({ log = log, objectives = function(id) return GAME[id] or {} end, logCap = F.NIL })
  for k, v in pairs(over or {}) do if v == F.NIL then e[k] = nil else e[k] = v end end
  V.reset()
  return e
end
local function state()
  local st = State.new({})
  st.zone = "m1411"           -- the old list's own default: "In your log, elsewhere" folded (State.new)
  return st
end
local function group(m, key) for _, g in ipairs(m.groups) do if g.key == key then return g end end return nil end
local function keys(m) local t = {} for i, g in ipairs(m.groups) do t[i] = g.key end return table.concat(t, ",") end
local function chipN(m) local t = {} for _, c in ipairs(m.chips) do t[c.key] = c.n end return t end
local function cardOf(m, id)
  for _, g in ipairs(m.groups) do for _, c in ipairs(g.cards or {}) do if c.quest == id then return c end end end
  return nil
end
local function countAll(m)
  local n = 0
  for _, g in ipairs(m.groups) do if g.key ~= "goals" then n = n + #(g.cards or g.rows or {}) end end
  return n
end

-- ---------------------------------------------------------------- a log of 0
H.reset()
do
  local m = H.model(state(), envWith({}, { logCap = 40 }))
  eq(m.title, "Your quests", "0: the title")
  eq(m.held, 0, "0: nothing held")
  eq(m.count, "0 of 40 in your log", "0: the count line with the cap the env reports")
  eq(#m.groups, 0, "0: no group")
  eq(m.empty, "Your quest log is empty.", "0: the empty line")
  local n = chipN(m)
  ok(n.all == 0 and n.done == 0 and n.todo == 0, "0: the three chips at 0")
  eq(m.allFolded, false, "0: no card, so not all folded")
end
do
  local m = H.model(state(), envWith(F.NIL))
  ok(m.known == false and m.count == nil and m.empty == "Your quest log has not been read yet.",
    "a log the env does not know: no count line, the not-read line")
end

-- ---------------------------------------------------------------- a log of 1
do
  local m = H.model(state(), envWith({ [6002] = "active" }))
  eq(m.held, 1, "1: one held")
  eq(m.cap, nil, "1: no cap when the env reports none")
  eq(m.count, "1 in your log", "1: the count line says no number it does not have")
  eq(keys(m), "todo", "1: one group, Still to do here")
  local g = group(m, "todo")
  ok(g and g.title == "Still to do here" and g.n == 1 and #g.cards == 1 and g.cards[1].quest == 6002, "1: one card")
end

-- ---------------------------------------------------------------- a log of 7: 2 ready here, 3 to do here, 2 elsewhere
local LOG7 = { [6001] = "ready", [6005] = "ready", [6002] = "active", [6003] = "active", [6004] = "active",
  [6011] = "ready", [6012] = "active" }
do
  local st = state()
  local env = envWith(LOG7, { logCap = 40 })
  local m = H.model(st, env)
  eq(m.held, 7, "7: seven held")
  eq(m.count, "7 of 40 in your log", "7: the count line")
  eq(keys(m), "ready,todo,elseReady,else", "7: the four groups in order: here (ready, to do), then elsewhere (ready, to do)")
  local ready, todo, away, awayReady = group(m, "ready"), group(m, "todo"), group(m, "else"), group(m, "elseReady")
  eq(ready and ready.title, "Ready to hand in here", "the ready group's title")
  eq(ready and ready.tone, "good", "the ready group's tone")
  eq(ready and ready.n, 2, "7: two ready to hand in")
  local allDone = true
  for _, c in ipairs(ready and ready.cards or {}) do if not (c.done and c.mark == "turnin") then allDone = false end end
  ok(allDone, "every card under Ready to hand in is done, mark turnin")
  eq(todo and todo.n, 3, "7: three to do here")
  local noneDone = true
  for _, c in ipairs(todo and todo.cards or {}) do if c.done or c.mark ~= "progress" then noneDone = false end end
  ok(noneDone, "no card under Still to do here is done; mark progress")
  eq(away and away.title, "Still to do, elsewhere", "the group of the quests still to do elsewhere: its title")
  eq(away and away.n, 1, "7: one still to do elsewhere")
  ok(away and away.rows and away.cards == nil and away.tone == nil, "elsewhere: plain rows, no cards")
  local r1 = away and away.rows[1]
  ok(r1 and r1.quest == 6012 and r1.zone == "Snowy Peaks" and r1.zoneKey == "m1426" and type(r1.name) == "string" and r1.level ~= nil and r1.done == false,
    "an elsewhere row: quest, name, its zone's name and key, level, not done")
  ok(away and #away.zones == 1 and away.zones[1].mixed == true and away.zones[1].name == nil and away.zones[1].n == 1 and r1.showZone == true,
    "elsewhere: one zone with one quest: no zone heading (a block with no name), the row says its zone (showZone)")
  -- ready to hand in, elsewhere: its own group, green as the ready cards, each row with where it is handed in
  eq(awayReady and awayReady.title, "Ready to hand in, elsewhere", "the group of the quests ready elsewhere: its title")
  ok(awayReady and awayReady.n == 1 and awayReady.tone == "good" and awayReady.cards == nil and awayReady.zones == nil, "7: one ready elsewhere, plain rows, tone good")
  local rr = awayReady and awayReady.rows[1]
  ok(rr and rr.quest == 6011 and rr.done == true and rr.mark == "turnin" and rr.progress == nil, "a ready row: done, mark turnin, no progress figure")
  ok(rr and rr.handIn and rr.handIn.who == "Mountain Smith" and rr.handIn.at and rr.handIn.at.zone == "m1426" and rr.handIn.place == "Snowy Peaks",
    "a ready row says where it is handed in: who, the place in words, the spot on his own map ("
    .. tostring(rr and rr.handIn and rr.handIn.who) .. ", " .. tostring(rr and rr.handIn and rr.handIn.place) .. ")")
  ok(r1 and r1.handIn == nil, "a row still to do carries no hand-in")
  eq(away and away.folded, false, "elsewhere is OPEN although the old list's state has it folded")
  ok(st.folded.elsewhere == true, "(the state given does have elsewhere folded)")
  -- the old list, from the same state, has emptied the group: what the hub must not copy
  local items = Panel.items(st, env)
  local oldRows, under = 0, false
  for _, it in ipairs(items) do
    if it.kind == "head" then under = it.key == "elsewhere"
    elseif it.kind == "row" and under then oldRows = oldRows + 1 end
  end
  eq(oldRows, 0, "(Panel.items, the old list, shows no elsewhere row while folded)")
  -- the chips (CHIP_SCOPE "all", 2026-12-14): All = every held quest; Done = every quest ready, here and elsewhere;
  -- To do = every quest still to do: each chip is the sum of the headings it shows
  local n = chipN(m)
  eq(n.all, m.held, "7: All counts every quest of the header's count")
  eq(n.done, 3, "7: Done counts the quests ready to hand in, here (2) and elsewhere (1)")
  eq(n.todo, 4, "7: To do counts the quests still to do, here (3) and elsewhere (1)")
  eq(n.done, ready.n + awayReady.n, "7: Done is the two ready headings' counts")
  eq(n.todo, todo.n + away.n, "7: To do is the two to-do headings' counts")
  eq(n.all, n.done + n.todo, "7: All = Done + To do")
  -- the reading until 2026-12-14 (the mock-up's picture), one word away
  H.CHIP_SCOPE = "here"
  local nh = chipN(H.model(st, env))
  ok(nh.all == 7 and nh.done == 2 and nh.todo == 3, "7, CHIP_SCOPE \"here\": Done and To do count this zone's cards only (the picture's 7, 2, 3)")
  H.CHIP_SCOPE = "all"
  eq(countAll(m), m.held, "7: every held quest is reachable (a card or a row)")
  -- full titles: never cut by the model
  eq(cardOf(m, 6003).name, "Five Errands", "the full title")
  -- XP and money
  local c1 = cardOf(m, 6001)
  ok(c1 and c1.money == 7500 and type(c1.xp) == "number" and c1.xp > 0, "a card's xp and money (copper)")
  eq(cardOf(m, 6002).money, nil, "no money reward: no money")
  -- hand in
  local h = c1 and c1.handIn
  ok(h and h.who == "Camp Leader" and h.link and h.link.kind == "creature" and h.link.id == 1,
    "a ready card's hand-in: who, and the creature's page")
  ok(h and h.at and h.at.zone == "m1411" and h.at.x == 40 and h.at.y == 60, "the hand-in's place on the map, 0 to 100")
  eq(h and h.place, "Dusty Plains", "the hand-in's place in words (the zone, the fixture has no hub)")
  local lost = cardOf(m, 6005)
  ok(lost and lost.done == true and lost.handIn == nil, "a ready quest whose hand-in the data lacks: no hand-in at all")
  -- a quest with no objective
  local none = cardOf(m, 6004)
  ok(none and type(none.objectives) == "table" and #none.objectives == 0, "a quest with no objective: an empty list")
  -- nothing in the model can be called
  local fns = 0
  local function walk(t, seen)
    if seen[t] then return end
    seen[t] = true
    for k, v in pairs(t) do
      if type(v) == "function" or type(k) == "function" then fns = fns + 1 end
      if type(v) == "table" then walk(v, seen) end
    end
  end
  walk(m, {})
  eq(fns, 0, "the model carries no function (no action: accept, hand in, share, abandon or track)")
  -- the state's search text, marker filter and folds are not read
  st.find, st.folded = "Count", { log = true, ready = true, elsewhere = true }
  local m2 = H.model(st, env)
  eq(countAll(m2), 7, "the old list's search text and folds change nothing")
end

-- ---------------------------------------------------------------- five objectives, some done
do
  local m = H.model(state(), envWith(LOG7))
  local c = cardOf(m, 6003)
  local o = c and c.objectives or {}
  eq(#o, 5, "five objectives, every one listed")
  ok(o[1] and o[1].done == true and o[1].have == 6 and o[1].need == 6 and o[1].count == "6 / 6", "1: done, 6 / 6")
  ok(o[2] and o[2].done == false and o[2].have == 14 and o[2].need == 15 and o[2].count == "14 / 15" and o[2].text == "Boar Tusk",
    "2: Boar Tusk 14 / 15, not done")
  ok(o[3] and o[3].done == false and o[3].count == "0 / 1", "3: 0 / 1")
  ok(o[4] and o[4].done == true, "4: done")
  ok(o[5] and o[5].done == false and o[5].count == "0 / 2", "5: 0 / 2")
  local p1 = o[1] and o[1].place
  ok(p1 and p1.text == "Dusty Plains" and p1.at and p1.at.zone == "m1411" and p1.at.x == 30 and p1.at.y == 30,
    "1: the place, in words and on the map (" .. tostring(p1 and p1.text) .. ")")
  local p2 = o[2] and o[2].place
  eq(p2 and p2.text, "Boar, Dusty Plains", "2: an item's place names whom it drops from")
  ok(o[3].place and o[3].place.at and o[3].place.at.x == 79, "3: the object's place")
  ok(o[5].place and o[5].place.at and o[5].place.at.x == 80, "5: the hermit's place")
  -- the counts move with the game's lines (no cache)
  GAME[6003][2] = { text = "Boar Tusk: 15/15", type = "item", need = 15, have = 15, finished = true }
  local again = cardOf(H.model(state(), envWith(LOG7)), 6003)
  ok(again and again.objectives[2].done == true and again.objectives[2].count == "15 / 15", "a new count is read on the next model")
  GAME[6003][2] = { text = "Boar Tusk: 14/15", type = "item", need = 15, have = 14, finished = false }
end

-- ---------------------------------------------------------------- a log of 40
do
  local log = {}
  for i = 0, 39 do log[6200 + i] = ((i < 20 and i < 10) or (i >= 20 and i < 25)) and "ready" or "active" end
  local m = H.model(state(), envWith(log, { logCap = 40 }))
  eq(m.held, 40, "40: forty held")
  eq(m.count, "40 of 40 in your log", "40: the count line")
  eq(group(m, "ready").n, 10, "40: ten ready here")
  eq(group(m, "todo").n, 10, "40: ten to do here")
  eq(group(m, "elseReady").n, 5, "40: five ready elsewhere, as plain rows")
  eq(group(m, "else").n, 15, "40: fifteen still to do elsewhere, as plain rows")
  local z = group(m, "else").zones
  ok(#z == 1 and z[1].name == "Snowy Peaks" and z[1].key == "m1426" and z[1].zone == "m1426" and z[1].n == 15 and #z[1].rows == 15 and z[1].mixed == nil,
    "40: fifteen in one zone: that zone's heading, with its count")
  local said = 0
  for _, r in ipairs(group(m, "else").rows) do if r.showZone then said = said + 1 end end
  eq(said, 0, "40: a row under its zone's heading does not say the zone again")
  local n = chipN(m)
  ok(n.all == 40 and n.done == 15 and n.todo == 25, "40: the chips 40, 15, 25 (" .. n.all .. ", " .. n.done .. ", " .. n.todo .. ")")
  eq(countAll(m), 40, "40: every quest reachable")
  -- the chips choose
  ok(H.setChip("done"), "setChip done")
  local d = H.model(state(), envWith(log))
  eq(keys(d), "ready,elseReady", "Done: the two ready groups, here and elsewhere")
  eq(countAll(d), 15, "Done: fifteen, the chip's own count")
  eq(chipN(d).done, 15, "Done: the chip says 15")
  eq(d.chip, "done", "the model says which chip")
  ok(H.setChip("todo"), "setChip to do")
  local t = H.model(state(), envWith(log))
  eq(keys(t), "todo,else", "To do: the two to-do groups, here and elsewhere")
  eq(countAll(t), 25, "To do: twenty-five, the chip's own count")
  -- CHIP_SCOPE "here": the chips choose this zone's cards only, the elsewhere groups show under All alone
  H.CHIP_SCOPE = "here"
  H.setChip("done")
  local dh = H.model(state(), envWith(log))
  ok(keys(dh) == "ready" and countAll(dh) == 10 and chipN(dh).done == 10, "CHIP_SCOPE \"here\", Done: only Ready to hand in here, ten cards")
  H.setChip("todo")
  local th = H.model(state(), envWith(log))
  ok(keys(th) == "todo" and countAll(th) == 10 and chipN(th).todo == 10, "CHIP_SCOPE \"here\", To do: only Still to do here, ten cards")
  H.setChip("all")
  eq(keys(H.model(state(), envWith(log))), "ready,todo,elseReady,else", "CHIP_SCOPE \"here\", All: the four groups all the same")
  H.CHIP_SCOPE = "all"
  H.setChip("todo")
  local okC, why = H.setChip("nope")
  ok(okC == false and type(why) == "string" and H.chip() == "todo", "a chip nobody has is refused; the chip stays")
  H.setChip("all")
end
do
  ok(H.setChip("done"), "setChip done (a log with nothing ready)")
  local m = H.model(state(), envWith({ [6002] = "active" }))
  ok(#m.groups == 0 and m.empty == "Nothing is ready to hand in.", "Done with nothing ready: no group, its own empty line")
  H.CHIP_SCOPE = "here"
  eq(H.model(state(), envWith({ [6002] = "active" })).empty, "Nothing here is ready to hand in.", "CHIP_SCOPE \"here\": the empty line says \"here\"")
  H.CHIP_SCOPE = "all"
  -- a quest ready elsewhere and nothing ready here: Done is not empty (it was, while Done counted this zone only)
  local e = H.model(state(), envWith({ [6002] = "active", [6011] = "ready" }))
  ok(keys(e) == "elseReady" and chipN(e).done == 1 and #group(e, "elseReady").rows == 1, "Done with one ready elsewhere and none here: that row shows")
  H.setChip("all")
end

-- ---------------------------------------------------------------- folding
H.reset()
do
  local function model() return H.model(state(), envWith(LOG7)) end
  local m = model()
  ok(cardOf(m, 6002).folded == false and m.allFolded == false, "cards start open")
  local okF, now = H.fold(6002)
  ok(okF == true and now == true, "fold one: kept, folded")
  m = model()
  ok(cardOf(m, 6002).folded == true and cardOf(m, 6003).folded == false, "fold one: that card alone is folded")
  ok(select(2, H.fold(6002)) == false and model() and cardOf(model(), 6002).folded == false, "fold again: open")
  ok(H.fold("x") == false, "fold refuses what is no quest")
  -- a group
  local okG, gnow = H.foldGroup("todo")
  ok(okG == true and gnow == true and group(model(), "todo").folded == true, "fold a group")
  ok(#group(model(), "todo").cards == 3, "a folded group still carries its cards (the drawing hides them)")
  H.foldGroup("todo", false)
  eq(group(model(), "todo").folded, false, "open the group again")
  ok(H.foldGroup("nope") == false, "a group nobody has is refused")
  -- all
  ok(H.foldAll(true), "Minimize all")
  m = model()
  local allF = true
  for _, g in ipairs(m.groups) do for _, c in ipairs(g.cards or {}) do if not c.folded then allF = false end end end
  ok(allF and m.allFolded == true, "every card folded; the button reads Open all")
  eq(group(m, "else").folded, false, "Minimize all leaves the elsewhere rows reachable")
  H.fold(6003, false)
  m = model()
  ok(cardOf(m, 6003).folded == false and cardOf(m, 6002).folded == true and m.allFolded == false,
    "one card opened after Minimize all: only that one")
  H.foldAll(false)
  m = model()
  ok(cardOf(m, 6002).folded == false and cardOf(m, 6003).folded == false and m.allFolded == false, "Open all")
  -- kept between models (the session), forgotten by reset
  H.fold(6001, true); H.foldGroup("else", true)
  ok(cardOf(model(), 6001).folded == true and group(model(), "else").folded == true, "folds are kept from one model to the next")
  local okR, nowR = H.foldGroup("elseReady", true)
  ok(okR == true and nowR == true and group(model(), "elseReady").folded == true and #group(model(), "elseReady").rows == 1,
    "the ready group elsewhere folds too (its rows stay in the model)")
  H.reset()
  ok(cardOf(model(), 6001).folded == false and group(model(), "else").folded == false and group(model(), "elseReady").folded == false, "reset forgets them")
end

-- ---------------------------------------------------------------- same-named quests carry their tag
do
  local env = envWith({ [6101] = "active", [6102] = "active" })
  local m = H.model(state(), env)
  local here = cardOf(m, 6101)
  local away = group(m, "else") and group(m, "else").rows[1]
  ok(here and away and away.quest == 6102, "the two quests of one name: a card here, a row elsewhere")
  local a, b = here and here.name or "", away and away.name or ""
  ok(a ~= b and a:find("^Twin Trouble %(") and b:find("^Twin Trouble %("),
    "each carries its tag (" .. a .. " / " .. b .. ")")
  eq(a, (M.taggedName(6101, env)), "the tag is Model.taggedName's")
  -- (review SF6, B2-9) with the shelf's data there, the names are HubShelfData.listNames' over the column's OWN list
  -- (the S11 MF1 fix): asked once with the quests the column shows and no other, and each entry takes its name, base
  -- and tag. A stand-in records what it was asked.
  local asked = {}
  NS.HubShelfData = { listNames = function(ids, e)
    local out = {}
    asked[#asked + 1] = table.concat(ids, ",")
    for _, id in ipairs(ids) do out[id] = { name = "Listed " .. id .. " (own)", base = "Listed " .. id, tag = "own" } end
    return out
  end }
  if type(H.reset) == "function" then H.reset() end
  local env2 = envWith({ [6101] = "active", [6102] = "active", [6001] = "active" })
  local m2 = H.model(state(), env2)
  NS.HubShelfData = nil
  local shownIds = {}
  for _, g in ipairs(m2.groups) do
    for _, c in ipairs(g.cards or {}) do if type(c.quest) == "number" then shownIds[#shownIds + 1] = c.quest end end
    for _, r in ipairs(g.rows or {}) do if type(r.quest) == "number" then shownIds[#shownIds + 1] = r.quest end end
    for _, z in ipairs(g.zones or {}) do for _, r in ipairs(z.rows or {}) do if type(r.quest) == "number" then shownIds[#shownIds + 1] = r.quest end end end
  end
  local function sorted(t)                       -- each id once (a group's rows are also in its zone blocks)
    local c, seen = {}, {}
    for _, x in ipairs(t) do if not seen[x] then seen[x] = true c[#c + 1] = x end end
    table.sort(c)
    return table.concat(c, ",")
  end
  local askedIds = {}
  for id in (asked[1] or ""):gmatch("%d+") do askedIds[#askedIds + 1] = tonumber(id) end
  eq(#asked, 1, "the list's names are asked for once a model")
  ok(#shownIds >= 3 and sorted(askedIds) == sorted(shownIds), "and for the quests the column shows, no other (" .. sorted(askedIds) .. " / " .. sorted(shownIds) .. ")")
  local c1, r2 = cardOf(m2, 6101), nil
  for _, g in ipairs(m2.groups) do
    for _, r in ipairs(g.rows or {}) do if r.quest == 6102 then r2 = r end end
    for _, z in ipairs(g.zones or {}) do for _, r in ipairs(z.rows or {}) do if r.quest == 6102 then r2 = r end end end
  end
  ok(c1 and c1.name == "Listed 6101 (own)" and c1.base == "Listed 6101" and c1.tag == "own", "a card takes the list's name, base and tag (" .. tostring(c1 and c1.name) .. ")")
  ok(r2 and r2.name == "Listed 6102 (own)" and r2.base == "Listed 6102" and r2.tag == "own", "a row elsewhere takes them too (" .. tostring(r2 and r2.name) .. ")")
  if type(H.reset) == "function" then H.reset() end
end

-- ---------------------------------------------------------------- "not in the game yet": a held one is shown
do
  local env = envWith({})
  ok(M.notInGameHidden(6300, env) == true, "(the rule hides 6300 when it is not held)")
  local m = H.model(state(), envWith({ [6300] = "active" }))
  ok(cardOf(m, 6300) ~= nil, "a quest marked not in the game yet that IS in the log is shown")
end

-- ---------------------------------------------------------------- a quest Candle has no data for
do
  local env = envWith({ [9999] = "ready" }, { logInfo = { [9999] = { name = "Mystery Errand", level = 12, header = "Dusty Plains" } } })
  local m = H.model(state(), env)
  local c = cardOf(m, 9999)
  ok(c and c.name == "Mystery Errand" and c.unknown == true and c.done == true and c.handIn == nil,
    "a held quest the data lacks: the game's name, ready, no hand-in line")
end

-- ---------------------------------------------------------------- tracked (data only) and goals
do
  local m = H.model(state(), envWith(LOG7, { tracked = { [6003] = true } }))
  ok(cardOf(m, 6003).tracked == true and cardOf(m, 6002).tracked == false, "tracked: true / false from env.tracked")
  m = H.model(state(), envWith(LOG7))
  eq(cardOf(m, 6003).tracked, nil, "tracked not known (env.tracked nil): nil, no box state invented")
  NS.Goals = { list = function() return { 6011 } end }
  m = H.model(state(), envWith(LOG7))
  eq(keys(m), "goals,ready,todo,elseReady,else", "goals: the first group under All")
  local g = group(m, "goals")
  ok(g and g.title == "Goals" and g.n == 1 and g.rows[1].quest == 6011, "the goal's row")
  eq(chipN(m).all, 7, "goals are not counted in the chips")
  H.setChip("done")
  ok(group(H.model(state(), envWith(LOG7)), "goals") == nil, "goals only under All")
  H.setChip("all")
  NS.Goals = nil
end

-- ---------------------------------------------------------------- the partial log and no state
do
  local m = H.model(state(), envWith({ [6002] = "active" }, { logPartial = true, logCap = 40 }))
  eq(m.count, "1+ of 40 in your log", "the game says more are held than were read: 1+")
  local ok2, m2 = pcall(H.model, nil, envWith(LOG7))
  ok(ok2 and type(m2) == "table" and countAll(m2) == 7, "no state (no zone): every held quest still listed")
end

-- ================================================================ 2026-12-14: how far a quest is; the zones' order
-- ---------------------------------------------------------------- progress = objectives finished, of all
do
  local m = H.model(state(), envWith({ [6001] = "ready", [6003] = "active", [6004] = "active", [6008] = "active", [6013] = "active", [6012] = "active" }))
  local c = cardOf(m, 6003)
  ok(c and c.progress and c.progress.done == 2 and c.progress.of == 5, "progress: a card's objectives finished, of all (2 of 5)")
  local done = 0
  for _, o in ipairs(c.objectives) do if o.done then done = done + 1 end end
  ok(done == c.progress.done and #c.objectives == c.progress.of, "progress: the same figure the card's own list shows")
  eq(cardOf(m, 6001).progress, nil, "progress: a ready card carries none (it is done)")
  eq(cardOf(m, 6004).progress, nil, "progress: a quest with no objective carries none")
  local one = cardOf(m, 6008)
  ok(one and one.progress and one.progress.done == 0 and one.progress.of == 1, "progress: an objective with no count known still counts as one (0 of 1)")
  local rows = {}
  for _, r in ipairs(group(m, "else").rows) do rows[r.quest] = r end
  ok(rows[6013] and rows[6013].progress and rows[6013].progress.done == 1 and rows[6013].progress.of == 3,
    "progress: a row elsewhere says it too, from the game's own lines (1 of 3)")
  eq(rows[6012] and rows[6012].progress, nil, "progress: a row elsewhere with no objective carries none")
  -- it moves with the game's lines (no cache)
  GAME[6013][2] = { text = "Peak Ore: 2/2", type = "item", need = 2, have = 2, finished = true }
  local again
  for _, r in ipairs(group(H.model(state(), envWith({ [6013] = "active" })), "else").rows) do if r.quest == 6013 then again = r end end
  ok(again and again.progress.done == 2, "progress: a new count is read on the next model")
  GAME[6013][2] = { text = "Peak Ore: 1/2", type = "item", need = 2, have = 1, finished = false }
end

-- ---------------------------------------------------------------- "Still to do, elsewhere" by zone, in a stable order
do
  -- sixteen of the forty elsewhere quests (home Snowy Peaks). The game's log files some under other headers (words
  -- that name no zone are a group of their own, View.lua): six Snowy Peaks, three "Bog", three "Ash", one "Cove",
  -- one "Dunes"; two more are ready.
  local log, info = {}, {}
  local header = { [26] = "Bog", [27] = "Bog", [28] = "Bog", [29] = "Ash", [30] = "Ash", [31] = "Ash", [32] = "Dunes", [33] = "Cove" }
  for i = 20, 35 do
    log[6200 + i] = i >= 34 and "ready" or "active"
    if header[i] then info[6200 + i] = { name = "Forty " .. i, level = 10 + (i % 10), header = header[i] } end
  end
  local function zonesOf(m)
    local t = {}
    for _, z in ipairs(group(m, "else").zones) do t[#t + 1] = tostring(z.name) .. " " .. z.n end
    return table.concat(t, " | ")
  end
  local m = H.model(state(), envWith(log, { logInfo = info }))
  eq(keys(m), "elseReady,else", "zones: nothing here: the two elsewhere groups")
  eq(group(m, "elseReady").n, 2, "zones: two ready elsewhere")
  local g = group(m, "else")
  eq(g.n, 14, "zones: fourteen still to do elsewhere")
  eq(zonesOf(m), "Snowy Peaks 6 | Ash 3 | Bog 3 | Other zones 2",
    "zones: the zone with the most quests first, then by name; the zones with one quest together last")
  local z = g.zones
  ok(z[1].key == "m1426" and z[1].zone == "m1426" and z[1].mixed == nil and z[4].mixed == true and z[4].key == "others", "zones: each with its key; the last block is marked mixed")
  -- the flat list is the zones' rows in the zones' order
  local flat, inZones = {}, {}
  for _, r in ipairs(g.rows) do flat[#flat + 1] = r.quest end
  for _, zz in ipairs(z) do for _, r in ipairs(zz.rows) do inZones[#inZones + 1] = r.quest end end
  eq(table.concat(flat, ","), table.concat(inZones, ","), "zones: the group's flat rows are the zones' rows, in the zones' order")
  local others, own = {}, 0
  for _, r in ipairs(z[4].rows) do others[#others + 1] = tostring(r.zone) .. (r.showZone and "+" or "") end
  eq(table.concat(others, ","), "Cove+,Dunes+", "zones: the rows of the last block say their zone (showZone), by zone name")
  for i = 1, 3 do for _, r in ipairs(z[i].rows) do if r.showZone then own = own + 1 end end end
  eq(own, 0, "zones: a row under its own zone's heading does not")
  eq(zonesOf(H.model(state(), envWith(log, { logInfo = info }))), zonesOf(m), "zones: the same order on the next model")
  -- ZONE_MIN = 1: every zone its own heading
  local was = H.ZONE_MIN
  H.ZONE_MIN = 1
  local all = H.model(state(), envWith(log, { logInfo = info }))
  eq(zonesOf(all), "Snowy Peaks 6 | Ash 3 | Bog 3 | Cove 1 | Dunes 1", "zones, ZONE_MIN = 1: every zone has its own heading")
  local saidAny = false
  for _, r in ipairs(group(all, "else").rows) do if r.showZone then saidAny = true end end
  ok(not saidAny, "zones, ZONE_MIN = 1: no row repeats its zone")
  H.ZONE_MIN = was
  -- (review note 8) ONE zone with a single quest is not "Other zones 1" over one quest: it keeps its own heading, last
  local log1, info1 = {}, {}
  for id, st in pairs(log) do if id ~= 6232 then log1[id] = st end end        -- without the Dunes quest
  for id, x in pairs(info) do info1[id] = x end
  local one = H.model(state(), envWith(log1, { logInfo = info1 }))
  eq(zonesOf(one), "Snowy Peaks 6 | Ash 3 | Bog 3 | Cove 1", "zones: a lone zone with one quest keeps its own name (no \"Other zones 1\")")
  local oz = group(one, "else").zones[4]
  ok(oz and oz.key ~= "others" and oz.mixed == nil and #oz.rows == 1 and not oz.rows[1].showZone, "zones: and its row does not repeat the zone")
  -- same-named quests elsewhere keep their tags (Model.distinct through View's rows)
  local tw = H.model(state(), envWith({ [6102] = "active", [6101] = "active", [6012] = "active", [6013] = "active" }))
  local names = {}
  for _, r in ipairs(group(tw, "else").rows) do names[r.quest] = r.name end
  ok(names[6102] and names[6102] ~= cardOf(tw, 6101).name and names[6102]:find("Twin Trouble", 1, true) == 1,
    "zones: a quest elsewhere of the same name as one here keeps its tag (" .. tostring(names[6102]) .. " / " .. tostring(cardOf(tw, 6101).name) .. ")")
end

-- ================================================================ the review's cases (review-S05.md, SF6)
H.reset()
local HEADER = { [6006] = { name = "Far Receiver", level = 18, header = "Dusty Plains" } }

-- MF1: a ready quest whose hand-in person stands in another zone: who AND where (his own map)
do
  local m = H.model(state(), envWith({ [6006] = "ready" }, { logInfo = HEADER }))
  local c = cardOf(m, 6006)
  ok(c and c.done == true, "MF1: the quest is a ready card here")
  local h = c and c.handIn
  ok(h and h.who == "Mountain Smith" and h.link and h.link.id == 4, "MF1: who takes it back")
  eq(h and h.place, "Snowy Peaks", "MF1: the place is the zone he stands in")
  ok(h and h.at and h.at.zone == "m1426" and h.at.x == 50 and h.at.y == 50 and h.at.map == 1426,
    "MF1: at = his spot on his own map")
end

-- SF2: an other-side pair of one name: both tagged, apart
do
  local m = H.model(state(), envWith({ [6401] = "active", [6402] = "active" }))
  local a, b = cardOf(m, 6401), cardOf(m, 6402)
  local na, nb = a and a.name or "", b and b.name or ""
  ok(a and b and na ~= nb and na:find("^Other Twins %(") and nb:find("^Other Twins %("),
    "SF2: other-side quests of one name carry their tag (" .. na .. " / " .. nb .. ")")
end

-- SF3: every card and row has a key, unique in the model, a held goal included
do
  NS.Goals = { list = function() return { 6011, 6002 } end }
  local m = H.model(state(), envWith(LOG7))
  local seen, dup, missing = {}, 0, 0
  for _, g in ipairs(m.groups) do
    for _, it in ipairs(g.cards or g.rows or {}) do
      if type(it.key) ~= "string" then missing = missing + 1
      elseif seen[it.key] then dup = dup + 1 end
      if type(it.key) == "string" then seen[it.key] = true end
    end
  end
  ok(missing == 0 and dup == 0, "SF3: every card and row has a unique key")
  ok(seen["goal:6011"] and seen["row:6011"] and seen["goal:6002"] and seen["card:6002"],
    "SF3: a held goal is its goal row and its card or row, keyed apart")
  -- SF7: goals with no state are read, not error rows
  local m2 = H.model(nil, envWith(LOG7))
  local g = group(m2, "goals")
  local bad = 0
  for _, r in ipairs(g and g.rows or {}) do if r.missing or (r.line or ""):find("could not read", 1, true) then bad = bad + 1 end end
  ok(g and g.n == 2 and bad == 0, "SF7: no state: the goals are still read, no error row")
  NS.Goals = nil
end

-- SF4: another character's env (logKnown false) is not "empty"
do
  local m = H.model(state(), envWith({}, { logKnown = false, logCap = 40 }))
  ok(m.known == false and m.count == nil and m.empty == "Your quest log has not been read yet." and #m.groups == 0,
    "SF4: logKnown false: no count line, the not-read line")
end

-- the fields the drawing reads
do
  local log = { [6001] = "ready", [6002] = "failed", [201] = "active", [158] = "active", [302] = "active",
    [6008] = "active", [9998] = "active" }
  local env = envWith(log, { logInfo = { [9998] = { name = "Mystery Abroad", level = 30, header = "Snowy Peaks" } } })
  local m = H.model(state(), env)
  -- chain
  local ch = cardOf(m, 201)
  local vc = V.chain(NS.DB.quest(201, "H"), env)
  ok(vc and ch and ch.chain and ch.chain.at == vc.index and ch.chain.of == vc.count and ch.chain.of >= 2,
    "chain = { at, of } (" .. tostring(ch and ch.chain and ch.chain.at) .. "/" .. tostring(ch and ch.chain and ch.chain.of) .. ")")
  eq(cardOf(m, 6001).chain, nil, "no chain: nil")
  -- failed
  eq(cardOf(m, 6002) and cardOf(m, 6002).failed, true, "a failed quest: failed = true")
  eq(cardOf(m, 6001).failed, nil, "not failed: nil")
  -- xpEst and the text to draw
  local est = cardOf(m, 158)
  ok(est and est.xpEst == true and type(est.xpText) == "string" and est.xpText:sub(1, 1) == "~" and est.xpText:find("xp$"),
    "xpEst: the experience text carries ~ (" .. tostring(est and est.xpText) .. ")")
  local plain = cardOf(m, 6001)
  ok(plain.xpEst == nil and type(plain.xpText) == "string" and plain.xpText:sub(1, 1) ~= "~" and plain.xpText:find("xp$"),
    "not estimated: no ~ (" .. tostring(plain.xpText) .. ")")
  -- markColour: the game's yellow for a held quest, whatever the difficulty
  ok(plain.markColour == "yellow" and plain.colour ~= nil, "markColour: yellow (name colour " .. tostring(plain.colour) .. ")")
  local greenish = false
  for _, g in ipairs(m.groups) do for _, c in ipairs(g.cards or {}) do if c.colour ~= "yellow" then greenish = true end end end
  ok(greenish, "(a card whose name colour is not yellow exists, so markColour is told apart)")
  -- listed: a quest of another zone pulled here (its objective is on this map)
  local li = cardOf(m, 302)
  eq(li and li.listed, "Snowy Peaks", "listed: the zone the quest belongs to")
  -- an objective with no count
  local cu = cardOf(m, 6008)
  ok(cu and #cu.objectives == 1 and cu.objectives[1].count == nil and cu.objectives[1].need == nil,
    "an objective with no count known: count nil")
  -- an unknown quest filed under another zone: an else row with unknown
  local ur
  for _, r in ipairs(group(m, "else") and group(m, "else").rows or {}) do if r.quest == 9998 then ur = r end end
  ok(ur and ur.unknown == true and ur.name == "Mystery Abroad" and ur.zone == "Snowy Peaks",
    "an unknown quest of another zone: an else row, unknown, the game's name")
end

-- "Minimize all" is sticky: a quest taken after it arrives folded
do
  H.foldAll(true)
  local m = H.model(state(), envWith({ [6002] = "active", [6004] = "active" }))
  eq(cardOf(m, 6004).folded, true, "after Minimize all, a new card arrives folded")
  H.reset()
end

-- the objective places are kept, and forget() drops them
do
  -- worked out once; then the data's answer is taken away: the kept places stay until forget()
  local W = NS.Where
  local real = W.targets
  H.forget()
  local function place1() local c = cardOf(H.model(state(), envWith(LOG7)), 6003) return c and c.objectives[1].place end
  ok(place1() ~= nil, "(the place is there)")
  W.targets = function() return {} end
  ok(place1() ~= nil, "the places are worked out once and kept")
  H.forget()
  eq(place1(), nil, "forget() drops them")
  W.targets = real
  H.forget()
end

-- the file's own guard: a held quest is shown even if the rule were to say "hide"
do
  local real = M.notInGameHidden
  M.notInGameHidden = function() return true end
  local m = H.model(state(), envWith({ [6002] = "active" }))
  M.notInGameHidden = real
  ok(cardOf(m, 6002) ~= nil, "a held quest is never hidden by this file, whatever the rule answers")
end

-- ---------------------------------------------------------------- reputation (M1-089) and the hand-in's zone (M1-095)
do
  local realFaction = NS.DB.faction
  NS.DB.faction = function(id)
    if id == 77 then return "Ridge Clan" elseif id == 78 then return "Peak Guard" end
    return realFaction(id)
  end
  local one = { repReward = { { 76, 250 } }, src = {} }
  local t, all = H.repText(one, envWith({}))
  ok(t == "250 Camp Traders" and type(all) == "table" and #all == 1 and all[1] == "250 Camp Traders",
    "rep: one faction, its name and the amount (" .. tostring(t) .. ")")
  local three = { repReward = { { 78, 75 }, { 76, 250 }, { 77, 75 } }, src = {} }
  t, all = H.repText(three, envWith({}))
  eq(t, "250 Camp Traders +2", "rep: three factions, the biggest and \"+2\"")
  eq(table.concat(all or {}, " | "), "250 Camp Traders | 75 Ridge Clan | 75 Peak Guard", "rep: all three for the tooltip, the biggest first, then by faction")
  t, all = H.repText({ repReward = {}, src = {} }, envWith({}))
  ok(t == nil and all == nil, "rep: none, nothing")
  ok(H.repText(nil, envWith({})) == nil and H.repText({ src = {} }, envWith({})) == nil, "rep: no record, or a record with no reputation: nothing")
  eq(H.repText({ repReward = { { 76, 250 } }, src = { repReward = "classic" } }, envWith({})), "~250 Camp Traders",
    "rep: the original game's numbers (not seen in WoW Forever) keep their ~")
  eq(H.repText({ repReward = { { 76, -25 } }, src = {} }, envWith({})), "-25 Camp Traders", "rep: a loss keeps its minus")
  eq(H.repText({ repReward = { { 76, 1250 } }, src = { repReward = "game" } }, envWith({})), "1,250 Camp Traders", "rep: read in game: no mark, the thousands parted")
  -- (review L2) a loss is never hidden behind "+N": the biggest gain, then the biggest loss, then the rest's count
  local mixed = { repReward = { { 76, 100 }, { 77, -500 }, { 78, 25 } }, src = {} }
  local t3, all3, short3 = H.repText(mixed, envWith({}))
  eq(t3, "100 Camp Traders, -500 Ridge Clan +1", "rep: a gain and a loss: both named, the other one counted")
  eq(short3, "100, -500 rep +1", "rep: and short, both amounts")
  eq(table.concat(all3, " | "), "100 Camp Traders | 25 Peak Guard | -500 Ridge Clan", "rep: every faction in the tooltip")
  eq(H.repText({ repReward = { { 76, -25 }, { 77, -500 } }, src = {} }, envWith({})), "-500 Ridge Clan +1", "rep: only losses: the biggest loss leads")
  local _, _, s1 = H.repText(three, envWith({}))
  eq(s1, "250 rep +2", "rep: the short form, the amount and the count")
  -- (review L3) Wowhead's numbers keep the quest page's "W"
  local tw, aw, sw = H.repText({ repReward = { { 76, 250 }, { 77, 75 } }, src = { repReward = "wowhead" } }, envWith({}))
  ok(tw == "250 Camp Traders +1 W" and aw[2] == "75 Ridge Clan W" and sw == "250 rep +1 W", "rep: Wowhead's numbers end in W, as on the quest page ("
    .. tostring(tw) .. "; " .. tostring(sw) .. ")")
  -- (review L5) "reputation" with no experience only for a faction shown
  ok(H.repOnly({ xp = 0 }, { repReward = { { 76, 250 } }, src = {} }) == true, "repOnly: no experience, a faction gained: reputation")
  ok(H.repOnly({ xp = 0 }, { repReward = { { 76, -250 } }, src = {} }) == nil, "repOnly: only a loss is not a reward")
  ok(H.repOnly({ xp = 400 }, { repReward = { { 76, 250 } }, src = {} }) == nil, "repOnly: with experience, the experience says it")
  -- (review L8) a hand-in with no spot: the zone of the group the row stands in
  local hz = H.withZone({ who = "Someone" }, { groupName = "Snowy Peaks" }, envWith({}))
  ok(hz.zone == "Snowy Peaks" and hz.where == "Snowy Peaks", "zone: no spot, the row's zone heading names it (" .. tostring(hz.where) .. ")")
  local hp = H.withZone({ who = "Someone", place = "Smith's Forge" }, { groupName = "Snowy Peaks" }, envWith({}))
  eq(hp.where, "Snowy Peaks, Smith's Forge", "zone: and a place after it")
  -- the factions the Compendium leaves out are left out here too (WikiQuest.visibleReps, the quest page's own filter)
  local savedWQ = NS.WikiQuest
  NS.WikiQuest = { SRC_MARK = { classic = "~" }, visibleReps = function(reps)
    local out = {} for _, x in ipairs(reps) do if x.faction ~= 76 then out[#out + 1] = x end end return out end }
  eq(H.repText(three, envWith({})), "75 Ridge Clan +1", "rep: a faction the Compendium leaves out is left out (WikiQuest.visibleReps)")
  eq(H.repText(one, envWith({})), nil, "rep: and a quest whose only faction is left out gives none")
  ok(H.repOnly({ xp = 0 }, one) == nil, "repOnly: and its only faction left out: not \"reputation\"")
  NS.WikiQuest = savedWQ
  -- on the model: a card and a row elsewhere carry it; by id too
  local q11, q02 = NS.DB.quest(6011, "H"), NS.DB.quest(6002, "H")
  q11.repReward, q02.repReward = { { 77, 75 }, { 76, 350 } }, { { 78, 100 } }
  eq(H.repText(6011, envWith({})), "350 Camp Traders +1", "rep: by the quest's id")
  local m = H.model(state(), envWith(LOG7, { logCap = 40 }))
  local c = cardOf(m, 6002)
  ok(c and c.repText == "100 Peak Guard" and c.reps and c.reps[1] == "100 Peak Guard", "rep: a card carries repText and reps")
  local rr = group(m, "elseReady") and group(m, "elseReady").rows[1]
  ok(rr and rr.repText == "350 Camp Traders +1" and #rr.reps == 2, "rep: a row elsewhere carries them too")
  local c1 = cardOf(m, 6003)
  ok(c1 and c1.repText == nil and c1.reps == nil, "rep: a quest with none carries none")
  -- the hand-in's zone: the zone of its spot's map; the place in it after a comma; the zone alone when the place is it
  ok(rr and rr.handIn.zone == "Snowy Peaks" and rr.handIn.where == "Snowy Peaks", "zone: a hand-in whose place is the zone: the zone alone ("
    .. tostring(rr and rr.handIn.where) .. ")")
  local realHub = NS.DB.hubName
  NS.DB.hubName = function(map, x, y) if tonumber(map) == 1426 then return "Smith's Forge" end return realHub and realHub(map, x, y) end
  M.clearCache()
  local m2 = H.model(state(), envWith(LOG7, { logCap = 40 }))
  local r2 = group(m2, "elseReady").rows[1]
  ok(r2.handIn.place == "Smith's Forge" and r2.handIn.zone == "Snowy Peaks" and r2.handIn.where == "Snowy Peaks, Smith's Forge",
    "zone: the zone, then the place in it (" .. tostring(r2.handIn.where) .. ")")
  ok(cardOf(m2, 6001) and cardOf(m2, 6001).handIn and cardOf(m2, 6001).handIn.where == nil, "zone: a card of this zone gets no zone on its hand-in")
  NS.DB.hubName = realHub
  NS.DB.faction = realFaction
  q11.repReward, q02.repReward = nil, nil
  M.clearCache()
end

-- ---------------------------------------------------------------- levels and kinds (M1-102)
do
  -- the shelf's own words and kinds (HubShelfData loads before this file in the game)
  assert(loadfile(dir .. "/HubShelfData.lua"))()
  local S = NS.HubShelfData
  ok(type(S) == "table" and type(S.kindsOf) == "function" and type(S.levelWords) == "function", "kinds: HubShelfData.kindsOf and levelWords are there")
  -- a battleground quest shaped as "The Battle for Arathi Basin!" (tag pvp read in game, questFlags 72: bit 64 is
  -- Labels' "raid", which is not taken)
  local pvpQ = { id = 9001, name = "Battle", tag = "pvp", flags = 72, src = { tag = "game" }, objectives = {} }
  local k = S.kindsOf(9001, pvpQ, envWith({}))
  ok(k and #k == 1 and k[1].key == "pvp" and k[1].tip == "PvP quest" and type(k[1].why) == "string",
    "kinds: a PvP quest with questFlags 64 is PvP only, not raid (" .. (k and k[1] and k[1].key or "none") .. ", " .. tostring(k and #k) .. ")")
  local eliteQ = { id = 9002, name = "Brute", tag = "elite", src = { tag = "wowhead" }, objectives = {} }
  local e = S.kindsOf(9002, eliteQ, envWith({}))
  ok(e and e[1].key == "elite" and e[1].tip == "Elite quest" and tostring(e[1].why):find("Wowhead", 1, true), "kinds: elite, and who says so (" .. tostring(e and e[1].why) .. ")")
  local gq = { id = 9003, name = "Five", groupSize = 5, objectives = {} }
  local g = S.kindsOf(9003, gq, envWith({}))
  ok(g and g[1].key == "group" and g[1].tip == "Group quest (5)", "kinds: a group quest says its size")
  ok(S.kindsOf(9004, { id = 9004, name = "Plain", objectives = {} }, envWith({})) == nil, "kinds: a plain quest has none")
  -- a dungeon quest: Model.dungeonOf names the instance
  local realD = M.dungeonOf
  M.dungeonOf = function(id) if id == 9005 then return { key = "m435", name = "Scarlet Monastery", kind = "dungeon" } end
    if id == 9006 then return { key = "m249", name = "Onyxia's Lair", kind = "raid" } end return nil end
  local d = S.kindsOf(9005, { id = 9005, name = "Inside", tag = "elite", objectives = {} }, envWith({}))
  ok(d and d[1].key == "dungeon" and d[1].tip == "Dungeon quest: Scarlet Monastery" and d[2] and d[2].key == "elite",
    "kinds: a dungeon quest names its dungeon first, then its other kinds")
  local r = S.kindsOf(9006, { id = 9006, name = "Raid", flags = 64, objectives = {} }, envWith({}))
  ok(r and #r == 1 and r[1].key == "raid" and r[1].tip == "Raid quest: Onyxia's Lair", "kinds: a raid quest, its raid named")
  -- (fix round, H1) the icon follows what the game calls the quest: its tag, or a dungeon / raid zone it is filed
  -- under, even when Model.dungeonOf does not place it (then no instance is named); questFlags 64 alone is nothing
  local tagD = S.kindsOf(9007, { id = 9007, name = "Oh Brother", tag = "dungeon", src = { tag = "game" }, objectives = {} }, envWith({}))
  ok(tagD and #tagD == 1 and tagD[1].key == "dungeon" and tagD[1].tip == "Dungeon quest" and tostring(tagD[1].why):find("your game", 1, true),
    "kinds: tagged Dungeon by the game, not placed: \"Dungeon quest\" (" .. tostring(tagD and tagD[1].tip) .. ")")
  local tagR = S.kindsOf(9008, { id = 9008, name = "Skulls", tag = "raid", objectives = {} }, envWith({}))
  ok(tagR and tagR[1].key == "raid" and tagR[1].tip == "Raid quest", "kinds: tagged Raid: \"Raid quest\"")
  local realZone = NS.DB.zone
  NS.DB.zone = function(k) if k == "d77" then return { key = "d77", kind = "dungeon", name = "Deep Hall" } end return realZone(k) end
  local zoneD = S.kindsOf(9009, { id = 9009, name = "Filed", home = "d77", objectives = {} }, envWith({}))
  ok(zoneD and zoneD[1].key == "dungeon", "kinds: filed under a dungeon zone: dungeon")
  NS.DB.zone = realZone
  ok(S.kindsOf(9010, { id = 9010, name = "Writ", flags = 64, objectives = {} }, envWith({})) == nil, "kinds: questFlags 64 alone: no raid")
  local named = S.kindsOf(9006, { id = 9006, name = "Raid", tag = "dungeon", objectives = {} }, envWith({}))
  ok(named and #named == 1 and named[1].key == "raid" and named[1].tip == "Raid quest: Onyxia's Lair", "kinds: placed by Model, its instance names the kind and the tooltip")
  -- the cache keeps each side apart (one record table, two sides)
  M.dungeonOf = function(id, e) if id == 9011 and e and e.side == "H" then return { key = "m435", name = "Hall", kind = "dungeon" } end return nil end
  local twoSides = { id = 9011, name = "Sided", objectives = {} }
  local kh = S.kindsOf(9011, twoSides, { side = "H" })
  local ka = S.kindsOf(9011, twoSides, { side = "A" })
  ok(kh and kh[1].key == "dungeon" and ka == nil, "kinds: read for each side apart (the cache keyed by side)")
  M.dungeonOf = realD
  -- (fix round, M2) the level words: the tooltip says the word the row draws for a quest that scales
  local lvAll = S.levelWords({ level = -1 })
  ok(lvAll == S.SCALES and tostring(S.levelTipWords(-1, 10)):find(lvAll, 1, true) and S.levelTipWords(33, 28) == "Level 33, lowest level 28",
    "levels: one word for a quest that scales, drawn and in the tooltip (" .. tostring(S.levelTipWords(-1, 10)) .. ")")
  -- no kinds for a quest the data does not know (an unknown row)
  local _, _, _, uk = H.levelsAndKinds({ id = 9001, unknown = true, level = 5 }, pvpQ, envWith({}))
  ok(uk == nil, "kinds: none for a quest the data does not know")
  -- on the model: a card and a row carry the shelf's level words and the kinds
  local q02, q11 = NS.DB.quest(6002, "H"), NS.DB.quest(6011, "H")
  q02.minLevel, q02.tag, q02.src = 14, "pvp", { tag = "game" }
  q11.minLevel, q11.tag = 16, "elite"
  M.clearCache()
  local m = H.model(state(), envWith(LOG7, { logCap = 40 }))
  local c = cardOf(m, 6002)
  ok(c and c.lvText == "19" and c.minText == "min 14" and c.minLevel == 14 and c.kinds and c.kinds[1].key == "pvp",
    "levels: a card carries \"19\", \"min 14\" and its kind (" .. tostring(c and c.lvText) .. ", " .. tostring(c and c.minText) .. ")")
  local rr = group(m, "elseReady") and group(m, "elseReady").rows[1]
  ok(rr and rr.quest == 6011 and rr.lvText == "21" and rr.minText == "min 16" and rr.kinds and rr.kinds[1].key == "elite",
    "levels: a row elsewhere carries them too (" .. tostring(rr and rr.lvText) .. ")")
  local c3 = cardOf(m, 6003)
  local mn3 = NS.DB.quest(6003, "H").minLevel
  ok(c3 and c3.lvText == "20" and c3.minText == (mn3 and ("min " .. mn3) or nil) and c3.kinds == nil, "levels: the record's lowest level; no kind, none ("
    .. tostring(c3 and c3.minText) .. ")")
  q02.minLevel, q02.tag, q02.src, q11.minLevel, q11.tag = nil, nil, nil, nil, nil
  NS.HubShelfData = nil
  M.clearCache()
end

F.finish("hubcards_test")
