-- Kobold's Candle: the window (notes/window.md, notes/standard-window.md), drawn with Skin.lua.  /candle, /candle look
-- Built 2026-11-18 as a full rebuild after three look tests; the standard (and only) window since the same day.
-- One warm brown frame of ours with a gold hairline, a 46 high bar (flame, title, search, Close), the zone's map on
-- the left under a breadcrumb line with a key line under it, the panel (Panel.lua: the zone's list as cards, or the
-- quest box on parchment) on the right, one status line.
-- Since 2026-11-19 (W1, notes/window.md section 11) the window is one host among others: what it shows is a State
-- (State.lua) and every change goes through the state's commands, which say what changed; the window repaints only
-- that (map, marks, list, box, chrome, picker). It draws what the logic answers: Marks.build for the map (givers,
-- turn-ins and the objective spots of tracked quests, the same model as the marks on the game's map),
-- Box.spots for the open quest's start and end, Model for names and zones. It never accepts, completes, abandons,
-- tracks or shares a quest and draws no arrow. Its only writes are its own settings (size, place, zone, marks, More
-- details) and a map pin when the player asks for one.
--
--   NS.Window.toggle([show])        open / close
--   NS.Window.frame()               the window's frame
--   NS.Window.setZone(key)          show a zone ("m1458" ...): the player's pick (clears the search and the filter)
--   NS.Window.open(id [, zone])     open a quest's box (Back returns to the list)
--   NS.Window.back()
--   NS.Window.setFind(text)         the search box's text
--   NS.Window.setAll(bool)          "Show done and not for you"
--   NS.Window.filterMarker(i)       the list shows only that marker's quests (nil: all)
--   NS.Window.passClick(button, via)   S22: a mark hands the map a click that is not its own (notes/hub-mapclick.md)
--   NS.Window.clickLines()          S22: what the map's clicks met, the lines /candle view clicks prints
--   NS.Window.state                 the window's State (State.lua)
--   NS.Window.panel()               its panel (Panel.lua)
--   NS.Window.view                  what the last paints drew (the tests read it): crumb, status, markers, key, map,
--                                   spots, you, picker, sheet, error, and through the panel's view: head, items,
--                                   info, rows, heads, box, boxMark, steps, objectives, open
--                                   (since 2026-11-19 also places = the objective spots drawn, model = Marks.lua's)
--                                   (since MARKS2 a place is a badge: places[i].kind, .how; key = the marks and the
--                                   kinds of place on the map; hovered = the quest ringed; corpse = the body)
--   NS.Window.corpse()              where the character's body is, read now (MARKS2): { dead, map, x, y, line, ... }
--   NS.Window.corpseDebug()         the /candle map debug line about the body (what the client answered)
--   NS.Window.marksMenu([show])     the "Marks" menu over the map: which marks show (the game's map's layers)
--   NS.Window.giverTip(mk) / spotTip(spot)   a mark's hover lines (Marks.lua's, as on the game's map)
--   NS.Window.counts()              what the paints cost so far (review R7): map, marks, model (Marks.build asked),
--                                   paints, listBuild, ...
--   NS.Window.paint()               paints everything again
--   NS.Window.onShown(fn)           fn(true) after the window is shown, fn(false) after it is hidden (every path: a
--                                   toggle, Close, Escape); WorldMarks.lua hears it (the marks on the game's map)
-- Wave C SHELL (2026-11-21, notes/window.md 17; off-game only, NOT seen in game): the window hosts views.
--   NS.Window.view{ key, title, order, build(parent) -> frame, layout(frame, w, h), paint(frame, scopes, env),
--                   onShow(frame), onHide(frame), search = bool }
--                                   registers a view (the same key again replaces it; "zone" is the built-in one:
--                                   the map and the list, order 0, what a fresh open shows). The shell makes its
--                                   button in the top bar, builds its frame once (a plain child of the body), and
--                                   while it shows: layout(frame, w, h) with the body's size (less the quest box's
--                                   column while a quest is open), paint(frame, scopes, env) with what changed.
--                                   search = true: shown while a search is typed (state.find), its button only then.
--                                   (NS.Window.view is also the table of what the last paints drew: a call registers)
--   NS.Window.views()               the views in order: { { key, title, order, search, builtin, shown } }
--   NS.Window.showView(key)         shows a registered view (state:setView); a closed window opens on it
--   NS.Window.openQuest(id)         the quest box: in the zone view as today; beside any other view in a right-hand
--                                   column (the same Panel); Back returns to the view
--   NS.Window.openZone(key [, at])  the zone view at a zone; at = { x, y } (0..1 or 0..100): zoomed 2x about it
--   NS.Window.openOn{ view, find, quest, zone, at, marker }   (review S1 to S3) what a closed window opens on: a
--                                   fresh state, then exactly what is given; see the rule above Win.toggle
--   NS.Window.popup(frame [, onClose]) -> ok [, why], NS.Window.popupClose([frame] [, why]),
--                                   NS.Window.popupShown() -> frame | nil
--                                   ONE popup at a time, a child of the window's full-screen catcher (adoptPopup):
--                                   a click outside or Escape closes it and calls onClose. The zone list, the Marks
--                                   menu and the key ("?") are popups of this kind. Refused while the window is not
--                                   shown; the contract in full above Win.popup (review S5, S6).
--   NS.Window.keyPopup([show])      the key of the map's marks, from the "?" chip beside Marks (review U4)
-- The one window's seams (S01a, 2026-12-13; notes/hub-seams.md; NOT seen in game): with NS.Hub.on() the window is laid
-- out by NS.Hub.rects in five holders (Win.applyHub, Win.hubRects, Win.slotDirty, Win.hideSlots, Win.sideHolds,
-- Win.hubHolder); NS.Window.view{ bar = false } registers a view with no chip in the old bar;
-- NS.Window.marksMenu(show [, anchor [, onClose]]) hangs the Marks menu from a handed button. The hub off: as before.
-- Opening, closing and Escape in the hub (S01b, 2026-12-13; notes/hub-open-close.md; NOT seen in game): Escape is ONE
-- order, Win.escape: an open popup first, then the window, through the stand-in frame in UISpecialFrames as before;
-- only while the game's own map is shown behind the window does a key frame of ours take the keyboard (out of combat,
-- every key but that one Escape passed on: Win.takeKeys, Win.onKey; Win.TAKE_KEYS switches it off). Closing tidies
-- every hub part (Win.hideSlots, the top bar's search box, the wiki page's tooltip). Win.hubLines() is what /candle
-- view adds while the hub is on.
-- The commands and the key binding are in WindowEntry.lua.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Win = NS.Window or {}
NS.Window = Win

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor, max, min = math.floor, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end

Win.SIZE = { w = 1100, h = 660, minW = 940, minH = 560, maxW = 1900, maxH = 1300, bar = 46, crumb = 26, status = 22,
  side = NS.Panel.SIZE.side, markPx = 22, keyH = 24, pickW = 300, pickH = 430, pickLine = 22,
  pickTop = 56, keyW = 210, keyLine = 22 }   -- pickTop: the zone list's filter box and jump links above its lines
Win.BUILD_TRIES = 3          -- a build that fails is tried again on a later open, this many times in all (review WN3)
Win.SHEET_WORD = { lockArt = "Game padlock: not used", progressDots = "Game in-progress: not used" }
Win.MARK_WORD = NS.QuestSheet.MARK_WORD
Win.KEY_WORD = { take = "take", turnin = "turn in", progress = "in progress", lock = "not yet" }
Win.KEY_COLOUR = { take = "yellow", turnin = "yellow", progress = "grey", lock = "red" }   -- progress: always grey (Skin)
Win.KEY_BADGE = { 0.78, 0.70, 0.55 }   -- the key's badges: one quiet colour (the map's are the quests' colours)
Win.RESIZE_EVERY = 0.05      -- at most 20 paints a second during layout size changes (review R7)
Win.MIN_SCALE, Win.MAX_SCALE = 0.85, 2   -- relative to the player's UI scale
Win.LATER = 0.3              -- events are painted together, this long after the first
-- MAPWIN (2026-11-20, notes/window.md 0 and 14): zoom, full screen, coordinates, layers. None of it seen in game.
Win.ZOOM_QUIET = 0.2         -- the marks are merged again for a new zoom once it has been still this long
Win.FULL_MARGIN = 16         -- full screen: the screen less this on each side
Win.MAP_UI_LEVEL = 300       -- the chips over the map (zoom, floor): above every mark and the character (+250)
-- THE ONE WINDOW'S SEAMS (slice S01a, 2026-12-13; notes/hub-seams.md, the build plan's 3.3.7). NOT SEEN IN GAME.
-- With the hub off (NS.Hub.on() false: /candle hub off; the default until M1-081) nothing of it changes what the
-- window does: the old values below are the old layout's. With it on (the default since M1-081, or /candle hub on,
-- at run time) its body is laid out by NS.Hub.rects in five holders, and the
-- window keeps the OLD strata (below the game's "are you sure" boxes, review S01a MF2) EXCEPT while the game's own map
-- window is shown: then it rises one strata so it draws above the game's map (M1-069-D1), its popups and their
-- catcher with it (risk R1). Win.restrata decides; it runs when the window opens, when the game's map shows or hides
-- (WorldMap.lua's listener) and when the layout changes.
Win.STRATA, Win.POPUP_STRATA = "DIALOG", "FULLSCREEN"          -- the hub on, the game's map shown
Win.OLD_STRATA, Win.OLD_POPUP_STRATA = "HIGH", "DIALOG"        -- the hub off, or on with the game's map closed
Win.GRIP_OVER = 50           -- the hub on: the resize corner this far above the holders' base (review S01a MF1)
Win.GRIP_TAB = 18            -- (M1-241) the corner's own tab on the map's corner with both parts away: this square
Win.HUB_KEEP = 8000          -- a saved width or height up to this is kept, whichever layout reads it (one saved size)
Win.HUB_LEVEL = 340          -- the hub's holders over the map's box: above the map's chips (MAP_UI_LEVEL) and marks
Win.HUB_LABEL = {            -- what an empty holder says until its slice registers the slot (the picture hub-seams)
  bar = "Top bar: home, crumbs, search, About this zone, close (slot \"bar\")",
  shelf = "Shelf: eight tabs and one list under the map (slot \"shelf\")",
  side = "Your quests: the cards (slot \"side\")",
  sidePage = "A monster at the side (slot \"sidePage\")",
  -- (M1-238) the map's tools are on the top bar; this slot's holder is one unit at the bar's foot and draws nothing.
  -- It has no words: a label centred on one unit would lie over the bar and the map if the slot were not registered.
  mapTools = "",
}
-- which of State's scopes repaint which slot (the plan's 3.3.2); the hub's own news reach them through host.dirty
Win.SLOT_SCOPES = { bar = { "chrome", "view", "find", "map" }, shelf = { "map", "list", "box" },
  side = { "list", "box" }, sidePage = { "list", "box" }, mapTools = { "chrome", "marks", "list", "box" } }

local w            -- the built window (frames and pools), nil until first opened
local panel        -- its panel (Panel.lua)
local paint
local dirty = {}
local hubApplied = false     -- the layout the built window shows: true = the hub's (Win.applyHub)
local function hubOn()       -- the switch (Hub.lua loads after this file: asked at run time)
  local H = NS.Hub
  if not (type(H) == "table" and type(H.on) == "function") then return false end
  local ok, on = pcall(H.on)
  return ok and on == true
end
Win.hubOn = hubOn
function Win.hubShown() return hubApplied end           -- the layout applied now (the switch may be ahead of it)
local hubRaised = false      -- the hub on AND the game's map shown: the window at Win.STRATA (Win.restrata)
local liftBox, lifted        -- the search box over the catcher (Win.liftSearchBox, S11 review MF4)
function Win.hubRaised() return hubRaised end
-- the window's strata and its popups' now -> window, popups
function Win.strataNow()
  if hubApplied and hubRaised then return Win.STRATA, Win.POPUP_STRATA end
  return Win.OLD_STRATA, Win.OLD_POPUP_STRATA
end

---------------------------------------------------------------------------------------------------------------
-- Saved settings (every key through the typed readers)
---------------------------------------------------------------------------------------------------------------

local function S() return Skin().settings() end

function Win.mapSounds() return S().mapSounds ~= false end
function Win.setMapSounds(on) S().mapSounds = on == true end

-- Blizzard's WorldMapMixin uses the quest log pair. A client without those sounds stays quiet.
local function mapSound(key)
  local play, kit = rawget(_G, "PlaySound"), rawget(_G, "SOUNDKIT")
  if not (isFn(play) and isTable(kit) and Win.mapSounds()) then return end
  local sound = kit[key]
  if type(sound) == "number" then pcall(play, sound) end
end

-- The size the layout shown allows (S01a): the hub off, today's (default 1100 x 660, at most 1900 x 1300); the hub on,
-- no cap but the screen's own size (the owner's screen is very wide), and when nothing is saved NS.Hub.defaultSize:
-- 1440 x 966, never more than 88% of the screen either way (2026-12-14: the owner saw the 1200 x 740 one in game and
-- asked for a bigger map). What is saved (candleWin.w / .h) is written in ONE place, the resize corner let go, so
-- "nothing saved" is exactly "the player never resized the window": a size the player made is kept, a window that
-- only ever had the default takes the new default. -> default w, h, least w, h, most w, h
function Win.sizeBounds()
  local Z = Win.SIZE
  if not hubApplied then return Z.w, Z.h, Z.minW, Z.minH, Z.maxW, Z.maxH end
  local H = NS.Hub
  local sw, sh = nil, nil
  if isFn(Win.screenSize) then sw, sh = Win.screenSize() end
  local mw = sw and max(Z.minW, floor(sw)) or Win.HUB_KEEP
  local mh = sh and max(Z.minH, floor(sh)) or Win.HUB_KEEP
  local dw, dh = Z.w, Z.h
  if isTable(H) and isFn(H.defaultSize) then
    local ok, a, b = pcall(H.defaultSize, sw, sh, Z.minW, Z.minH)
    if ok and type(a) == "number" and type(b) == "number" then dw, dh = a, b end
  end
  return min(mw, dw), min(mh, dh), Z.minW, Z.minH, mw, mh
end

local function winSettings()
  local s, Z = S(), Win.SIZE
  local t
  if isFn(NS.rdObj) then t = NS.rdObj(s, "candleWin") else
    if not isTable(s.candleWin) then s.candleWin = {} end
    t = s.candleWin
  end
  local function num(k, d, lo, hi)
    if isFn(NS.rdNum) then return NS.rdNum(t, k, d, lo, hi) end
    local v = t[k]
    if type(v) ~= "number" or v < lo or v > hi then t[k] = nil return d end
    return v
  end
  -- one saved size for both layouts (risk R23): read within the widest bounds, so a size the other layout allows is
  -- never thrown away; the layout shown uses it when it allows it (the hub off: its default, as before; the hub on:
  -- cut to the screen)
  local dw, dh, lw, lh, hw, hh = Win.sizeBounds()
  local function size(k, d, lo, hi)
    local v = num(k, nil, lo, max(hi, Win.HUB_KEEP))
    if v == nil then return d end
    if v > hi then return hubApplied and hi or d end
    return v
  end
  return t, size("w", dw, lw, hw), size("h", dh, lh, hh), num("x", nil, -4000, 8000), num("y", nil, -4000, 8000),
    num("scale", 1, Win.MIN_SCALE, Win.MAX_SCALE)
end

-- Full screen (MAPWIN): candleWin.full. The logical size, scale and position are kept for Restore.
function Win.isFull()
  local t = winSettings()
  if isFn(NS.rdBool) then return NS.rdBool(t, "full", false) == true end
  if type(t.full) ~= "boolean" then t.full = nil end
  return t.full == true
end

function Win.more()
  local s = S()
  if isFn(NS.rdBool) then return NS.rdBool(s, "candleMore", false) == true end
  return s.candleMore == true
end
function Win.setMore(v) S().candleMore = v == true end

local function savedZone()
  local s = S()
  if isFn(NS.rdStr) then return NS.rdStr(s, "candleZone", nil, 16) end
  return type(s.candleZone) == "string" and s.candleZone or nil
end

---------------------------------------------------------------------------------------------------------------
-- The model (logic only; every call through pcall)
---------------------------------------------------------------------------------------------------------------

Win.env = NS.Panel.env
Win.questTip = NS.Panel.questTip            -- a row's tooltip lines (row, env)
Win.objectives = NS.QuestSheet.objectives   -- View.objectives through pcall (q, env)
local zoneRec, zoneName = NS.Panel.zoneRec, NS.Panel.zoneName

local function mapName(m, env)
  if env and isFn(env.mapInfo) then
    local ok, info = pcall(env.mapInfo, m)
    if ok and isTable(info) and type(info.name) == "string" then return info.name, info.parent end
  end
  local z = zoneRec("m" .. tostring(m), env)
  return z and z.name or nil
end

-- Does the zone have any quest in this character's view? View.count when the logic has it (no list is built just to
-- count), else the "show all" list's total.
local function hasQuests(key, env)
  local V = NS.View
  if isTable(V) and isFn(V.count) then
    local ok, c = pcall(V.count, key, env)
    if ok and type(c) == "number" then return c > 0 end
    if ok and isTable(c) and type(c.total) == "number" then return c.total > 0 end
  end
  local ok, _, info = pcall(V.rows, key, env, { all = true })
  return ok and isTable(info) and (info.total or 0) > 0
end
Win.hasQuests = hasQuests

-- The zone to show: where the character stands, else the last zone shown, else Box's choice.
local function hereZone(env)
  local M = NS.Model
  if isTable(M) and isFn(M.hereZone) then
    local ok, here = pcall(M.hereZone, env)
    if ok and type(here) == "string" then return here end
  end
  return nil
end
function Win.startZone(env)
  local here = hereZone(env)
  if here and hasQuests(here, env) then return here, "here" end
  local last = savedZone()
  if last and zoneRec(last, env) then return last, "last" end
  local L = NS.Box
  if isTable(L) and isFn(L.zone) then
    local ok, z, how = pcall(L.zone, env)
    if ok and z then return z, how end
  end
  return nil
end

---------------------------------------------------------------------------------------------------------------
-- The state: one per window; a command repaints what it says changed (at once while the window is shown)
---------------------------------------------------------------------------------------------------------------

local noteAsk                -- what a command asked for while the window is closed (below)
local st = NS.State.new({
  asked = function(kind, a, b) if noteAsk then noteAsk(kind, a, b) end end,
  save = function(key) S().candleZone = key end,
  beforeZone = function() if hubApplied and NS.Hub.beforeZone then NS.Hub.beforeZone() end end,
  zoneOk = function(key) return zoneRec(key, Win.env()) ~= nil end,
  more = function() return Win.more() end,
  setMore = function(v) Win.setMore(v) end,
  artFor = function(key) return Win.artInfo(key) end,     -- a dungeon zone's own map tiles (Dungeon.lua's art)
  searchView = function() return Win.searchViewKey() end, -- wave C: the view a search shows, when one is registered
})
Win.state = st

local function mark(scopes) for k in pairs(scopes or {}) do dirty[k] = true end end
local function markAll() mark(NS.State.all()) end
local function shown() return w ~= nil and w.frame:IsShown() == true end

-- What a closed window opens on (review S1 to S3, 2026-11-21; the ONE place is Win.openOn below). A command given
-- to the state while the window is closed is an "ask" (State's opts.asked): a view chosen (state:setView, also the
-- same view as before), a quest opened, a zone picked, a mark's filter, a search text. Win.toggle(true [, keep])
-- opens on what was asked since the window closed; Win.toggle() (the /candle word, the key
-- binding) and Win.openHere (the map and quest log keys) open fresh and forget it. A search text counts only with a
-- view asked for it (SEARCH's /candle find: setFind, then setView("search")): the panel's search box committing late
-- (its 0.15 s timer) is not an ask. The asks are forgotten at every open and every close.
local asked, applying = {}, false
Win.askLog = { asks = 0, dropped = 0, last = "none yet" }
function noteAsk(kind, a, b)
  if kind == "zone" and hubApplied and shown() and a == st.zone then
    -- The state listener only sees changes of zone. A pick from a saved
    -- battleground parent can change the map while keeping that same zone.
    NS.Hub.zoneStep(a, st.zone)
  end
  if applying or shown() then return end
  Win.askLog.asks = Win.askLog.asks + 1
  Win.askLog.last = tostring(kind) .. " " .. tostring(a)
  if kind == "view" then asked.view = a
  elseif kind == "quest" then asked.quest = { id = a, zone = b }
  elseif kind == "zone" then asked.zone, asked.quest, asked.find, asked.marker = a, nil, nil, nil
  elseif kind == "marker" then asked.marker = a
  elseif kind == "find" then asked.find = a end
end
-- The shelf's pick is cleared (Hub.select(nil)), with the hub's layout applied, when (1) a quest is opened at the side
-- (S01a) or (2) the zone the window shows changes (S11 review MF3: a monster picked in Durotar is not The Barrens').
-- Nothing else here clears it. Inside this listener the slots the pick's news marks are only marked: the one paint
-- at the end paints each once (S11 review SF5: a card pressed with a monster picked painted the map tools twice).
local openSeen = false       -- the quest open at the last news
local zoneSeen = nil         -- the zone at the last news (a key, or not yet known)
local holdPaint = false      -- Win.slotDirty only marks while this listener runs
st:listen(function(scopes)
  if scopes.hover and w then w.hoverMarker = nil end   -- a card can take over before the last badge gets OnLeave
  mark(scopes)
  local shelf = NS.HubShelf
  if scopes.list and w and (hubApplied or w.giverFilter) and w.giverFilter ~= st.filter
      and shelf and shelf.followGiver then
    w.giverFilter = st.filter
    local rec = w.hub and w.hub.slots.shelf
    holdPaint = true
    local ok, err = pcall(shelf.followGiver, rec and rec.frame, st, Win.env(), scopes.giverBack)
    holdPaint = false
    if not ok and isFn(NS.caught) then NS.caught("the giver’s quests", err) end
    dirty.chrome = true
  end
  local open = st.open == true and st.sel ~= false and st.sel or false
  local zoneNow = st.zone
  -- a change from one KNOWN zone to another (review S25 MF2): the state's zone starts false and may be set with no
  -- news (a saved zone, the first follow), so the first news only records it: no clear, no step
  local moved = type(zoneSeen) == "string" and type(zoneNow) == "string" and zoneNow ~= zoneSeen
  -- A giver return already restored its pick and consumed its map step.
  if hubApplied and not scopes.resumeMap and not scopes.giverBack and ((open and open ~= openSeen) or moved) then
    local H = NS.Hub
    holdPaint = true
    if isTable(H) and isFn(H.selected) and isFn(H.select) and H.selected() ~= nil then pcall(H.select, nil) end
    -- the player's own move (State's "pick", "map", "open": st.zoneHow; not the map following the character)
    -- is a step on the one history (S11 review MF5)
    if moved and st.zoneHow ~= "follow" and isTable(H) and isFn(H.zoneStep) then pcall(H.zoneStep, zoneNow, zoneSeen) end
    holdPaint = false
  end
  openSeen, zoneSeen = open, zoneNow
  if shown() then paint() end
end)

---------------------------------------------------------------------------------------------------------------
-- Views (wave C SHELL, 2026-11-21; notes/window.md 17). The registry is plain data: a view registered before the
-- window is built gets its button and its frame when the window is built and the view first shown.
---------------------------------------------------------------------------------------------------------------

Win.ZONE_VIEW = { key = "zone", title = "Zone", order = 0, builtin = true }
Win.viewList = Win.viewList or {}          -- the registered views (not the built-in one), in order
local viewBy = {}
for _, v in ipairs(Win.viewList) do viewBy[v.key] = v end
Win.VIEW_TRIES = 3                         -- a view whose build fails is tried again on later shows, this many times

local function sortViews()
  table.sort(Win.viewList, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.key < b.key
  end)
end

-- -> true, or false and why
function Win.addView(def)
  if not isTable(def) or type(def.key) ~= "string" or def.key == "" then return false, "a view needs a key" end
  if def.key == "zone" then return false, "\"zone\" is the built-in view" end
  local v = viewBy[def.key]
  if not v then
    v = { key = def.key, tries = 0 }
    viewBy[def.key] = v
    Win.viewList[#Win.viewList + 1] = v
  end
  v.title = type(def.title) == "string" and def.title ~= "" and def.title or def.key
  v.order = tonumber(def.order) or 100
  local build = isFn(def.build) and def.build or nil
  if build ~= v.build and not v.frame then v.tries, v.err = 0, nil end   -- a new build: its own tries (S8)
  v.build = build
  v.layout = isFn(def.layout) and def.layout or nil
  v.paint = isFn(def.paint) and def.paint or nil
  v.onShow = isFn(def.onShow) and def.onShow or nil
  v.onHide = isFn(def.onHide) and def.onHide or nil
  v.search = def.search == true
  v.bar = def.bar ~= false                 -- S01a: bar = false: no chip in the old bar (the wiki view), hub on or off
  sortViews()
  if w then
    mark({ view = true, chrome = true })
    if shown() then paint() end
  end
  return true
end

-- the real entry point (planning session, 2026-11-21): NS.Window.registerView(spec); NS.Window.view{ ... } calls it
Win.registerView = Win.addView

function Win.viewDef(key)
  if key == "zone" then return Win.ZONE_VIEW end
  return viewBy[key]
end

-- every view in order, the built-in zone first: { { key, title, order, search, builtin, shown, built, err } }
function Win.views()
  local out = { { key = "zone", title = Win.ZONE_VIEW.title, order = 0, builtin = true, shown = Win.currentView().key == "zone" } }
  local cur = Win.currentView().key
  for _, v in ipairs(Win.viewList) do
    out[#out + 1] = { key = v.key, title = v.title, order = v.order, search = v.search, shown = cur == v.key,
      built = v.frame ~= nil, err = v.err, bar = v.bar }
  end
  return out
end

-- the view registered with search = true (the first in order), or nil
function Win.searchViewKey()
  for _, v in ipairs(Win.viewList) do if v.search then return v.key end end
  return nil
end

-- the view the body shows: the state's when it is registered, else the zone view
function Win.currentView()
  local v = st.view ~= "zone" and viewBy[st.view] or nil
  return v or Win.ZONE_VIEW
end
function Win.zoneShown() return Win.currentView().key == "zone" end

-- shows a view; with the window closed it opens on that view (Win.openOn, review S1) -> true, or false for a key
-- that is not registered
function Win.showView(key)
  if key ~= "zone" and not viewBy[key] then return false end
  if not shown() then return Win.openOn({ view = key }) end
  if key ~= "zone" then st:closePicker() end
  st:setView(key)
  return true
end

-- What the window drew; the panel's own view answers the rest (head, items, rows, box ...). Called, it registers a
-- view (wave C's contract: NS.Window.view{ ... }).
Win.view = setmetatable({}, { __index = function(_, k) return panel and panel.view[k] or nil end,
  __call = function(_, def) return Win.addView(def) end })

local counts = { map = 0, marks = 0, model = 0, placed = 0, hover = 0 }
Win.paints = 0
function Win.counts()
  local c = { map = counts.map, marks = counts.marks, model = counts.model, placed = counts.placed, hover = counts.hover,
    paints = Win.paints, near = counts.near or 0 }
  for k, v in pairs(panel and panel.counts or {}) do c[k] = v end
  return c
end

---------------------------------------------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------------------------------------------

local function tip(owner, lines) pcall(Skin().tipShow, owner, lines) end
local function untip() pcall(Skin().tipHide) end

-- the frame's size as it is. (M1-241) A window cut for a part put away is narrower or lower than the least size of a
-- whole one: its own size is read then (a part away is the one way under the least).
local function size()
  local _, sw, sh = winSettings()
  if w then
    local cut = hubApplied and isTable(w.cutAway) and (w.cutAway.shelf or w.cutAway.column)
    local okW, fw = call(w.frame, "GetWidth")
    local okH, fh = call(w.frame, "GetHeight")
    if okW and type(fw) == "number" and (fw >= Win.SIZE.minW or (cut and fw > 0)) then sw = fw end
    if okH and type(fh) == "number" and (fh >= Win.SIZE.minH or (cut and fh > 0)) then sh = fh end
  end
  return floor(sw + 0.5), floor(sh + 0.5)
end
-- (M1-241) the WHOLE window's size: what the hub's layout is worked out for and what is saved (the frame is smaller
-- while a part is put away). Before the first placing: the saved size.
-- A frame sized by someone else since we last sized it (Win.sizeFrame keeps w.setW / w.setH) gives the whole window
-- its new size in each way nothing is cut.
local function fullSize()
  if w and type(w.fullW) == "number" and type(w.fullH) == "number" then
    local okW, fw = call(w.frame, "GetWidth")
    local okH, fh = call(w.frame, "GetHeight")
    local away = isTable(w.cutAway) and w.cutAway or {}
    if okW and type(fw) == "number" and fw > 0 and type(w.setW) == "number" and math.abs(fw - w.setW) >= 0.5 and not away.column then
      w.fullW, w.setW = fw, fw
    end
    if okH and type(fh) == "number" and fh > 0 and type(w.setH) == "number" and math.abs(fh - w.setH) >= 0.5 and not away.shelf then
      w.fullH, w.setH = fh, fh
    end
    return floor(w.fullW + 0.5), floor(w.fullH + 0.5)
  end
  return size()
end

-- GetLeft / GetTop and anchor offsets are in frame units. Store positions in UIParent units so the
-- same top left can be restored at any scale, including when the player moves a scaled window.
local function topLeft(f)
  local _, left = call(f, "GetLeft")
  local _, top = call(f, "GetTop")
  if type(left) ~= "number" or type(top) ~= "number" then return end
  local _, scale = call(f, "GetScale")
  if type(scale) ~= "number" or scale <= 0 then scale = 1 end
  return left * scale, top * scale, scale
end

local function savePlace()
  if not w or Win.isFull() then return end
  w.homeTL = nil                                  -- (M1-241) the player placed it: no move onto the screen to undo
  local x, y = topLeft(w.frame)
  if x then
    local t = winSettings()
    t.x, t.y = floor(x + 0.5), floor(y + 0.5)
  end
end

local function cursor()
  local fn = rawget(_G, "GetCursorPosition")
  if not isFn(fn) then return end
  local ok, x, y = pcall(fn)
  local _, s = call(UIParent, "GetEffectiveScale")
  if ok and type(x) == "number" and type(y) == "number" and type(s) == "number" and s > 0 then
    return x / s, y / s
  end
end

-- Keep the logical size, so neither the rows nor the map reflow while pulling the corner. Only the
-- frame's scale changes. The client renders its own fonts and every child inherits the scale.
local function wireCorner(o)
  local f, grip = o.frame, o.grip
  local drag
  local function step()
    local x, y = cursor()
    if not (x and drag) then return end
    local d = drag
    -- Project movement onto the window diagonal. Either axis can pull, and a diagonal drag tracks the grip.
    local delta = ((x - d.x) * d.w - (y - d.y) * d.h) / (d.w * d.w + d.h * d.h)
    local scale = min(d.limit, max(Win.MIN_SCALE, floor((d.start + delta) * 100 + 0.5) / 100))
    if scale == d.scale or not call(f, "SetScale", scale) then return end
    d.scale = scale
    call(f, "ClearAllPoints")
    call(f, "SetPoint", "TOPLEFT", UIParent, "BOTTOMLEFT", d.left / scale, d.top / scale)
  end
  function o.stopScale()
    if not drag then return end
    call(grip, "SetScript", "OnUpdate", nil)
    if drag.scale ~= drag.start then
      local t = winSettings()
      -- (M1-241) the WHOLE window's size is what is saved, also when a part is put away (the frame is then cut)
      t.w, t.h, t.scale = drag.fullW, drag.fullH, drag.scale
      savePlace()
    end
    drag, o.held = nil, false
  end
  call(grip, "SetScript", "OnMouseDown", function(_, button)
    if button ~= "LeftButton" or Win.isFull() or drag then return end
    local x, y = cursor()
    local left, top, scale = topLeft(f)
    if not (x and left and isFn(f.SetScale)) then return end
    local width, height = size()               -- the frame as it is (cut when a part is away): the corner's diagonal
    local fullW, fullH = o.fullW or width, o.fullH or height
    local sw, sh = Win.screenSize()
    local limit = sw and min(Win.MAX_SCALE, (sw - left) / width, top / height) or Win.MAX_SCALE
    -- (M1-241) and never so large that the whole window (a part brought back) could not fit on the screen
    if sw and sh then limit = min(limit, sw / fullW, sh / fullH) end
    drag = { x = x, y = y, w = width, h = height, fullW = fullW, fullH = fullH, left = left, top = top, start = scale,
      scale = scale, limit = max(Win.MIN_SCALE, limit) }
    o.held = true
    call(grip, "SetScript", "OnUpdate", step)
  end)
  call(grip, "SetScript", "OnMouseUp", function(_, button)
    if button == "LeftButton" and drag then step(); o.stopScale() end
  end)
end

local function clock()
  local f = rawget(_G, "GetTime")
  if isFn(f) then
    local ok, t = pcall(f)
    if ok and type(t) == "number" then return t end
  end
  return nil
end

-- A frame name of ours is given once: a build tried again after a failure makes its frames without the name the
-- failed try already took (review WN3 / R24: never a second frame of the same name).
local function freeName(name)
  local v = rawget(_G, name)
  if v == nil then return name end
  return nil
end

-- o: the table the frames go in, the caller's, so a build that fails half way can still hide what it made
local function build(o)
  local K, C, Z = Skin(), Skin().C, Win.SIZE
  local _, sw, sh, sx, sy = winSettings()
  o.markerPool, o.keyPool, o.pickPool, o.mapZone = {}, {}, {}, false
  local f = CreateFrame("Frame", freeName("KoboldsCandleWindow"), UIParent)
  o.frame = f
  call(f, "Hide")             -- the game shows a new frame: hidden until the build is whole (review WN3)
  call(f, "SetSize", sw, sh)
  if sx and sy then call(f, "SetPoint", "TOPLEFT", UIParent, "BOTTOMLEFT", sx, sy)
  else call(f, "SetPoint", "CENTER", UIParent, "CENTER", 0, 0) end
  call(f, "SetFrameStrata", "HIGH")
  call(f, "SetToplevel", true)
  call(f, "EnableMouse", true)
  call(f, "SetMovable", true)
  call(f, "SetResizable", true)
  call(f, "SetClampedToScreen", true)
  if isFn(f.SetResizeBounds) then pcall(f.SetResizeBounds, f, Z.minW, Z.minH, Z.maxW, Z.maxH)
  elseif isFn(f.SetMinResize) then pcall(f.SetMinResize, f, Z.minW, Z.minH) end
  -- o.held: dragged or resized now (the fade waits: Win.fadeBusy)
  o.startMove = function() if not Win.isFull() then o.held = true; call(f, "StartMoving") end end   -- the hub's bar holder too (S01a)
  o.stopMove = function() o.held = false; call(f, "StopMovingOrSizing"); savePlace() end
  o.bg = K.rect(f, C.panel, "BACKGROUND", -8)
  call(o.bg, "SetAllPoints", f)
  o.edge = K.edge(f, C.edge, "OVERLAY", 7)

  -- the bar
  local bar = CreateFrame("Frame", nil, f)
  o.bar = bar
  call(bar, "SetPoint", "TOPLEFT", f, "TOPLEFT", 1, -1)
  call(bar, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -1, -1)
  call(bar, "SetHeight", Z.bar)
  call(K.rect(bar, C.bar, "BACKGROUND"), "SetAllPoints", bar)
  local under = K.rect(bar, C.line, "BORDER")
  call(under, "SetPoint", "BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
  call(under, "SetPoint", "BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
  call(under, "SetHeight", 1)
  call(bar, "EnableMouse", true)
  call(bar, "RegisterForDrag", "LeftButton")
  if isFn(bar.SetScript) then
    bar:SetScript("OnDragStart", function() o.startMove() end)
    bar:SetScript("OnDragStop", function() o.stopMove() end)
  end
  o.flame = bar:CreateTexture(nil, "ARTWORK")
  call(o.flame, "SetTexture", "Interface\\AddOns\\KoboldsCandle\\Art\\pin.tga")
  call(o.flame, "SetVertexColor", C.flame[1], C.flame[2], C.flame[3], 1)
  call(o.flame, "SetSize", 15, 20)
  call(o.flame, "SetPoint", "LEFT", bar, "LEFT", 16, 0)
  o.title = K.text(bar, "title", C.gold)
  call(o.title, "SetText", "Kobold's Candle")
  call(o.title, "SetPoint", "LEFT", o.flame, "RIGHT", 10, 0)
  -- a small X in place of the wide red "Close" (review U3)
  o.close = K.chip(bar, "X", function() Win.toggle(false) end)
  K.place(o.close, "RIGHT", bar, "RIGHT", -12, 0)
  if isFn(o.close.HookScript) then
    pcall(o.close.HookScript, o.close, "OnEnter", function(me) tip(me, { { text = "Close" }, { text = "Escape closes it too.", colour = C.dim } }) end)
    pcall(o.close.HookScript, o.close, "OnLeave", function() untip() end)
  end
  -- The same compact full screen control as the hub strip.
  o.fullB = K.fullButton(bar, function() Win.setFull() end)
  if isFn(o.fullB.HookScript) then
    pcall(o.fullB.HookScript, o.fullB, "OnEnter", function(me)
      tip(me, { { text = Win.isFull() and "Restore window" or "Full screen" } })
    end)
    pcall(o.fullB.HookScript, o.fullB, "OnLeave", untip)
  end
  K.place(o.fullB, "RIGHT", o.close, "LEFT", -8, 0)
  -- the settings (SETTINGS' NS.Settings.open): shown only while that function exists (paintBar)
  o.setB = K.button(bar, "Settings", function()
    local S2 = NS.Settings
    if isTable(S2) and isFn(S2.open) then S2.open() end
  end)
  K.place(o.setB, "RIGHT", o.fullB, "LEFT", -8, 0)
  call(o.setB, "Hide")
  -- the way into Kobold's Compendium (ticket M1-035; Compendium.lua, loaded later): shown only while it exists
  -- (paintBar). The Compendium uses the same window.
  o.wikiB = K.button(bar, "Compendium", function()
    local CP = NS.Compendium
    if isTable(CP) and isFn(CP.toggle) then CP.toggle(true) end
  end)
  K.place(o.wikiB, "RIGHT", o.fullB, "LEFT", -8, 0)
  call(o.wikiB, "Hide")
  if isFn(o.wikiB.HookScript) then
    pcall(o.wikiB.HookScript, o.wikiB, "OnEnter", function(me) tip(me, { { text = "Kobold's Compendium" },
      { text = "The book of the world: creatures, items, places and more.", colour = C.dim } }) end)
    pcall(o.wikiB.HookScript, o.wikiB, "OnLeave", function() untip() end)
  end
  -- the view buttons (wave C): one chip per view, made by paintBar, each anchored to the one before it
  o.viewBtns = {}
  -- the search box (the panel's kind, bound to the window's state): between the view buttons and the buttons at
  -- the right, both of its ends anchored (no width estimated; paintBar)
  o.find = NS.Panel.searchBox(bar, st, { name = freeName("KoboldsCandleWindowSearch") })
  o.search, o.searchHint = o.find.box, o.find.hint
  call(o.search, "SetPoint", "RIGHT", o.fullB, "LEFT", -10, 0)

  -- the status line
  local stl = CreateFrame("Frame", nil, f)
  o.statusBar = stl
  call(stl, "SetPoint", "BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
  call(stl, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  call(stl, "SetHeight", Z.status)
  call(K.rect(stl, C.bar, "BACKGROUND"), "SetAllPoints", stl)
  local over = K.rect(stl, C.line, "BORDER")
  call(over, "SetPoint", "TOPLEFT", stl, "TOPLEFT", 0, 0)
  call(over, "SetPoint", "TOPRIGHT", stl, "TOPRIGHT", 0, 0)
  call(over, "SetHeight", 1)
  -- the coordinates (MAPWIN) at the line's right end, as wide as their text; the character's text ends at their left
  o.coords = K.text(stl, "status", C.dim)
  call(o.coords, "SetJustifyH", "RIGHT")
  call(o.coords, "SetPoint", "RIGHT", stl, "RIGHT", -24, 0)
  call(o.coords, "SetText", "")
  o.status = K.text(stl, "status", C.dim)
  call(o.status, "SetPoint", "LEFT", stl, "LEFT", 12, 0)
  call(o.status, "SetPoint", "RIGHT", o.coords, "LEFT", -16, 0)
  -- While hovering a named place, use the status line's space without moving the coordinates.
  o.place = K.text(stl, "status", C.gold)
  call(o.place, "SetAllPoints", o.status)
  call(o.place, "SetWordWrap", false)
  call(o.place, "Hide")
  o.bgLink, o.bgName = K.link(stl, "status", C.gold, function()
    local bg = o.map and o.map.model and o.map.model.battleground
    if bg then o.map:enterMap(bg.id) end
  end)
  call(o.bgName, "SetPoint", "LEFT", stl, "LEFT", 12, 0)
  call(o.bgLink, "Hide")
  call(o.bgName, "Hide")

  -- the body: the map on the left, the panel (the list or the quest box) on the right
  local body = CreateFrame("Frame", nil, f)
  o.body = body
  call(body, "SetPoint", "TOPLEFT", bar, "BOTTOMLEFT", 0, 0)
  call(body, "SetPoint", "BOTTOMRIGHT", stl, "TOPRIGHT", 0, 0)
  -- what a view that could not be built says in its place (wave C)
  o.viewNote = K.text(body, "line", C.dim)
  call(o.viewNote, "SetWordWrap", true)
  call(o.viewNote, "Hide")
  local mapArea = CreateFrame("Frame", nil, body)
  o.mapArea = mapArea
  call(mapArea, "SetPoint", "TOPLEFT", body, "TOPLEFT", 0, 0)
  call(mapArea, "SetPoint", "BOTTOMRIGHT", body, "BOTTOMRIGHT", -Z.side, 0)
  call(mapArea, "SetClipsChildren", true)
  call(K.rect(mapArea, C.mapBg, "BACKGROUND"), "SetAllPoints", mapArea)
  local pn = NS.Panel.create(body, { state = st, env = Win.env, driven = true })
  o.panel = pn
  o.side = pn.frame
  call(o.side, "SetPoint", "TOPRIGHT", body, "TOPRIGHT", 0, 0)
  call(o.side, "SetPoint", "BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)
  call(o.side, "SetWidth", Z.side)

  -- the breadcrumb (over the map only)
  local crumb = CreateFrame("Frame", nil, mapArea)
  o.crumb = crumb
  call(crumb, "SetPoint", "TOPLEFT", mapArea, "TOPLEFT", 0, 0)
  call(crumb, "SetPoint", "TOPRIGHT", mapArea, "TOPRIGHT", 0, 0)
  call(crumb, "SetHeight", Z.crumb)
  call(crumb, "SetClipsChildren", true)
  call(K.rect(crumb, C.bar, "BACKGROUND", 1, 0.55), "SetAllPoints", crumb)
  o.contB, o.contFs = K.link(crumb, "crumb", C.dim, function()
    if w.map then
      pcall(w.map.Up, w.map)
      counts.map = counts.map + 1
      mark({ chrome = true, marks = true })
      paint()
    end
  end)
  call(o.contFs, "SetPoint", "LEFT", crumb, "LEFT", 14, 0)
  o.sep = K.text(crumb, "crumb", C.faint)
  call(o.sep, "SetText", "\226\128\186")
  call(o.sep, "SetPoint", "LEFT", o.contFs, "RIGHT", 7, 0)
  o.zoneB, o.zoneFs = K.link(crumb, "crumbZone", C.text, function()
    -- the dungeon's map: "back to" the zone (MAPWIN); inside an art dungeon the zone shown is the dungeon's own, so
    -- "back to" goes to the zone shown before it (its back), as a pick
    local ins = isTable(st.instance) and st.instance or nil
    if ins and not ins.art then st:setInstance(false) return end
    if ins and ins.art and ins.back then
      local back = ins.back
      st:setInstance(false)
      if back ~= st.zone then w.mapZone = false; st:setZone(back, "pick") end
      return
    end
    local okC, id = false, nil
    if w.map then okC, id = pcall(w.map.Current, w.map) end
    local z = zoneRec(st.zone, Win.env())
    if w.map and z and okC and id ~= z.map and not Win.artOfZone() then   -- the zone's own art shown: on the zone
      pcall(w.map.Show, w.map, st.zone)
      counts.map = counts.map + 1
      st.picker = false
      mark({ chrome = true, marks = true, picker = true })
      paint()
    else
      if not st.picker then Win.marksMenu(false) end      -- one of the two popups at a time
      st:togglePicker()
    end
  end)
  call(o.zoneFs, "SetPoint", "LEFT", o.sep, "RIGHT", 7, 0)
  o.dot = K.text(crumb, "crumb", C.faint)
  call(o.dot, "SetText", "\194\183")
  call(o.dot, "SetPoint", "LEFT", o.zoneFs, "RIGHT", 7, 0)
  o.range = K.text(crumb, "crumb", C.dim)
  call(o.range, "SetPoint", "LEFT", o.dot, "RIGHT", 7, 0)
  -- "Marks": which marks the map shows; WorldMap.lua's menu (WM.newMenu) on a frame of ours, the layers saved for both
  -- maps. The game's map itself has no menu, strip, panel or candle button of ours any more: its one button is
  -- "Compendium" (WorldMap.lua, M1-035 / M1-069)
  -- "?": the key of the marks, as a popup (review U4: the key line under the map took about 100 px at every size)
  o.keyB = K.chip(crumb, "?", function() Win.keyPopup() end)
  K.place(o.keyB, "RIGHT", crumb, "RIGHT", -10, 0)
  if isFn(o.keyB.HookScript) then
    pcall(o.keyB.HookScript, o.keyB, "OnEnter", function(me) tip(me, { { text = "Key" }, { text = "What the marks on this map mean.", colour = C.dim } }) end)
    pcall(o.keyB.HookScript, o.keyB, "OnLeave", function() untip() end)
  end
  o.marksB = K.chip(crumb, "Marks", function() Win.marksMenu() end)
  K.place(o.marksB, "RIGHT", o.keyB, "LEFT", -6, 0)
  if isFn(o.marksB.HookScript) then         -- our own chip: its hover paint stays, the tooltip is added
    pcall(o.marksB.HookScript, o.marksB, "OnEnter", function(me)
      tip(me, { { text = "Marks on this map" }, { text = "Which marks show: quests to take, turn-ins, objectives ...", colour = C.dim },
        { text = "Your quests' objectives show when the quest is tracked.", colour = C.dim } })
    end)
    pcall(o.marksB.HookScript, o.marksB, "OnLeave", function() untip() end)
  end
  -- "Game's map" (MAPWIN, for wave B's WAYBACK): the game's own map window, the owner's way to it while the M key
  -- opens Candle. Shown only when WorldMap.lua offers the call (paintCrumb); a refusal's reason goes in its tooltip.
  -- The call is made on this line, inside the click's own closure (WAYBACK's test allows it nowhere else).
  o.gameB = K.chip(crumb, "Game's map", function(me) local okC, ok, why = pcall(function() return NS.WorldMap.openGame() end) Win.gameMapAnswer(me, okC, ok, why) end)
  K.place(o.gameB, "RIGHT", o.marksB, "LEFT", -6, 0)
  call(o.gameB, "Hide")
  if isFn(o.gameB.HookScript) then
    pcall(o.gameB.HookScript, o.gameB, "OnEnter", function(me) tip(me, Win.gameMapTip()) end)
    pcall(o.gameB.HookScript, o.gameB, "OnLeave", function() untip() end)
  end

  -- the map widget, its own giver dots off; our markers on a canvas over it
  local host = CreateFrame("Frame", nil, mapArea)
  o.mapHost = host
  call(host, "SetPoint", "TOPLEFT", mapArea, "TOPLEFT", 0, -Z.crumb)
  if isTable(NS.Map) and isFn(NS.Map.create) then
    local okM, m = pcall(NS.Map.create, host, {
      neighbourArt = true,
      onLeaveZone = function(map)
        -- Up can leave the zone list in place for many more map changes.
        -- Keep this visit's last camera, including a deliberate reset to 1x.
        if not hubApplied or map.zoneKey ~= st.zone then return end
        local e = NS.Wiki.current()
        if e and e.kind == NS.Hub.KIND and e.id == st.zone and not e.variant then
          NS.Wiki.visit().listCamera = { map = map.mapID, zoom = map.zoom, cx = map.cx, cy = map.cy }
        end
      end,
      onZone = function(zoneKey, bgParent)
        if bgParent then
          -- Darkspear can have an empty quest list. Keep the continent we came
          -- from on the history even though it has no quest zone of its own.
          if hubApplied then NS.Hub.zoneStep(zoneKey, st.zone, bgParent) end
          w.mapZone = zoneKey
          st:setZone(zoneKey, "map")
        elseif type(zoneKey) == "string" and zoneKey ~= st.zone and hasQuests(zoneKey, Win.env()) then
          w.mapZone = zoneKey          -- the map already shows it
          st:setZone(zoneKey, "map")
        else
          if hubApplied and zoneKey == st.zone then NS.Hub.zoneStep(zoneKey, st.zone) end
          -- a click on the map that is not on a giver: the list shows everything again (owner, 2026-11-19: "if you
          -- click off of the quest giver on the map it should auto click the show all")
          if st.filter ~= false then st:filterMarker(nil) return end
          mark({ chrome = true, marks = true })
          paint()
        end
      end,
      onEntrance = function(map, fx, fy) return Win.openEntrance(map, fx, fy) end,
      onMiss = function() if st.filter ~= false then st:filterMarker(nil) end end,
      onView = function(how) Win.onView(how) end,
      onPlace = function(name)
        local tools = o.hub and o.hub.slots.mapTools
        if tools and NS.HubMapTools and isFn(NS.HubMapTools.showPlace) then
          NS.HubMapTools.showPlace(tools.frame, hubApplied and name or nil)
        end
        local old = not hubApplied and name
        call(o.place, "SetText", old or "")
        call(o.place, old and "Show" or "Hide")
        call(o.status, old and "Hide" or "Show")
      end,
      why = function(key) return Win.noMapWhy(key) end,   -- a new dungeon whose map cannot be drawn: why (P2-030)
      art = function(key) return Win.artFor(key) end,     -- a dungeon zone shown from the client's own tiles
      terrain = function() return Win.terrain() end })    -- the detailed map's switches (P2-031)
    if okM and isTable(m) and isTable(m.frame) then
      o.map = m
      pcall(m.SetMarkers, m, false)
      if isTable(m.title) then call(m.title, "Hide") end      -- the crumbs already name the map
      for _, k in ipairs({ "note", "empty", "legend" }) do if isTable(m[k]) then K.font(m[k], "small"); K.ink(m[k], C.dim) end end
      -- the widget's own Up and Clear pins buttons stay hidden: the breadcrumb goes up a map. They are Candle's own
      -- frames, so hooking their OnShow is allowed.
      for _, k in ipairs({ "up", "clear" }) do
        local b = m[k]
        if isTable(b) then
          call(b, "Hide")
          if isFn(b.HookScript) then pcall(b.HookScript, b, "OnShow", function(me) call(me, "Hide") end) end
        end
      end
      if isTable(m.canvas) then
        local mk = CreateFrame("Frame", nil, m.canvas)
        o.marks = mk
        call(mk, "SetAllPoints", m.canvas)
        local okL, lvl = call(m.canvas, "GetFrameLevel")
        if okL and type(lvl) == "number" then call(mk, "SetFrameLevel", lvl + 12) end
        o.selRing = mk:CreateTexture(nil, "BACKGROUND")
        call(o.selRing, "SetTexture", "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga")
        call(o.selRing, "SetVertexColor", C.gold[1], C.gold[2], C.gold[3], 0.35)
        call(o.selRing, "Hide")
        -- the open quest's Starts / Ends flags: on a frame of their own above the givers and the objective spots
        -- (their levels go up to +201; review MT10: as textures of the canvas every spot was drawn over them), under
        -- the character's marker (+250)
        local flags = CreateFrame("Frame", nil, mk)
        o.flags = flags
        call(flags, "SetAllPoints", mk)
        local okF, lvF = call(mk, "GetFrameLevel")
        if okF and type(lvF) == "number" then call(flags, "SetFrameLevel", lvF + Win.FLAG_LEVEL) end
        o.spots = {}
        for i, word in ipairs({ "Starts", "Ends" }) do
          local sp = { pin = flags:CreateTexture(nil, "OVERLAY", nil, 2) }
          call(sp.pin, "SetTexture", "Interface\\AddOns\\KoboldsCandle\\Art\\pin.tga")
          local col = i == 1 and C.flame or { 0.4, 0.7, 1 }
          call(sp.pin, "SetVertexColor", col[1], col[2], col[3], 1)
          call(sp.pin, "SetSize", 20, 26)
          sp.fs = K.text(flags, "small", C.ink, "OVERLAY")
          call(sp.fs, "SetText", word)
          call(sp.fs, "SetPoint", "BOTTOM", sp.pin, "TOP", 0, 2)   -- above the flame: under it the label sat on the spot's own marker
          sp.bg = K.rect(flags, C.paper, "ARTWORK", 3)
          call(sp.bg, "SetPoint", "TOPLEFT", sp.fs, "TOPLEFT", -3, 1)
          call(sp.bg, "SetPoint", "BOTTOMRIGHT", sp.fs, "BOTTOMRIGHT", 3, -1)
          sp.word = word
          o.spots[i] = sp
        end
        -- the character's body when dead (MARKS2): above the marks and the flags, under the character's marker
        o.corpse = K.corpse(mk)
        local okB, lvB = call(mk, "GetFrameLevel")
        if okB and type(lvB) == "number" then call(o.corpse.frame, "SetFrameLevel", lvB + Win.CORPSE_LEVEL) end
        call(o.corpse.frame, "SetScript", "OnHide", function() Win.corpseHover() end)
        call(o.corpse.frame, "Hide")
        -- the character's own marker, above the quest markers (their levels go up to +201) and the flames, no mouse
        o.you = K.player(mk)
        local okY, lvY = call(mk, "GetFrameLevel")
        if okY and type(lvY) == "number" then call(o.you.frame, "SetFrameLevel", lvY + 250) end
        call(o.you.frame, "Hide")
        o.marksLevel = (okY and type(lvY) == "number") and lvY or nil
      end
      -- the chips over the map (MAPWIN): "Zoom 2x, reset" at its top right while zoomed, the dungeon's floor at its
      -- top left when the instance has more than one. On a frame of ours above every mark.
      local ui = CreateFrame("Frame", nil, mapArea)
      o.mapUi = ui
      call(ui, "SetAllPoints", m.frame)
      if o.marksLevel then call(ui, "SetFrameLevel", o.marksLevel + Win.MAP_UI_LEVEL) end
      o.zoomB = K.chip(ui, "Zoom 1x, reset", function() Win.resetZoom() end)
      K.place(o.zoomB, "TOPRIGHT", ui, "TOPRIGHT", -8, -8)
      call(o.zoomB, "Hide")
      if isFn(o.zoomB.HookScript) then
        pcall(o.zoomB.HookScript, o.zoomB, "OnEnter", function(me)
          tip(me, { { text = "Back to the whole map" }, { text = "Or double-click the map. The wheel zooms, a drag moves it.", colour = C.dim } })
        end)
        pcall(o.zoomB.HookScript, o.zoomB, "OnLeave", function() untip() end)
      end
      o.floorB = K.chip(ui, "Floor", function() Win.nextFloor(st) end)
      K.place(o.floorB, "TOPLEFT", ui, "TOPLEFT", 8, -8)
      call(o.floorB, "Hide")
      if isFn(o.floorB.HookScript) then
        pcall(o.floorB.HookScript, o.floorB, "OnEnter", function(me) tip(me, Win.floorTip()) end)
        pcall(o.floorB.HookScript, o.floorB, "OnLeave", function() untip() end)
      end
    end
  end
  if not o.map then
    o.mapNote = K.text(mapArea, "line", C.dim)
    call(o.mapNote, "SetPoint", "TOPLEFT", mapArea, "TOPLEFT", 14, -(Z.crumb + 14))
    call(o.mapNote, "SetText", "The map widget (CandleMap.lua) is not loaded, so no map is drawn here.")
  end
  -- the key (review U4): a popup under the "?" chip, one line per mark or kind (paintKey); a child of the catcher
  local key = CreateFrame("Frame", nil, f)
  o.key = key
  call(key, "Hide")
  call(key, "SetSize", Z.keyW, 60)
  call(key, "EnableMouse", true)
  call(key, "SetClipsChildren", true)
  call(K.rect(key, C.panel, "BACKGROUND"), "SetAllPoints", key)
  K.edge(key, C.edge)
  o.keyTitle = K.text(key, "head", C.gold)
  call(o.keyTitle, "SetText", "KEY")
  call(o.keyTitle, "SetPoint", "TOPLEFT", key, "TOPLEFT", 12, -9)

  -- the zone picker; a click anywhere else closes it (a full-screen catcher of ours under it, review R21; the Marks
  -- menu shares the catcher, review MT7)
  local pick = CreateFrame("Frame", nil, f)
  o.picker = pick
  call(pick, "Hide")
  call(pick, "SetFrameStrata", "DIALOG")
  call(pick, "SetFrameLevel", 5)          -- above its catcher (level 1); made the catcher's child below
  call(pick, "SetSize", Z.pickW, Z.pickH)
  call(pick, "SetPoint", "TOPLEFT", o.zoneFs, "BOTTOMLEFT", -6, -8)
  call(pick, "EnableMouse", true)
  call(pick, "SetClipsChildren", true)
  call(pick, "EnableMouseWheel", true)
  call(K.rect(pick, C.panel, "BACKGROUND"), "SetAllPoints", pick)
  K.edge(pick, C.edge)
  if isFn(pick.SetScript) then
    pick:SetScript("OnMouseWheel", function(_, d) st:scrollPicker(d, 66) end)
    -- the filter box never keeps the keyboard once the list is closed (wave C SHELL)
    pick:SetScript("OnHide", function() if o.pickFind then call(o.pickFind.box, "ClearFocus") end end)
  end
  -- wave C SHELL: a filter box at the list's top (type to narrow by name; Escape clears it, then closes the list;
  -- Enter picks the first zone listed) and jump links to the headings under it
  o.pickFind = Win.pickFindBox(pick)
  o.jumps = {}
  local prevJ = nil
  for i, j in ipairs(Win.PICK_JUMPS) do
    local b, fs = K.link(pick, "small", C.gold, function() Win.pickJump(j.group) end)
    call(fs, "SetText", j.text)
    call(fs, "ClearAllPoints")
    if prevJ then call(fs, "SetPoint", "LEFT", prevJ, "RIGHT", 16, 0)
    else call(fs, "SetPoint", "TOPLEFT", pick, "TOPLEFT", 12, -36) end
    local okL, lv = call(pick, "GetFrameLevel")
    if okL and type(lv) == "number" then call(b, "SetFrameLevel", lv + 2) end
    if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "AnyUp") end
    local okH, hl = pcall(b.CreateTexture, b, nil, "HIGHLIGHT")
    if okH and isTable(hl) then call(hl, "SetAllPoints", b); call(hl, "SetColorTexture", 1, 0.82, 0.3, 0.14) end
    o.jumps[i] = { b = b, fs = fs, group = j.group, text = j.text }
    prevJ = fs
  end
  call(pick, "Hide")
  local catcher = CreateFrame("Button", nil, UIParent)
  o.catcher = catcher
  call(catcher, "Hide")
  call(catcher, "SetFrameStrata", "DIALOG")
  call(catcher, "SetFrameLevel", 1)
  call(catcher, "SetAllPoints", UIParent)
  call(catcher, "EnableMouse", true)
  if isFn(catcher.RegisterForClicks) then pcall(catcher.RegisterForClicks, catcher, "LeftButtonUp", "RightButtonUp") end
  Win.adoptPopup(pick, catcher, f)
  Win.adoptPopup(key, catcher, f)
  call(key, "SetPoint", "TOPRIGHT", o.keyB, "BOTTOMRIGHT", 0, -4)
  if isFn(catcher.SetScript) then catcher:SetScript("OnClick", function()
    if isTable(Win.pickLog) and st.picker then Win.pickLog.catcher = Win.pickLog.catcher + 1 end
    Win.popupLog.outside = Win.popupLog.outside + 1
    Win.popupClose("outside")
    Win.marksMenu(false); st:closePicker()
  end) end

  -- the corner that scales the window
  local grip = CreateFrame("Button", nil, f)
  o.grip = grip
  call(grip, "SetSize", 16, 16)
  call(grip, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
  local okL, level = call(f, "GetFrameLevel")
  if okL and type(level) == "number" then o.gripLevel = level + 20; call(grip, "SetFrameLevel", o.gripLevel) end
  for i = 0, 2 do
    local t = K.rect(grip, C.faint, "OVERLAY")
    call(t, "SetPoint", "BOTTOMRIGHT", grip, "BOTTOMRIGHT", -3 - i * 4, 3)
    call(t, "SetSize", 2, 2 + i * 4)
  end
  -- (M1-241 review) with both parts away the corner lies on the map's own bottom right corner: a tab of the window's
  -- border behind it (the map's handles' look: the bar's fill, the window's edge on its top and left, the corner
  -- between them cut by a pixel), flush with the map's corner, Win.GRIP_TAB square. Hidden otherwise (Win.placeGrip).
  do
    local T = Win.GRIP_TAB
    local fill, edge = C.hubBar or C.bar, C.edge
    local function piece(c, layer, x, y, pw, ph)            -- x, y from the tab's top left, y downward
      local t = K.rect(grip, c, layer)
      call(t, "SetSize", pw, ph)
      call(t, "SetPoint", "TOPLEFT", grip, "BOTTOMRIGHT", 1 - T + x, T - 1 - y)
      call(t, "Hide")
      return t
    end
    o.gripTab = {
      piece(fill, "BACKGROUND", 1, 2, T - 1, T - 2), piece(fill, "BACKGROUND", 2, 1, T - 2, 1),
      piece(edge, "BORDER", 0, 2, 1, T - 2), piece(edge, "BORDER", 2, 0, T - 2, 1), piece(edge, "BORDER", 1, 1, 1, 1),
    }
  end
  wireCorner(o)
  -- Full screen, restore and layout changes still change the logical size.
  local lastSize, sizeWait = -1, false
  local function sizePaint()
    sizeWait = false
    lastSize = clock() or 0
    mark({ map = true, marks = true, listPlace = true, boxPlace = true })
    paint()
  end
  -- Escape closes the zone picker before the window: what UISpecialFrames holds is a frame of ours that stands for
  -- the window (review R21, R23). Hidden by the game's Escape, it closes the picker and shows itself again, or
  -- closes the window. Hidden with the whole interface (Alt+Z), it is still "shown" and does nothing.
  -- (A try after a failed build takes over the frame the failed try made: UISpecialFrames holds its name.)
  local esc = rawget(_G, "KoboldsCandleWindowEscape")
  if not (isTable(esc) and isFn(esc.SetScript)) then esc = CreateFrame("Frame", "KoboldsCandleWindowEscape", UIParent) end
  o.escape = esc
  call(esc, "Hide")
  call(esc, "SetSize", 1, 1)
  if isFn(esc.SetScript) then
    esc:SetScript("OnHide", function(me)
      local okS, still = call(me, "IsShown")
      if okS and still == true then return end
      if not (w == o and f:IsShown() == true) then return end
      -- the one Escape order (S01b, Win.escape): a popup first (the Marks menu too, review MT7), then the window
      local okE, did = pcall(Win.escape, "the game's Escape (the stand-in frame)")
      if not okE and isFn(NS.caught) then NS.caught("the window's Escape", did) end
      if okE and did == "popup" then
        if not (isFn(NS.after) and NS.after(0, function() if f:IsShown() == true then call(me, "Show") end end)) then call(me, "Show") end
      end
    end)
  end
  if isFn(f.SetScript) then
    f:SetScript("OnSizeChanged", function()
      if w ~= o then return end
      if o.ownSize then return end           -- (M1-241) the paint that cut the window has placed every part already
      -- (M1-241) sized by someone else: the whole window takes the new size in each way nothing is cut
      local okW, nw = call(f, "GetWidth")
      local okH, nh = call(f, "GetHeight")
      local away = isTable(o.cutAway) and o.cutAway or {}
      if okW and type(nw) == "number" and nw > 0 and not away.column then o.fullW = nw end
      if okH and type(nh) == "number" and nh > 0 and not away.shelf then o.fullH = nh end
      local now = clock()
      if not now or now - lastSize >= Win.RESIZE_EVERY then sizePaint()
      elseif not sizeWait then
        sizeWait = true
        if not (isFn(NS.after) and NS.after(Win.RESIZE_EVERY - (now - lastSize), function() if sizeWait then sizePaint() end end)) then
          sizeWait = false
        end
      end
    end)
    f:SetScript("OnShow", function()        -- also after the interface was hidden and shown (review R11)
      if w ~= o then return end
      call(esc, "Show")
      Win.youTicking(true)
      Win.fadeTicking(true)                  -- the fade while the character moves (its own setting)
      Win.layerDirty()                       -- every layer placed again (MAPWIN)
      -- a view told it was hidden (the interface hidden and shown again) is shown again by a paint (wave C); what
      -- changed while the interface was hidden (paint waits for the window to be visible, review S10) too
      local hidView = o.viewShown == nil and not Win.zoneShown()
      if hidView or next(dirty) ~= nil then
        if hidView then mark({ view = true }) end
        if not (isFn(NS.after) and NS.after(0, function() if shown() then paint() end end)) then paint() end
      end
    end)
    f:SetScript("OnHide", function()
      if w ~= o then return end
      o.hoverMarker = nil
      if st.hover then Win.hoverQuest(false) end
      o.stopScale()
      o.held = false                         -- a drag cut short by the closing (its release may never come)
      pcall(Win.fadeTicking, false)          -- first: back to full whatever fails below; nothing ticks while hidden
      untip()
      pcall(Win.hideLayers, "closed")        -- MAPWIN: the layers are told the window closed
      Win.popupClose("window hidden")      -- any popup, a view's included (wave C)
      liftBox(nil, false)                  -- a search box over the catcher goes back (S11 review MF4)
      -- the view shown is told it is hidden (its slice-a-frame work stops); the next paint shows it again (onShow)
      local vcur = o.viewShown and Win.viewDef(o.viewShown) or nil
      if vcur and not vcur.builtin and vcur.frame then
        call(vcur.frame, "Hide")
        if vcur.onHide then pcall(vcur.onHide, vcur.frame) end
        o.viewShown = nil
      end
      Win.marksMenu(false)                  -- its chip drawn "on" no more (review MT7)
      st.picker = false
      call(pick, "Hide"); call(catcher, "Hide")
      if o.map then
        pcall(o.map.CancelPress, o.map, "window hidden")   -- its release will never come here (review W3)
        if isFn(o.map.CancelZoom) then pcall(o.map.CancelZoom, o.map) end
        if isFn(o.map.clearPlace) then o.map:clearPlace() end
        -- the detailed ground's pictures are put away and nothing is left waiting to be set (P2-031)
        if isFn(o.map.terrainOff) then pcall(o.map.terrainOff, o.map, "window hidden") end
        pcall(o.map.HoldWheel, o.map, false)               -- no popup open now (review W6)
      end
      Win.youTicking(false)
      -- closed (not only hidden with the whole interface): Escape has nothing of ours to close
      local okS, still = call(f, "IsShown")
      if not (okS and still == true) then
        mapSound("IG_QUEST_LOG_CLOSE")
        call(esc, "Hide")
        -- closed: what was asked before is forgotten, and a search still waiting in the box (its 0.15 s timer) is
        -- dropped, so nothing commits while the window is closed (review S3)
        asked = {}
        if o.find and isFn(o.find.sync) then pcall(o.find.sync) end
        -- the hub's closing list (S01b): every slot told it is hidden (the top bar's box gives the keyboard back, the
        -- shelf stops its reading, the map tools' ticker stops), then the top bar's box shows the state's search
        -- text again, the wiki page's own tooltip (the game's, for a spell) goes, and the keyboard is given back
        if o.hubMode == true then
          -- closed: the hub's pick goes, before the slots hear it (the window's job, not each side page's; review of
          -- S25, SF2)
          if isTable(NS.Hub) and isFn(NS.Hub.selected) and NS.Hub.selected() ~= nil then pcall(NS.Hub.select, nil) end
          pcall(Win.hideSlots, "closed")
          local HB = NS.HubBar
          if isTable(HB) and isFn(HB.sync) then pcall(HB.sync) end
          local WP = NS.WikiPage
          if isTable(WP) and isFn(WP.tipHide) then pcall(WP.tipHide) end
        end
        if o.keyFrame then pcall(Win.giveKeys, o, "the window closed") end   -- the keyboard back to the game
      end
    end)
  end
  if isTable(UISpecialFrames) then
    local listed = false
    for _, n in ipairs(UISpecialFrames) do if n == "KoboldsCandleWindowEscape" then listed = true end end
    if not listed then table.insert(UISpecialFrames, "KoboldsCandleWindowEscape") end
  end
  -- MAPWIN: the holders of the layers registered before the window was built; full screen when it was left so
  o.holders = {}
  for _, L in ipairs(Win.layerList) do Win.makeHolder(L, o) end
  Win.applyHub(o)                       -- S01a: the hub's layout when the switch is on (the hub off: nothing changes)
  Win.applyPlace(o)
  call(f, "Hide")
  return o
end

---------------------------------------------------------------------------------------------------------------
-- Painting: the map (laid out only when its zone or its size changed), its markers, the open quest's spots, the key
---------------------------------------------------------------------------------------------------------------

local function canvasSize()
  local m = w.map
  if not m then return 0, 0 end
  local okB, cw, ch = pcall(m.canvasBox, m)
  if okB and type(cw) == "number" and type(ch) == "number" then return cw, ch end
  return 0, 0
end

-- The map's size in an area avW x avH: its layer's shape, as large as fits (CandleMap's own rule, Map.fit)
local function mapTarget(avW, avH)
  local M, m = NS.Map, w.map
  local okB, _, _, _, _, _, L = pcall(m.canvasBox, m)
  if not (okB and isTable(L)) then L = M.DEFAULT_LAYER end
  return M.fit(L.w, L.h, max(M.MIN_W, avW), max(M.MIN_H, avH))
end

-- What the map should show: the zone, or the dungeon's map when the state holds one (MAPWIN) -> key, Show's argument
-- Since 2026-11-20 also the client's own map tiles of an original dungeon (Dungeon.lua's art): inside one (the art
-- instance), or its zone picked from anywhere; the floor is the state's (st:artNow). No art known: the zone, as before.
local function mapWant()
  local id = isFn(st.instanceMap) and st:instanceMap() or nil
  if type(id) == "number" then return "i" .. id, id end
  local a = isFn(st.artNow) and st:artNow() or nil
  if a then
    local desc = Win.artMap(a.art, a.floor, a.zoneKey, a.inside)
    -- desc.sense: the turn sense of a piece map (/candle dungeon turn flips it: another picture of the same map)
    if desc then return "a:" .. a.art .. ":" .. a.floor .. ":" .. tostring(a.zoneKey) .. ":" .. tostring(desc.sense), desc end
  end
  return st.zone, st.zone
end

local function placeMap(avW, avH)
  local m, M = w.map, NS.Map
  local want, arg = mapWant()
  if want and w.mapZone ~= want then
    if not m.model then             -- nothing drawn yet: sized first, so the one Show draws it at its size
      local tw, th = mapTarget(avW, avH)
      pcall(m.Layout, m, tw, th)
    end
    w.mapZone = want
    pcall(m.Show, m, arg)
    counts.map = counts.map + 1
    w.mergeZoom = 1                 -- another map is shown whole (CandleMap resets its zoom)
  end
  local cw, ch = mapTarget(avW, avH)
  if cw <= 0 or ch <= 0 then cw, ch = avW, avH end
  if m.w ~= max(M.MIN_W, cw) or m.h ~= max(M.MIN_H, ch) then
    local had = m.model and true or false
    pcall(m.Layout, m, cw, ch)
    if had then counts.map = counts.map + 1 end
  end
  call(m.frame, "ClearAllPoints")
  call(m.frame, "SetPoint", "TOPLEFT", w.mapHost, "TOPLEFT", floor((avW - cw) / 2), 0)
  call(w.mapHost, "SetSize", avW, ch)
  Win.view.map = { w = cw, h = ch, x = floor((avW - cw) / 2) }
end

local function onZoneMap(env)
  if not w.map then return false end
  local okC, id = pcall(w.map.Current, w.map)
  local z = zoneRec(st.zone, env)
  return okC and z and z.map and id == z.map or false
end

-- The marks on Candle's own map: Marks.lua's model, the same one the game's map draws (WorldMarks.lua). ONE pool of
-- frames, each a giver mark or an objective spot as each paint needs (the model caps them at Marks.CAP in all).
-- MARKS2 (2026-11-19): an objective place is a badge (Skin.badge): its quest's colour, a dark rim, a sign for what the
-- player does there. 17 units in all with the rim: the sign (11) reads at the owner's scale, the badge stays under
-- the giver marks (22) in size and level. It was a 7 px dot with a 10 px rim.
Win.SPOT_PX = 17             -- an objective badge with its rim, as on the game's map (WorldMarks.SPOT_PX)
Win.FLAG_LEVEL = 210         -- the open quest's flags, over the marks' canvas: above every mark (+1 .. +201)
Win.CORPSE_LEVEL = 230       -- the character's body: above the flags, under the character's marker (+250)
Win.CORPSE_SIZE = 24            -- the game's own corpse pin is 24 x 24
Win.MARK_HINT = "Click: list only these."

local function ink(tone)
  if tone == "dim" then return Skin().C.dim end
  if isTable(tone) then return tone end
  if type(tone) == "string" then return Skin().colour(tone) end
  return nil
end
function Win.giverTip(mk)
  -- a mark across the border: the click opens its own zone first (Win.nearClick)
  local hint = Win.MARK_HINT
  if isTable(mk) and isTable(mk.near) then hint = string.format(Win.NEAR_HINT, tostring(mk.near.name)) end
  local D, env = NS.HubShelfData, Win.env()
  if hubApplied and D and D.giverView and mk and #(mk.ids or {}) > 1 then
    local ids = {}
    for _, id in ipairs(mk.ids) do ids[id] = true end
    local key = D.giverView(mk.near and mk.near.zone or st.zone, env, mk.mark, ids)
    if key then
      local label = D.STATUS_LABELS[key]
      if key == "notyet" then label = label .. " and see why"
      elseif key == "have" then label = label .. " in your log, ready quests first" end
      hint = "Click to open " .. label .. (mk.near and (" in " .. tostring(mk.near.name)) or "") .. "."
    end
  end
  return NS.Marks.ink(NS.Marks.giverTip(mk, env, hint), ink)
end
function Win.spotTip(p) return NS.Marks.ink(NS.Marks.spotTip(p, Win.env()), ink) end

-- A spawn can carry several objective badges exactly on top of one another. Read only the marks drawn here,
-- never names or a fresh database query. A quest with no known objective still owns its badge (e.g. a door).
-- -> { [quest id] = { [objective index] = true } }
function Win.spotMatches(spot)
  local matches = {}
  local function add(s)
    if type(s.quest) ~= "number" then return end
    local lines = matches[s.quest] or {}
    matches[s.quest] = lines
    if type(s.objective) == "number" and s.objective > 0 then lines[s.objective] = true end
  end
  if not isTable(spot) then return matches end
  add(spot)
  if w and spot.x and spot.y then
    for _, p in ipairs(w.markerPool) do
      local s = p.spot
      if p.placed and p.role == "spot" and s and s ~= spot and s.x == spot.x and s.y == spot.y then
        local ok, shown = call(p.b, "IsShown")
        if ok and shown then add(s) end
      end
    end
  end
  return matches
end

-- A modified click still belongs to the map (for example, a personal pin).
local function modifiedClick()
  local function held(probe)
    if not isFn(probe) then return false end
    local ok, down = pcall(probe)
    return ok and (down == true or down == 1)
  end
  return held(rawget(_G, "IsModifierKeyDown")) or held(rawget(_G, "IsShiftKeyDown"))
    or held(rawget(_G, "IsAltKeyDown")) or held(rawget(_G, "IsControlKeyDown"))
end

local function markerWidget(i)
  local p = w.markerPool[i]
  if p then return p end
  local b = CreateFrame("Button", nil, w.marks)
  p = { b = b, mark = Skin().mark(b), role = "giver" }
  -- the hover text of this mark as it is now (P2-054: a boss mark under the same point adds its own lines to it,
  -- Dungeon.bossHover). A field on a frame of OURS
  b.candleTip = function()
    if p.role == "spot" then return p.spot and Win.spotTip(p.spot) or nil end
    return p.marker and Win.giverTip(p.marker) or nil
  end
  call(p.mark.frame, "SetPoint", "CENTER", b, "CENTER", 0, 0)
  -- Both roles now take clicks and hover. EnableMouse alone suffices on clients without split controls.
  call(b, "EnableMouse", true)
  call(b, "SetMouseClickEnabled", true)
  call(b, "SetMouseMotionEnabled", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  if isFn(b.SetScript) then
    -- Let the canvas pan from a badge too. Finish once whether OnMouseUp or OnClick arrives first.
    local function finishLeft()
      if w.map.press then p.blockLeft = w.map:endPress("LeftButton", p.spot or p.marker) ~= "badge" end
    end
    call(b, "SetScript", "OnMouseDown", function(_, button)
      if button ~= "LeftButton" then return end
      p.down, p.blockLeft = p.spot or p.marker, false
      if p.spot or (p.marker and w.map:pinClick(button)) then w.map:beginPress(button, p.down) end
    end)
    call(b, "SetScript", "OnMouseUp", function(_, button)
      if button == "LeftButton" then finishLeft() end
    end)
    call(b, "SetScript", "OnClick", function(_, button)
      if button == nil or button == "LeftButton" then
        finishLeft()
        local skip = p.blockLeft or (p.down and p.down ~= (p.spot or p.marker))
        p.down, p.blockLeft = nil, false
        if skip then return end
      end
      if p.role == "spot" then
        if button == "RightButton" or modifiedClick() then
          if not (w.map.press and w.map.press.moved) then Win.passClick(button, "an objective badge") end
        elseif (not button or button == "LeftButton") and p.placed and p.spot then
          Win.openObjective(p.spot)
        end
        return
      end
      if button == "RightButton" or w.map:pinClick(button) then Win.passClick(button, "a quest mark") return end
      if p.role == "giver" and p.near and p.marker then Win.nearClick(p.marker) return end
      if p.role == "giver" and p.index then Win.filterMarker(p.index) end
    end)
    b:SetScript("OnEnter", function(me)
      if p.role == "spot" then
        if p.spot then
          tip(me, Win.spotTip(p.spot))
          Win.hoverQuest(p.spot.quest, p.spot)
          w.hoverMarker = p
        end
        return
      end
      if st.hoverMatches then Win.hoverQuest(false) end
      w.hoverMarker = p
      if p.marker then tip(me, Win.giverTip(p.marker)) end
    end)
    local function leave()
      if w.hoverMarker ~= p then return end   -- an old badge may lose the mouse after the new one gained it
      w.hoverMarker = nil
      if p.role == "spot" then Win.hoverQuest(false) end
      untip()
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)              -- also when culled by a pan or reused as another mark
  end
  w.markerPool[i] = p
  return p
end

-- A click on a mark of ours that is not the mark's own: the map under it takes it (CandleMap.lua's PassClick; S22)
function Win.passClick(button, via)
  local m = w and w.map
  if not (isTable(m) and isFn(m.PassClick)) then return nil end
  local ok, r = pcall(m.PassClick, m, button, via)
  if not ok and isFn(NS.caught) then pcall(NS.caught, "map click handed on", r) end   -- never lost without a trace (S22)
  return ok and r or nil
end

-- A badge entered or left: the state's hover (scope "hover"), when the state has the command (State.lua's setHover,
-- another work item's); without it nothing happens.
function Win.hoverQuest(id, spot)
  if type(st.setHover) ~= "function" then return false end
  local ok = pcall(st.setHover, st, id or false, spot and Win.spotMatches(spot))
  return ok
end

-- a ring under a giver mark, for the hovered quest's turn-in (made the first time it is needed)
local function giverRing(p)
  if p.ring then return p.ring end
  p.ring = p.b:CreateTexture(nil, "BACKGROUND")
  call(p.ring, "SetTexture", "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga")
  call(p.ring, "SetVertexColor", Skin().C.gold[1], Skin().C.gold[2], Skin().C.gold[3], 1)
  call(p.ring, "SetPoint", "CENTER", p.b, "CENTER", 0, 0)
  call(p.ring, "Hide")
  return p.ring
end

local function asGiver(p)
  if p.role == "giver" then return p end
  p.role = "giver"
  if p.badge then p.badge:Ring(false); p.badge:Hide() end
  call(p.mark.frame, "Show")
  return p
end
local function asSpot(p)
  if p.role == "spot" then return p end
  p.role = "spot"
  if not p.badge then p.badge = Skin().badge(p.b) end   -- made the first time a frame of the pool becomes a spot
  if p.ring then call(p.ring, "Hide") end
  call(p.mark.frame, "Hide")
  p.badge:Show()
  return p
end

-- The layers this map shows (the Marks menu; saved with the game's map's, WorldMap.lua) and the log's order
local function layers()
  local WM = NS.WorldMap
  if isTable(WM) and isFn(WM.layers) then
    local ok, t = pcall(WM.layers, "window")
    if ok and isTable(t) then return t end
  end
  return NS.Marks.defaults("window")
end
local function logOrder()
  local WM = NS.WorldMap
  if isTable(WM) and isTable(WM.adapter) and isFn(WM.adapter.logOrder) then
    local ok, o = pcall(WM.adapter.logOrder)
    if ok and isTable(o) then return o end
  end
  return nil
end

-- The marks model is kept while nothing it is built from moved (review MT9): the env's version, the zone and its
-- map, the merge distance (the canvas width), the layers and the open quest. Without NS.envVersion: built every time.
local modelKeep = { key = false, model = false }
local function envVersion()
  if not isFn(NS.envVersion) then return nil end
  local ok, v = pcall(NS.envVersion)
  if ok and v ~= nil then return tostring(v) end
  return nil
end
local function layersKey(t)
  local ks = {}
  for k, v in pairs(t) do ks[#ks + 1] = tostring(k) .. "=" .. tostring(v) end
  table.sort(ks)
  return table.concat(ks, ",")
end
-- dg: the quest places of the dungeon's map shown (Dungeon.questPlaces, ticket P2-054) or nil: the same model, built
-- from those places instead of the zone map's
local function marksModel(env, d, map, open, dg)
  local on = layers()
  local ver = envVersion()
  local dkey = dg and ("dg:" .. tostring(dg.art) .. ":" .. tostring(dg.floor) .. ":" .. tostring(dg.fallback)) or ""
  local key = ver and table.concat({ ver, tostring(st.zone), tostring(map), tostring(d), layersKey(on), tostring(open), dkey }, ";") or false
  if key and key == modelKeep.key and modelKeep.model then return modelKeep.model end
  counts.model = counts.model + 1
  local model = NS.Marks.build(st.zone, env, { merge = d, layers = on, map = map, open = open, order = logOrder(),
    dungeon = dg })
  modelKeep.key, modelKeep.model = key, model
  return model
end
Win.forgetMarks = function() modelKeep.key, modelKeep.model = false, false; if w then w.placedKey = false end end

-- The neighbouring zones' marks (owner 2026-12-14; Marks.nearJob, notes/neighbours.md). NOT SEEN IN GAME. The marks a
-- zone around the one shown would draw on its own map, put on this map where they fall inside its picture: read a
-- slice a frame by the window's driver (Win.nearStep; Marks.nearJob: the reads kept for the session, a Track click only
-- filters again), kept while the shown model is kept, drawn once done, under the zone's own marks, in a thin dark ring
-- (Win.NEAR_LOOK), their hover's first line naming their zone. The Marks menu's "Neighbouring zones".
-- The look (owner 2026-12-14: "faint" did not read as "across the border"; both drawn, one kept by the pictures):
-- "ring": the mark at Win.NEAR_RING_ALPHA inside a thin dark ring; "dim": the mark at Win.NEAR_DIM_ALPHA alone. The
-- mark keeps its own colour (its quest's) either way.
-- (M1-229; the owner in game, 2026-12-15: "Id also like to remove the border around ones not in the zone. It adds a
-- bit of clutter") the kept look is "dim": the mark alone, fainter than the zone's own; "ring" stays one word away.
Win.NEAR_LOOK = "dim"
Win.NEAR_RING_ALPHA = 0.7
Win.NEAR_DIM_ALPHA = 0.55
Win.NEAR_RING = { 0.08, 0.06, 0.04, 0.95 }   -- the ring's colour: near black, so it reads on any map art
Win.NEAR_RING_PAD = 6                         -- the ring is this much wider than the mark
function Win.nearAlpha() return Win.NEAR_LOOK == "dim" and Win.NEAR_DIM_ALPHA or Win.NEAR_RING_ALPHA end
Win.NEAR_ALPHA = Win.NEAR_RING_ALPHA          -- (the look's alpha now: kept in step by nearAt)
Win.NEAR_HINT = "Click: open %s and list only these."
Win.NEAR_CUT = "%d more marks across the border not drawn."
local nearKeep = { key = false, job = false }
local function nearOn()
  local WM = NS.WorldMap
  if isTable(WM) and isFn(WM.nearZones) then
    local ok, v = pcall(WM.nearZones)
    if ok then return v == true end
  end
  return true
end
Win.nearOn = nearOn
local function nearJobFor(env, d, map, open, model)
  local Mk = NS.Marks
  if not (nearOn() and map and isTable(model) and isFn(Mk.nearJob)) then return nil end
  local key = modelKeep.model == model and modelKeep.key or false
  if key and nearKeep.key == key and nearKeep.job then return nearKeep.job end
  counts.near = (counts.near or 0) + 1
  local ok, job = pcall(Mk.nearJob, st.zone, env, { merge = d, layers = layers(), map = map, open = open,
    order = logOrder(), shown = model })
  if not (ok and isTable(job)) then return nil end
  nearKeep.key, nearKeep.job = key, job
  -- no kept key (no NS.envVersion): the job would start again at every paint, so it is done here and now
  if not key then pcall(job.run) end
  return job
end
Win.forgetNear = function()
  nearKeep.key, nearKeep.job = false, false
  if isFn(NS.Marks.forgetNear) then NS.Marks.forgetNear() end     -- the session's reads too
end
function Win.nearJobNow() return nearKeep.job or nil end

-- The escort routes of the marks model (ticket P2-032, notes/escort.md): dots along each walk in its quest's colour,
-- each on a dark rim so it reads on any map. Textures of the marks frame, so every mark (a frame above it) is drawn
-- over them; they take no mouse. model nil: every dot is hidden. Where the escorted person is on the path is not
-- drawn: an addon cannot read it. -> dots shown
local ROUTE_ART = "Interface\\AddOns\\KoboldsCandle\\Art\\dot.tga"
local function paintRoutes(model, cw, ch)
  local pool = w.routeDots
  if not pool then pool = {} w.routeDots = pool end
  local used, list = 0, {}
  Win.view.routes = list
  local Mk = NS.Marks
  if model and isTable(model.routes) and w.marks and isFn(Mk.routeDots) then
    local size = Mk.ROUTE_DOT
    for _, r in ipairs(model.routes) do
      local from = used
      local dots, cut = Mk.routeDots(r, cw, ch, Mk.ROUTE_STEP, nil, Mk.ROUTE_DOTS - used)
      local c = isTable(r.colour) and r.colour or Skin().C.gold
      for _, d in ipairs(dots) do
        used = used + 1
        local t = pool[used]
        if not t then
          t = { rim = w.marks:CreateTexture(nil, "ARTWORK", nil, 1), dot = w.marks:CreateTexture(nil, "ARTWORK", nil, 2) }
          call(t.rim, "SetTexture", ROUTE_ART)
          call(t.rim, "SetVertexColor", 0, 0, 0, 0.7)
          call(t.dot, "SetTexture", ROUTE_ART)
          pool[used] = t
        end
        call(t.dot, "SetVertexColor", c[1], c[2], c[3], 1)
        call(t.rim, "SetSize", size + 2, size + 2)
        call(t.dot, "SetSize", size, size)
        call(t.rim, "ClearAllPoints")
        call(t.dot, "ClearAllPoints")
        call(t.rim, "SetPoint", "CENTER", w.marks, "TOPLEFT", d[1], -d[2])
        call(t.dot, "SetPoint", "CENTER", w.marks, "TOPLEFT", d[1], -d[2])
        call(t.rim, "Show")
        call(t.dot, "Show")
      end
      list[#list + 1] = { quest = r.quest, colour = c, dots = used - from, cut = cut, last = r.last, first = dots[1],
        points = r.points, total = r.total }
    end
  end
  for i = used + 1, #pool do call(pool[i].rim, "Hide"); call(pool[i].dot, "Hide") end
  return used
end

function Win.syncCardMarks()
  local r = w.hubMode and w.hub and w.hub.slots.side
  local C = NS.HubCards
  if r and r.shown and isTable(C) and isFn(C.syncMarks) then
    local ok, err = pcall(C.syncMarks, r.frame, Win.view)
    if not ok and isFn(NS.caught) then NS.caught("Your quests: map marks", err) end
  end
  -- (M1-234) the shelf's rows fill their track boxes from the same Win.view.cardColours; the shelf paints before the marks
  local sh, HS = w.hubMode and w.hub and w.hub.slots.shelf, NS.HubShelf
  if sh and sh.shown and isTable(HS) and isFn(HS.syncTrackBoxes) then
    local ok, err = pcall(HS.syncTrackBoxes, sh.frame)        -- as the cards' call above: a fault never stops the marks pass
    if not ok and isFn(NS.caught) then NS.caught("the shelf's track boxes: map marks", err) end
  end
end

-- (M1-230, the owner's chosen picture: crowded-markers-c.png) The objective badges in view grouped: the nearby spots
-- of ONE objective are one badge (the sign of what to do there and the quest's letters, in the quest's colour) and
-- small plain dots, a dotted line from each dot to its badge (Marks.grouping, in screen units: a zoom changes the
-- groups). Run by every placing and once when a drag or a glide is over (panMoved), never while the map moves: a
-- line's beads are its dot's own textures and move with it. A badge told the same thing twice lays nothing out.
-- A spot across the border (p.near, drawn faint) never shares a group with the zone's own: those group among
-- themselves, so the zone's own spots never hang under a faint flag. The cost leans on the 25-spot caps
-- (Marks.SPOTS, Pins.SPOTS): see Marks.groupSpots.
local function groupSpots(v)
  local Mk, K = NS.Marks, Skin()
  if not (isTable(Mk) and isFn(Mk.grouping) and isFn(K.flagBox)) then return end
  local points, at = {}, {}
  for _, p in ipairs(w.markerPool or {}) do
    if p.placed and p.role == "spot" and p.badge and p.spot and p.row then
      if p.row.shown then
        at[#at + 1] = p
        local ini = p.row.initial
        points[#points + 1] = { x = p.px, y = -p.py,
          key = ini and ((p.near and "near:" or "") .. Mk.groupKey(p.spot.quest, p.spot.objective, p.spot.kind)) or nil,
          halfW = ini and #ini > 1 and K.flagBox(Win.SPOT_PX, #ini) / 2 or nil }   -- two letters: a wider flag
      else
        p.badge:Group(p.row.initial, nil)            -- out of view: its whole badge when a move brings it back
      end
    end
  end
  local fw, fh = K.flagBox(Win.SPOT_PX)
  local out = Mk.grouping(points, { radius = Mk.groupRadius(v and v.w), halfW = fw / 2, halfH = fh / 2 })
  for i, p in ipairs(at) do
    local way = out[i] or nil
    p.badge:Group(p.row.initial, way)
    -- a small dot of this zone goes one level under its badges (+2 under +3), so no dotted line crosses a badge's
    -- face; still above the marks across the border, which share the lowest level (+1)
    local lvl = p.baseLevel and (p.baseLevel - ((way and not p.near) and 1 or 0)) or nil
    if lvl and p.groupLevel ~= lvl then
      p.groupLevel = lvl
      if not p.badge.ringOn then call(p.b, "SetFrameLevel", lvl) end
    end
  end
  Win.view.grouped = { badges = 0, dots = 0, beads = 0 }
  for i = 1, #at do
    local way = out[i]
    if way then
      Win.view.grouped.dots = Win.view.grouped.dots + 1
      Win.view.grouped.beads = Win.view.grouped.beads + #way.dots
    else
      Win.view.grouped.badges = Win.view.grouped.badges + 1
    end
  end
end

local function paintMarkers(env)
  counts.marks = counts.marks + 1
  local cw, ch = canvasSize()
  -- inside a dungeon (P2-054): the map shown is the zone's own dungeon map (a painted floor or the fallback view of
  -- an original dungeon) and the data has quest places for it. The marks are then the same model's, on those places
  local dg = nil
  if w.marks and w.map and cw > 0 and ch > 0 and Win.zoneShown() then
    local art = Win.artShown()
    local D = NS.Dungeon
    if art and art.zoneKey == st.zone and isTable(D) and isFn(D.questPlaces) then
      local okD, t = pcall(D.questPlaces, art)
      dg = okD and isTable(t) and t or nil
    end
  end
  Win.view.dungeonQuests = dg and { art = dg.art, floor = dg.floor, fallback = dg.fallback } or nil
  local onMap = w.marks and (dg ~= nil or onZoneMap(env)) and cw > 0 and ch > 0
  local px = Win.SIZE.markPx
  -- MAPWIN: the merge distance is worked out for the zoom the marks were last merged at (w.mergeZoom), so a zoom step
  -- re-places the kept model; Win.onView merges again once the zoom has been still for ZOOM_QUIET
  local v = Win.mapView()
  local zoom = v and v.zoom or 1
  if zoom == 1 then w.mergeZoom = 1 end
  local mz = w.mergeZoom or 1
  local d = onMap and (px + 2) / (cw / zoom * mz) * 100 or 0
  local z = zoneRec(st.zone, env)
  local open = (st.open and type(st.sel) == "number") and st.sel or nil
  local model = onMap and marksModel(env, d, z and z.map or nil, open, dg) or nil
  -- (M1-231) What the cards' track boxes are filled from: the colours of the map AS SHOWN, false when it shows no
  -- quest marks (the continent, a map that is not the zone's). Set on every pass, before the early return below, so
  -- Win.syncCardMarks hands the column the truth also when the column comes back without a map paint.
  Win.view.cardColours = model and model.colours or false
  -- the neighbouring zones' marks: not in a dungeon's map; drawn once the job is done, worked a step a frame till then
  local job = (onMap and model and not dg) and nearJobFor(env, d, z and z.map or nil, open, model) or nil
  if job and not job.done and isFn(Win.nearStart) then Win.nearStart() end
  -- A wider viewport can expose more marks on the same canvas, without changing the model or zoom.
  local fkey = isTable(st.filter) and st.filter.key or nil
  local placedKey = onMap and table.concat({ tostring(model), cw, ch, tostring(fkey), tostring(open), tostring(st.sel),
    tostring(job), tostring(job and job.done), v and v.w or 0, v and v.h or 0 }, ";") or false
  if placedKey and w.placedKey == placedKey and Win.view.markers then return Win.view.markers end
  w.placedKey = placedKey
  -- The menu can stay open across a level change or the last step of a neighbouring zone's work.
  local hiddenLow = NS.Marks.lowCount(model, job)
  if Win.view.hiddenLow ~= hiddenLow then
    Win.view.hiddenLow = hiddenLow
    if Win.marksMenuShown() then NS.WorldMap.paintMenuOf(w.marksMenu) end
  end
  -- M1-135: the log's current order, layer switches and extra places across a border can all change the palette.
  local side = w.hub and w.hub.slots.side
  if side and side.shown and isTable(NS.HubCards) and isFn(NS.HubCards.mapColours) then
    NS.HubCards.mapColours(side.frame, model and model.colours)
  end
  local drawn = {}
  Win.view.markers = drawn
  Win.view.places = {}
  Win.view.spots = nil
  Win.view.near = nil
  for _, p in ipairs(w.markerPool) do call(p.b, "Hide"); p.placed, p.row = false, nil end
  -- a frame is shown only when its place is in the part of the map shown (MAPWIN: zoomed, the rest of the canvas is
  -- clipped, and a hidden frame takes no mouse there)
  local culled = 0
  local function showAt(p, x, y)
    p.placed, p.px, p.py = true, x, y
    if not v or v.zoom == 1 or (x >= v.vx and x <= v.vx + v.w and y >= v.vy and y <= v.vy + v.h) then
      call(p.b, "Show")
      return true
    end
    -- hidden HERE, not only by the sweep above: a widget made by this very placement (the pool grows when a zoom
    -- un-merges marks) is born shown, and stayed shown outside the map's box until the next pan (review of
    -- 2026-12-14, Should fix 4)
    call(p.b, "Hide")
    culled = culled + 1
    return false
  end
  call(w.selRing, "Hide")
  w.ringMark = nil
  for _, sp in ipairs(w.spots or {}) do
    sp.at = nil
    call(sp.pin, "Hide"); call(sp.fs, "Hide"); call(sp.bg, "Hide")
  end
  if not onMap then paintRoutes(nil) return drawn end
  counts.placed = (counts.placed or 0) + 1
  Win.view.model = model
  local list = model.givers
  local toPixel = NS.Map.toPixel
  local okL, lvl = call(w.marks, "GetFrameLevel")
  if not (okL and type(lvl) == "number") then lvl = nil end
  for i, mk in ipairs(list) do
    local p = asGiver(markerWidget(i))
    p.marker, p.index, p.spot, p.near = mk, i, nil, nil
    call(p.b, "SetAlpha", 1)
    Win.fadeMark(p)                                                     -- kept bright while faded (the fade)
    if p.nearRing then call(p.nearRing, "Hide") end
    local x, y = toPixel(mk.x, mk.y, cw, ch)
    call(p.b, "ClearAllPoints")
    call(p.b, "SetSize", px + 4, px + 4)
    call(p.b, "SetPoint", "CENTER", w.marks, "TOPLEFT", x, -y)
    -- above the marks across the border (+1), the groups' small dots (+2) and their badges (+3); +202 at most, as before
    if lvl then call(p.b, "SetFrameLevel", lvl + 3 + min(i, 199)) end
    local how = p.mark:Set(mk.mark, mk.colour, px)
    p.mark:SetCount(mk.count)
    local vis = showAt(p, x, y)
    local on = fkey ~= nil and fkey == mk.key
    if not on and st.open and st.sel then for _, id in ipairs(mk.ids or {}) do if id == st.sel then on = true end end end
    drawn[#drawn + 1] = { key = mk.key, keys = mk.keys, mark = mk.mark, colour = mk.colour, count = mk.count, how = how,
      x = mk.x, y = mk.y, ids = mk.ids, name = mk.name, givers = mk.givers, need = mk.need, idx = mk.idx,
      px = x, py = y, size = px, shown = vis, frame = p.b,
      dungeon = mk.dungeon, unseen = mk.unseen, floorUnsure = mk.floorUnsure, floors = mk.floors }
    p.row = drawn[#drawn]
    if on then w.ringMark = p.row end
  end
  -- where the held quests' objectives are (the model kept them to the tracked rule and the cap), under the givers
  local spotPx = Win.SPOT_PX
  local initials = model.initials or {}
  for k, sp in ipairs(model.spots) do
    local p = asSpot(markerWidget(#list + k))
    p.marker, p.index, p.spot, p.near = nil, nil, sp, nil
    call(p.b, "SetAlpha", 1)
    Win.fadeMark(p)
    if p.nearRing then call(p.nearRing, "Hide") end
    local x, y = toPixel(sp.x, sp.y, cw, ch)
    call(p.b, "ClearAllPoints")
    call(p.b, "SetSize", spotPx, spotPx)
    call(p.b, "SetPoint", "CENTER", w.marks, "TOPLEFT", x, -y)
    -- a badge at +3 and its group's small dots at +2 (groupSpots): both above the marks across the border (+1)
    p.baseLevel, p.groupLevel = lvl and lvl + 3, lvl and lvl + 3
    if lvl then call(p.b, "SetFrameLevel", lvl + 3) end
    local how = p.badge:Set(sp.kind, sp.colour, spotPx)
    local vis = showAt(p, x, y)
    Win.view.places[#Win.view.places + 1] = { x = sp.x, y = sp.y, px = x, py = y, size = spotPx, name = sp.name,
      initial = initials[sp.quest], target = sp.target, quest = sp.quest, count = sp.count, colour = sp.colour, objective = sp.objective,
      kind = sp.kind, how = how, frame = p.b, badge = p.badge, shown = vis, route = sp.route, recorded = sp.recorded,
      dungeon = sp.dungeon, unseen = sp.unseen, floorUnsure = sp.floorUnsure, floors = sp.floors }
    p.row = Win.view.places[#Win.view.places]
  end
  -- across the border (Marks.nearJob): the same glyphs, dimmed, under the zone's own marks (the lowest level)
  local near = { on = nearOn(), job = job ~= nil, done = job and job.done or false, drawn = 0, cut = job and job.cut or 0,
    givers = {}, spots = {}, zones = {}, steps = job and job.steps or 0, checks = job and job.checks or 0,
    most = job and job.most or 0, tasks = job and job.tasks or 0, reads = job and job.reads or nil }
  Win.view.near = near
  if job then for _, nb in ipairs(job.list or {}) do near.zones[#near.zones + 1] = nb.name end end
  if job and job.done then
    local base = #list + #model.spots
    local function nearAt(p, m, x, y, size)
      call(p.b, "ClearAllPoints")
      call(p.b, "SetSize", size, size)
      call(p.b, "SetPoint", "CENTER", w.marks, "TOPLEFT", x, -y)
      if lvl then call(p.b, "SetFrameLevel", lvl + 1) end               -- under the zone's own marks (+2 and up)
      Win.NEAR_ALPHA = Win.nearAlpha()
      call(p.b, "SetAlpha", Win.NEAR_ALPHA)
      Win.fadeMark(p)
      if Win.NEAR_LOOK == "ring" then
        if not p.nearRing then
          p.nearRing = p.b:CreateTexture(nil, "BACKGROUND")
          call(p.nearRing, "SetTexture", "Interface\\AddOns\\KoboldsCandle\\Art\\pin_ring.tga")
          call(p.nearRing, "SetPoint", "CENTER", p.b, "CENTER", 0, 0)
        end
        local c = Win.NEAR_RING
        call(p.nearRing, "SetVertexColor", c[1], c[2], c[3], c[4])
        call(p.nearRing, "SetSize", size + Win.NEAR_RING_PAD, size + Win.NEAR_RING_PAD)
        call(p.nearRing, "Show")
      elseif p.nearRing then call(p.nearRing, "Hide") end
      near.drawn = near.drawn + 1
      return showAt(p, x, y)
    end
    for k, sp in ipairs(job.spots) do
      local p = asSpot(markerWidget(base + k))
      p.marker, p.index, p.spot, p.near = nil, nil, sp, sp.near
      p.baseLevel, p.groupLevel = lvl and lvl + 1, lvl and lvl + 1
      local x, y = toPixel(sp.x, sp.y, cw, ch)
      local how = p.badge:Set(sp.kind, sp.colour, spotPx)
      local vis = nearAt(p, sp, x, y, spotPx)
      near.spots[#near.spots + 1] = { x = sp.x, y = sp.y, px = x, py = y, quest = sp.quest, name = sp.name, kind = sp.kind,
        initial = initials[sp.quest], colour = sp.colour, zone = sp.near.zone, zoneName = sp.near.name, how = how, frame = p.b, shown = vis, spot = sp,
        ring = p.nearRing }
      p.row = near.spots[#near.spots]
    end
    base = base + #job.spots
    for k, mk in ipairs(job.givers) do
      local p = asGiver(markerWidget(base + k))
      p.marker, p.index, p.spot, p.near = mk, nil, nil, mk.near
      local x, y = toPixel(mk.x, mk.y, cw, ch)
      local how = p.mark:Set(mk.mark, mk.colour, px)
      p.mark:SetCount(mk.count)
      local vis = nearAt(p, mk, x, y, px + 4)
      near.givers[#near.givers + 1] = { x = mk.x, y = mk.y, px = x, py = y, key = mk.key, mark = mk.mark, ids = mk.ids,
        name = mk.name, zone = mk.near.zone, zoneName = mk.near.name, how = how, frame = p.b, shown = vis, marker = mk,
        ring = p.nearRing }
      p.row = near.givers[#near.givers]
    end
  end
  groupSpots(v)                             -- (M1-230) every badge in view: a group's badge, or a small dot and its line
  -- the escort routes of the quests that show: a dotted path under the marks
  paintRoutes(model, cw, ch)
  Win.view.culled = culled
  Win.view.merge = { zoom = mz, d = d }
  if w.ringMark then
    call(w.selRing, "ClearAllPoints")
    call(w.selRing, "SetSize", px * 2, px * 2)
    call(w.selRing, "SetPoint", "CENTER", w.marks, "TOPLEFT", w.ringMark.px, -w.ringMark.py)
    call(w.selRing, "Show")
  end
  -- the open quest: where it starts and ends (on the zone's own map: a dungeon's map has no such coordinates)
  if st.open and st.sel and w.spots and not dg then
    local L = NS.Box
    local z = zoneRec(st.zone, env)
    local okS, sp = false, nil
    if isTable(L) and isFn(L.spots) and z then okS, sp = pcall(L.spots, st.sel, env, z.map) end
    if okS and isTable(sp) then
      local a, b = sp.start, sp.finish
      local same = a and b and (a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 < 4
      local function put(s, pt, word)
        s.at = pt
        local x, y = toPixel(pt[1], pt[2], cw, ch)
        call(s.pin, "ClearAllPoints")
        call(s.pin, "SetPoint", "BOTTOM", w.marks, "TOPLEFT", x, -y + 2)
        call(s.fs, "SetText", word)
        call(s.pin, "Show"); call(s.fs, "Show"); call(s.bg, "Show")
      end
      if a then put(w.spots[1], a, same and "Starts, ends" or "Starts") end
      if b and not same then put(w.spots[2], b, "Ends") end
      Win.view.spots = sp
    end
  end
  if w.map and w.map.edgeShown then w.map:neighbourCaptions(true, w.markerPool, px / 2) end
  return drawn
end

-- The quest under the mouse (the state's hover, set by a row or a badge): its places and its turn-in mark are ringed.
-- Only rings are shown or hidden on the frames already placed: no model, no placing, no map layout (counts.hover).
local function paintHover()
  counts.hover = counts.hover + 1
  local h = type(st.hover) == "number" and st.hover or nil
  if NS.MiniMarks and isFn(NS.MiniMarks.hoverQuest) then NS.MiniMarks.hoverQuest(h) end
  local seen = { quest = h, places = 0, marks = 0 }
  for _, p in ipairs(w.markerPool or {}) do
    local on = false
    if h and p.role == "spot" and p.spot then on = p.spot.quest == h
    elseif h and p.role == "giver" and p.marker then
      for _, id in ipairs(p.marker.ids or {}) do if id == h then on = true end end
    end
    local okS, vis = call(p.b, "IsShown")
    if not (okS and vis == true) then on = false end
    if p.role == "spot" and p.badge then
      -- Lift the active group clear of other objectives, returning to its
      -- own layer immediately on leave. Never touch the saved fade settings.
      if p.groupLevel then call(p.b, "SetFrameLevel", p.groupLevel + (on and 202 or 0)) end
      p.badge:Ring(on)
      if on then seen.places = seen.places + 1 end
    elseif p.role == "giver" then
      if on then
        local r = giverRing(p)
        local s = Win.SIZE.markPx + 12
        call(r, "SetSize", s, s)
        call(r, "Show")
        seen.marks = seen.marks + 1
      elseif p.ring then call(p.ring, "Hide") end
    end
  end
  Win.view.hovered = seen
  local side = w.hub and w.hub.slots.side
  if side and side.shown and side.def.hover then side.def.hover(side.frame, st.hoverMatches) end
  return seen
end
Win.paintHover = function() if w then return paintHover() end end

local function keyItem(i)
  local p = w.keyPool[i]
  if p then return p end
  local K = Skin()
  p = { mark = K.mark(w.key), kind = K.kind(w.key), fs = K.text(w.key, "key", K.C.dim), bf = CreateFrame("Frame", nil, w.key) }
  p.badge = K.badge(p.bf)
  call(p.mark.frame, "Hide"); call(p.kind.frame, "Hide"); call(p.fs, "Hide"); call(p.bf, "Hide")
  w.keyPool[i] = p
  return p
end

-- The key under the map: the marks drawn, then the kinds of place on the map (MARKS2: a badge in one quiet colour and
-- its word, in Skin.BADGE_ORDER), then up to four quest kinds of the list. The line clips at its right end.
local function paintKey(markers, items)
  local used, kinds, order = {}, {}, {}
  for _, mk in ipairs(markers) do used[mk.mark] = true end
  for _, it in ipairs(items) do
    if it.kind == "row" then
      used[it.row.mark and it.row.mark.mark or "take"] = true
      for i, k in ipairs(it.row.kinds or {}) do
        if i <= 2 and k.key ~= "class" and k.key ~= "profession" and not kinds[k.key] then kinds[k.key] = k; order[#order + 1] = k.key end
      end
    end
  end
  for _, p in ipairs(w.keyPool) do call(p.mark.frame, "Hide"); call(p.kind.frame, "Hide"); call(p.fs, "Hide"); call(p.bf, "Hide") end
  local prev, n, said = nil, 0, {}
  -- wave C (review U4): the key is a popup, one line per entry: the symbol at the left, its word anchored to it
  local lineH = Win.SIZE.keyLine
  local function place(frame)
    call(frame, "ClearAllPoints")
    call(frame, "SetPoint", "CENTER", w.key, "TOPLEFT", 22, -(30 + (n - 1) * lineH + lineH / 2))
  end
  for _, mk in ipairs({ "take", "turnin", "progress", "lock" }) do
    if used[mk] then
      n = n + 1
      local p = keyItem(n)
      p.mark:Set(mk, Win.KEY_COLOUR[mk], 16)
      p.mark:SetCount(nil)
      place(p.mark.frame)
      call(p.mark.frame, "Show")
      call(p.fs, "ClearAllPoints")
      call(p.fs, "SetPoint", "LEFT", p.mark.frame, "RIGHT", 4, 0)
      call(p.fs, "SetText", Win.KEY_WORD[mk])
      call(p.fs, "Show")
      prev = p.fs
      said[#said + 1] = mk
    end
  end
  local placeKinds = isTable(Win.view.model) and Win.view.model.kinds or nil
  local nPlaces = Win.view.places and #Win.view.places or 0
  for _, kd in ipairs(Skin().BADGE_ORDER) do
    if nPlaces > 0 and isTable(placeKinds) and (placeKinds[kd] or 0) > 0 then
      n = n + 1
      local p = keyItem(n)
      call(p.bf, "SetSize", 16, 16)
      p.badge:Set(kd, Win.KEY_BADGE, 16)
      p.badge:Group("", nil)                       -- (M1-230) as on the map: the flag, here with its sign alone
      place(p.bf)
      call(p.bf, "Show")
      call(p.fs, "ClearAllPoints")
      call(p.fs, "SetPoint", "LEFT", p.bf, "RIGHT", 4, 0)
      call(p.fs, "SetText", Skin().BADGE_WORD[kd])
      call(p.fs, "Show")
      prev = p.fs
      said[#said + 1] = "place:" .. kd
    end
  end
  for i, k in ipairs(order) do
    if i > 4 then break end
    n = n + 1
    local p = keyItem(n)
    p.kind:Set(kinds[k], 16)
    place(p.kind.frame)
    call(p.kind.frame, "Show")
    call(p.fs, "ClearAllPoints")
    call(p.fs, "SetPoint", "LEFT", p.kind.frame, "RIGHT", 4, 0)
    call(p.fs, "SetText", (Skin().KIND_WORD[k] or k):lower())
    call(p.fs, "Show")
    prev = p.fs
    said[#said + 1] = k
  end
  -- the boss marks of a dungeon's map (P2-051): the hollow ring, and that the place is not confirmed
  for _, p in ipairs(w.keyPool) do if p.bossRing then call(p.bossRing, "Hide"); call(p.bossDot, "Hide") end end
  do
    local D = NS.Dungeon
    local okB, bm = false, nil
    if isTable(D) and isFn(D.bossMarksOn) and Win.zoneShown() then okB, bm = pcall(D.bossMarksOn, Win.artShown()) end
    if okB and isTable(bm) and isTable(D.BOSS_MARK) then
      n = n + 1
      local p = keyItem(n)
      local M = D.BOSS_MARK
      if not p.bossRing then
        p.bossRing = p.bf:CreateTexture(nil, "ARTWORK", nil, 1)
        p.bossDot = p.bf:CreateTexture(nil, "ARTWORK", nil, 2)
        call(p.bossRing, "SetTexture", M.ring)
        call(p.bossDot, "SetTexture", M.disc)
        call(p.bossRing, "SetPoint", "CENTER", p.bf, "CENTER", 0, 0)
        call(p.bossDot, "SetPoint", "CENTER", p.bf, "CENTER", 0, 0)
      end
      p.badge:Hide()
      call(p.bf, "SetSize", 16, 16)
      call(p.bossRing, "SetSize", 16, 16)
      call(p.bossDot, "SetSize", 5, 5)
      call(p.bossRing, "SetVertexColor", M.colour[1], M.colour[2], M.colour[3], 1)
      call(p.bossDot, "SetVertexColor", M.colour[1], M.colour[2], M.colour[3], 1)
      call(p.bossRing, "Show"); call(p.bossDot, "Show")
      place(p.bf)
      call(p.bf, "Show")
      call(p.fs, "ClearAllPoints")
      call(p.fs, "SetPoint", "LEFT", p.bf, "RIGHT", 4, 0)
      call(p.fs, "SetText", D.BOSS_KEY_WORD)
      call(p.fs, "Show")
      prev = p.fs
      said[#said + 1] = "boss"
    end
  end
  if n == 0 then
    n = 1
    local p = keyItem(1)
    call(p.fs, "ClearAllPoints")
    call(p.fs, "SetPoint", "LEFT", w.key, "TOPLEFT", 12, -(30 + lineH / 2))
    call(p.fs, "SetText", "Nothing is marked on this map.")
    call(p.fs, "Show")
  end
  call(w.key, "SetHeight", 30 + n * lineH + 8)
  Win.view.key = said
end

---------------------------------------------------------------------------------------------------------------
-- Painting: the breadcrumb, the zone picker, the status line
---------------------------------------------------------------------------------------------------------------

-- the zone's name in the breadcrumb: LANG's NS.Names.zone(zoneKey) (the client's name) when it answers, else the data's
local function crumbName(key, env)
  local N = NS.Names
  if key and isTable(N) and isFn(N.zone) then
    local ok, v = pcall(N.zone, key)
    if ok and type(v) == "string" and v ~= "" then return v end
  end
  return zoneName(key, env)
end
Win.crumbName = crumbName

local function paintCrumb(env)
  local z = zoneRec(st.zone, env)
  local cont = nil
  if z and z.map then
    local _, parent = mapName(z.map, env)
    if parent then cont = mapName(parent, env) end
  end
  local shownName, backKey = nil, nil
  local art = Win.artShown()
  local ins = isTable(st.instance) and st.instance or nil
  if art then
    -- inside an art dungeon: its name, and "back to" the zone shown before it (none known: the plain crumb, whose
    -- zone is the dungeon's own and opens the picker)
    if ins and ins.art == art.art and ins.back and ins.back ~= st.zone and zoneRec(ins.back, env) then
      shownName, backKey = art.name or ins.name, ins.back
    end
  elseif w.map and not onZoneMap(env) then
    local okC, id = pcall(w.map.Current, w.map)
    if okC and id then shownName = mapName(id, env) end
    -- the dungeon's map (MAPWIN): the dungeon's own name
    if ins and not ins.art and okC and id == st:instanceMap() and type(ins.name) == "string" then shownName = ins.name end
  end
  -- "Game's map" only while the function behind it exists (WAYBACK's; MAPWIN)
  call(w.gameB, Win.hasGameMap() and "Show" or "Hide")
  if shownName then
    call(w.contFs, "SetText", shownName)
    call(w.zoneFs, "SetText", "back to " .. crumbName(backKey or st.zone, env))
    call(w.range, "SetText", "")
    call(w.dot, "Hide")
  else
    call(w.contFs, "SetText", cont or "Azeroth")
    call(w.zoneFs, "SetText", st.zone and crumbName(st.zone, env) or "No zone")
    local M = NS.Model
    local okR, lo, hi = pcall(M.levelRange, st.zone, env.side)
    local rt = (okR and lo and hi) and ((lo == hi) and ("level " .. lo) or ("levels " .. lo .. " to " .. hi)) or ""
    -- an instance not confirmed live on Forever says so on the level line (a raid among them says raid)
    if M.unconfirmed and M.unconfirmed(z) then
      local word = z.kind == "raid" and "unconfirmed raid" or "unconfirmed"
      rt = rt ~= "" and (rt .. ", " .. word) or word
    end
    call(w.range, "SetText", rt)
    call(w.dot, "SetShown", rt ~= "")
  end
  Win.view.crumb = { cont = shownName or cont, zone = st.zone and crumbName(st.zone, env) or nil, back = backKey,
    art = art and art.art or nil }
end

local function zoneGroups(env)
  if Win.zoneCache and Win.zoneCache.side == env.side then return Win.zoneCache.list end
  local M = NS.Model
  local ok, zs = pcall(M.zoneList, env, { counts = false, ranges = false })
  local by, groups = {}, {}
  for _, z in ipairs(ok and isTable(zs) and zs or {}) do
    local g = z.group or "Other"
    if not by[g] then by[g] = {}; groups[#groups + 1] = g end
    by[g][#by[g] + 1] = z
  end
  local rank = { Dungeons = 2, Raids = 3, ["Unconfirmed dungeons"] = 4, Battlegrounds = 5, Classes = 6, Professions = 7,
    Seasonal = 8, Other = 9 }
  table.sort(groups, function(a, b)
    local ra, rb = rank[a] or 1, rank[b] or 1
    if ra ~= rb then return ra < rb end
    return a < b
  end)
  local list = {}
  for _, g in ipairs(groups) do
    table.sort(by[g], function(a, b) return tostring(a.name) < tostring(b.name) end)
    list[#list + 1] = { head = true, text = g }
    for _, z in ipairs(by[g]) do list[#list + 1] = { key = z.key, text = z.name } end
  end
  Win.zoneCache = { side = env.side, list = list }
  return list
end

-- The catcher under the popups is shown while one of them is (the zone picker, the Marks menu, the key, a view's)
local function syncCatcher()
  if not w then return end
  local popup = (st.picker or Win.marksMenuShown() or Win.popupShown()) and true or false
  call(w.catcher, popup and "Show" or "Hide")
  -- while a popup is open the wheel never zooms the map behind it (review W6)
  if w.map and isFn(w.map.HoldWheel) then pcall(w.map.HoldWheel, w.map, popup) end
end

-- The zone picker: each line a box of its own, laid out explicitly: its top, its left and right edges and its height
-- (review WN1: a line anchored TOPLEFT and RIGHT took the picker's middle as its own and every name was drawn on one
-- line there). A line's click area is its text's box (Skin.link), so lines never overlap.
-- A popup (the zone list, the Marks menu) is made a CHILD of the full-screen catcher under it. Seen in game
-- 2026-11-21 (/candle view with the mouse on a name): as a child of the window with a strata of its own, the list
-- was shown, mouse-enabled and above the catcher (FULLSCREEN_DIALOG against DIALOG level 1), and the catcher still
-- had the mouse; as DIALOG level 5 no click reached a name either. Parent and child in one strata is the ordinary
-- case every client handles. The window's scale is carried over, since the popup leaves the window's family.
function Win.adoptPopup(fr, catcher, win)
  if not (isTable(fr) and isTable(catcher)) then return false end
  call(fr, "SetParent", catcher)
  call(fr, "SetFrameStrata", select(2, Win.strataNow()))   -- the catcher's (S01a; review MF2)
  local okL, lv = call(catcher, "GetFrameLevel")
  call(fr, "SetFrameLevel", (okL and type(lv) == "number" and lv or 1) + 4)
  local okA, a = call(win, "GetEffectiveScale")
  local okB, b = call(catcher, "GetEffectiveScale")
  if okA and okB and type(a) == "number" and type(b) == "number" and b > 0 and a > 0 then call(fr, "SetScale", a / b) end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- ONE popup at a time (wave C's contract, RULES.md): NS.Window.popup(frame [, onClose]) makes frame a child of the
-- full-screen catcher (adoptPopup), closes any other popup first (calling its onClose), shows the catcher and the
-- frame; a click outside (the catcher) or Escape (the window's Escape frame) closes it and calls onClose(why). The
-- zone list, the Marks menu and the key are popups of this kind. A frame's own rows are its maker's: each with its
-- own box, a level above the popup's and a highlight (RULES.md).
---------------------------------------------------------------------------------------------------------------

-- The contract as fixed by review S5 / S6 (2026-11-21):
--   Win.popup(frame [, onClose [, kind]]) -> true | true, "queued" | false, why
--     false while the window is not shown ("the window is not shown": the catcher would be left over the game) or
--     without the window or a frame. The same frame again: it stays open, the new onClose replaces the old one and
--     the old one is called once ("replaced"). Another popup open: closed first (its onClose "another popup").
--     Asked while an onClose is running (a popup opened from inside a closing): queued, opened once the closing is
--     done; queued and then refused (the window closed meanwhile): its onClose is called ("window hidden").
--   Win.popupClose([frame] [, why]) -> true when it closed one. With a frame: only when that frame is the popup open
--     now (a caller closing "its" popup never closes another's). Without: the popup open now, as before.
--   onClose(why) is called exactly once per popup shown, whatever closes it: a click outside ("outside"), Escape
--   ("escape"), another popup, a change of view ("another view"), the window closing ("window hidden"), popupClose
--   ("asked" or the why given), the frame hidden by its owner ("hidden by its owner": its OnHide is hooked with
--   HookScript, so the catcher goes with it; a frame hidden only with its parent, the interface hidden, is not closed).
local popupCur = nil                     -- { frame, onClose, kind }
local closing, popupQueue = 0, {}        -- onClose calls running; popups asked for meanwhile
local hookedPopups = setmetatable({}, { __mode = "k" })
Win.popupLog = { opened = 0, closed = 0, outside = 0, escape = 0, refused = 0, queued = 0, owner = 0, last = "none yet" }

function Win.popupShown()
  return popupCur and popupCur.frame or nil, popupCur and popupCur.kind or nil
end

local flushPopups
-- an onClose, run once; a popup asked for from inside it waits for the end of the outermost closing
local function runClose(fn, why)
  if not isFn(fn) then return end
  closing = closing + 1
  local ok, err = pcall(fn, why)
  closing = closing - 1
  if not ok and isFn(NS.caught) then NS.caught("a popup's close", err) end
  if closing == 0 and #popupQueue > 0 then flushPopups() end
end

function Win.popupClose(a, b)
  local frame, why = nil, a
  if isTable(a) then frame, why = a, b end
  local c = popupCur
  if not c then return false end
  if frame and c.frame ~= frame then return false end
  popupCur = nil
  call(c.frame, "Hide")
  Win.popupLog.closed = Win.popupLog.closed + 1
  Win.popupLog.last = tostring(c.kind) .. " closed (" .. tostring(why or "asked") .. ")"
  runClose(c.onClose, why or "asked")
  syncCatcher()
  return true
end

-- a frame hidden by its owner without popupClose: closed as a popup (its onClose once, the catcher hidden)
local function hookPopup(frame)
  if hookedPopups[frame] or not isFn(frame.HookScript) then return end
  local ok = pcall(frame.HookScript, frame, "OnHide", function(me)
    if not (popupCur and popupCur.frame == me) then return end
    local okS, still = call(me, "IsShown")
    if okS and still == true then return end            -- hidden with its parent only (the interface hidden)
    Win.popupLog.owner = Win.popupLog.owner + 1
    Win.popupClose(me, "hidden by its owner")
  end)
  if ok then hookedPopups[frame] = true end
end

function flushPopups()
  local q = popupQueue
  popupQueue = {}
  for _, p in ipairs(q) do
    local ok = Win.popup(p.frame, p.onClose, p.kind)
    if not ok then runClose(p.onClose, "window hidden") end
  end
end

function Win.popup(frame, onClose, kind)
  if not (w and isTable(frame) and isTable(w.catcher)) then return false, "no window" end
  if not shown() then
    Win.popupLog.refused = Win.popupLog.refused + 1
    return false, "the window is not shown"
  end
  kind = kind or "view"
  if closing > 0 then
    Win.popupLog.queued = Win.popupLog.queued + 1
    popupQueue[#popupQueue + 1] = { frame = frame, onClose = onClose, kind = kind }
    return true, "queued"
  end
  if popupCur and popupCur.frame == frame then
    local old = popupCur.onClose
    popupCur.onClose, popupCur.kind = onClose, kind
    call(frame, "Show")
    syncCatcher()
    if old ~= onClose then runClose(old, "replaced") end
    return true
  end
  local guard = 0
  while popupCur and guard < 8 do guard = guard + 1; Win.popupClose("another popup") end
  if not shown() then                              -- an onClose closed the window
    Win.popupLog.refused = Win.popupLog.refused + 1
    return false, "the window is not shown"
  end
  hookPopup(frame)
  if kind ~= "picker" and st.picker then st:closePicker() end     -- the zone list is state-driven
  if kind ~= "marks" and Win.marksMenuShown() then Win.marksMenu(false) end
  Win.adoptPopup(frame, w.catcher, w.frame)
  popupCur = { frame = frame, onClose = onClose, kind = kind }
  Win.popupLog.opened = Win.popupLog.opened + 1
  Win.popupLog.last = kind .. " open"
  call(frame, "Show")
  syncCatcher()
  return true
end

-- A shared objective or entrance uses the same chooser. A popup is never an entry in the history.
local function mapChoice(slot, kind, title, choices, open)
  if not isFn(CreateFrame) then return end
  local K, C = Skin(), Skin().C
  local menu = w[slot]
  local cap, line = 10, 28
  if not menu then
    local ok, f = pcall(CreateFrame, "Frame", nil, w.catcher)
    if not ok or not f then return end
    menu = { frame = f, rows = {} }
    w[slot] = menu
    call(f, "Hide")
    call(f, "SetClampedToScreen", true)
    call(f, "SetPoint", "CENTER", w.map.frame, "CENTER", 0, 0)
    call(K.rect(f, C.hubPanel), "SetAllPoints", f)
    K.edge(f, C.hubLine)
    menu.title = K.text(f, "line", C.hubGold)
    call(menu.title, "SetPoint", "TOPLEFT", f, "TOPLEFT", 14, -10)
    local rule = K.rect(f, C.hubLine)
    call(rule, "SetPoint", "TOPLEFT", f, "TOPLEFT", 10, -30)
    call(rule, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -10, -30)
    call(rule, "SetHeight", 1)

    function menu:paint()
      local count, offset = #self.choices, self.offset
      local label = title
      if count > cap then label = label .. ("  (%d–%d of %d, scroll)"):format(offset + 1, offset + cap, count) end
      call(self.title, "SetText", label)
      for i, row in ipairs(self.rows) do
        local choice = self.choices[i + offset]
        row.id, row.name = choice and choice.id, choice and choice.name
        call(row.text, "SetText", row.name or "")
        call(row.b, row.id and "Show" or "Hide")
      end
    end
    call(f, "EnableMouseWheel", true)
    call(f, "SetScript", "OnMouseWheel", function(_, delta)
      untip()
      menu.offset = max(0, min(#menu.choices - cap, menu.offset - delta))
      menu:paint()
    end)
  end
  local f = menu.frame
  menu.choices, menu.offset = choices, 0
  call(f, "SetSize", 380, 38 + min(cap, #choices) * line)
  for i = #menu.rows + 1, min(cap, #choices) do
    local ok, b = pcall(CreateFrame, "Button", nil, f)
    if not ok or not b then return end
    local row = { b = b, text = K.text(b, "line", C.hubText) }
    menu.rows[i] = row
    call(b, "EnableMouse", true)
    call(b, "SetPoint", "TOPLEFT", f, "TOPLEFT", 4, -32 - (i - 1) * line)
    call(b, "SetSize", 372, line)
    call(row.text, "SetPoint", "LEFT", b, "LEFT", 10, 0)
    call(row.text, "SetPoint", "RIGHT", b, "RIGHT", -10, 0)
    call(K.rect(b, C.hubGold, "HIGHLIGHT", nil, 0.12), "SetAllPoints", b)
    call(b, "SetScript", "OnEnter", function() tip(b, { { text = row.name } }) end)
    call(b, "SetScript", "OnLeave", untip)
    call(b, "SetScript", "OnClick", function()
      if row.id and Win.popupClose(f) then open(row.id) end
    end)
  end
  menu:paint()
  if Win.popup(f, untip, kind) then
    local ok, level = call(f, "GetFrameLevel")
    if ok and type(level) == "number" then
      for _, row in ipairs(menu.rows) do call(row.b, "SetFrameLevel", level + 1) end
    end
  end
end

-- Share the card title's action (State:openQuest with no zone change).
function Win.openObjective(spot)
  local ids = {}
  for id in pairs(Win.spotMatches(spot)) do ids[#ids + 1] = id end
  if #ids == 0 then return end
  untip()
  if #ids == 1 then return Win.open(ids[1]) end
  table.sort(ids)
  local choices, env = {}, Win.env()
  for i, id in ipairs(ids) do choices[i] = { id = id, name = NS.Model.taggedName(id, env) } end
  mapChoice("objectiveMenu", "objective", "Choose a quest", choices, Win.open)
end

local function dungeonPage(key) NS.Hub.go("dungeon", key) end
function Win.openEntrance(map, fx, fy)
  local P = NS.People
  if not (isTable(P) and isFn(P.doorsAt) and isTable(NS.Hub) and isFn(NS.Hub.go)) or modifiedClick() then return end
  local doors = P.doorsAt(map.mapID, map:toView(fx, fy))
  if not doors then return end
  untip()
  if #doors == 1 then
    dungeonPage(doors[1].id)
    return "opened " .. doors[1].name
  end
  mapChoice("entranceMenu", "entrance", "Choose a dungeon or raid", doors, dungeonPage)
  return "shared entrance"
end

-- the key of the marks (the "?" chip). show: true / false / nil (the other way) -> shown
function Win.keyPopup(show)
  if not (w and w.key) then return nil end
  local cur = Win.popupShown()
  if show == nil then show = cur ~= w.key end
  if show then
    Win.popup(w.key, function() Skin().setOn(w.keyB, false) end, "key")
    Skin().setOn(w.keyB, true)
  elseif cur == w.key then
    Win.popupClose("closed")
  end
  local now = Win.popupShown() == w.key
  Win.view.keyShown = now
  return now
end

-- The zone list (wave C SHELL): a filter box, jump links, done / total per zone (NS.Counts.zone)
Win.PICK_JUMPS = { { text = "Zones", group = false }, { text = "Dungeons", group = "Dungeons" },
  { text = "Raids", group = "Raids" }, { text = "Unconfirmed", group = "Unconfirmed dungeons" },
  { text = "Battlegrounds", group = "Battlegrounds" } }

-- the filter box: Escape clears it, then (empty) closes the list; Enter picks the first zone listed.
-- Typing (P2-044): the list is narrowed Win.PICK_WAIT after the last key, by what the box holds then (it was
-- narrowed and the window painted inside every key press); Enter and Escape do it at once. The text in the box is
-- the player's: a paint writes it only when the list opens, or when the box neither has the keyboard nor a key
-- still waiting.
Win.PICK_WAIT = 0.1
function Win.pickFindBox(pick)
  local K, C = Skin(), Skin().C
  local o = { waiting = false }
  local tok = 0
  local sb = CreateFrame("EditBox", nil, pick)
  o.box = sb
  call(sb, "SetAutoFocus", false)
  call(sb, "SetMaxLetters", 40)
  call(sb, "SetTextInsets", 8, 8, 0, 0)
  call(sb, "SetHeight", 22)
  call(sb, "SetPoint", "TOPLEFT", pick, "TOPLEFT", 8, -8)
  call(sb, "SetPoint", "TOPRIGHT", pick, "TOPRIGHT", -8, -8)
  K.font(sb, "input")
  call(sb, "SetTextColor", C.text[1], C.text[2], C.text[3], 1)
  call(K.rect(sb, C.input, "BACKGROUND"), "SetAllPoints", sb)
  K.edge(sb, C.inputEdge)
  local okL, lv = call(pick, "GetFrameLevel")
  if okL and type(lv) == "number" then call(sb, "SetFrameLevel", lv + 3) end
  o.hint = K.text(sb, "input", C.faint, "ARTWORK")
  call(o.hint, "SetText", "Type to narrow the list")
  call(o.hint, "SetPoint", "LEFT", sb, "LEFT", 8, 0)
  -- the list narrowed by what the box holds now; a wait still running is over
  local function narrow()
    tok = tok + 1
    o.waiting = false
    if not st.picker then return end
    local ok, t = call(sb, "GetText")
    if st:setPickFind(ok and type(t) == "string" and t or "") then
      Win.pickLog.narrowed = (Win.pickLog.narrowed or 0) + 1
    end
  end
  o.flush = narrow
  if isFn(sb.SetScript) then
    sb:SetScript("OnTextChanged", function(me, user)
      local ok, t = call(me, "GetText")
      t = ok and type(t) == "string" and t or ""
      call(o.hint, "SetShown", t == "")
      if user == false then return end
      tok = tok + 1
      local my = tok
      o.waiting = true
      if not (isFn(NS.after) and NS.after(Win.PICK_WAIT, function() if my == tok then narrow() end end)) then narrow() end
    end)
    sb:SetScript("OnEscapePressed", function(me)
      local ok, t = call(me, "GetText")
      if ok and type(t) == "string" and t ~= "" then
        tok = tok + 1
        o.waiting = false
        call(me, "SetText", "")
        call(o.hint, "Show")
        st:setPickFind("")
        Win.pickLog.escClear = (Win.pickLog.escClear or 0) + 1
      else
        call(me, "ClearFocus")
        Win.pickLog.escClose = (Win.pickLog.escClose or 0) + 1
        st:closePicker()
      end
    end)
    -- Enter with nothing typed does nothing but give the keyboard back (review S4: it picked the list's first zone)
    sb:SetScript("OnEnterPressed", function(me)
      call(me, "ClearFocus")
      narrow()                             -- the zone picked is the first of what is typed NOW
      local ok, t = call(me, "GetText")
      if not (ok and type(t) == "string" and NS.State.trim(t) ~= "") then Win.pickLog.enterEmpty = (Win.pickLog.enterEmpty or 0) + 1 return end
      local first = Win.pickFirstZone()
      if first then w.mapZone = false; st:setZone(first, "pick") end
    end)
    -- the box takes the keyboard only when clicked (review S4: focused on open, the movement keys and the map key
    -- typed into it)
    sb:SetScript("OnMouseDown", function(me) call(me, "SetFocus") end)
  end
  function o.sync(opening)
    if not opening then
      -- the text being typed is the player's (P2-044): no paint writes it
      local okF, has = call(sb, "HasFocus")
      if o.waiting or (okF and has == true) then return end
    end
    tok = tok + 1
    o.waiting = false
    local ok, cur = call(sb, "GetText")
    if ok and NS.State.trim(cur) ~= st.pickFind then call(sb, "SetText", st.pickFind) end
    call(o.hint, "SetShown", st.pickFind == "")
  end
  return o
end

-- folded for matching (LANG's NS.Names.fold when there, else lower case)
local function fold(s)
  s = tostring(s or "")
  local N = NS.Names
  if isTable(N) and isFn(N.fold) then
    local ok, v = pcall(N.fold, s)
    if ok and type(v) == "string" then return v end
  end
  return s:lower()
end

-- the zone list narrowed by the filter box: headings kept only above a zone that matches
local function pickList(env)
  local list = zoneGroups(env)
  if st.pickFind == "" then return list end
  local want = fold(st.pickFind)
  local out, head = {}, nil
  for _, e in ipairs(list) do
    if e.head then head = e
    elseif fold(e.text):find(want, 1, true) then
      if head then out[#out + 1] = head; head = nil end
      out[#out + 1] = e
    end
  end
  return out
end
Win.pickList = function() return pickList(Win.env()) end

function Win.pickFirstZone()
  for _, e in ipairs(pickList(Win.env())) do if not e.head and e.key then return e.key end end
  return nil
end

-- a jump link: the list scrolled so that heading is its first line (group false: the top)
function Win.pickJump(group)
  Win.pickLog.jumps = (Win.pickLog.jumps or 0) + 1
  if not group then st:setPickOff(0) return true end
  for i, e in ipairs(pickList(Win.env())) do
    if e.head and e.text == group then st:setPickOff((i - 1) * Win.SIZE.pickLine) return true end
  end
  return false
end

-- done / total for a zone's line, from NS.Counts.zone (nil while counting, or without Counts)
local function zoneCountText(key)
  local Cn = NS.Counts
  if not (isTable(Cn) and isFn(Cn.zone) and key) then return nil end
  local ok, c = pcall(Cn.zone, key)
  if ok and isTable(c) and type(c.text) == "string" and (tonumber(c.total) or 0) > 0 then return c.text end
  return nil
end

Win.PICK_PAD = 6
Win.pickLog = { opened = 0, lines = 0, catcher = 0, last = false, was = false }
local function paintPicker(env)
  local p = w.picker
  if st.picker and not Win.pickLog.was then Win.pickLog.opened = Win.pickLog.opened + 1 end
  local opening = st.picker and not Win.pickLog.was
  Win.pickLog.was = st.picker and true or false
  if not st.picker then
    Win.popupClose(p, "closed")          -- closed by the state (its onClose finds it closed already)
    call(p, "Hide"); syncCatcher() return
  end
  if Win.popupShown() ~= p then Win.popup(p, function() st:closePicker() end, "picker") end
  call(p, "Show")
  syncCatcher()
  if w.pickFind then
    w.pickFind.sync(opening)   -- not focused on open (review S4): a click in the box gives it the keyboard
    if opening then Win.pickLog.focus = "not taken on open" end
  end
  local list = pickList(env)
  local Z = Win.SIZE
  local lineH, H, pad, y0 = Z.pickLine, Z.pickH, Win.PICK_PAD, Z.pickTop
  -- the jump links: only to a heading the list (as narrowed) has
  local heads = {}
  for _, e in ipairs(list) do if e.head then heads[e.text] = true end end
  local jumpShown = {}
  -- a group with no zone at all (Unconfirmed since 2026-12-13) has no link: not drawn, the next one takes its place;
  -- one the typed filter emptied stays, greyed
  local all, prevJ, drawnJ = {}, nil, {}
  for _, e in ipairs(zoneGroups(env)) do if e.head then all[e.text] = true end end
  Win.view.pickJumpLinks = drawnJ          -- the links drawn, greyed or not (tests)
  for _, j in ipairs(w.jumps or {}) do
    local has = j.group == false or all[j.group] == true
    call(j.b, has and "Show" or "Hide")
    if has then
      drawnJ[#drawnJ + 1] = j.text
      call(j.fs, "ClearAllPoints")
      if prevJ then call(j.fs, "SetPoint", "LEFT", prevJ, "RIGHT", 16, 0)
      else call(j.fs, "SetPoint", "TOPLEFT", p, "TOPLEFT", 12, -36) end
      prevJ = j.fs
    end
  end
  for _, j in ipairs(w.jumps or {}) do
    local on = (j.group == false and #list > 0) or (j.group and heads[j.group] == true) or false
    call(j.b, "EnableMouse", on)
    Skin().ink(j.fs, on and Skin().C.gold or Skin().C.faint)
    if on then jumpShown[#jumpShown + 1] = j.text end
  end
  local maxOff = max(0, #list * lineH + pad - (H - y0))
  if st.pickOff > maxOff then st.pickOff = maxOff end
  local first = max(1, math.ceil(st.pickOff / lineH) + 1)   -- the first line whose top is inside
  local n = 0
  local drawn = {}
  for i = first, #list do
    local top = y0 + (i - 1) * lineH - st.pickOff
    if top + lineH - 4 > H then break end         -- only whole lines: the picker cuts nothing
    local e = list[i]
    n = n + 1
    local r = w.pickPool[n]
    if not r then
      r = {}
      r.b, r.fs = Skin().link(p, "line", Skin().C.text, function()
        Win.pickLog.lines = Win.pickLog.lines + 1
        Win.pickLog.last = tostring(r.key)
        if r.key then
          w.mapZone = false             -- the map comes back to the zone even when it is the one shown (review WN5)
          st:setZone(r.key, "pick")
        end
      end)
      call(r.fs, "SetJustifyV", "MIDDLE")
      call(r.fs, "SetWordWrap", false)
      -- done / total at the line's right end (review V7); the name ends at its left
      r.count = Skin().text(r.b, "small", Skin().C.dim)
      call(r.count, "SetJustifyH", "RIGHT")
      -- Seen in game 2026-11-20/21: the names drew, but no click on one did anything and the list stayed open. So a
      -- line no longer relies on the kit's "a button the size of its own text": it gets clicks of either button, a
      -- level of its own above the list's frame, and a highlight the game shows by itself under the mouse (the proof
      -- that the mouse reaches it). Its box is set from the list in the layout below.
      if isFn(r.b.RegisterForClicks) then pcall(r.b.RegisterForClicks, r.b, "AnyUp") end
      local okH, hl = pcall(r.b.CreateTexture, r.b, nil, "HIGHLIGHT")
      if okH and isTable(hl) then
        call(hl, "SetAllPoints", r.b)
        call(hl, "SetColorTexture", 1, 0.82, 0.3, 0.14)
        r.hl = hl
      end
      w.pickPool[n] = r
    end
    r.key = (not e.head) and e.key or nil
    local x = e.head and 10 or 22
    local ct = (not e.head) and zoneCountText(e.key) or nil
    call(r.count, "ClearAllPoints")
    call(r.count, "SetPoint", "TOPRIGHT", p, "TOPRIGHT", -12, -top)
    call(r.count, "SetHeight", lineH - 4)
    call(r.count, "SetText", ct or "")
    call(r.count, "SetShown", ct ~= nil)
    call(r.fs, "ClearAllPoints")
    call(r.fs, "SetPoint", "TOPLEFT", p, "TOPLEFT", x, -top)
    if ct then call(r.fs, "SetPoint", "TOPRIGHT", r.count, "TOPLEFT", -8, 0)   -- the name ends at the count's left
    else call(r.fs, "SetPoint", "TOPRIGHT", p, "TOPRIGHT", -10, -top) end
    call(r.fs, "SetHeight", lineH - 4)
    -- the line's own box, from the list's edges (not from its text): the whole row takes the mouse
    call(r.b, "ClearAllPoints")
    call(r.b, "SetPoint", "TOPLEFT", p, "TOPLEFT", 4, -top + 2)
    call(r.b, "SetPoint", "TOPRIGHT", p, "TOPRIGHT", -4, -top + 2)
    call(r.b, "SetHeight", lineH)
    local okL, lv = pcall(p.GetFrameLevel, p)
    if okL and type(lv) == "number" then call(r.b, "SetFrameLevel", lv + 2) end
    call(r.fs, "SetText", e.head and tostring(e.text):upper() or e.text)
    local c = e.head and Skin().C.dim or (e.key == st.zone and Skin().C.gold or Skin().C.text)
    call(r.fs, "SetTextColor", c[1], c[2], c[3], 1)
    call(r.b, "Show"); call(r.fs, "Show")
    call(r.b, "EnableMouse", not e.head)
    drawn[#drawn + 1] = { text = e.text, key = r.key, head = e.head == true, top = top, x = x, h = lineH - 4, count = ct }
  end
  for i = n + 1, #w.pickPool do call(w.pickPool[i].b, "Hide"); call(w.pickPool[i].fs, "Hide") end
  if n == 0 and #list == 0 then
    -- nothing matches the filter: one dim line says so (the first line's frame, no click)
    local r = w.pickPool[1]
    if r then
      call(r.count, "Hide")
      call(r.fs, "ClearAllPoints")
      call(r.fs, "SetPoint", "TOPLEFT", p, "TOPLEFT", 12, -y0)
      call(r.fs, "SetPoint", "TOPRIGHT", p, "TOPRIGHT", -10, -y0)
      call(r.fs, "SetText", "No zone called \"" .. st.pickFind .. "\"")
      Skin().ink(r.fs, Skin().C.dim)
      r.key = nil
      call(r.b, "EnableMouse", false)
      call(r.b, "Show"); call(r.fs, "Show")
    end
  end
  Win.view.picker = #list
  Win.view.pickLines = drawn
  Win.view.pickJumps = jumpShown
  Win.view.pickFind = st.pickFind
end

-- The status line (review U5): the log count out of its cap, the character, whether the data is whole, the body.
-- The data: KoboldDB's own stamp through NS.DB (DB.source, DB.meta.built; meta.whole when the data addon gives it).
function Win.dataLine()
  local d = NS.DB
  if not isTable(d) then return nil end
  if d.source == "none" then return "no data addon" end
  if d.source == "KoboldDB only" then return "quest data missing (KoboldDB_Quests)" end
  local m = isTable(d.meta) and d.meta or nil
  if m and m.whole == false then return "data not whole" .. (type(m.built) == "string" and (" (" .. m.built .. ")") or "") end
  if m and type(m.built) == "string" and m.built ~= "" then return "data of " .. m.built end
  return nil
end

local function statusText(env)
  local R = NS.Rules
  local race = isTable(R) and isTable(R.RACES) and R.RACES[env.raceIndex or env.race or -1] or nil
  local class = isTable(R) and isTable(R.CLASSES) and R.CLASSES[env.classIndex or env.class or -1] or nil
  local who = tostring(env.name or "You")
  local parts = {}
  if type(env.level) == "number" then parts[#parts + 1] = "level " .. env.level end
  if race and race.name then parts[#parts + 1] = race.name end
  if class and class.name then parts[#parts + 1] = class.name end
  local SEP3 = "   \194\183   "
  local out = {}
  local okL, logText = pcall(NS.Panel.logCount, env)
  if okL and type(logText) == "string" then out[#out + 1] = logText end
  out[#out + 1] = who .. (#parts > 0 and (", " .. table.concat(parts, " ")) or "")
  local okD, data = pcall(Win.dataLine)
  if okD and type(data) == "string" then out[#out + 1] = data end
  local body = isTable(Win.view.corpse) and Win.view.corpse.line or nil   -- MARKS2: where the body is, when not shown
  if body then out[#out + 1] = body end
  Win.view.statusParts = { log = okL and logText or nil, data = okD and data or nil, body = body }
  return table.concat(out, SEP3)
end

---------------------------------------------------------------------------------------------------------------
-- The character's own marker on the map ("you are here", as the game's world map shows it). A position marker,
-- never guidance: it points the way the character faces, never at a quest, an objective or a pin.
---------------------------------------------------------------------------------------------------------------

Win.YOU_SIZE = 24
Win.YOU_EVERY = 0.1          -- at most 10 placings a second while the window is shown

-- Where the character is on a map: C_Map.GetPlayerMapPosition(map, "player") (PLAN.md records it; Collect.lua reads
-- it in game), an object with GetXY() or x / y. -> x, y in 0..1, or nil (another continent, an instance, no call)
function Win.playerOn(mapID)
  if type(mapID) ~= "number" then return nil end
  local CM = rawget(_G, "C_Map")
  if not isTable(CM) or not isFn(CM.GetPlayerMapPosition) then Skin().parts.position = "none (no C_Map.GetPlayerMapPosition)" return nil end
  local ok, pos = pcall(CM.GetPlayerMapPosition, mapID, "player")
  if not ok or not isTable(pos) then return nil end
  local x, y
  if isFn(pos.GetXY) then
    local okXY, a, b = pcall(pos.GetXY, pos)
    if okXY then x, y = a, b end
  end
  x, y = tonumber(x) or tonumber(pos.x), tonumber(y) or tonumber(pos.y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return nil end
  Skin().parts.position = "C_Map.GetPlayerMapPosition"
  return x, y
end

-- The way the character faces: GetPlayerFacing() (radians, 0 = north, counter-clockwise), NOT recorded in PLAN.md:
-- probed; nil (missing, an error, an instance) = drawn upright.
function Win.playerFacing()
  local fn = rawget(_G, "GetPlayerFacing")
  if not isFn(fn) then Skin().parts.facing = "none (no GetPlayerFacing)" return nil end
  local ok, v = pcall(fn)
  if ok and type(v) == "number" then Skin().parts.facing = "GetPlayerFacing" return v end
  Skin().parts.facing = "GetPlayerFacing gave no number"
  return nil
end

-- Puts the marker where the character stands on the map shown; only its anchor and rotation change.
Win.youPlaced = 0
function Win.placeYou()
  if not w or not w.you then return end
  local you = w.you
  local isShown = w.frame:IsShown() == true
  local okC, mapID = false, nil
  if isShown and w.map then okC, mapID = pcall(w.map.Current, w.map) end
  local x, y = nil, nil
  if okC then x, y = Win.playerOn(mapID) end
  local cw, ch = canvasSize()
  if not x or cw <= 0 or ch <= 0 then
    call(you.frame, "Hide")
    Win.view.you = { shown = false, map = mapID }
    return
  end
  if not you.how then you:Set(Win.YOU_SIZE) end
  local facing = you:Face(Win.playerFacing())
  call(you.frame, "ClearAllPoints")
  call(you.frame, "SetPoint", "CENTER", w.marks, "TOPLEFT", x * cw, -y * ch)
  call(you.frame, "Show")
  Win.youPlaced = Win.youPlaced + 1
  Win.view.you = { shown = true, map = mapID, x = x, y = y, px = x * cw, py = y * ch, facing = facing, how = you.how }
end

-- The ticking: an OnUpdate on a frame of ours, gated to Win.YOU_EVERY, set while the window is shown only (and set
-- again by the window's OnShow: the interface hidden and shown again, review R11).
-- Only under the zone view: another view covers the map, so nothing there to place (review S9); Win.view.ticking
Win.youTicks = 0
-- The same driver carries the fade while the character moves (Win.fadeTicking, below): its OnUpdate is set while
-- either wants it and taken off when neither does (the window's OnHide stops both).
local driverSync
function Win.youTicking(on)
  if not w then return end
  on = on == true and Win.zoneShown()
  if not on and w.nearOn then w.nearOn = false driverSync() end    -- the neighbours' job waits for the next paint
  if w.youOn == on then return end
  w.youOn = on
  Win.view.ticking = on
  driverSync()
end

-- The neighbouring zones' job (Win.nearStart / Win.nearStep): one neighbour a frame on the same driver; when the last
-- is done the marks are placed again (nothing else of the window). Without a driver frame: done at once.
Win.nearLog = { steps = 0, repaints = 0 }
function Win.nearStart()
  if not w then return end
  if w.nearOn then return end
  w.nearOn = true
  driverSync()
  if w.driverOn ~= true then                 -- no driver could be made: every step now
    w.nearOn = false
    local job = nearKeep.job
    if job and not job.done then pcall(job.run) end
  end
end
function Win.nearStep()
  local job = nearKeep.job
  if not (w and w.nearOn and job and not job.done) then
    if w and w.nearOn then w.nearOn = false driverSync() end
    return false
  end
  Win.nearLog.steps = Win.nearLog.steps + 1
  local ok, more = pcall(job.step)
  if ok and more then return true end
  if not ok then job.done, job.err = true, tostring(more) end
  w.nearOn = false
  driverSync()
  if shown() then
    Win.nearLog.repaints = Win.nearLog.repaints + 1
    w.placedKey = false
    paintMarkers(Win.env())
    Win.syncCardMarks()
    paintHover()
  end
  return false
end
function driverSync()
  if not w then return end
  local want = (w.youOn == true) or (w.fadeOn == true) or (w.nearOn == true)
  if not w.youDriver then
    if not want then return end
    local ok, d = pcall(CreateFrame, "Frame", nil, w.frame)
    if not ok or not isTable(d) then return end
    w.youDriver = d
  end
  local d = w.youDriver
  if not isFn(d.SetScript) then return end
  if want == (w.driverOn == true) then return end
  w.driverOn = want
  if want then
    local since = 0
    d:SetScript("OnUpdate", function(_, dt)
      dt = tonumber(dt) or 0
      since = since + dt
      local due = since >= Win.YOU_EVERY
      if due then since = 0 end
      if w.fadeOn then pcall(Win.fadeTick, dt, due) end
      if w.nearOn then pcall(Win.nearStep) end
      if not (due and w.youOn) then return end
      Win.youTicks = Win.youTicks + 1
      pcall(Win.placeYou)
      pcall(Win.placeCorpse)
      pcall(Win.placeCoords)
    end)
  else
    d:SetScript("OnUpdate", nil)
  end
end

---------------------------------------------------------------------------------------------------------------
-- The fade while the character moves (owner 2026-12-14; notes/window.md "The fade"). NOT seen in game.
-- While the window is shown and the character moves, the window eases to the set strength (State.fade, default 25 %
-- of full); stopped, it comes back. SetAlpha is called on our window's frame only (Win.frame()), never on a game
-- frame or on the popups' catcher. ASSUMED, to check in game: that the window's children (those with a strata of
-- their own and picture models too) follow its alpha; that the catcher and its popups, children of UIParent, do
-- not; that a faded frame takes clicks as before. At full at once while the player is using the window: the mouse
-- over it AND moved in the last State.fade.MOUSE_HOLD seconds or a button held (a resting cursor does not count;
-- the owner's ruling, review-fade MF1), a popup of ours open, a box of ours with the keyboard, or a drag / resize.
-- The alpha changes nothing else: no repaint, no Show / Hide, no EnableMouse.
-- "Moving", probed each tick, never asserted:
--   1. UnitOnTaxi("player") true (PLAN.md 2.3 lists it as assumed): moving.
--   2. GetUnitSpeed("player") a number (PLAN.md records that it answers, in a dungeon): > 0 = moving.
--   3. Else the character's position on the map shown (Win.playerOn, the "You x, y" reading) changing between
--      two readings Win.YOU_EVERY apart.
--   4. Else not known: the window stays at full, nothing said.
-- The mouse, probed (none in PLAN.md): IsMouseOver on the window, GetCursorPosition (no answer: over alone counts),
-- IsMouseButtonDown (no answer: no button held); the keyboard: GetCurrentKeyBoardFocus, else HasFocus on our two
-- boxes. The busy checks run only while the window is moving or not at full.
-- Win.fadeLog: { how = the reader used last, ticks, sets (SetAlpha calls), alpha, busy = why or false }
---------------------------------------------------------------------------------------------------------------
Win.fadeLog = { how = "none yet", ticks = 0, sets = 0, alpha = 1, busy = false }
local fadeSt = NS.State.fade.new()
local fadePos = nil          -- the fallback's last reading { x, y } | false (none)
local fadeMoved = nil        -- the fallback's answer between readings
local fadeIn = {}            -- the one table handed to State.fade.step each tick (no litter a frame)
-- the kept-bright marks (below): what the fade gave an ignore flag or an alpha, to give back
local lift = { on = false, ignored = {}, dimmed = {}, low = 1, alpha = 1, way = "none yet", lifts = 0, drops = 0 }

local function fadeSaved()
  local s = S()
  if isFn(NS.rdObj) then return NS.rdObj(s, "fade") end
  if not isTable(s.fade) then s.fade = {} end
  return s.fade
end
function Win.fadeSetting() return NS.State.fade.read(fadeSaved()) end      -- -> on, strength
-- on = bool | nil (unchanged), strength = 10..90 | nil (unchanged; out of range or not a number: kept), marks = keep the
-- marks bright | nil (unchanged) -> on, strength, marks
function Win.setFade(on, strength, marks)
  local t = fadeSaved()
  if on ~= nil then t.on = on == true end
  if marks ~= nil then t.marks = marks == true end
  local n = tonumber(strength)
  local F = NS.State.fade
  if n and n == n and n >= F.MIN and n <= F.MAX then t.strength = math.floor(n + 0.5) end
  Win.fadeTicking(shown())
  if w then                                  -- the kept-bright marks follow the switch and the strength now
    local _, n = Win.fadeSetting()
    lift.low = n / 100
    Win.fadeRelift()
  end
  return Win.fadeSetting()
end

-- -> true | false | nil (not known), and how it was read
function Win.fadeMoving(due)
  local tx = rawget(_G, "UnitOnTaxi")
  if isFn(tx) then
    local ok, v = pcall(tx, "player")
    if ok and v == true then return true, "UnitOnTaxi" end
  end
  local sp = rawget(_G, "GetUnitSpeed")
  if isFn(sp) then
    local ok, v = pcall(sp, "player")
    if ok and type(v) == "number" then return v > 0, "GetUnitSpeed" end
  end
  if due then
    local x, y
    if w and w.map then
      local okC, mapID = pcall(w.map.Current, w.map)
      if okC then x, y = Win.playerOn(mapID) end
    end
    if x then
      fadeMoved = isTable(fadePos) and (fadePos[1] ~= x or fadePos[2] ~= y) or nil
      if isTable(fadePos) then fadePos[1], fadePos[2] = x, y else fadePos = { x, y } end
    else
      fadePos, fadeMoved = false, nil
    end
  end
  if fadeMoved ~= nil then return fadeMoved, "the position" end
  return nil, "none"
end

local function under(fr, top)
  for _ = 1, 40 do
    if not isTable(fr) then return false end
    if fr == top then return true end
    local ok, p = call(fr, "GetParent")
    fr = ok and p or nil
  end
  return false
end

local function cursor()
  local fn = rawget(_G, "GetCursorPosition")
  if not isFn(fn) then return nil end
  local ok, x, y = pcall(fn)
  if ok and type(x) == "number" and type(y) == "number" then return x, y end
  return nil
end
local function buttonHeld()
  local fn = rawget(_G, "IsMouseButtonDown")
  if not isFn(fn) then return false end
  local ok, v = pcall(fn)
  return ok and v == true
end

-- why the window stays at full now (the player is using it), or false. dt: seconds since the last asking (the
-- mouse's "moved lately" is counted in it)
function Win.fadeBusy(dt)
  if not w then return "no window" end
  local okM, over = call(w.frame, "IsMouseOver")
  local cx, cy = cursor()
  local held = false
  if okM and over == true and cx then held = buttonHeld() end
  local mouse = NS.State.fade.mouseBusy(fadeSt, dt, cx, cy, okM and over == true, held)
  if w.held then return "dragged or resized" end
  if mouse then return "the mouse is in use over it" end
  local okC, cs = call(w.catcher, "IsShown")        -- shown while any popup of ours is (syncCatcher)
  if okC and cs == true then return "a popup is open" end
  local kf = rawget(_G, "GetCurrentKeyBoardFocus")
  if isFn(kf) then
    local okF, fr = pcall(kf)
    if okF and isTable(fr) and (under(fr, w.frame) or under(fr, w.catcher)) then return "a box of ours is typing" end
  end
  -- the boxes the window knows, for a client without that call (or a box it does not answer for)
  local HB = NS.HubBar
  local hb = isTable(HB) and isFn(HB.built) and HB.built() or nil
  local okH, has = call(isTable(hb) and hb.box or nil, "HasFocus")
  if okH and has == true then return "a box of ours is typing" end
  okH, has = call(isTable(w.find) and w.find.box or nil, "HasFocus")
  if okH and has == true then return "a box of ours is typing" end
  return false
end

-- Kept bright while see-through (owner in game, 2026-12-14: "keep a few elements on the map highlighted as well as
-- your character cursor ... a poe map style view"). While the window is faded, the marks' frame (w.marks: the
-- givers, the objective spots, the open quest's flags, the body and the character's arrow) and the map layers'
-- holders (people and places, the picked row's dots, ...) ignore the window's alpha (SetIgnoreParentAlpha, PROBED:
-- not in PLAN.md) and take their own: the arrow (in w.marks) at State.fade.YOU, the held quests' places and
-- hand-ins, the open quest's flags and the picked row's dots at HOT, every other mark and layer at MID, each eased
-- with the window (State.fade.lit). Everything else stays at the window's (the ground). A client without
-- SetIgnoreParentAlpha, or the switch off (settings.fade.marks = false): the even fade, the whole window alike.
-- Stuck-proof: every frame of ours given an ignore flag or an alpha here is recorded (lift.ignored, lift.dimmed with
-- the alpha to give back); the window back at full (a stop, the mouse, a popup, the closing, the switch, the setting
-- off) walks them all: ignore flag off, alpha back. Only our frames (w.marks, w.flags, the pool's marks, the layers'
-- holders); no EnableMouse, no Show / Hide, no repaint. A mark placed or reused while faded takes its class at once
-- (Win.fadeMark, called by the placing); one placed while not faded has nothing of ours on it.
Win.fadeLift = lift

-- -> false when this client cannot keep marks bright (no SetIgnoreParentAlpha on our frames), true when it can, nil
-- while the window is not built (not known yet)
function Win.fadeCanLift()
  if not (w and isTable(w.marks)) then return nil end
  return isFn(w.marks.SetIgnoreParentAlpha)
end
local function liftable()
  local _, _, marks = Win.fadeSetting()
  if not marks then lift.way = "even (the switch is off)" return false end
  if not (w and isTable(w.marks) and isFn(w.marks.SetIgnoreParentAlpha)) then
    lift.way = "even (the client lacks SetIgnoreParentAlpha)"
    return false
  end
  lift.way = "SetIgnoreParentAlpha"
  return true
end
local function ignoreParent(fr)
  if not isTable(fr) then return false end
  if lift.ignored[fr] then return true end
  if not isFn(fr.SetIgnoreParentAlpha) then return false end
  local ok = pcall(fr.SetIgnoreParentAlpha, fr, true)
  if ok then lift.ignored[fr] = true end
  return ok
end
-- fr at class cls (a strength), eased with the window; base: its own alpha, given back at the end
local function dim(fr, cls, base)
  if not isTable(fr) then return end
  local d = lift.dimmed[fr]
  if not d then d = { base = base or 1 } lift.dimmed[fr] = d end
  d.cls, d.base = cls, base or d.base
  local a = NS.State.fade.lit(cls, lift.alpha, lift.low) * d.base
  if d.at ~= a then d.at = a call(fr, "SetAlpha", a) end
end
-- a pooled mark: its frame to dim, its class, its own alpha
local function markClass(p)
  local F = NS.State.fade
  if p.role == "spot" then
    if p.near then return p.b, F.MID, Win.NEAR_ALPHA end
    return p.b, F.HOT, 1
  end
  -- a giver across the border: its button (the ring and the glyph together), over the placing's own alpha
  if p.near then return p.b, F.MID, Win.NEAR_ALPHA end
  local m = p.marker
  local hot = isTable(m) and (m.mark == "turnin" or m.mark == "progress")
  return isTable(p.mark) and p.mark.frame or nil, hot and F.HOT or F.MID, 1
end
local function pickKey() local P = NS.HubPicks return isTable(P) and P.KEY or "hubPick" end
local function liftHolder(L)
  if not (lift.on and isTable(L) and L.holder and L.holderOf == w) then return end
  if ignoreParent(L.holder) then dim(L.holder, L.key == pickKey() and NS.State.fade.HOT or NS.State.fade.MID, 1) end
end
Win.fadeHolder = liftHolder

-- called by the placing right after it set the mark's own alpha (the givers, the spots, the neighbours' marks)
function Win.fadeMark(p)
  if not (isTable(p) and isTable(p.b)) then return end
  local fr, cls, base = markClass(p)
  -- the placing just set p.b's own alpha: a record of ours on it is stale (its cached value no longer what the frame
  -- shows: review-fade-2 SF1), and dropped when p.b is not the frame this mark's class goes on
  local d = lift.dimmed[p.b]
  if d then d.at = nil end
  if fr ~= p.b then lift.dimmed[p.b] = nil end
  -- the picture's frame, when the class no longer goes there (a giver turned spot or across the border): back to its own
  local mf = isTable(p.mark) and p.mark.frame or nil
  if mf and fr ~= mf and lift.dimmed[mf] then
    call(mf, "SetAlpha", lift.dimmed[mf].base or 1)
    lift.dimmed[mf] = nil
  end
  if not lift.on then return end
  dim(fr, cls, base)
end

local function liftOff()
  for fr in pairs(lift.ignored) do
    if isFn(fr.SetIgnoreParentAlpha) then pcall(fr.SetIgnoreParentAlpha, fr, false) end
  end
  for fr, d in pairs(lift.dimmed) do call(fr, "SetAlpha", d.base or 1) end
  lift.ignored, lift.dimmed = {}, {}
  if lift.on then lift.drops = lift.drops + 1 end
  lift.on = false
end
local function liftOn()
  if lift.on or not w then return end
  if not ignoreParent(w.marks) then return end
  lift.on = true
  lift.lifts = lift.lifts + 1
  local F = NS.State.fade
  if w.flags then dim(w.flags, F.HOT, 1) end            -- the open quest's Starts / Ends (the arrow and the body: YOU)
  for _, L in ipairs(Win.layerList or {}) do liftHolder(L) end
  for _, p in ipairs(w.markerPool or {}) do
    local fr, cls, base = markClass(p)
    dim(fr, cls, base)
  end
end
local function liftUpdate()
  for fr, d in pairs(lift.dimmed) do dim(fr, d.cls, d.base) end
end
-- the switch or the strength changed: the lift follows the window as it is now
function Win.fadeRelift()
  if lift.alpha < 1 and liftable() then
    if not lift.on then liftOn() else liftUpdate() end
  else
    liftOff()
  end
end

local function setAlpha(a)
  if not w then return end
  lift.alpha = a
  if a < 1 and liftable() then
    if lift.on then liftUpdate() else liftOn() end
  elseif lift.on then
    liftOff()
  end
  call(w.frame, "SetAlpha", a)
  Win.fadeLog.sets = Win.fadeLog.sets + 1
  Win.fadeLog.alpha = a
end

-- one tick: dt seconds since the last; due = a position reading is due (every Win.YOU_EVERY)
function Win.fadeTick(dt, due)
  if not (w and shown()) then return end
  local L = Win.fadeLog
  L.ticks = L.ticks + 1
  local on, strength = Win.fadeSetting()
  lift.low = (tonumber(strength) or NS.State.fade.DEFAULT) / 100
  local moving, how = nil, "off"
  local busy = false
  if on then
    moving, how = Win.fadeMoving(due)
    -- standing still at full: nothing to keep solid, so the busy checks are skipped (but the cursor is still read,
    -- so a mouse moved just before the character starts counts)
    if moving == true or fadeSt.alpha < 1 then busy = Win.fadeBusy(dt)
    else NS.State.fade.mouseBusy(fadeSt, dt, cursor()) end
  end
  L.how, L.busy = how, busy
  fadeIn.on, fadeIn.strength, fadeIn.moving, fadeIn.busy = on, strength, moving, busy ~= false
  local a, changed = NS.State.fade.step(fadeSt, dt, fadeIn)
  if changed then setAlpha(a) end
end

-- on while the window is shown and the setting is on; off: back to full at once, the driver stops when the
-- character's ticker is off too
function Win.fadeTicking(on)
  if not w then return end
  local set = Win.fadeSetting()
  on = on == true and set == true
  if not on then
    fadeSt = NS.State.fade.new()
    fadePos, fadeMoved = nil, nil
    if Win.fadeLog.alpha ~= 1 then setAlpha(1) end
    liftOff()
  end
  w.fadeOn = on
  Win.view.fading = on
  driverSync()
end
function Win.fadeAlpha() return fadeSt.alpha end

---------------------------------------------------------------------------------------------------------------
-- The character's body (MARKS2, owner 2026-11-19: "Cant see dead body on map"). Read only while the character is
-- dead: UnitIsDeadOrGhost and C_DeathInfo.GetCorpseMapPosition answered in game (PLAN.md 7, 2026-11-20).
-- Placed with the character's marker while the window is shown, and on the death / resurrection events
-- the client accepts. When the body is not on the map shown,
-- the status line says where when the character's own zone has it ("Your body is in <zone>").
---------------------------------------------------------------------------------------------------------------

Win.CORPSE_EVENTS = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "CORPSE_IN_RANGE", "CORPSE_OUT_OF_RANGE" }
local corpseLog = { call = "not asked yet", dead = "not asked yet", last = "not asked yet", events = {}, refused = {} }

-- true / false, or nil when the client cannot say (no UnitIsDeadOrGhost, an error)
function Win.isDead()
  local fn = rawget(_G, "UnitIsDeadOrGhost")
  if not isFn(fn) then corpseLog.dead = "no UnitIsDeadOrGhost" return nil end
  local ok, v = pcall(fn, "player")
  if not ok then corpseLog.dead = "UnitIsDeadOrGhost raised: " .. tostring(v) return nil end
  corpseLog.dead = "UnitIsDeadOrGhost: " .. tostring(v == true)
  return v == true
end

-- The body on one map: x, y in 0..1, or nil (not on it, no call, an error)
function Win.corpseOn(mapID)
  if type(mapID) ~= "number" then return nil end
  local CD = rawget(_G, "C_DeathInfo")
  if not isTable(CD) or not isFn(CD.GetCorpseMapPosition) then corpseLog.call = "no C_DeathInfo.GetCorpseMapPosition" return nil end
  corpseLog.call = "C_DeathInfo.GetCorpseMapPosition"
  local ok, pos = pcall(CD.GetCorpseMapPosition, mapID)
  if not ok then corpseLog.last = "map " .. mapID .. ": raised " .. tostring(pos) return nil end
  if not isTable(pos) then corpseLog.last = "map " .. mapID .. ": " .. tostring(pos) return nil end
  local x, y
  if isFn(pos.GetXY) then
    local okXY, a, b = pcall(pos.GetXY, pos)
    if okXY then x, y = a, b end
  end
  x, y = tonumber(x) or tonumber(pos.x), tonumber(y) or tonumber(pos.y)
  if not x or not y or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then
    corpseLog.last = "map " .. mapID .. ": no place (" .. tostring(x) .. ", " .. tostring(y) .. ")"
    return nil
  end
  corpseLog.last = "map " .. mapID .. ": " .. floor(x * 1000 + 0.5) / 10 .. ", " .. floor(y * 1000 + 0.5) / 10
  return x, y
end

-- Where the body is, read now: { dead, map, x, y (on the map shown), elsewhere = zone name | nil, line }
function Win.corpse()
  local out = { dead = Win.isDead() }
  if out.dead == false then return out end
  local mapID = nil
  if w and w.map then
    local okC, id = pcall(w.map.Current, w.map)
    if okC then mapID = id end
  end
  out.map = mapID
  out.x, out.y = Win.corpseOn(mapID)
  if out.x then
    out.line = nil
  else
    -- not on the map shown: the character's own zone, one more question (the body is nearly always there)
    local env = Win.env()
    local here = hereZone(env)
    local z = here and zoneRec(here, env) or nil
    if z and type(z.map) == "number" and z.map ~= mapID and Win.corpseOn(z.map) then
      out.elsewhere = z.name or here
      out.line = "Your body is in " .. tostring(out.elsewhere)
    elseif out.dead == true and corpseLog.call ~= "no C_DeathInfo.GetCorpseMapPosition" then
      out.line = "Your body is not on this map"
    end
  end
  if out.dead == nil and not out.x and not out.elsewhere then out.line = nil end   -- not known dead, nothing found
  return out
end

-- Shows the body on the map shown (or hides it) and keeps the status line's sentence about it.
Win.corpsePlaced = 0
function Win.placeCorpse()
  if not w or not w.corpse then return end
  local isShown = w.frame:IsShown() == true
  local c = isShown and Win.corpse() or { dead = false }
  local cw, ch = canvasSize()
  if c.x and cw > 0 and ch > 0 then
    if not w.corpse.how then w.corpse:Set(Win.CORPSE_SIZE) end
    call(w.corpse.frame, "ClearAllPoints")
    call(w.corpse.frame, "SetPoint", "CENTER", w.marks, "TOPLEFT", c.x * cw, -c.y * ch)
    call(w.corpse.frame, "Show")
    Win.corpsePlaced = Win.corpsePlaced + 1
    c.shown, c.px, c.py, c.how = true, c.x * cw, c.y * ch, w.corpse.how
  else
    call(w.corpse.frame, "Hide")
    c.shown = false
  end
  local before = Win.view.corpse and Win.view.corpse.line or nil
  Win.view.corpse = c
  if before ~= c.line and isShown and w.status then
    local stt = statusText(Win.env())
    call(w.status, "SetText", stt)
    Win.view.status = stt
  end
  return c
end

-- Reuse the cursor reading for coordinates. The headstone takes no clicks or motion away from the map.
-- Only hide our own tooltip, and leave a quest tooltip over the same point alone.
function Win.corpseHover(cx, cy)
  local c = Win.view.corpse
  if not (w and w.corpse and c and c.shown) then return end
  local over = false
  if cx and cy then
    local cw, ch = canvasSize()
    local half = Win.CORPSE_SIZE / 2
    over = math.abs(cx * cw - c.px) <= half and math.abs(cy * ch - c.py) <= half
  end
  local T = rawget(_G, "GameTooltip")
  local ok, up = call(T, "IsShown")
  local fallback = Skin().fallbackTipOwner()
  if fallback then
    if fallback == w.corpse.frame and (not over or up) then untip() end
  elseif not over and ok and up then
    local found, owner = call(T, "GetOwner")
    if found and owner == w.corpse.frame then untip() end
  elseif over and (not T or (ok and not up and isFn(T.GetOwner))) then
    tip(w.corpse.frame, { Skin().resolve("corpse:you").label })
  end
end

function Win.corpseDebug()
  local ev = {}
  for _, e in ipairs(Win.CORPSE_EVENTS) do
    ev[#ev + 1] = e .. " " .. (corpseLog.events[e] and "yes" or (corpseLog.refused[e] and "refused" or "not tried"))
  end
  local c = Win.view.corpse
  return "body: " .. corpseLog.dead .. "; call: " .. corpseLog.call .. ", last answer: " .. corpseLog.last
    .. "; drawn: " .. (c and c.shown and "yes" or "no") .. (c and c.line and (" (" .. c.line .. ")") or "")
    .. "; events: " .. table.concat(ev, ", ")
end

---------------------------------------------------------------------------------------------------------------
-- MAPWIN (wave B, 2026-11-20; notes/window.md 0 and 14): zoom and pan, the layers other files draw on the map, full
-- screen, the coordinates, the game's map button, the dungeon's map. NOTHING of this is seen in game.
---------------------------------------------------------------------------------------------------------------

-- what the map shows (CandleMap's View: zoom, centre, the part shown, the canvas), or nil without a map
function Win.mapView()
  if not (w and w.map and isFn(w.map.View)) then return nil end
  local ok, v = pcall(w.map.View, w.map)
  return ok and isTable(v) and v or nil
end

-- the same, worked out into ONE table of the window's (review W9: the per-frame paths of a drag made two or three
-- new tables a frame). Only for this file's paths, which use it at once and keep nothing of it -> v | nil
local scratchView = {}
local function viewNow()
  if not (w and w.map) then return nil end
  local m = w.map
  if isFn(m.ViewInto) then
    local ok, v = pcall(m.ViewInto, m, scratchView)
    return ok and isTable(v) and v or nil
  end
  return Win.mapView()
end

-- the zoom and pan as the tests and /candle window read them (one table, filled again); v: the view of this frame
local function noteView(v)
  v = v or viewNow()
  local z = Win.view.zoom
  if not isTable(z) then z = {} Win.view.zoom = z end
  if v then
    z.zoom, z.cx, z.cy, z.merge, z.w, z.h, z.map = v.zoom, v.cx, v.cy, w.mergeZoom or 1, v.w, v.h, v.map
  else
    z.zoom, z.cx, z.cy, z.merge, z.w, z.h, z.map = 1, 0.5, 0.5, 1, nil, nil, nil
  end
  return v
end

-- A cave is a local view over the zone. Keep dungeon state and the wiki's history untouched.
function Win.nextFloor(state)
  local a = Win.artShown()
  if a and a.cave then return w.map:nextCaveFloor() end
  return state:setFloor()
end

function Win.caveBack(move)
  local a = Win.artShown()
  if not (a and a.cave) then return false end
  if move then w.map:Up() end
  return true
end

-- the Floor chip's tooltip (the old layout's chip over the map; the hub's Floor button on the top bar, M1-238)
function Win.floorTip()
  local C = Skin().C
  local t = { { text = "The dungeon's floors" }, { text = "Click: the next floor.", colour = C.dim } }
  local a = Win.artShown()
  if a and a.cave then t[1].text = a.name return t end
  if a then
    t[#t + 1] = { text = "The game cannot say which floor you are on: pick it here.", colour = C.dim }
  end
  if a and (a.fallback or a.hasFallback) then
    t[#t + 1] = { text = "After the last floor: the whole dungeon drawn from the minimap's pieces.", colour = C.dim }
  end
  return t
end

-- the chips over the map: the zoom (while zoomed) and the dungeon's floor (more than one floor). With the hub on
-- NOTHING of ours lies on the map (the owner, in game, 2026-12-14): both chips stay hidden and slot "mapTools" (on the
-- top bar since M1-238) shows Zoom and the floor, which it reads from Win.view.floor (.label: the words)
local function paintMapUi()
  if not w or not w.mapUi then return end
  local v = noteView()
  local K = Skin()
  if v and v.zoom > 1 and not hubApplied then   -- the hub on: Zoom is slot "mapTools"'s (S09), this chip stays hidden
    local zt = (floor(v.zoom * 100 + 0.5) / 100)
    K.setLabel(w.zoomB, "Zoom " .. tostring(zt) .. "x, reset")
    call(w.zoomB, "Show")
  else
    call(w.zoomB, "Hide")
  end
  local ins = isTable(st.instance) and st.instance or nil
  local art = Win.artShown()
  if ins and not ins.art and isTable(ins.floors) and #ins.floors > 1 then
    local fl = ins.floors[ins.floor] or ins.floors[1]
    local label = "Floor: " .. tostring(fl.name or ins.floor) .. " (" .. tostring(ins.floor) .. " of " .. #ins.floors .. ")"
    K.setLabel(w.floorB, label)
    call(w.floorB, hubApplied and "Hide" or "Show")
    Win.view.floor = { floor = ins.floor, of = #ins.floors, name = fl.name, map = fl.map, label = label }
  elseif art and (tonumber(art.floors) or 1) > 1 then
    -- an art map (the client's own tiles): no floor names are recorded, so none is shown
    -- an original dungeon with a fallback view (P2-053): its painted floors are counted as before, and the one
    -- more choice after them is named in plain words
    local painted = tonumber(art.painted) or art.floors
    local D = NS.Dungeon
    local label = art.fallback and tostring(isTable(D) and D.FALLBACK_NAME or "From the minimap")
      or ("Floor " .. tostring(art.floor or 1) .. " of " .. tostring(painted))
    K.setLabel(w.floorB, label)
    call(w.floorB, hubApplied and "Hide" or "Show")
    Win.view.floor = { floor = art.floor or 1, of = art.floors, art = art.art, label = label, painted = painted,
      fallback = art.fallback and true or nil }
  else
    call(w.floorB, "Hide")
    Win.view.floor = nil
  end
  -- the boss list of the dungeon shown (P2-050; defined further down, with the dungeon calls)
  if isFn(Win.paintBosses) then
    local okB, err = pcall(Win.paintBosses)
    if not okB then Win.view.bosses = nil; Win.view.bossError = tostring(err) end
  end
end
Win.paintMapUi = paintMapUi

-- During a glide only anchors move. Keep the same marks, sizes and merge groups, including across the border.
-- A pan needs just the visibility check. Both use the same view for all layers.
Win.pans = 0
local function movePoint(frame, x, y, pin)
  call(frame, "ClearAllPoints")
  call(frame, "SetPoint", pin and "BOTTOM" or "CENTER", w.marks, "TOPLEFT", x, pin and 2 - y or -y)
end
local function moveCharacter(widget, row, v)
  if widget and row and row.shown then
    row.px, row.py = row.x * v.cw, row.y * v.ch
    movePoint(widget.frame, row.px, row.py)
  end
end
local function panMoved(gliding)
  local v = viewNow()                   -- once a frame, into the window's one table (review W9)
  -- M1-223: while the map glides or is dragged the badges keep their groups; the drag's end ("panEnd", the press
  -- gone) or the glide's settled paint groups them once
  local m = w.map
  local regroup = not gliding and not (m and (m.glide or (m.press and m.press.moved)))
  if gliding then
    w.placedKey = false                 -- the wheel may return to the same step from a different centre
    moveCharacter(w.you, Win.view.you, v)
    moveCharacter(w.corpse, Win.view.corpse, v)
    for _, s in ipairs(w.spots or {}) do
      if s.at then movePoint(s.pin, s.at[1] / 100 * v.cw, s.at[2] / 100 * v.ch, true) end
    end
    if Win.view.routes and Win.view.routes[1] then paintRoutes(Win.view.model, v.cw, v.ch) end
  else
    Win.pans = Win.pans + 1
  end
  local hidden = 0
  for _, p in ipairs(w.markerPool or {}) do
    if p.placed then
      if gliding then
        p.px, p.py = NS.Map.toPixel(p.row.x, p.row.y, v.cw, v.ch)
        p.row.px, p.row.py = p.px, p.py
        movePoint(p.b, p.px, p.py)
      end
      local on = not v or v.zoom == 1 or (p.px >= v.vx and p.px <= v.vx + v.w and p.py >= v.vy and p.py <= v.vy + v.h)
      p.row.shown = on
      local okS, isOn = call(p.b, "IsShown")
      if not (okS and (isOn == true) == on) then call(p.b, on and "Show" or "Hide") end
      if not on then hidden = hidden + 1 end
    end
  end
  if regroup then groupSpots(v) end      -- once the move is over; a badge whose group is as before lays nothing out
  if gliding and w.ringMark then movePoint(w.selRing, w.ringMark.px, w.ringMark.py) end
  Win.view.culled = hidden
  noteView(v)
  Win.placeLayers(nil, gliding and "glide" or "pan", v)
end

-- The map's view changed (CandleMap's opts.onView): "zoom" / "reset" -> the marks re-placed from the kept model at
-- once, merged again ZOOM_QUIET later; "pan" / "panEnd" -> panMoved; "map" (a right click went up a map) -> chrome
-- and marks painted again.
local settleToken = 0
function Win.onView(how)
  if not w then return end
  if how == "glide" then panMoved(true) return end
  if how == "pan" or how == "panEnd" then panMoved() return end
  if how == "map" then
    -- w.mapZone stays as it is (review W1: clearing it made the next game event's paint Show the zone again, the map
    -- jumping back from the continent a moment later). The breadcrumb's "back to" or any zone pick brings it back.
    mark({ chrome = true, marks = true })
    if shown() then paint() end
    return
  end
  paintMapUi()                            -- first: Win.view.zoom is new before slot "mapTools" paints (S01a fix round)
  mark({ marks = true })
  if shown() then paint() end
  settleToken = settleToken + 1
  local mine = settleToken
  local function settle()
    if mine ~= settleToken or not w or (w.map and w.map.glide) then return end
    local v = Win.mapView()
    local z = v and v.zoom or 1
    if math.abs(z - (w.mergeZoom or 1)) < 1e-6 then return end
    w.mergeZoom = z
    Win.settles = (Win.settles or 0) + 1
    mark({ marks = true })
    if shown() then paint() end
  end
  if not (isFn(NS.after) and NS.after(Win.ZOOM_QUIET, settle)) then settle() end
end

function Win.resetZoom()
  if not (w and w.map and isFn(w.map.ResetView)) then return false end
  local ok, r = pcall(w.map.ResetView, w.map, "reset")
  return ok and r
end

-- zoom from a command or a test: z (a number; nil = one step in), at the map point fx, fy (0..1; nil = the centre)
function Win.zoomTo(z, fx, fy)
  if not (w and w.map) then return false end
  local m = w.map
  if type(z) ~= "number" then return pcall(m.ZoomAt, m, fx, fy, 1) end
  local cx, cy = NS.Map.zoomAbout(m.zoom or 1, m.cx or 0.5, m.cy or 0.5, z, fx or m.cx, fy or m.cy)
  return pcall(m.SetView, m, z, cx, cy, "zoom")
end

---------------------------------------------------------------------------------------------------------------
-- The layer host (RULES.md, wave B's contracts): other files draw over Candle's map through it
--   NS.Window.mapLayer{ key, level, build(holder), place(holder, ctx), hide(holder) }
--   NS.Window.layerDirty(key)       that layer's place on the next frame (coalesced); no key: every layer
-- The holder is a frame of ours covering the part of the map shown (it does not grow with the zoom), made once per
-- layer, at the marks' frame level + level, clipping its children. place(holder, ctx) runs after every map paint,
-- zoom or pan and after layerDirty; hide(holder) when the window closes or the map shows nothing.
-- ctx = { mapID, zoneKey (the map's zone key, nil for a continent), w, h (the holder's size), toPixel = fn(x, y) ->
-- px, py | nil (x, y in 0..1 of the map; nil outside what shows), zoom, shown = true, art = the art table on an art
-- map (a dungeon's own tiles: mapID is nil there), else nil }. A layer's errors are kept
-- (/candle window), never raised.
---------------------------------------------------------------------------------------------------------------

Win.layerList = Win.layerList or {}
local layerBy = {}
for _, L in ipairs(Win.layerList) do layerBy[L.key] = L end

-- the holder at the marks' frame level as it is NOW + the layer's level (review W8: the level read once at the build
-- could leave a later layer under the marks after the window was raised); set only when it changed
local function relevel(L, o)
  o = o or w
  if not (o and L.holder and L.holderOf == o) then return end
  local base
  if o.marks then
    local okL, lv = call(o.marks, "GetFrameLevel")
    if okL and type(lv) == "number" then base = lv end
  end
  base = base or o.marksLevel
  if type(base) ~= "number" then return end
  local want = base + L.level
  if L.levelAt ~= want then
    call(L.holder, "SetFrameLevel", want)
    L.levelAt = want
  end
end
Win.relevel = relevel

function Win.makeHolder(L, o)
  o = o or w
  if not (o and o.map and isTable(o.map.frame)) or L.holder and L.holderOf == o then return L.holder end
  local ok, h = pcall(CreateFrame, "Frame", nil, o.map.frame)
  if not ok or not isTable(h) then L.err = "holder: " .. tostring(h) return nil end
  L.holder, L.holderOf, L.built, L.visible, L.levelAt = h, o, false, false, nil
  call(h, "Hide")
  call(h, "EnableMouse", false)          -- the holder takes no mouse: the marks under it keep their clicks
  call(h, "SetClipsChildren", true)
  relevel(L, o)
  if isFn(L.build) then
    local okB, err = pcall(L.build, h)
    if not okB then L.err = "build: " .. tostring(err) else L.built = true end
  else
    L.built = true
  end
  if isFn(Win.fadeHolder) then pcall(Win.fadeHolder, L) end     -- made while faded: its strength at once (the fade)
  return h
end

function Win.mapLayer(def)
  if not isTable(def) or type(def.key) ~= "string" or def.key == "" then return false, "a layer needs a key" end
  local L = layerBy[def.key]
  if not L then
    L = { key = def.key, placed = 0, hidden = 0, errors = 0 }
    layerBy[def.key] = L
    Win.layerList[#Win.layerList + 1] = L
  end
  -- relative to the marks' frame (their marks sit at +1 .. +201, the character at +250): 0 or below is under the marks
  L.level = math.max(-10, math.min(240, math.floor(tonumber(def.level) or 1)))
  L.build = isFn(def.build) and def.build or nil
  L.place = isFn(def.place) and def.place or nil
  L.hide = isFn(def.hide) and def.hide or nil
  if w then Win.makeHolder(L, w); relevel(L, w) end     -- a new level for a key registered again (review W8)
  Win.layerDirty(def.key)
  return true
end

function Win.layers() return Win.layerList end

-- the ctx of the map as it shows now, or nil when it shows nothing (no map, an empty state, the window closed).
-- ONE table and one toPixel, filled again for every placing (review W9: a new table and closure per drag frame);
-- a layer that keeps something of it copies the values. v: the view already worked out this frame (optional).
local layerCtxT = { shown = true }
layerCtxT.toPixel = function(x, y)
  local m = w and w.map
  if not m then return nil end
  local okP, px, py = pcall(m.toView, m, x, y)
  if okP and type(px) == "number" then return px, py end
  return nil
end
function Win.layerCtx(v)
  if not (w and w.map and shown()) then return nil end
  if not Win.zoneShown() then return nil end            -- another view: the map is not shown (wave C)
  local m = w.map
  if not (isTable(m.model) and m.model.kind == "map") then return nil end
  v = v or viewNow()
  if not v then return nil end
  local okC, id, key = pcall(m.Current, m)
  local t = layerCtxT
  t.mapID, t.zoneKey = okC and type(id) == "number" and id or nil, okC and key or nil
  t.w, t.h, t.zoom, t.shown = v.w, v.h, v.zoom, true
  -- Quest-giver hit boxes in canvas units. Subtract the viewport origin for a layer's pixels.
  t.givers, t.vx, t.vy = Win.view.markers, v.vx, v.vy
  -- an art map (the client's own dungeon tiles): no mapID; ctx.art = { art = key, name, floor, floors } (Dungeon.lua's
  -- caption reads it). Layers that need a uiMapID draw nothing there.
  t.art = Win.artShown()
  return t
end

local function hideOne(L, why)
  if not L.holder then return end
  if L.visible then
    call(L.holder, "Hide")
    L.visible = false
    L.hidden = L.hidden + 1
    if L.hide then
      local ok, err = pcall(L.hide, L.holder)
      if not ok then L.errors = L.errors + 1; L.err = "hide: " .. tostring(err) end
    end
  end
  L.last = { why = why, shown = false }
end

function Win.hideLayers(why)
  for _, L in ipairs(Win.layerList) do hideOne(L, why or "hidden") end
end

-- every layer (keys = nil) or those named in the set keys: placed, or hidden when the map shows nothing
function Win.placeLayers(keys, why, v)
  if not w then return 0 end
  v = v or viewNow()
  local ctx = v and Win.layerCtx(v) or nil
  local n = 0
  for _, L in ipairs(Win.layerList) do
    if not keys or keys[L.key] then
      Win.makeHolder(L, w)
      relevel(L, w)
      if not ctx then
        hideOne(L, why == "closed" and "closed" or "nothing shown")
      elseif L.holder then
        call(L.holder, "ClearAllPoints")
        call(L.holder, "SetPoint", "TOPLEFT", w.map.frame, "TOPLEFT", v.x, -v.y)
        call(L.holder, "SetSize", v.w, v.h)
        call(L.holder, "Show")
        L.visible = true
        local r
        if L.place then
          local ok, res = pcall(L.place, L.holder, ctx)
          if ok then r = res else L.errors = L.errors + 1; L.err = "place: " .. tostring(res) end
        end
        L.placed = L.placed + 1
        n = n + 1
        local last = L.last                    -- filled again, not made again (review W9)
        if not isTable(last) then last = {} L.last = last end
        last.why, last.shown, last.map, last.zoom, last.w, last.h = why or "paint", true, ctx.mapID, ctx.zoom, ctx.w, ctx.h
        last.result = (type(r) == "number" or type(r) == "string") and r or nil
      end
    end
  end
  return n
end

-- coalesced: one placing on the next frame for every layer asked for since
local dirtyLayers, layerWait = {}, false
function Win.layerDirty(key)
  if key == nil then
    for _, L in ipairs(Win.layerList) do dirtyLayers[L.key] = true end
  elseif type(key) == "string" then
    dirtyLayers[key] = true
  end
  if layerWait then return true end
  local function flush()
    layerWait = false
    local keys = dirtyLayers
    dirtyLayers = {}
    if next(keys) == nil or not w then return end
    Win.placeLayers(keys, "dirty")
  end
  layerWait = true
  if not (isFn(NS.after) and NS.after(0, flush)) then flush() end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Full screen
---------------------------------------------------------------------------------------------------------------

-- the screen in UI units: UIParent's size, else GetScreenWidth / Height -> w, h, where from (or nil)
function Win.screenSize()
  local P = rawget(_G, "UIParent")
  if isTable(P) then
    local okW, sw = call(P, "GetWidth")
    local okH, sh = call(P, "GetHeight")
    if okW and okH and type(sw) == "number" and type(sh) == "number" and sw > 0 and sh > 0 then return sw, sh, "UIParent" end
  end
  local gw, gh = rawget(_G, "GetScreenWidth"), rawget(_G, "GetScreenHeight")
  if isFn(gw) and isFn(gh) then
    local okW, sw = pcall(gw)
    local okH, sh = pcall(gh)
    if okW and okH and type(sw) == "number" and type(sh) == "number" and sw > 0 and sh > 0 then return sw, sh, "GetScreenWidth" end
  end
  return nil
end

-- puts the window at its saved size and place, or full screen -> "full" | "saved" | "centre"
function Win.applyPlace(o)
  o = o or w
  if not (o and o.frame) then return nil end
  local f = o.frame
  o.stopScale()
  o.homeTL = nil                                  -- (M1-241) placed from the saved values: nothing to go back to
  local _, sw, sh, sx, sy, scale = winSettings()
  local how
  -- (M1-241) the WHOLE window's size is kept (o.fullW, o.fullH: what the hub's layout is worked out for, and what the
  -- corner saves); the frame itself takes the size cut for the parts put away (Win.cutSize), so the place is clamped
  -- to the screen for the size it really has
  if Win.isFull() then
    local W, H, from = Win.screenSize()
    if W then
      local M = Win.FULL_MARGIN
      local fw, fh = max(Win.SIZE.minW, floor(W - 2 * M)), max(Win.SIZE.minH, floor(H - 2 * M))
      o.fullW, o.fullH = fw, fh
      local cw, ch = Win.cutSize(fw, fh, o)
      call(f, "ClearAllPoints")
      call(f, "SetScale", 1)
      Win.sizeFrame(f, cw, ch)
      call(f, "SetPoint", "TOPLEFT", UIParent, "TOPLEFT", M, -M)
      how = "full"
      Win.view.full = { w = fw, h = fh, from = from }
    end
  end
  if not how then
    o.fullW, o.fullH = sw, sh
    local cw, ch = Win.cutSize(sw, sh, o)
    call(f, "ClearAllPoints")
    Win.sizeFrame(f, cw, ch)
    local W, H = Win.screenSize()
    if W then scale = max(Win.MIN_SCALE, min(scale, W / sw, H / sh)) end
    if not call(f, "SetScale", scale) then scale = 1 end
    if sx and sy then
      -- Keep the scaled rectangle on this screen without rewriting a place saved on a larger screen.
      if W and (hubApplied or scale ~= 1) then
        sx = max(0, min(sx, W - cw * scale))
        sy = min(H, max(sy, ch * scale))
      end
      call(f, "SetPoint", "TOPLEFT", UIParent, "BOTTOMLEFT", sx / scale, sy / scale)
      how = "saved"
    elseif cw ~= sw or ch ~= sh then
      -- (M1-241) never placed by the player and opened with a part put away: the WHOLE window is centred, and the cut
      -- keeps its top left, so the map is where it would be with every part shown
      local W2, H2 = Win.screenSize()
      if W2 then
        call(f, "SetPoint", "TOPLEFT", UIParent, "BOTTOMLEFT", floor((W2 / scale - sw) / 2), floor((H2 / scale + sh) / 2))
      else call(f, "SetPoint", "CENTER", UIParent, "CENTER", 0, 0) end
      how = "centre"
    else call(f, "SetPoint", "CENTER", UIParent, "CENTER", 0, 0); how = "centre" end
    Win.view.full = nil
  end
  if o.fullB then Skin().fullIcon(o.fullB, how == "full") end
  o.placeHow = how
  Win.placeGrip(o)
  return how
end

-- on = true / false / nil (the other way). -> true when the window is full screen now
function Win.setFull(on)
  if w then w.stopScale() end
  local t = winSettings()
  if on == nil then on = not Win.isFull() end
  if on then
    if not Win.isFull() then savePlace() end    -- the place to go back to
    if not Win.screenSize() then NS.Panel.sayOnce("full screen: the screen's size could not be read.") return false end
    t.full = true
  else
    t.full = nil
  end
  if w then
    Win.applyPlace(w)
    markAll()
    if shown() then paint() end
  end
  return Win.isFull()
end

---------------------------------------------------------------------------------------------------------------
-- THE ONE WINDOW'S SKELETON (slice S01a, 2026-12-13; notes/hub-seams.md; the build plan's 3.3.2 and 3.3.7).
-- NOT SEEN IN GAME. With the hub on the old bar, the crumb line over the map and the status line are hidden, and the
-- body is cut by NS.Hub.rects into five holders: the bar (over the window's top), the map's box (the map inside it as
-- NS.Hub.mapFit says, with our map's own shape), the shelf under it, the side column (the quest's page, slot
-- "sidePage" or slot "side": Win.sideHolds) and the tools over the map's box. A holder whose slot nobody registered
-- yet says what goes there (Win.HUB_LABEL). Everything here is undone by the switch going off, with the window open.
--   Win.applyHub([o])               the layout the switch asks for, applied (the hub's news "where" calls it)
--   Win.hubRects(w, h)              NS.Hub.rects for that size and our map's shape
--   Win.slotDirty(key)              the host's dirty(slotKey): that slot painted again (all of it)
--   Win.hideSlots(why)              every slot's hide (S01b calls it from the closing list)
--   Win.sideHolds()                 "panel" | "sidePage" | "side": what the side rectangle holds now
--   Win.hubHolder(key)              a holder (tests and scenes)
---------------------------------------------------------------------------------------------------------------

local HUB_KEYS = { "bar", "shelf", "side", "sidePage", "mapTools" }

-- our map's own shape, width over height (the layer of what it shows; before anything is shown, CandleMap's default)
local function mapRatio(o)
  o = o or w
  local M = NS.Map
  local L
  if o and o.map and isFn(o.map.canvasBox) then
    local okB, _, _, _, _, _, lay = pcall(o.map.canvasBox, o.map)
    if okB and isTable(lay) then L = lay end
  end
  L = L or (isTable(M) and M.DEFAULT_LAYER) or nil
  if isTable(L) and tonumber(L.w) and tonumber(L.h) and L.h > 0 then return L.w / L.h end
  return nil
end
Win.mapRatio = function() return mapRatio() end

-- the shelf folded to its tab line (HubShelf.lua, which loads after this file: asked at run time)
function Win.shelfShut()
  local HS = NS.HubShelf
  if not (isTable(HS) and isFn(HS.shut)) then return false end
  local ok, v = pcall(HS.shut)
  return ok and v == true
end

-- (M1-241) What is put away now, the parts the window is cut by: the shelf (HubShelf.shut(): saved away and not
-- lent to a giver's quests) and the column (nothing to hold: Hub.sideContent false; a quest, monster or boss asked for
-- borrows it, and the window grows for as long as it does). Only on the map: a wiki page and the other views have the
-- whole window (their bodies need it), so the window grows for them and is cut again on the way back.
-- -> { shelf = bool, column = bool }
function Win.awayNow()
  local H = NS.Hub
  if not (hubApplied and isTable(H) and isFn(H.sideContent)) then return { shelf = false, column = false } end
  local okV, cur = pcall(Win.currentView)
  if not (okV and isTable(cur) and cur.key == "zone") then return { shelf = false, column = false } end
  local okS, content = pcall(H.sideContent, st)
  return { shelf = Win.shelfShut(), column = okS and content == false }
end

-- (M1-241) the top bar's least width on the map (HubBar.least: every part at its narrowest, by the game's own
-- measures), 0 while it cannot say (not built yet): a window cut at the map's right edge is never narrower
local function barLeast()
  local HB = NS.HubBar
  if not (isTable(HB) and isFn(HB.least)) then return 0 end
  local ok, v = pcall(HB.least)
  return (ok and type(v) == "number" and v > 0) and math.ceil(v) or 0
end
Win.barLeast = barLeast

-- the hub's rectangles for the WHOLE window ww x hh, cut for the parts put away now (Hub.rects' away): R.win is
-- the size the frame has, R.full the whole one's
function Win.hubRects(ww, hh)
  local H = NS.Hub
  if not (isTable(H) and isFn(H.rects)) then return nil end
  local away = Win.awayNow()
  local ok, r = pcall(H.rects, ww, hh, { ratio = mapRatio(), away = away, minW = away.column and barLeast() or 0 })
  return ok and isTable(r) and r or nil
end

-- (M1-241) The frame given a size. Its resize bounds hold the whole window's least (940 x 560); whether the game lets
-- SetSize go under them is not recorded in PLAN.md, so under them the least is lowered to that size first (the corner
-- scales the frame and never sizes it: the bounds guard nothing else), and the size is read back: a size the game
-- did not take is counted (Win.cutLog.refused) and said by /candle view hub. -> took
function Win.sizeFrame(f, cw, ch)
  local Z = Win.SIZE
  if cw < Z.minW or ch < Z.minH then
    if isFn(f.SetResizeBounds) then pcall(f.SetResizeBounds, f, min(cw, Z.minW), min(ch, Z.minH))
    elseif isFn(f.SetMinResize) then pcall(f.SetMinResize, f, min(cw, Z.minW), min(ch, Z.minH)) end
  end
  call(f, "SetSize", cw, ch)
  local okW, gw = call(f, "GetWidth")
  local okH, gh = call(f, "GetHeight")
  if f == (w and w.frame) then
    w.setW = (okW and type(gw) == "number") and gw or cw
    w.setH = (okH and type(gh) == "number") and gh or ch
  end
  if okW and okH and type(gw) == "number" and type(gh) == "number" and (math.abs(gw - cw) >= 0.5 or math.abs(gh - ch) >= 0.5) then
    Win.cutLog.refused = (Win.cutLog.refused or 0) + 1
    Win.cutLog.lastRefused = floor(cw + 0.5) .. " x " .. floor(ch + 0.5) .. " asked, " .. floor(gw + 0.5) .. " x " .. floor(gh + 0.5) .. " taken"
    return false
  end
  return true
end

-- (M1-241) the frame's size for the whole window fw x fh: cut for the parts put away (the hub on), else the same
function Win.cutSize(fw, fh, o)
  o = o or w
  if not (hubApplied and o and o == w) then return fw, fh end
  local R = Win.hubRects(fw, fh)
  if not (R and isTable(R.win)) then return fw, fh end
  o.cutAway = { shelf = R.shelfShut == true, column = R.sideHidden == true }
  return R.win.w, R.win.h
end

-- (M1-241) the resize corner: hidden in full screen (as before) and with BOTH parts away (the window is then the top
-- bar and the map, and the corner would lie on the map: nothing of ours is drawn over it; a part brought back brings
-- the corner back). With one part away it is at that part's foot as before (the shelf's or the column's).
function Win.placeGrip(o)
  o = o or w
  if not (o and o.grip) then return end
  local away = o.cutAway
  local both = hubApplied and isTable(away) and away.shelf and away.column
  local hide = o.placeHow == "full"
  call(o.grip, hide and "Hide" or "Show")
  -- (M1-241 review) both away, "just a map": the corner stays, on the map's own bottom right corner, drawn as a tab
  -- of the window's border (the switches' look: the bar's fill, the window's edge on its two free sides)
  if o.gripTab then for _, t in ipairs(o.gripTab) do call(t, (both and not hide) and "Show" or "Hide") end end
  Win.view.grip = not hide
  Win.view.gripOnMap = (both and not hide) or nil
end

-- (M1-241) the part the resize corner lies on now: "shelf" (the column put away, the shelf shown: its table ends
-- short of it, HubShelf.lua), "side" (the column shown), "map" (both away: the corner's own tab) or nil (no corner)
function Win.cornerOn()
  if not (w and hubApplied and w.grip) or w.placeHow == "full" then return nil end
  local okV, cur = pcall(Win.currentView)
  if not (okV and isTable(cur) and cur.key == "zone") then return nil end
  local away = isTable(w.cutAway) and w.cutAway or {}
  if away.column then return away.shelf and "map" or "shelf" end
  return "side"
end

-- (M1-241) The frame put at the size the hub's layout asks for (R.win), its TOP LEFT kept, so the map's box (the same
-- in the cut window as in the whole one) stays where it is on the screen. A window that grew (a part brought back,
-- borrowed, a page) and would leave the screen is moved the least that keeps it whole; the place saved is not
-- rewritten (a reopening clamps the same way). The screen is read through Win.screenSize (UIParent's size, else
-- GetScreenWidth / Height); the game's own clamp (SetClampedToScreen) is not counted on: where the frame ends up is
-- read back (Win.view.cut.at) and the tests compare both. -> "same" | "cut" | "grown" | "moved"
-- A window that grew and was MOVED onto the screen remembers where it was (w.homeTL, the top left in UIParent units):
-- cut again (Back after a borrow, a page closed) it goes back there when that fits, so the map comes back to where
-- the player left it. The player moving the window or dragging its corner (savePlace) forgets it, and so does a
-- placing from the saved values (Win.applyPlace).
-- `at` (optional): the place the same paint's earlier setCut put the frame at ({ x, y, scale }, its answer's second
-- value): a second cut in one paint starts from it, never from GetLeft / GetTop read right after that cut's own
-- SetSize / SetPoint (whether they are current there is not in PLAN.md). -> how, { x, y, scale } | nil
Win.cutLog = { cuts = 0, grown = 0, moved = 0, home = 0, last = "never" }
local function setCut(R, at)
  local f = w.frame
  local win = R.win
  local okW, fw = call(f, "GetWidth")
  local okH, fh = call(f, "GetHeight")
  if isTable(at) and type(at.w) == "number" then fw, fh, okW, okH = at.w, at.h, true, true end
  w.cutAway = { shelf = R.shelfShut == true, column = R.sideHidden == true }
  local x, y, scale
  if isTable(at) and type(at.x) == "number" then x, y, scale = at.x, at.y, at.scale or 1
  else x, y, scale = topLeft(f) end
  local same = okW and okH and type(fw) == "number" and type(fh) == "number" and math.abs(fw - win.w) < 0.5 and math.abs(fh - win.h) < 0.5
  if same and not w.homeTL then
    Win.placeGrip(w)
    return "same", x and { x = x, y = y, scale = scale, w = win.w, h = win.h } or nil
  end
  local grew = (type(fw) == "number" and win.w > fw + 0.5) or (type(fh) == "number" and win.h > fh + 0.5)
  if not same then
    w.ownSize = true
    Win.sizeFrame(f, win.w, win.h)
    w.ownSize = false
  end
  local how = same and "same" or (grew and "grown" or "cut")
  local nx, ny = x, y
  if x and y then
    -- start from where the player left it (a move onto the screen remembered), else from where it is
    local home = w.homeTL
    local bx, by = x, y
    if isTable(home) then bx, by = home.x, home.y end
    local SW, SH = Win.screenSize()
    nx, ny = bx, by
    if SW then
      nx = max(0, min(bx, SW - win.w * scale))
      ny = min(SH, max(by, win.h * scale))
    end
    if nx ~= bx or ny ~= by then
      w.homeTL = { x = bx, y = by }                -- still off its own place: keep it
      how = "moved"
    elseif isTable(home) then
      w.homeTL = nil                                -- back where the player left it
      if nx ~= x or ny ~= y then how = "home" Win.cutLog.home = Win.cutLog.home + 1 end
    end
    if nx ~= x or ny ~= y or not same then
      call(f, "ClearAllPoints")
      call(f, "SetPoint", "TOPLEFT", UIParent, "BOTTOMLEFT", nx / scale, ny / scale)
    elseif same then how = "same" end              -- no size change and nothing moved: nothing to count
  end
  if how == "same" then
    Win.placeGrip(w)
    return how, x and { x = nx, y = ny, scale = scale, w = win.w, h = win.h } or nil
  end
  Win.cutLog.cuts = Win.cutLog.cuts + 1
  if how == "grown" or how == "moved" then Win.cutLog.grown = Win.cutLog.grown + 1 end
  if how == "moved" then Win.cutLog.moved = Win.cutLog.moved + 1 end
  Win.cutLog.last = how .. " to " .. floor(win.w + 0.5) .. " x " .. floor(win.h + 0.5)
  Win.view.cut = { w = win.w, h = win.h, how = how, at = nx and { x = nx, y = ny } or nil, home = w.homeTL }
  Win.placeGrip(w)
  return how, nx and { x = nx, y = ny, scale = scale, w = win.w, h = win.h } or nil
end
Win.setCut = function(R, at) if w and isTable(R) and isTable(R.win) then return setCut(R, at) end end

-- a holder: a frame of ours for one rectangle, with a quiet ground and the words of what goes there
local function makeHolder(o, key, parent, ground)
  local K, C = Skin(), Skin().C
  local ok, hf = pcall(CreateFrame, "Frame", nil, parent)
  if not ok or not isTable(hf) then return nil end
  call(hf, "Hide")
  local rec = { key = key, frame = hf }
  if ground then
    rec.bg = K.rect(hf, C.hubPanel or C.panel, "BACKGROUND")
    call(rec.bg, "SetAllPoints", hf)
    rec.edge = K.edge(hf, C.hubLine or C.line, "BORDER")
  end
  rec.label = K.text(hf, "line", C.hubDim or C.dim, "OVERLAY")
  call(rec.label, "SetText", Win.HUB_LABEL[key] or key)
  call(rec.label, "SetPoint", "CENTER", hf, "CENTER", 0, 0)
  o.hub.holders[key] = rec
  return rec
end

-- the holders, made once, the first time the hub is on
local function buildHub(o)
  if o.hub then return o.hub end
  o.hub = { holders = {}, slots = {}, dirty = {}, key = false, sideHolds = false }
  local f = o.frame
  local bar = makeHolder(o, "bar", f, true)
  if bar then
    local bf = bar.frame
    call(bf, "EnableMouse", true)                 -- the bar's empty places move the window, as the old bar does
    call(bf, "RegisterForDrag", "LeftButton")
    if isFn(bf.SetScript) then
      bf:SetScript("OnDragStart", function() o.startMove() end)
      bf:SetScript("OnDragStop", function() o.stopMove() end)
    end
    if bar.bg then call(bar.bg, "SetColorTexture", (Skin().C.hubBar or Skin().C.bar)[1], (Skin().C.hubBar or Skin().C.bar)[2], (Skin().C.hubBar or Skin().C.bar)[3], 1) end
  end
  makeHolder(o, "shelf", o.body, true)
  makeHolder(o, "side", o.body, true)
  makeHolder(o, "sidePage", o.body, true)
  -- (M1-238) the map tools' holder draws NOTHING and has no place of its own: the strip of one line that was under
  -- the map is gone (the owner, 2026-12-17), and the slot's parts (the note mark, coordinates, Floor, Marks, Zoom)
  -- are built on the top bar by HubMapTools.lua itself. The holder stays so the slot is still built, painted LAST in a
  -- paint (after the map's own chips and the coordinates are read) and hidden with the map, as the other slots are.
  makeHolder(o, "mapTools", o.body, false)
  -- a frame of ours that is never shown: with the hub on the map's own foot texts (its note, the pins' key) are its
  -- children, so they draw nowhere; the top bar's note mark says their words (placeMapHub; Win.mapFoot)
  local okQ, quiet = pcall(CreateFrame, "Frame", nil, o.frame)
  if okQ and isTable(quiet) then
    call(quiet, "Hide")
    o.hub.quiet = quiet
  end
  -- the holders that may lie over the map take the mouse before it (the map's picture can be larger than its box)
  local base = (o.marksLevel or 0) + Win.HUB_LEVEL
  for _, k in ipairs(HUB_KEYS) do
    local h = o.hub.holders[k]
    if h then call(h.frame, "SetFrameLevel", base + 10) end
    -- the shelf and the side take the mouse on their empty parts too: a zoomed map's frame reaches under
    -- them, and a click there must not reach the map (review S01a SF2)
    if h and (k == "shelf" or k == "side" or k == "sidePage") then
      call(h.frame, "EnableMouse", true)
      call(h.frame, "EnableMouseWheel", true)     -- the wheel too (it would zoom the map); a slot's own list is above
      if isFn(h.frame.SetScript) then h.frame:SetScript("OnMouseWheel", function() end) end
    end
  end
  return o.hub
end

-- the slot's record, its frame built once into its holder (again when the slot was registered anew) -> rec | nil
local function slotRec(o, key)
  local H = NS.Hub
  local defs = (isTable(H) and isFn(H.slots)) and H.slots() or {}
  local def = defs[key]
  local hub = o.hub
  local rec = hub.slots[key]
  local holder = hub.holders[key]
  if rec and rec.def ~= def then                 -- registered anew (or taken away): the old frame goes
    if rec.frame then call(rec.frame, "Hide") end
    hub.slots[key], rec = nil, nil
  end
  if not def or not holder then
    if holder then call(holder.label, "Show"); if holder.labelBg then call(holder.labelBg, "Show") end end
    return nil
  end
  if not rec then
    rec = { def = def, tries = 0 }
    hub.slots[key] = rec
  end
  if not rec.frame and rec.tries < Win.VIEW_TRIES then
    rec.tries = rec.tries + 1
    local ok, fr = pcall(def.build, holder.frame, isFn(H.host) and H.host() or nil)
    if ok and isTable(fr) then
      rec.frame, rec.err, rec.lw, rec.lh, rec.fresh = fr, nil, nil, nil, true
      if fr ~= holder.frame then
        call(fr, "ClearAllPoints")
        call(fr, "SetAllPoints", holder.frame)
      end
    else
      rec.err = ok and "its build gave no frame" or tostring(fr)
      NS.Panel.sayOnce("the hub's " .. key .. " could not be built: " .. rec.err)
    end
  end
  call(holder.label, rec.frame and "Hide" or "Show")
  if holder.labelBg then call(holder.labelBg, rec.frame and "Hide" or "Show") end
  return rec.frame and rec or nil
end

local function hideSlot(o, key, why)
  local hub = o and o.hub
  if not hub then return end
  local h = hub.holders[key]
  if h then call(h.frame, "Hide") end
  local rec = hub.slots[key]
  if rec and rec.frame and rec.shown then
    rec.shown = false
    if rec.frame ~= (h and h.frame) then call(rec.frame, "Hide") end
    if rec.def and rec.def.hide then
      local ok, err = pcall(rec.def.hide, rec.frame)
      if not ok then rec.err = "hide: " .. tostring(err) end
    end
    rec.hidWhy = why
  end
end

function Win.hideSlots(why)
  if not (w and w.hub) then return 0 end
  for _, k in ipairs(HUB_KEYS) do hideSlot(w, k, why or "hidden") end
  w.hub.sideHolds = false
  return #HUB_KEYS
end

-- one slot shown, laid out at its rectangle's size and painted with what changed (nil: everything)
local function wants(key, d)
  for _, s in ipairs(Win.SLOT_SCOPES[key] or {}) do if d[s] then return true end end
  return false
end
local function paintSlot(key, r, d, env)
  local hub = w.hub
  local h = hub.holders[key]
  if not h then return end
  call(h.frame, "Show")
  local rec = slotRec(w, key)
  if not rec then hub.dirty[key] = nil return end
  local fr = rec.frame
  local again = not rec.shown or rec.fresh
  rec.shown, rec.fresh = true, false
  call(fr, "Show")
  -- (M1-236) laid out again at the same size too once the small face has taken late (the kit's faceEpoch)
  local epoch = Skin().faceEpoch
  -- (M1-241) and when the resize corner came onto or left the shelf (its table then ends short of it)
  local corner = key == "shelf" and tostring(Win.cornerOn()) or nil
  if rec.def.layout and (again or rec.lw ~= r.w or rec.lh ~= r.h or rec.le ~= epoch or rec.lc ~= corner) then
    rec.lw, rec.lh, rec.le, rec.lc = r.w, r.h, epoch, corner
    local ok, err = pcall(rec.def.layout, fr, r.w, r.h)
    if not ok then rec.err = "layout: " .. tostring(err); rec.lw = nil; NS.Panel.sayOnce("the hub's " .. key .. " could not be laid out: " .. tostring(err)) end
  end
  local all = again or hub.dirty[key]
  hub.dirty[key] = nil
  if rec.def.paint and (all or wants(key, d)) then
    rec.paints = (rec.paints or 0) + 1
    local ok, err = pcall(rec.def.paint, fr, (not all) and d or nil, env)
    if not ok then rec.err = "paint: " .. tostring(err); NS.Panel.sayOnce("the hub's " .. key .. " could not be drawn: " .. tostring(err)) end
  end
end

function Win.sideHolds() return w and w.hub and w.hub.sideHolds or false end
-- key "window": the window's own frame (not a holder), with the hub on: the Marks menu, hung from the top bar, ends
-- inside it (WorldMap.lua, M1-238)
function Win.hubHolder(key)
  if key == "window" then return w and hubApplied and w.frame or nil end
  -- (M1-241) "map": the map's box (the handles that put the shelf and the column away lie at its edges)
  if key == "map" then return w and w.mapArea or nil end
  return w and w.hub and w.hub.holders[key] and w.hub.holders[key].frame or nil
end

-- the panel is painted whatever the side holds (its model is the key's, the marker filter's and the tests'); it is
-- shown only while it holds the side rectangle
local function paintSide(r, d, env)
  local hub = w.hub
  local choice = NS.Hub.sideContent(st)
  local was = hub.sideHolds
  panel:Layout(choice and r.w or NS.Hub.SIZE.side, r.h)
  panel:Paint(d, env)
  call(w.side, choice == "panel" and "Show" or "Hide")
  for _, k in ipairs({ "side", "sidePage" }) do
    if k ~= choice then hideSlot(w, k, choice and ("the side holds " .. choice) or "cards hidden") end
  end
  if choice and choice ~= "panel" then
    if was ~= choice then hub.dirty[choice] = true end
    paintSlot(choice, r, d, env)
    if choice == "side" and was ~= choice and not (d.map or d.marks) then Win.syncCardMarks() end
  end
  hub.sideHolds = choice
  Win.view.hubSide = choice
end

-- the rectangles put on the frames (only when the size, the fit or the map's shape changed)
local function placeHub(R)
  local hub = w.hub
  local key = R.bar.w .. "x" .. (R.bar.h + R.side.h) .. ":" .. R.map.w .. "x" .. R.map.h .. ":" .. R.side.w .. ":" .. tostring(R.fit)
    .. ":" .. R.shelf.h .. ":" .. R.bar.h
  hub.R = R
  Win.view.hubRects = R          -- what /candle view prints: the answer of this cut, also when no frame moves
  if hub.key == key then return end
  hub.key = key
  local f, body, top = w.frame, w.body, R.bar.y + R.bar.h
  local function at(fr, r, rel)
    call(fr, "ClearAllPoints")
    if rel == f then call(fr, "SetPoint", "TOPLEFT", f, "TOPLEFT", r.x, -r.y)
    else call(fr, "SetPoint", "TOPLEFT", body, "TOPLEFT", r.x - R.bar.x, -(r.y - top)) end
    call(fr, "SetSize", r.w, r.h)
  end
  call(body, "ClearAllPoints")
  call(body, "SetPoint", "TOPLEFT", f, "TOPLEFT", R.bar.x, -top)
  call(body, "SetPoint", "BOTTOMRIGHT", f, "BOTTOMRIGHT", -R.bar.x, R.bar.x)
  local hs = hub.holders
  if hs.bar then at(hs.bar.frame, R.bar, f) end
  at(w.mapArea, R.map, body)
  if hs.shelf then at(hs.shelf.frame, R.shelf, body) end
  if R.side.w > 0 then
    for _, k in ipairs({ "side", "sidePage" }) do if hs[k] then at(hs[k].frame, R.side, body) end end
    at(w.side, R.side, body)
  end
  -- the map tools' holder: one unit at the bar's foot, drawing nothing (its slot's parts are on the bar itself)
  if hs.mapTools then at(hs.mapTools.frame, { x = R.bar.x, y = R.bar.y + R.bar.h - 1, w = 1, h = 1 }, f) end
end

-- the map in its box (the hub on): the picture as NS.Hub.mapFit says for the fit chosen ("whole": all of it, dark
-- bands; "fill": the box filled, the picture cut by the box), with our map's own shape. The chips over the map (the
-- floor, the boss list) lie over the part of the picture that shows.
local function placeMapHub(r)
  local m, H = w.map, NS.Hub
  local fit = w.hub and w.hub.R and w.hub.R.fit or nil
  -- (M1-241) the column put away cuts the WINDOW at the map's right edge: the map keeps its own box (the wide layout
  -- the column hidden once gave it, which let the map take the room, is gone)
  local function target() return H.mapFit(r.w, r.h, mapRatio(), fit) end
  local want, arg = mapWant()
  if want and w.mapZone ~= want then
    if not m.model then
      local p = target()
      pcall(m.Layout, m, p.w, p.h)
    end
    w.mapZone = want
    pcall(m.Show, m, arg)
    counts.map = counts.map + 1
    w.mergeZoom = 1
  end
  local p = target()                               -- the shape of what is shown now
  local M = NS.Map
  if m.w ~= max(M.MIN_W, p.w) or m.h ~= max(M.MIN_H, p.h) then
    local had = m.model and true or false
    pcall(m.Layout, m, p.w, p.h)
    if had then counts.map = counts.map + 1 end
  end
  call(w.mapHost, "ClearAllPoints")
  call(w.mapHost, "SetPoint", "TOPLEFT", w.mapArea, "TOPLEFT", 0, 0)
  call(w.mapHost, "SetSize", r.w, r.h)
  call(m.frame, "ClearAllPoints")
  call(m.frame, "SetPoint", "TOPLEFT", w.mapHost, "TOPLEFT", p.x, -p.y)
  if w.mapUi then
    local x, y = max(0, p.x), max(0, p.y)
    call(w.mapUi, "ClearAllPoints")
    call(w.mapUi, "SetPoint", "TOPLEFT", w.mapArea, "TOPLEFT", x, -y)
    call(w.mapUi, "SetSize", min(r.w, p.w + min(0, p.x) * 2), min(r.h, p.h + min(0, p.y) * 2))
    -- the map's own foot texts (the note at its bottom left, the pins' key at its bottom right) would lie ON the
    -- map: with the hub on nothing of ours does (the owner, in game, 2026-12-14). They are given to a frame of ours
    -- that is never shown, so CandleMap may show and hide them as it likes and they draw nowhere; their words are
    -- read through Win.mapFoot() and said by the note mark on the top bar (HubMapTools.lua; hub-map-tools.md)
    local host = w.hub and w.hub.quiet or nil
    if host and not w.footHub then
      if m.note then call(m.note, "SetParent", host) end
      if m.legend then call(m.legend, "SetParent", host) end
      w.footHub = true
    end
  end
  Win.view.map = { w = p.w, h = p.h, x = p.x, y = p.y, box = { w = r.w, h = r.h }, fit = fit }
end

-- the old layout's anchors, as build() made them (the switch going off)
local function placeOld(o)
  local Z = Win.SIZE
  call(o.body, "ClearAllPoints")
  call(o.body, "SetPoint", "TOPLEFT", o.bar, "BOTTOMLEFT", 0, 0)
  call(o.body, "SetPoint", "BOTTOMRIGHT", o.statusBar, "TOPRIGHT", 0, 0)
  call(o.mapArea, "ClearAllPoints")
  call(o.mapArea, "SetPoint", "TOPLEFT", o.body, "TOPLEFT", 0, 0)
  call(o.mapArea, "SetPoint", "BOTTOMRIGHT", o.body, "BOTTOMRIGHT", -Z.side, 0)
  call(o.side, "ClearAllPoints")
  call(o.side, "SetPoint", "TOPRIGHT", o.body, "TOPRIGHT", 0, 0)
  call(o.side, "SetPoint", "BOTTOMRIGHT", o.body, "BOTTOMRIGHT", 0, 0)
  call(o.side, "SetWidth", Z.side)
  call(o.side, "Show")
  call(o.mapHost, "ClearAllPoints")
  call(o.mapHost, "SetPoint", "TOPLEFT", o.mapArea, "TOPLEFT", 0, -Z.crumb)
  if o.mapUi and o.map then
    call(o.mapUi, "ClearAllPoints")
    call(o.mapUi, "SetAllPoints", o.map.frame)
  end
  -- the map's foot texts back on CandleMap's own frame and anchors (CandleMap.lua's build), as before the hub
  local m = o.map
  if m and o.footHub then
    if m.note then
      call(m.note, "SetParent", m.frame)
      call(m.note, "ClearAllPoints")
      call(m.note, "SetPoint", "BOTTOMLEFT", m.frame, "BOTTOMLEFT", 6, 4)
      call(m.note, "SetWidth", max(100, (tonumber(m.w) or 200) - 100))
    end
    if m.legend then
      call(m.legend, "SetParent", m.frame)
      call(m.legend, "ClearAllPoints")
      call(m.legend, "SetPoint", "BOTTOMRIGHT", m.clear or m.frame, m.clear and "BOTTOMLEFT" or "BOTTOMRIGHT", -6, 5)
    end
    o.footHub = false
  end
end

-- The map's foot (HubMapTools' seam): its note and the pins' key, whether CandleMap shows each now (shown with
-- words) and the words themselves; the marks' level and the canvas's. hub = true: both are drawn nowhere (children
-- of the hidden frame), and the note mark on the top bar is the one place that says them.
-- -> { note, key, noteShown, keyShown, noteText, keyText, marksLevel, canvasLevel, hub } | nil
function Win.mapFoot()
  if not (w and w.map) then return nil end
  local m = w.map
  local function words(fs)
    if not isTable(fs) then return nil end
    local okS, s = call(fs, "IsShown")
    local okT, t = call(fs, "GetText")
    if okS and s == true and okT and type(t) == "string" and t ~= "" then return t end
    return nil
  end
  local okC, cl = call(m.canvas, "GetFrameLevel")
  local nt, kt = words(m.note), words(m.legend)
  -- the neighbouring zones' marks left out by their cap (Marks.NEAR_CAP): said in the top bar's note
  local nr = Win.view.near
  if isTable(nr) and (tonumber(nr.cut) or 0) > 0 then
    local s = string.format(Win.NEAR_CUT, nr.cut)
    nt = nt and (nt .. "  " .. s) or s
  end
  return { note = m.note, key = m.legend, noteShown = nt ~= nil, keyShown = kt ~= nil, noteText = nt, keyText = kt,
    marksLevel = w.marksLevel, canvasLevel = (okC and type(cl) == "number") and cl or nil, hub = w.footHub == true }
end

local function setBounds(o)
  local f = o.frame
  local _, _, lw, lh, hw, hh = Win.sizeBounds()
  if isFn(f.SetResizeBounds) then pcall(f.SetResizeBounds, f, lw, lh, hw, hh)
  elseif isFn(f.SetMinResize) then pcall(f.SetMinResize, f, lw, lh); if isFn(f.SetMaxResize) then pcall(f.SetMaxResize, f, hw, hh) end end
end

-- The layout the switch asks for, applied to the window o (the built one by default): strata, the old chrome, the
-- holders, the anchors, the size bounds, the size. Popups open are closed first (they were adopted at the old
-- strata). -> the hub on (true) or off
Win.hubLog = { applied = 0, last = "never" }

-- Is the game's own map window shown? Read through WorldMap.lua's adapter (A.shown), behind type() and pcall.
local function gameMapShown()
  local WM = NS.WorldMap
  local A = isTable(WM) and WM.adapter or nil
  if not (isTable(A) and isFn(A.shown)) then return false end
  local ok, v = pcall(A.shown)
  return ok and v == true
end
Win.gameMapShown = gameMapShown

-- The strata (review S01a MF2): with the hub on, Win.STRATA only while the game's map is shown (so the window draws
-- over it, M1-069-D1); else the old strata, below the game's StaticPopup boxes ("are you sure" for Abandon, Release
-- Spirit, invites). Popups stay one step above the window in both. Popups open are adopted again at the new strata.
-- force: set the frames even when nothing changed (the layout applied). -> raised
Win.strataLog = { changes = 0, last = "never" }
function Win.restrata(o, force)
  o = o or w
  if not (o and o.frame) then return false end
  local up = o.hubMode == true and gameMapShown()
  if up == hubRaised and not force then return up end
  if up ~= hubRaised then
    Win.strataLog.changes = Win.strataLog.changes + 1
    Win.strataLog.last = up and "raised over the game's map" or "the old strata"
  end
  hubRaised = up
  local S1, S2 = Win.strataNow()
  call(o.frame, "SetFrameStrata", S1)
  call(o.catcher, "SetFrameStrata", S2)
  call(o.catcher, "SetFrameLevel", 1)
  for _, fr in ipairs({ o.picker or false, o.key or false, o.marksMenu and o.marksMenu.frame or false,
    (o == w and popupCur) and popupCur.frame or false }) do
    if fr then Win.adoptPopup(fr, o.catcher, o.frame) end
  end
  if o == w then liftBox(nil, nil, "restrata") end   -- a lifted box follows the popups' strata (MF4)
  return up
end

-- (S11 review MF4) The top bar's search box over the popup catcher while a popup of the box's own is open (the
-- suggestions list, S14): the catcher and every popup are one strata above the window, so no frame level lifts a
-- child of the window over them. NS.Window.liftSearchBox(box, on): on = true puts the box at the popups' strata
-- (Win.strataNow's second) a level above the catcher's popups, so the player keeps typing with the list open and a
-- click in the box is not "outside"; Win.restrata lifts it again when the strata changes (the game's map shown or
-- hidden); on = false puts back the strata and the level it had before, exactly. One box at a time: lifting another
-- puts the first back. The window's closing puts a lifted box back too. -> true when the box is lifted after the call
lifted = nil                 -- { box, strata, level } (declared with liftBox above Win.restrata)
Win.LIFT_LEVEL = 10          -- above the catcher's own level (its popups are at + 4)
function liftBox(box, on, why)
  if why == "restrata" then
    box, on = lifted and lifted.box or nil, lifted ~= nil
    if not box then return false end
  end
  if on and isTable(box) then
    if lifted and lifted.box ~= box then liftBox(lifted.box, false) end
    if not lifted then
      local okS, st0 = call(box, "GetFrameStrata")
      local okL, lv0 = call(box, "GetFrameLevel")
      lifted = { box = box, strata = okS and st0 or nil, level = okL and lv0 or nil }
    end
    local okC, cl = call(w and w.catcher, "GetFrameLevel")
    call(box, "SetFrameStrata", select(2, Win.strataNow()))
    call(box, "SetFrameLevel", (okC and type(cl) == "number" and cl or 1) + Win.LIFT_LEVEL)
    Win.view.boxLifted = true
    return true
  end
  if not on and lifted and (box == nil or lifted.box == box) then
    local l = lifted
    lifted = nil
    if l.strata then call(l.box, "SetFrameStrata", l.strata) end
    if l.level then call(l.box, "SetFrameLevel", l.level) end
    Win.view.boxLifted = false
  end
  return false
end
-- the public seam: (box, on) only; the window's own calls (restrata, the closing) use liftBox itself
function Win.liftSearchBox(box, on) return liftBox(box, on) end

function Win.applyHub(o)
  o = o or w
  if not (o and o.frame) then return nil end
  local on = hubOn()
  if (o.hubMode == true) == on and o.hubMode ~= nil then return on end
  local live = o == w
  if not live and not on then             -- a build with the hub off: build() made today's window; nothing to undo
    o.hubMode, hubApplied = false, false
    return false
  end
  if live then
    Win.popupClose("the layout changed")
    if Win.marksMenuShown() then Win.marksMenu(false) end
    if st.picker then st:closePicker() end
  end
  -- the switch going off on a view the old bar has no chip for (the wiki's page, bar = false): back to the zone view
  if live and not on and Win.currentView().bar == false then st:setView("zone") end
  o.hubMode = on
  hubApplied = on
  -- the hub off: its pick goes too (the window's job, not each side page's; review of S25, SF2)
  if live and not on and isTable(NS.Hub) and isFn(NS.Hub.selected) and NS.Hub.selected() ~= nil then pcall(NS.Hub.select, nil) end
  Win.hubLog.applied = Win.hubLog.applied + 1
  Win.hubLog.last = on and "the hub's layout" or "the old layout"
  Win.restrata(o, true)
  if on then buildHub(o) end
  -- the resize corner: above every holder with the hub on (its side reaches the corner), as before with it off
  local okL, fl = call(o.frame, "GetFrameLevel")
  local gl = on and ((o.marksLevel or 0) + Win.HUB_LEVEL + Win.GRIP_OVER)
    or o.gripLevel or ((okL and type(fl) == "number") and fl + 20 or nil)
  if o.grip and gl then call(o.grip, "SetFrameLevel", gl) end
  for _, k in ipairs({ "bar", "statusBar", "crumb" }) do call(o[k], on and "Hide" or "Show") end
  -- the old chips over the map, one by one (the frame stays: the floor chip and the boss list are its children too)
  if o.zoomB and on then call(o.zoomB, "Hide") end
  if o.hub then
    for _, k in ipairs(HUB_KEYS) do
      if on then
        if o.hub.holders[k] then call(o.hub.holders[k].frame, "Show") end
      else
        hideSlot(o, k, "the old layout")
      end
    end
    o.hub.key, o.hub.sideHolds = false, false
  end
  if not on then placeOld(o) end
  setBounds(o)
  if live then
    o.mapZone = false                     -- the map laid out again in its new place
    Win.applyPlace(o)
    markAll()
    if shown() then paint() end
    -- S01b: the keyboard follows the layout (taken with the hub on, given back when it goes off)
    if shown() and (on or o.keyFrame) then pcall(Win.takeKeys, o) end
  end
  return on
end

-- the hub's own news reach the window here (handed to Hub.host at the build)
function Win.slotDirty(key)
  if not (w and w.hub and hubApplied) then return false end
  if key == "side" then w.hub.dirty.side, w.hub.dirty.sidePage = true, true
  elseif type(key) == "string" then w.hub.dirty[key] = true end
  dirty.hub = true                        -- a scope of the window's own: a paint runs for the slots
  if shown() and not holdPaint then paint() end
  return true
end

-- Map bookmarks contain IDs, choices and coordinates. Never retain the
-- current quest, shelf rows, widgets, tile sets, or callbacks in history.
do
  local function slot(key)
    local rec = w.hub and w.hub.slots[key]
    return rec and rec.frame
  end
  local function values(t)
    local out = {}
    for k, v in pairs(t or {}) do
      if type(v) == "number" or type(v) == "string" or type(v) == "boolean" then out[k] = v end
    end
    return out
  end
  local function selection(row)
    if not row then return end
    local p = { kind = row.kind, id = row.id, name = row.name, variant = row.variant,
      layer = row.layer, inkKind = row.inkKind, boss = row.boss }
    if row.link then p.link = values(row.link) end
    if row.origin then p.origin = values(row.origin) end
    local at = row.at
    if row.kind == "node" and row.profId then
      p.profId, p.type = row.profId, row.type
      p.objects = row.objects and values(row.objects) or { row.id }
    elseif at and at.points and #at.points == 1 then
      p.at = { zone = at.zone, points = { values(at.points[1]) } }
    end
    return p
  end

  function Win.saveMap()
    local H, m = NS.Hub, w.map
    local from = m and m.enteringFrom
    if from then m = from end
    local a, art = st:artNow(), m and m.art
    local b = { zone = st.zone, sel = st.sel, open = st.open, boxOff = st.boxOff, chainAll = st.chainAll,
      filterName = st.filterName, filter = false, tab = H.tab(), pick = selection(H.selected()),
      art = a and a.art, floor = a and a.floor }
    if st.filter then
      local f = st.filter
      b.filter = values(f)
      b.filter.keys, b.filter.ids = values(f.keys), f.ids and values(f.ids)
      b.filter.before = f.before and values(f.before)
    end
    if st.instance then
      b.instance = values(st.instance)
      b.instance.floors = {}
      for i, floor in ipairs(st.instance.floors) do b.instance.floors[i] = values(floor) end
    end
    if m then
      b.zoom, b.cx, b.cy = m.zoom, m.cx, m.cy
      if art and art.cave then b.cave = { id = art.art, floor = art.floor, back = values(art.returnTo) }
      elseif not art then b.map = m.mapID end
      -- The continent and the zone just below it can share one list.
      -- Inserting the continent first saves the zone as a separate visit.
      if from and from.parent and b.zone ~= "m" .. from.parent then
        local e = NS.Wiki.current()
        if e and e.kind == H.KIND and e.id == b.zone and not e.variant then
          local camera = NS.Wiki.visit().listCamera
          if camera then
            b.map, b.zoom, b.cx, b.cy = camera.map, camera.zoom, camera.cx, camera.cy
          else
            b.map, b.zoom, b.cx, b.cy = tonumber(b.zone:match("^m(%d+)$")), 1, .5, .5
          end
        end
      end
    end
    if NS.HubShelf then b.shelf = NS.HubShelf.bookmark(slot("shelf"), values) end
    local cards = NS.HubCards and NS.HubCards.viewOf(slot("side"))
    if cards then
      b.cards = { off = cards.off, query = cards.query, folds = values(cards.searchFolds), chip = NS.HubCardsData.chip() }
    end
    if b.pick and NS.HubSidePage then b.detail = NS.HubSidePage.bookmark(slot("sidePage"), values) end
    if b.open and NS.HubSidePage then b.compact = NS.HubSidePage.questBookmark(st.onQuestBack) end
    return b
  end

  local function prepare(b)
    local H, p = NS.Hub
    -- Rehydrate a fresh selection. Spawn lists stay out of the bookmark.
    if b.pick then
      p = {}
      for k, v in pairs(b.pick) do p[k] = v end
    end
    H.setTab(b.tab)
    if b.shelf then NS.HubShelf.restore(slot("shelf"), b.shelf) end
    local cards = NS.HubCards and NS.HubCards.viewOf(slot("side"))
    if b.cards and cards then
      NS.HubCardsData.setChip(b.cards.chip)
      if cards.find then
        call(cards.find.box, "SetText", b.cards.query or "")
        cards.find.shownText(b.cards.query or "")
      end
      cards.query, cards.off, cards.searchFolds = b.cards.query, b.cards.off, values(b.cards.folds)   -- (M1-226) a copy
    end
    local active = H.selected()
    if active and p and st.zone == b.zone and active.kind == p.kind and active.id == p.id and active.variant == p.variant then
      p = active
    elseif p and p.objects and NS.HubTabProfsData then
      p.at = NS.HubTabProfsData.nodeAt(p.profId, b.zone, p.objects)
      if not p.at then p = nil end
    elseif p and p.kind == "creature" and NS.HubShelfData then
      local localRow = NS.HubShelfData.creatureAt(p.id, b.zone)
      if localRow then p.at = localRow.at end
    end
    if p and b.detail then NS.HubSidePage.restore(slot("sidePage"), b.detail) end
    if p and p.layer and NS.HubPicks and NS.HubPicks.showLayer({ zone = b.zone, layer = p.layer }) then return end
    H.select(p)
  end

  function Win.restoreMap(b)
    if not zoneRec(b.zone, Win.env()) then return false end
    holdPaint = true
    local ok, err = pcall(prepare, b)
    holdPaint = false
    if not ok then error(err) end
    local m = w.map
    if m and (m.art and m.art.cave or (b.map and b.map ~= m.mapID)) then w.mapZone = false end
    -- Two visits can show the same quest, one opened directly, the other
    -- from a compact detail. Discard only a return owned by that detail.
    local back
    if b.compact then back = NS.HubSidePage.questReturn(slot("sidePage"), b.compact, b.zone)
    elseif NS.HubSidePage and NS.HubSidePage.questBookmark(st.onQuestBack) then back = false end
    if not st:resumeMap(b, back) or not m then return false end
    if b.cave then
      local back = b.cave.back
      m:SetView(back.zoom, back.cx, back.cy, "zoom")
      local zone = m.model.terrain or m.model.land
      for _, area in ipairs(zone and zone.areas or {}) do
        local art = NS.Terrain.caveArt(area, 1, back)
        if art.art == b.cave.id then
          m:Show(NS.Terrain.caveArt(area, min(b.cave.floor, art.floors), back), true)
          Win.onView("map")
          break
        end
      end
    elseif b.map and b.map ~= m.mapID then
      m:Show(b.map)
      Win.onView("map")
    end
    if b.zoom then m:SetView(b.zoom, b.cx, b.cy, "zoom") end
    return true
  end
end

-- the host (the plan's 3.3.1), handed in once the window is built, and the switch heard; Hub.lua loads after this file
local hubHeard = false
local function hearHub()
  local H = NS.Hub
  if hubHeard or not (isTable(H) and isFn(H.host) and isFn(H.listen)) then return end
  hubHeard = true
  H.host({
    state = st,
    env = function() return Win.env() end,
    view = function() return Win.currentView().key end,
    showView = function(key) return Win.showView(key) end,
    openZone = function(key, at) return Win.openZone(key, at) end,
    ensureZone = Win.ensureZone,
    battleground = function() return w.map and w.map.model and w.map.model.battleground end,
    enterBattleground = function(id)
      local bg = w.map and w.map.model and w.map.model.battleground
      if bg and bg.id == id then w.map:enterMap(id) end
    end,
    restoreBattlegroundMap = function(parent)
      if not w.map then return end
      if parent and not NS.Map.battleground[parent] then return end
      local _, zone = mapWant()
      w.map:Show(parent or zone)
      Win.onView("map")
    end,
    caveBack = Win.caveBack,
    saveMap = Win.saveMap, restoreMap = Win.restoreMap,
    show = function() return Win.toggle(true) end,
    shown = function() return shown() end,
    dirty = function(key) return Win.slotDirty(key) end,
  })
  H.listen(function(why)
    if why == "where" and w and (w.hubMode == true) ~= hubOn() then Win.applyHub(w) end
  end)
  -- the shelf folded or opened: the hub laid out again (the map takes the room), at once when shown
  local HS = NS.HubShelf
  if isTable(HS) and isFn(HS.onShut) then
    HS.onShut(function()
      if not (w and hubApplied) then return end
      Win.hubLog.shut = (Win.hubLog.shut or 0) + 1
      mark({ map = true, chrome = true })
      if shown() and not holdPaint then paint() end
    end)
  end
  -- (M1-241) /candle reset clears the two parts' saved values: an open window takes its whole size back at once
  if isFn(NS.onReset) then
    NS.onReset(function()
      if not (w and hubApplied) then return end
      Win.hubLog.reset = (Win.hubLog.reset or 0) + 1
      mark({ map = true, chrome = true, list = true })
      if shown() and not holdPaint then paint() end
    end)
  end
end
Win.hearHub = hearHub

---------------------------------------------------------------------------------------------------------------
-- Escape, opening and closing with the hub on (S01b, M1-084; notes/hub-open-close.md). NOT SEEN IN GAME.
-- Escape is ONE order, Win.escape: an open popup first, then the window. It comes the old way, through the stand-in
-- frame in UISpecialFrames (the game hides it on Escape; its OnHide runs Win.escape), in every state but ONE: while
-- the game's own map is shown behind our window, the game would close its map in the same press (the plan's R2), so
-- then, and only then, a small frame of ours (the key frame, a child of the window) takes the keyboard and keeps
-- Escape (review S01b SF2, the coordinator's call).
-- The rule that keeps the player able to move (review S01b MF1): the key frame is SHOWN only while it passes every
-- key on. Its keyboard is switched on once, when it is made (out of combat), and never switched again; taking and
-- giving the keyboard is showing and hiding it (our own frame: no protected call). It is shown only after
-- SetPropagateKeyboardInput(true) ran without an error, out of combat. The one press it keeps is an Escape that
-- closes something of ours: the same handler then hides it, so it never stays shown with keys kept, and nothing is
-- left for a later frame to undo. A fight starting hides it (PLAYER_REGEN_DISABLED); in a fight it is never shown.
-- Win.TAKE_KEYS = false switches the key frame off altogether: Escape then closes ours and the game's map together.
-- An edit box of ours that has the keyboard answers Escape itself (its own OnEscapePressed), before any of this.
-- With the hub off nothing here runs: no key frame is made.
---------------------------------------------------------------------------------------------------------------

Win.TAKE_KEYS = true
Win.keyLog = { taken = 0, notTaken = 0, escapes = 0, popups = 0, closes = 0, passed = 0, combat = 0, refusedEsc = 0,
  given = 0, last = "never" }

local function inCombat()
  local f = rawget(_G, "InCombatLockdown")
  if not isFn(f) then return false end
  local ok, v = pcall(f)
  return ok and v == true
end
Win.inCombat = inCombat

-- Is one of the game's own "are you sure" boxes shown (Abandon's, Release Spirit, an invite)? Read only, behind
-- type() and pcall: StaticPopup_Visible is not asked (it needs a kind); the game's frames StaticPopup1 to 4 are read.
-- Then Escape is the game's: we keep nothing (review S01b SF3).
function Win.gameBoxShown()
  -- each name written out (noauto_test: no global looked up by a computed key)
  local boxes = { { "StaticPopup1", rawget(_G, "StaticPopup1") }, { "StaticPopup2", rawget(_G, "StaticPopup2") },
    { "StaticPopup3", rawget(_G, "StaticPopup3") }, { "StaticPopup4", rawget(_G, "StaticPopup4") } }
  for _, nb in ipairs(boxes) do
    local fr = nb[2]
    if isTable(fr) and isFn(fr.IsShown) then
      local ok, v = pcall(fr.IsShown, fr)
      if ok and v == true then return nb[1] end
    end
  end
  return nil
end

-- ONE Escape, whichever way it came (the stand-in frame hidden by the game, or the key frame): an open popup first
-- (the popup open, the Marks menu, the zone list), else the window closes. -> "popup" | "window" | "nothing"
function Win.escape(how)
  if not shown() then return "nothing" end
  Win.keyLog.escapes = Win.keyLog.escapes + 1
  if st.picker or Win.marksMenuShown() or Win.popupShown() then   -- a popup first (the Marks menu too, review MT7)
    Win.popupLog.escape = Win.popupLog.escape + 1
    Win.popupClose("escape")
    Win.marksMenu(false)
    st:closePicker()
    Win.keyLog.popups = Win.keyLog.popups + 1
    Win.keyLog.last = "a popup closed (" .. tostring(how or "?") .. ")"
    return "popup"
  end
  Win.keyLog.closes = Win.keyLog.closes + 1
  Win.keyLog.last = "the window closed (" .. tostring(how or "?") .. ")"
  Win.toggle(false)
  return shown() and "nothing" or "window"
end

local function keyShown(o)
  local kf = o and o.keyFrame
  if not isTable(kf) then return false end
  local ok, v = call(kf, "IsShown")
  return ok and v == true
end

-- give the keyboard back: the key frame hidden (our own frame; allowed in a fight). -> it was shown
local function giveKeys(o, why)
  o = o or w
  if not (o and isTable(o.keyFrame)) then return false end
  local was = keyShown(o)
  call(o.keyFrame, "Hide")
  o.keysOn = false
  if was then
    Win.keyLog.given = Win.keyLog.given + 1
    Win.keyLog.last = "given back: " .. tostring(why or "?")
  end
  return was
end
Win.giveKeys = giveKeys

-- the key frame's handler. Every key but Escape is passed on, first, before anything is decided. Escape is kept only
-- out of combat, with no game box shown, and only when Win.escape closed something of ours; the frame then hides in
-- the same press. Anything else (an error, nothing to close, a fight) passes Escape on. -> true when the key was kept
function Win.onKey(fr, key)
  local fight = inCombat()
  if not fight then call(fr, "SetPropagateKeyboardInput", true) end   -- 1. passed on, before anything else
  if key ~= "ESCAPE" then Win.keyLog.passed = Win.keyLog.passed + 1 return false end
  if fight then Win.keyLog.combat = Win.keyLog.combat + 1 giveKeys(w, "a key in a fight") return false end
  if not (w and fr == w.keyFrame and w.hubMode == true) then return false end
  if Win.gameBoxShown() then Win.keyLog.refusedEsc = Win.keyLog.refusedEsc + 1 return false end   -- the game's box
  local okE, did = pcall(Win.escape, "the Escape key")
  if not okE or (did ~= "popup" and did ~= "window") then
    if not okE and isFn(NS.caught) then NS.caught("the window's Escape", did) end
    return false                                                    -- nothing of ours closed: Escape goes on
  end
  -- 2. kept: this press only, and the frame that kept it hides in the same press (nothing left kept for later)
  local okK = call(fr, "SetPropagateKeyboardInput", false)
  if okK ~= true then return false end
  giveKeys(w, did == "popup" and "Escape closed a popup" or "Escape closed the window")
  if keyShown(w) then call(fr, "SetPropagateKeyboardInput", true) return false end   -- could not hide: pass it on
  if did == "popup" and isFn(NS.after) then
    -- taken again a moment later, through the same safe way (passed on first, then shown); if this never runs, the
    -- keyboard simply stays with the game and Escape is the old one
    NS.after(0, function() pcall(Win.takeKeys) end)
  end
  return true
end

-- Take the keyboard (show the key frame) only when: the switch Win.TAKE_KEYS, the hub's layout, the window shown, the
-- game's map shown behind it, out of combat, and SetPropagateKeyboardInput(true) ran without an error. Else it is
-- given back (hidden). Fail-safe: no pass-on function, or one that errors, means no keyboard. -> taken
function Win.takeKeys(o)
  o = o or w
  if not (o and isTable(o.frame)) then return false end
  local okS, isShown = call(o.frame, "IsShown")
  local want = Win.TAKE_KEYS == true and o.hubMode == true and okS and isShown == true and gameMapShown()
  if not want then giveKeys(o, "not needed (the game's map is not shown)") return false end
  if inCombat() then
    Win.keyLog.notTaken = Win.keyLog.notTaken + 1
    Win.keyLog.last = "not taken: in combat (Escape closes it the old way)"
    giveKeys(o, "in combat")
    return false
  end
  local kf = o.keyFrame
  if not isTable(kf) then
    if not isFn(CreateFrame) then return false end
    local okF, made = pcall(CreateFrame, "Frame", nil, o.frame)
    if not (okF and isTable(made)) then return false end
    kf = made
    call(kf, "Hide")
    call(kf, "SetAllPoints", o.frame)
    o.keyFrame = kf
    if not (isFn(kf.SetPropagateKeyboardInput) and isFn(kf.EnableKeyboard) and isFn(kf.SetScript)) then
      o.keyBroken = "the client offers no SetPropagateKeyboardInput / EnableKeyboard"
    else
      local okP = call(kf, "SetPropagateKeyboardInput", true)
      local okK = okP == true and call(kf, "EnableKeyboard", true)
      local okC = okK == true and pcall(kf.SetScript, kf, "OnKeyDown", function(me, key)
        local ok, err = pcall(Win.onKey, me, key)
        if not ok then
          call(me, "Hide")                                   -- a fault: the keyboard back to the game
          if isFn(NS.caught) then NS.caught("the window's keys", err) end
        end
      end)
      if not okC then o.keyBroken = "the key frame could not be set up" end
    end
  end
  if o.keyBroken then
    Win.keyLog.notTaken = Win.keyLog.notTaken + 1
    Win.keyLog.last = "not taken: " .. o.keyBroken
    return false
  end
  local okP = call(kf, "SetPropagateKeyboardInput", true)       -- passed on FIRST, then shown
  if okP ~= true then
    Win.keyLog.notTaken = Win.keyLog.notTaken + 1
    Win.keyLog.last = "not taken: the client refused to pass keys on"
    giveKeys(o, "refused")
    return false
  end
  if not keyShown(o) then Win.keyLog.taken = Win.keyLog.taken + 1 end
  call(kf, "Show")
  o.keysOn = keyShown(o)
  if o.keysOn then Win.keyLog.last = "taken: the game's map is shown behind the window" end
  return o.keysOn
end
function Win.keysTaken() return w ~= nil and keyShown(w) end

-- a fight starting gives the keyboard back at once (the key frame hidden; no protected call); a fight ending takes it
-- again when it is wanted (review S01b MF1, N1). With the hub off: nothing (no key frame is ever made).
if isFn(NS.on) then
  pcall(NS.on, "PLAYER_REGEN_DISABLED", function() if w and w.keyFrame then giveKeys(w, "a fight started") end end)
  pcall(NS.on, "PLAYER_REGEN_ENABLED", function() if w and w.hubMode == true and shown() then pcall(Win.takeKeys, w) end end)
end

-- What /candle view adds while the hub is on (S01b): the rectangles, what the side holds, the keyboard, Escape.
function Win.hubLines()
  if not (w and (hubApplied or hubOn())) then return {} end
  local out = {}
  local R = Win.view.hubRects
  local function box(r) return isTable(r) and (floor(r.x + 0.5) .. "," .. floor(r.y + 0.5) .. " " .. floor(r.w + 0.5) .. " x " .. floor(r.h + 0.5)) or "none" end
  out[#out + 1] = "hub: switch " .. (hubOn() and "on" or "off") .. ", layout " .. (hubApplied and "applied" or "not applied (the next open)")
    .. ", strata " .. (Win.strataNow()) .. (hubRaised and " (raised: the game's map is shown)" or "")
  if isTable(R) then
    out[#out + 1] = "hub boxes: bar " .. box(R.bar) .. "; map " .. box(R.map) .. "; shelf " .. (R.shelfShut and "put away" or box(R.shelf))
      .. "; side " .. (R.sideHidden and "put away" or box(R.side)) .. (R.fit and ("; fit " .. tostring(R.fit)) or "")
    -- (M1-241) the window cut at the map's edge: its size now and the whole one's
    if isTable(R.win) and isTable(R.full) then
      out[#out + 1] = "hub window: " .. floor(R.win.w + 0.5) .. " x " .. floor(R.win.h + 0.5)
        .. ((R.win.w ~= R.full.w or R.win.h ~= R.full.h) and (" (cut; whole " .. R.full.w .. " x " .. R.full.h .. ")") or " (whole)")
        .. ((tonumber(R.band) or 0) > 0 and ("; " .. R.band .. " of ground beside the map (the top bar's least)") or "")
        .. "; the corner " .. (Win.view.grip == false and "hidden" or "shown") .. "; cuts " .. Win.cutLog.cuts
        .. ", moved onto the screen " .. Win.cutLog.moved .. ((Win.cutLog.refused or 0) > 0 and (", sizes refused " .. Win.cutLog.refused .. " (" .. tostring(Win.cutLog.lastRefused) .. ")") or "")
    end
  else
    out[#out + 1] = "hub boxes: not cut yet (the window has not been painted with the hub on)"
  end
  local slots, defs = {}, {}
  local H = NS.Hub
  if isTable(H) and isFn(H.slots) then local ok, d = pcall(H.slots) if ok and isTable(d) then defs = d end end
  for _, k in ipairs(HUB_KEYS) do
    local rec = w.hub and w.hub.slots[k]
    slots[#slots + 1] = k .. " " .. (not defs[k] and "not registered" or (rec and rec.frame) and ((rec.shown and "shown" or "hidden")
      .. (rec.err and (", error " .. tostring(rec.err)) or "")) or "not built")
  end
  local sel = isTable(H) and isFn(H.selected) and H.selected() or nil
  out[#out + 1] = "hub side: holds " .. tostring(w.hub and w.hub.sideHolds or "nothing (closed)")
    .. (st.open and (", quest " .. tostring(st.sel)) or "") .. (isTable(sel) and (", picked " .. tostring(sel.kind) .. " " .. tostring(sel.id)) or "")
    .. "; where " .. tostring(isTable(H) and isFn(H.where) and H.where() or "?") .. "; slots: " .. table.concat(slots, "; ")
  local k = Win.keyLog
  out[#out + 1] = "hub keys: keyboard taken " .. (Win.keysTaken() and "yes" or "no") .. (Win.TAKE_KEYS and "" or " (switched off: Win.TAKE_KEYS)")
    .. " (only over the game's map; taken " .. k.taken .. ", given back " .. k.given .. ", not taken " .. k.notTaken
    .. ", Escape left to a game box " .. k.refusedEsc
    .. "); Escape " .. k.escapes .. " (popups " .. k.popups .. ", closes " .. k.closes .. "), keys passed on " .. k.passed
    .. ", in combat " .. k.combat .. "; last: " .. k.last
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The coordinates in the status line: the cursor's over the part of the map shown, the character's on the map shown
-- (0 to 100, one decimal); read by the character's ticker. The text is set only when it changed.
---------------------------------------------------------------------------------------------------------------

local function oneDec(v) return string.format("%.1f", floor(v * 1000 + 0.5) / 10) end

-- Is the cursor on the map itself (review W7: a chip, a popup or another window over it is not the map)? The game's
-- mouse focus (GetMouseFoci, else GetMouseFocus, behind type() and pcall) must be the map's frame or a frame of
-- it (the canvas, a mark, a layer's frame). -> on, how ("GetMouseFoci" | "GetMouseFocus" | "not probed": neither
-- answered, the cursor's place alone decides as before)
function Win.focusOnMap()
  if not (w and w.map and isTable(w.map.frame)) then return false, "no map" end
  local top, how
  local foci = rawget(_G, "GetMouseFoci")
  if isFn(foci) then
    local ok, t = pcall(foci)
    if ok and isTable(t) then top, how = t[1], "GetMouseFoci" end
  end
  if not how then
    local one = rawget(_G, "GetMouseFocus")
    if isFn(one) then
      local ok, fr = pcall(one)
      if ok then top, how = fr, "GetMouseFocus" end
    end
  end
  if not how then return true, "not probed" end
  local target = w.map.frame
  for _ = 1, 30 do
    if not isTable(top) then return false, how end
    if top == target then return true, how end
    if not isFn(top.GetParent) then return false, how end
    local okP, p = pcall(top.GetParent, top)
    if not okP or p == top then return false, how end
    top = p
  end
  return false, how
end

function Win.placeCoords()
  if not (w and w.coords) then return end
  local cx, cy
  local onMap, focusHow = false, "window closed"
  if shown() then
    if not Win.zoneShown() then onMap, focusHow = false, "another view: no map"
    elseif st.picker or Win.marksMenuShown() or Win.popupShown() then onMap, focusHow = false, "a popup is open"
    else onMap, focusHow = Win.focusOnMap() end
  end
  -- an art map (a dungeon's own tiles) has no coordinates the game knows: none are shown on it
  if onMap and Win.artShown() then onMap, focusHow = false, "an art map: no coordinates" end
  if onMap and w.map and isFn(w.map.CursorAt) then
    local ok, a, b = pcall(w.map.CursorAt, w.map)
    if ok and type(a) == "number" then cx, cy = a, b end
  end
  Win.corpseHover(cx, cy)
  local you = Win.view.you
  local parts = {}
  if cx then parts[#parts + 1] = "Cursor " .. oneDec(cx) .. ", " .. oneDec(cy) end
  if isTable(you) and you.shown and type(you.x) == "number" then parts[#parts + 1] = "You " .. oneDec(you.x) .. ", " .. oneDec(you.y) end
  local text = table.concat(parts, "   \194\183   ")
  if text ~= w.coordsText then
    w.coordsText = text
    call(w.coords, "SetText", text)
  end
  -- A pin can take the mouse from the canvas. Require the game's focus check here:
  -- a point alone could be behind an unrelated window.
  if w.map and not w.map.over and isFn(w.map.pollHover) then
    w.map:pollHover(focusHow ~= "not probed" and cx or nil, cy, true)
  end
  Win.view.coords = { cursor = cx and { cx * 100, cy * 100 } or nil,
    you = (isTable(you) and you.shown and type(you.x) == "number") and { you.x * 100, you.y * 100 } or nil, text = text,
    focus = focusHow }
end

---------------------------------------------------------------------------------------------------------------
-- The game's own map (WAYBACK's call in WorldMap.lua): the button shows only when it exists; the button's own click
-- makes the call (build) and hands the answer here
---------------------------------------------------------------------------------------------------------------

local gameLog = { clicks = 0, last = "not pressed yet" }
function Win.hasGameMap() return isTable(NS.WorldMap) and type(NS.WorldMap.openGame) == "function" end
function Win.gameMapAnswer(owner, ok, r, why)
  gameLog.clicks = gameLog.clicks + 1
  if not ok then
    gameLog.last, gameLog.why = "raised: " .. tostring(r), "That did not work: " .. tostring(r)
  elseif r == false then
    gameLog.last, gameLog.why = "refused: " .. tostring(why), tostring(why or "The game did not open its map.")
  else
    gameLog.last, gameLog.why = "opened", nil
  end
  if owner and gameLog.why then tip(owner, Win.gameMapTip()) end
  return ok and r ~= false
end
function Win.gameMapTip()
  local C = Skin().C
  local t = { { text = "The game's own map" },
    { text = "Opens the game's map window (the M key opens Candle while that switch is on).", colour = C.dim } }
  if gameLog.why then t[#t + 1] = { text = gameLog.why, colour = Skin().colour("red") } end
  return t
end
function Win.gameMapLog() return gameLog end

---------------------------------------------------------------------------------------------------------------
-- The dungeon's map (DUNGEON's NS.Dungeon.here()): on a fresh open and on the follow after a zone change
---------------------------------------------------------------------------------------------------------------

local dungeonLog = "not asked yet"
function Win.dungeonHere()
  local D = NS.Dungeon
  if not (isTable(D) and isFn(D.here)) then dungeonLog = "NS.Dungeon.here is not there" return nil end
  local ok, t = pcall(D.here)
  if not ok then dungeonLog = "here() raised: " .. tostring(t) return nil end
  if not isTable(t) or type(t.map) ~= "number" then dungeonLog = "here() answered " .. tostring(t) return nil end
  dungeonLog = "here() answered map " .. t.map .. " (" .. tostring(t.name) .. "), " .. (isTable(t.floors) and #t.floors or 0) .. " floors"
  return t
end
-- The client's own map tiles of the original dungeons (Dungeon.lua's art, 2026-11-20): every call optional (a test's
-- stand-in NS.Dungeon may have only here()), through pcall
local function dungeonCall(name, ...)
  local D = NS.Dungeon
  if not (isTable(D) and isFn(D[name])) then return nil end
  local ok, v = pcall(D[name], ...)
  if ok then return v end
  return nil
end
function Win.artInfo(zoneKey) return dungeonCall("artFor", zoneKey) end
-- plain words for a dungeon new in Forever whose map cannot be drawn (Dungeon.piecesWhy), or nil
function Win.noMapWhy(zoneKey) return dungeonCall("piecesWhy", zoneKey) end

-- the entrance as a quiet note on an art map seen from outside (the zone's record; no click: an art map has no zones)
local function entranceNote(zoneKey)
  local z = zoneKey and zoneRec(zoneKey, Win.env()) or nil
  local e = z and isTable(z.entrance) and z.entrance or nil
  if not (e and type(e.map) == "number" and type(e.x) == "number" and type(e.y) == "number") then return nil end
  local name = mapName(e.map, Win.env())
  if not name then return nil end
  return string.format("Entrance: %s %.1f, %.1f", name, e.x, e.y)
end

-- what CandleMap draws for an art and floor (inside: no entrance note), or nil when the client lacks its tiles
function Win.artMap(key, floorI, zoneKey, inside)
  local desc = dungeonCall("artMap", key, floorI, zoneKey)
  if not isTable(desc) then return nil end
  if not inside then desc.note = entranceNote(zoneKey) end
  return desc
end

-- CandleMap's opts.art: a zone key that has art, drawn at the floor last chosen for it (any Show of a key: Up, history)
function Win.artFor(zoneKey)
  local info = Win.artInfo(zoneKey)
  if not isTable(info) or type(info.key) ~= "string" then return nil end
  local ins = isTable(st.instance) and st.instance or nil
  return Win.artMap(info.key, st:artFloor(info.key, info.floors), zoneKey, ins and ins.art == info.key or false)
end

-- The quests that want each boss of the NEW dungeon shown (ticket P2-054): { [encounter number] = { { id, name } } }
-- from the one marks model (Marks.bossQuests: the same layers and tracked rule as every mark). Kept while nothing
-- it is built from moved. zoneKey: the dungeon's zone
local bossQuestKeep = { key = false, value = false }
function Win.bossQuests(zoneKey)
  local Mk, D = NS.Marks, NS.Dungeon
  if not (type(zoneKey) == "string" and isTable(Mk) and isFn(Mk.bossQuests) and isTable(D) and isFn(D.questBosses)) then return nil end
  local okT, ties = pcall(D.questBosses, zoneKey)
  if not (okT and isTable(ties)) then return nil end
  local on = layers()
  local open = (st.open and type(st.sel) == "number") and st.sel or nil
  local ver = envVersion()
  local key = ver and table.concat({ ver, zoneKey, layersKey(on), tostring(open) }, ";") or false
  if key and key == bossQuestKeep.key and bossQuestKeep.value then return bossQuestKeep.value end
  local okB, t = pcall(Mk.bossQuests, zoneKey, Win.env(), { ties = ties, layers = on, open = open })
  t = okB and isTable(t) and t or nil
  bossQuestKeep.key, bossQuestKeep.value = key, t or false
  return t
end

-- the art the map shows now, or nil
function Win.artShown()
  if not (w and w.map and isFn(w.map.Art)) then return nil end
  local ok, a = pcall(w.map.Art, w.map)
  return ok and isTable(a) and a or nil
end
-- the map shows the zone's own art (a dungeon zone picked)
function Win.artOfZone()
  local a = Win.artShown()
  return a ~= nil and a.zoneKey == st.zone
end

---------------------------------------------------------------------------------------------------------------
-- The boss list beside a dungeon's map (ticket P2-050; Dungeon.bossList is its content, Dungeon.BOSS its measures).
-- A box of ours on the frame of the map's chips, normally at the left edge under the floor and zoom chips
-- and ending ABOVE the room of the caption and the entrance note at the map's foot; over a dungeon with no map it
-- ends above the words in the map's middle. It takes no mouse: the map under it keeps its clicks. Names that do
-- not fit are counted in a last line. Every line has the box's own width (no text is placed by an estimated
-- width); a name too long for it is cut by the game.
--   NS.Window.bossRow(id)   the line of the boss with that encounter number -> { id, name, fs } | nil (the later
--                           tickets light a boss's mark from it)
--   Win.view.bosses         what is drawn: { key, map, names, shown, more, foot, top, bottom, limit, w } | nil
---------------------------------------------------------------------------------------------------------------

-- the dungeon whose map (or whose "no map" words) the window shows -> a zone key or a piece map's art key | nil
local function bossKey()
  if not (w and w.map and isTable(w.map.model)) or not Win.zoneShown() then return nil end
  local art = Win.artShown()
  if art then return art.zoneKey or art.art end
  local okC, _, key = pcall(w.map.Current, w.map)
  return okC and type(key) == "string" and key or nil
end

local function bossBuild()
  if w.bossBox or not w.mapUi then return w.bossBox end
  local K, C = Skin(), Skin().C
  local ok, box = pcall(CreateFrame, "Frame", nil, w.mapUi)
  if not ok or not isTable(box) then return nil end
  call(box, "EnableMouse", false)
  call(box, "Hide")
  local o = { frame = box, rows = {} }
  o.bg = K.rect(box, C.bar, "BACKGROUND", nil, 0.85)
  o.head = K.text(box, "small", C.gold)
  o.more = K.text(box, "small", C.dim)
  o.foot = K.text(box, "small", C.dim)
  call(o.foot, "SetWordWrap", true)
  call(o.foot, "SetNonSpaceWrap", false)
  call(o.foot, "SetMaxLines", 3)
  call(o.foot, "SetJustifyV", "TOP")
  w.bossBox = o
  return o
end

local function bossHide()
  if w and w.bossBox then call(w.bossBox.frame, "Hide") end
  if w then w.bossRows = nil end
  Win.view.bosses = nil
end

function Win.paintBosses()
  if not w then return end
  -- (S26) the hub's layout applied: the bosses are the shelf's Bosses tab under the map (HubShelfData), so the box over
  -- the map is not drawn (and never built: a box made before the switch is only hidden). The hub off: as before
  if hubApplied then return bossHide() end
  local D = NS.Dungeon
  local key = bossKey()
  local art = key and Win.artShown()
  local list = key and dungeonCall("bossList", key, art) or nil
  if not (isTable(list) and isTable(D) and isTable(D.BOSS) and isFn(D.bossFit)) then return bossHide() end
  local B, m = D.BOSS, w.map
  local mapH = tonumber(m.h) or 0
  local empty = m.model.kind ~= "map"
  -- where the list must end: above the caption's room at the map's foot, or above the words in an empty map's middle
  local limit = empty and floor(mapH / 2) - 28 or mapH - B.foot
  local shownN, more, height = D.bossFit(#list.rows, limit - B.top, list.foot ~= nil)
  local o = shownN > 0 and bossBuild() or nil
  if not o then return bossHide() end
  local box, inner = o.frame, B.w - 2 * B.pad
  call(box, "ClearAllPoints")
  -- a map narrower than its room leaves a dark band at each side: when the band holds the whole box, the box goes
  -- there and covers nothing of the map; else it lies over the map's left edge
  local band = isTable(Win.view.map) and tonumber(Win.view.map.x) or 0
  local inBand = band >= B.w + 2 * B.x
  local x, top = inBand and -(B.w + B.x) or B.x, B.top
  -- Mutanus is under the usual box on the Wailing Caverns painting. At the opening zoom the top right
  -- is free (no zoom chip) and the box ends above the central bosses, even at the smallest window.
  if not inBand and art and art.art == "wailing" and not art.fallback and (m.zoom or 1) == 1 then
    x, top = m.w - B.w - B.x, B.pad
  end
  call(box, "SetPoint", "TOPLEFT", w.mapUi, "TOPLEFT", x, -top)
  call(box, "SetSize", B.w, height)
  local function put(fs, y, text)
    call(fs, "ClearAllPoints")
    call(fs, "SetPoint", "TOPLEFT", box, "TOPLEFT", B.pad, -y)
    call(fs, "SetWidth", inner)
    call(fs, "SetText", text)
    call(fs, "Show")
  end
  put(o.head, B.pad, list.title)
  local y, names, rows = B.pad + B.head, {}, {}
  for i = 1, shownN do
    local r, row = o.rows[i], list.rows[i]
    if not r then
      r = { fs = Skin().text(box, "small", Skin().C.text) }
      o.rows[i] = r
    end
    r.id, r.name, r.boss, r.i, r.row = row.id, row.name, row.boss, i, row
    -- the words after the name are the list's own (Dungeon.bossList): "not placed" for a boss with no place in a
    -- dungeon where other bosses have one (P2-051; where none has, the closing line says it for all of them), and
    -- in an original dungeon the boss's floor, that its floor is unsure, or "not on this map" (P2-052)
    r.note = type(row.note) == "string" and row.note or nil
    r.ink = row.dim and Skin().C.dim or Skin().C.text
    put(r.fs, y, r.note and (row.name .. " (" .. r.note .. ")") or row.name)
    Skin().ink(r.fs, r.ink)
    -- a boss with a floor to turn to: its line takes a click (P2-052). Only such a line does; the box itself and
    -- every other line take no mouse, so the map under them keeps its clicks
    local go = isTable(row.go or row.floors) and #(row.go or row.floors) > 0 and (tonumber(list.views or list.floors) or 1) > 1
    if go and not r.hit then
      local okH, h = pcall(CreateFrame, "Button", nil, box)
      if okH and isTable(h) then
        r.hit = h
        if isFn(h.RegisterForClicks) then pcall(h.RegisterForClicks, h, "LeftButtonUp") end
        call(h, "SetScript", "OnClick", function() if r.id then Win.bossPick(r.id) end end)
      end
    end
    if r.hit then
      call(r.hit, "ClearAllPoints")
      call(r.hit, "SetPoint", "TOPLEFT", box, "TOPLEFT", 0, -y)
      call(r.hit, "SetSize", B.w, B.row)
      call(r.hit, "EnableMouse", go and true or false)
      call(r.hit, go and "Show" or "Hide")
    end
    r.go = go and true or false
    for _, n in ipairs(isTable(row.ids) and row.ids or { row.id }) do rows[n] = r end
    names[i] = row.name
    y = y + B.row
  end
  for i = shownN + 1, #o.rows do
    call(o.rows[i].fs, "Hide"); o.rows[i].id = nil
    if o.rows[i].hit then call(o.rows[i].hit, "Hide") end
  end
  if more > 0 then
    put(o.more, y, D.bossMoreLine(more))
    y = y + B.row
  else
    call(o.more, "Hide")
  end
  if list.foot then put(o.foot, y + 4, list.foot) else call(o.foot, "Hide") end
  -- the backing ends under the closing line's own last line (it may wrap to two or three in a wider font): the
  -- box itself keeps the room of three
  call(o.bg, "ClearAllPoints")
  if list.foot then
    call(o.bg, "SetPoint", "TOPLEFT", box, "TOPLEFT", 0, 0)
    call(o.bg, "SetPoint", "BOTTOMRIGHT", o.foot, "BOTTOMRIGHT", B.pad, -B.pad)
  else
    call(o.bg, "SetAllPoints", box)
  end
  call(box, "Show")
  w.bossRows = rows
  w.bossLit = nil
  Win.view.bosses = { key = key, map = list.map, names = names, shown = shownN, more = more, foot = list.foot,
    top = top, bottom = top + height, limit = limit, w = B.w, mapH = mapH, empty = empty, inBand = inBand,
    x = x, placed = list.placed, floor = list.floor, floors = list.floors }
  -- a boss lit before this paint (picked in the list: the map turned to its floor) keeps its line lit
  local litNow = dungeonCall("bossLitNow")
  if litNow ~= nil then Win.bossLight(litNow) end
end

-- A line of the boss list picked (ticket P2-052): the map turns to that boss's floor and its mark lights. A boss
-- whose floor is not certain turns to the next of the floors it could be on. -> the floor turned to | nil
function Win.bossPick(id)
  local r = Win.bossRow(id)
  if not (r and isTable(r.row)) then return nil end
  local art = Win.artShown()
  local to = dungeonCall("bossGo", r.row, art and art.floor or nil)
  dungeonCall("bossClick", id, Win.view.bosses and Win.view.bosses.map, to)
  if to and isFn(st.setFloor) then st:setFloor(to) end
  Win.bossLight(id)
  return to
end

-- the line of the boss list under a point of the chips' frame (x, y from its top left, y down) -> the line | nil
-- (ticket P2-051: the box takes no mouse, so Dungeon.bossHover asks with the cursor's place)
function Win.bossRowAt(x, y)
  local v, D = Win.view.bosses, NS.Dungeon
  if not (w and w.bossBox and isTable(v) and isTable(D) and isTable(D.BOSS)) then return nil end
  if type(x) ~= "number" or type(y) ~= "number" then return nil end
  local B = D.BOSS
  if x < v.x or x > v.x + B.w then return nil end
  local i = floor((y - v.top - B.pad - B.head) / B.row) + 1
  if i < 1 or i > v.shown then return nil end
  local r = w.bossBox.rows[i]
  return r and r.id and r or nil
end

-- light the line of the boss with that encounter number (nil: none); the line before it goes back to its own ink
function Win.bossLight(id)
  if not w then return end
  local r = id ~= nil and Win.bossRow(id) or nil
  if w.bossLit == r then return end
  if w.bossLit and w.bossLit.fs then Skin().ink(w.bossLit.fs, w.bossLit.ink or Skin().C.text) end
  w.bossLit = r or nil
  if r then Skin().ink(r.fs, Skin().C.gold) end
  if isTable(Win.view.bosses) then Win.view.bosses.lit = r and r.id or nil end
end

function Win.bossRow(id)
  local r = w and isTable(w.bossRows) and w.bossRows[id] or nil
  return r
end

local artLog = "not asked yet"
local function applyInstance()
  if not isFn(st.setInstance) then return end
  local t = Win.dungeonHere()
  if t then st:setInstance(t) return end           -- the game's own map first (it never answers on Forever: PLAN 7)
  local a = dungeonCall("artHere")
  if isTable(a) and type(a.key) == "string" then
    -- inside an original dungeon: its own tiles, floor 1 (or the floor last chosen); the list goes to its zone when
    -- Candle has one, as a follow (nothing picked); "back to" the zone shown before
    local ins = isTable(st.instance) and st.instance or nil
    local back = (ins and ins.art == a.key and ins.back) or (st.zone ~= a.zoneKey and type(st.zone) == "string" and st.zone) or nil
    st:setInstance({ art = a.key, name = a.name, floors = a.floors, zoneKey = a.zoneKey, back = back })
    artLog = "inside " .. tostring(a.name) .. ": the client's own map tiles"
    if a.zoneKey and a.zoneKey ~= st.zone and zoneRec(a.zoneKey, Win.env()) then
      st:setZone(a.zoneKey, "follow")
      artLog = artLog .. ", the list on its zone " .. a.zoneKey
    end
    return
  end
  local D = NS.Dungeon
  artLog = isTable(D) and isFn(D.artHere) and ("no art: " .. tostring(D.artWhy)) or "NS.Dungeon.artHere is not there"
  st:setInstance(nil)
end
Win.applyInstance = applyInstance

-- DUNGEON's NS.Dungeon.onChange(fn), heard once when it exists: the instance's map or floor changed. While the window
-- is shown and shows the dungeon (or the view is free to follow: nothing picked, no quest open), it follows.
local dungeonHeard = false
function Win.hearDungeon()
  local D = NS.Dungeon
  if not (isTable(D) and isFn(D.onChange)) then return false end
  if dungeonHeard == D then return true end            -- once per NS.Dungeon table (the tests swap it)
  local ok = pcall(D.onChange, function()
    if not (w and shown()) then return end
    if isTable(st.instance) or not (st.picked or st.open) then applyInstance() end
  end)
  if ok then dungeonHeard = D end
  return ok
end

---------------------------------------------------------------------------------------------------------------
-- What the window, the map, the layers, the coordinates, the game's map button and the dungeon map answered. Read by
-- the tests; the word that printed it, /candle view status, was removed on 2026-12-13 (M1-055).
---------------------------------------------------------------------------------------------------------------

function Win.statusLines()
  local out = {}
  local function yes(v) return v and "yes" or "no" end
  if not w then
    out[1] = "window: not built yet (open it once with /candle)"
  else
    local W, H = size()
    local t, sw, sh, sx, sy = winSettings()
    local SW, SH, from = Win.screenSize()
    out[#out + 1] = "window: shown " .. yes(shown()) .. ", " .. W .. " x " .. H .. ", full screen " .. yes(Win.isFull())
      .. " (placed: " .. tostring(w.placeHow) .. "; to go back to " .. sw .. " x " .. sh .. ((sx and sy) and (" at " .. sx .. ", " .. sy) or ", centred")   -- both, as applyPlace (review W10)
      .. "); screen " .. (SW and (floor(SW + 0.5) .. " x " .. floor(SH + 0.5) .. " from " .. from) or "not read")
    local v = Win.mapView()
    if v then
      local okC, id, key = pcall(w.map.Current, w.map)
      out[#out + 1] = "map: " .. tostring(okC and id or "?") .. " (" .. tostring(okC and key or "no zone key") .. "), drawn " .. yes(v.drawn)
        .. ", zoom " .. string.format("%.2f", v.zoom) .. "x, centre " .. oneDec(v.cx) .. ", " .. oneDec(v.cy)
        .. ", marks merged at " .. string.format("%.2f", w.mergeZoom or 1) .. "x, part shown " .. floor(v.w + 0.5) .. " x " .. floor(v.h + 0.5)
        .. ", marks hidden off the part shown " .. tostring(Win.view.culled or 0) .. ", pans " .. Win.pans .. ", merges again " .. tostring(Win.settles or 0)
        .. ", wheel " .. (isFn(w.map.canvas and w.map.canvas.EnableMouseWheel) and "yes" or "no (EnableMouseWheel missing)")
        .. ", hit rect " .. (isFn(w.map.canvas and w.map.canvas.SetHitRectInsets) and "cut" or "not cut (SetHitRectInsets missing)")
    else
      out[#out + 1] = "map: none (CandleMap.lua not loaded)"
    end
    local c = Win.view.coords
    out[#out + 1] = "coordinates: " .. ((c and c.text ~= "" and c.text) or "none now") .. " (cursor over the map: "
      .. yes(c and c.cursor) .. "; you on this map: " .. yes(c and c.you) .. "; mouse focus: " .. tostring(c and c.focus or "not read yet") .. ")"
    if w.map then
      local m = w.map
      out[#out + 1] = "mouse: wheel taken now " .. yes(m.wheelOn == true) .. (m.wheelHeld == true and " (held: a popup is open)" or "")
        .. (m.wheelWhy and (", " .. m.wheelWhy) or "") .. "; presses dropped without a release " .. tostring(m.cancels or 0)
        .. (m.cancelWhy and (" (last: " .. m.cancelWhy .. ")") or "") .. "; button probe: " .. tostring(m.buttonProbe or "not asked yet")
      if isFn(m.clickLine) then
        local okL, line = pcall(m.clickLine, m)
        out[#out + 1] = "map clicks: " .. (okL and tostring(line) or "not readable")
      end
    end
  end
  -- the zone list (seen in game 2026-11-20: a click on a name did nothing): did a click reach a line, the catcher,
  -- or neither, and what the zone was after it; what the client says about the list's frames, and what has the mouse
  if w and st and st.picker then
    local function about(label, fr)
      if not isTable(fr) then return label .. ": none" end
      local function g(m) local fn = fr[m] if isFn(fn) then local ok, a, b, c, d = pcall(fn, fr) if ok then return a, b, c, d end end return nil end
      local l, b, wd, ht = g("GetRect")
      local function n(v) return type(v) == "number" and ("%.0f"):format(v) or tostring(v) end
      return ("%s: shown %s, visible %s, mouse %s, strata %s, level %s, rect %s,%s %sx%s"):format(label, tostring(g("IsShown")),
        tostring(g("IsVisible")), tostring(g("IsMouseEnabled")), tostring(g("GetFrameStrata")), tostring(g("GetFrameLevel")),
        n(l), n(b), n(wd), n(ht))
    end
    out[#out + 1] = "zone list frames: " .. about("list", w.picker) .. "; " .. about("line 3", w.pickPool[3] and w.pickPool[3].b)
      .. "; " .. about("catcher", w.catcher) .. "; " .. about("window", w.frame)
    local foci
    local gf = rawget(_G, "GetMouseFoci")
    if isFn(gf) then local ok, t = pcall(gf) if ok and isTable(t) then foci = t end end
    if not foci then
      local g1 = rawget(_G, "GetMouseFocus")
      if isFn(g1) then local ok, fr = pcall(g1) if ok and isTable(fr) then foci = { fr } end end
    end
    local names = {}
    for i, fr in ipairs(foci or {}) do
      if i > 4 then break end
      local who = "another frame"
      if fr == w.picker then who = "THE LIST's own frame"
      elseif fr == w.catcher then who = "the catcher"
      elseif fr == w.frame then who = "the window"
      else
        for j, r in ipairs(w.pickPool) do if r.b == fr then who = "line " .. j end end
      end
      local nm
      for _, m in ipairs({ "GetDebugName", "GetName" }) do
        if not nm and isFn(fr[m]) then local ok, v = pcall(fr[m], fr) if ok and type(v) == "string" and v ~= "" then nm = v end end
      end
      names[#names + 1] = about(who .. (nm and (" (" .. nm:sub(1, 80) .. ")") or ""), fr)
    end
    out[#out + 1] = "zone list mouse: " .. (foci and (#names > 0 and table.concat(names, " | ") or "nothing has the mouse")
      or "no GetMouseFoci / GetMouseFocus")
  end
  -- wave C: the views registered, the one shown, the popup open
  local vs = {}
  for _, v in ipairs(Win.views()) do
    vs[#vs + 1] = v.key .. " (" .. tostring(v.title) .. (v.builtin and ", built in" or "") .. (v.search and ", search" or "")
      .. (v.shown and ", shown" or "") .. (v.err and (", error: " .. tostring(v.err)) or "") .. ")"
  end
  local vl = Win.viewLog
  out[#out + 1] = "views: " .. table.concat(vs, "; ") .. "; shown now " .. Win.currentView().key .. " (state " .. tostring(st.view)
    .. (st.viewBack and (", back to " .. tostring(st.viewBack)) or "") .. "); switches " .. vl.switches .. ", builds " .. vl.builds
    .. ", errors " .. vl.errors .. ", last " .. vl.last .. (st.open and (", quest box beside it: " .. tostring(st.sel)) or "")
  local pf, pkind = Win.popupShown()
  local pl = Win.popupLog
  out[#out + 1] = "popup: " .. (pf and ("open (" .. tostring(pkind) .. ")") or "none open") .. "; opened " .. pl.opened .. ", closed "
    .. pl.closed .. " (by a click outside " .. pl.outside .. ", by Escape " .. pl.escape .. ", hidden by its owner " .. pl.owner
    .. "), refused " .. pl.refused .. ", queued " .. pl.queued .. ", last: " .. pl.last
    .. "; settings button " .. ((isTable(NS.Settings) and isFn(NS.Settings.open)) and "shown" or "not shown (no NS.Settings.open)")
  local al = Win.askLog
  out[#out + 1] = "opens: " .. (Win.openLog.plain or 0) .. " fresh, " .. (Win.openLog.asked or 0) .. " on what was asked (last: "
    .. tostring(Win.openLog.last) .. "); " .. al.asks .. " asks while closed, last " .. al.last
  local pk = Win.pickLog
  out[#out + 1] = ("zone list: opened %d, clicks on a name %d (last: %s), clicks beside it (the catcher) %d; zone now %s; open now %s;"
    .. " filter \"%s\", jumps %d, Escape cleared %d / closed %d, counts %s")
    :format(pk.opened, pk.lines, tostring(pk.last or "none"), pk.catcher, tostring(st and st.zone), tostring(st and st.picker == true),
      tostring(st.pickFind), pk.jumps or 0, pk.escClear or 0, pk.escClose or 0,
      (isTable(NS.Counts) and isFn(NS.Counts.zone)) and "from NS.Counts.zone" or "none (no NS.Counts)")
  local ls = {}
  for _, L in ipairs(Win.layerList) do
    local last = L.last or {}
    ls[#ls + 1] = L.key .. " (level " .. L.level .. ", built " .. yes(L.built) .. ", placed " .. L.placed .. " times, hidden "
      .. L.hidden .. ", last: " .. tostring(last.why or "never") .. (last.map and (" map " .. last.map .. " zoom " .. string.format("%.2f", last.zoom)) or "")
      .. (last.result ~= nil and (" -> " .. tostring(last.result)) or "") .. (L.err and (", error " .. L.err) or "") .. ")"
  end
  out[#out + 1] = "layers: " .. #Win.layerList .. (#ls > 0 and (": " .. table.concat(ls, "; ")) or " registered")
  out[#out + 1] = "game's map button: " .. (Win.hasGameMap() and "shown (WorldMap.lua offers the call)" or "not shown (WorldMap.lua does not offer the call)")
    .. ", presses " .. gameLog.clicks .. ", last: " .. gameLog.last
  local ins = isTable(st.instance) and st.instance or nil
  local art = Win.artShown()
  local showing
  if ins and not ins.art then
    showing = "; showing map " .. tostring(st:instanceMap()) .. ", floor " .. ins.floor .. " of " .. #ins.floors
  elseif art then
    showing = "; showing the client's own map tiles of " .. tostring(art.name) .. ", floor " .. tostring(art.floor) .. " of "
      .. tostring(art.floors) .. ((ins and ins.art == art.art) and " (you are inside it)" or " (picked: you are not inside it)")
  else
    showing = "; not showing one"
  end
  out[#out + 1] = "dungeon: " .. dungeonLog .. "; art: " .. artLog .. showing
  local line = dungeonCall("mapLine")
  if type(line) == "string" then out[#out + 1] = "dungeon " .. line end
  return out
end

-- What the map's clicks met, for /candle view (S22, 2026-12-13: the owner saw a click on the map not move to another
-- map, 2026-12-12, and nothing printed the click log any more): the map's own lines (CandleMap.lua's clickReport)
-- with our frames over it named, then which of those frames take the mouse now. Reads only. -> a list of lines
function Win.clickLines()
  if not (w and isTable(w.map)) then return { "map clicks: the window is not built yet (open it once with /candle)" } end
  local m = w.map
  local function mine(fr)
    if fr == w.catcher then return "THE POPUP CATCHER" end
    if fr == w.frame then return "the window" end
    if fr == w.marks then return "THE MARKS LAYER" end
    if fr == w.mapUi then return "THE MAP'S BUTTON LAYER" end
    if fr == w.mapHost or fr == w.mapArea then return "the map's host" end
    for i, p in ipairs(w.markerPool or {}) do if p.b == fr then return "a " .. (p.role == "spot" and "badge" or "quest mark") .. " (" .. i .. ")" end end
    for _, L in ipairs(Win.layerList) do if L.holder == fr then return "THE LAYER " .. tostring(L.key) end end
    -- a frame inside one of them: named by the first of ours above it
    local up = fr
    for _ = 1, 8 do
      local okP, par = pcall(function() return up:GetParent() end)
      if not okP or not isTable(par) then break end
      up = par
      if up == w.mapUi then return "A BUTTON OVER THE MAP" end
      if up == w.marks then return "A FRAME OF THE MARKS LAYER" end
      for _, L in ipairs(Win.layerList) do if L.holder == up then return "A FRAME OF THE LAYER " .. tostring(L.key) end end
      if up == m.canvas then return "A FRAME ON THE MAP'S CANVAS" end
      if up == w.frame then return "a part of the window that is not the map" end
    end
    return nil
  end
  local out
  if isFn(m.clickReport) then
    local ok, lines = pcall(m.clickReport, m, mine)
    out = ok and isTable(lines) and lines or { "map clicks: not readable (" .. tostring(lines) .. ")" }
  else
    out = { "map clicks: " .. (isFn(m.clickLine) and tostring(m:clickLine()) or "not kept by this map") }
  end
  -- the window's own line, guarded on its own: a fault here costs this line, never the map's lines above (S22)
  local okW, errW = pcall(function()
    local marks, spots, mouse = 0, 0, 0
    for _, p in ipairs(w.markerPool or {}) do
      local okS, sh = pcall(function() return p.b:IsShown() end)
      if okS and sh then
        if p.role == "spot" then spots = spots + 1 else marks = marks + 1 end
        local okM, me = pcall(function() return p.b:IsMouseEnabled() end)
        if okM and me then mouse = mouse + 1 end
      end
    end
    local pf, pkind = Win.popupShown()
    local okC, cs = pcall(function() return w.catcher:IsShown() end)
    local ins = st and isTable(st.instance) and st.instance or nil
    out[#out + 1] = "over the map: quest marks shown " .. marks .. ", badges shown " .. spots .. ", of them taking the mouse " .. mouse
      .. "; popup " .. (pf and ("open (" .. tostring(pkind) .. ")") or "none open") .. ", its catcher shown " .. ((okC and cs) and "YES" or "no")
      .. "; zone of the list " .. tostring(st and st.zone) .. ", the window last asked the map for " .. tostring(w.mapZone)
      .. ", inside a dungeon " .. (ins and "YES" or "no") .. ", a dungeon's picture shown " .. (Win.artShown() and "YES" or "no")
      .. ", view " .. tostring(st and st.view) .. ", window shown " .. (shown() and "yes" or "no")
  end)
  if not okW then out[#out + 1] = "over the map: not readable (" .. tostring(errW):sub(1, 200) .. ")" end
  return out
end

-- /candle view | clicks | full | zoom <1 to 4> | zoom reset | show <key>   ("/candle window" was a word of the old
-- view, removed; its status lines, Win.statusLines above, are no longer printed: M1-055). Alone it says the words and
-- what the map's clicks met (Win.clickLines, S22); "clicks" says the second alone.
function Win.statusCommand(rest)
  local a, b = tostring(rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
  local function say(t) if isFn(NS.print) then NS.print(t) end end
  if a == "clicks" then
    for _, line in ipairs(Win.clickLines()) do say(line) end
    return
  elseif a == "hub" then                 -- S01b: the hub's boxes, what is at the side, the keyboard and Escape
    local lines = Win.hubLines()
    if #lines == 0 then say("hub: off (/candle hub on), or the window not built yet (/candle).") end
    for _, line in ipairs(lines) do say(line) end
    return
  elseif a == "full" then
    if not w then say("open the window first (/candle).") return end
    say("full screen: " .. (Win.setFull() and "on" or "off"))
    return
  elseif a == "zoom" then
    if not (w and shown()) then say("open the window first (/candle).") return end
    if b == "reset" or b == "1" then Win.resetZoom() else Win.zoomTo(tonumber(b)) end
    local v = Win.mapView()
    say("zoom: " .. (v and string.format("%.2f", v.zoom) or "?") .. "x")
    return
  elseif a == "show" then
    -- wave C: show a registered view (the key as /candle view lists it)
    if b == "" then say("view show <key>: one of " .. (function()
      local ks = {} for _, v in ipairs(Win.views()) do ks[#ks + 1] = v.key end return table.concat(ks, ", ") end)()) return end
    local key
    for _, v in ipairs(Win.views()) do if v.key:lower() == b then key = v.key end end
    if not key then say("no view \"" .. b .. "\" (/candle view lists them).") return end
    if not shown() then Win.toggle(true) end
    Win.showView(key)
    say("view: " .. Win.currentView().key)
    return
  end
  local ks = {}
  for _, v in ipairs(Win.views()) do ks[#ks + 1] = v.key end
  say("view: /candle view full | zoom <1 to 4> | zoom reset | show <key> (one of " .. table.concat(ks, ", ") .. ") | clicks"
    .. ((hubApplied or hubOn()) and " | hub." or "."))
  for _, line in ipairs(Win.clickLines()) do say(line) end
  for _, line in ipairs(Win.hubLines()) do say(line) end   -- S01b: nothing with the hub off
end
if isFn(NS.command) then
  NS.command("view", function(rest) Win.statusCommand(rest) end,
    "the window: full screen, map zoom, a view, what the map's clicks met (view full | view zoom 2 | view zoom reset | view show <key> | view clicks)")
end

---------------------------------------------------------------------------------------------------------------
-- Painting: what is dirty, once. A paint that fails prints its message once a session (review R10).
---------------------------------------------------------------------------------------------------------------

local sayOnce = NS.Panel.sayOnce          -- one record of what was said, shared with the panels (review WN9)
Win.sayOnce = sayOnce

---------------------------------------------------------------------------------------------------------------
-- Wave C SHELL: the top bar's view buttons and the body hosting a view (notes/window.md 17)
---------------------------------------------------------------------------------------------------------------

Win.viewLog = { switches = 0, builds = 0, layouts = 0, paints = 0, errors = 0, last = "none yet" }

-- a view's frame, built once (a plain child of the body); a failing build is said once and tried again later: at
-- most once per showing of the view (try = true only from switchView), Win.VIEW_TRIES showings in all (review S8:
-- the switch and the paint after it each tried, so the three tries went in the first two paints)
local function viewFrameOf(v, try)
  if v.frame then return v.frame end
  if not try then return nil end
  if not v.build then v.err = "the view has no build function" return nil end
  if (v.tries or 0) >= Win.VIEW_TRIES then return nil end
  v.tries = (v.tries or 0) + 1
  Win.viewLog.builds = Win.viewLog.builds + 1
  local ok, fr = pcall(v.build, w.body)
  if ok and isTable(fr) then
    v.frame, v.err = fr, nil
    call(fr, "Hide")
    return fr
  end
  v.err = ok and "its build gave no frame" or tostring(fr)
  Win.viewLog.errors = Win.viewLog.errors + 1
  sayOnce("the view \"" .. tostring(v.title) .. "\" could not be built: " .. v.err)
  return nil
end

-- the scopes a paint after a change of view needs: everything, plus what was asked
function Win.switchView(cur, d)
  local was = w.viewShown and Win.viewDef(w.viewShown) or nil
  if was and was ~= cur and not was.builtin and was.frame then
    call(was.frame, "Hide")
    if was.onHide then
      local ok, err = pcall(was.onHide, was.frame)
      if not ok then was.err = "onHide: " .. tostring(err) end
    end
  end
  w.viewShown = cur.key
  Win.viewLog.switches = Win.viewLog.switches + 1
  Win.viewLog.last = tostring(was and was.key or "none") .. " -> " .. cur.key
  local all = NS.State.all()
  for k in pairs(d or {}) do all[k] = true end
  -- a popup belongs to the view it was opened from: any popup closes with a change of view (its onClose called once)
  if Win.popupShown() then Win.popupClose("another view") end
  if cur.builtin then
    call(w.mapArea, "Show")
    call(w.side, "Show")
    call(w.viewNote, "Hide")
  else
    call(w.mapArea, "Hide")
    if w.map and isFn(w.map.clearPlace) then w.map:clearPlace() end
    if st.picker then st.picker = false; call(w.picker, "Hide"); Win.pickLog.was = false; syncCatcher() end
    pcall(Win.hideLayers, "another view")
    local fr = viewFrameOf(cur, true)
    if fr then
      call(fr, "Show")
      if cur.onShow then
        local ok, err = pcall(cur.onShow, fr)
        if not ok then cur.err, cur.errShow = "onShow: " .. tostring(err), true end
      end
    end
    cur.lw, cur.lh = nil, nil              -- laid out again at its first paint
  end
  Win.youTicking(shown())                  -- the character's ticker runs only under the zone view's map (S9)
  return all
end

-- the top bar: one chip per view (a search view's only while a search is typed), the settings button while
-- NS.Settings.open exists, the search box between them (both ends anchored)
function Win.paintBar()
  if not (w and w.bar) then return end
  local K = Skin()
  local cur = Win.currentView().key
  local all = { Win.ZONE_VIEW }
  for _, v in ipairs(Win.viewList) do if v.bar ~= false then all[#all + 1] = v end end
  local visible = {}
  for _, v in ipairs(all) do
    if not v.search or st.find ~= "" or cur == v.key then visible[#visible + 1] = v end
  end
  local showBtns = #visible >= 2
  local want = {}
  local prev = w.title
  local shownKeys = {}
  for i, v in ipairs(visible) do
    want[v.key] = true
    local b = w.viewBtns[v.key]
    if not b then
      local key = v.key
      b = K.chip(w.bar, v.title, function() Win.showView(key) end)
      w.viewBtns[key] = b
    end
    K.setLabel(b, v.title)
    if showBtns then
      K.place(b, "LEFT", prev, "RIGHT", i == 1 and 22 or 6, 0)
      K.setOn(b, v.key == cur)
      call(b, "Show")
      prev = b
      shownKeys[#shownKeys + 1] = v.key
    else
      call(b, "Hide")
    end
  end
  for key, b in pairs(w.viewBtns) do if not (want[key] and showBtns) then call(b, "Hide") end end
  local S2 = NS.Settings
  local hasSet = isTable(S2) and isFn(S2.open)
  -- the Compendium's button (M1-035) left of Full screen while Compendium.lua is loaded; Settings left of it
  local CP = NS.Compendium
  local hasWiki = w.wikiB ~= nil and isTable(CP) and isFn(CP.toggle)
  if w.wikiB then call(w.wikiB, hasWiki and "Show" or "Hide") end
  local right = hasWiki and w.wikiB or w.fullB
  K.place(w.setB, "RIGHT", right, "LEFT", -8, 0)
  call(w.setB, hasSet and "Show" or "Hide")
  call(w.search, "ClearAllPoints")
  call(w.search, "SetPoint", "LEFT", prev, "RIGHT", 20, 0)
  call(w.search, "SetPoint", "RIGHT", hasSet and w.setB or right, "LEFT", -10, 0)
  local hint = Win.searchViewKey() and "Search quests, people, items and zones" or "Search quests or quest givers"
  call(w.searchHint, "SetText", hint)
  Win.view.bar = { views = shownKeys, on = cur, settings = hasSet, compendium = hasWiki, hint = hint, close = "X",
    searchFrom = prev == w.title and "title" or "views" }
end

-- a view other than the zone's: its frame over the body, less the quest box's column while a quest is open
function Win.paintOtherView(cur, d, env, W, bodyH)
  local Z = Win.SIZE
  local open = st.open == true and st.sel ~= false
  local sideW = (hubApplied and w.hub and w.hub.R) and w.hub.R.side.w or Z.side   -- the hub on: its side column (S01a)
  local colW = open and sideW or 0
  local vw = W - 2 - colW
  local fr = viewFrameOf(cur, false)
  if fr then
    local bad = false
    call(w.viewNote, "Hide")
    call(fr, "ClearAllPoints")
    call(fr, "SetPoint", "TOPLEFT", w.body, "TOPLEFT", 0, 0)
    call(fr, "SetPoint", "BOTTOMRIGHT", w.body, "BOTTOMRIGHT", -colW, 0)
    call(fr, "Show")
    -- (M1-236) laid out again at the same size too once the small face has taken late (the kit's faceEpoch): the
    -- view measured its texts in the fall back's letters
    local epoch = Skin().faceEpoch
    if cur.layout and (cur.lw ~= vw or cur.lh ~= bodyH or cur.le ~= epoch) then
      cur.lw, cur.lh, cur.le = vw, bodyH, epoch
      Win.viewLog.layouts = Win.viewLog.layouts + 1
      local ok, err = pcall(cur.layout, fr, vw, bodyH, cur.paint ~= nil)
      if not ok then cur.err = "layout: " .. tostring(err); Win.viewLog.errors = Win.viewLog.errors + 1; bad = true
        cur.lw, cur.lh = nil, nil          -- laid out again at the next paint
        sayOnce("the view \"" .. tostring(cur.title) .. "\" could not be laid out: " .. tostring(err)) end
    end
    if cur.paint then
      Win.viewLog.paints = Win.viewLog.paints + 1
      local ok, err = pcall(cur.paint, fr, d, env)
      if not ok then cur.err = "paint: " .. tostring(err); Win.viewLog.errors = Win.viewLog.errors + 1; bad = true
        sayOnce("the view \"" .. tostring(cur.title) .. "\" could not be drawn: " .. tostring(err)) end
    end
    -- a paint that went through: an error of an earlier layout, paint or onShow is over (review S8)
    if not bad and cur.err and not cur.errShow then cur.err = nil end
    cur.errShow = false
  else
    call(w.viewNote, "ClearAllPoints")
    call(w.viewNote, "SetPoint", "TOPLEFT", w.body, "TOPLEFT", 24, -24)
    call(w.viewNote, "SetPoint", "RIGHT", w.body, "RIGHT", -(colW + 24), 0)
    call(w.viewNote, "SetText", "This view could not be drawn" .. (cur.err and (": " .. tostring(cur.err)) or "."))
    call(w.viewNote, "Show")
  end
  -- the quest box beside the view: the same panel as the zone view's, showing only its box
  if open then
    local wasHidden = w.sideStale == true
    call(w.side, "Show")
    panel:Layout(sideW, bodyH)
    panel:Paint(wasHidden and NS.State.all() or d, env)
    w.sideStale = false
  else
    call(w.side, "Hide")
    w.sideStale = true
  end
  Win.view.host = { view = cur.key, column = open, w = vw, h = bodyH, frame = fr ~= nil, err = cur.err }
end

local painting = false
local function statusMapLink(bg)
  if bg == w.bgShown then return end
  w.bgShown = bg
  call(w.bgLink, bg and "Show" or "Hide")
  call(w.bgName, bg and "Show" or "Hide")
  if bg then call(w.bgName, "SetText", bg.name) end
  call(w.status, "ClearAllPoints")
  call(w.status, "SetPoint", "LEFT", bg and w.bgName or w.statusBar, bg and "RIGHT" or "LEFT", 12, 0)
  call(w.status, "SetPoint", "RIGHT", w.coords, "LEFT", -16, 0)
end

function Win.ensureZone(env)
  if st.zone == false then
    local zone = Win.startZone(env or Win.env())
    if zone then st:start(zone); S().candleZone = zone end
  end
  return st.zone
end

local function paintNow(d)
  -- A hover alone must not re-open a hidden column or lay out a slot. The old panel and the hub use the same news.
  if w.viewShown == "zone" and next(d) == "hover" and next(d, "hover") == nil then
    panel:lightRows()
    paintHover()
    return
  end
  local K, Z = Skin(), Win.SIZE
  local env = Win.env()
  -- Opening the book directly does not paint the map. Resolve its default
  -- zone when we first show the map, so the book never has to build a
  -- zone's quest list and chain index synchronously just to open a page.
  if st.zone == false and not (hubApplied and Win.currentView().key == "wiki") then
    Win.ensureZone(env)
    d = NS.State.all()
  end
  local W, H = size()
  -- (M1-241) the hub on: its layout is worked out for the WHOLE window (the size saved), and the frame is cut for
  -- the parts put away (setCut: its top left kept, so the map does not move)
  if hubApplied and w.hub then W, H = fullSize() end
  local bodyH = H - Z.bar - Z.status - 2
  local mapW = W - 2 - Z.side
  -- S01a: the hub on, the body is cut by NS.Hub.rects (no status line; the bar is a holder)
  local R = hubApplied and w.hub and Win.hubRects(W, H) or nil
  local cutAt = nil                                -- (M1-241) where this paint's cut put the frame (setCut's answer)
  if R then
    -- A detail opened or closed can move all three boxes without changing the zone; a part put away or brought back
    -- changes the window's own size (M1-241)
    local prior = w.hub.R
    if prior and ((prior.side.w == 0) ~= (R.side.w == 0) or (prior.shelf.h == 0) ~= (R.shelf.h == 0)
      or not isTable(prior.win) or prior.win.w ~= R.win.w or prior.win.h ~= R.win.h) then d.map, d.chrome = true, true end
    local _
    _, cutAt = setCut(R)
    bodyH = R.side.h
    mapW = R.map.w
    placeHub(R)
  end
  Win.view.w, Win.view.h = W, H
  if R then Win.view.w, Win.view.h, Win.view.whole = R.win.w, R.win.h, { w = W, h = H } end
  Win.view.error = nil

  -- wave C: the view the body shows. A change of view paints everything the new one needs.
  local cur = Win.currentView()
  local edge = K.C.edge
  if R and cur.key == "wiki" then
    local bar=NS.HubBar
    edge=(bar and bar.palette and bar.palette() or K.MIDNIGHT).hubFrame
  end
  if w.currentEdge ~= edge then
    K.edgeColour(w.edge,edge)
    w.currentEdge=edge
  end
  if w.viewShown ~= cur.key then
    d = Win.switchView(cur, d)
  end
  if d.view or d.chrome or d.find then Win.paintBar() end
  if cur.key ~= "zone" then
    statusMapLink(nil)
    if R then                              -- every hub slot but the bar gives its rectangle to the view (3.3.2)
      paintSlot("bar", R.bar, d, env)
      for _, k in ipairs({ "shelf", "side", "sidePage", "mapTools" }) do hideSlot(w, k, "another view") end
      w.hub.sideHolds = false
      Win.view.hubSide = false
    end
    Win.paintOtherView(cur, d, env, W, bodyH)
    Win.paints = Win.paints + 1
    if d.chrome or d.view then
      local stt = statusText(env)
      call(w.status, "SetText", stt)
      Win.view.status = stt
    end
    return
  end

  -- the map: as large as the area allows under the breadcrumb, keeping its shape, top aligned and centred (the
  -- key's line under it is a popup since wave C: review U4)
  if d.map then
    local avW, avH = mapW, bodyH - Z.crumb - 8
    if R then
      if w.map then
        local was = mapRatio()
        placeMapHub(R.map)
        -- a new zone of another shape: the rectangles are cut again for it in this same paint (review S01a SF1)
        local now = mapRatio()
        if now and was ~= now then
          local R2 = Win.hubRects(W, H)
          if R2 then
            R, bodyH, mapW = R2, R2.side.h, R2.map.w
            local _, at2 = setCut(R, cutAt)
            cutAt = at2 or cutAt
            placeHub(R)
            placeMapHub(R.map)
            Win.hubLog.reshaped = (Win.hubLog.reshaped or 0) + 1
          end
        end
      end
    elseif w.map then placeMap(avW, avH) end
  end
  if d.map or d.chrome then paintCrumb(env) end
  -- Read the map after it has been placed. On a continent the quest list
  -- can still belong to the previous zone.
  if R then
    paintSlot("bar", R.bar, d, env)
    -- (M1-241) the column put away: the window is never narrower than the top bar's least, which the bar knows once
    -- it is built and arranged for this map (its crumbs, a battleground button, a floor): cut again when it moved
    if R.sideHidden then
      local R3 = Win.hubRects(W, H)
      if R3 and R3.win.w ~= R.win.w then
        R, bodyH, mapW = R3, R3.side.h, R3.map.w
        local _, at3 = setCut(R, cutAt)
        cutAt = at3 or cutAt
        placeHub(R)
        paintSlot("bar", R.bar, d, env)
        Win.hubLog.barLeast = (Win.hubLog.barLeast or 0) + 1
      end
    end
  end
  statusMapLink(not R and w.map and w.map.model and w.map.model.battleground or nil)

  -- the panel: the list's head and the list, or the quest box (the hub on: the side rectangle, 3.3.2)
  if R then
    paintSide(R.side, d, env)
    -- (M1-241) the shelf put away: nothing of it is left (its slot hidden, its keyboard given back by HubShelf)
    if R.shelfShut then hideSlot(w, "shelf", "put away") else paintSlot("shelf", R.shelf, d, env) end
  else
    panel:Layout(Z.side, bodyH)
    panel:Paint(d, env)
  end
  Win.view.host = { view = "zone", column = not R or R.side.w > 0, w = mapW, h = bodyH, frame = true }

  local markers = Win.view.markers
  if d.map or d.marks or not markers then
    markers = paintMarkers(env)
    Win.syncCardMarks()
  end
  if d.map or d.marks or d.hover then paintHover() end      -- MARKS2: the hovered quest's rings, nothing else
  if d.map or d.marks or d.list then paintKey(markers, (panel:Items())) end
  if d.picker or d.chrome or d.map then paintPicker(env) end
  if d.chrome then
    local stt = statusText(env)
    call(w.status, "SetText", stt)
    Win.view.status = stt
  end
  Win.paints = Win.paints + 1
  if d.map or d.marks then pcall(Win.placeYou); pcall(Win.placeCorpse) end   -- the map may have changed: at once
  if d.map or d.marks then                  -- MAPWIN: the chips over the map, the layers, the coordinates
    paintMapUi()
    Win.placeLayers(nil, "paint")
    pcall(Win.placeCoords)
  end
  -- the map's tools on the top bar (M1-238): painted last, when the zoom, the floor and the coordinates are all of
  -- this paint
  if R then paintSlot("mapTools", R.bar, d, env) end
end

function paint()
  if not w or painting then return end
  -- the zone the window knows (the state listener's zoneSeen): read here the first time the window paints with a zone,
  -- so the player's first pick after the window opens is a change from a known zone (a step, the pick cleared),
  -- while a first news that reports this same zone does nothing (review S25 MF2; the crumb lists' finding)
  if type(zoneSeen) ~= "string" and type(st.zone) == "string" then zoneSeen = st.zone end
  -- shown but not visible (the interface hidden, Alt+Z): nothing is drawn and no view is told it shows; what changed
  -- stays marked and the window's OnShow paints it (review S10)
  local okV, vis = call(w.frame, "IsVisible")
  if okV and vis == false then Win.paintsHeld = (Win.paintsHeld or 0) + 1 return end
  painting = true
  for _ = 1, 3 do                       -- a command run by a paint (none today) is painted in the same call
    if next(dirty) == nil then break end
    local d = dirty
    dirty = {}
    local ok, err = pcall(paintNow, d)
    if not ok then
      Win.view.error = tostring(err)
      sayOnce("the window could not be drawn: " .. tostring(err))
    end
  end
  painting = false
end
Win.paint = function() markAll(); Win.forgetMarks() return paint() end   -- everything, the marks model built again too

---------------------------------------------------------------------------------------------------------------
-- Commands (each goes through the state, which says what changed)
---------------------------------------------------------------------------------------------------------------

-- The map drawn again from what its provider answers now, though the window shows the same place (/candle dungeon
-- turn: the same dungeon, its pieces turned the other way). Nothing when the window was never built; when it is
-- hidden the next opening draws it.
function Win.redrawMap()
  if not w then return false end
  w.mapZone = false
  Win.paint()
  return true
end
function Win.setZone(key)
  if w and type(key) == "string" then w.mapZone = false end   -- the map comes back to the zone, even the one shown (WN5)
  st:setZone(key, "pick")
end
function Win.open(id, zone) st:openQuest(id, zone) end
function Win.back() st:back() end
function Win.setFind(text) st:setFind(text) end         -- the search box follows through the state's "find" signal
function Win.setAll(v) st:setAll(v) end
function Win.filterMarker(i)
  local mk = i and Win.view.markers and Win.view.markers[i] or nil
  st:filterMarker(mk)
end

-- A click on a giver mark across the border does what that mark does on its own map: its zone is shown (a zone the
-- player chose: a step on the hub's history) and the list keeps only those people's quests. -> true when done
function Win.nearClick(mk)
  if not (isTable(mk) and isTable(mk.near) and type(mk.near.zone) == "string") then return false end
  st:filterMarker(mk)
  return st.zone == mk.near.zone
end

-- Wave C's contract: the quest box for a quest, from any view. In the zone view it is today's open (the list moves
-- to the quest's zone); beside any other view the same panel shows it in a right-hand column, Back returns to the
-- view. The zone moves to the quest's home quietly either way, so the zone view shows it in place when chosen.
-- A closed window opens on it (Win.openOn: a fresh state, then the quest; review S2). -> true when the box shows
local function questHome(id)
  local okQ, q = pcall(NS.QuestSheet.quest, id, Win.env())
  return okQ and isTable(q) and type(q.home) == "string" and q.home or nil
end
function Win.openQuest(id)
  if type(id) ~= "number" then return false end
  if not shown() then return Win.openOn({ quest = id }) end
  st:openQuest(id, questHome(id))
  return st.open == true and st.sel == id
end

-- Wave C's contract: the zone view at a zone (a pick: the search and the marker filter go), optionally about a
-- place: at = { x, y } in 0..1 (or 0..100), the map zoomed 2x about it. A closed window opens on it (Win.openOn).
-- -> true when shown
Win.OPEN_ZONE_ZOOM = 2
local function zoomAt(key, at)
  if isTable(at) and w and w.map then
    -- at = { x, y [, map] }: the data's units (0..100 of the map, as DB.npc().spawns) when map is given or a value is
    -- above 1, else 0..1. A spot on another map than the zone's is not zoomed to.
    local x, y = tonumber(at.x or at[1]), tonumber(at.y or at[2])
    local z = zoneRec(key, Win.env())
    local sameMap = at.map == nil or (z and z.map == at.map)
    if x and y and sameMap then
      if at.map ~= nil or x > 1 or y > 1 then x, y = x / 100, y / 100 end
      if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
        -- centred on the spot (CandleMap keeps no blank past the map's edge, so a spot near it is as near the centre
        -- as can be)
        local m = w.map
        local okV = isFn(m.SetView) and pcall(m.SetView, m, Win.OPEN_ZONE_ZOOM, x, y, "zoom")
        if not okV then Win.zoomTo(Win.OPEN_ZONE_ZOOM, x, y) end
        Win.view.openAt = { x = x, y = y }
      end
    end
  end
end
function Win.openZone(key, at)
  if type(key) ~= "string" or not zoneRec(key, Win.env()) then return false end
  if not shown() then return Win.openOn({ zone = key, at = at }) end
  -- the window's own popups close first: they belong to the zone they were opened on (S01a fix round)
  Win.popupClose("another zone")
  if Win.marksMenuShown() then Win.marksMenu(false) end
  if st.picker then st:closePicker() end
  if w then w.mapZone = false end
  st:setView("zone")
  st:setZone(key, "pick")
  zoomAt(key, at)
  return shown() and st.zone == key
end

function Win.marksMenuShown()
  if not (w and w.marksMenu) then return false end
  local okS, s = call(w.marksMenu.frame, "IsShown")
  return okS and s == true
end

-- The Marks menu (WorldMap.lua's menu on a frame of ours: the layers, saved for both maps). show: true / false / nil
-- (the other way). Like the zone picker it closes on a click outside it (the shared catcher) and on Escape before the
-- window, and its chip is drawn "on" only while it is open (review MT7). -> shown, or nil when it cannot be made
-- S01a: anchor (optional) is the button the menu hangs from instead of the old Marks chip (S09 hands its own); then
-- the button's "on" look is its owner's to draw, and onClose(why) (optional, ours) is called when the menu closes.
-- up = true (2026-12-14, when the hub's Marks button was in a strip UNDER the map): the menu opens upward, its bottom
-- right corner over the button's top right. Since M1-238 that button is on the top bar and hands no `up`: the menu
-- opens downward from it, as from the old chip.
function Win.marksMenu(show, anchor, onClose, up)
  if not w then return nil end
  if show == false and not w.marksMenu then return false end
  local WM = NS.WorldMap
  if not w.marksMenu then
    if not (isTable(WM) and isFn(WM.newMenu)) then sayOnce("the marks menu is not loaded (WorldMap.lua).") return nil end
    local menu = WM.newMenu(w.frame, "window")
    if not menu then return nil end
    w.marksMenu = menu
    call(menu.frame, "SetFrameStrata", "DIALOG")
    call(menu.frame, "SetFrameLevel", 5)
    Win.adoptPopup(menu.frame, w.catcher, w.frame)
    call(menu.frame, "SetPoint", "TOPRIGHT", w.marksB, "BOTTOMRIGHT", 0, -4)
    w.marksAt = w.marksB
  end
  local m = w.marksMenu
  if show == nil then
    local okS, s = call(m.frame, "IsShown")
    show = not (okS and s == true)
  end
  local own = isTable(anchor) and anchor or nil
  if show then
    local at = own or w.marksB
    local rise = own ~= nil and up == true
    if w.marksAt ~= at or (w.marksUp == true) ~= rise then   -- hung from another button, or the other way, than last time
      call(m.frame, "ClearAllPoints")
      if rise then call(m.frame, "SetPoint", "BOTTOMRIGHT", at, "TOPRIGHT", 0, 4)
      else call(m.frame, "SetPoint", "TOPRIGHT", at, "BOTTOMRIGHT", 0, -4) end
      w.marksAt, w.marksUp = at, rise
    end
    w.marksOwn = own
    st:closePicker()                       -- one popup at a time (Win.popup closes the others)
    WM.paintMenuOf(m)
    if own then
      Win.popup(m.frame, function(why) if isFn(onClose) then pcall(onClose, why) end end, "marks")
    else
      Win.popup(m.frame, function() Skin().setOn(w.marksB, false) end, "marks")
    end
    call(m.frame, "Show")
  else
    Win.popupClose(m.frame, "closed")      -- its onClose sets the chip off, as below
    call(m.frame, "Hide")
  end
  if not (show and own) then Skin().setOn(w.marksB, show) end
  Win.view.marksAnchor = (show and own) and "handed" or (show and "chip") or nil
  syncCatcher()
  return show
end

-- A layer switched (here or on the game's map): the marks are painted again; an open menu shows the new ticks.
local wmHeard = false
local function hearWorldMap()
  local WM = NS.WorldMap
  if wmHeard or not (isTable(WM) and isFn(WM.listen)) then return end
  wmHeard = true
  WM.listen(function(why)
    if (why == "show" or why == "hide") and w then   -- the game's map opened or closed
      Win.restrata(w)
      if w.hubMode == true or w.keyFrame then pcall(Win.takeKeys, w) end   -- S01b: keys only over the game's map
      return
    end
    if why ~= "settings" or not w then return end
    -- a detailed-map switch may be what changed: the map paints again only when one of them did (P2-031)
    if w.map and isFn(w.map.TerrainChanged) then pcall(w.map.TerrainChanged, w.map) end
    mark({ marks = true })
    if shown() then paint() end
    if w.marksMenu then
      local okS, s = call(w.marksMenu.frame, "IsShown")
      if okS and s == true then WM.paintMenuOf(w.marksMenu) end
    end
  end)
end

-- ---- the detailed map's switches (ticket P2-031; notes/terrain.md) ----------------------------------------------------
-- One table, filled again: the map asks on every paint and on every pan while the detail shows.
local terrainNow = { detail = true, caves = false, painted = true }
function Win.terrain()
  local WM = NS.WorldMap
  if isTable(WM) and isFn(WM.terrain) then
    terrainNow.detail, terrainNow.caves, terrainNow.painted = WM.terrain("detail"), WM.terrain("caves"), WM.terrain("painted")
  end
  return terrainNow
end
-- /candle terrain [detail | caves | painted [on | off]]: the switches and what the map shows of the detail now
function Win.terrainCommand(rest)
  local WM = NS.WorldMap
  local say = isFn(NS.print) and NS.print or function() end
  if not (isTable(WM) and isFn(WM.hasTerrain) and WM.hasTerrain()) then
    say("terrain: the detailed map needs the optional data folder KoboldDB_Maps, which is not installed. The map is as before.")
    return false
  end
  local word, val = (type(rest) == "string" and rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
  if WM.TERRAIN[word] then
    local on = not WM.terrain(word)
    if val == "on" then on = true elseif val == "off" then on = false end
    WM.setTerrain(word, on)
    say("terrain: " .. WM.TERRAIN[word].label .. " is now " .. (on and "on" or "off") .. ".")
    return true
  end
  local parts = {}
  for _, k in ipairs({ "detail", "caves", "painted" }) do
    parts[#parts + 1] = WM.TERRAIN[k].label .. " " .. (WM.terrain(k) and "on" or "off")
  end
  say("terrain: " .. table.concat(parts, ", ") .. ". Change one with /candle terrain detail | caves | painted [on | off].")
  local s = w and w.map and isFn(w.map.TerrainState) and w.map:TerrainState() or nil
  if not s then
    say("terrain: the map shown has no detailed ground (a continent, the world, a dungeon, or the window is closed).")
  else
    local sh = s.shown
    say(("terrain: this map is %d yards wide; detail from %sx, deepest zoom %sx, now %sx; %s."):format(
      math.floor(s.yards + 0.5), tostring(s.switchZoom or "never"), tostring(s.maxZoom), tostring(s.zoom),
      s.on and sh and (sh.ground .. " ground pieces, " .. sh.painted .. " painted cave maps, " .. sh.caves
        .. " caves of " .. sh.cavePictures .. " pictures, " .. s.waiting .. " still to be set") or "the painted map is shown"))
  end
  return true
end
if isFn(NS.command) then
  NS.command("terrain", function(rest) Win.terrainCommand(rest) end,
    "the detailed map: its switches and what it shows (detail | caves | painted [on | off])")
end

function Win.frame() return w and w.frame or nil end
function Win.built() return w end              -- the built frames (the tests read map and you)
function Win.panel() return panel end

-- Follows the character to the zone it is in (review R1) unless the player picked a zone since the last zone change
-- or a quest box is open (review WN7); force: all the same (the keys, Win.openHere).
local function follow(force)
  local env = Win.env()
  st:follow(hereZone(env), function(k) return hasQuests(k, env) end, force)
end

-- Who hears that the window was shown or hidden (Win.onShown): told once per change, after the paint
local shownFns, told = {}, false
function Win.onShown(fn) if isFn(fn) then shownFns[#shownFns + 1] = fn end end
function Win.tellShown(on)
  on = on == true
  if on == told then return end
  told = on
  for _, fn in ipairs(shownFns) do pcall(fn, on) end
end

-- THE SMALL FACE TAKEN LATE (M1-236, Skin.lua): the client can refuse the small face's file at first, so the window
-- may be built and drawn in the fall back. Each open asks again, after the paint, when its texts are on the screen
-- (and for a few seconds after, the kit's doing; nothing once the face has taken). When it takes, the kit gives
-- every text drawn in the fall back the face at its size in place and calls here: ONE full paint, the same one a
-- change of size or of settings makes, lays out every row, column and box again with the new widths and heights.
-- It runs LAST (the kit's second list): every part that lays out text has already laid itself out again in its own
-- Skin.onSmallFace, and a measure kept between paints is forgotten by the kit's faceEpoch.
do
  local S = Skin()
  if isTable(S) and isFn(S.onSmallFace) and isFn(S.askSmall) then
    S.onSmallFace(function()
      if not w then return end
      -- THE WINDOW CLOSED (or the interface hidden) AT THE TAKE: nothing is painted and nothing of the window's
      -- is forgotten. Its texts took the face in place already and every kept measure is forgotten by the kit's
      -- faceEpoch; everything is marked, and the window's next opening (which marks everything and paints, as
      -- every opening does) or its OnShow lays it all out for the face. Why not Win.paint() here: it also forgets
      -- the marks model, and a window opened after that drew a tracked quest's box without the map's colour
      -- (as any Win.paint() of a closed window does today; seen off-game in three scenes by the review of round
      -- four, notes/small-face.md).
      local okV, vis = call(w.frame, "IsVisible")
      if not shown() or (okV and vis == false) then
        markAll()
        return
      end
      Win.paint()
    end, true)
    Win.onShown(function(on) if on then S.askSmall("when the window opened", S.SMALL_OPEN_SECONDS) end end)
  end
end

-- The build, tried again on a later open after a failure, Win.BUILD_TRIES times in all (review WN3 with R24): a try
-- that fails hides what it made (the game shows a new frame), says what failed once, and a later try makes its
-- frames without the names the failed one took (freeName), so no name is made twice.
Win.buildTries = 0
local function tryBuild()
  if Win.buildTries >= Win.BUILD_TRIES then
    sayOnce("the window could not be built (" .. Win.buildTries .. " tries; /reload to try again): " .. tostring(Win.buildFailed))
    return false
  end
  Win.buildTries = Win.buildTries + 1
  local o = {}
  local ok, err = pcall(build, o)
  if ok then
    Win.buildFailed = nil
    w, panel = o, o.panel
    hubApplied = o.hubMode == true
    hearHub()                           -- S01a: the hub's host handed in, its switch heard
    return true
  end
  Win.buildFailed = tostring(err)
  hubApplied = w ~= nil and w.hubMode == true
  for _, k in ipairs({ "frame", "catcher", "picker", "escape", "key" }) do if isTable(o[k]) then call(o[k], "Hide") end end
  sayOnce("the window could not be built: " .. Win.buildFailed)
  return false
end

-- The zone list's done / total (wave C): a count that arrives repaints the list while it is open
local countsHeard = false
local function hearCounts()
  local Cn = NS.Counts
  if countsHeard == Cn or not (isTable(Cn) and isFn(Cn.onChange)) then return end
  if pcall(Cn.onChange, function()
    if w and shown() and st.picker then mark({ picker = true }); paint() end
  end) then countsHeard = Cn end
end

local function showWindow(force)
  if not w and not tryBuild() then return false end
  hearWorldMap()
  Win.hearDungeon()
  hearCounts()
  hearHub()
  if (w.hubMode == true) ~= hubOn() then Win.applyHub(w) end   -- S01a: switched while the window was closed
  Win.restrata(w)                       -- the hub on: DIALOG only while the game's map is shown (review S01a MF2)
  if shown() then                      -- already open (/candle look find x): only a follow, which paints itself
    follow(force)
    if force then applyInstance() end
    return true
  end
  markAll()
  -- every open of a closed window is fresh: the whole map at 1x, no press left over (review W2, W3), whatever the
  -- caller asked to show (keep only keeps the zone and the quest)
  if w.map and isFn(w.map.ClearView) then pcall(w.map.ClearView, w.map) end
  w.mergeZoom = 1
  if st.zone ~= false then follow(force) end
  -- a fresh open: the dungeon's map when NS.Dungeon.here() gives one (MAPWIN); an open with keep asks again only
  -- when a dungeon's map is held, so one left while the window was closed is not shown (review W4)
  if force or isTable(st.instance) then applyInstance() end
  Win.applyPlace(w)                     -- full screen is worked out again at every open (MAPWIN)
  call(w.frame, "Show")
  if shown() then mapSound("IG_QUEST_LOG_OPEN") end
  paint()
  Win.youTicking(true)
  if w.hubMode == true or w.keyFrame then pcall(Win.takeKeys, w) end   -- S01b: the hub's Escape (never on the hub off)
  Win.tellShown(shown())
  return true
end

-- What a closed window opens on: ONE rule, here (review S1 to S3, 2026-11-21).
--   Every open of a closed window starts from a FRESH state (owner, 2026-11-19: "if you close the map and open it
--   back up no matter where you ended you should start back in your current zone. It shouldn't auto have a quest
--   open"): the character's zone, the Zone view, the list, nothing open, no marker filter, no search, the whole map
--   at 1x (State.fresh, then a forced follow). Nothing left at the last close and nothing that happened while the
--   window was closed (a late search timer) counts.
--   An open that asks for something shows exactly that, on top of the fresh state:
--     Win.openOn{ view = key, find = text, quest = id | { id, zone }, zone = key, at = { x, y [, map] }, marker = mk }
--     zone: picked (the follow then leaves it); quest: its box (at its home zone unless zone is given); view: that
--     registered view (find first when given); find alone: the search (the Search view when there is one); marker:
--     a mark's filter in the Zone view; at: the map centred on it at 2x (with zone).
--   Win.openQuest / openZone / showView with the window closed call it; so does Win.toggle(true [, keep]) with what
--   the state was asked while closed (noteAsk above: state:setView(k) then Win.toggle(true), as /candle table,
--   /candle level and /candle find do; state:openQuest / setZone(pick) then toggle(true, true), as the marks on the
--   game's map and the minimap do). keep no longer keeps anything by itself.
--   Win.toggle() (no argument: /candle, the key binding, the compartment) and Win.openHere (the
--   map and quest log keys) are plain opens: fresh, the asks forgotten.
--   With the window already shown, openOn applies what it is given to the state as it is (no fresh state).
-- -> true when the window is shown (openQuest / openZone check their own result)
Win.openLog = { plain = 0, asked = 0, last = "none yet" }
local function askText(spec)
  local t = {}
  for _, k in ipairs({ "view", "zone", "find", "quest", "marker", "at" }) do
    local v = spec[k]
    if v ~= nil then t[#t + 1] = k .. (type(v) == "table" and (k == "quest" and ("=" .. tostring(v.id)) or "") or ("=" .. tostring(v))) end
  end
  return #t > 0 and table.concat(t, " ") or "nothing"
end
function Win.openOn(spec)
  if not isTable(Skin()) or not isFn(CreateFrame) then return false end
  spec = isTable(spec) and spec or {}
  if not w and not tryBuild() then return false end
  local wasShown = shown()
  asked = {}
  local zoneKey = type(spec.zone) == "string" and zoneRec(spec.zone, Win.env()) and spec.zone or nil
  local qid, qzone = spec.quest, nil
  if isTable(qid) then qid, qzone = qid.id, qid.zone end
  if type(qid) ~= "number" then qid = nil end
  local view = type(spec.view) == "string" and Win.viewDef(spec.view) and spec.view or nil
  local find = type(spec.find) == "string" and spec.find or nil
  local mk = isTable(spec.marker) and spec.marker or nil
  if not wasShown then
    local any = zoneKey or qid or view or find or mk
    Win.openLog[any and "asked" or "plain"] = Win.openLog[any and "asked" or "plain"] + 1
    Win.openLog.last = askText(spec)
  end
  applying = true
  local ok, err = pcall(function()
    if not wasShown then st:fresh() end
    if zoneKey then
      w.mapZone = false
      st:setZone(zoneKey, "pick")
    end
    -- the order matters: a search closes an open quest and a mark's filter, a mark's filter closes the box
    if find then st:setFind(find) end
    if mk then st:filterMarker(mk) end
    if qid then st:openQuest(qid, qzone or (zoneKey == nil and questHome(qid)) or nil) end
    if view then
      if view ~= "zone" then st:closePicker() end
      st:setView(view)
    end
  end)
  applying = false
  if not ok and isFn(NS.caught) then NS.caught("opening the window", err) end
  if not wasShown then
    -- the follow goes to the character unless a zone or a quest was asked for (both are picks)
    if not showWindow(not (zoneKey or qid)) then return false end
  end
  if zoneKey then zoomAt(zoneKey, spec.at) end
  return shown()
end

function Win.toggle(show, keep)
  if not isTable(Skin()) or not isFn(CreateFrame) then return false end
  local isShown = shown()
  local plain = show == nil
  if show == nil then show = not isShown end
  if show then
    if isShown then                         -- already open: only a follow (keep: none forced)
      if not showWindow(false) then return false end
      return true
    end
    -- the asks since the window closed; a search text alone is not one (the box's late timer, review S3)
    local a = asked
    if a.find and not a.view then a.find = nil; Win.askLog.dropped = Win.askLog.dropped + 1 end
    if not Win.openOn(plain and {} or a) then return false end
  elseif w then
    call(w.frame, "Hide")
    Win.youTicking(false)
    untip()
    Win.tellShown(false)
  end
  return show
end

-- Open at the character's zone (the map and quest log keys, Keys.lua): a window that was closed opens fresh, as every
-- open does (Win.toggle): the character's zone, the list, no quest open, no filter. Both keys do the same since the
-- owner's look of 2026-11-19 (this settles review LK13); showList only matters for a window already shown, where an
-- open quest page goes back to the list. -> true when the window is shown.
function Win.openHere(showList)
  if not isTable(Skin()) or not isFn(CreateFrame) then return false end
  if not shown() then
    asked = {}                                   -- a plain open: what was asked while closed is forgotten
    Win.openLog.plain = Win.openLog.plain + 1
    Win.openLog.last = "the map or quest log key"
    st:fresh()
  end
  st:zoneEvent()
  if showList and st.open == true then st:back() end   -- before the show: one paint, not two (review LK14 a)
  showWindow(true)
  return shown()
end

-- Repaint when the character changes (log, completed quests, level, bags, reputation): coalesced, a moment later.
local pendingAt, pendingFollow = false, false
local function later(scopes, andFollow)
  mark(scopes or NS.State.all())
  if andFollow then pendingFollow = true end
  if not shown() or pendingAt then return end
  pendingAt = true
  local function run()
    pendingAt = false
    if not shown() then return end
    if pendingFollow then
      pendingFollow = false
      local free = not (st.picked or st.open)
      follow()
      -- MAPWIN: into or out of a dungeon, as the follow goes; a dungeon's map held is asked again even when the view
      -- is not free (a quest open), so leaving the dungeon is never missed (review W4)
      if free or isTable(st.instance) then applyInstance() end
    end
    paint()
  end
  if not (isFn(NS.after) and NS.after(Win.LATER, run)) then run() end
end
Win.later = later
if isFn(NS.on) then
  for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "PLAYER_LEVEL_UP",
    "BAG_UPDATE_DELAYED", "UPDATE_FACTION" }) do
    pcall(NS.on, e, function() later() end)
  end
  pcall(NS.on, "ZONE_CHANGED_NEW_AREA", function()
    st:zoneEvent()
    later(nil, true)
  end)
  -- death and resurrection (MARKS2): the body at once, each event registered on its own (a refused one is recorded)
  for _, e in ipairs(Win.CORPSE_EVENTS) do
    local okE, took = pcall(NS.on, e, function() if shown() then pcall(Win.placeCorpse) end end)
    if okE and took then corpseLog.events[e] = true else corpseLog.refused[e] = true end
  end
end
-- The tracked set changed (Candle's Track button, a shift-click on a row, the game's own tracker): the marks (the
-- tracked rule), the rows' gold strip (placed again) and the foot's Track / Stop tracking label. Never the map's layout.
if isTable(NS.Game) and isFn(NS.Game.onTrack) then
  NS.Game.onTrack(function() later(NS.State.scopes("marks", "listPlace", "box")) end)
end
Skin().onItem(function() later({ box = true }) end)

---------------------------------------------------------------------------------------------------------------
-- As text
---------------------------------------------------------------------------------------------------------------

function Win.lines()
  local env = Win.env()
  if st.zone == false then local z = Win.startZone(env) if z then st:start(z) end end
  local items, info = NS.Panel.items(st, env)
  local SEP = " \194\183 "
  local out = { zoneName(st.zone, env) .. ": " .. ((info.log or 0) + (info.take or 0)) .. " for you now" .. SEP .. (info.total or 0) .. " in the zone" }
  for _, it in ipairs(items) do
    if it.kind == "head" then out[#out + 1] = "-- " .. it.title .. " (" .. it.n .. ")" .. (it.folded and " [folded]" or "")
    elseif it.kind == "note" then out[#out + 1] = it.text
    elseif it.kind == "group" then           -- an "elsewhere" zone group (review LK4: it was read as a row and raised)
      out[#out + 1] = "   - " .. tostring(it.name) .. " (" .. tostring(it.n) .. ((it.ready or 0) > 0 and (" \194\183 " .. it.ready .. " ready") or "")
        .. ")" .. (it.folded and " [folded]" or "")
    elseif it.kind == "row" and isTable(it.row) then
      local r = it.row
      local m = r.mark or {}
      local ks = {}
      for i, k in ipairs(r.kinds or {}) do if i <= 2 then ks[#ks + 1] = k.key end end
      out[#out + 1] = "  [" .. tostring(m.mark) .. " " .. tostring(m.colour) .. (m.need and (" " .. m.need) or "") .. "] " .. tostring(r.name)
        .. (#ks > 0 and ("  {" .. table.concat(ks, ",") .. "}") or "") .. (r.chain and ("  " .. r.chain.text) or "")
      out[#out + 1] = "      " .. NS.Panel.lineOf(r)
    end
  end
  return out
end
