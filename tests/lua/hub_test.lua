-- Hub.lua alone (the one window, slice S00, 2026-12-13; notes/hub.md): the hub's logic loaded with Wiki.lua and
-- State.lua, no frame, no client and no data. The switch; the layout arithmetic (the mock-up's boxes at 1200 x 740,
-- then every size a window can have, the three ways the map can sit in its box); the five slots; the one history
-- (page, map, back, forward) and "Show on map" through a stand-in host, with the hub off and on; the host's dirty
-- calls; the twelve stub files and their contract names; the hub's colour tokens; the loader of the hub's scene
-- files in picture_scenes.lua.
--   luajit tests/lua/hub_test.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local pass, fail = 0, 0
local function ok(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function eq(a, b, name) return ok(a == b, tostring(name) .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end

CreateFrame, UIParent, C_Timer = nil, nil, nil
KoboldsCandleNS = {}
local NS = KoboldsCandleNS
local saved = {}                         -- Core's settings table, stood in
NS.settings = function() return saved end
local caughtLog = {}
NS.caught = function(where, err) caughtLog[#caughtLog + 1] = tostring(where) .. ": " .. tostring(err) end

local function load(name)
  local chunk, err = loadfile(dir .. "/" .. name)
  if not chunk then return false, err end
  return pcall(chunk)
end
for _, name in ipairs({ "Wiki.lua", "State.lua" }) do
  local loaded, err = load(name)
  ok(loaded, name .. " loads with no frame and no client: " .. tostring(err))
end

-- From here on a read of a global nobody defined is recorded: a logic file that reached for the game (CreateFrame,
-- a C_ table, a frame) would show up here. Taken off again before the files that are allowed to (the kit, the scenes).
local undefined = {}
setmetatable(_G, { __index = function(_, k) undefined[#undefined + 1] = tostring(k) return nil end })

local loaded, err = load("Hub.lua")
ok(loaded and type(NS.Hub) == "table", "Hub.lua loads with no frame and no client: " .. tostring(err))
local Hub, Wiki, State = NS.Hub, NS.Wiki, NS.State
if type(Hub) ~= "table" then
  io.stdout:write(("hub_test: %d checks, %d failed\n"):format(pass + fail, fail))
  os.exit(1)
end

---------------------------------------------------------------------------------------------------------------
-- The map's entry in the one history
---------------------------------------------------------------------------------------------------------------
do
  local d = Wiki.registered("hub")
  ok(type(d) == "table" and d.section == "map" and d.title == "Map", "the page kind \"hub\" is registered: section map, title Map")
  eq(Hub.KIND, "hub", "Hub.KIND")
  eq(Hub.WIKI_VIEW, "wiki", "Hub.WIKI_VIEW (the wiki view's key)")
  eq(Hub.ZONE_VIEW, "zone", "Hub.ZONE_VIEW (the window's built-in view)")
  Wiki.open("hub")
  local m = Wiki.model()
  ok(type(m) == "table" and m.title == "Map" and not m.placeholder, "the hub's page builds: title Map, not the placeholder")
  eq(Wiki.sectionOf(Wiki.current()), "map", "the hub belongs to the tree's Map section")
  Wiki.reset()
end

---------------------------------------------------------------------------------------------------------------
-- The switch
---------------------------------------------------------------------------------------------------------------
local heard = {}
Hub.listen(function(why) heard[#heard + 1] = why end)
local function heardNow() local t = table.concat(heard, ",") heard = {} return t end
do
  eq(Hub.on(), false, "the hub is off by default")
  saved.hub = "yes"
  eq(Hub.on(), false, "only settings.hub == true switches it on")
  saved.hub = nil
  eq(Hub.set(true), true, "Hub.set(true) answers true")
  ok(Hub.on() == true and saved.hub == true, "Hub.set(true) saves settings.hub = true")
  eq(heardNow(), "where", "Hub.set tells listeners \"where\"")
  Hub.set(false)
  ok(Hub.on() == false and saved.hub == false, "Hub.set(false) saves settings.hub = false")
  eq(heardNow(), "where", "Hub.set(false) tells listeners \"where\"")
  Hub.set("on")
  ok(Hub.on() == false and saved.hub == false, "Hub.set takes a boolean: anything but true is off, and false is what is saved")
  heardNow()
end

---------------------------------------------------------------------------------------------------------------
-- The layout arithmetic (2026-12-14, after the owner saw the hub in game: the map as large as the window allows,
-- its column cut to the picture so there is no dark band; ONE strip under the map for what used to lie on it; a
-- shelf of at least six rows; a bigger window when nobody resized it)
---------------------------------------------------------------------------------------------------------------
-- the shelf's three heights as this test hands them (the game reads NS.HubShelf.SIZE at every call: checked below)
local SH = { tabs = 28, head = 20, row = 22 }
local LEAST = SH.tabs + SH.head + 6 * SH.row       -- 180: the tab strip, the header and six rows
local WANT = SH.tabs + SH.head + 9 * SH.row        -- 246: the same with the nine rows a tall enough window gets
do
  local want = { w = 1200, h = 740, bar = 38, strip = 28, side = 410, rows = 6, rowsWant = 9, mapKeep = 580, mapMin = 220, leftMin = 528 }
  local n = 0
  for k, v in pairs(want) do eq(Hub.SIZE[k], v, "Hub.SIZE." .. k) end
  for _ in pairs(Hub.SIZE) do n = n + 1 end
  eq(n, 10, "Hub.SIZE has the contract's ten numbers and no other")
  ok(Hub.SIZE.tabs == nil and Hub.SIZE.head == nil and Hub.SIZE.row == nil and Hub.SIZE.shelf == nil,
    "Hub.SIZE carries none of the shelf's own heights (they are HubShelf's)")
  eq(Hub.shelfMin({ shelf = SH }), LEAST, "Hub.shelfMin: the tab strip, the header and six rows")
  eq(Hub.shelfWant({ shelf = SH }), WANT, "Hub.shelfWant: the tab strip, the header and nine rows")
  ok(Hub.DEFAULT.w == 1440 and Hub.DEFAULT.map == 652 and Hub.DEFAULT.share == 0.88 and Hub.DEFAULT.h == nil,
    "Hub.DEFAULT: 1440 wide, a map 652 high, 88% of the screen at most; no height written down (it is worked out)")
end

local function rectIs(r, x, y, w, h, name)
  ok(type(r) == "table" and r.x == x and r.y == y and r.w == w and r.h == h,
    name .. ": got " .. tostring(r and r.x) .. "," .. tostring(r and r.y) .. " " .. tostring(r and r.w) .. "x" .. tostring(r and r.h)
    .. ", want " .. x .. "," .. y .. " " .. w .. "x" .. h)
  ok(type(r) == "table" and r[1] == r.x and r[2] == r.y and r[3] == r.w and r[4] == r.h, name .. ": readable as r[1] .. r[4] too")
end
local function R(w, h, opts)
  opts = opts or {}
  if opts.shelf == nil then opts.shelf = SH end
  return Hub.rects(w, h, opts)
end

-- the size of a window nobody resized
do
  local function size(...) local a, b = Hub.defaultSize(...) return tostring(a) .. " x " .. tostring(b) end
  eq(size(2140, 1200, 940, 560), "1440 x 966", "a 2140 x 1200 screen (the owner's): 1440 x 966 (a 978 x 652 map over nine rows)")
  eq(size(1920, 1080, 940, 560), "1440 x 950", "a 1920 x 1080 screen: 88% of its height")
  eq(size(1707, 960, 940, 560), "1440 x 844", "a 1707 x 960 screen: 88% of its height")
  eq(size(1365, 768, 940, 560), "1201 x 675", "a 1365 x 768 screen: 88% both ways")
  eq(size(1024, 768, 940, 560), "940 x 675", "a 1024 x 768 screen: never under the window's least width")
  eq(size(800, 600, 940, 560), "940 x 560", "a screen smaller than the least window: the least (the window's own cap is the screen)")
  eq(size(nil, nil, 940, 560), "1440 x 966", "a screen that cannot be read: 1440 x 966")
  eq(size(5120, 1440, 940, 560), "1440 x 966", "a very large screen: never more than 1440 x 966")
  -- the height is worked out from the shelf's own sizes at the call, never copied
  do
    local was = NS.HubShelf
    NS.HubShelf = { SIZE = { tabs = 30, head = 24, row = 30 } }
    eq(size(5120, 2880, 940, 560), "1440 x " .. (2 + 38 + 652 + 28 + 30 + 24 + 9 * 30), "the shelf's rows 30 high: the default is as much taller")
    NS.HubShelf = was
  end
  -- that default gives the 978 x 652 map and nine rows
  do
    local dw, dh = Hub.defaultSize(2140, 1200, 940, 560)
    local r = Hub.rects(dw, dh, { shelf = SH })
    ok(r.map.w == 978 and r.map.h == 652 and r.rows == 9 and r.shelf.h == WANT, "the default window: a 978 x 652 map and nine rows ("
      .. r.map.w .. " x " .. r.map.h .. ", " .. r.rows .. " rows)")
  end
  local good = true
  for sw = 900, 4000, 53 do
    for sh = 500, 2200, 41 do
      local a, b = Hub.defaultSize(sw, sh, 940, 560)
      if a > math.max(940, 0.88 * sw) or b > math.max(560, 0.88 * sh) or a > 1440 or b > 966 or a < 940 or b < 560
        or a ~= math.floor(a) or b ~= math.floor(b) then good = false end
    end
  end
  ok(good, "every screen: whole numbers, never over 88% of it (but for the least window), never over 1440 x 966, never under 940 x 560")
end

-- at the mock-up's size and at the default: the numbers worked out by hand
do
  local r = R(1200, 740)
  rectIs(r.bar, 1, 1, 1198, 38, "1200 x 740: the top bar")
  rectIs(r.map, 1, 39, 738, 492, "1200 x 740: the map")
  rectIs(r.tools, 1, 531, 738, 28, "1200 x 740: the strip under the map")
  rectIs(r.shelf, 1, 559, 738, 180, "1200 x 740: the shelf")
  rectIs(r.side, 739, 39, 460, 700, "1200 x 740: the side column")
  ok(r.shelfShut == false and r.rows == 6 and r.spare == 50 and r.fit == "whole",
    "1200 x 740: the shelf open, six rows, the side column 50 over its least, the map whole")
  rectIs(Hub.mapFit(r.map.w, r.map.h), 0, 0, 738, 492, "1200 x 740: the map's picture IS its box (no band)")
  ok(738 * 492 > 1.3 * 636 * 424, "1200 x 740: the map's picture is over 30% larger than the 636 x 424 the owner saw")
  r = R(1440, 966)
  rectIs(r.bar, 1, 1, 1438, 38, "1440 x 966 (the default): the top bar")
  rectIs(r.map, 1, 39, 978, 652, "1440 x 966: the map")
  rectIs(r.tools, 1, 691, 978, 28, "1440 x 966: the strip under the map")
  rectIs(r.shelf, 1, 719, 978, 246, "1440 x 966: the shelf")
  rectIs(r.side, 979, 39, 460, 926, "1440 x 966: the side column")
  eq(r.rows, 9, "1440 x 966: nine rows")
  rectIs(Hub.mapFit(r.map.w, r.map.h), 0, 0, 978, 652, "1440 x 966: the map's picture IS its box (no band)")
  -- NINE ROWS WHEN THE WINDOW IS TALL ENOUGH, SIX THE FLOOR (the owner of the rows: "I'd like to see a lot more at a
  -- time"). From the default down: the map gives height first and the shelf keeps nine rows, until the map is at
  -- mapKeep (580); then the shelf gives its rows, to six; then the map gets smaller again.
  r = R(1440, 900)
  rectIs(r.map, 1, 39, 879, 586, "1440 x 900: the map gave the height, not the shelf")
  rectIs(r.shelf, 1, 653, 879, 246, "1440 x 900: the shelf keeps nine rows")
  ok(r.rows == 9 and r.side.w == 559, "1440 x 900: nine rows; the side column has the width the map left (" .. r.side.w .. ")")
  r = R(1440, 894)
  ok(r.map.h == 580 and r.rows == 9, "1440 x 894: the map at mapKeep, still nine rows (" .. r.map.h .. ", " .. r.rows .. ")")
  r = R(1440, 872)
  ok(r.map.h == 580 and r.rows == 8 and r.shelf.h == 224, "1440 x 872: the map keeps 580, the shelf gave a row (" .. r.map.h .. ", " .. r.rows .. ")")
  r = R(1440, 860)
  ok(r.map.h == 580 and r.rows == 7 and r.shelf.h == 212, "1440 x 860: the map keeps 580, seven rows (" .. r.map.h .. ", " .. r.shelf.h .. ")")
  r = R(1440, 828)
  ok(r.map.h == 580 and r.rows == 6 and r.shelf.h == 180, "1440 x 828: the map keeps 580, the shelf at its six rows (" .. r.map.h .. ", " .. r.shelf.h .. ")")
  r = R(1440, 827)
  ok(r.map.h == 579 and r.rows == 6 and r.shelf.h == 180, "1440 x 827: under that the shelf keeps six and the map gets smaller (" .. r.map.h .. ")")
  local d = Hub.rects()
  ok(d.map.w == 738 and d.map.h == 492 and d.side.w == 460, "Hub.rects() with no size is the mock-up's window (and reads the shelf's heights itself)")
  -- THE SHELF FOLDED (review of 2026-12-14, Must fix 1): its box is its tab strip ALONE at every size, right under
  -- the strip; the map takes what it can use and the columns move; height the map cannot use (the side column's
  -- least stops it) is in no box: the answer's `rest`, the window's own ground
  ok(r.rest == 0 and d.rest == 0 and R(940, 560).rest == 0 and R(1500, 1300).rest == 0, "the shelf open: no height outside the boxes (rest 0)")
  local s = R(1200, 740, { shelfShut = true })
  rectIs(s.map, 1, 39, 788, 525, "1200 x 740, the shelf shut: the map as large as the side column's least allows")
  rectIs(s.tools, 1, 564, 788, 28, "1200 x 740, the shelf shut: the strip under the map")
  rectIs(s.shelf, 1, 592, 788, 28, "1200 x 740, the shelf shut: its box is its tab strip alone, right under the strip")
  rectIs(s.side, 789, 39, 410, 700, "1200 x 740, the shelf shut: the side column at its least")
  eq(s.rest, 119, "1200 x 740, the shelf shut: 119 of the window's ground under the tab strip, in no box")
  ok(s.shelfShut == true and s.rows == 0, "the answer says the shelf is shut")
  rectIs(Hub.mapFit(s.map.w, s.map.h), 0, 0, 788, 525, "the shelf shut: still no band")
  s = R(1440, 966, { shelfShut = true })
  rectIs(s.map, 1, 39, 1028, 685, "1440 x 966 (the default), the shelf shut: the map")
  rectIs(s.tools, 1, 724, 1028, 28, "1440 x 966, the shelf shut: the strip")
  rectIs(s.shelf, 1, 752, 1028, 28, "1440 x 966, the shelf shut: the tab strip alone (it was a box of 213, 185 of it empty)")
  eq(s.rest, 185, "1440 x 966, the shelf shut: 185 of ground")
  s = R(940, 560, { shelfShut = true })
  rectIs(s.map, 1, 39, 528, 352, "940 x 560, the shelf shut: the map")
  rectIs(s.shelf, 1, 419, 528, 28, "940 x 560, the shelf shut: the tab strip alone")
  eq(s.rest, 112, "940 x 560, the shelf shut: 112 of ground")
  s = R(1900, 1000, { shelfShut = true })
  ok(s.shelf.h == SH.tabs and s.map.h == 904 and s.map.w == 1356 and s.rest == 0, "1900 x 1000, the shelf shut: the shelf is its tab strip, the map has all the height (" .. s.map.w .. " x " .. s.map.h .. ", rest " .. s.rest .. ")")
  s = R(2140, 1200, { shelfShut = true })
  ok(s.shelf.h == SH.tabs and s.rest == 0 and s.shelf.y + s.shelf.h == 1199, "2140 x 1200, the shelf shut: a window wide enough, the tab strip at the window's bottom (rest " .. s.rest .. ")")
end

-- the map's picture in a box (Hub.mapFit is as it was)
do
  rectIs(Hub.mapFit(788, 424), 76, 0, 636, 424, "mapFit, a 788 x 424 box: 636 x 424, a band of 76 each side")
  rectIs(Hub.mapFit(788, 424, 1), 182, 0, 424, 424, "mapFit with the map's own shape (1 to 1): 424 x 424, centred")
  rectIs(Hub.mapFit(788, 424, 2), 0, 15, 788, 394, "mapFit with a 2 to 1 map: as wide as the box, bands above and below")
  rectIs(Hub.mapFit(788, 424, 0), 76, 0, 636, 424, "mapFit with a shape that is no shape: 3 to 2")
  rectIs(Hub.mapFit(788, 424, 1.5, "fill"), 0, -51, 788, 525, "mapFit \"fill\": the box filled, the picture cut above and below")
  rectIs(Hub.mapFit(788, 424, 1.5, "whole"), 76, 0, 636, 424, "mapFit \"whole\" by name")
  rectIs(Hub.mapFit(788, 424, 1.5, "tall"), 76, 0, 636, 424, "mapFit \"tall\": the picture is whole in its box, as \"whole\"")
  -- the three names give the same boxes now (the column is cut to the picture): only the answer's `fit` differs
  eq(Hub.FIT, "whole", "Hub.FIT: the whole zone shows")
  for _, how in ipairs({ "whole", "tall", "fill" }) do
    local t = R(1200, 740, { fit = how })
    ok(t.map.w == 738 and t.map.h == 492 and t.shelf.h == 180 and t.fit == how, "fit \"" .. how .. "\": the same boxes, the answer says \"" .. how .. "\"")
    rectIs(Hub.mapFit(t.map.w, t.map.h, 1.5, how), 0, 0, 738, 492, "fit \"" .. how .. "\": the picture is the box")
  end
  Hub.FIT = "fill"
  ok(Hub.mapFit(788, 424).h == 525 and R(1200, 740).fit == "fill", "Hub.FIT = \"fill\": mapFit fills, the answer says so")
  Hub.FIT = "nonsense"
  ok(Hub.mapFit(788, 424).w == 636 and R(1200, 740).fit == "whole", "a Hub.FIT nobody knows is \"whole\"")
  Hub.FIT = "whole"
end

-- maps of another shape (opts.ratio): the column follows the picture
do
  local r = R(1440, 966, { ratio = 1 })
  ok(r.map.w == 652 and r.map.h == 652 and r.side.w == 786, "1440 x 966, a 1 to 1 map: a 652 x 652 box, the side column has the rest (" .. r.map.w .. " x " .. r.map.h .. ", " .. r.side.w .. ")")
  rectIs(Hub.mapFit(r.map.w, r.map.h, 1), 0, 0, 652, 652, "a 1 to 1 map: no band")
  r = R(1200, 740, { ratio = 3 })
  ok(r.map.w == 788 and r.map.h == 263 and r.side.w == 410 and r.shelf.h == 409, "1200 x 740, a 3 to 1 map: stopped by the width, the shelf has the height left (" .. r.map.w .. " x " .. r.map.h .. ", shelf " .. r.shelf.h .. ")")
  -- the ONE case with a band: a picture narrower than the column's least (the shelf under it must stay usable)
  r = R(1200, 740, { ratio = 0.5 })
  ok(r.map.w == Hub.SIZE.leftMin and r.map.h == 492, "1200 x 740, a map twice as tall as wide: the column keeps leftMin (" .. r.map.w .. ")")
  rectIs(Hub.mapFit(r.map.w, r.map.h, 0.5), 141, 0, 246, 492, "... and the picture is centred in it, a band of 141 each side")
  r = R(1200, 740, { ratio = 1 })
  ok(r.map.w == 528 and r.map.h == 492 and r.side.w == 670, "1200 x 740, a 1 to 1 map (492 wide, under leftMin): the column keeps 528 (" .. r.map.w .. " x " .. r.map.h .. ", " .. r.side.w .. ")")
  rectIs(Hub.mapFit(r.map.w, r.map.h, 1), 18, 0, 492, 492, "... a band of 18 each side")
end

-- the other sizes, by hand
do
  local r = R(940, 560)
  -- the smallest window: the six rows leave the map 312 of height, a picture 468 wide; the column keeps its least
  -- (528: the shelf is never narrower than it was), so here, and only under about 600 of height, there is a band
  rectIs(r.map, 1, 39, 528, 312, "940 x 560: the map's box")
  rectIs(Hub.mapFit(r.map.w, r.map.h), 30, 0, 468, 312, "940 x 560: the whole picture, centred, 30 at each side")
  rectIs(r.tools, 1, 351, 528, 28, "940 x 560: the strip")
  rectIs(r.shelf, 1, 379, 528, 180, "940 x 560: the shelf, six rows")
  rectIs(r.side, 529, 39, 410, 520, "940 x 560: the side column at its least")
  r = R(940, 600)
  rectIs(r.map, 1, 39, 528, 352, "940 x 600: the map's box")
  rectIs(Hub.mapFit(r.map.w, r.map.h), 0, 0, 528, 352, "940 x 600: from here up, no band")
  r = R(1200, 560)
  ok(r.map.w == 528 and r.shelf.w == 528 and r.side.w == 670, "1200 x 560 (wide and low): the column keeps 528, the side column has the rest (" .. r.map.w .. ", " .. r.side.w .. ")")
  r = R(1100, 660)
  rectIs(r.map, 1, 39, 618, 412, "1100 x 660: the map")
  rectIs(r.shelf, 1, 479, 618, 180, "1100 x 660: the shelf")
  rectIs(r.side, 619, 39, 480, 620, "1100 x 660: the side column")
  -- a tall, narrow window: the side column's least stops the map; the height left over is the shelf's (more rows)
  r = R(1500, 1300)
  rectIs(r.map, 1, 39, 1088, 725, "1500 x 1300: the map as wide as the side column's least allows")
  rectIs(r.shelf, 1, 792, 1088, 507, "1500 x 1300: the shelf has the spare height")
  rectIs(r.side, 1089, 39, 410, 1260, "1500 x 1300: the side column at its least")
  ok(r.spare == 0 and r.rows == 20, "1500 x 1300: no width spare, twenty rows (" .. r.rows .. ")")
  r = R(1900, 1300)
  rectIs(r.map, 1, 39, 1479, 986, "1900 x 1300: the map over nine rows")
  rectIs(r.shelf, 1, 1053, 1479, 246, "1900 x 1300: the shelf, nine rows")
  rectIs(r.side, 1480, 39, 419, 1260, "1900 x 1300: the side column")
  -- a very wide window (the owner's screen is): the map has the height the nine rows leave, the side the spare width
  r = R(3440, 1440)
  rectIs(r.map, 1, 39, 1689, 1126, "3440 x 1440: the map as tall as the window allows")
  rectIs(r.side, 1690, 39, 1749, 1400, "3440 x 1440: the side column has the spare width")
  ok(r.spare == 1339 and r.shelf.h == 246 and r.rows == 9, "3440 x 1440: the answer says how much width was spare; nine rows")
  -- the owner's full screen (2140 x 1200, a margin of 16): the map he gets there
  r = R(2108, 1168)
  ok(r.map.w == 1281 and r.map.h == 854 and r.rows == 9, "full screen on the owner's screen: a 1281 x 854 map over nine rows (" .. r.map.w .. " x " .. r.map.h .. ")")
  -- lower than any window goes: the map keeps mapMin and the shelf gives way under its least
  local low = R(1200, 430)
  ok(low.map.h == Hub.SIZE.mapMin and low.shelf.h == 142 and low.rows == 4, "1200 x 430: the map keeps 220, the shelf has what is left (" .. low.map.h .. ", " .. low.shelf.h .. ", " .. low.rows .. " rows)")
end

-- the shelf's heights are HubShelf's own, read at every call
do
  local was = NS.HubShelf
  NS.HubShelf = nil
  local a = Hub.rects(1200, 740)
  ok(a.shelf.h == 180 and a.map.h == 492, "HubShelf.lua not loaded: Hub.SHELF_FALLBACK stands in (" .. a.shelf.h .. ")")
  NS.HubShelf = { SIZE = { tabs = 30, head = 24, row = 30 } }
  local b = Hub.rects(1200, 740)
  ok(b.shelf.h == 30 + 24 + 6 * 30 and b.map.h == 700 - 28 - 234 and b.rows == 6, "NS.HubShelf.SIZE changed: the next call uses it (shelf " .. b.shelf.h .. ", map " .. b.map.h .. ")")
  eq(Hub.shelfMin(), 234, "Hub.shelfMin() reads it too")
  local c = Hub.rects(1200, 740, { shelf = SH })
  eq(c.shelf.h, 180, "opts.shelf wins over NS.HubShelf.SIZE")
  NS.HubShelf = { SIZE = { tabs = "x", head = -3 } }
  eq(Hub.rects(1200, 740).shelf.h, 180, "a height that is no number: the fallback, nothing raised")
  NS.HubShelf = was
end

-- every size: nothing negative, nothing outside the window, the parts tile, no band, the shelf's box ends at the
-- window's inner bottom edge, the map is as large as the rule allows
local function invariants(w, h, opts, real)
  opts = opts or {}
  opts.shelf = SH
  local r = Hub.rects(w, h, opts)
  local Z = Hub.SIZE
  local shut = opts.shelfShut == true
  local bad = {}
  local function need(cond, what) if not cond then bad[#bad + 1] = what end end
  for _, k in ipairs({ "bar", "map", "tools", "shelf", "side" }) do
    local p = r[k]
    need(p.x >= 0 and p.y >= 0 and p.w >= 0 and p.h >= 0, k .. " negative")
    need(p.x + p.w <= math.max(w - 1, p.x) and p.y + p.h <= math.max(h - 1, p.y), k .. " outside the window")
    need(p.x == math.floor(p.x) and p.y == math.floor(p.y) and p.w == math.floor(p.w) and p.h == math.floor(p.h), k .. " not whole pixels")
  end
  need(r.map.w == r.shelf.w and r.map.x == r.shelf.x and r.map.w == r.tools.w and r.map.x == r.tools.x, "the strip and the shelf are not under the map")
  need(r.map.y + r.map.h == r.tools.y, "a gap or an overlap between the map and the strip")
  need(r.tools.y + r.tools.h == r.shelf.y, "a gap or an overlap between the strip and the shelf")
  need(type(r.rest) == "number" and r.rest >= 0 and r.rest == math.floor(r.rest), "rest is not a whole number, 0 or more")
  need(r.map.h + r.tools.h + r.shelf.h + (r.rest or 0) == r.side.h and r.map.y == r.side.y, "the left column (with the ground under a folded shelf) and the side column differ in height")
  need(r.map.x + r.map.w == r.side.x, "a gap or an overlap between the map and the side column")
  need(r.bar.y + r.bar.h == r.map.y, "a gap or an overlap under the top bar")
  local fit = Hub.mapFit(r.map.w, r.map.h)
  need(fit.x >= 0 and fit.y >= 0 and fit.x + fit.w <= r.map.w and fit.y + fit.h <= r.map.h, "the map's picture does not fit whole")
  if real then        -- a size the window can have (940 x 560 and up)
    need(r.bar.w == w - 2 and r.map.w + r.side.w == w - 2 and r.bar.h + r.side.h == h - 2, "the parts do not fill the window")
    need(r.bar.h == Z.bar, "the bar is not " .. Z.bar)
    need(r.tools.h == Z.strip, "the strip is not " .. Z.strip)
    -- nothing cut by the window's bottom edge: the shelf's box ends where the side column does, inside the border
    -- (the folded shelf is its tab strip alone: under it only `rest` of the window's ground)
    need(r.shelf.y + r.shelf.h + r.rest == h - 1 and r.side.y + r.side.h == h - 1, "the shelf's box does not end at the window's inner bottom edge")
    need(shut or r.rest == 0, "the open shelf leaves height in no box (" .. tostring(r.rest) .. ")")
    need(r.map.h >= Z.mapMin, "the map under mapMin (" .. r.map.h .. ")")
    need(r.side.w >= Z.side, "the side column under its least (" .. r.side.w .. ")")
    need(r.spare == r.side.w - Z.side, "spare is not what the side column has over its least")
    -- NO BAND: the picture is the box. The one exception is a picture narrower than the column's least (a window
    -- under about 600 high): the column keeps leftMin, the picture is centred, as tall as the box
    need(fit.y == 0 and fit.h == r.map.h, "the picture is not as tall as its box (" .. fit.h .. " in " .. r.map.h .. ")")
    need(r.map.w >= Z.leftMin, "the map's column under its least (" .. r.map.w .. ")")
    if math.floor(r.map.h * 1.5 + 0.5) >= Z.leftMin then
      need(fit.x == 0 and fit.w == r.map.w, "a band: picture " .. fit.w .. " x " .. fit.h .. " in a box " .. r.map.w .. " x " .. r.map.h)
    else
      need(r.map.w == Z.leftMin and fit.w < Z.leftMin and math.abs((r.map.w - fit.w) - 2 * fit.x) <= 1,
        "a low window: the column is not leftMin with the picture centred (" .. r.map.w .. ", picture " .. fit.w .. " at " .. fit.x .. ")")
      need(not shut and h < 600, "a band in a window that has the height (" .. w .. " x " .. h .. ")")
    end
    need(math.abs(fit.w - 1.5 * fit.h) <= 1, "the picture is not 3 to 2 (" .. fit.w .. " x " .. fit.h .. ")")
    -- as large as the rule allows: stopped by the side column's least, or the shelf has its nine rows and the map the
    -- rest, or the map is at mapKeep and the shelf between six and nine rows, or the shelf is at its six rows
    local least = shut and SH.tabs or LEAST
    local want = shut and SH.tabs or WANT
    need(r.shelf.h >= least, "the shelf under its least (" .. r.shelf.h .. ")")
    -- NEVER AN EMPTY BOX: folded, the shelf's box is its tab strip and nothing more; ground is left only where the
    -- side column's least stops the map
    if shut then
      need(r.shelf.h == SH.tabs, "the folded shelf's box is not its tab strip alone (" .. r.shelf.h .. ")")
      need(r.rest == 0 or r.side.w <= Z.side + 1, "ground left under the folded shelf though the map could be larger (rest " .. r.rest .. ", side " .. r.side.w .. ")")
    end
    need(r.side.w <= Z.side + 1 or r.shelf.h == want or (r.map.h == Z.mapKeep and r.shelf.h > least and r.shelf.h < want)
      or (r.shelf.h == least and r.map.h <= Z.mapKeep),
      "neither the map nor the shelf has what the rule gives: map " .. r.map.h .. ", shelf " .. r.shelf.h .. ", side " .. r.side.w)
    if not shut and h >= 900 then need(r.rows >= Z.rowsWant, "a window 900 high or more with under nine rows (" .. tostring(r.rows) .. ")") end
    if shut then
      local open = Hub.rects(w, h, { shelf = SH })
      need(r.map.h >= open.map.h and r.map.w >= open.map.w, "folding the shelf made the map smaller")
      need(r.rows == 0, "the shut shelf says it has rows")
    else
      need(r.rows >= Z.rows and r.rows == math.floor((r.shelf.h - SH.tabs - SH.head) / SH.row), "the rows (" .. tostring(r.rows) .. ")")
    end
  end
  return #bad == 0, table.concat(bad, "; ")
end
do
  for _, s in ipairs({ { 940, 560 }, { 1100, 660 }, { 1200, 740 }, { 1440, 860 }, { 1440, 900 }, { 1440, 966 }, { 1900, 1300 }, { 3440, 1440 } }) do
    local good, why = invariants(s[1], s[2], nil, true)
    ok(good, s[1] .. " x " .. s[2] .. ": " .. why)
    good, why = invariants(s[1], s[2], { shelfShut = true }, true)
    ok(good, s[1] .. " x " .. s[2] .. ", the shelf shut: " .. why)
  end
  local n, firstBad = 0, nil
  for w = 940, 3440, 37 do
    for h = 560, 1440, 23 do
      n = n + 1
      local good, why = invariants(w, h, nil, true)
      if not good and not firstBad then firstBad = w .. " x " .. h .. ": " .. why end
      good, why = invariants(w, h, { shelfShut = true }, true)
      if not good and not firstBad then firstBad = w .. " x " .. h .. " shut: " .. why end
    end
  end
  ok(firstBad == nil, n .. " sizes from 940 x 560 to 3440 x 1440: " .. tostring(firstBad))
  -- sizes no window has: still nothing negative, no error
  for _, s in ipairs({ { 0, 0 }, { 1, 1 }, { 100, 50 }, { 300, 200 }, { 500, 300 }, { 2000, 100 }, { 100, 2000 } }) do
    local ran, good, why = pcall(invariants, s[1], s[2], nil, false)
    ok(ran and good, s[1] .. " x " .. s[2] .. " (no window is this small): " .. tostring(ran and why or good))
  end
  ok(pcall(Hub.rects, "x", nil) and pcall(Hub.rects, -5, -5), "a size that is not a number raises nothing")
end

-- a larger window never gives a smaller map; the height a window gains is the map's until the side column stops it
do
  local good, last = true, 0
  for h = 560, 1440 do
    local m = R(1440, h).map.h
    if m < last then good = false end
    last = m
  end
  ok(good, "1440 wide, from 560 to 1440 high: the map never shrinks as the window grows")
  good, last = true, 0
  for w = 940, 3440 do
    local m = R(w, 900).map.w
    if m < last then good = false end
    last = m
  end
  ok(good and last == 879, "900 high, from 940 to 3440 wide: the map never narrows; past 1291 wide it has all the height can use (879): " .. last)
  -- up the heights at 1440 wide: six rows and the map growing to mapKeep (827 high); then the map waits at mapKeep
  -- while the shelf grows to nine rows (894 high); then nine rows and every other pixel of height is the map's
  good = true
  local lastShelf = 0
  for h = 560, 1440 do
    local r = R(1440, h)
    local Z = Hub.SIZE
    local want
    if h <= 827 then want = (r.shelf.h == LEAST and r.map.h <= Z.mapKeep)
    elseif h <= 894 then want = (r.map.h == Z.mapKeep and r.shelf.h >= LEAST and r.shelf.h <= WANT)
    else want = (r.shelf.h == WANT and r.map.h >= Z.mapKeep) end
    if h >= 1000 then want = (r.side.w == Z.side and r.map.h == 685 and r.shelf.h >= WANT) end      -- the side column's least stops the map
    if not want or r.shelf.h < lastShelf then good = false end
    lastShelf = r.shelf.h
  end
  ok(good, "1440 wide, 560 to 1440 high: six rows up to 827, the map waits at 580 while the shelf grows to nine rows (894), then the height is the map's; the shelf never shrinks as the window grows")
  eq(R(1200, 700).map.h, 452, "1200 x 700: the 40 missing pixels come off the map (the shelf keeps six rows)")
  eq(R(1200, 900).map.h, 525, "1200 x 900: the side column's least stops the map at 788 x 525")
  eq(R(1200, 900).shelf.h, 307, "1200 x 900: the shelf has the rest (eleven rows)")
end

---------------------------------------------------------------------------------------------------------------
-- The five slots
---------------------------------------------------------------------------------------------------------------
do
  local n = 0
  for _ in pairs(Hub.slots()) do n = n + 1 end
  eq(n, 0, "no slot is registered until a drawing file fills one")
  local function f() end
  ok(select(1, Hub.slot(nil)) == false and select(1, Hub.slot({ key = "bar" })) == false
    and select(1, Hub.slot({ key = "tabs", build = f })) == false, "a slot needs a table, one of the five keys and a build")
  local _, why = Hub.slot({ key = "nope", build = f })
  ok(type(why) == "string" and why:find("sidePage", 1, true) ~= nil, "a refused slot says why, and names the five keys (" .. tostring(why) .. ")")
  local layout, paint, hide = function() end, function() end, function() end
  for _, k in ipairs({ "bar", "shelf", "side", "sidePage", "mapTools" }) do
    eq(Hub.slot({ key = k, build = f, layout = layout, paint = paint, hide = hide }), true, "the slot " .. k .. " registers")
  end
  local s = Hub.slots()
  ok(s.bar and s.shelf and s.side and s.sidePage and s.mapTools, "Hub.slots() answers bar, shelf, side, sidePage and mapTools")
  ok(s.sidePage.key == "sidePage" and s.sidePage.build == f, "the fifth slot, sidePage (a picked monster's small page), is kept as the others")
  ok(s.bar.key == "bar" and s.bar.build == f and s.bar.layout == layout and s.bar.paint == paint and s.bar.hide == hide,
    "a slot keeps key, build, layout, paint and hide")
  local g = function() end
  Hub.slot({ key = "bar", build = g, layout = "no" })
  ok(Hub.slots().bar.build == g and Hub.slots().bar.layout == nil and Hub.slots().bar.hide == nil,
    "the same key again replaces it; what is not a function is left out")
  s.shelf = nil
  ok(Hub.slots().shelf ~= nil, "Hub.slots() hands out a copy of the list")
  eq(table.concat(Hub.SLOTS, ","), "bar,shelf,side,sidePage,mapTools", "Hub.SLOTS: the five")
end

---------------------------------------------------------------------------------------------------------------
-- A stand-in host: what Window.lua hands in at build
---------------------------------------------------------------------------------------------------------------
local function standIn()
  local h = { calls = {}, viewKey = "zone", isShown = false, zones = { m1422 = true, m1420 = true },
    views = { zone = true, wiki = true, table = true } }
  local function note(text) h.calls[#h.calls + 1] = text end
  h.state = State.new({})
  h.env = function() return {} end
  h.view = function() return h.viewKey end
  h.showView = function(key)
    note("showView " .. tostring(key))
    if not h.views[key] then return false end
    h.viewKey = key
    if not h.lazy then h.isShown = true end   -- as Win.showView: a closed window opens on the view (lazy: it does not)
    return true
  end
  h.openZone = function(key, at)
    note("openZone " .. tostring(key))
    if not h.zones[key] then return false end
    h.viewKey, h.zone, h.at, h.isShown = "zone", key, at, true
    return true
  end
  h.show = function() note("show") h.isShown = true end
  h.shown = function() return h.isShown end
  h.dirtied = {}
  h.dirty = function(key) h.dirtied[#h.dirtied + 1] = tostring(key) end
  h.dirt = function() local t = table.concat(h.dirtied, ",") h.dirtied = {} return t end
  h.said = function() local t = table.concat(h.calls, "; ") h.calls = {} return t end
  return h
end
local function histLen() local list = Wiki.history() return #list end
local function cur() local e = Wiki.current() return e and (e.kind .. (e.id ~= nil and (":" .. tostring(e.id)) or "")) or "nothing" end

do
  eq(Hub.host(), nil, "no host until the window hands one in")
  local h = standIn()
  eq(Hub.host(h), h, "Hub.host(t) keeps the host and answers it")
  eq(Hub.host(), h, "Hub.host() answers the host handed in")
  Hub.host(false)
  eq(Hub.host(), nil, "Hub.host(false) forgets it")
end

---------------------------------------------------------------------------------------------------------------
-- The one history: page, map, back, forward (the hub on)
---------------------------------------------------------------------------------------------------------------
do
  Wiki.reset()
  Hub.set(true)
  local h = standIn()
  Hub.host(h)
  heardNow()
  eq(Hub.where(), "hub", "a fresh window is on the hub")
  ok(Hub.canBack() == false and Hub.canForward() == false, "nothing to go back or forward to yet")
  eq(Hub.back(), false, "Back with no history answers false")

  eq(Hub.go("creature", 1853), true, "Hub.go to a page answers true")
  eq(cur(), "creature:1853", "the page is the history's current entry")
  ok(h.viewKey == "wiki" and h.isShown == true, "the window shows the wiki view (" .. h.said() .. ")")
  eq(Hub.where(), "page", "where: page")
  eq(heardNow(), "where", "one move tells listeners \"where\" once")

  eq(Hub.go("hub"), true, "Hub.go(\"hub\") answers true")
  eq(cur(), "hub", "the map is one entry in the same history")
  ok(h.viewKey == "zone", "the window shows the map (" .. h.said() .. ")")
  eq(Hub.where(), "hub", "where: hub")
  ok(Hub.canBack() == true and Hub.canForward() == false, "back is lit, forward is not")
  eq(histLen(), 2, "two entries: the page, the map")
  eq(heardNow(), "where", "going to the map tells \"where\" once")

  eq(Hub.back(), true, "Back from the map")
  ok(cur() == "creature:1853" and h.viewKey == "wiki" and Hub.where() == "page", "Back returns to the page (" .. cur() .. ", " .. h.viewKey .. ")")
  ok(Hub.canBack() == false and Hub.canForward() == true, "at the first entry: forward is lit, back is not")
  eq(heardNow(), "where", "Back tells \"where\" once")
  eq(Hub.forward(), true, "Forward")
  ok(cur() == "hub" and h.viewKey == "zone" and Hub.where() == "hub", "Forward returns to the map (" .. cur() .. ", " .. h.viewKey .. ")")
  eq(heardNow(), "where", "Forward tells \"where\" once")
  eq(Hub.forward(), false, "Forward at the end answers false")
  eq(heardNow(), "", "a move that did not happen tells nobody")

  Hub.go("hub")
  eq(histLen(), 2, "the map twice in a row is one entry")
  Hub.go("creature", 4)
  ok(Hub.go() == true and cur() == "hub" and h.viewKey == "zone", "Hub.go() with no kind is the map")
  ok(Hub.go(5) == false and Hub.go("") == false and cur() == "hub", "a kind that is not a string goes nowhere")

  -- Hub.go shows the window itself when showing the view did not (and does not ask twice when it is shown)
  h.lazy, h.isShown = true, false
  h.said()
  Hub.go("creature", 4)
  ok(h.isShown == true and h.said() == "showView wiki; show", "a closed window is shown by Hub.go (showView, then show)")
  Hub.go("hub")
  eq(h.said(), "showView zone", "a shown window is not asked to show again")
  h.lazy = nil
  Hub.go("item", 77, "v", "drops")
  local e = Wiki.current()
  ok(e.kind == "item" and e.id == 77 and e.variant == "v" and e.tab == "drops", "kind, id, variant and tab all reach Wiki.open")
  heardNow()

  -- a page opened behind the hub's back (a link on a page calls Wiki.open): the view follows, listeners hear it
  h.said()
  Wiki.open("quest", 5092)
  ok(h.viewKey == "wiki" and Hub.where() == "page", "Wiki.open alone: the shown window follows to the wiki view")
  eq(heardNow(), "where", "Wiki.open alone tells \"where\"")
  h.viewKey = "zone"
  Wiki.open("hub")
  Wiki.open("quest", 1)
  eq(h.viewKey, "wiki", "the view follows the history each time it moves")
  h.viewKey, h.isShown = "zone", false
  h.said()
  Wiki.open("quest", 2)
  eq(h.said(), "showView wiki", "the one listener asks host.showView on every page news, the window closed or not")
  eq(heardNow(), "where,where,where", "and listeners hear \"where\" each time")
  Wiki.open("hub")
  eq(h.said(), "showView zone", "page news of kind \"hub\": host.showView(\"zone\")")
  heardNow()
  Wiki.setTab("x")
  Wiki.refresh()
  ok(heardNow() == "" and h.said() == "", "Wiki's \"tab\" and \"refresh\" news are not a move")

  -- a view (all, level, search): Back shows the history's current entry again and does not move the history
  Wiki.reset()
  h.isShown = true
  Hub.go("creature", 9)
  h.viewKey = "table"
  eq(Hub.where(), "view", "another view of the window: where is \"view\"")
  ok(Hub.canBack() == true and Hub.canForward() == false, "on a view Back is lit, Forward is not")
  h.state:openQuest(788)
  ok(h.state.open == true, "(a quest is open at the side)")
  h.said()
  eq(Hub.back(), true, "Back on a view")
  eq(h.said(), "showView wiki", "it is host.showView of the history's current entry: a page, the wiki view")
  ok(h.viewKey == "wiki" and cur() == "creature:9" and histLen() == 2, "the history does not move (the map, the page)")
  eq(h.state.open, true, "State's own back is not used: the quest open at the side stays open")
  Wiki.reset()
  Hub.go("hub")
  h.viewKey = "table"
  h.said()
  ok(Hub.back() == true and h.said() == "showView zone" and cur() == "hub" and histLen() == 1,
    "Back on a view with the map as the current entry: host.showView(\"zone\")")
  Wiki.reset()
  Hub.go("creature", 9)
  eq(Hub.forward(), false, "Forward with nothing ahead")
  -- Forward is not lit on a view even with something ahead
  Hub.go("hub")
  Hub.back()
  ok(cur() == "creature:9" and Hub.canForward() == true, "(the map is ahead in the history)")
  h.viewKey = "table"
  ok(Hub.canForward() == false and Hub.forward() == false and cur() == "creature:9", "on a view Forward is dark and does nothing")
  h.viewKey = "wiki"
  Wiki.reset()
  Hub.go("creature", 9)

  -- out of step: the map shown over a page that is still the current entry (the M key on a page)
  h.viewKey = "zone"
  eq(Hub.where(), "hub", "what the window shows decides where")
  eq(Hub.canBack(), true, "the map over a page: Back is lit")
  heardNow()
  eq(Hub.back(), true, "Back from there")
  ok(h.viewKey == "wiki" and cur() == "creature:9" and histLen() == 1, "returns to the page without stepping past it")
  eq(heardNow(), "where", "and tells \"where\"")

  -- the map, a page from it, Back (the first journey of all): leaving the map puts the map on the history first
  Wiki.reset()
  h.viewKey, h.isShown = "zone", true
  heardNow()
  eq(Hub.go("creature", 11), true, "a page opened from the map")
  local list = Wiki.history()
  ok(#list == 2 and list[1].kind == "hub" and cur() == "creature:11", "the history is the map, then the page")
  eq(heardNow(), "where", "it is still one move: \"where\" once")
  eq(Hub.canBack(), true, "Back is lit on the first page opened from the map")
  ok(Hub.back() == true and cur() == "hub" and h.viewKey == "zone", "and Back returns to the map")
  ok(Hub.canBack() == false and Hub.canForward() == true, "on the map again: nothing behind, the page ahead")
  Hub.go("creature", 12)
  eq(histLen(), 2, "a page from the map when the map IS the current entry: no second map entry")
  Hub.go("creature", 13)
  eq(histLen(), 3, "a page from a page: no map entry between them")
  -- the window put back on the map over a page (M closes, M opens fresh): the next page from the map remembers the map
  h.viewKey = "zone"
  Hub.go("creature", 14)
  list = Wiki.history()
  ok(#list == 5 and list[4].kind == "hub" and list[5].id == 14, "the map over a page, then a row: the map goes on the history before the page")
  ok(Hub.back() == true and h.viewKey == "zone" and cur() == "hub", "Back from that page is the map")
  -- a closed window: a page opened into it (a link, a slash word) is not "from the map"
  Wiki.reset()
  h.viewKey, h.isShown = "zone", false
  Hub.go("creature", 15)
  eq(histLen(), 1, "a page opened into a closed window: no map entry before it")

  -- the window refuses the view (the wiki view not registered: every stub's day): Hub.go answers false
  Wiki.reset()
  h.viewKey, h.isShown = "zone", true
  h.views.wiki = nil
  heardNow()
  h.said()
  eq(Hub.go("creature", 16), false, "Hub.go answers false when the window refused the view")
  ok(h.viewKey == "zone" and h.said() == "showView wiki", "the window stays where it was and is not asked to show")
  ok(cur() == "creature:16" and Hub.log.last:find("did not show it", 1, true) ~= nil, "the history has moved all the same, and Hub.log.last says the window did not show it (" .. Hub.log.last .. ")")
  eq(heardNow(), "where", "listeners are told (Back is lit now)")
  ok(Hub.canBack() == true and Hub.back() == false and heardNow() == "", "Back from there: the window refuses again, false, nobody told")
  h.views.wiki = true
  eq(Hub.back(), true, "the view there again: Back shows the page")
  -- a host function that raises is caught, and the caller is answered false
  local caughtBefore = #caughtLog
  h.showView = function() error("the window broke") end
  ok(Hub.go("creature", 17) == false and #caughtLog == caughtBefore + 1 and caughtLog[#caughtLog]:find("the window broke", 1, true) ~= nil,
    "a host call that raises is caught (NS.caught) and Hub.go answers false")
  h.openZone = function() error("the window broke") end
  local shown, said = Hub.showOnMap({ zone = "m1422", label = "Sorrow Hill" })
  ok(shown == false and said == "no map of ours for Sorrow Hill" and #caughtLog == caughtBefore + 2, "Show on map with a host that raises: caught, false and the words")
  for i = #caughtLog, caughtBefore + 1, -1 do caughtLog[i] = nil end

  -- no window to ask at all: the history alone says where
  Hub.host(false)
  Wiki.reset()
  Wiki.open("creature", 9)
  eq(Hub.where(), "page", "without a host the history says where: a page")
  Wiki.open("hub")
  eq(Hub.where(), "hub", "without a host the history says where: the map")
  ok(Hub.go("creature", 3) == false and cur() == "creature:3", "Hub.go with no window to show: the history moves, the answer is false")
  heardNow()
end

---------------------------------------------------------------------------------------------------------------
-- The window's slots told to repaint: host.dirty(slot) on the hub's own news, after the listeners
---------------------------------------------------------------------------------------------------------------
do
  eq(table.concat(Hub.DIRTY.where, ",") .. "|" .. table.concat(Hub.DIRTY.pick, ",") .. "|" .. table.concat(Hub.DIRTY.tab, ","),
    "bar,side|shelf,side,mapTools|shelf", "Hub.DIRTY: where, pick, tab")
  Wiki.reset()
  Hub.set(false)
  Hub.reset()
  local h = standIn()
  Hub.host(h)
  h.dirt()
  local order = {}
  Hub.listen(function(why) order[#order + 1] = why .. ":" .. #h.dirtied end)
  Hub.set(true)
  eq(h.dirt(), "bar,side", "Hub.set(true): dirty bar, side")
  eq(order[#order], "where:0", "the listeners are told first, then the window's slots")
  Hub.set(true)
  eq(h.dirt(), "bar,side", "Hub.set(true) again: the same, once")
  local row = { id = 1853, kind = "creature" }
  Hub.select(row)
  eq(h.dirt(), "shelf,side,mapTools", "Hub.select(row): dirty shelf, side, mapTools")
  Hub.select(nil)
  eq(h.dirt(), "shelf,side,mapTools", "Hub.select(nil): the same")
  Hub.setTab("mob")
  eq(h.dirt(), "shelf", "Hub.setTab: dirty shelf")
  Hub.setTab("mob")
  eq(h.dirt(), "", "the same tab again: nothing")
  h.isShown = true
  Hub.go("creature", 1)
  -- S11: the window shown switched its view (map -> page): it painted every part with that news, so nothing is
  -- marked again (the real window painted the bar twice in one frame before)
  eq(h.dirt(), "", "a page move that switched the shown window's view: no slot marked again (the window painted)")
  ok(Hub.followPainted == true, "Hub.followPainted says so")
  Wiki.open("creature", 2)
  eq(h.dirt(), "bar,side", "a link's own Wiki.open: dirty bar, side, once")
  Hub.back()
  eq(h.dirt(), "bar,side", "Back: dirty bar, side")
  Hub.forward()
  eq(h.dirt(), "bar,side", "Forward: dirty bar, side")
  Hub.forward()
  eq(h.dirt(), "", "a move that did not happen: nothing")
  Hub.set(false)
  eq(h.dirt(), "bar,side", "Hub.set(false): dirty bar, side (the window re-applies its old layout)")
  ok(Hub.where() == "hub" and h.viewKey == "zone" and h.isShown == true,
    "Hub.set(false) on a page, the window shown: it goes to its map and stays open (review of S07, MF1)")
  h.viewKey = "wiki"
  Wiki.open("creature", 3)
  eq(h.dirt(), "", "the hub off: Wiki's news dirties nothing")
  -- a dirty that raises is caught, the others are still called; a host with no dirty raises nothing
  Hub.set(true)
  h.dirt()
  local caughtBefore = #caughtLog
  h.dirty = function(key) h.dirtied[#h.dirtied + 1] = key if key == "shelf" then error("the shelf broke") end end
  Hub.select(row)
  ok(h.dirt() == "shelf,side,mapTools" and #caughtLog == caughtBefore + 1, "a dirty that raises is caught and the other slots are still told")
  caughtLog[#caughtLog] = nil
  h.dirty = nil
  ok(pcall(Hub.select, nil) and pcall(Hub.setTab, "npc") and pcall(Hub.set, false), "a host without dirty: nothing raises")
  Hub.host(false)
  ok(pcall(Hub.select, row) and pcall(Hub.set, true) and pcall(Hub.set, false), "no host at all: nothing raises")

  -- the switch both ways (review of S07, MF1, MF2): the window shown or closed, on a page or on its map
  Hub.host(h)
  local hidOld = 0
  local realComp = NS.Compendium
  NS.Compendium = { hideOld = function() hidOld = hidOld + 1 return true end }
  Hub.set(false)
  hidOld = 0
  Hub.set(true)
  eq(hidOld, 1, "Hub.set(true) puts the old Compendium frame away (Comp.hideOld, once)")
  NS.Compendium = { hideOld = function() error("the old frame broke") end }
  local cb = #caughtLog
  ok(pcall(Hub.set, true) and #caughtLog == cb + 1, "a hideOld that raises is caught")
  caughtLog[#caughtLog] = nil
  NS.Compendium = realComp
  h.viewKey, h.isShown = "wiki", false
  h.calls = {}
  Hub.set(false)
  ok(h.viewKey == "wiki" and h.isShown == false and h.said() == "", "Hub.set(false), the window closed on a page: nothing called, nothing opened")
  Hub.set(true)
  h.viewKey, h.isShown = "zone", true
  Hub.set(false)
  ok(h.viewKey == "zone" and h.isShown == true and h.said() == "", "Hub.set(false) on the map: nothing called")
  Hub.set(true)
  h.viewKey, h.isShown = "zone", false
  Hub.set(false)
  ok(h.viewKey == "zone" and h.isShown == false and h.said() == "", "Hub.set(false), the window closed on the map: nothing called")
  Hub.set(true)
  h.viewKey, h.isShown = "wiki", true
  Hub.set(false)
  eq(h.said(), "showView zone", "Hub.set(false) on a shown page: one showView, the map")
  h.viewKey = "zone"
  Hub.set(true)
  ok(h.viewKey == "zone" and h.said() == "", "Hub.set(true) moves no view")
  Hub.set(false)
  Hub.host(false)
  h.dirty = nil
  h.dirtied = {}

  -- a listener that moves the hub from inside its news: told after the round, and it ends
  Wiki.reset()
  Hub.reset()
  h = standIn()
  h.isShown = true
  Hub.host(h)
  Hub.set(true)
  heardNow()
  local bounced = 0
  local bounce = true
  Hub.listen(function(why)
    if bounce and why == "where" and Hub.where() == "page" then bounced = bounced + 1 Hub.go("hub") end
  end)
  Hub.go("creature", 21)
  ok(bounced == 1 and Hub.where() == "hub" and cur() == "hub", "a listener that sends every page back to the map: it runs once and the hub ends on the map")
  eq(heardNow(), "where,where", "its move is told too, after the first round")
  bounce = false
  local spins = 0
  local spin = true
  Hub.listen(function(why) if spin and why == "tab" then spins = spins + 1 Hub.setTab("t" .. spins) end end)
  caughtBefore = #caughtLog
  local ran = pcall(Hub.setTab, "start")
  ok(ran and spins == Hub.TELL_ROUNDS and #caughtLog == caughtBefore + 1, "a listener that never stops moving the hub is stopped after " .. Hub.TELL_ROUNDS .. " rounds (" .. spins .. "), and it is said once")
  caughtLog[#caughtLog] = nil
  spin = false
  Hub.setTab("item")
  eq(heardNow():match("tab$"), "tab", "the news works again after that")
  Hub.reset()
  Hub.host(false)
  Hub.set(false)
  heardNow()
end

---------------------------------------------------------------------------------------------------------------
-- The hub off: nothing of the one window happens
---------------------------------------------------------------------------------------------------------------
do
  Wiki.reset()
  Hub.set(false)
  local h = standIn()
  Hub.host(h)
  heardNow()
  eq(Hub.go("hub"), true, "the hub off: Hub.go(\"hub\") shows Candle's window on its map")
  ok(h.viewKey == "zone" and h.isShown == true, "the window is shown on the zone view (" .. h.said() .. ")")
  eq(cur(), "nothing", "and the map is NOT put on the Compendium's history")
  local opened = {}
  NS.Compendium = { open = function(kind, id, variant, tab) opened[#opened + 1] = kind .. ":" .. tostring(id) .. ":" .. tostring(tab) return true end }
  h.said()
  eq(Hub.go("creature", 1853, nil, "drops"), true, "the hub off: Hub.go to a page")
  eq(table.concat(opened, ","), "creature:1853:drops", "is the Compendium's own open, as today")
  eq(h.said(), "", "and Candle's window is left alone")
  NS.Compendium = { open = function(kind, id) return NS.Hub.go(kind, id) end }       -- a facade wired back by mistake
  ok(Hub.go("creature", 7) == true and cur() == "creature:7", "a Compendium that calls back does not loop: Wiki.open in the end")
  NS.Compendium = nil
  ok(Hub.go("creature", 8) == true and cur() == "creature:8", "no Compendium: Wiki.open")
  h.said()
  heardNow()
  Wiki.open("creature", 9)
  ok(h.said() == "" and heardNow() == "", "the hub off: the one listener is not active (no view switched, nobody told)")
  ok(Hub.canBack() == true and Hub.back() == true and cur() == "creature:8", "the hub off: Back is Wiki's back")
  ok(Hub.canForward() == true and Hub.forward() == true and cur() == "creature:9", "the hub off: Forward is Wiki's forward")
  eq(h.said(), "", "and no view of Candle's window is switched")
  -- the hub off and the window refuses its map (or there is no window): Hub.go("hub") answers false
  h.views.zone = nil
  heardNow()
  ok(Hub.go("hub") == false and Hub.log.last == "go hub: the window did not show its map" and h.said() == "showView zone",
    "the hub off: Hub.go(\"hub\") answers false when the window refused its map, and is not asked to show (" .. Hub.log.last .. ")")
  eq(heardNow(), "", "and nobody is told")
  Hub.host(false)
  eq(Hub.go("hub"), false, "the hub off, no window at all: Hub.go(\"hub\") answers false")
  heardNow()
end

---------------------------------------------------------------------------------------------------------------
-- "Show on map", the hub off and on
---------------------------------------------------------------------------------------------------------------
do
  -- the contract's spec (the plan's review, MF1): the zone KEY is required; the caller resolved it
  local spec = { zone = "m1422", map = 1422, x = 45.5, y = 60.1, floor = nil, label = "Sorrow Hill" }
  -- off, through the host
  Wiki.reset()
  Hub.set(false)
  local h = standIn()
  Hub.host(h)
  local done, why = Hub.showOnMap(spec)
  ok(done == true and why == nil, "the hub off: Show on map answers true")
  eq(h.said(), "openZone m1422", "it is the window's openZone alone")
  ok(h.zone == "m1422" and type(h.at) == "table" and h.at.x == 45.5 and h.at.y == 60.1 and h.at.map == 1422 and h.at[1] == nil,
    "host.openZone(spec.zone, { x = spec.x, y = spec.y, map = spec.map })")
  eq(cur(), "nothing", "the hub off: nothing goes on the history")
  -- off, before the window hands a host in (wave 0): the same call on NS.Window
  Hub.host(false)
  local asked = {}
  NS.Window = { openZone = function(key, at) asked[#asked + 1] = key .. " " .. tostring(at and at.x) .. " " .. tostring(at and at.map) return true end }
  ok(Hub.showOnMap(spec) == true and asked[1] == "m1422 45.5 1422", "no host yet: NS.Window.openZone is called (" .. tostring(asked[1]) .. ")")
  NS.Window = { openZone = function() return false end }
  done, why = Hub.showOnMap(spec)
  ok(done == false and why == "no map of ours for Sorrow Hill", "a window that refuses the zone: false, \"no map of ours for <label>\" (" .. tostring(why) .. ")")
  NS.Window = { openZone = function() return nil end }
  ok(Hub.showOnMap(spec) == false, "only true from the window is ok")
  NS.Window = nil
  done, why = Hub.showOnMap(spec)
  ok(done == false and why == "no map of ours for Sorrow Hill" and Hub.log.last == "show on map: no window",
    "no window at all: false, the same words; Hub.log.last says why (" .. tostring(Hub.log.last) .. ")")

  -- on
  Hub.set(true)
  h = standIn()
  Hub.host(h)
  Hub.go("creature", 1853)
  h.said()
  heardNow()
  done, why = Hub.showOnMap(spec)
  ok(done == true, "the hub on: Show on map answers true (" .. tostring(why) .. ")")
  ok(h.said():find("^openZone m1422") ~= nil, "openZone first")
  ok(cur() == "hub" and h.viewKey == "zone" and Hub.where() == "hub", "then the map is the history's entry")
  eq(Hub.back(), true, "Back from the map")
  ok(cur() == "creature:1853" and h.viewKey == "wiki", "returns to the page Show on map was pressed on")
  Hub.showOnMap(spec)
  Hub.showOnMap({ zone = "m1420" })
  ok(h.zone == "m1420" and type(h.at) == "table" and h.at.x == nil and h.at.y == nil and h.at.map == nil,
    "a zone key alone: that zone, no place")
  eq(histLen(), 2, "the map is ONE entry whatever zone it shows")
  -- the zone key is required: Hub looks nothing up (the caller did: local id, key = WikiMap.resolve(spec))
  local looked = 0
  NS.WikiMap = { resolve = function() looked = looked + 1 return 1420, "m1420" end }
  Wiki.reset()
  Hub.go("creature", 5)
  h.said()
  done, why = Hub.showOnMap({ map = 1420, x = 10, y = 20, label = "Brill" })
  ok(done == false and why == "no map of ours for Brill" and looked == 0 and h.said() == "",
    "no zone key: false, \"no map of ours for Brill\"; nothing looked up, the window not asked")
  NS.WikiMap = nil
  done, why = Hub.showOnMap({ zone = "m9999", x = 1, y = 1, label = "Deadwind Pass" })
  ok(done == false and why == "no map of ours for Deadwind Pass", "a zone the window has no record of: false and why (" .. tostring(why) .. ")")
  ok(cur() == "creature:5" and h.viewKey == "wiki", "and the history and the view do not move")
  done, why = Hub.showOnMap({ zone = "m9999", name = "Deadwind Pass" })
  eq(why, "no map of ours for Deadwind Pass", "no label: the zone's own name when the caller hands one in")
  done, why = Hub.showOnMap({ zone = "m9999" })
  eq(why, "no map of ours for m9999", "no label and no name: the zone key")
  done, why = Hub.showOnMap(nil)
  ok(done == false and why == "no map of ours for that place", "no spec: false, \"no map of ours for that place\"")
  done, why = Hub.showOnMap({})
  ok(done == false and why == "no map of ours for that place", "an empty spec: the same")
  Hub.host(false)
  Hub.set(false)
  heardNow()
end

---------------------------------------------------------------------------------------------------------------
-- The wiki view registers late (the plan's review, MF2): never at load, only once the hub is on
---------------------------------------------------------------------------------------------------------------
do
  Wiki.reset()
  Hub.set(false)
  local asked, answer = 0, false
  NS.WikiView = { register = function() asked = asked + 1 return answer end }
  local h = standIn()
  Hub.host(h)
  Hub.set(false)
  ok(Hub.start() == false and asked == 0, "the hub off: nobody asks the wiki view to register (Hub.set(false), Hub.start())")
  Hub.go("creature", 1)
  Wiki.open("creature", 2)
  eq(asked, 0, "the hub off: not on a move either")
  Hub.set(true)
  eq(asked, 1, "Hub.set(true) asks NS.WikiView.register()")
  Hub.start()
  eq(asked, 2, "Hub.start() with the hub on asks it (it answered false so far)")
  Hub.go("hub")
  eq(asked, 2, "showing the map does not ask")
  Hub.go("creature", 3)
  eq(asked, 3, "showing a page asks it first (a setting switched on behind Hub.set's back)")
  answer = true
  ok(Hub.start() == true and asked == 4, "once it answers true")
  Hub.set(true)
  Hub.start()
  Hub.go("creature", 4)
  eq(asked, 4, "it is not asked again")
  NS.WikiView = nil
  Hub.host(false)
  Hub.set(false)
  heardNow()

  -- what Hub.lua registers when it loads (a second copy, in a namespace of its own that writes everything down):
  -- one page kind, one listener on Wiki's news, ONE starter (Core's NS.onStart list), and no game event
  local realNS = KoboldsCandleNS
  local starters, events, kinds, listens, askedView = {}, {}, {}, 0, 0
  local fakeSaved = {}
  KoboldsCandleNS = {
    onStart = function(fn) starters[#starters + 1] = fn end,
    on = function(event) events[#events + 1] = tostring(event) end,
    settings = function() return fakeSaved end,
    Wiki = { register = function(kind) kinds[#kinds + 1] = kind end, listen = function() listens = listens + 1 end },
    WikiView = { register = function() askedView = askedView + 1 return true end },
  }
  local okL, errL = load("Hub.lua")
  local H2 = KoboldsCandleNS.Hub
  KoboldsCandleNS = realNS
  ok(okL and type(H2) == "table" and H2 ~= Hub, "Hub.lua loads a second time in a namespace of its own: " .. tostring(errL))
  ok(#starters == 1 and type(starters[1]) == "function", "it hands Core's starter list ONE function (" .. #starters .. ")")
  eq(#events, 0, "it asks for no game event (" .. table.concat(events, ",") .. ")")
  ok(#kinds == 1 and kinds[1] == "hub" and listens == 1, "it registers one page kind, \"hub\", and one listener on Wiki's news")
  if #starters == 1 then
    starters[1]()
    eq(askedView, 0, "the starter with the hub off: the wiki view is not asked to register")
    fakeSaved.hub = true
    starters[1]()
    eq(askedView, 1, "the starter with the hub on from the last session: the wiki view registers")
  end
end

---------------------------------------------------------------------------------------------------------------
-- What the player picked on the shelf; the chosen tab; the listeners
---------------------------------------------------------------------------------------------------------------
do
  eq(Hub.selected(), nil, "nothing is picked at first")
  local row = { id = 1853, kind = "creature", link = { kind = "creature", id = 1853 } }
  Hub.select(row)
  eq(Hub.selected(), row, "Hub.select(row) keeps the row")
  eq(heardNow(), "pick", "and tells \"pick\"")
  Hub.select(nil)
  eq(Hub.selected(), nil, "Hub.select(nil) clears it")
  eq(heardNow(), "pick", "and tells \"pick\"")
  eq(Hub.tab(), "take", "the shelf's first tab is \"take\"")
  eq(Hub.setTab("mob"), true, "Hub.setTab")
  ok(Hub.tab() == "mob" and heardNow() == "tab", "keeps the tab and tells \"tab\"")
  Hub.setTab("mob")
  eq(heardNow(), "", "the same tab again tells nobody")
  ok(Hub.setTab(5) == false and Hub.setTab("") == false and Hub.tab() == "mob", "a tab key is a string")
  Hub.select(row)
  Hub.reset()
  ok(Hub.selected() == nil and Hub.tab() == "take", "Hub.reset forgets the pick and the tab")
  heardNow()
  local before = #caughtLog
  local failedOnce = false
  Hub.listen(function() if not failedOnce then failedOnce = true error("a listener that fails") end end)
  local late = 0
  Hub.listen(function() late = late + 1 end)
  Hub.select(row)
  ok(late == 1 and heardNow() == "pick" and #caughtLog == before + 1, "a failing listener is caught and the others still hear")
  Hub.select(nil)
  heardNow()
end

---------------------------------------------------------------------------------------------------------------
-- The stubs: each file sets its table and its contract's names; while it is a stub it answers the empty value
---------------------------------------------------------------------------------------------------------------
local LOGIC = { "HubBarData", "HubShelfData", "HubZoneJob", "HubCardsData" }
local DRAWING = { "HubBar", "HubShelf", "HubCards", "HubMapTools", "HubPicks", "HubSuggest", "HubSidePage", "WikiView" }
do
  for _, m in ipairs(LOGIC) do
    local okL, errL = load(m .. ".lua")
    ok(okL and type(NS[m]) == "table", m .. ".lua loads with no frame and no client: " .. tostring(errL))
  end
  local function has(m, names)
    local T = NS[m]
    for _, n in ipairs(names) do ok(type(T) == "table" and type(T[n]) == "function", "NS." .. m .. "." .. n .. " is a function") end
  end
  has("HubBarData", { "model", "menu" })
  has("HubShelfData", { "model", "step", "forget" })
  has("HubZoneJob", { "start" })
  has("HubCardsData", { "model", "setChip", "fold", "foldGroup", "foldAll" })
  has("HubShelfData", { "columns" })
  eq(table.concat(NS.HubShelfData.TABS or {}, ","), "take,have,mob,npc,item,gath,prof,place", "HubShelfData.TABS: the eight tabs in their order")

  local st = State.new({})
  st:start("m1422")
  if NS.HubBarData.STUB then
    local m = NS.HubBarData.model(nil)
    ok(type(m) == "table" and (m.where == "hub" or m.where == "page" or m.where == "view") and type(m.canBack) == "boolean"
      and type(m.canForward) == "boolean" and type(m.crumbs) == "table" and #m.crumbs == 0 and m.about == nil and m.map == nil
      and m.hint == "Search for anything: a creature, an item, a quest, a place", "the bar's stub model: no crumbs, the hint")
    local menu = NS.HubBarData.menu({ text = "Eastern Kingdoms", menu = "continents" })
    ok(type(menu) == "table" and #menu == 0, "the bar's stub menu is empty")
  end
  if NS.HubShelfData.STUB then
    local m = NS.HubShelfData.model(st, {}, "mob")
    ok(type(m) == "table" and m.zone == "m1422" and m.map == 1422 and m.tab == "mob", "the shelf's stub model: the zone, its map, the tab asked for")
    ok(type(m.tabs) == "table" and #m.tabs == 8, "the shelf's stub model: eight tabs")
    local labels, allOff = {}, true
    for i, t in ipairs(m.tabs or {}) do
      labels[i] = tostring(t.label)
      if t.key ~= NS.HubShelfData.TABS[i] or t.n ~= nil or t.ready ~= false then allOff = false end
    end
    eq(table.concat(labels, "|"), "You can take|Quests you have|Monsters|NPCs|Items|Gathering|Professions|Places", "the tabs' labels")
    ok(allOff, "the stub's tabs: the contract's keys, no count, none ready")
    ok(type(m.columns) == "table" and type(m.rows) == "table" and #m.rows == 0 and m.ready == false
      and type(m.wait) == "string" and type(m.empty) == "string" and m.note == nil and m.showing == nil,
      "the stub's list: no rows, not ready, a wait line, an empty line, no note, nothing \"showing\"")
    -- the columns' keys, in order (the plan's review, MF6)
    local WANT = {
      take = "mark,name,chain,level,from,where,xp,money", have = "mark,name,chain,level,needs,next,xp,money",
      item = "name,type,source,sell", gath = "name,type,needs,where", prof = "prof,what,name,level,owned,from",
      place = "name,type,what",
    }
    local KINDS = { text = true, number = true, money = true, link = true, icon = true, chip = true }
    -- the kind of each column, by its key (notes/hub.md 3.3.4): what is not named here is "text"
    local KIND_OF = { mark = "icon", name = "link", chain = "chip", level = "number", xp = "number", money = "money", sell = "money" }
    for _, tab in ipairs({ "take", "have", "item", "gath", "prof", "place" }) do
      local keys, shaped = {}, true
      for i, c in ipairs(NS.HubShelfData.model(st, {}, tab).columns) do
        keys[i] = tostring(c.key)
        if type(c.title) ~= "string" or not KINDS[c.kind] or c.sortable ~= false or not (c.width or (c.min and c.flex)) then shaped = false end
        if c.kind ~= (KIND_OF[c.key] or "text") then shaped = false keys[i] = keys[i] .. "(" .. tostring(c.kind) .. ")" end
      end
      eq(table.concat(keys, ","), WANT[tab], "the \"" .. tab .. "\" tab's column keys, in order")
      ok(shaped, "the \"" .. tab .. "\" tab's columns are WikiList columns: a title, the contract's kind, a width or min and flex, sortable = false")
    end
    for tab, want in pairs(WANT) do
      eq(table.concat(NS.HubShelfData.KEYS[tab] or {}, ","), want, "HubShelfData.KEYS." .. tab)
    end
    eq(table.concat(NS.HubShelfData.KEYS.boss or {}, ","), "name,where,quests", "HubShelfData.KEYS.boss (S26's tab)")
    local cols = NS.HubShelfData.model(st, {}, "take").columns
    ok(cols[7].kind == "number" and cols[8].kind == "money", "xp is a number, money is money (copper)")
    eq(#NS.HubShelfData.model(st, {}, "mob").columns, 0, "mob without WikiPlace.lua loaded: no columns")
    local creatures, people = { { key = "name" } }, { { key = "name" }, { key = "does" } }
    NS.WikiPlace = { CREATURE_COLUMNS = creatures, PEOPLE_COLUMNS = people }
    ok(NS.HubShelfData.model(st, {}, "mob").columns == creatures and NS.HubShelfData.model(st, {}, "npc").columns == people,
      "mob and npc: WikiPlace's own column lists, as they are")
    NS.WikiPlace = nil
    eq(NS.HubShelfData.model(st, {}, "nope").tab, "take", "a tab nobody has falls back to \"take\"")
    eq(NS.HubShelfData.model(nil, nil, nil).zone, nil, "no state: no zone, nothing raised")
    eq(NS.HubShelfData.step(), false, "the stub's step: nothing waits")
    ok(pcall(NS.HubShelfData.forget, "m1422"), "the stub's forget raises nothing")
  end
  if NS.HubZoneJob.STUB then
    local job = NS.HubZoneJob.start(1422)
    ok(type(job) == "table" and job.ready == false and job.done == 0 and job.total == 0 and type(job.items) == "table"
      and #job.items == 0 and type(job.profs) == "table" and #job.profs == 0, "the zone job's stub: not ready, nothing done, no items, no profession lines")
    ok(type(job.step) == "function" and job.step() == false and type(job.cancel) == "function" and pcall(job.cancel),
      "the zone job's stub: step() answers false, cancel() raises nothing")
  end
  if NS.HubCardsData.STUB then
    local m = NS.HubCardsData.model(st, {})
    ok(type(m) == "table" and m.title == "Your quests" and m.held == 0 and m.cap == 0 and m.chip == "all" and m.allFolded == false
      and type(m.groups) == "table" and #m.groups == 0, "the cards' stub model: Your quests, nothing held, no groups")
    ok(type(m.empty) == "string" and m.empty ~= "", "the cards' model carries an empty line, as every model does")
    eq(NS.HubCardsData.foldGroup("else", true), false, "the cards' stub foldGroup keeps nothing and answers false")
    local keys = {}
    for i, c in ipairs(m.chips or {}) do keys[i] = tostring(c.key) .. "=" .. tostring(c.label) .. "=" .. tostring(c.n) end
    eq(table.concat(keys, ","), "all=All=0,done=Done=0,todo=To do=0", "the cards' stub chips")
    ok(pcall(NS.HubCardsData.setChip, "done") and pcall(NS.HubCardsData.fold, 5092, true) and pcall(NS.HubCardsData.foldAll, true),
      "the cards' stub setChip, fold and foldAll raise nothing")
  end
  eq(#undefined, 0, "Hub.lua and the four logic stubs read no global nobody defined (" .. table.concat(undefined, ", ") .. ")")
end
setmetatable(_G, nil)

do
  -- the drawing stubs are tables alone: they load with no client, register no slot and no view
  local before = Hub.slots()
  local viewsAsked = 0
  NS.Window = setmetatable({}, { __index = function(_, k) viewsAsked = viewsAsked + 1 return nil end })
  for _, m in ipairs(DRAWING) do
    local okL, errL = load(m .. ".lua")
    ok(okL and type(NS[m]) == "table", m .. ".lua loads: " .. tostring(errL))
  end
  ok(type(NS.WikiView.register) == "function", "NS.WikiView.register is a function (Hub.lua asks it once the hub is on)")
  local registered = NS.WikiView.STUB and NS.WikiView.register()
  NS.Window = nil
  if NS.WikiView.STUB then
    ok(NS.WikiView.page == nil and type(NS.WikiView.view) == "table" and next(NS.WikiView.view) == nil, "the wiki view's stub: no page, an empty view")
    ok(registered == false and NS.WikiView.registered == false, "the wiki view's stub: register() registers nothing and answers false")
  else
    ok(type(NS.WikiView.view) == "table", "NS.WikiView.view is a table")
  end
  local stubs, after, sameSlots = 0, Hub.slots(), true
  for _, m in ipairs(DRAWING) do if NS[m].STUB then stubs = stubs + 1 end end
  for _, k in ipairs(Hub.SLOTS) do if after[k] ~= before[k] then sameSlots = false end end
  if stubs == #DRAWING then
    ok(sameSlots and viewsAsked == 0, "eight drawing stubs: no slot registered, the window not touched")
  end
  -- no logic file names a game call (read as text: comments and all)
  for _, m in ipairs({ "Hub", "HubBarData", "HubShelfData", "HubZoneJob", "HubCardsData" }) do
    local f = io.open(dir .. "/" .. m .. ".lua", "r")
    local text = f and f:read("*a") or ""
    if f then f:close() end
    local found = {}
    for _, word in ipairs({ "CreateFrame", "UIParent", "_G", "GameTooltip", "C_Timer", "C_Map", "SetScript", "WorldMapFrame", "NS%.Game" }) do
      if text:find("%f[%w_]" .. word .. "%f[^%w_]") then found[#found + 1] = word end
    end
    ok(#text > 0 and #found == 0, m .. ".lua names no game call (" .. table.concat(found, ", ") .. ")")
  end
end

---------------------------------------------------------------------------------------------------------------
-- The hub's colour tokens (Skin.lua): the roles of hub-a-spec.md part 15, the base palette
---------------------------------------------------------------------------------------------------------------
do
  local f = io.open(dir .. "/Skin.lua", "r")
  local text = f and f:read("*a") or ""
  if f then f:close() end
  local function hexOf(name) return text:match("Skin%.C%." .. name .. " = hex%(\"(%x%x%x%x%x%x)\"%)") end
  local function aliasOf(name) return text:match("Skin%.C%." .. name .. " = Skin%.C%.(%w+)") end
  local want = { hubYellow = "ffd83a", hubOrange = "ff7a3c", hubBlue = "5aa8ff", hubGreen = "58c86a", hubRed = "e0584d",
    hubPurple = "b678ff", hubXp = "c9a6ff", hubQ1 = "9d9d9d", hubQ2 = "ffffff", hubShade = "14100d", hubAccent = "f2c14e",
    hubOnAccent = "000000", hubChip = "1b1612", hubZebra = "ffffff", hubCard = "18130f", hubTrack = "000000",
    hubLegend = "0f0c09", hubLegendText = "e3d6b3" }
  for name, hex in pairs(want) do eq(hexOf(name), hex, "Skin.C." .. name) end
  local same = { hubWin = "wkWin", hubBar = "wkBar", hubPanel = "wkPanel", hubPanel2 = "wkPanel2", hubLine = "wkLine",
    hubLine2 = "wkLine2", hubGold = "wkGold", hubTitle = "wkTitle", hubText = "wkText", hubDim = "wkDim", hubFaint = "wkFaint",
    hubFrame = "wkFrame", hubWell = "wkWell" }
  for name, wk in pairs(same) do eq(aliasOf(name), wk, "Skin.C." .. name .. " is the Compendium frame's own token") end
  local alpha = text:match("Skin%.HUB_ALPHA = (%b{})") or ""
  for name, a in pairs({ hubShade = "0.72", hubZebra = "0.03", hubCard = "0.93", hubTrack = "0.35", hubLegend = "0.84" }) do
    eq(alpha:match(name .. " = ([%d.]+)"), a, "Skin.HUB_ALPHA." .. name)
  end
end

---------------------------------------------------------------------------------------------------------------
-- The loader of the hub's scene files (tests/lua/picture_scenes.lua, Scenes.loadHub)
---------------------------------------------------------------------------------------------------------------
do
  local ran, Scenes = pcall(dofile, here .. "picture_scenes.lua")
  ok(ran and type(Scenes) == "table" and type(Scenes.loadHub) == "function", "picture_scenes.lua loads and has Scenes.loadHub: " .. tostring(Scenes))
  if ran and type(Scenes) == "table" and type(Scenes.loadHub) == "function" then
    for _, n in ipairs({ "openWindow", "wholeBoot", "wikiBox", "openCompendium", "realPage", "boot", "add" }) do
      ok(type(Scenes[n]) == "function", "Scenes." .. n .. " is there for a hub scene file")
    end
    ok(type(Scenes.hubBox) == "function", "Scenes.hubBox is there for a hub scene file")
    -- Scenes.hubBox: a box where the part sits in the mock-up's picture (a frame that writes its calls down)
    if type(Scenes.hubBox) == "function" then
      local calls = {}
      local parent = {}
      local function fake()
        return setmetatable({}, { __index = function(_, method)
          return function(_, ...) calls[#calls + 1] = { method, ... } end
        end })
      end
      local painted = {}
      local skin = { C = { hubWin = { "the hub's ground" } }, rect = function(box, colour, layer) painted[#painted + 1] = { box, colour, layer } return fake() end }
      rawset(_G, "CreateFrame", function(kind, name, par) calls[#calls + 1] = { "CreateFrame", kind, name, par } return fake() end)
      rawset(_G, "UIParent", parent)
      local okB, box, r = pcall(Scenes.hubBox, { Skin = skin, Hub = Hub }, "map", "KoboldsCandleTestBox")
      local okBad = pcall(Scenes.hubBox, { Skin = skin, Hub = Hub }, "nonsense")
      rawset(_G, "CreateFrame", nil)
      rawset(_G, "UIParent", nil)
      local wantR = Hub.rects(Hub.SIZE.w, Hub.SIZE.h).map       -- 738 x 492 at 1, 39 (the layout checks above)
      ok(okB and type(r) == "table" and r.w == wantR.w and r.h == wantR.h and r.w == 738 and r.h == 492,
        "Scenes.hubBox(NS, \"map\") answers the box and the map's rectangle: " .. tostring(box))
      local size, point, made
      for _, c in ipairs(calls) do
        if c[1] == "SetSize" then size = c elseif c[1] == "SetPoint" then point = point or c elseif c[1] == "CreateFrame" then made = made or c end
      end
      ok(made and made[2] == "Frame" and made[3] == "KoboldsCandleTestBox" and made[4] == parent, "the box is a frame of the screen, with the name asked for")
      ok(size and size[2] == 738 and size[3] == 492, "the box has the part's size")
      ok(point and point[2] == "TOPLEFT" and point[3] == parent and point[4] == "TOPLEFT" and point[5] == 81 and point[6] == -99,
        "the box sits where the map sits in the 1200 x 740 window at 80, 60: 81, 99 (" .. tostring(point and point[5]) .. ", " .. tostring(point and point[6]) .. ")")
      ok(painted[1] and painted[1][1] == box and painted[1][2] == skin.C.hubWin, "it is painted with the hub's ground colour")
      eq(okBad, false, "a part nobody knows raises")
    end
    ok(type(Scenes.HUB_SCREEN) == "table" and Scenes.HUB_SCREEN.w == 1360 and Scenes.HUB_SCREEN.h == 880 and Scenes.HUB_SCREEN.scale == 1,
      "Scenes.HUB_SCREEN: the mock-up picture's size, 1360 x 880 at scale 1")
    ok(Scenes.HUB_AT.x == 80 and Scenes.HUB_AT.y == 60, "Scenes.HUB_AT: the window's place in the mock-up picture, 80, 60")
    eq(table.concat(Scenes.HUB_FILES, ","), "bar,cards,dungeon,mapclick,maptools,marksmenu,picks,quest,seam,shelf,showonmap,sidepage,suggest,whole,wiki",
      "Scenes.HUB_FILES: the plan's fifteen keys")
    -- the real folder: every hub scene file that exists loaded; NONE is broken; no scene name is listed twice
    local firstErr = Scenes.hubErrors[1]
    eq(#Scenes.hubErrors, 0, "no hub scene file of the real folder is broken (" .. tostring(firstErr and (firstErr.file .. ": " .. firstErr.err)) .. ")")
    local picked = {}
    for _, n in ipairs(Scenes.hubFiles) do picked[n] = true end
    for _, key in ipairs(Scenes.HUB_FILES) do
      local name = "hub_" .. key .. "_scenes.lua"
      local h = io.open(here .. name, "r")
      if h then h:close() ok(picked[name] == true, name .. " exists and was loaded") end
    end
    local seenName, twice = {}, {}
    for _, n in ipairs(Scenes.list) do
      if seenName[n] then twice[#twice + 1] = n end
      seenName[n] = true
    end
    eq(#twice, 0, "no scene name is listed twice (" .. table.concat(twice, ", ") .. ")")
    ok(Scenes.by["candle-list"] ~= nil, "the old scenes are still listed")

    -- a folder of our own: two good files (one returns a function, one adds through its argument), one that does
    -- not compile, one that raises, and two the pattern must not match
    local windows = package.config:sub(1, 1) == "\\"
    local sep = windows and "\\" or "/"
    local tmp = (os.getenv("TEMP") or os.getenv("TMPDIR") or ".") .. sep .. "kc_hub_scenes_" .. tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
    os.execute((windows and 'mkdir "' or 'mkdir -p "') .. tmp .. '"')
    local function put(name, body)
      local h = assert(io.open(tmp .. sep .. name, "w"))
      h:write(body)
      h:close()
    end
    put("hub_alpha_scenes.lua", 'return function(Scenes) Scenes.add("hubtest-alpha", "returns a function", function() end) end\n')
    put("hub_beta_scenes.lua", 'local Scenes = ...\nScenes.add("hubtest-beta", "adds through its argument", function() end)\n')
    put("hub_broken_scenes.lua", 'return function(Scenes Scenes.add(\n')
    put("hub_raises_scenes.lua", 'error("this scene file raises")\n')
    put("hub_twice_scenes.lua", 'local Scenes = ...\nScenes.add("hubtest-alpha", "the name of another file\'s scene", function() error("the second one ran") end)\n'
      .. 'Scenes.add("hubtest-twice", "its own scene", function() end)\n')
    put("other_scenes.lua", 'local Scenes = ...\nScenes.add("hubtest-other", "not a hub file", function() end)\n')
    put("hub_notes.lua", 'local Scenes = ...\nScenes.add("hubtest-notes", "not a scene file", function() end)\n')
    local errOut = io.stderr
    local quietErr = { write = function() end }
    io.stderr = quietErr                                  -- the two bad files are said on stderr: not in this test's output
    local addBefore = Scenes.add
    local okL, loadedNames, errors = pcall(Scenes.loadHub, tmp)
    io.stderr = errOut
    ok(okL, "a folder with two bad files raises nothing: " .. tostring(loadedNames))
    if okL then
      eq(table.concat(loadedNames, ","), "hub_alpha_scenes.lua,hub_beta_scenes.lua,hub_twice_scenes.lua", "the good files load, in name order")
      ok(Scenes.by["hubtest-alpha"] ~= nil and Scenes.by["hubtest-beta"] ~= nil, "their scenes are added, whichever way the file is written")
      ok(Scenes.by["hubtest-other"] == nil and Scenes.by["hubtest-notes"] == nil, "a file that is not hub_*_scenes.lua is not run")
      local bad = {}
      for _, e in ipairs(errors) do bad[#bad + 1] = e.file end
      eq(table.concat(bad, ","), "hub_broken_scenes.lua,hub_raises_scenes.lua,hub_twice_scenes.lua", "the two bad files and the doubled name are kept as errors")
      ok(errors[2] and tostring(errors[2].err):find("this scene file raises", 1, true) ~= nil, "an error keeps its text")
      -- a scene name used twice: the first stays, the second is not added, the file's other scenes are
      ok(errors[3] and tostring(errors[3].err):find("hubtest-alpha is used twice", 1, true) ~= nil, "a scene name used twice is an error that names it")
      ok(Scenes.by["hubtest-alpha"].about == "returns a function" and Scenes.by["hubtest-twice"] ~= nil, "the first scene of that name stays; the file's other scenes are added")
      local n = 0
      for _, name in ipairs(Scenes.list) do if name == "hubtest-alpha" then n = n + 1 end end
      eq(n, 1, "the doubled name is listed once")
      -- every error is a scene of its own that FAILS when run: the picture test runs every listed scene, so it goes red
      local loud = true
      for _, e in ipairs(errors) do
        local sc = type(e.scene) == "string" and Scenes.by[e.scene]
        local listed = false
        for _, name in ipairs(Scenes.list) do if name == e.scene then listed = true end end
        local ranS, whyS = false, nil
        if sc then ranS, whyS = pcall(sc.fn, {}, {}) end
        if not (sc and listed and ranS == false and tostring(whyS):find(e.file, 1, true) and not tostring(sc.about):find("\n")) then loud = false end
      end
      ok(#errors == 3 and loud, "each error is a listed scene that fails when run and names the file: the picture test cannot stay green")
      eq(Scenes.add, addBefore, "Scenes.add is the real one again after the load")
    end
    for _, n in ipairs({ "hub_alpha_scenes.lua", "hub_beta_scenes.lua", "hub_broken_scenes.lua", "hub_raises_scenes.lua", "hub_twice_scenes.lua", "other_scenes.lua", "hub_notes.lua" }) do
      os.remove(tmp .. sep .. n)
    end
    -- the folder emptied: nothing to load, nothing raised; then a folder that is not there at all
    local okE, l2, e2 = pcall(Scenes.loadHub, tmp)
    ok(okE and #l2 == 0 and #e2 == 0, "an empty folder: nothing loaded, nothing raised")
    os.execute((windows and 'rmdir "' or 'rmdir "') .. tmp .. '"')
    local okM, l3, e3 = pcall(Scenes.loadHub, tmp .. "_gone")
    ok(okM and #l3 == 0 and #e3 == 0, "a folder that is not there: nothing loaded, nothing raised")
  end
end

eq(#caughtLog, 1, "nothing but the test's own failing listener was caught (" .. table.concat(caughtLog, " | ") .. ")")
io.stdout:write(("hub_test: %d checks, %d failed\n"):format(pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
