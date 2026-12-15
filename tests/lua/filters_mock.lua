-- The filter bar (Filters.lua, wave C FILTERS; notes/filters.md) on the REAL shipped data through the stand-in
-- client: the chips Query names, each chip's menu and what a click in it does to the spec, every spec run through
-- Query.run unchanged (Query.strict on, so an unknown key is an error) and compared with the same filters written
-- by hand, typed numbers coalesced into one change, the x and "Clear all", set() without a change, the summary,
-- the wrapping at a narrow width, the menus as popups through a stand-in NS.Window.popup (another builder's
-- contract, not in this copy) and without it, the lines of a menu (own box, level above the menu's, a HIGHLIGHT
-- texture), the long zone list scrolling, and nothing saved.
--   luajit tests/lua/filters_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end   -- the stand-in takes over print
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

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()
local listed = false
for _, n in ipairs(files) do if n == "Filters.lua" then listed = true end end
if not listed then files[#files + 1] = "Filters.lua" end
ok(listed, "the .toc lists Filters.lua")

rawset(_G, "KC_WIDGET_LEVELS", true)     -- the stand-in's frames answer the levels set (widgets.lua)
client.install()
_G.UISpecialFrames = {}
-- every texture remembers the layer it was made in (the stand-in's CreateTexture ignores it)
local CF = _G.CreateFrame
-- review F1: a local stand-in of the game's keyboard focus (widgets.lua has none). One edit box at a time holds it;
-- SetFocus moves it (OnEditFocusLost on the one that had it, then OnEditFocusGained), ClearFocus and Hide drop it
-- (the game drops a hidden box's focus); a key typed while no box of ours holds it goes to THE GAME (counted).
local focus = { box = nil, toGame = 0 }
local function dropFocus(eb)
  if focus.box ~= eb then return end
  focus.box = nil
  local fn = eb.scripts.OnEditFocusLost
  if fn then fn(eb) end
end
local function giveFocus(eb)
  if focus.box == eb then return end
  if focus.box then dropFocus(focus.box) end
  focus.box = eb
  local fn = eb.scripts.OnEditFocusGained
  if fn then fn(eb) end
end
local function focusParts(fr)
  fr.focusIn = 0
  fr.SetFocus = function(self) self.focusIn = self.focusIn + 1 giveFocus(self) end
  fr.ClearFocus = function(self) dropFocus(self) end
  fr.HasFocus = function(self) return focus.box == self end
  fr.SetMaxLetters = function(self, n) self.maxLetters = n end
  fr.SetNumeric = function(self, v) self.numeric = v end
  local hide = fr.Hide
  fr.Hide = function(self) dropFocus(self) return hide(self) end
end
-- the player clicks a box, and types one key
local function clickBox(eb) eb:SetFocus() end
local function key(ch)
  local eb = focus.box
  if not eb then focus.toGame = focus.toGame + 1 return end
  if eb.maxLetters and #(eb.text or "") >= eb.maxLetters then return end
  if eb.numeric and not ch:match("^%d$") then return end
  eb.text = (eb.text or "") .. ch
  local fn = eb.scripts.OnTextChanged
  if fn then fn(eb, true) end
end
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  if kind == "EditBox" then focusParts(fr) end
  local CT = fr.CreateTexture
  fr.CreateTexture = function(self, name, layer, ...)
    local t = CT(self, name, layer, ...)
    rawset(t, "layer", layer)
    return t
  end
  return fr
end
local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Filters, Query, Skin = NS.Filters, NS.Query, NS.Skin
if not ok(type(Filters) == "table" and type(Filters.create) == "function", "NS.Filters.create exists") then
  say("filters_mock: " .. checks .. " checks, " .. failed .. " failed")
  os.exit(1)
end
Query.strict = true
local env = NS.env()

local function count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function snapshot(t, depth)
  depth = depth or 0
  if type(t) ~= "table" or depth > 4 then return tostring(t) end
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. snapshot(t[k] ~= nil and t[k] or t[tonumber(k)], depth + 1) end
  return "{" .. table.concat(parts, ",") .. "}"
end
-- what the bar could save into: the settings and the characters (the collectors write readings of their own on the
-- timers the test runs)
-- (a character's "at" is the collector's clock reading: the timers the test runs move it, the bar does not)
local function savedNow()
  local d = _G.KoboldsCandleDB or {}
  local chars = {}
  for k, c in pairs(d.chars or {}) do
    local t = {}
    for f, v in pairs(c) do if f ~= "at" then t[f] = v end end
    chars[k] = t
  end
  return snapshot({ settings = d.settings, chars = chars, goals = d.goals, ui = d.ui })
end
local savedBefore = savedNow()

-- a spec's rows through Query.run, as ids in order
local function ids(spec)
  local okR, rows = pcall(Query.run, spec, env)
  if not okR then return nil, rows end
  local out = {}
  for i, r in ipairs(rows) do out[i] = r.id end
  return out
end
local function sameRun(spec, byHand, what)
  local a, ea = ids(spec)
  local b = ids({ filters = byHand })
  if not ok(a ~= nil, what .. ": Query.run takes the bar's spec (" .. tostring(ea) .. ")") then return end
  ok(b ~= nil and #a == #b, what .. ": " .. #a .. " rows, the same filters by hand " .. tostring(b and #b))
  local same = b ~= nil
  for i = 1, #a do if not b or a[i] ~= b[i] then same = false break end end
  ok(same, what .. ": the same quests in the same order")
  return #a
end

local function clickOf(b) return type(b) == "table" and b.GetScript and b:GetScript("OnClick") end
local function press(b) local fn = clickOf(b) if fn then fn(b, "LeftButton") return true end return false end

-- the stand-in popup contract (SHELL's NS.Window.popup / popupClose, RULES.md): records, then closes on demand
local popup = { calls = 0, frame = nil, onClose = nil, closes = 0 }
local function installPopup()
  NS.Window = NS.Window or {}
  NS.Window.popup = function(fr, onClose)
    if popup.frame and popup.frame ~= fr and popup.onClose then popup.onClose() end
    popup.calls, popup.frame, popup.onClose = popup.calls + 1, fr, onClose
    fr:Show()
    return true
  end
  NS.Window.popupClose = function()
    local fn = popup.onClose
    popup.closes = popup.closes + 1
    if popup.frame then popup.frame:Hide() end
    popup.frame, popup.onClose = nil, nil
    if fn then fn() end
  end
end
local function removePopup() if NS.Window then NS.Window.popup, NS.Window.popupClose = nil, nil end end
local function outsideClick() if popup.onClose then NS.Window.popupClose() end end   -- what the catcher does

-- ---------------------------------------------------------------- the default bar
installPopup()
local holder = CreateFrame("Frame", nil, UIParent)
holder:SetFrameLevel(10)
local changes = {}
local bar = Filters.create(holder, { onChange = function(spec) changes[#changes + 1] = spec end })
ok(type(bar) == "table" and type(bar.frame) == "table", "create gives a bar with a frame")
eq(bar.frame.parent, holder, "the bar's frame is a child of its holder")
local keys = bar.keys()
eq(table.concat(keys, ","), "level,labels,state,chain,zone", "the default chips")
for _, k in ipairs(keys) do
  local def = Query.filter(k)
  ok(def ~= nil, "chip " .. k .. " is a filter of Query")
  local c = bar.chip(k)
  eq(c and c.fs and c.fs.text, def and def.title, "chip " .. k .. " shows Query's own title")
end
eq(bar.summary(), "Every quest", "nothing set: the summary is Query.describe's")
eq(#changes, 0, "making the bar is no change")

-- a wide bar: one line; a narrow one wraps, every chip inside the width
local h1 = bar.Layout(1200)
eq(bar.view.lines, 1, "at 1200 the five chips fit on one line")
eq(h1, bar.view.rowH, "one line is one chip high")
local h2 = bar:Layout(150)
ok(bar.view.lines > 1 and h2 > h1, "at 150 the chips wrap (" .. tostring(bar.view.lines) .. " lines, " .. tostring(h2) .. " high)")
for _, c in ipairs(bar.view.chips) do
  ok(c.x + c.w + c.xw <= 150 or c.x == 0, "chip " .. c.key .. " inside the width or alone on its line")
end
ok(bar.frame.height == h2, "Layout sets the frame's height")
-- the client's own width is used when it answers (GetStringWidth): a chip measured 300 wide sits on a line of its own
local stateFs = bar.chip("state").fs
stateFs.GetStringWidth = function() return 300 end
local wd, how = Skin.textWidth(stateFs, "chip")
eq(how, "client", "Skin.textWidth reads GetStringWidth when it answers")
eq(wd, 300, "and gives its number")
bar.Layout(400)
local st
for _, c in ipairs(bar.view.chips) do if c.key == "state" then st = c end end
eq(st and st.w, 300 + 2 * Filters.CHIP_PAD_X, "the state chip is its measured text plus the padding")
ok(st and st.x == 0, "a chip that does not fit beside the others starts a line")
stateFs.GetStringWidth = nil
local _, how2 = Skin.textWidth(bar.chip("level").fs, "chip")
eq(how2, "estimate", "the stand-in's font strings measure nothing: the stated estimate")

-- ---------------------------------------------------------------- the level range menu
local function rowsOf() return bar.menuRows() or {} end
local function lineWith(text)
  for i = 1, Filters.MENU_ROWS do
    local r = bar.menuLine(i)
    if r and r.row and r.row.text == text and r.b.shown then return r end
  end
  return nil
end
bar.Layout(800)
ok(press(bar.chip("level").b), "the level chip has a click")
eq(bar.menuKey(), "level", "a click on the level chip opens its menu")
eq(popup.calls, 1, "the menu went through NS.Window.popup")
eq(popup.frame, bar.menuFrame(), "the menu's frame is the popup")
local rows = rowsOf()
eq(rows[1] and rows[1].kind, "box", "the range menu starts with the two number boxes")
local around = string.format("Around your level (%d to %d)", math.max(1, env.level - 3), math.min(60, env.level + 3))
eq(rows[2] and rows[2].text, around, "then the range around the character's level")
eq(rows[3] and rows[3].text, "1 to 10", "then 1 to 10")
eq(rows[#rows] and rows[#rows].text, "Any", "and Any last")
eq(rows[#rows].on, true, "Any is ticked while no level is set")
-- each line: its own box, a level above the menu's, a highlight texture in the HIGHLIGHT layer
local mlv = bar.menuFrame():GetFrameLevel()
for i = 1, math.min(#rows, Filters.MENU_ROWS) do
  local r = bar.menuLine(i)
  ok(r and r.b and r.b.kind == "Button", "menu line " .. i .. " is a button of its own")
  ok(r and type(r.b.frameLevel) == "number" and mlv and r.b.frameLevel > mlv, "menu line " .. i .. " sits a level above the menu")
  ok(r and r.hl and r.hl.layer == "HIGHLIGHT", "menu line " .. i .. " has a HIGHLIGHT texture")
end
ok(bar.box(1) and bar.box(2), "two edit boxes for the range")
ok(press(lineWith("10 to 20").b), "a preset line has a click")
eq(#changes, 1, "a preset is one change")
local sp = bar.spec()
ok(sp.filters.level and sp.filters.level.min == 10 and sp.filters.level.max == 20, "the spec's level is { min = 10, max = 20 }")
eq(bar.chip("level").fs.text, "Level 10 to 20", "the chip shows Query's words for it")
eq(bar.summary(), Query.describe(sp, env), "summary() is Query.describe's text")
sameRun(sp, { level = { 10, 20 } }, "level 10 to 20")
eq(bar.box(1).text, "10", "the preset is written in the From box")
eq(bar.box(2).text, "20", "and in the to box")
ok(lineWith("10 to 20").row.on == true, "the preset line is ticked")
ok(bar.chip("level").x.shown, "a set chip shows its x")

-- typing: one change 0.3 s after the last key, not one per key
local n0 = #changes
local b1 = bar.box(1)
local function type1(box, text) box:SetText(text); box:GetScript("OnTextChanged")(box, true) end
type1(b1, "1"); client.tick(0.1); type1(b1, "12"); client.tick(0.1)
eq(#changes, n0, "no change while the numbers are being typed")
client.tick(0.35)
eq(#changes, n0 + 1, "one change after the typing stopped")
sp = bar.spec()
ok(sp.filters.level.min == 12 and sp.filters.level.max == 20, "the typed From is in the spec (12 to 20)")
eq(b1.text, "12", "the box keeps what was typed")
type1(bar.box(2), "")
type1(b1, "")
client.tick(0.4)
eq(bar.spec().filters.level, nil, "both boxes emptied: the level is off")
eq(#changes, n0 + 2, "that is one change too")
type1(b1, "30")
b1:GetScript("OnEnterPressed")(b1)
eq(#changes, n0 + 3, "Enter takes the number at once")
client.tick(0.5)
eq(#changes, n0 + 3, "and the timer after it does not change it again")
sameRun(bar.spec(), { level = { min = 30 } }, "level 30 and up")

-- the chip again closes its menu (through the popup's close)
press(bar.chip("level").b)
eq(bar.menuKey(), nil, "the chip again closes the menu")
eq(popup.closes, 1, "through NS.Window.popupClose")

-- ---------------------------------------------------------------- a set: state (several at once)
press(bar.chip("state").b)
eq(bar.menuKey(), "state", "the state menu")
rows = rowsOf()
local vals = Query.values("state", env)
eq(#rows, #vals + 1, "Any and one line per state Query gives")
for i, v in ipairs(vals) do eq(rows[i + 1].text, v.text, "state line " .. i) end
n0 = #changes
press(lineWith(vals[1].text).b)
press(lineWith(vals[2].text).b)
eq(#changes, n0 + 2, "each tick is one change")
sp = bar.spec()
eq(#sp.filters.state, 2, "two states ticked: both in the spec")
ok(lineWith(vals[1].text).row.on and lineWith(vals[2].text).row.on, "both lines ticked")
sameRun(sp, { state = { vals[1].value, vals[2].value }, level = { min = 30 } }, "two states and level 30 up")
press(lineWith(vals[1].text).b)
eq(#bar.spec().filters.state, 1, "a ticked line again takes it off")
-- a click outside (the catcher) closes it
outsideClick()
eq(bar.menuKey(), nil, "a click outside closes the menu")

-- ---------------------------------------------------------------- labels: grouped, kinds of quest
press(bar.chip("labels").b)
rows = rowsOf()
local heads = {}
for _, r in ipairs(rows) do if r.kind == "head" then heads[#heads + 1] = r.text end end
ok(#heads >= 2, "the labels menu is grouped (" .. table.concat(heads, ", ") .. ")")
local hasObj = false
for _, h in ipairs(heads) do if h == "Objective" then hasObj = true end end
ok(hasObj, "the objective kinds under their own heading")
ok(#rows > Filters.MENU_ROWS, "a long menu: " .. #rows .. " lines, " .. Filters.MENU_ROWS .. " shown")
eq(bar.view.menu.shown, Filters.MENU_ROWS, "only the lines that fit are drawn")
press(lineWith("Dungeon").b)
sp = bar.spec()
eq(sp.filters.labels and sp.filters.labels[1], "dungeon", "Dungeon ticked: labels = { \"dungeon\" }")
sameRun(sp, { labels = { "dungeon" }, state = sp.filters.state, level = { min = 30 } }, "dungeons")
local mf = bar.menuFrame()
mf:GetScript("OnMouseWheel")(mf, -1)
ok(bar.view.menu.off > 0, "the wheel scrolls a long menu")
mf:GetScript("OnMouseWheel")(mf, -100)
eq(bar.view.menu.off, #rows - Filters.MENU_ROWS, "no further than the last line")
outsideClick()

-- ---------------------------------------------------------------- only chains: a toggle
n0 = #changes
press(bar.chip("chain").b)
eq(bar.menuKey(), nil, "the chain chip opens no menu")
eq(bar.spec().filters.chain, true, "it sets chain = true")
eq(#changes, n0 + 1, "one change")
eq(bar.chip("chain").fs.text, "In a chain", "and shows Query's words")
sameRun({ filters = { chain = true } }, { chain = true }, "in a chain")
press(bar.chip("chain").b)
eq(bar.spec().filters.chain, nil, "the toggle again: off")

-- ---------------------------------------------------------------- zone: the long list, grouped by continent
press(bar.chip("zone").b)
rows = rowsOf()
local zvals = Query.values("zone", env)
ok(#zvals > 20, "the zone list has " .. #zvals .. " zones")
local zv = 0
for _, r in ipairs(rows) do if r.kind == "value" and r.text ~= "Any" then zv = zv + 1 end end
eq(zv, #zvals, "every zone Query gives is a line")
-- the first zone line is the first value
local firstZone
for i = 1, Filters.MENU_ROWS do
  local r = bar.menuLine(i)
  if r and r.row and r.row.kind == "value" and r.row.text ~= "Any" then firstZone = r break end
end
ok(firstZone ~= nil, "a zone line is drawn")
press(firstZone.b)
sp = bar.spec()
eq(sp.filters.zone and sp.filters.zone[1], zvals[1].value, "a zone ticked: zone = { key }")
local nz = sameRun({ filters = { zone = sp.filters.zone } }, { zone = { zvals[1].value } }, "zone " .. tostring(zvals[1].text))
outsideClick()

-- three set and a narrow bar: the x of each, Clear all, the wrapping
bar.Layout(260)
local setN = 0
for _, c in ipairs(bar.view.chips) do if c.on then setN = setN + 1 end end
ok(setN >= 3, "three or more chips set (" .. setN .. ")")
ok(bar.view.lines >= 2, "at 260 they wrap onto " .. bar.view.lines .. " lines")
ok(bar.view.clear ~= nil, "Clear all shows while something is set")
-- the x of the zone chip
n0 = #changes
press(bar.chip("zone").x)
eq(bar.spec().filters.zone, nil, "the zone chip's x clears it")
eq(#changes, n0 + 1, "one change")
eq(bar.chip("zone").fs.text, "Zone", "the chip shows its title again")
ok(not bar.chip("zone").x.shown, "its x is gone")

-- set(): shows a spec, no change; spec() keeps the other fields
n0 = #changes
local given = { filters = { level = { min = 5, max = 9 }, state = { "open" }, zone = { zvals[1].value }, chain = true },
  sort = { key = "xpNow", desc = true }, columns = { "name", "level" } }
bar.set(given)
eq(#changes, n0, "set() is not a change")
sp = bar.spec()
eq(sp.sort and sp.sort.key, "xpNow", "spec() keeps the given sort")
eq(sp.columns and #sp.columns, 2, "and the columns")
ok(sp ~= given and sp.filters ~= given.filters, "spec() is a copy")
eq(bar.chip("level").fs.text, "Level 5 to 9", "the level chip shows the set range")
eq(bar.summary(), Query.describe(given, env), "the summary of the given spec")
sameRun(sp, given.filters, "the given spec")
bar:set({ filters = { level = { 7, 7 } } })
eq(bar.chip("level").fs.text, "Level 7", "set() with a colon")

-- clear(): one change, everything off
n0 = #changes
bar.clear()
eq(#changes, n0 + 1, "clear() is one change")
eq(count(bar.spec().filters), 0, "and every filter is off")
eq(bar.summary(), "Every quest", "the summary says so")
bar.clear()
eq(#changes, n0 + 1, "clearing nothing is no change")
for _, k in ipairs(keys) do ok(not bar.chip(k).x.shown, "no x on " .. k) end

-- ---------------------------------------------------------------- without the popup contract: a child of the holder
removePopup()
local holder2 = CreateFrame("Frame", nil, UIParent)
holder2:SetFrameLevel(4)
local c2 = {}
local bar2 = Filters.create(holder2, { keys = { "needs", "xpNow", "text", "ignored", "unseen", "side", "giver", "nope" },
  onChange = function(s) c2[#c2 + 1] = s end, spec = { filters = { giver = { "n:3143" } } } })
eq(#c2, 0, "opts.spec is shown, no change")
eq(table.concat(bar2.keys(), ","), "needs,xpNow,text,ignored,unseen,side,giver", "an unknown key is left out")
ok(#bar2.notes == 1 and bar2.notes[1]:find("nope"), "and noted")
bar2.Layout(700)
press(bar2.chip("side").b)
eq(bar2.menuKey(), "side", "the side menu opens without the popup contract")
eq(bar2.menuFrame().parent, holder2, "as a plain child of the bar's holder")
ok(bar2.menuFrame().frameLevel > bar2.frame:GetFrameLevel(), "a level above the bar")
local function line2(text)
  for i = 1, Filters.MENU_ROWS do
    local r = bar2.menuLine(i)
    if r and r.row and r.row.text == text and r.b.shown then return r.b end
  end
end
press(line2("Horde"))
eq(bar2.spec().filters.side and bar2.spec().filters.side[1], "H", "Horde ticked: side = { \"H\" }")
sameRun(bar2.spec(), { side = { "H" }, giver = { "n:3143" } }, "Horde quests from giver 3143")
local closeB, closeFs = bar2.closeControl()
eq(closeFs and closeFs.text, "Close", "the menu has a Close control")
press(closeB)
eq(bar2.menuKey(), nil, "Close closes it")
ok(not bar2.menuFrame().shown, "its frame hidden")
press(bar2.chip("side").b)
ok(bar2.close(), "close() closes it too")
eq(bar2.menuKey(), nil, "no menu open")
-- flags toggle
press(bar2.chip("unseen").b)
eq(bar2.spec().filters.unseen, true, "the unseen flag toggles on")
sameRun(bar2.spec(), { unseen = true, side = { "H" }, giver = { "n:3143" } }, "not yet seen")
press(bar2.chip("ignored").b)
eq(bar2.spec().filters.ignored, true, "the ignored flag toggles on")
press(bar2.chip("ignored").b)
eq(bar2.spec().filters.ignored, nil, "and off")
-- a number: xpNow, typed
press(bar2.chip("xpNow").b)
rows = bar2.menuRows()
eq(rows[1].kind, "box", "a number filter's menu is a box")
local nb = bar2.box(1)
nb:SetText("500"); nb:GetScript("OnTextChanged")(nb, true)
local before = #c2
client.tick(0.35)
eq(#c2, before + 1, "the typed XP is one change")
eq(bar2.spec().filters.xpNow, 500, "xpNow = 500")
sameRun(bar2.spec(), { xpNow = 500, unseen = true, side = { "H" }, giver = { "n:3143" } }, "500 XP or more")
-- the close control while typing: the number is taken at once
nb:SetText("600"); nb:GetScript("OnTextChanged")(nb, true)
bar2.close()
eq(bar2.spec().filters.xpNow, 600, "closing the menu takes the typed number at once")
client.tick(0.5)
-- text
press(bar2.chip("text").b)
local tb = bar2.box(1)
tb:SetText("boar"); tb:GetScript("OnTextChanged")(tb, true)
client.tick(0.35)
eq(bar2.spec().filters.text, "boar", "the text box")
bar2.close()
-- a set with no fixed values (giver): its menu lists what is set, to take it off
press(bar2.chip("giver").b)
rows = bar2.menuRows()
local note, giverLine = false, nil
for _, r in ipairs(rows) do
  if r.kind == "note" then note = true end
  if r.kind == "value" and r.value == "n:3143" then giverLine = r end
end
ok(note, "no list of givers: a note says where they are chosen")
ok(giverLine and giverLine.on, "the giver set is a ticked line")
for i = 1, Filters.MENU_ROWS do
  local r = bar2.menuLine(i)
  if r and r.row and r.row.value == "n:3143" then press(r.b) break end
end
eq(bar2.spec().filters.giver, nil, "unticked: the giver is off")
bar2.close()
-- opts.values gives a set its choices
local bar3 = Filters.create(holder2, { keys = { "giver" }, values = { giver = function() return { { value = "n:1", text = "One" } } end } })
bar3.Layout(300)
press(bar3.chip("giver").b)
local r3 = bar3.menuRows()
eq(r3[2] and r3[2].text, "One", "opts.values gives the giver menu its choices")
bar3.close()

-- ---------------------------------------------------------------- review F1: a repaint never takes the keyboard
installPopup()
do
  local fc = {}
  local fb = Filters.create(holder, { keys = { "level", "xpNow", "money", "text", "state" }, onChange = function(s) fc[#fc + 1] = s end })
  fb.Layout(800)
  press(fb.chip("level").b)
  local from, to = fb.box(1), fb.box(2)
  focus.toGame = 0
  clickBox(from)
  key("1")
  client.tick(1)
  eq(#fc, 1, "F1: the pause commits the typed From (one change)")
  ok(from:HasFocus(), "F1: after a 1 s pause the From box still has the keyboard")
  ok(from.shown, "F1: and is still shown")
  key("2")
  eq(focus.toGame, 0, "F1: no key went to the game")
  eq(from.text, "12", "F1: the box reads 12")
  client.tick(1)
  ok(fb.spec().filters.level and fb.spec().filters.level.min == 12, "F1: the spec takes 12")
  eq(from.focusIn, 1, "F1: the box was never rebuilt or refocused by us (one SetFocus: the player's)")
  -- From, then To at once: To keeps the keyboard
  from.text = "1"                 -- a backspace (the box takes two digits)
  key("3")
  clickBox(to)
  client.tick(1)
  ok(to:HasFocus(), "F1: clicking To right after typing in From: To has the keyboard after 1 s")
  ok(fb.spec().filters.level.min == 13, "the From typed before the click was taken (" .. tostring(fb.spec().filters.level.min) .. ")")
  key("4"); key("0")
  client.tick(1)
  ok(to:HasFocus() and to.text == "40", "F1: typing in To after a pause: still To's, reads 40")
  eq(focus.toGame, 0, "F1: nothing went to the game")
  -- the holder repainting the bar (set() from outside, a relayout) never takes the focus or rewrites the text
  fb.set(fb.spec())
  fb.Layout(600)
  ok(to:HasFocus() and to.text == "40", "F1: set() and Layout() from the holder leave the box being typed in alone")
  -- the player's ways out: Enter, Escape, the popup closing, the menu hidden by its owner
  to:GetScript("OnEnterPressed")(to)
  ok(not to:HasFocus(), "Enter takes the keyboard back to the game")
  clickBox(from)
  from:GetScript("OnEscapePressed")(from)
  ok(not from:HasFocus(), "Escape does too")
  clickBox(from)
  outsideClick()
  ok(focus.box == nil, "a click outside (the popup closing) does too")
  press(fb.chip("level").b)
  clickBox(fb.box(1))
  press(fb.chip("level").b)
  ok(focus.box == nil, "the chip again (the menu closing) does too")
  press(fb.chip("level").b)
  clickBox(fb.box(2))
  fb.menuFrame():Hide()
  ok(focus.box == nil, "the menu hidden by its owner (the window closing) does too")
  eq(fb.menuKey(), nil, "and the menu counts as closed")

  -- review F6: a preset clicked within 0.3 s of typing wins, and it is one change
  press(fb.chip("level").b)
  clickBox(fb.box(1))
  local n0 = #fc
  key("5")
  local pre
  for i = 1, Filters.MENU_ROWS do local r = fb.menuLine(i) if r and r.row and r.row.text == "20 to 30" then pre = r end end
  press(pre.b)
  client.tick(1)
  local lv = fb.spec().filters.level
  ok(lv and lv.min == 20 and lv.max == 30, "F6: the preset clicked right after typing wins (20 to 30)")
  eq(#fc, n0 + 1, "F6: one change, not two")
  eq(fb.box(1).text, "20", "F6: the From box shows the preset")
  -- Any likewise
  clickBox(fb.box(2))
  key("9")
  local anyL
  for i = 1, Filters.MENU_ROWS do local r = fb.menuLine(i) if r and r.row and r.row.text == "Any" then anyL = r end end
  n0 = #fc
  press(anyL.b)
  client.tick(1)
  eq(fb.spec().filters.level, nil, "F6: Any right after typing wins")
  eq(#fc, n0 + 1, "F6: one change")
  -- review F7: no change, no onChange
  n0 = #fc
  press(anyL.b)
  eq(#fc, n0, "F7: Any again (nothing set) is no change")
  press(pre.b)
  local n1 = #fc
  press(pre.b)
  eq(#fc, n1, "F7: the same preset again is no change")
  local b1x = fb.box(1)
  clickBox(b1x)
  b1x.text = "2"; b1x:GetScript("OnTextChanged")(b1x, true)    -- backspace, then the 0 again: 20 to 30 as before
  key("0")
  client.tick(1)
  eq(#fc, n1, "F7: typing back the value already set is no change")
  outsideClick()

  -- review F3: the number filters take up to 7 digits; the level boxes keep 2
  press(fb.chip("level").b)
  eq(fb.box(1).maxLetters, 2, "F3: a level box takes 2 digits")
  outsideClick()
  press(fb.chip("xpNow").b)
  local xb = fb.box(1)
  eq(xb.maxLetters, 7, "F3: the At least box of XP takes 7 digits")
  clickBox(xb)
  for ch in ("1500000"):gmatch(".") do key(ch) end
  client.tick(1)
  eq(fb.spec().filters.xpNow, 1500000, "F3: XP at least 1,500,000")
  ok(xb:HasFocus(), "and the box kept the keyboard through the commit")
  outsideClick()
  press(fb.chip("money").b)
  eq(fb.box(1).maxLetters, 7, "F3: money takes 7 digits (999g 99s 99c)")
  outsideClick()
  press(fb.chip("text").b)
  eq(fb.box(1).maxLetters, 60, "the text box keeps 60 letters")
  outsideClick()
end

-- ---------------------------------------------------------------- review F8: values given through set() / opts.values
do
  local fb = Filters.create(holder, { keys = { "rep", "labels", "chain" },
    values = { chain = { { value = "c12", text = "Chain twelve" }, { value = "c34", text = "Chain 34" } } } })
  fb.Layout(800)
  fb.set({ filters = { rep = false } })
  ok(not bar.chip or not fb.chip("rep").x.shown, "F8: rep = false shows as not set (no x)")
  eq(fb.spec().filters.rep, nil, "F8: rep = false is off")
  fb.set({ filters = { labels = { none = { "dungeon" } } } })
  press(fb.chip("labels").b)
  local rs = fb.menuRows()
  ok(rs[1].text == "Any" and rs[1].on ~= true, "F8: labels = { none = ... } does not tick Any")
  outsideClick()
  fb.set({ filters = { chain = true } })
  press(fb.chip("chain").b)
  eq(fb.menuKey(), "chain", "chain with given values: a menu")
  for i = 1, Filters.MENU_ROWS do
    local r = fb.menuLine(i)
    if r and r.row and r.row.value == "c12" then press(r.b) break end
  end
  local cv = fb.spec().filters.chain
  ok(type(cv) == "table" and #cv == 1 and cv[1] == "c12", "F8: chain = true then a chain ticked: { \"c12\" }, never { true, \"c12\" } ("
    .. snapshot(cv) .. ")")
  sameRun(fb.spec(), { chain = { "c12" } }, "F8: one chain")
  outsideClick()
end

-- ---------------------------------------------------------------- the More filters chip (keys + more)
do
  local mc = {}
  local fb = Filters.create(holder, { keys = { "level", "state" }, more = { "xpNow", "unseen", "giver" },
    onChange = function(s) mc[#mc + 1] = s end })
  fb.Layout(1200)
  eq(table.concat(fb.keys(), ","), "level,state", "more: the default chips only")
  local mb = fb.moreChip()
  ok(mb and mb.b and mb.b.shown, "more: a More filters chip")
  eq(mb.fs.text, "More filters", "more: its text")
  press(mb.b)
  eq(fb.menuKey(), "more", "more: its menu opens")
  local rs = fb.menuRows()
  eq(#rs, 3, "more: one line per extra filter")
  eq(rs[1].text, Query.filter("xpNow").title, "more: lines by Query's titles")
  for i = 1, Filters.MENU_ROWS do
    local r = fb.menuLine(i)
    if r and r.row and r.row.key == "unseen" then press(r.b) break end
  end
  eq(fb.menuKey(), nil, "more: choosing a filter closes the menu")
  eq(table.concat(fb.keys(), ","), "level,state,unseen", "more: its chip joins the bar")
  eq(#mc, 0, "more: adding a chip is no change")
  ok(fb.chip("unseen").x.shown, "more: an added chip has its x while it is unset")
  press(fb.chip("unseen").b)
  eq(fb.spec().filters.unseen, true, "more: the added chip works (unseen on)")
  eq(#mc, 1, "one change")
  fb.Layout(1200)
  eq(table.concat(fb.keys(), ","), "level,state,unseen", "more: a set chip stays")
  press(fb.chip("unseen").x)
  eq(fb.spec().filters.unseen, nil, "more: its x clears it")
  eq(table.concat(fb.keys(), ","), "level,state", "more: and takes the chip off the bar")
  -- a spec that sets a more filter shows its chip
  fb.set({ filters = { xpNow = 500 } })
  eq(table.concat(fb.keys(), ","), "level,state,xpNow", "more: a spec with xpNow set shows its chip")
  fb.set({ filters = {} })
  eq(table.concat(fb.keys(), ","), "level,state", "more: gone again when the spec drops it")
  -- clear all takes the added chips away too
  press(mb.b)
  for i = 1, Filters.MENU_ROWS do
    local r = fb.menuLine(i)
    if r and r.row and r.row.key == "xpNow" then press(r.b) break end
  end
  ok(fb.menuKey() == "xpNow", "more: a filter with a menu opens its own menu once added")
  outsideClick()
  fb.clear()
  eq(table.concat(fb.keys(), ","), "level,state", "more: clear() takes the unset added chips away")
  -- without more: exactly as before (no More chip)
  local plain = Filters.create(holder, { keys = { "level" } })
  plain.Layout(400)
  eq(plain.moreChip(), nil, "no more: no More filters chip")
end

-- ---------------------------------------------------------------- a failing onChange is caught, not lost
local caughtBefore = 0
local said = NS.saved().collect and NS.saved().collect.said
caughtBefore = said and said["(errors)"] and #said["(errors)"].lines or 0
local bar4 = Filters.create(holder2, { keys = { "chain" }, onChange = function() error("boom") end })
bar4.Layout(300)
local okP = pcall(press, bar4.chip("chain").b)
ok(okP, "a failing onChange does not break the click")
said = NS.saved().collect and NS.saved().collect.said
ok(said and said["(errors)"] and #said["(errors)"].lines > caughtBefore, "and is kept (NS.caught)")

-- ---------------------------------------------------------------- nothing saved, no game call
eq(savedNow(), savedBefore, "the bar saves nothing (settings, characters, goals, ui)")
do
  local h = io.open(dir .. "/Filters.lua", "r")
  local src = h and h:read("*a") or ""
  if h then h:close() end
  src = src:gsub("%-%-[^\n]*", "")
  ok(src ~= "", "Filters.lua read")
  ok(not src:find("C_%u"), "no C_ call in Filters.lua")
  ok(not src:find("%f[%w_]_G%f[^%w_]") and not src:find("rawget"), "no global table read in Filters.lua")
  ok(not src:find("SetFrameStrata"), "no strata set by the bar")
  ok(not src:find("UIParent"), "no frame on UIParent")
  ok(not src:find("SavedVariables") and not src:find("NS%.settings") and not src:find("NS%.saved"), "no saved setting")
end

say("filters_mock: " .. checks .. " checks, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
