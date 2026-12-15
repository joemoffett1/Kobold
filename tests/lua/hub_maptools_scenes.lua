-- tests/lua/hub_maptools_scenes.lua: the picture scenes of the strip under the hub's map (slice S09 of the one-window
-- plan, ticket M1-068, 2026-12-13; rebuilt 2026-12-14 after the owner saw the hub in game: nothing of ours on the
-- map; notes/hub-map-tools.md): the legend, the map's notes, the coordinates and Floor, Marks, Zoom, Full screen in
-- ONE line directly under the map.
-- Loaded by tests/lua/picture_scenes.lua (Scenes.loadHub): this chunk returns a function that takes Scenes.
--   python tools/picture.py hub-maptools
-- Each scene switches the hub on and opens Candle's real window at 80, 60 on a 1360 x 880 screen (the window a
-- player resized to 1200 x 740, unless the scene says otherwise). A level 8 character in Tirisfal Glades with four
-- quests (one ready to hand in), so the map carries marks. Not seen in game.
-- WHAT TO LOOK FOR in every picture: on the map only marks and the player's arrow; no dark band beside the map; the
-- strip readable, nothing in it over anything else; nothing cut by the window's bottom edge.
return function(Scenes)
  local function boot(pc, o, screen, wide)
    o.screen = screen or Scenes.HUB_SCREEN
    if wide then for k, v in pairs(pc.TEXT.em) do pc.TEXT.em[k] = v * wide end end   -- the owner's wider face (plan 7.3)
    local NS = Scenes.boot(pc, o, function(S)
      S.player.level = 8
      S.map, S.pos, S.zoneText, S.subZoneText = 1420, { 0.55, 0.62 }, "Tirisfal Glades", "Brill"
      S.log = { { header = true, title = "Tirisfal Glades" }, { id = 365, title = "Fields of Grief", level = 7 },
        { id = 381, title = "The Scarlet Crusade", level = 4 }, { id = 404, title = "A Putrid Task", level = 6 },
        { id = 370, title = "At War With The Scarlet Crusade", level = 6, complete = true } }
    end)
    return NS
  end

  -- the window opened with the hub on. size = { w, h } (a size the player made; nil: the mock-up's 1200 x 740;
  -- false: nothing saved, so the window takes the hub's default for this screen), its top left at x, y
  local function open(pc, o, NS, size, x, y)
    x, y = x or Scenes.HUB_AT.x, y or Scenes.HUB_AT.y
    local t = { x = x, y = o.screen.h - y }
    if size ~= false then t.w, t.h = size and size.w or NS.Hub.SIZE.w, size and size.h or NS.Hub.SIZE.h end
    NS.settings().candleWin = t
    NS.Hub.set(true)
    pc.client.slash("look")
    o.window = NS.Window.frame()
    return o.window
  end

  -- the cursor over the map at fx, fy of the canvas (a stand-in GetCursorPosition), and the window's coordinates read
  local function cursorOver(NS, fx, fy)
    local W = NS.Window
    local m = W.built() and W.built().map
    local c = m and m.canvas
    if not c then return end
    local okL, l = pcall(c.GetLeft, c)
    local okT, t = pcall(c.GetTop, c)
    local okS, s = pcall(c.GetEffectiveScale, c)
    if not (okL and okT and l and t) then return end
    s = (okS and tonumber(s)) or 1
    rawset(_G, "GetCursorPosition", function() return (l + fx * c.kW) * s, (t - fy * c.kH) * s end)
    W.placeCoords()
  end

  -- the strip's parts in the real window
  local function tools(NS)
    local h = NS.Window.hubHolder and NS.Window.hubHolder("mapTools")
    if not h then return nil end
    for _, k in ipairs({ h:GetChildren() }) do
      local o = NS.HubMapTools.parts(k)
      if o then return o end
    end
    return nil
  end

  local function note(NS, o, extra)
    local t = tools(NS)
    local v = NS.Window.view
    local R = v.hubRects
    -- the light ticker's work done now (the tool runs every OnUpdate once, after this)
    if t then NS.HubMapTools.refresh(t) end
    o.note = (t and ("strip: legend " .. tostring(t.how.legend) .. ", coordinates " .. tostring(t.how.coords) .. ", note "
      .. tostring(t.how.note) .. (t.how.note and (t.how.noteWhole and " (whole)" or " (cut)") or "") .. (t.floorText and (", floor \"" .. t.floorText .. "\"") or "") .. "; coordinates \""
      .. tostring(t.coordText) .. "\"") or "the strip was not built (no mapTools holder)")
      .. "; window " .. tostring(v.w) .. " x " .. tostring(v.h) .. "; map " .. tostring(v.map and v.map.w) .. " x " .. tostring(v.map and v.map.h)
      .. " at " .. tostring(v.map and v.map.x) .. " in a box of " .. tostring(v.map and v.map.box and v.map.box.w)
      .. "; strip " .. tostring(R and R.tools and (R.tools.w .. " x " .. R.tools.h)) .. "; shelf " .. tostring(R and R.shelf and R.shelf.h)
      .. " high, " .. tostring(R and R.rows) .. " rows" .. (R and R.shelfShut and (" (folded; " .. tostring(R.rest) .. " of the window's ground under it)") or "")
      .. (extra and ("; " .. extra) or "")
  end

  -- the map's own foot texts as CandleMap writes them (its note; the pins' key from a real pin)
  local NOTE = "Map pieces for Tirisfal Glades are not known yet: parts of it may look unexplored."
  local function footTexts(NS, text)
    local m = NS.Window.built() and NS.Window.built().map
    if not m then return "no map" end
    m.note:SetText(text or NOTE)
    m.note:Show()
    return "the map's note stood in (CandleMap's words)"
  end
  local TWO_FLOORS = { name = "A stand-in dungeon", floor = 2, floors = { { name = "Upper", map = 291 }, { name = "Lower", map = 292 } } }

  Scenes.add("hub-maptools", "the strip under the hub's map at 1200 x 740: the legend at its left, the coordinates (cursor and character) and Marks, Zoom, Full screen at its right; NOTHING of ours on the map, no band beside it (S09, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o)
  end)

  Scenes.add("hub-maptools-default", "a window nobody resized on a 2140 x 1200 screen (the owner's): the hub's default, 1440 x 966; the map 978 x 652, the strip under it, nine rows in the shelf (2026-12-14)", function(pc, o)
    local NS = boot(pc, o, { w = 2140, h = 1200, scale = 1 })
    open(pc, o, NS, false, 350, 150)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, "nothing saved: the default")
  end)

  -- THE NOTE COMES BEFORE THE LEGEND (review of 2026-12-14, Should fix 3): while a note would be cut, the legend
  -- loses its words, then goes, before the note loses a letter. Four pictures of the one rule (by the widths this
  -- tool measures; the owner's client draws a wider face, so his steps come a little earlier: hub-maptools-wide-font):
  --   hub-maptools-note-default   the note at the default size: whole, beside the legend with all its words
  --   hub-maptools-note-short     a short note at 1200 x 740: whole; the legend dropped to its four marks for it
  --   hub-maptools-note           the long note at 1200 x 740: whole; the legend is gone for it
  --   hub-maptools-min            the long note at 940 x 560: too long even with no legend, so it is cut by the game,
  --                               with all the room from the strip's left end to the coordinates
  Scenes.add("hub-maptools-note", "the map's own note (\"Map pieces for ... are not known yet\") at 1200 x 740, said in the strip and nowhere on the map: it is said WHOLE, and the LEGEND IS GONE to make the room. Before, the legend kept all four words and the note was cut to \"Map pieces for Tirisfal G...\" (review SF3, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, footTexts(NS))
  end)

  Scenes.add("hub-maptools-note-default", "the same note at the default size (1440 x 966 on a 2140 x 1200 screen): whole, between the legend with all its words and the coordinates: there is room for everything (2026-12-14)", function(pc, o)
    local NS = boot(pc, o, { w = 2140, h = 1200, scale = 1 })
    open(pc, o, NS, false, 350, 150)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    footTexts(NS)
    note(NS, o, "the note whole, the legend with its words")
  end)

  Scenes.add("hub-maptools-note-short", "a short note (a dungeon's \"Entrance: Westfall 42.5, 71.7\") at 1200 x 740: whole; it would not fit beside the legend's words, so the legend dropped to its FOUR MARKS (hovered, it says the four in words) (review SF3, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    footTexts(NS, "Entrance: Westfall 42.5, 71.7")
    note(NS, o, "a short note: the legend as marks")
  end)

  Scenes.add("hub-maptools-floor", "a dungeon of two floors with its entrance note, at the default size: \"Floor: Lower (2 of 2)\" is a button in the strip, left of Marks; the note sits between the legend and the coordinates; nothing on the map (2026-12-14)", function(pc, o)
    local NS = boot(pc, o, { w = 2140, h = 1200, scale = 1 })
    open(pc, o, NS, false, 350, 150)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    NS.Window.state.instance = TWO_FLOORS
    NS.Window.paintMapUi()
    footTexts(NS, "Entrance: Westfall 42.5, 71.7")
    note(NS, o, "the floor and the note stood in (the state's instance, CandleMap's note)")
  end)

  Scenes.add("hub-maptools-min", "the smallest window, 940 x 560, with a note: the one size with a band (the map 468 x 312 in a column that keeps 528, so the shelf stays usable); the strip is 528 wide: the note is too long even with no legend, so the legend is gone and the note, cut by the game, has all the room from the strip's left end to the coordinates; the coordinates and every button stay (2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS, { w = 940, h = 560 })
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, footTexts(NS))
    note(NS, o, "the note is cut on purpose")
  end)

  Scenes.add("hub-maptools-menu", "the Marks menu open: it opens UPWARD from the strip's Marks button, over the map, through the window's popup way; the button drawn on (S09, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    local t = tools(NS)
    if t then NS.HubMapTools.pressMarks(t) end
    local fr, kind = NS.Window.popupShown()
    note(NS, o, "popup " .. tostring(kind) .. (fr and " open" or " not open") .. ", the button " .. (t and t.menuOn and "on" or "off")
      .. ", hung from " .. tostring(NS.Window.view.marksAnchor))
  end)

  Scenes.add("hub-maptools-menu-min", "the Marks menu open at the smallest window, 940 x 560: still inside the window (2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS, { w = 940, h = 560 })
    pc.client.tick(0.3)
    local t = tools(NS)
    if t then NS.HubMapTools.pressMarks(t) end
    note(NS, o, "the menu " .. (t and t.menuOn and "open" or "not open"))
  end)

  Scenes.add("hub-maptools-zoom", "the map zoomed to 2x: the button reads \"Zoom 2x\" at the same width, the map is cut by its box and nothing of it shows under the strip (2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    local t = tools(NS)
    if t then NS.HubMapTools.pressZoom(t) end
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, "zoom " .. tostring(NS.Window.view.zoom and NS.Window.view.zoom.zoom))
  end)

  Scenes.add("hub-maptools-full", "full screen on a 1360 x 880 screen: the strip stays directly under the map; the button reads Restore (2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    local t = tools(NS)
    if t then NS.HubMapTools.pressFull(t) end
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, "full " .. tostring(NS.Window.view.full ~= nil))
  end)

  Scenes.add("hub-maptools-wide-font", "the strip at 1200 x 740 with every text measured 50% wider (the owner's client's wider face, plan 7.3) and a floor: by MEASURE the legend gives way to the note first; nothing overlaps (2026-12-14)", function(pc, o)
    local NS = boot(pc, o, nil, 1.5)
    open(pc, o, NS)
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    NS.Window.state.instance = TWO_FLOORS
    NS.Window.paintMapUi()
    note(NS, o, footTexts(NS, "Entrance: Westfall 42.5, 71.7"))
  end)

  Scenes.add("hub-maptools-shut", "the shelf folded at 1200 x 740: the map takes the height it can use (788 x 525: the side column is at its least), the strip follows it down, the shelf's TAB STRIP ALONE sits right under the strip, and the 119 the map could not use is the window's plain ground: no empty framed box (review MF1, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o)
    open(pc, o, NS)
    pc.client.tick(0.3)
    if NS.HubShelf and NS.HubShelf.setShut then NS.HubShelf.setShut(true) end
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, "the shelf shut")
  end)

  Scenes.add("hub-maptools-shut-default", "the shelf folded at the default size (1440 x 966 on a 2140 x 1200 screen): the map 1028 x 685 (it was 978 x 652), the strip, the tab strip alone, then 185 of the window's plain ground; before, a framed box of 213 with 185 of nothing in it (review MF1, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o, { w = 2140, h = 1200, scale = 1 })
    open(pc, o, NS, false, 350, 150)
    pc.client.tick(0.3)
    if NS.HubShelf and NS.HubShelf.setShut then NS.HubShelf.setShut(true) end
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, "the shelf shut, nothing saved: the default")
  end)

  Scenes.add("hub-maptools-shut-wide", "the shelf folded in a window wide enough (1900 x 1000 on a 2140 x 1200 screen): the map has ALL the height (1356 x 904) and the tab strip is at the window's bottom edge: no ground left (review MF1, 2026-12-14)", function(pc, o)
    local NS = boot(pc, o, { w = 2140, h = 1200, scale = 1 })
    open(pc, o, NS, { w = 1900, h = 1000 }, 120, 100)
    pc.client.tick(0.3)
    if NS.HubShelf and NS.HubShelf.setShut then NS.HubShelf.setShut(true) end
    pc.client.tick(0.3)
    cursorOver(NS, 0.42, 0.40)
    note(NS, o, "the shelf shut, a wide window")
  end)
end
