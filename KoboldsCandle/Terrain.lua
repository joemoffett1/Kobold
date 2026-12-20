-- Kobold's Candle: the detailed map's arithmetic (ticket P2-031 step 3; notes/terrain-map-plan.md sections 2, 3
-- and 5; notes/terrain.md says how the drawing uses it). LOGIC ONLY: no frame, no game call, no data read. The map
-- widget (CandleMap.lua) hands in numbers and draws what comes back.
--
-- A zone here is its rectangle in the world's own yards, as the data addon gives it (DB.mapWorld at the map's top
-- left and bottom right): north grows up the map, west grows to the LEFT. A map point is a fraction 0..1 of the
-- zone's map, x across from the left, y down from the top.
--
--   Terrain.zone(continent, northTop, westLeft, northBottom, westRight) -> zone | nil
--   Terrain.maxZoom(zone, boxW)                 the deepest zoom step for this zone in a map box boxW wide
--   Terrain.zoomStep(z, delta, max)             the next step in (delta > 0) or out, never past max
--   Terrain.detail(zone, z, boxW, layerW)       true when the ground pieces replace the painted map at zoom z
--   Terrain.switchZoom(zone, boxW, layerW)      the first step at which they do, or nil
--   Terrain.squares(zone, z, cx, cy)            the ground squares on screen -> c0, c1, r0, r1 (inclusive)
--   Terrain.pieces(zone, z, cx, cy, fileOf)     those with a file, nearest the middle first, at most MAX_PIECES
--                                               -> { { key, col, row, file, fx, fy, fw, fh } }, c0, c1, r0, r1, cut
--   Terrain.caves(list, zone, z, cx, cy, skip)  the caves to draw -> { { cave, alpha, fx, fy, fw, fh } }, cut
--   Terrain.picture(zone, p)                    one cave picture's square on the map -> fx, fy, fw, fh
--   Terrain.painted(list, zone, z, cx, cy)      the painted cave maps to draw -> { { map, alpha, fx, fy, fw, fh } }
--   Terrain.point(zone, north, west)            a world position on the zone's map -> fx, fy
--   Terrain.newPool(max), Terrain.assign(pool, keys) -> fresh, unused     which piece keeps its texture
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local T = type(NS.Terrain) == "table" and NS.Terrain or {}
NS.Terrain = T

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

