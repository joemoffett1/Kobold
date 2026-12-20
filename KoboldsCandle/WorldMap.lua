-- Kobold's Candle: the game's own map window, reached through ONE adapter (notes/overlay-plan.md section 8, M1;
-- notes/worldmarks.md). Built 2026-11-19; the marks and the frame levels were seen working in game the same day.
-- The side panel on the window's right edge (D1, WorldPanel.lua) was retired the same evening (the owner: no side
-- panel; Candle's own window is the quest and map screen): a click on a mark opens Candle's window.
--
-- Candle adds onto the game's map window; it hides, moves, covers and calls nothing of the game's to change it. On
-- the game's frames this file only READS (every call through field() / get1(): the key read and the call each in
-- pcall), makes child frames of OURS (CreateFrame with theirs as the parent), uses HookScript, and passes their
-- methods to hooksecurefunc. No key is written on their tables. Every name below is TRIED. Seen on Forever (PLAN.md 7,
-- the two looks of 2026-11-19): WorldMapFrame's GetCanvas, GetCanvasScale, GetMapID, IsMaximized, OnMapChanged,
-- OnCanvasScaleChanged, HookScript, GetRight, GetEffectiveScale, the pin level manager, C_Map.GetMapInfo's mapType 3
-- for a zone; the rest is the API documentation's or Blizzard's source. Each part falls back plainly.
--
--   WM.LAYERS                      the mark layers { key, label, short, def, win } (Marks.LAYERS), in menu order
--   WM.on() / WM.layer(key [, host])   the master switch (the game's map only) / one layer (saved, typed readers;
--                                  both maps share the saved value; host "window" = Candle's own map's default)
--   WM.layers([host])              { [layer] = bool } for "game" (default) or "window"
--   WM.set(key, bool)              "on" or a layer: saved, then every listener hears "settings"
--   WM.listen(fn)                  fn(why): "show" | "hide" | "map" | "zoom" | "size" | "quest" | "settings", at once;
--                                  WorldMarks coalesces them into one refresh a frame (notes/worldmarks.md 10)
--   WM.levels([wm [, canvas]])     A.levels, read once per show of the map (reset on show and hide)
--   WM.hook()                      hooks the window once it exists (it loads on demand); true when hooked
--   A = WM.adapter:  A.wm(), A.canvas(), A.size(), A.scale(), A.mapId(), A.mapType(id), A.zoneKey([env]),
--                    A.shown(), A.logOrder(), A.levels() (fresh)  -- every call guarded, every answer checked
--   WM.debug() -> lines            what the adapter found (read by the tests; the word /candle map debug went 2026-12-13)
--   WM.wikiButton()                "Compendium" and the Marks filter at the map's top left (M1-035, M1-069, M1-080).
--                                  WM.pressCompendium() handles Compendium (Candle's window at the map shown with
--                                  the hub on, else the Compendium opened or closed)
--   WM.newMenu(parent, host) / WM.paintMenuOf(menu)   the Marks menu on a frame of ours (Candle's window's "Marks"):
--                                  every switch of what Candle's map shows, people and places too (S24,
--                                  notes/hub-marks-menu.md); one column up to WM.MENU_MAX_ROWS rows, then two
--   WM.openMarker(marker, zone)    a giver mark clicked: Candle's window opens at that zone, its list showing that
--                                  giver's quests (one quest: its box)
--   WM.sayOnce(text)               one chat line per distinct text a session
--   WM.openGame() -> ok, why       the game's own map window, from a click of Candle's "Game's map" button ONLY
--                                  (refused in combat and in controller mode; WM.opened, WM.openLine for the debug)
--   /candle map [on|off | <layer> on|off]
--
-- Settings (settings.worldMap, every value through the typed readers): on, take, log, spots, notyet, done, unsure
-- (booleans). bx, by (the candle button's offset, gone with it in slice S10) are left unread where a player has them:
-- NS.DEAD_KEYS drops top-level keys only. A layer not saved yet reads as its host's default
-- (Marks.defaults): "Not yet" is on for Candle's own map, off for the game's; a layer switched is saved for both.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WM = type(NS.WorldMap) == "table" and NS.WorldMap or {}
NS.WorldMap = WM

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor = math.floor

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

WM.LAYERS = NS.Marks.LAYERS
WM.ALIAS = { takeable = "take", objectives = "spots", turnin = "log", turnins = "log", locked = "notyet",
  maybe = "unsure" }
WM.QUEST_WAIT = 0.5          -- quest events are coalesced into one refresh at most this often (while shown)
-- the "Compendium" button's fixed place: its top left this far in from the map's top left (slice S10; it sat right of
-- the candle button before). x was 10 for the candle button until the owner's first screenshots (2026-11-19): other
-- addons' round buttons stack at the map's top left corner (about 3 to 35 px in), and the button draws above every
-- pin, so at 10 it would cover the first of them. Not seen in game at this place.
WM.BUTTON = { x = 44, y = -10 }
-- folder names of other addons that mark quests on the map (only asked whether they are loaded; never touched)
WM.OTHER_MAP_ADDONS = { "Questie", "pfQuest", "ClassicCodex", "QuestHelper", "Carbonite" }

---------------------------------------------------------------------------------------------------------------
-- Guarded reads
---------------------------------------------------------------------------------------------------------------

local function field(t, k)                -- t[k], read inside pcall (a frame's own lookup may raise)
  if not isTable(t) then return nil end
  local ok, v = pcall(function() return t[k] end)
  if ok then return v end
  return nil
end
local function has(obj, name) return isFn(field(obj, name)) end
local lastErr = false
-- obj:name(...)'s first two returns; nil when missing or on an error (the error is kept for the debug line)
local function get1(obj, name, ...)
  local fn = field(obj, name)
  if not isFn(fn) then return nil end
  local ok, v, v2 = pcall(fn, obj, ...)
  if ok then return v, v2 end
  lastErr = name .. ": " .. tostring(v)
  return nil
end
local function num(v) if type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge then return v end return nil end
local function pos(v) v = num(v) if v and v > 0 then return v end return nil end
local function global(path)
  local t = _G
  for part in path:gmatch("[^%.]+") do
    t = field(t, part)
    if t == nil then return nil end
  end
  return t
end
local function gcall(path, ...)
  local fn = global(path)
  if not isFn(fn) then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
  lastErr = path .. ": " .. tostring(a)
  return nil
end
WM.field, WM.get1, WM.has = field, get1, has

local printed = {}
function WM.sayOnce(text)
  if printed[text] then return false end
  printed[text] = true
  if isFn(NS.print) then NS.print(text) end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------------------------------------------

local mem = {}
local function settings()
  local s
  if isFn(NS.settings) then
    local ok, t = pcall(NS.settings)
    if ok and isTable(t) then s = t end
  end
  s = s or mem
  if s.worldPanel ~= nil then s.worldPanel = nil end       -- the retired side panel's switch (review MT16 e)
  if isFn(NS.rdObj) then return NS.rdObj(s, "worldMap") end
  if not isTable(s.worldMap) then s.worldMap = {} end
  return s.worldMap
end
WM.settings = settings
local function rdBool(t, k, d)
  if isFn(NS.rdBool) then return NS.rdBool(t, k, d) end
  local v = t[k]
  if type(v) ~= "boolean" then return d end
  return v
end

local DEF = NS.Marks.defaults("game")
local DEFS = { game = DEF, window = NS.Marks.defaults("window") }
function WM.on() return rdBool(settings(), "on", true) == true end
function WM.layer(key, host)
  local d = (DEFS[host] or DEF)[key]
  return d ~= nil and rdBool(settings(), key, d) == true
end
function WM.layers(host)
  local out = {}
  for _, l in ipairs(WM.LAYERS) do out[l.key] = WM.layer(l.key, host) end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- Listeners and the window's hooks
---------------------------------------------------------------------------------------------------------------

local fns = {}
local levelsCache = false          -- A.levels for the current show of the map (review GM1 / GM13 c)
function WM.listen(fn) if isFn(fn) then fns[#fns + 1] = fn end end
local function signal(why)
  if why == "show" or why == "hide" then levelsCache = false end
  for _, fn in ipairs(fns) do
    local ok, err = pcall(fn, why)
    if not ok then lastErr = "listener (" .. why .. "): " .. tostring(err) end
  end
end
WM.signal = signal

function WM.set(key, v)
  key = WM.ALIAS[key] or key
  if key ~= "on" and DEF[key] == nil then return false end
  settings()[key] = v == true
  -- Quest pins have their own map hooks. Refresh them even if the player hasn't moved the map.
  if key == "on" and isTable(NS.Pins) and isFn(NS.Pins.worldRefresh) then pcall(NS.Pins.worldRefresh) end
  signal("settings")
  return true
end

-- The detailed map's switches (ticket P2-031; Candle's own map only, the game's map is never touched): "detail" the
-- game's minimap pieces as the ground when zoomed in (on), "caves" caves put together from minimap pictures (OFF:
-- one whole cave only partly joined in game on 2026-11-26, decision P2-031-D7), "painted" the cave maps the game
-- painted itself (on; no row in the menu: /candle terrain painted). Saved with the layers.
WM.TERRAIN = { detail = { save = "terrainDetail", def = true, label = "Detailed terrain" },
               caves = { save = "terrainCaves", def = false, label = "Caves" },
               painted = { save = "terrainPainted", def = true, label = "Painted cave maps" } }
function WM.terrain(key)
  local t = WM.TERRAIN[key]
  return t ~= nil and rdBool(settings(), t.save, t.def) == true
end
function WM.setTerrain(key, on)
  local t = WM.TERRAIN[key]
  if not t then return false end
  settings()[t.save] = on == true
  signal("settings")
  return true
end
-- is the detailed map's data installed (the optional folder KoboldDB_Maps)? Without it the menu has no such row
function WM.hasTerrain()
  return isTable(NS.DB) and isFn(NS.DB.ground) and isTable(NS.Terrain)
end

-- The neighbouring zones' marks on Candle's own map (owner 2026-12-14; Marks.nearJob, notes/neighbours.md): one
-- switch, on at first, saved with the layers. Candle's own map only: the game's map draws its zone's marks alone.
WM.NEAR = { save = "nearZones", def = true, label = "Neighbouring zones" }
function WM.nearZones() return rdBool(settings(), WM.NEAR.save, WM.NEAR.def) == true end
function WM.setNearZones(on)
  settings()[WM.NEAR.save] = on == true
  signal("settings")
  return true
end

-- The boss marks on a dungeon's map (ticket P2-051; Candle's own map only): one switch, on at first, saved with the
-- layers. It is not one of Marks.LAYERS: those are kinds of quest mark, and the game's map shows no dungeon.
WM.BOSSES = { save = "bossMarks", def = true, label = "Dungeon bosses" }
function WM.bossMarks() return rdBool(settings(), WM.BOSSES.save, WM.BOSSES.def) == true end
function WM.setBossMarks(on)
  settings()[WM.BOSSES.save] = on == true
  signal("settings")
  local W, D = NS.Window, NS.Dungeon
  if isTable(W) and isFn(W.layerDirty) and isTable(D) and D.BOSS_LAYER then pcall(W.layerDirty, D.BOSS_LAYER) end
  return true
end
-- is the boss data installed (the optional folder KoboldDB_Maps, with boss places)? Without it the menu has no such row
function WM.hasBossMarks()
  local K = rawget(_G, "KoboldDB")
  return isTable(K) and isFn(K.dungeonBossSpots) and isTable(NS.DB) and isFn(NS.DB.dungeonBossSpots)
end

local A = {}
WM.adapter = A
local hooked = setmetatable({}, { __mode = "k" })   -- the map windows hooked (kept by us, never on theirs)
WM.hooks = {}

function A.wm()
  local wm = rawget(_G, "WorldMapFrame")
  if isTable(wm) then return wm end
  return nil
end
function A.canvas(wm)
  wm = wm or A.wm()
  local c = get1(wm, "GetCanvas")
  if isTable(c) then return c end
  return nil
end
-- the canvas's size in its own units; nil when not laid out (or a junk answer)
function A.size(c)
  local w, h = pos(get1(c, "GetWidth")), pos(get1(c, "GetHeight"))
  if w and h then return w, h end
  return nil
end
-- the canvas's zoom: the window's GetCanvasScale, else the canvas's own GetScale, else 1. -> scale, where from
function A.scale(wm, c)
  local s = pos(get1(wm, "GetCanvasScale"))
  if s then return s, "GetCanvasScale" end
  s = pos(get1(c, "GetScale"))
  if s then return s, "canvas GetScale" end
  return 1, "none (1)"
end
-- Frame levels for frames of ours on the canvas.
-- The game's pins take ABSOLUTE frame levels from the window's pin frame level manager (Blizzard's own UI source,
-- classic_era branch, read 2026-11-19: MapCanvas_PinFrameLevelsManager.lua starts at 2000; the explored-area layer,
-- PIN_FRAME_LEVEL_MAP_EXPLORATION, is the lowest and its frame covers the whole canvas). A frame of ours a little
-- above the canvas's own level is drawn UNDER that layer wherever a zone is explored; a city has no such layer.
-- The owner, 2026-11-19, with marks at the canvas's level + 60: "the icons are only showing up in cities for some
-- reason not in zones".
--   A.levels([wm [, canvas]]) -> { spot, giver, flame, top, how, base }
--     1. the manager (getters only): spots and givers just above the area POI pins, far below the group members and
--        the player's arrow; the button (`top`) above every pin type;
--     2. no manager: above the highest shown child of the canvas that is not ours (WM.own), the player's arrow too;
--     3. neither answers: the canvas's own level + 50 / 60 / 100 / 150, as before (a guess; the debug line says so).
--   Givers use giver .. giver + 39 (the most useful on top), so flame = giver + 44.
A.PIN_UNDER = { "PIN_FRAME_LEVEL_AREA_POI", "PIN_FRAME_LEVEL_GOSSIP", "PIN_FRAME_LEVEL_FLIGHT_POINT",
  "PIN_FRAME_LEVEL_DUNGEON_ENTRANCE", "PIN_FRAME_LEVEL_MAP_HIGHLIGHT", "PIN_FRAME_LEVEL_FOG_OF_WAR",
  "PIN_FRAME_LEVEL_MAP_EXPLORATION" }
A.PIN_OVER = { "PIN_FRAME_LEVEL_TOPMOST", "PIN_FRAME_LEVEL_AREA_POI_BANNER", "PIN_FRAME_LEVEL_CORPSE",
  "PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER", "PIN_FRAME_LEVEL_GROUP_MEMBER" }
-- the highest frame level asked for; taken as under the client's top (10000 in the API documentation; not
-- recorded on Forever: the highest level seen there is the button's 2943, PLAN.md 7)
A.MAX_LEVEL = 9900
local ours = setmetatable({}, { __mode = "k" })     -- frames of ours on the game's canvas (kept here, never on theirs)
function WM.own(f) if isTable(f) then ours[f] = true end return f end
function WM.isOurs(f) return ours[f] == true end

function A.pinLevel(wm, kind)
  local mgr = get1(wm or A.wm(), "GetPinFrameLevelsManager")
  if not isTable(mgr) then return nil end
  local fn = field(mgr, "GetValidFrameLevel")
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn, mgr, kind)            -- an unknown type may raise (TOPMOST with nothing registered)
  v = ok and num(v) or nil
  if v and v >= 1 and v <= A.MAX_LEVEL then return floor(v) end
  return nil
