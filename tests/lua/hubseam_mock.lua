-- The one window's skeleton (slice S01a, 2026-12-13; notes/hub-seams.md; the build plan's 3.3.2 and 3.3.7): the whole
-- addon in .toc order on the shared stand-in client, the real window, the real Hub.lua. With the hub off the window is
-- today's; /candle hub on with the window open: the old strata while the game's map is closed, one step up (the
-- window DIALOG, the catcher and popups FULLSCREEN) while it is shown, and the change between them; the old bar, crumb line and status line hidden, the five holders at NS.Hub.rects' rectangles, the map in
-- its box as NS.Hub.mapFit says (the box IS the picture: no band), still painting its marks; the strip of one line
-- under the map (slot "mapTools") and NOTHING of the window's own on the map (the old chips hidden, the map's foot
-- texts drawn nowhere: the owner, in game, 2026-12-14); what the side rectangle holds (the quest's page, slot
-- "sidePage", slot "side"); a quest opened clears the shelf's pick; a view with bar = false has no chip; the Marks menu
-- hung from a handed button, downward or upward; the coordinates still read; the map layers still placed; a dungeon's
-- floor; and /candle hub off with the window open: every size and frame as before. One saved size serves both
-- layouts; a window nobody resized takes the hub's default (1440 x 966: a 978 x 652 map over nine rows; at most 88% of the screen).
-- Escape, opening and closing in the hub are S01b's (M1-084): tests/lua/hubopen_mock.lua, not here.
--   luajit tests/lua/hubseam_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
_G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32, height = 32 } end end }
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
_G.KC_WIDGET_LEVELS = true                -- frame levels answered (widgets.lua): the resize corner's level is checked
rawset(UIParent, "frameLevel", 1)
local NS = KoboldsCandleNS
local W, H = NS.Window, NS.Hub
local st = W.state
local QUEST = 840                -- Conscript of the Horde (wavec_mock's quest)

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function shown(f) return f ~= nil and f.shown == true end
local function settle() client.run(0.1) end
-- a frame's first point -> its x, y offsets and what it is anchored to
local function at(f)
  local p = f and f.point
  if type(p) ~= "table" then return nil end
  return p[4], p[5], p[2], p[1]
end

-- ============================================================ the hub off (the default): today's window
ok(H.on() == false, "the hub is off by default")
W.toggle(true)
settle()
local b = W.built()
ok(shown(b.frame), "the window opens")
-- the game shows a new frame; the stand-in does not: shown here, then the window closed and opened again (a fresh
-- open: the switch compared, every scope painted), so a hub-off path that hid them is seen (review S01a SF5)
for _, k in ipairs({ "bar", "statusBar", "crumb" }) do b[k]:Show() end
W.toggle(false)
settle()
W.toggle(true)
settle()
local function recBounds(f) f.SetResizeBounds = function(self, a, b2, c, d) self.bounds = { a, b2, c, d } end end
recBounds(b.frame)
local offGripLevel = b.grip.frameLevel
-- the map's foot texts (its note, the pins' key): their anchors as CandleMap made them, and who they are given to
local function samePoint(a, c)
  if type(a) ~= "table" or type(c) ~= "table" then return false end
  for i = 1, 5 do if a[i] ~= c[i] then return false end end
  return true
end
local offNotePoint, offKeyPoint = b.map.note.point, b.map.legend.point
for _, fs in ipairs({ b.map.note, b.map.legend }) do fs.SetParent = function(self, p) self.parentSet = p end end
eq(b.frame.strata, "HIGH", "hub off: the window's strata as before")
eq(b.catcher.strata, "DIALOG", "hub off: the catcher's strata as before")
eq(b.hub, nil, "hub off: no holder is made")
ok(W.hubShown() == false and W.view.w == 1100 and W.view.h == 660, "hub off: today's default size, 1100 x 660 (" .. tostring(W.view.w) .. " x " .. tostring(W.view.h) .. ")")
ok(shown(b.bar) and shown(b.statusBar) and shown(b.crumb) and shown(b.side), "hub off: closed and opened again, the old bar, crumb line, status line and list column still show")
ok(type(offGripLevel) == "number", "hub off: the resize corner has its level (" .. tostring(offGripLevel) .. ")")
ok(offNotePoint and offNotePoint[2] == b.map.frame and offNotePoint[1] == "BOTTOMLEFT" and rawget(b.map.note, "parentSet") == nil,
  "hub off: the map's note on CandleMap's own frame, untouched (" .. tostring(offNotePoint and offNotePoint[1]) .. ", "
    .. tostring(offNotePoint and offNotePoint[2] == b.map.frame) .. ", " .. tostring(rawget(b.map.note, "parentSet")) .. ")")
local offMapPoint = { at(b.mapHost) }
local offBar = W.view.bar and table.concat(W.view.bar.views or {}, ",")
ok(H.host() ~= nil and type(H.host().dirty) == "function" and H.host().state == st, "the window handed the hub its host at the build")

-- ============================================================ /candle hub on, with the window open (and a popup open)
local flipPopup, flipWhy = CreateFrame("Frame", nil, UIParent), nil
ok(W.popup(flipPopup, function(why) flipWhy = why end) == true, "hub off: a popup opens")
client.slash("hub on")
settle()
ok(H.on() == true and W.hubShown() == true, "/candle hub on: the switch and the layout are on")
ok(flipWhy == "the layout changed" and not shown(flipPopup) and W.popupShown() == nil,
  "a popup open when the switch flips is closed, its owner told (" .. tostring(flipWhy) .. ")")
