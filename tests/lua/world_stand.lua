-- A STRICT stand-in of the game's map window for the tests of Candle on the game's own map (world_mock.lua; built
-- 2026-11-19 on the technique of survey_map_mock.lua, which keeps its own copy and is unchanged).
--
--   local stand = dofile(<tests/lua>/world_stand.lua)
--   stand.build(client, opts)  WorldMapFrame (BorderFrame, ScrollContainer > canvas, NavBar, QuestMapFrame inside)
--   stand.game(fn, ...)        run fn as the game (mutating calls allowed), e.g. a zoom: stand.zoom(2)
--   stand.zoom(s) / stand.map(id) / stand.show() / stand.hide() / stand.size(w, h [, maxed])   the game's own acts
--   stand.bad                  every call on a stand-in frame outside stand.game that is not a known getter (DENY BY
--                              DEFAULT since the review of 2026-11-19, GM3: any method name not in stand.READS is a
--                              function that records a violation when called), and every key written
--   stand.unchanged()          -> true | false, which: the stand-in tables compared key by key with their first copy
--   stand.W                    { wm, canvas, sc (the scroll container), qm }
--   stand.secure               hooksecurefunc hooks taken (kept beside the frame, never written on it)
--
-- opts: wmWithout = { [method] = true } (calls the window lacks), canvasWithout, junk = true (every getter answers
-- junk: strings, nil, 0, negative sizes), right (the window's right edge, its units), eff (its effective scale),
-- w, h (the window's size), left, top, bottom (its edges, nil unless given), canvasW, canvasH, scale (the canvas scale), map (the map id shown), shown.
-- noManager = true: the window has no GetPinFrameLevelsManager; noPins = true: no pins of the game's on the canvas.
-- Nothing here is a confirmed Forever value: the names are Blizzard's modern ones, the numbers made up.
-- CreateFrame(kind, name, <a stand-in frame>) adds the frame made (one of the addon's) to that stand-in's children, as
-- the game does, so GetChildren on the canvas returns Candle's own frames too (review GM4 e).
--
-- The pin frame levels follow Blizzard's own UI source (classic_era, MapCanvas_PinFrameLevelsManager.lua and
-- Blizzard_WorldMap.lua's AddStandardDataProviders, read 2026-11-19): absolute levels from 2000, one per type in the
-- order registered, the explored-area layer first; an unknown type answers the default (2000); TOPMOST with nothing
-- registered raises. stand.LEVEL = { [type] = level }; stand.W.explored and stand.W.member are two of the game's
-- pins (children of the canvas, the first as large as the canvas).

local stand = { game_ = false, bad = {}, all = {}, state = {}, before = {}, secure = 0, W = {} }

local function violation(text) if not stand.game_ then stand.bad[#stand.bad + 1] = text end end
function stand.game(fn, ...)
  stand.game_ = true
  local ok, err = pcall(fn, ...)
  stand.game_ = false
  assert(ok, err)
end

local function st(f) return stand.state[f] end
local function runHooks(f, list, ...) for _, fn in ipairs(list or {}) do fn(f, ...) end end
local function runScript(f, name, ...) runHooks(f, st(f).scripts[name], ...) end
local function runSecure(f, name, ...) runHooks(f, st(f).secure[name], ...) end
stand.runScript = runScript

local methods = {}
local JUNK = { "x", nil, 0, -5, "12" }
local junkI = 0
local function junk()
  junkI = junkI + 1
  return JUNK[(junkI - 1) % #JUNK + 1]
end
for name, fieldName in pairs({ GetName = "name", GetWidth = "w", GetHeight = "h", IsShown = "shown", GetFrameStrata = "strata",
  GetFrameLevel = "level", GetParent = "parent", GetScale = "scale", GetObjectType = "kind", GetRight = "right",
  GetLeft = "left", GetTop = "top", GetBottom = "bottom" }) do
  methods[name] = function(self)
    local s = st(self)
    if s.junk and name ~= "GetObjectType" and name ~= "GetParent" then return junk() end
    return s[fieldName]
  end
end
methods.IsVisible = function(self) return st(self).shown end
methods.GetEffectiveScale = function(self) local s = st(self) if s.junk then return junk() end return s.eff or s.scale end
methods.GetNumChildren = function(self) return #st(self).children end
methods.GetChildren = function(self) return unpack(st(self).children) end
methods.HookScript = function(self, name, fn)                       -- allowed
  local s = st(self)
  s.scripts[name] = s.scripts[name] or {}
  table.insert(s.scripts[name], fn)
end
-- the reads the addon may make on the game's frames: allowed, answering nil when the stand-in has no value for them
stand.READS = { GetName = true, GetWidth = true, GetHeight = true, IsShown = true, GetFrameStrata = true,
  GetFrameLevel = true, GetParent = true, GetScale = true, GetObjectType = true, GetRight = true, IsVisible = true,
  GetEffectiveScale = true, GetNumChildren = true, GetChildren = true, HookScript = true, GetLeft = true, GetTop = true,
  GetBottom = true, GetCenter = true, GetSize = true, GetPoint = true, GetNumPoints = true, IsMouseEnabled = true,
  IsMouseClickEnabled = true, IsMouseMotionEnabled = true, GetAlpha = true, IsProtected = true, IsForbidden = true,
  IsObjectType = true, GetDebugName = true, GetCanvas = true, GetCanvasScale = true, GetMapID = true,
  IsMaximized = true, GetPinFrameLevelsManager = true, GetCanvasZoomPercent = true }
stand.MUTATORS = { "SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "Show", "Hide",
  "SetShown", "SetScript", "SetParent", "SetScale", "SetFrameLevel", "SetFrameStrata", "SetAlpha", "EnableMouse",
  "SetMouseClickEnabled", "SetMouseMotionEnabled", "SetPassThroughButtons", "RegisterEvent", "UnregisterEvent",
  "UnregisterAllEvents", "SetText", "SetID", "Raise", "Lower", "Enable", "Disable", "Click", "SetZoom", "SetMapID",
  "OnMapChanged", "OnCanvasScaleChanged", "Maximize", "Minimize", "AddDataProvider", "RemoveDataProvider",
  "SetCanvasScale", "ResetZoom", "NavigateToMap", "CreateTexture", "CreateFontString", "RegisterForClicks",
  "SetClipsChildren", "EnableMouseWheel", "SetTexture", "SetVertexColor", "SetHighlightTexture", "SetMovable",
  "StartMoving", "StopMovingOrSizing", "SetToplevel", "SetHitRectInsets", "SetPropagateMouseClicks",
  "SetPropagateMouseMotion", "SetResizable" }
for _, name in ipairs(stand.MUTATORS) do
  methods[name] = function(self, ...)
    local s = st(self)
    violation(tostring(s.name or s.path) .. ":" .. name)
    if name == "Show" then
      local was = s.shown
      s.shown = true
      if not was then runScript(self, "OnShow") end
    elseif name == "Hide" then
      local was = s.shown
      s.shown = false
      if was then runScript(self, "OnHide") end
    elseif name == "SetSize" then
      s.w, s.h = ...
      runScript(self, "OnSizeChanged", s.w, s.h)
    elseif name == "SetMapID" then s.map = ... runSecure(self, "OnMapChanged")
    elseif name == "SetCanvasScale" then s.canvasScale = ... runSecure(self, "OnCanvasScaleChanged")
    elseif name == "Maximize" or name == "Minimize" then s.maxed = name == "Maximize"
    end
    if name == "OnMapChanged" or name == "OnCanvasScaleChanged" then runSecure(self, name) end
  end
end

local PIN_ORDER = { { "MAP_EXPLORATION" }, { "GARRISON_PLOT" }, { "FOG_OF_WAR" }, { "QUEST_BLOB" }, { "SCENARIO_BLOB" },
  { "MAP_HIGHLIGHT" }, { "DEBUG", 4 }, { "DIG_SITE" }, { "DUNGEON_ENTRANCE" }, { "FLIGHT_POINT" }, { "INVASION" },
  { "PET_TAMER" }, { "SELECTABLE_GRAVEYARD" }, { "GOSSIP" }, { "AREA_POI" }, { "MAP_LINK" }, { "ENCOUNTER" },
  { "CONTRIBUTION_COLLECTOR" }, { "VIGNETTE", 200 }, { "STORY_LINE" }, { "SCENARIO" }, { "WORLD_QUEST_PING" },
  { "WORLD_QUEST", 500 }, { "ACTIVE_QUEST", 20 }, { "SUPER_TRACKED_QUEST" }, { "VEHICLE_BELOW_GROUP_MEMBER" },
  { "BONUS_OBJECTIVE" }, { "BATTLEFIELD_FLAG" }, { "GROUP_MEMBER" }, { "VEHICLE_ABOVE_GROUP_MEMBER" }, { "CORPSE" },
  { "AREA_POI_BANNER" } }
stand.LEVEL = {}
do
  local nextLevel = 2001
  for _, d in ipairs(PIN_ORDER) do
    stand.LEVEL["PIN_FRAME_LEVEL_" .. d[1]] = nextLevel
    nextLevel = nextLevel + (d[2] or 1)
  end
end
local function manager()
  local m = {}
  local fns = {
    GetValidFrameLevel = function(self, kind, index)
      if kind == "PIN_FRAME_LEVEL_TOPMOST" then error("attempt to index field 'topMostDefinition' (a nil value)") end
      return (stand.LEVEL[kind] or 2000) + ((tonumber(index) or 1) - 1)
    end,
    AddFrameLevel = function() violation("pin level manager:AddFrameLevel") end,
    Initialize = function() violation("pin level manager:Initialize") end,
  }
  return setmetatable(m, {
    __index = fns,
    __newindex = function(tbl, k, v) violation("key written: pin level manager." .. tostring(k)) rawset(tbl, k, v) end,
  })
end

local function blizz(kind, path, parent, o)
  o = o or {}
  local f = {}
  local s = { kind = kind, path = path, name = o.name, parent = parent, w = o.w or 0, h = o.h or 0,
    shown = o.shown == true, strata = o.strata or "MEDIUM", level = o.level or 1, scale = 1, children = {},
    scripts = {}, secure = {}, extra = o.extra or {}, without = o.without or {}, junk = o.junk == true, right = o.right,
    eff = o.eff }
  stand.state[f] = s
  setmetatable(f, {
    __index = function(_, k)
      if s.without[k] then return nil end
      local v = s.extra[k] or methods[k]
      if v ~= nil then return v end
      if type(k) ~= "string" then return nil end
      if stand.READS[k] then return function() return nil end end
      -- deny by default: any other name is a method that records a violation when the addon calls it
      return function() violation(tostring(s.name or s.path) .. ":" .. k .. " (not a known getter)") end
    end,
    __newindex = function(tbl, k, v)
      violation("key written: " .. tostring(s.name or s.path) .. "." .. tostring(k))
      rawset(tbl, k, v)
    end,
  })
  if parent then table.insert(st(parent).children, f) end
  stand.all[#stand.all + 1] = f
  return f
end
local function key(parent, k, child) rawset(parent, k, child) end

function stand.hooksecure(tbl, name, fn)
  if type(tbl) == "string" then return end
  local s = st(tbl)
  if not s then error("hooksecurefunc: not a stand-in frame") end
  if type(tbl[name]) ~= "function" then error("hooksecurefunc(): " .. tostring(name) .. " is not a function", 2) end
  s.secure[name] = s.secure[name] or {}
  table.insert(s.secure[name], fn)
  stand.secure = stand.secure + 1
end

function stand.build(client, o)
  o = o or {}
  local ws0
  stand.all, stand.state, stand.bad, stand.secure = {}, {}, {}, 0
  local wmExtra = {
    GetCanvas = function() return stand.W.canvas end,
    GetCanvasScale = function(self) local s = st(self) if s.junk then return junk() end return s.canvasScale end,
    GetMapID = function(self) local s = st(self) if s.junk then return junk() end return s.map end,
    IsMaximized = function(self) local s = st(self) if s.junk then return junk() end return s.maxed == true end,
  }
  if not o.noManager then
    local mgr = manager()
    stand.W.mgr = mgr
    wmExtra.GetPinFrameLevelsManager = function(self) if st(self).junk then return junk() end return mgr end
  end
  local wm = blizz("Frame", "WorldMapFrame", nil, { name = "WorldMapFrame", w = o.w or 1024, h = o.h or 768, strata = "HIGH",
    level = 5, extra = wmExtra, without = o.wmWithout, junk = o.junk, right = o.right or 1100, eff = o.eff,
    shown = o.shown })
  ws0 = st(wm)
  ws0.left, ws0.top, ws0.bottom = o.left, o.top, o.bottom      -- nil unless asked (the Compendium's map, M1-036)
  local ws = st(wm)
  ws.canvasScale, ws.map, ws.maxed = o.scale or 1, o.map or client.state.map, false
  stand.W.wm = wm
  local border = blizz("Frame", "BorderFrame", wm, { w = 1024, h = 768, shown = true, level = 6 })
  key(wm, "BorderFrame", border)
  local sc = blizz("ScrollFrame", "ScrollContainer", wm, { w = 1002, h = 668, shown = true, level = 7, junk = o.junk })
  key(wm, "ScrollContainer", sc)
  local canvas = blizz("Frame", "Canvas", sc, { w = o.canvasW or 1002, h = o.canvasH or 668, shown = true, level = 8,
    without = o.canvasWithout, junk = o.junk })
  key(sc, "Child", canvas)
  stand.W.canvas, stand.W.sc = canvas, sc
  stand.W.explored, stand.W.member = nil, nil
  if not o.noPins then
    stand.W.explored = blizz("Frame", "ExploredPin", canvas, { w = o.canvasW or 1002, h = o.canvasH or 668, shown = true,
      level = stand.LEVEL.PIN_FRAME_LEVEL_MAP_EXPLORATION, junk = o.junk })
    stand.W.member = blizz("Frame", "GroupMemberPin", canvas, { w = 16, h = 16, shown = true,
      level = stand.LEVEL.PIN_FRAME_LEVEL_GROUP_MEMBER, junk = o.junk })
    blizz("Frame", "HiddenPin", canvas, { w = 16, h = 16, shown = false, level = 8000 })
  end
  key(wm, "NavBar", blizz("Frame", "NavBar", wm, { w = 900, h = 30, shown = true }))
  local qm = blizz("Frame", "QuestMapFrame", wm, { name = "QuestMapFrame", w = 300, h = 600, shown = true })
  stand.W.qm = qm
  stand.before = {}
  for _, f in ipairs(stand.all) do
    local copy = {}
    for k, v in pairs(f) do copy[k] = v end
    stand.before[f] = copy
  end
  _G.WorldMapFrame, _G.QuestMapFrame = wm, qm
  _G.hooksecurefunc = stand.hooksecure
  -- a frame the addon makes with a stand-in as its parent is one of that stand-in's children (as in the game)
  if _G.CreateFrame ~= stand.createFrame then
    local CF = _G.CreateFrame
    stand.createFrame = function(kind, name, parent, ...)
      local f = CF(kind, name, parent, ...)
      local ps = parent ~= nil and stand.state[parent] or nil
      if ps and type(f) == "table" then table.insert(ps.children, f) end
      return f
    end
    _G.CreateFrame = stand.createFrame
  end
  return wm
end

function stand.unchanged()
  for f, copy in pairs(stand.before) do
    for k, v in pairs(f) do if copy[k] ~= v then return false, tostring(st(f).path) .. "." .. tostring(k) end end
    for k in pairs(copy) do if rawget(f, k) == nil then return false, tostring(st(f).path) .. "." .. tostring(k) .. " removed" end end
  end
  return true
end

-- the game's own acts (allowed: the test plays the game)
function stand.zoom(s) stand.game(function() stand.W.wm:SetCanvasScale(s) end) end
function stand.map(id) stand.game(function() stand.W.wm:SetMapID(id) end) end
function stand.show() stand.game(function() stand.W.wm:Show() end) end
function stand.hide() stand.game(function() stand.W.wm:Hide() end) end
function stand.size(w, h, maxed, right)
  stand.game(function()
    local s = st(stand.W.wm)
    if maxed ~= nil then s.maxed = maxed == true end
    if right then s.right = right end
    stand.W.wm:SetSize(w, h)
  end)
end
function stand.stateOf(f) return st(f) end

return stand
