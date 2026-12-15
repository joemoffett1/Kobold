-- The detailed map in Candle's own window (ticket P2-031 steps 4 to 7), on the shared stand-in client with the REAL
-- data folders (KoboldDB, KoboldDB_Quests, KoboldDB_Maps). The whole addon is loaded in .toc order. Holds:
--   * at 1x and up to the switch point the map is today's: twelve painted tiles, the reveal pieces, no ground piece;
--   * the wheel goes past 4x on a zone, to that zone's deepest step, and not past it; a continent stays at 4x;
--   * past the switch point the ground is drawn from the data's own file numbers, on the right squares, the reveal
--     pieces are left out, the painted base stays under it, and marks keep their place on the ground;
--   * the first fill is spread over frames (never more than 12 pictures set in one), and when the last is set the
--     filler has no script: nothing runs per frame;
--   * a pan inside the same squares works nothing out; into a new column only the new pieces are set, the others
--     keep their textures;
--   * dragging stops at the zone's edge (P2-031-D3);
--   * Skull Rock's painted cave map: twelve tiles in the data's order, four across and three down, on the cave's box;
--   * the Caves switch is off by default; on, each picture is set as the data lists it, with the calls and the order
--     the probe proved (file with the two wrap words and the filter, then the crop, then the turn);
--   * "Detailed terrain" off, or the window closed: every detail picture hidden and emptied, zoom back at 4x at most;
--   * no file number is ever set that is not in the data.
--   luajit tests/lua/terrain_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}
local cursor = { 0, 0 }
_G.GetCursorPosition = function() return cursor[1], cursor[2] end
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, DB, T, WM, Map = NS.Window, NS.DB, NS.Terrain, NS.WorldMap, NS.Map
local K = KoboldDB
if not ok(type(K) == "table" and type(K.ground) == "function" and type(DB.ground) == "function" and type(T) == "table",
  "the map part of the data is installed and Candle reads it") then
  t.done("terrain_mock")
  return
end

-- every file number the data holds for Kalimdor's ground, every cave picture and every painted tile
local known = {}
for _, cont in ipairs({ 0, 1 }) do for _, f in pairs(K.ground(cont)) do known[f] = true end end
for n = 1, K.cavesMeta.caves do
  local c = K.Maps.cave(n)
  if c then for _, p in ipairs(c.pictures) do known[p.file] = true end end
end
for _, id in ipairs(K.Maps.caveMapIds()) do for _, f in ipairs(K.caveMap(id).tiles) do known[f] = true end end

W.toggle(true)
client.run(0.1)
W.setZone("m1411")
client.run(0.2)
local m = W.built().map
local c = m.canvas
ok(m.model.kind == "map" and m.model.terrain ~= nil and m.model.terrain.continent == 1, "Durotar's map knows its ground (continent 1)")

local function count(kind, pred)
  local n = 0
  for _, x in pairs(m.terr[kind]) do if pred(x) then n = n + 1 end end
  return n
end
local function shownWith(kind) return count(kind, function(x) return x.shown == true and rawget(x, "texture") ~= nil end) end
local function used(name) return m.pools[name] and m.pools[name].used or 0 end
local function allKnown()
  local bad
  for _, kind in ipairs({ "ground", "cave", "painted" }) do
    for _, x in pairs(m.terr[kind]) do local f = rawget(x, "texture") if f ~= nil and not known[f] then bad = f end end
  end
  return bad
end

-- ---- 1x: today's map --------------------------------------------------------------------------------------------
local st = m:TerrainState()
ok(m.zoom == 1 and st.on == false and shownWith("ground") == 0, "at 1x no ground piece is drawn")
eq(used("tile"), 12, "at 1x the twelve painted tiles are drawn")
local reveal1 = used("reveal") + used("revealTop")
ok(m.filler.scripts.OnUpdate == nil, "at 1x nothing runs per frame for the detail")
ok(st.maxZoom > 4, "Durotar's deepest zoom is past 4x (" .. tostring(st.maxZoom) .. ")")
eq(st.maxZoom, T.maxZoom(m.model.terrain, (m:baseBox())), "... the step Terrain.lua works out for its width and the box")
ok(st.switchZoom and st.switchZoom > 1, "its switch point is " .. tostring(st.switchZoom) .. "x")