-- the strata (review S01a MF2): the game's map closed, the window stays below the game's "are you sure" boxes
local WMF = _G.WorldMapFrame
ok(WMF and not shown(WMF) and type(WMF.scripts.OnShow) == "function" and type(WMF.scripts.OnHide) == "function",
  "the game's map is closed and hooked (WorldMap.lua's listener)")
eq(b.frame.strata, "HIGH", "hub on, the game's map closed: the window keeps the old strata, under the game's boxes")
eq(b.catcher.strata, "DIALOG", "hub on, the game's map closed: the catcher one step above the window")
eq(b.picker.strata, "DIALOG", "hub on, the game's map closed: the zone list (a popup) with its catcher")
ok(W.hubRaised() == false, "hub on, the game's map closed: not raised")
do
  local pf, why = CreateFrame("Frame", nil, UIParent), nil
  ok(W.popup(pf, function(w2) why = w2 end) == true and pf.strata == "DIALOG", "a popup opens at DIALOG, above the HIGH window")
  WMF:Show()                               -- the game's map opens (its OnShow hook: WorldMap.lua's "show")
  eq(b.frame.strata, "DIALOG", "the game's map shown: the window rises to DIALOG, over the game's map (M1-069-D1)")
  eq(b.catcher.strata, "FULLSCREEN", "the game's map shown: the catcher one step above")
  ok(pf.strata == "FULLSCREEN" and shown(pf) and why == nil, "the popup open goes up with its catcher and stays open")
  eq(b.picker.strata, "FULLSCREEN", "the game's map shown: the zone list goes up too")
  WMF:Hide()                               -- the game's map closes
  ok(b.frame.strata == "HIGH" and b.catcher.strata == "DIALOG" and pf.strata == "DIALOG" and shown(pf),
    "the game's map closed: everything back down a step, the popup still open above the window")
  ok(W.strataLog.changes >= 2, "the strata changed twice (" .. tostring(W.strataLog.changes) .. ")")
  W.popupClose(pf)
end
-- the window opened from the game's map ("Compendium" there, the hub on): raised at once
W.toggle(false)
settle()
WMF.shown = true                           -- the game's map shown with no "show" heard: the open itself asks
NS.WorldMap.pressCompendium()
settle()
ok(shown(b.frame) and b.frame.strata == "DIALOG" and W.hubRaised() == true, "opened over the game's map: DIALOG at once")
WMF:Hide()
eq(b.frame.strata, "HIGH", "and back down when the game's map closes")
W.toggle(false)                            -- a fresh open again: the character's zone
settle()
W.toggle(true)
settle()
-- nothing saved (the resize corner never let go): the hub's default, 1440 x 966 (the stand-in's screen cannot be read)
ok(KoboldsCandleDB.settings.candleWin.w == nil and KoboldsCandleDB.settings.candleWin.h == nil, "nothing saved: no size in the saved settings")
ok(W.view.w == 1440 and W.view.h == 966, "hub on, nothing saved: the hub's default, 1440 x 966 (" .. tostring(W.view.w) .. " x " .. tostring(W.view.h) .. ")")
local WW, WH = W.view.w, W.view.h
ok(not shown(b.bar) and not shown(b.statusBar) and not shown(b.crumb), "hub on: the old bar, the crumb line and the status line are hidden")
eq(W.view.error, nil, "hub on: the paint raised nothing")

local R = H.rects(WW, WH, { ratio = W.mapRatio() })
eq(R.map.w .. "x" .. R.map.h .. " " .. R.tools.w .. "x" .. R.tools.h .. " " .. R.shelf.w .. "x" .. R.shelf.h .. " " .. R.side.w .. "x" .. R.side.h,
  "978x652 978x28 978x246 460x926", "the rectangles at the default size: the map, the strip, the shelf (nine rows), the side")
eq(R.bar.h, 38, "the top bar is 38 high (the 14 it gave up are the strip's)")
ok(type(NS.HubBar) == "table" and type(NS.HubBar.SIZE) == "table" and NS.HubBar.SIZE.h == NS.Hub.SIZE.bar,
  "the top bar's own height (HubBar.SIZE.h) is the rectangles' (Hub.SIZE.bar): " .. tostring(NS.HubBar and NS.HubBar.SIZE and NS.HubBar.SIZE.h))
local top = R.bar.y + R.bar.h
local function inBody(f, r, name)
  local x, y = at(f)
  ok(x == r.x - R.bar.x and y == -(r.y - top) and f.width == r.w and f.height == r.h,
    name .. " has its rectangle (" .. tostring(x) .. ", " .. tostring(y) .. ", " .. tostring(f.width) .. " x " .. tostring(f.height) .. ")")
