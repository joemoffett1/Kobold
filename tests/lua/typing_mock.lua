-- Typing in Candle's edit boxes (P2-044, 2026-11-22; the owner: "There is a pretty bad delay on typing in the search
-- functions and it causes it to delete what you are typing"). The whole addon in .toc order on the shared stand-in
-- client with the real shipped data. A stand-in keyboard types fast into EVERY edit box of the addon, with frames
-- (timers and OnUpdate) running between the keys and after them, and requires:
--   * the addon never sets a box's text while the player types in it (no SetText at all on a box that has the
--     keyboard), so no letter can be lost or put back;
--   * what a key press costs is small and has a ceiling: no search, no list build, no window paint inside the key
--     press of the top search box; one search per pause, not one per letter; the zone list narrowed once per pause.
--   luajit tests/lua/typing_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local t = client.checker()
local ok, eq = t.ok, t.eq
local VERBOSE = os.getenv("TYPING_VERBOSE") == "1"

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local S = client.defaultState()
client.install(S)
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}

-- Every edit box made from now on behaves as the game's does where it matters here: SetText by the addon runs
-- OnTextChanged(box, false); SetFocus / ClearFocus / HasFocus keep who has the keyboard; and every SetText is written
-- down with whether the box had the keyboard.
local boxes, focused = {}, nil
local CF = _G.CreateFrame
_G.CreateFrame = function(kind, ...)
  local fr = CF(kind, ...)
  if kind == "EditBox" then
    boxes[#boxes + 1] = fr
    fr.text = ""
    fr.sets = {}
    fr.SetText = function(self, s)
      s = tostring(s or "")
      self.sets[#self.sets + 1] = { text = s, was = self.text, focus = focused == self }
      if s == self.text then return end
      self.text = s
      local fn = self.scripts and self.scripts.OnTextChanged
      if type(fn) == "function" then fn(self, false) end
    end
    fr.GetText = function(self) return self.text end
    fr.SetFocus = function(self) focused = self end
    fr.ClearFocus = function(self) if focused == self then focused = nil end end
    fr.HasFocus = function(self) return focused == self end
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local W = NS.Window
local st = W.state
local SV = NS.SearchView

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end

-- the keyboard: one key into the box that has it (the game changes the text, then runs OnTextChanged(box, true))
local function key(box, ch)
  box.text = box.text .. ch
  box.scripts.OnTextChanged(box, true)
end
local function backspace(box)
  box.text = box.text:sub(1, -2)
  box.scripts.OnTextChanged(box, true)
end
local function click(box)
  local fn = box.scripts and box.scripts.OnMouseDown
  if type(fn) == "function" then fn(box, "LeftButton") end
  box:SetFocus()                       -- the game gives a clicked edit box the keyboard
end
-- SetText calls made on a box while it had the keyboard, since `from`
local function setsWhileTyping(box, from)
  local n, last = 0, nil
  for i = (from or 0) + 1, #box.sets do
    if box.sets[i].focus then n = n + 1; last = box.sets[i] end
  end
  return n, last
end
local function ms(fn)
  local t0 = os.clock()
  fn()
  return (os.clock() - t0) * 1000
end

-- Type `text` into `box`: `gap` seconds of frames between two keys (0 = the keys arrive in one frame). After every
-- key and every frame the box must hold exactly what was typed so far. -> worst key ms, worst frame ms
local function typeFast(box, text, gap, what)
  local typed, worstKey, worstFrame, lost = box.text, 0, 0, nil
  for i = 1, #text do
    local ch = text:sub(i, i)
    typed = typed .. ch
    local k = ms(function() key(box, ch) end)
    if k > worstKey then worstKey = k end
    if box.text ~= typed and not lost then lost = "after the key '" .. ch .. "': \"" .. box.text .. "\" for \"" .. typed .. "\"" end
    if gap > 0 then
      local f = ms(function() client.run(gap, 0.02) end)
      if f > worstFrame then worstFrame = f end
      if box.text ~= typed and not lost then lost = "after a frame: \"" .. box.text .. "\" for \"" .. typed .. "\"" end
    end
  end
  ok(lost == nil, what .. ": every letter stays as typed (" .. tostring(lost) .. ")")
  return worstKey, worstFrame
end

W.toggle(true)
ok(W.frame():IsShown() == true, "the window opens")
local b = W.built()
local top = b.search
ok(type(top) == "table" and top.kind == "EditBox", "the top search box is there")
client.run(1)                           -- whatever the open starts has settled
local panel = W.panel()

-- ============================================================ 1. the top search box
-- the counters of the work a search does
local function work()
  return { paints = W.paints, list = panel.counts.listBuild, jobs = SV.stats.jobs or 0, finds = SV.stats.finds or 0,
    steps = SV.stats.steps or 0, slices = SV.stats.slices or 0 }
end
local function diff(a, c)
  local d = {}
  for k, v in pairs(c) do d[k] = v - a[k] end
  return d
end
local function say(what, d, extra)
  if VERBOSE then
    io.write(string.format("  [measure] %-46s paints %d, list builds %d, search jobs %d, name scans %d, steps %d, index slices %d%s",
      what, d.paints, d.list, d.jobs, d.finds, d.steps, d.slices, extra or "") .. "\n")
  end
end

click(top)
ok(top:HasFocus(), "a click gives the top search box the keyboard")

-- 1a. a key every 0.1 s, then every 0.2 s (an ordinary pace; the box waits Panel.FIND_WAIT, 0.3 s): one search
local from, w0 = #top.sets, work()
local wk, wf = typeFast(top, "scarlet ", 0.1, "top box, a key every 0.1 s")
local wk2, wf2 = typeFast(top, "monastery", 0.2, "top box, a key every 0.2 s")
if wk2 > wk then wk = wk2 end
if wf2 > wf then wf = wf2 end
local dTyping = diff(w0, work())
say("top box: 17 keys, one every 0.1 to 0.2 s", dTyping, string.format("; worst key %.2f ms, worst frame %.1f ms", wk, wf))
eq(dTyping.jobs, 0, "top box: no search starts while the keys keep coming")
eq(dTyping.list, 0, "top box: the zone's list is not built while the keys keep coming")
eq(dTyping.paints, 0, "top box: the window is not painted while the keys keep coming")
client.run(1, 0.02)
local dAll = diff(w0, work())
say("top box: the same, 1 s after the last key", dAll)
eq(st.find, "scarlet monastery", "top box: the search is the text typed, after the pause")
eq(top.text, "scarlet monastery", "top box: the box still holds it")
eq(dAll.jobs, 1, "top box: ONE search for the whole word, after the pause")
eq((setsWhileTyping(top, from)), 0, "top box: the addon never set the box's text while it had the keyboard")

-- 1b. bursts: three letters in one frame, a pause long enough for the search to start, three more while it runs
from, w0 = #top.sets, work()
typeFast(top, " of", 0, "top box, a burst")
client.run(NS.Panel.FIND_WAIT + 0.02, 0.02)   -- the box's wait is over: the search of "scarlet monastery of" starts
typeFast(top, " the", 0, "top box, a burst while a search runs")
client.run(0.04, 0.02)
typeFast(top, " lig", 0.02, "top box, keys while an older search is still stepping")
client.run(1, 0.02)
eq(top.text, "scarlet monastery of the lig", "top box: nothing typed in the bursts was lost")
eq(st.find, "scarlet monastery of the lig", "top box: the search is the latest text")
eq((setsWhileTyping(top, from)), 0, "top box: no SetText while typing in bursts")
eq(SV.stats.last, "scarlet monastery of the lig", "top box: the last search finished is the latest text")

-- 1c. a pause in the middle of a word (the search of the first half runs), then more letters straight away
for _ = 1, #top.text do backspace(top) end
client.run(1, 0.02)
eq(st.find, "", "top box: emptied by the backspace key, the search is cleared")
eq(W.currentView().key, "zone", "top box: and the view before the search is back")
ok(top:HasFocus(), "top box: the view going back did not take the keyboard")
from, w0 = #top.sets, work()
typeFast(top, "defi", 0.02, "top box, the first half")
client.run(NS.Panel.FIND_WAIT + 0.06, 0.02)   -- "defi" is searched: the view changes to Search here
eq(st.find, "defi", "top box: the first half is searched at the pause")
ok(top:HasFocus(), "top box: the Search view appearing did not take the keyboard")
typeFast(top, "as br", 0.02, "top box, the second half right after the view changed")
client.run(1, 0.02)
eq(top.text, "defias br", "top box: both halves are there")
eq(st.find, "defias br", "top box: and searched")
eq((setsWhileTyping(top, from)), 0, "top box: no SetText across the change of view")
local d1c = diff(w0, work())
say("top box: \"defi\", a pause, \"as br\"", d1c)
ok(d1c.jobs <= 2, "top box: two pauses, at most two searches (" .. d1c.jobs .. ")")

-- 1d. a paint of the window while a key is waiting: the box is the player's
from = #top.sets
key(top, "o")
W.paint()
st:emit(NS.State.scopes("chrome", "view", "list"))
eq(top.text, "defias bro", "top box: a paint does not put the older text back")
client.run(1, 0.02)
eq(st.find, "defias bro", "top box: and the newer text is searched")
eq((setsWhileTyping(top, from)), 0, "top box: no SetText from a paint")

-- 1e. commands still write the box when the player is not typing in it: a zone picked clears it
top:ClearFocus()
st:setZone(st.zone, "pick")
eq(top.text, "", "top box: a zone picked clears the box once the player has left it")
-- and a zone picked WHILE typing (a click on the list keeps the box's keyboard only in a test: here the rule is the
-- player's text is not thrown away under the keys)
W.setFind("wolf")
eq(top.text, "wolf", "top box: a command's search shows in the box when the player is not typing")
client.run(1, 0.02)

-- 1f. Enter searches at once and gives the keyboard back; Escape gives it back
st:setFind("")
client.run(0.5, 0.02)
click(top)
typeFast(top, "hogger", 0, "top box, a word in one frame")
top.scripts.OnEnterPressed(top)
eq(st.find, "hogger", "top box: Enter searches at once")
ok(not top:HasFocus(), "top box: Enter gives the keyboard back")
client.run(1, 0.02)
st:setFind("")
client.run(0.5, 0.02)
eq(top.text, "", "top box: cleared by a command when not typing")

-- 1g. the box already holds newer letters when the wait of an older key ends (keys the game has put in the box but
-- not yet told us about: a long frame). The search is what the box holds, and the box is left alone. Before the fix
-- the older text was searched and then written back over the newer letters.
click(top)
from = #top.sets
typeFast(top, "wol", 0, "top box, three letters")
top.text = "wolves"                     -- three more letters in the box, no OnTextChanged yet
client.run(NS.Panel.FIND_WAIT + 0.1, 0.02)
eq(top.text, "wolves", "top box: the wait of an older key ending does not put the older text back")
eq(st.find, "wolves", "top box: what is searched is what the box holds when the wait ends")
top.scripts.OnTextChanged(top, true)
client.run(1, 0.02)
eq(top.text, "wolves", "top box: still whole after the late OnTextChanged")
eq((setsWhileTyping(top, from)), 0, "top box: no SetText when keys outrun the wait")
top:ClearFocus()
st:setFind("")
client.run(0.5, 0.02)
eq(top.text, "", "top box: cleared by a command")

-- ============================================================ 2. the zone list's box ("Type to narrow the list")
W.showView("zone")
st:togglePicker()
client.run(0.2, 0.02)
ok(st.picker == true, "the zone list is open")
local pf = W.built().pickFind and W.built().pickFind.box
ok(type(pf) == "table" and pf.kind == "EditBox", "the zone list's box is there")
ok(not pf:HasFocus(), "the zone list's box does not take the keyboard on open")
click(pf)
from = #pf.sets
local p0 = W.pickLog.narrowed or 0
local pk, pfr = typeFast(pf, "bad", 0, "zone list box, a burst in one frame")
local inKeys = (W.pickLog.narrowed or 0) - p0
client.run(0.5, 0.02)
local afterPause = (W.pickLog.narrowed or 0) - p0
if VERBOSE then
  io.write(string.format("  [measure] zone list box: 3 keys in one frame: list narrowed %d times in the keys, %d by the pause's end; worst key %.2f ms",
    inKeys, afterPause, pk) .. "\n")
end
eq(inKeys, 0, "zone list box: the list is not narrowed inside a key press")
eq(afterPause, 1, "zone list box: narrowed once for the burst")
eq(st.pickFind, "bad", "zone list box: the list is narrowed by what was typed")
typeFast(pf, "lan", 0.02, "zone list box, a key a frame")
typeFast(pf, "ds ", 0.1, "zone list box, slower keys and a space")
typeFast(pf, "x", 0.3, "zone list box, a letter after a space")
eq(pf.text, "badlands x", "zone list box: every letter and the space are there")
eq(st.pickFind, "badlands x", "zone list box: narrowed by it")
eq((setsWhileTyping(pf, from)), 0, "zone list box: the addon never set its text while it had the keyboard")
backspace(pf); backspace(pf)
client.run(0.3, 0.02)
eq(st.pickFind, "badlands", "zone list box: backspace narrows by the shorter text")
local first = W.pickFirstZone()
ok(first ~= nil, "zone list box: \"badlands\" lists a zone")
-- Enter right after the last key (before the pause is over) picks from what is typed, not from the older list
for _ = 1, #pf.text do backspace(pf) end
typeFast(pf, "westfall", 0, "zone list box, a word in one frame")
pf.scripts.OnEnterPressed(pf)
local zn = NS.Model.zoneName and NS.Model.zoneName(st.zone) or tostring(st.zone)
eq(zn, "Westfall", "zone list box: Enter picks the zone typed even before the pause is over")
client.run(0.5, 0.02)
-- Escape clears what was typed (the one SetText the player asked for), then closes
st:togglePicker()
client.run(0.2, 0.02)
pf = W.built().pickFind.box
click(pf)
typeFast(pf, "dur", 0, "zone list box, typed again")
pf.scripts.OnEscapePressed(pf)
eq(pf.text, "", "zone list box: Escape clears what was typed")
client.run(0.3, 0.02)
eq(st.pickFind, "", "zone list box: and the list is whole again")
pf.scripts.OnEscapePressed(pf)
ok(st.picker ~= true, "zone list box: Escape on an empty box closes the list")
client.run(0.3, 0.02)

-- ============================================================ 3. every other edit box of the addon
-- A box is typed into when it has an OnTextChanged of ours; the ones above are done. Whatever the others are (a
-- filter's menu, the settings, the copy box of /candle), typing must leave the text alone.
local others = 0
for _, bx in ipairs(boxes) do
  if bx ~= top and bx ~= pf and bx.scripts and type(bx.scripts.OnTextChanged) == "function" then others = others + 1 end
end
if VERBOSE then io.write("  [measure] edit boxes made so far: " .. #boxes .. ", others with a typing script: " .. others .. "\n") end

-- 3a. the filter bar's menu (Filters.lua; its own rule since review F1: a focused box is never rewritten, the typed
-- number becomes a change Filters.TYPE_WAIT after the last key): the level range of the list's head, through the
-- real chip and the real popup
local bar = panel.filters
ok(type(bar) == "table" and type(bar.chip) == "function", "the list's head has the filter bar")
local chip = bar.chip("level")
ok(type(chip) == "table" and type(chip.b) == "table", "the filter bar has the level chip")
chip.b:GetScript("OnClick")(chip.b, "LeftButton")
client.run(0.1, 0.02)
local lb = bar.box(1)
ok(type(lb) == "table" and lb.kind == "EditBox", "the level menu has a box to type in")
click(lb)
local fg = lb.scripts.OnEditFocusGained
if type(fg) == "function" then fg(lb) end
local f0, l0, pp0 = #lb.sets, panel.counts.listBuild, W.paints
local before = lb.text
typeFast(lb, "1", 0, "filter box, the first digit")
W.paint()                               -- a full paint while the box has the keyboard
l0, pp0 = panel.counts.listBuild, W.paints
client.run(0.1, 0.02)
typeFast(lb, "2", 0.02, "filter box, the second digit before the wait is over")
eq(panel.counts.listBuild - l0, 0, "filter box: the list is not built while the digits keep coming")
client.run(0.6, 0.02)
eq(lb.text, before .. "12", "filter box: holds what was typed")
eq(panel.counts.listBuild - l0, 1, "filter box: ONE list build for the number, after the pause")
eq((setsWhileTyping(lb, f0)), 0, "filter box: the addon never set its text while it had the keyboard")
if VERBOSE then io.write(string.format("  [measure] filter box: 2 digits: list builds %d, window paints %d\n", panel.counts.listBuild - l0, W.paints - pp0)) end
lb:ClearFocus()
local fl = lb.scripts.OnEditFocusLost
if type(fl) == "function" then fl(lb) end
bar.close()
client.run(0.3, 0.02)

-- 3c. the Compendium (M1-050): opening it (the window, /candle wiki, its home page) never takes the keyboard; typing a
-- search with filter keys into its box keeps every letter and the keyboard; Enter hands it to the search, filtered,
-- and the filters show as a line of chips; typing a filter into the top box keeps the keyboard too
local Comp = NS.Compendium
local cbox
do
  if focused then focused:ClearFocus() end
  client.slash("wiki")
  client.run(0.5, 0.02)
  ok(Comp.shown(), "/candle wiki opens the Compendium")
  eq(NS.Wiki.current() and NS.Wiki.current().kind, "home", "on its home page")
  ok(focused == nil, "opening the Compendium gives no box the keyboard")
  cbox = Comp.built and Comp.built.search
  ok(type(cbox) == "table" and cbox.kind == "EditBox", "the Compendium's search box is there")
  NS.Wiki.open("items", 0)
  client.run(0.3, 0.02)
  NS.Wiki.open("home")
  client.run(0.3, 0.02)
  ok(focused == nil, "pages opening and repainting give no box the keyboard")
  click(cbox)
  local from = #cbox.sets
  local text = 'kind:item zone:"Elwynn Forest" level:5-10 -q:poor'
  typeFast(cbox, text, 0.02, "the Compendium's box, a search with filter keys")
  ok(cbox:HasFocus(), "the Compendium's box keeps the keyboard while keys are typed")
  eq((setsWhileTyping(cbox, from)), 0, "the Compendium's box: no SetText while typing")
  client.run(0.5, 0.02)
  ok(cbox:HasFocus(), "and after frames ran (its page repainted)")
  cbox.scripts.OnEnterPressed(cbox)
  ok(not cbox:HasFocus(), "Enter gives the keyboard back")
  client.run(2, 0.02)
  eq(st.find, text, "Enter hands the text to the search")
  eq(SV.host(), "compendium", "as the Compendium's search")
  local lines = SV.view and SV.view.lines or {}
  ok(lines[1] and lines[1].kind == "chips", "the filters show as a line of chips (" .. tostring(lines[1] and lines[1].kind) .. ")")
  ok(focused == nil, "the window showing the results took no keyboard")
  -- a filter typed into the top box: the keyboard stays, every letter stays
  click(top)
  from = #top.sets
  typeFast(top, " rank:elite", 0.05, "top box, a filter key")
  client.run(1, 0.02)
  ok(top:HasFocus(), "top box: typing a filter key keeps the keyboard")
  eq((setsWhileTyping(top, from)), 0, "top box: no SetText while typing a filter")
  -- refined in the same box (review, M1-050 fix round): still the Compendium's search, every filter kept
  eq(SV.host(), "compendium", "an edit that still holds a filter key stays the Compendium's search")
  local chips = SV.view and SV.view.lines and SV.view.lines[1]
  ok(chips and chips.kind == "chips" and #chips.chips == 5, "and its five filters show as chips ("
    .. tostring(chips and chips.chips and #chips.chips) .. ")")
  -- the switch back to plain words, TYPED (second review, M1-050): with the box holding the keyboard the keys are
  -- backspaced out one by one, frames running past the search's wait after each, down to "kind" (a plain word). The
  -- host changes on the way (Compendium -> Candle's own); the box keeps the keyboard, nothing hides it or a frame
  -- around it, and its text stays exactly what is left.
  do
    local hides, clears, undo = 0, 0, {}
    local fr = top
    while type(fr) == "table" do
      local mine, own = fr, rawget(fr, "Hide")
      local orig = fr.Hide
      if type(orig) == "function" then
        rawset(fr, "Hide", function(self, ...) hides = hides + 1 return orig(self, ...) end)
        undo[#undo + 1] = function() rawset(mine, "Hide", own) end
      end
      fr = fr.GetParent and fr:GetParent() or nil
    end
    local origClear = rawget(top, "ClearFocus")
    rawset(top, "ClearFocus", function(self) clears = clears + 1 return origClear(self) end)
    local fromSets = #top.sets
    local typed = top.text
    local lost, hostSeen = nil, {}
    while #typed > #"kind" do
      backspace(top)
      typed = typed:sub(1, -2)
      if top.text ~= typed and not lost then lost = "\"" .. top.text .. "\" for \"" .. typed .. "\"" end
      client.run(0.4, 0.02)
      if top.text ~= typed and not lost then lost = "after the wait: \"" .. top.text .. "\" for \"" .. typed .. "\"" end
      if not top:HasFocus() and not lost then lost = "the keyboard lost at \"" .. typed .. "\"" end
      hostSeen[SV.host()] = true
    end
    client.run(1, 0.02)
    rawset(top, "ClearFocus", origClear)
    for _, f in ipairs(undo) do f() end
    eq(top.text, "kind", "backspaced to plain words: the box holds exactly what is left")
    ok(lost == nil, "every backspace keeps the text and the keyboard (" .. tostring(lost) .. ")")
    ok(hostSeen.compendium and hostSeen.candle, "the host changed on the way: the Compendium's search, then Candle's own")
    eq(SV.host(), "candle", "plain words left: Candle's own search")
    ok(top:HasFocus(), "the switch back to plain words keeps the keyboard")
    eq(clears, 0, "no ClearFocus on the box at the switch")
    eq(hides, 0, "no Hide on the box or a frame around it at the switch")
    eq((setsWhileTyping(top, fromSets)), 0, "no SetText while the keys were backspaced out")
  end
  -- plain words with no key: Candle's own search again, as before M1-050
  top:ClearFocus()
  st:setFind("linen")
  client.run(1, 0.02)
  eq(SV.host(), "candle", "plain words with no key are Candle's own search")
  local l1 = SV.view and SV.view.lines and SV.view.lines[1]
  ok(not (l1 and l1.kind == "chips"), "with no chips line")
  click(top)
  top:ClearFocus()
  if Comp.shown() then Comp.toggle(false) end
  st:setFind("")
  client.run(0.5, 0.02)
end

-- 3d. (M1-096) the wiki menu's copy box: the ONE box of ours that takes the keyboard without a click in it, because the
-- player's own press on "Copy name" asks for it. The menu opening takes nothing; read only (a key puts the name back);
-- a paint keeps the keyboard; Escape gives it back. (WikiMenu.lua is loaded here until the merger lists it in the .toc.)
local copyBox
do
  if not NS.WikiMenu then dofile(dir .. "/WikiMenu.lua") end
  local WM = NS.WikiMenu
  if focused then focused:ClearFocus() end
  if not W.frame():IsShown() then W.toggle(true) end
  client.run(0.2, 0.02)
  ok(WM.open(WM.subject("creature", 3143, "Gornek")), "the wiki menu opens")
  ok(focused == nil, "the wiki menu opening gives no box the keyboard")
  ok(WM.press("copy"), "Copy name pressed")
  copyBox = WM.view().copyBoxFrame
  ok(copyBox and focused == copyBox, "the copy box has the keyboard: the player's press asked for it")
  key(copyBox, "w")
  eq(copyBox.text, "Gornek", "the copy box is read only: a key puts the name back")
  W.paint()
  client.run(0.3, 0.02)
  ok(focused == copyBox, "a paint does not take the copy box's keyboard")
  copyBox.scripts.OnEscapePressed(copyBox)
  ok(focused == nil, "Escape gives the keyboard back")
end

-- 3e. (M1-088) the shelf's own search box (a tab's search under the map; notes/hub-tab-search.md): the shelf opening and
-- its tabs switching give it no keyboard; typed into fast with frames between the keys (each key's repaint of the
-- shelf), every letter stays, the keyboard stays, the addon never sets its text; Escape gives the keyboard back and
-- keeps the text. The real shelf on a stand-in host (the hub's own window is not opened here).
local shelfBox
do
  if focused then focused:ClearFocus() end
  local HS = NS.HubShelf
  local stS = { zone = "m1422", open = false }
  function stS:openQuest() end
  function stS:back() end
  local shelfF
  local hostS = { state = stS, env = function() return { side = "H", level = 53, log = {} } end,
    view = function() return "zone" end,
    dirty = function(k) if k == "shelf" and shelfF then HS.paint(shelfF) end end }
  NS.Hub.host(hostS)
  NS.Hub.setTab("mob")
  local holderS = CreateFrame("Frame", nil, UIParent)
  shelfF = HS.build(holderS, hostS)
  holderS:Show()
  HS.layout(shelfF, 900, 218 + HS.SIZE.tabs)
  HS.paint(shelfF)
  client.run(2, 0.02)
  local fv = HS.view(shelfF).find
  shelfBox = fv and fv.box
  ok(type(shelfBox) == "table" and shelfBox.kind == "EditBox", "the shelf's Monsters tab has its search box")
  ok(focused == nil, "the shelf opening gives its box no keyboard")
  HS.pressTab(shelfF, "take")
  client.run(0.3, 0.02)
  HS.pressTab(shelfF, "mob")
  client.run(0.3, 0.02)
  ok(focused == nil, "switching the shelf's tabs gives its box no keyboard")
  if shelfBox then
    click(shelfBox)
    local from = #shelfBox.sets
    typeFast(shelfBox, "scarlet", 0.02, "the shelf's box (Monsters)")
    client.run(0.5, 0.02)
    ok(shelfBox:HasFocus(), "the shelf's box keeps the keyboard through its repaints")
    eq((setsWhileTyping(shelfBox, from)), 0, "the shelf's box: no SetText while typing")
    eq(shelfBox.text, "scarlet", "the shelf's box holds what was typed")
    shelfBox.scripts.OnEscapePressed(shelfBox)
    ok(not shelfBox:HasFocus(), "Escape gives the shelf's box's keyboard back")
    eq(shelfBox.text, "scarlet", "and keeps its text")
    HS.clearFind(shelfF)
    HS.hide(shelfF)
  end
end

-- 3b. no box of the addon was missed: every edit box made so far is one of the three kinds above, or the copy window
-- of /candle (read-only on purpose: Chat.lua puts its text back, it is there to be copied)
local known = { [top] = true, [pf] = true }
if cbox then known[cbox] = true end
if copyBox then known[copyBox] = true end
if shelfBox then known[shelfBox] = true end
local strangers = 0
for _, bx in ipairs(boxes) do
  local isFilter = false
  for i = 1, 4 do if bar.box(i) == bx then isFilter = true end end
  if not known[bx] and not isFilter and bx.scripts and type(bx.scripts.OnTextChanged) == "function" then strangers = strangers + 1 end
end
eq(strangers, 0, "every edit box with a typing script was typed into by this test")

-- ============================================================ the end
local errs = caughtLines()
eq(#errs, 0, "NS.caught recorded nothing (" .. tostring(errs[1]) .. ")")
t.done("typing_mock")