-- ---- the wheel: step by step to the deepest zoom, the detail from the switch point on ------------------------------
local seenSwitch, perCallMost = nil, 0
local steps = 0
while steps < 40 do
  local z0, sets0 = m.zoom, m.terr.sets
  m:ZoomAt(0.5, 0.5, 1)
  steps = steps + 1
  if m.zoom == z0 then break end
  if m.terr.sets - sets0 > perCallMost then perCallMost = m.terr.sets - sets0 end
  local on = m:TerrainState().on
  if on and not seenSwitch then seenSwitch = m.zoom end
  if m.zoom < st.switchZoom then ok(not on and used("reveal") + used("revealTop") == reveal1, "below the switch point (" .. m.zoom .. "x) the map is today's")
  else ok(on, "from the switch point on (" .. m.zoom .. "x) the ground is drawn") end
  -- let the fill finish, a frame at a time
  local frames = 0
  while m.filler.scripts.OnUpdate ~= nil and frames < 50 do
    local s0 = m.terr.sets
    client.run(0.05)
    frames = frames + 1
    if m.terr.sets - s0 > perCallMost then perCallMost = m.terr.sets - s0 end
  end
  ok(m.filler.scripts.OnUpdate == nil and m:TerrainState().waiting == 0, "at " .. m.zoom .. "x the fill ends and the filler has no script")
end
eq(m.zoom, st.maxZoom, "the wheel stops at the zone's deepest zoom")
eq(seenSwitch, st.switchZoom, "the ground first shows at the switch point")
ok(perCallMost > 0 and perCallMost <= T.FILL_PER_FRAME, "never more than " .. T.FILL_PER_FRAME .. " pictures set in one frame (most " .. perCallMost .. ")")
m:SetView(999, 0.5, 0.5, "zoom")
eq(m.zoom, st.maxZoom, "no call zooms past it either")
ok(math.abs(c.kW - (m:baseBox()) * m.zoom) < 0.01 and c.kW <= T.MAX_CANVAS, "the canvas is the box times the zoom, no wider than seen in game (" .. c.kW .. ")")

-- ---- the ground at the switch point: right files on the right squares ---------------------------------------------
m:SetView(st.switchZoom, 0.5, 0.5, "zoom")
client.run(0.5)
local zone = m.model.terrain
local sh = m:TerrainState().shown
ok(sh.ground > 0 and sh.ground <= T.MAX_PIECES and sh.cut == 0, sh.ground .. " ground pieces, none cut")
eq(shownWith("ground"), sh.ground, "every one is shown with a picture set")
eq(used("reveal") + used("revealTop"), 0, "the reveal pieces are left out: everything shows, explored or not (D2)")
eq(used("tile"), 12, "the painted base stays under the ground")
do
  local bad, n = 0, 0
  local pool = m.terr.pools.ground
  for slot, key in pairs(pool.keyAt) do
    local x = m.terr.ground[slot]
    local col, row = math.floor((key % 4096) / 64), key % 64
    local fx, fy, fw, fh = T.squareBox(zone, col, row)
    n = n + 1
    if x.texture ~= K.Maps.groundFile(1, col, row) then bad = bad + 1 end
    local p = x.point
    if not (p and p[1] == "TOPLEFT" and p[2] == c and math.abs(p[4] - fx * c.kW) < 0.01 and math.abs(p[5] + fy * c.kH) < 0.01
      and math.abs(x.width - fw * c.kW) < 0.01 and math.abs(x.height - fh * c.kH) < 0.01) then bad = bad + 1 end
    if math.abs(x.width - x.height) > 0.5 then bad = bad + 1 end
  end
  ok(n == sh.ground and bad == 0, "each piece is the data's file for its square, on that square of the canvas, drawn square (" .. bad .. " wrong)")
