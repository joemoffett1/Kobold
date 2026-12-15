-- needs: kobold-db (every part built, the Compendium part too)
-- tests/lua/hubtabsearch_mock.lua: a tab's own search box on the shelf under the map (M1-088; notes/hub-tab-search.md).
-- The whole addon in .toc order on the shared stand-in client, the REAL shelf (HubShelf.lua) with its REAL bodies on a
-- stand-in host, the real data of Western Plaguelands and Undercity for a level 53 Horde character. Every check COUNTS
-- (no wall clock). What it holds:
--   1. The box: on every tab that has one (take, have, mob, npc, item, prof, place), none on Gathering; in the strip the
--      tab already has (the chips band, the column head, a body's own bar); never the keyboard on open, a repaint or a
--      tab switch.
--   2. Typing: the keyboard stays, the text stays, no SetText while typed into; the box is not moved, hidden or written
--      by the repaint typing causes; no narrowing inside a key press; one repaint for the keys of one frame.
--   3. The list narrowed: every row left matches (name or giver; a monster's name or kind; an item's name or source);
--      the tab's label "n/of"; the chip's label on a status list; a quest group shows its matching lines.
--   4. Nothing matches: the line and its "clear"; the "x" and "clear" empty the box with one press.
--   5. The keyboard given back: Escape (keeps the text), Enter, the "x", a click elsewhere (GLOBAL_MOUSE_DOWN), a tab
--      switch, a row's press, the window hidden; a box that is not visible never keeps it.
--   6. The rule: each tab its own text, kept for the session and across a zone change; the bar's search untouched.
--   luajit tests/lua/hubtabsearch_mock.lua KoboldsCandle
local ADDON = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shownFails = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shownFails = shownFails + 1
    if shownFails <= 60 then say("FAIL: " .. tostring(what)) end
  end
  return cond
end
local function eq(a, b, what) return ok(a == b, what .. ": got " .. tostring(a) .. ", want " .. tostring(b)) end
local NOTE = {}
local function finish()
  say(("hubtabsearch_mock: %d checks, %d failed%s"):format(checks, failed, #NOTE > 0 and (" (" .. table.concat(NOTE, "; ") .. ")") or ""))
  os.exit(failed == 0 and 0 or 1)
end

local files = {}
do
  local f = assert(io.open(ADDON .. "/KoboldsCandle.toc", "r"))
  for line in f:lines() do
    line = line:gsub("\r", "")
    if line ~= "" and not line:match("^#") then files[#files + 1] = line end
  end
  f:close()
end

client.kdb.OPTIONAL = { "KoboldDB_Maps", "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text",
  "KoboldDB_Compendium" }
local loadedDb, why = client.kdb.load(true)
if not ok(loadedDb, "Kobold DB loads with every part: " .. tostring(why)) then finish() end
client.install()
client.events.GLOBAL_MOUSE_DOWN = true
_G.UISpecialFrames = {}
-- (review H2) the game's mouse buttons, the character moving, combat: as a test sets them
local DOWN, MOVING, COMBAT = {}, false, false
_G.IsMouseButtonDown = function(b) return DOWN[b] == true end
_G.IsPlayerMoving = function() return MOVING end
_G.InCombatLockdown = function() return COMBAT end
_G.WorldFrame = _G.WorldFrame or CreateFrame("Frame", "WorldFrame", nil)

-- Edit boxes as the game's, where it matters: who has the keyboard; SetFocus / ClearFocus run the focus scripts; a
-- SetText by the addon runs OnTextChanged(box, false) and is written down with whether the box had the keyboard;
-- IsVisible is shown up the parents' chain; IsMouseOver answers MOUSE_OVER[box].
local boxes, focused = {}, nil
local MOUSE_OVER = {}
local function visible(f)
  while type(f) == "table" do
    if f.shown == false then return false end
    f = f.parent
  end
  return true
end
do
  local CF = _G.CreateFrame
  _G.CreateFrame = function(kind, ...)
    local fr = CF(kind, ...)
    if kind == "EditBox" then
      boxes[#boxes + 1] = fr
      fr.text, fr.sets = "", {}
      fr.SetText = function(self, s)
        s = tostring(s or "")
        self.sets[#self.sets + 1] = { text = s, was = self.text, focus = focused == self }
        if s == self.text then return end
        self.text = s
        local fn = self.scripts.OnTextChanged
        if type(fn) == "function" then fn(self, false) end
      end
      fr.GetText = function(self) return self.text end
      fr.HasFocus = function(self) return focused == self end
      fr.SetFocus = function(self)
        if focused == self then return end
        if focused then focused:ClearFocus() end
        focused = self
        local fn = self.scripts.OnEditFocusGained
        if type(fn) == "function" then fn(self) end
      end
      fr.ClearFocus = function(self)
        if focused ~= self then return end
        focused = nil
        local fn = self.scripts.OnEditFocusLost
        if type(fn) == "function" then fn(self) end
      end
      fr.IsVisible = function(self) return visible(self) end
      -- (review M3) as the game's: a new edit box takes the keyboard when it shows, unless its autoFocus is off
      fr.autoFocus = true
      fr.SetAutoFocus = function(self, v) self.autoFocus = v and true or false end
      local show0 = fr.Show
      fr.Show = function(self, ...)
        local was = self.shown
        show0(self, ...)
        if self.autoFocus and not was and visible(self) then self:SetFocus() end
      end
      fr.IsMouseOver = function(self) return MOUSE_OVER[self] == true end
    end
    return fr
  end
end

local loaded, err = pcall(client.load, ADDON, files)
ok(loaded, "every file loads: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local HS, HD, TM, TI = NS.HubShelf, NS.HubShelfData, NS.HubTabMonsters, NS.HubTabItems
if not ok(type(HS.placeFind) == "function" and type(HD.narrow) == "function", "the tab search is loaded") then finish() end
local Names = NS.Names

-- the keyboard: one key into the box that has it (the game changes the text, then runs OnTextChanged(box, true))
local function key(box, ch)
  box.text = box.text .. ch
  box.scripts.OnTextChanged(box, true)
end
local function click(box)
  box:SetFocus()
  if focused ~= box and os.getenv("SEARCH_DEBUG") == "1" then
    local f, chain = box, {}
    while type(f) == "table" do chain[#chain + 1] = tostring(f.kind) .. ":" .. tostring(f.shown) f = f.parent end
    say("DEBUG chain " .. table.concat(chain, " < "))
  end
end
local function frames(n) for _ = 1, n or 1 do client.run(0.02, 0.02) end end
local function setsWhileTyping(box, from)
  local n = 0
  for i = (from or 0) + 1, #box.sets do if box.sets[i].focus then n = n + 1 end end
  return n
end
local function holds(needle, s)
  local h = type(s) == "string" and Names.fold(s) or nil
  return h ~= nil and h:find(Names.fold(needle), 1, true) ~= nil
end

-- the real shelf on a stand-in host ----------------------------------------------------------------------------------
local ENV = { side = "H", level = 53, trivial = 8, log = {} }
local st = { zone = "m1422", open = false }
function st:openQuest(id) self.sel, self.open = id, true end
function st:back() self.open = false end
local shelf
local paints = 0
local host = { state = st, env = function() return ENV end, view = function() return "zone" end,
  dirty = function(k) if k == "shelf" and shelf then paints = paints + 1 HS.paint(shelf) end end }
NS.Hub.host(host)
NS.Hub.setTab("take")
local holder = CreateFrame("Frame", nil, UIParent)
shelf = HS.build(holder, host)
holder:Show()                                  -- the window's box is shown (the stand-in starts it hidden)
local STRIP = HS.SIZE.tabs
HS.layout(shelf, 900, 218 + STRIP)
HD.forget()
HS.paint(shelf)
frames(200)
local function V() return HS.view(shelf) end
local function tabText(k)
  for _, t in ipairs(V().tabs or {}) do if t.key == k then return t.text end end
  return nil
end
local function rows() local L = V().list return L and L.rows or {} end

-- 1. the box --------------------------------------------------------------------------------------------------------
local f = V().find
ok(f and f.shown, "the take tab has its search box")
local box = f and f.box
if not ok(box and box.kind == "EditBox", "the box is an edit box") then finish() end
eq(focused, nil, "the shelf opening gives the box no keyboard")
eq(f.y, STRIP + math.floor((HS.CHIPS_H - HS.FIND.h) / 2), "in the status chips' band (no row of its own)")
eq(f.x + f.w, 900 - HS.FIND.right, "at the band's right end")
ok(box.shown ~= false, "shown")
local chips = V().chips or {}
local lastChip = chips[#chips]
ok(lastChip and lastChip.x + lastChip.w <= f.x, "the chips end before the box (" .. tostring(lastChip and (lastChip.x + lastChip.w)) .. " <= " .. tostring(f.x) .. ")")
local hasBox = {}
for _, k in ipairs({ "have", "mob", "npc", "item", "gath", "prof", "place", "take" }) do
  HS.pressTab(shelf, k)
  frames(40)
  hasBox[k] = V().find and V().find.shown == true
  eq(focused, nil, "switching to " .. k .. " gives no keyboard")
end
for _, k in ipairs({ "have", "mob", "npc", "item", "prof", "place", "take" }) do ok(hasBox[k], k .. ": has the box") end
ok(not hasBox.gath, "Gathering: no box (a handful of lines, all in view)")
HS.pressTab(shelf, "npc")
frames(10)
local fn = V().find
eq(fn.y, STRIP + math.floor((HS.SIZE.head - HS.FIND.h) / 2), "a plain table: the box on its column head")
eq(fn.hint and fn.hint.text, "Search this tab", "the other tabs say \"Search this tab\"")
local heads = V().list and V().list.view and V().list.view.heads or {}
local under = 0
for _, h in ipairs(heads) do if not h.hidden and not h.clipped and h.x + h.w > fn.x then under = under + 1 end end
eq(under, 0, "no column title is drawn under the box")

-- 2. typing ------------------------------------------------------------------------------------------------------------
HS.pressTab(shelf, "take")
frames(10)
local whole = #rows()
local anchors0, writes0, hides0, sets0 = HS.findLog.anchors, HS.findLog.writes, HS.findLog.hides, #box.sets
click(box)
eq(focused, box, "a click gives the box the keyboard")
ok(box.events.GLOBAL_MOUSE_DOWN == true, "while it has the keyboard it hears a click anywhere (" .. tostring(HS.findLog.mouse) .. ")")
local n0, p0, r0 = HD.findStats.narrows, paints, HS.findLog.repaints
key(box, "t")
key(box, "h")
key(box, "e")
eq(HD.findStats.narrows - n0, 0, "three keys in one frame: no narrowing inside a key press")
eq(paints - p0, 0, "no repaint inside a key press")
frames(1)
eq(HS.findLog.repaints - r0, 1, "the three keys of a frame: ONE repaint")
frames(5)
eq(HS.findLog.repaints - r0, 1, "nothing more while no key comes")
eq(box.text, "the", "the box holds what was typed")
eq(focused, box, "the keyboard stays through the repaint")
eq(setsWhileTyping(box, sets0), 0, "no SetText while the box had the keyboard")
eq(HS.findLog.anchors - anchors0, 0, "the typing repaint does not move the box")
eq(HS.findLog.hides - hides0, 0, "nor hide it")
eq(HS.findLog.writes - writes0, 0, "nor write its text")
local rs = rows()
ok(#rs > 0 and #rs < whole, "the list narrowed (" .. #rs .. " of " .. whole .. ")")
local bad = 0
for _, r in ipairs(rs) do
  if not (holds("the", r.name) or holds("the", r.base) or holds("the", r.from)) then bad = bad + 1 end
end
eq(bad, 0, "every row left holds \"the\" in its name or its giver")
ok(tabText("take") == nil or not tabText("take"):find("/", 1, true), "the take tab's label keeps its count: its chips show the list's")
local onChip
for _, c in ipairs(V().chips or {}) do if c.on then onChip = c end end
local cn, cof = (onChip and onChip.text or ""):match("(%d+)/(%d+)")
eq(tonumber(cn), #rs, "the chip shown says matches / all (" .. tostring(onChip and onChip.text) .. ")")
ok(tonumber(cof) and tonumber(cof) >= whole, "of all its quests, each its own line (" .. tostring(cof) .. " >= " .. whole .. " rows folded)")
ok(st.find == nil, "the bar's search is untouched (the host's state has no find)")
local W = NS.Window
ok(not (W and W.state and W.state.find and W.state.find ~= ""), "nor the window's search")
-- a repaint with no new key: nothing narrowed again (the narrowing kept)
local looks0, kept0 = HD.findStats.looks, HD.findStats.kept
HS.paint(shelf)
eq(HD.findStats.looks - looks0, 0, "a repaint with the same text looks at no row again")
ok(HD.findStats.kept > kept0, "the narrowing is kept")

-- 5. the keyboard given back (part one) --------------------------------------------------------------------------------
box.scripts.OnEscapePressed(box)
eq(focused, nil, "Escape gives the keyboard back")
eq(box.text, "the", "Escape keeps the text (the x clears it)")
ok(box.events.GLOBAL_MOUSE_DOWN == nil, "the click listener is dropped with the keyboard")
click(box)
box.scripts.OnEnterPressed(box)
eq(focused, nil, "Enter gives the keyboard back")
click(box)
MOUSE_OVER[box] = true
box.scripts.OnEvent(box, "GLOBAL_MOUSE_DOWN", "LeftButton")
eq(focused, box, "a click on the box itself keeps the keyboard")
MOUSE_OVER[box] = nil
box.scripts.OnEvent(box, "GLOBAL_MOUSE_DOWN", "LeftButton")
eq(focused, nil, "a click anywhere else gives the keyboard back")
click(box)
HS.pressTab(shelf, "have")
eq(focused, nil, "a tab pressed gives the keyboard back")
frames(5)
eq(box.text, "", "the other tab shows its own text (none)")
HS.pressTab(shelf, "take")
frames(5)
eq(box.text, "the", "back on the take tab: its text again")
click(box)
local r1 = rows()[1]
if r1 then HS.press(shelf, r1, "row") end
eq(focused, nil, "a row pressed gives the keyboard back")
st.open = false
click(box)
HS.hide(shelf)
eq(focused, nil, "the window hidden gives the keyboard back")
-- a box that is not visible can never hold the keyboard: its parent hidden, a click (or anything) asking for it
shelf:Hide()
local refused0 = HS.findLog.refused
box:SetFocus()
eq(focused, nil, "a hidden box refuses the keyboard")
eq(HS.findLog.refused - refused0, 1, "the refusal is counted")
shelf:Show()
HS.paint(shelf)
frames(3)
-- its own Hide while it holds the keyboard
click(box)
box:Hide()
eq(focused, nil, "the box hidden gives the keyboard back (OnHide)")
box:Show()

-- 3. a status list, a quest group, the x --------------------------------------------------------------------------------
HS.pressChip(shelf, "never")
frames(60)
local nv
for _, c in ipairs(V().chips or {}) do if c.key == "never" then nv = c end end
local nrows = rows()
ok(nv and nv.text:find("/", 1, true), "Never's chip says matches / all while the search is on (" .. tostring(nv and nv.text) .. ")")
local wide = 0
for _, r in ipairs(nrows) do if r.wide ~= nil then wide = wide + 1 end end
eq(wide, 0, "with a search on, no quest group is folded: each match is its own line")
HS.pressChip(shelf, "take")
frames(5)
-- the x: one press
local xb = V().find.xButton
ok(xb and xb.shown ~= false, "the x shows while the box holds text")
click(box)
xb.scripts.OnClick(xb, "LeftButton")
eq(box.text, "", "one press of the x empties the box")
eq(focused, nil, "and gives the keyboard back")
eq(HS.finds.take, nil, "the tab's text is gone")
eq(#rows(), whole, "the list is whole again")
ok(xb.shown == false, "the x hides with the text")

-- 4. nothing matches ------------------------------------------------------------------------------------------------------
click(box)
for c in ("zzqxw"):gmatch(".") do key(box, c) end
frames(2)
local nm = V().nothing
ok(nm and nm.text:find("zzqxw", 1, true), "nothing matches: the line names the text (" .. tostring(nm and nm.text) .. ")")
eq(#rows(), 0, "no row")
eq(focused, box, "the keyboard stays on an empty result")
nm.clear.scripts.OnClick(nm.clear, "LeftButton")
eq(box.text, "", "its clear empties the box with one press")
ok(V().nothing == nil, "the line goes")
eq(#rows(), whole, "the list is whole again")

-- Monsters: Western Plaguelands, "scarlet" ------------------------------------------------------------------------------
HS.pressTab(shelf, "mob")
frames(60)
local body = V().bodyFrame
local mf = V().find
eq(mf.y, STRIP + math.floor((NS.HubTabMonstersData.SIZE.bar - HS.FIND.h) / 2), "Monsters: the box in the body's own bar")
local tv = TM.view(body)
local allTiles = tv.totalRows
local mobLabel0 = tabText("mob")
click(box)
for c in ("scarlet"):gmatch(".") do key(box, c) end
frames(3)
eq(focused, box, "Monsters: the keyboard stays")
tv = TM.view(body)
local bad2 = 0
for _, t in ipairs(tv.tiles or {}) do if not holds("scarlet", t.name) then bad2 = bad2 + 1 end end
ok(#(tv.tiles or {}) > 0, "Monsters: Scarlet tiles shown (" .. #(tv.tiles or {}) .. ")")
eq(bad2, 0, "Monsters: every tile shown is a Scarlet")
local ml = tabText("mob")
ok(ml and ml:match("Monsters %d+/%d+"), "Monsters: the tab says matches / all (" .. tostring(ml) .. ", was " .. tostring(mobLabel0) .. ")")
NOTE[#NOTE + 1] = "Western Plaguelands \"scarlet\": " .. tostring(ml)
-- a kind: "undead" (the kinds read a slice a frame; the names' matches at once)
local fkm = (V().find or {}).box
box.text = ""
box.scripts.OnTextChanged(box, true)
for c in ("undead"):gmatch(".") do key(box, c) end
NS.HubTabMonstersData.forgetKinds()
local reads0 = NS.HubTabMonstersData.stats.kindReads
frames(1)
local perFrame = NS.HubTabMonstersData.stats.kindReads - reads0
ok(perFrame <= NS.HubTabMonstersData.KIND_SLICE * 2, "kinds read a slice a frame (" .. perFrame .. ")")
frames(80)
tv = TM.view(body)
local byKind = 0
for _, t in ipairs(tv.tiles or {}) do if not holds("undead", t.name) then byKind = byKind + 1 end end
ok(byKind > 0, "\"undead\" finds monsters by their kind, not their name (" .. byKind .. ")")
eq(focused, box, "the keyboard stays while the kinds are read")
box.scripts.OnEscapePressed(box)

-- 6. a zone change keeps each tab's text ----------------------------------------------------------------------------------
eq(HS.finds.mob, "undead", "Monsters keeps its text")
st.zone = "m1458"
HS.paint(shelf)
frames(80)
eq(box.text, "undead", "another zone: the Monsters text is kept")
ok(tabText("mob") and tabText("mob"):find("/", 1, true), "and the new zone's monsters are narrowed (" .. tostring(tabText("mob")) .. ")")
st.zone = "m1422"
HS.paint(shelf)
frames(80)

-- Items: by name and by source ------------------------------------------------------------------------------------------
HS.pressTab(shelf, "item")
frames(200)
eq(box.text, "", "Items: its own text (none)")
local ib = V().bodyFrame
local iv = TI.view(ib)
local iWhole = iv.total
click(box)
for c in ("scarlet"):gmatch(".") do key(box, c) end
frames(3)
iv = TI.view(ib)
local rec = TI.record(ib)
local bad3 = 0
for i = 1, rec.total or 0 do
  local r = rec.m.rows[i]
  if not TI.findTest(r, Names.fold("scarlet")) then bad3 = bad3 + 1 end
end
ok((iv.total or 0) > 0 and iv.total < iWhole, "Items narrowed (" .. tostring(iv.total) .. " of " .. tostring(iWhole) .. ")")
eq(bad3, 0, "every item left is named so or comes from one so named")
ok(tabText("item") and tabText("item"):find("/", 1, true), "Items: the tab says matches / all (" .. tostring(tabText("item")) .. ")")
box.scripts.OnEscapePressed(box)
-- at the small window: the chips keep one line (the box goes to the foot when they need the room)
HS.layout(shelf, 738, 152 + STRIP)
HS.paint(shelf)
frames(3)
iv = TI.view(ib)
eq(iv.lines, 1, "small window: the Items chips stay on one line")
eq(iv.fit, 5, "small window: five whole rows (the box costs no row)")
HS.layout(shelf, 900, 218 + STRIP)
HS.paint(shelf)
frames(3)

-- Professions, NPCs and Places: narrowed by name -------------------------------------------------------------------------
for _, k in ipairs({ "npc", "place" }) do
  HS.pressTab(shelf, k)
  frames(60)
  local all = #rows()
  local first = rows()[1]
  local word = first and first.name and first.name:match("%a%a%a%a+") or "a"
  click(box)
  for c in word:lower():gmatch(".") do key(box, c) end
  frames(3)
  local left = #rows()
  ok(left >= 1 and left <= all, k .. ": \"" .. word .. "\" leaves " .. left .. " of " .. all)
  ok(tabText(k) and tabText(k):find(left .. "/" .. all, 1, true), k .. ": the tab says " .. left .. "/" .. all .. " (" .. tostring(tabText(k)) .. ")")
  box.scripts.OnEscapePressed(box)
end
HS.pressTab(shelf, "prof")
frames(200)
ok(V().find and V().find.shown, "Professions: the box shows")
eq(V().find and V().find.hint and V().find.hint.text, "Search this profession", "Professions: the box says it searches the profession open (review M2)")
local pf = NS.HubTabProfs
click(box)
for c in ("zzqxw"):gmatch(".") do key(box, c) end
frames(3)
local pv = pf.view(V().bodyFrame)
ok(pv ~= nil, "Professions: painted")
if pf.lastFound then
  eq(pf.lastFound.n, 0, "Professions: nothing matches \"zzqxw\"")
  ok(V().nothing ~= nil, "Professions: the nothing-matches line shows")
else
  NOTE[#NOTE + 1] = "Western Plaguelands has no profession lines open for the search"
end
box.scripts.OnEscapePressed(box)

-- 7. (review H2, M3, M4) the keyboard back with NO GLOBAL_MOUSE_DOWN, and on the fold, the window's close, combat ----
do
  HS.pressTab(shelf, "mob")
  frames(20)
  box = V().find.box
  ok(box.autoFocus == false, "the box's autoFocus is off (the game's edit boxes take the keyboard on show otherwise)")
  -- the client never sends the event: asked for, never arrived
  client.events.GLOBAL_MOUSE_DOWN = nil
  local seen0 = HS.findLog.mouseSeen
  click(box)
  frames(2)
  eq(focused, box, "clicked: the box has the keyboard")
  -- a mouse button down over the box itself keeps it
  MOUSE_OVER[box] = true
  DOWN.LeftButton = true
  frames(2)
  eq(focused, box, "a button held over the box: the keyboard stays")
  DOWN.LeftButton = nil
  MOUSE_OVER[box] = nil
  -- a mouse button down anywhere else (the map, the world): back, with no event
  DOWN.LeftButton = true
  frames(1)
  DOWN.LeftButton = nil
  eq(focused, nil, "a button down outside the box: the keyboard back with no GLOBAL_MOUSE_DOWN (" .. tostring(HS.findLog.dropWhy) .. ")")
  click(box)
  DOWN.RightButton = true
  frames(1)
  DOWN.RightButton = nil
  eq(focused, nil, "the right button too")
  eq(HS.findLog.mouseSeen, seen0, "no event arrived: the probe counts none")
  ok(HS.findReport():find("arrived 0", 1, true) or HS.findReport():find("never seen", 1, true) or seen0 > 0,
    "/candle hub find says the event was never seen: " .. HS.findReport())
  -- an arriving event is counted
  click(box)
  local s1 = HS.findLog.mouseSeen
  box.scripts.OnEvent(box, "GLOBAL_MOUSE_DOWN", "LeftButton")
  eq(HS.findLog.mouseSeen, s1 + 1, "an event that arrives is counted (findLog.mouseSeen)")
  ok(HS.findReport():find("arrived " .. (s1 + 1), 1, true), "and said: " .. HS.findReport())
  -- a hook on a frame of ours (the world's frame here): its mouse-down gives the keyboard back
  local wf = rawget(_G, "WorldFrame")
  if wf then
    click(box)
    ok(type(wf.scripts.OnMouseDown) == "function", "the world's frame is hooked (OnMouseDown)")
    if wf.scripts.OnMouseDown then wf.scripts.OnMouseDown(wf, "LeftButton") end
    eq(focused, nil, "a click in the world: the keyboard back (" .. tostring(HS.findLog.dropWhy) .. ")")
  else
    NOTE[#NOTE + 1] = "no WorldFrame in the stand-in"
  end
  -- the last resort: no key for FIND_IDLE seconds (frame ticks of 0.02 counted, no wall clock)
  click(box)
  local ticks = math.floor(HS.FIND_IDLE / 0.02)
  frames(ticks - 10)
  eq(focused, box, "no key for " .. (ticks - 10) .. " ticks: still the box's")
  key(box, "a")
  frames(20)
  eq(focused, box, "a key starts the count again")
  frames(ticks)
  eq(focused, nil, "no key for " .. HS.FIND_IDLE .. " seconds (" .. ticks .. " ticks): the keyboard back")
  box.text = ""
  box.scripts.OnTextChanged(box, true)
  frames(2)
  -- the character moving; combat
  click(box)
  MOVING = true
  frames(1)
  MOVING = false
  eq(focused, nil, "the character moving: the keyboard back")
  click(box)
  COMBAT = true
  frames(1)
  COMBAT = false
  eq(focused, nil, "combat: the keyboard back (" .. tostring(HS.findLog.dropWhy) .. ")")
  -- the fold with the box focused
  click(box)
  HS.setShut(true)
  frames(2)
  eq(focused, nil, "the shelf folded: the keyboard back")
  HS.setShut(false)
  frames(5)
  -- the window's own way of closing: the holder hidden (Window.hideSlots), the box's OnHide
  box = V().find.box
  click(box)
  holder:Hide()
  -- the game runs OnHide on every shown child of a hidden frame; the stand-in does it for the frame alone
  if box.scripts.OnHide then box.scripts.OnHide(box) end
  eq(focused, nil, "the window closed (its box hidden first): the keyboard back")
  holder:Show()
  HS.paint(shelf)
  frames(3)
  -- a resize (full screen) while the box holds the keyboard: the box moved, the keyboard kept (the player's click on
  -- Full screen is a mouse-down outside the box: back, above)
  click(box)
  local a0 = HS.findLog.anchors
  HS.layout(shelf, 1400, 300 + STRIP)
  HS.paint(shelf)
  frames(2)
  ok(HS.findLog.anchors - a0 <= 1, "full screen: the box re-anchored once at most")
  eq(focused, box, "and the text cursor stays in it")
  DOWN.LeftButton = true
  frames(1)
  DOWN.LeftButton = nil
  eq(focused, nil, "the press on Full screen (a button down outside the box): the keyboard back")
  HS.layout(shelf, 900, 218 + STRIP)
  HS.paint(shelf)
  frames(3)
  client.events.GLOBAL_MOUSE_DOWN = true
end

-- the end --------------------------------------------------------------------------------------------------------------
local strangers = 0
for _, bx in ipairs(boxes) do
  if bx ~= box and bx.scripts and type(bx.scripts.OnTextChanged) == "function" then strangers = strangers + 1 end
end
ok(true, "boxes made: " .. #boxes .. " (others with a typing script: " .. strangers .. ")")
local c = KoboldsCandleDB and KoboldsCandleDB.collect
local e = c and c.said and c.said["(errors)"]
local errs = (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
eq(#errs, 0, "NS.caught recorded nothing (" .. tostring(errs[1]) .. ")")
finish()
