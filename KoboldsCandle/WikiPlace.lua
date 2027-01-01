-- Kobold's Candle: the Compendium's place pages (ticket M1-043, notes/wiki-place.md). LOGIC ONLY: no game call, no
-- frame. It words what WikiPlaceData.lua reads into the page model Wiki.lua defines; WikiPage.lua draws it. The
-- layout is the HTML prototype's (docs/work/kobolds-compendium/prototype/sections/places.js, tools/shots/places_0.png
-- .. places_2.png, pl_*.png), frozen by the owner: the same blocks in the same order with the same words.
--
--   Page kind "place": id = the zone's map number ("m1422" -> 1422; WikiPlaceData.idOf, the rule SearchView's
--   SV.placeId and the map strip use), or the zone key for a zone with no map ("d2257"). variant = a town's name: the
--   town page inside that zone ("place", 1413, "The Crossroads"). The continents (1415, 1414) and Azeroth (947) open
--   the atlas of that continent.
--   Page kind "places": the section's own page, the atlas (Eastern Kingdoms first).
--
--   WikiPlace.atlas(cmap) / WikiPlace.zoneModel(key, ctx) / WikiPlace.townModel(key, name) -> page model
--   WikiPlace.build(id, variant, ctx) -> page model (the registered build)
--
-- Blocks, in the prototype's order and on its terms:
--   the atlas: the continent picker, numbered map and searchable zones open the zone overview. Separate
--     tabs list zones with travel details, towns by name and zones grouped by their starting level.
--   A dungeon floor's map number (Dire Maul 235 to 240) opens its dungeon's page (WPl.redirect, Wiki.open's redirect).
--   a zone: Overview, Map, Places, Quests, Drops, Creatures, People, Gathering; the info box: the map, The zone
--     (Levels, Side, Continent, Quests), Flight points, Dungeons. No Neighbours row: the prototype has none and the
--     data has no zone adjacency (map rectangles overlap too loosely).
--   a landmark: local services and starts, flights, and the same people on its map. A name-only subzone stays
--     selected in its parent list.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WPl = NS.WikiPlace or {}
NS.WikiPlace = WPl

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local format, concat, floor, min = string.format, table.concat, math.floor, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function W() return NS.Wiki end
local function PD() return NS.WikiPlaceData end
local EMPTY = {}
local DOT = " \194\183 "

WPl.LIMIT = 15
WPl.NONE = "none known"
WPl.LIST_KEEP = 30
-- layout only (the prototype's ICON): the zone's achievement icon beside the title
WPl.ICON = { ["Alterac Mountains"] = "alteracmountains_01", ["Arathi Highlands"] = "arathihighlands_01",
  ["Ashenvale"] = "ashenvale_01", ["Azshara"] = "azshara_01", ["Badlands"] = "badlands_01", ["The Barrens"] = "barrens_01",
  ["Blasted Lands"] = "blastedlands_01", ["Burning Steppes"] = "burningsteppes_01", ["Darkshore"] = "darkshore_01",
  ["Darnassus"] = "darnassus", ["Desolace"] = "desolace", ["Dun Morogh"] = "dunmorogh", ["Durotar"] = "durotar",
  ["Duskwood"] = "duskwood", ["Dustwallow Marsh"] = "dustwallowmarsh", ["Eastern Plaguelands"] = "easternplaguelands",
  ["Elwynn Forest"] = "elwynnforest", ["Felwood"] = "felwood", ["Feralas"] = "feralas",
  ["Hillsbrad Foothills"] = "hillsbradfoothills", ["The Hinterlands"] = "hinterlands_01", ["Ironforge"] = "ironforge",
  ["Loch Modan"] = "lochmodan", ["Mulgore"] = "mulgore_01", ["Redridge Mountains"] = "redridgemountains",
  ["Searing Gorge"] = "searinggorge_01", ["Silithus"] = "silithus_01", ["Silverpine Forest"] = "silverpine_01",
  ["Stonetalon Mountains"] = "stonetalon_01", ["Stranglethorn Vale"] = "stranglethorn_01",
  ["Swamp of Sorrows"] = "swampsorrows_01", ["Tanaris"] = "tanaris_01", ["Thousand Needles"] = "thousandneedles_01",
  ["Tirisfal Glades"] = "tirisfalglades_01", ["Un'Goro Crater"] = "ungorocrater_01",
  ["Western Plaguelands"] = "westernplaguelands_01", ["Westfall"] = "westfall_01", ["Wetlands"] = "wetlands_01",
  ["Winterspring"] = "winterspring" }
function WPl.icon(name)
  local i = WPl.ICON[name]
  return i and ("Interface\\Icons\\achievement_zone_" .. i) or nil
end

-- Instance type belongs to the instance record, even when two entrances
-- share a zone or the page title is a boss or a loot group.
local portals = {
  dungeon = { key="kind:dungeon", instanceKind="dungeon" },
  raid = { key="kind:raid", instanceKind="raid" },
}
function WPl.instanceIcon(raid)
  return raid and portals.raid or portals.dungeon
end

---------------------------------------------------------------------------------------------------------------
-- Small words
---------------------------------------------------------------------------------------------------------------

local function nd() return W().noData() end
local function num(n) return W().num(n) end
local function plural(n, one, many) return num(n) .. " " .. (n == 1 and one or (many or (one .. "s"))) end
function WPl.sideName(s)
  if s == "H" then return "Horde" end
  if s == "A" then return "Alliance" end
  if s == "both" or s == "AH" then return "both sides" end
  return nil
end
-- the prototype's sideText(): the side the game files give a zone or place ("neither" when they give none); nil
-- (no data yet) without the Compendium part's areas
function WPl.sideText(s)
  if s == nil then return nil end
  return WPl.sideName(s) or "neither"
end
local function qside(s) return s == "H" and "Horde" or (s == "A" and "Alliance" or "Both sides") end
-- a level range: "52 to 57"; "..." while it is worked out; nil (no data yet) when nothing gives one
function WPl.lvText(L)
  if L == nil then return "..." end
  if L.none then return nil end
  return W().levels(L.lo, L.hi)
end
local function lvShort(L) return (L and not L.none) and W().levels(L.lo, L.hi) or nil end
local KIND_TAG = { zone = "Zone", dungeon = "Dungeon", raid = "Raid", battleground = "Battleground", category = "Quest category" }
local DOOR_WORD = { dungeon = "Dungeon", raid = "Raid", battleground = "Battleground" }

local function env()
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) then return e end
  end
  return nil
end
local function mySide()
  local e = env()
  return (e and (e.side == "H" or e.side == "A")) and e.side or "A"
end

-- what a person does, from their title and the game's npc flags (the prototype's roleWords)
WPl.FLAG_WORDS = { { 2, "quest giver" }, { 8, "flight master" }, { 16, "trainer" }, { 128, "innkeeper" }, { 256, "banker" } }
local function hasFlag(f, bit) return floor((tonumber(f) or 0) / bit) % 2 == 1 end
WPl.hasFlag = hasFlag
function WPl.roleWords(r)
  local w = {}
  for _, p in ipairs(WPl.FLAG_WORDS) do if hasFlag(r.flags, p[1]) then w[#w + 1] = p[2] end end
  if hasFlag(r.flags, 16384) then w[#w + 1] = "repairs" elseif hasFlag(r.flags, 4) then w[#w + 1] = "vendor" end
  -- no service flag: what the Compendium and Crafts parts say it does (WikiPlaceData's enrich: r.does)
  if #w == 0 and isTable(r.does) then for _, d in ipairs(r.does) do w[#w + 1] = d end end
  if #w == 0 and r.battlemaster then w[#w + 1] = "battlemaster" end
  local t = r.title and (r.title .. (#w > 0 and ", " or "")) or ""
  local s = t .. concat(w, ", ")
  return s ~= "" and s or nil
end
WPl.RANK = { [1] = "elite", [2] = "rare elite", [3] = "boss", [4] = "rare" }
-- Keep both ranges when the recorded levels extend beyond the listed ones.
function WPl.creLevel(r)
  if r.nameOnly and not r.seen then return nil end
  local lo, hi = r.minLevel, r.maxLevel or r.minLevel
  local s = r.seen
  local seen = ""
  if s and (lo == nil or (tonumber(s[1]) or 0) < lo or (tonumber(s[2]) or 0) > (hi or 0)) then
    seen = W().levels(s[1], s[2]) or ""
  end
  local base = W().levels(lo, r.maxLevel)
  if not base and seen == "" then return nil end
  local levels = base and (base .. (seen ~= "" and (" / " .. seen) or "")) or seen
  return levels .. (WPl.RANK[r.rank] and (" " .. WPl.RANK[r.rank]) or "")
end
WPl.SIDE_WORD = { AH = "both sides", A = "Alliance", H = "Horde", none = "hostile" }
function WPl.friendly(r)
  local P = PD()
  local s
  if isTable(P) and isFn(P.sideOfRow) then s = P.sideOfRow(r)
  elseif not r.nameOnly then s = r.sideFixed and "none" or (r.side or "none") end
  -- what the player's own side saw in Forever decides the list (PD.standing): the cell agrees with it (review SF6)
  local e = env()
  local side = e and (e.side == "A" or e.side == "H") and e.side or nil
  if side and isTable(P) and isFn(P.standing) then
    local st, _, seen = P.standing(r, side)
    if seen and st == "friend" and (s == nil or s == "none") then return WPl.SIDE_WORD[side] end
    if seen and st == "foe" and s ~= "none" then return "hostile" end
  end
  return s and WPl.SIDE_WORD[s] or nil
end
-- the player's side, nil when not known yet (the lists' split: PD.standing)
local function playerSide()
  local e = env()
  return (e and (e.side == "H" or e.side == "A")) and e.side or nil
end
WPl.playerSide = playerSide

local function placeLink(key) return { kind = "place", id = PD().idOf(key) } end
local function townLink(zoneId, name) return { kind = "place", id = zoneId, variant = name } end
local function creatureLink(r) return { kind = "creature", id = r.id } end

---------------------------------------------------------------------------------------------------------------
-- Columns (made once)
---------------------------------------------------------------------------------------------------------------

local function nameOf(r) return r.name end
WPl.CREATURE_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 160, flex = 1, value = nameOf },
  { key = "level", title = "Level", kind = "number", min = 70, flex = 0.4, align = "RIGHT",
    value = function(r) return r.minLevel end, text = function(r) return WPl.creLevel(r) or nd() end },
  { key = "friendly", title = "Friendly to", min = 80, flex = 0.4, value = function(r) return WPl.friendly(r) end,
    text = function(r) return WPl.friendly(r) or nd() end },
  { key = "points", title = "Spawns here", kind = "number", width = 76, align = "RIGHT",
    value = function(r) return r.points end, text = function(r) return r.points and num(r.points) or nd() end },
}
WPl.PEOPLE_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 150, flex = 1, value = nameOf },
  { key = "does", title = "What they do", min = 120, flex = 1, value = function(r) return WPl.roleWords(r) or "" end },
  { key = "friendly", title = "Friendly to", min = 70, flex = 0.4, value = function(r) return WPl.friendly(r) end,
    text = function(r) return WPl.friendly(r) or nd() end },
  { key = "level", title = "Level", kind = "number", min = 60, flex = 0.3, align = "RIGHT",
    value = function(r) return r.minLevel end, text = function(r) return WPl.creLevel(r) or nd() end },
}
-- a town's Who is here (the prototype's: Name, What they do, Level; a monster's "what they do" is its side; a person
-- of the other side's: its side, then what it does; one the data gives no side: what it does, else "~ side not known")
function WPl.hereDoes(r)
  local P = PD()
  local st = (isTable(P) and isFn(P.standing)) and P.standing(r, playerSide()) or (r.person and "friend" or "foe")
  if st == "friend" then return WPl.roleWords(r) or "" end
  if st == "theirs" then
    local w = WPl.roleWords(r)
    return (WPl.friendly(r) or "") .. (w and (", " .. w) or "")
  end
  if st == "unknown" then return WPl.roleWords(r) or "side not known" end
  return WPl.friendly(r)
