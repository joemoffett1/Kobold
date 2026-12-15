-- People and places on Candle's own map (KoboldsCandle/People.lua, notes/people.md) on the shared stand-in client
-- with the real data: the four layers through a stand-in layer host (tests/lua/people_host.lua: the real one is
-- builder MAPWIN's), party and raid members (positions, class colours from the game's table or ours, the character
-- left out, the cap), the refresh (at most 5 a second while the window is shown, nothing when not in a group or
-- closed, the roster event), flight masters (the client's nodes, the recorded ones, the shipped ones when DB offers
-- them, known and not known, the other side's left out only through Enum.FlightPathFaction), towns and entrances (the
-- POI's atlas, its texture index, our dot, the data's entrances and their de-duplication), spirit healers only while
-- dead, every call missing, the switches and their typed readers, the status command, hover only, no host at all.
-- Tests read what People.lua recorded, never pixels (tools/picture.py draws the pixels).
--   luajit tests/lua/people_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local H = dofile(here .. "people_host.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function has(list, text)
  for _, l in ipairs(list or {}) do if tostring(l):find(text, 1, true) then return l end end
  return nil
end
-- the status lines in chat, as /candle people status printed them (the word was removed by M1-055; P.statusLines stays)
local function peopleStatus()
  local NS = _G.KoboldsCandleNS
  for _, l in ipairs(NS.People.statusLines()) do NS.print(l) end
end

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

local function vec(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end

-- o.noClickPass = true: frames without SetMouseClickEnabled; o.atlases = { names the client has }
local made
local function boot(o)
  o = o or {}
  client.install()
  for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "AREA_POIS_UPDATED" }) do
    client.events[e] = true
  end
  _G.UISpecialFrames = {}
  local set = {}
  for _, a in ipairs(o.atlases or {}) do set[a] = true end
  _G.C_Texture = { GetAtlasInfo = function(a) if set[a] or a == "QuestBG-Parchment" then return { width = 32, height = 32 } end return nil end }
  made = {}
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...)
    local fr = CF(...)
    made[#made + 1] = fr
    if o.noClickPass then
      rawset(fr, "SetMouseClickEnabled", false)
      rawset(fr, "SetMouseMotionEnabled", false)
    else
      rawset(fr, "SetMouseClickEnabled", function(self, v) rawset(self, "clicks", v) end)
      rawset(fr, "SetMouseMotionEnabled", function(self, v) rawset(self, "motion", v) end)
    end
    rawset(fr, "EnableMouse", function(self, v) rawset(self, "mouse", v) end)
    local CT = fr.CreateTexture
    rawset(fr, "CreateTexture", function(self, ...)
      local t = CT(self, ...)
      rawset(t, "SetAtlas", function(tt, a) rawset(tt, "atlas", a) end)
      rawset(t, "SetTexture", function(tt, file) rawset(tt, "texture", file) rawset(tt, "atlas", nil) end)
      rawset(t, "SetVertexColor", function(tt, r, g, b, a) rawset(tt, "vc", { r, g, b, a }) end)
      rawset(t, "SetTexCoord", function(tt, ...) rawset(tt, "coords", { ... }) end)
      rawset(t, "SetDesaturated", function(tt, v) rawset(tt, "desat", v) end)
      made[#made + 1] = t
      return t
    end)
    return fr
  end
  -- since the wave B merge the real window offers the layer host; this test stands its own in (people_host.lua),
  -- so People.lua is loaded after the real host is taken away (window_mock.lua has the real host with real layers)
  local first, last = {}, {}
  for _, f in ipairs(files) do
    if f == "People.lua" then last[#last + 1] = f else first[#first + 1] = f end
  end
  local loaded, err = pcall(client.load, dir, first)
  check(loaded, "every file loads: " .. tostring(err))
  if type(KoboldsCandleNS) == "table" and type(KoboldsCandleNS.Window) == "table" then
    KoboldsCandleNS.Window.mapLayer, KoboldsCandleNS.Window.layerDirty = nil, nil
  end
  local loaded2, err2 = pcall(client.load, dir, last)
  check(loaded2, "People.lua loads: " .. tostring(err2))
  client.login()
  local NS = KoboldsCandleNS
  NS.Skin.reset()
  return NS
end

-- a party / raid stand-in: members = { { unit, name, class, level, map, x, y, offline, dead, me } }
local function group(members, raid)
  local by = {}
  for _, m in ipairs(members) do by[m.unit] = m end
  _G.IsInRaid = function() return raid == true end
  _G.GetNumGroupMembers = function() return #members + (raid and 0 or 1) end
  local UN, UC, UL = _G.UnitName, _G.UnitClass, _G.UnitLevel
  _G.UnitName = function(u) local m = by[u] if m then return m.name end return UN(u) end
  _G.UnitClass = function(u) local m = by[u] if m then return m.class:sub(1, 1) .. m.class:sub(2):lower(), m.class end return UC(u) end
  _G.UnitLevel = function(u) local m = by[u] if m then return m.level or 30 end return UL(u) end
  _G.UnitExists = function(u) return by[u] ~= nil or u == "player" end
  _G.UnitIsUnit = function(a, b) return a == b or (b == "player" and by[a] and by[a].me == true) or false end
  _G.UnitIsConnected = function(u) local m = by[u] return not (m and m.offline) end
  local GP = C_Map.GetPlayerMapPosition
  C_Map.GetPlayerMapPosition = function(map, u)
    local m = by[u]
    if m then
      if m.map ~= map or not m.x then return nil end
      return vec(m.x, m.y)
    end
    return GP(map, u)
  end
end
local function noGroup()
  _G.GetNumGroupMembers = function() return 0 end
  _G.IsInRaid = function() return false end
end


---------------------------------------------------------------------------------------------------------------
-- 1. No layer host: nothing drawn, no error, the status says why
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  check(type(P) == "table", "NS.People exists")
  check(P.registered() == false, "without NS.Window.mapLayer nothing is registered")
  client.chat = {}
  peopleStatus()
  check(client.said("no NS.Window.mapLayer") ~= nil, "the status says the host is missing")
  check(client.said("Party and raid members") ~= nil and client.said("Flight masters") ~= nil
    and client.said("Towns and dungeon entrances") ~= nil and client.said("Spirit healers") ~= nil, "the status names every layer")
  client.chat = {}
  client.slash("people status")
  check(client.said("Spirit healers") == nil, "/candle people status is no longer a word (M1-055)")
  client.slash("look")
  check(NS.Window.frame() ~= nil, "the window still opens without the host")
  client.run(0.6)
  check(P.ticks >= 2, "the ticker runs while the window is shown (" .. P.ticks .. ")")
  -- the layer list for the window owner
  local L = P.layers()
  check(L.group == true and L.flight == true and L.places == true and L.graves == true, "defaults: every layer on")
  check(#P.LAYERS == 4 and P.LAYERS[1].key == "group", "four layers, members first")
end

---------------------------------------------------------------------------------------------------------------
-- 2. The host: four layers, their levels and keys; party members
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  local okR = H.install(NS)
  check(okR == true and P.registered(), "registered with the stand-in host")
  check(#H.order == 4, "four layers registered (" .. #H.order .. ")")
  check(H.layers["people.group"] and H.layers["people.group"].level == 240, "members at +240, under the character (+250)")
  check(H.layers["people.graves"] and H.layers["people.graves"].level == 220, "spirit healers at +220, under the body (+230)")
  check(H.layers["people.flight"].level == 0 and H.layers["people.places"].level == 0, "flight masters and towns at the canvas level")
  for _, k in ipairs(H.order) do
    local s = H.layers[k]
    check(type(s.build) == "function" and type(s.place) == "function" and type(s.hide) == "function", k .. " has build, place, hide")
  end
  check(P.register() == true and #H.order == 4, "a second register does not register again")
  client.slash("look")
  -- not in a group: nothing
  noGroup()
  local ctx = H.placeAll(NS)
  check(ctx.mapID == 1411, "the stand-in context is for the map shown (" .. tostring(ctx.mapID) .. ")")
  check(P.view.group.n == 0, "not in a group: no dot")
  check(P.log.group.last:find("not in a group", 1, true) ~= nil, "the log says not in a group")
  -- a party of four: party1 here, party2 here offline, party3 on another map
  _G.RAID_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.3 }, PRIEST = { r = 1, g = 1, b = 1 }, ROGUE = { r = 1, g = 0.9, b = 0.4 } }
  group({ { unit = "party1", name = "Arwen", class = "MAGE", map = 1411, x = 0.40, y = 0.30, level = 34 },
    { unit = "party2", name = "Borin", class = "PRIEST", map = 1411, x = 0.50, y = 0.60, offline = true },
    { unit = "party3", name = "Cyr", class = "ROGUE", map = 1413, x = 0.5, y = 0.5 } })
  H.placeAll(NS)
  local v = P.view.group
  check(v.n == 2, "two members on this map drawn (" .. tostring(v.n) .. ")")
  local a = v.items[1]
  check(a and a.name == "Arwen" and a.unit == "party1" and a.kind == "party", "party1 drawn as a party member")
  check(a and math.abs(a.px - 0.40 * ctx.w) < 0.01 and math.abs(a.py - 0.30 * ctx.h) < 0.01, "placed through toPixel")
  check(a and a.tip[1].text == "Arwen" and a.tip[1].colour[1] == 0.1, "hover text: the name in the class colour (RAID_CLASS_COLORS)")
  check(a and has({ a.tip[2] and a.tip[2].text }, "Level 34 Mage"), "hover text: level and class")
  local b = v.items[2]
  local offline = false
  for _, r in ipairs(b and b.tip or {}) do if r.text == "Offline" then offline = true end end
  check(offline, "an offline member says so")
  check(a and a.how == "dot", "no party atlas: our own dot (" .. tostring(a and a.how) .. ")")
  local fr = a and a.frame
  -- M12: a frame that takes mouse motion takes the hover from the quest mark under it and makes the map's canvas
  -- lose OnEnter (the zone highlight drops): people frames take no mouse at all; hover text comes from the cursor
  check(fr and rawget(fr, "mouse") == false and rawget(fr, "motion") == nil and rawget(fr, "clicks") == nil,
    "M12: a dot takes no mouse at all (the mark under it and the map keep the hover)")
  check(fr and fr.scripts.OnEnter == nil and fr.scripts.OnLeave == nil and fr.scripts.OnClick == nil and fr.scripts.OnMouseDown == nil,
    "M12: no script on a people frame")
  check(P.log.group.last:find("party3 nothing", 1, true) ~= nil, "the log says party3 gave no place here")
  -- C_ClassColor wins over RAID_CLASS_COLORS
  _G.C_ClassColor = { GetClassColor = function(t) if t == "MAGE" then return { r = 0.7, g = 0.6, b = 0.5 } end end }
  H.placeAll(NS)
  check(P.view.group.items[1].tip[1].colour[1] == 0.7, "C_ClassColor.GetClassColor first")
  _G.C_ClassColor, _G.RAID_CLASS_COLORS = nil, nil
  H.placeAll(NS)
  check(P.view.group.items[1].tip[1].colour[1] == P.CLASS_RGB.MAGE[1], "neither: our own class colours")
  check(P.probe.colours:find("ours", 1, true) ~= nil, "the probe says the colours are ours")
  -- outside what is shown: toPixel nil
  H.placeAll(NS, { toPixel = function() return nil end })
  check(P.view.group.n == 0, "toPixel nil: not drawn")
  -- the window says nothing is shown
  H.placeAll(NS, { shown = false })
  check(P.view.group.n == 0, "ctx.shown false: nothing drawn")
  -- hide
  H.placeAll(NS)
  H.layers["people.group"].hide(H.holder("people.group"))
  check(P.view.group.n == 0 and P.log.group.drawn == 0, "hide: nothing drawn")
  local anyShown = false
  for _, r in ipairs(made) do if r.parent == H.holder("people.group") and r.shown then anyShown = true end end
  check(not anyShown, "hide: every frame of the layer hidden")
end

---------------------------------------------------------------------------------------------------------------
-- 3. Raid: the character left out, raid dots, the game's atlas when found, the cap
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot({ atlases = { "WhiteDotCircle-RaidBlips", "WhiteCircle-RaidBlips" } })
  local P = NS.People
  H.install(NS)
  client.slash("look")
  local m = {}
  for i = 1, 40 do
    m[#m + 1] = { unit = "raid" .. i, name = "R" .. i, class = "WARRIOR", map = 1411, x = 0.01 + i / 50, y = 0.5, me = i == 7 }
  end
  group(m, true)
  H.placeAll(NS)
  check(P.view.group.n == 39, "a raid of 40: 39 drawn, the character left out (" .. P.view.group.n .. ")")
  local me = false
  for _, it in ipairs(P.view.group.items) do if it.unit == "raid7" then me = true end end
  check(not me, "raid7 (the character) not drawn")
  check(P.view.group.items[1].kind == "raid" and P.view.group.items[1].how == "atlas:WhiteDotCircle-RaidBlips",
    "raid dots use the game's atlas when the client has it (" .. tostring(P.view.group.items[1].how) .. ")")
  local tinted = false
  local fr = P.view.group.items[1].frame
  for _, t in ipairs(made) do
    if t.parent == fr and rawget(t, "atlas") == "WhiteDotCircle-RaidBlips" and type(rawget(t, "vc")) == "table"
      and math.abs(rawget(t, "vc")[1] - P.CLASS_RGB.WARRIOR[1]) < 1e-6 then tinted = true end
  end
  check(tinted, "the raid atlas is tinted in the class colour")
  -- the cap holds with more than 40 asked (the stand-in says 45)
  _G.GetNumGroupMembers = function() return 45 end
  H.placeAll(NS)
  check(P.view.group.n <= 40, "never more than 40 dots")
  -- party atlas
  NS.Skin.reset()
  local NS2 = boot({ atlases = { "WhiteCircle-RaidBlips" } })
  H.install(NS2)
  client.slash("look")
  group({ { unit = "party1", name = "A", class = "DRUID", map = 1411, x = 0.3, y = 0.3 } })
  H.placeAll(NS2)
  check(NS2.People.view.group.items[1].how == "atlas:WhiteCircle-RaidBlips", "a party dot takes the party atlas")
end

---------------------------------------------------------------------------------------------------------------
-- 4. The refresh: at most 5 a second while shown and in a group; nothing when not; the roster event
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  noGroup()
  client.slash("look")
  H.dirty["people.group"] = 0
  client.run(2.0)
  check((H.dirty["people.group"] or 0) == 0, "not in a group: no placing asked (" .. tostring(H.dirty["people.group"]) .. ")")
  group({ { unit = "party1", name = "A", class = "MAGE", map = 1411, x = 0.3, y = 0.3 } })
  H.placeAll(NS)
  H.dirty["people.group"] = 0
  client.run(2.0)
  local n = H.dirty["people.group"] or 0
  check(n == 0, "M6: in a group, nobody moving: no placing asked (" .. n .. " in 2 s)")
  -- the member walks: about 5 placings a second, never more
  local GP = C_Map.GetPlayerMapPosition
  local step = 0
  C_Map.GetPlayerMapPosition = function(map, u)
    if u == "party1" and map == 1411 then return vec(0.3 + step * 0.001, 0.3) end
    return GP(map, u)
  end
  H.dirty["people.group"] = 0
  for _ = 1, 40 do step = step + 1 client.run(0.05) end
  n = H.dirty["people.group"] or 0
  check(n >= 8 and n <= 10, "in a group, moving: about 5 placings a second, never more (" .. n .. " in 2 s)")
  C_Map.GetPlayerMapPosition = GP
  client.slash("look")                   -- closes it
  check(not NS.Window.frame():IsShown(), "the window is closed")
  H.dirty["people.group"] = 0
  client.run(2.0)
  check((H.dirty["people.group"] or 0) == 0, "closed: no placing asked")
  H.dirty["people.group"] = 0
  client.fire("GROUP_ROSTER_UPDATE")
  check((H.dirty["people.group"] or 0) == 1, "GROUP_ROSTER_UPDATE asks for a placing")
  check(P.heard["GROUP_ROSTER_UPDATE"] == "yes", "the roster event is registered")
  check(P.heard["PARTY_MEMBERS_CHANGED"] == "refused", "an event the client does not know is refused and recorded")
  -- a group layer switched off: no placing asked
  client.slash("look")
  P.setLayer("group", false)
  H.dirty["people.group"] = 0
  client.run(1.0)
  check((H.dirty["people.group"] or 0) == 0, "group layer off: no placing asked by the ticker")
end

---------------------------------------------------------------------------------------------------------------
-- 5. Flight masters
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  -- the client's nodes for Durotar: Orgrimmar (Horde), an Alliance node; the recorded Razor Hill, not learned
  client.state.taxi[1411] = {
    { nodeID = 23, name = "Orgrimmar, Durotar", faction = 1, position = { x = 0.45, y = 0.10 }, isUndiscovered = false },
    { nodeID = 80, name = "Alliance Outpost", faction = 2, position = { x = 0.70, y = 0.80 }, isUndiscovered = false } }
  local db = KoboldsCandleDB
  db.collect.taxi[55] = "Razor Hill;1411;52.4;43.1"
  db.collect.taxi[56] = "Crossroads;1413;51.5;30.3"
  db.collect.taxi[23] = "Orgrimmar, Durotar;1411;45.2;10.1"
  local key = NS.charKey()
  db.chars[key] = db.chars[key] or {}
  db.chars[key].taxi, db.chars[key].taxiBy = { [23] = true }, "state"
  -- M4: a Horde alt has learned Razor Hill, so its side is known; the Alliance node's side cannot be told
  db.chars["Alt-Stand In"] = { side = "H", taxi = { [55] = true }, taxiBy = "state" }
  P.dirty("flight")
  local ctx = H.placeAll(NS)
  local v = P.view.flight
  local by = {}
  for _, it in ipairs(v.items) do by[it.name] = it end
  check(v.n == 2, "M4: without Enum.FlightPathFaction, a node whose side cannot be told is left out: 2 (" .. v.n .. ")")
  check(by["Alliance Outpost"] == nil, "M4: the Alliance node (side not known, not learned by this character) is not drawn")
  check(P.log.flight.last:find("side not known 1", 1, true) ~= nil, "M4: the log counts it (" .. P.log.flight.last .. ")")
  client.chat = {}
  peopleStatus()
  check(client.said("side not known 1") ~= nil, "M4: the status says how many were left out for that reason")
  -- learned by this character: drawn even though its side cannot be told
  db.chars[key].taxi[80] = true
  P.dirty("flight")
  H.placeAll(NS)
  local seen80 = false
  for _, it in ipairs(P.view.flight.items) do if it.name == "Alliance Outpost" then seen80 = true end end
  check(seen80, "M4: a node of unknown side that this character learned is drawn")
  db.chars[key].taxi[80] = nil
  P.dirty("flight")
  H.placeAll(NS)
  v = P.view.flight
  by = {}
  for _, it in ipairs(v.items) do by[it.name] = it end
  check(by["Orgrimmar, Durotar"] and by["Orgrimmar, Durotar"].known == true, "Orgrimmar known (chars[...].taxi)")
  check(by["Razor Hill"] and by["Razor Hill"].known == false, "Razor Hill recorded, not learned")
  check(by["Orgrimmar, Durotar"] and math.abs(by["Orgrimmar, Durotar"].x - 0.45) < 1e-9, "the client's position beats the recorded one")
  check(by["Crossroads"] == nil, "a node recorded on another map is not drawn")
  check(by["Razor Hill"] and has({ by["Razor Hill"].tip[2].text }, "not learned"), "hover: not learned")
  check(by["Orgrimmar, Durotar"] and has({ by["Orgrimmar, Durotar"].tip[2].text }, "you know"), "hover: known")
  local fr = by["Razor Hill"].frame
  local dim = false
  for _, t in ipairs(made) do
    if t.parent == fr and type(rawget(t, "vc")) == "table" and rawget(t, "vc")[4] and rawget(t, "vc")[4] < 0.5 then dim = true end
  end
  check(dim, "a node not learned is dimmer")
  -- with the client's enum: the other side's node left out
  _G.Enum = { FlightPathFaction = { Neutral = 0, Horde = 1, Alliance = 2 } }
  P.dirty("flight")
  H.placeAll(NS)
  check(P.view.flight.n == 2, "Enum.FlightPathFaction: the Alliance node left out (" .. P.view.flight.n .. ")")
  check(P.log.flight.last:find("the other side's left out 1", 1, true) ~= nil, "the log counts it")
  -- shipped data when DB.flightPoints exists (since 2026-11-21; a stand-in here): its Horde node drawn, its Alliance one left out (whatever
  -- DB.lua offers is put back after the check)
  local realFlight = NS.DB.flightPoints
  NS.DB.flightPoints = function(map)
    if map ~= 1411 then return {} end
    return { { id = 99, name = "Sen'jin Village", map = 1411, x = 55.0, y = 74.0, side = "H" },
      { id = 98, name = "Theramore Boat", map = 1411, x = 60.0, y = 60.0, side = "A" },
      { id = 55, name = "Razor Hill (data)", map = 1411, x = 1.0, y = 1.0, side = "H" } }
  end
  P.dirty("flight")
  H.placeAll(NS)
  local names = {}
  for _, it in ipairs(P.view.flight.items) do names[it.name] = it end
  check(names["Sen'jin Village"] ~= nil, "a shipped flight point is drawn when DB.flightPoints is there")
  check(names["Theramore Boat"] == nil, "the shipped other side's left out")
  check(names["Razor Hill (data)"] == nil and names["Razor Hill"] ~= nil, "the recorded node beats the shipped one with its id")
  NS.DB.flightPoints = realFlight
  -- the client call missing: the recorded ones only
  C_TaxiMap.GetTaxiNodesForMap = nil
  P.dirty("flight")
  H.placeAll(NS)
  check(P.view.flight.n == 2, "no GetTaxiNodesForMap: the two recorded nodes of this map (" .. P.view.flight.n .. ")")
  check(P.log.flight.exists:find("no C_TaxiMap", 1, true) ~= nil, "the log says the call is missing")
  -- no flight map ever read for this character
  db.chars[key].taxi = nil
  P.dirty("flight")
  H.placeAll(NS)
  local any = P.view.flight.items[1]
  check(any and has({ any.tip[2].text }, "open a flight map once"), "never read at a master: the hover says how to learn which are known")
  -- TAXIMAP_OPENED asks again a moment later
  H.dirty["people.flight"] = 0
  client.fire("TAXIMAP_OPENED")
  client.tick(0.6)
  check((H.dirty["people.flight"] or 0) >= 1, "TAXIMAP_OPENED: the flight layer placed again after the collector read it")
  _G.Enum = nil
end

---------------------------------------------------------------------------------------------------------------
-- 6. Towns and dungeon entrances
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot({ atlases = { "poi-town" } })
  local P = NS.People
  H.install(NS)
  client.slash("look")
  _G.C_AreaPoiInfo = {
    GetAreaPOIForMap = function(map) if map == 1411 then return { 101, 102, 103 } end if map == 1420 then return { 201 } end return {} end,
    GetAreaPOIInfo = function(map, id)
      if id == 101 then return { areaPoiID = 101, name = "Razor Hill", description = "Town", position = vec(0.52, 0.43), atlasName = "poi-town" } end
      if id == 102 then return { areaPoiID = 102, name = "Sen'jin Village", position = vec(0.55, 0.74), textureIndex = 5 } end
      if id == 103 then return { areaPoiID = 103, name = "Nowhere", position = vec(0, 0) } end
      if id == 201 then return { areaPoiID = 201, name = "Brill", position = vec(0.60, 0.52), textureIndex = 6 } end
    end }
  P.dirty("places")
  H.placeAll(NS)
  local by = {}
  for _, it in ipairs(P.view.places.items) do by[it.name] = it end
  check(P.view.places.n == 2, "two POIs with a place (0, 0 is none) (" .. P.view.places.n .. ")")
  check(by["Razor Hill"] and by["Razor Hill"].how == "atlas:poi-town", "the POI's own atlas when the client has it")
  check(by["Razor Hill"] and by["Razor Hill"].tip[2].text == "Town", "hover: the POI's name and description")
  check(by["Sen'jin Village"] and by["Sen'jin Village"].how == "dot", "a texture index without GetPOITextureCoords: our dot")
  _G.GetPOITextureCoords = function(i) return 0.1 * i, 0.1 * i + 0.1, 0, 0.1 end
  P.dirty("places")
  H.placeAll(NS)
  for _, it in ipairs(P.view.places.items) do by[it.name] = it end
  check(by["Sen'jin Village"].how == "poi:5", "a texture index with GetPOITextureCoords: the POI sheet (" .. tostring(by["Sen'jin Village"].how) .. ")")
  -- Tirisfal: Brill from the client, Scarlet Monastery's entrance from the data
  local ctx = H.placeAll(NS, { mapID = 1420 })
  by = {}
  for _, it in ipairs(P.view.places.items) do by[it.name] = it end
  check(by["Brill"] ~= nil and by["Scarlet Monastery"] ~= nil, "Tirisfal: Brill (client) and the Scarlet Monastery entrance (data)")
  local sm = by["Scarlet Monastery"]
  check(sm and math.abs(sm.x - 0.826) < 1e-6 and math.abs(sm.y - 0.338) < 1e-6, "the entrance where the data puts it (82.6, 33.8)")
  check(sm and sm.kind == "entrance" and has({ sm.tip[2].text }, "Dungeon entrance") and has({ sm.tip[3].text }, "Candle's data"),
    "the entrance says what it is and where it is from")
  -- the client already has it: not twice
  local GI = C_AreaPoiInfo.GetAreaPOIInfo
  C_AreaPoiInfo.GetAreaPOIForMap = function(map) return map == 1420 and { 201, 202 } or {} end
  C_AreaPoiInfo.GetAreaPOIInfo = function(map, id)
    if id == 202 then return { areaPoiID = 202, name = "Scarlet Monastery", position = vec(0.826, 0.338) } end
    return GI(map, id)
  end
  P.dirty("places")
  H.placeAll(NS, { mapID = 1420 })
  local n = 0
  for _, it in ipairs(P.view.places.items) do if it.name == "Scarlet Monastery" then n = n + 1 end end
  check(n == 1, "a POI of the same name: the data's entrance left out (" .. n .. ")")
  -- the calls missing: the data's entrances alone
  _G.C_AreaPoiInfo = nil
  P.dirty("places")
  H.placeAll(NS, { mapID = 1420 })
  check(P.view.places.n == 1 and P.view.places.items[1].name == "Scarlet Monastery", "no C_AreaPoiInfo: the data's entrance only")
  check(P.log.places.exists:find("no C_AreaPoiInfo", 1, true) ~= nil, "the log says the call is missing")
  -- a raid entrance: Skin's raid symbol when found, else our dot in the raid colour
  local list = P.entrances(1420)
  check(#list == 1 and list[1].kind == "dungeon", "P.entrances(1420): Scarlet Monastery only")
end

---------------------------------------------------------------------------------------------------------------
-- 7. Spirit healers only while dead
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  local asked = 0
  _G.C_DeathInfo = { GetGraveyardsForMap = function(map)
    asked = asked + 1
    if map ~= 1411 then return {} end
    return { { name = "Razor Hill graveyard", position = vec(0.50, 0.45), textureIndex = 3 },
      { name = "Far graveyard", position = vec(0.20, 0.80) } }
  end }
  local dead = false
  _G.UnitIsDeadOrGhost = function(u) return u == "player" and dead end
  H.placeAll(NS)
  check(P.view.graves.n == 0 and asked == 0, "alive: not asked, nothing drawn")
  check(P.log.graves.last:find("alive", 1, true) ~= nil, "the log says alive")
  dead = true
  client.fire("PLAYER_DEAD")
  H.placeAll(NS)
  check(P.view.graves.n == 2 and asked == 1, "dead: two spirit healers (" .. P.view.graves.n .. ")")
  check(P.view.graves.items[1].tip[1].text == "Razor Hill graveyard", "hover: the graveyard's name")
  H.placeAll(NS)
  check(asked == 1, "kept while nothing changed (no second call)")
  dead = false
  client.fire("PLAYER_ALIVE")
  H.placeAll(NS)
  check(P.view.graves.n == 0, "alive again: gone")
  _G.C_DeathInfo = nil
  dead = true
  P.dirty("graves")
  H.placeAll(NS)
  check(P.view.graves.n == 0 and P.log.graves.exists:find("no C_DeathInfo", 1, true) ~= nil, "the call missing: nothing, and said")
end

---------------------------------------------------------------------------------------------------------------
-- 8. Switches, typed readers, the commands, no hover where clicks cannot pass
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot({ noClickPass = true })
  local P = NS.People
  H.install(NS)
  client.slash("look")
  group({ { unit = "party1", name = "A", class = "MAGE", map = 1411, x = 0.3, y = 0.3 } })
  H.placeAll(NS)
  local fr = P.view.group.items[1] and P.view.group.items[1].frame
  check(fr and rawget(fr, "mouse") == false and fr.scripts.OnEnter == nil, "no SetMouseClickEnabled: no mouse at all, no hover script")
  check(P.probe.mouse:find("no mouse", 1, true) ~= nil and P.probe.mouse:find("SetMouseClickEnabled no", 1, true) ~= nil,
    "the probe says so and which mouse calls a frame has (" .. P.probe.mouse .. ")")
  -- switches
  check(P.setLayer("bogus", true) == false, "an unknown layer is refused")
  H.dirty["people.flight"] = 0
  local heardKey
  P.listen(function(k) heardKey = k end)
  check(P.setLayer("flight", false) == true and P.layer("flight") == false, "flight switched off")
  check(NS.settings().people.flight == false, "saved under settings.people")
  check((H.dirty["people.flight"] or 0) == 1 and heardKey == "flight", "a switch asks for a placing and tells the listeners")
  client.slash("people group off")
  H.placeAll(NS)
  check(P.layer("group") == false and P.view.group.n == 0, "/candle people group off: no dots")
  check(P.log.group.last == "switched off", "the log says switched off")
  client.slash("people group on")
  client.slash("people off")
  check(P.on() == false, "/candle people off")
  H.placeAll(NS)
  check(P.view.group.n == 0 and P.view.places.n == 0, "everything off")
  client.slash("people on")
  check(P.on() == true, "/candle people on")
  H.placeAll(NS)
  check(P.view.group.n == 1, "back on: the dot")
  -- typed readers: bad saved values heal to the defaults
  NS.settings().people = { on = "yes", group = 3, flight = false }
  check(P.on() == true and P.layer("group") == true and P.layer("flight") == false, "bad saved values read as the defaults")
  check(NS.settings().people.on == nil and NS.settings().people.group == nil, "and are removed")
  NS.settings().people = "broken"
  check(P.on() == true and type(NS.settings().people) == "table", "a broken table is rebuilt")
  client.chat = {}
  client.slash("people nonsense")
  check(client.said("/candle people | on | off") ~= nil, "an unknown word gives the usage")
  client.chat = {}
  client.slash("people")
  check(client.said("people and places on Candle's map: on (") ~= nil, "/candle people alone: the switches")
  client.chat = {}
  peopleStatus()
  check(client.said("Layer host: NS.Window.mapLayer: 4 layers registered") ~= nil, "the status: the host")
  check(client.said("Drawn 1") ~= nil, "the status gives what was drawn")
  check(client.said("atlases:") ~= nil and client.said("events:") ~= nil, "the status lists the atlases and the events")
end

---------------------------------------------------------------------------------------------------------------
-- 9. Every call missing: nothing drawn, no error
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  _G.GetNumGroupMembers, _G.IsInRaid = nil, nil
  C_Map.GetPlayerMapPosition = nil
  C_TaxiMap.GetTaxiNodesForMap = nil
  _G.C_AreaPoiInfo, _G.C_DeathInfo, _G.UnitIsDeadOrGhost, _G.UnitFactionGroup = nil, nil, nil, nil
  local okP, err = pcall(H.placeAll, NS, { mapID = 1411 })
  check(okP, "placing with every call missing raises nothing: " .. tostring(err))
  check(P.view.group.n == 0, "no group count call: no dots")
  check(P.probe.group:find("none", 1, true) ~= nil, "the probe says no group count call")
  client.chat = {}
  local okS = pcall(peopleStatus)
  check(okS and #client.chat >= 6, "the status prints with every call missing")
  local okN = pcall(H.placeAll, NS, { mapID = nil })
  check(okN and P.view.flight.n == 0, "no map shown: nothing")
end

-- counts the widget calls made on the objects given (frames and textures) from now on
local WIDGET_CALLS = { "SetPoint", "ClearAllPoints", "SetSize", "SetAtlas", "SetTexture", "SetVertexColor", "SetTexCoord",
  "SetDesaturated", "SetAlpha", "Show", "Hide", "SetFrameLevel", "SetText", "SetTextColor" }
local function countCalls(objs)
  local c = { n = 0, by = {} }
  local skip = {}
  for _, h in pairs(H.holders) do skip[h] = true end     -- the host's own holders (H.placeAll shows them)
  for _, o in ipairs(objs) do
    if skip[o] then o = {} end
    for _, m in ipairs(WIDGET_CALLS) do
      local orig = o[m]
      if type(orig) == "function" then
        rawset(o, m, function(...) c.n = c.n + 1 c.by[m] = (c.by[m] or 0) + 1 return orig(...) end)
      end
    end
  end
  return c
end

---------------------------------------------------------------------------------------------------------------
-- 11. M2: the POI sheet's coordinates from C_Minimap.GetPOITextureCoords too
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  _G.GetPOITextureCoords = nil
  _G.C_Minimap = { GetPOITextureCoords = function(i) return 0.1 * i, 0.1 * i + 0.1, 0, 0.1 end }
  _G.C_AreaPoiInfo = { GetAreaPOIForMap = function(map) return map == 1411 and { 102 } or {} end,
    GetAreaPOIInfo = function(map, id) return { areaPoiID = 102, name = "Sen'jin Village", position = vec(0.55, 0.74), textureIndex = 5 } end }
  P.dirty("places")
  H.placeAll(NS)
  local it = P.view.places.items[1]
  check(it and it.how == "poi:5", "M2: C_Minimap.GetPOITextureCoords is used when the global is missing (" .. tostring(it and it.how) .. ")")
  check(P.probe.poiCoords:find("C_Minimap.GetPOITextureCoords", 1, true) ~= nil, "M2: the probe names the call that answered")
  _G.C_Minimap = nil
end

---------------------------------------------------------------------------------------------------------------
-- 12. M5: past the cap the nodes kept are the known ones, and known nodes are drawn above the others
---------------------------------------------------------------------------------------------------------------
do
  rawset(_G, "KC_WIDGET_LEVELS", true)
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  client.state.taxi[1411] = {}
  local db = KoboldsCandleDB
  local key = NS.charKey()
  db.chars[key] = db.chars[key] or {}
  db.chars[key].taxi, db.chars[key].taxiBy = {}, "state"
  local alt = {}
  for i = 1, 70 do
    db.collect.taxi[1000 + i] = "Node " .. i .. ";1411;" .. (i * 1.2) .. ";50"
    if i > 65 then db.chars[key].taxi[1000 + i] = true else alt[1000 + i] = true end
  end
  db.chars["Alt-Stand In"] = { side = "H", taxi = alt, taxiBy = "state" }
  P.dirty("flight")
  H.placeAll(NS)
  H.holder("people.flight"):SetFrameLevel(10)
  H.placeAll(NS)
  local v = P.view.flight
  local known, lvKnown, lvOff = 0, nil, nil
  for _, it in ipairs(v.items) do
    if it.known then known = known + 1 lvKnown = it.frame.frameLevel else lvOff = it.frame.frameLevel end
  end
  check(v.n == 60, "M5: 70 nodes, 60 drawn (the cap) (" .. v.n .. ")")
  check(known == 5, "M5: all five known nodes are among those drawn (" .. known .. ")")
  check(type(lvKnown) == "number" and type(lvOff) == "number" and lvKnown > lvOff,
    "M5: a known node's frame is above a node not learned (" .. tostring(lvKnown) .. " > " .. tostring(lvOff) .. ")")
  rawset(_G, "KC_WIDGET_LEVELS", nil)
end

---------------------------------------------------------------------------------------------------------------
-- 12b. Review fix 2026-11-24 (P2-035): a saved set of flight points counts only when it was read from an open flight
-- map by the rule that can be trusted (chars[k].taxiBy == "state", as Travel's env.taxi). A set without the mark is
-- from the old rule, which listed every node, the other faction's included: it is not believed, for this character
-- or for another character of the same side.
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  client.state.taxi[1411] = {
    { nodeID = 23, name = "Orgrimmar, Durotar", faction = 1, position = { x = 0.45, y = 0.10 }, isUndiscovered = false },
    { nodeID = 80, name = "Alliance Outpost", faction = 2, position = { x = 0.70, y = 0.80 }, isUndiscovered = false } }
  local db = KoboldsCandleDB
  db.collect.taxi[55] = "Razor Hill;1411;52.4;43.1"
  local key = NS.charKey()
  db.chars[key] = db.chars[key] or {}
  -- old sets, no mark: this character's lists the Alliance node, an alt of this side lists it too
  db.chars[key].taxi, db.chars[key].taxiBy = { [23] = true, [80] = true }, nil
  db.chars["Alt-Stand In"] = { side = "H", taxi = { [55] = true, [80] = true } }
  local function drawn()
    P.dirty("flight")
    H.placeAll(NS)
    local by = {}
    for _, it in ipairs(P.view.flight.items) do by[it.name] = it end
    return by
  end
  local by = drawn()
  check(by["Alliance Outpost"] == nil, "old set: the other side's node an unmarked set lists is not drawn")
  check(by["Razor Hill"] == nil, "old set: an alt's unmarked set does not vouch for a node's side")
  check(P.log.flight.last:find("no flight map read for this character yet", 1, true) ~= nil,
    "old set: the log says no flight map was read for this character (" .. P.log.flight.last .. ")")
  -- with the client's own sides the Horde node is drawn, and not as known
  _G.Enum = { FlightPathFaction = { Neutral = 0, Horde = 1, Alliance = 2 } }
  by = drawn()
  check(by["Orgrimmar, Durotar"] ~= nil and by["Orgrimmar, Durotar"].known == false and by["Alliance Outpost"] == nil,
    "old set: Orgrimmar is drawn from the client's nodes, not as known; the Alliance node stays out")
  local said = by["Orgrimmar, Durotar"] and by["Orgrimmar, Durotar"].tip[2] and by["Orgrimmar, Durotar"].tip[2].text or ""
  check(not tostring(said):find("you know", 1, true), "old set: the hover does not say \"you know this flight point\" (" .. tostring(said) .. ")")
  _G.Enum = nil
  -- the alt's set read by the new rule: it vouches again
  db.chars["Alt-Stand In"].taxi, db.chars["Alt-Stand In"].taxiBy = { [55] = true }, "state"
  by = drawn()
  check(by["Razor Hill"] ~= nil and by["Alliance Outpost"] == nil, "new set on the alt: Razor Hill's side is known again")
  -- this character's set read by the new rule: known
  db.chars[key].taxi, db.chars[key].taxiBy = { [23] = true }, "state"
  by = drawn()
  check(by["Orgrimmar, Durotar"] ~= nil and by["Orgrimmar, Durotar"].known == true, "new set on this character: Orgrimmar is known")
end

---------------------------------------------------------------------------------------------------------------
-- 13. M6: an unchanged re-place makes no widget call; the group ticker allocates nothing while nobody moves
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  client.state.taxi[1411] = { { nodeID = 23, name = "Orgrimmar, Durotar", faction = 1, position = { x = 0.45, y = 0.10 } } }
  local key = NS.charKey()
  KoboldsCandleDB.chars[key] = KoboldsCandleDB.chars[key] or {}
  KoboldsCandleDB.chars[key].taxi, KoboldsCandleDB.chars[key].taxiBy = { [23] = true }, "state"
  -- four members, each answering the same vector every time (the client's own answer is not ours to count)
  local vs = { party1 = vec(0.30, 0.30), party2 = vec(0.40, 0.40), party3 = vec(0.50, 0.50), party4 = vec(0.60, 0.60) }
  group({ { unit = "party1", name = "A", class = "MAGE", map = 1411, x = 0.3, y = 0.3 },
    { unit = "party2", name = "B", class = "PRIEST", map = 1411, x = 0.4, y = 0.4 },
    { unit = "party3", name = "C", class = "ROGUE", map = 1411, x = 0.5, y = 0.5 },
    { unit = "party4", name = "D", class = "DRUID", map = 1411, x = 0.6, y = 0.6 } })
  local GP = C_Map.GetPlayerMapPosition
  C_Map.GetPlayerMapPosition = function(map, u) if vs[u] and map == 1411 then return vs[u] end return GP(map, u) end
  -- the stand-in's class names made once (the client's own strings are not ours to count)
  local cls = { party1 = { "Mage", "MAGE" }, party2 = { "Priest", "PRIEST" }, party3 = { "Rogue", "ROGUE" }, party4 = { "Druid", "DRUID" } }
  local UC = _G.UnitClass
  _G.UnitClass = function(u) local c = cls[u] if c then return c[1], c[2] end return UC(u) end
  H.placeAll(NS)
  check(P.view.group.n == 4 and P.view.flight.n == 1, "four members and one flight master drawn")
  local c = countCalls(made)
  H.placeAll(NS)
  check(c.n == 0, "M6: placing again with nothing changed: no widget call (" .. c.n .. ")")
  -- one member moves: only that dot is moved, nothing is dressed again
  vs.party2 = vec(0.42, 0.40)
  c.n, c.by = 0, {}
  H.placeAll(NS)
  check(c.n == 2 and c.by.SetPoint == 1 and c.by.ClearAllPoints == 1,
    "M6: one member moved: one ClearAllPoints and one SetPoint, nothing else (" .. c.n .. ")")
  -- the ticker while nobody moves: no allocation of ours (measured against the same run with the group layer off)
  H.live = true
  client.run(1.0, 0.2)
  -- People's own ticker alone (its OnUpdate run 100 times at 0.2 s), the JIT off while measuring: LuaJIT's traces
  -- are garbage-collected objects and would count as allocation
  local drv = P.driverFrame()
  local function measure()
    local fn = drv and drv.scripts.OnUpdate
    if type(fn) ~= "function" then return 0 end
    if jit then jit.off() jit.flush() end
    collectgarbage("collect")
    collectgarbage("stop")
    local a = collectgarbage("count")
    for _ = 1, 100 do fn(drv, 0.2) end
    local b = collectgarbage("count")
    collectgarbage("restart")
    if jit then jit.on() end
    return b - a
  end
  local t0, d0 = P.ticks, H.dirty["people.group"] or 0
  local on = measure()
  local ticks = P.ticks - t0
  check((H.dirty["people.group"] or 0) == d0, "M6: 100 idle ticks ask for no placing (" .. ((H.dirty["people.group"] or 0) - d0) .. ")")
  P.setLayer("group", false)
  local off = measure()
  P.setLayer("group", true)
  local per = (on - off) / math.max(ticks, 1)
  io.stdout:write(string.format("people_mock: idle group ticker: %d ticks, %.2f KB with the layer on, %.2f KB off: %.3f KB a tick\n",
    ticks, on, off, per))
  check(ticks >= 95, "about 100 ticks in 20 s (" .. ticks .. ")")
  check(per < 0.05, string.format("M6: the idle group ticker allocates (almost) nothing: %.3f KB a tick", per))
end

---------------------------------------------------------------------------------------------------------------
-- 14. M11: a frame whose parts cannot be made is not made again on every place
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  group({ { unit = "party1", name = "A", class = "MAGE", map = 1411, x = 0.3, y = 0.3 } })
  local CF = _G.CreateFrame
  local nMade = 0
  _G.CreateFrame = function(kind, name, parent, ...)
    local fr = CF(kind, name, parent, ...)
    if parent == H.holder("people.group") then
      nMade = nMade + 1
      rawset(fr, "CreateTexture", function() error("no texture for the test") end)
    end
    return fr
  end
  H.placeAll(NS)
  for _ = 1, 5 do H.placeAll(NS) end
  _G.CreateFrame = CF
  check(nMade <= 1, "M11: one failed frame, not one more on every place (" .. nMade .. ")")
  client.chat = {}
  peopleStatus()
  check(client.said("could not be made") ~= nil, "M11: the status says the frames could not be made")
end

---------------------------------------------------------------------------------------------------------------
-- 15. M12: hover text from the cursor's place (no mouse on our frames), the quest mark's tooltip wins; name labels
---------------------------------------------------------------------------------------------------------------
do
  local NS = boot()
  local P = NS.People
  H.install(NS)
  client.slash("look")
  local T = { lines = {}, shown = false, owner = nil }
  function T.SetOwner(self, o) self.owner, self.lines = o, {} end
  function T.ClearLines(self) self.lines = {} end
  function T.AddLine(self, text) self.lines[#self.lines + 1] = text end
  function T.Show(self) self.shown = true end
  function T.Hide(self) self.shown = false end
  function T.IsShown(self) return self.shown end
  function T.GetOwner(self) return self.owner end
  _G.GameTooltip = T
  group({ { unit = "party1", name = "Arwen", class = "MAGE", map = 1411, x = 0.40, y = 0.30 } })
  local ctx = H.placeAll(NS)
  local it = P.view.group.items[1]
  -- the stand-in's frames all stand at left 100, top 500, scale 1
  local cur = { 0, 0 }
  _G.GetCursorPosition = function() return cur[1], cur[2] end
  cur[1], cur[2] = 100 + it.px + 2, 500 - it.py - 1
  client.run(0.3)
  check(T.shown and T.owner == it.frame and T.lines[1] == "Arwen", "M12: the cursor over a member's dot: its hover text (" .. tostring(T.lines[1]) .. ")")
  -- a quest mark under the cursor shows its own tooltip: Candle's does not take it back
  local mark = {}
  T:SetOwner(mark)
  T:AddLine("A quest mark")
  T:Show()
  client.run(0.3)
  check(T.owner == mark and T.lines[1] == "A quest mark", "M12: the quest mark's tooltip wins over the member's line")
  T:Hide()
  client.run(0.3)
  check(T.shown and T.owner == it.frame, "M12: the mark's tooltip gone, the cursor still on the dot: the member's line again")
  cur[1], cur[2] = 100 + it.px + 40, 500 - it.py
  client.run(0.3)
  check(not T.shown, "M12: the cursor off the dot: Candle's tooltip hidden")
  T:SetOwner(mark) T:Show()
  client.run(0.3)
  check(T.shown and T.owner == mark, "M12: a tooltip that is not Candle's is never hidden by it")
  T:Hide()
  _G.GetCursorPosition = nil
  cur[1], cur[2] = 100 + it.px, 500 - it.py
  local okH = pcall(client.run, 0.3)
  check(okH and not T.shown, "M12: no GetCursorPosition: no hover text, no error")
  -- name labels: on in a party by default, anchored to the dot
  local lab = P.labelOf(it.frame)
  check(lab and lab.shown == true and lab.text == "Arwen", "M12: the member's name beside the dot in a party (auto)")
  check(lab and lab.point and lab.point[1] == "LEFT" and lab.point[2] == it.frame and lab.point[3] == "RIGHT",
    "M12: the label is anchored to the dot's right edge (no width estimate)")
  local m = {}
  for i = 1, 10 do m[i] = { unit = "raid" .. i, name = "R" .. i, class = "WARRIOR", map = 1411, x = 0.05 * i, y = 0.5 } end
  group(m, true)
  H.placeAll(NS)
  local rl = P.labelOf(P.view.group.items[1].frame)
  check(rl and rl.shown == false, "M12: auto: no names in a raid")
  client.slash("people names on")
  H.placeAll(NS)
  check(rl.shown == true and rl.text == P.view.group.items[1].name, "M12: /candle people names on: names in a raid too")
  client.slash("people names off")
  H.placeAll(NS)
  check(rl.shown == false, "M12: /candle people names off: no names")
  check(NS.settings().people.names == "off", "M12: saved as settings.people.names")
  NS.settings().people.names = 7
  check(P.names() == "auto" and NS.settings().people.names == nil, "M12: a bad saved value reads as auto and is removed")
end

---------------------------------------------------------------------------------------------------------------
-- 10. The file: Lua 5.1 as the game runs it, no automation call
---------------------------------------------------------------------------------------------------------------
do
  local h = assert(io.open(dir .. "/People.lua", "r"))
  local src = h:read("*a")
  h:close()
  check(not src:find("%f[%w_]goto%f[^%w_]") and not src:find("bit%."), "no goto, no bit library")
  for _, name in ipairs({ "SetSuperTrackedQuestID", "AcceptQuest", "CompleteQuest", "AddQuestWatch", "SetUserWaypoint",
    "TakeTaxiNode", "PortGraveyard", "RetrieveCorpse", "RepopMe", "SetOverrideBinding" }) do
    check(not src:find(name, 1, true), "People.lua never calls " .. name)
  end
  check(not src:find("OnClick", 1, true) and not src:find("OnMouseDown", 1, true), "no click script anywhere")
end

io.stdout:write(string.format("people_mock: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
