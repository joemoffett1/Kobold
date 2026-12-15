-- See it on the map (slice S13, ticket M1-072, 2026-12-14; notes/hub-picks.md): HubPicks.lua and the shelf's
-- "Showing: ... · show all" line in the whole addon on the shared stand-in client, the real data, the real window, the
-- hub on. A Monsters row picked: its spawn points drawn on OUR map (one layer, "hubPick"), under the quest marks,
-- taking no mouse, placed again on zoom; a Gathering row: its nodes; "Show on map" with a page's layer ("prof:182"):
-- every herb node of the zone, also with no row on the shelf; more than 300: 300 drawn, the rest said in words (the
-- line, the shelf's note through the merger's line, here applied as a stand-in); "show all", a zone change, a wiki
-- page, the window closed; the hub off: nothing made. The worst zone (The Barrens) measured. NOT seen in game.
--   luajit tests/lua/hubpicks_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
client.install(S)
_G.KC_WIDGET_LEVELS = true
_G.UISpecialFrames = {}
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end

-- every texture made is counted (the dots are textures on the layer's holder, never frames)
local made = 0
local CF = _G.CreateFrame
-- frame levels answered as window_mock.lua and wikimap_mock.lua do: the level set on a frame of ours, else 3
_G.CreateFrame = function(...)
  made = made + 1
  local fr = CF(...)
  if type(fr) == "table" then fr.GetFrameLevel = function(self) return rawget(self, "frameLevel") or 3 end end
  return fr
end
local function say(text) io.write(text, "\n") end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HS, HSD, HP = NS.Window, NS.Hub, NS.HubShelf, NS.HubShelfData, NS.HubPicks
local st = W.state
local kdb = client.kdb
kdb.load(true)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end

local function isTable(x) return type(x) == "table" end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function slotFrame(k) local b = W.built() local r = b and b.hub and b.hub.slots[k] return r and r.frame end
local function shelfView() local f = slotFrame("shelf") return f and HS.view(f) end
local function layer() for _, L in ipairs(W.layers()) do if L.key == HP.KEY then return L end end end
local function shownDots()
  local n = 0
  for _, d in ipairs(HP.dots()) do if d.rim.shown and d.disc.shown then n = n + 1 end end
  return n
end
local function ms(fn)
  local t0 = os.clock()
  fn()
  return (os.clock() - t0) * 1000
end

-- ============================================================ the file is filled; nothing made at load
ok(HP.STUB == nil, "HubPicks.lua is no stub any more (STUB removed)")
ok(layer() == nil, "at load: no map layer registered")
eq(#HP.dots(), 0, "at load: not one dot made")
eq(HP.cap(), NS.Marks.CAP, "the cap is the marks' own (Marks.CAP)")
eq(HP.cap(), 300, "Marks.CAP is 300")

-- ============================================================ the hub off: nothing of ours made or drawn
do
  S.map = 1413
  client.fire("ZONE_CHANGED_NEW_AREA")
  client.slash("")                                -- the window, hub off
  frames(1.0)                                     -- settled: the neighbours' marks drawn (a slice a frame)
  local m0 = made
  H.select({ kind = "creature", id = 1, name = "Made-up Boar", at = { zone = st.zone, points = { { 40, 40 }, { 50, 50 } } } })
  frames(0.2)
  ok(layer() == nil and not HP.registered(), "the hub off: a pick registers no layer")
  eq(#HP.dots(), 0, "the hub off: no dot made")
  eq(made, m0, "the hub off: no frame made by a pick")
  eq(HP.note(st.zone), nil, "the hub off: no note")
  ok(not HP.showLayer({ zone = st.zone, map = 1413, layer = "prof:182" }), "the hub off: Show on map's layer does nothing")
  eq(HP.log.heard, 0, "the hub off: the pick's news was not acted on")
  H.select(nil)
  W.toggle(false)
  frames(0.1)
end

-- ============================================================ hub on, The Barrens, a Monsters row pressed
client.slash("hub on")
S.map = 1413
client.fire("ZONE_CHANGED_NEW_AREA")
client.slash("")
for _ = 1, 800 do if not HSD.step() then break end end
frames(0.2)
ok(W.hubShown() and H.where() == "hub", "the hub shows, The Barrens (" .. tostring(st.zone) .. ")")
ok(layer() == nil, "the hub on, nothing picked: still no layer")

H.setTab("mob")
frames(0.1)
local mob = HSD.model(st, NS.env(), "mob")
local most, mostN, second = nil, 0, nil
for _, r in ipairs(mob.rows) do
  local n = r.at and #r.at.points or 0
  if n > mostN then most, mostN = r, n end
end
for _, r in ipairs(mob.rows) do
  local n = r.at and #r.at.points or 0
  if n > 5 and n < 60 and not second then second = r end
end
ok(most ~= nil, "The Barrens' Monsters tab: " .. #mob.rows .. " rows; the most spawns: " .. tostring(most and most.name)
  .. ", " .. mostN .. " places")
say(("MEASURE The Barrens: %d monsters; the most spawns %s (%d places)"):format(#mob.rows, tostring(most and most.name), mostN))

-- a monster with a few dozen places: every one drawn
local shelf = slotFrame("shelf")
ok(second ~= nil, "a monster with 6 to 59 places: " .. tostring(second and second.name))
-- (Bodies, 2026-12-14) the Monsters tab is its own body (tiles, HubTabMonsters.lua): a pick goes through the body's
-- own path, HubShelf.pickFromBody, as a tile's click does
local mobBody = shelfView().bodyFrame
ok(shelfView().body == "mob" and mobBody ~= nil and shelfView().bodyShown, "the Monsters tab shows its own body (tiles)")
ok(HS.pickFromBody(mobBody, second), "a pick from the Monsters body is taken")
frames(0.1)
local L = layer()
ok(L ~= nil and HP.registered(), "a monster picked with the hub on: the layer \"hubPick\" is registered")
local n2 = #second.at.points
eq(HP.view.drawn, n2, "every one of its " .. n2 .. " places drawn")
eq(HP.view.zone, st.zone, "on the zone the map shows")
eq(shownDots(), HP.view.onMap, "the dots shown are the places on the map (" .. HP.view.onMap .. ")")
eq(HP.view.ink, "hubRed", "a monster's dots are red (the mock-up's .dot)")
ok(L.holder and L.holder.mouse == false, "the layer's holder takes no mouse: a dot never takes a map click")
local mkLevel = W.built().marks:GetFrameLevel()
local hl = L.holder and L.holder:GetFrameLevel()
eq(L.level, -1, "the layer's level is -1 over the marks' frame (the marks are +1 .. +201): UNDER the quest marks")
ok(type(mkLevel) == "number" and hl == mkLevel - 1 and L.levelAt == mkLevel - 1,
  "the holder's level is under the first mark's (holder " .. tostring(hl) .. ", marks' frame " .. tostring(mkLevel) .. ")")
local d1 = HP.dots()[1]
ok(d1 and d1.rim.texture == HP.ART and d1.disc.texture == HP.ART and d1.rim.width == 9 and d1.disc.width == 7,
  "a dot: our round dot, a 9 rim and a 7 disc")
ok(d1 and d1.rim.kind == "Texture", "a dot is a texture, not a frame (nothing of it takes the mouse)")
-- each dot where the map puts that place
do
  local ctx = W.layerCtx()
  local right, n = 0, 0
  for i, p in ipairs(second.at.points) do
    local px, py = ctx.toPixel(p[1] / 100, p[2] / 100)
    local d = HP.dots()[i]
    n = n + 1
    if d and d.rim.point and d.rim.point[1] == "CENTER" and d.rim.point[2] == L.holder and d.rim.point[4] == px and d.rim.point[5] == -py then right = right + 1 end
  end
  eq(right, n, "each dot is centred where the map puts its place (" .. right .. " of " .. n .. ")")
end

-- the line over the table
local sv = shelfView()
ok(sv.showing and sv.showing.name == second.name, "the shelf says \"Showing: " .. tostring(sv.showing and sv.showing.name) .. "\"")
eq(sv.showing and sv.showing.count, n2 .. " places", "and how many places")
eq(sv.showing and sv.showing.ink, "hubRed", "with the dot's colour")
ok(sv.showing and sv.showing.frame.shown, "the line is shown")
ok(sv.showing and sv.bodyBox and sv.bodyBox.y == sv.stripH + HS.SHOW_H and sv.bodyFrame.shown,
  "the Monsters body lies under the line's own band: " .. tostring(sv.bodyBox and sv.bodyBox.y))

-- zoom: placed again, still where the map puts each place
do
  local before = HP.log.places
  W.zoomTo(8, (second.at.points[1][1]) / 100, (second.at.points[1][2]) / 100)
  frames(0.1)
  ok(HP.log.places > before, "zoomed: the layer placed again")
  local ctx = W.layerCtx()
  local p = second.at.points[1]
  local px, py = ctx.toPixel(p[1] / 100, p[2] / 100)
  local d = HP.dots()[1]
  ok(px and d.rim.point and d.rim.point[4] == px and d.rim.point[5] == -py, "zoomed: the first dot follows its place")
  ok(d.rim.width == 9, "zoomed: the dot keeps its size")
  ok(HP.view.onMap < HP.view.drawn, "zoomed 8x: " .. HP.view.onMap .. " of " .. HP.view.drawn .. " on the part shown; the rest hidden")
  eq(shownDots(), HP.view.onMap, "only the ones on the part shown are shown")
  W.zoomTo(1, 0.5, 0.5)
  frames(0.1)
end

-- one placing a frame: a pick does not place the layer twice
do
  local before = HP.log.places
  HS.pickFromBody(mobBody, most)
  frames(0.05)
  local did = HP.log.places - before
  ok(did >= 1 and did <= 2, "another pick: the layer placed " .. did .. " time(s) (coalesced by the host)")
end

-- the worst monster of The Barrens
do
  local s = HP.of(most, st.zone)
  say(("MEASURE %s: %d places, %d drawn, placing %.2f ms (os.clock, the stand-in)"):format(most.name, s.total, s.drawn, HP.view.ms or -1))
  ok(s.drawn == math.min(s.total, 300), "the monster with the most spawns: " .. s.drawn .. " of " .. s.total .. " drawn")
end

-- ============================================================ more than 300: the cap said in words
do
  local pts = {}
  for i = 1, 1240 do pts[i] = { (i * 7) % 100, (i * 13) % 100 } end
  pts[1241] = { -1, -1 }                       -- the data's "place not known": not a place
  local big = { kind = "creature", id = 999001, name = "Made-up Swarm of a Very Long Name Indeed, Cut by Its Own Box", at = { zone = st.zone, points = pts } }
  H.select(big)
  frames(0.1)
  eq(HP.view.drawn, 300, "1,240 places: 300 drawn")
  ok(#HP.dots() <= 300, "never more than 300 dots made (" .. #HP.dots() .. ")")
  eq(HP.view.total, 1240, "the place not known is not counted")
  local other = HP.of({ kind = "creature", name = "Elsewhere", at = { zone = "m9999", points = { { 10, 10 } } } }, st.zone)
  ok(other.words == "not on this map" and other.drawn == 0, "a row of another map: nothing drawn, \"not on this map\"")
  local none = HP.of({ kind = "node", name = "Fish" }, st.zone)
  ok(none.words == "no place known" and none.drawn == 0, "a row with no places: \"no place known\"")
  local s = HP.of(big, st.zone)
  eq(s.words, "300 of 1,240 places", "the line's count says it")
  eq(HP.note(st.zone), "+940 more places than the map can show", "HubPicks.note: the rest in words")
  -- spread evenly: the 300 drawn are every k-th of all, from the first to near the last
  ok(s.points[1] == pts[1] and s.points[300] == pts[math.floor(299 * 1240 / 300) + 1], "the 300 are spread over all of them, not the first 300")
  sv = shelfView()
  eq(sv.showing and sv.showing.count, "300 of 1,240 places", "the shelf's line: 300 of 1,240 places")
  -- the name is cut by its own box between the dot and the count, never placed by a guessed width
  local nf = sv.showing.nameFs
  ok(nf.point and nf.point[1] == "RIGHT" and nf.point[2] == sv.showing.countFs and nf.point[3] == "LEFT",
    "the name's right edge is the count's own left edge: the name is cut by its box, never placed by a guessed width")
  local c = sv.showing.countFs
  ok(c.point and c.point[1] == "RIGHT" and c.point[2] == sv.showing.allFs and c.point[3] == "LEFT", "the count stands at \"show all\"'s own left edge")
  local a = sv.showing.allFs
  ok(a.point and a.point[1] == "RIGHT" and a.point[2] == sv.showing.frame, "\"show all\" at the line's right end")
  -- the line in HubShelfData.model that carries HubPicks.note into the shelf's note (merged 2026-12-14 by S26): the
  -- real one now, no stand-in
  W.slotDirty("shelf")
  frames(0.05)
  -- (Bodies, 2026-12-14) the Monsters tab draws its own body, whose foot line (under the last row of tiles) carries the
  -- model's note (HubTabMonstersData.foot): scrolled to the end, it says the rest
  NS.HubTabMonsters.scroll(mobBody, 999)
  local bv = NS.HubTabMonsters.view(mobBody)
  local foot = bv and bv.note
  ok(type(foot) == "string" and foot:find("+940 more places than the map can show", 1, true) ~= nil,
    "HubShelfData's own line: the Monsters body's foot line says the rest (" .. tostring(foot) .. ")")
  NS.HubTabMonsters.scroll(mobBody, -999)
end

-- ============================================================ "show all" clears it
do
  sv = shelfView()
  local rowsY = sv.bodyBox and sv.bodyBox.y            -- (Bodies) the Monsters tab's body, under the band
  sv.showing.all.scripts.OnClick(sv.showing.all, "LeftButton")
  frames(0.1)
  eq(H.selected(), nil, "\"show all\": the pick is cleared (Hub.select(nil))")
  eq(shownDots(), 0, "and the dots are gone")
  sv = shelfView()
  ok(sv.showing == nil, "the line is gone")
  eq(sv.bodyBox and sv.bodyBox.y, rowsY and rowsY - HS.SHOW_H, "the line gone: the body back up by its band")
end

-- ============================================================ a Gathering row: its nodes, green
do
  H.setTab("gath")
  frames(0.1)
  local g = HSD.model(st, NS.env(), "gath")
  local herb, worst = nil, nil
  for _, r in ipairs(g.rows) do
    if r.type == "Herb" and r.at then
      if not herb then herb = r end
      if not worst or #r.at.points > #worst.at.points then worst = r end
    end
  end
  ok(herb ~= nil, "The Barrens' Gathering tab has a herb with places: " .. tostring(herb and herb.name))
  HS.press(shelf, herb)
  frames(0.1)
  eq(H.selected(), herb, "a herb row pressed is the pick")
  eq(HP.view.ink, "hubGreen", "a herb's dots are green")
  eq(HP.view.drawn, math.min(#herb.at.points, 300), "its " .. #herb.at.points .. " nodes drawn")
  sv = shelfView()
  ok(sv.showing and sv.showing.name == herb.name and sv.showing.ink == "hubGreen", "Showing: " .. tostring(herb.name))
  local ore = nil
  for _, r in ipairs(g.rows) do if r.type == "Ore" and r.at and not ore then ore = r end end
  if ore then
    HS.press(shelf, ore)
    frames(0.1)
    eq(HP.view.ink, "hubOrange", "an ore's dots are orange (" .. ore.name .. ")")
  end
  say(("MEASURE The Barrens' herb with the most nodes: %s, %d"):format(tostring(worst and worst.name), worst and #worst.at.points or 0))
  H.select(nil)
  frames(0.05)
end

-- ============================================================ "Show on map" with a page's layer
-- The REAL merged lines (WikiMap.target carries spec.layer; Hub.showOnMap hands it to HubPicks.showLayer once): the
-- click on a gathering profession's zone map. showLayer is counted: one call a click.
do
  local WM = NS.WikiMap
  local realLayer, layerCalls = HP.showLayer, 0
  HP.showLayer = function(...) layerCalls = layerCalls + 1 return realLayer(...) end
  -- from another zone, with the window on a wiki page: the map opens on The Barrens with every herb node
  W.openZone("m1411")
  frames(0.1)
  H.go("profession", 182)
  frames(0.1)
  local spec
  local t0 = os.clock()
  local shown = WM.show({ zone = "The Barrens", map = 1413, layer = "prof:182", label = "The Barrens" })
  local took = (os.clock() - t0) * 1000
  frames(0.1)
  ok(shown, "Show on map with the Herbs layer: true")
  eq(layerCalls, 1, "HubPicks.showLayer called once by the click (the real merged lines)")
  eq(st.zone, "m1413", "the map is on The Barrens")
  eq(H.where(), "hub", "the window shows the map")
  local p = H.selected()
  ok(p and p.kind == "layer" and p.layer == "prof:182", "the pick is the layer (no row of the shelf needed)")
  eq(HP.view.ink, "hubGreen", "green dots")
  local s = HP.of(p, st.zone)
  ok(s.total > 0 and HP.view.drawn == math.min(s.total, 300), "every herb node of The Barrens: " .. s.total .. " places, " .. HP.view.drawn .. " drawn")
  sv = shelfView()
  ok(sv.showing and sv.showing.name == "Every herb node", "the line names it: " .. tostring(sv.showing and sv.showing.name))
  eq(sv.showing and sv.showing.count, s.words, "with its count: " .. tostring(s.words))
  say(("MEASURE placing %d dots on the stand-in: %.2f ms"):format(HP.view.drawn, HP.view.ms or -1))
  say(("MEASURE The Barrens, every herb node: %d places in %d nodes; Show on map %.1f ms in all, the summary %.2f ms"):format(
    s.total, p.nodes or 0, took, ms(function() HP.of({ at = p.at, name = "x" }, st.zone) end)))
  -- the ore layer too
  WM.show({ zone = "The Barrens", map = 1413, layer = "prof:186", label = "The Barrens" })
  frames(0.1)
  p = H.selected()
  ok(p and p.layer == "prof:186" and HP.view.ink == "hubOrange", "the Ore layer: orange, " .. HP.view.drawn .. " drawn")
  -- an unknown layer: nothing picked by it
  ok(not HP.showLayer({ zone = "m1413", map = 1413, layer = "prof:999" }), "a layer that is not ours: refused")
  HP.showLayer = realLayer
end

-- ============================================================ a wiki page hides the dots; Back shows them
do
  ok(shownDots() > 0 and L.visible, "the dots show on the map")
  H.go("place", 1413)
  frames(0.1)
  eq(H.where(), "page", "a wiki page in the window")
  ok(not L.visible and L.holder.shown == false, "the dots' layer is hidden while a page shows")
  H.back()
  frames(0.1)
  ok(H.where() == "hub" and L.visible and shownDots() > 0, "Back to the map: the dots again")
end

-- ============================================================ a zone change clears the pick
do
  ok(H.selected() ~= nil, "a pick is set")
  W.openZone("m1411")
  frames(0.1)
  eq(H.selected(), nil, "another zone: the pick cleared (the window's state listener)")
  eq(shownDots(), 0, "and no dot shows")
  W.openZone("m1413")
  frames(0.1)
end

-- ============================================================ up to the continent and back (review S13 MF1)
-- The pick stays (the state's zone does not change: the window clears it only on a zone change from one known zone
-- to another, and the continent is not one); the continent map draws none of it and the line says so; back down, the
-- dots again.
do
  H.select(second)
  frames(0.1)
  ok(shownDots() > 0, "picked: dots on The Barrens")
  local m = W.built().map
  local c = m.canvas
  local placed = HP.log.places
  c.scripts.OnMouseUp(c, "RightButton")             -- a right click on the map (CandleMap: clickAt -> Up, afterClick)
  frames(0.1)
  local ctx = W.layerCtx()
  ok(ctx and ctx.zoneKey == nil and ctx.mapID ~= 1413, "a right click: the map above, with no zone (" .. tostring(ctx and ctx.mapID) .. ")")
  ok(HP.log.places > placed, "the layer was placed again for the map above")
  eq(H.selected(), second, "the pick is kept (the state's zone did not change)")
  eq(shownDots(), 0, "on the continent: not one dot (no Barrens places at the zone's numbers on Kalimdor)")
  eq(HP.view.drawn, 0, "nothing drawn")
  sv = shelfView()
  eq(sv.showing and sv.showing.count, "not on this map", "the line says \"not on this map\" (it reads the map shown)")
  W.openZone("m1413")
  frames(0.1)
  eq(H.selected(), second, "back down to The Barrens: the pick still there")
  ok(shownDots() > 0, "and its dots again")
  eq(shelfView().showing.count, #second.at.points .. " places", "and the line its count")
end

-- ============================================================ a tab change keeps the pick; a quest opened clears it
do
  H.select(second)
  frames(0.1)
  H.setTab("take")
  frames(0.1)
  sv = shelfView()
  ok(H.selected() == second and shownDots() > 0 and sv.showing and sv.showing.name == second.name, "another tab: the pick, its dots and the line stay")
  local q = HSD.model(st, NS.env(), "take").rows[1]
  ok(q ~= nil, "a quest to open: " .. tostring(q and q.name))
  st:openQuest(q.id)
  frames(0.1)
  eq(H.selected(), nil, "a quest opened at the side: the pick cleared")
  eq(shownDots(), 0, "and its dots gone")
  st:back()
  frames(0.1)
end

-- ============================================================ the hub off draws nothing
do
  H.select(second)
  frames(0.1)
  ok(shownDots() > 0, "picked again")
  client.slash("hub off")
  frames(0.1)
  W.layerDirty(HP.KEY)
  frames(0.1)
  eq(shownDots(), 0, "the hub switched off: no dot drawn")
  eq(HP.note(st.zone), nil, "and no note")
  client.slash("hub on")
  frames(0.1)
end

-- ============================================================ the window closed: the pick forgotten
do
  -- a herb's row (no monster: the side page's own clearing does not apply to it)
  H.select({ kind = "node", type = "Herb", id = 77, name = "Made-up Bloom", at = { zone = st.zone, points = { { 30, 30 }, { 60, 60 } } } })
  frames(0.1)
  ok(shownDots() == 2, "a herb picked before the close: its two dots")
  W.toggle(false)
  frames(0.1)
  eq(H.selected(), nil, "the window closed: the pick forgotten")
  ok(not L.visible, "the layer hidden")
  local p0 = HP.log.places
  frames(0.5)
  eq(HP.log.places, p0, "closed: nothing placed, nothing worked out")
end

-- ============================================================ the giver's filter: the same line, show all clears it
do
  client.slash("")
  frames(0.1)
  H.setTab("take")
  frames(0.1)
  local marker = nil
  local okM, ms2 = pcall(NS.View.markers, st.zone, NS.env())
  for _, mk in ipairs(okM and type(ms2) == "table" and ms2 or {}) do if mk.role == "giver" or mk.ids then marker = mk break end end
  if marker then
    st:filterMarker(marker)
    frames(0.1)
    sv = shelfView()
    ok(sv.showing and sv.showing.filter and sv.showing.name == tostring(st.filterName), "a giver's mark: \"Showing: "
      .. tostring(sv.showing and sv.showing.name) .. "\"")
    ok(sv.showing and sv.showing.ink == nil and sv.showing.count == nil, "no dot and no count for a giver")
    sv.showing.all.scripts.OnClick(sv.showing.all, "LeftButton")
    frames(0.1)
    ok(not st.filter, "\"show all\": the giver's filter cleared (state:filterMarker(nil))")
    ok(shelfView().showing == nil, "the line gone")
  else
    ok(false, "no giver marker found on The Barrens to test the filter line")
  end
end

-- ============================================================ a dungeon's own map: a boss pick, a monster pick
-- (review S13: the boss's mark is lit by Dungeon.lua, the line names that mark; a dungeon's art map cannot take a dot)
do
  rawset(_G, "C_UIFileAsset", { GetFileID = function() return 449591 end })   -- painted tiles "known" (as the scenes)
  rawset(_G, "GetFileIDFromPath", function() return 449591 end)
  NS.Dungeon.artForget()
  W.setZone("m291")
  for _ = 1, 400 do if not HSD.step() then break end end
  frames(0.2)
  local ctx = W.layerCtx()
  ok(ctx and ctx.art, "The Deadmines on its own (art) map")
  local m = HSD.model(st, NS.env(), "boss")
  local boss = nil
  for _, r in ipairs(m.rows or {}) do if r.name == "Edwin VanCleef" then boss = r end end
  ok(boss ~= nil, "the Bosses tab has Edwin VanCleef (kind " .. tostring(boss and boss.kind) .. ")")
  H.select(boss)
  frames(0.2)
  local nums = NS.Dungeon.bossNumbers("m291")
  local n = nums and nums[boss.encounter]
  ok(n ~= nil, "his number on the dungeon's marks: " .. tostring(n))
  sv = shelfView()
  eq(sv.showing and sv.showing.name, "Edwin VanCleef", "the line names the boss")
  eq(sv.showing and sv.showing.count, "mark " .. tostring(n) .. " on the map", "and his mark, not \"no place known\"")
  ok(sv.showing and sv.showing.ink == nil and sv.showing.dot == nil, "no dot of ours beside it (the dungeon's own mark is lit)")
  eq(shownDots(), 0, "no dot drawn")
  -- a monster of this dungeon with places: the dungeon's art map takes none
  local mobRow = nil
  for _, r in ipairs(HSD.model(st, NS.env(), "mob").rows or {}) do
    if isTable(r.at) and isTable(r.at.points) and #r.at.points > 0 then mobRow = r break end
  end
  ok(mobRow ~= nil, "a monster of The Deadmines with places: " .. tostring(mobRow and mobRow.name))
  if mobRow then
    H.select(mobRow)
    frames(0.2)
    eq(shownDots(), 0, "on the dungeon's art map: no dot")
    eq(shelfView().showing and shelfView().showing.count, "not drawn on the dungeon's own map", "and the line says so, no count")
    eq(HP.note(st.zone), nil, "no \"more places\" note either")
  end
  -- a boss the dungeon has no ring for (review S26 MF1: "not placed" / "no data yet"): no place known
  W.setZone("m242")
  for _ = 1, 400 do if not HSD.step() then break end end
  frames(0.2)
  local bl = NS.Dungeon.bossList("m242")
  local unplaced, placedRow = nil, nil
  for _, br in ipairs(HSD.model(st, NS.env(), "boss").rows or {}) do
    for _, r in ipairs(bl and bl.rows or {}) do
      if r.name == br.name then
        if not r.placed and not unplaced then unplaced = br end
        if r.placed and not r.offMap and not placedRow then placedRow = br end
      end
    end
  end
  ok(unplaced ~= nil, "Blackrock Depths has a boss with no ring: " .. tostring(unplaced and unplaced.name))
  if unplaced then
    H.select(unplaced)
    frames(0.2)
    eq(shelfView().showing and shelfView().showing.count, "no place known", "a boss with no ring: \"no place known\", no mark named")
  end
  ok(placedRow ~= nil, "and one with a ring: " .. tostring(placedRow and placedRow.name))
  if placedRow then
    H.select(placedRow)
    frames(0.2)
    local c = shelfView().showing and shelfView().showing.count or ""
    ok(c:match("^mark %d+ on the map$") ~= nil, "a boss with a ring: its mark (" .. c .. ")")
  end
  H.select(nil)
  -- a plain monster with truly no place keeps its words
  eq(HP.of({ name = "x", kind = "creature" }, "m1413").words, "no place known", "a monster with no place: \"no place known\"")
  H.select(nil)
  W.setZone("m1413")
  frames(0.2)
end

-- ============================================================ (review of M1-097 H1) one place: a ring ABOVE the marks
do
  local function topLayer() for _, L2 in ipairs(W.layers()) do if L2.key == HP.TOP_KEY then return L2 end end end
  local zone = W.state.zone
  local one = { kind = "creature", id = 999001, name = "A made-up seller", person = true,
    at = { zone = zone, points = { { 50, 50 } } } }
  H.select(one)
  frames(0.1)
  local TL = topLayer()
  ok(TL ~= nil, "a second layer for one place (" .. tostring(HP.TOP_KEY) .. ")")
  local mkL = W.built().marks:GetFrameLevel()
  ok(TL and TL.level > 201 and TL.holder and TL.holder:GetFrameLevel() > mkL + 201,
    "its level is over every quest mark (" .. tostring(TL and TL.level) .. ")")
  ok(TL and TL.holder and TL.holder.mouse == false, "its holder takes no mouse: the marks under it keep their hover and click")
  ok(HP.top.shown == true, "one place: the ring is shown")
  eq(shownDots(), 0, "and no dot of it under the marks")
  local p = HP.topParts()
  ok(p and p.ring.width == HP.RING and p.edge.width == HP.RING_EDGE and HP.RING_EDGE <= 22,
    "a gold ring of " .. HP.RING .. " in a dark edge of " .. HP.RING_EDGE .. " px: nothing larger drawn over the map")
  ok(p and p.ring.texture == HP.RING_ART and p.disc.texture == HP.ART, "the ring our pin ring, the dot ours in it")
  local ctx = W.layerCtx()
  local px, py = ctx.toPixel(0.5, 0.5)
  ok(p and p.edge.point and p.edge.point[4] == px and p.edge.point[5] == -py, "centred where the map puts the place")
  -- many places: dots under the marks, no ring
  H.select(nil)
  HS.pickFromBody(mobBody, most)
  frames(0.1)
  ok(HP.top.shown == false and HP.view.ring == false, "many places: no ring (dots under the marks as before)")
  H.select(nil)
  frames(0.1)
  ok(HP.top.shown == false, "nothing picked: no ring")
end

-- ============================================================ the files name no game action
do
  local fh = io.open(dir .. "/HubPicks.lua", "r")
  local text = fh and fh:read("*a") or ""
  if fh then fh:close() end
  local code = text:gsub("%-%-[^\n]*", "")
  ok(#code > 0 and not code:find("NS%.Game"), "HubPicks.lua's code names no NS.Game")
  ok(not code:find("[%.:]click%("), "HubPicks.lua calls no function named click")
  ok(not code:find("CreateFrame"), "HubPicks.lua makes no frame (textures on the host's holder only)")
  ok(not code:find("EnableMouse"), "HubPicks.lua turns no mouse on")
end

local caughtN = 0
local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
if type(e) == "table" and type(e.lines) == "table" then caughtN = #e.lines end
eq(caughtN, 0, "no error caught anywhere" .. (caughtN > 0 and (": " .. tostring(e.lines[1])) or ""))
ok(L.errors == 0, "the layer kept no error: " .. tostring(L.err))

t.done("hubpicks_mock")