end
-- the highest frame level among the canvas's shown children that are not ours (at most 2000 looked at)
function A.childTop(canvas)
  local fn = field(canvas, "GetChildren")
  if not isFn(fn) then return nil end
  local kids = { pcall(fn, canvas) }
  if kids[1] ~= true then return nil end
  local hi
  for i = 2, math.min(table.maxn(kids), 2001) do
    local c = kids[i]
    if isTable(c) and not ours[c] and get1(c, "IsShown") == true then
      local l = num(get1(c, "GetFrameLevel"))
      if l and l >= 0 and l <= A.MAX_LEVEL and (not hi or l > hi) then hi = floor(l) end
    end
  end
  return hi
end
function A.levels(wm, canvas)
  wm = wm or A.wm()
  canvas = canvas or A.canvas(wm)
  local out
  local base, baseKind
  for _, k in ipairs(A.PIN_UNDER) do
    local v = A.pinLevel(wm, k)
    if v and (not base or v > base) then base, baseKind = v, k end
  end
  if base then
    local top = base + 50
    for _, k in ipairs(A.PIN_OVER) do
      local v = A.pinLevel(wm, k)
      if v and v > top then top = v end
    end
    out = { spot = base + 1, giver = base + 2, flame = base + 46, top = top + 20, base = base,
      how = "the game's pin levels (" .. baseKind:gsub("^PIN_FRAME_LEVEL_", "") .. " " .. base .. ")" }
  else
    local hi = A.childTop(canvas)
    if hi then
      out = { spot = hi + 1, giver = hi + 2, flame = hi + 46, top = hi + 70, base = hi,
        how = "above the canvas's highest child (" .. hi .. "); no pin level manager" }
    else
      local lvl = num(get1(canvas, "GetFrameLevel")) or num(get1(wm, "GetFrameLevel")) or 1
      out = { spot = lvl + 50, giver = lvl + 60, flame = lvl + 100, top = lvl + 150, base = lvl,
        how = "the canvas's own level + 50 (a guess: no pin level manager, no children read)" }
    end
  end
  local over = out.top + 10 - A.MAX_LEVEL          -- the menu sits at top + 10
  if over > 0 then
    for _, k in ipairs({ "spot", "giver", "flame", "top" }) do out[k] = math.max(1, out[k] - over) end
  end
  return out
