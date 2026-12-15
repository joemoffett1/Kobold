-- S22 (2026-12-13): "A click on the map goes into the zone".
-- needs: kobold-db
-- The owner saw in game (2026-12-12) that clicking the map
-- of Candle's window does not move to another map; the cause is NOT established (notes/hub-mapclick.md lists the
-- candidates). This file holds what was built against each candidate that could be closed without a look in game,
-- and the print that settles the rest (/candle view).
--
-- Part A, on the shared stand-in (tests/lua/client.lua): clicks through the canvas's OWN scripts, with the game's
--   events fired between; a press that slips; an error on the way; a map the game names that is not in the list; a
--   click on a mark, a badge or a pin that is not that frame's own; what /candle view prints and saves.
-- Part B, on the stand-in with REAL geometry (tests/lua/picture_client.lua): the click is given to the frame that is
--   on top at the cursor, found by rectangle, strata and level, as the game is TAKEN to deliver it (the rules are
--   written out at hitAt below; none is a Forever fact, none was seen in game). This is the part the older tests
--   did not have: they called the canvas's scripts directly and so could not see a frame lying over the map.
--
--   luajit tests/lua/mapclick_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function has(text, part) return type(text) == "string" and text:find(part, 1, true) ~= nil end

---------------------------------------------------------------------------------------------------------------
-- Part A
---------------------------------------------------------------------------------------------------------------
do
  local client = dofile(here .. "client.lua")
  local files = {}
  local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()

  local RECTS = { [1411] = { 0.55, 0.75, 0.40, 0.70 }, [1413] = { 0.30, 0.50, 0.40, 0.70 }, [1454] = { 0.60, 0.65, 0.42, 0.48 },
    [2524] = { 0.05, 0.10, 0.05, 0.10 } }
  local cur = { 0, 0 }

  local function boot()
    client.install()
    _G.UISpecialFrames = {}
    local loaded, err = pcall(client.load, dir, files)
    check(loaded, "A: every file loads: " .. tostring(err))
    _G.C_Texture = { GetAtlasInfo = function() return nil end }
    local realRect = C_Map.GetMapRectOnMap
    C_Map.GetMapRectOnMap = function(id, top)
      local r = RECTS[id]
      if r and top == 1414 then return r[1], r[2], r[3], r[4] end
      return realRect(id, top)
    end
    _G.GetCursorPosition = function() return cur[1], cur[2] end
    client.login()
    pcall(client.slash, "look")
    local NS = KoboldsCandleNS
    return NS, NS.Window, NS.Window.built().map
  end
  local function said(word)
    local from = #client.chat
    client.slash(word)
    local out = {}
    for i = from + 1, #client.chat do out[#out + 1] = client.chat[i] end
    return table.concat(out, "\n"), out
  end
  local function at(c, fx, fy)
    local s = c:GetEffectiveScale() or 1
    cur[1], cur[2] = (c:GetLeft() + fx * c.kW) * s, (c:GetTop() - fy * c.kH) * s
  end
  -- a click as the game delivers it to the canvas: entered, pressed, one frame, let go. slip: the cursor moves that
  -- many units between the press and the release
  local function click(m, fx, fy, b, slip)
    local c = m.canvas
    at(c, fx, fy)
    c.scripts.OnEnter(c)
    c.scripts.OnMouseDown(c, b)
    if slip then cur[1] = cur[1] + slip * (c:GetEffectiveScale() or 1) end
    if c.scripts.OnUpdate then c.scripts.OnUpdate(c, 0.02) end
    c.scripts.OnMouseUp(c, b)
    client.tick(0.5)
  end
  -- what the game sends while the player stands still with the window open (no change of zone)
  local function quiet()
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "ZONE_CHANGED", "UPDATE_FACTION", "QUEST_DATA_LOAD_RESULT", "SKILL_LINES_CHANGED",
      "QUEST_LOG_UPDATE" }) do
      client.fire(e)
      client.tick(0.3)
    end
    client.run(1)
  end

  -- ---- the print: /candle view says what the clicks met, and it is saved ---------------------------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A print: " .. n) end
    ok(m:Current() == 1411 and W.state.zone == "m1411", "the window opens on Durotar")
    local text = said("view")
    ok(has(text, "view: /candle view full"), "/candle view still says its words")
    ok(has(text, "map clicks: presses 0, releases 0") and has(text, "no click on the map yet"), "/candle view says the map's clicks (none yet)")
    ok(not has(text, "popup: none open"), "/candle view is not the old whole status (M1-055 stays)")
    click(m, 0.5, 0.5, "RightButton")
    ok(m:Current() == 1414, "a right click goes up to Kalimdor")
    click(m, 0.40, 0.55, "LeftButton")
    ok(m:Current() == 1413 and W.state.zone == "m1413", "a left click on the Barrens enters it and the list follows")
    local t2, lines = said("view clicks")
    ok(not has(t2, "view: /candle view full"), "/candle view clicks: the clicks alone")
    ok(has(t2, "map clicks: presses 2, releases 2, drags 0"), "the presses and releases that reached the map are counted (" .. tostring(lines[1]):sub(1, 70) .. ")")
    ok(has(t2, "right on map 1411") and has(t2, "into the map above, 1414"), "the right click is told with the map it was made ON")
    ok(has(t2, "left on map 1414 at 0.40, 0.55 (4 zones to click") and has(t2, "into map 1413"), "the left click is told with the map it was made on and where it went")
    ok(has(t2, "map shown: 1413 The Barrens") and has(t2, "zones to click 0") and has(t2, "a right click goes to: map 1414"), "the map shown, its zones and where a right click goes")
    ok(has(t2, "cursor: 0.400, 0.550 of the map") and has(t2, "the game names map 1413"), "the cursor and what the game names under it now")
    ok(has(t2, "map frames: canvas: shown") and has(t2, "over the map: quest marks shown"), "the map's frames and what lies over the map")
    -- what has the mouse: named when it is a frame of ours
    local focus = m.canvas
    _G.GetMouseFoci = function() return { focus } end
    ok(has(said("view clicks"), "mouse is over: THE MAP (its canvas)"), "the mouse over the map: said so")
    focus = W.built().catcher
    ok(has(said("view clicks"), "mouse is over: THE POPUP CATCHER"), "the mouse over the popup catcher: said so")
    focus = W.built().markerPool[1] and W.built().markerPool[1].b or {}
    ok(has(said("view clicks"), "mouse is over: a quest mark (1)") or has(said("view clicks"), "mouse is over: a badge (1)"), "the mouse over a mark: said so")
    focus = { GetDebugName = function() return "SomeoneElsesFrame" end }
    ok(has(said("view clicks"), "mouse is over: ANOTHER FRAME (SomeoneElsesFrame)"), "the mouse over a frame that is not ours: named")
    _G.GetMouseFoci = nil
    ok(has(said("view clicks"), "mouse is over: not readable"), "without the game's call: said so, no error")
    -- saved for reading after /reload (Core.lua's collect.said)
    said("view")
    local keep = KoboldsCandleDB and KoboldsCandleDB.collect and KoboldsCandleDB.collect.said or {}
    local one = keep["view clicks"] and table.concat(keep["view clicks"].lines or {}, "\n") or ""
    local two = keep["view"] and table.concat(keep["view"].lines or {}, "\n") or ""
    ok(has(one, "map clicks: presses 2") and has(two, "map clicks: presses 2"), "what both words print is in the saved file after /reload")
  end

  -- ---- candidate 6: the map does not go back by itself after a click -----------------------------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A stays: " .. n) end
    click(m, 0.5, 0.5, "RightButton")
    quiet()
    ok(m:Current() == 1414, "on the continent after the game's events and two seconds (" .. tostring(m:Current()) .. ")")
    click(m, 0.40, 0.55, "LeftButton")
    quiet()
    ok(m:Current() == 1413 and W.state.zone == "m1413", "in the Barrens after the game's events (" .. tostring(m:Current()) .. ")")
    click(m, 0.5, 0.5, "RightButton")
    click(m, 0.07, 0.07, "LeftButton")           -- Darkspear Islands: a zone map with no quest zone of Candle's
    quiet()
    ok(m:Current() == 2524, "in a zone Candle lists no quests for, after the game's events (" .. tostring(m:Current()) .. ")")
    click(m, 0.5, 0.5, "RightButton")
    click(m, 0.65, 0.55, "LeftButton")           -- back into Durotar, the zone the character stands in
    quiet()
    ok(m:Current() == 1411 and W.state.zone == "m1411", "back in the character's own zone by a click (" .. tostring(m:Current()) .. ")")
    -- the world map and back: the window is told when a left click opens a map with no zone of Candle's
    click(m, 0.5, 0.5, "RightButton")
    click(m, 0.5, 0.5, "RightButton")
    ok(m:Current() == 947, "two right clicks: the world (" .. tostring(m:Current()) .. ")")
    click(m, 0.5, 0.5, "RightButton")
    ok(m:Current() == 947 and has(m:clickLine(), "no map above"), "a right click on the top map stays and says why")
    local told = {}
    local realView = W.onView
    W.onView = function(how) told[#told + 1] = how return realView(how) end
    click(m, 0.5, 0.4, "LeftButton")
    W.onView = realView
    ok(m:Current() == 1414, "a left click on Kalimdor on the world map opens it (" .. tostring(m:Current()) .. ")")
    ok(told[#told] == "map", "and the window is told, so its marks and its line above the map follow (" .. tostring(told[#told]) .. ")")
    quiet()
    ok(m:Current() == 1414, "and it stays")
  end

  -- ---- candidate 4: a press that slips a little is still a click on the whole map ---------------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A slip: " .. n) end
    click(m, 0.5, 0.5, "RightButton")
    ok(m:Current() == 1414, "on the continent")
    click(m, 0.40, 0.55, "LeftButton", 7)
    ok(m:Current() == 1413, "a press that slipped 7 units before the release is still a click on the whole map (" .. tostring(m:Current()) .. ")")
    ok(has(m:clickLine(), "the press slipped 7 units"), "and the log says it slipped")
    click(m, 0.5, 0.5, "RightButton")
    local before = m.clickCounts.drag
    click(m, 0.40, 0.55, "LeftButton", 40)
    ok(m:Current() == 1414, "a press that moved 40 units is a drag, not a click")
    ok(m.clickCounts.drag == before + 1 and has(m:clickLine(), "the press moved 40 units before it was let go: a drag, not a click"),
      "and the drag is counted and told: it no longer vanishes without a trace")
    -- zoomed in, a drag is a drag at any distance past the first four units (it moves the map)
    m:SetView(2, 0.5, 0.5, "zoom")
    client.tick(0.5)
    local cx0 = m.cx
    click(m, 0.40, 0.55, "LeftButton", 7)
    ok(m:Current() == 1414 and m.cx ~= cx0, "zoomed in, the same 7 units move the map and click nothing")
  end

  -- ---- candidate 5: an error on the way is no longer swallowed ------------------------------------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A error: " .. n) end
    click(m, 0.5, 0.5, "RightButton")
    local realShow = m.Show
    rawset(m, "Show", function() error("a stand-in fault in the click path") end)
    local from = #client.chat
    click(m, 0.40, 0.55, "LeftButton")
    rawset(m, "Show", nil)
    ok(m.Show == realShow and m:Current() == 1414, "the click failed and the map stayed")
    ok(m.clickCounts.err == 1 and has(m:clickLine(), "error: ") and has(m:clickLine(), "a stand-in fault"), "the error is in the click log")
    local chat = {}
    for i = from + 1, #client.chat do chat[#chat + 1] = client.chat[i] end
    ok(has(table.concat(chat, "\n"), "map click: ") and has(table.concat(chat, "\n"), "a stand-in fault"), "it is said once in chat (the owner's client shows no Lua errors)")
    local e = KoboldsCandleDB.collect and KoboldsCandleDB.collect.said and KoboldsCandleDB.collect.said["(errors)"]
    ok(type(e) == "table" and has(table.concat(e.lines or {}, "\n"), "map click: "), "and it is saved with Candle's other caught errors")
    ok(has(said("view clicks"), "errors 1"), "/candle view clicks counts it")
  end

  -- ---- candidates 1 and 7: a map the game names under the cursor that is not in the list --------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A named: " .. n) end
    local realAt = C_Map.GetMapInfoAtPosition
    -- on Durotar's own map the stand-in game now names Orgrimmar in the north and the Barrens along the west edge,
    -- as the game's map does for a city on its zone and a neighbour drawn on it (KNOWN from another addon's code,
    -- not seen by us); the cosmic map in one corner (not a map to open); Durotar itself everywhere else
    local named = function(id, x, y)
      if id ~= 1411 then return realAt(id, x, y) end
      if y < 0.15 then return C_Map.GetMapInfo(1454) end
      if x < 0.10 then return C_Map.GetMapInfo(1413) end
      if x > 0.95 and y > 0.95 then return C_Map.GetMapInfo(946) end
      return C_Map.GetMapInfo(1411)
    end
    C_Map.GetMapInfoAtPosition = named
    ok(m:Current() == 1411 and #m.model.children == 0, "Durotar's map lists no zone to click")
    local a = m:HoverAt(0.5, 0.05)
    ok(a and a.id == 1454 and a.other == true, "the hover finds the map the game names (Orgrimmar)")
    ok(m:HoverAt(0.5, 0.5) == nil, "and nothing where the game names the map shown")
    ok(m:HoverAt(0.99, 0.99) == nil, "and nothing where it names a map that is neither a zone nor a continent")
    click(m, 0.5, 0.5, "LeftButton")
    ok(m:Current() == 1411 and has(m:clickLine(), "no zone to click"), "a click where the game names the map shown stays, and says why")
    ok(has(m:clickLine(), "the game names map 1411 there"), "the log keeps what the game named")
    -- the map above named on a zone map (review of S22): a left click never goes up a level
    C_Map.GetMapInfoAtPosition = function(id, x, y)
      if id == 1411 and x > 0.9 and y > 0.3 and y < 0.7 then return C_Map.GetMapInfo(1414) end
      return named(id, x, y)
    end
    ok(m:HoverAt(0.95, 0.5) == nil, "the hover finds nothing where the game names the map above")
    click(m, 0.95, 0.5, "LeftButton")
    ok(m:Current() == 1411, "a left click where the game names the map above stays (" .. tostring(m:Current()) .. ")")
    ok(has(m:clickLine(), "the game names map 1414 there (the map above, not opened by a left click)"), "and the log says the game named the map above and it was not opened")
    click(m, 0.99, 0.99, "LeftButton")
    ok(m:Current() == 1411 and has(m:clickLine(), "the game names map 946 there (a map of type 0, not a zone or a continent)"),
      "a map the game names that is neither zone nor continent: not opened, and the log says its type")
    at(m.canvas, 0.99, 0.99)
    ok(has(said("view clicks"), "the game names map 946 Cosmic (type 0), a map of type 0, not a zone or a continent; a left click here would open nothing"),
      "/candle view clicks says the type of a map the game names and Candle does not open")
    C_Map.GetMapInfoAtPosition = named
    click(m, 0.05, 0.5, "LeftButton")
    ok(m:Current() == 1413, "a click on the neighbour the game names opens it (" .. tostring(m:Current()) .. ")")
    ok(W.state.zone == "m1413", "and the list follows (" .. tostring(W.state.zone) .. ")")
    click(m, 0.5, 0.5, "RightButton")
    ok(m:Current() == 1414, "a right click from there: the continent")
    -- a continent whose zone list came back empty (candidate 7): the game's own answer still opens the zone
    local realKids = C_Map.GetMapChildrenInfo
    C_Map.GetMapChildrenInfo = function(id) if id == 1414 then return {} end return realKids(id) end
    C_Map.GetMapInfoAtPosition = function(id, x, y)
      if id == 1414 and x < 0.5 then return C_Map.GetMapInfo(1413) end
      return named(id, x, y)
    end
    m:Show(947) m:Show(1414)
    ok(m:Current() == 1414 and #m.model.children == 0, "the continent with an empty zone list")
    ok(has(said("view clicks"), "the game's list of maps under this one: 0 listed (none; a zone is type 3, a continent 2), 0 kept as zones to click, 0 left out for no sound rectangle; answered"),
      "/candle view clicks says the game listed nothing under the continent")
    click(m, 0.40, 0.55, "LeftButton")
    ok(m:Current() == 1413, "a click where the game names the Barrens opens it all the same (" .. tostring(m:Current()) .. ")")
    C_Map.GetMapChildrenInfo, C_Map.GetMapInfoAtPosition = realKids, realAt
    -- without the game's call: the rectangles, as before
    C_Map.GetMapInfoAtPosition = nil
    m:Show(947) m:Show(1414)
    click(m, 0.40, 0.55, "LeftButton")
    ok(m:Current() == 1413 and has(m:clickLine(), "the game's call is missing"), "without the game's call the rectangles still open the zone, and the log says the call is missing")
    C_Map.GetMapInfoAtPosition = realAt
  end

  -- ---- review of S22, must-fix 1: one click a line, every click whole in the saved copy ---------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A lines: " .. n) end
    -- six clicks, the longest kind among them (a slip, a click through a mark's hand-on, a miss with the game's answer)
    click(m, 0.5, 0.5, "LeftButton", 6)          -- 1: Durotar, nothing to open
    click(m, 0.5, 0.5, "RightButton")            -- 2: up to Kalimdor
    click(m, 0.40, 0.55, "LeftButton", 5)        -- 3: into the Barrens
    click(m, 0.5, 0.5, "RightButton")            -- 4: up
    click(m, 0.5, 0.5, "RightButton")            -- 5: the world
    click(m, 0.5, 0.4, "LeftButton")             -- 6: into Kalimdor
    local text, lines = said("view clicks")
    local saved = KoboldsCandleDB.collect.said["view clicks"].lines
    ok(#saved == #lines and #saved >= 11, "every printed line is saved (" .. #saved .. " lines)")
    local longest, clicks = 0, {}
    for _, l in ipairs(saved) do
      if #l > longest then longest = #l end
      if l:find("^last click: ") or l:find("^%d before: ") then clicks[#clicks + 1] = l end
    end
    ok(longest < 600, "no saved line reaches the 600 characters a saved line is cut at (longest " .. longest .. ")")
    ok(#clicks == 6, "six clicks, six lines (" .. #clicks .. ")")
    ok(clicks[1] and clicks[1]:find("^last click: left on map 947 at 0.50, 0.40") and has(clicks[1], "): into map 1414"),
      "the newest click is first and whole: " .. tostring(clicks[1]))
    ok(clicks[6] and clicks[6]:find("^5 before: left on map 1411") and has(clicks[6], "the press slipped 6 units") and has(clicks[6], "): this map has no zone to click"),
      "the oldest of the six is last and whole: " .. tostring(clicks[6]))
    ok(clicks[2] and has(clicks[2], "right on map 1414") and has(clicks[2], "into the map above, 947"), "the second newest is the right click to the world")
    ok(has(saved[1], "map clicks: presses 6, releases 6") and has(saved[1], "the last 6 clicks follow, newest first"), "the first line counts them and says the order")
    ok(has(text, "the mouse came onto the map 6 times"), "the entries of the mouse onto the map are counted")
    ok(has(text, "the game's list of maps under this one: 4 listed (type 3 x4; a zone is type 3, a continent 2), 4 kept as zones to click, 0 left out for no sound rectangle; answered"),
      "the game's raw list under the map shown: how many, of which types, how many kept")
    -- a seventh click: the oldest goes, the newest is still first
    click(m, 0.40, 0.55, "LeftButton")
    local _, l2 = said("view clicks")
    local first, n = nil, 0
    for _, l in ipairs(l2) do if l:find("last click: ", 1, true) then first = l end if l:find(" before: ", 1, true) then n = n + 1 end end
    ok(first and has(first, "left on map 1414") and has(first, "into map 1413") and n == 5, "a seventh click: six kept, the newest first")
    -- who showed a map since the last click: the window's own pick is counted
    ok(has(l2[1], "a map was shown 0 times since the last click"), "no map shown since the last click")
    W.setZone("m1411")
    client.tick(0.5)
    local _, l3 = said("view clicks")
    ok(m:Current() == 1411 and not has(l3[1], "a map was shown 0 times since the last click"), "a map shown by the window after the last click is counted: " .. tostring(l3[1]):sub(-90))
    ok(has(table.concat(l3, "\n"), "the window last asked the map for m1411"), "and the zone the window last asked the map for is said")
  end

  -- ---- review of S22: a dungeon's picture (candidate 9) ---------------------------------------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A picture: " .. n) end
    local tiles = {}
    for i = 1, 12 do tiles[i] = 900000 + i end
    local asks = 0
    local realAt = C_Map.GetMapInfoAtPosition
    C_Map.GetMapInfoAtPosition = function(...) asks = asks + 1 return realAt(...) end
    m:Show({ art = "test-dungeon", name = "A Dungeon", tiles = tiles, w = 1002, h = 668, zoneKey = "d999999" })
    ok(m:Current() == nil and m:Art() ~= nil, "the map shows a picture of a place: no map id")
    asks = 0
    click(m, 0.5, 0.5, "LeftButton")
    ok(m:Art() ~= nil and asks == 0, "a left click on the picture opens nothing and the game is not asked (" .. asks .. " asks)")
    ok(has(m:clickLine(), "left on the picture of d999999") and has(m:clickLine(), "the game not asked") and has(m:clickLine(), "a picture of a place has no zone to click"),
      "the log says it was a picture and that the game was not asked")
    local t = said("view clicks")
    ok(has(t, "map shown: none A Dungeon") and has(t, "a picture of a place (a dungeon): a left click opens nothing there"), "/candle view clicks says a picture of a place is shown")
    ok(has(t, "a right click goes to: the map shown before (1411), not the map above"), "and where a right click goes from it")
    ok(has(t, "the game's list of maps under this one: not asked (a picture of a place)") and has(t, "the game not asked (a picture of a place)"), "and that the game is asked nothing there")
    quiet()
    ok(m:Art() ~= nil, "the picture stays through the game's events")
    click(m, 0.5, 0.5, "RightButton")
    ok(m:Current() == 1411, "a right click on the picture goes to the map shown before (" .. tostring(m:Current()) .. ")")
    ok(has(m:clickLine(), "right on the picture of d999999") and has(m:clickLine(), "into the map shown before, 1411"), "and the log says so, not \"no map above\"")
    -- from a map to a picture by the right click (the way back in the history): it moved, and the log says where
    m:Show({ art = "test-dungeon", name = "A Dungeon", tiles = tiles, w = 1002, h = 668, zoneKey = "d999999" })
    m:Show({ art = "test-dungeon-2", name = "Its Second Floor", tiles = tiles, w = 1002, h = 668, zoneKey = "d999999" })
    click(m, 0.5, 0.5, "RightButton")
    -- (the way back asks the window's art provider for the zone key; it does not know this stand-in dungeon, so the
    -- place shows without a picture: what matters here is that the log tells a move, not "no map above")
    ok(m:Current() == nil and (has(m:clickLine(), "into the map shown before, the picture of d999999")
      or has(m:clickLine(), "into the map shown before, the place d999999 (no map)")), "a right click from a picture back to a place without a map id is told as a move")
    C_Map.GetMapInfoAtPosition = realAt
  end

  -- ---- review of S22: the slip's edge, the guards, the hover's cost, a frame that cannot be read ------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A guards: " .. n) end
    click(m, 0.5, 0.5, "RightButton")
    click(m, 0.40, 0.55, "LeftButton", 12)
    ok(m:Current() == 1413, "a slip of exactly 12 units is still a click (" .. tostring(m:Current()) .. ")")
    click(m, 0.5, 0.5, "RightButton")
    click(m, 0.40, 0.55, "LeftButton", 13)
    ok(m:Current() == 1414 and has(m:clickLine(), "the press moved 13 units"), "13 units is a drag")
    -- an error in the release itself (outside clickAt): reported, and the next click is a click
    local errs = m.clickCounts.err
    rawset(m, "afterClick", function() error("a stand-in fault after the click") end)
    local from = #client.chat
    local c = m.canvas
    at(c, 0.01, 0.01)
    c.scripts.OnMouseDown(c, "LeftButton")
    local ran = pcall(c.scripts.OnMouseUp, c, "LeftButton")
    rawset(m, "afterClick", nil)
    local chat = {}
    for i = from + 1, #client.chat do chat[#chat + 1] = client.chat[i] end
    ok(ran and m.clickCounts.err == errs + 1 and m.press == false, "an error in the release does not escape, is counted, and the press is dropped")
    ok(has(table.concat(chat, "\n"), "map release: ") and has(m:clickLine(), "error: ") and has(m:clickLine(), "a stand-in fault after the click"), "and it is said and logged")
    click(m, 0.40, 0.55, "LeftButton")
    ok(m:Current() == 1413, "the next click works")
    -- an error in a click handed on by a mark
    click(m, 0.5, 0.5, "RightButton")
    rawset(m, "ClickAt", function() error("a stand-in fault in a handed-on click") end)
    from = #client.chat
    local okP, r = pcall(W.passClick, "RightButton", "a quest mark")
    rawset(m, "ClickAt", nil)
    chat = {}
    for i = from + 1, #client.chat do chat[#chat + 1] = client.chat[i] end
    ok(okP and r == nil and has(table.concat(chat, "\n"), "map click handed on: "), "an error in a click a mark hands on is said, not lost")
    -- the hover asks the game only when something moved
    click(m, 0.40, 0.55, "LeftButton")
    ok(m:Current() == 1413, "on the Barrens' own map")
    local asks = 0
    local realAt = C_Map.GetMapInfoAtPosition
    C_Map.GetMapInfoAtPosition = function(...) asks = asks + 1 return realAt(...) end
    at(c, 0.3, 0.3)
    c.scripts.OnEnter(c)
    asks = 0
    for _ = 1, 40 do c.scripts.OnUpdate(c, 0.05) end          -- two seconds with the mouse resting
    ok(asks == 0, "two seconds with the mouse resting on a zone map: the game is not asked again (" .. asks .. " asks)")
    at(c, 0.31, 0.3)
    for _ = 1, 40 do c.scripts.OnUpdate(c, 0.05) end
    ok(asks == 1, "the mouse moved once: asked once (" .. asks .. ")")
    m:Refresh()
    for _ = 1, 40 do c.scripts.OnUpdate(c, 0.05) end
    ok(asks == 2, "the map read again: asked once more (" .. asks .. ")")
    C_Map.GetMapInfoAtPosition = realAt
    -- a frame under the mouse that refuses to be read, and a part of the print that fails: the clicks survive
    _G.GetMouseFoci = function() return { setmetatable({}, { __index = function() error("forbidden") end }) } end
    local t = said("view clicks")
    ok(has(t, "mouse is over: ANOTHER FRAME: shown ?, visible ?") and has(t, "last click: "), "a frame that cannot be read is said as that, and nothing else is lost")
    _G.GetMouseFoci = nil
    rawset(m, "upTarget", function() error("a stand-in fault in the print") end)
    t = said("view clicks")
    rawset(m, "upTarget", nil)
    ok(has(t, "map shown: not readable (") and has(t, "last click: ") and has(t, "map clicks: presses") and has(t, "over the map: quest marks shown"),
      "a part of the print that fails costs its own line only")
  end

  -- ---- candidates 2 and 3: a click on a mark, a badge or a pin that is not that frame's own ------------------------
  do
    local NS, W, m = boot()
    local function ok(c, n) return check(c, "A marks: " .. n) end
    local mark
    for _, d in ipairs(W.view.markers or {}) do if d.shown ~= false and d.frame then mark = mark or d.frame end end
    ok(mark ~= nil and type(mark.scripts.OnClick) == "function", "Durotar shows a quest mark with a click of its own")
    at(m.canvas, 0.5, 0.5)
    mark.scripts.OnClick(mark, "LeftButton")
    ok(W.state.filter ~= false and m:Current() == 1411, "a left click on a quest mark is the mark's own: the list is filtered, the map stays")
    mark.scripts.OnClick(mark, "RightButton")
    client.tick(0.5)
    ok(m:Current() == 1414, "a right click on a quest mark goes to the map above, as on the map beside it (" .. tostring(m:Current()) .. ")")
    ok(has(m:clickLine(), "through a quest mark") and m.clickCounts.passed == 1, "and the log says it came through a mark")
    -- a badge (an objective's place): the client is asked not to give it clicks; should it get one, the map takes it
    click(m, 0.65, 0.55, "LeftButton")
    ok(m:Current() == 1411, "back in Durotar")
    local pool = W.built().markerPool
    local p = pool[#pool]
    local was = p.role
    p.role = "spot"
    p.b.scripts.OnClick(p.b, "RightButton")
    p.role = was
    client.tick(0.5)
    ok(m:Current() == 1414 and has(m:clickLine(), "through an objective badge"), "a click that reaches a badge goes to the map under it")
    -- a pin: its right click removes it, as before; its left click is the map's
    click(m, 0.65, 0.55, "LeftButton")
    local id = NS.Pins.add({ map = 1414, x = 40, y = 55, text = "a test pin" })
    click(m, 0.5, 0.5, "RightButton")
    client.tick(0.5)
    local pin = m.pools.pin and m.pools.pin.list[1]
    ok(id and pin and pin:IsShown() and m:Current() == 1414, "a pin shows on the continent, over the Barrens")
    if pin then
      at(m.canvas, 0.40, 0.55)
      pin.scripts.OnClick(pin, "LeftButton")
      client.tick(0.5)
      ok(m:Current() == 1413 and has(m:clickLine(), "through a pin"), "a left click on a pin opens the zone under it (" .. tostring(m:Current()) .. ")")
      click(m, 0.5, 0.5, "RightButton")
      local pin2 = m.pools.pin.list[1]
      pin2.scripts.OnClick(pin2, "RightButton")
      ok(NS.Pins.get(id) == nil and m:Current() == 1414, "a right click on a pin still removes the pin and moves no map")
    end
  end
end

---------------------------------------------------------------------------------------------------------------
-- Part B: the click given to the frame on top at the cursor (real rectangles, strata and levels)
---------------------------------------------------------------------------------------------------------------
do
  local PC = dofile(here .. "picture_client.lua")
  local client = PC.client
  local SCREEN = { w = 1365, h = 768, scale = 0.64 }     -- UIParent 2133 x 1200 units: the size the owner's print gave
  local STRATA = { WORLD = 1, BACKGROUND = 2, LOW = 3, MEDIUM = 4, HIGH = 5, DIALOG = 6, FULLSCREEN = 7, FULLSCREEN_DIALOG = 8, TOOLTIP = 9 }
  local MOUSE_SCRIPTS = { "OnMouseDown", "OnMouseUp", "OnClick", "OnEnter", "OnLeave" }
  local cur = { 0, 0 }

  -- Does a frame take the mouse? As the game is TAKEN to do it (none seen in game): what EnableMouse was last told;
  -- without a word, a Button does, and so does any frame with a mouse script (the cautious reading: a frame that
  -- might take the mouse is counted as taking it). clicks = false: SetMouseClickEnabled(false) was its last word.
  local function mouseOf(o)
    local s = PC.P(o)
    local fl = s.flags or {}
    local on
    if fl.EnableMouse then on = fl.EnableMouse[1] and true or false
    elseif s.kind == "Button" or s.kind == "CheckButton" then on = true
    else
      on = false
      for _, k in ipairs(MOUSE_SCRIPTS) do if s.scripts[k] then on = true end end
    end
    local clicks = not (fl.SetMouseClickEnabled and fl.SetMouseClickEnabled[1] == false)
    return on, clicks
  end
  local function inside(o, x, yDown)
    local r = PC.rectOf(o)
    return r and x >= r[1] and x <= r[3] and yDown >= r[2] and yDown <= r[4]
  end
  -- The frame that gets a click at the cursor (pixels, y up): visible, takes the mouse, the point inside it and
  -- inside every clipping frame above it; the highest strata, then level, then the one made last. strict = true:
  -- a frame asked not to take clicks is counted as taking them all the same (candidate 3).
  local function hitAt(x, y, strict)
    local yDown = SCREEN.h - y
    local best, bs, bl, bi
    local function walk(o, clipped)
      local s = PC.P(o)
      if not s or not s.isFrame or not s.shown then return end
      local here2 = inside(o, x, yDown)
      if not clipped and here2 then
        local on, clicks = mouseOf(o)
        if on and (clicks or strict) then
          local st, lv = STRATA[o:GetFrameStrata()] or 4, o:GetFrameLevel() or 0
          if not best or st > bs or (st == bs and (lv > bl or (lv == bl and s.id > bi))) then best, bs, bl, bi = o, st, lv, s.id end
        end
      end
      local cut = clipped or (s.clips and not here2)
      for _, k in ipairs(s.kids) do walk(k, cut) end
    end
    walk(_G.UIParent, false)
    return best
  end
  -- Give the click to that frame as the game is taken to: a Button's OnClick only for a button it registered for
  -- (left alone when it registered nothing), else swallowed; another frame's OnMouseDown and OnMouseUp.
  -- -> the frame, "click" | "press" | "swallowed" | "nothing"
  local function give(x, y, button, strict)
    cur[1], cur[2] = x, y
    local fr = hitAt(x, y, strict)
    if not fr then return nil, "nothing" end
    local s = PC.P(fr)
    if s.scripts.OnClick then
      local want = button .. "Up"
      local reg = s.clicks or { "LeftButtonUp" }
      for _, r in ipairs(reg) do
        if r == want or r == "AnyUp" then s.scripts.OnClick(fr, button, false) client.tick(0.5) return fr, "click" end
      end
      return fr, "swallowed"
    end
    if s.scripts.OnMouseDown or s.scripts.OnMouseUp then
      if s.scripts.OnEnter then s.scripts.OnEnter(fr) end
      if s.scripts.OnMouseDown then s.scripts.OnMouseDown(fr, button) end
      if s.scripts.OnUpdate then s.scripts.OnUpdate(fr, 0.02) end
      if s.scripts.OnMouseUp then s.scripts.OnMouseUp(fr, button) end
      client.tick(0.5)
      return fr, "press"
    end
    return fr, "swallowed"
  end

  local function boot(change)
    local S = client.defaultState()
    if change then change(S) end
    PC.install(S, SCREEN)
    PC.load(dir)
    rawset(_G, "GetCursorPosition", function() return cur[1], cur[2] end)
    client.login()
    local NS = KoboldsCandleNS
    if type(NS.GraphBox) == "table" then NS.GraphBox.LINES = "rects" end
    return NS
  end
  local function pixel(c, fx, fy)
    local s = c:GetEffectiveScale()
    return (c:GetLeft() + fx * c.kW) * s, (c:GetTop() - fy * c.kH) * s
  end
  local function centre(o)
    local r = PC.rectOf(o)
    return (r[1] + r[3]) / 2, SCREEN.h - (r[2] + r[4]) / 2
  end

  -- ---- Durotar, then the continent: what is on top over the map --------------------------------------------------
  do
    local NS = boot()
    local W = NS.Window
    local function ok(c, n) return check(c, "B: " .. n) end
    local RECTS = { [1411] = { 0.55, 0.75, 0.40, 0.70 }, [1413] = { 0.30, 0.50, 0.40, 0.70 }, [1454] = { 0.60, 0.65, 0.42, 0.48 },
      [2524] = { 0.05, 0.10, 0.05, 0.10 } }
    local realRect = C_Map.GetMapRectOnMap
    C_Map.GetMapRectOnMap = function(id, top)
      local r = RECTS[id]
      if r and top == 1414 then return r[1], r[2], r[3], r[4] end
      return realRect(id, top)
    end
    client.slash("look")
    PC.settle(0.5)
    local o = W.built()
    local m = o.map
    local c = m.canvas
    ok(m:Current() == 1411 and W.frame():IsVisible(), "the window is open on Durotar")
    -- every point of a 24 x 16 grid over the map: who gets a click there
    local function census(strict)
      local n = { canvas = 0, mark = 0, badge = 0, ui = 0, pin = 0, other = 0 }
      local others = {}
      local isMark, isBadge = {}, {}
      for _, p in ipairs(o.markerPool) do if p.role == "spot" then isBadge[p.b] = true else isMark[p.b] = true end end
      for i = 1, 24 do
        for j = 1, 16 do
          local x, y = pixel(c, (i - 0.5) / 24, (j - 0.5) / 16)
          local fr = hitAt(x, y, strict)
          if fr == c then n.canvas = n.canvas + 1
          elseif fr and isMark[fr] then n.mark = n.mark + 1
          elseif fr and isBadge[fr] then n.badge = n.badge + 1
          elseif fr and PC.P(fr).parent == o.mapUi then n.ui = n.ui + 1
          elseif fr and PC.P(fr).parent == m.pinLayer then n.pin = n.pin + 1
          else
            n.other = n.other + 1
            others[#others + 1] = fr and PC.pathOf(fr) or "no frame at all"
          end
        end
      end
      return n, others
    end
    local n, others = census(false)
    ok(n.other == 0, "over Durotar's map a click reaches the map, a quest mark, a pin or a button of the map, nothing else ("
      .. n.canvas .. " the map, " .. n.mark .. " marks, " .. n.ui .. " buttons of 384 points" .. (others[1] and ("; ALSO " .. others[1]) or "") .. ")")
    ok(n.canvas > 250, "most of the map is the map's own (" .. n.canvas .. " of 384 points)")
    -- a quest mark: on top of the map at its own centre
    local mark
    for _, d in ipairs(W.view.markers or {}) do
      if d.shown ~= false and d.frame and not mark then
        local x, y = centre(d.frame)
        if hitAt(x, y) == d.frame then mark = d.frame end
      end
    end
    ok(mark ~= nil, "a quest mark is the frame on top at its own centre")
    if mark then
      local x, y = centre(mark)
      local fr, how = give(x, y, "RightButton")
      ok(fr == mark and how == "click", "a right click there is given to the mark (" .. tostring(how) .. ")")
      ok(m:Current() == 1414, "and the map goes to the map above all the same (" .. tostring(m:Current()) .. ")")
    end
    if m:Current() ~= 1414 then m:Show(1414) end
    PC.settle(0.5)
    -- the continent: nothing of ours over the zones takes the mouse
    local n2, others2 = census(false)
    ok(n2.other == 0 and n2.mark == 0 and n2.badge == 0, "over the continent a click reaches the map or a button of the map, no mark ("
      .. n2.canvas .. " the map, " .. n2.ui .. " buttons" .. (others2[1] and ("; ALSO " .. others2[1]) or "") .. ")")
    local n3, others3 = census(true)
    ok(n3.other == 0 and n3.mark == 0 and n3.badge == 0, "the same with every frame that was asked not to take clicks counted as taking them ("
      .. n3.canvas .. " the map" .. (others3[1] and ("; ALSO " .. others3[1]) or "") .. ")")
    local x, y = pixel(c, 0.40, 0.55)
    local fr, how = give(x, y, "LeftButton")
    ok(fr == c and how == "press", "a left click on the Barrens is given to the map itself")
    ok(m:Current() == 1413 and W.state.zone == "m1413", "and opens it, the list following (" .. tostring(m:Current()) .. ")")
    x, y = pixel(c, 0.5, 0.5)
    fr, how = give(x, y, "RightButton")
    ok(fr == c and m:Current() == 1414, "a right click on the Barrens' map: the continent (" .. tostring(m:Current()) .. ")")
    -- a popup open: its catcher is over everything, the click closes the popup and does not reach the map (as built)
    local popup = CreateFrame("Frame", nil, UIParent)
    popup:SetSize(40, 40)
    popup:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 4, -4)
    W.popup(popup, nil, "test")
    x, y = pixel(c, 0.40, 0.55)
    ok(hitAt(x, y) == o.catcher, "with a popup open the catcher is on top over the map")
    local lines = table.concat(W.clickLines(), "\n")
    ok(has(lines, "popup open (test), its catcher shown YES"), "and /candle view says a popup is open and its catcher shown")
    W.popupClose(popup)
    ok(hitAt(x, y) == c, "the popup closed: the map again")
    ok(has(table.concat(W.clickLines(), "\n"), "popup none open, its catcher shown no"), "and /candle view says none is open")
    C_Map.GetMapRectOnMap = realRect
  end

  -- ---- Tirisfal with tracked quests: objective badges over the map --------------------------------------------------
  do
    local NS = boot(function(S)
      S.player = { name = "Tallowby", realm = "Stand In", side = "Horde", race = "Undead", raceFile = "Scourge", raceID = 5,
        class = "Paladin", classFile = "PALADIN", classID = 2, level = 8, guid = "Player-1-0001" }
      S.completed = {}
      S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
      S.maps[1458] = { name = "Undercity", mapType = 3, parent = 1415 }
      S.maps[1420] = { name = "Tirisfal Glades", mapType = 3, parent = 1415 }
      S.map, S.pos, S.zoneText, S.subZoneText = 1420, { 0.55, 0.62 }, "Tirisfal Glades", "Brill"
      S.log = { { header = true, title = "Tirisfal Glades" }, { id = 365, title = "Fields of Grief", level = 7 },
        { id = 381, title = "The Scarlet Crusade", level = 4 } }
    end)
    local W = NS.Window
    local function ok(c, n) return check(c, "B badges: " .. n) end
    NS.Game.track(365, true)
    NS.Game.track(381, true)
    client.slash("look")
    PC.settle(0.5)
    local o = W.built()
    local m = o.map
    local c = m.canvas
    local badge
    -- one that no other badge or mark lies over at its centre
    for _, p in ipairs(W.view.places or {}) do
      if p.shown ~= false and p.frame and not badge then
        local x, y = centre(p.frame)
        if hitAt(x, y, true) == p.frame then badge = p.frame end
      end
    end
    ok(m:Current() == 1420 and badge ~= nil, "Tirisfal shows an objective badge (" .. #(W.view.places or {}) .. " places)")
    if badge then
      local x, y = centre(badge)
      local on, clicks = mouseOf(badge)
      ok(on == true and clicks == false, "the badge takes the hover and is asked not to take clicks")
      -- as asked: the click passes the badge
      local under = hitAt(x, y, false)
      ok(under ~= badge, "taken at its word, a click at the badge's centre goes to what is under it")
      -- should the client give it the click anyway (candidate 3): the badge hands it to the map
      local fr, how = give(x, y, "RightButton", true)
      ok(fr == badge and how == "click", "counted as taking clicks, the badge gets the right click (" .. tostring(how) .. ")")
      ok(m:Current() == 1415, "and the map goes to the map above all the same (" .. tostring(m:Current()) .. ")")
      ok(has(m:clickLine(), "through an objective badge"), "and the log says it came through a badge")
    end
  end
end

io.stdout:write(string.format("mapclick_mock: %d checks, %d failed\n", pass + fail, fail))
os.exit(fail == 0 and 0 or 1)
