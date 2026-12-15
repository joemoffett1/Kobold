-- Escort quest paths on both maps (ticket P2-032, notes/escort.md): the model (Marks.routeOn, Marks.routeDots, the
-- routes and end spots of Marks.build), the dots on the game's own map (WorldMarks.lua, against the strict stand-in
-- of the map window: nothing mutating may be called on a game frame) and on Candle's own map (Window.lua), with
-- the real data addon.
--   luajit tests/lua/escort_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local stand = dofile(here .. "world_stand.lua")
local t = client.checker()
_G.KC_WIDGET_LEVELS = true

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local function boot(o)
  o = o or {}
  client.install()
  _G.UISpecialFrames = {}
  local S = client.state
  if o.log then S.log = o.log end
  for id, f in pairs(o.quests or {}) do S.quests[id] = f end
  stand.build(client, o.stand)
  _G.GetScreenWidth = function() return 1920 end
  _G.InCombatLockdown = function() return false end
  _G.C_AddOns = nil
  local ok, err = pcall(client.load, dir, files)
  t.ok(ok, "every file loads: " .. tostring(err))
  client.login()
  return _G.KoboldsCandleNS
end
local function frame() client.tick(0) end
local function still() client.tick(0.5) end
local function show() stand.show() frame() end
local function map(id) stand.map(id) frame() end
local function guardClean(label)
  t.eq(#stand.bad, 0, label .. ": nothing mutating called on the game's frames (" .. tostring(stand.bad[1]) .. ")")
  local same, which = stand.unchanged()
  t.ok(same, label .. ": no key added to or changed on the game's tables (" .. tostring(which) .. ")")
end
local function near(a, b, eps) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= eps end

-- Free From the Hold (898): a Horde escort in The Barrens (map 1413), its end point known at 62.27, 39.09.
-- Mist (938) is an escort with no walk in the data; 788 is no escort.
local ESCORT, MAP, ZONE = 898, 1413, "m1413"
local LOG = {
  { header = true, title = "The Barrens" },
  { id = ESCORT, title = "Free From the Hold", level = 20 },
  { id = 788, title = "Cutting Teeth", level = 2 },
}

-- ---- the data and the model ---------------------------------------------------------------------------------------
local NS = boot({ log = LOG, stand = { map = MAP } })
local Mk, DB = NS.Marks, NS.DB
t.ok(type(DB.escortRoute) == "function" and type(DB.worldMap) == "function", "DB.escortRoute and DB.worldMap exist")
local raw = DB.escortRoute(ESCORT)
t.ok(type(raw) == "table" and raw.instance == 1 and #raw.points >= 10 and raw.source == "cmangos",
  "the data has the walk of 898, from cmangos")
t.ok(DB.escortRoute(938) == nil and DB.escortRoute(788) == nil, "no walk for Mist nor for a kill quest")

local r = Mk.routeOn(ESCORT, MAP)
if t.ok(type(r) == "table" and #r.segs == 1 and #r.segs[1] == #raw.points and r.points == r.total,
  "routeOn(898, The Barrens): the whole walk, one run") then
  t.ok(r.last and near(r.last[1], 62.27, 0.5) and near(r.last[2], 39.09, 0.5),
    "its last point is the quest's known end point at Ratchet (" .. tostring(r.last and r.last[1]) .. ", "
    .. tostring(r.last and r.last[2]) .. ")")
  for _, p in ipairs(r.segs[1]) do
    if not (p[1] >= 0 and p[1] <= 100 and p[2] >= 0 and p[2] <= 100) then t.ok(false, "a point off the map") break end
  end
  t.ok(Mk.routeOn(ESCORT, MAP) == r, "asked again: the same table (kept)")
end
t.ok(Mk.routeOn(ESCORT, 1433) == nil, "a map of the other continent: no route")
t.ok(Mk.routeOn(ESCORT, 1446) == nil, "Tanaris, where the walk does not go: no route")
-- map pictures overlap: Durotar's shows the coast the walk follows, so the path is on that map too
t.ok(type(Mk.routeOn(ESCORT, 1411)) == "table", "Durotar's picture shows that coast: the walk is on it as well")
t.ok(Mk.routeOn(938, MAP) == nil and Mk.routeOn(788, 1411) == nil and Mk.routeOn(nil, MAP) == nil
  and Mk.routeOn(ESCORT, nil) == nil, "no walk, or no map: nil")
local onLand = Mk.routeOn(ESCORT, 1414)
t.ok(type(onLand) == "table" and onLand.points == r.points, "on Kalimdor's map the same walk shows, small")

-- the dots: one at the start, then one every gap along the path
do
  local line = { segs = { { { 0, 50 }, { 100, 50 } } } }
  local dots, cut = Mk.routeDots(line, 100, 100, 10)
  t.ok(#dots == 11 and cut == false and near(dots[1][1], 0, 1e-9) and near(dots[11][1], 100, 1e-9) and near(dots[4][2], 50, 1e-9),
    "a straight path 100 long, a dot every 10: 11 dots (" .. #dots .. ")")
  local bend = { segs = { { { 0, 0 }, { 6, 0 }, { 6, 8 } } } }
  dots = Mk.routeDots(bend, 100, 100, 4)
  t.ok(#dots == 4 and near(dots[2][1], 4, 1e-9) and near(dots[3][1], 6, 1e-9) and near(dots[3][2], 2, 1e-9)
    and near(dots[4][2], 6, 1e-9), "the gap is kept round a bend")
  local two = { segs = { { { 0, 0 }, { 10, 0 } }, { { 50, 50 }, { 60, 50 } } } }
  dots = Mk.routeDots(two, 100, 100, 5)
  t.ok(#dots == 6 and near(dots[4][1], 50, 1e-9), "each run starts with a dot of its own")
  dots, cut = Mk.routeDots(line, 100, 100, 10, nil, 5)
  t.ok(#dots == 5 and cut == true, "the cap cuts the rest and says so")
  local wide = Mk.routeDots(line, 200, 100, 10)
  t.ok(#wide == 21, "a canvas twice as wide: twice the dots")
  t.ok(#Mk.routeDots(nil, 100, 100, 10) == 0 and #Mk.routeDots(line, 100, 100, 0) == 0, "no route or no gap: no dots")
end

-- the tracked rule: a held quest's path shows only while it is tracked (or open)
local env = NS.Panel.env()
local function build(e, opts)
  opts = opts or {}
  return Mk.build(ZONE, e, { layers = opts.layers or Mk.defaults("game"), map = MAP, open = opts.open })
end
local function endSpot(model)
  for _, s in ipairs(model.spots) do if s.route == true then return s end end
end
local m0 = build(env)
t.ok(type(m0.routes) == "table" and #m0.routes == 0 and endSpot(m0) == nil,
  "held but not tracked: no path (the tracked rule)")
t.ok(NS.Game.track(ESCORT, true) == true, "898 tracked")
env = NS.Panel.env()
local m1 = build(env)
if t.ok(#m1.routes == 1 and m1.routes[1].quest == ESCORT, "tracked: its path is in the model") then
  local rt = m1.routes[1]
  t.ok(type(rt.colour) == "table" and rt.colour == m1.colours[ESCORT], "the path takes the quest's colour")
  local e = endSpot(m1)
  t.ok(e and e.quest == ESCORT and e.kind == "go" and e.colour == rt.colour and near(e.x, rt.last[1], 1e-9)
    and e.name == Mk.ROUTE_END, "where the walk ends is a spot of the quest's colour")
  t.ok((m1.kinds.go or 0) >= 1, "the key under the map counts it")
  local rows = Mk.spotTip(e, env)
  t.ok(rows[1].text == Mk.ROUTE_END and rows[2].text:find("Free From the Hold", 1, true)
    and rows[#rows].text == Mk.ROUTE_NOTE and rows[#rows].tone == "dim",
    "its hover names the quest and says the path is the original game's")
  local c = Mk.colourOf(ESCORT, env, ZONE)
  t.ok(c and c[1] == rt.colour[1] and c[2] == rt.colour[2], "Marks.colourOf answers the same colour")
end
local off = Mk.defaults("game")
off.spots = false
t.ok(#build(env, { layers = off }).routes == 0, "the layer \"Where your quests' objectives are\" off: no path")
do
  -- ready to hand in: the walk is over
  local e2 = {}
  for k, v in pairs(env) do e2[k] = v end
  e2.log = {}
  for k, v in pairs(env.log) do e2.log[k] = v end
  e2.log[ESCORT] = "ready"
  local m = build(e2)
  t.ok(#m.routes == 0 and endSpot(m) == nil, "ready to hand in: no path")
  -- not in the log at all, but open in Candle's box: the path shows while it is open
  e2.log[ESCORT] = nil
  e2.tracked = {}
  m = build(e2, { open = ESCORT })
  t.ok(#m.routes == 1 and type(m.routes[1].colour) == "table" and endSpot(m) ~= nil,
    "not in the log, open in Candle's box: its path shows, with a colour")
  t.ok(#build(e2).routes == 0, "not in the log and not open: nothing")
  -- an escort with no walk in the data, open: nothing is drawn, nothing fails
  m = Mk.build("m1440", e2, { layers = Mk.defaults("game"), map = 1440, open = 938 })
  t.ok(m.err == nil and #m.routes == 0 and endSpot(m) == nil, "Mist (no walk in the data), open: nothing drawn")
end

-- the Escort label says which it is
do
  local function tipOf(id)
    local q = DB.quest(id, "H") or DB.quest(id, "A")
    for _, l in ipairs(NS.Labels.of(q, "H")) do if l.key == "escort" then return l.tip end end
  end
  t.ok(tostring(tipOf(ESCORT)):find(NS.Labels.ESCORT_PATH, 1, true), "the Escort label of 898 says the map draws its path")
  t.ok(tostring(tipOf(938)):find(NS.Labels.ESCORT_NO_PATH, 1, true), "the Escort label of Mist says no path is known")
  -- review fix 2026-11-24: the path is part of the Marks menu's objectives layer, so both "the map draws the path"
  -- sentences name that switch by the words the menu shows
  local layer
  for _, l in ipairs(NS.Marks.LAYERS) do if l.key == "spots" then layer = l.label end end
  t.ok(type(layer) == "string" and NS.Labels.ESCORT_PATH:find(layer, 1, true) ~= nil
    and NS.Labels.ESCORT_PATH_RECORDED:find(layer, 1, true) ~= nil and NS.Labels.ESCORT_PATH:find("Marks menu", 1, true) ~= nil
    and NS.Labels.ESCORT_PATH_RECORDED:find("Marks menu", 1, true) ~= nil,
    "the Escort label names the Marks menu switch the path hangs on (" .. tostring(layer) .. ")")
  t.ok(NS.Labels.ESCORT_NO_PATH:find("Marks menu", 1, true) == nil, "... and not where no path is known")
end

-- ---- the game's own map -------------------------------------------------------------------------------------------
local M = NS.WorldMarks
show()
map(MAP)
local CW = 1002
local function shownDots()
  local holder, pool = M.routeFrame()
  local n = 0
  for _, d in ipairs(pool or {}) do if d.dot.shown == true then n = n + 1 end end
  return n, holder, pool
end
local v = M.view
if t.ok(type(v.routes) == "table" and #v.routes == 1 and v.routes[1].quest == ESCORT and v.routes[1].dots > 10,
  "the game's map: the tracked escort's path is drawn (" .. tostring(v.routes and v.routes[1] and v.routes[1].dots) .. " dots)") then
  local n, holder, pool = shownDots()
  t.eq(n, v.routes[1].dots, "as many dots shown as the view says")
  t.ok(holder and holder.parent == stand.W.canvas and holder.shown == true and NS.WorldMap.isOurs(holder),
    "the dots sit on one frame of ours, a child of the map's canvas")
  t.ok(holder.mouse ~= true, "that frame takes no mouse")
  local one = pool[1]
  t.ok(one.dot.parent == holder and one.rim.parent == holder, "a dot and its rim are textures of that frame")
  -- the first dot is where the walk starts, the last near where it ends (canvas units)
  local first, lastSpot = v.routes[1].first, nil
  for _, s in ipairs(v.spots) do if s.route == true then lastSpot = s end end
  local rt = v.model.routes[1]
  t.ok(near(first[1], rt.segs[1][1][1] / 100 * CW, 0.01), "the first dot is where the walk starts")
  t.ok(lastSpot and lastSpot.quest == ESCORT and lastSpot.kind == "go" and near(lastSpot.x, rt.last[1], 1e-9)
    and lastSpot.frame and lastSpot.frame.shown == true, "where it ends is a badge of ours on the map")
  local tip = M.spotTip(lastSpot)
  t.ok(tip[1].text == Mk.ROUTE_END and tip[#tip].text == Mk.ROUTE_NOTE, "the badge's hover says what it is and where the path is from")
  local size1, dots1 = v.routes[1].size, v.routes[1].dots
  t.ok(near(size1, Mk.ROUTE_DOT / v.scale, 1e-9), "a dot's size is written for the canvas scale")
  -- zoomed in: more dots (the same gap on screen), each smaller in canvas units (the same size on screen)
  stand.zoom(v.scale * 2)
  still()
  local v2 = M.view
  t.ok(#v2.routes == 1 and v2.routes[1].dots > dots1 * 1.6 and near(v2.routes[1].size, size1 / 2, 1e-9),
    "zoomed to twice the scale: about twice the dots, each half the canvas size (" .. dots1 .. " -> "
    .. tostring(v2.routes[1] and v2.routes[1].dots) .. ")")
  t.eq((shownDots()), v2.routes[1].dots, "no dot of the old zoom is left showing")
  guardClean("the path on the game's map")
  -- another map: gone
  map(1446)
  t.ok(#(M.view.routes or {}) == 0 and (shownDots()) == 0, "Tanaris: the path is not drawn")
  map(MAP)
  t.ok(#M.view.routes == 1 and (shownDots()) > 10, "back on The Barrens: drawn again")
  -- no longer tracked: gone
  -- (with Candle's own tracked set, as on this stand-in, the game's map hears of it at its next refresh)
  NS.Game.track(ESCORT, false)
  M.mark("quest")
  frame()
  t.ok(#(M.view.routes or {}) == 0 and (shownDots()) == 0, "tracking stopped: the path is gone")
  guardClean("the path removed")
end
t.ok(M.lastErr == false, "no error kept by the marks on the game's map (" .. tostring(M.lastErr) .. ")")

-- ---- Candle's own map ---------------------------------------------------------------------------------------------
-- the dots on screen: Candle's map keeps them as textures of its marks frame -> dots shown, rims shown, the pool
local function winDots(Wn)
  local pool = Wn.built() and Wn.built().routeDots or {}
  local n, r = 0, 0
  for _, d in ipairs(pool) do
    if d.dot.shown == true then n = n + 1 end
    if d.rim.shown == true then r = r + 1 end
  end
  return n, r, pool
end
-- a held, TRACKED escort on Candle's map, end to end (review 2026-11-24): drawn while tracked, every dot gone after
do
  NS = boot({ log = LOG, stand = { map = MAP } })
  local Wt = NS.Window
  t.ok(NS.Game.track(ESCORT, true) == true, "898 tracked (Candle's map)")
  Wt.toggle(true)
  Wt.state:setZone(ZONE, "pick")
  frame()
  local rt = Wt.view.routes
  t.ok(type(rt) == "table" and #rt == 1 and rt[1].quest == ESCORT and (winDots(Wt)) == rt[1].dots and rt[1].dots > 10,
    "Candle's map: the tracked escort's path is drawn, dot for dot (" .. tostring(rt and rt[1] and rt[1].dots) .. ")")
  NS.Game.track(ESCORT, false)
  Wt.paint()
  frame()
  t.ok(#(Wt.view.routes or {}) == 0, "Candle's map: tracking stopped, the path is gone from the view")
  t.eq((winDots(Wt)), 0, "Candle's map: tracking stopped, no dot is left on screen")
  Wt.toggle(false)
  frame()
end
NS = boot({ log = { { header = true, title = "Durotar" }, { id = 788, title = "Cutting Teeth", level = 2 } }, stand = { map = MAP } })
NS.Window.toggle(true)
NS.Window.state:setZone(ZONE, "pick")
frame()
local Wn = NS.Window
t.ok(Wn.frame() and Wn.frame():IsShown() == true and Wn.state.zone == ZONE, "Candle's window on The Barrens")
t.ok(type(Wn.view.routes) == "table" and #Wn.view.routes == 0, "nothing open, the escort not in the log: no path")
Wn.open(ESCORT)
frame()
local wr = Wn.view.routes
if t.ok(type(wr) == "table" and #wr == 1 and wr[1].quest == ESCORT and wr[1].dots > 10,
  "Candle's map: the open quest's path is drawn though it is not in the log (" .. tostring(wr and wr[1] and wr[1].dots) .. " dots)") then
  local place
  for _, p in ipairs(Wn.view.places or {}) do if p.route == true then place = p end end
  t.ok(place and place.quest == ESCORT and place.kind == "go" and place.frame and place.frame.shown == true,
    "where the walk ends is a badge on Candle's map")
  local tip = Wn.spotTip(place)
  t.ok(tip[1].text == NS.Marks.ROUTE_END and tip[#tip].text == NS.Marks.ROUTE_NOTE, "its hover is the game's map's")
  t.ok(type(wr[1].colour) == "table" and wr[1].colour == place.colour, "path and badge share the quest's colour")
  -- review 2026-11-24: look at the dots themselves, not only at the count the view reports
  local nDots, nRims, pool = winDots(Wn)
  t.ok(nDots == wr[1].dots and nRims == nDots, "Candle's map: as many dots (and rims) on screen as the view says (" .. nDots .. ")")
  -- no arrow: every dot is the same round picture at the same size, and nothing moves while nothing changes
  local same, where0 = true, {}
  for i = 1, nDots do
    local d = pool[i].dot
    if not (tostring(d.texture):find("dot.tga", 1, true) and d.width == pool[1].dot.width and d.height == d.width) then same = false end
    where0[i] = d.point[4] .. "," .. d.point[5]
  end
  t.ok(same, "no arrow: every dot of the path is the same round picture at the same size")
  for _ = 1, 20 do client.tick(0.25) end
  local moved = false
  for i = 1, nDots do if where0[i] ~= pool[i].dot.point[4] .. "," .. pool[i].dot.point[5] then moved = true end end
  t.ok(not moved and (winDots(Wn)) == nDots, "no arrow: five seconds later no dot has moved (nothing travels along the path)")
  -- the quest closed again: gone
  Wn.state:back()
  frame()
  t.ok(#(Wn.view.routes or {}) == 0, "the quest closed: the path is gone from Candle's map")
  t.eq((winDots(Wn)), 0, "the quest closed: no dot is left on Candle's map")
  -- open in Candle's box and seen on the GAME's map, end to end: drawn there while it is open, gone when it closes
  Wn.open(ESCORT)
  frame()
  local GM = NS.WorldMarks
  show()
  map(MAP)
  local function gameDots()
    local _, gp = GM.routeFrame()
    local n = 0
    for _, d in ipairs(gp or {}) do if d.dot.shown == true then n = n + 1 end end
    return n
  end
  t.ok(#(GM.view.routes or {}) == 1 and GM.view.routes[1].quest == ESCORT and gameDots() == GM.view.routes[1].dots and gameDots() > 10,
    "the game's map: the quest open in Candle's box has its path drawn (" .. gameDots() .. " dots)")
  Wn.state:back()
  frame()
  still()
  t.ok(#(GM.view.routes or {}) == 0 and gameDots() == 0, "the game's map: the quest closed, the path and every dot are gone")
  guardClean("the open quest's path on the game's map")
  stand.hide()
  frame()
end
-- an escort with no walk: opening it draws nothing and raises nothing
Wn.open(938)
frame()
t.ok(#(Wn.view.routes or {}) == 0, "Mist open: no path, nothing fails")
for _, l in ipairs(client.chat) do
  if l:find("an error while", 1, true) or l:find("attempt to", 1, true) then t.ok(false, "an error was said: " .. l) break end
end

-- ---- an older data folder that has no paths (review 2026-11-24) ----------------------------------------------------
-- The data addon of before P2-032 has no Q.escortRoute. It is taken off the real data BEFORE the addon loads, so
-- DB.lua sees a folder without it (not a function blanked afterwards). A held, tracked, open escort then draws
-- nothing on either map, its label claims no path, and nothing raises.
do
  client.kdb.load(true)
  local KQ = _G.KoboldDB.part("Quests")
  KQ.escortRoute = nil
  NS = boot({ log = LOG, stand = { map = MAP } })
  t.ok(NS.DB.escortRoute == nil, "older data: DB.escortRoute is not defined")
  t.ok(NS.Marks.routeOn(ESCORT, MAP) == nil, "older data: no route for 898")
  NS.Game.track(ESCORT, true)
  local Wo = NS.Window
  Wo.toggle(true)
  Wo.state:setZone(ZONE, "pick")
  frame()
  Wo.open(ESCORT)
  frame()
  t.ok(#(Wo.view.routes or {}) == 0 and (winDots(Wo)) == 0, "older data: Candle's map draws no path")
  local endBadge
  for _, pl in ipairs(Wo.view.places or {}) do if pl.route == true then endBadge = pl end end
  t.ok(endBadge == nil, "older data: no \"walk ends here\" badge")
  show()
  map(MAP)
  local _, gp = NS.WorldMarks.routeFrame()
  local gn = 0
  for _, d in ipairs(gp or {}) do if d.dot.shown == true then gn = gn + 1 end end
  t.ok(#(NS.WorldMarks.view.routes or {}) == 0 and gn == 0 and NS.WorldMarks.lastErr == false, "older data: the game's map draws no path, no error")
  local tipN
  for _, l in ipairs(NS.Labels.of(NS.DB.quest(ESCORT, "H"), "H")) do if l.key == "escort" then tipN = l.tip end end
  t.ok(type(tipN) == "string" and tipN:find(NS.Labels.ESCORT_NO_PATH, 1, true) ~= nil and tipN:find("draws the path", 1, true) == nil,
    "older data: the Escort label says no path is known (" .. tostring(tipN) .. ")")
  for _, l in ipairs(client.chat) do
    if l:find("an error while", 1, true) or l:find("attempt to", 1, true) then t.ok(false, "older data: an error was said: " .. l) break end
  end
  guardClean("older data")
  client.kdb.load(true)                  -- the whole data again for what follows
end

-- ---- a path recorded in Forever (ticket P2-047) -------------------------------------------------------------------
-- No real trail exists yet, so a made-up one is laid over the data addon for Lost in the Shadows (99123, new in
-- Forever, Durotar): the shape build/quests/escorts.py writes (R.escortsRecorded). It must draw exactly like the
-- others, and its hover and its label must say it was recorded in Forever, not taken from the original game.
do
  local REC, DUR = 99123, 1411
  NS = boot({ log = { { header = true, title = "Durotar" }, { id = REC, title = "Lost in the Shadows", level = 8 },
    { id = ESCORT, title = "Free From the Hold", level = 20 } }, stand = { map = DUR } })
  Mk, DB = NS.Marks, NS.DB
  t.ok(DB.escortRoute(REC) == nil, "as shipped today: no path for Lost in the Shadows")
  local parts = { "1" }
  for i = 0, 8 do
    local _, n, w = DB.mapWorld(DUR, 46 + i * 0.5, 78 + (i % 3) * 0.4)
    parts[#parts + 1] = math.floor(n + 0.5) .. "," .. math.floor(w + 0.5)
  end
  local R = _G.KoboldDB.raw.quests
  R.escortRecordedMeta = { routes = 1, points = 9, source = "kobold-collector" }
  R.escortsRecorded = { [REC] = table.concat(parts, ";") }
  _G.KoboldDB.part("Quests").reset()
  Mk.forgetRoutes()
  local raw2 = DB.escortRoute(REC)
  t.ok(type(raw2) == "table" and raw2.recorded == true and raw2.source == "kobold-collector" and #raw2.points == 9,
    "the data now has a recorded walk for it, marked recorded")
  local rr = Mk.routeOn(REC, DUR)
  t.ok(type(rr) == "table" and rr.recorded == true and #rr.segs == 1 and rr.last and near(rr.last[1], 50, 0.2),
    "routeOn: the recorded walk on Durotar, marked recorded")
  t.ok(Mk.routeOn(ESCORT, 1413) and Mk.routeOn(ESCORT, 1413).recorded == nil, "cmangos' walk is not marked recorded")
  local dots = Mk.routeDots(rr, 1000, 1000, 7)
  t.ok(#dots >= 5, "its dots are laid out by the same rule (" .. #dots .. ")")
  -- Candle's own map: tracked, so it draws; the badge's hover says recorded in Forever
  NS.Game.track(REC, true)
  NS.Window.toggle(true)
  NS.Window.state:setZone("m1411", "pick")
  frame()
  local W2 = NS.Window
  local wr2 = W2.view.routes
  if t.ok(type(wr2) == "table" and #wr2 == 1 and wr2[1].quest == REC and wr2[1].dots >= 5,
    "Candle's map draws the recorded path as dots (" .. tostring(wr2 and wr2[1] and wr2[1].dots) .. ")") then
    t.eq((winDots(W2)), wr2[1].dots, "the recorded path: as many dots on screen as the view says")
    local place
    for _, p in ipairs(W2.view.places or {}) do if p.route == true then place = p end end
    if t.ok(place and place.quest == REC and place.kind == "go" and place.recorded == true, "its end is the same badge") then
      local tip = W2.spotTip(place)
      t.ok(tip[1].text == Mk.ROUTE_END and tip[#tip].text == Mk.ROUTE_NOTE_RECORDED,
        "the hover says it was recorded in Forever (" .. tostring(tip[#tip].text) .. ")")
      t.ok(tip[#tip].text:find("recorded in Forever", 1, true) ~= nil and tip[#tip].text:find("original game", 1, true) == nil,
        "and does not call it the original game's")
    end
  end
  -- the game's map: the same dots and the same hover
  show()
  map(DUR)
  local dr
  for _, d in ipairs(NS.WorldMarks.view.spots or {}) do if d.route == true then dr = d end end
  t.ok(#(NS.WorldMarks.view.routes or {}) == 1 and NS.WorldMarks.view.routes[1].quest == REC,
    "the game's map draws the recorded path too")
  if t.ok(dr and dr.recorded == true, "its end badge is marked recorded") then
    local tip = NS.WorldMarks.spotTip(dr)
    t.ok(tip[#tip].text == Mk.ROUTE_NOTE_RECORDED, "the game's map: the hover says recorded in Forever")
  end
  guardClean("the recorded path")
  -- the quest page's Escort label
  local tipL
  for _, l in ipairs(NS.Labels.of(DB.quest(REC, "H"), "H")) do if l.key == "escort" then tipL = l.tip end end
  t.ok(type(tipL) == "string" and tipL:find(NS.Labels.ESCORT_PATH_RECORDED, 1, true) ~= nil,
    "the Escort label says the path was recorded in Forever (" .. tostring(tipL) .. ")")
  local tipO
  for _, l in ipairs(NS.Labels.of(DB.quest(ESCORT, "H"), "H")) do if l.key == "escort" then tipO = l.tip end end
  t.ok(type(tipO) == "string" and tipO:find(NS.Labels.ESCORT_PATH, 1, true) ~= nil, "an original-game path still says so")
  R.escortRecordedMeta, R.escortsRecorded = nil, nil
  _G.KoboldDB.part("Quests").reset()
  Mk.forgetRoutes()
  -- the recorded walk taken out of the data again: its dots leave Candle's map (review 2026-11-24: look at the dots)
  W2.paint()
  frame()
  t.ok(#(W2.view.routes or {}) == 0 and (winDots(W2)) == 0, "the recorded walk gone from the data: no dot is left on Candle's map")
end

t.done("escort_mock")
