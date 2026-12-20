-- Kobold's Candle: the Compendium's list widget (ticket M1-034, notes/wikilist.md). One list for every Compendium
-- page: search results, a creature's drops, all recipes. It stays fast with thousands of rows: a fixed pool of row
-- frames (as many as show) repainted from an offset, never one frame a row. Ported from Shiny's UI.table
-- (LedgerUI.lua: column widths with min / flex / drop, cut text in the tooltip, the empty state) and Candle's own
-- TableView.lua (the pool, the wheel, the scroll bar of ours with a draggable thumb, the sort mark beside a title).
-- It knows nothing about items or quests: it draws the rows it is handed. Its colours come from Skin.C (two looks:
-- "dark", the window's, and "parchment", the Compendium's page).
--
-- The logic (no game call, tested on its own):
--   WikiList.fit(columns, width) -> boxes { { key, x, w, align, col } }, dropped { keys }
--   WikiList.cell(column, row) -> text          by the column's kind: text, number, money, link, icon
--   WikiList.num(n) "2,319"   WikiList.money(copper) "87s 50c"
--   WikiList.sorted(rows, column, desc) -> a new array: stable, nil last both ways, text without case
--   WikiList.maxOff(total, visible), WikiList.clamp(off, total, visible), WikiList.thumb(trackH, visible, total, off)
--   WikiList.pager(first, last, total) "1 to 50 of 2,319"
--   WikiList.expander(total, limit, open [, words]) -> rows to show, the footer link's text (nil: none)
--   WikiList.palette(look) -> the look's colours, each a Skin.C token (or { c, a } for a see-through one)
--   WikiList.isCut(fs, text, width, role)       the game's IsTruncated, else Skin.textWidth's measure
--
-- The widget:
--   list = WikiList.create(parent, opts)          list.frame is a child of parent
--     opts.columns = { { key, title, kind = "text" | "number" | "money" | "link" | "icon" | "chip",
--                        width = fixed | min = least, flex = share, align = "LEFT" | "RIGHT", drop = n (highest goes
--                        first when short of room; none: always stays), sortable = false, value = fn(row),
--                        text = fn(row) -> string, format = fn(value) -> string, sort = fn(row) -> sort value,
--                        sortGroup = fn(row) -> number (separate units such as prices and percentages),
--                        tipTitle = longer title for a short heading,
--                        colour = fn(row [, midnight palette]) -> { r, g, b }, icon = fn(row) -> texture (kind icon),
--                        (added for the hub's shelf, S04, 2026-12-13; a list that names none of them draws as before:)
--                        role = a Skin font role for the cell's text (else "line"),
--                        mark = true | fn(row) -> mark, colourKey (kind icon: Skin's quest mark, from row.mark and
--                               row.colour when true; the cell has no text of its own),
--                        kind "chip": the value { at = 1, of = 5 } drawn "1/5" in a thin box (the chain mark),
--                        (added for the hub's quest names, S11 review MF2:)
--                        tail = fn(row, dropped) -> string | nil: drawn right after the cell's text in the same font
--                               and colour, anchored to the text's measured edge and NEVER cut: the cell's text is
--                               cut before it (a quest's "(choice)" stays whole). dropped = { [key] = true } for the
--                               columns the width left out.
--                               (2026-12-14, review SF2) The text keeps a readable least: WL.SIZE.tailNameMin (12)
--                               of its letters, by the client's measure. When the tail leaves it less, the tail gives
--                               way first: it is asked again as with NO column dropped (`tail(row, {})`, its short
--                               form), and when even that leaves the text under its least the tail leaves the cell
--                               (the row's tooltip says text and tail whole). Either only while every other row of
--                               the list with the same text is still told apart from this one: by a tail that
--                               differs from what is drawn here, or by another column shown. Else the tail stays
--                               whole and the text is cut, as before.
--                        (M1-227) fit = fn(row) -> { text, shorter, shortest } | nil: the same value in fewer words.
--                               The cell draws the first that fits its width by the client's measure, so no word is
--                               cut in half; the last when none fits (the game cuts that one). } }
--     opts.look = "dark" | "parchment" | "hub" (the one window's shelf); opts.rowH (20); opts.header = false;
--     opts.footer = false; opts.headH (20) the column head's height (S04)
--     opts.picked(row) -> bool        (S04) the row is the one open at the side: filled and outlined with real
--                                     textures (not HIGHLIGHT), asked again on every paint
--     opts.partial = true             (S04) a list of a given height also draws the part row its body has room
--                                     for (clipped); the scroll still ends with the last row whole
--     opts.rowRule = true             (S04) a 1 px rule under each row (the look's rowRule colour)
--     opts.flush = true               (M1-140) reserve only the scrollbar itself, and only when needed
--     opts.oneLine = true             (M1-227) every row is opts.rowH high: a "rep" column is one text in its cell,
--                                     never the stack of factions that makes a row taller
--     opts.wide(row) -> painter | nil (M1-094) a row the caller draws across the whole width: its cells hidden, a
--                                     frame of the row's own handed to painter(frame, row, w, h, rec) (L:paintWide);
--                                     the row keeps the stripe, rule, hover, pick, click and tooltip (opts.tip)
--     opts.markSize, opts.chipH       (2026-12-14, the shelf's smaller rows) the size of a quest mark in an icon cell
--                                     (else WL.SIZE.markSize, 18) and the chain box's height (else WL.SIZE.chipH, 16)
--     list:SetHeader(shown)  the column head on or off after creation (an empty page block hides it; M1-039)
--     opts.empty = "the line shown with no row"
--     opts.limit = n: the embedded form (a page shows n rows, then "show all N"); opts.maxRows (30): the rows an
--                  opened embedded list shows before it scrolls; opts.expandText = fn(total) -> the link's words
--     opts.onRow(row, index, button)  a click on a row        opts.onCell(row, key, button)  a click on a link cell
--     opts.onSort(key, desc)          a title was clicked     opts.tip(row) -> { lines }  more tooltip lines
--     opts.sortRows(rows, column, desc) -> ordered copy (e.g. the shelf keeps a group together)
--     opts.sortBack() -> true         a third click on the same title gives the rows' own order back (the instance
--                                     Drops table: ascending, descending, then its grouped headings again)
--     opts.tipHead(row) -> text       the tooltip's first line when opts.tip gives lines (a cut cell that repeats it
--                                     is left out; the other cut cells follow with their titles)
--     opts.onHeight(h)                the embedded list's height changed (opened, folded, new rows)
--     opts.spellOf(row) -> spell id   the row is a spell's: the game's own spell tooltip (WikiPage.spellTip; M1-049)
--     opts.itemOf(row, key) -> item id, questReward, variant   only reward links opt into Ctrl-left. The item tooltip is
--                                     the game's own (QuestSheet.itemTip), the
--                                     row's lines under it (M1-039); without an answer, the list's own tooltip
--   list:SetRows(rows)   list:Layout(w [, h]) -> the height used (no h: the embedded form's own height)
--   list:Sort(key, desc)   list:ScrollTo(off)   list:Scroll(rows)   list:Expand([open])
--   list.view            what the last paint drew (tests read it): rows { index, texts, cut, icon, picked }, heads, first,
--                        total, visible, pager, expander, empty, thumb, frames, height, look. The row records and
--                        the thumb record are the pool's own, refilled each paint: read them before the next one.
--
-- A scroll step makes next to no garbage (notes/wikilist.md): a cell's text is made once per row index of the row set
-- (L:cellText; SetRows and Sort start afresh), a row frame whose row and index did not change is not repainted, a
-- cell whose text did not change gets no SetText, and the cells are placed again only after a new layout.
--
-- Every game call is behind type() and pcall (Skin.call). A click never loses an error (NS.caught).
-- A click follows the regular handler unless a deliberate item link succeeds.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local WL = NS.WikiList or {}
NS.WikiList = WL

local type, pairs, ipairs, pcall, tostring, tonumber, rawget = type, pairs, ipairs, pcall, tostring, tonumber, rawget
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function K() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function caught(where, err) if isFn(NS.caught) then pcall(NS.caught, where, err) end end
local function guarded(where, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then caught(where, err) end
  return ok
end

-- (M1-236) cellPad: a cell's text stands this far inside its column, each side. 3, was 5: the small face is wider
-- than Arial Narrow was, and the 4 pixels a cell keep most of the texts that fitted their column before from being
-- cut. Two columns' texts are 10 apart (3 + gap + 3), 14 before.
WL.SIZE = { rowH = 20, headH = 20, footH = 20, scrollW = 8, cellPad = 3, gap = 4, icon = 16, iconGap = 4, thumbMin = 16,
  tailGap = 5,                  -- (S11) the gap between a cell's text and its tail (a column's `tail`)
  tailNameMin = 12 }            -- (SF2, 2026-12-14) the letters a text keeps before its tail gives way
WL.SIZE.lead = 14                         -- (2026-12-14) a kind symbol at a cell's start (a column's `lead`)
WL.SIZE.markSize, WL.SIZE.chipH = 18, 16    -- (S04) a quest mark in an icon cell; the chain mark's box
WL.WHEEL_ROWS = 3             -- rows a wheel notch moves
WL.MAX_ROWS = 30              -- an opened embedded list shows this many rows, then scrolls
WL.EMPTY = "Nothing to show."
-- the sort mark beside the sorted title: TableView's (one switch for both; see notes/tableview.md, not seen in game)
WL.SORT_MARK = (isTable(NS.TableView) and isTable(NS.TableView.SORT_MARK)) and NS.TableView.SORT_MARK
  or { asc = "\226\150\178", desc = "\226\150\188" }

---------------------------------------------------------------------------------------------------------------
-- The logic: no game call
---------------------------------------------------------------------------------------------------------------

-- "2,319"; a fraction is kept as Lua writes it ("0.75")
function WL.num(n)
  if type(n) ~= "number" then return n == nil and "" or tostring(n) end
  if n > -1000 and n < 1000 then return tostring(n) end    -- no comma to add: one string, not five
  local s = tostring(abs(n))
  local int, rest = s:match("^(%d+)(.*)$")
  if not int then return tostring(n) end
  local out = int:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  if out:sub(1, 1) == "," then out = out:sub(2) end
  return (n < 0 and "-" or "") .. out .. rest
end

-- copper -> "123g 45s 67c", no zero part; 0 -> "0c"; a loss -> "-1g 50s"; not a number -> ""
function WL.money(c)
  c = tonumber(c)
  if not c or c ~= c then return "" end
  if c < 0 then local s = WL.money(-c) return s == "0c" and s or ("-" .. s) end
  c = floor(c)
  local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
  if c == 0 then return "0c" end
  if NS.Skin and NS.Skin.coins then return NS.Skin.coins(c) end
  -- one concatenation, no table (a list makes this for every money cell it shows)
  local gs = g > 0 and (WL.num(g) .. "g") or ""
  local ss = s > 0 and ((g > 0 and " " or "") .. s .. "s") or ""
  local ks = k > 0 and (((g > 0 or s > 0) and " " or "") .. k .. "c") or ""
  return gs .. ss .. ks
end

local RIGHT_KINDS = { number = true, money = true }
local function alignOf(c)
  local a = type(c.align) == "string" and c.align:upper() or nil
  if a == "LEFT" or a == "RIGHT" or a == "CENTER" then return a end
  return RIGHT_KINDS[c.kind] and "RIGHT" or "LEFT"
end
WL.alignOf = alignOf

-- Where each column goes in `width` (Shiny's fitColumns, without its density): a fixed `width` is kept; a column
-- with `flex` takes `min` plus its share of what is left. Without `flex`, only unfixed columns share the spare.
-- Short of room, the highest `drop` goes first, then the next. A column without `drop` always stays.
function WL.fit(cols, width)
  local gap = WL.SIZE.gap
  width = tonumber(width) or 0
  local function base(c) return tonumber(c.width) or tonumber(c.min) or 60 end
  local shown, need = {}, 0
  for k, c in ipairs(cols or {}) do
    -- Ignore old provider-only columns. A source link naming a seller or a creature still takes a full cell.
    if c.kind ~= "source" then
      shown[k] = true
      need = need + base(c) + (need > 0 and gap or 0)
    end
  end
  local dropped = {}
  while need > width do
    local worst, at
    for k, c in ipairs(cols) do
      local d = tonumber(c.drop)
      if shown[k] and d and (not worst or d > worst) then worst, at = d, k end
    end
    if not at then break end
    shown[at] = false
    dropped[#dropped + 1] = cols[at].key
    need = need - base(cols[at]) - gap
  end
  local flex, allW = 0, 0
  for k, c in ipairs(cols or {}) do
    if shown[k] and not tonumber(c.width) then
      allW = allW + base(c)
      flex = flex + (tonumber(c.flex) or 0)
    end
  end
  -- Round the running share, not each width. The last flexible column gets the
  -- exact remainder, including any fractional unit at the edge of a scaled frame.
  local spare, total = max(0, width - need), flex > 0 and flex or allW
  local boxes, x, weight, used = {}, 0, 0, 0
  for k, c in ipairs(cols or {}) do
    if shown[k] then
      local w = base(c)
      if total > 0 and not tonumber(c.width) then
        weight = weight + (flex > 0 and (tonumber(c.flex) or 0) or w)
        local through = weight == total and spare or floor(spare * weight / total)
        w, used = w + through - used, through
      end
      boxes[#boxes + 1] = { key = c.key, x = x, w = w, align = alignOf(c), col = c }
      x = x + w + gap
    end
  end
  return boxes, dropped
end

local function valueOf(c, row)
  if isFn(c.value) then
    local ok, v = pcall(c.value, row)
    if ok then return v end
    return nil
  end
  if not isTable(row) or c.key == nil then return nil end
  return row[c.key]
end
WL.valueOf = valueOf

-- the text of a cell, by the column's kind
function WL.cell(c, row)
  if c.kind == "source" then return "" end
  if isFn(c.text) then
    local ok, t = pcall(c.text, row)
    return (ok and t ~= nil) and tostring(t) or ""
  end
  local v = valueOf(c, row)
  if c.mark then return "" end                              -- a quest mark's cell: the mark alone (S04)
  if v == nil or v == false then return "" end
  if c.kind == "chip" and isTable(v) then                   -- the chain mark "1/5" (S04)
    if v.at == nil or v.of == nil then return "" end
    return tostring(v.at) .. "/" .. tostring(v.of)
  end
  if isFn(c.format) then
    local ok, t = pcall(c.format, v)
    return (ok and t ~= nil) and tostring(t) or ""
  end
  if c.kind == "money" then return WL.money(v) end
  if c.kind == "number" then return WL.num(tonumber(v) or v) end
  return tostring(v)
end

-- a new array of the rows sorted by the column: its `sort` value, else its value (text without case); nil last both
-- ways; equal keys keep the given order (the keys are made once a row, never inside the comparator)
function WL.sorted(rows, c, desc)
  local n = #(rows or {})
  local keys, idx = {}, {}
  local groups = isFn(c.sortGroup) and {} or nil
  for i = 1, n do
    local r = rows[i]
    local k
    if isFn(c.sort) then
      local ok, v = pcall(c.sort, r)
      if ok then k = v end
    else
      k = valueOf(c, r)
    end
    if type(k) == "string" then k = k:lower()
    elseif type(k) == "boolean" then k = k and 1 or 0
    elseif type(k) ~= "number" or k ~= k then k = nil end     -- NaN would break table.sort's order: it sorts as nil
    if groups then
      local ok, g = pcall(c.sortGroup, r)
      groups[i] = ok and g == g and tonumber(g) or 0
    end
    keys[i], idx[i] = k, i
  end
  table.sort(idx, function(a, b)
    local ka, kb = keys[a], keys[b]
    if ka == nil then return kb == nil and a < b end
    if kb == nil then return true end
    if groups and groups[a] ~= groups[b] then ka, kb = groups[a], groups[b] end
    if ka == kb then return a < b end
    local ta, tb = type(ka), type(kb)
    if ta ~= tb then return ta < tb end
    if desc then return ka > kb end
    return ka < kb
  end)
  local out = {}
  for i = 1, n do out[i] = rows[idx[i]] end
  return out
end

function WL.maxOff(total, visible) return max(0, (tonumber(total) or 0) - (tonumber(visible) or 0)) end
function WL.clamp(off, total, visible)
  return max(0, min(WL.maxOff(total, visible), floor(tonumber(off) or 0)))
end
-- the thumb's top and height in a track trackH tall; nil when every row shows
function WL.thumb(trackH, visible, total, off)
  if (tonumber(total) or 0) <= (tonumber(visible) or 0) then return nil end
  local h = min(trackH, max(WL.SIZE.thumbMin, floor(trackH * visible / total)))
  local mo = WL.maxOff(total, visible)
  local y = mo > 0 and floor((trackH - h) * WL.clamp(off, total, visible) / mo) or 0
  return y, h
end

function WL.pager(first, last, total)
  if (tonumber(total) or 0) <= 0 then return "" end
  return WL.num(first) .. " to " .. WL.num(last) .. " of " .. WL.num(total)
end

-- the embedded form: how many rows show, and the footer link (nil when the rows fit under the limit)
function WL.expander(total, limit, open, words)
  total = tonumber(total) or 0
  limit = tonumber(limit)
  if not limit or total <= limit then return total, nil end
  if open then return total, "show fewer" end
  if isFn(words) then
    local ok, t = pcall(words, total)
    if ok and type(t) == "string" then return limit, t end
  end
  return limit, "show all " .. WL.num(total)
end

-- The two looks, as Skin.C token names ({ token, alpha } for a see-through fill). Nothing here is a colour value.
WL.LOOKS = {
  dark = { text = "text", head = "dim", sorted = "gold", link = "gold", dim = "dim", rule = "line",
    headBg = { "bar", 1 }, stripe = { "text", 0.04 }, hover = { "gold", 0.10 }, track = "track", thumb = "scroll" },
  parchment = { text = "ink", head = "inkDim", sorted = "inkTitle", link = "link", dim = "inkDim",
    rule = "inkRule", headBg = { "inkRule", 0.22 }, stripe = { "inkRule", 0.16 }, hover = { "ink", 0.08 },
    track = "inkRule", thumb = "inkDim" },
  -- the one window's shelf (S04; hub-a-spec.md parts 11 and 15): the head on the window's ground, a faint stripe,
  -- the hover and the picked row --panel2, the picked row's outline and the chain mark gold
  hub = { text = "hubText", head = "hubDim", sorted = "hubGold", link = "hubText", dim = "hubDim",
    rule = "hubLine", headBg = { "hubWin", 1 }, stripe = { "hubZebra", 0.03 }, hover = { "hubPanel2", 1 },
    track = "hubShade", thumb = "hubLine", chip = "hubGold", pick = { "hubPanel2", 1 }, pickEdge = "hubGold",
    rowRule = "hubLine2" },
}
-- (S04 fix round, review MF1) Looks whose hover is a SOLID fill: the game draws HIGHLIGHT above the cell text, so an
-- opaque highlight would hide the row's text, chain box and outline. Such a look's row gets a BACKGROUND fill (one
-- sublevel over the stripe, under the picked fill) shown on enter and hidden on leave. Its headings light up in gold.
-- The two older looks keep their see-through HIGHLIGHT.
WL.HOVER_FILL = { hub = true }
-- the chain mark and the picked row in the two older looks (used only by a list that asks for them, S04)
WL.LOOKS.dark.chip, WL.LOOKS.dark.pick, WL.LOOKS.dark.pickEdge = "gold", { "cardSel", 1 }, "gold"
WL.LOOKS.parchment.chip, WL.LOOKS.parchment.pick, WL.LOOKS.parchment.pickEdge = "inkTitle", { "ink", 0.12 }, "inkTitle"
local palettes = {}
function WL.palette(look, midnight)
  if not WL.LOOKS[look] then look = "dark" end
  local key = midnight and "midnight" or look
  if palettes[key] then return palettes[key] end
  local C = midnight and K().MIDNIGHT or K().C
  local out = { name = look }
  for k, v in pairs(WL.LOOKS[look]) do
    if isTable(v) then out[k] = { c = C[v[1]] or C.text, a = v[2] }
    else out[k] = C[v] or C.text end
  end
  if midnight then out.link = C.pgLink end
  palettes[key] = out
  return out
end

-- Was the text cut to fit? The game's IsTruncated when it answers; else the measured (or estimated) width.
function WL.isCut(fs, text, width, role)
  if type(text) ~= "string" or text == "" then return false end
  local ok, t = call(fs, "IsTruncated")
  if ok and type(t) == "boolean" then return t end
  local w = K().textWidth(fs, role)
  return w > (tonumber(width) or 0) + 0.5
end

---------------------------------------------------------------------------------------------------------------
-- The widget
---------------------------------------------------------------------------------------------------------------

local L = {}
L.__index = L
WL.proto = L

local function colKey(cols, key)
  for _, c in ipairs(cols or {}) do if c.key == key then return c end end
  return nil
end

function WL.create(parent, opts)
  opts = opts or {}
  local Sk, Z = K(), WL.SIZE
  local o = setmetatable({ opts = opts, cols = opts.columns or {}, look = WL.LOOKS[opts.look] and opts.look or "dark",
    rowH = tonumber(opts.rowH) or Z.rowH, headH = opts.header == false and 0 or (tonumber(opts.headH) or Z.headH),
    footH = opts.footer == false and 0 or Z.footH, limit = tonumber(opts.limit), maxRows = tonumber(opts.maxRows) or WL.MAX_ROWS,
    src = {}, rows = {}, off = 0, sortKey = nil, desc = false, open = false, frames = 0, w = 300,
    rowPool = {}, headPool = {}, view = { rows = {}, heads = {} }, drag = false,
    gen = 0, dgen = 0, tcache = {}, tcount = {}, viewRows = {}, thumbRec = { y = 0, h = 0 },
    markSize = tonumber(opts.markSize) or Z.markSize, chipH = tonumber(opts.chipH) or Z.chipH }, L)
  o.view.rows = o.viewRows
  o.pal = WL.palette(o.look, opts.midnight)
  local P = o.pal
  local function frame(kind, par)
    o.frames = o.frames + 1
    return CreateFrame(kind, nil, par)
  end
  o.make = frame
  local f = frame("Frame", parent)
  o.frame = f
  call(f, "EnableMouse", false)
  -- the head: a band, a rule under it, a button per column (made as needed)
  o.head = frame("Frame", f)
  o.headBg = Sk.rect(o.head, P.headBg.c, "BACKGROUND", nil, P.headBg.a)
  call(o.headBg, "SetAllPoints", o.head)
  o.headRule = Sk.rect(o.head, P.rule, "BORDER")
  call(o.headRule, "SetPoint", "BOTTOMLEFT", o.head, "BOTTOMLEFT", 0, 0)
  call(o.headRule, "SetPoint", "BOTTOMRIGHT", o.head, "BOTTOMRIGHT", 0, 0)
  call(o.headRule, "SetHeight", 1)
  if o.headH == 0 then call(o.head, "Hide") else call(o.head, "Show") end
  -- the body: the rows, clipped; the wheel
  o.body = frame("Frame", f)
  local okClip = isFn(o.body.SetClipsChildren) and pcall(o.body.SetClipsChildren, o.body, true)
  o.clips = okClip == true
  call(o.body, "EnableMouseWheel", true)
  if isFn(o.body.SetScript) then
    o.body:SetScript("OnMouseWheel", function(_, d)
      if isFn(o.opts.wheel) then return guarded("a list's wheel", o.opts.wheel, o, d) end
      guarded("a list's wheel", o.Scroll, o, -(tonumber(d) or 0) * min(WL.WHEEL_ROWS, max(1, o.view.visible or WL.WHEEL_ROWS)))
    end)
  end
  call(o.body, "Show")
  o.emptyFs = Sk.text(o.body, "line", P.dim)
  call(o.emptyFs, "SetPoint", "TOPLEFT", o.body, "TOPLEFT", Z.cellPad, 0)
  call(o.emptyFs, "SetPoint", "TOPRIGHT", o.body, "TOPRIGHT", -Z.cellPad, 0)
  call(o.emptyFs, "SetHeight", o.rowH)
  call(o.emptyFs, "Hide")
  -- the footer: the pager at its right, the expander link at its left
  o.foot = frame("Frame", f)
  o.pagerFs = Sk.text(o.foot, "small", P.dim)
  call(o.pagerFs, "SetJustifyH", "RIGHT")
  o.expandBtn, o.expandFs = Sk.link(o.foot, "line", P.link, function() o:Expand() end)
  o.frames = o.frames + 1                     -- Skin.link made the button
  call(o.expandFs, "SetPoint", "LEFT", o.foot, "LEFT", Z.cellPad, 0)
  call(o.expandBtn, "Hide")
  -- the scroll bar of ours (TableView's): a track and a thumb that can be dragged; a click on the track moves a page
  o.track = frame("Button", f)
  o.trackBg = Sk.rect(o.track, P.track, "BACKGROUND", nil, o.look == "parchment" and 0.35 or 1)
  call(o.trackBg, "SetAllPoints", o.track)
  call(o.track, "EnableMouse", true)
  o.thumb = frame("Button", o.track)
  o.thumbTex = Sk.rect(o.thumb, P.thumb, "ARTWORK")
  call(o.thumbTex, "SetAllPoints", o.thumb)
  call(o.thumb, "EnableMouse", true)
  if isFn(o.track.SetScript) then
    o.track:SetScript("OnClick", function() guarded("a list's scroll bar", o.trackPressed, o) end)
    o.thumb:SetScript("OnMouseDown", function() guarded("a list's scroll bar", o.dragStart, o) end)
    o.thumb:SetScript("OnMouseUp", function() o.drag = false end)
    o.thumb:SetScript("OnUpdate", function() if o.drag then guarded("a list's scroll bar", o.dragMove, o) end end)
  end
  call(o.track, "Hide")
  call(f, "Show")
  -- (M1-236) the small face taken late: every text of the list has other letters now, under boxes, cuts, tails and
  -- row heights made for the fall back's. A list that was laid out lays ITSELF out again, with the width and height
  -- it was last given (its rows, sort and scroll kept): a host may place it once and never again. A host that
  -- places things under it hears opts.onHeight, as at any other change of its height.
  if isFn(Sk.onSmallFace) then
    Sk.onSmallFace(function() if o.laid then o:relayout() end end)
  end
  return o
end

-- ---- rows and sorting ----------------------------------------------------------------------------------------------

function L:SetRows(rows)
  if self.keyTip then self:rowLeave() end
  self.src = isTable(rows) and rows or {}
  self:resort()
  self.off = 0
  self:relayout()
end

function L:resort()
  local c = self.sortKey ~= nil and colKey(self.cols, self.sortKey) or nil
  if c then self.rows = (self.opts.sortRows or WL.sorted)(self.src, c, self.desc) else self.rows = self.src end
  -- a new row set: the cell texts kept per row index are stale, and every row frame repaints
  self.tcache, self.tcount = {}, {}
  self.sameIdx = nil
  self.dgen = self.dgen + 1
end

-- A cell's text, made once per row index of the current row set (SetRows / Sort start afresh). A column keeps at
-- most CACHE_ROWS texts, then starts again: a scroll over rows already seen makes no new string.
WL.CACHE_ROWS = 4000
function L:cellText(c, idx, r)
  local cache = self.tcache[c]
  if not cache or self.tcount[c] >= WL.CACHE_ROWS then
    cache = {}
    self.tcache[c], self.tcount[c] = cache, 0
  end
  local t = cache[idx]
  if t == nil then
    t = WL.cell(c, r)
    cache[idx] = t
    self.tcount[c] = self.tcount[c] + 1
  end
  return t
end

-- key nil: the order given. fromClick: a title was clicked (the caller hears it through onSort)
function L:Sort(key, desc, fromClick)
  if key ~= nil and not colKey(self.cols, key) then return false end
  if self.keyTip then self:rowLeave() end
  local b = self.opts.bookmark
  if b then b.index, b.id, b.offset, b.sort, b.desc = nil, nil, 0, key, desc == true end
  self.sortKey, self.desc = key, desc == true
  self:resort()
  self.off = 0
  if fromClick and isFn(self.opts.onSort) then
    local ok, err = pcall(self.opts.onSort, key, self.desc)
    if not ok then caught("a list's sort", err) end
  end
  self:paint()
  return true
end

-- the column head shown or not (M1-039: an empty block of a page shows its one line without a head); the caller lays
-- the list out afterwards. -> true when it changed
function L:SetHeader(shown)
  local want = shown and (tonumber(self.opts.headH) or WL.SIZE.headH) or 0
  if self.headH == want then return false end
  self.headH = want
  call(self.head, want == 0 and "Hide" or "Show")
  return true
end

function L:headPressed(key)
  local c = colKey(self.cols, key)
  if not c or c.sortable == false then return false end
  local desc = false
  if self.sortKey == key then
    -- the third click on one title: the order the rows came in (opts.sortBack; M1-204 review, round 2)
    local back = isTable(self.opts) and self.opts.sortBack
    if self.desc and isFn(back) and back() == true then return self:Sort(nil, nil, true) end
    desc = not self.desc
  end
  return self:Sort(key, desc, true)
end

-- ---- layout ----------------------------------------------------------------------------------------------------------

function L:embedded() return self.givenH == nil end
-- the rows the list can scroll through: a folded embedded list only its first `limit`
function L:reach()
  if self:embedded() and self.limit and not self.open then return min(#self.rows, self.limit) end
  return #self.rows
end

-- how many rows the body holds
function L:fitRows()
  local total = #self.rows
  if self:embedded() then
    local n
    if self.limit then
      n = WL.expander(total, self.limit, self.open)
      if self.open then n = min(n, self.maxRows) end
    else
      n = min(total, self.maxRows)
    end
    return max(1, n)
  end
  local bodyH = self.givenH - self.headH - self.footH
  return max(1, floor(bodyH / self.rowH))
end

function L:footerWanted()
  if self.opts.footer == false then return false end
  if not self:embedded() then return true end
  local _, link = WL.expander(#self.rows, self.limit, self.open, self.opts.expandText)
  return link ~= nil or self:reach() > self:fitRows()
end

function L:Layout(w, h)
  self.w = tonumber(w) or self.w
  self.givenH = tonumber(h)
  self.laid = true
  return self:relayout()
end

function L:relayout()
  if not self.laid then return nil end
  local Z = WL.SIZE
  local f = self.frame
  self.visible = self:fitRows()
  if self.opts.partial then                       -- (S04) room for part of one more row: it is drawn, clipped
    self.part = (not self:embedded() and (self.givenH - self.headH - (self:footerWanted() and self.footH or 0))
      > self.visible * self.rowH) and 1 or 0
  end
  self.bodyH = self.visible * self.rowH
  local footH = self:footerWanted() and self.footH or 0
  local h = self.givenH
  if self:embedded() then
    h = self.headH + self.bodyH + footH
  else
    self.bodyH = max(self.rowH, h - self.headH - footH)
  end
  -- A shelf runs right up to its track. A short shelf list has no track.
  -- Other fixed-height lists keep a gutter so their columns never jump.
  local inset = self.opts.flush and 0 or 1
  self.reserve = self:reach() > self.visible or (not self.opts.flush and not self:embedded())
  -- The gutter can itself narrow or drop reputation, so fit once more if tall
  -- reward rows make the list scrollable.
  for pass = 1, 2 do
    self.inner = max(1, self.w - (self.reserve and (Z.scrollW + 2 * inset) or 0))
    self.boxes, self.dropped = WL.fit(self.cols, self.inner)
    self.hasFactions, self.wrapped = nil, nil
    for _, box in ipairs(self.boxes) do
      if box.key == "rep" and not self.opts.oneLine then self.hasFactions = K().factionMeasure(self, box.w - 2 * Z.cellPad) end
      if box.col.wrap then self.wrapped = self.wrapped or {} end
    end
    self.variable = self.wrapped or self.hasFactions
    if self.reserve or not self.variable or self:reach() <= self:tailFit() then break end
    self.reserve = true
  end
  if self.hasFactions and self:embedded() and #self.rows == 1 then
    self.bodyH = K().rewardRowHeight(self.rows[1], self.rowH, math.huge, self.hasFactions)
    h = self.headH + self.bodyH + footH
  end
  self.h = h
  call(f, "SetSize", self.w, h)
  self.droppedSet = {}
  for _, k in ipairs(self.dropped or {}) do self.droppedSet[k] = true end
  self.gen = self.gen + 1                     -- new boxes: every row frame places its cells again
  call(self.head, "ClearAllPoints")
  call(self.head, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
  call(self.head, "SetSize", self.inner, max(1, self.headH))
  call(self.body, "ClearAllPoints")
  call(self.body, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -self.headH)
  call(self.body, "SetSize", self.inner, self.bodyH)
  call(self.track, "ClearAllPoints")
  call(self.track, "SetPoint", "TOPRIGHT", f, "TOPRIGHT", -inset, -self.headH)
  call(self.track, "SetSize", Z.scrollW, self.bodyH)
  call(self.foot, "ClearAllPoints")
  call(self.foot, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, -(self.headH + self.bodyH))
  call(self.foot, "SetSize", self.inner, max(1, footH))
  call(self.foot, footH > 0 and "Show" or "Hide")
  call(self.pagerFs, "ClearAllPoints")
  call(self.pagerFs, "SetPoint", "RIGHT", self.foot, "RIGHT", -Z.cellPad, 0)
  self.footShown = footH > 0
  self.view.height, self.view.look, self.view.dropped = h, self.look, self.dropped
  self:paint()
  if self.lastH ~= h then
    local had = self.lastH
    self.lastH = h
    if had ~= nil and isFn(self.opts.onHeight) then
      local ok, err = pcall(self.opts.onHeight, h)
      if not ok then caught("a list's height", err) end
    end
  end
  return h
end

function L:Expand(open)
  if open == nil then open = not self.open end
  self.open = open == true
  self.off = 0
  return self:relayout()
end

-- ---- painting --------------------------------------------------------------------------------------------------------

function L:paint()
  if not self.laid or not self.boxes then return end
  self:paintHead()
  self:paintRows()
  self:paintFoot()
  self.view.frames = self.frames
  self:refreshTip()
end

function L:headWidget(i)
  local p = self.headPool[i]
  if p then return p end
  local Sk, P = K(), self.pal
  local b = self.make("Button", self.head)
  p = { b = b }
  p.fs = Sk.text(b, "small", P.head)
  p.markFs = Sk.text(b, "mark", P.sorted)   -- the sort triangle: a sign the small face has no letter for (Skin.FACES.mark)
  if self.look == "hub" then
    -- A small triangle of our own fits even the 22 px status column with the player's wider font.
    Sk.font(p.fs, "small", 11)
    p.arrow = {}
    for j = 1, 4 do
      local tick = Sk.rect(b, P.sorted, "ARTWORK")
      call(tick, "SetSize", 2 * j - 1, 1)
      p.arrow[j] = tick
    end
  elseif not WL.HOVER_FILL[self.look] then
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    call(hl, "SetAllPoints", b)
    Sk.fill(hl, P.hover.c, P.hover.a)
  end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function() if p.key then guarded("a list's column title", self.headPressed, self, p.key) end end)
    -- a cut title shows whole in the tooltip, as a cut cell does
    b:SetScript("OnEnter", function(me)
      if p.arrow then K().ink(p.fs, P.sorted) end
      local tip = p.tipTitle or (p.titleCut and p.title)
      if tip and tip ~= "" then guarded("a list's column title", K().tipShow, me or b, { tip }) end
    end)
    b:SetScript("OnLeave", function()
      if p.arrow then K().ink(p.fs, self.sortKey == p.key and P.sorted or P.head) end
      pcall(K().tipHide)
    end)
  end
  self.headPool[i] = p
  return p
end

function L:paintHead()
  local Z, P = WL.SIZE, self.pal
  local heads = {}
  if self.headH > 0 then
    for i, box in ipairs(self.boxes) do
      local p = self:headWidget(i)
      local c = box.col or box
      p.key, p.tipTitle = box.key, c.tipTitle
      local bw = box.w
      call(p.b, "ClearAllPoints")
      call(p.b, "SetPoint", "TOPLEFT", self.head, "TOPLEFT", box.x, -(self.headY or 0))
      call(p.b, "SetSize", max(1, bw), self.headH)
      call(p.b, "Show")
      local title = tostring(c.title or "")
      if self.look == "parchment" then title = title:upper() end     -- the prototype's small capitals
      call(p.fs, "ClearAllPoints")
      call(p.fs, "SetJustifyH", box.align == "RIGHT" and "RIGHT" or "LEFT")
      local pad = p.arrow and bw <= 46 and 1 or Z.cellPad
      if c.mark and self.sortKey ~= box.key then call(p.fs, "SetPoint", "CENTER", p.b, "CENTER", 0, 0)
      elseif box.align == "RIGHT" then call(p.fs, "SetPoint", "RIGHT", p.b, "RIGHT", -pad, 0)
      else call(p.fs, "SetPoint", "LEFT", p.b, "LEFT", pad, 0) end
      local sorted = self.sortKey ~= nil and box.key == self.sortKey
      K().ink(p.fs, sorted and P.sorted or P.head)
      call(p.fs, "Show")
      call(p.markFs, "ClearAllPoints")
      local mark = nil
      -- the title's room: the column less its padding, less the mark's own width (the client's measure) when sorted
      local room = max(1, bw - pad * 2)
      if sorted then
        -- read at paint time, so TableView.SORT_MARK set to another table later still switches both
        local M = (isTable(NS.TableView) and isTable(NS.TableView.SORT_MARK)) and NS.TableView.SORT_MARK or WL.SORT_MARK
        mark = self.desc and M.desc or M.asc
      end
      if p.arrow then
        call(p.markFs, "Hide")
        for j, tick in ipairs(p.arrow) do
          call(tick, "ClearAllPoints")
          if sorted then
            local right = box.align == "RIGHT"
            call(tick, "SetPoint", "CENTER", p.fs, right and "LEFT" or "RIGHT", right and -5 or 5,
              self.desc and j - 2.5 or 2.5 - j)
          end
          call(tick, sorted and "Show" or "Hide")
        end
        if sorted then room = max(1, room - 9) end
      elseif sorted then
        call(p.markFs, "SetText", mark)
        -- beside the title, anchored to it (never by an estimated width)
        if box.align == "RIGHT" then call(p.markFs, "SetPoint", "RIGHT", p.fs, "LEFT", -3, 0)
        else call(p.markFs, "SetPoint", "LEFT", p.fs, "RIGHT", 3, 0) end
        call(p.markFs, "Show")
        room = max(1, room - (K().textWidth(p.markFs, "mark")) - 3)
      else
        call(p.markFs, "Hide")
      end
      -- the title gets a width and is cut by the game past it (the owner's wider font): its own width when it fits,
      -- so the mark stays beside it, else the room; a cut title shows whole in the head's tooltip
      call(p.fs, "SetWidth", 0)
      call(p.fs, "SetText", title)
      -- (a tenth and 4 px past the measure: a box exactly the text's width is cut by rounding, and the picture tool's
      -- browser draws a little wider than the stand-in measures; the slack only widens the gap before the mark)
      local tw = K().textWidth(p.fs, "small")
      local w = tw > 0 and min(room, floor(tw * 1.1) + 4) or room
      call(p.fs, "SetWidth", w)
      p.title = title
      p.titleCut = title ~= "" and WL.isCut(p.fs, title, w, "small") or false
      heads[#heads + 1] = { key = box.key, title = title, x = box.x, w = box.w, align = box.align, sorted = sorted or nil,
        mark = mark, textW = w, cut = p.titleCut or nil }
    end
  end
  for i = #heads + 1, #self.headPool do call(self.headPool[i].b, "Hide") end
  self.view.heads = heads
end

-- A tab that draws its own rows can use the same buttons, marks and sort as a list. Its column records include x
-- and w from the row layout. The cached order belongs to this one strip, never to the shared zone job.
local Strip = { headWidget = L.headWidget, paintHead = L.paintHead, headPressed = L.headPressed }
Strip.__index = Strip
function WL.headingStrip(parent, onSort)
  return setmetatable({ head = parent, headPool = {}, view = {}, look = "hub", pal = WL.palette("hub"),
    make = function(kind, par) return CreateFrame(kind, nil, par) end, onSort = onSort }, Strip)
end
function Strip:Layout(columns, y, height)
  self.cols, self.boxes, self.headY, self.headH = columns, columns, y, height
  self:paintHead()
end
function Strip:Sort(key, desc)
  self.sortKey, self.desc, self.src = key, desc, nil
  self.selected = colKey(self.cols, key)
  self.onSort()
  return true
end
function Strip:ordered(rows)
  if not self.selected then return rows end
  if rows ~= self.src or #rows ~= self.n then
    self.rows = WL.sorted(rows, self.selected, self.desc)
    self.src, self.n = rows, #rows
  end
  return self.rows
end

-- a row of the pool: its own button, a stripe, a highlight, per column a text (and an icon, a link button)
local function itemAt(self, p, key)
  if p.row and isFn(self.opts.itemOf) then
    local ok, id, questReward, variant = pcall(self.opts.itemOf, p.row, key)
    if ok then return tonumber(id), questReward, variant end
  end
end

function L:rowWidget(i)
  local p = self.rowPool[i]
  if p then return p end
  local Sk, P = K(), self.pal
  local b = self.make("Button", self.body)
  -- kept and refilled, never made again: the text each cell shows (txt), whether it is cut (cutc), the texture each
  -- icon shows (tex), which link buttons show (linkOn), and the record the tests read (rec: texts and cut by key)
  p = { b = b, cells = {}, icons = {}, links = {}, txt = {}, cutc = {}, tex = {}, linkOn = {}, texts = {}, cut = {},
    roles = {}, marks = {}, chips = {}, tails = {}, tailTxt = {}, full = {}, tailRole = {}, tailW = {}, roomW = {},
    tailShown = {}, tailGen = {}, leads = {}, leadKey = {} }
  p.rec = { texts = p.texts, cut = p.cut, tailW = p.tailW, roomW = p.roomW, leads = p.leadKey }
  p.stripe = Sk.rect(b, P.stripe.c, "BACKGROUND", nil, P.stripe.a)
  call(p.stripe, "SetAllPoints", b)
  if WL.HOVER_FILL[self.look] then
    -- (S04, review MF1) the solid hover: a BACKGROUND fill over the stripe, shown by rowEnter, hidden by rowLeave
    p.hoverFill = Sk.rect(b, P.hover.c, "BACKGROUND", 1, P.hover.a)
    call(p.hoverFill, "SetAllPoints", b)
    call(p.hoverFill, "Hide")
  else
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    call(hl, "SetAllPoints", b)
    Sk.fill(hl, P.hover.c, P.hover.a)
  end
  if self.opts.rowRule then                         -- (S04) the thin rule under each row
    p.rule = Sk.rect(b, P.rowRule or P.rule, "BORDER")
    call(p.rule, "SetPoint", "BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    call(p.rule, "SetPoint", "BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    call(p.rule, "SetHeight", 1)
  end
  call(b, "EnableMouse", true)
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "LeftButtonUp", "RightButtonUp") end
  if isFn(b.SetScript) then
    b:SetScript("OnClick", function(_, button)
      if K().itemPress(button, itemAt(self, p)) then return end
      guarded("a list's row", self.rowPressed, self, p, button)
    end)
    b:SetScript("OnEnter", function(me) guarded("a list's row", self.rowEnter, self, p, me) end)
    b:SetScript("OnLeave", function() self:rowLeave() end)
  end
  self.rowPool[i] = p
  return p
end

function L:cellFs(p, ci)
  local fs = p.cells[ci]
  if fs then return fs end
  fs = K().text(p.b, "line", self.pal.text)
  call(fs, "SetWordWrap", false)
  p.cells[ci] = fs
  p.roles[ci] = "line"
  return fs
end

-- (S11) a cell's tail (the column's `tail`): its own font string, made the first time one is wanted
function L:cellTail(p, ci)
  local tf = p.tails[ci]
  if tf then return tf end
  tf = K().text(p.b, "line", self.pal.text)
  call(tf, "SetWordWrap", false)
  p.tails[ci] = tf
  return tf
end

-- (S04) a quest mark of Skin's in an icon cell whose column names `mark`: made the first time one is wanted
function L:cellMark(p, ci)
  local m = p.marks[ci]
  if m then return m end
  m = K().mark(p.b)
  self.frames = self.frames + 1               -- Skin.mark made a frame
  p.marks[ci] = m
  return m
end

-- (S04) the thin box of a chip cell: four 1 px textures of the row, placed around the text when it changes
function L:cellChip(p, ci)
  local e = p.chips[ci]
  if e then return e end
  local Sk = K()
  e = {}
  for _, side in ipairs({ "top", "bottom", "left", "right" }) do e[side] = Sk.rect(p.b, self.pal.chip, "BORDER") end
  p.chips[ci] = e
  return e
end
local function chipShow(e, how) for _, t in pairs(e) do call(t, how) end end

-- (S04) the picked row: a fill above the stripe and a 1 px outline, real textures made the first time a row is picked
function L:pickRow(p, on)
  on = on == true
  if p.pickOn == on then return end
  if on and not p.pickFill then
    local Sk, P = K(), self.pal
    p.pickFill = Sk.rect(p.b, P.pick.c, "BACKGROUND", 2, P.pick.a)
    call(p.pickFill, "SetAllPoints", p.b)
    p.pickEdge = Sk.edge(p.b, P.pickEdge, "BORDER", 1)
  end
  p.pickOn = on
  if p.pickFill then
    call(p.pickFill, on and "Show" or "Hide")
    for _, t in pairs(p.pickEdge) do call(t, on and "Show" or "Hide") end
  end
  p.rec.picked = on or nil
end

-- (2026-12-14) a kind symbol of Skin's (Skin.kind) at the start of a cell whose column names `lead`: made the first
-- time one is wanted (a dungeon quest's symbol before its name)
function L:cellLead(p, ci)
  local o = p.leads[ci]
  if o then return o end
  o = K().kind(p.b)
  self.frames = self.frames + 1               -- Skin.kind made a frame
  call(o.frame, "EnableMouse", false)
  p.leads[ci] = o
  return o
end

function L:cellIcon(p, ci)
  local t = p.icons[ci]
  if t then return t end
  t = p.b:CreateTexture(nil, "ARTWORK")
  call(t, "SetTexCoord", 0.07, 0.93, 0.07, 0.93)
  p.icons[ci] = t
  return t
end

-- a link cell's own button (a child of the row, so above it): the text's click goes to onCell, not onRow
function L:cellLink(p, key)
  local lb = p.links[key]
  if lb then return lb end
  lb = self.make("Button", p.b)
  call(lb, "EnableMouse", true)
  if isFn(lb.RegisterForClicks) then pcall(lb.RegisterForClicks, lb, "LeftButtonUp", "RightButtonUp") end
  if isFn(lb.SetScript) then
    lb:SetScript("OnClick", function(_, button)
      if K().itemPress(button, itemAt(self, p, key)) then return end
      guarded("a list's link", self.linkPressed, self, p, key, button)
    end)
    lb:SetScript("OnEnter", function(me) guarded("a list's link", self.rowEnter, self, p, me or lb, key) end)
    lb:SetScript("OnLeave", function() self:rowLeave() end)
  end
  p.links[key] = lb
  return lb
end

-- (SF2) A column's tail for a row: the string as the column gives it for `dropped` (leading spaces out), or nil
local NONE_DROPPED = {}
local function tailOf(c, r, dropped)
  if not isFn(c.tail) then return nil end
  local ok, t = pcall(c.tail, r, dropped)
  t = ok and type(t) == "string" and t:gsub("^%s+", "") or nil
  if t == "" then t = nil end
  return t
end
-- the first n letters of a text (letters, not bytes: a UTF-8 letter is kept whole)
local function firstLetters(s, n)
  local i, count, len = 1, 0, #s
  while i <= len and count < n do
    local b = s:byte(i)
    i = i + ((b >= 240 and 4) or (b >= 224 and 3) or (b >= 192 and 2) or 1)
    count = count + 1
  end
  return s:sub(1, i - 1)
end
WL.firstLetters = firstLetters

-- (SF2) The rows of the list that show `text` in column c (the row itself among them). The index is made the first
-- time a squeezed tail asks, once per row set (resort forgets it).
function L:sameText(c, text)
  self.sameIdx = self.sameIdx or {}
  local idx = self.sameIdx[c]
  if not idx then
    idx = {}
    for _, row in ipairs(self.rows or {}) do
      local t = WL.cell(c, row)
      local at = idx[t]
      if not at then at = {} idx[t] = at end
      at[#at + 1] = row
    end
    self.sameIdx[c] = idx
  end
  return idx[text] or NONE_DROPPED
end

-- (SF2) Would row r still be told apart from every other row of the list with the same text in column c (box ci),
-- were its tail drawn as `cand` (a string; nil = no tail in the cell)? Told apart: the other row's tail, in its short
-- and in its whole form, differs from `cand`; or another column shown says something else for the two rows. The
-- hard rule: never a bare quest name next to another of the same name.
function L:tailTellsApart(c, ci, r, text, cand)
  local same = self:sameText(c, text)
  for _, r2 in ipairs(same) do
    if r2 ~= r then
      local apart = cand ~= nil and cand ~= tailOf(c, r2, NONE_DROPPED) and cand ~= tailOf(c, r2, self.droppedSet)
      if not apart then
        for bi, box in ipairs(self.boxes or {}) do
          if bi ~= ci and WL.cell(box.col, r) ~= WL.cell(box.col, r2) then apart = true break end
        end
      end
      if not apart then return false end
    end
  end
  return true
end

-- One row frame showing row `r` at index `idx`. Nothing here makes a table, a closure or a string for a cell already
-- seen: the texts come from cellText, the frame's own tables are refilled, a cell's SetText is skipped when it already
-- shows that text, and its place is set again only after a new layout (gen).
-- (M1-094) A row the caller draws itself (opts.wide(row) -> painter): the row frame keeps its place, stripe, rule,
-- hover, pick and click; its cells are hidden and a frame of the row's own (no mouse: the row takes the click) is
-- handed to painter(frame, row, width, height, rec), rec a table kept with the row frame for the painter's own
-- widgets. A row frame that drew a wide row and gets an ordinary row again places its cells afresh.
function L:hideCells(p)
  K().hideFactions(p)
  for ci, fs in pairs(p.cells) do call(fs, "Hide") p.txt[ci] = nil p.cutc[ci] = nil end
  for ci, tf in pairs(p.tails) do call(tf, "Hide") p.tailTxt[ci] = nil p.tailShown[ci] = nil p.full[ci] = nil end
  for _, t in pairs(p.icons) do call(t, "Hide") end
  for _, m in pairs(p.marks) do call(m.frame, "Hide") m.lastMark = nil end
  for _, e in pairs(p.chips) do chipShow(e, "Hide") end
  for ci, o in pairs(p.leads) do call(o.frame, "Hide") p.leadKey[ci] = nil end
  for key, lb in pairs(p.links) do call(lb, "Hide") p.linkOn[key] = false end
  for key in pairs(p.texts) do p.texts[key] = nil end
  for key in pairs(p.cut) do p.cut[key] = nil end
end
function L:paintWide(p, i, idx, r, painter)
  if p.gen ~= self.gen or not p.wideOn then
    call(p.b, "ClearAllPoints")
    call(p.b, "SetPoint", "TOPLEFT", self.body, "TOPLEFT", 0, -(i - 1) * self.rowH)
    call(p.b, "SetSize", self.inner, self.rowH)
  end
  if not p.wideOn then self:hideCells(p) end
  if p.row == nil then call(p.b, "Show") end
  p.row, p.index, p.gen, p.dgen = r, idx, self.gen, self.dgen
  call(p.stripe, idx % 2 == 0 and "Show" or "Hide")
  if not p.wideF then
    p.wideF = self.make("Frame", p.b)
    call(p.wideF, "SetAllPoints", p.b)
    call(p.wideF, "EnableMouse", false)
    p.wideRec = {}
  end
  call(p.wideF, "Show")
  p.wideOn = true
  local ok, err = pcall(painter, p.wideF, r, self.inner, self.rowH, p.wideRec)
  if not ok then caught("a list's own row", err) end
  local rec = p.rec
  rec.index, rec.id, rec.icon, rec.wide = idx, isTable(r) and r.id or nil, nil, true
end

function L:paintRow(p, i, idx, r, y, height)
  if isFn(self.opts.wide) then
    local okW, painter = pcall(self.opts.wide, r)
    if okW and isFn(painter) then return self:paintWide(p, i, idx, r, painter) end
  end
  local Z, Sk, P = WL.SIZE, K(), self.pal
  Sk.hideFactions(p)
  local relaid = p.gen ~= self.gen or p.wideOn == true or p.rowY ~= y or p.rowHeight ~= height
  p.rowY, p.rowHeight = y, height
  if p.wideOn then
    call(p.wideF, "Hide")
    p.wideOn = false
    p.rec.wide = nil
  end
  if relaid then
    call(p.b, "ClearAllPoints")
    call(p.b, "SetPoint", "TOPLEFT", self.body, "TOPLEFT", 0, -y)
    call(p.b, "SetSize", self.inner, height)
    for key in pairs(p.texts) do p.texts[key] = nil end
    for key, lb in pairs(p.links) do call(lb, "Hide") p.linkOn[key] = false end
  end
  if p.row == nil then call(p.b, "Show") end            -- it was hidden (no row) or is new
  p.row, p.index, p.gen, p.dgen = r, idx, self.gen, self.dgen
  call(p.stripe, idx % 2 == 0 and "Show" or "Hide")
  local icon = nil
  local boxes = self.boxes
  for ci = 1, #boxes do
    local box = boxes[ci]
    local c = box.col
    local fs = self:cellFs(p, ci)
    local x0, cw = box.x + Z.cellPad, max(1, box.w - Z.cellPad * 2)
    local it = p.icons[ci]
    local reward = c.reward or (c.key == "xp" and "xp") or (c.key == "skill" and "skill") or (c.key == "standing" and "rep")
    local role = reward and "body" or c.role or "line"
    if c.kind == "icon" and c.mark then
      -- (S04) Skin's quest mark: row.mark and row.colour (mark = true), else what the column's function answers
      local mk, ck
      if isFn(c.mark) then
        local ok, a, b = pcall(c.mark, r)
        if ok then mk, ck = a, b end
      elseif isTable(r) then
        mk, ck = r.mark, r.colour
      end
      local m = p.marks[ci]
      if mk ~= nil then
        m = self:cellMark(p, ci)
        if relaid or m.lastMark ~= mk or m.lastC ~= ck then
          call(m.frame, "ClearAllPoints")
          call(m.frame, "SetPoint", "LEFT", p.b, "LEFT", x0, 0)
          m:Set(mk, ck, self.markSize)
          m.lastMark, m.lastC = mk, ck
        end
        call(m.frame, "Show")
        icon = icon or mk
      elseif m then
        call(m.frame, "Hide")
        m.lastMark = nil
      end
      x0, cw = x0 + self.markSize + Z.iconGap, max(1, cw - self.markSize - Z.iconGap)
    elseif c.kind == "icon" then
      local tex = nil
      if isFn(c.icon) then local ok, v = pcall(c.icon, r) tex = ok and v or nil end
      it = self:cellIcon(p, ci)
      local size = c.iconSize or Z.icon
      if relaid then
        call(it, "ClearAllPoints")
        call(it, "SetPoint", "LEFT", p.b, "LEFT", x0, 0)
        local tint = c.iconTint
        call(it, "SetSize", size, size)
        -- A pooled cell may previously have held a tinted chain symbol.
        if tint then call(it, "SetVertexColor", tint[1], tint[2], tint[3])
        else call(it, "SetVertexColor", 1, 1, 1) end
      end
      if tex ~= nil then
        if p.tex[ci] ~= tex then call(it, "SetTexture", tex) p.tex[ci] = tex end
        call(it, "Show")
      else
        call(it, "Hide")
      end
      icon = icon or tex
      x0, cw = x0 + size + Z.iconGap, max(1, cw - size - Z.iconGap)
    elseif it and relaid then
      call(it, "Hide")
    end
    -- (2026-12-14) the column's `lead` (a function of the row -> a Skin.kind key, or nil): a kind symbol at the
    -- cell's start, the text after it. A row frame given a row with another lead re-places its text (as a new layout)
    local leadKey = nil
    if isFn(c.lead) then local ok, v = pcall(c.lead, r) leadKey = ok and type(v) == "string" and v or nil end
    local leadMoved = (p.leadKey[ci] or false) ~= (leadKey or false)
    if leadKey or p.leads[ci] then
      local lo = leadKey and self:cellLead(p, ci) or p.leads[ci]
      if leadKey then
        if relaid or leadMoved then
          call(lo.frame, "ClearAllPoints")
          call(lo.frame, "SetPoint", "LEFT", p.b, "LEFT", x0, 0)
          lo:Set(leadKey, Z.lead)
        end
        call(lo.frame, "Show")
        x0, cw = x0 + Z.lead + Z.iconGap, max(1, cw - Z.lead - Z.iconGap)
      else
        call(lo.frame, "Hide")
      end
    end
    p.leadKey[ci] = leadKey
    if relaid and p.marks[ci] and not (c.kind == "icon" and c.mark) then
      call(p.marks[ci].frame, "Hide")
      p.marks[ci].lastMark = nil
    end
    if relaid and p.roles[ci] ~= role then          -- (S04) a column of another font role took this cell
      K().font(fs, role)
      p.roles[ci] = role
    end
    if relaid or leadMoved then
      call(fs, "ClearAllPoints")
      call(fs, "SetPoint", "LEFT", p.b, "LEFT", x0, 0)
      call(fs, "SetWidth", cw)            -- the game cuts a longer text and draws the ellipsis itself
      call(fs, "SetWordWrap", c.wrap == true)
      call(fs, "SetHeight", height)
      call(fs, "SetJustifyH", box.align)
      call(fs, "Show")
      p.txt[ci] = nil                     -- a new width: set the text and measure the cut again
      if p.chips[ci] and c.kind ~= "chip" then chipShow(p.chips[ci], "Hide") end
    end
    local text = self:cellText(c, idx, r)
    if isFn(c.fit) then text = self:fitText(c, r, text, cw, role) end
    local changed = text ~= p.txt[ci]
    if changed then
      call(fs, "SetText", text)
      p.txt[ci] = text
      p.cutc[ci] = WL.isCut(fs, text, cw, role)
      if c.kind == "chip" then
        -- (S04) the box hugs the text (the client's measure), 4 px each side, 16 high, in the cell's own room;
        -- the text is centred in it. Placed from the cell's edge by the measured width, never an estimate.
        local e = self:cellChip(p, ci)
        if text == "" then
          chipShow(e, "Hide")
        else
          local bw = min(cw, floor(Sk.textWidth(fs, role) + 0.5) + 8)
          local bh = min(height, self.chipH)
          local bx = box.align == "RIGHT" and (x0 + cw - bw) or (box.align == "CENTER" and (x0 + floor((cw - bw) / 2)) or x0)
          local top = -floor((height - bh) / 2)
          call(fs, "ClearAllPoints")
          call(fs, "SetPoint", "LEFT", p.b, "LEFT", bx, 0)
          call(fs, "SetWidth", bw)
          call(fs, "SetJustifyH", "CENTER")
          for side, t in pairs(e) do
            call(t, "ClearAllPoints")
            if side == "top" or side == "bottom" then
              call(t, "SetPoint", "TOPLEFT", p.b, "TOPLEFT", bx, side == "top" and top or (top - bh + 1))
              call(t, "SetSize", bw, 1)
            else
              call(t, "SetPoint", "TOPLEFT", p.b, "TOPLEFT", side == "left" and bx or (bx + bw - 1), top)
              call(t, "SetSize", 1, bh)
            end
          end
          chipShow(e, "Show")
        end
      end
    end
    local col = nil
    if isFn(c.colour) then
      local ok, v = pcall(c.colour, r, self.opts.midnight and Sk.MIDNIGHT or nil)
      col = ok and isTable(v) and v or nil
    end
    col = col or (c.kind == "link" and P.link) or (c.kind == "chip" and P.chip)
      or P.text
    if reward and text:find("%d") then
      -- a column may say what a row's amount is (`rewardOf`: an XP cell that holds a reputation amount, M1-227 S7)
      if isFn(c.rewardOf) then
        local okR, kind = pcall(c.rewardOf, r, text)
        if okR and type(kind) == "string" then reward = kind end
      end
      col = Sk.rewardColour(reward == "rep" and text:sub(1,1) == "-" and "loss" or reward, self.look == "parchment")
    end
    Sk.ink(fs, col)
    if c.key == "rep" then
      local stack = Sk.factionCell(p, r, x0, height, self.look == "parchment", self.hasFactions)
      call(fs, stack and "Hide" or "Show")
      if stack then p.cutc[ci] = nil end
    end
    -- (S11 review MF2, second round) a tail: right after the text, never cut; the text is cut before it.
    -- The tail has NO width of ours (SetWidth(0): the game sizes it by its own text, so nothing can cut it) and
    -- stands WL.SIZE.tailGap past the text's own box: one gap from an anchor, the same on every row (any typed
    -- space at its start is dropped). The text keeps its own width too (0) when text, gap and tail fit the cell;
    -- else it gets what is left after the gap and the tail, measured from the tail's OWN font string (Skin.textWidth:
    -- the client's measure, after the font is set), and the game cuts it with its ellipsis.
    local tail = tailOf(c, r, self.droppedSet)
    local tf = p.tails[ci]
    if tail or tf then
      if tail and text ~= "" then
        tf = tf or self:cellTail(p, ci)
        if relaid or changed or p.tailTxt[ci] ~= tail or p.tailGen[ci] ~= self.dgen then
          if p.tailRole[ci] ~= role then K().font(tf, role) p.tailRole[ci] = role end
          call(tf, "SetText", tail)
          call(tf, "SetWidth", 0)
          call(tf, "SetHeight", height)
          call(tf, "SetJustifyH", "LEFT")
          p.tailTxt[ci], p.tailGen[ci] = tail, self.dgen
          local gap = Z.tailGap
          local tw = Sk.textWidth(tf, role)
          local bw = Sk.textWidth(fs, role)
          local room = max(1, floor(cw - gap - tw))
          local fits = bw <= room
          local shown = tail
          if not fits then
            -- (SF2) the text's readable least: its first tailNameMin letters, measured on its own font string by the
            -- client (the whole text when it is no longer than that)
            local least = bw
            local head = firstLetters(text, Z.tailNameMin)
            if head ~= text then
              call(fs, "SetText", head)
              least = min(bw, (Sk.textWidth(fs, role)))
              call(fs, "SetText", text)
            end
            if room < least then
              -- the tail gives way first: its short form, then out of the cell, each only while the rows of the same
              -- text are still told apart
              local short = tailOf(c, r, NONE_DROPPED)
              if short and short ~= tail and self:tailTellsApart(c, ci, r, text, short) then
                call(tf, "SetText", short)
                shown, tw = short, (Sk.textWidth(tf, role))
                room = max(1, floor(cw - gap - tw))
                fits = bw <= room
              end
              if not fits and room < least and self:tailTellsApart(c, ci, r, text, nil) then shown = false end
            end
          end
          p.tailShown[ci] = shown
          call(tf, "ClearAllPoints")
          if shown then
            call(fs, "SetWidth", fits and 0 or room)
            call(tf, "SetPoint", "LEFT", fs, "RIGHT", gap, 0)
            -- cut: the text is, or the tail drawn is not the whole one (the tooltip then says both whole)
            p.cutc[ci] = (not fits) or shown ~= tail
            p.tailW[ci], p.roomW[ci] = tw, fits and bw or room
          else
            call(fs, "SetWidth", cw)
            p.cutc[ci] = true
            p.tailW[ci], p.roomW[ci] = 0, cw
          end
          p.txt[ci] = text
        end
        if p.tailShown[ci] then
          Sk.ink(tf, col)
          call(tf, "Show")
        else
          call(tf, "Hide")
        end
        p.full[ci] = text .. " " .. tail
      elseif tf and p.tailTxt[ci] then
        call(tf, "Hide")
        p.tailTxt[ci], p.tailShown[ci] = nil, nil
        call(fs, "SetWidth", cw)
        p.cutc[ci] = WL.isCut(fs, text, cw, role)
        p.full[ci] = nil
      end
    end
    p.texts[box.key] = p.full[ci] or text
    p.cut[box.key] = p.cutc[ci] or nil
    -- A caller-drawn button shares the link pool's hide rules on narrower and full-width rows.
    if isFn(c.control) then
      p.links[box.key] = c.control(p, r, box)
    elseif c.kind == "link" then
      local key = box.key
      if text ~= "" then
        local lb = self:cellLink(p, key)
        if changed then
          -- the button hugs the text (the client's measure), never wider than the cell
          local tw = min(cw, (Sk.textWidth(fs, role)))
          call(lb, "ClearAllPoints")
          if box.align == "RIGHT" then call(lb, "SetPoint", "RIGHT", p.b, "LEFT", x0 + cw + 2, 0)
          else call(lb, "SetPoint", "LEFT", p.b, "LEFT", x0 - 2, 0) end
          call(lb, "SetSize", max(4, tw + 4), height)
        end
        if not p.linkOn[key] then call(lb, "Show") p.linkOn[key] = true end
      elseif p.linkOn[key] then
        call(p.links[key], "Hide")
        p.linkOn[key] = false
      end
    end
  end
  if relaid then
    for ci = #boxes + 1, #p.cells do call(p.cells[ci], "Hide") p.txt[ci] = nil end
    for ci, tf in pairs(p.tails) do if not boxes[ci] then call(tf, "Hide") p.tailTxt[ci] = nil p.full[ci] = nil end end
    for ci, t in pairs(p.icons) do if not boxes[ci] then call(t, "Hide") end end
    for ci, o in pairs(p.leads or {}) do if not boxes[ci] then call(o.frame, "Hide") p.leadKey[ci] = nil end end
    for ci, m in pairs(p.marks) do if not boxes[ci] then call(m.frame, "Hide") m.lastMark = nil end end
    for ci, e in pairs(p.chips) do if not boxes[ci] then chipShow(e, "Hide") end end
  end
  local rec = p.rec
  rec.index, rec.id, rec.icon = idx, isTable(r) and r.id or nil, icon
end

-- (M1-227) A column's `fit`: the first of its forms that fits `width`, measured by the client on a font string of
-- the list's own with no width (so nothing is cut while it is measured), once per text and font role. The last form
-- when none fits. `text` (the cell's own) when the column gives no forms for this row. The column is told which
-- columns the list dropped ({ [key] = true }, as `tail` is): a cell may say more when its neighbour is gone.
function L:fitText(c, r, text, width, role)
  local ok, forms = pcall(c.fit, r, self.droppedSet or {})
  if not (ok and isTable(forms) and #forms > 0) then return text end
  -- (M1-236) the small face taken late (Skin.faceEpoch): the widths kept were measured in the fall back's letters
  local e = K().faceEpoch
  if self.fitEpoch ~= e then self.fitEpoch, self.fitW = e, nil end
  local seen = self.fitW
  if not seen then seen = {} self.fitW = seen end
  local byRole = seen[role]
  if not byRole then byRole = {} seen[role] = byRole end
  local fs = self.fitFs
  for i = 1, #forms do
    local t = tostring(forms[i])
    local w = byRole[t]
    if not w then
      if not fs then
        fs = K().text(self.frame, role)
        call(fs, "SetWordWrap", false)
        call(fs, "Hide")
        self.fitFs = fs
      end
      if self.fitRole ~= role then K().font(fs, role) self.fitRole = role end
      call(fs, "SetText", t)
      w = K().textWidth(fs, role)
      byRole[t] = w
    end
    if w <= width + 0.5 then return t end
  end
  return tostring(forms[#forms])
end

-- A list of alternative stacks can take several lines. Measure the visible
-- cells with the same font and width as the row, once per layout.
function L:rowHeight(r)
  if not self.wrapped then
    return self.hasFactions and K().rewardRowHeight(r, self.rowH, self.bodyH, self.hasFactions) or self.rowH
  end
  if self.wrapped[r] then return self.wrapped[r] end
  local fs = self.wrapMeasure
  if not fs then
    fs = K().text(self.frame, "line")
    call(fs, "SetWordWrap", true)
    call(fs, "Hide")
    self.wrapMeasure = fs
  end
  local h = self.rowH
  for _, box in ipairs(self.boxes) do
    if box.col.wrap then
      -- Leave a little room for fractional glyph widths on scaled frames.
      call(fs, "SetWidth", max(1, floor((box.w - 2 * WL.SIZE.cellPad) * 0.94)))
      call(fs, "SetText", WL.cell(box.col, r))
      h = max(h, K().textHeight(fs, "line") + 5)
    end
  end
  self.wrapped[r] = min(self.bodyH, math.ceil(h))
  return self.wrapped[r]
end

function L:fitVisible(first, step, count)
  if not self.wrapped then
    return K().fitRewards(self.rows, first, step, count, self.rowH, self.bodyH, self.hasFactions)
  end
  local used = 0
  for i = 1, count do
    local row = self.rows[first + step * (i - 1)]
    if not row then return max(1, i - 1) end
    used = used + self:rowHeight(row)
    if used > self.bodyH then return max(1, i - 1) end
  end
  return count
end

function L:tailFit()
  if not self.variable then return self.visible end
  return self:fitVisible(self:reach(), -1, self.visible)
end

function L:paintRows()
  local rows = self.rows
  local total = #rows
  local n = self.visible
  self.off = WL.clamp(self.off, self:reach(), self:tailFit())
  local y = 0
  if self.variable then
    n = self:fitVisible(self.off + 1, 1, min(n, self:reach() - self.off))
  end
  if self.part then n = n + self.part end           -- (S04) opts.partial: the part row under the whole ones
  local gen, dgen = self.gen, self.dgen
  local picked = isFn(self.opts.picked) and self.opts.picked or nil
  local drawn = self.viewRows
  local k = 0
  for i = 1, n do
    local idx = self.off + i
    local r = rows[idx]
    if not r then
      local p = self.rowPool[i]
      if p and p.row ~= nil then call(p.b, "Hide") p.row, p.index = nil, nil end
    else
      local p = self:rowWidget(i)
      -- the same row at the same index after no new layout and no new row set: nothing to repaint
      local h = self.variable and self:rowHeight(r) or self.rowH
      if p.row ~= r or p.index ~= idx or p.gen ~= gen or p.dgen ~= dgen or p.rowY ~= y then
        self:paintRow(p, i, idx, r, y, h)
        if p.wideOn then
          call(p.b, "ClearAllPoints")
          call(p.b, "SetPoint", "TOPLEFT", self.body, "TOPLEFT", 0, -y)
          p.rowY = y
        end
      end
      y = y + h
      -- (S04) the picked row is asked on every paint: what is open at the side changes without new rows
      if picked then
        local okP, on = pcall(picked, r, idx)
        self:pickRow(p, okP and on == true)
      end
      k = k + 1
      drawn[k] = p.rec
    end
  end
  for j = #drawn, k + 1, -1 do drawn[j] = nil end
  for i = n + 1, #self.rowPool do
    local p = self.rowPool[i]
    if p.row ~= nil then call(p.b, "Hide") p.row, p.index = nil, nil end
  end
  if total == 0 then
    local e = type(self.opts.empty) == "string" and self.opts.empty or WL.EMPTY
    call(self.emptyFs, "SetText", e)
    call(self.emptyFs, "Show")
    self.view.empty = e
  else
    if self.view.empty ~= false then call(self.emptyFs, "Hide") end
    self.view.empty = false
  end
  self.view.rows, self.view.first, self.view.total, self.view.visible = drawn, self.off, total, n
  self:paintScroll()
end

function L:paintScroll()
  local Z = WL.SIZE
  local y, h = WL.thumb(self.bodyH, self:tailFit(), self:reach(), self.off)
  if not y then
    call(self.thumb, "Hide")
    call(self.track, self.reserve and #self.rows > 0 and not self:embedded() and "Show" or "Hide")
    self.view.thumb = false
    return
  end
  call(self.track, "Show")
  call(self.thumb, "ClearAllPoints")
  call(self.thumb, "SetPoint", "TOPLEFT", self.track, "TOPLEFT", 0, -y)
  call(self.thumb, "SetSize", Z.scrollW, h)
  call(self.thumb, "Show")
  local t = self.thumbRec                     -- one record, refilled each paint
  t.y, t.h = y, h
  self.view.thumb = t
end

function L:paintFoot()
  local total = #self.rows
  local shownN = min(self.view.visible or self.visible, max(0, total - self.off))
  local pager = ""
  local link = nil
  if self:embedded() then
    local _
    _, link = WL.expander(total, self.limit, self.open, self.opts.expandText)
    if self:reach() > self.visible then pager = WL.pager(self.off + 1, self.off + shownN, total) end
  else
    pager = WL.pager(self.off + 1, self.off + shownN, total)
  end
  if not self.footShown then pager, link = "", nil end
  call(self.pagerFs, "SetText", pager)
  call(self.pagerFs, pager ~= "" and "Show" or "Hide")
  if link then
    call(self.expandFs, "SetText", link)
    call(self.expandBtn, "Show")
  else
    call(self.expandBtn, "Hide")
  end
  self.view.pager, self.view.expander = pager, link
end

-- ---- moving --------------------------------------------------------------------------------------------------------

function L:ScrollTo(off)
  if not self.laid or not self.visible then                 -- before the first Layout: kept, clamped by the paint
    self.off = max(0, floor(tonumber(off) or 0))
    return false
  end
  local o = WL.clamp(off, self:reach(), self:tailFit())
  if o == self.off and self.view.first == o then return false end
  self.off = o
  if self.opts.rememberOffset then self.opts.bookmark.offset = o end
  self:paintRows()
  self:paintFoot()
  self:refreshTip()
  return true
end
function L:Scroll(rows)
  local step = tonumber(rows) or 0
  -- Above the viewport a single tall quest can fill the space of several short ones.
  if step < 0 and self.variable and self.off > 0 then
    step = -self:fitVisible(self.off, -1, min(self.off, -step))
  end
  return self:ScrollTo(self.off + step)
end

local function cursorY(frame)
  local fn = rawget(_G, "GetCursorPosition")
  if not isFn(fn) then return nil end
  local ok, _, y = pcall(fn)
  if not ok or type(y) ~= "number" then return nil end
  local okS, s = call(frame, "GetEffectiveScale")
  s = (okS and type(s) == "number" and s > 0) and s or 1
  return y / s
end

function L:trackPressed()
  local page = max(1, (self.view.visible or self.visible or 1) - 1)
  local y = cursorY(self.track)
  local okT, top = call(self.track, "GetTop")
  local t = self.view.thumb
  if y and okT and type(top) == "number" and isTable(t) and (top - y) < t.y then return self:Scroll(-page) end
  return self:Scroll(page)
end
function L:dragStart()
  local y = cursorY(self.track)
  if not y then return end
  self.drag = { y = y, off = self.off }
end
function L:dragMove()
  local d = self.drag
  if not isTable(d) then return end
  local fn = rawget(_G, "IsMouseButtonDown")
  if isFn(fn) then
    local ok, down = pcall(fn, "LeftButton")
    if ok and down == false then self.drag = false return end
  end
  local y = cursorY(self.track)
  if not y then return end
  local t = self.view.thumb
  local room = isTable(t) and (self.bodyH - t.h) or 0
  if room <= 0 then return end
  self:ScrollTo(d.off + (d.y - y) / room * WL.maxOff(self:reach(), self:tailFit()))
end

-- Keyboard selection lives on the page, never on a reused button. Only a
-- focused search field invokes these commands. Never enable global keyboard input.
function L:selected()
  for i, rec in ipairs(self.view.rows) do
    if rec.picked then return self.rowPool[i] end
  end
end

-- Pages can supply a compound key for distinct sources of the same item.
function WL.identity(section, row)
  if section and isFn(section.rowKey) then
    local ok, id = pcall(section.rowKey, row)
    if ok and (type(id) == "number" or type(id) == "string") then return id end
  end
  return row.id or row.item or row.quest or row.key
end

function L:choose(idx)
  local b = self.opts.bookmark
  local row = self.rows[idx]
  if b and row then
    if self.opts.choose then self.opts.choose() end
    b.index = idx
    local id = WL.identity(self.opts.section, row)
    b.id = (type(id) == "number" or type(id) == "string") and id or nil
  end
end

function L:navigate(key)
  local n = #self.rows
  if n == 0 or not self.opts.bookmark then return end
  local p = self:selected()
  local idx = p and p.index or self.off + 1
  local step = max(1, #self.view.rows)
  if key == "HOME" then idx = 1
  elseif key == "END" then idx = n
  elseif key == "PAGEUP" then idx = idx - step
  elseif key == "PAGEDOWN" then idx = idx + step
  elseif key == "UP" then idx = idx - (p and 1 or 0)
  elseif key == "DOWN" then idx = idx + (p and 1 or 0)
  else return end
  idx = max(1, min(n, idx))
  -- (M1-204 review) opts.inert(row) -> bool: a row that is not a choice (a heading among the rows). The keys step
  -- over it, in the direction of the move and, at an end, back to the nearest row that is a choice.
  local inert = isFn(self.opts.inert) and self.opts.inert or nil
  if inert and inert(self.rows[idx]) then
    local dir = (key == "UP" or key == "PAGEUP" or key == "END") and -1 or 1
    local j = idx
    while self.rows[j] and inert(self.rows[j]) do j = j + dir end
    if not self.rows[j] then
      j = idx
      while self.rows[j] and inert(self.rows[j]) do j = j - dir end
    end
    if not self.rows[j] then return end
    idx = j
  end
  self:choose(idx)
  if key == "PAGEUP" then self:Scroll(-step)
  elseif key == "PAGEDOWN" then self:Scroll(step) end
  if idx <= self.off then self:ScrollTo(idx - 1)
  elseif idx > self.off + #self.view.rows then
    local fit = self.visible
    if self.variable then
      fit = self:fitVisible(idx, -1, min(idx, fit))
    end
    self:ScrollTo(idx - fit)
  end
  self:paintRows()
  p = self:selected()
  if p then
    self:rowEnter(p)
    self.keyTip = true
  end
end

-- ---- the mouse on a row ------------------------------------------------------------------------------------------

function L:rowPressed(p, button)
  if not p.row or not isFn(self.opts.onRow) then return end
  if isFn(self.opts.inert) and self.opts.inert(p.row) then return end   -- a heading is not a choice
  self:choose(p.index)
  self.opts.onRow(p.row, p.index, button or "LeftButton")
end

function L:linkPressed(p, key, button)
  if not p.row then return end
  if isFn(self.opts.inert) and self.opts.inert(p.row) then return end
  self:choose(p.index)
  if isFn(self.opts.onCell) then self.opts.onCell(p.row, key, button or "LeftButton")
  elseif isFn(self.opts.onRow) then self.opts.onRow(p.row, p.index, button or "LeftButton") end
end

-- the row's tooltip: each cut text whole, then the caller's lines. Nothing to say: none.
-- (2026-12-15) opts.tipHead(row) -> text: when the caller's opts.tip has lines for the row, that text is the first line
-- (the row's name), and a cut cell that only repeats it (the name's own cell, whole with its tail) is left out; the
-- other cut cells follow with their titles.
function L:tipLines(p)
  local lines = {}
  local head = nil
  if isFn(self.opts.tipHead) and isFn(self.opts.tip) then
    local okM, more = pcall(self.opts.tip, p.row)
    if okM and isTable(more) and #more > 0 then
      local okH, h = pcall(self.opts.tipHead, p.row)
      if okH and type(h) == "string" and h ~= "" then head = h lines[1] = h end
    end
  end
  for ci, box in ipairs(self.boxes or {}) do
    local text = (p.full and p.full[ci]) or p.txt[ci]
    if head and type(text) == "string" and text:sub(1, #head) == head then text = nil end
    if p.cutc[ci] and type(text) == "string" and text ~= "" then
      if #lines == 0 then lines[1] = text
      else
        local col = box.col
        local title = col and col.title and col.title ~= "" and (col.title .. ": ") or ""
        lines[#lines + 1] = { text = title .. text, colour = { 1, 1, 1 } }
      end
    end
  end
  if isFn(self.opts.tip) then
    local ok, more = pcall(self.opts.tip, p.row)
    if ok and isTable(more) then
      for _, l in ipairs(more) do lines[#lines + 1] = l end
    end
  end
  return lines
end

function L:rowEnter(p, owner, key)
  self.hoverKey, self.keyTip = key, nil
  if self.view.gameTip then
    call(rawget(_G, "GameTooltip"), "Hide")
    self.view.gameTip = nil
  end
  -- remembered, so a repaint under a still pointer (the wheel) can say the new row's tooltip (refreshTip)
  local was = self.hoverP
  if was and was ~= p and was.hoverFill then call(was.hoverFill, "Hide") end
  self.hoverP, self.hoverOwner, self.hoverRow, self.hoverIndex = p, owner or p.b, p.row, p.index
  if p.hoverFill then call(p.hoverFill, p.row and "Show" or "Hide") end      -- (S04) the solid hover's fill
  if not p.row then pcall(K().tipHide) return end
  local lines = self:tipLines(p)
  -- an item's row: the game's own tooltip of the item, with the row's lines under it (M1-039; QuestSheet.itemTip)
  if isFn(self.opts.itemOf) then
    local item, _, variant = itemAt(self, p, key)
    local QS = NS.QuestSheet
    if item and isTable(QS) and isFn(QS.itemTip) then
      -- Unlike a named item button, a list can start with any detail (for instance price).
      local extra = { {} }
      for _, line in ipairs(lines) do extra[#extra + 1] = type(line) == "string" and { text = line } or line end
      local okT, drew = pcall(QS.itemTip, owner or p.b, item, extra, variant)
      if okT and drew then self.view.gameTip = item return end
    end
    if item then
      local info = K().item(item)
      local title = info.name or (key and p.texts[key]) or p.row.name or ("Item " .. item)
      local colour = { K().qualityColour(info.quality or p.row.quality) }
      if lines[1] ~= title then table.insert(lines, 1, { text = title, colour = colour }) end
      return K().tipShow(owner or p.b, lines)
    end
  end
  -- a spell's row: the game's own spell tooltip (M1-049; WikiPage.spellTip: SetOwner, SetSpellByID)
  if isFn(self.opts.spellOf) then
    local okS, spell = pcall(self.opts.spellOf, p.row)
    local WPg = NS.WikiPage
    if okS and type(spell) == "number" and isTable(WPg) and isFn(WPg.spellTip) then
      local okT, drew = pcall(WPg.spellTip, owner or p.b, spell, lines)
      if okT and drew then self.view.gameTip = spell return end
    end
  end
  if #lines == 0 then pcall(K().tipHide) return end
  K().tipShow(owner or p.b, lines)
end

function L:rowLeave()
  self.keyTip = nil
  local was = self.hoverP
  if was and was.hoverFill then call(was.hoverFill, "Hide") end
  self.hoverP, self.hoverOwner, self.hoverRow, self.hoverIndex = nil, nil, nil, nil
  -- the game's own tooltip a row showed (an item's, a spell's) is hidden whatever Skin's tooltip is (M1-049)
  if self.view and self.view.gameTip then
    self.view.gameTip = nil
    local T = rawget(_G, "GameTooltip")
    if isTable(T) then call(T, "Hide") end
    local WPg = NS.WikiPage
    if isTable(WPg) then WPg.tipSpell = nil end
  end
  pcall(K().tipHide)
end

-- After a repaint: the pointer has not moved, so the game sends no new OnEnter, but the row frame under it may now
-- hold another row (the wheel, a sort, new rows). Say that row's tooltip, or hide it when the frame holds none. The
-- client is asked whether the pointer is still over the frame (IsMouseOver, behind type() and pcall: not seen on
-- Forever); an answer of false drops the hover, no answer keeps it.
function L:refreshTip()
  local p, owner = self.hoverP, self.hoverOwner
  if not p then return end
  if p.row == self.hoverRow and p.index == self.hoverIndex then return end
  if self.keyTip then return self:rowLeave() end
  local ok, over = call(owner, "IsMouseOver")
  if ok and over == false then return self:rowLeave() end
  local okS, shown = call(owner, "IsShown")
  if not p.row or (okS and shown == false) then return self:rowLeave() end
  guarded("a list's row", self.rowEnter, self, p, owner, self.hoverKey)
end
