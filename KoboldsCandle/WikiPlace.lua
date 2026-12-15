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
--   the atlas (variant A): the continent picker; the continent's map with a mark a zone (its name and range on
--     hover, a click opens it); the panel: the player's zone (Levels, Side, Quests, Flight points, Dungeons, "Read the
--     zone page") or "<continent>" facts (Zones, Dungeons, Flight points); "Zones by level" (the prototype's chart as
--     a list, a group a band of ten levels, in its order); "Zones of <continent>" (Zone, Levels, Side, Quests, Flight
--     points, Dungeons); then ours, asked for by the ticket: "Towns of <continent>".
--   A dungeon floor's map number (Dire Maul 235 to 240) opens its dungeon's page (WPl.redirect, Wiki.open's redirect).
--   a zone (variant B): the lead; tabs Places, Quests, Creatures, People, Gathering; the info box: the map, The zone
--     (Levels, Side, Continent, Quests), Flight points, Dungeons. No Neighbours row: the prototype has none and the
--     data has no zone adjacency (map rectangles overlap too loosely).
--   a town (variant C): the lead; Who is here (People, Monsters; the objects; the rule's note), Quests given here,
--     Flights from here; the info box: the map at the town, The place (Zone, Area level, Side, Stands at, Flight
--     point), Services (one row a service, the prototype's grouping).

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
WPl.MARKS_NOTE = "~ worked out by Kobold's Compendium, not stated by the game \194\183 C counted in WoW Forever by players"
  .. " \194\183 the original game's numbers are marked ~ too"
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
-- a level range: "~ 52 to 57"; "..." while it is worked out; nil (no data yet) when nothing gives one
function WPl.lvText(L)
  if L == nil then return "..." end
  if L.none then return nil end
  return "~ " .. W().levels(L.lo, L.hi)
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
-- the listed level; where the levels seen in Forever fall outside it, those beside it ("seen 52 to 53 C 12")
function WPl.creLevel(r)
  if r.nameOnly and not r.seen then return nil end
  local lo, hi = r.minLevel, r.maxLevel or r.minLevel
  local s = r.seen
  local seen = ""
  if s and (lo == nil or (tonumber(s[1]) or 0) < lo or (tonumber(s[2]) or 0) > (hi or 0)) then
    seen = "  seen " .. W().levels(s[1], s[2]) .. (tonumber(s[3]) and (" C " .. num(s[3])) or " C")
  end
  local base = W().levels(lo, r.maxLevel)
  if not base and seen == "" then return nil end
  return (base or nd()) .. seen .. (WPl.RANK[r.rank] and (" " .. WPl.RANK[r.rank]) or "")
end
-- who it is friendly to, as the data says (WikiPlaceData.sideOfRow): "~ " before a guess (a creature the Quests part
-- lacks, its side guessed from its capital, its kills or its zone), nil when not known ("no data yet")
WPl.SIDE_WORD = { AH = "both sides", A = "Alliance", H = "Horde", none = "hostile" }
function WPl.friendly(r)
  local P = PD()
  local s, guess
  if isTable(P) and isFn(P.sideOfRow) then s, guess = P.sideOfRow(r)
  elseif not r.nameOnly then s = r.sideFixed and "none" or (r.side or "none") end
  -- what the player's own side saw in Forever decides the list (PD.standing): the cell agrees with it (review SF6)
  local e = env()
  local side = e and (e.side == "A" or e.side == "H") and e.side or nil
  if side and isTable(P) and isFn(P.standing) then
    local st, _, seen = P.standing(r, side)
    if seen and st == "friend" and (s == nil or s == "none") then return WPl.SIDE_WORD[side] .. " (seen)" end
    if seen and st == "foe" and s ~= "none" then return "hostile (seen)" end
  end
  local w = s and WPl.SIDE_WORD[s]
  if not w then return nil end
  return guess and ("~ " .. w) or w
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
  if st == "unknown" then return WPl.roleWords(r) or "~ side not known" end
  return WPl.friendly(r)
end
-- a town's Who is here (the prototype's: Name, What they do, Level; a monster's "what they do" is its side)
WPl.HERE_COLUMNS = {
  { key = "name", title = "Name", kind = "link", min = 150, flex = 1, value = nameOf },
  { key = "does", title = "What they do", min = 130, flex = 1, sortable = false,
    value = function(r) return WPl.hereDoes(r) end, text = function(r) return WPl.hereDoes(r) or nd() end },
  { key = "level", title = "Level", kind = "number", min = 60, flex = 0.3, align = "RIGHT", sortable = false,
    value = function(r) return r.minLevel end, text = function(r) return WPl.creLevel(r) or nd() end },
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
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1, value = questName },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end, value = function(r) return r.level end },
  { key = "giver", title = "Given by", kind = "link", min = 120, flex = 0.7,
    value = function(r) return r.giverName end,
    text = function(r) return r.giverName or (r.giver and tostring(r.giver)) or nd() end },
  { key = "tag", title = "Kind", min = 60, flex = 0.3, drop = 1, value = function(r) return r.tag or "" end },
}
WPl.TOWN_QUEST_COLUMNS = {
  { key = "name", title = "Quest", kind = "link", min = 170, flex = 1, value = questName },
  { key = "level", title = "Level", kind = "number", width = 50, align = "RIGHT",
    text = function(r) return r.level and tostring(r.level) or nd() end, value = function(r) return r.level end },
  { key = "side", title = "Side", width = 74, value = function(r) return qside(r.side) end },
  { key = "giver", title = "Given by", kind = "link", min = 120, flex = 0.7, value = function(r) return r.giverName end,
    text = function(r) return r.giverName or nd() end },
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
    value = function(r) return r.skill end, text = function(r) return r.skill and ("~ " .. r.skill) or (r.fish and "" or nd()) end },
  { key = "spawns", title = "Spawns here", kind = "number", width = 76, align = "RIGHT",
    value = function(r) return r.spawns end, text = function(r) return r.spawns and num(r.spawns) or "" end },
}
local function mins(s)
  s = tonumber(s)
  if not s then return nil end
  return floor(s / 60) .. " min " .. (s % 60) .. " s"
