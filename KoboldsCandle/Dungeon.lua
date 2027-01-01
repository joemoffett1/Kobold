-- Kobold's Candle: the dungeon's own map (wave B, DUNGEON; notes/dungeon.md). /candle dungeon turn | piece | hide | show
-- The owner, 2026-11-20: "I can't see the dungeon map in dungeons. I would also like to be able to see my characters
-- location in a dungeon map but thats actually not currently a base feature this would be an enhancement."
-- This file was first a PROBE the owner ran in dungeons (/candle dungeon, dungeon status, dungeon watch, dungeon art;
-- saved under collect.survey.dungeon). What it found is in notes/dungeon.md and PLAN.md 7; the probe was removed on
-- 2026-12-13 (M1-055). What is left is the map that uses those answers.
--
--   NS.Dungeon.here() -> { map = uiMapID, name, floors = { { map, name, art } }, floor = index, kind, instanceID }
--                        or nil: the instance map the character is on, when the client gives one WITH art (the
--                        contract of wave B, read by MAPWIN). Cached; marked stale by the zone events and after
--                        Dungeon.MAX_AGE seconds (a floor change may come with no event: not known). No per-frame work.
--   NS.Dungeon.area()  -> the named area the character is in (the sub-zone text, else the minimap's zone text) inside
--                        an instance, or nil. Read live (three getters), only when asked.
--   NS.Dungeon.caption(ctx) -> the text of the caption layer for a map paint, or nil (logic, the tests read it)
--   NS.Dungeon.onChange(fn)  fn(here) when here() answers a different map or floor than before
--   NS.Dungeon.artHere() / artFor(zoneKey) / artMap(key, floor [, zoneKey]) / mapLine()   the client's own map tiles of
--                        the original dungeons, drawn by the window when here() is nil (it always is on Forever: PLAN 7)
--
-- Every call below is a getter, looked up with type() and run inside pcall. Nothing of the game's is moved, shown,
-- hidden, written or hooked. Nothing is saved but the pieces the player hides (/candle dungeon hide).
--
-- The layer (NS.Window.mapLayer, made by MAPWIN in Window.lua; absent = nothing is drawn): the character's own marker
-- on the instance map is the window's (Win.placeYou draws it wherever C_Map.GetPlayerMapPosition answers), so this
-- layer is the FALLBACK only: when no position answers on the instance map shown, a caption "You are in: <area>"
-- from the sub-zone text. No guessed arrow, no dead reckoning from speed and facing (the owner was told it drifts).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Dungeon = type(NS.Dungeon) == "table" and NS.Dungeon or {}
NS.Dungeon = Dungeon

local type, pairs, ipairs, pcall, tostring, tonumber, select = type, pairs, ipairs, pcall, tostring, tonumber, select
local floor = math.floor

Dungeon.MAX_AGE = 2          -- seconds a here() answer is kept without a zone event
Dungeon.FLOORS_MAX = 12      -- floors read per map group
Dungeon.LAYER = "dungeon"    -- the layer's key (NS.Window.layerDirty)
Dungeon.EVENTS = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

---------------------------------------------------------------------------------------------------------------
-- Calls (every one probed and in pcall)
---------------------------------------------------------------------------------------------------------------

local function field(t, k)
  if not isTable(t) then return nil end
  local ok, v = pcall(function() return t[k] end)
  return ok and v or nil
end
local function cmap(name) return field(rawget(_G, "C_Map"), name) end

-- a position-like answer (a vector with GetXY, or x / y) -> x, y | nil
local function xyOf(v)
  if not isTable(v) then return nil end
  local x, y
  local gx = field(v, "GetXY")
  if isFn(gx) then
    local ok, a, b = pcall(gx, v)
    if ok then x, y = a, b end
  end
  x, y = tonumber(x) or tonumber(field(v, "x")), tonumber(y) or tonumber(field(v, "y"))
  if not x or not y then return nil end
  return x, y
end
Dungeon.xyOf = xyOf

-- fn(...)'s returns, or nothing (missing, an error)
local function passOn(ok, ...) if ok then return ... end return nil end
local function ask(fn, ...)
  if not isFn(fn) then return nil end
  return passOn(pcall(fn, ...))
end

local function now() return tonumber(ask(rawget(_G, "GetTime"))) or 0 end

---------------------------------------------------------------------------------------------------------------
-- What the client answers now (the logic below reads only these)
---------------------------------------------------------------------------------------------------------------

-- true / false, or nil when the client cannot say. IsInInstance first, else GetInstanceInfo's type ("none" outside).
function Dungeon.inInstance()
  local fn = rawget(_G, "IsInInstance")
  if isFn(fn) then
    local ok, v = pcall(fn)
    if ok and type(v) == "boolean" then return v end
    if ok and v ~= nil then return v and true or false end
  end
  local gi = rawget(_G, "GetInstanceInfo")
  if isFn(gi) then
    local ok, _, kind = pcall(gi)
    if ok and type(kind) == "string" then return kind ~= "none" and kind ~= "" end
  end
  return nil
end

local function instanceFacts()
  local gi = rawget(_G, "GetInstanceInfo")
  if not isFn(gi) then return nil end
  local res = { pcall(gi) }
  if not res[1] then return nil end
  return { name = type(res[2]) == "string" and res[2] or nil, kind = type(res[3]) == "string" and res[3] or nil,
           id = tonumber(res[9]) }
end

local function bestMap()
  local id = tonumber(ask(cmap("GetBestMapForUnit"), "player"))
  if id and id > 0 then return id end
  return nil
end

local function mapInfo(id)
  local m = ask(cmap("GetMapInfo"), id)
  if not isTable(m) then return nil end
  return { name = type(m.name) == "string" and m.name or nil, type = tonumber(m.mapType), parent = tonumber(m.parentMapID),
           flags = tonumber(m.flags) }
end

-- Is there a picture for the map: { layers, w, h, tileW, tileH, tiles } or nil, why
local function artOf(id)
  local fl, ft = cmap("GetMapArtLayers"), cmap("GetMapArtLayerTextures")
  if not isFn(fl) or not isFn(ft) then return nil, "no C_Map.GetMapArtLayers / GetMapArtLayerTextures" end
  local layers = ask(fl, id)
  local L = isTable(layers) and isTable(layers[1]) and layers[1] or nil
  if not L or not tonumber(L.layerWidth) or not tonumber(L.layerHeight) then return nil, "no art layer" end
  local tex = ask(ft, id, 1)
  if not isTable(tex) or #tex == 0 then return nil, "no textures on layer 1" end
  return { layers = #layers, w = tonumber(L.layerWidth), h = tonumber(L.layerHeight), tileW = tonumber(L.tileWidth),
           tileH = tonumber(L.tileHeight), tiles = #tex }
end
Dungeon.artOf = artOf

-- The floors of the map's group: { { map, name, height } } sorted by height, the group id; nil when there is no group
local function floorsOf(id)
  local gid = tonumber(ask(cmap("GetMapGroupID"), id))
  if not gid or gid <= 0 then return nil, nil end
  local list = ask(cmap("GetMapGroupMembersInfo"), gid)
  if not isTable(list) then return nil, gid end
  local out = {}
  for i, m in ipairs(list) do
    if i > Dungeon.FLOORS_MAX then break end
    local mid = isTable(m) and tonumber(m.mapID)
    if mid then
      out[#out + 1] = { map = mid, name = type(m.name) == "string" and m.name or nil, height = tonumber(m.relativeHeightIndex) or i }
    end
  end
  table.sort(out, function(a, b) if a.height ~= b.height then return a.height < b.height end return a.map < b.map end)
  if #out == 0 then return nil, gid end
  return out, gid
end

-- The character's place on a map: x, y in 0..1, or nil (nothing, 0, 0, or out of range)
local function posOn(id, unit)
  if type(id) ~= "number" then return nil end
  local x, y = xyOf(ask(cmap("GetPlayerMapPosition"), id, unit or "player"))
  if not x or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil end
  return x, y
end
Dungeon.posOn = posOn

---------------------------------------------------------------------------------------------------------------
-- NS.Dungeon.here(): cached, stale after a zone event or MAX_AGE seconds
---------------------------------------------------------------------------------------------------------------

local cache = { at = false, value = false, stale = true, last = false }
local changeFns = {}
Dungeon.computed = 0           -- times here() was worked out (the tests read it: no per-frame work)

local function compute()
  Dungeon.computed = Dungeon.computed + 1
  if Dungeon.inInstance() ~= true then return nil end
  local id = bestMap()
  if not id then return nil end
  local art = artOf(id)
  if not art then return nil end
  local info = mapInfo(id)
  local inst = instanceFacts() or {}
  local out = { map = id, name = (info and info.name) or inst.name or ("Map " .. id), kind = inst.kind,
                instanceID = inst.id }
  local floors = floorsOf(id)
  if floors then
    out.floors = {}
    for i, f in ipairs(floors) do
      local fi = f.map == id and info or mapInfo(f.map)
      out.floors[i] = { map = f.map, name = f.name or (fi and fi.name) or ("Floor " .. i), art = artOf(f.map) ~= nil }
      if f.map == id then out.floor = i end
    end
    if not out.floor then             -- the group did not list the map the character is on: it is a floor of its own
      table.insert(out.floors, 1, { map = id, name = out.name, art = true })
      out.floor = 1
    end
  else
    out.floors = { { map = id, name = out.name, art = true } }
    out.floor = 1
  end
  return out
end

local function sameHere(a, b)
  if not a or not b then return a == b end
  return a.map == b.map and a.floor == b.floor and #a.floors == #b.floors
end

local function layerDirty()
  local W = NS.Window
  if isTable(W) and isFn(W.layerDirty) then pcall(W.layerDirty, Dungeon.LAYER) end
end

function Dungeon.here()
  local t = now()
  if cache.stale or not cache.at or t - cache.at >= Dungeon.MAX_AGE or t < cache.at then
    local okC, v = pcall(compute)
    v = okC and v or nil
    local before = cache.value or nil
    cache.value, cache.at = v or false, t
    cache.stale = false
    if not sameHere(before, v) then
      layerDirty()
      for _, fn in ipairs(changeFns) do pcall(fn, v) end
    end
  end
  return cache.value or nil
end

function Dungeon.forget() cache.stale = true end
function Dungeon.onChange(fn) if isFn(fn) then changeFns[#changeFns + 1] = fn end end

-- The named area inside an instance: the sub-zone text, else the minimap's zone text, when it is not just the
-- instance's (or zone's) own name. nil outside an instance or when the client names nothing.
function Dungeon.area()
  if Dungeon.inInstance() ~= true then return nil end
  local sub = ask(rawget(_G, "GetSubZoneText"))
  local mini = ask(rawget(_G, "GetMinimapZoneText"))
  local real = ask(rawget(_G, "GetRealZoneText"))
  local inst = instanceFacts()
  local h = cache.value or nil
  local function plain(s)
    if type(s) ~= "string" or not s:match("%S") then return false end
    if s == real or (inst and s == inst.name) or (h and s == h.name) then return false end
    return true
  end
  if plain(sub) then return sub end
  if plain(mini) then return mini end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- The caption layer (the fallback when no position answers)
---------------------------------------------------------------------------------------------------------------

-- Inside a dungeon or a raid the game gives no map for (seen in game 2026-11-20: Ruins of Lordaeron, and the client's
-- UiMap table has no dungeon map at all): whatever map Candle shows is NOT where the character is, so it says so.
-- Battlegrounds and arenas are left alone (the client has maps for the battlegrounds). -> text | nil
Dungeon.KIND_WORD = { party = "a dungeon", raid = "a raid" }
function Dungeon.noMapCaption()
  if Dungeon.inInstance() ~= true then return nil end
  local inst = instanceFacts()
  local word = inst and Dungeon.KIND_WORD[inst.kind or ""]
  if not word then return nil end
  local name = inst.name and inst.name:match("%S") and inst.name or nil
  -- a dungeon whose own map tiles Candle draws (Dungeon.ART, the art section below): the second half is not said
  local art = isFn(Dungeon.artHere) and Dungeon.artHere() or nil
  if art then
    return "You are inside " .. art.name .. ", " .. word .. ".\nThis map is not where you are."
  end
  return "You are inside " .. (name and (name .. ", " .. word) or word)
    .. ".\nThe game has no map of it: this map is not where you are."   -- two lines: it must fit a narrow map
end

-- ctx: the window's (RULES.md: mapID, shown, ...; ctx.art on an art map, the art section below). -> text | nil
function Dungeon.caption(ctx)
  if not isTable(ctx) or ctx.shown == false then return nil end
  if isTable(ctx.art) then return Dungeon.artCaption(ctx.art) end
  if type(ctx.mapID) ~= "number" then return nil end
  local h = Dungeon.here()
  if not h then return Dungeon.noMapCaption() end
  local onFloor = nil
  for i, f in ipairs(h.floors or {}) do if f.map == ctx.mapID then onFloor = i end end
  if ctx.mapID ~= h.map and not onFloor then return nil end
  local area = Dungeon.area()
  if ctx.mapID ~= h.map then
    local f = h.floors[h.floor]
    local name = f and f.name or "another floor"
    return "You are on another floor: " .. name .. (area and (" (" .. area .. ")") or "")
  end
  if posOn(h.map) then return nil end       -- the window's own marker shows where
  if area then return "You are in: " .. area end
  return nil
end

local parts = setmetatable({}, { __mode = "k" })   -- holder -> { text, bg }
function Dungeon.partsOf(holder) return parts[holder] end       -- the tests read the caption's frames

local function skinCall(o, m, ...)
  local fn = field(o, m)
  if isFn(fn) then return pcall(fn, o, ...) end
  return false
end

Dungeon.layer = {
  key = Dungeon.LAYER,
  level = 40,
  build = function(holder)
    if not isTable(holder) or parts[holder] then return end
    local K = NS.Skin
    local txt, bg
    if isTable(K) and isFn(K.text) then
      local ok, fs = pcall(K.text, holder, "crumb", K.C and K.C.gold)
      if ok then txt = fs end
    end
    if not txt then
      local ok, fs = pcall(holder.CreateFontString, holder, nil, "OVERLAY", "GameFontNormal")
      if ok then txt = fs end
    end
    if not isTable(txt) then return end
    if isTable(K) and isFn(K.rect) then
      local ok, t = pcall(K.rect, holder, K.C and K.C.bar, "BORDER", nil, 0.85)
      if ok then bg = t end
    end
    skinCall(txt, "SetPoint", "TOP", holder, "TOP", 0, -10)
    if isTable(bg) then              -- the backing follows the text's own edges (never an estimated width)
      skinCall(bg, "SetPoint", "TOPLEFT", txt, "TOPLEFT", -8, 4)
      skinCall(bg, "SetPoint", "BOTTOMRIGHT", txt, "BOTTOMRIGHT", 8, -4)
      skinCall(bg, "Hide")
    end
    skinCall(txt, "Hide")
    parts[holder] = { text = txt, bg = bg, where = "top" }
  end,
  place = function(holder, ctx)
    local p = parts[holder]
    if not p then return end
    local okC, cap, short = pcall(Dungeon.caption, ctx)
    cap = okC and cap or nil
    Dungeon.shown = cap
    Dungeon.shownShort = (cap and type(short) == "string") and short or nil
    -- THE ONE WINDOW (the owner, in game, 2026-12-14: nothing of ours lies on the map): with the hub's layout applied
    -- the caption is not drawn here. Dungeon.shown still says it, and the map's tools on the top bar
    -- (HubMapTools.lua, M1-238) say it: the "i" mark's first note, written beside the mark where the bar holds it.
    Dungeon.captionOnMap = not (isFn(Dungeon.hubShown) and Dungeon.hubShown() == true)   -- hubShown: S26's, below
    if cap and not Dungeon.captionOnMap then
      skinCall(p.text, "Hide")
      if p.bg then skinCall(p.bg, "Hide") end
    elseif cap then
      -- seen in game 2026-11-20: the kit's text is one line and was cut ("... a dungeon...."): give it the map's
      -- width less a margin and let it wrap (each call only where the client has it)
      local wide = isTable(ctx) and tonumber(ctx.w) or nil
      if wide and wide > 120 then skinCall(p.text, "SetWidth", wide - 60) end
      -- on an art map the window's chips (the floor at the top left, the zoom at the top right) sit at the top: the
      -- caption hangs from the map's foot there; elsewhere from its top, as before
      local where = (isTable(ctx) and isTable(ctx.art)) and "bottom" or "top"
      if p.where ~= where then
        skinCall(p.text, "ClearAllPoints")
        if where == "bottom" then skinCall(p.text, "SetPoint", "BOTTOM", holder, "BOTTOM", 0, 12)
        else skinCall(p.text, "SetPoint", "TOP", holder, "TOP", 0, -10) end
        p.where = where
      end
      skinCall(p.text, "SetWordWrap", true)
      skinCall(p.text, "SetNonSpaceWrap", false)
      skinCall(p.text, "SetMaxLines", 4)
      skinCall(p.text, "SetJustifyH", "CENTER")
      skinCall(p.text, "SetText", cap)
      skinCall(p.text, "Show")
      if p.bg then skinCall(p.bg, "Show") end
    else
      skinCall(p.text, "Hide")
      if p.bg then skinCall(p.bg, "Hide") end
    end
  end,
  hide = function(holder)
    local p = parts[holder]
    Dungeon.shown, Dungeon.shownShort = nil, nil
    if not p then return end
    skinCall(p.text, "Hide")
    if p.bg then skinCall(p.bg, "Hide") end
  end,
}

-- Registered with the window when it offers layers (MAPWIN's contract); tried at load and again at start.
Dungeon.registered = false
function Dungeon.register()
  if Dungeon.registered then return true end
  local W = NS.Window
  if not isTable(W) or not isFn(W.mapLayer) then return false end
  local ok = pcall(W.mapLayer, Dungeon.layer)
  if isTable(Dungeon.bossLayer) then pcall(W.mapLayer, Dungeon.bossLayer) end     -- the boss marks (P2-051)
  Dungeon.registered = ok and true or false
  return Dungeon.registered
end

---------------------------------------------------------------------------------------------------------------
-- The zone events: here() is stale and the layer is drawn again
---------------------------------------------------------------------------------------------------------------

local listening = false

local function onZone()
  Dungeon.forget()
  layerDirty()
end

local function listen()
  if listening or not isFn(NS.on) then return end
  listening = true
  for _, e in ipairs(Dungeon.EVENTS) do
    if not NS.on(e, onZone) then Dungeon.refused = Dungeon.refused or {} Dungeon.refused[e] = true end
  end
end
Dungeon.listen = listen

---------------------------------------------------------------------------------------------------------------
-- The original dungeons' map tiles (notes/dungeon-maps-research.md, 2026-11-20)
-- The client's file list (ManifestInterfaceData, build 1.60.1.70938) names world-map tiles for the original
-- dungeons and raids, Interface\WorldMap\<Folder>\<Folder><floor>_<1..12>, a 4 x 3 grid of 256 px tiles whose
-- visible part is 1002 x 668; the game shows none of them. The art probe (/candle dungeon art, removed 2026-12-13,
-- M1-055) found them in the install (PLAN.md 7, 2026-11-20); the window draws them through CandleMap's art maps (the
-- art section below).
---------------------------------------------------------------------------------------------------------------

-- key = what the player types; plain = the folder holds <Folder>1..12 (no floor in the name)
-- id = the instance id, GetInstanceInfo()'s 8th value (the client's own Map table, kobold-db sources/dbc/Map.csv, build
--   1.60.1.70938: ID / MapName_lang / InstanceType, checked 2026-11-20; ids = more ids drawn with the same art: Map.csv
--   has a second Naxxramas, 2921, InstanceType 1). zones = Candle's zone keys for the dungeon (KoboldDB's zone records
--   of kind dungeon / raid, checked by tests/lua/dungeon_mock.lua against the data), the one with the quests first.
Dungeon.ART = {
  { key = "ragefire", name = "Ragefire Chasm", folder = "Ragefire", floors = { 1 }, id = 389, zones = { "m213" } },
  { key = "wailing", name = "Wailing Caverns", folder = "WailingCaverns", floors = { 1 }, id = 43, zones = { "m279" } },
  { key = "deadmines", name = "The Deadmines", folder = "TheDeadmines", floors = { 1, 2 }, id = 36, zones = { "m291" } },
  { key = "shadowfang", name = "Shadowfang Keep", folder = "ShadowfangKeep", floors = { 1, 2, 3, 4, 5, 6, 7 }, id = 33, zones = { "m310" } },
  { key = "blackfathom", name = "Blackfathom Deeps", folder = "BlackFathomDeeps", floors = { 1, 2, 3 }, id = 48, zones = { "m221" } },
  { key = "stockade", name = "The Stockade", folder = "TheStockade", floors = { 1 }, id = 34, zones = { "m225" } },
  { key = "gnomeregan", name = "Gnomeregan", folder = "Gnomeregan", floors = { 1, 2, 3, 4 }, id = 90, zones = { "m226" } },
  { key = "kraul", name = "Razorfen Kraul", folder = "RazorfenKraul", floors = { 1 }, id = 47, zones = { "m301" } },
  { key = "monastery", name = "Scarlet Monastery", folder = "ScarletMonastery", floors = { 1, 2, 3, 4 }, id = 189, zones = { "m302" } },
  { key = "downs", name = "Razorfen Downs", folder = "RazorfenDowns", floors = { 1 }, id = 129, zones = { "m300" } },
  { key = "uldaman", name = "Uldaman", folder = "Uldaman", floors = { 1, 2 }, id = 70, zones = { "m230" } },
  { key = "zulfarrak", name = "Zul'Farrak", folder = "ZulFarrak", floors = { 1 }, plain = true, id = 209, zones = { "m219" } },
  { key = "maraudon", name = "Maraudon", folder = "Maraudon", floors = { 1, 2 }, id = 349, zones = { "m280" } },
  { key = "temple", name = "Sunken Temple", folder = "TheTempleofAtalhakkar", floors = { 1 }, id = 109, zones = { "m220" } },
  { key = "depths", name = "Blackrock Depths", folder = "BlackrockDepths", floors = { 1, 2 }, id = 230, zones = { "m242" } },
  { key = "spire", name = "Blackrock Spire", folder = "BlackrockSpire", floors = { 1, 2, 3, 4, 5, 6, 7 }, id = 229, zones = { "m253" } },
  { key = "diremaul", name = "Dire Maul", folder = "DireMaul", floors = { 1, 2, 3, 4, 5, 6 }, id = 429, zones = { "m234" } },
  { key = "stratholme", name = "Stratholme", folder = "Stratholme", floors = { 1, 2 }, id = 329, zones = { "m317" } },
  { key = "scholomance", name = "Scholomance", folder = "Scholomance", floors = { 1, 2, 3, 4 }, id = 289, zones = { "m306" } },
  { key = "moltencore", name = "Molten Core", folder = "MoltenCore", floors = { 1 }, id = 409, zones = { "m232" } },
  { key = "onyxia", name = "Onyxia's Lair", folder = "OnyxiasLair", floors = { 1 }, id = 249, zones = { "m248" } },
  { key = "blackwing", name = "Blackwing Lair", folder = "BlackwingLair", floors = { 1, 2, 3, 4 }, id = 469, zones = { "m287" } },
  { key = "zulgurub", name = "Zul'Gurub", folder = "ZulGurub", floors = { 1 }, plain = true, id = 309, zones = { "m233" } },
  { key = "ruins", name = "Ruins of Ahn'Qiraj", folder = "RuinsofAhnQiraj", floors = { 1 }, plain = true, id = 509, zones = { "m247" } },
  { key = "ahnqiraj", name = "Ahn'Qiraj Temple", folder = "AhnQiraj", floors = { 1, 2, 3 }, id = 531, zones = { "m320" } },
  { key = "naxxramas", name = "Naxxramas", folder = "Naxxramas", floors = { 1, 2, 3, 4, 5, 6 }, id = 533, ids = { 2921 }, zones = { "m166" } },
}
-- P3-066. Both folders contain four floors, but only the original layout matches the
-- measured rooms and boss positions. Keep the entry above intact for the workshop.
Dungeon.SCHOLOMANCE_FOLDER = "ScholomanceOLD"
for _, a in ipairs(Dungeon.ART) do
  if a.key == "scholomance" then a.folder = Dungeon.SCHOLOMANCE_FOLDER end
end
Dungeon.ART_TILE = 256          -- a tile's size; 4 x 3 of them, of which 1002 x 668 shows

function Dungeon.artPath(a, floor, i)
  if a.plain then return "Interface\\WorldMap\\" .. a.folder .. "\\" .. a.folder .. i end
  return "Interface\\WorldMap\\" .. a.folder .. "\\" .. a.folder .. floor .. "_" .. i
end

function Dungeon.artFind(word)
  word = type(word) == "string" and word:lower() or ""
  if word == "" then return nil end
  for _, a in ipairs(Dungeon.ART) do if a.key == word then return a end end
  for _, a in ipairs(Dungeon.ART) do
    if a.key:find(word, 1, true) == 1 or a.folder:lower():find(word, 1, true) then return a end
  end
  return nil
end

-- What the client's two file tests answer for a path. Each is "missing" (no such call), "raised", "nil" or a number.
function Dungeon.artTest(path)
  local out = {}
  local UA = rawget(_G, "C_UIFileAsset")
  if isTable(UA) and isFn(UA.GetFileID) then
    local ok, v = pcall(UA.GetFileID, path)
    out.asset = (not ok and "raised") or (v == nil and "nil") or v
  else
    out.asset = "missing"
  end
  local fn = rawget(_G, "GetFileIDFromPath")
  if isFn(fn) then
    local ok, v = pcall(fn, path)
    out.byPath = (not ok and "raised") or (v == nil and "nil") or v
  else
    out.byPath = "missing"
  end
  -- known: a positive number from either (a negative one is a made-up id for a file the client does not have)
  out.known = (type(out.asset) == "number" and out.asset > 0) or (type(out.byPath) == "number" and out.byPath > 0) or false
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The art in Candle's window (2026-11-20, after the art probe: "Maps look good"; notes/dungeon.md). The game gives no
-- map inside an instance (here() is nil there), so the window draws the client's own tiles of the dungeon by path,
-- through CandleMap's art maps. No picture is shipped. Nothing here makes a game call but the two file tests (artTest).
--   Dungeon.artHere()            -> { key, name, folder, floors = n, floor = 1, zoneKey, instanceID, inside = true } | nil
--   Dungeon.artFor(zoneKey)      -> { key, name, folder, floors = n, zoneKey, instanceID } | nil (one of Candle's zones)
--   Dungeon.artMap(key, i [, zoneKey]) -> what CandleMap draws for floor i | nil
--   Dungeon.mapLine()            -> one line: which map the window uses inside, and why
-- An art whose floor's first or last tile the client does not know (another locale's client) gives nil everywhere:
-- the window then does what it did before (the zone's empty state, the caption); no green squares are drawn.
---------------------------------------------------------------------------------------------------------------

Dungeon.ART_W, Dungeon.ART_H = 1002, 668      -- the visible part of the 4 x 3 grid of 256 px tiles
Dungeon.ART_BY_ID, Dungeon.ART_BY_ZONE, Dungeon.ART_BY_KEY = {}, {}, {}
for _, a in ipairs(Dungeon.ART) do
  Dungeon.ART_BY_KEY[a.key] = a
  if a.id then Dungeon.ART_BY_ID[a.id] = a end
  for _, id in ipairs(a.ids or {}) do Dungeon.ART_BY_ID[id] = a end
  for _, z in ipairs(a.zones or {}) do Dungeon.ART_BY_ZONE[z] = a end
end

-- the file tests of a floor (its tile 1 and tile 12), kept for the session per path; asked again when the client's
-- two test calls are other functions (the tests swap them)
local known = { asset = false, byPath = false, paths = {} }
Dungeon.artAsked = 0          -- floors tested so far (the tests read it: a floor is asked once)
local function floorKnown(a, fl)
  local ua = field(rawget(_G, "C_UIFileAsset"), "GetFileID")
  local fp = rawget(_G, "GetFileIDFromPath")
  if known.asset ~= ua or known.byPath ~= fp then known.asset, known.byPath, known.paths = ua, fp, {} end
  local p1 = Dungeon.artPath(a, fl, 1)
  local k = known.paths[p1]
  if k == nil then
    Dungeon.artAsked = Dungeon.artAsked + 1
    local t1, t12 = Dungeon.artTest(p1), Dungeon.artTest(Dungeon.artPath(a, fl, 12))
    k = (t1.known and t12.known) and true or false
    known.paths[p1] = k
    if not k then
      known.why = ("the client does not know %s's tiles (%s: %s, %s)"):format(a.name, p1, tostring(t1.asset), tostring(t1.byPath))
    end
  end
  return k
end
Dungeon.artFloorKnown = floorKnown
function Dungeon.artForget() known.paths = {} end

---------------------------------------------------------------------------------------------------------------
-- The dungeons new in Forever: a map put together from the minimap's own pieces (P2-030, 2026-11-22)
--
-- The game has no map picture for them. The optional data folder KoboldDB_Maps (kobold-db's notes/dungeon-tiles.md)
-- says which of the client's own minimap pieces belong to each and where each sits (from TerrainWorldMap's layout
-- data, MIT, every piece checked against the client's own table). Candle ships no picture: CandleMap draws each
-- piece by its file number, SetTexture(number). NOT SEEN IN GAME: whether Forever's client shows these files by
-- number, turns a picture by SetTexCoord's eight numbers, and turns a rectangle by SetRotation is asked of a
-- texture of ours at run time (Dungeon.piecesProbe); what it cannot do is said in plain words, never drawn wrong.
--
--   Dungeon.piecesFor(id)        id = a zone key or an instance id -> the data's record | nil
--   Dungeon.piecesWhy(zoneKey)   plain words when that dungeon has an entry but no map can be drawn; nil otherwise
--   Dungeon.piecesProbe([file])  { number, quarter, turn, why } : what a texture of ours answered (kept)
--   Dungeon.TURN_SENSE           1: a piece's left-over turn is handed to SetRotation as the data has it
--                                (TerrainWorldMap's own sense); -1 the other way. /candle dungeon turn flips it
--                                for the session: pieces that sit crooked against their neighbours mean it is wrong
-- An art key of such a map is "t" .. the instance id ("t3065"); one floor (the data has heights, no floors).
--
-- GROUND PIECES (2026-11-24, the owner's yes to decision P3-028-D2: "Ship them, checked by you in game"): the data
-- now also lists the open-air floor of these dungeons, one minimap picture per square of 533 yards, first in the
-- list and under every indoor piece (a piece with ground = true). Ruins of Lordaeron and Excavation Site: Wetlands
-- are ground only. Their file numbers could be checked against NOTHING (unchecked = true): a wrong one is a green
-- or empty square the owner reports. So a ground piece the client refuses is left out and counted, and the rest
-- of the map is still drawn; an indoor piece refused still means no map at all, as before.
---------------------------------------------------------------------------------------------------------------
Dungeon.TURN_SENSE = 1

local function piecesData(id)
  local DB = NS.DB
  local f = isTable(DB) and DB.dungeonTiles or nil
  if not isFn(f) or (type(id) ~= "string" and type(id) ~= "number") then return nil end
  local ok, r = pcall(f, id)
  if ok and isTable(r) and isTable(r.tiles) and type(r.map) == "number" then return r end
  return nil
end
Dungeon.piecesFor = piecesData

-- WHITE BLOCKS (2026-11-27; owner in game 2026-11-24: "solid white blocks" on City of Dalaran's map). A file that
-- does not exist draws GREEN on this client (seen in game 2026-11-26, P2-031-D8), so a white block is a real picture
-- of the game's that is white: a fault baked into the file (OpenMap found the same in a cave picture, 215101, "an
-- opaque white block"). No table says which pictures are like that and an addon cannot read a picture's colours, so
-- nothing here guesses. The player points at a block and takes it off:
--   Dungeon.PIECE_HIDE            file numbers left out of every piece map, for everyone (confirmed in game; none yet)
--   Dungeon.pieceHide(file, on)   the player's own list, saved (settings.dungeonHide = { [file] = true })
--   Dungeon.pieceHidden(file)     in either list
--   Dungeon.piecesAt(art, x, y)   the pieces of an art map over a point (the art's own units), topmost first
--   /candle dungeon piece | hide [number] | show <number> | show all
-- A hidden file is left out wherever it is used (a white picture is white in every place it stands).
Dungeon.PIECE_HIDE = {}
local hideMem = {}
local function hideSet()
  if isFn(NS.settings) and isFn(NS.rdObj) then
    local ok, s = pcall(NS.settings)
    if ok and isTable(s) then return NS.rdObj(s, "dungeonHide") end
  end
  return hideMem
end
function Dungeon.pieceHidden(file)
  return type(file) == "number" and (Dungeon.PIECE_HIDE[file] == true or hideSet()[file] == true)
end
function Dungeon.pieceHide(file, on)
  if type(file) ~= "number" then return false end
  hideSet()[file] = on and true or nil
  return true
end
-- the player's own hidden file numbers, lowest first
function Dungeon.piecesHiddenList()
  local out = {}
  for f, v in pairs(hideSet()) do if type(f) == "number" and v == true then out[#out + 1] = f end end
  table.sort(out)
  return out
end
function Dungeon.piecesShowAll()
  local set, n = hideSet(), 0
  for f in pairs(set) do set[f] = nil n = n + 1 end
  return n
end

-- A turned piece is tested turned both ways: which way SetRotation turns on this client is not seen, and a piece
-- too many in the answer costs nothing. Topmost first: the higher draw level, then the later in the list.
function Dungeon.piecesAt(art, ux, uy)
  local out = {}
  if not (isTable(art) and isTable(art.pieces) and type(ux) == "number" and type(uy) == "number") then return out end
  local abs = math.abs
  for i, p in ipairs(art.pieces) do
    local dx, dy, hw, hh = ux - (tonumber(p.x) or 0), uy - (tonumber(p.y) or 0), (tonumber(p.w) or 0) / 2, (tonumber(p.h) or 0) / 2
    local hit
    if p.rot then
      local c, s = math.cos(p.rot), math.sin(p.rot)
      hit = (abs(dx * c + dy * s) <= hw and abs(dy * c - dx * s) <= hh) or (abs(dx * c - dy * s) <= hw and abs(dy * c + dx * s) <= hh)
    else
      hit = abs(dx) <= hw and abs(dy) <= hh
    end
    if hit then
      out[#out + 1] = { i = i, file = p.file, w = p.w, h = p.h, level = tonumber(p.level) or 0, ground = p.ground and true or nil }
    end
  end
  table.sort(out, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    return a.i > b.i
  end)
  return out
end

-- the pieces under the mouse on the piece map Candle's window shows -> list (topmost first), art | nil, why
function Dungeon.piecesUnderCursor()
  local W = NS.Window
  local built = isTable(W) and isFn(W.built) and W.built() or nil
  local map = isTable(built) and built.map or nil
  if not (isTable(map) and isFn(map.Art) and isFn(map.CursorAt)) then return nil, "Candle's window is not open" end
  local okA, art = pcall(map.Art, map)
  if not (okA and isTable(art) and isTable(art.pieces)) then return nil, "Candle's window does not show the map of one of the new dungeons" end
  local okC, fx, fy = pcall(map.CursorAt, map)
  if not (okC and type(fx) == "number" and type(fy) == "number") then return nil, "the mouse is not over the map" end
  return Dungeon.piecesAt(art, fx * art.w, fy * art.h), art
end

local function piecesName(rec)
  local DB = NS.DB
  if isTable(DB) and isFn(DB.zone) and type(rec.zone) == "string" then
    local ok, z = pcall(DB.zone, rec.zone)
    if ok and isTable(z) and type(z.name) == "string" then return z.name end
  end
  return "this dungeon"
end

-- What a texture of ours answers: can a file be set by number, a picture turned by quarter turns, a rectangle turned
-- Only a "yes" is kept for the session (review fix 2026-11-24: one refused piece used to be kept as the answer for
-- all seven dungeons until /reload). A "no" is kept for that one file number only, so the same piece is not asked
-- over and over, and another dungeon's piece is still asked. The one test texture is made once and used again.
local probe
local probeNo, probeTex = {}, nil
function Dungeon.piecesProbe(file)
  if type(file) == "number" and probeNo[file] then return probeNo[file] end
  if probe then return probe end
  local out = { number = false, quarter = false, turn = false, why = nil }
  local tex = probeTex
  if not tex then
    local CF = rawget(_G, "CreateFrame")
    local okF, f = false, nil
    if isFn(CF) then okF, f = pcall(CF, "Frame") end
    local okT = false
    if okF and isTable(f) and isFn(field(f, "CreateTexture")) then okT, tex = pcall(f.CreateTexture, f) end
    if not (okT and (isTable(tex) or type(tex) == "userdata")) then
      out.why = "this game client gave Candle no picture to test with"
      return out                                           -- not kept: asked again
    end
    pcall(function() f:Hide() end)
    probeTex = tex
  end
  local set, coord, rot = field(tex, "SetTexture"), field(tex, "SetTexCoord"), field(tex, "SetRotation")
  if isFn(set) and type(file) == "number" then
    local ok, shown = pcall(set, tex, file)
    out.number = ok and shown ~= false
  end
  if isFn(coord) then out.quarter = (pcall(coord, tex, 0, 1, 1, 1, 0, 0, 1, 0)) and true or false end
  if isFn(rot) then out.turn = (pcall(rot, tex, 0)) and true or false end
  if not out.number then out.why = "this game client did not take a map piece by its file number"
  elseif not out.quarter then out.why = "this game client cannot turn a map piece" end
  if type(file) == "number" then
    if out.number then probe = out else probeNo[file] = out end
  end
  return out
end
function Dungeon.piecesForget() probe, probeNo, probeTex = nil, {}, nil end

-- The piece the client is asked about: the first indoor piece (every one is a row of the client's own table). A
-- map that is ground only has none: its ground pieces are asked one after another until the client takes one,
-- because a single wrong ground number must not cost the whole map. -> the probe's answer
local function piecesAsk(rec)
  for _, t in ipairs(rec.tiles) do
    if not t.ground then return Dungeon.piecesProbe(t.file) end
  end
  local p
  for _, t in ipairs(rec.tiles) do
    p = Dungeon.piecesProbe(t.file)
    if p.number then return p end
  end
  return p
end

-- can this record be drawn here -> true | false, why
local function piecesDrawable(rec)
  if #rec.tiles == 0 then return false, "none" end
  local coords = isTable(NS.DB) and NS.DB.QUARTER_COORDS or nil
  if not isTable(coords) then return false, "the data has no turns for the pieces" end
  local p = piecesAsk(rec)
  if not (p.number and p.quarter) then return false, p.why end
  if not p.turn then
    for _, t in ipairs(rec.tiles) do
      if (tonumber(t.turn) or 0) ~= 0 then return false, "this game client cannot turn a map piece by an angle" end
    end
  end
  return true
end

function Dungeon.piecesWhy(zoneKey)
  local rec = piecesData(zoneKey)
  if not rec then return nil end
  local name = piecesName(rec)
  if #rec.tiles == 0 then
    if (tonumber(rec.ground) or 0) > 0 then
      return "No map can be drawn for " .. name .. ": it is an outdoor place, and the pieces of its ground are not in Candle's data."
    end
    return "No map can be drawn for " .. name .. ": Candle's data has no map pieces for it."
  end
  local ok, why = piecesDrawable(rec)
  if ok then return nil end
  return "No map can be drawn for " .. name .. ": " .. tostring(why) .. "."
end

local function piecesInfo(rec, zoneKey)
  return { key = "t" .. rec.map, name = piecesName(rec), floors = 1, zoneKey = zoneKey or rec.zone, instanceID = rec.map,
           pieces = #rec.tiles, ground = tonumber(rec.groundPieces) or 0, unchecked = tonumber(rec.unchecked) or 0 }
end

-- the pieces of a record as CandleMap draws them (hidden files left out) -> list, how many were left out, the sense
local function piecesList(rec)
  local coords, sense, rad = NS.DB.QUARTER_COORDS, Dungeon.TURN_SENSE, math.pi / 180
  local list, hidden = {}, 0
  for _, t in ipairs(rec.tiles) do
    if Dungeon.pieceHidden(t.file) then          -- a white block taken off (see WHITE BLOCKS above)
      hidden = hidden + 1
    else
      local turn = tonumber(t.turn) or 0
      list[#list + 1] = { file = t.file, x = t.x, y = t.y, w = t.w, h = t.h, coords = coords[t.quarter] or coords[0],
                          rot = turn ~= 0 and turn * sense * rad or nil, level = t.level,
                          ground = t.ground and true or nil }
    end
  end
  return list, hidden, sense
end

local function piecesMap(key, zoneKey)
  local id = type(key) == "string" and tonumber(key:match("^t(%d+)$")) or nil
  local rec = id and piecesData(id) or nil
  if not rec or not piecesDrawable(rec) then return nil end
  local list, hidden, sense = piecesList(rec)
  if #list == 0 then return nil end
  return { art = key, name = piecesName(rec), zoneKey = zoneKey or rec.zone, floor = 1, floors = 1, tiles = {},
           pieces = list, hidden = hidden, w = rec.w, h = rec.h, sense = sense, ground = tonumber(rec.groundPieces) or 0,
           unchecked = tonumber(rec.unchecked) or 0 }
end

---------------------------------------------------------------------------------------------------------------
-- The fallback view of an ORIGINAL dungeon (ticket P2-053; the owner's ruling P2-048-D1). Where the painted floors
-- cannot carry every mark (a floor with no box, bosses off the pictures) the data ships the same dungeon put
-- together from the minimap's own pieces (NS.DB.dungeonFallback: the record of a new dungeon's map). Candle offers
-- it as ONE MORE CHOICE after the painted floors: floor number #painted + 1 of the same art key. The painted floors
-- stay first and are drawn as before. A dungeon with no fallback in the data, or whose pieces this client cannot
-- draw, is unchanged. NOT SEEN IN GAME.
--   Dungeon.fallbackFor(id)      id = an art key, a zone key or an instance id -> the data's record | nil
--   Dungeon.FALLBACK_NAME        the choice's name on the floor chip
---------------------------------------------------------------------------------------------------------------
Dungeon.FALLBACK_NAME = "Whole dungeon, from the minimap"
Dungeon.BOSS_ON_FALLBACK = "on the minimap view"

local function fallbackData(a)
  local DB = NS.DB
  local f = isTable(DB) and DB.dungeonFallback or nil
  if not (isTable(a) and isFn(f)) then return nil end
  local ok, r = pcall(f, a.id)
  if ok and isTable(r) and isTable(r.tiles) and #r.tiles > 0 and type(r.map) == "number"
    and (tonumber(r.w) or 0) > 0 and (tonumber(r.h) or 0) > 0 and piecesDrawable(r) then return r end
  return nil
end
function Dungeon.fallbackFor(id)
  local a = type(id) == "number" and Dungeon.ART_BY_ID[id]
    or type(id) == "string" and (Dungeon.ART_BY_KEY[id] or Dungeon.ART_BY_ZONE[id]) or nil
  return fallbackData(a)
end

local function infoOf(a, zoneKey)
  local fb = fallbackData(a)
  return { key = a.key, name = a.name, folder = a.folder, floors = #a.floors + (fb and 1 or 0), painted = #a.floors,
           fallback = fb and true or nil, zoneKey = zoneKey or (a.zones and a.zones[1]) or nil, instanceID = a.id }
end

function Dungeon.artFor(zoneKey)
  local a = type(zoneKey) == "string" and Dungeon.ART_BY_ZONE[zoneKey] or nil
  if not a then                                    -- a dungeon new in Forever: its map from the minimap's pieces
    local rec = type(zoneKey) == "string" and piecesData(zoneKey) or nil
    if rec and piecesDrawable(rec) then return piecesInfo(rec, zoneKey) end
    return nil
  end
  if not floorKnown(a, a.floors[1]) then return nil end
  return infoOf(a, zoneKey)
end

Dungeon.artWhy = "not asked yet"
function Dungeon.artHere()
  if Dungeon.inInstance() ~= true then Dungeon.artWhy = "not in an instance" return nil end
  local inst = instanceFacts()
  local id = inst and inst.id
  local a = id and Dungeon.ART_BY_ID[id] or nil
  if not a then
    local rec = type(id) == "number" and piecesData(id) or nil
    if rec then                                    -- a dungeon new in Forever: its map from the minimap's pieces
      local ok, why = piecesDrawable(rec)
      if ok then
        local out = piecesInfo(rec)
        out.floor, out.inside, out.instanceName, out.kind = 1, true, inst.name, inst.kind
        Dungeon.artWhy = "inside " .. out.name .. " (instance " .. id .. "): " .. out.pieces .. " minimap pieces"
        return out
      end
      Dungeon.artWhy = tostring(inst.name or "this instance") .. " (instance " .. id .. "): "
        .. (why == "none" and "the data has no map pieces for it" or tostring(why))
      return nil
    end
    Dungeon.artWhy = tostring(inst and inst.name or "this instance") .. " (instance " .. tostring(id) .. ") has no map tiles in Dungeon.ART"
    return nil
  end
  if not floorKnown(a, a.floors[1]) then Dungeon.artWhy = tostring(known.why) return nil end
  local out = infoOf(a)
  out.floor, out.inside, out.instanceName, out.kind = 1, true, inst.name, inst.kind
  out.instanceID = id
  Dungeon.artWhy = "inside " .. a.name .. " (instance " .. id .. ")"
  return out
end

function Dungeon.artMap(key, i, zoneKey)
  local a = type(key) == "string" and Dungeon.ART_BY_KEY[key] or nil
  if not a then return piecesMap(key, zoneKey) end
  i = floor(tonumber(i) or 1)
  local fb = fallbackData(a)
  local views = #a.floors + (fb and 1 or 0)
  if fb and i == views then
    -- the fallback view (P2-053): the same dungeon from the minimap's pieces, measured in yards as a new dungeon's map
    local list, hidden, sense = piecesList(fb)
    if #list == 0 then return nil end
    return { art = a.key, name = a.name, zoneKey = zoneKey or (a.zones and a.zones[1]) or nil, floor = i, floors = views,
             painted = #a.floors, fallback = true, tiles = {}, pieces = list, hidden = hidden, w = fb.w, h = fb.h,
             sense = sense, ground = 0, unchecked = 0 }
  end
  local fl = a.floors[i]
  if not fl or not floorKnown(a, fl) then return nil end
  local tiles = {}
  for k = 1, 12 do tiles[k] = Dungeon.artPath(a, fl, k) end
  return { art = a.key, name = a.name, zoneKey = zoneKey or (a.zones and a.zones[1]) or nil, floor = i, floors = views,
           painted = #a.floors, hasFallback = fb and true or nil, file = fl, tiles = tiles, w = Dungeon.ART_W, h = Dungeon.ART_H }
end

-- The caption on an art map (ctx.art = CandleMap's art table): inside that dungeon, what is still true; inside
-- another instance, that this map is not where the character is; outside, nothing.
-- (M1-238) A second answer where the caption asks something of the player: those words alone, for a place too narrow
-- for the whole caption (the hub's top bar: Dungeon.shownShort).
Dungeon.PICK_FLOOR = "Pick the floor you are on."
function Dungeon.artCaption(art)
  local h = Dungeon.artHere()
  if h and isTable(art) and h.key == art.art then
    local floors = (tonumber(art.floors) or 1) > 1
    if Dungeon.pointerCaption then
      local text = Dungeon.pointerCaption(art, h.instanceID)
      if text then return text, floors and Dungeon.PICK_FLOOR or nil end
    end
    return "You are inside " .. h.name .. ".\nThe game gives no position here"
      .. (floors and ": pick the floor you are on." or "."), floors and Dungeon.PICK_FLOOR or nil
  end
  return Dungeon.noMapCaption()
end

---------------------------------------------------------------------------------------------------------------
-- The boss list beside a dungeon's map (ticket P2-050). Logic only: no game call. The names and their order are
-- the game's own table, through the optional data folder KoboldDB_Maps (NS.DB.dungeonBosses); without that folder,
-- or for a dungeon the table names no boss for, every call answers nil and nothing is shown.
--   Dungeon.bossesFor(id)          id = a zone key, an instance id or a piece map's art key ("t3065") -> the
--                                  data's record | nil
--   Dungeon.bossList(id)           -> { map, zone, title = "Bosses", rows = { { id, ids, name, order, placed, boss } },
--                                  placed = how many rows have a place, foot = the closing line | nil } | nil
--                                  A row's id is the game's encounter number: the later tickets light a boss's
--                                  mark from it (NS.Window.bossRow(id) is the row's frame).
--   Dungeon.bossFit(n, room, foot) how many of n names fit in `room` pixels of height -> shown, more, height
--                                  (more > 0: the last line drawn says "and <more> more"; shown == 0: no room)
---------------------------------------------------------------------------------------------------------------
Dungeon.BOSS_TITLE = "Bosses"
Dungeon.BOSS_NO_PLACES = "Nobody has recorded where these bosses stand yet."
-- the original dungeons (P2-052): the words after a name, and the closing line of a floor nothing can be placed on
Dungeon.BOSS_OFF_MAP = "not on this map"
Dungeon.BOSS_NO_BOX = "No boss is marked on this floor: Candle's data cannot place anything on this picture."
-- the list's measures in pixels: its width, the gap to the map's edge, the room kept for the chips above it and
-- for the caption and the entrance note at the map's foot, a line, the head, the closing line (up to three lines)
Dungeon.BOSS = { w = 260, x = 8, top = 38, foot = 92, pad = 8, row = 15, head = 18, close = 46 }

function Dungeon.bossesFor(id)
  if type(id) == "string" then
    local n = tonumber(id:match("^t(%d+)$"))
    if n then id = n end
  end
  if type(id) ~= "number" and type(id) ~= "string" then return nil end
  local DB = NS.DB
  if not (isTable(DB) and isFn(DB.dungeonBosses)) then return nil end
  local ok, rec = pcall(DB.dungeonBosses, id)
  if not (ok and isTable(rec) and isTable(rec.bosses) and #rec.bosses > 0) then return nil end
  return rec
end

---------------------------------------------------------------------------------------------------------------
-- The painted floors of the ORIGINAL dungeons and what the data can put on them (ticket P2-052). Logic only.
-- The data (KoboldDB_Maps) says, per painted floor, which piece of the world its picture shows, and per boss the
-- floors whose picture holds its place. Candle's floor i of a dungeon is the data's floor with the same picture
-- folder and floor number; a floor of Candle's with no such entry has NO BOX: nothing can be placed on it.
--   Dungeon.artEntry(id)          the Dungeon.ART entry for an art key, a zone key or an instance id | nil
--   Dungeon.floorFit(id)          -> { art, map, n = Candle's floors, data = { [Candle's floor] = the data's n-th },
--                                 candle = { [the data's n-th] = Candle's floor } } | nil (no such dungeon, no data)
--   Dungeon.bossFloors(fit, boss) -> { place, floors = { Candle's floors, ascending }, floor = the one certain
--                                 floor | nil, unsure, offMap = no floor Candle draws holds it, fromJournal, seen }
--                                 | nil for a boss with no place
--   Dungeon.floorWords(floors)    { 2 } -> "floor 2"; { 2, 3 } -> "floor 2 or 3"; { 1, 2, 3 } -> "floors 1 to 3"
--   Dungeon.floorBossMarks(id, i) the boss marks of Candle's floor i -> { map, floor, marks } | nil. A boss with a
--                                 certain floor is in that floor's list only; a boss whose floor is not certain is
--                                 in the list of every floor it could be on, flagged floorUnsure
--   Dungeon.bossGo(row, shown)    the floor the map turns to when a row of the boss list is picked | nil
---------------------------------------------------------------------------------------------------------------
local function dbCall(name, ...)
  local DB = NS.DB
  if not (isTable(DB) and isFn(DB[name])) then return nil end
  local ok, a, b, c = pcall(DB[name], ...)
  if ok then return a, b, c end
  return nil
end

local function artEntry(id)
  if type(id) == "number" then return Dungeon.ART_BY_ID[id] end
  if type(id) == "string" then return Dungeon.ART_BY_KEY[id] or Dungeon.ART_BY_ZONE[id] end
  return nil
end
Dungeon.artEntry = artEntry

function Dungeon.floorFit(id)
  local a = artEntry(id)
  if not a then return nil end
  local rec = dbCall("dungeonFloors", a.id)
  if not (isTable(rec) and isTable(rec.floors)) then return nil end
  local out = { art = a, map = a.id, n = #a.floors, data = {}, candle = {} }
  for n, f in ipairs(rec.floors) do
    if isTable(f) and f.art == a.folder then
      for i, fl in ipairs(a.floors) do
        if fl == f.floor then out.data[i], out.candle[n] = n, i end
      end
    end
  end
  return out
end

-- a place of the data (a boss's floorPlace, a quest place) -> its floors on Candle's pictures, and what is known
local function floorsOfPlace(fit, p)
  if not (isTable(fit) and isTable(p) and isTable(p.floors)) then return nil end
  local floors, seen = {}, {}
  for _, n in ipairs(p.floors) do
    local i = fit.candle[n]
    if i and not seen[i] then seen[i] = true floors[#floors + 1] = i end
  end
  table.sort(floors)
  local unsure = #floors > 1 or (#floors == 1 and p.floorUnsure == true)
  return { place = p, floors = floors, floor = (not unsure) and floors[1] or nil, unsure = unsure,
           offMap = #floors == 0, fromJournal = p.floorFromJournal == true and not unsure,
           seen = p.floorSeen == true and not unsure }
end
Dungeon.floorsOfPlace = floorsOfPlace

function Dungeon.bossFloors(fit, boss)
  return floorsOfPlace(fit, isTable(boss) and boss.floorPlace or nil)
end

function Dungeon.floorWords(floors)
  if not isTable(floors) or #floors == 0 then return nil end
  local n = #floors
  if n == 1 then return "floor " .. floors[1] end
  if n == 2 then return "floor " .. floors[1] .. " or " .. floors[2] end
  if floors[n] - floors[1] == n - 1 then return "floors " .. floors[1] .. " to " .. floors[n] end
  local parts = {}
  for i = 1, n - 1 do parts[i] = tostring(floors[i]) end
  return "floor " .. table.concat(parts, ", ") .. " or " .. floors[n]
end

function Dungeon.floorBossMarks(id, floorI)
  local fit = Dungeon.floorFit(id)
  floorI = floor(tonumber(floorI) or 1)
  local n = fit and fit.data[floorI] or nil
  if not n then return nil end
  local spots = dbCall("dungeonBossFloorSpots", fit.map, n)
  if not isTable(spots) then return nil end
  local marks = {}
  for _, s in ipairs(spots) do
    local b = isTable(s) and s.boss or nil
    local x, y = isTable(s) and tonumber(s.x) or nil, isTable(s) and tonumber(s.y) or nil
    if isTable(b) and type(b.name) == "string" and b.name ~= "" and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      local info = Dungeon.bossFloors(fit, b)
      if info and not info.offMap then
        local p = info.place
        marks[#marks + 1] = { id = b.id, ids = b.ids, name = b.name, x = x, y = y,
          unconfirmed = p.unconfirmed == true, unseen = p.unseen == true, oneFight = p.oneFight == true,
          walks = p.walks == true, fights = tonumber(p.fights), players = tonumber(p.players), source = p.source,
          floors = info.floors, floorUnsure = info.unsure, fromJournal = info.fromJournal, floorSeen = info.seen,
          group = p.group == true, summoned = p.summoned == true, far = p.far == true, painted = true, boss = b }
      end
    end
  end
  if #marks == 0 then return nil end
  return { map = fit.map, floor = floorI, marks = marks }
end

-- The boss marks of an original dungeon's fallback view (P2-053): every boss with a place that falls inside the
-- map's box and on one of its pieces. The same facts as on a painted floor; no floor doubt here (the view has no
-- floors). -> { map, w, h, view = the view's number among the floors, fallback = true, marks } | nil
function Dungeon.fallbackBossMarks(id)
  local a = artEntry(id)
  local box = a and Dungeon.fallbackFor(a.id) or nil
  if not box then return nil end
  local spots = dbCall("dungeonFallbackBossSpots", a.id)
  if not isTable(spots) then return nil end
  local shape = { pieces = {} }
  local rad = math.pi / 180
  for i, t in ipairs(box.tiles) do
    local turn = tonumber(t.turn) or 0
    shape.pieces[i] = { file = t.file, x = t.x, y = t.y, w = t.w, h = t.h, rot = turn ~= 0 and turn * rad or nil, level = t.level }
  end
  local fit = Dungeon.floorFit(a.id)
  local marks = {}
  for _, s in ipairs(spots) do
    local b = isTable(s) and s.boss or nil
    local x, y = isTable(s) and tonumber(s.x) or nil, isTable(s) and tonumber(s.y) or nil
    local p = isTable(b) and b.floorPlace or nil
    if isTable(p) and type(b.name) == "string" and b.name ~= "" and x and y and s.inside == true
      and x >= 0 and x <= box.w and y >= 0 and y <= box.h and #Dungeon.piecesAt(shape, x, y) > 0 then
      local info = fit and Dungeon.bossFloors(fit, b) or nil
      marks[#marks + 1] = { id = b.id, ids = b.ids, name = b.name, x = x / box.w, y = y / box.h,
        unconfirmed = p.unconfirmed == true, unseen = p.unseen == true, oneFight = p.oneFight == true,
        walks = p.walks == true, fights = tonumber(p.fights), players = tonumber(p.players), source = p.source,
        floors = info and info.floors or nil, group = p.group == true, summoned = p.summoned == true,
        far = p.far == true, fallback = true, boss = b }
    end
  end
  if #marks == 0 then return nil end
  return { map = a.id, w = box.w, h = box.h, view = #a.floors + 1, fallback = true, marks = marks }
end

function Dungeon.bossGo(row, shown)
  local fl = isTable(row) and (row.go or row.floors) or nil      -- row.go: its floors and the fallback view (P2-053)
  if not (isTable(fl) and #fl > 0) then return nil end
  shown = tonumber(shown) or 0
  for i, f in ipairs(fl) do
    if f == shown then return #fl > 1 and fl[i % #fl + 1] or nil end
  end
  return fl[1]
end

-- Dungeon.bossList(id [, view]): view = the art map the window shows (its floor decides the closing line), or nil.
-- In an original dungeon a row also says the boss's floor: row.floors, row.floor (certain), row.unsure, row.offMap,
-- and row.note = the words after its name ("floor 2", "floors 1 to 6, unsure", "not on this map", "not placed");
-- row.dim = a boss that has no mark anywhere on these pictures.
function Dungeon.bossList(id, view)
  local rec = Dungeon.bossesFor(id)
  if not rec then return nil end
  local fit = Dungeon.floorFit(rec.map)                 -- an original dungeon whose floors the data knows, else nil
  local rows, placed = {}, 0
  for _, b in ipairs(rec.bosses) do
    if isTable(b) and type(b.name) == "string" and b.name ~= "" then
      local info = fit and Dungeon.bossFloors(fit, b) or nil
      local has = isTable(b.place) or info ~= nil
      if has then placed = placed + 1 end
      local row = { id = b.id, ids = b.ids, name = b.name, order = #rows + 1, placed = has, boss = b }
      if info then
        row.floors, row.floor, row.unsure, row.offMap = info.floors, info.floor, info.unsure, info.offMap
        if info.offMap then
          row.note, row.dim = Dungeon.BOSS_OFF_MAP, true
        elseif fit.n > 1 then
          row.note = Dungeon.floorWords(info.floors)
        end
      end
      rows[#rows + 1] = row
    end
  end
  if #rows == 0 then return nil end
  if placed > 0 then
    for _, row in ipairs(rows) do
      if not row.placed then row.note, row.dim = Dungeon.BOSS_NOT_PLACED, true end
    end
  end
  -- the fallback view (P2-053): the bosses marked on it can be turned to. A boss that is off the painted pictures
  -- says it is on that view instead of "not on this map"; a boss whose floor is not certain goes there after the
  -- floors it could be on
  local fb = fit and Dungeon.fallbackBossMarks(rec.map) or nil
  if fb then
    local on = {}
    for _, mk in ipairs(fb.marks) do on[mk.id] = true end
    for _, row in ipairs(rows) do
      if on[row.id] then
        row.onFallback = true
        if row.offMap then
          -- on that view itself the words are not needed: the boss is marked on the map shown
          row.note = not (isTable(view) and view.fallback) and Dungeon.BOSS_ON_FALLBACK or nil
          row.dim, row.go = nil, { fb.view }
        elseif row.unsure then
          row.go = {}
          for i, f in ipairs(row.floors) do row.go[i] = f end
          row.go[#row.go + 1] = fb.view
        end
      end
    end
  end
  local foot = placed == 0 and Dungeon.BOSS_NO_PLACES or nil
  local isView = isTable(view) and (not view.pieces or view.fallback)        -- an art map of an original dungeon
  local shown = isView and floor(tonumber(view.floor) or 1) or nil
  if not foot and fit and shown and not view.fallback and not fit.data[shown] then foot = Dungeon.BOSS_NO_BOX end
  return { map = rec.map, zone = rec.zone, title = Dungeon.BOSS_TITLE, rows = rows, placed = placed, foot = foot,
           floors = fit and fit.n or nil, views = fit and (fit.n + (fb and 1 or 0)) or nil, floor = shown,
           fallback = isView and view.fallback and true or nil }
end

-- The bosses' numbers (S26): { [encounter number] = n } for a dungeon (a zone key, an instance id or a piece map's art
-- key). n is the number the dungeon page gives a boss (WikiDungeon.bossRows: this list in the fights' order, numbered),
-- the number of its square on the page's map, of its row on the hub's Bosses tab and of its mark on our map while the
-- hub is on: ONE order, never two. nil when the dungeon has no list. Kept per dungeon while the data is the same.
local numbersKept = {}
function Dungeon.bossNumbers(id)
  local WDg = NS.WikiDungeon
  local key = id
  if isTable(WDg) and isFn(WDg.keyOf) then
    local okK, k = pcall(WDg.keyOf, type(id) == "string" and (tonumber(id:match("^t(%d+)$")) or id) or id)
    if okK and type(k) == "string" then key = k end
  end
  if type(key) ~= "string" then return nil end
  local WD = NS.WikiData
  local of = (isTable(WD) and isFn(WD.dataOf)) and select(2, pcall(WD.dataOf)) or false
  local hit = numbersKept[key]
  if hit and hit.of == of then return hit.map end
  local rows = nil
  if isTable(WDg) and isFn(WDg.bossRows) then
    local ok, r = pcall(WDg.bossRows, key)
    rows = ok and isTable(r) and r or nil
  end
  local map = nil
  for i, r in ipairs(rows or {}) do
    map = map or {}
    for _, e in ipairs(isTable(r.ids) and r.ids or { r.id }) do
      if e ~= nil and map[e] == nil then map[e] = tonumber(r.order) or i end
    end
  end
  numbersKept[key] = { of = of, map = map }
  return map
end

function Dungeon.bossMoreLine(more)
  return "and " .. tostring(more) .. " more: a bigger window shows them"
end

function Dungeon.bossFit(n, room, foot)
  local B = Dungeon.BOSS
  n, room = floor(tonumber(n) or 0), tonumber(room) or 0
  local fixed = B.pad * 2 + B.head + (foot and B.close or 0)
  local lines = floor((room - fixed) / B.row)          -- lines of names (or "and n more") that fit
  if n < 1 or lines < 1 then return 0, 0, 0 end
  local shown, more = n, 0
  if n > lines then
    shown = lines - 1                                  -- the last line says how many are left out
    more = n - shown
    if shown < 1 then return 0, 0, 0 end
  end
  return shown, more, fixed + (shown + (more > 0 and 1 or 0)) * B.row
end

---------------------------------------------------------------------------------------------------------------
-- Boss marks on the maps of the dungeons new in Forever (ticket P2-051). The places are the optional data
-- folder's (NS.DB.dungeonBossSpots): where EG Link's players met each boss, in yards on the dungeon's box of map
-- pieces, so a mark goes where a piece would. EVERY place today is "unconfirmed": seen by other players, not by us.
-- Such a mark is a hollow ring with a dot (a place Candle is sure of is a filled disc: the quest marks), and its
-- hover says so in words. Nothing here is where the character is: the game gives no position in a dungeon.
--   Dungeon.bossMarks(id)        id as Dungeon.bossesFor -> { map, w, h, marks = { { id, ids, name, x, y (0..1 of
--                                the box), unconfirmed, oneFight, walks, fights, players, boss } } } | nil (no
--                                folder, no box, or no boss with a place inside the box)
--   Dungeon.bossMarksOn(art)     the same for the art map the window shows, nil when the switch is off
--   Dungeon.bossTip(mark | list) -> rows { text, colour } for Skin.tipShow
--   Dungeon.bossMarkAt(px, py)   the marks drawn within reach of a point of the layer's holder -> list | nil
--   Dungeon.bossLight(id | nil)  light one boss's mark (nil: none)
--   Dungeon.bossHover([off])     run 5 times a second while marks are drawn: the cursor on a name of the boss
--                                list lights its mark; on a mark, the hover text and its name lit. Our frames
--                                take no mouse (as People.lua's, review M12): the map keeps its drag and clicks
--   Dungeon.bossView             what is drawn: { map, n, drawn, lit, hover } | nil
---------------------------------------------------------------------------------------------------------------
Dungeon.BOSS_LAYER = "dungeon-bosses"
Dungeon.BOSS_MARK = { size = 18, dot = 6, lit = 26, reach = 10, every = 0.2,
  ring = "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga", disc = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga",
  colour = { 0.96, 0.92, 0.82 }, litColour = { 1.00, 0.82, 0.00 }, unsureAlpha = 0.55, same = 9 }
Dungeon.BOSS_KEY_WORD = "boss"
Dungeon.BOSS_NOT_PLACED = "not placed"
Dungeon.BOSS_TIP = {
  walks = "This boss walks.",
  floorUnsure = "Possible location on ",
  group = "A fight against several: this is the middle of them.",
  summoned = "A summoned boss: this is where the fight starts.",
  wanted = "Wanted for: ",
}

function Dungeon.bossMarks(id)
  if type(id) == "string" then
    local n = tonumber(id:match("^t(%d+)$"))
    if n then id = n end
  end
  if type(id) ~= "number" and type(id) ~= "string" then return nil end
  local DB = NS.DB
  if not (isTable(DB) and isFn(DB.dungeonBossSpots) and isFn(DB.dungeonTiles)) then return nil end
  local okS, spots = pcall(DB.dungeonBossSpots, id)
  local okT, box = pcall(DB.dungeonTiles, id)
  if not (okS and isTable(spots) and okT and isTable(box)) then return nil end
  local bw, bh = tonumber(box.w), tonumber(box.h)
  if not (bw and bh and bw > 0 and bh > 0) then return nil end
  local marks = {}
  for _, s in ipairs(spots) do
    local b = isTable(s) and s.boss or nil
    local x, y = isTable(s) and tonumber(s.x) or nil, isTable(s) and tonumber(s.y) or nil
    if isTable(b) and type(b.name) == "string" and b.name ~= "" and x and y and s.inside == true
      and x >= 0 and x <= bw and y >= 0 and y <= bh then
      local p = isTable(b.place) and b.place or {}
      marks[#marks + 1] = { id = b.id, ids = b.ids, name = b.name, x = x / bw, y = y / bh,
        unconfirmed = p.unconfirmed ~= false, oneFight = p.oneFight == true, walks = p.walks == true,
        fights = tonumber(p.fights), players = tonumber(p.players), source = p.source, boss = b }
    end
  end
  if #marks == 0 then return nil end
  return { map = box.map, w = bw, h = bh, marks = marks }
end

local function bossSwitch()
  local WM = NS.WorldMap
  if isTable(WM) and isFn(WM.bossMarks) then
    local ok, on = pcall(WM.bossMarks)
    if ok then return on == true end
  end
  return true
end

-- the boss marks of the art map the window shows: a map of pieces of a new dungeon (P2-051), or a painted floor
-- of an original one (P2-052); nil when the switch is off
function Dungeon.bossMarksOn(art)
  if not (isTable(art) and type(art.art) == "string") then return nil end
  if not bossSwitch() then return nil end
  if art.fallback then return Dungeon.fallbackBossMarks(art.art) end       -- an original dungeon from pieces (P2-053)
  if art.pieces then
    -- a new dungeon: a boss that a shown quest asks for says so (P2-054). Which quests show is the one marks
    -- model's answer, through the window (Win.bossQuests); without it the marks are as before
    local m = Dungeon.bossMarks(art.art)
    local W = NS.Window
    local zone = art.zoneKey
    if m and isTable(W) and isFn(W.bossQuests) and type(zone) == "string" then
      local ok, by = pcall(W.bossQuests, zone)
      if ok and isTable(by) then
        for _, mk in ipairs(m.marks) do
          local list = nil
          for _, enc in ipairs(isTable(mk.ids) and mk.ids or { mk.id }) do
            for _, q in ipairs(isTable(by[enc]) and by[enc] or {}) do
              list = list or {}
              local dup = false
              for _, have in ipairs(list) do if have.id == q.id then dup = true end end
              if not dup then list[#list + 1] = q end
            end
          end
          mk.quests = list
        end
      end
    end
    return m
  end
  return Dungeon.floorBossMarks(art.art, art.floor)
end

local function bossTipOne(m, rows)
  local T = Dungeon.BOSS_TIP
  rows[#rows + 1] = { text = m.name, colour = { 1, 0.82, 0 } }
  if m.floorUnsure and isTable(m.floors) then
    rows[#rows + 1] = { text = T.floorUnsure .. tostring(Dungeon.floorWords(m.floors)) .. "." }
  end
  if m.group then rows[#rows + 1] = { text = T.group } end
  if m.summoned then rows[#rows + 1] = { text = T.summoned } end
  if m.walks then rows[#rows + 1] = { text = T.walks } end
  -- a new dungeon: the quests shown that ask for this boss (P2-054)
  for _, q in ipairs(isTable(m.quests) and m.quests or {}) do
    rows[#rows + 1] = { text = T.wanted .. tostring(q.name or ("quest " .. tostring(q.id))), colour = { 1, 0.82, 0 } }
  end
end
function Dungeon.bossTip(m)
  if not isTable(m) then return {} end
  local list = m.name and { m } or m
  local rows = {}
  for _, one in ipairs(list) do
    if isTable(one) and type(one.name) == "string" then
      bossTipOne(one, rows)
    end
  end
  return rows
end

-- ---- the drawing: a pool of frames on the holder the window made ----------------------------------------------------
local bossPools = setmetatable({}, { __mode = "k" })        -- holder -> { frames = { rec } }
local bossNow = nil                                         -- { holder, pool, n }: what is drawn now
local bossLit = nil
local bossHold = nil  -- a click that switches views, until the cursor moves
function Dungeon.bossPoolOf(holder) return bossPools[holder] end     -- the tests read the marks' frames

local function bossFrame(pool, holder, i)
  local rec = pool.frames[i]
  if rec then return rec end
  local CF = rawget(_G, "CreateFrame")
  if not isFn(CF) then return nil end
  local ok, f = pcall(CF, "Frame", nil, holder)
  if not ok or not isTable(f) then return nil end
  skinCall(f, "EnableMouse", false)
  local function tex(sub)
    local okT, t = pcall(f.CreateTexture, f, nil, "ARTWORK", nil, sub)
    return okT and isTable(t) and t or nil
  end
  local back, ring, dot = tex(0), tex(1), tex(2)
  if not (back and ring and dot) then skinCall(f, "Hide") return nil end
  local M = Dungeon.BOSS_MARK
  skinCall(back, "SetTexture", M.disc)
  skinCall(back, "SetVertexColor", 0.06, 0.05, 0.04, 0.55)
  skinCall(ring, "SetTexture", M.ring)
  skinCall(dot, "SetTexture", M.disc)
  for _, t in ipairs({ back, ring, dot }) do skinCall(t, "SetPoint", "CENTER", f, "CENTER", 0, 0) end
  rec = { frame = f, back = back, ring = ring, dot = dot, on = false }
  pool.frames[i] = rec
  return rec
end

-- (S26) the hub's layout applied: the window's own answer (Win.hubShown); with the hub off nothing below is made
local function hubShown()
  local W = NS.Window
  if not (isTable(W) and isFn(W.hubShown)) then return false end
  local ok, on = pcall(W.hubShown)
  return ok and on == true
end
Dungeon.hubShown = hubShown
-- the mark's number (S26, the hub on only): the boss's number on the Bosses tab and the dungeon page, in the ring
-- where the dot is; beside the ring's top right corner when a quest mark shares the spot (the badge shows through the
-- ring). Made the first time a number is drawn, so with the hub off no text is ever made.
Dungeon.BOSS_NUMBER = { size = 10, dx = -3, dy = -3 }
local function bossNumber(rec, n, c, a)
  if n == nil then
    if rec.num then skinCall(rec.num, "Hide") end
    rec.numText = nil
    return
  end
  if not rec.num then
    local K = NS.Skin
    local fs = (isTable(K) and isFn(K.text)) and select(2, pcall(K.text, rec.frame, "small")) or nil
    if not isTable(fs) then return end
    if isFn(K.font) then pcall(K.font, fs, "small", Dungeon.BOSS_NUMBER.size) end
    skinCall(fs, "SetJustifyH", "CENTER")
    rec.num = fs
  end
  local fs = rec.num
  skinCall(fs, "ClearAllPoints")
  if rec.shared then
    skinCall(fs, "SetPoint", "BOTTOMLEFT", rec.frame, "TOPRIGHT", Dungeon.BOSS_NUMBER.dx, Dungeon.BOSS_NUMBER.dy)
  else
    skinCall(fs, "SetPoint", "CENTER", rec.frame, "CENTER", 0, 0)
  end
  skinCall(fs, "SetText", tostring(n))
  skinCall(fs, "SetTextColor", c[1], c[2], c[3], a)
  skinCall(fs, "Show")
  rec.numText = tostring(n)
end

-- Use the wiki's encounter artwork. A quest sharing the spot keeps its badge.
local function bossPortrait(rec, size, alpha)
  local A = NS.CompendiumEncounterArt
  if rec.face then rec.face:Hide() rec.badge:Hide() end
  if not (rec.number and A and not rec.shared) then return false end
  if not rec.face then
    rec.face = rec.frame:CreateTexture(nil, "ARTWORK", nil, 3)
    rec.face:SetPoint("CENTER")
    A.round(rec.frame, rec.face)
    rec.badge = rec.frame:CreateTexture(nil, "ARTWORK", nil, 4)
    rec.badge:SetTexture(Dungeon.BOSS_MARK.disc)
    rec.badge:SetVertexColor(.08,.06,.04,1)
    rec.badge:SetPoint("CENTER", rec.frame, "BOTTOMRIGHT", -4, 4)
    rec.badge:SetSize(16,16)
  end
  local m = rec.item
  if rec.portraitID ~= m.id then
    if not A.paint(rec.face, A.icon(m.boss, m.id, m.name)) then return false end
    rec.portraitID = m.id
  end
  rec.face:SetSize(size-4, size-4)
  rec.face:SetAlpha(alpha)
  rec.badge:SetAlpha(alpha)
  rec.face:Show()
  rec.badge:Show()
  return true
end

local function bossDress(rec, lit)
  local M = Dungeon.BOSS_MARK
  local s, c = lit and M.lit or M.size, lit and M.litColour or M.colour
  if rec.number and NS.CompendiumEncounterArt and not rec.shared then
    s = lit and 40 or 34
    c = lit and M.litColour or {.89,.71,.39}
  end
  skinCall(rec.frame, "SetSize", s, s)
  skinCall(rec.back, "SetSize", s, s)
  skinCall(rec.ring, "SetSize", s, s)
  -- a quest mark on the same spot (P2-054; rec.shared): the ring alone, with no backing and no dot, so the quest's
  -- badge shows through the ring instead of being covered by it
  skinCall(rec.back, rec.shared and "Hide" or "Show")
  -- (S26) with the hub on the number takes the dot's place (rec.number: set only then)
  skinCall(rec.dot, (rec.shared or rec.number ~= nil) and "Hide" or "Show")
  -- a boss whose floor is not certain is drawn on every floor it could be on, fainter (lit: full strength)
  local a = (not lit and isTable(rec.item) and rec.item.floorUnsure) and M.unsureAlpha or 1
  skinCall(rec.ring, "SetVertexColor", c[1], c[2], c[3], a)
  skinCall(rec.dot, "SetSize", M.dot, M.dot)
  skinCall(rec.dot, "SetVertexColor", c[1], c[2], c[3], a)
  if rec.number ~= nil or rec.num then bossNumber(rec, rec.number, c, a) end
  if bossPortrait(rec, s, a) and rec.num then
    rec.num:ClearAllPoints()
    rec.num:SetPoint("CENTER",rec.badge,"CENTER",0,0)
  end
  rec.lit, rec.size, rec.alpha, rec.dressed, rec.dressedShared = lit and true or false, s, a, rec.item, rec.shared
  rec.dressedNum = rec.number
end

-- the quest marks the window draws on the map shown (their places in map units, 0 to 100), to tell a boss mark
-- that shares its spot with one
local function questSpots()
  local W = NS.Window
  local v = isTable(W) and isTable(W.view) and W.view or nil
  local out = {}
  if not (v and isTable(v.dungeonQuests)) then return out end
  for _, list in ipairs({ v.places, v.markers }) do
    for _, p in ipairs(isTable(list) and list or {}) do
      if type(p.x) == "number" and type(p.y) == "number" and p.shown ~= false then out[#out + 1] = p end
    end
  end
  return out
end
function Dungeon.bossLitNow() return bossLit end

function Dungeon.bossLight(id)
  if id == bossLit then return end
  bossLit, bossHold = id, nil
  if Dungeon.bossView then Dungeon.bossView.lit = id end
  if not bossNow then return end
  for i = 1, bossNow.n do
    local rec = bossNow.pool.frames[i]
    if rec and rec.item then
      local lit = false
      if id ~= nil then
        for _, n in ipairs(isTable(rec.item.ids) and rec.item.ids or { rec.item.id }) do if n == id then lit = true end end
      end
      if rec.lit ~= lit then bossDress(rec, lit) end
    end
  end
end

function Dungeon.bossMarkAt(px, py)
  if not (bossNow and type(px) == "number" and type(py) == "number") then return nil end
  local reach, out = Dungeon.BOSS_MARK.reach, nil
  for i = 1, bossNow.n do
    local rec = bossNow.pool.frames[i]
    local radius = rec and math.max(reach,(rec.size or 0)/2) or reach
    if rec and rec.on and rec.item and math.abs(px - rec.px) <= radius and math.abs(py - rec.py) <= radius then
      out = out or {}
      out[#out + 1] = rec.item
      out.frame = out.frame or rec.frame
    end
  end
  return out
end

local function bossHideAll(holder)
  local pool = bossPools[holder]
  if pool then
    for _, rec in ipairs(pool.frames) do
      if rec.on then skinCall(rec.frame, "Hide") rec.on = false end
      rec.item = nil
    end
  end
  if bossNow and bossNow.holder == holder then bossNow = nil end
end

-- the hover: the cursor's place against the list's lines and the marks (no frame of ours takes the mouse)
local bossTipOwner = nil
local function numOf(o, m)
  local fn = field(o, m)
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, o)
  return ok and type(v) == "number" and v or nil
end
local function cursorPosition()
  local GC = rawget(_G, "GetCursorPosition")
  if not isFn(GC) then return nil end
  local ok, x, y = pcall(GC)
  if ok then return tonumber(x), tonumber(y) end
end
-- the cursor in a frame's own pixels from its top left -> x, y | nil
local function cursorIn(frame)
  if not isTable(frame) then return nil end
  local cx, cy = cursorPosition()
  local scale, left, top = numOf(frame, "GetEffectiveScale") or 1, numOf(frame, "GetLeft"), numOf(frame, "GetTop")
  if not (cx and cy and left and top and scale > 0) then return nil end
  return cx / scale - left, top - cy / scale
end
local function tipUp()
  local T = rawget(_G, "GameTooltip")
  if not (isTable(T) and isFn(field(T, "IsShown"))) then return false, nil end
  local ok, s = pcall(T.IsShown, T)
  if not (ok and s) then return false, nil end
  local owner = nil
  if isFn(field(T, "GetOwner")) then
    local ok2, o = pcall(T.GetOwner, T)
    owner = ok2 and o or nil
  end
  return true, owner
end
local function bossUntip()
  if not bossTipOwner then return end
  local up, owner = tipUp()
  local K = NS.Skin
  if (not up or owner == bossTipOwner) and isTable(K) and isFn(K.tipHide) then pcall(K.tipHide) end
  bossTipOwner = nil
end

-- a quest mark's tooltip that had a boss's lines added: once the cursor is off the boss, the quest mark's own text
-- again (while that mark still has the tooltip)
local bossBoth = nil
local function bossBothOff()
  if not bossBoth then return end
  local owner = bossBoth.owner
  bossBoth = nil
  local up, now = tipUp()
  local K = NS.Skin
  if up and now == owner and isFn(owner.candleTip) and isTable(K) and isFn(K.tipShow) then
    local ok, rows = pcall(owner.candleTip)
    if ok and isTable(rows) then pcall(K.tipShow, owner, rows) end
  end
end

-- The legacy list can move when a boss opens another floor. The mark that lands under the old row
-- (Lord Pythas when Skum opens the whole caves) is not a new hover until the cursor moves.
function Dungeon.bossClick(id, map, to)
  Dungeon.bossLight(id)
  bossHold = nil
  if not to then return end
  bossUntip()
  bossBothOff()
  local x, y = cursorPosition()
  if x and y then bossHold = { x = x, y = y, map = map, floor = to } end
end

function Dungeon.bossHover(off)
  local W = NS.Window
  local function rowLight(id)
    if isTable(W) and isFn(W.bossLight) then pcall(W.bossLight, id) end
  end
  if off or not bossNow then
    bossUntip()
    bossBoth = nil
    Dungeon.bossLight(nil)
    rowLight(nil)
    return nil
  end
  if bossHold then
    local v = isTable(W) and isTable(W.view) and W.view.bosses
    local x, y = cursorPosition()
    if v and v.map == bossHold.map and v.floor == bossHold.floor and x == bossHold.x and y == bossHold.y then
      return "name", bossLit
    end
    bossHold = nil
  end
  -- 1. a name of the boss list: its mark lights
  local built = isTable(W) and isFn(W.built) and W.built() or nil
  local ui = isTable(built) and built.mapUi or nil
  if ui and isFn(W.bossRowAt) then
    local x, y = cursorIn(ui)
    local okR, row = false, nil
    if x then okR, row = pcall(W.bossRowAt, x, y) end
    if okR and isTable(row) and row.id then
      bossUntip()
      Dungeon.bossLight(row.id)
      rowLight(row.id)
      if Dungeon.bossView then Dungeon.bossView.hover = "name" end
      return "name", row.id
    end
  end
  -- 2. a mark: its hover text, and its name in the list lit
  local hx, hy = cursorIn(bossNow.holder)
  local hit = hx and Dungeon.bossMarkAt(hx, hy) or nil
  if hit then
    local id = hit[1].id
    Dungeon.bossLight(id)
    rowLight(id)
    local up, owner = tipUp()
    local K = NS.Skin
    if up and isTable(owner) and owner ~= bossTipOwner and isFn(owner.candleTip) then
      -- a quest mark of ours lies under the same point and has the tooltip (P2-054): its text and the boss's in
      -- one hover, so both can be pointed at. Shown once per mark and boss, not five times a second
      if not (bossBoth and bossBoth.owner == owner and bossBoth.id == id) then
        local okQ, rows = pcall(owner.candleTip)
        local all = {}
        for _, r in ipairs(okQ and isTable(rows) and rows or {}) do all[#all + 1] = r end
        for _, r in ipairs(Dungeon.bossTip(hit)) do all[#all + 1] = r end
        if isTable(K) and isFn(K.tipShow) then pcall(K.tipShow, owner, all) end
        bossBoth = { owner = owner, id = id }
      end
    elseif not up or (bossTipOwner and owner == bossTipOwner) then        -- another tooltip (not a mark of ours) wins
      if not (up and bossTipOwner == hit.frame) then
        if isTable(K) and isFn(K.tipShow) then pcall(K.tipShow, hit.frame, Dungeon.bossTip(hit)) end
        bossTipOwner = hit.frame
      end
    end
    if Dungeon.bossView then Dungeon.bossView.hover = "mark" end
    return "mark", id
  end
  bossUntip()
  bossBothOff()
  -- (S26) with the hub on, the boss picked on the Bosses tab stays lit while nothing is pointed at
  local rest = Dungeon.bossPicked()
  Dungeon.bossLight(rest)
  rowLight(rest)
  if Dungeon.bossView then Dungeon.bossView.hover = nil end
  return nil
end

-- (S26) The hub's Bosses tab (HubShelfData's boss rows). A row picked (NS.Hub.select: the boss at the side, as a
-- monster row) lights its mark and turns the map to the boss's floor, as a line of the box over the map did
-- (Win.bossPick: a boss on one certain floor turns there; one whose floor is not certain turns to the next of its
-- floors on each pick; the minimap view where it is the boss's). The turn is made on the next frame: done inside the
-- hub's "pick" news it would paint the shelf twice in one frame (the state's news, then the pick's own).
--   Dungeon.bossPicked() -> the encounter number of the boss row picked (the hub on), else nil
--   Dungeon.bossListen()    the hub's "pick" heard, once; called only while the hub's layout is applied
--   Dungeon.bossTurnLog     { turns, last }: what the picks turned (tests)
Dungeon.bossTurnLog = { turns = 0, last = nil }
function Dungeon.bossPicked()
  if not hubShown() then return nil end
  local Hb = NS.Hub
  local sel = (isTable(Hb) and isFn(Hb.selected)) and select(2, pcall(Hb.selected)) or nil
  return isTable(sel) and tonumber(sel.encounter) or nil
end
local turnDriver, turnTo = nil, nil
local function turnNow()
  local to = turnTo
  turnTo = nil
  if turnDriver then skinCall(turnDriver, "SetScript", "OnUpdate", nil) end
  if not (to and hubShown()) then return end
  local Hb, W = NS.Hub, NS.Window
  local host = (isTable(Hb) and isFn(Hb.host)) and select(2, pcall(Hb.host)) or nil
  local st = isTable(host) and host.state or (isTable(W) and W.state) or nil
  if isTable(st) and isFn(st.setFloor) then
    pcall(st.setFloor, st, to)
    Dungeon.bossTurnLog.turns = Dungeon.bossTurnLog.turns + 1
    Dungeon.bossTurnLog.last = to
  end
end
Dungeon.bossTurnNow = turnNow         -- (tests) what the next frame does
local function heard(why)
  if why ~= "pick" or not hubShown() then return end
  local Hb, W = NS.Hub, NS.Window
  local sel = (isTable(Hb) and isFn(Hb.selected)) and select(2, pcall(Hb.selected)) or nil
  local enc = isTable(sel) and tonumber(sel.encounter) or nil
  if not enc then return end
  Dungeon.bossLight(enc)
  local art = (isTable(W) and isFn(W.artShown)) and select(2, pcall(W.artShown)) or nil
  if not (isTable(art) and art.zoneKey == sel.zone and isTable(sel.list)) then return end
  local to = Dungeon.bossGo(sel.list, art.floor)
  if not to then return end
  turnTo = to
  if turnDriver == nil then
    turnDriver = false
    local CF = rawget(_G, "CreateFrame")
    if isFn(CF) then
      local ok, d = pcall(CF, "Frame")
      if ok and isTable(d) then turnDriver = d end
    end
  end
  if turnDriver then
    skinCall(turnDriver, "SetScript", "OnUpdate", function() pcall(turnNow) end)
  else
    turnNow()
  end
end
local listening = false
function Dungeon.bossListening() return listening end
function Dungeon.bossListen()
  if listening then return true end
  local Hb = NS.Hub
  if not (isTable(Hb) and isFn(Hb.listen)) then return false end
  listening = true
  Hb.listen(heard)
  return true
end

local bossDriver = nil
local function bossTicking(on)
  if bossDriver == nil then
    bossDriver = false
    local CF = rawget(_G, "CreateFrame")
    if isFn(CF) then
      local ok, d = pcall(CF, "Frame")
      if ok and isTable(d) then bossDriver = d end
    end
  end
  if not bossDriver or bossDriver.ticking == on then return end
  bossDriver.ticking = on
  if on then
    local since = 0
    skinCall(bossDriver, "SetScript", "OnUpdate", function(_, dt)
      since = since + (tonumber(dt) or 0)
      if since < Dungeon.BOSS_MARK.every then return end
      since = 0
      pcall(Dungeon.bossHover)
    end)
  else
    skinCall(bossDriver, "SetScript", "OnUpdate", nil)
  end
end

-- Keep names clear of other portraits and quest pins.
local function bossLabels(pool,n,ctx,quests)
  local busy = {}
  local function reserve(x,y,w,h)
    busy[#busy+1] = {x-w/2,y-h/2,x+w/2,y+h/2}
  end
  for _,p in ipairs(quests) do reserve(p[1],p[2],30,30) end
  for i=1,n do
    local r = pool.frames[i]
    if r and r.on then reserve(r.px,r.py,46,46) end
  end
  local function fits(x,y,w)
    if x-w/2<3 or x+w/2>ctx.w-3 or y<14 or y>ctx.h-14 then return false end
    for _,b in ipairs(busy) do
      if x+w/2>b[1] and x-w/2<b[3] and y+11>b[2] and y-11<b[4] then return false end
    end
    return true
  end
  for i=1,n do
    local r = pool.frames[i]
    if r and r.title then r.title:Hide() r.plate:Hide() end
    if r and r.on and r.number and r.face and not r.shared and ctx.w and ctx.h then
      if not r.title then
        r.title = NS.Skin.text(r.frame,"small")
        r.title:SetJustifyH("CENTER")
        r.plate = r.frame:CreateTexture(nil,"BACKGROUND")
        r.plate:SetColorTexture(.065,.054,.046,.91)
      end
      r.title:SetText(r.item.name)
      local ok, measured = skinCall(r.title,"GetStringWidth")
      local width = math.ceil(ok and tonumber(measured) or #r.item.name*7)+12
      local gap = width/2+25
      for _,offset in ipairs({{gap,0},{-gap,0},{0,-36},{0,36}}) do
        local dx,dy = offset[1],offset[2]
        if fits(r.px+dx,r.py+dy,width) then
          reserve(r.px+dx,r.py+dy,width+4,22)
          r.plate:ClearAllPoints()
          r.plate:SetSize(width,20)
          r.plate:SetPoint("CENTER",r.frame,"CENTER",dx,-dy)
          r.title:ClearAllPoints()
          r.title:SetPoint("CENTER",r.plate,"CENTER")
          r.title:SetTextColor(1,.91,.7,r.alpha)
          r.title:Show()
          r.plate:Show()
          break
        end
      end
    end
  end
end

Dungeon.bossLayer = {
  key = Dungeon.BOSS_LAYER,
  level = 30,
  build = function(holder)
    if isTable(holder) and not bossPools[holder] then bossPools[holder] = { frames = {} } end
  end,
  place = function(holder, ctx)
    local pool = bossPools[holder]
    if not pool then return 0 end
    -- The first floor may be empty (Scholomance). Listen for a pick on another
    -- floor even if this is the first dungeon opened since login.
    local hub = isTable(ctx) and isTable(ctx.art) and hubShown()
    if hub then Dungeon.bossListen() end
    local model = isTable(ctx) and Dungeon.bossMarksOn(ctx.art) or nil
    if not (model and isFn(ctx.toPixel)) then
      bossHideAll(holder)
      Dungeon.bossView = nil
      bossTicking(false)
      Dungeon.bossHover(true)
      return 0
    end
    local n, drawn = #model.marks, 0
    -- the quest marks drawn on this map, in the layer's own pixels: a boss mark within BOSS_MARK.same pixels of
    -- one shares its spot with it
    local quests, same = {}, Dungeon.BOSS_MARK.same
    for _, q in ipairs(questSpots()) do
      local qx, qy = ctx.toPixel(q.x / 100, q.y / 100)
      if qx and qy then quests[#quests + 1] = { qx, qy } end
    end
    -- (S26) the hub on: each mark carries its boss's number (the Bosses tab's and the dungeon page's)
    local numbers = nil
    if hub then numbers = Dungeon.bossNumbers(ctx.art.zoneKey or ctx.art.art) or false end
    local rings = {}
    for i, m in ipairs(model.marks) do
      local rec = bossFrame(pool, holder, i)
      if rec then
        local px, py = ctx.toPixel(m.x, m.y)
        rec.item = m
        rec.shared = false
        rec.number = nil
        if numbers then
          for _, e in ipairs(isTable(m.ids) and m.ids or { m.id }) do rec.number = rec.number or numbers[e] end
        end
        for _, q in ipairs(px and py and quests or {}) do
          if math.abs(q[1] - px) <= same and math.abs(q[2] - py) <= same then rec.shared = true break end
        end
        rec.truePx, rec.nudged = px, nil
        if px and py and numbers then
          -- (S26) two numbered rings closer than a ring's width hide each other's number: the later one (data order)
          -- moves right by a ring's width until it is clear (deterministic; its place true to within the nudge)
          local step, moved = Dungeon.BOSS_MARK.size, true
          if NS.CompendiumEncounterArt then step = step * 2 end
          while moved do
            moved = false
            for _, o in ipairs(rings) do
              if math.abs(o[1] - px) < step and math.abs(o[2] - py) < step then px, moved = px + step, true break end
            end
          end
          if px ~= rec.truePx then rec.nudged = px - rec.truePx end
          rings[#rings + 1] = { px, py }
        end
        if px and py then
          rec.px, rec.py = px, py
          local lit = bossLit ~= nil and bossLit == m.id
          if rec.lit ~= lit or not rec.size or rec.dressed ~= m or rec.dressedShared ~= rec.shared
            or rec.dressedNum ~= rec.number then bossDress(rec, lit) end
          skinCall(rec.frame, "ClearAllPoints")
          skinCall(rec.frame, "SetPoint", "CENTER", holder, "TOPLEFT", px, -py)
          if not rec.on then skinCall(rec.frame, "Show") rec.on = true end
          drawn = drawn + 1
        elseif rec.on then
          skinCall(rec.frame, "Hide")
          rec.on = false
        end
      end
    end
    for i = n + 1, #pool.frames do
      local rec = pool.frames[i]
      if rec.on then skinCall(rec.frame, "Hide") rec.on = false end
      rec.item = nil
    end
    bossLabels(pool,n,ctx,quests)
    bossNow = { holder = holder, pool = pool, n = n }
    Dungeon.bossView = { map = model.map, n = n, drawn = drawn, lit = bossLit, floor = model.floor,
      numbered = numbers and true or nil }
    bossTicking(true)
    return drawn
  end,
  hide = function(holder)
    bossHideAll(holder)
    Dungeon.bossView = nil
    bossTicking(false)
    Dungeon.bossHover(true)
  end,
}

---------------------------------------------------------------------------------------------------------------
-- Quest places inside a dungeon (ticket P2-054). Logic only. The data (NS.DB.dungeonQuests, kobold-db's
-- notes/dungeon-quests.md) says where the original game's database puts the people and things the quests of an
-- ORIGINAL dungeon name: who gives a quest, who takes it, what it wants. EVERY such place is the original game's
-- (2006), NOT SEEN IN WOW FOREVER. This only says where each place falls on the map shown; WHICH of them is drawn
-- is Marks.lua's, the one model of what any map draws (Marks.build with opts.dungeon), so the Marks menu, the
-- tracked rule and the colours are the outdoor ones.
--   Dungeon.questPlaces(art)       art = the art map shown (Dungeon.artMap's answer): a painted floor of an original
--                                  dungeon, or its fallback view. -> { map, zone, art, floor, fallback, quests = {
--                                  [quest id] = { { role = "giver" | "turnin" | "objective", key = "n639", kind =
--                                  "npc" | "object", id, name, leftOut, points, spots = { { x, y (map units 0 to
--                                  100), floorUnsure, floors } } } } } } | nil (a new dungeon, no data)
--                                  A place with a certain floor is on that floor only; a place whose floor is not
--                                  certain is on every floor it could be on; a place off the painted pictures is on
--                                  the fallback view only. A thing with more than 8 spawn points (leftOut) has no spot.
--   Dungeon.questLeftOut(zoneKey, questId)   the things of one quest that are left out by the 8-point rule ->
--                                  { { key, kind, id, name, points, role } } (the quest box names them)
--   Dungeon.questBosses(id)        a NEW dungeon: { [quest id] = { encounter numbers } } | nil: the quests that want
--                                  a boss whose place ships. No other quest place exists for a new dungeon
---------------------------------------------------------------------------------------------------------------
local function thingName(t)
  local DB = NS.DB
  local f = isTable(DB) and (t.kind == "object" and DB.object or DB.npc) or nil
  if isFn(f) then
    local ok, rec = pcall(f, t.id)
    if ok and isTable(rec) and type(rec.name) == "string" and rec.name ~= "" then return rec.name end
  end
  return (t.kind == "object" and "object " or "creature ") .. tostring(t.id)
end

local function questEntry(mark)
  local t = mark.thing
  return { role = mark.role, key = t.key, kind = t.kind, id = t.id, name = thingName(t), leftOut = t.leftOut == true or nil,
           points = tonumber(t.points), spots = {} }
end

function Dungeon.questPlaces(art)
  if not (isTable(art) and type(art.art) == "string") then return nil end
  if art.pieces and not art.fallback then return nil end              -- a new dungeon's map of pieces
  local a = Dungeon.ART_BY_KEY[art.art]
  local rec = a and dbCall("dungeonQuests", a.id) or nil
  local fit = a and Dungeon.floorFit(a.id) or nil
  if not (isTable(rec) and isTable(rec.quests) and fit) then return nil end
  local out = { map = a.id, zone = rec.zone, art = a.key, floor = floor(tonumber(art.floor) or 1),
                fallback = art.fallback and true or nil, quests = {} }
  -- every quest with its things (the left-out ones too, with no spot), in the data's order
  local entryOf = {}                                                -- [quest id] = { [role .. key] = entry }
  for id, list in pairs(rec.quests) do
    if type(id) == "number" and isTable(list) then
      local es, by = {}, {}
      for _, mark in ipairs(list) do
        if isTable(mark) and isTable(mark.thing) and type(mark.role) == "string" then
          local e = questEntry(mark)
          es[#es + 1] = e
          by[mark.role .. e.key] = e
        end
      end
      out.quests[id], entryOf[id] = es, by
    end
  end
  if art.fallback then
    local box = Dungeon.fallbackFor(a.id)
    if not box then return out end
    local shape, rad = { pieces = {} }, math.pi / 180
    for i, t in ipairs(box.tiles) do
      local turn = tonumber(t.turn) or 0
      shape.pieces[i] = { file = t.file, x = t.x, y = t.y, w = t.w, h = t.h, rot = turn ~= 0 and turn * rad or nil, level = t.level }
    end
    for id, list in pairs(rec.quests) do
      for _, mark in ipairs(isTable(list) and list or {}) do
        local e = entryOf[id] and entryOf[id][tostring(mark.role) .. tostring(mark.thing and mark.thing.key)] or nil
        for _, p in ipairs(e and isTable(mark.thing.places) and mark.thing.places or {}) do
          local x, y, inside = dbCall("dungeonFallbackSpot", a.id, p.north, p.west)
          if x and y and inside == true and #Dungeon.piecesAt(shape, x, y) > 0 then
            e.spots[#e.spots + 1] = { x = x / box.w * 100, y = y / box.h * 100 }
          end
        end
      end
    end
    return out
  end
  local n = fit.data[out.floor]
  local spots = n and dbCall("dungeonQuestFloorSpots", a.id, n) or nil
  for _, s in ipairs(isTable(spots) and spots or {}) do
    local e = isTable(s) and isTable(s.thing) and entryOf[s.quest] and entryOf[s.quest][tostring(s.role) .. tostring(s.thing.key)] or nil
    local x, y = isTable(s) and tonumber(s.x) or nil, isTable(s) and tonumber(s.y) or nil
    local info = e and floorsOfPlace(fit, s.place) or nil
    if info and not info.offMap and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
      e.spots[#e.spots + 1] = { x = x * 100, y = y * 100, floorUnsure = info.unsure or nil, floors = info.floors }
    end
  end
  return out
end

function Dungeon.questLeftOut(zoneKey, questId)
  local out = {}
  local a = type(zoneKey) == "string" and Dungeon.ART_BY_ZONE[zoneKey] or nil
  local rec = a and dbCall("dungeonQuests", a.id) or nil
  local list = isTable(rec) and isTable(rec.quests) and rec.quests[questId] or nil
  local seen = {}
  for _, mark in ipairs(isTable(list) and list or {}) do
    local t = isTable(mark) and mark.thing or nil
    if isTable(t) and t.leftOut == true and not seen[t.key] then
      seen[t.key] = true
      out[#out + 1] = { key = t.key, kind = t.kind, id = t.id, name = thingName(t), points = tonumber(t.points), role = mark.role }
    end
  end
  return out
end

function Dungeon.questBosses(id)
  if type(id) == "string" then
    local n = tonumber(id:match("^t(%d+)$"))
    if n then id = n end
  end
  if type(id) ~= "number" and type(id) ~= "string" then return nil end
  local t = dbCall("dungeonQuestBosses", id)
  return isTable(t) and t or nil
end

-- Which map the window uses inside an instance, and why (Win.statusLines and the tests read it)
function Dungeon.mapLine()
  local okH, h = pcall(Dungeon.here)
  if okH and isTable(h) then
    return ("map in use: the game's own map %s (%s): C_Map gives one here."):format(tostring(h.map), tostring(h.name))
  end
  local a = Dungeon.artHere()
  if a and a.pieces then
    local line = ("map in use: %d of the minimap's own pieces of %s (instance %s), laid out by Candle's data (KoboldDB_Maps): the"
      .. " game gives no map here. Not seen in game yet: pieces that sit crooked mean /candle dungeon turn."):format(
      a.pieces, a.name, tostring(a.instanceID))
    if (a.ground or 0) > 0 then
      line = line .. (" %d of them are ground pieces; %d of those could not be checked against the game's own tables:"
        .. " a green or empty square on the map is a wrong one, say which dungeon and where."):format(a.ground, a.unchecked or 0)
    end
    local hid = Dungeon.piecesHiddenList()
    if #hid > 0 then
      line = line .. (" Pieces you have hidden (/candle dungeon show all puts them back): %s."):format(table.concat(hid, ", "))
    end
    return line
  end
  if a then
    return ("map in use: the client's own map tiles of %s (instance %s, %d floor%s, Interface\\WorldMap\\%s): the game gives no"
      .. " map here, so Candle draws these files; floor 1 first (the game cannot say which floor you are on)."):format(a.name,
      tostring(a.instanceID), a.floors, a.floors == 1 and "" or "s", a.folder)
  end
  return "map in use: none of a dungeon: " .. tostring(Dungeon.artWhy)
    .. (Dungeon.inInstance() == true and "; the window shows the last zone with a caption." or ".")
end

---------------------------------------------------------------------------------------------------------------
-- The command
---------------------------------------------------------------------------------------------------------------

function Dungeon.command(rest)
  rest = type(rest) == "string" and rest:lower():match("^%s*(.-)%s*$") or ""
  if rest == "turn" then
    -- which way a map piece's left-over turn goes is not known for this client: flip it for the session and look
    Dungeon.TURN_SENSE = -Dungeon.TURN_SENSE
    -- the window draws its map again now (review fix 2026-11-24: this called a function that never existed, so the
    -- picture stayed as it was)
    local W = NS.Window
    local okR, redrawn = false, false
    if isTable(W) and isFn(W.redrawMap) then okR, redrawn = pcall(W.redrawMap) end
    NS.print("dungeon: the map pieces of the new dungeons now turn " .. (Dungeon.TURN_SENSE == 1 and "the first way (as shipped)"
      or "the other way") .. ((okR and redrawn) and ". The map was drawn again." or ". Open Candle's window on the dungeon to see it.")
      .. " Say which way the pieces join; it is not saved.")
  elseif rest == "piece" or rest == "pieces" then
    -- which pieces of a new dungeon's map are under the mouse (to name a white block; it only reads)
    local list, art = Dungeon.piecesUnderCursor()
    if not list then
      NS.print("dungeon: " .. tostring(art) .. ". Open Candle on one of the new dungeons, hold the mouse over the piece,"
        .. " then type this again.")
    elseif #list == 0 then
      NS.print("dungeon: no piece of " .. tostring(art.name) .. " is under the mouse there.")
    else
      local parts = {}
      for i, p in ipairs(list) do
        parts[i] = ("%d (%s)"):format(p.file, p.ground and "ground" or ("%.0f x %.0f yards, layer %d"):format(tonumber(p.w) or 0, tonumber(p.h) or 0, p.level))
      end
      NS.print(("dungeon: under the mouse on %s, top first: %s. /candle dungeon hide takes the top one off the map."):format(
        tostring(art.name), table.concat(parts, "; ")))
    end
  elseif rest == "hide" or rest:match("^hide%s") then
    local file = tonumber(rest:match("^hide%s+(%d+)$"))
    local why
    if not file and rest == "hide" then
      local list, art = Dungeon.piecesUnderCursor()
      if not list then why = tostring(art)
      elseif #list == 0 then why = "no piece of " .. tostring(art.name) .. " is under the mouse there"
      else file = list[1].file end
    elseif not file then
      why = "say /candle dungeon hide with the mouse over the piece, or /candle dungeon hide and the piece's number"
    end
    if not file then
      NS.print("dungeon: nothing hidden: " .. why .. ".")
    else
      Dungeon.pieceHide(file, true)
      local W = NS.Window
      local okR, redrawn = false, false
      if isTable(W) and isFn(W.redrawMap) then okR, redrawn = pcall(W.redrawMap) end
      NS.print(("dungeon: piece %d is hidden wherever it is used%s It stays hidden after /reload. Not the white block?"
        .. " /candle dungeon show %d puts it back; /candle dungeon show all puts every piece back. Hidden now: %s."):format(
        file, (okR and redrawn) and ". The map was drawn again." or ".", file, table.concat(Dungeon.piecesHiddenList(), ", ")))
    end
  elseif rest == "show" or rest:match("^show%s") then
    local file = tonumber(rest:match("^show%s+(%d+)$"))
    if rest == "show all" then
      local n = Dungeon.piecesShowAll()
      NS.print(("dungeon: %d hidden piece%s put back."):format(n, n == 1 and "" or "s"))
    elseif file then
      Dungeon.pieceHide(file, false)
      NS.print(("dungeon: piece %d is shown again."):format(file))
    else
      local l = Dungeon.piecesHiddenList()
      NS.print("dungeon: hidden pieces: " .. (#l > 0 and table.concat(l, ", ") or "none")
        .. ". /candle dungeon show <number> or /candle dungeon show all puts them back.")
    end
    local W = NS.Window
    if (file or rest == "show all") and isTable(W) and isFn(W.redrawMap) then pcall(W.redrawMap) end
  else
    NS.print("dungeon: /candle dungeon turn, dungeon piece, dungeon hide [number], dungeon show [number | all]"
      .. " (the map pieces of the dungeons new in Forever).")
  end
end

if isFn(NS.command) then
  NS.command("dungeon", function(rest) Dungeon.command(rest) end,
    "the map pieces of the new dungeons: turn, piece, hide [number], show [number | all]")
end

listen()
Dungeon.register()
if isFn(NS.onStart) then
  NS.onStart(function()
    Dungeon.register()
  end)
end
