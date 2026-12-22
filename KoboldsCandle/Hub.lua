-- Kobold's Candle: the hub's logic (slice S00 of the one-window build plan, 2026-12-13). LOGIC ONLY: no game call,
-- no frame. The hub is the new layout of Candle's own window: a top bar, our map at the left with a shelf of tabs
-- under it, "Your quests" at the right, the wiki pages as one more view of the same window. This file holds the
-- switch, the layout arithmetic, the five slots the drawing files fill, the one history and the one way to move.
-- NOT SEEN IN GAME: nothing here has been tried in the game yet.
--
-- THE CONTRACT IS notes/hub.md (the build plan's Revision 2, section 3.3, and what this file adds to it). It is the
-- one copy: the row fields, the column keys and the models are written there, not here. In short:
--
--   Hub.on() / Hub.set(bool)         the switch: settings.hub, ON when nothing is saved (Hub.ON_BY_DEFAULT, M1-081);
--                                    only a saved false is off. set saves it, tells "where"; true registers the wiki view
--   Hub.start()                      run by Core's starter list: with the hub on (saved true, or nothing saved: a new
--                                    player's first login), registers the wiki view
--   Hub.SIZE, Hub.EDGE, Hub.MAP_RATIO, Hub.FIT       the window's numbers; how the map sits in its box
--   Hub.SHELF_FALLBACK               the shelf's three heights where HubShelf.lua is not loaded (the logic test)
--   Hub.DEFAULT, Hub.defaultSize(screenW, screenH, minW, minH) -> w, h     a window nobody resized: 1440 x 966,
--                                    never more than 88% of the screen
--   Hub.rects(w, h [, opts]) -> { bar, map, shelf, side, win, full, shelfShut, sideHidden, band, fit, spare, rows,
--                                 rest }
--                                    the map as large as the window allows, its column cut to the picture (no band);
--                                    nothing lies between the map and the shelf (M1-238: the strip of one line that
--                                    was there is gone, its tools are on the top bar); Hub.shelfMin([opts]).
--                                    opts.away = { shelf, column }: the window CUT at the map's edge (M1-241), the
--                                    map's box unchanged; win is the cut window's size
--   Hub.mapFit(w, h [, ratio [, how]]) -> rectangle  the map's picture in a box: whole (bands) or "fill" (cut)
--   Hub.slot(def) / Hub.slots()      the five parts: bar, shelf, side, sidePage, mapTools
--   Hub.host([t])                    what Window.lua hands in: { state, env, view, showView, openZone, show, shown, dirty }
--   Hub.go(kind [, id [, variant [, tab]]]) -> ok    THE one way to move; "hub" (or none) is the map
--   Hub.back() / Hub.forward() / Hub.canBack() / Hub.canForward()
--   Hub.where() -> "hub" | "page" | "view"
--   Hub.zoneStep(key [, from [, bgParent]])   the player moved the map to another zone: one step on the history
--   Hub.showOnMap(spec) -> ok, why   spec = { zone (the key, required), map, x, y, floor, label }
--   Hub.select(row) / Hub.selected() ; Hub.tab() / Hub.setTab(key)
--   Hub.sideContent(state) / Hub.setCardsHidden(bool) / Hub.toggleColumn(state)      the column beside the map: what
--                                    it holds, and the top bar's switch that puts it away (saved: hideQuestCards);
--                                    the window is then cut at the map's right edge (M1-241)
--   Hub.shelfAway() / Hub.setShelfAway(bool)         the shelf under the map put away (saved: hideShelf); the window is
--                                    then cut at the map's bottom edge (M1-241)
--   Hub.listen(fn)                   fn(why): "where" | "pick" | "tab" | "column"; after the listeners the host's
--                                    dirty(slot) is called for each slot of Hub.DIRTY[why]
--   Hub.reset()                      forgets the pick and the tab (tests)
--
-- One history: Wiki.lua's page stack. The map is an entry in it, the page kind "hub" with the zone's key as its id
-- (S11 review MF5: Back after a zone change returns to the zone before), registered below. Wiki.lua is not edited. ONE listener, here, follows the history while the hub is on (a link on a page calls Wiki.open
-- itself): kind "hub" -> host.showView("zone"), any other -> host.showView("wiki").

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Hub = NS.Hub or {}
NS.Hub = Hub

local type, pairs, ipairs, pcall, tostring, tonumber, next = type, pairs, ipairs, pcall, tostring, tonumber, next
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

Hub.KIND = "hub"               -- the map's page kind in Wiki's history
Hub.TITLE = "Map"
Hub.ZONE_VIEW = "zone"         -- the window's built-in view: the map (Window.lua, Win.ZONE_VIEW)
Hub.WIKI_VIEW = "wiki"         -- the wiki pages as a view of the window (WikiView.lua)
Hub.TAB = "take"               -- the shelf's first tab
Hub.SLOTS = { "bar", "shelf", "side", "sidePage", "mapTools" }
-- which slots the window repaints on the hub's own news (host.dirty(slot)); "side" is the side rectangle, whichever
-- of the cards, the quest's page and the slot "sidePage" it holds
Hub.DIRTY = { where = { "bar", "side" }, pick = { "shelf", "side", "mapTools" }, tab = { "shelf" },
  column = { "side", "mapTools" } }
Hub.log = { goes = 0, shows = 0, last = "none yet" }

---------------------------------------------------------------------------------------------------------------
-- The switch
---------------------------------------------------------------------------------------------------------------

local own = {}                 -- our own table while Core's saved settings are not there (the logic test)
local function settings()
  if isFn(NS.settings) then
    local ok, s = pcall(NS.settings)
    if ok and isTable(s) then return s end
  end
  return own
end

---------------------------------------------------------------------------------------------------------------
-- Listeners, and the window's slots told to repaint
---------------------------------------------------------------------------------------------------------------

local listeners = {}
function Hub.listen(fn) if isFn(fn) then listeners[#listeners + 1] = fn end end

local hostDirty                -- set below the host
Hub.TELL_ROUNDS = 8            -- news raised by a listener is told after the round it was raised in, this many times
local telling, waiting = false, {}
-- painted: the window has just painted every part it shows for this news (it switched its view while shown: S11),
-- so the first round marks no slot dirty; without it the bar was painted twice in one frame on every page move
local function tell(why, painted)
  if telling then waiting[why] = true return end      -- a listener moved the hub: told once this round is over
  telling = true
  local rounds = 0
  while why do
    rounds = rounds + 1
    for _, fn in ipairs(listeners) do
      local ok, err = pcall(fn, why)
      if not ok then caught("the hub (" .. tostring(why) .. ")", err) end
    end
    if hostDirty and not painted then hostDirty(why) end   -- after the listeners: the window re-applies its layout first
    painted = nil
    why = next(waiting)
    if why then waiting[why] = nil end
    if why and rounds >= Hub.TELL_ROUNDS then
      caught("the hub", "a listener keeps moving the hub (" .. tostring(why) .. "): the news stops here")
      why = nil
    end
  end
  for k in pairs(waiting) do waiting[k] = nil end
  telling = false
end

-- The wiki view registers itself with the window only once the hub is on (at the start when it is on then, which since
-- M1-081 is also when nothing is saved; never while it is off: a registered view gets a chip in the old bar and
-- cannot be taken out again). Asked again after it answered true: nothing.
local viewIn = false
local function wikiView()
  if viewIn then return true end
  local V = NS.WikiView
  if not (isTable(V) and isFn(V.register)) then return false end
  local ok, res = pcall(V.register)
  if not ok then caught("the hub (the wiki view)", res) return false end
  viewIn = res == true
  return viewIn
end

-- (M1-081, "the flip", the owner's yes of 2026-12-20: "make the new candle window the default for friends. I wouldn't
-- want them to have to run anything to set it up") The new layout is ON for a player with nothing saved: only a saved
-- false (/candle hub off) is off. Asking writes nothing; a value that is not a boolean reads as the default. The old
-- layout stays in the code until M1-082. (The stand-in client of the tests sets ON_BY_DEFAULT to false for the tests
-- written for the old layout: tests/lua/client.lua, client.SHIPPED_HUB. Nothing in the addon sets it.)
Hub.ON_BY_DEFAULT = true
function Hub.on()
  local v = settings().hub
  if v == true or v == false then return v end
  return Hub.ON_BY_DEFAULT == true
end
-- The switch, at run time (review of S07, MF1 and MF2). On: the wiki view registered, and an old Compendium frame
-- left open puts itself away (Comp.hideOld: one window, and its Escape never reaches Candle's window). Off: a window
-- on the wiki view goes to its map. Window.lua already does that on the "where" news (Win.applyHub: a built window,
-- open or closed, leaves a bar = false view), so the line after tell() is a net that does nothing when it did: it
-- moves only a window still shown on the wiki view, through the window's own showView (never opening a closed one).
function Hub.set(v)
  settings().hub = v == true
  if v == true then
    wikiView()
    local C = NS.Compendium
    if isTable(C) and isFn(C.hideOld) then
      local ok, err = pcall(C.hideOld)
      if not ok then caught("the hub (the old Compendium frame)", err) end
    end
  end
  tell("where")
  if v ~= true and Hub.leaveWiki then Hub.leaveWiki() end
  return v == true
end
-- A starter (Core's NS.onStart list: run once the saved table is there, after every file): the hub on registers the
-- wiki view, whether it was saved on in the last session or nothing is saved at all (a new player's first login,
-- M1-081: the same path). No old Compendium frame can be open yet, so Comp.hideOld (Hub.set's) is not needed here.
function Hub.start()
  if not Hub.on() then return false end
  return wikiView()
end

---------------------------------------------------------------------------------------------------------------
-- The layout arithmetic
---------------------------------------------------------------------------------------------------------------

-- The window's numbers (2026-12-14, after the owner saw the hub in game: "the map itself is smaller ... we need to
-- find a way to make the map a little bigger"; "Having buttons on top of the map as well is an issue"):
--   w, h        the mock-up's window (the picture scenes lay themselves over its picture; NOT the default size)
--   bar         the top bar (it was 52). Since M1-238 (the owner, 2026-12-17: "The row that has the 4 symbols cords
--               zooms marks and full screen I want gone") it also holds what the strip under the map held:
--               coordinates, Floor, Marks, Zoom; the map or the shelf has the strip's height (sideWant, freed)
--   side        the least width of the right column
--   rows        the least rows the shelf shows under the map (with its tab strip and its table's header)
--   rowsWant    the rows the shelf has when the window is tall enough (the owner of the rows, 2026-12-14: "I'd like
--               to see a lot more at a time"): the map gives height for them while it keeps mapKeep
--   mapKeep     the map's height the shelf's extra rows never take: under it the shelf goes back to `rows`
--   mapMin      the least height of the map while the window has the room
--   leftMin     the least width of the map's column: what the smallest window (940 wide) leaves beside the side
--               column's least, so the shelf and the strip are never narrower than they were before 2026-12-14
--   sideWant    (M1-238) the width the right column's cards and lists were fitted at (M1-236): the map does not
--               take the height of the row that stood under it where that would leave the column less
--   freed       (M1-238) the height of that row (the strip of one line the owner had removed on 2026-12-17)
Hub.SIZE = { w = 1200, h = 740, bar = 38, side = 410, rows = 6, rowsWant = 9, mapKeep = 580, mapMin = 220,
  leftMin = 528, sideWant = 460, freed = 28 }
-- The shelf's tab strip, table header and row are HubShelf's own numbers: NS.HubShelf.SIZE is read at every call
-- (shelfSize below). These three stand in ONLY where that file is not loaded (this file alone, in the logic test);
-- nothing in the game reads them.
Hub.SHELF_FALLBACK = { tabs = 28, head = 20, row = 22 }
-- The size of a window whose corner the player never dragged: `w` wide and as tall as gives a map `map` high (978 x
-- 652 at that width), the height SIZE.freed and a shelf of SIZE.rowsWant rows (966 with the shelf's sizes of today:
-- the height is worked out from NS.HubShelf.SIZE, never written down), never more than `share` of the screen either
-- way (Hub.defaultSize). (M1-238: the same size as before it. SIZE.freed was the strip under the map; at this width
-- the shelf has it, as a tenth row: see Hub.rects.)
Hub.DEFAULT = { w = 1440, map = 652, share = 0.88 }
Hub.EDGE = 1                   -- the window's own border: every box lies inside it
Hub.MAP_RATIO = 3 / 2          -- a zone map's picture, width over height, when the caller names no other
-- How the map sits in its box. The owner's answer (in game, 2026-12-14) is the WHOLE zone, as large as the window
-- allows, with no dark band: the map's column is cut to the picture's own shape (Hub.rects), so the three names
-- below now give the same boxes and differ only where a box cannot have the picture's shape (a window no player has).
--   "whole" / "tall"   the whole picture inside the box, centred
--   "fill"             the box filled, the picture cut
Hub.FIT = "whole"
local FITS = { whole = true, tall = true, fill = true }

local function rect(x, y, w, h) return { x, y, w, h, x = x, y = y, w = w, h = h } end

local function whole(v, fallback)
  v = tonumber(v) or fallback
  return max(0, floor(v + 0.5))
end
local function shapeOf(r)
  r = tonumber(r)
  if not r or r <= 0 then return Hub.MAP_RATIO end
  return r
end
local function fitOf(how)
  if FITS[how] then return how end
  return FITS[Hub.FIT] and Hub.FIT or "whole"
end

-- The shelf's own three heights: opts.shelf = { tabs, head, row } when the caller hands them, else NS.HubShelf.SIZE
-- (HubShelf.lua loads after this file: read at the call), else this file's own. -> tabs, head, row
local function shelfSize(opts)
  local s = opts and isTable(opts.shelf) and opts.shelf or nil
  if not s then
    local HS = NS.HubShelf
    s = isTable(HS) and isTable(HS.SIZE) and HS.SIZE or nil
  end
  local F = Hub.SHELF_FALLBACK
  local function one(k)
    local v = s and tonumber(s[k]) or nil
    if not v or v <= 0 then v = F[k] end
    return floor(v + 0.5)
  end
  return one("tabs"), one("head"), one("row")
end
-- the least height of the open shelf: its tab strip, its table's header and Hub.SIZE.rows rows
function Hub.shelfMin(opts)
  local tabs, head, row = shelfSize(isTable(opts) and opts or nil)
  return tabs + head + Hub.SIZE.rows * row
end
-- the height the open shelf has in a window tall enough: the same with Hub.SIZE.rowsWant rows
function Hub.shelfWant(opts)
  local tabs, head, row = shelfSize(isTable(opts) and opts or nil)
  return tabs + head + max(Hub.SIZE.rows, Hub.SIZE.rowsWant) * row
end

-- The size of the window when the player never dragged its corner: Hub.DEFAULT.w wide, and as tall as the bar, a
-- map DEFAULT.map high, SIZE.freed and a shelf of SIZE.rowsWant rows need (1440 x 966 today), never more than
-- DEFAULT.share (88%) of the screen either way, never under the window's least (minW, minH: the caller's). A screen
-- that cannot be read: that size uncut. -> w, h
function Hub.defaultSize(screenW, screenH, minW, minH)
  local D, Z = Hub.DEFAULT, Hub.SIZE
  local w, h = D.w, 2 * Hub.EDGE + Z.bar + D.map + Z.freed + Hub.shelfWant()
  screenW, screenH = tonumber(screenW), tonumber(screenH)
  if screenW and screenW > 0 then w = min(w, floor(screenW * D.share)) end
  if screenH and screenH > 0 then h = min(h, floor(screenH * D.share)) end
  return max(w, floor(tonumber(minW) or 0)), max(h, floor(tonumber(minH) or 0))
end

-- THE MAP AS LARGE AS THE WINDOW ALLOWS, AND NO DARK BAND (the owner, in game, 2026-12-14).
-- Top to bottom at the left: the map, the shelf (M1-238: nothing between them; the strip of one line that was there
-- is gone: see WHO HAS ITS HEIGHT below). At the right: the side column, the whole height. The rule:
--   the shelf has SIZE.rowsWant rows (9) and the map the height that is left, while that leaves the map mapKeep
--     (580) or more: a window of about 900 high and up. Under that the map keeps mapKeep and the SHELF gives rows,
--     down to SIZE.rows (6); under that again the shelf keeps its six and the map gets smaller, never under mapMin
--     while the window has the room;
--   the map's column is exactly as wide as the whole picture is at that height, so there is no band; the width
--     that is left is the side column's (the answer's `spare` says how much it has past its least);
--   the side column never gets less than Hub.SIZE.side: when that stops the map (a tall, narrow window), the map
--     is as tall as the picture is at that width and the height left over is the shelf's (more rows);
--   a picture narrower than leftMin (a window under about 600 high, or a map much taller than wide): the column
--     keeps leftMin, so the shelf under it stays usable, and the picture is centred in it. This is the only case
--     with a band: at the smallest window, 940 x 560, the map is 510 x 340 with 9 at each side.
-- WHO HAS THE HEIGHT OF THE ROW THAT STOOD UNDER THE MAP (M1-238; SIZE.freed, 28). The map, by the rule above,
-- wherever the side column still has SIZE.sideWant (460) beside it, and wherever the column is at its least or the
-- map's own column at leftMin anyway (nothing to lose). Else the SHELF has it (one more row at 22): a map 28 taller
-- is 42 wider (3 to 2), and those 42 would come out of the column, whose cards and lists were fitted at 460
-- (M1-236). There the map is as tall as leaves the column 460, and never less tall than it was with the row under
-- it. This is also what the pictures the owner was shown draw (prototype hub-tidy, design A: "the shelf gets one
-- more row"). The ticket's own words were "the map takes the freed height": SIZE.sideWant = SIZE.side gives that
-- everywhere (map 1020 x 680 and a column of 418 at 1440 x 966).
-- At 1440 x 966 (the default): map 978 x 652, shelf 978 x 274 (ten rows of 22), side 460. At 1482 x 966: map 1020 x
-- 680, nine rows, side 460. At 1440 x 900: map 921 x 614, nine rows. At 1200 x 740: map 738 x 492, seven rows, side
-- 460. At 940 x 560: map 510 x 340 in a box of 528, six rows, side 410.
-- opts: fit (else Hub.FIT; the boxes are the same for all three), ratio = the map's own width over height (else
-- 3 / 2), shelf = { tabs, head, row } (else NS.HubShelf.SIZE), and the parts PUT AWAY (M1-241, below).
-- PUTTING A PART AWAY CUTS THE WINDOW (M1-241; the owner, 2026-12-18: "pull up the part below the map (this would be
-- a clean cut where the map is ...) And then the same for the quest tab being able to pull that in so that if a
-- player just wanted they could have just a map"). (w, h) is the WHOLE window's size, the one saved; the layout is
-- worked out for it as above, and a part put away is then cut off at the map's edge:
--   opts.away = { shelf = true }    the window ends at the map's bottom edge: the shelf is 0 high and the side column
--                                   ends at the same line (it scrolls as it does)
--   opts.away = { column = true }   the window ends at the map's right edge: the side column is 0 wide
--   both                            the top bar and the map
-- The map keeps the box it has in the whole window, to the unit, so with the window's top left kept it does not
-- move on the screen. opts.minW (the top bar's least width on the map, measured by the drawing; Window.lua hands it
-- in): a window cut narrower than that keeps it, and the width past the map's is the window's own ground at the
-- map's right (`band`). opts.shelfShut / opts.sideHidden are read as away.shelf / away.column.
-- -> { bar, map, shelf, side, win = { w, h }, full = { w, h }, shelfShut, sideHidden, band, fit, spare, rows, rest }
--    win: the cut window's size (the whole one with nothing away); full: (w, h); rows: the whole rows the shelf has
--    room for (0 put away); rest: 0 (kept for older readers: no box leaves ground under it any more)
function Hub.rects(w, h, opts)
  local Z, E = Hub.SIZE, Hub.EDGE
  opts = isTable(opts) and opts or nil
  w, h = whole(w, Z.w), whole(h, Z.h)
  local W, H = max(0, w - 2 * E), max(0, h - 2 * E)
  local bar = min(Z.bar, H)
  local body = H - bar
  local room = body                                          -- the map and the shelf share this
  local away = opts and isTable(opts.away) and opts.away or {}
  local shelfAway = away.shelf == true or (opts ~= nil and opts.shelfShut == true)
  local colAway = away.column == true or (opts ~= nil and opts.sideHidden == true)
  local ratio, fit = shapeOf(opts and opts.ratio), fitOf(opts and opts.fit)
  local tabs, head, row = shelfSize(opts)
  local least = tabs + head + Z.rows * row
  local want = tabs + head + max(Z.rows, Z.rowsWant) * row
  local leftMax = max(0, W - min(Z.side, W))
  local widest = floor(leftMax / ratio + 0.5)                -- the whole picture's height at that width
  -- the shelf's wanted rows first, but never out of the map's mapKeep: there the shelf gives rows back, to its least
  local function mapIn(space)
    local m = max(space - want, min(Z.mapKeep, space - least))
    m = min(m, widest)
    m = max(m, min(Z.mapMin, space, widest))                 -- a low window: the shelf gives way under its least
    return max(0, min(m, space))
  end
  local map = mapIn(room)
  -- (M1-238) the height of the row that stood under the map: the map's only while the side column keeps sideWant
  -- beside it (or is at its least, or the map's column at leftMin, anyway); else the shelf's. Never a map less tall
  -- than it was with the row under it.
  -- (sideWant no more than the column's least: the rule above alone, the height is the map's everywhere.)
  if Z.sideWant > Z.side then
    local keepW = max(min(Z.leftMin, leftMax), W - min(Z.sideWant, W))
    local keep = floor(keepW / ratio)                        -- the picture's height that leaves the column sideWant
    if map > keep then map = max(mapIn(max(0, room - Z.freed)), min(map, keep)) end
  end
  -- the column is the picture's own width at that height (Hub.mapFit rounds the same way: the box IS the picture)
  local left = min(leftMax, max(min(Z.leftMin, leftMax), floor(map * ratio + 0.5)))
  local shelf = room - map
  local side = W - left
  local rows = max(0, floor((shelf - tabs - head) / row))
  -- (M1-241) the cut: the map's box stays where it is; a part put away is cut off at its edge
  local winW, winH = w, h
  if colAway then
    winW = min(w, max(2 * E + left, whole(opts and opts.minW, 0)))
    side = 0
  end
  if shelfAway then
    winH = 2 * E + bar + map
    shelf, rows = 0, 0
  end
  local cutW = max(0, winW - 2 * E)
  return {
    bar = rect(E, E, cutW, bar),
    map = rect(E, E + bar, left, map),
    shelf = rect(E, E + bar + map, left, shelf),
    side = rect(E + left, E + bar, side, max(0, winH - 2 * E - bar)),
    win = { w = winW, h = winH },
    full = { w = w, h = h },
    shelfShut = shelfAway,
    sideHidden = colAway,
    band = colAway and max(0, cutW - left) or 0,
    fit = fit,
    spare = leftMax - left,
    rows = rows,
    rest = 0,
  }
end

-- The map's picture in a box of w x h, from the box's own top left. ratio: the map's own width over height (3 / 2
-- when none is given). how: "fill" = the box filled, the picture larger than the box and cut (x or y negative);
-- anything else = the WHOLE picture inside the box, centred, the rest dark bands. No how: Hub.FIT decides.
-- At the mock-up's box, 788 x 424: whole 636 x 424 at 76, 0; fill 788 x 525 at 0, -51.
function Hub.mapFit(w, h, ratio, how)
  w, h = whole(w, 0), whole(h, 0)
  ratio = shapeOf(ratio)
  local pw, ph
  if fitOf(how) == "fill" then
    pw = max(w, floor(h * ratio + 0.5))
    ph = max(h, floor(pw / ratio + 0.5))
  else
    pw = min(w, floor(h * ratio + 0.5))
    ph = min(h, floor(pw / ratio + 0.5))
  end
  return rect(floor((w - pw) / 2), floor((h - ph) / 2), pw, ph)
end

---------------------------------------------------------------------------------------------------------------
-- The five slots
---------------------------------------------------------------------------------------------------------------

local slotKeys = {}
for _, k in ipairs(Hub.SLOTS) do slotKeys[k] = true end
local slots = {}

function Hub.slot(def)
  if not isTable(def) then return false, "a slot needs a table" end
  if not slotKeys[def.key] then return false, "a slot's key is bar, shelf, side, sidePage or mapTools" end
  if not isFn(def.build) then return false, "a slot needs build(parent, host)" end
  slots[def.key] = { key = def.key, build = def.build, layout = isFn(def.layout) and def.layout or nil,
    paint = isFn(def.paint) and def.paint or nil, hover = isFn(def.hover) and def.hover or nil,
    hide = isFn(def.hide) and def.hide or nil }
  return true
end

function Hub.slots()
  local out = {}
  for k, v in pairs(slots) do out[k] = v end
  return out
end

---------------------------------------------------------------------------------------------------------------
-- The host: what Window.lua hands in at build. Logic reaches the window through it and no other way; until one is
-- handed in (the window's seams are a later slice) the same calls are looked up on NS.Window when they are asked for.
---------------------------------------------------------------------------------------------------------------

local host = nil
function Hub.host(t)
  if isTable(t) then host = t elseif t == false then host = nil end
  return host
end

hostDirty = function(why)
  local fn = host and host.dirty
  if not isFn(fn) then return end
  for _, key in ipairs(Hub.DIRTY[why] or {}) do
    local ok, err = pcall(fn, key)
    if not ok then caught("the hub's window (dirty " .. key .. ")", err) end
  end
end

-- one of the host's calls -> found, its first answer
local function windowCall(name, ...)
  local fn = host and host[name]
  if not isFn(fn) and not host then
    local Win = NS.Window
    if isTable(Win) then
      if name == "show" then
        local toggle = Win.toggle
        fn = isFn(toggle) and function() return toggle(true) end or nil
      elseif name == "openZone" or name == "showView" then
        fn = Win[name]
      end
    end
  end
  if not isFn(fn) then return false end
  local ok, res = pcall(fn, ...)
  if not ok then caught("the hub's window (" .. tostring(name) .. ")", res) return true, false end
  return true, res
end

-- the view the window's body shows, or nil when there is no window to ask
local function viewKey()
  if host then
    if not isFn(host.view) then return nil end
    local ok, v = pcall(host.view)
    if ok and type(v) == "string" then return v end
    return nil
  end
  local Win = NS.Window
  local st = isTable(Win) and isTable(Win.state) and Win.state or nil
  if st and type(st.view) == "string" then return st.view end
  return nil
end

local function windowShown()
  if not (host and isFn(host.shown)) then return false end
  local ok, v = pcall(host.shown)
  return ok and v == true
end

-- Hub.set(false)'s net (above): the window still shown on the wiki view goes to its map. True when it moved it.
function Hub.leaveWiki()
  if viewKey() ~= Hub.WIKI_VIEW then return false end
  local Win = NS.Window
  local open = windowShown()
  if not host and isTable(Win) and isFn(Win.frame) then
    local okF, f = pcall(Win.frame)
    local fn = isTable(f) and f.IsShown or nil
    if okF and isFn(fn) then
      local okS, v = pcall(fn, f)
      open = okS and v == true
    end
  end
  if not open then return false end
  local found, res = windowCall("showView", Hub.ZONE_VIEW)
  return found and res == true or false
end

---------------------------------------------------------------------------------------------------------------
-- The one history (Wiki.lua's stack) and the one way to move
---------------------------------------------------------------------------------------------------------------

local function wiki()
  local W = NS.Wiki
  return isTable(W) and W or nil
end
local function current()
  local W = wiki()
  if not (W and isFn(W.current)) then return nil end
  local ok, e = pcall(W.current)
  return ok and isTable(e) and e or nil
end
local function wikiAsk(name)
  local W = wiki()
  if not (W and isFn(W[name])) then return false end
  local ok, v = pcall(W[name])
  return ok and v == true
end

function Hub.where()
  local v = viewKey()
  if v == Hub.ZONE_VIEW then return "hub" end
  if v == Hub.WIKI_VIEW then return "page" end
  if v ~= nil then return "view" end
  local e = current()                    -- no window to ask: the history says
  if e and e.kind ~= Hub.KIND then return "page" end
  return "hub"
end

-- does the window show the history's current entry? (A view is never an entry; the map shown over a page that is
-- still the current entry is out of step: Back then shows that page again.)
local function inStep()
  local where, e = Hub.where(), current()
  if where == "view" then return e and e.kind == "windowView" and e.id == viewKey() end
  if where == "hub" then return e == nil or e.kind == Hub.KIND end
  return e ~= nil and e.kind ~= Hub.KIND
end

-- the window's view follows the history's current entry: the map for "hub" (or nothing yet), else the wiki view.
-- -> true when the window took the view (false: it refused it, or there is no window to ask)
-- Hub.followPainted: the last follow() switched the view of a window shown before and after (S11): the window
-- painted every part it shows with the view's news, so tell() need not mark them dirty again
Hub.followPainted = false
-- the zone the window's map shows now (the state's), or nil
local function shownZone()
  local st = host and host.state
  return isTable(st) and type(st.zone) == "string" and st.zone or nil
end
-- a map entry names its zone (S11 review MF5): following it puts the map on that zone first, as the player's own pick
-- (State's setZone "pick"); `stepping` keeps that move from being a step of its own (Hub.zoneStep)
local stepping = 0
local function zoneOf(e)
  if isTable(e) and e.kind == Hub.KIND and type(e.id) == "string" and e.id ~= "" then return e.id end
  return nil
end
-- No map operations in a catalogue-only host, even if a Window adapter
-- is present. With no host yet the existing Candle window is the adapter.
function Hub.liveMap(h)
  h = h or host or NS.Window
  return isTable(h) and h.liveMap ~= false and isFn(h.openZone)
end

-- Window views are normally temporary. A results or level view can opt
-- into the same stack with a scalar identity and a pair of state adapters.
local returns = {}
function Hub.registerReturn(key, capture, restore)
  if not (type(key) == "string" and isFn(capture) and isFn(restore)) then return false end
  returns[key] = { capture = capture, restore = restore }
  return true
end

local function saveVisit(visit, kind, id)
  if not Hub.on() or not windowShown() then return end
  if kind == Hub.KIND then
    if Hub.where() ~= "hub" or id ~= shownZone() then return end
    local _, map = windowCall("saveMap")
    if map then visit.map = map end
  elseif kind == "windowView" then
    if id ~= viewKey() then return end
    if returns[id] then returns[id].capture(visit) end
  elseif Hub.where() ~= "page" then return end
  if NS.HubBar and NS.HubBar.bookmark then visit.bar = NS.HubBar.bookmark() end
end

-- State is about to discard the old zone. The first map step may still
-- need an entry, so attach this bookmark in zoneStep before moving on.
local leaving
function Hub.beforeZone()
  if stepping > 0 or not Hub.on() or Hub.where() ~= "hub" or not windowShown() then return end
  leaving = { zone = shownZone() }
  saveVisit(leaving, Hub.KIND, leaving.zone)
end

local function followZone(e, previous)
  local z = zoneOf(e)
  local st = host and host.state
  if not (z and isTable(st) and isFn(st.setZone)) then return end
  if st.zone ~= z then
    stepping = stepping + 1
    local ok, err = pcall(st.setZone, st, z, "pick")
    stepping = stepping - 1
    if not ok then caught("the hub (a map entry's zone)", err) end
  end
  -- The parent map and the zone below it may share the same quest list.
  -- Crossing that history boundary must change the picture in either direction.
  if e.variant or (zoneOf(previous) == z and previous.variant) then
    windowCall("restoreBattlegroundMap", e.variant)
  end
end

local function follow(previous, replay)
  local e = current()
  local key = (e == nil or e.kind == Hub.KIND) and Hub.ZONE_VIEW or Hub.WIKI_VIEW
  local before, wasShown = viewKey(), windowShown()
  local W = wiki()
  local visit = W and W.visit and W.visit()
  local route = e and e.kind == "windowView" and returns[e.id]
  if route then
    key = e.id
    local ok, err = pcall(route.restore, visit)
    if not ok then caught("restoring a book view", err) end
  elseif key == Hub.WIKI_VIEW and Hub.on() then wikiView() end
  if key == Hub.ZONE_VIEW and Hub.on() then
    if visit and visit.map and replay then
      stepping = stepping + 1
      windowCall("restoreMap", visit.map)
      stepping = stepping - 1
    else followZone(e, previous) end
  end
  local found, res = windowCall("showView", key)
  local taken = found and res ~= false
  if taken and visit and visit.bar and replay and NS.HubBar and NS.HubBar.restore then NS.HubBar.restore(visit.bar) end
  local after = viewKey()
  Hub.followPainted = taken and wasShown and windowShown() and before ~= nil and after ~= nil and before ~= after
  return taken
end

local function show()
  if windowShown() then return true end
  local found = windowCall("show")
  return found
end

-- THE one listener that switches the view, active only while the hub is on: a link on a page calls Wiki.open
-- itself, so this is the only thing that can follow it.
local quiet = 0                -- while Hub itself moves the history: Wiki's news is answered once, at the end
-- Commit a results visit before the edit box switches views, while the
-- outgoing map/page can still save its position. The view paints itself.
function Hub.openResults(text, scope)
  local W = wiki()
  if not (Hub.on() and W and returns.search and text and text ~= "") then return end
  quiet = quiet + 1
  if not current() or (Hub.where() == "hub" and zoneOf(current()) ~= shownZone()) then
    pcall(W.open, Hub.KIND, shownZone())
  end
  local ok, err = pcall(W.open, "windowView", "search", (scope or "") .. ":" .. text)
  quiet = quiet - 1
  if not ok then caught("remembering search results", err) end
end

local function onWiki(why)
  if why ~= "page" or quiet > 0 or not Hub.on() then return end
  follow(nil, true)
  tell("where", Hub.followPainted)
end

-- with the hub off: the map is Candle's window on its zone view, a page is the Compendium's own frame, as today
local inComp = false
local function goOff(kind, id, variant, tab)
  if kind == Hub.KIND then
    local found, res = windowCall("showView", Hub.ZONE_VIEW)
    if not found or res == false then
      Hub.log.last = "go hub: the window did not show its map"
      return false
    end
    show()
    tell("where")
    return true
  end
  local C = NS.Compendium
  if isTable(C) and isFn(C.open) and not inComp then
    inComp = true
    local ok, res = pcall(C.open, kind, id, variant, tab)
    inComp = false
    if not ok then caught("the hub (opening a page)", res) return false end
    return res ~= false and res ~= nil
  end
  local W = wiki()
  if not (W and isFn(W.open)) then return false end
  local ok, res = pcall(W.open, kind, id, variant, tab)
  return ok and res == true
end

-- -> true when the window shows it. False: the kind is no string, Wiki refused it, or the window did not take the
-- view (it refused it, or there is no window): the history has moved all the same, and Hub.log.last says so.
-- Leaving the map for a page puts the map on the history first, so Back from that page returns to the map.
function Hub.go(kind, id, variant, tab, compactDrops)
  if kind == nil then kind = Hub.KIND end
  if type(kind) ~= "string" or kind == "" then return false end
  Hub.log.goes = Hub.log.goes + 1
  Hub.log.last = "go " .. kind .. (id ~= nil and (" " .. tostring(id)) or "")
  if not Hub.on() then return goOff(kind, id, variant, tab) end
  if kind == Hub.KIND and host and host.liveMap == false then return false end
  local W = wiki()
  if not (W and isFn(W.open)) then return false end
  quiet = quiet + 1
  -- the map's entry names the zone shown: "hub" with no id is the map as it is now
  if kind == Hub.KIND and id == nil then id = shownZone() end
  if kind ~= Hub.KIND and windowShown() and Hub.where() == "hub" then
    -- leaving the map: the map as it is (its zone) is on the history first, unless the current entry says just that
    local e, z = current(), shownZone()
    if not (e and e.kind == Hub.KIND and (z == nil or zoneOf(e) == z)) then pcall(W.open, Hub.KIND, z) end
  end
  local search
  local key = viewKey()
  if returns[key] and not inStep() then
    if not current() then pcall(W.open, Hub.KIND, shownZone()) end
    pcall(W.open, "windowView", key)
  elseif not returns[key] and kind == "spell" and viewKey() == "search" and host and host.state then
    search = host.state.find
    if not current() then pcall(W.open, Hub.KIND, shownZone()) end
  end
  local ok, res = pcall(W.open, kind, id, variant, tab, search)
  if ok and res and compactDrops and kind == "creature" and isFn(W.pick) then
    pcall(W.pick, "compactDrops", compactDrops)
  end
  quiet = quiet - 1
  if not ok then caught("the hub (go)", res) return false end
  if res ~= true then return false end
  local taken = follow()
  if taken then show() else Hub.log.last = Hub.log.last .. ": the window did not show it" end
  tell("where", Hub.followPainted)
  return taken
end

-- Back from a cave restores the map it came from without consuming a wiki history entry.
local function caveBack(move)
  if Hub.where() ~= "hub" then return false end
  local _, yes = windowCall("caveBack", move)
  return yes == true
end

-- Return from a giver before leaving this map. A wiki page opened from it still goes back first.
local function giverBack(move)
  local st = host and host.state
  if not (st and st.filter and st.filter.before and Hub.where() == "hub") then return false end
  if move then
    local origin, W = st.filter.before.zone, wiki()
    if origin and origin ~= st.zone and W and isFn(W.history) then
      -- Crossing the border recorded a real map step. Consume just the intervening maps,
      -- keeping Forward intact. State restores the map and the shelf in one paint below.
      local entries, pos = W.history()
      local target = pos
      while target > 1 and zoneOf(entries[target]) and zoneOf(entries[target]) ~= origin do
        target = target - 1
      end
      if zoneOf(entries[target]) == origin then
        quiet = quiet + 1
        for i = pos, target + 1, -1 do wikiAsk("back") end
        quiet = quiet - 1
      end
    end
    st:filterMarker(nil, true)
  end
  return true
end

local function detailBack(move)
  if Hub.where() ~= "hub" then return false end
  if NS.CompendiumMap and NS.CompendiumMap.back(move) then return true end
  local pick, side = Hub.selected(), NS.HubSidePage
  if not pick then return false end
  if side and side.previous and side.previous(pick, move) then return true end
  if pick.kind ~= "spell" then return false end
  if move then
    Hub.select(nil)
    if pick.origin then NS.HubSuggest.returnTo(pick.origin) end
  end
  return true
end

function Hub.canBack()
  if not Hub.on() then return wikiAsk("canBack") end
  if detailBack(false) then return true end
  if giverBack(false) or caveBack(false) then return true end
  if not inStep() then return true end
  return wikiAsk("canBack")
end

function Hub.canForward()
  if not Hub.on() then return wikiAsk("canForward") end
  if Hub.where() == "view" and not inStep() then return false end
  return wikiAsk("canForward")
end

-- Back. On a "view" (all, level, search) the window shows the history's current entry again; the history does not
-- move (State's own back is not used: it only closes the open quest). Out of step on the map or a page (the window
-- was put on the map over a page that is still the current entry): the same. In step: Wiki's back.
function Hub.back()
  if not Hub.on() then return wikiAsk("back") end
  if detailBack(true) then return true end
  if giverBack(true) or caveBack(true) then return true end
  if not inStep() then
    local moved = follow()
    if moved then tell("where", Hub.followPainted) end
    return moved
  end
  local previous = current()
  quiet = quiet + 1
  local moved = wikiAsk("back")
  quiet = quiet - 1
  if not moved then return false end
  if previous and previous.kind == "spell" and previous.search and host and host.state and host.state.find == previous.search then
    windowCall("showView", "search")
    tell("where", true)
    return true
  end
  follow(previous, true)
  tell("where", Hub.followPainted)
  return true
end

function Hub.forward()
  if not Hub.on() then return wikiAsk("forward") end
  if Hub.where() == "view" and not inStep() then return false end
  local previous = current()
  quiet = quiet + 1
  local moved = wikiAsk("forward")
  quiet = quiet - 1
  if not moved then return false end
  follow(previous, true)
  tell("where", Hub.followPainted)
  return true
end

-- (S11 review MF5) The player moved the map to another zone (a crumb, a click on the map, the zone list, "Show on
-- map", a quest opened in another zone: State's "pick", "map" and "open"; the window's state listener calls this, not
-- for the map following the character): one step on the history, so Back returns to the zone before. Only with the
-- hub on and the map shown; nothing while a map entry is being followed. from: the zone before, put on the history
-- first when the history has no map entry yet. -> true when a step was added
function Hub.zoneStep(key, from, bgParent)
  if stepping > 0 or not Hub.on() or type(key) ~= "string" or key == "" then return false end
  if Hub.where() ~= "hub" then return false end
  local W = wiki()
  if not (W and isFn(W.open)) then return false end
  local e = current()
  if not bgParent then
    -- Picking the current quest zone from a saved parent is a new map step.
    local same = zoneOf(e) == key
    if (same or key == from) and not (same and e.variant) then return false end
  end
  quiet = quiet + 1
  if bgParent and type(from) == "string" then
    -- Keep both the quest list and the map that was actually showing when
    -- the player entered a battleground (Kalimdor has no quest zone).
    pcall(W.open, Hub.KIND, from, from ~= "m" .. bgParent and bgParent or nil)
  elseif e == nil and type(from) == "string" and from ~= "" and from ~= key then pcall(W.open, Hub.KIND, from) end
  if leaving and leaving.zone == from and W.visit and zoneOf(current()) == from then
    local visit = W.visit()
    visit.map, visit.bar = leaving.map, leaving.bar
  end
  leaving = nil
  local ok, res = pcall(W.open, Hub.KIND, key)
  quiet = quiet - 1
  if not ok then caught("the hub (a zone step)", res) return false end
  tell("where")
  return res == true
end

---------------------------------------------------------------------------------------------------------------
-- "Show on map"
---------------------------------------------------------------------------------------------------------------

Hub.NO_MAP = "no map of ours for "     -- then the place's label: the caller says it in chat

-- what a refusal calls the place: its label, else its zone's own name (WikiMap.target hands one in), else its key
local function placeName(spec)
  if isTable(spec) then
    for _, k in ipairs({ "label", "name", "zone" }) do
      local v = spec[k]
      if type(v) == "string" and v ~= "" then return v end
    end
  end
  return "that place"
end

-- spec = { zone = the zone key (required), map, x, y (0 to 100, the data's units), floor, label }: notes/hub.md.
-- The window answers false for a zone key no zone record of ours names. No game call. The floor is not acted on
-- here (the window's own floor chip chooses it). Hub.log.last says which way it went.
function Hub.showOnMap(spec)
  Hub.log.shows = Hub.log.shows + 1
  local refused = Hub.NO_MAP .. placeName(spec)
  if not (isTable(spec) and type(spec.zone) == "string" and spec.zone ~= "") then
    Hub.log.last = "show on map: no zone key"
    return false, refused
  end
  if not Hub.liveMap() then Hub.log.last = "show on map: no window" return false, refused end
  -- openZone switches view before the history sees the transition.
  local W, e = wiki(), current()
  if W and W.visit and e and (Hub.where() == "page" or e.kind == "windowView") then
    saveVisit(W.visit(), e.kind, e.id)
  end
  local found, res = windowCall("openZone", spec.zone, { x = spec.x, y = spec.y, map = spec.map })
  if not found then Hub.log.last = "show on map: no window" return false, refused end
  if res ~= true then
    Hub.log.last = "show on map: the window has no " .. spec.zone
    return false, refused
  end
  Hub.log.last = "show on map: " .. spec.zone
  if Hub.on() then Hub.go(Hub.KIND) end
  -- a layer handed with the place (a gathering profession's nodes): the picked dots draw it on our map (S13)
  if type(spec.layer) == "string" and isTable(NS.HubPicks) and isFn(NS.HubPicks.showLayer) then
    local okL, err = pcall(NS.HubPicks.showLayer, spec)
    if not okL then caught("show on map (the layer)", err) end
  end
  return true
end

---------------------------------------------------------------------------------------------------------------
-- What the player picked on the shelf
---------------------------------------------------------------------------------------------------------------

local picked = nil
function Hub.select(row)
  picked = isTable(row) and row or nil
  tell("pick")
  return picked
end
function Hub.selected() return picked end

-- A requested detail temporarily takes the column, leaving the player's card preference alone.
function Hub.sideContent(state)
  if state and state.open == true and state.sel ~= false then return "panel" end
  local kinds = NS.HubSidePage and NS.HubSidePage.KINDS
  if picked and slots.sidePage and (kinds and kinds[picked.kind] or not kinds and picked.kind == "creature") then
    return "sidePage"
  end
  if settings().hideQuestCards == true and not Hub.fullScreen() then return false end
  return "side"
end
-- (M1-241) Full screen keeps every part: the window fills the screen, so there is nothing to cut it for. The parts put
-- away come back while it is full screen (the switches are not shown there); the saved choice is kept for the window.
function Hub.fullScreen()
  local W = NS.Window
  if not (isTable(W) and isFn(W.isFull)) then return false end
  local ok, v = pcall(W.isFull)
  return ok and v == true
end
function Hub.setCardsHidden(hidden)
  settings().hideQuestCards = hidden == true
  tell("column")
end
-- (M1-238) The top bar's column switch pressed. Something beside the map (the cards, or a quest, monster or boss the
-- player asked for, which borrows a column put away): it goes, and the column is put away. Nothing there: the cards
-- come back. `state`: the window's (a quest's page is closed by its own Back). -> true when the column shows now
function Hub.toggleColumn(state)
  local content = Hub.sideContent(state)
  Hub.setCardsHidden(content ~= false)
  if content == "panel" then
    if isTable(state) and isFn(state.back) then
      local ok, err = pcall(state.back, state)
      if not ok then caught("the hub (the column put away)", err) end
    end
  elseif content == "sidePage" then Hub.select(nil) end
  return content == false
end
-- (M1-238) The shelf under the map put away by the top bar's other switch: the saved value alone. What the window
-- shows now is NS.HubShelf.shut(): a giver's quests borrow a shelf put away until Back, which saves nothing.
function Hub.shelfAway() return settings().hideShelf == true end
function Hub.setShelfAway(away)
  settings().hideShelf = away == true
  return away == true
end

local tab = Hub.TAB
function Hub.tab() return tab end
function Hub.setTab(key)
  if type(key) ~= "string" or key == "" then return false end
  if key == tab then return true end
  tab = key
  tell("tab")
  return true
end

function Hub.reset()
  picked, tab = nil, Hub.TAB
end

---------------------------------------------------------------------------------------------------------------
-- The map's entry in the one history
---------------------------------------------------------------------------------------------------------------

do
  local W = wiki()
  if W and isFn(W.register) then
    W.register(Hub.KIND, { section = "map", title = Hub.TITLE, build = function() return { title = Hub.TITLE } end })
  end
  if W and isFn(W.listen) then W.listen(onWiki) end
  if W and isFn(W.beforeLeave) then W.beforeLeave(saveVisit) end
  -- Core's own "we have started" list (no game call; the other files' way). Off-game there is none: then the wiki
  -- view is asked to register just before it is first shown.
  if isFn(NS.onStart) then pcall(NS.onStart, Hub.start) end
end
