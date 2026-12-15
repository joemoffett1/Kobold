-- Quests that are not in the game yet (ticket P2-055; the owner's ruling P3-051-D2): "Hidden from the map, the zone
-- lists and the level view; still found by search, greyed, with the label 'not in the game yet'; one switch in the
-- options shows them everywhere. This covers both the certain and the likely ones." And the game beats the mark: a
-- quest in the character's log or handed in is shown as usual.
-- The whole addon in .toc order on the shared stand-in client, with the real data of the workshop beside this repo
-- (KoboldDB_Quests/DataPresence.lua, kobold-db ticket P3-053). Where a check must not depend on what the data holds
-- today it follows the data; the owner's three examples are pinned by name. Nothing here was seen in game.
--   luajit tests/lua/notingame_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

local LABEL = "not in the game yet"
local SPAULDERS, ECHOES, ATIESH = 8544, 9033, 9251       -- the owner's three examples (P3-053)
local SILITHUS, AQ, NAXX, LEGENDARY = "m1451", "m320", "m166", "s344"

-- A level 60 Horde character. o.log / o.done: quest ids put in the log / the game's completed list.
local function boot(o)
  o = o or {}
  local S = client.defaultState()
  S.player.level = 60
  for _, id in ipairs(o.log or {}) do S.log[#S.log + 1] = { id = id, title = "quest " .. id, level = 60 } end
  for _, id in ipairs(o.done or {}) do S.completed[#S.completed + 1] = id end
  client.install(S)
  _G.UISpecialFrames = {}
  if o.settings then _G.KoboldsCandleDB = { settings = o.settings } else _G.KoboldsCandleDB = nil end
  local loaded, err = pcall(client.load, dir, files)
  ok(loaded, "every file loads in .toc order: " .. tostring(err))
  client.login()
  return KoboldsCandleNS, S
end

local function setOf(ids) local s = {} for _, id in ipairs(ids or {}) do s[id] = true end return s end
-- the ids of every row View.rows lists for a zone (every section, "other" too)
local function listed(NS, key, env)
  local secs = NS.View.rows(key, env, { all = true })
  local ids, n = {}, 0
  for _, s in ipairs(secs) do for _, r in ipairs(s.rows) do ids[r.id] = true n = n + 1 end end
  return ids, n
end
-- the ids on every quest mark of a zone's map: the ONE model both Candle's map, the game's map and the minimap draw
local function marked(NS, key, env)
  local lay = {}
  for _, d in ipairs(NS.Marks.LAYERS) do lay[d.key] = true end
  local m = NS.Marks.build(key, env, { merge = 0, layers = lay })
  local ids, n = {}, 0
  for _, g in ipairs(m.givers or {}) do for _, id in ipairs(g.ids or {}) do ids[id] = true end n = n + 1 end
  return ids, n
end
local function anyOf(set, marks) for id in pairs(set) do if marks[id] then return id end end return nil end
local function plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- ====================================================================================================================
-- 1. the mark as the data ships it, and the rule
-- ====================================================================================================================
local NS = boot()
local DB, M, V, WM = NS.DB, NS.Model, NS.View, NS.WorldMap
local meta = DB.notInGameMeta()
if not ok(type(DB.notInGame) == "function" and type(meta) == "table" and (meta.certain or 0) > 0,
  "the data addon beside this repo ships the mark (kobold-db/KoboldDB_Quests/DataPresence.lua)") then
  t.done("notingame_mock")
  return
end
local env = NS.env()
eq(env.level, 60, "the character is level 60")
eq(env.side, "H", "... and Horde")
eq(env.showNotInGame, false, "the env says the switch is off")

local MARKS, nCertain, nLikely = {}, 0, 0
for _, id in ipairs(DB.questIds()) do
  local lv = M.notInGame(id)
  if lv then MARKS[id] = lv end
  if lv == "certain" then nCertain = nCertain + 1 elseif lv == "likely" then nLikely = nLikely + 1 end
end
eq(nCertain, meta.certain, "the certain marks are the number the data states")
eq(nLikely, meta.likely, "the likely marks are the number the data states")
ok(nCertain > 100 and nLikely > 50, "several hundred quests are marked (" .. nCertain .. " certain, " .. nLikely .. " likely)")
for _, e in ipairs({ { SPAULDERS, "Conqueror's Spaulders" }, { ECHOES, "Echoes of War" }, { ATIESH, "Atiesh, the Befouled Greatstaff" } }) do
  local q = DB.quest(e[1], "H")
  ok(q and q.name == e[2] and M.notInGame(e[1]) == "certain" and M.notInGameHidden(e[1], env) == true,
    "\"" .. e[2] .. "\" is marked certain and hidden")
end
do
  local level, why = M.notInGame(SPAULDERS)
  ok(level == "certain" and type(why) == "string" and why ~= "", "the mark comes with its reason in plain words (" .. tostring(why) .. ")")
  ok(M.notInGame(788) == nil and M.notInGameHidden(788, env) == false and M.notInGameNote(788, env) == nil,
    "a quest with no mark (\"Cutting Teeth\") is not hidden and has no label")
  ok(M.notInGame(nil) == nil and M.notInGame("x") == nil and M.notInGameHidden(nil, env) == false
    and M.notInGameHidden(SPAULDERS, nil) == true, "nonsense is not marked; without an env a marked quest is hidden")
  eq(M.notInGameNote(SPAULDERS, env), LABEL, "the label is \"" .. LABEL .. "\"")
end
-- a likely one in a zone, for the checks below: both levels are treated the same
local LIKELY, LIKELY_ZONE
for _, key in ipairs(DB.zones()) do
  local z = DB.zone(key, "H")
  for _, id in ipairs(z and z.quests or {}) do
    local q = DB.quest(id, "H")
    if not LIKELY and MARKS[id] == "likely" and q and (q.side == nil or q.side == "H") then LIKELY, LIKELY_ZONE = id, key end
  end
end
ok(LIKELY ~= nil and M.notInGameHidden(LIKELY, env) == true,
  "a likely one is hidden exactly as a certain one (quest " .. tostring(LIKELY) .. " of " .. tostring(LIKELY_ZONE) .. ")")

-- ====================================================================================================================
-- 2. no mark on the map and the minimap; not in the zone lists, the level view or their counts
-- ====================================================================================================================
local ZONES = {}
for _, key in ipairs(DB.zones()) do ZONES[#ZONES + 1] = key end
local function sweep(e)
  local out = { rows = 0, marks = 0, rowsHit = nil, marksHit = nil, counted = 0, leftOut = 0, zonesWithRows = 0 }
  for _, key in ipairs(ZONES) do
    local ids, n = listed(NS, key, e)
    out.rows = out.rows + n
    local _, info = NS.View.rows(key, e, { all = true })
    if info.total > 0 then out.zonesWithRows = out.zonesWithRows + 1 end      -- quests of its own (not the log's)
    for id in pairs(ids) do if MARKS[id] and not out.rowsHit then out.rowsHit = id end end
    local z = DB.zone(key, e.side)
    if z and z.map then
      local mids, mn = marked(NS, key, e)
      out.marks = out.marks + mn
      out.marksHit = out.marksHit or anyOf(MARKS, mids)
    end
    local c = M.zoneCount(key, e)
    out.counted = out.counted + c.total + c.never + c.repeatable + c.seasonal
    out.leftOut = out.leftOut + (c.notInGame or 0)
  end
  return out
end
local off = sweep(env)
eq(off.rowsHit, nil, "switch off: no marked quest is a row of any zone's list (" .. off.rows .. " rows in " .. #ZONES .. " zones)")
eq(off.marksHit, nil, "switch off: no marked quest is on a quest mark of any zone's map (" .. off.marks .. " marks)")
ok(off.leftOut > 0, "switch off: the zone counts leave " .. off.leftOut .. " quests out")
do
  local ids = listed(NS, AQ, env)
  ok(ids[SPAULDERS] == nil, "\"Conqueror's Spaulders\" is gone from Ahn'Qiraj's list")
  local _, info = V.rows(SILITHUS, env, { all = true })
  ok(info.notInGame > 0, "Silithus' list says how many it left out (" .. info.notInGame .. ")")
  local c = M.zoneCount(NAXX, env)
  ok(c.total == 0 and c.text == "0 / 0" and c.notInGame > 0, "Naxxramas counts no quest (" .. c.text .. ", " .. tostring(c.notInGame) .. " left out)")
  -- the count the zone list and the level view show (Counts.lua) is the same figure
  local Cn = NS.Counts
  local tries = 0
  while Cn.zone(SILITHUS) == nil and tries < 400 do client.run(0.1) tries = tries + 1 end
  local a, b = Cn.zone(SILITHUS), M.zoneCount(SILITHUS, env)
  ok(a ~= nil and a.total == b.total and a.done == b.done and a.text == b.text and a.notInGame == b.notInGame,
    "Silithus: the count the lists show equals the model's (" .. tostring(a and a.text) .. ", " .. tostring(a and a.notInGame) .. " left out)")
  -- hubs: a giver with only marked quests is no giver
  local bad
  for _, h in ipairs(M.hubs(SILITHUS, "H", env)) do
    for _, g in ipairs(h.givers) do for _, id in ipairs(g.quests) do if MARKS[id] then bad = id end end end
  end
  eq(bad, nil, "Silithus: no giver of the map is counted for a marked quest")
end
-- the minimap draws Marks.build's model for the character's own zone: the same model, asked the same way
do
  local MM = NS.MiniMarks
  ok(type(MM) == "table" and type(MM.look) == "function", "the minimap's marks are loaded")
  local mids = marked(NS, "m1454", env)
  eq(anyOf(MARKS, mids), nil, "Orgrimmar (where the minimap would draw): no marked quest in the model the minimap draws")
end
-- the level view: the walk it steps (Now.atLevel) and its own model
local function levelIds(e)
  local rows = NS.Now.atLevel(e)
  local ids, n = {}, 0
  for _, r in ipairs(rows) do for _, id in ipairs(r.ids) do ids[id] = true n = n + 1 end end
  return ids, n
end
local lvOff, lvOffN = levelIds(env)
eq(anyOf(MARKS, lvOff), nil, "switch off: no marked quest among the level view's takeable quests (" .. lvOffN .. ")")
do
  local LV = NS.LevelView
  LV.computeNow()
  ok(LV.walk.done, "the level view's own walk ran")
  local hit, n = nil, 0
  for _, row in pairs(LV.walk.byZone) do for _, id in ipairs(row.ids or {}) do n = n + 1 if MARKS[id] then hit = id end end end
  ok(hit == nil and n == lvOffN, "... and holds no marked quest (" .. n .. " quests)")
end
-- the All quests table and every filter built on Query
do
  local rows, job = NS.Query.run({ filters = {} }, env)
  local hit
  for _, r in ipairs(rows) do if MARKS[r.id] then hit = r.id end end
  ok(hit == nil and job.stats.notInGame == nCertain + nLikely,
    "switch off: the All quests table lists no marked quest (" .. #rows .. " rows, " .. tostring(job.stats.notInGame) .. " left out)")
end
-- levelling: a marked quest never counts as "opened"
do
  local before = NS.Now.levelEnv(env, 1)
  local _, _, acc = NS.Now.opened(before, env)
  eq(anyOf(MARKS, setOf(acc.ids)), nil, "no marked quest counts as opened by levelling (" .. #acc.ids .. " opened from 1 to 60)")
end

-- ====================================================================================================================
-- 3. search still finds a marked quest: greyed, with the label; 4. its own page says so
-- ====================================================================================================================
local SV = NS.SearchView
do
  local guard = 0
  while not SV.ready("H") and guard < 200 do SV.step("H") guard = guard + 1 end
  ok(SV.ready("H"), "the search index is whole")
  local res = SV.query("Conqueror's Spaulders", env)
  local found
  for _, r in ipairs(res.quests or {}) do if r.id == SPAULDERS then found = r end end
  ok(found ~= nil, "a search for \"Conqueror's Spaulders\" finds it")
  local row = SV.questRow(SPAULDERS, env)
  eq(row.colour, "grey", "its line is greyed")
  ok(row.notInGame == LABEL and row.right:sub(1, #LABEL) == LABEL, "... and carries the label (" .. tostring(row.right) .. ")")
  local lines = SV.lines(res, env, { open = {}, rows = {} })
  local line
  for _, l in ipairs(lines) do if l.kind == "quest" and l.quest == SPAULDERS then line = l end end
  ok(line and line.colour == "grey" and tostring(line.right):find(LABEL, 1, true) and line.notInGame == LABEL,
    "the Search view's own line for it: grey, with the label")
  local chat = table.concat(SV.chatLines(res, env), "\n")
  ok(chat:find("Conqueror's Spaulders", 1, true) and chat:find(LABEL, 1, true), "/candle find says the label too")
  local byId = SV.query(tostring(ATIESH), env)
  ok(byId.quests[1] and byId.quests[1].id == ATIESH and SV.questRow(ATIESH, env).notInGame == LABEL,
    "a search by its number finds \"Atiesh, the Befouled Greatstaff\", labelled")
  local lk = SV.questRow(LIKELY, env)
  ok(lk.colour == "grey" and lk.notInGame == LABEL, "a likely one is greyed and labelled the same way")
  local plainRow = SV.questRow(788, env)
  ok(plainRow.notInGame == nil and not tostring(plainRow.right):find(LABEL, 1, true), "a quest with no mark has no label in search")
end
local function pageLine(NS_, id, e)
  local blocks = NS_.Box.boxBlocks(id, e, true)
  for _, b in ipairs(blocks) do if b.notInGame then return b end end
  return nil
end
do
  local b = pageLine(NS, SPAULDERS, env)
  local _, why = M.notInGame(SPAULDERS)
  ok(b ~= nil and b.kind == "line" and b.text == "Not in the game yet: " .. why .. ".",
    "the quest's own page says \"" .. tostring(b and b.text) .. "\"")
  local b2 = pageLine(NS, LIKELY, env)
  ok(b2 ~= nil and b2.text:find("^Not in the game yet"), "a likely one's page says it too (" .. tostring(b2 and b2.text) .. ")")
  eq(pageLine(NS, 788, env), nil, "a quest with no mark has no such line on its page")
end

-- ====================================================================================================================
-- 5. one switch in the options: off by default, shows them everywhere, remembered
-- ====================================================================================================================
local function rowOf(NS_, key)
  for _, s in ipairs(NS_.Settings.model()) do
    for _, r in ipairs(s.rows) do if r.key == key then return r, s end end
  end
  return nil
end
do
  local r, sec = rowOf(NS, "list.notInGame")
  ok(r ~= nil and r.shown == true and r.kind == "switch", "the settings panel has the switch")
  eq(r and r.label, "Show quests that are not in the game yet", "its label")
  eq(sec and sec.title, "The list", "it is in the section \"The list\"")
  eq(r and r.value, false, "it is off by default")
  ok(r and tostring(r.line):find(tostring(nCertain + nLikely), 1, true) and tostring(r.line):find("Search still finds them", 1, true),
    "its line says what off means and how many quests (" .. tostring(r and r.line) .. ")")
  eq(WM.showNotInGame(), false, "the owner of the setting says off")
  local v0 = NS.envVersion()
  local did, whyNot = NS.Settings.change("list.notInGame", true)
  ok(did == true, "switching it on works: " .. tostring(whyNot))
  ok(WM.showNotInGame() == true and NS.settings().showNotInGame == true, "... and is in the saved settings")
  ok(NS.envVersion() > v0 and NS.env().showNotInGame == true, "... and every list is worked out again (a new env that says on)")
  eq(rowOf(NS, "list.notInGame").value, true, "the panel shows it on")

  local on = NS.env()
  local swept = sweep(on)
  ok(swept.rowsHit ~= nil and swept.rows > off.rows, "switch on: marked quests are rows of the zone lists again (" .. off.rows .. " -> " .. swept.rows .. " rows)")
  ok(swept.marksHit ~= nil and swept.marks > off.marks, "switch on: and on the maps' marks again (" .. off.marks .. " -> " .. swept.marks .. " marks)")
  ok(swept.leftOut == 0 and swept.counted == off.counted + off.leftOut,
    "switch on: the counts hold every quest again (" .. off.counted .. " + " .. off.leftOut .. " = " .. swept.counted .. ")")
  ok(swept.zonesWithRows > off.zonesWithRows, "switch on: zones that had nothing left have quests again (" .. off.zonesWithRows .. " -> " .. swept.zonesWithRows .. ")")
  ok(listed(NS, AQ, on)[SPAULDERS] == true, "switch on: \"Conqueror's Spaulders\" is in Ahn'Qiraj's list again")
  ok(listed(NS, LIKELY_ZONE, on)[LIKELY] == true, "switch on: the likely one is listed again too")
  local lvOn, lvOnN = levelIds(on)
  ok(anyOf(MARKS, lvOn) ~= nil and lvOnN > lvOffN, "switch on: the level view has marked quests again (" .. lvOffN .. " -> " .. lvOnN .. ")")
  local rows, job = NS.Query.run({ filters = {} }, on)
  local hit
  for _, q in ipairs(rows) do if MARKS[q.id] then hit = q.id end end
  ok(hit ~= nil and (job.stats.notInGame or 0) == 0, "switch on: the All quests table lists them again (" .. #rows .. " rows)")
  ok(M.notInGameHidden(SPAULDERS, on) == false and M.notInGameNote(SPAULDERS, on) == LABEL,
    "switch on: nothing is hidden; the label stays in search and on the page")
  ok(pageLine(NS, SPAULDERS, on) ~= nil and SV.questRow(SPAULDERS, on).notInGame == LABEL, "... (page and search checked)")

  -- remembered over a reload
  client.reload()
  _G.UISpecialFrames = {}
  client.load(dir, files)
  client.login()
  NS = KoboldsCandleNS
  ok(NS.WorldMap.showNotInGame() == true and NS.env().showNotInGame == true, "after /reload the switch is still on")
  ok(NS.Settings.change("list.notInGame", false) == true and NS.WorldMap.showNotInGame() == false
    and NS.settings().showNotInGame == false and NS.env().showNotInGame == false, "switched off again: saved, and the env says off")
  ok(listed(NS, AQ, NS.env())[SPAULDERS] == nil, "... and \"Conqueror's Spaulders\" is hidden again")
  ok(NS.WorldMap.setShowNotInGame("yes") == false, "anything but true is off")
end

-- ====================================================================================================================
-- 6. the game beats the mark: a quest in the log or handed in is shown as usual
-- ====================================================================================================================
do
  -- a marked quest of Silithus for the log and one for the completed list (Horde can hold them), found in the data
  local held, handed
  local z = DB.zone(SILITHUS, "H")
  for _, id in ipairs(z.quests) do
    local q = DB.quest(id, "H")
    if MARKS[id] and q and (q.side == nil or q.side == "H") then
      if not held then held = id elseif not handed then handed = id end
    end
  end
  ok(held ~= nil and handed ~= nil, "Silithus has two marked quests to try (" .. tostring(held) .. ", " .. tostring(handed) .. ")")
  local NS2 = boot({ log = { held }, done = { handed } })
  local e = NS2.env()
  local M2 = NS2.Model
  ok(e.log[held] ~= nil and e.done[handed] == true and e.showNotInGame == false, "one is in the log, one is handed in, the switch is off")
  ok(M2.notInGame(held) ~= nil and M2.notInGameHidden(held, e) == false and M2.notInGameNote(held, e) == nil,
    "the one in the log: marked by the data, not hidden, no label")
  ok(M2.notInGame(handed) ~= nil and M2.notInGameHidden(handed, e) == false and M2.notInGameNote(handed, e) == nil,
    "the one handed in: marked by the data, not hidden, no label")
  local ids = listed(NS2, SILITHUS, e)
  ok(ids[held] == true and ids[handed] == true, "both are rows of Silithus' list")
  local third
  for id in pairs(MARKS) do if ids[id] and id ~= held and id ~= handed then third = id end end
  eq(third, nil, "... and no other marked quest is")
  local secs = NS2.View.rows(SILITHUS, e, { all = true })
  local heldSec
  for _, s in ipairs(secs) do for _, r in ipairs(s.rows) do if r.id == held then heldSec = s.key end end end
  eq(heldSec, "log", "the one in the log is under \"In your log\"")
  local c = M2.zoneCount(SILITHUS, e)
  local cOff = M.zoneCount(SILITHUS, env)
  ok(c.done == cOff.done + 1 and c.total == cOff.total + 2 and c.notInGame == cOff.notInGame - 2,
    "Silithus' count holds the two (" .. cOff.text .. " -> " .. c.text .. ")")
  local row = NS2.SearchView.questRow(held, e)
  ok(row.notInGame == nil and not tostring(row.right):find(LABEL, 1, true), "search lists the one in the log without the label")
  eq(pageLine(NS2, held, e), nil, "its page has no \"not in the game yet\" line")
  eq(pageLine(NS2, handed, e), nil, "nor has the page of the one handed in")
  local rows = NS2.Query.run({ filters = { zone = SILITHUS } }, e)
  local got = {}
  for _, r in ipairs(rows) do got[r.id] = true end
  ok(got[held] and got[handed], "the All quests table lists both")
  NS = NS2
  DB, M, V, WM, SV = NS.DB, NS.Model, NS.View, NS.WorldMap, NS.SearchView
end

-- ====================================================================================================================
-- 7. an older data addon without the mark: Candle behaves as it did
-- ====================================================================================================================
do
  local KQ = KoboldDB.part("Quests")
  local realFn, realMeta = KQ.notInGame, KQ.notInGameMeta
  for _, case in ipairs({ { "has no such reader", nil }, { "answers nothing for every quest", function() return nil end },
    { "raises", function() error("boom") end }, { "answers nonsense", function() return "maybe", 5 end } }) do
    KQ.notInGame, KQ.notInGameMeta = case[2], nil
    NS.Game.changed()
    local e = NS.env()
    local hit = nil
    for id in pairs(MARKS) do if M.notInGame(id) or M.notInGameHidden(id, e) or M.notInGameNote(id, e) then hit = id end end
    eq(hit, nil, "a data addon that " .. case[1] .. ": no quest is marked, hidden or labelled")
    ok(listed(NS, AQ, e)[SPAULDERS] == true, "... \"Conqueror's Spaulders\" is in Ahn'Qiraj's list, as before the mark")
    local c = M.zoneCount(NAXX, e)
    ok(c.notInGame == nil and c.total + c.never + c.repeatable + c.seasonal > 0, "... Naxxramas counts its quests (" .. c.text .. ")")
    ok(SV.questRow(SPAULDERS, e).notInGame == nil and pageLine(NS, SPAULDERS, e) == nil, "... no label in search, no line on the page")
    local r = rowOf(NS, "list.notInGame")
    ok(r and r.shown == true and not tostring(r.line):find("%d"), "... the switch stays, its line names no number")
  end
  KQ.notInGame, KQ.notInGameMeta = realFn, realMeta
  NS.Game.changed()
  ok(listed(NS, AQ, NS.env())[SPAULDERS] == nil, "the real reader again: hidden again")
end

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("notingame_mock")
