-- Candle's marks around the game's minimap (MiniMarks.lua, wave B item MINI; notes/minimarks.md), against a STRICT
-- stand-in of the game's Minimap frame: any call on it that is not a known getter, and any key written on it, is a
-- failure. Every .toc file is loaded, as the game does.
--   luajit tests/lua/mini_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
-- Nothing here is a Forever value: the minimap's answers, the map's size in yards and the positions are made up.
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

-- ---- the strict Minimap stand-in ------------------------------------------------------------------------------------
local mini = { bad = {}, game_ = false }
local function violation(s) if not mini.game_ then mini.bad[#mini.bad + 1] = s end end
local READS = { GetZoom = true, GetZoomLevels = true, GetWidth = true, GetHeight = true, GetFrameLevel = true, IsVisible = true,
  IsShown = true, GetObjectType = true, GetName = true, GetEffectiveScale = true, GetScale = true, GetCenter = true,
  GetLeft = true, GetTop = true, GetRight = true, GetBottom = true, GetParent = true, GetFrameStrata = true }
local function buildMinimap(o)
  o = o or {}
  local s = { zoom = o.zoom or 0, levels = 6, w = o.w or 198, h = o.h or 198, level = 2, shown = o.shown ~= false,
    junk = o.junk == true }
  mini.s, mini.bad = s, {}
  local J = { "x", nil, -3, "12" }
  local ji = 0
  local function val(v) if s.junk then ji = ji + 1 return J[(ji - 1) % #J + 1] end return v end
  local m = {}
  local fns = {
    GetZoom = function() return val(s.zoom) end, GetZoomLevels = function() return val(s.levels) end,
    GetWidth = function() return val(s.w) end, GetHeight = function() return val(s.h) end,
    GetFrameLevel = function() return val(s.level) end, IsVisible = function() return s.shown end,
    IsShown = function() return s.shown end, GetObjectType = function() return "Minimap" end,
    GetName = function() return "Minimap" end, GetEffectiveScale = function() return 1 end, GetScale = function() return 1 end,
  }
  setmetatable(m, {
    __index = function(_, k)
      if fns[k] then return fns[k] end
      if type(k) ~= "string" then return nil end
      if READS[k] then return function() return nil end end
      return function() violation("Minimap:" .. k) end
    end,
    __newindex = function(tbl, k, v) violation("key written: Minimap." .. tostring(k)) rawset(tbl, k, v) end,
  })
  mini.frame = m
  return m
end
local function guardClean(label)
  t.eq(#mini.bad, 0, label .. ": nothing but getters called on Minimap, no key written (" .. tostring(mini.bad[1]) .. ")")
end

-- a GameTooltip that records
local function tooltip()
  local T = { lines = {}, shown = false }
  function T.SetOwner(self, o) self.owner, self.lines = o, {} end
  function T.ClearLines(self) self.lines = {} end
  function T.AddLine(self, text) self.lines[#self.lines + 1] = text end
  function T.Show(self) self.shown = true end
  function T.Hide(self) self.shown = false end
  return T
end

-- Durotar's size in yards for the stand-in (made up): 5287.5 east-west, 3525 north-south
local WYD, HYD = 5287.5, 3525
-- o.size = "worldSize" (C_Map.GetMapWorldSize) | "corners" (GetWorldPosFromMapPos, plain vectors) | "vector2d" (with
-- CreateVector2D) | "none"; o.noMinimap; o.log; o.quests; o.settings; o.instance; o.indoors; o.rotate ("1"/"0");
-- o.facing; o.shape; o.noTimer; o.minimap (buildMinimap options)
local function boot(o)
  o = o or {}
  client.install()
  _G.UISpecialFrames = {}
  local S = client.state
  if o.log then S.log = o.log end
  for id, f in pairs(o.quests or {}) do S.quests[id] = f end
  _G.Minimap = (not o.noMinimap) and buildMinimap(o.minimap) or nil
  _G.GameTooltip = tooltip()
  _G.InCombatLockdown = function() return S.combat == true end
  S.instance, S.indoors, S.rotate, S.facing, S.shape = o.instance == true, o.indoors == true, o.rotate or "0", o.facing or 0, o.shape
  _G.IsInInstance = function() if S.instance then return true, "party" end return false, "none" end
  _G.IsIndoors = function() return S.indoors == true end
  _G.C_CVar = { GetCVar = function(name) if name == "rotateMinimap" then return S.rotate end end }
  _G.GetPlayerFacing = function() return S.facing end
  _G.GetMinimapShape = S.shape and function() return S.shape end or nil
  _G.UnitPosition = function(u) if u == "player" then return -1234.5, 567.8, 0, 1 end end
  local size = o.size or "worldSize"
  if size == "worldSize" then
    C_Map.GetMapWorldSize = function(id) if id == 1411 then return WYD, HYD end end
  elseif size == "corners" or size == "vector2d" then
    C_Map.GetWorldPosFromMapPos = function(id, v)
      if id ~= 1411 or type(v) ~= "table" then return nil end
      local x, y = v.x, v.y
      if type(v.GetXY) == "function" then x, y = v:GetXY() end
      -- the modern convention: world x runs north (the map's top), world y runs west (the map's left)
      return 1, { x = 1000 - y * HYD, y = 2000 - x * WYD }
    end
    if size == "vector2d" then
      _G.CreateVector2D = function(x, y) S.vec2 = (S.vec2 or 0) + 1 return { x = x, y = y } end
    end
  end
  if o.noTimer then C_Timer.After = nil end
  if o.settings then _G.KoboldsCandleDB = { settings = o.settings } end
  local ok, err = pcall(client.load, dir, files)
  t.ok(ok, "every file loads: " .. tostring(err))
  client.login()
  return _G.KoboldsCandleNS
end

local function near(a, b, eps) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < (eps or 1e-6) end
local function shownMarks(NS)
  local out = {}
  for _, d in ipairs(NS.MiniMarks.view.marks or {}) do if d.frame.shown == true then out[#out + 1] = d end end
  return out
end
local function giverWith(NS, key)
  for _, d in ipairs(NS.MiniMarks.view.marks or {}) do
    if d.kind == "giver" then
      if d.src.key == key then return d end
      for _, k in ipairs(d.src.keys or {}) do if k == key then return d end end
    end
  end
end
local function modelGiver(NS, key)
  for _, g in ipairs((NS.MiniMarks.view.model or {}).givers or {}) do
    if g.key == key then return g end
    for _, k in ipairs(g.keys or {}) do if k == key then return g end end
  end
end
local function said(text) return client.said(text) ~= nil end
-- the status lines in chat, as /candle mini status printed them (the word was removed by M1-055; MM.status stays)
local function miniStatus()
  local NS = _G.KoboldsCandleNS
  for _, l in ipairs(NS.MiniMarks.status()) do NS.print(l) end
end
local function look(NS) return NS.MiniMarks.look("test") end

-- ---- the geometry alone (logic: no frame, no game call) -----------------------------------------------------------
do
  local NS = boot()
  -- the guard itself: a mutating call and a written key on the stand-in are caught; a getter is not
  Minimap:SetZoom(2)
  Minimap.added = true
  local _ = Minimap:GetZoom()
  t.ok(#mini.bad == 2 and mini.bad[1] == "Minimap:SetZoom" and mini.bad[2] == "key written: Minimap.added",
    "the guard catches a mutating call and a written key (" .. table.concat(mini.bad, ", ") .. ")")
  mini.bad = {}
  rawset(Minimap, "added", nil)
  local G = NS.MiniMarks.geo
  local e, n = G.offset(0.5, 0.5, 60, 50, 1000, 500)
  t.ok(near(e, 100) and near(n, 0), "offset: 10 map units east of the character on a 1000 yard wide map = 100 yards east")
  e, n = G.offset(0.5, 0.5, 50, 40, 1000, 500)
  t.ok(near(e, 0) and near(n, 50), "offset: 10 map units up (north) on a 500 yard tall map = 50 yards north")
  local x, y = G.turn(0, 50, math.pi / 2, true)
  t.ok(near(x, 50) and near(y, 0), "turned: facing west (pi / 2), a point to the north is on the right")
  x, y = G.turn(0, 50, math.pi, true)
  t.ok(near(x, 0) and near(y, -50), "turned: facing south, a point to the north is down")
  x, y = G.turn(30, 40, math.pi / 2, false)
  t.ok(x == 30 and y == 40, "not turned: north stays up")
  x, y = G.toPixels(50, 0, 100, 99)
  t.ok(near(x, 49.5) and y == 0, "50 yards with 100 to the edge of a 198 px minimap = 49.5 px")
  t.ok(G.inside(70, 70, 99, "ROUND", 7) == false and G.inside(70, 70, 99, "SQUARE", 7) == true,
    "a corner point: outside a round minimap, inside a square one")
  t.ok(G.inside(0, 91, 99, "ROUND", 7) == true and G.inside(0, 93, 99, "ROUND", 7) == false, "the edge counts half a mark in")
  x, y = G.clamp(300, 400, 99, "ROUND", 7)
  t.ok(near(x, 92 * 0.6) and near(y, 92 * 0.8), "clamped onto the round rim, the same direction")
  x, y = G.clamp(300, 150, 99, "SQUARE", 7)
  t.ok(near(x, 92) and near(y, 46), "clamped onto the square's side")
end

-- ---- marks around the minimap: the place of a known giver at known distances ----------------------------------------
local NS = boot()
local MM = NS.MiniMarks
t.ok(type(MM) == "table" and type(MM.look) == "function", "NS.MiniMarks is set")
t.ok(MM.on() == true, "on by default")
t.ok(MM.ticking() == true and MM.ticker == "C_Timer.After", "a look every 0.2 s from login (C_Timer.After)")
client.tick(0.5)
local v = MM.view
t.ok(v.why == nil and v.zone == "m1411" and v.map == 1411, "Durotar: Candle's zone of the character (" .. tostring(v.why) .. ")")
t.ok(v.size == "C_Map.GetMapWorldSize" and near(v.wYd, WYD) and near(v.hYd, HYD), "the map's size from C_Map.GetMapWorldSize")
t.ok(near(v.radius, 233.33) and v.radiusHow:find("estimate for outdoors zoom 0", 1, true), "zoom 0 outdoors: 233 yards (an estimate)")
t.eq(v.half, 99, "half of a 198 px minimap")
local g0 = modelGiver(NS, "n:3143")
t.ok(g0 ~= nil, "Gornek is in the model")
-- the character two map units south of Gornek's mark: it is 70.5 yards north
local S = client.state
S.pos = { g0.x / 100, g0.y / 100 + 0.02 }
client.tick(0.25)
local gd = giverWith(NS, "n:3143")
local want = 0.02 * HYD * 99 / 233.33
t.ok(gd ~= nil and gd.frame.shown == true, "Gornek's mark is drawn when he is 70 yards away")
if gd then
  local p = gd.frame.point or {}
  t.ok(p[1] == "CENTER" and p[2] == NS.MiniMarks.holder() and p[3] == "CENTER" and near(p[4], 0, 1e-6) and near(p[5], want, 1e-6),
    "straight up, " .. string.format("%.2f", want) .. " px from the centre (" .. tostring(p[4]) .. ", " .. tostring(p[5]) .. ")")
  t.ok(gd.frame.width <= 16 and gd.frame.height <= 16, "a mark's frame is small (" .. tostring(gd.frame.width) .. " px): it covers only its own spot")
  t.ok(gd.frame.parent == NS.MiniMarks.holder() and NS.MiniMarks.holder().parent == Minimap, "frames of ours: marks in our holder, the holder a child of Minimap")
  t.ok(NS.MiniMarks.holder().mouse == false and NS.MiniMarks.holder().allPoints == Minimap, "the holder covers the minimap and takes no mouse")
  t.eq(NS.MiniMarks.holder().frameLevel, 2 + 5, "the holder is 5 levels above the minimap's own (2)")
  t.eq(gd.frame.frameLevel, 7 + 2, "a giver mark is 2 above the holder")
  t.ok(type(gd.how) == "string", "drawn with the maps' mark art (" .. tostring(gd.how) .. ")")
end
-- every mark drawn is inside the minimap, and none is left out that should be in
do
  local ok, all = true, true
  local inCount = 0
  local G = MM.geo
  for _, d in ipairs(shownMarks(NS)) do
    if d.x * d.x + d.y * d.y > (99 - 7) * (99 - 7) + 1e-6 and not d.rim then ok = false end
  end
  for _, g in ipairs(MM.view.model.givers) do
    local e, n = G.offset(S.pos[1], S.pos[2], g.x, g.y, WYD, HYD)
    local x, y = G.toPixels(e, n, 233.33, 99)
    if G.inside(x, y, 99, "ROUND", 7) then inCount = inCount + 1 end
  end
  t.ok(ok, "no mark drawn beyond the edge")
  t.eq(MM.stats().givers, inCount, "every giver of the model inside the minimap is drawn, none outside")
  t.ok(#MM.view.model.givers > MM.stats().givers, "givers further away are not drawn (" .. #MM.view.model.givers .. " in the zone)")
end
-- the zoom: a closer zoom means fewer yards to the edge, so the same 70.5 yards are further out
mini.s.zoom = 3
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and near(gd.frame.point[5], 0.02 * HYD * 99 / 133.33, 1e-6), "zoom 3: 133 yards to the edge, the mark further out")
mini.s.zoom = 5
client.tick(0.25)
t.ok(giverWith(NS, "n:3143") == nil, "zoom 5: 67 yards to the edge, Gornek (70 yards) is not drawn")
mini.s.zoom = 9
client.tick(0.25)
t.ok(near(MM.view.radius, 66.67), "a zoom past the table uses its last value")
mini.s.zoom = 0
S.indoors = true
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and near(MM.view.radius, 150) and near(gd.frame.point[5], 0.02 * HYD * 99 / 150, 1e-6), "indoors: the indoor estimate (150 yards at zoom 0)")
S.indoors = false
-- the owner's own radius for the zoom he is on
mini.s.zoom = 3
client.slash("mini radius 100")
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and near(MM.view.radius, 100) and MM.view.radiusHow:find("yours", 1, true) and near(gd.frame.point[5], 0.02 * HYD * 99 / 100, 1e-6),
  "/candle mini radius 100: outdoors zoom 3 counts as 100 yards")
t.ok(said("outdoors zoom 3 now counts as 100 yards"), "it says what it set")
t.eq(_G.KoboldsCandleDB.settings.miniMarks.radius.o3, 100, "saved as radius.o3")
client.slash("mini radius reset")
client.tick(0.25)
t.ok(near(MM.view.radius, 133.33), "radius reset: the estimate again")
mini.s.zoom = 0
client.tick(0.25)
-- the minimap turned: facing west, Gornek (north) is to the right
S.rotate, S.facing = "1", math.pi / 2
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and MM.view.rotate == true and near(gd.frame.point[4], want, 1e-6) and near(gd.frame.point[5], 0, 1e-6),
  "rotate on, facing west: the mark to the north is on the right (" .. tostring(gd and gd.frame.point[4]) .. ")")
S.facing = math.pi
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and near(gd.frame.point[5], -want, 1e-6), "facing south: it is below")
-- M1: turning, the marks follow the facing every frame (positions only), not once every 0.2 s
do
  local s0 = MM.stats()
  local lag = 0
  for i = 1, 50 do
    S.facing = math.pi + i * 0.05
    client.run(0.02, 0.02)
    local g = giverWith(NS, "n:3143")
    local f = S.facing
    local ex, ey = want * math.sin(f), want * math.cos(f)       -- north (0, want) turned by the facing
    if not (g and g.frame.shown and near(g.frame.point[4], ex, 1e-6) and near(g.frame.point[5], ey, 1e-6)) then lag = lag + 1 end
  end
  local s1 = MM.stats()
  t.eq(lag, 0, "M1: turning 50 frames: the mark is where the facing puts it after every frame (" .. lag .. " behind)")
  t.ok((s1.spins or 0) - (s0.spins or 0) >= 45, "M1: re-placed every frame the facing changed (" .. ((s1.spins or 0) - (s0.spins or 0)) .. ")")
  t.ok(s1.places - s0.places <= 6, "M1: positions only: the full placing still at most 5 a second (" .. (s1.places - s0.places) .. ")")
  t.eq(s1.builds, s0.builds, "M1: turning does not build the model again")
  local s2 = MM.stats()
  client.run(1, 0.02)
  t.eq(MM.stats().spins or 0, s2.spins or 0, "M1: not turning: no per-frame work")
end
-- M1: rotate on but GetPlayerFacing gives no number: nothing drawn (north up would be wrong), and said
S.facing = "x"
client.tick(0.25)
t.ok(#shownMarks(NS) == 0 and tostring(MM.view.why):find("GetPlayerFacing", 1, true) ~= nil,
  "M1: rotate on, no facing: nothing drawn (" .. tostring(MM.view.why) .. ")")
client.chat = {}
miniStatus()
t.ok(said("nothing drawn: ") and said("GetPlayerFacing"), "M1: the status says why")
S.facing = math.pi
S.rotate = "0"
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and near(gd.frame.point[5], want, 1e-6) and MM.view.rotate == false, "rotate off: north up whatever the facing")
-- M3: the indoor table forced by the owner, and the status says which table and what IsIndoors said
client.slash("mini indoors in")
client.tick(0.25)
gd = giverWith(NS, "n:3143")
t.ok(gd and near(MM.view.radius, 150) and MM.view.indoors == true, "M3: /candle mini indoors in: the indoor table while IsIndoors is false")
t.eq(_G.KoboldsCandleDB.settings.miniMarks.indoors, "in", "M3: saved as settings.miniMarks.indoors")
client.chat = {}
miniStatus()
t.ok(said("indoor table (you chose in; IsIndoors() said false)"), "M3: the status names the table and what IsIndoors said")
client.slash("mini radius 55")
t.eq(_G.KoboldsCandleDB.settings.miniMarks.radius.i0, 55, "M3: the owner's radius goes to the place he chose (indoors)")
client.slash("mini radius reset")
S.indoors = true
client.slash("mini indoors out")
client.tick(0.25)
t.ok(near(MM.view.radius, 233.33) and MM.view.indoors == false, "M3: /candle mini indoors out: the outdoor table while IsIndoors is true")
client.slash("mini indoors auto")
client.tick(0.25)
t.ok(near(MM.view.radius, 150), "M3: auto: IsIndoors decides again")
client.chat = {}
miniStatus()
t.ok(said("indoor table (auto: IsIndoors() said true)"), "M3: the status says auto and the answer")
S.indoors = false
_G.KoboldsCandleDB.settings.miniMarks.indoors = "sideways"
client.tick(0.25)
t.ok(_G.KoboldsCandleDB.settings.miniMarks.indoors == nil and near(MM.view.radius, 233.33), "M3: a bad saved value reads as auto and is dropped")
client.slash("mini indoors nonsense")
t.ok(said("/candle mini indoors auto | in | out"), "M3: a bad word gives the usage")
client.tick(0.25)
guardClean("placing")

