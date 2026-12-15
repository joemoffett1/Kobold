-- A player who has NOT installed the optional data folder KoboldDB_Maps (ticket P2-030; review 2026-11-24: the other
-- tests fake the missing folder by blanking one function; this one really leaves the folder out, through the switch
-- kdb.noMaps). The whole addon is loaded in .toc order on the shared stand-in client with KoboldDB and
-- KoboldDB_Quests only: every file loads, the new dungeons are still lines of the zone list, picking one shows the
-- old words and no map, an original dungeon and a plain zone are as ever, the dungeon commands answer, nothing raises.
--   luajit tests/lua/nomaps_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

-- the data without its map part, loaded before the addon asks for its dependencies
client.kdb.noMaps = true
local okData, whyData = client.kdb.load(true)
if not ok(okData, "KoboldDB and KoboldDB_Quests load without KoboldDB_Maps: " .. tostring(whyData)) then
  t.done("nomaps_mock")
  return
end
ok(type(_G.KoboldDB) == "table" and _G.KoboldDB.dungeonTiles == nil and _G.KoboldDB.QUARTER_COORDS == nil,
  "the data has no map part: no dungeonTiles, no quarter turns")

local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order without the folder: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, D, DB, M = NS.Window, NS.Dungeon, NS.DB, NS.Model

ok(type(DB.dungeonTiles) == "function" and DB.dungeonTiles(3065) == nil and DB.dungeonTiles("d16919") == nil
  and DB.QUARTER_COORDS == nil, "DB.dungeonTiles answers nil for a new dungeon; no quarter turns")
ok(D.piecesFor("d16919") == nil and D.artFor("d16919") == nil and D.piecesWhy("d16919") == nil and D.artMap("t3065") == nil,
  "Dungeon: no pieces, no art, no reason of its own, no map for The Hall of Thanes")

-- still a line of the zone list under Dungeons
local rows = M.zoneList({ side = "H", mapInfo = function() return nil end }, { counts = false, ranges = false })
local row
for _, r in ipairs(rows) do if r.key == "d16919" then row = r end end
ok(row and row.name == "The Hall of Thanes" and row.group == "Dungeons", "The Hall of Thanes is still a line under Dungeons")

-- picking it: the empty state with the old words
W.toggle(true)
client.run(0.1)
ok(W.frame() ~= nil and W.frame():IsShown() == true, "the window opens")
local map = W.built().map
W.setZone("d16919")
client.run(0.1)
local _, key = map:Current()
ok(map:Art() == nil and key == "d16919" and map.model.kind == "empty"
  and map.model.why:find("No map for The Hall of Thanes.", 1, true) == 1,
  "The Hall of Thanes picked: \"No map for The Hall of Thanes.\" as before the ticket (" .. tostring(map.model.why) .. ")")
ok(map.empty.shown == true and (map.pools.room == nil or map.pools.room.used == 0), "the words are shown, no piece drawn")
ok(W.artShown() == nil, "the window shows no art map")
-- the boss list (P2-050) needs the same folder: without it no reader, no list, nothing drawn
ok(_G.KoboldDB.dungeonBosses == nil and type(DB.dungeonBosses) == "function" and DB.dungeonBosses(3065) == nil
  and DB.dungeonBosses("m213") == nil, "DB.dungeonBosses answers nil without the folder")
ok(D.bossesFor("d16919") == nil and D.bossList("d16919") == nil and D.bossList("m213") == nil and D.bossList(389) == nil,
  "Dungeon: no boss list for The Hall of Thanes or Ragefire Chasm")
ok(W.view.bosses == nil and W.built().bossBox == nil and W.view.bossError == nil,
  "The Hall of Thanes picked: no boss list is drawn, no box was even made")
-- the boss marks (P2-051) need it too: no reader, no mark, no row in the Marks menu
ok(_G.KoboldDB.dungeonBossSpots == nil and DB.dungeonBossSpots(3065) == nil and D.bossMarks("d16919") == nil
  and D.bossView == nil and NS.WorldMap.hasBossMarks() == false,
  "no boss mark and no \"Dungeon bosses\" switch without the folder")

