-- Kobold's Candle: pins by request (PLAN.md M5, contract in 5b "Pins").
--
--   NS.Pins.add{ kind = "start" | "end" | "objective" | "source", map = uiMapID, x, y, text, quest = id,
--                key = "n:3143" } -> pinId | nil, why        (x, y in the units DB.npc(id).spawns uses: 0 to 100)
--   NS.Pins.add{ ..., spots = { {x, y}, ... } }   ONE entry with several spots on its map (M8: an objective's spots,
--                thinned to Pins.SPOTS by NS.Where): counted once against the cap, drawn at every spot on both maps,
--                removed whole. x, y may be left out (they become the first spot); a pin without spots is one spot.
--   NS.Pins.remove(pinId) -> true | false     NS.Pins.clear() -> number removed
--   NS.Pins.list() -> pins (copies, oldest first)   NS.Pins.find(key [, quest]) -> pinId | nil
--   NS.Pins.onChange(fn)                      fn() after every add, remove and clear
--   NS.Pins.rows() -> rows                    the legend and one row per pin, for a page or /candle print
--   NS.Pins.legend() -> { { kind, text, hex, r, g, b } }   NS.Pins.onMap(uiMapID) -> pins placed on that map
--   NS.Pins.dress(button, pin, size, parent, px, py)       draws one pin (used by Candle's own map too)
--   NS.Pins.panel(parent) -> a small frame: legend, count, "Clear pins" (:Layout(w, h), :Refresh())
--   /candle pins (list), /candle pins clear, /candle pins world on|off, /candle pins art candle|plain
--
-- A pin is a candle flame (Art/pin.tga) tinted by kind with a letter on it, or a tinted square with the letter
-- (settings.pinArt = "plain": the fallback when the art shows as a green square, which Lua cannot detect).
-- Pins are saved per character under settings.pins["Name-Realm"], at most Pins.CAP of them, every value read
-- back through typed readers. Pins are drawn on Candle's own map and, while settings.pinsWorld is on (default),
-- on the game's world map: plain frames of ours parented to WorldMapFrame:GetCanvas(), placed again when the map
-- changes (hooksecurefunc / HookScript only; no pin pool, no data provider, no field written on a Blizzard table).
-- If placing there fails, the pins stay on Candle's own map only and one chat line says so, once (until the
-- player types /candle pins world on, which tries again). Candle never sets, moves or clears the game's own map
-- pin (its user waypoint) nor super-tracks anything: not on a refresh, an event, a timer, a login, nor on a click
-- (S27, M1-085; whether a click may ever set it is the owner's, M1-079-D1 / Q10; notes/pins-waypoint.md).
-- Whether frames on the canvas taint anything is U9 (not known; the owner's in-game test decides).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Pins = type(NS.Pins) == "table" and NS.Pins or {}
NS.Pins = Pins

local ART = "Interface\\AddOns\\KoboldsCandle\\Art\\"
Pins.ART = { pin = ART .. "pin", ring = ART .. "pin_ring" }
Pins.CAP = 100
Pins.SPOTS = 25              -- the most spots one entry keeps (PLAN 5c)
Pins.MULTI_SIZE = 0.75       -- a spot of a several-spot entry is drawn this much smaller (guessed)
Pins.KINDS = { "start", "end", "objective", "source" }
Pins.LABEL = { start = "Starts", ["end"] = "Ends", objective = "Objective", source = "Item source" }
Pins.LONG = { start = "Where a quest starts", ["end"] = "Where a quest is handed in", objective = "Where an objective is",
              source = "Where an item a quest needs comes from" }
Pins.HEX = { start = "ffffd100", ["end"] = "ff5ae05a", objective = "ffff6a33", source = "ff73b8ff" }
Pins.WORLD_SIZE = 0.026      -- a pin on the game's map: this share of the canvas's width (guessed)

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

local function rgb(hex)
  return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

-- ---- typed readers (Core's when present, the same rules otherwise) ------------------------------------------------

local function rdNum(t, k, d, lo, hi, whole)
  if isFn(NS.rdNum) then return NS.rdNum(t, k, d, lo, hi, whole) end
  local v = isTable(t) and t[k]
  if type(v) ~= "number" or v ~= v or (lo and v < lo) or (hi and v > hi) or (whole and v ~= math.floor(v)) then return d end
  return v
end
local function rdStr(t, k, d, maxLen)
  if isFn(NS.rdStr) then return NS.rdStr(t, k, d, maxLen) end
  local v = isTable(t) and t[k]
  if type(v) ~= "string" or (maxLen and #v > maxLen) then return d end
  return v
end
local function rdEnum(t, k, d, allowed)
  if isFn(NS.rdEnum) then return NS.rdEnum(t, k, d, allowed) end
  local v = isTable(t) and t[k]
  for _, a in ipairs(allowed) do if a == v then return v end end
  return d
end
local function rdBool(t, k, d)
  if isFn(NS.rdBool) then return NS.rdBool(t, k, d) end
  local v = isTable(t) and t[k]
  if type(v) ~= "boolean" then return d end
  return v
end
local function rdObj(t, k)
  if isFn(NS.rdObj) then return NS.rdObj(t, k, {}) end
  if not isTable(t) then return {} end
  if not isTable(t[k]) then t[k] = {} end
  return t[k]
end
local function rdArr(t, k)
  if isFn(NS.rdArr) then return NS.rdArr(t, k, {}) end
  if not isTable(t) then return {} end
  if not isTable(t[k]) then t[k] = {} end
  return t[k]
end

local function settings()
  if isFn(NS.settings) then
    local ok, s = pcall(NS.settings)
    if ok and isTable(s) then return s end
  end
  local db = rawget(_G, "KoboldsCandleDB")
  if not isTable(db) then return nil end
  if not isTable(db.settings) then db.settings = {} end
  return db.settings
end

function Pins.worldOn() return rdBool(settings(), "pinsWorld", true) end
function Pins.artMode() return rdEnum(settings(), "pinArt", "candle", { "candle", "plain" }) end

local function charKey()
  if isFn(NS.charKey) then
    local ok, k = pcall(NS.charKey)
    if ok and type(k) == "string" and k ~= "" then return k end
  end
  return "?"
end

-- ---- the list --------------------------------------------------------------------------------------------------------

local cache = { who = false, list = false }
local listeners = {}

local LABELS = {}
for i = 1, 26 do LABELS[i] = string.char(64 + i) end
local function labelFor(i) return LABELS[i] or tostring(i) end

-- spots = { {x, y}, ... }: the sound ones (0 to 100), at most Pins.SPOTS; nil when none
local function cleanSpots(t)
  if not isTable(t) then return nil end
  local out = {}
  for _, s in ipairs(t) do
    if isTable(s) then
      local x, y = rdNum(s, 1, nil, 0, 100), rdNum(s, 2, nil, 0, 100)
      if x == nil then x, y = rdNum(s, "x", nil, 0, 100), rdNum(s, "y", nil, 0, 100) end
      if x and y then out[#out + 1] = { x, y } end
    end
    if #out >= Pins.SPOTS then break end
  end
  return #out > 0 and out or nil
end
Pins.cleanSpots = cleanSpots

-- one saved pin, read through the typed readers; nil when it is not a pin
local function clean(p)
  if not isTable(p) then return nil end
  local id = rdNum(p, "id", nil, 1, 1e9, true)
  local map = rdNum(p, "map", nil, 1, 1e7, true)
  local x = rdNum(p, "x", nil, 0, 100)
  local y = rdNum(p, "y", nil, 0, 100)
  local spots = cleanSpots(rawget(p, "spots"))
  if spots and not (x and y) then x, y = spots[1][1], spots[1][2] end
  if not (id and map and x and y) then return nil end
  local key = rdStr(p, "key", nil, 40)
  if key and not key:match("^[noi]:%d+$") then key = nil end
  return { id = id, map = map, x = x, y = y, kind = rdEnum(p, "kind", "start", Pins.KINDS),
           text = rdStr(p, "text", "", 120), quest = rdNum(p, "quest", nil, 1, 1e7, true), key = key,
           label = rdStr(p, "label", nil, 4), at = rdNum(p, "at", nil, 0, nil), spots = spots }
end

local function load()
  local who = charKey()
  if cache.who == who and cache.list then return cache.list end
  local S = settings()
  local all = rdObj(S, "pins")
  local raw = rdArr(all, who)
  local list, seenId, seenLabel = {}, {}, {}
  for _, p in ipairs(raw) do
    local c = clean(p)
    if c and not seenId[c.id] and #list < Pins.CAP then
      seenId[c.id] = true
      if c.label and seenLabel[c.label] then c.label = nil end
      if c.label then seenLabel[c.label] = true end
      list[#list + 1] = c
    end
  end
  for _, c in ipairs(list) do         -- a pin that lost its label gets the lowest free one
    if not c.label then
      local i = 1
      while seenLabel[labelFor(i)] do i = i + 1 end
      c.label = labelFor(i)
      seenLabel[c.label] = true
    end
  end
  if isTable(all) then all[who] = list end
  cache.who, cache.list = who, list
  return list
end

local function changed()
  if isFn(Pins.worldRefresh) then pcall(Pins.worldRefresh) end
  for _, fn in ipairs(listeners) do
    local ok, err = pcall(fn)
    if not ok and isFn(NS.print) then NS.print("Pins: " .. tostring(err)) end
  end
end

local function copy(p)
  local o = {}
  for k, v in pairs(p) do o[k] = v end
  if isTable(p.spots) then
    o.spots = {}
    for i, s in ipairs(p.spots) do o.spots[i] = { s[1], s[2] } end
  end
  return o
end

-- The spots of a pin: its spots, or its one x, y
function Pins.spotsOf(p)
  if not isTable(p) then return {} end
  if isTable(p.spots) and #p.spots > 0 then return p.spots end
  if type(p.x) == "number" and type(p.y) == "number" then return { { p.x, p.y } } end
  return {}
end
function Pins.count(p) return #Pins.spotsOf(p) end

function Pins.onChange(fn)
  if isFn(fn) then listeners[#listeners + 1] = fn end
end

function Pins.list()
  local out = {}
  for i, p in ipairs(load()) do out[i] = copy(p) end
  return out
end

function Pins.find(key, quest)
  for _, p in ipairs(load()) do
    if (key == nil or p.key == key) and (quest == nil or p.quest == quest) then return p.id end
  end
  return nil
end

function Pins.get(id)
  for _, p in ipairs(load()) do if p.id == id then return copy(p) end end
  return nil
end

function Pins.add(t)
  if not isTable(t) then return nil, "nothing to pin" end
  local spots = nil
  if t.spots ~= nil then
    spots = cleanSpots(t.spots)
    if not spots then return nil, "no place on the map" end
  end
  local map, x, y = tonumber(t.map), tonumber(t.x), tonumber(t.y)
  if spots and (x == nil or y == nil) then x, y = spots[1][1], spots[1][2] end
  if not map or map < 1 or map ~= math.floor(map) then return nil, "no map" end
  if not x or not y or x < 0 or x > 100 or y < 0 or y > 100 then return nil, "no place on the map" end
  local kind = t.kind == nil and "start" or t.kind
  local okKind = false
  for _, k in ipairs(Pins.KINDS) do if k == kind then okKind = true end end
  if not okKind then return nil, "unknown kind of pin" end
  local key = type(t.key) == "string" and t.key:match("^[noi]:%d+$") and t.key or nil
  local quest = tonumber(t.quest)
  if quest and (quest < 1 or quest ~= math.floor(quest)) then quest = nil end
  local text = type(t.text) == "string" and t.text:sub(1, 120) or ""
  local list = load()
  for _, p in ipairs(list) do      -- the same thing pinned again: the pin it already has
    if p.map == map and p.kind == kind and p.key == key and p.quest == quest then
      if spots and p.spots then return p.id end          -- one entry per source and zone: its spots are the same
      if not spots and not p.spots and math.abs(p.x - x) < 0.05 and math.abs(p.y - y) < 0.05 then return p.id end
    end
  end
  if #list >= Pins.CAP then
    local why = "Candle keeps at most " .. Pins.CAP .. " pins a character: clear some first (/candle pins clear)."
    if isFn(NS.print) then NS.print(why) end
    return nil, why
  end
  local id, used = 0, {}
  for _, p in ipairs(list) do
    if p.id > id then id = p.id end
    used[p.label] = true
  end
  local i = 1
  while used[labelFor(i)] do i = i + 1 end
  local pin = { id = id + 1, map = map, x = x, y = y, kind = kind, text = text, quest = quest, key = key,
                label = labelFor(i), at = isFn(rawget(_G, "time")) and time() or nil, spots = spots }
  list[#list + 1] = pin
  Pins.newest = pin.id
  changed()
  return pin.id
end

function Pins.remove(id)
  local list = load()
  for i, p in ipairs(list) do
    if p.id == id then
      table.remove(list, i)
      changed()
      return true
    end
  end
  return false
end

function Pins.clear()
  local list = load()
  local n = #list
  for i = n, 1, -1 do list[i] = nil end
  if n > 0 then changed() end
  return n
end

-- Forget the cached list (another character, or the saved table replaced): read again on next use.
function Pins.reset() cache.who, cache.list = false, false end

function Pins.legend()
  local out = {}
  for _, k in ipairs(Pins.KINDS) do
    local r, g, b = rgb(Pins.HEX[k])
    out[#out + 1] = { kind = k, text = Pins.LABEL[k], long = Pins.LONG[k], hex = Pins.HEX[k], r = r, g = g, b = b }
  end
  return out
end

-- ---- where a pin goes on a map --------------------------------------------------------------------------------------

local function mapName(id)
  if isTable(NS.Map) and isFn(NS.Map.mapInfo) then
    local m = NS.Map.mapInfo(id)
    if m and m.name then return m.name end
  end
  local api = rawget(_G, "C_Map")
  if isTable(api) and isFn(api.GetMapInfo) then
    local ok, m = pcall(api.GetMapInfo, id)
    if ok and isTable(m) and type(m.name) == "string" then return m.name end
  end
  return "map " .. tostring(id)
end
Pins.mapName = mapName

local rectCache = {}
local function rectOn(child, top)
  local k = child .. ">" .. top
  if rectCache[k] ~= nil then return rectCache[k] or nil end
  local api = rawget(_G, "C_Map")
  local out = false
  if isTable(api) and isFn(api.GetMapRectOnMap) then
    local ok, l, r, t, b = pcall(api.GetMapRectOnMap, child, top)
    l, r, t, b = tonumber(l), tonumber(r), tonumber(t), tonumber(b)
    if ok and l and r and t and b and r > l and b > t then out = { l = l, r = r, t = t, b = b } end
  end
  rectCache[k] = out
  return out or nil
end
function Pins.resetRects() rectCache = {} end

-- The pins shown on a map: those pinned on it, and those on a map inside it (placed through the child's rect on
-- this map). Each is a copy with x, y on this map.
function Pins.onMap(mapID)
  mapID = tonumber(mapID)
  local out = {}
  if not mapID then return out end
  for _, p in ipairs(load()) do
    if p.map == mapID then
      out[#out + 1] = copy(p)
    else
      local r = rectOn(p.map, mapID)
      if r then
        local c = copy(p)
        local function on(x, y) return (r.l + (x / 100) * (r.r - r.l)) * 100, (r.t + (y / 100) * (r.b - r.t)) * 100 end
        c.x, c.y = on(p.x, p.y)
        if c.spots then
          for i, s in ipairs(c.spots) do c.spots[i] = { on(s[1], s[2]) } end
        end
        c.from = p.map
        out[#out + 1] = c
      end
    end
  end
  return out
end

function Pins.tip(p)
  local lines = { p.label .. "  " .. (p.text ~= "" and p.text or Pins.LABEL[p.kind]) }
  lines[#lines + 1] = "|c" .. Pins.HEX[p.kind] .. Pins.LONG[p.kind] .. "|r"
  if p.quest and isTable(NS.DB) and isFn(NS.DB.quest) then
    local ok, q = pcall(NS.DB.quest, p.quest)
    if ok and isTable(q) and q.name then lines[#lines + 1] = "Quest: " .. q.name end
  end
  local orig = p.from and Pins.get(p.id) or p          -- a pin shown on a parent map: its own map's place
  local n = Pins.count(orig)
  if n > 1 then
    lines[#lines + 1] = string.format("%s: %d spots (one pin)", mapName(orig.map), n)
  else
    lines[#lines + 1] = string.format("%s %.1f, %.1f", mapName(orig.map), orig.x, orig.y)
  end
  lines[#lines + 1] = "|cff808080Right click on Candle's map: remove.|r"
  return lines
end

-- Draw one pin on a button of ours: art, tint, letter; placed so the spot is (px, py) from parent's top left.
-- The flame's spot is its round body, 1/8 of its height below the texture's centre (Art/pin.tga).
function Pins.dress(b, p, size, parent, px, py)
  local plain = Pins.artMode() == "plain"
  if type(b.kArt) ~= "table" then        -- a frame answers unknown keys in the tests' stand-in: test the type
    b.kArt = b:CreateTexture(nil, "ARTWORK")
    b.kArt:SetAllPoints(b)
    b.kLetter = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pcall(b.kLetter.SetJustifyH, b.kLetter, "CENTER")
  end
  local r, g, bl = rgb(Pins.HEX[p.kind] or Pins.HEX.start)
  b:ClearAllPoints()
  if plain then
    local s = math.floor(size * 0.7 + 0.5)
    b:SetSize(s, s)
    b:SetPoint("CENTER", parent, "TOPLEFT", px, -py)
    pcall(b.kArt.SetTexture, b.kArt, nil)
    b.kArt:SetColorTexture(r, g, bl, 0.95)
    b.kLetter:ClearAllPoints()
    b.kLetter:SetPoint("CENTER", b, "CENTER", 0, 0)
  else
    b:SetSize(size, size)
    b:SetPoint("CENTER", parent, "TOPLEFT", px, -py + size / 8)
    b.kArt:SetTexture(Pins.ART.pin)
    pcall(b.kArt.SetVertexColor, b.kArt, r, g, bl, 1)
    b.kLetter:ClearAllPoints()
    b.kLetter:SetPoint("CENTER", b, "CENTER", 0, -size / 8)
  end
  b.kLetter:SetText(p.label or "")
  pcall(b.kLetter.SetTextColor, b.kLetter, 0, 0, 0, 1)
  b.kPlain = plain
  b:Show()
end

-- ---- the game's world map ----------------------------------------------------------------------------------------

local world = { frames = {}, hooked = false, failed = false, told = false, shown = 0, map = false, why = false }
Pins.world = world

local function worldFrame()
  local wm = rawget(_G, "WorldMapFrame")
  return isTable(wm) and wm or nil
end

-- (Until S27 a local `waypoint(p)` here set the game's own map pin from `fail` and from every refresh after a
-- failure, with no press of the player's: removed. Nothing in this file reaches the game's waypoint or super-track.)

local function hideWorld()
  for _, f in ipairs(world.frames) do pcall(f.Hide, f) end
  world.shown = 0
end

Pins.FAILED_LINE = "Candle could not put its pins on the game's world map; they show on Candle's own map."
  .. " /candle pins world on tries again."

-- Placing on the game's map failed: hide ours there, remember it for the session, say so once. Nothing else.
local function fail(err)
  hideWorld()
  world.failed, world.why = true, tostring(err)
  if not world.told then
    world.told = true
    if isFn(NS.print) then pcall(NS.print, Pins.FAILED_LINE) end
  end
end

local function worldFrameFor(canvas, i)
  local f = world.frames[i]
  if f then return f end
  f = CreateFrame("Frame", nil, canvas)
  f.pin = false
  -- motion only: the tooltip shows, the map's own clicks still go through (when the client has these calls)
  if not pcall(f.SetMouseClickEnabled, f, false) then pcall(f.EnableMouse, f, false) end
  pcall(f.SetMouseMotionEnabled, f, true)
  f:SetScript("OnEnter", function(self)
    if self.pin and isTable(rawget(_G, "GameTooltip")) then
      local lines = Pins.tip(self.pin)
      lines[#lines] = nil                 -- "right click on Candle's map" does not apply here
      pcall(GameTooltip.SetOwner, GameTooltip, self, "ANCHOR_RIGHT")
      pcall(GameTooltip.SetText, GameTooltip, lines[1], 1, 0.82, 0, 1, true)
      for j = 2, #lines do pcall(GameTooltip.AddLine, GameTooltip, lines[j], 1, 1, 1, true) end
      pcall(GameTooltip.Show, GameTooltip)
    end
  end)
  f:SetScript("OnLeave", function() if isTable(rawget(_G, "GameTooltip")) then pcall(GameTooltip.Hide, GameTooltip) end end)
  world.frames[i] = f
  return f
end

local function placeAll()
  local wm = worldFrame()
  if not wm then return end
  if not isFn(wm.GetCanvas) then error("the world map has no canvas") end
  local canvas = wm:GetCanvas()
  if not isTable(canvas) then error("the world map's canvas is not a frame") end
  local mapID = isFn(wm.GetMapID) and tonumber((wm:GetMapID())) or nil
  local cw, ch = tonumber((canvas:GetWidth())), tonumber((canvas:GetHeight()))
  local pins = mapID and Pins.onMap(mapID) or {}
  if not cw or not ch or cw <= 0 or ch <= 0 then pins = {} end     -- not laid out yet: placed on the next change
  -- the flames' frame level: from WorldMap.lua's adapter (above the game's explored-area layer, which hid frames a
  -- little above the canvas's own level on every zone map; 2026-11-19), else the canvas's level + 100 as before
  -- (asked only when there is a pin to place; WorldMap.levels reads them once per show of the map: review GM13 c)
  local flameLvl
  local WMp = NS.WorldMap
  if #pins > 0 then
    flameLvl = (tonumber((canvas:GetFrameLevel())) or 1) + 100
    local levels = isTable(WMp) and (isFn(WMp.levels) and WMp.levels
      or (isTable(WMp.adapter) and isFn(WMp.adapter.levels) and WMp.adapter.levels)) or nil
    if levels then
      local okL, lv = pcall(levels, wm, canvas)
      if okL and isTable(lv) and type(lv.flame) == "number" then flameLvl = lv.flame end
    end
  end
  local size = math.max(16, math.floor((cw or 0) * Pins.WORLD_SIZE + 0.5))
  local small = math.max(12, math.floor(size * Pins.MULTI_SIZE + 0.5))
  local i = 0
  for _, p in ipairs(pins) do                       -- every spot of an entry: one frame each
    local spots = Pins.spotsOf(p)
    for _, s in ipairs(spots) do
      i = i + 1
      local f = worldFrameFor(canvas, i)
      f.pin = p
      if isTable(WMp) and isFn(WMp.own) then WMp.own(f) end
      f:SetFrameLevel(flameLvl)
      local x, y = (s[1] / 100) * cw, (s[2] / 100) * ch
      Pins.dress(f, p, #spots > 1 and small or size, canvas, x, y)
    end
  end
  for j = i + 1, #world.frames do world.frames[j]:Hide() end
  world.shown, world.map, world.entries = i, mapID or false, #pins
end

function Pins.worldRefresh()
  if not Pins.worldOn() then hideWorld() return end
  if world.failed then hideWorld() return end      -- placing failed this session: Candle's map only, said once
  local wm = worldFrame()
  if not wm then return end
  Pins.hookWorld()
  local okS, shown = pcall(wm.IsShown, wm)
  if okS and shown == false then return end         -- placed when it opens
  local ok, err = pcall(placeAll)
  if not ok then fail(err) end
end

-- Hook the world map once it exists (it loads on demand): its OnShow and its map changes.
function Pins.hookWorld()
  if world.hooked then return true end
  local wm = worldFrame()
  if not wm then return false end
  world.hooked = true
  local function again() pcall(Pins.worldRefresh) end
  if isFn(wm.HookScript) then pcall(wm.HookScript, wm, "OnShow", again) end
  local hook = rawget(_G, "hooksecurefunc")
  if isFn(hook) and isFn(wm.OnMapChanged) then pcall(hook, wm, "OnMapChanged", again) end
  return true
end

-- ---- rows, panel, settings, commands ----------------------------------------------------------------------------------

local function place(p)
  local n = Pins.count(p)
  if n > 1 then return string.format("%s, %d spots", mapName(p.map), n) end
  return string.format("%s %.1f, %.1f", mapName(p.map), p.x, p.y)
end

function Pins.rows()
  local out = {}
  local list = load()
  for _, l in ipairs(Pins.legend()) do
    out[#out + 1] = { kind = "legend", pinKind = l.kind, left = "|c" .. l.hex .. "*|r " .. l.text, right = l.long }
  end
  if #list == 0 then
    out[#out + 1] = { kind = "none", empty = true, left = "No pins. \"Pin on map\" in a quest's details adds one." }
    return out
  end
  for _, p in ipairs(list) do
    local id = p.id
    out[#out + 1] = { kind = "pin", key = "pin:" .. id, pin = id, pinKind = p.kind, spots = Pins.count(p),
      left = "|c" .. Pins.HEX[p.kind] .. p.label .. "|r " .. (p.text ~= "" and p.text or Pins.LABEL[p.kind]),
      right = place(p), tip = Pins.tip(p),
      menu = { { text = "Remove pin", func = function() Pins.remove(id) end },
               { text = "Clear pins", func = function() Pins.clear() end } } }
  end
  out[#out + 1] = { kind = "count", left = #list .. (#list == 1 and " pin" or " pins") .. " (at most " .. Pins.CAP .. ")",
    right = Pins.worldOn() and (world.failed and "Candle's map only (could not put them on the game's map)" or "also on the game's map") or "Candle's map only" }
  return out
end

-- A small panel a page may show: the legend on one line, the count, and Clear pins.
function Pins.panel(parent)
  local f = CreateFrame("Frame", nil, parent)
  f.legend = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.legend:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  pcall(f.legend.SetJustifyH, f.legend, "LEFT")
  f.count = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.count:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -16)
  f.clear = CreateFrame("Button", nil, f)
  f.clear:SetScript("OnClick", function() Pins.clear() end)
  f.clear:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  function f:Refresh()
    local parts = {}
    for _, l in ipairs(Pins.legend()) do parts[#parts + 1] = "|c" .. l.hex .. "*|r " .. l.text end
    f.legend:SetText(table.concat(parts, "   "))
    local n = #load()
    f.count:SetText(n == 0 and "No pins." or (n .. (n == 1 and " pin" or " pins") .. " (at most " .. Pins.CAP .. ")"))
    f.clear:SetShown(n > 0)
  end
  function f:Layout(w, h)
    f:SetSize(w, h or 34)
    f:Refresh()
  end
  Pins.onChange(function() f:Refresh() end)
  f:Refresh()
  return f
end

local function say(text)
  if isFn(NS.print) then NS.print(text) elseif isFn(rawget(_G, "print")) then print(text) end
end

function Pins.command(rest)
  rest = type(rest) == "string" and rest:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
  local S = settings()
  if rest == "clear" then
    local n = Pins.clear()
    say(n == 0 and "No pins to clear." or ("Cleared " .. n .. (n == 1 and " pin." or " pins.")))
    return
  end
  local word, val = rest:match("^(%a+)%s*(%a*)$")
  if word == "world" and (val == "on" or val == "off") then
    if S then S.pinsWorld = val == "on" end
    if val == "on" then world.failed, world.told, world.why = false, false, false end   -- the player asks: try again
    Pins.worldRefresh()
    say("Pins on the game's world map: " .. val .. ".")
    return
  end
  if word == "art" and (val == "candle" or val == "plain") then
    if S then S.pinArt = val end
    changed()
    say("Pin art: " .. (val == "plain" and "plain squares." or "candle flames."))
    return
  end
  local list = load()
  if #list == 0 then
    say("No pins. \"Pin on map\" in a quest's box adds one; /candle pins clear removes them all; /candle pins world on|off"
      .. " and /candle pins art candle|plain are the settings (now " .. (Pins.worldOn() and (world.failed and "on (failed this session)" or "on") or "off") .. ", "
      .. Pins.artMode() .. ").")
    return
  end
  say(#list .. (#list == 1 and " pin" or " pins") .. " (at most " .. Pins.CAP .. "):")
  for _, p in ipairs(list) do
    say("  " .. p.label .. "  " .. (p.text ~= "" and p.text or Pins.LABEL[p.kind]) .. " - " .. Pins.LABEL[p.kind] ..
      ", " .. place(p))
  end
  if world.failed then say("  Candle could not put them on the game's map; they show on Candle's map (/candle pins world on tries again).") end
end

if isFn(NS.command) then
  pcall(NS.command, "pins", Pins.command,
    "pins [clear | world on|off | art candle|plain]: your map pins; world = also on the game's world map, art = flames or plain squares")
end

-- The Settings card ("Map pins") went with the old window (2026-11-18): /candle pins world on|off and
-- /candle pins art candle|plain change the same two settings.

-- the world map loads on demand: hook it when it arrives (and at start, in case it already has)
if isFn(NS.on) then
  pcall(NS.on, "ADDON_LOADED", function(_, name)
    if name == "Blizzard_WorldMap" then Pins.hookWorld() end
  end)
end
if isFn(NS.onStart) then
  pcall(NS.onStart, function() Pins.reset() Pins.hookWorld() end)
end