end
eq(allKnown(), nil, "no number is set that is not in the data")

-- marks keep their place on the ground: a mark's place is its map position times the canvas, at every zoom
do
  local mk = W.view.markers and W.view.markers[1]
  if ok(mk ~= nil, "Durotar has a mark on the map") then
    ok(math.abs(mk.px - mk.x / 100 * c.kW) < 0.01, "a mark sits at its map position on the zoomed canvas, over the ground")
  end
end

-- ---- a pan: inside the same squares nothing; into a new column only the new pieces --------------------------------
do
  local deep = st.maxZoom >= 8 and 8 or st.maxZoom
  m:SetView(deep, 0.5, 0.5, "zoom")
  client.run(0.5)
  local syncs0, sets0 = m.terr.syncs, m.terr.sets
  local before = {}
  for slot, key in pairs(m.terr.pools.ground.keyAt) do before[key] = slot end
  m:SetView(deep, 0.5 + 0.0002, 0.5, "pan")
  ok(m.terr.syncs == syncs0 and m.terr.sets == sets0, "a small pan works nothing out and sets nothing")
  local step = T.SQUARE / zone.w
  m:SetView(deep, 0.5 + step, 0.5, "pan")
  local fresh = m.terr.shown.fresh
  local r = m.terr.range
  local rows = r[4] - r[3] + 1
  ok(m.terr.syncs == syncs0 + 1 and fresh > 0 and fresh <= rows, "one square east: worked out once, " .. fresh .. " new pieces (one column of " .. rows .. " at most)")
  local kept, moved = 0, 0
  for slot, key in pairs(m.terr.pools.ground.keyAt) do
    if before[key] then if before[key] == slot then kept = kept + 1 else moved = moved + 1 end end
  end
  ok(kept > 0 and moved == 0, kept .. " pieces still on screen kept their texture")
  client.run(0.3)
  eq(m.terr.sets - sets0, fresh, "only the new pieces were set")
  eq(shownWith("ground"), m.terr.shown.ground, "all are shown again once filled")
  eq(allKnown(), nil, "still no number that is not in the data")
  -- the edge (D3): a drag far past the east edge stops with the zone's edge at the box's edge
  m:SetView(deep, 5, 0.5, "pan")
  ok(math.abs(m.cx - (1 - 0.5 / deep)) < 1e-9, "dragging stops at the zone's edge")
  local c0, c1 = T.squares(zone, deep, m.cx, m.cy)
  local lastCol = math.ceil(32 - (zone.w0 - zone.w) / T.SQUARE) - 1
  ok(c1 == lastCol, "... and no square past the zone's last column is asked for")
  -- a drag with the mouse: the same path the player takes
  m:SetView(deep, 0.5, 0.5, "pan")
  client.run(0.3)
  local syncsD = m.terr.syncs
  c.scripts.OnMouseDown(c, "LeftButton")
  cursor[1] = cursor[1] - (T.SQUARE / zone.w) * c.kW * 1.5
  c.scripts.OnUpdate(c, 0.01)
  c.scripts.OnMouseUp(c, "LeftButton")
  ok(m.terr.syncs > syncsD, "dragging the map with the mouse brings new pieces in")
  client.run(0.3)
  ok(m.filler.scripts.OnUpdate == nil, "after the drag nothing is left running")
end

-- ---- a fast pan while pictures still wait: the ones no longer wanted are never set ----------------------------------
do
  local z = st.switchZoom
  m:SetView(z, 0.5, 0.5, "zoom")
  client.run(0.5)
  local h = 0.5 / z
  local s0 = m.terr.sets
  m:SetView(z, h, h, "pan")                         -- the top left corner: its new pieces start to be set
  local freshA = m.terr.shown.fresh
  local atOnce = m.terr.sets - s0
  m:SetView(z, 1 - h, 1 - h, "pan")                 -- at once to the far corner, before the rest was set
  local freshB = m.terr.shown.fresh
  client.run(1)
  ok(freshA > atOnce, "the corner needs more new pieces (" .. freshA .. ") than one frame sets (" .. atOnce .. ")")
  eq(m.terr.sets - s0, atOnce + freshB, "pieces that left the screen while waiting were never set")
  eq(shownWith("ground"), m.terr.shown.ground, "the far corner is whole")
  ok(Map.TERRAIN_DEFAULT.detail == true and Map.TERRAIN_DEFAULT.caves == false and Map.TERRAIN_DEFAULT.painted == true,
    "a map with no host has the same defaults: detail on, caves off, painted on")
