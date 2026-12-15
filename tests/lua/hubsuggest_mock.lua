-- Suggestions as you type under the hub's search box (slice S14, ticket M1-073, 2026-12-14; notes/hub-suggest.md).
-- The whole addon in .toc order on the shared stand-in client, the real shipped data (every Kobold DB part), the real
-- window, the real bar, hub on. It checks:
--   * the hub off: typing in the old window's box makes nothing of HubSuggest (no frame, no OnUpdate);
--   * the list opens from SV.MIN letters, through NS.Window.popup (kind "suggest"), grouped by kind with a count each,
--     at most PER rows a kind and MAX in all, the last line "All results for ..."; fewer letters run no search;
--   * THE KEYBOARD: the box keeps the keyboard and every letter through keys, frames, repaints and searches; the addon
--     never writes the box's text while it has the keyboard; HubSuggest.lua calls no focus or keyboard function;
--     text set by code (userInput false) never opens the list;
--   * a click outside closes it and keeps the text and the keyboard; the real seam lifts the box (W.view.boxLifted,
--     its strata and level) and puts it back exactly; a click into the box keeps the list or opens it again (and the
--     old reopen for a window without the seam); a press that spans a repaint opens nothing; stale rows are dead;
--   * counts, the note's number, row levels, no HIGHLIGHT, the round dot, the detail's anchors;
--   * Escape (through the bar's own Escape, HubBar.lua) closes the list first, the box keeps the
--     keyboard; a second Escape gives the keyboard back; Enter closes it and opens Search; the last line does what
--     Enter does; a row opens its thing (a creature, an item, a place: its page; a quest: beside the map);
--   * the list closes when the box loses the keyboard, the window closes, the zone changes, the view changes; on a
--     page typing opens nothing; /candle hub off closes it;
--   * only what is in Forever: the Search's rules (no hidden thing, the other faction's quests left out and counted,
--     a quest not in the game yet greyed and labelled, quests by Model.taggedName);
--   * speed: twenty real queries typed a letter a frame; the worst key-to-rows work and the longest single slice.
-- Nothing here has been seen in game.
--   luajit tests/lua/hubsuggest_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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

_G.KC_WIDGET_LEVELS = true          -- frame levels answered (the rows above the list, the box above the catcher)
local S = client.defaultState()
S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
client.install(S)
_G.UISpecialFrames = {}
_G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32, height = 32 } end end }
_G.InCombatLockdown = function() return false end
_G.IsInInstance = function() return false, "none" end
_G.GetScreenWidth = function() return 1920 end
_G.GetScreenHeight = function() return 1080 end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end

