-- Where the character stands, worked out from where the game draws far landmarks on the screen.
-- Logic only: no game call. Live.lua feeds it one screen reading a frame and draws what it answers.
--
-- The model. The game draws its tracking arrow for a flight point at that point's place in the world, wherever
-- the character is, so each arrow seen on the screen is a bearing from the camera to a known place.
--   * A landmark inside the picture ("direct") gives two numbers: its pixel across and its pixel up.
--   * A landmark behind the camera is parked on the bottom edge of the screen ("back"). Its pixel across grows
--     with the angle between it and straight behind. How many pixels a radian is worth (K) is measured on this
--     screen while a direct fit is good, never assumed.
--   * Everything else parked on an edge is counted and not used.
-- Five unknowns describe the camera: yards north, yards west, height, heading and tilt. The character stands
-- GetCameraZoom yards in front of it.
--
-- Z.Track.new(points [, memory]) -> t          points: { { id, north, west, up }, ... }
-- t:read(i, x, y, clamped, now, scr)           what the screen showed for points[i] (x = nil: nothing shown)
-- t:step(env) -> status                        env: now, w, h, F, zoom, speed (nil = not known), facing (radians,
--                                              0 = north, turning west; nil = not known), centre = {north, west}
-- t:next(env) -> i                             the landmark to ask the game about next
-- t:resume()                                   the map was closed: readings forgotten, the last place kept as old
-- t:memory() -> { K }                          what is worth keeping between sessions
local _, Z = ...
local T = {}
Z.Track = T

local sin, cos, sqrt, abs, pi = math.sin, math.cos, math.sqrt, math.abs, math.pi
local max, min, floor = math.max, math.min, math.floor
local atan = math.atan
local atan2 = math.atan2 or function(y, x)
  if x == 0 then return y >= 0 and pi / 2 or -pi / 2 end
  return atan(y / x) + (x > 0 and 0 or (y >= 0 and pi or -pi))
end

T.WINDOW = 0.6           -- seconds a reading stays usable while the character stands
T.WINDOW_MOVING = 0.35   -- the same while it moves
T.TOL = 0.5              -- a direct fit may miss by this many pixels (root mean square, on a 1080-line screen)
T.TOL_BACK = 1.5         -- the same for the bottom-edge readings
T.K_AGREE = 0.006        -- K samples must agree this closely (share of K) before K is believed
T.K_NEED = 5             -- from this many different landmarks
T.TILT_WEIGHT = 3000     -- pixels of miss a radian away from the last tilt counts for, in a bottom-edge fit
T.PLACE_WEIGHT = 20      -- pixels of miss a yard away from the known place counts for, while the character stands
T.FAR = 4000             -- a fit further than this from the picture's middle is thrown away (yards)

local FREE5 = { 1, 2, 3, 4, 5 }                 -- a camera that holds still
local FREE5V = { 1, 2, 3, 4, 5, 6, 7 }          -- one that travels
local FREE7 = { 1, 2, 3, 4, 5, 8, 9 }           -- one that turns
local FREE9 = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }     -- one that turns and travels
-- how far each unknown is nudged to measure its effect: yards, yards, yards, radians, radians, then the rates
local NUDGE = { 0.5, 0.5, 0.5, 1e-5, 1e-5, 0.05, 0.05, 1e-4, 1e-4 }

-- The angle of a landmark from straight behind the camera, measured in the camera's own level plane.
local function behindAngle(right, depth)
  local th = atan2(right, depth)
  return th >= 0 and (pi - th) or (-pi - th)
end
T.behindAngle = behindAngle

-- Where the camera p sees the place m: right, up and depth in yards (depth < 0 = behind the camera).
local function seen(p, m, tau)
  local yaw, pitch = p[4] + (p[8] or 0) * tau, p[5] + (p[9] or 0) * tau
  local cy, sy, cp, sp = cos(yaw), sin(yaw), cos(pitch), sin(pitch)
  local dn = m[2] - p[1] - (p[6] or 0) * tau
  local dw = m[3] - p[2] - (p[7] or 0) * tau
  local dz = m[4] - p[3]
  local ahead = dn * cy + dw * sy
  return dn * sy - dw * cy, dz * cp - ahead * sp, ahead * cp + dz * sp