-- ---- how often: at most 5 a second while moving, nothing while standing still -------------------------------------
do
  local s0 = MM.stats()
  client.tick(5)
  local s1 = MM.stats()
  t.ok(s1.looks - s0.looks >= 24 and s1.places == s0.places and s1.builds == s0.builds,
    "standing still 5 s: " .. (s1.looks - s0.looks) .. " looks, no placing, no model build")
  for i = 1, 100 do
    S.pos = { g0.x / 100 + i * 0.0001, g0.y / 100 + 0.02 }
    client.tick(0.02)
  end
  local s2 = MM.stats()
  t.ok(s2.places - s1.places <= 11 and s2.places - s1.places >= 9, "moving every frame for 2 s: " .. (s2.places - s1.places) .. " placings (at most 5 a second)")
  t.eq(s2.builds, s1.builds, "moving: the model is not built again")
  for _ = 1, 6 do client.fire("QUEST_LOG_UPDATE") end
  client.tick(1)
  local s3 = MM.stats()
  t.ok(s3.builds - s2.builds >= 1 and s3.builds - s2.builds <= 2, "six quest events: the model built again once or twice (" .. (s3.builds - s2.builds) .. ")")
end

-- ---- hover and click ----------------------------------------------------------------------------------------------
gd = giverWith(NS, "n:3143")
if gd then
  gd.frame.scripts.OnEnter(gd.frame)
  local L = GameTooltip.lines
  t.ok(L[1] == table.concat(gd.src.givers, ", ") and L[#L] == NS.MiniMarks.HINT,
    "hover: the maps' giver lines (" .. tostring(L[1]) .. ") and the hint")
  local rows = NS.Marks.giverTip(gd.src, NS.Panel.env(), NS.MiniMarks.HINT)
  t.eq(#L, #rows, "hover: the same rows as Marks.giverTip")
  gd.frame.scripts.OnLeave(gd.frame)
  t.eq(GameTooltip.shown, false, "leaving hides the tooltip")
  gd.frame.scripts.OnClick(gd.frame, "LeftButton")
  t.ok(NS.Window.frame():IsShown() == true and NS.Window.state.zone == "m1411" and type(NS.Window.state.filter) == "table",
    "a click on a giver: Candle's window at that zone, its list showing that giver's quests")
  NS.Window.toggle(false)
  local f0 = NS.Window.state.filter
  gd.frame.scripts.OnClick(gd.frame, "RightButton")
  t.ok(NS.Window.frame():IsShown() ~= true, "a right click does nothing of ours")
end
guardClean("hover and click")

-- ---- the tracked rule (Marks.lua's): an untracked held quest's places do not show; tracked they do ----------------
do
  local LOG = { { header = true, title = "Durotar" }, { id = 788, title = "Cutting Teeth", level = 2 } }
  NS = boot({ log = LOG, quests = { [788] = { title = "Cutting Teeth", level = 2, objectives = {
    { text = "3/12 Mottled Boar slain", type = "monster", numFulfilled = 3, numRequired = 12, finished = false } } } } })
  MM = NS.MiniMarks
  S = client.state
  client.tick(0.25)
  -- the model with the quest tracked, to find one of its places
  NS.Game.track(788, true)
  client.tick(0.25)
  local sp
  for _, s in ipairs(MM.view.model.spots) do if s.quest == 788 then sp = s break end end
  t.ok(sp ~= nil, "a tracked quest's places are in the model")
  NS.Game.track(788, false)
  S.pos = { sp.x / 100, sp.y / 100 + 0.005 }
  client.tick(0.25)
  local n788 = 0
  for _, d in ipairs(shownMarks(NS)) do if d.kind == "spot" and d.src.quest == 788 then n788 = n788 + 1 end end
  t.eq(n788, 0, "untracked: none of its places on the minimap")
  NS.Game.track(788, true)
  client.tick(0.25)
  local spotD
  for _, d in ipairs(shownMarks(NS)) do if d.kind == "spot" and d.src.quest == 788 then n788 = n788 + 1 spotD = spotD or d end end
  t.ok(n788 >= 1, "tracked: its places near the character on the minimap (" .. n788 .. ")")
  if spotD then
    t.eq(spotD.frame.frameLevel, 7 + 1, "a place is 1 above the holder, under the givers")
    t.ok(spotD.frame.width <= 14, "a place's frame is small (" .. tostring(spotD.frame.width) .. ")")
    spotD.frame.scripts.OnEnter(spotD.frame)
    local L = GameTooltip.lines
    local rows = NS.Marks.spotTip(spotD.src, NS.Panel.env())
    t.ok(L[1] == rows[1].text and L[2] == rows[2].text and L[#L] == NS.MiniMarks.SPOT_HINT,
      "hover on a place: the maps' place lines (" .. tostring(L[1]) .. " / " .. tostring(L[2]) .. ") and the hint")
    spotD.frame.scripts.OnLeave(spotD.frame)
    -- a kill (seen in game 2026-12-14): the minimap's own mark, hovered again, says the game's new count
    S.quests[788].objectives[1] = { text = "5/12 Mottled Boar slain", type = "monster", numFulfilled = 5,
      numRequired = 12, finished = false }
    client.fire("QUEST_LOG_UPDATE")
    client.tick(0.5)
    local again
    for _, d in ipairs(shownMarks(NS)) do if d.kind == "spot" and d.src.quest == 788 and not again then again = d end end
    if again then again.frame.scripts.OnEnter(again.frame) end
    local said
    for _, l in ipairs(GameTooltip.lines or {}) do if tostring(l):find("5 / 12", 1, true) then said = true end end
    t.ok(again ~= nil and said == true, "a kill: the minimap's mark says the new count (5 / 12)")
    if again then again.frame.scripts.OnLeave(again.frame) end
    spotD.frame.scripts.OnClick(spotD.frame, "LeftButton")
    t.ok(NS.Window.frame():IsShown() == true and NS.Window.state.open == true and NS.Window.state.sel == 788,
      "a click on a place: Candle's window with that quest open")
  end
  -- the quest open in Candle's window, the character far away: its nearest place on the rim, no other of its places
  mini.s.zoom = 5
  S.pos = { 0.52, 0.10 }
  client.tick(0.25)
  local rims, others = {}, 0
  for _, d in ipairs(shownMarks(NS)) do
    if d.rim then rims[#rims + 1] = d elseif d.kind == "spot" and d.src.quest == 788 then others = others + 1 end
  end
  t.ok(MM.view.open == 788 and #rims == 1 and others == 0, "the open quest far away: one mark on the rim (" .. #rims .. "), no other of its places")
  if rims[1] then
    local r = rims[1]
    local dist = math.sqrt(r.x * r.x + r.y * r.y)
    t.ok(near(dist, 99 - 6, 1e-6), "on the rim: half the minimap less half a place (" .. string.format("%.2f", dist) .. ")")
    -- toward the nearest of its places
    local G, best, bd = MM.geo, nil, nil
    for _, s in ipairs(MM.view.model.spots) do
      if s.quest == 788 then
        local e, n = G.offset(S.pos[1], S.pos[2], s.x, s.y, WYD, HYD)
        if not bd or e * e + n * n < bd then bd, best = e * e + n * n, { e, n } end
      end
    end
    local dot = (r.x * best[1] + r.y * best[2]) / (dist * math.sqrt(bd))
    t.ok(dot > 0.9999, "the rim mark points the way of its nearest place (cos " .. string.format("%.5f", dot) .. ")")
    t.eq(r.frame.frameLevel, 7 + 3, "the rim mark is above the others")
    t.ok(r.how ~= nil, "the rim mark is the same art (" .. tostring(r.how) .. ")")
  end
  NS.Window.toggle(false)
  client.tick(0.25)
  local rimAfter = 0
  for _, d in ipairs(shownMarks(NS)) do if d.rim then rimAfter = rimAfter + 1 end end
  t.eq(rimAfter, 0, "the window closed: no rim mark")
  guardClean("tracked and open")
end

-- ---- the map's size from the corners (C_Map.GetWorldPosFromMapPos), with and without CreateVector2D ----------------
for _, how in ipairs({ "corners", "vector2d" }) do
  NS = boot({ size = how })
  client.tick(0.25)
  local v2 = NS.MiniMarks.view
  t.ok(v2.why == nil and near(v2.wYd, WYD) and near(v2.hYd, HYD) and v2.size:find("GetWorldPosFromMapPos", 1, true),
    how .. ": the map's size from two corners (" .. tostring(v2.size or v2.why) .. ")")
  if how == "vector2d" then t.ok((client.state.vec2 or 0) >= 2 and v2.size:find("CreateVector2D", 1, true), "vectors made with CreateVector2D") end
end

-- ---- nothing drawn, and the status says why -------------------------------------------------------------------------
local function nothing(o, label, why)
  NS = boot(o)
  client.tick(0.25)
  local v3 = NS.MiniMarks.view
  t.ok(#shownMarks(NS) == 0 and tostring(v3.why):find(why, 1, true) ~= nil, label .. ": nothing drawn (" .. tostring(v3.why) .. ")")
  client.chat = {}
  miniStatus()
  t.ok(said("nothing drawn: ") and said(why), label .. ": the status says why")
  guardClean(label)
end
nothing({ instance = true }, "in an instance", "in an instance")
nothing({ size = "none" }, "no map size", "no size for map 1411")
nothing({ noMinimap = true }, "no Minimap", "no Minimap frame")
do
  NS = boot()
  client.state.pos = nil
  client.tick(0.25)
  t.ok(tostring(NS.MiniMarks.view.why):find("no position", 1, true), "no position: nothing drawn (" .. tostring(NS.MiniMarks.view.why) .. ")")
  client.state.pos = { 0.45, 0.12 }
  client.tick(0.25)
  t.ok(NS.MiniMarks.view.why == nil, "the position back: drawn again")
  client.state.instance = true
  client.tick(0.25)
  t.ok(#shownMarks(NS) == 0, "entering an instance hides every mark")
  client.state.instance = false
  client.tick(0.25)
  -- the minimap hidden (by the game or another addon): no work, our frames hide with it
  local s0 = NS.MiniMarks.stats()
  mini.s.shown = false
  client.tick(1)
  t.eq(NS.MiniMarks.stats().places, s0.places, "the minimap hidden: no placing")
  mini.s.shown = true
end

-- ---- the switch, the status, the saved settings ------------------------------------------------------------------
NS = boot()
client.tick(0.25)
do
  local g = modelGiver(NS, "n:3143")
  client.state.pos = { g.x / 100, g.y / 100 + 0.01 }
end
client.tick(0.25)
t.ok(#shownMarks(NS) > 0, "marks drawn near Gornek")
client.slash("mini off")
t.ok(#shownMarks(NS) == 0 and NS.MiniMarks.ticking() == false and _G.KoboldsCandleDB.settings.miniMarks.on == false,
  "/candle mini off: every mark hidden, no more looks, saved")
local l0 = NS.MiniMarks.stats().looks
client.tick(2)
t.eq(NS.MiniMarks.stats().looks, l0, "off: no look in 2 s")
client.slash("mini marks on")
client.tick(0.25)
t.ok(#shownMarks(NS) > 0 and NS.MiniMarks.ticking() == true, "/candle mini marks on (the word marks may be typed): drawn again")
client.chat = {}
miniStatus()
for _, want in ipairs({ "minimap marks: on", "Minimap: found; size 198 x 198", "zoom: GetZoom 0, GetZoomLevels 6",
  "radius used 233.3 yards (estimate for outdoors zoom 0)", "rotate: C_CVar.GetCVar = 0", "where: zone m1411 (map 1411",
  "UnitPosition: -1234.5, 567.8", "map size: 5287.5 x 3525.0 yards (C_Map.GetMapWorldSize)", "instance: IsInInstance false",
  "placed: ", "tracked: ", "work: ", "radius estimates (yards, zoom 0 to 5): outdoors 233.33, 200, 166.67, 133.33, 100, 66.67" }) do
  t.ok(said(want), "status says: " .. want)
end
client.chat = {}
client.slash("mini status")
t.ok(not said("radius estimates"), "/candle mini status is no longer a word (M1-055)")
client.chat = {}
client.slash("mini size 18")
client.tick(0.25)
local any = shownMarks(NS)[1]
t.ok(any and (any.kind ~= "giver" or any.frame.width == 20), "/candle mini size 18: givers 18 px")
client.slash("mini level 9")
client.tick(0.25)
t.eq(NS.MiniMarks.holder().frameLevel, 2 + 9, "/candle mini level 9: 9 above the minimap")
client.slash("mini nonsense")
t.ok(said("/candle mini on | off"), "an unknown word: the help line")
client.slash("mini radius 2")
t.ok(said("type /candle mini radius <yards>"), "a radius out of range is refused")
guardClean("switch and status")
-- junk saved settings read as defaults
NS = boot({ settings = { miniMarks = { on = "yes", radius = { o0 = "x", q5 = 5, o1 = 99, i2 = -4 }, size = 999, level = "x" } } })
client.tick(0.25)
local mmS = _G.KoboldsCandleDB.settings.miniMarks
t.ok(NS.MiniMarks.on() == true and mmS.on == nil, "junk on: the default (on), dropped")
t.ok(mmS.radius.o1 == 99 and mmS.radius.o0 == nil and mmS.radius.q5 == nil and mmS.radius.i2 == nil, "junk radius values dropped, a good one kept")
t.ok(mmS.size == nil and mmS.level == nil, "junk size and level dropped")

-- ---- square minimaps, junk answers, no timer ------------------------------------------------------------------------
NS = boot({ shape = "SQUARE" })
client.tick(0.25)
t.eq(NS.MiniMarks.view.shape, "SQUARE", "GetMinimapShape SQUARE: square")
NS = boot({ shape = "CORNER-TOPLEFT" })
client.tick(0.25)
t.ok(NS.MiniMarks.view.shape == "ROUND" and NS.MiniMarks.view.shapeHow:find("drawn as round", 1, true), "another shape: drawn as round, and said")
NS = boot({ minimap = { junk = true } })
local okJ = pcall(client.tick, 1)
t.ok(okJ and NS.MiniMarks.lastErr == nil, "every Minimap getter answering junk: no error (" .. tostring(NS.MiniMarks.lastErr) .. ")")
client.chat = {}
local okS = pcall(miniStatus)
t.ok(okS and said("minimap marks:"), "status with junk answers runs")
guardClean("junk")
NS = boot({ noTimer = true })
t.ok(NS.MiniMarks.ticker:find("OnUpdate", 1, true) ~= nil, "no C_Timer: an OnUpdate gated to 0.2 s (" .. tostring(NS.MiniMarks.ticker) .. ")")
local lj = NS.MiniMarks.stats().looks
client.run(1, 0.02)
local dl = NS.MiniMarks.stats().looks - lj
t.ok(dl >= 4 and dl <= 6, "no C_Timer: about 5 looks a second (" .. dl .. ")")
-- ---- M7: a look whose state equals the last one's does nothing (no widget call, no allocation of ours) ---------------
local MCALLS = { "SetPoint", "ClearAllPoints", "SetSize", "SetFrameLevel", "Show", "Hide", "SetAlpha", "SetTexture", "SetAtlas",
  "SetVertexColor", "SetTexCoord", "SetText", "SetTextColor" }
local function countOn(objs)
  local c = { n = 0 }
  local seenO = {}
  local function wrap(o, depth)
    if type(o) ~= "table" or seenO[o] or depth > 3 then return end
    seenO[o] = true
    for _, m in ipairs(MCALLS) do
      local orig = o[m]
      if type(orig) == "function" then rawset(o, m, function(...) c.n = c.n + 1 return orig(...) end) end
    end
    for _, v in pairs(o) do if type(v) == "table" and (v.kind or v.frame) then wrap(v, depth + 1) end end
  end
  for _, o in ipairs(objs) do wrap(o, 0) end
  return c
end
local function measureLooks(NS, n)
  if jit then jit.off() jit.flush() end
  collectgarbage("collect")
  collectgarbage("stop")
  local a = collectgarbage("count")
  for _ = 1, n do NS.MiniMarks.look("tick") end
  local b = collectgarbage("count")
  collectgarbage("restart")
  if jit then jit.on() end
  return (b - a) / n
end
do
  NS = boot()
  client.tick(0.25)
  local g = modelGiver(NS, "n:3143")
  client.state.pos = { g.x / 100, g.y / 100 + 0.01 }
  client.tick(0.5)
  t.ok(#shownMarks(NS) > 0, "M7: marks drawn near Gornek")
  local frames = {}
  for _, d in ipairs(NS.MiniMarks.view.marks) do frames[#frames + 1] = d.frame end
  frames[#frames + 1] = NS.MiniMarks.holder()
  local c = countOn(frames)
  local s0 = NS.MiniMarks.stats()
  for _ = 1, 10 do NS.MiniMarks.look("tick") end
  t.eq(c.n, 0, "M7: ten looks standing still: no widget call (" .. c.n .. ")")
  t.eq(NS.MiniMarks.stats().places, s0.places, "M7: no placing")
  -- the model built again with the same result (a quest event): the marks are not touched
  NS.MiniMarks.dirty()
  client.tick(1.2)
  t.ok(NS.MiniMarks.stats().builds > s0.builds, "M7: a quest event builds the model again")
  t.eq(c.n, 0, "M7: an unchanged re-place makes no widget call (" .. c.n .. ")")
  -- the client's own answer is not ours to count: one vector answered every time
  local GP = C_Map.GetPlayerMapPosition
  local still = GP(1411, "player")
  C_Map.GetPlayerMapPosition = function(map, u) if map == 1411 and u == "player" then return still end return GP(map, u) end
  local per = measureLooks(NS, 100)
  C_Map.GetPlayerMapPosition = GP
  io.stdout:write(string.format("mini_mock: idle look, drawn: %.3f KB a look\n", per))
  t.ok(per < 0.05, string.format("M7: an idle look allocates (almost) nothing: %.3f KB a look", per))
  -- in an instance: the first look hides, every later one does nothing
  client.state.instance = true
  client.tick(0.25)
  local v1 = NS.MiniMarks.view
  local per2 = measureLooks(NS, 100)
  io.stdout:write(string.format("mini_mock: idle look, in an instance: %.3f KB a look\n", per2))
  t.ok(per2 < 0.05, string.format("M7: in an instance an idle look allocates (almost) nothing: %.3f KB", per2))
  t.ok(NS.MiniMarks.view == v1, "M7: in an instance the view is not made again on every look")
  client.state.instance = false
  client.tick(0.25)
  t.ok(#shownMarks(NS) > 0, "M7: out of the instance: drawn again")
  -- M8: the minimap hidden: the status says so
  mini.s.shown = false
  client.tick(0.25)
  client.chat = {}
  miniStatus()
  t.ok(said("nothing drawn: the minimap is hidden"), "M8: the minimap hidden: the status says so")
  mini.s.shown = true
  client.tick(0.25)
  t.ok(#shownMarks(NS) > 0, "M8: shown again: drawn again")
  guardClean("idle")
end

-- ---- M11: a frame whose parts cannot be made: not made again on every look ---------------------------------------
do
  NS = boot()
  local nMade = 0
  local CF = _G.CreateFrame
  _G.CreateFrame = function(kind, ...)
    if kind == "Button" then nMade = nMade + 1 end
    return CF(kind, ...)
  end
  NS.Skin.mark = function() error("no mark for the test") end
  local g = modelGiver(NS, "n:3143")
  client.tick(0.25)
  g = g or modelGiver(NS, "n:3143")
  if g then client.state.pos = { g.x / 100, g.y / 100 + 0.01 } end
  for _ = 1, 10 do client.tick(0.2) client.state.pos = { client.state.pos[1] + 0.0001, client.state.pos[2] } end
  _G.CreateFrame = CF
  t.ok(nMade <= 1, "M11: one failed mark frame, not one more on every look (" .. nMade .. ")")
  client.chat = {}
  miniStatus()
  t.ok(said("could not be made"), "M11: the status says the mark frames could not be made")
end

-- no automation: nothing of the game's tracking or quest calls is reached by a look, a hover or the commands
do
  NS = boot()
  local called = {}
  for _, n in ipairs({ "AddQuestWatch", "RemoveQuestWatch" }) do C_QuestLog[n] = function() called[#called + 1] = n end end
  client.tick(2)
  miniStatus()
  for _, d in ipairs(shownMarks(NS)) do d.frame.scripts.OnEnter(d.frame) d.frame.scripts.OnLeave(d.frame) end
  t.eq(#called, 0, "looks, hovers and the status track nothing")
end

t.done("mini_mock")
