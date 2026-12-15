-- The map widget and pins (PLAN.md M5, 5b "Map" / "Pins") against the shared stand-in client.
--   luajit tests/lua/map_mock.lua KoboldsCandle
-- Owned by the mapwidget session. Stand-ins the shared client lacks (GameTooltip, hooksecurefunc,
-- GetCursorPosition, realistic GetMapRectOnMap) are defined here after client.install().
local dir = (arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local function say(s) io.stdout:write(s, string.char(10)) end

-- ---- files -----------------------------------------------------------------------------------------------------------
local tocFiles = {}
do
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then tocFiles[#tocFiles + 1] = line end
  end
  f:close()
end
local function exists(name)
  local f = io.open(dir .. "/" .. name, "r")
  if f then f:close() return true end
  return false
end
-- the .toc's files with ours placed after the shell (where 5b puts them), whatever the .toc says today
local function fullList()
  local out, seen = {}, {}
  for _, f in ipairs(tocFiles) do
    if f ~= "CandleMap.lua" and f ~= "Pins.lua" and exists(f) then
      if f == "CandleEntry.lua" and not seen.ours then out[#out + 1] = "CandleMap.lua" out[#out + 1] = "Pins.lua" seen.ours = true end
      out[#out + 1] = f
      if f == "CandleShell.lua" then out[#out + 1] = "CandleMap.lua" out[#out + 1] = "Pins.lua" seen.ours = true end
    end
  end
  if not seen.ours then out[#out + 1] = "CandleMap.lua" out[#out + 1] = "Pins.lua" end
  return out
end
local LIGHT = {}           -- no data: the widget must work without DB
for _, f in ipairs({ "Core.lua", "CandleUI.lua", "CandleShell.lua" }) do if exists(f) then LIGHT[#LIGHT + 1] = f end end
LIGHT[#LIGHT + 1] = "DataMaps.lua"
LIGHT[#LIGHT + 1] = "CandleMap.lua"
LIGHT[#LIGHT + 1] = "Pins.lua"

-- ---- the stand-in additions -------------------------------------------------------------------------------------------
local hooks
local cursor = { 0, 0 }
local RECTS = {            -- child > parent: l, r, t, b (made up, shaped like GetMapRectOnMap's return)
  ["1411>1414"] = { 0.60, 0.70, 0.40, 0.55 }, ["1413>1414"] = { 0.45, 0.62, 0.38, 0.80 },
  ["1454>1414"] = { 0.58, 0.64, 0.38, 0.45 }, ["2524>1414"] = { 0.68, 0.74, 0.58, 0.66 },
  ["1454>1411"] = { 0.30, 0.55, 0.00, 0.20 },
  ["1414>947"] = { 0.05, 0.40, 0.10, 0.90 }, ["1415>947"] = { 0.60, 0.95, 0.10, 0.90 },
  ["1423>1415"] = { 0.50, 0.70, 0.10, 0.30 },
}
local function extend(S)
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  S.maps[1423] = { name = "Eastern Plaguelands", mapType = 3, parent = 1415 }
  S.maps[1477] = nil
  hooks = {}
  _G.hooksecurefunc = function(a, b, c)
    if type(a) == "table" then hooks[#hooks + 1] = { t = a, name = b, fn = c } else hooks[#hooks + 1] = { name = a, fn = b } end
  end
  _G.GetCursorPosition = function() return cursor[1], cursor[2] end
  local tip = client.frame("GameTooltip", "GameTooltip", _G.UIParent)
  tip.SetText = function(self, s) self.lines = { s } end
  tip.AddLine = function(self, s) self.lines = self.lines or {} self.lines[#self.lines + 1] = s end
  _G.GameTooltip = tip
  C_Map.GetMapRectOnMap = function(child, top)
    local r = RECTS[child .. ">" .. top]
    if r then return r[1], r[2], r[3], r[4] end
  end
  return S
end

local function fireHooks(name)
  for _, h in ipairs(hooks) do if h.name == name then h.fn() end end
end

-- A recording proxy over a stand-in Blizzard frame: every method call is logged by name, every field write too.
local READS = { GetCanvas = true, GetMapID = true, GetWidth = true, GetHeight = true, GetFrameLevel = true,
  IsShown = true, GetEffectiveScale = true, GetLeft = true, GetTop = true, GetName = true, GetParent = true,
  -- read by WorldMap.lua's adapter (M1 / D1, 2026-11-19; the full .toc is loaded here): reads too
  IsVisible = true, GetCanvasScale = true, GetScale = true, IsMaximized = true, GetRight = true,
  -- the frame levels of ours (WorldMap.lua A.levels, 2026-11-19): the pin level manager and the canvas's children
  GetPinFrameLevelsManager = true, GetChildren = true }
local function recorder(name, target, log)
  local proxy
  proxy = setmetatable({}, {
    __index = function(_, k)
      local v = target[k]
      if type(v) == "function" then
        return function(self, ...)
          log[#log + 1] = name .. ":" .. tostring(k)
          if self == proxy then self = target end
          return v(self, ...)
        end
      end
      return v
    end,
    __newindex = function(_, k, v) log[#log + 1] = "WRITE " .. name .. "." .. tostring(k) rawset(target, k, v) end,
  })
  return proxy
end

local blizLog
local function wrapWorldMap(w, h)
  blizLog = {}
  local wm = _G.WorldMapFrame
  local canvas = client.canvas
  canvas.width, canvas.height = w or 1002, h or 668
  local canvasP = recorder("canvas", canvas, blizLog)
  rawset(wm, "GetCanvas", function() return canvasP end)
  wm.shown = true
  local wmP = recorder("WorldMapFrame", wm, blizLog)
  _G.WorldMapFrame = wmP
  return wmP, canvasP, canvas
end
local function blizMutations()
  local bad = {}
  for _, e in ipairs(blizLog or {}) do
    local m = e:match(":(.+)$")
    if e:match("^WRITE") or (m and not READS[m] and m ~= "HookScript") then bad[#bad + 1] = e end
  end
  return bad
end

local function boot(files, opts)
  opts = opts or {}
  local S = extend(client.install(opts.state))
  if opts.before then opts.before(S) end
  client.load(dir, files)
  client.login()
  return _G.KoboldsCandleNS, S
end

local function find(rows, kind)
  local out = {}
  for _, r in ipairs(rows) do if r.kind == kind then out[#out + 1] = r end end
  return out
end
local function approx(a, b, eps) return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6) end

-- ===================================================================================================================
-- 1. Pure geometry (no frames)
-- ===================================================================================================================
local NS = boot(LIGHT)
local Map = NS.Map
t.ok(type(Map) == "table" and type(Map.create) == "function", "NS.Map.create exists")

do -- base art: a 1002 x 668 layer of 256 px tiles = 4 x 3, last column and row cut
  local tiles, cols, rows = Map.layerTiles({ w = 1002, h = 668, tileW = 256, tileH = 256 })
  t.eq(#tiles, 12, "12 base tiles")
  t.eq(cols, 4, "4 columns") t.eq(rows, 3, "3 rows")
  t.eq(tiles[1].x, 0, "tile 1 at x 0") t.eq(tiles[5].y, 256, "tile 5 starts row 2") t.eq(tiles[5].col, 1, "tile 5 in column 1")
  t.eq(tiles[4].w, 234, "last column 234 wide") t.ok(approx(tiles[4].u, 234 / 256), "last column cropped to 234/256")
  t.eq(tiles[12].h, 156, "last row 156 high") t.ok(approx(tiles[12].v, 156 / 256), "last row cropped to 156/256")
  t.eq(tiles[6].w, 256, "inner tile full width") t.eq(tiles[6].u, 1, "inner tile uncropped")
  local sumW = 0
  for i = 1, 4 do sumW = sumW + tiles[i].w end
  t.eq(sumW, 1002, "a row of tiles is the layer's width")
  local e = Map.layerTiles({ w = 512, h = 512, tileW = 256, tileH = 256 })
  t.eq(#e, 4, "an exact layer: 4 tiles") t.eq(e[4].u, 1, "exact layer: no crop")
  t.eq(#Map.layerTiles({}), 0, "no layer: no tiles")
end

do -- reveal pieces: real rows of DataMaps.lua
  local p = Map.parsePiece("462;210;277;448;7938948,7938949")     -- Mulgore
  t.ok(p and p.w == 462 and p.h == 210 and p.x == 277 and p.y == 448 and #p.files == 2, "parse a piece")
  local tl = Map.pieceTiles(p, 256, 256)
  t.eq(#tl, 2, "462 x 210: two tiles")
  t.eq(tl[1].x, 277, "first tile at the offset") t.eq(tl[1].w, 256, "first tile full width") t.eq(tl[1].u, 1, "first tile uncropped")
  t.eq(tl[2].x, 533, "second tile 256 to the right") t.eq(tl[2].w, 206, "last column 462 % 256 = 206")
  t.ok(approx(tl[2].u, 206 / 256), "last column cut from a 256 file") t.ok(approx(tl[1].v, 210 / 256), "last row 210 of a 256 file")
  t.eq(tl[2].file, 7938949, "files row by row")
  local q = Map.pieceTiles(Map.parsePiece("128;128;464;33;8074096"), 256, 256)
  t.eq(#q, 1, "128 x 128: one tile") t.eq(q[1].u, 1, "a 128 piece fills its 128 file") t.eq(q[1].w, 128, "128 wide")
  local r = Map.pieceTiles(Map.parsePiece("376;384;626;253;7975729,7975730,7975731,7975732"), 256, 256)  -- Alterac
  t.eq(#r, 4, "376 x 384: 2 x 2 tiles")
  t.eq(r[3].y, 253 + 256, "tile 3 starts the second row") t.eq(r[3].x, 626, "tile 3 in the first column")
  t.eq(r[4].w, 120, "376 % 256 = 120") t.ok(approx(r[4].u, 120 / 128), "120 of a 128 file")
  t.eq(r[4].h, 128, "384 % 256 = 128") t.ok(approx(r[4].v, 1), "128 of a 128 file")
  t.eq(r[4].file, 7975732, "fourth file last")
  t.ok(Map.parsePiece("0;0;1;1;5") == nil, "a 0 x 0 piece is no piece")
  t.ok(Map.parsePiece("10;10;1;1;") == nil, "a piece without files is no piece")
  t.ok(Map.parsePiece(5) == nil and Map.parsePiece("junk") == nil, "junk is no piece")
  t.eq(Map.fileSize(206), 256, "file size 206 -> 256") t.eq(Map.fileSize(10), 16, "file size at least 16")
  t.eq(Map.fileSize(64), 64, "file size 64 -> 64")
  t.eq(Map.pieceString({ textureWidth = 256, textureHeight = 128, offsetX = 3, offsetY = 4, fileDataIDs = { 9, 10 } }),
    "256;128;3;4;9,10", "a GetExploredMapTextures entry in the saved shape")
  t.ok(Map.pieceString({ textureWidth = 1 }) == nil, "a broken entry gives nothing")
end

do -- the union of shipped and recorded pieces
  local u, counts = Map.unionPieces({ { name = "shipped", list = { "256;256;0;0;1", "128;128;10;10;2" } },
    { name = "recorded", list = { "128;128;10;10;2", "64;64;500;500;3", "bad" } }, { name = "live", list = nil } })
  t.eq(#u, 3, "union: three pieces") t.eq(counts.shipped, 2, "two shipped") t.eq(counts.recorded, 1, "one recorded not shipped")
  t.eq(counts.live, 0, "none live") t.eq(u[3].src, "recorded", "the recorded piece is marked so")
end

do -- every shipped piece: tiles = files, inside the map, rows and columns add up to the piece
  local pieces, tilesOK, inside, sums = 0, 0, 0, 0
  for _, list in pairs(NS.DataMaps or {}) do
    for _, s in ipairs(list) do
      local p = Map.parsePiece(s)
      pieces = pieces + 1
      local tl = p and Map.pieceTiles(p, 256, 256) or {}
      if p and #tl == #p.files then tilesOK = tilesOK + 1 end
      local ok, wide = true, math.ceil((p and p.w or 0) / 256)
      local rowW, colH = 0, 0
      for i, x in ipairs(tl) do
        if x.x < 0 or x.y < 0 or x.x + x.w > 1002 or x.y + x.h > 668 or x.u <= 0 or x.u > 1 or x.v <= 0 or x.v > 1 then ok = false end
        if i <= wide then rowW = rowW + x.w end
        if (i - 1) % wide == 0 then colH = colH + x.h end
      end
      if ok then inside = inside + 1 end
      if p and rowW == p.w and colH == p.h then sums = sums + 1 end
    end
  end
  t.ok(pieces >= 500, "DataMaps.lua has its pieces (" .. pieces .. ")")
  t.eq(tilesOK, pieces, "every shipped piece: one tile per file")
  t.eq(inside, pieces, "every shipped tile inside 1002 x 668 with a sound crop")
  t.eq(sums, pieces, "every shipped piece: its tiles add up to its size")
end

do -- fit, pixels, hit testing, a child's point on its parent
  local w, h, x, y, s = Map.fit(1002, 668, 240, 160)
  t.ok(approx(w, 240) and approx(h, 668 * 240 / 1002) and approx(x, 0) and approx(y, (160 - h) / 2), "fit 240 x 160: full width, centred")
  w, h, x, y = Map.fit(1002, 668, 360, 300)
  t.ok(approx(w, 360) and approx(y, (300 - h) / 2), "fit 360 x 300: centred vertically")
  w, h, x = Map.fit(1002, 668, 700, 300)
  t.ok(approx(h, 300) and approx(x, (700 - w) / 2), "fit 700 x 300: full height, centred")
  local px, py = Map.toPixel(50, 25, 400, 200)
  t.ok(px == 200 and py == 50, "map units to pixels")
  local areas = { { name = "big", rect = { l = 0, r = 1, t = 0, b = 1 } }, { name = "small", rect = { l = 0.4, r = 0.5, t = 0.4, b = 0.5 } },
                  { name = "side", rect = { l = 0.8, r = 0.9, t = 0.1, b = 0.2 } } }
  t.eq(Map.hitTest(0.45, 0.45, areas).name, "small", "overlap: the smallest rect wins")
  t.eq(Map.hitTest(0.2, 0.7, areas).name, "big", "only the big rect")
  t.eq(Map.hitTest(0.4, 0.5, areas).name, "small", "edges count")
  t.ok(Map.hitTest(1.5, 0.5, areas) == nil, "outside: nothing")
  t.ok(Map.hitTest(nil, 0.5, areas) == nil, "no point: nothing")
  local ex, ey = Map.onParent(50, 50, { l = 0.6, r = 0.7, t = 0.4, b = 0.6 })
  t.ok(approx(ex, 65) and approx(ey, 50), "a child's centre on its parent")
  t.eq(Map.giverTone({ "red", "yellow", "dim" }), "yellow", "giver tone: what can be taken beats locked")
  t.eq(Map.giverTone({ "red", "gold" }), "gold", "giver tone: ready first")
  t.eq(Map.giverTone({ "dim" }), "dim", "giver tone: all done")
end

-- ===================================================================================================================
-- 2. The widget on the real data
-- ===================================================================================================================
local full = fullList()
local zoneHits, giverHits, countAsked = {}, {}, {}
NS = boot(full)
Map = NS.Map
local Pins = NS.Pins
t.ok(type(NS.DB) == "table" and type(NS.Model) == "table", "real DB and Model loaded")
t.ok(type(Pins) == "table" and type(Pins.add) == "function", "NS.Pins exists")
local env = NS.env()
t.ok(type(env) == "table" and env.side == "H", "the Horde troll's env")

local page = client.frame("Frame", nil, _G.UIParent)     -- a stub page, as the Zones page will use it
local map = Map.create(page, {
  onZone = function(k) zoneHits[#zoneHits + 1] = k end,
  onGiver = function(g, h) giverHits[#giverHits + 1] = { g, h } end,
  countText = function(k) countAsked[k] = true return k == "m1411" and "12 / 59" or nil end,
})
t.ok(type(map) == "table" and type(map.frame) == "table", "map.frame")
for _, name in ipairs({ "Layout", "Show", "Current", "SetMarkers", "Highlight", "Refresh", "Rows" }) do
  t.ok(type(map[name]) == "function", "map:" .. name)
end

map:Layout(360, 300)
map:Show(nil)
local id0, key0 = map:Current()
t.eq(id0, 947, "nil shows the world (from the player's map up to the top below Cosmic)")
t.eq(key0, NS.DB and NS.DB.zone("m947") and "m947" or nil, "the world's zone key only when the data has one")
local rows = map:Rows()
t.eq(rows[1].kind, "map", "first row names the map") t.eq(rows[1].left, "Azeroth", "the world's name from GetMapInfo")
local zr = find(rows, "zone")
t.eq(#zr, 2, "the world: two continents to click (" .. #zr .. ")")

-- the continent, its zones and their counts
map:Show(1414)
rows = map:Rows()
zr = find(rows, "zone")
t.eq(#zr, 4, "Kalimdor: four zones to click")
local durotar
for _, r in ipairs(zr) do if r.key == "m1411" then durotar = r end end
t.ok(durotar and durotar.count == "12 / 59", "each zone shows countText(zoneKey)")
t.ok(countAsked.m1413 and countAsked.m1454, "countText asked for every zone")
t.ok(map.pools.label and map.pools.label.used == 4, "names drawn on a continent at 360 wide")
local art = find(rows, "art")[1]
t.ok(art and art.tiles == 12, "12 base tiles drawn")
t.ok(approx(art.w, 360) and approx(art.h, 668 * 360 / 1002), "the canvas keeps the map's shape (" .. tostring(art.w) .. " x " .. tostring(art.h) .. ")")

-- hover: outline without a highlight texture, the game's texture when it gives one
local a = map:HoverAt(0.65, 0.47)
t.ok(a and a.key == "m1411", "hover finds Durotar by its rect")
t.eq(a.highlight, "outline", "no highlight texture: a plain outline")
t.ok(map.outline[1].shown == true, "the outline shows")
t.ok(_G.GameTooltip.lines and _G.GameTooltip.lines[1] == "Durotar" and _G.GameTooltip.lines[2] == "12 / 59", "hover tooltip: name and count")
C_Map.GetMapHighlightInfoAtPosition = function(id, x, y) return 555, nil, 0.8, 0.7, 0.1, 0.15, 0.6, 0.4 end
map:HoverAt(nil)
a = map:HoverAt(0.65, 0.47)
t.eq(a.highlight, "texture", "the game's highlight texture used when it gives one")
t.eq(map.hiTex.texture, 555, "highlight texture file")
t.ok(map.outline[1].shown == false, "no outline then")
C_Map.GetMapHighlightInfoAtPosition = function() return nil end
t.ok(map:HoverAt(0.02, 0.02) == nil, "hover outside every zone: nothing")
-- the game's own answer beats the rectangle
C_Map.GetMapInfoAtPosition = function(id, x, y) return { mapID = 1413, name = "The Barrens", mapType = 3 } end
t.eq(map:HoverAt(0.65, 0.47).key, "m1413", "GetMapInfoAtPosition's child wins over the rect")
C_Map.GetMapInfoAtPosition = function(id) return { mapID = id } end
map:HoverAt(nil)

-- a click through the canvas's own script reaches onZone and opens the zone
local cv = map.canvas
cursor[1], cursor[2] = 100 + 0.65 * cv.kW, 500 - 0.47 * cv.kH     -- the stand-in's GetLeft 100, GetTop 500
cv.scripts.OnMouseUp(cv, "LeftButton")
t.eq(zoneHits[#zoneHits], "m1411", "a left click on Durotar calls onZone(\"m1411\")")
local id1, key1 = map:Current()
t.ok(id1 == 1411 and key1 == "m1411", "the click opens Durotar")
-- right click goes up
cv.scripts.OnMouseUp(cv, "RightButton")
t.eq((map:Current()), 1414, "a right click goes up to Kalimdor")
map:Up()
t.eq((map:Current()), 947, "Up again: the world")
map:Up()
t.eq((map:Current()), 947, "Up on the world stays on the world")
t.ok(map.up.shown == false, "no Up button on the world")

-- the zone: no fog, givers by hub
map:Show("m1411")
rows = map:Rows()
local rev = find(rows, "reveal")[1]
t.ok(rev and rev.counts.shipped == #NS.DataMaps[1411], "Durotar's shipped pieces drawn (" .. tostring(rev and rev.counts.shipped) .. ")")
t.eq(rev.counts.live, 1, "the piece the game reveals now is added")
t.ok(#find(rows, "note") == 0, "no note on a map the table has")
local hubs = NS.Model.hubs("m1411", "H")
local hr, gr = find(rows, "hub"), find(rows, "giver")
t.eq(#hr, #hubs, "one hub row per Model.hubs hub (" .. #hubs .. ")")
local sameGroups, total = true, 0
for i, h in ipairs(hubs) do
  if not hr[i] or hr[i].key ~= h.key then sameGroups = false end
  for _, g in ipairs(h.givers) do
    total = total + 1
    local found = false
    for _, r in ipairs(gr) do if r.key == g.key and r.hub == h.key then found = true end end
    if not found then sameGroups = false end
  end
end
t.ok(sameGroups, "every giver drawn under the hub Model.hubs gives it")
t.eq(#gr, total, "one marker per giver (" .. total .. ")")
t.eq(map.pools.giver.used, total, "the marker buttons drawn")
-- hover lists the giver's quests with their states
local g1 = hubs[1].givers[1]
local hov = map:HoverRows(g1.key)
t.eq(#hov, #g1.quests, "hover rows: one per quest of " .. g1.name)
local q1 = NS.DB.quest(hov[1].quest, "H")
local st1 = NS.Rules.state(q1, env)
t.eq(hov[1].state, st1, "hover row state = Rules.state")
t.eq(hov[1].colour, (NS.Rules.colour(q1, env, st1)), "hover row colour = Rules.colour")
t.ok(#map:HoverRows(hubs[1].key) >= #hov, "hover rows of a hub: all its givers' quests")
-- the marker's own scripts: hover tooltip, click to onGiver
local btn
for i = 1, map.pools.giver.used do
  local b = map.pools.giver.list[i]
  if b.giver and b.giver.key == g1.key then btn = b end
end
t.ok(btn ~= nil, "the giver's marker exists")
btn.scripts.OnEnter(btn)
t.eq(_G.GameTooltip.lines[1], g1.name, "marker tooltip: the giver's name")
t.ok(#_G.GameTooltip.lines >= 2, "marker tooltip lists quests")
btn.scripts.OnClick(btn, "LeftButton")
t.ok(giverHits[#giverHits][1] == g1.key and giverHits[#giverHits][2] == hubs[1].key, "a click calls onGiver(giverKey, hubKey)")
rows = map:Rows()
local lit = 0
for _, r in ipairs(find(rows, "giver")) do if r.highlight then lit = lit + 1 end end
t.eq(lit, 1, "the clicked giver is highlighted")
map:Highlight(hubs[1].key)
lit = 0
for _, r in ipairs(find(map:Rows(), "giver")) do if r.highlight then lit = lit + 1 end end
t.eq(lit, #hubs[1].givers, "Highlight(hubKey) lights its givers")
map:Highlight(nil)
-- the route: one NPC at a time
t.ok(map:ShowRoute("n:3140"), "Show route for an NPC with a path")
local route = find(map:Rows(), "route")
t.ok(#route == 1 and route[1].points == 7, "one route drawn, 7 points")
t.ok(map:ShowRoute("n:3191"), "a second NPC's route")
route = find(map:Rows(), "route")
t.ok(#route == 1 and route[1].key == "n:3191", "still one route: the new one replaced the old")
t.ok(not map:ShowRoute("n:3143"), "no route for an NPC without a path")
t.ok(map.pools.routeDot and map.pools.routeDot.used > 0, "no Line objects in the stand-in: dots along the path")
-- the giver's menu's items: route, pin (the popup menu itself went with the old kit, 2026-11-18)
btn.scripts.OnClick(btn, "RightButton")
local menu = map.lastMenu
local names = {}
for _, it in ipairs(menu or {}) do if it.text then names[it.text] = it end end
t.ok(names["Pin on map"] ~= nil, "giver menu: Pin on map")
map:ShowRoute(nil)
t.eq(#find(map:Rows(), "route"), 0, "route hidden")
-- markers off
map:SetMarkers(false)
t.eq(#find(map:Rows(), "giver"), 0, "SetMarkers(false): no givers")
t.ok(map.pools.giver.list[1].shown == false, "marker frames hidden")
map:SetMarkers(true)
t.eq(#find(map:Rows(), "giver"), total, "SetMarkers(true): givers back")

-- recorded pieces: added to a shipped map, alone on a map the table lacks, a note when nothing is known
KoboldsCandleDB.collect.explored[1411] = { NS.DataMaps[1411][1], "64;64;10;10;424242" }
map:Refresh()
rev = find(map:Rows(), "reveal")[1]
t.eq(rev.counts.recorded, 1, "a recorded piece the table lacks is added, the duplicate is not")
map:Show(2524)
local note = find(map:Rows(), "note")[1]
t.ok(note and note.left:find("not known yet", 1, true), "a map nobody has pieces for: a quiet note")
KoboldsCandleDB.collect.explored[2524] = { "256;256;100;100;99" }
map:Refresh()
note = find(map:Rows(), "note")[1]
rev = find(map:Rows(), "reveal")[1]
t.ok(rev.counts.recorded == 1 and note and note.left:find("what you have explored", 1, true), "recorded pieces alone, with a note")
t.eq(#find(map:Rows(), "giver"), 0, "no givers where the data has no zone")

-- the tile size is the layer's own (MapExplorationPinMixin reads tileWidth / tileHeight of the layer), 256 only as a fallback
do
  local realLayers = C_Map.GetMapArtLayers
  local layerTile
  C_Map.GetMapArtLayers = function(id)
    local l = realLayers(id)
    if l and l[1] then l[1].tileWidth, l[1].tileHeight = layerTile, layerTile end
    return l
  end
  KoboldsCandleDB.collect.explored[2524] = { "256;128;0;0;71,72", "300;100;500;300;73,74,75" }
  layerTile = 128
  map:Show(2524)
  local mdl = map.model
  t.ok(mdl.layer.tileW == 128 and mdl.layer.tileH == 128, "the layer's tile size is used (128)")
  t.eq(#mdl.tiles, 8 * 6, "base art in 128 px tiles: 8 x 6")
  local byFile = {}
  for _, x in ipairs(mdl.revealTiles) do byFile[x.file] = x end
  t.ok(byFile[71] and byFile[72] and byFile[71].x == 0 and byFile[72].x == 128 and byFile[72].w == 128 and byFile[72].u == 1,
    "a 256 piece in 128 px tiles: two full tiles side by side")
  t.ok(byFile[75] and byFile[75].x == 756 and byFile[75].w == 44 and approx(byFile[75].u, 44 / 64) and approx(byFile[73].v, 100 / 128),
    "a 300 x 100 piece in 128 px tiles: last column 44 of a 64 file, row 100 of a 128 file")
  layerTile = nil
  map:Refresh()
  t.ok(map.model.layer.tileW == 256 and #map.model.tiles == 12, "no tile size from the layer: 256")
  layerTile = 0
  map:Refresh()
  t.ok(map.model.layer.tileW == 256, "a tile size of 0: 256")
  C_Map.GetMapArtLayers = realLayers
  KoboldsCandleDB.collect.explored[2524] = nil
end

-- what the game reveals now: a mouse-over piece is a highlight, not ground; a draw-on-top piece goes one sublevel up
do
  local S = client.state
  local keep = S.explored[1411]
  S.explored[1411] = {
    { textureWidth = 128, textureHeight = 128, offsetX = 600, offsetY = 500, isShownByMouseOver = true, fileDataIDs = { 880001 } },
    { textureWidth = 256, textureHeight = 128, offsetX = 700, offsetY = 520, isDrawOnTopLayer = true, fileDataIDs = { 880002 } },
    { textureWidth = 64, textureHeight = 64, offsetX = 10, offsetY = 600, isShownByMouseOver = false, fileDataIDs = { 880003 } },
  }
  local strs, top, hover = Map.livePieces(1411)
  t.eq(#strs, 2, "live pieces: the mouse-over one left out")
  t.eq(hover, 1, "live pieces: one mouse-over piece counted")
  t.ok(top["256;128;700;520;880002"] == true and not top["64;64;10;600;880003"], "live pieces: the draw-on-top one marked")
  map:Show("m1411")
  local files = {}
  for _, x in ipairs(map.model.revealTiles) do files[x.file] = x end
  t.ok(files[880001] == nil, "a mouse-over piece is not drawn as explored ground")
  t.ok(files[880002] and files[880002].top == true and files[880003] and not files[880003].top, "the draw-on-top piece is flagged, the other not")
  t.eq(map.pools.revealTop and map.pools.revealTop.used or 0, 1, "one tile drawn one sublevel up")
  local rv = find(map:Rows(), "reveal")[1]
  t.ok(rv.counts.live == 2 and rv.hoverOnly == 1, "reveal row: 2 live pieces, 1 mouse-over left out")
  S.explored[1411] = keep
  map:Refresh()
end

-- a dungeon key: empty state, its entrance on a click
map:Show("d16544")       -- City of Dalaran: a dungeon with no map of its own, its door in Alterac Mountains (1416)
rows = map:Rows()
local idd, keyd = map:Current()
t.ok(idd == nil and keyd == "d16544", "a dungeon key: no map, the key kept")
local emp = find(rows, "empty")[1]
t.ok(emp and emp.left:find("No map for", 1, true) and emp.entrance and emp.entrance.map == 1416, "empty state names the entrance")
map:ClickAt(nil, nil, "LeftButton")
t.eq((map:Current()), 1416, "a click shows the entrance's map")
map:Show("s61")
t.eq(find(map:Rows(), "empty")[1].left:sub(1, 10), "No map for", "a category: empty state, no error")
map:Show(99999)
t.ok(find(map:Rows(), "empty")[1].left:find("no picture", 1, true), "an unknown map: empty state")
map:Up()
t.eq((map:Current()), 99999 == (map:Current()) and 99999 or (map:Current()), "Up from an unknown map does not error")

-- the stub page lays it out at three sizes
map:Show(1414)
for _, sz in ipairs({ { 240, 160 }, { 360, 300 }, { 700, 480 } }) do
  map:Layout(sz[1], sz[2])
  local r = map:Rows()
  local ar = find(r, "art")[1]
  local fitW, fitH = Map.fit(1002, 668, sz[1], sz[2])
  t.ok(ar and approx(ar.w, fitW) and approx(ar.h, fitH) and ar.w <= sz[1] and ar.h <= sz[2], "layout " .. sz[1] .. " x " .. sz[2] .. ": canvas fits, shape kept")
  t.eq(map.frame.width, sz[1], "frame width " .. sz[1])
  t.eq(#find(r, "zone"), 4, "zones listed at " .. sz[1] .. " x " .. sz[2])
  t.eq(map.pools.label.used, ar.w >= 300 and 4 or 0, "zone names drawn only when there is room (" .. sz[1] .. ")")
end
map:Layout(100, 50)
t.ok(map.frame.width == 240 and map.frame.height == 160, "never smaller than 240 x 160")

-- ===================================================================================================================
-- 3. Pins
-- ===================================================================================================================
local changes = 0
Pins.onChange(function() changes = changes + 1 end)
t.eq(#Pins.list(), 0, "no pins at first")
local p1 = Pins.add({ kind = "start", map = 1411, x = 41.9, y = 66.4, text = "Gornek", quest = 788, key = "n:3143" })
t.eq(p1, 1, "first pin id 1")
t.eq(Pins.add({ kind = "start", map = 1411, x = 41.9, y = 66.4, text = "Gornek", quest = 788, key = "n:3143" }), p1, "the same pin twice: the same id")
local p2 = Pins.add({ kind = "end", map = 1411, x = 52, y = 43, text = "Brakk", quest = 788, key = "n:3139" })
local p3 = Pins.add({ kind = "objective", map = 1454, x = 50, y = 50, text = "Thrall" })
t.ok(p2 == 2 and p3 == 3, "ids grow")
t.ok(changes >= 3, "onChange fired")
local list = Pins.list()
t.ok(list[1].label == "A" and list[2].label == "B" and list[3].label == "C", "letters A, B, C")
t.eq(Pins.find("n:3143"), p1, "find by key") t.eq(Pins.find("n:3143", 788), p1, "find by key and quest")
t.ok(Pins.find("n:3143", 789) == nil, "find: wrong quest") t.ok(Pins.find("n:1") == nil, "find: unknown key")
t.ok(Pins.add({ map = 1411, x = 200, y = 5 }) == nil, "x outside 0 to 100 refused")
t.ok(Pins.add({ kind = "bogus", map = 1411, x = 5, y = 5 }) == nil, "an unknown kind refused")
t.ok(Pins.add({ x = 5, y = 5 }) == nil, "no map refused")
t.ok(Pins.add(nil) == nil, "nothing refused")
t.ok(Pins.remove(p1) == true, "remove") t.ok(Pins.remove(p1) == false, "remove twice: false")
local p4 = Pins.add({ kind = "source", map = 1411, x = 10, y = 10, text = "Scorpid" })
t.eq(Pins.list()[3].label, "A", "a new pin takes the lowest free letter")
t.eq(p4, 4, "ids are never reused")
-- on Candle's map: the zone's own pins, and a zone's pins on its continent
map:Layout(700, 480)
map:Show("m1411")
local pr = find(map:Rows(), "pin")
t.eq(#pr, 3, "Durotar shows its two pins and Orgrimmar's, through Orgrimmar's rect on it")
map:Show(1414)
pr = find(map:Rows(), "pin")
t.eq(#pr, 3, "Kalimdor shows Durotar's and Orgrimmar's pins through their rects")
local brakk
for _, r in ipairs(pr) do if r.id == p2 then brakk = r end end
t.ok(brakk and approx(brakk.x, (0.60 + 0.52 * 0.10) * 100) and approx(brakk.y, (0.40 + 0.43 * 0.15) * 100), "a zone's pin placed on its continent")
local pinBtn = map.pools.pin.list[1]
t.ok(pinBtn.kArt and pinBtn.kArt.texture == Pins.ART.pin, "candle art on Candle's map")
t.ok(map.clear.shown == true, "Clear pins shows while pins are on the map")
-- saved per character, read back after a reload
local saved = KoboldsCandleDB.settings.pins["Testtroll-Stand In"]
t.ok(type(saved) == "table" and #saved == 3, "saved under settings.pins[\"Name-Realm\"]")
saved[#saved + 1] = { id = "x", map = 1411, x = 1, y = 1 }                  -- junk the readers must drop
saved[#saved + 1] = { id = 9, map = 1411, x = 500, y = 1 }
saved[#saved + 1] = { id = 10, map = 1411, x = 5, y = 5, kind = "weird", label = "B", key = "evil", text = 5 }
local before = Pins.list()
client.reload()
extend(client.state)
client.load(dir, full)
client.login()
NS, Pins, Map = _G.KoboldsCandleNS, _G.KoboldsCandleNS.Pins, _G.KoboldsCandleNS.Map
local after = Pins.list()
t.eq(#after, 4, "after a reload: three pins and one repaired (" .. #after .. ")")
local sameAfter = true
for i = 1, 3 do
  local a1, b1 = before[i], after[i]
  if not (a1.id == b1.id and a1.label == b1.label and a1.map == b1.map and a1.x == b1.x and a1.kind == b1.kind and a1.text == b1.text) then sameAfter = false end
end
t.ok(sameAfter, "the three pins come back as they were")
t.ok(after[4].kind == "start" and after[4].key == nil and after[4].text == "" and after[4].label ~= "B", "a broken pin repaired: kind, key, text, letter")
-- /candle pins and clear
client.chat = {}
client.slash("pins")
t.ok(client.said("4 pins (at most 100)") ~= nil, "/candle pins lists them")
t.ok(client.said("Brakk") ~= nil, "/candle pins names a pin")
local pinRows = Pins.rows()
t.eq(#find(pinRows, "legend"), 4, "rows: the legend's four kinds")
t.eq(#find(pinRows, "pin"), 4, "rows: one per pin")
t.ok(find(pinRows, "pin")[1].menu ~= nil, "a pin row has a menu (Remove pin, Clear pins)")
client.slash("pins clear")
t.ok(client.said("Cleared 4 pins.") ~= nil, "/candle pins clear")
t.eq(#Pins.list(), 0, "cleared")
t.ok(#find(Pins.rows(), "none") == 1, "rows: no pins says so")
t.eq(#KoboldsCandleDB.settings.pins["Testtroll-Stand In"], 0, "the saved list is empty too")
-- the cap
for i = 1, 100 do Pins.add({ map = 1411, x = i % 100, y = math.floor(i / 100) + 1 }) end
t.eq(#Pins.list(), 100, "100 pins")
local over, why = Pins.add({ map = 1411, x = 50, y = 50 })
t.ok(over == nil and tostring(why):find("100", 1, true), "the 101st refused, saying the cap")
t.eq(Pins.list()[27].label, "27", "after Z the letters are numbers")
Pins.clear()
-- the settings: /candle pins world / art (the Settings page's "Map pins" card went with the old window)
client.chat = {}
client.slash("pins world off")
t.ok(KoboldsCandleDB.settings.pinsWorld == false and client.said("world map: off") ~= nil, "/candle pins world off")
client.slash("pins world on")
t.ok(KoboldsCandleDB.settings.pinsWorld == true, "/candle pins world on")
client.chat = {}
client.slash("pins")
t.ok(client.said("/candle pins world on|off") ~= nil, "with no pins, /candle pins names its settings")
-- plain art
KoboldsCandleDB.settings.pinArt = "plain"
Pins.add({ kind = "end", map = 1411, x = 20, y = 20, text = "plain" })
local m2 = Map.create(page, {})
m2:Layout(360, 300)
m2:Show("m1411")
t.ok(m2.pools.pin.list[1].kPlain == true, "settings.pinArt = \"plain\": a tinted square")
KoboldsCandleDB.settings.pinArt = "nonsense"
t.eq(Pins.artMode(), "candle", "a bad pinArt reads as candle")
Pins.clear()

-- 3b. Zoom and pan (MAPWIN, 2026-11-20; notes/window.md 0 and 14)
do
  t.eq(Map.zoomStep(1, 1), 1.25, "zoomStep: one in from 1x")
  t.eq(Map.zoomStep(4, 1), 4, "zoomStep: 4x is the most")
  t.eq(Map.zoomStep(1, -1), 1, "zoomStep: 1x is the least")
  t.eq(Map.zoomStep(2, -1), 1.6, "zoomStep: one out from 2x")
  t.eq(Map.zoomStep(1.7, 1), 2, "zoomStep: between steps goes to the next")
  t.eq(Map.clampCentre(0.1, 2), 0.25, "clampCentre: no blank past the left edge at 2x")
  t.eq(Map.clampCentre(0.9, 4), 0.875, "clampCentre: no blank past the right edge at 4x")
  t.eq(Map.clampCentre(0.1, 1), 0.5, "clampCentre: 1x is always the middle")
  local cx, cy = Map.zoomAbout(1, 0.5, 0.5, 2, 0.5, 0.5)
  t.ok(cx == 0.5 and cy == 0.5, "zoomAbout the centre keeps the centre")
  cx, cy = Map.zoomAbout(1, 0.5, 0.5, 2, 0.4, 0.6)
  t.ok(math.abs(cx - 0.45) < 1e-9 and math.abs(cy - 0.55) < 1e-9, "zoomAbout a point: that point stays where it was on screen")
  local l, tp, cw, ch = Map.viewBox(100, 50, 0, 0, 2, 0.5, 0.5)
  t.ok(l == -50 and tp == -25 and cw == 200 and ch == 100, "viewBox: 2x about the middle")
  local px, py = Map.toView(0.5, 0.5, 100, 50, 2, 0.5, 0.5)
  t.ok(px == 50 and py == 25 and Map.toView(0.1, 0.5, 100, 50, 2, 0.5, 0.5) == nil, "toView: the middle; outside is nil")

  local views = {}
  local misses = 0
  local zm = Map.create(page, { onView = function(how) views[#views + 1] = how end, onMiss = function() misses = misses + 1 end })
  zm:Layout(600, 400)
  zm:Show("m1411")
  Pins.add({ kind = "start", map = 1411, x = 5, y = 5, text = "corner" })
  local v = zm:View()
  t.ok(v.zoom == 1 and v.left == v.x and v.cw == v.w, "1x: the canvas is the fitted box")
  local giverSize = zm.pools.giver and zm.pools.giver.list[1] and zm.pools.giver.list[1].width
  t.ok(zm:ZoomAt(0.5, 0.5, 1) == 1.25 and views[#views] == "zoom", "ZoomAt: one step, onView(\"zoom\")")
  t.ok(zm.canvas.kW == v.w * 1.25, "the canvas is the fitted box times the zoom")
  t.ok(not giverSize or zm.pools.giver.list[1].width == giverSize, "giver dots keep their size at 1.25x")
  for _ = 1, 3 do zm:ZoomAt(0.5, 0.5, 1) end
  t.eq(zm.zoom, 2.5, "four notches: 2.5x")
  local pin = zm.pools.pin and zm.pools.pin.list[1]
  t.ok(pin and pin.shown == false, "a pin off the part shown is hidden (it would take the mouse there)")
  cursor[1], cursor[2] = 100 + 0.5 * zm.canvas.kW, 500 - 0.5 * zm.canvas.kH
  local fx, fy = zm:CursorAt()
  t.ok(fx and math.abs(fx - 0.5) < 1e-9 and math.abs(fy - 0.5) < 1e-9, "CursorAt: the map point under the cursor")
  cursor[1] = 100 + 0.05 * zm.canvas.kW
  t.ok(zm:CursorAt() == nil, "CursorAt: nil off the part shown")
  -- a drag through the canvas's own scripts
  local cv = zm.canvas
  cursor[1], cursor[2] = 300, 300
  local cx0 = zm.cx
  cv.scripts.OnMouseDown(cv, "LeftButton")
  cursor[1] = 302
  cv.scripts.OnUpdate(cv, 0.01)
  t.ok(zm.cx == cx0, "a move of 2 units is not a drag yet")
  cursor[1] = 340
  cv.scripts.OnUpdate(cv, 0.01)
  t.ok(zm.cx < cx0 and views[#views] == "pan", "past 4 units: the map follows the cursor (onView \"pan\")")
  local clicks = misses
  cv.scripts.OnMouseUp(cv, "LeftButton")
  t.ok(misses == clicks and views[#views] == "panEnd", "the release of a drag clicks nothing")
  -- double click back to 1x
  client.now = client.now + 2
  cv.scripts.OnMouseUp(cv, "LeftButton")
  t.ok(misses == clicks + 1 and zm.zoom > 1, "a still release is a click (onMiss)")
  client.now = client.now + 0.2
  cv.scripts.OnMouseUp(cv, "LeftButton")
  t.ok(zm.zoom == 1 and views[#views] == "reset", "a double click while zoomed: the whole map")
  -- an empty state does not zoom; another map resets
  zm:ZoomAt(0.5, 0.5, 1)
  zm:Show("m1413")
  t.ok(zm.zoom == 1 and zm.cx == 0.5, "another map: 1x")
  zm:Show("s1")
  t.eq(zm:ZoomAt(0.5, 0.5, 1), 1, "an empty state does not zoom")
  t.ok(zm:SetView(3, 0.5, 0.5) == false, "nor SetView")

  -- review W6: the wheel is declined on a map with no picture and while the host holds it (a popup open)
  local wheel = {}
  rawset(cv, "EnableMouseWheel", function(_, on) wheel[#wheel + 1] = on end)
  zm.wheelOn = nil
  zm:Refresh()
  t.ok(wheel[#wheel] == false and zm:wheelWanted() == false, "W6: an empty state: EnableMouseWheel(false), the wheel goes past the map")
  zm:Show("m1411")
  t.ok(wheel[#wheel] == true and zm.wheelOn == true, "W6: a map with a picture takes the wheel again")
  local nW = #wheel
  zm:Refresh()
  t.ok(#wheel == nW, "W6: the wheel is given to the game only when it changes")
  zm:HoldWheel(true)
  cv.scripts.OnMouseWheel(cv, 1)
  t.ok(zm.zoom == 1 and wheel[#wheel] == false, "W6: held by the host (a popup open): the wheel does not zoom and is declined")
  zm:HoldWheel(false)
  cv.scripts.OnMouseWheel(cv, 1)
  t.ok(zm.zoom == 1.25 and wheel[#wheel] == true, "W6: let go: the wheel zooms again")

  -- review W5: another button's release does not end the left press
  cursor[1], cursor[2] = 300, 300
  cv.scripts.OnMouseDown(cv, "LeftButton")
  cursor[1] = 340
  cv.scripts.OnUpdate(cv, 0.01)
  local pressCx = zm.cx
  t.ok(zm.press and zm.press.moved, "W5: a left drag under way")
  local upMap = zm.mapID
  cv.scripts.OnMouseUp(cv, "RightButton")
  t.ok(zm.press and zm.press.moved and zm.mapID == upMap, "W5: a right release during a left drag: the drag goes on, no click (no map up)")
  cursor[1] = 360
  cv.scripts.OnUpdate(cv, 0.01)
  t.ok(zm.cx < pressCx, "W5: the map still follows the left button")
  local before5 = misses
  cv.scripts.OnMouseUp(cv, "LeftButton")
  t.ok(zm.press == false and misses == before5 and views[#views] == "panEnd", "W5: the left release ends the drag, no click")

  -- review W3: a press without its release is dropped on entering without the button, and by ClearView
  cv.scripts.OnMouseDown(cv, "LeftButton")
  t.ok(zm.press ~= false, "W3: a press")
  local downNow = true
  _G.IsMouseButtonDown = function(b) return b == "LeftButton" and downNow end
  cv.scripts.OnLeave(cv)
  cv.scripts.OnEnter(cv)
  t.ok(zm.press ~= false, "W3: entered again with the button held: the press stays (a drag can leave and come back)")
  downNow = false
  cv.scripts.OnLeave(cv)
  cv.scripts.OnEnter(cv)
  t.ok(zm.press == false and zm.cancels >= 1, "W3: entered without the button: the press is forgotten")
  local cxNow = zm.cx
  cursor[1] = 500
  cv.scripts.OnUpdate(cv, 0.01)
  t.ok(zm.cx == cxNow, "W3: and the map no longer follows the cursor")
  _G.IsMouseButtonDown = function() error("no") end
  cv.scripts.OnMouseDown(cv, "LeftButton")
  cv.scripts.OnLeave(cv); cv.scripts.OnEnter(cv)
  t.ok(zm.press ~= false and tostring(zm.buttonProbe):find("raised") ~= nil, "W3: a probe that raises is not taken as \"up\"")
  _G.IsMouseButtonDown = nil
  cv.scripts.OnLeave(cv)
  t.ok(zm:ClearView() == true and zm.press == false and zm.zoom == 1 and zm.cx == 0.5 and views[#views] == "fresh",
    "W2/W3: ClearView: the press dropped, the whole map at 1x (onView \"fresh\")")
  t.ok(zm:ClearView() == false, "W2: ClearView at 1x changes nothing")

  -- review W9: the drag's per-frame path makes no new insets table and reads the view once per cull
  zm:ZoomAt(0.5, 0.5, 1); zm:ZoomAt(0.5, 0.5, 1)
  local ins0 = zm.insets
  local views9, realView = 0, zm.View
  rawset(zm, "View", function(self) views9 = views9 + 1 return realView(self) end)
  cursor[1], cursor[2] = 300, 300
  cv.scripts.OnMouseDown(cv, "LeftButton")
  for i = 1, 5 do cursor[1] = 300 + 10 * i; cv.scripts.OnUpdate(cv, 0.01) end
  cv.scripts.OnMouseUp(cv, "LeftButton")
  t.ok(zm.insets == ins0 and views9 == 0, "W9: five drag frames: the same insets table, no View() table (" .. views9 .. ")")
  rawset(zm, "View", nil)
  local into = {}
  t.ok(zm:ViewInto(into) == into and into.zoom == zm.zoom and into.w == zm:View().w, "W9: ViewInto fills the caller's table")
  zm:ResetView()
  Pins.clear()
end

-- ===================================================================================================================
-- 3c. Art maps (2026-11-20): a map of 12 tiles given by path (the client's own dungeon tiles), through the same paint
-- ===================================================================================================================
do
  local function art(key, floor, zoneKey)
    local tiles = {}
    for i = 1, 12 do tiles[i] = "Interface\\WorldMap\\TheDeadmines\\TheDeadmines" .. floor .. "_" .. i end
    return { art = key, name = "The Deadmines", tiles = tiles, w = 1002, h = 668, zoneKey = zoneKey, floor = floor, floors = 2 }
  end
  local asked = {}
  local views = {}
  local misses = 0
  local am = Map.create(page, { onView = function(how) views[#views + 1] = how end, onMiss = function() misses = misses + 1 end,
    art = function(key) asked[#asked + 1] = key if key == "m291" then return art("deadmines", 1, "m291") end
      if key == "m99" then return { art = "bad", tiles = { "x" } } end if key == "m98" then error("boom") end end })
  am:Layout(600, 400)
  am:Show("m1411")
  t.ok(am:Art() == nil and am:Current() == 1411, "art: a zone with no art is drawn as before (the provider was asked: "
    .. tostring(asked[#asked]) .. ")")
  am:Show(art("deadmines", 2))
  local id, key = am:Current()
  t.ok(id == nil and key == nil and am:Art() and am:Art().floor == 2, "art: ShowArt with no zone: Current() is nil, nil; Art() the art")
  local rows = am:Rows()
  local a = find(rows, "art")[1]
  t.ok(rows[1].art == "deadmines" and rows[1].floor == 2 and rows[1].right == "art deadmines, floor 2 of 2", "art: the map row names the art and floor")
  t.ok(a and a.tiles == 12 and a.first == "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_1" and a.right:find("1002 x 668", 1, true),
    "art: twelve tiles of 1002 x 668, the first by its path")
  local pool = am.pools.tile
  local used = pool and pool.used or 0
  t.ok(used == 12 and pool.list[1].texture == "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_1"
    and pool.list[12].texture == "Interface\\WorldMap\\TheDeadmines\\TheDeadmines2_12", "art: the twelve tiles set to the paths, 1 to 12")
  local v = am:View()
  local s = v.w / 1002
  t.ok(math.abs(v.w / v.h - 1002 / 668) < 1e-6 and v.drawn == true and v.art == "deadmines", "art: fitted to its shape, drawn, View names it")
  t.ok(approx(pool.list[4].width, 234 * s, 1e-6) and approx(pool.list[12].height, 156 * s, 1e-6) and approx(pool.list[1].width, 256 * s, 1e-6),
    "art: the last column and row cut to the visible part (234, 156 px of 256), as a zone map's tiles")
  t.ok(#find(rows, "zone") == 0 and #find(rows, "hub") == 0 and #find(rows, "pin") == 0, "art: no zones, givers or pins on it")
  Pins.add({ kind = "start", map = 1411, x = 5, y = 5, text = "corner" })
  t.ok(#find(am:Rows(), "pin") == 0, "art: a pin on another map is not drawn on it")
  Pins.clear()
  -- zoom, pan, reset, the hit rect: the same paths as a zone map
  t.ok(am:wheelWanted() == true, "art: it takes the wheel")
  t.ok(am:ZoomAt(0.5, 0.5, 1) == 1.25 and views[#views] == "zoom" and am.canvas.kW == v.w * 1.25, "art: the wheel zooms it")
  for _ = 1, 10 do am:ZoomAt(0.3, 0.3, 1) end
  t.ok(am.zoom == 4, "art: up to 4x")
  local l, r, tp, b = unpack(am.insets)
  t.ok(math.abs((l + r) - 3 * v.w) < 0.5 and math.abs((tp + b) - 3 * v.h) < 0.5, "art: the mouse area cut to the part shown")
  local px = am:toView(am.cx, am.cy)
  t.ok(px and math.abs(px - v.w / 2) < 1e-6 and am:toView(0.01, 0.99) == nil, "art: toView (the layers' toPixel) works, nil outside")
  am:SetView(2, 0.6, 0.6, "pan")
  t.ok(am.zoom == 2 and am.cx == 0.6, "art: SetView pans")
  am:ResetView()
  t.ok(am.zoom == 1 and views[#views] == "reset", "art: the reset")
  am:ZoomAt(0.5, 0.5, 1)
  t.ok(am:ClearView() == true and am.zoom == 1, "art: ClearView (a fresh open) back to 1x")
  local m0 = misses
  am:ClickAt(0.5, 0.5, "LeftButton")
  t.ok(misses == m0 + 1 and am:Art() ~= nil, "art: a click on it is a miss (no zone to open)")
  -- another floor: another map, the whole of it
  am:ZoomAt(0.5, 0.5, 1)
  am:Show(art("deadmines", 1))
  t.ok(am.zoom == 1 and am:Art().floor == 1 and am.pools.tile.list[1].texture:find("TheDeadmines1_1", 1, true), "art: another floor: 1x, its tiles")
  -- a zone key with art (the provider), from a pick, and back through the history
  am:Show("m1411")
  am:Show("m291")
  id, key = am:Current()
  t.ok(id == nil and key == "m291" and am:Art() and am:Art().art == "deadmines", "art: Show(zone key) with art: drawn from it; Current() nil, the key")
  t.ok(find(am:Rows(), "empty")[1] == nil, "art: not the empty state")
  am:Show("m1411")
  t.ok(am:upTarget() == "parent", "art: Up on a zone goes to its parent as before")
  am:Show("m291")
  local how, target = am:upTarget()
  t.ok(how == "back" and target[1] == 1411, "art: Up on an art map goes back to the map shown before (no parent)")
  am:Up()
  t.ok(am:Art() == nil and am:Current() == 1411, "art: Up from it leaves the art")
  am:Show(art("deadmines", 2, "m291"))
  am:Show("s1")                                   -- a place with no map: Up goes back
  am:Up()
  t.ok(am:Art() and am:Art().floor == 1 and am:Current() == nil, "art: back to an art map through the history: its zone key asks the provider again")
  -- a junk answer, a raising provider, a junk table: drawn as before, no error
  am:Show("m99")
  t.ok(am:Art() == nil and am:Current() == 99, "art: a provider answer with too few tiles is not an art map")
  local okR = pcall(am.Show, am, "m98")
  t.ok(okR and am:Art() == nil and am:Current() == 98, "art: a provider that raises: the zone as before")
  okR = pcall(am.Show, am, { tiles = { "x" } })
  t.ok(okR and am:Art() == nil, "art: a table that is not an art map: no art (the world)")
  okR = pcall(am.Show, am, { tiles = { "x" }, zoneKey = "m1411" })
  t.ok(okR and am:Current() == 1411, "art: ... with a zone key: that zone")
  -- without a provider the map is as before
  local plain = Map.create(page, {})
  plain:Layout(600, 400)
  plain:Show("m291")
  t.ok(plain:Art() == nil and plain:Current() == 291, "art: no provider: a dungeon zone as before")
end

-- ===================================================================================================================
-- 4. The game's world map: placement, re-placement, no Blizzard mutation, the waypoint fallback
-- ===================================================================================================================
local wmP, canvasP
NS = boot(full, { before = function() wmP, canvasP = wrapWorldMap(1002, 668) end })   -- recorded from the start
Pins, Map = NS.Pins, NS.Map
client.state.map = 1411
local w1 = Pins.add({ kind = "start", map = 1411, x = 40, y = 60, text = "Gornek", key = "n:3143" })
local w2 = Pins.add({ kind = "end", map = 1411, x = 50, y = 20, text = "Brakk", key = "n:3139" })
local W = Pins.world
t.ok(W.hooked == true, "the world map is hooked")
local hookedMapChange = false
for _, h in ipairs(hooks) do if h.name == "OnMapChanged" then hookedMapChange = true end end
t.ok(hookedMapChange, "hooksecurefunc on the map's OnMapChanged")
t.eq(W.shown, 2, "two pins on the game's map")
local f1 = W.frames[1]
t.ok(f1.parent == canvasP, "a pin frame is a child of the map's canvas")
local size = math.max(16, math.floor(1002 * Pins.WORLD_SIZE + 0.5))
t.ok(f1.point and f1.point[1] == "CENTER" and f1.point[2] == canvasP and approx(f1.point[4], 0.40 * 1002)
  and approx(f1.point[5], -0.60 * 668 + size / 8), "placed at its spot on the canvas (flame's body on the spot)")
-- the map changes to the continent: re-placed through the zone's rect
client.state.map = 1414
fireHooks("OnMapChanged")
t.eq(W.shown, 2, "on Kalimdor: both pins still shown")
t.ok(approx(W.frames[1].point[4], (0.60 + 0.40 * 0.10) * 1002), "re-placed on the continent")
client.state.map = 1415
fireHooks("OnMapChanged")
t.eq(W.shown, 0, "on another continent: none")
t.ok(W.frames[1].shown == false, "their frames hidden")
client.state.map = 1411
_G.WorldMapFrame.scripts.OnShow(_G.WorldMapFrame)
t.eq(W.shown, 2, "OnShow places them again")
-- the setting turns the game's map side off
KoboldsCandleDB.settings.pinsWorld = false
Pins.worldRefresh()
t.ok(W.frames[1].shown == false and W.shown == 0, "settings.pinsWorld off: hidden")
KoboldsCandleDB.settings.pinsWorld = true
Pins.worldRefresh()
t.eq(W.shown, 2, "back on")
-- no Blizzard mutation, no pin pool, no data provider
local bad = blizMutations()
t.eq(#bad, 0, "no mutating call or field write on the stand-in world map or canvas" .. (#bad > 0 and (": " .. table.concat(bad, ", ")) or ""))
t.eq(client.calls["WorldMapFrame.AddDataProvider"] or 0, 0, "no data provider added")
for _, e in ipairs(blizLog) do
  -- GetPinFrameLevelsManager is a getter (WorldMap.lua's A.levels reads the game's pin levels, 2026-11-19): allowed
  local pinCall = e:find("Pin", 1, true) and not e:find(":GetPinFrameLevelsManager", 1, true)
  if pinCall or e:find("DataProvider", 1, true) then t.ok(false, "Blizzard pin or provider call: " .. e) end
end
local hookCalls = 0
for _, e in ipairs(blizLog) do if e == "WorldMapFrame:HookScript" then hookCalls = hookCalls + 1 end end
-- Pins.lua's OnShow, and WorldMap.lua's OnShow, OnHide, OnSizeChanged (M1 / D1, 2026-11-19): each once
t.eq(hookCalls, 4, "four HookScripts (Pins: OnShow; WorldMap: OnShow, OnHide, OnSizeChanged), each once")
-- placing fails: the pins stay on Candle's map, said once; Candle never sets the game's waypoint (S27, M1-085)
rawset(client.canvas, "GetWidth", function() error("blocked") end)
client.chat = {}
local wpBefore = client.calls.SetUserWaypoint or 0
Pins.worldRefresh()
t.ok(W.failed == true, "a failed placement is remembered")
t.eq((client.calls.SetUserWaypoint or 0) - wpBefore, 0, "no waypoint set by Candle (S27)")
t.ok(client.said("they show on Candle's own map") ~= nil, "a notice says so")
Pins.add({ kind = "objective", map = 1411, x = 70, y = 70, text = "Scorpids" })
t.eq((client.calls.SetUserWaypoint or 0) - wpBefore, 0, "a new pin sets no waypoint either (S27)")
local told = 0
for _, l in ipairs(client.chat) do if l:find("could not put its pins", 1, true) then told = told + 1 end end
t.eq(told, 1, "the notice is said once")
rawset(client.canvas, "GetWidth", nil)

-- ===================================================================================================================
-- 5. Each map call missing in turn (no data loaded: the widget also works without DB)
-- ===================================================================================================================
local MISSING = { "C_Map.GetMapArtLayers", "C_Map.GetMapArtLayerTextures", "C_Map.GetMapChildrenInfo",
  "C_Map.GetMapRectOnMap", "C_Map.GetMapHighlightInfoAtPosition", "C_Map.GetMapInfo", "C_Map.GetMapInfoAtPosition",
  "C_Map.GetBestMapForUnit", "C_Map.SetUserWaypoint", "C_MapExplorationInfo.GetExploredMapTextures", "C_Map",
  "C_MapExplorationInfo", "WorldMapFrame", "hooksecurefunc", "GameTooltip", "GetCursorPosition" }
for _, path in ipairs(MISSING) do
  local okRun, err = pcall(function()
    local NS2 = boot(LIGHT, { before = function() client.without(path) end })
    local m3 = NS2.Map.create(client.frame("Frame", nil, _G.UIParent), { onZone = function() end, countText = function() return "1 / 2" end })
    m3:Layout(360, 300)
    m3:Show(nil) m3:Rows()
    m3:Show(1414)
    m3:HoverAt(0.65, 0.47) m3:ClickAt(0.65, 0.47, "LeftButton") m3:ClickAt(0.5, 0.5, "RightButton")
    m3:Show("m1411") m3:Show("d16544") m3:ClickAt(nil, nil, "LeftButton") m3:Show(nil)
    m3.canvas.scripts.OnEnter(m3.canvas) m3.canvas.scripts.OnUpdate(m3.canvas, 1) m3.canvas.scripts.OnLeave(m3.canvas)
    m3.canvas.scripts.OnMouseUp(m3.canvas, "LeftButton")
    local rr = m3:Rows()
    NS2.Pins.add({ map = 1411, x = 5, y = 5, text = "x" })
    NS2.Pins.worldRefresh()
    NS2.Pins.rows()
    return rr
  end)
  t.ok(okRun, "without " .. path .. ": no error" .. (okRun and "" or (": " .. tostring(err))))
  if path == "C_Map.GetMapArtLayers" or path == "C_Map" then
    local NS3 = boot(LIGHT, { before = function() client.without(path) end })
    local m4 = NS3.Map.create(_G.UIParent, {})
    m4:Show(1411)
    local e = find(m4:Rows(), "empty")[1]
    t.ok(e and e.left == "The map is not available in this client.", "without " .. path .. ": the map is not available in this client")
  end
  if path == "C_Map.GetMapChildrenInfo" then
    local NS3 = boot(LIGHT, { before = function() client.without(path) end })
    local m4 = NS3.Map.create(_G.UIParent, {})
    m4:Show(1414)
    t.eq(#find(m4:Rows(), "zone"), 0, "without GetMapChildrenInfo: the continent draws, no zones to click")
    t.eq(find(m4:Rows(), "art")[1].tiles, 12, "without GetMapChildrenInfo: its art still drawn")
  end
end
-- placement fails and there is no waypoint call either
do
  local NS5 = boot(LIGHT, { before = function() client.without("C_Map.SetUserWaypoint") end })
  wrapWorldMap(1002, 668)
  rawset(client.canvas, "GetWidth", function() error("blocked") end)
  client.chat = {}
  NS5.Pins.add({ map = 1411, x = 5, y = 5, text = "x" })
  t.ok(client.said("they show on Candle's own map") ~= nil, "no canvas: said so, pins stay on Candle's map")
end

-- ===================================================================================================================
-- 6. Source rules
-- ===================================================================================================================
for _, name in ipairs({ "CandleMap.lua", "Pins.lua" }) do
  local f = assert(io.open(dir .. "/" .. name, "r"))
  local src = f:read("*a")
  f:close()
  local code = src:gsub("%-%-[^\n]*", "")           -- comments out
  for _, bad in ipairs({ "AcquirePin", "AddDataProvider", "RemoveAllPinsByTemplate", "RefreshAllDataProviders",
      "SetSuperTrackedUserWaypoint", "C_SuperTrack", "AcceptQuest", "CompleteQuest", "AbandonQuest", "AddQuestWatch",
      "SetSuperTrackedQuestID", "QuestLogPushQuest", "SetScript%(\"OnMapChanged\"" }) do
    t.ok(not code:find(bad), name .. " does not use " .. bad)
  end
  t.ok(not code:find("%f[%w_]goto%f[^%w_]"), name .. ": no goto")
  t.ok(not code:find("%f[%w_]bit%."), name .. ": no bit library")
  t.ok(not code:find("WorldMapFrame%.[%a_]+%s*="), name .. ": no field written on WorldMapFrame")
end

-- ===================================================================================================================
-- 3d. A map put together from pieces (P2-030): a dungeon new in Forever, each piece a texture set by its file number
-- ===================================================================================================================
do
  local Q3 = { 0, 1, 1, 1, 0, 0, 1, 0 }
  local function pieces(n)
    local list = {}
    for i = 1, n or 3 do
      list[i] = { file = 8112990 + i, x = 64 + (i - 1) * 128, y = 64, w = 128, h = 128, coords = Q3, level = (i - 1) * 7,
                  rot = i == 2 and 0.5 or nil }
    end
    return { art = "t3065", name = "The Hall of Thanes", tiles = {}, pieces = list, w = 384, h = 128, zoneKey = "d16919",
             floor = 1, floors = 1, sense = 1 }
  end
  t.ok(Map.validArt(pieces()) and not Map.validArt({ tiles = {}, pieces = {}, w = 10, h = 10 })
    and not Map.validArt({ tiles = {}, pieces = { {} }, w = 0, h = 10 }) and not Map.validArt({ pieces = { {} }, w = 1, h = 1 }),
    "pieces: an art with pieces and a box is a map; no pieces, no box or no tiles table is not")
  local whys = {}
  local pm = Map.create(page, { art = function(key) if key == "d16919" then return pieces() end end,
    why = function(key) whys[#whys + 1] = key if key == "d16611" then return "No map can be drawn for Ruins of Lordaeron: said by the host." end
      if key == "d16732" then error("boom") end end })
  pm:Layout(600, 400)
  local id, key = pm:Show("d16919")
  t.ok(id == nil and key == "d16919" and pm:Art() and pm:Art().art == "t3065", "pieces: Show(zone key): drawn from the pieces")
  local pool = pm.pools.room
  t.ok(pool and pool.used == 3 and (pm.pools.tile == nil or pm.pools.tile.used == 0), "pieces: three piece textures, no grid tiles")
  local v = pm:View()
  local s = v.w / 384
  t.ok(v.drawn == true and math.abs(v.w / v.h - 3) < 1e-6, "pieces: fitted to the box's shape (3 to 1)")
  local a, b = pool.list[1], pool.list[2]
  t.ok(a.texture == 8112991 and b.texture == 8112992 and pool.list[3].texture == 8112993, "pieces: each set by its file NUMBER")
  t.ok(approx(a.width, 128 * s, 1e-6) and approx(a.height, 128 * s, 1e-6), "pieces: sized in the box's units")
  t.ok(a.point[1] == "CENTER" and a.point[3] == "TOPLEFT" and approx(a.point[4], 64 * s, 1e-6) and approx(a.point[5], -64 * s, 1e-6)
    and approx(b.point[4], 192 * s, 1e-6), "pieces: centred where the data puts them, from the box's top left")
  t.ok(find(pm:Rows(), "empty")[1] == nil and pm.model.roomsBad == 0, "pieces: not the empty state")
  -- what each texture was told: the eight texture numbers, the turn (0 when none: a reused texture is put straight),
  -- the draw level
  local told = {}
  local function spy(x, i)
    told[i] = {}
    told[i].order = {}
    x.SetTexCoord = function(_, ...) told[i].coords = { ... } told[i].order[#told[i].order + 1] = "coord" end
    x.SetRotation = function(_, r) told[i].rot = r told[i].order[#told[i].order + 1] = "turn" end
    x.SetDrawLayer = function(_, l, sub) told[i].layer, told[i].sub = l, sub end
  end
  for i = 1, 3 do spy(pool.list[i], i) end
  pm:Refresh()
  t.ok(#told[1].coords == 8 and told[1].coords[2] == 1 and told[1].coords[8] == 0, "pieces: SetTexCoord with the eight numbers of the piece's quarter turn")
  -- review fix 2026-11-24: on a client where SetRotation rewrites the texture numbers, a turn told AFTER the quarter
  -- turn would throw the quarter turn away. So: the turn first, the quarter turn last, and no turning call at all for
  -- a piece that has no turn and was never turned
  t.ok(told[1].rot == nil and told[2].rot == 0.5 and told[3].rot == nil, "pieces: SetRotation only for a piece with a turn; none for a piece never turned")
  t.ok(table.concat(told[1].order, ",") == "coord" and table.concat(told[2].order, ",") == "turn,coord",
    "pieces: the turn is told first and the quarter turn last (" .. table.concat(told[2].order, ",") .. ")")
  -- a texture that was turned and is reused for a piece with no turn is put straight once, then left alone
  do
    local keepRot = pm.model.rooms[2].rot
    pm.model.rooms[2].rot = nil
    for i = 1, 3 do spy(pool.list[i], i) end
    pm:Refresh()
    t.ok(told[2].rot == 0 and table.concat(told[2].order, ",") == "turn,coord", "pieces: a texture turned before is put straight (0), before its quarter turn")
    for i = 1, 3 do spy(pool.list[i], i) end
    pm:Refresh()
    t.ok(told[2].rot == nil and table.concat(told[2].order, ",") == "coord", "pieces: ... once: no turning call after that")
    pm.model.rooms[2].rot = keepRot
    for i = 1, 3 do spy(pool.list[i], i) end
    pm:Refresh()
  end
  t.ok(told[1].layer == "BACKGROUND" and told[1].sub == -8 and told[2].sub == -1 and told[3].sub == 6, "pieces: lower pieces drawn first (sublevels -8, -1, 6)")
  -- zoom as any map
  t.ok(pm:wheelWanted() == true and pm:ZoomAt(0.5, 0.5, 1) == 1.25 and approx(pool.list[1].width, 128 * s * 1.25, 1e-6), "pieces: the wheel zooms them")
  pm:ResetView()
  -- a piece the client refuses: nothing of the map is drawn and the reason is said
  pool.list[2].SetTexture = function() return false end
  pm:Refresh()
  t.ok(pm.model.roomsBad == 1 and pool.list[1].shown == false and pool.list[3].shown == false and pm.empty.shown == true
    and pm.empty.text == "No map can be drawn for The Hall of Thanes: this game client refused 1 of its 3 map pieces.",
    "pieces: one piece refused: no half map, the reason in plain words (" .. tostring(pm.empty.text) .. ")")
  pool.list[2].SetTexture = function() error("boom") end
  local okP = pcall(pm.Refresh, pm)
  t.ok(okP and pm.model.roomsBad == 1, "pieces: a piece that raises is counted, no error")
  pool.list[2].SetTexture = function(self, f) self.texture = f end
  pool.list[2].SetRotation = nil
  rawset(pool.list[2], "SetRotation", false)
  pm:Refresh()
  t.ok(pm.model.roomsBad == 1, "pieces: a turned piece on a client with no SetRotation is counted as refused")
  pool.list[2].SetRotation = function() end
  pm:Refresh()
  t.ok(pm.model.roomsBad == 0 and pm.empty.shown == false and pool.list[1].shown == true, "pieces: drawn again once the client takes them")
  -- another map: the piece textures are put away
  pm:Show("m1411")
  t.ok(pm:Art() == nil and pm.pools.room.used == 0 and pool.list[1].shown == false, "pieces: a zone map after it: the pieces hidden")
  -- a dungeon with no map: the host's plain words, with the entrance sentence when the data has one
  pm:Show("d16611")
  local e = find(pm:Rows(), "empty")[1]
  t.ok(e and pm.model.why:find("No map can be drawn for Ruins of Lordaeron: said by the host.", 1, true) == 1 and whys[#whys] == "d16611",
    "pieces: a dungeon with no map says the host's reason (" .. tostring(pm.model.why) .. ")")
  local okW = pcall(pm.Show, pm, "d16732")
  t.ok(okW and pm.model.why:find("No map for Excavation Site: Wetlands.", 1, true) == 1, "pieces: a host that raises: the old words, no error")
  -- a change of the turn sense is another map to draw (the signature carries it)
  pm:Show("d16919")
  local flipped = pieces()
  flipped.sense = -1
  pm:ZoomAt(0.5, 0.5, 1)
  pm:Show(flipped)
  t.ok(pm.zoom == 1 and pm:Art().sense == -1, "pieces: the other turn sense is drawn afresh")
end

t.done("map_mock")