end
do
  local hb = W.hubHolder("bar")
  local x, y, rel = at(hb)
  ok(rel == b.frame and x == R.bar.x and y == -R.bar.y and hb.width == R.bar.w and hb.height == R.bar.h and shown(hb),
    "the bar's holder lies over the window's top: " .. tostring(x) .. ", " .. tostring(y) .. ", " .. tostring(hb.width) .. " x " .. tostring(hb.height))
  ok(b.body.points[1][4] == R.bar.x and b.body.points[1][5] == -top, "the body starts under the bar")
  inBody(b.mapArea, R.map, "the map's box")
  inBody(W.hubHolder("shelf"), R.shelf, "the shelf's holder")
  inBody(W.hubHolder("side"), R.side, "the side holder")
  inBody(W.hubHolder("sidePage"), R.side, "the sidePage holder")
  inBody(b.side, R.side, "the quest's page column")
  -- the strip of one line under the map: its holder is the body's child at NS.Hub.rects' `tools` rectangle, never
  -- the map box's, and nothing of it reaches over the map
  local th = W.hubHolder("mapTools")
  inBody(th, R.tools, "the strip's holder (slot mapTools)")
  ok(th.parent == b.body and rawget(th, "allPoints") == nil, "the strip's holder is the body's child, not laid over the map's box")
  ok(R.tools.y == R.map.y + R.map.h and R.tools.y + R.tools.h == R.shelf.y, "the strip starts where the map ends and ends where the shelf starts")
  ok(th.mouse == true and type(th.scripts.OnMouseWheel) == "function", "the strip's holder takes the mouse and the wheel (the wheel over it never zooms the map)")
  -- the shelf's box ends at the window's inner bottom edge, as the side column does: nothing cut by the window
  ok(R.shelf.y + R.shelf.h == WH - 1 and R.side.y + R.side.h == WH - 1, "the shelf's box and the side column end at the window's inner bottom edge (" .. (R.shelf.y + R.shelf.h) .. ")")
  ok(type(hb.scripts.OnDragStart) == "function", "the bar's holder moves the window, as the old bar did")
  -- dragged by the bar's empty band: the holder takes the mouse, the top bar's own frame does not (it lies over it)
  local moved, stopped = 0, 0
  b.frame.StartMoving = function() moved = moved + 1 end
  b.frame.StopMovingOrSizing = function() stopped = stopped + 1 end
  ok(hb.mouse == true, "the bar's holder takes the mouse")
  hb.scripts.OnDragStart(hb)
  hb.scripts.OnDragStop(hb)
  ok(moved == 1 and stopped == 1, "a drag on the bar's empty band moves the window (" .. moved .. ", " .. stopped .. ")")
  local barRec = b.hub.slots.bar
  ok(barRec == nil or barRec.frame == hb or barRec.frame.mouse ~= true,
    "the top bar's own frame takes no mouse, so its empty band reaches the holder")
  -- fit "fill": the map's frame reaches under the shelf and the side; their holders take the mouse and the wheel
  local bad = {}
  for _, k in ipairs({ "shelf", "side", "sidePage" }) do
    local h = W.hubHolder(k)
    if not (h.mouse == true and type(h.scripts.OnMouseWheel) == "function") then bad[#bad + 1] = k end
  end
  ok(#bad == 0, "the shelf's and the side's holders take the mouse and the wheel: " .. table.concat(bad, ", "))
  -- nothing of the window's own on the map: its two chips stay hidden with the hub on
  ok(not shown(b.zoomB) and not shown(b.floorB), "the old chips over the map (Zoom, Floor) are hidden")
  -- the resize corner above every holder (the side reaches the window's bottom right) and shown (review S01a MF1)
  local gl, top2 = b.grip.frameLevel, 0
  for _, k in ipairs({ "bar", "shelf", "side", "sidePage", "mapTools" }) do
    local lv = W.hubHolder(k).frameLevel or 0
    if lv > top2 then top2 = lv end
  end
  ok(type(gl) == "number" and gl > top2 + 20 and shown(b.grip),
    "the resize corner lies above every holder and shows (" .. tostring(gl) .. " over " .. top2 .. ")")
end
-- each holder says what goes there until its slot is registered
do
  local defs, bad = H.slots(), {}
  for _, k in ipairs({ "bar", "shelf", "side", "mapTools" }) do
    local h = b.hub.holders[k]
    local want = defs[k] == nil
    if not (h and h.label.text == W.HUB_LABEL[k] and (h.label.shown == true) == want) then bad[#bad + 1] = k end
  end
  ok(#bad == 0, "each holder is labelled while its slot is not registered, and not once it is: " .. table.concat(bad, ", "))
end
ok(not shown(b.side) and W.sideHolds() == "side", "no quest open: the side holds slot \"side\"; the list column is hidden")

-- ============================================================ the shelf folded to its tab line: the map takes the room
do
  local HS = NS.HubShelf
  ok(type(HS) == "table" and type(HS.setShut) == "function", "HubShelf offers the fold")
  local n = W.hubLog.shut or 0
  HS.setShut(true)
  local Rs = H.rects(WW, WH, { ratio = W.mapRatio(), shelfShut = true })
  local got = W.view.hubRects
  ok(Rs.map.h > R.map.h and got and got.shelfShut == true and got.map.h == Rs.map.h and got.shelf.h == Rs.shelf.h
    and (W.hubLog.shut or 0) == n + 1,
    "folded: the rectangles cut again at once, the map's box taller (" .. tostring(got and got.map.h) .. ", open " .. R.map.h .. ")")
  inBody(b.mapArea, Rs.map, "folded: the map's box")
  inBody(W.hubHolder("mapTools"), Rs.tools, "folded: the strip follows the map down")
  inBody(W.hubHolder("shelf"), Rs.shelf, "folded: the shelf's holder (its tab line)")
  -- NEVER AN EMPTY BOX (review of 2026-12-14, Must fix 1): the folded shelf's holder is its tab strip alone, right
  -- under the strip; height the map cannot use is in no holder (the window's own ground), and /candle view says so
  do
    local sh = W.hubHolder("shelf")
    ok(Rs.shelf.h == HS.SIZE.tabs and sh.height == HS.SIZE.tabs, "folded: the shelf's holder is its tab strip alone (" .. tostring(sh.height) .. " high, the tab strip is " .. HS.SIZE.tabs .. ")")
    ok(Rs.shelf.y == Rs.tools.y + Rs.tools.h, "folded: the tab strip sits right under the strip")
    ok(type(Rs.rest) == "number" and Rs.rest >= 0 and Rs.shelf.y + Rs.shelf.h + Rs.rest == WH - 1,
      "folded: under it only the window's ground, to the window's inner bottom edge (" .. tostring(Rs.rest) .. ")")
    ok(got and got.rest == Rs.rest, "folded: the window's own cut says the same rest")
    local line
    for _, l in ipairs(W.hubLines()) do if l:find("hub boxes:", 1, true) then line = l end end
    local wantWords = Rs.rest > 0 and ("(folded, " .. Rs.rest .. " of ground under it)") or "(folded)"
    ok(line and line:find(wantWords, 1, true) ~= nil, "folded: /candle view says it: " .. wantWords .. " [" .. tostring(line) .. "]")
    io.write("NOTE: folded at " .. WW .. " x " .. WH .. ": map " .. Rs.map.w .. " x " .. Rs.map.h .. ", tab strip " .. Rs.shelf.h .. ", ground " .. Rs.rest .. "\n")
  end
  inBody(W.hubHolder("side"), Rs.side, "folded: the side column (it gives the map its spare width)")
  local mf = H.mapFit(Rs.map.w, Rs.map.h, W.mapRatio(), Rs.fit)
  ok(W.view.map and W.view.map.h == mf.h and W.view.map.w == mf.w, "folded: the map's picture laid out for the taller box")
  HS.setShut(false)
  got = W.view.hubRects
  ok(got and got.shelfShut == false and got.map.h == R.map.h and got.shelf.h == R.shelf.h, "opened again: the open boxes again")
  inBody(W.hubHolder("shelf"), R.shelf, "opened again: the shelf's holder")
  inBody(W.hubHolder("mapTools"), R.tools, "opened again: the strip")
end

-- ============================================================ the map in its box, still painting its marks
do
  local mf = H.mapFit(R.map.w, R.map.h, W.mapRatio(), R.fit)
  local v = W.view.map
  local x, y, rel = at(b.map.frame)
  ok(v and v.w == mf.w and v.h == mf.h and x == mf.x and y == -mf.y and rel == b.mapHost,
    "the map's picture sits as Hub.mapFit says (" .. tostring(v and v.w) .. " x " .. tostring(v and v.h) .. " at " .. tostring(x) .. ", " .. tostring(y) .. ")")
  ok(at(b.mapHost) == 0 and select(2, at(b.mapHost)) == 0, "no crumb line above the map: its host starts at the box's top")
  ok(#(W.view.markers or {}) > 0, "the map still paints its marks (" .. #(W.view.markers or {}) .. ")")
  -- NO BAND: the picture is the box
  ok(v and v.x == 0 and v.y == 0 and v.w == R.map.w and v.h == R.map.h and v.box.w == R.map.w and v.box.h == R.map.h,
    "the map's picture fills its box: no dark band (" .. tostring(v and v.w) .. " x " .. tostring(v and v.h) .. " in " .. R.map.w .. " x " .. R.map.h .. ")")
  -- the map's own foot texts lie on the map: with the hub on they are children of a frame that is never shown
  local quiet = b.hub.quiet
  ok(type(quiet) == "table" and quiet.parent == b.frame and not shown(quiet), "the window has a frame of its own that is never shown")
  ok(rawget(b.map.note, "parentSet") == quiet and rawget(b.map.legend, "parentSet") == quiet,
    "the map's note and key are given to it: they draw nowhere on the map")
  b.map.note:SetText("Map pieces for a stand-in zone are not known yet.")
  b.map.note:Show()
  local foot = W.mapFoot()
  ok(foot and foot.note == b.map.note and foot.key == b.map.legend and foot.hub == true and foot.noteShown == true
    and foot.noteText == "Map pieces for a stand-in zone are not known yet." and foot.marksLevel == b.marksLevel,
    "NS.Window.mapFoot() hands HubMapTools the note's words and says the window draws them nowhere")
  b.map.note:Hide()
  foot = W.mapFoot()
  ok(foot.noteShown == false and foot.noteText == nil, "a note CandleMap hid: no words")
  ok(not shown(quiet), "the quiet frame is still hidden")
  -- at 2x (the old window shows its Zoom chip there), and slot "mapTools" paints with the new zoom already noted
  local defs = H.slots()
  local realTools = defs.mapTools
  local sawZoom
  H.slot({ key = "mapTools", build = function(parent) return CreateFrame("Frame", nil, parent) end,
    paint = function() if sawZoom == nil then sawZoom = W.view.zoom and W.view.zoom.zoom or false end end })
  W.paint()
  sawZoom = nil
  W.zoomTo(2)
  settle()
  ok(math.abs((W.mapView() and W.mapView().zoom or 1) - 2) < 1e-6 and not shown(b.zoomB), "at 2x the old Zoom chip stays hidden (slot mapTools has Zoom)")
  ok(sawZoom and math.abs(sawZoom - 2) < 1e-6, "slot mapTools paints with the zoom already new (" .. tostring(sawZoom) .. ")")
  W.resetZoom()
  settle()
  if realTools then H.slot(realTools) end
  W.paint()
end
-- the coordinates read with the status line hidden
W.placeCoords()
ok(type(W.view.coords) == "table" and type(W.view.coords.text) == "string" and W.view.coords.text:find("You ", 1, true) ~= nil,
  "the coordinates' text is still kept in NS.Window.view.coords.text (\"" .. tostring(W.view.coords and W.view.coords.text) .. "\")")

-- ============================================================ Win.openZone closes the window's own popups
do
  local pf, why = CreateFrame("Frame", nil, UIParent), nil
  W.popup(pf, function(w2) why = w2 end)
  ok(W.openZone(st.zone) == true and why == "another zone" and not shown(pf) and W.popupShown() == nil,
    "Win.openZone closes a popup open (" .. tostring(why) .. ")")
end

-- ============================================================ a zone of another shape: the box cut again at once
do
  local m = b.map
  local realBox, realShow = m.canvasBox, m.Show
  local square = false
  rawset(m, "Show", function(self, ...) square = true return realShow(self, ...) end)
  rawset(m, "canvasBox", function(self, ...)
    local r = { realBox(self, ...) }
    if square then r[6] = { w = 600, h = 600 } end
    return unpack(r, 1, 6)
  end)
  local n = W.hubLog.reshaped or 0
  W.openZone(st.zone)
  settle()
  local want = H.rects(WW, WH, { ratio = 1 })
  local got = W.view.hubRects
  ok(got and got.map.w == want.map.w and got.map.h == want.map.h and got.side.w == want.side.w and (W.hubLog.reshaped or 0) == n + 1,
    "a map of another shape shown: the rectangles are cut for it in the same paint (" .. tostring(got and got.map.w) .. " x " .. tostring(got and got.map.h)
      .. ", wanted " .. want.map.w .. " x " .. want.map.h .. ")")
  rawset(m, "Show", nil)
  rawset(m, "canvasBox", nil)
  if m.Show ~= realShow then rawset(m, "Show", realShow) end
  if m.canvasBox ~= realBox then rawset(m, "canvasBox", realBox) end
  W.openZone(st.zone)
  settle()
  local back = W.view.hubRects
  ok(back and back.map.w == R.map.w and back.map.h == R.map.h, "the zone's own shape again: its rectangles again")
end

-- ============================================================ a popup at the new strata
do
  local pf = CreateFrame("Frame", nil, UIParent)
  local why
  ok(W.popup(pf, function(w2) why = w2 end) == true, "a popup opens in the hub")
  ok(pf.strata == "DIALOG" and b.catcher.strata == "DIALOG" and b.frame.strata == "HIGH" and shown(pf) and shown(b.catcher),
    "the game's map closed: the popup and its catcher are DIALOG, above the HIGH window; nothing else of ours above HIGH")
  b.catcher.scripts.OnClick(b.catcher)
  ok(why == "outside" and not shown(pf) and not shown(b.catcher), "a click outside closes it (" .. tostring(why) .. ")")
end

-- ============================================================ the Marks menu hung from a handed button
do
  local btn = CreateFrame("Button", nil, W.hubHolder("mapTools"))
  local closed
  ok(W.marksMenu(true, btn, function(why) closed = why end) == true, "the Marks menu opens from a handed button")
  local m = b.marksMenu
  local _, _, rel = at(m.frame)
  ok(rel == btn and m.frame.strata == select(2, W.strataNow()) and shown(b.catcher), "it hangs from that button, at the popups' strata")
  eq(W.view.marksAnchor, "handed", "its \"on\" look is the button owner's")
  W.marksMenu(false)
  ok(closed ~= nil and not shown(m.frame), "closed: the button's owner is told (" .. tostring(closed) .. ")")
  W.marksMenu(true)
  _, _, rel = at(m.frame)
  ok(rel == b.marksB, "opened with no button: it hangs from the old Marks chip again")
  W.marksMenu(false)
  -- handed with up = true (the hub's Marks button is under the map): the menu opens upward, over the map
  W.marksMenu(true, btn, nil, true)
  local px, py, prel, ppoint = at(m.frame)
  ok(prel == btn and ppoint == "BOTTOMRIGHT" and m.frame.point[3] == "TOPRIGHT" and px == 0 and py == 4,
    "handed with up: the menu's bottom right corner sits over the button's top right (" .. tostring(ppoint) .. " to " .. tostring(m.frame.point[3]) .. ", " .. tostring(py) .. ")")
  W.marksMenu(false)
  W.marksMenu(true, btn)
  px, py, prel, ppoint = at(m.frame)
  ok(prel == btn and ppoint == "TOPRIGHT" and m.frame.point[3] == "BOTTOMRIGHT" and py == -4, "the same button without up: it hangs down again")
  W.marksMenu(false)
  W.marksMenu(true)
  px, py, prel, ppoint = at(m.frame)
  ok(prel == b.marksB and ppoint == "TOPRIGHT", "the old chip never opens it upward")
  W.marksMenu(false)
end

-- ============================================================ the side rectangle: what it holds, one at a time
local seen = { built = {}, layout = {}, paints = {}, hides = {} }
for _, key in ipairs({ "side", "sidePage" }) do
  H.slot({ key = key,
    build = function(parent, host) seen.built[key] = (seen.built[key] or 0) + 1; seen.host = host; return CreateFrame("Frame", nil, parent) end,
    layout = function(_, w2, h2) seen.layout[key] = { w2, h2 } end,
    paint = function() seen.paints[key] = (seen.paints[key] or 0) + 1 end,
    hide = function() seen.hides[key] = (seen.hides[key] or 0) + 1 end })
end
W.paint()
ok(seen.built.side == 1 and seen.host == H.host() and seen.layout.side and seen.layout.side[1] == R.side.w and seen.layout.side[2] == R.side.h,
  "slot \"side\" is built once into its holder and laid out at the side rectangle's size")
ok(seen.built.sidePage == nil and W.sideHolds() == "side", "nothing picked: slot \"sidePage\" is not built")
ok((seen.paints.side or 0) >= 1, "slot \"side\" is painted")
H.select({ kind = "creature", id = 1, name = "A stand-in monster" })
ok(W.sideHolds() == "sidePage" and seen.built.sidePage == 1 and (seen.hides.side or 0) >= 1
  and shown(W.hubHolder("sidePage")) and not shown(W.hubHolder("side")),
  "a monster picked: slot \"sidePage\" holds the side, slot \"side\" is told it is hidden")
W.openQuest(QUEST)
settle()
ok(W.sideHolds() == "panel" and shown(b.side) and not shown(W.hubHolder("sidePage")) and (seen.hides.sidePage or 0) >= 1,
  "a quest opened: the quest's page holds the side")
eq(H.selected(), nil, "opening a quest clears the shelf's pick")
eq(W.panel().w, R.side.w, "the quest's page is as wide as the side rectangle")
W.back()
settle()
ok(W.sideHolds() == "side" and not shown(b.side), "the quest closed: the cards again")
H.select({ kind = "npc", id = 2 })
ok(W.sideHolds() == "side", "a pick that is not a monster leaves the cards")
H.select(nil)
-- the host's dirty: a slot painted again
do
  local n = seen.paints.side or 0
  H.host().dirty("side")
  ok((seen.paints.side or 0) == n + 1, "host.dirty(\"side\") paints the side again")
end

-- ============================================================ a view with bar = false
do
  ok(W.view({ key = "seamview", title = "Seam view", order = 90, bar = false,
    build = function(parent) return CreateFrame("Frame", nil, parent) end }) == true, "a view registers with bar = false")
  local listed
  for _, v in ipairs(W.views()) do if v.key == "seamview" then listed = v end end
  ok(listed ~= nil and listed.bar == false, "Win.views() still lists it")
  W.paintBar()
  local btn = b.viewBtns.seamview
  local inBar = false
  for _, k in ipairs(W.view.bar.views or {}) do if k == "seamview" then inBar = true end end
  ok(not inBar and (btn == nil or not shown(btn)), "it has no chip in the old bar")
  W.showView("seamview")
  settle()
  ok(W.currentView().key == "seamview" and not shown(b.mapArea) and not shown(W.hubHolder("shelf")) and not shown(W.hubHolder("side"))
    and shown(W.hubHolder("bar")), "shown: every hub slot but the bar gives its rectangle to the view")
  W.showView("zone")
  settle()
  ok(shown(b.mapArea) and shown(W.hubHolder("shelf")) and W.sideHolds() == "side", "back on the map: the shelf and the side again")
end

-- ============================================================ the map layers still place
do
  local ctx
  W.mapLayer({ key = "seamLayer", level = 5, place = function(_, c) ctx = { w = c.w, h = c.h } end })
  settle()
  local mf = H.mapFit(R.map.w, R.map.h, W.mapRatio(), R.fit)
  ok(ctx and ctx.w == mf.w and ctx.h == mf.h, "a map layer is placed over the map's picture in the hub (" .. tostring(ctx and ctx.w) .. " x " .. tostring(ctx and ctx.h) .. ")")
  W.paint()
  local bad, n = {}, 0
  for _, L in ipairs(W.layers()) do
    if L.key:find("people", 1, true) or L.key:find("dungeon", 1, true) or L.key:find("Dungeon", 1, true) or L.key:find("People", 1, true) then
      n = n + 1
      if not (L.last and L.last.shown == true) or (L.errors or 0) > 0 then bad[#bad + 1] = L.key .. " " .. tostring(L.err) end
    end
  end
  ok(n >= 1 and #bad == 0, "People's and Dungeon's layers still place in the hub (" .. n .. " layers): " .. table.concat(bad, "; "))
end

-- ============================================================ a dungeon's floor
-- (a dungeon of two floors held by the state, as Dungeon.lua hands one in; the chip's own path, paintMapUi). With the
-- hub on the chip over the map stays hidden: the floor is the strip's own button, which reads Win.view.floor
do
  local T = NS.HubMapTools
  local rec = b.hub.slots.mapTools
  local tp = rec and rec.frame and T.parts(rec.frame) or nil
  ok(type(tp) == "table" and type(tp.floorB) == "table", "slot mapTools is built: the strip has its Floor button")
  st.instance = { name = "A stand-in dungeon", floor = 1, floors = { { name = "Upper", map = 291 }, { name = "Lower", map = 292 } } }
  W.paintMapUi()
  ok(W.view.floor ~= nil and W.view.floor.of == 2 and W.view.floor.label == "Floor: Upper (1 of 2)",
    "a dungeon of two floors in the hub: Win.view.floor says the floor and its words (" .. tostring(W.view.floor and W.view.floor.label) .. ")")
  ok(not shown(b.floorB), "... and the old Floor chip over the map stays hidden")
  if tp then
    T.refresh(tp)
    ok(shown(tp.floorB) and NS.Skin.state[tp.floorB].fs.text == "Floor: Upper (1 of 2)", "the strip's Floor button shows with those words")
    local n = 0
    local real = st.setFloor
    rawset(st, "setFloor", function(self, i) n = n + 1 return real(self, i) end)
    tp.floorB.scripts.OnClick(tp.floorB, "LeftButton")
    rawset(st, "setFloor", nil)
    ok(n == 1, "a press on it asks the state for the next floor, once (" .. n .. ")")
  end
  ok(type(W.floorTip) == "function" and type(W.floorTip()) == "table" and #W.floorTip() >= 2, "Win.floorTip() answers the chip's tooltip rows")
  st.instance = false
  W.paintMapUi()
  ok(not shown(b.floorB) and W.view.floor == nil, "no dungeon: no floor")
  if tp then
    T.refresh(tp)
    ok(not shown(tp.floorB), "... and no Floor button in the strip")
  end
end

-- ============================================================ /candle hub off, with the window open: as before
-- (on a view the old bar has no chip for: the window goes back to the zone view)
W.showView("seamview")
settle()
ok(W.currentView().key == "seamview", "the hub on: the bar = false view shows")
b.mapUi.allPoints = nil                    -- the stand-in's ClearAllPoints keeps it: cleared so the check below can fail
client.slash("hub off")
settle()
ok(H.on() == false and W.hubShown() == false, "/candle hub off: the layout is off")
ok(W.currentView().key == "zone", "switched off on a view with no chip in the old bar: back on the zone view")
do
  local bd = b.frame.bounds or {}
  ok(bd[1] == 940 and bd[2] == 560 and bd[3] == 1900 and bd[4] == 1300,
    "hub off: the size bounds as before (" .. table.concat(bd, ", ") .. ")")
  local p1, p2 = b.body.points[1], b.body.points[2]
  ok(p1 and p1[1] == "TOPLEFT" and p1[2] == b.bar and p1[3] == "BOTTOMLEFT" and p2 and p2[1] == "BOTTOMRIGHT" and p2[2] == b.statusBar
    and p2[3] == "TOPRIGHT", "hub off: the body between the old bar and the status line again")
  local s1, s2 = b.side.points[1], b.side.points[2]
  ok(s1 and s1[1] == "TOPRIGHT" and s1[2] == b.body and s2 and s2[1] == "BOTTOMRIGHT" and s2[2] == b.body and b.side.width == W.SIZE.side,
    "hub off: the list column on the body's right, " .. W.SIZE.side .. " wide (" .. tostring(b.side.width) .. ")")
  ok(b.mapUi.allPoints == b.map.frame, "hub off: the chips' frame covers the map's picture again")
  eq(b.grip.frameLevel, offGripLevel, "hub off: the resize corner at its old level")
  ok(rawget(b.map.note, "parentSet") == b.map.frame and rawget(b.map.legend, "parentSet") == b.map.frame and samePoint(b.map.note.point, offNotePoint)
    and samePoint(b.map.legend.point, offKeyPoint), "hub off: the note and the key back on CandleMap's frame, at its own anchors")
  ok(W.mapFoot().hub == false, "hub off: mapFoot says so")
  W.zoomTo(2)
  settle()
  ok(shown(b.zoomB), "hub off: at 2x the old Zoom chip shows (so the hub's check above can fail)")
  W.resetZoom()
  settle()
  st.instance = { name = "A stand-in dungeon", floor = 1, floors = { { name = "Upper", map = 291 }, { name = "Lower", map = 292 } } }
  W.paintMapUi()
  ok(shown(b.floorB) and NS.Skin.state[b.floorB].fs.text == "Floor: Upper (1 of 2)", "hub off: the Floor chip over the map shows in a dungeon, as before")
  -- the hub switched on while that chip shows: it is off the map at once (applying the layout paints the map's
  -- chips, and that paint hides it: the ONE place that does); switched off again it is back
  do
    KoboldsCandleDB.settings.hub = true
    W.applyHub()
    ok(W.hubShown() == true and not shown(b.floorB), "the hub's layout applied while the old Floor chip shows: the chip is hidden at once")
    KoboldsCandleDB.settings.hub = false
    W.applyHub()
    ok(W.hubShown() == false and shown(b.floorB), "... and with the hub off again the chip is back")
  end
  st.instance = false
  W.paintMapUi()
  ok(not shown(b.floorB), "hub off: no dungeon, no Floor chip")
end
ok(b.frame.strata == "HIGH" and b.catcher.strata == "DIALOG" and b.picker.strata == "DIALOG", "hub off: the strata as before")
ok(W.view.w == 1100 and W.view.h == 660, "hub off: today's size again (" .. tostring(W.view.w) .. " x " .. tostring(W.view.h) .. ")")
ok(shown(b.bar) and shown(b.statusBar) and shown(b.crumb) and shown(b.side), "hub off: the old bar, crumb line, status line and list column again")
ok(not shown(W.hubHolder("bar")) and not shown(W.hubHolder("shelf")) and not shown(W.hubHolder("side")), "hub off: the holders hidden")
do
  local x, y = at(b.mapHost)
  ok(x == offMapPoint[1] and y == offMapPoint[2], "hub off: the map under the crumb line as before")
  ok(b.mapArea.points[2] and b.mapArea.points[2][1] == "BOTTOMRIGHT" and b.mapArea.points[2][4] == -W.SIZE.side, "hub off: the map's area left of the 384 column again")
  W.paintBar()
  eq(table.concat(W.view.bar.views or {}, ","), offBar, "hub off: the old bar's chips as before (the bar = false view has none)")
  eq(W.view.error, nil, "hub off: the paint raised nothing")
  W.placeCoords()
  ok(b.coords.text == W.view.coords.text, "hub off: the status line shows the coordinates again")
end

-- ============================================================ one saved size for both layouts (R23)
do
  local t = KoboldsCandleDB.settings.candleWin
  t.w, t.h = 1300, 800
  W.applyPlace()
  ok(b.frame.width == 1300 and b.frame.height == 800, "a saved 1300 x 800 serves the old layout")
  client.slash("hub on")
  settle()
  ok(b.frame.width == 1300 and b.frame.height == 800, "... and the hub")
  t.w, t.h = 2600, 1000
  W.applyPlace()
  ok(b.frame.width == 2600, "the hub on: a 2600 wide window is allowed (no 1900 cap)")
  client.slash("hub off")
  settle()
  ok(b.frame.width == 1100 and b.frame.height == 1000 and t.w == 2600 and t.h == 1000,
    "hub off: a width over the old cap reads as today's default, the height it allows is used, the saved size is kept ("
      .. tostring(b.frame.width) .. " x " .. tostring(b.frame.height) .. ", saved " .. tostring(t.w) .. ")")
  client.slash("hub on")
  settle()
  ok(b.frame.width == 2600 and b.frame.height == 1000, "hub on again: the saved 2600 x 1000 is back")
  t.w, t.h = nil, nil
  client.slash("hub off")
  settle()
end

-- ============================================================ the size of a window nobody resized (2026-12-14)
-- candleWin.w / .h are written in ONE place, the resize corner let go: no size saved is "the player never resized".
do
  local t = KoboldsCandleDB.settings.candleWin
  local function screen(sw, sh) UIParent.width, UIParent.height = sw, sh end
  client.slash("hub on")
  settle()
  ok(t.w == nil and t.h == nil and b.frame.width == 1440 and b.frame.height == 966, "nothing saved, a screen that cannot be read: 1440 x 966")
  screen(2140, 1200)
  W.applyPlace()
  ok(b.frame.width == 1440 and b.frame.height == 966, "the owner's screen (2140 x 1200): 1440 x 966 (" .. b.frame.width .. " x " .. b.frame.height .. ")")
  screen(1365, 768)
  W.applyPlace()
  ok(b.frame.width == 1201 and b.frame.height == 675, "a 1365 x 768 screen: 88% of it either way, 1201 x 675 (" .. b.frame.width .. " x " .. b.frame.height .. ")")
  ok(t.w == nil and t.h == nil, "the default is never written into the saved settings")
  -- whatever the hub answers for the default, the window is never larger than the screen
  do
    local real = NS.Hub.defaultSize
    NS.Hub.defaultSize = function() return 5000, 4000 end
    W.applyPlace()
    ok(b.frame.width == 1365 and b.frame.height == 768, "a default larger than the screen (a stand-in answer): cut to the screen, 1365 x 768 (" .. b.frame.width .. " x " .. b.frame.height .. ")")
    NS.Hub.defaultSize = real
    W.applyPlace()
  end
  screen(1000, 600)
  W.applyPlace()
  ok(b.frame.width == 940 and b.frame.height == 560, "a 1000 x 600 screen: never under the window's least, 940 x 560 (" .. b.frame.width .. " x " .. b.frame.height .. ")")
  -- the player lets go of the resize corner: THAT size is saved, and kept on every screen it fits
  screen(2140, 1200)
  W.applyPlace()
  b.frame.width, b.frame.height = 1200, 740
  b.grip.scripts.OnMouseUp(b.grip, "LeftButton")
  ok(t.w == 1200 and t.h == 740, "the resize corner let go at 1200 x 740: saved (" .. tostring(t.w) .. " x " .. tostring(t.h) .. ")")
  W.applyPlace()
  ok(b.frame.width == 1200 and b.frame.height == 740, "a size the player made is kept, though it is the old default's")
  screen(1100, 700)
  W.applyPlace()
  ok(b.frame.width == 1100 and b.frame.height == 700 and t.w == 1200, "on a smaller screen it is cut to the screen, never larger (" .. b.frame.width .. " x " .. b.frame.height .. "); the saved size is kept")
  -- a place saved for a smaller window: the larger default is put wholly on the screen
  screen(2140, 1200)
  t.w, t.h = nil, nil
  t.x, t.y = 1500, 300
  W.applyPlace()
  local p = b.frame.point
  ok(p and p[1] == "TOPLEFT" and p[3] == "BOTTOMLEFT" and p[4] == 2140 - 1440 and p[5] == 966 and t.x == 1500 and t.y == 300,
    "a saved place that would push the 1440 x 966 window off the screen: moved onto it (" .. tostring(p and p[4]) .. ", " .. tostring(p and p[5]) .. "), the saved place kept")
  t.x, t.y = 200, 1100
  W.applyPlace()
  p = b.frame.point
  ok(p and p[4] == 200 and p[5] == 1100, "a saved place that fits is used as it is (" .. tostring(p and p[4]) .. ", " .. tostring(p and p[5]) .. ")")
  client.slash("hub off")
  settle()
  t.x, t.y = 1500, 300
  W.applyPlace()
  p = b.frame.point
  ok(p and p[4] == 1500 and p[5] == 300 and b.frame.width == 1100 and b.frame.height == 660, "hub off: the saved place and today's size exactly as before (" .. tostring(p and p[4]) .. ", " .. tostring(p and p[5]) .. ")")
  t.x, t.y = nil, nil
  screen(0, 0)
  W.applyPlace()
end

-- ============================================================ switched while closed; the default stays off
W.toggle(false)
settle()
client.slash("hub on")
W.toggle(true)
settle()
ok(b.frame.strata == "HIGH" and W.hubShown() and W.view.w == 1440, "switched on while closed: the next open is the hub (the game's map closed: HIGH)")
client.slash("hub off")
settle()
ok(b.frame.strata == "HIGH" and not W.hubShown(), "and off again")
W.toggle(false)

local bad = {}
for _, line in ipairs(caughtLines()) do bad[#bad + 1] = tostring(line) end
for _, line in ipairs(client.chat) do
  local s = tostring(line)
  if s:find("could not", 1, true) or s:find("attempt to", 1, true) then bad[#bad + 1] = s end
end
ok(#bad == 0, "nothing caught and nothing said wrong in chat: " .. table.concat(bad, " | "))
t.done("hubseam_mock")
