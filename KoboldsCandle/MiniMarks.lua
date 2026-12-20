-- Kobold's Candle: quest marks around the game's minimap (overlay plan stage 3, item T1; notes/minimarks.md).
-- Built 2026-11-20 (wave B, item MINI), off-game tests only: NOTHING of this file is seen in game.
--
-- What shows: exactly what Marks.lua's model says a map shows for the character's own zone (the givers of quests that
-- can be taken "!", the turn-ins ready "?" yellow and in progress grey "?", and the objective places of TRACKED
-- quests: the tracked rule is Marks.lua's, never forked here; the layers are the game's map's saved switches),
-- restricted to what lies inside the minimap. The quest open in Candle's window (while it is shown) has its NEAREST
-- place held on the rim when none of its places is inside (the same art; no arrow). Same art as the maps: Skin.mark
-- for a giver, Skin.badge for a place.
--
-- Our own placement, no library. Both positions are in the zone map's units (PLAN.md 7 records the probe P7:
-- the minimap answers GetZoom, its size 198, GetPlayerFacing, UnitPosition and C_Map.GetWorldPosFromMapPos; rotate
-- off): the character from C_Map.GetPlayerMapPosition(<zone map>, "player") (0..1), each mark from the model (0..100),
-- the map's size in yards from C_Map.GetMapWorldSize when the client has it, else from C_Map.GetWorldPosFromMapPos at
-- the map's two corners (an ASSUMPTION: world x runs north and world y west, as on the modern client; not checked on
-- Forever). The yards the minimap shows from its centre to its edge at each zoom level are ESTIMATES (MM.RADIUS,
-- below); /candle mini radius <yards> sets the owner's own for the zoom and place he stands in.
-- The minimap turned (the rotateMinimap setting "1"): every offset is turned by GetPlayerFacing() (radians, 0 north,
-- counter-clockwise; the probe's answer, the meaning NOT checked on Forever).
--
-- Frames: one holder of ours, a child of Minimap covering it (no mouse), the marks children of the holder; nothing is
-- called on Minimap but getters, nothing written on it, no hook. Square minimaps from other addons: the global
-- GetMinimapShape() when present ("SQUARE"), else round.
-- When work happens: one look every MM.EVERY (0.2) seconds while switched on (a chained C_Timer.After; an OnUpdate
-- gated to the same when the client has no timer). A look reads a few getters and re-places the marks only when the
-- character moved, the zoom, size, shape or rotate setting changed, or the model changed: at most 5 re-placings a
-- second, none while standing still; a look whose state equals the last one's makes no widget call, no string and
-- no table of ours (review M7), and a re-placing touches only what changed. While the minimap turns with the
-- character, an OnUpdate of ours moves the drawn marks every frame the facing changed (positions only, M1); rotate on
-- with no facing number draws nothing. The model (Marks.build) runs again only when the env, the zone, the layers,
-- the open quest or the merge distance changed, or a quest event came (at most every MM.MODEL_WAIT).
-- In an instance (IsInInstance), with the minimap hidden, or when the position, the map's size or the minimap cannot
-- be read: nothing drawn, and MM.status() says why (read by the tests; /candle mini status went 2026-12-13). The indoor or outdoor radius table follows IsIndoors()
-- unless the owner chose (/candle mini indoors auto | in | out, M3).
--
--   NS.MiniMarks.look(why) -> placed | nil, why       one look now (the ticker calls it)
--   NS.MiniMarks.stats() -> { looks, idle, places, builds, created, givers, spots, rim, why }
--   NS.MiniMarks.view = { marks = { drawn ... }, zone, map, radius, half, model, ... }   (tests)
--   NS.MiniMarks.status() -> lines         NS.MiniMarks.command(rest)       /candle mini ...
--   NS.MiniMarks.geo                       the geometry, logic only (offset, turn, toPixels, inside, clamp)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local MM = type(NS.MiniMarks) == "table" and NS.MiniMarks or {}
NS.MiniMarks = MM

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, sqrt, sin, cos, abs, max, min = math.floor, math.sqrt, math.sin, math.cos, math.abs, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function num(v) v = tonumber(v) if v and v == v and v ~= math.huge and v ~= -math.huge then return v end return nil end

MM.EVERY = 0.2               -- seconds between looks: at most 5 re-placings a second
MM.MODEL_WAIT = 1.0          -- quest events: the model again at most once a second
MM.MARK_PX = 14              -- GUESS: a giver mark on the minimap (the maps use 22; the minimap is 198 wide)
MM.SPOT_PX = 12              -- GUESS: an objective badge with its rim (the maps use 17)
MM.GROUP_R = 44              -- (M1-230) spots of one objective closer than this are one badge and small dots
MM.BEADS = 120               -- the most beads of dotted lines on the minimap
MM.LEVEL = 5                 -- GUESS: the holder's frame level above Minimap's own (a group's small dots +1, the
                             -- badges of places +2, givers +3, the rim +4; M1-230: a badge covers another group's line)
MM.CAP = 60                  -- marks drawn at most (givers first)
MM.HINT = "Click: show in Candle"
MM.SPOT_HINT = "Click: open the quest in Candle"
MM.RIM_HINT = "Open in Candle: its nearest place is further away"

-- ESTIMATES, NOT measured on Forever: yards from the minimap's centre to its edge for each zoom level (0 = the widest).
-- Half the diameters the original game's minimap is known to show (outdoors 466.7, 400, 333.3, 266.7, 200, 133.3;
-- indoors 300, 240, 180, 120, 80, 50), as minimap addons ship them; from memory, not from any recorded Forever value.
-- The owner's own value for a zoom (/candle mini radius <yards>) beats these.
MM.RADIUS = {
  outdoor = { [0] = 233.33, 200, 166.67, 133.33, 100, 66.67 },
  indoor = { [0] = 150, 120, 90, 60, 40, 25 },
}

---------------------------------------------------------------------------------------------------------------
-- The geometry (logic only: no frame, no game call)
---------------------------------------------------------------------------------------------------------------

local geo = {}
MM.geo = geo

-- From the character (px, py: 0..1 of the map) to a mark (mx, my: 0..100 of the same map), in yards: east, north.
-- Map x grows to the east, map y to the south.
function geo.offset(px, py, mx, my, wYd, hYd)
  return (mx / 100 - px) * wYd, -(my / 100 - py) * hYd
end

-- Onto the minimap: right, up (yards). rotate: the minimap turns so that the way the character faces is up;
-- facing in radians, 0 = north, counter-clockwise (west = pi / 2).
function geo.turn(e, n, facing, rotate)
  if not rotate or type(facing) ~= "number" then return e, n end
  local c, s = cos(facing), sin(facing)
  return e * c + n * s, -e * s + n * c
end

-- Yards to pixels: the minimap's edge (half its width in px) is radiusYd yards away.
function geo.toPixels(sx, sy, radiusYd, halfPx)
  local k = halfPx / radiusYd
  return sx * k, sy * k
end

-- Inside the minimap: the mark's centre within `half - edge` px of the centre (round) or of each side (square).
function geo.inside(x, y, half, shape, edge)
  local r = half - (edge or 0)
  if r <= 0 then return false end
  if shape == "SQUARE" then return abs(x) <= r and abs(y) <= r end
  return x * x + y * y <= r * r
end

-- The point on the rim (`half - edge` px out) in the direction of (x, y).
function geo.clamp(x, y, half, shape, edge)
  local r = half - (edge or 0)
  if shape == "SQUARE" then
    local m = max(abs(x), abs(y))
    if m <= 0 then return 0, r end
    return x / m * r, y / m * r
  end
  local d = sqrt(x * x + y * y)
  if d <= 0 then return 0, r end
  return x / d * r, y / d * r
end

---------------------------------------------------------------------------------------------------------------
-- Settings (typed readers: junk reads as the default and is dropped)
---------------------------------------------------------------------------------------------------------------

local function settings()
  local s = isFn(NS.settings) and NS.settings() or {}
  if isFn(NS.rdObj) then return NS.rdObj(s, "miniMarks") end
  if not isTable(s.miniMarks) then s.miniMarks = {} end
  return s.miniMarks
end
local function rdBool(t, k, d)
  if isFn(NS.rdBool) then return NS.rdBool(t, k, d) end
  if type(t[k]) ~= "boolean" then return d end
  return t[k]
end
local function rdNum(t, k, d, lo, hi)
  if isFn(NS.rdNum) then return NS.rdNum(t, k, d, lo, hi) end
  local v = t[k]
  if type(v) ~= "number" or v ~= v or v < lo or v > hi then return d end
  return v
end
function MM.on() return rdBool(settings(), "on", true) == true end
local function ownRadii()
  local s = settings()
  local t = isFn(NS.rdObj) and NS.rdObj(s, "radius") or (isTable(s.radius) and s.radius or {})
  for k, v in pairs(t) do
    if type(k) ~= "string" or not k:match("^[oi]%d$") or type(v) ~= "number" or v ~= v or v < 5 or v > 5000 then t[k] = nil end
  end
  return t
end
MM.ownRadii = ownRadii
local function markPx() return rdNum(settings(), "size", MM.MARK_PX, 6, 40) end
local function spotPx() return max(5, floor(markPx() * MM.SPOT_PX / MM.MARK_PX + 0.5)) end
local function levelUp() return rdNum(settings(), "level", MM.LEVEL, 0, 500) end

---------------------------------------------------------------------------------------------------------------
-- Reading the client (getters only, each guarded; what answered is kept for the status)
---------------------------------------------------------------------------------------------------------------

local seen = {}             -- call name -> what it answered last ("missing", "error", a value as text)
MM.seen = seen
-- M7: what a call answered is written down (a string made) only while the status runs (MM.noting); a look of the
-- ticker makes no string and no table of ours.
local noting = false
local function note(name, v) seen[name] = v end

local pathParts = {}
local function gfn(path)
  local parts = pathParts[path]
  if not parts then
    parts = {}
    for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
    pathParts[path] = parts
  end
  local t = _G
  for i = 1, #parts do
    if not isTable(t) then return nil end
    t = rawget(t, parts[i])
  end
  return isFn(t) and t or nil
end
local function gpass(path, ok, ...)
  if not ok then note(path, "error: " .. tostring((...))) return false end
  return true, ...
end
-- a global call: -> ok, results... (false when missing or it raised); no table is made
local function gcall(path, ...)
  local fn = gfn(path)
  if not fn then note(path, "missing") return false end
  return gpass(path, pcall(fn, ...))
end
local function index(o, k) return o[k] end
-- a getter on a frame: -> first result or nil
local function get1(o, m)
  if not isTable(o) then return nil end
  local okF, f = pcall(index, o, m)
  if not okF or not isFn(f) then return nil end
  local ok, v = pcall(f, o)
  if ok then return v end
  return nil
end
local function has(o, m)
  if not isTable(o) then return false end
  local okF, f = pcall(index, o, m)
  return okF and isFn(f)
end

local function minimap()
  local mm = rawget(_G, "Minimap")
  if isTable(mm) then return mm end
  return nil
end
MM.minimap = minimap

local function xyOf(v)
  if not isTable(v) then return nil end
  local x, y
  local okF, f = pcall(index, v, "GetXY")
  if okF and isFn(f) then
    local ok, a, b = pcall(f, v)
    if ok then x, y = a, b end
  end
  if x == nil then
    local ok1, a = pcall(index, v, "x")
    local ok2, b = pcall(index, v, "y")
    if ok1 and ok2 then x, y = a, b end
  end
  return num(x), num(y)
end

-- where the character is on that map, 0..1; nil when the client gives nothing there
local function playerOn(map)
  local ok, pos = gcall("C_Map.GetPlayerMapPosition", map, "player")
  if not ok then return nil end
  local x, y = xyOf(pos)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then
    if noting then note("C_Map.GetPlayerMapPosition", "nothing on map " .. tostring(map)) end
    return nil
  end
  if noting then note("C_Map.GetPlayerMapPosition", string.format("%.4f, %.4f on map %s", x, y, tostring(map))) end
  return x, y
end

-- the map's size in yards: -> width (east-west), height (north-south), how | nil, why
local sizes = {}
local function vec(x, y)
  local mk = gfn("CreateVector2D")
  if mk then
    local ok, v = pcall(mk, x, y)
    if ok and isTable(v) then return v, "CreateVector2D" end
  end
  local v = { x = x, y = y }
  v.GetXY = function(self) return self.x, self.y end
  return v, "a plain { x, y }"
end
local function cornerWorld(map, x, y)
  local v, how = vec(x, y)
  local r = { gcall("C_Map.GetWorldPosFromMapPos", map, v) }
  if not r[1] then return nil, nil, how end
  for i = 2, table.maxn(r) do
    if isTable(r[i]) then
      local a, b = xyOf(r[i])
      if a and b then return a, b, how end
    end
  end
  return nil, nil, how
end
function MM.worldSize(map)
  if type(map) ~= "number" then return nil, "no map" end
  local c = sizes[map]
  if c then return c.w, c.h, c.how end
  local ok, w, h = gcall("C_Map.GetMapWorldSize", map)
  w, h = ok and num(w) or nil, ok and num(h) or nil
  if w and h and w > 1 and h > 1 and w < 200000 and h < 200000 then
    sizes[map] = { w = w, h = h, how = "C_Map.GetMapWorldSize" }
    return w, h, sizes[map].how
  end
  local ax, ay, how = cornerWorld(map, 0, 0)
  local bx, by = cornerWorld(map, 1, 1)
  if ax and bx then
    -- ASSUMED (the modern client's convention, not checked on Forever): world x runs north-south, world y east-west
    local wy, hx = abs(ay - by), abs(ax - bx)
    if wy > 1 and hx > 1 and wy < 200000 and hx < 200000 then
      sizes[map] = { w = wy, h = hx, how = "C_Map.GetWorldPosFromMapPos at two corners (" .. how .. ")" }
      return wy, hx, sizes[map].how
    end
  end
  return nil, "the client gave no size for map " .. map
end
function MM.forgetSizes() sizes = {} end

-- the zoom level and whether the character is indoors
local function zoomNow(mm)
  local z = num(get1(mm, "GetZoom"))
  local n = num(get1(mm, "GetZoomLevels"))
  if noting then
    note("Minimap:GetZoom", z and tostring(z) or (has(mm, "GetZoom") and "no number" or "missing"))
    note("Minimap:GetZoomLevels", n and tostring(n) or (has(mm, "GetZoomLevels") and "no number" or "missing"))
  end
  z = z and floor(z) or 0
  if z < 0 then z = 0 end
  return z, n
end
-- M3: which radius table, indoor or outdoor. IsIndoors() decides unless the owner chose
-- (/candle mini indoors auto | in | out, settings.miniMarks.indoors): the minimap's own indoor state is not
-- readable, and where the two disagree every mark is 1.56 times too near or too far.
-- -> inside (bool), mode ("auto" | "in" | "out"), said (IsIndoors' answer: true / false, nil when missing)
MM.INDOORS = { auto = true, ["in"] = true, out = true }
local function indoorsMode()
  if isFn(NS.rdEnum) then return NS.rdEnum(settings(), "indoors", "auto", MM.INDOORS) end
  local v = settings().indoors
  return MM.INDOORS[v] and v or "auto"
end
local function indoors()
  local mode = indoorsMode()
  local ok, v = gcall("IsIndoors")
  local said = nil
  if ok then said = v == true or v == 1 end
  if noting then note("IsIndoors", ok and tostring(v) or "missing") end
  if mode == "in" then return true, mode, said end
  if mode == "out" then return false, mode, said end
  return said == true, mode, said
end
MM.indoors = indoors
local function indoorsText(inside, mode, said)
  local saidText = said == nil and "IsIndoors missing" or ("IsIndoors() said " .. tostring(said))
  return (inside and "indoor" or "outdoor") .. " table (" .. (mode == "auto" and "auto: " or ("you chose " .. mode .. "; "))
    .. saidText .. (mode == "auto" and said == nil and ", outdoors assumed" or "") .. ")"
end
-- -> yards, where from
function MM.radiusFor(zoom, inside)
  local key = (inside and "i" or "o") .. tostring(zoom)
  local own = ownRadii()[key]
  if own then return own, "yours (" .. key .. ")" end
  local t = inside and MM.RADIUS.indoor or MM.RADIUS.outdoor
  local r = t[zoom]
  if not r then
    local top = 0
    for k in pairs(t) do if k > top then top = k end end
    r = t[min(zoom, top)] or t[0]
  end
  return r, "estimate for " .. (inside and "indoors" or "outdoors") .. " zoom " .. zoom
end
local function rotating()
  local ok, v = gcall("C_CVar.GetCVar", "rotateMinimap")
  local how = "C_CVar.GetCVar"
  if not ok or v == nil then ok, v = gcall("GetCVar", "rotateMinimap") how = "GetCVar" end
  if not ok or v == nil then return false, "not known (no CVar call answered: north up assumed)" end
  if noting then note("rotateMinimap", how .. " = " .. tostring(v)) end
  return v == "1" or v == 1 or v == true, nil
end
local function facingNow()
  local ok, v = gcall("GetPlayerFacing")
  v = ok and num(v) or nil
  if ok and noting then note("GetPlayerFacing", v and string.format("%.3f", v) or "no number") end
  return v
end
local function shapeOf()
  local ok, v = gcall("GetMinimapShape")
  if not ok or type(v) ~= "string" then return "ROUND", "round (no GetMinimapShape)" end
  if noting then note("GetMinimapShape", v) end
  if v == "SQUARE" then return "SQUARE", "SQUARE (GetMinimapShape)" end
  if v == "ROUND" then return "ROUND", "ROUND (GetMinimapShape)" end
  if not noting then return "ROUND", "another shape (GetMinimapShape): drawn as round" end
  return "ROUND", v .. " (GetMinimapShape; only ROUND and SQUARE are known here: drawn as round)"
end
local function inInstance()
  local ok, inside, kind = gcall("IsInInstance")
  if not ok then return false end
  if noting then note("IsInInstance", tostring(inside) .. (kind and (", " .. tostring(kind)) or "")) end
  return inside == true or inside == 1
end

---------------------------------------------------------------------------------------------------------------
-- What to draw: Marks.lua's model for the character's own zone
---------------------------------------------------------------------------------------------------------------

local function env()
  local P = NS.Panel
  if isTable(P) and isFn(P.env) then
    local ok, e = pcall(P.env)
    if ok and isTable(e) then return e end
  end
  return {}
end
local function hereZone(e)
  local Mo = NS.Model
  if not (isTable(Mo) and isFn(Mo.hereZone)) then return nil end
  local ok, k = pcall(Mo.hereZone, e)
  if ok and type(k) == "string" then return k end
  return nil
end
local function zoneMap(key, e)
  local d = NS.DB
  if isTable(d) and isFn(d.zone) then
    local ok, z = pcall(d.zone, key, e.side)
    if ok and isTable(z) and type(z.map) == "number" then return z.map end
  end
  return tonumber(tostring(key):match("^m(%d+)$"))
end
-- The game's map's layer switches. WorldMap.layers makes a new table on every call, so (M7) the answer is kept and
-- asked again only after WorldMap says its settings changed, a quest event, or 2 seconds.
local layersKept, layersAt = false, -1
local function layers(t)
  if layersKept and t and t - layersAt < 2 and t >= layersAt then return layersKept end
  local W = NS.WorldMap
  local l = nil
  if isTable(W) and isFn(W.layers) then
    local ok, v = pcall(W.layers, "game")
    if ok and isTable(v) then l = v end
  end
  l = l or NS.Marks.defaults("game")
  layersKept, layersAt = l, t or -1
  return l
end
local function forgetLayers() layersKept = false end
local function layerSig(l)
  local t = {}
  for _, d in ipairs(NS.Marks.LAYERS) do t[#t + 1] = d.key .. "=" .. tostring(l[d.key] == true) end
  return table.concat(t, ",")
end
-- the quest open in Candle's window while it is shown
local function openQuest()
  local WMk = NS.WorldMarks
  if isTable(WMk) and isFn(WMk.openQuest) then
    local ok, id = pcall(WMk.openQuest)
    if ok then return type(id) == "number" and id or nil end
  end
  local W = NS.Window
  local st = isTable(W) and W.state or nil
  if not (isTable(st) and st.open == true and type(st.sel) == "number") then return nil end
  local f = isTable(W) and isFn(W.frame) and W.frame() or nil
  if isTable(f) and get1(f, "IsShown") == true then return st.sel end
  return nil
end
MM.openQuest = openQuest
local function logOrder(e)
  if isTable(e.logOrder) then return e.logOrder end
  local W = NS.WorldMap
  if isTable(W) and isTable(W.adapter) and isFn(W.adapter.logOrder) then
    local ok, o = pcall(W.adapter.logOrder)
    if ok and isTable(o) then return o end
  end
  return nil
end
local function envVersion()
  if not isFn(NS.envVersion) then return 0 end
  local ok, v = pcall(NS.envVersion)
  if ok and v ~= nil then return v end
  return 0
end

---------------------------------------------------------------------------------------------------------------
-- Frames: one holder (a child of Minimap, no mouse), one pool of marks (a frame is a giver or a place)
---------------------------------------------------------------------------------------------------------------

local holder = false
local holderLv, holderOn = false, false
local pool = {}
local info = setmetatable({}, { __mode = "k" })   -- frame -> its parts and what it shows (never written on a frame)
local stats = { looks = 0, idle = 0, places = 0, builds = 0, created = 0, givers = 0, spots = 0, rim = 0, why = false }
local pass = { done = 0, refused = 0, waiting = 0, noCall = 0 }
MM.view = { marks = {} }

function MM.stats()
  return { looks = stats.looks, idle = stats.idle, places = stats.places, builds = stats.builds, created = stats.created,
    givers = stats.givers, spots = stats.spots, rim = stats.rim, why = stats.why or nil, pool = #pool, spins = stats.spins or 0,
    pass = { done = pass.done, refused = pass.refused, waiting = pass.waiting, noCall = pass.noCall } }
end

local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function tip(owner, rows) pcall(NS.Skin.tipShow, owner, rows) end
local function untip() pcall(NS.Skin.tipHide) end

local function inCombat()
  local fn = rawget(_G, "InCombatLockdown")
  if not isFn(fn) then return nil end
  local ok, v = pcall(fn)
  if not ok then return nil end
  return v == true
end
-- the right button passes to the minimap where the client lets it, never asked in combat (as WorldMarks, GM2)
local passWait = setmetatable({}, { __mode = "k" })
local function passRight(b)
  local fn = b.SetPassThroughButtons
  if not isFn(fn) then pass.noCall = pass.noCall + 1 return end
  if inCombat() == true then
    if not passWait[b] then passWait[b] = true pass.waiting = pass.waiting + 1 end
    return
  end
  if passWait[b] then passWait[b] = nil pass.waiting = pass.waiting - 1 end
  if pcall(fn, b, "RightButton") then pass.done = pass.done + 1 else pass.refused = pass.refused + 1 end
end
local function passLater()
  if pass.waiting <= 0 or inCombat() == true then return end
  local list = {}
  for b in pairs(passWait) do list[#list + 1] = b end
  for _, b in ipairs(list) do passRight(b) end
end

local function hideFrame(f)
  local fi = info[f]
  if not fi then call(f, "Hide") return end
  if fi.on ~= false then call(f, "Hide") fi.on = false end
  fi.drawn = false
end
local function hideAll()
  for _, f in ipairs(pool) do hideFrame(f) end
  stats.givers, stats.spots, stats.rim = 0, 0, 0
  MM.view = { marks = {}, why = stats.why or nil }
end

local function makeHolder(mm)
  if holder then return holder end
  if not isFn(CreateFrame) then return nil end
  local ok, h = pcall(CreateFrame, "Frame", "KoboldsCandleMiniMarks", mm)
  if not ok or not isTable(h) then return nil end
  call(h, "SetAllPoints", mm)
  call(h, "EnableMouse", false)
  holder = h
  return h
end
MM.holder = function() return holder or nil end

local function levelBase(mm)
  local l = num(get1(mm, "GetFrameLevel")) or 1
  return floor(l) + levelUp()
end

-- M11: a mark whose parts (Skin.mark, Skin.badge) cannot be made is hidden and no other is made for the rest of the
-- session (the status says why), instead of one more frame on every look.
MM.broken = false
local function frameAt(i)
  local f = pool[i]
  if f then return f end
  if MM.broken then return nil end
  local ok, b = pcall(CreateFrame, "Button", nil, holder)
  if not ok or not isTable(b) then MM.broken = "CreateFrame: " .. tostring(b) return nil end
  stats.created = stats.created + 1
  local fi = { role = false, drawn = false, on = nil }     -- on: not known yet (shown the first time it is placed)
  local okP, err = pcall(function()
    fi.mark = NS.Skin.mark(b)
    call(fi.mark.frame, "SetPoint", "CENTER", b, "CENTER", 0, 0)
    fi.badge = NS.Skin.badge(b)
    fi.badge:Hide()
  end)
  if not okP or not isTable(fi.mark) or not isTable(fi.badge) then
    MM.broken = "the mark's parts: " .. tostring(okP and "Skin.mark / Skin.badge gave nothing" or err)
    call(b, "Hide")
    return nil
  end
  info[b] = fi
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  passRight(b)
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if button ~= nil and button ~= "LeftButton" then return end
      if fi.drawn then MM.open(fi.drawn) end
    end)
    b:SetScript("OnEnter", function(me)
      if fi.drawn then tip(me, MM.tipOf(fi.drawn)) end
    end)
    b:SetScript("OnLeave", function() untip() end)
  end
  pool[i] = b
  return b
end

local function asGiver(f)
  local fi = info[f]
  if fi.role ~= "giver" then
    fi.role = "giver"
    fi.badge:Hide()
    call(fi.mark.frame, "Show")
    fi.look1, fi.look2, fi.lookPx = false, false, false      -- dressed again below
  end
  return fi
end
local function asSpot(f)
  local fi = info[f]
  if fi.role ~= "spot" then
    fi.role = "spot"
    call(fi.mark.frame, "Hide")
    fi.look1, fi.look2, fi.lookPx = false, false, false
  end
  return fi
end
-- two colours the same (a table of r, g, b or a tone's name)
local function sameColour(a, b)
  if a == b then return true end
  if isTable(a) and isTable(b) then return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4] end
  return false
end

---------------------------------------------------------------------------------------------------------------
-- Hover and click (the model's lines, as on the maps)
---------------------------------------------------------------------------------------------------------------

local function ink(tone)
  local WMk = NS.WorldMarks
  if isTable(WMk) and isFn(WMk.ink) then return WMk.ink(tone) end
  local Sk = NS.Skin
  if tone == "dim" then return Sk.C.dim end
  if isTable(tone) then return tone end
  if type(tone) == "string" then return Sk.colour(tone) end
  return nil
end
function MM.tipOf(d)
  local Mk, e = NS.Marks, env()
  local rows
  if d.kind == "pin" then
    rows = {}
    for _, text in ipairs(NS.Pins.tip(d.src)) do rows[#rows + 1] = { text = text } end
    return rows
  end
  if d.kind == "giver" then rows = Mk.giverTip(d.src, e, d.rim and MM.RIM_HINT or MM.HINT)
  else
    rows = Mk.spotTip(d.src, e)
    rows[#rows + 1] = { text = d.rim and MM.RIM_HINT or MM.SPOT_HINT, tone = "dim" }
  end
  return Mk.ink(rows, ink)
end

-- A giver: Candle's window at that zone showing that giver's quests (as a mark on the game's map does,
-- WorldMap.openMarker). A place: Candle's window with that quest open.
function MM.open(d)
  if not isTable(d) or d.kind == 'pin' then return nil end
  local W = NS.Window
  if d.kind == "giver" then
    local s = d.src
    local mk = { key = s.key, keys = s.keys, ids = s.ids, name = s.name, givers = s.givers }
    local WM = NS.WorldMap
    if isTable(WM) and isFn(WM.openMarker) then return WM.openMarker(mk, d.zone) end
    if not (isTable(W) and isFn(W.toggle) and isTable(W.state)) then return nil end
    if d.zone then W.state:setZone(d.zone, "pick") end
    local ok, shown = pcall(W.toggle, true, true)
    if not ok or shown == false then return nil end
    W.state:filterMarker(mk)
    return "window"
  end
  if not (isTable(W) and isFn(W.toggle) and isTable(W.state) and type(d.src.quest) == "number") then return nil end
  W.state:openQuest(d.src.quest, d.zone)
  local ok, shown = pcall(W.toggle, true, true)
  if not ok or shown == false then return nil end
  return "quest"
end

---------------------------------------------------------------------------------------------------------------
-- The look: read, rebuild the model when it changed, re-place when anything moved
---------------------------------------------------------------------------------------------------------------

local model = { at = -1, dirty = true, m = nil, zone = nil, map = nil }
-- M7: what the model and the last placing were made from, kept as plain values and compared one by one (no string
-- or table is made to compare). lastSig = false forces the next look to place.
local last = { zone = false, map = false, env = false, open = false, merge = false, lay = {},
  px = false, py = false, zoom = false, inside = false, rot = false, facing = false, w = false, h = false, shape = false,
  radius = false, mPx = false, level = false }
-- Saved pins share the placement budget. Re-read only after a move or pin change.
local hovered
function MM.hoverQuest(id)
  hovered = id
  for _, d in ipairs(MM.view.marks) do
    if d.kind == "spot" then info[d.frame].badge:Ring(id and id == d.src.quest or false) end
  end
end
local lastSig = false
if NS.Pins and isFn(NS.Pins.onChange) then NS.Pins.onChange(function() lastSig = false end) end
MM.lastWhy = false
local spinStart, spinStop      -- the per-frame turning (M1), below

local function now()
  local fn = rawget(_G, "GetTime")
  if isFn(fn) then
    local ok, v = pcall(fn)
    if ok and type(v) == "number" then return v end
  end
  return 0
end

-- Nothing can be drawn: hide everything once; a later look with the same reason does nothing at all (M7)
local cannotWhy = false
local function cannot(why)
  if cannotWhy == why and MM.view.why == why then return nil, why end
  if spinStop then spinStop() end
  hideAll()
  stats.why = why
  MM.view.why = why
  lastSig = false
  cannotWhy = why
  return nil, why
end

local function layersSame(l)
  for _, d in ipairs(NS.Marks.LAYERS) do
    if (l[d.key] == true) ~= (last.lay[d.key] == true) then return false end
  end
  return true
end
local function keepLayers(l)
  for _, d in ipairs(NS.Marks.LAYERS) do last.lay[d.key] = l[d.key] == true end
end

local function place(why)
  stats.looks = stats.looks + 1
  if not MM.on() then return cannot("switched off") end
  local mm = minimap()
  if not mm then return cannot("no Minimap frame") end
  if not isFn(CreateFrame) or not isTable(NS.Skin) or not isTable(NS.Marks) then return cannot("the drawing kit is missing") end
  local vis = get1(mm, "IsVisible")
  if vis == nil then vis = get1(mm, "IsShown") end
  -- M8: hidden: our frames hide with it (children); the view and the status say so
  if vis == false then return cannot("the minimap is hidden") end
  if inInstance() then return cannot("in an instance") end
  local e = env()
  local zone = hereZone(e)
  if not zone then return cannot("not in a zone Candle has (map " .. tostring(e.map) .. ")") end
  local map = zoneMap(zone, e)
  local px, py = playerOn(map)
  if not px then return cannot("the client gives no position on map " .. tostring(map)) end
  local wYd, hYd, sizeHow = MM.worldSize(map)
  if not wYd then return cannot(hYd or "the map's size is not known") end
  local w, h = num(get1(mm, "GetWidth")), num(get1(mm, "GetHeight"))
  if not w or w <= 0 then return cannot("the minimap has no width yet") end
  local half = min(w, (h and h > 0) and h or w) / 2
  local zoom = zoomNow(mm)
  local inside = indoors()
  local radius, radiusHow = MM.radiusFor(zoom, inside)
  local rot = rotating()
  local facing = rot and facingNow() or nil
  -- M1: a turned minimap with no facing: north-up marks would point the wrong way, so none is drawn
  if rot and not facing then
    return cannot("the minimap turns with you (rotateMinimap) but GetPlayerFacing gives no number: marks would point the wrong way")
  end
  local shape, shapeHow = shapeOf()
  local open = openQuest()
  local lay = layers(now())
  local h0 = makeHolder(mm)
  if not h0 then return cannot("no frame of ours could be made") end
  passLater()
  -- the model: again when what it is built from changed
  local mPx = markPx()
  local merge = floor((mPx + 2) * radius / half / wYd * 100 * 100 + 0.5) / 100
  local ev = envVersion()
  local sameModel = model.m ~= nil and last.zone == zone and last.map == map and last.env == ev and last.open == (open or false)
    and last.merge == merge and layersSame(lay)
  local t = now()
  local rebuilt = false
  if not sameModel or (model.dirty and t - model.at >= MM.MODEL_WAIT) then
    local okB, m = pcall(NS.Marks.build, zone, e, { merge = merge, layers = lay, map = map, open = open,
      order = logOrder(e), cap = 300 })
    if not okB or not isTable(m) then return cannot("Marks.build failed: " .. tostring(m)) end
    model.at, model.dirty, model.m, model.zone, model.map = t, false, m, zone, map
    last.zone, last.map, last.env, last.open, last.merge = zone, map, ev, open or false, merge
    keepLayers(lay)
    stats.builds = stats.builds + 1
    rebuilt = true
  end
  -- the placing: again when anything it reads moved. A round minimap that turns is turned every frame by the
  -- spinner (M1), so the facing alone does not call for a placing here; a square one is placed again (what is
  -- inside its corners changes as it turns).
  local lv = levelUp()
  local facingMatters = rot and (shape ~= "ROUND" or not MM.spinning())
  local still = lastSig and cannotWhy == false and last.px == px and last.py == py and last.zoom == zoom
    and last.inside == inside and last.rot == rot and last.w == w and last.h == h and last.shape == shape
    and last.radius == radius and last.mPx == mPx and last.level == lv and (not facingMatters or last.facing == facing)
  if not rebuilt and still then
    if rot and last.facing ~= facing and MM.spinning() then MM.spin() return nil, "turned" end   -- positions only
    stats.idle = stats.idle + 1
    return nil, "still"
  end
  lastSig, cannotWhy = true, false
  last.px, last.py, last.zoom, last.inside, last.rot, last.facing, last.w, last.h, last.shape, last.radius, last.mPx,
    last.level = px, py, zoom, inside, rot, facing or false, w, h, shape, radius, mPx, lv
  stats.places = stats.places + 1
  local m = model.m
  local sPx = spotPx()
  local base = levelBase(mm)
  if holderLv ~= base then call(h0, "SetFrameLevel", base) holderLv = base end
  if not holderOn then call(h0, "Show") holderOn = true end
  local G = geo
  local function at(x, y)
    local ex, ny = G.offset(px, py, x, y, wYd, hYd)
    local sx, sy = G.turn(ex, ny, facing, rot)
    local qx, qy = G.toPixels(sx, sy, radius, half)
    return qx, qy, ex * ex + ny * ny, ex, ny
  end
  local drawn = { marks = {}, zone = zone, map = map, px = px, py = py, radius = radius, radiusHow = radiusHow, half = half,
    zoom = zoom, indoors = inside, rotate = rot, facing = facing, shape = shape, shapeHow = shapeHow, size = sizeHow,
    wYd = wYd, hYd = hYd, open = open, model = m, merge = merge, level = base }
  local n = 0
  -- M7: each widget call only when what it sets changed (size, look, level, place, shown)
  local function put(kind, src, x, y, rim, ex, ny)
    if n >= MM.CAP then return false end
    local f = frameAt(n + 1)
    if not f then return false end
    n = n + 1
    local edgeOf = kind == "pin" and mPx or kind == "giver" and mPx / 2 or sPx / 2
    local d = { kind = kind, src = src, x = x, y = y, rim = rim == true, zone = zone, frame = f, e = ex, n = ny, edge = edgeOf }
    local fi, size, lvl = info[f]
    if fi.role == "pin" and kind ~= "pin" then call(fi.pin, "Hide") call(f, "SetMouseClickEnabled", true) end
    if kind == "pin" then
      size, lvl = mPx, base
      if not fi.pin then
        local ok, pin = pcall(CreateFrame, "Frame", nil, f)
        if not ok then n = n - 1 return false end
        fi.pin = pin
      end
      fi.badge:Hide()
      call(fi.mark.frame, "Hide")
      fi.role, fi.how = "pin", src.kind
      call(f, "SetMouseClickEnabled", false)
      call(f, "SetMouseMotionEnabled", true)
      NS.Pins.dress(fi.pin, src, size, f, size / 2, size / 2)
    elseif kind == "giver" then
      fi = asGiver(f)
      size, lvl = mPx + 2, base + (rim and 4 or 3)
      if fi.look1 ~= src.mark or not sameColour(fi.look2, src.colour) or fi.lookPx ~= mPx then
        fi.how = fi.mark:Set(src.mark, src.colour, mPx)
        fi.mark:SetCount(nil)
        fi.look1, fi.look2, fi.lookPx = src.mark, src.colour, mPx
      end
    else
      fi = asSpot(f)
      size, lvl = sPx, nil                         -- its level comes with its group, once every mark is placed
      if fi.look1 ~= src.kind or not sameColour(fi.look2, src.colour) or fi.lookPx ~= sPx then
        fi.how = fi.badge:Set(src.kind, src.colour, sPx)
        fi.look1, fi.look2, fi.lookPx = src.kind, src.colour, sPx
      end
      d.initial = m.initials and m.initials[src.quest]
    end
    d.how = fi.how
    if fi.size ~= size then call(f, "SetSize", size, size) fi.size = size end
    if lvl and fi.lv ~= lvl then call(f, "SetFrameLevel", lvl) fi.lv = lvl end
    if fi.x ~= x or fi.y ~= y then
      call(f, "ClearAllPoints")
      call(f, "SetPoint", "CENTER", h0, "CENTER", x, y)
      fi.x, fi.y = x, y
    end
    if fi.on ~= true then call(f, "Show") fi.on = true end
    fi.drawn = d
    drawn.marks[#drawn.marks + 1] = d
    return true
  end
  local edge = mPx / 2
  local ng, ns = 0, 0
  local openShown, nearest = false, nil
  local function consider(kind, src, isOpen)
    local x, y, d2, ex, ny = at(src.x, src.y)
    if G.inside(x, y, half, shape, kind == "giver" and edge or sPx / 2) then
      if put(kind, src, x, y, false, ex, ny) then
        if kind == "giver" then ng = ng + 1 else ns = ns + 1 end
        if isOpen then openShown = true end
      end
    elseif isOpen and (not nearest or d2 < nearest.d2) then
      nearest = { kind = kind, src = src, x = x, y = y, d2 = d2, e = ex, n = ny }
    end
  end
  local function hasId(ids, id)
    for _, v in ipairs(ids or {}) do if v == id then return true end end
    return false
  end
  for _, g in ipairs(m.givers or {}) do consider("giver", g, open ~= nil and hasId(g.ids, open)) end
  for _, s in ipairs(m.spots or {}) do consider("spot", s, open ~= nil and s.quest == open) end
  -- the open quest's nearest place on the rim, when none of its places is inside (no arrow: the same mark)
  local rim = 0
  if open and not openShown and nearest then
    local rx, ry = G.clamp(nearest.x, nearest.y, half, shape, nearest.kind == "giver" and edge or sPx / 2)
    if put(nearest.kind, nearest.src, rx, ry, true, nearest.e, nearest.n) then rim = 1 end
  end
  if NS.Pins and isFn(NS.Pins.onMap) and n < MM.CAP then
    local pins = NS.Pins.onMap(map)
    -- One nearby place per subject before spending remaining slots on repeats.
    local more = {}
    for _, pin in ipairs(pins) do
      local seen = false
      for _, p in ipairs(NS.Pins.spotsOf(pin)) do
        local x, y, _, ex, ny = at(p[1], p[2])
        if G.inside(x, y, half, shape, mPx) then
          if seen then more[#more + 1] = { pin, x, y, ex, ny }
          else put("pin", pin, x, y, false, ex, ny) seen = true end
        end
        if n >= MM.CAP then break end
      end
      if n >= MM.CAP then break end
    end
    for _, p in ipairs(more) do
      if not put("pin", p[1], p[2], p[3], false, p[4], p[5]) then break end
    end
  end
  -- (M1-230, the owner's chosen picture) The groups, once every mark has its place: the nearby spots of one objective
  -- are ONE badge and small dots, a pinned subject's one badge and small squares; a dotted line only where there is
  -- room for a bead between a dot and its badge. A dotted line has a fixed bearing, so while the minimap turns every
  -- spot keeps its whole badge. A badge told the same thing as last time lays nothing out (the marks move together
  -- as the character walks).
  do
    local Mk, K = NS.Marks, NS.Skin
    local spots, spotAt, pins, pinAt = {}, {}, {}, {}
    for _, d in ipairs(drawn.marks) do
      if d.kind == "spot" then
        spotAt[#spotAt + 1] = d
        spots[#spots + 1] = { x = d.x, y = d.y,
          key = (not rot and not d.rim and d.initial) and Mk.groupKey(d.src.quest, d.src.objective, d.src.kind) or nil,
          halfW = d.initial and #d.initial > 1 and K.flagBox(sPx, #d.initial) / 2 or nil }
      elseif d.kind == "pin" and NS.Pins.SYMBOL[d.src.kind] then
        pinAt[#pinAt + 1] = d
        pins[#pins + 1] = { x = d.x, y = d.y, key = (not rot) and d.src.id or nil }
      end
    end
    local grouped = { badges = 0, dots = 0, beads = 0 }
    if #spots > 0 then
      local fw, fh = K.flagBox(sPx)
      local out = Mk.grouping(spots, { radius = MM.GROUP_R, halfW = fw / 2, halfH = fh / 2, from = 6, step = 5,
        budget = MM.BEADS })
      for i, d in ipairs(spotAt) do
        local fi = info[d.frame]
        fi.badge:Group(d.initial, out[i] or nil)
        fi.badge:Ring(hovered ~= nil and hovered == d.src.quest)
        -- a badge one level above the small dots and their lines; told only when it changes
        local lvl = base + (d.rim and 4 or (out[i] and 1 or 2))
        if fi.lv ~= lvl then call(d.frame, "SetFrameLevel", lvl) fi.lv = lvl end
        if out[i] then grouped.dots, grouped.beads = grouped.dots + 1, grouped.beads + #out[i].dots
        else grouped.badges = grouped.badges + 1 end
      end
    end
    if #pins > 0 then
      local out = Mk.grouping(pins, { radius = MM.GROUP_R, halfW = mPx * 0.85, halfH = mPx / 2, from = 6, step = 5,
        budget = MM.BEADS })
      for i, d in ipairs(pinAt) do NS.Pins.group(info[d.frame].pin, d.src, out[i] or nil) end
    end
    drawn.grouped = grouped
  end
  for i = n + 1, #pool do hideFrame(pool[i]) end
  stats.givers, stats.spots, stats.rim, stats.why = ng, ns, rim, why or "look"
  drawn.why = nil
  MM.view = drawn
  if rot and n > 0 then spinStart(facing) else spinStop() end
  return n
end

---------------------------------------------------------------------------------------------------------------
-- M1: the turning minimap. While rotate is on and marks are drawn, an OnUpdate of ours reads the facing every frame
-- and, when it changed, moves the drawn marks to where the new facing puts them (their offsets in yards were kept at
-- the placing): positions only, no model build, no table or string made. A mark turned past a square minimap's
-- corner is hidden until the next look places it again.
---------------------------------------------------------------------------------------------------------------

local spinner = false
local spinOn, spinFacing = false, false
stats.spins = 0
local function spin()
  if not spinOn then return end
  local fn = rawget(_G, "GetPlayerFacing")
  if not isFn(fn) then return end
  local ok, f = pcall(fn)
  f = ok and num(f) or nil
  if not f then model.dirty, lastSig = true, false return end   -- the look says why
  if f == spinFacing then return end
  spinFacing = f
  local v = MM.view
  local half, radius = v.half, v.radius
  if not (half and radius and radius > 0) then return end
  stats.spins = stats.spins + 1
  local c, s, k = cos(f), sin(f), half / radius
  local h0 = holder
  for _, d in ipairs(v.marks) do
    local e, n = d.e, d.n
    if e and n then
      local x, y = (e * c + n * s) * k, (-e * s + n * c) * k
      if d.rim then x, y = geo.clamp(x, y, half, v.shape, d.edge) end
      local fi = info[d.frame]
      if fi then
        if not d.rim and not geo.inside(x, y, half, v.shape, d.edge) then
          if fi.on then call(d.frame, "Hide") fi.on = false end
        else
          if fi.x ~= x or fi.y ~= y then
            call(d.frame, "ClearAllPoints")
            call(d.frame, "SetPoint", "CENTER", h0, "CENTER", x, y)
            fi.x, fi.y = x, y
          end
          if not fi.on then call(d.frame, "Show") fi.on = true end
        end
      end
      d.x, d.y = x, y
    end
  end
  v.facing, last.facing = f, f
end
function spinStart(facing)
  spinFacing = facing or false
  if spinOn then return end
  if not spinner then
    if not isFn(CreateFrame) then return end
    local ok, fr = pcall(CreateFrame, "Frame")
    if not ok or not isTable(fr) then return end
    spinner = fr
  end
  if not isFn(spinner.SetScript) then return end
  spinOn = true
  spinner:SetScript("OnUpdate", spin)
end
function spinStop()
  if not spinOn then return end
  spinOn = false
  if spinner and isFn(spinner.SetScript) then spinner:SetScript("OnUpdate", nil) end
end
function MM.spinning() return spinOn end
MM.spin = spin

function MM.look(why)
  local ok, r, r2 = pcall(place, why)
  if not ok then
    MM.lastErr = tostring(r)
    pcall(hideAll)
    stats.why = "failed: " .. tostring(r)
    lastSig = false
    return nil, tostring(r)
  end
  return r, r2
end

-- the model again soon (quest events, a layer switched, a track change): at the next look, at most every MODEL_WAIT
function MM.dirty() model.dirty = true forgetLayers() end

---------------------------------------------------------------------------------------------------------------
-- The ticker: one look every MM.EVERY seconds while switched on
---------------------------------------------------------------------------------------------------------------

local gen = 0
local ticking = false
local driver = false
MM.ticker = "none"
local function startTicking()
  if ticking then return end
  ticking = true
  gen = gen + 1
  local mine = gen
  local function tick()
    if mine ~= gen or not ticking then return end
    MM.look("tick")
    if not (isFn(NS.after) and NS.after(MM.EVERY, tick)) then ticking = false end
  end
  if isFn(NS.after) and NS.after(MM.EVERY, tick) then MM.ticker = "C_Timer.After" return end
  -- no timer: an OnUpdate on a frame of ours, gated to MM.EVERY
  if not driver and isFn(CreateFrame) then
    local ok, d = pcall(CreateFrame, "Frame")
    if ok and isTable(d) then driver = d end
  end
  if driver and isFn(driver.SetScript) then
    local since = 0
    driver:SetScript("OnUpdate", function(_, dt)
      since = since + (tonumber(dt) or 0)
      if since < MM.EVERY then return end
      since = 0
      MM.look("tick")
    end)
    MM.ticker = "OnUpdate, gated to " .. MM.EVERY .. " s"
  else
    ticking = false
    MM.ticker = "none (no timer, no frame)"
  end
end
local function stopTicking()
  ticking = false
  gen = gen + 1
  if driver and isFn(driver.SetScript) then driver:SetScript("OnUpdate", nil) end
end
MM.ticking = function() return ticking end

function MM.set(on)
  settings().on = on == true
  if on then
    model.dirty, lastSig = true, false
    startTicking()
    MM.look("switched on")
  else
    stopTicking()
    spinStop()
    hideAll()
    stats.why = "switched off"
    cannotWhy = false
  end
end

---------------------------------------------------------------------------------------------------------------
-- /candle mini
---------------------------------------------------------------------------------------------------------------

local function radiusTable(t)
  local parts = {}
  for z = 0, 5 do parts[#parts + 1] = tostring(t[z]) end
  return table.concat(parts, ", ")
end

function MM.status()
  noting = true
  local ok, L = pcall(MM.statusLines)
  noting = false
  if not ok then return { "minimap marks: the status failed: " .. tostring(L) } end
  return L
end

function MM.statusLines()
  local L = {}
  local function say(s) L[#L + 1] = s end
  MM.look("status")
  local v, s = MM.view, MM.stats()
  say("minimap marks: " .. (MM.on() and "on" or "off") .. " (/candle mini on | off; looks: " .. MM.ticker .. ").")
  local mm = minimap()
  if not mm then
    say("Minimap: not found (no global Minimap frame): nothing can be drawn.")
  else
    local w, h = num(get1(mm, "GetWidth")), num(get1(mm, "GetHeight"))
    say("Minimap: found; size " .. tostring(w) .. " x " .. tostring(h) .. "; frame level " ..
      tostring(num(get1(mm, "GetFrameLevel"))) .. " (ours at +" .. levelUp() .. ", a guess); shape " ..
      select(2, shapeOf()) .. ".")
    local z, n = zoomNow(mm)
    local inside, mode, saidIn = indoors()
    local r, how = MM.radiusFor(z, inside)
    say("zoom: GetZoom " .. tostring(seen["Minimap:GetZoom"]) .. ", GetZoomLevels " .. tostring(seen["Minimap:GetZoomLevels"])
      .. "; " .. indoorsText(inside, mode, saidIn) .. " (/candle mini indoors auto | in | out); radius used "
      .. string.format("%.1f", r) .. " yards (" .. how .. ").")
    local rot, rwhy = rotating()
    say("rotate: " .. (rwhy or (tostring(seen["rotateMinimap"]) .. (rot and " (turns with you)" or " (north up)")))
      .. "; GetPlayerFacing " .. (function() local f = facingNow() return f and string.format("%.3f", f) or tostring(seen["GetPlayerFacing"]) end)()
      .. (rot and ("; turned every frame the facing changes (" .. (stats.spins or 0) .. " so far" .. (MM.spinning() and ", on now" or "") .. ")") or "") .. ".")
  end
  if MM.broken then
    say("mark frames could not be made (" .. tostring(MM.broken) .. "): none is made again until /reload.")
  end
  local e = env()
  local zone = hereZone(e)
  local map = zone and zoneMap(zone, e) or nil
  if map then playerOn(map) end
  say("where: zone " .. tostring(zone) .. " (map " .. tostring(map) .. ", the character's map " .. tostring(e.map)
    .. "); C_Map.GetPlayerMapPosition " .. tostring(seen["C_Map.GetPlayerMapPosition"] or "not asked") .. ".")
  local okU, a, b = gcall("UnitPosition", "player")
  say("UnitPosition: " .. (okU and (tostring(a) .. ", " .. tostring(b)) or tostring(seen["UnitPosition"])) .. " (read for the record; not used).")
  if map then
    local wYd, hYd, how = MM.worldSize(map)
    say("map size: " .. (wYd and (string.format("%.1f x %.1f yards (", wYd, hYd) .. how .. ")") or tostring(hYd))
      .. "; C_Map.GetMapWorldSize " .. tostring(seen["C_Map.GetMapWorldSize"] or "answered") .. ", C_Map.GetWorldPosFromMapPos "
      .. tostring(seen["C_Map.GetWorldPosFromMapPos"] or (wYd and "answered" or "not asked")) .. ".")
  end
  inInstance()
  say("instance: IsInInstance " .. tostring(seen["IsInInstance"] or "not asked") .. ".")
  if v.why then
    say("nothing drawn: " .. tostring(v.why) .. ".")
  else
    local m = v.model or {}
    say("placed: " .. s.givers .. " givers, " .. s.spots .. " places" .. (s.rim > 0 and ", the open quest's nearest place on the rim" or "")
      .. " (of " .. #(m.givers or {}) .. " givers and " .. #(m.spots or {}) .. " places in the zone; open quest " .. tostring(v.open) .. ").")
  end
  local tr = NS.Marks.tracking(e)
  say("tracked: " .. (tr.known and (tr.n .. " of " .. tr.held .. " held quests (" .. tostring(tr.src) .. ")") or "not known (every held quest's places show)") .. ".")
  say("work: " .. s.looks .. " looks (" .. s.idle .. " with nothing moved), " .. s.places .. " placings, " .. s.builds
    .. " model builds, " .. s.created .. " frames made; mark " .. markPx() .. " px, place " .. spotPx() .. " px (guesses).")
  local own = ownRadii()
  local keys = {}
  for k, val in pairs(own) do keys[#keys + 1] = k .. " " .. val end
  table.sort(keys)
  say("radius estimates (yards, zoom 0 to 5): outdoors " .. radiusTable(MM.RADIUS.outdoor) .. "; indoors "
    .. radiusTable(MM.RADIUS.indoor) .. "; yours: " .. (#keys > 0 and table.concat(keys, ", ") or "none") .. ".")
  if MM.lastErr then say("last error: " .. tostring(MM.lastErr)) end
  return L
end

local HELP = "/candle mini on | off | radius <yards> | radius reset | indoors auto | in | out | size <px> | level <n>"
function MM.command(rest)
  rest = tostring(rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  rest = rest:gsub("^marks%s*", "")
  local word, arg = rest:match("^(%S*)%s*(.-)$")
  local function say(s) NS.print(s) end
  if word == "on" or word == "off" then
    MM.set(word == "on")
    say("minimap marks: " .. word .. ".")
    return
  end
  if word == "" then
    -- the switch only (the status lines, /candle mini status, were removed on 2026-12-13, M1-055)
    say("minimap marks: " .. (MM.on() and "on" or "off") .. ". " .. HELP .. ".")
    return
  end
  if word == "radius" then
    if arg == "reset" then
      settings().radius = {}
      lastSig, model.dirty = false, true
      say("minimap marks: your radius values are cleared; the estimates are used.")
      MM.look("radius")
      return
    end
    local r = tonumber(arg)
    local mm = minimap()
    if not r or r < 5 or r > 5000 then say("minimap marks: type /candle mini radius <yards> (5 to 5000) for the zoom you are on now.") return end
    local z = mm and zoomNow(mm) or 0
    local inside = indoors()
    local key = (inside and "i" or "o") .. z
    ownRadii()[key] = r
    lastSig, model.dirty = false, true
    say("minimap marks: " .. (inside and "indoors" or "outdoors") .. " zoom " .. z .. " now counts as " .. r .. " yards to the edge (" .. key .. ").")
    MM.look("radius")
    return
  end
  if word == "indoors" then
    if not MM.INDOORS[arg] then
      say("minimap marks: /candle mini indoors auto | in | out (now " .. indoorsMode() .. "): which radius table, "
        .. "auto = as IsIndoors() says.")
      return
    end
    settings().indoors = arg
    lastSig, model.dirty = false, true
    local inside, mode, saidIn = indoors()
    say("minimap marks: " .. indoorsText(inside, mode, saidIn) .. ".")
    MM.look("indoors")
    return
  end
  if word == "size" then
    local p = tonumber(arg)
    if not p or p < 6 or p > 40 then say("minimap marks: type /candle mini size <px> (6 to 40); now " .. markPx() .. ".") return end
    settings().size = p
    lastSig, model.dirty = false, true
    say("minimap marks: marks " .. p .. " px, places " .. spotPx() .. " px.")
    MM.look("size")
    return
  end
  if word == "level" then
    local l = tonumber(arg)
    if not l or l < 0 or l > 500 then say("minimap marks: type /candle mini level <n> (0 to 500): our frames' level above the minimap's; now " .. levelUp() .. ".") return end
    settings().level = floor(l)
    lastSig = false
    say("minimap marks: drawn " .. floor(l) .. " levels above the minimap.")
    MM.look("level")
    return
  end
  say("minimap marks: " .. HELP .. ".")
end

if isFn(NS.command) then
  NS.command("mini", function(rest) MM.command(rest) end, "on | off | radius <yards>: Candle's marks on the minimap")
end

-- quest events and changes of what the model reads: the model again at the next look (coalesced there)
do
  if isFn(NS.on) then
    for _, ev in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_WATCH_LIST_CHANGED",
      "PLAYER_LEVEL_UP", "UPDATE_FACTION", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
      pcall(NS.on, ev, function() MM.dirty() end)
    end
    pcall(NS.on, "PLAYER_REGEN_ENABLED", function() passLater() end)
  end
  local W = NS.WorldMap
  if isTable(W) and isFn(W.listen) then
    pcall(W.listen, function(why) if why == "settings" then MM.dirty() end end)
  end
  if isFn(NS.onStart) then
    pcall(NS.onStart, function() if MM.on() then startTicking() end end)
  end
end
