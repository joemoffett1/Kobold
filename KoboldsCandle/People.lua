-- Kobold's Candle: people and places on Candle's own map (wave B, PEOPLE; notes/people.md). Built 2026-11-20,
-- off-game tests only: NOT seen in game. The owner, 2026-11-20: "I cant see allies or my dead body on the map so it
-- doesn't currently function 100% as the game map" (the body is Window.lua's; the allies and the places are here).
--
-- Nine layers, each drawn through the window's layer host (NS.Window.mapLayer, contract of wave B, RULES.md): Candle
-- makes no frame on the map of its own accord. Without the host nothing is drawn and the status says so.
--   group    party and raid members: a class coloured dot per member, name in the hover text
--            (C_Map.GetPlayerMapPosition(map, "partyN" / "raidN"); refreshed at most 5 times a second while the
--            window is shown and someone is in the group, and on the roster events)
--   graves   spirit healers while the character is dead (C_DeathInfo.GetGraveyardsForMap)
--   flight   flight masters: what the client lists for the map shown (C_TaxiMap.GetTaxiNodesForMap), the nodes the
--            collector recorded (collect.taxi), and the shipped data's when DB.lua offers them (DB.flightPoints:
--            the client's TaxiNodes, KoboldDB's DataFlight.lua since 2026-11-21); the ones this character knows (chars[...].taxi, read at a flight master) at full strength,
--            the rest dimmer
--   places   towns and dungeon entrances: the client's area POIs (C_AreaPoiInfo.GetAreaPOIForMap / GetAreaPOIInfo),
--            drawn with the POI's own atlas or texture index when it gives one; and the data's dungeon and raid
--            entrances (DB.zone(...).entrance) where the client gave none of the same name
--   rares    possible rare and rare elite spawns from the Monsters tab, off by default
--   services innkeepers, bankers, repair and trainers from the NPC tab's shared zone scan, off by default
-- The canvas asks P.doorsAt on a plain left click. No frame here takes the mouse (review M12: a
-- frame that takes motion steals the quest mark's hover and the map's zone highlight); the hover text comes from the
-- cursor's place (P.hoverCheck) and yields to any other tooltip, and a member's name can stand beside the dot
-- (/candle people names auto|on|off). Nothing is done when nothing changed (M6): the group is re-placed only when a
-- member moved or changed, a frame is dressed only when its look changed and moved only when its place changed.
--
--   NS.People.LAYERS                    { key, label, def, level, cap } in menu order
--   NS.People.layers() -> { [key] = bool }   the saved switches (each layer's own; the master switch is .on)
--   NS.People.setLayer(key, on) -> bool  saves one switch (false for an unknown key) and asks the window to place it
--   NS.People.on() / setOn(v)           the master switch (/candle people on|off)
--   NS.People.shows(key)                master and layer both on (and, for graves, the character dead)
--   NS.People.listen(fn)                fn(key) after a switch changed (a window menu can repaint its ticks)
--   NS.People.read(key, mapID) -> items { x, y (0..1), name, tip = rows, art = {...}, ... }   what would be drawn
--   NS.People.place(key, holder, ctx) / build / hide    the layer host's callbacks (contract: RULES.md)
--   NS.People.register() -> ok, why     registers the layers with NS.Window.mapLayer (once)
--   NS.People.view[key]                 what the last place drew: { map, items = { {name, x, y, px, py, how} }, n }
--   NS.People.log[key]                  { call, exists, last, drawn, placed }: read by statusLines
--   NS.People.statusLines() -> lines    the status, one layer a line and a few lines about the host (read by the
--                                       tests; the word /candle people status was removed on 2026-12-13, M1-055)
--   NS.People.names() / labelOf(frame)  the names switch ("auto" | "on" | "off") / a dot's name label (tests)
--   NS.People.hoverCheck([off])         the hover text from the cursor's place (the ticker runs it)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local P = type(NS.People) == "table" and NS.People or {}
NS.People = P

local type, pairs, ipairs, pcall, tostring, tonumber, floor, min = type, pairs, ipairs, pcall, tostring, tonumber,
  math.floor, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end
local function say(text) if isFn(NS.print) then NS.print(text) end end
local function pct(v) return floor(v * 1000 + 0.5) / 10 end

---------------------------------------------------------------------------------------------------------------
-- The layers and their switches (settings.people, typed readers only)
---------------------------------------------------------------------------------------------------------------

-- level: over the marks' level (contract). The marks are +1 .. +201, the open quest's flags +210, the body +230, the
-- character's own marker +250 (Window.lua): members just under the character, spirit healers under the body, and
-- flight masters and towns at the canvas's own level, under the quest marks (places to know, not things to do).
P.LAYERS = {
  { key = "group", label = "Party and raid members", def = true, level = 240, cap = 40 },
  { key = "graves", label = "Spirit healers (while dead)", def = true, level = 220, cap = 20 },
  { key = "flight", label = "Flight masters", def = true, level = 0, cap = 60 },
  { key = "places", label = "Towns and dungeon entrances", def = true, level = 0, cap = 80 },
}
-- Flags as in WikiPlaceData.ROLE_FLAGS. Letter and colour both identify a service on the map.
local creatureLayers = {
  { key = "innkeepers", label = "Innkeepers", role = "Innkeeper", flag = 128, glyph = "I", colour = { 0.12, 0.64, 0.41 } },
  { key = "bankers", label = "Bankers", role = "Banker", flag = 256, glyph = "B", colour = { 0.88, 0.60, 0.09 } },
  { key = "repair", label = "Repair", role = "Repair", flag = 16384, glyph = "R", colour = { 0.82, 0.34, 0.16 } },
  { key = "trainers", label = "Trainers", role = "Trainer", flag = 16, glyph = "T", colour = { 0.21, 0.50, 0.90 } },
  { key = "rares", label = "Rares", cap = 32, colour = { 0.95, 0.46, 0.94 } },
}
for _, l in ipairs(creatureLayers) do
  l.def, l.level, l.cap = false, 0, l.cap or 100
  P.LAYERS[#P.LAYERS + 1] = l
end
local LAYER = {}
for _, l in ipairs(P.LAYERS) do LAYER[l.key] = l end
P.WORDS = { group = "group", party = "group", raid = "group", members = "group", graves = "graves", grave = "graves",
  spirit = "graves", healers = "graves", flight = "flight", taxi = "flight", flights = "flight", places = "places",
  towns = "places", poi = "places", entrances = "places", dungeons = "places" }

P.EVERY = 0.2                 -- at most 5 placings of the group a second while the window is shown
P.SIZE = { party = 14, raid = 12, flight = 16, flightOff = 14, places = 18, entrance = 16, graves = 18 }
P.DOT = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"
-- Area POIs and spirit healers only. Use a textureIndex and crop supplied by this client together.
-- The character's own body uses a standalone headstone (M1-103).
P.POI_FILE = "Interface\\Minimap\\POIIcons"
-- Atlases tried for the group's dots and the flight masters, first found wins. NONE of these names is recorded on
-- Forever (PLAN.md): they are probed through Skin.atlasOk and our own dot is drawn when every one is missing.
P.ATLAS = {
  party = { "WhiteCircle-RaidBlips", "PlayerPartyBlip" },
  raid = { "WhiteDotCircle-RaidBlips", "WhiteCircle-RaidBlips", "PlayerRaidBlip" },
  flight = { "TaxiNode_Neutral", "Taxi_Frame_Green", "FlightMaster" },
  flightOff = { "TaxiNode_Undiscovered", "Taxi_Frame_Gray" },
}
-- Our own colours when the client gives none (the class colours every client of this age uses; the game's own table
-- wins when it is there: C_ClassColor.GetClassColor, then RAID_CLASS_COLORS)
P.CLASS_RGB = { WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
  ROGUE = { 1.00, 0.96, 0.41 }, PRIEST = { 1.00, 1.00, 1.00 }, SHAMAN = { 0.00, 0.44, 0.87 },
  MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1.00, 0.49, 0.04 } }
P.INK = { member = { 0.85, 0.85, 0.85 }, flight = { 0.45, 0.85, 0.35 }, flightOff = { 0.62, 0.60, 0.55 },
  town = { 0.95, 0.80, 0.35 }, entrance = { 0.70, 0.55, 1.00 }, raid = { 1.00, 0.45, 0.30 }, grave = { 0.70, 0.88, 1.00 },
  dim = { 0.66, 0.60, 0.47 } }
P.OFF_ALPHA = 0.45            -- a flight point this character has not learned

local mem = {}
local function S()
  local s
  if isFn(NS.settings) then
    local ok, t = pcall(NS.settings)
    if ok and isTable(t) then s = t end
  end
  s = s or mem
  if isFn(NS.rdObj) then return NS.rdObj(s, "people") end
  if not isTable(s.people) then s.people = {} end
  return s.people
end
local function rdBool(t, k, d)
  if isFn(NS.rdBool) then return NS.rdBool(t, k, d) end
  local v = t[k]
  if type(v) ~= "boolean" then return d end
  return v
end

function P.on() return rdBool(S(), "on", true) == true end
function P.layer(key)
  local l = LAYER[key]
  if not l then return false end
  return rdBool(S(), key, l.def) == true
end
function P.layers()
  local out = {}
  for _, l in ipairs(P.LAYERS) do out[l.key] = P.layer(l.key) end
  return out
end

local listeners = {}
function P.listen(fn) if isFn(fn) then listeners[#listeners + 1] = fn end end
local function signal(key) for _, fn in ipairs(listeners) do pcall(fn, key) end end

function P.hostKey(key) return "people." .. tostring(key) end

local cache = {}                      -- key -> { sig, items } for the layers that do not move by themselves
local function dirty(key)
  cache[key] = nil
  local W = NS.Window
  if isTable(W) and isFn(W.layerDirty) then pcall(W.layerDirty, P.hostKey(key)) end
end
P.dirty = dirty
local function dirtyAll() for _, l in ipairs(P.LAYERS) do dirty(l.key) end end

function P.setLayer(key, on)
  if not LAYER[key] then return false end
  S()[key] = on == true
  dirty(key)
  signal(key)
  return true
end
function P.setOn(v)
  S().on = v == true
  dirtyAll()
  signal("on")
  return P.on()
end

---------------------------------------------------------------------------------------------------------------
-- What the client answered (the status command reads it)
---------------------------------------------------------------------------------------------------------------

local function newLog(callName)
  return { call = callName, exists = "not asked yet", last = "not asked yet", drawn = 0, placed = 0, art = "not drawn yet" }
end
P.log = {
  group = newLog("C_Map.GetPlayerMapPosition(map, partyN / raidN)"),
  graves = newLog("C_DeathInfo.GetGraveyardsForMap(map)"),
  flight = newLog("C_TaxiMap.GetTaxiNodesForMap(map) + collect.taxi"),
  places = newLog("C_AreaPoiInfo.GetAreaPOIForMap(map) + GetAreaPOIInfo"),
}
local log = P.log
for _, l in ipairs(creatureLayers) do
  log[l.key] = newLog("WikiPlaceData.scan(map)")
  P.WORDS[l.key] = l.key
end
P.view = {}
P.probe = { mouse = "no frame made yet", colours = "not asked yet", group = "not asked yet", dead = "not asked yet",
  poiCoords = "not asked yet", side = "not asked yet", factionEnum = "not asked yet", host = "not tried yet" }
local probe = P.probe

-- A position answer (an object with GetXY, or x / y) -> x, y in 0..1, or nil (outside, 0, 0, nothing)
function P.posOf(pos)
  if not isTable(pos) then return nil end
  local x, y
  if isFn(pos.GetXY) then
    local ok, a, b = pcall(pos.GetXY, pos)
    if ok then x, y = a, b end
  end
  x, y = tonumber(x) or tonumber(pos.x), tonumber(y) or tonumber(pos.y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil end
  return x, y
end
local posOf = P.posOf

---------------------------------------------------------------------------------------------------------------
-- Group members
---------------------------------------------------------------------------------------------------------------

-- The unit words, made once (the ticker reads them 5 times a second: no string is built per tick)
local UNITS = { raid = {}, party = {} }
for i = 1, 40 do UNITS.raid[i] = "raid" .. i end
for i = 1, 4 do UNITS.party[i] = "party" .. i end

-- { raid = bool, n = members counting the character, how } (GetNumGroupMembers, else the old two counts). The SAME
-- table is answered every time (M6: nothing allocated per tick); the probe's text is made again only on a change.
local gi, giSaid = { raid = false, n = 0, how = nil }, { n = false }
function P.groupInfo()
  local raid, n, how = false, 0, nil
  local IR = rawget(_G, "IsInRaid")
  if isFn(IR) then
    local ok, v = pcall(IR)
    raid = ok and v == true
  end
  local GN = rawget(_G, "GetNumGroupMembers")
  if isFn(GN) then
    local ok, v = pcall(GN)
    if ok then n, how = tonumber(v) or 0, "GetNumGroupMembers" else how = "GetNumGroupMembers raised" end
  else
    local GR, GP = rawget(_G, "GetNumRaidMembers"), rawget(_G, "GetNumPartyMembers")
    local okR, r = false, nil
    if isFn(GR) then okR, r = pcall(GR) end
    if okR and (tonumber(r) or 0) > 0 then
      raid, n, how = true, tonumber(r), "GetNumRaidMembers"
    elseif isFn(GP) then
      local okP, p = pcall(GP)
      local pn = okP and tonumber(p) or 0
      n, how = pn > 0 and pn + 1 or 0, "GetNumPartyMembers"
    else
      how = "none (no GetNumGroupMembers, GetNumRaidMembers or GetNumPartyMembers)"
    end
  end
  gi.raid, gi.n, gi.how = raid, n, how
  if giSaid.raid ~= raid or giSaid.n ~= n or giSaid.how ~= how then
    giSaid.raid, giSaid.n, giSaid.how = raid, n, how
    probe.group = how .. ": " .. n .. (raid and " (raid)" or (n > 0 and " (party)" or ""))
  end
  return gi
end

-- How many unit words to ask about: a raid's raid1 .. raidN (the character among them, left out later), a party's
-- party1 .. party(N - 1) (N counts the character). At most 40 / 4.
local function unitCount(info)
  local n = tonumber(info.n) or 0
  if info.raid then return min(n, 40) end
  return min(n - 1, 4)
end
-- The unit words (logic, for the tests): a new list
function P.groupUnits(info)
  local out = {}
  if not isTable(info) then return out end
  local list = info.raid and UNITS.raid or UNITS.party
  for i = 1, unitCount(info) do out[#out + 1] = list[i] end
  return out
end

local function unitIsMe(u)
  local UU = rawget(_G, "UnitIsUnit")
  if isFn(UU) then
    local ok, v = pcall(UU, u, "player")
    if ok then return v == true end
  end
  local UN = rawget(_G, "UnitName")
  if isFn(UN) then
    local ok1, a = pcall(UN, u)
    local ok2, b = pcall(UN, "player")
    if ok1 and ok2 and a ~= nil then return a == b end
  end
  return false
end

-- A class colour: the game's (C_ClassColor.GetClassColor, RAID_CLASS_COLORS), else ours. -> { r, g, b }, source.
-- The same table is answered while the colour stays the same (M6: a member is rebuilt only when what shows changed).
local colourKept = {}
local function keepColour(token, r, g, b)
  local c = colourKept[token]
  if c and c[1] == r and c[2] == g and c[3] == b then return c end
  c = { r, g, b }
  colourKept[token] = c
  return c
end
function P.classColour(token)
  if type(token) ~= "string" then return P.INK.member, "none (no class)" end
  local CC = rawget(_G, "C_ClassColor")
  if isTable(CC) and isFn(CC.GetClassColor) then
    local ok, c = pcall(CC.GetClassColor, token)
    if ok and isTable(c) then
      local r, g, b = tonumber(c.r), tonumber(c.g), tonumber(c.b)
      if (not r) and isFn(c.GetRGB) then
        local okC, a1, a2, a3 = pcall(c.GetRGB, c)
        if okC then r, g, b = tonumber(a1), tonumber(a2), tonumber(a3) end
      end
      if r and g and b then probe.colours = "C_ClassColor.GetClassColor" return keepColour(token, r, g, b), probe.colours end
    end
  end
  local RC = rawget(_G, "RAID_CLASS_COLORS")
  if isTable(RC) and isTable(RC[token]) then
    local c = RC[token]
    local r, g, b = tonumber(c.r), tonumber(c.g), tonumber(c.b)
    if r and g and b then probe.colours = "RAID_CLASS_COLORS" return keepColour(token, r, g, b), probe.colours end
  end
  probe.colours = "ours (no C_ClassColor.GetClassColor, no RAID_CLASS_COLORS)"
  return P.CLASS_RGB[token] or P.INK.member, probe.colours
end

local function unitText(fnName, u)
  local fn
  if fnName == "UnitName" then fn = rawget(_G, "UnitName")
  elseif fnName == "UnitClass" then fn = rawget(_G, "UnitClass")
  elseif fnName == "UnitLevel" then fn = rawget(_G, "UnitLevel") end
  if not isFn(fn) then return nil end
  local ok, a, b = pcall(fn, u)
  if not ok then return nil end
  return a, b
end
local function unitFlag(which, u)
  local fn
  if which == "exists" then fn = rawget(_G, "UnitExists")
  elseif which == "connected" then fn = rawget(_G, "UnitIsConnected")
  elseif which == "dead" then fn = rawget(_G, "UnitIsDeadOrGhost") end
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, u)
  if not ok then return nil end
  return v == true
end

-- M6: one record per unit word, rebuilt (item, hover rows, strings) only when what shows for the member changed;
-- the position is updated in place. The list answered is the SAME table every time (read it at once, keep nothing).
local members = {}             -- unit -> { item, name, className, token, level, conn, dead, raid, colour }
local groupList = {}
local groupMap = false
local WHITE = { 1, 1, 1 }

local function member(u, raid)
  local name = unitText("UnitName", u)
  local className, token = unitText("UnitClass", u)
  local level = tonumber((unitText("UnitLevel", u)))
  local conn, dead = unitFlag("connected", u), unitFlag("dead", u)
  local colour = P.classColour(token)
  local c = members[u]
  if c and c.name == name and c.className == className and c.token == token and c.level == level and c.conn == conn
      and c.dead == dead and c.raid == raid and c.colour == colour then
    return c, false
  end
  local shown = type(name) == "string" and name or u
  local tip = { { text = shown, colour = colour } }
  local line = {}
  if level and level > 0 then line[#line + 1] = "Level " .. level end
  if type(className) == "string" and className ~= "" then line[#line + 1] = className end
  if #line > 0 then tip[#tip + 1] = { text = table.concat(line, " "), colour = WHITE } end
  if conn == false then tip[#tip + 1] = { text = "Offline", colour = P.INK.dim } end
  if dead == true then tip[#tip + 1] = { text = "Dead", colour = P.INK.dim } end
  tip[#tip + 1] = { text = raid and "In your raid" or "In your party", colour = P.INK.dim }
  c = { name = name, className = className, token = token, level = level, conn = conn, dead = dead, raid = raid,
    colour = colour, item = { x = 0, y = 0, unit = u, name = shown, class = token, colour = colour, raid = raid, tip = tip,
      kind = raid and "raid" or "party" } }
  members[u] = c
  return c, true
end

local function noGroup(mapID, why)
  local changed = #groupList > 0 or groupMap ~= mapID
  for i = #groupList, 1, -1 do groupList[i] = nil end
  groupMap = mapID
  if log.group.last ~= why then log.group.last = why end
  return groupList, changed
end

-- -> items (the same list each time), changed (anything that shows differs from the last read)
local function readGroup(mapID)
  local lg = log.group
  local CM = rawget(_G, "C_Map")
  local has = isTable(CM) and isFn(CM.GetPlayerMapPosition)
  lg.exists = has and "yes" or "no (no C_Map.GetPlayerMapPosition)"
  local info = P.groupInfo()
  if info.n <= 0 then return noGroup(mapID, info.how == "GetNumGroupMembers" and "not in a group (GetNumGroupMembers)"
    or ("not in a group (" .. tostring(info.how) .. ")")) end
  if not has then return noGroup(mapID, "the position call is missing") end
  if type(mapID) ~= "number" then return noGroup(mapID, "no map shown") end
  local changed = groupMap ~= mapID
  groupMap = mapID
  local n = 0
  local list = info.raid and UNITS.raid or UNITS.party
  local GP = CM.GetPlayerMapPosition
  for i = 1, unitCount(info) do
    local u = list[i]
    if unitFlag("exists", u) ~= false and not unitIsMe(u) then
      local ok, pos = pcall(GP, mapID, u)
      local x, y = nil, nil
      if ok then x, y = posOf(pos) end
      if x then
        local c, new = member(u, info.raid)
        local it = c.item
        if new or it.x ~= x or it.y ~= y then it.x, it.y, changed = x, y, true end
        n = n + 1
        if groupList[n] ~= it then groupList[n], changed = it, true end
      end
    end
  end
  for i = #groupList, n + 1, -1 do groupList[i], changed = nil, true end
  if changed or lg.last == "not asked yet" then
    local said = {}
    for i = 1, min(unitCount(info), 6) do
      local u = list[i]
      local here = false
      for j = 1, n do if groupList[j].unit == u then here = groupList[j] end end
      said[#said + 1] = u .. " " .. (here and (pct(here.x) .. ", " .. pct(here.y)) or "nothing")
    end
    lg.last = "map " .. mapID .. ": " .. (#said > 0 and table.concat(said, "; ") or "nobody asked")
  end
  return groupList, changed
end
P.readGroup = function(mapID) local items, changed = readGroup(mapID) return items, changed end

---------------------------------------------------------------------------------------------------------------
-- Spirit healers (while dead)
---------------------------------------------------------------------------------------------------------------

function P.isDead()
  local fn = rawget(_G, "UnitIsDeadOrGhost")
  if not isFn(fn) then probe.dead = "no UnitIsDeadOrGhost" return nil end
  local ok, v = pcall(fn, "player")
  if not ok then probe.dead = "UnitIsDeadOrGhost raised" return nil end
  probe.dead = "UnitIsDeadOrGhost: " .. tostring(v == true)
  return v == true
end

-- The POI sheet's coordinates for a texture index, or nil. M2: the global GetPOITextureCoords, else the modern
-- client's C_Minimap.GetPOITextureCoords (neither is recorded on Forever; the status names the one that answered).
local function poiCoords(index)
  index = tonumber(index)
  if not index or index <= 0 then return nil end
  local CMn = rawget(_G, "C_Minimap")
  local tries = { { rawget(_G, "GetPOITextureCoords"), "GetPOITextureCoords" },
    { isTable(CMn) and CMn.GetPOITextureCoords or nil, "C_Minimap.GetPOITextureCoords" } }
  local any = false
  for _, t in ipairs(tries) do
    if isFn(t[1]) then
      any = true
      local ok, a, b, c, d = pcall(t[1], index)
      a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
      -- Refuse a collapsed or out-of-bounds rectangle and the entire sheet.
      if ok and a and b and c and d and 0 <= a and a < b and b <= 1 and 0 <= c and c < d and d <= 1
        and (b - a < 1 or d - c < 1) then
        probe.poiCoords = t[2]
        return { a, b, c, d }
      end
      probe.poiCoords = t[2] .. " gave nothing for " .. index
    end
  end
  if not any then probe.poiCoords = "no GetPOITextureCoords, no C_Minimap.GetPOITextureCoords (texture indexes not drawn)" end
  return nil
end

local function readGraves(mapID)
  local lg = log.graves
  local CD = rawget(_G, "C_DeathInfo")
  local has = isTable(CD) and isFn(CD.GetGraveyardsForMap)
  lg.exists = has and "yes" or "no (no C_DeathInfo.GetGraveyardsForMap)"
  local dead = P.isDead()
  if dead ~= true then lg.last = "not asked: " .. (dead == false and "alive" or probe.dead) return {} end
  if not has then lg.last = "the call is missing" return {} end
  if type(mapID) ~= "number" then lg.last = "no map shown" return {} end
  local ok, list = pcall(CD.GetGraveyardsForMap, mapID)
  if not ok then lg.last = "map " .. mapID .. ": raised " .. tostring(list) return {} end
  if not isTable(list) then lg.last = "map " .. mapID .. ": " .. tostring(list) return {} end
  local items = {}
  for _, g in ipairs(list) do
    if isTable(g) then
      local x, y = posOf(g.position)
      if x then
        local name = type(g.name) == "string" and g.name ~= "" and g.name or "Spirit healer"
        local tip = { { text = name }, { text = "Spirit healer: where you can come back to life", colour = P.INK.dim } }
        items[#items + 1] = { x = x, y = y, name = name, tip = tip, kind = "graves", coords = poiCoords(g.textureIndex),
          index = g.textureIndex }
      end
    end
  end
  lg.last = "map " .. mapID .. ": " .. #list .. " graveyard" .. (#list == 1 and "" or "s") .. ", " .. #items .. " with a place"
  return items
end

---------------------------------------------------------------------------------------------------------------
-- Flight masters
---------------------------------------------------------------------------------------------------------------

local function mySide()
  local fn = rawget(_G, "UnitFactionGroup")
  if not isFn(fn) then probe.side = "no UnitFactionGroup" return nil end
  local ok, v = pcall(fn, "player")
  if ok and (v == "Horde" or v == "Alliance") then probe.side = v return v end
  probe.side = "UnitFactionGroup gave " .. tostring(v)
  return nil
end

-- The other side's value in the client's own Enum.FlightPathFaction, or nil when the client has no such table (the
-- nodes' faction numbers are then not read: which number is which side is not recorded on Forever)
local function otherFactionValue(side)
  local E = rawget(_G, "Enum")
  local F = isTable(E) and E.FlightPathFaction or nil
  if not isTable(F) then probe.factionEnum = "no Enum.FlightPathFaction (other side's nodes not told apart)" return nil end
  probe.factionEnum = "Enum.FlightPathFaction"
  if side == "Horde" then return tonumber(F.Alliance) end
  if side == "Alliance" then return tonumber(F.Horde) end
  return nil
end

local function splitSemi(s)
  local out = {}
  for part in (tostring(s) .. ";"):gmatch("([^;]*);") do out[#out + 1] = part end
  return out
end

-- The recorded nodes (collect.taxi[nodeID] = "name;uiMapID;x;y", percent), the character's known set
-- (chars[key].taxi = { [nodeID] = true }) and (M4) the nodes ANY character of this side has learned (chars[k].side
-- "H" / "A" and chars[k].taxi): a node one of them learned is of this side or neutral. Read from the saved table:
-- data the collector wrote, no game call. -> nodes, known, haveKnown, sameSide
-- A character's set counts only when chars[k].taxiBy == "state": read from an open flight map by the rule that can be
-- trusted (Game.noteTaxi, P2-035; the same rule as Travel's env.taxi). A set without the mark is from the old rule,
-- which listed every node, the other faction's included: it is ignored here, this character's and an alt's alike
-- (an alt never logged in again is never cleaned, so the mark is the only guard). Review fix 2026-11-24.
local function recorded(sideWord)
  local nodes, known, haveKnown, same = {}, {}, false, {}
  if not isFn(NS.saved) then return nodes, known, haveKnown, same end
  local ok, db = pcall(NS.saved)
  if not ok or not isTable(db) then return nodes, known, haveKnown, same end
  local letter = sideWord == "Horde" and "H" or (sideWord == "Alliance" and "A" or nil)
  if letter and isTable(db.chars) then
    for _, c in pairs(db.chars) do
      if isTable(c) and c.side == letter and c.taxiBy == "state" and isTable(c.taxi) then
        for id, v in pairs(c.taxi) do if v == true and tonumber(id) then same[tonumber(id)] = true end end
      end
    end
  end
  local c = isTable(db.collect) and db.collect.taxi or nil
  if isTable(c) then
    for id, line in pairs(c) do
      local nid = tonumber(id)
      if nid and type(line) == "string" then
        local p = splitSemi(line)
        local map, x, y = tonumber(p[2]), tonumber(p[3]), tonumber(p[4])
        if map and x and y then nodes[nid] = { id = nid, name = p[1] ~= "" and p[1] or nil, map = map, x = x / 100, y = y / 100 } end
      end
    end
  end
  local key = isFn(NS.charKey) and NS.charKey() or nil
  local ch = key and isTable(db.chars) and db.chars[key] or nil
  if isTable(ch) and ch.taxiBy == "state" and isTable(ch.taxi) then
    haveKnown = true
    for id, v in pairs(ch.taxi) do if v == true and tonumber(id) then known[tonumber(id)] = true end end
  end
  return nodes, known, haveKnown, same
end

-- Merging (logic, exported for the tests): live = the client's nodes for this map { nodeID, name, position, faction },
-- rec = recorded { [id] = { id, name, map, x, y } }, ship = the data's { { id, name, map, x, y (percent), side } },
-- known = { [id] = true } (this character), same = { [id] = true } (learned by a character of this side).
-- M4: a node is drawn when its side is known to be this one or neutral: the client's Enum.FlightPathFaction says so
-- (live nodes, otherValue given), the data's side says so, a character of this side learned it, or THIS character
-- learned it. A node whose side cannot be told is left out (counted as unsure).
-- M5: the known nodes come FIRST, so a cap keeps them (the drawing raises them above the others by frame level).
-- -> items, counts { live, rec, ship, other, unsure }
function P.mergeFlight(mapID, live, rec, ship, known, side, otherValue, same)
  known, same = isTable(known) and known or {}, isTable(same) and same or {}
  local byId, items, n = {}, {}, { live = 0, rec = 0, ship = 0, other = 0, unsure = 0 }
  local mine = side == "Horde" and "H" or (side == "Alliance" and "A" or nil)
  local other = side == "Horde" and "A" or (side == "Alliance" and "H" or nil)
  local shipSide = {}
  for _, r in ipairs(isTable(ship) and ship or {}) do
    local id = isTable(r) and tonumber(r.id) or nil
    if id then shipSide[id] = r.side end
  end
  -- true: this side or neutral; "other": the other side; false: not known
  local function sideOf(id)
    if known[id] == true or same[id] == true then return true end
    local s = shipSide[id]
    if s ~= nil and (s == "both" or (mine and s == mine)) then return true end
    if s ~= nil and other and s == other then return "other" end
    return false
  end
  local function add(id, name, x, y, src)
    if byId[id] then return end
    local it = { id = id, name = name or ("Flight point " .. tostring(id)), x = x, y = y, src = src, known = known[id] == true,
      kind = "flight" }
    byId[id] = it
    items[#items + 1] = it
  end
  for _, node in ipairs(isTable(live) and live or {}) do
    local id = isTable(node) and tonumber(node.nodeID) or nil
    if id then
      local x, y = posOf(node.position)
      local s = otherValue ~= nil and (tonumber(node.faction) == otherValue and "other" or true) or sideOf(id)
      if known[id] == true then s = true end
      if s == "other" then
        n.other = n.other + 1
        byId[id] = false
      elseif s == false then
        n.unsure = n.unsure + 1
        byId[id] = false
      elseif x then
        add(id, type(node.name) == "string" and node.name or nil, x, y, "the game's map")
        n.live = n.live + 1
      end
    end
  end
  for id, r in pairs(isTable(rec) and rec or {}) do
    if byId[id] == nil and r.map == mapID and r.x and r.y and r.x >= 0 and r.x <= 1 and r.y >= 0 and r.y <= 1 then
      local s = sideOf(id)
      if s == true then
        add(id, r.name, r.x, r.y, "recorded at a flight master or on this map")
        n.rec = n.rec + 1
      elseif s == "other" then n.other = n.other + 1 byId[id] = false
      else n.unsure = n.unsure + 1 byId[id] = false end
    end
  end
  for _, r in ipairs(isTable(ship) and ship or {}) do
    local id = isTable(r) and tonumber(r.id) or nil
    if id and byId[id] == nil and r.map == mapID and tonumber(r.x) and tonumber(r.y) then
      if other and r.side == other and known[id] ~= true then n.other = n.other + 1
      else
        add(id, r.name, tonumber(r.x) / 100, tonumber(r.y) / 100, "Candle's data")
        n.ship = n.ship + 1
      end
    end
  end
  table.sort(items, function(a, b) if a.known ~= b.known then return a.known end return a.id < b.id end)  -- known first
  return items, n
end

local function readFlight(mapID)
  local lg = log.flight
  local TM = rawget(_G, "C_TaxiMap")
  local has = isTable(TM) and isFn(TM.GetTaxiNodesForMap)
  local D = NS.DB
  local hasShip = isTable(D) and isFn(D.flightPoints)
  lg.exists = (has and "yes" or "no (no C_TaxiMap.GetTaxiNodesForMap)") .. "; shipped data: "
    .. (hasShip and "DB.flightPoints" or "none (DB.flightPoints not there)")
  if type(mapID) ~= "number" then lg.last = "no map shown" return {} end
  local live = nil
  local liveSaid = "not asked"
  if has then
    local ok, v = pcall(TM.GetTaxiNodesForMap, mapID)
    if ok and isTable(v) then live, liveSaid = v, #v .. " node" .. (#v == 1 and "" or "s")
    elseif ok then liveSaid = tostring(v) else liveSaid = "raised " .. tostring(v) end
  end
  local ship = nil
  if hasShip then
    local ok, v = pcall(D.flightPoints, mapID)
    if ok and isTable(v) then ship = v end
  end
  local side = mySide()
  local rec, known, haveKnown, same = recorded(side)
  local items, n = P.mergeFlight(mapID, live, rec, ship, known, side, otherFactionValue(side), same)
  local nk = 0
  for _, it in ipairs(items) do
    if it.known then nk = nk + 1 end
    local tip = { { text = it.name } }
    if it.known then tip[#tip + 1] = { text = "Flight master: you know this flight point", colour = P.INK.flight }
    elseif haveKnown then tip[#tip + 1] = { text = "Flight master: not learned yet", colour = P.INK.dim }
    else tip[#tip + 1] = { text = "Flight master: open a flight map once to check learned routes", colour = P.INK.dim } end
    it.tip = tip
  end
  lg.last = "map " .. mapID .. ": the client " .. liveSaid .. ", drawn from it " .. n.live .. ", recorded " .. n.rec
    .. ", data " .. n.ship .. ", the other side's left out " .. n.other
    .. ", side not known " .. n.unsure .. (n.unsure > 0 and " (left out: no character of your side has learned them)" or "")
    .. "; known " .. nk
    .. (haveKnown and "" or " (no flight map read for this character yet)")
  return items
end

---------------------------------------------------------------------------------------------------------------
-- Towns and dungeon entrances
---------------------------------------------------------------------------------------------------------------

local entranceCache = {}
-- The data's dungeon, raid and battleground entrances on one map:
-- { { name, x, y (0..1), kind = "dungeon" | "raid" | "battleground" } }
function P.entrances(mapID)
  if type(mapID) ~= "number" then return {} end
  local hit = entranceCache[mapID]
  if hit then return hit end
  local out = {}
  local D = NS.DB
  if isTable(D) and isFn(D.zones) and isFn(D.zone) then
    local ok, keys = pcall(D.zones)
    for _, k in ipairs(ok and isTable(keys) and keys or {}) do
      local okZ, z = pcall(D.zone, k)
      local e = okZ and isTable(z) and z.entrance or nil
      if isTable(e) and tonumber(e.map) == mapID and tonumber(e.x) and tonumber(e.y)
          and (z.kind == "battleground" or ((z.kind == "dungeon" or z.kind == "raid")
            and (not NS.WikiDungeon or (isFn(NS.WikiDungeon.keyOf) and NS.WikiDungeon.keyOf(k))))) then
        out[#out + 1] = { name = z.name or k, x = tonumber(e.x) / 100, y = tonumber(e.y) / 100, kind = z.kind, key = k }
      end
    end
  end
  table.sort(out, function(a, b) return tostring(a.name) < tostring(b.name) end)
  entranceCache[mapID] = out
  return out
end

-- Keep the client's art and coordinates for a matching POI. A nearby town can share the same
-- entrance area. Give only a matching name the page link, never a town found by distance.
local function placeName(name)
  return tostring(name):lower():gsub("^the ", "")
end
function P.mergePlaces(pois, entrances)
  local items, names = {}, {}
  for _, p in ipairs(pois or {}) do
    items[#items + 1] = p
    if type(p.name) == "string" then names[placeName(p.name)] = p end
  end
  for _, e in ipairs(entrances or {}) do
    local it = names[placeName(e.name)]
    local door = e.kind ~= "battleground" and e.key or nil
    if not it then
      local word = e.kind == "raid" and "Raid entrance"
        or (e.kind == "battleground" and "Battleground entrance" or "Dungeon entrance")
      it = { x = e.x, y = e.y, name = e.name, kind = "entrance", raid = e.kind == "raid",
        tip = { { text = e.name }, { text = word, colour = P.INK.dim } } }
      items[#items + 1] = it
    end
    if door then
      it.door = door
      it.tip = it.tip or { { text = it.name } }
      it.tip[#it.tip + 1] = { text = "Click to open the page.", colour = P.INK.dim }
    end
  end
  return items
end

local function readPlaces(mapID)
  local lg = log.places
  local AP = rawget(_G, "C_AreaPoiInfo")
  local hasList = isTable(AP) and isFn(AP.GetAreaPOIForMap)
  local hasInfo = isTable(AP) and isFn(AP.GetAreaPOIInfo)
  lg.exists = (hasList and "GetAreaPOIForMap yes" or "no C_AreaPoiInfo.GetAreaPOIForMap") .. ", "
    .. (hasInfo and "GetAreaPOIInfo yes" or "no GetAreaPOIInfo")
  if type(mapID) ~= "number" then lg.last = "no map shown" return {} end
  local pois, said = {}, "not asked"
  if hasList and hasInfo then
    local ok, ids = pcall(AP.GetAreaPOIForMap, mapID)
    if not ok then said = "raised " .. tostring(ids)
    elseif not isTable(ids) then said = tostring(ids)
    else
      local withPlace, art = 0, 0
      for _, id in ipairs(ids) do
        local okI, info = pcall(AP.GetAreaPOIInfo, mapID, id)
        if okI and isTable(info) then
          local x, y = posOf(info.position)
          if x then
            withPlace = withPlace + 1
            local name = type(info.name) == "string" and info.name ~= "" and info.name or ("Place " .. tostring(id))
            local tip = { { text = name } }
            if type(info.description) == "string" and info.description ~= "" then
              tip[#tip + 1] = { text = info.description, colour = { 1, 1, 1 } }
            end
            local it = { x = x, y = y, name = name, kind = "poi", id = id, tip = tip, index = info.textureIndex }
            local NSk = NS.Skin
            if type(info.atlasName) == "string" and info.atlasName ~= "" and isTable(NSk) and isFn(NSk.atlasOk) and NSk.atlasOk(info.atlasName) then
              it.atlas = info.atlasName
              art = art + 1
            else
              it.coords = poiCoords(info.textureIndex)
              if it.coords then art = art + 1 end
            end
            pois[#pois + 1] = it
          end
        end
      end
      said = #ids .. " POI" .. (#ids == 1 and "" or "s") .. ", " .. withPlace .. " with a place, " .. art .. " with the POI's own picture"
    end
  end
  local ents = P.entrances(mapID)
  local items = P.mergePlaces(pois, ents)
  lg.last = "map " .. mapID .. ": the client " .. said .. "; data entrances " .. #ents .. ", drawn from the data "
    .. (#items - #pois)
  return items
end

local READ = { group = readGroup, graves = readGraves, flight = readFlight, places = readPlaces }

-- Share the NPC tab's scan, including its rules for hidden creatures, hostile NPCs and optional
-- parts. Advance one slice per frame while waiting, even if the shelf is folded or on another tab.
local pending
local function serviceOf(l, row, PD)
  if floor((tonumber(row.flags) or 0) / l.flag) % 2 == 1 then return true end
  if l.key == "trainers" then
    for _, role in ipairs(row.does or {}) do if role == "trainer" then return true end end
  end
  return PD.nameRole(row.name) == l.role:lower()
end

-- The Monsters tab takes the foe rows from this same scan. Ordinary elites and bosses
-- never qualify. Exact spawn positions come from row.pts, which excludes patrol paths.
local function creatureLabel(l, row, PD, side)
  if l.key == "rares" then
    if (row.rank == 2 or row.rank == 4) and PD.standing(row, side) == "foe" then
      return (row.rank == 2 and "Rare elite" or "Rare") .. " · Possible spawn"
    end
  elseif PD.standing(row, side) == "friend" and serviceOf(l, row, PD) then
    local role = l.role
    if row.title and row.title ~= "" and row.title ~= role then
      return row.title:find(role, 1, true) and row.title or (role .. " · " .. row.title)
    end
    return role
  end
end

local function readCreatures(l, mapID, side)
  local PD, lg = NS.WikiPlaceData, log[l.key]
  if not mapID or not (isTable(PD) and isFn(PD.scan)) then lg.last = "no map or reader" return {} end
  if l.key == "rares" then
    local key = "m" .. mapID
    local zone = PD.zone(key)
    if not zone or zone.kind ~= "zone" or PD.WORLD[mapID] or PD.hidden(key) then return {} end
  end
  local scan = PD.scan(mapID)
  lg.exists = scan and "yes" or "no"
  if not scan then return {} end
  if not scan.ready then pending, lg.last = scan, "reading the zone" return {} end
  local items = {}
  for n, row in ipairs(scan.rows) do
    local role = creatureLabel(l, row, PD, side)
    if role then
      local lines = { { text = row.name }, { text = role, colour = l.colour } }
      for i = 1, #row.pts, 2 do
        local x, y = row.pts[i], row.pts[i+1]
        if x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 and x + y > 0 then
          items[#items + 1] = { x = x / 100, y = y / 100, name = row.name, kind = l.key, colour = l.colour, tip = lines }
          if l.key == "rares" then items[#items].order = i * #scan.rows + n end
        end
      end
    end
  end
  -- Try a spot for each creature before drawing repeats for any one of them.
  if l.key == "rares" then table.sort(items, function(a, b) return a.order < b.order end) end
  lg.last = "map " .. mapID .. ", " .. #items .. " points"
  return items
end

for _, l in ipairs(creatureLayers) do
  READ[l.key] = function(mapID, side) return readCreatures(l, mapID, side) end
end

local function stepCreatures()
  local scan = pending
  local active = false
  for _, l in ipairs(creatureLayers) do
    local v = P.view[l.key]
    if v and v.map == scan.map and P.shows(l.key) then active = true break end
  end
  if not active then
    -- The window may hide the map while the shelf's shared scan is still running.
    for _, l in ipairs(creatureLayers) do cache[l.key] = nil end
    pending = nil
    return
  end
  if not scan.ready and not scan.cancelled then
    local ok, more = pcall(scan.step)
    if not ok then
      pending = nil
      if isFn(NS.caught) then NS.caught("map creatures", more) end
      return
    end
    if more then return end
  end
  pending = nil
  for _, l in ipairs(creatureLayers) do if P.shows(l.key) then dirty(l.key) end end
end

-- What one layer would draw on a map now (no frame touched). The layers that do not move by themselves are kept
-- until an event, a switch or another map asks again.
function P.read(key, mapID)
  local fn = READ[key]
  if not fn then return {} end
  if key == "group" then
    local ok, items = pcall(fn, mapID)
    if ok and isTable(items) then return items end
    log.group.last = "failed: " .. tostring(items)
    return {}
  end
  local sig = tostring(mapID) .. (key == "graves" and (";" .. tostring(P.isDead())) or "")
  local side
  if key == "rares" or LAYER[key].glyph then
    local faction = mySide()
    side = faction == "Horde" and "H" or (faction == "Alliance" and "A" or nil)
    sig = sig .. (side or "?")
  end
  local c = cache[key]
  if c and c.sig == sig then return c.items end
  local ok, items = pcall(fn, mapID, side)
  if not ok then log[key].last = "failed: " .. tostring(items) items = {} end
  cache[key] = { sig = sig, items = items }
  return items
end

function P.shows(key)
  if not (P.on() and P.layer(key)) then return false end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Drawing: one pool of frames per layer, children of the holder the window made
---------------------------------------------------------------------------------------------------------------

local pools = {}                      -- key -> { holder, frames = { rec } }

-- M12: NO mouse on any people frame. A frame that takes mouse motion (hover only, clicks passed through) still
-- becomes the mouse focus: the quest mark under it gets no OnEnter, and the map's canvas gets OnLeave, so its zone
-- highlight drops. SetPropagateMouseMotion passes motion to the frame's PARENTS only (our holder, then the map's
-- frame), never to the mark or the canvas beside them, so no mouse call of the client can give both. The hover text
-- comes from the cursor's place instead (P.hoverCheck, below) and the members' names can stand beside their dots.
-- Which mouse calls a frame of ours has is recorded for the status (none is used).
local MOUSE_CALLS = { "SetMouseClickEnabled", "SetMouseMotionEnabled", "SetPropagateMouseMotion", "SetPropagateMouseClicks" }
local function mouseOf(f)
  call(f, "EnableMouse", false)
  if probe.mouse == "no frame made yet" then
    local parts = {}
    for _, m in ipairs(MOUSE_CALLS) do parts[#parts + 1] = m .. " " .. (isFn(f[m]) and "yes" or "no") end
    probe.mouse = "no mouse on people frames (a frame taking the mouse would take the quest marks' hover and the map's"
      .. " zone highlight); hover text from the cursor's place; a frame of ours has " .. table.concat(parts, ", ")
  end
  return false
end

local function tip(owner, rows)
  local K = NS.Skin
  if isTable(K) and isFn(K.tipShow) then pcall(K.tipShow, owner, rows) end
end
local function untip()
  local K = NS.Skin
  if isTable(K) and isFn(K.tipHide) then pcall(K.tipHide) end
end

local function holderLevel(holder)
  local ok, lv = call(holder, "GetFrameLevel")
  return ok and type(lv) == "number" and lv or nil
end

-- M11: a frame whose parts cannot be made is hidden and no other is made for the rest of the session (the status
-- says why); it is never made again on every place.
P.broken = false
local function newFrame(pool)
  if P.broken or not isFn(CreateFrame) then return nil end
  local ok, f = pcall(CreateFrame, "Frame", nil, pool.holder)
  if not ok or not isTable(f) then P.broken = "CreateFrame: " .. tostring(f) return nil end
  local rec = { frame = f, item = false, on = false, lv = false }
  local okR, rim = pcall(f.CreateTexture, f, nil, "ARTWORK", nil, 1)
  local okT, tex = pcall(f.CreateTexture, f, nil, "ARTWORK", nil, 2)
  if not (okR and okT and isTable(rim) and isTable(tex)) then
    P.broken = "CreateTexture: " .. tostring(not okR and rim or (not okT and tex) or "no texture")
    call(f, "Hide")
    return nil
  end
  rec.rim, rec.tex = rim, tex
  call(rim, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  call(tex, "SetPoint", "CENTER", f, "CENTER", 0, 0)
  mouseOf(f)
  call(f, "Hide")
  pool.frames[#pool.frames + 1] = rec
  return rec
end

-- The member's name beside the dot (M12): a text of ours anchored to the dot's right edge (no width estimate)
local labels = setmetatable({}, { __mode = "k" })     -- frame -> its label (the tests read it: P.labelOf)
function P.labelOf(f) return labels[f] end
local function labelFor(rec)
  if rec.label ~= nil then return rec.label or nil end
  rec.label = false
  local K, f, fs = NS.Skin, rec.frame, nil
  if isTable(K) and isFn(K.text) then
    local ok, v = pcall(K.text, f, "num")             -- the outlined small face: readable on the map's art
    if ok and isTable(v) then fs = v end
  end
  if not fs and isFn(f.CreateFontString) then
    local ok, v = pcall(f.CreateFontString, f, nil, "OVERLAY", "GameFontNormalSmall")
    if ok and isTable(v) then fs = v end
  end
  if not fs then return nil end
  call(fs, "SetPoint", "LEFT", f, "RIGHT", 2, 0)
  call(fs, "Hide")
  rec.label, rec.labelText, rec.labelOn, rec.labelCol = fs, false, false, false
  labels[f] = fs
  return fs
end

local function atlasOf(list)
  local K = NS.Skin
  if not (isTable(K) and isFn(K.atlasOk)) then return nil end
  for _, a in ipairs(list or {}) do if K.atlasOk(a) then return a end end
  return nil
end

local function setAtlas(tex, a)
  if not isFn(tex.SetAtlas) then return false end
  return (pcall(tex.SetAtlas, tex, a))
end
local function setFile(tex, file)
  if not isFn(tex.SetTexture) then return false end
  local ok, r = pcall(tex.SetTexture, tex, file)
  return ok and r ~= false
end

-- If applying the crop fails, dress replaces the sheet with a dot.
local function setPoi(tex, coords)
  if not coords or not setFile(tex, P.POI_FILE) then return false end
  local ok, applied = call(tex, "SetTexCoord", coords[1], coords[2], coords[3], coords[4])
  return ok and applied ~= false
end

-- Our own dot: a dark rim and a coloured disc (Art/dot.tga), as the character's fallback marker is drawn
local function ourDot(rec, size, rgb, alpha)
  call(rec.rim, "SetTexCoord", 0, 1, 0, 1)
  setFile(rec.rim, P.DOT)
  call(rec.rim, "SetSize", size, size)
  call(rec.rim, "SetVertexColor", 0.06, 0.05, 0.04, 0.95 * alpha)
  call(rec.rim, "Show")
  call(rec.tex, "SetTexCoord", 0, 1, 0, 1)
  setFile(rec.tex, P.DOT)
  call(rec.tex, "SetSize", size - 4, size - 4)
  call(rec.tex, "SetVertexColor", rgb[1] or 1, rgb[2] or 1, rgb[3] or 1, alpha)
  return "dot"
end

-- Draws one item on its frame. -> how ("atlas:<name>" | "poi:<index>" | "dot")
local function dress(rec, it)
  local f, tex = rec.frame, rec.tex
  local alpha = 1
  local size, how = 16, nil
  call(tex, "SetDesaturated", false)
  call(tex, "SetTexCoord", 0, 1, 0, 1)
  call(rec.rim, "Hide")
  if it.kind == "party" or it.kind == "raid" then
    size = it.kind == "raid" and P.SIZE.raid or P.SIZE.party
    local a = atlasOf(P.ATLAS[it.kind])
    if a and setAtlas(tex, a) then
      call(tex, "SetSize", size, size)
      call(tex, "SetVertexColor", it.colour[1], it.colour[2], it.colour[3], 1)
      how = "atlas:" .. a
    else
      how = ourDot(rec, size, it.colour, 1)
    end
  elseif it.kind == "rares" then
    size = 12
    how = ourDot(rec, size, it.colour, 1)
  elseif LAYER[it.kind] and LAYER[it.kind].glyph then
    local glyph = LAYER[it.kind].glyph
    size = 18
    ourDot(rec, size, it.colour, 1)
    if not rec.glyph and isTable(NS.Skin) and isFn(NS.Skin.text) then
      rec.glyph = NS.Skin.text(f, "num", { 1, 1, 1 }, "OVERLAY")
      call(rec.glyph, "SetPoint", "CENTER", f, "CENTER", 0, 0)
      call(rec.glyph, "SetText", glyph)
    end
    how = "service:" .. glyph
  elseif it.kind == "flight" then
    local key = it.known and "flight" or "flightOff"
    size = P.SIZE[key]
    alpha = it.known and 1 or P.OFF_ALPHA
    local a = atlasOf(P.ATLAS[key])
    if not a and not it.known then a = atlasOf(P.ATLAS.flight) end      -- the known picture, desaturated and dim
    if a and setAtlas(tex, a) then
      call(tex, "SetSize", size, size)
      if not it.known then call(tex, "SetDesaturated", true) end
      call(tex, "SetVertexColor", 1, 1, 1, alpha)
      how = "atlas:" .. a
    else
      how = ourDot(rec, size - 2, it.known and P.INK.flight or P.INK.flightOff, alpha)
    end
  else
    size = it.kind == "entrance" and P.SIZE.entrance or (it.kind == "graves" and P.SIZE.graves or P.SIZE.places)
    if it.atlas and setAtlas(tex, it.atlas) then
      call(tex, "SetSize", size, size)
      call(tex, "SetVertexColor", 1, 1, 1, 1)
      how = "atlas:" .. it.atlas
    elseif setPoi(tex, it.coords) then
      call(tex, "SetSize", size, size)
      call(tex, "SetVertexColor", 1, 1, 1, 1)
      how = "poi:" .. tostring(it.index)
    elseif it.kind == "entrance" then
      local K = NS.Skin
      local r = isTable(K) and isFn(K.resolve) and K.resolve(it.raid and "kind:raid" or "kind:dungeon") or nil
      if isTable(r) and r.how == "atlas" and setAtlas(tex, r.atlas) then
        call(tex, "SetSize", size, size)
        call(tex, "SetVertexColor", 1, 1, 1, 1)
        how = "atlas:" .. r.atlas
      else
        how = ourDot(rec, size - 4, it.raid and P.INK.raid or P.INK.entrance, 1)
      end
    else
      how = ourDot(rec, it.kind == "graves" and size - 2 or size - 6, it.kind == "graves" and P.INK.grave or P.INK.town, 1)
    end
  end
  call(f, "SetSize", size, size)
  call(f, "SetAlpha", 1)
  call(tex, "Show")
  rec.size = size
  -- what was dressed (sameLook compares it: M6, dress on change only)
  rec.dk, rec.dKnown, rec.dAtlas, rec.dRaid, rec.dCoords, rec.dCol = it.kind, it.known == true, it.atlas, it.raid == true,
    it.coords, it.colour
  return how
end

-- the item looks as the frame was last dressed (kind, known, atlas, POI coordinates, colour)
local function sameLook(rec, it)
  if rec.dk ~= it.kind or rec.dKnown ~= (it.known == true) or rec.dAtlas ~= it.atlas or rec.dRaid ~= (it.raid == true) then
    return false
  end
  local c, d = it.coords, rec.dCoords
  if (c == nil) ~= (d == nil) then return false end
  if c and (c[1] ~= d[1] or c[2] ~= d[2] or c[3] ~= d[3] or c[4] ~= d[4]) then return false end
  local a, b = it.colour, rec.dCol
  if (a == nil) ~= (b == nil) then return false end
  if a and (a[1] ~= b[1] or a[2] ~= b[2] or a[3] ~= b[3]) then return false end
  return true
end

function P.build(key, holder)
  local pool = pools[key]
  if pool and pool.holder == holder then return pool end
  pool = { holder = holder, frames = {} }
  pools[key] = pool
  return pool
end

local function viewOf(key)
  local v = P.view[key]
  if not isTable(v) or not isTable(v.items) then v = { map = nil, items = {}, n = 0 } P.view[key] = v end
  return v
end

local function hideRec(rec)
  if rec.on then call(rec.frame, "Hide") rec.on = false end
  rec.item = false
  if rec.label and rec.labelOn then call(rec.label, "Hide") rec.labelOn = false end
end

function P.hide(key, holder)
  local pool = pools[key]
  if not pool then return end
  for _, rec in ipairs(pool.frames) do hideRec(rec) end
  log[key].drawn = 0
  local v = viewOf(key)
  for i = #v.items, 1, -1 do v.items[i] = nil end
  v.map, v.n = nil, 0
end

local function toPixel(ctx, x, y)
  if not isFn(ctx.toPixel) then
    local w, h = tonumber(ctx.w), tonumber(ctx.h)
    if not (w and h) then return nil end
    return x * w, y * h
  end
  local ok, px, py = pcall(ctx.toPixel, x, y)
  if ok and type(px) == "number" and type(py) == "number" then return px, py end
  return nil
end

-- the members' names beside their dots: settings.people.names = "auto" (in a party, not in a raid) | "on" | "off"
P.NAMES = { auto = true, on = true, off = true }
function P.names()
  if isFn(NS.rdEnum) then return NS.rdEnum(S(), "names", "auto", P.NAMES) end
  local v = S().names
  return P.NAMES[v] and v or "auto"
end
local function namesFor(it)
  local n = P.names()
  if n == "on" then return true end
  if n == "off" then return false end
  return it.raid ~= true
end

local function placeLabel(rec, it, on)
  local fs = on and labelFor(rec) or rec.label
  if not fs then return end
  if not on then
    if rec.labelOn then call(fs, "Hide") rec.labelOn = false end
    return
  end
  if rec.labelText ~= it.name then call(fs, "SetText", it.name) rec.labelText = it.name end
  if rec.labelCol ~= it.colour and isTable(it.colour) then
    call(fs, "SetTextColor", it.colour[1] or 1, it.colour[2] or 1, it.colour[3] or 1, 1)
    rec.labelCol = it.colour
  end
  if not rec.labelOn then call(fs, "Show") rec.labelOn = true end
end

-- An innkeeper or trainer is often also a quest giver. Keep the quest clickable and put
-- the service letter at the other end of a short stem. Its foot is the actual spawn point.
-- Repair suppliers tend to stand among trainers, so hang that letter on the other side.
local function covered(ctx, x, y)
  if not ctx.givers then return false end
  x, y = x + ctx.vx, y + ctx.vy
  for _, g in ipairs(ctx.givers) do
    local d = g.size / 2 + 5
    if g.shown and math.abs(x - g.px) < d and math.abs(y - g.py) < d then return true end
  end
  return false
end
local PIN_TRIES = { -1, 2, -2 }   -- servicePin's other spots, as multiples of the first (no table made a call)
local function servicePin(rec, key, px, py, ctx)
  local offset = key == "repair" and 18 or -18
  if py < 28 then offset = 18
  elseif py + 28 > ctx.h then offset = -18
  elseif covered(ctx, px, py + offset) then
    -- the other side, then a stem twice as long on either side: the first spot no quest giver covers (P3-090: in
    -- Orgrimmar the Winter Veil givers stand above the bank and an ambassador below it); all covered: the first
    for _, f in ipairs(PIN_TRIES) do
      local o = f * offset
      local y = py + o
      if y >= 10 and y + 10 <= ctx.h and not covered(ctx, px, y) then offset = o break end
    end
  end
  if rec.offset ~= offset and isTable(NS.Skin) and isFn(NS.Skin.rect) then
    local stem = rec.stem or NS.Skin.rect(rec.frame, { 0.1, 0.08, 0.06 })
    call(stem, "ClearAllPoints")
    call(stem, "SetPoint", "CENTER", rec.frame, "CENTER", 0, offset / 2)
    call(stem, "SetSize", 2, math.abs(offset))
    rec.stem, rec.offset = stem, offset
  end
  return py + (rec.offset or 0)
end

-- Keep actual spawn points. Recheck spacing after projection so zooming reveals more.
local function rareFits(out, drawn, x, y)
  for i = 1, drawn do
    local mark = out[i]
    if (mark.px - x)^2 + (mark.py - y)^2 < 14^2 then return false end
  end
  return true
end

local EMPTY = {}
-- The host's place(holder, ctx): every item of the layer on the map shown, or nothing. M6: a frame is dressed
-- again only when its look changed, moved only when its place changed, shown only when it was hidden; the view
-- tables are kept and filled again (nothing of ours is allocated when nothing changed).
function P.place(key, holder, ctx)
  local lg = log[key]
  if not lg then return 0 end
  local pool = pools[key]
  if not pool or pool.holder ~= holder then pool = P.build(key, holder) end
  lg.placed = lg.placed + 1
  local items = EMPTY
  local on = P.shows(key)
  if on and isTable(ctx) and ctx.shown ~= false then
    items = P.read(key, tonumber(ctx.mapID))
  elseif not on then
    local why = P.on() and "switched off" or "all of /candle people is off"
    if lg.last ~= why then lg.last = why end
  end
  local l = LAYER[key]
  local view = viewOf(key)
  local out = view.items
  local base = holderLevel(holder)
  local drawn, dressed = 0, false
  for _, it in ipairs(items) do
    if drawn >= l.cap then break end
    local px, py = toPixel(ctx, it.x, it.y)
    if px and (key ~= "rares" or rareFits(out, drawn, px, py)) then
      local rec = pool.frames[drawn + 1] or newFrame(pool)
      if not rec then break end
      drawn = drawn + 1
      rec.item = it
      if not rec.how or not sameLook(rec, it) then rec.how = dress(rec, it) dressed = true end
      if l.glyph then py = servicePin(rec, key, px, py, ctx) end
      -- M5: a known flight point above one not learned (frame level, not creation order)
      local lv = base and (base + ((it.kind == "flight" and it.known) and 2 or 1)) or false
      if lv and rec.lv ~= lv then call(rec.frame, "SetFrameLevel", lv) rec.lv = lv end
      if rec.px ~= px or rec.py ~= py or rec.at ~= holder then
        call(rec.frame, "ClearAllPoints")
        call(rec.frame, "SetPoint", "CENTER", holder, "TOPLEFT", px, -py)
        rec.px, rec.py, rec.at = px, py, holder
      end
      if not rec.on then call(rec.frame, "Show") rec.on = true end
      if key == "group" then placeLabel(rec, it, namesFor(it)) end
      local o = out[drawn]
      if not o then o = {} out[drawn] = o end
      o.name, o.x, o.y, o.px, o.py, o.how, o.known, o.kind, o.unit, o.class, o.frame, o.tip = it.name, it.x, it.y, px, py,
        rec.how, it.known, it.kind, it.unit, it.class, rec.frame, it.tip
    end
  end
  for i = drawn + 1, #pool.frames do hideRec(pool.frames[i]) end
  for i = #out, drawn + 1, -1 do out[i] = nil end
  lg.drawn = drawn
  if dressed then
    local hows, hs = {}, {}
    for i = 1, drawn do local h = pool.frames[i].how if h and not hows[h] then hows[h] = true hs[#hs + 1] = h end end
    table.sort(hs)
    if #hs > 0 then lg.art = table.concat(hs, ", ") end
  end
  view.map, view.n = isTable(ctx) and ctx.mapID or nil, drawn
  return drawn
end

---------------------------------------------------------------------------------------------------------------
-- The layer host, the ticker and the events
---------------------------------------------------------------------------------------------------------------

local registered = false
function P.register()
  if registered then return true end
  local W = NS.Window
  if not (isTable(W) and isFn(W.mapLayer)) then
    probe.host = "no NS.Window.mapLayer: nothing of this file is drawn"
    return false, probe.host
  end
  local n = 0
  for _, l in ipairs(P.LAYERS) do
    local key = l.key
    local ok, err = pcall(W.mapLayer, { key = P.hostKey(key), level = l.level,
      build = function(holder) return P.build(key, holder) end,
      place = function(holder, ctx) return P.place(key, holder, ctx) end,
      hide = function(holder) return P.hide(key, holder) end })
    if ok then n = n + 1 else probe.host = "NS.Window.mapLayer raised for " .. key .. ": " .. tostring(err) end
  end
  registered = n > 0
  if n == #P.LAYERS then probe.host = "NS.Window.mapLayer: " .. n .. " layers registered" end
  return registered, probe.host
end
function P.registered() return registered end

-- The group's ticker: an OnUpdate on a frame of ours, gated to P.EVERY, set while the window is shown only. A tick
-- asks the window to place the group layer again when someone is in the group (or a dot is still drawn).
-- M12: the hover text from the cursor's place, our frames taking no mouse. Run by the ticker while the window is
-- shown (5 times a second). A member's, a spirit healer's, a place's or a flight master's lines show only while the
-- game's tooltip is hidden or already Candle's: a quest mark's own tooltip (its OnEnter) always wins, and Candle
-- never hides a tooltip that is not its own. Calls: GetCursorPosition, the holder's GetEffectiveScale / GetLeft /
-- GetTop, GameTooltip:IsShown / GetOwner (each looked up and in pcall; any missing: no hover text, said in the status).
local HOVER_ORDER = { "group", "graves", "places", "flight" }
for _, l in ipairs(creatureLayers) do HOVER_ORDER[#HOVER_ORDER + 1] = l.key end
local hoverFrame, hoverItem
probe.hover = "not tried yet"
local function getN(o, m)
  if not isTable(o) then return nil end
  local f = o[m]
  if not isFn(f) then return nil end
  local ok, v = pcall(f, o)
  if ok and type(v) == "number" then return v end
  return nil
end
local function tipState()
  local T = rawget(_G, "GameTooltip")
  if not (isTable(T) and isFn(T.IsShown) and isFn(T.GetOwner)) then return nil end
  local ok, s = pcall(T.IsShown, T)
  if not ok then return nil end
  if not s then return false, nil end
  local ok2, o = pcall(T.GetOwner, T)
  return true, ok2 and o or nil
end
local function inside(rec, x, y)
  if not (rec and rec.on and rec.item and rec.px) then return false end
  local half = (rec.size or 14) / 2 + 1
  return math.abs(x - rec.px) <= half and math.abs(y - rec.py) <= half
end

-- Only drawn marks in this viewport may answer. Blackrock Depths and Spire share a door.
function P.doorsAt(mapID, px, py)
  local pool, v = pools.places, P.view.places
  if not (px and py and mapID and pool and v and v.map == mapID and P.shows("places")) then return nil end
  local doors
  for i = 1, v.n do
    local rec = pool.frames[i]
    if inside(rec, px, py) and rec.item.door then
      doors = doors or {}
      doors[#doors + 1] = { id = rec.item.door, name = rec.item.name }
    end
  end
  return doors
end

function P.hoverCheck(off)
  local shown, owner = tipState()
  local mine = hoverFrame ~= nil and shown == true and owner == hoverFrame
  if off then
    if mine then untip() end
    hoverFrame = nil
    return nil
  end
  local GC = rawget(_G, "GetCursorPosition")
  if not isFn(GC) then
    probe.hover = "no GetCursorPosition: no hover text (the members' names can stand beside their dots)"
    if mine then untip() end
    hoverFrame = nil
    return nil
  end
  if shown == nil then probe.hover = "GameTooltip:IsShown / GetOwner not there: no hover text" return nil end
  local okC, cx, cy = pcall(GC)
  cx, cy = okC and tonumber(cx) or nil, okC and tonumber(cy) or nil
  local hit = nil
  if cx and cy then
    for _, key in ipairs(HOVER_ORDER) do
      local pool = pools[key]
      if pool and (log[key].drawn or 0) > 0 and getN(pool.holder, "IsVisible") ~= false then
        local h = pool.holder
        local scale = getN(h, "GetEffectiveScale") or 1
        local left, top = getN(h, "GetLeft"), getN(h, "GetTop")
        if left and top and scale > 0 then
          local hx, hy = cx / scale - left, top - cy / scale
          local nearest
          for i = 1, log[key].drawn do
            local rec = pool.frames[i]
            if inside(rec, hx, hy) then
              if not LAYER[key].glyph then hit = rec break end
              -- In the crowded trainer districts, use the nearest pin rather than the first in the list.
              local d = (hx - rec.px)^2 + (hy - rec.py)^2
              if not nearest or d < nearest then nearest, hit = d, rec end
            end
          end
        end
      end
      if hit then break end
    end
    probe.hover = "from the cursor's place (GetCursorPosition)"
  end
  if hit then
    if mine and owner == hit.frame and hoverItem == hit.item then return hit end
    if shown == false or mine then
      tip(hit.frame, hit.item.tip)
      hoverFrame, hoverItem = hit.frame, hit.item
    else
      hoverFrame = nil                     -- another tooltip is up (a quest mark's): it wins
    end
    return hit
  end
  if mine then untip() end
  hoverFrame = nil
  return nil
end

P.ticks = 0
local driver = nil
local function ticking(on)
  if driver == nil then
    driver = false
    if isFn(CreateFrame) then
      local ok, d = pcall(CreateFrame, "Frame")
      if ok and isTable(d) then driver = d end
    end
  end
  if not driver then return false end
  if on then
    local since = 0
    call(driver, "SetScript", "OnUpdate", function(_, dt)
      if pending then stepCreatures() end
      since = since + (tonumber(dt) or 0)
      if since < P.EVERY then return end
      since = 0
      P.ticks = P.ticks + 1
      P.hoverCheck()
      if not P.shows("group") then return end
      local info = P.groupInfo()
      local drawnNow = log.group.drawn or 0
      if info.n <= 0 and drawnNow == 0 then return end
      -- M6: the window is asked to place the group again only when a member moved, came, left or changed; the
      -- read is made on the map the layer was last placed on
      local v = P.view.group
      local map = isTable(v) and v.map or nil
      local changed = true
      if type(map) == "number" then
        local ok, _, ch = pcall(readGroup, map)
        changed = not ok or ch == true
      end
      if changed then
        P.asked = (P.asked or 0) + 1
        local W = NS.Window
        if isTable(W) and isFn(W.layerDirty) then pcall(W.layerDirty, P.hostKey("group")) end
      end
    end)
  else
    call(driver, "SetScript", "OnUpdate", nil)
    P.hoverCheck(true)
  end
  return true
end
P.ticking = ticking
function P.driverFrame() return driver or nil end          -- the tests run its OnUpdate alone

P.EVENTS = {
  group = { "GROUP_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE", "UNIT_CONNECTION" },
  graves = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" },
  flight = { "TAXIMAP_OPENED" },
  places = { "AREA_POIS_UPDATED" },
}
local heard = {}                -- event -> "yes" | "refused"
P.heard = heard

local hooked = false
local function hookUp()
  if hooked then return end
  hooked = true
  for key, list in pairs(P.EVENTS) do
    for _, e in ipairs(list) do
      local k = key
      local okE, took = false, false
      if isFn(NS.on) then
        okE, took = pcall(NS.on, e, function()
          if k == "flight" and isFn(NS.after) then
            -- the collector reads the flight map on the same event; ask again a moment later, once it has written
            cache.flight = nil
            if not NS.after(0.5, function() dirty("flight") end) then dirty("flight") end
          else
            dirty(k)
          end
        end)
      end
      heard[e] = (okE and took) and "yes" or "refused"
    end
  end
  local W = NS.Window
  if isTable(W) and isFn(W.onShown) then
    pcall(W.onShown, function(on)
      ticking(on == true)
      if on then dirty("group") end
    end)
  end
end

---------------------------------------------------------------------------------------------------------------
-- /candle people
---------------------------------------------------------------------------------------------------------------

local function onOff(v) return v and "on" or "off" end

function P.statusLines()
  local out = {}
  out[#out + 1] = "People and places on Candle's map: " .. onOff(P.on()) .. ". Layer host: " .. probe.host .. "."
  local W = NS.Window
  out[#out + 1] = "  layerDirty: " .. ((isTable(W) and isFn(W.layerDirty)) and "yes" or "no")
    .. "; mouse: " .. probe.mouse .. "; hover text: " .. tostring(probe.hover) .. "; names beside the members' dots: "
    .. P.names() .. "; group ticks " .. P.ticks .. " (placings asked " .. (P.asked or 0) .. ")"
  if P.broken then
    out[#out + 1] = "  frames could not be made (" .. tostring(P.broken) .. "): none is made again until /reload"
  end
  for _, l in ipairs(P.LAYERS) do
    local lg = log[l.key]
    out[#out + 1] = "- " .. l.label .. ": " .. onOff(P.layer(l.key)) .. ". Call " .. lg.call .. ": " .. lg.exists
      .. ". Last answer: " .. lg.last .. ". Drawn " .. lg.drawn .. " (placed " .. lg.placed .. " times; art: " .. lg.art .. ")."
  end
  out[#out + 1] = "  group: " .. probe.group .. "; class colours: " .. probe.colours .. "; dead: " .. probe.dead
    .. "; side: " .. probe.side .. "; " .. probe.factionEnum .. "; POI pictures: " .. probe.poiCoords
  local a = {}
  local K = NS.Skin
  for _, list in ipairs({ P.ATLAS.party, P.ATLAS.raid, P.ATLAS.flight, P.ATLAS.flightOff }) do
    for _, name in ipairs(list) do
      if not a[name] then
        a[name] = true
        a[#a + 1] = name .. " " .. ((isTable(K) and isFn(K.atlasOk) and K.atlasOk(name)) and "found" or "missing")
      end
    end
  end
  out[#out + 1] = "  atlases: " .. table.concat(a, ", ")
  local ev = {}
  for _, key in ipairs({ "group", "graves", "flight", "places" }) do
    for _, e in ipairs(P.EVENTS[key]) do ev[#ev + 1] = e .. " " .. (heard[e] or "not tried") end
  end
  out[#out + 1] = "  events: " .. table.concat(ev, ", ")
  return out
end

local function command(rest)
  rest = tostring(rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if rest == "" then
    -- the switches only (the status lines, /candle people status, were removed on 2026-12-13, M1-055)
    local parts = {}
    for _, l in ipairs(P.LAYERS) do
      parts[#parts + 1] = l.label .. " " .. onOff(P.layer(l.key))
    end
    say("people and places on Candle's map: " .. onOff(P.on()) .. " (" .. table.concat(parts, ", ") .. "; names "
      .. P.names() .. "). /candle people on | off | group|flight|places|graves|innkeepers|bankers|repair|trainers|rares on|off | names auto|on|off")
    return
  end
  if rest == "on" or rest == "off" then
    P.setOn(rest == "on")
    say("people and places on Candle's map: " .. onOff(P.on()) .. ".")
    return
  end
  local word, v = rest:match("^(%S+)%s+(%S+)$")
  if word == "names" and P.NAMES[v] then
    S().names = v
    dirty("group")
    signal("names")
    say("names beside the members' dots: " .. P.names() .. (v == "auto" and " (in a party, not in a raid)" or "") .. ".")
    return
  end
  local key = word and P.WORDS[word] or nil
  if key and (v == "on" or v == "off") then
    P.setLayer(key, v == "on")
    say(LAYER[key].label .. ": " .. onOff(P.layer(key)) .. (P.on() and "" or " (all of /candle people is off: /candle people on)") .. ".")
    return
  end
  say("/candle people | on | off | group|flight|places|graves|innkeepers|bankers|repair|trainers|rares on|off | names auto|on|off")
end

if isFn(NS.command) then
  NS.command("people", command, "party and raid members, flight masters, towns and spirit healers on Candle's map: on | off | <layer> on|off")
end

-- At load (Window.lua is loaded before this file) and once more at start-up, in case the host came later
pcall(P.register)
pcall(hookUp)
if isFn(NS.onStart) then NS.onStart(function() P.register() hookUp() end) end
