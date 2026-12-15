-- The hub's top bar, drawn (slice S02 of the one-window plan, 2026-12-13; notes/hub-bar.md). The whole addon in .toc
-- order on the shared stand-in client with the real shipped data; the bar's slot built in a holder of ours with a
-- stand-in host (the window's seams are slice S01a's). It checks:
--   * the slot "bar" is registered and builds, lays out and paints; the parts the spec names are there;
--   * THE EDIT BOX RULE on the hub's search box (typing_mock.lua's checks, on this box): it never takes the keyboard
--     when the bar is built, painted or shown; typing fast keeps every letter, with frames, paints, the state's
--     signals and a change of view in between; the addon never sets its text while it has the keyboard; nothing
--     hides it or clears its focus while it is typed in; typing commits nothing (the map stays), Enter opens Search;
--     NS.HubBar.onText hears every change; NS.HubBar.sync() leaves a box with the keyboard alone;
--   * Back and Forward lit exactly as NS.Hub.canBack() / canForward() say, and their presses move the hub;
--   * a crumb pressed on the map shows that map; Kalimdor's crumb opens its page (place 1414); a page's crumb opens
--     its page; "About this zone" and "Map"; Close (the keyboard back first) and Settings;
--   * a crumb or a map pick while typing keeps the text and the keyboard; Search, Map, Enter opens Search again;
--   * the look the mock-up asks: the magnifier, 14 px crumbs with the zone heavier, the 18 x 24 flame, a thin cross;
--   * five long crumbs are cut, the whole trail within its room, at 1198, 940 and 3400; the box keeps its least
--     width; the crumbs' frame ends at the box; with no zone the box reaches Settings.
-- Nothing here has been seen in game.
--   luajit tests/lua/hubbar_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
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
for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
_G.UISpecialFrames = {}

-- every edit box as the game's where it matters (typing_mock.lua's stand-in): SetText by the addon runs
-- OnTextChanged(box, false); SetFocus / ClearFocus / HasFocus keep who has the keyboard; every SetText is written down
-- with whether the box had the keyboard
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
    fr.SetTextInsets = function(self, l, r, tp, bt) self.insets = { l, r, tp, bt } end
  end
  return fr
end

local loaded, err = pcall(client.load, dir, files)
ok(loaded, "every file loads in .toc order: " .. tostring(err))
client.login()
local NS = KoboldsCandleNS
local Hub, HB, HD, Wiki, State = NS.Hub, NS.HubBar, NS.HubBarData, NS.Wiki, NS.State
ok(focused == nil, "loading the addon gives no box the keyboard")
ok(HB.STUB == nil, "HubBar.lua is filled: STUB is gone")

local function caughtLines()
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return (type(e) == "table" and type(e.lines) == "table") and e.lines or {}
end