end
WPl.FLIGHT_COLUMNS = {
  { key = "to", title = "To", kind = "link", min = 140, flex = 1, value = function(r) return r.toName end,
    text = function(r) return r.toName .. (r.through and "  through other points" or "") end },
  { key = "zone", title = "Zone", kind = "link", min = 110, flex = 0.7, value = function(r) return r.zoneName end,
    text = function(r) return r.zoneName or nd() end },
  { key = "time", title = "Time", kind = "number", width = 110, align = "RIGHT", value = function(r) return r.seconds end,
    text = function(r)
      if not r.seconds then return nd() end
      return mins(r.seconds) .. (tonumber(r.flights) and (" C " .. num(r.flights)) or " C")
    end },
  { key = "cost", title = "Cost", kind = "money", width = 70, align = "RIGHT", value = function(r) return r.cost end,
    text = function(r) if r.through then return "" end return r.cost and W().money(r.cost) or nd() end },
  { key = "yards", title = "Yards", kind = "number", width = 56, align = "RIGHT", value = function(r) return r.yards end,
    text = function(r) if r.through then return "" end return r.yards and num(floor(r.yards + 0.5)) or nd() end },
}
WPl.ZONE_COLUMNS = {
  { key = "name", title = "Zone", kind = "link", min = 130, flex = 1, value = nameOf },
  { key = "levels", title = "Levels", min = 70, flex = 0.4, value = function(r) return r.lo or 99 end,
    text = function(r) return WPl.lvText(r.L) or nd() end },
  { key = "side", title = "Side", width = 76, sortable = false, value = function(r) return WPl.sideText(r.side) end,
    text = function(r) return WPl.sideText(r.side) or nd() end },
  { key = "quests", title = "Quests", kind = "number", width = 54, align = "RIGHT", value = function(r) return r.quests end },
  { key = "fps", title = "Flight points", min = 110, flex = 0.8, drop = 2, value = function(r) return r.fps end,
    text = function(r) return r.fps or "none" end },
  { key = "doors", title = "Dungeons", min = 90, flex = 0.6, drop = 1, value = function(r) return r.doors or "" end },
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

-- the zone's quests, in the prototype's order (Horde, Alliance, both; each by level), hidden and "not in the game
-- yet" ones left out (the prototype's note)
local questKept = setmetatable({}, { __mode = "k" })
function WPl.questRows(z)
  if not isTable(z) or not isTable(z.quests) then return {} end
  local hit = questKept[z.quests]
  if hit then return hit end
  local D, M = NS.DB, NS.Model
  local e = env()
  local side = mySide()
  local rows = {}
  for _, id in ipairs(z.quests) do
    local hid = W().hidden("quest", id)
    if not hid and isTable(M) and isFn(M.notInGameHidden) then
      local ok, h = pcall(M.notInGameHidden, id, e)
      hid = ok and h == true
    end
    if not hid then
      local q = isTable(D) and isFn(D.quest) and D.quest(id, side) or nil
      if isTable(q) then
        local name = q.name
        if isTable(M) and isFn(M.taggedName) then
          local ok, n = pcall(M.taggedName, id, e)
          if ok and type(n) == "string" then name = n end
        end
        local g = isTable(q.starts) and isTable(q.starts.npc) and q.starts.npc[1] or nil
        local gname
        if g and not W().hidden("creature", g) then
          local WC = NS.WikiCreature
          gname = isTable(WC) and isFn(WC.name) and WC.name(g) or nil
        end
        rows[#rows + 1] = { quest = id, name = name, level = (tonumber(q.level) or 0) > 0 and q.level or nil, side = q.side,
          giver = g, giverName = gname, tag = q.tag }
      end
    end
  end
  local order = { H = 0, A = 1 }
  table.sort(rows, function(a, b)
    local x, y = order[a.side] or 2, order[b.side] or 2
    if x ~= y then return x < y end
    if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
    return a.quest < b.quest
  end)
  questKept[z.quests] = rows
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
  if key == "giver" then return r.giverName and { kind = "creature", id = r.giver } or nil end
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
-- The zone page (the prototype's variant B)
---------------------------------------------------------------------------------------------------------------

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
  waitOn({ scan, #doors > 0 and LI or nil })
  local L = P.levels(key, scan)
  local F = P.flights(map)
  local towns = map and P.towns(map) or EMPTY
  local qrows = WPl.questRows(z)
  local nq = isTable(z.quests) and #z.quests or 0
  local picks = isTable(ctx.picks) and ctx.picks or EMPTY

  local zside = P.zoneSide(key)          -- the Compendium part's area: "A" | "H" | "neither" | nil (no data)
  local prows = WPl.partsRows(map, id, key)
  local m = { title = name, tag = KIND_TAG[kind] or "Zone", icon = WPl.icon(name), notes = { WPl.MARKS_NOTE } }
  local sub = {}
  if lvShort(L) then sub[#sub + 1] = "Levels ~ " .. lvShort(L) end
  if WPl.sideName(zside) then sub[#sub + 1] = WPl.sideName(zside) end
  if cname then sub[#sub + 1] = cname end
  m.sub = #sub > 0 and concat(sub, DOT) or nil

  -- the lead (the prototype's words)
  local lead = name .. " is a " .. (kind == "zone" and "zone" or kind) .. (cname and (" in " .. cname) or "")
    .. (lvShort(L) and (", for levels " .. lvShort(L) .. " (worked out)") or "") .. ". "
    .. "The database names " .. plural(#prows, "place") .. " in it, " .. plural(#F, "flight point") .. " and "
    .. plural(nq, "quest") .. "."
  if (kind == "dungeon" or kind == "raid") then lead = lead .. " Its own page is in Dungeons and raids." end
  if #doors > 0 then
    local names = {}
    for _, d in ipairs(doors) do names[#names + 1] = d.name end
    lead = lead .. " Dungeon door" .. (#doors > 1 and "s" or "") .. " here: " .. concat(names, ", ") .. "."
  end
  m.lead = lead
  -- a dungeon's own page and the doors: links of their own (a lead is plain text)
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
  m.tabsAt = "body"
  m.tabs = {
    { key = "parts", label = "Places", count = #prows, sections = function()
      local areas = P.hasAreas() and P.zoneArea(key) ~= nil
      return { list(nil, prows, WPl.PLACE_COLUMNS, function(r) return townLink(id, r.name) end,
        { limit = 50, note = (areas and "Level is the area level the game files give."
            or "Level is the area level the game files give: not in the shipped data yet.")
          .. " Where is the middle of the place's quest-hub or map marks, in percent of the zone map. Places are the"
          .. (areas and " areas the game files name in the zone," or "") .. " names the game showed"
          .. " in the zone, the named places and the flight points." }) }
    end },
    { key = "quests", label = "Quests", count = #qrows, sections = function()
      if #qrows == 0 then return { list(nil, nil, WPl.QUEST_COLUMNS) } end
      return { { kind = "list", columns = WPl.QUEST_COLUMNS, groups = questGroups(qrows), link = questLink,
        note = "Quests marked \"not in the game yet\" are left out." } }
    end },
    { key = "creatures", label = "Creatures", count = nC, sections = function()
      local rows = split and split[2] or {}
      return { list(nil, rows, WPl.CREATURE_COLUMNS, creatureLink, { loading = loadingScan or nil, limit = 50,
        note = "Creatures are the ones your side can attack here (the other side's people are under People)."
          .. " Spawns here counts the creature's points in this zone. A creature known by name only shows \"no data"
          .. " yet\" for its level; \"~\" before its side is a guess (its capital, a service, a guard's name, its"
          .. " kills)."
          .. " \"seen\" levels are the levels counted in WoW Forever, shown where they fall outside the listed ones." }) }
    end },
    { key = "people", label = "People", count = nP, sections = function()
      local rows = split and split[1] or {}
      return { list(nil, rows, WPl.PEOPLE_COLUMNS, creatureLink, { loading = loadingScan or nil, limit = 50,
        note = "People are creatures friendly to your side or both, the ones the data gives no side (Friendly to"
          .. " \"no data yet\"; a creature with only a kill list and no role is under Creatures), then the other"
          .. " side's people (attackable: their side under Does). What they do comes"
          .. " from their title, the game's npc flags and what the data says they sell, teach or give." }) }
    end },
    { key = "gather", label = "Gathering", sections = function()
      local G = map and WPl.gatherGroups(map) or nil
      if G == nil or #G == 0 then
        local s = list(nil, nil, WPl.GATHER_COLUMNS)
        if G then s.empty = WPl.NONE end
        return { s }
      end
      return { { kind = "list", columns = WPl.GATHER_COLUMNS, groups = G,
        note = "Herbs and ore are the database's one list of gathering nodes, the same one Professions shows. Spawns"
          .. " here counts the node's points in this zone. Skill is the original game's lock (~)." } }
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
      { "Quests", num(nq) },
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
      dr[#dr + 1] = { label = DOOR_WORD[d.kind] or "Dungeon", value = d.name .. (lv and ("  ~ " .. lv) or ""), link = doorLink(d) }
    end
    groups[#groups + 1] = { title = "Dungeons", rows = dr }
  end
  m.infobox = { picture = pic, groups = groups }
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The town page (the prototype's variant C)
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
      for i, r in ipairs(who) do names[i] = r.name end
      out[#out + 1] = { label = sv[2], value = concat(names, ", "), link = #who == 1 and creatureLink(who[1]) or nil }
    end
  end
  if #out == 0 then out[1] = { "Services", "none found nearby" } end
  return out
end

function WPl.townModel(key, tname, ctx)
  local P = PD()
  local z = P.zone(key) or {}
  local id = P.idOf(key)
  local zname = tostring(z.name or key)
  local map = type(z.map) == "number" and z.map or nil
  local t = map and P.town(map, tname) or nil
  if not t and map then
    -- the area "The Crossroads" is the town "Crossroads" (a flight point's name)
    for _, tw in ipairs(P.towns(map)) do if ("The " .. tw.name) == tname then t = tw break end end
  end
  -- the area of that name inside the zone (the Compendium part's areas): its level, side, parent and places inside
  local area = P.subArea(key, tname)
  local za = area and P.zoneArea(key) or nil
  local parent = (area and area.parent and za and area.parent ~= za.id) and P.area(area.parent) or nil
  local scan = map and P.scan(map) or nil
  local sub = {}
  if area and WPl.sideName(area.side) then sub[#sub + 1] = WPl.sideName(area.side) end
  sub[#sub + 1] = zname
  local m = { title = tname, tag = "Place", sub = concat(sub, DOT), sections = {} }
  local S = m.sections
  m.lead = tname .. " is a place in " .. zname .. (parent and (", inside " .. parent.name) or "") .. "."
  local kids = {}
  if area then
    for _, a in ipairs(P.subAreas(key) or EMPTY) do if a.parent == area.id then kids[#kids + 1] = a.name end end
    table.sort(kids)
    if #kids > 0 then m.lead = m.lead .. " It holds " .. concat(kids, ", ") .. "." end
  end
  local f1 = { { label = "Zone", value = zname, link = placeLink(key) } }
  if parent then f1[#f1 + 1] = { label = "Inside", value = parent.name, link = townLink(id, parent.name) } end
  for _, k in ipairs(kids) do f1[#f1 + 1] = { label = "Holds", value = k, link = townLink(id, k) } end
  m.facts = { f1 }

  -- who is here
  local here
  if t then
    here = P.here(map, t, scan, playerSide())
    if here == nil then waitOn({ scan }) end
  elseif area and isFn(P.areaHere) then
    -- no town in the data (Goldshire, Valley of Trials, Hearthglen): the part's areaPeople when it offers it
    here = P.areaHere(map, area, scan, playerSide())
  end
  if here == nil and t then
    S[#S + 1] = { title = "Who is here", kind = "list", rows = EMPTY, columns = WPl.HERE_COLUMNS, loading = true }
  elseif here == nil then
    -- the prototype's townPage for a place with no marks and no named place: Who is here, "no data yet" (an empty
    -- list draws that one line), no Quests given here, Services "no data yet"
    S[#S + 1] = { title = "Who is here", kind = "list", rows = EMPTY, columns = WPl.HERE_COLUMNS }
  else
    local G = {}
    if #here.people > 0 then G[#G + 1] = { title = "People", rows = here.people, limit = #here.people } end
    if #here.monsters > 0 then G[#G + 1] = { title = "Monsters", rows = here.monsters, limit = #here.monsters } end
    local note
    if here.how == "near" then
      note = "Rough rule: the database names no place here that creatures are counted at, so these are the creatures"
        .. " with a spawn point within " .. P.NEAR .. " percent of the map of the place's marks."
    elseif here.how == "place" then
      note = "Each creature and object is counted at the named place nearest its spawn points (within 6 percent of the"
        .. " zone map), and these are the ones counted at " .. concat(here.places, ", ") .. "."
        .. " \"seen\" levels are the levels counted in WoW Forever, shown where they fall outside the listed ones."
    end
    if #G > 0 then
      S[#S + 1] = { title = "Who is here", kind = "list", columns = WPl.HERE_COLUMNS, groups = G, link = creatureLink, note = note }
    else
      S[#S + 1] = { title = "Who is here", kind = "list", rows = EMPTY, columns = WPl.HERE_COLUMNS, note = note }
    end
    if #here.objects > 0 then
      local names = {}
      for i, o in ipairs(here.objects) do if i <= 12 then names[#names + 1] = o.name end end
      S[#S + 1] = { kind = "text", text = "Objects here: " .. concat(names, ", ")
        .. (#here.objects > 12 and (" and " .. (#here.objects - 12) .. " more") or "") }
    end
    -- quests given here
    local ids = {}
    for _, r in ipairs(here.people) do ids[#ids + 1] = r.id end
    local qs = P.questsBy(ids, key)
    local D, M = NS.DB, NS.Model
    local e = env()
    local rows = {}
    local nameOfId = {}
    for _, r in ipairs(here.people) do nameOfId[r.id] = r.name end
    for _, q in ipairs(qs) do
      local hid = W().hidden("quest", q.quest)
      if not hid and isTable(M) and isFn(M.notInGameHidden) then
        local ok, h = pcall(M.notInGameHidden, q.quest, e)
        hid = ok and h == true
      end
      local rec = (not hid) and isTable(D) and isFn(D.quest) and D.quest(q.quest, mySide()) or nil
      if isTable(rec) then
        local nm = rec.name
        if isTable(M) and isFn(M.taggedName) then
          local ok, n = pcall(M.taggedName, q.quest, e)
          if ok and type(n) == "string" then nm = n end
        end
        rows[#rows + 1] = { quest = q.quest, name = nm, level = (tonumber(rec.level) or 0) > 0 and rec.level or nil,
          side = rec.side, giver = q.giver, giverName = nameOfId[q.giver] }
      end
    end
    table.sort(rows, function(a, b)
      if (a.level or 0) ~= (b.level or 0) then return (a.level or 0) < (b.level or 0) end
      return a.quest < b.quest
    end)
    if #rows > 0 then
      S[#S + 1] = list("Quests given here", rows, WPl.TOWN_QUEST_COLUMNS, questLink)
    end
  end

  -- flights from here
  local fps = t and t.fps or EMPTY
  if #fps > 0 then
    local rows = {}
    for _, f in ipairs(fps) do
      for _, r in ipairs(P.flightsFrom(f)) do
        local tk = r.to.map and P.keyOf(r.to.map) or nil
        local tz = tk and rawget(_G, "KoboldDB") and KoboldDB.zone(tk) or nil
        -- the town the point stands in ("Crossroads" is the town "The Crossroads"; review 2026-12-13)
        local townName
        for _, tw in ipairs(r.to.map and P.towns(r.to.map) or EMPTY) do
          if P.fpIs(r.to, tw.name) then townName = tw.name break end
        end
        rows[#rows + 1] = { toName = P.fpName(r.to), townName = townName, zoneName = isTable(tz) and tz.name or nil, zoneId = tk and P.idOf(tk) or nil,
          toMap = r.to.map, seconds = r.seconds, flights = r.flights, cost = r.cost, yards = r.yards, through = r.through }
      end
    end
    S[#S + 1] = list("Flights from here", rows, WPl.FLIGHT_COLUMNS, function(r, k)
      if k == "zone" and r.zoneId then return { kind = "place", id = r.zoneId } end
      if k == "to" and r.zoneId then return townLink(r.zoneId, r.townName or r.toName) end
      return nil
    end, { note = "Cost and length of the path come from the game files. Times were measured in WoW Forever: the number"
      .. " after C is the number of flights timed. A trip through other points has no single cost or length." })
  end

  -- the info box
  local x, y = t and t.x, t and t.y
  -- no town in the data: the client's own marker of the area (the part's areaPoint, guarded) when it has one
  if not (x and y) and area and map and isFn(P.areaPoint) then x, y = P.areaPoint(map, area) end
  local fpWord
  if #fps > 0 then
    local w = {}
    for _, f in ipairs(fps) do w[#w + 1] = WPl.sideName(f.side) or "side not known" end
    fpWord = concat(w, ", ")
  end
  local services
  if here == nil and t then
    services = { { "Services", "..." } }
  elseif not here then
    services = { { "Services", nil } }
  else
    services = WPl.services(here.people)
  end
  local prow = { { label = "Zone", value = zname, link = placeLink(key) } }
  if parent then prow[#prow + 1] = { label = "Inside", value = parent.name, link = townLink(id, parent.name) } end
  prow[#prow + 1] = { "Area level", area and tonumber(area.level) or nil }
  -- the prototype's sideText(a.side) (places.js townPage): an area the game files give no side says "neither", as the
  -- zone pages do (PD.zoneSide); "no data yet" only without the area (fix round of the wiring review)
  prow[#prow + 1] = { "Side", area and WPl.sideText(area.side or "neither") or nil }
  prow[#prow + 1] = { "Stands at", (x and y) and format("%.1f, %.1f", x, y) or nil }
  prow[#prow + 1] = { "Flight point", fpWord or "none" }
  m.infobox = {
    picture = map and { zone = zname, map = map, x = x, y = y, label = tname } or nil,
    groups = {
      { title = "The place", rows = prow },
      { title = "Services", rows = services },
    },
  }
  if not t and not area then m.lead = tname .. " is not a place the data names in " .. zname .. "." end
  return m
end

---------------------------------------------------------------------------------------------------------------
-- The atlas (the prototype's variant A): the section's own page, and the continents' place pages
---------------------------------------------------------------------------------------------------------------

-- The atlas map's height (the prototype's is 592 of a 668 picture; the page's column is narrower)
WPl.ATLAS_MAP_H = 400
-- a zone's level label on the continent map: "52-57", "12", or "." for none (the prototype's lvShort)
function WPl.mapLabel(L)
  if not L or L.none then return "\194\183" end
  if L.lo == L.hi then return tostring(L.lo) end
  return L.lo .. "-" .. L.hi
end
-- the marks of the continent map: one for each zone, at the middle of the zone's own map put on the continent's (the
-- game's own map rectangles: KoboldDB.mapWorld / worldMap; no hand-placed spot); its name and level label show on
-- hover (WikiPage's markTips), a click opens the zone
function WPl.atlasMarks(cmap, rows)
  local K = rawget(_G, "KoboldDB")
  if not (isTable(K) and isFn(K.mapWorld) and isFn(K.worldMap)) then return nil end
  local out = {}
  for _, r in ipairs(rows) do
    local map = r.map
    if map then
      local ok, inst, north, west = pcall(K.mapWorld, map, 50, 50)
      if ok and inst and north and west then
        local ok2, x, y = pcall(K.worldMap, cmap, inst, north, west)
        x, y = ok2 and tonumber(x) or nil, ok2 and tonumber(y) or nil
        if x and y and x >= 0 and x <= 100 and y >= 0 and y <= 100 then
          -- the label on hover only: anchored on their points the labels pile up where zones are small or a city
          -- stands in its zone (Undercity in Tirisfal Glades, Ironforge in Dun Morogh), and no label is moved aside
          -- by a guessed width (the prototype's hand-placed spots are not the game's)
          out[#out + 1] = { x = x / 100, y = y / 100, text = "", tip = r.name .. ": " .. WPl.mapLabel(r.L),
            link = { kind = "place", id = r.id }, key = r.key, name = r.name }
        end
      end
    end
  end
  return out
end
-- the zone the player stands in, when it is one of the continent's zones: its row in PD.contZones, else nil
function WPl.playerZone(cmap, zs)
  local e = env()
  local map = e and tonumber(e.map) or nil
  if not map then return nil end
  for _, z in ipairs(zs) do if z.map == map then return z end end
  return nil
end
-- the prototype's aboutZone for a zone: Levels, Side, Quests, Flight points, Dungeons, and the way to its page
function WPl.zonePanel(z)
  local P = PD()
  local L = P.levels(z.key)
  local q = P.zone(z.key)
  local fn, seen = {}, {}
  for _, f in ipairs(P.flights(z.map)) do local n = P.fpName(f) if not seen[n] then seen[n] = true fn[#fn + 1] = n end end
  local line = { { "Levels", WPl.lvText(L) }, { "Side", WPl.sideText(P.zoneSide(z.key)) },
    { "Quests", num(q and isTable(q.quests) and #q.quests or 0) }, { "Flight points", #fn > 0 and concat(fn, ", ") or "none" } }
  local dn = {}
  for _, d in ipairs(z.map and P.doors(z.map) or EMPTY) do dn[#dn + 1] = d.name end
  if #dn > 0 then line[#line + 1] = { "Dungeons", concat(dn, ", ") } end
  -- the prototype's head link "Read the zone page", as a link line of its own (a box's label column is short)
  return { line, { { label = "Zone", value = "Read the zone page", link = { kind = "place", id = z.id } } } }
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

function WPl.atlas(cmap, landing)
  local P = PD()
  cmap = P.CONT_NAME[cmap] and cmap or 1415
  local cname = P.CONT_NAME[cmap]
  local LI = P.levelIndex()
  waitOn({ LI })
  local zs = P.contZones(cmap)
  local nz = #P.contZones(1415) + #P.contZones(1414)
  local nf = #P.flights(1415) + #P.flights(1414)
  local inst = P.instances()
  local m = { title = landing and "Places" or cname, tag = "Atlas", sections = {}, notes = { WPl.MARKS_NOTE } }
  m.sub = nz .. " zones" .. DOT .. nf .. " flight points" .. DOT .. inst.dungeon .. " dungeons" .. DOT .. inst.raid .. " raids"
  local S = m.sections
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
    local q = P.zone(z.key)
    rows[#rows + 1] = { key = z.key, id = z.id, map = z.map, name = z.name, L = L, lo = L and not L.none and L.lo or nil,
      hi = L and not L.none and L.hi or nil, quests = q and isTable(q.quests) and #q.quests or 0, side = P.zoneSide(z.key),
      fps = #fn > 0 and concat(fn, ", ") or nil, doors = #dn > 0 and concat(dn, ", ") or nil }
  end
  table.sort(rows, function(a, b)
    local x, y = a.lo or 99, b.lo or 99
    if x ~= y then return x < y end
    return a.name < b.name
  end)
  -- the continent picker (the prototype's two buttons): a choice opens that continent's page; the zones' level labels
  -- on the map (the prototype's cmap(): its range, "." for none), each at the middle of the zone's own map
  local sel = WPl.playerZone(cmap, zs)
  S[#S + 1] = { kind = "map", map = { zone = cname, map = cmap, label = cname, marks = WPl.atlasMarks(cmap, rows) },
    height = WPl.ATLAS_MAP_H,
    picker = { name = "continent", label = "Continent", selected = tostring(cmap),
      options = { { key = "1415", label = "Eastern Kingdoms" }, { key = "1414", label = "Kalimdor" } },
      onPick = function(k) W().open("place", tonumber(k)) end } }
  -- the panel beside the map (the prototype's aboutZone): the zone the player stands in, when it is on this continent,
  -- else the continent's counts
  if sel then
    S[#S + 1] = { title = sel.name, kind = "facts", facts = WPl.zonePanel(sel) }
  else
    S[#S + 1] = { title = cname, kind = "facts", facts = { { { "Zones", num(#zs) }, { "Dungeons", num(ndoors) },
      { "Flight points", num(nfp) } } } }
  end
  -- Zones by level (the prototype's chart): its rows in its order (from level, to level, name), one group a band of
  -- ten levels where each starts; the bars have no widget here
  S[#S + 1] = WPl.levelChart(rows)
  if not LI.ready then S[#S].loading = true end
  local off = P.offZones()
  local offNames = {}
  for _, z in ipairs(off) do offNames[#offNames + 1] = z.name end
  S[#S + 1] = { title = "Zones of " .. cname, kind = "list", rows = rows, columns = WPl.ZONE_COLUMNS, limit = 80,
    loading = (not LI.ready and #rows == 0) or nil,
    link = function(r) return { kind = "place", id = r.id } end,
    note = "~ levels are worked out, not stated: from the levels of a zone's hostile creatures, or for a zone with none"
      .. " (a city), from its quests." .. (P.hasAreas()
        and " Side is the side the game files give the zone; \"neither\" when they give none."
        or " Side: the side the game files give a zone is not in the shipped data yet.")
      .. (#offNames > 0 and (" Not on either continent in the data: " .. concat(offNames, ", ") .. ".") or "") }
  local trows = {}
  for _, e in ipairs(P.contTowns(cmap)) do
    trows[#trows + 1] = { name = e.town.name, zoneName = e.zone.name, zoneId = e.zone.id, has = hasWords(e.town) }
  end
  S[#S + 1] = list("Towns of " .. cname, trows, WPl.TOWN_COLUMNS, function(r, k)
    if k == "zone" then return { kind = "place", id = r.zoneId } end
    return townLink(r.zoneId, r.name)
  end, { limit = 25, note = "Towns are the names the game showed in each zone, the named places and the flight points." })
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
  if tonumber(id) and P.WORLD[tonumber(id)] then return WPl.atlas(tonumber(id)) end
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
  Wk.register("places", { build = function() return WPl.atlas(1415, true) end })
  if not WPl.listening and isFn(Wk.listen) then WPl.listening = true Wk.listen(onWiki) end
  return true
end
WPl.register = register
register()

return WPl