end

-- ---- Skull Rock: the painted cave map ---------------------------------------------------------------------------
do
  local skull = K.caveMap(5)
  local fx, fy = T.point(zone, (skull.north0 + skull.north1) / 2, (skull.west0 + skull.west1) / 2)
  m:SetView(st.maxZoom, fx, fy, "zoom")
  client.run(0.5)
  local sh2 = m:TerrainState().shown
  ok(sh2.painted >= 1, "zoomed onto Skull Rock: its painted cave map is drawn")
  local pool = m.terr.pools.painted
  local bx, by, bw, bh = T.boxOn(zone, skull)
  local tiles = Map.layerTiles(Map.DEFAULT_LAYER)
  local bad, n = 0, 0
  for _, tl in ipairs(tiles) do
    local slot = pool.slotOf[5 * 16 + tl.index]
    local x = slot and m.terr.painted[slot]
    if not x or x.shown ~= true or x.texture ~= skull.tiles[tl.index] then bad = bad + 1
    else
      n = n + 1
      local p = x.point
      local wantX, wantY = (bx + tl.x / 1002 * bw) * c.kW, (by + tl.y / 668 * bh) * c.kH
      if math.abs(p[4] - wantX) > 0.01 or math.abs(p[5] + wantY) > 0.01 then bad = bad + 1 end
      if tl.col ~= (tl.index - 1) % 4 + 1 or tl.row ~= math.floor((tl.index - 1) / 4) + 1 then bad = bad + 1 end
    end
  end
  ok(n == 12 and bad == 0, "twelve tiles in the data's order, four across and three down, on the cave's box (" .. bad .. " wrong)")
  -- where the game put the owner inside Skull Rock (2026-11-26) falls on the painted map
  local px, py = T.point(zone, 1491.1, -4851.9)
  ok(px > bx and px < bx + bw and py > by and py < by + bh, "the position the game gives inside Skull Rock is on the painted map: the \"you\" mark needs nothing new")
  eq(m:TerrainState().shown.caves, 0, "the Caves switch is off by default: no cave from minimap pictures")
  eq(shownWith("cave"), 0, "... and no such picture is set")
  local dims = 0
  for _, d in pairs(m.terr.dims) do if d.shown == true then dims = dims + 1 end end
  eq(dims, sh2.painted, "the ground under each cave map drawn is dimmed")
  -- painted maps off (the command-only switch): gone, the ground stays
  client.slash("terrain painted off")
  client.run(0.3)
  ok(m:TerrainState().shown.painted == 0 and shownWith("painted") == 0 and shownWith("ground") > 0, "/candle terrain painted off: no painted cave map, the ground stays")
  client.slash("terrain painted on")
  client.run(0.3)
  ok(shownWith("painted") >= 12, "/candle terrain painted on: back")
end

