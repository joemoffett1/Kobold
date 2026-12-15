-- The fallback view of an original dungeon (ticket P2-053): the same dungeon put together from the minimap's own
-- pieces, offered as one more choice after its painted floors. Dungeon.fallbackFor / fallbackBossMarks, the art
-- map of that view, the floor chip's words, the boss list ("on the minimap view") and its click. The whole addon in
-- .toc order on the shared stand-in client, with the real KoboldDB_Maps of the workshop beside this repo: today
-- it ships a fallback map for Blackrock Spire and Scholomance, and none for Wailing Caverns (that one is made up
-- here from Scholomance's record, to show what happens once the data has it). Nothing here was seen in game.
--   luajit tests/lua/fallback_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

if not ok(type(DB.dungeonFallback) == "function" and DB.dungeonFallback(289) ~= nil and DB.dungeonFallbackBossSpots(289) ~= nil,
  "the data folder KoboldDB_Maps beside this repo has fallback maps (Scholomance's among them)") then
  t.done("fallback_mock")
  return
end
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
D.artForget()
local function has(s, word) return type(s) == "string" and s:find(word, 1, true) ~= nil end

-- ---- which dungeons have one (follows the data) --------------------------------------------------------------------
local WITH, WITHOUT = {}, {}
for _, a in ipairs(D.ART) do
  if DB.dungeonFallback(a.id) then WITH[#WITH + 1] = a else WITHOUT[#WITHOUT + 1] = a end
end
do
  local names = {}
  for i, a in ipairs(WITH) do names[i] = a.name end
  ok(#WITH >= 2 and D.fallbackFor("spire") and D.fallbackFor("scholomance"),
    #WITH .. " original dungeons have a fallback map in the data: " .. table.concat(names, ", "))
  ok(D.fallbackFor("wailing") == nil, "Wailing Caverns has none in today's data")
end

-- ---- a dungeon WITH a fallback: one more choice after its painted floors -------------------------------------------
for _, a in ipairs(WITH) do
  local n = #a.floors
  local info = D.artFor(a.zones[1])
  ok(info and info.floors == n + 1 and info.painted == n and info.fallback == true,
    a.name .. ": " .. n .. " painted floors and one more choice")
  local first = D.artMap(a.key, 1)
  ok(first and first.pieces == nil and #first.tiles == 12 and first.floor == 1 and first.painted == n and first.fallback == nil
    and first.tiles[1] == D.artPath(a, a.floors[1], 1) and first.w == D.ART_W and first.h == D.ART_H,
    "... its painted floor 1 is what opens first, drawn from the same twelve pictures as before")
  local allPainted = true
  for i = 1, n do
    local m = D.artMap(a.key, i)
    if not (m and m.pieces == nil and m.tiles[12] == D.artPath(a, a.floors[i], 12)) then allPainted = false end
  end
  ok(allPainted, "... and so is every other painted floor")
  local fb, rec = D.artMap(a.key, n + 1), DB.dungeonFallback(a.id)
  ok(fb and fb.fallback == true and fb.art == a.key and fb.floor == n + 1 and fb.floors == n + 1 and #fb.pieces == #rec.tiles
    and fb.w == rec.w and fb.h == rec.h and fb.name == a.name,
    "... the choice after them is the dungeon from " .. #rec.tiles .. " minimap pieces, " .. math.floor(rec.w) .. " by " .. math.floor(rec.h) .. " yards")
  ok(D.artMap(a.key, n + 2) == nil, "... and there is nothing after it")
  -- every boss with a place that falls on a piece is marked
  local spots, m = DB.dungeonFallbackBossSpots(a.id), D.fallbackBossMarks(a.key)
  local inside = 0
  for _, s in ipairs(spots) do if s.inside then inside = inside + 1 end end
  if ok(m and m.fallback == true and m.view == n + 1 and #m.marks > 0 and #m.marks <= inside,
    "... " .. (m and #m.marks or 0) .. " of its " .. #spots .. " placed bosses fall on a piece and are marked there") then
    local bad = {}
    for _, mk in ipairs(m.marks) do
      if not (mk.x >= 0 and mk.x <= 1 and mk.y >= 0 and mk.y <= 1 and mk.fallback and not mk.floorUnsure
        and #D.piecesAt(fb, mk.x * fb.w, mk.y * fb.h) > 0) then bad[#bad + 1] = mk.name end
    end
    ok(#bad == 0, "... each inside the map and on one of its pieces, with no floor doubt: " .. table.concat(bad, ", "))
    local tip = {}
    for i, r in ipairs(D.bossTip(m.marks[1])) do tip[i] = r.text end
    local s = table.concat(tip, " | ")
    ok(tip[1] == m.marks[1].name and (has(s, "not been seen in WoW Forever") or has(s, "We have not confirmed it ourselves.")),
      "... with the same hover as on a painted floor: " .. s)
    ok(D.bossMarksOn(fb) and #D.bossMarksOn(fb).marks == #m.marks, "... and they are the marks of that view")
  end
end

-- a mark that falls on no piece is left out (a stand-in spot in the box's empty corner)
do
  local real = DB.dungeonFallbackBossSpots
  local rec = DB.dungeonFallback(289)
  local list = real(289)
  DB.dungeonFallbackBossSpots = function(id)
    local out = {}
    for i, s in ipairs(real(id)) do out[i] = s end
    out[#out + 1] = { boss = list[1].boss, x = rec.w + 50, y = 5, inside = false }
    return out
  end
  local base = #D.fallbackBossMarks("scholomance").marks
  ok(base <= #list, "a place outside the map's box gets no mark")
  -- find a point of the box that no piece covers
  local free
  local shape = D.artMap("scholomance", 5)
  for gx = 0, 20 do
    for gy = 0, 20 do
      local x, y = rec.w * gx / 20, rec.h * gy / 20
      if not free and #D.piecesAt(shape, x, y) == 0 then free = { x, y } end
    end
  end
  if ok(free ~= nil, "Scholomance's box has ground no piece covers") then
    DB.dungeonFallbackBossSpots = function(id)
      local out = {}
      for i, s in ipairs(real(id)) do out[i] = s end
      out[1] = { boss = list[1].boss, x = free[1], y = free[2], inside = true }
      return out
    end
    eq(#D.fallbackBossMarks("scholomance").marks, base - 1, "a place inside the box that falls on no piece gets no mark")
  end
  DB.dungeonFallbackBossSpots = real
end

-- ---- a dungeon WITHOUT a fallback is unchanged ----------------------------------------------------------------------
do
  local bad = {}
  for _, a in ipairs(WITHOUT) do
    local info, n = D.artFor(a.zones[1]), #a.floors
    local last = D.artMap(a.key, n)
    if not (info and info.floors == n and info.fallback == nil and last and last.floors == n and last.pieces == nil
      and last.hasFallback == nil and D.artMap(a.key, n + 1) == nil and D.fallbackBossMarks(a.key) == nil) then bad[#bad + 1] = a.name end
    local l = D.bossList(a.zones[1], D.artMap(a.key, 1))
    for _, r in ipairs(l and l.rows or {}) do
      if r.go or r.onFallback or r.note == D.BOSS_ON_FALLBACK then bad[#bad + 1] = a.name .. ": " .. r.name end
    end
    if l and l.views ~= nil and l.views ~= n then bad[#bad + 1] = a.name .. ": views" end
  end
  ok(#bad == 0, "the " .. #WITHOUT .. " dungeons with no fallback map are unchanged: their floors, no extra choice, the list as before: "
    .. table.concat(bad, ", "))
end

-- ---- the list's words ----------------------------------------------------------------------------------------------
do
  -- Scholomance: every placed boss was "not on this map"; now each says it is on the minimap view
  local l = D.bossList("m306", D.artMap("scholomance", 1))
  local on, off = 0, 0
  for _, r in ipairs(l.rows) do
    if r.placed then
      if r.note == D.BOSS_ON_FALLBACK and not r.dim and D.bossGo(r, 1) == 5 then on = on + 1 else off = off + 1 end
    end
  end
  ok(on == l.placed and off == 0 and on > 0, "Scholomance's " .. on .. " placed bosses now say \"" .. D.BOSS_ON_FALLBACK .. "\", and picking one turns to that view")
  eq(l.foot, D.BOSS_NO_BOX, "... the painted floor still says that nothing can be placed on it")
  local lf = D.bossList("m306", D.artMap("scholomance", 5))
  ok(lf.foot == nil and lf.fallback == true and lf.views == 5, "... and the minimap view has no such line")
  local r1
  for _, r in ipairs(lf.rows) do if r.placed then r1 = r1 or r end end
  eq(D.bossGo(r1, 5), nil, "a boss picked on the view it is marked on: the map stays")
  -- Blackrock Spire: floor not certain, then the minimap view
  local sp = D.bossList("m253", D.artMap("spire", 1))
  local un
  for _, r in ipairs(sp.rows) do if r.unsure then un = un or r end end
  ok(un and has(un.note, "unsure") and un.go and un.go[#un.go] == 8 and #un.go == #un.floors + 1,
    "Blackrock Spire: a boss whose floor is not certain keeps its words and can also be turned to on the minimap view")
  eq(D.bossGo(un, un.floors[#un.floors]), 8, "... after the last floor it could be on comes the minimap view")
  eq(D.bossGo(un, 8), un.floors[1], "... and then its first floor again")
end

-- ---- the window ----------------------------------------------------------------------------------------------------
W.toggle(true)
client.run(0.1)
ok(W.frame() ~= nil and W.frame():IsShown() == true, "the window opens")
local map = W.built().map
local layer
for _, L in ipairs(W.layers()) do if L.key == D.BOSS_LAYER then layer = L end end
local function pick(key)
  W.setZone(key)
  client.run(0.1)
end
local function floorTo(i)
  W.state:setFloor(i)
  client.run(0.1)
end
local function shownCount()
  local n = 0
  for _, r in ipairs(D.bossPoolOf(layer.holder).frames) do if r.frame.shown == true and r.on then n = n + 1 end end
  return n
end

pick("m306")
ok(map:Art().art == "scholomance" and map:Art().floor == 1 and map:Art().pieces == nil and #map:Art().tiles == 12,
  "Scholomance picked: its painted floor 1 opens first")
ok(W.view.floor and W.view.floor.label == "Floor 1 of 4" and W.view.floor.of == 5 and W.built().floorB.shown == true,
  "the floor chip says \"Floor 1 of 4\": the painted floors are counted as before")
ok(D.bossView == nil and shownCount() == 0, "no boss mark on the painted floor (nothing can be placed on it)")
do
  local box = W.built().bossBox
  local l = D.bossList("m306", map:Art())
  local row
  for i = 1, W.view.bosses.shown do
    if l.rows[i].placed then row = row or box.rows[i] end
  end
  ok(row and row.fs.text == row.name .. " (on the minimap view)" and row.hit and row.hit.mouse == true,
    "a boss says it is on the minimap view, and its line takes a click (\"" .. tostring(row and row.fs.text) .. "\")")
  row.hit.scripts.OnClick(row.hit)
  client.run(0.1)
  local art = map:Art()
  ok(art.fallback == true and art.floor == 5 and #art.pieces == #DB.dungeonFallback(289).tiles, "picked: the map turns to the minimap view")
  eq(W.view.floor and W.view.floor.label, D.FALLBACK_NAME, "the floor chip names it in plain words")
  ok(has(D.FALLBACK_NAME, "minimap") and has(D.FALLBACK_NAME, "dungeon"), "... words that say it is the dungeon, from the minimap")
  local n = #D.fallbackBossMarks("scholomance").marks
  local lit
  for _, r in ipairs(D.bossPoolOf(layer.holder).frames) do if r.on and r.lit then lit = r end end
  ok(D.bossView and D.bossView.drawn == n and shownCount() == n and lit and lit.item.id == row.id,
    "... its " .. n .. " bosses are marked there and the picked one is lit")
  local bad = {}
  for i, mk in ipairs(D.fallbackBossMarks("scholomance").marks) do
    local px, py = map:toView(mk.x, mk.y)
    local rec = D.bossPoolOf(layer.holder).frames[i]
    if not (px and rec.px == px and rec.py == py and rec.alpha == 1) then bad[#bad + 1] = mk.name end
  end
  ok(#bad == 0, "each mark is at its own place on that map, at full strength: " .. table.concat(bad, ", "))
  ok(W.view.bosses and W.view.bosses.foot == nil, "the list on that view has no closing line")
  D.bossLight(nil)
  -- the chip goes round: after the minimap view comes floor 1
  W.state:setFloor()
  client.run(0.1)
  ok(map:Art().floor == 1 and map:Art().pieces == nil and W.view.floor.label == "Floor 1 of 4", "the next click of the chip: painted floor 1 again")
end

-- Blackrock Spire: seven painted floors, then the view
pick("m253")
ok(map:Art().floor == 1 and map:Art().pieces == nil and W.view.floor.label == "Floor 1 of 7", "Blackrock Spire picked: painted floor 1 of 7 first")
floorTo(8)
ok(map:Art().fallback == true and W.view.floor.label == D.FALLBACK_NAME and D.bossView
  and D.bossView.drawn == #D.fallbackBossMarks("spire").marks, "its eighth choice: the minimap view with "
  .. #D.fallbackBossMarks("spire").marks .. " boss marks")
ok(layer.errors == 0 and W.view.error == nil and W.view.bossError == nil, "nothing raised: " .. tostring(layer.err or W.view.bossError))

-- a dungeon with no fallback in the window: as before
pick("m291")
ok(map:Art().floors == 2 and W.view.floor.label == "Floor 1 of 2" and W.view.floor.of == 2, "The Deadmines (no fallback): two floors, as before")
floorTo(2)
W.state:setFloor()
client.run(0.1)
ok(map:Art().floor == 1 and map:Art().pieces == nil, "... and after floor 2 comes floor 1")

-- ---- Wailing Caverns once the data has its fallback (made up from Scholomance's record) ----------------------------
do
  local realF, realS, realB, realFS = DB.dungeonFallback, DB.dungeonFallbackBossSpots, DB.dungeonBosses, DB.dungeonBossFloorSpots
  local rec = realF(289)
  local east = { ["Lord Pythas"] = true, ["Skum"] = true }
  local wcBosses
  do
    local r = realB(43)
    wcBosses = { map = r.map, zone = r.zone, bosses = {} }
    for i, b in ipairs(r.bosses) do
      local c = {}
      for k, v in pairs(b) do c[k] = v end
      if east[b.name] then
        local p = {}
        for k, v in pairs(b.floorPlace) do p[k] = v end
        p.floors, p.floor, p.offMap = {}, nil, true
        c.floorPlace = p
      end
      wcBosses.bosses[i] = c
    end
  end
  DB.dungeonBosses = function(id) if id == 43 or id == "m279" then return wcBosses end return realB(id) end
  DB.dungeonBossFloorSpots = function(id, n)
    local list = realFS(id, n)
    if not (list and (id == 43 or id == "m279")) then return list end
    local out = {}
    for _, s in ipairs(list) do if not east[s.boss.name] then out[#out + 1] = s end end
    return out
  end
  DB.dungeonFallback = function(id)
    if id == 43 or id == "m279" then
      return { map = 43, zone = "m279", w = rec.w, h = rec.h, west = rec.west, north = rec.north, tiles = rec.tiles,
               ground = 0, groundPieces = 0, unchecked = 0 }
    end
    return realF(id)
  end
  -- the two eastern bosses on two of the stand-in map's pieces
  DB.dungeonFallbackBossSpots = function(id)
    if id ~= 43 and id ~= "m279" then return realS(id) end
    local out, k = {}, 0
    for _, b in ipairs(wcBosses.bosses) do
      if east[b.name] then
        k = k + 1
        local tile = rec.tiles[k]
        out[#out + 1] = { boss = b, x = tile.x, y = tile.y, inside = true }
      end
    end
    return out
  end
  pick("m1411")
  pick("m279")
  ok(map:Art().art == "wailing" and map:Art().floor == 1 and map:Art().pieces == nil and W.view.floor
    and W.view.floor.label == "Floor 1 of 1", "Wailing Caverns with a fallback in the data: its painted picture opens first, and the chip is there")
  local box = W.built().bossBox
  local said = {}
  for i = 1, W.view.bosses.shown do
    if box.rows[i].note then said[#said + 1] = box.rows[i].fs.text end
  end
  eq(table.concat(said, ", "), "Lord Pythas (on the minimap view), Skum (on the minimap view)",
    "the eastern bosses are no longer \"not on this map\": they say where they are")
  eq(W.bossPick(W.bossRow(wcBosses.bosses[4].id) and wcBosses.bosses[4].id), 2, "Lord Pythas picked: the map turns to the minimap view")
  client.run(0.1)
  ok(map:Art().fallback == true and D.bossView and D.bossView.drawn == 2, "... where the two eastern bosses are marked")
  D.bossLight(nil)
  DB.dungeonFallback, DB.dungeonFallbackBossSpots, DB.dungeonBosses, DB.dungeonBossFloorSpots = realF, realS, realB, realFS
  pick("m1411")
  pick("m279")
  ok(map:Art().floors == 1 and W.built().floorB.shown ~= true, "the real data again: Wailing Caverns has one picture and no chip")
end

-- a reader that answers nothing, nonsense, or raises: the painted floors alone, nothing fails
do
  local real = DB.dungeonFallback
  for _, case in ipairs({ { "nothing", function() return nil end }, { "nonsense", function() return "x" end },
    { "a record with no piece", function() return { map = 289, zone = "m306", w = 10, h = 10, tiles = {} } end },
    { "an error", function() error("boom") end } }) do
    DB.dungeonFallback = case[2]
    pick("m1411")
    pick("m306")
    ok(map:Art().art == "scholomance" and map:Art().floors == 4 and W.view.floor.label == "Floor 1 of 4" and W.view.error == nil
      and W.view.bossError == nil and layer.errors == 0, "the fallback's reader answers " .. case[1] .. ": Scholomance's four floors, as before")
  end
  DB.dungeonFallback = real
end

W.toggle(false)
client.run(0.1)
local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("fallback_mock")
