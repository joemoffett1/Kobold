-- Every mark's switch in the Marks menu (slice S24 of the one-window plan, ticket M1-075, 2026-12-14;
-- notes/hub-marks-menu.md). People and places (the master switch and its four layers: party and raid members, spirit
-- healers, flight masters, towns and dungeon entrances) join the Marks menu beside the quest layers. One saved value,
-- two places that show it: the menu and the Settings panel's rows always agree, either way round. The same menu from
-- the hub's Marks button and from the old window's chip. Nothing here has been seen in game.
--   Part A, on the shared stand-in client: the rows, the popup rule, the switches both ways, the map repainted.
--   Part B, on the stand-in with REAL geometry (picture_client.lua): the menu at the window's smallest size, each row
--   a level above the popup and on top at its own centre; wrapped into two columns when long.
--   luajit tests/lua/hubmarksmenu_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

local PEOPLE_KEYS = { "people", "people-group", "people-graves", "people-flight", "people-places" }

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
  UIParent:SetSize(1360, 880)
end
local W, Hub, T, Sk, WM, P, Set = NS.Window, NS.Hub, NS.HubMapTools, NS.Skin, NS.WorldMap, NS.People, NS.Settings
local function saved() return KoboldsCandleDB.settings.people or {} end

-- the draw layer each kit rectangle was made on (the hover fill must be BACKGROUND, never HIGHLIGHT)
local layerOf = setmetatable({}, { __mode = "k" })
do
  local realRect = Sk.rect
  Sk.rect = function(parent, colour, layer, ...)
    local tex = realRect(parent, colour, layer, ...)
    if isTable(tex) then layerOf[tex] = layer end
    return tex
  end
end
-- the colour each texture was last filled with (the stand-in texture keeps none of its own)
local fillOf = setmetatable({}, { __mode = "k" })
do
  local realFill = Sk.fill
  Sk.fill = function(tex, c, ...)
    if isTable(tex) then fillOf[tex] = c end
    return realFill(tex, c, ...)
  end
end

-- nothing saved for people before the menu is used (no default changes by opening it)
local before = {}
for _, k in ipairs({ "on", "group", "graves", "flight", "places" }) do before[k] = saved()[k] end

Hub.set(true)
client.slash("look")
client.run(0.3)
ok(W.frame() and W.frame():IsShown(), "the window is open with the hub on")
local o
do
  local holder = type(W.hubHolder) == "function" and W.hubHolder("mapTools") or nil
  for _, fr in ipairs(client.frames) do
    if holder and fr.parent == holder and T.parts(fr) then o = T.parts(fr) end
  end
end
ok(o ~= nil, "the hub's map tools are built (the Marks button is there)")

local menu, rowOf
local function readRows()
  rowOf = {}
  for _, r in ipairs(menu and menu.rows or {}) do if r.b.shown and r.item then rowOf[r.item.key] = r end end
end
local function press(r) r.b.scripts.OnClick(r.b, "LeftButton") end

-- the hub's Marks button opens the window's own menu, as its popup
do
  local okM = o and pcall(T.pressMarks, o)
  menu = W.built() and W.built().marksMenu
  ok(okM and menu ~= nil, "the hub's Marks button opens the window's Marks menu")
  local fr, kind = W.popupShown()
  ok(menu and fr == menu.frame and kind == "marks", "the menu is the window's own popup (kind " .. tostring(kind) .. ")")
  readRows()
end

-- the rows: the quest layers, then people and places, then the rest; 5 more than before S24
-- + 1: "Neighbouring zones" (2026-12-14, Marks.nearJob)
local nBefore = #WM.LAYERS + 2 + (WM.hasTerrain() and 2 or 0) + (WM.hasBossMarks() and 1 or 0)
local nAfter = #(menu and menu.items or {})
eq(nAfter, nBefore + 5, "the menu has " .. nBefore .. " rows before S24 and five more after (" .. nAfter .. ")")
io.write("rows: " .. nBefore .. " before S24, " .. nAfter .. " now (terrain " .. tostring(WM.hasTerrain())
  .. ", bosses " .. tostring(WM.hasBossMarks()) .. ")\n")