-- ---- the Caves switch: caves made of minimap pictures -------------------------------------------------------------
do
  local caves = K.caves(1411)
  local skip = K.Maps.caveMaps(1411)
  local pick
  for _, cv in ipairs(caves) do
    local covered = false
    for _, s in ipairs(skip) do if T.overlap(s, cv) > T.OVERLAP then covered = true end end
    local fx, fy = T.point(zone, (cv.north0 + cv.north1) / 2, (cv.west0 + cv.west1) / 2)
    if not covered and cv.continent == 1 and fx > 0.1 and fx < 0.9 and fy > 0.1 and fy < 0.9 and not pick then pick = cv end
  end
  if ok(pick ~= nil, "Durotar has a cave made of minimap pictures that no painted map covers") then
    local fx, fy = T.point(zone, (pick.north0 + pick.north1) / 2, (pick.west0 + pick.west1) / 2)
    m:SetView(st.maxZoom, fx, fy, "zoom")
    client.run(0.5)
    eq(shownWith("cave"), 0, "Caves off: zoomed onto the cave, none of its pictures is drawn")
    -- recorders in the first slots, so the calls and their order are seen
    local log = {}
    for slot = 1, #pick.pictures do
      local x = c:CreateTexture()
      x.shown = false
      for _, name in ipairs({ "SetTexture", "SetTexCoord", "SetRotation" }) do
        local real = x[name]
        x[name] = function(self, ...)
          log[#log + 1] = { slot = slot, name = name, args = { ... } }
          return real(self, ...)
        end
      end
      m.terr.cave[slot] = x
    end
    -- the menu's row
    W.marksMenu(true)
    local menu = W.built().marksMenu
    local rowD, rowC
    for _, r in ipairs(menu.rows) do
      if r.item and r.item.key == "terrain-detail" then rowD = r elseif r.item and r.item.key == "terrain-caves" then rowC = r end
    end
    ok(rowD and rowC and rowD.item.text == "Detailed terrain" and rowC.item.text == "Caves", "the Marks menu has \"Detailed terrain\" and \"Caves\"")
    ok(rowD.item.on() == true and rowC.item.on() == false, "Detailed terrain is on and Caves is off by default")
    rowC.b.scripts.OnClick(rowC.b)
    client.run(0.5)
    ok(KoboldsCandleDB.settings.worldMap.terrainCaves == true, "Caves switched on from the menu: saved")
    W.marksMenu(false)
    local shc = m:TerrainState().shown
    ok(shc.caves >= 1 and shc.cavePictures >= #pick.pictures, "Caves on: " .. shc.caves .. " caves, " .. shc.cavePictures .. " pictures")
    local pool = m.terr.pools.cave
    local bad = 0
    for i, p in ipairs(pick.pictures) do
      local slot = pool.slotOf[pick.id * 1000 + i]
      local x = slot and m.terr.cave[slot]
      if not x or x.shown ~= true or x.texture ~= p.file then bad = bad + 1
      else
        local wx, wy, ww, wh = T.picture(zone, p)
        local pt = x.point
        if math.abs(pt[4] - wx * c.kW) > 0.01 or math.abs(pt[5] + wy * c.kH) > 0.01 or math.abs(x.width - ww * c.kW) > 0.01
          or math.abs(x.height - wh * c.kH) > 0.01 then bad = bad + 1 end
      end
    end
    eq(bad, 0, "each picture of the cave is the data's file, at the data's place and size")
    -- the calls, per recorded slot: the file with the wrap words and the filter, then the crop, then the turn
    local per = {}
    for _, e in ipairs(log) do per[e.slot] = per[e.slot] or {} table.insert(per[e.slot], e) end
    local okCalls, seen = true, 0
    for slot, list in pairs(per) do
      local key = pool.keyAt[slot]
      local p = key and math.floor(key / 1000) == pick.id and pick.pictures[key % 1000] or nil
      if p then
        seen = seen + 1
        local a, b, d = list[1], list[2], list[3]
        if not (a and a.name == "SetTexture" and a.args[1] == p.file and a.args[2] == "CLAMPTOBLACKADDITIVE"
          and a.args[3] == "CLAMPTOBLACKADDITIVE" and a.args[4] == "TRILINEAR") then okCalls = false end
        if not (b and b.name == "SetTexCoord" and b.args[1] == 0 and b.args[2] == p.u1 and b.args[3] == p.v0 and b.args[4] == 1) then okCalls = false end
        if not (d and d.name == "SetRotation" and d.args[1] == Map.CAVE_TURN_SENSE * p.turn) then okCalls = false end
      end
    end
    ok(seen > 0 and okCalls, "a cave picture is set as the probe did: file with the wrap words and filter, crop 0..u1 and v0..1, then the turn (" .. seen .. " seen)")
    eq(Map.CAVE_TURN_SENSE, 1, "the turn is handed on as the data gives it (one line holds the direction)")
    eq(allKnown(), nil, "no number that is not in the data")
    client.slash("terrain caves off")
    client.run(0.3)
    ok(shownWith("cave") == 0 and m:TerrainState().shown.caves == 0, "/candle terrain caves off: the cave pictures are hidden and emptied")
  end
end

-- ---- the command says what is shown ---------------------------------------------------------------------------------
client.chat = {}
client.slash("terrain")
local said = table.concat(client.chat, "\n")
ok(said:find("Detailed terrain on", 1, true) and said:find("Caves off", 1, true) and said:find("deepest zoom", 1, true)
  and said:find("ground pieces", 1, true), "/candle terrain says the switches, the deepest zoom and what is drawn")

-- ---- a continent: today's map, 4x at most -------------------------------------------------------------------------
do
  m:Show(1414)
  client.run(0.2)
  ok(m.model.kind == "map" and m.model.terrain == nil, "Kalimdor's map has no detailed ground")
  for _ = 1, 30 do m:ZoomAt(0.5, 0.5, 1) end
  eq(m.zoom, 4, "a continent zooms to 4x at most, as today")
  ok(m:TerrainState() == nil and shownWith("ground") == 0, "... and draws no ground piece")
  local left = 0
  for _, kind in ipairs({ "ground", "cave", "painted" }) do for _, x in pairs(m.terr[kind]) do if rawget(x, "texture") ~= nil or x.shown == true then left = left + 1 end end end
  eq(left, 0, "leaving the zone hid and emptied every detail picture")
end

-- ---- Detailed terrain off; the window closed ----------------------------------------------------------------------
W.setZone("m1411")
client.run(0.2)
m:SetView(st.maxZoom, 0.5, 0.5, "zoom")
client.run(0.5)
ok(m.terr.on and shownWith("ground") > 0, "back on Durotar at its deepest zoom: ground drawn")
WM.setTerrain("detail", false)
client.run(0.3)
eq(m.zoom, 4, "Detailed terrain off while zoomed deep: the map comes back to 4x")
ok(m.terr.on == false and shownWith("ground") == 0 and m.filler.scripts.OnUpdate == nil, "... the painted map is shown, every piece hidden, nothing running")
ok(used("reveal") + used("revealTop") == reveal1 and used("tile") == 12, "... with its reveal pieces, as today")
for _ = 1, 30 do m:ZoomAt(0.5, 0.5, 1) end
eq(m.zoom, 4, "with the switch off the wheel stops at 4x, as today")
WM.setTerrain("detail", true)
client.run(0.3)
ok(m.terr.on == true, "Detailed terrain on again at 4x: the ground is back")
-- closing the window mid-fill
m:SetView(st.maxZoom, 0.3, 0.3, "zoom")
ok(m:TerrainState().waiting > 0 or m.terr.shown.ground <= T.FILL_PER_FRAME, "a deep zoom leaves pictures waiting to be set")
W.toggle(false)
client.run(0.3)
local left = 0
for _, kind in ipairs({ "ground", "cave", "painted" }) do for _, x in pairs(m.terr[kind]) do if rawget(x, "texture") ~= nil or x.shown == true then left = left + 1 end end end
ok(m.terr.on == false and left == 0 and m.filler.scripts.OnUpdate == nil and m:TerrainState().waiting == 0,
  "the window closed: every detail picture hidden and emptied, nothing waiting, nothing running (" .. left .. " left)")
W.toggle(true)
client.run(0.3)
ok(m.zoom == 1 and m.terr.on == false, "opened again: the whole map at 1x, today's map")

local cdb = KoboldsCandleDB and KoboldsCandleDB.collect
local e = cdb and cdb.said and cdb.said["(errors)"]
local lines = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
ok(#lines == 0, "no error was caught: " .. tostring(lines[1]))

t.done("terrain_mock")
