-- Dungeon.lua (wave B, DUNGEON): NS.Dungeon.here(), NS.Dungeon.area(), the caption layer, the dungeon map (the probe,
-- /candle dungeon [status | watch | art], was removed by M1-055).
-- Every answer below is a STAND-IN shaped like Blizzard's documented returns; none is a Forever value.
--   luajit tests/lua/dungeon_mock.lua KoboldsCandle
local dir = arg[1] or "KoboldsCandle"
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()

-- the .toc's files, in order
local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

-- The instance: The Deadmines (map 291, made-up group 5 with a second floor 292), entered from Westfall (1436).
local function dress(S)
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  S.maps[1436] = { name = "Westfall", mapType = 3, parent = 1415 }
  S.maps[291] = { name = "The Deadmines", mapType = 4, parent = 1436 }
  S.maps[292] = { name = "Ironclad Cove", mapType = 4, parent = 1436 }
  S.groups = { [291] = 5, [292] = 5 }
  S.groupMembers = { [5] = { { mapID = 292, relativeHeightIndex = 2, name = "Ironclad Cove" },
                             { mapID = 291, relativeHeightIndex = 1, name = "The Deadmines" } } }
  S.inInst, S.instType = false, "none"
  S.facing, S.speed = 1.5708, 7
  S.miniText = "Razor Hill"
  S.noArt = {}
  return S
end

local function stand(S)
  local G = _G
  G.IsInInstance = function() return S.inInst, S.instType end
  G.GetInstanceInfo = function()
    if S.instRaises then error("GetInstanceInfo: raised for the test") end
    if not S.inInst then return S.zoneText, "none", 0, "", 5, 0, false, 1, 0, nil end
    return S.instName or "The Deadmines", S.instType, 1, "Normal", 5, 0, false, S.instID or 36, 5, nil
  end
  G.UnitPosition = function(u) if u == "player" and S.unitPos then return S.unitPos[2], S.unitPos[1], 0, 36 end end
  G.GetPlayerFacing = function() return S.facing end
  G.GetUnitSpeed = function(u) if u == "player" then return S.speed, 7, 7, 4.72 end end
  G.GetMinimapZoneText = function() return S.miniText end
  G.GetRealZoneText = function() return S.zoneText end
  G.CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
  local CM = G.C_Map
  CM.GetMapGroupID = function(id) return S.groups and S.groups[id] or nil end
  CM.GetMapGroupMembersInfo = function(g)
    local out = {}
    for i, m in ipairs(S.groupMembers and S.groupMembers[g] or {}) do out[i] = m end
    return out
  end
  local tex = CM.GetMapArtLayerTextures
  CM.GetMapArtLayerTextures = function(id, layer) if S.noArt[id] then return {} end return tex(id, layer) end
  CM.GetWorldPosFromMapPos = function(id, v) if id == 291 and v then return 36, { x = 1200.5, y = -300.25 } end end
  -- the world vector the stand-in understands: x = UnitPosition's FIRST value, y = its second (made up: which order
  -- Forever wants is what the probe is to find out); the other order lands outside the map
  CM.GetMapPosFromWorldPos = function(cont, v, map)
    if not (v and S.unitPos) then return nil end
    local a, b = S.unitPos[2], S.unitPos[1]          -- UnitPosition's first and second values
    if v.x == a and v.y == b then return map or 291, { x = 0.41, y = 0.62 } end
    return map or 291, { x = 3.2, y = -1.1 }
  end
  client.events.ZONE_CHANGED_INDOORS = true
end

local S = dress(client.defaultState())
client.install(S)
stand(S)
local okLoad, errLoad = pcall(client.load, dir, files)
t.ok(okLoad, "every .toc file loads: " .. tostring(errLoad))
client.login()
local NS = _G.KoboldsCandleNS
local D = NS.Dungeon
t.ok(type(D) == "table" and type(D.here) == "function" and type(D.area) == "function", "NS.Dungeon.here / area exist")

-- the window's layers: MAPWIN's contract, absent in this copy (registered with it when it is there)
local W = NS.Window
if type(W.mapLayer) == "function" then
  t.ok(D.registered == true, "the layer is registered with the window's mapLayer")
else
  t.ok(D.registered == false, "no NS.Window.mapLayer: nothing registered, no error")
  local got
  W.mapLayer = function(def) got = def end
  t.ok(D.register() == true and got == D.layer and got.key == "dungeon", "a stand-in mapLayer: the layer registers once")
  t.ok(type(got.build) == "function" and type(got.place) == "function" and type(got.hide) == "function"
    and type(got.level) == "number", "the layer has key, level, build, place, hide")
  W.mapLayer = nil
end

local function said(text) return client.said(text) ~= nil end

---------------------------------------------------------------------------------------------------------------
-- outside an instance
---------------------------------------------------------------------------------------------------------------
t.ok(D.here() == nil, "outside: here() is nil")
t.ok(D.area() == nil, "outside: area() is nil")
-- the probe (/candle dungeon, status, watch, art) was removed by M1-055: nothing is saved, the words give the usage
client.chat = {}
client.slash("dungeon")
t.ok(_G.KoboldsCandleDB.collect.survey == nil, "/candle dungeon saves nothing (M1-055)")
t.ok(D.look == nil and D.watch == nil and D.statusLines == nil, "the probe's functions are gone (M1-055)")
t.ok(said("dungeon: /candle dungeon turn"), "/candle dungeon alone gives the usage")

---------------------------------------------------------------------------------------------------------------
-- inside: a map with art, two floors, no position
---------------------------------------------------------------------------------------------------------------
S.inInst, S.instType, S.map, S.pos = true, "party", 291, nil
S.zoneText, S.subZoneText, S.miniText = "The Deadmines", "Mast Room", "Mast Room"
client.fire("ZONE_CHANGED_NEW_AREA")
local h = D.here()
t.ok(type(h) == "table" and h.map == 291 and h.name == "The Deadmines", "inside: here() names map 291, The Deadmines")
t.ok(h and #h.floors == 2 and h.floors[1].map == 291 and h.floors[2].map == 292 and h.floor == 1,
  "here(): two floors sorted by height, the character on the first")
t.ok(h and h.floors[2].name == "Ironclad Cove" and h.floors[2].art == true, "a floor carries its name and whether it has art")
t.ok(h and h.kind == "party" and h.instanceID == 36, "here(): the instance's type and id from GetInstanceInfo")
local n0 = D.computed
for _ = 1, 100 do D.here() end
t.eq(D.computed, n0, "here() asked 100 times in one moment: worked out once (cached)")
client.fire("ZONE_CHANGED")
D.here()
t.eq(D.computed, n0 + 1, "a zone event marks it stale: worked out again once")
client.tick(D.MAX_AGE + 0.5)
D.here()
t.eq(D.computed, n0 + 2, "after MAX_AGE seconds it is worked out again when asked")
client.run(1)
t.eq(D.computed, n0 + 2, "a second of frames with nobody asking: no work")

-- area
t.eq(D.area(), "Mast Room", "area(): the sub-zone text")
S.subZoneText = ""
S.miniText = "Goblin Foundry"
t.eq(D.area(), "Goblin Foundry", "area(): the minimap's zone text when the sub-zone text is empty")
S.subZoneText, S.miniText = "The Deadmines", "The Deadmines"
t.ok(D.area() == nil, "area(): nil when the only name is the instance's own")
S.subZoneText, S.miniText = "Mast Room", "Mast Room"

-- the caption
t.eq(D.caption({ mapID = 291, shown = true }), "You are in: Mast Room", "caption: no position answers, the area is named")
t.ok(D.caption({ mapID = 291, shown = false }) == nil, "caption: nothing while the map shows nothing")
t.ok(D.caption({ mapID = 1411, shown = true }) == nil, "caption: nothing on a map that is not this instance's")
t.ok(D.caption(nil) == nil and D.caption({ shown = true }) == nil, "caption: nothing without a map id")
t.eq(D.caption({ mapID = 292, shown = true }), "You are on another floor: The Deadmines (Mast Room)",
  "caption: another floor of the group shown")
