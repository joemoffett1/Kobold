-- The strip of one line under the hub's map: the legend, the map's notes, the coordinates and the buttons Floor,
-- Marks, Zoom and Full screen (slice S09 of the one-window plan, ticket M1-068, 2026-12-13; moved OFF the map on
-- 2026-12-14 after the owner saw the hub in game: "Having buttons on top of the map as well is an issue";
-- notes/hub-map-tools.md). The whole addon in .toc order, the hub switched on, Candle's real window (the seams: the
-- mapTools holder at NS.Hub.rects' `tools`, NS.Window.marksMenu(show, anchor, onClose, up), NS.Window.mapFoot(), the
-- coordinates in NS.Window.view.coords, the floor in NS.Window.view.floor).
--   Part A, on the shared stand-in client: what each button does, the popup way, every anchor, the coordinates, the
--   notes, the floor.
--   Part B, on the stand-in with REAL geometry (picture_client.lua): the strip is under the map and over the shelf;
--   NOTHING of ours lies over the map's box (no click of ours there, no text of the map's foot, no chip); the wheel
--   over the strip does not reach the map; the parts never overlap at any width and give way in the stated order;
--   a long note is cut and read whole in its tooltip; the Marks menu opens upward and stays inside the window; in
--   full screen the strip stays under the map; the shelf's box ends at the window's inner bottom edge.
-- Nothing here has been seen in game.
--   luajit tests/lua/hubmaptools_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq
local function isTable(x) return type(x) == "table" end

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

-- did the point list of a region name rel as its anchor? (point: the region's own point; relPoint: rel's)
local function anchoredTo(region, rel, point, relPoint)
  local list = rawget(region, "points")
  if type(list) ~= "table" then list = { rawget(region, "point") } end
  for _, p in ipairs(list) do
    if p[2] == rel and (point == nil or p[1] == point) and (relPoint == nil or p[3] == relPoint) then return true, p end
  end
  return false
end
local function pressOf(b) b.scripts.OnClick(b, "LeftButton") end
local TWO_FLOORS = { name = "A stand-in dungeon", floor = 1, floors = { { name = "Upper", map = 291 }, { name = "Lower", map = 292 } } }

---------------------------------------------------------------------------------------------------------------
-- Part A
---------------------------------------------------------------------------------------------------------------
local NS
do
  local S = client.defaultState()
  client.install(S)
  _G.UISpecialFrames = {}
  local loaded, err = pcall(client.load, dir, files)
  ok(loaded, "every file loads in .toc order: " .. tostring(err))
  client.login()
  NS = KoboldsCandleNS
  UIParent:SetSize(1360, 880)              -- a screen to go full screen on (NS.Window.screenSize reads UIParent)
end
local W, Hub, T, Sk = NS.Window, NS.Hub, NS.HubMapTools, NS.Skin