end
T.seen = seen

-- How far the camera p is from explaining the readings. out: the misses, out.n of them; returns their squared sum.
local function misses(p, list, o, out)
  local k, sum, sumD, nD, sumB, nB, ok = 0, 0, 0, 0, 0, 0, true
  for i = 1, #list do
    local r = list[i]
    local right, up, depth = seen(p, r.m, r.at - o.now)
    if r.back then
      local e = o.cx + o.K * behindAngle(right, depth) - r.x
      k = k + 1
      out[k] = e
      sumB, nB = sumB + e * e, nB + 1
    else
      local ex, ey
      if depth < 1 then
        -- behind the camera: a slope that still says which way to turn, and a fit that may not be believed
        ok = false
        ex, ey = o.F * right + (1 - depth) * o.F * 0.01, o.F * up
      else
        ex, ey = o.cx + o.F * right / depth - r.x, o.cy + o.F * up / depth - r.y
      end
      out[k + 1], out[k + 2] = ex, ey
      k = k + 2
      sumD, nD = sumD + ex * ex + ey * ey, nD + 2
    end
  end
  if o.pivot then
    -- no direct reading fixes the height: hold the height the character was last known to stand at
    local e = p[3] + o.zoom * sin(p[5]) - o.pivot
    k = k + 1
    out[k] = e
    sum = e * e
  end
  if o.tilt then
    -- The bottom edge alone tells the camera's tilt poorly, and a small error in the tilt is a large one in how far
    -- along the view the camera stands. A camera is seldom tilted from one frame to the next: lean on the last tilt.
    local e = (p[5] - o.tilt) * T.TILT_WEIGHT
    k = k + 1
    out[k] = e
    sum = sum + e * e
  end
  if o.place then
    -- the character has not moved: only the camera can have, around it
    local cp, wgt = cos(p[5]), T.PLACE_WEIGHT
    local e1 = (p[1] + o.zoom * cos(p[4]) * cp - o.place[1]) * wgt
    local e2 = (p[2] + o.zoom * sin(p[4]) * cp - o.place[2]) * wgt
    local e3 = (p[3] + o.zoom * sin(p[5]) - o.place[3]) * wgt
    out[k + 1], out[k + 2], out[k + 3] = e1, e2, e3
    k = k + 3
    sum = sum + e1 * e1 + e2 * e2 + e3 * e3
  end
  out.n, out.ok = k, ok
  out.direct = nD > 0 and sqrt(sumD / nD) or 0
  out.back = nB > 0 and sqrt(sumB / nB) or 0
  out.backLines, out.directLines = nB, nD
  return sum + sumD + sumB
end

-- Solve a small set of equations in place (m: n rows of n + 1). false when it has no one answer.
local function eliminate(m, n)
  for a = 1, n do
    local big = a
    for b = a + 1, n do if abs(m[b][a]) > abs(m[big][a]) then big = b end end
    m[a], m[big] = m[big], m[a]
    local d = m[a][a]
    if abs(d) < 1e-18 then return false end
    for b = a + 1, n do
      local f = m[b][a] / d
      if f ~= 0 then for c = a, n + 1 do m[b][c] = m[b][c] - f * m[a][c] end end
    end
  end
  for a = n, 1, -1 do
    local s = m[a][n + 1]
    for b = a + 1, n do s = s - m[a][b] * m[b][n + 1] end
    m[a][n + 1] = s / m[a][a]
  end
  return true
end

