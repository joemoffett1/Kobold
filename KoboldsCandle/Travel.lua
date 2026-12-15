-- Kobold's Candle: "Getting there" (NS.Travel; ticket P2-035, notes/travel.md). Says in words how to reach a place:
-- the flight to take, then the walk. Words only: it makes no mark, no arrow and no line on any map.
-- Logic only: no game call. It reads the data addon's flight points, flight routes and map rectangles through
-- NS.DB (DB.flightPoint, DB.flightRoutes, DB.mapWorld, DB.mapLand: the client's own tables) and the character's
-- env (Game.lua): env.taxi = { [node id] = true }, the flight points this character knows (read at a flight
-- master, chars[...].taxi), and env.spot() -> map, x, y, where the character stands (nil when not known).
--
--   NS.Travel.there(dest, env) -> nil | { kind, text, from, to, walk, dir, far }
--       dest = { map = uiMapID, x, y (percent) }. nil when the place cannot be put on the world (no position, a
--       dungeon map) or the data addon has no routes.
--       kind "none"    no flight point read for this character yet: the hint to open a flight map
--            "nocont"  flight points known, none where the place is
--            "fly"     fly to `to` (from `from` when where the character stands is known), then walk
--            "walk"    no flight the character knows gets closer than walking from here
--       from, to = taxi node ids (always ones in env.taxi); walk = yards in a straight line; dir = "north-east";
--       far = true when the character stands on another continent.
--   NS.Travel.line(dest, env) -> the text, or nil
--   NS.Travel.yardsText(n)    -> "450", "1,250"
--
-- Only flight points the character knows are ever named. A flight is offered only to a point that the legs
-- between known points reach from the known point nearest the character (ASSUMED of Forever: a flight goes only
-- through points the character knows, as in the original game; if that is wrong the line names a farther known
-- point than it had to, never an unknown one). Which stops the game takes on the way is its own choice and is not
-- said. Lengths are straight lines on the map, not paths.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local T = NS.Travel or {}
NS.Travel = T

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, sqrt, abs = math.floor, math.sqrt, math.abs

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end

T.LEAD = "Getting there: "
T.NEAR = 60            -- yards: closer than this to the flight master is "a few steps"
T.DIRS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }

local function data()
  local d = NS.DB
  if isTable(d) and isFn(d.flightPoint) and isFn(d.flightRoutes) and isFn(d.mapWorld) then return d end
  return nil
end