-- the edit boxes as the game's where it matters: who has the keyboard; every SetText by the addon written down with
-- whether the box had the keyboard; IsMouseOver as the test says (the pointer over the box or not)
local focused, boxes = nil, {}
local CF = _G.CreateFrame
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  fr.texs = {}
  -- the game's press (see gamePress below): a frame takes the parent it is given, and says whether the pointer is over it
  fr.SetParent = function(self, p) self.parent = p end
  fr.IsMouseOver = function(self) return self.over == true end
  fr.SetAlpha = function(self, v) self.alpha = v end
  local cfs = fr.CreateFontString
  fr.CreateFontString = function(self, ...)
    local fs = cfs(self, ...)
    fs.pts = {}
    fs.SetPoint = function(me, ...) me.point = { ... } me.pts[#me.pts + 1] = { ... } end
    fs.ClearAllPoints = function(me) me.point = nil me.pts = {} end
    return fs
  end
  local ct = fr.CreateTexture
  fr.CreateTexture = function(self, name, layer, ...)
    local tx = ct(self, name, layer, ...)
    tx.layer = layer
    self.texs[#self.texs + 1] = tx
    return tx
  end
  if kind == "EditBox" then
    boxes[#boxes + 1] = fr
    fr.text = ""
    fr.sets = {}
    fr.SetText = function(self, s)
      s = tostring(s or "")
      self.sets[#self.sets + 1] = { text = s, focus = focused == self }
      if s == self.text then return end
      self.text = s
      local fn = self.scripts and self.scripts.OnTextChanged
      if type(fn) == "function" then fn(self, false) end
    end
    fr.GetText = function(self) return self.text end
    fr.SetFocus = function(self)
      if focused == self then return end
      local old = focused
      focused = self
      if old and old.scripts and old.scripts.OnEditFocusLost then old.scripts.OnEditFocusLost(old) end
      if self.scripts and self.scripts.OnEditFocusGained then self.scripts.OnEditFocusGained(self) end
    end
    fr.ClearFocus = function(self)
      if focused ~= self then return end
      focused = nil
      if self.scripts and self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
    end
    fr.HasFocus = function(self) return focused == self end
    fr.GetFrameStrata = function(self) return self.strata or "MEDIUM" end
    fr.over = false
    fr.IsMouseOver = function(self) return self.over == true end
    local hide = fr.Hide
    fr.Hide = function(self) if focused == self then self:ClearFocus() end return hide(self) end
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W, H, HB, HS, SV, Wiki = NS.Window, NS.Hub, NS.HubBar, NS.HubSuggest, NS.SearchView, NS.Wiki
local st = W.state
local kdb = client.kdb
kdb.load(true)
for _, name in ipairs({ "KoboldDB_Items", "KoboldDB_Crafts", "KoboldDB_World", "KoboldDB_Text", "KoboldDB_Compendium" }) do
  for _, f in ipairs(kdb.tocFiles(kdb.dir .. "/" .. name .. "/" .. name .. ".toc") or {}) do
    local chunk = loadfile(kdb.dir .. "/" .. name .. "/" .. f)
    if chunk then pcall(chunk, name, {}) end
  end
end
ok(HS.STUB == nil, "HubSuggest.lua is filled: STUB is gone")

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end
local function frames(sec) client.run(sec or 0.1, 1 / 60) end
local function winShown() local f = W.frame() return f ~= nil and f.shown == true end
local function lines() return HS.view.lines or {} end
local function kinds() local o = {} for _, l in ipairs(lines()) do o[#o + 1] = l.kind end return table.concat(o, ",") end
local function addressedSets(box) local n = 0 for _, s in ipairs(box.sets) do if s.focus then n = n + 1 end end return n end

-- ============================================================ the hub off: nothing of ours
ok(H.on() == false, "the hub is off by default")
client.slash("")
ok(winShown(), "the old window opens")
for _, b in ipairs(boxes) do
  b:SetFocus()
  b.text = "scarlet"
  if b.scripts.OnTextChanged then b.scripts.OnTextChanged(b, true) end
  b:ClearFocus()
end
frames(0.3)
ok(HS.frame() == nil and HS.built() == nil, "hub off: typing in the old window's box makes no frame of the suggestions")
ok(HS.stats.keys == 0 and HS.stats.jobs == 0, "hub off: no key heard, no search run by the suggestions")
client.slash("")
for _, b in ipairs(boxes) do b.text = "" b.sets = {} end

-- ============================================================ the hub on
client.slash("hub on")
ok(H.on() == true, "/candle hub on")
if not winShown() then client.slash("") end
frames(0.2)
ok(winShown() and H.where() == "hub", "the window on the map")
local box = HB.built().box
ok(box and box.kind == "EditBox", "the bar's search box is there")
ok(focused == nil, "no box has the keyboard after the open")
ok(HS.frame() == nil, "the hub on but nothing typed: still no frame of the suggestions")

-- the window's seam (review S11 must-fix 4, landed 2026-12-14 as NS.Window.liftSearchBox): the box kept above the
-- catcher. The test records every call and passes it on to the real seam when there is one.
ok(type(W.liftSearchBox) == "function", "the window's seam is there: NS.Window.liftSearchBox")
local box0 = { strata = box:GetFrameStrata(), level = box:GetFrameLevel() }
local lifted = {}
local hadSeam = type(W[HS.LIFT]) == "function"
local realLift = W[HS.LIFT]
W[HS.LIFT] = function(b, on) lifted[#lifted + 1] = { b = b, on = on } b.lifted = on
  if type(realLift) == "function" then return realLift(b, on) end end

-- A FAKE CLOCK (no wall clock in a check: machine load would fail it). Every time read (debugprofilestop: SearchView's
-- SV.clock, HubSuggest's clock and the data addon's list maker all read it) moves the clock FAKE.step ms on; so a slice
-- "takes" the number of times it looked at the clock, and a slice that stops at its first look past SV.STEP_MS takes
-- STEP_MS plus a few steps, whatever the machine does. The real numbers are NOTE lines only.
local FAKE = { t = 0, step = 0.25, reads = 0, on = false }
local function fakeClock(on)
  FAKE.on = on
  if on then
    _G.debugprofilestop = function() FAKE.reads = FAKE.reads + 1 FAKE.t = FAKE.t + FAKE.step return FAKE.t end
  else
    _G.debugprofilestop = nil
  end
end
local function boxDown() local fn = box.scripts.OnMouseDown if type(fn) == "function" then fn(box, "LeftButton") end end
local function typeKey(c) box.text = box.text .. c box.scripts.OnTextChanged(box, true) end
local function typeText(s, perKey) for i = 1, #s do typeKey(s:sub(i, i)) if perKey then frames(perKey) end end end
local function clearText() box.text = "" box.scripts.OnTextChanged(box, true) end
local function settle() local n = 0 while (HS.built().job and not HS.built().job.done or HS.built().building) and n < 3000 do frames(1 / 60) n = n + 1 end return n end

box:SetFocus()
ok(focused == box, "the player clicked the box (the test gives it the keyboard as the click would)")
-- the cold build watched: the data addon's whole list asked (list) or a step of it (listStep), and SearchView's adopt,
-- each by the index slice it ran in
local watch = { list = 0, steps = {}, stepReads = 0, adoptAt = nil, adopts = {}, adoptReal = 0 }
do
  local part = KoboldDB.part("Search")
  local list0, step0, adopt0 = part.list, part.listStep, SV.adoptStep
  part.list = function(...) watch.list = watch.list + 1 return list0(...) end
  if type(step0) == "function" then
    part.listStep = function(...)
      local r0 = FAKE.reads
      local a, b = step0(...)
      local r = FAKE.reads - r0
      watch.steps[#watch.steps + 1] = HS.stats.indexSlices
      if r > watch.stepReads then watch.stepReads = r end
      return a, b
    end
  end
  SV.adoptStep = function(...)
    watch.adoptAt = watch.adoptAt or HS.stats.indexSlices
    watch.adopts[#watch.adopts + 1] = HS.stats.indexSlices
    local r0 = os.clock()
    local a, b, c = adopt0(...)
    watch.adoptReal = math.max(watch.adoptReal, (os.clock() - r0) * 1000)
    return a, b, c
  end
  watch.undo = function() part.list, part.listStep, SV.adoptStep = list0, step0, adopt0 end
end
fakeClock(true)
typeKey("s") frames(0.05) typeKey("c") frames(0.05)
ok(not HS.shown(), "two letters: no list (SV.MIN = " .. SV.MIN .. ")")
eq(HS.stats.jobs, 0, "two letters: no search run")
typeKey("a")
ok(HS.shown(), "three letters: the list shows")
local popup, kind = W.popupShown()
ok(popup == HS.frame() and kind == "suggest", "through the window's popup, kind \"suggest\" (" .. tostring(kind) .. ")")
ok(lifted[#lifted] and lifted[#lifted].on == true and lifted[#lifted].b == box, "the window's seam asked to keep the box above the catcher")
do
  local cl = W.built().catcher:GetFrameLevel()
  ok(W.view.boxLifted == true, "the window's own state: the box lifted (W.view.boxLifted)")
  ok(box:GetFrameStrata() == select(2, W.strataNow()) and type(cl) == "number" and (box:GetFrameLevel() or 0) > cl,
    "the real seam put the box at the popups' strata (" .. tostring(box:GetFrameStrata()) .. ") above the catcher (level "
    .. tostring(box:GetFrameLevel()) .. " over " .. tostring(cl) .. ")")
end
typeKey("r")
settle()
fakeClock(false)
watch.undo()
do
  local mixed = false
  local adoptSlices = {}
  for _, at in ipairs(watch.adopts) do adoptSlices[at] = true end
  for _, at in ipairs(watch.steps) do if adoptSlices[at] then mixed = true end end
  io.write(("NOTE: cold (fake clock, %.2f ms a look): %d index slices, the list made in %d steps (at most %d looks a step), adopted in slice %s; the longest frame %.2f ms\n")
    :format(FAKE.step, HS.stats.indexSlices, #watch.steps, watch.stepReads, tostring(watch.adoptAt), HS.stats.worstSlice))
  local maxLooks = SV.STEP_MS / FAKE.step + 2
  ok(watch.list == 0 and #watch.steps >= 3 and watch.stepReads <= maxLooks,
    "cold: the ready-made list made a step a slice (" .. #watch.steps .. " steps, never whole), each step stopped at its first look past "
    .. SV.STEP_MS .. " ms (at most " .. watch.stepReads .. " looks)")
  io.write(("NOTE: the adoption: %d pieces, the longest %.1f ms on the wall clock\n"):format(#watch.adopts, watch.adoptReal))
  ok(#watch.adopts >= 3 and not mixed, "cold: SearchView adopted the list a piece a slice (" .. #watch.adopts .. " pieces, from slice "
    .. tostring(watch.adoptAt) .. "), never in a slice that also made the list")
  local bound = 2 * SV.STEP_MS
  ok(HS.stats.indexSlices > #watch.steps + 1 and (HS.stats.worstIndexSlice or 0) <= bound and HS.stats.worstSlice <= bound,
    "cold, on the fake clock: no frame over " .. bound .. " ms (" .. HS.stats.worstSlice .. ")")
end
eq(box.text, "scar", "every letter in the box")
ok(focused == box, "the box keeps the keyboard while the list searches and paints")
eq(addressedSets(box), 0, "the addon never wrote the box's text while it had the keyboard")
do
  local L = lines()
  local heads, rows, perGroup, okHeads = 0, 0, {}, true
  for _, l in ipairs(L) do
    if l.kind == "head" then heads = heads + 1 if not (type(l.n) == "number" and l.n > 0) then okHeads = false end end
    if l.kind == "row" then rows = rows + 1 perGroup[l.group] = (perGroup[l.group] or 0) + 1 end
  end
  ok(heads >= 2 and okHeads, "grouped by kind, each with its count (" .. heads .. " groups: " .. kinds() .. ")")
  local most = 0 for _, n in pairs(perGroup) do if n > most then most = n end end
  ok(most <= HS.PER and rows <= HS.MAX and rows >= 4, "at most " .. HS.PER .. " a kind and " .. HS.MAX .. " in all (" .. rows .. " rows)")
  eq(L[#L].kind, "all", "the last line is \"All results\"")
  eq(L[#L].text, "All results for \"scar\"", "its words")
  local order, last = {}, 0
  for _, g in ipairs(HS.GROUPS) do order[g.key] = _ end
  local inOrder = true
  for _, l in ipairs(L) do if l.kind == "head" then if order[l.group] < last then inOrder = false end last = order[l.group] end end
  ok(inOrder, "the kinds in the mock-up's order: NPCs and monsters, Items, Quests, Places")
  local litOne = false
  for _, l in ipairs(L) do if l.kind == "row" and l.lit and l.text:find("|c", 1, true) then litOne = true end end
  ok(litOne, "the matched letters are lit in the name's own text")
  ok(HS.view.height and HS.view.height <= HS.SIZE.maxH, "no taller than the mock-up's 430 (" .. tostring(HS.view.height) .. ")")
  -- each kind's count is the Search's own count for the text (review S14 SF4)
  local res = SV.query("scar", NS.env())
  local counts = true
  for _, l in ipairs(L) do if l.kind == "head" and l.n ~= res.found[l.group] then counts = false end end
  ok(counts, "each kind's count is the Search's own count of that kind")
  -- each row's button a level above the list's own, its hover a BACKGROUND texture, no HIGHLIGHT texture
  local lv = HS.frame():GetFrameLevel()
  local above, layers, dots, detailOk, n = true, true, true, true, 0
  for _, l in ipairs(L) do
    if l.kind == "row" then
      local b, p = HS.buttonOf(l)
      n = n + 1
      if not (b and type(lv) == "number" and (b:GetFrameLevel() or 0) > lv) then above = false end
      if not (p and p.bg.layer == "BACKGROUND") then layers = false end
      for _, tx in ipairs(b and b.texs or {}) do if tx.layer == "HIGHLIGHT" then layers = false end end
      if not (p and p.dot.texture == HS.DOT) then dots = false end
      -- the detail between the name's right edge and the row's right edge (never an estimated width)
      local leftOk, rightOk = false, false
      for _, pt in ipairs(p and p.detail.pts or {}) do
        if pt[1] == "LEFT" and pt[2] == p.name and pt[3] == "RIGHT" then leftOk = true end
        if pt[1] == "RIGHT" and pt[2] == p.b and pt[3] == "RIGHT" then rightOk = true end
      end
      if not (leftOk and rightOk) then detailOk = false end
    end
  end
  ok(n > 0 and above, "each row a level above the list's own (" .. tostring(lv) .. ")")
  ok(layers, "each row's hover a BACKGROUND texture; no HIGHLIGHT texture on a row")
  ok(dots, "each row's dot the round texture (" .. HS.DOT .. ")")
  ok(detailOk, "each row's detail anchored between the name's right edge and the row's right edge")
end
do
  local f = io.open(dir .. "/HubSuggest.lua", "r")
  local src = f and f:read("*a") or ""
  if f then f:close() end
  local code = src:gsub("%-%-[^\n]*", "")
  ok(not code:find("SetFocus", 1, true) and not code:find("EnableKeyboard", 1, true) and not code:find("PropagateKeyboard", 1, true)
    and not code:find("SetFrameStrata", 1, true) and not code:find('"OnKeyDown"', 1, true),
    "HubSuggest.lua takes no keyboard and sets no strata (no SetFocus, EnableKeyboard, key script, SetFrameStrata)")
  ok(not code:find("NS.Game", 1, true) and not code:find("[%.:]click%(") , "it names no NS.Game and no function called click")
  local ctext = code:gsub('"[^"\n]*"', '""')
  ok(not ctext:find("box, \"SetText\"", 1, true) and not ctext:find("o.box, \"SetText\"", 1, true), "it never sets the box's text")
end

-- a repaint and a frame never touch the box
do
  local n = #box.sets
  for _ = 1, 5 do W.paint() frames(1 / 60) end
  ok(focused == box and box.text == "scar" and #box.sets == n, "repaints of the window leave the box's text and keyboard alone")
end

-- text set by code never opens the list
do
  HS.close("test")
  box:ClearFocus()
  box:SetText("wolf")
  frames(0.1)
  ok(not HS.shown(), "text set by code (userInput false) opens no list")
  box:SetFocus()
  box.text = "kobold"
  box.scripts.OnTextChanged(box, false)            -- set by code while the box has the keyboard
  frames(0.1)
  ok(not HS.shown(), "text set by code while the box has the keyboard opens no list either")
  box:SetFocus()
  box.text = "scar"
end

-- a new key drops the old search
do
  SV.cache = {}
  clearText()
  local d0 = HS.stats.dropped
  typeText("defi")
  typeKey("a") typeKey("s")
  settle()
  ok(HS.stats.dropped > d0, "a new key drops the search still running (" .. (HS.stats.dropped - d0) .. " dropped)")
  eq(HS.view.text, "defias", "the list is for the text typed last")
  ok(HS.view.stale == false, "and its rows are that text's")
end

-- ============================================================ clicks outside and on the box
do
  local catcher = W.built().catcher
  ok(catcher and catcher.shown, "the window's catcher is up with the list")
  box.over = false
  catcher.scripts.OnClick(catcher)
  ok(not HS.shown(), "a click outside closes the list")
  ok(focused == box and box.text == "defias", "the text stays and the box keeps the keyboard")
  ok(W.view.boxLifted == false, "the window's own state: the box put back (W.view.boxLifted false)")
  ok(box:GetFrameStrata() == box0.strata and box:GetFrameLevel() == box0.level,
    "the box's strata and level exactly as before the list (" .. tostring(box:GetFrameStrata()) .. ", " .. tostring(box:GetFrameLevel()) .. ")")
  typeKey("") -- nothing
  box.text = "defia" box.scripts.OnTextChanged(box, true) settle()
  ok(HS.shown(), "a key typed again: the list again")
  -- a click on the box with the list open: the box is above the catcher, the list stays
  local c0 = HS.stats.closes.outside or 0
  boxDown()
  frames(1 / 60)
  ok(HS.shown() and (HS.stats.closes.outside or 0) == c0, "a click on the box with the list open: the list stays, nothing closed")
  -- a click back into the box with the list closed and 3 letters or more: the list opens again (spec part 5)
  HS.close("test")
  ok(not HS.shown() and W.view.boxLifted == false, "closed, the box put back")
  local r0 = HS.stats.reopened
  boxDown()
  settle()
  ok(HS.shown() and HS.stats.reopened == r0 + 1 and W.view.boxLifted == true, "a click into the box: the list opens again, the box lifted")
  ok(focused == box and box.text == "defia" and HS.view.text == "defia", "the text and the keyboard stay, the rows are the text's")
  -- two letters: a click opens nothing
  HS.close("test")
  box.text = "de"
  boxDown()
  ok(not HS.shown(), "a click into the box with two letters opens nothing")
  box.text = "defia" box.scripts.OnTextChanged(box, true) settle()
  -- a window without the seam: the old way, closed as outside and opened again when the pointer is over the box
  W[HS.LIFT] = nil
  boxDown()
  box.over = true
  r0 = HS.stats.reopened
  catcher.scripts.OnClick(catcher)
  frames(1 / 60)
  ok(HS.shown() and HS.stats.reopened == r0 + 1, "without the seam: the click on the box closes as outside and opens the list again")
  box.over = false
  HS.close("test")
  W[HS.LIFT] = function(b, on) lifted[#lifted + 1] = { b = b, on = on } b.lifted = on
    if type(realLift) == "function" then return realLift(b, on) end end
  box.text = "defia" box.scripts.OnTextChanged(box, true) settle()
  ok(HS.shown() and W.view.boxLifted == true, "the seam back: the list and the lift again")
end

-- ============================================================ Escape, Enter, the last line
do
  box.scripts.OnEscapePressed(box)
  ok(not HS.shown(), "Escape closes the list first")
  ok(focused == box, "and the box keeps the keyboard")
  box.scripts.OnEscapePressed(box)
  ok(focused == nil, "a second Escape gives the keyboard back (the box's own)")
  box:SetFocus()
  box.text = "scarlet" box.scripts.OnTextChanged(box, true) settle()
  ok(HS.shown(), "typing again opens it")
  box:ClearFocus()
  ok(not HS.shown(), "the box losing the keyboard closes it")
  box:SetFocus()
  box.text = "scarle" box.scripts.OnTextChanged(box, true) settle()
  box.scripts.OnEnterPressed(box)
  frames(0.2)
  ok(not HS.shown(), "Enter closes it")
  ok(W.currentView().key == "search" and st.find == "scarle", "and opens the Search view with the text (" .. tostring(W.currentView().key) .. ")")
  H.go("hub") frames(0.2)
  box:SetFocus()
  box.text = "scarlet" box.scripts.OnTextChanged(box, true) settle()
  local L = lines()
  HS.press(L[#L])
  frames(0.2)
  ok(not HS.shown() and W.currentView().key == "search" and st.find == "scarlet", "the last line does what Enter does")
  ok(focused == nil, "the keyboard went back with it (as Enter's)")
  H.go("hub") frames(0.2)
end

-- ============================================================ a row opens its thing
local function firstRow(text, group)
  box:SetFocus()
  box.text = text box.scripts.OnTextChanged(box, true) settle()
  for _, l in ipairs(lines()) do if l.kind == "row" and l.group == group then return l end end
  return nil
end
do
  local r = firstRow("defias", "people")
  ok(r ~= nil, "a creature row for \"defias\"")
  if r then
    HS.press(r) frames(0.2)
    local cur = Wiki.current()
    ok(H.where() == "page" and cur and cur.kind == "creature" and cur.id == r.id, "a creature row opens its page in the window")
    ok(focused == nil and not HS.shown(), "the keyboard back to the game, the list closed")
  end
  H.go("hub") frames(0.2)
  r = firstRow("linen", "items")
  ok(r ~= nil, "an item row for \"linen\"")
  if r then
    HS.press(r) frames(0.2)
    local cur = Wiki.current()
    ok(H.where() == "page" and cur and cur.kind == "item" and cur.id == r.id, "an item row opens its page")
  end
  H.go("hub") frames(0.2)
  r = firstRow("westfall", "zones")
  ok(r ~= nil, "a place row for \"westfall\"")
  if r then
    HS.press(r) frames(0.2)
    local cur = Wiki.current()
    ok(H.where() == "page" and cur and cur.kind == "place", "a place row opens its page (" .. tostring(cur and cur.kind) .. " " .. tostring(cur and cur.id) .. ")")
  end
  H.go("hub") frames(0.2)
  r = firstRow("wolf", "quests")
  ok(r ~= nil, "a quest row for \"wolf\"")
  if r then
    HS.press(r) frames(0.2)
    ok(H.where() == "hub" and st.open == true and st.sel == r.id, "a quest row opens the quest beside the map (the hub's way)")
    st:back() frames(0.1)
  end
end

-- ============================================================ a row pressed AS THE GAME DOES (seen in game 2026-12-14)
-- The owner typed "sil" and clicked an item row: nothing happened. The checks above call HS.press or a row's scripts
-- straight, so they never met what the client does on a press. Modelled here:
--   * the frame that gets the press is the topmost shown, mouse-enabled frame under the pointer: by strata, then by
--     level (the catcher, the list, its rows, the window behind; each one's strata its own or its parent's);
--   * the press goes DOWN on that frame (OnMouseDown); a press on any frame but the edit box holding the keyboard takes
--     the keyboard from that box on the way down (ASSUMED of the client, not yet confirmed in game: the likely cause);
--   * the button comes UP: OnMouseUp on the frame that got the down, then OnClick only if it is still the topmost frame
--     under the pointer, shown (a hidden button never gets its click).
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local function visible(f) local n = 0 while type(f) == "table" and n < 40 do if not f.shown then return false end f, n = f.parent, n + 1 end return true end
local function strataOf(f) local n = 0 while type(f) == "table" and n < 40 do if rawget(f, "strata") then return f.strata end f, n = f.parent, n + 1 end return "MEDIUM" end
local function levelOf(f) return (f.GetFrameLevel and f:GetFrameLevel()) or 0 end
local mouseHeld = false
_G.IsMouseButtonDown = function() return mouseHeld end
local function underPointer(target)
  local set, n, f = {}, 0, target
  while type(f) == "table" and n < 40 do set[#set + 1] = f f, n = rawget(f, "parent"), n + 1 end
  set[#set + 1] = W.built().catcher                 -- the whole screen
  set[#set + 1] = W.frame()                         -- the list lies over the map
  return set
end
local function topmost(target)
  local best
  for _, f in ipairs(underPointer(target)) do
    if f.mouse == true and visible(f) then
      if not best then best = f
      else
        local a, b = STRATA[strataOf(f)] or 3, STRATA[strataOf(best)] or 3
        if a > b or (a == b and levelOf(f) > levelOf(best)) then best = f end
      end
    end
  end
  return best
end
-- the press in two halves: down over target; up with the pointer still over target (offAt nil) or moved off it
-- (dragged away: the up still goes to the frame that got the down, as in the game, but no click). button: the
-- mouse button (a row answers clicks of the left one only, RegisterForClicks "LeftButtonUp").
local function gameDown(target, button)
  local set = underPointer(target)
  for _, f in ipairs(set) do f.over = true end
  local down = topmost(target)
  mouseHeld = true
  if focused and down ~= focused then focused:ClearFocus() end
  if down and down.scripts.OnMouseDown then down.scripts.OnMouseDown(down, button or "LeftButton") end
  return { set = set, down = down, target = target, button = button or "LeftButton" }
end
local function gameUp(pr, dragged)
  if dragged then for _, f in ipairs(pr.set) do f.over = false end end
  mouseHeld = false
  local down = pr.down
  local up = (not dragged) and topmost(pr.target) or nil
  if down and down.scripts.OnMouseUp then down.scripts.OnMouseUp(down, pr.button) end
  local clicked = false
  if down and up == down and visible(down) and pr.button == "LeftButton" and down.scripts.OnClick then
    down.scripts.OnClick(down, pr.button) clicked = true
  end
  for _, f in ipairs(pr.set) do f.over = false end
  return down, clicked
end
local function gamePress(target) return gameUp(gameDown(target)) end
do
  -- the list adopted by the catcher as the window's popup rule says (a child of the catcher, one strata, above it)
  firstRow("sil", "items")
  ok(HS.frame().parent == W.built().catcher, "the list is a child of the window's catcher (the popup rule)")
  ok(strataOf(HS.frame()) == strataOf(W.built().catcher) and levelOf(HS.frame()) > levelOf(W.built().catcher),
    "the list in the catcher's strata, above it (" .. strataOf(HS.frame()) .. " " .. levelOf(HS.frame()) .. ")")
  local function pressKind(text, group)
    local r = firstRow(text, group)
    if not r then return nil end
    local b = HS.buttonOf(r)
    local p0 = HS.stats.presses
    local got, clicked = gamePress(b)
    frames(0.2)
    return r, got == b, clicked, HS.stats.presses == p0 + 1
  end
  for _, c in ipairs({ { "sil", "items", "item" }, { "sil", "people", "creature" }, { "westfall", "zones", "place" } }) do
    H.go("hub") frames(0.2)
    local r, top, clicked, pressed = pressKind(c[1], c[2])
    ok(r ~= nil, "a " .. c[2] .. " row for \"" .. c[1] .. "\"")
    if r then
      ok(top, "the " .. c[2] .. " row is the frame the game's press lands on (above the list, the catcher, the window)")
      ok(clicked and pressed, "the " .. c[2] .. " row pressed as the game does: down and up on it, its click fires (focus lost on the way down)")
      local cur = Wiki.current()
      ok(H.where() == "page" and cur and cur.kind == c[3] and (c[3] == "place" or cur.id == r.id),
        "the " .. c[2] .. " row opens its " .. c[3] .. " page (" .. tostring(cur and cur.kind) .. " " .. tostring(cur and cur.id) .. ")")
      ok(not HS.shown() and focused == nil, "the list closed, the keyboard with the game")
    end
  end
  H.go("hub") frames(0.2)
  local r, top, clicked, pressed = pressKind("wolf", "quests")
  ok(r ~= nil and top and clicked and pressed and H.where() == "hub" and st.open == true and st.sel == r.id,
    "a quest row pressed as the game does opens the quest beside the map")
  if st.open then st:back() frames(0.1) end
  -- the last line
  box:SetFocus()
  box.text = "silk" box.scripts.OnTextChanged(box, true) settle()
  local L = lines()
  local ab = HS.buttonOf(L[#L])
  local got, cl = gamePress(ab)
  frames(0.2)
  ok(got == ab and cl and W.currentView().key == "search" and st.find == "silk", "\"All results\" pressed as the game does opens the Search")
  H.go("hub") frames(0.2)
  -- a press on a group's label (no mouse: the list's ground gets it): the keyboard went with the press, the list goes
  box:SetFocus()
  box.text = "sil" box.scripts.OnTextChanged(box, true) settle()
  local head
  for _, l in ipairs(lines()) do if l.kind == "head" then head = l break end end
  local hb = head and HS.buttonOf(head)
  local w0 = H.where()
  local got2 = hb and gamePress(hb)
  frames(0.1)
  ok(hb and got2 == HS.frame() and not HS.shown() and H.where() == w0, "a press on a label lands on the list's ground: nothing opens, the list closes with the keyboard")
  -- Enter and Escape still close it at once (the press rule only holds with a button down over the list)
  box:SetFocus()
  box.text = "sil" box.scripts.OnTextChanged(box, true) settle()
  HS.frame().over = true
  box:ClearFocus()
  ok(not HS.shown(), "the keyboard lost with no button held (pointer resting on the list): the list closes at once")
  HS.frame().over = false
  -- (review SS1-SS2, breaks S2 S5 S6 S7) a fresh list of "sil" with the box holding the keyboard -> its first item row
  local function fresh()
    H.go("hub") frames(0.2)
    local r = firstRow("sil", "items")
    return r and HS.buttonOf(r), r
  end
  local function noStuck(what)
    ok(not (HS.shown() and focused ~= box), what .. ": never the list open with the box unfocused")
  end
  -- a press dragged off a row: no click, the list closes on that release (the next frame at the latest)
  local b = fresh()
  local w1 = H.where()
  local pr = gameDown(b)
  ok(HS.shown() and HS.built().lostOnPress == true, "a press down on a row: the keyboard went, the list kept for the press")
  local _, cl1 = gameUp(pr, true)
  frames(0.1)
  ok(not cl1 and not HS.shown() and H.where() == w1, "a press dragged off a row and released elsewhere: nothing opens, the list closes")
  noStuck("dragged off")
  -- a right-button press on a row: no click (left only), the list closes on the release
  b = fresh()
  local _, cl2 = gameUp(gameDown(b, "RightButton"))
  frames(0.1)
  ok(not cl2 and not HS.shown() and H.where() == "hub", "a right-button press on a row: nothing opens, the list closes")
  noStuck("right button")
  -- S7: a row's click ignored (the press went down on another line than the button shows now): closed at once
  local p
  _, p = HS.buttonOf(select(2, fresh()))
  b = p.b
  pr = gameDown(b)
  p.down = "row:items:not this one"
  local _, cl3 = gameUp(pr)
  ok(cl3 and not HS.shown() and (H.where() == "hub"), "a row's click that is ignored closes the list at once (the keyboard went with the press)")
  noStuck("ignored click")
  frames(0.1)
  -- S2: the keyboard lost with a button held but the pointer NOT over the list (a press elsewhere): closed at once
  fresh()
  HS.frame().over = false
  mouseHeld = true
  box:ClearFocus()
  mouseHeld = false
  ok(not HS.shown(), "the keyboard lost on a press away from the list: the list closes at once (the pointer's place counts)")
  -- S5: the press mark dropped when the box takes the keyboard back
  b = fresh()
  pr = gameDown(b)
  ok(HS.built().lostOnPress == true, "the press mark set")
  box:SetFocus()
  ok(HS.built().lostOnPress == nil, "the box takes the keyboard back: the press mark is dropped")
  gameUp(pr, true) frames(0.1)
  ok(HS.shown() and focused == box, "then a release off the row: the list stays with the box that has the keyboard")
  -- S6: the press mark dropped by a close (asked, and the catcher's)
  pr = gameDown(HS.buttonOf(select(2, fresh())))
  HS.close("test")
  ok(HS.built().lostOnPress == nil, "a close drops the press mark")
  mouseHeld = false
  for _, f in ipairs(pr.set) do f.over = false end
  pr = gameDown(HS.buttonOf(select(2, fresh())))
  W.built().catcher.scripts.OnClick(W.built().catcher)
  ok(not HS.shown() and HS.built().lostOnPress == nil, "a click outside drops the press mark")
  mouseHeld = false
  for _, f in ipairs(pr.set) do f.over = false end
  -- the read-out for the owner (NS.HubSuggest.debug): plain text, what the last press met
  b = fresh()
  gameUp(gameDown(b), true)
  frames(0.1)
  local d = HS.debug()
  ok(type(d) == "string" and d:find("list shown", 1, true) and d:find("down LeftButton on row:items:", 1, true)
    and d:find("up LeftButton", 1, true) and d:find("click none", 1, true), "HubSuggest.debug(): the list, the keyboard, the last press (" .. tostring(d):sub(1, 160) .. ")")
  -- the typing rule through it all: no repaint took or gave the keyboard
  box:SetFocus()
  box.text = "sil" box.scripts.OnTextChanged(box, true) settle()
  for _ = 1, 5 do W.paint() frames(1 / 60) end
  ok(focused == box and HS.shown(), "repaints with the list open: the box keeps the keyboard, the list stays")
  box:ClearFocus()
  H.go("hub") frames(0.2)
end

-- ============================================================ a press that spans a repaint (review S14 MF2)
do
  SV.cache = {}
  firstRow("sil", "people")
  local keepKeys = {}
  -- the rows of "silk" (asked of the Search alone, nothing typed)
  local res2 = SV.query("silk", NS.env())
  for _, g in ipairs(HS.GROUPS) do for _, r in ipairs(SV.rows(res2, g.key, HS.PER)) do keepKeys[HS.keyOf({ kind = "row", group = g.key, id = r.id, key = r.key })] = true end end
  local gone
  for _, l in ipairs(lines()) do if l.kind == "row" and not keepKeys[HS.keyOf(l)] then gone = l break end end
  ok(gone ~= nil, "a row of \"sil\" that \"silk\" does not list (" .. tostring(gone and gone.name) .. ")")
  if gone then
    local b = HS.buttonOf(gone)
    b.scripts.OnMouseDown(b, "LeftButton")              -- the press goes down on it
    SV.cache = {}
    typeKey("k")
    ok(HS.view.stale == true, "a key typed: the rows shown are still the older text's (stale) while the new search runs")
    if HS.view.stale then
      local dead = true
      for _, l in ipairs(lines()) do
        if l.kind == "row" then local bb = HS.buttonOf(l) if not bb or bb.mouse ~= false or bb.alpha ~= 0.45 then dead = false end end
      end
      ok(dead, "while \"silk\" is searched, the rows of \"sil\" are dimmed and take no click")
    end
    settle()
    eq(HS.view.text, "silk", "the list repainted for \"silk\"")
    local p0, i0, where0 = HS.stats.presses, HS.stats.ignored or 0, H.where()
    b.scripts.OnClick(b, "LeftButton")                   -- ... and comes up after the repaint
    frames(0.1)
    ok(HS.stats.presses == p0 and (HS.stats.ignored or 0) == i0 + 1 and H.where() == where0 and HS.shown(),
      "the press that went down on a row now gone opens nothing (not what the button shows now)")
    -- a row kept through the repaint: its press opens what it showed
    local kept
    for _, l in ipairs(lines()) do if l.kind == "row" and l.group ~= "quests" then kept = l break end end
    if kept then
      local kb = HS.buttonOf(kept)
      kb.scripts.OnMouseDown(kb, "LeftButton")
      kb.scripts.OnClick(kb, "LeftButton")
      frames(0.2)
      ok(HS.stats.presses == p0 + 1 and HS.view.pressed ~= nil and H.where() == "page", "a press down and up on the same row opens it")
      H.go("hub") frames(0.2)
    end
  end
end

-- ============================================================ the list closes with the window, the zone, the view
do
  firstRow("scarlet", "people")
  ok(HS.shown(), "open")
  client.slash("")
  ok(not winShown() and not HS.shown(), "the window closed: the list closed")
  ok(HS.frame().scripts.OnUpdate == nil, "and its work stopped (no OnUpdate)")
  client.slash("") frames(0.2)
  firstRow("scarlet", "people")
  ok(HS.shown(), "open again")
  st:setZone("m1413", "pick") frames(0.1)
  ok(not HS.shown(), "a zone change closes it")
  firstRow("scarlet", "people")
  H.go("place", 1422) frames(0.2)
  ok(not HS.shown() and H.where() == "page", "a view change closes it")
  box:SetFocus()
  box.text = "wolf" box.scripts.OnTextChanged(box, true) frames(0.2)
  ok(not HS.shown(), "on a page the box only takes Enter: no list")
  box:ClearFocus()
  H.go("hub") frames(0.2)
end

-- ============================================================ no match; only what is in Forever
do
  firstRow("qzxjv", "people")
  local L = lines()
  ok(#L == 1 and L[1].kind == "note" and L[1].text == "Nothing called \"qzxjv\"", "no match: one line (" .. tostring(L[1] and L[1].text) .. ")")
end

-- a quest "not in the game yet" of this side, typed by its whole name: found, greyed, its label first (as Search);
-- two quests of one name: each by its tagged name
do
  local e = NS.env()
  local side = e.side == "H" and "H" or "A"
  local byName, twin, cands = {}, nil, {}
  for _, id in ipairs(NS.DB.questIds() or {}) do
    local q = NS.DB.quest(id, side)
    if q and type(q.name) == "string" and #q.name >= 6 and not (q.side and q.side ~= side) then
      if #cands < 400 and NS.Model.notInGameNote(id, e) then cands[#cands + 1] = { id = id, name = q.name } end
      local prev = byName[q.name]
      if prev and not twin and not q.name:find("[^%w ']") then twin = q.name end
      byName[q.name] = id
    end
  end
  -- the first such quest the Search view itself lists by its name (the index leaves out what the Compendium hides)
  local target, leftOutBySearch = nil, 0
  for _, c in ipairs(cands) do
    local res = SV.query(c.name, e)
    local found = false
    for _, r in ipairs(SV.rows(res, "quests", HS.PER)) do if r.id == c.id then found = true end end
    if found then target = c break end
    leftOutBySearch = leftOutBySearch + 1
  end
  ok(#cands > 0, "the data has quests not in the game yet (" .. #cands .. " looked at)")
  ok(target ~= nil, "the Search view lists one of them by name (" .. leftOutBySearch .. " left out by its index first)")
  if target then
    firstRow(target.name:lower(), "quests")
    local seen, grey = false, true
    for _, l in ipairs(lines()) do
      if l.kind == "row" and l.group == "quests" and l.id == target.id then
        seen = true
        if not (l.grey and l.detail:find(NS.Model.NOT_IN_GAME, 1, true) == 1) then grey = false end
      end
    end
    ok(seen and grey, "a quest not in the game yet (" .. target.id .. "): listed as Search lists it, greyed, \"" .. tostring(NS.Model.NOT_IN_GAME) .. "\" first")
  end
  -- the suggestions are Search's own first rows of each kind
  do
    firstRow("scarlet", "quests")
    local res = SV.query("scarlet", e)
    local same = true
    for _, g in ipairs(HS.GROUPS) do
      local want = {}
      for i, r in ipairs(SV.rows(res, g.key, HS.PER)) do if i <= HS.PER then want[#want + 1] = tostring(r.id or r.key) end end
      local got = {}
      for _, l in ipairs(lines()) do if l.kind == "row" and l.group == g.key then got[#got + 1] = tostring(l.id or l.key) end end
      if table.concat(want, ",") ~= table.concat(got, ",") then same = false end
    end
    ok(same, "each kind's rows are the Search view's own first " .. HS.PER .. ", in its order")
  end
  if twin then
    firstRow(twin:lower(), "quests")
    local names, same = {}, 0
    for _, l in ipairs(lines()) do
      if l.kind == "row" and l.group == "quests" then
        if names[l.name] then same = same + 1 end
        names[l.name] = true
      end
    end
    ok(same == 0, "two quests named \"" .. twin .. "\": told apart by their tagged names")
  end
end

-- ============================================================ speed: twenty real queries, a letter a frame
local QUERIES = { "wolf", "a", "the", "scarlet", "linen", "de", "qzxjv", "scar", "defias", "murloc", "thrall", "kobold",
  "silk", "dragon", "westfall", "stormwind", "orgrimmar", "peacebloom", "onyxia", "ragnaros" }
local worstKey, worstFrames, worstSlice, worstQ, sliceQ = 0, 0, 0, "", ""
local quests, sideOk, tagOk, hiddenOk, greyOk, greys, leftOutSeen = 0, true, true, true, true, 0, 0
local hiddenNum = true
local env = NS.env()
local WD = NS.WikiData
local KIND = { people = "creature", items = "item", quests = "quest", zones = "place" }
local shortRan = true
local function speedRun()
worstKey, worstFrames, worstSlice, worstQ, sliceQ = 0, 0, 0, "", ""
for _, q in ipairs(QUERIES) do
  SV.cache = {}
  box:SetFocus()
  clearText()
  HS.stats.worstSlice = 0
  local j0 = HS.stats.jobs
  typeText(q, 1 / 60)
  local n = settle()
  if #q < SV.MIN then
    if HS.stats.jobs ~= j0 or HS.shown() then shortRan = false end
  else
    local ms, fr = HS.stats.lastRowsMs or 0, HS.stats.lastRowsFrames or 0
    if ms > worstKey then worstKey, worstQ = ms, q end
    if fr > worstFrames then worstFrames = fr end
    if HS.stats.worstSlice > worstSlice then worstSlice, sliceQ = HS.stats.worstSlice, q end
    for _, l in ipairs(lines()) do
      if l.kind == "row" then
        if l.group == "quests" then
          quests = quests + 1
          local rec = NS.DB.quest(l.id, env.side)
          if rec and rec.side and rec.side ~= (env.side == "H" and "H" or "A") then sideOk = false end
          if l.name ~= NS.Model.taggedName(l.id, env) and l.name ~= SV.questName(l.id, env) then tagOk = false end
          local note = NS.Model.notInGameNote and NS.Model.notInGameNote(l.id, env)
          if note then greys = greys + 1 if not (l.grey and l.detail:find(note, 1, true) == 1) then greyOk = false end end
        end
        local id = l.group == "zones" and SV.placeId(l.key) or l.id
        if type(WD) == "table" and type(WD.hidden) == "function" and WD.hidden(KIND[l.group], id) then hiddenOk = false end
      elseif l.kind == "note" and l.text:find("other faction left out", 1, true) then
        leftOutSeen = leftOutSeen + 1
        local num = tonumber(l.text:match("^(%d+)"))
        local want = SV.query(q, env).hidden
        if num ~= want then hiddenNum = false io.write("  the note says " .. tostring(num) .. ", the Search " .. tostring(want) .. " (\"" .. q .. "\")\n") end
      end
    end
  end
end
end
-- first on the fake clock (the checks), then on the wall clock (NOTE lines only)
fakeClock(true)
speedRun()
fakeClock(false)
local fakeWorst, fakeQ = worstSlice, sliceQ
speedRun()
ok(shortRan, "\"a\" and \"de\": no search run, no list (fewer letters than SV.MIN)")
ok(sideOk, "no quest of the other faction listed (Candle's own Search rule)")
ok(tagOk, "every quest named as the Search names it (Model.taggedName)")
ok(hiddenOk, "nothing the Compendium hides is listed")
ok(leftOutSeen > 0 and hiddenNum, "the other faction's note gives the Search's own number left out (" .. leftOutSeen .. " notes)")
ok(greyOk, "a quest not in the game yet is greyed with its label first (" .. greys .. " seen)")
io.write(("NOTE: %d queries; quests listed %d; other-faction notes %d; not-in-game rows %d\n"):format(#QUERIES, quests, leftOutSeen, greys))
io.write(("NOTE: wall clock: worst key-to-rows: %.1f ms of work over %d frames (\"%s\"); the longest single slice %.1f ms (\"%s\"); SV.STEP_MS = %d (LuaJIT on the stand-in; the game's Lua is slower)\n")
  :format(worstKey, worstFrames, worstQ, worstSlice, sliceQ, SV.STEP_MS))
ok(fakeWorst <= 2 * SV.STEP_MS, "on the fake clock no frame of the twenty queries over " .. (2 * SV.STEP_MS) .. " ms (" .. fakeWorst .. ", \"" .. fakeQ .. "\")")

-- the cold start once more on the wall clock: NOTE lines only
do
  SV.reset()
  local C = KoboldDB.part("Compendium")
  if C and type(C.reset) == "function" then C.reset() end
  HS.stats.worstSlice, HS.stats.indexSlices, HS.stats.worstIndexSlice = 0, 0, 0
  box:SetFocus()
  clearText()
  typeText("scar", 1 / 60)
  settle()
  io.write(("NOTE: wall clock, cold: %d index slices, the longest frame %.1f ms, the longest index slice %s ms (slice %s) (LuaJIT on the stand-in, os.clock in 1 ms steps)\n")
    :format(HS.stats.indexSlices, HS.stats.worstSlice, tostring(HS.stats.worstIndexSlice), tostring(HS.stats.worstIndexAt)))
  HS.close("test")
end

-- a search made while the adoption is still running finds nothing hidden (S14 fix round: the adoption a piece a slice).
-- Hogger (creature 448) is hidden here by the test; the list is adopted a piece at a time on the fake clock; mid-way a
-- search (SV.query, and the suggestions typed) must answer "building", never a row; once whole, Hogger is still out.
do
  local WD = NS.WikiData
  local sd = NS.env().side == "H" and "H" or "A"
  local hid0 = WD.hidden
  do
    local r0 = SV.query("hogger", NS.env())
    local there = {}
    for _, r in ipairs(SV.rows(r0, "people", 50)) do there[#there + 1] = tostring(r.id) end
    ok(table.concat(there, ","):find("448", 1, true) ~= nil, "not hidden, \"hogger\" finds creature 448 (" .. table.concat(there, ",") .. ")")
  end
  WD.hidden = function(kind, id) if kind == "creature" and id == 448 then return true end return hid0(kind, id) end
  local pieces, step0 = 0, SV.adoptStep
  SV.adoptStep = function(...) pieces = pieces + 1 return step0(...) end
  HS.close("test")
  SV.reset()
  fakeClock(true)
  local guard = 0
  while pieces < 3 and guard < 500 do SV.step(sd) guard = guard + 1 end
  ok(pieces == 3 and not SV.ready(sd), "the adoption under way (" .. pieces .. " pieces done, not ready)")
  local res = SV.query("hogger", NS.env())
  local rows = SV.rows(res, "people", 50)
  local seen = false
  for _, r in ipairs(rows) do if r.id == 448 then seen = true end end
  ok(res.building == true and #rows == 0 and not seen, "a search made mid-adoption answers \"building\": no row, no hidden Hogger")
  box:SetFocus()
  clearText()
  typeText("hogger")
  local anyRow = false
  for _, l in ipairs(lines()) do if l.kind == "row" then anyRow = true end end
  ok(not anyRow, "the suggestions typed mid-adoption show no row (" .. kinds() .. ")")
  HS.close("test")
  guard = 0
  while not SV.ready(sd) and guard < 5000 do SV.step(sd) guard = guard + 1 end
  fakeClock(false)
  res = SV.query("hogger", NS.env())
  seen = false
  for _, r in ipairs(SV.rows(res, "people", 50)) do if r.id == 448 then seen = true end end
  ok(SV.ready(sd) and not res.building and not seen, "the list whole: a search answers, and the hidden Hogger is left out (ready " .. tostring(SV.ready(sd)) .. ", building " .. tostring(res.building) .. ", seen " .. tostring(seen) .. ", " .. guard .. " steps)")
  SV.adoptStep = step0
  WD.hidden = hid0
  SV.reset()
end

-- ============================================================ the hub off again: closed, nothing left
do
  firstRow("scarlet", "people")
  ok(HS.shown(), "open before the switch")
  client.slash("hub off") frames(0.2)
  ok(not HS.shown(), "/candle hub off closes it")
  ok(HS.frame().scripts.OnUpdate == nil, "no work left ticking")
end

eq(#caughtLines(), 0, "no error caught (" .. tostring(caughtLines()[1]) .. ")")
if not hadSeam then io.write("NOTE: the window's seam NS.Window." .. HS.LIFT .. " was stood in (not in Window.lua yet)\n") end
t.done("hubsuggest_mock")
