-- The hub's top bar, its model (slice S02 of the one-window plan, 2026-12-13; notes/hub-bar.md): NS.HubBarData.model
-- on the map, on a page and on a view; the hub's crumbs World > continent > zone, a step our map cannot show (Kalimdor:
-- no zone record) as a link to its page, plain text only with neither; Back and Forward exactly as NS.Hub.canBack() /
-- canForward() say, through a journey.
-- The whole addon in .toc order on the shared stand-in client with the real shipped data, and a stand-in host (the
-- window's seams are slice S01a's). Nothing here has been seen in game.
--   luajit tests/lua/hubbar_test.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local Hub, HD, Wiki, State = NS.Hub, NS.HubBarData, NS.Wiki, NS.State

ok(HD.STUB == nil, "HubBarData.lua is filled: STUB is gone")
eq(HD.HINT, "Search for anything: a creature, an item, a quest, a place", "the hub's empty search text (the spec's acceptance line 10)")

-- a stand-in host (notes/hub.md 3.3.1): the view is the state's own; showView sets it; openZone picks the zone
local st = State.new({ searchView = function() return "search" end })
local opened = {}
local host = {
  state = st,
  env = function() return NS.env() end,
  view = function() return st.view end,
  showView = function(key) st:setView(key) return true end,
  openZone = function(key) opened[#opened + 1] = key st:setZone(key, "pick") return true end,
  show = function() return true end,
  shown = function() return true end,
  dirty = function() end,
}
Hub.host(host)

local function texts(m) local out = {} for i, c in ipairs(m.crumbs) do out[i] = tostring(c.text) end return table.concat(out, " > ") end
local function opens(m) local out = {} for i, c in ipairs(m.crumbs) do out[i] = c.open and "open" or "text" end return table.concat(out, ",") end
local function menus(m) local out = {} for i, c in ipairs(m.crumbs) do out[i] = tostring(c.menu) end return table.concat(out, ",") end

---------------------------------------------------------------------------------------------------------------
-- 1. On the map
---------------------------------------------------------------------------------------------------------------
st:start("m1422")
st:setView("zone")
local m = HD.model(host)
eq(m.where, "hub", "on the map: where is \"hub\"")
eq(texts(m), "World > Eastern Kingdoms > Western Plaguelands", "on the map: World > continent > zone (acceptance line 7)")
eq(opens(m), "open,open,text", "on the map: World and Eastern Kingdoms can be pressed (our map has both); the zone, where you are, cannot")
eq(m.crumbs[1].zone, "m947", "World is our map of the world")
eq(m.crumbs[2].zone, "m1415", "Eastern Kingdoms is our map of the continent")
ok(m.crumbs[3].current == true and m.crumbs[1].current ~= true and m.crumbs[2].current ~= true, "only the last crumb is where you are")
eq(menus(m), "world,continents,zones", "every crumb has a menu, so each gets a small arrow (acceptance line 8)")
ok(type(m.about) == "table" and m.about.label == "About this zone" and m.about.link.kind == "place" and m.about.link.id == 1422,
  "on the map: \"About this zone\" opens the zone's Places page, place 1422")
eq(m.map, nil, "on the map: no \"Map\" button")
eq(m.hint, HD.HINT, "on the map: the long empty text")
eq(m.box, "wide", "on the map: the search box takes the spare width")

---------------------------------------------------------------------------------------------------------------
-- 1b. The crumbs' lists (S12, and its fix round's ruling: siblings). The zone's arrow: its continent's places; the
-- continent's: the continents, each swapping the list to its places; World's: every place by continent. The current
-- place gold; only what is in Forever; every place our map shows at most two presses away from any zone.
---------------------------------------------------------------------------------------------------------------
local function names(list, onlyHeads)
  local out = {}
  for _, l in ipairs(list) do
    if onlyHeads then if l.head then out[#out + 1] = l.text end
    else out[#out + 1] = l.head and ("[" .. l.text .. "]") or (l.text .. (l.cur and "*" or "")) end
  end
  return table.concat(out, ", ")
end
local function line(list, text) for _, l in ipairs(list) do if not l.head and l.text == text then return l end end end
local function golds(list) local n = 0 for _, l in ipairs(list) do if l.cur then n = n + 1 end end return n end
local function tops(list) local out = {} for _, l in ipairs(list) do if l.head and l.top then out[#out + 1] = l.text end end return table.concat(out, ", ") end
-- the heading a line sits under (the nearest heading above it)
local function headOf(list, text)
  local h
  for _, l in ipairs(list) do if l.head then h = l.text elseif l.text == text then return h end end
end
local world, contList, wplList = HD.menu(m.crumbs[1], host), HD.menu(m.crumbs[2], host), HD.menu(m.crumbs[3], host)
eq(m.crumbs[1].level .. "," .. m.crumbs[2].level .. "," .. m.crumbs[3].level, "world,continent,zone", "each crumb knows its level")
ok(m.crumbs[1].here == "m1422" and m.crumbs[3].here == "m1422", "each crumb knows where the window is (its list's gold line)")
-- the zone's arrow: the places of its continent, under their kinds' headings
eq(names(wplList, true), "Zones, Dungeons, Battlegrounds", "the zone's list: its continent's zones, dungeons, battlegrounds (no raid of Eastern Kingdoms is open)")
ok(line(wplList, "Western Plaguelands") and line(wplList, "Western Plaguelands").cur and golds(wplList) == 1,
  "the zone's list: Western Plaguelands, where the window is, is the one gold line")
ok(line(wplList, "Stratholme") and line(wplList, "Stratholme").zone == "m317" and line(wplList, "Stratholme").kind == "dungeon",
  "the zone's list: a dungeon (Stratholme) is our map of it")
eq(line(wplList, "Durotar"), nil, "the zone's list: no Kalimdor zone")
eq(#wplList, 48, "the zone's list: 48 lines (the shipped data: 26 zones, 17 dungeons, 2 battlegrounds, 3 headings)")
-- the continent's arrow: its siblings, the continents; one picked swaps the list in place to its places
eq(names(contList), "Eastern Kingdoms*, Kalimdor, Elsewhere", "the continent's list: the continents and Elsewhere, the current one gold")
ok(line(contList, "Kalimdor").swap == 1414 and line(contList, "Eastern Kingdoms").swap == 1415 and line(contList, "Elsewhere").swap == "elsewhere"
  and not line(contList, "Kalimdor").zone and not line(contList, "Kalimdor").link,
  "a continent's line opens no page: it swaps the list to that continent's places")
local ekSwap = HD.menu(m.crumbs[2], host, nil, 1415)
local kalSwap = HD.menu(m.crumbs[2], host, nil, 1414)
ok(ekSwap[1].back and ekSwap[1].text:find("Continents", 1, true) and kalSwap[1].back, "a swapped list starts with \"" .. tostring(ekSwap[1].text) .. "\"")
eq(#ekSwap, #wplList + 2, "Eastern Kingdoms swapped in: the zone's list, the way back on top and its page at the foot")
local ab = kalSwap[#kalSwap]
ok(ab.about and ab.text == "About Kalimdor" and ab.link and ab.link.kind == "place" and ab.link.id == 1414 and not ab.cur,
  "Kalimdor's places end with a quiet \"About Kalimdor\": its page, place 1414")
ok(line(kalSwap, "Durotar") and line(kalSwap, "Durotar").zone == "m1411" and line(kalSwap, "Onyxia's Lair") and golds(kalSwap) == 0,
  "from Western Plaguelands, Kalimdor's places are our maps (Durotar m1411, Onyxia's Lair), none gold")
eq(headOf(kalSwap, "Onyxia's Lair"), "Raids", "Onyxia's Lair under its own heading, Raids")
-- World's arrow: everything, each continent a heading with its kinds under it
eq(tops(world), "Eastern Kingdoms, Kalimdor, Elsewhere", "World's list: every place, by continent, then Elsewhere")
ok(line(world, "Western Plaguelands").cur and line(world, "Durotar") and line(world, "Durotar").zone == "m1411" and golds(world) == 1,
  "World's list: Western Plaguelands gold, Durotar our map, one gold line")
eq(headOf(world, "Hyjal Summit"), "Raids", "World's list, Elsewhere: the raids under their own heading (Hyjal Summit)")
ok(line(world, "The Barrow Deeps") ~= nil, "World's list, Elsewhere: The Barrow Deeps")
-- every place our map can show is a `zone` line of World's list, and of the continents' swapped lists together
do
  local want, n = {}, 0
  for _, key in ipairs(NS.DB.zones()) do
    local z = NS.DB.zone(key)
    if z and (z.kind == "zone" or z.kind == "dungeon" or z.kind == "raid" or z.kind == "battleground")
      and z.group ~= "unconfirmed" and not HD.hiddenPlace(key, z) and HD.mapCan(key, host)
      and not NS.WikiPlaceData.WORLD[z.map or 0] then
      want[key] = true n = n + 1
    end
  end
  local function missing(lists)
    local got = {}
    for _, ls in ipairs(lists) do for _, l in ipairs(ls) do if l.zone then got[l.zone] = true end end end
    local miss, first = 0, nil
    for k in pairs(want) do if not got[k] then miss = miss + 1 first = first or k end end
    return miss, first
  end
  for _, from in ipairs({ "m1422", "m1411" }) do
    local tr = HD.trail(from, NS.env(), host)
    local swaps = {}
    for _, l in ipairs(HD.menu(tr[2], host)) do if l.swap ~= nil then swaps[#swaps + 1] = HD.menu(tr[2], host, nil, l.swap) end end
    local miss, first = missing(swaps)
    eq(miss, 0, "from " .. from .. ": every place our map shows (" .. n .. ") is two presses away, the continent's arrow then a continent (first missing: " .. tostring(first) .. ")")
    miss, first = missing({ HD.menu(tr[1], host) })
    eq(miss, 0, "from " .. from .. ": and each is one line of World's list (first missing: " .. tostring(first) .. ")")
  end
end
-- every line can be opened, has a zone record, appears once; nothing of a closed raid, nothing unconfirmed, no
-- quest category, no atlas map
do
  local seen, bad, open = {}, nil, { m248 = true, d16597 = true, d16871 = true }
  local raids = {}
  local function scan(ls)
    local here = {}
    for _, l in ipairs(ls) do
      if not (l.head or l.back or l.about or l.swap ~= nil) then
        local z = NS.DB.zone(l.key)
        if here[l.key] then bad = bad or ("twice: " .. l.text) end
        here[l.key] = true
        if not (l.zone or l.link) then bad = bad or ("cannot open: " .. l.text) end
        if not z then bad = bad or ("no zone record: " .. l.text)
        elseif z.kind == "category" then bad = bad or ("a quest category: " .. l.text)
        elseif z.group == "unconfirmed" then bad = bad or ("unconfirmed: " .. l.text)
        elseif NS.WikiPlaceData.WORLD[z.map or 0] then bad = bad or ("an atlas map: " .. l.text)
        elseif z.kind == "raid" then raids[l.key] = true; if not open[l.key] then bad = bad or ("a closed raid: " .. l.text) end end
      end
    end
  end
  for _, key in ipairs({ "m1422", "m1411", "d16597", "m2524", "m213" }) do
    for _, c in ipairs(HD.trail(key, NS.env(), host)) do
      local ls = HD.menu(c, host)
      scan(ls)
      for _, l in ipairs(ls) do if l.swap ~= nil then scan(HD.menu(c, host, nil, l.swap)) end end
    end
  end
  eq(bad, nil, "every line opens, has a zone record, is listed once; no closed raid, no unconfirmed place, no quest category, no atlas map")
  local nR = 0 for _ in pairs(raids) do nR = nR + 1 end
  eq(nR, 3, "the three open raids are listed, and only they (Onyxia's Lair, Hyjal Summit, The Barrow Deeps)")
end
-- the battlegrounds ask the PvP pages' own hidden rule (WikiPlace.hiddenPlaceNames), never a list of ours
do
  local WPl = NS.WikiPlace
  local keep = WPl.hiddenPlaceNames
  WPl.hiddenPlaceNames = function() local t2 = {} for k, v in pairs(keep() or {}) do t2[k] = v end t2["Arathi Basin"] = true return t2 end
  HD.forget()
  local ls = HD.menu(m.crumbs[3], host)
  WPl.hiddenPlaceNames = keep
  HD.forget()
  ok(line(ls, "Arathi Basin") == nil and line(ls, "Alterac Valley") ~= nil, "a battleground the Compendium leaves out (Arathi Basin, as a test) is in no list")
  ok(line(HD.menu(m.crumbs[3], host), "Arathi Basin") ~= nil, "and with the part's own list it is back")
end
-- Darkspear Islands: its continent from the same source as the old zone list (the client's map parent)
do
  local want = nil
  for _, r in ipairs(NS.Model.zoneList(NS.env(), { counts = false, ranges = false })) do
    if r.key == "m2524" then want = r.continent end
  end
  local tr = HD.trail("m2524", NS.env(), host)
  local got = tr[2] and tr[2].cont
  eq(got, want, "Darkspear Islands: its continent is the old zone list's (" .. tostring(want) .. ": the client's map parent)")
end
-- the gold line follows the place shown (the bar asks again when the map follows the character)
do
  local ls = HD.menu(m.crumbs[3], host)
  HD.mark(ls, "m1436")
  ok(line(ls, "Westfall").cur and not line(ls, "Western Plaguelands").cur and golds(ls) == 1, "marked again: Westfall gold, Western Plaguelands not")
  local cl = HD.mark(HD.menu(m.crumbs[2], host), "m1411", NS.env())
  ok(line(cl, "Kalimdor").cur and not line(cl, "Eastern Kingdoms").cur, "a continent's line is gold for the place's continent")
end
-- the narrowing box: names that hold the typed text, any case; a heading only above a line that matches
do
  local n = HD.narrow(wplList, "WE")
  eq(names(n), "[Zones], Western Plaguelands*, Westfall, Wetlands, [Dungeons], Excavation Site: Wetlands",
    "narrowed by \"WE\": the matching names, any case, each heading above its own")
  eq(#HD.narrow(wplList, "  "), #wplList, "nothing typed (spaces): the whole list")
  eq(#HD.narrow(wplList, "qzx"), 0, "a text nothing holds: nothing")
  local d = HD.narrow(wplList, "strat")
  eq(names(d), "[Dungeons], Stratholme", "narrowed to a dungeon: the Dungeons heading only")
  eq(HD.first(n) and HD.first(n).text, "Western Plaguelands", "Enter picks the first place listed")
  eq(HD.first({ { head = true, text = "Zones" } }), nil, "a heading is never picked")
  eq(names(HD.narrow(world, "barrens")), "[Kalimdor], [Zones], The Barrens", "World's list narrowed: the continent's heading, then the kind's, then the place")
  local ks = HD.narrow(kalSwap, "dur")
  ok(ks[1] and ks[1].back and line(ks, "Durotar") and HD.first(ks).text == "Durotar", "a swapped list narrowed: the way back stays on top, Enter picks Durotar")
  eq(#HD.narrow(kalSwap, "qzx"), 0, "a swapped list, nothing matches: nothing (not the way back alone)")
  eq(HD.first(HD.narrow(contList, "kal")).text, "Kalimdor", "the continents narrowed: Enter picks Kalimdor (it swaps)")
end
-- the counts: the old zone list's done / total (NS.Counts.zone), nil while counting
do
  local first = HD.count("m1422")
  for _ = 1, 400 do if not NS.Counts.step() then break end end
  local c = HD.count("m1422")
  ok(c and c:match("^%d+ / %d+$"), "a zone's count, once counted: done / total (" .. tostring(c) .. "; before: " .. tostring(first) .. ")")
  eq(HD.count(nil), nil, "no key: no count")
end
-- a Kalimdor zone, a dungeon, a raid on no continent, the world's own map, no zone
st:setZone("m213", "pick")
do
  local tr = HD.trail("m213", NS.env(), host)
  local ls = HD.menu(tr[#tr], host)
  ok(line(ls, "Ragefire Chasm") and line(ls, "Ragefire Chasm").cur and line(ls, "Durotar") and line(ls, "Onyxia's Lair"),
    "a dungeon's list: its continent's (Kalimdor), the dungeon gold, Onyxia's Lair among the raids")
  local hy = HD.menu(HD.trail("d16597", NS.env(), host)[2], host)
  ok(line(hy, "Hyjal Summit") and line(hy, "Hyjal Summit").cur and line(hy, "The Barrow Deeps") and not line(hy, "Durotar"),
    "a raid on no continent: the places on none, itself gold")
  local nz = HD.menu({ text = "No zone", menu = "zones", level = "zone" }, host)
  eq(tops(nz), "Eastern Kingdoms, Kalimdor, Elsewhere", "no zone: World's list")
  ok(#HD.menu({ text = "x" }, host) == 0 and #HD.menu(nil, host) == 0, "a crumb with no menu: no list")
  local old = HD.menu({ text = "Eastern Kingdoms", menu = "continents", cont = 1415 }, host)
  eq(#old, #contList, "a crumb with only its menu word (no level) still gets its list")
end
-- cost: every list is read once (the zone records do not change); measured on the longest, World's
do
  -- counted, not timed (a wall-clock limit fails at random on a busy machine): the zone records are read once
  -- for the first list and never again; the times are a NOTE only
  local realZones, reads = NS.DB.zones, 0
  NS.DB.zones = function(...) reads = reads + 1 return realZones(...) end
  HD.forget()
  local t0 = os.clock()
  local big = HD.menu(m.crumbs[1], host)
  local cold, coldReads = (os.clock() - t0) * 1000, reads
  t0 = os.clock()
  for _ = 1, 10 do HD.menu(m.crumbs[1], host) end
  local warm = (os.clock() - t0) * 100
  NS.DB.zones = realZones
  ok(#big > 90 and coldReads == 1, "World's list (" .. #big .. " lines): the zone records are read once the first time (" .. coldReads .. ")")
  eq(reads - coldReads, 0, "and not again for the next ten lists")
  io.stderr:write(string.format("NOTE hubbar_test: World's list (%d lines) built in %.1f ms the first time, %.2f ms after\n", #big, cold, warm))
end
st:setZone("m1422", "pick")

-- a Kalimdor zone: the continent has no zone record of ours (the gap list, F13), so our map cannot show it; its crumb
-- opens Kalimdor's Compendium page instead (place 1414, the atlas; the S02 fix round)
local kz = nil
for _, key in ipairs({ "m1411", "m1413", "m1438" }) do
  if NS.DB.zone(key) and NS.WikiPlaceData.continentOf(key) == 1414 then kz = key break end
end
ok(kz ~= nil, "a Kalimdor zone is in the data (" .. tostring(kz) .. ")")
eq(NS.DB.zone("m1414"), nil, "Kalimdor (m1414) has no zone record of ours (the gap list, F13): the fact this case rests on")
st:setZone(kz, "pick")
m = HD.model(host)
eq(m.crumbs[2] and m.crumbs[2].text, "Kalimdor", "a Kalimdor zone: the continent crumb reads Kalimdor")
ok(m.crumbs[2].open == true and m.crumbs[2].zone == nil and type(m.crumbs[2].link) == "table"
  and m.crumbs[2].link.kind == "place" and m.crumbs[2].link.id == 1414,
  "Kalimdor's crumb: no map of ours, so a link to its page, place 1414")
eq(m.crumbs[2].menu, "continents", "and keeps its small arrow (the list of continents is S12's)")
eq(opens(m), "open,open,text", "World and Kalimdor can be pressed")
eq(m.crumbs[1].zone, "m947", "World stays our map (a map of ours beats a page)")

-- the host is asked: a host that says our map cannot show the world gets World's page (the atlas) instead
host.canOpenZone = function(key) return key ~= "m947" end
m = HD.model(host)
ok(m.crumbs[1].zone == nil and m.crumbs[1].link and m.crumbs[1].link.id == 947, "the host's answer decides: no map, so World's page")
host.canOpenZone = nil
-- neither a map nor a page: plain text (a Wiki that has no place pages)
local keepReg = Wiki.registered
Wiki.registered = function(kind) return kind ~= "place" and keepReg(kind) or nil end
m = HD.model(host)
ok(m.crumbs[2].open == false and m.crumbs[2].zone == nil and m.crumbs[2].link == nil, "no map and no page: Kalimdor is plain text")
Wiki.registered = keepReg

-- a dungeon on no continent's map takes its entrance's continent: Ragefire Chasm (entrance in Orgrimmar) > Kalimdor
if NS.DB.zone("m213") then
  st:setZone("m213", "pick")
  m = HD.model(host)
  eq(texts(m), "World > Kalimdor > Ragefire Chasm", "a dungeon: World > its entrance's continent > the dungeon")
end
-- a quest category is no place: no "About this zone"
if NS.DB.zone("s101") then
  st:setZone("s101", "pick")
  m = HD.model(host)
  eq(m.about, nil, "a quest category (Fishing, s101): no \"About this zone\"")
end

-- every shipped zone: no crumb before the last is dead (before the fix round: 26, every Kalimdor step)
local dead, deadEx, nz = 0, nil, 0
for k, v in pairs(NS.DB.zones()) do
  local key = type(k) == "string" and k or (type(v) == "table" and v.key) or v
  if type(key) == "string" then
    nz = nz + 1
    local tr = HD.trail(key, NS.env(), host)
    for i = 1, #tr - 1 do
      if not tr[i].open then dead = dead + 1 deadEx = deadEx or (key .. ": " .. tostring(tr[i].text)) end
    end
  end
end
ok(nz > 100, "the shipped zones were walked (" .. nz .. ")")
eq(dead, 0, "no dead crumb over the shipped zones (first: " .. tostring(deadEx) .. ")")

-- a continent's own map: World > Eastern Kingdoms; the world's own map: World alone
st:setZone("m1415", "pick")
m = HD.model(host)
eq(texts(m), "World > Eastern Kingdoms", "the continent's own map: two crumbs")
eq(opens(m), "open,text", "the continent is where you are")
st:setZone("m947", "pick")
m = HD.model(host)
eq(texts(m), "World", "the world's own map: one crumb")
eq(opens(m), "text", "and it is where you are")
-- no zone at all
st.zone = nil
m = HD.model(host)
eq(texts(m), "World > No zone", "no zone: World > No zone")
eq(m.about, nil, "no zone: no \"About this zone\"")
st:setZone("m1422", "pick")

---------------------------------------------------------------------------------------------------------------
-- 2. On a page
---------------------------------------------------------------------------------------------------------------
Wiki.open("place", 1422)
st:setView("wiki")
m = HD.model(host)
eq(m.where, "page", "on a page: where is \"page\"")
local bc = Wiki.breadcrumb()
local want = {}
for i, c in ipairs(bc) do want[i] = tostring(c.text) end
eq(texts(m), table.concat(want, " > "), "on a page: the crumbs are Wiki.breadcrumb() unchanged")
ok(#m.crumbs >= 2 and m.crumbs[1].link and m.crumbs[1].link.kind == bc[1].kind, "an earlier step is a link to its page")
ok(m.crumbs[#m.crumbs].current == true and m.crumbs[#m.crumbs].open == false and m.crumbs[#m.crumbs].link == nil, "the page itself is not a link")
ok(type(m.map) == "table" and m.map.label == "Map", "on a page: \"Map\"")
eq(m.about, nil, "on a page: no \"About this zone\"")
eq(m.hint, "Search", "on a page: the small box's empty text")
eq(m.box, "small", "on a page: the small box")
-- (S12) a page's crumbs that name a place get the same lists, each line that place's PAGE (a page stays a page); a
-- crumb that is no place (the section) gets no arrow
do
  local cont, cur = nil, m.crumbs[#m.crumbs]
  for _, c in ipairs(m.crumbs) do if c.level == "continent" then cont = c end end
  ok(m.crumbs[1].menu == nil, "on a page: the section's crumb (" .. tostring(m.crumbs[1].text) .. ") is no place: no arrow")
  ok(cont and cont.text == "Eastern Kingdoms" and cont.menu == "continents", "on a page: the continent's crumb has its list")
  ok(cur.menu == "zones" and cur.key == "m1422" and cur.here == "m1422", "on a page: the zone's own page has its list, itself gold")
  local ls = HD.menu(cur, host)
  local wpl, strat, anyZone = nil, nil, false
  for _, l in ipairs(ls) do
    if l.text == "Western Plaguelands" then wpl = l end
    if l.text == "Stratholme" then strat = l end
    if l.zone then anyZone = true end
  end
  ok(not anyZone, "on a page: no line moves the map")
  ok(wpl and wpl.cur and wpl.link and wpl.link.kind == "place" and wpl.link.id == 1422, "on a page: the zone's line is its place page, gold")
  ok(strat and strat.link and strat.link.kind == "dungeon" and strat.link.id == "m317", "on a page: a dungeon's line is its dungeon page")
  Wiki.open("creature", 1535)
  local mc = HD.model(host)
  local arrows = 0
  for _, c in ipairs(mc.crumbs) do if c.menu then arrows = arrows + 1 end end
  eq(arrows, 0, "a creature's page: no crumb is a place, no arrow")
  Wiki.open("place", 1422)
end

---------------------------------------------------------------------------------------------------------------
-- 3. On a view
---------------------------------------------------------------------------------------------------------------
for key, title in pairs({ search = "Search", all = "All quests", level = "At my level" }) do
  st.view = key
  m = HD.model(host)
  ok(m.where == "view" and texts(m) == title and m.crumbs[1].open == false, "on the view " .. key .. ": one crumb, " .. title)
  ok(type(m.map) == "table" and m.about == nil and m.box == "small", "on the view " .. key .. ": \"Map\" back, the small box")
end
st:setView("zone")

---------------------------------------------------------------------------------------------------------------
-- 4. Back and Forward: exactly as NS.Hub says, through a journey with the hub on
---------------------------------------------------------------------------------------------------------------
Wiki.reset()
Hub.set(true)
local function agree(what)
  local mm = HD.model(host)
  ok(mm.canBack == Hub.canBack() and mm.canForward == Hub.canForward(),
    what .. ": Back " .. tostring(mm.canBack) .. ", Forward " .. tostring(mm.canForward) .. " as Hub says")
  return mm
end
m = agree("the map, first")
ok(m.canBack == false and m.canForward == false, "the map with no history: Back and Forward dark")
Hub.go("hub")
m = agree("the map in the history")
Hub.go("creature", 1535)
m = agree("a page")
ok(m.where == "page" and m.canBack == true and m.canForward == false, "a page after the map: Back lit, Forward dark")
Hub.back()
m = agree("Back to the map")
ok(m.where == "hub" and m.canForward == true, "back on the map: Forward lit")
Hub.forward()
m = agree("Forward to the page")
ok(m.canForward == false, "Forward again: dark")
st:setView("search")
m = agree("a view")
ok(m.where == "view" and m.canForward == false and m.canBack == true, "on a view: Back lit (it shows the history's entry), Forward dark")
Hub.back()
m = agree("Back from the view")
eq(m.where, "page", "Back from the view shows the page again")
Hub.set(false)
m = agree("the hub off")

-- with no NS.Hub at all: the map, nothing lit, nothing raised
local keep = NS.Hub
NS.Hub = nil
local okM, mm = pcall(HD.model, host)
NS.Hub = keep
ok(okM and mm.where == "hub" and mm.canBack == false and mm.canForward == false, "no NS.Hub: the map's bar, nothing lit")
local okN, mn = pcall(HD.model, nil)
ok(okN and type(mn) == "table" and type(mn.crumbs) == "table", "no host: a model all the same")

t.done("hubbar_test")
