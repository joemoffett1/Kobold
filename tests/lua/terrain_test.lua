-- needs: kobold-db
-- Terrain.lua (the detailed map's arithmetic, ticket P2-031 step 3) outside the game, on the REAL map data of the
-- data addon (KoboldDB_Maps: ground squares, caves, painted cave maps; KoboldDB: the zones' rectangles). Holds:
--   * the file makes no game call and reads no global but the namespace;
--   * the zoom steps, the deepest zoom per zone and the switch point of the plan's worked examples;
--   * the squares on screen: the right rows and columns at a zone's corners, never more than 64 pieces, never a
--     square outside the zone's own rectangle, never a file number that is not in the data;
--   * what the owner saw in game on 2026-11-26: his position in Durotar is column 40, row 29, and lies in Skull
--     Rock's box when he stood in Skull Rock;
--   * the pool: a piece still on screen keeps its texture, a pan into a new column sets only the new column;
--   * caves: the fade, the 200-picture cap, a cave under a painted map is left to the painted map; floors of one
--     painted cave are not drawn over each other.
--   luajit tests/lua/terrain_test.lua KoboldsCandle
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local kdb = dofile(here .. "kdb.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function eq(got, want, name)
  return check(got == want, name .. " (got " .. tostring(got) .. ", wanted " .. tostring(want) .. ")")
end
local function close(a, b, tol) return type(a) == "number" and math.abs(a - b) <= (tol or 1e-6) end

-- ---- the file alone: no game call, no global -----------------------------------------------------------------------
do
  local f = assert(io.open(dir .. "/Terrain.lua", "r"))
  local src = f:read("*a")
  f:close()
  local bad = {}
  for _, word in ipairs({ "CreateFrame", "C_Map", "C_Timer", "UnitPosition", "SetTexture", "SetPoint", "GetTime",
                          "rawget", "_G", "KoboldDB", "pcall", "SetScript", "hooksecurefunc" }) do
    -- comments may name a call; code may not
    for line in src:gmatch("[^\n]+") do
      local code = line:gsub("%-%-.*$", "")
      if code:find(word, 1, true) then bad[#bad + 1] = word break end
    end
  end
  check(#bad == 0, "Terrain.lua names no game call and no data global in its code (" .. table.concat(bad, ", ") .. ")")
  -- loaded with a global table that raises on any read or write but the namespace
  local seenBad
  local env = setmetatable({}, { __index = function(_, k)
    if k == "KoboldsCandleNS" then return rawget(_G, k) end
    if _G[k] ~= nil and (k == "math" or k == "table" or k == "type" or k == "tonumber" or k == "ipairs" or k == "pairs") then return _G[k] end
    seenBad = seenBad or k
    return nil
  end, __newindex = function(t, k, v)
    if k == "KoboldsCandleNS" then rawset(_G, k, v) else seenBad = seenBad or ("write " .. tostring(k)) end
  end })
  KoboldsCandleNS = {}
  local chunk = assert(loadfile(dir .. "/Terrain.lua"))
  setfenv(chunk, env)
  chunk("KoboldsCandle", KoboldsCandleNS)
  check(seenBad == nil, "loading Terrain.lua touches no global but its namespace (" .. tostring(seenBad) .. ")")
end
local NS = KoboldsCandleNS
local T = NS.Terrain
check(type(T) == "table" and type(T.pieces) == "function", "NS.Terrain exists")

-- ---- zoom steps and the switch point (plan section 2's worked examples, map box 660 wide) ---------------------------
do
  eq(#T.STEPS, 19, "19 zoom steps")
  for i = 1, 7 do eq(T.STEPS[i], ({ 1, 1.25, 1.6, 2, 2.5, 3.2, 4 })[i], "step " .. i .. " is today's") end
  eq(T.STEPS[#T.STEPS], 64, "the last step is 64")
  local function z(w) return T.zone(0, 1000, 1000, 1000 - w / 1.5, 1000 - w) end
  eq(T.maxZoom(z(791), 660), 5, "Ironforge-sized (791 yards): deepest 5x")
  eq(T.maxZoom(z(3500), 660), 20, "Elwynn-sized (3,500 yards): deepest 20x")
  eq(T.maxZoom(z(4200), 660), 25, "Silverpine-sized (4,200 yards): deepest 25x")
  -- The Barrens would reach 64x by the 150-yard rule; the canvas seen in game stops at 32,768 wide, so 40x here
  eq(T.maxZoom(z(10133), 660), 40, "The Barrens (10,133 yards) in a 660 box: 40x, the widest canvas seen in game")
  eq(T.maxZoom(z(10133), 512), 64, "The Barrens in a 512 box (the probe's): 64x")
  eq(T.maxZoom(z(400), 660), 4, "a tiny zone keeps today's 4x")
  eq(T.maxZoom(nil, 660), 4, "no zone: 4x")
  eq(T.switchZoom(z(791), 660, 1002), 2, "Ironforge-sized: detail from 2x")
  eq(T.switchZoom(z(3500), 660, 1002), 2, "Elwynn-sized: detail from 2x")
  eq(T.switchZoom(z(4200), 660, 1002), 2, "Silverpine-sized: detail from 2x")
  eq(T.switchZoom(z(10133), 660, 1002), 3.2, "The Barrens: detail from 3.2x")
  eq(T.switchZoom(z(3500), 1500, 1002), 1.25, "full screen (1,500 wide): detail from 1.25x")
  check(T.detail(z(2000), 1, 3000, 1002) == false and T.detail(z(2000), 1.25, 3000, 1002) == true, "never at 1x, however large the box and small the zone")
  check(T.detail(z(3500), 1.6, 660, 1002) == false and T.detail(z(3500), 2, 660, 1002) == true, "one step earlier it is off")
  -- stepping
  eq(T.zoomStep(4, 1, 20), 5, "one step in from 4x is 5x")
  eq(T.zoomStep(20, 1, 20), 20, "no step past the cap")
  eq(T.zoomStep(4, 1, 4), 4, "with the cap at 4 the wheel stops at 4, as today")
  eq(T.zoomStep(5, -1, 20), 4, "one step out from 5x is 4x")
  eq(T.zoomStep(1, -1, 20), 1, "no step below 1")
  eq(T.zoomStep(3, 1, 64), 3.2, "from between steps: the next step")
  check(T.zone(0, 1, 1, 2, 0) == nil and T.zone(0, 2, 1, 1, 2) == nil and T.zone("x", 2, 2, 1, 1) == nil, "not a rectangle: no zone")
end

-- ---- the pool ------------------------------------------------------------------------------------------------------
do
  local p = T.newPool(4)
  local fresh, unused = T.assign(p, { "a", "b", "c" })
  eq(#fresh, 3, "three new keys are fresh")
  eq(#unused, 0, "nothing to hide")
  local sa, sb, sc = p.slotOf.a, p.slotOf.b, p.slotOf.c
  fresh, unused = T.assign(p, { "b", "c", "d" })
  check(#fresh == 1 and fresh[1] == "d", "one key changed: one picture to set")
  check(p.slotOf.b == sb and p.slotOf.c == sc, "the keys still wanted keep their slots")
  eq(p.slotOf.d, sa, "the new key takes the slot the old one gave up")
  eq(p.slotOf.a, nil, "the key no longer wanted has no slot")
  eq(#unused, 0, "the freed slot was taken: nothing to hide")
  fresh, unused = T.assign(p, { "b" })
  check(#fresh == 0 and #unused == 2, "two keys gone: two slots to hide, nothing to set")
  fresh = T.assign(p, { "b", "e", "f", "g", "h", "i" })
  eq(#fresh, 3, "past the pool's size the least wanted get no slot")
  eq(p.n, 4, "never more slots than the pool's size")
  check(p.slotOf.h == nil and p.slotOf.i == nil and p.slotOf.g ~= nil, "the first keys of the list are the ones kept")
  eq(T.used(p), 4, "four slots in use")
  fresh = T.assign(p, { "x", "x", "x" })
  check(#fresh == 1 and T.used(p) == 1, "a key named twice is one key")
end

-- ---- on the real data ----------------------------------------------------------------------------------------------
local okLoad, why = kdb.load()
if not okLoad then
  io.stdout:write("terrain_test: the data part skipped, " .. tostring(why) .. "\n")
else
  local K = KoboldDB
  local M = K.Maps
  check(type(K.ground) == "function" and type(K.caves) == "function" and type(K.caveMap) == "function"
    and type(K.mapWorld) == "function" and type(M) == "table", "the data addon has the map part and the zones' rectangles")
  eq(T.SQUARE, M.SQUARE, "the square's side is the data's")

  local function zoneOf(map)
    local i1, n1, w1 = K.mapWorld(map, 0, 0)
    local i2, n2, w2 = K.mapWorld(map, 100, 100)
    if i1 == nil or i1 ~= i2 then return nil end
    return T.zone(i1, n1, w1, n2, w2)
  end
  local function fileOf(zone) return function(c, r) return M.groundFile(zone.continent, c, r) end end

  local durotar, elwynn, barrens = zoneOf(1411), zoneOf(1429), zoneOf(1413)
  check(durotar and elwynn and barrens, "Durotar, Elwynn Forest and The Barrens have a rectangle")
  if durotar and elwynn and barrens then
    eq(durotar.continent, 1, "Durotar is on continent 1")
    eq(elwynn.continent, 0, "Elwynn Forest is on continent 0")
    check(close(durotar.w / durotar.h, 1.5, 0.01), "a zone's rectangle has the painted map's shape, 3 : 2 (" .. durotar.w / durotar.h .. ")")

    -- seen in game 2026-11-26 (P2-031-D5): world position 1338.2, -4394.3 in Durotar is column 40, row 29
    local fx, fy = T.point(durotar, 1338.2, -4394.3)
    check(fx > 0 and fx < 1 and fy > 0 and fy < 1, "the owner's spot is on Durotar's map (" .. fx .. ", " .. fy .. ")")
    local c0, c1, r0, r1 = T.squares(durotar, 64, fx, fy)
    check(c0 <= 40 and c1 >= 40 and r0 <= 29 and r1 >= 29, "zoomed onto his spot, column 40 row 29 is on screen")
    local bx, by, bw, bh = T.squareBox(durotar, 40, 29)
    check(fx >= bx and fx <= bx + bw and fy >= by and fy <= by + bh, "his spot lies inside the square of column 40, row 29")
    local col, row = M.groundSquare(1338.2, -4394.3)
    check(col == 40 and row == 29, "the data addon's own rule says the same square")
    eq(M.groundFile(1, 40, 29), 208333, "that square's file is the middle one of the nine he was given (208333)")
    -- a square is square on the map: as wide as tall on a 3 : 2 canvas
    check(close(bw * 1002, bh * 668, 0.5), "a ground square is drawn square (" .. bw * 1002 .. " x " .. bh * 668 .. ")")
    -- neighbours join with no gap
    local nx = T.squareBox(durotar, 41, 29)
    check(close(nx, bx + bw, 1e-9), "the square to the east starts where this one ends")
    local _, ny = T.squareBox(durotar, 40, 30)
    check(close(ny, by + bh, 1e-9), "the square to the south starts where this one ends")

    -- the corners of a zone, every step past the switch: right rows and columns, never over 64, never off the zone
    for _, zc in ipairs({ { "Durotar", durotar, 1411 }, { "Elwynn Forest", elwynn, 1429 }, { "The Barrens", barrens, 1413 } }) do
      local name, zone = zc[1], zc[2]
      local sw, cap = T.switchZoom(zone, 660, 1002), T.maxZoom(zone, 660)
      check(sw ~= nil and sw <= cap, name .. ": the switch point " .. tostring(sw) .. " is not past its deepest zoom " .. cap)
      local wc0 = math.floor(32 - zone.w0 / T.SQUARE)
      local wc1 = math.ceil(32 - (zone.w0 - zone.w) / T.SQUARE) - 1
      local wr0 = math.floor(32 - zone.n0 / T.SQUARE)
      local wr1 = math.ceil(32 - (zone.n0 - zone.h) / T.SQUARE) - 1
      local most, bad, unknown = 0, 0, 0
      for _, s in ipairs(T.STEPS) do
        if s >= (sw or 99) and s <= cap then
          local h = 0.5 / s
          for _, at in ipairs({ { h, h }, { 1 - h, h }, { h, 1 - h }, { 1 - h, 1 - h }, { 0.5, 0.5 } }) do
            local list, a, b, c, d, cut = T.pieces(zone, s, at[1], at[2], fileOf(zone))
            if #list > most then most = #list end
            if a < wc0 or b > wc1 or c < wr0 or d > wr1 or cut > 0 then bad = bad + 1 end
            for _, p in ipairs(list) do
              if M.groundFile(zone.continent, p.col, p.row) ~= p.file then unknown = unknown + 1 end
              -- every piece overlaps the part shown
              if p.fx + p.fw < at[1] - h - 1e-9 or p.fx > at[1] + h + 1e-9 or p.fy + p.fh < at[2] - h - 1e-9 or p.fy > at[2] + h + 1e-9 then bad = bad + 1 end
            end
          end
        end
      end
      check(most > 0 and most <= T.MAX_PIECES, name .. ": at most " .. most .. " pieces at a time, never over 64")
      eq(bad, 0, name .. ": no square outside the zone's rectangle or off screen, none cut")
      eq(unknown, 0, name .. ": every file number drawn is the data's own")
      -- the top left corner at the switch point starts at the zone's first column and row
      local h = 0.5 / sw
      local a, _, c = T.squares(zone, sw, h, h)
      check(a == wc0 and c == wr0, name .. ": the top left corner shows the zone's first column and row")
      local _, b, _, d = T.squares(zone, sw, 1 - h, 1 - h)
      check(b == wc1 and d == wr1, name .. ": the bottom right corner shows its last column and row")
    end

    -- a pan inside the same squares changes nothing; into a new column sets only that column
    do
      local s = 8
      local list, a, b, c, d = T.pieces(durotar, s, 0.5, 0.5, fileOf(durotar))
      local pool = T.newPool(T.MAX_PIECES)
      local keys = {}
      for i, p in ipairs(list) do keys[i] = p.key end
      local fresh = T.assign(pool, keys)
      eq(#fresh, #list, "the first fill sets every piece (" .. #list .. ")")
      local tiny = 0.0005
      local _, a2, b2, c2, d2 = T.pieces(durotar, s, 0.5 + tiny, 0.5, fileOf(durotar))
      check(a2 == a and b2 == b and c2 == c and d2 == d, "a small pan stays inside the same squares: nothing to work out")
      local step = T.SQUARE / durotar.w           -- one square to the east
      local list3 = T.pieces(durotar, s, 0.5 + step, 0.5, fileOf(durotar))
      keys = {}
      for i, p in ipairs(list3) do keys[i] = p.key end
      local fresh3, unused3 = T.assign(pool, keys)
      local rows = d - c + 1
      check(#fresh3 > 0 and #fresh3 <= rows, "one square east: only the new column is set (" .. #fresh3 .. " of " .. #list3 .. ")")
      check(#unused3 <= rows, "... and at most one column is given up")
    end
  end

  -- ---- caves ------------------------------------------------------------------------------------------------------
  if durotar then
    -- Skull Rock (ui map 5), where the owner stood on 2026-11-26: his position lies in its box
    local skull = K.caveMap(5)
    check(skull and skull.name == "Skull Rock" and #skull.tiles == 12, "Skull Rock is a painted cave map of twelve tiles")
    if skull then
      check(1491.1 >= skull.north0 and 1491.1 <= skull.north1 and -4851.9 >= skull.west0 and -4851.9 <= skull.west1,
        "the position the game gave inside Skull Rock lies in its box")
      local fx, fy, fw, fh = T.boxOn(durotar, skull)
      check(fx > 0 and fx + fw < 1 and fy > 0 and fy + fh < 1, "Skull Rock's box is on Durotar's map")
      check(close(fw * 1002 / (fh * 668), 1.5, 0.01), "its box has the painted map's shape, 3 : 2")
      local px, py = T.point(durotar, 1491.1, -4851.9)
      check(px > fx and px < fx + fw and py > fy and py < fy + fh, "the \"you\" spot falls inside the painted cave map")
      local maps = M.caveMaps(1411)
      local cap = T.maxZoom(durotar, 660)
      local far = T.painted(maps, durotar, 2, px, py)
      eq(#far, 0, "at 2x no painted cave map is drawn (the view is far more than 4 times the cave)")
      local near = T.painted(maps, durotar, cap, px, py)
      check(#near >= 1 and near[1].map.map == 5, "at the deepest zoom over Skull Rock its painted map is the first drawn")
      check(near[1] and near[1].alpha == 1, "... and whole (" .. tostring(near[1] and near[1].alpha) .. ")")
      check(#near <= T.MAX_PAINTED, "never more than " .. T.MAX_PAINTED .. " painted maps at once")
      -- Tiragarde Keep's two floors (ui maps 3 and 4) share one box: only the first is drawn
      local t3 = K.caveMap(3)
      if check(t3 ~= nil, "Tiragarde Keep has a painted map") then
        local tx, ty = T.point(durotar, (t3.north0 + t3.north1) / 2, (t3.west0 + t3.west1) / 2)
        local got = T.painted(maps, durotar, cap, tx, ty)
        local n3, n4 = 0, 0
        for _, e in ipairs(got) do if e.map.map == 3 then n3 = n3 + 1 elseif e.map.map == 4 then n4 = n4 + 1 end end
        check(n3 == 1 and n4 == 0, "Tiragarde Keep's two floors: one painted map drawn, not two over each other")
      end
    end
    -- the fade
    local z1 = T.zone(0, 0, 0, -2000, -3000)
    eq(T.caveAlpha(z1, 1, 300), 0, "a view 10 times the cave: not drawn")
    eq(T.caveAlpha(z1, 2.5, 300), 0, "a view 4 times the cave: just not yet")
    eq(T.caveAlpha(z1, 5, 300), 1, "a view 2 times the cave: whole")
    check(close(T.caveAlpha(z1, 3000 / 900, 300), 0.5, 1e-6), "a view 3 times the cave: half")
    eq(T.caveAlpha(z1, 16, 30), 1, "a 30-yard cave is whole at a view of 187 yards (it fades as a 94-yard one)")

    -- minimap-picture caves on the real data: every zone, the deepest zoom over each cave
    local zonesSeen, drawn, worst, wrongFile = 0, 0, 0, 0
    local rawZones = K.raw and K.raw.maps and K.raw.maps.caveZones or {}
    for zoneId in pairs(rawZones) do
      local zone = zoneOf(zoneId)
      local caves = K.caves(zoneId)
      if zone and #caves > 0 then
        zonesSeen = zonesSeen + 1
        local cap = T.maxZoom(zone, 660)
        local skip = M.caveMaps(zoneId)
        for _, c in ipairs(caves) do
          if c.continent == zone.continent then
            local cx, cy = T.point(zone, (c.north0 + c.north1) / 2, (c.west0 + c.west1) / 2)
            if cx > 0 and cx < 1 and cy > 0 and cy < 1 then
              local list = T.caves(caves, zone, cap, cx, cy, skip)
              local n = 0
              for _, e in ipairs(list) do
                n = n + #e.cave.pictures
                for _, p in ipairs(e.cave.pictures) do
                  if type(p.file) ~= "number" or p.file < 1 then wrongFile = wrongFile + 1 end
                end
              end
              if n > worst then worst = n end
              drawn = drawn + #list
            end
          end
        end
      end
    end
    check(zonesSeen > 20 and drawn > 100, "caves are found over " .. zonesSeen .. " zones (" .. drawn .. " cave drawings in all)")
    check(worst <= T.MAX_CAVE_PICTURES, "never more than 200 cave pictures at once (most " .. worst .. ")")
    eq(wrongFile, 0, "every cave picture has a file number from the data")
    -- the cap: made-up caves of 74 pictures each, all in view
    do
      local many = {}
      for i = 1, 5 do
        local pics = {}
        for j = 1, 74 do pics[j] = { file = 1000 + j, north = -100, west = -100, side = 32, turn = 0, u1 = 1, v0 = 0 } end
        many[i] = { id = i, continent = 0, north0 = -200 - i, west0 = -200, north1 = -100, west1 = -100, pictures = pics }
      end
      local zs = T.zone(0, 0, 0, -400, -600)
      local list, cut = T.caves(many, zs, 4, 0.25, 0.375, nil)
      check(#list == 2 and cut == 3, "five caves of 74 pictures: two whole caves drawn (148), three left out and counted")
      local skipAll = { { continent = 0, north0 = -300, west0 = -300, north1 = 0, west1 = 0 } }
      local none = T.caves(many, zs, 4, 0.25, 0.375, skipAll)
      eq(#none, 0, "a cave under a painted cave map is left to the painted map")
      local other = T.caves(many, T.zone(1, 0, 0, -400, -600), 4, 0.25, 0.375, nil)
      eq(#other, 0, "a cave of the other continent is never drawn")
    end
    -- one picture's square
    local zs = T.zone(0, 0, 0, -400, -600)
    local fx, fy, fw, fh = T.picture(zs, { north = -100, west = -150, side = 100 })
    check(close(fx, 100 / 600) and close(fy, 50 / 400) and close(fw, 100 / 600) and close(fh, 100 / 400),
      "a picture centred 100 south and 150 east, 100 yards a side, sits where it should")
    eq(T.pictureStep(1, 10, 4), 0, "the first picture is drawn lowest")
    eq(T.pictureStep(10, 10, 4), 3, "the last picture is drawn on top")
    local okOrder = true
    for i = 2, 74 do if T.pictureStep(i, 74, 4) < T.pictureStep(i - 1, 74, 4) then okOrder = false end end
    check(okOrder, "a later picture is never under an earlier one")
  end
end

io.stdout:write(string.format("terrain_test: %d passed, %d failed\n", pass, fail))
os.exit(fail == 0 and 0 or 1)
