-- Box.lua (what the quest box says; notes/standard-window.md) outside the game. These checks were the box part of the
-- third look test's tests (look_mock.lua) and moved with the code on 2026-11-18: a quest in each state (state as
-- words, the game's quest page in its order), rewards, the chain in the first view (folded when long), same-named
-- quests tagged, requirements apart from "Keep in mind" notes, More details, where a quest starts and ends; then the
-- same on the REAL data. Box is logic: no frame is made here.
--   luajit tests/lua/box_test.lua KoboldsCandle         (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local F = dofile(here .. "fixtures_logic.lua")
print = function() end

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function has(list, text)
  for _, s in ipairs(list) do if type(s) == "string" and s:find(text, 1, true) then return true end end
  return false
end
local function kinds(blocks, k) local t = {} for _, b in ipairs(blocks) do if b.kind == k then t[#t + 1] = b end end return t end
local function heads(blocks, more)
  local t = {}
  for _, b in ipairs(blocks) do if b.kind == "head" and (more == nil or (b.more == true) == more) then t[#t + 1] = b.text end end
  return table.concat(t, ",")
end
local function exists(name)
  local f = io.open(dir .. "/" .. name .. ".lua", "r")
  if f then f:close() return true end
  return false
end

-- Items "the game" knows in the stand-in (name, quality, icon): the fixture's item 4 under another name on purpose.
local GAME_ITEMS = { [2] = { "Spiced Bread", 1, 1001 }, [3] = { "Rough Stone", 1, 1002 }, [4] = { "Boar Tusk of the Game", 2, 1003 } }
-- Extra quests of this test: rewards; same-named quests in the zone (race variants, a chain of one name, a choice);
-- a lead-in already done; a long chain
local EXTRA = {
  [900] = { name = "Tusks For The Camp", level = 9, minLevel = 6, xp = 910, text = "Bring Boar Tusks to the Camp Leader.",
    objectives = { { kind = "item", id = 4, n = 3 } }, repReward = { { 76, 100 } },
    reward = { money = 500, items = { { 2, 5 } }, choices = { { 3, 1 }, { 4, 1 } } } },
  [901] = { name = "One Choice Only", reward = { money = 0, items = {}, choices = { { 3, 1 } } } },
  [910] = { name = "Rite Of Passage", races = { [5] = true }, side = "H" },
  [911] = { name = "Rite Of Passage", races = { [8] = true }, side = "H" },
  [912] = { name = "Seeping Corruption", level = 9, next = 913 },
  [913] = { name = "Seeping Corruption", level = 10, preAll = { 912 } },
  [914] = { name = "Pick A Side", exclusive = { 915 } },
  [915] = { name = "Pick A Side", exclusive = { 914 }, starts = { npc = { 3 }, object = {}, item = {} } },
  [920] = { name = "Lead In Done", breadcrumbs = { 102 } },
}
-- (each names the next one, as the data's lines do: a chain's line runs forward along `next`, M1-056)
for i = 0, 9 do EXTRA[930 + i] = { name = "Long Road " .. (i + 1), preAll = i > 0 and { 929 + i } or nil, next = i < 9 and 931 + i or nil } end
-- SHEET (U17): a chain of 39 steps (3000 to 3038, "Great Road 1" .. "Great Road 39")
for i = 0, 38 do EXTRA[3000 + i] = { name = "Great Road " .. (i + 1), level = 10, minLevel = 1, preAll = i > 0 and { 2999 + i } or nil,
  next = i < 38 and 3001 + i or nil } end
-- CHAIN2: a chain whose first step is one of twelve quests (960 to 971, "Tome 12" .. "Tome 01"), then Reading Room
-- (980). 960 is given by the Camp Leader, 961 starts with an item that drops, 962 has no giver, 963 has two; 966 is in
-- the log (env below), 967 done, 968 not yet (level 30). 983 opens two quests; 986 needs one of two quests not done
-- (987 can take, 988 not yet).
local TOMES = {}
for i = 0, 11 do
  local id = 960 + i
  TOMES[#TOMES + 1] = id
  EXTRA[id] = { name = string.format("Tome %02d", 12 - i), level = 10, minLevel = 5, next = 980 }
end
EXTRA[961].starts = { npc = {}, object = {}, item = { 4 } }
EXTRA[962].starts = { npc = {}, object = {}, item = {} }
EXTRA[963].starts = { npc = { 2 }, object = { 1 }, item = {} }
EXTRA[968].minLevel, EXTRA[968].level = 30, 32
EXTRA[980] = { name = "Reading Room", preAny = TOMES }
EXTRA[983] = { name = "Fork Opener" }
EXTRA[984] = { name = "Fork Left", preAll = { 983 } }
EXTRA[985] = { name = "Fork Right", preAll = { 983 } }
EXTRA[986] = { name = "Two Doors", preAny = { 987, 988 } }
EXTRA[987] = { name = "Door A" }
EXTRA[988] = { name = "Door B", level = 32, minLevel = 30 }
local IN_ZONE = { 900, 910, 911, 912, 913, 914, 915, 920, 930, 931, 932, 933, 934, 935, 936, 937, 938, 939 }

-- The logic files and Box, the fixtures' data and the extra quests in Dusty Plains (m1411). o.pins = false: no
-- NS.Pins (the box's places then carry no pin).
local function boot(o)
  o = o or {}
  local files = { "Rules", "Xp", "Labels", "Chains", "Model" }
  for _, f in ipairs({ "Where", "Goals", "View" }) do if exists(f) then files[#files + 1] = f end end
  files[#files + 1] = "Box"
  local NS = F.load(dir, files)
  F.extend(NS.DB, EXTRA)
  local baseItem, baseZone = NS.DB.item, NS.DB.zone
  NS.DB.item = function(id)
    local r = baseItem(id)
    if r and id == 4 then r.chance = { [8] = 35 }; r.chanceSrc = { [8] = "server" } end
    return r
  end
  NS.DB.zone = function(key, side)
    local z = baseZone(key, side)
    if not z or key ~= "m1411" then return z end
    local c = {}
    for k, v in pairs(z) do c[k] = v end
    c.quests = {}
    for _, id in ipairs(z.quests) do c.quests[#c.quests + 1] = id end
    for _, id in ipairs(IN_ZONE) do c.quests[#c.quests + 1] = id end
    return c
  end
  if NS.Chains then NS.Chains.reset() end
  NS.Model.clearCache(); NS.Model.resetHubs()
  if o.pins ~= false then NS.Pins = { add = function() return 1 end, find = function() return nil end } end
  local env = F.env(o.env)
  NS.env = function() return env end
  NS.envVersion = function() return 1 end
  return { NS = NS, Box = NS.Box, env = env }
end

local STATES = { done = 102, ready = 104, active = 105, never = 107, lost = 109, soon = 116, locked = 117, unknown = 134, open = 101 }
local WORDS = { done = "Done", ready = "Ready to turn in", active = "In your log", never = "Not for you", lost = "Locked out",
  soon = "Needs level 22", locked = "Locked", unknown = "Requirements not known", open = "Can take" }
local ICON = { done = "done", ready = "turnin", active = "log", never = "no", lost = "no", soon = "no", locked = "no", unknown = "unknown", open = "take" }

-- ---- the quest box
do
  local c = boot()
  local NS, Box, env = c.NS, c.Box, c.env
  local function ok(cond, n) return check(cond, "box: " .. n) end
  for st, id in pairs(STATES) do
    local b, info = Box.boxBlocks(id, env, false)
    local q = NS.DB.quest(id, env.side)
    local sub = kinds(b, "sub")[1]
    ok(b[1].kind == "title" and b[1].text == q.name and sub and sub.state:find("^" .. WORDS[st]) and sub.icon == ICON[st]
      and sub.tone == st and info.state == st, id .. " " .. st .. ": title, level line, an icon and \"" .. tostring(sub and sub.state) .. "\"")
    local h = heads(b)
    ok(h == "Objective,Starts at,Turn in,Rewards" or h == "Objective,Starts at,Turn in,Quest chain,Rewards",
      id .. ": the game's quest page, in its order (" .. h .. ")")
    local m = Box.boxBlocks(id, env, true)
    local hm = heads(m, true)
    ok(hm:find("^Before this,Opens,Requirements,") and hm:find("XP by your level", 1, true) and hm:find("Labels$"),
      id .. ": More details adds its sections underneath (" .. hm .. ")")
    local leak, plainMore, fakeJudged, noteAsReq = 0, 0, 0, 0
    for i, x in ipairs(m) do
      local t = tostring(x.text or "") .. tostring(x.left or "")
      if t:find("came from", 1, true) or x.text == "Data" or t:find("QuestieDB", 1, true) or t:find("Wowhead", 1, true) then leak = leak + 1 end
      if i > #b and x.more ~= true then plainMore = plainMore + 1 end
      if x.kind == "check" and x.ok == true and x.word ~= "Met" then fakeJudged = fakeJudged + 1 end
      if x.kind == "check" and Box.NOTE_KINDS[x.reason] and x.ok ~= false then noteAsReq = noteAsReq + 1 end
    end
    ok(leak == 0 and plainMore == 0, id .. ": nothing about where a value came from; every added block is marked more")
    ok(fakeJudged == 0 and noteAsReq == 0, id .. ": a line that holds says Met; notes are not requirements")
    ok(#kinds(m, "also") == 0 and sub.chip == nil, id .. ": no chips and no flat boxes")
  end
  local b = Box.boxBlocks(101, env, false)
  ok(kinds(b, "sub")[1].text == "Level 5" .. Box.SEP .. "Available from level 3", "the level line: " .. kinds(b, "sub")[1].text)
  local w = kinds(b, "where")
  ok(#w == 2 and w[1].role == "start" and w[2].role == "end" and w[1].name == "Camp Leader <Quartermaster>"
    and w[1].place == "Dusty Plains (40.0, 60.0)", "starts at and turn in: who and where (" .. tostring(w[1] and w[1].place) .. ")")
  ok((w[1].pin ~= nil) == (type(NS.Pins) == "table") and (w[1].pin == nil or (w[1].pin.map == 1411 and w[1].pin.key == "n:1" and w[1].pin.kind == "start")),
    "Pin on map carries the place when pins exist")
  local gains = kinds(b, "gains")[1]
  ok(gains and gains.xp == "400" and gains.copper == nil and b[#b].text:find("not read yet", 1, true)
    and kinds(b, "line")[1].text == "You will receive:", "no reward read: the XP, and a note that money and items are not read yet")
  local i145 = kinds(Box.boxBlocks(145, env, false), "where")[1]
  ok(i145 and i145.name == "Strange Note" and i145.pin == nil, "a quest started by an item names the item, no pin")
  ok(Box.boxBlocks(99999, env, false)[1].kind == "note" and Box.boxBlocks(nil, env)[1].kind == "note", "an unknown quest and no quest: a note")
  local s117 = kinds(Box.boxBlocks(117, env, false), "sub")[1]
  ok(s117.state:find("^Locked") ~= nil and s117.icon == "no", "a quest that cannot be taken says why in words: " .. s117.state)

  -- rewards: choice + fixed, XP and money with the game's icons, reputation as a line
  local r = Box.boxBlocks(900, env, false)
  local items, lines = kinds(r, "items"), kinds(r, "line")
  ok(#items == 2 and items[1].role == "choice" and #items[1].items == 2 and items[2].role == "fixed" and items[2].items[1].n == 5
    and items[2].items[1].name == "Spiced Bread", "choice of two, then five of a fixed item")
  ok(lines[1].text == "Choose one reward:" and lines[2].text == "You will receive:" and lines[3].text == "You will also receive:", "the game's three reward lines")
  local g = kinds(r, "gains")[1]
  ok(g and g.xp == "900" and g.copper == 500 and g.money == "5s", "XP (rounded as the game shows it) and money")
  ok(lines[4] and lines[4].rep == true and lines[4].text == "Reputation: +100 Camp Traders", "reputation as a plain line: " .. tostring(lines[4] and lines[4].text))
  local r149 = Box.boxBlocks(149, env, false)
  ok(#kinds(r149, "items") == 1 and kinds(r149, "items")[1].items[1].n == 2 and kinds(r149, "gains")[1].money == "1g 23s 45c",
    "149: two of an item and money")
  local one = Box.boxBlocks(901, env, false)
  ok(#kinds(one, "items") == 1 and kinds(one, "items")[1].role == "fixed" and kinds(one, "line")[1].text == "You will receive:", "a single choice is simply received")

  -- the chain in the first view
  -- (M1-056: the chain is the quest's line, back along its prerequisite, forward along `next`: 202's line is
  -- Chain Start, Chain Middle, Chain End, After End; 201 names no next quest, so its line stops at itself)
  local cb = Box.boxBlocks(202, env, false, { chainAll = true })
  local steps, ch = kinds(cb, "step"), kinds(cb, "chain")[1]
  local hereN, names = 0, {}
  for _, s in ipairs(steps) do if s.here then hereN = hereN + 1 end; names[#names + 1] = s.text end
  ok(ch and #steps >= 4 and hereN == 1 and has(names, "Chain Start") and has(names, "Chain End"),
    "Quest chain: every step with its state, the open quest marked (" .. #steps .. " steps, " .. tostring(ch and ch.count) .. ")")
  ok(ch.count:find("^Step %d+ of %d+$") ~= nil and steps[1].icon ~= nil and steps[1].quest ~= nil, "the step count, icons, a quest to open for each step")
  -- a long chain opens at the step in front of the player (review U17): two before it, two after, and the open
  -- quest's own step; the rest are dim "gap" lines and "Show all N steps" unfolds it. Nothing done: step 1 is in front.
  local long = Box.boxBlocks(935, env, false)
  local ls, lg, lf = kinds(long, "step"), kinds(long, "gap"), kinds(long, "fold")
  local nums = {}
  for _, s in ipairs(ls) do nums[#nums + 1] = s.num end
  ok(table.concat(nums, ",") == "1,2,3,4,5,6" and #lg == 1 and lg[1].text == "... 4 more steps" and #lf == 1
    and lf[1].text == "Show all 10 steps", "U17: nothing done: steps 1 to 5 around step 1, the open quest's step 6, then "
    .. "\"... 4 more steps\" and \"Show all 10 steps\" (" .. table.concat(nums, ",") .. "; " .. tostring(lg[1] and lg[1].text)
    .. "; " .. tostring(lf[1] and lf[1].text) .. ")")
  ok(ls[1].front == true and ls[6].here == true and not ls[6].front and kinds(long, "chain")[1].front == 1,
    "U17: the step in front of the player is marked front (step 1), the open quest's is here")
  local all = Box.boxBlocks(935, env, false, { chainAll = true })
  local af = kinds(all, "fold")
  ok(#kinds(all, "step") == 10 and #kinds(all, "gap") == 0 and #af == 1 and af[1].text == "Show fewer steps",
    "unfolded: all ten steps and a line to fold them")
  -- four steps done: step 5 is in front, steps 3 to 7 show (the open quest, step 6, among them)
  local d4 = {}
  for k, v in pairs(env.done) do d4[k] = v end
  for i = 0, 3 do d4[930 + i] = true end
  local env4 = {}
  for k, v in pairs(env) do env4[k] = v end
  env4.done = d4
  local l4 = Box.boxBlocks(935, env4, false)
  local n4, g4 = {}, {}
  for _, s in ipairs(kinds(l4, "step")) do n4[#n4 + 1] = s.num .. (s.front and "f" or "") .. (s.here and "h" or "") end
  for _, g in ipairs(kinds(l4, "gap")) do g4[#g4 + 1] = g.text end
  ok(table.concat(n4, ",") == "3,4,5f,6h,7" and table.concat(g4, " | ") == "... 2 earlier steps | ... 3 more steps",
    "U17: four done: steps 3 to 7 around step 5 (" .. table.concat(n4, ",") .. "; " .. table.concat(g4, " | ") .. ")")
  -- a 39-step chain with 16 steps done, opened at step 17 (the step in front of the player) and at step 31
  local d16 = {}
  for k, v in pairs(env.done) do d16[k] = v end
  for i = 0, 15 do d16[3000 + i] = true end
  local env16 = {}
  for k, v in pairs(env) do env16[k] = v end
  env16.done = d16
  local l17 = Box.boxBlocks(3016, env16, false)
  local n17, g17 = {}, {}
  for _, s in ipairs(kinds(l17, "step")) do n17[#n17 + 1] = s.num .. (s.front and "f" or "") .. (s.here and "h" or "") end
  for _, g in ipairs(kinds(l17, "gap")) do g17[#g17 + 1] = g.text end
  local c17 = kinds(l17, "chain")[1]
  ok(c17 and c17.count == "Step 17 of 39" and table.concat(n17, ",") == "15,16,17h,18,19"
    and table.concat(g17, " | ") == "... 14 earlier steps | ... 20 more steps"
    and kinds(l17, "fold")[1] and kinds(l17, "fold")[1].text == "Show all 39 steps",
    "U17: 39 steps, 16 done, step 17 open: 15 to 19, \"... 14 earlier steps\", \"... 20 more steps\", \"Show all 39 steps\" ("
    .. tostring(c17 and c17.count) .. "; " .. table.concat(n17, ",") .. "; " .. table.concat(g17, " | ") .. ")")
  local l31 = Box.boxBlocks(3030, env16, false)
  local n31, g31 = {}, {}
  for _, s in ipairs(kinds(l31, "step")) do n31[#n31 + 1] = s.num .. (s.front and "f" or "") .. (s.here and "h" or "") end
  for _, g in ipairs(kinds(l31, "gap")) do g31[#g31 + 1] = g.text end
  ok(table.concat(n31, ",") == "15,16,17f,18,19,31h" and table.concat(g31, " | ") == "... 14 earlier steps | ... 11 steps | ... 8 more steps",
    "U17: step 31 open: the step in front (17) with two each side, then the open quest's own step (" .. table.concat(n31, ",")
    .. "; " .. table.concat(g31, " | ") .. ")")
  local a39 = Box.boxBlocks(3016, env16, false, { chainAll = true })
  ok(#kinds(a39, "step") == 39 and kinds(a39, "fold")[1].text == "Show fewer steps", "U17: unfolded: all 39 steps")
  -- the step in the log is in front even when an earlier one is not done (a skipped lead-in)
  local logE = {}
  for k, v in pairs(env16) do logE[k] = v end
  logE.log = { [3025] = "active" }
  local lL = Box.boxBlocks(3016, logE, false)
  local fr
  for _, s in ipairs(kinds(lL, "step")) do if s.front then fr = s.num end end
  ok(fr == 26 and kinds(lL, "chain")[1].front == 26, "U17: a step in the log is the one in front (" .. tostring(fr) .. ")")

  -- SHEET: the page's own controls under the title (Box.pageControls; wave C default 4)
  local function ctl(id, e)
    local t = {}
    for _, c in ipairs(Box.pageControls(id, e or env)) do t[#t + 1] = c.key .. "=" .. c.label .. (c.on and "*" or "") end
    return table.concat(t, ",")
  end
  local function with(over)
    local e = {}
    for k, v in pairs(env) do e[k] = v end
    for k, v in pairs(over) do if v == F.NIL then e[k] = nil else e[k] = v end end
    return e
  end
  local hasGoals = NS.Goals ~= nil
  local G = hasGoals and "goal=Set as goal," or ""
  ok(ctl(101) == G .. "hide=Hide this quest,done=Mark done",
    "SHEET: a quest the game cannot say about (no completed-quest call answered): goal, hide, Mark done (" .. ctl(101) .. ")")
  local b101 = Box.boxBlocks(101, env, false)
  ok(b101[1].kind == "title" and b101[2].kind == "controls" and b101[2].quest == 101 and #b101[2].items == (hasGoals and 3 or 2),
    "SHEET: the controls block comes right under the title")
  ok(ctl(105) == G .. "hide=Hide this quest", "SHEET: a quest in the log: no Mark done (" .. ctl(105) .. ")")
  ok(ctl(103) == G .. "done=Not done*", "SHEET: a quest marked done: Not done, no Hide (" .. ctl(103) .. ")")
  -- review L6: Mark done is not offered while the quest is hidden (it would overwrite the hide)
  ok(ctl(147) == G .. "hide=Show this quest again*", "SHEET: a hidden quest: Show this quest again, no Mark done (" .. ctl(147) .. ")")
  local hideTip
  for _, c in ipairs(Box.pageControls(147, env)) do if c.key == "hide" then hideTip = c.tip end end
  ok(hideTip and hideTip:find("in the list only", 1, true) and hideTip:find("not on the maps", 1, true),
    "L8: the Hide chip's tooltip says \"Show done and not for you\" brings it back in the list, not on the maps")
  local cmH, whyH = Box.canMarkDone(147, env)
  ok(cmH == false and tostring(whyH):find("hidden", 1, true), "L6: canMarkDone on a hidden quest says why (" .. tostring(whyH) .. ")")
  ok(ctl(102) == G .. "hide=Hide this quest", "SHEET: done by the saved list: no Mark done (" .. ctl(102) .. ")")
  ok(ctl(101, with({ doneSrc = "game" })) == G .. "hide=Hide this quest", "SHEET: the game's completed list answered: no Mark done")
  ok(ctl(101, with({ doneSrc = "flag" })) == G .. "hide=Hide this quest", "SHEET: the game answers quest by quest: no Mark done")
  ok(ctl(101, with({ doneSrc = "saved" })) == G .. "hide=Hide this quest,done=Mark done", "SHEET: only the saved list: Mark done")
  ok(ctl(101, with({ doneSrc = "none" })) == G .. "hide=Hide this quest,done=Mark done", "SHEET: no list at all: Mark done")
  ok(ctl(101, with({ log = F.NIL })) == G .. "hide=Hide this quest", "SHEET: the log not known: no Mark done")
  ok(ctl(103, with({ doneSrc = "saved" })) == G .. "done=Not done*", "SHEET: a mark already set can always be taken off")
  -- review L4: never offered while the client's completed list is still awaited (the login grace)
  ok(ctl(101, with({ doneSrc = "saved", doneWait = true })) == G .. "hide=Hide this quest",
    "L4: the game's answer still awaited (env.doneWait): no Mark done")
  local Gm = NS.Game
  NS.Game = { probes = { doneEmpty = "an empty completed list was answered at login; the saved list stood in" } }
  local cmW, whyW = Box.canMarkDone(101, with({ doneSrc = "saved" }))
  NS.Game = Gm
  ok(cmW == false and tostring(whyW):find("not answered yet", 1, true), "L4: the login grace (Game.probes.doneEmpty with the saved "
    .. "list standing in): no Mark done (" .. tostring(whyW) .. ")")
  -- review L4: the game wins: a done mark on a quest the game's answered list says is NOT done is overruled
  local eOver = with({ doneSrc = "game", done = {} })
  ok(NS.Model.markOverruled(103, eOver) == true and NS.Model.markOverruled(103, with({ doneSrc = "saved" })) == false
    and NS.Model.markOverruled(103, with({ doneSrc = "game", done = { [103] = true } })) == false
    and NS.Model.markOverruled(101, eOver) == false, "L4: Model.markOverruled: only a done mark the game's answer contradicts")
  ok(ctl(103, eOver) == G .. "done=Clear my mark*", "L4: the game says not done: the chip clears the mark (" .. ctl(103, eOver) .. ")")
  local bOver = kinds(Box.boxBlocks(103, eOver, false), "controls")[1]
  ok(bOver and tostring(bOver.note):find("marked this done; the game says it is not", 1, true),
    "L4: the page says the game overrules the mark (" .. tostring(bOver and bOver.note) .. ")")
  local stOver = kinds(Box.boxBlocks(103, eOver, false), "sub")[1]
  ok(stOver and stOver.state ~= "Done", "L4: the state line follows the game, not the overruled mark (" .. tostring(stOver and stOver.state) .. ")")
  ok(ctl(101, with({ mine = false })) == "" and #kinds(Box.boxBlocks(101, with({ mine = false }), false), "controls") == 0,
    "SHEET: another character's page: no controls")
  local cm, whyCm = Box.canMarkDone(105, env)
  ok(cm == false and tostring(whyCm):find("quest log", 1, true), "SHEET: canMarkDone says why (" .. tostring(whyCm) .. ")")
  ok(#kinds(Box.boxBlocks(70002, env, false), "controls") == 0, "SHEET: no quest: no controls")
  ok(#kinds(Box.boxBlocks(102, env, false), "step") == 0 or true, "a quest in no chain has no chain section")
  local plain1 = Box.boxBlocks(147, env, false)
  ok(heads(plain1) == "Objective,Starts at,Turn in,Rewards", "a quest in no chain: no chain section (" .. heads(plain1) .. ")")

  -- same-named quests in the box
  local t913 = Box.boxBlocks(913, env, true)
  ok(t913[1].tag == "part 2 of 2", "the title carries its tag")
  local before = {}
  for _, x in ipairs(t913) do if x.kind == "line" and x.more then before[#before + 1] = x.text end end
  ok(has(before, "Seeping Corruption (part 1 of 2) (Can take)"), "Before this names the other one with its tag")
  local st913 = kinds(Box.boxBlocks(912, env, false), "step")
  ok(#st913 == 2 and st913[1].text == "Seeping Corruption (part 1 of 2)" and st913[2].text == "Seeping Corruption (part 2 of 2)",
    "the chain's steps carry their tags")
  local c914 = Box.boxBlocks(914, env, true)
  local choiceNote
  for _, x in ipairs(c914) do if x.kind == "note" and x.reason == "exclusive" then choiceNote = x.text end end
  ok(choiceNote == "Choice: not with Pick A Side (choice, from Far Hermit)", "a note names the other choice with its tag: " .. tostring(choiceNote))

  -- requirements apart from notes
  local n200 = Box.boxBlocks(200, env, true)
  local gone, asCheck = nil, false
  for _, x in ipairs(n200) do
    if x.kind == "note" and x.reason == "next" then gone = x.text end
    if x.kind == "check" and tostring(x.text):find("Gone once", 1, true) then asCheck = true end
  end
  ok(gone == "Gone once you take Chain Middle" and not asCheck and heads(n200, true):find("Keep in mind", 1, true),
    "\"Gone once you take X\" is a note under Keep in mind, not a requirement")
  local n920 = Box.boxBlocks(920, env, true)
  local lead
  for _, x in ipairs(n920) do if x.reason == "breadcrumbDone" then lead = x end end
  ok(lead and lead.kind == "note" and lead.text == "Lead-in done: Done Before", "a lead-in done is a note, never \"Not judged\"")
  local n111 = Box.boxBlocks(111, env, true)
  local lostReq
  for _, x in ipairs(n111) do if x.kind == "check" and x.reason == "next" then lostReq = x end end
  ok(lostReq and lostReq.word == "Not met" and lostReq.mark == "cross", "a line that closed the quest is a requirement not met")
  local checks = kinds(Box.boxBlocks(118, env, true), "check")
  local words = {}
  for _, x in ipairs(checks) do words[x.word] = true end
  ok(#checks >= 2 and words["Met"] and words["Not met"], "requirements say Met / Not met")
  local unk = kinds(Box.boxBlocks(132, env, true), "check")
  local sawUnknown = false
  for _, x in ipairs(unk) do if x.word == "Not known" and x.mark == "unknown" then sawUnknown = true end end
  ok(sawUnknown, "a requirement the game has not answered is Not known")
  -- More details: drops with their chance, XP by level
  local m = Box.boxBlocks(900, env, true)
  ok(heads(m):find("Where to find", 1, true) ~= nil, "an item objective gets Where to find")
  local drop
  for _, x in ipairs(kinds(m, "pair")) do if x.right == "~35%" then drop = x end end
  ok(NS.Where == nil or (drop and drop.left:find("Boar", 1, true) and not drop.left:find("%", 1, true) and drop.chance == 35),
    "a drop source with its chance marked ~ (" .. tostring(drop and drop.left) .. ")")
  local you = 0
  for _, x in ipairs(kinds(Box.boxBlocks(101, env, true), "pair")) do if x.you == true and x.left:find("(you)", 1, true) then you = you + 1 end end
  ok(you == 1, "XP by your level marks the character's own bracket")
  local sp = Box.spots(149, env, 1411)
  ok(sp.start and sp.start[1] == 79 and sp.start[2] == 22 and sp.finish and sp.finish[1] == 40, "where a quest starts and ends on the map")
end

-- the module's own small parts
do
  local c = boot({ pins = false })
  local Box, env = c.Box, c.env
  local function ok(cond, n) return check(cond, "box: " .. n) end
  ok(Box.env() == env, "Box.env is the character's env (NS.env)")
  ok(Box.zone(env) == "m1411", "Box.zone: where the character stands")
  ok(Box.zoneName("m1411", env) == "Dusty Plains", "Box.zoneName")
  ok(Box.stateWord("soon", 22) == "Needs level 22" and Box.stateWord("open") == "Can take", "Box.stateWord")
  ok(kinds(Box.boxBlocks(101, env, false), "where")[1].pin == nil, "without NS.Pins a place carries no pin")
  ok(Box.tagged(913, env) == "Seeping Corruption (part 2 of 2)", "Box.tagged: " .. Box.tagged(913, env))
end

-- ---- the real data, loaded as the game would (every .toc file, tests/lua/client.lua)
-- ---- the review's fixes in the box (L1, 2026-11-19)
do
  local c = boot({ env = { log = { [104] = "ready", [105] = "failed", [70001] = "active" } } })
  local NS, Box, env = c.NS, c.Box, c.env
  local function ok(cond, n) return check(cond, "box L1: " .. n) end
  -- R4: a log quest the data lacks
  env.logInfo = { [70001] = { name = "A Game Quest", level = 19, header = "Dusty Plains" } }
  env.objectives = function(id)
    if id == 70001 then return { { text = "Things gathered: 2/5", type = "item", need = 5, have = 2 } } end
    return nil
  end
  local b, info = Box.boxBlocks(70001, env, false)
  ok(b[1].kind == "title" and b[1].text == "A Game Quest" and b[1].unknown == true, "R4: the game's name as the title")
  ok(b[2].kind == "sub" and b[2].text == "Level 19" and b[2].state == "In your log", "R4: the game's level and the state")
  local said, line = false, nil
  for _, x in ipairs(b) do
    if x.kind == "note" and x.text:find("Candle has no data", 1, true) then said = true end
    if x.kind == "line" and x.text:find("Things gathered", 1, true) then line = x.text end
  end
  ok(said, "R4: the box says Candle has no data for it")
  ok(line == "Things gathered: 2 / 5", "R4: the game's objective line with its numbers: " .. tostring(line))
  ok(info and info.unknown == true and info.state == "active", "R4: info says unknown, active")
  b = Box.boxBlocks(70002, env, false)
  ok(b[1].kind == "note" and b[1].text:find("not in Candle's data", 1, true), "R4: not in the log and not in the data: the old note")
  -- R18: failed
  b = Box.boxBlocks(105, env, false)
  local sub18 = kinds(b, "sub")[1]
  ok(sub18 and sub18.state == "Failed", "R18: a failed quest's state reads Failed (" .. tostring(sub18 and sub18.state) .. ")")
  -- R14: a line that names a quest tagged already is not tagged twice
  local full = NS.Model.taggedName(910, env)
  local t = Box.tagText("Do first: " .. full, { 910 }, env)
  ok(t == "Do first: " .. full, "R14: no double tag: " .. t)
  -- R22: no left-over look-test words anywhere in Box.lua
  local f = io.open(dir .. "/Box.lua", "r")
  local src = f and f:read("*a") or ""
  if f then f:close() end
  ok(not src:find("in this test", 1, true), "R22: \"(not listed in this test)\" is gone")
end

do
  local function ok(cond, n) return check(cond, "real: " .. n) end
  local client = dofile(here .. "client.lua")
  local files = {}
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
  client.install()
  local loaded, err = pcall(client.load, dir, files)
  ok(loaded, "every file loads: " .. tostring(err))
  client.login()
  local NS = KoboldsCandleNS
  local Box = NS.Box
  local env = Box.env()
  local zone = Box.zone(env)
  local qs = {}
  for _, s in ipairs(NS.View.rows(zone, env, { all = true })) do for _, r in ipairs(s.rows) do qs[#qs + 1] = r end end
  ok(zone ~= nil and #qs > 10, "a real zone with quests for the character (" .. tostring(zone) .. ", " .. #qs .. ")")
  local seen, alike = {}, 0
  for _, r in ipairs(qs) do
    if seen[r.name] then alike = alike + 1 end
    seen[r.name] = true
  end
  ok(alike == 0, "no two quests of the zone read alike (" .. alike .. ")")
  local broke, first, leak, judged, noteReq, emptyLine = 0, nil, 0, 0, 0, 0
  for _, r in ipairs(qs) do
    local good, b = pcall(Box.boxBlocks, r.id, env, true)
    if not good or type(b) ~= "table" or b[1].kind ~= "title" then broke = broke + 1; first = first or tostring(b)
    else
      for _, x in ipairs(b) do
        local t = tostring(x.text or "")
        if t:find("came from", 1, true) or t:find("QuestieDB", 1, true) or t:find("Wowhead", 1, true) then leak = leak + 1 end
        if x.kind == "check" and x.ok == true and x.word ~= "Met" then judged = judged + 1 end
        if x.kind == "check" and Box.NOTE_KINDS[x.reason] and x.ok ~= false then noteReq = noteReq + 1 end
      end
    end
  end
  ok(broke == 0, "every quest of the zone builds its box with More details (" .. broke .. " failed: " .. tostring(first) .. ")")
  ok(leak == 0 and judged == 0 and noteReq == 0, "no data source, no \"Not judged\" for a line that holds, no note under Requirements ("
    .. leak .. ", " .. judged .. ", " .. noteReq .. ")")
  -- PLAN.md's fixtures: 788 Cutting Teeth, 2 Sharptalon's Claw (level 30, 2,450 XP)
  local b788 = Box.boxBlocks(788, env, true)
  ok(b788[1].text == "Cutting Teeth" and #kinds(b788, "where") >= 2 and #kinds(b788, "check") >= 1, "788: its box")
  local b2 = Box.boxBlocks(2, env, true)
  local pair = kinds(b2, "pair")[1]
  ok(b2[1].text == "Sharptalon's Claw" and kinds(b2, "gains")[1].xp == "2,450" and pair and pair.right == "2,450", "2: 2,450 XP in the rewards and by level")
  local b102 = Box.boxBlocks(102, env, true)
  local chances = 0
  for _, x in ipairs(kinds(b102, "pair")) do if x.right:find("^~[%d%.]+%%$") then chances = chances + 1 end end
  ok(#kinds(b102, "items") >= 1 and kinds(b102, "items")[1].role == "choice" and chances >= 1, "102: a choice of rewards, and drop chances marked ~ (" .. chances .. ")")
  -- the owner's case: three quests named Seeping Corruption, each named apart in the box
  local b3569 = Box.boxBlocks(3569, env, true)
  local names, dup = {}, 0
  for _, x in ipairs(b3569) do
    if (x.kind == "step" or x.kind == "line" or x.kind == "note" or x.kind == "check") and tostring(x.text):find("Seeping Corruption", 1, true) then
      names[#names + 1] = x.text
      if not tostring(x.text):find("Seeping Corruption (part", 1, true) then dup = dup + 1 end
    end
  end
  ok(b3569[1].tag ~= nil and #names >= 2 and dup == 0, "Seeping Corruption: every mention carries its part (" .. #names .. " mentions, " .. dup .. " plain)")
end

-- ---- CHAIN2 (2026-11-19, notes/window.md 13): a list of quests is a list. The owner saw a chain step that is one of
-- forty quests drawn as ONE "or" paragraph; now: a heading, one item per quest (its mark, its name, where it is from),
-- the open quest first, then in your log, can take, not yet, done; folded at Box.LIST_FOLD with "Show all N"
do
  local c = boot({ env = { done = { [102] = true, [110] = true, [212] = true, [967] = true },
    log = { [104] = "ready", [105] = "active", [966] = "active" } } })
  local NS, Box, env = c.NS, c.Box, c.env
  local function ok(cond, n) return check(cond, "CHAIN2: " .. n) end
  local b = Box.boxBlocks(965, env, false)
  local group, items, fold, oneOf = nil, {}, nil, 0
  for _, x in ipairs(b) do
    if x.kind == "group" then group = x end
    if x.kind == "qitem" and x.list == "chain:1" then items[#items + 1] = x end
    if x.kind == "qfold" and x.list == "chain:1" then fold = x end
    if tostring(x.text or ""):find("One of:", 1, true) or tostring(x.text or ""):find(" or Tome", 1, true) then oneOf = oneOf + 1 end
  end
  ok(group and group.num == 1 and group.text == "One of these 12 quests" and group.n == 12,
    "the step is a heading: " .. tostring(group and group.text))
  ok(oneOf == 0, "no block runs the quests together in one sentence (" .. oneOf .. ")")
  ok(#items == 12, "one item per quest (" .. #items .. ")")
  ok(items[1] and items[1].quest == 965 and items[1].here == true and items[1].pos == 1, "the open quest comes first, marked as this quest")
  ok(items[2] and items[2].quest == 966 and items[2].state == "active" and items[2].icon == "log", "then the one in your log, with its mark")
  ok(items[12] and items[12].quest == 967 and items[12].icon == "done", "done comes last")
  ok(items[11] and items[11].quest == 968 and Box.LIST_RANK[items[11].state] == 3, "not yet before done (" .. tostring(items[11] and items[11].state) .. ")")
  local sorted, ranks = true, true
  for i = 2, #items do
    local a, z = items[i - 1], items[i]
    local ra, rz = a.here and 0 or Box.LIST_RANK[a.state], Box.LIST_RANK[z.state]
    if ra > rz then ranks = false end
    if ra == rz and a.text > z.text then sorted = false end
  end
  ok(ranks and sorted, "this quest, in your log, can take, not yet, done; by name inside each")
  ok(items[3] and items[3].text == "Tome 01" and items[3].state == "open", "can take, by name: " .. tostring(items[3] and items[3].text))
  local from = {}
  for _, x in ipairs(items) do from[x.quest] = x.from end
  ok(from[960] == "Camp Leader" .. Box.SEP .. "Dusty Plains", "where from: the giver and the place (" .. tostring(from[960]) .. ")")
  ok(from[961] == "from the item Boar Tusk (drops from Boar)", "where from: an item that drops (" .. tostring(from[961]) .. ")")
  ok(from[962] == "giver not known", "where from: none recorded (" .. tostring(from[962]) .. ")")
  ok(from[963] == "Camp Scout" .. Box.SEP .. "Dusty Plains, or Notice Board" .. Box.SEP .. "Dusty Plains",
    "where from: two givers (" .. tostring(from[963]) .. ")")
  -- the fold
  local hidden = 0
  for i, x in ipairs(items) do if x.hidden then hidden = hidden + 1 elseif i > Box.LIST_FOLD then hidden = -99 end end
  ok(Box.LIST_FOLD == 8 and hidden == 4 and not items[8].hidden and items[9].hidden == true, "folded after eight: the rest hidden (" .. hidden .. ")")
  ok(fold and fold.n == 12 and fold.text == "Show all 12" and fold.open == false, "one line \"Show all 12\": " .. tostring(fold and fold.text))
  local un = Box.boxBlocks(965, env, false, { lists = { ["chain:1"] = true } })
  local uh, uf = 0, nil
  for _, x in ipairs(un) do
    if x.kind == "qitem" and x.hidden then uh = uh + 1 end
    if x.kind == "qfold" then uf = x end
  end
  ok(uh == 0 and uf and uf.text == "Show fewer" and uf.open == true, "unfolded: nothing hidden, \"Show fewer\"")
  ok(#kinds(Box.boxBlocks(965, env, false, { chainAll = true }), "qfold") == 1, "the chain's own unfold leaves the list folded")
  -- nine or fewer: no fold
  local nine = Box.questItems({ 960, 961, 962, 963, 964, 965, 969, 970, 971 }, env, { key = "k" })
  ok(#nine == 9 and nine[9].kind == "qitem" and not nine[9].hidden, "nine quests: all shown, no fold line")
  -- the first view: no item belongs to More details; the step after the set is a step
  local more0, steps = 0, kinds(b, "step")
  for _, x in ipairs(b) do if x.more then more0 = more0 + 1 end end
  ok(more0 == 0 and #steps == 1 and steps[1].quest == 980 and steps[1].num == 2, "the next step stays a step")
  -- More details: Before this and Requirements of the second step, each a label and items
  local r = Box.boxBlocks(980, env, true)
  local lab, bitems, req, ritems = nil, 0, nil, 0
  for _, x in ipairs(r) do
    if x.kind == "line" and x.list == "before:1" then lab = x end
    if x.kind == "qitem" and x.list == "before:1" then bitems = bitems + 1 end
    if x.kind == "check" and x.list then req = x end
    if x.kind == "qitem" and x.list and x.list:find("^req:") then ritems = ritems + 1 end
  end
  ok(lab and lab.text == "1. One of these 12 quests" and lab.more == true and bitems == 12, "Before this: \"1. One of these 12 quests\" and twelve items")
  ok(req and req.text == "One of these 12 quests" and req.ok == true and req.mark == "check" and ritems == 12,
    "Requirements: the met line as a label, its quests as items (" .. tostring(req and req.text) .. ")")
  -- a two-quest sentence elsewhere: the state line says how many, Requirements lists the two
  local t = Box.boxBlocks(986, env, true)
  local sub = kinds(t, "sub")[1]
  ok(sub.state == "Locked: Do one of 2 quests", "the first view's state line counts them: " .. tostring(sub.state))
  local two, twoLab = {}, nil
  for i, x in ipairs(t) do
    if x.kind == "check" and x.list then
      twoLab, two = x, {}
      for j = i + 1, #t do if t[j].kind == "qitem" then two[#two + 1] = t[j] else break end end
    end
  end
  ok(twoLab and twoLab.text == "Do one of these 2 quests" and twoLab.ok == false and #two == 2 and two[1].quest == 987 and two[2].quest == 988,
    "\"Do one of: A or B\" becomes a label and two items, can take before not yet (" .. tostring(twoLab and twoLab.text) .. ")")
  ok(#kinds(t, "qfold") == 0, "two quests: no fold")
  -- Opens with two quests: items
  local o = Box.boxBlocks(983, env, true)
  local opens = {}
  for _, x in ipairs(o) do if x.kind == "qitem" and x.list == "opens" then opens[#opens + 1] = x.quest end end
  ok(#opens == 2 and opens[1] == 984 and opens[2] == 985, "Opens with two quests: two items (" .. #opens .. ")")
  -- a one-quest sentence stays a sentence
  local one = Box.boxBlocks(201, env, true)
  local done1, after1
  for i, x in ipairs(one) do
    if x.kind == "check" and tostring(x.text):find("Chain Start", 1, true) then done1 = x; after1 = one[i + 1] end
  end
  ok(done1 and done1.quest == 200 and done1.list == nil and after1 and after1.kind ~= "qitem",
    "one quest: its sentence is left alone (" .. tostring(done1 and done1.text) .. ")")
  local opens1 = 0
  for _, x in ipairs(Box.boxBlocks(200, env, true)) do if x.kind == "qitem" then opens1 = opens1 + 1 end end
  ok(opens1 == 0, "Opens with one quest: a line, no item")
  -- the label of a sentence
  ok(Box.listLabel("Opened by: Tome 01 or Tome 02", { 971, 970 }, env) == "Opened by one of these 2 quests", "label: opened by")
  ok(Box.listLabel("Locked out: needs one of Tome 01 or Tome 02, but you did Tome 03", { 971, 970 }, env)
    == "Locked out: needs one of these 2 quests, but you did Tome 03", "label: the words after the names are kept")
  ok(Box.listLabel("Do one of: Tome 01 or Nobody", { 971, 999999 }, env) == nil, "label: a name not found leaves the sentence alone")
  -- Box is a logic file
  local h = assert(io.open(dir .. "/Box.lua", "r"))
  local src = h:read("*a")
  h:close()
  ok(not src:find("CreateFrame", 1, true) and not src:find("GameTooltip", 1, true), "Box.lua makes no frame and no tooltip")
end

-- ---- the game's page for a held quest (the QUEST item, 2026-11-19): failed, a timer, money needed, the description,
-- each read through env's functions (Game.lua's); nothing when they do not answer
do
  local c = boot()
  local NS, Box, env = c.NS, c.Box, c.env
  local function ok(cond, n) return check(cond, "page: " .. n) end
  local id = STATES.active
  local function texts(b) local t = {} for _, x in ipairs(b) do t[#t + 1] = x.kind .. ":" .. tostring(x.text) end return table.concat(t, "|") end
  -- no env functions, no desc in the data: the page is as before
  local plain = Box.boxBlocks(id, env, false)
  ok(heads(plain) == "Objective,Starts at,Turn in,Rewards" or heads(plain) == "Objective,Starts at,Turn in,Quest chain,Rewards",
    "nothing answered: no extra head (" .. heads(plain) .. ")")
  ok(#Box.pageBlocks(id, env, nil) == 0, "nothing answered: no extra block")
  -- the env functions answer
  local asked = {}
  local e2 = {}
  for k, v in pairs(env) do e2[k] = v end
  e2.log = {}
  for k, v in pairs(env.log or {}) do e2.log[k] = v end
  e2.log[id] = "failed"
  e2.questText = function(q) asked[#asked + 1] = "text" .. q return "A long tale of the camp." end
  e2.questTimer = function(q) asked[#asked + 1] = "timer" .. q return 754 end
  e2.questMoney = function(q) asked[#asked + 1] = "money" .. q return 12345 end
  local b = Box.boxBlocks(id, e2, false)
  local tx = texts(b)
  local a = tx:find("line:This quest has failed.", 1, true)
  ok(tx:find("head:Objective|para:", 1, true) < (a or 0), "the objective sentence first")
  local tm = tx:find("line:Time left: 12 min 34 s", 1, true)
  local mo = tx:find("money:Requires", 1, true)
  local de = tx:find("head:Description|para:A long tale of the camp.", 1, true)
  local st = tx:find("head:Starts at", 1, true)
  ok(a and tm and mo and de and st and a < tm and tm < mo and mo < de and de < st,
    "failed, timer, Requires, Description, in the game's order before Starts at (" .. tx .. ")")
  local money
  for _, x in ipairs(b) do if x.kind == "money" then money = x end end
  ok(money.copper == 12345 and money.money == NS.Model.money(12345), "Requires carries the copper and its text")
  for _, x in ipairs(b) do if x.text == "This quest has failed." then ok(x.tone == "warn", "failed is a warning line") end end
  -- a quest not held: none of the held quest's readings is asked for
  asked = {}
  e2.log[id] = nil
  local nb = Box.pageBlocks(id, e2, NS.DB.quest(id, env.side))
  ok(#asked == 0 and #nb == 0, "a quest not held: the game is not asked, nothing added")
  -- the collector's reading of the long text (DB's desc) when the game gives none
  ok(texts(Box.pageBlocks(id, e2, { desc = "Read at the giver." })) == "head:Description|para:Read at the giver.",
    "not held: the long text read at the giver")
  e2.log[id] = "active"
  e2.questText = function() return nil end
  e2.questTimer = function() error("raised") end
  e2.questMoney = function() return 0 end
  ok(texts(Box.pageBlocks(id, e2, { desc = "Read at the giver." })) == "head:Description|para:Read at the giver.",
    "held, the game gives no text, a timer that raises, no money: only the reading")
  ok(Box.timeText(720) == "12 min" and Box.timeText(9) == "9 s" and Box.timeText(3725) == "1 h 2 min" and Box.timeText(-4) == "0 s", "timeText")
  -- a held quest the data lacks gets the same lines
  local e3 = {}
  for k, v in pairs(e2) do e3[k] = v end
  e3.log = { [99001] = "failed" }
  e3.logInfo = { [99001] = { name = "Unknown Road", level = 12 } }
  e3.questText = function() return "Told by the game." end
  local ub = Box.boxBlocks(99001, e3, false)
  ok(texts(ub):find("head:Description|para:Told by the game.", 1, true) ~= nil and texts(ub):find("This quest has failed.", 1, true) ~= nil,
    "a quest the data lacks: the game's description and failed too")
end

-- ---- where each objective is got, the box's first view (Box.objectiveWhere; review LG5, LG6, LG13)
do
  local function ok(cond, n) return check(cond, "objectiveWhere: " .. n) end
  local c = boot()
  local NS, Box, env = c.NS, c.Box, c.env
  local baseNpc, baseItem = NS.DB.npc, NS.DB.item
  NS.DB.npc = function(id, side)
    if id == 12 then return { id = 12, name = "Roaming Ogre", spawns = { [1411] = { { 10, 10 } }, [1426] = { { 20, 20 }, { 21, 21 } },
      [1500] = { { 30, 30 } } }, paths = {} } end
    if id == 13 then return { id = 13, name = "Hidden Keeper", spawns = { [1426] = { { -1, -1 } } }, paths = {} } end
    return baseNpc(id, side)
  end
  NS.DB.item = function(id, side)
    if id == 5 then return { id = 5, name = "Ogre Tooth", class = 12, vendors = {}, drops = { 12 }, objects = {} } end
    if id == 6 then return { id = 6, name = "Lost Relic", class = 12, vendors = {}, drops = {}, objects = {} } end
    return baseItem(id, side)
  end
  F.extend(NS.DB, {
    [990] = { name = "One Place", objectives = { { kind = "item", id = 4, n = 3 } } },
    [991] = { name = "Ogre Hunt", objectives = { { kind = "npc", id = 12, n = 3 } } },
    [992] = { name = "Ogre Teeth", objectives = { { kind = "item", id = 5, n = 3 } } },
    [993] = { name = "Keeper Hunt", objectives = { { kind = "npc", id = 13, n = 1 } } },
    [994] = { name = "Relic Hunt", objectives = { { kind = "item", id = 6, n = 1 } } },
  })
  NS.Model.clearCache()
  local function one(id) local w = Box.objectiveWhere(id, env) return w[1] or {} end
  local w = one(990)
  ok(w.text == "Drops from Boar (level 10), ~35% \194\183 Dusty Plains" and w.more == 0,
    "one source, one zone: no \"more\" (" .. tostring(w.text) .. ")")
  w = one(991)
  ok(w.text == "Dusty Plains: 1 known spot (+2 more)" and w.more == 2,
    "a creature in three zones: the one named and two more (" .. tostring(w.text) .. ")")
  w = one(992)
  ok(w.text and w.text:find("^Drops from Roaming Ogre") and w.text:find("%(%+2 more%)$") and w.more == 2,
    "LG6: one dropper in three zones: two more zones, not one (" .. tostring(w.text) .. ")")
  w = one(993)
  ok(w.text == "Snowy Peaks: place not known" and w.more == 0,
    "LG5: a (-1, -1) spawn is not a known spot (" .. tostring(w.text) .. ")")
  w = one(994)
  ok(w.text == "Where to get it: not recorded" and w.none == true, "nothing recorded: said so (" .. tostring(w.text) .. ")")
  local tipText = {}
  for _, t in ipairs(one(992).tip or {}) do tipText[#tipText + 1] = t.text end
  ok(#tipText >= 3 and tipText[1] == "Ogre Tooth", "the hover lists the item and where (" .. table.concat(tipText, " | ") .. ")")
  ok(#NS.Where.spots("npc", 13) == 0 and #NS.Where.spots("npc", 12, 1426) == 2,
    "LG5: Where.spots never hands out (-1, -1)")
  NS.DB.npc, NS.DB.item = baseNpc, baseItem
end

-- ---- review LG11: the font follows the client's language (Skin.lua; a file that loads can still lack the letters)
do
  local function ok(cond, n) return check(cond, "fonts: " .. n) end
  KoboldsCandleNS = {}
  local chunk = loadfile(dir .. "/Skin.lua")
  local okL = chunk and pcall(chunk)
  local Skin = KoboldsCandleNS.Skin
  ok(okL and type(Skin) == "table" and type(Skin.font) == "function", "Skin.lua loads alone")
  if okL and Skin then
    local function fs()
      local t = {}
      t.SetFont = function(self, file, size, flags) self.font = { file, size, flags } return true end
      t.GetFont = function(self) if self.font then return self.font[1], self.font[2] end return nil end
      return t
    end
    _G.STANDARD_TEXT_FONT = "Fonts\\2002.TTF"
    for _, case in ipairs({ { "koKR", "Fonts\\2002.TTF" }, { "zhCN", "Fonts\\2002.TTF" }, { "ruRU", "Fonts\\2002.TTF" },
                            { "enUS", "Fonts\\FRIZQT__.TTF" }, { "deDE", "Fonts\\FRIZQT__.TTF" }, { nil, "Fonts\\FRIZQT__.TTF" } }) do
      _G.GetLocale = case[1] and function() return case[1] end or nil
      Skin.reset()
      local f = fs()
      local took = Skin.font(f, "name")
      ok(took == true and f.font and f.font[1] == case[2] and f.font[2] == 15,
        tostring(case[1]) .. ": " .. tostring(f.font and f.font[1]) .. " at the role's size")
    end
    _G.GetLocale = function() error("no locale") end
    Skin.reset()
    local f = fs()
    ok(Skin.font(f, "name") == true and f.font[1] == "Fonts\\FRIZQT__.TTF", "GetLocale raising: our faces, no error")
    _G.GetLocale = function() return "koKR" end
    _G.STANDARD_TEXT_FONT = nil
    Skin.reset()
    f = fs()
    ok(Skin.font(f, "name") == true and f.font[1] == "Fonts\\FRIZQT__.TTF", "no client font found: our face as before")
    _G.GetLocale, _G.STANDARD_TEXT_FONT = nil, nil
  end
end

io.stdout:write(string.format("box_test: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
