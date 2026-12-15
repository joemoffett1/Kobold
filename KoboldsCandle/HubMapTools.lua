-- Kobold's Candle: the strip of ONE line under the hub's map: the legend, the map's notes, the coordinates and the
-- buttons Floor, Marks, Zoom and Full screen (slice S09 of the one-window plan, ticket M1-068, 2026-12-13; moved OFF
-- the map on 2026-12-14; notes/hub-map-tools.md). DRAWING: the game only through type() checks and pcall, as the kit
-- (Skin.lua) does. It fills the slot "mapTools" (notes/hub.md 3.3.2), whose holder is NS.Hub.rects' `tools`
-- rectangle: directly under the map, above the shelf's tab strip, as wide as the map.
--
-- WHY A STRIP. The owner saw the first build in game on 2026-12-14: "Having buttons on top of the map as well is an
-- issue. I'd rather some area be taken from the margins at the top or anywhere that makes sense". So NOTHING of ours
-- lies on the map any more: on it are only marks, dots, rings and the player's arrow. The strip is paid for by the
-- top bar (52 high before, 38 now).
--
-- Left to right:
--   the legend    fixed, four entries: take, hard for you, repeatable, hand in. Each mark is anchored to the word
--                 before it and each word to its own mark. Hovered: the four in words (a tooltip).
--   the notes     what the map itself has to say: the dungeon's caption (NS.Dungeon.shown: "You are inside ...
--                 this map is not where you are", not drawn on the map while the hub is on), then NS.Window.mapFoot():
--                 CandleMap's note, "Map pieces for ... are not known yet", a dungeon's "Entrance: ...", the pins' key. ONE line between the legend and the
--                 coordinates, anchored at both ends; a longer text is cut by the game with its own ellipsis and
--                 read whole in a tooltip. With the hub on the window draws these texts nowhere else.
--   coordinates   the window's own text (NS.Window.view.coords.text), at ONE measured width so nothing beside it
--                 moves when the cursor's part comes and goes. Read on a timer of 0.1 s; written only when changed.
--   Floor         only where the map shown has more than one floor (NS.Window.view.floor): "Floor 2 of 2". A press:
--                 the next floor (the state's setFloor, as the old chip on the map did).
--   Marks         today's Marks menu, through the window's own popup way: NS.Window.marksMenu(show, anchor, onClose,
--                 true) hangs it from this button, opening UPWARD (over the map, while it is open). No popup of ours.
--   Zoom          reads "Zoom" on the whole map, "Zoom 2x" while zoomed, at ONE width (the widest label, measured).
--                 A press while zoomed: back to the whole map; on the whole map: 2x about the middle.
--   Full screen   NS.Window.setFull(); reads "Restore" while the window is full screen.
-- What gives way in a narrow strip, by MEASURED widths (GetStringWidth), never estimated: the buttons always show
-- (a long Floor label is cut before a button goes). THE NOTE COMES BEFORE THE LEGEND (review of 2026-12-14, Should
-- fix 3: a note was squeezed to 70 while the legend kept all its words; the legend's words are in its tooltip, the
-- note is said nowhere else): while a note would be cut, the legend first loses its words (the marks stay), then
-- goes, and only a note too long even for that is cut (by the game, with its ellipsis; whole in its tooltip). Then,
-- narrower still, the coordinates go, and last the note (under T.NOTE_MIN of room it reads as nothing). With no
-- note: the legend's words, the legend, the coordinates, in that order. With the same note, nothing that shows at
-- one width is missing at a wider one.
-- The strip takes the mouse and the wheel everywhere (the wheel over it does nothing: it never zooms the map).
-- The "Game's map" button is not drawn (the recommended answer of M1-068-D1).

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

-- Sizes
T.PAD = 8              -- from the strip's left and right ends
T.GAP = 5              -- between two buttons
T.SEP = 12             -- between two groups (the legend, the notes, the coordinates, the buttons)
T.MARK = 14            -- a legend mark
T.MARK_GAP = 3         -- a mark and its word
T.ENTRY_GAP = 10       -- a word and the next mark
T.MARKS_GAP = 6        -- two marks, when the words are dropped
T.NOTE_MIN = 70        -- a CUT note shows only with this much room (less reads as nothing); a shorter note needs its own width
T.FLOOR_MIN = 36       -- the Floor label is never cut under this
T.EVERY = 0.1          -- seconds between two reads of the coordinates, the zoom, full screen, the floor and the notes
T.ZOOM_IN = 2          -- a press on Zoom on the whole map: this zoom about the map's middle (a step the eye sees)
-- the Zoom button keeps ONE width, the widest of these labels measured, so nothing beside it moves when it changes
-- (the map's zoom is 1 to 4, CandleMap's ZOOM_STEPS; the label shows at most two decimals: "Zoom 8.88x" is the
-- longest any can read, whatever the digits' widths are)
T.ZOOM_SAMPLES = { "Zoom", "Zoom 1.25x", "Zoom 3.2x", "Zoom 4x", "Zoom 8.88x" }
-- the coordinates keep ONE width too: the widest text the window writes ("Cursor x, y   .   You x, y"), measured
T.COORD_SAMPLES = { "Cursor 88.8, 88.8   \194\183   You 88.8, 88.8" }
T.ROLE = "line"        -- the legend's words and the notes (Arial Narrow 12)
T.COORD_ROLE = "small"
T.NOTE_JOIN = "   \194\183   "

-- The legend: always these four, whatever the map shows (the spec, part 10; Revision 2, SF16). `says`: its tooltip.
T.LEGEND = {
  { mark = "take", colour = "yellow", word = "take", says = "Yellow !   a quest you can take" },
  { mark = "take", colour = "orange", word = "hard for you", says = "Orange !   a quest that is hard for you" },
  { mark = "take", colour = "blue", word = "repeatable", says = "Blue !   a quest you can do again" },
  { mark = "turnin", colour = "yellow", word = "hand in", says = "Yellow ?   a quest to hand in" },
}

T.log = { builds = 0, paints = 0, places = 0, coordWrites = 0, noteWrites = 0, reads = 0, marks = 0, zooms = 0, fulls = 0,
  floors = 0, last = "nothing yet" }
local parts = setmetatable({}, { __mode = "k" })     -- root frame -> its parts (no field is written on a frame)

local function K() return NS.Skin end
local function Win() return isTable(NS.Window) and NS.Window or nil end
local function view() local W = Win() return W and isTable(W.view) and W.view or nil end

-- the hub's look on a kit button: dark fill, light text, a firm border that turns gold on hover; "on" is the accent
local function hubLook(b)
  local Sk = K()
  local s = Sk and isTable(Sk.state) and Sk.state[b] or nil
  if not s then return end
  local C = Sk.C
  function s.paint()
    Sk.fill(s.bg, s.on and C.hubAccent or (s.hover and C.hubPanel2 or C.hubPanel))
    Sk.ink(s.fs, s.on and C.hubOnAccent or C.hubText)
    Sk.edgeColour(s.edge, (s.on or s.hover) and C.hubGold or C.hubLine)
  end
  s.paint()
end

local function tipOn(b, rowsFn)
  if not isFn(b.HookScript) then return end
  pcall(b.HookScript, b, "OnEnter", function(me) local Sk = K() if Sk and isFn(Sk.tipShow) then Sk.tipShow(me, rowsFn()) end end)
  pcall(b.HookScript, b, "OnLeave", function() local Sk = K() if Sk and isFn(Sk.tipHide) then Sk.tipHide() end end)
end
-- the same for a plain frame of ours (no script on it yet)
local function tipFrame(fr, rowsFn)
  call(fr, "EnableMouse", true)
  call(fr, "SetScript", "OnEnter", function(me) local Sk = K() if Sk and isFn(Sk.tipShow) then Sk.tipShow(me, rowsFn()) end end)
  call(fr, "SetScript", "OnLeave", function() local Sk = K() if Sk and isFn(Sk.tipHide) then Sk.tipHide() end end)
end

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
  if z > 1 + 1e-6 then return "Zoom " .. tostring(floor(z * 100 + 0.5) / 100) .. "x" end
  return "Zoom"
end
local function fullNow()
  local v = view()
  return v ~= nil and v.full ~= nil
end
-- the floor of the map shown: its words ("Floor 2 of 2"), or nil where the map has one floor
local function floorNow()
  local v = view()
  local f = v and v.floor
  if not isTable(f) then return nil end
  if type(f.label) == "string" and f.label ~= "" then return f.label end
  if tonumber(f.floor) and tonumber(f.of) then return "Floor " .. tostring(f.floor) .. " of " .. tostring(f.of) end
  return "Floor"
end

-- The map's own texts at its foot: NS.Window.mapFoot() -> { note, key, noteShown, keyShown, noteText, keyText, hub }
-- (hub = true: the window draws them nowhere, this strip is the one place that says them). Without that seam: read
-- from NS.Window.built() (map.note, map.legend: CandleMap's own font strings).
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
    s = s:gsub("[\r\n]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if s ~= "" then out[#out + 1] = s end
  end
  local Dg = NS.Dungeon
  if isTable(Dg) then add(rawget(Dg, "shown")) end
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

---------------------------------------------------------------------------------------------------------------
-- What the buttons do (the handlers are named press*, never "click": rule 6 of noauto_test.lua)
---------------------------------------------------------------------------------------------------------------

local function setMenuOn(o, on)
  o.menuOn = on == true
  local Sk = K()
  if Sk then Sk.setOn(o.marksB, o.menuOn) end
end

function T.pressMarks(o)
  local W = Win()
  if not (W and isFn(W.marksMenu)) then return nil end
  local open = isFn(W.marksMenuShown) and W.marksMenuShown() == true
  T.log.marks = T.log.marks + 1
  -- the last argument: the menu opens upward (this button is under the map, near the window's foot)
  local ok, r = pcall(W.marksMenu, not open, o.marksB, function() setMenuOn(o, false) end, true)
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

function T.pressFull(o)
  local W = Win()
  if not (W and isFn(W.setFull)) then return nil end
  T.log.fulls = T.log.fulls + 1
  local ok, r = pcall(W.setFull)
  T.log.last = "Full screen: " .. (ok and (r and "on" or "off") or ("failed: " .. tostring(r)))
  T.refresh(o)
  return ok and r
end

-- the dungeon's next floor: the state's own command (the host's), as the old chip on the map called it
function T.pressFloor(o)
  local st = isTable(o.host) and o.host.state or nil
  if not (isTable(st) and isFn(st.setFloor)) then
    local W = Win()
    st = W and W.state or nil
  end
  if not (isTable(st) and isFn(st.setFloor)) then return nil end
  T.log.floors = T.log.floors + 1
  local ok, err = pcall(st.setFloor, st)
  T.log.last = "Floor: " .. (ok and "the next floor" or ("failed: " .. tostring(err)))
  T.refresh(o)
  return ok
end

---------------------------------------------------------------------------------------------------------------
-- Build, place, paint
---------------------------------------------------------------------------------------------------------------

local function build(parent, host)
  local Sk = K()
  if not (Sk and isFn(CreateFrame)) then return nil end
  local C = Sk.C
  local root = CreateFrame("Frame", nil, parent)
  call(root, "SetAllPoints", parent)
  -- the strip takes the mouse and the wheel on its empty parts: a zoomed map reaches under it, and neither a click
  -- nor the wheel here may reach the map
  call(root, "EnableMouse", true)
  call(root, "EnableMouseWheel", true)
  call(root, "SetScript", "OnMouseWheel", function() end)
  local o = { root = root, host = host, w = 0, h = 0, how = {} }
  parts[root] = o
  T.log.builds = T.log.builds + 1

  -- the buttons (each a Button that hugs its label), slim: the kit's chip, in the hub's look
  o.marksB = Sk.chip(root, "Marks", function() T.pressMarks(o) end)
  o.zoomB = Sk.chip(root, "Zoom", function() T.pressZoom(o) end)
  o.fullB = Sk.chip(root, "Full screen", function() T.pressFull(o) end)
  o.floorB = Sk.chip(root, "Floor", function() T.pressFloor(o) end)
  for _, b in ipairs({ o.marksB, o.zoomB, o.fullB, o.floorB }) do
    hubLook(b)
    local s = Sk.state[b]
    if s then call(s.fs, "SetWordWrap", false) end
  end
  call(o.floorB, "Hide")
  tipOn(o.marksB, function()
    return { { text = "Marks on this map" }, { text = "Which marks show: quests to take, turn-ins, objectives ...", colour = C.hubDim },
      { text = "Your quests' objectives show when the quest is tracked.", colour = C.hubDim } }
  end)
  tipOn(o.zoomB, function()
    if zoomNow() > 1 + 1e-6 then
      return { { text = "Back to the whole map" }, { text = "Or double-click the map. The wheel zooms, a drag moves it.", colour = C.hubDim } }
    end
    return { { text = "Zoom in one step" }, { text = "The wheel on the map zooms too; a drag moves it.", colour = C.hubDim } }
  end)
  tipOn(o.fullB, function()
    if fullNow() then return { { text = "Back to the window's own size" } } end
    return { { text = "Full screen" }, { text = "The window takes the whole screen.", colour = C.hubDim } }
  end)
  tipOn(o.floorB, function()
    local W = Win()
    local rows
    if W and isFn(W.floorTip) then
      local ok, t = pcall(W.floorTip)
      if ok and isTable(t) then rows = {} for i, r in ipairs(t) do rows[i] = r end end
    end
    rows = rows or { { text = "The dungeon's floors" }, { text = "Click: the next floor.", colour = C.hubDim } }
    if o.floorCut and o.floorText then table.insert(rows, 1, { text = o.floorText }) end
    return rows
  end)

  -- the legend: four marks and four words in one line, each anchored to the one before; hovered, the four in words
  local L = CreateFrame("Frame", nil, root)
  o.legend = L
  o.entries = {}
  for i, e in ipairs(T.LEGEND) do
    local mk = Sk.mark(L)
    call(mk.frame, "EnableMouse", false)
    mk:Set(e.mark, e.colour, T.MARK)
    local fs = Sk.text(L, T.ROLE, C.hubLegendText, "OVERLAY")
    call(fs, "SetText", e.word)
    call(fs, "SetWordWrap", false)
    o.entries[i] = { mark = mk, word = fs, def = e }
  end
  o.legendEnd = CreateFrame("Frame", nil, L)       -- a mark-sized nothing after the last entry: the legend's right end
  call(o.legendEnd, "EnableMouse", false)
  call(o.legendEnd, "SetSize", 1, T.MARK)
  tipFrame(L, function()
    local rows = { { text = "Marks on the map" } }
    for _, e in ipairs(T.LEGEND) do rows[#rows + 1] = { text = e.says, colour = C.hubDim } end
    return rows
  end)

  -- the notes: one line, anchored at both ends in T.place; the game cuts a longer text with its ellipsis
  o.note = Sk.text(root, T.ROLE, C.hubDim, "OVERLAY")
  call(o.note, "SetJustifyH", "LEFT")
  call(o.note, "SetWordWrap", false)
  call(o.note, "SetMaxLines", 1)
  call(o.note, "Hide")
  -- the note's ruler: the same face, never shown, one anchor and no width, so its measure is the note's WHOLE width
  o.noteRule = Sk.text(root, T.ROLE, C.hubDim, "OVERLAY")
  call(o.noteRule, "SetPoint", "LEFT", root, "LEFT", 0, 0)
  call(o.noteRule, "SetWordWrap", false)
  call(o.noteRule, "SetWidth", 0)
  call(o.noteRule, "Hide")
  o.noteHit = CreateFrame("Frame", nil, root)      -- the note's hover: the whole text
  call(o.noteHit, "SetPoint", "TOPLEFT", o.note, "TOPLEFT", 0, 4)
  call(o.noteHit, "SetPoint", "BOTTOMRIGHT", o.note, "BOTTOMRIGHT", 0, -4)
  call(o.noteHit, "Hide")
  tipFrame(o.noteHit, function()
    local rows = {}
    for _, s in ipairs(o.notes or {}) do rows[#rows + 1] = { text = s } end
    return rows
  end)
  o.notes, o.noteText = {}, ""

  -- the coordinates: one text at one measured width, right-aligned, left of the buttons
  o.coords = Sk.text(root, T.COORD_ROLE, C.hubLegendText, "OVERLAY")
  call(o.coords, "SetJustifyH", "RIGHT")
  call(o.coords, "SetWordWrap", false)
  o.coordText = nil
  T.setCoords(o, "")

  -- the light ticker: the coordinates, the labels, the floor, the notes and the menu's "on" look, only when one
  -- changed (a hidden frame gets no OnUpdate in the game; the slot's hide also takes the ticker off)
  local since = 0
  o.tick = function(_, dt)
    since = since + (tonumber(dt) or 0)
    if since < T.EVERY then return end
    since = 0
    T.refresh(o)
  end
  T.wake(o)
  return root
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

-- the coordinates' text written (only when it changed)
function T.setCoords(o, text)
  text = type(text) == "string" and text or ""
  if text == o.coordText then return false end
  o.coordText = text
  T.log.coordWrites = T.log.coordWrites + 1
  call(o.coords, "SetText", text)
  call(o.coords, (text ~= "" and o.how.coords ~= false) and "Show" or "Hide")
  return true
end

local function stateOf(b)
  local Sk = K()
  return Sk and Sk.state and Sk.state[b] or nil
end
local function fsOf(b)
  local s = stateOf(b)
  return s and s.fs or nil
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
-- the Zoom label's one width: the widest sample label, measured on the button's own text
local function zoomWidth(o)
  if o.zoomFixed == nil then o.zoomFixed = widestOf(fsOf(o.zoomB), T.ZOOM_SAMPLES) or false end
  return o.zoomFixed or nil
end
-- the coordinates' one width (it only ever grows: a text wider than the sample is measured when it is written)
local function coordWidth(o)
  if o.coordFixed == nil then o.coordFixed = widestOf(o.coords, T.COORD_SAMPLES) or false end
  return o.coordFixed or nil
end
-- a button's width as placed: its label's (Zoom's fixed one, else its own text measured) and the kit's padding
local function buttonWidth(o, b)
  local s = stateOf(b)
  if not s then return nil end
  local wd
  if b == o.zoomB then wd = zoomWidth(o) else
    call(s.fs, "SetWidth", 0)
    wd = measured(s.fs)
  end
  return wd and (floor(wd + 0.999) + 2 * (s.padX or 9)) or nil
end

-- Every part put in its place for the strip's width now. Everything is anchored to its neighbour (or the strip's
-- end) and centred on the strip's middle line; the widths are the game's own measures.
function T.place(o)
  local Sk = K()
  if not (o and Sk) then return end
  T.log.places = T.log.places + 1
  local w = o.w or 0
  local root = o.root
  local how = o.how
  local hasFloor = o.floorText ~= nil
  local hasNote = (o.noteText or "") ~= ""

  -- the buttons, from the strip's right end leftward: Full screen, Zoom, Marks, Floor
  local zw = zoomWidth(o)
  local fz = fsOf(o.zoomB)
  call(fz, "SetWidth", zw or 0)
  call(fz, "SetJustifyH", zw and "CENTER" or "LEFT")
  local fixedW, known = T.PAD, true                 -- the three that are always there, their gaps and the right pad
  for _, b in ipairs({ o.fullB, o.zoomB, o.marksB }) do
    local bw = buttonWidth(o, b)
    if not bw then known = false else fixedW = fixedW + bw + T.GAP end
  end
  Sk.place(o.fullB, "RIGHT", root, "RIGHT", -T.PAD, 0)
  Sk.place(o.zoomB, "RIGHT", o.fullB, "LEFT", -T.GAP, 0)
  Sk.place(o.marksB, "RIGHT", o.zoomB, "LEFT", -T.GAP, 0)
  local lead = o.marksB                             -- the leftmost button
  local buttonsW = fixedW
  o.floorCut = false
  if hasFloor then
    local s = stateOf(o.floorB)
    local ff = s.fs
    call(ff, "SetWidth", 0)
    local nat = measured(ff)
    local padX = s.padX or 9
    if nat and known then
      -- a strip too narrow for the whole label (a tall, narrow map in a small window): the label is cut, never the
      -- other buttons; the whole of it is in the button's tooltip
      local room = w - fixedW - T.PAD - 2 * padX
      local want = floor(nat + 0.999)
      if want > room then
        want = max(T.FLOOR_MIN, floor(room))
        o.floorCut = true
        call(ff, "SetWidth", want)
        call(ff, "SetJustifyH", "LEFT")
      end
      buttonsW = buttonsW + want + 2 * padX + T.GAP
    else
      known = false
    end
    Sk.place(o.floorB, "RIGHT", o.marksB, "LEFT", -T.GAP, 0)
    call(o.floorB, "Show")
    lead = o.floorB
  else
    call(o.floorB, "Hide")
  end

  -- what the rest of the strip has room for, by measure
  local n = #o.entries
  local wordsW, marksW = T.PAD, T.PAD + n * T.MARK + (n - 1) * T.MARKS_GAP
  for _, e in ipairs(o.entries) do
    call(e.word, "SetWidth", 0)
    local wd = measured(e.word)
    if not wd then known = false break end
    wordsW = wordsW + T.MARK + T.MARK_GAP + floor(wd + 0.999)
  end
  wordsW = wordsW + (n - 1) * T.ENTRY_GAP
  local cw = coordWidth(o)
  if not cw then known = false end
  -- the note's own width, whole: measured on a text of ours that is never shown (the note itself is anchored at
  -- both ends, so its own measure is what it was cut to)
  local noteW = nil
  if hasNote then
    call(o.noteRule, "SetText", o.noteText)
    local wd = measured(o.noteRule)
    noteW = wd and floor(wd + 0.999) or nil
  end
  local legend, coords, note, whole = "words", true, hasNote, false
  if known then
    local room = w - buttonsW
    local cNeed = cw + T.SEP                         -- the coordinates and the gap before the leftmost button
    -- left to right: the legend (or the left pad), a gap, the note and a gap, the coordinates and a gap
    local function fits(leg, co, noteNeed)
      local need = (leg == "words" and wordsW or (leg == "marks" and marksW or T.PAD)) + (leg ~= "none" and T.SEP or 0)
        + (noteNeed and (noteNeed + T.SEP) or 0) + (co and cNeed or 0)
      return need <= room
    end
    local steps = { "words", "marks", "none" }        -- the legend as the strip narrows
    local l, c = nil, nil
    if hasNote then
      -- (1) THE NOTE WHOLE: the legend gives way to it, its words first, then all of it
      if noteW then
        for _, leg in ipairs(steps) do
          if fits(leg, true, noteW) then l, c, whole = leg, true, true break end
        end
      end
      -- (2) too long even with no legend (or not measurable): the note is cut, and has all the room the strip can
      -- give it; under NOTE_MIN of that the coordinates go first, and the note last
      if l == nil then
        local least = min(T.NOTE_MIN, noteW or T.NOTE_MIN)
        if noteW == nil then                          -- no measure: the legend gives way only to the note's least
          for _, leg in ipairs(steps) do
            if fits(leg, true, least) then l, c = leg, true break end
          end
        elseif fits("none", true, least) then l, c = "none", true end
        if l == nil and fits("none", false, least) then l, c = "none", false end
        -- (with the coordinates gone a note may have its whole width after all)
        if l ~= nil and noteW and fits(l, c, noteW) then whole = true end
      end
      if l == nil then note = false end
    end
    if l == nil then
      -- (3) no note: the legend's words go first, then the legend, then the coordinates
      for _, leg in ipairs(steps) do
        if fits(leg, true, nil) then l, c = leg, true break end
      end
      if l == nil then l, c = "none", false end
    end
    legend, coords = l, c
  end
  how.legend, how.coords, how.note, how.measured = legend, coords, note, known
  how.noteWhole = note and whole                    -- the note has its whole measured width (the coordinates' room kept)
  how.noteWidth = noteW

  -- the legend
  local L = o.legend
  local prev
  for i, e in ipairs(o.entries) do
    local f = e.mark.frame
    call(f, "ClearAllPoints")
    if i == 1 then call(f, "SetPoint", "LEFT", root, "LEFT", T.PAD, 0)
    elseif legend == "words" then call(f, "SetPoint", "LEFT", prev.word, "RIGHT", T.ENTRY_GAP, 0)
    else call(f, "SetPoint", "LEFT", prev.mark.frame, "RIGHT", T.MARKS_GAP, 0) end
    call(e.word, "ClearAllPoints")
    call(e.word, "SetPoint", "LEFT", f, "RIGHT", T.MARK_GAP, 0)
    call(e.word, legend == "words" and "Show" or "Hide")
    prev = e
  end
  local last = o.entries[n]
  call(o.legendEnd, "ClearAllPoints")
  if legend == "words" then call(o.legendEnd, "SetPoint", "LEFT", last.word, "RIGHT", 0, 0)
  else call(o.legendEnd, "SetPoint", "LEFT", last.mark.frame, "RIGHT", 0, 0) end
  call(L, "ClearAllPoints")
  call(L, "SetPoint", "TOPLEFT", root, "TOPLEFT", 0, 0)
  call(L, "SetPoint", "BOTTOMLEFT", root, "BOTTOMLEFT", 0, 0)
  call(L, "SetPoint", "RIGHT", o.legendEnd, "RIGHT", 0, 0)
  call(L, legend ~= "none" and "Show" or "Hide")

  -- the coordinates: right-aligned at their one width, ending a gap left of the leftmost button
  call(o.coords, "ClearAllPoints")
  call(o.coords, "SetPoint", "RIGHT", lead, "LEFT", -T.SEP, 0)
  call(o.coords, "SetWidth", cw or 0)
  call(o.coords, (coords and (o.coordText or "") ~= "") and "Show" or "Hide")

  -- the notes: from the legend's end to the coordinates' start (anchored at both ends: the game cuts what is longer).
  -- While the coordinates say nothing (no position and the cursor off the map: inside a dungeon, mostly) their room
  -- is the note's: it runs to the buttons. What the strip shows (legend, coordinates) is still decided with the
  -- coordinates' room kept, so only the note's end moves when they come and go.
  call(o.note, "ClearAllPoints")
  o.noteWide = false
  if note then
    if legend ~= "none" then call(o.note, "SetPoint", "LEFT", o.legendEnd, "RIGHT", T.SEP, 0)
    else call(o.note, "SetPoint", "LEFT", root, "LEFT", T.PAD, 0) end
    if coords and (o.coordText or "") ~= "" then call(o.note, "SetPoint", "RIGHT", o.coords, "LEFT", -T.SEP, 0)
    else
      call(o.note, "SetPoint", "RIGHT", lead, "LEFT", -T.SEP, 0)
      o.noteWide = coords
    end
    call(o.note, "Show")
    call(o.noteHit, "Show")
  else
    call(o.note, "Hide")
    call(o.noteHit, "Hide")
  end
end

-- the notes' text written (only when it changed) -> changed
function T.setNotes(o, list)
  local text = table.concat(list or {}, T.NOTE_JOIN)
  if text == o.noteText then return false end
  o.notes, o.noteText = list or {}, text
  T.log.noteWrites = T.log.noteWrites + 1
  call(o.note, "SetText", text)
  return true
end

-- the labels, the floor, the notes and the menu's look from what the window says now; the coordinates. Cheap: each
-- is compared with what was drawn, and only a change is written (and only a changed label, floor or note places again).
function T.refresh(o)
  local Sk = K()
  if not (o and Sk) then return end
  T.log.reads = T.log.reads + 1
  local again = false
  local zl = zoomLabel(zoomNow())
  if zl ~= o.zoomText then o.zoomText = zl; Sk.setLabel(o.zoomB, zl) end      -- Zoom keeps its one width: nothing moves
  local fl = fullNow() and "Restore" or "Full screen"
  if fl ~= o.fullText then o.fullText = fl; Sk.setLabel(o.fullB, fl); again = true end
  local ft = floorNow()
  if ft ~= o.floorText then
    o.floorText = ft
    if ft then Sk.setLabel(o.floorB, ft) end
    again = true
  end
  if T.setNotes(o, T.notes()) then again = true end
  local v = view()
  local c = v and v.coords
  local ct = isTable(c) and type(c.text) == "string" and c.text or ""
  local hadCoords = (o.coordText or "") ~= ""
  local wrote = T.setCoords(o, ct)
  if wrote and hadCoords ~= (ct ~= "") and (o.noteText or "") ~= "" then again = true end   -- the note's end moves
  if wrote and ct ~= "" and o.coordFixed then
    -- a text wider than the one width (a coordinate of 100.0): the width grows once, and the strip is placed again
    local okW, wd = call(o.coords, "GetUnboundedStringWidth")
    if okW and type(wd) == "number" and wd > o.coordFixed + 0.5 then o.coordFixed = floor(wd + 0.999); again = true end
  end
  if again or not o.placed then o.placed = true; T.place(o) end
  if o.menuOn then                                  -- shut by a click outside, Escape or another popup
    local W = Win()
    if W and isFn(W.marksMenuShown) and W.marksMenuShown() ~= true then setMenuOn(o, false) end
  end
end

local function layout(root, w, h)
  local o = parts[root]
  if not o then return end
  o.w, o.h = tonumber(w) or 0, tonumber(h) or 0
  T.wake(o)
  o.placed = true
  T.place(o)
end

local function paint(root, scopes, env)
  local o = parts[root]
  if not o then return end
  T.log.paints = T.log.paints + 1
  T.wake(o)
  T.refresh(o)                                    -- only what changed is written and placed again (review N2)
end

local function hide(root)
  local o = parts[root]
  if not o then return end
  T.sleep(o)
  if o.menuOn then
    local W = Win()
    if W and isFn(W.marksMenu) then pcall(W.marksMenu, false) end
    setMenuOn(o, false)
  end
end

-- the parts of a built frame (tests, scenes, a status command)
function T.parts(root) return parts[root] end

T.def = { key = "mapTools", build = build, layout = layout, paint = paint, hide = hide }
if isTable(NS.Hub) and isFn(NS.Hub.slot) then NS.Hub.slot(T.def) end