-- A map position as a world position: instance, yards north, yards west (the client's axes), or nil.
local function world(d, map, x, y)
  if type(map) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then return nil end
  local ok, i, n, w = pcall(d.mapWorld, map, x, y)
  if ok and type(i) == "number" and type(n) == "number" and type(w) == "number" then return i, n, w end
  return nil
end

local function dist(an, aw, bn, bw) return sqrt((an - bn) ^ 2 + (aw - bw) ^ 2) end

-- The compass word from a to b. North is the first number growing, east the second number shrinking. The eight
-- words split the circle evenly: tan(22.5 degrees) = 0.4142.
local function compass(an, aw, bn, bw)
  local north, east = bn - an, aw - bw
  local a, b = abs(north), abs(east)
  if a == 0 and b == 0 then return nil end
  local ns = north >= 0 and "north" or "south"
  local ew = east >= 0 and "east" or "west"
  if b <= a * 0.4142 then return ns end
  if a <= b * 0.4142 then return ew end
  return ns .. "-" .. ew
end

---"450", "1,250": under 200 to the ten, else to the fifty.
function T.yardsText(n)
  n = tonumber(n) or 0
  local step = n < 200 and 10 or 50
  n = floor(n / step + 0.5) * step
  local s = tostring(n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- The flight points the character knows that have a place: { { id, name, inst, n, w } } in id order. A point the
-- client's table gives to the other faction alone is left out whatever the saved set says (a second guard: the
-- set was once filled by a rule that listed every node).
local function knownNodes(d, taxi, side)
  local ids = {}
  for id, v in pairs(taxi) do
    if type(id) == "number" and v == true then ids[#ids + 1] = id end
  end
  table.sort(ids)
  local out = {}
  for _, id in ipairs(ids) do
    local ok, p = pcall(d.flightPoint, id)
    local other = ok and isTable(p) and (side == "A" or side == "H") and (p.side == "A" or p.side == "H") and p.side ~= side
    if ok and isTable(p) and type(p.name) == "string" and not other then
      local i, n, w = world(d, p.map, p.x, p.y)
      if not i then i, n, w = world(d, p.cmap, p.cx, p.cy) end
      if i then out[#out + 1] = { id = id, name = p.name, inst = i, n = n, w = w } end
    end
  end
  return out, #ids
end

local function nearest(nodes, inst, n, w, allow)
  local best, bestD
  for _, k in ipairs(nodes) do
    if k.inst == inst and (allow == nil or allow[k.id]) then
      local dd = dist(k.n, k.w, n, w)
      if not bestD or dd < bestD then best, bestD = k, dd end
    end
  end
  return best, bestD
end

-- Every known node a flight reaches from `start` over legs whose two ends are both known.
local function reach(d, taxi, start)
  local seen, queue, at = { [start] = true }, { start }, 1
  while queue[at] do
    local ok, legs = pcall(d.flightRoutes, queue[at])
    at = at + 1
    if ok and isTable(legs) then
      for _, l in ipairs(legs) do
        local to = isTable(l) and l.to or nil
        if type(to) == "number" and taxi[to] == true and not seen[to] then
          seen[to] = true
          queue[#queue + 1] = to
        end
      end
    end
  end
  return seen
end

local function walkWords(node, dn, dw)
  local yards = dist(node.n, node.w, dn, dw)
  local dir = compass(node.n, node.w, dn, dw)
  if yards < T.NEAR or not dir then return "; it is a few steps from the flight master.", yards, dir end
  return ", then walk " .. dir .. ", about " .. T.yardsText(yards) .. " yards.", yards, dir
end

local function landName(d, env, map)
  if not isFn(d.mapLand) then return nil end
  local ok, _, land = pcall(d.mapLand, map)
  if not ok or type(land) ~= "number" then return nil end
  if isTable(env) and isFn(env.mapInfo) then
    local okI, info = pcall(env.mapInfo, land)
    if okI and isTable(info) and type(info.name) == "string" and info.name ~= "" then return info.name end
  end
  return nil
end

function T.there(dest, env)
  local d = data()
  if not d or not isTable(dest) then return nil end
  env = isTable(env) and env or {}
  local di, dn, dw = world(d, dest.map, dest.x, dest.y)
  if not di then return nil end

  local taxi = isTable(env.taxi) and env.taxi or {}
  local nodes, nKnown = knownNodes(d, taxi, env.side)
  if nKnown == 0 then
    return { kind = "none", text = T.LEAD .. "open a flight map at a flight master once, so Candle knows your flight points." }
  end
  local land = landName(d, env, dest.map)
  if not nearest(nodes, di, dn, dw) then
    return { kind = "nocont", text = T.LEAD .. "you know no flight point on " .. (land or "that continent") .. " yet." }
  end

  -- where the character stands
  local pi, pn, pw
  if isFn(env.spot) then
    local ok, m, x, y = pcall(env.spot)
    if ok then pi, pn, pw = world(d, m, x, y) end
  end

  if pi and pi == di then
    local direct = dist(pn, pw, dn, dw)
    local dir = compass(pn, pw, dn, dw)
    local from, toFrom = nearest(nodes, pi, pn, pw)
    local to, toDest
    if from then
      local seen = reach(d, taxi, from.id)
      seen[from.id] = nil
      to, toDest = nearest(nodes, di, dn, dw, seen)
    end
    if to and toFrom + toDest < direct then
      local words, yards, wdir = walkWords(to, dn, dw)
      return { kind = "fly", from = from.id, to = to.id, walk = yards, dir = wdir,
        text = T.LEAD .. "fly from " .. from.name .. " to " .. to.name .. words }
    end
    return { kind = "walk", walk = direct, dir = dir,
      text = T.LEAD .. (dir and ("walk " .. dir .. ", about " .. T.yardsText(direct) .. " yards. ") or "you are there. ")
        .. "No flight you know gets you closer." }
  end

  local to = nearest(nodes, di, dn, dw)
  local words, yards, wdir = walkWords(to, dn, dw)
  local far = pi ~= nil
  local lead = T.LEAD
  if far then lead = lead .. "it is on " .. (land or "another continent") .. ". Fly to " else lead = lead .. "fly to " end
  return { kind = "fly", to = to.id, walk = yards, dir = wdir, far = far or nil, text = lead .. to.name .. words }
end

function T.line(dest, env)
  local ok, r = pcall(T.there, dest, env)
  if ok and isTable(r) and type(r.text) == "string" then return r.text end
  return nil
end
