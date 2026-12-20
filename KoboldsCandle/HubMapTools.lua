-- Kobold's Candle: the map's tools ON THE TOP BAR: a note mark, the coordinates, Floor, Marks and Zoom (ticket
-- M1-238, 2026-12-18; notes/hub-map-tools.md), and the two switches that put the shelf and the quest column away
-- (ticket M1-241, 2026-12-18; notes/hub-put-away.md). DRAWING: the game only through type() checks and pcall, as the
-- kit (Skin.lua) does. NOT SEEN IN GAME.
--
-- WHAT WAS HERE. Slice S09 (M1-068, 2026-12-13) drew these on the map; on 2026-12-14 the owner saw that in game
-- ("Having buttons on top of the map as well is an issue") and they moved to a strip of ONE line under the map, with
-- a legend and a Full screen button. On 2026-12-17 the owner, on that strip: "The row that has the 4 symbols cords
-- zooms marks and full screen I want gone. Lets get rid of the legend to begin with. Marks on the map can be on the
-- search line. Full screen removed. Cords could go on the search bar or the map." So the strip is gone and the map
-- or the shelf has its height (Hub.lua). NOTHING of ours lies on the map: on it are only marks, dots, rings and the
-- player's arrow, and (M1-241, the owner's one exception, 2026-12-18) the two small handles at its edge (below).
--
-- Where each thing of the strip is now:
--   the legend     the last line of the Marks menu, under a thin rule (T.legendHeight / T.legendPlace, called by
--                  WorldMap.lua's menu while the hub is on)
--   the notes      what the map itself has to say (the dungeon's caption, CandleMap's note, the pins' key): a small
--                  "i" mark at the left end of this group, only while there is something to say; hovered, every line.
--                  The first note is also written beside the mark, in plain sight, where the bar holds it whole
--                  with everything else whole (T.plainOf: the whole note, else its last line).
--   coordinates    the window's own text (NS.Window.view.coords.text). Three forms, each at ONE measured width so
--                  nothing beside it moves: "long" (yours, then the cursor's place after it), "short" (the cursor's
--                  while it is over the map, else yours) and "bare" (the short one's two numbers without its word:
--                  the narrowest bar; the cursor's numbers in the brighter ink, yours in the quiet one). Written
--                  from the place's LEFT edge, so the cursor's place coming and going moves nothing. The bar chooses
--                  (HubBar.lua's arrange); "none" where even the bare numbers have no room. A map that can give none
--                  (a dungeon's own tiles, the character not placed on them) keeps no room for them at all: T.need
--                  answers which forms the map shown can use.
--   a town         under the cursor: named in gold in the coordinates' place. That place is as wide as the widest
--                  town name of the map shown (T.need's `town`, measured on the ruler), so no name moves anything
--                  and NOTHING here ever hides for one. Only on the narrowest bars is the place narrower than a
--                  name: the client then cuts the name with dots.
--   Floor          only where the map shown has more than one floor: "Floor 2 of 2". A press: the next floor.
--   Marks          the Marks menu, hung from this button, opening DOWNWARD (the window's own popup)
--   Zoom           "Zoom" on the whole map, the zoom ("2x") while zoomed, at ONE width
--   Full screen    no button to go in any more. `/candle view full` still switches it (Window.lua). A window that
--                  IS full screen (saved so by the old button) shows "Exit full screen" on the bar (HubBar.lua).
-- And the two switches that put the shelf and the column away (M1-241; notes/hub-put-away.md). A press cuts the WINDOW
-- at the map's edge (NS.HubShelf.setShut: settings.hideShelf; NS.Hub.toggleColumn: settings.hideQuestCards); a press
-- again brings the part back. Where they are is T.PLACE, one word, because the owner picks by picture:
--   "edge"    (built) a small handle ON the map at the middle of its bottom edge (the shelf) and of its right edge
--             (the column), on the line the window is cut at; a chevron points where the window's edge goes
--   "bar"     the two square buttons first built for M1-238 (a small picture of the window, the part drawn in), at
--             this group's right end
--   "corner"  the two handles together at the map's bottom right corner
-- A quest, monster or boss the player asks for borrows a column put away (and a giver's quests a shelf put away)
-- until Back: the switch is drawn in gold while it is borrowed. They never hide while the map shows.
--
-- HOW IT IS BUILT. The parts are children of the top bar's own frame: HubBar.build calls T.attach(barFrame, host,
-- onNeed), HubBar's arrange asks T.need() for the measured widths, chooses the coordinates' form and places the group
-- (T.setForm; the group's root is anchored by the bar). The window's slot "mapTools" still exists and draws nothing:
-- it is what paints this group LAST in a window paint (the zoom, the floor and the coordinates are then all of that
-- paint), hides it with the map and puts its ticker to sleep.
-- Text beside text: anchors only. Every width is the game's own measure (GetStringWidth); none is estimated.
-- No keyboard: nothing here takes or gives the keyboard. A press here never clears an edit box's focus.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local T = NS.HubMapTools or {}
NS.HubMapTools = T
T.STUB = nil

local floor, max, min = math.floor, math.max, math.min
local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function call(o, m, ...)
  if not isTable(o) then return false end
  local f = o[m]
  if not isFn(f) then return false end
  return pcall(f, o, ...)
end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end

-- Sizes
T.GAP = 4              -- between two buttons (Floor, Marks, Zoom; the two switches)
T.SEP = 8              -- between two kinds (the note, the coordinates, the buttons, the switches)
T.SWITCH_W = 26        -- a switch (as tall as the buttons beside it: anchored to them, not sized)
-- a switch's picture of the window: w x h, its column `col` wide at the right, its shelf `shelf` high at the foot
T.ICON = { w = 16, h = 12, col = 5, shelf = 4 }
-- WHERE THE TWO SWITCHES ARE (M1-241; the owner picks by picture, so changing it is this one word, or T.setPlace):
--   "edge"    a small handle on the map's own edge, on the line the window is cut at: the shelf's at the middle of
--             the map's bottom edge, the column's at the middle of its right edge (the owner, 2026-12-18: "buttons
--             will need to be right next to the map or on the map")
--   "corner"  the same two handles together at the map's bottom right corner, where the two cut lines meet
--   "bar"     two small buttons on the top bar, right of Zoom, each a picture of the window with its part drawn in
T.PLACE = "edge"
T.placeNow = T.PLACE
-- a handle: the drawn tab `long` along the edge (odd: its arrow's point is its middle pixel) and `short` across it,
-- on the map at its edge; the press area round it `hitLong` x `hitShort` (the tab centred in it); its arrow `arrow`
-- rows deep; `gap` between the two handles in the corner place
T.HANDLE = { long = 41, short = 12, hitLong = 57, hitShort = 16, arrow = 5, gap = 3 }
-- the two switches' room at the group's right end, with the gap before them and the one between them (none when they
-- are handles on the map's edge)
function T.switchesW() if T.placeNow ~= "bar" then return 0 end return 2 * T.SWITCH_W + T.GAP + T.SEP end
T.NOTE_W = 20          -- the note mark
T.WORDS_GAP = 5        -- the note mark and its first note written beside it
T.MARK = 14            -- a legend mark
T.MARK_GAP = 2         -- a mark and its word
T.ENTRY_GAP = 7        -- a word and the next mark
T.EVERY = 0.1          -- seconds between two reads of the coordinates, the zoom, the floor, the notes
T.ZOOM_IN = 2          -- a press on Zoom on the whole map: this zoom about the map's middle (a step the eye sees)
-- the Zoom button keeps ONE width, the widest of these labels measured, so nothing beside it moves when it changes
-- (the map's zoom is 1 to 4, CandleMap's ZOOM_STEPS; the label shows at most two decimals: "8.88x" is the
-- longest any can read, whatever the digits' widths are)
T.ZOOM_SAMPLES = { "Zoom", "1.25x", "3.2x", "4x", "8.88x" }
-- the coordinates keep ONE width in each form: the widest text the window writes, measured
T.JOIN = "   \194\183   "      -- what the window puts between the cursor's part and yours (Win.placeCoords)
T.CURSOR = "Cursor"            -- the word the window writes before the cursor's place
T.COORD_SAMPLES = { long = { "You 88.8, 88.8" .. T.JOIN .. "Cursor 88.8, 88.8" },
  short = { "Cursor 88.8, 88.8", "You 88.8, 88.8" }, bare = { "88.8, 88.8" } }
T.FORMS = { long = true, short = true, bare = true, none = true }
T.COORD_ROLE = "small"
T.ROLE = "small"       -- the legend's words in the Marks menu (the menu's own rows are in this face)
T.NOTE = "i"           -- the note mark's letter

-- The legend: always these four (the spec, part 10; Revision 2, SF16).
T.LEGEND = {
  { mark = "take", colour = "yellow", word = "take", says = "Yellow !   a quest you can take" },
  { mark = "take", colour = "orange", word = "hard for you", says = "Orange !   a quest that is hard for you" },
  { mark = "take", colour = "blue", word = "repeatable", says = "Blue !   a quest you can do again" },
  { mark = "turnin", colour = "yellow", word = "hand in", says = "Yellow ?   ready to turn in     Grey ?   in progress" },
}
-- the legend in the Marks menu: the rule over it, the air round it, a line's height, the menu's own side pad
T.MENU = { top = 0, rule = 1, pad = 4, line = 18, side = 8 }

-- What the note mark and the two switches say, hovered
T.WORDS = {
  note = "About this map",
  -- (M1-241) a switch's tooltip: what a press does, in plain words (with a part away, the switch is the only sign the
  -- part exists), then what happens to the window
  column = { hide = "Hide the quest column", show = "Show the quest column",
    hideHow = "The window ends at the map's right edge. The map stays where it is.",
    showHow = "The window grows back to the right. The map stays where it is." },
  shelf = { hide = "Hide the table under the map", show = "Show the table under the map",
    hideHow = "The window ends at the map's foot. The map stays where it is.",
    showHow = "The window grows back down. The map stays where it is." },
  lent = "Shown for what you asked for: Back hides it again.",
}
-- a switch's tooltip lines for its state. part: "shelf" | "column"; shown, lent: the switch's own state
function T.switchTip(part, shown, lent)
  local Wd = T.WORDS[part]
  if not isTable(Wd) then return {} end
  local dim = isTable(NS.Skin) and NS.Skin.C and NS.Skin.C.hubDim or nil
  if not shown then return { { text = Wd.show }, { text = Wd.showHow, colour = dim } } end
  local rows = { { text = Wd.hide }, { text = Wd.hideHow, colour = dim } }
  if lent then rows[#rows + 1] = { text = T.WORDS.lent, colour = dim } end
  return rows
end

T.log = { builds = 0, attached = 0, paints = 0, places = 0, coordWrites = 0, noteWrites = 0, reads = 0, marks = 0,
  zooms = 0, floors = 0, columns = 0, shelves = 0, told = 0, last = "nothing yet" }
local bar = nil        -- the one built group (one window, one top bar)

local function K() return NS.Skin end
local function Win() return isTable(NS.Window) and NS.Window or nil end
local function view() local W = Win() return W and isTable(W.view) and W.view or nil end

-- a font string's measured width (the game's own; nil where it cannot be read)
local function measured(fs)
  local ok, v = call(fs, "GetStringWidth")
  if ok and type(v) == "number" and v > 0 then return v end
  return nil
end

-- the zoom shown now, and the label it gives
local function zoomNow()
  local v = view()
  local z = v and isTable(v.zoom) and tonumber(v.zoom.zoom) or 1
  return z or 1
end
local function zoomLabel(z)
  if z > 1 + 1e-6 then return tostring(floor(z * 100 + 0.5) / 100) .. "x" end
  return "Zoom"
end
-- the floor of the map shown -> the button's words, the whole words (the tooltip's first line when they differ);
-- nil where the map has one floor. A floor with a name of its own ("Floor: Lower (2 of 2)") is said short on the
-- button, "Floor 2 of 2", and whole in its tooltip: the bar has little room.
local function floorNow()
  local v = view()
  local f = v and v.floor
  if not isTable(f) then return nil end
  local whole = (type(f.label) == "string" and f.label ~= "") and f.label or nil
  local short = nil
  if tonumber(f.floor) and tonumber(f.of) and not f.fallback and (f.name ~= nil or not whole) then
    short = "Floor " .. tostring(f.floor) .. " of " .. tostring(f.of)
  end
  local mini = (tonumber(f.floor) and tonumber(f.of)) and (tostring(f.floor) .. " / " .. tostring(f.of)) or nil
  return short or whole or "Floor", whole, mini
end
-- the Floor button's words now: "2 / 2" where the bar asked for the short form (its narrowest), else whole
local function floorShown(o) return (o.floorShort and o.floorMini) or o.floorText end

-- The map's own texts at its foot: NS.Window.mapFoot() -> { note, key, noteShown, keyShown, noteText, keyText, hub }
-- (hub = true: the window draws them nowhere, the note mark is the one place that says them). Without that seam:
-- read from NS.Window.built() (map.note, map.legend: CandleMap's own font strings).
function T.foot()
  local W = Win()
  if not W then return nil end
  if isFn(W.mapFoot) then
    local ok, t = pcall(W.mapFoot)
    if ok and isTable(t) then t.from = t.from or "NS.Window.mapFoot" return t end
  end
  local b = isFn(W.built) and W.built() or nil
  local m = isTable(b) and b.map or nil
  if not isTable(m) then return nil end
  local function words(fs)
    local okS, s = call(fs, "IsShown")
    local okT, t = call(fs, "GetText")
    if okS and s == true and okT and type(t) == "string" and t ~= "" then return t end
    return nil
  end
  return { note = m.note, key = m.legend, noteText = words(m.note), keyText = words(m.legend), from = "NS.Window.built()" }
end

-- the notes now: every text the map has to say, in order -> list of strings (may be empty). First the dungeon's
-- caption (NS.Dungeon.shown: "You are inside ..., a dungeon. ... this map is not where you are", "You are on
-- another floor: ...", "You are in: ..."), which Dungeon.lua does not draw on the map while the hub is on; then the
-- map's own note and the pins' key.
function T.notes()
  local out = {}
  local function add(s)
    if type(s) ~= "string" then return end
    local raw = s
    s = s:gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if s ~= "" then
      out[#out + 1] = s
      if #out == 1 then out.raw = raw end              -- the first note as it was written (its lines): T.plainOf
    end
  end
  local Dg = NS.Dungeon
  if isTable(Dg) then
    add(rawget(Dg, "shown"))
    -- the caption's own short wording (what it asks of the player), when the caption is the first note
    if #out == 1 and type(rawget(Dg, "shownShort")) == "string" then out.short = rawget(Dg, "shownShort") end
  end
  local f = T.foot()
  if f then
    add(f.noteText)
    add(f.keyText)
  end
  return out
end

-- shown with every parent (IsVisible when the client answers it, else each IsShown up the parents)
local function visible(fr)
  local okV, v = call(fr, "IsVisible")
  if okV and type(v) == "boolean" then return v end
  for _ = 1, 40 do
    if not isTable(fr) then return true end
    local okS, s = call(fr, "IsShown")
    if okS and s == false then return false end
    local okP, p = call(fr, "GetParent")
    fr = okP and p or nil
  end
  return true
end
T.visible = visible

-- (M1-241) what is beside and under the map now -> the column's content ("side" | "sidePage" | "panel" | false), the
-- column saved away, the shelf shown, the shelf lent (shown for a giver's quests while saved away)
local function partsNow(o)
  local H, HS = NS.Hub, NS.HubShelf
  local content = "side"
  if isTable(H) and isFn(H.sideContent) then
    local ok, c = pcall(H.sideContent, isTable(o.host) and o.host.state or nil)
    if ok then content = c end
  end
  local saved = false
  if isFn(NS.settings) then
    local ok, st = pcall(NS.settings)
    saved = ok and isTable(st) and st.hideQuestCards == true
  end
  local shelf, lent = true, false
  if isTable(HS) and isFn(HS.shut) then
    local ok, v = pcall(HS.shut)
    shelf = not (ok and v == true)
    if shelf and isFn(HS.lent) then
      local okL, l = pcall(HS.lent)
      lent = okL and l == true
    end
  end
  return content, saved, shelf, lent
end

---------------------------------------------------------------------------------------------------------------
-- What the buttons do (the handlers are named press*, never "click": rule 6 of noauto_test.lua)
---------------------------------------------------------------------------------------------------------------

local function setMenuOn(o, on)
  o.menuOn = on == true
  if o.marksR.lit ~= o.menuOn then
    o.marksR.lit = o.menuOn
    o.marksR.paint()
  end
end

-- (M1-241) Zoom, Marks, Floor and the note mark put in the top bar's More list ({ zoom, marks, floor, note = bool })
-- where the bar is too narrow for them (HubBar.lua's arrange decides; it places this group again after) -> changed
function T.setOver(o, over)
  over = isTable(over) and over or {}
  local now = { zoom = over.zoom == true, marks = over.marks == true, floor = over.floor == true, note = over.note == true }
  local was = o.over or {}
  o.over = now
  o.how.over = now
  return (was.zoom == true) ~= now.zoom or (was.marks == true) ~= now.marks or (was.floor == true) ~= now.floor
    or (was.note == true) ~= now.note
end

-- at: what the menu hangs from (the Marks button; the bar's More button while Marks is in its list)
function T.pressMarks(o, at)
  local W = Win()
  if not (W and isFn(W.marksMenu)) then return nil end
  local open = isFn(W.marksMenuShown) and W.marksMenuShown() == true
  T.log.marks = T.log.marks + 1
  -- hung from this button, opening downward (the button is on the top bar): no `up`
  local ok, r = pcall(W.marksMenu, not open, at or o.marksR.b, function() setMenuOn(o, false) end)
  local now = ok and r == true
  setMenuOn(o, now)
  T.log.last = "Marks: " .. (now and "menu open" or ("menu shut" .. (ok and "" or (" (" .. tostring(r) .. ")"))))
  return now
end

function T.pressZoom(o)
  local W = Win()
  if not (W and isFn(W.zoomTo)) then return nil end
  T.log.zooms = T.log.zooms + 1
  local z = zoomNow()
  if z > 1 + 1e-6 then pcall(W.zoomTo, 1, 0.5, 0.5); T.log.last = "Zoom: back to the whole map"
  else pcall(W.zoomTo, T.ZOOM_IN, 0.5, 0.5); T.log.last = "Zoom: " .. T.ZOOM_IN .. "x about the map's middle" end
  T.refresh(o)
  return zoomNow()
end

-- Both layouts use the same Floor action. Cave floors live only on the map.
function T.pressFloor(o)
  local st = isTable(o.host) and o.host.state or nil
  if not (isTable(st) and isFn(st.setFloor)) then
    local W = Win()
    st = W and W.state or nil
  end
  if not (isTable(st) and isFn(st.setFloor)) then return nil end
  T.log.floors = T.log.floors + 1
  local W = Win()
  local ok, err = pcall(W and W.nextFloor or st.setFloor, st)
  T.log.last = "Floor: " .. (ok and "the next floor" or ("failed: " .. tostring(err)))
  T.refresh(o)
  return ok
end

-- (M1-241) The column beside the map put away or brought back (the player's press, saved by NS.Hub.setCardsHidden;
-- the window is cut or grows on the news). -> true when the column shows after the press, nil when the hub cannot be
-- asked
function T.pressColumn(o)
  local H = NS.Hub
  if not (isTable(H) and isFn(H.toggleColumn)) then return nil end
  T.log.columns = T.log.columns + 1
  local ok, r = pcall(H.toggleColumn, isTable(o.host) and o.host.state or nil)
  if not ok then caught("the top bar's column switch", r) end
  T.log.last = "Column: " .. (ok and (r and "brought back" or "put away") or ("failed: " .. tostring(r)))
  T.refresh(o)
  return ok and r == true
end

-- (M1-241) The shelf under the map put away or brought back (saved by NS.HubShelf.setShut). -> true when it shows
function T.pressShelf(o)
  local HS = NS.HubShelf
  if not (isTable(HS) and isFn(HS.setShut) and isFn(HS.shut)) then return nil end
  T.log.shelves = T.log.shelves + 1
  local away = HS.shut() == true
  local ok, err = pcall(HS.setShut, not away)
  if not ok then caught("the top bar's shelf switch", err) end
  T.log.last = "Shelf: " .. (ok and (away and "brought back" or "put away") or ("failed: " .. tostring(err)))
  T.refresh(o)
  return ok and away
end

---------------------------------------------------------------------------------------------------------------
-- Build
---------------------------------------------------------------------------------------------------------------

-- (M1-241) A switch's picture: the window's outline in thin lines and the part the switch stands for, drawn in. Away,
-- the outline ends at the cut (the window as it is now) and the part is a faint outline of where it was. Every
-- piece is a 1-unit line or a block of ours on whole units from the button's centre; nothing is estimated.
--   shown   outline in the button's ink (gold under the mouse), the part filled in the same ink
--   lent    the part filled in gold: shown for what the player asked for, put away again by Back
--   away    the outline around what is left, the part's own outline faint, nothing filled
local function switchIcon(rec, part)
  local Sk, I = K(), T.ICON
  local b = rec.b
  local C = Sk.C
  local x0, y0 = -floor(I.w / 2), floor(I.h / 2)
  local function piece()
    local t = Sk.rect(b, C.hubDim, "ARTWORK")
    return t
  end
  local function put(t, x, y, w, h)
    call(t, "ClearAllPoints")
    call(t, "SetSize", max(1, w), max(1, h))
    call(t, "SetPoint", "TOPLEFT", b, "CENTER", x0 + x, y0 - y)
  end
  rec.part = part
  rec.lines = { piece(), piece(), piece(), piece() }         -- top, bottom, left, right of what is left
  rec.ghost = { piece(), piece(), piece() }                 -- the part's own outline while away (its three free sides)
  rec.fill = piece()
  local cw, sh = I.col, I.shelf
  function rec.after(me, Cn)
    local away = me.shown == false
    local w, h = I.w, I.h
    if away and part == "column" then w = I.w - cw end
    if away and part == "shelf" then h = I.h - sh end
    local ink = me.hover and Cn.hubGold or Cn.hubText
    local L = me.lines
    put(L[1], 0, 0, w, 1); put(L[2], 0, h - 1, w, 1); put(L[3], 0, 0, 1, h); put(L[4], w - 1, 0, 1, h)
    for _, t in ipairs(L) do Sk.fill(t, ink, 0.85) end
    if part == "column" then put(me.fill, I.w - cw, 0, cw, I.h)
    else put(me.fill, 0, I.h - sh, I.w, sh) end
    Sk.fill(me.fill, me.lent and Cn.hubGold or ink, me.lent and 1 or 0.85)
    call(me.fill, away and "Hide" or "Show")
    local G = me.ghost
    if part == "column" then
      put(G[1], I.w - cw, 0, cw, 1); put(G[2], I.w - cw, I.h - 1, cw, 1); put(G[3], I.w - 1, 0, 1, I.h)
    else
      put(G[1], 0, I.h - 1, I.w, 1); put(G[2], 0, I.h - sh, 1, sh); put(G[3], I.w - 1, I.h - sh, 1, sh)
    end
    for _, t in ipairs(G) do
      Sk.fill(t, Cn.hubFaint or Cn.hubDim, 0.9)
      call(t, away and "Show" or "Hide")
    end
  end
  rec.shown = true
  rec.paint()
end
T.switchIcon = switchIcon

-- (M1-241) A handle on the map's own edge, on the line the window is cut at: a tab growing out of the window's
-- border. The top bar's dark fill, the window's own edge colour (Skin.C.edge, the line round the whole window) on its
-- three free sides, its two outer corners cut by one pixel, no line on the side that touches the edge. In it the
-- crumbs' small arrow (HubBar.arrowOf: a triangle of 1-pixel rows), drawn bigger (T.HANDLE.arrow rows: 9, 7, 5, 3,
-- 1), its rows' ends softened (the Close cross's soft squares, HubBar.CROSS_SOFT) so the slope reads as one line.
-- ONE RULE for both handles: the arrow points
-- the way the window's edge goes on a press (shown: in, toward the map; away: out, where the part comes back).
-- Under the mouse it lights as the bar's buttons do (the edge gold, the fill the hover tone, the arrow gold); gold
-- arrow too while the part is borrowed. The drawn tab is T.HANDLE.long x .short; the press area round it is
-- .hitLong x .hitShort (the tab centred in it along the edge, flush at the edge). It lies ON the map (the owner allowed
-- these two there, 2026-12-18), at its edge, above the map's marks. Every piece is on whole pixels from the tab's
-- corner; nothing is estimated.
-- parent: the map's box; part: "shelf" (the bottom edge) | "column" (the right edge) -> rec
function T.handle(parent, part, onPress, tipLines, level)
  local Sk, Hd = K(), T.HANDLE
  if not (isTable(Sk) and isFn(CreateFrame)) then return nil end
  local C = Sk.C
  local okB, b = pcall(CreateFrame, "Button", nil, parent)
  if not (okB and isTable(b)) then return nil end
  local rec = { b = b, box = parent, part = part, shown = true, lent = false, hover = false }
  local across = part == "shelf"                   -- the shelf's lies along the bottom edge, the column's up the right
  local L, S = Hd.long, Hd.short
  call(b, "SetSize", across and Hd.hitLong or Hd.hitShort, across and Hd.hitShort or Hd.hitLong)
  -- above the map's marks: the level of the top bar's own frame (over everything in the map's box), and some
  local okL, lv = call(parent, "GetFrameLevel")
  lv = (okL and type(lv) == "number") and lv or 0
  if type(level) == "number" and level > lv then lv = level end
  call(b, "SetFrameLevel", lv + 5)
  -- the drawn tab: a frame of its own (no mouse: the press is the whole area's), at the edge, centred along it
  local okT, tab = pcall(CreateFrame, "Frame", nil, b)
  tab = (okT and isTable(tab)) and tab or b
  rec.tab = tab
  call(tab, "SetSize", across and L or S, across and S or L)
  call(tab, "SetPoint", across and "BOTTOM" or "RIGHT", b, across and "BOTTOM" or "RIGHT", 0, 0)
  if tab ~= b then call(tab, "EnableMouse", false) end
  -- a piece at `a` along the edge (from the tab's start: its left, or its top) and `d` across it (from the edge,
  -- toward the map's middle), `la` long and `ld` deep
  local function put(t, a, d, la, ld)
    call(t, "ClearAllPoints")
    call(t, "SetSize", across and la or ld, across and ld or la)
    if across then call(t, "SetPoint", "BOTTOMLEFT", tab, "BOTTOMLEFT", a, d)
    else call(t, "SetPoint", "TOPRIGHT", tab, "TOPRIGHT", -d, -a) end
  end
  local function piece(c, layer, alpha) return Sk.rect(tab, c, layer, nil, alpha) end
  -- the fill: the body, and the row under the face between the cut corners
  rec.fill = { piece(C.hubBar or C.bar, "BACKGROUND"), piece(C.hubBar or C.bar, "BACKGROUND") }
  put(rec.fill[1], 1, 0, L - 2, S - 2)
  put(rec.fill[2], 2, S - 2, L - 4, 1)
  -- the edge: its two sides, its face, and the two corner pixels between them (the cut corners)
  rec.edge = { piece(C.edge, "BORDER"), piece(C.edge, "BORDER"), piece(C.edge, "BORDER"), piece(C.edge, "BORDER"),
    piece(C.edge, "BORDER") }
  put(rec.edge[1], 0, 0, 1, S - 2)
  put(rec.edge[2], L - 1, 0, 1, S - 2)
  put(rec.edge[3], 2, S - 1, L - 4, 1)
  put(rec.edge[4], 1, S - 2, 1, 1)
  put(rec.edge[5], L - 2, S - 2, 1, 1)
  -- the arrow: Hd.arrow rows, the widest 2 * rows - 1, the point one pixel; each row's two ends a soft pixel longer
  local rows = Hd.arrow
  local soft = (isTable(NS.HubBar) and tonumber(NS.HubBar.CROSS_SOFT)) or 0.45
  rec.arrow, rec.soft = {}, {}
  for i = 1, rows do
    rec.arrow[i] = piece(C.hubText, "ARTWORK")
    rec.soft[2 * i - 1] = piece(C.hubText, "ARTWORK", soft)
    rec.soft[2 * i] = piece(C.hubText, "ARTWORK", soft)
  end
  local d0 = floor((S - 1 - rows) / 2)             -- the arrow's rows, centred across the tab inside its face
  local mid = floor(L / 2)                         -- L odd: the point's pixel is the middle one
  function rec.paint()
    local Cn = Sk.C
    local lit = rec.hover
    -- shown: the point toward the map's middle (the far row); away: the point toward the edge (the near row)
    for i = 1, rows do
      local wd = 2 * (rows - i) + 1                -- row i from the base: 2 * rows - 1, ..., 3, 1 (the point)
      local d = rec.shown and (d0 + i - 1) or (d0 + rows - i)
      put(rec.arrow[i], mid - (rows - i), d, wd, 1)
      put(rec.soft[2 * i - 1], mid - (rows - i) - 1, d, 1, 1)
      put(rec.soft[2 * i], mid + (rows - i) + 1, d, 1, 1)
    end
    local ink = (lit or rec.lent) and Cn.hubGold or Cn.hubText
    for _, t in ipairs(rec.arrow) do Sk.fill(t, ink, 1) end
    for _, t in ipairs(rec.soft) do Sk.fill(t, ink, soft) end
    for _, t in ipairs(rec.fill) do Sk.fill(t, lit and (Cn.hubPanel2 or Cn.hubBar) or (Cn.hubBar or Cn.bar), 1) end
    for _, t in ipairs(rec.edge) do Sk.fill(t, lit and Cn.hubGold or (Cn.edge or Cn.hubLine), 1) end
  end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function()
      local ok, err = pcall(onPress)
      if not ok then caught("the map's " .. part .. " handle", err) end
    end)
    b:SetScript("OnEnter", function(me)
      rec.hover = true
      rec.paint()
      local lines = isFn(tipLines) and tipLines(rec) or tipLines
      if isFn(Sk.tipShow) then pcall(Sk.tipShow, me, lines) end
    end)
    b:SetScript("OnLeave", function()
      rec.hover = false
      rec.paint()
      if isFn(Sk.tipHide) then pcall(Sk.tipHide) end
    end)
  end
  call(b, "Hide")
  rec.paint()
  return rec
end

-- the handles put on the map's edge for T.placeNow ("edge": each at the middle of its edge; "corner": both at the
-- bottom right corner, the shelf's left of the corner, the column's above it)
local function placeHandles(o)
  local Hd = T.HANDLE
  local s, c = o.shelfH, o.columnH
  if not (s and c) then return end
  local box = s.box
  call(s.b, "ClearAllPoints")
  call(c.b, "ClearAllPoints")
  if T.placeNow == "corner" then
    call(s.b, "SetPoint", "BOTTOMRIGHT", box, "BOTTOMRIGHT", -(Hd.hitShort + Hd.gap), 0)
    call(c.b, "SetPoint", "BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, Hd.hitShort + Hd.gap)
  else
    call(s.b, "SetPoint", "BOTTOM", box, "BOTTOM", 0, 0)
    call(c.b, "SetPoint", "RIGHT", box, "RIGHT", 0, 0)
  end
end

-- (M1-241) Where the two switches are: "edge" | "corner" | "bar" (T.PLACE's words). quiet: no telling the bar (the
-- build). The pressed buttons the tests and scenes use (o.shelfB, o.columnB) follow. -> the place now
function T.setPlace(o, place, quiet)
  if place ~= "bar" and place ~= "edge" and place ~= "corner" then place = T.PLACE end
  if place ~= "bar" and not (o.shelfH and o.columnH) then place = "bar" end   -- no map box to put them on
  T.placeNow = place
  local onBar = place == "bar"
  if o.shelfH then placeHandles(o) end
  T.showSwitches(o)
  o.shelfB = onBar and o.shelfR.b or o.shelfH.b
  o.columnB = onBar and o.columnR.b or o.columnH.b
  o.how.place = place
  if not quiet and isFn(T.tellBar) then T.tellBar(o) end
  return place
end

-- (M1-241) the two switches shown where T.placeNow puts them: the bar's with the bar, the handles with the map (the
-- slot painted: o.handlesOn); none in full screen, which keeps every part (NS.Hub.fullScreen)
function T.showSwitches(o)
  local H = NS.Hub
  local full = isTable(H) and isFn(H.fullScreen) and H.fullScreen() or false
  local onBar = T.placeNow == "bar"
  call(o.shelfR.b, (onBar and not full) and "Show" or "Hide")
  call(o.columnR.b, (onBar and not full) and "Show" or "Hide")
  o.how.switchesHidden = full or nil
  if not (o.shelfH and o.columnH) then return end
  local show = o.handlesOn == true and not onBar and not full
  call(o.shelfH.b, show and "Show" or "Hide")
  call(o.columnH.b, show and "Show" or "Hide")
end

-- the handles shown with the map (the slot painted) and hidden with it
local function showHandles(o, on)
  o.handlesOn = on == true
  T.showSwitches(o)
end

-- The group built on the top bar. parent: the bar's own frame; host: the hub's; onNeed(): called when the room the
-- group needs has changed (a floor came or went, a note, the face), so the bar arranges itself again. -> o | nil
function T.attach(parent, host, onNeed)
  local Sk, HB = K(), NS.HubBar
  if not (Sk and isFn(CreateFrame) and isTable(HB) and isFn(HB.button) and isTable(parent)) then return nil end
  local C = Sk.C
  local root = CreateFrame("Frame", nil, parent)
  call(root, "SetSize", 10, (isTable(HB.SIZE) and tonumber(HB.SIZE.h) or 38) - 2)
  local o = { root = root, host = host, onNeed = onNeed, form = "short", how = {}, notes = {}, noteText = "",
    coordKind = "full", plain = {}, ruleW = {} }
  o.rec = { b = root }                             -- what the bar anchors its search box to
  T.log.attached = T.log.attached + 1

  local dim = C.hubDim
  o.zoomR = HB.button(root, "hug", "Zoom", "button", function() T.pressZoom(o) end, function()
    if zoomNow() > 1 + 1e-6 then
      return { { text = "Zoomed " .. zoomLabel(zoomNow()) }, { text = "Press: back to the whole map.", colour = dim },
        { text = "Or double-click the map. The wheel zooms, a drag moves it.", colour = dim } }
    end
    return { { text = "Zoom in one step" }, { text = "The wheel on the map zooms too; a drag moves it.", colour = dim } }
  end)
  o.marksR = HB.button(root, "hug", "Marks", "button", function() T.pressMarks(o) end, function()
    local rows = { { text = "Marks on this map" }, { text = "Which marks show: quests to take, turn-ins, objectives ...", colour = dim },
      { text = "Your quests' objectives show when the quest is tracked.", colour = dim } }
    if isTable(NS.Pins) and type(NS.Pins.HINT) == "string" then rows[#rows + 1] = { text = NS.Pins.HINT, colour = dim } end
    return rows
  end)
  o.floorR = HB.button(root, "hug", "Floor", "button", function() T.pressFloor(o) end, function()
    local W = Win()
    local rows
    if W and isFn(W.floorTip) then
      local ok, t = pcall(W.floorTip)
      if ok and isTable(t) then rows = {} for i, r in ipairs(t) do rows[i] = r end end
    end
    rows = rows or { { text = "The dungeon's floors" }, { text = "Click: the next floor.", colour = dim } }
    local whole = o.floorWhole or o.floorText
    if whole and whole ~= floorShown(o) then table.insert(rows, 1, { text = whole }) end
    return rows
  end)
  for _, rec in ipairs({ o.zoomR, o.marksR, o.floorR }) do call(rec.fs, "SetWordWrap", false) end
  call(o.floorR.b, "Hide")

  -- (M1-241) the two switches (T.PLACE "bar"), at the group's right end: the shelf's, then the column's (the column is
  -- the window's right part). SWITCH_W square, on the bar's middle line.
  local function tipOf(part)
    return function(rec) return T.switchTip(part, rec.shown ~= false, rec.lent == true) end
  end
  o.shelfR = HB.button(root, "square", "", "button", function() T.pressShelf(o) end, tipOf("shelf"), T.SWITCH_W, T.SWITCH_W)
  o.columnR = HB.button(root, "square", "", "button", function() T.pressColumn(o) end, tipOf("column"), T.SWITCH_W, T.SWITCH_W)
  switchIcon(o.shelfR, "shelf")
  switchIcon(o.columnR, "column")
  o.columnR.place("RIGHT", root, "RIGHT", 0, 0)
  o.shelfR.place("RIGHT", o.columnR.b, "LEFT", -T.GAP, 0)

  -- the note mark: a letter in a small box, shown only while the map has something to say; hovered, every line
  o.noteR = HB.button(root, "square", T.NOTE, "button", nil, function()
    local rows = { { text = T.WORDS.note } }
    for _, s in ipairs(o.notes or {}) do rows[#rows + 1] = { text = s, colour = dim } end
    return rows
  end, T.NOTE_W, T.NOTE_W)
  function o.noteR.after(me, Cn) Sk.ink(me.fs, Cn.hubGold) end
  o.noteR.paint()
  call(o.noteR.b, "Hide")
  -- the first note in plain sight beside the mark (only where the bar gives it room: T.setForm's `words`)
  o.words = Sk.text(root, T.COORD_ROLE, C.hubDim, "OVERLAY")
  call(o.words, "SetJustifyH", "LEFT")
  call(o.words, "SetWordWrap", false)
  call(o.words, "SetMaxLines", 1)
  call(o.words, "Hide")
  -- a ruler: the same face, never shown, no width of its own (a text's whole width, whatever box it is drawn in)
  o.rule = Sk.text(root, T.COORD_ROLE, C.hubDim, "OVERLAY")
  call(o.rule, "SetPoint", "LEFT", root, "LEFT", 0, 0)
  call(o.rule, "Hide")

  -- the coordinates: one text at one measured width, right-aligned, left of the buttons; a town under the cursor
  -- borrows its place (M1-106: mouse-transparent, a pin keeps its own tooltip)
  o.coords = Sk.text(root, T.COORD_ROLE, C.hubDim, "OVERLAY")
  call(o.coords, "SetJustifyH", "LEFT")
  call(o.coords, "SetWordWrap", false)
  call(o.coords, "SetMaxLines", 1)
  o.coordText, o.fixed, o.grew = nil, {}, {}
  T.setCoords(o, "")

  -- the light ticker: the coordinates, the labels, the floor, the notes and the menu's "on" look, only
  -- when one changed (a hidden frame gets no OnUpdate in the game; the slot's hide also takes the ticker off)
  local since = 0
  o.tick = function(_, dt)
    since = since + (tonumber(dt) or 0)
    if since < T.EVERY then return end
    since = 0
    T.refresh(o)
  end
  -- the buttons' own frames, by the names the strip had (tests, scenes); the records above end in R
  o.zoomB, o.marksB, o.floorB, o.noteB = o.zoomR.b, o.marksR.b, o.floorR.b, o.noteR.b
  o.shelfB, o.columnB = o.shelfR.b, o.columnR.b
  -- the same two as handles on the map's edge (built on the map's box: NS.Window.hubHolder("map"))
  local W = Win()
  local okM, box = false, nil
  if W and isFn(W.hubHolder) then okM, box = pcall(W.hubHolder, "map") end
  if okM and isTable(box) then
    local okL, lv = call(parent, "GetFrameLevel")
    lv = (okL and type(lv) == "number") and lv or nil
    o.shelfH = T.handle(box, "shelf", function() T.pressShelf(o) end, tipOf("shelf"), lv)
    o.columnH = T.handle(box, "column", function() T.pressColumn(o) end, tipOf("column"), lv)
  end
  bar = o
  T.setPlace(o, T.placeNow, true)
  T.place(o)
  T.wake(o)
  return o
end

-- the ticker on (shown) or off (hidden: the hub off, another view): -> it changed
function T.wake(o)
  if o.ticking then return false end
  local ok = call(o.root, "SetScript", "OnUpdate", o.tick)
  o.ticking = ok and true or false
  return o.ticking
end
function T.sleep(o)
  if not o.ticking then return false end
  call(o.root, "SetScript", "OnUpdate", nil)
  o.ticking = false
  return true
end

-- the window's text in the form shown: "short" is the cursor's part while there is one, else yours; "bare" is that
-- part without the word it starts with ("Cursor 42.5, 36.5" -> "42.5, 36.5")
function T.formed(text, form)
  text = type(text) == "string" and text or ""
  if form == "none" then return "" end
  local a, b = text:find(T.JOIN, 1, true)
  if form == "short" or form == "bare" then
    if a then text = text:sub(1, a - 1) end
    if form == "bare" then text = text:gsub("^%a+ ", "") end
  elseif a then
    -- both places: YOURS first (it is always there), the cursor's after it (it comes and goes with the cursor), so
    -- the place is filled from its left edge and nothing shifts when the cursor's place appears
    text = text:sub(b + 1) .. T.JOIN .. text:sub(1, a - 1)
  end
  return text
end
-- is the one place a short or bare form shows the CURSOR's (not the character's)?
local function cursorShown(text)
  return type(text) == "string" and text:sub(1, #T.CURSOR + 1) == T.CURSOR .. " "
end

-- the coordinates' form as drawn: none on a map that gives none; never the two places where only yours can be
local function formNow(o)
  local form = T.FORMS[o.form] and o.form or "short"
  if o.coordKind == "none" then return "none" end
  if o.coordKind == "you" and form == "long" then return "short" end
  return form
end

-- what the coordinates' place shows now: a town under the cursor (gold), else the numbers. The bare numbers say
-- whose they are by their ink alone: the cursor's in the brighter text ink ("cursor"), yours in the quiet one.
local function showCoords(o)
  local Sk = K()
  local name = o.placeName
  local form = formNow(o)
  local text = name or T.formed(o.coordText, form)
  local ink = (name and "town") or ((form == "bare" and cursorShown(o.coordText)) and "cursor") or "you"
  if text ~= o.coordShown or ink ~= o.coordInk then
    o.coordShown, o.coordInk, o.coordNamed = text, ink, name ~= nil
    call(o.coords, "SetText", text)
    if Sk then Sk.ink(o.coords, (ink == "town" and Sk.C.hubGold) or (ink == "cursor" and Sk.C.hubText) or Sk.C.hubDim) end
  end
  call(o.coords, (text ~= "" and form ~= "none") and "Show" or "Hide")
end

-- the coordinates' text written (only when it changed)
function T.setCoords(o, text)
  text = type(text) == "string" and text or ""
  if text == o.coordText then return false end
  o.coordText = text
  T.log.coordWrites = T.log.coordWrites + 1
  showCoords(o)
  return true
end

-- the widest of some sample texts, measured on a font string of ours (then its own text put back) -> width | nil
local function widestOf(fs, samples)
  local okG, was = call(fs, "GetText")
  call(fs, "SetWidth", 0)
  local widest = nil
  for _, s in ipairs(samples) do
    call(fs, "SetText", s)
    local wd = measured(fs)
    if not wd then widest = nil break end
    if not widest or wd > widest then widest = wd end
  end
  call(fs, "SetText", (okG and type(was) == "string") and was or "")
  return widest and floor(widest + 0.999) or nil
end
-- (M1-236) the small face taken late (Skin.faceEpoch): the widths kept below were measured in the fall back
local function faceNow(o)
  local Sk = K()
  local e = Sk and Sk.faceEpoch or 0
  if o.faceEpoch ~= e then o.faceEpoch, o.zoomFixed, o.fixed, o.ruleW, o.ruled = e, nil, {}, {}, 0 end
end
-- a text's whole width in the coordinates' face, on the ruler (kept a text; forgotten with the face) -> width | nil
local function ruled(o, text)
  faceNow(o)
  local wd = o.ruleW[text]
  if wd == nil then
    if (o.ruled or 0) > 300 then o.ruleW, o.ruled = {}, 0 end      -- (towns' names: never more than a zone's worth)
    call(o.rule, "SetText", text)
    local m = measured(o.rule)
    wd = m and floor(m + 0.999) or false
    o.ruleW[text], o.ruled = wd, (o.ruled or 0) + 1
  end
  return wd or nil
end
-- The towns the map shown can name under the cursor (CandleMap's own list for the zone shown; a point two names
-- quarrel over is never named). Tests may put their own function here. -> { { name = ... }, ... } | nil
function T.places()
  local W = Win()
  if not (W and isFn(W.built)) then return nil end
  local ok, b = pcall(W.built)
  local map = ok and isTable(b) and b.map or nil
  local pl = isTable(map) and map.places or nil
  return isTable(pl) and isTable(pl.points) and pl.points or nil
end
-- the widest of those names, measured on the ruler (each name once) -> width | nil (no town, or no measure)
local function townWidth(o)
  local ok, pts = pcall(T.places)
  if not (ok and isTable(pts)) then return nil end
  local widest = nil
  for _, p in ipairs(pts) do
    if isTable(p) and type(p.name) == "string" and not p.conflict then
      local wd = ruled(o, p.name)
      if wd and (not widest or wd > widest) then widest = wd end
    end
  end
  return widest
end
-- the Zoom label's one width: the widest sample label, measured on the button's own text
local function zoomWidth(o)
  faceNow(o)
  if o.zoomFixed == nil then o.zoomFixed = widestOf(o.zoomR.fs, T.ZOOM_SAMPLES) or false end
  return o.zoomFixed or nil
end
-- the coordinates' one width in a form (it only ever grows: a text wider than the samples is measured when written;
-- forgotten at a late take of the small face, the text that once made it grow is measured again)
local function coordWidth(o, form)
  faceNow(o)
  if not T.COORD_SAMPLES[form] then return nil end
  if o.fixed[form] == nil then
    local was = o.coordShown
    local wd = widestOf(o.coords, T.COORD_SAMPLES[form])
    if wd and o.grew[form] then
      local g = widestOf(o.coords, { o.grew[form] })
      if g and g > wd + 0.5 then wd = g end
    end
    o.fixed[form] = wd or false
    call(o.coords, "SetText", was or "")
  end
  return o.fixed[form] or nil
end
-- a hug button's width as placed: its label's (Zoom's fixed one, else its own text measured) and its padding
local function buttonWidth(o, rec)
  local wd
  if rec == o.zoomR then wd = zoomWidth(o) else
    call(rec.fs, "SetWidth", 0)
    wd = measured(rec.fs)
  end
  return wd and (floor(wd + 0.999) + 2 * (rec.padX or 12)) or nil
end
T.buttonWidth = buttonWidth
-- (M1-241) the Floor button at its narrowest ("2 / 2" where the map gives that short wording), by the game's measure;
-- 0 on a map with one floor
function T.floorLeast(o)
  if not (o and o.floorText ~= nil) then return 0 end
  local fs = o.floorR.fs
  call(fs, "SetText", o.floorText)
  local bw = buttonWidth(o, o.floorR) or 0
  if o.floorMini then
    call(fs, "SetText", o.floorMini)
    local sw = buttonWidth(o, o.floorR)
    if sw and sw < bw then bw = sw end
  end
  call(fs, "SetText", floorShown(o) or "")
  return bw
end
-- (M1-241) the map zoomed in now (the bar's More list words its Zoom line by it)
function T.zoomed() return zoomNow() > 1 + 1e-6 end

-- The room the group needs, by the game's own measures -> { fixed, long, short, bare, none = 0, forms, words,
-- floorSave, measured } where `fixed` is everything but the coordinates (the two switches when they are on the bar,
-- Zoom and Marks unless the bar put them in its More list, Floor when the map has floors, the note mark when the map
-- says something, the gaps) and long / short / bare are the coordinates in that form with
-- the gap before them.
-- forms: the forms the map shown can use, widest first ({} on a map that gives no coordinates: no room is kept).
-- town: the room the widest town name of the map shown needs in the coordinates' place, with the gap (0: no town).
-- words: what the first note costs written beside its mark, widest wording first ({} with no note).
-- wordsShort: which of them is the note's own short wording (nil: it gave none).
-- floorSave: what the Floor button gives back when it reads "2 / 2" in place of "Floor 2 of 2" (0 with no floors).
-- measured = false: a width could not be read (the bar then gives the group what it last placed).
function T.need(o)
  local known = true
  local fixed = T.switchesW()
  local over = o.over or {}
  local nB = 0
  for _, rec in ipairs({ o.zoomR, o.marksR }) do
    if not over[rec == o.zoomR and "zoom" or "marks"] then
      local bw = buttonWidth(o, rec)
      if not bw then known = false else fixed = fixed + bw end
      nB = nB + 1
    end
  end
  if nB == 2 then fixed = fixed + T.GAP end
  local floorSave = 0
  if o.floorText ~= nil and not over.floor then
    local fs = o.floorR.fs
    call(fs, "SetText", o.floorText)
    local bw = buttonWidth(o, o.floorR)
    if not bw then known = false else fixed = fixed + bw + (nB > 0 and T.GAP or 0) end
    if bw and o.floorMini then
      call(fs, "SetText", o.floorMini)
      local sw = buttonWidth(o, o.floorR)
      if sw and sw < bw then floorSave = bw - sw end
    end
    call(fs, "SetText", floorShown(o) or "")
  end
  local words = {}
  if (o.noteText or "") ~= "" and not over.note then
    fixed = fixed + T.SEP + T.NOTE_W
    for i, s in ipairs(o.plain) do
      local wd = ruled(o, s)
      if not wd then words = {} break end
      words[i] = wd + T.WORDS_GAP
    end
  end
  local long, short, bare = coordWidth(o, "long"), coordWidth(o, "short"), coordWidth(o, "bare")
  if not (long and short and bare) then known = false end
  local kind = o.coordKind
  local forms = (kind == "none" and {}) or (kind == "you" and { "short", "bare" }) or { "long", "short", "bare" }
  if kind == "you" then long = short end
  local tw = #forms > 0 and townWidth(o) or nil
  return { fixed = fixed, long = (long or 0) + T.SEP, short = (short or 0) + T.SEP, bare = (bare or 0) + T.SEP, none = 0,
    forms = forms, town = tw and (tw + T.SEP) or 0, words = words, wordsShort = (#words > 0) and o.plainShort or nil,
    floorSave = floorSave, measured = known }
end

-- Every part put in its place for the form now. Everything is anchored to its neighbour (or the group's right end)
-- and centred on the bar's middle line; the widths are the game's own measures. -> the group's width
function T.place(o)
  local Sk = K()
  if not (o and Sk) then return 0 end
  T.log.places = T.log.places + 1
  o.placedEpoch = Sk.faceEpoch                      -- (M1-236) T.refresh places again when the small face took since
  local root = o.root
  local over = o.over or {}
  local hasFloor, hasNote = o.floorText ~= nil, (o.noteText or "") ~= ""
  local showNote = hasNote and not over.note           -- (M1-241) the note mark in the bar's More list: not here
  local need = T.need(o)
  o.needNow = need

  -- from the group's right end leftward: the two switches (M1-241, when they are on the bar), Zoom, Marks, Floor;
  -- each only while the bar has not put it in its More list (HubBar.lua, the narrowest bars)
  local zw = zoomWidth(o)
  call(o.zoomR.fs, "SetWidth", zw or 0)
  call(o.zoomR.fs, "SetJustifyH", zw and "CENTER" or "LEFT")
  local lead = nil                                  -- the leftmost button placed so far
  local function chain(rec, on)
    call(rec.b, on and "Show" or "Hide")
    if not on then return end
    if lead then rec.place("RIGHT", lead.b, "LEFT", -T.GAP, 0)
    else rec.place("RIGHT", root, "RIGHT", -T.switchesW(), 0) end
    lead = rec
  end
  chain(o.zoomR, not over.zoom)
  chain(o.marksR, not over.marks)
  chain(o.floorR, hasFloor and not over.floor)
  lead = lead or { b = root, isRoot = true }

  -- the coordinates: written from the left edge of their one place, which ends a gap left of the leftmost button
  -- (no room at all on a map that gives none). The place is the form's own width, or wider when the bar gave it
  -- the room of the map's widest town name (o.slot).
  local form = formNow(o)
  local cw = form ~= "none" and coordWidth(o, form) or nil
  if cw and o.slot and o.slot > cw then cw = o.slot end
  call(o.coords, "ClearAllPoints")
  local leadGap = lead.isRoot and -T.switchesW() or -T.SEP   -- no button: from the group's right end
  call(o.coords, "SetPoint", "RIGHT", lead.b, lead.isRoot and "RIGHT" or "LEFT", leadGap, 0)
  call(o.coords, "SetWidth", cw or 0)
  showCoords(o)
  if not cw then call(o.coords, "Hide") end

  -- the first note in plain sight: between the mark and the coordinates, at its own measured width
  local wordText = showNote and o.wordsIx and o.plain[o.wordsIx] or nil
  local ww = wordText and ruled(o, wordText) or nil
  if ww then
    call(o.words, "SetText", wordText)
    call(o.words, "ClearAllPoints")
    call(o.words, "SetPoint", "RIGHT", lead.b, lead.isRoot and "RIGHT" or "LEFT", leadGap - (cw and (cw + T.SEP) or 0), 0)
    call(o.words, "SetWidth", ww)
    call(o.words, "Show")
  else
    wordText = nil
    call(o.words, "Hide")
  end

  -- the note mark: left of the coordinates and its own words (their widths are numbers of ours, set above), as
  -- tall as the buttons
  local nb = o.noteR.b
  if showNote then
    local off = -leadGap + (cw and (cw + T.SEP) or 0) + (ww and (ww + T.WORDS_GAP) or 0)
    call(nb, "ClearAllPoints")
    call(nb, "SetPoint", "TOPRIGHT", lead.b, lead.isRoot and "TOPRIGHT" or "TOPLEFT", -off, 0)
    call(nb, "SetPoint", "BOTTOMRIGHT", lead.b, lead.isRoot and "BOTTOMRIGHT" or "BOTTOMLEFT", -off, 0)
    call(nb, "SetWidth", T.NOTE_W)
    call(nb, "Show")
  else
    call(nb, "Hide")
  end

  local width = need.fixed - ((o.floorShort and o.floorMini) and need.floorSave or 0) + (cw and (cw + T.SEP) or 0)
    + (ww and (ww + T.WORDS_GAP) or 0)
  call(root, "SetWidth", max(1, width))
  o.width = width

  local how = o.how
  how.form, how.coords, how.floor, how.note, how.measured, how.width = form, cw ~= nil, hasFloor, hasNote, need.measured, width
  how.floorShort = hasFloor and o.floorShort == true and o.floorMini ~= nil
  how.words, how.kind, how.slot = wordText or false, o.coordKind, cw
  return width
end

-- the bar chose the coordinates' form ("long" | "short" | "bare" | "none"), at its narrowest the Floor button's short
-- words, and whether the first note is written beside its mark (words: which wording of T.need's `words`, nil for
-- none), and how wide the coordinates' place is when it is wider than the form (slot: room for a town's name):
-- placed for them -> the group's width
function T.setForm(o, form, floorShort, words, slot)
  o.form = T.FORMS[form] and form or "short"
  o.slot = (type(slot) == "number" and slot > 0) and slot or nil
  o.floorShort = floorShort == true
  o.wordsIx = (type(words) == "number" and o.plain[words]) and words or nil
  return T.place(o)
end

-- the room needed changed (a floor, a note, a wider text, the face): the bar arranges itself again and places this
-- group through T.setForm; with no bar to tell, the group places itself
local function tell(o)
  T.log.told = T.log.told + 1
  local placed = T.log.places
  if isFn(o.onNeed) then
    local ok, err = pcall(o.onNeed)
    if not ok then caught("the top bar (the map's tools)", err) end
  end
  if T.log.places == placed then T.place(o) end       -- the bar did not arrange (not painted yet): placed here
end
T.tellBar = tell

-- A town under the cursor, named in the coordinates' place at once (not at the slower timer). root: not used (the
-- window hands the slot's frame; there is one group).
function T.showPlace(root, name)
  local o = bar
  if type(name) ~= "string" or name == "" then name = nil end
  if o and o.placeName ~= name then
    o.placeName = name
    showCoords(o)                                     -- its text and ink only: nothing is placed again, nothing moves
  end
end

-- The first note's wordings for the bar, widest first: the whole note on one line, then its last line alone when it
-- has more than one (a dungeon's caption is two: where you are, then what to do about it), then the note's own short
-- wording when its writer gave one (`short`: NS.Dungeon.shownShort, "Pick the floor you are on."). -> list (may be
-- empty)
function T.plainOf(raw, short)
  if type(raw) ~= "string" then return {} end
  local lines = {}
  for line in raw:gmatch("[^\r\n]+") do
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line ~= "" then lines[#lines + 1] = line end
  end
  if #lines == 0 then return {} end
  local out = { table.concat(lines, " ") }
  if #lines > 1 then out[2] = lines[#lines] end
  if type(short) == "string" and short ~= "" and short ~= out[#out] then out[#out + 1] = short end
  return out
end

-- the notes' text kept (only when it changed) -> changed
function T.setNotes(o, list)
  local text = table.concat(list or {}, T.JOIN)
  if text == o.noteText then return false end
  o.notes, o.noteText = list or {}, text
  o.plain = T.plainOf(list and (list.raw or list[1]) or nil, list and list.short or nil)
  -- which wording is the writer's own short one (the bar keeps that one before the leading crumbs)
  o.plainShort = (list and type(list.short) == "string" and o.plain[#o.plain] == list.short) and #o.plain or nil
  T.log.noteWrites = T.log.noteWrites + 1
  return true
end

-- what coordinates the map shown can give: "full" (the cursor's place and yours: a zone's map), "you" (a dungeon's
-- own tiles with the character placed on them: no cursor's place there) or "none" (those tiles, nobody placed)
local function kindNow(ct)
  local W = Win()
  local art = nil
  if W and isFn(W.artShown) then
    local ok, a = pcall(W.artShown)
    art = ok and a or nil
  end
  if not art then return "full" end
  return ct ~= "" and "you" or "none"
end

-- (M1-241) the two switches' look from what is beside and under the map now -> one changed
local function paintSwitches(o)
  if not (o.columnR and o.shelfR) then return false end
  local content, saved, shelf, lentShelf = partsNow(o)
  local col = content ~= false
  local lent = col and saved and content ~= "side"
  local changed = false
  if o.columnR.shown ~= col or o.columnR.lent ~= lent then
    o.columnR.shown, o.columnR.lent = col, lent
    o.columnR.paint()
    changed = true
  end
  if o.shelfR.shown ~= shelf or o.shelfR.lent ~= lentShelf then
    o.shelfR.shown, o.shelfR.lent = shelf, lentShelf
    o.shelfR.paint()
    changed = true
  end
  for _, h in ipairs({ { o.columnH, col, lent }, { o.shelfH, shelf, lentShelf } }) do
    local r = h[1]
    if r and (r.shown ~= h[2] or r.lent ~= h[3]) then
      r.shown, r.lent = h[2], h[3]
      r.paint()
      changed = true
    end
  end
  o.how.switches = { shelf = shelf and (lentShelf and "lent" or "shown") or "away",
    column = col and (lent and "lent" or "shown") or "away" }
  return changed
end
T.paintSwitches = paintSwitches

-- the labels, the floor, the notes and the menu's look from what the window says now; the
-- coordinates. Cheap: each is compared with what was drawn, and only a change is written (and only a change of the
-- room needed tells the bar).
function T.refresh(o)
  local Sk = K()
  if not (o and Sk) then return end
  T.log.reads = T.log.reads + 1
  local again = false
  local zl = zoomLabel(zoomNow())
  if zl ~= o.zoomText then o.zoomText = zl; call(o.zoomR.fs, "SetText", zl) end   -- Zoom keeps its one width: nothing moves
  local ft, whole, mini = floorNow()
  if ft ~= o.floorText or mini ~= o.floorMini then
    o.floorText, o.floorMini = ft, mini
    if ft then call(o.floorR.fs, "SetText", floorShown(o)) end
    again = true
  end
  o.floorWhole = whole
  -- a note came, went or reads differently: the mark's room, and what its words beside it need
  if T.setNotes(o, T.notes()) then again = true end
  paintSwitches(o)

  local v = view()
  local c = v and v.coords
  local ct = isTable(c) and type(c.text) == "string" and c.text or ""
  local kind = kindNow(ct)
  if kind ~= o.coordKind then o.coordKind, again = kind, true end
  local wrote = T.setCoords(o, ct)
  local form = formNow(o)
  if wrote and ct ~= "" and form ~= "none" and o.fixed[form] and not o.placeName then
    -- a text wider than the one width (a coordinate of 100.0): the width grows once, and the bar is told
    local okW, wd = call(o.coords, "GetUnboundedStringWidth")
    if okW and type(wd) == "number" and wd > o.fixed[form] + 0.5 then
      o.fixed[form], o.grew[form] = floor(wd + 0.999), T.formed(ct, form)
      again = true
    end
  end
  -- the towns of the map shown changed (another zone, its list read): the room their widest name needs
  local tw = (kind ~= "none") and townWidth(o) or nil
  if tw ~= o.townTold then o.townTold, again = tw, true end
  -- (M1-236) the small face taken late: no text changed, the letters did (its kept widths are forgotten by faceNow)
  if o.placedEpoch ~= Sk.faceEpoch then again = true end
  if again then tell(o) end
  if o.menuOn then                                  -- shut by a click outside, Escape or another popup
    local W = Win()
    if W and isFn(W.marksMenuShown) and W.marksMenuShown() ~= true then setMenuOn(o, false) end
  end
end

---------------------------------------------------------------------------------------------------------------
-- The legend as the last line of the Marks menu (M1-238). WorldMap.lua's menu calls both while the hub is on:
--   T.legendHeight(menu, width) -> the height the legend needs under the rows (it is built on the first call)
--   T.legendPlace(menu, y, width, level)   y: where the rows end, from the menu's top; nil: hidden (the hub off)
-- One line when the four marks and words fit the menu by MEASURE, else two lines of two. Each mark is anchored to the
-- word before it and each word to its own mark. It takes no mouse: a click on it is a click on the menu's ground.
---------------------------------------------------------------------------------------------------------------

local legends = setmetatable({}, { __mode = "k" })   -- a menu's frame -> its legend (no field is written on a frame)

local function legendOf(m)
  local L = legends[m]
  if L then return L end
  local Sk = K()
  if not (Sk and isFn(CreateFrame) and isTable(m)) then return nil end
  local C = Sk.C
  local f = CreateFrame("Frame", nil, m)
  call(f, "EnableMouse", false)
  L = { frame = f, entries = {}, lines = 1 }
  L.rule = Sk.rect(f, C.line or C.hubLine, "ARTWORK")      -- the menu's own colours (the kit's, not the hub's)
  for i, e in ipairs(T.LEGEND) do
    local mk = Sk.mark(f)
    call(mk.frame, "EnableMouse", false)
    mk:Set(e.mark, e.colour, T.MARK)
    local fs = Sk.text(f, T.ROLE, C.dim or C.hubDim, "OVERLAY")
    call(fs, "SetText", e.word)
    call(fs, "SetWordWrap", false)
    L.entries[i] = { mark = mk, word = fs, def = e }
  end
  legends[m] = L
  return L
end
function T.legendOf(m) return legends[m] end

-- how the entries break into lines for a menu `width` wide -> { first entry of line 2 | nil }, measured
local function legendBreak(L, width)
  local M = T.MENU
  local room = width - 2 * M.side
  local ws, known = {}, true
  for i, e in ipairs(L.entries) do
    call(e.word, "SetWidth", 0)
    local wd = measured(e.word)
    if not wd then known = false wd = 0 end
    ws[i] = T.MARK + T.MARK_GAP + floor(wd + 0.999)
  end
  local n = #ws
  local total = (n - 1) * T.ENTRY_GAP
  for i = 1, n do total = total + ws[i] end
  if known and total <= room then return nil, true end
  -- two lines: as many entries on the first as fit (at least one, at most all but one)
  local used, cut = 0, 2
  for i = 1, n - 1 do
    used = used + ws[i] + (i > 1 and T.ENTRY_GAP or 0)
    if i > 1 and used > room then break end
    cut = i + 1
  end
  if not known then cut = floor(n / 2) + 1 end
  return cut, known
end

function T.legendHeight(m, width)
  local L = legendOf(m)
  if not L then return 0 end
  local M = T.MENU
  local cut = legendBreak(L, tonumber(width) or 250)
  L.cut = cut
  L.lines = cut and 2 or 1
  return M.top + M.rule + M.pad + L.lines * M.line + M.pad
end

function T.legendPlace(m, y, width, level)
  local L = y and legendOf(m) or legends[m]
  if not L then return 0 end
  if not y then call(L.frame, "Hide") L.shown = false return 0 end
  local M = T.MENU
  width = tonumber(width) or 250
  local h = T.legendHeight(m, width)
  local f = L.frame
  call(f, "ClearAllPoints")
  call(f, "SetPoint", "TOPLEFT", m, "TOPLEFT", 0, -y)
  call(f, "SetSize", width, h)
  if level then call(f, "SetFrameLevel", level + 1) end
  call(L.rule, "ClearAllPoints")
  call(L.rule, "SetPoint", "TOPLEFT", f, "TOPLEFT", M.side, -M.top)
  call(L.rule, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -M.side, -M.top)
  call(L.rule, "SetHeight", M.rule)
  local top = M.top + M.rule + M.pad
  local prev
  for i, e in ipairs(L.entries) do
    local mf = e.mark.frame
    call(mf, "ClearAllPoints")
    local line = (L.cut and i >= L.cut) and 2 or 1
    if i == 1 or i == L.cut then
      call(mf, "SetPoint", "LEFT", f, "TOPLEFT", M.side, -(top + (line - 1) * M.line + M.line / 2))
    else
      call(mf, "SetPoint", "LEFT", prev.word, "RIGHT", T.ENTRY_GAP, 0)
    end
    call(e.word, "ClearAllPoints")
    call(e.word, "SetPoint", "LEFT", mf, "RIGHT", T.MARK_GAP, 0)
    call(e.word, "Show")
    prev = e
  end
  call(f, "Show")
  L.shown, L.y, L.h, L.w = true, y, h, width
  return h
end

---------------------------------------------------------------------------------------------------------------
-- The window's slot "mapTools": it draws nothing (its holder is one unit at the bar's foot). The window builds it
-- with the hub on, paints it LAST in each paint of the map and hides it with the map.
---------------------------------------------------------------------------------------------------------------

local function build(parent, host)
  T.log.builds = T.log.builds + 1
  if bar and host and not bar.host then bar.host = host end
  return parent
end

local function layout(root, w, h)
  local o = bar
  if not o then return end
  T.wake(o)
end

local function paint(root, scopes, env)
  local o = bar
  if not o then return end
  T.log.paints = T.log.paints + 1
  showHandles(o, true)
  T.wake(o)
  T.refresh(o)                                    -- only what changed is written and placed again (review N2)
end

local function hide(root)
  local o = bar
  if not o then return end
  T.sleep(o)
  showHandles(o, false)
  if o.menuOn then
    local W = Win()
    if W and isFn(W.marksMenu) then pcall(W.marksMenu, false) end
    setMenuOn(o, false)
  end
end

-- the built group (tests, scenes, a status command); the argument is not used: there is one
function T.parts(root) return bar end

T.def = { key = "mapTools", build = build, layout = layout, paint = paint, hide = hide }
if isTable(NS.Hub) and isFn(NS.Hub.slot) then NS.Hub.slot(T.def) end
