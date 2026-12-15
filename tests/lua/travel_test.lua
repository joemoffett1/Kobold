-- needs: kobold-db
-- Travel.lua ("Getting there", ticket P2-035) outside the game, on the REAL flight data of the data addon
-- (KoboldDB/DataFlight.lua: the client's flight points, routes and map rectangles). What these checks hold:
--   * the line names only flight points the character knows (env.taxi), never another;
--   * a character with no flight point read gets the hint to open a flight map, and no flight point named;
--   * a flight is offered only to a point reached through points the character knows;
--   * when no flight gets the character closer, the line says to walk;
--   * a place with no map position gets no line; words only (the result holds text, no mark, no route);
--   * the quest's page shows one line, under the place the player goes to next; an unfolded person shows one.
--   luajit tests/lua/travel_test.lua KoboldsCandle
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local kdb = dofile(here .. "kdb.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function isT(x) return type(x) == "table" end
local function eq(got, want, name)
  return check(got == want, name .. " (got " .. string.format("%q", tostring(got)) .. ", wanted " .. string.format("%q", tostring(want)) .. ")")
end

local okLoad, why = kdb.load()
if not okLoad then io.stdout:write("travel_test: skipped, " .. tostring(why) .. "\n") os.exit(0) end
local K = KoboldDB
check(type(K.flightRoutes) == "function" and type(K.mapWorld) == "function", "the data addon has flight routes and map rectangles")

KoboldsCandleNS = {}
local NS = KoboldsCandleNS
NS.DB = { flightPoint = K.flightPoint, flightRoutes = K.flightRoutes, mapWorld = K.mapWorld, mapLand = K.mapLand }
assert(loadfile(dir .. "/Travel.lua"))("KoboldsCandle", NS)
local T = NS.Travel
check(type(T) == "table" and type(T.there) == "function" and type(T.line) == "function", "NS.Travel.there and .line exist")

-- node ids (the client's TaxiNodes): 23 Orgrimmar, 25 Crossroads, 77 Camp Taurajo, 22 Thunder Bluff, 80 Ratchet,
-- 11 Undercity, 10 The Sepulcher, 40 Gadgetzan
local NAMES = { [23] = "Orgrimmar, Durotar", [25] = "Crossroads, The Barrens", [77] = "Camp Taurajo, The Barrens",
  [22] = "Thunder Bluff, Mulgore", [11] = "Undercity, Tirisfal", [40] = "Gadgetzan, Tanaris" }
for id, name in pairs(NAMES) do eq(K.flightPoint(id) and K.flightPoint(id).name, name, "node " .. id) end

local function set(...) local t = {} for _, id in ipairs({ ... }) do t[id] = true end return t end
local function at(map, x, y) return function() return map, x, y end end
local MAPNAMES = { [1414] = "Kalimdor", [1415] = "Eastern Kingdoms" }
local function mapInfo(m) return MAPNAMES[m] and { name = MAPNAMES[m] } or nil end
local function env(taxi, spot) return { side = "H", taxi = taxi, spot = spot, mapInfo = mapInfo } end
-- every flight point name in the data, to prove a line names only known ones
local ALL = {}
for id = 1, 4000 do local p = K.flightPoint(id) if p and p.side then ALL[id] = p.name end end
local function onlyKnown(text, taxi, name)
  local bad
  for id, n in pairs(ALL) do
    if not (taxi and taxi[id]) and text:find(n, 1, true) then
      -- a known point may share its text with a longer unknown name; none does in these checks
      bad = n
    end
  end
  return check(bad == nil, name .. ": names no flight point the character does not know" .. (bad and (" (" .. bad .. ")") or ""))
end

-- a place south of Camp Taurajo in The Barrens (1413), and the character standing in Orgrimmar (1454)
local SOUTH = { map = 1413, x = 45.0, y = 62.0 }
local IN_ORG = at(1454, 50, 60)

-- 1. nothing read at a flight master yet: the hint, and no flight point named
for _, taxi in ipairs({ false, {} }) do
  local r = T.there(SOUTH, env(taxi or nil, IN_ORG))
  check(r and r.kind == "none", "no flight point read: kind none")
  eq(r and r.text, "Getting there: open a flight map at a flight master once, so Candle knows your flight points.",
    "no flight point read: the hint")
  onlyKnown(r.text, nil, "no flight point read")
end

-- 2. Orgrimmar, Crossroads and Camp Taurajo known: fly to the nearest known point, then walk
local r = T.there(SOUTH, env(set(23, 25, 77), IN_ORG))
check(r and r.kind == "fly" and r.from == 23 and r.to == 77, "three known: fly from Orgrimmar to Camp Taurajo ("
  .. tostring(r and r.kind) .. ", " .. tostring(r and r.from) .. ", " .. tostring(r and r.to) .. ")")
check(r.text:find("^Getting there: fly from Orgrimmar, Durotar to Camp Taurajo, The Barrens, then walk ") ~= nil,
  "the line: " .. r.text)
check(r.text:find("about [%d,]+ yards%.$") ~= nil, "the walk has a length in yards: " .. r.text)
check(type(r.walk) == "number" and r.walk > 100 and r.walk < 1500, "the walk is a few hundred yards (" .. tostring(r.walk) .. ")")
onlyKnown(r.text, set(23, 25, 77), "three known")
eq(T.line(SOUTH, env(set(23, 25, 77), IN_ORG)), r.text, "Travel.line gives the text")

-- 3. only Orgrimmar and Crossroads known: Camp Taurajo is nearer but not known, so it is never named
r = T.there(SOUTH, env(set(23, 25), IN_ORG))
check(r and r.kind == "fly" and r.to == 25, "two known: fly to Crossroads, the nearest KNOWN point")
check(not r.text:find("Camp Taurajo", 1, true), "an unknown nearer point is not named: " .. r.text)
onlyKnown(r.text, set(23, 25), "two known")

-- 4. a known point that no flight through known points reaches is not offered
do
  local direct = false
  for _, l in ipairs(K.flightRoutes(23)) do if l.to == 77 then direct = true end end
  check(not direct, "the client has no leg Orgrimmar > Camp Taurajo (it goes through Crossroads or Thunder Bluff)")
  -- Camp Taurajo known, but neither Crossroads nor Thunder Bluff: no flight from Orgrimmar reaches it through
  -- known points, so the character is told to walk
  r = T.there(SOUTH, env(set(23, 77), IN_ORG))
  check(r and r.kind == "walk" and r.to == nil, "a known point with no flight through known points is not offered ("
    .. tostring(r and r.kind) .. ")")
  check(r.text:find("^Getting there: walk ") ~= nil and r.text:find("No flight you know gets you closer%.$") ~= nil,
    "the walking line: " .. r.text)
  onlyKnown(r.text, set(23, 77), "walk")
  -- with Crossroads known too, the chain Orgrimmar > Crossroads > Camp Taurajo is open
  r = T.there(SOUTH, env(set(23, 25, 77), IN_ORG))
  check(r.kind == "fly" and r.to == 77, "through a known point in between it is offered")
end

-- 5. standing next to the place: walking beats any flight
r = T.there(SOUTH, env(set(23, 25, 77), at(1413, 45.5, 61.0)))
check(r and r.kind == "walk", "next to the place: walk")
check(r.text:find("^Getting there: walk ") ~= nil, "the line: " .. r.text)

-- 6. where the character stands is not known (another character's view, a dungeon): fly to the nearest known point
r = T.there(SOUTH, env(set(23, 25, 77), nil))
check(r and r.kind == "fly" and r.from == nil and r.to == 77, "no position: fly to the nearest known point")
check(r.text:find("^Getting there: fly to Camp Taurajo, The Barrens, then walk ") ~= nil, "the line: " .. r.text)
r = T.there(SOUTH, env(set(23, 25, 77), at(99999, 50, 50)))
check(r and r.kind == "fly" and r.from == nil, "a position on a map with no rectangle counts as not known")

-- 7. on the other continent: said so, then the nearest known point there
r = T.there(SOUTH, env(set(11, 23, 25, 77), at(1420, 60, 50)))
check(r and r.kind == "fly" and r.from == nil and r.to == 77 and r.far == true, "from Tirisfal: the other continent")
check(r.text:find("^Getting there: it is on Kalimdor%. Fly to Camp Taurajo, The Barrens, then walk ") ~= nil, "the line: " .. r.text)
onlyKnown(r.text, set(11, 23, 25, 77), "other continent")

-- 8. flight points known, none on the place's continent
r = T.there(SOUTH, env(set(11, 10), at(1420, 60, 50)))
check(r and r.kind == "nocont", "none known on Kalimdor: kind nocont")
eq(r.text, "Getting there: you know no flight point on Kalimdor yet.", "none on the continent")
r = T.there(SOUTH, { side = "H", taxi = set(11) })
eq(r.text, "Getting there: you know no flight point on that continent yet.", "and with no map name known")

-- 9. the direction words: a place due north, east, south and west of Crossroads (The Barrens 51.5, 30.41)
local function dirOf(dx, dy)
  local rr = T.there({ map = 1413, x = 51.5 + dx, y = 30.41 + dy }, env(set(25), nil))
  return rr and rr.dir
end
eq(dirOf(0, -5), "north", "up the map is north")
eq(dirOf(0, 5), "south", "down the map is south")
eq(dirOf(5, 0), "east", "right is east")
eq(dirOf(-5, 0), "west", "left is west")
eq(dirOf(4, -4 * 6756.3 / 10133.3), "north-east", "between: north-east")   -- the map is wider than tall
eq(dirOf(-4, 4 * 6756.3 / 10133.3), "south-west", "between: south-west")
-- right at the flight master
r = T.there({ map = 1413, x = 51.6, y = 30.5 }, env(set(25), nil))
eq(r.text, "Getting there: fly to Crossroads, The Barrens; it is a few steps from the flight master.", "a few steps away")

-- 10. lengths are rounded and written with a comma
eq(T.yardsText(87), "90", "under 200: to the ten")
eq(T.yardsText(449), "450", "to the fifty")
eq(T.yardsText(1234), "1,250", "a comma in the thousands")
eq(T.yardsText(12349), "12,350", "five figures")

-- 11. no line where the place has no map position
check(T.there(nil, env(set(25))) == nil and T.there({ map = 1413 }, env(set(25))) == nil
  and T.there({ map = 99999, x = 1, y = 1 }, env(set(25))) == nil and T.line({ map = 947, x = 50, y = 50 }, env(set(25))) == nil,
  "no place, no position, a map with no rectangle: no line")
-- ... and none when the data addon has no routes (an older one)
do
  local keep = NS.DB
  NS.DB = { flightPoint = K.flightPoint }
  check(T.there(SOUTH, env(set(25))) == nil, "an older data addon (no routes, no rectangles): no line")
  NS.DB = keep
end
-- a corrupt saved set does no harm
r = T.there(SOUTH, env({ x = true, [25] = "yes", [77] = true, [99999] = true }, nil))
check(r and r.to == 77, "bad entries of the saved set are skipped")

-- the other faction's points are never named, even if the saved set holds them (26 Auberdine, 28 Astranaar are
-- Alliance only; the place is in Darkshore, next to Auberdine)
do
  local DARK = { map = 1439, x = 37.0, y = 44.0 }
  eq(K.flightPoint(26).side, "A", "Auberdine is the Alliance's")
  local rr = T.there(DARK, env(set(23, 25, 26, 28), nil))
  check(rr and rr.to ~= 26 and rr.to ~= 28 and not rr.text:find("Auberdine", 1, true) and not rr.text:find("Astranaar", 1, true),
    "a Horde character is never sent to an Alliance flight point: " .. tostring(rr and rr.text))
  local ra = T.there(DARK, { side = "A", taxi = set(26, 28), mapInfo = mapInfo })
  check(ra and ra.to == 26, "an Alliance character who knows it is")
end

-- 12. words only: the result is text and numbers, nothing to draw
r = T.there(SOUTH, env(set(23, 25, 77), IN_ORG))
for k, v in pairs(r) do
  check(type(v) == "string" or type(v) == "number" or type(v) == "boolean", "result field " .. tostring(k) .. " is plain (" .. type(v) .. ")")
end

-- 13. every placed quest giver of the real data gets a line or none, never an error, for a character knowing a few
do
  local n, lines, errs = 0, 0, 0
  local e = env(set(23, 25, 77, 22, 80, 40), IN_ORG)
  for map = 1411, 1460 do
    for _, p in ipairs({ { 10, 10 }, { 50, 50 }, { 90, 90 } }) do
      n = n + 1
      local okC, res = pcall(T.there, { map = map, x = p[1], y = p[2] }, e)
      if not okC then errs = errs + 1 io.stdout:write("error: " .. tostring(res) .. "\n")
      elseif res then
        lines = lines + 1
        if not (type(res.text) == "string" and res.text:find("^Getting there: ") and #res.text < 200) then errs = errs + 1 end
      end
    end
  end
  check(errs == 0 and lines > 100, n .. " places over the zone maps: " .. lines .. " lines, " .. errs .. " errors")
end

-- ================================================================================================================
-- On the quest's page (Box.lua) and on a person (SearchView.lua): the fixtures' made-up quests and people, laid
-- over the real flight data (the fixture's map 1411 is Durotar's id, so its made-up spots have a real place)
-- ================================================================================================================
do
  local F = dofile(here .. "fixtures_logic.lua")
  local files = { "Rules", "Xp", "Labels", "Chains", "Model" }
  for _, f in ipairs({ "Where", "Goals", "View", "Now" }) do
    local h = io.open(dir .. "/" .. f .. ".lua", "r")
    if h then h:close() files[#files + 1] = f end
  end
  files[#files + 1] = "Travel"
  files[#files + 1] = "Box"
  files[#files + 1] = "SearchView"
  local N2 = F.load(dir, files)
  local Box, SV = N2.Box, N2.SearchView
  local function flights(on)
    N2.DB.flightPoint = on and K.flightPoint or nil
    N2.DB.flightRoutes = on and K.flightRoutes or nil
    N2.DB.mapWorld = on and K.mapWorld or nil
    N2.DB.mapLand = on and K.mapLand or nil
  end
  flights(true)
  local function thereOf(blocks)
    local out, head = {}, nil
    for i, b in ipairs(blocks) do
      if b.kind == "head" then head = b.text end
      if b.there then out[#out + 1] = { i = i, under = head, b = b, prev = blocks[i - 1], nxt = blocks[i + 1] } end
    end
    return out
  end
  -- quest 101 is not in the log; 104 is in the log; 102 is done (fixtures_logic.lua, F.env)
  -- the character stands in Mulgore and knows Thunder Bluff and Orgrimmar; the fixture's Camp Leader is in Durotar
  local e = F.env({ taxi = set(22, 23), spot = at(1412, 45, 25) })
  local t101 = thereOf(Box.boxBlocks(101, e, false))
  check(#t101 == 1 and t101[1].under == "Starts at", "a quest not yet taken: one line, under Starts at ("
    .. #t101 .. ", " .. tostring(t101[1] and t101[1].under) .. ")")
  local b = t101[1] and t101[1].b or {}
  check(b.kind == "note" and type(b.text) == "string" and b.text:find("^Getting there: fly from Thunder Bluff, Mulgore to Orgrimmar, Durotar, then walk ") ~= nil,
    "the page's line: " .. tostring(b.text))
  check(t101[1].prev.kind == "where" and t101[1].nxt.kind == "head" and t101[1].nxt.text == "Turn in",
    "it follows the place it is about and comes before Turn in")
  for k in pairs(b) do
    check(k == "kind" or k == "there" or k == "text", "the line's block holds words only (field " .. tostring(k) .. ")")
  end
  onlyKnown(b.text, set(22, 23), "the page's line")
  local t104 = thereOf(Box.boxBlocks(104, e, false))
  check(#t104 == 1 and t104[1].under == "Turn in", "a quest in the log: one line, under Turn in ("
    .. #t104 .. ", " .. tostring(t104[1] and t104[1].under) .. ")")
  check(#thereOf(Box.boxBlocks(102, e, false)) == 0, "a quest already done: no line")
  -- nothing known: the hint, once, and no flight point named
  local eNone = F.env({ spot = at(1412, 45, 25) })
  local tn = thereOf(Box.boxBlocks(101, eNone, false))
  check(#tn == 1 and tn[1].b.text == "Getting there: open a flight map at a flight master once, so Candle knows your flight points.",
    "no flight point read: the page shows the hint")
  -- "More details" adds no second line
  check(#thereOf(Box.boxBlocks(101, e, true)) == 1, "with More details open: still one line")
  -- an older data addon: the page as before
  flights(false)
  check(#thereOf(Box.boxBlocks(101, e, false)) == 0, "an older data addon: no line, no error")
  flights(true)
  -- a giver with no place gets no line (quest 145 starts from an item)
  check(#thereOf(Box.boxBlocks(145, e, false)) == 0 or thereOf(Box.boxBlocks(145, e, false))[1].under ~= "Starts at"
    or thereOf(Box.boxBlocks(145, e, false))[1].prev.unknown ~= true, "an item that starts a quest gets no line of its own")

  -- a person in the Search view: unfolded, the line comes first under the name
  if check(isT(SV) and type(SV.thereText) == "function", "SearchView.thereText exists") then
    local text = SV.thereText(1, e)
    check(type(text) == "string" and text:find("^Getting there: fly from Thunder Bluff, Mulgore to Orgrimmar, Durotar") ~= nil,
      "a person's line: " .. tostring(text))
    check(SV.thereText(99999, e) == nil, "a person with no place: no line")
    local guard = 0
    while not SV.ready("H") and guard < 10000 do SV.step("H") guard = guard + 1 end
    local res = SV.query("Camp Leader", e)
    local folded = SV.lines(res, e, { rows = {} })
    local open = SV.lines(res, e, { rows = { ["n:1"] = true } })
    local nF, nO, after = 0, 0, nil
    for _, l in ipairs(folded) do if l.there then nF = nF + 1 end end
    for i, l in ipairs(open) do
      if l.there then nO = nO + 1 after = open[i - 1] check(l.kind == "source" and l.text == text, "the unfolded person's line is that text") end
    end
    check(nF == 0 and nO == 1, "a person shows the line only when unfolded, once (" .. nF .. ", " .. nO .. ")")
    check(after and after.kind == "person" and after.npc == 1, "right under the person's name")
  end
end

io.stdout:write(("travel_test: %d checks, %d failed\n"):format(pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