-- a plain zone and an original dungeon are as ever
W.setZone("m1411")
client.run(0.1)
ok(map:Art() == nil and map.model.kind == "map", "Durotar picked after it: its own map")
rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
rawset(_G, "GetFileIDFromPath", function() return 449591 end)
D.artForget()
W.setZone("m291")
client.run(0.1)
ok(map:Art() and map:Art().art == "deadmines" and map:Art().pieces == nil, "The Deadmines picked: the game's own twelve tiles")
ok(W.view.bosses == nil and W.built().bossBox == nil, "... and no boss list beside them")

-- inside a new dungeon: no map of it, said why, nothing raised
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
ok(map:Art() == nil or map:Art().pieces == nil, "opened inside The Hall of Thanes: no piece map")
ok(D.artHere() == nil and tostring(D.artWhy):find("has no map tiles", 1, true) ~= nil, "... and the status says it has no map tiles (" .. tostring(D.artWhy) .. ")")

-- the commands answer and the turn command redraws nothing that is not there
client.chat = {}
client.slash("dungeon turn")
client.slash("dungeon turn")
client.slash("dungeon")
client.run(0.1)
ok(D.TURN_SENSE == 1 and #client.chat > 0, "/candle dungeon turn and the usage answer without the folder (dungeon status went with M1-055)")

-- ---- the detailed map (P2-031) without the folder: the map is exactly the map it was -------------------------------
do
  ok(DB.ground == nil and DB.caves == nil and DB.caveMaps == nil, "DB has no ground, cave or cave map reader without the folder")
  ok(type(NS.Terrain) == "table", "Terrain.lua still loads (it is logic only)")
  ok(NS.WorldMap.hasTerrain() == false, "the detailed map says it has no data")
  rawset(_G, "IsInInstance", function() return false, "none" end)
  W.toggle(false)
  client.run(0.1)
  W.toggle(true)
  client.run(0.1)
  W.setZone("m1411")
  client.run(0.2)
  ok(map.model.kind == "map" and map.model.terrain == nil and map:TerrainState() == nil, "Durotar's map has no detailed ground")
  ok(map:maxZoom() == 4 and map:detailOn() == false, "its deepest zoom is 4x")
  local steps = {}
  for _ = 1, 30 do
    local z0 = map.zoom
    map:ZoomAt(0.5, 0.5, 1)
    if map.zoom == z0 then break end
    steps[#steps + 1] = map.zoom
  end
  ok(table.concat(steps, " ") == "1.25 1.6 2 2.5 3.2 4", "the wheel's steps are today's six, ending at 4x (" .. table.concat(steps, " ") .. ")")
  map:SetView(64, 0.5, 0.5, "zoom")
  ok(map.zoom == 4, "no call zooms past 4x")
  ok((map.pools.tile and map.pools.tile.used or 0) == 12, "the twelve painted tiles are drawn at 4x")
  local made = 0
  for _, kind in ipairs({ "ground", "cave", "painted", "dims" }) do for _ in pairs(map.terr[kind]) do made = made + 1 end end
  ok(made == 0 and map.terr.on == false and (map.terr.syncs or 0) == 0, "not one detail texture was ever made, nothing was worked out")
  ok(map.filler.scripts.OnUpdate == nil, "nothing runs per frame for the detail")
  map:SetView(4, 0.6, 0.5, "pan")
  ok((map.terr.syncs or 0) == 0, "a pan works nothing out")
  -- the Marks menu has no row for it
  W.marksMenu(true)
  local menu = W.built().marksMenu
  local rows = 0
  for _, it in ipairs(menu.items) do if tostring(it.key):find("terrain", 1, true) then rows = rows + 1 end end
  local peopleRows = (type(NS.People) == "table" and type(NS.People.LAYERS) == "table") and (1 + #NS.People.LAYERS) or 0
  ok(rows == 0 and #menu.items == #NS.Marks.LAYERS + 2 + peopleRows, "the Marks menu is today's (with Neighbouring zones): no \"Detailed terrain\", no \"Caves\"")
  W.marksMenu(false)
  client.chat = {}
  client.slash("terrain")
  client.slash("terrain caves on")
  ok(table.concat(client.chat, "\n"):find("KoboldDB_Maps, which is not installed", 1, true) ~= nil, "/candle terrain says the folder is not installed")
  ok(NS.WorldMap.terrain("caves") == false, "... and switches nothing")
  map:ResetView("reset")
end

local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("nomaps_mock")
