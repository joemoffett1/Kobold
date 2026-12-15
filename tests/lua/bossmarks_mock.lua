-- Boss marks on the maps of the eight new dungeons that have boss places (ticket P2-051; eight since the data of
-- kobold-db ticket P3-052 placed bosses in Blackmaw Hold and Alcaz Prison): Dungeon.bossMarks /
-- bossMarksOn / bossTip / bossMarkAt / bossLight / bossHover, the layer "dungeon-bosses", the Marks menu's switch,
-- the key's line and the boss list's "not placed". The whole addon in .toc order on the shared stand-in client, with
-- the real KoboldDB_Maps of the workshop beside this repo. Where a check must not depend on what that data holds
-- today, it follows the data (the counts are read from the data's own reader). Nothing here was seen in game.
--   luajit tests/lua/bossmarks_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

if not ok(type(DB.dungeonBossSpots) == "function" and DB.dungeonBossSpots(3065) ~= nil,
  "the data folder KoboldDB_Maps beside this repo has boss places (kobold-db/KoboldDB_Maps)") then
  t.done("bossmarks_mock")
  return
end

-- the eight covered dungeons and the one with a list and no place (Blackmaw Hold and Alcaz Prison had no place
-- until the data of P3-052)
local SIX = { { "d16544", 2959, "City of Dalaran" }, { "d16550", 2970, "The Drowned City" },
  { "d16732", 2998, "Excavation Site: Wetlands" }, { "d16611", 2999, "Ruins of Lordaeron" },
  { "d16842", 3039, "Krol'dok Stronghold" }, { "d16919", 3065, "The Hall of Thanes" },
  { "d16554", 2974, "Blackmaw Hold" }, { "d16620", 2994, "Alcaz Prison" } }
local NONE = { { "d16667", "The Shaper's Terrace" } }

-- ---- the model (logic) ----------------------------------------------------------------------------------------------
local total = 0
for _, d in ipairs(SIX) do
  local spots, box = DB.dungeonBossSpots(d[2]), DB.dungeonTiles(d[2])
  local m = D.bossMarks(d[1])
  if ok(m ~= nil and #spots > 0 and #m.marks == #spots, d[3] .. ": one mark for each of its " .. #spots .. " placed bosses") then
    total = total + #m.marks
    local bad = {}
    for i, mk in ipairs(m.marks) do
      local s = spots[i]
      if not (mk.name == s.boss.name and mk.id == s.boss.id and math.abs(mk.x * box.w - s.x) < 0.001
        and math.abs(mk.y * box.h - s.y) < 0.001 and mk.x >= 0 and mk.x <= 1 and mk.y >= 0 and mk.y <= 1
        and mk.unconfirmed == true and mk.oneFight == (s.boss.place.oneFight == true)
        and mk.walks == (s.boss.place.walks == true)) then bad[#bad + 1] = mk.name end
    end
    ok(#bad == 0, "... each at the place the data gives, inside the map's box, marked not confirmed: " .. table.concat(bad, ", "))
    ok(D.bossMarks(d[2]) and #D.bossMarks(d[2]).marks == #m.marks and D.bossMarks("t" .. d[2])
      and #D.bossMarks("t" .. d[2]).marks == #m.marks, "... the same by the instance's number and by the map's art key")
  end
end
eq(total, 44, "44 boss marks in all (the count the data ticket P3-052 states: 32, and 7 + 5 in the two new ones)")
for _, d in ipairs(NONE) do
  ok(D.bossMarks(d[1]) == nil and D.bossList(d[1]) ~= nil and D.bossList(d[1]).foot == D.BOSS_NO_PLACES,
    d[2] .. ": no mark, its list, and the line that nobody has recorded where its bosses stand")
end
ok(D.bossMarks("m213") == nil and D.bossMarks(389) == nil and D.bossMarks("m1411") == nil and D.bossMarks(nil) == nil
  and D.bossMarks({}) == nil and D.bossMarks("nonsense") == nil, "no mark for an original dungeon, a plain zone, nonsense")

-- the hover's words
do
  local hall = D.bossMarks("d16919").marks
  local rows = D.bossTip(hall[1])
  local text = {}
  for i, r in ipairs(rows) do text[i] = r.text end
  local all = table.concat(text, " | ")
  eq(text[1], hall[1].name, "the hover's first line is the boss's name")
  ok(all:find("Other players met this boss here.", 1, true) and all:find("We have not confirmed it ourselves.", 1, true),
    "... then that players met it here and that we have not confirmed it")
  ok((all:find("Seen in one fight only.", 1, true) ~= nil) == hall[1].oneFight, "... and that it was seen in one fight only, where the data says so")
  ok(all:find("Efficient Games", 1, true) and all:find("CC BY 4.0", 1, true), "... and the credit to Efficient Games (EG Link)")
  local walker, steady
  for _, d in ipairs(SIX) do
    for _, mk in ipairs(D.bossMarks(d[1]).marks) do
      if mk.walks then walker = walker or mk elseif not mk.oneFight then steady = steady or mk end
    end
  end
  if ok(walker ~= nil, "the data has a boss that walks (" .. tostring(walker and walker.name) .. ")") then
    local w2 = {}
    for i, r in ipairs(D.bossTip(walker)) do w2[i] = r.text end
    ok(table.concat(w2, " | "):find("This boss walks", 1, true), "... and its hover says that it walks")
  end
  if steady then
    local s2 = {}
    for i, r in ipairs(D.bossTip(steady)) do s2[i] = r.text end
    local j = table.concat(s2, " | ")
    ok(not j:find("walks", 1, true) and not j:find("one fight", 1, true),
      steady.name .. ": neither \"walks\" nor \"one fight\" where the data says neither")
  end
  local two = D.bossTip({ hall[1], hall[2] })
  local names = 0
  for _, r in ipairs(two) do if r.text == hall[1].name or r.text == hall[2].name then names = names + 1 end end
  ok(names == 2, "two bosses at one spot: the hover names both")
  ok(#D.bossTip(nil) == 0 and #D.bossTip({}) == 0, "no boss: no hover text")
end

-- the list says "not placed" (logic part: the rows' placed flag follows the data)
do
  local some
  for _, d in ipairs(SIX) do
    local l = D.bossList(d[1])
    if l.placed < #l.rows then some = some or d end
  end
  ok(some ~= nil, "the data has a covered dungeon with a boss that has no place (" .. tostring(some and some[3]) .. ")")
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
ok(layer ~= nil and layer.holder ~= nil, "the layer \"" .. tostring(D.BOSS_LAYER) .. "\" is registered with the window")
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

ok(WM.bossMarks() == true, "the switch is on at first")
local v = pick("d16919")
ok(map:Art() and map:Art().art == "t3065", "The Hall of Thanes picked: its map of pieces")
ok(v and v.map == 3065 and v.n == 4 and v.drawn == 4 and shownCount() == 4, "... with four boss marks on it")
ok(layer.errors == 0, "the layer raised nothing: " .. tostring(layer.err))
-- each mark sits where the map itself puts that point
do
  local bad = {}
  for i, mk in ipairs(D.bossMarks("d16919").marks) do
    local px, py = map:toView(mk.x, mk.y)
    local rec = frames()[i]
    if not (px and rec.px == px and rec.py == py and rec.item.id == mk.id) then bad[#bad + 1] = mk.name end
  end
  ok(#bad == 0, "each mark is at its own place on the map: " .. table.concat(bad, ", "))
  local rec = frames()[1]
  ok(rec.frame.mouse ~= true and layer.holder.mouse ~= true, "a mark takes no mouse: the map keeps its drag and its clicks")
  ok(rec.size == D.BOSS_MARK.size and rec.lit == false, "a mark is drawn at its plain size, not lit")
end
ok(W.view.bosses and W.view.bosses.foot == nil and W.view.bosses.shown == 4, "the boss list is beside it, with no closing line")

-- zoomed and moved: the marks follow the map
do
  map:SetView(2, 0.4, 0.6, "zoom")
  client.run(0.1)
  local bad, seen = {}, 0
  for i, mk in ipairs(D.bossMarks("d16919").marks) do
    local px, py = map:toView(mk.x, mk.y)
    local rec = frames()[i]
    if px then
      seen = seen + 1
      if not (rec.on and rec.px == px and rec.py == py) then bad[#bad + 1] = mk.name end
    elseif rec.on then
      bad[#bad + 1] = mk.name .. " (off the part shown, still drawn)"
    end
  end
  ok(#bad == 0 and D.bossView.drawn == seen, "zoomed to 2x and moved: " .. seen .. " marks in view, each still on its place: " .. table.concat(bad, ", "))
  map:SetView(1, 0.5, 0.5, "zoom")
  client.run(0.1)
  ok(D.bossView.drawn == 4, "zoomed back out: all four again")
end

-- the hover: a point of the layer's holder
do
  local rec = frames()[1]
  local hit = D.bossMarkAt(rec.px + 3, rec.py - 3)
  ok(hit and hit[1].id == rec.item.id and hit.frame == rec.frame, "a point on a mark finds its boss")
  ok(D.bossMarkAt(rec.px + 200, rec.py + 200) == nil or D.bossMarkAt(-50, -50) == nil, "a point away from every mark finds none")
  D.bossLight(rec.item.id)
  ok(rec.lit == true and rec.size == D.BOSS_MARK.lit and frames()[2].lit == false, "lighting a boss makes its mark bigger, and only its")
  D.bossLight(nil)
  ok(rec.lit == false and rec.size == D.BOSS_MARK.size, "... and back")
end

-- the cursor: on a name of the list its mark lights; on a mark the hover text shows and its name lights
do
  local ui, holder = W.built().mapUi, layer.holder
  local cur = { 0, 0 }
  rawset(_G, "GetCursorPosition", function() return cur[1], cur[2] end)
  for _, f in ipairs({ ui, holder }) do
    f.GetLeft = function() return 100 end
    f.GetTop = function() return 700 end
    f.GetEffectiveScale = function() return 1 end
  end
  local bv, B = W.view.bosses, D.BOSS
  -- the second name of the list
  local row2 = W.built().bossBox.rows[2]
  cur[1], cur[2] = 100 + bv.x + 20, 700 - (bv.top + B.pad + B.head + B.row + 5)
  ok(W.bossRowAt(bv.x + 20, bv.top + B.pad + B.head + B.row + 5) == row2, "a point on the list's second line finds that line")
  ok(W.bossRowAt(bv.x + 20, bv.top + 2) == nil and W.bossRowAt(bv.x + B.w + 30, bv.top + 40) == nil,
    "the list's head, or a point beside the box, finds none")
  local what, id = D.bossHover()
  local lit
  for _, r in ipairs(frames()) do if r.lit then lit = r end end
  ok(what == "name" and id == row2.id and lit and lit.item.id == row2.id, "the cursor on a name of the list lights that boss's mark")
  ok(W.view.bosses.lit == row2.id, "... and the name itself")
  -- away from everything
  cur[1], cur[2] = 5, 5
  what = D.bossHover()
  lit = nil
  for _, r in ipairs(frames()) do if r.lit then lit = r end end
  ok(what == nil and lit == nil and W.view.bosses.lit == nil, "the cursor away from both: nothing lit")
  -- on a mark that the list's box does not cover
  local rec
  for _, r in ipairs(frames()) do
    if r.on and not W.bossRowAt(r.px, r.py) then rec = rec or r end
  end
  if ok(rec ~= nil, "a mark lies clear of the list's box") then
    cur[1], cur[2] = 100 + rec.px, 700 - rec.py
    NS.Skin.tipLast = nil
    what, id = D.bossHover()
    ok(what == "mark" and id == rec.item.id and rec.lit == true, "the cursor on a mark lights it")
    ok(type(NS.Skin.tipLast) == "table" and NS.Skin.tipLast[1].text == rec.item.name, "... and shows the hover text with the boss's name")
    ok(W.view.bosses.lit == rec.item.id, "... and lights its name in the list")
    cur[1], cur[2] = 5, 5
    D.bossHover()
    ok(rec.lit == false and W.view.bosses.lit == nil, "the cursor gone: mark and name back to plain")
  end
  rawset(_G, "GetCursorPosition", nil)
  local okH = pcall(D.bossHover)
  ok(okH, "no GetCursorPosition on this client: no hover, no error")
end

-- the key explains the mark
do
  W.keyPopup(true)
  client.run(0.1)
  local said = table.concat(W.view.key or {}, ",")
  ok(said:find("boss", 1, true) ~= nil, "the key has a line for the boss mark (" .. said .. ")")
  local found
  for _, p in ipairs(W.built().keyPool) do
    if p.fs.shown and p.fs.text == D.BOSS_KEY_WORD and p.bossRing and p.bossRing.shown then found = true end
  end
  ok(found and D.BOSS_KEY_WORD:find("not confirmed", 1, true), "... the ring and the words \"" .. D.BOSS_KEY_WORD .. "\"")
  W.keyPopup(false)
end

-- the switch in the Marks menu, and that it is remembered
do
  W.marksMenu(true)
  client.run(0.1)
  local item
  for _, it in ipairs(W.built().marksMenu.items) do if it.key == "bosses" then item = it end end
  if ok(item ~= nil and item.text == "Dungeon bosses" and item.on() == true, "the Marks menu has the row \"Dungeon bosses\", ticked") then
    item.click()
    client.run(0.1)
    ok(WM.bossMarks() == false and D.bossView == nil and shownCount() == 0, "clicked: the boss marks are gone from the map")
    ok(NS.settings().worldMap.bossMarks == false, "... and the choice is in the saved settings")
    ok(W.view.bosses ~= nil and W.view.bosses.shown == 4, "... the boss list stays")
    W.keyPopup(true)
    client.run(0.1)
    ok(not table.concat(W.view.key or {}, ","):find("boss", 1, true), "... and the key no longer has the boss line")
    W.keyPopup(false)
    W.marksMenu(true)
    client.run(0.1)
    item.click()
    client.run(0.1)
    ok(WM.bossMarks() == true and D.bossView and D.bossView.drawn == 4 and shownCount() == 4, "clicked again: the four marks are back")
  end
  W.marksMenu(false)
  local onGame = false
  WM.set("take", WM.layer("take"))          -- any paint of the menus
  for _, it in ipairs(W.built().marksMenu.items) do if it.key == "take" then onGame = true end end
  ok(onGame, "the menu still has its other rows")
end

-- every covered dungeon in the window: its marks; the list says "not placed" for a boss without a place
for _, d in ipairs(SIX) do
  v = pick(d[1])
  local n = #DB.dungeonBossSpots(d[2])
  ok(map:Art() and map:Art().art == "t" .. d[2] and v and v.n == n and v.drawn == n and shownCount() == n,
    d[3] .. " picked: " .. n .. " boss marks on its map")
  local box, list = W.built().bossBox, D.bossList(d[1])
  local bad = {}
  for i = 1, W.view.bosses.shown do
    local row, r = list.rows[i], box.rows[i]
    local want = row.placed and row.name or (row.name .. " (not placed)")
    if r.fs.text ~= want then bad[#bad + 1] = tostring(r.fs.text) end
  end
  ok(#bad == 0, "... its list names each boss, with \"(not placed)\" after one that has no place: " .. table.concat(bad, "; "))
end

-- the one with no place: list, closing line, no mark
for _, d in ipairs(NONE) do
  v = pick(d[1])
  local bv = W.view.bosses
  ok(v == nil and shownCount() == 0 and bv and bv.foot == D.BOSS_NO_PLACES and bv.shown > 0
    and W.built().bossBox.rows[1].fs.text == bv.names[1],
    d[2] .. " picked: its list, the line that nobody has recorded them, plain names and no mark")
end

-- a plain zone: no mark (an original dungeon's marks are tests/lua/bossfloors_mock.lua, P2-052)
pick("m1411")
ok(D.bossView == nil and shownCount() == 0, "Durotar picked: no boss mark")

-- a reader that answers nonsense or raises: no mark, nothing fails
do
  local real = DB.dungeonBossSpots
  for _, case in ipairs({ { "nothing", function() return nil end }, { "nonsense", function() return "x" end },
    { "a spot outside the box", function() return { { boss = { id = 1, name = "Far away", place = {} }, x = -5, y = 99999, inside = false } } end },
    { "an error", function() error("boom") end } }) do
    DB.dungeonBossSpots = case[2]
    v = pick("m1411")
    v = pick("d16919")
    ok(v == nil and shownCount() == 0 and layer.errors == 0 and W.view.error == nil and map:Art() and map:Art().art == "t3065",
      "the reader answers " .. case[1] .. ": the map as before, no mark")
  end
  DB.dungeonBossSpots = real
  pick("m1411")
  v = pick("d16919")
  ok(v and v.drawn == 4, "the real reader again: four marks")
end

-- the window closed: nothing on screen
W.toggle(false)
client.run(0.1)
ok(D.bossView == nil and shownCount() == 0, "the window closed: no mark is drawn")

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("bossmarks_mock")