end
-- A.levels once per show of the map (the pin levels do not change while it is open; asked again when it opens)
function WM.levels(wm, canvas)
  if levelsCache then return levelsCache end
  local lv = A.levels(wm, canvas)
  if A.shown(wm) then levelsCache = lv end
  return lv
end

function A.mapId(wm)
  local id = num(get1(wm or A.wm(), "GetMapID"))
  if id and id > 0 and id == floor(id) then return id end
  return nil
end
-- C_Map.GetMapInfo(id).mapType when the client answers a number. Taken from the API documentation's Enum.UIMapType
-- (0 cosmic, 1 world, 2 continent, 3 zone, ...): only 3 for a zone (Orgrimmar) is recorded on Forever (PLAN.md 7)
function A.mapType(id)
  if not id then return nil end
  local info = gcall("C_Map.GetMapInfo", id)
  return num(field(info, "mapType"))
end
-- Candle's zone for the map shown: "m<id>" when Candle has that zone and the client does not call the map a
-- continent or larger. Zone maps only: no walking up to a parent (marks would land in the wrong place).
function A.zoneKey(env)
  local id = A.mapId()
  if not id then return nil, "no map id" end
  local t = A.mapType(id)
  if t and t < 3 then return nil, "a continent or world map (type " .. t .. ")" end
  local key = "m" .. id
  local P = NS.Panel
  local z = isTable(P) and isFn(P.zoneRec) and P.zoneRec(key, env) or nil
  if not z then return nil, "no zone of Candle's for map " .. id end
  return key, id
end
function A.shown(wm)
  wm = wm or A.wm()
  if not wm then return false end
  local v = get1(wm, "IsVisible")
  if type(v) == "boolean" then return v end
  return get1(wm, "IsShown") == true
