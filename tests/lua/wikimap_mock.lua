-- The Compendium's map look-ups, "Show on map" and the small map (ticket M1-036, KoboldsCandle/WikiMap.lua) against
-- the STRICT stand-in of the game's map window (world_stand.lua: any mutating call on a stand-in Blizzard frame and any
-- key written on one is a failure). Since slice S10 (2026-12-13) the game's map is plain: nothing of WikiMap's on it,
-- one "Compendium" button of WorldMap.lua's (world_mock.lua checks its clicks). Here: that nothing else is on it, the
-- summary as plain data, the info box's thumbnail, "Show on map" and the Compendium's Map button, which open
-- Candle's OWN window at the place since slice S23: never the game's map, no call on its frames.
--   luajit tests/lua/wikimap_mock.lua KoboldsCandle
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local stand = dofile(here .. "world_stand.lua")
local t = client.checker()
_G.KC_WIDGET_LEVELS = true

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local function tooltip()
  local T = { lines = {}, shown = false }
  function T.SetOwner(self, o) self.owner, self.lines = o, {} end
  function T.ClearLines(self) self.lines = {} end
  function T.AddLine(self, text) self.lines[#self.lines + 1] = text end
  function T.SetText(self, text) self.lines = { text } end
  function T.Show(self) self.shown = true end
  function T.Hide(self) self.shown = false end
  return T
end

local caughtErr = {}
-- the map window 1024 x 680 on a 1600 x 1000 screen
local function boot(o)
  o = o or {}
  client.install()
  _G.UISpecialFrames = {}
  local S = client.state
  S.maps[1436] = { name = "Westfall", mapType = 3, parent = 1415 }
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  S.maps[291] = { name = "The Deadmines", mapType = 4, parent = 1436 }
  S.maps[232] = { name = "Molten Core", mapType = 4, parent = 1415 }
  stand.build(client, { left = 288, right = 1312, top = 840, bottom = 160, w = 1024, h = 680, eff = 1,
    map = o.map or 1411, shown = false })
  local ui = _G.UIParent
  ui.GetWidth = function() return 1600 end
  ui.GetHeight = function() return 1000 end
  ui.GetEffectiveScale = function() return 1 end
  _G.GameTooltip = tooltip()
  _G.InCombatLockdown = function() return S.combat == true end
  _G.ToggleWorldMap = function() stand.show() end
  local ok, err = pcall(client.load, dir, files)
  t.ok(ok, "every file loads: " .. tostring(err))
  client.login()
  local NS = _G.KoboldsCandleNS
  -- the Compendium part's creatures the Quests part lacks (the test client does not load that part): the Deadmines'
  -- bosses as Kobold DB ships them (DataCreatures.lua 643 to 647), and a second "Cookie" elsewhere (two of one name)
  local K = _G.KoboldDB
  K.raw.compendium = { creature = { [643] = "[5'Sneed,1'l]", [644] = "[9'Rhahk'Zor,1'l]", [645] = "[6'Cookie,1'l]",
    [646] = "[9'Mr. Smite,1'l]", [647] = "[17'Captain Greenskin,1'l]", [90001] = "[6'Cookie,1'l,1429,10,10]" } }
  local real = NS.caught
  NS.caught = function(where, e) caughtErr[#caughtErr + 1] = tostring(where) .. ": " .. tostring(e) if real then pcall(real, where, e) end end
  -- the stand-in's art: only Kalimdor's zones and the Barrens have a picture (Molten Core has none)
  local cm = _G.C_Map
  local realArt = cm.GetMapArtLayers
  cm.GetMapArtLayers = function(id) if id == 232 then return nil end return realArt(id) or (id == 291 and { { layerWidth = 1002, layerHeight = 668 } }) or nil end
  return NS
end
local function frame() client.tick(0) end
local function show() stand.show() frame() end
local function map(id) stand.map(id) frame() end
local function clean(why)
  t.eq(#stand.bad, 0, why .. ": no mutating call on the game's frames (" .. table.concat(stand.bad, ", ") .. ")")
  local same, which = stand.unchanged()
  t.ok(same, why .. ": the game's tables are unchanged (" .. tostring(which) .. ")")
end
local function shownOf(f) return f and f:IsShown() == true end

---------------------------------------------------------------------------------------------------------------
-- the game's map is plain (slice S10, 2026-12-13): no strip above it, no panel under it, no border, no boss squares
-- and no Herbs or Ore dots on its canvas. One frame of ours is on it outside its canvas: the "Compendium" button
-- (WorldMap.lua); the quest marks on its canvas wait for the owner's ruling (M1-080-D1)
---------------------------------------------------------------------------------------------------------------
local NS = boot()
local WMap = NS.WikiMap
t.ok(type(WMap) == "table" and WMap.NAVIGATE == nil, "WikiMap loads; the switch that turned the game's map is gone (S23)")
for _, k in ipairs({ "attach", "paint", "soon", "layout", "geometry", "under", "more", "ui", "addLayer", "removeLayer",
  "setLayer", "layerOn", "layerInfo", "layerKeys", "layerChanged", "layerResult", "offUnreached", "markInfo",
  "debugLine", "enabled", "SIZE", "BARS", "STRATA", "LAYER_CAP", "ERR_CAP" }) do
  t.eq(WMap[k], nil, "WikiMap." .. k .. " is gone with the strip, the panel, the border, the boss squares and the dots")
end
-- every frame of ours on the map window itself, shown or not (the stand-in makes a frame hidden, the game shown: the
-- button is never shown by hand), and the SHOWN ones on its canvas (the quest marks' pool keeps hidden frames)
local function oursOn(parentOf, shownOnly)
  local out = {}
  for _, f in ipairs(client.frames) do
    if parentOf(f.parent) and (not shownOnly or f.shown == true) then out[#out + 1] = f end
  end
  return out
end
local function onWindow(p) return p == stand.W.wm or p == stand.W.sc end
local function onCanvas(p) return p == stand.W.canvas end
show()
local mine = oursOn(onWindow)
local wb = NS.WorldMap.btn.wiki
t.ok(#mine == 1 and mine[1] == wb, "the map open: one frame of ours on the map window outside its canvas, the Compendium button (" .. #mine .. ")")
-- the canvas: the quest marks only (WorldMarks.lua, until D1); nothing of this file's
NS.WorldMap.set("on", false)
frame()
t.eq(#oursOn(onCanvas, true), 0, "the quest marks switched off: nothing of ours on the game's canvas")
NS.WorldMap.set("on", true)
frame()
-- a dungeon (the boss squares were drawn here) and a map change: still one frame of ours, nothing on the canvas
NS.WorldMap.set("on", false)
map(291)
mine = oursOn(onWindow)
t.ok(#mine == 1 and mine[1] == wb and #oursOn(onCanvas, true) == 0, "the Deadmines shown: no boss squares, no panel, the button only")
map(1413) stand.zoom(1.5) frame()
t.ok(#oursOn(onWindow) == 1 and #oursOn(onCanvas, true) == 0, "the Barrens, zoomed: the same")
NS.WorldMap.set("on", true)
stand.hide() frame()
clean("the plain game's map")

---------------------------------------------------------------------------------------------------------------
-- WikiMap.summary: plain data (it fed the panel; kept as data for the hub's shelf, the plan's 5.1)
---------------------------------------------------------------------------------------------------------------
local function texts(sum)
  local out = {}
  for _, ln in ipairs(sum and sum.lines or {}) do out[#out + 1] = ln.head or ln.text end
  return table.concat(out, " | ")
end
local sum = WMap.summary(1411)
t.eq(sum.kind, "zone", "Durotar is a zone")
t.eq(sum.title, "Durotar", "the summary's title")
local nc = #sum.crumbs
t.ok(nc >= 2 and sum.crumbs[nc - 1].name == "Kalimdor" and sum.crumbs[nc].name == "Durotar",
  "the crumbs end Kalimdor > Durotar (" .. nc .. ")")
t.ok(texts(sum):find("Quests", 1, true) and texts(sum):find("Flight points", 1, true) and texts(sum):find("Places", 1, true),
  "it lists quests, flight points and places (" .. texts(sum) .. ")")
sum = WMap.summary(1413)
t.eq(sum.title, "The Barrens", "the Barrens")
local flight
for _, ln in ipairs(sum.lines) do if ln.link and ln.link.kind == "flight" then flight = ln break end end
t.ok(flight ~= nil, "a flight point is a link to its page")
sum = WMap.summary(1414)
t.eq(sum.kind, "continent", "Kalimdor is a continent")
-- a dungeon with floors: the boss list (review 2026-12-13: a boss links to its CREATURE page, found by its exact
-- name; numbered in the game's order; the floor shown first)
sum = WMap.summary(291)
t.eq(sum.kind, "dungeon", "the Deadmines is a dungeon")
t.eq(sum.bosses, 8, "its 8 bosses are listed")
t.ok(texts(sum):find("Floors 1, 2", 1, true), "its floors are named (" .. texts(sum):sub(1, 120) .. ")")
local lineOf = {}
for _, ln in ipairs(sum.lines) do if ln.text then lineOf[ln.text] = ln end end
for _, ln in ipairs(sum.lines) do t.ok(not (ln.link and ln.link.kind == "boss"), "no line opens the missing boss kind (" .. tostring(ln.text) .. ")") end
local rz = lineOf["1. Rhahk'Zor"]
t.ok(rz and rz.link and rz.link.kind == "creature" and rz.link.id == 644, "1. Rhahk'Zor links to creature 644")
t.ok(lineOf["8. Edwin VanCleef"] and lineOf["8. Edwin VanCleef"].link.id == 639, "8. Edwin VanCleef links to creature 639 (the Quests part)")
t.ok(lineOf["7. Cookie"] and lineOf["7. Cookie"].link == nil, "two creatures called Cookie, neither placed here: plain text")
t.ok(lineOf["3. Miner Johnson"] and lineOf["3. Miner Johnson"].link == nil, "no creature of that name known: plain text")
local heads = {}
for _, ln in ipairs(sum.lines) do if ln.head then heads[#heads + 1] = ln.head end end
t.eq(heads[1], "Bosses of the dungeon: floor 1", "floor 1 shown: its bosses first, under their heading")
t.eq(heads[2], "Other floors", "then the other floors' bosses")
-- floor 2: the game's floor group (the stand-in's C_Map answers it); the list follows the dungeon
local cm = _G.C_Map
client.state.maps[292] = { name = "The Deadmines", mapType = 4, parent = 1436 }
client.state.maps[293] = { name = "The Deadmines", mapType = 4, parent = 1436 }
cm.GetMapGroupID = function(id) if id == 291 or id == 292 then return 7 end return nil end
cm.GetMapGroupMembersInfo = function(g) if g == 7 then return { { mapID = 292, relativeHeightIndex = 2 }, { mapID = 291, relativeHeightIndex = 1 } } end end
sum = WMap.summary(292)
t.ok(sum.dungeon == "m291" and sum.floor == 2 and sum.bosses == 8, "floor 2 (map 292): the Deadmines' list, floor 2, every boss")
t.eq(sum.lines[2].text, "4. Gilnid", "floor 2's first boss is boss 4, its number kept")
sum = WMap.summary(293)
t.ok(sum.dungeon == "m291" and sum.floor == nil and sum.bosses == 8, "a floor with no group: the list by the dungeon's name")
cm.GetMapGroupID, cm.GetMapGroupMembersInfo = nil, nil
-- a raid with no map picture; a dungeon not known in Forever
sum = WMap.summary(232)
t.ok(sum.kind == "raid" and sum.noArt == true and texts(sum):find("No boss list", 1, true), "Molten Core: a raid, no picture, no boss list")
local realHidden = NS.Model.placeHidden
NS.Model.placeHidden = function(key) return key == "m291" end
sum = WMap.summary(291)
t.ok(sum.closed == true and sum.bosses == 0 and texts(sum):find("Not known to be in WoW Forever", 1, true), "closed: no boss list, said")
NS.Model.placeHidden = realHidden
clean("the summary")
t.eq(#caughtErr, 0, "no error caught (" .. table.concat(caughtErr, " | ") .. ")")
caughtErr = {}

---------------------------------------------------------------------------------------------------------------
-- Show on map, and the info box's thumbnail
---------------------------------------------------------------------------------------------------------------
NS = boot()
WMap = NS.WikiMap
-- frame levels answered for this part (the stand-in leaves GetFrameLevel unanswered when no level was set; the
-- window then sets no level on a layer's holder): a frame of ours answers the level set on it, else 3, as
-- window_mock.lua's own level checks do. Only frames made by CreateFrame (ours); boot() puts the plain one back.
do
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...)
    local fr = CF(...)
    if type(fr) == "table" then fr.GetFrameLevel = function(self) return rawget(self, "frameLevel") or 3 end end
    return fr
  end
end
local slot = CreateFrame("Frame", nil, UIParent)
slot:SetSize(260, 170)
local spec = NS.WikiPage.mapSlot(slot, { zone = "Durotar", x = 52.4, y = 43.1 })
t.ok(spec and spec.thumb == true and spec.map == 1411, "mapSlot draws a thumbnail of Durotar (map " .. tostring(spec and spec.map) .. ")")
t.ok(spec.zone == "Durotar" and spec.at == "52.4, 43.1" and spec.name == "Durotar", "mapSlot's return shape is kept")
local th = WMap.thumbOf(slot) and WMap.thumbOf(slot).btn
t.ok(th ~= nil and th.scripts and th.scripts.OnClick ~= nil, "the thumbnail has a button over it")
local spec2 = NS.WikiPage.mapSlot(slot, { zone = "Nowhere Land" })
t.ok(spec2.thumb == nil, "a place with no map: the placeholder alone")
t.ok(not shownOf(th), "and the thumbnail is hidden")
NS.WikiPage.mapSlot(slot, { zone = "Durotar", x = 52.4, y = 43.1 })
t.ok(shownOf(th), "a place with a map again: shown")
-- "Show on map" (slice S23 of the one-window plan, 2026-12-13): the click opens Candle's OWN window on the place's
-- zone, zoomed about the spot, the spot marked. The game's map is never opened and never turned: its openers are
-- counted here and the stand-in records every mutating call on its frames. Not seen in game.
local gameOpens = 0
_G.ToggleWorldMap = function() gameOpens = gameOpens + 1 stand.show() end
_G.ShowUIPanel = function() gameOpens = gameOpens + 1 end
local Win = NS.Window
local function winShown() local f = Win.frame() return f ~= nil and f:IsShown() == true end
local function spotLayer()
  for _, l in ipairs(Win.layers()) do if l.key == WMap.SPOT.key then return l end end
end
local function untouched(why)
  t.ok(not stand.W.wm:IsShown() and gameOpens == 0, why .. ": the game's map is not opened (" .. gameOpens .. ")")
  t.eq(#stand.bad, 0, why .. ": no mutating call on the game's frames (" .. table.concat(stand.bad, ", ") .. ")")
end
t.ok(WMap.NAVIGATE == nil, "the switch that turned the game's map is gone")
th.scripts.OnEnter(th)
local tipText = table.concat(_G.GameTooltip.lines, " | ")
t.ok(tipText:find("Candle's map", 1, true) ~= nil and tipText:find("game's map", 1, true) == nil,
  "the small map's tooltip names Candle's map, not the game's (" .. tipText .. ")")
th.scripts.OnLeave(th)
-- the window closed: it opens at the place
NS.Compendium.toggle(true)
client.chat = {}
t.ok(not winShown() and NS.Compendium.shown(), "before the click: the Compendium is open, Candle's window is closed")
th.scripts.OnClick(th, "LeftButton")
frame()
t.ok(winShown(), "the click opens Candle's own window")
t.ok(Win.currentView().key == "zone" and Win.state.zone == "m1411", "on its map, at Durotar (" .. tostring(Win.state.zone) .. ")")
local sp, drawn, spUi = WMap.spot()
t.ok(sp and sp.zone == "m1411" and sp.map == 1411 and math.abs(sp.x - 0.524) < 1e-6 and math.abs(sp.y - 0.431) < 1e-6,
  "the spot kept is the place (52.4, 43.1)")
t.ok(drawn, "and its mark is drawn on Candle's map")
local SL = spotLayer()
t.ok(SL and SL.last and SL.last.shown == true and SL.last.result == 1 and SL.last.map == 1411 and SL.errors == 0,
  "the mark is a layer of the window's own layer host, placed once on Durotar's map")
local ctx = Win.layerCtx()
local px, py = ctx.toPixel(0.524, 0.431)
local dp = spUi and spUi.box and spUi.box.point
t.ok(px and dp and dp[1] == "CENTER" and dp[2] == SL.holder and dp[3] == "TOPLEFT" and math.abs(dp[4] - px) < 0.01
  and math.abs(dp[5] + py) < 0.01, "the mark sits where the map puts 52.4, 43.1 (" .. tostring(px) .. ", " .. tostring(py) .. ")")
t.ok(spUi.box:IsShown() and spUi.box:GetParent() == SL.holder, "its square shows, a child of the layer's holder")
t.ok(spUi.box.mouse == false and SL.holder.mouse == false, "it takes no mouse: the marks under it keep their clicks")
-- its level (review of S23, SF8): the marks' own level + 205, above every quest mark (+1 to +201) and under the open
-- quest's flags (+210), the spirit healers, the party and the character
local marksLv = Win.built().marks:GetFrameLevel()
t.eq(WMap.SPOT.level, 205, "the square's layer is level 205")
t.ok(type(marksLv) == "number" and SL.holder:GetFrameLevel() == marksLv + 205 and SL.levelAt == marksLv + 205,
  "its holder is at the marks' level + 205 (" .. tostring(SL.holder:GetFrameLevel()) .. ", the marks at " .. tostring(marksLv) .. ")")
t.ok(SL.holder:GetFrameLevel() > marksLv + 201 and SL.holder:GetFrameLevel() < marksLv + 210,
  "above every quest mark, under the open quest's flags")
t.eq(Win.view.zoom and Win.view.zoom.zoom, 2, "the map is zoomed about the spot")
t.ok(not NS.Compendium.shown(), "the Compendium steps aside (two windows until the hub's flip)")
t.ok(client.said("Show on map") == nil, "a marked spot needs no chat line")
t.ok(WMap.stats().showLast:find("m1411 at 52.4, 43.1, marked", 1, true) ~= nil, "the log says what was shown (" .. WMap.stats().showLast .. ")")
untouched("show on map, the window closed")
-- the window open on another view: it comes to its map, at the new place; the mark moves
Win.showView("search")
t.eq(Win.currentView().key, "search", "(the window is on its Search view)")
NS.WikiPage.mapSlot(slot, { zone = "The Barrens", x = 50, y = 50 })
client.chat = {}
th.scripts.OnClick(th, "LeftButton")
frame()
t.ok(winShown() and Win.currentView().key == "zone" and Win.state.zone == "m1413", "open on another view: the map view, at the Barrens")
sp, drawn = WMap.spot()
t.ok(sp and sp.zone == "m1413" and sp.x == 0.5 and drawn, "the mark is on the Barrens now")
t.eq(SL.last.map, 1413, "placed on the Barrens' map")
-- another view and back, the zone unchanged: the mark is kept (hidden while there is no map, drawn again with it)
Win.showView("search")
frame()
t.ok(WMap.spot() ~= nil and select(2, WMap.spot()) == false, "another view: the spot is kept, not drawn")
Win.showView("zone")
frame()
t.ok(Win.state.zone == "m1413" and select(2, WMap.spot()) == true and spUi.box:IsShown(), "back on the map, the same zone: drawn again")
-- the map turned to another zone: the mark is forgotten (the plan: "until the zone changes or the window hides"), and
-- going back to its zone does not bring it back
Win.openZone("m1411")
frame()
t.ok(WMap.spot() == nil and select(2, WMap.spot()) == false and not spUi.box:IsShown(), "another zone shown: the mark is forgotten")
Win.openZone("m1413")
frame()
t.ok(WMap.spot() == nil and not spUi.box:IsShown(), "back on its zone: no mark comes back")
-- a place with no spot: the zone opens, nothing is marked, and that is said
client.chat = {}
t.eq(WMap.show({ map = 1411, zone = "Durotar", label = "Durotar" }), true, "a zone with no spot: opened")
frame()
t.ok(Win.state.zone == "m1411" and WMap.spot() == nil, "the zone shows, no mark")
t.ok(client.said("Show on map: Durotar: no spot is known") ~= nil, "and the chat says no spot is known")
-- a dungeon with no map picture (Molten Core in this stand-in): its zone opens, the place is said
client.chat = {}
t.eq(WMap.show({ map = 232, zone = "Molten Core", x = 10, y = 20 }), true, "a raid with no map picture: its zone is opened")
frame()
t.ok(winShown() and Win.state.zone == "m232", "Candle's window shows Molten Core's zone")
t.ok(Win.layerCtx() == nil and select(2, WMap.spot()) == false, "there is no map to mark it on")
t.ok(client.said("Show on map: Candle has no map of Molten Core to draw (the place is at 10.0, 20.0); its zone is opened.") ~= nil,
  "and the chat says so, with the place")
-- a dungeon's floor (an art map handed in, no spot): its zone opens; nothing to say
client.chat = {}
t.eq(WMap.show({ zone = "m291", label = "The Deadmines", art = { key = "x" }, marks = {} }), true, "a dungeon floor's map: its zone is opened")
frame()
t.ok(Win.state.zone == "m291" and client.said("Show on map") == nil, "the Deadmines' zone shows, no chat line")
-- The zone keys of the shipped data, every form (review of S23, must-fix 1). "m<map number>" is what the checks above
-- use. "d<number>" is a dungeon or raid new in Forever (and the Deeprun Tram): a zone record, no map number.
-- "s<number>" is a quest category: a record, no map. A key that has a zone record is taken as it is.
local forms, formList, allKeys = {}, {}, NS.DB.zones()
for _, k in ipairs(allKeys) do
  local f = tostring(k):gsub("%d+", "#")
  if not forms[f] then forms[f] = k formList[#formList + 1] = f end
end
table.sort(formList)
t.eq(table.concat(formList, " "), "d# m# s#", "the data's zone keys have three forms (a new form needs a check here)")
local noTarget = {}
for _, k in ipairs(allKeys) do
  local tg = WMap.target({ zone = k })
  if not (tg and tg.zone == k and tg.name == NS.DB.zone(k).name) then noTarget[#noTarget + 1] = k end
end
t.ok(#allKeys > 100 and #noTarget == 0, "every one of the data's " .. #allKeys .. " zone keys is a target as it is (not: " .. table.concat(noTarget, ", ") .. ")")
local tgD = WMap.target({ zone = "d16554", label = "a label" })
t.ok(tgD and tgD.zone == "d16554" and tgD.map == nil and tgD.name == "Blackmaw Hold", "a \"d\" key: the key itself, no map number, the zone's name")
tgD = WMap.target({ zoneKey = "d16554", zone = "some words" })
t.ok(tgD and tgD.zone == "d16554", "the same handed in as zoneKey")
t.eq(WMap.target({ zone = "d999999" }), nil, "a key of that form with no zone record: no target")
-- the real page of Blackmaw Hold (dungeon d16554, the shipped data), its own map block, the real click
local slotsSeen, realSlot = {}, NS.WikiPage.mapSlot
NS.WikiPage.mapSlot = function(sl, sp) slotsSeen[#slotsSeen + 1] = { slot = sl, spec = sp } return realSlot(sl, sp) end
NS.Compendium.toggle(true)
NS.Compendium.open("dungeon", "d16554")
for _ = 1, 4000 do
  if not NS.Wiki.work() then break end
  NS.WikiPage.pump(NS.Compendium.built.page, 0.3)
end
frame()
NS.WikiPage.mapSlot = realSlot
local own
for _, rec in ipairs(slotsSeen) do
  if type(rec.spec) == "table" and rec.spec.zone == "d16554" and type(rec.spec.art) == "table" and WMap.thumbOf(rec.slot) then own = rec end
end
t.ok(NS.Wiki.model() and NS.Wiki.model().title == "Blackmaw Hold" and own ~= nil,
  "the page of Blackmaw Hold draws its own map (zone = \"d16554\", an art map; " .. #slotsSeen .. " small maps drawn)")
local ownBtn = own and WMap.thumbOf(own.slot).btn
Win.toggle(false)
client.chat = {}
t.ok(ownBtn and shownOf(ownBtn) and NS.Compendium.shown() and not winShown(), "(its small map shows; Candle's window is closed)")
ownBtn.scripts.OnClick(ownBtn, "LeftButton")
frame()
t.ok(winShown() and Win.currentView().key == "zone" and Win.state.zone == "d16554", "the click opens Candle's window on Blackmaw Hold (" .. tostring(Win.state.zone) .. ")")
local ctxD = Win.layerCtx()
t.ok(ctxD and ctxD.zoneKey == "d16554" and type(ctxD.art) == "table", "which draws the dungeon's own map")
t.ok(client.said("Show on map") == nil, "no chat line (" .. tostring(client.chat[1]) .. ")")
t.ok(not NS.Compendium.shown() and WMap.spot() == nil, "the Compendium steps aside; nothing is marked (the page hands no spot)")
-- the way back (review of S23, SF1): the "Compendium" button in Candle's top bar, one click, the same page
local backB = Win.built().wikiB
t.ok(backB and backB.scripts and backB.scripts.OnClick ~= nil, "Candle's top bar has its Compendium button")
backB.scripts.OnClick(backB, "LeftButton")
frame()
t.ok(NS.Compendium.shown() and NS.Wiki.model() and NS.Wiki.model().title == "Blackmaw Hold",
  "it brings the Compendium back on the page that was left")
-- a "d" key with no map of ours (the Deeprun Tram), with a spot: its zone opens, said; x and y are read as the
-- window reads them when there is no map number (0..100 when a value is above 1, else 0..1)
client.chat = {}
t.eq(WMap.show({ zone = "d2257", x = 50, y = 25 }), true, "a \"d\" key with no map of ours: its zone is opened")
t.ok(winShown() and Win.state.zone == "d2257" and Win.layerCtx() == nil, "the Deeprun Tram's zone, no map")
t.ok(client.said("Show on map: Candle has no map of Deeprun Tram to draw (the place is at 50.0, 25.0); its zone is opened.") ~= nil, "and said")
local spT = WMap.spot()
t.ok(spT and spT.zone == "d2257" and spT.map == nil and spT.x == 0.5 and spT.y == 0.25, "the spot kept: 50, 25 read as 0..100")
WMap.show({ zone = "d2257", x = 0.5, y = 0.25 })
spT = WMap.spot()
t.ok(spT and spT.x == 0.5 and spT.y == 0.25, "and 0.5, 0.25 as 0..1, as the window reads them with no map number")
-- an "s" key (a quest category): a zone record, no map
client.chat = {}
local sKey = forms["s#"]
local sName = NS.DB.zone(sKey).name
t.eq(WMap.show({ zone = sKey }), true, "an \"s\" key (" .. tostring(sKey) .. ", " .. tostring(sName) .. "): its zone is opened")
t.ok(winShown() and Win.state.zone == sKey and Win.layerCtx() == nil, "the window shows it, with no map")
t.ok(client.said("Show on map: Candle has no map of " .. tostring(sName) .. " to draw; its zone is opened.") ~= nil, "and said (" .. tostring(client.chat[1]) .. ")")
untouched("every form of zone key")
-- the window closed: the mark is forgotten (every open of the window is fresh)
WMap.show({ zone = "Durotar", x = 52.4, y = 43.1 })
t.ok(WMap.spot() ~= nil, "(a spot is kept while the window is open)")
Win.toggle(false)
t.eq(WMap.spot(), nil, "the window closed: the mark is forgotten")
-- a map no zone record of ours names (Deadwind Pass, 1430: NS.Window.openZone answers false; a continent; an unknown
-- id), a place with no map at all: "Show on map: <why>" in chat, nothing opens, the Compendium stays open, the game's
-- map stays shut
NS.Compendium.toggle(true)
t.ok(NS.DB.zone("m1430") == nil and Win.openZone("m1430", { x = 40, y = 50, map = 1430 }) == false,
  "(Deadwind Pass has no zone record: the window's openZone answers false)")
for _, c in ipairs({ { { map = 1430, zone = "Deadwind Pass", x = 40, y = 50, label = "Deadwind Pass" }, "Show on map: Candle has no map to open for Deadwind Pass." },
  { { map = 1414, zone = "Kalimdor", marks = {} }, "Show on map: Candle has no map to open for Kalimdor." },
  { { map = 999999 }, "Show on map: Candle has no map to open for map 999999." },
  { { zone = "Nowhere Land", x = 1, y = 1 }, "Show on map: no map is known for Nowhere Land." } }) do
  client.chat = {}
  t.eq(WMap.show(c[1]), false, c[2] .. " -> false")
  t.ok(client.said(c[2]) ~= nil, "said: " .. c[2] .. " (" .. tostring(client.chat[1]) .. ")")
  t.ok(not winShown() and NS.Compendium.shown(), "nothing opened, the Compendium stays")
  t.ok(not stand.W.wm:IsShown() and gameOpens == 0, "and the game's map stays shut")
end
t.ok(WMap.stats().showLast:find("nothing opened", 1, true) ~= nil, "the log says nothing was opened (" .. WMap.stats().showLast .. ")")
-- in combat: the same (frames of ours only; nothing of the game's is asked)
client.state.combat = true
NS.WikiPage.mapSlot(slot, { zone = "Durotar", x = 52.4, y = 43.1 })
th.scripts.OnClick(th, "LeftButton")
frame()
t.ok(winShown() and Win.state.zone == "m1411" and select(2, WMap.spot()) == true, "in combat: Candle's window at the place, marked")
client.state.combat = false
untouched("every case above")
t.eq(NS.WorldMap.opened.asked, 0, "WorldMap's opener of the game's map was never asked")

-- the two ways to Candle's window: the hub when its file is loaded (NS.Hub.showOnMap), else NS.Window.openZone
local realHub, realOpenZone = NS.Hub, Win.openZone
local zoneCalls = {}
Win.openZone = function(key, at) zoneCalls[#zoneCalls + 1] = { key = key, at = at } return realOpenZone(key, at) end
-- 1. no hub loaded: the window's own openZone, x and y with their map
NS.Hub = nil
Win.toggle(false)
t.eq(WMap.show({ zone = "Durotar", x = 52.4, y = 43.1 }), true, "no NS.Hub: opened")
t.ok(#zoneCalls == 1 and zoneCalls[1].key == "m1411" and zoneCalls[1].at.x == 52.4 and zoneCalls[1].at.y == 43.1
  and zoneCalls[1].at.map == 1411, "no NS.Hub: NS.Window.openZone(\"m1411\", { x = 52.4, y = 43.1, map = 1411 })")
t.ok(winShown() and Win.state.zone == "m1411", "and Candle's window shows it")
-- 2. a hub that opens it: the hub is asked, with the target the contract names; the window is not asked again
local hubCalls, hubOn, hubAnswer = {}, false, true
NS.Hub = { showOnMap = function(spec) hubCalls[#hubCalls + 1] = spec if hubAnswer then realOpenZone(spec.zone, { x = spec.x, y = spec.y, map = spec.map }) end
  return hubAnswer, (not hubAnswer) and "no host" or nil end, on = function() return hubOn end,
  go = function(kind) hubCalls[#hubCalls + 1] = "go " .. tostring(kind) return hubAnswer end }
zoneCalls = {}
NS.Compendium.toggle(true)
t.eq(WMap.show({ zone = "The Barrens", map = 1413, x = 50, y = 60, floor = 2, label = "a label" }), true, "NS.Hub loaded: opened")
local hc = hubCalls[1]
t.ok(#hubCalls == 1 and type(hc) == "table" and hc.map == 1413 and hc.zone == "m1413" and hc.x == 50 and hc.y == 60
  and hc.floor == 2 and hc.label == "a label", "NS.Hub.showOnMap got { map, zone = the zone key, x, y, floor, label }")
t.eq(#zoneCalls, 0, "the window's openZone is not asked a second time")
frame()
t.ok(select(2, WMap.spot()) == true, "the spot is marked the same")
t.ok(not NS.Compendium.shown(), "the hub off: the Compendium steps aside")
-- 3. the hub ON: the Compendium is S07's facade, its frame IS Candle's window (one window). An old frame left open
-- from before the hub went on steps aside all the same (review of S23, SF2; reviews of S07 and S10)
local function oldShown() return rawget(_G, "KoboldsCompendiumWindow") ~= nil and _G.KoboldsCompendiumWindow:IsShown() end
NS.Compendium.toggle(true)
t.ok(oldShown(), "(the old frame open with the hub off)")
hubOn = true
t.eq(WMap.twoWindows(), false, "(the hub on: the Compendium's frame is Candle's window, S07's facade)")
t.eq(WMap.show({ zone = "Durotar", x = 52.4, y = 43.1 }), true, "the hub on: opened")
t.ok(winShown(), "the hub on: Candle's window shows the place (nothing of it is hidden)")
t.ok(not oldShown(), "the hub on: an old frame left open steps aside")
hubOn = false
-- 4. a hub that does not open it (its stub before the window hands it a host): the window's own way
hubAnswer, hubCalls, zoneCalls = false, {}, {}
Win.toggle(false)
t.eq(WMap.show({ zone = "Durotar", x = 52.4, y = 43.1 }), true, "the hub answers false: still opened")
t.ok(#hubCalls == 1 and #zoneCalls == 1 and winShown(), "by NS.Window.openZone, after the hub was asked once")
-- 5. neither opens it: false, said, no error
Win.openZone = function() return false end
client.chat = {}
NS.Compendium.toggle(true)
t.eq(WMap.show({ zone = "Durotar", x = 52.4, y = 43.1 }), false, "neither opens it: false")
t.ok(client.said("Show on map: Candle has no map to open for Durotar.") ~= nil, "and said")
t.ok(NS.Compendium.shown(), "and the Compendium stays open")
Win.openZone = function() error("stand-in failure") end
NS.Hub = nil
t.eq(WMap.show({ zone = "Durotar" }), false, "the window raising: false, caught")
t.ok(#caughtErr == 1 and caughtErr[1]:find("Show on map", 1, true) ~= nil, "the error is caught, named (" .. tostring(caughtErr[1]) .. ")")
caughtErr = {}
-- 6. WikiMap.show takes the spec alone (slice S10): a second argument, as the old opener form passed, is not called
Win.openZone = function(key, at) zoneCalls[#zoneCalls + 1] = { key = key, at = at } return realOpenZone(key, at) end
zoneCalls = {}
local called = 0
t.eq(WMap.show({ map = 1413, x = 5, y = 6 }, function() called = called + 1 return true, "opened" end), true, "a second argument: ours opens it")
t.ok(called == 0 and #zoneCalls == 1 and zoneCalls[1].key == "m1413", "the function handed in is never called; NS.Window.openZone is")
NS.Hub, Win.openZone = realHub, realOpenZone
untouched("the two ways")

---------------------------------------------------------------------------------------------------------------
-- the Compendium's Map button and its tree's Map line: Candle's own window on its map, not the game's map
---------------------------------------------------------------------------------------------------------------
Win.toggle(false)
NS.Compendium.toggle(true)
local parts = NS.Compendium.built
t.ok(parts and parts.mapB and parts.mapB.scripts and parts.mapB.scripts.OnClick ~= nil, "the Compendium has its Map button")
parts.mapB.scripts.OnClick(parts.mapB, "LeftButton")
frame()
t.ok(winShown() and Win.currentView().key == "zone", "Map opens Candle's own window, on its map")
t.ok(not NS.Compendium.shown(), "and the Compendium steps aside (two windows until the hub's flip)")
t.ok(#oursOn(onWindow) <= 1 and #oursOn(onCanvas, true) == 0 or not stand.W.wm:IsShown(), "nothing of the Compendium's is put on the game's map")
untouched("the Map button")
-- the window open on another view: Map brings its map back
Win.showView("search")
NS.Compendium.toggle(true)
t.eq(NS.Compendium.map(), true, "Map with the window on its Search view")
t.eq(Win.currentView().key, "zone", "the window is on its map again")
-- the hub, when loaded, is the way: Hub.go(\"hub\"); with the hub on nothing is hidden
realHub = NS.Hub
hubCalls, hubAnswer, hubOn = {}, true, true
NS.Hub = { go = function(kind) hubCalls[#hubCalls + 1] = "go " .. tostring(kind) return hubAnswer end, on = function() return hubOn end }
hubOn = false
NS.Compendium.toggle(true)
t.ok(oldShown(), "(the old frame open with the hub off, before Map)")
hubOn = true
t.eq(NS.Compendium.map(), true, "Map with a hub loaded and on")
t.ok(#hubCalls == 1 and hubCalls[1] == "go hub", "it asks NS.Hub.go(\"hub\") (S07's facade)")
t.ok(not oldShown(), "the hub on: an old frame left open steps aside (Comp.hideOld)")
hubOn = false
NS.Compendium.toggle(true)
t.eq(NS.Compendium.map(), true, "Map with the hub off")
t.ok(not NS.Compendium.shown(), "the hub off: the Compendium steps aside")
-- a hub that says it opened the map while no window of ours is shown (review of S23, SF3): not taken on trust. The
-- window's own way is tried; when that shows nothing either: false, said, the Compendium stays
local realOpenOn0, realToggle0 = Win.openOn, Win.toggle
Win.toggle(false)
NS.Compendium.toggle(true)
hubCalls, hubAnswer = {}, true
t.eq(NS.Compendium.map(), true, "the hub answers true and shows nothing: the window's own way opens it")
t.ok(#hubCalls == 1 and winShown() and not NS.Compendium.shown(), "Candle's window is shown before the Compendium steps aside")
Win.toggle(false)
NS.Compendium.toggle(true)
Win.openOn = function() return true end
client.chat = {}
t.eq(NS.Compendium.map(), false, "the hub and the window both answer true and nothing is shown: false")
t.ok(client.said("Map: Candle's map could not be opened.") ~= nil and NS.Compendium.shown() and not winShown(),
  "said, and the Compendium stays open")
-- the same with the REAL hub (loaded, off): its go answers true as soon as it finds the window's showView
NS.Hub = realHub
Win.showView = (function(real) return function(...) Win.showView = real return false end end)(Win.showView)
Win.toggle = function(show) if show == false then return realToggle0(false) end return false end
client.chat = {}
t.eq(NS.Compendium.map(), false, "the real hub, a window that cannot open: false")
t.ok(client.said("Map: Candle's map could not be opened.") ~= nil and NS.Compendium.shown() and not winShown(),
  "said, and the Compendium stays open")
Win.openOn, Win.toggle = realOpenOn0, realToggle0
NS.Hub = { go = function(kind) hubCalls[#hubCalls + 1] = "go " .. tostring(kind) return hubAnswer end, on = function() return hubOn end }
-- a hub that does not open it: the window's own way; no hub at all: the same
hubAnswer = false
Win.toggle(false)
NS.Compendium.toggle(true)
t.eq(NS.Compendium.map(), true, "the hub answers false: Map still opens Candle's window")
t.ok(winShown() and Win.currentView().key == "zone", "through NS.Window.openOn")
NS.Hub = nil
Win.toggle(false)
NS.Compendium.toggle(true)
t.eq(NS.Compendium.map(), true, "no NS.Hub: Map opens Candle's window")
t.ok(winShown() and not NS.Compendium.shown(), "shown, the Compendium aside")
Win.showView("search")
NS.Compendium.toggle(true)
t.ok(NS.Compendium.map() == true and Win.currentView().key == "zone", "no NS.Hub, the window on its Search view: Map brings its map back")
-- nothing can open it: false, said, the Compendium stays
local realOpenOn = Win.openOn
Win.openOn = function() return false end
Win.toggle(false)
NS.Compendium.toggle(true)
client.chat = {}
t.eq(NS.Compendium.map(), false, "no way to open the window: false")
t.ok(client.said("Map: Candle's map could not be opened.") ~= nil and NS.Compendium.shown(), "said, and the Compendium stays open")
Win.openOn, NS.Hub = realOpenOn, realHub
-- the REAL hub switched on, the Compendium still a window of its own (review of S23, SF2; nobody can switch it on
-- today): "Show on map" and Map both open Candle's window and the Compendium steps aside
t.ok(type(realHub) == "table" and realHub.set(true) == true and realHub.on() == true, "(the real hub, switched on)")
Win.toggle(false)
NS.Compendium.toggle(true)
client.chat = {}
t.eq(WMap.show({ zone = "Durotar", x = 52.4, y = 43.1 }), true, "the real hub on: Show on map opens")
frame()
t.ok(winShown() and Win.currentView().key == "zone" and Win.state.zone == "m1411" and select(2, WMap.spot()) == true,
  "Candle's window at the place, marked")
t.ok(not NS.Compendium.shown(), "and the Compendium is not left over the map")
Win.toggle(false)
NS.Compendium.toggle(true)
t.eq(NS.Compendium.map(), true, "the real hub on: Map opens")
t.ok(winShown() and Win.currentView().key == "zone" and not NS.Compendium.shown(), "Candle's window on its map, the Compendium aside")
realHub.set(false)
t.eq(realHub.on(), false, "(the hub switched off again)")
untouched("the Map button, every way")
t.eq(NS.WorldMap.opened.asked, 0, "WorldMap's opener of the game's map was never asked")

t.eq(#caughtErr, 0, "no error caught (" .. table.concat(caughtErr, " | ") .. ")")

t.done("wikimap_mock")