do
  local order = {}
  for i, it in ipairs(menu and menu.items or {}) do order[it.key] = i end
  local inPlace = true
  for i, k in ipairs(PEOPLE_KEYS) do if order[k] ~= #WM.LAYERS + i then inPlace = false end end
  ok(inPlace, "people and places follow the quest layers, the master switch first, in People.LAYERS' order")
  local allShown = true
  for _, k in ipairs(PEOPLE_KEYS) do if not rowOf[k] then allShown = false end end
  ok(allShown, "each of the five switches has a shown row in the Marks menu")
end

-- the words are the Settings panel's own (one setting, the same name in both places)
do
  local label = {}
  for _, s in ipairs(Set.model()) do for _, r in ipairs(s.rows) do label[r.key] = r.label end end
  local same = rowOf.people and label["people.on"] == rowOf.people.item.text
  for _, l in ipairs(P.LAYERS) do
    local r = rowOf["people-" .. l.key]
    if not (r and label["people." .. l.key] == r.item.text) then same = false end
  end
  ok(same, "each row reads as its Settings row does (\"" .. tostring(label["people.flight"]) .. "\" ...)")
end

-- the four layers stand under their master switch (indented)
do
  local function boxX(r)
    local p = rawget(r.box, "point")     -- a stand-in texture keeps its last point
    if isTable(p) and p[2] == r.b and p[1] == "LEFT" then return p[4] end
    return nil
  end
  local m, c = boxX(rowOf.people), boxX(rowOf["people-flight"])
  ok(m and c and c - m == WM.MENU_INDENT, "the four layers are indented under the master switch (" .. tostring(m) .. " / " .. tostring(c) .. ")")
end

-- the popup rule: a hover is a BACKGROUND fill shown on enter, hidden on leave; no HIGHLIGHT texture in the menu
do
  local good, high = true, false
  for _, r in ipairs(menu and menu.rows or {}) do
    if layerOf[r.hl] ~= "BACKGROUND" then good = false end
    r.b.scripts.OnEnter(r.b)
    if r.hl.shown ~= true then good = false end
    r.b.scripts.OnLeave(r.b)
    if r.hl.shown ~= false then good = false end
  end
  for _, layer in pairs(layerOf) do if layer == "HIGHLIGHT" then high = true end end
  ok(good, "each row's hover is a BACKGROUND fill, shown on enter and hidden on leave")
  ok(not high, "no HIGHLIGHT texture is made (it would draw over the text)")
  local own = true
  for _, r in ipairs(menu and menu.rows or {}) do if r.b.parent ~= menu.frame or r.b.kind ~= "Button" then own = false end end
  ok(own, "each row is its own Button, a child of the popup")
end

-- no default changes: all five on, nothing saved by opening the menu
do
  local ticks = true
  for _, k in ipairs(PEOPLE_KEYS) do if rowOf[k].tick.shown ~= true then ticks = false end end
  ok(ticks, "all five are ticked: People's defaults (on), unchanged")
  local same = true
  for k, v in pairs(before) do if saved()[k] ~= v then same = false end end
  for _, k in ipairs({ "on", "group", "graves", "flight", "places" }) do if saved()[k] ~= nil then same = false end end
  ok(same, "opening the menu saved nothing")
end

