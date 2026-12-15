-- The dungeon quests in "Your quests" and on the shelf's quest tabs (owner in game, 2026-12-14, on "The Grave
-- Knight": "this also isn't showing as a dungeon quest like it should. we need a dungeon quest icon";
-- notes/dungeon-quests.md). Made-up quests only (tests/lua/fixtures_logic.lua plus the quests below): no name, id or
-- place here is a game fact; Model.dungeonOf is a stand-in naming two made-up dungeons (the rule itself is
-- tests/lua/dungeonof_test.lua's, on the real data). What these checks hold:
--   * a held dungeon quest handed in here, not ready: a card under "In a dungeon" (after "Still to do here"), not
--     under "Still to do here"; its objective with no place says "in Testhold (dungeon)", at the entrance;
--   * one handed in elsewhere whose dungeon's entrance is on the shown zone: a card under "In a dungeon" too;
--   * one handed in elsewhere, entrance elsewhere: a row of "Still to do, elsewhere", carrying its dungeon;
--   * one ready to hand in stays under "Ready to hand in here"; the chips count "In a dungeon" under To do;
--   * the words the cards draw (HubCards.lineInfo, rewardText, the kind symbol's key);
--   * the shelf's quest tabs: the row carries the kind symbol's key, the name column's `lead` returns it.
--   luajit tests/lua/dungeoncards_test.lua KoboldsCandle      (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")
local eq = F.eq
local function ok(cond, name) F.check(cond and true or false, name) return cond end

local NS = F.load(dir, { "Rules", "Xp", "Labels", "Chains", "Model", "Where", "View", "State", "Panel", "HubCardsData" })
local H, V, M, State = NS.HubCardsData, NS.View, NS.Model, NS.State

local HERE = { npc = { 1 }, object = {} }
local AWAY = { home = "m1426", starts = { npc = { 4 }, object = {}, item = {} }, ends = { npc = { 4 }, object = {} } }
F.extend(NS.DB, {
  [7001] = { name = "Into Testhold", level = 20, objectives = { { kind = "npc", id = 9901, n = 1 } } },   -- handed in here
  [7002] = { name = "Door Nearby", level = 21, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends,
             objectives = { { kind = "npc", id = 9902, n = 1 } } },                                     -- entrance here
  [7003] = { name = "Far Vault", level = 22, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends,
             objectives = { { kind = "npc", id = 9903, n = 1 } } },                                     -- all elsewhere
  [7004] = { name = "Testhold Done", level = 20, ends = HERE },                                         -- ready here
  [7005] = { name = "Plain Errand", level = 20 },
  [7006] = { name = "Door Done", level = 21, home = AWAY.home, starts = AWAY.starts, ends = AWAY.ends,
             objectives = { { kind = "npc", id = 9906, n = 1 } } },                                     -- ready, entrance here                                                       -- not a dungeon
})
-- the stand-in rule: Testhold's entrance on the shown zone (m1411), Far Vault (a raid) with its entrance elsewhere
local TESTHOLD = { key = "d1", name = "Testhold", kind = "dungeon", how = "zone+tag",
  entrance = { zone = "m1411", map = 1411, x = 30, y = 70, name = "Dusty Plains" } }
local VAULT = { key = "d2", name = "Far Vault Halls", kind = "raid", how = "zone+tag",
  entrance = { zone = "m1426", map = 1426, x = 50, y = 50, name = "Snowy Peaks" } }
local RULE = { [7001] = TESTHOLD, [7002] = TESTHOLD, [7004] = TESTHOLD, [7003] = VAULT, [7006] = TESTHOLD }
M.dungeonOf = function(id) return RULE[id] end
NS.Chains.reset(); M.clearCache(); M.resetHubs(); V.reset()
NS.QuestSheet = { quest = function(id, e) return NS.DB.quest(id, e and e.side) end }

local function envWith(log)
  local e = F.env({ log = log, objectives = function() return {} end, logCap = F.NIL })
  V.reset()
  return e
end
local function state() local st = State.new({}) st.zone = "m1411" return st end
local function group(m, key) for _, g in ipairs(m.groups) do if g.key == key then return g end end return nil end
local function keys(m) local t = {} for i, g in ipairs(m.groups) do t[i] = g.key end return table.concat(t, ",") end
local function has(list, id) for _, c in ipairs(list or {}) do if c.quest == id then return c end end return nil end
local function rowsOf(g)
  local t = {}
  for _, r in ipairs(g and g.rows or {}) do t[#t + 1] = r end
  for _, z in ipairs(g and g.zones or {}) do for _, r in ipairs(z.rows or {}) do t[#t + 1] = r end end
  return t
end

H.reset()
local LOG = { [7001] = "active", [7002] = "active", [7003] = "active", [7004] = "ready", [7005] = "active", [7006] = "ready" }
local m = H.model(state(), envWith(LOG))
eq(keys(m), "ready,todo,dungeon,elseReady,else", "the groups: ready here, to do here, In a dungeon, to do elsewhere")
local dg = group(m, "dungeon")
eq(dg and dg.title, "In a dungeon", "the heading's words")
eq(H.TITLES.dungeon, "In a dungeon", "TITLES has the heading")
ok(dg and has(dg.cards, 7001) ~= nil, "handed in here, not ready: under In a dungeon")
ok(not has(group(m, "todo") and group(m, "todo").cards, 7001), "and not under Still to do here")
ok(dg and has(dg.cards, 7002) ~= nil, "handed in elsewhere, entrance on this zone: under In a dungeon")
ok(has(group(m, "todo").cards, 7005) ~= nil, "a plain quest stays under Still to do here")
ok(has(group(m, "ready").cards, 7004) ~= nil, "a dungeon quest ready to hand in stays under Ready to hand in here")
ok(not has(dg and dg.cards, 7004), "and is not under In a dungeon (review A8)")
ok(not has(dg and dg.cards, 7006), "ready, handed in elsewhere, its entrance on this zone: not under In a dungeon (review A13)")
ok(has(rowsOf(group(m, "elseReady")), 7006) ~= nil, "it stays a row of Ready to hand in, elsewhere")
for _, c in ipairs(dg and dg.cards or {}) do ok(c.done ~= true and c.mark ~= "turnin", "no card under In a dungeon is ready (" .. tostring(c.quest) .. ")") end
local far = nil
for _, r in ipairs(rowsOf(group(m, "else"))) do if r.quest == 7003 then far = r end end
ok(far ~= nil, "entrance elsewhere: a row of Still to do, elsewhere")
eq(far and far.dungeon and far.dungeon.name, "Far Vault Halls", "the row carries its dungeon")
eq(far and far.dungeon and far.dungeon.words, "Far Vault Halls (raid)", "the row's dungeon words")
local c1 = dg and has(dg.cards, 7001)
eq(c1 and c1.dungeon and c1.dungeon.name, "Testhold", "the card carries its dungeon")
eq(c1 and c1.dungeonGroup, true, "the card knows it is under In a dungeon")
local o1 = c1 and c1.objectives and c1.objectives[1]
eq(o1 and o1.place and o1.place.text, "in Testhold (dungeon)", "the objective with no place says the dungeon")
ok(o1 and o1.place and o1.place.at and o1.place.at.zone == "m1411" and o1.place.at.x == 30, "and its place is the entrance")
local chips = {} for _, c in ipairs(m.chips) do chips[c.key] = c.n end
eq(chips.todo, 4, "To do counts In a dungeon (7001, 7002, 7005 here; 7003 elsewhere)")
eq(chips.all, 6, "All counts every held quest once")

-- the chip "Done": In a dungeon is not shown
do
  local st = state()
  H.setChip("done")
  local md = H.model(st, envWith(LOG))
  ok(group(md, "dungeon") == nil, "Done: no In a dungeon group")
  H.setChip("all")
end

-- another zone shown: 7001 and 7002 are elsewhere now (7002 under its hand-in's zone)
do
  local st = state()
  st.zone = "m1426"
  local mo = H.model(st, envWith(LOG))
  local inD = group(mo, "dungeon")
  ok(inD and has(inD.cards, 7003) ~= nil, "Snowy Peaks shown: Far Vault's entrance is there, under In a dungeon")
end

-- the words the cards draw (HubCards is a drawing file: its pure word functions read with Skin's colours)
do
  local Sk = { C = setmetatable({}, { __index = function() return { 1, 1, 1 } end }),
    colour = function() return { 1, 0, 0 } end, hex = function() return "ffffffff" end }
  NS.Skin = setmetatable(Sk, { __index = function() return function() end end })
  local chunk = loadfile(dir .. "/HubCards.lua")
  local okHC = chunk and pcall(chunk, "KoboldsCandle", NS)
  local HC = NS.HubCards
  if ok(okHC and type(HC) == "table" and type(HC.lineInfo) == "function", "HubCards.lua loads off-game") then
    local plain = function(s) return (tostring(s):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    local li = plain(HC.lineInfo(far))
    ok(li:find("Far Vault Halls", 1, true) ~= nil, "a row elsewhere says its dungeon (" .. li .. ")")
    eq(HC.kindKey(far), "kind:raid", "a raid's row: the raid symbol")
    eq(HC.kindKey(c1), "kind:dungeon", "a dungeon's card: the dungeon symbol")
    eq(HC.kindKey(has(group(m, "todo").cards, 7005)), nil, "a plain quest: no symbol")
    local rw = plain(HC.rewardText(c1))
    ok(not rw:find("Testhold", 1, true), "the reward line does not repeat what the objective line says (" .. rw .. ")")
    local bare = { dungeon = c1.dungeon, objectives = {} }
    ok(plain(HC.rewardText(bare)):find("Testhold (dungeon)", 1, true) ~= nil, "a card with no objective line: the reward line says it")
  end
end

-- the shelf's quest tabs
do
  local chunk = loadfile(dir .. "/HubShelfData.lua")
  local okS = chunk and pcall(chunk, "KoboldsCandle", NS)
  local S = NS.HubShelfData
  if ok(okS and type(S) == "table" and type(S.dungeonFields) == "function", "HubShelfData.lua loads off-game") then
    local row = { id = 7003 }
    S.dungeonFields(row, F.env())
    eq(row.kindKey, "kind:raid", "a raid quest's row carries the raid symbol")
    local plainRow = { id = 7005 }
    S.dungeonFields(plainRow, F.env())
    eq(plainRow.kindKey, nil, "a plain quest's row: none")
    for _, tab in ipairs({ "take", "have" }) do
      local cols = S.columns(tab)
      local name
      for _, c in ipairs(cols or {}) do if c.key == "name" then name = c end end
      ok(name and type(name.lead) == "function" and name.lead(row) == "kind:raid" and name.lead(plainRow) == nil,
        tab .. ": the name column's lead draws the symbol")
    end
  end
end

F.finish("dungeoncards_test")
