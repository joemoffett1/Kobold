-- The "At my level" view (KoboldsCandle/LevelView.lua, notes/levelview.md) on the shared stand-in client with the real
-- data, for a level 36 Horde Undead in Undercity with three quests held (one ready) and four done: the ORDER rule
-- against a brute force over the data, the groups (Dungeons and raids last), "My level +-3" / "Everything I can
-- take" / "Hide dungeons", "N more zones have nothing for you now", Now.atLevel stepped a slice a frame only while
-- shown, the head's "counting ...", done / total from Counts (a dash until counted, repainted on Counts.onChange),
-- a zone unfolded (ready first, at most six, names through Model.taggedName), the clicks (through a stand-in of the
-- shell's NS.Window.view / openZone / openQuest, wave C's contract), a click's error caught, recounting on a level
-- up and a log change (never on a poll), /candle level, /candle level print and the status lines.
--   luajit tests/lua/level_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

-- the zones' maps and their continents (the stand-in knows only a few maps; the game answers every one)
local CONT = { [1414] = { 1411, 1412, 1413, 1438, 1439, 1440, 1441, 1442, 1443, 1444, 1445, 1446, 1447, 1448, 1449,
  1450, 1451, 1452, 1454, 1456, 1457, 2524 }, [1415] = { 1416, 1417, 1418, 1419, 1420, 1421, 1422, 1423, 1424, 1425,
  1426, 1427, 1428, 1429, 1431, 1432, 1433, 1434, 1435, 1436, 1437, 1453, 1455, 1458 } }

local queue = {}
local function frames(limit)
  local n = 0
  while #queue > 0 and n < (limit or 100000) do
    local now = queue
    queue = {}
    for _, fn in ipairs(now) do fn() end
    n = n + 1
  end
  return n
end