-- a switch flipped in the menu: saved, ticked off, the map repainted at once, Settings shows the same
do
  -- one flight master this character knows on the map shown (Durotar), as people_mock.lua sets it
  client.state.taxi[1411] = { { nodeID = 23, name = "Orgrimmar, Durotar", faction = 1, position = { x = 0.45, y = 0.10 },
    isUndiscovered = false } }
  local db = KoboldsCandleDB
  local key = NS.charKey()
  db.chars[key] = db.chars[key] or {}
  db.chars[key].taxi, db.chars[key].taxiBy = { [23] = true }, "state"
  P.dirty("flight")
  client.run(0.2)
  local placed0 = P.log.flight.placed
  local drawn0 = P.view.flight and P.view.flight.n or 0
  ok(drawn0 > 0, "a flight master is drawn on the hub's map before the switch (" .. drawn0 .. ")")
  press(rowOf["people-flight"])
  readRows()
  ok(P.layer("flight") == false and saved().flight == false, "a click on Flight masters switches the layer off and saves it")
  ok(rowOf["people-flight"].tick.shown == false, "its tick goes at once")
  ok(W.marksMenuShown() == true, "the menu stays open (one switch after another)")
  client.run(0.1)
  ok(P.log.flight.placed > placed0 and (P.view.flight and P.view.flight.n or 0) == 0 and P.log.flight.last == "switched off",
    "the map is repainted at once: no flight master drawn (" .. tostring(P.log.flight.last) .. ")")
  local row
  for _, s in ipairs(Set.model()) do for _, r in ipairs(s.rows) do if r.key == "people.flight" then row = r end end end
  ok(row and row.value == false and row.text == "off", "the Settings row reads off")
  press(rowOf["people-flight"])
  readRows()
  client.run(0.1)
  ok(P.layer("flight") == true and rowOf["people-flight"].tick.shown == true, "a second click switches it on again, ticked")
  eq(P.view.flight and P.view.flight.n or 0, drawn0, "and the flight masters are drawn again")
  -- the quest layers keep working beside them
  local was = WM.layer("done", "window")
  press(rowOf.done)
  readRows()
  ok(WM.layer("done", "window") == not was and rowOf.done.tick.shown == not was, "a quest layer's row still switches its layer")
  press(rowOf.done)
  readRows()
end

-- the reverse: a Settings row changed while the menu is open: the menu's tick follows at once
do
  local okC = Set.change("people.graves", false)
  readRows()
  ok(okC and rowOf["people-graves"].tick.shown == false, "Settings switches spirit healers off: the open menu's tick goes at once")
  Set.change("people.graves", true)
  readRows()
  ok(rowOf["people-graves"].tick.shown == true, "and back on: ticked again")
  client.slash("people places off")
  readRows()
  ok(P.layer("places") == false and rowOf["people-places"].tick.shown == false, "/candle people places off: the tick follows too")
  client.slash("people places on")
  readRows()
  ok(rowOf["people-places"].tick.shown == true, "/candle people places on: ticked again")
end

-- the master switch: off greys the four (as Settings does) and a click on a grey row changes nothing
do
  press(rowOf.people)
  readRows()
  ok(P.on() == false and saved().on == false and rowOf.people.tick.shown == false, "People and places off from the menu, saved")
  local grey = true
  for i = 2, #PEOPLE_KEYS do if rowOf[PEOPLE_KEYS[i]].grey ~= true then grey = false end end
  ok(grey, "the four layers are drawn grey under it")
  -- S24 review S1: the whole row faint, as Settings draws it: the tick C.faint, the box's edge C.line
  local faint = true
  for i = 2, #PEOPLE_KEYS do
    local r = rowOf[PEOPLE_KEYS[i]]
    if fillOf[r.tick] ~= Sk.C.faint or fillOf[r.boxEdge.top] ~= Sk.C.line then faint = false end
  end
  ok(faint, "a grey row's tick and box edge are drawn faint too (a kept tick does not read as on)")
  ok(fillOf[rowOf.take.tick] == Sk.C.chipOn and fillOf[rowOf.take.boxEdge.top] == Sk.C.chipEdge,
    "a row that is not grey keeps its full tick and edge")
  press(rowOf["people-group"])
  readRows()
  ok(P.layer("group") == true and saved().group == nil, "a click on a grey row changes nothing (Settings refuses it there too)")
  local row
  for _, s in ipairs(Set.model()) do for _, r in ipairs(s.rows) do if r.key == "people.group" then row = r end end end
  ok(row and type(row.grey) == "string", "the Settings row is grey too: " .. tostring(row and row.grey))
  Set.change("people.on", true)
  readRows()
  ok(P.on() == true and rowOf.people.tick.shown == true and rowOf["people-group"].grey == false,
    "Settings switches People and places on: the menu follows, the four not grey")
  ok(fillOf[rowOf["people-group"].tick] == Sk.C.chipOn and fillOf[rowOf["people-group"].boxEdge.top] == Sk.C.chipEdge,
    "and their ticks and edges are full again")