T.SQUARE = 1600 / 3          -- one ground square, yards (seen in game 2026-11-26, P2-031-D5: the rule below is right)
T.PIECE_PX = 256             -- a ground piece's own width in pixels
-- today's seven steps, then the same 1.25 rhythm on (plan section 2)
T.STEPS = { 1, 1.25, 1.6, 2, 2.5, 3.2, 4, 5, 6.4, 8, 10, 12.8, 16, 20, 25, 32, 40, 50, 64 }
T.BASE_MAX = 4               -- the deepest zoom without the detailed ground (today's)
T.MIN_VIEW = 150             -- the deepest step still shows this many yards across
-- The widest canvas seen drawn, clipped and dragged in game: the probe's box (512) times 64 (P2-031-D9, 2026-11-26).
-- No step that would make the map's canvas wider is offered. One number: raise it when a wider one has been seen.
T.MAX_CANVAS = 32768
T.MAX_ACROSS = 6             -- detail only when this many squares or fewer span the view
T.STRETCH = 1.25             -- ... and the painted map is stretched past this many times its own size
T.MAX_PIECES = 64            -- ground pieces at once (64 dragged at a mean 12.6 ms a frame, P2-031-D10)
T.MAX_CAVE_PICTURES = 200
T.MAX_PAINTED = 4            -- painted cave maps at once (twelve tiles each)
T.FILL_PER_FRAME = 12        -- pictures set in one frame: 64 in one frame cost one frame of about 60 ms (D9, D10)
T.CAVE_APPEARS, T.CAVE_FULL = 4, 2   -- a cave starts to show when the view is 4 times its longer side, whole at 2
-- A cave shorter than this is faded as if it were this long, so that the smallest caves (half of the 248 are under
-- 75 yards) are whole at the deepest zoom of any zone (a view of 150 to 187 yards). Agent's call, not the plan's.
T.CAVE_MIN_SIDE = 94
T.OVERLAP = 0.2              -- two painted maps sharing more than this of the smaller one's box are floors of one cave

local function num(x) return type(x) == "number" and x == x end

---A zone's rectangle. nil unless it is a real rectangle on continent 0 or 1.
function T.zone(continent, northTop, westLeft, northBottom, westRight)
  if not (num(continent) and num(northTop) and num(westLeft) and num(northBottom) and num(westRight)) then return nil end
  local w, h = westLeft - westRight, northTop - northBottom
  if w <= 0 or h <= 0 then return nil end
  return { continent = continent, n0 = northTop, w0 = westLeft, w = w, h = h }
end

---The deepest zoom step: the last one whose view is still MIN_VIEW yards across and whose canvas is no wider than
---MAX_CANVAS; never less than today's 4.
function T.maxZoom(zone, boxW)
  local best = T.BASE_MAX
  if type(zone) ~= "table" or not num(boxW) or boxW <= 0 then return best end
  for _, s in ipairs(T.STEPS) do
    if s > best and zone.w / s >= T.MIN_VIEW and boxW * s <= T.MAX_CANVAS then best = s end
  end
  return best
end

---The next step from z: delta > 0 one step in, < 0 one step out; never past cap (default: the last step).
function T.zoomStep(z, delta, cap)
  z = tonumber(z) or 1
  delta = tonumber(delta) or 0
  local S = T.STEPS
  cap = tonumber(cap) or S[#S]
  if delta > 0 then
    for _, s in ipairs(S) do
      if s > z + 1e-6 then
        if s > cap + 1e-6 then return min(z, cap) end
        return s
      end
    end
    return min(z, cap)
  elseif delta < 0 then
    for i = #S, 1, -1 do if S[i] < z - 1e-6 then return S[i] end end
    return S[1]
  end
  return z
end

---Do the ground pieces replace the painted map? Never at 1x (the whole map is today's map).
function T.detail(zone, z, boxW, layerW)
  if type(zone) ~= "table" or not (num(z) and num(boxW) and num(layerW)) or layerW <= 0 then return false end
  if z <= 1 + 1e-6 then return false end
  local across = zone.w / z / T.SQUARE
  local stretch = boxW * z / layerW
  return across <= T.MAX_ACROSS and stretch > T.STRETCH
end

---The first step at which the ground pieces are drawn, or nil when no step of this zone gets there.
function T.switchZoom(zone, boxW, layerW)
  local cap = T.maxZoom(zone, boxW)
  for _, s in ipairs(T.STEPS) do
    if s > cap then break end
    if T.detail(zone, s, boxW, layerW) then return s end
  end
  return nil
end

-- the part shown, as map fractions -> left, right, top, bottom
local function shown(z, cx, cy)
  local h = 0.5 / max(1, z)
  return cx - h, cx + h, cy - h, cy + h
end

---The ground squares that overlap the part shown: columns run east, rows south (column = floor(32 - west / SQUARE),
---row = floor(32 - north / SQUARE)). The part shown never leaves the zone (the map clamps its centre), and the
---answer is cut to the zone's rectangle as well. -> c0, c1, r0, r1
function T.squares(zone, z, cx, cy)
  local l, r, t, b = shown(z, cx, cy)
  l, t, r, b = max(0, l), max(0, t), min(1, r), min(1, b)
  local S, eps = T.SQUARE, 1e-9
  local c0 = floor(32 - (zone.w0 - l * zone.w) / S + eps)
  local c1 = ceil(32 - (zone.w0 - r * zone.w) / S - eps) - 1
  local r0 = floor(32 - (zone.n0 - t * zone.h) / S + eps)
  local r1 = ceil(32 - (zone.n0 - b * zone.h) / S - eps) - 1
  if c1 < c0 then c1 = c0 end
  if r1 < r0 then r1 = r0 end
  return c0, c1, r0, r1
end

---One square's place on the zone's map, as fractions -> fx, fy (its top left), fw, fh
function T.squareBox(zone, col, row)
  local S = T.SQUARE
  return (zone.w0 - (32 - col) * S) / zone.w, (zone.n0 - (32 - row) * S) / zone.h, S / zone.w, S / zone.h
end

---A world position on the zone's map -> fx, fy (outside 0..1: off the map)
function T.point(zone, north, west)
  return (zone.w0 - west) / zone.w, (zone.n0 - north) / zone.h
end

---One key for a square of a continent (a pool is shared by every zone the map shows)
function T.squareKey(continent, col, row) return continent * 4096 + col * 64 + row end

---The ground pieces to draw. fileOf(col, row) -> the square's file number or nil (no ground there: nothing is
---drawn, the painted map shows through). Nearest the middle of the view first; past MAX_PIECES the farthest are
---left out and counted. -> list, c0, c1, r0, r1, cut
function T.pieces(zone, z, cx, cy, fileOf)
  local c0, c1, r0, r1 = T.squares(zone, z, cx, cy)
  local list = {}
  for row = r0, r1 do
    for col = c0, c1 do
      local file = fileOf(col, row)
      if type(file) == "number" then
        local fx, fy, fw, fh = T.squareBox(zone, col, row)
        local dx, dy = (fx + fw / 2 - cx) * zone.w, (fy + fh / 2 - cy) * zone.h
        list[#list + 1] = { key = T.squareKey(zone.continent, col, row), col = col, row = row, file = file,
                            fx = fx, fy = fy, fw = fw, fh = fh, d = dx * dx + dy * dy }
      end
    end
  end
  table.sort(list, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.key < b.key end)
  local cut = 0
  while #list > T.MAX_PIECES do list[#list] = nil cut = cut + 1 end
  return list, c0, c1, r0, r1, cut
end

-- a box { north0, west0, north1, west1 } (north0 < north1, west0 < west1) as map fractions -> fx, fy, fw, fh
local function boxOn(zone, c)
  return (zone.w0 - c.west1) / zone.w, (zone.n0 - c.north1) / zone.h, (c.west1 - c.west0) / zone.w,
    (c.north1 - c.north0) / zone.h
end
T.boxOn = boxOn

---How strongly a cave of this longer side shows at zoom z: 0 (not yet) .. 1 (whole).
function T.caveAlpha(zone, z, side)
  local view = zone.w / max(1, z)
  local ratio = view / max(side, T.CAVE_MIN_SIDE)
  local a = (T.CAVE_APPEARS - ratio) / (T.CAVE_APPEARS - T.CAVE_FULL)
  if a < 0 then return 0 elseif a > 1 then return 1 end
  return a
end

local function longer(c) return max(c.north1 - c.north0, c.west1 - c.west0) end

-- is the box near the part shown (one ground square of margin: the set is worked out again only when the view
-- crosses into a new row or column of squares, and it cannot move farther than that in between)
local function near(zone, c, z, cx, cy)
  local l, r, t, b = shown(z, cx, cy)
  local mx, my = T.SQUARE / zone.w, T.SQUARE / zone.h
  local fx, fy, fw, fh = boxOn(zone, c)
  return fx + fw >= l - mx and fx <= r + mx and fy + fh >= t - my and fy <= b + my
end

local function overlap(a, b)
  if a.continent ~= b.continent then return 0 end
  local dn = min(a.north1, b.north1) - max(a.north0, b.north0)
  local dw = min(a.west1, b.west1) - max(a.west0, b.west0)
  if dn <= 0 or dw <= 0 then return 0 end
  local sa = (a.north1 - a.north0) * (a.west1 - a.west0)
  local sb = (b.north1 - b.north0) * (b.west1 - b.west0)
  local s = min(sa, sb)
  if s <= 0 then return 0 end
  return dn * dw / s
end
T.overlap = overlap

-- M1-118. No pixels are available here. Undo the shared rotation and remove the transparent
-- margins of each square. Reject separate groups, nearly coincident rooms and stacks of
-- five interiors (four corners can meet at an ordinary seam). A quarter yard allows for rounding.
-- Mixed rotations and files flagged by the data are left as outlines pending confirmation.
function T.caveIssue(cave, flagged)
  local pics = cave.pictures
  if not pics or #pics == 0 then return "gap" end
  local first, boxes, eps = pics[1], {}, 0.25
  local s, c = math.sin(first.turn), math.cos(first.turn)
  for i, p in ipairs(pics) do
    if flagged and flagged(p.file) then return "flag" end
    if p.turn ~= first.turn then return "mixed" end
    local x, y = first.west - p.west, first.north - p.north
    local l, b = x * c - y * s - p.side / 2, x * s + y * c + p.side / 2
    local w, h = p.side / p.u1, p.side / (1 - p.v0)
    for _, q in ipairs(boxes) do
      if w == q.w and h == q.h and math.abs(q.l-l) < w * 0.1 and math.abs(q.b-b) < h * 0.1 then return "stack" end
    end
    boxes[i] = { l = l, r = l + w, t = b - h, b = b, w = w, h = h }
  end
  local connected = { boxes[1] }
  boxes[1].seen = true
  for i = 1, #boxes do
    local a = connected[i]
    if not a then return "gap" end
    for _, b in ipairs(boxes) do
      local dx, dy = min(a.r, b.r) - max(a.l, b.l), min(a.b, b.b) - max(a.t, b.t)
      if not b.seen and min(dx, dy) >= -eps and max(dx, dy) > eps then
        b.seen = true
        connected[#connected + 1] = b
      end
    end
  end
  -- The top left of every common intersection is on one left edge and one top edge.
  if #boxes >= 5 then
    for _, a in ipairs(boxes) do
      for _, b in ipairs(boxes) do
        if a.t <= b.t and b.t < a.b and b.l <= a.l and a.l < b.r then
          local depth = 0
          for _, q in ipairs(boxes) do
            if q.l <= a.l and q.r > a.l + eps and q.t <= b.t and q.b > b.t + eps then
              depth = depth + 1
              if depth == 5 then return "stack" end
            end
          end
        end
      end
    end
  end
end

-- Build once per map. Keep the hit rectangles and the list safe to draw separate from
-- the database's shared records. A small cave near a painted one's edge gets first pick.
function T.caveAreas(zone, caves, maps, allMaps, flagged)
  local areas, checked = {}, {}
  local function add(c)
    local x, y, w, h = boxOn(zone, c)
    local a = { cave = c, name = c.name or "Cave", side = longer(c),
      rect = { l = max(0, x), r = min(1, x+w), t = max(0, y), b = min(1, y+h) } }
    areas[#areas + 1] = a
    return a
  end
  for _, c in ipairs(caves) do
    local a = add(c)
    a.issue = T.caveIssue(c, flagged)
    if not a.issue then checked[#checked + 1] = c end
  end
  -- One target for all floors. The lower levels can extend beyond the painted first one.
  local groups = {}
  for _, c in ipairs(maps) do
    local a = groups[c.map]
    if a then
      local x, y, w, h = boxOn(zone, c)
      local r = a.rect
      r.l, r.r = max(0, min(r.l, x)), min(1, max(r.r, x+w))
      r.t, r.b = max(0, min(r.t, y)), min(1, max(r.b, y+h))
    else
      a = add(c)
      a.floors = {}
      for _, f in ipairs(allMaps) do
        if c.name == f.name and overlap(c, f) > T.OVERLAP then
          a.floors[#a.floors + 1] = f
          groups[f.map] = a
        end
      end
      if #a.floors == 0 then a.floors[1] = c end
    end
  end
  return areas, checked
end

-- A cave uses the same 3:2 canvas and numbered floors as a painted dungeon. Minimap pieces
-- keep their world scale in both axes. Leave a margin around the cave for its outline.
function T.caveArt(area, index, back)
  local c, floors = area.cave, area.floors
  local a = { cave = area, name = area.name, floor = index, floors = floors and #floors or 1,
    returnTo = back, tiles = {}, note = area.name .. "  ·  Right-click to return" }
  if floors then
    a.art, a.tiles = "cave:" .. floors[1].map, floors[index].tiles
  else
    a.art = "pictures:" .. c.id
    local l, r, t, b = c.west1, c.west0, c.north1, c.north0
    -- The source box can clip a room. Fit the whole turned squares in the separate view.
    if not area.issue then
      for _, p in ipairs(c.pictures) do
        local half = p.side * (math.abs(math.sin(p.turn)) + math.abs(math.cos(p.turn))) / 2
        l, r = max(l, p.west+half), min(r, p.west-half)
        t, b = max(t, p.north+half), min(b, p.north-half)
      end
    end
    local w = max(l-r, (t-b) * 1.5) * 1.1
    a.bounds = { w = w, h = w / 1.5, w0 = (l+r+w) / 2, n0 = (t+b+w / 1.5) / 2 }
    if area.issue then a.note = "Cave outline only. The rooms may not join. Right-click to return." end
  end
  return a
end

local function centreDist(zone, c, cx, cy)
  local fx, fy, fw, fh = boxOn(zone, c)
  local dx, dy = (fx + fw / 2 - cx) * zone.w, (fy + fh / 2 - cy) * zone.h
  return dx * dx + dy * dy
end

---The painted cave maps to draw: on this continent, near the part shown, showing at all at this zoom; nearest the
---middle first, at most MAX_PAINTED. Of maps that lie over each other (the floors of one cave) only the first in
---the list is drawn: a flat map cannot show two floors in one place. -> { { map = record, alpha, fx, fy, fw, fh } }
function T.painted(list, zone, z, cx, cy)
  local out, kept = {}, {}
  for _, c in ipairs(list or {}) do
    if c.continent == zone.continent then
      local floorOf = false
      for _, k in ipairs(kept) do if overlap(k, c) > T.OVERLAP then floorOf = true break end end
      if not floorOf then
        kept[#kept + 1] = c
        local a = T.caveAlpha(zone, z, longer(c))
        if a > 0 and near(zone, c, z, cx, cy) then
          local fx, fy, fw, fh = boxOn(zone, c)
          out[#out + 1] = { map = c, alpha = a, fx = fx, fy = fy, fw = fw, fh = fh, d = centreDist(zone, c, cx, cy) }
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.map.map < b.map.map end)
  while #out > T.MAX_PAINTED do out[#out] = nil end
  return out
end

---The caves made of minimap pictures to draw: on this continent, near the part shown, showing at this zoom, and
---not lying over a box in `skip` (the painted cave maps: where a cave has both, the painted map is used). Nearest
---the middle first; whole caves only, until MAX_CAVE_PICTURES would be passed (the rest are counted).
----> { { cave = record, alpha, fx, fy, fw, fh } }, cut
function T.caves(list, zone, z, cx, cy, skip)
  local out = {}
  for _, c in ipairs(list or {}) do
    if c.continent == zone.continent then
      local covered = false
      for _, s in ipairs(skip or {}) do if overlap(s, c) > T.OVERLAP then covered = true break end end
      local a = covered and 0 or T.caveAlpha(zone, z, longer(c))
      if a > 0 and near(zone, c, z, cx, cy) then
        local fx, fy, fw, fh = boxOn(zone, c)
        out[#out + 1] = { cave = c, alpha = a, fx = fx, fy = fy, fw = fw, fh = fh, d = centreDist(zone, c, cx, cy) }
      end
    end
  end
  table.sort(out, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.cave.id < b.cave.id end)
  local n, keep, cut = 0, {}, 0
  for _, e in ipairs(out) do
    local k = #e.cave.pictures
    if n + k <= T.MAX_CAVE_PICTURES then
      n = n + k
      keep[#keep + 1] = e
    else
      cut = cut + 1
    end
  end
  return keep, cut
end

---One cave picture's square on the zone's map: its centre is (north, west), its side `side` yards.
----> fx, fy (the square's top left), fw, fh
function T.picture(zone, p)
  local h = p.side / 2
  return (zone.w0 - (p.west + h)) / zone.w, (zone.n0 - (p.north + h)) / zone.h, p.side / zone.w, p.side / zone.h
end

---The draw order of picture i of n as a step 0..steps-1 (pictures are listed lowest first; a later one is never
---under an earlier one)
function T.pictureStep(i, n, steps)
  if n <= 1 then return 0 end
  return min(steps - 1, floor((i - 1) * steps / n))
end

-- ---- the pool: which piece keeps its texture -------------------------------------------------------------------------
-- A slot is one texture. A key is one thing to draw (a square, a cave picture, a painted tile). A key that is still
-- wanted keeps its slot, so its picture is not set again; a key no longer wanted gives its slot up; a new key takes
-- a free slot, and a new slot is made only while fewer than `max` exist.

function T.newPool(cap) return { max = cap, n = 0, keyAt = {}, slotOf = {} } end

---keys: what is wanted now, most wanted first (past max the rest get no slot).
----> fresh = { key, ... } (the keys that were given a slot now: their picture has to be set),
----  unused = { slot, ... } (slots that hold nothing now: hide them)
function T.assign(pool, keys)
  local want, n = {}, 0
  for _, k in ipairs(keys) do
    if n >= pool.max then break end
    if not want[k] then want[k] = true n = n + 1 end
  end
  local free = {}
  for slot = 1, pool.n do
    local k = pool.keyAt[slot]
    if k ~= nil and not want[k] then
      pool.keyAt[slot] = nil
      pool.slotOf[k] = nil
      k = nil
    end
    if k == nil then free[#free + 1] = slot end
  end
  local fresh, at, seen = {}, 1, {}
  for _, k in ipairs(keys) do
    if want[k] and not seen[k] then
      seen[k] = true
      if not pool.slotOf[k] then
        local slot = free[at]
        if slot then
          at = at + 1
        elseif pool.n < pool.max then
          pool.n = pool.n + 1
          slot = pool.n
        end
        if slot then
          pool.keyAt[slot] = k
          pool.slotOf[k] = slot
          fresh[#fresh + 1] = k
        end
      end
    end
  end
  local unused = {}
  for i = at, #free do unused[#unused + 1] = free[i] end
  return fresh, unused
end

---How many slots hold something.
function T.used(pool)
  local n = 0
  for slot = 1, pool.n do if pool.keyAt[slot] ~= nil then n = n + 1 end end
  return n
end