-- The camera that explains the readings best, starting from `start` and moving only the unknowns in `free`.
-- Damped least squares: each round measures what a nudge of every unknown does, then steps where the misses shrink.
local function solve(list, start, free, o, rounds)
  local p = {}
  for i = 1, 9 do p[i] = start[i] or 0 end
  local res, trial = {}, {}
  local cost = misses(p, list, o, res)
  local nf, damp = #free, 1e-3
  for _ = 1, rounds or 20 do
    local m = res.n
    local J = {}
    for a = 1, nf do
      local j = free[a]
      local keep = p[j]
      p[j] = keep + NUDGE[j]
      misses(p, list, o, trial)
      p[j] = keep
      local col = {}
      for i = 1, m do col[i] = (trial[i] - res[i]) / NUDGE[j] end
      J[a] = col
    end
    local A, g = {}, {}
    for a = 1, nf do
      A[a] = {}
      local s = 0
      for i = 1, m do s = s + J[a][i] * res[i] end
      g[a] = -s
      for b = 1, a do
        local t = 0
        for i = 1, m do t = t + J[a][i] * J[b][i] end
        A[a][b] = t
        A[b][a] = t
      end
    end
    local stepped = false
    for _ = 1, 8 do
      local M = {}
      for a = 1, nf do
        M[a] = {}
        for b = 1, nf do M[a][b] = A[a][b] end
        M[a][a] = M[a][a] * (1 + damp) + 1e-12
        M[a][nf + 1] = g[a]
      end
      if eliminate(M, nf) then
        local q = {}
        for i = 1, 9 do q[i] = p[i] end
        for a = 1, nf do q[free[a]] = q[free[a]] + M[a][nf + 1] end
        local c2 = misses(q, list, o, trial)
        if c2 < cost then
          stepped = cost - c2 > 1e-9 * (1 + cost)
          p, cost = q, c2
          res, trial = trial, res
          damp = max(damp / 5, 1e-9)
          break
        end
      end
      damp = damp * 8
      if damp > 1e9 then break end
    end
    if not stepped then break end
  end
  return p, res
end
T.solve = solve

local Tr = {}
Tr.__index = Tr

function T.new(points, memory)
  local t = setmetatable({ points = points, reads = {}, tried = {}, dead = {}, turn = 0, seed = 0,
    o = {}, kSamples = {}, pivots = {}, stats = { solves = 0, fits = 0, taken = 0 } }, Tr)
  -- The height the character stands at is not kept between visits: a remembered height from another level
  -- would put the bottom-edge fits off by as much, with nothing to show it.
  if type(memory) == "table" and type(memory.K) == "number" and memory.K ~= 0 then t.K = memory.K end
  return t
end

function Tr:memory() return { K = self.K } end

function Tr:resume()
  self.reads, self.tried, self.dead = {}, {}, {}
  self.pending, self.trail, self.vel, self.hint = nil, nil, nil, nil
  if self.cam then self.camAt = -1e9 end      -- kept only as a hint of which landmarks to ask about first
  self.stillSince, self.swung = nil, nil
  if self.fix then self.fix.old = true end
end

function Tr:read(i, x, y, clamped, now, scr)
  if not self.points[i] then return end
  if not x then
    self.reads[i] = nil
    self.dead[i] = (self.dead[i] or 0) + 1
    return
  end
  self.dead[i] = nil
  local kind = "edge"
  if not clamped then
    kind = "direct"
  elseif y <= scr.h * 0.04 and x >= scr.w * 0.05 and x <= scr.w * 0.95 then
    kind = "back"
  end
  local prev = self.reads[i]
  if prev and prev.kind == kind and kind ~= "edge" and now - prev.at < 1
      and (abs(x - prev.x) > 0.3 or abs(y - prev.y) > 0.3) then
    self.swung = now          -- the same landmark moved on the screen: the camera or the character did
  end
  self.reads[i] = { m = self.points[i], i = i, x = x, y = y, at = now, kind = kind, back = kind == "back" }
  return kind
end

local function newest(a, b) return a.at > b.at end

-- A first guess at the camera from one direct reading and a rough idea of where it stands.
local function guessFrom(r, at, o)
  local dn, dw, dz = r.m[2] - at[1], r.m[3] - at[2], r.m[4] - (at[3] or 0)
  local flat = sqrt(dn * dn + dw * dw)
  return { at[1], at[2], at[3] or 0,
    atan2(dw, dn) + atan((r.x - o.cx) / o.F),
    atan2(dz, flat) - atan((r.y - o.cy) / o.F) }
