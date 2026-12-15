-- tests/lua/picture_scenes.lua: named scenes for the picture tool (tools/picture.py, notes/picture.md).
-- A scene puts the stand-in client of picture_client.lua in a state and opens a Candle window; the tool then
-- writes the display list as JSON, which tools/picture.py turns into HTML and a PNG.
--
--   luajit tests/lua/picture_scenes.lua KoboldsCandle <scene> [--size WxH] [--scale s] [--win WxH] [--saved file]
--                                       [--at X,Y] [--json out.json]
--   luajit tests/lua/picture_scenes.lua KoboldsCandle --list          the scene names, one a line
--
-- Adding a scene (a few lines; the boot does the rest):
--   Scenes.add("my-scene", "what it shows", function(pc, o)
--     local NS = Scenes.boot(pc, o)          -- the default character (below), every .toc file, logged in
--     pc.client.slash("look")                 -- open what the scene shows (any slash command or NS call)
-- (The look test's scenes, look-undercity / look-quest / look-flat, went with LookTest.lua on 2026-11-18.)
--   end)
-- o carries the command line (o.win = { w, h } when --win was given). A scene that sets o.window = <its frame> lets
-- --at X,Y move it as a drag would: its top left at that screen pixel (the addon itself centres it).
-- Scenes.boot(pc, o, function(state) ... end) changes the character before login: state is tests/lua/client.lua's (player, map, completed, log ...).
-- After the scene function returns, the tool lets 1 s of timers run and every visible OnUpdate fire once.

local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local Scenes = { list = {}, by = {} }

function Scenes.add(name, about, fn)
  Scenes.list[#Scenes.list + 1] = name
  Scenes.by[name] = { name = name, about = about, fn = fn }
end

-- The default character: Horde Undead Paladin, level 36, standing in Undercity (the owner's look test 3 screenshot,
-- PLAN.md 7, 2026-11-18; the character in it is level 36 Undead Paladin, PLAN.md 7, 2026-11-17). Nothing done, an
-- empty quest log: the stand-in does not know the owner's progress.
function Scenes.character(S)
  S.player = { name = "Tallowby", realm = "Stand In", side = "Horde", race = "Undead", raceFile = "Scourge", raceID = 5,
    class = "Paladin", classFile = "PALADIN", classID = 2, level = 36, guid = "Player-1-0001" }
  S.build = { "1.60.1", "70959", "Nov 13 2026", 16001 }
  S.completed, S.log = {}, {}
  S.map, S.pos, S.zoneText, S.subZoneText = 1458, { 0.66, 0.38 }, "Undercity", "Magic Quarter"
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  S.maps[1458] = { name = "Undercity", mapType = 3, parent = 1415 }
  S.maps[1420] = { name = "Tirisfal Glades", mapType = 3, parent = 1415 }
  S.factions = { [68] = { name = "Undercity", reaction = 5, value = 3100 }, [76] = { name = "Orgrimmar", reaction = 4, value = 0 } }
  return S
end

-- A saved file of the game (--saved <SavedVariables/KoboldsCandle.lua>; an old KeboldsCandle.lua is read too): its
-- KoboldsCandleDB (or the old KeboldsCandleDB when that is all it holds) is in place before the
-- addon loads, as the game does it; the character becomes the file's own (the one with the most completed quests) and its
-- completed quests are the saved list's. Hub names, settings and readings then come from that file.
-- No name is written here: the character is read from the saved file itself (owner, 2026-11-22, P3-018-D3).
function Scenes.savedChar(db)
  local best, bestN
  if type(db) == "table" and type(db.chars) == "table" then
    for key, c in pairs(db.chars) do
      local n = (type(c) == "table" and type(c.done) == "string") and #c.done or 0
      if type(key) == "string" and (not best or n > bestN or (n == bestN and key < best)) then best, bestN = key, n end
    end
  end
  if not best then return nil end
  local name, realm = best:match("^([^-]+)-(.+)$")
  return name or best, realm or ""
end
local function readSaved(path)
  local chunk, err = loadfile(path)
  if not chunk then error("cannot read " .. tostring(path) .. ": " .. tostring(err)) end
  local env = {}
  setfenv(chunk, env)
  chunk()
  -- both names, the new first, as the importers do: a saved file from before the rename (M1-054) holds only the
  -- old spelling, KeboldsCandleDB
  local db = env.KoboldsCandleDB
  if type(db) ~= "table" then db = env.KeboldsCandleDB end
  return db
end
Scenes.readSaved = readSaved

function Scenes.boot(pc, o, change)
  local S = Scenes.character(pc.client.defaultState())
  local db
  if o.saved then
    db = readSaved(o.saved)
    local name, realm = Scenes.savedChar(db)
    if name then S.player.name, S.player.realm = name, realm end
    local c = type(db) == "table" and type(db.chars) == "table" and db.chars[S.player.name .. "-" .. S.player.realm]
    if type(c) == "table" and type(c.done) == "string" then
      S.completed = {}
      for d in c.done:gmatch("%d+") do S.completed[#S.completed + 1] = tonumber(d) end
    end
  end
  if change then change(S) end
  pc.install(S, o.screen)
  if db then KoboldsCandleDB = db end
  pc.load(o.dir)
  pc.client.login()
  local NS = KoboldsCandleNS
  -- the picture's stand-in has no CreateLine (a line region tools/picture.py cannot draw): the graph block on every
  -- quest page (GraphBox.lua, since the wave C merge) draws its lines with the kit's rects, its own fall back
  if type(NS.GraphBox) == "table" then NS.GraphBox.LINES = "rects" end
  if o.win and type(NS.settings) == "function" then
    local s = NS.settings()
    s.lookWin = { w = o.win.w, h = o.win.h }
  end
  return NS
end

-- ---- the window (/candle, /candle look; KoboldsCandle/Window.lua, notes/window.md) ----------------------------------
-- The atlases the window probes (PLAN.md 7, "The game's own icons for the symbols") are answered by the stand-in
-- unless a scene takes them away (candle-noart). None of them is drawn by the stand-in as the game's picture.
local function openWindow(pc, o, change)
  local NS = Scenes.boot(pc, o, change)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  return NS
end
-- The "Needs and opens" block (GraphBox.lua) is on every quest page since the wave C merge. In the 384 wide quest
-- column its nodes are about 65 wide and a long name is cut at three lines by the font string itself (SetMaxLines,
-- GraphBox's design), which the report counts as text over its box. candle-quest and candle-bags were drawn before
-- the block existed and are held to the whole report: they show it folded (its head only); wavec-quest-graph shows
-- it open on the same page.
local function foldGraph(NS)
  if type(NS.QuestSheet) == "table" and type(NS.QuestSheet.folded) == "table" then NS.QuestSheet.folded.graph = true end
end

-- ---- MAPWIN (wave B, 2026-11-20; notes/window.md 0 and 14): zoom, full screen, a stand-in layer, a dungeon's map ----
-- The cursor is put over the map by a stand-in GetCursorPosition (screen pixels), so the status line shows it.
local function cursorOver(NS, fx, fy)
  local m = NS.Window.built().map
  local c = m.canvas
  local okL, l = pcall(c.GetLeft, c)
  local okT, t = pcall(c.GetTop, c)
  local okS, s = pcall(c.GetEffectiveScale, c)
  if not (okL and okT and l and t) then return end
  s = (okS and tonumber(s)) or 1
  rawset(_G, "GetCursorPosition", function() return (l + fx * c.kW) * s, (t - fy * c.kH) * s end)
  NS.Window.placeCoords()
end

Scenes.add("candle-places-zoom", "the window in Tirisfal Glades zoomed to 2x about Brill: marks and badges the same size, merged again, the reset chip, coordinates", function(pc, o)
  Scenes.by["candle-places"].fn(pc, o)
  local NS = KoboldsCandleNS
  local W = NS.Window
  W.zoomTo(2, 0.6, 0.55)
  pc.client.tick(0.3)                       -- the zoom still for 0.2 s: the marks merged again
  cursorOver(NS, 0.6, 0.5)
  local v = W.view
  o.note = "zoom " .. tostring(v.zoom.zoom) .. "x merged at " .. tostring(v.merge.zoom) .. "x, " .. #(v.markers or {}) .. " marks, "
    .. tostring(v.culled) .. " off the part shown; " .. tostring(v.coords and v.coords.text)
end)

Scenes.add("candle-max", "the window full screen (the screen less 16 a side) in Undercity: the bar's Restore button", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setFull(true)
  o.window = NS.Window.frame()
  o.note = "full screen " .. tostring(NS.Window.view.w) .. " x " .. tostring(NS.Window.view.h)
end)

-- a stand-in layer (what PEOPLE or DUNGEON will draw through the host): three party dots with a name each, at fixed
-- map points, placed by ctx.toPixel at the zoom; and the Game's map button, its call stood in
Scenes.add("candle-layer", "the window in Undercity at 1.6x with a stand-in layer (three named dots, 12 units at every zoom) and the Game's map button", function(pc, o)
  local NS = Scenes.boot(pc, o)
  local K = NS.Skin
  local people = { { "Thrallson", 0.55, 0.40 }, { "Mirabel", 0.62, 0.30 }, { "Gorm", 0.48, 0.52 } }
  local made = {}
  NS.Window.mapLayer({ key = "stand-in", level = 20,
    build = function(h)
      for i = 1, #people do
        local f = CreateFrame("Frame", nil, h)
        f:SetSize(12, 12)
        local dot = f:CreateTexture(nil, "ARTWORK")
        dot:SetAllPoints(f)
        dot:SetTexture("Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga")
        dot:SetVertexColor(0.3, 0.6, 1, 1)
        local fs = K.text(f, "small", K.C.text)
        fs:SetPoint("LEFT", f, "RIGHT", 3, 0)
        fs:SetText(people[i][1])
        made[i] = f
      end
    end,
    place = function(h, ctx)
      local n = 0
      for i, p in ipairs(people) do
        local x, y = ctx.toPixel(p[2], p[3])
        local f = made[i]
        f:ClearAllPoints()
        if x then f:SetPoint("CENTER", h, "TOPLEFT", x, -y); f:Show(); n = n + 1 else f:Hide() end
      end
      return n
    end,
    hide = function() end })
  NS.WorldMap["open" .. "Game"] = function() return false, "in combat: use CTRL-M" end   -- WAYBACK's call, stood in
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Window.zoomTo(1.6, 0.55, 0.42)
  pc.client.tick(0.3)
  cursorOver(NS, 0.55, 0.42)
  local L = NS.Window.layers()[1]
  o.note = "layer placed " .. tostring(L.placed) .. " times, last " .. tostring(L.last and L.last.result) .. " dots; zoom "
    .. tostring(NS.Window.view.zoom.zoom)
end)

Scenes.add("candle-dungeon", "the window opened inside a dungeon (NS.Dungeon stood in): its map, the floor chip, the breadcrumb back to the zone", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.maps[1581] = { name = "The Deadmines", mapType = 4, parent = 1415 }
    S.maps[1582] = { name = "The Deadmines", mapType = 4, parent = 1415 }
  end)
  NS.Dungeon = { here = function() return { map = 1581, name = "The Deadmines",
    floors = { { map = 1581, name = "Upper deck" }, { map = 1582, name = "The cove" } }, floor = 1 } end }
  pc.client.slash("look")
  o.window = NS.Window.frame()
  o.note = "map " .. tostring((NS.Window.built().map:Current())) .. ", floor " .. tostring(NS.Window.view.floor and NS.Window.view.floor.floor)
end)

-- ---- SHELL (wave C, 2026-11-21; notes/window.md 17): the top bar, a view in the body, the zone list, the key ----------
-- The views and NS.Settings are stand-ins (TABLE, SEARCH and SETTINGS build the real ones in their own copies).
local function shellViews(NS)
  local K = NS.Skin
  local W = NS.Window
  NS.Settings = { open = function() end }
  local function standTable(parent)
    local f = CreateFrame("Frame", nil, parent)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.10, 0.08, 0.06, 1)
    local head = K.text(f, "head", K.C.gold)
    head:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -14)
    head:SetText("ALL QUESTS (A STAND-IN VIEW)")
    rawset(f, "rows", {})
    local env = W.env()
    local n = 0
    for _, id in ipairs(NS.DB.questIds()) do
      local q = NS.DB.quest(id, env.side)
      if type(q) == "table" and q.home == "m1458" and type(q.level) == "number" then
        n = n + 1
        local lv = K.text(f, "line", K.C.dim)
        lv:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(40 + (n - 1) * 22))
        lv:SetText(tostring(q.level))
        local nm = K.text(f, "line", K.C.text)
        nm:SetPoint("TOPLEFT", f, "TOPLEFT", 56, -(40 + (n - 1) * 22))
        nm:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -(40 + (n - 1) * 22))
        nm:SetText(NS.Model.taggedName(id, env))
        f.rows[n] = id
        if n >= 18 then break end
      end
    end
    return f
  end
  W.view({ key = "table", title = "All quests", order = 10, build = standTable, layout = function() end, paint = function() end })
  W.view({ key = "level", title = "At my level", order = 20, build = function(p) return CreateFrame("Frame", nil, p) end })
  W.view({ key = "search", title = "Search", order = 30, search = true, build = function(p) return CreateFrame("Frame", nil, p) end })
end

Scenes.add("shell-bar", "the window's new top bar in Undercity: view chips (Zone, All quests, At my level; stand-ins), the search box, Settings, Full screen, a small X; the status line with the log count and the data's stamp", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.log = { { id = 1358, title = "Sample for Helbrim", level = 18 }, { id = 367, title = "A New Plague", level = 10 } }
  end)
  shellViews(NS)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local v = NS.Window.view
  o.note = "bar: " .. table.concat(v.bar.views, ", ") .. "; status: " .. tostring(v.status)
end)

Scenes.add("shell-table", "a stand-in table-like view taking the whole body, a quest open beside it in the quest box's column", function(pc, o)
  local NS = Scenes.boot(pc, o)
  shellViews(NS)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local W = NS.Window
  W.showView("table")
  local fr = W.viewDef("table").frame
  local id = fr and fr.rows and fr.rows[3]
  if id then W.openQuest(id) end
  o.note = "view " .. tostring(W.view.host.view) .. ", column " .. tostring(W.view.host.column) .. ", quest " .. tostring(id)
end)

Scenes.add("shell-zonelist", "the zone list open: the filter box, the jump links, done / total at each line's right (Counts)", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  for _ = 1, 80 do if type(NS.Counts.step) == "function" then NS.Counts.step() end end
  W.built().zoneB:Click()
  for _ = 1, 80 do if type(NS.Counts.step) == "function" then NS.Counts.step() end end
  W.paint()
  local n = 0
  for _, l in ipairs(W.view.pickLines or {}) do if l.count then n = n + 1 end end
  o.note = #(W.view.pickLines or {}) .. " lines, " .. n .. " with a count; jumps " .. table.concat(W.view.pickJumps or {}, ", ")
end)

Scenes.add("shell-zonelist-dungeons", "the zone list jumped to Dungeons by its link; a second picture of it narrowed by \"cave\" in the filter box is shell-zonelist-find", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  W.built().zoneB:Click()
  W.pickJump("Dungeons")
  o.note = "first line " .. tostring(W.view.pickLines and W.view.pickLines[1] and W.view.pickLines[1].text)
end)

Scenes.add("shell-zonelist-battlegrounds", "the zone list jumped to Battlegrounds by its link (P2-040): the three battlegrounds under a heading of their own, after Raids (Unconfirmed dungeons is empty since 2026-12-13 and its link not drawn); four jump links on one line", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  W.built().zoneB:Click()
  W.pickJump("Battlegrounds")
  local l = W.view.pickLines or {}
  o.note = "first lines " .. tostring(l[1] and l[1].text) .. ", " .. tostring(l[2] and l[2].text) .. ", "
    .. tostring(l[3] and l[3].text) .. ", " .. tostring(l[4] and l[4].text) .. "; jumps " .. table.concat(W.view.pickJumps or {}, ", ")
end)

-- 2026-12-13 (owner: only the raids and dungeons known in WoW Forever): with the Compendium part (KoboldDB_Compendium)
-- loaded, the six closed raids have no line and the empty Unconfirmed group no link (it is not drawn, not greyed).
Scenes.add("shell-zonelist-raids", "the zone list with the Compendium part loaded, jumped to Raids: Hyjal Summit, Onyxia's Lair, The Barrow Deeps only; four jump links (Zones, Dungeons, Raids, Battlegrounds), no Unconfirmed", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  local kdb = pc.kdb or pc.client.kdb
  kdb.part("KoboldDB_Compendium")
  W.zoneCache = nil
  W.built().zoneB:Click()
  W.pickJump("Raids")
  W.paint()
  local l = W.view.pickLines or {}
  local t = {}
  for i = 1, 6 do t[#t + 1] = tostring(l[i] and l[i].text) end
  o.note = "first lines " .. table.concat(t, ", ") .. "; links drawn " .. table.concat(W.view.pickJumpLinks or {}, ", ")
end)

Scenes.add("shell-zonelist-find","the zone list narrowed by \"cave\" typed in its filter box", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  W.built().zoneB:Click()
  local box = W.built().pickFind.box
  box:SetText("cave")
  W.state:setPickFind("cave")
  o.note = #(W.view.pickLines or {}) .. " lines for \"cave\""
end)

Scenes.add("shell-key", "the key of the marks as a popup under the \"?\" chip beside Marks (candle-badges: five tracked quests' places, grey and yellow \"?\")", function(pc, o)
  Scenes.by["candle-badges"].fn(pc, o)
  local NS = KoboldsCandleNS
  NS.Window.keyPopup(true)
  o.note = "key: " .. table.concat(NS.Window.view.key or {}, ", ")
end)

Scenes.add("candle-list", "the rebuilt window in Undercity: the map and the list (the default view)", function(pc, o)
  openWindow(pc, o)
end)

-- DUNGEON (wave B, Dungeon.lua): inside The Deadmines, the client gives the instance map with art but no position, and
-- names the area: the caption layer says "You are in: Mast Room". Every answer is a stand-in (none seen on Forever).
Scenes.add("dungeon-caption", "inside a dungeon with no position: the instance map and \"You are in: <area>\" (Dungeon.lua)",
  function(pc, o)
  local NS = openWindow(pc, o, function(S)
    S.maps[1436] = { name = "Westfall", mapType = 3, parent = 1415 }
    S.maps[291] = { name = "The Deadmines", mapType = 4, parent = 1436 }
    S.map, S.pos, S.zoneText, S.subZoneText = 291, nil, "The Deadmines", "Mast Room"
  end)
  _G.IsInInstance = function() return true, "party" end
  _G.GetInstanceInfo = function() return "The Deadmines", "party", 1, "Normal", 5, 0, false, 36, 5, nil end
  _G.GetMinimapZoneText = function() return "Mast Room" end
  _G.GetRealZoneText = function() return "The Deadmines" end
  NS.Window.setZone("m291")
  local D, W = NS.Dungeon, NS.Window
  if not D.registered then
    -- this build's window has no layers (MAPWIN's NS.Window.mapLayer): a holder over the map stands in for it
    local m = W.built() and W.built().map
    local holder = CreateFrame("Frame", nil, m.frame)
    holder:SetPoint("TOPLEFT", m.frame, "TOPLEFT", 0, 0)
    holder:SetPoint("BOTTOMRIGHT", m.frame, "BOTTOMRIGHT", 0, 0)
    D.layer.build(holder)
    D.layer.place(holder, { mapID = 291, shown = true })
  end
  o.note = tostring(D.shown)
end)

