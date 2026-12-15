-- The quest list as the owner asked on 2026-11-22 (P2-043), looking at it beside the map: "Quests that are in your
-- log unfinished do not need to be sorted by quest giver they can just show together stacked sorted by level. I'd
-- like for the names of green quests to show green but their icon show yellow ! or ?. same with orange ones that you
-- have. For quests that are finished those can be sorted by quest giver and should be separate under in a completed
-- section. The You can take section doesn't have a good indication if its minimized or max. can you add a +/- there
-- and to the in your log section."
-- The whole addon in .toc order on the shared stand-in client, the real data, a Durotar log made for it. Held here:
--   1. "In your log": the unfinished quests only, one stack, no sub-heading, lowest level first (then by name);
--   2. "Completed": the quests ready to hand in, a section of its own right under it, grouped by the person who
--      takes them;
--   3. a row's name keeps the difficulty colour, its "!" or "?" is yellow whatever the difficulty; a padlock, a
--      repeatable quest's blue and a low level quest's grey are kept;
--   5. (P2-043-D1, the owner 2026-11-24: "Yellow once you have it: a grey quest in your log gets a yellow !, and a
--      yellow ? when ready to hand in; grey icons are left only on low level quests you have not taken") a low level
--      quest you HAVE has a yellow icon, in the list and wherever else a quest's "!" is drawn beside its name;
--   4. every heading that folds says so: "- " open, "+ " folded, and a click folds and unfolds.
--   luajit tests/lua/loglist_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local S = client.defaultState()
-- the log: Durotar quests of several levels, three of them ready to hand in (two people take them)
S.log = {
  { header = true, title = "Durotar" },
  { id = 816, title = "Lost But Not Forgotten", level = 11 },
  { id = 784, title = "Vanquish the Betrayers", level = 7, complete = true },
  { id = 5441, title = "Lazy Peons", level = 4 },
  { id = 812, title = "Need for a Cure", level = 9 },
  { id = 786, title = "Thwarting Kolkar Aggression", level = 8, complete = true },
  { id = 840, title = "Conscript of the Horde", level = 12 },
  { id = 815, title = "Break a Few Eggs", level = 8, complete = true },
  { id = 2161, title = "A Peon's Burden", level = 5 },
  { id = 97225, title = "Forgotten Loa Idols", level = 9 },
}
for _, e in ipairs(S.log) do
  if e.id then S.quests[e.id] = S.quests[e.id] or { title = e.title, level = e.level } end
end
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W = NS.Window
local st = W.state
local Panel = NS.Panel

W.toggle(true)
client.run(1)
eq(st.zone, "m1411", "the window opens on Durotar")
local panel = W.panel()

-- the list cut into its sections: { key, title, n, folded, items = { the items under the heading } }
local function sections()
  local out, cur = {}, nil
  for _, it in ipairs((panel:Items())) do
    if it.kind == "head" then
      cur = { key = it.key, title = it.title, n = it.n, folded = it.folded, items = {} }
      out[#out + 1] = cur
      out[it.key] = cur
    elseif cur then
      cur.items[#cur.items + 1] = it
    end
  end
  return out
end

-- ============================================================ 1. In your log: one stack by level
local secs = sections()
local log = secs.log
ok(log ~= nil, "the list has the section In your log")
eq(log and log.title, "In your log", "its title")
local stack, groups, wrongMark = {}, 0, 0
for _, it in ipairs(log and log.items or {}) do
  if it.kind == "group" then groups = groups + 1
  elseif it.kind == "row" then
    stack[#stack + 1] = it.row
    if it.row.mark.mark ~= "progress" then wrongMark = wrongMark + 1 end
  end
end
eq(groups, 0, "In your log has no sub-heading (no person, no place)")
eq(wrongMark, 0, "In your log holds only quests that are not finished")
eq(#stack, 6, "the six unfinished quests of the log")
eq(log and log.n, 6, "and the heading counts them")
local order = {}
for i, r in ipairs(stack) do order[i] = r.level .. " " .. r.name end
eq(table.concat(order, " | "),
  "4 Lazy Peons | 5 A Peon's Burden | 9 Forgotten Loa Idols | 9 Need for a Cure | 11 Lost But Not Forgotten | 12 Conscript of the Horde",
  "lowest level first, the same level by name")

-- Panel.logSplit by itself: any rows, unknown and scaling levels last, nothing lost
local function row(id, name, level, mark) return { id = id, name = name, level = level, mark = { mark = mark or "progress" } } end
local a, b = Panel.logSplit({ row(1, "Zed", 30), row(2, "Ready one", 5, "turnin"), row(3, "Scales", -1), row(4, "Alpha", 30),
  row(5, "No level", nil), row(6, "Low", 2), row(7, "Alpha", 30), row(8, "Ready two", 40, "turnin") })
local ids = {}
for i, r in ipairs(a) do ids[i] = r.id end
eq(table.concat(ids, ","), "6,4,7,1,5,3", "logSplit: by level, then name, then id; a scaling or unknown level last (those two by name)")
eq(#b, 2, "logSplit: the ready rows apart")
eq(b[1].id .. "," .. b[2].id, "2,8", "logSplit: the ready rows keep the order they came in")

-- ============================================================ 2. Completed: its own section, by person
local done = secs[Panel.DONE_KEY]
ok(done ~= nil, "the list has a section for the quests ready to hand in")
eq(done and done.title, "Completed", "its title is Completed")
eq(done and done.n, 3, "it counts the three ready quests")
local at
for i, s in ipairs(secs) do if s.key == "log" then at = i end end
eq(secs[(at or 0) + 1] and secs[at + 1].key, Panel.DONE_KEY, "Completed comes right under In your log")
local people, readyIds, cur, stray = {}, {}, nil, 0
for _, it in ipairs(done and done.items or {}) do
  if it.kind == "group" then
    eq(it.sub, "place", "a sub-heading of Completed is the person who takes the quests")
    cur = { name = it.name, n = it.n, rows = {} }
    people[#people + 1] = cur
  elseif it.kind == "row" then
    if not cur then stray = stray + 1 else cur.rows[#cur.rows + 1] = it.row end
    readyIds[it.row.id] = true
    eq(it.row.mark.mark, "turnin", it.row.name .. " under Completed is ready to hand in")
  end
end
eq(stray, 0, "every Completed quest is under a person")
ok(readyIds[784] and readyIds[786] and readyIds[815], "the three ready quests are there")
ok(#people >= 2, "more than one person (" .. #people .. ")")
for _, p in ipairs(people) do
  eq(#p.rows, p.n, p.name .. ": the sub-heading counts its quests")
  for _, r in ipairs(p.rows) do
    -- the person is the one the quest is handed in to (row.place), as the list grouped ready quests before
    eq(r.place and r.place.name, p.name, r.name .. " is under the person it is handed in to")
  end
end
for _, r in ipairs(stack) do ok(not readyIds[r.id], r.name .. " is not in both sections") end

-- You can take keeps its "near <person>" sub-headings
local take = secs.take
ok(take ~= nil, "You can take is there")
local near = 0
for _, it in ipairs(take and take.items or {}) do
  if it.kind == "group" and it.sub == "area" and tostring(it.name):find("^near ") then near = near + 1 end
end
ok(near >= 2, "You can take is still grouped \"near <person>\" (" .. near .. ")")

-- ============================================================ 3. the icon is yellow, the name keeps its colour
eq(Panel.iconColour({ mark = "take", colour = "green" }), "yellow", "a green quest to take: a yellow !")
eq(Panel.iconColour({ mark = "take", colour = "orange" }), "yellow", "an orange quest to take: a yellow !")
eq(Panel.iconColour({ mark = "take", colour = "yellow" }), "yellow", "a yellow one stays yellow")
eq(Panel.iconColour({ mark = "progress", colour = "green" }), "yellow", "a green quest in the log: a yellow !")
eq(Panel.iconColour({ mark = "progress", colour = "orange" }), "yellow", "an orange quest in the log: a yellow !")
eq(Panel.iconColour({ mark = "turnin", colour = "green" }), "yellow", "a green quest ready to hand in: a yellow ?")
eq(Panel.iconColour({ mark = "turnin", colour = "orange" }), "yellow", "an orange one: a yellow ?")
-- kept: the colour says something other than how hard the quest is
eq(Panel.iconColour({ mark = "take", colour = "blue" }), "blue", "a repeatable quest's blue ! is kept")
eq(Panel.iconColour({ mark = "turnin", colour = "blue" }), "blue", "and its blue ?")
eq(Panel.iconColour({ mark = "take", colour = "grey" }), "grey", "a low level quest's grey ! is kept")
eq(Panel.iconColour({ mark = "lock", colour = "red" }), "red", "a padlock keeps its colour (too low: red)")
eq(Panel.iconColour({ mark = "lock", colour = "green" }), "green", "a padlock keeps its colour (green)")
eq(Panel.iconColour({ mark = "done", colour = "green" }), "green", "a done quest's tick is not touched")

-- the rows as painted: the mark widget's colour and the name's (the stand-in's font strings keep no colour: the
-- row widgets' names are made to write theirs down)
W.paint()
for _, p in ipairs(panel.rowPool) do
  p.name.SetTextColor = function(self, r, g, b) rawset(self, "rgb", { r, g, b }) end
end
W.paint()
local drawn = panel.view.rows or {}
ok(#drawn > 5, "rows are painted (" .. #drawn .. ")")
local seen = { take = {}, progress = {}, turnin = {} }
local badIcon, badName = nil, nil
for i, d in ipairs(drawn) do
  if d.mark == "take" or d.mark == "progress" or d.mark == "turnin" then
    if d.colour == "green" or d.colour == "orange" or d.colour == "yellow" then
      seen[d.mark][d.colour] = true
      if d.icon ~= "yellow" then badIcon = d.name .. " (" .. tostring(d.icon) .. ")" end
    end
    local want = NS.Skin.colour(d.colour or "yellow")
    local got = panel.rowPool[i] and rawget(panel.rowPool[i].name, "rgb")
    if not (got and got[1] == want[1] and got[2] == want[2] and got[3] == want[3]) then
      badName = d.name .. " (not " .. tostring(d.colour) .. ")"
    end
  end
end
local gc, yc = NS.Skin.colour("green"), NS.Skin.colour("yellow")
ok(gc[1] ~= yc[1] or gc[2] ~= yc[2] or gc[3] ~= yc[3], "green and yellow are different colours")
ok(badIcon == nil, "every !/? painted is yellow whatever the difficulty: " .. tostring(badIcon))
ok(badName == nil, "every name painted keeps the quest's difficulty colour: " .. tostring(badName))
ok(seen.progress.green and seen.take.green, "green quests were among the rows painted (in the log and to take)")
ok(seen.turnin.green or seen.turnin.yellow or seen.turnin.orange, "a ready quest was among the rows painted")
-- the widgets themselves
local pool = panel.rowPool
local widgetBad, checked = nil, 0
for i, d in ipairs(drawn) do
  local p = pool[i]
  if p and p.mark and (d.mark == "take" or d.mark == "progress" or d.mark == "turnin") and d.colour == "green" then
    checked = checked + 1
    if p.mark.colourKey ~= "yellow" then widgetBad = d.name .. " (" .. tostring(p.mark.colourKey) .. ")" end
  end
end
ok(checked > 0 and widgetBad == nil, "the mark widgets of green quests were set yellow (" .. checked .. " checked): " .. tostring(widgetBad))

-- ============================================================ 4. every heading says whether it is open
local function headText(key)
  for _, p in ipairs(panel.headPool) do
    if p.key == key and p.b.shown ~= false then return p.title.text end
  end
  return nil
end
local function headOf(key) for _, h in ipairs(panel.view.heads or {}) do if h.key == key then return h end end return nil end
local function clickHead(key)
  for _, p in ipairs(panel.headPool) do
    if p.key == key then p.b.scripts.OnClick(p.b, "LeftButton") return true end
  end
  return false
end
for _, key in ipairs({ "log", Panel.DONE_KEY, "take" }) do
  local title = key == "log" and "IN YOUR LOG" or (key == "take" and "YOU CAN TAKE" or "COMPLETED")
  W.paint()
  eq(headText(key), "- " .. title, key .. ": open, the heading starts with -")
  eq(headOf(key) and headOf(key).sign, "-", key .. ": the drawn heading says -")
  ok(clickHead(key), key .. ": the heading takes a click")
  eq(st.folded[key], true, key .. ": the click folds it")
  W.paint()
  eq(headText(key), "+ " .. title, key .. ": folded, the heading starts with +")
  eq(headOf(key) and headOf(key).sign, "+", key .. ": the drawn heading says +")
  eq(#(sections()[key].items), 0, key .. ": folded, nothing under it")
  ok(sections()[key].n > 0, key .. ": folded, the heading still counts its quests")
  -- remembered while other things change (the same state.folded as every other heading)
  st:setZone("m1413", "pick"); st:setZone("m1411", "pick")
  eq(st.folded[key], true, key .. ": still folded after another zone and back")
  clickHead(key)
  eq(st.folded[key], false, key .. ": a second click unfolds it")
  W.paint()
  eq(headText(key), "- " .. title, key .. ": open again")
end
-- the headings that had the sign keep it
W.paint()
for _, h in ipairs(panel.view.heads or {}) do
  ok(h.sign == "+" or h.sign == "-", "the heading " .. tostring(h.title) .. " has a sign (" .. tostring(h.sign) .. ")")
end

-- ============================================================ 5. a low level quest you have: yellow (P2-043-D1)
-- the rule itself
eq(Panel.iconColour({ mark = "progress", colour = "grey" }), "yellow", "a grey quest in your log: a yellow !")
eq(Panel.iconColour({ mark = "turnin", colour = "grey" }), "yellow", "a grey quest ready to hand in: a yellow ?")
eq(Panel.iconColour({ mark = "take", colour = "grey" }), "grey", "a grey quest you have not taken: its ! stays grey")
eq(Panel.iconColour({ colour = "grey" }), "grey", "(no mark means to take: grey stays)")
eq(Panel.iconColour({ mark = "progress", colour = "blue" }), "blue", "a repeatable quest in your log keeps its blue")
eq(Panel.iconColour({ mark = "lock", colour = "grey" }), "grey", "a padlock is not touched")
eq(Panel.iconColour({ mark = "done", colour = "grey" }), "grey", "nor a done quest's tick")
-- the one rule every other place uses for a quest's mark beside its name (the table, the quest page, the chain box)
local Sk = NS.Skin
ok(type(Sk.heldColour) == "function", "Skin.heldColour is there")
if type(Sk.heldColour) == "function" then
  eq(Sk.heldColour("progress", "grey"), "yellow", "heldColour: held and grey -> yellow")
  eq(Sk.heldColour("turnin", "grey"), "yellow", "heldColour: ready and grey -> yellow")
  eq(Sk.heldColour("take", "grey"), "grey", "heldColour: not taken and grey -> grey")
  eq(Sk.heldColour(nil, "grey"), "grey", "heldColour: no mark -> unchanged")
  for _, mk in ipairs({ "take", "progress", "turnin", "lock", "done", "never" }) do
    for _, col in ipairs({ "green", "yellow", "orange", "red", "blue", "done", "dim" }) do
      if Sk.heldColour(mk, col) ~= col then ok(false, "heldColour changes only grey: " .. mk .. " " .. col) end
    end
  end
  eq(Sk.heldColour("lock", "grey"), "grey", "heldColour: a padlock keeps grey")
  eq(Sk.heldColour("done", "grey"), "grey", "heldColour: a done tick keeps grey")
end
do      -- every place that turns a held quest's mark into the "!" beside its name asks that rule
  local function src(name)
    local f = assert(io.open(dir .. "/" .. name, "rb"))
    local s = f:read("*a")
    f:close()
    return s
  end
  for name, n in pairs({ ["TableView.lua"] = 1, ["QuestSheet.lua"] = 3, ["GraphBox.lua"] = 1 }) do
    local s = src(name)
    local _, sets = s:gsub('mark == "progress" and "take" or', "")
    local _, asked = s:gsub('mark == "progress" and "take" or [^\n]-heldColour%(', "")
    eq(sets, n, name .. ": " .. n .. " place(s) draw a held quest's mark as \"!\"")
    eq(asked, sets, name .. ": each of them asks Skin.heldColour for the colour")
  end
end
-- the rows as painted. The character is level 12 and the game's grey range is 5: Lazy Peons (4) and A Peon's Burden
-- (5) are grey and in the log, not finished.
W.paint()
for _, p in ipairs(panel.rowPool) do
  p.name.SetTextColor = function(self, r, g, b) rawset(self, "rgb", { r, g, b }) end
end
W.paint()
local greyC = Sk.colour("grey")
local function painted(name)
  for i, d in ipairs(panel.view.rows or {}) do
    if d.name == name then return d, panel.rowPool[i] end
  end
  return nil
end
for _, name in ipairs({ "Lazy Peons", "A Peon's Burden" }) do
  local d, p = painted(name)
  ok(d ~= nil and d.mark == "progress" and d.colour == "grey", name .. " is painted, in the log and grey")
  if d then
    eq(d.icon, "yellow", name .. " (grey, in your log): its ! is yellow")
    eq(p.mark.mark, "take", name .. ": drawn as a !")
    eq(p.mark.colourKey, "yellow", name .. ": the mark widget was set yellow")
    local got = rawget(p.name, "rgb")
    ok(got and got[1] == greyC[1] and got[2] == greyC[2] and got[3] == greyC[3], name .. ": the name stays grey")
  end
end
-- a low level quest NOT taken keeps its grey !: painted through a row widget of the list itself (this Durotar
-- list holds no such row to take: its low level quests the character has not done are under "Not yet" with a padlock)
do
  local p = panel.rowPool[1]
  local icon = Panel.iconColour({ mark = "take", colour = "grey" })
  p.mark:Set("take", icon, 16)
  ok(p.mark.mark == "take" and p.mark.colourKey == "grey", "a low level quest not taken: the mark widget is a grey !")
  W.paint()
end
-- no row of a quest you have is drawn with a grey icon
local greyHeld = nil
for _, d in ipairs(panel.view.rows or {}) do
  if (d.mark == "progress" or d.mark == "turnin") and d.icon == "grey" then greyHeld = d.name end
end
ok(greyHeld == nil, "no quest you have is drawn with a grey icon: " .. tostring(greyHeld))
-- Lazy Peons becomes ready to hand in: it moves to Completed with a yellow ?
for _, e in ipairs(S.log) do if e.id == 5441 then e.complete = true end end
client.fire("QUEST_LOG_UPDATE")
client.run(1)
W.paint()
for _, p in ipairs(panel.rowPool) do
  p.name.SetTextColor = function(self, r, g, b) rawset(self, "rgb", { r, g, b }) end
end
W.paint()
do
  local d, p = painted("Lazy Peons")
  ok(d ~= nil and d.mark == "turnin" and d.colour == "grey", "Lazy Peons, ready to hand in, is painted (still a grey quest)")
  if d then
    eq(d.icon, "yellow", "Lazy Peons (grey, ready): its ? is yellow")
    eq(p.mark.mark, "turnin", "drawn as a ?")
    eq(p.mark.colourKey, "yellow", "the mark widget was set yellow")
    local got = rawget(p.name, "rgb")
    ok(got and got[1] == greyC[1] and got[2] == greyC[2] and got[3] == greyC[3], "its name stays grey")
  end
end

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local errs = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
eq(#errs, 0, "NS.caught recorded nothing (" .. tostring(errs[1]) .. ")")
t.done("loglist_mock")