end

local function believable(res, tol, tolBack)
  return res.ok and res.direct <= tol and (res.backLines == 0 or res.back <= tolBack)
end

-- Measure K (pixels of the bottom edge per radian from straight behind) against a camera known from direct readings.
function Tr:learnK(cam, o, now)
  local half = o.cx
  for i = 1, #self.points do
    local r = self.reads[i]
    if r and r.back and now - r.at <= 0.3 then
      local right, _, depth = seen(cam, r.m, 0)
      local beta = behindAngle(right, depth)
      if depth < 0 and abs(beta) >= 0.25 and abs(r.x - half) >= 0.05 * half then
        self.kSamples[i] = (r.x - half) / beta
      end
    end
  end
  local list = {}
  for _, k in pairs(self.kSamples) do list[#list + 1] = k end
  if #list < T.K_NEED then return end
  table.sort(list)
  local mid = list[floor((#list + 1) / 2)]
  local sum, agree = 0, 0
  for _, k in ipairs(list) do
    if abs(k - mid) <= T.K_AGREE * abs(mid) then sum, agree = sum + k, agree + 1 end
  end
  if agree >= T.K_NEED and agree * 4 >= #list * 3 then
    self.K, self.kBad = sum / agree, nil
  elseif #list >= 2 * T.K_NEED then
    self.kBad = true          -- the bottom edge does not follow the rule on this screen: never guess from it
  end
end

local function median(list)
  local s = {}
  for i = 1, #list do s[i] = list[i] end
  table.sort(s)
  return s[floor((#s + 1) / 2)]
end

function Tr:step(env)
  local now, o = env.now, self.o
  local scale = max(1, env.h / 1080)
  local tol, tolBack = T.TOL * scale, T.TOL_BACK * scale
  o.cx, o.cy, o.F, o.now, o.zoom, o.K, o.pivot = env.w / 2, env.h / 2, env.F, now, env.zoom or 0, self.K or 0, nil
  local speed = env.speed
  if speed == 0 then self.stillSince = self.stillSince or now else self.stillSince = nil end
  local moving = speed ~= 0
  if moving ~= self.wasMoving then
    -- set off or stopped: the places it was seen at before say nothing about the way it goes now
    self.wasMoving, self.trail = moving, nil
    if not moving then self.vel = nil end
    -- it stood on its last known place until this moment, so that place is as good as new
    if moving and self.standing and self.fix and not self.fix.old then self.fix.at = now end
  end
  local window = moving and T.WINDOW_MOVING or T.WINDOW

  local short, long, backs, edges = {}, {}, {}, 0
  for i = 1, #self.points do
    local r = self.reads[i]
    if r then
      local age = now - r.at
      if r.kind == "direct" then
        if age <= T.WINDOW then long[#long + 1] = r end
        if age <= window then short[#short + 1] = r end
      elseif r.kind == "back" then
        if age <= T.WINDOW and now - (r.out or -10) > 1 then backs[#backs + 1] = r end
      elseif age <= T.WINDOW then
        edges = edges + 1
      end
    end
  end
  table.sort(short, newest)
  table.sort(long, newest)
  table.sort(backs, newest)
  local keep = moving and 6 or 10          -- on the move, only the newest: older ones were read from another place
  while #short > keep do short[#short] = nil end
  while #backs > 14 do backs[#backs] = nil end
  self.counts = { direct = #long, back = #backs, edge = edges }

  local centre = env.centre
  local rough = self.fix and { self.fix.n, self.fix.w, self.pivot or self.fix.z or 0 }
    or { centre and centre[1] or 0, centre and centre[2] or 0, self.pivot or 0 }
  local prior = self.cam and now - self.camAt <= 2 and self.cam or nil
  -- On the move the readings of one fit were taken from different places. The way the character was last seen
  -- going, at the speed the game gives now, puts each reading back where it was taken.
  local vn, vw, going = 0, 0, false
  if moving and self.vel and now - self.vel[3] <= 1.5 then
    local was = sqrt(self.vel[1] ^ 2 + self.vel[2] ^ 2)
    if was > 1 and (not speed or was > 0.4 * speed) then
      local f = speed and speed / was or 1
      vn, vw, going = self.vel[1] * f, self.vel[2] * f, true
    end
  end
  if moving and not going and speed and env.facing then
    -- just set off: most likely straight ahead, and a fit with enough readings may correct that itself
    vn, vw = speed * cos(env.facing), speed * sin(env.facing)
  end
  if moving and not going and short[1] and now - short[1].at > 0.15 then
    -- on the move, the way of travel unknown, and nothing in the picture any more: what was read there is about
    -- a place already left
    short, long = {}, {}
  end
  local p, res, how
  local function try(list, start, free)
    self.stats.solves = self.stats.solves + 1
    local from = { start[1], start[2], start[3], start[4], start[5], vn, vw }
    local q, r = solve(list, from, free, o, 20)
    if believable(r, tol, tolBack) and abs(q[5]) < 1.5 then return q, r end
  end

  if #short >= 3 then
    if prior then p, res = try(short, prior, FREE5) end
    if not p then
      for _ = 1, 2 do
        self.seed = self.seed + 1
        local r = short[(self.seed - 1) % #short + 1]
        p, res = try(short, guessFrom(r, rough, o), FREE5)
        if p then break end
      end
    end
    if p then how = "direct" end
  end
  if not p and #long >= 7 then
    -- the camera is turning: let the heading and tilt change at a steady rate across the readings
    p, res = try(long, prior or guessFrom(long[1], rough, o), FREE7)
    if not p and moving and #long >= 9 then
      p, res = try(long, prior or guessFrom(long[1], rough, o), FREE9)
    end
    if p and res.direct > tol / 2 then p, res = nil, nil end
    if p then how = "turning" end
  end
  -- With nothing in the picture the bottom edge has to carry the fit alone: nine readings and a known height.
  if not p and self.K and #backs >= 4 and 2 * #short + #backs >= 9 and (#short > 0 or self.pivot) then
    local both = {}
    for i = 1, #short do both[i] = short[i] end
    for i = 1, #backs do both[#both + 1] = backs[i] end
    if #short == 0 then o.pivot = self.pivot end
    -- moving, and which way not yet known: with readings to spare, let the fit find the way too
    local free = (moving and not going and 2 * #short + #backs >= 12) and FREE5V or FREE5
    local last
    for n = 1, prior and 1 or 2 do
      local start = prior
      if not start then
        self.seed = self.seed + 1
        start = { rough[1], rough[2], rough[3] - o.zoom * sin(-0.5), (self.seed % 8) * pi / 4, -0.5 }
      end
      local q, r = try(both, start, free)
      if q and free == FREE5V and (speed and q[6] ^ 2 + q[7] ^ 2 > (2 * speed + 3) ^ 2) then q = nil end
      if q and #short == 0 and self.tilt and now - self.tiltAt <= 1 then
        -- the same fit again leaning on the last tilt; kept unless the readings say the camera was tilted since
        o.tilt = self.tilt
        local q2, r2 = try(both, q, free)
        o.tilt = nil
        if q2 and r2.back <= r.back + 0.25 * scale then q, r = q2, r2 end
      end
      if q then p, res, how = q, r, "back" break end
      last = n
    end
    if not p and last then
      -- one bottom-edge reading far off the rest (a corner, a landmark the rule does not fit): rest it a second
      local _, r = solve(both, prior or { rough[1], rough[2], rough[3], 0, -0.5 }, FREE5, o, 8)
      local worst, miss = nil, 4 * tolBack
      if r.ok and r.direct <= 4 * tol then
        local k = r.directLines
        for i = #short + 1, #both do
          k = k + 1
          if abs(r[k]) > miss then worst, miss = both[i], abs(r[k]) end
        end
      end
      if worst then worst.out = now end
    end
    o.pivot = nil
  end

  -- Standing on a known place with too little to fit from (the camera was just turned): the place is the same,
  -- so the few readings there are only have to say which way the camera looks now. That keeps the right
  -- landmarks asked about, ready for the moment the character sets off.
  local fix0 = self.fix
  if not p and speed == 0 and fix0 and not fix0.old and self.stillSince and self.stillSince <= fix0.at + 0.3
      and 2 * #short + (self.K and #backs or 0) >= 3 then
    local both = {}
    for i = 1, #short do both[i] = short[i] end
    if self.K then for i = 1, #backs do both[#both + 1] = backs[i] end end
    local zoom = o.zoom
    local function around(yaw, pitch)
      local cp = cos(pitch)
      return { fix0.n - zoom * cos(yaw) * cp, fix0.w - zoom * sin(yaw) * cp, fix0.z - zoom * sin(pitch), yaw, pitch }
    end
    local starts = {}
    if self.cam then starts[1] = around(self.cam[4], self.cam[5]) end
    if short[1] then
      local g = guessFrom(short[1], { fix0.n, fix0.w, fix0.z }, o)
      starts[#starts + 1] = around(g[4], g[5])
    else
      self.seed = self.seed + 1
      starts[#starts + 1] = around((self.seed % 8) * pi / 4, self.cam and self.cam[5] or -0.5)
    end
    o.place = { fix0.n, fix0.w, fix0.z }
    for _, start in ipairs(starts) do
      local q, r = try(both, start, FREE5)
      if q then
        local cp = cos(q[5])
        local dn, dw = q[1] + zoom * cos(q[4]) * cp - fix0.n, q[2] + zoom * sin(q[4]) * cp - fix0.w
        if dn * dn + dw * dw <= 1 then
          self.cam, self.camAt, self.tilt, self.tiltAt = { q[1], q[2], q[3], q[4], q[5] }, now, q[5], now
          how, res = "tied", r
          break
        end
      end
    end
    o.place = nil
  end
  if not p and long[1] and now - long[1].at <= 0.1 then
    self.hint, self.hintAt = guessFrom(long[1], rough, o), now
  end
  local taken
  if p then
    self.stats.fits = self.stats.fits + 1
    local cp = cos(p[5])
    local pn, pw = p[1] + o.zoom * cos(p[4]) * cp, p[2] + o.zoom * sin(p[4]) * cp
    local pz = p[3] + o.zoom * sin(p[5])
    local far = centre and sqrt((pn - centre[1]) ^ 2 + (pw - centre[2]) ^ 2) > T.FAR
    if not far then
      local last = self.fix
      local near, stood = false, false
      if last and not last.old and now - last.at < 5 then
        -- where it should be by now: where it was, moved on the way it was going
        local dt = now - last.at
        stood = speed == 0 and self.stillSince ~= nil and self.stillSince <= last.at
        local en, ew = last.n, last.w
        if going then en, ew = en + vn * dt, ew + vw * dt end
        local reach = stood and 3 or 3 + (going and 0.6 or 1.5) * (speed or 8) * dt
        near = (stood or dt <= 0.5) and sqrt((pn - en) ^ 2 + (pw - ew) ^ 2) <= reach
      end
      -- The bottom edge alone, on the move, with the way of travel unknown: the readings of one fit were taken
      -- from different places and nothing says how to put them back, so such a fit is only a candidate.
      local blind = how == "back" and moving and not going
      if how == "turning" and not near then
        -- a fit through a turning camera is good enough to keep a place, never to move it
      elseif near and not blind then
        taken = true
        if stood then
          -- standing since the last fit: the place is the same, so each new fit only sharpens it
          local k = min((last.count or 1) + 1, 40)
          pn, pw, pz = last.n + (pn - last.n) / k, last.w + (pw - last.w) / k, last.z + (pz - last.z) / k
          self.stood = k
        else
          self.stood = nil
        end
      else
        -- a first place, or a jump: believe it only when fits made apart agree
        local c = self.pending
        if c and now - c.at <= 0.5 and sqrt((pn - c.n) ^ 2 + (pw - c.w) ^ 2) <= 2 + (speed or 7) * (now - c.at) then
          c.count = c.count + 1
        else
          c = { count = 1, since = now, n0 = pn, w0 = pw }
          self.pending = c
        end
        c.n, c.w, c.at = pn, pw, now
        local need = (how ~= "back" and res.directLines >= 10) and 3 or 6
        if blind then
          -- candidates made the same way are off the same way, so the step between two of them is the travel
          local dt = now - c.since
          if dt >= 0.3 and speed and speed > 0 then
            local un, uw = (pn - c.n0) / dt, (pw - c.w0) / dt
            local was = sqrt(un * un + uw * uw)
            if was >= 0.5 * speed and was <= 1.6 * speed then
              self.vel = { un, uw, now }
              self.pending = nil            -- start again, this time with the readings put back where they were taken
            end
          end
        elseif c.count >= need and now - c.since >= 0.2 then
          taken = true
        end
        self.cam, self.camAt = { p[1], p[2], p[3], p[4], p[5] }, now      -- where to start the next fit from
      end
    end
    if taken then
      self.stats.taken = self.stats.taken + 1
      self.pending = nil
      self.cam, self.camAt = { p[1], p[2], p[3], p[4], p[5] }, now
      self.tilt, self.tiltAt = p[5], now
      self.fix = { n = pn, w = pw, z = pz, at = now, how = how, rms = res.direct, lines = res.directLines,
        count = self.stood }
      self.stood = nil
      if how == "direct" and (res.directLines >= 10 and res.direct <= tol / 2 or not self.pivot) then
        local h = self.pivots
        h[#h + 1] = pz
        if #h > 9 then table.remove(h, 1) end
        self.pivot = median(h)
      end
      local trail = self.trail or {}
      if trail[1] and now - trail[#trail][3] > 0.5 then trail = {} end     -- a gap: what came before says nothing
      self.trail = trail
      trail[#trail + 1] = { pn, pw, now }
      while trail[2] and now - trail[1][3] > 1 do table.remove(trail, 1) end
      local first = trail[1]
      if now - first[3] >= 0.25 then
        self.vel = { (pn - first[1]) / (now - first[3]), (pw - first[2]) / (now - first[3]), now }
      end
      if how == "direct" and not self.kBad and res.directLines >= 8 and res.direct <= tol / 2
          and now - (self.swung or -10) > T.WINDOW then
        self:learnK(self.cam, o, now)
      end
    end
  end

  local fix = self.fix
  local status = { direct = #long, back = #backs, edge = edges, how = how, rms = res and res.direct or nil }
  self.status = status
  self.standing = false
  if not fix then return status end
  status.n, status.w, status.z = fix.n, fix.w, fix.z
  local age = now - fix.at
  if taken then
    status.state = "live"
  elseif fix.old then
    status.state = "old"
  elseif age <= 0.3 then
    status.state = "live"
  elseif speed == 0 and self.stillSince and self.stillSince <= fix.at + 0.3 then
    status.state = "held"                 -- standing since the last fit: the place cannot have changed
  elseif age <= 1.5 and self.vel and now - self.vel[3] <= 2 and speed ~= 0
      and self.vel[1] ^ 2 + self.vel[2] ^ 2 > max(1, (0.5 * (speed or 0)) ^ 2) then
    status.state = "coast"                -- keep walking the way it was going, briefly
    local vn, vw = self.vel[1], self.vel[2]
    local was = sqrt(vn * vn + vw * vw)
    local f = speed and min(2, speed / was) or 1
    status.n, status.w = fix.n + vn * f * age, fix.w + vw * f * age
  else
    status.state = "old"
  end
  self.standing = speed == 0 and (status.state == "held" or status.state == "live")
  return status
end

-- Which landmark to ask about next. One can be asked a frame and a reading is only good for about half a second,
-- so a few are kept fresh instead of all of them stale: up to eight the camera should see, or up to ten behind it
-- (the nearest first: they say most about where the camera stands). The rest are asked now and then, to find new
-- ones as the camera turns.
T.KEEP_ON, T.KEEP_BACK = 8, 10
local function keepOrder(a, b)
  if a.sure ~= b.sure then return a.sure end
  if a.far ~= b.far then return a.far < b.far end
  return a.i < b.i
end
function Tr:next(env)
  local now, n = env.now, #self.points
  self.turn = self.turn + 1
  local fitted = self.cam and self.camAt and now - self.camAt <= 0.5 and self.cam or nil
  -- no fitted camera: one landmark in the picture still says roughly which way the camera looks,
  -- and an older camera still says roughly what is behind it
  local cam = fitted or (self.hint and now - self.hintAt <= 0.3 and self.hint) or nil
  local loose = not cam and self.cam or nil
  local w, h, F = env.w, env.h, env.F
  local reach = self.K and min(1.5, 0.9 * (w / 2) / abs(self.K)) or 1.1
  -- the bottom edge is worth asking about once it is measured, or while a fitted camera lets it be measured
  local wantBack = not self.kBad and (self.K or fitted) and true or false
  local ons, backs, rest = {}, {}, {}
  for i = 1, n do
    local at = self.tried[i] or -1
    local dead = (self.dead[i] or 0) >= 3
    if not (dead and now - at < 5) then
      local r = self.reads[i]
      local read = r and now - r.at < 2 and r.kind or nil
      local class, sure, far = nil, false, 0
      if not dead and (cam or loose) then
        local right, up, depth = seen(cam or loose, self.points[i], 0)
        far = right * right + up * up + depth * depth
        if depth >= 1 then
          local sx, sy = w / 2 + F * right / depth, h / 2 + F * up / depth
          if cam and sx > 30 and sx < w - 30 and sy > 30 and sy < h - 30 then class = "on" end
        elseif abs(behindAngle(right, depth)) < reach then
          class = "back"
        end
      end
      if fitted then
        -- the camera is known: a reading only confirms it, or (a fresh one) overrules it
        if read and now - r.at < 1 then
          local says = read == "direct" and "on" or read == "back" and "back" or nil
          if says == class then sure = true else class = says end
        end
      elseif read then
        class, sure = read == "direct" and "on" or read == "back" and "back" or nil, true
      end
      if class == "back" and not wantBack then class = nil end
      local e = { i = i, at = at, sure = sure, far = far }
      if class == "on" then ons[#ons + 1] = e
      elseif class == "back" then backs[#backs + 1] = e
      else rest[#rest + 1] = e end
    end
  end
  local function oldest(list, from, to)
    local best
    for k = from or 1, to or #list do
      local e = list[k]
      if e and (not best or e.at < best.at) then best = e end
    end
    return best and best.i
  end
  table.sort(ons, keepOrder)
  table.sort(backs, keepOrder)
  local onCount, sureBacks = #ons, 0
  for _, e in ipairs(backs) do if e.sure then sureBacks = sureBacks + 1 end end
  local on, back = oldest(ons, 1, T.KEEP_ON), oldest(backs, 1, T.KEEP_BACK)
  -- what did not make the short lists is looked at with the rest
  for k = T.KEEP_ON + 1, #ons do rest[#rest + 1] = ons[k] end
  for k = T.KEEP_BACK + 1, #backs do rest[#rest + 1] = backs[k] end
  local off = oldest(rest)
  local t = self.turn
  -- Looking for landmarks not seen yet: an eighth of the frames when a fitted camera predicts what is in view,
  -- more while past readings are all there is and they are still too few to fit from.
  local search
  if fitted then search = t % 8 == 3
  elseif onCount < 5 and not wantBack then search = t % 3 ~= 0
  elseif onCount < 5 and sureBacks < 9 then search = t % 2 == 0
  else search = t % 4 == 3 end
  local pick
  if off and (search or not (on or back)) then
    pick = off
  elseif on and back then
    if onCount >= 5 then pick = (t % 4 == 1) and back or on
    elseif onCount >= 3 then pick = (t % 2 == 1) and back or on
    else pick = (t % 4 == 0) and on or back end
  else
    pick = on or back or off or 1
  end
  self.tried[pick] = now
  return pick
end