S.subZoneText, S.miniText = "", ""
t.ok(D.caption({ mapID = 291, shown = true }) == nil, "caption: nothing when the game names no area (no guess)")
S.subZoneText, S.miniText = "Mast Room", "Mast Room"
S.pos = { 0.41, 0.62 }
t.ok(D.caption({ mapID = 291, shown = true }) == nil, "caption: nothing once a position answers (the window's marker shows it)")
S.pos = nil

-- the layer on a frame of ours
local holder = CreateFrame("Frame", nil, UIParent)
D.layer.build(holder)
D.layer.build(holder)    -- twice: built once
D.layer.place(holder, { mapID = 291, shown = true, w = 600, h = 400, zoom = 1, toPixel = function(x, y) return x * 600, y * 400 end })
t.eq(D.shown, "You are in: Mast Room", "place(): the caption is set")
local P = D.partsOf(holder)
local fs = P and P.text
t.ok(fs and fs.parent == holder and fs.text == "You are in: Mast Room" and fs.shown == true,
  "place(): the text of ours on the holder says it and is shown")
t.ok(P and P.bg and P.bg.shown == true, "and its backing is shown")
t.ok(fs and fs.point and fs.point[1] == "TOP" and fs.point[2] == holder, "the caption hangs from the holder's top (no width estimate)")
D.layer.place(holder, { mapID = 1411, shown = true })
t.ok(fs and fs.shown == false and D.shown == nil, "place() on another map hides it")
D.layer.place(holder, { mapID = 291, shown = true })
D.layer.hide(holder)
t.ok(fs and fs.shown == false, "hide() hides it")
D.layer.place(CreateFrame("Frame"), { mapID = 291, shown = true })   -- a holder never built: nothing, no error
t.ok(true, "place() on a holder never built does nothing")
-- THE ONE WINDOW (the owner, in game, 2026-12-14: nothing of ours lies on the map): with the hub's layout applied the
-- caption is not drawn on the map; Dungeon.shown still says it, and the strip under the map reads it from there
do
  t.ok(D.hubShown() == false, "hubShown(): false while no window applies the hub's layout")
  local realHub = D.hubShown
  D.hubShown = function() return true end
  D.layer.place(holder, { mapID = 291, shown = true, w = 600, h = 400 })
  t.ok(fs and fs.shown == false and P.bg.shown == false, "the hub's layout applied: neither the caption nor its backing is drawn on the map")
  t.eq(D.shown, "You are in: Mast Room", "... and Dungeon.shown still says it (the strip under the map says it)")
  t.ok(D.captionOnMap == false, "... captionOnMap says where it is not")
  D.hubShown = realHub
  D.layer.place(holder, { mapID = 291, shown = true, w = 600, h = 400 })
  t.ok(fs and fs.shown == true and P.bg.shown == true and D.captionOnMap == true, "the hub off again: on the map as before")
  D.layer.hide(holder)
end

-- a floor change with no zone event is followed
S.subZoneText, S.miniText = "Ironclad Cove", "Ironclad Cove"
S.map = 292
client.tick(D.MAX_AGE + 0.5)
local h2 = D.here()
t.ok(h2 and h2.map == 292 and h2.floor == 2, "here() follows the floor: map 292, floor 2")
t.eq(D.caption({ mapID = 291, shown = true }), "You are on another floor: Ironclad Cove",
  "caption on the floor below: the floor's name (an area named as the floor is not repeated)")
S.map = 291
client.fire("ZONE_CHANGED")
D.here()
-- one change callback
local changes = 0
D.onChange(function() changes = changes + 1 end)
S.map = 292 client.fire("ZONE_CHANGED") D.here()
S.map = 291 client.fire("ZONE_CHANGED") D.here() D.here()
t.eq(changes, 2, "onChange: once per map change, not per question")

-- a map without art
S.noArt[291] = true
client.fire("ZONE_CHANGED")
t.ok(D.here() == nil, "no art for the instance map: here() is nil")
-- in a dungeon the game has no map for (seen in game 2026-11-20, Ruins of Lordaeron): the map shown is not where the
-- character is, and the caption says so, on whatever map shows
do
  local keepName, keepType = S.instName, S.instType
  S.instName = "Ruins of Lordaeron"
  t.eq(D.caption({ mapID = 1458, shown = true }),
    "You are inside Ruins of Lordaeron, a dungeon.\nThe game has no map of it: this map is not where you are.",
    "no map for the dungeon: the caption says where the character is and that this map is not it")
  t.ok(D.caption({ mapID = 1458, shown = false }) == nil, "no map for the dungeon: nothing while the map shows nothing")
  S.instType = "raid"
  t.ok(tostring(D.caption({ mapID = 1458, shown = true })):find("Ruins of Lordaeron, a raid.", 1, true) ~= nil, "a raid is called a raid")
  S.instType = "pvp"
  t.ok(D.caption({ mapID = 1458, shown = true }) == nil, "a battleground: no caption (the client has its map)")
  S.instType = "party"
  S.instName = ""
  t.ok(tostring(D.caption({ mapID = 1458, shown = true })):find("You are inside a dungeon.", 1, true) ~= nil, "no name from the client: still said")
  S.instName, S.instType = keepName, keepType
  local was = S.inInst
  S.inInst = false
  t.ok(D.noMapCaption() == nil, "outside an instance: no such caption")
  S.inInst = was
end
S.noArt[291] = nil

