-- All quests (TableView.lua, wave C TABLE; notes/tableview.md) on the shared stand-in client with the real data and a
-- stand-in of the window's shell (tests/lua/table_shell.lua: NS.Window.view / openQuest / popup, which SHELL builds):
-- registration (and /candle table without the shell), the slice a frame (never a freeze, stops when hidden), the
-- count line, the pool, sorting by a title and the saved choice through typed readers, the column picker (in the
-- view and through the popup contract), a row's click and its caught error, the filter bar (stood in) and without it,
-- marks and dim rows, same-named quests, the wheel and the scroll bar, the tooltip, the widths.
--   luajit tests/lua/table_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local makeShell = dofile(here .. "table_shell.lua")
local t = client.checker()

local files = {}
local fh = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in fh:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
fh:close()

local function boot(change)
  local S = client.defaultState()
  if change then change(S) end
  client.install(S)
  _G.UISpecialFrames = {}
  _G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32 } end end }
  -- since the wave C merge the real window offers the view host; this test checks the absent case and stands its own
  -- shell in (table_shell.lua), so TableView.lua loads after the real host is taken away (wavec_mock.lua has the
  -- real host)
  local ok, err = pcall(client.loadAround, dir, files, "TableView.lua", client.noViewHost)
  t.ok(ok, "every file loads: " .. tostring(err))
  client.login()
  return KoboldsCandleNS
end

