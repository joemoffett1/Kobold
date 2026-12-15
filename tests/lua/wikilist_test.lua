-- The Compendium's list widget (WikiList.lua, ticket M1-034; notes/wikilist.md) through the stand-in client: the
-- logic (column widths, cell texts, sorting, offset and thumb maths, the pager and the expander), then the widget
-- with 10,000 rows: the row frames stay a fixed pool however far it scrolls or however often it sorts, a sort by a
-- column title, the wheel and the scroll bar, cut text shown whole in the tooltip, the empty line, the pager line,
-- the row click and the link cell click, and the "show all N" form of a short embedded list.
--   luajit tests/lua/wikilist_test.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db (client.load checks it is there; nothing of it is read)
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 30 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end

-- the .toc lists the file, after the kit it draws with
local files, at = {}, {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line at[line] = #files end
end
f:close()
ok(at["WikiList.lua"] ~= nil, "the .toc lists WikiList.lua")
ok(at["Skin.lua"] and at["WikiList.lua"] and at["Skin.lua"] < at["WikiList.lua"], "WikiList.lua loads after Skin.lua")

client.install()
-- every frame made is counted (the pool must not grow with the rows)
local made = 0
local CF = _G.CreateFrame
_G.CreateFrame = function(...) made = made + 1 return CF(...) end
local loaded, err = pcall(client.load, dir, { "Skin.lua", "WikiList.lua" })
ok(loaded, "Skin.lua and WikiList.lua load: " .. tostring(err))
local NS = _G.KoboldsCandleNS
local WL, Skin = NS.WikiList, NS.Skin
if not ok(type(WL) == "table" and type(WL.create) == "function", "NS.WikiList.create exists") then
  say("wikilist_test: " .. checks .. " checks, " .. failed .. " failed")
  os.exit(1)
end

-- ---- the logic ------------------------------------------------------------------------------------------------------
eq(WL.num(2319), "2,319", "num: thousands")
eq(WL.num(10000), "10,000", "num: ten thousand")
eq(WL.num(999), "999", "num: below a thousand")
eq(WL.num(-1234567), "-1,234,567", "num: negative")
eq(WL.num(2.5), "2.5", "num: a fraction kept")
eq(WL.money(8750), "87s 50c", "money: silver and copper")
eq(WL.money(400), "4s", "money: no zero copper")
eq(WL.money(1234567), "123g 45s 67c", "money: gold")
eq(WL.money(10000), "1g", "money: one gold")
eq(WL.money(0), "0c", "money: nothing")
eq(WL.money(nil), "", "money: no value is blank")

eq(WL.pager(1, 50, 2319), "1 to 50 of 2,319", "pager: the prototype's line")
eq(WL.pager(9974, 10000, 10000), "9,974 to 10,000 of 10,000", "pager: the end")
eq(WL.pager(1, 0, 0), "", "pager: nothing to page")

eq(WL.maxOff(10000, 27), 9973, "maxOff")
eq(WL.maxOff(10, 27), 0, "maxOff: fewer rows than room")
eq(WL.clamp(-5, 10000, 27), 0, "clamp: below 0")
eq(WL.clamp(99999, 10000, 27), 9973, "clamp: past the end")
eq(WL.clamp(12.7, 10000, 27), 12, "clamp: whole rows")
eq(WL.thumb(400, 27, 20), nil, "thumb: none when every row shows")
local ty, th = WL.thumb(400, 27, 10000, 0)
ok(ty == 0 and th == 16, "thumb: the least height at the top (" .. tostring(ty) .. ", " .. tostring(th) .. ")")
ty, th = WL.thumb(400, 27, 10000, 9973)
eq(ty + th, 400, "thumb: at the bottom at the last offset")
ty, th = WL.thumb(300, 10, 20, 5)
ok(th == 150 and ty == 75, "thumb: half the rows, half the track, half way (" .. ty .. ", " .. th .. ")")

local n, text = WL.expander(108, 15, false)
ok(n == 15 and text == "show all 108", "expander: 15 then show all 108 (" .. n .. ", " .. tostring(text) .. ")")
n, text = WL.expander(10, 15, false)
ok(n == 10 and text == nil, "expander: nothing to expand under the limit")
n, text = WL.expander(108, 15, true)
ok(n == 108 and text == "show fewer", "expander: open shows every row and offers fewer")
n, text = WL.expander(2319, 15, false, function(t) return "show all " .. WL.num(t) .. " drops" end)
eq(text, "show all 2,319 drops", "expander: the caller's words")

-- widths: fixed columns keep their width, flexible ones share the rest, the highest drop number goes first
local cols = {
  { key = "name", title = "Item", min = 120, flex = 1 },
  { key = "chance", title = "Chance", kind = "number", width = 60, drop = 1 },
  { key = "src", title = "", kind = "source", width = 18, drop = 3 },
  { key = "kind", title = "Kind", min = 80, flex = 0.5, drop = 2 },
  { key = "price", title = "Sells for", kind = "money", width = 70 },
}
local boxes, dropped = WL.fit(cols, 600)
eq(#boxes, 5, "fit: every column at 600")
eq(#dropped, 0, "fit: nothing dropped at 600")
local right = 0
for _, b in ipairs(boxes) do right = math.max(right, b.x + b.w) end
ok(right <= 600, "fit: the columns fit in 600 (" .. right .. ")")
local byKey = {}
for _, b in ipairs(boxes) do byKey[b.key] = b end
eq(byKey.chance.w, 60, "fit: a fixed column keeps its width")
ok(byKey.name.w > byKey.kind.w and byKey.name.w >= 120, "fit: the flexible name takes the larger share")
eq(byKey.chance.align, "RIGHT", "fit: a number column is right-aligned")
eq(byKey.price.align, "RIGHT", "fit: a money column is right-aligned")
ok(byKey.name.x < byKey.chance.x and byKey.chance.x < byKey.price.x, "fit: the columns in their order")
boxes, dropped = WL.fit(cols, 240)
eq(dropped[1], "src", "fit: the highest drop number goes first")
local keys = {}
for _, b in ipairs(boxes) do keys[#keys + 1] = b.key end
ok(keys[1] == "name", "fit: the name never gives way (" .. table.concat(keys, ",") .. ")")

-- cell texts by kind
eq(WL.cell(cols[2], { chance = 0.75 }), "0.75", "cell: a number")
eq(WL.cell({ key = "n", kind = "number" }, { n = 2319 }), "2,319", "cell: a number with thousands")
eq(WL.cell(cols[5], { price = 8750 }), "87s 50c", "cell: money")
eq(WL.cell({ key = "p", kind = "number", format = function(v) return v .. "%" end }, { p = 35 }), "35%", "cell: the column's format")
eq(WL.cell({ key = "x", text = function(r) return "~" .. r.x end }, { x = 3 }), "~3", "cell: the column's text function")
eq(WL.cell(cols[1], {}), "", "cell: a missing value is blank")

-- sorting: stable, nil last both ways, text without case
local rows = { { id = 1, v = 3, s = "b" }, { id = 2, v = nil, s = "A" }, { id = 3, v = 1, s = "c" }, { id = 4, v = 3, s = "a" },
  { id = 5, v = 2, s = nil } }
local function ids(t) local o = {} for i, r in ipairs(t) do o[i] = r.id end return table.concat(o, ",") end
eq(ids(WL.sorted(rows, { key = "v" }, false)), "3,5,1,4,2", "sorted: low first, ties in the given order, nil last")
eq(ids(WL.sorted(rows, { key = "v" }, true)), "1,4,5,3,2", "sorted: high first, ties kept, nil still last")
eq(ids(WL.sorted(rows, { key = "s" }, false)), "2,4,1,3,5", "sorted: text without case")
eq(ids(rows), "1,2,3,4,5", "sorted: the given rows untouched")
eq(ids(WL.sorted(rows, { key = "v", sort = function(r) return -(r.v or 0) end }, false)), "1,4,5,3,2", "sorted: the column's sort value")

-- review fixes (2026-12-12): a loss in money, false and NaN in a sort, a thumb never taller than its track
eq(WL.money(-150), "-1s 50c", "money: a loss keeps its sign")
eq(WL.money(-10000), "-1g", "money: a loss of one gold")
eq(WL.money(0 / 0), "", "money: not a number is blank")
local bools = { { id = 1, b = true }, { id = 2, b = false }, { id = 3 }, { id = 4, b = false } }
eq(ids(WL.sorted(bools, { key = "b" }, false)), "2,4,1,3", "sorted: false before true, nil last")
eq(ids(WL.sorted(bools, { key = "b", value = function(r) return r.b end }, true)), "1,2,4,3", "sorted: a value function's false is kept")
local nans = { { id = 1, v = 2 }, { id = 2, v = 0 / 0 }, { id = 3, v = 1 } }
eq(ids(WL.sorted(nans, { key = "v" }, false)), "3,1,2", "sorted: NaN sorts last, as nil")
eq(WL.cell({ key = "b" }, { b = false }), "", "cell: false is blank")
local ty2, th2 = WL.thumb(10, 1, 100, 0)
ok(th2 <= 10 and ty2 == 0, "thumb: never taller than its track (" .. tostring(ty2) .. ", " .. tostring(th2) .. ")")

-- the looks take their colours from Skin
local dark, paper = WL.palette("dark"), WL.palette("parchment")
ok(dark.text == Skin.C.text and dark.sorted == Skin.C.gold, "palette: dark from Skin.C (text, gold)")
ok(paper.text == Skin.C.ink and paper.link == Skin.C.link and paper.head == Skin.C.inkDim, "palette: parchment from Skin.C (ink, link, inkDim)")
eq(WL.palette("nonsense"), dark, "palette: an unknown look is the dark one")

-- ---- the widget with 10,000 rows ------------------------------------------------------------------------------------
local big = {}
for i = 1, 10000 do
  big[i] = { id = i, name = (i == 7 and "A very long item name that cannot fit in the column it was given at all" or ("Item " .. i)),
    level = (i * 7919) % 60 + 1, price = (i * 104729) % 1000000, zone = "Zone " .. (i % 13), icon = 134400 }
end
local clicks, cellClicks, sorts = {}, {}, {}
local parent = CreateFrame("Frame", nil, nil)
local list = WL.create(parent, {
  columns = {
    { key = "name", title = "Item", kind = "icon", icon = function(r) return r.icon end, min = 160, flex = 1 },
    { key = "level", title = "Level", kind = "number", width = 50 },
    { key = "zone", title = "Zone", kind = "link", min = 90, flex = 0.4 },
    { key = "price", title = "Sells for", kind = "money", width = 90 },
  },
  empty = "No item matches.",
  onRow = function(row, index, button) clicks[#clicks + 1] = { row = row, index = index, button = button } end,
  onCell = function(row, key, button) cellClicks[#cellClicks + 1] = { row = row, key = key } end,
  onSort = function(key, desc) sorts[#sorts + 1] = key .. (desc and " desc" or "") end,
})
list:SetRows(big)
list:Layout(600, 400)
local v = list.view
local vis = v.visible
ok(vis >= 10 and vis <= 30, "about twenty rows show in 400 (" .. tostring(vis) .. ")")
eq(#v.rows, vis, "one drawn row per visible row")
eq(v.total, 10000, "the total")
eq(v.pager, "1 to " .. vis .. " of 10,000", "the pager line")
eq(v.rows[1].index, 1, "the first row first")
eq(v.rows[1].texts.name, "Item 1", "the first row's name")
eq(v.rows[1].texts.price, WL.money(big[1].price), "the money cell")
ok(v.rows[1].icon == 134400, "the icon of the icon column is set (" .. tostring(v.rows[1].icon) .. ")")
ok(type(v.thumb) == "table" and v.thumb.y == 0, "the thumb at the top")
local framesAfterFirst = made
local pool = v.frames

-- scrolling far and sorting often makes no frame
list:ScrollTo(5000)
eq(list.view.first, 5000, "scrolled to offset 5000")
eq(list.view.rows[1].index, 5001, "row 5001 drawn first")
eq(list.view.rows[1].texts.name, "Item 5001", "its name")
list:ScrollTo(1e9)
eq(list.view.first, 10000 - vis, "past the end: the last whole page")
eq(list.view.pager, WL.num(10000 - vis + 1) .. " to 10,000 of 10,000", "the pager at the end")
eq(list.view.thumb.y + list.view.thumb.h, list.bodyH, "the thumb at the bottom")
list:ScrollTo(-3)
eq(list.view.first, 0, "before the start: the top")
-- the wheel: three rows a notch
local body = list.body
body.scripts.OnMouseWheel(body, -1)
eq(list.view.first, 3, "a wheel notch down moves three rows")
body.scripts.OnMouseWheel(body, 1)
eq(list.view.first, 0, "and back up")
-- a click on the track moves a page (no cursor in the stand-in: down)
list.track.scripts.OnClick(list.track)
eq(list.view.first, vis - 1, "a click on the track moves a page less one row")
-- a sort by a column's title
local heads = list.view.heads
local levelHead
for i, h in ipairs(heads) do if h.key == "level" then levelHead = i end end
ok(levelHead ~= nil, "the Level column has a title")
list.headPool[levelHead].b:Click()
eq(sorts[#sorts], "level", "onSort heard the sort")
eq(list.view.first, 0, "a sort goes back to the top")
eq(list.view.rows[1].texts.level, "1", "sorted by level: the lowest first")
local sortedOk = true
for i = 2, #list.view.rows do
  if tonumber(list.view.rows[i].texts.level) < tonumber(list.view.rows[i - 1].texts.level) then sortedOk = false end
end
ok(sortedOk, "the drawn rows are in level order")
local h1 = list.view.heads[levelHead]
ok(h1.sorted and h1.mark == WL.SORT_MARK.asc, "the Level title says sorted low first")
list.headPool[levelHead].b:Click()
eq(sorts[#sorts], "level desc", "a second click reverses")
eq(list.view.rows[1].texts.level, "60", "the highest first")
ok(list.view.heads[levelHead].mark == WL.SORT_MARK.desc, "the title says high first")
list:Sort("price", false)
eq(sorts[#sorts], "level desc", "a sort asked by the caller is not echoed to onSort")
local lowest = math.huge
for _, r in ipairs(big) do if r.price < lowest then lowest = r.price end end
eq(list.view.rows[1].texts.price, WL.money(lowest), "the cheapest first")
list:Sort("name", false)
list:Sort("zone", true)
list:ScrollTo(7777)
list:Layout(600, 400)
eq(made, framesAfterFirst, "10,000 rows, scrolled and sorted five times: no frame made after the first paint")
eq(list.view.frames, pool, "the list's own frame count is fixed (" .. tostring(pool) .. ")")
ok(#list.rowPool <= vis, "the row pool is no larger than the rows that show (" .. #list.rowPool .. ")")
-- a taller list makes more rows once; a shorter one hides the extra ones
list:Layout(600, 600)
local tall = list.view.visible
ok(tall > vis, "a taller list shows more rows")
local afterTall = made
list:Layout(600, 300)
list:Layout(600, 600)
list:ScrollTo(3)
eq(made, afterTall, "shrinking and growing again makes no new frame")
-- review checks: what the frames show (not only list.view), resize while at the end, fewer rows while scrolled
list:ScrollTo(1e9)
local endFirst = list.view.first
eq(list.view.rows[#list.view.rows].index, 10000, "at the end: the last row is drawn last")
list:Layout(600, 300)
eq(list.view.first, endFirst, "shorter while at the end: the top row stays put")
list:Layout(600, 600)
eq(list.view.first, endFirst, "taller again while at the end: the offset pulled back, no blank rows")
eq(#list.view.rows, list.view.visible, "taller again: every visible slot holds a row")
local fsName = list.rowPool[1].cells[1]
eq(fsName.text, list.view.rows[1].texts.name, "the first row's frame shows the text the view reports")
local fewer = {}
for i = 1, 5 do fewer[i] = big[i] end
list:SetRows(fewer)
eq(list.view.first, 0, "fewer rows while scrolled: back to the top")
eq(#list.view.rows, 5, "fewer rows: five drawn")
local hiddenOk = true
for i = 6, #list.rowPool do if list.rowPool[i].b.shown then hiddenOk = false end end
ok(hiddenOk, "fewer rows: the spare row frames are hidden")
eq(list.view.pager, "1 to 5 of 5", "fewer rows: the pager")
local early = WL.create(parent, { columns = { { key = "name", min = 50, flex = 1 } } })
early:SetRows(big)
ok(pcall(early.ScrollTo, early, 40), "a scroll before the first Layout raises nothing")
early:Layout(300, 200)
eq(early.view.first, 40, "and the offset is kept for the first paint")
list:SetRows(big)

-- cut text: the long name is cut and shown whole on hover; a short one is not
list:Sort(nil)
list:ScrollTo(0)
local r7
for _, r in ipairs(list.view.rows) do if r.index == 7 then r7 = r end end
ok(r7 and r7.cut and r7.cut.name == true, "the long name is cut")
ok(list.view.rows[1].cut.name == nil, "a short name is not cut")
local p7 = list.rowPool[7]
Skin.tipLast = nil
p7.b.scripts.OnEnter(p7.b)
local found = false
for _, l in ipairs(Skin.tipLast or {}) do if l.text == big[7].name then found = true end end
ok(found, "the tooltip shows the whole name")
Skin.tipLast = nil
list.rowPool[1].b.scripts.OnEnter(list.rowPool[1].b)
ok(Skin.tipLast == nil, "no tooltip for a row with nothing cut (and no tip of the caller's)")

-- the row click and the link cell click
list.rowPool[2].b:Click("LeftButton")
ok(#clicks == 1 and clicks[1].index == 2 and clicks[1].row == big[2], "a row click names the row and its index")
local zoneCell = list.rowPool[2].links.zone
ok(zoneCell ~= nil, "the link column has its own button in the row")
zoneCell:Click("LeftButton")
ok(#cellClicks == 1 and cellClicks[1].key == "zone" and cellClicks[1].row == big[2], "a link click names the row and the column")
eq(#clicks, 1, "a link click is not also a row click")

-- the empty state
list:SetRows({})
eq(list.view.empty, "No item matches.", "the empty line")
eq(#list.view.rows, 0, "no row drawn")
eq(list.view.pager, "", "no pager line")
eq(list.view.thumb, false, "no thumb")
list:SetRows(big)
eq(list.view.empty, false, "rows again: no empty line")

-- ---- the embedded form: 15 then "show all 108" ------------------------------------------------------------------------
local drops = {}
for i = 1, 108 do drops[i] = { id = i, name = "Drop " .. i, chance = 100 / i, price = i * 50 } end
local made0 = made
local short = WL.create(parent, {
  look = "parchment",
  columns = { { key = "name", title = "Item", kind = "link", min = 120, flex = 1 },
    { key = "chance", title = "Chance", kind = "number", width = 60, format = function(x) return string.format("%.2g%%", x) end },
    { key = "price", title = "Sells for", kind = "money", width = 70 } },
  limit = 15, maxRows = 30,
  expandText = function(t) return "show all " .. t .. " drops" end,
})
short:SetRows(drops)
local hgt = short:Layout(560)
eq(#short.view.rows, 15, "the embedded list shows 15")
eq(short.view.expander, "show all 108 drops", "then offers all 108")
eq(short.view.thumb, false, "no scroll bar while folded")
eq(hgt, short.headH + 15 * short.rowH + short.footH, "its height is the head, 15 rows and the footer line")
eq(short.view.look, "parchment", "drawn in the parchment look")
short.expandBtn:Click()
local h2 = short.view.height
eq(#short.view.rows, 30, "opened: as many rows as maxRows show")
eq(short.view.total, 108, "of 108")
eq(short.view.expander, "show fewer", "it offers fewer")
eq(short.view.pager, "1 to 30 of 108", "and says where it is")
ok(type(short.view.thumb) == "table", "the scroll bar shows when opened")
eq(h2, short.headH + 30 * short.rowH + short.footH, "opened height: the head, 30 rows and the footer")
short:Scroll(200)
eq(short.view.first, 78, "the open list scrolls to its end")
short.expandBtn:Click()
eq(#short.view.rows, 15, "folded again: 15")
eq(short.view.first, 0, "folded: back to the top")
ok(made - made0 <= 30 * 3 + 20, "the embedded list's frames stay within its pool (" .. (made - made0) .. ")")
local under = WL.create(parent, { columns = { { key = "name", min = 50, flex = 1 } }, limit = 15 })
under:SetRows({ { name = "one" }, { name = "two" } })
under:Layout(300)
eq(under.view.expander, nil, "two rows under a limit of 15: no expander")
eq(#under.view.rows, 2, "both shown")

-- ---- what reaches the frames (review 2026-12-12: not only list.view) -------------------------------------------------
-- Each check reads the stand-in frames: the text set on a row's font strings, the row frame's place, shown or hidden.
local function shownRows(l)
  local out = {}
  for i, p in ipairs(l.rowPool) do if p.b.shown then out[#out + 1] = p end end
  return out
end
local function cellText(p, ci) return p.cells[ci] and p.cells[ci].text end
local function rowY(p) local pt = p.b.points and p.b.points[1] return pt and pt[5] end
local fl = WL.create(parent, {
  columns = {
    { key = "name", title = "Item", kind = "icon", icon = function(r) return r.icon end, min = 160, flex = 1 },
    { key = "level", title = "Level", kind = "number", width = 50 },
    { key = "zone", title = "Zone", kind = "link", min = 90, flex = 0.4 },
    { key = "price", title = "Sells for", kind = "money", width = 90 },
  },
})
fl:SetRows(big)
fl:Layout(600, 400)
local fv = fl.visible
local fr = shownRows(fl)
eq(#fr, fv, "frames, first paint: one shown row frame per visible row")
local firstOk, placeOk = true, true
for i, p in ipairs(fr) do
  if cellText(p, 1) ~= big[i].name or cellText(p, 2) ~= WL.num(big[i].level) or cellText(p, 4) ~= WL.money(big[i].price) then firstOk = false end
  if rowY(p) ~= -(i - 1) * fl.rowH then placeOk = false end
end
ok(firstOk, "frames, first paint: each row's font strings hold rows 1 to " .. fv)
ok(placeOk, "frames, first paint: each row frame one row height under the last")
ok(fr[1].icons[1] and fr[1].icons[1].texture == 134400 and fr[1].icons[1].shown, "frames, first paint: the icon texture is set and shown")
ok(fr[1].links.zone and fr[1].links.zone.shown, "frames, first paint: the link cell's button shows")
eq(fl.pagerFs.text, "1 to " .. fv .. " of 10,000", "frames, first paint: the pager font string")
ok(fl.thumb.shown and fl.track.shown, "frames, first paint: the scroll bar shows")
eq(fl.headPool[1].fs.text, "Item", "frames, first paint: the first title's font string")
fl:ScrollTo(5000)
fr = shownRows(fl)
local midOk = #fr == fv
for i, p in ipairs(fr) do
  if cellText(p, 1) ~= big[5000 + i].name or cellText(p, 3) ~= big[5000 + i].zone then midOk = false end
end
ok(midOk, "frames, scrolled to the middle: the font strings hold rows 5,001 on")
eq(rowY(fr[1]), 0, "frames, scrolled: the first row frame did not move")
eq(fl.pagerFs.text, "5,001 to " .. WL.num(5000 + fv) .. " of 10,000", "frames, scrolled: the pager font string")
fl:ScrollTo(1e9)
fr = shownRows(fl)
eq(#fr, fv, "frames, at the end: every visible row frame shown")
eq(cellText(fr[#fr], 1), "Item 10000", "frames, at the end: the last frame shows the last row")
eq(cellText(fr[1], 1), "Item " .. (10000 - fv + 1), "frames, at the end: the first frame shows the last page's first row")
local thumbPt = fl.thumb.points[1]
eq(-(thumbPt and thumbPt[5] or 0) + fl.thumb.height, fl.bodyH, "frames, at the end: the thumb frame sits at the track's foot")
fl.headPool[2].b:Click()                                  -- sort by Level, low first
fr = shownRows(fl)
local lvOk = cellText(fr[1], 2) == "1"
for i = 2, #fr do if tonumber(cellText(fr[i], 2)) < tonumber(cellText(fr[i - 1], 2)) then lvOk = false end end
ok(lvOk, "frames, sorted: the level font strings read low to high from 1")
ok(fl.headPool[2].markFs.shown and fl.headPool[2].markFs.text == WL.SORT_MARK.asc, "frames, sorted: the mark's font string shows")
ok(not fl.headPool[1].markFs.shown, "frames, sorted: no mark on another title")
fl:Sort(nil)
fl:SetRows({ big[1], big[2], big[3] })
fr = shownRows(fl)
eq(#fr, 3, "frames, fewer rows: three row frames shown")
eq(cellText(fr[3], 1), "Item 3", "frames, fewer rows: the third shows row 3")
local spareHidden = true
for i = 4, #fl.rowPool do if fl.rowPool[i].b.shown then spareHidden = false end end
ok(spareHidden, "frames, fewer rows: the spare row frames hidden")
ok(not fl.thumb.shown, "frames, fewer rows: no thumb")
fl:SetRows({})
eq(#shownRows(fl), 0, "frames, no rows: every row frame hidden")
ok(fl.emptyFs.shown and fl.emptyFs.text == WL.EMPTY, "frames, no rows: the empty line's font string shows")
fl:SetRows(big)
ok(not fl.emptyFs.shown and #shownRows(fl) == fv, "frames, rows again: the empty line hidden, the rows back")
-- the embedded list, opened and folded, read from its frames
local ef = WL.create(parent, { look = "parchment", limit = 15, maxRows = 30,
  columns = { { key = "name", title = "Item", kind = "link", min = 120, flex = 1 } } })
ef:SetRows(drops)
ef:Layout(400)
eq(#shownRows(ef), 15, "frames, embedded: 15 row frames shown")
ok(ef.expandBtn.shown and ef.expandFs.text == "show all 108", "frames, embedded: the link's font string offers all 108")
ef.expandBtn:Click()
fr = shownRows(ef)
eq(#fr, 30, "frames, opened: 30 row frames shown")
eq(cellText(fr[30], 1), "Drop 30", "frames, opened: the 30th shows Drop 30")
eq(ef.expandFs.text, "show fewer", "frames, opened: the link says fewer")
ef.expandBtn:Click()
eq(#shownRows(ef), 15, "frames, folded again: 15 shown")
eq(cellText(shownRows(ef)[15], 1), "Drop 15", "frames, folded again: the 15th shows Drop 15")

-- ---- the tooltip under a still pointer (review 2026-12-12: it went stale on the wheel) --------------------------------
local hides = 0
local realHide = Skin.tipHide
Skin.tipHide = function(...) hides = hides + 1 return realHide(...) end
local function tipHas(text)
  for _, l in ipairs(Skin.tipLast or {}) do if l.text == text then return true end end
  return false
end
fl:Sort(nil)
fl:ScrollTo(3)
local slot = fl.rowPool[4]                                -- shows row 7, the cut name
eq(slot.index, 7, "tooltip: the fourth frame shows row 7 at offset 3")
Skin.tipLast = nil
slot.b.scripts.OnEnter(slot.b)
ok(tipHas(big[7].name), "tooltip: on row 7 it shows the whole name")
hides = 0
fl.body.scripts.OnMouseWheel(fl.body, -1)                 -- three rows down, the pointer still
eq(slot.index, 10, "tooltip: the same frame now shows row 10")
ok(hides >= 1, "tooltip: row 10 has nothing to say, so the old tooltip is hidden (" .. hides .. ")")
Skin.tipLast = nil
fl.body.scripts.OnMouseWheel(fl.body, 1)                  -- back: the frame shows row 7 again
ok(tipHas(big[7].name), "tooltip: wheeled back onto row 7, the whole name again")
-- the client says the pointer left: the hover is dropped, nothing is shown again
slot.b.IsMouseOver = function() return false end
Skin.tipLast, hides = nil, 0
fl:ScrollTo(0)
ok(Skin.tipLast == nil and hides >= 1 and fl.hoverP == nil, "tooltip: IsMouseOver false drops the hover and hides")
slot.b.IsMouseOver = nil
-- a client whose IsMouseOver raises: the hover is kept, the tooltip refreshed
slot.b.scripts.OnEnter(slot.b)                            -- row 4 at offset 0
slot.b.IsMouseOver = function() error("no such call here") end
Skin.tipLast = nil
fl:ScrollTo(3)
ok(tipHas(big[7].name) and fl.hoverP == slot, "tooltip: IsMouseOver raising keeps the hover (the tooltip follows)")
slot.b.IsMouseOver = nil
slot.b.scripts.OnLeave(slot.b)
ok(fl.hoverP == nil, "tooltip: OnLeave forgets the hover")
Skin.tipLast = nil
fl:ScrollTo(0)
ok(Skin.tipLast == nil, "tooltip: no tooltip comes back after the pointer left")
Skin.tipHide = realHide

-- ---- column titles get a width and are cut (review 2026-12-12) --------------------------------------------------------
local tl = WL.create(parent, {
  columns = {
    { key = "name", title = "Item", min = 100, flex = 1 },
    { key = "ilvl", title = "Item level of the thing", kind = "number", width = 40 },
    { key = "price", title = "Sells for", kind = "money", width = 90 },
  },
})
tl:SetRows(big)
tl:Layout(400, 200)
local pad = WL.SIZE.cellPad
local th2 = tl.headPool[2]
local box2 = tl.boxes[2]
ok(th2.fs.width > 0 and th2.fs.width <= box2.w - pad * 2, "titles: a long title gets at most its column's room (" .. tostring(th2.fs.width) .. ")")
ok(th2.titleCut == true, "titles: the long title is known cut")
ok(tl.headPool[1].titleCut == false, "titles: a short title is not cut")
ok(tl.headPool[1].fs.width < tl.boxes[1].w - pad * 2, "titles: a short title keeps its own width (the mark stays beside it)")
Skin.tipLast = nil
th2.b.scripts.OnEnter(th2.b)
ok(tipHas("Item level of the thing"), "titles: the cut title shows whole in the tooltip")
Skin.tipLast = nil
tl.headPool[1].b.scripts.OnEnter(tl.headPool[1].b)
ok(Skin.tipLast == nil, "titles: no tooltip for a title that fits")
tl:Sort("price", true)
local th3 = tl.headPool[3]
local markW = Skin.textWidth(th3.markFs, "small")
ok(th3.fs.width + markW + 3 <= tl.boxes[3].w - pad * 2 + 0.5, "titles: the sorted title and its mark fit the column together")
tl:Sort("ilvl", false)
ok(th2.fs.width + Skin.textWidth(th2.markFs, "small") + 3 <= box2.w - pad * 2 + 0.5, "titles: a cut sorted title leaves the mark its room")

-- ---- garbage per scroll step (review 2026-12-12: about 21 KB a step before) ------------------------------------------
-- The frames are stubbed out (every method a no-op that makes nothing), so what is counted is WikiList's own waste.
-- 22 rows, 4 columns, 1,000 steps one row at a time: onto rows never shown (a new text per cell is fair), and back
-- and forth over rows already seen (nothing should be made). Measured 2026-12-12: about 0.2 KB and 0.01 KB.
local function noop() end
local stubMeta = { __index = function() return noop end }
local function stub()
  local o = setmetatable({}, stubMeta)
  o.CreateFontString = function() return stub() end
  o.CreateTexture = function() return stub() end
  return o
end
local savedCF = _G.CreateFrame
_G.CreateFrame = function() return stub() end
local gl = WL.create(stub(), { columns = {
  { key = "name", title = "Item", kind = "icon", icon = function(r) return r.icon end, min = 160, flex = 1 },
  { key = "level", title = "Level", kind = "number", width = 50 },
  { key = "zone", title = "Zone", kind = "link", min = 90, flex = 0.4 },
  { key = "price", title = "Sells for", kind = "money", width = 90 } } })
gl:SetRows(big)
gl:Layout(600, 480)
local function perStep(span)
  for _ = 1, 50 do gl:Scroll(1) end
  gl:ScrollTo(0)
  collectgarbage("collect")
  collectgarbage("stop")
  local before = collectgarbage("count")
  local dir = 1
  for _ = 1, 1000 do
    if gl.off >= span then dir = -1 elseif gl.off <= 0 then dir = 1 end
    gl:Scroll(dir)
  end
  local kb = (collectgarbage("count") - before) / 1000
  collectgarbage("restart")
  return kb
end
local seenKB = perStep(40)
gl:SetRows(big)                                           -- a new row set: the kept texts start afresh
local newKB = perStep(5000)
_G.CreateFrame = savedCF
ok(newKB < 0.5, ("garbage: under 0.5 KB a step onto new rows (%.3f KB)"):format(newKB))
ok(seenKB < 0.05, ("garbage: under 0.05 KB a step over rows already seen (%.3f KB)"):format(seenKB))
say(("wikilist_test: garbage a scroll step %.3f KB onto new rows, %.3f KB over rows seen"):format(newKB, seenKB))

-- ---- a cell's tail (S11, the hub's quest names): the tag never cut, the name cut before it, one gap -----------------
do
  -- font strings that keep their width and measure their text at EM pixels a letter (the owner's wider face: 9.5)
  local EM = 6.5
  local realText = Skin.text
  Skin.text = function(...)
    local fs = realText(...)
    rawset(fs, "_t", "")
    rawset(fs, "SetText", function(self, t) rawset(self, "_t", tostring(t or "")) end)
    rawset(fs, "GetText", function(self) return rawget(self, "_t") end)
    rawset(fs, "SetWidth", function(self, w) rawset(self, "_w", w) end)
    rawset(fs, "GetStringWidth", function(self) return #rawget(self, "_t") * EM end)
    return fs
  end
  local parent = CreateFrame("Frame")
  local tl = WL.create(parent, { columns = {
    { key = "name", title = "Quest", min = 60, flex = 1,
      tail = function(r) return r.tag and (" (" .. r.tag .. ")") or nil end },
    { key = "n", title = "N", kind = "number", width = 40 } } })
  tl:SetRows({ { name = "Argent Dawn Commission", tag = "choice" }, { name = "Locked Away", tag = "repeatable" },
    { name = "Locked Away", tag = "once" }, { name = "Mrs. Dalson's Diary" } })
  local bad, seen, cutSeen, fitSeen, goneSeen = {}, 0, 0, 0, 0
  for _, em in ipairs({ 6.5, 9.5 }) do
    EM = em
    for _, width in ipairs({ 600, 300, 200, 150 }) do
      tl:Layout(width, 200)
      tl.gen = tl.gen + 1                    -- every row placed again with the new measure
      tl:paint()
      local box = tl.boxes[1]
      local cw = box.w - WL.SIZE.cellPad * 2
      for i = 1, 4 do
        local p = tl.rowPool[i]
        local fs, tf = p.cells[1], p.tails[1]
        local row = p.row
        local where = ("em %.1f, %d wide, row %d"):format(em, width, i)
        if row and row.tag and p.tailShown[1] == false then
          -- (SF2, 2026-12-14) the name would keep fewer than WL.SIZE.tailNameMin letters beside its tag, and no other
          -- row has its name: the tag leaves the cell, the name has the cell, the record and the tooltip say both
          goneSeen = goneSeen + 1
          local bw, tw = #rawget(fs, "_t") * EM, #(" (" .. row.tag .. ")") * EM - EM
          if row.name == "Locked Away" then bad[#bad + 1] = where .. ": a tag left a row that another row shares its name with" end
          if tf.shown then bad[#bad + 1] = where .. ": the tag that left the cell is still shown" end
          if rawget(fs, "_w") ~= cw then bad[#bad + 1] = where .. ": the name without its tag does not have the cell" end
          if math.floor(cw - WL.SIZE.tailGap - tw) >= math.min(bw, WL.SIZE.tailNameMin * EM) then bad[#bad + 1] = where .. ": the tag left though the name kept its least" end
          if not p.cut.name then bad[#bad + 1] = where .. ": a name whose tag left is not said cut (no tooltip)" end
          if p.texts.name ~= row.name .. " (" .. row.tag .. ")" then bad[#bad + 1] = where .. ": the record reads " .. tostring(p.texts.name) end
        elseif row and row.tag then
          seen = seen + 1
          local tw = #rawget(tf, "_t") * EM
          local fw = rawget(fs, "_w")
          local pt = tf.point or {}
          if rawget(tf, "_w") ~= 0 then bad[#bad + 1] = where .. ": the tag was given a width" end
          if rawget(tf, "_t"):sub(1, 1) == " " then bad[#bad + 1] = where .. ": a typed space before the tag" end
          if not (pt[1] == "LEFT" and pt[2] == fs and pt[3] == "RIGHT" and pt[4] == WL.SIZE.tailGap) then
            bad[#bad + 1] = where .. ": the tag is not anchored the gap past the name"
          end
          local bw = #rawget(fs, "_t") * EM
          if fw == 0 then
            fitSeen = fitSeen + 1
            if bw + WL.SIZE.tailGap + tw > cw + 0.5 then bad[#bad + 1] = where .. ": the name kept its width but there is no room" end
          else
            cutSeen = cutSeen + 1
            if math.abs(fw - math.max(1, math.floor(cw - WL.SIZE.tailGap - tw))) > 0.01 then bad[#bad + 1] = where .. ": the name's width is not what the tag leaves" end
            if not p.cut.name then bad[#bad + 1] = where .. ": a cut name not said cut" end
          end
          if p.texts.name ~= row.name .. " (" .. row.tag .. ")" then bad[#bad + 1] = where .. ": the record reads " .. tostring(p.texts.name) end
        elseif row and p.tails[1] and p.tailTxt[1] then
          bad[#bad + 1] = where .. ": a tag shown on a row with none"
        end
      end
    end
  end
  eq(#bad, 0, "a tail: never given a width, one anchored gap, the name cut before it (" .. table.concat(bad, "; ", 1, math.min(#bad, 3)) .. ")")
  ok(goneSeen > 0, "a tail: the widths tried hold a name too squeezed to keep its tag (" .. goneSeen .. ")")
  ok(seen > 0 and cutSeen > 0 and fitSeen > 0, ("a tail: names that fit and names cut both seen (%d fit, %d cut)"):format(fitSeen, cutSeen))
  -- ---- (SF2, 2026-12-14) a name keeps a readable least; the tag gives way first, while the rows are told apart ----
  do
    EM = 6.5
    local G, CW = WL.SIZE.tailGap, nil
    local LEAST = WL.SIZE.tailNameMin * EM                       -- twelve letters at this measure
    -- the hub's own tail: the short tag, the whole one once the From column is dropped
    local function tail(r, dropped)
      local tag = r.tag
      if type(dropped) == "table" and dropped.from and r.tagFull then tag = r.tagFull end
      return tag and (" (" .. tag .. ")") or nil
    end
    local function listOf(rows, width, extra)
      local cols = { { key = "name", title = "Quest", min = 60, flex = 1, tail = tail },
        { key = "from", title = "From", width = 400, drop = 5 } }
      if extra then cols[#cols + 1] = extra end
      local l = WL.create(parent, { columns = cols })
      l:SetRows(rows)
      l:Layout(width, 200)
      return l
    end
    local function cell(l, i)
      local p = l.rowPool[i]
      CW = l.boxes[1].w - WL.SIZE.cellPad * 2
      return p, p.cells[1], p.tails[1]
    end
    local NAME = "Argent Dawn Commission"                         -- 22 letters, 143 wide
    local FULL1, FULL2 = "choice, from Argent Officer Garush", "choice, from Argent Officer Pureheart"
    -- (a) the From column shown: the short tag, as before
    local la = listOf({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" } }, 700)
    local p, fs, tf = cell(la, 1)
    ok(la.droppedSet.from == nil and rawget(tf, "_t") == "(choice)" and p.tailShown[1] == "(choice)" and rawget(fs, "_w") == 0,
      "SF2 a: From shown: the short tag after a whole name, as before")
    -- (b) From dropped, room for the name's least beside the whole tag: the whole tag stays, the name is cut
    local wb = 12 + #("(" .. FULL1 .. ")") * EM + G + LEAST + 20
    local lb = listOf({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" } }, wb)
    p, fs, tf = cell(lb, 1)
    ok(lb.droppedSet.from == true, "SF2 b (the case): the From column is dropped at " .. wb)
    ok(rawget(tf, "_t") == "(" .. FULL1 .. ")" and rawget(fs, "_w") >= LEAST and rawget(fs, "_w") < #NAME * EM and p.cut.name,
      "SF2 b: the name keeps its least beside the whole tag: the whole tag stays, the name is cut (" .. tostring(rawget(fs, "_w")) .. " of " .. LEAST .. ")")
    -- (c) From dropped, the whole tag would leave the name under its least, no other row of that name: the SHORT tag
    local lc = listOf({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" }, { name = "Another Quest", from = "Garush" } }, 300)
    p, fs, tf = cell(lc, 1)
    local fullRoom = CW - G - #("(" .. FULL1 .. ")") * EM
    ok(lc.droppedSet.from == true and fullRoom < LEAST, "SF2 c (the case): From dropped, the whole tag leaves the name " .. fullRoom .. " (under " .. LEAST .. ")")
    eq(rawget(tf, "_t"), "(choice)", "SF2 c: the tag gives way first: its short form is drawn")
    ok(tf.shown and p.tailShown[1] == "(choice)", "SF2 c: and shown")
    eq(rawget(fs, "_w"), 0, "SF2 c: the name then fits whole (its own width)")
    ok(tf.point and tf.point[1] == "LEFT" and tf.point[2] == fs and tf.point[3] == "RIGHT" and tf.point[4] == G, "SF2 c: the short tag hangs from the name's edge, the same gap")
    ok(p.cut.name == true and p.texts.name == NAME .. " (" .. FULL1 .. ")", "SF2 c: the row is said cut and its record keeps the whole tag (the tooltip says it)")
    eq(rawget(fs, "_t"), NAME, "SF2 c: the name's own text is back after the measure of its first letters")
    -- (d) even the short tag leaves the name under its least, no other row of that name: the tag leaves the cell
    local ld = listOf({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" } }, 110)
    p, fs, tf = cell(ld, 1)
    ok(CW - G - #"(choice)" * EM < LEAST, "SF2 d (the case): the short tag too leaves the name under its least (" .. (CW - G - #"(choice)" * EM) .. ")")
    ok(p.tailShown[1] == false and not tf.shown, "SF2 d: the tag leaves the cell")
    eq(rawget(fs, "_w"), CW, "SF2 d: the name has the whole cell")
    ok(p.cut.name == true and p.texts.name == NAME .. " (" .. FULL1 .. ")", "SF2 d: said cut, the record keeps name and tag whole")
    local tipHas = false
    for _, ln in ipairs(ld:tipLines(p)) do if (type(ln) == "table" and ln.text or ln) == NAME .. " (" .. FULL1 .. ")" then tipHas = true end end
    ok(tipHas, "SF2 d: the row's tooltip says the name with its whole tag")
    -- (e) THE HARD RULE: two rows of one name whose short tags are the same and no other column shown differs: the
    -- whole tags stay (they are what tells the two apart) and the names are cut, at any width
    for _, width in ipairs({ 300, 110 }) do
      local le = listOf({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" }, { name = NAME, tag = "choice", tagFull = FULL2, from = "Pureheart" } }, width)
      local p1, f1, t1 = cell(le, 1)
      local p2, f2, t2 = cell(le, 2)
      ok(le.droppedSet.from == true and rawget(t1, "_t") == "(" .. FULL1 .. ")" and rawget(t2, "_t") == "(" .. FULL2 .. ")" and t1.shown and t2.shown,
        "SF2 e, " .. width .. " wide: two of one name, nothing else to tell them apart: each keeps its whole tag")
      ok(rawget(f1, "_w") < LEAST and rawget(f1, "_w") >= 1 and p1.cut.name, "SF2 e, " .. width .. " wide: and the name is what is cut")
    end
    -- (f) the same two rows with another column shown that differs: the short tag (at 300), no tag (at 110)
    local lvl = { key = "level", title = "Level", width = 30 }
    local rowsF = { { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush", level = 55 }, { name = NAME, tag = "choice", tagFull = FULL2, from = "Pureheart", level = 56 } }
    local lf = listOf(rowsF, 334, lvl)
    p, fs, tf = cell(lf, 1)
    ok(lf.droppedSet.from == true and lf.droppedSet.level == nil and rawget(tf, "_t") == "(choice)" and tf.shown,
      "SF2 f: two of one name told apart by another column shown (Level 55 / 56): the short tag")
    local lf2 = listOf(rowsF, 144, lvl)
    p, fs, tf = cell(lf2, 1)
    ok(lf2.droppedSet.level == nil and p.tailShown[1] == false and not tf.shown, "SF2 f: and, squeezed further, no tag in the cell (the Level column still tells them apart)")
    -- the same levels: back to the whole tags
    rowsF[2].level = 55
    local lf3 = listOf(rowsF, 334, lvl)
    p, fs, tf = cell(lf3, 1)
    eq(rawget(tf, "_t"), "(" .. FULL1 .. ")", "SF2 f: with the same level on both rows the whole tag stays")
    -- (g) two of one name whose SHORT tags differ: the short tag is enough; neither may lose it
    local rowsG = { { name = NAME, tag = "once", tagFull = "once, from Garush", from = "Garush" }, { name = NAME, tag = "repeatable", tagFull = "repeatable, from Garush", from = "Garush" } }
    local lg = listOf(rowsG, 200)
    local p1, f1, t1 = cell(lg, 1)
    local p2, f2, t2 = cell(lg, 2)
    ok(lg.droppedSet.from == true and CW - G - #"(once, from Garush)" * EM < LEAST, "SF2 g (the case): the whole tags leave the names under their least")
    ok(rawget(t1, "_t") == "(once)" and rawget(t2, "_t") == "(repeatable)", "SF2 g: short tags that differ are drawn (" .. tostring(rawget(t1, "_t")) .. ", " .. tostring(rawget(t2, "_t")) .. ")")
    local lg2 = listOf(rowsG, 110)
    p1, f1, t1 = cell(lg2, 1)
    p2, f2, t2 = cell(lg2, 2)
    ok(t1.shown and t2.shown and p1.tailShown[1] == "(once)" and p2.tailShown[1] == "(repeatable)", "SF2 g: squeezed further they keep their short tags: a tag never leaves a row another row shares its name with")
    -- (h) a new row set is judged afresh: the second row of that name arrives, and the first gets its whole tag back
    lc:SetRows({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" }, { name = NAME, tag = "choice", tagFull = FULL2, from = "Pureheart" } })
    lc:Layout(300, 200)
    p, fs, tf = cell(lc, 1)
    eq(rawget(tf, "_t"), "(" .. FULL1 .. ")", "SF2 h: a second row of the name arrives: the whole tag is back")
    lc:SetRows({ { name = NAME, tag = "choice", tagFull = FULL1, from = "Garush" }, { name = "Another Quest", from = "Garush" } })
    lc:Layout(300, 200)
    p, fs, tf = cell(lc, 1)
    eq(rawget(tf, "_t"), "(choice)", "SF2 h: and it leaves again: the short tag (the rows of one name are counted afresh for each row set)")
    -- (i) the least is letters, not bytes
    eq(WL.firstLetters("\195\137ternit\195\169 des morts", 8), "\195\137ternit\195\169", "SF2 i: the first letters keep a UTF-8 letter whole")
    eq(WL.firstLetters("short", 12), "short", "SF2 i: a text shorter than the least is itself")
  end
  Skin.text = realText
end

-- (2026-12-14) opts.markSize and opts.chipH: the hub shelf's smaller rows ask for a smaller quest mark and chain box;
-- a list that names neither draws them as before (18 and 16)
do
  local rows = { { id = 1, name = "A Quest", mark = "take", colour = "yellow", chain = "1/5" } }
  local function made(opts)
    opts.columns = {
      { key = "name", title = "Quest", kind = "icon", mark = true, min = 160, flex = 1 },
      { key = "chain", title = "Chain", kind = "chip", width = 60 },
    }
    local l = WL.create(parent, opts)
    l:SetRows(rows)
    l:Layout(400, 200)
    local p = l.rowPool[1]
    local chip = p and p.chips[2]
    return p and p.marks[1] and p.marks[1].size, chip and chip.left and chip.left.height
  end
  local m0, c0 = made({ look = "hub", rowH = 36 })
  eq(m0, WL.SIZE.markSize, "marks: a list that names no markSize draws its quest mark at WL.SIZE.markSize")
  eq(m0, 18, "marks: which is 18, as before")
  eq(c0, 16, "chips: a list that names no chipH draws its chain box 16 high, as before")
  local m1, c1 = made({ look = "hub", rowH = 22, markSize = 15, chipH = 14 })
  eq(m1, 15, "marks: opts.markSize sets the quest mark's size for that list")
  eq(c1, 14, "chips: opts.chipH sets the chain box's height for that list")
  local m2, c2 = made({ look = "hub", rowH = 36 })
  ok(m2 == 18 and c2 == 16, "marks, chips: a list made after it is not touched by another list's sizes")
end

-- nothing raised into the game, nothing written on a frame by the stand-in's traps
eq(#(client.errors or {}), 0, "no error kept")

say(("wikilist_test: %d checks, %d failed"):format(checks, failed))
os.exit(failed == 0 and 0 or 1)
