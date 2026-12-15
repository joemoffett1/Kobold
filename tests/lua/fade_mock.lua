-- The fade while the character moves (State.fade in State.lua, Win.fadeTick in Window.lua, /candle fade in
-- WindowEntry.lua, the Look row in Settings.lua; notes/window.md "The fade"). Owner 2026-12-14. NOT seen in game.
-- Part 1: State.fade on plain tables (the easing, the hold, the words). Part 2: the real window on the shared
-- stand-in client, every .toc file, a stand-in GetUnitSpeed and the stand-in's clock (client.run: no wall clock):
-- moving fades to the set alpha, stopping comes back, mouse over / popup / a box typing / a drag -> 1 at once,
-- hidden -> no tick, the setting off -> always 1, no GetUnitSpeed -> the position or off, never an error; the taxi;
-- the hub on too; the slash words and the settings row. Tests read what the window recorded, never pixels.
--   luajit tests/lua/fade_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local pass, fail = 0, 0
local function ok(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end

-- ============================================================ part 1: the logic on plain tables
do
  KoboldsCandleNS = {}
  dofile(dir .. "/State.lua")
  local F = KoboldsCandleNS.State.fade
  local f = F.new()
  ok(f.alpha == 1, "logic: starts at full")
  local s = { on = true, strength = 40, moving = true, busy = false }
  local a, ch = F.step(f, 0.1, s)
  ok(near(a, 0.7) and ch, "logic: moving, half of TIME: half way to 0.4 (" .. tostring(a) .. ")")
  a = F.step(f, 0.1, s)
  ok(near(a, 0.4), "logic: moving, TIME: at the set strength (" .. tostring(a) .. ")")
  a, ch = F.step(f, 0.5, s)
  ok(near(a, 0.4) and not ch, "logic: still moving: stays, no change reported")
  s.moving = false
  a = F.step(f, 0.2, s)
  ok(near(a, 0.4), "logic: stopped for less than HOLD: held (" .. tostring(a) .. ")")
  s.moving = true
  F.step(f, 0.05, s)
  s.moving = false
  a = F.step(f, 0.3, s)
  ok(near(a, 0.4), "logic: a stop, a step, a stop (the speed toggling): the hold starts again, no flicker")
  a = F.step(f, 0.1, s)                 -- still 0.4 > HOLD 0.35: now easing back, 0.05 of it
  ok(a > 0.4 and a < 1, "logic: after the hold it eases back (" .. tostring(a) .. ")")
  for _ = 1, 10 do a = F.step(f, 0.05, s) end
  ok(a == 1, "logic: back to full after TIME")
  -- busy: 1 at once
  s.moving = true
  F.step(f, 0.2, s)
  s.busy = true
  a = F.step(f, 0.01, s)
  ok(a == 1, "logic: busy (the mouse over, a popup, typing, a drag): 1 at once")
  s.busy = false
  a = F.step(f, 0.1, s)
  ok(a < 1 and a > 0.4, "logic: no longer busy, still moving: fades again, smoothly")
  -- off and not known
  F.step(f, 0.5, s)
  a = F.step(f, 0.01, { on = false, strength = 40, moving = true })
  ok(a == 1, "logic: off: 1 at once")
  F.step(f, 0.5, s)
  a = F.step(f, 0.01, { on = true, strength = 40, moving = nil })
  ok(a == 1, "logic: moving not known: 1")
  -- strength bounds
  local g = F.new()
  for _ = 1, 20 do F.step(g, 0.05, { on = true, strength = 5, moving = true }) end
  ok(near(g.alpha, 0.10), "logic: a strength under 10 is read as 10 (" .. tostring(g.alpha) .. ")")
  g = F.new()
  for _ = 1, 20 do F.step(g, 0.05, { on = true, strength = 75, moving = true }) end
  ok(near(g.alpha, 0.75), "logic: strength 75 -> 0.75")
  ok(pcall(F.step, F.new(), nil, nil), "logic: no dt, no state table: no error")
  -- the mouse
  ok(F.MOUSE_HOLD == 1.5, "logic: MOUSE_HOLD is 1.5 s")
  -- the kept-bright strengths
  ok(F.YOU == 1 and F.HOT == 0.9 and F.MID == 0.6 and F.DEFAULT == 25, "logic: YOU 1, HOT 0.9, MID 0.6, ground 25")
  ok(F.lit(F.HOT, 1, 0.25) == 1, "logic: lit, the window at full: 1")
  ok(near(F.lit(F.HOT, 0.25, 0.25), 0.9) and near(F.lit(F.MID, 0.25, 0.25), 0.6) and F.lit(F.YOU, 0.25, 0.25) == 1,
    "logic: lit, the window at the ground: the class")
  ok(near(F.lit(F.MID, 0.625, 0.25), 0.8), "logic: lit, half way: half way")
  ok(near(F.lit(F.MID, 0.7, 0.7), 0.7), "logic: lit never under the ground (MID 0.6 with ground 0.7: 0.7)")
  local wm, vm = F.word("marks off")
  ok(wm == "marks" and vm == false and select(2, F.word("marks on")) == true, "logic: marks on / off")
  local _, _, mk = F.read(nil)
  local _, _, mk2 = F.read({ marks = false })
  local _, _, mk3 = F.read({ marks = "no" })
  ok(mk == true and mk2 == false and mk3 == true, "logic: marks saved: on at first, off, junk -> on")
  local m = F.new()
  ok(F.mouseBusy(m, 0.05, 10, 10, true, false) == false, "logic: the first reading, over: not moved, not busy")
  ok(F.mouseBusy(m, 1, 10, 10, true, false) == false, "logic: resting over: not busy")
  ok(F.mouseBusy(m, 0.05, 11, 10, true, false) == true, "logic: moved over: busy")
  ok(F.mouseBusy(m, 1.4, 11, 10, true, false) == true, "logic: 1.4 s after: busy")
  ok(F.mouseBusy(m, 0.2, 11, 10, true, false) == false, "logic: 1.6 s after: not busy")
  ok(F.mouseBusy(m, 0.05, 11, 10, true, true) == true, "logic: a button held over: busy")
  ok(F.mouseBusy(m, 0.05, 12, 10, false, true) == false, "logic: moved and held, not over: not busy")
  ok(F.mouseBusy(m, 0.05, nil, nil, true, false) == true and F.mouseBusy(m, 0.05, nil, nil, false) == false,
    "logic: no cursor position: over alone counts")
  -- the saved table and the words
  local on, n = F.read(nil)
  ok(on == true and n == 25, "logic: nothing saved: on, 25")
  on, n = F.read({ on = false, strength = 65 })
  ok(on == false and n == 65, "logic: saved off, 65")
  on, n = F.read({ on = "yes", strength = 300 })
  ok(on == true and n == 25, "logic: bad saved values: the defaults")
  on = F.read({ on = 1 })
  ok(on == true, "logic: on = 1 is not a switch: the default, a real true (" .. tostring(on) .. ")")
  on = F.read({ on = "false" })
  ok(on == true, "logic: on = \"false\" (a string): the default")
  on, n = F.read({ strength = 5 })
  ok(n == 25, "logic: a saved strength under 10: the default")
  local w1, v1 = F.word(" ON ")
  local w2, v2 = F.word("off")
  local w3, v3 = F.word("55")
  local w4, v4 = F.word("55%")
  local w5 = F.word("95")
  local w6 = F.word("dim")
  ok(w1 == "on" and v1 == true and w2 == "on" and v2 == false, "logic: on / off")
  ok(w3 == "strength" and v3 == 55 and w4 == "strength" and v4 == 55, "logic: 55 and 55%")
  ok(w5 == nil and w6 == nil, "logic: 95 and a word: refused")
end

-- ============================================================ part 2: the real window
local files = {}
local fh = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in fh:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
fh:close()

local G = 0.25         -- the default ground strength while moving (State.fade.DEFAULT)
local speed            -- the stand-in GetUnitSpeed answer (nil: the call is absent)
local focus            -- what the stand-in GetCurrentKeyBoardFocus answers
local mouseOver = false
local cursor           -- { x, y } the stand-in GetCursorPosition answers (nil: the call is absent)
local button = false   -- the stand-in IsMouseButtonDown
local mouseCalls = {}  -- EnableMouse calls on every frame
local ignoredEver = {} -- every frame that was ever told to ignore its parents' alpha
local others           -- frames that are not our window, with every SetAlpha put on them: { frame = { values } }

local function boot(o)
  o = o or {}
  client.install()
  _G.UISpecialFrames = {}
  client.load(dir, files)
  client.login()
  speed, focus, mouseOver, button = 0, nil, false, false
  cursor = { 500, 400 }
  _G.GetCursorPosition = function() if cursor then return cursor[1], cursor[2] end return nil end
  _G.IsMouseButtonDown = function() return button end
  if o.noCursor then _G.GetCursorPosition = nil end
  if o.noSpeed then _G.GetUnitSpeed = nil
  else _G.GetUnitSpeed = function(unit) assert(unit == "player") return speed end end
  if o.raises then _G.GetUnitSpeed = function() error("no speed") end end
  _G.GetCurrentKeyBoardFocus = function() return focus end
  if o.noFocusCall then _G.GetCurrentKeyBoardFocus = nil end
  -- every frame made from now on, and the game's stand-in frames, record SetAlpha (the window's own is replaced in
  -- spy); a fade value on any of them is the fade touching a frame that is not ours
  others, ignoredEver, mouseCalls = {}, {}, {}
  local function watch(fr)
    if type(fr) ~= "table" then return end
    fr.SetAlpha = function(self, a) rawset(self, "alpha", a) others[self] = others[self] or {} table.insert(others[self], a) end
    fr.EnableMouse = function(self) mouseCalls[self] = (mouseCalls[self] or 0) + 1 end
    if o.noIgnore then fr.SetIgnoreParentAlpha = false
    else fr.SetIgnoreParentAlpha = function(self, v) rawset(self, "ignoreParent", v == true) if v then ignoredEver[self] = true end end end
  end
  for _, n in ipairs({ "WorldMapFrame", "UIParent", "Minimap", "GameTooltip" }) do watch(rawget(_G, n)) end
  for _, fr in ipairs(client.frames) do watch(fr) end
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...) local fr = CF(...) watch(fr) return fr end
  local NS = KoboldsCandleNS
  return NS, NS.Window