end
-- The game's log order: quest ids as the log lists them. The env's (Game.lua's own log walk, review GM13 d) when it
-- has one; else a walk here (C_QuestLog.GetInfo, else GetQuestIDForLogIndex); nil when the client gives nothing.
-- The list is read only.
function A.logOrder()
  if isFn(NS.env) then
    local ok, e = pcall(NS.env)
    if ok and isTable(e) and isTable(e.logOrder) then return e.logOrder end
  end
  local n = num((gcall("C_QuestLog.GetNumQuestLogEntries")))
  if not n or n <= 0 then return nil end
  local out, seen = {}, {}
  for i = 1, math.min(n, 200) do
    local e = gcall("C_QuestLog.GetInfo", i)
    local id
    if isTable(e) then
      if field(e, "isHeader") ~= true then id = num(field(e, "questID")) end
    else
      id = num((gcall("C_QuestLog.GetQuestIDForLogIndex", i)))
    end
    if id and id > 0 and not seen[id] then seen[id] = true out[#out + 1] = id end
  end
  return out
end

function WM.hook()
  local wm = A.wm()
  if not wm then return false end
  if hooked[wm] then return true end
  hooked[wm] = true
  local function on(why) return function() signal(why) end end
  WM.hooks = {}
  if has(wm, "HookScript") then
    for _, s in ipairs({ { "OnShow", "show" }, { "OnHide", "hide" }, { "OnSizeChanged", "size" } }) do
      local ok, err = pcall(wm.HookScript, wm, s[1], on(s[2]))
      WM.hooks[s[1]] = ok and true or tostring(err)
    end
  else
    WM.hooks.HookScript = "missing"
  end
  local hook = rawget(_G, "hooksecurefunc")
  for _, m in ipairs({ { "OnMapChanged", "map" }, { "OnCanvasScaleChanged", "zoom" } }) do
    if not isFn(hook) then WM.hooks[m[1]] = "no hooksecurefunc"
    elseif not has(wm, m[1]) then WM.hooks[m[1]] = "missing"
    else
      local ok, err = pcall(hook, wm, m[1], on(m[2]))
      WM.hooks[m[1]] = ok and true or tostring(err)
    end
  end
  if A.shown(wm) then signal("show") end
  return true
end

-- Quest events: one refresh at most every WM.QUEST_WAIT seconds, and only while the map is shown (a hidden map is
-- refreshed when it opens anyway).
local pending = false
WM.questEvents = 0
function WM.questEvent()
  WM.questEvents = WM.questEvents + 1
  if pending or not A.shown() then return end
  pending = true
  local function run() pending = false if A.shown() then signal("quest") end end
  if not (isFn(NS.after) and NS.after(WM.QUEST_WAIT, run)) then run() end
end

---------------------------------------------------------------------------------------------------------------
-- Another addon that marks the map: said once a session, never touched
---------------------------------------------------------------------------------------------------------------

function WM.otherAddon()
  for _, name in ipairs(WM.OTHER_MAP_ADDONS) do
    local loaded = gcall("C_AddOns.IsAddOnLoaded", name)
    if loaded == nil then loaded = gcall("IsAddOnLoaded", name) end
    if loaded == true or loaded == 1 then return true end
  end
  return false
end
local otherChecked = false
function WM.checkOther()
  if otherChecked then return end
  otherChecked = true
  WM.other = WM.otherAddon()
  if WM.other then
    WM.sayOnce("Another addon also marks quests on the map; /candle map off hides Candle's.")
  end
end

---------------------------------------------------------------------------------------------------------------
-- Opening a giver from a mark: Candle's window at that zone, its list showing that giver's quests (one quest: its
-- box). This is what a click did before the side panel existed; the panel was retired 2026-11-19.
---------------------------------------------------------------------------------------------------------------

function WM.openMarker(mk, zone)
  if not isTable(mk) then return nil end
  local W = NS.Window
  if not (isTable(W) and isFn(W.toggle) and isTable(W.state)) then return nil end
  if zone then W.state:setZone(zone, "pick") end
  local ok, shown = pcall(W.toggle, true, true)   -- keep: the zone and the mark say what to show
  if not ok or shown == false then return nil end
  W.state:filterMarker(mk)
  return "window"
end

function WM.openWindow()
  local W = NS.Window
  if not (isTable(W) and isFn(W.toggle)) then return false end
  local key = A.zoneKey(isTable(NS.Panel) and NS.Panel.env() or nil)
  if key and isTable(W.state) then W.state:setZone(key, "pick") end
  local ok = pcall(W.toggle, true, true)          -- keep: the map's zone, set above
  return ok
end

---------------------------------------------------------------------------------------------------------------
-- The way back by button (wave B, WAYBACK): the game's own map window from a click of Candle's "Game's map" button
-- (MAPWIN's, in Window.lua). Contract: WM.openGame() -> ok, why. It must be reached ONLY from that button's own
-- click (tests/lua/world_mock.lua checks every file that names it, and fires every event, slash word and timer).
--
-- What is safe is not recorded on Forever (PLAN.md 7 has no entry for opening the game's map from an addon):
--   * in combat it refuses and names the key that opens the map (Keys.wayBack), as Questie does (notes/
--     feature-inventory.md: Questie opens the map only out of combat, and not in controller mode, where opening it
--     from addon code is said to crash Forever);
--   * the ONE call made is the game's own toggle, ToggleWorldMap (the function the TOGGLEWORLDMAP binding and the
--     micro button call, from Blizzard's source; not seen on Forever), else ShowUIPanel(WorldMapFrame), the game's
--     panel manager; only when the map is not shown already (a toggle would close it);
--   * WorldMapFrame:Show, ToggleFrame (which calls the frame's Show) and the micro button's own click handler are
--     looked at and NOT used: the first two are a mutating call on the game's frame outside its panel manager, the
--     last is clicking the game's button by code.
-- What was tried and what answered is kept in WM.opened and said by WM.debug().
---------------------------------------------------------------------------------------------------------------

WM.OPEN_WAYS = { "ToggleWorldMap", "ShowUIPanel" }                  -- tried in this order
WM.OPEN_LOOKED = { "ToggleFrame", "WorldMapFrame:Show", "WorldMapMicroButton" }   -- looked at only
WM.opened = { asked = 0, done = 0, refused = 0, already = 0, last = false }   -- already: of done, the map was open

local function inCombatNow()
  local Keys = NS.Keys
  if isTable(Keys) and isFn(Keys.inCombat) then
    local ok, v = pcall(Keys.inCombat)
    if ok then return v == true, "Keys" end
  end
  local fn = rawget(_G, "InCombatLockdown")
  if isFn(fn) then
    local ok, v = pcall(fn)
    if ok then return v == true, "InCombatLockdown" end
  end
  return nil, "not known"
end
-- controller mode: true / false, nil and why when the client does not say (then it is NOT refused)
local function gamepadUI()
  local IU = rawget(_G, "InputUtil")
  local fn = field(IU, "IsGamepadUIEnabled")
  if not isFn(fn) then return nil, "InputUtil.IsGamepadUIEnabled missing" end
  local ok, v = pcall(fn)
  if not ok then return nil, "InputUtil.IsGamepadUIEnabled raised: " .. tostring(v) end
  return v == true
end
local function keyForMap()
  local Keys = NS.Keys
  if isTable(Keys) and isFn(Keys.wayBack) then
    local ok, k, why = pcall(Keys.wayBack, "map")
    if ok and type(k) == "string" then return k end
    if ok and why then return nil, why end
  end
  return nil, "no key known"
end
WM.keyForMap = keyForMap

-- which of the entry points exist (for the debug line); nothing is called here
function WM.openWays()
  local out = {}
  local wm = A.wm()
  out.ToggleWorldMap = isFn(rawget(_G, "ToggleWorldMap"))
  out.ShowUIPanel = isFn(rawget(_G, "ShowUIPanel"))
  out.ToggleFrame = isFn(rawget(_G, "ToggleFrame"))
  out["WorldMapFrame:Show"] = wm ~= nil and has(wm, "Show")
  local mb = rawget(_G, "WorldMapMicroButton")
  out.WorldMapMicroButton = isTable(mb) and has(mb, "GetScript")
  return out
end

local function finish(rec, ok, why)
  rec.ok, rec.why = ok, why
  WM.opened.last = rec
  if ok then WM.opened.done = WM.opened.done + 1 else WM.opened.refused = WM.opened.refused + 1 end
  return ok, why
end

function WM.openGame()
  local o = WM.opened
  o.asked = o.asked + 1
  local rec = { at = gcall("time"), tried = {} }
  local wm = A.wm()
  if wm and A.shown(wm) then
    o.already = o.already + 1
    return finish(rec, true, "the game's map is open already")
  end
  local fight, src = inCombatNow()
  rec.combat = src
  if fight then
    local k, kwhy = keyForMap()
    return finish(rec, false, "in combat: use " .. (k or ("the game's micro button (" .. tostring(kwhy) .. ")")))
  end
  if gamepadUI() == true then
    return finish(rec, false, "in controller mode Candle does not open the game's map (said to crash Forever): use "
      .. (keyForMap() or "the game's micro button"))
  end
  local toggle = rawget(_G, "ToggleWorldMap")
  local show = rawget(_G, "ShowUIPanel")
  local called = false
  if isFn(toggle) then
    local ok, err = pcall(toggle)
    rec.tried[#rec.tried + 1] = "ToggleWorldMap " .. (ok and "ran" or ("raised: " .. tostring(err)))
    called = ok
  else
    rec.tried[#rec.tried + 1] = "ToggleWorldMap missing"
  end
  if not called then
    wm = A.wm()
    if isFn(show) and wm then
      local ok, err = pcall(show, wm)
      rec.tried[#rec.tried + 1] = "ShowUIPanel(WorldMapFrame) " .. (ok and "ran" or ("raised: " .. tostring(err)))
      called = ok
    else
      rec.tried[#rec.tried + 1] = isFn(show) and "ShowUIPanel: no WorldMapFrame" or "ShowUIPanel missing"
    end
  end
  if not called then
    return finish(rec, false, "the client gave no way to open its map (" .. table.concat(rec.tried, "; ") .. "): use "
      .. (keyForMap() or "the game's micro button"))
  end
  wm = A.wm()
  if not wm then return finish(rec, true, "asked; not known whether it opened (no WorldMapFrame to read)") end
  if A.shown(wm) then return finish(rec, true, "opened") end
  return finish(rec, false, "the game's map did not open (" .. table.concat(rec.tried, "; ") .. "): use "
    .. (keyForMap() or "the game's micro button"))
end

-- the debug line of the way back by button
function WM.openLine()
  local w = WM.openWays()
  local parts = {}
  for _, n in ipairs(WM.OPEN_WAYS) do parts[#parts + 1] = n .. " " .. (w[n] and "yes" or "no") end
  for _, n in ipairs(WM.OPEN_LOOKED) do parts[#parts + 1] = n .. " " .. (w[n] and "yes" or "no") .. " (not used)" end
  local o = WM.opened
  local gp, gwhy = gamepadUI()
  local line = "game's map button: " .. table.concat(parts, ", ") .. "; controller mode "
    .. (gp == nil and ("NOT DETERMINED (" .. tostring(gwhy) .. "): not refused") or (gp and "on" or "off"))
    .. "; key for the map now: " .. tostring(keyForMap() or "none")
    .. "; pressed " .. o.asked .. " (opened " .. (o.done - o.already) .. ", with the map already open " .. o.already
    .. ", refused " .. o.refused .. ")"
  local l = o.last
  if l then
    line = line .. "; last: " .. (l.ok and "ok" or "refused") .. ", " .. tostring(l.why)
      .. (#l.tried > 0 and (" [" .. table.concat(l.tried, "; ") .. "]") or "") .. ", combat read from " .. tostring(l.combat)
  end
  return line
end

---------------------------------------------------------------------------------------------------------------
-- The Marks menu on Candle's window, Compendium and the Marks filter on the game's map
---------------------------------------------------------------------------------------------------------------
-- The candle button and its menu on the game's map, and the menu's "game" half (Open Candle, the level-up line,
-- "soon", the minimap button: each is also a row of the settings panel), came off the game's map with slice S10 of
-- the one-window plan (2026-12-13). The filter beside Compendium switches marks and pins together (M1-080-D1).

local function K() return NS.Skin end
local function call(o, m, ...) if isTable(NS.Skin) then return NS.Skin.call(o, m, ...) end return false end
-- the Compendium button's record (kept here, never on the game's frames): wiki = the button, wikiOf = the map window
-- it was made on, anchor = what it hangs on, level = its frame level
local btn = { wiki = false, wikiOf = false, marks = false, anchor = false, level = false }
WM.btn = btn

-- where the button hangs: the canvas's parent (the scroll area; taken as not moving when the map is dragged or
-- zoomed, from Blizzard's source; not seen on Forever), else the window itself
local function buttonAnchor(wm)
  local c = A.canvas(wm)
  local p = c and get1(c, "GetParent") or nil
  if isTable(p) and p ~= wm and has(p, "GetObjectType") then return p, "the canvas's parent" end
  return wm, "the window"
end

local MENU_W, ROW_H = 250, 20
-- The hub menu opens above the Marks button. The smallest window leaves 350 UI units
-- above it, so 22 rows need a 15-unit pitch (12 + 22 * 15 = 342). Keep the 12-unit
-- checkboxes and use the regular pitch whenever there is room.
WM.MENU_MAX_ROWS = 22
WM.MENU_MIN_ROW = 15
WM.MENU_INDENT = 14          -- a people layer's row under the "People and places" switch
local menus = setmetatable({}, { __mode = "k" })   -- every menu WM.newMenu made (one today: the window's)

-- People and places on Candle's map (People.lua; slice S24, ticket M1-075): its master switch and its layers,
-- through People's own readers and setters, so the menu and the Settings panel's rows are one saved value shown in
-- two places. Nothing when People.lua is not loaded. Defaults are People's; nothing here changes one.
local function peopleItems(items)
  local P = NS.People
  if not (isTable(P) and isFn(P.on) and isFn(P.setOn) and isFn(P.layer) and isFn(P.setLayer) and isTable(P.LAYERS)) then
    return
  end
  items[#items + 1] = { key = "people", text = "People and places",
    on = function() return P.on() == true end, click = function() P.setOn(not P.on()) end }
  for _, l in ipairs(P.LAYERS) do
    local key = l.key
    items[#items + 1] = { key = "people-" .. key, text = l.label, indent = WM.MENU_INDENT,
      on = function() return P.layer(key) == true end,
      -- greyed while "People and places" is off, as its Settings row is (Settings refuses a change there): one rule
      click = function() if P.on() == true then P.setLayer(key, not P.layer(key)) end end,
      grey = function() return P.on() ~= true end }
  end
end

-- The Marks menu's entries (Candle's own window, WM.newMenu(frame, "window")): the layers, people and places (S24),
-- the game's map switch, the detailed map's two switches and the boss marks. A layer's
-- tick is what Candle's own map shows; a click saves it for both maps. The same menu with the hub on or off.
local function menuItems()
  local host = "window"
  local items = {}
  local view = NS.Window and NS.Window.view
  local hidden = view and view.hiddenLow or 0
  for _, l in ipairs(WM.LAYERS) do
    local label = l.label
    if l.key == "low" and hidden > 0 then label = label .. " (" .. hidden .. " hidden)" end
    items[#items + 1] = { key = l.key, text = label, on = function() return WM.layer(l.key, host) end,
      click = function() WM.set(l.key, not WM.layer(l.key, host)) end }
  end
  peopleItems(items)
  items[#items + 1] = { key = "near", text = WM.NEAR.label,
    on = function() return WM.nearZones() end, click = function() WM.setNearZones(not WM.nearZones()) end }
  items[#items + 1] = { key = "allmarks", text = "Candle's marks on the game's map",
    on = function() return WM.on() end, click = function() WM.set("on", not WM.on()) end }
  -- the detailed map's two switches, only with its data folder installed (P2-031; plan section 1)
  if WM.hasTerrain() then
    for _, key in ipairs({ "detail", "caves" }) do
      items[#items + 1] = { key = "terrain-" .. key, text = WM.TERRAIN[key].label,
        on = function() return WM.terrain(key) end, click = function() WM.setTerrain(key, not WM.terrain(key)) end }
    end
  end
  -- the boss marks on a dungeon's map, only with the boss places installed (P2-051)
  if WM.hasBossMarks() then
    items[#items + 1] = { key = "bosses", text = WM.BOSSES.label,
      on = function() return WM.bossMarks() end, click = function() WM.setBossMarks(not WM.bossMarks()) end }
  end
  return items
end

WM.SOON_STEPS = { 0, 1, 2, 3, 5, 8, 10 }
function WM.soon()
  if isFn(NS.rdNum) and isFn(NS.settings) then return NS.rdNum(NS.settings(), "soon", 3, 0, 60, true) end
  return 3
end
function WM.cycleSoon()
  if not isFn(NS.settings) then return end
  local now, nextV = WM.soon(), WM.SOON_STEPS[1]
  for _, v in ipairs(WM.SOON_STEPS) do if v > now then nextV = v break end end
  NS.settings().soon = nextV
  local G = NS.Game
  if isTable(G) and isFn(G.changed) then pcall(G.changed) end     -- the window of "soon" is in env
  signal("settings")
end
-- WM.setSoon(n) -> the value now set: exactly n when n is one of WM.SOON_STEPS (the same saved key and signals as
-- cycleSoon, once); any other n, or n already set, changes nothing and sends nothing (the settings panel, review F10)
function WM.setSoon(n)
  local now = WM.soon()
  if not isFn(NS.settings) or type(n) ~= "number" or n == now then return now end
  local step = false
  for _, v in ipairs(WM.SOON_STEPS) do if v == n then step = true break end end
  if not step then return now end
  NS.settings().soon = n
  local G = NS.Game
  if isTable(G) and isFn(G.changed) then pcall(G.changed) end
  signal("settings")
  return WM.soon()
end

-- "Show quests that are not in the game yet" (ticket P2-055): one switch, off at first, saved beside `soon`. Off: a
-- quest the data marks as not in WoW Forever today is hidden from the map, the zone lists, the level view and their
-- counts (Model.notInGameHidden; a search still finds it). On: such quests show everywhere. The env carries the
-- value (Game.lua), so a change makes a new env and every list, count and map is worked out again.
WM.NOT_IN_GAME = { save = "showNotInGame", def = false, label = "Show quests that are not in the game yet" }
function WM.showNotInGame()
  if not isFn(NS.settings) then return WM.NOT_IN_GAME.def end
  return rdBool(NS.settings(), WM.NOT_IN_GAME.save, WM.NOT_IN_GAME.def) == true
end
function WM.setShowNotInGame(on)
  if not isFn(NS.settings) then return WM.NOT_IN_GAME.def end
  on = on == true
  if on == WM.showNotInGame() then return on end
  NS.settings()[WM.NOT_IN_GAME.save] = on
  local G = NS.Game
  if isTable(G) and isFn(G.changed) then pcall(G.changed) end
  signal("settings")
  return WM.showNotInGame()
end

-- One menu's rows on its frame m (a frame of ours); rows is the menu's own row pool; host picks the entries.
-- legend (M1-238): true for Candle's own window with the hub on: the marks' legend ("take / hard for you /
-- repeatable / hand in") is the menu's last line, under a thin rule (NS.HubMapTools builds and places it; it takes
-- no mouse). Its height is counted before the rows' pitch, so the menu still ends inside the map's box.
local function paintRows(m, rows, host, again, room, legend)
  local items = menuItems(host)
  local Sk = K()
  local T = NS.HubMapTools
  local footH = 0
  if legend and isTable(T) and isFn(T.legendHeight) then
    local okF, fh = pcall(T.legendHeight, m, MENU_W)
    footH = okF and num(fh) or 0
  end
  -- the row pitch: ROW_H, or less (not under WM.MENU_MIN_ROW) when the room under the button inside the hub's map box
  -- is shorter than the menu (the window at its smallest)
  local pitch = ROW_H
  if room and #items > 0 then
    pitch = math.max(WM.MENU_MIN_ROW, math.min(ROW_H, floor((room - 12 - footH) / #items)))
  end
  -- one column up to WM.MENU_MAX_ROWS; past it, as many columns as needed, the rows shared out evenly
  local most = math.max(1, tonumber(WM.MENU_MAX_ROWS) or 22)
  local perCol = math.max(1, math.ceil(#items / math.ceil(math.max(1, #items) / most)))
  local okL, lv = call(m, "GetFrameLevel")
  lv = okL and num(lv) or nil
  for i, it in ipairs(items) do
    local r = rows[i]
    if not r then
      local b = CreateFrame("Button", nil, m)
      r = { b = b }
      r.hl = Sk.rect(b, Sk.C.cardHover, "BACKGROUND")
      call(r.hl, "SetAllPoints", b)
      call(r.hl, "Hide")
      r.box = Sk.rect(b, Sk.C.input, "ARTWORK")
      call(r.box, "SetSize", 12, 12)
      call(r.box, "SetPoint", "LEFT", b, "LEFT", 8, 0)
      r.boxEdge = Sk.edge(b, Sk.C.chipEdge, "ARTWORK")
      for _, t in pairs(r.boxEdge) do call(t, "ClearAllPoints") end
      call(r.boxEdge.top, "SetPoint", "TOPLEFT", r.box, "TOPLEFT", 0, 0)
      call(r.boxEdge.top, "SetPoint", "TOPRIGHT", r.box, "TOPRIGHT", 0, 0)
      call(r.boxEdge.bottom, "SetPoint", "BOTTOMLEFT", r.box, "BOTTOMLEFT", 0, 0)
      call(r.boxEdge.bottom, "SetPoint", "BOTTOMRIGHT", r.box, "BOTTOMRIGHT", 0, 0)
      call(r.boxEdge.left, "SetPoint", "TOPLEFT", r.box, "TOPLEFT", 0, 0)
      call(r.boxEdge.left, "SetPoint", "BOTTOMLEFT", r.box, "BOTTOMLEFT", 0, 0)
      call(r.boxEdge.right, "SetPoint", "TOPRIGHT", r.box, "TOPRIGHT", 0, 0)
      call(r.boxEdge.right, "SetPoint", "BOTTOMRIGHT", r.box, "BOTTOMRIGHT", 0, 0)
      r.tick = Sk.rect(b, Sk.C.chipOn, "OVERLAY")
      call(r.tick, "SetSize", 8, 8)
      call(r.tick, "SetPoint", "CENTER", r.box, "CENTER", 0, 0)
      r.fs = Sk.text(b, "small", Sk.C.text)
      call(r.fs, "SetPoint", "LEFT", r.box, "RIGHT", 8, 0)
      call(r.fs, "SetPoint", "RIGHT", b, "RIGHT", -8, 0)
      call(b, "EnableMouse", true)
      if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
      if isFn(b.SetScript) then
        b:SetScript("OnClick", function()
          if r.item and isFn(r.item.click) then
            local ok, err = pcall(r.item.click)
            if not ok then lastErr = "menu (" .. tostring(r.item.key) .. "): " .. tostring(err) end
          end
          again()
        end)
        b:SetScript("OnEnter", function() call(r.hl, "Show") end)
        b:SetScript("OnLeave", function() call(r.hl, "Hide") end)
      end
      rows[i] = r
    end
    r.item = it
    -- the popup rule: each row its own box, a level above the popup's (read each paint: the window may move the
    -- popup's level when it adopts it)
    if lv then call(r.b, "SetFrameLevel", lv + 1) end
    local col, at = floor((i - 1) / perCol), (i - 1) % perCol
    call(r.b, "ClearAllPoints")
    call(r.b, "SetPoint", "TOPLEFT", m, "TOPLEFT", 4 + col * (MENU_W - 8), -6 - at * pitch)
    call(r.b, "SetSize", MENU_W - 8, pitch)
    if isFn(r.fs.SetWordWrap) then pcall(r.fs.SetWordWrap, r.fs, false) end  -- one line: a long label ends in "..."
    call(r.fs, "SetText", it.text)
    local hasBox = isFn(it.on)
    local indent = tonumber(it.indent) or 0
    call(r.box, "ClearAllPoints")
    call(r.box, "SetPoint", "LEFT", r.b, "LEFT", 8 + indent, 0)
    call(r.box, "SetShown", hasBox)
    for _, t in pairs(r.boxEdge) do call(t, "SetShown", hasBox) end
    call(r.tick, "SetShown", hasBox and it.on() == true)
    local grey = isFn(it.grey) and it.grey() == true
    r.grey = grey
    -- greyed, the whole row is faint, as the Settings row is (its box edge C.line, its state C.faint): the box's
    -- edge and the tick too, so a kept tick does not read as "on"
    Sk.edgeColour(r.boxEdge, grey and Sk.C.line or Sk.C.chipEdge)
    Sk.fill(r.tick, grey and Sk.C.faint or Sk.C.chipOn)
    if not hasBox then
      call(r.fs, "ClearAllPoints")
      call(r.fs, "SetPoint", "LEFT", r.b, "LEFT", 28 + indent, 0)
      call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -8, 0)
      Sk.ink(r.fs, Sk.C.gold)
    else
      call(r.fs, "ClearAllPoints")
      call(r.fs, "SetPoint", "LEFT", r.box, "RIGHT", 8, 0)
      call(r.fs, "SetPoint", "RIGHT", r.b, "RIGHT", -8, 0)
      Sk.ink(r.fs, grey and Sk.C.faint or Sk.C.text)   -- its master switch off: faint; takes the click, changes nothing
    end
    call(r.b, "Show")
  end
  for i = #items + 1, #rows do call(rows[i].b, "Hide") end
  local cols = math.max(1, math.ceil(#items / perCol))
  local tall = math.min(#items, perCol)
  local rowsH = 12 + tall * pitch
  if isTable(T) and isFn(T.legendPlace) then pcall(T.legendPlace, m, footH > 0 and rowsH or nil, MENU_W, lv) end
  call(m, "SetSize", MENU_W + (cols - 1) * (MENU_W - 8), rowsH + footH)
  return items, cols, pitch, footH
end

-- the hub is on (asked safely) -> boolean
local function hubOn()
  local Hub = NS.Hub
  if not (isTable(Hub) and isFn(Hub.on)) then return false end
  local ok, on = pcall(Hub.on)
  return ok and on == true
end

-- The room the menu has with the hub on: from the bottom of the button it hangs from (its first point's frame, offset
-- as set) down to WM.MENU_FOOT above the window's bottom edge (NS.Window.hubHolder("window")). Until M1-238 the
-- button was in a strip under the map and the room was the map's box; now the button is on the top bar, often over
-- the column, and the menu is a popup under it: the window is what it must stay inside.
-- nil with the hub off (the old window keeps its 20 pitch, as before S24) or when either edge cannot be read.
WM.MENU_FOOT = 4
local function menuRoom(m)
  local Hub, W = NS.Hub, NS.Window
  local okH, on = false, false
  if isTable(Hub) and isFn(Hub.on) then okH, on = pcall(Hub.on) end
  if not (okH and on == true and isTable(W) and isFn(W.hubHolder) and has(m, "GetPoint")) then return nil end
  local okP, _, rel, _, _, y = pcall(m.GetPoint, m, 1)
  if not (okP and isTable(rel)) then return nil end
  local okB, holder = pcall(W.hubHolder, "window")
  if not (okB and isTable(holder)) then return nil end
  local top, foot = num(get1(rel, "GetBottom")), num(get1(holder, "GetBottom"))
  if not (top and foot) then return nil end
  top = top + (num(y) or 0)
  foot = foot + (tonumber(WM.MENU_FOOT) or 0)
  if top - foot <= 0 then return nil end
  return top - foot
end
WM.menuRoom = menuRoom

-- The same menu on a frame of ours elsewhere (Candle's own window): WM.newMenu(parent, host) -> menu
-- { frame, rows, host, items }, hidden; the caller anchors menu.frame and shows it after WM.paintMenuOf(menu).
function WM.newMenu(parent, host)
  if not isFn(CreateFrame) or not isTable(NS.Skin) then return nil end
  local ok, m = pcall(CreateFrame, "Frame", nil, parent)
  if not ok or not isTable(m) then return nil end
  local Sk = K()
  call(Sk.rect(m, Sk.C.panel, "BACKGROUND"), "SetAllPoints", m)
  Sk.edge(m, Sk.C.edge)
  call(m, "EnableMouse", true)
  call(m, "Hide")
  local menu = { frame = m, rows = {}, host = host, items = {}, cols = 1 }
  menus[menu] = true
  return menu
end
function WM.paintMenuOf(menu)
  if not (isTable(menu) and menu.frame) then return nil end
  local function again() WM.paintMenuOf(menu) end
  local okR, room = pcall(menuRoom, menu.frame)
  room = okR and room or nil
  local ok, items, cols, pitch, footH = pcall(paintRows, menu.frame, menu.rows, menu.host, again, room,
    menu.host == "window" and hubOn())
  if not ok then lastErr = "menu: " .. tostring(items) return nil end
  menu.items, menu.cols, menu.pitch, menu.room, menu.legendH = items, cols or 1, pitch or ROW_H, room, footH or 0
  return menu.items
end
WM.MENU_W, WM.MENU_ROW = MENU_W, ROW_H

-- A people switch changed elsewhere (the Settings panel, /candle people): an open menu shows the new tick at once.
-- A switch flipped in the menu repaints its own rows (`again`); the map is repainted by People.setLayer / setOn
-- themselves (NS.Window.layerDirty) and by WM.set's "settings" signal (Window.lua's listener).
local peopleHeard = false
function WM.hearPeople()
  local P = NS.People
  if peopleHeard or not (isTable(P) and isFn(P.listen)) then return peopleHeard end
  peopleHeard = true
  P.listen(function()
    for menu in pairs(menus) do
      local okS, s = call(menu.frame, "IsShown")
      if okS and s == true then WM.paintMenuOf(menu) end
    end
  end)
  return true
end
if isFn(NS.onStart) then pcall(NS.onStart, function() WM.hearPeople() end) end

-- What a press on "Compendium" opens (slice S10, the recommended answer of ticket M1-069-D1): our window on top, at
-- the map the game's map shows. It changes nothing of the game's: the game's map stays open under it, and its map id
-- is only read (A.mapId). With the hub on: NS.Hub.showOnMap{ zone = "m" .. id, map = id }; a map we have no zone
-- record of (a continent, Deadwind Pass) answers false and the hub opens where it was (NS.Hub.go("hub")). With the
-- hub off (or no hub file): NS.Compendium.toggle(), as before. -> what was asked: "hub map", "hub", "compendium",
-- or nil when nothing could be asked. Not seen in game.
function WM.pressCompendium()
  local Hub = NS.Hub
  local hubOn = false
  if isTable(Hub) and isFn(Hub.on) then
    local ok, v = pcall(Hub.on)
    hubOn = ok and v == true
  end
  if hubOn then
    -- the old Compendium frame, open from before the hub went on, steps aside (review of S10, Should 1)
    local CPo = NS.Compendium
    local function hideOld()
      if not (isTable(CPo) and isFn(CPo.hideOld)) then return end
      local ok, err = pcall(CPo.hideOld)
      if not ok then lastErr = "Compendium button (the old frame): " .. tostring(err) end
    end
    local id = A.mapId(A.wm())
    if id and isFn(Hub.showOnMap) then
      local ok, res = pcall(Hub.showOnMap, { zone = "m" .. id, map = id })
      if ok and res == true then hideOld() return "hub map" end
      if not ok then lastErr = "Compendium button (the hub's map): " .. tostring(res) end
    end
    if isFn(Hub.go) then
      local ok, err = pcall(Hub.go, "hub")
      if not ok then lastErr = "Compendium button (the hub): " .. tostring(err) end
      hideOld()
      return "hub"
    end
    return nil
  end
  local CP = NS.Compendium
  if isTable(CP) and isFn(CP.toggle) then
    local ok, err = pcall(CP.toggle)
    if not ok then lastErr = "Compendium button: " .. tostring(err) end
    return "compendium"
  end
  return nil
end

-- All four controls (here, the Marks menu, Settings and /candle map) read the same saved choice.
local function paintFilter()
  if not btn.marks then return end
  local on = WM.on()
  K().setLabel(btn.marks, on and "Marks on" or "Marks off")
  K().setOn(btn.marks, on)
end

-- Both controls stay above the pins, anchored to each other so the player's font sets the spacing.
function WM.placeWiki()
  local b = btn.wiki
  local wm = A.wm()
  if not b or not wm then return end
  local anchor, what = buttonAnchor(wm)
  K().place(b, "TOPLEFT", anchor, "TOPLEFT", WM.BUTTON.x, WM.BUTTON.y)
  local lv = WM.levels(wm)
  call(b, "SetFrameLevel", lv.top)
  if btn.marks then
    K().place(btn.marks, "TOPLEFT", b, "TOPRIGHT", 4, 0)
    call(btn.marks, "SetFrameLevel", lv.top)
    paintFilter()
  end
  btn.anchor, btn.level = what, lv.top
end

-- "Compendium" on the game's map window (tickets M1-035, M1-069): a plain button of ours, a child of the map window
-- (no Blizzard frame changed). Made when the map first shows; the click is WM.pressCompendium.
function WM.wikiButton()
  local wm = A.wm()
  if not wm or not isTable(NS.Skin) then return nil end
  if btn.wiki and btn.wikiOf == wm then return btn.wiki end
  local Sk = K()
  local ok, b = pcall(Sk.chip, wm, "Compendium", function() WM.pressCompendium() end)
  if not ok or not isTable(b) then return nil end
  btn.wiki, btn.wikiOf = b, wm
  local made, filter = pcall(Sk.chip, wm, "", function() WM.set("on", not WM.on()) end)
  btn.marks = made and isTable(filter) and filter or false
  if btn.marks and isFn(filter.HookScript) then
    pcall(filter.HookScript, filter, "OnEnter", function(me)
      pcall(Sk.tipShow, me, { { text = "Candle's quest marks and pins" },
        { text = "Click to show or hide them on the game's map.", colour = Sk.C.dim } })
    end)
    pcall(filter.HookScript, filter, "OnLeave", function() pcall(Sk.tipHide) end)
  end
  if isFn(b.HookScript) then
    pcall(b.HookScript, b, "OnEnter", function(me)
      local Hub = NS.Hub
      local okH, on = false, false
      if isTable(Hub) and isFn(Hub.on) then okH, on = pcall(Hub.on) end
      pcall(Sk.tipShow, me, { { text = "Kobold's Compendium" },
        { text = (okH and on == true) and "Click: Candle's window, on the map shown here."
          or "Click: open or close the book of the world.", colour = Sk.C.dim } })
    end)
    pcall(b.HookScript, b, "OnLeave", function() pcall(Sk.tipHide) end)
  end
  WM.placeWiki()
  return b
end

---------------------------------------------------------------------------------------------------------------
-- /candle map
---------------------------------------------------------------------------------------------------------------

local function say(text) if isFn(NS.print) then NS.print(text) end end

function WM.debug()
  local out = {}
  local wm = A.wm()
  local function yes(v) return v and "yes" or "no" end
  out[#out + 1] = "map window: " .. (wm and "found" or "not loaded (WorldMapFrame missing)") .. ", shown: " .. yes(A.shown(wm))
  local calls = {}
  for _, n in ipairs({ "GetCanvas", "GetCanvasScale", "GetMapID", "IsMaximized", "OnMapChanged", "OnCanvasScaleChanged",
    "HookScript", "IsShown", "GetRight", "GetEffectiveScale" }) do
    calls[#calls + 1] = n .. " " .. (has(wm, n) and "yes" or "no")
  end
  out[#out + 1] = "calls: " .. table.concat(calls, ", ")
  local c = A.canvas(wm)
  local cw, ch = A.size(c)
  local s, from = A.scale(wm, c)
  out[#out + 1] = "canvas: " .. (c and ((cw and (floor(cw + 0.5) .. " x " .. floor(ch + 0.5))) or "not laid out") or "none")
    .. ", scale " .. tostring(floor(s * 1000 + 0.5) / 1000) .. " (" .. from .. ")" .. ", canvas GetScale " .. (has(c, "GetScale") and "yes" or "no")
  local id = A.mapId(wm)
  local key, why = A.zoneKey(isTable(NS.Panel) and NS.Panel.env() or nil)
  out[#out + 1] = "map id: " .. tostring(id) .. ", type " .. tostring(A.mapType(id)) .. ", Candle's zone: " .. (key or ("none (" .. tostring(why) .. ")"))
  out[#out + 1] = "maximized: " .. tostring(get1(wm, "IsMaximized"))
  out[#out + 1] = WM.trackLine()
  local okO, oline = pcall(WM.openLine)
  out[#out + 1] = okO and oline or ("game's map button: " .. tostring(oline))
  -- the character's body on Candle's map (MARKS2): what the client answered (Window.lua reads it)
  local Wn = NS.Window
  if isTable(Wn) and isFn(Wn.corpseDebug) then
    local okC, line = pcall(Wn.corpseDebug)
    out[#out + 1] = okC and tostring(line) or ("body: " .. tostring(line))
  else
    out[#out + 1] = "body: Candle's window is not loaded"
  end
  local hs = {}
  for k, v in pairs(WM.hooks) do hs[#hs + 1] = k .. " " .. (v == true and "hooked" or tostring(v)) end
  table.sort(hs)
  out[#out + 1] = "hooks: " .. (#hs > 0 and table.concat(hs, ", ") or "none yet")
  local M = NS.WorldMarks
  if isTable(M) and isFn(M.stats) then
    local st = M.stats()
    out[#out + 1] = "marks: " .. st.givers .. " givers and " .. st.spots .. " spots placed, " .. st.pool .. " frames in the pool, "
      .. st.work .. " refreshes, " .. tostring(st.rescales or 0) .. " re-placings for a zoom" .. (st.why and (", last: " .. st.why) or "")
      .. ", right click passes to the map: " .. tostring(st.passRight)
  end
  local lv = A.levels(wm, c)
  out[#out + 1] = "levels: spots " .. lv.spot .. ", givers " .. lv.giver .. " to " .. (lv.giver + 39) .. ", button " .. lv.top
    .. ", from " .. lv.how .. "; canvas " .. tostring(num(get1(c, "GetFrameLevel"))) .. ", explored layer "
    .. tostring(A.pinLevel(wm, "PIN_FRAME_LEVEL_MAP_EXPLORATION")) .. ", group members "
    .. tostring(A.pinLevel(wm, "PIN_FRAME_LEVEL_GROUP_MEMBER")) .. ", highest child " .. tostring(A.childTop(c))
  out[#out + 1] = "Compendium button: " .. (btn.wiki and ("on " .. tostring(btn.anchor) .. " at " .. WM.BUTTON.x .. ", "
    .. WM.BUTTON.y) or "not made") .. ", other map addon loaded: " .. tostring(WM.other)
  local err = lastErr or (isTable(M) and M.lastErr) or nil
  out[#out + 1] = "last error: " .. (err and tostring(err) or "none")
  return out
end

-- The tracked line of WM.debug(): how many held quests are tracked and where that came from (env.tracked and
-- env.trackSrc, filled by Game.lua; nil = not known, every held quest's places show).
function WM.trackLine()
  local e = isTable(NS.Panel) and isFn(NS.Panel.env) and NS.Panel.env() or {}
  local t = NS.Marks.tracking(e)
  if not t.known then
    return "tracked: not known (env.tracked missing): every held quest's places show (" .. t.held .. " held)"
  end
  local open = isTable(NS.WorldMarks) and isFn(NS.WorldMarks.openQuest) and NS.WorldMarks.openQuest() or nil
  return "tracked: " .. t.n .. " of " .. t.held .. " held quests, from " .. tostring(t.src or "?")
    .. (open and (", open in Candle: " .. open) or "")
end

local function onOff(v) return v and "on" or "off" end
function WM.command(rest)
  rest = type(rest) == "string" and rest:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
  WM.hook()
  if rest == "" then
    local parts = {}
    for _, l in ipairs(WM.LAYERS) do parts[#parts + 1] = l.key .. " " .. onOff(WM.layer(l.key)) end
    say("Candle on the game's map: " .. onOff(WM.on()) .. " (" .. table.concat(parts, ", ") .. ").")
    local M = NS.WorldMarks
    if isTable(M) and isFn(M.stats) then
      local st = M.stats()
      say("  last drawn: " .. st.givers .. " giver marks, " .. st.spots .. " objective spots" .. (st.zone and (" on " .. st.zone) or "") .. ".")
    end
    say("  /candle map on|off, /candle map <take|log|spots|notyet|done|unsure|low> on|off.")
    return
  end
  if rest == "on" or rest == "off" then
    WM.set("on", rest == "on")
    say("Candle's marks on the game's map: " .. rest .. ".")
    return
  end
  local word, val = rest:match("^(%a+)%s+(%a+)$")
  word = word and (WM.ALIAS[word] or word)
  if word and DEF[word] ~= nil and (val == "on" or val == "off") then
    WM.set(word, val == "on")
    say("map marks, " .. word .. ": " .. val .. ".")
    return
  end
  say("/candle map: on | off | take|log|spots|notyet|done|unsure|low on|off.")
end

if isFn(NS.command) then
  NS.command("map", function(rest) WM.command(rest) end,
    "map [on|off | <layer> on|off]: Candle's marks on the game's own map")
end

-- the world map loads on demand: hooked when it arrives (and at start, in case it already has)
if isFn(NS.on) then
  pcall(NS.on, "ADDON_LOADED", function(_, name)
    if name == "Blizzard_WorldMap" then WM.hook() end
  end)
  for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP",
    "UPDATE_FACTION" }) do
    pcall(NS.on, e, function() WM.questEvent() end)
  end
end
-- the tracked set changed (Candle's Track, a shift-click, the game's own tracker): the marks follow the tracked rule
if isTable(NS.Game) and isFn(NS.Game.onTrack) then NS.Game.onTrack(function() WM.questEvent() end) end
if isFn(NS.onStart) then pcall(NS.onStart, function() WM.hook() end) end
WM.listen(function(why)
  if why == "show" then
    WM.wikiButton()
    WM.placeWiki()
  elseif why == "size" then
    WM.placeWiki()
  elseif why == "settings" then
    paintFilter()
  end
end)
