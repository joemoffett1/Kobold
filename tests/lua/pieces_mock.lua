-- The dungeons new in Forever in the window (ticket P2-030): the whole addon loaded in .toc order on the shared
-- stand-in client, with the real data folders of the workshop (KoboldDB, KoboldDB_Quests and the optional
-- KoboldDB_Maps). Each of the nine is a line of the zone list under Dungeons; picking one shows its map put together
-- from the minimap's own pieces, or says in plain words why there is none; inside one the window shows its map with
-- the caption that the game gives no position; without KoboldDB_Maps everything is as it was before.
-- The client's answers (a texture taking a file by number, SetTexCoord, SetRotation) are STAND-INS: nothing here has
-- been seen in game.
--   luajit tests/lua/pieces_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files, optional = {}, nil
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  optional = optional or line:match("^##%s*OptionalDeps:%s*(.-)%s*$")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
ok(optional and (", " .. optional .. ","):find(", KoboldDB_Maps,", 1, true) ~= nil,
  "the .toc names KoboldDB_Maps as an optional dependency (loaded first when installed): " .. tostring(optional))

local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, D, DB, M = NS.Window, NS.Dungeon, NS.DB, NS.Model
local st = W.state

if not ok(type(DB.dungeonTiles) == "function" and DB.dungeonTiles(3065) ~= nil,
  "the data folder KoboldDB_Maps is beside this repo and loaded (kobold-db/KoboldDB_Maps)") then
  t.done("pieces_mock")
  return
end

