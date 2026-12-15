-- The boss list beside a dungeon's map (ticket P2-050): Dungeon.bossesFor / bossList / bossFit and the box the
-- window draws (Win.paintBosses, Win.view.bosses, Win.bossRow). The whole addon in .toc order on the shared
-- stand-in client. The names are the real KoboldDB_Maps of the workshop beside this repo; where a check must not
-- depend on what that data holds today (which bosses have a place), the reader is stood in.
--   luajit tests/lua/bosslist_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, D, DB = NS.Window, NS.Dungeon, NS.DB
local B = D.BOSS

if not ok(type(DB.dungeonBosses) == "function" and DB.dungeonBosses(389) ~= nil,
  "the data folder KoboldDB_Maps beside this repo has boss lists (kobold-db/KoboldDB_Maps)") then
  t.done("bosslist_mock")
  return
end

-- ---- the content (logic) -------------------------------------------------------------------------------------------
do
  local rfc = D.bossList("m213")
  ok(rfc and rfc.map == 389 and rfc.title == "Bosses" and #rfc.rows == 4, "Ragefire Chasm by its zone key: 4 bosses")
  local names = {}
  for i, r in ipairs(rfc.rows) do names[i] = r.name end
  eq(table.concat(names, ", "), "Oggleflint, Taragaman the Hungerer, Jergosh the Invoker, Bazzalan",
    "... the game's names in the game's order")
  ok(rfc.rows[1].id == 2732 and rfc.rows[1].order == 1 and rfc.rows[4].order == 4 and rfc.rows[1].boss ~= nil,
    "a row carries the game's encounter number, its order and the data's record")
  ok(D.bossList(389) and D.bossList(389).rows[2].name == rfc.rows[2].name, "the same list by the instance's own number")
  local bh = D.bossList("d16554")
  ok(bh and #bh.rows == 7 and bh.rows[1].name == "Withermaw" and bh.rows[7].name == "Unbound Spirit",
    "Blackmaw Hold: 7 bosses, Withermaw first, Unbound Spirit last")
  ok(D.bossList("t2974") and D.bossList("t2974").map == 2974, "a piece map's art key (t2974) finds the same dungeon")
  local hall = D.bossList("d16919")
  ok(hall and #hall.rows == 4, "The Hall of Thanes: 4 bosses")
  -- the closing line follows the data: there exactly while no boss of the dungeon has a place
  for _, k in ipairs({ "m213", "d16554", "d16919" }) do
    local l = D.bossList(k)
    local placed = 0
    -- a place on a map of pieces (a new dungeon) or on a painted floor (an original one, P2-052)
    for _, b in ipairs(DB.dungeonBosses(k).bosses) do
      if type(b.place) == "table" or type(b.floorPlace) == "table" then placed = placed + 1 end
    end
    ok(l.placed == placed and (l.foot == D.BOSS_NO_PLACES) == (placed == 0) and (l.foot == nil) == (placed > 0),
      k .. ": the closing line is there exactly while no boss has a place (" .. placed .. " placed)")
  end
  eq(D.BOSS_NO_PLACES, "Nobody has recorded where these bosses stand yet.", "the closing line's words")
  ok(D.bossList("m1411") == nil and D.bossList("nonsense") == nil and D.bossList(nil) == nil and D.bossList({}) == nil
    and D.bossList(999999) == nil, "nil for a plain zone, nonsense, nothing")
  -- every dungeon and raid zone of the data: a list with names, or none
  local with, without = 0, 0
  for _, z in ipairs(NS.Model.zoneList({ side = "H", mapInfo = function() return nil end }, { counts = false, ranges = false })) do
    local rec = DB.zone(z.key)
    if rec and (rec.kind == "dungeon" or rec.kind == "raid") then
      local l = D.bossList(z.key)
      if l then with = with + 1 else without = without + 1 end
      ok(l == nil or (#l.rows > 0 and l.rows[1].name ~= ""), z.key .. " has a list with names, or none")
    end
  end
  -- 2026-12-13: the kobold-db refresh of 2026-12-12 left out the unconfirmed instances and the six closed raids' boss
  -- lists (their zone records stay): 28 dungeons and the 3 open raids have a list, the 6 closed raids none.
  ok(with == 31 and without == 6, "the 31 dungeons and open raids have a list, the 6 closed raids none (" .. with .. " with, " .. without .. " without)")
end

-- ---- how many names fit ---------------------------------------------------------------------------------------------
do
  local fixed = 2 * B.pad + B.head
  local s, m, h = D.bossFit(4, 300, true)
  ok(s == 4 and m == 0 and h == fixed + B.close + 4 * B.row, "4 names in 300 px with the closing line: all, " .. tostring(h) .. " px")
  s, m, h = D.bossFit(21, fixed + 10 * B.row, false)
  ok(s == 9 and m == 12 and h == fixed + 10 * B.row, "21 names in ten lines: 9 names and \"and 12 more\"")
  s, m, h = D.bossFit(10, fixed + 10 * B.row, false)
  ok(s == 10 and m == 0, "10 names in ten lines: all of them, no \"more\" line")
  ok(D.bossFit(5, fixed + B.row, false) == 0 and D.bossFit(5, 0, true) == 0 and D.bossFit(0, 500, true) == 0
    and D.bossFit(5, -40, false) == 0, "no room, or no name: nothing is shown")
  for room = 0, 700, 7 do
    for _, n in ipairs({ 1, 4, 7, 21 }) do
      for _, foot in ipairs({ true, false }) do
        local s2, m2, h2 = D.bossFit(n, room, foot)
        if not (h2 <= room and s2 + m2 == (s2 > 0 and n or 0)) then
          ok(false, "bossFit(" .. n .. ", " .. room .. ") is higher than its room or loses a name")
        end
      end
    end
  end
  ok(true, "bossFit never answers a box higher than its room and never loses a name")
  ok(D.bossMoreLine(12):find("and 12 more", 1, true) == 1, "the \"more\" line counts the names left out")
end

-- ---- the window -----------------------------------------------------------------------------------------------------
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
D.artForget()
W.toggle(true)
client.run(0.1)
ok(W.frame() ~= nil and W.frame():IsShown() == true, "the window opens")
local map = W.built().map

local function pick(key)
  W.setZone(key)
  client.run(0.1)
  return W.view.bosses
end
-- the box clears the chips' row above it and the caption's room below it
local function clear(v, what)
  ok(v.top >= 38 and v.bottom <= v.limit and v.limit <= (v.empty and v.mapH / 2 - 28 or v.mapH - 92) and v.w == B.w,
    what .. ": the list starts under the chips (" .. v.top .. ") and ends at " .. v.bottom .. ", above " .. v.limit
    .. " of the map's " .. v.mapH)
end

ok(pick("m1411") == nil and (W.built().bossBox == nil or W.built().bossBox.frame.shown == false),
  "Durotar picked: no boss list")

-- a painted map
local v = pick("m213")
ok(map:Art() and map:Art().art == "ragefire" and map:Art().pieces == nil, "Ragefire Chasm picked: the game's own painted map")
ok(v and v.map == 389 and v.shown == 4 and v.more == 0
  and table.concat(v.names, ", ") == "Oggleflint, Taragaman the Hungerer, Jergosh the Invoker, Bazzalan",
  "... with its four bosses beside it, in the game's order")
local box = W.built().bossBox
ok(box and box.frame.shown == true and box.head.text == "Bosses" and box.rows[1].fs.text == "Oggleflint"
  and box.rows[4].fs.text == "Bazzalan" and box.rows[4].fs.shown == true, "the box is shown: a head and one line per boss")
-- since P2-052 the original dungeons' bosses have places (the data's floorPlace): the closing line follows the data
ok((v.foot == D.BOSS_NO_PLACES) == (D.bossList("m213").placed == 0) and box.foot.shown == (v.foot ~= nil),
  "Ragefire Chasm's closing line follows the data (" .. D.bossList("m213").placed .. " of its bosses have a place)")
clear(v, "Ragefire Chasm")
ok(W.bossRow(2733) and W.bossRow(2733).name == "Taragaman the Hungerer" and W.bossRow(2733).fs == box.rows[2].fs
  and W.bossRow(1) == nil, "a boss's line is found by the game's encounter number")
ok(W.built().floorB.shown ~= true or v.top >= 38, "the floor chip keeps its row")

-- a pieces map
v = pick("d16919")
ok(map:Art() and map:Art().art == "t3065" and #map:Art().pieces == 45, "The Hall of Thanes picked: its map of 45 pieces")
ok(v and v.map == 3065 and v.shown == 4 and v.names[1] == "Faldrim Anvilmar" and v.names[4] == "Durgen Dirgehammer",
  "... with its four bosses beside it")
clear(v, "The Hall of Thanes")
ok((v.foot == nil) == (D.bossList("d16919").placed > 0) and box.foot.shown == (v.foot ~= nil),
  "its closing line follows the data (" .. D.bossList("d16919").placed .. " of its bosses have a place)")

-- a dungeon with a longer list (it had no boss place until the data of kobold-db P3-052; the closing line of a
-- dungeon with no place is checked with the stand-in reader below and in bossmarks_mock.lua)
v = pick("d16554")
ok(v and v.map == 2974 and v.shown == 7 and v.names[1] == "Withermaw" and v.names[7] == "Unbound Spirit",
  "Blackmaw Hold picked: its seven bosses in order")
clear(v, "Blackmaw Hold")
ok(box.rows[7].fs.shown == true and box.rows[7].fs.text == "Unbound Spirit", "a longer list shows more lines")

-- back to a short one: the lines of the longer list are gone
v = pick("m213")
ok(v.shown == 4 and box.rows[5].fs.shown == false and box.rows[7].fs.shown == false and W.bossRow(3315) == nil,
  "back on Ragefire Chasm: Blackmaw Hold's lines are hidden and no longer found")

-- the closing line, whatever the data holds today: a stand-in reader
local real = DB.dungeonBosses
local function standIn(n, placedAt)
  DB.dungeonBosses = function(id)
    if id ~= "m213" and id ~= 389 then return real(id) end
    local bosses = {}
    for i = 1, n do
      bosses[i] = { id = 9000 + i, ids = { 9000 + i }, name = "Boss number " .. i, order = i,
        place = placedAt == i and { north = 1, west = 2, source = "eg-link", unconfirmed = true, fights = 1, players = 1, points = 1 } or nil }
    end
    return { map = 389, zone = "m213", bosses = bosses }
  end
  W.redrawMap()
  client.run(0.1)
  return W.view.bosses
end
v = standIn(5, nil)
ok(v and v.shown == 5 and v.foot == D.BOSS_NO_PLACES and box.foot.shown == true, "five bosses, none with a place: the closing line")
v = standIn(5, 3)
ok(v and v.shown == 5 and v.foot == nil and box.foot.shown == false, "one of them has a place: no closing line")

-- the smallest window and full screen: the box never reaches the chips or the caption, and says what it left out
local function sizes(what)
  for _, n in ipairs({ 4, 7, 21, 60 }) do
    local x = standIn(n, nil)
    if x then
      clear(x, what .. ", " .. n .. " bosses")
      ok(x.shown + x.more == n and (x.more == 0) == (box.more.shown == false),
        what .. ", " .. n .. " bosses: " .. x.shown .. " named, " .. x.more .. " counted in a last line")
    else
      ok(D.bossFit(n, 0, true) == 0 and (box.frame.shown == false), what .. ", " .. n .. " bosses: no room, nothing shown")
    end
  end
end
W.frame():SetSize(940, 560)
W.paint()
client.run(0.1)
ok(W.view.w == 940 and W.view.h == 560, "the smallest window")
sizes("smallest window")
v = standIn(4, nil)
ok(v and v.shown == 4 and v.more == 0, "the smallest window still names four bosses with the closing line")
v = standIn(7, nil)
ok(v and v.shown == 7 and v.more == 0, "... and seven")
UIParent.width, UIParent.height = 1920, 1080
W.setFull(true)
client.run(0.1)
ok(W.isFull() == true, "full screen")
sizes("full screen")
v = standIn(21, nil)
ok(v and v.shown == 21 and v.more == 0, "full screen names all 21 bosses of the longest list")
W.setFull(false)
client.run(0.1)

-- a reader that answers nothing, nonsense, or raises: nothing is shown, nothing fails
for _, case in ipairs({ { "nothing", function() return nil end }, { "an empty list", function() return { map = 389, zone = "m213", bosses = {} } end },
  { "nonsense", function() return "boss" end }, { "an error", function() error("boom") end } }) do
  DB.dungeonBosses = case[2]
  W.redrawMap()
  client.run(0.1)
  ok(W.view.bosses == nil and box.frame.shown == false and W.view.error == nil and W.view.bossError == nil
    and map:Art() and map:Art().art == "ragefire", "the reader answers " .. case[1] .. ": the map as before, no list")
end
DB.dungeonBosses = real

-- a dungeon with boss names and no map at all: the list sits above the "No map" words
-- 2026-12-13: the unconfirmed instance with three bosses or fewer that this used is no longer shipped; the one with
-- names and no map and the fewest bosses is now The Barrow Deeps (d16871, 5 bosses, opened 2026-12-12).
do
  local keyNoMap
  for _, id in ipairs(_G.KoboldDB.Maps.dungeonBossMaps()) do
    local rec = real(id)
    if rec and DB.zone(rec.zone) and D.artFor(rec.zone) == nil and #rec.bosses <= 5 then keyNoMap = keyNoMap or rec.zone end
  end
  if ok(keyNoMap == "d16871", "the data has a dungeon with boss names and no map (" .. tostring(keyNoMap) .. ")") then
    v = pick(keyNoMap)
    ok(map:Art() == nil and map.model.kind == "empty", keyNoMap .. " picked: no map can be drawn")
    ok(v and v.empty == true and v.shown == #real(keyNoMap).bosses and v.bottom <= v.mapH / 2 - 28,
      "... and its bosses are listed above the words in the middle (" .. tostring(v and v.bottom) .. " of " .. tostring(v and v.mapH) .. ")")
  end
end

-- another view of the window: no list; back on the zone view: there again
pick("m213")
ok(W.view.bosses ~= nil, "Ragefire Chasm again: the list")
W.toggle(false)
client.run(0.1)
ok(W.view.bosses == nil or W.built().bossBox.frame:IsVisible() ~= true, "the window closed: the list is not on screen")
W.toggle(true)
client.run(0.1)
ok(W.view.bosses == nil and W.built().bossBox.frame.shown == false, "opened again on the zone the character is in: no list")
v = pick("m213")
ok(v ~= nil and v.shown == 4, "Ragefire Chasm picked again: the list is there")

-- the box takes no mouse and nothing of the game's was touched
ok(box.frame.mouse ~= true, "the box takes no mouse: the map under it keeps its clicks")

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("bosslist_mock")