ok(T.STUB == nil, "HubMapTools is no stub any more")
ok(isTable(Hub.slots().mapTools) and Hub.slots().mapTools.build == T.def.build, "the slot \"mapTools\" is registered at load")
eq(#T.LEGEND, 4, "the legend has four entries")
local words = {}
for i, e in ipairs(T.LEGEND) do words[i] = e.word end
eq(table.concat(words, ", "), "take, hard for you, repeatable, hand in", "the legend's words, in the mock-up's order")

Hub.set(true)
client.slash("look")
client.run(0.3)
local f = W.frame()
ok(f and f:IsShown(), "the window is open with the hub on")
local holder = type(W.hubHolder) == "function" and W.hubHolder("mapTools") or nil
local root, o
if holder then
  for _, fr in ipairs(client.frames) do
    if fr.parent == holder and T.parts(fr) then root = fr end
  end
  ok(root ~= nil, "the slot was built into the window's mapTools holder")
end
ok(holder ~= nil and root ~= nil, "the window has the strip's holder (NS.Window.hubHolder)")
if not root then
  holder = CreateFrame("Frame", nil, UIParent)
  root = T.def.build(holder, Hub.host())
  T.def.layout(root, 738, 28)
  T.def.paint(root, nil, nil)
end
o = T.parts(root)
ok(o ~= nil, "the built frame's parts are readable (HubMapTools.parts)")
local b = W.built()

-- where the strip is: the body's child under the map's box, never the map box's child
ok(holder.parent == b.body and holder.parent ~= b.mapArea, "the strip's holder is the body's child, not the map box's")
do
  local R = W.view.hubRects
  ok(isTable(R) and isTable(R.tools) and holder.width == R.tools.w and holder.height == R.tools.h and R.tools.h == Hub.SIZE.strip,
    "the holder has NS.Hub.rects' tools rectangle: as wide as the map, " .. tostring(Hub.SIZE.strip) .. " high (" .. tostring(holder.width) .. " x " .. tostring(holder.height) .. ")")
  ok(R.tools.w == R.map.w and R.tools.y == R.map.y + R.map.h, "it starts where the map's box ends")
end

-- the mouse: the strip takes it (and the wheel) on its empty parts, so neither reaches a zoomed map under it
eq(root.mouse, true, "the strip's own frame takes the mouse")
ok(type(root.scripts.OnMouseWheel) == "function", "the strip takes the wheel, with a handler that does nothing")
do
  local z0 = W.view.zoom and W.view.zoom.zoom or 1
  root.scripts.OnMouseWheel(root, 1)
  root.scripts.OnMouseWheel(root, -1)
  client.run(0.2)
  eq(W.view.zoom and W.view.zoom.zoom or 1, z0, "the wheel over the strip does not zoom the map")
end
local marksMouse = true
for _, e in ipairs(o.entries) do if e.mark.frame.mouse ~= false then marksMouse = false end end
ok(marksMouse, "the legend's marks take no mouse (the legend's own frame shows its tooltip)")
ok(o.marksB.mouse == true and o.zoomB.mouse == true and o.fullB.mouse == true and o.floorB.mouse == true, "Marks, Zoom, Full screen and Floor take the mouse")
local clickScripts = 0
for _, fr in ipairs({ root, o.legend, o.legendEnd, o.noteHit }) do
  for _, k in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick", "OnDragStart" }) do
    if fr.scripts[k] then clickScripts = clickScripts + 1 end
  end
end
eq(clickScripts, 0, "no click script on the frames that are not buttons")

-- the buttons' labels and order: from the strip's right end leftward Full screen, Zoom, Marks (each anchored to the
-- one before it, all on the strip's middle line)
eq(o.marksB and Sk.state[o.marksB].fs.text, "Marks", "a button reads Marks")
eq(Sk.state[o.zoomB].fs.text, "Zoom", "Zoom reads Zoom on the whole map")
eq(Sk.state[o.fullB].fs.text, "Full screen", "Full screen reads Full screen")
ok(anchoredTo(Sk.state[o.fullB].fs, root, "RIGHT", "RIGHT"), "Full screen sits at the strip's right end, on its middle line")
ok(anchoredTo(Sk.state[o.zoomB].fs, o.fullB, "RIGHT", "LEFT"), "Zoom is anchored to Full screen's left edge")
ok(anchoredTo(Sk.state[o.marksB].fs, o.zoomB, "RIGHT", "LEFT"), "Marks is anchored to Zoom's left edge")
ok(not o.floorB.shown, "no Floor button on a map of one floor")
local others = 0
for _, fr in ipairs(client.frames) do
  if fr.parent == root and fr.kind == "Button" and fr ~= o.marksB and fr ~= o.zoomB and fr ~= o.fullB and fr ~= o.floorB then others = others + 1 end
end
eq(others, 0, "no other button in the strip (no \"Game's map\": M1-068-D1, recommended)")

-- the legend: one line from the strip's left end; each mark anchored to the word before it, each word to its mark
eq(o.how.legend, "words", "with no measured text the legend keeps its words")
ok(anchoredTo(o.entries[1].mark.frame, root, "LEFT", "LEFT"), "the first mark is anchored to the strip's left end, on its middle line")
local chain = true
for i, e in ipairs(o.entries) do
  if not anchoredTo(e.word, e.mark.frame, "LEFT", "RIGHT") then chain = false end
  if i > 1 and not anchoredTo(e.mark.frame, o.entries[i - 1].word, "LEFT", "RIGHT") then chain = false end
  if e.word.text ~= T.LEGEND[i].word then chain = false end
end
ok(chain, "each word is anchored to its mark and each mark to the word before it")
ok(anchoredTo(o.legendEnd, o.entries[4].word, "LEFT", "RIGHT") and anchoredTo(o.legend, o.legendEnd, "RIGHT"), "the legend ends at its last word")
local sized = false
for _, e in ipairs(o.entries) do if e.word.width and e.word.width > 0 then sized = true end end
ok(not sized, "no word of the legend is given a width")
local kinds = {}
for i, e in ipairs(o.entries) do kinds[i] = tostring(e.mark.mark) .. "/" .. tostring(e.mark.colourKey) end
eq(table.concat(kinds, " "), "take/yellow take/orange take/blue turnin/yellow", "the four marks: take, hard (orange), repeatable (blue), hand in")
-- hovered: the four in words
do
  local seen
  local real = Sk.tipShow
  Sk.tipShow = function(_, rows) seen = rows end
  ok(type(o.legend.scripts.OnEnter) == "function", "the legend has a tooltip")
  if o.legend.scripts.OnEnter then o.legend.scripts.OnEnter(o.legend) end
  Sk.tipShow = real
  ok(isTable(seen) and #seen == 5 and seen[2].text == T.LEGEND[1].says and seen[5].text == T.LEGEND[4].says,
    "the legend's tooltip: a title and the four marks in words (" .. tostring(seen and #seen) .. " rows)")
end

-- Marks: the window's own menu, hung from this button and opening UPWARD, through the popup way
do
  local okM = pcall(T.pressMarks, o)
  local menu = W.built() and W.built().marksMenu
  ok(okM and menu ~= nil, "Marks makes the window's own Marks menu")
  local popupFrame, kind = W.popupShown()
  ok(menu and popupFrame == menu.frame and kind == "marks", "the menu is open as the window's popup (kind " .. tostring(kind) .. ")")
  ok(W.popupLog and W.popupLog.opened >= 1 and tostring(W.popupLog.last) == "marks open", "the window's popup log says the Marks menu opened (" .. tostring(W.popupLog and W.popupLog.last) .. ")")
  ok(menu and anchoredTo(menu.frame, o.marksB, "BOTTOMRIGHT", "TOPRIGHT"), "the menu's bottom right corner is on this button's top right: it opens upward")
  eq(o.menuOn, true, "the Marks button is drawn on while the menu is open")
  eq(Sk.state[o.marksB].on, true, "(its kit state is on)")
  -- a click outside: the catcher closes the popup; the button is drawn off
  local catcher = W.built().catcher
  local fn = catcher.scripts.OnMouseDown or catcher.scripts.OnClick or catcher.scripts.OnMouseUp
  ok(type(fn) == "function", "the catcher takes a click outside")
  if fn then fn(catcher, "LeftButton") end
  -- AT ONCE, before any tick: the menu's own onClose (handed to NS.Window.marksMenu) turns the button off. The
  -- strip's light tick would do it too, a tenth of a second late: that second guard is checked below (review of
  -- 2026-12-14, Should fix 5: with no onClose handed over nothing here was red)
  ok(W.marksMenuShown() == false and o.menuOn == false and Sk.state[o.marksB].on ~= true,
    "a click outside: the menu is closed and the Marks button is drawn off AT ONCE, before any tick")
  client.run(0.2)
  ok(W.popupShown() == nil and W.marksMenuShown() == false, "a click outside closes the menu")
  eq(o.menuOn, false, "and the Marks button is drawn off")
  -- the button again: open; again: shut
  pressOf(o.marksB)
  ok(W.marksMenuShown() == true and o.menuOn, "the Marks button opens the menu")
  pressOf(o.marksB)
  ok(W.marksMenuShown() == false and not o.menuOn, "pressed again it shuts it")
  -- the window closing shuts it (the slot's hide, else the window's own closing list)
  pressOf(o.marksB)
  W.toggle(false)
  client.run(0.2)
  ok(W.marksMenuShown() == false and not o.menuOn, "the window closing shuts the menu and the button is off")
  W.toggle(true)
  client.run(0.3)
end

-- Zoom: shows the zoom, a press zooms in on the whole map and back to it when zoomed
do
  eq(W.view.zoom and W.view.zoom.zoom or 1, 1, "the map starts whole")
  pressOf(o.zoomB)
  client.run(0.3)
  local z = W.view.zoom and W.view.zoom.zoom or 1
  eq(z, 2, "Zoom on the whole map: 2x, a step the eye sees (review S1)")
  local zv = W.view.zoom or {}
  local cx, cy = zv.cx or (zv.centre and zv.centre[1]), zv.cy or (zv.centre and zv.centre[2])
  if cx ~= nil then ok(math.abs(cx - 0.5) < 1e-6 and math.abs(cy - 0.5) < 1e-6, "about the map's middle (" .. tostring(cx) .. ", " .. tostring(cy) .. ")") end
  eq(Sk.state[o.zoomB].fs.text, "Zoom 2x", "the button shows the zoom")
  ok(not b.zoomB.shown, "the window's own Zoom chip over the map stays hidden (nothing of ours on the map)")
  W.zoomTo(2.5, 0.3, 0.3)                -- the wheel's way: the label follows on the next light tick
  client.run(0.3)
  eq(Sk.state[o.zoomB].fs.text, "Zoom 2.5x", "a zoom made elsewhere (the wheel) shows on the button")
  pressOf(o.zoomB)
  client.run(0.3)
  eq(W.view.zoom.zoom, 1, "Zoom while zoomed: back to the whole map")
  eq(Sk.state[o.zoomB].fs.text, "Zoom", "and the button reads Zoom again")
  W.zoomTo(1.25, 0.5, 0.5)               -- any zoom but the whole map: a press goes back to it
  client.run(0.3)
  pressOf(o.zoomB)
  client.run(0.3)
  eq(W.view.zoom.zoom, 1, "Zoom at 1.25x: back to the whole map, not a step further")
end

-- Escape and a change of view close the menu, and the button is drawn off (review S4)
do
  local function escapeKey()             -- what the game's Escape does with UISpecialFrames
    for _, n in ipairs(_G.UISpecialFrames or {}) do
      local fr = _G[n]
      if type(fr) == "table" and fr:IsShown() == true then fr:Hide() break end
    end
  end
  pressOf(o.marksB)
  ok(W.marksMenuShown() == true and o.menuOn, "the menu open again")
  escapeKey()
  ok(W.marksMenuShown() == false and o.menuOn == false and Sk.state[o.marksB].on ~= true,
    "Escape: the menu is closed and the Marks button is drawn off AT ONCE, before any tick")
  client.run(0.2)
  ok(W.marksMenuShown() == false and not o.menuOn, "Escape closes the menu and the button is drawn off")
  -- the second guard, by itself: the window says the menu is not shown and no onClose came: the strip's tick sees it
  pressOf(o.marksB)
  ok(W.marksMenuShown() == true and o.menuOn, "the menu open again")
  do
    local realShown = W.marksMenuShown
    W.marksMenuShown = function() return false end
    ok(o.menuOn == true, "(the window says the menu is gone and nobody told the strip: the button is still drawn on)")
    client.run(0.25)
    ok(o.menuOn == false and Sk.state[o.marksB].on ~= true, "... and the strip's own tick draws it off within a quarter of a second")
    W.marksMenuShown = realShown
    W.marksMenu(false)
    client.run(0.1)
    ok(W.marksMenuShown() == false and o.menuOn == false, "(the menu closed for the checks that follow)")
  end
  ok(W.frame():IsShown() == true, "(Escape closed the menu first; the window stays)")
  if W.frame():IsShown() ~= true then W.toggle(true) client.run(0.3) end
  pressOf(o.marksB)
  ok(W.marksMenuShown() == true and o.menuOn, "the menu open again")
  local okV = false
  for _, key in ipairs({ "table", "level", "search", "wiki", "all" }) do
    if W.showView(key) == true then okV = key break end
  end
  client.run(0.2)
  ok(okV and W.marksMenuShown() == false and not o.menuOn, "a change of view (" .. tostring(okV) .. ") closes the menu and the button is drawn off")
  W.showView("zone")
  client.run(0.3)
end

-- Full screen and back
do
  pressOf(o.fullB)
  client.run(0.3)
  ok(W.view.full ~= nil, "Full screen: the window is full screen")
  eq(Sk.state[o.fullB].fs.text, "Restore", "the button reads Restore")
  local R = W.view.hubRects
  ok(holder.width == R.tools.w and R.tools.y == R.map.y + R.map.h, "full screen: the strip is still under the map, as wide as it (" .. tostring(holder.width) .. ")")
  pressOf(o.fullB)
  client.run(0.3)
  ok(W.view.full == nil, "pressed again: the window's own size")
  eq(Sk.state[o.fullB].fs.text, "Full screen", "the button reads Full screen again")
end

-- the coordinates: the window's own text, written only when it changed; right-aligned left of the buttons
do
  local text = function() return o.coords.text end
  if type(W.placeCoords) == "function" then
    rawset(_G, "GetMouseFoci", nil)
    rawset(_G, "GetMouseFocus", nil)
    W.placeCoords()
    client.run(0.25)
    eq(text(), W.view.coords and W.view.coords.text or "", "the coordinates shown are the window's own text")
  end
  -- the window's writer stood in (its ticker calls NS.Window.placeCoords and makes a new table each time)
  local realPlace = W.placeCoords
  local wanted = "Cursor 41.3, 66.0   \194\183   You 50.2, 58.7"
  W.placeCoords = function()
    if wanted == false then W.view.coords = nil else W.view.coords = { text = wanted } end
  end
  client.run(0.25)
  eq(text(), W.view.coords.text, "a new text of the window's is shown")
  ok(o.coords.shown, "the coordinates show with a text")
  ok(anchoredTo(o.coords, o.marksB, "RIGHT", "LEFT"), "the text ends at the leftmost button's left edge (anchored to it)")
  local writes = T.log.coordWrites
  local sets = 0
  local realSet = o.coords.SetText
  o.coords.SetText = function(self, s) sets = sets + 1 return realSet(self, s) end
  client.run(1.0)                                   -- the window's ticker writes the same text again and again
  eq(T.log.coordWrites, writes, "the same text a second later: nothing written")
  eq(sets, 0, "(no SetText on the coordinates)")
  wanted = "Cursor 41.4, 66.0"
  client.run(0.25)
  ok(sets == 1 and text() == "Cursor 41.4, 66.0", "the cursor moved: written once (" .. sets .. " writes)")
  o.coords.SetText = realSet
  wanted = ""
  client.run(0.25)
  ok(not o.coords.shown, "no coordinates (another map, an art map): the text goes")
  wanted = false
  client.run(0.25)
  ok(not o.coords.shown, "no coordinates table at all: nothing shown, nothing raised")
  W.placeCoords = realPlace
end

-- the map's notes: what CandleMap writes at the map's foot is said HERE, and drawn nowhere on the map
do
  local m = b.map
  local quiet = b.hub and b.hub.quiet
  ok(isTable(quiet) and not quiet.shown, "the window keeps a frame that is never shown")
  local sp = {}
  for _, fs in ipairs({ m.note, m.legend }) do
    local real = fs.SetParent
    fs.SetParent = function(self, p) sp[self] = p return real(self, p) end
  end
  b.footHub = false                         -- so the next paint gives them away again, seen by the hooks above
  W.paint()
  client.run(0.2)
  ok(sp[m.note] == quiet and sp[m.legend] == quiet, "the map's note and the pins' key are children of that frame: they draw nowhere")
  eq(o.note.shown and o.noteText or "", "", "no note on this map: the strip says none")
  local NOTE = "Map pieces for a stand-in zone are not known yet: parts of it may look unexplored."
  m.note:SetText(NOTE)
  m.note:Show()
  local wrote = T.log.noteWrites
  client.run(0.25)
  ok(o.note.shown and o.note.text == NOTE and o.noteHit.shown, "the map's note shows in the strip, word for word")
  eq(T.log.noteWrites, wrote + 1, "written once")
  client.run(1.0)
  eq(T.log.noteWrites, wrote + 1, "the same note a second later: nothing written")
  -- (this stand-in keeps a text's last anchor only: its right end. Both ends are measured in part B)
  ok(anchoredTo(o.note, o.coords, "RIGHT", "LEFT"), "the note's right end is anchored to the coordinates' left")
  ok(not (o.note.width and o.note.width > 0), "the note is given no width: the anchors bound it and the game cuts it")
  -- the pins' key joins it
  m.legend:SetText("|cffffd100*|r Quest start")
  m.legend:Show()
  client.run(0.25)
  ok(o.note.text == NOTE .. T.NOTE_JOIN .. "|cffffd100*|r Quest start" and #o.notes == 2, "the pins' key is said after it (" .. #o.notes .. " notes)")
  -- hovered: every note whole
  local seen
  local real = Sk.tipShow
  Sk.tipShow = function(_, rows) seen = rows end
  o.noteHit.scripts.OnEnter(o.noteHit)
  Sk.tipShow = real
  ok(isTable(seen) and #seen == 2 and seen[1].text == NOTE, "the note's tooltip says every note whole")
  m.legend:Hide()
  m.note:Hide()
  client.run(0.25)
  ok(not o.note.shown and not o.noteHit.shown and o.noteText == "", "CandleMap hid its note: the strip's goes")
end

-- a dungeon's floor: the strip's own button (the old chip on the map stays hidden)
do
  local st = W.state
  st.instance = TWO_FLOORS
  W.paintMapUi()
  client.run(0.25)
  ok(o.floorB.shown and Sk.state[o.floorB].fs.text == "Floor: Upper (1 of 2)", "a dungeon of two floors: the Floor button shows, with the floor's words")
  ok(not b.floorB.shown, "the window's own Floor chip over the map stays hidden")
  ok(anchoredTo(Sk.state[o.floorB].fs, o.marksB, "RIGHT", "LEFT"), "Floor is anchored to Marks' left edge")
  ok(anchoredTo(o.coords, o.floorB, "RIGHT", "LEFT"), "the coordinates now end at Floor's left edge")
  local asked = 0
  local realSet = st.setFloor
  rawset(st, "setFloor", function(self, i) asked = asked + 1 return realSet(self, i) end)
  pressOf(o.floorB)
  rawset(st, "setFloor", nil)
  eq(asked, 1, "a press asks the state for the next floor, once")
  eq(T.log.floors, 1, "(the strip's log counts it)")
  st.instance = false
  W.paintMapUi()
  client.run(0.25)
  ok(not o.floorB.shown and anchoredTo(o.coords, o.marksB, "RIGHT", "LEFT"), "no dungeon: no Floor button, the coordinates back at Marks")
end

-- the hub off: the slot hides with the rest, its ticker reads nothing; no error (review S4)
ok(holder.shown == true and root.shown == true and o.ticking == true, "with the hub on the strip is shown and ticking")
Hub.set(false)
client.run(0.3)
ok(holder.shown == false or root.shown == false, "the hub off: nothing of the strip is shown")
do
  local reads, writes = T.log.reads, T.log.coordWrites
  client.run(1.0)
  ok(T.log.reads == reads and T.log.coordWrites == writes, "the hub off: the ticker stopped (" .. (T.log.reads - reads) .. " reads in 1 s)")
  local m = b.map
  ok(rawget(m.note, "parent") == m.frame or m.note.parent == m.frame, "the hub off: the map's note is CandleMap's own again")
end
ok(#client.errors == 0, "no error raised in the whole part (" .. tostring(client.errors[1]) .. ")")

---------------------------------------------------------------------------------------------------------------
-- Part B: real geometry.
---------------------------------------------------------------------------------------------------------------
do
  local PC = dofile(here .. "picture_client.lua")
  local pcClient = PC.client
  local SCREEN = { w = 1360, h = 880, scale = 1 }
  local STRATA = { WORLD = 1, BACKGROUND = 2, LOW = 3, MEDIUM = 4, HIGH = 5, DIALOG = 6, FULLSCREEN = 7, FULLSCREEN_DIALOG = 8, TOOLTIP = 9 }
  local MOUSE_SCRIPTS = { "OnMouseDown", "OnMouseUp", "OnClick", "OnEnter", "OnLeave" }
  -- as mapclick_mock.lua part B takes the game to work (none of it seen in game)
  local function mouseOf(fr)
    local s = PC.P(fr)
    local fl = s.flags or {}
    if fl.EnableMouse then return fl.EnableMouse[1] and true or false end
    if s.kind == "Button" or s.kind == "CheckButton" then return true end
    for _, k in ipairs(MOUSE_SCRIPTS) do if s.scripts[k] then return true end end
    return false
  end
  local function wheelOf(fr)
    local s = PC.P(fr)
    local fl = s.flags or {}
    if fl.EnableMouseWheel then return fl.EnableMouseWheel[1] and true or false end
    return s.scripts.OnMouseWheel ~= nil
  end
  local function inside(fr, x, yDown)
    local r = PC.rectOf(fr)
    return r and x >= r[1] and x <= r[3] and yDown >= r[2] and yDown <= r[4]
  end
  local function topAt(x, yDown, takes)
    local best, bs, bl, bi
    local function walk(fr, clipped)
      local s = PC.P(fr)
      if not s or not s.isFrame or not s.shown then return end
      local here2 = inside(fr, x, yDown)
      if not clipped and here2 and takes(fr) then
        local st, lv = STRATA[fr:GetFrameStrata()] or 4, fr:GetFrameLevel() or 0
        if not best or st > bs or (st == bs and (lv > bl or (lv == bl and s.id > bi))) then best, bs, bl, bi = fr, st, lv, s.id end
      end
      local cut = clipped or (s.clips and not here2)
      for _, k in ipairs(s.kids) do walk(k, cut) end
    end
    walk(_G.UIParent, false)
    return best
  end
  local function hitAt(x, y) return topAt(x, y, mouseOf) end
  local function wheelAt(x, y) return topAt(x, y, wheelOf) end
  local function under(fr, top)
    for _ = 1, 40 do
      if fr == nil then return false end
      if fr == top then return true end
      fr = PC.P(fr) and PC.P(fr).parent
    end
    return false
  end
  local function overlap(a, c)
    return a and c and a[1] < c[3] - 0.5 and c[1] < a[3] - 0.5 and a[2] < c[4] - 0.5 and c[2] < a[4] - 0.5
  end
  local function within(a, c, slack)
    slack = slack or 0.5
    return a and c and a[1] >= c[1] - slack and a[3] <= c[3] + slack and a[2] >= c[2] - slack and a[4] <= c[4] + slack
  end
  local function fmt(r) return r and string.format("%.0f,%.0f..%.0f,%.0f", r[1], r[2], r[3], r[4]) or "?" end

  local S = pcClient.defaultState()
  PC.install(S, SCREEN)
  PC.load(dir)
  pcClient.login()
  local N2 = KoboldsCandleNS
  if type(N2.GraphBox) == "table" then N2.GraphBox.LINES = "rects" end
  local W2, T2, Sk2 = N2.Window, N2.HubMapTools, N2.Skin
  N2.Hub.set(true)
  pcClient.slash("look")
  PC.settle(0.5)
  local b2 = W2.built()
  local h2 = type(W2.hubHolder) == "function" and W2.hubHolder("mapTools") or nil
  local r2, o2
  if h2 then
    for _, k in ipairs(PC.P(h2).kids) do if T2.parts(k) then r2 = k end end
  end
  ok(r2 ~= nil, "B: the slot is built into the strip's holder in the real window")
  if r2 then
    o2 = T2.parts(r2)
    local strip, box, win = PC.rectOf(h2), PC.rectOf(b2.mapArea), PC.rectOf(b2.frame)
    local shelf, side = PC.rectOf(W2.hubHolder("shelf")), PC.rectOf(W2.hubHolder("side"))
    ok(strip ~= nil and box ~= nil, "B: the strip and the map's box are placed")
    io.write(string.format("NOTE: window %.0f x %.0f; map box %.0f x %.0f; strip %.0f x %.0f; shelf %.0f x %.0f; side %.0f wide\n",
      win[3] - win[1], win[4] - win[2], box[3] - box[1], box[4] - box[2], strip[3] - strip[1], strip[4] - strip[2],
      shelf[3] - shelf[1], shelf[4] - shelf[2], side[3] - side[1]))
    -- the strip: directly under the map, directly over the shelf, as wide as both; one line high
    ok(math.abs(strip[2] - box[4]) < 0.5 and math.abs(strip[1] - box[1]) < 0.5 and math.abs(strip[3] - box[3]) < 0.5,
      "B: the strip lies directly under the map's box, as wide as it (" .. fmt(strip) .. " under " .. fmt(box) .. ")")
    ok(math.abs(strip[4] - shelf[2]) < 0.5, "B: the shelf starts where the strip ends")
    eq(strip[4] - strip[2], N2.Hub.SIZE.strip, "B: the strip is one line high")
    ok(not overlap(strip, box), "B: the strip does not reach over the map's box")
    -- the shelf's box has a clean bottom: it ends where the side column ends, 1 inside the window (its border)
    ok(math.abs(shelf[4] - side[4]) < 0.5 and math.abs(win[4] - shelf[4] - 1) < 0.5,
      "B: the shelf's box ends at the window's inner bottom edge, as the side column does (" .. string.format("%.0f / %.0f / window %.0f", shelf[4], side[4], win[4]) .. ")")
    -- NO BAND: the window says the picture fills the box
    local vm = W2.view.map
    ok(isTable(vm) and isTable(vm.box) and vm.x == 0 and vm.y == 0 and vm.w == vm.box.w and vm.h == vm.box.h,
      "B: the map's picture fills its box: no dark band (" .. tostring(vm and vm.w) .. " x " .. tostring(vm and vm.h) .. ")")
    local mr = PC.rectOf(b2.map.frame)
    ok(mr and math.abs(mr[1] - box[1]) < 0.5 and math.abs(mr[3] - box[3]) < 1.5 and math.abs(mr[2] - box[2]) < 0.5 and math.abs(mr[4] - box[4]) < 1.5,
      "B: the map's own frame is the box (" .. fmt(mr) .. ")")

    -- NOTHING OF OURS OVER THE MAP. (1) a 40 x 24 grid over the map's box: no point is taken by the strip's parts
    -- or by a chip of the window's
    local mine, bad = 0, nil
    for i = 1, 40 do
      for j = 1, 24 do
        local x = box[1] + (box[3] - box[1]) * (i - 0.5) / 40
        local y = box[2] + (box[4] - box[2]) * (j - 0.5) / 24
        local fr = hitAt(x, y)
        if fr and (under(fr, h2) or under(fr, b2.mapUi)) then
          mine = mine + 1
          bad = bad or PC.pathOf(fr)
        end
      end
    end
    ok(mine == 0, "B: over the map's box no click reaches a button, a chip or the strip (" .. mine .. " of 960 points" .. (bad and ("; " .. bad) or "") .. ")")
    -- (2) every part of the strip that shows lies inside the strip
    local function partsShown(o)
      local list = {}
      for _, k in ipairs({ "marksB", "zoomB", "fullB", "floorB", "legend" }) do
        if o[k]:IsVisible() then list[#list + 1] = { k, PC.rectOf(o[k]) } end
      end
      for _, k in ipairs({ "note", "coords" }) do
        if o[k]:IsVisible() and (o[k]:GetText() or "") ~= "" then list[#list + 1] = { k, PC.rectOf(o[k]) } end
      end
      return list
    end
    local function sound(o, hr, label)
      local list = partsShown(o)
      local wrong = {}
      for i, p in ipairs(list) do
        if not p[2] then wrong[#wrong + 1] = p[1] .. " has no place"
        elseif not within(p[2], hr, 1) then wrong[#wrong + 1] = p[1] .. " outside the strip (" .. fmt(p[2]) .. ")" end
        for j = i + 1, #list do
          if p[2] and list[j][2] and overlap(p[2], list[j][2]) then wrong[#wrong + 1] = p[1] .. " over " .. list[j][1] end
        end
      end
      ok(#wrong == 0, label .. ": every part inside the strip, none over another" .. (#wrong > 0 and (": " .. table.concat(wrong, "; ")) or ""))
      return list
    end
    sound(o2, strip, "B (the window)")
    -- (3) the window's own chips and the map's foot texts
    ok(not b2.zoomB:IsVisible() and not b2.floorB:IsVisible(), "B: the window's Zoom and Floor chips over the map are not shown")
    local m = b2.map

    -- the buttons: on the strip's middle line, Full screen 8 from its right end, then Zoom, then Marks
    local rf, rz, rm = PC.rectOf(o2.fullB), PC.rectOf(o2.zoomB), PC.rectOf(o2.marksB)
    local mid = (strip[2] + strip[4]) / 2
    local centred = true
    for _, r in ipairs({ rf, rz, rm }) do if not (r and math.abs((r[2] + r[4]) / 2 - mid) < 0.75) then centred = false end end
    ok(centred, "B: the three buttons are centred on the strip's middle line")
    ok(rf and math.abs(strip[3] - rf[3] - T2.PAD) < 0.75 and rz[3] <= rf[1] - T2.GAP + 0.75 and rm[3] <= rz[1] - T2.GAP + 0.75,
      "B: Full screen is " .. T2.PAD .. " from the strip's right end, Zoom left of it, Marks left of Zoom (" .. fmt(rm) .. " | " .. fmt(rz) .. " | " .. fmt(rf) .. ")")
    ok(rf[4] - rf[2] <= strip[4] - strip[2] - 4, "B: a button is slimmer than the strip (" .. string.format("%.0f", rf[4] - rf[2]) .. " in " .. (strip[4] - strip[2]) .. ")")
    local topAll = true
    for _, bn in ipairs({ o2.marksB, o2.zoomB, o2.fullB }) do
      local r = PC.rectOf(bn)
      if not (r and hitAt((r[1] + r[3]) / 2, (r[2] + r[4]) / 2) == bn) then topAll = false end
    end
    ok(topAll, "B: each button is the frame a click reaches at its own centre")
    -- the legend: from the strip's left end, one line
    local rl = PC.rectOf(o2.entries[1].mark.frame)
    ok(rl and math.abs(rl[1] - strip[1] - T2.PAD) < 0.75 and math.abs((rl[2] + rl[4]) / 2 - mid) < 0.75,
      "B: the legend's first mark is " .. T2.PAD .. " from the strip's left end, on its middle line")
    eq(o2.how.measured, true, "B: the strip's room is measured (GetStringWidth), not guessed")

    -- the wheel over the strip: a frame of the strip's takes it and does nothing; over the map it is the map's
    do
      local wOn, n = 0, 0
      for i = 1, 30 do
        n = n + 1
        local fr = wheelAt(strip[1] + (strip[3] - strip[1]) * (i - 0.5) / 30, mid)
        if fr and (fr == h2 or under(fr, h2)) then wOn = wOn + 1 end
      end
      eq(wOn, n, "B: at every point of the strip the wheel is the strip's own")
      -- two guards, each checked by itself: the strip's own frame takes the wheel, and so does its holder
      ok(wheelOf(r2) == true and wheelOf(h2) == true, "B: the strip's own frame takes the wheel, and its holder does too")
      local z0 = W2.view.zoom and W2.view.zoom.zoom or 1
      local fr = wheelAt((strip[1] + strip[3]) / 2, mid)
      local fn = fr and fr:GetScript("OnMouseWheel")
      ok(type(fn) == "function", "B: the frame under the wheel there has a wheel handler")
      if fn then fn(fr, 1) fn(fr, 1) end
      PC.settle(0.2)
      eq(W2.view.zoom and W2.view.zoom.zoom or 1, z0, "B: turning the wheel over the strip leaves the map's zoom alone")
      local over = wheelAt((box[1] + box[3]) / 2, (box[2] + box[4]) / 2)
      ok(over ~= nil and not under(over, h2), "B: over the map the wheel is still the map's")
    end

    -- Zoom keeps one width: Marks does not move when the label changes (review S1)
    do
      local rm1 = PC.rectOf(o2.marksB)
      W2.zoomTo(2, 0.5, 0.5)
      T2.refresh(o2)
      PC.settle(0.1)
      local rm2 = PC.rectOf(o2.marksB)
      local zt = Sk2.state[o2.zoomB].fs:GetText()
      -- zoomed: the map's frame is larger than its box; the strip still gets its own clicks and shows nothing new on the map
      local zr = PC.rectOf(b2.map.canvas or b2.map.frame)
      ok(hitAt((rm2[1] + rm2[3]) / 2, (rm2[2] + rm2[4]) / 2) == o2.marksB, "B: zoomed to 2x, Marks is still the frame a click reaches at its centre")
      local stray = hitAt(strip[1] + 2, mid)
      ok(stray ~= nil and (stray == h2 or under(stray, h2)), "B: zoomed to 2x, a click on the strip's empty part stays the strip's (it never reaches the map)")
      W2.zoomTo(3.2, 0.5, 0.5)
      T2.refresh(o2)
      local rm3 = PC.rectOf(o2.marksB)
      W2.zoomTo(1, 0.5, 0.5)
      T2.refresh(o2)
      PC.settle(0.1)
      ok(type(o2.zoomFixed) == "number" and o2.zoomFixed > 0, "B: Zoom's one width is measured (" .. tostring(o2.zoomFixed) .. ")")
      ok(zt == "Zoom 2x" and rm1 and rm2 and rm3 and math.abs(rm1[1] - rm2[1]) < 0.5 and math.abs(rm1[1] - rm3[1]) < 0.5,
        "B: Marks stays put as Zoom reads \"Zoom\", \"" .. tostring(zt) .. "\" and \"Zoom 3.2x\" (left edge "
        .. (rm1 and string.format("%.1f / %.1f / %.1f", rm1[1], rm2 and rm2[1] or -1, rm3 and rm3[1] or -1) or "?") .. ")")
    end

    -- A MARK MADE WHILE THE MAP IS ZOOMED IS HIDDEN WHEN ITS PLACE IS NOT IN THE PART SHOWN (review of 2026-12-14,
    -- Should fix 4: a widget the pool grows by is born shown, as every frame is in the game, and only the sweep of
    -- the widgets that were there hid anything: the new one stayed shown outside the map's box until the next pan).
    -- Here the pool is emptied while zoomed, so the next placement makes every widget anew.
    do
      W2.zoomTo(4, 0.1, 0.1)
      PC.settle(0.4)
      local old = b2.markerPool
      for _, p in ipairs(old) do p.b:Hide() end
      b2.markerPool = {}
      b2.placedKey = nil
      W2.paint()
      PC.settle(0.4)
      local made, off, wrong, outside = #b2.markerPool, 0, 0, 0
      local bx = PC.rectOf(b2.mapArea)
      for _, list in ipairs({ W2.view.markers or {}, W2.view.places or {} }) do
        for _, d in ipairs(list) do
          if d.shown == false then
            off = off + 1
            if d.frame:IsShown() then wrong = wrong + 1 end
          end
        end
      end
      for _, p in ipairs(b2.markerPool) do
        local r = PC.rectOf(p.b)
        if p.placed and p.b:IsShown() and r then
          local cx, cy = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
          if cx < bx[1] - 0.5 or cx > bx[3] + 0.5 or cy < bx[2] - 0.5 or cy > bx[4] + 0.5 then outside = outside + 1 end
        end
      end
      ok(made > 0 and off > 0, "B: zoomed to 4x about a corner, the marks made anew: some have their place off the part shown (" .. off .. " of " .. made .. ")")
      eq(wrong, 0, "B: a mark made while zoomed whose place is off the part shown is HIDDEN at once (not at the next pan)")
      eq(outside, 0, "B: no mark that shows has its centre outside the map's box")
      eq(W2.view.culled, off, "B: the window's count of hidden marks is those")
      W2.zoomTo(1, 0.5, 0.5)
      PC.settle(0.4)
      T2.refresh(o2)
    end

    -- the coordinates keep one width: nothing moves when the cursor's part comes and goes
    local realPlace = W2.placeCoords
    local coordText = "You 50.2, 58.7"
    W2.placeCoords = function() W2.view.coords = { text = coordText } end
    do
      W2.placeCoords()
      T2.refresh(o2)
      local c1 = PC.rectOf(o2.coords)
      coordText = "Cursor 41.3, 66.0   \194\183   You 50.2, 58.7"
      W2.placeCoords()
      T2.refresh(o2)
      local c2 = PC.rectOf(o2.coords)
      ok(type(o2.coordFixed) == "number" and c1 and c2 and math.abs(c1[1] - c2[1]) < 0.5 and math.abs(c1[3] - c2[3]) < 0.5,
        "B: the coordinates' box is the same with and without the cursor's part (" .. fmt(c1) .. " / " .. fmt(c2) .. ")")
      ok(not o2.coords:IsTruncated(), "B: the longest coordinates text fits its one width")
      local lead = PC.rectOf(o2.marksB)
      ok(math.abs(lead[1] - c2[3] - T2.SEP) < 0.75, "B: the coordinates end " .. T2.SEP .. " left of the leftmost button")
    end

    -- the map's notes: said in the strip, drawn nowhere on the map
    local NOTE = "Map pieces for Undercity are not known yet: parts of it may look unexplored."
    do
      m.note:SetText(NOTE)
      m.note:Show()
      T2.refresh(o2)
      ok(m.note:IsShown() and not m.note:IsVisible(), "B: CandleMap's own note is shown by CandleMap and visible nowhere (its parent is never shown)")
      m.legend:SetText("|cffffd100*|r Quest start")
      m.legend:Show()
      ok(not m.legend:IsVisible(), "B: the pins' key is visible nowhere either")
      m.legend:Hide()
      T2.refresh(o2)
      ok(o2.note:IsVisible() and o2.note:GetText() == NOTE, "B: the strip says the note")
      local rn, rc, re = PC.rectOf(o2.note), PC.rectOf(o2.coords), PC.rectOf(o2.legendEnd)
      ok(rn and re and rc and math.abs(rn[1] - re[3] - T2.SEP) < 0.75 and math.abs(rc[1] - rn[3] - T2.SEP) < 0.75,
        "B: the note runs from " .. T2.SEP .. " after the legend to " .. T2.SEP .. " before the coordinates (" .. fmt(rn) .. ")")
      sound(o2, strip, "B (with a note)")
      -- the coordinates saying nothing (no position, the cursor off the map: inside a dungeon): their room is the
      -- note's, to the buttons; the legend does not change; the coordinates back: the note ends before them again
      do
        local keepText, legendWas = coordText, o2.how.legend
        coordText = ""
        W2.placeCoords()
        T2.refresh(o2)
        local rn2, rb = PC.rectOf(o2.note), PC.rectOf(o2.marksB)
        ok(o2.noteWide == true and rn2 and rb and math.abs(rb[1] - rn2[3] - T2.SEP) < 0.75 and rn2[3] > rn[3] + 20 and math.abs(rn2[1] - rn[1]) < 0.5,
          "B: no coordinates to say: the note runs on to " .. T2.SEP .. " before the buttons (" .. fmt(rn2) .. "), its start where it was")
        ok(o2.how.legend == legendWas and not o2.coords:IsVisible(), "B: ... the legend as it was, no coordinates drawn")
        sound(o2, strip, "B (a note, no coordinates)")
        coordText = keepText
        W2.placeCoords()
        T2.refresh(o2)
        local rn3 = PC.rectOf(o2.note)
        ok(o2.noteWide == false and rn3 and math.abs(rn3[3] - rn[3]) < 0.5 and o2.coords:IsVisible(), "B: the coordinates back: the note ends before them again")
      end
      io.write("NOTE: the window's strip with a note: legend " .. tostring(o2.how.legend) .. ", coordinates " .. tostring(o2.how.coords)
        .. ", note " .. tostring(o2.how.note) .. (o2.note:IsTruncated() and " (cut)" or " (whole)") .. "\n")
    end

    -- a dungeon's floor in the real window
    do
      local st = W2.state
      st.instance = TWO_FLOORS
      W2.paintMapUi()
      T2.refresh(o2)
      ok(o2.floorB:IsVisible() and not b2.floorB:IsVisible(), "B: two floors: the strip's Floor button shows, the chip over the map does not")
      local rfl, rmk, rc = PC.rectOf(o2.floorB), PC.rectOf(o2.marksB), PC.rectOf(o2.coords)
      ok(rfl and rfl[3] <= rmk[1] - T2.GAP + 0.75 and rc[3] <= rfl[1] - T2.SEP + 0.75, "B: Floor is left of Marks, the coordinates left of Floor")
      sound(o2, strip, "B (with a note and a floor)")
      st.instance = false
      W2.paintMapUi()
      T2.refresh(o2)
    end

    -- the Marks menu opens upward from its button and stays inside the window
    do
      T2.pressMarks(o2)
      PC.settle(0.1)
      local menu = b2.marksMenu
      local rmenu, rb = menu and PC.rectOf(menu.frame), PC.rectOf(o2.marksB)
      win = PC.rectOf(b2.frame)
      ok(rmenu and math.abs(rb[2] - rmenu[4] - 4) < 0.75 and math.abs(rmenu[3] - rb[3]) < 0.75,
        "B: the Marks menu ends 4 above its button, their right edges in line (" .. fmt(rmenu) .. " over " .. fmt(rb) .. ")")
      ok(rmenu and within(rmenu, win, 0.5), "B: the open menu lies inside the window (" .. fmt(rmenu) .. " in " .. fmt(win) .. ")")
      ok(menu and PC.P(menu.frame).parent == b2.catcher, "B: it is a child of the window's catcher")
      T2.pressMarks(o2)
      PC.settle(0.1)
    end

    -- full screen: the strip stays under the map; back again
    do
      T2.pressFull(o2)
      PC.settle(0.3)
      local s2, bx2, w2 = PC.rectOf(h2), PC.rectOf(b2.mapArea), PC.rectOf(b2.frame)
      ok(W2.view.full ~= nil and math.abs(s2[2] - bx2[4]) < 0.5 and math.abs(s2[1] - bx2[1]) < 0.5 and math.abs(s2[3] - bx2[3]) < 0.5,
        "B: full screen: the strip is directly under the map, as wide as it (" .. fmt(s2) .. ")")
      ok(within(s2, w2, 0.5) and (bx2[3] - bx2[1]) * (bx2[4] - bx2[2]) > (box[3] - box[1]) * (box[4] - box[2]),
        "B: full screen: the strip is inside the window and the map is larger (" .. string.format("%.0f x %.0f", bx2[3] - bx2[1], bx2[4] - bx2[2]) .. ")")
      sound(o2, s2, "B (full screen)")
      T2.pressFull(o2)
      PC.settle(0.3)
      ok(W2.view.full == nil, "B: and back")
    end

    -- EVERY WIDTH a strip can have, and narrower: stand-alone strips from 330 (the window's narrowest strip is
    -- Hub.SIZE.leftMin, 528: the three under it are there so a strip that is ever narrower still breaks nothing) to a
    -- very wide one, with no note, a short note and a long one, and a floor. Nothing overlaps, nothing leaves the
    -- strip, the buttons always show, and the parts give way in the stated order as it narrows.
    -- THE NOTE COMES BEFORE THE LEGEND (review of 2026-12-14, Should fix 3): a note is never cut beside a legend;
    -- the legend loses its words, then goes, before the note loses a letter.
    do
      local LONG = "Map pieces for The Temple of Atal'Hakkar are not known yet: parts of it may look unexplored."
      local SHORT = "Entrance: Westfall"
      coordText = "Cursor 41.3, 66.0   \194\183   You 50.2, 58.7"
      W2.placeCoords()
      local rank = { words = 2, marks = 1, none = 0 }
      local made = {}
      local NARROW, LEAST = 330, N2.Hub.SIZE.leftMin
      local WIDTHS = { NARROW, 400, 468, LEAST, 618, 738, 860, 978, 1380, 2000 }
      ok(LEAST == 528, "B: the window's narrowest strip is Hub.SIZE.leftMin, 528 (" .. tostring(LEAST) .. ")")
      local function strip3(wd, floorLabel)
        local hold = CreateFrame("Frame", nil, UIParent)
        hold:SetSize(wd, N2.Hub.SIZE.strip)
        hold:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -4)
        local r3 = T2.def.build(hold, nil)
        r3:SetAllPoints(hold)
        W2.view.floor = floorLabel and { floor = 2, of = 2, label = floorLabel } or nil
        T2.def.layout(r3, wd, N2.Hub.SIZE.strip)
        T2.def.paint(r3, nil, nil)
        return hold, T2.parts(r3)
      end
      local function find(noteName, wd, floorLabel)
        for _, e in ipairs(made) do if e.note == noteName and e.wd == wd and e.floor == floorLabel then return e end end
      end
      for _, case in ipairs({ { "none", false }, { "short", SHORT }, { "long", LONG } }) do
        local noteName, noteText = case[1], case[2]
        if noteText then m.note:SetText(noteText) m.note:Show() else m.note:SetText("") m.note:Hide() end
        local lines, order, cutBeside, tooSmall = {}, true, nil, nil
        for _, floorLabel in ipairs({ false, "Floor 2 of 2", "Floor: The Hall of Masks (3 of 4)" }) do
          local lastL, lastC, lastN, lastWhole = -1, false, false, false
          for _, wd in ipairs(WIDTHS) do
            local hold, o3 = strip3(wd, floorLabel)
            local label = "B (a " .. wd .. " strip, " .. noteName .. " note" .. (floorLabel and (", \"" .. floorLabel .. "\"") or "") .. ")"
            local list = sound(o3, PC.rectOf(hold), label)
            local has = {}
            for _, p in ipairs(list) do has[p[1]] = true end
            ok(has.marksB and has.zoomB and has.fullB and (not floorLabel or has.floorB), label .. ": every button shows")
            local h3 = o3.how
            local cut = h3.note and o3.note:IsTruncated() == true
            -- wider never shows less: the legend, the coordinates, the note, and a note once whole stays whole
            if rank[h3.legend] < lastL or (lastC and not h3.coords) or (lastN and not h3.note) or (lastWhole and cut) then order = false end
            lastL, lastC, lastN, lastWhole = rank[h3.legend], h3.coords, h3.note, h3.note and not cut
            -- THE RULE: a cut note has no legend beside it, and what the strip says of it is what the game drew
            if cut and h3.legend ~= "none" then cutBeside = cutBeside or (wd .. ": " .. h3.legend) end
            if h3.note and (h3.noteWhole == true) ~= (not cut) then cutBeside = cutBeside or (wd .. ": noteWhole " .. tostring(h3.noteWhole) .. ", cut " .. tostring(cut)) end
            if h3.note then
              local rn = PC.rectOf(o3.note)
              local least = math.min(T2.NOTE_MIN, h3.noteWidth or T2.NOTE_MIN)
              if not (rn and rn[3] - rn[1] >= least - 0.5) then tooSmall = tooSmall or wd end
            end
            if not floorLabel or wd == NARROW or wd == LEAST then
              lines[#lines + 1] = wd .. ": " .. h3.legend .. (h3.coords and "+coords" or "") .. (h3.note and ("+note" .. (cut and "(cut)" or "")) or "")
                .. (o3.floorCut and " floor cut" or "")
            end
            made[#made + 1] = { hold = hold, o = o3, wd = wd, floor = floorLabel, note = noteName, cut = cut }
            hold:Hide()
          end
        end
        ok(order, "B (" .. noteName .. " note): as the strip widens nothing that showed goes away again, and a note once whole stays whole")
        ok(cutBeside == nil, "B (" .. noteName .. " note): no note is cut beside a legend (the legend gives way first)" .. (cutBeside and (": " .. cutBeside) or ""))
        ok(tooSmall == nil, "B (" .. noteName .. " note): a note that shows has its own width or at least " .. T2.NOTE_MIN .. " of room" .. (tooSmall and (": not at " .. tooSmall) or ""))
        io.write("NOTE: " .. noteName .. " note, what a strip shows by its width (no floor, then 330 and 528 with each floor label): " .. table.concat(lines, "; ") .. "\n")
      end
      -- no note: from 738 wide (the 1200 x 740 window's strip) the legend has its words and the coordinates show
      do
        local all = true
        for _, wd in ipairs(WIDTHS) do
          local e = find("none", wd, false)
          if wd >= 738 and not (e and e.o.how.legend == "words" and e.o.how.coords == true) then all = false end
          if e and e.o.how.note then all = false end
        end
        ok(all, "B: with no note, from 738 wide (the 1200 x 740 window) the legend keeps its words and the coordinates show")
      end
      -- a short note (a dungeon's "Entrance: ..."): whole at the window's narrowest strip, and beside the legend's
      -- words from 738
      do
        local e528, e738 = find("short", LEAST, false), find("short", 738, false)
        ok(e528 and e528.o.how.note == true and e528.cut == false and e528.o.how.coords == true,
          "B: a 528 strip (the 940 x 560 window) says a short note whole, with the coordinates (legend " .. tostring(e528 and e528.o.how.legend) .. ")")
        ok(e738 and e738.o.how.legend == "words" and e738.cut == false and e738.o.how.coords == true,
          "B: a 738 strip (the 1200 x 740 window) says a short note whole beside the legend's words and the coordinates")
      end
      -- the long note (it needs about 390): the legend gives way to it. 978 (the default window): whole, beside the
      -- marks; 738: too long even with no legend, so cut, with all the room; 1380: whole beside the words
      do
        local e978, e738, e1380 = find("long", 978, false), find("long", 738, false), find("long", 1380, false)
        ok(e978 and e978.o.how.legend == "marks" and e978.o.how.coords == true and e978.o.how.note == true and e978.cut == false,
          "B: a 978 strip (the default window) says the long note WHOLE: the legend dropped to its marks for it (legend " .. tostring(e978 and e978.o.how.legend) .. ")")
        ok(e1380 and e1380.o.how.legend == "words" and e1380.cut == false, "B: a 1380 strip has room for the long note and the legend's words")
        ok(e738 and e738.o.how.legend == "none" and e738.o.how.coords == true and e738.cut == true,
          "B: a 738 strip cannot hold the long note even with no legend: the legend goes, the note is cut by the game (one line)")
        -- the cut note has ALL the room: from the strip's left pad to the coordinates
        if e738 then
          e738.hold:Show()
          local o3 = e738.o
          local rn, rc, rh0 = PC.rectOf(o3.note), PC.rectOf(o3.coords), PC.rectOf(e738.hold)
          ok(rn and rc and math.abs(rn[1] - rh0[1] - T2.PAD) < 0.75 and math.abs(rc[1] - rn[3] - T2.SEP) < 0.75 and (rn[3] - rn[1]) > 200,
            "B: ... and it has all the room, from the strip's left end to the coordinates (" .. string.format("%.0f", rn and (rn[3] - rn[1]) or -1) .. " wide; it was 70 beside the words)")
          ok(o3.note:GetWordWrap() == false, "B: (the note never wraps)")
          ok(not o3.legend:IsVisible() and not o3.noteRule:IsVisible(), "B: (no legend drawn there; the note's ruler is never drawn)")
          local seen
          local real = Sk2.tipShow
          Sk2.tipShow = function(_, rows) seen = rows end
          local fn = o3.noteHit:GetScript("OnEnter")
          if fn then fn(o3.noteHit) end
          Sk2.tipShow = real
          ok(isTable(seen) and seen[1] and seen[1].text == LONG, "B: hovered, the note is read whole")
          local rh = PC.rectOf(o3.noteHit)
          ok(rh and rn and rh[1] <= rn[1] + 0.5 and rh[3] >= rn[3] - 0.5 and hitAt((rn[1] + rn[3]) / 2, (rn[2] + rn[4]) / 2) == o3.noteHit,
            "B: the note's hover covers the note and is the frame the mouse reaches there")
          e738.hold:Hide()
        end
        -- the legend as marks still has its tooltip: the four in words
        if e978 then
          local o3 = e978.o
          local seen
          local real = Sk2.tipShow
          Sk2.tipShow = function(_, rows) seen = rows end
          local fn = o3.legend:GetScript("OnEnter")
          if fn then fn(o3.legend) end
          Sk2.tipShow = real
          ok(isTable(seen) and #seen == 5 and seen[2].text == T2.LEGEND[1].says, "B: the legend as marks says its four in words when hovered")
        end
      end
      -- the note is the last thing to give way: wherever the legend or the coordinates show, the note shows too
      local kept = true
      for _, e in ipairs(made) do
        local h3 = e.o.how
        if e.note ~= "none" and (h3.legend ~= "none" or h3.coords) and not h3.note then kept = false end
      end
      ok(kept, "B: the note gives way last: no strip shows the legend or the coordinates and drops the note")
      -- the smallest window's strip (528) keeps the coordinates and the note
      local least = find("long", LEAST, false)
      ok(least and least.o.how.coords == true and least.o.how.note == true, "B: a 528 strip (the 940 x 560 window) still shows the coordinates and the long note (cut)")
      -- a strip too narrow for the longest floor label: the label is cut, never a button
      local narrow = find("long", NARROW, "Floor: The Hall of Masks (3 of 4)")
      ok(narrow and narrow.o.floorCut == true, "B: a 330 strip with a long floor label cuts the LABEL (its tooltip has it whole)")
      -- the window's narrowest strip holds the longest floor label whole, with every button
      local leastF = find("long", LEAST, "Floor: The Hall of Masks (3 of 4)")
      ok(leastF and leastF.o.floorCut ~= true, "B: the window's narrowest strip (528) shows that floor label whole")
      W2.view.floor = nil
      m.note:SetText("")
      m.note:Hide()
    end
    W2.placeCoords = realPlace

    -- the smallest window: the menu still inside it, the strip still under the map, the shelf's box still clean
    do
      local tset = KoboldsCandleDB.settings.candleWin
      tset.w, tset.h = 940, 560
      W2.applyPlace()
      PC.settle(0.4)
      local s3, bx3, w3 = PC.rectOf(h2), PC.rectOf(b2.mapArea), PC.rectOf(b2.frame)
      local sh3 = PC.rectOf(W2.hubHolder("shelf"))
      ok(math.abs(w3[3] - w3[1] - 940) < 0.5 and math.abs(s3[2] - bx3[4]) < 0.5 and math.abs(s3[4] - sh3[2]) < 0.5 and math.abs(w3[4] - sh3[4] - 1) < 0.5,
        "B: at 940 x 560 the strip is under the map, the shelf under the strip, the shelf's box ends inside the window (map " .. string.format("%.0f x %.0f", bx3[3] - bx3[1], bx3[4] - bx3[2]) .. ")")
      -- the one window with a band: the box keeps the column's least (528), the whole picture (468 x 312) centred in it
      local vm = W2.view.map
      ok(math.abs((bx3[3] - bx3[1]) - 528) < 0.5 and math.abs((sh3[3] - sh3[1]) - 528) < 0.5 and math.abs((s3[3] - s3[1]) - 528) < 0.5,
        "B: at 940 x 560 the map's box, the strip and the shelf are 528 wide (the shelf is never narrower)")
      ok(isTable(vm) and vm.w == 468 and vm.h == 312 and vm.x == 30, "B: ... and the whole map, 468 x 312, is centred in the box, 30 at each side ("
        .. tostring(vm and vm.w) .. " x " .. tostring(vm and vm.h) .. " at " .. tostring(vm and vm.x) .. ")")
      T2.refresh(o2)
      sound(o2, s3, "B (940 x 560)")
      T2.pressMarks(o2)
      PC.settle(0.1)
      local rmenu = PC.rectOf(b2.marksMenu.frame)
      ok(rmenu and within(rmenu, w3, 0.5), "B: at 940 x 560 the open Marks menu lies inside the window (" .. fmt(rmenu) .. " in " .. fmt(w3) .. ")")
      T2.pressMarks(o2)
      tset.w, tset.h = nil, nil
      W2.applyPlace()
      PC.settle(0.3)
    end
  end
end

t.done("hubmaptools_mock")
