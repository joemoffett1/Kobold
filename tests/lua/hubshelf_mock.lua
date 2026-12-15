-- The shelf under the map (the one window, slice S04, ticket M1-063, 2026-12-13; notes/hub-shelf.md): the tab strip
-- and its one list, drawn from MADE-UP models shaped exactly as notes/hub.md's 3.3.4 says (the real data is another
-- slice's). The whole addon in .toc order on the shared stand-in client; the shelf is built in a box of ours with a
-- stand-in host (the window's seams are another slice's). Checked: the slot is registered; a tab's label and count
-- are one font string; tab widths are the font strings' measured widths (GetStringWidth), and the tabs wrap to a
-- second line when they do not fit; 400 rows make no frame past the list's pool however far it scrolls or however
-- often it repaints; the list keeps its scroll place on a repaint and starts again on another zone; the picked row is
-- a real texture and survives a repaint and a scroll; what each kind of row's click does (and nothing else); a tab
-- not ready shows its wait line, an empty tab its plain sentence; the chain mark, the quest mark, xp and money cells;
-- the narrow shelf and the folded one; the list widget's new options leave a list that names none of them as it was.
-- Nothing here has been seen in game.
--   luajit tests/lua/hubshelf_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

local S = client.defaultState()
client.install(S)
_G.UISpecialFrames = {}