-- missing calls
client.without("C_Map.GetMapGroupID")
client.without("GetPlayerFacing")
client.without("GetMinimapZoneText")
client.fire("ZONE_CHANGED")
h = D.here()
t.ok(h and #h.floors == 1 and h.floor == 1 and h.floors[1].map == 291, "no GetMapGroupID: one floor, the map itself")
S.instRaises = true
client.fire("ZONE_CHANGED")
local okR = pcall(D.here)
t.ok(okR, "a call that raises: here() does not raise")
S.instRaises = nil
client.without("IsInInstance")
client.without("GetInstanceInfo")
client.fire("ZONE_CHANGED")
t.ok(D.inInstance() == nil and D.here() == nil and D.area() == nil, "no instance calls: not known, here() nil")
client.chat = {}
for _, w in ipairs({ "", "status", "watch on", "art", "nonsense" }) do client.slash("dungeon " .. w) end
t.ok(said("dungeon: /candle dungeon turn, dungeon piece, dungeon hide"), "an unknown word (status, watch, art: removed by M1-055) gives the usage")
t.ok(_G.KoboldsCandleDB.collect.survey == nil, "and nothing is saved")

-- the dungeon art paths: what the client says about its own dungeon map tiles
do
  t.eq(D.artPath(D.artFind("deadmines"), 2, 12), "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_12", "art: a floor's tile path")
  t.eq(D.artPath(D.artFind("ruins"), 1, 3), "Interface\\WorldMap\\RuinsofAhnQiraj\\RuinsofAhnQiraj3", "art: a plain folder's tile path")
  t.ok(D.artFind("dead") == D.artFind("deadmines") and D.artFind("scarletmon").key == "monastery" and D.artFind("nope") == nil,
    "art: a dungeon is found by its key, a start of it, or a part of its folder")
  local floors = 0
  for _, a in ipairs(D.ART) do floors = floors + #a.floors end
  -- no test call at all
  _G.C_UIFileAsset, _G.GetFileIDFromPath = nil, nil
  local t0 = D.artTest("x")
  t.ok(t0.asset == "missing" and t0.byPath == "missing" and t0.known == false, "art: no file test on the client: missing, not known")
  -- the client knows every tile but Zul'Farrak's; an unknown path gives nil from one call and a negative id from the other
  _G.C_UIFileAsset = { GetFileID = function(p) if p:find("ZulFarrak", 1, true) then return nil end return 449591 end }
  _G.GetFileIDFromPath = function(p) if p:find("ZulFarrak", 1, true) then return -7 end return 449591 end
  local tz = D.artTest(D.artPath(D.artFind("zulfarrak"), 1, 1))
  t.ok(tz.asset == "nil" and tz.byPath == -7 and tz.known == false, "art: nil and a negative id are not a known file")
  t.ok(floors > 0, "art: the list has floors")
  -- a call that raises is said, not raised
  _G.C_UIFileAsset.GetFileID = function() error("no") end
  t.ok(D.artTest("x").asset == "raised", "art: a raising test is recorded as raised")
  _G.C_UIFileAsset.GetFileID = function() return 449591 end
  t.ok(D.artFrame == nil, "the art probe's frame (/candle dungeon art show) is gone (M1-055)")
end

-- The art in the window (2026-11-20): which dungeon (instance id), Candle's zones for it, the tiles of a floor, the
-- caption on an art map, the status line. The file tests are stand-ins (every tile known but Zul'Farrak's).
do
  stand(S)                                 -- the instance calls again (the missing-calls part above took them away)
  _G.C_UIFileAsset = { GetFileID = function(p) if p:find("ZulFarrak", 1, true) then return nil end return 449591 end }
  _G.GetFileIDFromPath = function(p) if p:find("ZulFarrak", 1, true) then return -7 end return 449591 end
  local DB = NS.DB
  -- 1. the instance ids against the client's own Map table (kobold-db, read only), the zone keys against the data
  local csvPath = client.kdb.dir .. "/sources/dbc/Map.csv"
  local fh = io.open(csvPath, "r")
  if fh then
    local rows = {}
    local function split(line)
      local out, i, n = {}, 1, #line
      while i <= n + 1 do
        if line:sub(i, i) == '"' then
          local j, buf = i + 1, {}
          while j <= n do
            local c = line:sub(j, j)
            if c == '"' and line:sub(j + 1, j + 1) == '"' then buf[#buf + 1] = '"' j = j + 2
            elseif c == '"' then break
            else buf[#buf + 1] = c j = j + 1 end
          end
          out[#out + 1] = table.concat(buf)
          i = j + 2
        else
          local j = line:find(",", i, true) or (n + 1)
          out[#out + 1] = line:sub(i, j - 1)
          i = j + 1
        end
      end
      return out
    end
    local head
    for line in fh:lines() do
      line = line:gsub("\r", "")
      local f = split(line)
      if not head then head = {} for i, h in ipairs(f) do head[h] = i end
      elseif tonumber(f[head.ID]) then          -- (a description may run over several lines: those are skipped)
        rows[tonumber(f[head.ID])] = { name = f[head.MapName_lang], kind = tonumber(f[head.InstanceType]) }
      end
    end
    fh:close()
    local CSV_NAME = { [34] = "Stormwind Stockade", [36] = "Deadmines" }   -- the client's own names for two of them
    local bad = {}
    local function checkId(a, id)
      local r = rows[id]
      local want = CSV_NAME[id] or a.name
      if not (r and r.name == want and (r.kind == 1 or r.kind == 2)) then
        bad[#bad + 1] = a.key .. " " .. tostring(id) .. " (" .. tostring(r and r.name) .. ", " .. tostring(r and r.kind) .. ")"
      end
    end
    for _, a in ipairs(D.ART) do
      checkId(a, a.id)
      for _, id in ipairs(a.ids or {}) do checkId(a, id) end
    end
    t.ok(#bad == 0, "art: every instance id is the client's Map row of that name, a dungeon or raid: " .. table.concat(bad, "; "))
    t.ok(D.ART_BY_ID[533] == D.ART_BY_ID[2921] and D.ART_BY_ID[533].key == "naxxramas", "art: the second Naxxramas (2921) draws the same art")
  else
    t.ok(true, "art: no Map.csv in " .. csvPath .. " (the instance ids are not checked here)")
  end
  local n = 0
  for _ in pairs(D.ART_BY_ID) do n = n + 1 end
  t.eq(n, 27, "art: 27 instance ids (26 dungeons and raids, Naxxramas twice)")
  local ZONE_NAME = { m320 = "Ahn'Qiraj" }   -- the data's name where it is not the art's
  local NO_ART = { d2257 = true, d16544 = true, d16611 = true, d16732 = true, d16919 = true, m1459 = true, m1460 = true, m1461 = true }
  -- the instances new in Forever (kobold-db seed/instances.txt, owner 2026-11-21): no map art for any of them
  for _, k in ipairs({ "d16842", "d16620", "d16554", "d16550", "d16667",                      -- legit
      "d17191", "d-2720", "d15475", "d16362", "d15828", "d15938", "d16114", "d16074", "d16295", -- unconfirmed
      "d15531", "d15532", "d15825", "d-2832", "d16236",                                         -- unconfirmed raids
      -- 2026-12-13: the two raids new in Forever that opened on 2026-12-12 got zone records in kobold-db (Hyjal Summit,
      -- The Barrow Deeps); no painted art and no map pieces for either (their boss lists show over "No map")
      "d16597", "d16871" }) do
    NO_ART[k] = true
  end
  local badZ, tied = {}, 0
  for _, a in ipairs(D.ART) do
    local most, mostKey = -1, nil
    for _, k in ipairs(a.zones or {}) do
      local z = DB.zone(k)
      local q = z and #(z.quests or {}) or -1
      if not (z and (z.kind == "dungeon" or z.kind == "raid") and (z.name == a.name or ZONE_NAME[k] == z.name)) then
        badZ[#badZ + 1] = a.key .. " " .. k .. " (" .. tostring(z and z.name) .. ")"
      end
      if q > most then most, mostKey = q, k end
      tied = tied + 1
    end
    if mostKey ~= a.zones[1] then badZ[#badZ + 1] = a.key .. ": the zone with the most quests is " .. tostring(mostKey) end
  end
  t.ok(#badZ == 0 and tied == 26, "art: every zone key is a dungeon / raid zone of that name in the data, the one with the quests first ("
    .. tied .. "): " .. table.concat(badZ, "; "))
  local loose = {}
  for _, k in ipairs(DB.zones()) do
    local z = DB.zone(k)
    if z and (z.kind == "dungeon" or z.kind == "raid") and not D.ART_BY_ZONE[k] and not NO_ART[k] then loose[#loose + 1] = k .. " " .. tostring(z.name) end
  end
  t.ok(#loose == 0, "art: every dungeon and raid zone of the data is tied to an art, or named as one without art: " .. table.concat(loose, "; "))

  -- 2. the art for a zone, the tiles of a floor
  D.artForget()
  local f0 = D.artAsked
  local a = D.artFor("m291")
  t.ok(a and a.key == "deadmines" and a.floors == 2 and a.zoneKey == "m291" and a.instanceID == 36, "artFor(m291): The Deadmines, 2 floors")
  D.artFor("m291") D.artFor("m291")
  t.eq(D.artAsked, f0 + 1, "artFor: a floor's file test is asked once a session")
  -- one zone record per instance since P2-040 (2026-11-22): the wings' keys are gone from the data and from the art
  local dm = D.artFor("m234")
  t.ok(dm and dm.key == "diremaul" and dm.zoneKey == "m234" and D.artFor("m235") == nil and D.artFor("d1477") == nil,
    "artFor: Dire Maul's one zone key; a wing's old key and the Sunken Temple's old second key have no art")
  local st = D.artFor("m220")
  t.ok(st and st.key == "temple" and st.zoneKey == "m220", "artFor: the Sunken Temple by its one key")
  t.ok(D.artFor("m1411") == nil and D.artFor(nil) == nil and D.artFor("m219") == nil,
    "artFor: nil for a zone with no art, nothing, or art the client does not know (Zul'Farrak here)")
  local m2 = D.artMap("deadmines", 2, "m291")
  t.ok(m2 and m2.art == "deadmines" and m2.floor == 2 and m2.floors == 2 and m2.file == 2 and m2.w == 1002 and m2.h == 668
    and #m2.tiles == 12 and m2.zoneKey == "m291", "artMap: floor 2 of 2, 1002 x 668, twelve tiles")
  t.eq(m2 and m2.tiles[1], "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_1", "artMap: tile 1 by path")
  t.eq(m2 and m2.tiles[12], "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_12", "artMap: tile 12 by path")
  t.eq(D.artMap("monastery", 3).tiles[5], "Interface\\WorldMap\\ScarletMonastery\\ScarletMonastery3_5", "artMap: Scarlet Monastery floor 3")
  t.eq(D.artMap("zulgurub", 1).tiles[7], "Interface\\WorldMap\\ZulGurub\\ZulGurub7", "artMap: a plain folder")
  t.ok(D.artMap("deadmines", 3) == nil and D.artMap("nowhere", 1) == nil and D.artMap("zulfarrak", 1) == nil,
    "artMap: nil for a floor it does not have, no such art, or tiles the client does not know")

  -- 3. inside: which dungeon by the instance id; here() first
  S.map, S.pos = nil, nil                  -- as on Forever (PLAN 7): no map inside
  S.inInst, S.instType, S.instID, S.instName = true, "party", 36, "Deadmines"
  client.fire("ZONE_CHANGED")
  t.ok(D.here() == nil, "inside, no map from the game: here() nil (as on Forever)")
  local h = D.artHere()
  t.ok(h and h.key == "deadmines" and h.floor == 1 and h.floors == 2 and h.inside == true and h.zoneKey == "m291" and h.instanceID == 36,
    "artHere: instance 36 is The Deadmines, floor 1 first, its zone m291")
  t.eq(D.caption({ shown = true, art = { art = "deadmines", floors = 2 } }),
    "You are inside The Deadmines.\nThe game gives no position here: pick the floor you are on.", "caption on its art: what is still true")
  t.eq(D.caption({ shown = true, art = { art = "monastery", floors = 4 } }), "You are inside The Deadmines, a dungeon.\nThis map is not where you are.",
    "caption on another dungeon's art: not where you are")
  t.eq(D.caption({ mapID = 1458, shown = true }), "You are inside The Deadmines, a dungeon.\nThis map is not where you are.",
    "caption on a zone's map inside an art dungeon: not where you are (no \"the game has no map\")")
  t.ok(D.mapLine():find("map in use: the client's own map tiles of The Deadmines (instance 36, 2 floors, Interface\\WorldMap\\TheDeadmines)", 1, true),
    "mapLine: which map is in use and why")
  S.instID = 389
  t.eq(D.caption({ shown = true, art = { art = "ragefire", floors = 1 } }), "You are inside Ragefire Chasm.\nThe game gives no position here.",
    "caption on a one-floor art: no floor to pick")
  S.instID = 2921
  t.ok(D.artHere() and D.artHere().key == "naxxramas", "artHere: instance 2921 is Naxxramas too")
  S.instID, S.instName = 209, "Zul'Farrak"
  t.ok(D.artHere() == nil and tostring(D.artWhy):find("does not know Zul'Farrak's tiles", 1, true), "artHere: art the client does not know: nil, said why")
  t.ok(D.mapLine():find("none of a dungeon: the client does not know Zul'Farrak's tiles", 1, true), "mapLine: none, why")
  -- an instance with no art: the caption as before. (This was Ruins of Lordaeron, 2999, seen in game 2026-11-20;
  -- since its ground pieces ship, P3-028-D2 of 2026-11-24, it has a map. A dungeon the data has an entry for but
  -- no piece is made up here: the data holds none like it today, and the words must stay for one that comes.)
  local realTiles = NS.DB.dungeonTiles
  NS.DB.dungeonTiles = function(id)
    if id == 2720 then return { map = 2720, zone = "d0", w = 0, h = 0, tiles = {}, ground = 0, groundPieces = 0, unchecked = 0 } end
    return realTiles and realTiles(id) or nil
  end
  S.instID, S.instName = 2720, "The Searing Basin"
  t.ok(D.artHere() == nil and tostring(D.artWhy):find("The Searing Basin (instance 2720): the data has no map pieces for it", 1, true), "artHere: no art for 2720")
  t.eq(D.caption({ mapID = 1458, shown = true }),
    "You are inside The Searing Basin, a dungeon.\nThe game has no map of it: this map is not where you are.", "no art: today's caption, word for word")
  t.eq(D.caption({ shown = true, art = { art = "deadmines", floors = 2 } }),
    "You are inside The Searing Basin, a dungeon.\nThe game has no map of it: this map is not where you are.", "no art, an art map picked: the same caption")
  t.ok(D.mapLine():find("map in use: none of a dungeon: The Searing Basin (instance 2720): the data has no map pieces for it; the window shows the last zone with a caption.", 1, true),
    "mapLine: no art, the last zone with a caption")
  NS.DB.dungeonTiles = realTiles
  -- outside: no caption on an art map
  S.inInst, S.instType = false, "none"
  t.ok(D.artHere() == nil and D.caption({ shown = true, art = { art = "deadmines", floors = 2 } }) == nil, "outside: no art here, no caption on a picked art")
  t.ok(D.mapLine():find("not in an instance.", 1, true), "mapLine outside: not in an instance")
  -- here() first when the game gives a map (a client other than Forever)
  S.inInst, S.instType, S.instID, S.instName, S.map = true, "party", 36, "Deadmines", 291
  client.fire("ZONE_CHANGED")
  t.ok(D.mapLine():find("map in use: the game's own map 291", 1, true), "mapLine: the game's own map first when here() answers")
  S.map = nil
  client.fire("ZONE_CHANGED")
  -- no file tests on the client: no art anywhere, no error
  _G.C_UIFileAsset, _G.GetFileIDFromPath = nil, nil
  t.ok(D.artFor("m291") == nil and D.artHere() == nil and D.artMap("deadmines", 1) == nil, "no file test calls: no art (the caption instead)")
  S.inInst, S.instType, S.instID, S.instName = false, "none", nil, nil
end

-- ===================================================================================================================
-- The dungeons new in Forever: a map from the minimap's own pieces (P2-030). The data is the real KoboldDB_Maps of
-- the workshop beside this repo; the client's answers (a texture taking a file number, turning) are STAND-INS.
-- ===================================================================================================================
do
  local DB = NS.DB
  local realCF = _G.CreateFrame
  -- a texture of the stand-in client: opt.refuse (SetTexture answers false), opt.raise, opt.noTurn (no SetRotation),
  -- opt.noCoord (no SetTexCoord)
  local function clientTextures(opt)
    opt = opt or {}
    _G.CreateFrame = function()
      return { Hide = function() end, CreateTexture = function()
        local tex = {}
        tex.SetTexture = function(_, f) if opt.raise then error("SetTexture: raised for the test") end
          tex.file = f if opt.refuse then return false end return true end
        if not opt.noCoord then tex.SetTexCoord = function() end end
        if not opt.noTurn then tex.SetRotation = function() end end
        return tex
      end }
    end
    D.piecesForget()
  end
  if not (type(DB) == "table" and type(DB.dungeonTiles) == "function" and DB.dungeonTiles(3065)) then
    t.ok(false, "pieces: the data folder KoboldDB_Maps is not beside this repo (kobold-db/KoboldDB_Maps): nothing checked")
  else
    clientTextures()
    local rec = D.piecesFor("d16919")
    t.ok(rec and rec == D.piecesFor(3065) and #rec.tiles == 45 and rec.map == 3065, "pieces: The Hall of Thanes by zone key and by instance id, 45 pieces")
    t.ok(D.piecesFor("m291") == nil and D.piecesFor(nil) == nil and D.piecesFor({}) == nil, "pieces: nil for a dungeon with the game's own map, nothing, nonsense")
    local a = D.artFor("d16919")
    t.ok(a and a.key == "t3065" and a.name == "The Hall of Thanes" and a.floors == 1 and a.zoneKey == "d16919"
      and a.instanceID == 3065 and a.pieces == 45, "pieces: artFor(d16919): the art key t3065, one floor, 45 pieces")
    local m = D.artMap("t3065", 1, "d16919")
    t.ok(m and m.art == "t3065" and m.floors == 1 and #m.tiles == 0 and #m.pieces == 45 and m.w == 640 and m.h == 735.2
      and m.zoneKey == "d16919" and m.name == "The Hall of Thanes", "pieces: artMap(t3065): 45 pieces in a box of 640 x 735.2 yards")
    local p1 = m and m.pieces[1]
    t.ok(p1 and type(p1.file) == "number" and #p1.coords == 8 and p1.rot == nil and p1.w > 0 and p1.level == 0,
      "pieces: a piece has its file number, eight texture numbers, no turn here, a draw level")
    t.ok(p1 and p1.coords == DB.QUARTER_COORDS[3], "pieces: The Hall of Thanes' pieces are three quarter turns (the data's)")
    local turned = 0
    for _, p in ipairs(m.pieces) do if p.rot then turned = turned + 1 end end
    t.eq(turned, 0, "pieces: no piece of The Hall of Thanes needs a turning call")
    -- Blackmaw Hold has pieces turned by an angle: radians, in the sense of Dungeon.TURN_SENSE
    local bh = D.artMap("t2974")
    local rot
    for _, p in ipairs(bh and bh.pieces or {}) do if p.rot then rot = rot or p.rot end end
    t.ok(bh and #bh.pieces == 74 and bh.zoneKey == "d16554" and rot and math.abs(rot) < math.pi / 4 + 1e-9,
      "pieces: Blackmaw Hold: 74 pieces (49 indoor, 25 ground), some turned by less than an eighth of a circle")
    -- the ground pieces (P3-028-D2, 2026-11-24): first in the list, flat, under everything, marked as ground
    local g1, i1 = bh.pieces[1], bh.pieces[26]
    t.ok(bh.ground == 25 and bh.unchecked == 25 and g1.ground == true and g1.rot == nil and g1.level == 0
      and g1.coords == DB.QUARTER_COORDS[0] and g1.w == 533.3 and bh.pieces[25].ground == true,
      "pieces: Blackmaw Hold's first 25 pieces are its ground: one square each, not turned, level 0")
    t.ok(i1.ground == nil and i1.level >= 1, "pieces: ... and its indoor pieces come after, above the ground")
    local rl = D.artMap("t2999")
    t.ok(rl and #rl.pieces == 9 and rl.ground == 9 and rl.unchecked == 9 and rl.w == 1600 and rl.h == 1600
      and rl.name == "Ruins of Lordaeron" and rl.zoneKey == "d16611",
      "pieces: Ruins of Lordaeron has a map now: its 9 ground pieces in a box of 1,600 yards")
    local ri = D.artFor("d16611")
    t.ok(ri and ri.key == "t2999" and ri.pieces == 9 and ri.ground == 9 and ri.unchecked == 9,
      "pieces: artFor(d16611): the art key t2999, 9 pieces, all of them unchecked ground")
    local ex = D.artMap("t2998")
    t.ok(ex and #ex.pieces == 39 and ex.ground == 39, "pieces: Excavation Site: Wetlands has a map too: 39 ground pieces")
    D.TURN_SENSE = -1
    local other
    for _, p in ipairs(D.artMap("t2974").pieces) do if p.rot then other = other or p.rot end end
    t.ok(other == -rot and D.artMap("t2974").sense == -1, "pieces: TURN_SENSE -1 turns them the other way")
    D.TURN_SENSE = 1
    client.chat = {}
    client.slash("dungeon turn")
    t.ok(D.TURN_SENSE == -1 and said("turn the other way"), "/candle dungeon turn flips the sense and says so")
    client.slash("dungeon turn")
    t.ok(D.TURN_SENSE == 1 and said("the first way (as shipped)"), "... and back")
    t.ok(D.artMap("t3065", 2) ~= nil and D.artMap("t99999") == nil and D.artMap("tx") == nil,
      "pieces: artMap is nil for a dungeon not in the data")
    -- every dungeon of the data: a map, or plain words
    local drawn, none = {}, {}
    for _, k in ipairs({ "d16544", "d16550", "d16554", "d16620", "d16732", "d16611", "d16667", "d16842", "d16919" }) do
      local info, why = D.artFor(k), D.piecesWhy(k)
      t.ok((info ~= nil) ~= (why ~= nil), "pieces: " .. k .. " has a map or a reason, never both or neither")
      local z = DB.zone(k)
      t.ok(z and (z.kind == "dungeon") and (not info or info.name == z.name), "pieces: " .. k .. " is a dungeon zone of the data, named as the art")
      if info then drawn[#drawn + 1] = k else none[#none + 1] = k end
    end
    t.ok(#drawn == 9 and #none == 0, "pieces: all nine get a map now (" .. #drawn .. ")")
    -- a dungeon that still has no piece keeps its plain words: none is like that in the data today, so one is made up
    do
      local real = DB.dungeonTiles
      DB.dungeonTiles = function(id)
        if id == "d16611" or id == 2999 then return { map = 2999, zone = "d16611", w = 0, h = 0, tiles = {}, ground = 9 } end
        if id == "d16732" then return { map = 2998, zone = "d16732", w = 0, h = 0, tiles = {}, ground = 0 } end
        return real(id)
      end
      t.eq(D.piecesWhy("d16611"),
        "No map can be drawn for Ruins of Lordaeron: it is an outdoor place, and the pieces of its ground are not in Candle's data.",
        "pieces: a dungeon whose ground pieces are left out of the data still says why in plain words")
      t.eq(D.piecesWhy("d16732"), "No map can be drawn for Excavation Site: Wetlands: Candle's data has no map pieces for it.",
        "pieces: a dungeon with no piece at all says so")
      t.ok(D.artFor("d16611") == nil and D.artMap("t2999") == nil, "pieces: ... and has no map")
      DB.dungeonTiles = real
    end
    t.ok(D.piecesWhy("d16611") == nil and D.piecesWhy("m291") == nil and D.piecesWhy("d16919") == nil and D.piecesWhy(nil) == nil,
      "pieces: no reason for a dungeon that has a map, or one the data does not hold")
    -- the original dungeons are not in this data (their own art is checked above; the file tests are switched off here)
    t.ok(D.artMap("t36") == nil and D.piecesFor("m291") == nil, "pieces: The Deadmines is not a piece map")

    -- inside one: artHere, the caption, the status line
    S.inInst, S.instType, S.instID, S.instName, S.map = true, "party", 3065, "The Hall of Thanes", nil
    client.fire("ZONE_CHANGED_NEW_AREA")
    local h = D.artHere()
    t.ok(h and h.key == "t3065" and h.inside == true and h.floors == 1 and h.zoneKey == "d16919" and h.instanceID == 3065,
      "pieces: artHere inside The Hall of Thanes: its piece map")
    t.eq(D.artCaption({ art = "t3065", floors = 1 }), "You are inside The Hall of Thanes.\nThe game gives no position here.",
      "pieces: the caption inside: no position, no floor to pick")
    t.ok(D.mapLine():find("map in use: 45 of the minimap's own pieces of The Hall of Thanes (instance 3065)", 1, true),
      "pieces: mapLine names the pieces")
    S.instID, S.instName = 2999, "Ruins of Lordaeron"
    local hr = D.artHere()
    t.ok(hr and hr.key == "t2999" and hr.inside == true and hr.pieces == 9 and hr.ground == 9,
      "pieces: inside Ruins of Lordaeron: its map of 9 ground pieces")
    t.ok(D.mapLine():find("9 of them are ground pieces; 9 of those could not be checked against the game's own tables", 1, true)
      and D.mapLine():find("a green or empty square", 1, true),
      "pieces: mapLine says the ground pieces are unchecked and what a wrong one looks like")

    -- a ground-only map whose FIRST ground number the client refuses is still drawn: the next piece is asked
    do
      local cf = _G.CreateFrame
      _G.CreateFrame = function(...)
        local f = cf(...)
        local ct = f.CreateTexture
        f.CreateTexture = function(self, ...)
          local x = ct(self, ...)
          local set = x.SetTexture
          x.SetTexture = function(tex, file) if file == 7255712 then return false end return set(tex, file) end
          return x
        end
        return f
      end
      D.piecesForget()
      t.ok(D.artFor("d16611") ~= nil and D.piecesWhy("d16611") == nil,
        "pieces: Ruins of Lordaeron's first ground piece refused: the next is asked, the map is still offered")
      _G.CreateFrame = cf
      D.piecesForget()
    end

    -- what the client cannot do is said, never drawn
    clientTextures({ refuse = true })
    t.ok(D.artFor("d16919") == nil and D.artMap("t3065") == nil, "pieces: a client that refuses a file number: no map")
    t.eq(D.piecesWhy("d16919"), "No map can be drawn for The Hall of Thanes: this game client did not take a map piece by its file number.",
      "pieces: ... and the reason in plain words")
    S.instID, S.instName = 3065, "The Hall of Thanes"
    t.ok(D.artHere() == nil and tostring(D.artWhy):find("did not take a map piece by its file number", 1, true), "pieces: ... inside too")
    clientTextures({ raise = true })
    t.ok(D.artFor("d16919") == nil and D.piecesWhy("d16919"):find("did not take a map piece", 1, true), "pieces: SetTexture raising: no map, no error")
    clientTextures({ noCoord = true })
    t.eq(D.piecesWhy("d16919"), "No map can be drawn for The Hall of Thanes: this game client cannot turn a map piece.",
      "pieces: no SetTexCoord: no map (every piece is a quarter turn)")
    clientTextures({ noTurn = true })
    t.ok(D.artFor("d16919") ~= nil and D.piecesWhy("d16919") == nil, "pieces: no SetRotation: The Hall of Thanes is still drawn (it needs none)")
    t.eq(D.piecesWhy("d16554"), "No map can be drawn for Blackmaw Hold: this game client cannot turn a map piece by an angle.",
      "pieces: no SetRotation: Blackmaw Hold is not, and says so")
    -- the probe is asked once a session
    local n = 0
    clientTextures()
    local cf = _G.CreateFrame
    _G.CreateFrame = function(...) n = n + 1 return cf(...) end
    D.artFor("d16919") D.artFor("d16554") D.artMap("t3065") D.piecesWhy("d16611")
    t.eq(n, 1, "pieces: the client is asked once, with a texture of Candle's own")
    -- review fix 2026-11-24: only a "yes" is kept. One piece the client refuses does not condemn the other dungeons
    -- for the session: the next question is asked again, with that dungeon's own first piece
    do
      local bad = D.piecesFor("d16919").tiles[1].file
      _G.CreateFrame = function()
        return { Hide = function() end, CreateTexture = function()
          local tex = {}
          tex.SetTexture = function(_, f) return f ~= bad end
          tex.SetTexCoord, tex.SetRotation = function() end, function() end
          return tex
        end }
      end
      D.piecesForget()
      t.ok(D.artFor("d16919") == nil and D.piecesWhy("d16919"):find("did not take a map piece by its file number", 1, true),
        "pieces: The Hall of Thanes' first piece refused: no map for it, said")
      t.ok(D.artFor("d16554") ~= nil and D.piecesWhy("d16554") == nil, "pieces: ... and Blackmaw Hold, whose piece the client takes, is still drawn")
      t.ok(D.artFor("d16919") == nil, "pieces: ... The Hall of Thanes still is not (its own piece is asked, not the kept yes)")
      local asks = 0
      local cf2 = _G.CreateFrame
      _G.CreateFrame = function(...) asks = asks + 1 return cf2(...) end
      D.artFor("d16554") D.artMap("t2974") D.piecesWhy("d16554")
      t.eq(asks, 0, "pieces: a dungeon that got its yes is not asked again")
    end
    -- no CreateFrame at all: nothing drawn, no error, and asked again later
    _G.CreateFrame = nil
    D.piecesForget()
    t.ok(D.artFor("d16919") == nil and D.piecesWhy("d16919"):find("gave Candle no picture to test with", 1, true), "pieces: no CreateFrame: no map, said")
    clientTextures()
    t.ok(D.artFor("d16919") ~= nil, "pieces: ... and asked again once the client answers")

    -- a player without the data folder KoboldDB_Maps: as before this ticket
    local keep = DB.dungeonTiles
    DB.dungeonTiles = function() return nil end
    S.instID, S.instName = 2999, "Ruins of Lordaeron"
    t.ok(D.artFor("d16919") == nil and D.piecesWhy("d16919") == nil and D.artMap("t3065") == nil and D.artHere() == nil
      and tostring(D.artWhy):find("Ruins of Lordaeron (instance 2999) has no map tiles in Dungeon.ART", 1, true),
      "pieces: without KoboldDB_Maps nothing changes: no map, no reason, the old line")
    DB.dungeonTiles = nil
    t.ok(D.artFor("d16919") == nil and D.piecesWhy("d16919") == nil, "pieces: an older data addon (no reader): the same")
    DB.dungeonTiles = function() error("boom") end
    t.ok(D.artFor("d16919") == nil and D.piecesWhy("d16919") == nil, "pieces: a reader that raises: the same, no error")
    DB.dungeonTiles = keep
    S.inInst, S.instType, S.instID, S.instName = false, "none", nil, nil
    client.fire("ZONE_CHANGED_NEW_AREA")
  end
  _G.CreateFrame = realCF
  D.piecesForget()
end

client.fire("PLAYER_LOGOUT")
t.ok(_G.KoboldsCandleDB.collect.survey == nil, "PLAYER_LOGOUT writes no dungeon record (M1-055)")

-- nothing of the game's was changed
t.ok((client.calls.SetUserWaypoint or 0) == 0 and (client.calls["WorldMapFrame.AddDataProvider"] or 0) == 0,
  "the probe set no waypoint and added nothing to the game's map")
do
  local src = io.open(dir .. "/Dungeon.lua", "r"):read("*a")
  for _, bad in ipairs({ "SetMapID", "SetUserWaypoint", "ToggleWorldMap", "OpenWorldMap", "hooksecurefunc", "HookScript",
    "SetOverrideBinding", "AddQuestWatch", "SuperTrack" }) do
    t.ok(not src:find(bad, 1, true), "Dungeon.lua never names " .. bad)
  end
end

-- a reload with ZONE_CHANGED_INDOORS refused by this client: loads, here() still answers
local saved = _G.KoboldsCandleDB
local S2 = dress(client.defaultState())
client.install(S2)              -- like /reload: the namespace goes, the saved table stays
_G.KoboldsCandleDB = saved
stand(S2)
client.events.ZONE_CHANGED_INDOORS = nil
local okL2, e2 = pcall(client.load, dir, files)
t.ok(okL2, "loads again after a reload: " .. tostring(e2))
client.login()
NS = _G.KoboldsCandleNS
D = NS.Dungeon
t.ok(pcall(D.here), "here() after the reload: no error")

-- everything missing: no C_Map at all, no frames
client.install(dress(client.defaultState()))
_G.C_Map = nil
_G.IsInInstance = nil
_G.GetInstanceInfo = nil
local okL3, e3 = pcall(client.load, dir, files)
t.ok(okL3, "loads with no C_Map and no instance calls: " .. tostring(e3))
client.login()
D = _G.KoboldsCandleNS.Dungeon
local okH, hv = pcall(D.here)
t.ok(okH and hv == nil, "here() with nothing: nil, no error")
client.chat = {}
local okS = pcall(client.slash, "dungeon")
t.ok(okS and said("dungeon: /candle dungeon turn"), "/candle dungeon with nothing: the usage, no error")

-- ===================================================================================================================
-- S26 (ticket M1-077): with the hub's layout on, a dungeon's bosses are the shelf's Bosses tab under the map. The box
-- over the map (Win.paintBosses) is not drawn and never built; each boss mark on our map carries its row's number
-- (Dungeon.bossNumbers, the dungeon page's order); a boss row picked lights its mark and turns the map to its floor
-- on the next frame. With the hub off: the box as before, no number, nothing listening. Real KoboldDB_Maps; the
-- client's file tests are stand-ins (every painted tile known).
-- ===================================================================================================================
local function freshS26(hubOn)
  client.install(client.defaultState())
  for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
  _G.UISpecialFrames = {}
  _G.KoboldsCandleDB = nil
  local okL, eL = pcall(client.load, dir, files)
  t.ok(okL, "S26: loads (" .. (hubOn and "hub on" or "hub off") .. "): " .. tostring(eL))
  client.login()
  local N = _G.KoboldsCandleNS
  rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
  rawset(_G, "GetFileIDFromPath", function() return 449591 end)
  N.Dungeon.artForget()
  if hubOn then client.slash("hub on") end
  N.Window.toggle(true)
  client.run(0.1)
  return N
end
local function bossLayerOf(N)
  for _, L in ipairs(N.Window.layers()) do if L.key == N.Dungeon.BOSS_LAYER then return L end end
end
local function marksOf(N)
  local L = bossLayerOf(N)
  local pool = L and N.Dungeon.bossPoolOf(L.holder)
  local out = {}
  for _, r in ipairs(pool and pool.frames or {}) do if r.on then out[#out + 1] = r end end
  return out, pool
end

-- (review SF6) the numbered rings of a map: none closer than a ring's width to another; each moved at most by whole
-- ring widths to the right of its true place -> too close, moved, far, n
local function ringsApart(N)
  local size = N.Dungeon.BOSS_MARK.size
  local marks = marksOf(N)
  local close, moved, far = 0, 0, 0
  for i, a in ipairs(marks) do
    for j = i + 1, #marks do
      local b = marks[j]
      if math.abs(a.px - b.px) < size and math.abs(a.py - b.py) < size then close = close + 1 end
    end
    local d = a.px - (a.truePx or a.px)
    if d ~= 0 then moved = moved + 1 end
    if d < 0 or d % size ~= 0 or d > size * #marks then far = far + 1 end
  end
  return close, moved, far, #marks
end

-- the hub off from the start: today's window, frame for frame
do
  local N = freshS26(false)
  local W, Dg = N.Window, N.Dungeon
  W.setZone("m291")
  client.run(0.1)
  local art = W.built().map:Art()
  t.ok(art and art.art == "deadmines" and art.floor == 1, "S26 hub off: The Deadmines on our map, floor 1")
  t.ok(W.view.bosses ~= nil and W.built().bossBox ~= nil and W.built().bossBox.frame.shown == true
    and #W.view.bosses.names == 8, "S26 hub off: the box over the map lists its 8 bosses, as before")
  local marks, pool = marksOf(N)
  local made, numbered, dots = 0, 0, 0
  for _, r in ipairs(pool and pool.frames or {}) do
    if r.num then made = made + 1 end
    if r.numText then numbered = numbered + 1 end
  end
  for _, r in ipairs(marks) do if r.dot.shown ~= false then dots = dots + 1 end end
  t.ok(#marks > 0 and made == 0 and numbered == 0 and dots == #marks,
    "S26 hub off: " .. #marks .. " boss marks with their dot, no number made")
  t.ok(Dg.bossView and Dg.bossView.numbered == nil and Dg.hubShown() == false, "S26 hub off: the marks are not numbered")
  t.ok(Dg.bossListen ~= nil and Dg.bossListening() == false, "S26 hub off: Dungeon.lua listens to nothing of the hub")
  t.ok(W.view.bossError == nil and W.view.error == nil, "S26 hub off: nothing raised")
  W.setZone("m242")
  client.run(0.1)
  local close, moved, _, n = ringsApart(N)
  t.ok(n > 0 and moved == 0 and close > 0, "S26 hub off: Blackrock Depths' " .. n .. " marks where they always were (" .. close .. " pairs overlap, as before)")
end

-- the hub on from the start
do
  local N = freshS26(true)
  local W, Dg, Hub, HS, HSD = N.Window, N.Dungeon, N.Hub, N.HubShelf, N.HubShelfData
  t.ok(Hub.on() == true and W.hubShown() == true, "S26: /candle hub on, the layout applied")
  W.setZone("m291")
  client.run(0.2)
  local map = W.built().map
  t.ok(map:Art() and map:Art().art == "deadmines" and map:Art().floor == 1, "S26 hub on: The Deadmines on our map, floor 1")
  t.ok(W.view.bosses == nil and W.built().bossBox == nil, "S26 hub on: no boss box over the map, not even built")
  local shelf = W.built().hub.slots.shelf.frame
  local v = HS.view(shelf)
  t.ok(v and v.tabs[1] and v.tabs[1].key == "boss" and v.tabs[1].chosen == true and v.tab == "boss",
    "S26 hub on: the shelf's first tab is Bosses, and it is the one shown")
  t.eq(v.tabs[1].text, "Bosses 8", "S26 hub on: the tab reads its count")
  local m = HSD.model(W.state, N.env(), Hub.tab())
  local byEnc = {}
  for _, r in ipairs(m.rows) do for _, e in ipairs(type(r.ids) == "table" and r.ids or { r.encounter }) do byEnc[e] = r end end
  local marks = marksOf(N)
  local bad = {}
  for _, rec in ipairs(marks) do
    local row = byEnc[rec.item.id]
    if not (row and rec.numText == tostring(row.order) and rec.num and rec.num.shown == true and rec.num.text == rec.numText
      and rec.dot.shown == false) then
      bad[#bad + 1] = tostring(rec.item.name) .. " " .. tostring(rec.numText) .. "/" .. tostring(row and row.order)
    end
  end
  t.ok(#marks > 0 and #bad == 0 and Dg.bossView.numbered == true,
    "S26 hub on: each of floor 1's " .. #marks .. " marks shows its row's number in place of the dot: " .. table.concat(bad, "; "))
  t.ok(Dg.bossListening() == true, "S26 hub on: the hub's pick is heard")
  -- a boss of floor 2 picked on the tab (HubShelf's press for a boss row is Hub.select(row), as for a monster)
  local target
  for _, r in ipairs(m.rows) do if not target and r.kind == "creature" and r.list.floor == 2 then target = r end end
  if t.ok(target ~= nil, "S26: The Deadmines has a boss of floor 2 with its creature") then
    local turns = Dg.bossTurnLog.turns
    Hub.select(target)
    t.ok(map:Art().floor == 1 and Dg.bossTurnLog.turns == turns, "S26: picked: the floor is not turned inside the hub's news")
    t.ok(Dg.bossLitNow() == target.encounter, "S26: ... its mark is lit at once")
    client.run(0.1)
    t.ok(map:Art().floor == 2 and Dg.bossTurnLog.turns == turns + 1 and Dg.bossTurnLog.last == 2,
      "S26: the next frame turns the map to floor 2 (" .. target.name .. ")")
    local lit
    for _, rec in ipairs((marksOf(N))) do if rec.lit then lit = rec end end
    t.ok(lit and lit.item.id == target.encounter and lit.numText == tostring(target.order),
      "S26: on floor 2 its mark is lit, numbered " .. tostring(target.order))
    client.run(1)
    t.ok(Dg.bossLitNow() == target.encounter, "S26: with the mouse on nothing, the picked boss stays lit (hover ticks ran)")
    local sideHolds = W.sideHolds()
    t.eq(sideHolds, "sidePage", "S26: a boss with its creature picked: the side holds its monster page (S25)")
    -- picked again: on its own floor the map stays
    Hub.select(nil)
    Hub.select(target)
    client.run(0.1)
    t.ok(map:Art().floor == 2 and Dg.bossTurnLog.turns == turns + 1, "S26: picked again on its own floor: the map stays")
    -- a floor-1 boss picked from floor 2 (here without the Compendium part most bosses have no one creature: a row of
    -- kind "boss", picked by its row, turns the map the same way)
    local back
    for _, r in ipairs(m.rows) do if not back and r.list.floor == 1 then back = r end end
    Hub.select(back)
    client.run(0.1)
    t.ok(back and map:Art().floor == 1 and Dg.bossTurnLog.last == 1,
      "S26: a boss of floor 1 picked (" .. tostring(back and back.name) .. "): the map turns back to floor 1")
    -- (review SF4) a boss with no one creature picked after a monster: the side holds the cards, not the stale monster
    t.ok(back and back.noCreature == true and W.sideHolds() ~= "sidePage",
      "S26: a boss with no one creature picked (" .. tostring(back and back.name) .. "): the side does not keep the last monster's page ("
      .. tostring(W.sideHolds()) .. ")")
    Hub.select(nil)
    client.run(0.5)
    t.ok(Dg.bossLitNow() == nil, "S26: the pick cleared: no mark stays lit")
  end
  t.ok(W.view.bossError == nil and W.view.error == nil, "S26 hub on: nothing raised")
  W.setZone("m242")
  client.run(0.1)
  local close, moved, far, n = ringsApart(N)
  t.ok(n > 0 and close == 0 and moved > 0 and far == 0, "S26 hub on: Blackrock Depths' " .. n .. " numbered rings: none on another ("
    .. close .. "), " .. moved .. " moved right by whole ring widths only (" .. far .. " otherwise)")
  W.setZone("m291")
  client.run(0.1)
  -- the window's close and the hub going off drop the hub's pick (review of S25, SF2)
  Hub.select(m.rows[1])
  -- (the side page and HubPicks clear it from their own hides too: here only the window's own call is let through)
  local realSel, byWindow = Hub.select, 0
  Hub.select = function(row)
    local src = ""                                       -- the first Lua caller (a pcall in between is skipped)
    for lv = 2, 4 do
      local inf = debug.getinfo(lv, "S")
      if inf and inf.what ~= "C" then src = inf.source or "" break end
    end
    if row == nil and not src:find("Window.lua", 1, true) then return Hub.selected() end
    if row == nil then byWindow = byWindow + 1 end
    return realSel(row)
  end
  W.toggle(false)
  client.run(0.1)
  Hub.select = realSel
  t.ok(Hub.selected() == nil and byWindow == 1, "the window closed: the window itself drops the hub's pick (" .. byWindow .. ")")
  W.toggle(true)
  client.run(0.1)
  Hub.select(m.rows[1])
  -- the hub switched off with the window open: the box comes back, the numbers go, the pick goes
  client.slash("hub off")
  t.ok(Hub.selected() == nil, "/candle hub off: the hub's pick is dropped")
  client.run(0.2)
  W.setZone("m291")
  client.run(0.2)
  local marks2 = marksOf(N)
  local nums = 0
  for _, rec in ipairs(marks2) do if rec.num and rec.num.shown == true then nums = nums + 1 end end
  t.ok(W.hubShown() == false and W.view.bosses ~= nil and W.built().bossBox and W.built().bossBox.frame.shown == true,
    "S26: hub off again: the box over the map is drawn")
  t.ok(#marks2 > 0 and nums == 0 and Dg.bossView.numbered == nil, "S26: hub off again: no number on any mark")
  -- and on again: the box built meanwhile is only hidden
  client.slash("hub on")
  client.run(0.2)
  t.ok(W.view.bosses == nil and W.built().bossBox.frame.shown == false, "S26: hub on again: the box is hidden")
end

-- THE CAPTION IN THE REAL WINDOW (2026-12-14): inside a dungeon the game has no map for, with the hub on: nothing
-- of the caption on the map, its words in the strip under the map (one line, the two sentences joined by a space);
-- the hub off: on the map again
do
  local N = freshS26(true)
  local W, Dg, T = N.Window, N.Dungeon, N.HubMapTools
  -- a dungeon the data has an entry for but no piece (made up, as above: instance 2720), the game naming no map of it
  local keepIn, keepInfo = rawget(_G, "IsInInstance"), rawget(_G, "GetInstanceInfo")
  local realTiles = N.DB.dungeonTiles
  N.DB.dungeonTiles = function(id)
    if id == 2720 then return { map = 2720, zone = "d0", w = 0, h = 0, tiles = {}, ground = 0, groundPieces = 0, unchecked = 0 } end
    return realTiles and realTiles(id) or nil
  end
  rawset(_G, "IsInInstance", function() return true, "party" end)
  rawset(_G, "GetInstanceInfo", function() return "The Searing Basin", "party", 1, "Normal", 5, 0, false, 2720, 5, nil end)
  local keepBest = C_Map.GetBestMapForUnit
  C_Map.GetBestMapForUnit = function() return nil end        -- the game names no map inside it
  client.fire("ZONE_CHANGED_NEW_AREA")
  Dg.artForget()
  W.layerDirty(Dg.LAYER)                 -- what Dungeon.lua's own zone events do
  W.paint()
  client.run(0.3)
  local want = "You are inside The Searing Basin, a dungeon.\nThe game has no map of it: this map is not where you are."
  local L
  for _, l in ipairs(W.layers()) do if l.key == Dg.LAYER then L = l end end
  local P2 = L and Dg.partsOf(L.holder)
  t.ok(Dg.hubShown() == true, "the real window, hub on: Dungeon.hubShown() reads NS.Window.hubShown()")
  t.eq(Dg.shown, want, "the real window, hub on, inside a dungeon with no map: the caption is known")
  t.ok(P2 and P2.text.shown == false and (not P2.bg or P2.bg.shown == false), "... and it is NOT drawn on the map")
  local notes = T.notes()
  t.eq(notes[1], "You are inside The Searing Basin, a dungeon. The game has no map of it: this map is not where you are.",
    "... the strip's first note is the caption, in one line")
  local slot = W.built().hub.slots.mapTools
  local strip = slot and slot.frame and T.parts(slot.frame)
  if strip then T.refresh(strip) end
  t.ok(strip and strip.noteText and strip.noteText:find("this map is not where you are", 1, true) ~= nil and strip.how.note == true,
    "... and the strip under the map shows it (" .. tostring(strip and strip.noteText) .. ")")
  client.slash("hub off")
  client.run(0.3)
  t.ok(Dg.hubShown() == false and P2 and P2.text.shown == true and P2.text.text == want, "the hub off: the caption is on the map again, as before")
  rawset(_G, "IsInInstance", keepIn)
  rawset(_G, "GetInstanceInfo", keepInfo)
  C_Map.GetBestMapForUnit = keepBest
  N.DB.dungeonTiles = realTiles
  client.fire("ZONE_CHANGED_NEW_AREA")
end

t.done("dungeon_mock")
