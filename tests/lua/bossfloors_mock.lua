-- Boss marks on the painted maps of the 26 original dungeons and raids (ticket P2-052): Dungeon.floorFit /
-- bossFloors / floorWords / floorBossMarks / bossGo, the boss list's floor words and its click, the hover's words for
-- a place from the original game, a floor that is not certain, a boss off the painted map, a floor with no box, and
-- the one setting that says which Scholomance picture set Candle draws. The whole addon in .toc order on the shared
-- stand-in client, with the real KoboldDB_Maps of the workshop beside this repo. A check follows the data: the
-- counts are read from the data's own reader. Nothing here was seen in game.
--   luajit tests/lua/bossfloors_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
local W, D, DB, WM = NS.Window, NS.Dungeon, NS.DB, NS.WorldMap

if not ok(type(DB.dungeonFloors) == "function" and DB.dungeonFloors(36) ~= nil and DB.dungeonBossFloorSpots(36, 1) ~= nil,
  "the data folder KoboldDB_Maps beside this repo has the painted floors and the bosses on them") then
  t.done("bossfloors_mock")
  return
end

-- This file is about the painted floors alone: the fallback view of P2-053 (the same dungeon from the minimap's
-- pieces, one more choice after the floors) is switched off here and has its own test, tests/lua/fallback_mock.lua.
DB.dungeonFallback = function() return nil end

local function tipText(m)
  local out = {}
  for i, r in ipairs(D.bossTip(m)) do out[i] = r.text end
  return table.concat(out, " | ")
end
local function has(s, word) return s:find(word, 1, true) ~= nil end