end

-- the Settings panel, next opened, shows what the menu set
do
  press(rowOf["people-flight"])
  W.marksMenu(false)
  local okO = pcall(Set.open)
  local v = Set.view and Set.view.rows and Set.view.rows["people.flight"]
  ok(okO and v and v.value == false, "the Settings panel opened next shows Flight masters off (" .. tostring(v and v.text) .. ")")
  pcall(Set.close)
  P.setLayer("flight", true)
end

-- the old window (the hub off): its chip opens the very same menu, with the same rows
do
  Hub.set(false)
  client.run(0.3)
  if not (W.frame() and W.frame():IsShown()) then W.toggle(true) client.run(0.3) end
  local chip = W.built() and W.built().marksB
  ok(chip ~= nil, "the old window has its Marks chip")
  if chip and chip.scripts.OnClick then chip.scripts.OnClick(chip, "LeftButton") end
  client.run(0.1)
  ok(W.marksMenuShown() == true and W.built().marksMenu == menu, "the chip opens the same menu (one menu, two buttons)")
  readRows()
  local all = true
  for _, k in ipairs(PEOPLE_KEYS) do if not rowOf[k] then all = false end end
  ok(all and #menu.items == nAfter, "with the hub off the menu has the same " .. nAfter .. " rows")
  press(rowOf["people-places"])
  readRows()
  ok(P.layer("places") == false and rowOf["people-places"].tick.shown == false, "and its switches work there too")
  press(rowOf["people-places"])
  W.marksMenu(false)
end

-- no menu without People.lua: the rows simply are not there
do
  local realP = NS.People
  NS.People = nil
  W.marksMenu(true)
  readRows()
  ok(rowOf.people == nil and #menu.items == nBefore, "People.lua missing: the menu has its " .. nBefore .. " rows, nothing raised")
  W.marksMenu(false)
  NS.People = realP
end
ok(#client.errors == 0, "no error raised in the whole part (" .. tostring(client.errors[1]) .. ")")

---------------------------------------------------------------------------------------------------------------
-- Part B: real geometry at the window's smallest size
---------------------------------------------------------------------------------------------------------------
do
  local PC = dofile(here .. "picture_client.lua")
  local pcClient = PC.client
  local SCREEN = { w = 1360, h = 880, scale = 1 }
  local STRATA = { WORLD = 1, BACKGROUND = 2, LOW = 3, MEDIUM = 4, HIGH = 5, DIALOG = 6, FULLSCREEN = 7, FULLSCREEN_DIALOG = 8, TOOLTIP = 9 }
  local function mouseOf(fr)
    local s = PC.P(fr)
    local fl = s.flags or {}
    if fl.EnableMouse then return fl.EnableMouse[1] and true or false end
    if s.kind == "Button" or s.kind == "CheckButton" then return true end
    for _, k in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick", "OnEnter", "OnLeave" }) do if s.scripts[k] then return true end end
    return false
  end
  local function inside(fr, x, y)
    local r = PC.rectOf(fr)
    return r and x >= r[1] and x <= r[3] and y >= r[2] and y <= r[4]
  end
  local function hitAt(x, y)
    local best, bs, bl, bi
    local function walk(fr, clipped)
      local s = PC.P(fr)
      if not s or not s.isFrame or not s.shown then return end
      local h = inside(fr, x, y)
      if not clipped and h and mouseOf(fr) then
        local st, lv = STRATA[fr:GetFrameStrata()] or 4, fr:GetFrameLevel() or 0
        if not best or st > bs or (st == bs and (lv > bl or (lv == bl and s.id > bi))) then best, bs, bl, bi = fr, st, lv, s.id end
      end
      local cut = clipped or (s.clips and not h)
      for _, k in ipairs(s.kids) do walk(k, cut) end
    end
    walk(_G.UIParent, false)
    return best
  end
  local function within(a, b) return a and b and a[1] >= b[1] - 0.5 and a[2] >= b[2] - 0.5 and a[3] <= b[3] + 0.5 and a[4] <= b[4] + 0.5 end

  local S = pcClient.defaultState()
  PC.install(S, SCREEN)
  PC.load(dir)
  pcClient.login()
  local N2 = KoboldsCandleNS
  local W2, T2, WM2 = N2.Window, N2.HubMapTools, N2.WorldMap
  local Z = W2.SIZE
  N2.settings().candleWin = { w = Z.minW, h = Z.minH }
  N2.Hub.set(true)
  pcClient.slash("look")
  PC.settle(0.5)
  local wr = PC.rectOf(W2.frame())
  ok(wr and math.abs((wr[3] - wr[1]) - Z.minW) < 1 and math.abs((wr[4] - wr[2]) - Z.minH) < 1,
    "B: the window at its smallest, " .. Z.minW .. " x " .. Z.minH .. " (" .. (wr and string.format("%.0f x %.0f", wr[3] - wr[1], wr[4] - wr[2]) or "?") .. ")")
  local h2 = type(W2.hubHolder) == "function" and W2.hubHolder("mapTools") or nil
  local o2
  if h2 then for _, k in ipairs(PC.P(h2).kids) do if T2.parts(k) then o2 = T2.parts(k) end end end
  ok(o2 ~= nil, "B: the hub's Marks button is there")
  if o2 then T2.pressMarks(o2) end
  PC.settle(0.2)
  local m2 = W2.built() and W2.built().marksMenu
  ok(m2 and W2.marksMenuShown(), "B: the menu is open")
  local function geometry(label, inWindow)
    local mr = PC.rectOf(m2.frame)
    if inWindow then
      ok(within(mr, wr), "B" .. label .. ": the whole menu lies inside the window (" .. (mr and string.format("%.0f,%.0f .. %.0f,%.0f", mr[1], mr[2], mr[3], mr[4]) or "?") .. ")")
    end
    local inMenu, above, onTop, n = true, true, true, 0
    local ml = m2.frame:GetFrameLevel()
    for _, r in ipairs(m2.rows) do
      if PC.P(r.b).shown then
        n = n + 1
        local rr = PC.rectOf(r.b)
        if not within(rr, mr) then inMenu = false end
        if r.b:GetFrameLevel() ~= ml + 1 then above = false end
        if not (rr and hitAt((rr[1] + rr[3]) / 2, (rr[2] + rr[4]) / 2) == r.b) then onTop = false end
      end
    end
    eq(n, #m2.items, "B" .. label .. ": every row is shown")
    ok(inMenu, "B" .. label .. ": every row lies inside the menu")
    ok(above, "B" .. label .. ": every row is a level above the popup's (" .. tostring(ml) .. " + 1)")
    ok(onTop, "B" .. label .. ": every row takes the click at its own centre")
    return mr
  end
  -- a repaint sets each row's own level (not left to the child's default): put wrong, painted again, put right
  for _, r in ipairs(m2.rows) do r.b:SetFrameLevel(1) end
  WM2.paintMenuOf(m2)
  local mr = geometry("", true)
  eq(m2.cols, 1, "B: " .. #m2.items .. " rows stand in one column")
  -- S24 review S2: every label is one line (word wrap off), so a long one is cut, never run into the next row. The kit's
  -- Skin.text already makes its texts one line; the menu sets it again on each paint, so a label switched to wrap
  -- elsewhere is put back: switched on here, painted again, required off
  for _, r in ipairs(m2.rows) do r.fs:SetWordWrap(true) end
  WM2.paintMenuOf(m2)
  local oneLine = true
  for _, r in ipairs(m2.rows) do if PC.P(r.b).shown and PC.P(r.fs).wrap ~= false then oneLine = false end end
  ok(oneLine, "B: every label has word wrap off (one line)")
  -- the fix round: at the smallest window the menu ends inside the map's box (rows closed up, not under MENU_MIN_ROW)
  local box = PC.rectOf(h2)
  ok(box and mr[4] <= box[4] + 0.5, "B: " .. #m2.items .. " rows end inside the map's box (" .. string.format("%.0f", mr[4])
    .. " <= " .. (box and string.format("%.0f", box[4]) or "?") .. ") at a pitch of " .. tostring(m2.pitch))
  ok(m2.pitch >= WM2.MENU_MIN_ROW and m2.pitch < WM2.MENU_ROW, "B: the rows closed up, not under " .. WM2.MENU_MIN_ROW .. " (" .. tostring(m2.pitch) .. ")")
  do   -- one row more (S17-f adds one; "Neighbouring zones" another): one row more than today still inside the box
    local nNow = #m2.items
    local PL = N2.People.LAYERS
    PL[#PL + 1] = { key = "s24extra", label = "One more row", def = false, level = 0, cap = 1 }
    WM2.paintMenuOf(m2)
    PC.settle(0.1)
    local r16 = PC.rectOf(m2.frame)
    ok(#m2.items == nNow + 1 and r16 and r16[4] <= box[4] + 0.5 and m2.pitch >= WM2.MENU_MIN_ROW,
      "B: " .. #m2.items .. " rows also end inside the map's box (pitch " .. tostring(m2.pitch) .. ", " .. string.format("%.0f", r16 and r16[4] or -1) .. ")")
    PL[#PL] = nil
    WM2.paintMenuOf(m2)
    PC.settle(0.1)
  end
  io.write(string.format("B: menu %.0f x %.0f, %d rows, window %d x %d; menu %.0f,%.0f .. %.0f,%.0f in window %.0f,%.0f .. %.0f,%.0f\n",
    mr[3] - mr[1], mr[4] - mr[2], #m2.items, Z.minW, Z.minH, mr[1], mr[2], mr[3], mr[4], wr[1], wr[2], wr[3], wr[4]))
  -- the one column's most (MENU_MAX_ROWS) still fits under the button inside the smallest window
  local room = wr[4] - mr[2]
  ok(room >= 12 + WM2.MENU_MAX_ROWS * WM2.MENU_ROW, "B: room for " .. WM2.MENU_MAX_ROWS .. " rows under the button ("
    .. string.format("%.0f", room) .. " >= " .. (12 + WM2.MENU_MAX_ROWS * WM2.MENU_ROW) .. ")")
  -- a longer menu wraps into a second column beside the first (its fit in the window is not claimed: see the note)
  local most = WM2.MENU_MAX_ROWS
  WM2.MENU_MAX_ROWS = 8
  WM2.paintMenuOf(m2)
  PC.settle(0.1)
  eq(m2.cols, 2, "B: more rows than MENU_MAX_ROWS: two columns")
  local mr2 = geometry(" (two columns)", false)
  ok(mr2 and (mr2[4] - mr2[2]) < (mr[4] - mr[2]) and (mr2[3] - mr2[1]) > (mr[3] - mr[1]), "B: the two columns are shorter and wider")
  WM2.MENU_MAX_ROWS = most
  WM2.paintMenuOf(m2)
end

t.done("hubmarksmenu_mock")