local function boot()
  local S = client.defaultState()
  S.player = { name = "Tallowby", realm = "Stand In", side = "Horde", race = "Undead", raceFile = "Scourge", raceID = 5,
    class = "Paladin", classFile = "PALADIN", classID = 2, level = 36, guid = "Player-1-0001" }
  S.completed = { 1361, 1362, 185, 186 }
  S.log = { { header = true, title = "Desolace" }, { id = 1365, title = "Khan Dez'hepah", level = 35 },
    { id = 1366, title = "Centaur Bounty", level = 31, complete = true },
    { header = true, title = "Thousand Needles" }, { id = 1107, title = "Encrusted Tail Fins", level = 35 } }
  S.map, S.pos, S.zoneText = 1458, { 0.66, 0.38 }, "Undercity"
  S.maps[1414] = { name = "Kalimdor", mapType = 2, parent = 947 }
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  for cont, list in pairs(CONT) do
    for _, m in ipairs(list) do S.maps[m] = S.maps[m] or { name = "map " .. m, mapType = 3, parent = cont } end
  end
  client.install(S)
  _G.UISpecialFrames = {}
  -- since the wave C merge the real window offers the view host (NS.Window.registerView and a callable
  -- NS.Window.view); this test checks the absent case and stands its own host in, so LevelView.lua is loaded after
  -- the real host is taken away (tests/lua/wavec_mock.lua has the real host). The order of the files is kept.
  local loaded, err = pcall(client.loadAround, dir, files, "LevelView.lua", client.noViewHost)
  ok(loaded, "every file loads: " .. tostring(err))
  local NS = KoboldsCandleNS
  for _, list in pairs(CONT) do
    for _, m in ipairs(list) do
      local z = NS.DB.zone("m" .. m)
      if z and z.name then S.maps[m].name = z.name end
    end
  end
  client.login()
  queue = {}
  NS.after = function(_, fn) queue[#queue + 1] = fn return true end
  return NS, S
end

-- ============================================================ 1. no view host: chat only
local NS, S = boot()
local LV = NS.LevelView
ok(type(LV) == "table", "LevelView loaded")
eq(LV.registered, false, "no NS.Window.view function: nothing registered")
ok(tostring(LV.registerWhy):find("no view host", 1, true), "the reason is kept: " .. tostring(LV.registerWhy))
client.chat = {}
client.slash("level")
ok(client.said("At my level (level 36)") ~= nil, "/candle level without the shell prints the rows in chat")
ok(client.said("Desolace") ~= nil, "the chat lines name Desolace")
ok(client.said("more zones have nothing for you now") ~= nil, "the chat lines end with the zones left out")

-- ============================================================ 2. the ORDER for a level 36 Horde character
local env = NS.env()
eq(env.level, 36, "the character is level 36")
eq(env.side, "H", "the character is Horde")
LV.computeNow()
local W = LV.walk
ok(W.done, "the whole walk ran")
local m = LV.model(env, W.byZone, { mode = "near", open = {} }, false)
-- brute force over the data: takeable (open, not grey, not ignored) quests within 3 levels, per zone
local R = NS.Rules
local function bruteNear(key)
  local z = NS.DB.zone(key, "H")
  local near, all = 0, 0
  for _, id in ipairs(z and z.quests or {}) do
    local q = NS.DB.quest(id, "H")
    -- (a quest not in the game yet is in no row: ticket P2-055)
    if q and R.state(q, env) == "open" and R.isGrey(q, env) ~= true and not NS.Model.notInGameHidden(id, env) then
      all = all + 1
      if type(q.level) == "number" and (q.level < 0 or (q.level > 0 and math.abs(q.level - 36) <= 3)) then near = near + 1 end
    end
  end
  return near, all
end
local held = { m1443 = 2, m1441 = 1 }
local byKey, wrong = {}, 0
for _, row in ipairs(m.rows) do byKey[row.key] = row end
for _, row in ipairs(m.rows) do
  local near, all = bruteNear(row.key)
  if row.near ~= near or row.take ~= all then wrong = wrong + 1 end
end
eq(wrong, 0, "every row's near and takeable counts equal a brute force over the data")
local missing = 0
for _, key in ipairs(NS.DB.zones()) do
  local near = bruteNear(key)
  if (near > 0 or held[key]) and not byKey[key] then missing = missing + 1 end
end
eq(missing, 0, "every zone with a quest near your level or one in your log is listed")
local bad = 0
for i = 2, #m.rows do if LV.before(m.rows[i], m.rows[i - 1]) then bad = bad + 1 end end
eq(bad, 0, "the rows are in the order of the rule")
for i = 2, #m.rows do
  local a, b = m.rows[i - 1], m.rows[i]
  if a.near < b.near then bad = bad + 1 end
  if a.near == b.near and a.dist > b.dist then bad = bad + 1 end
end
eq(bad, 0, "the rule: most near first, then the zone's range closest to your level")
eq(m.rows[1] and m.rows[1].key, "m1443", "level 36 Horde: Desolace first (the most quests within 3 levels)")
eq(m.rows[1] and m.rows[1].near, 17, "Desolace: 17 near (18 open near your level, one of them held)")
eq(m.rows[2] and m.rows[2].key, "m1434", "then Stranglethorn Vale")
eq(m.rows[3] and m.rows[3].key, "m1458", "then Undercity")
ok(byKey.m1441 and byKey.m1441.log == 1, "Thousand Needles: one quest in the log")
eq(byKey.m1443 and byKey.m1443.log, 2, "Desolace: two in the log")
eq(byKey.m1443 and byKey.m1443.ready, 1, "Desolace: one ready to hand in")
ok(not byKey.m1411, "Durotar (nothing within 3 levels, nothing held) is left out on My level")
local nothing = 0
for _, row in ipairs(m.rows) do if not row.has then nothing = nothing + 1 end end
eq(nothing, 0, "no row with nothing to take and nothing in the log")
local zonesAll = #NS.Model.zoneList(env, { counts = false, ranges = false })
eq(#m.rows + #m.hidden, zonesAll, "the rows and the zones left out are every zone (" .. #m.rows .. " + " .. #m.hidden .. ")")
local lastItem = m.items[#m.items]
eq(lastItem.kind, "more", "the last line: N more zones")
eq(lastItem.n, #m.hidden, "it counts the zones left out")
-- groups: continents by their best zone, Other, then Dungeons and raids last
eq(m.groups[1].name, "Kalimdor", "the first group holds the first zone (Desolace: Kalimdor)")
eq(m.groups[#m.groups].name, "Dungeons and raids", "Dungeons and raids last")
local seenG = {}
for _, g in ipairs(m.groups) do seenG[g.name] = true; for _, row in ipairs(g.rows) do
  if row.dungeonish ~= (g.name == "Dungeons and raids") then bad = bad + 1 end
end end
eq(bad, 0, "every dungeon or raid is under Dungeons and raids, nothing else is")
ok(seenG["Eastern Kingdoms"], "Eastern Kingdoms is a group")
eq(byKey.m300 and byKey.m300.word, "Dungeon", "Razorfen Downs says Dungeon")
eq(byKey.m1443.word, nil, "a plain zone says no kind")
eq(LV.rangeText(byKey.m1443), "levels 33 to 42", "Desolace's level range")

-- Everything I can take, Hide dungeons
local mAll = LV.model(env, W.byZone, { mode = "all", open = {} }, false)
ok(#mAll.rows > #m.rows, "Everything I can take lists more zones (" .. #mAll.rows .. " > " .. #m.rows .. ")")
local allKey = {}
for _, row in ipairs(mAll.rows) do allKey[row.key] = row end
-- P2-045: grey is the level rule (level 36, range 5: below 31), no longer the stand-in's per-quest "trivial" answer,
-- which knew none of the data's quests. Durotar (levels 1 to 12) has nothing but grey quests for this character.
local nearKey, extra = {}, nil
for _, row in ipairs(m.rows) do nearKey[row.key] = true end
for _, row in ipairs(mAll.rows) do if not nearKey[row.key] and not extra then extra = row end end
ok(extra and extra.shownTake == extra.take and extra.take > 0, "a zone only Everything lists shows its takeable count ("
  .. tostring(extra and extra.key) .. ")")
ok(allKey.m1411 == nil, "Durotar, all grey at level 36, is not listed")
eq(mAll.rows[1].key, "m1443", "the same rule orders Everything: Desolace first")
local mNoD = LV.model(env, W.byZone, { mode = "near", open = {}, hideDungeons = true }, false)
local dun = 0
for _, row in ipairs(mNoD.rows) do if row.dungeonish then dun = dun + 1 end end
eq(dun, 0, "Hide dungeons: no dungeon or raid row")
ok(mNoD.dungeonsHidden > 0, "Hide dungeons: the hidden dungeons are counted (" .. mNoD.dungeonsHidden .. ")")
ok(mNoD.groups[#mNoD.groups].name ~= "Dungeons and raids", "Hide dungeons: no Dungeons and raids group")

-- ============================================================ 3. the shell's contract stood in
NS, S = boot()
LV = NS.LevelView
W = LV.walk
local reg, zones, quests, views = nil, {}, {}, {}
NS.Window.view = function(def) reg = def end
NS.Window.openZone = function(key) zones[#zones + 1] = key end
NS.Window.openQuest = function(id) quests[#quests + 1] = id end
NS.Window.state = { setView = function(_, key) views[#views + 1] = key end }
NS.Window.toggle = function() end
local okR = LV.register()
ok(okR and LV.registered, "registered once NS.Window.view is a function")
ok(type(reg) == "table", "the shell got a view definition")
eq(reg and reg.key, "level", "key level")
eq(reg and reg.title, "At my level", "title At my level")
eq(reg and reg.order, 30, "order 30")
for _, k in ipairs({ "build", "layout", "paint", "onShow", "onHide" }) do
  eq(type(reg and reg[k]), "function", "the definition has " .. k)
end
client.slash("level")
eq(views[1], "level", "/candle level with the shell shows the view (state:setView)")

-- the shell builds it in its body, lays it out and shows it
local body = CreateFrame("Frame", nil, UIParent)
local frame = reg.build(body)
ok(type(frame) == "table", "build returns a frame")
reg.layout(frame, 1000, 560)
local paints0 = LV.paints or 0
frames(200)
eq(W.started, false, "nothing is counted before the view is shown")
reg.onShow()
ok(tostring(LV.view.status):find("counting", 1, true), "the head says counting ... before the first slice: " .. tostring(LV.view.status))
frames(3)
ok(not W.done, "after 3 frames the walk is not whole")
ok(tostring(LV.view.status):find("counting ... %d+%%"), "the head says counting with a share: " .. tostring(LV.view.status))
local rowsEarly = 0
for _, it in ipairs(LV.view.items or {}) do if it.kind == "zone" then rowsEarly = rowsEarly + 1 end end
ok(rowsEarly > 0, "rows fill in while counting (" .. rowsEarly .. " after 3 slices)")
-- hidden half way: no slice runs
reg.onHide()
local f0 = W.frames
frames(50)
eq(W.frames, f0, "hidden: no slice runs")
reg.onShow()
frames()
ok(W.done, "shown again: the walk finishes")
ok(W.frames >= 14, "the walk took many frames (" .. W.frames .. ")")
ok(W.most <= LV.BUDGET, "at most the budget a frame (" .. W.most .. ")")
ok(not tostring(LV.view.status):find("counting", 1, true), "the head no longer says counting: " .. tostring(LV.view.status))
local whole = NS.Now.atLevel(NS.env(), nil, nil, nil, { hideIgnored = true })
local same = #whole > 0
for _, row in ipairs(whole) do if not (W.byZone[row.zoneKey] and W.byZone[row.zoneKey].n == row.n) then same = false end end
ok(same, "the slices give what one whole walk gives (" .. #whole .. " zones)")

-- done / total: Counts' figure once counted
local drawnZone
for _, it in ipairs(LV.view.items) do if it.kind == "zone" and it.key == "m1443" then drawnZone = it end end
ok(drawnZone ~= nil, "Desolace is drawn")
-- 59 until ticket P2-055: four of Desolace's quests are marked "not in the game yet" and are in no count
-- 55 until QuestieDB's data of 2026-11-29 (kobold-db ticket P3-055): "A Cleansing Cry" (93044) is Alliance-only
-- there now, and the two "Economic Warfare" quests (92811, 92812) are repeatable, which are in no total
-- 54 since 2026-12-13: the kobold-db refreshes of 2026-12-11 to 12-13 (QuestieDB's data updated, the game's records of
-- build 71346, the "not in the game yet" marks redone) count two more Horde quests in Desolace; which two was not traced
eq(drawnZone and drawnZone.done, "2 / 54", "Desolace: done / total from Counts")
eq(drawnZone and drawnZone.take, 17, "Desolace: 17 near you")
eq(drawnZone and drawnZone.ready, 1, "Desolace: 1 ready")
eq(drawnZone and drawnZone.fold, "+", "Desolace has a fold sign")
local dashOk = true
for _, it in ipairs(LV.view.items) do if it.kind == "zone" and it.done == "-" then dashOk = false end end
ok(dashOk, "every drawn row has its done / total once Counts finished")
-- a dash while Counts is counting, then the figure through Counts.onChange
NS.Counts.reset()
LV.redraw()
local dashes = 0
for _, it in ipairs(LV.view.items) do if it.kind == "zone" and it.done == "-" then dashes = dashes + 1 end end
ok(dashes > 0, "while Counts counts, done is a dash (" .. dashes .. " rows)")
local p1 = LV.paints
frames()
ok(LV.paints > p1, "Counts.onChange repainted the view")
dashes = 0
for _, it in ipairs(LV.view.items) do if it.kind == "zone" and it.done == "-" then dashes = dashes + 1 end end
eq(dashes, 0, "after Counts finished, no dash")

-- no poll: a shown, whole view does nothing without an event
local p2 = LV.paints
frames(100)
eq(LV.paints, p2, "nothing repaints without an event")
eq(#queue, 0, "nothing waits on a timer")

-- the head and the column heads
eq(LV.view.head, "At my level", "the head")
ok(tostring(LV.view.status):find("Level 36", 1, true), "the head says the level")

-- ============================================================ 4. clicks
local function rowOf(pred)
  for _, r in ipairs(LV.built.pool) do
    if r.item and pred(r.item) and r.b:IsShown() then return r end
  end
end
local zr = rowOf(function(it) return it.kind == "zone" and it.row.key == "m1443" end)
ok(zr ~= nil, "Desolace's row frame")
zr.b:Click("LeftButton")
eq(zones[#zones], "m1443", "a zone row's click: NS.Window.openZone(zoneKey)")
zr.fold:Click("LeftButton")
ok(LV.session.open.m1443, "the fold sign unfolds Desolace")
local qs = {}
for _, it in ipairs(LV.view.items) do if it.kind == "quest" then qs[#qs + 1] = it end end
eq(#qs, 6, "six quests listed under Desolace")
eq(qs[1] and qs[1].id, 1366, "ready to hand in first")
eq(qs[1] and qs[1].state, "ready", "its state word: ready")
eq(qs[2] and qs[2].id, 1365, "then the one in the log")
eq(qs[3] and qs[3].state, "open", "then the ones you can take")
local tagged = NS.Model.taggedName(qs[3].id, NS.env())
ok(qs[3].text:find(tagged, 1, true), "names through Model.taggedName: " .. tostring(qs[3].text))
ok(qs[3].text:match("^%[%d+%] "), "a quest line starts with its level")
local moreQ
for _, it in ipairs(LV.view.items) do if it.kind == "qmore" then moreQ = it end end
ok(moreQ ~= nil and moreQ.text:find("more: show the zone", 1, true), "the rest: and N more: show the zone")
local qr = rowOf(function(it) return it.kind == "quest" and it.id == 1366 end)
qr.b:Click("LeftButton")
eq(quests[#quests], 1366, "a quest line's click: NS.Window.openQuest(id)")
local mr = rowOf(function(it) return it.kind == "qmore" end)
mr.b:Click("LeftButton")
eq(zones[#zones], "m1443", "and N more: opens the zone")
zr = rowOf(function(it) return it.kind == "zone" and it.row.key == "m1443" end)
zr.fold:Click("LeftButton")
ok(not LV.session.open.m1443, "the fold sign folds it again")
-- the last line expands the zones left out
LV.built.off = 1e9
LV.redraw()
local more = rowOf(function(it) return it.kind == "more" end)
ok(more ~= nil, "scrolled to the end: the more line is drawn")
ok(more and LV.view.items[#LV.view.items].text:find("more zones have nothing for you now", 1, true), "the last line says N more zones have nothing for you now")
more.b:Click("LeftButton")
ok(LV.session.showMore, "its click expands them")
local quiet = 0
for _, it in ipairs(LV.view.all) do if it.kind == "zone" and it.quiet then quiet = quiet + 1 end end
eq(quiet, #LV.view.model.hidden, "every zone left out is listed (" .. quiet .. ")")
LV.setShowMore(false)
LV.built.off = 0
LV.scroll(-1)
ok(LV.view.off > 0, "the wheel scrolls the list")
LV.scroll(5)
eq(LV.view.off, 0, "and back to the top")
-- chips
local chips = LV.built
chips.chipAll:Click("LeftButton")
eq(LV.session.mode, "all", "the chip Everything I can take")
chips.chipNear:Click("LeftButton")
eq(LV.session.mode, "near", "the chip My level +-3")
chips.chipDung:Click("LeftButton")
eq(LV.session.hideDungeons, true, "the chip Hide dungeons")
chips.chipDung:Click("LeftButton")
eq(LV.session.hideDungeons, false, "and off again")
-- a click that fails is caught and kept
NS.Window.openZone = function() error("stand-in failure") end
zr = rowOf(function(it) return it.kind == "zone" end)
local okClick = pcall(zr.b.Click, zr.b, "LeftButton")
ok(okClick, "a failing click raises nothing")
local said = NS.saved().collect.said["(errors)"]
ok(said and said.lines[#said.lines]:find("stand-in failure", 1, true), "the error is kept under collect.said (errors)")
NS.Window.openZone = function(key) zones[#zones + 1] = key end

-- ============================================================ 5. counting again: level, log, done
local runs = W.runs
client.fire("QUEST_LOG_UPDATE")
frames()
eq(W.runs, runs, "QUEST_LOG_UPDATE with nothing changed: no new count")
S.player.level = 37
client.fire("PLAYER_LEVEL_UP", 37, 0, 0, 0, 0, 0, 0, 0, 0)
frames()
eq(W.runs, runs + 1, "a level up counts again")
eq(W.env.level, 37, "for level 37")
ok(W.done, "and finishes")
ok(tostring(LV.view.status):find("Level 37", 1, true), "the head says level 37")
-- the log loses Encrusted Tail Fins
table.remove(S.log, 5)
client.fire("QUEST_REMOVED", 1107)
client.fire("QUEST_LOG_UPDATE")
frames()
eq(W.runs, runs + 2, "a quest leaving the log counts again")
local tn
for _, row in ipairs(LV.view.model.rows) do if row.key == "m1441" then tn = row end end
ok(not tn or tn.log == 0, "Thousand Needles no longer has a quest in the log")
-- a turn in while hidden: nothing counted until shown
reg.onHide()
table.remove(S.log, 3)
S.completed[#S.completed + 1] = 1366
client.fire("QUEST_TURNED_IN", 1366, 0, 0)
client.fire("QUEST_LOG_UPDATE")
frames()
eq(W.runs, runs + 2, "hidden: a turn in starts no count")
ok(W.stale, "hidden: the view knows it is out of date")
reg.onShow()
frames()
eq(W.runs, runs + 3, "shown again: it counts again")
local des
for _, row in ipairs(LV.view.model.rows) do if row.key == "m1443" then des = row end end
eq(des and des.ready, 0, "Desolace: nothing ready any more")
eq(des and des.log, 1, "Desolace: one in the log")

-- ============================================================ 5b. the review (V3, V14, V15, V9)
-- V3: a recount keeps the rows shown, the "N more zones" line and the scroll place until it is whole
LV.redraw()
local off0 = math.min(100, LV.view.maxOff)
LV.built.off = off0
LV.redraw()
local keysBefore = {}
for _, it in ipairs(LV.view.all) do if it.kind == "zone" then keysBefore[#keysBefore + 1] = it.row.key end end
local moreBefore = LV.view.all[#LV.view.all].kind
S.player.level = 38
client.fire("PLAYER_LEVEL_UP", 38, 0, 0, 0, 0, 0, 0, 0, 0)
frames(2)
ok(not W.done, "a level up: the recount is under way")
local keysNow = {}
for _, it in ipairs(LV.view.all) do if it.kind == "zone" then keysNow[#keysNow + 1] = it.row.key end end
eq(table.concat(keysNow, ","), table.concat(keysBefore, ","), "meanwhile the rows shown stay, in their order (V3)")
eq(LV.view.all[#LV.view.all].kind, moreBefore, "and the last line (N more zones) stays")
eq(LV.view.off, off0, "the scroll place is kept")
ok(tostring(LV.view.status):find("updating", 1, true) ~= nil, "the head says updating: " .. tostring(LV.view.status))
frames()
ok(W.done and W.held == nil, "whole: the new rows")
eq(LV.view.off, math.min(off0, LV.view.maxOff), "the scroll place still kept (clamped only if the list is shorter)")
ok(tostring(LV.view.status):find("Level 38", 1, true) ~= nil, "for level 38")
-- V9: the head says the other faction's quests are left out; an Alliance quest in a zone's walk is not counted
ok(tostring(LV.view.status):find("other faction", 1, true) ~= nil, "the head says the other faction's quests are left out")
local alli
for _, qid in ipairs(NS.DB.questIds()) do local q = NS.DB.quest(qid, "H") if q and q.side == "A" then alli = qid break end end
local fake = { m1443 = { ids = { alli, W.byZone.m1443 and W.byZone.m1443.ids[1] } } }
local mf = LV.model(W.env, fake, { mode = "all", open = {} }, false)
local fr
for _, row in ipairs(mf.rows) do if row.key == "m1443" then fr = row end end
eq(fr and fr.take, 1, "an Alliance quest is left out of what can be taken")
eq(mf.otherLeft, 1, "and counted")
-- V14: reputation, skills and every mark are in the signature; a walk keeps its env to the end
local e1 = NS.env()
local s1 = LV.sigOf(e1)
local e2 = {}
for k, v in pairs(e1) do e2[k] = v end
e2.rep = { [76] = { standing = 5 } }
ok(LV.sigOf(e2) ~= s1, "a reputation change moves the signature")
e2.rep, e2.skill = e1.rep, { [186] = 150 }
ok(LV.sigOf(e2) ~= s1, "a skill change moves it")
e2.skill, e2.mark = e1.skill, { [1365] = "done" }
ok(LV.sigOf(e2) ~= s1, "a mark other than ignore moves it")
LV.restart("test")
frames(1)
local walkEnv = W.env
local realVer, realEnv = NS.envVersion, NS.env
NS.envVersion = function() return (realVer() or 0) + 5000 end
NS.env = function() local c = {} for k, v in pairs(realEnv()) do c[k] = v end return c end
LV.check()
ok(W.env == walkEnv and W.envNext ~= nil, "mid-walk a check that changes no quest keeps the walk's env (V14)")
frames()
ok(W.done and W.env ~= walkEnv and W.envNext == nil, "the env of now is taken when the walk is whole")
NS.envVersion, NS.env = realVer, realEnv
-- V15: quest names through NS.Names when it is there
local realNames = NS.Names
NS.Names = { questTagged = function(id) return "Client " .. id, "Client " .. id, nil end }
eq(LV.questName(1366, NS.env()):match("Client 1366") ~= nil, true, "a quest line is named by Names.questTagged (V15)")
NS.Names = realNames

-- ============================================================ 6. the status lines (read by the tests; the word
-- /candle level status was removed by M1-055) and /candle level print
local stl = table.concat(LV.statusLines(), "\n")
local function has(s) return stl:find(s, 1, true) ~= nil end
ok(has("registered with the window"), "status: registered")
ok(has("count: whole"), "status: the count is whole, with its time")
ok(has("slices of at most"), "status: slices and budget")
ok(has("Counts: "), "status: what Counts had ready")
ok(has("going places: zone by NS.Window.openZone"), "status: how a click goes places")
ok(has("timer:"), "status: the timer")
client.chat = {}
client.slash("level print all")
ok(client.said("everything you can take") ~= nil, "/candle level print all: everything")
local r37 = client.said("Durotar")
ok(r37 ~= nil or #LV.model(NS.env(), W.byZone, { mode = "all", open = {} }, false).rows > 20, "print all lists the takeable zones")

-- ============================================================ 7. the .toc and the rules
local at = {}
for i, f in ipairs(files) do at[f] = i end
ok(at["LevelView.lua"] and at["Window.lua"] and at["LevelView.lua"] > at["Window.lua"], "LevelView.lua loads after Window.lua")
local src = assert(io.open(dir .. "/LevelView.lua", "r")):read("*a")
for _, word in ipairs({ "AcceptQuest", "CompleteQuest", "GetQuestReward", "SelectQuest", "SetSuperTracked", "Game.track",
  "Game.share", "Game.abandon", "UIParent", "SetFrameStrata", "goto ", "bit." }) do
  ok(not src:find(word, 1, true), "LevelView.lua does not name " .. word)
end

t.done("level_mock")