-- ---- the floors ------------------------------------------------------------------------------------------------------
eq(#D.ART, 26, "Candle draws 26 original dungeons and raids")
-- 2026-12-13: since the kobold-db refresh of 2026-12-12 the six raids still closed in WoW Forever ship no painted
-- floors and no boss list (owner: the closed raids are left out; seed/closed_content.json there). Candle still has
-- their art; the data knows the floors of the other 20, and only those floors count (69 -> 53).
local CLOSED = { ["Molten Core"] = true, ["Blackwing Lair"] = true, ["Zul'Gurub"] = true, ["Ruins of Ahn'Qiraj"] = true,
  ["Ahn'Qiraj Temple"] = true, ["Naxxramas"] = true }
do
  local noData, boxes, noBox, closedWith = {}, 0, {}, {}
  for _, a in ipairs(D.ART) do
    local fit = D.floorFit(a.key)
    if CLOSED[a.name] then
      if fit or DB.dungeonBosses(a.id) ~= nil then closedWith[#closedWith + 1] = a.name end
    elseif not fit then
      noData[#noData + 1] = a.name
    else
      for i = 1, #a.floors do
        if fit.data[i] then boxes = boxes + 1 else noBox[#noBox + 1] = a.name .. " " .. i end
      end
      ok(D.floorFit(a.id) and D.floorFit(a.zones[1]) and D.floorFit(a.zones[1]).map == a.id,
        a.name .. ": the same floors by its instance number and by its zone key")
    end
  end
  ok(#noData == 0, "the data knows the floors of every one of the 20 not closed: " .. table.concat(noData, ", "))
  ok(#closedWith == 0, "the six closed raids have no floors and no boss list in the data: " .. table.concat(closedWith, ", "))
  ok(boxes + #noBox == 53, "53 painted floors in all: " .. boxes .. " with a box, " .. #noBox .. " without")
  ok(D.floorFit("d16919") == nil and D.floorFit("m1411") == nil and D.floorFit(nil) == nil and D.floorFit({}) == nil,
    "no painted floors for a new dungeon, a plain zone, nothing")
  -- Blackrock Spire's seventh picture has no box
  local spire = D.floorFit("spire")
  ok(spire.n == 7 and spire.data[6] ~= nil and spire.data[7] == nil, "Blackrock Spire: six floors with a box, the seventh without")
end

eq(D.floorWords({ 2 }), "floor 2", "one floor in words")
eq(D.floorWords({ 2, 3 }), "floor 2 or 3", "two floors in words")
eq(D.floorWords({ 1, 2, 3, 4, 5, 6 }), "floors 1 to 6", "a run of floors in words")
eq(D.floorWords({ 1, 3, 4 }), "floor 1, 3 or 4", "floors with a gap in words")
ok(D.floorWords({}) == nil and D.floorWords(nil) == nil, "no floor: no words")

-- ---- every boss of every original dungeon: where its mark is --------------------------------------------------------
local totals = { placed = 0, certain = 0, unsure = 0, off = 0, journal = 0, unseen = 0, players = 0 }
local sampleUnseen, samplePlayers, sampleJournal, sampleUnsure
do
  local wrongFloor, missing, unsureBad, offBad, lookBad = {}, {}, {}, {}, {}
  for _, a in ipairs(D.ART) do
    local fit = D.floorFit(a.key)
    local byFloor = {}                                        -- [floor] = { [boss id] = mark }
    for i = 1, #a.floors do
      byFloor[i] = {}
      local m = D.floorBossMarks(a.key, i)
      for _, mk in ipairs(m and m.marks or {}) do
        byFloor[i][mk.id] = mk
        if not (mk.x >= 0 and mk.x <= 1 and mk.y >= 0 and mk.y <= 1 and mk.painted == true) then lookBad[#lookBad + 1] = mk.name end
      end
    end
    for _, b in ipairs(CLOSED[a.name] and {} or DB.dungeonBosses(a.id).bosses) do   -- a closed raid: no list (above)
      local p = b.floorPlace
      if p then
        totals.placed = totals.placed + 1
        local info = D.bossFloors(fit, b)
        local on = {}
        for i = 1, #a.floors do if byFloor[i][b.id] then on[#on + 1] = i end end
        if info.offMap then
          totals.off = totals.off + 1
          if #on > 0 then offBad[#offBad + 1] = b.name end
        elseif info.unsure then
          totals.unsure = totals.unsure + 1
          local mk = byFloor[info.floors[1]][b.id]
          if not (#on == #info.floors and #on > 1 and mk and mk.floorUnsure == true) then unsureBad[#unsureBad + 1] = b.name end
          sampleUnsure = sampleUnsure or mk
        else
          totals.certain = totals.certain + 1
          if #on == 0 then missing[#missing + 1] = b.name
          elseif not (#on == 1 and on[1] == info.floor and on[1] == fit.candle[p.floor]) then wrongFloor[#wrongFloor + 1] = b.name end
          local mk = byFloor[info.floor] and byFloor[info.floor][b.id]
          if mk then
            if mk.floorUnsure then lookBad[#lookBad + 1] = b.name .. " (said unsure)" end
            if mk.fromJournal then totals.journal = totals.journal + 1 sampleJournal = sampleJournal or mk end
            if mk.unseen then sampleUnseen = sampleUnseen or mk end
            if mk.unconfirmed then samplePlayers = samplePlayers or mk end
          end
        end
        if p.unseen then totals.unseen = totals.unseen + 1 else totals.players = totals.players + 1 end
      end
    end
  end
  ok(totals.certain > 100 and #missing == 0, totals.certain .. " bosses have a place and a certain floor, and each has a mark: " .. table.concat(missing, ", "))
  ok(#wrongFloor == 0, "... on that floor's painted map and on no other floor: " .. table.concat(wrongFloor, ", "))
  ok(#unsureBad == 0, totals.unsure .. " bosses' floor is not certain: each is marked on every floor it could be on, flagged as unsure: "
    .. table.concat(unsureBad, ", "))
  ok(#offBad == 0, totals.off .. " bosses are off the painted pictures: none of them has a mark: " .. table.concat(offBad, ", "))
  ok(#lookBad == 0, "every mark lies on its picture: " .. table.concat(lookBad, ", "))
  ok(totals.certain + totals.unsure + totals.off == totals.placed, "every placed boss is one of the three (" .. totals.placed .. " placed: "
    .. totals.unseen .. " from the original game alone, " .. totals.players .. " from players)")
end

-- ---- what a mark says -----------------------------------------------------------------------------------------------
if ok(sampleUnseen ~= nil, "the data has a boss placed by the original game's data alone (" .. tostring(sampleUnseen and sampleUnseen.name) .. ")") then
  local s = tipText(sampleUnseen)
  ok(has(s, "original game") and has(s, "not been seen in WoW Forever"), "... its hover says it is from the original game and not seen in Forever: " .. s)
  ok(not has(s, "Other players met"), "... and does not say players met it")
  ok(has(s, "CMaNGOS"), "... and credits CMaNGOS")
end
if ok(samplePlayers ~= nil, "the data has a boss placed by players (" .. tostring(samplePlayers and samplePlayers.name) .. ")") then
  local s = tipText(samplePlayers)
  ok(has(s, "Other players met this boss here.") and has(s, "We have not confirmed it ourselves."),
    "... its hover says players met it and that we have not confirmed it: " .. s)
  ok(not has(s, "original game's data") and has(s, "Efficient Games"), "... not that it is the original game's, and credits Efficient Games")
end
if ok(sampleUnsure ~= nil, "the data has a boss whose floor is not certain (" .. tostring(sampleUnsure and sampleUnsure.name) .. ")") then
  local s = tipText(sampleUnsure)
  ok(has(s, "Its floor is not certain: " .. D.floorWords(sampleUnsure.floors)), "... its hover says so, with the floors it could be on: " .. s)
end
if ok(sampleJournal ~= nil, "the data has a boss whose floor is the dungeon journal addon's (" .. tostring(sampleJournal and sampleJournal.name) .. ")") then
  ok(has(tipText(sampleJournal), "Floor from the dungeon journal addon, not seen by us."), "... its hover says so")
  ok(totals.journal > 0, totals.journal .. " marks carry that line")
end

-- ---- the list's words (logic) ---------------------------------------------------------------------------------------
do
  -- The Deadmines: two floors, every boss on one
  local l = D.bossList("m291", { art = "deadmines", floor = 1 })
  local bad = {}
  for _, r in ipairs(l.rows) do
    if r.placed and not (r.floor and r.note == "floor " .. r.floor and not r.dim) then bad[#bad + 1] = r.name .. ": " .. tostring(r.note) end
  end
  ok(l.floors == 2 and l.foot == nil and #bad == 0, "The Deadmines' list says each boss's floor: " .. table.concat(bad, "; "))
  -- one floor: no floor words
  local r1 = D.bossList("m213", { art = "ragefire", floor = 1 })
  local plain = true
  for _, r in ipairs(r1.rows) do if r.note ~= nil then plain = false end end
  ok(plain and r1.foot == nil and r1.placed == 4, "Ragefire Chasm (one floor): plain names, no closing line")
  -- a floor that is not certain
  local sp = D.bossList("m253", { art = "spire", floor = 1 })
  local unsure = 0
  for _, r in ipairs(sp.rows) do
    if r.unsure then
      unsure = unsure + 1
      ok(r.note == D.floorWords(r.floors) .. ", unsure", r.name .. ": \"" .. tostring(r.note) .. "\"")
    end
  end
  ok(unsure > 0 and sp.foot == nil, "Blackrock Spire: " .. unsure .. " bosses listed with the floors they could be on, as unsure")
  -- a floor with no box: one line saying why
  local sp7 = D.bossList("m253", { art = "spire", floor = 7 })
  ok(sp7.foot == D.BOSS_NO_BOX and #sp7.rows == #sp.rows and D.floorBossMarks("spire", 7) == nil,
    "Blackrock Spire's seventh floor (no box): the list, no mark, and the line \"" .. D.BOSS_NO_BOX .. "\"")
  -- a boss with no place among placed ones
  local np
  for _, r in ipairs(sp.rows) do if not r.placed then np = np or r end end
  ok(np and np.note == "not placed" and np.dim == true, "a boss with no place there is still \"not placed\" (" .. tostring(np and np.name) .. ")")
end

-- bossGo: where a picked line turns the map
ok(D.bossGo({ floors = { 2 } }, 1) == 2 and D.bossGo({ floors = { 2 } }, 2) == nil, "a boss on floor 2: the map turns there, or stays when it shows it")
ok(D.bossGo({ floors = { 1, 3, 4 } }, 2) == 1 and D.bossGo({ floors = { 1, 3, 4 } }, 1) == 3 and D.bossGo({ floors = { 1, 3, 4 } }, 4) == 1,
  "a boss whose floor is not certain: the first of its floors, then the next, round again")
ok(D.bossGo({ floors = {} }, 1) == nil and D.bossGo({}, 1) == nil and D.bossGo(nil, 1) == nil, "a boss on no floor: nowhere to turn")

-- ---- off the painted picture: Scholomance today, and Wailing Caverns as the data would say it ----------------------
do
  eq(D.SCHOLOMANCE_FOLDER, "Scholomance", "the setting: Candle draws the picture set \"Scholomance\"")
  ok(D.ART_BY_KEY.scholomance.folder == D.SCHOLOMANCE_FOLDER, "... and Scholomance's entry takes its folder from that one setting")
  local l = D.bossList("m306", { art = "scholomance", floor = 1 })
  local off, marks = 0, 0
  for _, r in ipairs(l.rows) do if r.offMap and r.note == "not on this map" and r.dim then off = off + 1 end end
  for i = 1, 4 do marks = marks + (D.floorBossMarks("scholomance", i) and #D.floorBossMarks("scholomance", i).marks or 0) end
  ok(off == l.placed and off > 0 and marks == 0 and l.foot == D.BOSS_NO_BOX,
    "Scholomance as drawn today: its " .. off .. " placed bosses are listed as not on this map, none is marked, and the closing line says why")

  -- the one-line change: the other picture set
  D.ART_BY_KEY.scholomance.folder = "ScholomanceOLD"
  local l2 = D.bossList("m306", { art = "scholomance", floor = 4 })
  local off2, m2 = 0, 0
  for _, r in ipairs(l2.rows) do if r.offMap then off2 = off2 + 1 end end
  for i = 1, 4 do m2 = m2 + (D.floorBossMarks("scholomance", i) and #D.floorBossMarks("scholomance", i).marks or 0) end
  ok(off2 == 0 and m2 >= l2.placed and l2.foot == nil,
    "with the setting on \"ScholomanceOLD\": no boss is off the map, and " .. m2 .. " marks are on its four floors")
  ok(D.artPath(D.ART_BY_KEY.scholomance, 2, 5) == "Interface\\WorldMap\\ScholomanceOLD\\ScholomanceOLD2_5", "... and the pictures drawn are that set's")
  D.ART_BY_KEY.scholomance.folder = D.SCHOLOMANCE_FOLDER

  -- Wailing Caverns. TODAY the data marks all eight bosses on the one picture (the owner's answer P3-046-D2: "until
  -- then all eight bosses stay on the one picture")
  local wc = D.floorBossMarks("wailing", 1)
  local wl = D.bossList("m279", { art = "wailing", floor = 1 })
  local offNow = 0
  for _, r in ipairs(wl.rows) do if r.offMap then offNow = offNow + 1 end end
  ok(wc and #wc.marks + offNow == wl.placed, "Wailing Caverns with today's data: " .. (wc and #wc.marks or 0) .. " bosses marked, " .. offNow .. " listed as not on this map")
  -- THE TESTED CASE: the data as it will be once the eastern caves are flagged as off the painted picture (Lord
  -- Pythas and Skum: the bosses the owner's question P3-046-D2 names). A stand-in for the two readers.
  local realB, realS = DB.dungeonBosses, DB.dungeonBossFloorSpots
  local east = { ["Lord Pythas"] = true, ["Skum"] = true }
  local function flagged(b)
    if not east[b.name] then return b end
    local p = {}
    for k, v2 in pairs(b.floorPlace) do p[k] = v2 end
    p.floors, p.floor, p.offMap = {}, nil, true
    local c = {}
    for k, v2 in pairs(b) do c[k] = v2 end
    c.floorPlace = p
    return c
  end
  DB.dungeonBosses = function(id)
    local r = realB(id)
    if not (r and r.map == 43) then return r end
    local out = { map = r.map, zone = r.zone, bosses = {} }
    for i, b in ipairs(r.bosses) do out.bosses[i] = flagged(b) end
    return out
  end
  DB.dungeonBossFloorSpots = function(id, n)
    local list = realS(id, n)
    if not (list and (id == 43 or id == "m279")) then return list end
    local out = {}
    for _, s in ipairs(list) do
      if not east[s.boss.name] then out[#out + 1] = s end
    end
    return out
  end
  local wm = D.floorBossMarks("wailing", 1)
  local names = {}
  for _, mk in ipairs(wm.marks) do names[mk.name] = true end
  ok(#wm.marks == 6 and not names["Lord Pythas"] and not names["Skum"] and names["Lady Anacondra"] and names["Mutanus the Devourer"],
    "Wailing Caverns, eastern caves flagged: the six western bosses are marked, Lord Pythas and Skum are not")
  local l3 = D.bossList("m279", { art = "wailing", floor = 1 })
  local said = {}
  for _, r in ipairs(l3.rows) do if r.note then said[#said + 1] = r.name .. " (" .. r.note .. ")" end end
  eq(table.concat(said, ", "), "Lord Pythas (not on this map), Skum (not on this map)",
    "... and the list shows exactly those two as not on this map")
  ok(l3.foot == nil and l3.placed == 8, "... with no closing line: the other six are marked")
  DB.dungeonBosses, DB.dungeonBossFloorSpots = realB, realS
end

-- ---- the window -----------------------------------------------------------------------------------------------------
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
D.artForget()
W.toggle(true)
client.run(0.1)
ok(W.frame() ~= nil and W.frame():IsShown() == true, "the window opens")
local map = W.built().map
local layer
for _, L in ipairs(W.layers()) do if L.key == D.BOSS_LAYER then layer = L end end
local function pick(key)
  W.setZone(key)
  client.run(0.1)
  return D.bossView
end
local function frames() return D.bossPoolOf(layer.holder).frames end
local function shownCount()
  local n = 0
  for _, r in ipairs(frames()) do if r.frame.shown == true and r.on then n = n + 1 end end
  return n
end
local function floorTo(i)
  W.state:setFloor(i)
  client.run(0.1)
  return D.bossView
end

-- one floor
local v = pick("m213")
ok(map:Art() and map:Art().art == "ragefire" and v and v.map == 389 and v.n == 4 and v.drawn == 4 and shownCount() == 4,
  "Ragefire Chasm picked: its painted map with four boss marks")
do
  local bad = {}
  for i, mk in ipairs(D.floorBossMarks("ragefire", 1).marks) do
    local px, py = map:toView(mk.x, mk.y)
    local rec = frames()[i]
    if not (px and rec.px == px and rec.py == py and rec.item.id == mk.id) then bad[#bad + 1] = mk.name end
  end
  ok(#bad == 0, "each mark is at its own place on the painted map: " .. table.concat(bad, ", "))
  local box = W.built().bossBox
  ok(box.rows[1].fs.text == "Oggleflint" and box.foot.shown == false, "its list: plain names, no closing line")
  ok(box.frame.mouse ~= true and not (box.rows[1].hit and box.rows[1].hit.mouse == true),
    "one floor: no line of the list takes a click, the map keeps them all")
end
ok(layer.errors == 0 and W.view.error == nil and W.view.bossError == nil, "nothing raised: " .. tostring(layer.err or W.view.bossError))

-- two floors: The Deadmines
v = pick("m291")
do
  local f1, f2 = D.floorBossMarks("deadmines", 1), D.floorBossMarks("deadmines", 2)
  ok(map:Art().art == "deadmines" and map:Art().floor == 1 and v and v.floor == 1 and v.n == #f1.marks and v.drawn == #f1.marks,
    "The Deadmines picked: floor 1 with its " .. #f1.marks .. " boss marks")
  local box = W.built().bossBox
  local bad = {}
  local l = D.bossList("m291", map:Art())
  for i = 1, W.view.bosses.shown do
    local want = l.rows[i].note and (l.rows[i].name .. " (" .. l.rows[i].note .. ")") or l.rows[i].name
    if box.rows[i].fs.text ~= want then bad[#bad + 1] = tostring(box.rows[i].fs.text) end
  end
  ok(#bad == 0 and has(box.rows[1].fs.text, "(floor "), "its list says each boss's floor (\"" .. tostring(box.rows[1].fs.text) .. "\"): " .. table.concat(bad, "; "))
  -- a boss of floor 2, picked in the list
  local target = f2.marks[1]
  local row = W.bossRow(target.id)
  if ok(row ~= nil and row.hit ~= nil and row.hit.mouse == true and row.hit.shown == true and box.frame.mouse ~= true,
    "a line of a boss with a floor takes a click (" .. target.name .. "); the box itself still takes none") then
    row.hit.scripts.OnClick(row.hit)
    client.run(0.1)
    ok(map:Art().floor == 2 and W.view.floor and W.view.floor.floor == 2, "picked: the map turns to floor 2")
    local lit
    for _, r in ipairs(frames()) do if r.on and r.lit then lit = r end end
    ok(D.bossView.floor == 2 and D.bossView.drawn == #f2.marks and lit and lit.item.id == target.id,
      "... floor 2's " .. #f2.marks .. " marks are drawn and that boss's mark is lit")
    ok(W.view.bosses.lit == target.id, "... and its line in the list is lit")
    eq(W.bossPick(target.id), nil, "picked again on its own floor: the map stays")
    ok(map:Art().floor == 2, "... on floor 2")
  end
  -- a floor-1 boss from floor 2
  local back = f1.marks[1]
  eq(W.bossPick(back.id), 1, "a boss of floor 1 picked from floor 2: the map turns back")
  client.run(0.1)
  ok(map:Art().floor == 1 and D.bossView.floor == 1 and D.bossView.drawn == #f1.marks, "... and floor 1's marks are drawn again")
  D.bossLight(nil)
end

-- a floor that is not certain: Blackrock Spire, and its seventh floor with no box
v = pick("m253")
do
  local l = D.bossList("m253", map:Art())
  local un
  for _, r in ipairs(l.rows) do if r.unsure then un = un or r end end
  local m1 = D.floorBossMarks("spire", 1)
  ok(v and v.n == #m1.marks and shownCount() == #m1.marks, "Blackrock Spire picked: floor 1 with " .. #m1.marks .. " marks")
  local rec = frames()[1]
  ok(rec.item.floorUnsure == true and rec.alpha == D.BOSS_MARK.unsureAlpha, "a mark whose floor is not certain is drawn fainter")
  D.bossLight(rec.item.id)
  ok(rec.lit == true and rec.alpha == 1, "... and at full strength while it is lit")
  D.bossLight(nil)
  local row = W.bossRow(un.id)
  ok(row and has(row.fs.text, "unsure"), "its line says the floor is unsure (\"" .. tostring(row and row.fs.text) .. "\")")
  eq(W.bossPick(un.id), un.floors[2], "picked on one of its floors: the map turns to the next floor it could be on")
  client.run(0.1)
  ok(map:Art().floor == un.floors[2] and D.bossView and D.bossView.floor == un.floors[2], "... and it is marked there too")
  D.bossLight(nil)
  v = floorTo(7)
  ok(map:Art().floor == 7 and v == nil and shownCount() == 0, "Blackrock Spire's seventh floor: no boss mark")
  local box = W.built().bossBox
  ok(W.view.bosses and W.view.bosses.foot == D.BOSS_NO_BOX and box.foot.shown == true and box.foot.text == D.BOSS_NO_BOX
    and W.view.bosses.shown > 0, "... its list, and one line saying why")
  ok(W.view.bosses.bottom <= W.view.bosses.limit, "... and the box still ends above the caption's room")
  v = floorTo(1)
  ok(v and v.drawn == #m1.marks and W.view.bosses.foot == nil, "back on floor 1: the marks, and no closing line")
end

-- Scholomance as drawn today
v = pick("m306")
do
  local box = W.built().bossBox
  local l = D.bossList("m306", map:Art())
  local okRows = true
  for i = 1, W.view.bosses.shown do
    local r = l.rows[i]
    if r.offMap and box.rows[i].fs.text ~= r.name .. " (not on this map)" then okRows = false end
    if r.offMap and box.rows[i].hit and box.rows[i].hit.mouse == true then okRows = false end
  end
  ok(map:Art().art == "scholomance" and v == nil and shownCount() == 0 and okRows and W.view.bosses.foot == D.BOSS_NO_BOX,
    "Scholomance picked: no mark, its bosses listed as not on this map, and the closing line")
end

-- the switch of the Marks menu covers the painted maps too
v = pick("m291")
WM.setBossMarks(false)
client.run(0.1)
ok(D.bossView == nil and shownCount() == 0 and W.view.bosses ~= nil, "\"Dungeon bosses\" switched off: no mark on a painted map, the list stays")
WM.setBossMarks(true)
client.run(0.1)
ok(D.bossView ~= nil and D.bossView.drawn > 0, "switched on again: the marks are back")

-- the key explains the mark on a painted map too
do
  W.keyPopup(true)
  client.run(0.1)
  ok(table.concat(W.view.key or {}, ","):find("boss", 1, true) ~= nil, "the key has its boss line on a painted map")
  W.keyPopup(false)
end

-- a reader that answers nothing, nonsense, or raises: the map and the list as before, no mark
do
  local realF, realS = DB.dungeonFloors, DB.dungeonBossFloorSpots
  for _, case in ipairs({ { "nothing", function() return nil end }, { "nonsense", function() return "x" end },
    { "an error", function() error("boom") end } }) do
    DB.dungeonFloors = case[2]
    pick("m1411")
    v = pick("m291")
    ok(v == nil and shownCount() == 0 and layer.errors == 0 and W.view.error == nil and W.view.bossError == nil
      and map:Art().art == "deadmines" and W.view.bosses and W.view.bosses.foot == D.BOSS_NO_PLACES,
      "the floors' reader answers " .. case[1] .. ": the map as before, no mark, the list as it was before the floors")
    DB.dungeonFloors = realF
    DB.dungeonBossFloorSpots = case[2]
    pick("m1411")
    v = pick("m291")
    ok(v == nil and shownCount() == 0 and layer.errors == 0 and W.view.error == nil and W.view.bosses ~= nil,
      "the spots' reader answers " .. case[1] .. ": no mark, the list stays")
    DB.dungeonBossFloorSpots = realS
  end
  pick("m1411")
  v = pick("m291")
  ok(v and v.drawn > 0, "the real readers again: the marks")
end

W.toggle(false)
client.run(0.1)
ok(D.bossView == nil and shownCount() == 0, "the window closed: no mark is drawn")

-- ---- the credits ----------------------------------------------------------------------------------------------------
do
  local f = io.open(here .. "../../NOTICE.md", "r")
  local notice = f and f:read("*a") or ""
  if f then f:close() end
  ok(has(notice, "CMaNGOS classic-db") and has(notice, "original dungeons"), "NOTICE.md credits CMaNGOS for the original dungeons' boss places")
  ok(has(notice, "Efficient Games") and has(notice, "EG Link"), "... and Efficient Games (EG Link)")
  ok(has(notice, "UiMapAssignment") and has(notice, "Questie"), "... and the source of the floor table (the game's own table, from Questie's repository)")
  ok(has(notice, "DungeonJournal") and has(notice, "Exehn"), "... and the dungeon journal addon for the floor numbers taken from it")
end

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("bossfloors_mock")