-- the nine, by zone key: name, pieces (indoor and ground together), how many of them are ground pieces. The ground
-- pieces ship since 2026-11-24 (the owner's yes, P3-028-D2), so all nine have a map.
local NINE = {
  { "d16544", "City of Dalaran", 381, 25 }, { "d16550", "The Drowned City", 42, 24 }, { "d16554", "Blackmaw Hold", 74, 25 },
  { "d16620", "Alcaz Prison", 30, 0 }, { "d16732", "Excavation Site: Wetlands", 39, 39 }, { "d16611", "Ruins of Lordaeron", 9, 9 },
  { "d16667", "The Shaper's Terrace", 58, 12 }, { "d16842", "Krol'dok Stronghold", 75, 12 }, { "d16919", "The Hall of Thanes", 45, 0 },
}

-- 1. each is a line of the zone list, under Dungeons (not "Unconfirmed dungeons"), for both factions
for _, side in ipairs({ "A", "H" }) do
  local rows = M.zoneList({ side = side, mapInfo = function() return nil end }, { counts = false, ranges = false })
  local by = {}
  for _, r in ipairs(rows) do by[r.key] = r end
  local missing = {}
  for _, n in ipairs(NINE) do
    local r = by[n[1]]
    if not (r and r.name == n[2] and r.group == "Dungeons") then missing[#missing + 1] = n[1] .. " " .. n[2] .. " (" .. tostring(r and r.group) .. ")" end
  end
  ok(#missing == 0, "zone list, side " .. side .. ": the nine new dungeons are lines under Dungeons: " .. table.concat(missing, "; "))
end

-- 2. picking one shows its map, or says why not
W.toggle(true)
client.run(0.1)
ok(W.frame() ~= nil and W.frame():IsShown() == true, "the window opens")
local map = W.built().map
local drawn, said = 0, 0
for _, n in ipairs(NINE) do
  W.setZone(n[1])
  client.run(0.1)
  local a = map:Art()
  local id, key = map:Current()
  if n[3] > 0 then
    drawn = drawn + 1
    ok(a and a.pieces and #a.pieces == n[3] and a.name == n[2] and key == n[1] and id == nil,
      n[2] .. " picked: its map of " .. n[3] .. " pieces (" .. tostring(a and a.pieces and #a.pieces) .. ")")
    ok(map.pools.room and map.pools.room.used == n[3] and map.model.roomsBad == 0 and map.model.groundBad == 0
      and map.empty.shown ~= true, n[2] .. ": every piece drawn, none refused, no empty text")
    local gr = 0
    for _, pc in ipairs(a.pieces) do if pc.ground then gr = gr + 1 end end
    ok(gr == n[4] and a.ground == n[4] and a.unchecked == n[4], n[2] .. ": " .. n[4] .. " of them ground pieces, all unchecked (" .. gr .. ")")
    local first = map.pools.room.list[1]
    ok(type(first.texture) == "number" and first.texture == a.pieces[1].file, n[2] .. ": a piece is set by its file number")
    eq(#W.artShown().tiles, 0, n[2] .. ": no grid tiles")
  else
    said = said + 1
    ok(a == nil and key == n[1] and map.model.kind == "empty", n[2] .. " picked: no map")
    ok(type(map.model.why) == "string" and map.model.why:find("No map can be drawn for " .. n[2]
      .. ": it is an outdoor place, and the pieces of its ground are not in Candle's data.", 1, true) == 1,
      n[2] .. ": says why in plain words (" .. tostring(map.model.why) .. ")")
    ok(map.empty.shown == true and map.empty.text == map.model.why, n[2] .. ": the words are what the map shows")
    ok(map.pools.room == nil or map.pools.room.used == 0 or map.pools.room.list[1].shown == false, n[2] .. ": no piece left on the map")
  end
end
ok(drawn == 9 and said == 0, "nine maps drawn, none says why not")

-- 2a. a dungeon the data still has no piece for keeps its plain words (none is like that today: one is made up), and
-- a ground piece the client refuses is left out while the rest of the map stays (its number was checked by nobody)
do
  local real = DB.dungeonTiles
  DB.dungeonTiles = function(id)
    if id == "d16611" or id == 2999 then return { map = 2999, zone = "d16611", w = 0, h = 0, tiles = {}, ground = 9 } end
    return real(id)
  end
  W.setZone("m1411")
  client.run(0.1)
  W.setZone("d16611")
  client.run(0.1)
  ok(map:Art() == nil and map.model.kind == "empty" and type(map.model.why) == "string"
    and map.model.why:find("No map can be drawn for Ruins of Lordaeron: it is an outdoor place, and the pieces of its ground are not in Candle's data.", 1, true) == 1,
    "a dungeon with no piece in the data: says why in plain words (" .. tostring(map.model.why) .. ")")
  ok(map.empty.shown == true and map.empty.text == map.model.why, "... and the words are what the map shows")
  DB.dungeonTiles = real
  W.setZone("m1411")
  client.run(0.1)
  W.setZone("d16611")
  client.run(0.1)
  local pool = map.pools.room
  ok(map:Art() and #map:Art().pieces == 9 and pool.used == 9, "Ruins of Lordaeron again: its nine ground pieces")
  rawset(pool.list[5], "SetTexture", function() return false end)
  map:Refresh()
  ok(map.model.roomsBad == 0 and map.model.groundBad == 1 and pool.list[5].shown == false and pool.list[4].shown == true
    and pool.list[6].shown == true and map.empty.shown ~= true,
    "one ground piece refused by the client: that square is left out, the other eight stay, no empty text")
  rawset(pool.list[5], "SetTexture", nil)
  map:Refresh()
  ok(map.model.groundBad == 0 and pool.list[5].shown == true, "... and it is back once the client takes it")
  -- an indoor piece refused still means no map at all (Blackmaw Hold: piece 26 is its first indoor piece)
  W.setZone("d16554")
  client.run(0.1)
  rawset(pool.list[26], "SetTexture", function() return false end)
  map:Refresh()
  ok(map.model.roomsBad == 1 and map.empty.shown == true and pool.list[1].shown == false,
    "an indoor piece refused: no half map, as before (" .. tostring(map.empty.text) .. ")")
  rawset(pool.list[26], "SetTexture", nil)
  map:Refresh()
  ok(map.model.roomsBad == 0 and map.empty.shown ~= true, "... and drawn again once the client takes it")
end

-- 2b. /candle dungeon turn redraws the map on screen (review fix 2026-11-24: it flipped its setting and the window,
-- which remembers the map it drew last, kept the old picture). Blackmaw Hold has pieces turned by an angle.
do
  W.setZone("d16554")
  client.run(0.1)
  local pool = map.pools.room
  local function turns()
    local got = {}
    for i = 1, pool.used do
      local x = pool.list[i]
      rawset(x, "SetRotation", function(_, r) got[i] = r end)
    end
    return got
  end
  local art0 = map:Art()
  local want
  for i, p in ipairs(art0.pieces) do if p.rot then want = want or { i = i, rot = p.rot } end end
  ok(want ~= nil and art0.sense == 1, "Blackmaw Hold shown: it has a piece turned by an angle, in the shipped sense")
  local got = turns()
  local mapsBefore = W.counts().map
  client.slash("dungeon turn")
  client.run(0.1)
  local art1 = map:Art()
  ok(art1 and art1.sense == -1 and art1.pieces[want.i].rot == -want.rot,
    "/candle dungeon turn: the map on screen is the one turned the other way (sense " .. tostring(art1 and art1.sense) .. ")")
  ok(got[want.i] == -want.rot, "/candle dungeon turn: the piece on screen was told its new turn (" .. tostring(got[want.i]) .. ")")
  ok(W.counts().map == mapsBefore + 1, "/candle dungeon turn: the map was drawn again, once")
  got = turns()
  client.slash("dungeon turn")
  client.run(0.1)
  ok(map:Art().sense == 1 and got[want.i] == want.rot, "/candle dungeon turn again: back to the shipped sense, on screen too")
  -- with the window closed nothing is drawn and nothing raises; the next opening shows the new sense
  W.toggle(false)
  client.run(0.1)
  client.slash("dungeon turn")
  client.run(0.1)
  W.toggle(true)
  client.run(0.1)
  W.setZone("d16554")           -- a window opened again starts at the character's zone
  client.run(0.1)
  ok(map:Art() and map:Art().sense == -1, "/candle dungeon turn with the window closed: the dungeon shown after it has the new sense")
  client.slash("dungeon turn")
  client.run(0.1)
  ok(D.TURN_SENSE == 1 and map:Art().sense == 1, "... and back to the shipped sense for the rest of this test")
end

-- 2c. white blocks (2026-11-27): the pieces under the mouse are named, the top one can be taken off the map, it
-- stays off after /reload's saved table, and it comes back. City of Dalaran: 381 pieces.
do
  -- the logic: a point, the pieces over it, topmost first; a turned piece is found turned
  local artT = { w = 100, h = 100, pieces = {
    { file = 1, x = 50, y = 50, w = 100, h = 100, level = 0, ground = true },
    { file = 2, x = 50, y = 50, w = 20, h = 10, level = 3 },
    { file = 3, x = 55, y = 50, w = 20, h = 10, level = 7 },
    { file = 4, x = 52, y = 50, w = 20, h = 10, level = 3 },
    { file = 5, x = 20, y = 20, w = 20, h = 2, level = 9, rot = math.pi / 4 } } }
  local at = D.piecesAt(artT, 50, 50)
  ok(#at == 4 and at[1].file == 3 and at[2].file == 4 and at[3].file == 2 and at[4].file == 1 and at[4].ground == true,
    "piecesAt: the pieces over a point, the higher layer first, then the later in the list, the ground last")
  ok(#D.piecesAt(artT, 50, 58) == 1 and #D.piecesAt(artT, 200, 200) == 0, "piecesAt: beside the rooms only the ground; outside the box nothing")
  ok(D.piecesAt(artT, 25, 25)[1].file == 5 and D.piecesAt(artT, 27, 20)[1].file ~= 5,
    "piecesAt: a piece turned by an angle is found along its turned length, not along its unturned one")
  ok(#D.piecesAt(nil, 1, 1) == 0 and #D.piecesAt(artT, nil, 1) == 0 and #D.piecesAt({}, 1, 1) == 0, "piecesAt: nonsense in, nothing out")

  W.setZone("d16544")
  client.run(0.1)
  local art0 = map:Art()
  local n0 = art0 and #art0.pieces or 0
  ok(art0 and art0.art == "t2959" and n0 > 300 and art0.hidden == 0, "City of Dalaran shown: " .. n0 .. " pieces, none hidden")
  -- an indoor piece whose file stands in one place, and the mouse on its centre
  local uses = {}
  for _, p in ipairs(art0.pieces) do uses[p.file] = (uses[p.file] or 0) + 1 end
  local target
  for _, p in ipairs(art0.pieces) do
    if not p.ground and uses[p.file] == 1 and D.piecesAt(art0, p.x, p.y)[1].file == p.file then target = target or p end
  end
  ok(target ~= nil, "Dalaran has an indoor piece that is the top one at its own centre")
  local keepCursor = rawget(map, "CursorAt")
  local cur = { target.x / art0.w, target.y / art0.h }
  map.CursorAt = function() return cur[1], cur[2], 1 end
  client.chat = client.chat or {}
  local function lastSaid(text)
    local found
    for _, line in ipairs(client.chat) do if line:find(text, 1, true) then found = line end end
    return found
  end
  client.slash("dungeon piece")
  local line = lastSaid("under the mouse on City of Dalaran")
  ok(line and line:find("top first: " .. target.file .. " (", 1, true) and line:find("(ground)", 1, true),
    "/candle dungeon piece: names the top piece first and the ground under it (" .. tostring(line) .. ")")
  ok(#map:Art().pieces == n0, "/candle dungeon piece only reads: nothing hidden")
  local mapsBefore = W.counts().map
  client.slash("dungeon hide")
  client.run(0.1)
  local art1 = map:Art()
  local still = false
  for _, p in ipairs(art1.pieces) do if p.file == target.file then still = true end end
  ok(#art1.pieces == n0 - 1 and art1.hidden == 1 and not still and W.counts().map == mapsBefore + 1,
    "/candle dungeon hide: the top piece under the mouse is off the map, and the map was drawn again once")
  ok(map.pools.room.used == n0 - 1 and map.model.roomsBad == 0 and map.empty.shown ~= true, "... one picture fewer on screen, no empty text")
  ok(D.pieceHidden(target.file) and KoboldsCandleDB.settings.dungeonHide[target.file] == true
    and lastSaid("piece " .. target.file .. " is hidden") ~= nil, "... saved with the settings, and said in chat")
  ok(D.mapLine and (function() local okL = pcall(D.mapLine) return okL end)(), "the status line still answers")
  -- a file used in several places goes everywhere
  local many
  for f, n in pairs(uses) do if n > 1 and f ~= target.file and (not many or f < many) then many = f end end
  client.slash("dungeon hide " .. many)
  client.run(0.1)
  ok(#map:Art().pieces == n0 - 1 - uses[many], "/candle dungeon hide <number>: every place of that file (" .. uses[many] .. ") is off the map")
  eq(table.concat(D.piecesHiddenList(), ","), table.concat((function() local t = { target.file, many } table.sort(t) return t end)(), ","),
    "the list of hidden pieces is those two")
  client.slash("dungeon show " .. many)
  client.run(0.1)
  ok(#map:Art().pieces == n0 - 1, "/candle dungeon show <number>: that file is back")
  -- another dungeon is untouched; nonsense hides nothing
  client.slash("dungeon hide nonsense")
  ok(#D.piecesHiddenList() == 1, "/candle dungeon hide nonsense: nothing hidden")
  W.setZone("d16919")
  client.run(0.1)
  ok(map:Art() and #map:Art().pieces == 45 and map:Art().hidden == 0, "The Hall of Thanes is whole while a Dalaran piece is hidden")
  cur[1], cur[2] = nil, nil
  client.slash("dungeon hide")
  ok(#D.piecesHiddenList() == 1 and lastSaid("nothing hidden: the mouse is not over the map") ~= nil,
    "/candle dungeon hide with the mouse off the map: nothing hidden, and it says why")
  W.setZone("d16544")
  client.run(0.1)
  ok(#map:Art().pieces == n0 - 1, "Dalaran picked again: its piece is still hidden")
  client.slash("dungeon show all")
  client.run(0.1)
  ok(#map:Art().pieces == n0 and map:Art().hidden == 0 and #D.piecesHiddenList() == 0, "/candle dungeon show all: every piece is back, on screen too")
  -- the list for everyone
  D.PIECE_HIDE[target.file] = true
  W.redrawMap()
  client.run(0.1)
  ok(#map:Art().pieces == n0 - 1, "a file number in Dungeon.PIECE_HIDE is left out for everyone")
  D.PIECE_HIDE[target.file] = nil
  W.redrawMap()
  client.run(0.1)
  ok(#map:Art().pieces == n0 and next(D.PIECE_HIDE) == nil, "Dungeon.PIECE_HIDE ships empty: no piece is hidden unless seen white in game")
  map.CursorAt = keepCursor
end

-- 3. no "you are here" on a piece map: the window's own marker and coordinates stay off it
W.setZone("d16919")
client.run(0.1)
local ctxArt = W.artShown()
ok(ctxArt and ctxArt.art == "t3065" and (tonumber(ctxArt.floors) or 1) == 1, "The Hall of Thanes shown: one floor, no floor to pick")
eq(D.artCaption(ctxArt), D.noMapCaption(), "outside the dungeon: no \"you are inside\" caption on its map")

-- 4. an original dungeon is as before (the game's own map tiles, by path), and a plain zone too
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
D.artForget()
W.setZone("m291")
client.run(0.1)
ok(map:Art() and map:Art().art == "deadmines" and map:Art().pieces == nil and (map.pools.room == nil or map.pools.room.used == 0),
  "The Deadmines picked after it: the game's own twelve tiles, no pieces left")

-- 5. inside one: its map, with the caption that the game gives no position
W.toggle(false)
client.run(0.1)
rawset(_G, "IsInInstance", function() return true, "party" end)
rawset(_G, "GetInstanceInfo", function() return "The Hall of Thanes", "party", 1, "Normal", 5, 0, false, 3065, 5, nil end)
rawset(_G, "GetRealZoneText", function() return "The Hall of Thanes" end)
S.map, S.pos, S.zoneText, S.subZoneText = nil, nil, "The Hall of Thanes", ""
client.fire("ZONE_CHANGED_NEW_AREA")
client.run(1)
W.toggle(true)
client.run(0.2)
local inside = map:Art()
ok(inside and inside.art == "t3065" and #inside.pieces == 45, "opened inside The Hall of Thanes: its piece map")
eq(D.artCaption(inside), "You are inside The Hall of Thanes.\nThe game gives no position here.", "inside: the caption says the game gives no position")
ok(st.zone == "d16919", "inside: the list is on its zone (" .. tostring(st.zone) .. ")")
rawset(_G, "IsInInstance", function() return false, "none" end)
client.fire("ZONE_CHANGED_NEW_AREA")
client.run(1)

-- 6. a player without KoboldDB_Maps: a new dungeon is the empty state with the old words
local keep = DB.dungeonTiles
DB.dungeonTiles = function() return nil end
W.setZone("m1411")
client.run(0.1)
W.setZone("d16919")
client.run(0.1)
ok(map:Art() == nil and map.model.kind == "empty" and map.model.why:find("No map for The Hall of Thanes.", 1, true) == 1,
  "without KoboldDB_Maps: \"No map for The Hall of Thanes.\" as before (" .. tostring(map.model.why) .. ")")
DB.dungeonTiles = keep

-- 7. nothing raised on the way
local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("pieces_mock")
