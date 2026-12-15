-- S27 (M1-085): the game's own map pin is never set by Candle. Pins.lua places frames of ours on the game's world
-- map; until S27, when placing failed, it set the game's own user waypoint from the failure and from every refresh
-- after it, with no press of the player's (the hard rule: Candle never acts by itself). This test, against the shared
-- stand-in client with every file of the .toc loaded:
--   1. placing fails: every event the addon registered, every slash word, every timer and OnUpdate, every hover, the
--      world map's own hooks and scripts, a login again, the world map loading, zone changes, Pins.worldRefresh, and
--      the pin calls themselves (add / remove / clear, which a click reaches): the game's waypoint and super-track
--      calls are never reached; one chat line says the pins are on Candle's map, once;
--   2. placing works: the same sweep, nothing reached either, the pins are on the game's map;
--   3. /candle pins world on (typed by the player) tries again;
--   4. no click path is kept (the owner's call, M1-079-D1 / Q10): no file of the addon names the waypoint or
--      super-track calls in its code, so a click that sets one has to come with a change to this test.
-- Every stand-in here is shaped like Blizzard's documentation; none has been seen on Forever.
--   luajit tests/lua/pinsworld_mock.lua KoboldsCandle
local here = (arg[0]:match("^(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local dir = (arg[1] or (here .. "../../KoboldsCandle")):gsub("[/\\]$", "")
local t = client.checker()

local files = {}
do
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end

-- ---- the game state Candle must never touch: recorded ---------------------------------------------------------------
local touched                     -- { "C_Map.SetUserWaypoint", ... } in order
local hooks                       -- hooksecurefunc's record
local function rec(name) return function() touched[#touched + 1] = name end end
local function stand()
  touched, hooks = {}, {}
  C_Map.SetUserWaypoint = rec("C_Map.SetUserWaypoint")
  C_Map.ClearUserWaypoint = rec("C_Map.ClearUserWaypoint")
  C_Map.CanSetUserWaypointOnMap = function() return true end
  C_Map.HasUserWaypoint = function() return false end
  -- every call of C_SuperTrack, whatever its name, is recorded
  _G.C_SuperTrack = setmetatable({}, { __index = function(_, k) return rec("C_SuperTrack." .. tostring(k)) end })
  _G.UiMapPoint = { CreateFromCoordinates = function(m, x, y)
    touched[#touched + 1] = "UiMapPoint.CreateFromCoordinates"
    return { uiMapID = m, position = { x = x, y = y } }
  end }
  _G.hooksecurefunc = function(a, b, c)
    if type(a) == "table" then hooks[#hooks + 1] = { name = b, fn = c } else hooks[#hooks + 1] = { name = a, fn = b } end
  end
  local tip = client.frame("GameTooltip", "GameTooltip", _G.UIParent)
  _G.GameTooltip = tip
  local wm = _G.WorldMapFrame
  wm.shown = true                                   -- the game's map is open
  client.canvas.width, client.canvas.height = 1002, 668
end

local function boot()
  client.install()
  _G.UISpecialFrames = {}
  stand()
  client.load(dir, files)
  client.login()
  return KoboldsCandleNS
end

local function failLines()
  local n = 0
  for _, l in ipairs(client.chat) do if l:find("could not put its pins", 1, true) then n = n + 1 end end
  return n
end
local function breakCanvas() rawset(client.canvas, "GetWidth", function() error("blocked") end) end
local function mendCanvas() rawset(client.canvas, "GetWidth", nil) end

-- Every way in that is not a press of the player's. -> a short account of what ran
local function sweepNoClick(NS)
  local ran = { events = 0, hooks = 0, scripts = 0, hovers = 0, clicks = 0 }
  local P = NS.Pins
  -- Candle's window open (its map, the Clear pins chip, the quest box's "Pin on map") and the pins' small panel, so
  -- their frames are swept too
  if type(NS.Window) == "table" then
    if type(NS.Window.toggle) == "function" then pcall(NS.Window.toggle, true) end
    if type(NS.Window.openQuest) == "function" then pcall(NS.Window.openQuest, 840) end
  end
  pcall(P.panel, _G.UIParent)
  pcall(P.worldRefresh)
  pcall(P.worldRefresh)
  -- the world map's own hooks (OnMapChanged and whatever else was hooked) and scripts (OnShow, OnHide, ...)
  for _, h in ipairs(hooks) do if pcall(h.fn) then ran.hooks = ran.hooks + 1 end end
  local wm = _G.WorldMapFrame
  for _, k in ipairs({ "OnShow", "OnHide", "OnSizeChanged", "OnUpdate" }) do
    local fn = wm.scripts and wm.scripts[k]
    if type(fn) == "function" then pcall(fn, wm, 0.1) ran.scripts = ran.scripts + 1 end
  end
  -- every event any frame registered, three ways
  local evs = {}
  for _, f in ipairs(client.frames) do for e in pairs(f.events or {}) do evs[e] = true end end
  for e in pairs(evs) do
    pcall(client.fire, e)
    pcall(client.fire, e, 840)
    pcall(client.fire, e, 784, true, 1)
    ran.events = ran.events + 1
  end
  pcall(client.fire, "ADDON_LOADED", "Blizzard_WorldMap")
  -- a zone change and the map following it
  client.state.map = 1414
  pcall(client.fire, "ZONE_CHANGED_NEW_AREA")
  for _, h in ipairs(hooks) do pcall(h.fn) end
  client.state.map = 1411
  pcall(client.fire, "ZONE_CHANGED_NEW_AREA")
  for _, h in ipairs(hooks) do pcall(h.fn) end
  -- a login again (the loading screen after a portal)
  pcall(client.login)
  -- timers and every frame's OnUpdate for a long while (a timer set far ahead runs too)
  client.run(200, 0.5)
  -- every hover
  local snap = {}
  for _, f in ipairs(client.frames) do snap[#snap + 1] = f end
  for _, f in ipairs(snap) do
    local en, le = f.scripts and f.scripts.OnEnter, f.scripts and f.scripts.OnLeave
    if type(en) == "function" then pcall(en, f) ran.hovers = ran.hovers + 1 end
    if type(le) == "function" then pcall(le, f) end
  end
  -- every click of every frame, left and right (S27 keeps no click path: no press may reach the game's pin either;
  -- review SF2), then the timers those clicks started
  snap = {}
  for _, f in ipairs(client.frames) do snap[#snap + 1] = f end
  for _, f in ipairs(snap) do
    for _, k in ipairs({ "OnClick", "OnMouseDown", "OnMouseUp" }) do
      local fn = f.scripts and f.scripts[k]
      if type(fn) == "function" then
        pcall(fn, f, "LeftButton")
        pcall(fn, f, "RightButton")
        if k == "OnClick" then ran.clicks = ran.clicks + 1 end
      end
    end
  end
  client.run(200, 0.5)
  pcall(P.rows)
  return ran
end

-- What a click of the player's reaches in Pins.lua: add (Pin on map), remove, clear; and the slash words.
local function sweepPinCalls(NS)
  local P = NS.Pins
  local id = P.add({ kind = "objective", map = 1411, x = 70, y = 70, text = "Scorpids" })
  P.add({ kind = "source", map = 1411, spots = { { 10, 10 }, { 20, 20 } }, text = "Hides" })
  if id then P.remove(id) end
  P.command("")
  P.command("art plain")
  P.command("art candle")
end
local function sweepSlash()
  client.chat = {}
  client.slash("help")
  local words = {}
  for _, l in ipairs(client.chat) do
    local w = l:match("/candle (%S+)")
    if w then words[#words + 1] = w end
  end
  for _, w in ipairs(words) do
    for _, rest in ipairs({ "", "on", "off", "840", "all", "clear" }) do pcall(client.slash, w .. " " .. rest) end
  end
  return #words
end

-- ===================================================================================================================
-- 1. Placing fails: nothing but a line, once
-- ===================================================================================================================
local NS = boot()
local Pins = NS.Pins
t.ok(type(Pins) == "table" and type(Pins.worldRefresh) == "function", "Pins.lua loaded with the whole .toc")
Pins.add({ kind = "start", map = 1411, x = 40, y = 60, text = "Gornek", key = "n:3143" })
Pins.add({ kind = "end", map = 1411, x = 50, y = 20, text = "Brakk", key = "n:3139" })
t.eq(Pins.world.shown, 2, "before the failure: two pins on the game's map")
t.eq(#touched, 0, "adding pins reached no waypoint or super-track call")
client.chat = {}
breakCanvas()
Pins.worldRefresh()
local count
for _, r in ipairs(Pins.rows()) do if r.kind == "count" then count = r end end
t.ok(count and count.right:find("Candle's map only", 1, true) and not count.right:find("waypoint", 1, true)
  and not count.right:find("refused", 1, true),
  "the pins' list says Candle's map only, and claims no refusal by the game (" .. tostring(count and count.right) .. ")")
local ran = sweepNoClick(NS)
t.ok(Pins.world.failed == true, "the failure is remembered for the session")
t.ok(Pins.world.shown == 0 and Pins.world.frames[1].shown == false, "our frames on the game's map are hidden")
t.ok(ran.events >= 10 and ran.hooks >= 1 and ran.scripts >= 1 and ran.hovers >= 1 and ran.clicks >= 5,
  string.format("the sweep ran: %d events, %d hooks, %d map scripts, %d hovers, %d clicks", ran.events, ran.hooks,
    ran.scripts, ran.hovers, ran.clicks))
t.eq(#touched, 0, "placing failed, then every refresh, event, hook, timer, login, zone change, hover and click: the game's "
  .. "waypoint and super-track never reached (" .. table.concat(touched, ", ") .. ")")
t.eq(failLines(), 1, "one chat line says the pins could not be put on the game's map, once")
t.ok(client.said("show on Candle's own map") ~= nil, "the line says where the pins are instead")
sweepPinCalls(NS)
t.eq(#touched, 0, "after the failure, adding, removing and listing pins reach nothing of the game's (" .. table.concat(touched, ", ") .. ")")
t.eq(failLines(), 1, "still said once")
client.chat = {}
Pins.command("")
t.ok(client.said("they show on Candle's map") ~= nil and not client.said("waypoint"), "/candle pins says the same, no waypoint")
local words = sweepSlash()
t.ok(words >= 5, "the slash sweep found the commands (" .. words .. ")")
t.eq(#touched, 0, "every slash word, placing failing: nothing reached (" .. table.concat(touched, ", ") .. ")")
Pins.clear()
client.chat = {}
Pins.command("")
t.ok(client.said("now on (failed this session)") ~= nil, "no pins, after the failure: the help says the game's map failed this session")
t.eq(#touched, 0, "clearing reached nothing of the game's")

-- ===================================================================================================================
-- 2. Placing works: the same sweep, nothing reached
-- ===================================================================================================================
NS = boot()
Pins = NS.Pins
Pins.add({ kind = "start", map = 1411, x = 40, y = 60, text = "Gornek", key = "n:3143" })
client.chat = {}
sweepNoClick(NS)
sweepPinCalls(NS)
sweepSlash()
t.eq(#touched, 0, "placing working, the whole sweep: nothing of the game's reached (" .. table.concat(touched, ", ") .. ")")
t.eq(failLines(), 0, "no failure line when placing works")

-- ===================================================================================================================
-- 3. The player types /candle pins world on: it tries again (and says so again only if it fails again)
-- ===================================================================================================================
NS = boot()
Pins = NS.Pins
Pins.add({ kind = "start", map = 1411, x = 40, y = 60, text = "Gornek", key = "n:3143" })
breakCanvas()
client.chat = {}
Pins.worldRefresh()
t.ok(Pins.world.failed and failLines() == 1, "failed, said once")
mendCanvas()
Pins.worldRefresh()
t.ok(Pins.world.failed and Pins.world.shown == 0, "a refresh after the failure does not try again by itself")
client.slash("pins world on")
t.ok(Pins.world.failed == false and Pins.world.shown == 1, "/candle pins world on: tried again, the pin is on the game's map")
breakCanvas()
client.chat = {}
client.slash("pins world on")
t.eq(failLines(), 1, "failing again on the player's command: said once more")
Pins.worldRefresh()
Pins.worldRefresh()
t.eq(failLines(), 1, "and not on the refreshes after it")
mendCanvas()
t.eq(#touched, 0, "trying again reached nothing of the game's")

-- ===================================================================================================================
-- 4. No click path is kept: no file names the waypoint or super-track calls in its code
-- ===================================================================================================================
local NAMES = { "SetUserWaypoint", "ClearUserWaypoint", "SetSuperTrackedUserWaypoint", "C_SuperTrack",
  "UiMapPoint", "SetSuperTrackedQuestID" }
local function stripComments(src)
  src = src:gsub("%-%-%[(=*)%[.-%]%1%]", "")
  return (src:gsub("%-%-[^\n]*", ""))
end
local lister
if package.config:sub(1, 1) == "\\" then lister = io.popen('dir /b "' .. dir:gsub("/", "\\") .. '\\*.lua" 2>nul')
else lister = io.popen('ls "' .. dir .. '"/*.lua 2>/dev/null') end
local scanned, found = 0, {}
for name in lister:lines() do
  name = name:match("([^/\\]+)$")
  local f = name and io.open(dir .. "/" .. name, "rb")
  if f then
    local code = stripComments(f:read("*a"))
    f:close()
    scanned = scanned + 1
    for _, n in ipairs(NAMES) do
      if code:find("%f[%w_]" .. n .. "%f[^%w_]") then found[#found + 1] = name .. ": " .. n end
    end
  end
end
lister:close()
t.ok(scanned >= 50, "the addon's files were read (" .. scanned .. ")")
t.eq(#found, 0, "no file of the addon names the game's waypoint or super-track calls in code (" .. table.concat(found, ", ") .. ")")
do
  local f = assert(io.open(dir .. "/Pins.lua", "rb"))
  local src = f:read("*a")
  f:close()
  t.ok(not src:find("SetUserWaypoint", 1, true) and not src:find("local function waypoint", 1, true),
    "Pins.lua: the fallback that set the game's waypoint is gone")
end

t.done("pinsworld_mock")