-- The dungeons' own map tiles (2026-11-20, Dungeon.lua's art drawn by CandleMap): the client's two file tests stood in
-- (every tile known), the instance calls stood in. The picture tool draws a tile by path as a hatched region (it has
-- no picture of the client's files): what the scene shows is the layout, the chip, the breadcrumb and the caption.
local function artClient(known)
  rawset(_G, "C_UIFileAsset", { GetFileID = function() if known then return 449591 end return nil end })
  rawset(_G, "GetFileIDFromPath", function() if known then return 449591 end return -3 end)
end
local function inside(pc, id, name)
  rawset(_G, "IsInInstance", function() return true, "party" end)
  rawset(_G, "GetInstanceInfo", function() return name, "party", 1, "Normal", 5, 0, false, id, 5, nil end)
  rawset(_G, "GetRealZoneText", function() return name end)
  pc.client.state.map, pc.client.state.pos, pc.client.state.zoneText, pc.client.state.subZoneText = nil, nil, name, ""
  pc.client.fire("ZONE_CHANGED_NEW_AREA")
end
local function artNote(NS)
  local W = NS.Window
  local m = W.built().map
  local a = m:Art()
  local id, key = m:Current()
  return "art " .. tostring(a and a.art) .. " floor " .. tostring(a and a.floor) .. " of " .. tostring(a and a.floors)
    .. "; map " .. tostring(id) .. ", zone " .. tostring(key) .. "; list " .. tostring(W.view.head and W.view.head.zone)
    .. "; caption " .. tostring(NS.Dungeon.shown)
end

Scenes.add("dungeon-art-inside", "inside The Deadmines (the game gives no map): its own map tiles, floor 1 of 2, the chip, \"back to Undercity\", the caption",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.toggle(false)
  inside(pc, 36, "Deadmines")
  pc.client.tick(1)
  pc.client.slash("look")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = artNote(NS)
end)

Scenes.add("dungeon-art-picked", "Scarlet Monastery picked from Undercity (outside): its own map tiles, floor 3 of 4, no caption",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m302")
  NS.Window.state:setFloor(3)
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = artNote(NS)
end)

Scenes.add("dungeon-noart", "inside Ruins of Lordaeron (no map tiles in the client): the last zone and today's caption, unchanged",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.toggle(false)
  inside(pc, 2999, "Ruins of Lordaeron")
  pc.client.tick(1)
  pc.client.slash("look")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = artNote(NS)
end)

-- The dungeons new in Forever (P2-030): a map put together from the minimap's own pieces, by file number. The data is
-- the real KoboldDB_Maps of the workshop; the picture tool has no picture of the client's files, so each piece is
-- drawn as a hatched region where and how big the data puts it, NOT turned (the tool does not turn textures): what
-- the scene shows is the layout of the pieces, the title, the zone list and that nothing else is drawn on the map.
local function piecesNote(NS)
  local m = NS.Window.built().map
  local a = m:Art()
  local id, key = m:Current()
  return "art " .. tostring(a and a.art) .. ", pieces " .. tostring(a and a.pieces and #a.pieces) .. ", box "
    .. tostring(a and a.w) .. " x " .. tostring(a and a.h) .. "; map " .. tostring(id) .. ", zone " .. tostring(key)
    .. "; ground pieces " .. tostring(a and a.ground) .. " (" .. tostring(a and a.unchecked) .. " not checked)"
    .. "; refused " .. tostring(m.model and m.model.roomsBad) .. ", ground refused " .. tostring(m.model and m.model.groundBad)
    .. "; empty text: " .. tostring(m.model and m.model.why)
end

Scenes.add("dungeon-pieces-picked", "The Hall of Thanes picked in the zone list (new in Forever, no map in the game): its 45 minimap pieces laid out as one map",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16919")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = piecesNote(NS)
end)

Scenes.add("dungeon-pieces-alcaz", "Alcaz Prison picked: 30 minimap pieces, the other dungeon whose pieces need no turning call",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16620")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = piecesNote(NS)
end)

-- The detailed map (ticket P2-031 steps 4 to 7). The tool cannot show the game's own pictures: a ground piece, a
-- cave picture or a painted tile is a box with its file number, and a turned picture is drawn unturned. What these
-- pictures DO show: which squares are filled, that they join with no gap, that marks and chips sit over them, the
-- zoom chip's words, and the menu's two new rows. The NOTE under each says the numbers.
local function terrainNote(NS)
  local m = NS.Window.built().map
  local s = m:TerrainState()
  if not s then return "no detailed ground on this map" end
  local sh = s.shown or {}
  return ("zone %d yards wide; detail from %sx, deepest zoom %sx, now %sx; detail %s; %s ground pieces, %s painted cave maps, "
    .. "%s caves of %s pictures; %s still waiting to be set; switches: Detailed terrain %s, Caves %s"):format(
    math.floor(s.yards + 0.5), tostring(s.switchZoom), tostring(s.maxZoom), tostring(s.zoom), s.on and "ON" or "off",
    tostring(sh.ground), tostring(sh.painted), tostring(sh.caves), tostring(sh.cavePictures), tostring(s.waiting),
    s.detail and "on" or "off", s.caves and "on" or "off")
end
local function terrainAt(pc, o, zoom, north, west, change)
  local NS = openWindow(pc, o)
  NS.Window.setZone("m1411")
  pc.client.tick(0.1)
  if change then change(NS) end
  local m = NS.Window.built().map
  local zone = m.model and m.model.terrain
  local fx, fy = 0.5, 0.5
  if zone and north then fx, fy = NS.Terrain.point(zone, north, west) end
  m:SetView(zoom == "max" and m:maxZoom() or zoom, fx, fy, "zoom")
  for _ = 1, 20 do m:terrainFill() end            -- the frames that set the waiting pictures
  pc.client.tick(0.3)
  o.window = NS.Window.frame()
  o.note = terrainNote(NS)
  return NS
end

Scenes.add("terrain-ground", "Durotar zoomed to 8x: the ground drawn from the game's minimap pieces (boxes with their file numbers here), marks on top, the zoom chip",
  function(pc, o) terrainAt(pc, o, 8, 1338.2, -4394.3) end)

Scenes.add("terrain-switch", "Durotar at 2x, its switch point in the usual window: the first zoom step at which the ground pieces replace the painted map",
  function(pc, o) terrainAt(pc, o, 2) end)

Scenes.add("terrain-off", "Durotar with \"Detailed terrain\" switched off, asked for 8x: the painted map at 4x, as before the ticket",
  function(pc, o) terrainAt(pc, o, 8, nil, nil, function(NS) NS.WorldMap.setTerrain("detail", false) end) end)

Scenes.add("terrain-cave", "Durotar at its deepest zoom over Skull Rock: the game's painted cave map, twelve tiles, laid on the cave's place over dimmed ground",
  function(pc, o) terrainAt(pc, o, "max", 1490.5, -4764) end)

Scenes.add("terrain-cave-pictures", "the Caves switch ON (it is off by default): a Durotar cave made of minimap pictures, each at the data's place and size (the tool cannot turn or crop them)",
  function(pc, o)
  terrainAt(pc, o, "max", nil, nil, function(NS)
    NS.WorldMap.setTerrain("caves", true)
  end)
  local NS = KoboldsCandleNS
  local m = NS.Window.built().map
  local zone = m.model and m.model.terrain
  local pick
  if zone and type(NS.DB.caves) == "function" then
    local skip = NS.DB.caveMaps(1411)
    for _, cv in ipairs(NS.DB.caves(1411)) do
      local covered = false
      for _, sk in ipairs(skip) do if NS.Terrain.overlap(sk, cv) > NS.Terrain.OVERLAP then covered = true end end
      local fx, fy = NS.Terrain.point(zone, (cv.north0 + cv.north1) / 2, (cv.west0 + cv.west1) / 2)
      if not covered and not pick and fx > 0.1 and fx < 0.9 and fy > 0.1 and fy < 0.9 then pick = { fx, fy, cv } end
    end
  end
  if pick then
    m:SetView(m:maxZoom(), pick[1], pick[2], "pan")
    for _ = 1, 20 do m:terrainFill() end
    pc.client.tick(0.3)
    o.note = terrainNote(NS) .. "; the cave in the middle is number " .. pick[3].id .. " of the data, " .. #pick[3].pictures .. " pictures"
  end
end)

Scenes.add("terrain-menu", "the Marks menu with the map data installed: two more rows, \"Detailed terrain\" ticked and \"Caves\" not",
  function(pc, o)
  local NS = terrainAt(pc, o, 4)
  NS.Window.marksMenu(true)
  pc.client.tick(0.1)
end)

-- Review fix 2026-11-24: /candle dungeon turn draws the map again. Blackmaw Hold has pieces with a left-over turn.
-- The tool does not turn textures, so the picture is the same layout either way; the NOTE is what to read: the
-- sense the map on screen was drawn with before and after the command, and how often the map was drawn.
Scenes.add("dungeon-pieces-turned", "Blackmaw Hold picked, then /candle dungeon turn typed: the map is drawn again with its pieces turned the other way (see the note; the tool cannot show a turn)",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16554")
  pc.client.tick(0.1)
  local m = NS.Window.built().map
  local before, drawnBefore = m:Art() and m:Art().sense, NS.Window.counts().map
  pc.client.slash("dungeon turn")
  pc.client.tick(0.1)
  local after, drawnAfter = m:Art() and m:Art().sense, NS.Window.counts().map
  o.window = NS.Window.frame()
  o.note = piecesNote(NS) .. "; turn sense on screen before " .. tostring(before) .. ", after " .. tostring(after)
    .. "; the map was drawn " .. tostring(drawnAfter - drawnBefore) .. " more time(s)"
  NS.Dungeon.TURN_SENSE = 1
end)

-- A dungeon the data has an entry for but no piece: none is like that since the ground pieces ship (P3-028-D2,
-- 2026-11-24), so the scene makes one up (the reader answers an entry with no piece for Ruins of Lordaeron). The
-- plain words must stay for a dungeon that comes with no piece.
Scenes.add("dungeon-pieces-none", "a dungeon with an entry and no piece in the data (made up: Ruins of Lordaeron as it was before its ground shipped): the reason in plain words",
  function(pc, o)
  local NS = openWindow(pc, o)
  local real = NS.DB.dungeonTiles
  NS.DB.dungeonTiles = function(id)
    if id == "d16611" or id == 2999 then return { map = 2999, zone = "d16611", w = 0, h = 0, tiles = {}, ground = 9 } end
    return real(id)
  end
  NS.Window.setZone("d16611")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = piecesNote(NS)
  NS.DB.dungeonTiles = real
end)

-- The ground pieces (P3-028-D2, the owner's yes of 2026-11-24). The tool has no picture of the client's files: each
-- piece is a plain rectangle where and how big the data puts it. What to read: the squares tile with no gap, north
-- at the top, and (Blackmaw Hold) the small indoor pieces sit ON the ground squares, not beside them.
Scenes.add("dungeon-ground-ruins", "Ruins of Lordaeron picked: its map is its 9 ground pieces, three rows of three (none could be checked against the game's tables)",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16611")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = piecesNote(NS)
end)

Scenes.add("dungeon-ground-excavation", "Excavation Site: Wetlands picked: its map is its 39 ground pieces",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16732")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = piecesNote(NS)
end)

Scenes.add("dungeon-ground-blackmaw", "Blackmaw Hold picked: 25 ground pieces under its 49 indoor pieces",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16554")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = piecesNote(NS)
end)

-- The boss list beside a dungeon's map (ticket P2-050): the game's own boss names in the game's order, in a box at
-- the map's left edge under the chips' row. The names are the real KoboldDB_Maps of the workshop. One scene for each
-- kind of dungeon: a painted map, a map of minimap pieces, and a dungeon nobody has a boss place for.
local function bossNote(NS)
  local v = NS.Window.view.bosses
  if not v then return "no boss list" end
  return v.shown .. " bosses of map " .. tostring(v.map) .. ": " .. table.concat(v.names, ", ") .. "; " .. v.more
    .. " more not shown; closing line: " .. tostring(v.foot) .. "; the box ends at " .. v.bottom .. " of the map's "
    .. v.mapH .. " (must end by " .. v.limit .. ")"
end

Scenes.add("dungeon-bosses-painted", "Ragefire Chasm picked (a painted map): its four bosses beside the map, and the line that nobody has recorded where they stand",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m213")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = bossNote(NS)
end)

Scenes.add("dungeon-bosses-pieces", "The Hall of Thanes picked (a map of minimap pieces): its four bosses beside the map",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16919")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = bossNote(NS)
end)

-- The Shaper's Terrace is the one new dungeon left with names and no place (Blackmaw Hold was the scene until the
-- data of kobold-db ticket P3-052 placed its bosses).
Scenes.add("dungeon-bosses-noplaces", "The Shaper's Terrace picked (boss names, no boss places): its eleven bosses and the line that nobody has recorded where they stand",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16667")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = bossNote(NS)
end)

Scenes.add("dungeon-bosses-long", "Blackrock Depths picked inside the smallest window: the names that fit and a line counting the rest",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.frame():SetSize(940, 560)
  NS.Window.setZone("m242")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = bossNote(NS)
end)

-- Boss marks on a new dungeon's map (ticket P2-051): a hollow ring where other players met each boss, beside the
-- boss list. The places are the real KoboldDB_Maps of the workshop. The tool draws the ring and the dot as plain
-- regions of their size, not as the ring's own picture.
local function bossMarkNote(NS)
  local v = NS.Dungeon.bossView
  local m = NS.Dungeon.bossMarks(NS.Window.built().map:Art() and NS.Window.built().map:Art().art)
  local at = {}
  for i, mk in ipairs(m and m.marks or {}) do at[i] = mk.name .. " at " .. math.floor(mk.x * 100 + 0.5) .. "%, " .. math.floor(mk.y * 100 + 0.5) .. "%" end
  return (v and (v.drawn .. " of " .. v.n .. " boss marks drawn on map " .. tostring(v.map)) or "no boss mark") .. ": "
    .. table.concat(at, "; ") .. ". " .. bossNote(NS)
end

Scenes.add("dungeon-bossmarks-hall", "The Hall of Thanes picked: its four boss marks on the map of pieces, and its boss list",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16919")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = bossMarkNote(NS)
end)

Scenes.add("dungeon-bossmarks-dalaran", "City of Dalaran picked: eight boss marks, and a ninth boss the list calls not placed",
  function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setZone("d16544")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = bossMarkNote(NS)
end)

-- Boss marks on the painted maps of the original dungeons (ticket P2-052): the same ring, on the floor's own
-- picture; the list says each boss's floor. The places are the real KoboldDB_Maps of the workshop. The tool has no
-- picture of the client's map files: a painted floor is a plain rectangle, so the pictures show where on the floor
-- a mark falls and what the list says, never whether a mark sits in the right room.
local function floorMarkNote(NS)
  local v = NS.Dungeon.bossView
  local art = NS.Window.built().map:Art()
  local m = NS.Dungeon.bossMarksOn(art)
  local at = {}
  for i, mk in ipairs(m and m.marks or {}) do
    at[i] = mk.name .. " at " .. math.floor(mk.x * 100 + 0.5) .. "%, " .. math.floor(mk.y * 100 + 0.5) .. "%"
      .. (mk.floorUnsure and " (floor not certain)" or "") .. (mk.unseen and " (original game)" or " (players)")
  end
  local lines = {}
  local box = NS.Window.built().bossBox
  for i = 1, (NS.Window.view.bosses and NS.Window.view.bosses.shown or 0) do
    local fs = box.rows[i].fs
    lines[i] = tostring(fs.text or (type(fs.GetText) == "function" and fs:GetText()) or "?")
  end
  return "floor " .. tostring(art and art.floor) .. " of " .. tostring(art and art.floors) .. ": "
    .. (v and (v.drawn .. " of " .. v.n .. " boss marks drawn") or "no boss mark") .. ": " .. table.concat(at, "; ")
    .. ". The list: " .. table.concat(lines, "; ") .. "; closing line: " .. tostring(NS.Window.view.bosses and NS.Window.view.bosses.foot)
end

Scenes.add("dungeon-bossfloors-shadowfang", "Shadowfang Keep picked (seven painted floors), floor 1: the bosses of that floor marked, and the list saying each boss's floor",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m310")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = floorMarkNote(NS)
end)

Scenes.add("dungeon-bossfloors-deadmines-2", "The Deadmines, floor 2 after a boss of that floor was picked in the list: its mark lit",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m291")
  pc.client.tick(0.1)
  local m2 = NS.Dungeon.floorBossMarks("deadmines", 2)
  if m2 then NS.Window.bossPick(m2.marks[1].id) end
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = floorMarkNote(NS)
end)

Scenes.add("dungeon-bossfloors-wailing", "Wailing Caverns picked (one painted floor): with today's data all eight bosses are marked on the one picture",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m279")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = floorMarkNote(NS)
end)

Scenes.add("dungeon-bossfloors-spire", "Blackrock Spire, floor 1: every boss's floor is not certain, so each is marked fainter and listed as unsure",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m253")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = floorMarkNote(NS)
end)

Scenes.add("dungeon-bossfloors-nobox", "Blackrock Spire, floor 7 (the data cannot place anything on this picture): the list, no mark, one line saying why",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m253")
  NS.Window.state:setFloor(7)
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = floorMarkNote(NS)
end)

Scenes.add("dungeon-bossfloors-scholomance", "Scholomance as drawn today, painted floor 1: no boss can be placed on these pictures; each says it is on the minimap view (P2-053), the choice after the floors",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m306")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = floorMarkNote(NS)
end)

-- The fallback view of an original dungeon (ticket P2-053): the same dungeon from the minimap's pieces, the choice
-- after its painted floors. Today's data has one for Scholomance and Blackrock Spire (none for Wailing Caverns).
-- Each piece is a plain rectangle in the tool, as for the new dungeons.
Scenes.add("dungeon-fallback-scholomance", "Scholomance, the choice after its four painted floors: the whole dungeon from 21 minimap pieces, with its bosses marked",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m306")
  NS.Window.state:setFloor(5)
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = tostring(NS.Window.view.floor and NS.Window.view.floor.label) .. ": " .. floorMarkNote(NS)
end)

Scenes.add("dungeon-fallback-spire", "Blackrock Spire, the choice after its seven painted floors: the whole dungeon from 89 minimap pieces, with its bosses marked",
  function(pc, o)
  local NS = openWindow(pc, o)
  artClient(true)
  NS.Window.setZone("m253")
  NS.Window.state:setFloor(8)
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = tostring(NS.Window.view.floor and NS.Window.view.floor.label) .. ": " .. floorMarkNote(NS)
end)

-- Quest marks inside a dungeon (ticket P2-054): the same marks as outdoors (a person's mark, a badge per objective
-- place in its quest's colour), on the dungeon's own map, beside the boss rings. The places are the real
-- KoboldDB_Maps of the workshop: the original game's, not seen in Forever. The held quests are tracked through
-- Game.track (Candle's own set on this stand-in client), as the outdoor scenes do.
local RFC_LOG = { { header = true, title = "Ragefire Chasm" }, { id = 5722, title = "Searching for the Lost Satchel", level = 16 },
  { id = 5728, title = "Hidden Enemies", level = 16 }, { id = 5761, title = "Slaying the Beast", level = 16 },
  { id = 5723, title = "Testing an Enemy's Strength", level = 15 } }
local function questMarkNote(NS)
  local v = NS.Window.view
  local people, places = {}, {}
  for i, mk in ipairs(v.markers or {}) do people[i] = tostring(mk.name) .. " (" .. tostring(mk.mark) .. ", " .. tostring(mk.count) .. ")" end
  for i, p in ipairs(v.places or {}) do places[i] = tostring(p.name) .. " (" .. tostring(p.kind) .. ", quest " .. tostring(p.quest) .. ")" end
  local b = NS.Dungeon.bossView
  return (v.dungeonQuests and ("quest places of " .. tostring(v.dungeonQuests.art) .. ", floor " .. tostring(v.dungeonQuests.floor)) or "no dungeon quest places")
    .. ": people: " .. table.concat(people, "; ") .. ". Objective places: " .. table.concat(places, "; ") .. ". "
    .. (b and (b.drawn .. " boss marks") or "no boss mark")
end

Scenes.add("dungeon-quests-ragefire", "Ragefire Chasm with four of its quests in the log: the person a quest is handed to, the places of the objectives in the quests' colours, and the four boss rings",
  function(pc, o)
  local NS = openWindow(pc, o, function(S) S.log = RFC_LOG end)
  artClient(true)
  for _, id in ipairs({ 5722, 5728, 5761, 5723 }) do NS.Game.track(id, true) end
  NS.Window.setZone("m213")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  o.note = questMarkNote(NS)
end)

Scenes.add("dungeon-quests-leftout", "Ragefire Chasm, the quest Testing an Enemy's Strength open: its creatures stand in too many places to mark, so the quest box names them under its objectives",
  function(pc, o)
  local NS = openWindow(pc, o, function(S) S.log = RFC_LOG end)
  artClient(true)
  foldGraph(NS)
  for _, id in ipairs({ 5722, 5728, 5761, 5723 }) do NS.Game.track(id, true) end
  NS.Window.setZone("m213")
  NS.Window.open(5723)
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  local lines = {}
  for _, b in ipairs(NS.Box.dungeonLeftOut(5723, NS.Window.env())) do lines[#lines + 1] = b.text end
  o.note = table.concat(lines, " / ") .. ". " .. questMarkNote(NS)
end)

Scenes.add("dungeon-quests-hall", "The Hall of Thanes (new in Forever) with An Ancient Grudge in the log: no quest mark of its own; the boss the quest asks for names it in its hover",
  function(pc, o)
  local NS = openWindow(pc, o, function(S)
    S.log = { { header = true, title = "The Hall of Thanes" }, { id = 96395, title = "An Ancient Grudge", level = 60 } }
  end)
  NS.Game.track(96395, true)
  NS.Window.setZone("d16919")
  pc.client.tick(0.1)
  o.window = NS.Window.frame()
  local said = {}
  local m = NS.Dungeon.bossMarksOn(NS.Window.built().map:Art())
  for _, mk in ipairs(m and m.marks or {}) do
    for _, q in ipairs(mk.quests or {}) do said[#said + 1] = mk.name .. ": Wanted for: " .. tostring(q.name) end
  end
  o.note = table.concat(said, "; ") .. ". " .. questMarkNote(NS)
end)

-- a quest that is a step of a chain of three or more, from the list
local function chainQuest(NS)
  local W = NS.Window
  for _, it in ipairs(W.view.items or {}) do
    if it.kind == "row" and it.row.chain and (it.row.chain.count or 0) >= 3 then return it.row.id end
  end
  for _, it in ipairs(W.view.items or {}) do if it.kind == "row" then return it.row.id end end
end

Scenes.add("candle-quest", "the rebuilt window: a quest of a chain open in the quest box", function(pc, o)
  local NS = openWindow(pc, o)
  foldGraph(NS)
  local id = chainQuest(NS)
  o.note = "quest " .. tostring(id)
  if id then NS.Window.open(id) end
end)

-- The quest giver's picture (P2-037): the same page with the game answering that it has the giver's model. The
-- off-game picture cannot draw a figure: it shows the box (a tint and an edge) where the figure stands in game, at the
-- right of the head under the title, and that no line of the page moved (compare with candle-quest).
Scenes.add("candle-giver", "a quest page with the giver's picture: the box at the right of the head (the figure itself only draws in game)", function(pc, o)
  local NS = openWindow(pc, o)
  foldGraph(NS)
  local id = chainQuest(NS)
  local giver
  if id then
    for _, b in ipairs(NS.Box.boxBlocks(id, NS.Box.env())) do
      if b.kind == "where" and b.role == "start" then giver = b.npc break end
    end
  end
  pc.modelFiles = {}
  if giver then pc.modelFiles[giver] = 917116 end
  o.note = "quest " .. tostring(id) .. ", giver " .. tostring(giver)
  if id then NS.Window.open(id) end
end)

Scenes.add("candle-marker", "the rebuilt window: a marker clicked, the list shows only its quests", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  local best, bi = nil, nil
  for i, mk in ipairs(W.view.markers or {}) do if not best or mk.count > best.count then best, bi = mk, i end end
  o.note = best and (best.name .. ", " .. best.count .. " quests") or "no marker"
  if bi then W.filterMarker(bi) end
  if best and best.count == 1 then W.back() end
end)

Scenes.add("candle-glyph", "the rebuilt window with marks drawn as glyphs (/candle marks glyph)", function(pc, o)
  local NS = Scenes.boot(pc, o)
  pc.client.slash("marks glyph")
  pc.client.slash("look")
  o.window = NS.Window.frame()
end)

Scenes.add("candle-noart", "the rebuilt window on a client with none of the new atlases: every fallback", function(pc, o)
  for name in pairs(pc.CANDLE_ATLASES) do pc.ATLASES[name] = nil end   -- each scene runs in its own process
  openWindow(pc, o)
end)

-- (the icon sheet's two scenes, candle-icons and candle-noart-icons, went with /candle icons: M1-055)

-- A quest in the log with three objectives, two partly done and one finished (the game's own numbers, as
-- C_QuestLog.GetQuestObjectives gives them in the log); its box open
Scenes.add("candle-objectives", "the rebuilt window: a quest in the log, one line per objective with its count", function(pc, o)
  local NS = openWindow(pc, o, function(S)
    -- a second held quest (3): the description guard compares the open quest's text with another held quest's
    S.log = { { header = true, title = "Undercity" }, { id = 1164, title = "To Steal From Thieves", level = 36 },
      { id = 367, title = "A New Plague", level = 7 } }
    S.quests[1164] = { title = "To Steal From Thieves", level = 36, objectives = {
      { text = "3/10 Thieves' Tools", type = "item", numRequired = 10, numFulfilled = 3, finished = false },
      { text = "6/6 Hidden Ledger Page", type = "item", numRequired = 6, numFulfilled = 6, finished = true },
      { text = "1/4 Forged Seal", type = "item", numRequired = 4, numFulfilled = 1, finished = false } } }
  end)
  NS.Window.open(1164)
  o.note = "quest 1164 in the log"
end)

-- A quest NOT in the log whose items are partly in the bags: the game gives the counts needed (it does for a quest
-- not in the log, PLAN.md 7), the bags give how many you have
Scenes.add("candle-bags", "the rebuilt window: a quest not taken yet, its items counted in the bags", function(pc, o)
  local NS = openWindow(pc, o, function(S)
    S.bags = { [4646] = 1, [4641] = 3 }
    S.quests[736] = { title = "The Star, the Hand and the Heart", level = 44, objectives = {
      { text = "0/1  ", type = "item", numRequired = 1 }, { text = "0/1  ", type = "item", numRequired = 1 },
      { text = "0/1  ", type = "item", numRequired = 1 } } }
  end)
  foldGraph(NS)
  NS.Window.open(736)
  o.note = "quest 736, not in the log, two of its items in the bags"
end)

-- The character's own marker: standing in Undercity facing west (pi / 2), the map shown is Undercity
Scenes.add("candle-player", "the window: your character's marker on the map, facing west", function(pc, o)
  local NS = openWindow(pc, o, function(S) S.facing = math.pi / 2 end)
  o.note = NS.Window.view.you and ("you at " .. tostring(NS.Window.view.you.x) .. ", " .. tostring(NS.Window.view.you.y)) or "no marker"
end)

-- The panel (Panel.lua, W1 2026-11-19) as a component: built twice under two parents side by side, each with its own
-- state, search box and zone (Undercity's list; Tirisfal Glades with a quest of its open), both painting. Candle's
-- window is not opened. The next work item puts one such panel on the game's map window, 384 wide.
Scenes.add("candle-two-panels", "the panel built twice under two parents, each on its own zone, both painting", function(pc, o)
  local NS = Scenes.boot(pc, o)
  local K, W, H, GAP = NS.Skin, NS.Panel.SIZE.side, 600, 12
  local box = CreateFrame("Frame", "KoboldsCandleTwoPanels", UIParent)
  box:SetSize(2 * W + GAP + 2, H + 24)      -- a margin under the panels, as the window's status line is under its own
  box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  K.rect(box, K.C.mapBg, "BACKGROUND"):SetAllPoints(box)
  K.edge(box, K.C.edge)
  local notes = {}
  for i, zone in ipairs({ "m1458", "m1420" }) do
    local host = CreateFrame("Frame", nil, box)
    host:SetSize(W, H)
    host:SetPoint("TOPLEFT", box, "TOPLEFT", 1 + (i - 1) * (W + GAP), -1)
    K.rect(host, K.C.panel, "BACKGROUND"):SetAllPoints(host)
    local st = NS.State.new()
    local p = NS.Panel.create(host, { state = st, search = true, divider = false })
    p.frame:SetAllPoints(host)
    p:Layout(W, H)
    st:setZone(zone)
    if i == 2 then
      for _, it in ipairs(p.view.items or {}) do
        if it.kind == "row" then st:openQuest(it.row.id) break end
      end
    end
    notes[#notes + 1] = tostring(p.view.head and p.view.head.zone) .. (p.view.open and (" quest " .. p.view.open) or " list")
  end
  o.window = box
  o.note = table.concat(notes, "; ")
end)

-- ---- the game's own map window (M1 marks; notes/worldmarks.md) -----------------------------------------------------
-- The scene plays the game: it draws a stand-in of the game's map window (a plain map rectangle, the game's quest log
-- as a labelled grey block, a title line) and opens it; Candle then adds its marks, objective spots and the candle
-- button. A "screen" frame of the scene holds the window, so the layout report's window is the screen area, not the
-- game's window alone. A level 8 Undead in Tirisfal Glades with three quests of the zone in the log. None of the
-- game's window is a Forever fact. (The side panel's scene, world-panel, went with WorldPanel.lua on 2026-11-19.)
-- The three are tracked (Game.track, as Candle's Track button does; Candle's own set on this stand-in client): with
-- nothing tracked a held quest's objective spots do not show (the owner's rule, notes/own-window-plan.md decision 7).
local function gameMap(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 8
    S.map, S.pos, S.zoneText, S.subZoneText = 1420, { 0.6, 0.5 }, "Tirisfal Glades", "Brill"
    S.log = { { header = true, title = "Tirisfal Glades" }, { id = 365, title = "Fields of Grief", level = 7 },
      { id = 381, title = "The Scarlet Crusade", level = 4 }, { id = 404, title = "A Putrid Task", level = 6 } }
    S.quests[404] = { title = "A Putrid Task", level = 6, objectives = {
      { text = "3/7 Putrid Claw", type = "item", numRequired = 7, numFulfilled = 3, finished = false } } }
  end)
  for _, id in ipairs({ 365, 381, 404 }) do NS.Game.track(id, true) end
  local W, H = 700, 470
  local screen = CreateFrame("Frame", "KoboldsCandleWorldScene", UIParent)
  screen:SetSize(W + 8, H + 8)
  screen:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 8, -40)
  local wm = WorldMapFrame
  rawset(wm, "GetCanvasScale", function() return 1 end)
  rawset(wm, "GetMapID", function() return 1420 end)
  rawset(wm, "IsMaximized", function() return false end)
  wm:SetParent(screen)
  wm:SetSize(W, H)
  wm:SetPoint("TOPLEFT", screen, "TOPLEFT", 4, -4)
  local bg = wm:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(wm)
  bg:SetColorTexture(0.12, 0.11, 0.1, 1)
  local title = wm:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOP", wm, "TOP", 0, -7)
  title:SetText("World Map (the game's window, stand-in)")
  local sc = CreateFrame("Frame", nil, wm)           -- the scroll area the canvas sits in
  sc:SetPoint("TOPLEFT", wm, "TOPLEFT", 6, -28)
  sc:SetSize(468, 436)
  sc:SetClipsChildren(true)                          -- the game's scroll area clips what is on its canvas
  local canvas = CreateFrame("Frame", nil, sc)
  canvas:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, 0)
  canvas:SetSize(468, 312)
  local art = canvas:CreateTexture(nil, "BACKGROUND")
  art:SetAllPoints(canvas)
  art:SetColorTexture(0.62, 0.55, 0.38, 1)
  local log = CreateFrame("Frame", nil, wm)
  log:SetPoint("TOPLEFT", wm, "TOPLEFT", 480, -28)
  log:SetPoint("BOTTOMRIGHT", wm, "BOTTOMRIGHT", -6, 6)
  local lb = log:CreateTexture(nil, "BACKGROUND")
  lb:SetAllPoints(log)
  lb:SetColorTexture(0.32, 0.32, 0.32, 1)
  local ll = log:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  ll:SetPoint("CENTER", log, "CENTER", 0, 0)
  ll:SetText("The game's quest log")
  rawset(wm, "GetCanvas", function() return canvas end)
  wm:Show()
  o.window = screen
  return NS
end

-- (the marks are drawn on the frame after the map opens: review GM1)
Scenes.add("world-marks", "the game's map window (stand-in) with Candle's quest marks, objective spots and the Compendium button", function(pc, o)
  local NS = gameMap(pc, o)
  pc.client.tick(0.5)
  local v = NS.WorldMarks.view
  o.note = tostring(v.zone) .. ": " .. #v.givers .. " giver marks, " .. #v.spots .. " objective spots"
end)

-- The game's map plain again (slice S10 of the one-window plan, 2026-12-13): the Compendium's strip, panel, border, boss
-- squares and Herbs / Ore dots (the wikimap-* scenes) and the candle button with its menu (world-marks-menu) are gone.
-- The same stand-in of the game's window as world-marks, Candle's marks switched off (they wait for the owner's
-- ruling, M1-080-D1, and world-marks shows them): what is left of ours is the one "Compendium" button at the map's top
-- left. No mock-up picture exists for it.
Scenes.add("gamemap-plain", "the game's map window (stand-in) with nothing of ours on it but the one Compendium button at its top left (Candle's marks switched off for the picture)", function(pc, o)
  local NS = gameMap(pc, o)
  NS.WorldMap.set("on", false)
  pc.client.tick(0.5)
  local b = NS.WorldMap.btn.wiki
  local st = b and NS.Skin.state[b]
  o.note = "the Compendium button: " .. (b and ("made, on " .. tostring(NS.WorldMap.btn.anchor) .. " at "
    .. NS.WorldMap.BUTTON.x .. ", " .. NS.WorldMap.BUTTON.y .. ", label " .. tostring(st and st.fs:GetText())) or "not made")
    .. "; Candle's marks on the game's map: " .. (NS.WorldMap.on() and "on" or "off") .. ", "
    .. #NS.WorldMarks.view.givers .. " giver marks drawn"
end)

-- ---- quest places on Candle's own map (MAPS, 2026-11-19; notes/worldmarks.md 9) ------------------------------------
-- A level 8 Undead in Tirisfal Glades with four quests in the log: Fields of Grief (365) and The Scarlet Crusade (381)
-- tracked, A Putrid Task (404) in progress and not tracked, 370 ready to hand in and not tracked. Only the two tracked
-- quests' objective spots and in-progress turn-ins show; the ready quest's "?" shows; the quests that can be taken show
-- as before. The two are tracked through Game.track (Candle's own set on this stand-in client).
Scenes.add("candle-places", "the window in Tirisfal Glades: four quests held, two tracked: only their spots, and the ready quest's \"?\"", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 8
    S.map, S.pos, S.zoneText, S.subZoneText = 1420, { 0.6, 0.5 }, "Tirisfal Glades", "Brill"
    S.log = { { header = true, title = "Tirisfal Glades" }, { id = 365, title = "Fields of Grief", level = 7 },
      { id = 381, title = "The Scarlet Crusade", level = 4 }, { id = 404, title = "A Putrid Task", level = 6 },
      { id = 370, title = "At War With The Scarlet Crusade", level = 6, complete = true } }
    S.pos = { 0.55, 0.62 }      -- south-west of Brill: the arrow does not cover the "?" at Executor Zygand in Brill
    S.quests[404] = { title = "A Putrid Task", level = 6, objectives = {
      { text = "3/7 Putrid Claw", type = "item", numRequired = 7, numFulfilled = 3, finished = false } } }
  end)
  NS.Game.track(365, true)
  NS.Game.track(381, true)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local v = NS.Window.view
  local per = {}
  for _, p in ipairs(v.places or {}) do per[p.quest] = (per[p.quest] or 0) + 1 end
  local parts = {}
  for q, n in pairs(per) do parts[#parts + 1] = q .. " x" .. n end
  table.sort(parts)
  o.note = tostring(NS.Window.state.zone) .. ": " .. #(v.markers or {}) .. " marks, spots " .. table.concat(parts, ", ")
end)

-- The same window with its Marks menu open (the game's map's layer menu: the same saved switches)
Scenes.add("candle-places-menu", "the window's Marks menu open over the map (which marks show)", function(pc, o)
  Scenes.by["candle-places"].fn(pc, o)
  KoboldsCandleNS.Window.marksMenu(true)
end)

-- ---- command line ----------------------------------------------------------------------------------------------
local function wh(s)
  local w, h = tostring(s or ""):match("^(%d+)[xX](%d+)$")
  if w then return { w = tonumber(w), h = tonumber(h) } end
end

function Scenes.main(argv)
  local dir = argv[1] or "KoboldsCandle"
  if argv[2] == "--list" then
    for _, n in ipairs(Scenes.list) do io.write(n, "\t", Scenes.by[n].about, "\n") end
    return 0
  end
  local name = argv[2]
  local sc = Scenes.by[name or ""]
  if not sc then
    io.stderr:write("no scene called " .. tostring(name) .. "; scenes: " .. table.concat(Scenes.list, ", ") .. "\n")
    return 2
  end
  local o = { dir = dir:gsub("[/\\]$", ""), screen = { w = 1417, h = 874, scale = 1.2 } }
  local out
  local i = 3
  while argv[i] do
    local a, v = argv[i], argv[i + 1]
    if a == "--size" then local s = wh(v) if s then o.screen.w, o.screen.h = s.w, s.h end i = i + 2
    elseif a == "--scale" then o.screen.scale = tonumber(v) or o.screen.scale i = i + 2
    elseif a == "--win" then o.win = wh(v) i = i + 2
    elseif a == "--json" then out = v i = i + 2
    elseif a == "--saved" then o.saved = v i = i + 2
    elseif a == "--at" then
      local x, y = tostring(v):match("^(%-?[%d.]+),(%-?[%d.]+)$")
      o.at = x and { tonumber(x), tonumber(y) } or nil
      i = i + 2
    else io.stderr:write("unknown argument " .. tostring(a) .. "\n") return 2 end
  end
  local PC = dofile(here .. "picture_client.lua")
  local ok, err = pcall(sc.fn, PC, o)
  if not ok then io.stderr:write("scene " .. name .. " failed: " .. tostring(err) .. "\n") return 1 end
  if o.at and type(o.window) == "table" then
    local sc = PC.scaleOf(o.window)
    o.window:ClearAllPoints()
    o.window:SetPoint("TOPLEFT", UIParent, "TOPLEFT", o.at[1] / sc, -o.at[2] / sc)
  end
  PC.settle(1)
  local extra = { scene = name, about = sc.about, note = o.note, chat = PC.client.chat, errors = PC.client.errors }
  local items, report
  if out then items, report = PC.export(out, extra) else items, report = PC.displayList() end
  for _, line in ipairs(PC.reportText(report)) do io.write(line, "\n") end
  return 0
end

-- ---- the QUEST item (2026-11-19, notes/actions.md): a held quest's page with its own description, a timer, the money it
-- needs, and the row of buttons at its foot (Abandon, Share, Track). The real foot is Panel.lua's (another item), so
-- the scene draws the page and the bar in a frame of its own, 384 wide as the panel. The quest-page calls are
-- stand-ins set here (none seen on Forever): the description by log index, a 12 min timer, 1g 50s needed, tracked,
-- in a party.
Scenes.add("candle-actions", "a held quest's page: its description, timer, money, and Abandon / Share / Track at its foot", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    -- a second held quest (3): the description guard compares the open quest's text with another held quest's
    S.log = { { header = true, title = "Undercity" }, { id = 1164, title = "To Steal From Thieves", level = 36 },
      { id = 367, title = "A New Plague", level = 7 } }
    S.quests[1164] = { title = "To Steal From Thieves", level = 36, objectives = {
      { text = "3/10 Thieves' Tools", type = "item", numRequired = 10, numFulfilled = 3, finished = false },
      { text = "1/4 Forged Seal", type = "item", numRequired = 4, numFulfilled = 1, finished = false } } }
  end)
  local Q = C_QuestLog
  Q.GetLogIndexForQuestID = function(id) return id == 1164 and 2 or id == 367 and 3 or nil end
  Q.GetSelectedQuest = function() return 0 end
  Q.GetQuestWatchType = function(id) return id == 1164 and 0 or nil end
  Q.IsPushableQuest = function() return true end
  Q.GetTimeAllowed = function(id) if id == 1164 then return 900, 180 end end
  Q.GetRequiredMoney = function(id) return id == 1164 and 15000 or 0 end
  rawset(_G, "IsInGroup", function() return true end)
  rawset(_G, "InCombatLockdown", function() return false end)
  rawset(_G, "GetQuestLogQuestText", function(i)
    if i == 2 then
      return "The thieves of the Magic Quarter have grown bold. They carry tools stolen from our own alchemists, and "
        .. "seals forged in the Dark Lady's name. Take them back, and bring them to me before the trail goes cold.", "objectives"
    elseif i == 3 then
      return "(Stand-in description of the second held quest.)", "objectives"
    end
  end)
  NS.Game.invalidate()
  local K = NS.Skin
  local W, H, PAD = 384, 600, 14
  local box = CreateFrame("Frame", "KoboldsCandleActionsScene", UIParent)
  box:SetSize(W, H)
  box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  box:SetClipsChildren(true)            -- as the panel's quest box clips its sheet
  local paper = K.rect(box, K.C.paper, "BACKGROUND")
  paper:SetAllPoints(box)
  K.edge(box, K.C.inkRule)
  local content = CreateFrame("Frame", nil, box)
  content:SetPoint("TOPLEFT", box, "TOPLEFT", PAD, -PAD)
  content:SetSize(W - 2 * PAD, 10)
  local view = {}
  local sheet = NS.QuestSheet.create(content, { view = view, sel = function() return 1164 end, open = function() end })
  local env = NS.env()
  local blocks = NS.Box.boxBlocks(1164, env, false)
  local y = sheet:paint(blocks, W - 2 * PAD, env)
  content:SetHeight(y)
  local bar = NS.QuestSheet.actions(box, { changed = function() end })
  bar.frame:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", PAD, 2)
  bar.frame:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -PAD, 2)
  local h = bar:paint(1164, env, W - 2 * PAD)
  box:SetHeight(PAD + y + 10 + h + 2)
  local rule = K.rect(box, K.C.inkRule, "ARTWORK")
  rule:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", PAD, h + 2)
  rule:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -PAD, h + 2)
  rule:SetHeight(1)
  o.window = box
  local b = bar.view.buttons or {}
  o.note = "quest 1164 held; bar " .. tostring(h) .. " high: " .. tostring(b.abandon and b.abandon.label) .. " / "
    .. tostring(b.share and b.share.label) .. " / " .. tostring(b.track and b.track.label) .. "; text by "
    .. tostring(NS.Game.probes.questText)
end)

-- ==== LIST (2026-11-19): the log in the list (notes/view.md 9) ==========================================================
-- Seven quests of three other zones in the log (the game files them under their zones' headers), three ready to hand
-- in; standing in Undercity none of them has anything to do on the map shown, so all are "In your log, elsewhere".
-- env.tracked and env.logCap come from Game.lua: the quests are tracked through Game.track (Candle's own set on this
-- stand-in client) and the stand-in answers the log cap call with 40 (the cap the map probe saw in game).
local LIST_LOG = {
  { header = true, title = "Tirisfal Glades" },
  { id = 354, title = "Deaths in the Family", level = 11, complete = true },
  { id = 356, title = "Rear Guard Patrol", level = 11 },
  { id = 369, title = "A New Plague", level = 11 },
  { header = true, title = "Silverpine Forest" },
  { id = 421, title = "Prove Your Worth", level = 11 },
  { id = 422, title = "Arugal's Folly", level = 11, complete = true },
  { header = true, title = "The Barrens" },
  { id = 843, title = "Gann's Reclamation", level = 23, complete = true },
  { id = 844, title = "Plainstrider Menace", level = 12 },
}
local function listEnv(NS, tracked)
  C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
  for id in pairs(tracked) do NS.Game.track(id, true) end
  NS.Game.changed()
end

Scenes.add("candle-elsewhere", "the window: \"In your log, elsewhere\" unfolded, three zone groups, one folded, two rows tracked", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S) S.log = LIST_LOG end)
  listEnv(NS, { [356] = true, [844] = true })
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local st = NS.Window.state
  st:toggleFold("elsewhere")
  st:toggleGroup("m1421")
  local v = NS.Window.view
  local g = {}
  for _, it in ipairs(v.items or {}) do if it.kind == "group" then g[#g + 1] = it.name .. (it.folded and " (folded)" or "") end end
  o.note = table.concat(g, ", ") .. "; " .. tostring(v.head and v.head.log)
end)

-- A held quest open with a foot under the sheet: a stand-in of QuestSheet.actions (the real bar is QUEST's), three
-- buttons in a 30 high row, fixed to the bottom of the quest box while the sheet scrolls above it.
Scenes.add("candle-foot", "the window: a quest of the log open, a stand-in row of buttons fixed at the foot of the quest box", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S) S.log = LIST_LOG end)
  listEnv(NS, { [356] = true })
  local K = NS.Skin
  NS.QuestSheet.actions = function(parent, host)
    local fr = CreateFrame("Frame", nil, parent)
    local bar = { frame = fr }
    local a = K.button(fr, "Abandon", function() end)
    K.place(a, "LEFT", fr, "LEFT", 0, 0)
    local t = K.button(fr, "Stop tracking", function() end)
    K.place(t, "CENTER", fr, "CENTER", 0, 0)
    local s = K.button(fr, "Share", function() end)
    K.place(s, "RIGHT", fr, "RIGHT", 0, 0)
    function bar:paint(id, env, width) return 30 end
    return bar
  end
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Window.open(356)
  o.note = "quest 356 open, foot " .. tostring(NS.Window.panel().view.foot and NS.Window.panel().view.foot.h)
end)

-- ==== SHEET (wave C, 2026-11-21; notes/actions.md 7, notes/wave-c-sheet.md): the quest page's own controls ==========
-- Set as goal / Hide this quest / Mark done as chips under the title; a block of another file between two of the
-- page's blocks; a long chain opened at the step in front of the player. The stand-in answers the completed-quest
-- calls unless a scene takes them away (then "Mark done" is offered: the game cannot say).
local function sheetTake(NS)
  for _, it in ipairs(NS.Window.view.items or {}) do
    if it.kind == "row" and it.row.mark and it.row.mark.mark == "take" then return it.row.id end
  end
end
local function sheetNote(NS, extra)
  local v = NS.Window.panel().view
  local t = {}
  for _, c in ipairs((v.controls or {}).items or {}) do t[#t + 1] = c.text .. (c.on and " (on)" or "") end
  return "quest " .. tostring(v.open) .. ": " .. table.concat(t, ", ") .. (extra and ("; " .. extra) or "")
end
local function sheetNoDoneCalls(pc, NS)
  pc.client.without("C_QuestLog.GetAllCompletedQuestIDs")
  pc.client.without("C_QuestLog.IsQuestFlaggedCompleted")
  NS.Game.invalidate()
  NS.Game.changed()
end

Scenes.add("sheet-controls", "the quest page: Set as goal, Hide this quest and Mark done under the title (the game cannot say what is done)", function(pc, o)
  local NS = openWindow(pc, o)
  sheetNoDoneCalls(pc, NS)
  local id = sheetTake(NS)
  if id then NS.Window.open(id) end
  o.note = sheetNote(NS, "doneSrc " .. tostring(NS.env().doneSrc))
end)

Scenes.add("sheet-nomark", "the quest page: Set as goal and Hide this quest only (the game says which quests are done)", function(pc, o)
  local NS = openWindow(pc, o)
  local id = sheetTake(NS)
  if id then NS.Window.open(id) end
  o.note = sheetNote(NS, "doneSrc " .. tostring(NS.env().doneSrc))
end)

Scenes.add("sheet-goal-hidden", "the quest page of a quest set as a goal and hidden: both chips on", function(pc, o)
  local NS = openWindow(pc, o)
  local id = sheetTake(NS)
  if id then
    NS.Goals.add(id)
    NS.Model.setMark(id, "ignore", NS.charKey())
    NS.Window.open(id)
  end
  o.note = sheetNote(NS)
end)

Scenes.add("sheet-block", "the quest page with a stand-in block of another file (QuestSheet.block) between Starts at and Turn in", function(pc, o)
  local NS = openWindow(pc, o)
  local K = NS.Skin
  local made
  NS.QuestSheet.block("standin", { order = 35, title = "Stand-in block", paint = function(parent, id, env, w)
    if not made then
      made = { box = K.rect(parent, K.C.inkRule, "ARTWORK", nil, 0.35), text = K.text(parent, "sheetSmall", K.C.ink) }
      made.box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
      made.box:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
      made.text:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -8)
    end
    made.text:SetText("Drawn by another file for quest " .. tostring(id))
    return 48
  end })
  local id = sheetTake(NS)
  if id then NS.Window.open(id) end
  local seq = {}
  for _, l in ipairs(NS.Window.panel().view.layout or {}) do
    seq[#seq + 1] = l.kind == "block" and ("[" .. l.name .. "]") or tostring(l.text or l.kind)
  end
  o.note = sheetNote(NS, table.concat(seq, ", "))
end)

Scenes.add("sheet-chain39", "the quest page of a 39-step chain (Riverglades story line) opened at step 17, sixteen steps done", function(pc, o)
  local NS = openWindow(pc, o)
  local env = NS.env()
  local C = NS.Chains
  local chain
  for _, e in ipairs(C.list(nil, env, { sync = true })) do
    if e.name == "Riverglades story line" then chain = e end
  end
  local steps = chain and C.steps(chain.key, env) or {}
  local done = {}
  for i = 1, math.min(16, #steps) do
    for _, x in ipairs(C.stepIds(steps[i])) do done[#done + 1] = x end
  end
  local S = pc.client.state
  for _, x in ipairs(done) do S.completed[#S.completed + 1] = x end
  NS.Game.invalidate()
  NS.Game.changed()
  local at = steps[17] and C.stepIds(steps[17])[1]
  if at then NS.Window.open(at) end
  NS.Window.state:scrollBox(-1, 300)           -- the chain section in sight (the sheet scrolls; nothing is rebuilt)
  local v = NS.Window.panel().view
  local nums = {}
  for _, s in ipairs(v.steps or {}) do nums[#nums + 1] = tostring(s.num) .. (s.here and " here" or "") .. (s.front and " front" or "") end
  o.note = "chain " .. tostring(chain and chain.n) .. " steps, quest " .. tostring(at) .. "; steps shown " .. table.concat(nums, ", ")
    .. "; " .. tostring(v.chainFold and v.chainFold.text)
end)

-- ==== the wave A merge (notes/wave-a-merge.md): the items together ==================================================
-- A level 11 Undead in Tirisfal Glades with five quests held in two zones: Fields of Grief (365), The Scarlet Crusade
-- (381) and At War With The Scarlet Crusade (370, ready to hand in) in Tirisfal Glades, Prove Your Worth (421) and
-- Arugal's Folly (422) in Silverpine Forest. 365 and 421 are tracked through Game.track (Candle's own set on this
-- stand-in client). The stand-in answers the log cap (40), the quest's log index, a description per log index, a
-- party and a shareable quest (none of these answers is a Forever fact; the description is a placeholder text).
local WHOLE_LOG = {
  { header = true, title = "Tirisfal Glades" },
  { id = 365, title = "Fields of Grief", level = 7 },
  { id = 381, title = "The Scarlet Crusade", level = 4 },
  { id = 370, title = "At War With The Scarlet Crusade", level = 6, complete = true },
  { header = true, title = "Silverpine Forest" },
  { id = 421, title = "Prove Your Worth", level = 11 },
  { id = 422, title = "Arugal's Folly", level = 11 },
}
local function wholeBoot(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 11
    S.map, S.pos, S.zoneText, S.subZoneText = 1420, { 0.55, 0.62 }, "Tirisfal Glades", "Brill"
    S.log = WHOLE_LOG
  end)
  local Q = C_QuestLog
  Q.GetMaxNumQuestsCanAccept = function() return 40 end
  Q.GetLogIndexForQuestID = function(id)
    for i, e in ipairs(WHOLE_LOG) do if e.id == id then return i end end
  end
  Q.IsPushableQuest = function() return true end
  rawset(_G, "IsInGroup", function() return true end)
  rawset(_G, "InCombatLockdown", function() return false end)
  rawset(_G, "GetQuestLogQuestText", function(i)
    local e = WHOLE_LOG[i]
    if e and e.id then
      return "(Stand-in description of " .. e.title .. ": the text the game's own quest page shows, read for this log "
        .. "entry without changing the quest the game has selected.)", "objectives"
    end
  end)
  NS.Game.invalidate()
  NS.Game.track(365, true)
  NS.Game.track(421, true)
  return NS
end

Scenes.add("candle-whole", "the wave together: five quests held in two zones, two tracked, one ready; In your log, elsewhere by zone unfolded, the count", function(pc, o)
  local NS = wholeBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local st = NS.Window.state
  if NS.Window.state.folded.elsewhere ~= false then st:toggleFold("elsewhere") end
  local v = NS.Window.view
  local g = {}
  for _, it in ipairs(v.items or {}) do if it.kind == "group" then g[#g + 1] = it.name .. " " .. tostring(it.n) end end
  local tr = 0
  for _, d in ipairs(v.rows or {}) do if d.tracked then tr = tr + 1 end end
  local per = {}
  for _, p in ipairs(v.places or {}) do per[p.quest] = (per[p.quest] or 0) + 1 end
  local spots = {}
  for q, n in pairs(per) do spots[#spots + 1] = q .. " x" .. n end
  table.sort(spots)
  o.note = tostring(st.zone) .. "; " .. tostring(v.head and v.head.log) .. "; groups " .. table.concat(g, ", ")
    .. "; " .. tr .. " rows tracked; spots " .. table.concat(spots, ", ")
end)

-- ---- LEVEL (wave C, 2026-11-21; notes/levelview.md): the "At my level" view ---------------------------------------
-- The shell's view host is another builder's: here the view is mounted in a stand-in body (a plain frame the size of
-- the window's body, 1060 x 560) through NS.LevelView.mount. The character is the default level 36 Horde Undead,
-- with two Desolace quests held (one ready) and one in Thousand Needles, four done; the zones' maps get their
-- continents (the stand-in client knows only a few maps; the game answers every one).
local LEVEL_CONT = { [1414] = { 1411, 1412, 1413, 1438, 1439, 1440, 1441, 1442, 1443, 1444, 1445, 1446, 1447, 1448,
  1449, 1450, 1451, 1452, 1454, 1456, 1457, 2524 }, [1415] = { 1416, 1417, 1418, 1419, 1420, 1421, 1422, 1423, 1424,
  1425, 1426, 1427, 1428, 1429, 1431, 1432, 1433, 1434, 1435, 1436, 1437, 1453, 1455, 1458 } }
local function levelBoot(pc, o, extra)
  local NS = Scenes.boot(pc, o, function(S)
    S.maps[1414] = { name = "Kalimdor", mapType = 2, parent = 947 }
    S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
    for cont, list in pairs(LEVEL_CONT) do
      for _, m in ipairs(list) do S.maps[m] = S.maps[m] or { name = "map " .. m, mapType = 3, parent = cont } end
    end
    S.log = { { header = true, title = "Desolace" }, { id = 1365, title = "Khan Dez'hepah", level = 35 },
      { id = 1366, title = "Centaur Bounty", level = 31, complete = true },
      { header = true, title = "Thousand Needles" }, { id = 1107, title = "Encrusted Tail Fins", level = 35 } }
    S.completed = { 1361, 1362, 185, 186 }
    if extra then extra(S) end
  end)
  -- the maps' names as the data has them (the data addon is loaded only now), then read again as at a login
  for _, list in pairs(LEVEL_CONT) do
    for _, m in ipairs(list) do
      local z = NS.DB.zone("m" .. m)
      if z and z.name then pc.client.state.maps[m].name = z.name end
    end
  end
  pc.client.fire("PLAYER_ENTERING_WORLD", false, true)
  local body = CreateFrame("Frame", "KoboldsCandleLevelScene", UIParent)
  body:SetSize(1060, 560)
  body:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  o.window = body
  NS.LevelView.mount(body, 1060, 560)
  pc.client.tick(2)             -- the slices of Now.atLevel and of Counts, one a frame
  NS.LevelView.redraw()
  return NS
end
local function levelNote(NS)
  local v = NS.LevelView.view
  local first, n = nil, 0
  for _, it in ipairs(v.items or {}) do if it.kind == "zone" then n = n + 1; first = first or it.text end end
  return tostring(v.status) .. "; " .. n .. " zone rows drawn, first " .. tostring(first)
end

Scenes.add("level-36-horde", "At my level for a level 36 Horde character: zones by continent, Dungeons and raids last, can take / in log / ready / done", function(pc, o)
  local NS = levelBoot(pc, o)
  o.note = levelNote(NS)
end)

Scenes.add("level-zone-open", "At my level with Desolace unfolded: its ready and held quests first, then what can be taken near level 36", function(pc, o)
  local NS = levelBoot(pc, o)
  NS.LevelView.toggleOpen("m1443")
  o.note = levelNote(NS) .. "; Desolace unfolded"
end)

Scenes.add("level-everything", "At my level on \"Everything I can take\" with dungeons hidden", function(pc, o)
  local NS = levelBoot(pc, o)
  NS.LevelView.setMode("all")
  NS.LevelView.setHideDungeons(true)
  o.note = levelNote(NS)
end)

Scenes.add("candle-whole-quest", "the wave together: a tracked held quest open: its description, Abandon / Share / Stop tracking, its spots on the map", function(pc, o)
  local NS = wholeBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Window.open(365)
  local foot = NS.Window.panel().foot
  local b = foot and foot.view.buttons or {}
  local n = 0
  for _, p in ipairs(NS.Window.view.places or {}) do if p.quest == 365 then n = n + 1 end end
  o.note = "quest 365 open; foot: " .. tostring(b.abandon and b.abandon.label) .. " / " .. tostring(b.share and b.share.label)
    .. " / " .. tostring(b.track and b.track.label) .. "; text by " .. tostring(NS.Game.probes.questText) .. "; 365 spots " .. n
end)

-- ---- GRAPH (wave C, notes/graphbox.md): "Needs and opens", the quest box's picture ----------------------------------
-- QuestSheet.block is builder SHEET's and is not in this tree yet: these scenes stand it in. After the sheet's own
-- blocks it draws each registered block's title as a "head" block (with its rule) and gives the painter a frame of
-- the sheet's content, W wide (opts.w: narrower, to show a narrow block). Lines are rects (the stand-in has no
-- CreateLine); the box is scrolled to its end so the picture is in view.
local function graphStandIn(NS, opts)
  opts = opts or {}
  local reg, order = {}, {}
  NS.QuestSheet.block = function(name, def) if not reg[name] then order[#order + 1] = name end reg[name] = def end
  NS.GraphBox.registered = false
  NS.GraphBox.LINES = "rects"
  NS.GraphBox.register()
  local painter = NS.Window.panel().painter
  local P = getmetatable(painter).__index
  local orig = P.paint
  P.paint = function(self, blocks, W, env)
    local y = orig(self, blocks, W, env)
    self.graphHolders = self.graphHolders or {}
    for _, name in ipairs(order) do
      local def = reg[name]
      y = y + self:block({ kind = "head", text = def.title, rule = true }, y, W, env)
      local h = self.graphHolders[name]
      if not h then h = CreateFrame("Frame", nil, self.content) self.graphHolders[name] = h end
      local bw = opts.w and math.min(W, opts.w) or W
      h:ClearAllPoints()
      h:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -y)
      h:SetSize(bw, 10)
      local hh = def.paint(h, self:sel(), env, bw)
      h:SetHeight(math.max(1, hh))
      y = y + hh + 6
    end
    return y
  end
end
local function graphOpen(NS, id)
  NS.Window.open(id)
  NS.Window.state:scrollBox(-200, 48)
end
local function graphNote(NS, extra)
  local l = NS.GraphBox.stats.last or {}
  return "quest " .. tostring(l.id) .. ": " .. tostring(l.mode) .. ", depth " .. tostring(l.depth) .. ", " .. tostring(l.nodes)
    .. " nodes, " .. tostring(l.edges) .. " edges, " .. tostring(l.junctions) .. " junctions, " .. tostring(l.labels)
    .. " labels, " .. tostring(l.width) .. " x " .. tostring(l.height) .. " in " .. tostring(l.w) .. ", cut "
    .. tostring(l.before) .. " before / " .. tostring(l.after) .. " after; a line of a name " .. tostring(NS.GraphBox.metrics.lineH)
    .. " (" .. tostring(NS.GraphBox.metrics.how) .. ")" .. (extra and ("; " .. extra) or "")
end

Scenes.add("graph-needs-and-opens", "the quest box of Bandarion Keep (96899, Tirisfal Glades): needs ALL of two quests, two steps each way, its picture under the page", function(pc, o)
  local NS = wholeBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  graphStandIn(NS)
  graphOpen(NS, 96899)
  o.note = graphNote(NS)
end)

Scenes.add("graph-nothing", "the quest box of The Chill of Death (375): nothing before it, nothing after: one line", function(pc, o)
  local NS = wholeBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  graphStandIn(NS)
  graphOpen(NS, 375)
  o.note = graphNote(NS)
end)

Scenes.add("graph-whole-chain", "The Dead Fields (437, Silverpine Forest) after a click on Show the whole chain: the chain laid out, wider than the block, dragged sideways", function(pc, o)
  local NS = wholeBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  graphStandIn(NS)
  graphOpen(NS, 437)
  local before = NS.GraphBox.stats.last and NS.GraphBox.stats.last.nodes
  for _, b in pairs(NS.GraphBox.blocks) do b.link:GetScript("OnClick")(b.link, "LeftButton") end
  NS.Window.state:scrollBox(-200, 48)
  o.note = graphNote(NS, "around showed " .. tostring(before) .. " nodes; repainted by " .. tostring(NS.GraphBox.stats.relayout))
end)

Scenes.add("graph-narrow", "Bandarion Keep (96899) in a block 240 wide: one step each way, \"+N more\" on the side that was cut", function(pc, o)
  local NS = wholeBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  graphStandIn(NS, { w = 240 })
  graphOpen(NS, 96899)
  o.note = graphNote(NS)
end)

Scenes.add("candle-picker", "the rebuilt window with the zone picker open (a click on the zone's name in the breadcrumb): one line per zone, under group heads (review WN1)", function(pc, o)
  local NS = openWindow(pc, o)
  local b = NS.Window.built()
  b.zoneB:GetScript("OnClick")(b.zoneB, "LeftButton")
  local lines = NS.Window.view.pickLines or {}
  local first, last = lines[1], lines[#lines]
  o.note = "picker " .. tostring(NS.Window.state.picker) .. "; " .. #lines .. " lines of " .. tostring(NS.Window.view.picker)
    .. (first and ("; first " .. tostring(first.text) .. " at " .. first.top) or "") .. (last and ("; last " .. tostring(last.text) .. " at " .. last.top) or "")
end)

-- ==== SEARCH (wave C, notes/searchview.md): the Search view. The shell that hosts views (SHELL's NS.Window.view) is
-- not in this tree, so the scene puts the view's frame in a box of its own, 640 x 520, as the window's body would,
-- and types the text into the state's "find" (what the top bar's box does). The index is built in slices and the
-- search runs after the text (the next frame since P2-044): the scene lets the timers run before it unfolds anything.
-- Not in the game yet (ticket P2-055): the page of a quest the data marks says so under its level line.
-- M1-056: the quest's chain is its line: Scarlet Diversions is step 1 of 8 (the key line), the three Call to Arms
-- quests are its lead-ins (not steps), The Scourge Cauldrons is "also opens, another chain".
Scenes.add("sheet-chain-line", "the quest page of Scarlet Diversions (5096): Chain Scholomance key ~, Step 1 of 8, three lead-ins above step 1, The Scourge Cauldrons as another chain (M1-056)", function(pc, o)
  local NS = openWindow(pc, o)
  foldGraph(NS)
  NS.Window.open(5096)
  local env = NS.env()
  local bb = NS.Box.chainBlocks(5096, env, false, {})
  local head = bb[1]
  NS.Window.state:scrollBox(-200, 48)
  o.note = sheetNote(NS, "side " .. tostring(env.side) .. "; chain " .. tostring(head and head.text) .. ", "
    .. tostring(head and head.count) .. "; " .. #bb .. " blocks")
end)

-- M1-056 fix round (review Must fix 1): one number everywhere. The same page scrolled to its foot, where the Labels
-- line says "Chain 1 of 8" (it said the old group's "Chain 2 of 12" under "Step 1 of 8").
Scenes.add("sheet-chain-labels", "the quest page of Scarlet Diversions (5096), More details on, at its foot: the Labels line says Chain 1 of 8, as the chain block's Step 1 of 8 (M1-056 fix round)", function(pc, o)
  local NS = openWindow(pc, o)
  foldGraph(NS)
  NS.Window.setMore(true)                 -- the Labels section is under More details, at the page's foot
  NS.Window.open(5096)
  local env = NS.env()
  local lab
  for _, l in ipairs(NS.Labels.of(NS.DB.quest(5096, env.side), env.side, env)) do if l.key == "chain" then lab = l.text end end
  local head = NS.Box.chainBlocks(5096, env, false, {})[1]
  NS.Window.state:scrollBox(-200, 100000)
  o.note = sheetNote(NS, "side " .. tostring(env.side) .. "; label " .. tostring(lab) .. "; chain block " .. tostring(head and head.count))
end)

-- The list of Western Plaguelands (5096's zone) for a level 55 character: Scarlet Diversions' chain badge says 1/8,
-- and each step of the key line its own number (the badges read Chains.pos, the quest page's numbers).
Scenes.add("list-chain-scarlet", "the zone list of Western Plaguelands, level 55: Scarlet Diversions' chain badge 1/8, the key line's other steps theirs (M1-056 fix round)", function(pc, o)
  if o.screen and o.screen.w == 1417 and o.screen.h == 874 then o.screen.h = 1100 end
  local NS = Scenes.boot(pc, o, function(S) S.player.level = 55 end)
  if not o.win and type(NS.settings) == "function" then NS.settings().candleWin = { w = 1100, h = 880 } end
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Window.openZone("m1422")
  local env = NS.env()
  local t = {}
  for _, it in ipairs(NS.Window.view.items or {}) do
    local r = it.row
    if r and (r.id == 5096 or r.id == 5098 or r.id == 838 or r.id == 5093 or r.id == 5228) then
      t[#t + 1] = r.id .. " " .. tostring(r.chain and r.chain.text or "no badge")
    end
  end
  local p = NS.Chains.pos(5096, env)
  o.note = "side " .. tostring(env.side) .. ", level " .. tostring(env.level) .. "; rows: " .. table.concat(t, ", ")
    .. "; Chains.pos(5096) " .. tostring(p and (p.index .. "/" .. p.count))
end)

Scenes.add("sheet-notingame", "the quest page of \"Conqueror's Spaulders\" (marked not in the game yet): the line under the level says so, with the reason", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.open(8544)
  o.note = sheetNote(NS, "mark " .. tostring(NS.Model.notInGame(8544)) .. ", hidden from the lists " .. tostring(NS.Model.notInGameHidden(8544, NS.env())))
end)

local function searchScene(pc, o, text, after, before)
  local NS = Scenes.boot(pc, o)
  if before then before(NS) end     -- something of the character set before the view is first painted
  local K, SV = NS.Skin, NS.SearchView
  local W, H = 640, 520
  local box = CreateFrame("Frame", "KoboldsCandleSearchScene", UIParent)
  box:SetSize(W, H)
  box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  box:SetClipsChildren(true)
  K.edge(box, K.C.edge)
  local f = SV.def.build(box)
  f:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
  SV.def.layout(f, W, H)
  SV.def.onShow()
  NS.Window.state:setFind(text)
  SV.def.paint(f, { find = true }, NS.env())
  pc.client.tick(1)
  if after then after(NS, SV) end
  o.window = box
  local v = SV.view
  local heads = {}
  for _, l in ipairs(v.lines) do if l.kind == "head" then heads[#heads + 1] = l.text .. " " .. l.right end end
  o.note = tostring(v.status) .. "; " .. (#heads > 0 and table.concat(heads, ", ") or tostring(v.lines[1] and v.lines[1].text))
    .. "; " .. #v.lines .. " lines, " .. tostring(v.drawn) .. " drawn"
  return NS
end
local function lineOf(SV, kind, test)
  for _, l in ipairs(SV.view.lines) do if l.kind == kind and (not test or test(l)) then return l end end
end

Scenes.add("search-groups", "the Search view for \"gnomeregan\": a text that hits all four groups, Quests, People, Items, Zones, each with its count", function(pc, o)
  searchScene(pc, o, "gnomeregan")
end)

Scenes.add("search-notingame", "the Search view for \"conqueror's\": quests that are not in the game yet are still found, greyed, each with the label on its right", function(pc, o)
  local NS = searchScene(pc, o, "conqueror's")
  local n, lab = 0, 0
  for _, l in ipairs(NS.SearchView.view.lines) do
    if l.kind == "quest" then n = n + 1 if l.notInGame then lab = lab + 1 end end
  end
  o.note = o.note .. "; " .. lab .. " of " .. n .. " quest lines labelled"
end)

Scenes.add("search-many", "the Search view for \"scarlet\": groups of more than 8, each with Show all N", function(pc, o)
  searchScene(pc, o, "scarlet")
end)

Scenes.add("search-group-open", "the Search view for \"scarlet\" with the Zones and Items groups shown and the People group unfolded by Show all", function(pc, o)
  searchScene(pc, o, "scarlet", function(NS, SV)
    SV.activate(lineOf(SV, "more", function(l) return l.group == "people" end), "LeftButton")
    local h = lineOf(SV, "head", function(l) return l.group == "people" end)
    SV.scrollTo(h and h.y or 0)
  end)
end)

Scenes.add("search-person", "the Search view for \"thrall\": Thrall unfolded with the quests he gives and takes, each a click away", function(pc, o)
  searchScene(pc, o, "thrall", function(NS, SV)
    local p = lineOf(SV, "person", function(l) return l.count > 0 end)
    if p then SV.activate(p, "RightButton") end
    local h = lineOf(SV, "head", function(l) return l.group == "people" end)
    SV.scrollTo(h and h.y or 0)
  end)
end)

Scenes.add("search-nothing", "the Search view when nothing matches: what was searched and a hint to type fewer letters", function(pc, o)
  searchScene(pc, o, "zqxjvw")
end)

-- M1-038: the search over every creature, item, quest and zone, with the Items and World parts loaded as Candle
-- carries them since M1-033 (kdb.lua loads only the core, Quests and Maps). "scarlet" finds armour and weapons no
-- quest uses, each in its quality's colour, and creatures no quest names.
Scenes.add("search-wide", "the Search view over every creature, item, quest and zone (M1-038) for \"scarlet\": Quests, Creatures and people, Items in their quality colours (most used by no quest), Zones", function(pc, o)
  local kdb = pc.kdb or pc.client.kdb
  local function part(name)
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  local NS = searchScene(pc, o, "scarlet", function(NS0, SV)
    -- the Items group first on screen: the people folded to their first 8, the view scrolled to the items' head
    local h = lineOf(SV, "head", function(l) return l.group == "people" end)
    SV.scrollTo(h and h.y or 0)
  end, function()
    kdb.load(true)
    part("KoboldDB_Items")
    part("KoboldDB_World")
  end)
  local c = NS.SearchView.indexCounts(NS.env().side)
  o.note = o.note .. string.format("; index %d quests, %d creatures and people, %d items, %d zones; left out: %d test and"
    .. " leftover names, %d by the Compendium's list", c.quests, c.creatures, c.items, c.zones, c.junk or 0, c.hidden or 0)
end)

-- ---- MARKS2 (2026-11-19, notes/worldmarks.md 11): places that say what they are --------------------------------------
-- A level 9 Undead in Tirisfal Glades, five quests in progress and tracked, each with another kind of place: Rattling
-- the Rattlecages (3901, kill; handed in at Deathknell, away from Brill, so its grey "?" stands alone), Fields of Grief (365, use or open: the pumpkin patches), The Scarlet Crusade
-- (381, loot), The Chill of Death (375, loot, and talk: the vendor who sells the item), A Putrid Task (404, loot);
-- one ready to hand in (427, its yellow "?" at Brill beside the grey ones). Tracked through Game.track (Candle's own set on the
-- stand-in client).
local BADGE_LOG = { { header = true, title = "Tirisfal Glades" }, { id = 3901, title = "Rattling the Rattlecages", level = 3 },
  { id = 365, title = "Fields of Grief", level = 7 }, { id = 381, title = "The Scarlet Crusade", level = 4 },
  { id = 375, title = "The Chill of Death", level = 8 }, { id = 404, title = "A Putrid Task", level = 6 },
  { id = 427, title = "At War With The Scarlet Crusade", level = 8, complete = true } }
local function badgeChar(S)
  S.player.level = 9
  S.map, S.zoneText, S.subZoneText = 1420, "Tirisfal Glades", "Brill"
  S.pos = { 0.55, 0.62 }
  S.log = BADGE_LOG
  S.quests[404] = { title = "A Putrid Task", level = 6, objectives = {
    { text = "3/7 Putrid Claw", type = "item", numRequired = 7, numFulfilled = 3, finished = false } } }
end
local function trackBadges(NS) for _, id in ipairs({ 3901, 365, 381, 375, 404 }) do NS.Game.track(id, true) end end
local function placesNote(NS)
  local v = NS.Window.view
  local per, kinds = {}, {}
  for _, p in ipairs(v.places or {}) do
    per[p.quest] = (per[p.quest] or 0) + 1
    kinds[p.kind] = (kinds[p.kind] or 0) + 1
  end
  local parts, ks = {}, {}
  for q, n in pairs(per) do parts[#parts + 1] = q .. " x" .. n end
  for k, n in pairs(kinds) do ks[#ks + 1] = k .. " " .. n end
  table.sort(parts)
  table.sort(ks)
  return tostring(NS.Window.state.zone) .. ": " .. #(v.markers or {}) .. " marks; places " .. table.concat(parts, ", ")
    .. "; kinds " .. table.concat(ks, ", ") .. "; key " .. table.concat(v.key or {}, ",")
end

Scenes.add("candle-badges", "the window in Tirisfal Glades: five tracked quests in progress, each place a badge in its quest's colour with a sign (kill, loot, use, talk), grey \"?\" turn-ins, one yellow \"?\" ready, the kinds in the key", function(pc, o)
  local NS = Scenes.boot(pc, o, badgeChar)
  trackBadges(NS)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  o.note = placesNote(NS)
end)

-- The same with the "Quests you can take" layer off (so the turn-in people's marks stand alone: the grey "?" of the
-- quests in progress beside the yellow one of the ready quest) and one quest under the mouse (State.lua's hover,
-- another work item's: set here as the state's field and painted through the window's hover scope): its places and
-- its turn-in ringed in gold
Scenes.add("candle-badges-hover", "the same window, quests to take switched off: grey and yellow \"?\" turn-ins alone; The Scarlet Crusade (381) under the mouse: its places and its turn-in ringed", function(pc, o)
  Scenes.by["candle-badges"].fn(pc, o)
  local NS = KoboldsCandleNS
  NS.WorldMap.set("take", false)
  NS.Window.state.hover = 381
  NS.Window.paintHover()
  local h = NS.Window.view.hovered or {}
  o.note = placesNote(NS) .. "; hovered " .. tostring(h.quest) .. ": " .. tostring(h.places) .. " places, " .. tostring(h.marks) .. " marks"
end)

-- A dead character: the body marked on the map (C_DeathInfo.GetCorpseMapPosition and UnitIsDeadOrGhost answered by
-- the scene: neither is seen on Forever)
Scenes.add("candle-corpse", "the window in Tirisfal Glades, the character dead: the body marked on the map, above the marks, under the character", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    badgeChar(S)
    S.pos = { 0.62, 0.55 }                       -- the ghost on its way back from the graveyard
  end)
  trackBadges(NS)
  rawset(_G, "UnitIsDeadOrGhost", function(u) return u == "player" end)
  rawset(_G, "C_DeathInfo", { GetCorpseMapPosition = function(map)
    if map ~= 1420 then return nil end
    return { x = 0.48, y = 0.44, GetXY = function(self) return self.x, self.y end }
  end })
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local c = NS.Window.view.corpse or {}
  o.note = "body " .. (c.shown and ("drawn at " .. tostring(c.x) .. ", " .. tostring(c.y) .. " (" .. tostring(c.how) .. ")") or "not drawn")
    .. "; " .. NS.Window.corpseDebug()
end)

-- ==== PEOPLE (wave B, 2026-11-20, notes/people.md): people and places on Candle's map (People.lua) ==================
-- The layer host (NS.Window.mapLayer, builder MAPWIN's) is not in this tree: tests/lua/people_host.lua stands in for it
-- (holders over the window's marks canvas, the contract's ctx). The group, the flight nodes, the POIs and the
-- graveyards are answered by the scene (none of these calls is seen on Forever; the POI and graveyard names and
-- places are made up); the class colours and every party, flight and POI atlas are absent, so the pictures show
-- Candle's own dots (what a client without them gets). The Ruins of Lordaeron entrance is the shipped data's. In
-- Undercity, as tests/py/test_picture.py wants every candle-* scene but the named Tirisfal ones.
local PEOPLE_HOST = nil
local UC_MAP = 1458
local function peopleScene(pc, o, dead)
  local NS = Scenes.boot(pc, o)
  local vec = function(x, y) return { x = x, y = y, GetXY = function(self) return self.x, self.y end } end
  local members = {
    party1 = { name = "Arwen", class = "Mage", token = "MAGE", level = 35, x = 0.58, y = 0.30 },
    party2 = { name = "Borin", class = "Priest", token = "PRIEST", level = 36, x = 0.47, y = 0.62 },
    party3 = { name = "Cyrla", class = "Rogue", token = "ROGUE", level = 37, x = 0.75, y = 0.52 },
  }
  rawset(_G, "GetNumGroupMembers", function() return 4 end)
  rawset(_G, "IsInRaid", function() return false end)
  local UN, UC, UL = _G.UnitName, _G.UnitClass, _G.UnitLevel
  rawset(_G, "UnitName", function(u) local m = members[u] if m then return m.name end return UN(u) end)
  rawset(_G, "UnitClass", function(u) local m = members[u] if m then return m.class, m.token end return UC(u) end)
  rawset(_G, "UnitLevel", function(u) local m = members[u] if m then return m.level end return UL(u) end)
  rawset(_G, "UnitExists", function(u) return members[u] ~= nil or u == "player" end)
  rawset(_G, "UnitIsUnit", function(a, b) return a == b end)
  local GP = C_Map.GetPlayerMapPosition
  C_Map.GetPlayerMapPosition = function(map, u)
    local m = members[u]
    if m then return map == UC_MAP and vec(m.x, m.y) or nil end
    return GP(map, u)
  end
  -- flight masters: one learned (from the client), one recorded and not learned
  pc.client.state.taxi[UC_MAP] = { { nodeID = 11, name = "Undercity, Tirisfal", faction = 1, position = { x = 0.633, y = 0.485 } } }
  local db = KoboldsCandleDB
  db.collect.taxi[11] = "Undercity, Tirisfal;1458;63.3;48.5"
  db.collect.taxi[900] = "Stand-in node;1458;30.0;30.0"
  -- a character of the same side learned it, so its side is known (review M4) and it shows as "not learned" here
  db.chars = db.chars or {}
  db.chars["Alt-Stand In"] = { side = "H", taxi = { [900] = true } }
  local key = NS.charKey()
  db.chars[key] = db.chars[key] or {}
  db.chars[key].taxi = { [11] = true }
  -- places from the client's area POIs (no picture of their own here), the dungeon entrance from the data
  rawset(_G, "C_AreaPoiInfo", {
    GetAreaPOIForMap = function(map) return map == UC_MAP and { 1, 2 } or {} end,
    GetAreaPOIInfo = function(map, id)
      if id == 1 then return { areaPoiID = 1, name = "Trade Quarter", description = "Stand-in", position = vec(0.66, 0.42), textureIndex = 6 } end
      if id == 2 then return { areaPoiID = 2, name = "Royal Quarter", position = vec(0.52, 0.80), textureIndex = 6 } end
    end })
  if dead then
    rawset(_G, "UnitIsDeadOrGhost", function(u) return u == "player" end)
    rawset(_G, "C_DeathInfo", {
      GetCorpseMapPosition = function(map) if map ~= UC_MAP then return nil end return vec(0.40, 0.45) end,
      GetGraveyardsForMap = function(map)
        if map ~= UC_MAP then return {} end
        return { { name = "Stand-in graveyard", position = vec(0.70, 0.22), textureIndex = 4 } }
      end })
  end
  PEOPLE_HOST = PEOPLE_HOST or dofile(here .. "people_host.lua")
  PEOPLE_HOST.install(NS)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  PEOPLE_HOST.placeAll(NS)
  local P, parts = NS.People, {}
  for _, l in ipairs(P.LAYERS) do
    local v = P.view[l.key] or { n = 0 }
    parts[#parts + 1] = l.key .. " " .. tostring(v.n)
  end
  local c = NS.Window.view.corpse or {}
  o.note = "drawn: " .. table.concat(parts, ", ") .. "; hover " .. P.probe.mouse
    .. (dead and ("; body " .. (c.shown and "drawn" or "not drawn")) or "")
  return NS
end
Scenes.add("candle-people", "the window in Undercity in a party of four: members as class coloured dots, flight masters (one learned, one not), places and the Ruins of Lordaeron entrance", function(pc, o)
  peopleScene(pc, o, false)
end)
Scenes.add("candle-people-dead", "the same party, the character dead: the spirit healers and the body as well", function(pc, o)
  peopleScene(pc, o, true)
end)

-- The same badges on the game's map (stand-in): the five tracked quests' places, sized by scale (notes/worldmarks.md 10)
Scenes.add("world-badges", "the game's map window (stand-in) with the badges of five tracked quests and the grey and yellow \"?\"", function(pc, o)
  local NS = gameMap(pc, o)
  pc.client.state.log = BADGE_LOG
  pc.client.fire("QUEST_LOG_UPDATE")
  pc.client.tick(0.5)
  trackBadges(NS)
  pc.client.tick(0.5)
  NS.WorldMarks.refresh("asked")
  local v = NS.WorldMarks.view
  local kinds = {}
  for _, p in ipairs(v.spots) do kinds[p.kind] = (kinds[p.kind] or 0) + 1 end
  local ks = {}
  for k, n in pairs(kinds) do ks[#ks + 1] = k .. " " .. n end
  table.sort(ks)
  o.note = tostring(v.zone) .. ": " .. #v.givers .. " giver marks, " .. #v.spots .. " badges (" .. table.concat(ks, ", ") .. ")"
end)

-- ==== LIST2 (2026-11-19, notes/own-window-plan.md 4.2b; notes/view.md 11): the list read like a quest log ===========
-- The owner looked at Thousand Needles (eight held, four ready); the picture tests want every candle-* scene in
-- Undercity, so the same shape is set there: the default character (level 36, Magic Quarter) holds six Undercity
-- quests: three ready to hand in at two people (Owen Thadd: two books; Master Apothecary Faranell: Going, Going,
-- Guano!), three in progress (To Steal From Thieves: two heads left; Source of Power: one count; Thundering Hearts:
-- the game gives no lines, so the data's words). To Steal From Thieves and Source of Power are tracked through
-- Game.track. The objective lines are the stand-in client's (made-up counts). The screen is 1100 high and the window
-- 880, so "You can take" shows two areas under the log. Marks.colourOf is MARKS2's: when this tree has none, a
-- stand-in gives the two tracked quests a colour each (said in the note).
local UC_LOG = {
  { header = true, title = "Undercity" },
  { id = 79535, title = "Basilisks: Should Petrification be Feared?", level = 35, complete = true },
  { id = 79948, title = "Defensive Magics 101", level = 35, complete = true },
  { id = 1109, title = "Going, Going, Guano!", level = 33, complete = true },
  { id = 1164, title = "To Steal From Thieves", level = 36 },
  { id = 96988, title = "Source of Power", level = 33 },
  { id = 97985, title = "Thundering Hearts", level = 33 },
}
Scenes.add("candle-log", "the window: six quests held in Undercity, the ready ones under who takes them, what is left of the others, You can take by area", function(pc, o)
  -- a taller screen than the default (1417 x 874) unless one was given, and the window 880 high (its saved size,
  -- settings.candleWin), so the log and two areas of "You can take" show without scrolling
  if o.screen and o.screen.w == 1417 and o.screen.h == 874 then o.screen.h = 1100 end
  local NS = Scenes.boot(pc, o, function(S)
    S.log = UC_LOG
    S.quests[1164] = { title = "To Steal From Thieves", level = 36, objectives = {
      { text = "Kenata's Head: 1/1", type = "item", finished = true, numFulfilled = 1, numRequired = 1 },
      { text = "Marcel's Head: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 },
      { text = "Fardel's Head: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 } } }
    S.quests[96988] = { title = "Source of Power", level = 33, objectives = {
      { text = "Cracked Sentry Core: 2/5", type = "item", finished = false, numFulfilled = 2, numRequired = 5 } } }
  end)
  if not o.win and type(NS.settings) == "function" then NS.settings().candleWin = { w = 1100, h = 880 } end
  C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
  NS.Game.track(1164, true)
  NS.Game.track(96988, true)
  NS.Game.changed()
  local standIn = false
  if type(NS.Marks) == "table" and type(NS.Marks.colourOf) ~= "function" then
    standIn = true
    local C = { [1164] = { 0.35, 0.68, 1 }, [96988] = { 0.95, 0.55, 0.22 } }
    NS.Marks.colourOf = function(id) return C[id] end
  end
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local v = NS.Window.view
  local g, lines = {}, {}
  for _, it in ipairs(v.items or {}) do
    if it.kind == "group" and it.sub then g[#g + 1] = it.name .. " " .. tostring(it.n) end
  end
  for _, d in ipairs(v.rows or {}) do
    if d.id == 1164 or d.id == 96988 or d.id == 97985 then lines[#lines + 1] = tostring(d.line) end
  end
  o.note = tostring(NS.Window.state.zone) .. "; headers " .. table.concat(g, ", ") .. "; " .. table.concat(lines, " | ")
    .. (standIn and "; strip colours from a stand-in Marks.colourOf" or "")
end)

-- ==== LIST3 (wave C, 2026-11-21; notes/view.md 12): the zone list as a quest log reads ================================
-- The default character (level 36 in Undercity, Magic Quarter) with the six Undercity quests of candle-log held; the
-- list at each row size, with Goals, and with a stand-in of FILTERS' bar (the real one is another builder's).
local function listScene(pc, o, size, after)
  if o.screen and o.screen.w == 1417 and o.screen.h == 874 then o.screen.h = 1100 end
  local NS = Scenes.boot(pc, o, function(S)
    S.log = UC_LOG
    S.quests[1164] = { title = "To Steal From Thieves", level = 36, objectives = {
      { text = "Kenata's Head: 1/1", type = "item", finished = true, numFulfilled = 1, numRequired = 1 },
      { text = "Marcel's Head: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 },
      { text = "Fardel's Head: 0/1", type = "item", finished = false, numFulfilled = 0, numRequired = 1 } } }
    S.quests[96988] = { title = "Source of Power", level = 33, objectives = {
      { text = "Cracked Sentry Core: 2/5", type = "item", finished = false, numFulfilled = 2, numRequired = 5 } } }
  end)
  if not o.win and type(NS.settings) == "function" then NS.settings().candleWin = { w = 1100, h = 880 } end
  C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
  -- the game's grey answer for every quest of the data (the stand-in knows only its own quests): 9 levels below, the
  -- made-up grey range the tests use, so "Low level" shows (folded)
  C_QuestLog.IsQuestTrivial = function(id)
    local q = NS.DB.quest(id, "H")
    return q ~= nil and type(q.level) == "number" and q.level > 0 and q.level + 9 < 36
  end
  NS.Game.track(1164, true)
  NS.Game.changed()
  if NS.View then NS.View.reset() end
  NS.Panel.setRowSize(size)
  if after then after(NS) end
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local v = NS.Window.view
  local firstTake
  local inTake = false
  for _, it in ipairs(v.items or {}) do
    if it.kind == "head" then inTake = it.key == "take" end
    if inTake and it.kind == "row" and not firstTake then firstTake = it.row end
  end
  local d1 = (v.rows or {})[1]
  local fit
  for _, d in ipairs(v.rows or {}) do
    if firstTake and d.id == firstTake.id and d.fit then
      fit = string.format("; its name %s of room %s (cap %s, second half %s)", tostring(d.fit.name and math.floor(d.fit.name)),
        tostring(d.fit.room), tostring(d.fit.cap), tostring(d.fit.half and math.floor(d.fit.half)))
    end
  end
  o.note = (fit or "") .. "rows " .. size .. "; " .. #(v.rows or {}) .. " drawn; first to take " .. tostring(firstTake and firstTake.name) .. " (level "
    .. tostring(firstTake and firstTake.level) .. "); first row \"" .. tostring(d1 and d1.name) .. "\" / \"" .. tostring(d1 and (d1.half or d1.line)) .. "\""
  return NS
end

Scenes.add("list-normal", "the zone list at the normal row size (one line: name, what matters, level, XP) for a level 36 character in Undercity", function(pc, o)
  listScene(pc, o, "normal")
end)

Scenes.add("list-compact", "the zone list at the compact row size, Undercity at level 36", function(pc, o)
  listScene(pc, o, "compact")
end)

Scenes.add("list-roomy", "the zone list at the roomy row size (the two-line card), Undercity at level 36", function(pc, o)
  listScene(pc, o, "roomy")
end)

-- P2-043-D1 (the owner, 2026-11-24: "Yellow once you have it: a grey quest in your log gets a yellow !, and a yellow ?
-- when ready to hand in; grey icons are left only on low level quests you have not taken"). A level 36 character in
-- Undercity holding two level 20 quests (grey: more than 9 levels below, the tests' made-up grey range), one not
-- finished and one ready, beside two quests of their own level. To look at: the two level 20 rows have a grey NAME
-- and a yellow "!" / "?"; under "Low level" (unfolded here) the quests not taken keep a grey "!".
Scenes.add("list-low-level-held", "the zone list, level 36 in Undercity: two low level (grey) quests in the log, one not finished (yellow !, grey name) and one ready (yellow ?, grey name); low level quests not taken keep a grey !", function(pc, o)
  if o.screen and o.screen.w == 1417 and o.screen.h == 874 then o.screen.h = 1100 end
  local NS = Scenes.boot(pc, o, function(S)
    S.log = {
      { header = true, title = "Undercity" },
      { id = 78124, title = "Nar'thalas Almanac", level = 20 },
      { id = 78127, title = "The Dalaran Digest", level = 20, complete = true },
      { id = 1164, title = "To Steal From Thieves", level = 36 },
      { id = 1109, title = "Going, Going, Guano!", level = 33, complete = true },
    }
    S.quests[78124] = { title = "Nar'thalas Almanac", level = 20 }
    S.quests[78127] = { title = "The Dalaran Digest", level = 20 }
  end)
  if not o.win and type(NS.settings) == "function" then NS.settings().candleWin = { w = 1100, h = 880 } end
  C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
  C_QuestLog.IsQuestTrivial = function(id)
    local q = NS.DB.quest(id, "H")
    return q ~= nil and type(q.level) == "number" and q.level > 0 and q.level + 9 < 36
  end
  NS.Game.changed()
  if NS.View then NS.View.reset() end
  NS.Panel.setRowSize("normal")
  pc.client.slash("look")
  o.window = NS.Window.frame()
  local W = NS.Window
  -- unfold every folded heading that holds low level quests, so the not-taken ones show too
  for _, it in ipairs(W.view.items or {}) do
    if it.kind == "head" and it.folded and W.state and type(W.state.folded) == "table" then W.state.folded[it.key] = false end
  end
  W.paint()
  local P = W.panel()
  local said = {}
  local greyTake, greyHeld = 0, 0
  for i, d in ipairs(P and P.view.rows or {}) do
    if d.colour == "grey" and (d.mark == "progress" or d.mark == "turnin") then
      said[#said + 1] = tostring(d.name) .. ": " .. (d.mark == "turnin" and "?" or "!") .. " " .. tostring(d.icon) .. ", name " .. tostring(d.colour)
      if d.icon == "grey" then greyHeld = greyHeld + 1 end
    elseif d.colour == "grey" and d.mark == "take" and d.icon == "grey" then
      greyTake = greyTake + 1
    end
  end
  o.note = "held low level rows: " .. table.concat(said, " | ") .. "; held rows with a grey icon " .. greyHeld
    .. "; not-taken low level rows painted with a grey ! " .. greyTake .. "; " .. #(P and P.view.rows or {}) .. " rows drawn"
end)

Scenes.add("list-goals", "the zone list with a Goals section at the top: a goal here and one in Tirisfal Glades", function(pc, o)
  local NS = listScene(pc, o, "normal", function(NS)
    NS.Goals.add(1164)          -- To Steal From Thieves: in the log here
    NS.Goals.add(356)           -- Rear Guard Patrol (Tirisfal Glades): another zone
  end)
  local goals = {}
  for _, it in ipairs(NS.Window.view.items or {}) do
    if it.kind == "row" and it.goal then goals[#goals + 1] = tostring(it.row.name) .. ": " .. tostring(NS.Panel.halfOf(it.row, it.base)) end
  end
  o.note = o.note .. "; goals " .. table.concat(goals, " | ")
end)

-- a stand-in of FILTERS' bar: one chip per key, a set spec (level 30 to 37) passed to the panel the way the bar does
Scenes.add("list-filter", "the zone list with a stand-in filter bar (kind, state, level 30 to 37, only chains) and the rows it keeps", function(pc, o)
  local NS = listScene(pc, o, "normal", function(NS)
    local K = NS.Skin
    NS.Filters = { create = function(parent, opts)
      local f = CreateFrame("Frame", nil, parent)
      local chips, words = {}, { "Kind", "State", "Level 30 to 37", "Only chains" }
      local bar = { frame = f, opts = opts }
      for i, w in ipairs(words) do
        local c = K.chip(f, w, function() end)
        if i == 1 then K.place(c, "TOPLEFT", f, "TOPLEFT", 0, 0) else K.place(c, "LEFT", chips[i - 1], "RIGHT", 6, 0) end
        if i == 3 then K.setOn(c, true) end
        chips[i] = c
      end
      bar.Layout = function(w) f:SetSize(w, 24) return 24 end
      bar.spec = function() return { filters = { level = { min = 30, max = 37 } } } end
      bar.set = function() end
      bar.summary = function() return "Level 30 to 37" end
      NS.FilterStandIn = bar
      return bar
    end }
  end)
  local bar = NS.FilterStandIn
  if bar then bar.opts.onChange(bar.spec()) end     -- the bar's change: the window repaints through its state
  o.note = o.note .. "; filter " .. tostring(NS.Window.panel().view.head.spec)
end)

-- CHAIN2 (2026-11-19, notes/window.md 13): a quest that is one of forty alternative first steps of a chain (the
-- owner's screenshot: Necromancy 101, one of the Undercity library quests whose second step is Research Access),
-- More details on. The alternatives are a heading and one item per quest, the open one first, folded at eight.
local ONEOF = 84402
local function oneOf(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setMore(true)
  NS.Window.open(ONEOF)
  return NS
end
local function oneOfNote(NS)
  local v = NS.Window.panel().view
  local shown, lists = 0, {}
  for _, it in ipairs(v.qitems or {}) do shown = shown + 1; lists[it.list] = (lists[it.list] or 0) + 1 end
  local f = (v.qfolds or {})[1]
  return "quest " .. ONEOF .. "; " .. shown .. " items drawn in " .. tostring(#(v.qfolds or {})) .. " folds; first fold \""
    .. tostring(f and f.text) .. "\"; first item " .. tostring(v.qitems and v.qitems[1] and v.qitems[1].text)
    .. " (" .. tostring(v.qitems and v.qitems[1] and v.qitems[1].from) .. ")"
end

Scenes.add("candle-oneof", "a quest that is one of forty alternatives, More details on: the chain's step as a heading and one item per quest, folded at eight; the box scrolled to the chain", function(pc, o)
  local NS = oneOf(pc, o)
  local items = NS.Window.panel().view.qitems or {}
  local at = items[1] and items[1].y or 0
  NS.Window.state:scrollBox(-1, math.max(0, at - 80))
  o.note = oneOfNote(NS) .. "; scrolled to " .. tostring(NS.Window.state.boxOff)
end)

Scenes.add("candle-oneof-all", "the same quest with the forty alternatives unfolded (Show all 40) and the box scrolled to the items", function(pc, o)
  local NS = oneOf(pc, o)
  local P = NS.Window.panel()
  local f = (P.view.qfolds or {})[1]
  if f and type(f.button) == "table" and type(f.button.GetScript) == "function" and f.button:GetScript("OnClick") then
    f.button:GetScript("OnClick")(f.button, "LeftButton")
  else
    P.painter:toggleList(f and f.list)
  end
  local items = P.view.qitems or {}
  local at = items[9] and items[9].y or 0
  NS.Window.state:scrollBox(-1, math.max(0, at - 60))
  -- the mouse on one item: its highlight (the item's own texture, as its OnEnter lights it; the tooltip is left out:
  -- the stand-in's GameTooltip is not placed in a picture)
  local hov = (P.view.qitems or {})[14]
  if hov and type(hov.hl) == "table" then hov.hl:Show() end
  o.note = oneOfNote(NS) .. "; scrolled to " .. tostring(NS.Window.state.boxOff) .. "; mouse on " .. tostring(hov and hov.text)
end)

-- ---- TABLE (wave C, 2026-11-21; notes/tableview.md): All quests, every quest in one table ---------------------------
-- The window's shell (SHELL's top bar and view host) is not in this copy: tests/lua/table_shell.lua stands in for it
-- (a bar, the body, a status line; NS.Window.view / openQuest / popup). The table is judged to its end before the
-- picture (the game judges a slice a frame). The filter bar of table-filters is a stand-in of FILTERS' component.
local function tableScene(pc, o, before)
  local NS = Scenes.boot(pc, o)
  if before then before(NS) end
  local shell = dofile(here .. "table_shell.lua")(NS, { w = 1100, h = 660 })
  NS.TableView.registered = false   -- registered with the real shell at load since the merge: again with the stand-in
  NS.TableView.register()
  local f = shell.show("all")
  local v = NS.TableView.instances[f]
  v:finish()
  o.window = shell.window
  return NS, shell, v
end
local function tableNote(v, extra)
  local heads = {}
  for _, h in ipairs(v.view.heads or {}) do heads[#heads + 1] = h.title .. (h.mark and ("[" .. (h.sorted and "sorted" or "") .. "]") or "") end
  return tostring(v.view.count) .. "; columns " .. table.concat(heads, ", ") .. "; rows " .. #(v.view.rows or {})
    .. " of " .. tostring(v.view.total) .. ", pool " .. #v.rowPool .. (extra and ("; " .. extra) or "")
end

Scenes.add("table-default", "All quests on an 1100 wide window (stand-in shell): the default ten columns, by level, every quest judged", function(pc, o)
  local _, _, v = tableScene(pc, o)
  o.note = tableNote(v)
end)

Scenes.add("table-level-desc", "All quests sorted by level, highest first (the Level title clicked twice): the down mark on its title", function(pc, o)
  local _, _, v = tableScene(pc, o)
  v:headPressed("level")
  v:headPressed("level")
  o.note = tableNote(v)
end)

-- a stand-in of FILTERS' bar: four chips and its summary; the spec it gives is Query's own
local function standInFilters(NS)
  local K, C = NS.Skin, NS.Skin.C
  NS.Filters = { create = function(parent, opts)
    local fr = CreateFrame("Frame", nil, parent)
    K.rect(fr, C.bar, "BACKGROUND"):SetAllPoints(fr)
    local prev
    for _, label in ipairs({ "Level 30 to 40", "Can take", "Zone: any", "Kind: any", "More filters" }) do
      local chip = K.chip(fr, label, function() end)
      if prev then K.place(chip, "LEFT", K.state[prev].fs, "RIGHT", 18, 0)
      else K.place(chip, "LEFT", fr, "LEFT", 10, 0) end
      if label ~= "Zone: any" and label ~= "Kind: any" and label ~= "More filters" then K.setOn(chip, true) end
      prev = chip
    end
    local spec = { filters = { level = { 30, 40 }, state = { "open" } } }
    return { frame = fr, Layout = function() return 36 end, spec = function() return spec end,
      set = function() end, summary = function() return NS.Query.describe(spec) end }
  end }
end

Scenes.add("table-filters", "All quests under a stand-in filter bar (level 30 to 40, can take), a row clicked: selected, its quest box beside the table", function(pc, o)
  local _, shell, v = tableScene(pc, o, standInFilters)
  local p = v.rowPool[3]
  if p and p.b and type(p.b.GetScript) == "function" and p.b:GetScript("OnClick") then p.b:GetScript("OnClick")(p.b, "LeftButton") end
  o.note = tableNote(v, "selected " .. tostring(v.sel) .. ", quest box " .. tostring(shell.panel and shell.panel.view.open))
end)

-- M1-056 fix round: the Chain column says the quest page's numbers (Chains.pos). The table filtered to Scarlet
-- Diversions' chain GROUP (the "chain" filter keeps the group: everything that touches), the Chain column on and
-- sorted: 5096 is 1 of 8, the key line's steps 2 to 8 of 8, the lead-ins (5093 to 5095) none, the cauldron line its own.
Scenes.add("table-chain-scarlet", "All quests filtered to Scarlet Diversions' chain group with the Chain column, sorted by it (Z first): 5096 says 1 of 8, as its quest page (M1-056 fix round)", function(pc, o)
  local _, _, v = tableScene(pc, o, function(NS)
    local K, C = NS.Skin, NS.Skin.C
    local g = NS.Chains.of(5096, NS.env().side)
    local spec = { filters = { chain = g and g.key or "none" } }
    NS.Filters = { create = function(parent)
      local fr = CreateFrame("Frame", nil, parent)
      K.rect(fr, C.bar, "BACKGROUND"):SetAllPoints(fr)
      return { frame = fr, Layout = function() return 36 end, spec = function() return spec end,
        set = function() end, summary = function() return NS.Query.describe(spec) end }
    end }
  end)
  v:toggleColumn("chain")
  v:setSort("chain", true)       -- by chain name, Z first: the Scholomance key line at the top, its steps 8 to 1
  v:finish()
  local NS = KoboldsCandleNS
  local env, col = NS.env(), NS.Query.column("chain")
  local t = {}
  for _, id in ipairs({ 5093, 5096, 5511, 5228 }) do
    local q = NS.DB.quest(id, env.side)
    t[#t + 1] = id .. " " .. tostring(q and col.cell(NS.Query.row(q, env)))
  end
  o.note = tableNote(v, "Chain cells: " .. table.concat(t, ", "))
end)

Scenes.add("table-picker", "All quests with the column picker open (through the shell's popup contract): a tick per column shown, Zone added", function(pc, o)
  local _, shell, v = tableScene(pc, o)
  v:toggleColumn("zone")
  v:pickerShow(true)
  o.note = tableNote(v, "picker via " .. tostring(v.view.pickerVia) .. ", " .. #(v.view.picker or {}) .. " lines")
end)

-- ---- MINI (wave B, 2026-11-20; notes/minimarks.md): Candle's marks around the game's minimap ---------------------
-- The scene plays the game: a stand-in of the game's Minimap (198 x 198 like the probe's answer; drawn as a square of
-- land with a ring of its round edge, since the picture cannot clip to a circle; a small square marks the character,
-- which the game draws itself), zoom 0 outdoors, north up. A level 8 Undead near Brill in Tirisfal Glades with three
-- tracked quests, as world-marks. The map's size in yards is a stand-in C_Map.GetMapWorldSize (made up), not a
-- Forever value. Candle draws only what lies inside the round edge.
local function miniScreen(pc, o, at)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 8
    S.map, S.pos, S.zoneText, S.subZoneText = 1420, at or { 0.575, 0.52 }, "Tirisfal Glades", "Brill"
    S.log = { { header = true, title = "Tirisfal Glades" }, { id = 365, title = "Fields of Grief", level = 7 },
      { id = 381, title = "The Scarlet Crusade", level = 4 }, { id = 404, title = "A Putrid Task", level = 6 } }
    S.quests[404] = { title = "A Putrid Task", level = 6, objectives = {
      { text = "3/7 Putrid Claw", type = "item", numRequired = 7, numFulfilled = 3, finished = false } } }
  end)
  for _, id in ipairs({ 365, 381, 404 }) do NS.Game.track(id, true) end
  C_Map.GetMapWorldSize = function(id) if id == 1420 then return 4518.75, 3012.5 end end
  local screen = CreateFrame("Frame", "KoboldsCandleMiniScene", UIParent)
  screen:SetSize(260, 330)
  screen:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -20)
  local back = screen:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints(screen)
  back:SetColorTexture(0.08, 0.07, 0.06, 1)
  local mm = CreateFrame("Frame", nil, screen)
  mm:SetSize(198, 198)
  mm:SetPoint("TOP", screen, "TOP", 0, -40)
  -- the scene's own words (not Candle's): what the stand-in is
  local function line(text, anchor, rel, y)
    local fs = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint(anchor, rel, anchor == "TOP" and "BOTTOM" or anchor, 0, y)
    fs:SetText(text)
    return fs
  end
  local t1 = screen:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  t1:SetPoint("TOP", screen, "TOP", 0, -8)
  t1:SetText("Minimap (stand-in)")
  local n = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  n:SetPoint("BOTTOM", mm, "TOP", 0, 2)
  n:SetText("N")
  local l1 = line("zoom 0, outdoors, north up", "TOP", mm, -8)
  local l2 = line("edge ~233 yards (an estimate)", "TOP", l1, -4)
  line("the game draws the arrow and the round edge", "TOP", l2, -4)
  local land = mm:CreateTexture(nil, "BACKGROUND")
  land:SetAllPoints(mm)
  land:SetColorTexture(0.30, 0.36, 0.22, 1)
  local you = mm:CreateTexture(nil, "OVERLAY")
  you:SetSize(8, 8)
  you:SetPoint("CENTER", mm, "CENTER", 0, 0)
  you:SetColorTexture(1, 0.9, 0.2, 1)
  -- the round edge, as eight short marks (the picture has no circle)
  for i = 0, 15 do
    local a = i * math.pi / 8
    local d = mm:CreateTexture(nil, "BORDER")
    d:SetSize(4, 4)
    d:SetPoint("CENTER", mm, "CENTER", math.cos(a) * 96, math.sin(a) * 96)
    d:SetColorTexture(0.75, 0.68, 0.5, 1)
  end
  rawset(mm, "GetZoom", function() return 0 end)
  rawset(mm, "GetZoomLevels", function() return 6 end)
  rawset(_G, "Minimap", mm)
  rawset(_G, "IsInInstance", function() return false, "none" end)
  rawset(_G, "IsIndoors", function() return false end)
  rawset(_G, "GetPlayerFacing", function() return 0 end)
  o.window = screen
  return NS
end
local function miniNote(NS)
  local v, s = NS.MiniMarks.view, NS.MiniMarks.stats()
  return tostring(v.zone) .. ": " .. s.givers .. " givers, " .. s.spots .. " places, rim " .. s.rim .. "; radius "
    .. string.format("%.0f", v.radius or 0) .. " yards; " .. tostring(v.why or "drawn")
end

Scenes.add("mini-marks", "the game's minimap (stand-in) with Candle's marks near Brill: givers, turn-ins and tracked quests' places", function(pc, o)
  local NS = miniScreen(pc, o)
  NS.MiniMarks.look("scene")
  o.note = miniNote(NS)
end)

-- The quest open in Candle's window, the character far from all its places: its nearest place held on the rim
Scenes.add("mini-rim", "the minimap far from the open quest's places: its nearest place held on the rim (Candle's window open)", function(pc, o)
  o.screen.w = 1800                                   -- room for Candle's window at the left and the minimap at the right
  local NS = miniScreen(pc, o, { 0.70, 0.30 })
  NS.Window.toggle(true)
  NS.Window.open(404)
  local wf = NS.Window.frame()
  wf:ClearAllPoints()
  wf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 8, -8)
  o.window = KoboldsCandleMiniScene
  NS.MiniMarks.look("scene")
  o.note = miniNote(NS) .. "; open quest " .. tostring(NS.MiniMarks.view.open)
end)

-- ---- FILTERS (wave C, 2026-11-21; notes/filters.md): the filter bar on a plain stand-in view ---------------------
-- A frame of the scene's own stands for the view that holds the bar (TABLE's or LIST's, not built here). Without
-- SHELL's NS.Window.popup (not in this copy) a menu is a plain child of that view, with its Close control.
local function filtersScreen(pc, o, w, spec)
  local NS = Scenes.boot(pc, o)
  local K = NS.Skin
  local screen = CreateFrame("Frame", "KoboldsCandleFiltersScene", UIParent)
  screen:SetSize(w + 24, 420)
  screen:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -40)
  local back = screen:CreateTexture(nil, "BACKGROUND")
  back:SetAllPoints(screen)
  back:SetColorTexture(K.C.panel[1], K.C.panel[2], K.C.panel[3], 1)
  local bar = NS.Filters.create(screen, { spec = spec })
  bar.frame:SetPoint("TOPLEFT", screen, "TOPLEFT", 12, -12)
  local h = bar.Layout(w)
  -- the summary under the bar, as a holder would show it (the scene's line, anchored to the bar)
  local sum = K.text(screen, "small", K.C.dim)
  sum:SetPoint("TOPLEFT", bar.frame, "BOTTOMLEFT", 0, -6)
  sum:SetWidth(w)
  sum:SetText(bar.summary())
  o.window = screen
  return NS, bar, h
end
local function filtersNote(bar, h)
  local v = bar.view
  local on = {}
  for _, c in ipairs(v.chips) do if c.on then on[#on + 1] = c.text end end
  local m = v.menu
  return "bar " .. tostring(v.w) .. " wide, " .. v.lines .. " lines, " .. tostring(h) .. " high; set: "
    .. (#on > 0 and table.concat(on, " | ") or "nothing") .. "; summary \"" .. bar.summary() .. "\""
    .. (m and ("; menu " .. m.key .. ": " .. m.shown .. " of " .. m.rows .. " lines") or "")
end

Scenes.add("filters-bar", "the filter bar with nothing set: level, labels, state, chain, zone chips on one line", function(pc, o)
  local _, bar, h = filtersScreen(pc, o, 620)
  o.note = filtersNote(bar, h)
end)

Scenes.add("filters-wrapped", "the filter bar 300 wide with three chips set: wrapped onto more lines, each set chip with its x, Clear all", function(pc, o)
  local _, bar, h = filtersScreen(pc, o, 300, { filters = { level = { min = 30, max = 40 }, labels = { "dungeon" }, state = { "open" } } })
  o.note = filtersNote(bar, h)
end)

Scenes.add("filters-set-menu", "the filter bar with the State menu open: Any and the nine states, two ticked", function(pc, o)
  local _, bar, h = filtersScreen(pc, o, 620, { filters = { state = { "open", "soon" } } })
  bar.open("state")
  o.note = filtersNote(bar, h)
end)

Scenes.add("filters-range-menu", "the filter bar with the Level menu open: From / to boxes, around your level, 1 to 10 ... 50 to 60, Any", function(pc, o)
  local _, bar, h = filtersScreen(pc, o, 620, { filters = { level = { min = 33, max = 39 } } })
  bar.open("level")
  o.note = filtersNote(bar, h)
end)

-- ---- SETTINGS (wave C, 2026-11-21; notes/settings.md): the settings panel over a 1100 x 660 window -----------------
-- Opened as the shell's settings button will open it (NS.Settings.open). In this tree NS.Window.popup does not exist
-- yet (builder SHELL's), so the panel is a plain child of the window with its Close button. Rows whose owner call
-- is absent in this tree (Panel.setRowSize, Alerts.set) are not shown; the note names them.
local function settingsOpen(pc, o, change)
  -- the key binding calls (the picture's stand-in has none; Keys.lua's are from the API documentation): L and M bound
  local binds, over = { L = "TOGGLEQUESTLOG", M = "TOGGLEWORLDMAP" }, {}
  rawset(_G, "GetBindingKey", function(cmd) for k, c in pairs(binds) do if c == cmd then return k end end end)
  rawset(_G, "GetBindingAction", function(key, check)
    if check then for _, t in pairs(over) do if t[key] then return t[key] end end end
    return binds[key] or ""
  end)
  rawset(_G, "SetOverrideBindingClick", function(ow, _, key, name) over[ow] = over[ow] or {} over[ow][key] = "CLICK " .. name end)
  rawset(_G, "SetOverrideBinding", function(ow, _, key, cmd) over[ow] = over[ow] or {} over[ow][key] = cmd end)
  rawset(_G, "ClearOverrideBindings", function(ow) over[ow] = nil end)
  local NS = Scenes.boot(pc, o, change)
  NS.settings().candleWin = { w = 1100, h = 660 }
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Settings.open()
  return NS
end
local function settingsNote(NS)
  local v, hidden = NS.Settings.view, {}
  for _, s in ipairs(NS.Settings.model()) do
    for _, r in ipairs(s.rows) do if not r.shown then hidden[#hidden + 1] = r.label end end
  end
  return "panel " .. tostring(v.w) .. " x " .. tostring(v.h) .. ", content " .. tostring(v.contentH) .. ", scrolled "
    .. tostring(v.off) .. "; held by " .. tostring(v.parent) .. "; not shown: " .. (#hidden > 0 and table.concat(hidden, ", ") or "none")
end

Scenes.add("settings-panel", "the settings panel over a 1100 x 660 window, at its top: Keys, Tooltips, Candle's map", function(pc, o)
  local NS = settingsOpen(pc, o)
  o.note = settingsNote(NS)
end)

Scenes.add("settings-foot", "the settings panel scrolled to its foot: the list, Look, Data (the build stamp, Clear...)", function(pc, o)
  local NS = settingsOpen(pc, o)
  NS.Settings.scroll("foot")
  o.note = settingsNote(NS)
end)

Scenes.add("settings-notingame", "the settings panel at \"The list\": the switch \"Show quests that are not in the game yet\", off, with its line", function(pc, o)
  local NS = settingsOpen(pc, o)
  NS.Settings.scroll("foot")
  local row
  for _, s in ipairs(NS.Settings.model()) do
    for _, r in ipairs(s.rows) do if r.key == "list.notInGame" then row = r end end
  end
  o.note = settingsNote(NS) .. "; the switch: " .. tostring(row and row.label) .. " = " .. tostring(row and row.text) .. " (" .. tostring(row and row.line) .. ")"
end)

Scenes.add("settings-combat", "the settings panel in combat, the map key switched on before: the Keys rows greyed with the reason", function(pc, o)
  local NS = settingsOpen(pc, o)
  NS.Keys.set("map", true)
  rawset(_G, "InCombatLockdown", function() return true end)
  pc.client.fire("PLAYER_REGEN_DISABLED")
  NS.Settings.paint("keys")                 -- as that event does in game (the stand-in does not know the event)
  o.note = settingsNote(NS) .. "; keys: " .. tostring(NS.Settings.view.rows["keys.quest"] and NS.Settings.view.rows["keys.quest"].grey)
end)

Scenes.add("settings-reset", "the settings panel at its foot after Clear...: the question and its two buttons", function(pc, o)
  local NS = settingsOpen(pc, o)
  NS.Settings.change("data.reset", 1)
  NS.Settings.paint("data")
  NS.Settings.scroll("foot")
  o.note = settingsNote(NS) .. "; reset row: " .. tostring(NS.Settings.view.rows["data.reset"].line)
end)

-- ---- WAVEC (the merge, 2026-11-21): the real pieces together in Candle's own window, no stand-in shell --------------
-- The views through the real shell (NS.Window.showView), the quest page with the graph block open. Not held to the
-- whole report as the candle-* scenes are (the graph's long names are cut at three lines by design: see foldGraph).
local function viewNote(NS)
  local W = NS.Window
  local h = W.view.host or {}
  return "view " .. tostring(h.view) .. ", " .. tostring(h.w) .. " x " .. tostring(h.h) .. ", column " .. tostring(h.column)
    .. ", bar " .. table.concat(W.view.bar and W.view.bar.views or {}, ",") .. (h.err and (", error " .. tostring(h.err)) or "")
end

Scenes.add("wavec-quest-graph", "the window: the quest of candle-quest open, the Needs and opens block unfolded on the real quest page", function(pc, o)
  local NS = openWindow(pc, o)
  local id = chainQuest(NS)
  if id then NS.Window.open(id) end
  local gb
  for _, x in ipairs(NS.Window.panel().view.blocks or {}) do if x.name == "graph" then gb = x end end
  o.note = "quest " .. tostring(id) .. "; graph block " .. tostring(gb and gb.h) .. " high"
end)

Scenes.add("wavec-all-quests", "the window: All quests through the real shell, its real filter bar, a row clicked: the quest box beside the table", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.showView("all")
  NS.Window.paint()
  local v = NS.TableView.last
  if v then
    v:finish()
    local p = v.rowPool[3]
    if p and p.b and p.b:GetScript("OnClick") then p.b:GetScript("OnClick")(p.b, "LeftButton") end
  end
  o.note = viewNote(NS) .. "; " .. tostring(v and v.view.count) .. "; filter bar " .. tostring(v and v.filters ~= nil)
end)

Scenes.add("wavec-search", "the window: \"scarlet\" typed in the top bar, the real Search view in the body", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setFind("scarlet")
  pc.client.tick(2)
  NS.Window.paint()
  pc.client.tick(1)
  local v = NS.SearchView.view
  o.note = viewNote(NS) .. "; " .. tostring(v and v.status) .. "; " .. tostring(v and v.lines and #v.lines) .. " lines"
end)

Scenes.add("wavec-level", "the window: At my level through the real shell, counted to its end", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.showView("level")
  pc.client.tick(3)
  NS.LevelView.computeNow()
  NS.LevelView.redraw()
  NS.Window.paint()
  o.note = viewNote(NS) .. "; " .. tostring(NS.LevelView.view.status)
end)

Scenes.add("wavec-settings", "the window: the settings button pressed, the real panel through the shell's popup (Row size and the level-up line shown)", function(pc, o)
  local NS = openWindow(pc, o)
  local b = NS.Window.built()
  if b and b.setB and b.setB:GetScript("OnClick") then b.setB:GetScript("OnClick")(b.setB, "LeftButton") end
  local _, kind = NS.Window.popupShown()
  o.note = "settings shown " .. tostring(NS.Settings.shown()) .. " via " .. tostring(kind) .. "; popup " .. tostring(NS.Settings.view.popup)
end)

-- ---- WAVEC (the finishing pass, 2026-11-21): what the fix agents changed visibly, through the real shell ----------
Scenes.add("wavec-search-person-map", "the window: \"thrall\" typed, the real Search view; a person row with its small \"map\" link (review V6), Thrall unfolded", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.setFind("thrall")
  pc.client.tick(2)
  NS.Window.paint()
  pc.client.tick(1)
  local SV = NS.SearchView
  local p
  for _, l in ipairs(SV.view and SV.view.lines or {}) do if l.kind == "person" and (l.count or 0) > 0 and not p then p = l end end
  if p then SV.activate(p, "LeftButton") end
  pc.client.tick(1)
  local maps = 0
  for _, r in ipairs(SV.frames and SV.frames.rows or {}) do
    if r.map and r.b and r.b.shown ~= false and r.line and r.line.kind == "person" then maps = maps + 1 end
  end
  o.note = viewNote(NS) .. "; person " .. tostring(p and p.text) .. " unfolded; " .. maps .. " person rows with a map link"
end)

Scenes.add("wavec-all-quests-chips", "the window: All quests as it starts: the six chips with Side set to your side, then More filters", function(pc, o)
  local NS = openWindow(pc, o)
  NS.Window.showView("all")
  NS.Window.paint()
  local v = NS.TableView.last
  if v then v:finish() end
  local fb = v and v.filters
  o.note = viewNote(NS) .. "; chips " .. (fb and table.concat(fb.keys(), ",") or "none") .. "; more "
    .. tostring(fb and fb.moreChip and fb.moreChip() ~= nil) .. " (" .. (fb and fb.moreKeys and #fb.moreKeys() or 0) .. " behind it); "
    .. tostring(fb and fb.summary())
end)

Scenes.add("wavec-list-log-shown", "the window: the list's filter bar set to Level 50 to 60 at level 36, two quests in the log: the log stays and the head says \"Your log is always shown.\"", function(pc, o)
  local NS = openWindow(pc, o, function(S)
    S.log = { { header = true, title = "Undercity" }, { id = 1109, title = "Going, Going, Guano!", level = 33 },
      { header = true, title = "Durotar" }, { id = 840, title = "Conscript of the Horde", level = 10 } }
  end)
  local W = NS.Window
  local P = W.panel()
  local spec = { filters = { level = { min = 50, max = 60 } } }
  if P and P.filters then P.filters.set(spec) end
  NS.Panel.setSpec(W.state, spec)
  pc.client.tick(1)
  W.paint()
  local heads = {}
  for _, it in ipairs(W.view.items or {}) do if it.kind == "head" then heads[#heads + 1] = tostring(it.key) end end
  o.note = "head note " .. tostring(P and P.view.head and P.view.head.specNote) .. "; " .. #(W.view.items or {}) .. " items; sections "
    .. table.concat(heads, ",") .. "; active " .. tostring(NS.Panel.specActive(spec, NS.env())) .. "; same state " .. tostring(P and P.state == W.state)
end)

Scenes.add("wavec-sheet-overruled", "the window: a quest you marked done that the game's list says is not: the page says so, the chip reads Clear my mark", function(pc, o)
  local NS = openWindow(pc, o)
  local W = NS.Window
  local pick
  for _, it in ipairs(W.view.items or {}) do
    if it.kind == "row" and it.row.mark and it.row.mark.mark == "take" and not pick then pick = it.row.id end
  end
  if pick then
    NS.Model.setMark(pick, "done", NS.env().key)
    NS.Game.invalidate()
    NS.Game.changed()
    W.open(pick)
    pc.client.tick(1)
  end
  local v = W.panel().view
  local chips = {}
  for _, c in ipairs((v.controls or {}).items or {}) do chips[#chips + 1] = tostring(c.text) end
  o.note = "quest " .. tostring(pick) .. "; mark " .. tostring(pick and NS.Model.markOf(pick, NS.env())) .. "; doneSrc "
    .. tostring(NS.env().doneSrc) .. "; note " .. tostring(v.controls and v.controls.note)
    .. "; chips " .. table.concat(chips, ", ")
end)

-- ==== "Getting there" (ticket P2-035, notes/travel.md): a line of words on a quest's page and under a person ========
-- The character stands in Undercity and has read three flight points at a flight master (Undercity 11, The
-- Sepulcher 10, Tarren Mill 13: the client's node ids). Nothing is drawn on the map for the line.
local function thereOf(blocks)
  for _, b in ipairs(blocks or {}) do if b.there then return b.text end end
end
Scenes.add("there-quest", "Getting there on a quest's page: Ivar the Foul (Silverpine) open for a character in Undercity who knows three flight points", function(pc, o)
  local NS = openWindow(pc, o)
  foldGraph(NS)
  NS.Game.noteTaxi({ 11, 10, 13 })
  NS.Window.open(425)
  o.note = "quest 425; line: " .. tostring(thereOf(NS.Box.boxBlocks(425, NS.env(), false)))
end)

Scenes.add("there-none", "Getting there on a quest's page when no flight map was read for the character: the hint", function(pc, o)
  local NS = openWindow(pc, o)
  foldGraph(NS)
  NS.Window.open(425)
  o.note = "quest 425; line: " .. tostring(thereOf(NS.Box.boxBlocks(425, NS.env(), false)))
end)

Scenes.add("there-person", "Getting there under a person in the Search view: \"rane yorick\" unfolded, for the same character", function(pc, o)
  searchScene(pc, o, "rane yorick", function(NS, SV)
    local p = lineOf(SV, "person")
    if p then SV.activate(p, "RightButton") end
    local t = lineOf(SV, "source", function(l) return l.there end)
    o.thereLine = t and t.text or "no line"
  end, function(NS) NS.Game.noteTaxi({ 11, 10, 13 }) end)
  o.note = tostring(o.note) .. "; line: " .. tostring(o.thereLine)
end)

-- ---- escort quest paths (ticket P2-032, notes/escort.md) ------------------------------------------------------------
-- Escorting Erland (435, Silverpine Forest): a Horde escort whose walk the data addon ships (the original game's,
-- from cmangos). A level 11 Undead in Silverpine holds it and tracks it. The path is a dotted line in the quest's
-- colour from where Erland stands to where the walk ends; the end is a "go" badge. Nothing shows where Erland is
-- on the path: an addon cannot read that.
local function escortBoot(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 11
    S.maps[1421] = { name = "Silverpine Forest", mapType = 3, parent = 1415 }
    S.map, S.pos, S.zoneText, S.subZoneText = 1421, { 0.48, 0.40 }, "Silverpine Forest", "The Sepulcher"
    S.log = { { header = true, title = "Silverpine Forest" }, { id = 435, title = "Escorting Erland", level = 11 } }
  end)
  NS.Game.track(435, true)
  return NS
end
local function escortNote(v)
  local r = v.routes and v.routes[1]
  local ends = 0
  for _, p in ipairs(v.places or v.spots or {}) do if p.route == true then ends = ends + 1 end end
  return (r and ("quest " .. r.quest .. ": " .. r.dots .. " dots over " .. tostring(r.points) .. " of " .. tostring(r.total)
    .. " points") or "no route drawn") .. "; end badges " .. ends
end

Scenes.add("escort-window", "Candle's window in Silverpine Forest: Escorting Erland held and tracked, its path dotted in the quest's colour to the badge where the walk ends", function(pc, o)
  local NS = escortBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  pc.client.tick(0.5)
  o.note = tostring(NS.Window.state.zone) .. "; " .. escortNote(NS.Window.view)
end)

Scenes.add("escort-window-zoom", "the same window zoomed to 3x about the path: the dots keep their size and their gap on screen", function(pc, o)
  local NS = escortBoot(pc, o)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  pc.client.tick(0.5)
  NS.Window.zoomTo(3, 0.56, 0.085)
  pc.client.tick(0.5)
  o.note = tostring(NS.Window.state.zone) .. " at 3x; " .. escortNote(NS.Window.view)
end)

Scenes.add("escort-window-open", "Candle's window in Silverpine Forest for a character who does not hold the quest: Escorting Erland open in the quest box, its path on the map and what the Escort label says", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 11
    S.maps[1421] = { name = "Silverpine Forest", mapType = 3, parent = 1415 }
    S.map, S.pos, S.zoneText, S.subZoneText = 1421, { 0.48, 0.40 }, "Silverpine Forest", "The Sepulcher"
  end)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Window.open(435)
  pc.client.tick(0.5)
  local tip = "?"
  local q = NS.DB.quest(435, "H")
  for _, l in ipairs(NS.Labels.of(q, "H")) do if l.key == "escort" then tip = l.tip end end
  o.note = "quest 435 open, not in the log; " .. escortNote(NS.Window.view) .. "; label: " .. tostring(tip)
end)

Scenes.add("escort-world", "the game's map window (stand-in) on Silverpine Forest: the same path as dots on one frame of ours, and the badge where the walk ends", function(pc, o)
  local NS = gameMap(pc, o)
  pc.client.state.maps[1421] = { name = "Silverpine Forest", mapType = 3, parent = 1415 }
  pc.client.state.log = { { header = true, title = "Silverpine Forest" }, { id = 435, title = "Escorting Erland", level = 11 } }
  pc.client.fire("QUEST_LOG_UPDATE")
  pc.client.tick(0.5)
  NS.Game.track(435, true)
  rawset(WorldMapFrame, "GetMapID", function() return 1421 end)
  pc.client.tick(0.5)
  NS.WorldMarks.refresh("asked")
  local v = NS.WorldMarks.view
  o.note = tostring(v.zone) .. ": " .. #v.givers .. " giver marks; " .. escortNote(v)
end)

-- A path recorded in Forever (ticket P2-047, notes/trail.md). No real trail exists yet, so a MADE-UP one is laid over
-- the data addon for Lost in the Shadows (99123, new in Forever, Durotar) in the shape the workshop ships
-- (R.escortsRecorded). It draws like the original game's paths; what differs is the hover of the end badge and the
-- Escort label, which say it was recorded in Forever. The place of the dots is made up.
Scenes.add("escort-recorded", "Candle's window in Durotar: Lost in the Shadows held and tracked, with a made-up recorded path drawn like the others; the note gives the end badge's hover and the Escort label", function(pc, o)
  local NS = Scenes.boot(pc, o, function(S)
    S.player.level = 37
    S.map, S.pos, S.zoneText, S.subZoneText = 1411, { 0.46, 0.78 }, "Durotar", "Kolkar Crag"
    S.log = { { header = true, title = "Durotar" }, { id = 99123, title = "Lost in the Shadows", level = 8 } }
  end)
  local parts = { "1" }
  local walk = { { 46, 78 }, { 46.6, 78.3 }, { 47.1, 79 }, { 47.9, 79.2 }, { 48.6, 78.8 }, { 49.3, 78.1 }, { 50.1, 77.9 },
    { 50.8, 77.2 }, { 51.5, 76.9 } }
  for _, p in ipairs(walk) do
    local _, n, w = NS.DB.mapWorld(1411, p[1], p[2])
    parts[#parts + 1] = math.floor(n + 0.5) .. "," .. math.floor(w + 0.5)
  end
  local R = KoboldDB.raw.quests
  R.escortRecordedMeta = { routes = 1, points = #walk, source = "kobold-collector" }
  R.escortsRecorded = { [99123] = table.concat(parts, ";") }
  KoboldDB.part("Quests").reset()
  NS.Marks.forgetRoutes()
  NS.Game.track(99123, true)
  pc.client.slash("look")
  o.window = NS.Window.frame()
  NS.Window.open(99123)
  pc.client.tick(0.5)
  NS.Window.zoomTo(3, 0.487, 0.78)
  pc.client.tick(0.5)
  local hover, label = "?", "?"
  for _, p in ipairs(NS.Window.view.places or {}) do
    if p.route == true then local tip = NS.Window.spotTip(p) hover = tip[1].text .. " / " .. tip[#tip].text end
  end
  for _, l in ipairs(NS.Labels.of(NS.DB.quest(99123, "H"), "H")) do if l.key == "escort" then label = l.tip end end
  o.note = "MADE-UP path; " .. escortNote(NS.Window.view) .. "; hover: " .. hover .. "; label: " .. tostring(label)
end)

-- ---- the Compendium's list widget (WikiList.lua, M1-034; notes/wikilist.md) ------------------------------------------
-- MADE-UP rows shaped like the HTML prototype's (docs/work/kobolds-compendium/prototype, tools/shots/creatures_1.png
-- and items_0.png): nothing here is read from the data or seen in game.
local WIKI_DROPS = {
  { "Runecloth", 35, "F", "common", 400, 1 }, { "Alterac Swiss", 5.1, "F", "uncommon", 200, 1 },
  { "Major Healing Potion", 2.9, "F", "rare", 1000, 1 }, { "Major Mana Potion", 1.4, "F", "rare", 1500, 1 },
  { "Star Ruby", 0.1, "F", "very rare", 5000, 2 }, { "Morning Glory Dew", 2.2, "~", "rare", 200, 1 },
  { "Formula: Enchant Weapon - Crusader", 0.75, "~", "very rare", 7500, 2 }, { "Scroll of Spirit IV", 0.48, "~", "very rare", 100, 1 },
  { "Scroll of Protection IV", 0.44, "~", "very rare", 100, 1 }, { "Scroll of Stamina IV", 0.34, "~", "very rare", 112, 1 },
  { "Scroll of Intellect IV", 0.3, "~", "very rare", 112, 1 }, { "Scroll of Agility IV", 0.16, "~", "very rare", 125, 1 },
  { "Scroll of Strength IV", 0.14, "~", "very rare", 125, 1 }, { "Thorium Lockbox", 0.12, "~", "very rare", 375, 2 },
  { "Traveler's Backpack", 0.06, "~", "very rare", 8750, 2 },
}
local function wikiBox(name, w, h, look, NS)
  local K = NS.Skin
  local box = CreateFrame("Frame", name, UIParent)
  box:SetSize(w, h)
  box:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  K.rect(box, look == "parchment" and K.C.paper or K.C.panel, "BACKGROUND"):SetAllPoints(box)
  K.edge(box, look == "parchment" and K.C.inkRule or K.C.edge)
  return box
end

Scenes.add("wikilist-drops", "the Compendium's list on parchment, embedded: a creature's drops, 15 shown then \"show all 108 drops\" (made-up rows shaped like the prototype's)", function(pc, o)
  local NS = Scenes.boot(pc, o)
  local K, WL = NS.Skin, NS.WikiList
  local box = wikiBox("KoboldsCandleWikiDropsScene", 700, 420, "parchment", NS)
  local head = K.text(box, "sheetHead", K.C.inkTitle)
  head:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -14)
  head:SetText("Drops")
  local rows = {}
  for i = 1, 108 do
    local d = WIKI_DROPS[i] or { "Made-up drop " .. i, 0.05 / (i - 14), "~", "very rare", i * 13, 1 }
    rows[i] = { id = i, name = d[1], chance = d[2], src = d[3], rarity = d[4], price = d[5], q = d[6] }
  end
  local list = WL.create(box, {
    look = "parchment", limit = 15,
    columns = {
      { key = "name", title = "Item", kind = "link", min = 200, flex = 1,
        colour = function(r) return r.q == 2 and { 0.12, 0.45, 0.10 } or K.C.ink end },
      { key = "chance", title = "Chance", kind = "number", width = 64, format = function(v) return (v >= 1 and string.format("%.1f", v):gsub("%.0$", "") or string.format("%.2g", v)) .. "%" end },
      { key = "src", title = "", kind = "source", width = 16, sortable = false,
        marks = { F = "a WoW Forever source without a count", ["~"] = "the original game's number, not yet seen in WoW Forever" } },
      { key = "rarity", title = "", min = 80, flex = 0.3, drop = 1 },
      { key = "price", title = "Sells for", kind = "money", width = 80 },
    },
    expandText = function(t) return "show all " .. t .. " drops" end,
  })
  list:SetRows(rows)
  local h = list:Layout(668)
  list.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -44)
  box:SetHeight(h + 60)
  o.window = box
  o.note = "rows " .. #list.view.rows .. " of " .. list.view.total .. "; footer: " .. tostring(list.view.expander)
    .. "; frames " .. list.view.frames .. "; height " .. h
end)

Scenes.add("wikilist-long", "the Compendium's list in the dark look: 2,319 made-up rows, sorted by level highest first, scrolled to row 1,201; icons, a cut name, the pager line", function(pc, o)
  local NS = Scenes.boot(pc, o)
  local WL = NS.WikiList
  local box = wikiBox("KoboldsCandleWikiLongScene", 760, 520, "dark", NS)
  local first = { "Grand Marshal's", "Field Marshal's", "Knight-Captain's", "Lieutenant Commander's", "Blood Guard's", "Champion's" }
  local second = { "Aegis", "Battle Hammer", "Bullseye", "Claymore", "Demolisher", "Dirk", "Glaive", "Hand Cannon", "Longsword",
    "Mageblade", "Repeater", "Stave", "Swiftblade", "Tome of Power", "Warhammer", "Chain Breastplate", "Chain Helm" }
  local slots = { "Off hand, shields", "Two-hand, maces", "Ranged, bows", "Two-hand, swords", "One-hand, daggers", "Main hand, fist weapons" }
  local rows = {}
  for i = 1, 2319 do
    local name = first[(i % #first) + 1] .. " " .. second[(i % #second) + 1]
    rows[i] = { id = i, name = name, slot = slots[(i % #slots) + 1], level = (i * 7919) % 60 + 1, ilvl = (i * 104729) % 90 + 1,
      price = (i * 2654435761) % 500000, src = (i % 3 == 0) and "vendor" or "drop", icon = 134400 }
  end
  local list = WL.create(box, {
    look = "dark",
    columns = {
      { key = "name", title = "Item", kind = "icon", icon = function(r) return r.icon end, min = 220, flex = 1 },
      { key = "slot", title = "Slot", min = 130, flex = 0.5, drop = 2 },
      { key = "level", title = "Level", kind = "number", width = 48 },
      { key = "ilvl", title = "Item level", kind = "number", width = 70, drop = 1 },
      { key = "price", title = "Sells for", kind = "money", width = 96 },
      { key = "src", title = "Comes from", kind = "link", min = 80 },
    },
    empty = "No item matches.",
  })
  -- one name too long for its column, on the third row shown once sorted and scrolled
  WL.sorted(rows, { key = "level" }, true)[1203].name =
    "Grand Marshal's Exceedingly Long Ceremonial Two-Handed Warhammer of the Alliance Vanguard"
  list:SetRows(rows)
  list:Layout(728, 488)
  list.frame:SetPoint("TOPLEFT", box, "TOPLEFT", 16, -16)
  list:Sort("level", true)
  list:ScrollTo(1200)
  o.window = box
  local cut = 0
  for _, r in ipairs(list.view.rows) do for _ in pairs(r.cut) do cut = cut + 1 end end
  o.note = "pager: " .. list.view.pager .. "; rows drawn " .. #list.view.rows .. "; frames " .. list.view.frames
    .. "; cut cells " .. cut .. "; thumb at " .. tostring(list.view.thumb and list.view.thumb.y)
end)

-- ---- the Compendium's window (Compendium.lua, WikiPage.lua, Wiki.lua; M1-035; notes/wiki.md) --------------------------
-- The page is the demo kind of tests/lua/wiki_demo.lua (made-up, shaped like the prototype's creatures_1.png), never
-- in the addon. Compare with docs/work/kobolds-compendium/prototype/tools/shots/creatures_1.png.
local wikiDemo = dofile(here .. "wiki_demo.lua")
local function openCompendium(pc, o, kind, id)
  local NS = Scenes.boot(pc, o)
  -- the stand-in client answers white for every quality: Candle's own table stands in for the game's colours here
  local ci = rawget(_G, "C_Item")
  if type(ci) == "table" then
    ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
  end
  wikiDemo.register(NS)
  NS.Compendium.open(kind, id)
  o.window = NS.Compendium.frame()
  return NS
end
local function compNote(NS)
  local v = NS.Compendium.view
  local p = v.page or {}
  local icons, found = 0, 0
  for _, ic in ipairs(p.icons or {}) do icons = icons + 1 if ic.found then found = found + 1 end end
  local tabs = {}
  for _, t in ipairs(p.tabs or {}) do tabs[#tabs + 1] = t.label .. (t.cur and "*" or "") end
  local W = NS.WikiPage
  return "glyphs: " .. W.glyph("sep") .. " " .. W.glyph("shut") .. " " .. W.glyph("open") .. " " .. W.glyph("dot")
    .. "; tree " .. tostring(v.treeShown) .. " of " .. #(v.tree or {}) .. " shown from " .. tostring(v.treeFirst)
    .. "; tabs " .. table.concat(tabs, ",") .. "; icons " .. found .. " of " .. icons .. "; pickers " .. #(p.pickers or {})
    .. "; crumbs: " .. table.concat(v.crumbs or {}, " > ") .. "; tree rows " .. #(v.tree or {}) .. (v.shut and " (shut)" or "")
    .. "; facts " .. #(p.facts or {}) .. "; sections " .. #(p.sections or {}) .. "; no data yet " .. tostring(p.nodata)
    .. "; link rows " .. #(p.linkRows or {}) .. "; content " .. tostring(p.contentH) .. " of scroll " .. tostring(p.maxScroll)
end

Scenes.add("compendium-demo", "the Compendium's window on the demo page (made-up): top bar, crumbs, Browse tree with NPCs and monsters open, header, fact lines, Drops list, info box with the map slot", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 1)
  o.note = compNote(NS)
end)

Scenes.add("compendium-tree-shut", "the same page with the Browse tree folded into its strip: the page takes the width", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 1)
  NS.Wiki.setTreeShut(true)
  o.note = compNote(NS)
end)

Scenes.add("compendium-placeholder", "a section with no page built yet (Dungeons and raids): one plain line; back is lit", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 1)
  NS.Wiki.open("dungeons")
  o.note = compNote(NS)
end)

Scenes.add("compendium-item", "an item page (made-up, items_1.png): the title in the item's quality colour with its icon, facts with icons and links (one carrying a variant, one an item link in its quality colour)", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 2)
  o.note = compNote(NS)
end)

Scenes.add("compendium-class", "a class page (made-up, classes_1.png): the class icon, tabs with counts in the header, a spell list with icons (odd rows a spell id the stand-in has no texture for: blank squares), an info box row with an icon", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 3)
  o.note = compNote(NS)
end)

Scenes.add("compendium-faction", "a faction page (made-up, rep_1.png) on its Items tab: tabs in the body under the lead, an item list with icons and quality-coloured names", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 4)
  NS.Wiki.setTab("items")
  o.note = compNote(NS)
end)

Scenes.add("compendium-boss", "a boss page (made-up, dungeons_2.png): the floor picker above the map block, floor 2 chosen; the portrait in the info box; abilities with spell icons (blank squares: the stand-in has no spell textures)", function(pc, o)
  local NS = openCompendium(pc, o, "demo", 5)
  NS.Wiki.pick("floor", "2")
  o.note = compNote(NS)
end)

Scenes.add("compendium-tree-long", "the Browse tree with a section of 40 lines open and the page's line (Line 38) far down: the tree scrolled to it, its thin bar at the right", function(pc, o)
  local NS = Scenes.boot(pc, o)
  local kids = {}
  for i = 1, 40 do kids[i] = { title = "Line " .. i, kind = "longLine", id = i } end
  NS.Wiki.register("longLine", { section = "items", title = function(id) return "Line " .. tostring(id) end,
    build = function(id) return { title = "Line " .. tostring(id), lead = "A made-up line of a long section." } end,
    children = kids })
  NS.Compendium.open("longLine", 38)
  o.window = NS.Compendium.frame()
  o.note = compNote(NS)
end)

-- The real creature and item pages (M1-039, WikiCreature.lua, WikiItem.lua) over Kobold DB's real data, every part
-- loaded. Compare with docs/work/kobolds-compendium/prototype/tools/shots/creatures_1.png, items_1.png, items_2.png.
-- The stand-in draws no figure unless PC.modelFiles names the creature; the game's tooltip of an item is a stand-in
-- C_TooltipInfo.GetItemByID answering the lines the game shows for it (Runecloth, read off the prototype's card).
local function realPage(pc, o, kind, id, opts)
  opts = opts or {}
  if opts.model then pc.modelFiles[id] = 123456 end
  local NS = Scenes.boot(pc, o)
  local kdb = pc.kdb or pc.client.kdb
  kdb.load(true)
  local parts = { "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
  if opts.compendium then parts[#parts + 1] = "KoboldDB_Compendium" end    -- the optional part (review of M1-039)
  for _, name in ipairs(parts) do
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  local ci = rawget(_G, "C_Item")
  if type(ci) == "table" then
    ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
  end
  if opts.tip then
    _G.C_TooltipInfo = _G.C_TooltipInfo or {}
    _G.C_TooltipInfo.GetItemByID = function() return { lines = opts.tip } end
  end
  NS.Compendium.open(kind, id)
  local pumps = 0
  if not opts.loading then
    for _ = 1, 4000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
      pumps = pumps + 1
    end
  end
  if not opts.loading then pc.client.tick(1.5) end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading) .. "; model "
    .. tostring(v.model and v.model.state) .. "; tooltip " .. tostring(v.tooltip and #v.tooltip.lines) .. " lines"
  return NS
end
local W, Y, G = { r = 1, g = 1, b = 1 }, { r = 1, g = 0.82, b = 0 }, { r = 0.5, g = 0.5, b = 0.5 }
local RUNECLOTH_TIP = { { leftText = "Runecloth", leftColor = W }, { leftText = "Max Stack: 20", leftColor = W },
  { leftText = "Sell Price: 4s", leftColor = W } }

Scenes.add("compendium-creature-page", "the real creature page of Scarlet Spellbinder (4494, Kobold DB's data, the Compendium part too): lead, fact lines, ONE Drops block with its sub-heads (When killed, Pickpocket), 15 lines and show all, no empty Quests / Sells / Teaches, Where it stands, the info box with the figure (creatures_1.png)", function(pc, o)
  realPage(pc, o, "creature", 4494, { model = true, compendium = true })
end)
Scenes.add("compendium-creature-vendor", "the real creature page of Werg Thickblade (12943, a vendor): Sells with prices, stock and standing", function(pc, o)
  realPage(pc, o, "creature", 12943, { model = true })
end)
Scenes.add("compendium-creature-loading", "the creature page of Wrathtail Sea Witch (3715) just opened: quiet loading lines in the blocks still gathering", function(pc, o)
  realPage(pc, o, "creature", 3715, { loading = true })
end)
Scenes.add("compendium-creature-empty", "a creature id with no data at all (999999): Where it stands alone, \"no data yet\" (the prototype hides the rest); no figure", function(pc, o)
  realPage(pc, o, "creature", 999999)
end)
Scenes.add("compendium-item-page", "the real item page of Runecloth (14047, Kobold DB's data): quality title and icon, the game's tooltip card at the top of the info box, Where it drops, Used in (items_2.png)", function(pc, o)
  realPage(pc, o, "item", 14047, { tip = RUNECLOTH_TIP })
end)
Scenes.add("compendium-item-empty", "an item id with no data (999999): the blocks with nothing hidden as in the prototype; the tooltip card says the game gave none", function(pc, o)
  realPage(pc, o, "item", 999999, { tip = {} })
end)
local ROBE_TIP = { { leftText = "Robe of the Archmage", leftColor = { r = 0.64, g = 0.21, b = 0.93 } },
  { leftText = "Binds when equipped", leftColor = W }, { leftText = "Chest", leftColor = W, rightText = "Cloth", rightColor = W },
  { leftText = "84 Armor", leftColor = W }, { leftText = "+12 Intellect", leftColor = W },
  { leftText = "Durability 80 / 80", leftColor = W }, { leftText = "Requires Level 57", leftColor = W } }
local LOCKBOX_TIP = { { leftText = "Ornate Bronze Lockbox", leftColor = W }, { leftText = "Locked", leftColor = { r = 1, g = 0.1, b = 0.1 } },
  { leftText = "Requires Lockpicking (70)", leftColor = W } }
Scenes.add("compendium-item-gear", "the real gear page of Robe of the Archmage (14152, the Compendium part too): How to get it (Made by Tailoring with its materials), Used in, Other chest pieces, level 54 to 57 with the robe marked; the info box with Slot and Durability (items_1.png)", function(pc, o)
  realPage(pc, o, "item", 14152, { tip = ROBE_TIP, compendium = true })
end)
Scenes.add("compendium-item-lockbox", "the real page of Ornate Bronze Lockbox (4632, the Compendium part too): What opening it gives, \"World drops for levels 16 to 20\" and show the list", function(pc, o)
  realPage(pc, o, "item", 4632, { tip = LOCKBOX_TIP, compendium = true })
end)

-- The reputation pages (M1-047, WikiFaction.lua) over Kobold DB's real data with the Compendium part. Compare with
-- docs/work/kobolds-compendium/prototype/tools/shots/rep_0.png (the list) and rep_1.png (Argent Dawn). The stand-in
-- scenes' character answers Undercity 3,100 and Orgrimmar 0 (picture_scenes.lua's stand-in factions).
local function repScene(pc, o, kind, id, tab)
  local NS = realPage(pc, o, kind, id, { compendium = true })
  if tab then
    NS.Wiki.setTab(tab)
    for _ = 1, 50 do if not NS.Wiki.work() then break end NS.WikiPage.pump(NS.Compendium.built.page, 0.3) end
    o.note = compNote(NS)
  end
  return NS
end
Scenes.add("compendium-rep-list", "the Reputation landing (rep_0.png): every faction of the game's list grouped as the game groups them, then by side; quests and items counted; the standing the game answers, else where a Troll starts; the zone picker; show all", function(pc, o)
  repScene(pc, o, "rep")
end)
Scenes.add("compendium-faction-page", "the real faction page of Argent Dawn (529, rep_1.png): lead, the tabs in the body (Quests 1xx, Items, Vendors), the quest list with zone, level and reputation with its mark; the info box: Side, Starts at Neutral (200), Standing no data yet, Rewards by standing, Reputation a kill, Faction id", function(pc, o)
  repScene(pc, o, "faction", 529)
end)
Scenes.add("compendium-faction-items", "Argent Dawn on its Items tab (rep.js items()): the items grouped by the standing each needs, lowest first, names in their quality colour with icons, cost and what a vendor pays", function(pc, o)
  repScene(pc, o, "faction", 529, "items")
end)
Scenes.add("compendium-faction-city", "Orgrimmar (76): By race in the info box, Starts at for the character's race, its own standing read from the game (Neutral, 0 of 3,000)", function(pc, o)
  repScene(pc, o, "faction", 76)
end)
Scenes.add("compendium-faction-parent", "Steamwheedle Cartel (169): a parent: \"Factions in it\" above the tabs", function(pc, o)
  repScene(pc, o, "faction", 169)
end)
Scenes.add("compendium-faction-empty", "a faction with nothing tied to it (Defias Brotherhood, 15, outside the game's list): \"Not in the game's reputation list\", \"The data ties no quests, items or vendors to this faction\", the info box with no data yet", function(pc, o)
  repScene(pc, o, "faction", 15)
end)

-- The PvP section (M1-048, WikiPvp.lua / WikiPvpData.lua) over Kobold DB's real data, every part loaded. Compare with
-- docs/work/kobolds-compendium/prototype/tools/shots/pvp_0.png, pvp_rw.png, pvp_1.png, pvp_2.png. The character's own
-- numbers in the band are a stand-in (the prototype's made-up ones: rank 6 Stone Guard, 1,284 kills ...); the game's
-- answers are not seen yet (in-game-checks.md, "PvP").
local PVP_ME = { side = "H", rank = 6, title = "Stone Guard", progress = 0.38, hk = 1284, hkWeek = 212, dk = 0,
  honorWeek = 4210, standing = 312, marks = { [20558] = 14, [20559] = 6, [20560] = 0 } }
local function pvpPage(pc, o, kind, id, opts)
  opts = opts or {}
  local NS = Scenes.boot(pc, o)
  local kdb = pc.kdb or pc.client.kdb
  kdb.load(true)
  for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  local ci = rawget(_G, "C_Item")
  if type(ci) == "table" then
    ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
  end
  NS.WikiPvpData.reset()
  NS.WikiPvp.register()
  if opts.me ~= false then NS.WikiPvp.reader = function() return opts.me or PVP_ME end end
  NS.Compendium.open(kind, id)
  if opts.tab then NS.Wiki.setTab(opts.tab) end
  if opts.picks then for k, v in pairs(opts.picks) do NS.Wiki.pick(k, v) end end
  local pumps = 0
  for _ = 1, 6000 do
    if not NS.Wiki.work() then break end
    NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
    pumps = pumps + 1
  end
  pc.client.tick(1.5)
  if opts.scroll then
    local p = NS.Compendium.built.page
    if p and p.setScroll then p:setScroll(opts.scroll) end
  end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading)
  return NS
end
Scenes.add("compendium-pvp-hub", "the PvP section's own page (pvp_0.png): the band with the character's rank, kills and honour (stand-in numbers), the Battlegrounds tab: the four battlegrounds known in Forever, the game's other rows in one line, Marks of honor, Battlemasters", function(pc, o)
  pvpPage(pc, o, "pvp")
end)
Scenes.add("compendium-pvp-rewards", "the PvP page's Rewards tab (pvp_rw.png): Horde / Alliance picker, Rank rewards and Mark costs \"no data yet\", factions with no goods, the goods grouped by faction (50 then show all), Rank titles", function(pc, o)
  pvpPage(pc, o, "pvp", nil, { tab = "rewards" })
end)
Scenes.add("compendium-pvp-wsg", "the battleground page of Warsong Gulch (2, pvp_1.png): lead, the game's description, People with the side picker, Goods of the picked seller, Quests; the info box with the map thumbnail, The record, The game (\"no data yet\"), Getting in, Factions, You", function(pc, o)
  pvpPage(pc, o, "battleground", 2)
end)
Scenes.add("compendium-pvp-dsi", "the battleground page of Darkspear Islands (1157, pvp_2.png): no entrance in the data, its two factions, Creeg Bothunk's goods", function(pc, o)
  pvpPage(pc, o, "battleground", 1157)
end)
Scenes.add("compendium-pvp-empty", "the PvP page with no answer from the game (every number of the band \"no data yet\")", function(pc, o)
  pvpPage(pc, o, "pvp", nil, { me = false })
end)

-- The dungeon and raid pages (M1-046, WikiDungeon.lua) over Kobold DB's real data, every part loaded. Compare with
-- docs/work/kobolds-compendium/prototype/tools/shots/dungeons_0.png (the list) and dungeons_1.png (Scholomance). The
-- client is stood in as knowing its own dungeon map tiles (bosslist_mock.lua's way); the stand-in draws no tile art.
local function dungeonPage(pc, o, kind, id, opts)
  opts = opts or {}
  local NS = Scenes.boot(pc, o, function(S)
    S.maps[1422] = { name = "Western Plaguelands", mapType = 3, parent = 1415 }
    S.maps[1443] = { name = "Desolace", mapType = 3, parent = 1414 }
    S.maps[1445] = { name = "Dustwallow Marsh", mapType = 3, parent = 1414 }
  end)
  rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
  rawset(_G, "GetFileIDFromPath", function() return 449591 end)
  local kdb = pc.kdb or pc.client.kdb
  kdb.load(true)
  for _, name in ipairs({ "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  local ci = rawget(_G, "C_Item")
  if type(ci) == "table" then
    ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
  end
  NS.WikiDungeon.forget()
  NS.WikiDungeon.resetScan()
  NS.WikiDungeon.forgetLand()
  NS.WikiDungeon.register()
  NS.Compendium.open(kind, id)
  if opts.picks then for k, v in pairs(opts.picks) do NS.Wiki.pick(k, v) end end
  local pumps = 0
  if not opts.loading then
    for _ = 1, 6000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
      pumps = pumps + 1
    end
  end
  pc.client.tick(1.5)
  if opts.scroll then
    local p = NS.Compendium.built.page
    if p and p.ScrollTo then p:ScrollTo(opts.scroll) end
  end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading) .. "; maps "
    .. tostring(v.maps and #v.maps)
  return NS
end
Scenes.add("compendium-dungeon-list", "Dungeons and raids (dungeons_0.png): 28 open dungeons by level, 3 open raids; Levels ~, Players, Zone, Door at, Bosses, Quests", function(pc, o)
  dungeonPage(pc, o, "dungeons")
end)
Scenes.add("compendium-dungeon-page", "Scholomance (m306, dungeons_1.png): the sub line, the Door line (Zone, At, Key or quest to enter no data yet, Lockout), the floor picker and the floor's picture with numbered boss marks, Bosses (No., Boss, Level, Place), the info box with the door's map", function(pc, o)
  dungeonPage(pc, o, "dungeon", "m306")
end)
Scenes.add("compendium-dungeon-lower", "Scholomance scrolled down: Drops a boss (5 lines each, show all), Boss fights (Health, Logged; abilities no data yet), Monsters, Quests inside", function(pc, o)
  dungeonPage(pc, o, "dungeon", "m306", { scroll = 700 })
end)
Scenes.add("compendium-dungeon-floor", "Maraudon on its floor 2 (picked): the floor picker with the bosses a floor", function(pc, o)
  dungeonPage(pc, o, "dungeon", "m280", { picks = { floor = "2" } })
end)
Scenes.add("compendium-dungeon-loading", "Blackrock Depths just opened: bosses as plain names, loading lines in the blocks still gathering", function(pc, o)
  dungeonPage(pc, o, "dungeon", "m242", { loading = true })
end)
Scenes.add("compendium-raid-onyxia", "Onyxia's Lair (m248): a raid, Weekly lockout (seen in game), one boss, the map", function(pc, o)
  dungeonPage(pc, o, "dungeon", "m248")
end)
Scenes.add("compendium-raid-hyjal", "Hyjal Summit (d16597): boss names and order only, no door, no map art (Map no data yet), levels and places no data yet", function(pc, o)
  dungeonPage(pc, o, "dungeon", "d16597")
end)

-- The quest page and the Quests section (M1-044, WikiQuest.lua) over Kobold DB's real data, every part loaded (the
-- Compendium part too unless said). Compare with docs/work/kobolds-compendium/prototype/tools/shots/quests_1.png (a quest),
-- quests_0.png (the table of a zone), quests_2.png (progress by zone), r_q2_chains.png (endgame chains).
local function questScene(pc, o, kind, id, variant, opts)
  opts = opts or {}
  local NS = Scenes.boot(pc, o)
  local kdb = pc.kdb or pc.client.kdb
  kdb.load(true)
  local parts = { "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
  if not opts.noPart then parts[#parts + 1] = "KoboldDB_Compendium" end
  for _, name in ipairs(parts) do
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  local ci = rawget(_G, "C_Item")
  if type(ci) == "table" then
    ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
  end
  if opts.side then NS.env().side = opts.side end
  NS.Compendium.open(kind, id, variant)
  local pumps = 0
  if not opts.loading then
    for _ = 1, 6000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
      pumps = pumps + 1
    end
    pc.client.tick(1.5)
  end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading)
  return NS
end
Scenes.add("compendium-quest-page", "the real quest page of Scarlet Diversions (5096) for a Horde character: sub line, lead, rewards, Objectives with the quest items, Where it is taken, Getting there, Candle's chain, Quest text, Other quests from the giver; the info box with the giver's map, Quest, People, Chain (quests_1.png)", function(pc, o)
  questScene(pc, o, "quest", 5096, nil, { side = "H" })
end)
Scenes.add("compendium-quest-choices", "the real quest page of Wolves Across the Border (33): reward choices as item rows with icons, the item objective with its count from the game's own record (8 x, G), Comes from", function(pc, o)
  questScene(pc, o, "quest", 33, nil, { side = "A" })
end)
Scenes.add("compendium-quest-class", "the real quest page of A Lesson to Learn (26), a druid quest: the Class row in the info box", function(pc, o)
  questScene(pc, o, "quest", 26, nil, { side = "A" })
end)
Scenes.add("compendium-quest-loading", "the quest page of Scarlet Diversions just opened without the Compendium part's ready-made lists: Other quests from the giver gathering (a quiet loading line)", function(pc, o)
  questScene(pc, o, "quest", 5096, nil, { side = "H", noPart = true, loading = true })
end)
Scenes.add("compendium-quest-empty", "a quest id not in the data (999999): \"Not in the database\"", function(pc, o)
  questScene(pc, o, "quest", 999999)
end)
Scenes.add("compendium-quests-table", "the Quests table of Western Plaguelands (variant m1422) for the Horde: the filter pickers, the count, the table with its columns (quests_0.png)", function(pc, o)
  questScene(pc, o, "quests", nil, "m1422", { side = "H" })
end)
Scenes.add("compendium-quests-progress", "Quest progress by zone for the Horde: levels 40 to 60, grouped, quests, log, ready, places (quests_2.png)", function(pc, o)
  questScene(pc, o, "questProgress", nil, "zone", { side = "H" })
end)
Scenes.add("compendium-quests-chains", "Quest progress, the endgame chains for the Horde: Keys, Gear and mounts, Story (r_q2_chains.png)", function(pc, o)
  questScene(pc, o, "questProgress", nil, "chains", { side = "H" })
end)

-- The profession pages (M1-045, WikiProf.lua): the real Kobold DB parts (the Compendium part too, unless opts.noPart),
-- a character with Enchanting 300, Tailoring 300, First Aid 300 and Cooking 225, standing in The Barrens (1413).
local function profScene(pc, o, kind, id, variant, opts)
  opts = opts or {}
  local NS = Scenes.boot(pc, o)
  local kdb = pc.kdb or pc.client.kdb
  kdb.load(true)
  local parts = { "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
  if not opts.noPart then parts[#parts + 1] = "KoboldDB_Compendium" end
  for _, name in ipairs(parts) do
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  local ci = rawget(_G, "C_Item")
  if type(ci) == "table" then
    ci.GetItemQualityColor = function(q) local c = NS.Skin.QUALITY[q] or NS.Skin.QUALITY[1] return c[1], c[2], c[3] end
  end
  local env = NS.env()
  if type(env) == "table" then
    env.skill, env.skillAll, env.map = { [333] = 300, [197] = 300, [129] = 300, [185] = 225 }, true, 1413
  end
  NS.WikiProfData.reset()
  NS.Compendium.open(kind, id, variant)
  if opts.picks then for k, v in pairs(opts.picks) do NS.Wiki.pick(k, v) end end
  local pumps = 0
  if not opts.loading then
    for _ = 1, 6000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
      pumps = pumps + 1
    end
    pc.client.tick(1.5)
  end
  if opts.scroll then NS.Compendium.built.page:ScrollTo(opts.scroll) end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading) .. "; maps " .. #(v.maps or {})
  return NS
end
Scenes.add("compendium-profs", "the Professions landing: Your professions (Enchanting and Tailoring 300, the secondaries), All professions grouped Crafting, Gathering, Secondary with the counts and learned marks (profs_0.png)", function(pc, o)
  profScene(pc, o, "profs")
end)
Scenes.add("compendium-profession-page", "the real profession page of Enchanting (333): lead, fact line, Recipes by skill, Materials, the info box Profession (profs_1.png)", function(pc, o)
  profScene(pc, o, "profession", 333)
end)
Scenes.add("compendium-profession-trainers", "Enchanting scrolled to its Trainers: the zone tool (All zones, My zone), trainer, where, level, faction, recipes, up to skill", function(pc, o)
  profScene(pc, o, "profession", 333, nil, { scroll = 420 })
end)
Scenes.add("compendium-profession-gather", "the real gathering page of Herbalism (182): What it gathers, By zone with the zone tool, the info box with Skill to gather ~ (profs_2.png)", function(pc, o)
  profScene(pc, o, "profession", 182)
end)
Scenes.add("compendium-profession-zone", "Herbalism with My zone picked (The Barrens): its nodes and the zone's map (a click: Show on map)", function(pc, o)
  profScene(pc, o, "profession", 182, "@1413", { scroll = 330 })
end)
Scenes.add("compendium-profession-recipes", "the recipes page of Enchanting: the Learned from picker, Learn / Yellow / Grey in their colours, Makes, Materials, Learned from (profs_3.png)", function(pc, o)
  profScene(pc, o, "profession", 333, "recipes")
end)
Scenes.add("compendium-profession-nodes", "every Herbalism node: Node, Skill ~, Found in, Gives, Places; the unnamed nodes last (profs_4.png)", function(pc, o)
  profScene(pc, o, "profession", 182, "nodes")
end)
Scenes.add("compendium-profession-skinning", "every Skinning creature: Creature, Level, Found in, Gives with the chance and its mark", function(pc, o)
  profScene(pc, o, "profession", 393, "nodes")
end)
Scenes.add("compendium-profession-empty", "Herbalism without the Compendium part: the blocks it fills say no data yet", function(pc, o)
  profScene(pc, o, "profession", 182, nil, { noPart = true })
end)
Scenes.add("compendium-profession-loading", "Enchanting just opened: the quiet loading lines while its facts are read", function(pc, o)
  profScene(pc, o, "profession", 333, nil, { loading = true })
end)

-- The class and race pages (M1-049, WikiClass.lua) over Kobold DB's real data with the Compendium part. The stand-in
-- client names no spell: the scenes hand it the prototype's spell names (tests/lua/wikiclass_expect.lua), as the game
-- would name them. Compare with docs/work/kobolds-compendium/prototype/tools/shots/classes_0.png, classes_1.png,
-- classes_2.png, cl_talents.png.
local classNames
local function classScene(pc, o, kind, id, tab, picks, opts)
  opts = opts or {}
  local NS = realPage(pc, o, kind, id, { compendium = not opts.noPart, loading = true })
  if not classNames then
    local dir = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
    local okE, e = pcall(dofile, dir .. "wikiclass_expect.lua")
    classNames = okE and type(e) == "table" and e.names or {}
  end
  local CS = rawget(_G, "C_Spell")
  if type(CS) ~= "table" then CS = {} _G.C_Spell = CS end
  CS.GetSpellName = function(i) return classNames[i] end
  if tab then NS.Wiki.setTab(tab) end
  for k, v in pairs(picks or {}) do NS.Wiki.pick(k, v) end
  local pumps = 0
  if not opts.loading then
    for _ = 1, 4000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
      pumps = pumps + 1
    end
    NS.Wiki.refresh()
    pc.client.tick(1.5)
  end
  if opts.scroll then NS.Compendium.built.page:ScrollTo(opts.scroll) end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading) .. "; grids "
    .. #(v.grids or {})
  return NS
end
Scenes.add("compendium-classes", "the Classes and races landing: the Classes | Races picker, Resource, the nine classes with resource, talent trees, talents, spells, lessons, trainers (classes_0.png)", function(pc, o)
  classScene(pc, o, "classes", nil)
end)
Scenes.add("compendium-races", "the landing on Races: Side picker, Horde and Alliance groups, starts at level, classes, racial traits, starts in ~ (cl_races.png, r_cl0_races.png)", function(pc, o)
  classScene(pc, o, "classes", nil, nil, { view = "races" })
end)
Scenes.add("compendium-class-page", "the real Mage page (8): tabs in the header, the lead, Spells its trainers teach, the info box (class, learning, ids) (classes_1.png)", function(pc, o)
  classScene(pc, o, "class", 8)
end)
Scenes.add("compendium-class-spells", "the Mage's Spells tab: the level picker, lessons grouped by level band, fee with its mark (cl_spells.png)", function(pc, o)
  classScene(pc, o, "class", 8, "spells")
end)
Scenes.add("compendium-class-talents", "the Mage's Talents tab: the tree picker, the grid of icons with ranks, the talent list (cl_talents.png, r_cl1_tal.png)", function(pc, o)
  classScene(pc, o, "class", 8, "talents", { tal = 75 })
end)
Scenes.add("compendium-class-trainers", "the Druid's Trainers tab grouped by side, one trainer's lessons opened (cl_druid_trn.png)", function(pc, o)
  classScene(pc, o, "class", 11, "trainers", { trn = 3033 })
end)
Scenes.add("compendium-class-quests", "the Paladin's Quests tab: level, quest, zone or quest log, side; show all (cl_pal_q.png, cl_quests.png)", function(pc, o)
  classScene(pc, o, "class", 2, "quests")
end)
Scenes.add("compendium-class-items", "the Warlock's Items tab: item in its quality colour, kind, item level, requires level (c_wl_it.png)", function(pc, o)
  classScene(pc, o, "class", 9, "items")
end)
Scenes.add("compendium-class-shaman", "the Shaman's Overview: Weapons without Dual Wield (the owner's ruling)", function(pc, o)
  classScene(pc, o, "class", 7)
end)
Scenes.add("compendium-race-page", "the real Undead page (5): lead, Racial traits, Classes, Other races of the Horde, the info box with the starting zone ~ (classes_2.png)", function(pc, o)
  classScene(pc, o, "race", 5)
end)
Scenes.add("compendium-race-bad", "a race that is not playable in Forever (Goblin, 9): Not in the database, no data yet (cl_badrace.png)", function(pc, o)
  classScene(pc, o, "race", 9)
end)
Scenes.add("compendium-class-nopart", "the Mage page without the Compendium part: the page says the part is not installed", function(pc, o)
  classScene(pc, o, "class", 8, nil, nil, { noPart = true })
end)
Scenes.add("compendium-class-loading", "the Mage's Quests tab just opened: the quiet loading line while the class quests are read", function(pc, o)
  classScene(pc, o, "class", 8, "quests", nil, { loading = true })
end)

-- The place pages (M1-043, WikiPlace.lua) over Kobold DB's real data, every part loaded (the Compendium part too
-- unless said). Compare with docs/work/kobolds-compendium/prototype/tools/shots/places_0.png (the atlas),
-- places_1.png (a zone), places_2.png / pl_c1422.png (a town).
local function placeScene(pc, o, id, variant, opts)
  opts = opts or {}
  local NS = Scenes.boot(pc, o, function(S)
    S.maps[1422] = { name = "Western Plaguelands", mapType = 3, parent = 1415 }
    S.maps[1413] = { name = "The Barrens", mapType = 3, parent = 1414 }
    S.maps[1454] = { name = "Orgrimmar", mapType = 3, parent = 1414 }
  end)
  rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })
  rawset(_G, "GetFileIDFromPath", function() return 449591 end)
  local kdb = pc.kdb or pc.client.kdb
  kdb.load(true)
  local parts = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text" }
  if not opts.noPart then parts[#parts + 1] = "KoboldDB_Compendium" end
  for _, name in ipairs(parts) do
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  NS.WikiPlaceData.reset()
  NS.Compendium.open("place", id, variant, opts.tab)
  local pumps = 0
  if not opts.loading then
    for _ = 1, 6000 do
      if not NS.Wiki.work() then break end
      NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
      pumps = pumps + 1
    end
  end
  pc.client.tick(1.5)
  if opts.scroll then
    local p = NS.Compendium.built.page
    if p and p.ScrollTo then p:ScrollTo(opts.scroll) end
  end
  o.window = NS.Compendium.frame()
  local v = NS.Compendium.built.page.view
  o.note = compNote(NS) .. "; pumps " .. pumps .. "; loading lines " .. tostring(v.loading)
  return NS
end
Scenes.add("compendium-place-zone", "the zone page of Western Plaguelands (1422, places_1.png): sub line, lead, the tabs (Places first), the info box with the map thumbnail, The zone (Side and Neighbours no data yet), Flight points, Dungeons", function(pc, o)
  placeScene(pc, o, 1422)
end)
Scenes.add("compendium-place-creatures", "The Barrens' Creatures tab: level, side, spawns here, a creature known by name only", function(pc, o)
  placeScene(pc, o, 1413, nil, { tab = "creatures" })
end)
Scenes.add("compendium-place-gather", "Western Plaguelands' Gathering tab: herbs and ore by skill (~), what each gives", function(pc, o)
  placeScene(pc, o, 1422, nil, { tab = "gather" })
end)
Scenes.add("compendium-place-town", "the town page of The Crossroads (1413, pl_c1422.png / places_2.png): Who is here (People, Monsters), Quests given here, Flights from here with the measured time and C, the info box The place and Services", function(pc, o)
  placeScene(pc, o, 1413, "The Crossroads")
end)
Scenes.add("compendium-place-city", "the zone page of Orgrimmar (1454): a city, its level range worked out from its quests (~ 33 to 60, the prototype's)", function(pc, o)
  placeScene(pc, o, 1454)
end)
Scenes.add("compendium-place-atlas", "the Places landing (places_0.png): the continent map with its picker and a mark a zone (name and range on hover), the zone panel or the counts, Zones by level, Zones of Eastern Kingdoms, Towns", function(pc, o)
  placeScene(pc, o, 1415)
end)
Scenes.add("compendium-place-loading", "The Barrens just opened: the Places tab drawn, the creature tabs still reading (quiet loading)", function(pc, o)
  placeScene(pc, o, 1413, nil, { loading = true, tab = "creatures" })
end)
Scenes.add("compendium-place-nopart", "The Crossroads without the Compendium part: who is here by the rough rule, flight times no data yet", function(pc, o)
  placeScene(pc, o, 1413, "The Crossroads", { noPart = true })
end)

-- fix round M1-048: Alterac Valley's page: People with who stands inside the battleground (Grunnda Wolfheart <Frostwolf
-- Supply Officer> first, the prototype's pvp_1_1459.png), Goods of the Horde's first seller in item order
Scenes.add("compendium-pvp-av", "the battleground page of Alterac Valley (1, pvp_1_1459.png): People with the sellers standing inside (Grunnda Wolfheart first), Goods of the picked seller in the prototype's order, Quests", function(pc, o)
  pvpPage(pc, o, "battleground", 1)
end)

-- fix round M1-046: the boss page (dungeons_2.png) and the Loot page (dungeons_3.png), variants of the dungeon page
local function dungeonVariant(pc, o, id, variant, opts)
  opts = opts or {}
  local NS = dungeonPage(pc, o, "dungeon", id, { loading = true })
  NS.Compendium.open("dungeon", id, variant)
  if opts.picks then for k, v in pairs(opts.picks) do NS.Wiki.pick(k, v) end end
  local pumps = 0
  for _ = 1, 6000 do
    if not NS.Wiki.work() then break end
    NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
    pumps = pumps + 1
  end
  pc.client.tick(1.5)
  if opts.scroll then
    local p = NS.Compendium.built.page
    if p and p.ScrollTo then p:ScrollTo(opts.scroll) end
  end
  o.window = NS.Compendium.frame()
  o.note = tostring(o.note) .. "; variant " .. variant .. ", pumps " .. pumps
end
Scenes.add("compendium-dungeon-boss", "the boss page of Darkmaster Gandling (m306 boss:2801, dungeons_2.png): the lead, his floor with his mark alone, Abilities, Drops; the info box Boss (Creature a link) and Fight", function(pc, o)
  dungeonVariant(pc, o, "m306", "boss:2801")
end)
Scenes.add("compendium-dungeon-boss-lower", "Gandling's boss page scrolled down: Drops, the bosses before and after, the loot link", function(pc, o)
  dungeonVariant(pc, o, "m306", "boss:2801", { scroll = 500 })
end)
Scenes.add("compendium-dungeon-loot", "Scholomance loot (m306 loot, dungeons_3.png): the armour and slot pickers, every boss's drops (Item, Slot, Type, Armour, DPS, Chance), the box of bosses and monsters", function(pc, o)
  dungeonVariant(pc, o, "m306", "loot")
end)
Scenes.add("compendium-dungeon-loot-feet", "Scholomance loot, slot Feet and Plate picked: the filters, groups cut to what matches", function(pc, o)
  dungeonVariant(pc, o, "m306", "loot", { picks = { slot = "Feet", arm = "Plate" } })
end)
-- the Compendium part's fifth round (M1-053): chests. Blackrock Depths' Loot page with the box's Chests (chestsIn),
-- one chest picked (Heart of the Mountain), and The Seven's boss page with its chest's group (bossChests)
Scenes.add("compendium-dungeon-loot-chest", "Blackrock Depths loot, the chest Heart of the Mountain picked (loot:o165554): its drops, the box's Chests listed by name", function(pc, o)
  dungeonVariant(pc, o, "m242", "loot:o165554")
end)
Scenes.add("compendium-dungeon-boss-chest", "The Seven's boss page (Blackrock Depths, boss:243): Drops with the group of the chest its loot is in", function(pc, o)
  dungeonVariant(pc, o, "m242", "boss:243")
end)
-- fix round M1-043: the atlas scrolled to Zones by level (a group a band of ten levels) and Zones of, with the cities'
-- ranges from their quests; Deadwind Pass (1430: no zone record, its page from what the parts hold)
Scenes.add("compendium-place-atlas-chart", "the atlas scrolled down (places_0.png's right column): the zone panel, Zones by level grouped by band, Zones of Eastern Kingdoms (Stormwind City ~ 20 to 60 from its quests)", function(pc, o)
  placeScene(pc, o, 1415, nil, { scroll = 560 })
end)
Scenes.add("compendium-place-bare", "Deadwind Pass (1430): a map no zone record names, its page from the parts (creatures, places, gathering), no quests", function(pc, o)
  placeScene(pc, o, 1430)
end)
-- fix round of the wiring review (M1-053): one player count on a dungeon page; a town the data places nobody in
Scenes.add("compendium-dungeon-deadmines", "The Deadmines (m291): 5 players in the sub line, the lead and the info box, the same as the Lockout line's \"No lockout (5 players)\" (the map's cap of 10 is not shown)", function(pc, o)
  dungeonPage(pc, o, "dungeon", "m291")
end)
Scenes.add("compendium-place-town-empty", "the town page of Goldshire (Elwynn, area 87): no hub in the data; its people from the part's areaPeople and Stands at from its areaPoint when the part ships them (part 2026121307 does), else Who is here and Services say no data yet (the prototype's)", function(pc, o)
  placeScene(pc, o, 1429, "Goldshire")
end)

-- M1-050: the Compendium's home page (the prototype's Home A, tools/shots/home_0.png) and its search with filter keys
-- (search_0.png / r_search.png): the doors with their counts from the real parts; a filtered search's chips line and
-- the prototype's groups
Scenes.add("compendium-home", "the Compendium's home page (home_0.png): nine picture doors three by three, each a loading screen or a row of the game's icons, its badge, title and line, and the count read from the parts (the prototype has no counts)", function(pc, o)
  local NS = realPage(pc, o, "home", nil, { compendium = true })
  local v = NS.Compendium.built.page.view
  local parts = {}
  for _, d in ipairs(v.doors or {}) do parts[#parts + 1] = d.title .. " (" .. tostring(d.countText) .. ")" end
  o.note = o.note .. "; doors " .. table.concat(parts, ", ")
end)
local function compSearchScene(pc, o, text)
  local kdb = pc.kdb or pc.client.kdb
  local function part(name)
    for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
      local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
      if chunk then pcall(chunk, name, {}) end
    end
  end
  return searchScene(pc, o, text, nil, function(NS)
    kdb.load(true)
    for _, n in ipairs({ "KoboldDB_Items", "KoboldDB_World", "KoboldDB_Crafts", "KoboldDB_Compendium" }) do part(n) end
    NS.SearchView.fromCompendium(text)      -- handed on by the Compendium's box: its search, filters and all
  end)
end
Scenes.add("compendium-search-filtered", "the Compendium's search with filter keys (search_0.png): kind:item quality:epic slot:back; the chips line first (Kind is Item, Quality is Epic, Slot is Back), then Items and gear only", function(pc, o)
  compSearchScene(pc, o, "kind:item quality:epic slot:back")
end)
Scenes.add("compendium-search-groups", "the Compendium's search for \"dawn\" (r_search.png): the prototype's groups in its order, NPCs and monsters, Items and gear, Quests, Factions (Argent Dawn, a click opens its page)", function(pc, o)
  compSearchScene(pc, o, "dawn")
end)
Scenes.add("compendium-search-levels", "the Compendium's search kind:creature level:58-60 rank:elite zone:\"Western Plaguelands\": the chips line, NPCs and monsters only, each with its level", function(pc, o)
  compSearchScene(pc, o, 'kind:creature level:58-60 rank:elite zone:"Western Plaguelands"')
end)
-- second review (M1-050): the Compendium lists both sides' quests; the other side's say so first on their right
Scenes.add("compendium-search-sides", "the Compendium's search kind:quest level:10 for a Horde character: both sides' quests, the Alliance's with \"Alliance\" first on the row's right (search.js what()), the Horde's with no side word", function(pc, o)
  local NS = compSearchScene(pc, o, "kind:quest level:10")
  local n, marked = 0, 0
  for _, l in ipairs(NS.SearchView.view.lines) do
    if l.kind == "quest" then
      n = n + 1
      if tostring(l.right):find("^Alliance ") or tostring(l.right):find("^Horde ") then marked = marked + 1 end
    end
  end
  o.note = o.note .. "; " .. marked .. " of " .. n .. " quest lines say the other side"
end)

-- ---- the hub's scene files (the one window, slice S00, 2026-12-13; notes/hub.md "Pictures") -----------------------
-- Each slice of the hub keeps its scenes in a file of its own, tests/lua/hub_<name>_scenes.lua, so no two builders
-- edit this file. Such a file is a chunk that either calls Scenes.add itself (it is handed Scenes as its argument:
-- `local Scenes = ...`) or returns a function taking Scenes; both work:
--   return function(Scenes)
--     Scenes.add("hub-my-scene", "what it shows", function(pc, o) local NS = Scenes.boot(pc, o) ... end)
--   end
-- Scenes.loadHub([dir]) runs every hub_*_scenes.lua of that folder (this file's own by default), in name order:
-- the folder is listed (dir /b or ls), and the names the build plan gives are tried as well, so a missing listing
-- loses none of them. A file that is not there is skipped. A file that fails to load or run, and a scene name used
-- twice (the second is not added), is said on stderr, kept in Scenes.hubErrors, AND becomes a scene of its own,
-- "hub-scenes-error-<n>", that fails when it is run: tests/py/test_picture.py runs every listed scene, so a broken
-- scene file fails the picture test loudly instead of dropping out of the list. The other scenes still work.
-- -> the names loaded, the errors
-- The helpers a hub scene may want are fields of Scenes: boot, character (above), the local ones below, and for the
-- hub: Scenes.HUB_SCREEN (every hub scene sets o.screen = Scenes.HUB_SCREEN before it boots: the mock-up picture's
-- own size, one unit a pixel) and Scenes.hubBox(NS, key [, name]) (a stand-alone box where that part sits in
-- hub_0.png, so the whole mock-up picture can be laid under the scene).
Scenes.openWindow, Scenes.wholeBoot, Scenes.wikiBox = openWindow, wholeBoot, wikiBox
Scenes.openCompendium, Scenes.realPage = openCompendium, realPage
Scenes.HUB_SCREEN = { w = 1360, h = 880, scale = 1 }
Scenes.HUB_AT = { x = 80, y = 60 }       -- the 1200 x 740 window's top left in hub_0.png
-- key: "bar" | "map" | "shelf" | "side" (NS.Hub.rects at the mock-up's size; the 1 px border is the window's own, so
-- the bar's box is at 81, 61 and 1198 wide). -> the box (painted with the hub's ground colour), its rectangle
function Scenes.hubBox(NS, key, name)
  local K, Hub = NS.Skin, NS.Hub
  local r = Hub.rects(Hub.SIZE.w, Hub.SIZE.h)[key]
  if type(r) ~= "table" then error("Scenes.hubBox: no part of the hub is called " .. tostring(key)) end
  local box = CreateFrame("Frame", name, UIParent)
  box:SetSize(r.w, r.h)
  box:SetPoint("TOPLEFT", UIParent, "TOPLEFT", Scenes.HUB_AT.x + r.x, -(Scenes.HUB_AT.y + r.y))
  K.rect(box, K.C.hubWin, "BACKGROUND"):SetAllPoints(box)
  return box, r
end
Scenes.HUB_FILES = { "bar", "cards", "dungeon", "mapclick", "maptools", "marksmenu", "picks", "quest", "seam", "shelf",
  "showonmap", "sidepage", "suggest", "whole", "wiki" }
Scenes.hubFiles, Scenes.hubErrors = {}, {}
local function hubListing(dir)
  local found = {}
  if type(io.popen) ~= "function" then return found end
  local windows = package.config:sub(1, 1) == "\\"
  local cmd
  if windows then
    cmd = 'dir /b "' .. (dir .. "hub_*_scenes.lua"):gsub("/", "\\") .. '" 2>nul'
  else
    cmd = 'ls -1 "' .. dir .. '"hub_*_scenes.lua 2>/dev/null'
  end
  local ok, p = pcall(io.popen, cmd)
  if not ok or not p then return found end
  for line in p:lines() do
    local name = line:gsub("\r", ""):match("(hub_[%w_%-]+_scenes%.lua)$")
    if name then found[#found + 1] = name end
  end
  pcall(p.close, p)
  return found
end
function Scenes.loadHub(dir)
  dir = dir or here
  if not dir:find("[/\\]$") then dir = dir .. "/" end
  local names, seen = {}, {}
  local function want(name) if not seen[name] then seen[name] = true names[#names + 1] = name end end
  for _, name in ipairs(hubListing(dir)) do want(name) end
  for _, key in ipairs(Scenes.HUB_FILES) do want("hub_" .. key .. "_scenes.lua") end
  table.sort(names)
  local loaded, errors = {}, {}
  local realAdd = Scenes.add
  local function failed(name, text)
    local e = { file = name, err = tostring(text) }
    errors[#errors + 1] = e
    Scenes.hubErrors[#Scenes.hubErrors + 1] = e
    io.stderr:write("picture_scenes: " .. name .. ": " .. e.err .. "\n")
    local said = name .. ": " .. e.err
    e.scene = "hub-scenes-error-" .. #Scenes.hubErrors
    realAdd(e.scene, "NOT A PICTURE: a hub scene file is broken (" .. said:gsub("%s+", " ") .. ")", function() error(said, 0) end)
  end
  for _, name in ipairs(names) do
    local h = io.open(dir .. name, "r")
    if h then
      h:close()
      Scenes.add = function(scene, about, fn)          -- a scene name used twice: the first stays, the file is told
        if Scenes.by[scene] then failed(name, "the scene name " .. tostring(scene) .. " is used twice") return end
        realAdd(scene, about, fn)
      end
      local chunk, err = loadfile(dir .. name)
      local ok, res = false, err
      if chunk then
        ok, res = pcall(chunk, Scenes)
        if ok and type(res) == "function" then ok, res = pcall(res, Scenes) end
      end
      Scenes.add = realAdd
      if ok then
        loaded[#loaded + 1] = name
        Scenes.hubFiles[#Scenes.hubFiles + 1] = name
      else
        failed(name, "did not load: " .. tostring(res))
      end
    end
  end
  return loaded, errors
end
Scenes.loadHub()

if arg and arg[0] and arg[0]:find("picture_scenes%.lua$") then
  os.exit(Scenes.main(arg))
end
return Scenes
