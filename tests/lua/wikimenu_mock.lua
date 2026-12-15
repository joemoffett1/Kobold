-- The wiki menu, the corner spot and the wiki key (ticket M1-096, 2026-12-15; notes/wiki-menu.md): WikiMenu.lua and
-- the parts that open it (HubTabMonsters.lua, HubTabItems.lua, HubTabProfs.lua, HubSidePage.lua, Keys.lua,
-- Bindings.xml) in the whole addon on the shared stand-in client, the real data, the REAL window and shelf, the hub on.
--   1. the logic: subjects, a shelf row as a subject, GUIDs, item links, which have a page
--   2. a monster tile: the right button registered; a right-click opens the menu (a popup of the window's catcher,
--      each row its own box a level above with a HIGHLIGHT texture), picks nothing, moves nothing; the left click
--      still picks; "Open wiki page" opens the creature's page in the window; Escape and a click outside close it
--   3. "Copy name": a box with the name, selected; the ONE box that takes the keyboard without a click in it, on the
--      player's press; read only; a repaint keeps it; Escape, Enter, a click outside give the keyboard back
--   4. an item row: right-click menu, the corner spot shown on hover and its click; the left click still opens the page
--   5. the Professions tab: a recipe (item), a trainer (npc), a herb or ore (object: no page, greyed)
--   6. the monster at the side: a right-click on its top line
--   7. no page for it: "Open wiki page" greyed with "no page for this", Copy name works
--   8. the key: its binding (unset), a frame of ours under the mouse, the game's tooltip (item, unit), the mouseover
--      unit, nothing (one quiet chat line), no page; the game's tooltip only read; the window closed
--   9. nothing reaches NS.Game; no error caught
-- NOT seen in game.
--   luajit tests/lua/wikimenu_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
local has = {}
for _, f in ipairs(files) do has[f] = true end
if not has["WikiMenu.lua"] then files[#files + 1] = "WikiMenu.lua" end      -- until the merger adds its .toc line

local S = client.defaultState()
S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
client.install(S)
client.events.PLAYER_REGEN_DISABLED, client.events.PLAYER_REGEN_ENABLED = true, true   -- the game has them (Keys.lua, Settings.lua)
_G.UISpecialFrames = {}
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
local PROFS = { [1] = { 212, 171 }, [2] = { 245, 182 }, [5] = { 130, 185 }, [6] = { 225, 129 } }
_G.GetProfessions = function() return 1, 2, nil, nil, 5, 6 end
_G.GetProfessionInfo = function(i) local p = PROFS[i] if p then return "x", 0, p[1], 300, 0, 0, p[2] end end
local shiftDown = false
_G.IsShiftKeyDown = function() return shiftDown end
_G.KC_WIDGET_LEVELS = true                                   -- the stand-in answers frame levels (review M3)
UIParent.width, UIParent.height = 1920, 1080                  -- the screen in UI units (the clamp's bounds)
_G.IsModifiedClick = function() return false end

-- every frame made from now on: the buttons its RegisterForClicks names; an edit box keeps who has the keyboard and
-- what was done to it (as typing_mock's)
local focused, focusLog = nil, {}
local mouseOn = {}                                            -- frame -> true: the pointer is over it
local bornShown = false                                       -- frames made now start shown, as the game's do
local CF = _G.CreateFrame
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  if bornShown then fr.shown = true end
  rawset(fr, "RegisterForClicks", function(self, ...) rawset(self, "clicks", { ... }) end)
  -- recorded for the rules: a texture's draw layer, the screen clamp, the pointer over a frame, the effective scale
  local ct = fr.CreateTexture
  rawset(fr, "CreateTexture", function(self, name, layer, ...) local tx = ct(self, name, layer, ...) rawset(tx, "layer", layer) return tx end)
  rawset(fr, "SetClampedToScreen", function(self, v) rawset(self, "clamped", v) end)
  rawset(fr, "IsMouseOver", function(self) return mouseOn[self] == true end)
  rawset(fr, "GetEffectiveScale", function() return 1 end)
  if kind == "EditBox" then
    fr.text, fr.sets, fr.highlights = "", {}, 0
    rawset(fr, "SetText", function(self, s)
      s = tostring(s or "")
      self.sets[#self.sets + 1] = { text = s, focus = focused == self }
      if s == self.text then return end
      self.text = s
      local fn = self.scripts and self.scripts.OnTextChanged
      if type(fn) == "function" then fn(self, false) end
    end)
    rawset(fr, "GetText", function(self) return self.text end)
    rawset(fr, "SetFocus", function(self) focused = self focusLog[#focusLog + 1] = { box = self, what = "set" } end)
    rawset(fr, "ClearFocus", function(self) if focused == self then focused = nil end focusLog[#focusLog + 1] = { box = self, what = "clear" } end)
    rawset(fr, "HasFocus", function(self) return focused == self end)
    rawset(fr, "HighlightText", function(self) self.highlights = self.highlights + 1 end)
  end
  return fr
end
local function hasClick(f, b)
  for _, x in ipairs(rawget(f, "clicks") or {}) do if x == b then return true end end
  return false
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order (and WikiMenu.lua): " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HS, WM, Wiki = NS.Window, NS.Hub, NS.HubShelf, NS.WikiMenu, NS.Wiki
local T, TI, P, SP = NS.HubTabMonsters, NS.HubTabItems, NS.HubTabProfs, NS.HubSidePage
local kdb = client.kdb
kdb.load(true)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end
if NS.HubZoneJob and NS.HubZoneJob.setClock then NS.HubZoneJob.setClock(false) end

_G.NS_GAME_TOUCHED = false
for k, v in pairs(NS.Game) do
  if type(v) == "function" and (k == "track" or k == "share" or k == "abandon") then
    NS.Game[k] = function(...) _G.NS_GAME_TOUCHED = k return v(...) end
  end
end
-- the chat link: a left click on an item row asks it (it answers no without shift and the chat box); the menu, the spot's
-- own click and the key never may (counted between the left clicks, review L9)
local chatLinks = 0
do
  local real = NS.Game.chatLink
  if type(real) == "function" then NS.Game.chatLink = function(...) chatLinks = chatLinks + 1 return real(...) end end
end

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function slotFrame(k) local b = W.built() local r = b and b.hub and b.hub.slots[k] return r and r.frame end
local function shelfView() local f = slotFrame("shelf") return f and HS.view(f) end
local function body() local v = shelfView() return v and v.bodyFrame end
local function popup() local f, kind = W.popupShown() return f, kind end
local function cur() local c = Wiki.current() return c and c.kind, c and tonumber(c.id) end
local function settleShelf() for _ = 1, 600 do if not NS.HubShelfData.step() then break end end frames(0.2) end

ok(type(WM) == "table" and type(WM.open) == "function", "NS.WikiMenu is there")
-- the spot's frames start shown, as a new frame does in the game (the stand-in's start hidden): it must hide itself
do
  local realSpot = WM.spot
  WM.spot = function(...) bornShown = true local r = realSpot(...) bornShown = false return r end
end
eq(WM.made, 0, "at load: not one frame of the menu made")

-- ============================================================ 1. the logic
do
  local s = WM.subject("creature", "3143", "Gornek")
  ok(s and s.kind == "creature" and s.id == 3143 and s.name == "Gornek", "a subject: kind, id as a number, name")
  eq(WM.subject("place", 1), nil, "a kind that is not a subject")
  eq(WM.subject("item", 0), nil, "no id, no subject")
  local function sr(tab, row) local x = WM.subjectOfRow(tab, row) return x and (x.kind .. ":" .. x.id) or "nil" end
  eq(sr("mob", { kind = "creature", id = 3098, name = "Mottled Boar" }), "creature:3098", "a monster row: a creature")
  eq(sr("npc", { kind = "creature", id = 3143, name = "Gornek" }), "npc:3143", "an NPC row: a person")
  eq(sr("item", { kind = "creature", id = 3164, vendor = true }), "npc:3164", "a vendor row: a person")
  eq(sr("prof", { kind = "creature", id = 3965, profId = 182 }), "npc:3965", "a trainer row: a person")
  eq(sr("item", { kind = "item", id = 2589, name = "Linen Cloth" }), "item:2589", "an item row: an item")
  eq(sr("prof", { kind = "recipe", id = 2555, link = { kind = "item", id = 2555 } }), "item:2555", "a recipe row: its item")
  eq(sr("gath", { kind = "node", id = 1617 }), "object:1617", "a herb or ore row: an object")
  eq(sr("take", { kind = "quest", id = 788 }), "quest:788", "a quest row: a quest")
  eq(sr("place", { kind = "place", id = 1411 }), "nil", "a place row: not a subject of the menu")
  local k, id = WM.guidOf("Creature-0-1-0-1-3143-0000000001")
  ok(k == "creature" and id == 3143, "a creature's GUID: its NPC id")
  k, id = WM.guidOf("Vehicle-0-1-0-1-27354-0000000001")
  ok(k == "creature" and id == 27354, "a vehicle's GUID: a creature")
  k, id = WM.guidOf("GameObject-0-1-0-1-1617-0000000001")
  ok(k == "object" and id == 1617, "an object's GUID: an object")
  eq(WM.guidOf("Player-1-0001"), nil, "a player's GUID: nothing")
  eq(WM.guidOf("Pet-0-1-0-1-3143-0000000001"), nil, "a pet's GUID: nothing (its name is a player's own text)")
  eq(WM.guidProbe("Player-1-0001"), "Player (not kept)", "a probe keeps a player's GUID's kind only")
  eq(WM.guidOf(nil), nil, "no GUID: nothing")
  eq(WM.itemOfLink("|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r"), 2589, "an item link: its id")
  eq(WM.itemOfLink("nothing"), nil, "not a link: nothing")
  ok(WM.hasPage(WM.subject("creature", 3143)), "a creature of the data has a page")
  ok(WM.hasPage(WM.subject("item", 2589)), "an item of the data has a page")
  ok(not WM.hasPage(WM.subject("creature", 999999)), "a creature the data lacks has none")
  ok(not WM.hasPage(WM.subject("object", 1617)), "an object has no page of ours")
  local _, n = WM.hasPage(WM.subject("creature", 3143))
  eq(WM.nameOf(WM.subject("creature", 3143)), n, "a name from the data when the subject has none")
end

-- ============================================================ 2. a monster tile, the hub on (Durotar)
client.slash("hub on")
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
client.slash("")
settleShelf()
ok(W.hubShown(), "the hub shows")
HS.pressTab(slotFrame("shelf"), "mob")
frames(0.1)
local slots = T.slots(body()) or {}
local s1 = slots[1]
local row1 = s1 and s1.tile and s1.tile.row
if not ok(row1 and row1.kind == "creature", "the Monsters tab's first tile is a creature") then t.done("wikimenu_mock") end
ok(hasClick(s1.b, "LeftButtonUp") and hasClick(s1.b, "RightButtonUp"), "the tile registers the left AND the right button")
ok(WM.tagOf(s1.b) ~= nil, "the tile carries its subject for the wiki key")
H.select(nil)
local hist0 = #Wiki.history()
local made0 = WM.made
s1.b.scripts.OnClick(s1.b, "RightButton")
local pf, pk = popup()
local v = WM.view()
ok(pf ~= nil and pf == v.menuFrame and pk == "wikiMenu", "a right-click on a tile: the wiki menu, a popup of the window (" .. tostring(pk) .. ")")
ok(W.built().catcher.shown == true, "the window's catcher is up under it (a click outside closes it)")
eq(v.head, row1.name, "its first line names the monster")
eq(v.rows.open.text, "Open wiki page", "a row: Open wiki page")
eq(v.rows.copy.text, "Copy name", "a row: Copy name")
ok(v.rows.open.enabled and v.rows.open.note == nil, "a monster of the data: Open wiki page is not greyed")
ok(v.rows.open.b ~= v.rows.copy.b and v.rows.open.b.parent == v.menuFrame, "each row its own box, in the menu")
ok(v.rows.open.hl ~= nil and v.rows.copy.hl ~= nil, "each row has a HIGHLIGHT texture")
eq(v.rows.open.hl and v.rows.open.hl.layer, "HIGHLIGHT", "the open row's texture is drawn in the HIGHLIGHT layer")
eq(v.rows.copy.hl and v.rows.copy.hl.layer, "HIGHLIGHT", "the copy row's texture is drawn in the HIGHLIGHT layer")
do
  local ml = v.menuFrame:GetFrameLevel()
  ok(type(ml) == "number", "the menu has a frame level (" .. tostring(ml) .. ")")
  eq(v.rows.open.b:GetFrameLevel(), (ml or 0) + 1, "the open row is a level above the menu")
  eq(v.rows.copy.b:GetFrameLevel(), (ml or 0) + 1, "the copy row is a level above the menu")
end
eq(rawget(v.menuFrame, "clamped"), true, "the menu is clamped to the screen")
ok(hasClick(v.rows.open.b, "LeftButtonUp"), "a row registers its clicks")
eq(H.selected(), nil, "the right-click picked nothing")
eq(#Wiki.history(), hist0, "the right-click moved no history")
ok(focused == nil, "the menu opening gives no box the keyboard")
ok(WM.made > made0, "the menu is made on the first right-click, not before")
-- at the screen's bottom right corner: the whole menu stays on the screen (our own clamp, not only the game's)
do
  W.escape()
  local realGCP = rawget(_G, "GetCursorPosition")
  _G.GetCursorPosition = function() return 1915, 5 end
  s1.b.scripts.OnClick(s1.b, "RightButton")
  local xy, mf = WM.state.xy, WM.view().menuFrame
  ok(xy and xy[1] + mf.width <= 1920 and xy[1] >= 0, "the pointer at the right edge: the menu pulled left onto the screen (x " .. tostring(xy and xy[1]) .. ", w " .. tostring(mf.width) .. ")")
  ok(xy and xy[2] - mf.height >= 0 and xy[2] <= 1080, "the pointer at the bottom: the menu pulled up onto the screen (y " .. tostring(xy and xy[2]) .. ", h " .. tostring(mf.height) .. ")")
  eq(WM.state.at, "cursor", "placed at the pointer")
  _G.GetCursorPosition = function() return 300, 700 end
  W.escape()
  s1.b.scripts.OnClick(s1.b, "RightButton")
  xy = WM.state.xy
  ok(xy and xy[1] == 302 and xy[2] == 698, "away from the edges: at the pointer, unmoved (" .. tostring(xy and xy[1]) .. ", " .. tostring(xy and xy[2]) .. ")")
  _G.GetCursorPosition = realGCP
end
-- Escape closes it (the window's one Escape order: a popup first)
W.escape()
eq((popup()), nil, "Escape closes the menu")
ok(W.frame():IsShown(), "and only the menu: the window stays")
-- a click outside closes it
s1.b.scripts.OnClick(s1.b, "RightButton")
ok(popup() == WM.view().menuFrame, "opened again")
W.built().catcher.scripts.OnClick(W.built().catcher, "LeftButton")
eq((popup()), nil, "a click outside closes it")
-- the left click is unchanged: it picks the monster
s1.b.scripts.OnClick(s1.b, "LeftButton")
frames(0.05)
ok(H.selected() and H.selected().id == row1.id, "the left click still picks the monster (its places, its page at the side)")
eq((popup()), nil, "and opens no menu")
-- Open wiki page: the creature's page in the window
s1.b.scripts.OnClick(s1.b, "RightButton")
local openB = WM.view().rows.open.b
openB.scripts.OnClick(openB, "LeftButton")
frames(0.1)
local ck, cid = cur()
ok(ck == "creature" and cid == row1.id, "Open wiki page: the creature's page (" .. tostring(ck) .. " " .. tostring(cid) .. ")")
eq(H.where(), "page", "in the window")
eq((popup()), nil, "the menu closed")
H.back()
frames(0.1)
eq(H.where(), "hub", "Back: the map again")

-- ============================================================ 3. Copy name
HS.pressTab(slotFrame("shelf"), "mob")
frames(0.05)
slots = T.slots(body()) or {}
s1 = slots[1]
local f0 = #focusLog
s1.b.scripts.OnClick(s1.b, "RightButton")
eq(#focusLog, f0, "the menu opening asks nothing of the keyboard")
local copyB = WM.view().rows.copy.b
copyB.scripts.OnClick(copyB, "LeftButton")
v = WM.view()
local box = v.copyBoxFrame
pf, pk = popup()
ok(pf == v.copyFrame and pk == "wikiCopy", "Copy name: the copy box, a popup of the window (the menu gave way)")
eq(box and box.text, s1.tile.row.name, "the name in the box")
ok(focused == box, "the box has the keyboard: the player's press asked for it")
ok(box.highlights > 0, "the name is selected for the game's copy key")
eq(rawget(v.copyFrame, "clamped"), true, "the copy box is clamped to the screen")
ok(v.copyHint and v.copyHint:find("Ctrl+C", 1, true), "the box says how to copy (" .. tostring(v.copyHint) .. ")")
local sets = 0
for i = f0 + 1, #focusLog do if focusLog[i].what == "set" then sets = sets + 1 end end
eq(sets, 1, "one SetFocus, on the press")
-- read only: a key typed puts the name back
box.text = box.text .. "x"
box.scripts.OnTextChanged(box, true)
eq(box.text, s1.tile.row.name, "read only: a key typed puts the name back")
-- a repaint keeps the keyboard and the text
W.paint()
frames(0.3)
ok(focused == box, "a repaint does not take the keyboard away")
eq(box.text, s1.tile.row.name, "nor the name")
box.scripts.OnEscapePressed(box)
ok(focused == nil, "Escape gives the keyboard back")
eq((popup()), nil, "and closes the box")
-- Enter
s1.b.scripts.OnClick(s1.b, "RightButton")
copyB.scripts.OnClick(copyB, "LeftButton")
ok(focused == box, "Copy name again: the keyboard")
box.scripts.OnEnterPressed(box)
ok(focused == nil and popup() == nil, "Enter gives the keyboard back and closes")
-- a click outside
s1.b.scripts.OnClick(s1.b, "RightButton")
copyB.scripts.OnClick(copyB, "LeftButton")
W.built().catcher.scripts.OnClick(W.built().catcher, "LeftButton")
ok(focused == nil and popup() == nil, "a click outside gives the keyboard back and closes")
-- the window closing
s1.b.scripts.OnClick(s1.b, "RightButton")
copyB.scripts.OnClick(copyB, "LeftButton")
W.toggle(false)
frames(0.05)
ok(focused == nil, "the window closing gives the keyboard back")
client.slash("")
frames(0.1)

-- ============================================================ 4. an item row (Orgrimmar)
S.map = 1454
client.fire("ZONE_CHANGED_NEW_AREA")
frames(0.1)
HS.pressTab(slotFrame("shelf"), "item")
for _ = 1, 400 do
  frames(1 / 60)
  local sv = shelfView()
  if sv and sv.body == "item" and not TI.busy({ zone = W.state.zone }) then break end
end
frames(0.1)
local rec = TI.record(body())
local w1 = rec and rec.rows and rec.rows[1]
if not ok(w1 and w1.row and w1.row.kind == "item", "the Items tab's first row is an item") then t.done("wikimenu_mock") end
ok(hasClick(w1.b, "LeftButtonUp") and hasClick(w1.b, "RightButtonUp"), "an item row registers the left and the right button")
w1.b.scripts.OnClick(w1.b, "RightButton")
v = WM.view()
ok(popup() == v.menuFrame and v.subject.kind == "item" and v.subject.id == w1.row.id, "a right-click on an item row: the menu for that item")
eq(v.head, w1.row.name, "named")
W.escape()
-- the corner spot
local sp = w1.spot
ok(sp and sp.b, "the item row has a corner spot")
ok(sp.b.shown == false, "the spot is hidden while the pointer is elsewhere")
ok(sp.fs.text == "i", "the spot's letter (" .. tostring(sp.fs.text) .. ")")
ok(sp.b.width >= 6 and sp.b.width <= 10 and sp.b.height == sp.b.width, "the spot is small: about 9 px square (" .. tostring(sp.b.width) .. ")")
local pt = sp.b.point or {}
ok(pt[1] == "BOTTOMRIGHT" and pt[2] == w1.icon and pt[3] == "BOTTOMRIGHT", "the spot sits in the icon's far (bottom right) corner")
do
  -- how much of the icon it covers: the part of the spot inside the icon's bottom right corner
  local inX, inY = math.max(0, sp.b.width - (pt[4] or 0)), math.max(0, sp.b.height + (pt[5] or 0))
  local iw, ih = (w1.icon.width or 0), (w1.icon.height or 0)
  if iw == 0 then iw, ih = 18, 18 end
  local share = (inX * inY) / (iw * ih)
  ok(share <= 0.10, "the spot covers at most 10% of the icon (" .. string.format("%.1f", share * 100) .. "%)")
end
do
  -- it stays inside its own row (no part over the next row's top): the icon's gap to the row's bottom >= the spot's drop
  local rh, ih = (w1.b.height or 0), (w1.icon.height or 18)
  if ih == 0 then ih = 18 end
  ok(rh == 0 or -(pt[5] or 0) <= (rh - ih) / 2, "the spot stays inside its row (" .. tostring(-(pt[5] or 0)) .. " px down, row " .. tostring(rh) .. ")")
end
local w3 = rec.rows[3]
ok(w3 and w3.spot and w3.spot.b.shown == false, "a row never pointed at: its spot hidden")
mouseOn[w1.b] = true
w1.b.scripts.OnEnter(w1.b)
ok(sp.b.shown == true, "the pointer on the row: the spot shows")
mouseOn[w1.b] = nil
w1.b.scripts.OnLeave(w1.b)
ok(sp.b.shown == false, "the pointer off the row: the spot goes")
-- the pointer from the row onto the spot (the row gets OnLeave, the pointer is over the spot): the spot stays
w1.b.scripts.OnEnter(w1.b)
mouseOn[sp.b] = true
w1.b.scripts.OnLeave(w1.b)
ok(sp.b.shown == true, "the pointer onto the spot: it stays")
sp.b.scripts.OnEnter(sp.b)
ok(w1.hoverFill.shown == true, "and the row's hover fill is kept while on the spot")
-- the pointer leaves the spot (and the row): its own OnLeave hides it
mouseOn[sp.b] = nil
sp.b.scripts.OnLeave(sp.b)
ok(sp.b.shown == false, "the pointer off the spot and the row: the spot goes on its own leave")
ok(w1.hoverFill.shown ~= true, "and the row's fill with it")
-- what the spot takes: ONLY a plain left click. A shift-click on it is the row's (the chat link); the right button too
ok(hasClick(sp.b, "LeftButtonUp") and hasClick(sp.b, "RightButtonUp"), "the spot hears both buttons (to pass on what is not its own)")
do
  local presses = {}
  local realPR = TI.pressRow
  TI.pressRow = function(o, w, button) presses[#presses + 1] = { w = w, button = button, shift = shiftDown } return true end
  w1.b.scripts.OnEnter(w1.b)
  shiftDown = true
  sp.b.scripts.OnClick(sp.b, "LeftButton")
  shiftDown = false
  ok(#presses == 1 and presses[1].w == w1 and presses[1].shift, "a shift-click on the spot reaches the row's own click (the chat link)")
  eq((popup()), nil, "and opens no menu")
  presses = {}
  sp.b.scripts.OnClick(sp.b, "RightButton")
  eq(#presses, 0, "the right button on the spot: not the row's press")
  ok(popup() == WM.view().menuFrame, "but the row's right-click: the menu")
  W.escape()
  sp.b.scripts.OnClick(sp.b, "LeftButton")
  eq(#presses, 0, "a plain left click on the spot: not the row's press")
  TI.pressRow = realPR
end
w1.b.scripts.OnEnter(w1.b)
sp.b.scripts.OnClick(sp.b, "LeftButton")
v = WM.view()
ok(popup() == v.menuFrame and v.subject.id == w1.row.id, "the spot's click: the same menu for that item")
W.escape()
eq(chatLinks, 0, "the menu, the copy box and the spot's own click never asked the chat link")
-- the left click is unchanged: the item's page
w1.b.scripts.OnClick(w1.b, "LeftButton")
local links1 = chatLinks
frames(0.1)
ck, cid = cur()
ok(ck == "item" and cid == w1.row.id, "the left click still opens the item's page")
H.back()
frames(0.1)

-- ============================================================ 5. the Professions tab (Orgrimmar)
H.setTab("prof")
HS.pressTab(slotFrame("shelf"), "prof")
for _ = 1, 400 do
  frames(1 / 60)
  local sv = shelfView()
  if sv and sv.body == "prof" and not P.busy({ zone = W.state.zone }) then break end
end
frames(0.05)
local po = P.objOf(body())
for i, c in ipairs(po.cells) do if c.data and c.data.id == 171 then P.pressCell(body(), i) end end   -- Alchemy: recipes
for _ = 1, 200 do frames(1 / 60) if not P.busy({ zone = W.state.zone }) then break end end
local function firstOf(kind)
  for _, col in ipairs({ po.colL, po.colR }) do
    for i, r in ipairs(col.rows) do if r.data and r.data.kind == kind and r.b.shown ~= false then return r, col, i end end
  end
end
local rr = firstOf("recipe")
if ok(rr, "a recipe row in Orgrimmar") then
  ok(hasClick(rr.b, "RightButtonUp"), "a recipe row registers the right button")
  rr.b.scripts.OnClick(rr.b, "RightButton")
  v = WM.view()
  ok(popup() == v.menuFrame and v.subject.kind == "item", "a right-click on a recipe: the menu for its item")
  W.escape()
  ok(rr.spot and rr.spot.b, "a recipe row has the corner spot")
  rr.b.scripts.OnEnter(rr.b)
  ok(rr.spot.b.shown == true, "shown on hover")
  rr.b.scripts.OnLeave(rr.b)
end
local tr = firstOf("creature")
if ok(tr, "a trainer row in Orgrimmar") then
  tr.b.scripts.OnClick(tr.b, "RightButton")
  v = WM.view()
  ok(popup() == v.menuFrame and v.subject.kind == "npc", "a right-click on a trainer: the menu for that person")
  ok(H.selected() == nil or H.selected().id ~= tr.data.id, "and nothing picked")
  W.escape()
  tr.b.scripts.OnEnter(tr.b)
  ok(not (tr.spot and tr.spot.b.shown), "a trainer's row shows no item spot")
  tr.b.scripts.OnLeave(tr.b)
end
-- a herb: pick Herbalism, find a node row
do
  for i, c in ipairs(po.cells) do if c.data and c.data.id == 182 then P.pressCell(body(), i) end end
  for _ = 1, 200 do frames(1 / 60) if not P.busy({ zone = W.state.zone }) then break end end
  local nr = firstOf("node")
  if nr then
    nr.b.scripts.OnClick(nr.b, "RightButton")
    v = WM.view()
    ok(v.subject.kind == "object" and not v.rows.open.enabled and v.rows.open.note == "no page for this",
      "a herb or ore: an object, Open wiki page greyed, \"no page for this\"")
    ok(v.rows.copy.enabled, "its name can still be copied")
    W.escape()
  else
    io.write("NOTE: no herb row in Orgrimmar; the object case is checked in 7\n")
  end
end

-- ============================================================ 6. the monster at the side (Durotar)
S.map = 1411
client.fire("ZONE_CHANGED_NEW_AREA")
frames(0.1)
H.setTab("mob")
HS.pressTab(slotFrame("shelf"), "mob")
frames(0.1)
slots = T.slots(body()) or {}
s1 = slots[1]
s1.b.scripts.OnClick(s1.b, "LeftButton")
frames(0.2)
eq(W.sideHolds(), "sidePage", "a monster at the side")
local spo = SP.objOf(slotFrame("sidePage"))
ok(spo and spo.top and spo.top.scripts.OnMouseUp, "the side page's top line takes a right-click")
spo.top.scripts.OnMouseUp(spo.top, "RightButton")
v = WM.view()
ok(popup() == v.menuFrame and v.subject.kind == "creature" and v.subject.id == s1.tile.row.id,
  "a right-click on the monster at the side: the menu for it")
W.escape()
local sel = H.selected()
spo.top.scripts.OnMouseUp(spo.top, "LeftButton")
eq((popup()), nil, "the left button there opens nothing")
eq(H.selected(), sel, "and changes nothing")
-- a drop row at the side: the right button opens the menu for its item, and only that (review L1); its corner spot
do
  local sf = slotFrame("sidePage")
  for _ = 1, 4000 do if not SP.step(sf, 0.3) then break end end
  frames(0.1)
  local dw
  for _, w in ipairs(spo.pools and spo.pools.row or {}) do
    if w.b.shown ~= false and type(w.item) == "table" and type(w.item.link) == "table" and w.item.link.kind == "item" then dw = w break end
  end
  if ok(dw, "a drop row at the side") then
    ok(hasClick(dw.b, "RightButtonUp"), "a drop row registers the right button")
    local h0, sel0 = #Wiki.history(), H.selected()
    dw.b.scripts.OnClick(dw.b, "RightButton")
    frames(0.05)
    v = WM.view()
    ok(popup() == v.menuFrame and v.subject.kind == "item" and v.subject.id == dw.item.link.id, "a right-click on a drop: the menu for that item")
    eq(#Wiki.history(), h0, "no page opened by the right-click")
    eq(H.selected(), sel0, "nothing picked")
    W.escape()
    ok(dw.spot and dw.spot.b and dw.spot.b.shown == false, "a drop row has a corner spot, hidden")
    mouseOn[dw.b] = true
    dw.b.scripts.OnEnter(dw.b)
    ok(dw.spot.b.shown == true, "shown with the pointer on the drop row")
    mouseOn[dw.b] = nil
    dw.b.scripts.OnLeave(dw.b)
    ok(dw.spot.b.shown == false, "gone when it leaves")
  end
end
H.select(nil)
frames(0.1)

-- ============================================================ 7. no page for it
do
  ok(WM.open(WM.subject("creature", 999999, "Nobody Known")), "the menu for a creature the data lacks")
  v = WM.view()
  ok(not v.rows.open.enabled, "Open wiki page is greyed")
  eq(v.rows.open.note, "no page for this", "\"no page for this\" beside it")
  local h0 = #Wiki.history()
  eq((WM.press("open")), false, "pressing it opens nothing")
  eq(#Wiki.history(), h0, "no history moved")
  ok(WM.press("copy"), "Copy name works")
  eq(WM.view().copyBoxFrame.text, "Nobody Known", "with its name")
  WM.closeCopy("test")
  ok(focused == nil, "and gives the keyboard back")
end

-- ============================================================ 8. the key
do
  local xml = io.open(dir .. "/Bindings.xml", "r"):read("*a")
  local bind = xml:match("<Binding[^>]-name=\"KOBOLDSCANDLE_WIKI\"[^>]*>(.-)</Binding>")
  ok(bind and bind:find("KoboldsCandle_WikiUnderMouse()", 1, true), "Bindings.xml has KOBOLDSCANDLE_WIKI calling KoboldsCandle_WikiUnderMouse()")
  local tag = xml:match("<Binding[^>]-name=\"KOBOLDSCANDLE_WIKI\"[^>]*>")
  ok(tag and not tag:find("default", 1, true), "with no default key (unset until the player sets it)")
  ok(tag and not tag:find("header", 1, true), "and no second header (Kobold's Candle's header is on the first binding)")
  eq(_G.BINDING_NAME_KOBOLDSCANDLE_WIKI, "Open wiki page for what is under the mouse", "its name in the game's Key Bindings")
  ok(type(_G.KoboldsCandle_WikiUnderMouse) == "function", "the binding's function is there")

  -- the game's tooltip: getters only, every other key read or written is recorded
  local touched, inKey = {}, false
  local tipState = { shown = false }
  local GT = setmetatable({}, {
    __index = function(_, k)
      if k == "IsShown" then return function() return tipState.shown end end
      if k == "GetItem" then return function() return tipState.iname, tipState.link, tipState.iid end end
      if k == "GetUnit" then return function() return tipState.uname, tipState.unit end end
      if inKey then touched[#touched + 1] = "read " .. tostring(k) end
      return function() if inKey then touched[#touched + 1] = "called " .. tostring(k) end end
    end,
    __newindex = function(_, k) touched[#touched + 1] = "wrote " .. tostring(k) end })
  -- what the key itself reads (other parts of the addon read the tooltip on their own hover and page paths)
  local realSUM = WM.subjectUnderMouse
  WM.subjectUnderMouse = function(...) inKey = true local a, b = realSUM(...) inKey = false return a, b end
  local realGT, realFoci, realUG, realUN = _G.GameTooltip, _G.GetMouseFoci, _G.UnitGUID, _G.UnitName
  local foci, mo = {}, nil
  _G.GameTooltip = GT
  _G.GetMouseFoci = function() return foci end
  _G.UnitGUID = function(u) if u == "mouseover" or u == tipState.unit then return mo end return realUG and realUG(u) end
  _G.UnitName = function(u) if u == "mouseover" then return "Someone" end return realUN and realUN(u) end
  local function press() local c0 = #client.chat _G.KoboldsCandle_WikiUnderMouse() frames(0.1) return #client.chat - c0 end

  -- a frame of ours under the mouse: a tile, and a frame inside a tile (its overlay)
  HS.pressTab(slotFrame("shelf"), "mob")
  frames(0.05)
  slots = T.slots(body()) or {}
  local s2 = slots[2] or slots[1]
  foci = { s2.over }
  eq(press(), 0, "the key over a tile: no chat line")
  ck, cid = cur()
  ok(ck == "creature" and cid == s2.tile.row.id, "the key over a frame inside a tile: that monster's page, no menu")
  eq((popup()), nil, "no menu for the key")
  eq(WM.probes.under, "ours", "found as a frame of ours")
  H.back()
  frames(0.1)
  -- the game's tooltip on an item (a bag slot)
  foci = {}
  tipState = { shown = true, iname = "Linen Cloth", link = "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r" }
  eq(press(), 0, "the key over an item in a bag: no chat line")
  ck, cid = cur()
  ok(ck == "item" and cid == 2589, "the item's page, from the game's tooltip (" .. tostring(ck) .. " " .. tostring(cid) .. ")")
  eq(WM.probes.under, "tooltip item", "read from the tooltip's item")
  H.back()
  frames(0.1)
  -- the game's tooltip on a creature in the world
  tipState = { shown = true, uname = "Gornek", unit = "mouseover" }
  mo = "Creature-0-1-0-1-3143-0000000001"
  press()
  ck, cid = cur()
  ok(ck == "creature" and cid == 3143, "the key over a creature in the world: its page (" .. tostring(ck) .. " " .. tostring(cid) .. ")")
  eq(WM.probes.under, "tooltip unit", "read from the tooltip's unit and its GUID")
  H.back()
  frames(0.1)
  -- the tooltip hidden: the mouseover unit alone
  tipState = { shown = false }
  press()
  ck, cid = cur()
  ok(ck == "creature" and cid == 3143 and WM.probes.under == "mouseover", "the tooltip hidden: the mouseover unit's GUID")
  H.back()
  frames(0.1)
  -- nothing: one quiet line
  mo = nil
  local hn = #Wiki.history()
  eq(press(), 1, "nothing under the mouse: ONE chat line")
  ok(client.chat[#client.chat]:find("Nothing under the mouse that Candle has a page for.", 1, true), "it says so (" .. tostring(client.chat[#client.chat]) .. ")")
  eq(#Wiki.history(), hn, "and opens nothing")
  -- a player: nothing
  mo = "Player-1-0002"
  eq(press(), 1, "a player under the mouse: the same one line")
  -- a player's name is never stored or printed (review M4): a mouseover player, a tooltip of a player
  do
    local PNAME = "Zqxplayername"
    local un0 = _G.UnitName
    _G.UnitName = function(u) if u == "mouseover" then return PNAME end return un0(u) end
    tipState = { shown = true, uname = PNAME, unit = "mouseover" }
    mo = "Player-1-0002"
    local c0 = #client.chat
    press()
    tipState = { shown = false }
    press()
    local leaks = {}
    local function scan(where, x, depth)
      if depth > 4 then return end
      if type(x) == "string" then
        if x:find(PNAME, 1, true) or x:find("Player-1-0002", 1, true) then leaks[#leaks + 1] = where .. ": " .. x end
      elseif type(x) == "table" then
        for k, y in pairs(x) do if type(y) ~= "table" or depth < 3 then scan(where .. "." .. tostring(k), y, depth + 1) end end
      end
    end
    for i = c0 + 1, #client.chat do scan("chat", client.chat[i], 0) end
    scan("WM.log", WM.log, 0)
    scan("WM.probes", WM.probes, 0)
    scan("WM.state", WM.state, 0)
    local vv = WM.view()
    scan("view", { head = vv.head, copyText = vv.copyText, subject = vv.subject }, 0)
    eq(#leaks, 0, "a player under the mouse: the name and the GUID in no chat line, log, probe or view (" .. tostring(leaks[1]) .. ")")
    eq(WM.probes.mouseover, "Player (not kept)", "the probe says a player was there, nothing more")
    _G.UnitName = un0
  end
  -- an object: no page of ours
  mo = "GameObject-0-1-0-1-1617-0000000001"
  eq(press(), 1, "an object: one line")
  ok(client.chat[#client.chat]:find("Candle has no page for", 1, true), "it says Candle has no page for it (" .. tostring(client.chat[#client.chat]) .. ")")
  eq(#Wiki.history(), hn, "and opens nothing")
  -- the window closed: the key opens it on the page
  W.toggle(false)
  frames(0.05)
  tipState = { shown = true, iname = "Linen Cloth", link = "|Hitem:2589|h" }
  mo = nil
  press()
  ok(W.frame():IsShown(), "the window closed: the key opens it")
  ck, cid = cur()
  ok(ck == "item" and cid == 2589, "on the page")
  eq(#touched, 0, "the game's tooltip was only read with IsShown / GetItem / GetUnit (" .. tostring(touched[1]) .. ")")
  ok(focused == nil, "the key gives no box the keyboard")
  -- in a fight: the key still opens the page (plain frames of ours, nothing protected on the path: Hub.go, as /candle);
  -- a copy box open when the fight starts closes and gives the keyboard back (review L3)
  do
    local icl = _G.InCombatLockdown
    _G.InCombatLockdown = function() return true end
    H.back()
    frames(0.05)
    tipState = { shown = true, iname = "Linen Cloth", link = "|Hitem:2589|h" }
    mo = nil
    press()
    ck, cid = cur()
    ok(ck == "item" and cid == 2589, "in a fight: the key opens the page")
    _G.InCombatLockdown = icl
    tipState = { shown = false }
    ok(WM.open(WM.subject("creature", 3143, "Gornek")) and WM.press("copy"), "a copy box opened")
    ok(focused == WM.view().copyBoxFrame, "with the keyboard")
    client.fire("PLAYER_REGEN_DISABLED")
    ok(focused == nil and WM.state.copy == false and popup() == nil, "a fight starts: the copy box closes, the keyboard back to the game")
  end
  _G.GameTooltip, _G.GetMouseFoci, _G.UnitGUID, _G.UnitName = realGT, realFoci, realUG, realUN
  WM.subjectUnderMouse = realSUM
end

-- ============================================================ 8b. the quest page's item lines (QuestSheet's hit areas)
do
  if not W.frame():IsShown() then W.toggle(true) frames(0.1) end
  local content = CreateFrame("Frame", nil, W.frame())
  local sh = NS.QuestSheet.create(content, {})
  sh.n.hit = 0
  local lefts = 0
  local hb = sh:hitOf(0, 0, 100, 16, function() lefts = lefts + 1 end, nil, 2589)
  ok(hasClick(hb, "LeftButtonUp") and hasClick(hb, "RightButtonUp"), "a quest page line registers the left and the right button")
  local h0 = #Wiki.history()
  hb:GetScript("OnClick")(hb, "RightButton")
  v = WM.view()
  ok(popup() == v.menuFrame and v.subject.kind == "item" and v.subject.id == 2589, "a right-click on a reward line: the wiki menu for its item")
  eq(lefts, 0, "and not the line's own click")
  eq(#Wiki.history(), h0, "no page opened")
  W.escape()
  hb:GetScript("OnClick")(hb, "LeftButton")
  eq(lefts, 1, "the left click still does the line's own click")
  eq((popup()), nil, "and opens no menu")
  local hn = sh:hitOf(0, 20, 100, 16, function() lefts = lefts + 1 end, nil, nil)
  hn:GetScript("OnClick")(hn, "RightButton")
  ok(popup() == nil and lefts == 1, "a right-click on a line with no item: nothing")
end

-- ============================================================ 9. the whole run
eq(_G.NS_GAME_TOUCHED, false, "nothing reached NS.Game (track, share, abandon)")
eq(chatLinks, links1, "after the one left click on an item row: the menus, the side page, the key never asked the chat link")
local errs = caughtLines()
eq(#errs, 0, "NS.caught recorded nothing (" .. tostring(errs[1]) .. ")")
t.done("wikimenu_mock")