-- The stand-in measures a font string's text: EM units a character (the game's GetStringWidth; the stand-in's own
-- answers nothing). Every frame made is counted; every font string remembers its parent; a texture its layer.
local EM = 6.5
local made = 0
local fsOf = {}                     -- frame -> its font strings
local txOf = {}                     -- frame -> its textures
local CF = _G.CreateFrame
local function dress(fr)
  local cfs, ctx = fr.CreateFontString, fr.CreateTexture
  fr.CreateFontString = function(self, ...)
    local fs = cfs(self, ...)
    fs.GetStringWidth = function(me) return #tostring(me.text or "") * EM end
    fs.SetTextColor = function(me, r, g, b) me.rgb = { r, g, b } end      -- what Skin.ink set
    fs.SetFont = function(me, file, size) me.font = { file, size } return true end
    fsOf[self] = fsOf[self] or {}
    fsOf[self][#fsOf[self] + 1] = fs
    return fs
  end
  fr.CreateTexture = function(self, name, layer, ...)
    local tx = ctx(self, name, layer, ...)
    tx.layer = layer
    txOf[self] = txOf[self] or {}
    txOf[self][#txOf[self] + 1] = tx
    tx.SetColorTexture = function(me, r, g, b, a) me.rgb, me.alpha = { r, g, b }, a end
    return tx
  end
  return fr
end
_G.CreateFrame = function(kind, ...)
  made = made + 1
  return dress(CF(kind, ...))
end
dress(_G.UIParent)

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "the addon loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
local Hub, HS, WL = NS.Hub, NS.HubShelf, NS.WikiList
-- the tabs that draw their own body (the Items, Monsters and Professions tabs' own files) are their own tests': here
-- every tab is its table, until the "Bodies" part below registers stand-ins
NS.HubShelfBodies = {}

ok(HS.STUB == nil, "HubShelf.lua is no stub any more")
local slot = Hub.slots().shelf
ok(slot and slot.build == HS.build and slot.layout == HS.layout and slot.paint == HS.paint and slot.hide == HS.hide,
  "the slot \"shelf\" is registered with build, layout, paint and hide")

-- ---- the made-up models (notes/hub.md 3.3.4) ------------------------------------------------------------------------
local TAKE = {
  { 5000, "The Scourge Cauldrons", "yellow", { at = 1, of = 5 }, 55, "High Executor Derrington", "The Bulwark", 6200, 12000 },
  { 5001, "A Plague Upon Thee", "orange", { at = 1, of = 3 }, 55, "Mickey Levine", "The Bulwark", 6200, 11000 },
  { 5002, "Unfinished Business", "yellow", { at = 1, of = 4 }, 56, "Kirsta Deepshadow", "Chillwind Camp", 6600, 13500 },
  { 5003, "Target: Felstone Field", "orange", { at = 2, of = 5 }, 55, "High Executor Derrington", "The Bulwark", 4100, 8000 },
  { 5004, "Bone Fragments", "blue", nil, 60, "Argent Officer Garush", "The Bulwark", nil, nil },
  { 5005, "Auntie Marlene", "yellow", { at = 1, of = 6 }, 56, "Janice Felstone", "Felstone Field", 3300, 6000 },
  { 5006, "Better Late Than Never", "yellow", nil, 54, "Janice Felstone", "Felstone Field", 5100, 5000 },
}
local function takeRows()
  local rows = {}
  for i, d in ipairs(TAKE) do
    rows[i] = { id = d[1], kind = "quest", link = { kind = "quest", id = d[1] }, mark = "take", colour = d[3],
      name = d[2], chain = d[4], level = d[5], from = d[6], where = d[7], xp = d[8], money = d[9] }
  end
  return rows
end
local MOB = {}
for i = 1, 400 do
  MOB[i] = { id = 9000 + i, kind = "creature", link = { kind = "creature", id = 9000 + i }, name = "Made-up Ghoul " .. i,
    minLevel = 50 + i % 8, maxLevel = 51 + i % 8, points = i % 30 + 1, at = { zone = "m1422", points = { { 40, 50 } } } }
end
local NPC = {
  { id = 11, kind = "creature", link = { kind = "creature", id = 11 }, name = "Made-up Flight Master", minLevel = 55, side = "H" },
  { id = 12, kind = "creature", link = { kind = "creature", id = 12 }, name = "Made-up Vendor", minLevel = 50, side = "AH" },
}
local GATH = {
  { id = 21, kind = "node", link = { kind = "item", id = 21 }, name = "Made-up Herb", type = "Herb", needs = "~ 230", where = "Sorrow Hill" },
}
local PROF = {   -- notes/hub-zone-job.md's three kinds of line
  { id = 31, kind = "recipe", link = { kind = "item", id = 31 }, prof = "Tailoring", what = "Recipe sold", name = "Made-up Pattern",
    level = 250, levelText = "250", owned = nil, from = "Made-up Seller", tone = "red" },
  { id = 32, kind = "node", link = { kind = "profession", id = 182, variant = "nodes@1422" }, prof = "Herbalism",
    what = "Herb node", name = "Made-up Bloom", level = 220, levelText = "~ 220", from = "Sorrow Hill" },
  { id = 33, kind = "creature", link = { kind = "creature", id = 33 }, prof = "Mining", what = "Trainer", name = "Made-up Miner",
    from = nil },
}
local ITEM = {
  { id = 41, kind = "item", link = { kind = "item", id = 41 }, name = "Made-up Cloth", type = "Cloth", source = "drops from 3 creatures here", sell = 120 },
  { id = 42, kind = "item", link = { kind = "item", id = 42 }, name = "Made-up Stone", type = "Junk", source = "~ drops here", noSale = true },
  { id = 43, kind = "creature", vendor = true, link = { kind = "creature", id = 43 }, name = "Made-up Merchant", type = "Vendor",
    source = "sells 81 things", sell = nil },
}
local zone = "m1422"
local custom = {}                         -- tab -> a model's own fields (ready, wait, rows, empty)
local function model(state, env, tabKey)
  local D = NS.HubShelfData
  local tab = "take"
  for _, k in ipairs(D.TABS) do if k == tabKey then tab = k end end
  local rowsBy = { take = takeRows(), have = {}, mob = MOB, npc = NPC, item = ITEM, gath = GATH, prof = PROF, place = {} }
  local tabs = {}
  for i, k in ipairs(D.TABS) do
    local c = custom[k] or {}
    local ready = c.ready ~= false
    tabs[i] = { key = k, label = D.LABELS[k], n = ready and #(c.rows or rowsBy[k]) or nil, ready = ready }
  end
  local c = custom[tab] or {}
  return { zone = zone, map = tonumber(zone:match("%d+")), tab = tab, tabs = tabs, columns = D.columns(tab),
    rows = c.rows or rowsBy[tab], ready = c.ready ~= false, wait = c.wait, empty = c.empty or "Nothing here.",
    note = c.note, showing = nil }
end
NS.HubShelfData.model = model

-- ---- the stand-in host and state -----------------------------------------------------------------------------------
local calls = {}
local st = { zone = zone, open = false, sel = nil }
function st:openQuest(id) calls[#calls + 1] = "open " .. id self.sel, self.open = id, true end
function st:back() calls[#calls + 1] = "back" self.open = false end
local dirtied = 0
local box = CreateFrame("Frame", nil, UIParent)
local frame
local host = { state = st, env = function() return {} end, view = function() return "zone" end,
  dirty = function(key) if key == "shelf" and frame then dirtied = dirtied + 1 HS.paint(frame) end end }
Hub.host(host)
local gone = {}
Hub.go = function(kind, id) gone[#gone + 1] = tostring(kind) .. " " .. tostring(id) return true end
_G.NS_GAME_TOUCHED = false
NS.Game = setmetatable({}, { __index = function() _G.NS_GAME_TOUCHED = true return function() end end })

frame = HS.build(box, host)
HS.layout(frame, 788, 262)
HS.paint(frame)
local v = HS.view(frame)

-- ---- the tabs: one string each, measured widths, wrapping -------------------------------------------------------------
eq(#v.tabs, 8, "eight tabs")
eq(v.tabs[1].text, "You can take 7", "a tab reads its name, a space, its count")
eq(v.tabs[3].text, "Monsters 400", "the monsters' count")
local oneString, measured = true, true
for _, tb in ipairs(v.tabs) do
  local list = fsOf[tb.fs and tb.fs.parent] or {}
  if #list ~= 1 or list[1].text ~= tb.text then oneString = false end
  if tb.how ~= "client" or tb.w ~= math.floor(#tb.text * EM + 0.5) + 2 * HS.SIZE.padX then measured = false end
end
ok(oneString, "each tab's label and count are ONE font string on its button")
ok(measured, "each tab is its text's measured width (GetStringWidth) plus 11 a side, never an estimate")
eq(v.lines, 1, "at 788 wide and this font the eight tabs are one line")
eq(v.stripH, 28, "the strip is 28 high (the mock-up's 37 until the owner saw it, 2026-12-14)")
ok(v.tabs[1].chosen and not v.tabs[2].chosen, "\"You can take\" is the chosen tab")
eq(v.tabs[1].x, 10, "the tabs start 10 in")
eq(v.tabs[2].x, v.tabs[1].x + v.tabs[1].w, "a tab starts where the one before ends")
-- the owner's wider font (S11 review SF2): still ONE line: the gaps narrow, then the last tabs go behind "More"
EM = 9.5
HS.paint(frame)
v = HS.view(frame)
eq(v.lines, 1, "with a wider font the tabs stay on one line")
eq(v.stripH, 28, "one line of tabs: the strip is 28 high")
local inside, shownN = true, 0
for _, tb in ipairs(v.tabs) do
  if tb.shown then
    shownN = shownN + 1
    if tb.x + tb.w > 788 - HS.FOLD_W - 2 then inside = false end
  end
end
ok(inside, "no tab runs past the strip's end (the fold arrow's room)")
ok(v.pad >= HS.SIZE.padMin and v.pad <= HS.SIZE.padX, "the gaps narrowed first (" .. tostring(v.pad) .. " a side)")
ok(v.more and v.more.n == 8 - shownN and v.more.n > 0, "the tabs that do not fit are behind \"More\" ("
  .. tostring(v.more and v.more.n) .. ")")
ok(v.tabs[1].shown and v.tabs[1].chosen, "the chosen tab is on the strip")
local L = v.list
ok(L and L.frame.point and L.frame.point[5] == -28, "the list sits under the one line of tabs")
-- "More": a popup of the hidden tabs; a row pressed chooses that tab, which then shows on the strip
do
  local lastKey = v.tabs[8].key
  ok(not v.tabs[8].shown, "the last tab is behind More")
  -- the popup way of the window (NS.Window.popup), stood in: the window itself is not shown in this mock
  local W = NS.Window
  local rp, rc, rs = W.popup, W.popupClose, W.popupShown
  local cur = nil
  W.popup = function(f, onClose) cur = { f = f, on = onClose } f:Show() return true end
  W.popupClose = function(f) if cur and cur.f == f then f:Hide() local c = cur cur = nil if c.on then c.on("asked") end return true end return false end
  W.popupShown = function() return cur and cur.f or nil end
  ok(HS.pressMore(frame), "More opens its list")
  local o = nil
  local pop = HS.view(frame).moreOpen
  ok(pop, "the list is open")
  local P = nil
  -- the row of the last tab
  for _, r in ipairs((select(2, pcall(function() return HS._more(frame) end)) or {}).rows or {}) do if r.key == lastKey then P = r end end
  if ok(P ~= nil, "a row for " .. tostring(lastKey)) then
    P.b.scripts.OnClick(P.b)
    HS.paint(frame)
    v = HS.view(frame)
    ok(v.tabs[8].shown and v.tabs[8].chosen, "the tab picked under More is chosen and on the strip")
    ok(cur == nil, "and the list closed")
    HS.pressTab(frame, v.tabs[1].key)
    HS.paint(frame)
  end
  W.popup, W.popupClose, W.popupShown = rp, rc, rs
end
EM = 6.5
HS.paint(frame)
v = HS.view(frame)

-- ---- the take list: its cells ----------------------------------------------------------------------------------------
L = v.list
eq(L.headH, 20, "the head is 20 high (WikiList's opts.headH)")
eq(L.rowH, 22, "rows are 22 high (36 until the owner saw them: \"I'd like to see a lot more at a time\")")
eq(HS.SIZE.tabs .. "," .. HS.SIZE.head .. "," .. HS.SIZE.row, "28,20,22", "HubShelf.SIZE keeps the three names the window reads: tabs, head, row")
local r1 = L.view.rows[1]
eq(r1.texts.chain, "1/5", "the chain mark reads 1/5")
eq(r1.texts.mark, "", "the mark column has no text of its own")
eq(r1.icon, "take", "the mark column draws the row's mark")
eq(r1.texts.xp, "6,200 xp", "experience reads \"6,200 xp\"")
eq(r1.texts.money, "1g 20s", "money in gold and silver")
eq(L.view.rows[5].texts.chain, "", "no chain: an empty cell")
eq(L.view.rows[5].texts.xp, "", "no experience: an empty cell")
local heads = {}
for _, h in ipairs(L.view.heads) do heads[#heads + 1] = h.title end
eq(table.concat(heads, ","), ",QUEST,,,CHAIN,FROM,WHERE,REP,XP,GOLD", "the take list's head, in small capitals (M1-087: no Level column, the levels in two untitled columns after the name; M1-089: Rep)")
local rightOk = true
for _, h in ipairs(L.view.heads) do
  if (h.key == "level" or h.key == "xp" or h.key == "money") and h.align ~= "RIGHT" then rightOk = false end
end
ok(rightOk, "numbers and their heads are right-aligned")
local p1 = L.rowPool[1]
local chipShown = p1.chips and p1.chips[5] and p1.chips[5].top and p1.chips[5].top.shown
ok(chipShown, "the chain mark has its box (four textures of the row)")
ok(p1.marks[1] and p1.marks[1].frame.shown, "the quest mark is Skin's mark object")

-- ---- 400 rows: the pool -----------------------------------------------------------------------------------------------
HS.pressTab(frame, "mob")
v = HS.view(frame)
eq(v.tab, "mob", "a tab's click chooses it (Hub.setTab, then the host's dirty)")
eq(Hub.tab(), "mob", "the hub keeps the chosen tab")
L = v.list
eq(L.view.total, 400, "the monsters' list holds 400 rows")
local framesAt, madeAt = v.frames, made
local pool = #L.rowPool
ok(pool <= L.visible + (L.part or 0), "row frames: no more than the rows that show (" .. pool .. " of " .. tostring(L.visible) .. ")")
for i = 1, 40 do L:Scroll(7) end
L:ScrollTo(395)
for i = 1, 5 do HS.paint(frame) end
v = HS.view(frame)
eq(v.frames, framesAt, "scrolling to the end and five repaints make no frame (shelf and lists)")
eq(made, madeAt, "no CreateFrame at all while scrolling and repainting 400 rows")
eq(#L.rowPool, pool, "the pool did not grow")
ok(v.frames < 120, "the whole shelf with two lists made " .. v.frames .. " frames")

-- ---- the scroll place --------------------------------------------------------------------------------------------------
L:ScrollTo(200)
HS.paint(frame)
eq(L.view.first, 200, "a repaint keeps the list's scroll place (the mock-up jumps to the top)")
HS.layout(frame, 788, 300)
eq(L.view.first, 200, "a new size keeps it too")
HS.layout(frame, 788, 262)
HS.pressTab(frame, "take")
HS.pressTab(frame, "mob")
eq(HS.view(frame).list.view.first, 200, "a tab keeps its own place when you come back to it")
zone = "m1423"
st.zone = zone
HS.paint(frame)
eq(HS.view(frame).list.view.first, 0, "another zone: the list starts at the top")
zone = "m1422"
st.zone = zone
HS.paint(frame)

-- ---- the picked row ------------------------------------------------------------------------------------------------------
HS.pressTab(frame, "take")
L = HS.view(frame).list
calls = {}
HS.press(frame, L.view.rows[3] and L.rowPool[3].row)
eq(calls[1], "open 5002", "a quest row opens the quest at the side (host.state:openQuest)")
HS.paint(frame)                                -- the state's "box" news repaints the shelf in the window
local function pickedAt()
  local at = {}
  for i, r in ipairs(L.view.rows) do if r.picked then at[#at + 1] = r.index end end
  return table.concat(at, ",")
end
eq(pickedAt(), "3", "the quest open at the side is the one picked row")
local pp = L.rowPool[3]
ok(pp.pickFill and pp.pickFill.shown and pp.pickFill.layer == "BACKGROUND", "the picked row's fill is a real texture, not HIGHLIGHT")
local edges = 0
for _, tx in pairs(pp.pickEdge or {}) do if tx.shown and tx.layer == "BORDER" then edges = edges + 1 end end
eq(edges, 4, "the picked row's gold outline: four real textures")
for i = 1, 3 do HS.paint(frame) end
eq(pickedAt(), "3", "the picked row survives a repaint")
HS.layout(frame, 788, 28 + 20 + 4 * 22)          -- four rows high: the seven rows scroll
L:ScrollTo(1)
eq(pickedAt(), "3", "and a scroll: still row 3, now drawn by another pool frame")
ok(not L.rowPool[3].pickOn, "the pool frame that held it is no longer outlined")
L:ScrollTo(0)
HS.layout(frame, 788, 262)
st.open = false
HS.paint(frame)
eq(pickedAt(), "", "the quest closed: no row is picked")

-- ---- what each row's click does ----------------------------------------------------------------------------------------
HS.pressTab(frame, "mob")
L = HS.view(frame).list
st.open, calls, gone = true, {}, {}
local mobRow = L.rowPool[2].row
HS.press(frame, mobRow)
eq(calls[1], "back", "a monster row first closes the open quest (state:back)")
ok(Hub.selected() == mobRow, "then the monster is the hub's picked row (Hub.select)")
eq(#gone, 0, "a monster row leaves the hub for no page")
local found = false
for _, r in ipairs(L.view.rows) do if r.picked and r.id == mobRow.id then found = true end end
ok(found, "the picked monster's row is outlined")
HS.pressTab(frame, "npc")
gone = {}
HS.press(frame, HS.view(frame).list.rowPool[1].row)
eq(gone[1], "creature 11", "an NPC row opens its wiki page (Hub.go)")
HS.pressTab(frame, "gath")
gone = {}
Hub.select(nil)
HS.press(frame, HS.view(frame).list.rowPool[1].row)
ok(Hub.selected() and Hub.selected().id == 21 and #gone == 0, "a gathering row shows its nodes (Hub.select), no page")
HS.press(frame, HS.view(frame).list.rowPool[1].row, "name")
eq(gone[1], "item 21", "a gathering row's name opens its page")
-- the link cell's own button: its click is the name's
local lb = HS.view(frame).list.rowPool[1].links.name
gone = {}
if lb and lb.scripts.OnClick then lb.scripts.OnClick(lb, "LeftButton") end
eq(gone[1], "item 21", "the name's link button opens the page")
gone = {}
local rb = HS.view(frame).list.rowPool[1].b
-- (M1-096) a right press opens the wiki menu's call with the row's tab and the row, and nothing else
local realWM = NS.WikiMenu
local menuCalls = {}
NS.WikiMenu = { openForRow = function(tab, row) menuCalls[#menuCalls + 1] = { tab = tab, row = row } return true end }
local rRow = HS.view(frame).list.rowPool[1].row
local selBefore = Hub.selected()
rb.scripts.OnClick(rb, "RightButton")
eq(#gone, 0, "a right click opens no page")
ok(#menuCalls == 1 and menuCalls[1].tab == "gath" and menuCalls[1].row == rRow, "a right click on a row calls WikiMenu.openForRow(tab, row)")
ok(Hub.selected() == selBefore, "a right click picks nothing")
if lb and lb.scripts.OnClick then lb.scripts.OnClick(lb, "RightButton") end
ok(#menuCalls == 2 and menuCalls[2].row == rRow and #gone == 0, "a right click on the name's link: the menu, no page")
lb.scripts.OnClick(lb, "LeftButton")
ok(#menuCalls == 2 and gone[1] == "item 21", "a left click on the name still opens the page, no menu")
-- a group's line stands for its quest's row; its head for nothing
ok(HS.menuRow({ wide = "line", row = rRow }) == rRow and HS.menuRow({ wide = "head" }) == nil, "a group's line: its quest's row; a head: none")
NS.WikiMenu = realWM
gone = {}
ok(_G.NS_GAME_TOUCHED == false, "no press reached NS.Game")

-- the Bosses tab's two kinds of row (S26's merged click line; review S26 SF1): a boss WITH one monster is picked like
-- a monster (no page); a boss WITHOUT one (Ring of Law) is picked (its ring lit by Dungeon.lua) AND its own page opens
do
  local realModel = NS.HubShelfData.model
  local BOSSROWS = {
    { id = "boss:1", key = "boss:1", kind = "creature", name = "Made-up Kingpin", zone = "m291", encounter = 1, npc = 639,
      link = { kind = "creature", id = 639 }, where = "floor 2", quests = "" },
    { id = "boss:2", key = "boss:2", kind = "boss", name = "Made-up Ring", zone = "m291", encounter = 2,
      link = { kind = "dungeon", id = "m291", variant = "boss:2" }, where = "floor 1", quests = "" },
  }
  NS.HubShelfData.model = function(state, env, tabKey)
    local m = model(state, env, "mob")
    m.tab, m.rows, m.columns = "boss", BOSSROWS, NS.HubShelfData.columns("boss")
    return m
  end
  HS.paint(frame)
  local rows = HS.view(frame).list.rowPool
  st.open, calls, gone = true, {}, {}
  Hub.select(nil)
  HS.press(frame, rows[1].row)
  ok(Hub.selected() == BOSSROWS[1] and #gone == 0 and calls[1] == "back",
    "a boss with one monster: the open quest closed, picked like a monster, no page")
  st.open, calls, gone = false, {}, {}
  HS.press(frame, rows[2].row)
  ok(Hub.selected() == BOSSROWS[2], "a boss with no single monster: picked too (its ring lit)")
  eq(gone[1], "dungeon m291", "and its own page opens through its link (Hub.go)")
  Hub.select(nil)
  NS.HubShelfData.model = realModel
  HS.paint(frame)
end

-- ---- (M1-094) a folded group's rows: drawn across the row, a head's press folds, a book's line shows its spot -----------
do
  local realModel, realG, realShow, realPrint = NS.HubShelfData.model, NS.HubGroups, Hub.showOnMap, NS.print
  local open = {}
  local hereSet = nil
  NS.HubGroups = { toggle = function(l, k) open[l .. k] = not open[l .. k] end, isOpen = function(l, k) return open[l .. k] == true end,
    setHere = function(m, x, y) hereSet = { m, x, y } end, itemsOfLine = function() return { { id = 2592, name = "Wool Cloth" } } end }
  local quest = { id = 9001, kind = "quest", name = "Made-up Book", lvText = "20" }
  local g = { key = "books", list = "take", title = "Books", style = "books", n = 39, done = 7, total = 38, more = 32,
    next = { need = 10, name = "Friend of the Library" }, open = false }
  local head = { kind = "group", wide = "head", id = "group:take:books", key = "group:take:books", group = g, list = "take", name = "Books" }
  local cap = { kind = "group", wide = "caption", id = "cap:1", key = "cap:1", group = g, text = "The three nearest" }
  local line = { kind = "groupLine", wide = "line", id = "gl:9001", key = "gl:9001", group = g, list = "take", row = quest, quest = 9001,
    name = "Made-up Book", base = "Made-up Book", lvText = "20", nth = 1,
    place = { zone = "m1420", map = 1420, x = 59.4, y = 52.3, zoneName = "Tirisfal Glades" }, distText = "630 yd" }
  local ga = { key = "cloth", list = "take", title = "Cloth hand-ins", style = "table", n = 6, open = true, lines = {} }
  local lineA = { kind = "groupLine", wide = "line", id = "gl:9002", key = "gl:9002", group = ga, list = "take", row = { id = 9002, kind = "quest" },
    quest = 9002, name = "A Donation of Wool", base = "A Donation of Wool", from = "Made-up Giver", where = "The Drag", lvText = "60", xpText = "650 xp" }
  ga.lines = { lineA }
  local headA = { kind = "group", wide = "head", id = "group:take:cloth", key = "group:take:cloth", group = ga, list = "take", name = "Cloth hand-ins" }
  -- (review M4) an opened design A group with same-named lines: each line tells itself apart by its tag
  local gc = { key = "calls", list = "take", title = "Battleground calls", style = "table", n = 4, open = true, lines = {} }
  local headC = { kind = "group", wide = "head", id = "group:take:calls", key = "group:take:calls", group = gc, list = "take", name = "Battleground calls" }
  local callLines = {}
  for i, tag in ipairs({ "part 1 of 2, level 19", "part 2 of 2, level 19", "level 29", "level 39" }) do
    callLines[i] = { kind = "groupLine", wide = "line", id = "gl:95" .. i, key = "gl:95" .. i, group = gc, list = "take",
      row = { id = 9500 + i, kind = "quest" }, quest = 9500 + i, name = "Battle of Warsong Gulch (" .. tag .. ")",
      base = "Battle of Warsong Gulch", tag = tag, from = "Horde Warbringer", lvText = "19", xpText = "0 xp" }
  end
  gc.lines = callLines
  local ROWS = { head, cap, line, headA, lineA, headC, callLines[1], callLines[2], callLines[3], callLines[4] }
  local seenState = nil
  NS.HubShelfData.model = function(state, env, tabKey)
    seenState = state
    local m = realModel(state, env, "take")
    m.rows = ROWS
    return m
  end
  -- (review M4) where the character stands reaches HubGroups (env.spot through the shelf's paint)
  local envSpot = host.env
  host.env = function() return { spot = function() return 1458, 66.1, 44.2 end } end
  HS.paint(frame)
  ok(hereSet and hereSet[1] == 1458 and hereSet[2] == 66.1 and hereSet[3] == 44.2, "the character's place (env.spot) reaches HubGroups.setHere")
  host.env = envSpot
  local pool = HS.view(frame).list.rowPool
  ok(pool[1].rec and pool[1].rec.wide == true and pool[1].wideF ~= nil, "a group's head is drawn across the row (opts.wide)")
  local hv = pool[1].wideRec and pool[1].wideRec.view or {}
  eq(hv.progress, "7 of 38 handed in", "the books' head says what is handed in")
  eq(hv.right, "32 more", "and how many more at its right end")
  ok(hv.next and hv.next:find("Friend of the Library"), "and the next reward")
  ok(hv.progressAt == true, "the progress is anchored to the title's right (no width arithmetic)")
  local hav = pool[4].wideRec and pool[4].wideRec.view or {}
  ok(hav.summaryAt == true, "a design A head's summary is anchored to the title's right (" .. tostring(hav.summary) .. ")")
  local shownNames, twice = {}, 0
  for i = 7, 10 do
    local lvw = pool[i] and pool[i].wideRec and pool[i].wideRec.view or {}
    if lvw.name then
      if shownNames[lvw.name] then twice = twice + 1 end
      shownNames[lvw.name] = true
    end
  end
  eq(twice, 0, "an opened group's same-named lines each show their tag (no two read the same)")
  -- (review L3) enough books for the next reward: it says ready
  g.done = 12
  HS.paint(frame)
  local hv2 = HS.view(frame).list.rowPool[1].wideRec.view
  ok(hv2.next and hv2.next:find("ready", 1, true), "12 handed in, the reward at 10: \"ready\" (" .. tostring(hv2.next) .. ")")
  g.done = 7
  HS.paint(frame)
  local lv = pool[3].wideRec and pool[3].wideRec.view or {}
  eq(lv.where, "Tirisfal Glades 59.4, 52.3", "a book's line says its zone and spot")
  eq(lv.dist, "630 yd", "and its yards")
  -- the line's cells are hidden while it is drawn wide; a plain row after it draws its cells again
  local cellShown = false
  for _, c in pairs(pool[3].cells or {}) do if c.shown then cellShown = true end end
  ok(not cellShown, "a wide row hides the table's own cells")
  HS.press(frame, head)
  ok(open.takebooks == true, "a press on the head opens the group")
  HS.press(frame, head)
  ok(open.takebooks == false, "a second press folds it")
  local shown, printed = nil, nil
  local home = st.zone
  Hub.showOnMap = function(t) shown = t st.zone = t.zone return true end
  Hub.select(nil)
  calls, gone = {}, {}
  HS.press(frame, line)
  ok(shown and shown.zone == "m1420" and shown.x == 59.4 and shown.y == 52.3, "a book's line moves the map to its zone and spot")
  ok(Hub.selected() and Hub.selected().id == "book:9001" and Hub.selected().at.zone == "m1420", "and picks its spot (drawn by HubPicks)")
  -- (review H2) the shelf stays on the books' zone while the map shows the book's; "Back to <zone>" takes it back
  HS.paint(frame)
  eq(seenState and seenState.zone, home, "after a book's show the shelf still reads the books' zone")
  local bk = HS.view(frame).back
  ok(bk and bk.zone == home and bk.text:find("^Back to "), "a \"Back to\" chip in the chips band (" .. tostring(bk and bk.text) .. ")")
  local bf = HS.view(frame).find
  ok(bk and bf and bf.shown and bk.x + bk.w <= bf.x, "left of the tab's search box")
  local chips2 = HS.view(frame).chips or {}
  ok(bk and (#chips2 == 0 or chips2[#chips2].x + chips2[#chips2].w <= bk.x), "and right of the status chips")
  HS.press(frame, line)
  eq(shown and shown.zone, "m1420", "a second book: the map moves again")
  HS.paint(frame)
  eq(seenState and seenState.zone, home, "and the shelf still on the books' zone")
  shown = nil
  ok(HS.back(frame), "Back pressed")
  eq(shown and shown.zone, home, "Back moves the map to the books' zone")
  HS.paint(frame)
  ok(HS.view(frame).back == nil, "the Back chip goes")
  -- another zone by any other way ends the keep
  HS.press(frame, line)
  st.zone = "m1497"
  HS.paint(frame)
  eq(seenState and seenState.zone, "m1497", "the player going elsewhere: the shelf follows the map again")
  ok(HS.view(frame).back == nil, "and no Back chip")
  st.zone = home
  Hub.showOnMap = function() return false, "Made-up refusal." end
  NS.print = function(s) printed = s end
  Hub.select(nil)
  HS.press(frame, line)
  ok(printed == "Made-up refusal." and Hub.selected() == nil, "a refusal is said in chat and nothing is picked")
  st.sel, st.open = nil, false
  HS.press(frame, lineA)
  eq(st.sel, 9002, "any other group's line opens its quest at the side")
  HS.press(frame, cap)
  ok(Hub.selected() == nil, "a caption does nothing")
  -- bag counts only when the game answers a number
  local tipA = HS.groupTip(lineA)
  ok(type(tipA) == "table", "a group line has a tooltip")
  ok(HS.bagCount({ env = { itemCount = function() return nil end } }, 2592) == nil, "no bag count when the game gives none")
  ok(HS.bagCount({ env = { itemCount = function() error("refused") end } }, 2592) == nil, "no bag count when the call fails")
  eq(HS.bagCount({ env = { itemCount = function() return 48 end } }, 2592), 48, "the bag count when the game answers")
  ok(HS.bagCount({ env = { itemCount = function() return "48" end } }, 2592) == nil, "no bag count from an answer that is no number")
  -- leaving: a plain row draws its own cells again in the same pooled button
  NS.HubShelfData.model = realModel
  HS.paint(frame)
  local p1 = HS.view(frame).list.rowPool[1]
  ok(p1.rec and not p1.rec.wide and not (p1.wideF and p1.wideF.shown), "a plain row after a wide one: the wide frame hidden")
  NS.HubGroups, Hub.showOnMap, NS.print = realG, realShow, realPrint
  Hub.select(nil)
  HS.paint(frame)
  -- (review M3) the player opening a group: the map's marks are built again on the next frame (their hover follows)
  local ma0 = HS.log.marksAgain or 0
  realG.setOpen("take", "books", true)
  HS.paint(frame)
  client.run(0.06, 0.02)
  ok((HS.log.marksAgain or 0) > ma0, "a group opened: the window's marks are built again (" .. tostring(HS.log.marksAgain) .. ")")
  local ma1 = HS.log.marksAgain
  HS.paint(frame)
  client.run(0.06, 0.02)
  eq(HS.log.marksAgain, ma1, "a repaint with nothing changed builds no marks")
  realG.setOpen("take", "books", false)
  HS.paint(frame)
end

-- ---- waiting and empty -----------------------------------------------------------------------------------------------------
custom.item = { ready = false, wait = "Reading this zone's items..." }
HS.pressTab(frame, "item")
v = HS.view(frame)
eq(v.message, "Reading this zone's items...", "a tab not ready shows its wait line")
eq(v.list.view.empty, "Reading this zone's items...", "the wait line is the list's one line, under its head")
eq(v.tabs[5].text, "Items", "a tab still counting shows no number")
custom.item = nil
custom.place = { rows = {}, empty = "No place of this zone is in our data." }
HS.pressTab(frame, "place")
v = HS.view(frame)
eq(v.message, "No place of this zone is in our data.", "an empty tab shows its plain sentence")
ok(v.list.head.shown ~= false and v.list.headH == 20, "an empty tab keeps its head (never a blank box)")
eq(v.tabs[8].text, "Places 0", "an empty tab's count is 0")
custom.place = nil
-- the waiting work: HubShelfData.step is called a slice a frame while a tab is not ready, then a repaint
local steps, left = 0, 3
NS.HubShelfData.step = function() steps = steps + 1 left = left - 1 return left > 0 end
NS.HubShelfData.waiting = function() return left > 0 and { zone = zone, key = "creatures" } or nil end
custom.mob = { ready = false, wait = "Reading this zone's creatures..." }
HS.paint(frame)
local before = dirtied
for i = 1, 10 do frame.scripts.OnUpdate(frame, 0.01) end
ok(steps >= 3, "one step a frame until the data says it is done")
ok(dirtied > before, "the shelf is repainted when the reading is done (host.dirty)")
local stepsThen = steps
for i = 1, 10 do frame.scripts.OnUpdate(frame, 0.01) end
eq(steps, stepsThen, "the reading done and nothing new: no more steps, no repaint loop")
custom.mob = nil
-- (review MF2) a repaint when a tab's count arrives (what the data works on next changes), never one a slice
do
  local plan = { "creatures", "creatures", "creatures", "gath", "place", "job", "job", "job", "job" }
  local at = 0
  NS.HubShelfData.step = function() at = at + 1 return at <= #plan end
  NS.HubShelfData.waiting = function() local k = plan[at + 1] return k and { zone = zone, key = k } or nil end
  custom.npc = { ready = false, wait = "Reading..." }
  HS.pressTab(frame, "npc")
  custom.npc = nil
  local r0 = HS.view(frame).repaints
  for i = 1, 30 do frame.scripts.OnUpdate(frame, 0.016) end
  local got = HS.view(frame).repaints - r0
  eq(got, 4, "nine slices of four pieces of work: four repaints (three arrivals and the end), not one a slice")
  eq(at, #plan, "every slice was stepped, and none after the data says nothing is left")
  -- hide() stops the work: no step after it
  at = 0
  custom.npc = { ready = false, wait = "Reading..." }
  HS.paint(frame)
  custom.npc = nil
  frame.scripts.OnUpdate(frame, 0.016)
  local stepped = at
  HS.hide(frame)
  for i = 1, 5 do frame.scripts.OnUpdate(frame, 0.016) end
  eq(at, stepped, "hide(): the waiting work stops (no step after it)")
  NS.HubShelfData.waiting = function() return nil end
  NS.HubShelfData.step = function() return false, false end
end

-- ---- narrow and folded ---------------------------------------------------------------------------------------------------
HS.pressTab(frame, "take")
HS.layout(frame, 530, 262)
v = HS.view(frame)
ok(v.lines == 1 and v.more and v.more.n > 0, "530 wide: one line of tabs, the rest behind More (" .. v.lines .. " lines)")
local within = true
for _, h in ipairs(v.list.view.heads) do if h.x + h.w > 530 then within = false end end
ok(within, "530 wide: every column inside the shelf (the table does not scroll sideways)")
HS.layout(frame, 788, 28)
v = HS.view(frame)
ok(v.listShown == false and not v.list.frame.shown, "28 high: the tab strip alone")
HS.layout(frame, 788, 262)
ok(HS.setShut(true) and HS.shut() and HS.view(frame).listShown == false, "folded: the tab strip alone")
HS.setShut(false)
ok(HS.view(frame).listShown == true, "unfolded: the list again")

-- ---- the look: colours, faces, hover (review MF1, the surviving mutants) ------------------------------------------------
do
  local C = NS.Skin.C
  local function same(rgb, c) return type(rgb) == "table" and c and rgb[1] == c[1] and rgb[2] == c[2] and rgb[3] == c[3] end
  Hub.select(nil)                               -- nothing shown: no "Showing" band above the table
  HS.pressTab(frame, "take")
  v = HS.view(frame)
  L = v.list
  -- the tabs: the chosen one gold with its gold line, the others dim with none; the face at 14
  ok(same(v.tabs[1].fs.rgb, C.hubGold), "the chosen tab's text is gold")
  ok(same(v.tabs[2].fs.rgb, C.hubDim), "another tab's text is dim")
  ok(v.tabs[1].lineTex.shown == true and v.tabs[2].lineTex.shown == false, "only the chosen tab has its line")
  ok(same(v.tabs[1].lineTex.rgb, C.hubGold) and v.tabs[1].lineTex.height == 2, "the chosen tab's line is gold, 2 high")
  eq(v.tabs[1].fs.font and v.tabs[1].fs.font[2], 13, "the tab face is 13 (14 in the mock-up)")
  -- the cells
  local p = L.rowPool[1]
  eq(p.roles[2], "body", "the quest's name is in the serif face at 13 (the kit's body role; Friz 17 until 2026-12-14)")
  ok(p.cells[2].font and p.cells[2].font[1] == NS.Skin.FACES.title[1] and p.cells[2].font[2] == 13, "the same face file as before, at 13")
  eq(p.marks[1] and p.marks[1].size, 15, "the quest mark is 15 in the smaller row (WikiList's opts.markSize)")
  eq(p.chips[5] and p.chips[5].left and p.chips[5].left.height, 15, "the chain box is 15 high (opts.chipH)")
  -- (M1-087 fix round) cells: mark, name, lv, min, chain, from, where, rep, xp, money
  eq(p.roles[7], "pgBody", "the other cells in the page's body face")
  ok(same(p.cells[9].rgb, C.hubXp), "experience is in the experience colour")
  ok(same(p.cells[7].rgb, C.hubDim), "Where is dim")
  ok(same(p.cells[10].rgb, C.hubGold), "money is gold")
  ok(same(p.cells[6].rgb, C.hubText), "From is in the text colour")
  -- hover: no HIGHLIGHT texture on a hub row or head (the game draws it over the text); a BACKGROUND fill instead
  local hl = 0
  for _, tx in ipairs(txOf[p.b] or {}) do if tx.layer == "HIGHLIGHT" then hl = hl + 1 end end
  for _, hp in pairs(L.headPool or {}) do
    for _, tx in ipairs(txOf[hp.b] or {}) do if tx.layer == "HIGHLIGHT" then hl = hl + 1 end end
  end
  eq(hl, 0, "a hub row and its heads have no HIGHLIGHT texture")
  ok(p.hoverFill and p.hoverFill.layer == "BACKGROUND" and p.hoverFill.shown == false, "the hover fill: BACKGROUND, hidden")
  p.b.scripts.OnEnter(p.b)
  ok(p.hoverFill.shown == true, "the row under the mouse shows its fill")
  ok(p.cells[2].shown ~= false and (p.cells[2].layer or "OVERLAY") ~= "HIGHLIGHT", "and its text stays drawn above it")
  L.rowPool[2].b.scripts.OnEnter(L.rowPool[2].b)
  ok(p.hoverFill.shown == false and L.rowPool[2].hoverFill.shown == true, "the mouse moves on: the fill moves with it")
  L.rowPool[2].b.scripts.OnLeave(L.rowPool[2].b)
  ok(L.rowPool[2].hoverFill.shown == false, "the mouse leaves: no fill")
  ok(p.rule and p.rule.layer == "BORDER" and same(p.rule.rgb, C.hubLine2) and p.rule.height == 1, "a thin rule under each row")
  -- WHOLE rows only (the owner saw a row cut in half by the window's foot): nine fit 262, and no part row is drawn
  eq(L.visible, 9, "nine whole rows at 262 high (five and a half before)")
  ok((L.part or 0) == 0, "no part row")
  do
    HS.pressTab(frame, "mob")
    local LM = HS.view(frame).list
    for _, hh in ipairs({ 262, 245, 200, 251, 173 }) do
      HS.layout(frame, 788, hh)
      local want = math.floor((hh - HS.SIZE.tabs - HS.SIZE.head) / HS.SIZE.row)
      eq(#LM.view.rows, want, hh .. " high: " .. want .. " rows drawn of 400, every one whole")
      local last = LM.rowPool[#LM.view.rows]
      ok(last and last.b.point and -last.b.point[5] + HS.SIZE.row <= LM.bodyH, hh .. " high: the last row ends inside the list (what is left is padding)")
      ok(LM.rowPool[#LM.view.rows + 1] == nil or LM.rowPool[#LM.view.rows + 1].row == nil, hh .. " high: no row frame past the whole ones holds a row")
    end
    HS.layout(frame, 788, 262)
    HS.pressTab(frame, "take")
    L = HS.view(frame).list
    p = L.rowPool[1]
  end
  -- the Professions tab: red on Profession and Level, not on the name; "no data yet" dim; a node row opens its page
  HS.pressTab(frame, "prof")
  L = HS.view(frame).list
  p = L.rowPool[1]
  ok(same(p.cells[1].rgb, C.hubRed) and same(p.cells[4].rgb, C.hubRed), "a red line: Profession and Level red")
  ok(not same(p.cells[3].rgb, C.hubRed), "the recipe's name not red")
  eq(p.texts.owned, "no data yet", "owned unknown: no data yet")
  ok(same(p.cells[5].rgb, C.hubDim), "\"no data yet\" is dim")
  ok(same(L.rowPool[2].cells[1].rgb, C.hubText), "a line not red: Profession in the text colour")
  gone = {}
  Hub.select(nil)
  HS.press(frame, L.rowPool[2].row)
  eq(gone[1], "profession 182", "a Professions tab's node line opens its page (only the Gathering tab picks)")
  ok(Hub.selected() == nil, "and picks nothing")
  gone = {}
  HS.press(frame, L.rowPool[3].row)
  eq(gone[1], "creature 33", "a trainer opens its page")
  -- the Items tab: a vendor row opens the creature's page, its price empty; the model's note at the foot
  custom.item = { note = "+465 world drops" }
  HS.pressTab(frame, "item")
  v = HS.view(frame)
  L = v.list
  custom.item = nil
  eq(v.note, "+465 world drops", "the tab's note is drawn")
  local noteFs
  for _, fs in ipairs(fsOf[frame] or {}) do if fs.text == "+465 world drops" then noteFs = fs end end
  ok(noteFs and noteFs.shown ~= false and same(noteFs.rgb, C.hubDim), "one quiet line at the foot")
  eq(L.frame.height, 262 - 28 - HS.NOTE_H, "the list gives the note its line")
  eq(L.view.rows[1].texts.sell, "1s 20c", "a price")
  eq(L.view.rows[2].texts.sell, "no sale", "no sale")
  ok(same(L.rowPool[2].cells[4].rgb, C.hubDim), "\"no sale\" dim")
  eq(L.view.rows[3].texts.sell, "", "a vendor row: Sells for empty")
  eq(L.view.rows[3].texts.source, "sells 81 things", "a vendor row: what it sells")
  gone = {}
  Hub.select(nil)
  HS.press(frame, L.rowPool[3].row)
  eq(gone[1], "creature 43", "a vendor row opens the creature's page")
  ok(Hub.selected() == nil, "and is not picked as a monster")
  HS.pressTab(frame, "item")
  eq(HS.view(frame).note, nil, "no note: no line")
  -- the xp column draws the data's words as they come; "reputation" dim
  HS.pressTab(frame, "take")
  L = HS.view(frame).list
  custom.take = { rows = takeRows() }
  custom.take.rows[1].xpText = "reputation"
  custom.take.rows[2].xpText = "~ 6,200 xp"
  HS.paint(frame)
  eq(L.view.rows[1].texts.xp, "reputation", "a quest with reputation only: the word, nothing added")
  ok(same(L.rowPool[1].cells[9].rgb, C.hubDim), "the word is dim")
  eq(L.view.rows[2].texts.xp, "~ 6,200 xp", "an estimate as the data writes it")
  ok(same(L.rowPool[2].cells[9].rgb, C.hubXp), "a number in the experience colour")
  -- a page's own "no data yet" escape (WikiPlace's columns): drawn without it, dim
  custom.take = nil
  HS.paint(frame)
end
do
  local C = NS.Skin.C
  local col = { key = "type", title = "Kind", kind = "text", text = function() return "|cff77623fno data yet|r" end }
  local saved = NS.HubShelfData.model
  NS.HubShelfData.model = function(...)
    local m = saved(...)
    m.columns = { m.columns[2], col }
    return m
  end
  HS.paint(frame)
  local L2 = HS.view(frame).list
  eq(L2.view.rows[1].texts.type, "no data yet", "a page's \"no data yet\": the colour escape left out")
  local ti = 2
  for i, b in ipairs(L2.boxes) do if b.key == "type" then ti = i end end
  local rgb = L2.rowPool[1].cells[ti].rgb
  ok(rgb and rgb[1] == C.hubDim[1] and rgb[2] == C.hubDim[2], "and drawn dim (the hub's own colour, made for its ground)")
  NS.HubShelfData.model = saved
  HS.paint(frame)
end

-- ---- the fold arrow (plan item B11) -----------------------------------------------------------------------------------
do
  HS.pressTab(frame, "take")
  EM = 9.5
  HS.layout(frame, 788, 262)
  v = HS.view(frame)
  eq(v.lines, 1, "the wide font: one line of tabs")
  ok(v.fold and v.fold.x + v.fold.w <= 788 and v.fold.down, "the fold arrow at the right end of the strip, pointing down")
  local rightmost = 0
  for _, tb in ipairs(v.tabs) do if tb.shown then rightmost = math.max(rightmost, tb.x + tb.w) end end
  if v.more then rightmost = math.max(rightmost, v.more.x + v.more.w) end
  ok(rightmost <= v.fold.x, "no tab of the first line under the arrow")
  local news = {}
  HS.onShut(function(on) news[#news + 1] = on end)
  local foldB = HS.foldButton(frame)
  ok(foldB and foldB.scripts.OnClick, "the arrow is a button")
  foldB.scripts.OnClick(foldB, "LeftButton")
  v = HS.view(frame)
  ok(HS.shut() and news[#news] == true, "its click folds the shelf (HubShelf.setShut, onShut hears it)")
  eq(v.stripH, 28, "folded: one line of tabs")
  local hanging = false
  for _, tb in ipairs(v.tabs) do if tb.line > 1 and tb.shown then hanging = true end end
  ok(not hanging, "folded: no second tab line hanging below the window")
  ok(v.listShown == false and v.fold.down == false, "folded: no list, the arrow points up")
  HS.pressTab(frame, "mob")
  ok(not HS.shut() and HS.view(frame).listShown == true, "a tab's click unfolds it")
  HS.pressTab(frame, "take")
  EM = 6.5
  -- a width where the last tab would end under the arrow: the gaps narrow (or More) instead
  HS.layout(frame, 770, 262)
  v = HS.view(frame)
  rightmost = 0
  for _, tb in ipairs(v.tabs) do if tb.shown then rightmost = math.max(rightmost, tb.x + tb.w) end end
  if v.more then rightmost = math.max(rightmost, v.more.x + v.more.w) end
  ok(rightmost <= v.fold.x and v.lines == 1, "770 wide: no tab under the arrow, one line")
  HS.layout(frame, 788, 262)
end

-- ---- the list widget's new options: a list that names none of them is as it was -----------------------------------------
do
  local plain = WL.create(box, { columns = { { key = "a", title = "A", min = 50, flex = 1 }, { key = "n", title = "N", kind = "number", width = 40 } } })
  plain:SetRows({ { a = "x", n = 1 }, { a = "y", n = 2 } })
  plain:Layout(300, 200)
  eq(plain.headH, 20, "a list without opts.headH keeps the 20 high head")
  local p = plain.rowPool[1]
  ok(p.pickFill == nil and next(p.marks) == nil and next(p.chips) == nil, "a list without the new options makes none of their textures")
  eq(p.roles[1], "line", "its cells keep the line role")
  local hl
  for _, tx in ipairs(txOf[p.b] or {}) do if tx.layer == "HIGHLIGHT" then hl = tx end end
  ok(hl and hl.alpha and hl.alpha < 0.5 and p.hoverFill == nil, "its hover is the see-through HIGHLIGHT as before")
  ok(p.rule == nil and plain.part == nil, "no rule under its rows, no part row")
  local C = NS.Skin.C
  local D, Pm = WL.palette("dark"), WL.palette("parchment")
  ok(D.chip == C.gold and D.pick.c == C.cardSel and D.pickEdge == C.gold, "the dark look's chain mark and picked row: gold, cardSel")
  ok(Pm.chip == C.inkTitle and Pm.pick.c == C.ink and Pm.pickEdge == C.inkTitle, "the parchment look's: inkTitle, ink")
  eq(WL.cell({ key = "c", kind = "chip" }, { c = { at = 2, of = 5 } }), "2/5", "WikiList.cell: a chip column")
  eq(WL.cell({ key = "c", kind = "chip" }, { c = nil }), "", "a chip column with no chain: empty")
  eq(WL.cell({ key = "mark", kind = "icon", mark = true }, { mark = "take" }), "", "a mark column has no text")
  eq(WL.cell({ key = "mark", kind = "icon" }, { mark = "take" }), "take", "an icon column without `mark` reads as before")
end

-- ---- "Showing: ... · show all" (slice S13): over the table's head, the rows never move ----------------------------------
do
  local C = NS.Skin.C
  local function same(rgb, c) return type(rgb) == "table" and c and rgb[1] == c[1] and rgb[2] == c[2] and rgb[3] == c[3] end
  Hub.select(nil)
  HS.pressTab(frame, "take")
  v = HS.view(frame)
  ok(v.showing == nil, "nothing picked, no giver's filter: no line")
  local listY = v.list.frame.point and v.list.frame.point[5]
  local headTop = v.list.view.heads[2] and v.list.view.heads[2].y
  -- a giver's mark clicked on the map: the model's `showing`
  local cleared = 0
  st.filter = true
  function st:filterMarker(mk) if mk == nil then cleared = cleared + 1 self.filter = false end end
  local saved = NS.HubShelfData.model
  NS.HubShelfData.model = function(...)
    local m = saved(...)
    if st.filter then m.showing = { label = "Mulgris Deepriver" } end
    return m
  end
  HS.paint(frame)
  v = HS.view(frame)
  local sh = v.showing
  ok(sh and sh.name == "Mulgris Deepriver" and sh.filter, "the model's `showing`: \"Showing: Mulgris Deepriver\"")
  ok(sh and sh.frame.shown, "the line is shown")
  local lbl
  for _, fs in ipairs(fsOf[sh.frame] or {}) do if fs.text == "Showing:" then lbl = fs end end
  ok(lbl and same(lbl.rgb, C.hubDim) and lbl.point[1] == "LEFT" and lbl.point[2] == sh.frame, "\"Showing:\" dim, at the line's left")
  ok(sh.ink == nil and sh.count == nil and sh.dot == nil, "a giver: no dot and no count")
  ok(sh.nameFs.point and sh.nameFs.point[1] == "RIGHT" and sh.nameFs.point[2] == sh.allFs and sh.nameFs.point[3] == "LEFT",
    "no count: the name's box ends at \"show all\"'s own left edge (no width guessed)")
  ok(same(sh.allFs.rgb, C.hubGold) and sh.allFs.text == "show all", "\"show all\" in gold")
  eq(sh.frame.point and sh.frame.point[5], -28, "the line lies right under the tabs")
  eq(sh.frame.height, HS.SHOW_H, "in a band of its own (" .. HS.SHOW_H .. " high)")
  ok(sh.frame.mouse == false and sh.all.mouse == true, "the line takes no mouse but on \"show all\"")
  local okB, bgOpaque = false, false
  for _, tx in ipairs(txOf[sh.frame] or {}) do if tx.layer == "BACKGROUND" and same(tx.rgb, C.hubWin) and (tx.alpha == nil or tx.alpha == 1) then bgOpaque = true end end
  ok(bgOpaque, "on an opaque ground of its own: the titles under it do not show through")
  eq(v.list.frame.point and v.list.frame.point[5], listY - HS.SHOW_H, "the table moves down by the line's band (review S13 SF2)")
  ok(v.list.head.shown ~= false and v.list.view.heads[2] and v.list.view.heads[2].title == "QUEST", "its column titles stay")
  eq(v.list.frame.height, 262 - 28 - HS.SHOW_H, "the list gives the line its band")
  sh.all.scripts.OnClick(sh.all, "LeftButton")
  eq(cleared, 1, "\"show all\" clears the giver's filter (state:filterMarker(nil))")
  HS.paint(frame)
  ok(HS.view(frame).showing == nil and not sh.frame.shown, "and the line goes")
  eq(HS.view(frame).list.frame.point[5], listY, "the table back under the tabs")
  -- a picked monster (its row's `at`): the name, the dot in its colour, how many places (NS.HubPicks' summary)
  local row = MOB[3]
  row.at = { zone = zone, points = { { 10, 10 }, { 20, 20 }, { 30, 30 } } }
  Hub.select(row)
  HS.pressTab(frame, "mob")
  v = HS.view(frame)
  sh = v.showing
  ok(sh and sh.name == row.name and sh.pick, "a monster picked: \"Showing: " .. tostring(sh and sh.name) .. "\"")
  eq(sh and sh.count, "3 places", "and how many places")
  ok(sh and sh.ink == "hubRed" and sh.dot and sh.dot.shown, "its dot in the monster's colour (the map's dots' legend)")
  ok(sh and sh.nameFs.point[2] == sh.countFs and sh.countFs.point[2] == sh.allFs, "name, count and show all: each anchored to the next one's edge")
  -- both a giver and a pick: one line names both; show all clears both
  st.filter = true
  HS.paint(frame)
  sh = HS.view(frame).showing
  eq(sh and sh.name, row.name .. "; quests of Mulgris Deepriver", "a giver and a pick: the pick first (the count is its), then the giver")
  sh.all.scripts.OnClick(sh.all, "LeftButton")
  ok(Hub.selected() == nil and not st.filter, "\"show all\" clears both")
  HS.paint(frame)
  ok(HS.view(frame).showing == nil, "no line")
  -- folded: the line goes with the list
  Hub.select(row)
  HS.paint(frame)
  HS.setShut(true)
  ok(HS.view(frame).showing == nil and not sh.frame.shown, "folded: the line goes with the list")
  HS.setShut(false)
  ok(HS.view(frame).showing ~= nil, "unfolded: it comes back")
  Hub.select(nil)
  NS.HubShelfData.model = saved
  HS.pressTab(frame, "take")
end

-- ---- 2026-12-14, after the whole window was seen: the quest tabs' widths, the tag after a name, the band and whole rows ----
do
  local WL = NS.WikiList
  local function boxOf(L, key) for _, b in ipairs(L.boxes) do if b.key == key then return b end end return nil end
  Hub.select(nil)
  -- (1) the quest tabs' own widths in this look: From and Where get the room the smaller name face gave back
  HS.pressTab(frame, "take")
  HS.layout(frame, 738, 180)
  local L = HS.view(frame).list
  local q, f, w = boxOf(L, "name"), boxOf(L, "from"), boxOf(L, "where")
  ok(q and f and w, "widths: at 738 the quest tab still shows Quest, From and Where")
  io.stdout:write("NOTE widths at 738: Quest " .. q.w .. ", From " .. f.w .. ", Where " .. w.w .. "\n")
  -- (2026-12-15) the Level column's 50 went to the name (the levels hang after it, M1-087) and Rep took about 70
  -- (M1-089): From and Where keep their least (HubShelf.QUEST_COLS)
  ok(f.w >= 90 and w.w >= 86, "widths: at 738 From is " .. f.w .. " and Where " .. w.w .. " (their least 90 and 86)")
  ok(q.w >= 165 and q.w < 232, "widths: the quest's name keeps " .. q.w .. " (232 before, for a face of 17; the levels' 76 after it)")
  HS.layout(frame, 978, 180)
  L = HS.view(frame).list
  q, f, w = boxOf(L, "name"), boxOf(L, "from"), boxOf(L, "where")
  io.stdout:write("NOTE widths at 978: Quest " .. q.w .. ", From " .. f.w .. ", Where " .. w.w .. "\n")
  ok(f.w >= 130 and w.w >= 140 and q.w >= 260, "widths: at 978 Quest " .. q.w .. ", From " .. f.w .. ", Where " .. w.w)
  local used = 0
  for _, b in ipairs(L.boxes) do used = math.max(used, b.x + b.w) end
  ok(used <= L.inner, "widths: the columns end inside the list (" .. used .. " of " .. L.inner .. ")")
  -- a tab that is not a quest tab keeps the model's own widths
  HS.pressTab(frame, "gath")
  local G = HS.view(frame).list
  local src = NS.HubShelfData.columns("gath")
  local sameW = true
  for i, c in ipairs(G.cols or {}) do
    if (tonumber(c.min) or false) ~= (tonumber(src[i].min) or false) or (tonumber(c.flex) or false) ~= (tonumber(src[i].flex) or false)
      or (tonumber(c.width) or false) ~= (tonumber(src[i].width) or false) then sameW = false end
  end
  ok(#(G.cols or {}) == #src and sameW, "widths: the Gathering tab's columns are the model's own (QUEST_TABS names the two quest tabs only)")
  ok(HS.QUEST_TABS.take and HS.QUEST_TABS.have and not HS.QUEST_TABS.mob and not HS.QUEST_TABS.item and not HS.QUEST_TABS.prof, "widths: QUEST_TABS is take and have")

  -- (2) a name's tag at the new face: hung from the name's own right edge with the list's one gap, never by a width
  -- of ours; a name too long for the cell is what gets cut, the tag stays whole after it. (M1-087) These rows carry
  -- no level, so the tail is the tag alone; the levels in the tail are section "M1-087" below.
  local long = "Argent Dawn Commission of the Western and the Eastern Plaguelands Both"
  custom.take = { rows = {
    { id = 7001, kind = "quest", link = { kind = "quest", id = 7001 }, mark = "take", colour = "yellow", name = "A Cousin (choice)",
      base = "A Cousin", tag = "choice", from = "Made-up Giver", where = "The Bulwark", xp = 100 },
    { id = 7002, kind = "quest", link = { kind = "quest", id = 7002 }, mark = "take", colour = "yellow", name = long .. " (choice)",
      base = long, tag = "choice", from = "Made-up Giver", where = "The Bulwark", xp = 100 },
  } }
  HS.pressTab(frame, "take")
  HS.layout(frame, 738, 180)
  HS.paint(frame)
  L = HS.view(frame).list
  local ci
  for i, b in ipairs(L.boxes) do if b.key == "name" then ci = i end end
  local p1, p2 = L.rowPool[1], L.rowPool[2]
  local n1, t1, n2, t2 = p1.cells[ci], p1.tails[ci], p2.cells[ci], p2.tails[ci]
  if ok(t1 and t2, "tag: each of the two rows has its tag's own text") then
    eq(t1.text, "(choice)", "tag: the tag's words")
    eq(p1.roles[ci], "body", "tag: the name in the 13 face")
    ok(t1.font and n1.font and t1.font[1] == n1.font[1] and t1.font[2] == n1.font[2], "tag: the tag in the name's own face and size")
    for i, pair in ipairs({ { n1, t1 }, { n2, t2 } }) do
      local pt = pair[2].point
      ok(pt and pt[1] == "LEFT" and pt[2] == pair[1] and pt[3] == "RIGHT" and pt[4] == WL.SIZE.tailGap,
        "tag, row " .. i .. ": hung from the name's right edge, " .. WL.SIZE.tailGap .. " after it")
      eq(pair[2].width, 0, "tag, row " .. i .. ": no width of ours (the game sizes it: it is never cut)")
    end
    eq(n1.width, 0, "tag: a name that fits keeps its own width (the tag stands right after its last letter)")
    local cw = boxOf(L, "name").w - 2 * WL.SIZE.cellPad
    ok(n2.width > 0 and n2.width <= cw - WL.SIZE.tailGap - p2.tailW[ci] + 0.5,
      "tag: a name too long gets the cell less the gap and the tag (" .. tostring(n2.width) .. " of " .. cw .. "): the game cuts the NAME")
    ok(p2.rec.cut and p2.cutc[ci] == true, "tag: and that row knows its name is cut (the tooltip says it whole)")
  end
  -- (review SF2) the smallest window's shelf, 528 wide. The chain mark is dropped before From (HubShelf.DROP), so
  -- From stays: the tag is the short one, the name readable, and two quests of one name are told apart by who gives
  -- them. Narrower still (From dropped too, the model's tag the whole one): a name keeps a readable least, the tag
  -- giving way first (the short tag) where the row is still told apart; two rows of ONE name that nothing else shown
  -- tells apart keep their whole tags, and their names are cut (the hard rule).
  local GAR, PUR = "choice, from Argent Officer Garush", "choice, from Argent Officer Pureheart"
  local function q(id, base, full, from)
    return { id = id, kind = "quest", link = { kind = "quest", id = id }, mark = "take", colour = "yellow", name = base .. " (choice)",
      base = base, tag = "choice", tagFull = full, from = from, where = "The Bulwark" }
  end
  custom.take = { rows = { q(7011, "A Cousin Abroad", GAR, "Argent Officer Garush"), q(7012, "Argent Dawn Commission", GAR, "Argent Officer Garush"),
    q(7013, "Argent Dawn Commission", PUR, "Argent Officer Pureheart") } }
  HS.layout(frame, 528, 180)
  HS.paint(frame)
  L = HS.view(frame).list
  ok(L.droppedSet.where and L.droppedSet.chain and not L.droppedSet.from, "tag, 528 wide: Where and the chain mark are dropped, From stays")
  for i, b in ipairs(L.boxes) do if b.key == "name" then ci = i end end
  local r1, r2, r3 = L.rowPool[1], L.rowPool[2], L.rowPool[3]
  ok(r1.tails[ci].text == "(choice)" and r2.tails[ci].text == "(choice)" and r3.tails[ci].text == "(choice)", "tag, 528 wide: every tag is the short one")
  eq(r1.cells[ci].width, 0, "tag, 528 wide: a short name is whole")
  local least = 12 * 13 * 0.3
  ok(r2.cells[ci].width == 0 or r2.cells[ci].width > least, "tag, 528 wide: \"Argent Dawn Commission\" keeps far more than two letters (" .. tostring(r2.cells[ci].width) .. ")")
  ok(r2.texts.from ~= r3.texts.from, "tag, 528 wide: the two of one name are told apart by From")
  HS.layout(frame, 440, 180)
  HS.paint(frame)
  L = HS.view(frame).list
  ok(L.droppedSet.from and L.droppedSet.where, "tag, 440 wide (the case): From and Where are dropped")
  for i, b in ipairs(L.boxes) do if b.key == "name" then ci = i end end
  r1, r2, r3 = L.rowPool[1], L.rowPool[2], L.rowPool[3]
  eq(r1.tails[ci].text, "(choice)", "tag, 440 wide: a name no other row has shows the short tag (the whole one would leave it a few letters)")
  eq(r1.cells[ci].width, 0, "tag, 440 wide: and is whole")
  ok(r1.cutc[ci] == true and r1.texts.name == "A Cousin Abroad (" .. GAR .. ")", "tag, 440 wide: the row's tooltip keeps the whole tag")
  ok(r2.tails[ci].text == "(" .. GAR .. ")" and r3.tails[ci].text == "(" .. PUR .. ")" and r2.tails[ci].shown and r3.tails[ci].shown,
    "tag, 440 wide: two rows of one name, nothing else shown to tell them apart: each keeps its whole tag (the hard rule)")
  ok(r2.cells[ci].width > 0 and r2.cutc[ci] == true, "tag, 440 wide: and their names are cut")
  custom.take = nil
  HS.paint(frame)

  -- (3) the "Showing" band up: whole rows only there too, at the heights the window gives the shelf
  HS.pressTab(frame, "mob")
  local saved = NS.HubShelfData.model
  NS.HubShelfData.model = function(...)
    local m = saved(...)
    m.showing = { label = "Made-up Ghoul 3" }
    return m
  end
  for _, hh in ipairs({ 180, 246, 200, 224 }) do
    HS.layout(frame, 738, hh)
    HS.paint(frame)
    local v = HS.view(frame)
    local LM = v.list
    local want = math.floor((hh - HS.SIZE.tabs - HS.SHOW_H - HS.SIZE.head) / HS.SIZE.row)
    ok(v.showing ~= nil, hh .. " high, the band up: the line is shown")
    eq(#LM.view.rows, want, hh .. " high, the band up: " .. want .. " rows drawn, every one whole")
    local last = LM.rowPool[#LM.view.rows]
    local foot = last and last.b.point and (HS.SIZE.tabs + HS.SHOW_H + HS.SIZE.head - last.b.point[5] + HS.SIZE.row)
    ok(foot and foot <= hh, hh .. " high, the band up: the last row ends inside the shelf's box (" .. tostring(foot) .. " of " .. hh .. ")")
    ok((LM.part or 0) == 0, hh .. " high, the band up: no part row")
  end
  NS.HubShelfData.model = saved
  HS.layout(frame, 788, 262)
  HS.paint(frame)
  HS.pressTab(frame, "take")
end

-- ---- Bodies: a tab that draws its own body (NS.HubShelfBodies; notes/hub-shelf.md "Bodies") -----------------------------
do
  EM = 6.5
  HS.layout(frame, 788, 262)
  HS.pressTab(frame, "take")
  Hub.select(nil)
  st.open = false
  local v = HS.view(frame)
  local log = {}
  local function note(s) log[#log + 1] = s end
  local function times(s) local n = 0 for _, x in ipairs(log) do if x:find(s, 1, true) == 1 then n = n + 1 end end return n end
  local function last(s) local r = nil for _, x in ipairs(log) do if x:find(s, 1, true) == 1 then r = x end end return r end
  local function label(key) for _, tb in ipairs(HS.view(frame).tabs) do if tb.key == key then return tb.text end end end
  local said = {}
  local realCaught = NS.caught
  NS.caught = function(where, e) said[#said + 1] = tostring(where) .. ": " .. tostring(e) end
  local function body(name, opts)
    opts = opts or {}
    local b = { n = opts.n, busyNow = false }
    b.build = function(parent, h)
      note(name .. " build")
      if opts.raise == "build" then error("the build broke") end
      b.parent, b.host = parent, h
      b.frame = CreateFrame("Frame", nil, parent)
      return b.frame
    end
    b.layout = function(f, w, h) note(name .. " layout " .. w .. "x" .. h) b.w, b.h = w, h if opts.raise == "layout" then error("the layout broke") end end
    b.paint = function(f, ctx)
      note(name .. " paint")
      if opts.raise == "paint" then error("the paint broke") end
      b.ctx = { zone = ctx.zone, env = ctx.env, host = ctx.host, f = f }
    end
    b.hide = function(f) note(name .. " hide") end
    b.count = function(ctx) if opts.raise == "count" then error("the count broke") end return b.n end
    b.busy = function(ctx) return b.busyNow end
    return b
  end

  -- no body registered: the table, as before
  NS.HubShelfBodies = {}
  HS.pressTab(frame, "item")
  v = HS.view(frame)
  ok(v.body == nil and v.list ~= nil and v.listShown == true and not v.bodyShown, "bodies: no body registered: the Items tab is its table")
  eq(label("item"), "Items " .. #ITEM, "bodies: and its label the data's count")
  local itemTable = v.list
  ok(itemTable.frame.shown, "bodies (the case): the table's frame shows")
  HS.pressTab(frame, "take")

  -- registered at any time, in any order: built lazily, only when its tab shows; its count is on the label at once
  local I = body("item", { n = 7 })
  NS.HubShelfBodies.item = I
  HS.paint(frame)
  eq(times("item build"), 0, "bodies: a body is not built before its tab shows")
  eq(label("item"), "Items 7", "bodies: the tab's label takes the body's count")
  ok(HS.view(frame).list ~= nil and HS.view(frame).listShown and HS.view(frame).body == nil, "bodies: another tab is still its table")
  HS.pressTab(frame, "item")
  v = HS.view(frame)
  eq(times("item build"), 1, "bodies: its tab shows: built once")
  ok(I.host == host and I.parent ~= nil and I.parent ~= frame and I.parent.parent == frame, "bodies: built with the host, in the shelf's body box (a frame of the shelf's own)")
  eq(last("item layout"), "item layout 788x" .. (262 - v.stripH), "bodies: laid out with the whole box under the tab strip")
  ok(times("item paint") >= 1 and v.body == "item" and v.bodyShown == true and v.bodyFrame == I.frame and I.frame.shown, "bodies: painted and shown")
  ok(v.list == nil and v.listShown == false, "bodies: the table is not shown")
  ok(itemTable and itemTable.frame and not itemTable.frame.shown, "bodies: the tab's table frame is put away under it")
  ok(I.ctx and I.ctx.zone == zone and I.ctx.host == host and type(I.ctx.env) == "table" and I.ctx.f == I.frame, "bodies: paint gets its frame and ctx = { zone, env, host }")
  ok(v.bodyBox and v.bodyBox.y == v.stripH and v.bodyBox.w == 788 and v.bodyBox.y + v.bodyBox.h == 262, "bodies: the box is under the strip, to the shelf's foot")
  eq(I.parent.point and I.parent.point[5], -v.stripH, "bodies: the body box's frame itself is placed under the strip")
  -- every repaint of the shelf paints it; nothing is built or laid out again
  local p0, l0 = times("item paint"), times("item layout")
  for i = 1, 3 do HS.paint(frame) end
  eq(times("item paint"), p0 + 3, "bodies: painted on each repaint of the shelf")
  ok(times("item build") == 1 and times("item layout") == l0, "bodies: and not built or laid out again")
  -- a resize: laid out with the new box, then painted
  p0 = times("item paint")
  HS.layout(frame, 738, 180)
  eq(last("item layout"), "item layout 738x" .. (180 - v.stripH), "bodies: a resize lays it out with the new box")
  eq(times("item paint"), p0 + 1, "bodies: and paints it")
  l0 = times("item layout")
  HS.layout(frame, 738, 180)
  eq(times("item layout"), l0, "bodies: the same box again: no layout")
  -- the "Showing" band is the shelf's, above the body; the body gets what is left
  Hub.select(MOB[1])
  HS.paint(frame)
  v = HS.view(frame)
  ok(v.showing ~= nil and v.showing.y == v.stripH, "bodies: a pick is up: the shelf's \"Showing\" band, under the strip")
  eq(last("item layout"), "item layout 738x" .. (180 - v.stripH - HS.SHOW_H), "bodies: the body is laid out with what is left under the band")
  eq(v.bodyBox.y, v.stripH + HS.SHOW_H, "bodies: and starts under it")
  eq(I.parent.point and I.parent.point[5], -(v.stripH + HS.SHOW_H), "bodies: the body box's frame itself starts under the band")
  Hub.select(nil)
  HS.paint(frame)
  eq(last("item layout"), "item layout 738x" .. (180 - v.stripH), "bodies: the pick cleared: the whole box again")
  ok(HS.view(frame).showing == nil, "bodies: and no band")
  -- another tab: hidden; back: shown and painted, not built again
  local h0 = times("item hide")
  HS.pressTab(frame, "take")
  v = HS.view(frame)
  ok(times("item hide") == h0 + 1 and not I.frame.shown and v.body == nil and v.listShown == true, "bodies: another tab shows: the body is told (hide) and put away, the table shows")
  p0 = times("item paint")
  HS.pressTab(frame, "item")
  ok(times("item build") == 1 and times("item paint") > p0 and I.frame.shown, "bodies: its tab again: shown and painted, not built again")
  -- the shelf folds / opens
  h0, p0 = times("item hide"), times("item paint")
  HS.setShut(true)
  ok(times("item hide") == h0 + 1 and not I.frame.shown and HS.view(frame).bodyShown == false, "bodies: the shelf folds: hidden")
  eq(times("item paint"), p0, "bodies: a folded shelf paints no body")
  HS.setShut(false)
  ok(I.frame.shown and times("item paint") == p0 + 1 and times("item build") == 1, "bodies: the shelf opens: shown and painted once")
  -- the window closes / opens
  h0 = times("item hide")
  HS.hide(frame)
  ok(times("item hide") == h0 + 1 and not I.frame.shown, "bodies: the window closes: hidden")
  HS.hide(frame)
  eq(times("item hide"), h0 + 1, "bodies: told once")
  HS.paint(frame)
  ok(I.frame.shown and HS.view(frame).bodyShown == true, "bodies: the window opens: shown again")
  -- the count on the label: the body's while it gives one, else the data's own
  I.n = 12
  HS.paint(frame)
  eq(label("item"), "Items 12", "bodies: a new count is on the label at the next repaint")
  I.n = nil
  HS.paint(frame)
  eq(label("item"), "Items " .. #ITEM, "bodies: no count from the body: the data's own stays (no empty label)")
  I.n = 12
  HS.paint(frame)
  -- busy: painted once a frame by the shelf's own OnUpdate; the whole shelf only when the count changes and at the end
  local upd = frame.scripts.OnUpdate
  p0 = times("item paint")
  for i = 1, 5 do upd(frame, 0.016) end
  eq(times("item paint"), p0, "bodies: a body that is not busy is not painted between repaints")
  I.busyNow = true
  HS.paint(frame)
  p0 = times("item paint")
  local d0 = dirtied
  for i = 1, 5 do upd(frame, 0.016) end
  eq(times("item paint"), p0 + 5, "bodies: while busy it is painted once a frame")
  eq(dirtied, d0, "bodies: and the whole shelf is not repainted for it")
  I.n = 13
  upd(frame, 0.016)
  ok(dirtied == d0 + 1 and label("item") == "Items 13", "bodies: its count changes while busy: the shelf repaints once, the label follows")
  d0 = dirtied
  for i = 1, 3 do upd(frame, 0.016) end
  eq(dirtied, d0, "bodies: the same count: no repaint of the shelf")
  I.busyNow = false
  upd(frame, 0.016)
  eq(dirtied, d0 + 1, "bodies: the job is done: one repaint of the shelf")
  p0 = times("item paint")
  for i = 1, 5 do upd(frame, 0.016) end
  eq(times("item paint"), p0, "bodies: and no more paints")
  I.busyNow = true
  HS.paint(frame)
  HS.hide(frame)
  p0 = times("item paint")
  for i = 1, 3 do upd(frame, 0.016) end
  eq(times("item paint"), p0, "bodies: a hidden body is not painted, busy or not")
  I.busyNow = false
  HS.paint(frame)

  -- a press from a body: the same path as a table row's, by the body's OWN tab
  gone, calls = {}, {}
  ok(HS.pickFromBody(I.frame, ITEM[1]) == true and #gone == 1 and gone[1] == tostring(ITEM[1].link.kind) .. " " .. tostring(ITEM[1].link.id),
    "bodies: a press on an Items body's row opens its page (" .. tostring(gone[1]) .. ")")
  ok(Hub.selected() == nil, "bodies: and picks nothing")
  local M = body("mob", { n = 3 })
  NS.HubShelfBodies.mob = M
  HS.pressTab(frame, "mob")
  ok(HS.view(frame).body == "mob" and M.frame and M.frame.shown and not I.frame.shown, "bodies: a second body: the Monsters tab shows its own, the Items body is away")
  st.open, gone, calls = true, {}, {}
  ok(HS.pickFromBody(M.frame, MOB[2]) == true and Hub.selected() == MOB[2] and calls[1] == "back" and #gone == 0,
    "bodies: a press on a Monsters body's row picks it (the open quest closed first, no page)")
  ok(HS.isPickedInBody(M.frame, MOB[2]) == true and HS.isPickedInBody(M.frame, MOB[3]) == false, "bodies: isPickedInBody says which row is the picked one")
  gone = {}
  Hub.select(nil)
  ok(HS.pickFromBody(I.frame, ITEM[2]) == true and #gone == 1 and Hub.selected() == nil, "bodies: the Items body's press is a page whichever tab shows (its own tab's rule)")
  ok(HS.pickFromBody(CreateFrame("Frame", nil, UIParent), MOB[2]) == false and Hub.selected() == nil, "bodies: a frame that is no body's presses nothing")
  ok(HS.pickFromBody(M.frame, nil) == false, "bodies: no row: nothing")
  ok(_G.NS_GAME_TOUCHED == false, "bodies: no press reached NS.Game")
  st.open = false

  -- a body that raises: dropped, said once, the table from then on
  eq(#said, 0, "bodies: nothing raised so far (" .. table.concat(said, " | ") .. ")")
  for _, case in ipairs({ { "prof", "build" }, { "npc", "layout" }, { "gath", "paint" } }) do
    local key, what = case[1], case[2]
    local Bad = body(key, { raise = what, n = 99 })
    NS.HubShelfBodies[key] = Bad
    local s0 = #said
    HS.pressTab(frame, key)
    v = HS.view(frame)
    ok(v.tab == key and v.body == nil and v.list ~= nil and v.listShown == true, "bodies: a body that raises in " .. what .. ": its tab shows the table")
    ok(not (Bad.frame and Bad.frame.shown), "bodies: raised in " .. what .. ": its frame is not left showing")
    eq(#said, s0 + 1, "bodies: raised in " .. what .. ": said once (" .. tostring(said[#said]) .. ")")
    local b0 = times(key .. " build")
    HS.paint(frame)
    HS.pressTab(frame, "take")
    HS.pressTab(frame, key)
    ok(#said == s0 + 1 and times(key .. " build") == b0 and HS.view(frame).listShown == true, "bodies: raised in " .. what .. ": not tried again, not said again")
  end
  local Bad = body("place", { raise = "count" })
  NS.HubShelfBodies.place = Bad
  local s0 = #said
  HS.paint(frame)
  ok(#said == s0 + 1 and label("place") == "Places 0", "bodies: a count that raises: said once, the data's count on the label (" .. tostring(label("place")) .. ")")
  HS.pressTab(frame, "place")
  ok(HS.view(frame).body == nil and HS.view(frame).list ~= nil and times("place build") == 0, "bodies: and that tab is its table")
  -- a table with no build is no body
  local s1 = #said
  NS.HubShelfBodies.have = { paint = function() end }
  HS.pressTab(frame, "have")
  ok(HS.view(frame).body == nil and HS.view(frame).listShown == true, "bodies: an entry without build and paint is no body")
  eq(#said, s1, "bodies: and it is not tried (nothing said)")
  -- a body registered while its tab shows the table: the next paint puts the table away and shows the body
  NS.HubShelfBodies = {}
  HS.pressTab(frame, "item")
  local tbl = HS.view(frame).list
  ok(tbl and tbl.frame.shown and not I.frame.shown, "bodies (the case): the Items tab shows its table, no body")
  NS.HubShelfBodies.item = I
  HS.paint(frame)
  ok(not tbl.frame.shown and HS.view(frame).bodyShown == true and I.frame.shown, "bodies: registered while its tab shows: the table is put away, the body shows")
  NS.caught = realCaught
  NS.HubShelfBodies = {}
  HS.layout(frame, 788, 262)
  HS.pressTab(frame, "take")
  ok(HS.view(frame).body == nil and HS.view(frame).listShown == true and not I.frame.shown and not M.frame.shown, "bodies: the bodies gone: every tab is its table again")
end

-- ---- 2026-12-15: M1-087 the levels after the name, M1-089 Rep, M1-090..092 the quest-status chips ----------------------
do
  local D = NS.HubShelfData
  local Sk = NS.Skin
  local C = Sk.C
  local function same(rgb, c) return type(rgb) == "table" and c and rgb[1] == c[1] and rgb[2] == c[2] and rgb[3] == c[3] end
  NS.HubShelfBodies = {}
  Hub.select(nil)
  st.open, st.sel = false, nil
  local function qrow(id, name, extra)
    local r = { id = id, kind = "quest", link = { kind = "quest", id = id }, mark = "take", colour = "orange", name = name,
      base = name, level = 33, minLevel = 28, lvText = "33", minText = "min 28", from = "Made-up Giver",
      where = "The Bulwark", xp = 100 }
    for k, v in pairs(extra or {}) do r[k] = v end
    return r
  end
  local LONG = "A Very Long Quest Name Nobody Could Read Whole In One Small Cell Of The Shelf"
  local ROWS = {
    take = { qrow(8001, "Foul Magics", { rep = { text = "250 Undercity +1", lines = { "Reputation: Undercity +250", "Reputation: Darkspear Trolls +75" } } }),
      qrow(8002, LONG, { colour = "red" }),
      qrow(8003, "Twin Quest", { name = "Twin Quest (choice)", tag = "choice" }) },
    notyet = { qrow(8101, "Later One", { mark = "lock", why = "Needs level 30" }), qrow(8102, "Later Two", { mark = "lock", why = "After: Foul Magics" }) },
    never = { qrow(8201, "Not Mine", { mark = "never", why = "Not for a Hunter" }), qrow(8202, "Theirs", { mark = "never", why = "Alliance only", theirs = true }) },
    done = { qrow(8301, "Done One", { mark = "done", colour = "done", why = D.REPEATABLE }) },
  }
  local real = D.model
  local folded = nil
  D.model = function(state, env, tabKey)
    local m = model(state, env, tabKey)
    if m.tab ~= "take" then return m end
    local view = D.questView()
    m.view = view
    m.views = {}
    for i, k in ipairs(D.STATUS) do
      m.views[i] = { key = k, label = D.STATUS_LABELS[k], short = D.STATUS_SHORT[k], n = #ROWS[k], of = k == "done" and 9 or nil,
        on = view == k or nil, ready = true }
    end
    if view ~= "take" then m.columns = D.columns(view) end
    local rows = {}
    for _, r in ipairs(ROWS[view]) do if not (view == "never" and D.theirsFolded() and r.theirs) then rows[#rows + 1] = r end end
    m.rows = rows
    if view == "never" then m.fold = { label = "Alliance quests", n = 1, folded = D.theirsFolded() } end
    return m
  end
  D.setQuestView("take")
  D.setTheirsFolded(false)
  HS.layout(frame, 738, 246)
  HS.pressTab(frame, "take")
  HS.paint(frame)
  local v = HS.view(frame)
  local L = v.list
  -- M1-087 (fix round): the levels in two FIXED columns of the drawing right after the name (no text measure places
  -- them), the small plain face, the level in the difficulty colour and "min 28" dim; the tag the name's own tail
  local ci
  for i, b in ipairs(L.boxes) do if b.key == "name" then ci = i end end
  local p1, p2, p3 = L.rowPool[1], L.rowPool[2], L.rowPool[3]
  local B, BL, BM = L.boxes[ci], L.boxes[ci + 1], L.boxes[ci + 2]
  ok(BL and BL.key == "lv" and BM and BM.key == "min", "levels: the two level columns right after the name")
  local g1, g2 = BL.x - (B.x + B.w), BM.x - (BL.x + BL.w)
  ok(g1 == g2 and g1 >= 0 and g1 <= 8, "levels: each starts the list's one column gap after the one before (the column edges, no text width) ("
    .. B.x .. "+" .. B.w .. ", " .. BL.x .. "+" .. BL.w .. ", " .. BM.x .. ")")
  -- (review H1) their widths: the client's measure of the widest words they hold, plus the cell's padding, never less
  -- than LEVEL_COLS (here the stand-in measures EM a character)
  local wantMin = math.max(HS.LEVEL_COLS.min, math.ceil(#"min 60" * EM) + HS.LEVEL_PAD)
  local wantLv = math.max(HS.LEVEL_COLS.lv, math.ceil(#"all" * EM) + HS.LEVEL_PAD)
  ok(BL.w == wantLv and BM.w == wantMin, "levels: measured widths (" .. BL.w .. ", " .. BM.w .. "; want " .. wantLv .. ", " .. wantMin .. ")")
  -- the owner's wider font (every text measured 50% wider): "min 60" whole in its column, the room from the name
  do
    local emWas = EM
    EM = emWas * 1.5
    local f = CreateFrame("Frame", nil, UIParent)
    dress(f)
    local Wd = HS.levelWidths({ frame = f })
    EM = emWas
    ok(Wd.min - HS.LEVEL_PAD >= #"min 60" * emWas * 1.5 and Wd.lv - HS.LEVEL_PAD >= #"60" * emWas * 1.5,
      "levels, wide font: \"min 60\" and \"60\" fit their columns (" .. Wd.lv .. ", " .. Wd.min .. ")")
  end
  eq(p1.cells[ci + 1].text, "33", "levels: the quest's level")
  eq(p1.cells[ci + 2].text, "min 28", "levels: its lowest level")
  ok(same(p1.cells[ci + 1].rgb, Sk.colour("orange")) and same(p2.cells[ci + 1].rgb, Sk.colour("red")), "levels: the level in the row's difficulty colour")
  ok(same(p1.cells[ci + 2].rgb, C.hubDim), "levels: \"min 28\" dim")
  ok(p1.roles[ci + 1] == HS.ROLE.cell and p1.roles[ci + 2] == HS.ROLE.cell and p1.roles[ci] == HS.ROLE.name,
    "levels: the other cells' small plain face, the name its own")
  ok(p2.cutc[ci] == true and p2.cells[ci + 1].text == "33", "levels: a long name is cut by the game inside its own column, its level whole beside")
  eq(p3.tails[ci] and p3.tails[ci].text, "(choice)", "tag: the name's tail, the tag alone")
  local pt = p3.tails[ci] and p3.tails[ci].point
  ok(type(pt) == "table" and pt[1] == "LEFT" and pt[2] == p3.cells[ci] and pt[3] == "RIGHT", "tag: anchored LEFT to the name's own RIGHT (no width of ours)")
  local lw, mw = HS.levelWords({ kind = "quest", level = -1, minLevel = 10 })
  ok(lw == "all" and mw == "min 10", "levels: a scaling quest: \"all\" (it fits its column; review L7), \"min 10\"")
  local l2, m2 = HS.levelWords({ kind = "quest" })
  ok(l2 == nil and m2 == nil, "levels: none in the data, empty cells")
  -- M1-089: Rep, its words as the data writes them; every faction in the tooltip under the name
  eq(L.view.rows[1].texts.rep, "250 Undercity +1", "rep: the biggest and \"+N\"")
  local lines = L:tipLines(p1)
  local said = {}
  for _, l in ipairs(lines) do said[#said + 1] = type(l) == "table" and l.text or l end
  local tip = table.concat(said, " / ")
  ok(said[1] == "Foul Magics" and tip:find("Reputation: Undercity +250", 1, true) and tip:find("Reputation: Darkspear Trolls +75", 1, true)
    and tip:find("Level 33, lowest level 28", 1, true), "rep: the tooltip names the quest, its levels and every faction (" .. tip .. ")")
  -- a name the game cut: said once, as the first line (its cut cell is not said again under it)
  local said2 = {}
  for _, l in ipairs(L:tipLines(p2)) do said2[#said2 + 1] = type(l) == "table" and l.text or l end
  local again = 0
  for i = 2, #said2 do if tostring(said2[i]):find(LONG, 1, true) then again = again + 1 end end
  ok(p2.cutc[ci] == true and said2[1] == LONG and again == 0, "tooltip: a cut name said once, first (" .. table.concat(said2, " / ") .. ")")
  -- the chips: a band of their own over the head, placed by each text's own measure
  local band = v.chips
  if ok(band and #band == 4, "chips: four on the take tab") then
    eq(band[1].text .. "|" .. band[2].text .. "|" .. band[3].text .. "|" .. band[4].text, "Can take 3|Not yet 2|Never 2|Done 1 of 9", "chips: their words and counts")
    ok(band[1].on and not band[2].on, "chips: \"Can take\" chosen")
    ok(same(band[1].fs.rgb, C.hubGold) and same(band[2].fs.rgb, C.hubDim), "chips: the chosen one gold, the others dim")
    local placed = true
    for i = 2, 4 do if band[i].x ~= band[i - 1].x + band[i - 1].w + HS.CHIP.gap then placed = false end end
    ok(placed, "chips: each starts the gap after the one before (their own measured widths)")
    ok(v.chipsEnd <= 738, "chips: they end inside the band")
  end
  eq(L.frame.point[5], -(HS.SIZE.tabs + HS.CHIPS_H), "chips: the table starts under the band")
  eq(#L.view.rows, 3, "chips: the rows drawn")
  -- the band costs no row at the owner's default height (246: 8 whole rows with it)
  eq(math.floor((246 - HS.SIZE.tabs - HS.CHIPS_H - HS.SIZE.head) / HS.SIZE.row), 8, "chips: at 246 high eight whole rows still fit")
  -- a press: the list changes, the band follows
  local before = dirtied
  ok(HS.pressChip(frame, "notyet"), "chips: \"Not yet\" pressed")
  v = HS.view(frame)
  ok(D.questView() == "notyet" and dirtied > before, "chips: the data is told, the shelf repainted")
  ok(v.chips[2].on and not v.chips[1].on, "chips: \"Not yet\" chosen now")
  local LN = v.list
  ok(LN ~= L and LN.frame.shown and not L.frame.shown, "chips: its own list (its own scroll place), the take list put away")
  local heads = {}
  for _, h in ipairs(LN.view.heads) do heads[#heads + 1] = h.title end
  eq(table.concat(heads, ","), ",QUEST,,,WHY,FROM,WHERE", "chips: the Not yet list's head")
  eq(LN.view.rows[1].texts.why, "Needs level 30", "chips: why in plain words")
  ok(HS.press(frame, ROWS.notyet[2]) and st.sel == 8102, "chips: a press on a Not yet row opens its quest (its page; its giver on the map)")
  st.open, st.sel = false, nil
  -- Never: the other faction's fold at the band's right end, one press
  -- (review L4) Never is a list of its own, not Not yet's (the same columns): its scroll place starts at the top
  LN.offset = 0
  pcall(LN.ScrollTo, LN, 1)
  HS.pressChip(frame, "never")
  v = HS.view(frame)
  ok(v.list ~= LN and (v.list.offset or 0) == 0, "never: its own list, at the top, though Not yet's was scrolled (same columns)")
  ok(v.theirs and v.theirs.text == "Alliance quests 1: hide" and v.theirs.x + v.theirs.w == 738 - HS.CHIP.startX - (HS.FIND.w + HS.FIND.right + HS.FIND.gap),
    "never: the fold at the band's right end, left of the tab's search box (M1-088) (" .. tostring(v.theirs and v.theirs.text) .. ")")
  ok(v.chipsEnd < v.theirs.x, "never: the chips end before the fold")
  eq(#v.list.view.rows, 2, "never: both rows while shown")
  HS.pressChip(frame, "theirs")
  v = HS.view(frame)
  ok(D.theirsFolded() and v.theirs.text == "Alliance quests 1: show" and #v.list.view.rows == 1, "never: one press folds the other faction's away")
  HS.pressChip(frame, "theirs")
  ok(not D.theirsFolded() and #HS.view(frame).list.view.rows == 2, "never: one press brings them back")
  -- a small shelf: the short words when the long ones do not fit beside the fold
  HS.layout(frame, 300, 246)
  HS.paint(frame)
  v = HS.view(frame)
  ok(v.chipsShort and v.chips[1].text == "Take 3", "chips, 300 wide: the short words (" .. tostring(v.chips[1].text) .. ")")
  HS.layout(frame, 738, 246)
  -- another tab: no band
  HS.pressTab(frame, "mob")
  v = HS.view(frame)
  ok(v.chips == nil and v.chipsH == 0 and not v.list.frame.point or v.list.frame.point[5] == -HS.SIZE.tabs, "chips: none on another tab, its table right under the strip")
  HS.pressTab(frame, "take")
  D.setQuestView("take")
  D.model = real
  NS.HubShelfData.model = model
  HS.paint(frame)
end

-- ---- the file names no game action -----------------------------------------------------------------------------------------
do
  local fh = io.open(dir .. "/HubShelf.lua", "r")
  local text = fh and fh:read("*a") or ""
  if fh then fh:close() end
  local code = text:gsub("%-%-[^\n]*", "")
  ok(#code > 0 and not code:find("NS%.Game"), "HubShelf.lua's code names no NS.Game")
  ok(not code:find("[%.:]click%(") and not code:find("rowClick%("), "HubShelf.lua calls no function named click (noauto rule 6)")
end

t.done("hubshelf_mock")