-- the stand-in host: the state's own view; showView sets it; openZone picks the zone and repaints
local st = State.new({ searchView = function() return "search" end })
local opened, dirty = {}, {}
local slot = Hub.slots().bar
local frame
local function paint(scopes) slot.paint(frame, scopes, NS.env()) end
local host = {
  state = st,
  env = function() return NS.env() end,
  view = function() return st.view end,
  showView = function(key) st:setView(key) return true end,
  openZone = function(key) opened[#opened + 1] = key st:setZone(key, "pick") return true end,
  show = function() return true end,
  shown = function() return true end,
  dirty = function(key) dirty[#dirty + 1] = key if key == "bar" and frame then paint() end end,
}
Hub.host(host)
-- the window would repaint the bar on these scopes of the state (notes/hub.md 3.3.2)
st:listen(function(sc) if frame and (sc.chrome or sc.view or sc.find or sc.map) then paint(sc) end end)
st:start("m1422")
st:setView("zone")

---------------------------------------------------------------------------------------------------------------
-- 1. The slot, built and painted
---------------------------------------------------------------------------------------------------------------
-- the role and size each font string was last given (the stand-in's SetFont keeps nothing)
local fontOf = setmetatable({}, { __mode = "k" })
do
  local keepFont = NS.Skin.font
  NS.Skin.font = function(fs, role, size) if type(fs) == "table" then fontOf[fs] = { role, size } end return keepFont(fs, role, size) end
end
ok(type(slot) == "table" and type(slot.build) == "function" and type(slot.layout) == "function" and type(slot.paint) == "function"
  and type(slot.hide) == "function", "the slot \"bar\" is registered with build, layout, paint and hide")
local holder = CF("Frame", nil, UIParent)
holder:SetSize(1198, 38)
frame = slot.build(holder, host)
ok(type(frame) == "table", "build answers the bar's frame")
slot.layout(frame, 1198, 38)
paint(nil)
local b = HB.built()
local box = b and b.box
ok(type(box) == "table" and box.kind == "EditBox", "the bar has its search box")
eq(box and box.name, "KoboldsCandleHubSearch", "the box has a frame name of its own")
ok(focused == nil, "building and painting the bar gives the box no keyboard (never on open)")
ok(box.scripts.OnTextChanged and box.scripts.OnEnterPressed and box.scripts.OnEscapePressed, "the box is Panel.searchBox's: its scripts are there")
local v = HB.view
eq(v.where, "hub", "on the map")
local function crumbTexts() local o = {} for i, c in ipairs(v.crumbs) do o[i] = tostring(c.text) end return table.concat(o, " > ") end
eq(crumbTexts(), "World > Eastern Kingdoms > Western Plaguelands", "the crumbs read World > continent > zone")
local arrows = 0
for _, c in ipairs(v.crumbs) do if c.arrow then arrows = arrows + 1 end end
eq(arrows, 3, "each crumb has its small arrow")
eq(v.about, "About this zone", "\"About this zone\" on the map")
eq(v.map, nil, "no \"Map\" on the map")
ok(v.settings == true and b.settings and b.close and b.flame and b.back and b.fwd, "the flame, Back, Forward, Settings and Close are there")
eq(b.sb.hint and b.sb.hint.text, HD.HINT, "the empty box reads the mock-up's words")
ok(v.boxW >= NS.HubBar.SIZE.boxMin and v.boxW == math.floor(v.room - v.natural) and v.crumbsW >= v.natural,
  "the box takes the room the whole trail leaves (" .. tostring(v.boxW) .. " of " .. tostring(v.room) .. ", the trail " .. string.format("%.0f", v.natural) .. ")")
ok(b.glass and type(b.glass.texture) == "string" and b.glass.texture:find("pin_ring", 1, true) and b.glassHandle and #b.glassHandle == 3,
  "the box has its magnifier, drawn from our own art")
local gp, hp = b.glass.point or {}, b.sb.hint.point or {}
ok(gp[2] == box and gp[1] == "LEFT" and gp[4] == HB.SIZE.glassX, "the magnifier sits at a fixed place in the box")
ok(box.insets and box.insets[1] == HB.SIZE.textL, "the box's text starts at a fixed inset past the magnifier (" .. tostring(box.insets and box.insets[1]) .. ")")
eq(b.close.fs.text, "", "Close is no letter")
eq(#(b.close.marks or {}), 2 * HB.SIZE.cross, "Close is a thin cross of our own squares")
eq(#(b.close.softMarks or {}), 2 * (HB.SIZE.cross - 1), "each step of the cross has its soft square, so it reads as one stroke (S11)")
ok(b.flameArt.width == 18 and b.flameArt.height == 24 and b.flameCore ~= nil, "the flame: 18 x 24 as the mock-up, with a lighter heart")
local f1, f3 = fontOf[b.pieces[1].fs] or {}, fontOf[b.pieces[3].fs] or {}
ok(f1[2] == 14 and f3[2] == 14, "the crumbs' type is the mock-up's 14 px (" .. tostring(f1[2]) .. ", " .. tostring(f3[2]) .. ")")
local face1, face3 = NS.Skin.faceOf(f1[1]), NS.Skin.faceOf(f3[1])
ok(face1 and face3 and face3[1] ~= face1[1] and tostring(face3[1]):find("FRIZ", 1, true) ~= nil,
  "where you are is in the heavier face (" .. tostring(f3[1]) .. " against " .. tostring(f1[1]) .. ")")
ok(b.pieces[1].arrow.mouse == true and type(HB.menuPress) == "function", "the small arrow takes the mouse: its list is there (S12)")
local cp = b.clip.point or {}
ok(cp[1] == "RIGHT" and cp[2] == box and cp[3] == "LEFT", "the crumbs' frame ends at the search box's left edge (a cut, never over the box)")

---------------------------------------------------------------------------------------------------------------
-- 2. The edit box rule, on this box (typing_mock.lua's checks)
---------------------------------------------------------------------------------------------------------------
local heard = {}
HB.onText(function(text) heard[#heard + 1] = text end)
local function key(bx, ch) bx.text = bx.text .. ch bx.scripts.OnTextChanged(bx, true) end
local function backspace(bx) bx.text = bx.text:sub(1, -2) bx.scripts.OnTextChanged(bx, true) end
local function press(bx)                                  -- the player clicks the box: the game gives it the keyboard
  local fn = bx.scripts and bx.scripts.OnMouseDown
  if type(fn) == "function" then fn(bx, "LeftButton") end
  bx:SetFocus()
end
local function setsWhileTyping(bx, from)
  local n = 0
  for i = (from or 0) + 1, #bx.sets do if bx.sets[i].focus then n = n + 1 end end
  return n
end
-- watch the box and every frame around it: a Hide or a ClearFocus while it is typed in would hand keys to the game
local hides, clears = 0, 0
do
  local fr = box
  while type(fr) == "table" do
    local orig = fr.Hide
    if type(orig) == "function" then rawset(fr, "Hide", function(self, ...) if focused == box then hides = hides + 1 end return orig(self, ...) end) end
    fr = fr.GetParent and fr:GetParent() or nil
  end
  local origClear = box.ClearFocus
  rawset(box, "ClearFocus", function(self) if focused == self then clears = clears + 1 end return origClear(self) end)
end
local function typeFast(bx, text, gap, what)
  local typed, lost = bx.text, nil
  for i = 1, #text do
    local ch = text:sub(i, i)
    typed = typed .. ch
    key(bx, ch)
    if bx.text ~= typed and not lost then lost = "after the key '" .. ch .. "'" end
    if gap > 0 then
      client.run(gap, 0.02)
      paint(NS.State.scopes("chrome", "view", "find", "map"))     -- a repaint of the bar between the keys
      if bx.text ~= typed and not lost then lost = "after a frame and a paint" end
    end
    if focused ~= bx and not lost then lost = "the keyboard lost after '" .. ch .. "'" end
  end
  ok(lost == nil, what .. ": every letter stays and the keyboard stays (" .. tostring(lost) .. ")")
end

press(box)
ok(focused == box, "a press gives the box the keyboard")
local from = #box.sets
local p0 = HB.paints
typeFast(box, "scarlet ", 0.1, "a key every 0.1 s")
typeFast(box, "spellbinder", 0, "a burst in one frame")
client.run(1, 0.02)
eq(box.text, "scarlet spellbinder", "the box holds what was typed")
eq(st.find, "", "typing commits nothing (Enter only)")
eq(st.view, "zone", "typing does not take the map away")
eq(setsWhileTyping(box, from), 0, "the addon never set the box's text while it had the keyboard")
ok(HB.paints > p0, "the bar was repainted while the keys came (" .. (HB.paints - p0) .. " paints)")
ok(focused == box, "the repaints left the keyboard with the box")
eq(heard[#heard], "scarlet spellbinder", "NS.HubBar.onText hears every change")
eq(#heard, #"scarlet spellbinder", "one call a key")
-- the state's own signals (every one, "find" too) and a whole repaint while a key waits: the box is the player's
key(box, "s")
st:emit(NS.State.scopes("chrome", "view", "list", "map", "marks", "box", "find"))
paint(nil)
slot.layout(frame, 900, 38)
slot.layout(frame, 1198, 38)
eq(box.text, "scarlet spellbinders", "a paint, a layout and the state's signals do not put older text back")
ok(focused == box, "and do not take the keyboard")
-- a change of where (the hub's own news): the bar repaints, the box keeps the keyboard and the letters
Hub.set(true)
Hub.go("creature", 1535)
ok(HB.view.where == "page", "the window moved to a page while the box was typed in")
key(box, "!")
backspace(box)
Hub.go("hub")
ok(HB.view.where == "hub", "and back to the map")
eq(box.text, "scarlet spellbinders", "moving between the map and a page kept every letter")
ok(focused == box, "and the keyboard")
eq(setsWhileTyping(box, from), 0, "no SetText across the moves")
-- a crumb pressed while the box has the keyboard (in the game a click on a button leaves the keyboard where it is):
-- the zone changes ("find" is sent), the text and the keyboard stay (review S02, must fix 1)
opened = {}
b.pieces[2].b.scripts.OnClick(b.pieces[2].b)
eq(opened[1], "m1415", "a crumb pressed while typing shows that map")
eq(box.text, "scarlet spellbinders", "a crumb pressed while typing keeps every letter")
ok(focused == box, "and the keyboard")
st:setZone("m1422", "pick")                                  -- a zone picked on the map while typing: the same
eq(box.text, "scarlet spellbinders", "a zone picked on the map while typing keeps every letter")
eq(setsWhileTyping(box, from), 0, "no SetText for the zone changes")
eq(hides, 0, "nothing hid the box or a frame around it while it was typed in")
eq(clears, 0, "nothing cleared its focus while it was typed in")
-- sync() leaves a box with the keyboard alone
st.find = "something else"
eq(HB.sync(), false, "sync() while the box has the keyboard does nothing")
eq(box.text, "scarlet spellbinders", "and the box is untouched")
st.find = ""
-- Enter: the search, the Search view, the keyboard back to the game
box.scripts.OnEnterPressed(box)
eq(st.find, "scarlet spellbinders", "Enter commits what the box holds")
eq(st.view, "search", "Enter opens the Search view")
ok(focused == nil, "Enter gives the keyboard back")
eq(HB.view.where, "view", "the bar now shows a view")
eq(HB.view.map, "Map", "a view: \"Map\" leads back")
eq(HB.view.about, nil, "a view: no \"About this zone\"")
eq(box.text, "scarlet spellbinders", "the box keeps the words")
-- Search, then "Map", then Enter with the same words: the search opens again (review S02, must fix 2)
b.mapB.b.scripts.OnClick(b.mapB.b)
eq(st.view, "zone", "\"Map\" leaves the Search view")
eq(st.find, "scarlet spellbinders", "and the search and the box keep the words")
press(box)
box.scripts.OnEnterPressed(box)
eq(st.view, "search", "Enter on the same words opens the Search view again")
eq(st.find, "scarlet spellbinders", "with the same search")
ok(focused == nil, "and gives the keyboard back")
-- the same after Back from the Search view
Hub.back()
ok(st.view ~= "search", "Back leaves the Search view (" .. tostring(st.view) .. ")")
press(box)
box.scripts.OnEnterPressed(box)
eq(st.view, "search", "Enter after Back opens the Search view again")
-- an empty box and no search: Enter opens nothing
st:setFind("")
st:setView("zone")
press(box)
box.scripts.OnEnterPressed(box)
eq(st.view, "zone", "Enter in an empty box with no search opens nothing")
eq(box.text, "", "the box was emptied by clearing the search while nobody typed")
st:setFind("scarlet spellbinders")
-- (S14's line, S11 fix round) Escape with the suggestions open closes them first: the box keeps the keyboard and
-- its text; with no list open Escape is the box's own, as before
do
  local realS = NS.HubSuggest
  local open = true
  NS.HubSuggest = { escape = function() if open then open = false return true end return false end }
  press(box)
  key(box, "x")
  local was = box.text
  box.scripts.OnEscapePressed(box)
  ok(focused == box and box.text == was and not open, "Escape with the suggestions open closes them; the box keeps the keyboard and its text")
  box.scripts.OnEscapePressed(box)
  ok(focused == nil, "a second Escape (no list open) gives the keyboard back")
  backspace(box)
  NS.HubSuggest = realS
end
-- Escape gives the keyboard back too, and nothing is searched
press(box)
key(box, "x")
box.scripts.OnEscapePressed(box)
ok(focused == nil, "Escape gives the keyboard back")
eq(st.find, "scarlet spellbinders", "Escape searches nothing")
backspace(box)
-- a command's search writes the box when the player is not typing in it
st:setFind("boar")
eq(box.text, "boar", "a command's search shows in the box when nobody types in it")
st.find = "wolf"
eq(HB.sync(), true, "sync() with the box left alone writes the state's text")
eq(box.text, "wolf", "sync() wrote it")
st:setFind("")
st:setView("zone")
-- opened again: the window shown fresh never hands the box the keyboard
holder:Hide()
slot.hide(frame)
holder:Show()
paint(nil)
ok(focused == nil, "the bar shown again: no box has the keyboard")
press(box)
slot.hide(frame)
ok(focused == nil, "the window hiding gives the keyboard back to the game")
paint(nil)
ok(focused == nil, "and a paint after it takes nothing")
-- no other box of the addon was given the keyboard on the way
local others = 0
for _, bx in ipairs(boxes) do if bx ~= box and bx.sets and #bx.sets > 0 and focused == bx then others = others + 1 end end
eq(others, 0, "no other box holds the keyboard")

---------------------------------------------------------------------------------------------------------------
-- 3. Back and Forward, lit as NS.Hub says, and pressed
---------------------------------------------------------------------------------------------------------------
local function agree(what)
  paint(nil)
  ok(b.back.on == Hub.canBack() and b.fwd.on == Hub.canForward() and HB.view.back == Hub.canBack()
    and HB.view.forward == Hub.canForward(), what .. ": Back " .. tostring(b.back.on) .. ", Forward " .. tostring(b.fwd.on) .. " as Hub says")
end
Wiki.reset()
st:setView("zone")
agree("the map, no history")
ok(b.back.on == false and b.fwd.on == false, "the map with no history: Back and Forward dark")
Hub.go("place", 1422)
agree("a page")
ok(b.back.on == true and b.fwd.on == false, "a page after the map: Back lit, Forward dark")
b.back.b.scripts.OnClick(b.back.b)
eq(HB.view.where, "hub", "pressing Back went back to the map")
agree("after Back")
ok(b.fwd.on == true, "Forward is lit after Back")
b.fwd.b.scripts.OnClick(b.fwd.b)
eq(HB.view.where, "page", "pressing Forward went to the page again")
agree("after Forward")
local fwdCalls, keepFwd = 0, Hub.forward
Hub.forward = function(...) fwdCalls = fwdCalls + 1 return keepFwd(...) end
ok(b.fwd.on == false, "at the end of the history Forward is dark")
b.fwd.b.scripts.OnClick(b.fwd.b)
Hub.forward = keepFwd
eq(fwdCalls, 0, "a dark Forward does nothing when pressed")
-- map, page, map: Back, Back, Forward
Wiki.reset()
Hub.go("hub")
Hub.go("place", 1422)
Hub.go("hub")
agree("map, page, map")
b.back.b.scripts.OnClick(b.back.b)
eq(HB.view.where, "page", "Back from the second map: the page")
agree("after one Back")
b.back.b.scripts.OnClick(b.back.b)
eq(HB.view.where, "hub", "Back again: the first map")
agree("after two Backs")
ok(b.back.on == false and b.fwd.on == true, "at the start: Back dark, Forward lit")
b.fwd.b.scripts.OnClick(b.fwd.b)
eq(HB.view.where, "page", "Forward: the page again")
agree("after Back, Back, Forward")
ok(b.back.on == true and b.fwd.on == true, "in the middle: both lit")
Hub.go("place", 1422)

-- on a page: its crumbs are its breadcrumb; an earlier one opens its page; "Map" goes back to the map
eq(HB.view.map, "Map", "a page: \"Map\"")
local pc = HB.view.crumbs
ok(#pc >= 2 and pc[1].open == true and pc[#pc].open == false, "a page: the earlier crumbs can be pressed, the page itself cannot")
local piece1 = b.pieces[1]
piece1.b.scripts.OnClick(piece1.b)
ok(Wiki.current() and Wiki.current().kind == pc[1].link.kind, "pressing the page's first crumb opens its page (" .. tostring(Wiki.current() and Wiki.current().kind) .. ")")
paint(nil)
b.mapB.b.scripts.OnClick(b.mapB.b)
eq(HB.view.where, "hub", "\"Map\" goes back to the map")

-- on the map: a crumb shows that map; "About this zone" opens the zone's page
opened = {}
st:setZone("m1422", "pick")
paint(nil)
b.pieces[2].b.scripts.OnClick(b.pieces[2].b)
eq(opened[1], "m1415", "pressing Eastern Kingdoms shows our map of the continent")
eq(HB.view.crumbs[#HB.view.crumbs].text, "Eastern Kingdoms", "and the crumbs follow")
st:setZone("m1422", "pick")
b.about.b.scripts.OnClick(b.about.b)
ok(Wiki.current() and Wiki.current().kind == "place" and Wiki.current().id == 1422, "\"About this zone\" opens the zone's page (place 1422)")
eq(HB.view.where, "page", "and the window shows it")
Hub.go("hub")
-- Kalimdor: no map of ours, so its crumb opens its page (place 1414, the atlas)
local kz
for _, k in ipairs({ "m1411", "m1413", "m1438" }) do if NS.DB.zone(k) and NS.WikiPlaceData.continentOf(k) == 1414 then kz = k break end end
st:setZone(kz, "pick")
eq(HB.view.crumbs[2] and HB.view.crumbs[2].text, "Kalimdor", "a Kalimdor zone: the continent crumb reads Kalimdor")
ok(HB.view.crumbs[2].open == true and HB.view.crumbs[2].zone == nil, "Kalimdor's crumb can be pressed, and is no map of ours")
ok(b.pieces[2].b.mouse == true, "so it takes the mouse")
opened = {}
b.pieces[2].b.scripts.OnClick(b.pieces[2].b)
eq(#opened, 0, "pressing Kalimdor's crumb shows no map")
ok(Wiki.current() and Wiki.current().kind == "place" and Wiki.current().id == 1414, "it opens Kalimdor's page, place 1414")
eq(HB.view.where, "page", "and the window shows it")
Hub.go("hub")
st:setZone(kz, "pick")
eq(HB.pressCrumb({ text = "x", open = false, link = { kind = "home" } }), false, "pressCrumb refuses a crumb that is not open")
-- the small arrow hands its crumb and itself to NS.HubBar.menuPress (S02's seam, S12's list); without the window
-- (this stand-in host) the list is refused and nothing is built
local realPress = HB.menuPress
eq(select(2, HB.menuOpen(HB.view.crumbs[1] and b.pieces[1].crumb, b.pieces[1].arrow)), "no window", "no window: no list opens (a popup needs the window)")
local got
HB.menuPress = function(c, a) got = { c = c, a = a } end
paint(nil)
ok(b.pieces[3].arrow.mouse == true, "with S12's list the arrow takes the mouse")
b.pieces[3].arrow.scripts.OnClick(b.pieces[3].arrow)
ok(got and got.c and got.c.current == true and got.a == b.pieces[3].arrow, "S12's seam: the arrow hands its crumb and itself to NS.HubBar.menuPress")
HB.menuPress = nil
paint(nil)
ok(b.pieces[3].arrow.mouse == false, "with no menuPress the arrow takes no mouse (S02's rule)")
HB.menuPress = realPress
paint(nil)
-- the flame opens the home page; Settings and Close do what they name
st:setZone("m1422", "pick")
b.flame.scripts.OnClick(b.flame)
eq(Wiki.current() and Wiki.current().kind, "home", "the flame opens the Compendium's home page")
Hub.go("hub")
local setOpen, closed = 0, nil
local keepS, keepW = NS.Settings.open, NS.Window.toggle
NS.Settings.open = function() setOpen = setOpen + 1 return true end
local focusAtClose = "not called"
NS.Window.toggle = function(v) closed = v focusAtClose = focused return false end
b.settings.b.scripts.OnClick(b.settings.b)
press(box)                                                    -- Close clicked while the box has the keyboard
b.close.b.scripts.OnClick(b.close.b)
NS.Settings.open, NS.Window.toggle = keepS, keepW
eq(setOpen, 1, "Settings opens the settings")
eq(closed, false, "Close closes the window (NS.Window.toggle(false))")
eq(focusAtClose, nil, "Close gives the keyboard back before the window closes")
Hub.set(false)

---------------------------------------------------------------------------------------------------------------
-- 4. Five long crumbs: cut, and the box keeps its least width
---------------------------------------------------------------------------------------------------------------
do
  local keepModel = HD.model
  local function long(h)
    local m = keepModel(h)
    m.where, m.about, m.map, m.box = "page", nil, { label = "Map" }, "wide"
    m.crumbs = {}
    for i, s in ipairs({ "Classes and races of the whole world", "Dungeons and raids of Eastern Kingdoms",
      "The Scarlet Monastery and its Cathedral", "Scarlet Commander Mograine's Quarters", "High Inquisitor Whitemane's Chapel" }) do
      m.crumbs[i] = { text = s, link = (i < 5) and { kind = "home" } or nil, open = i < 5, current = i == 5, menu = "zones" }
    end
    return m
  end
  -- the whole trail, cut, with its separators, gaps and arrows, inside the crumbs' room (the clip is only the last guard)
  local function fits(what, wantCut)
    local cut, sum = 0, 0
    for _, c in ipairs(HB.view.crumbs) do
      if c.cut then cut = cut + 1 end
      sum = sum + (c.width or 0)
    end
    local v = HB.view
    ok(cut >= wantCut, what .. ": cut (" .. cut .. " of 5)")
    ok(v.boxW >= HB.SIZE.boxMin, what .. ": the box keeps its least width (" .. tostring(v.boxW) .. ")")
    ok(sum + v.fixed <= v.crumbsW + 0.5, what .. ": the cut trail fits its room (" ..
      string.format("%.0f + %.0f of %.0f", sum, v.fixed, v.crumbsW) .. ")")
    ok(HB.view.crumbs[5].width >= HB.view.crumbs[1].width, what .. ": where you are keeps the most")
  end
  HD.model = long
  paint(nil)
  fits("five long crumbs at 1198", 4)
  slot.layout(frame, 940, 38)                                -- the window's least width
  paint(nil)
  fits("five long crumbs at 940", 5)
  ok(HB.view.room < 700, "at 940 the room is small (" .. tostring(HB.view.room) .. ")")
  slot.layout(frame, 3400, 38)
  paint(nil)
  local cut34 = 0
  for _, c in ipairs(HB.view.crumbs) do if c.cut then cut34 = cut34 + 1 end end
  eq(cut34, 0, "five long crumbs at 3400: nothing cut")
  ok(HB.view.boxW == math.floor(HB.view.room - HB.view.natural), "at 3400 the box takes everything the trail leaves (" .. tostring(HB.view.boxW) .. ")")
  HD.model = keepModel
  slot.layout(frame, 1198, 38)
  paint(nil)
  local after = 0
  for _, c in ipairs(HB.view.crumbs) do if c.cut then after = after + 1 end end
  eq(after, 0, "back to three short crumbs: nothing is cut")
  -- no zone: no "About this zone", and the box reaches Settings (no gap where the hidden button would be)
  st.zone = nil
  paint(nil)
  eq(HB.view.about, nil, "no zone: no \"About this zone\"")
  local bp = box.point or {}
  ok(bp[1] == "RIGHT" and bp[2] == b.settings.b and bp[3] == "LEFT", "no zone: the box's right edge is at Settings")
  st:setZone("m1422", "pick")
  bp = box.point or {}
  ok(bp[2] == b.about.b, "a zone again: the box's right edge is at \"About this zone\"")
end

---------------------------------------------------------------------------------------------------------------
-- 5. The crumbs' lists (S12 and its fix round), with the real window, hub on: the popup way, one list at a time, the
-- narrowing box (the game's auto focus honoured), the history, a follow, the continents' swap, a page's lists, the edges
---------------------------------------------------------------------------------------------------------------
do
  local function frames(sec) client.run(sec or 0.1, 1 / 60) end
  _G.KC_WIDGET_LEVELS = true                     -- frame levels answered: each line a level above the list
  S.maps[1415] = S.maps[1415] or { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  _G.C_Texture = { GetAtlasInfo = function(a) if a == "QuestBG-Parchment" or a == "questnormal" or a == "questturnin" then return { width = 32, height = 32 } end end }
  _G.InCombatLockdown = function() return false end
  _G.IsInInstance = function() return false, "none" end
  _G.GetScreenWidth = function() return 1920 end
  _G.GetScreenHeight = function() return 1080 end
  C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
  -- from here on a texture remembers its layer and a font string every anchor it was given; and an edit box takes the
  -- keyboard as the game's does: its auto focus is ON unless switched off, and it takes the keyboard when its frame
  -- is shown (the game's EditBox; review S12, SF5 i)
  local autoBoxes = {}
  local CF2 = _G.CreateFrame
  _G.CreateFrame = function(kind, name, parent, ...)
    local fr = CF2(kind, name, parent, ...)
    fr.texs = {}
    local ct = fr.CreateTexture
    fr.CreateTexture = function(self, nm, layer, ...)
      local tx = ct(self, nm, layer, ...)
      tx.layer = layer
      self.texs[#self.texs + 1] = tx
      return tx
    end
    local cfs = fr.CreateFontString
    fr.CreateFontString = function(self, ...)
      local fs = cfs(self, ...)
      fs.pts = {}
      fs.SetPoint = function(me, ...) me.point = { ... } me.pts[#me.pts + 1] = { ... } end
      fs.ClearAllPoints = function(me) me.point = nil me.pts = {} end
      return fs
    end
    if kind == "EditBox" then
      fr.autoFocus, fr.boxParent = true, parent
      fr.SetAutoFocus = function(self, v) self.autoFocus = v and true or false end
      autoBoxes[#autoBoxes + 1] = fr
    else
      local show = fr.Show
      fr.Show = function(self, ...)
        local r = show(self, ...)
        for _, b in ipairs(autoBoxes) do if b.boxParent == self and b.autoFocus then b:SetFocus() end end
        return r
      end
    end
    return fr
  end
  local okP = client.kdb.part("KoboldDB_Compendium")
  ok(okP, "the Compendium part loads (its hidden list: only the raids known open)")
  HD.forget()
  if NS.WikiDungeon and NS.WikiDungeon.forget then NS.WikiDungeon.forget() end

  -- the hub off: nothing of the lists exists (built on the first press with a window)
  ok(HB.menuShown() == false and HB.menuLog.opened == 0 and HB.menuView.lines == nil, "the hub off: no list was ever opened or drawn")

  local W = NS.Window
  Wiki.reset()
  focused = nil
  S.map = 1422
  client.fire("ZONE_CHANGED_NEW_AREA")
  -- (2026-12-14) a window nobody resized is taller now (the hub's default), and a crumb's list then shows more lines:
  -- this block's window is the size it was written for, saved as a player's own resize would save it
  do
    local st = type(NS.settings) == "function" and NS.settings() or nil
    if type(st) == "table" then
      st.candleWin = type(st.candleWin) == "table" and st.candleWin or {}
      st.candleWin.w, st.candleWin.h = 1200, 740
    end
  end
  client.slash("hub on")
  if not (W.frame() and W.frame().shown) then client.slash("") end
  frames(0.3)
  local wst = W.state
  ok(W.frame() and W.frame().shown and Hub.where() == "hub" and wst.zone == "m1422", "the real window on the map of Western Plaguelands ("
    .. tostring(wst.zone) .. ")")
  local B = HB.built()
  local sbox = B.box
  local function piece(level) for _, p in ipairs(B.pieces) do if p.crumb and p.crumb.level == level then return p end end end
  local function press(level) local p = piece(level) p.arrow.scripts.OnClick(p.arrow) return p end
  local function view() return HB.menuView end
  local function lineText(l) return l.head and ("[" .. l.text .. "]") or (l.text .. (l.cur and "*" or "")) end
  local function says(n) local o2 = {} for i, l in ipairs(view().lines or {}) do if i <= (n or 6) then o2[#o2 + 1] = lineText(l) end end return table.concat(o2, ", ") end
  local mframe
  local function rowOf(text)
    for _, r in ipairs(HB.menuRows()) do if r.b.shown ~= false and r.line and r.line.text == text then return r end end
  end
  local function rowTo(text)                     -- the row of a line, scrolled to when it is not in view
    local r = rowOf(text)
    local n = 0
    while not r and n < 60 do HB.menuScroll(1) r = rowOf(text) n = n + 1 end
    return r
  end

  -- the tooltips say what each arrow lists (review S12, SF1)
  eq(HB.menuTip(piece("world").crumb) .. " | " .. HB.menuTip(piece("continent").crumb) .. " | " .. HB.menuTip(piece("zone").crumb),
    "Every place, by continent | The continents | The places of this continent", "each arrow's tooltip says what it lists")

  -- World's arrow: every place by continent; through the window's popup; the catcher up
  ok(focused == nil, "the window opened: no box has the keyboard")
  local wp = press("world")
  local pf, pkind = W.popupShown()
  ok(HB.menuShown() and pkind == "crumbs", "World's arrow opens its list through the window's popup (kind " .. tostring(pkind) .. ")")
  mframe = pf
  ok(W.built().catcher.shown == true, "the window's catcher is up while the list shows (a click outside closes it)")
  ok(view().all > 90 and rowOf("Western Plaguelands") and rowOf("Western Plaguelands").line.cur,
    "World's list: every place (" .. tostring(view().all) .. " lines), the gold Western Plaguelands in view")
  ok(focused == nil, "the list opening gave no box the keyboard (its auto focus is off: the game's would take it)")
  -- the popup rule: each line its own button a level above the list's own, its hover a BACKGROUND fill, no HIGHLIGHT
  do
    local lv = mframe:GetFrameLevel()
    local rows = HB.menuRows()
    local above, layers, hov = #rows > 0, true, true
    local head
    for _, r in ipairs(rows) do
      if r.b.shown then
        if not (r.b:GetFrameLevel() > lv) then above = false end
        for _, tx in ipairs(r.b.texs or {}) do if tx.layer == "HIGHLIGHT" then layers = false end end
        if r.bg.layer ~= "BACKGROUND" then layers = false end
        if r.line and r.line.head then head = head or r end
      end
    end
    ok(above, "each line is its own button a level above the list's (" .. tostring(lv) .. ")")
    ok(layers, "each line's hover is a BACKGROUND texture; no HIGHLIGHT texture on a line")
    local r = rowOf("Western Plaguelands")
    r.b.scripts.OnEnter(r.b)
    hov = r.bg.shown == true
    r.b.scripts.OnLeave(r.b)
    ok(hov and r.bg.shown == false, "the hover fill shows under the mouse and goes when it leaves")
    ok(head and head.b.mouse == false, "a heading takes no mouse")
    ok(HB.menuBox():GetFrameLevel() > lv, "the narrowing box is a level above the list too")
  end
  -- the same arrow again closes it; a click outside (the catcher) closes it; one list at a time
  wp.arrow.scripts.OnClick(wp.arrow)
  ok(not HB.menuShown() and W.popupShown() == nil, "the same arrow again closes the list")
  press("world")
  W.built().catcher.scripts.OnClick(W.built().catcher)
  ok(not HB.menuShown() and W.built().catcher.shown ~= true, "a click outside the list closes it, and the catcher goes")
  press("world")
  press("continent")
  ok(HB.menuShown() and view().crumb == "Eastern Kingdoms" and W.popupShown() == mframe, "another crumb's arrow: its own list, the first one closed (one at a time)")
  eq(says(), "Eastern Kingdoms*, Kalimdor, Elsewhere", "the continent's arrow: the continents (its siblings) and Elsewhere, the current one gold")
  ok(view().lines[2].count == HB.SEP and view().h < 120, "a continent's line marks that it opens a list; the list is as short as its lines (" .. tostring(view().h) .. ")")
  -- Escape: the window's order closes the list first, the window stays
  eq(W.escape("test"), "popup", "Escape with the list open closes the list first")
  ok(not HB.menuShown() and W.frame().shown, "and the window stays")

  -- (review S12, MF2) from Western Plaguelands a Kalimdor zone is two presses away: the continent's arrow, Kalimdor
  -- (the list swaps in place), The Barrens or Durotar: on our map, one step on the history
  do
    Wiki.reset()
    -- no news is sent first: the window records its zone at its first paint (Window.lua, fixed 2026-12-14), so the
    -- first pick after opening is a real history step
    press("continent")
    local kr = rowOf("Kalimdor")
    local stepsBefore = HB.menuLog.moved
    kr.b.scripts.OnClick(kr.b)
    ok(HB.menuShown() and view().into == 1414 and view().lines[1].back and W.popupShown() == mframe,
      "Kalimdor pressed: the same list, swapped to Kalimdor's places, \"" .. tostring(view().lines[1].text) .. "\" on top")
    eq(HB.menuLog.moved, stepsBefore, "the swap moved nothing (no page, no map)")
    local back = rowOf(view().lines[1].text)
    back.b.scripts.OnClick(back.b)
    eq(says(), "Eastern Kingdoms*, Kalimdor, Elsewhere", "\"Continents\" on top swaps back to the continents")
    local ek = rowOf("Eastern Kingdoms")
    ek.b.scripts.OnClick(ek.b)
    ok(HB.menuShown() and view().into == 1415 and rowTo("Western Plaguelands") and rowOf("Western Plaguelands").line.cur,
      "the gold continent pressed swaps too (it does not shut the list): its places, the zone gold (review S12, SF2)")
    rowOf(view().lines[1].text).b.scripts.OnClick(rowOf(view().lines[1].text).b)
    rowOf("Kalimdor").b.scripts.OnClick(rowOf("Kalimdor").b)
    local du = rowTo("Durotar")
    ok(du and du.line.zone == "m1411", "Durotar is a line of Kalimdor's places: our map of it")
    du.b.scripts.OnClick(du.b)
    frames(0.1)
    ok(wst.zone == "m1411" and Hub.where() == "hub" and not HB.menuShown(), "Durotar picked: our map of it, the list closed")
    local cb = Hub.canBack()
    Hub.back()
    frames(0.1)
    eq(wst.zone, "m1422", "Back lands on Western Plaguelands (could go back: " .. tostring(cb) .. ")")
    Hub.forward()
    frames(0.1)
    eq(wst.zone, "m1411", "Forward on Durotar")
    Hub.back()
    frames(0.1)
    -- "About Kalimdor", the quiet last line: its page
    press("continent")
    rowOf("Kalimdor").b.scripts.OnClick(rowOf("Kalimdor").b)
    local about = rowTo("About Kalimdor")
    ok(about and about.line.about and about.fs.point and true, "Kalimdor's places end with \"About Kalimdor\"")
    about.b.scripts.OnClick(about.b)
    frames(0.1)
    ok(W.currentView().key == "wiki" and Wiki.current().kind == "place" and Wiki.current().id == 1414 and not HB.menuShown(),
      "\"About Kalimdor\": its page, in the same window")
    Hub.back()
    frames(0.1)
    eq(wst.zone, "m1422", "Back again: the map of Western Plaguelands")
  end

  -- a list that opens under a search box with the keyboard does not take it; the suggestions and a crumb's list are
  -- never open together (the window's one popup)
  sbox:SetFocus()
  press("zone")
  ok(HB.menuShown() and focused == sbox, "the list opened while the search box had the keyboard: the box keeps it")
  local HS = NS.HubSuggest
  if HS and HS.onText and HS.shown then
    for _, c in ipairs({ "s", "c", "a" }) do sbox.text = sbox.text .. c sbox.scripts.OnTextChanged(sbox, true) end
    ok(HS.shown() and not HB.menuShown(), "typing in the search box: the suggestions open and the crumb's list closes")
    press("zone")
    ok(HB.menuShown() and not HS.shown(), "a crumb's arrow then: its list opens and the suggestions close")
    ok(focused == sbox, "the search box kept the keyboard all along")
    HB.menuClose("test")
    sbox.text = "" sbox.scripts.OnTextChanged(sbox, true)
  end
  sbox:ClearFocus()
  sbox.text = ""

  -- the narrowing box: the keyboard only on the player's click; typing narrows the lines and never loses a letter or
  -- the keyboard to a repaint; Escape clears, then gives the keyboard back and closes; Enter picks the first place
  press("zone")
  local mbox = HB.menuBox()
  ok(focused == nil, "the narrowing box does not take the keyboard when the list opens")
  -- (review S12, SF4) no heading alone at the foot: Dungeons would be the 28th line, its places out of view
  local lastL = view().lines[#view().lines]
  ok(view().scroll and lastL and not lastL.head, "the last line in view is no heading (it is " .. tostring(lastL and lastL.text) .. ")")
  local fullH = HB.menuFrame():GetHeight()
  local sets0 = #mbox.sets
  mbox.scripts.OnMouseDown(mbox, "LeftButton")
  ok(focused == mbox, "a click in the narrowing box gives it the keyboard")
  local function key(ch) mbox.text = mbox.text .. ch mbox.scripts.OnTextChanged(mbox, true) end
  key("w") key("e")
  ok(view().total < view().all and focused == mbox, "two letters typed: the list narrows (" .. view().total .. " of " .. view().all .. "), the box keeps the keyboard")
  eq(says(), "[Zones], Western Plaguelands*, Westfall, Wetlands, [Dungeons], Excavation Site: Wetlands", "narrowed by \"we\": the names that hold it, any case")
  ok(HB.menuFrame():GetHeight() < fullH and HB.menuFrame():GetHeight() == view().h,
    "(review S12, SF3) the narrowed list shrinks to its lines (" .. tostring(HB.menuFrame():GetHeight()) .. " from " .. tostring(fullH) .. "), its top where it was")
  -- repaints around the keys: the state's news, the bar, the counts arriving
  wst:emit(NS.State.scopes("chrome", "view", "list", "map", "marks", "box", "find"))
  for _ = 1, 50 do if not NS.Counts.step() then break end end
  frames(0.2)
  key("s")
  ok(mbox.text == "wes" and focused == mbox and HB.menuShown(), "repaints, the counts and a frame between the keys: every letter and the keyboard stay")
  local typedSets = 0
  for i = sets0 + 1, #mbox.sets do if mbox.sets[i].focus then typedSets = typedSets + 1 end end
  eq(typedSets, 0, "nothing set the narrowing box's text while it had the keyboard")
  -- the counts: the old zone list's done / total, in a column of their own at the right; the name ends at its left edge
  do
    local r = rowOf("Western Plaguelands")
    local c = r and r.count.text
    ok(c and c:match("^%d+ / %d+$") and r.count.shown, "a zone's line shows its count once counted (" .. tostring(c) .. ")")
    local rightOnCount = false
    for _, pnt in ipairs(r.fs.pts) do if pnt[1] == "RIGHT" and pnt[2] == r.count and pnt[3] == "LEFT" then rightOnCount = true end end
    ok(rightOnCount and r.count.point[1] == "RIGHT" and r.count.point[2] == r.b, "the count is anchored to the line's right edge and the name ends at the count's own left edge")
  end
  -- (review S12, MF1) the map follows the CHARACTER into Tirisfal Glades while the player types: the list stays, the box
  -- keeps the keyboard and its letters, only the gold line moves
  do
    local closedBefore = HB.menuLog.closed
    S.map = 1420
    client.fire("ZONE_CHANGED_NEW_AREA")
    frames(0.5)                                  -- the window's follow comes Win.LATER (0.3 s) after the event
    ok(wst.zone == "m1420" and wst.zoneHow == "follow", "the map followed the character into Tirisfal Glades (" .. tostring(wst.zone) .. ", " .. tostring(wst.zoneHow) .. ")")
    ok(HB.menuShown() and HB.menuLog.closed == closedBefore, "a follow leaves the list open (" .. tostring(HB.menuLog.last) .. ")")
    ok(focused == mbox and mbox.text == "wes", "a follow leaves the narrowing box its keyboard and its letters")
    key("t")
    ok(focused == mbox and mbox.text == "west" and view().total < view().all, "the next letter goes into the box, not to the game")
    mbox.scripts.OnEscapePressed(mbox)
    local tg, wpl = rowTo("Tirisfal Glades"), rowTo("Western Plaguelands")
    ok(tg and tg.line.cur and wpl and not wpl.line.cur and focused == mbox, "only the gold line moved: Tirisfal Glades now")
    -- the player's own change closes it: a map step of the player's (a pick)
    wst:setZone("m1422", "pick")
    frames(0.1)
    ok(not HB.menuShown() and focused == nil, "a zone change the player made closes the list and gives the keyboard back")
    S.map = 1422
    client.fire("ZONE_CHANGED_NEW_AREA")
    frames(0.5)
  end
  press("zone")
  mbox.scripts.OnMouseDown(mbox, "LeftButton")
  key("w") key("e") key("s")
  mbox.scripts.OnEscapePressed(mbox)
  ok(mbox.text == "" and focused == mbox and HB.menuShown() and view().total == view().all, "Escape with text: the text goes, the keyboard stays, the whole list is back")
  mbox.scripts.OnEscapePressed(mbox)
  ok(focused == nil and not HB.menuShown(), "Escape with nothing typed: the keyboard goes back and the list closes")
  -- Enter picks the first place listed: a zone step on the history (zone A, B, Back to A, Forward to B)
  Wiki.reset()
  press("zone")
  mbox.scripts.OnMouseDown(mbox, "LeftButton")
  for _, ch in ipairs({ "w", "e", "s", "t", "f" }) do key(ch) end
  mbox.scripts.OnEnterPressed(mbox)
  frames(0.1)
  ok(focused == nil and not HB.menuShown(), "Enter gives the keyboard back and closes the list")
  eq(wst.zone, "m1436", "Enter picked the first place listed: Westfall, on the map")
  ok(Hub.where() == "hub" and HB.view.crumbs[#HB.view.crumbs].text == "Westfall", "the whole window shows Westfall (the bar follows)")
  ok(Hub.canBack(), "the pick is a step: Back is lit")
  Hub.back()
  frames(0.1)
  eq(wst.zone, "m1422", "Back lands on the zone before (Western Plaguelands)")
  Hub.forward()
  frames(0.1)
  eq(wst.zone, "m1436", "Forward on the zone picked (Westfall)")
  -- a click on a line: a dungeon shows its map in our window; then picking the current place is no step
  press("zone")
  local strat = rowTo("Stratholme")
  ok(strat ~= nil, "Stratholme is a line of the zone's list (scrolled to)")
  strat.b.scripts.OnClick(strat.b)
  frames(0.1)
  ok(wst.zone == "m317" and W.currentView().key == "zone" and not HB.menuShown(), "a dungeon picked: its map in our window (" .. tostring(wst.zone) .. ")")
  local before = Wiki.current()
  local steps, realStep = 0, Hub.zoneStep
  Hub.zoneStep = function(...) steps = steps + 1 return realStep(...) end
  press("zone")
  local cur = nil
  for _, r in ipairs(HB.menuRows()) do if r.b.shown and r.line and r.line.cur then cur = r end end
  ok(cur and cur.line.text == "Stratholme" and view().off > 0, "the dungeon's own line is gold, and the long list opened scrolled to it ("
    .. tostring(view().off) .. ")")
  local moved = HB.menuLog.moved
  if cur then cur.b.scripts.OnClick(cur.b) end
  frames(0.1)
  Hub.zoneStep = realStep
  local now = Wiki.current()
  ok(wst.zone == "m317" and steps == 0 and now and before and now.kind == before.kind and now.id == before.id
    and not Hub.canForward() and not HB.menuShown(),
    "picking the place shown now: the list closes, nothing moves, no step on the history (" .. steps .. " steps)")
  eq(HB.menuLog.moved, moved, "(review S12, SF5 iii) the place shown now pressed: the map is not asked again (no re-zoom)")
  -- scrolling: a long list scrolls by whole lines (the wheel: three a notch), the thumb shows where
  wst:setZone("m1422", "pick")
  frames(0.1)
  press("zone")
  ok(view().scroll == true and view().rows < view().all, "the zone's list is longer than the room: it scrolls (" .. view().rows .. " of " .. view().all .. " lines)")
  local first = view().lines[1].text
  HB.menuFrame().scripts.OnMouseWheel(HB.menuFrame(), -1)
  ok(view().off == 3 and view().lines[1].text ~= first, "the wheel scrolls three lines (" .. tostring(view().off) .. ")")
  HB.menuScroll(1000)
  eq(view().off, view().all - view().rows, "it never scrolls past the last line")
  ok(HB.menuThumb().shown, "the thumb shows where the lines are")
  HB.menuClose("test")
  -- the open time of the longest list (World's), cold
  do
    -- counted, not timed (a wall-clock limit fails at random on a busy machine): the time is the NOTE below
    local realZones, reads = NS.DB.zones, 0
    NS.DB.zones = function(...) reads = reads + 1 return realZones(...) end
    HD.forget()
    local t0 = os.clock()
    press("world")
    local ms = (os.clock() - t0) * 1000
    NS.DB.zones = realZones
    ok(HB.menuShown() and reads == 1, "the longest list (" .. tostring(view().all) .. " lines) opens with its places read fresh, once (" .. reads .. ")")
    io.stderr:write(string.format("NOTE hubbar_mock: World's list (%d lines, %d drawn) opened cold in %.1f ms\n", view().all, view().rows, ms))
    HB.menuClose("test")
  end
  -- on a page: the place crumbs keep their lists; a line opens that place's page, the page stays a page
  Hub.go("place", 1422)
  frames(0.1)
  ok(Hub.where() == "page" and piece("continent") and piece("continent").crumb.menu == "continents", "a place's page: its continent crumb has its list")
  press("continent")
  rowOf("Eastern Kingdoms").b.scripts.OnClick(rowOf("Eastern Kingdoms").b)
  local wf = rowTo("Westfall")
  ok(wf and wf.line.link and wf.line.zone == nil, "on a page a line is that place's page")
  wf.b.scripts.OnClick(wf.b)
  frames(0.1)
  ok(Hub.where() == "page" and Wiki.current().kind == "place" and Wiki.current().id == 1436, "picked on a page: Westfall's page, the window stays on pages")
  Hub.go("hub")
  frames(0.1)
  -- the window's edges: placed under its crumb, never past the right or bottom edge; at the least size (940 x 560)
  do
    local M = HB.MENU
    local x, y, w, h, rows = HB.menuPlace(900, 940, 560, 48)
    ok(x + w <= 940 - M.margin and y + h <= 560 - M.margin and y >= Hub.SIZE.bar, string.format(
      "at 940 x 560 a list under a crumb at the right stays inside (%d,%d %dx%d, %d lines)", x, y, w, h, rows))
    eq(rows, 21, "at 560 high the 48 lines show 21 at a time (the rest scroll; 20 under the 52 high bar of before 2026-12-14)")
    local x2 = HB.menuPlace(150, 1198, 740, 8)
    eq(x2, 150, "a short list hangs at its crumb's left")
    local x3 = HB.menuPlace(nil, 1198, 740, 8)
    eq(x3, M.margin, "the client cannot say where the crumb is: the window's left margin")
    local _, _, _, h4, r4 = HB.menuPlace(150, 1198, 740, 3)
    eq(r4, 3, "a short list is as tall as its lines")
    ok(h4 < 200, "and no taller (" .. h4 .. ")")
  end
  -- the window closing with a list open and the narrowing box typed in: the list closes, the keyboard goes back
  press("zone")
  HB.menuBox().scripts.OnMouseDown(HB.menuBox(), "LeftButton")
  client.slash("")
  frames(0.1)
  ok(not HB.menuShown() and focused == nil, "the window closed: the list closed and the keyboard is back with the game")
  client.slash("")
  frames(0.2)
  ok(not HB.menuShown() and focused == nil, "opened again: no list, no box with the keyboard")
  press("zone")
  ok(HB.menuBox().text == "" and view().total == view().all and focused == nil, "a list opened again starts with an empty narrowing box and every line, no keyboard taken")
  HB.menuClose("test")
  -- the hub off: the lists go with the hub's bar
  press("zone")
  client.slash("hub off")
  frames(0.1)
  ok(not HB.menuShown(), "/candle hub off: no list is left open")
end


local errs = caughtLines()
eq(#errs, 0, "NS.caught recorded nothing (" .. tostring(errs[1]) .. ")")
t.done("hubbar_mock")
