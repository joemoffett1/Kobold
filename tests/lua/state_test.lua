-- State.lua alone (W1, 2026-11-19; notes/window.md section 11): the window's state and its commands, loaded with no
-- frame, no client and no data. Each command's fields and the scopes it says changed; following the character
-- (review R1); the search and the marker filter (R17); the filter's ids worked out from the giver keys.
--   luajit tests/lua/state_test.lua KoboldsCandle
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local pass, fail = 0, 0
local function ok(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
end

CreateFrame, UIParent, C_Timer = nil, nil, nil
KoboldsCandleNS = {}
local NS = KoboldsCandleNS
local chunk = assert(loadfile(dir .. "/State.lua"))
local loaded, err = pcall(chunk)
ok(loaded and type(NS.State) == "table", "State.lua loads with no frame and no client: " .. tostring(err))
local State = NS.State

-- a stand-in View.markers: three givers, two of them close (a merged marker would hold both)
local markersAsked = 0
NS.View = { markers = function(zone, env, opts)
  markersAsked = markersAsked + 1
  if zone ~= "m1" then return {} end
  return {
    { key = "g1", keys = { "g1" }, ids = { 11, 12 } },
    { key = "g2", keys = { "g2" }, ids = { 21 } },
    { key = "g3", keys = { "g3" }, ids = { 31, 32, 33 } },
  }
end }

local function keys(t) local o = {} for k in pairs(t or {}) do o[#o + 1] = k end table.sort(o) return table.concat(o, ",") end

local saved = {}
local s = State.new({ save = function(k) saved[#saved + 1] = k end, zoneOk = function(k) return k == "m1" or k == "m2" end })
local got = {}
s:listen(function(sc) got[#got + 1] = keys(sc) end)
ok(s.zone == false and s.find == "" and s.folded.elsewhere == true and s.picked == false, "a new state: no zone, no search, elsewhere folded")

-- start: no signal, nothing saved
s:start("m1")
ok(s.zone == "m1" and #got == 0 and #saved == 0, "start sets the zone quietly")

-- setZone: pick clears the search and the filter, is remembered as picked, saves the zone
s.find, s.filter = "boar", { key = "g1", keys = { "g1" } }
s:setZone("m2")
ok(s.zone == "m2" and s.find == "" and s.filter == false and s.picked == true and saved[1] == "m2", "a pick clears the search and the filter")
ok(got[#got] == "box,chrome,find,list,map,marks,picker", "and says map, marks, list, box, chrome, picker, find (" .. got[#got] .. ")")
-- follow keeps the search and is not a pick
s.picked = false
s.find = "boar"
s:setZone("m1", "follow")
ok(s.zone == "m1" and s.find == "boar" and s.picked == false, "following keeps the search and is no pick")
ok(not got[#got]:find("find", 1, true), "and does not say find")
-- R1: follow only when the player has not picked since the last zone event
s.picked = true
ok(s:follow("m2") == nil and s.zone == "m1", "picked: follow does nothing")
s:zoneEvent()
ok(s.picked == false, "a zone event forgets the pick")
ok(s:follow("m2", function(k) return false end) == nil and s.zone == "m1", "a zone without quests is not followed")
ok(s:follow("m2", function(k) return true end) ~= nil and s.zone == "m2", "follow moves to the character's zone")
ok(s:follow("m2") == nil, "already there: nothing")

-- openQuest: another zone moves the view (kept search, a pick) with ONE signal
s:setZone("m1")
s.find = "claw"
local n = #got
s:openQuest(5, "m2")
ok(s.zone == "m2" and s.sel == 5 and s.open == true and s.find == "claw" and s.picked == true, "a quest of another zone: its zone, the search kept")
ok(#got == n + 1 and got[#got]:find("map", 1, true) and got[#got]:find("box", 1, true), "one signal (" .. tostring(got[#got]) .. ")")
s:openQuest(6, "m9")
ok(s.zone == "m2" and s.sel == 6, "a zone Candle does not know: the zone stays")
ok(got[#got] == "box,marks", "a quest of this zone says box and marks (" .. got[#got] .. ")")
s.chainAll = true
s:openQuest(6)
ok(s.chainAll == true, "the same quest keeps its unfolded chain")
s:openQuest(7)
ok(s.chainAll == false, "another quest folds it")
s:back()
ok(s.open == false and got[#got] == "box,listPlace,marks", "Back: the list placed again, no list build (" .. got[#got] .. ")")

-- the search
s:filterMarker({ key = "g1", keys = { "g1", "g2" }, ids = { 11, 12, 21 }, name = "Gornek", givers = { "Gornek", "Zuni" } })
s:setFind("  wolves  ")
ok(s.find == "wolves" and s.filter == false and s.listOff == 0, "a search is trimmed and clears the marker filter")
ok(got[#got] == "box,find,list,marks", "and says list, box, marks, find (" .. got[#got] .. ")")
s:setAll(true)
ok(s.all == true and got[#got] == "list", "Show done: the list only")

-- review fixes (2026-11-19, the window review WN7 / WN8 / WN13 d, the maps review MT9)
do
  local t = State.new({ zoneOk = function() return true end })
  local sigs = {}
  t:listen(function(sc) sigs[#sigs + 1] = keys(sc) end)
  t:start("m1")
  -- MT9: typing with no quest open and no filter does not repaint the map's marks; it does when one goes
  t:setFind("wol")
  ok(sigs[#sigs] == "box,find,list", "MT9: a search with nothing open says no marks (" .. sigs[#sigs] .. ")")
  t:openQuest(5)
  t:setFind("wolf")
  ok(sigs[#sigs] == "box,find,list,marks", "MT9: a search that closes a quest says marks (" .. sigs[#sigs] .. ")")
  t.filter = { key = "g1", keys = { "g1" } }
  t:setFind("wolves")
  ok(sigs[#sigs]:find("marks", 1, true) ~= nil, "MT9: a search that drops a marker filter says marks")
  -- WN8: every pick tells the search box, even when the state's search is already empty (a search still waiting for
  -- the next key is not in the state yet)
  t.find = ""
  t:setZone("m2", "pick")
  ok(sigs[#sigs]:find("find", 1, true) ~= nil, "WN8: a pick says find with an empty search (" .. sigs[#sigs] .. ")")
  t:setZone("m1", "map")
  ok(sigs[#sigs]:find("find", 1, true) ~= nil, "WN8: so does a click on the map")
  t:setZone("m2", "follow")
  ok(not sigs[#sigs]:find("find", 1, true), "WN8: a follow does not")
  -- WN13 d: openQuest into another zone is one signal, and the listeners are still there afterwards
  local n0 = #sigs
  t:openQuest(9, "m3")
  ok(#sigs == n0 + 1 and t.zone == "m3" and #rawget(t, "_fns") == 1, "WN13 d: one signal, the listener kept")
  -- WN7: a zone event does not close a quest box the player opened; the keys (force) go to the character all the same
  t:zoneEvent()
  ok(t.picked == false and t.open == true, "WN7: a zone event forgets the pick, the box stays open")
  ok(t:follow("m4", function() return true end) == nil and t.zone == "m3" and t.open == true and t.sel == 9,
    "WN7: a follow does not move off an open quest")
  t:back()
  ok(t:follow("m4", function() return true end) ~= nil and t.zone == "m4", "WN7: after Back the follow moves again")
  t:openQuest(10)
  t:zoneEvent()
  ok(t:follow("m1", function() return true end, true) ~= nil and t.zone == "m1" and t.open == false,
    "WN7: a forced follow (the keys) goes to the character's zone")
end

-- the marker filter keeps the giver keys and the mark's own ids (review MT8); a mark without ids has them worked out
-- from its keys every time
s:setZone("m1")
s:filterMarker({ key = "g1", keys = { "g1", "g2" }, ids = { 11, 12, 21 }, name = "Gornek", givers = { "Gornek", "Zuni" } })
ok(s.filter.key == "g1" and #s.filter.keys == 2 and s.filterName == "Gornek and 1 other", "the filter: keys and name")
local ids = s:filterIds({})
ok(keys(ids) == "11,12,21", "its ids: the mark's own (" .. keys(ids) .. ")")
s:filterMarker({ key = "g1", keys = { "g1", "g2" }, ids = { 12 }, name = "Gornek", givers = { "Gornek", "Zuni" } })
ok(keys(s:filterIds({})) == "12", "MT8: a mark that shows only some of its people's quests lists exactly those ("
  .. keys(s:filterIds({})) .. ")")
s:filterMarker({ key = "g1", keys = { "g1", "g2" }, name = "Gornek", givers = { "Gornek", "Zuni" } })
ok(s.filter.ids == nil and keys(s:filterIds({})) == "11,12,21", "a mark without ids: worked out from its givers' markers")
s:filterMarker({ key = "g3", ids = { 31 }, name = "Mok", givers = { "Mok" } })
ok(s.open == true and s.sel == 31 and s.filterName == "Mok", "a marker with one quest opens it")
ok(keys(s:filterIds({})) == "31", "a marker without keys keeps its own key and its own ids (the view has 31, 32, 33 now)")
s:filterMarker({ key = "g3", name = "Mok", givers = { "Mok" } })
ok(keys(s:filterIds({})) == "31,32,33", "a marker without keys or ids: worked out again from its own key")
s.filter = { key = "gone", keys = { "gone" } }
ok(s:filterIds({}) == nil and s.filter == false, "a filter whose givers left the map is dropped")
s:filterMarker(nil)
ok(s.filter == false and s.filterName == false and got[#got] == "box,list,marks", "show all")

-- scrolling and folding
s.listOff = 0
s:scrollList(-1, 100)
ok(s.listOff == 100 and got[#got] == "listPlace", "a wheel notch on the list: listPlace only")
s:scrollList(5, 100)
ok(s.listOff == 0, "never above the top")
s:scrollBox(-2, 48)
ok(s.boxOff == 96 and got[#got] == "boxScroll", "a wheel notch on the box: boxScroll only")
s:toggleFold("elsewhere")
ok(s.folded.elsewhere == false and got[#got] == "list", "unfold a section")
ok(s:toggleFold("find") == nil, "the search results cannot be folded")
-- the elsewhere section's zone groups (LIST): each folds by itself, the section's own fold untouched
ok(State.groupFold("m1426") == "elsewhere:m1426", "a group's fold key")
ok(s:groupFolded("m1426") == false, "a group starts unfolded")
s:toggleGroup("m1426")
ok(s.folded["elsewhere:m1426"] == true and s:groupFolded("m1426") and got[#got] == "list", "fold one group: the list is built again")
ok(s:groupFolded("d717") == false and s.folded.elsewhere == false, "the other groups and the section keep theirs")
s:toggleGroup("m1426")
ok(s:groupFolded("m1426") == false, "and unfold it")
ok(s:toggleGroup(nil) == nil, "no group key: nothing")
ok(State.new().folded.elsewhere == true, "the section itself starts folded")
s:togglePicker()
ok(s.picker == true and got[#got] == "picker", "the picker opens")
s:scrollPicker(-1)
ok(s.pickOff == 66, "and scrolls")
s:closePicker()
ok(s.picker == false, "and closes")
ok(s:closePicker() == nil, "closing a closed picker says nothing")
-- More details: the host's setting, else the state's own
ok(s:isMore() == false, "More details off")
s:toggleMore()
ok(s:isMore() == true and s.boxOff == 0 and got[#got] == "box", "More details on, the box built again")
local hostMore = false
local h = State.new({ more = function() return hostMore end, setMore = function(v) hostMore = v end })
h:toggleMore()
ok(hostMore == true and h:isMore() == true and h.moreOn == false, "with a host's setting, the host keeps it")

-- two states never share a field
local a, b = State.new(), State.new()
a:setZone("m1"); a.folded.elsewhere = false
ok(b.zone == false and b.folded.elsewhere == true, "two states are independent")
ok(type(State.all()) == "table" and State.all().map and State.all().picker, "State.all names every scope")
ok(markersAsked >= 3, "the filter asks View.markers each time (" .. markersAsked .. ")")

-- LIST2 (notes/own-window-plan.md 4.2b): the quest under the mouse, its own scope and nothing else
do
  local hs = State.new()
  local heard = {}
  hs:listen(function(sc) heard[#heard + 1] = keys(sc) end)
  ok(hs.hover == false, "LIST2: hover starts false")
  local sc = hs:setHover(356)
  ok(hs.hover == 356 and #heard == 1 and heard[1] == "hover" and sc and sc.hover == true,
    "LIST2: setHover(id): the field, and ONLY the scope hover (" .. tostring(heard[1]) .. ")")
  ok(hs:setHover(356) == nil and #heard == 1, "LIST2: the same quest again: no signal")
  hs:setHover(844)
  ok(hs.hover == 844 and #heard == 2 and heard[2] == "hover", "LIST2: another quest: hover again")
  hs:setHover(false)
  ok(hs.hover == false and #heard == 3 and heard[3] == "hover", "LIST2: setHover(false): cleared, hover")
  ok(hs:setHover(nil) == nil and hs:setHover("356") == nil and hs.hover == false and #heard == 3,
    "LIST2: nil or a non-number is false: nothing changed, no signal")
  ok(State.all().hover == nil, "LIST2: hover is not one of the scopes a full paint names")
  local zs = State.new()
  zs:setHover(11)
  zs:setZone("m1")
  ok(zs.hover == 11, "LIST2: other commands leave hover alone (the mouse is where it is)")
end

-- MAPWIN (2026-11-20): the dungeon's map shown in place of the zone's
do
  local ds = State.new()
  local heard = {}
  ds:listen(function(sc) heard[#heard + 1] = keys(sc) end)
  ds:start("m1")
  ok(ds.instance == false and ds:instanceMap() == nil, "mapwin: no dungeon at first")
  ok(ds:setInstance(nil) == nil and #heard == 0, "mapwin: none to none: no signal")
  ok(ds:setInstance({ map = "x" }) == nil and ds.instance == false, "mapwin: a junk table is none")
  local sc = ds:setInstance({ map = 291, name = "The Deadmines", floors = { { map = 291, name = "Upper" }, { map = 292, name = "Lower" }, { name = "bad" } }, floor = 7 })
  ok(sc and keys(sc) == "chrome,map,marks" and ds.zone == "m1", "mapwin: setInstance signals map, marks, chrome; the zone stays")
  ok(#ds.instance.floors == 2 and ds.instance.floor == 2 and ds:instanceMap() == 292, "mapwin: floors copied (a bad one dropped), the floor clamped")
  ok(ds:setInstance({ map = 291, floors = { { map = 291 }, { map = 292 } }, floor = 2 }) == nil, "mapwin: the same again: no signal")
  ok(ds:setFloor() and ds.instance.floor == 1 and ds:instanceMap() == 291, "mapwin: setFloor() goes to the next floor, wrapping")
  ok(ds:setFloor(1) == nil, "mapwin: the floor shown: no signal")
  ds:setZone("m2", "follow")
  ok(ds.instance ~= false, "mapwin: a follow keeps the dungeon")
  ds:setZone("m1", "pick")
  ok(ds.instance == false, "mapwin: a zone picked leaves it")
  ds:setInstance({ map = 5 })
  ok(ds:setFloor() == nil and ds:instanceMap() == 5, "mapwin: one floor: no floor to change, its own map")
  ds:openQuest(11, "m2")
  ok(ds.instance == false, "mapwin: a quest of another zone opened leaves it")
  ds:setInstance({ map = 5 })
  heard = {}
  local fsc = ds:fresh()
  ok(ds.instance == false and fsc.map == true, "mapwin: fresh drops it and signals the map")
  ok(ds:fresh().map == nil, "mapwin: fresh without one does not signal the map (as before)")
end

-- ART (2026-11-20): the client's own map tiles of an original dungeon: inside one (an art instance), or its zone picked
do
  local ART = { m291 = { key = "deadmines", name = "The Deadmines", floors = 2 }, m302 = { key = "monastery", name = "Scarlet Monastery", floors = 4 },
    m213 = { key = "ragefire", name = "Ragefire Chasm", floors = 1 } }
  local as = State.new({ artFor = function(k) return ART[k] end })
  local heard = {}
  as:listen(function(sc) heard[#heard + 1] = keys(sc) end)
  as:start("m1")
  ok(as:artNow() == nil and as:setFloor() == nil, "art: a zone without art: no art, no floor to change")
  as:setZone("m302", "pick")
  local a = as:artNow()
  ok(a and a.art == "monastery" and a.n == 4 and a.floor == 1 and a.zoneKey == "m302" and a.inside == false,
    "art: a dungeon zone picked: its art, floor 1, not inside")
  heard = {}
  local sc = as:setFloor(3)
  ok(sc and keys(sc) == "chrome,map,marks" and as:artNow().floor == 3 and as:artFloor("monastery") == 3, "art: floor 3 chosen (map, marks, chrome)")
  ok(as:setFloor(3) == nil, "art: the floor shown: no signal")
  ok(as:setFloor() and as:artNow().floor == 4 and as:setFloor() and as:artNow().floor == 1, "art: the next floor wraps after the last")
  as:setFloor(3)
  as:setZone("m1", "pick")
  ok(as:artNow() == nil, "art: another zone: no art")
  as:setZone("m302", "pick")
  ok(as:artNow().floor == 3, "art: back to the dungeon: the floor last chosen there (this session)")
  as:setZone("m213", "pick")
  ok(as:artNow().n == 1 and as:setFloor() == nil, "art: one floor: no floor to change")
  -- inside: an art instance; the zone stays as the host sets it
  as:setZone("m1", "pick")
  heard = {}
  sc = as:setInstance({ art = "deadmines", name = "The Deadmines", floors = 2, zoneKey = "m291", back = "m1" })
  ok(sc and keys(sc) == "chrome,map,marks" and as.instance.art == "deadmines" and as:instanceMap() == nil,
    "art: setInstance with an art: map, marks, chrome; no uiMapID")
  a = as:artNow()
  ok(a and a.inside == true and a.art == "deadmines" and a.floor == 1 and a.back == "m1" and a.zoneKey == "m291",
    "art: artNow gives the instance's art, floor 1, with the zone to go back to")
  ok(as:setInstance({ art = "deadmines", name = "The Deadmines", floors = 2, zoneKey = "m291" }) == nil, "art: the same again: no signal")
  ok(as:setFloor() and as.instance.floor == 2 and as:artFloor("deadmines") == 2, "art: the floor chip on the instance's art")
  as:setZone("m291", "follow")
  ok(as.instance ~= false and as:artNow().inside == true, "art: a follow keeps it")
  as:setInstance(nil)
  ok(as.instance == false and as:artNow().art == "deadmines" and as:artNow().inside == false and as:artNow().floor == 2,
    "art: left: the zone's own art (picked view), the floor remembered")
  as:setInstance({ art = "deadmines", floors = 2, zoneKey = "m291" })
  ok(as.instance.floor == 2, "art: in again this session: the floor last chosen")
  as:setZone("m1", "pick")
  ok(as.instance == false and as:artNow() == nil, "art: a zone picked leaves it")
  as:setInstance({ art = "deadmines", floors = 2 })
  as:fresh()
  ok(as.instance == false, "art: fresh drops it")
  ok(as:setInstance({ art = "", floors = 2 }) == nil and as.instance == false, "art: an empty key is none")
  -- a game map of a dungeon beats the zone's art
  as:setZone("m291", "pick")
  as:setInstance({ map = 291, floors = { { map = 291 } } })
  ok(as:artNow() == nil and as:instanceMap() == 291, "art: a game map held: no art")
  -- a raising or junk provider
  local bs = State.new({ artFor = function() error("x") end })
  bs:start("m291")
  ok(bs:artNow() == nil, "art: a provider that raises: no art")
  local cs = State.new({ artFor = function() return { name = "no key" } end })
  cs:start("m291")
  ok(cs:artNow() == nil and State.new():artNow() == nil, "art: an answer without a key, or no provider: no art")
end

-- wave C SHELL (2026-11-21): views, the search view, the zone list's filter and jumps
do
  local heard = {}
  local sv = nil
  local vs = State.new({ searchView = function() return sv end })
  vs:listen(function(sc) heard[#heard + 1] = keys(sc) end)
  vs:start("m1")
  ok(vs.view == "zone" and vs.viewBack == false and vs.pickFind == "", "views: a new state shows the zone view")
  ok(State.all().view == true, "views: a full paint names the view scope")
  ok(vs:setView("zone") == nil, "views: the view shown again: no signal")
  local sc = vs:setView("table")
  ok(sc and keys(sc) == "chrome,view" and vs.view == "table", "views: setView says view and chrome")
  ok(vs:setView("") == nil and vs:setView(nil) == nil and vs.view == "table", "views: no key: nothing")
  -- no search view registered: a search filters (the view stays)
  vs:setFind("boar")
  ok(vs.view == "table" and vs.viewBack == false and not heard[#heard]:find("view", 1, true), "views: without a search view the view stays")
  vs:setFind("")
  -- with one
  sv = "search"
  sc = vs:setFind("boar")
  ok(vs.view == "search" and vs.viewBack == "table" and sc.view and sc.chrome, "views: a search shows the search view, remembers the one before")
  vs:setFind("boars")
  ok(vs.view == "search" and vs.viewBack == "table", "views: more letters: still there, the same view to go back to")
  sc = vs:setFind("  ")
  ok(vs.view == "table" and vs.viewBack == false and sc.view, "views: cleared: back to the view before")
  vs:setView("search")
  vs:setFind("x")
  vs:setFind("")
  ok(vs.view == "table", "views: the search view chosen by hand, cleared: the view it was chosen from (S7)")
  vs:setView("zone")
  vs:setView("search")
  vs:setFind("x")
  vs:setFind("")
  ok(vs.view == "zone", "views: the search view chosen by hand from the zone view, cleared: the zone view")
  -- review S7: All quests, a search, the All quests chip, the Search chip, the text cleared: All quests again
  vs:setView("table")
  vs:setFind("boar")
  ok(vs.view == "search" and vs.viewBack == "table", "S7: a search from the table")
  vs:setView("table")
  ok(vs.view == "table" and vs.viewBack == false and vs.find == "boar", "S7: back to the table by its chip, the text kept")
  vs:setView("search")
  ok(vs.viewBack == "table", "S7: the Search chip remembers the table")
  vs:setFind("")
  ok(vs.view == "table", "S7: the text cleared: the table, not the zone view")
  vs:setView("zone")
  -- a pick shows the zone view; a follow does not
  vs:setView("table")
  vs:setZone("m2", "follow")
  ok(vs.view == "table", "views: a follow leaves the view alone")
  sc = vs:setZone("m1", "pick")
  ok(vs.view == "zone" and sc.view == true, "views: a zone picked shows the zone view")
  vs:setView("table")
  vs:openQuest(11, "m2")
  ok(vs.view == "table" and vs.open == true and vs.zone == "m2", "views: a quest opened from a view: the view stays, the zone moves quietly")
  -- fresh: the zone view
  sc = vs:fresh()
  ok(vs.view == "zone" and vs.viewBack == false and sc.view == true, "views: fresh shows the zone view")
  ok(vs:fresh().view == nil, "views: fresh in the zone view: no view signal")
  -- the zone list's filter and jumps
  vs:togglePicker()
  ok(vs.picker == true and vs.pickFind == "", "picker: opens with an empty filter")
  sc = vs:setPickFind(" dun ")
  ok(sc and keys(sc) == "picker" and vs.pickFind == "dun" and vs.pickOff == 0, "picker: the filter text, trimmed, the list at its top")
  ok(vs:setPickFind("dun") == nil, "picker: the same text: no signal")
  sc = vs:setPickOff(88)
  ok(sc and vs.pickOff == 88 and vs:setPickOff(88) == nil, "picker: a jump sets the offset once")
  vs:setPickOff(-5)
  ok(vs.pickOff == 0, "picker: never below 0")
  vs:closePicker()
  vs:togglePicker()
  ok(vs.pickFind == "", "picker: opened again: the filter cleared")
  local bad = State.new({ searchView = function() error("x") end })
  bad:start("m1")
  bad:setFind("a")
  ok(bad.view == "zone", "views: a raising searchView is none")
end

-- review S1 / S2 (2026-11-21): opts.asked hears every command that asks for something, before it runs, even when
-- it changes nothing; a mark's filter shows the zone view
do
  local asks = {}
  local as = State.new({ asked = function(kind, a, b) asks[#asks + 1] = kind .. ":" .. tostring(a) .. (b and (":" .. tostring(b)) or "") end,
    zoneOk = function() return true end })
  as:start("m1")
  as:setView("zone")
  ok(asks[1] == "view:zone", "asked: the view shown again is still an ask (" .. tostring(asks[1]) .. ")")
  as:setView("table")
  as:setView("table")
  ok(asks[2] == "view:table" and asks[3] == "view:table", "asked: each setView, the same key too")
  as:openQuest(11, "m2")
  ok(asks[4] == "quest:11:m2", "asked: a quest opened, with its zone (" .. tostring(asks[4]) .. ")")
  as:setZone("m1", "pick"); as:setZone("m2", "map"); as:setZone("m1", "follow"); as:setZone("m2", "open")
  ok(asks[5] == "zone:m1" and asks[6] == "zone:m2" and asks[7] == nil, "asked: a pick and a map click, never a follow or a quiet open")
  as:setFind(" boar ")
  ok(asks[7] == "find:boar", "asked: a search text, trimmed (" .. tostring(asks[7]) .. ")")
  as:setView("table")
  local before = #asks
  local mk = { key = "g1", keys = { "g1" }, ids = { 11, 12 }, name = "Gornek", givers = { "Gornek" } }
  local sc = as:filterMarker(mk)
  ok(asks[before + 1] == "marker:" .. tostring(mk), "asked: a mark's filter")
  ok(as.view == "zone" and sc.view == true and sc.chrome == true, "S2: a mark's filter shows the zone view (it lists there)")
  sc = as:filterMarker(nil)
  ok(#asks == before + 1 and sc.view == nil, "asked: showing all is no ask and leaves the view")
  local raising = State.new({ asked = function() error("x") end })
  raising:start("m1")
  ok(raising:setView("table") ~= nil and raising.view == "table", "asked: a raising listener changes nothing")
end

io.stdout:write(string.format("state_test: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