end
WPl.HERE_COLUMNS = {
  { key = "name", title = "Person", kind = "link", min = 132, flex = 1, value = nameOf },
  -- (M1-236) Service's least width 133 (130) and Location 86 wide (89: "56.5, 52.6" needs 54 with its padding):
  -- "Gryphon Master, quest giver, flight master" was newly cut at the smallest window
  { key = "does", title = "Service", min = 133, flex = 1.4, value = WPl.hereDoes },
  { key = "at", title = "Location", width = 86 },
  { key = "starts", title = "Starts", kind = "number", width = 60, align = "RIGHT" },
  { key = "level", title = "Level", kind = "number", width = 64, align = "RIGHT",
    value = function(r) return r.minLevel end, text = function(r) return WPl.creLevel(r) or "" end },
}
WPl.PLACE_COLUMNS = {
  { key = "name", title = "Place", kind = "link", min = 150, flex = 1, value = nameOf },
  { key = "level", title = "Level", kind = "number", width = 76, align = "RIGHT", value = function(r) return r.level end,
    text = function(r) return r.level and tostring(r.level) or nd() end },
  { key = "side", title = "Side", width = 56, value = function(r) return WPl.sideName(r.side) or "" end },
  { key = "at", title = "Where", width = 76, value = function(r)
      if r.x and r.y then return format("%.0f, %.0f", r.x, r.y) end return nil end,
    text = function(r) if r.x and r.y then return format("%.0f, %.0f", r.x, r.y) end return nd() end },
  { key = "has", title = "Has", min = 110, flex = 0.8, value = function(r) return r.has end },
}
local function questName(r) return r.name or ("quest " .. tostring(r.quest)) end
WPl.QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 150, flex = 1.4, value = questName },
  { key = "level", title = "Level", kind = "number", width = 48 },
  { key = "minLevel", title = "Min", kind = "number", width = 40 },
  { key = "giver", title = "Starts with", kind = "link", min = 143, flex = 1, value = function(r) return r.giverName end },
  { key = "start", title = "Start zone", min = 100, flex = .8 },
  { key = "turn", title = "Turn in to", kind = "link", min = 104, flex = .9, drop = 1 },
  { key = "limits", title = "Limits", min = 75, flex = .65, drop = 2 },
  { key = "tag", title = "Kind", min = 58, flex = .4, drop = 3 },
}
WPl.TOWN_QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 137, flex = 1.5, value = questName,
    text = function(r) return (questName(r):gsub(" %(part (%d+) of %d+%)$", DOT .. "%1")) end },
  WPl.QUEST_COLUMNS[2],
  { key = "minimum", title = "Min", kind = "number", width = 38, align = "RIGHT" },
  { key = "giver", title = "Starts with", kind = "link", min = 105, flex = 1, value = function(r) return r.giverName end },
  { key = "zone", title = "Start zone", kind = "link", min = 64, flex = .55, drop = 1 },
  { key = "turnIn", title = "Turn in to", kind = "link", min = 121, flex = 1 },
  { key = "limits", title = "Side / limit", min = 66, flex = .55 },
}
local function itemsText(items)
  local names = {}
  for i, it in ipairs(items or EMPTY) do
    if i > 4 then break end
    local n = PD().itemOf(it)
    names[#names + 1] = n or ("item " .. tostring(it))
  end
  local s = concat(names, ", ")
  if #(items or EMPTY) > 4 then s = s .. " and " .. (#items - 4) .. " more" end
  return s
end
WPl.GATHER_COLUMNS = {
  { key = "name", title = "What", min = 150, flex = 1, value = function(r) return r.name or "a node no table names" end },
  { key = "gives", title = "Gives", min = 150, flex = 1.2, value = function(r) return r.gives end },
  { key = "skill", title = "Skill", kind = "number", width = 52, align = "RIGHT",
    value = function(r) return r.skill end, text = function(r) return r.skill and tostring(r.skill) or (r.fish and "" or nd()) end },
  { key = "spawns", title = "Spawns here", kind = "number", width = 76, align = "RIGHT",
    value = function(r) return r.spawns end, text = function(r) return r.spawns and num(r.spawns) or "" end },
}
local function mins(s)
  s = tonumber(s)
  if not s then return nil end
  return floor(s / 60) .. " min " .. (s % 60) .. " s"
end
WPl.FLIGHT_COLUMNS = {
  { key = "to", title = "Destination", kind = "link", min = 125, flex = 1, value = function(r) return r.toName end },
  { key = "zone", title = "Zone", kind = "link", min = 110, flex = 0.7, value = function(r) return r.zoneName end,
    text = function(r) return r.zoneName or nd() end },
  { key = "time", title = "Duration", kind = "number", width = 96, align = "RIGHT", value = function(r) return r.seconds end,
    text = function(r)
      if not r.seconds then return "" end
      return mins(r.seconds)
    end },
  { key = "cost", title = "Base fare", kind = "money", width = 94, align = "RIGHT", value = function(r) return r.cost end,
    text = function(r) if r.through then return "" end return r.cost and W().money(r.cost) or nd() end },
  { key = "side", title = "Side", width = 83 },
  { key = "yards", title = "Yards", kind = "number", width = 60, drop = 1, align = "RIGHT", value = function(r) return r.yards end,
    text = function(r) if r.through then return "" end return r.yards and num(floor(r.yards + 0.5)) or nd() end },
}
-- Keep travel cells short. The complete names remain searchable and
-- available on hover or keyboard focus, even if a column is dropped.
local function travelCell(names)
  if #names == 0 then return "none" end
  if #names == 1 then return names[1] end
  return names[1] .. " +" .. (#names - 1)
end
local function travelTip(r)
  local lines = {}
  if r.fps then lines[#lines + 1] = "Flight points: " .. r.fps end
  if r.doors then lines[#lines + 1] = "Entrances: " .. r.doors end
  return lines
end
WPl.ZONE_COLUMNS = {
  { key = "name", title = "Zone", kind = "link", min = 130, flex = 0.6, value = nameOf },
  { key = "levels", title = "Levels", min = 70, flex = 0.1, value = function(r) return r.lo or 99 end,
    text = function(r) return WPl.lvText(r.L) or nd() end },
  { key = "side", title = "Side", width = 76, sortable = false, value = function(r) return WPl.sideText(r.side) end,
    text = function(r) return WPl.sideText(r.side) or nd() end },
  { key = "quests", title = "Quests", kind = "number", width = 54, align = "RIGHT", value = function(r) return r.quests end },
  { key = "fps", title = "Flight points", min = 118, flex = 0.8, drop = 2, searchField = "fps",
    value = function(r) return r.fps end, text = function(r) return r.flightsText end },
  { key = "doors", title = "Entrances", min = 150, flex = 1, drop = 1, searchField = "doors",
    value = function(r) return r.doors or "" end, text = function(r) return r.doorsText end },
}
WPl.TOWN_COLUMNS = {
  { key = "name", title = "Town", kind = "link", min = 140, flex = 1, value = nameOf },
  { key = "zone", title = "Zone", kind = "link", min = 120, flex = 0.8, value = function(r) return r.zoneName end },
  { key = "has", title = "Has", min = 110, flex = 0.8, drop = 1, value = function(r) return r.has end },
}

---------------------------------------------------------------------------------------------------------------
-- Waiting on the slices: the zone's creature scan (and the level index for the dungeons' ranges)
---------------------------------------------------------------------------------------------------------------

local function waitOn(list)
  local Wk = W()
  local busy = {}
  for _, w in ipairs(list) do if w and not w.ready then busy[#busy + 1] = w end end
  if #busy == 0 then return false end
  Wk.wait({
    sharedAcrossTabs = true,
    step = function()
      for _, w in ipairs(busy) do
        if not w.ready and not w.cancelled then
          w.step()
          return true
        end
      end
      return false
    end,
    done = function()
      for _, w in ipairs(busy) do if not w.ready and not w.cancelled then return false end end
      return true
    end,
    cancel = function() for _, w in ipairs(busy) do if isFn(w.cancel) then w.cancel() end end end,
  })
  return true
end
WPl.waitOn = waitOn

---------------------------------------------------------------------------------------------------------------
-- Pieces of the zone page
---------------------------------------------------------------------------------------------------------------

local function hasWords(t, gather)
  local has = {}
  if #(t.fps or EMPTY) > 0 then has[#has + 1] = "flight point" end
  if t.hub then has[#has + 1] = "quest hub" end
  if t.place then has[#has + 1] = "named place" end
  return #has > 0 and concat(has, ", ") or nil
end
WPl.hasWords = hasWords

-- A quest's filing zone and its pickup location are separate facts.
local function zoneLimits(q)
  local words, seen = {}, {}
  local function names(set, records)
    if not set then return end
    for i, v in pairs(records) do
      if not seen[v.name] and NS.Rules.inSet(set, i, records) then
        words[#words+1], seen[v.name] = v.name, true
      end
    end
  end
  -- Full faction masks add no further race restrictions.
  local restricted = false
  for i, race in ipairs(NS.Rules.RACES) do
    if (not q.side or race.side == q.side or q.side == "AH") and q.races
      and not NS.Rules.inSet(q.races, i, NS.Rules.RACES) then restricted = true end
  end
  if restricted then names(q.races, NS.Rules.RACES) end
  names(q.classes, NS.Rules.CLASSES)
  table.sort(words)
  return concat(words, ", ")
end

local function questRow(id, q, e)
  local Q = NS.WikiQuest
  local zone = Q.zoneOf(q, e) or EMPTY
  local g = Q.people(q.starts, e, zone.map)[1] or EMPTY
  local t = Q.people(q.ends, e, zone.map)[1] or EMPTY
  local start = g.spot and g.spot.zone or (g.carried and "Item" or "Unknown")
  local finish = t.spot and t.spot.zone
  return { quest = id, name = Q.questName(id, e), level = (q.level or 0) > 0 and q.level or nil,
    minLevel = q.minLevel, side = q.side, tag = q.tag, limits = zoneLimits(q), giver = g.id,
    giverName = g.name or "Unknown", giverLink = g.link, start = start, turn = t.name or "Unknown",
    turnLink = t.link, route = finish and finish ~= start and (start .. " to " .. finish) or start }
end

local function questTip(r)
  local lines = { r.name, "Starts with " .. r.giverName .. " · " .. r.start, "Turn in to " .. r.turn,
    qside(r.side) .. (r.limits ~= "" and (" · " .. r.limits) or "") }
  if r.needs then lines[#lines+1] = r.needs == "Start" and r.needs or ("Needs " .. r.needs) end
  if r.outside then lines[#lines+1] = "Quest zone · " .. r.outside end
  return lines
end

local questKept = setmetatable({}, { __mode = "k" })
function WPl.questRows(z)
  if not isTable(z) or not isTable(z.quests) then return {} end
  local hit = questKept[z.quests]
  local Q, e = NS.WikiQuest, NS.WikiQuest.env()
  local key = NS.Model.questVisibilityKey(e)
  local items = KoboldDB and KoboldDB.part and KoboldDB.part("Items")
  key = key .. "/" .. tostring(NS.Rules.raceIndex(e)) .. "/" .. tostring(NS.Rules.classIndex(e))
  if hit and hit.key == key and hit.items == items and not NS.WikiData.stale(hit) then return hit.rows end
  local rows = {}
  for _, id in ipairs(z.quests) do
    local q = not Q.questHidden(id, e) and NS.DB.quest(id, Q.side(e))
    if q then rows[#rows+1] = questRow(id, q, e) end
  end
  local order = { H = 0, A = 1 }
  table.sort(rows, function(a, b)
    local x, y = order[a.side] or 2, order[b.side] or 2
    if x ~= y then return x < y end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.quest < b.quest
  end)
  questKept[z.quests] = { key = key, rows = rows, of = NS.WikiData.dataOf(), items = items }
  return rows
end
local function questGroups(rows)
  local out, cur = {}, nil
  for _, r in ipairs(rows) do
    local g = qside(r.side)
    if not cur or cur.title ~= g then cur = { title = g, rows = {} } out[#out + 1] = cur end
    cur.rows[#cur.rows + 1] = r
  end
  for _, g in ipairs(out) do g.sub = plural(#g.rows, "quest") g.limit = #g.rows end
  return out
end
local function questLink(r, key)
  if key == "turn" then return r.turnLink end
  if key == "giver" then
    if r.start then return r.giverLink end
    return r.giverName and { kind = "creature", id = r.giver } or nil
  end
  return { kind = "quest", id = r.quest }
end

local function list(title, rows, cols, link, extra)
  local s = { title = title, kind = "list", rows = rows or EMPTY, columns = cols, limit = WPl.LIMIT, link = link,
    expandText = function(t) return "show all " .. num(t) end }
  for k, v in pairs(extra or EMPTY) do s[k] = v end
  return s
end

-- a list cut to WPl.LIMIT lines with the page's "show all" choice (kept over refreshes: Wiki.pick)
local function cutList(title, rows, cols, link, picks, pickName, extra)
  local all = isTable(picks) and picks[pickName] == "all"
  local s = list(title, rows, cols, link, extra)
  s.limit = all and #rows or WPl.LIMIT
  return s
end

-- The Places tab: with the Compendium part's areas, every area inside the zone (the prototype's descendants(): its
-- towns and named places, theirs too) with its area level and side, its marks from the town of that name; then the
-- towns no area names (a flight point "Crossroads" is the area "The Crossroads"). By area level (none last), then
-- name, as the prototype's partsTable. Without the areas: the towns by name, as before.
-- The names of the places the Compendium leaves out (a closed raid: Zul'Gurub, Ruins of Ahn'Qiraj ...): every zone
-- record the Compendium part's hidden lists hide (by zone key or instance map, WikiPlaceData.hidden / Wiki.hidden),
-- less a name an open record also carries. No name is written here by hand. Read once; dropped with the data
-- (WikiData.stale). An area or town row of that name, or inside an area of that name, is no place of the page
-- (review S03, MF2: the owner's rule, nothing of a closed raid anywhere).
local hiddenNames, hiddenOf = nil, nil
function WPl.hiddenPlaceNames()
  local WD = NS.WikiData
  local K = rawget(_G, "KoboldDB")
  local of = K
  if isTable(WD) and isFn(WD.dataOf) then of = WD.dataOf() end
  if hiddenNames and hiddenOf == of then return hiddenNames end
  local P = PD()
  local hid, open = {}, {}
  if isTable(K) and isFn(K.zones) and isFn(K.zone) then
    for _, k in ipairs(K.zones()) do
      local z = K.zone(k)
      if isTable(z) and type(z.name) == "string" then
        local h = P.hidden(k) or W().hidden("place", k) or (type(z.map) == "number" and W().hidden("place", z.map)) or false
        if h then hid[z.name] = true else open[z.name] = true end
      end
    end
  end
  local out = {}
  for name in pairs(hid) do if not open[name] then out[name] = true end end
  hiddenNames, hiddenOf = out, of
  return out
end
-- is an area (or a town's name) a left-out place, or inside one? (the area's parents up to the zone's own area)
local function leftOut(name, area, hidden)
  if hidden[name] or (type(name) == "string" and hidden[name:gsub("^The ", "")]) then return true end
  local P, n = PD(), 0
  local id = area and area.parent
  while id and n < 20 do
    local a = P.area(id)
    if not a then break end
    if hidden[a.name] then return true end
    id, n = a.parent, n + 1
  end
  return false
end
WPl.leftOut = leftOut

function WPl.partsRows(map, zoneId, key)
  local P = PD()
  local rows = {}
  local towns = map and P.towns(map) or EMPTY
  local subs = key and P.subAreas(key) or nil
  local hidden = WPl.hiddenPlaceNames()
  local used = {}
  for _, a in ipairs(subs or EMPTY) do
    local t
    for _, tw in ipairs(towns) do
      if tw.name == a.name or ("The " .. tw.name) == a.name then t = tw break end
    end
    if t then used[t] = true end
    if not leftOut(a.name, a, hidden) then
      rows[#rows + 1] = { name = a.name, area = a.id, level = tonumber(a.level), side = a.side, x = t and t.x, y = t and t.y,
        has = t and hasWords(t) or nil, zoneId = zoneId, town = t and t.name or nil }
    end
  end
  for _, t in ipairs(towns) do
    if not used[t] and not leftOut(t.name, nil, hidden) then
      rows[#rows + 1] = { name = t.name, x = t.x, y = t.y, has = hasWords(t), zoneId = zoneId, town = t.name }
    end
  end
  if subs then
    table.sort(rows, function(a, b)
      local x, y = a.level or 999, b.level or 999
      if x ~= y then return x < y end
      return a.name < b.name
    end)
  end
  return rows
end

function WPl.gatherGroups(map)
  local nodes = PD().nodes(map)
  if nodes == nil then return nil end
  local herbs, ore = {}, {}
  for _, n in ipairs(nodes) do
    local r = { name = n.name, gives = itemsText(n.items), skill = n.skill, spawns = n.spawns, object = n.object }
    if n.kind == "herb" then herbs[#herbs + 1] = r else ore[#ore + 1] = r end
  end
  local fish = {}
  local f = PD().fishing(map)
  if f and #f > 0 then
    local ids = {}
    for _, d in ipairs(f) do ids[#ids + 1] = d.item end
    fish[1] = { name = "anywhere in the zone", gives = itemsText(ids), fish = true }
  end
  local G = {}
  if #herbs > 0 then G[#G + 1] = { title = "Herbs", sub = "Herbalism", rows = herbs, limit = #herbs } end
  if #ore > 0 then G[#G + 1] = { title = "Ore", sub = "Mining", rows = ore, limit = #ore } end
  if #fish > 0 then G[#G + 1] = { title = "Fishing", sub = "what the zone's water gives", rows = fish, limit = 1 } end
  return G
end

-- the dungeons and raids whose door is on the map, with their level ranges
local function doorRows(map)
  local out = {}
  for _, d in ipairs(map and PD().doors(map) or EMPTY) do
    out[#out + 1] = { key = d.key, name = d.name, kind = d.kind, x = d.x, y = d.y, L = PD().levels(d.key) }
  end
  return out
end
local function doorLink(d)
  if d.kind == "dungeon" or d.kind == "raid" then return { kind = "dungeon", id = d.key } end
  return nil                                       -- a battleground: the PvP section's own kind is not known here
end

---------------------------------------------------------------------------------------------------------------
-- A numbered place always has a list row, even without a pin. Keep a
-- logical identifier so a later load or alphabetical sort cannot move it.
local function location(id, name, link, x, y)
  if not NS.WikiMap.validPoint(x, y, 100) then x, y = nil, nil end
  return { id = id, link = link, name = name, x = x, y = y,
    where = x and format("%.1f, %.1f", x, y) or "Unknown" }
end

local function placeRows(prows, doors, map, id)
  local rows = {}
  for _, r in ipairs(prows) do
    local x, y = r.x, r.y
    if not (x and y) and r.area and map then x, y = PD().areaPoint(map, { id = r.area }) end
    rows[#rows+1] = location("place:" .. (r.area or r.name), r.name, townLink(id, r.name), x, y)
  end
  for _, d in ipairs(doors) do
    rows[#rows+1] = location("door:" .. d.key, d.name, doorLink(d), d.x, d.y)
  end
  return rows
end

-- Use the focused tree's visible components, including prerequisites across
-- zone boundaries. The standalone bucket is never itself a connected group.
local function featured(key, z, qrows)
  local cached = z.quests and questKept[z.quests]
  if cached and cached.featured then return cached.featured end
  local out = {}
  if #qrows > 0 then
    for _, g in ipairs(NS.WikiQuest.zoneGroups(key, z, NS.WikiQuest.env())) do
      if not g.single and g.home >= 3 then
        local joins, forks, endings, starts = false, false, 0, 0
        for _, n in ipairs(g.nodes) do
          if #n.before == 0 then starts = starts + 1 end
          if #n.after == 0 then endings = endings + 1 end
          if #n.before > 1 then joins = true end
          if #n.after > 1 then forks = true end
        end
        local away = #g.nodes - g.home
        out[#out+1] = { key = g.key, name = g.name, count = g.home, total = #g.nodes, nodes = g.nodes,
          levels = g.levels, giver = g.giver, start = g.nodes[1].start,
          path = endings > 1 and plural(endings, "ending") or (joins and forks) and "Splits and rejoins"
            or joins and "Joins" or starts == 1 and "Linear" or "Branches",
          zones = away > 0 and (g.home .. " here · " .. away .. " away") or "All here" }
      end
    end
    table.sort(out, function(a, b)
      if a.count ~= b.count then return a.count > b.count end
      if a.total ~= b.total then return a.total > b.total end
      if a.name ~= b.name then return a.name < b.name end
      return a.key < b.key
    end)
  end
  if cached and cached.rows == qrows then cached.featured = out end
  return out
end

local function stepNeeds(n, numbers)
  local required, other, alternatives = {}, {}, {}
  for _, id in ipairs(n.any) do alternatives[id] = true end
  for _, id in ipairs(n.before) do
    local a = alternatives[id] and other or required
    a[#a+1] = numbers[id]
  end
  if #other > 0 then
    local words = concat(other, " or ")
    required[#required+1] = #required > 0 and ("(" .. words .. ")") or words
  end
  return #required == 0 and "Start" or concat(required, " + ")
end

local function chainSections(sections, key, z, qrows, picks)
  local groups = featured(key, z, qrows)
  local active = groups[1]
  for _, g in ipairs(groups) do if g.key == picks.zoneChain then active = g end end
  sections[#sections+1] = list("Featured quest chains", groups, {
    -- (M1-236) the chain's least width 216 (214) and Starts with 148 (150): a chain's name at its least width was
    -- newly cut by a pixel
    { key = "name", title = "Chain", kind = "link", min = 216, flex = 1.45,
      colour = function(g, palette) if active == g and palette then return palette.pgGold end end },
    { key = "levels", title = "Levels", width = 52 },
    { key = "total", title = "Quests", kind = "number", width = 48 },
    { key = "giver", title = "Starts with", min = 148, flex = 1.1, drop = 2 },
    { key = "path", title = "Path", min = 86, flex = .4, drop = 3 },
    { key = "zones", title = "Quest zones", min = 96, flex = .55, drop = 1 },
  }, function(g) return { pick = "zoneChain", key = g.key } end, {
    empty = "No chains with three or more local quests.",
    headLink = { text = "All quest chains", kind = "questTrees", id = key },
    tip = function(g) return { g.name, g.giver, g.path, g.zones, g.start } end })
  if not active then return end
  local numbers, steps = {}, {}
  local Q, e = NS.WikiQuest, NS.WikiQuest.env()
  for i, n in ipairs(active.nodes) do numbers[n.id] = i end
  for i, n in ipairs(active.nodes) do
    local r = questRow(n.id, NS.DB.quest(n.id, Q.side(e)), e)
    r.step, r.needs, r.outside = i, stepNeeds(n, numbers), n.outside
    if r.outside then r.route = r.start .. " · " .. r.outside end
    steps[i] = r
  end
  local c = WPl.QUEST_COLUMNS
  sections[#sections+1] = list(active.name, steps, {
    { key = "step", title = "Step", kind = "number", width = 44 },
    c[1], c[2], { key = "minLevel", title = "Min", kind = "number", width = 40, drop = 2 },
    { key = "needs", title = "Needs", min = 64, flex = .25 },
    { key = "giver", title = "Starts with", kind = "link", min = 114, flex = 1, drop = 1, value = c[4].value },
    { key = "route", title = "Route or dungeon", min = 142, flex = 1.1 },
  }, questLink, { key = "zoneSteps:" .. active.key, tip = questTip })
end

-- Keep the overview's destinations in the same coordinate system as
-- the embedded map, leading with travel, then other located places.
local function around(name, prows, mapped, doors, id)
  local rows = {}
  for i, p in ipairs(prows) do
    local spot = mapped and mapped[i]
    rows[#rows+1] = { name = p.name, id = p.area or p.name, has = p.has or (p.level and ("Area level " .. p.level)),
      where = spot and spot.where or "Unknown", link = townLink(id, p.name),
      rank = p.has and 2 or spot and spot.x and 3 or 4 }
  end
  for i, door in ipairs(doors) do
    local spot = mapped[#prows+i]
    rows[#rows+1] = { name = door.name, id = spot.id, has = DOOR_WORD[door.kind],
      where = spot.where, rank = 1, link = spot.link }
  end
  table.sort(rows, function(a,b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.name < b.name
  end)
  return list("Around " .. name, rows, {
    { key = "name", title = "Place", kind = "link", min = 142, flex = 1 },
    { key = "has", title = "Look for", min = 124, flex = 1 },
    { key = "where", title = "Location", width = 98 },
  }, function(r) return r.link end)
end

-- Only the active visit owns the expanded item/source pairs. HubZoneJob
-- resolves rates through DB.dropRate. Never cancel or refilter its shelf.
local dropJob
local function zoneDrops(map, busy)
  local placeholder = { title = "Drops", kind = "list", loading = true }
  if not map or not NS.HubZoneJob then return { title = "Drops", kind = "empty", what = "No drop data." } end
  if busy then return placeholder end
  local hub = NS.HubZoneJob.start(map)
  if not hub.ready then
    W().wait({ step = hub.step })
    return placeholder
  end
  if hub.missing then return { title = "Drops", kind = "empty", what = "Drop data unavailable." } end
  local visit, revision = W().visit(), NS.HubDrops.logRevision
  local e = NS.WikiQuest.env()
  local visibility = NS.Model.questVisibilityKey(e)
  local job = dropJob
  if not job or job.visit ~= visit or job.hub ~= hub or job.revision ~= revision or job.visibility ~= visibility then
    job = { visit = visit, hub = hub, revision = revision, visibility = visibility }
    dropJob = job
    NS.WikiItem.acquisitions({ drops = true, zoneItems = hub.all }, false, e, nil, job)
  end
  if job.result then return job.result end
  W().wait({ step = job.step, cancel = function() if dropJob == job then dropJob = nil end end })
  return placeholder
end

function WPl.zoneModel(key, ctx)
  ctx = isTable(ctx) and ctx or {}
  local P = PD()
  local core = rawget(_G, "KoboldDB") and KoboldDB.zone(key) or nil
  local z = P.zone(key) or core
  local id = P.idOf(key)
  local name = tostring(z.name or key)
  local map = type(z.map) == "number" and z.map or nil
  local kind = z.kind or "zone"
  local cmap = P.continentOf(key)
  local cname = cmap and P.CONT_NAME[cmap] or nil
  local scan = map and P.scan(map) or nil
  local doors = doorRows(map)
  local LI = P.levelIndex()
  local jobs = {}
  if scan then jobs[#jobs+1] = scan end
  if #doors > 0 then jobs[#jobs+1] = LI end
  local side = NS.WikiQuest.side()
  local names
  if ctx.full and not NS.Model.warmNames(side, 200) then
    names = { step = function() names.ready = NS.Model.warmNames(side, 200) end }
    jobs[#jobs+1] = names
  end
  local busy = waitOn(jobs)
  -- Tab sections are evaluated after Wiki.wait stops accepting work.
  local drops = ctx.tab == "drops" and zoneDrops(map, busy)
  local L = P.levels(key, scan)
  local F = P.flights(map)
  local towns = map and P.towns(map) or EMPTY
  local qrows = not names and WPl.questRows(z) or EMPTY
  local nq = not names and #qrows or nil
  local picks = isTable(ctx.picks) and ctx.picks or EMPTY

  local zside = P.zoneSide(key)          -- the Compendium part's area: "A" | "H" | "neither" | nil (no data)
  local prows = WPl.partsRows(map, id, key)
  local m = { title = name, tag = KIND_TAG[kind] or "Zone", icon = WPl.icon(name) }
  local sub = {}
  if lvShort(L) then sub[#sub + 1] = "Levels " .. lvShort(L) end
  if WPl.sideName(zside) then sub[#sub + 1] = WPl.sideName(zside) end
  if cname then sub[#sub + 1] = cname end
  m.sub = #sub > 0 and concat(sub, DOT) or nil

  if ctx.tab == "parts" then m.lead = plural(#prows, "place") .. " in " .. name .. "." end
  local facts = {}
  if kind == "dungeon" or kind == "raid" then
    facts[#facts + 1] = { label = "Its own page", value = name, link = { kind = "dungeon", id = key } }
  end
  if #facts > 0 then m.facts = { facts } end

  -- the tabs
  local nC, nP, split
  if scan and scan.ready then
    -- one split for the player's side (WikiPlaceData.standing): Creatures are what this side can attack (never the
    -- other side's people: review-monsters.md, ruling 6); People are friendly to this side, the ones the data gives
    -- no side, then the other side's people
    split = { P.whoSplit(scan.rows, playerSide()) }
    nC, nP = #split[2], #split[1]
  end
  local loadingScan = scan ~= nil and not scan.ready
  local mapped
  if map then mapped = placeRows(prows, doors, map, id) end
  m.tabsAt = "head"
  m.tabs = {
    { key = "overview", label = "Overview", sections = function()
      local sections = {}
      if names then sections[1] = { kind = "loading" }
      else chainSections(sections, key, z, qrows, picks) end
      sections[#sections+1] = around(name, prows, mapped, doors, id)
      return sections
    end },
    { key = "map", label = "Map", sections = function()
      local rows = mapped or placeRows(prows, doors, map, id)
      local spec = { zone = name, label = name, map = map }
      local sections = NS.WikiMap.embed(spec, rows, picks, "Places")
      if not names then chainSections(sections, key, z, qrows, picks) end
      return sections
    end },
    { key = "parts", label = "Places", count = #prows, sections = function()
      local areas = P.hasAreas() and P.zoneArea(key) ~= nil
      return { list(nil, prows, WPl.PLACE_COLUMNS, function(r) return townLink(id, r.name) end,
        { limit = 50, note = (areas and "Level shows the area level." or "Area levels are unavailable.")
          .. " Where gives the center of the place's quest or map markers as a percentage of the zone map."
          .. " Places include named locations and flight points." }) }
    end },
    { key = "quests", label = "Quests", count = nq, sections = function()
      if names then return { { kind = "loading" } } end
      return { { title = "Quests", kind = "list", columns = WPl.QUEST_COLUMNS, groups = questGroups(qrows),
        link = questLink, tip = questTip, empty = "No quests here.",
        headLink = { text = "Quest chains", kind = "questTrees", id = key } } }
    end },
    { key = "drops", label = "Drops", sections = function()
      return { drops }
    end },
    { key = "creatures", label = "Creatures", count = nC, sections = function()
      local rows = split and split[2] or {}
      return { list(nil, rows, WPl.CREATURE_COLUMNS, creatureLink, { loading = loadingScan or nil, limit = 50,
        note = "Creatures are the ones your side can attack here (the other side's people are under People)."
          .. " Spawns here counts the creature's points in this zone. A creature known by name only shows \"no data"
          .. " yet\" for its level." }) }
    end },
    { key = "people", label = "People", count = nP, sections = function()
      local rows = split and split[1] or {}
      return { list(nil, rows, WPl.PEOPLE_COLUMNS, creatureLink, { loading = loadingScan or nil, limit = 50,
        note = "Friendly people appear first, followed by those whose side is unknown and then the opposing side."
          .. " Creatures known only as kill targets appear under Creatures."
          .. " The Does column shows each person's role and, for attackable enemies, their side." }) }
    end },
    { key = "gather", label = "Gathering", sections = function()
      local G = map and WPl.gatherGroups(map) or nil
      if G == nil or #G == 0 then
        local s = list(nil, nil, WPl.GATHER_COLUMNS)
        if G then s.empty = WPl.NONE end
        return { s }
      end
      return { { kind = "list", columns = WPl.GATHER_COLUMNS, groups = G,
        note = "Professions lists the same herb and ore nodes. Spawns here counts each node's locations in this zone." } }
    end },
  }

  -- the info box
  local pic
  if map then pic = { zone = name, map = map, label = name }
  elseif isTable(z.entrance) and tonumber(z.entrance.map) then
    local e = z.entrance
    local ez = rawget(_G, "KoboldDB") and KoboldDB.zone("m" .. e.map) or nil
    pic = { zone = isTable(ez) and ez.name or ("m" .. e.map), map = tonumber(e.map), x = tonumber(e.x), y = tonumber(e.y),
      label = name .. "'s door" }
  end
  local groups = {
    { title = "The zone", rows = {
      { "Levels", WPl.lvText(L) },
      { "Side", WPl.sideText(zside) },
      cname and { label = "Continent", value = cname, link = { kind = "place", id = cmap } } or { "Continent", nil },
      { "Quests", nq and num(nq) or "..." },
    } },
  }
  local fr = {}
  for _, f in ipairs(F) do
    local t
    for _, tw in ipairs(towns) do if P.fpIs(f, tw.name) then t = tw break end end
    fr[#fr + 1] = { label = WPl.sideName(f.side) or "not known", value = P.fpName(f),
      link = t and townLink(id, t.name) or nil }
  end
  if #fr == 0 then fr[1] = { "Flight points", "none" } end
  groups[#groups + 1] = { title = "Flight points", rows = fr }
  if #doors > 0 then
    local dr = {}
    for _, d in ipairs(doors) do
      local lv = lvShort(d.L)
      dr[#dr + 1] = { label = DOOR_WORD[d.kind] or "Dungeon", value = d.name .. (lv and ("  " .. lv) or ""), link = doorLink(d) }
    end
    groups[#groups + 1] = { title = "Dungeons", rows = dr }
  end
  if pic and map then
    pic.preview = "map"
    for _, r in ipairs(mapped) do
      if r.x and r.y then pic.x, pic.y, pic.label = r.x, r.y, r.name break end
    end
  end
  m.infobox = { picture = pic, groups = groups }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- Landmarks and subzones
---------------------------------------------------------------------------------------------------------------

-- Services: the prototype's svc(): one row per service, in its order, the names of everyone giving it joined. A box
-- row holds one link: a service one person gives links that person; the names of a shared one are plain (each is a
-- link in Who is here above).
WPl.SERVICES = { { 8, "Flight master" }, { 4, "Vendor" }, { 16, "Trainer" }, { 128, "Innkeeper" }, { 256, "Banker" },
  { 16384, "Repairs" } }
function WPl.services(people)
  local out = {}
  for _, sv in ipairs(WPl.SERVICES) do
    local who = {}
    for _, r in ipairs(people or EMPTY) do if hasFlag(r.flags, sv[1]) then who[#who + 1] = r end end
    if #who > 0 then
      local names = {}
      for i, r in ipairs(who) do
        local opposing = PD().standing(r, playerSide()) == "theirs"
        names[i] = (opposing and (WPl.friendly(r) .. DOT) or "") .. r.name
      end
      out[#out + 1] = { label = sv[2], value = concat(names, ", "), link = #who == 1 and creatureLink(who[1]) or nil }
    end
  end
  if #out == 0 then out[1] = { "Services", "none found nearby" } end
  return out
end

-- Local people may start quests filed under another zone. Their actual
-- pick-up location here is independent of the quest's filing and turn-in.
local function limits(q)
  local R = NS.Rules
  local races, classes, all = {}, {}, true
  if q.races then
    for i, r in ipairs(R.RACES) do
      if not q.side or q.side == "AH" or q.side == r.side then
        if R.inSet(q.races, i, R.RACES) then races[#races+1] = r.name else all = false end
      end
    end
  end
  if q.classes then
    for i, c in pairs(R.CLASSES) do if R.inSet(q.classes, i, R.CLASSES) then classes[#classes+1] = c.name end end
    table.sort(classes)
  end
  local who = (#races > 0 and not all) and concat(races, ", ") or qside(q.side)
  return #classes > 0 and who .. DOT .. concat(classes, ", ") or who
end

local function startsHere(people, key, z, supplement)
  local ids, byId, rows = {}, {}, {}
  local e = env() or {}
  for _, p in ipairs(people) do ids[#ids+1], byId[p.id] = p.id, p end
  if #ids == 0 then return rows end
  if supplement and not supplement.ready and W().wait(supplement) then return rows, nil, true end
  local starts, limited = PD().questsBy(ids, key, supplement)
  for _, start in ipairs(starts) do
    local id = start.quest
    local q = not NS.WikiQuest.questHidden(id, e) and NS.DB.quest(id, e.side)
    if q then
      -- The Book includes both factions. Use the quest's faction to
      -- disambiguate chain names even for the opposing character.
      local naming = (q.side == "A" or q.side == "H") and q.side ~= e.side and { side = q.side } or e
      -- The other faction's name index may still be cold. Let the
      -- page pump build it incrementally before asking for tagged names.
      local side = naming.side
      if not NS.Model.warmNames(side, 0) and W().wait({
        step = function() return not NS.Model.warmNames(side, 80) end,
      }) then return {}, nil, true end
      local finish = NS.WikiQuest.people(q.ends, e, z.map)[1]
      local row = { quest = id, name = NS.WikiQuest.questName(id, naming), level = q.level and q.level > 0 and q.level or nil,
        minimum = q.minLevel, giver = start.giver, giverName = byId[start.giver].name, zone = z.name,
        turnIn = finish and finish.name, destination = finish and finish.link, limits = limits(q) }
      rows[#rows+1] = row
      for giver in pairs(start.givers) do
        local p = byId[giver]
        p.starts = (p.starts or 0) + 1
        p.quests[id] = true
      end
    end
  end
  table.sort(rows, function(a, b)
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.quest < b.quest
  end)
  return rows, limited and ("Only quests filed in " .. z.name .. " are listed.") or nil
end

local function personAt(person, x, y)
  local pts = person.pts or EMPTY
  local px, py, nearest
  for i = 1, #pts-1, 2 do
    local dx, dy = pts[i] - (x or pts[i]), pts[i+1] - (y or pts[i+1])
    local distance = dx*dx + dy*dy*4/9
    if not nearest or distance < nearest then px, py, nearest = pts[i], pts[i+1], distance end
  end
  local row = location(person.id, person.name, creatureLink(person), px, py)
  row.at, row.quests, row.flight = row.where, {}, hasFlag(person.flags, 8)
  -- Keep counts and the nearest point local to this visit, off the zone scan.
  return setmetatable(row, { __index = person })
end

local function flightsAt(fps)
  local P = PD()
  local direct, through = {}, {}
  for _, f in ipairs(fps) do
    for _, r in ipairs(P.flightsFrom(f)) do
      local tk = r.to.map and P.keyOf(r.to.map) or nil
      local tz = tk and rawget(_G, "KoboldDB") and KoboldDB.zone(tk) or nil
      -- the town the point stands in ("Crossroads" is the town "The Crossroads"; review 2026-12-13)
      local townName
      for _, tw in ipairs(r.to.map and P.towns(r.to.map) or EMPTY) do
        if P.fpIs(r.to, tw.name) then townName = tw.name break end
      end
      local rows = r.through and through or direct
      rows[#rows + 1] = { id = f.id .. "/" .. r.to.id, pointSide = f.side, side = WPl.sideName(f.side),
        toName = P.fpName(r.to),
        townName = townName, zoneName = isTable(tz) and tz.name or nil, zoneId = tk and P.idOf(tk) or nil,
        toMap = r.to.map, seconds = r.seconds, flights = r.flights, cost = r.cost, yards = r.yards, through = r.through }
    end
  end
  local function link(r, k)
    if not r.zoneId then return nil end
    if k == "zone" then return { kind = "place", id = r.zoneId } end
    return townLink(r.zoneId, r.townName or r.toName)
  end
  local flights = {}
  if #direct > 0 then flights[1] = list("Flights from here", direct, WPl.FLIGHT_COLUMNS, link) end
  if #through > 0 then
    flights[#flights+1] = list("Through routes", through, WPl.FLIGHT_COLUMNS, link,
      { note = "These trips pass through other flight points." })
  end
  return flights, #direct
end

function WPl.townModel(key, tname, ctx)
  local P = PD()
  local z = P.zone(key) or {}
  local id, zname = P.idOf(key), tostring(z.name or key)
  local map = type(z.map) == "number" and z.map or nil
  local t = map and P.town(map, tname) or nil
  if not t and map then
    for _, tw in ipairs(P.towns(map)) do if ("The " .. tw.name) == tname then t = tw break end end
  end
  local area = P.subArea(key, tname)
  local za = area and P.zoneArea(key) or nil
  local parent = (area and area.parent and za and area.parent ~= za.id) and P.area(area.parent) or nil
  local x, y = t and t.x, t and t.y
  if not (x and y) and area and map then x, y = P.areaPoint(map, area) end
  local scan = map and P.scan(map) or nil
  local here
  if t then here = P.here(map, t, scan, playerSide())
  elseif area then here = P.areaHere(map, area, scan, playerSide()) end
  local loading = t and not here
  if loading then waitOn({ scan }) end
  local people = {}
  for _, r in ipairs(here and here.people or EMPTY) do people[#people+1] = personAt(r, x, y) end
  local supplement = #people > 0 and P.markedStarts(env()) or nil
  local quests, coverage, pending = startsHere(people, key, z, supplement)
  -- Lead with the people a visitor can look up by service or quest.
  -- Keep the full People tab in standing order.
  local featured = {}
  for i, r in ipairs(people) do featured[i], r.hasRole = r, WPl.roleWords(r) ~= nil end
  table.sort(featured, function(a, b)
    local x1, x2 = a.starts or 0, b.starts or 0
    if x1 ~= x2 then return x1 > x2 end
    if a.hasRole ~= b.hasRole then return a.hasRole end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
  end)
  local fps = t and t.fps or EMPTY
  local flights, direct = flightsAt(fps)
  local m = { title = tname, tag = "Place", sub = zname, tabsAt = "head" }
  local facts = { { label = "Zone", value = zname, link = placeLink(key) } }
  if parent then facts[#facts+1] = { label = "Inside", value = parent.name, link = townLink(id, parent.name) } end
  facts[#facts+1] = { "Exploration level", area and tonumber(area.level) or nil }
  facts[#facts+1] = { "Side", area and WPl.sideText(area.side or "neither") or nil }
  facts[#facts+1] = { "Stands at", (x and y) and format("%.1f, %.1f", x, y) or nil }
  for _, f in ipairs(fps) do
    local at = f.x and f.y and format("%.1f, %.1f", f.x, f.y)
    facts[#facts+1] = { "Flight point", (WPl.sideName(f.side) or "Unknown") .. (at and DOT .. at or "") }
  end
  if area then
    for _, a in ipairs(P.subAreas(key) or EMPTY) do
      if a.parent == area.id then facts[#facts+1] = { label = "Holds", value = a.name, link = townLink(id, a.name) } end
    end
  end
  local services = #people > 0 and WPl.services(here.people) or { { "Services", loading and "..." or nil } }
  m.infobox = {
    picture = map and x and y and { zone = zname, map = map, x = x, y = y, label = tname, preview = "map" } or nil,
    groups = { { title = "The place", rows = facts }, { title = "Services", rows = services } },
  }
  -- Dungeon doors are zone travel links, never evidence of a local service.
  local travel = {}
  for _, d in ipairs(map and P.doors(map) or EMPTY) do
    local link = doorLink(d)
    if link then travel[#travel+1] = { label = DOOR_WORD[d.kind], value = d.name, link = link } end
  end
  if #travel > 0 then m.infobox.groups[3] = { title = "In " .. zname, rows = travel } end
  local function questSection(who)
    local rows = quests
    if who then
      rows = {}
      for _, q in ipairs(quests) do
        if who.quests[q.quest] then
          rows[#rows+1] = setmetatable({ giver = who.id, giverName = who.name }, { __index = q })
        end
      end
    end
    return list(who and ("Starts with " .. who.name) or "Quests starting here", rows, WPl.TOWN_QUEST_COLUMNS,
      function(r, k)
        if k == "zone" then return placeLink(key) end
        if k == "turnIn" then return r.destination end
        return questLink(r, k)
      end, { key = who and ("starts:" .. who.id) or "starts",
        empty = #people > 0 and "No recorded starts." or "Local quest givers unknown.", note = coverage,
        loading = pending or loading })
  end
  local function mapSections()
    local spec = { zone = zname, label = tname, map = map }
    if #people == 0 then spec.x, spec.y = x, y end
    local sections, who = NS.WikiMap.embed(spec, people, ctx and ctx.picks or EMPTY, "People")
    if who then
      if who.flight then
        -- The selected master determines the network, not the player.
        -- Only exclude a known opposing point. Shared routes stay visible.
        local side, guessed = P.sideOfRow(who)
        local exclude = not guessed and (side == "A" and "H" or side == "H" and "A")
        for _, fl in ipairs(flights) do
          local rows = {}
          for _, route in ipairs(fl.rows) do
            if not exclude or route.pointSide ~= exclude then rows[#rows+1] = route end
          end
          if #rows > 0 then
            sections[#sections+1] = list(fl.title, rows, fl.columns, fl.link,
              { key = fl.title .. ":" .. who.id, note = fl.note })
          end
        end
      end
      sections[#sections+1] = questSection(who)
    end
    return sections
  end
  local mapTab = { key = "map", label = "Map", sections = mapSections }
  -- Preserve incoming name variants. Unknown membership is never filled
  -- with everyone standing in the parent zone.
  if not t and not area then m.lead = tname .. " is not a place the data names in " .. zname .. "." end
  if not loading and (t or area) and not (x and y) and #fps == 0 and #people == 0
    and (not here or (#here.monsters == 0 and #here.objects == 0)) then
    local places = list("Places in " .. zname, WPl.partsRows(map, id, key), WPl.PLACE_COLUMNS,
      function(r) return townLink(id, r.name) end, { rowKey = nameOf, initialId = tname })
    m.tabs = { { key = "parts", label = "Places", count = #places.rows, sections = { places } }, mapTab }
    return m
  end

  local note = here and here.how == "near" and ("Nearby people are within " .. P.NEAR .. "% of this place on the zone map.") or nil
  local function peopleSection(rows, maxVisible)
    return list("People & services", rows, WPl.HERE_COLUMNS, creatureLink,
      { loading = loading, note = note, maxVisible = maxVisible })
  end
  local overview = { peopleSection(featured, 8) }
  if direct > 0 then
    overview[2] = list("Flights from here", flights[1].rows, WPl.FLIGHT_COLUMNS, flights[1].link, { maxVisible = 4 })
  end
  if #people > 0 then overview[#overview+1] = questSection() end
  m.tabs = {
    { key = "overview", label = "Overview", sections = overview },
    mapTab,
    { key = "people", label = "People", count = #people > 0 and #people or nil, sections = function()
      local s = peopleSection(people)
      if here then s.groups = { { title = "People", rows = people }, { title = "Monsters", rows = here.monsters } } end
      local sections = { s }
      if here and #here.objects > 0 then
        sections[2] = list("Objects", here.objects, { { key = "name", title = "Object", flex = 1 } })
      end
      return sections
    end },
    { key = "quests", label = "Quests", count = #people > 0 and not pending and #quests or nil, sections = { questSection() } },
  }
  if #flights > 0 then m.tabs[#m.tabs+1] = { key = "flights", label = "Flights", count = direct, sections = flights } end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The atlas (the prototype's variant A): the section's own page, and the continents' place pages
---------------------------------------------------------------------------------------------------------------

-- a zone's level label on the continent map: "52-57", "12", or "." for none (the prototype's lvShort)
function WPl.mapLabel(L)
  if not L or L.none then return "\194\183" end
  if L.lo == L.hi then return tostring(L.lo) end
  return L.lo .. "-" .. L.hi
end
-- Project each zone's centre into continent percentages for the shared
-- embedded map. Keep rows without coordinates in the same numbered list.
function WPl.atlasMarks(cmap, rows)
  local K = rawget(_G, "KoboldDB")
  local project = isTable(K) and isFn(K.mapWorld) and isFn(K.worldMap)
  for _, r in ipairs(rows) do
    r.where, r.tip = WPl.lvText(r.L) or "Unknown", r.name .. ": " .. WPl.mapLabel(r.L)
    r.link = { kind = "place", id = r.id }
    if project and r.map then
      local ok, inst, north, west = pcall(K.mapWorld, r.map, 50, 50)
      if ok and inst and north and west then
        local valid, x, y = pcall(K.worldMap, cmap, inst, north, west)
        if valid and NS.WikiMap.validPoint(tonumber(x), tonumber(y), 100) then
          r.x, r.y = tonumber(x), tonumber(y)
        end
      end
    end
  end
  return rows
end
-- the zone the player stands in, when it is one of the continent's zones: its row in PD.contZones, else nil
function WPl.playerZone(cmap, zs)
  local e = env()
  local map = e and tonumber(e.map) or nil
  if not map then return nil end
  for _, z in ipairs(zs) do if z.map == map then return z end end
  return nil
end
-- Reuse the zone row so the panel and the directory always agree.
function WPl.zonePanel(z)
  local details = travelTip(z)
  local line = { { "Levels", WPl.lvText(z.L), tip = #details > 0 and details or nil },
    { "Side", WPl.sideText(z.side) }, { "Quests", z.quests and num(z.quests) or "..." },
    { "Flight points", z.flightsText } }
  if z.doors then line[#line + 1] = { "Entrances", z.doorsText } end
  return { line }
end
WPl.CHART_COLUMNS = {
  { key = "name", title = "Zone", kind = "link", min = 160, flex = 1, sortable = false, value = nameOf },
  { key = "levels", title = "Levels", min = 90, flex = 0.5, sortable = false, value = function(r) return WPl.lvText(r.L) end },
}
-- Zones by level: the zones with a range, by their first level, then their last, then name (the prototype's chart
-- order), grouped by the band of ten levels each starts in
function WPl.levelChart(rows)
  local list = {}
  for _, r in ipairs(rows) do if r.L and not r.L.none then list[#list + 1] = r end end
  table.sort(list, function(a, b)
    if a.L.lo ~= b.L.lo then return a.L.lo < b.L.lo end
    if a.L.hi ~= b.L.hi then return a.L.hi < b.L.hi end
    return a.name < b.name
  end)
  local groups, cur = {}, nil
  for _, r in ipairs(list) do
    local b = floor(r.L.lo / 10)
    if not cur or cur.band ~= b then
      cur = { band = b, title = b == 0 and "Starting at level 1 to 9" or ("Starting at level " .. (b * 10) .. " to " .. (b * 10 + 9)),
        rows = {} }
      groups[#groups + 1] = cur
    end
    cur.rows[#cur.rows + 1] = r
  end
  for _, g in ipairs(groups) do g.sub = plural(#g.rows, "zone") g.limit = #g.rows g.band = nil end
  return { title = "Zones by level", kind = "list", columns = WPl.CHART_COLUMNS, groups = groups,
    rows = #groups == 0 and EMPTY or nil, link = function(r) return { kind = "place", id = r.id } end }
end

-- M1-224: an older Kobold DB without the reference tables names no continent: each of the atlas's tabs says an update
-- is needed (it drew "Zones of " .. nil, a blank tab)
local function atlasUpdateNeeded()
  local function says() return { { kind = "text", text = PD().UPDATE_NEEDED } } end
  return { title = "Places", tag = "Atlas", sub = PD().UPDATE_NEEDED, tabsAt = "head", tabs = {
    { key = "overview", label = "Overview", sections = says }, { key = "zones", label = "Zones", sections = says },
    { key = "towns", label = "Towns", sections = says }, { key = "levels", label = "By level", sections = says } } }
end
WPl.ATLAS_MAPS = { [947] = true, [1414] = true, [1415] = true }   -- Azeroth and the continents: the atlas's own ids

function WPl.atlas(cmap, landing, ctx)
  local P = PD()
  if not P.REFERENCE then return atlasUpdateNeeded() end
  cmap = P.CONT_NAME[cmap] and cmap or 1415
  local cname = P.CONT_NAME[cmap]
  local LI = P.levelIndex()
  waitOn({ LI })
  local zs = P.contZones(cmap)
  local nz = #P.contZones(1415) + #P.contZones(1414)
  local nf = #P.flights(1415) + #P.flights(1414)
  local inst = P.instances()
  local m = { title = landing and "Places" or cname, tag = "Atlas", sections = {} }
  m.sub = "Both continents" .. DOT .. nz .. " zones" .. DOT .. nf .. " flight points" .. DOT .. inst.dungeon .. " dungeons" .. DOT .. inst.raid .. " raids"
  local rows, ndoors, nfp = {}, 0, #P.flights(cmap)
  for _, z in ipairs(zs) do
    local L = P.levels(z.key)
    local fz = P.flights(z.map)
    local fn = {}
    local seen = {}
    for _, f in ipairs(fz) do local n = P.fpName(f) if not seen[n] then seen[n] = true fn[#fn + 1] = n end end
    local dn = {}
    for _, d in ipairs(z.map and P.doors(z.map) or EMPTY) do
      dn[#dn + 1] = d.name
      -- the prototype's count (contDoors) is dungeons and raids; the column also names battlegrounds
      if d.kind == "dungeon" or d.kind == "raid" then ndoors = ndoors + 1 end
    end
    rows[#rows + 1] = { key = z.key, id = z.id, map = z.map, name = z.name, L = L, lo = L and not L.none and L.lo or nil,
      hi = L and not L.none and L.hi or nil, quests = P.questCount(z.key), side = P.zoneSide(z.key),
      flightsText = travelCell(fn), doorsText = travelCell(dn),
      fps = #fn > 0 and concat(fn, ", ") or nil, doors = #dn > 0 and concat(dn, ", ") or nil }
  end
  table.sort(rows, function(a, b)
    local x, y = a.lo or 99, b.lo or 99
    if x ~= y then return x < y end
    return a.name < b.name
  end)
  local picks, bookmark = ctx and ctx.picks or {}, ctx and ctx.bookmark or {}
  local visit = W().visit()
  local picker = { name = "continent", label = "Continent", selected = tostring(cmap),
    options = { { key = "1415", label = "Eastern Kingdoms" }, { key = "1414", label = "Kalimdor" } },
    onPick = function(k) if W().visit() == visit and tonumber(k) ~= cmap then W().open("place", tonumber(k)) end end }
  local function overview()
    if bookmark.zone == nil then
      local here = WPl.playerZone(cmap, zs)
      bookmark.zone = here and here.id or false
    end
    local choice = picks.mapChoice or {}
    local spec = { zone = cname, map = cmap, label = cname, atlas = true }
    local sections, sel = NS.WikiMap.embed(spec, WPl.atlasMarks(cmap, rows), {
      mapZoom = picks.mapZoom,
      mapChoice = { id = bookmark.zone or nil, group = choice.group, cx = choice.cx, cy = choice.cy },
    }, "Zone")
    local view = spec.embed
    view.whereTitle = "Levels"
    -- A zoomed pin can be near the edge. Back should restore the same
    -- neighbourhood. Choosing from the full list can centre a distant zone.
    if bookmark.zoom == view.zoom then view.cx, view.cy = bookmark.cx, bookmark.cy end
    -- Opening a zone preserves this visit, even when choosing from a cluster.
    view.open = function(id, pin)
      if W().visit() ~= visit then return end
      bookmark.zone = id
      bookmark.zoom = (pin or view.group) and view.zoom or nil
      bookmark.cx, bookmark.cy = view.cx, view.cy
      if view.group and not choice.group[id] then W().pick("mapChoice", nil) end
      W().open("place", id)
    end
    sections[1].picker = picker
    if sel then
      sections[2] = { title = sel.name, kind = "facts", facts = WPl.zonePanel(sel),
        headLink = { text = "Open zone", kind = "place", id = sel.id } }
    elseif not view.group then
      sections[2] = { title = cname, kind = "facts", facts = { { { "Zones", num(#zs) }, { "Dungeons", num(ndoors) },
        { "Flight points", num(nfp) } } } }
    end
    return sections
  end
  local function zones()
    local out = { { title = "Zones of " .. cname, picker = picker, kind = "list", rows = rows,
      columns = WPl.ZONE_COLUMNS, tip = travelTip, empty = "No zones recorded.", link = function(r) return { kind = "place", id = r.id } end,
      note = "Levels reflect hostile creatures or, in cities, quests." } }
    local off = P.offZones()
    if #off > 0 then
      out[2] = list("Other zones", off, { WPl.ZONE_COLUMNS[1] }, out[1].link)
    end
    return out
  end
  local function towns()
    local trows, hidden = {}, WPl.hiddenPlaceNames()
    for _, e in ipairs(P.contTowns(cmap)) do
      if not leftOut(e.town.name, nil, hidden) then
        trows[#trows + 1] = { id = e.zone.key .. ":" .. e.town.name, name = e.town.name,
          zoneName = e.zone.name, zoneId = e.zone.id, has = hasWords(e.town) }
      end
    end
    return { list("Towns of " .. cname, trows, WPl.TOWN_COLUMNS, function(r, k)
      if k == "zone" then return { kind = "place", id = r.zoneId } end
      return townLink(r.zoneId, r.name)
    end, { picker = picker, empty = "No towns recorded." }) }
  end
  m.tabsAt = "head"
  m.tabs = {
    { key = "overview", label = "Overview", sections = overview },
    { key = "zones", label = "Zones", count = #rows, sections = zones },
    { key = "towns", label = "Towns", sections = towns },
    { key = "levels", label = "By level", sections = function()
      local chart = WPl.levelChart(rows)
      chart.picker, chart.loading = picker, not LI.ready
      return { chart }
    end },
  }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The page kinds
---------------------------------------------------------------------------------------------------------------

function WPl.title(id, variant)
  if type(variant) == "string" and variant ~= "" then return variant end
  local P = PD()
  if P.WORLD[tonumber(id) or -1] then return P.CONT_NAME[tonumber(id)] or "Places" end
  local key, z = P.keyOf(id)
  if not key then
    local dk = P.dungeonOf(id)
    local dz = dk and rawget(_G, "KoboldDB") and KoboldDB.zone(dk) or nil
    return isTable(dz) and dz.name or nil
  end
  return isTable(z) and z.name or nil
end

-- A map number with no place of its own that is a dungeon's floor (Dire Maul 235 to 240, Blackrock Depths 243): its
-- dungeon's page. Wiki.open sends the link on to kind "dungeon" (the register's redirect); build answers the same
-- page when asked directly. -> "dungeon", the dungeon's zone key | nil
function WPl.redirect(id)
  local P = PD()
  local n = tonumber(id)
  if not n or P.WORLD[n] or P.keyOf(n) then return nil end
  local dk = P.dungeonOf(n)
  if not dk then return nil end
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.registered) and Wk.registered("dungeon")) then return nil end
  return "dungeon", dk
end

function WPl.crumbs(id, variant)
  local P = PD()
  local key = P.keyOf(id)
  if not key or P.WORLD[tonumber(id) or -1] then return {} end
  local out = {}
  local c = P.continentOf(key)
  if c then out[#out + 1] = { text = P.CONT_NAME[c], kind = "place", id = c } end
  if type(variant) == "string" and variant ~= "" then
    local z = rawget(_G, "KoboldDB") and KoboldDB.zone(key) or nil
    out[#out + 1] = { text = isTable(z) and z.name or key, kind = "place", id = P.idOf(key) }
  end
  return out
end

function WPl.build(id, variant, ctx)
  local P = PD()
  if tonumber(id) and P.WORLD[tonumber(id)] then return WPl.atlas(tonumber(id), false, ctx) end
  if not P.REFERENCE and WPl.ATLAS_MAPS[tonumber(id) or -1] then return WPl.atlas(tonumber(id), false, ctx) end
  local key, z = P.keyOf(id)
  if not key then
    local dk = P.dungeonOf(id)
    if dk then
      local dz = rawget(_G, "KoboldDB") and KoboldDB.zone(dk) or nil
      local dname = isTable(dz) and dz.name or dk
      if P.hidden(dk) or W().hidden("place", dk) then
        return { title = dname, tag = KIND_TAG[isTable(dz) and dz.kind or ""] or "Dungeon", lead = W().HIDDEN }
      end
      local D = W().registered("dungeon")
      if isTable(D) and isFn(D.build) then return D.build(dk, nil, ctx) end
      return { title = dname, tag = KIND_TAG[isTable(dz) and dz.kind or ""] or "Dungeon",
        lead = "Map " .. tostring(id) .. " is a floor of " .. dname .. ".",
        facts = { { { label = "Its own page", value = dname, link = { kind = "dungeon", id = dk } } } } }
    end
    return { title = "Not in the database", lead = "Place " .. tostring(id) .. ": no data yet." }
  end
  if P.hidden(key) or W().hidden("place", key) then
    return { title = isTable(z) and z.name or tostring(id), tag = KIND_TAG[isTable(z) and z.kind or ""] or "Place", lead = W().HIDDEN }
  end
  if type(variant) == "string" and variant ~= "" then return WPl.townModel(key, variant, ctx) end
  return WPl.zoneModel(key, ctx)
end

-- The read lists are let go a while after the player leaves the place pages (the creature lists of the last two
-- zones, the level index's id list, the towns): coming back reads them again.
local shown = false
local function onWiki(why)
  if dropJob and (dropJob.visit ~= W().visit() or (why == "tab" and W().current().tab ~= "drops")) then
    dropJob = nil
  end
  if why ~= "page" then return end
  local Wk = W()
  local c = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
  local here = c and (c.kind == "place" or c.kind == "places") or false
  if shown and not here then
    local function free()
      local cur = isTable(Wk) and isFn(Wk.current) and Wk.current() or nil
      if cur and (cur.kind == "place" or cur.kind == "places") then return end
      PD().free()
    end
    if isFn(NS.after) then NS.after(WPl.LIST_KEEP, free) else free() end
  end
  shown = here
end

local function register()
  local Wk = W()
  if not (isTable(Wk) and isFn(Wk.register)) or not isTable(PD()) then return false end
  Wk.register("place", { section = "places", title = function(id, variant) return WPl.title(id, variant) end,
    redirect = function(id) return WPl.redirect(id) end,
    crumbs = function(id, variant) return WPl.crumbs(id, variant) end,
    build = function(id, variant, ctx) return WPl.build(id, variant, ctx) end,
    children = { { title = "Eastern Kingdoms", kind = "place", id = 1415 }, { title = "Kalimdor", kind = "place", id = 1414 } } })
  Wk.register("places", { build = function(_, _, ctx) return WPl.atlas(1415, true, ctx) end })
  if not WPl.listening and isFn(Wk.listen) then WPl.listening = true Wk.listen(onWiki) end
  return true
end
WPl.register = register
register()

return WPl