-- ---- 1. without the shell: nothing registered, /candle table in chat, judged a slice a frame -------------------
local NS = boot()
local TV = NS.TableView
t.ok(type(TV) == "table", "NS.TableView exists")
t.eq(TV.registered, false, "without NS.Window.view nothing is registered")
t.ok(tostring(TV.why):find("no view host", 1, true) ~= nil, "the reason is kept (" .. tostring(TV.why) .. ")")
client.chat = {}
client.slash("table boar")
local before = #client.chat
t.ok(client.said("judging quests with \"boar\"") ~= nil, "/candle table says it is judging")
t.ok(not client.said(" of "), "nothing printed at once (a slice a frame)")
client.run(8)
local line = nil
for _, l in ipairs(client.chat) do if l:find("[%d,]+ of [%d,]+ quests match: Text: \"boar\"") then line = l end end
t.ok(line ~= nil, "/candle table prints the count line (" .. tostring(line) .. ")")
t.ok(#client.chat > before + 3, "and rows under it")

-- ---- 2. the shell stood in: registration ----------------------------------------------------------------------
-- a shell whose NS.Window.view is callable (no registerView): registered through it
do
  local realWin, got = NS.Window, nil
  NS.Window = setmetatable({ view = setmetatable({}, { __call = function(_, d) got = d end }), registerView = false },
    { __index = realWin })
  t.eq(TV.register(), true, "a callable NS.Window.view is a host too")
  t.ok(got == TV.def, "it was given the view's definition")
  NS.Window, TV.registered = realWin, false
end
local shell = makeShell(NS, { w = 1100, h = 660 })
t.eq(TV.register(), true, "TV.register() with the shell's NS.Window.registerView")
t.eq(TV.register(), true, "a second register is a no-op")
t.eq(shell.calls.view, 1, "registered once")
local def = shell.defs.all
t.ok(def and def.title == "All quests" and def.order == 20, "key all, title All quests, order 20")
for _, k in ipairs({ "build", "layout", "paint", "onShow", "onHide" }) do t.ok(type(def[k]) == "function", "def." .. k) end
client.slash("table")
t.eq(shell.calls.setView[1], "all", "/candle table with the shell: state:setView(\"all\")")
t.eq(shell.calls.toggle[1], true, "then the window opened (toggle(true))")

-- ---- 3. shown: a slice a frame, the count line, the pool -------------------------------------------------------
local f = shell.show("all")
local v = TV.instances[f]
t.ok(v ~= nil, "the view object behind the frame")
t.eq(f.parent, shell.body, "the view's frame is a child of the shell's body")
local Q = NS.Query
local total = #NS.DB.questIds()
t.ok(total > 5000, "the data has every quest (" .. total .. ")")
t.ok(v.job and not v.job.done, "the job is started, not done at once")
t.ok(v.view.count:find("judged ...", 1, true) ~= nil, "the count line says it is judging (" .. v.view.count .. ")")
client.run(0.05)
local judged = v.job:progress()
t.ok(judged > 0 and judged <= Q.BUDGET, "one frame judges at most one slice (" .. judged .. ")")
t.ok(v.view.count:match("^[%d,]+ found, [%d,]+ of [%d,]+ judged %.%.%.$") ~= nil, "found / judged / total (" .. v.view.count .. ")")
t.ok(#v.view.rows > 0, "rows appear as they are judged (" .. #v.view.rows .. ")")
-- hidden: the stepping stops
shell.hide("all")
local s0 = v.steps
client.run(1)
t.eq(v.steps, s0, "hidden: no step")
t.eq(v.stepping, false, "hidden: the driver's script is off")
shell.show("all")
client.run(0.5)
t.ok(v.steps > s0, "shown again: it goes on")
local steps = 0
while not v.job.done and steps < 400 do client.run(0.05) steps = steps + 1 end
t.ok(v.job.done, "judged to the end frame by frame (" .. steps .. " more frames)")
t.ok(v.job.stats.most <= Q.BUDGET, "never more than a slice in one step (" .. v.job.stats.most .. ")")
t.eq(v.stepping, false, "done: the driver stops")
-- the other faction's quests are left out at first (TV.OTHER_SIDE = false): the Side filter is the character's side
local mineN = 0
-- (the quests not in the game yet are in no result: ticket P2-055)
for _, qid in ipairs(NS.DB.questIds()) do
  local q = NS.DB.quest(qid, "H")
  if q and (q.side == nil or q.side == "H") and not NS.Model.notInGameHidden(qid, v.job.env) then mineN = mineN + 1 end
end
local want = string.format("^%s of %s quests match: Side: Horde or Both factions$", NS.Xp.num(#v.job:rows()), NS.Xp.num(total))
t.ok(v.view.count:match(want) ~= nil, "done: \"N of total quests match: Side: ...\" says what it counts (" .. v.view.count .. ")")
t.eq(#v.job:rows(), mineN, "at first: every quest of the character's side (and both) a row (V9)")
t.ok(type(v.filterSpec.side) == "table" and v.filterSpec.side[1] == "H", "the Side filter is set to Horde, both")
t.ok(#v.rowPool <= v:visibleRows() and #v.rowPool > 10, "a pool as tall as the view (" .. #v.rowPool .. " frames)")
local defaults = Q.defaultColumns()
t.eq(#v.cols, #defaults, "the default columns (" .. #v.cols .. ")")
t.eq(#v.view.heads, #defaults, "a title per column")
t.eq(#v.view.rows[1].cells, #defaults, "a cell per column")
local sumW = 0
for _, h in ipairs(v.view.heads) do sumW = sumW + h.w end
t.eq(sumW, v.inner, "the columns fill the width")
t.ok(v.view.heads[1].key == "name" and v.view.heads[1].w >= TV.NAME_MIN, "the name takes what is left (" .. v.view.heads[1].w .. ")")
t.eq(#v.view.dropped, 0, "at 1100 no column gives way")
t.eq(NS.Skin.state[v.colBtn].fs.text, "Columns", "the Columns button says nothing hidden")

-- ---- 4. sorting: by level, then a title click reverses; another title; saved ----------------------------------
local function levels()
  local out = {}
  for _, r in ipairs(v.view.rows) do out[#out + 1] = (v.job:rows()[r.index]).level or -99 end
  return out
end
local lv = levels()
local asc = true
for i = 2, #lv do if lv[i] < lv[i - 1] then asc = false end end
t.ok(asc, "default: by level, low first")
t.ok(v.view.heads[2].sorted == true and v.view.heads[2].mark == TV.SORT_MARK.asc, "the Level title carries the up mark")
local p = nil
for _, h in ipairs(v.headPool) do if h.key == "level" then p = h end end
local firstId = v.view.rows[1].id
p.b.scripts.OnClick(p.b, "LeftButton")
t.eq(v.desc, true, "a click on the sorted title reverses it")
t.ok(v.sorter ~= nil, "a sort of " .. #v.job:rows() .. " rows is sliced (V8)")
t.eq(v.view.rows[1].id, firstId, "while it sorts the rows keep the order shown")
client.run(0.05)
t.ok(TV.stats.mostMoves <= TV.SORT_BUDGET and TV.stats.mostKeys <= TV.KEY_BUDGET, "never more than a slice a frame ("
  .. TV.stats.mostKeys .. " keys, " .. TV.stats.mostMoves .. " moves)")
local sf = 0
while v.sorter and sf < 200 do client.run(0.05) sf = sf + 1 end
t.ok(v.sorter == nil and sf > 3, "the sort ends over frames (" .. sf .. ")")
local cmp = {}
for i, r in ipairs(v.job:rows()) do cmp[i] = r end
NS.Query.sortRows(cmp, { key = "level", desc = true })
local same = true
for i, r in ipairs(cmp) do if v.job:rows()[i] ~= r then same = false break end end
t.ok(same, "the sliced sort gives Query.sortRows' order")
t.eq(NS.settings().table.desc, true, "the direction is saved")
local top = v.job:rows()[1].level
t.ok(top >= 55, "level descending: the highest first (" .. tostring(top) .. ")")
t.eq(v.view.heads[2].mark, TV.SORT_MARK.desc, "the down mark")
t.eq(v.starts, 1, "a sort judges nothing again")
v:headPressed("xpNow")
t.ok(v.sortKey == "xpNow" and v.desc == false, "another title: by it, low first")
t.eq(NS.settings().table.sort, "xpNow", "the sort is saved")
v:headPressed("level"); v:headPressed("level")

-- typed readers on a corrupt saved choice
local saved = NS.settings().table
saved.columns = { "bogus", 5, "level", "level" }
saved.sort, saved.desc = 7, "yes"
local cols = TV.columns()
t.eq(table.concat(cols, ","), "name,level", "a bad column list heals (name always, unknown keys dropped)")
local k, d = TV.sort()
t.ok(k == "level" and d == false, "a bad sort reads as level, low first")
saved.columns = {}
t.eq(#TV.columns(), #defaults, "an empty list reads as the defaults")

-- ---- 5. the column picker: in the view (no popup host), then through NS.Window.popup ---------------------------
local popupFn, popupCloseFn = NS.Window.popup, NS.Window.popupClose
rawset(NS.Window, "popup", false)                     -- the proxy's own field: the host without a popup
v:pickerShow(true)
t.eq(v.view.pickerVia, "view", "without NS.Window.popup the picker is a child of the view")
t.eq(v.picker.parent, f, "its parent is the view's frame")
local lines = v.view.picker
t.eq(#lines, #Q.columns() + 2, "a line per column, Default columns, Close")
t.ok(lines[1].key == "name" and lines[1].fixed == true, "the name cannot be taken off")
local zoneAt
for i, l in ipairs(lines) do if l.key == "zone" then zoneAt = i end end
t.ok(lines[zoneAt].on == false, "Zone is off at first")
local zl = v.pickPool[zoneAt]
zl.b.scripts.OnClick(zl.b, "LeftButton")
local hasZone = false
for _, c in ipairs(v.cols) do if c == "zone" then hasZone = true end end
t.ok(hasZone and #v.view.heads == #defaults + 1, "a click on Zone shows that column")
local s = NS.settings().table.columns
t.ok(type(s) == "table" and #s == #defaults + 1, "the columns are saved (" .. #s .. ")")
t.ok(v.view.picker[zoneAt].on == true, "its line is ticked")
local closeLine = v.pickPool[#lines]
closeLine.b.scripts.OnClick(closeLine.b, "LeftButton")
t.eq(v.pickerOn, false, "Close closes it")
rawset(NS.Window, "popup", popupFn)
v:pickerShow(true)
t.eq(v.view.pickerVia, "popup", "with NS.Window.popup the picker goes through it")
t.eq(shell.calls.popup, 1, "popup called once")
t.ok(shell.popupOn and shell.popupOn.frame == v.picker, "the picker is the popup the host holds (adoptPopup makes it a child of the catcher)")
t.eq(#v.view.picker, #Q.columns() + 1, "no Close line through the popup")
shell.catcher.scripts.OnClick(shell.catcher)    -- a click outside
t.eq(v.pickerOn, false, "a click outside closes it (onClose)")
local resetLine
v:pickerShow(true)
for i, l in ipairs(v.view.picker) do if l.reset then resetLine = v.pickPool[i] end end
resetLine.b.scripts.OnClick(resetLine.b, "LeftButton")
t.eq(#v.cols, #defaults, "Default columns puts the defaults back")
v:pickerShow(false)
t.ok(shell.calls.popupClose >= 2, "closing through the host")

-- ---- 6. a row's click: the quest box beside the view; a failing click is kept ----------------------------------
local row1 = v.rowPool[2]
local id = row1.row.id
row1.b.scripts.OnClick(row1.b, "LeftButton")
t.eq(shell.calls.openQuest[#shell.calls.openQuest], id, "a click calls NS.Window.openQuest(id)")
t.eq(v.sel, id, "the row is selected")
t.ok(v.view.rows[2].sel == true, "and drawn selected")
t.ok(shell.box ~= nil and shell.panel.view.open == id, "the stand-in shell's quest box shows it")
t.ok(v.inner < 1100 - NS.Panel.SIZE.side, "the view is narrower beside the quest box (" .. v.inner .. ")")
t.ok(#v.view.dropped > 0 and #v.view.heads == #v.cols - #v.view.dropped, "beside the box columns give way ("
  .. table.concat(v.view.dropped, ", ") .. ")")
t.ok(v.view.dropped[1] == TV.DROP[1], "in TV.DROP order")
t.ok(NS.Skin.state[v.colBtn].fs.text:find("hidden", 1, true) ~= nil, "the Columns button says how many are hidden")
t.eq(#v.view.rows[1].cells, #v.view.heads, "a row has a cell per shown column")
t.ok(v.view.heads[1].w >= TV.NAME_MIN, "the name keeps its least width beside the box")
local function errorsSaved()
  local said = NS.saved().collect.said
  return said and said["(errors)"] and #said["(errors)"].lines or 0
end
local e0 = errorsSaved()
local realOpen = NS.Window.openQuest
rawset(NS.Window, "openQuest", function() error("boom") end)
local okClick = pcall(row1.b.scripts.OnClick, row1.b, "LeftButton")
t.ok(okClick, "a failing open never raises out of the click")
t.ok(errorsSaved() > e0, "it is kept (NS.caught)")
rawset(NS.Window, "openQuest", realOpen)
-- tooltip: the list's own lines, then the shown columns' tips
local tipOk = pcall(row1.b.scripts.OnEnter, row1.b)
t.ok(tipOk, "a row's hover does not raise")
local tl = TV.tipLines(row1.row, v.env, v.cols)
t.ok(type(tl) == "table" and #tl >= 3, "tooltip lines (" .. #tl .. ")")
t.eq(tl[1].text, TV.nameOf(row1.row, v.env), "the tooltip starts with the tagged name")

-- ---- 7. the wheel and the scroll bar --------------------------------------------------------------------------
v:scrollTo(0)
v.body.scripts.OnMouseWheel(v.body, -1)
t.eq(v.off, TV.WHEEL_ROWS, "a wheel notch down moves 3 rows")
v.body.scripts.OnMouseWheel(v.body, 1)
t.eq(v.off, 0, "and back")
v:scrollTo(1e9)
t.eq(v.off, v:maxOff(), "clamped at the end")
t.ok(v.view.thumb and v.view.thumb.y > 0, "the thumb moved down")
t.eq(v.view.rows[#v.view.rows].index, #v.job:rows(), "the last row is the last quest")
v:scrollTo(0)
rawset(_G, "GetCursorPosition", function() return 0, 0 end)
local okTrack = pcall(v.track.scripts.OnClick, v.track)
t.ok(okTrack and v.off > 0, "a click on the track pages (" .. v.off .. ")")
v:scrollTo(0)

-- ---- 8. marks, dim rows, same-named quests --------------------------------------------------------------------
local doneRow, openRow
for i, r in ipairs(v.job:rows()) do
  if r.state == "done" and not doneRow then doneRow = i end
  if r.state == "open" and not openRow then openRow = i end
end
t.ok(doneRow ~= nil, "a done quest is in the table (not hidden)")
v:scrollTo(doneRow - 1)
t.ok(v.view.rows[1].dim == true and v.view.rows[1].mark == "done", "a done quest's row is dim with the done mark")
v:scrollTo(openRow - 1)
t.ok(v.view.rows[1].dim == nil and v.view.rows[1].mark == "take", "a quest you can take: the take mark, not dim")
local byName, pair = {}, nil
for _, r in ipairs(v.job:rows()) do
  local other = byName[r.name]
  if other and not pair then pair = { other, r } end
  byName[r.name] = byName[r.name] or r
end
t.ok(pair ~= nil, "the data has two quests of one name")
if pair then
  local a, b = TV.nameOf(pair[1], v.env), TV.nameOf(pair[2], v.env)
  t.ok(a ~= b, "same-named quests read apart (" .. a .. " / " .. b .. ")")
  t.ok(a:find(NS.Model.taggedName(pair[1].id, v.env), 1, true) == 1, "through Model.taggedName")
end

-- ---- 9. the env moved: judged again on the next paint ----------------------------------------------------------
local st0 = v.starts
local realVersion = NS.envVersion
local bumped = 0
v:scrollTo(120)
local selId = v.job:rows()[125].id
v.sel = selId
local idsBefore = {}
for i, r in ipairs(v.view.rows) do idsBefore[i] = r.id end
NS.envVersion = function() return (realVersion() or 0) + 1000 + bumped end
def.paint(f, nil, NS.Panel.env())
t.eq(v.starts, st0 + 1, "a new env version starts the job again")
local same = #v.view.rows == #idsBefore
for i, r in ipairs(v.view.rows) do if r.id ~= idsBefore[i] then same = false end end
t.ok(same and v.off == 120, "while it judges again the rows shown, their order and the scroll place stay (V2)")
t.ok(v.view.count:find("updating", 1, true) ~= nil, "the count line says it is updating (" .. v.view.count .. ")")
client.run(0.5)
same = true
for i, r in ipairs(v.view.rows) do if r.id ~= idsBefore[i] then same = false end end
t.ok(same and not v.job.done, "half way: still the rows shown before")
def.paint(f, nil, NS.Panel.env())
t.eq(v.starts, st0 + 1, "the same version does not")
local fr = 0
while (not v.job.done or v.hold or v.sorter) and fr < 400 do client.run(0.05) fr = fr + 1 end
t.ok(v.job.done and v.hold == nil, "whole: the new rows replace them (" .. fr .. " frames)")
t.eq(v.off, 120, "the scroll place is kept")
t.eq(v.sel, selId, "and the selection, by quest id")
local selDrawn = false
for _, r in ipairs(v.view.rows) do if r.sel then selDrawn = r.id == selId end end
t.ok(selDrawn, "drawn selected")
-- hidden: nothing judged when the version moves; the next show does
shell.hide("all")
bumped = 1
local st1 = v.starts
def.paint(f, nil, NS.Panel.env())
t.eq(v.starts, st1, "hidden: a new env version judges nothing")
shell.show("all")
t.eq(v.starts, st1 + 1, "shown again: judged again")
t.ok(v.hold ~= nil, "keeping the rows shown meanwhile")
NS.envVersion = realVersion
v:finish()
t.ok(v.hold == nil, "finish swaps them")
-- V12: Back closed the quest box: the row is no longer drawn selected
local realState = NS.Window.state
rawset(NS.Window, "state", { open = false, setView = realState.setView })
v:paintRows()
t.eq(v.sel, false, "the quest box closed: no row selected (V12)")
rawset(NS.Window, "state", realState)
-- V11: the Columns button is lit while the picker is open and unlit after a click outside
v:pickerShow(true)
t.ok(NS.Skin.state[v.colBtn].on == true, "the Columns button lit while its picker is open")
shell.catcher.scripts.OnClick(shell.catcher)
t.ok(NS.Skin.state[v.colBtn].on ~= true, "a click outside: the button unlit (V11)")
-- V16: /candle table <text> uses one frame
local framesBefore = #client.frames
client.slash("table boar"); client.run(1)
client.slash("table wolf"); client.run(1)
client.slash("table bear"); client.run(1)
t.ok(#client.frames - framesBefore <= 1, "three /candle table <text>: at most one frame made (" .. (#client.frames - framesBefore) .. ") (V16)")

-- ---- 10. the widths -----------------------------------------------------------------------------------------
local all = {}
for _, c in ipairs(Q.columns()) do all[#all + 1] = c.key end
for _, w in ipairs({ 700, 1080, 1600 }) do
  for _, set in ipairs({ defaults, all }) do
    local bx = TV.widths(set, w)
    local sum, nameW = 0, 0
    for _, b in ipairs(bx) do sum = sum + b.w; if b.key == "name" then nameW = b.w end end
    t.eq(sum, w, "widths fill " .. w .. " (" .. #set .. " columns)")
    if w >= 1080 then t.ok(nameW >= TV.NAME_MIN, "the name keeps " .. TV.NAME_MIN .. " at " .. w .. " (" .. nameW .. ")") end
  end
end
local bx, gone = TV.widths(defaults, 300)
t.ok(#gone > 0 and #bx >= 1 and bx[1].key == "name", "very narrow: the name stays, others give way (" .. #gone .. ")")
bx = TV.widths(defaults, 1080)
t.ok(bx[2].key == "level" and bx[2].w == TV.WIDTH.level.fixed, "a number column keeps its fixed width")

-- ---- 11. a filter bar (FILTERS' component stood in), and the zone filter -------------------------------------
NS = boot()
TV = NS.TableView
local created
NS.Filters = { create = function(parent, o)
  created = { parent = parent, keys = o.keys, more = o.more, onChange = o.onChange, onLayout = o.onLayout, env = o.env, spec = o.spec }
  local fr = CreateFrame("Frame", nil, parent)
  return { frame = fr, Layout = function() return created.h or 40 end, spec = function() return o.spec end,
    set = function() end, summary = function() return "" end }
end }
shell = makeShell(NS, { w = 1100, h = 660 })
TV.register()
f = shell.show("all")
v = TV.instances[f]
t.ok(created ~= nil and created.parent == f, "Filters.create is given the view's frame")
t.eq(table.concat(created.keys, ","), "level,zone,state,labels,chain,side", "the bar's chips: level, zone, state, labels, chain, side")
t.ok(type(created.spec.filters.side) == "table", "the Side chip starts set to the character's side")
local withGiver = TV.filterKeys({ giver = "n:1" })
t.eq(table.concat(withGiver, ","), "level,zone,state,labels,chain,side", "a saved filter on another key adds no chip of the table's own")
local moreWant, onBar = {}, { level = true, zone = true, state = true, labels = true, chain = true, side = true }
for _, d in ipairs(NS.Query.filters()) do if not onBar[d.key] then moreWant[#moreWant + 1] = d.key end end
t.eq(table.concat(created.more or {}, ","), table.concat(moreWant, ","), "every other filter key goes behind More filters (the bar shows a set one's chip)")
t.ok(v.view.note == nil, "no note with filters loaded")
t.eq(v.headTop, 40 + TV.SIZE.countH, "the table starts under the bar's height")
t.ok(type(created.env) == "table" and type(created.onLayout) == "function", "the bar is given env and onLayout")
t.ok(type(created.spec) == "table" and type(created.spec.filters) == "table", "and the spec to start from")
created.h = 64
created.onLayout()
t.eq(v.headTop, 64 + TV.SIZE.countH, "onLayout: the table moves under the bar's new height")
created.h = 40
created.onLayout()
local s1 = v.starts
created.onChange({ filters = { zone = "m1458" } })
t.eq(v.starts, s1 + 1, "a new spec starts again")
created.onChange({ filters = { zone = "m1458" } })
t.eq(v.starts, s1 + 1, "the same spec does not")
v:finish()
t.ok(v.view.count:find(": Zone: Undercity", 1, true) ~= nil, "the count line describes the filter (" .. v.view.count .. ")")
local allHome = true
for _, r in ipairs(v.job:rows()) do if r.zoneKey ~= "m1458" then allHome = false end end
t.ok(allHome and #v.job:rows() > 0, "every row is of Undercity (" .. #v.job:rows() .. ")")
created.onChange({ filters = { zone = "m1458", level = { 200, 300 } } })
v:finish()
t.ok(v.empty.text:find("No quest matches", 1, true) ~= nil and v.empty.shown, "an empty result says so")
local sf = NS.settings().table.filters
t.ok(type(sf) == "table" and sf.zone == "m1458" and type(sf.level) == "table" and sf.level[1] == 200, "the filters are saved")
sf.bogus = 3
local firstBar = created
local v2 = TV.create(shell.body)
t.ok(v2.filterSpec.zone == "m1458" and v2.filterSpec.bogus == nil, "a new view starts from the saved filters, unknown keys dropped")
t.eq(v2.filterSpec.side, nil, "the Side chip the player cleared stays cleared")
t.eq(NS.settings().table.sideCleared, true, "remembered as cleared")
t.ok(created.spec.filters.zone == "m1458", "and hands them to the bar")
created = firstBar
-- LANG's names (NS.Names stood in): the client's names, the zone column, a sort by the folded name, one repaint a frame
local heard
NS.Names = {
  questTagged = function(id) return "N" .. id .. " quest", "N" .. id, nil end,
  quest = function(id) return "N" .. id end,
  zone = function(key) return "Zone " .. tostring(key) end,
  fold = function(s) return (s:lower()) end,
  onChange = function(fn) heard = fn end,
}
TV.namesHeard = false   -- the real Names.lua (loaded since the merge) was listened to at create: listen to the stand-in
created.onChange({ filters = { zone = "m1458" } })
v:finish()
TV.forgetNames()
t.eq(TV.listenNames(), true, "NS.Names.onChange is listened to")
t.eq(TV.listenNames(), true, "once")
v:setColumns({ "name", "level", "zone" })
v:paintRows()
t.ok(v.view.rows[1].cells[1]:find("^N%d+ quest") ~= nil, "the name is Names.questTagged's (" .. v.view.rows[1].cells[1] .. ")")
t.eq(v.view.rows[1].cells[3], "Zone m1458", "the zone column is Names.zone's")
v:setSort("name", false)
local rs, sorted = v.job:rows(), true
for i = 2, #rs do if ("N" .. rs[i].id) < ("N" .. rs[i - 1].id) then sorted = false end end
t.ok(sorted, "by name: the names shown, folded")
local r0 = TV.namesRepaints
heard("quest", 1); heard("quest", 2); heard("zone", "m1458")
client.tick(0.1)
t.eq(TV.namesRepaints, r0 + 1, "three names arrived: one repaint")
NS.Names = nil
-- without Filters: the note (Filters.lua is in the .toc since the merge: taken away, as on a partial install)
NS = boot()
NS.Filters = nil
TV = NS.TableView
shell = makeShell(NS, {})
TV.register()
f = shell.show("all")
v = TV.instances[f]
t.ok(v.view.note ~= nil and v.view.note:find("not loaded", 1, true) ~= nil, "without Filters: a note, every quest")

t.done("table_mock")