end

-- the window's frame records SetAlpha (and EnableMouse, which must never be called by the fade)
local function spy(W)
  local f = W.frame()
  local log = { alpha = {}, mouse = 0, shows = 0, hides = 0 }
  f.SetAlpha = function(self, a) rawset(self, "alpha", a) log.alpha[#log.alpha + 1] = a end
  f.IsMouseOver = function() return mouseOver end
  f.EnableMouse = function() log.mouse = log.mouse + 1 end
  return log
end
local function alphaOf(W) return rawget(W.frame(), "alpha") or 1 end

local function story(label, o)
  local NS, W = boot(o)
  local function t(c, n) return ok(c, label .. ": " .. n) end
  client.slash("")
  t(W.frame() and W.frame():IsShown() == true, "/candle opens the window")
  if o and o.hub then
    client.slash("hub on")
    client.slash("") client.slash("")
    t(NS.Hub.on() == true and W.frame():IsShown() == true, "the hub on, the window open")
  end
  local log = spy(W)
  client.run(0.3)
  t(alphaOf(W) == 1, "standing still: full")
  -- moving
  speed = 7
  client.run(0.1)
  local mid = alphaOf(W)
  t(mid < 1 and mid > G, "moving: on the way down (" .. tostring(mid) .. ")")
  client.run(0.3)
  t(near(alphaOf(W), G), "moving: at the default 25 % (" .. tostring(alphaOf(W)) .. ")")
  t(W.fadeLog.how == "GetUnitSpeed", "read by GetUnitSpeed (" .. tostring(W.fadeLog.how) .. ")")
  local sets = W.fadeLog.sets
  client.run(0.5)
  t(W.fadeLog.sets == sets, "still moving: no SetAlpha while nothing changes")
  -- stopping
  speed = 0
  client.run(0.2)
  t(near(alphaOf(W), G), "stopped a moment: held")
  client.run(0.5)
  t(alphaOf(W) == 1, "stopped: back to full")
  -- flicker: the speed toggling every frame
  speed = 7 client.run(0.4)
  local lows = 0
  for i = 1, 10 do
    speed = (i % 2 == 0) and 7 or 0
    client.run(0.05)
    if alphaOf(W) < G + 0.05 then lows = lows + 1 end
  end
  t(lows == 10, "the speed toggling quickly: no flicker (" .. lows .. " of 10 frames stayed faded)")
  -- the mouse (the owner's ruling on review-fade MF1): resting over the window does not stop the fade
  speed = 7 client.run(0.4)
  mouseOver = true
  client.run(0.6)
  t(near(alphaOf(W), G), "the cursor resting over the window: still faded (" .. tostring(alphaOf(W)) .. ")")
  cursor = { 510, 400 }
  client.run(0.05)
  t(alphaOf(W) == 1, "the mouse nudged over the window: 1 at once")
  client.run(1.35)
  t(alphaOf(W) == 1, "1.4 s after the nudge: still full")
  client.run(0.45)
  t(near(alphaOf(W), G), "MOUSE_HOLD after the last nudge, still moving: faded again (" .. tostring(alphaOf(W)) .. ")")
  cursor = { 520, 400 }
  mouseOver = false
  client.run(0.3)
  t(near(alphaOf(W), G), "the mouse moved but not over the window: the fade goes on")
  mouseOver = true
  button = true
  client.run(0.05)
  t(alphaOf(W) == 1, "a button held over the window, cursor still: 1")
  client.run(2)
  t(alphaOf(W) == 1, "held 2 s: still full")
  button = false
  client.run(0.4)
  t(near(alphaOf(W), G), "the button let go: faded again")
  local gcp = _G.GetCursorPosition
  _G.GetCursorPosition = nil
  client.run(0.05)
  t(alphaOf(W) == 1, "no cursor position from the game: over alone counts (the first rule): 1")
  mouseOver = false
  client.run(0.4)
  t(near(alphaOf(W), G), "no cursor position, mouse away: faded")
  _G.GetCursorPosition = gcp
  -- the mouse nudged over the window while standing, then the character starts: still the player's for MOUSE_HOLD
  speed = 0 client.run(1)
  mouseOver = true
  cursor = { 530, 400 }
  client.run(0.05)
  speed = 7
  client.run(0.5)
  t(alphaOf(W) == 1, "nudged while standing, moving 0.5 s later: still full")
  client.run(1.5)
  t(near(alphaOf(W), G), "and faded once the mouse has rested MOUSE_HOLD")
  -- the rest counted while standing: nudged, 1 s still, then moving -> solid only for the 0.5 s left
  speed = 0 client.run(1)
  cursor = { 540, 400 }
  client.run(0.05)
  client.run(1)
  speed = 7
  client.run(0.75)
  t(near(alphaOf(W), G), "the rest is counted while standing: faded 0.75 s after starting (" .. tostring(alphaOf(W)) .. ")")
  mouseOver = false
  -- a popup open (the settings panel through Win.popup)
  NS.Settings.open()
  t(W.popupShown() ~= nil, "the settings panel is a popup")
  client.run(0.05)
  t(alphaOf(W) == 1, "a popup of ours open: 1")
  NS.Settings.close()
  client.run(0.4)
  t(near(alphaOf(W), G), "the popup closed: faded again")
  -- a box of ours has the keyboard
  local box = CreateFrame("EditBox", nil, W.frame())
  focus = box
  client.run(0.05)
  t(alphaOf(W) == 1, "a box of ours typing: 1")
  focus = CreateFrame("EditBox", nil, UIParent)      -- someone else's box: not ours
  client.run(0.4)
  t(near(alphaOf(W), G), "a box that is not ours: the fade goes on")
  focus = nil
  -- no GetCurrentKeyBoardFocus: the boxes the window knows answer HasFocus
  local gkf = _G.GetCurrentKeyBoardFocus
  _G.GetCurrentKeyBoardFocus = nil
  local known = (o and o.hub) and NS.HubBar.built().box or W.built().find.box
  local hf = known.HasFocus
  known.HasFocus = function() return true end
  client.run(0.05)
  t(alphaOf(W) == 1, "no GetCurrentKeyBoardFocus, our search box has the keyboard: 1")
  known.HasFocus = hf
  client.run(0.4)
  t(near(alphaOf(W), G), "the box let go: faded again")
  _G.GetCurrentKeyBoardFocus = gkf
  -- another view over the map (the fade is not the character's ticker: it goes on)
  local other
  for _, v in ipairs(W.views()) do if v.key ~= "zone" and not other then other = v.key end end
  if not (o and o.hub) then t(other ~= nil, "a view other than the map is there to try") end
  if other and not (o and o.hub) then
    speed = 0 client.run(0.8)
    W.showView(other)
    speed = 7
    client.run(0.4)
    t(W.currentView().key == other and near(alphaOf(W), G), "on the " .. other .. " view: fades too (" .. tostring(alphaOf(W)) .. ")")
    W.showView("zone")
    client.run(0.2)
  end
  -- dragged
  W.built().startMove()
  client.run(0.05)
  t(alphaOf(W) == 1, "dragged: 1")
  W.built().stopMove()
  client.run(0.4)
  t(near(alphaOf(W), G), "dropped: faded again")
  t(log.mouse == 0, "no EnableMouse change")
  -- hidden: no tick, full again
  client.slash("")
  t(W.frame():IsShown() ~= true, "closed")
  t(alphaOf(W) == 1, "closed: back to full")
  local ticks = W.fadeLog.ticks
  local d = W.built().youDriver
  t(d.scripts.OnUpdate == nil, "closed: the driver has no OnUpdate")
  client.run(1)
  t(W.fadeLog.ticks == ticks, "closed: no tick")
  W.fadeTick(0.5, true)
  t(W.fadeLog.ticks == ticks and alphaOf(W) == 1, "closed: a tick asked for directly does nothing")
  client.slash("")
  client.run(0.4)
  t(near(alphaOf(W), G), "opened again while moving: fades again")
  -- the setting off and the strength, by slash
  client.slash("fade off")
  t(alphaOf(W) == 1 and W.fadeSetting() == false, "/candle fade off: 1 at once")
  client.run(0.5)
  t(alphaOf(W) == 1, "off: stays 1 while moving")
  client.slash("fade 70")
  local on, n = W.fadeSetting()
  t(on == true and n == 70, "/candle fade 70: on, 70")
  client.run(0.4)
  t(near(alphaOf(W), 0.7), "at 70 % (" .. tostring(alphaOf(W)) .. ")")
  t(NS.settings().fade.strength == 70, "saved in the account's settings")
  client.slash("fade 5")
  t(select(2, W.fadeSetting()) == 70, "/candle fade 5: refused, kept 70")
  W.setFade(true, 5)
  t(select(2, W.fadeSetting()) == 70, "Win.setFade(true, 5): refused, kept 70")
  client.slash("fade 25")
  -- the zone list (a popup of the window's own, on the shared catcher)
  speed = 7 client.run(0.4)
  W.state:togglePicker()
  client.run(0.05)
  t(alphaOf(W) == 1, "the zone list open: 1 (" .. tostring(W.fadeLog.busy) .. ")")
  W.state:closePicker()
  client.run(0.4)
  t(near(alphaOf(W), G), "the zone list closed: faded again")
  -- the taxi: UnitOnTaxi true, whatever the speed
  speed = 0
  client.state.onTaxi = true
  client.run(0.5)
  t(near(alphaOf(W), G) and W.fadeLog.how == "UnitOnTaxi", "on a taxi: faded (" .. tostring(W.fadeLog.how) .. ")")
  client.state.onTaxi = false
  client.run(0.6)
  t(alphaOf(W) == 1, "off the taxi, standing: full")
  t(#client.errors == 0, "no error (" .. tostring(client.errors[1]) .. ")")
  local bad = {}
  for fr, vals in pairs(others) do
    if fr ~= W.frame() then
      local isCatcher = fr == W.built().catcher or fr == W.built().escape
      for _, a in ipairs(vals) do
        if isCatcher or fr == rawget(_G, "WorldMapFrame") or fr == rawget(_G, "UIParent") then
          bad[#bad + 1] = tostring(rawget(fr, "name") or fr.kind) .. "=" .. tostring(a)
        end
      end
    end
  end
  t(#bad == 0, "no frame but our window got an alpha from the fade (" .. table.concat(bad, ", ") .. ")")
  return NS, W
end

story("hub off", {})
story("hub on", { hub = true })

-- ============================================================ kept bright while see-through (owner in game, 2026-12-14)
-- eff(frame): the alpha it shows with, as the game multiplies it: its own times every parent's, up to a frame that
-- ignores its parents' alpha
local function eff(fr)
  local a = 1
  for _ = 1, 60 do
    if type(fr) ~= "table" then break end
    a = a * (rawget(fr, "alpha") or 1)
    if rawget(fr, "ignoreParent") == true then break end
    fr = rawget(fr, "parent")
  end
  return a
end
local function poolOf(W, b) for _, p in ipairs(W.built().markerPool) do if p.b == b then return p end end end
local function markOf(W, kind)
  for _, m in ipairs(W.view.markers or {}) do
    if m.mark == kind and m.shown then local p = poolOf(W, m.frame) if p then return p end end
  end
end
local function layerHolder(W, key) for _, L in ipairs(W.layers()) do if L.key == key then return L.holder end end end
-- every frame's alpha and ignore flag now
local function snapshot()
  local t = {}
  for _, fr in ipairs(client.frames) do t[fr] = { rawget(fr, "alpha") or 1, rawget(fr, "ignoreParent") == true } end
  return t
end
-- the stuck-proof walk: every frame back as it was before the fade (a frame made since: at 1, no flag), and no frame
-- the fade ever told to ignore its parents still ignoring them
local exempt = {}       -- the test's own stand-in frames (their own alpha is the test's)
local function walk(before)
  local bad = {}
  for _, fr in ipairs(client.frames) do
    local was = before[fr]
    if exempt[fr] then was = { rawget(fr, "alpha") or 1, false } end
    local a, ig = rawget(fr, "alpha") or 1, rawget(fr, "ignoreParent") == true
    if ig then bad[#bad + 1] = tostring(fr.kind) .. " still ignores its parent" end
    if was and math.abs(was[1] - a) > 1e-9 then bad[#bad + 1] = tostring(fr.kind) .. " alpha " .. was[1] .. " -> " .. a end
    if not was and a ~= 1 and a ~= KoboldsCandleNS.Window.NEAR_ALPHA then bad[#bad + 1] = "a new " .. tostring(fr.kind) .. " at " .. a end
  end
  return bad
end

local function liftStory(label, o)
  o = o or {}
  local NS, W = boot(o)
  local F = NS.State.fade
  local function t(c, n) return ok(c, "bright (" .. label .. "): " .. n) end
  client.slash("")
  if o.hub then client.slash("hub on") client.slash("") client.slash("") end
  spy(W)
  client.run(0.3)
  local before = snapshot()
  local B = W.built()
  local you, turnin, take = B.you.frame, markOf(W, "turnin"), markOf(W, "take")
  -- EnableMouse on what the fade lifts (the marks' frame, the layers' holders, the flags): counted before and after
  local function liftedMouse()
    local n = (mouseCalls[B.marks] or 0) + (mouseCalls[B.flags] or 0)
    for _, L in ipairs(W.layers()) do if L.holder then n = n + (mouseCalls[L.holder] or 0) end end
    return n
  end
  local mouseBefore = liftedMouse()
  t(turnin and take, "a hand-in and a giver are drawn")
  -- moving: half way
  speed = 7
  client.run(0.1)
  local half = eff(take.mark.frame)
  t(half < 1 and half > F.MID, "half way: the giver on its way to MID (" .. half .. ")")
  client.run(0.3)
  t(near(alphaOf(W), G), "the window's ground at " .. G)
  local mouseNow = liftedMouse()
  t(mouseNow == mouseBefore, "no EnableMouse on the lifted frames while fading (" .. (mouseNow - mouseBefore) .. ")")
  t(near(eff(B.map.canvas), G), "the map's art at the ground (" .. eff(B.map.canvas) .. ")")
  t(near(eff(you), F.YOU), "the arrow at full (" .. eff(you) .. ")")
  t(near(eff(turnin.mark.frame), F.HOT), "the hand-in of a held quest at HOT (" .. eff(turnin.mark.frame) .. ")")
  t(near(eff(take.mark.frame), F.MID), "a giver of a quest to take at MID (" .. eff(take.mark.frame) .. ")")
  local people = layerHolder(W, "people.places")
  t(people and near(eff(people), F.MID), "people and places at MID (" .. tostring(people and eff(people)) .. ")")
  if o.hub then
    t(layerHolder(W, NS.HubPicks.KEY) == nil, "no pick yet: the picks' layer not made")
    NS.HubPicks.register()                         -- the first pick, mid-fade: its holder is made now
    local pick = layerHolder(W, NS.HubPicks.KEY)
    t(pick and near(eff(pick), F.HOT), "the picks' layer made mid-fade: the picked row's dots at HOT at once (" .. tostring(pick and eff(pick)) .. ")")
  end
  -- a spot of a held quest placed mid-fade: HOT at once, its own alpha back at the end
  local sp = { role = "spot", b = CreateFrame("Button", nil, B.marks) }
  W.fadeMark(sp)
  t(near(eff(sp.b), F.HOT), "an objective spot placed mid-fade: HOT at once (" .. eff(sp.b) .. ")")
  -- a pooled frame that was a spot becomes a mark across the border mid-fade: the placing's own alpha is its own
  local sp2 = { role = "spot", b = CreateFrame("Button", nil, B.marks) }
  W.fadeMark(sp2)
  sp2.role, sp2.near, sp2.mark = "giver", { zone = "x" }, { frame = CreateFrame("Frame", nil, sp2.b) }
  sp2.b:SetAlpha(W.NEAR_ALPHA)                      -- the placing's own alpha for a mark across the border
  exempt[sp2.b] = true
  W.fadeMark(sp2)
  t(near(eff(sp2.b), F.MID * W.NEAR_ALPHA) and near(eff(sp2.mark.frame), eff(sp2.b)),
    "a giver across the border: its ring and its glyph dimmed together to MID x its own (" .. eff(sp2.b) .. ", "
    .. eff(sp2.mark.frame) .. ")")
  -- the placing sets a spot's own alpha again mid-fade (a zone away and back): its class again at once (review-fade-2 SF1)
  sp.b:SetAlpha(1)
  W.fadeMark(sp)
  t(near(eff(sp.b), F.HOT), "a spot placed again mid-fade: HOT again, not the placing's 1 (" .. eff(sp.b) .. ")")
  -- the open quest's flags
  t(near(eff(B.flags), F.HOT), "the open quest's Starts / Ends flags at HOT (" .. eff(B.flags) .. ")")
  -- pool reuse mid-fade: another zone, more marks; every shown mark of its class at once
  W.setZone("m1413")
  client.run(0.05)
  local wrong, n = 0, 0
  for _, m in ipairs(W.view.markers or {}) do
    local p = poolOf(W, m.frame)
    if p and m.shown then
      n = n + 1
      local want = (m.mark == "turnin" or m.mark == "progress") and F.HOT or F.MID
      if not near(eff(p.mark.frame), want) then wrong = wrong + 1 end
    end
  end
  t(n > 0 and wrong == 0, "another zone's marks drawn mid-fade (the pool reused and grown): each its class at once ("
    .. wrong .. " of " .. n .. " wrong)")
  -- a giver that was a hand-in is now a taker (or the reverse): its class follows; the strength changed mid-fade
  client.slash("fade 40")
  client.run(0.4)
  t(near(alphaOf(W), 0.4) and near(eff(you), 1), "the strength changed mid-fade: the ground eases to it, the arrow stays")
  client.slash("fade 25")
  client.run(0.4)
  -- the switch off mid-fade: today's even fade
  client.slash("fade marks off")
  t(near(eff(you), G) and near(eff(B.map.canvas), G), "the switch off: the arrow fades with the rest (even) ("
    .. eff(you) .. ")")
  t(next(W.fadeLift.ignored) == nil and next(W.fadeLift.dimmed) == nil, "the switch off: nothing of the lift left")
  client.slash("fade marks on")
  t(near(eff(you), 1), "the switch on again mid-fade: the arrow bright at once")
  -- the mouse nudged: all back to full
  W.setZone("m1411")
  client.run(0.05)
  mouseOver = true cursor = { 900, 1 }
  client.run(0.05)
  local bad = walk(before)
  t(alphaOf(W) == 1 and #bad == 0, "the mouse nudged: every frame as before (" .. (bad[1] or "") .. ")")
  t(near(eff(sp.b), 1), "the spot placed mid-fade: back to full")
  t(rawget(sp2.b, "alpha") == W.NEAR_ALPHA and (rawget(sp2.mark.frame, "alpha") or 1) == 1,
    "a spot turned giver mid-fade: its own alpha kept, its mark back to full (" .. tostring(rawget(sp2.b, "alpha")) .. ")")
  mouseOver = false
  client.run(2)
  t(near(eff(you), 1) and near(alphaOf(W), G), "faded again once the mouse rested")
  -- closed mid-fade
  client.slash("")
  bad = walk(before)
  t(#bad == 0, "closed mid-fade: every frame as before (" .. (bad[1] or "") .. ")")
  client.slash("")
  client.run(0.4)
  -- stopped
  speed = 0
  client.run(1)
  bad = walk(before)
  t(alphaOf(W) == 1 and #bad == 0, "stopped: every frame as before (" .. (bad[1] or "") .. ")")
  -- the setting off mid-fade
  speed = 7 client.run(0.4)
  client.slash("fade off")
  bad = walk(before)
  t(#bad == 0, "the setting off mid-fade: every frame as before (" .. (bad[1] or "") .. ")")
  client.slash("fade on")
  client.run(0.4)
  if o.hub then
    client.slash("hub off")
    client.run(0.05)
    speed = 0 client.run(1)
    bad = walk(before)
    t(#bad == 0, "the hub switched off mid-fade, then a stop: every frame as before (" .. (bad[1] or "") .. ")")
  end
  -- only the marks' frame and the layers' holders were ever told to ignore their parents' alpha
  local holders = { [B.marks] = true }
  for _, L in ipairs(W.layers()) do if L.holder then holders[L.holder] = true end end
  local stray = {}
  for fr in pairs(ignoredEver) do if not holders[fr] then stray[#stray + 1] = tostring(rawget(fr, "name") or fr.kind) end end
  t(next(ignoredEver) ~= nil and #stray == 0, "only the marks' frame and the layers' holders ignored their parents ("
    .. table.concat(stray, ", ") .. ")")
  t(#client.errors == 0, "no error (" .. tostring(client.errors[1]) .. ")")
end
liftStory("hub off", {})
liftStory("hub on", { hub = true })

-- the client has no SetIgnoreParentAlpha: the even fade (the window alone), nothing else touched
do
  local NS, W = boot({ noIgnore = true })
  client.slash("")
  spy(W)
  local c0 = #client.chat
  client.slash("fade")
  ok(table.concat(client.chat, "\n", c0 + 1):find("marks: even (the client lacks SetIgnoreParentAlpha)", 1, true) ~= nil,
    "no SetIgnoreParentAlpha: /candle fade says so before any fade")
  client.run(0.3)
  local before = snapshot()
  speed = 7
  client.run(0.4)
  local B = W.built()
  ok(near(alphaOf(W), G) and near(eff(B.you.frame), G), "no SetIgnoreParentAlpha: the even fade (the arrow at "
    .. eff(B.you.frame) .. ")")
  ok(W.fadeLift.way == "even (the client lacks SetIgnoreParentAlpha)" and next(W.fadeLift.dimmed) == nil,
    "no SetIgnoreParentAlpha: said, no mark touched (" .. tostring(W.fadeLift.way) .. ")")
  speed = 0
  client.run(1)
  local bad = walk(before)
  ok(#bad == 0 and alphaOf(W) == 1, "no SetIgnoreParentAlpha: stopped, every frame as before")
  -- the switch tells the truth: greyed, and /candle fade says why
  local row
  for _, s in ipairs(NS.Settings.model()) do for _, r in ipairs(s.rows) do if r.key == "look.fadeMarks" then row = r end end end
  ok(row and row.shown and type(row.grey) == "string" and row.grey:find("Not available in this client", 1, true)
    and row.line:find("cannot keep marks bright", 1, true), "no SetIgnoreParentAlpha: the switch greyed, its line true ("
    .. tostring(row and row.grey) .. ")")
  local n0 = #client.chat
  client.slash("fade")
  local said = table.concat(client.chat, "\n", n0 + 1)
  ok(said:find("marks: even (the client lacks SetIgnoreParentAlpha)", 1, true) ~= nil, "/candle fade says the client lacks it")
end
-- with the call: the switch is not greyed, /candle fade says so
do
  local NS, W = boot({})
  client.slash("")
  local row
  for _, s in ipairs(NS.Settings.model()) do for _, r in ipairs(s.rows) do if r.key == "look.fadeMarks" then row = r end end end
  ok(row and row.shown and row.grey == nil and row.value == true, "the switch: shown, on, not greyed")
  local n0 = #client.chat
  client.slash("fade")
  ok(table.concat(client.chat, "\n", n0 + 1):find("marks: SetIgnoreParentAlpha", 1, true) ~= nil, "/candle fade says marks: SetIgnoreParentAlpha")
end

-- ============================================================ kept bright on Alterac Mountains (review-fade-2 SF1, SF2, SF3)
-- neighbours_mock.lua's state: three tracked quests whose objectives lie in Hillsbrad and the Plaguelands, so
-- Alterac's map draws the neighbours' spots and givers, and Hillsbrad's map draws the quests' own spots
do
  local S = client.defaultState()
  S.player.level = 34
  S.maps[1415] = { name = "Eastern Kingdoms", mapType = 2, parent = 947 }
  S.maps[1416] = { name = "Alterac Mountains", mapType = 3, parent = 1415 }
  S.maps[1424] = { name = "Hillsbrad Foothills", mapType = 3, parent = 1415 }
  S.maps[1422] = { name = "Western Plaguelands", mapType = 3, parent = 1415 }
  S.map, S.pos, S.zoneText, S.subZoneText = 1416, { 0.40, 0.50 }, "Alterac Mountains", ""
  S.log = {
    { header = true, title = "Hillsbrad Foothills" },
    { id = 556, title = "Stone Tokens", level = 33 },
    { id = 552, title = "Helcular's Revenge", level = 33 },
    { header = true, title = "Western Plaguelands" },
    { id = 5098, title = "All Along the Watchtowers", level = 56 },
  }
  S.quests[556] = { title = "Stone Tokens", level = 33 }
  S.quests[552] = { title = "Helcular's Revenge", level = 33 }
  S.quests[5098] = { title = "All Along the Watchtowers", level = 56 }
  client.install(S)
  _G.UISpecialFrames = {}
  _G.InCombatLockdown = function() return false end
  _G.IsInInstance = function() return false, "none" end
  C_QuestLog.GetMaxNumQuestsCanAccept = function() return 40 end
  local TRACKED = { [556] = true, [552] = true, [5098] = true }
  C_QuestLog.GetQuestWatchType = function(id) return TRACKED[id] and 0 or nil end
  local CF = _G.CreateFrame
  _G.CreateFrame = function(...)
    local fr = CF(...)
    if type(fr) == "table" then
      fr.SetAlpha = function(self, a) rawset(self, "alpha", a) end
      fr.SetIgnoreParentAlpha = function(self, v) rawset(self, "ignoreParent", v == true) end
    end
    return fr
  end
  client.load(dir, files)
  client.login()
  speed, focus, mouseOver, button, cursor = 0, nil, false, false, { 500, 400 }
  _G.GetUnitSpeed = function() return speed end
  _G.GetCursorPosition = function() return cursor[1], cursor[2] end
  _G.GetCurrentKeyBoardFocus = function() return nil end
  local NS = KoboldsCandleNS
  local W, F = NS.Window, NS.State.fade
  local function t(c, n) return ok(c, "bright (Alterac): " .. n) end
  local function run(sec) client.run(sec, 1 / 60) end
  client.slash("")
  run(1.2)                                         -- the neighbours' job: one slice a frame
  local before = snapshot()
  local nb = W.view.near
  t(nb and nb.done and #nb.spots > 0 and #nb.givers > 0, "the neighbours' spots and givers are drawn ("
    .. tostring(nb and #nb.spots) .. ", " .. tostring(nb and #nb.givers) .. ")")
  speed = 7
  run(0.4)
  t(near(alphaOf(W), G), "faded to the ground")
  local function nearCheck(when)
    local n = W.view.near
    local badS, badG, badRing = 0, 0, 0
    for _, s in ipairs(n.spots) do if s.shown and not near(eff(s.frame), F.MID * W.NEAR_ALPHA) then badS = badS + 1 end end
    for _, g in ipairs(n.givers) do
      local p = poolOf(W, g.frame)
      if g.shown and p then
        if not near(eff(p.b), F.MID * W.NEAR_ALPHA) then badG = badG + 1 end
        if not near(eff(p.mark.frame), eff(p.b)) then badRing = badRing + 1 end
      end
    end
    t(badS == 0, when .. ": every neighbour's spot at MID x its own " .. string.format("%.2f", F.MID * W.NEAR_ALPHA)
      .. " (" .. badS .. " wrong of " .. #n.spots .. ")")
    t(badG == 0 and badRing == 0, when .. ": every neighbour's giver, its ring and its glyph together (" .. badG .. ", "
      .. badRing .. " wrong of " .. #n.givers .. ")")
  end
  nearCheck("faded")
  -- away to Hillsbrad (the quests' own spots) and back, mid-fade
  W.setZone("m1424")
  run(1.2)
  local own, badOwn = 0, 0
  for _, p in ipairs(W.view.places or {}) do
    if p.shown then own = own + 1 if not near(eff(p.frame), F.HOT) then badOwn = badOwn + 1 end end
  end
  t(own > 0 and badOwn == 0, "Hillsbrad's own spots of the held quests, placed mid-fade: HOT (" .. badOwn .. " wrong of "
    .. own .. ")")
  W.setZone("m1416")
  run(1.2)
  nearCheck("back on Alterac, mid-fade")
  W.setZone("m1424")
  run(1.2)
  badOwn = 0
  for _, p in ipairs(W.view.places or {}) do if p.shown and not near(eff(p.frame), F.HOT) then badOwn = badOwn + 1 end end
  t(badOwn == 0, "Hillsbrad again (the pool's spots placed again): HOT (" .. badOwn .. " wrong)")
  W.setZone("m1416")
  run(1.2)
  speed = 0
  run(1)
  local bad = walk(before)
  t(alphaOf(W) == 1 and #bad == 0, "stopped: every frame as before (" .. (bad[1] or "") .. ")")
  t(#client.errors == 0, "no error (" .. tostring(client.errors[1]) .. ")")
end

-- no GetUnitSpeed: the position fallback; no position either: off and quiet
do
  local NS, W = boot({ noSpeed = true })
  local function t(c, n) return ok(c, "no speed call: " .. n) end
  client.slash("")
  spy(W)
  client.state.pos = { 0.40, 0.40 }
  client.run(0.5)
  t(alphaOf(W) == 1, "standing: full")
  for i = 1, 10 do client.state.pos = { 0.40 + i * 0.001, 0.40 } client.run(0.05) end
  t(alphaOf(W) < 0.6 and W.fadeLog.how == "the position", "the position changing: fades (" .. tostring(alphaOf(W)) .. ", "
    .. tostring(W.fadeLog.how) .. ")")
  client.run(1)
  t(alphaOf(W) == 1, "the position still: back to full")
  _G.C_Map.GetPlayerMapPosition = nil
  for i = 1, 10 do client.state.pos = { 0.50 + i * 0.001, 0.40 } client.run(0.05) end
  t(alphaOf(W) == 1 and W.fadeLog.how == "none", "no position either: off, full (" .. tostring(W.fadeLog.how) .. ")")
  local said = 0
  for _, l in ipairs(client.chat) do if tostring(l):lower():find("fade", 1, true) then said = said + 1 end end
  t(said == 0, "and nothing said")
  t(#client.errors == 0, "no error")
end
do
  local NS, W = boot({ raises = true })
  client.slash("")
  spy(W)
  client.state.pos = { 0.40, 0.40 }
  local okR = pcall(client.run, 0.5)
  ok(okR and #client.errors == 0 and alphaOf(W) == 1, "GetUnitSpeed raising: no error, full")
  for i = 1, 10 do client.state.pos = { 0.40 + i * 0.001, 0.40 } client.run(0.05) end
  ok(alphaOf(W) < 0.6 and W.fadeLog.how == "the position", "GetUnitSpeed raising: the position is read instead ("
    .. tostring(W.fadeLog.how) .. ")")
end

-- the settings row
do
  local NS, W = boot({})
  local function t(c, n) return ok(c, "settings: " .. n) end
  local row
  for _, s in ipairs(NS.Settings.model()) do for _, r in ipairs(s.rows) do if r.key == "look.fade" then row = r end end end
  t(row and row.shown and row.value == 25 and row.text == "25%", "the Look row shows 25% (" .. tostring(row and row.text) .. ")")
  t(NS.Settings.change("look.fade", "off") and W.fadeSetting() == false, "Off through the row")
  for _, s in ipairs(NS.Settings.model()) do for _, r in ipairs(s.rows) do if r.key == "look.fade" then row = r end end end
  t(row.value == "off" and row.text == "Off", "the row reads Off after Off (" .. tostring(row.value) .. ")")
  t(NS.Settings.change("look.fade", 60) and select(2, W.fadeSetting()) == 60 and W.fadeSetting() == true, "60% through the row")
  client.slash("fade 45")
  for _, s in ipairs(NS.Settings.model()) do for _, r in ipairs(s.rows) do if r.key == "look.fade" then row = r end end end
  local has45 = false
  for i, v in ipairs(row.values) do if v[1] == 45 and row.values[i - 1][1] == 40 and row.values[i + 1][1] == 55 then has45 = true end end
  t(row.value == 45 and has45 and row.text == "45%", "a strength set by slash shows as its own chip")
end

io.stdout:write(("fade_mock: %d checks, %d failed\n"):format(pass + fail, fail))
if fail > 0 then os.exit(1) end
