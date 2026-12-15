-- needs: kobold-db (every part built, the Compendium part too)
-- tests/lua/hubtabitems_mock.lua: the Items tab's DRAWING (HubTabItems.lua, design A; notes/hub-tab-items.md) as the
-- body of the REAL shelf (HubShelf.lua + HubShelfData.lua, notes/hub-shelf.md "Bodies"), on the shipped data, through the
-- stand-in client: the whole addon in .toc order with every Kobold DB part.
--   luajit tests/lua/hubtabitems_mock.lua KoboldsCandle        (exits non-zero on a failure; one summary line)
--
-- What it holds:
--   1. Loading the two files makes no frame and registers the body (a plain table); no NS.Game, no "click(", no
--      HIGHLIGHT texture in the drawing file.
--   2. Undercity through the real shelf: the job is stepped by the shelf's own data; while it runs the body is busy,
--      says how far it is and puts no count on the label; once done the label is All's number, the chips are the
--      model's (All first, only kinds with something), the left-out groups at the foot with their counts, and every
--      row drawn is the model's row in order: an item, never a vendor (its name, its source box and who, its number).
--   3. Sizes: 900 x 218 shows 8 whole rows with the kind and pays columns; 738 x 152 shows 5, without them.
--   4. Frames are bounded: wheeling through every row makes no frame after the first paint; whole rows only; the
--      place is kept over a repaint and goes back to the top on another chip or zone.
--   5. Icons: only the rows in view ask the game (counted); an item the game has not got draws a square in its
--      quality's colour, and its row is repainted when the game sends it, only while the body shows.
--   6. Hover: the game's own tooltip of THAT item (SetItemByID), every source here under it; leave hides it; after the
--      wheel under a still pointer the tooltip follows the row now under it.
--   7. Press: the item's page through the shelf (Hub.go "item", id); a right button does nothing; Shift with the chat
--      box open puts the item's link (the game's own, GetItemInfo's second value) in the box and opens nothing;
--      refused, false, nil (only the game's own true counts, Game.chatLink), no chat box, no shift: what a click does.
--      M1-086: every layout of the chat calls (ChatFrameUtil, the old ChatEdit_*, both, neither: which one Forever has
--      is assumed, not seen) x every answer of the insert (true; nil or an error AFTER inserting: linked, no page;
--      false or an error before: the page); the game's link modifier (rebound: no link; missing: Shift decides); an item
--      not loaded yet: the page, its load asked, the next shift-click links it; a shut box is not opened;
--      NS.Game.chatLinkDebug() is one line, holds no chat text, and a later plain click does not overwrite it.
--   8. Chips: a kind pressed lists that kind only (its rows looked at, no more), the label stays All's number; a left-
--      out group pressed adds exactly its rows and the label grows by its count; pressed again, back.
--   9. A zone not known to be in Forever: its sentence; the tab hidden: an arriving item paints nothing.
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed = 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then failed = failed + 1 if failed <= 60 then say("FAIL: " .. tostring(what)) end end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local function finish()
  say(("hubtabitems_mock: %d checks, %d failed"):format(checks, failed))
  os.exit(failed == 0 and 0 or 1)
end

-- 1. the drawing file, read ------------------------------------------------------------------------------------------
do
  local h = assert(io.open(ADDON .. "/HubTabItems.lua", "r"))
  local code = h:read("*a"):gsub("%-%-[^\n]*", "")
  h:close()
  -- NS.Game only for the chat link (Game.chatLink, the one helper, noauto_test rule 10), and once
  local _, games = code:gsub("NS%.Game", "")
  local _, links = code:gsub("G%.chatLink", "")
  ok(games == 1 and links == 2, "HubTabItems.lua names NS.Game once, for Game.chatLink only (" .. games .. ", " .. links .. ")")
  ok(not code:find("ChatEdit_InsertLink", 1, true), "HubTabItems.lua does not call the game's link insert itself")
  ok(not code:find("[%.:]click%(") and not code:find("rowClick(", 1, true), "HubTabItems.lua has no click function")
  ok(not code:find("HIGHLIGHT", 1, true), "HubTabItems.lua draws no HIGHLIGHT texture (it would cover the text)")
  ok(not code:find("goto", 1, true) and not code:find("bit%."), "no goto, no bit")
  ok(not code:find("C_Timer", 1, true) and not code:find("OnUpdate", 1, true), "no timer and no OnUpdate of its own")
end

local files = {}
for line in io.lines(ADDON .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why
for attempt = 1, 6 do
  loadedDb, why = client.kdb.load(true)
  if loadedDb then break end
  say("hubtabitems_mock: Kobold DB did not load (" .. tostring(why) .. "), waiting to retry (" .. attempt .. ")")
  local t = os.clock() + 10
  while os.clock() < t do end
end
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
local S = client.defaultState()
client.install(S)
_G.UISpecialFrames = {}

-- frames counted; HIGHLIGHT textures seen
local made, highlights, hlOwners = 0, 0, {}   -- hlOwners: the frame each HIGHLIGHT texture was made on
local CF = _G.CreateFrame
local function dress(fr)
  local ctx = fr.CreateTexture
  fr.CreateTexture = function(self, name, layer, ...)
    if layer == "HIGHLIGHT" then highlights = highlights + 1 hlOwners[#hlOwners + 1] = self end
    local tx = ctx(self, name, layer, ...)
    tx.layer = layer
    return tx
  end
  local cfs = fr.CreateFontString
  fr.CreateFontString = function(self, ...)
    local fs = cfs(self, ...)
    fs.GetStringWidth = function(me) return #tostring(me.text or "") * 6 end
    return fs
  end
  fr.IsMouseOver = function(me) return me.mouseOver ~= false end
  return fr
end
_G.CreateFrame = function(kind, ...) made = made + 1 return dress(CF(kind, ...)) end
dress(_G.UIParent)

-- the game's item calls, stand-ins: every item is known (name, link, quality, icon) but those in `late`
local late, asked = {}, {}
local loadFns = {}
local function itemInfo(id)
  if late[id] then return nil end
  return "Item " .. id, "|cffffffff|Hitem:" .. id .. "::::::::|h[Item " .. id .. "]|h|r", 1, 10, 1, "Misc", "Misc", 20, "", 134400 + (id % 7)
end
_G.C_Item.GetItemInfo = itemInfo
_G.C_Item.GetItemIconByID = function(id) if late[id] then return nil end return 134400 + (id % 7) end
_G.Item = { CreateFromItemID = function(_, id)
  return { ContinueOnItemLoad = function(_, fn) asked[#asked + 1] = id loadFns[#loadFns + 1] = { id = id, fn = fn } end }
end }
-- the game's tooltip
local tip = { lines = {}, shown = false }
_G.GameTooltip = {
  SetOwner = function(self, owner) tip.owner, tip.lines = owner, {} end,
  SetItemByID = function(self, id) tip.item = id end,
  AddLine = function(self, text) tip.lines[#tip.lines + 1] = text end,
  ClearLines = function() tip.lines = {} end,
  Show = function() tip.shown = true end,
  Hide = function() tip.shown = false end,
}
-- shift and the chat box in the ASSUMED Forever layout (M1-086; assumed, not seen in game; `/candle hub link` tells):
-- the box calls in a table ChatFrameUtil (the active box, nil when none; the insert: true when it took the link,
-- false when no box takes it) and no ChatEdit_* globals. Section 7 also runs every other layout (old globals only,
-- both, neither) and the other answers (nil after inserting, an error after inserting, a rebound modifier), so the
-- code is shown to work whichever is true in game.
local shift, chatBox = false, nil
local modifier = "shift"                     -- what IsModifiedClick("CHATLINK") follows: "shift" | "other" (rebound)
_G.IsShiftKeyDown = function() return shift end
_G.IsModifiedClick = function(what) return what == "CHATLINK" and (modifier == "shift" and shift) or false end
local insertMode = "ok"
local inserted = {}
local function gameInsert(link)
  if insertMode == "false" then return false end
  if not link or not chatBox then if insertMode == "error" then error("refused") end return false end
  if insertMode == "error" then error("refused") end
  inserted[#inserted + 1] = link
  chatBox.text = (chatBox.text or "") .. link
  if insertMode == "silent" then return nil end          -- took it, answered nothing
  if insertMode == "errorAfter" then error("raised after inserting") end
  return true
end
local CFU = { InsertLink = gameInsert, GetActiveWindow = function() return chatBox end,
  GetLastActiveWindow = function() return chatBox end }
_G.ChatFrameUtil = CFU
_G.ChatEdit_InsertLink, _G.ChatEdit_GetActiveWindow = nil, nil
local function newChatBox() return { text = "", GetText = function(me) return me.text end } end

local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "the addon loads: " .. tostring(err))
client.login()
local NS = _G.KoboldsCandleNS
-- until the .toc lists them: loaded here, logic first, as the game would; loading makes no frame
local before = made
if NS.HubTabItemsData == nil then dofile(ADDON .. "/HubTabItemsData.lua") end
if NS.HubTabItems == nil then dofile(ADDON .. "/HubTabItems.lua") end
eq(made - before, 0, "1: loading the Items tab's two files makes no frame (with the hub off nothing of it exists)")
local T, TI, HZ, HS, HSD, Hub = NS.HubTabItemsData, NS.HubTabItems, NS.HubZoneJob, NS.HubShelf, NS.HubShelfData, NS.Hub
local B = NS.HubShelfBodies and NS.HubShelfBodies.item
ok(type(B) == "table" and type(B.build) == "function" and type(B.paint) == "function" and type(B.count) == "function"
  and type(B.busy) == "function" and type(B.hide) == "function" and type(B.layout) == "function",
  "1: the body is registered for the tab \"item\" with its six functions")
ok(HS.bodyOf("item") == B, "1: the shelf finds it")
HZ.setClock(false)
local caughtN = 0
local realCaught = NS.caught
NS.caught = function(what, e) caughtN = caughtN + 1 say("  caught: " .. tostring(what) .. ": " .. tostring(e)) end

-- Hub.go recorded (the page a press opens)
local goes = {}
local realGo = Hub.go
Hub.go = function(kind, id, ...) goes[#goes + 1] = { kind = kind, id = id } return true end

-- 2. Undercity through the real shelf ------------------------------------------------------------------------------
local ZONE = "m1458"
local box = CreateFrame("Frame", nil, UIParent)
local st = { zone = ZONE, open = false }
function st:openQuest(id) self.sel, self.open = id, true end
function st:back() self.open = false end
local frame
local host = { state = st, env = function() return {} end, view = function() return "zone" end,
  dirty = function(key) if key == "shelf" and frame then HS.paint(frame) end end }
Hub.host(host)
Hub.setTab("item")
T.reset()
HZ.reset()
frame = HS.build(box, host)
HS.layout(frame, 900, 218 + HS.SIZE.tabs)
HS.paint(frame)
local v = HS.view(frame)
eq(v.body, "item", "2: the Items tab shows its own body") ok(v.bodyShown, "2: the body is shown")
local body = v.bodyFrame
ok(body ~= nil, "2: the body's frame")
local bv = TI.view(body)
local ctx = { zone = ZONE }
local function labelOf()
  for _, t in ipairs(HS.view(frame).tabs or {}) do if tostring(t.text):find("^Items") then return t.text end end
end
-- while the job runs
local steps = 0
while steps < 5 and HSD.step() do steps = steps + 1 end
HS.paint(frame)
bv = TI.view(body)
eq(B.busy(ctx), true, "2: while the zone job runs the body is busy (the shelf paints it once a frame)")
eq(B.count(ctx), nil, "2: and puts no number on the label")
eq(labelOf(), "Items", "2: the label is the word alone")
ok(type(bv.message) == "string" and bv.message:find(T.WAIT, 1, true), "2: the waiting line: " .. tostring(bv.message))
eq(#bv.rows, 0, "2: no row while it runs") eq(#bv.chips, 0, "2: no chip") eq(bv.hint, nil, "2: no hint line")
-- the shelf's own pump to the end
while steps < 20000 and HSD.step() do steps = steps + 1 end
local job = HZ.peek(1458)
ok(job and job.ready and job.tab and job.tab.ready, "2: the job and its Items-tab part are done (" .. steps .. " slices)")
eq(B.busy(ctx), false, "2: the body is no longer busy")
HS.paint(frame)
bv = TI.view(body)
local m = T.model(job)
eq(B.count(ctx), m.shown, "2: the label's number is All's")
eq(labelOf(), "Items " .. m.shown, "2: the label says it")
eq(bv.message, nil, "2: no line once there are rows")
eq(#bv.chips, #m.chips, "2: one chip a kind with something, and All")
for i, c in ipairs(m.chips) do
  eq(bv.chips[i] and bv.chips[i].key, c.key, "2: chip " .. i .. " in order")
  ok(bv.chips[i] and bv.chips[i].text:find(tostring(c.n) .. "$"), "2: chip " .. c.key .. " says its count")
end
ok(bv.chips[1].on and bv.chips[1].key == "all", "2: All is chosen")
eq(#bv.offs, #m.offs, "2: the left-out groups with something")
for i, c in ipairs(m.offs) do ok(bv.offs[i] and bv.offs[i].text:find(tostring(c.n) .. "$") and not bv.offs[i].on, "2: group " .. c.key .. " with its count, off") end
-- the foot (review SI4): every group's box at placeChip's own width, the last inside the body, the hint (the longest
-- that fits, else none) ending before "left out:"
local function footCheck(tag, w, tooNarrow)
  local r, fv, Sk, Z = TI.record(body), TI.view(body), NS.Skin, TI.SIZE
  local first, lastRight = fv.offs[1], fv.offsRight
  if not ok(first ~= nil and lastRight ~= nil, tag .. ": the groups are drawn") then return end
  if not tooNarrow then
    ok(lastRight <= w - Z.pad, tag .. ": the last group ends inside the body (" .. lastRight .. " of " .. w .. ")")
  end
  local lw = Sk.textWidth(r.leftOut, "pgNote")
  ok(first.x - 6 - lw >= Z.pad, tag .. ": \"left out:\" and the first group start inside the body (x " .. first.x .. ")")
  local cut = 0
  for i, o2 in ipairs(fv.offs) do
    if o2.w ~= TI.chipWidth(r, r.offs[i], o2.text) then cut = cut + 1 end
  end
  eq(cut, 0, tag .. ": every group's box is as wide as its label needs (the count never cut)")
  if fv.hint then
    local hw = Sk.textWidth(r.hint, "pgNote")
    ok(Z.pad + hw + 12 <= first.x - 6 - lw + 1, tag .. ": the hint fits before \"left out:\" (" .. math.floor(hw) .. " px)")
  end
  return fv
end
ok(bv.hint == T.HINT or bv.hint == T.HINT_SHORT or bv.hint == nil, "2: the hint: the full one, the short one or none")
footCheck("2: 900 wide", 900)
eq(#bv.offs, 5, "2: Undercity's five left-out groups, World drops among them (MF2)")
local worldOff
for _, o2 in ipairs(bv.offs) do if o2.key == "world" then worldOff = o2 end end
ok(worldOff and worldOff.text:find("^World") and worldOff.text:find("21$"), "2: \"World drops 21\" (or its short word): " .. tostring(worldOff and worldOff.text))
local wrong, vendor = 0, 0
for i, r in ipairs(bv.rows) do
  local mr = m.rows[i]
  if r.id ~= mr.id or r.name ~= mr.name then wrong = wrong + 1 end
  if mr.kind ~= "item" or mr.vendor then vendor = vendor + 1 end
  local s = T.show(mr)
  if r.chip ~= s.chip or r.num ~= s.num or r.kind ~= s.kind then wrong = wrong + 1 end
end
eq(wrong, 0, "2: every row drawn is the model's row, in order, with its kind, source box and number")
eq(vendor, 0, "2: every row is an item, never a vendor")

-- 3. sizes ---------------------------------------------------------------------------------------------------------
eq(#bv.rows, 8, "3: 900 x 218: eight whole rows")
ok(bv.rows[1].kind ~= nil, "3: the wide shelf draws the kind")
HS.layout(frame, 738, 152 + HS.SIZE.tabs)
HS.paint(frame)
bv = TI.view(body)
eq(#bv.rows, 5, "3: 738 x 152: five whole rows")
eq(bv.rows[1].kind, nil, "3: no kind column under " .. T.WIDE)
ok(not TI.record(body).rows[1].kind.shown, "3: (its text is hidden)")
ok(bv.hint == T.HINT_SHORT or bv.hint == nil, "3: the short hint or none (" .. tostring(bv.hint) .. ")")
footCheck("3: 738 wide", 738)
eq(bv.offsShort, true, "3: under " .. T.WIDE .. " the groups' short words")
HS.layout(frame, 1700, 218 + HS.SIZE.tabs)
HS.paint(frame)
bv = TI.view(body)
eq(bv.hint, T.HINT, "3: 1700 wide: the full hint") eq(bv.offsShort, false, "3: and the groups' full words")
footCheck("3: 1700 wide", 1700)
HS.layout(frame, 600, 218 + HS.SIZE.tabs)
HS.paint(frame)
bv = TI.view(body)
footCheck("3: 600 wide (narrower than the smallest window's shelf)", 600)
HS.layout(frame, 420, 218 + HS.SIZE.tabs)
HS.paint(frame)
bv = TI.view(body)
eq(bv.hint, nil, "3: 420 wide: the hint gives way")
footCheck("3: 420 wide (too narrow for the groups: they start inside the body, never left of it)", 420, true)
HS.layout(frame, 900, 218 + HS.SIZE.tabs)
HS.paint(frame)
bv = TI.view(body)

-- 4. frames bounded, whole rows, the place kept ------------------------------------------------------------------------
local rec = TI.record(body)
local framesAfter = made
local seen = 0
for _ = 1, 200 do
  TI.scroll(body, 3)
  bv = TI.view(body)
  seen = seen + 1
  if bv.first + bv.fit >= bv.total then break end
end
eq(made, framesAfter, "4: wheeling through all " .. bv.total .. " rows makes no frame")
eq(bv.first, bv.total - bv.fit, "4: the wheel ends with the last row whole at the bottom")
ok(#rec.rows <= 8, "4: no more row frames than rows in view (" .. #rec.rows .. ")")
TI.scroll(body, -1000)
TI.scroll(body, 6)
HS.paint(frame)
eq(TI.view(body).first, 6, "4: a repaint keeps the place")

-- 5. icons ------------------------------------------------------------------------------------------------------------
local a0 = TI.view(body).iconAsks
HS.paint(frame)
eq(TI.view(body).iconAsks - a0, #TI.view(body).rows, "5: a paint asks the game for the icons of the rows in view only")
TI.scroll(body, -1000)
local firstId = m.rows[1].id
-- an item the game has never answered for: Orgrimmar's first row, made late before anything asked for it
local ojob = HZ.start(1454)
while ojob.step() do end
local orgFirst = T.model(ojob).rows[1].id
late[orgFirst] = true
TI.paint(body, { zone = "m1454" })
bv = TI.view(body)
eq(bv.rows[1].icon, "square", "5: an item the game has not got: a square in its quality's colour")
eq(rec.rows[1].iconHow, "square", "5: (the widget says so)")
local askedN = 0
for _, id in ipairs(asked) do if id == orgFirst then askedN = askedN + 1 end end
eq(askedN, 1, "5: the game was asked for it once")
TI.paint(body, { zone = "m1454" })
askedN = 0
for _, id in ipairs(asked) do if id == orgFirst then askedN = askedN + 1 end end
eq(askedN, 1, "5: and not again on the next paint")
late[orgFirst] = nil
local arrived0 = bv.arrived or 0
for _, l in ipairs(loadFns) do if l.id == orgFirst then l.fn() end end
bv = TI.view(body)
eq(bv.rows[1].icon, "game", "5: when it arrives its row is repainted with the game's icon")
ok((bv.arrived or 0) > arrived0, "5: by the arrival, no polling")
HS.paint(frame)

-- 6. hover ------------------------------------------------------------------------------------------------------------
local w1 = rec.rows[1]
w1.b:GetScript("OnEnter")(w1.b)
eq(tip.item, firstId, "6: the game's own tooltip of that item") ok(tip.shown, "6: shown")
local tipText = table.concat(tip.lines, " | ")
local src = m.rows[1].src
ok(src and tipText:find(src.name, 1, true), "6: the row's source is under it: " .. tipText)
eq(TI.view(body).tip, "game", "6: drawn by the game")
ok(w1.hoverFill.shown, "6: the row's hover fill shows")
TI.scroll(body, 1)
eq(tip.item, m.rows[2].id, "6: after the wheel under a still pointer the tooltip follows the row now under it")
w1.b:GetScript("OnLeave")(w1.b)
eq(tip.shown, false, "6: leaving hides it") ok(not w1.hoverFill.shown, "6: and the fill")
TI.scroll(body, -1000)

-- 7b. (M1-097) who sells or drops it: the name is a box of its own; a press puts that person on the map ---------------
do
  TI.paint(body, { zone = ZONE })
  local withP, plainOk, worldOk = nil, true, true
  for i, w in ipairs(rec.rows) do
    if w.b.shown and w.row then
      if w.person then withP = withP or w
      elseif w.personBox and w.personBox.shown then plainOk = false end
      if w.row.out == "world" and w.person then worldOk = false end
    end
  end
  ok(withP ~= nil, "7b: a row's seller or dropper with a place: its name is a box (" .. tostring(withP and withP.who.text) .. ")")
  ok(plainOk, "7b: a person with no known place: the name stays plain")
  ok(worldOk, "7b: a world drop names nobody to press")
  ok(TI.personOf({ zone = ZONE }, { src = { npc = 4577, name = "Millie Gregorian", how = "kill" }, out = "world" }) == nil,
    "7b: a world drop's row: nobody (the words are the data's, not one creature)")
  ok(TI.personOf({ zone = ZONE }, { src = { npc = 4577, name = "Millie Gregorian", how = "sell" } }) ~= nil, "7b: the same person on a plain row: pressable")
  if withP then
    local bx = withP.personBox
    ok(bx.shown and bx.b.shown and bx.fs.text == withP.who.text, "7b: the box reads the row's own words")
    eq(bx.ink, "hubBlue", "7b: in the link blue")
    eq(bx.over, withP.who, "7b: over the row's own string, which keeps the layout unseen")
    ok(bx.b.parent == withP.b, "7b: a child of the row (its own clicks)")
    local said = nil
    local Sk = NS.Skin
    local realTip = Sk.tipShow
    Sk.tipShow = function(_, rows) said = rows return "ours" end
    bx.b.scripts.OnEnter(bx.b)
    Sk.tipShow = realTip
    ok(said and said[2] and said[2].text == HS.PERSON_TIP, "7b: its tooltip says a press shows the person on the map")
    bx.b.scripts.OnLeave(bx.b)
    Hub.select(nil)
    goes = {}
    local shownOn = nil
    local realShow = Hub.showOnMap
    Hub.showOnMap = function(t) shownOn = t st.zone = t.zone return true end
    bx.b.scripts.OnClick(bx.b, "LeftButton")
    local p = Hub.selected()
    ok(p and p.id == withP.person.id and p.kind == "creature", "7b: pressed: that person picked (" .. tostring(p and p.name) .. ")")
    eq(#goes, 0, "7b: and no item page")
    -- (review M1) a right-click on the name: the row's wiki menu; a shift-click with the chat box open: the row's link
    Hub.select(nil)
    local WM = NS.WikiMenu
    local realOpen = WM.open
    local menuOf = nil
    WM.open = function(subj) menuOf = subj return true end
    bx.b.scripts.OnClick(bx.b, "RightButton")
    WM.open = realOpen
    ok(menuOf ~= nil and menuOf.id == withP.row.id, "7b: a right-click on the name: the row's wiki menu (" .. tostring(menuOf and menuOf.id) .. ")")
    ok(Hub.selected() == nil, "7b: and nobody picked")
    inserted = {}
    shift, chatBox = true, newChatBox()
    bx.b.scripts.OnClick(bx.b, "LeftButton")
    eq(#inserted, 1, "7b: a shift-click on the name with the chat box open: the row's link in the box")
    ok(Hub.selected() == nil, "7b: and nobody picked")
    shift, chatBox = false, nil
    inserted = {}
    if withP.person.at.zone == ZONE then
      ok(shownOn == nil, "7b: in this zone: the map stays")
    else
      eq(shownOn and shownOn.zone, withP.person.at.zone, "7b: in another zone: the map goes there")
    end
    -- the rest of the row keeps its own: a click opens the item's page
    goes = {}
    withP.b:GetScript("OnClick")(withP.b, "LeftButton")
    eq(goes[1] and goes[1].kind, "item", "7b: a click on the rest of the row: still the item's page")
    -- a person standing in another zone: the map goes there, then he is picked
    st.zone = ZONE
    Hub.select(nil)
    shownOn = nil
    withP.person = HS.person(4577, "Millie Gregorian", "m1454")
    ok(withP.person and withP.person.at.zone == "m1458", "7b: Millie Gregorian stands in Undercity")
    local gi = HS.person(214098, "Gishah", "m1458")
    ok(gi and gi.at.zone == "m1458" and #gi.at.points == 1, "7b: Gishah (the Compendium part's one point) stands in Undercity")
    st.zone = "m1454"
    bx.b.scripts.OnClick(bx.b, "LeftButton")
    eq(shownOn and shownOn.zone, "m1458", "7b: a seller of another zone: the map goes to his zone")
    ok(Hub.selected() and Hub.selected().id == 4577, "7b: and he is picked")
    -- the map refuses: said, nothing picked
    Hub.select(nil)
    st.zone = "m1454"
    Hub.showOnMap = function() return false, "Made-up refusal." end
    local printed = nil
    local realPrint = NS.print
    NS.print = function(x) printed = x end
    bx.b.scripts.OnClick(bx.b, "LeftButton")
    NS.print = realPrint
    ok(printed == "Made-up refusal." and Hub.selected() == nil, "7b: the map refuses: said in chat, nobody picked")
    Hub.showOnMap = realShow
    st.zone = ZONE
    Hub.select(nil)
    TI.paint(body, { zone = ZONE })
  end
end

-- 7. presses --------------------------------------------------------------------------------------------------------
local function press(button) goes = {} inserted = {} w1.b:GetScript("OnClick")(w1.b, button or "LeftButton") end
press()
eq(#goes, 1, "7: a click opens one page") eq(goes[1] and goes[1].kind, "item", "7: an item's page")
eq(goes[1] and goes[1].id, firstId, "7: of that item")
press("RightButton")
eq(#goes, 0, "7: the right button opens no page (it opens the wiki menu, M1-096)")
shift, chatBox = true, newChatBox()
press()
eq(#inserted, 1, "7: Shift with the chat box open: the link put in the box")
eq(inserted[1], select(2, itemInfo(firstId)), "7: the game's own link (GetItemInfo's second value)")
eq(#goes, 0, "7: and no page opened")
-- (M1-086 review M1) every layout of the chat calls x every answer of the insert: the code must be right whichever the
-- game has. Layouts: the table only (assumed Forever), the old globals only, both, neither. Answers: true, nil after
-- inserting, an error after inserting (the link went in: no page, M2), false and an error before inserting (the page).
local function layout(which)
  _G.ChatFrameUtil = (which == "new" or which == "both") and CFU or nil
  if which == "old" or which == "both" then
    _G.ChatEdit_GetActiveWindow, _G.ChatEdit_InsertLink = function() return chatBox end, gameInsert
  else
    _G.ChatEdit_GetActiveWindow, _G.ChatEdit_InsertLink = nil, nil
  end
end
local WANT = { ok = "link", silent = "link", errorAfter = "link", ["false"] = "page", error = "page" }
for _, which in ipairs({ "new", "old", "both", "neither" }) do
  layout(which)
  for _, mode in ipairs({ "ok", "silent", "errorAfter", "false", "error" }) do
    insertMode, shift, chatBox = mode, true, newChatBox()
    press()
    local want = which == "neither" and "page" or WANT[mode]
    local got = (#inserted == 1 and #goes == 0) and "link" or ((#inserted == 0 and #goes == 1) and "page" or
      ("inserted " .. #inserted .. ", pages " .. #goes))
    eq(got, want, "7: chat calls " .. which .. ", insert answers " .. mode)
  end
end
layout("new")
insertMode = "ok"
-- (M2) the probe after a nil answer that did insert: says so, and that the text grew
insertMode, chatBox = "silent", newChatBox()
press()
ok(tostring(TI.chat) == "inserted", "7: nil answer, link in the box: the tab counts it inserted (" .. tostring(TI.chat) .. ")")
ok(NS.Game.chatLinkDebug():find("text grew: yes", 1, true), "7: the read-out says the text grew")
-- a box whose text cannot be read: no evidence, so a nil answer is not believed (the page; the read-out says so)
chatBox = { text = "" }
press()
eq(#goes, 1, "7: nil answer, the box's text unreadable: the page (no evidence the link went in)")
ok(NS.Game.chatLinkDebug():find("text grew: not readable", 1, true), "7: the read-out says the text was not readable")
insertMode = "false" chatBox = newChatBox()
press()
eq(#goes, 1, "7: refused (false, not in the box): what a click does")
ok(NS.Game.chatLinkDebug():find("text grew: no", 1, true), "7: the read-out says the text did not grow")
insertMode, chatBox = "ok", nil
press()
eq(#inserted, 0, "7: no chat box: nothing inserted, no box opened") eq(#goes, 1, "7: what a click does")
-- (L6) the modifier is the game's rule: Shift held but the link modifier rebound -> a click; IsModifiedClick missing ->
-- Shift decides
modifier, shift, chatBox = "other", true, newChatBox()
press()
eq(#inserted, 0, "7: Shift held, the link modifier rebound elsewhere: no link") eq(#goes, 1, "7: the page")
modifier = "shift"
local imc = _G.IsModifiedClick
_G.IsModifiedClick = nil
press()
eq(#inserted, 1, "7: no IsModifiedClick in the client: Shift decides (link)")
ok(NS.Game.chatLinkDebug():find("modifier IsShiftKeyDown=true", 1, true), "7: the read-out names IsShiftKeyDown")
_G.IsModifiedClick = imc
shift, chatBox = false, newChatBox()
press()
eq(#inserted, 0, "7: no shift: nothing inserted") eq(#goes, 1, "7: a click")
-- (M1-086) the read-out: one plain line; a plain click after a shift-click does not overwrite it (L3)
local G = NS.Game
shift, chatBox = true, newChatBox()
press()
shift = false
press()
local line = G.chatLinkDebug()
ok(type(line) == "string" and not line:find("\n", 1, true), "7: the read-out is one line: " .. tostring(line))
ok(line:find("modifier IsModifiedClick=true", 1, true) and line:find("active box a box (ChatFrameUtil.GetActiveWindow)", 1, true)
  and line:find("result inserted", 1, true), "7: it says the modifier, the box and the result: " .. tostring(line))
ok(line:find("plain clicks since: 1 (modifier read IsModifiedClick=false)", 1, true),
  "7: a later plain click is counted, not written over the shift-click: " .. tostring(line))
ok(not line:find("|H", 1, true), "7: the read-out holds no link and no chat text")
-- (M1-086) an item the client has not loaded: the page this time, the load asked for, the next shift-click links it;
-- a plain click on it asks nothing (I1)
local loadAsks = {}
local reqWas = _G.C_Item.RequestLoadItemDataByID
_G.C_Item.RequestLoadItemDataByID = function(id) loadAsks[#loadAsks + 1] = id end
late[firstId] = true
shift, chatBox = false, newChatBox()
press()
eq(#loadAsks, 0, "7: a plain click on an item not loaded asks the game nothing")
shift = true
press()
eq(#inserted, 0, "7: an item not loaded yet: nothing inserted") eq(#goes, 1, "7: its page opens")
eq(loadAsks[1], firstId, "7: and the game is asked to load it")
ok(G.chatLinkDebug():find("item info no link", 1, true), "7: the read-out says the item had no link")
late[firstId] = nil
press()
eq(#inserted, 1, "7: once it has loaded, the next shift-click links it") eq(#goes, 0, "7: no page")
_G.C_Item.RequestLoadItemDataByID = reqWas
_G.ChatFrameUtil = CFU
shift, chatBox = false, nil

-- 8. chips ----------------------------------------------------------------------------------------------------------
local function chipW(key, list)
  for _, c in ipairs(list) do if c.key == key then return c end end
end
local function pressChipKey(key, out)
  local list = out and rec.offs or rec.chips
  local c = chipW(key, list)
  if not c then return false end
  c.b:GetScript("OnClick")(c.b)
  return true
end
local kindKey = m.chips[3] and m.chips[3].key or m.chips[2].key
local v0 = T.visits
ok(pressChipKey(kindKey), "8: a kind's chip is there to press (" .. kindKey .. ")")
bv = TI.view(body)
local others = 0
for i = 1, #bv.rows do local r = T.model(job).rows[i] if r.cat ~= kindKey then others = others + 1 end end
eq(others, 0, "8: only that kind is listed")
ok(T.visits - v0 <= #job.tab.cats[kindKey], "8: the press looked at no more rows than that kind holds (" .. (T.visits - v0) .. ")")
eq(bv.total, chipW(kindKey, m.chips).n, "8: as many rows as its chip says")
eq(labelOf(), "Items " .. m.shown, "8: the label stays All's number")
local onChip
for _, c in ipairs(bv.chips) do if c.on then onChip = c.key end end
eq(onChip, kindKey, "8: that chip is drawn chosen")
pressChipKey("all")
local g = m.offs[1]
ok(g ~= nil and pressChipKey(g.key, true), "8: a left-out group is there to press")
bv = TI.view(body)
eq(bv.total, m.shown + g.n, "8: it adds exactly its rows")
eq(labelOf(), "Items " .. (m.shown + g.n), "8: and the label grows by its count")
ok(bv.offs[1].on, "8: the group is drawn on")
pressChipKey(g.key, true)
eq(TI.view(body).total, m.shown, "8: pressed again: back")
-- World drops pressed (MF2): its rows listed with a DROP box saying "world drop"
ok(pressChipKey("world", true), "8: the World drops box is there to press")
bv = TI.view(body)
eq(bv.total, m.shown + 21, "8: it lists Undercity's 21 world drops")
local worldRows, worldWords, worldSeen = 0, 0, {}
TI.scroll(body, -10000)
for _ = 1, 200 do
  bv = TI.view(body)
  for _, r in ipairs(bv.rows) do
    if tostring(r.who):find("^world drop") and not worldSeen[r.id] then
      worldSeen[r.id] = true
      worldRows = worldRows + 1
      if r.chip == "DROP" then worldWords = worldWords + 1 end
    end
  end
  if bv.first + bv.fit >= bv.total then break end
  TI.scroll(body, bv.fit)
end
eq(worldRows, 21, "8: each says \"world drop\"") eq(worldWords, 21, "8: in a DROP box")
pressChipKey("world", true)
TI.scroll(body, -10000)
-- same-named rows (SI2): every group on, the tag drawn after the name, hung from the name, never cut
for _, o2 in ipairs(m.offs) do pressChipKey(o2.key, true) end
local tagged, tagShown, twins = 0, 0, 0
local seenWords = {}
for _ = 1, 400 do
  bv = TI.view(body)
  for i, r in ipairs(bv.rows) do
    local words = tostring(r.name) .. (r.tag and (" (" .. r.tag .. ")") or "")
    if seenWords[words] and seenWords[words] ~= r.id then twins = twins + 1 end
    local again = seenWords[words] == r.id           -- the last page overlaps the one before it
    seenWords[words] = r.id
    if r.tag and not again then
      tagged = tagged + 1
      local w = rec.rows[i]
      if w.tag.shown and w.tag.text == "(" .. r.tag .. ")" then tagShown = tagShown + 1 end
    end
  end
  if bv.first + bv.fit >= bv.total then break end
  TI.scroll(body, bv.fit)
end
ok(tagged > 0, "8: Undercity has same-named rows (" .. tagged .. ")")
eq(tagShown, tagged, "8: each drawn with its tag in brackets")
eq(twins, 0, "8: no two rows drawn under the same words")
for _, o2 in ipairs(m.offs) do pressChipKey(o2.key, true) end
TI.scroll(body, -10000)

-- 9. a zone not known to be in Forever; hidden --------------------------------------------------------------------------
local PD = NS.WikiPlaceData
local realHidden = PD.hidden
PD.hidden = function(key) if key == ZONE then return true end return realHidden(key) end
TI.paint(body, { zone = ZONE })
eq(TI.view(body).message, T.WORDS.hidden, "9: a zone not known to be in Forever says so")
eq(B.count(ctx), nil, "9: and puts no number on the label")
PD.hidden = realHidden
HS.paint(frame)
Hub.setTab("take")
HS.paint(frame)
eq(TI.view(body).live, false, "9: another tab shown: the body is hidden")
local bjob = HZ.start(1413)
while bjob.step() do end
local barFirst = T.model(bjob).rows[1].id
late[barFirst] = true
TI.paint(body, { zone = "m1413" }) TI.hide(body)
late[barFirst] = nil
local ar0 = TI.view(body).arrived or 0
for _, l in ipairs(loadFns) do if l.id == barFirst then l.fn() end end
eq(TI.view(body).arrived or 0, ar0, "9: an item arriving while hidden paints nothing")

-- the tab's own: the wiki menu's rows (M1-096: a right-click opens it) rightly carry HIGHLIGHT textures, the popup rule
local ownHl, wmf = 0, NS.WikiMenu and NS.WikiMenu.view().menuFrame
for _, f in ipairs(hlOwners) do if not (wmf and (f == wmf or f.parent == wmf)) then ownHl = ownHl + 1 end end
eq(ownHl, 0, "no HIGHLIGHT texture made by the tab (" .. (highlights - ownHl) .. " on the wiki menu's rows)")
eq(caughtN, 0, "nothing caught")
Hub.go = realGo
NS.caught = realCaught
HZ.reset()
finish()
