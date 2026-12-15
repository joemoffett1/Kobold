-- The settings panel (KoboldsCandle/Settings.lua, notes/settings.md) on the shared stand-in client with the real data
-- and every .toc file: each row reads its owner's value and writes through the owner's own setter (spied), a row
-- whose owner call is absent is not shown, the Keys rows greyed in combat and on a client without the binding calls,
-- the two ways it sits (NS.Window.popup stood in, and the plain child of the window with Escape through
-- UISpecialFrames), the scroll, the section repaint, the reset that asks first, the status command, and an owner that
-- raises. Tests read the model and what Settings.lua recorded, never pixels (tools/picture.py draws the pixels).
--   luajit tests/lua/settings_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local pass, fail = 0, 0
local function check(cond, name)
  if cond then pass = pass + 1 else fail = fail + 1; io.stdout:write("FAIL " .. tostring(name) .. "\n") end
  return cond
end
local function has(list, text)
  for _, l in ipairs(list or {}) do if tostring(l):find(text, 1, true) then return l end end
  return nil
end

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

-- o.noBindings: a client without the binding calls; o.popup: stand in NS.Window.popup / popupClose
local combat = false
local popupLog
local function boot(o)
  o = o or {}
  client.install()
  for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UPDATE_BINDINGS" }) do client.events[e] = true end
  _G.UISpecialFrames = {}
  combat = false
  _G.InCombatLockdown = function() return combat end
  if not o.noBindings then
    local binds, over = { L = "TOGGLEQUESTLOG", M = "TOGGLEWORLDMAP" }, {}
    _G.GetBindingKey = function(cmd) for k, c in pairs(binds) do if c == cmd then return k end end end
    _G.GetBindingAction = function(key, chk)
      if chk then for _, t in pairs(over) do if t[key] then return t[key] end end end
      return binds[key] or ""
    end
    _G.SetOverrideBindingClick = function(ow, _, key, name)
      if combat then error("blocked in combat") end
      over[ow] = over[ow] or {} over[ow][key] = "CLICK " .. name
    end
    _G.SetOverrideBinding = function(ow, _, key, cmd) over[ow] = over[ow] or {} over[ow][key] = cmd end
    _G.ClearOverrideBindings = function(ow) over[ow] = nil end
  else
    _G.GetBindingKey, _G.GetBindingAction, _G.SetOverrideBindingClick, _G.SetOverrideBinding, _G.ClearOverrideBindings =
      nil, nil, nil, nil, nil
  end
  -- Since the wave C merge the tree has the real owners of three contracts this test checks absent and stands in:
  -- SHELL's NS.Window.popup / popupClose / popupShown, LIST's Panel.rowSize / setRowSize and Alerts.set. They are
  -- taken away just before Settings.lua loads (a partial install; every file still loads in .toc order), unless
  -- o.real (tests/lua/wavec_mock.lua runs the panel with all of them real). Taken away from what the later files
  -- read (client.hide): Window.lua, Panel.lua and Alerts.lua keep using their own.
  client.loadAround(dir, files, "Settings.lua", function(NS0)
    if o.real then return end
    client.hide(NS0, "Window", { "popup", "popupClose", "popupShown" })
    client.hide(NS0, "Panel", { "rowSize", "setRowSize" })
    client.hide(NS0, "Alerts", { "set" })
  end)
  client.login()
  local NS = KoboldsCandleNS
  popupLog = { opened = 0, closed = 0, frame = nil, onClose = nil }
  if o.popup then
    NS.Window.popup = function(fr, onClose)
      popupLog.opened = popupLog.opened + 1
      popupLog.frame, popupLog.onClose = fr, onClose
      return true
    end
    NS.Window.popupClose = function()
      popupLog.closed = popupLog.closed + 1
      if popupLog.frame then popupLog.frame:Hide() end
      if popupLog.onClose then popupLog.onClose() end
    end
  end
  return NS
end

-- a spy over an owner's function: counts the calls and passes them on
local function spy(t, name)
  local orig = t[name]
  local s = { n = 0, args = {} }
  t[name] = function(...)
    s.n = s.n + 1
    s.args[#s.args + 1] = { ... }
    return orig(...)
  end
  s.restore = function() t[name] = orig end
  return s
end

local function rowOf(NS, key)
  for _, s in ipairs(NS.Settings.model()) do
    for _, r in ipairs(s.rows) do if r.key == key then return r, s end end
  end
  return nil
end
local function section(NS, key)
  for _, s in ipairs(NS.Settings.model()) do if s.key == key then return s end end
  return nil
end
local function errorsSaid(NS)
  local c = KoboldsCandleDB and KoboldsCandleDB.collect
  local e = c and c.said and c.said["(errors)"]
  return e and e.lines or {}
end
local function deepCopy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = deepCopy(v) end
  return o
end

-- ---- 1. loads, the command, the panel without the shell's popup ----------------------------------------------------
do
  local NS = boot()
  check(type(NS.Settings) == "table" and type(NS.Settings.open) == "function" and type(NS.Settings.close) == "function"
    and type(NS.Settings.toggle) == "function", "NS.Settings.open / close / toggle exist (contract 3.1)")
  check(NS.Window.popup == nil, "this tree has no NS.Window.popup (SHELL's): the fall back is used")
  client.slash("look")
  local wf = NS.Window.frame()
  check(wf and wf:IsShown(), "the window is open")
  client.slash("settings")
  check(NS.Settings.shown(), "/candle settings opens the panel")
  local P = NS.Settings.frames()
  check(P and P.frame and P.frame.parent == wf, "without the popup contract the panel is a plain child of the window")
  check(NS.Settings.view.popup == false and NS.Settings.view.parent == "Candle's window", "the view says so")
  check(has(UISpecialFrames, "KoboldsCandleSettings") ~= nil, "Escape: the panel's name is in UISpecialFrames")
  check(P.close ~= nil, "it has a Close control")
  -- no strata of its own (the lesson of 2026-11-21): SetFrameStrata never called on the panel
  local strata = false
  for _, fr in ipairs({ P.frame, P.clip, P.content }) do if rawget(fr, "strata") then strata = true end end
  check(not strata, "no strata of its own")
  -- Close
  P.close.scripts.OnClick(P.close, "LeftButton")
  check(not NS.Settings.shown(), "Close hides it")
  check(wf:IsShown(), "and the window stays")
  NS.Settings.toggle()
  check(NS.Settings.shown(), "toggle opens it again")
  -- Escape as the game does it: every shown frame named in UISpecialFrames is hidden
  _G.KoboldsCandleSettings:Hide()
  check(not NS.Settings.shown() and NS.Settings.view.closed >= 2, "Escape closes it (and is counted)")
  -- /candle settings with the window closed opens the window first
  NS.Window.toggle(false)
  client.slash("settings open")
  check(NS.Window.frame():IsShown() and NS.Settings.shown(), "/candle settings open with the window closed opens both")
  check(#errorsSaid(NS) == 0, "no error was caught (" .. tostring(errorsSaid(NS)[1]) .. ")")
end

-- ---- 2. the model: sections, rows, what is shown and why not ------------------------------------------------------
do
  local NS = boot()
  client.slash("look")
  NS.Settings.open()
  local keys = {}
  for _, s in ipairs(NS.Settings.model()) do keys[#keys + 1] = s.key end
  check(table.concat(keys, ",") == "keys,tips,cmap,gmap,mini,list,look,data", "eight sections in order (" .. table.concat(keys, ",") .. ")")
  for _, k in ipairs({ "keys.quest", "keys.map", "tips.on", "cmap.take", "cmap.log", "cmap.spots", "cmap.notyet", "cmap.done",
    "cmap.unsure", "people.on", "people.group", "people.graves", "people.flight", "people.places", "people.names", "gmap.on",
    "gmap.take", "gmap.notyet", "mini.on", "mini.size", "mini.button", "list.soon", "look.marks", "data.built", "data.reset" }) do
    local r = rowOf(NS, k)
    check(r and r.shown, "row " .. k .. " is shown")
    check(r and type(r.read) == "string" and r.read ~= "" and type(r.set) == "string" and r.set ~= "", "row " .. k .. " names its owner calls")
    check(r and type(r.line) == "string" and r.line ~= "", "row " .. k .. " has its quiet line")
  end
  local rr = rowOf(NS, "list.rows")
  check(rr and not rr.shown and tostring(rr.need):find("Panel.rowSize", 1, true), "Row size is not shown: no Panel.setRowSize in this tree")
  local lu = rowOf(NS, "list.levelup")
  check(lu and not lu.shown and tostring(lu.need):find("Alerts.on / set", 1, true), "the level-up line is not shown: no Alerts.set today")
  check(NS.Settings.view.rows["list.rows"] == nil and NS.Settings.view.rows["list.levelup"] == nil, "and not drawn")
  -- the owners' answers are the values shown
  check(rowOf(NS, "tips.on").value == NS.Tips.on(), "Tooltips reads Tips.on()")
  check(rowOf(NS, "cmap.notyet").value == true and rowOf(NS, "gmap.notyet").value == false, "Not yet: on for Candle's map, off for the game's (their defaults)")
  check(rowOf(NS, "list.soon").value == NS.WorldMap.soon(), "Soon reads WorldMap.soon()")
  check(rowOf(NS, "look.marks").value == NS.Skin.marksMode(), "Look reads Skin.marksMode()")
  check(rowOf(NS, "people.names").value == NS.People.names(), "names read People.names()")
  check(rowOf(NS, "mini.size").value == 14, "the minimap's mark size: its default 14")
  check(rowOf(NS, "data.built").value == tostring(NS.DB.meta.built), "the data's build stamp (" .. tostring(rowOf(NS, "data.built").value) .. ")")
  -- the stand-ins of the contracts of the other builders: the rows appear
  local saved = { size = "normal", lu = true }
  NS.Panel.rowSize = function() return saved.size end
  NS.Panel.setRowSize = function(v) saved.size = v end
  NS.Alerts.set = function(on) saved.lu = on end
  local oldOn = NS.Alerts.on
  NS.Alerts.on = function() return saved.lu end
  NS.Settings.paint()
  check(rowOf(NS, "list.rows").shown and rowOf(NS, "list.rows").value == "normal", "with Panel.rowSize / setRowSize: Row size shown")
  check(NS.Settings.view.rows["list.rows"] ~= nil and NS.Settings.view.rows["list.levelup"] ~= nil, "both rows drawn once their owner calls exist")
  check(NS.Settings.change("list.rows", "roomy") and saved.size == "roomy", "Row size writes through Panel.setRowSize")
  check(NS.Settings.change("list.levelup", false) and saved.lu == false and rowOf(NS, "list.levelup").value == false,
    "the level-up line writes through Alerts.set")
  NS.Panel.rowSize, NS.Panel.setRowSize, NS.Alerts.set, NS.Alerts.on = nil, nil, nil, oldOn
  NS.Settings.paint()
  check(NS.Settings.view.rows["list.rows"] == nil, "gone again when the owner call goes")
  check(#errorsSaid(NS) == 0, "no error was caught")
end

-- ---- 3. every control writes through its owner's setter -----------------------------------------------------------
do
  local NS = boot()
  client.slash("look")
  NS.Settings.open()
  local P = NS.Settings.frames()
  -- Tooltips: a click on the row is the switch
  local s = spy(NS.Tips, "set")
  local before = NS.Tips.on()
  local row = P.rows["tips.on"]
  row.b.scripts.OnClick(row.b, "LeftButton")
  check(s.n == 1 and s.args[1][1] == not before, "a click on the Tooltips row calls Tips.set(" .. tostring(not before) .. ")")
  check(NS.Tips.on() == not before and rowOf(NS, "tips.on").value == not before, "and the row reads the new value from Tips.on()")
  check(NS.Settings.view.lastPaint == "tips", "only that section was painted again (" .. tostring(NS.Settings.view.lastPaint) .. ")")
  check(NS.Settings.view.rows["tips.on"].value == not before, "the drawn row shows it")
  s.restore()
  -- a layer of Candle's map: WorldMap.set, saved for both maps
  s = spy(NS.WorldMap, "set")
  check(NS.Settings.change("cmap.done", true), "Done on Candle's map")
  check(s.n == 1 and s.args[1][1] == "done" and s.args[1][2] == true, "through WorldMap.set(\"done\", true)")
  check(NS.WorldMap.layer("done", "window") and NS.WorldMap.layer("done", "game"), "both maps follow (one saved switch)")
  check(rowOf(NS, "gmap.done").value == true, "the game's map's row reads it too")
  -- the game's map's master switch greys its layers
  check(NS.Settings.change("gmap.on", false) and NS.WorldMap.on() == false, "Candle's marks on the game's map: off, through WorldMap.set(\"on\")")
  local gl = rowOf(NS, "gmap.take")
  check(gl.grey and gl.grey:find("off on the game's map", 1, true), "its layers greyed with the reason")
  check(NS.Settings.change("gmap.take", false) == false and NS.WorldMap.layer("take", "game") == true, "a greyed row changes nothing")
  check(rowOf(NS, "cmap.take").grey == nil, "Candle's own map's layers are not greyed")
  NS.Settings.change("gmap.on", true)
  s.restore()
  -- people: master, a layer, the names
  local so = spy(NS.People, "setOn")
  check(NS.Settings.change("people.on", false) and so.n == 1 and NS.People.on() == false, "People and places: off through People.setOn")
  check(rowOf(NS, "people.flight").grey ~= nil, "the four layers greyed while off")
  NS.Settings.change("people.on", true)
  so.restore()
  local sl = spy(NS.People, "setLayer")
  check(NS.Settings.change("people.flight", false) and sl.n == 1 and sl.args[1][1] == "flight" and NS.People.layer("flight") == false,
    "Flight masters: off through People.setLayer(\"flight\", false)")
  sl.restore()
  local slash = spy(NS, "slash")
  check(NS.Settings.change("people.names", "on") and NS.People.names() == "on", "names: on")
  check(slash.n == 1 and slash.args[1][1] == "people names on", "through the owner's command (no People.setNames in this tree)")
  slash.restore()
  local named
  NS.People.setNames = function(v) named = v end
  NS.Settings.change("people.names", "off")
  check(named == "off", "through People.setNames when it exists")
  NS.People.setNames = nil
  -- the minimap
  local sm = spy(NS.MiniMarks, "set")
  check(NS.Settings.change("mini.on", false) and sm.n == 1 and NS.MiniMarks.on() == false, "minimap marks off through MiniMarks.set")
  sm.restore()
  local sc = spy(NS.MiniMarks, "command")
  check(NS.Settings.change("mini.size", 16) and sc.n == 1 and sc.args[1][1] == "size 16", "mark size 16 through /candle mini size")
  check(rowOf(NS, "mini.size").value == 16, "and the row reads 16")
  sc.restore()
  local sb = spy(NS.Window, "setMinimap")
  check(NS.Settings.change("mini.button", false) and sb.n == 1 and sb.args[1][1] == false, "the minimap button off through Window.setMinimap")
  check(rowOf(NS, "mini.button").value == false, "and the row reads it off")
  sb.restore()
  -- soon: the owner's direct setter (WorldMap.setSoon), one change signal, one repaint
  local cs = spy(NS.WorldMap, "cycleSoon")
  local ss = spy(NS.WorldMap, "setSoon")
  local shownSoon = NS.Settings.shown()
  local p0 = NS.Settings.view.paints
  check(NS.Settings.change("list.soon", 8) and NS.WorldMap.soon() == 8, "soon 8 (" .. NS.WorldMap.soon() .. ")")
  check(ss.n == 1 and cs.n == 0, "through WorldMap.setSoon once, no cycling (" .. ss.n .. " set, " .. cs.n .. " cycles)")
  check(shownSoon and NS.Settings.view.paints - p0 == 1, "F10: the change repaints the panel ONCE ("
    .. tostring(NS.Settings.view.paints - p0) .. " paints, panel " .. tostring(shownSoon) .. ")")
  check(NS.Settings.change("list.soon", 1) and NS.WorldMap.soon() == 1, "soon 1: straight down")
  cs.restore()
  ss.restore()
  -- without setSoon (an older WorldMap): cycleSoon is stepped and the panel is still painted once
  local keepSet = NS.WorldMap.setSoon
  NS.WorldMap.setSoon = nil
  local cs2 = spy(NS.WorldMap, "cycleSoon")
  local p1 = NS.Settings.view.paints
  check(NS.Settings.change("list.soon", 3) and NS.WorldMap.soon() == 3 and cs2.n == 2, "no setSoon: cycleSoon twice from 1 (" .. cs2.n .. ")")
  check(not shownSoon or NS.Settings.view.paints - p1 == 1, "and one repaint (" .. tostring(NS.Settings.view.paints - p1) .. ")")
  cs2.restore()
  NS.WorldMap.setSoon = keepSet
  NS.Settings.change("list.soon", 8)
  NS.Settings.change("list.soon", 1)
  -- look
  local wp = spy(NS.Window, "paint")
  local sk = spy(NS.Skin, "setMarksMode")
  check(NS.Settings.change("look.marks", "glyph") and NS.Skin.marksMode() == "glyph", "marks as glyphs")
  check(sk.n == 1 and wp.n >= 1, "through Skin.setMarksMode, then the window painted")
  sk.restore() wp.restore()
  -- a chip's click
  local chips = P.rows["look.marks"].chips
  check(#chips == 2, "Look has two chips")
  chips[1].scripts.OnClick(chips[1], "LeftButton")
  check(NS.Skin.marksMode() == "art", "a click on The game's art chip sets art")
  -- nothing of Settings' own is saved: the only settings keys are the owners'
  local keysNow = {}
  for k in pairs(NS.settings()) do keysNow[#keysNow + 1] = k end
  table.sort(keysNow)
  local own = { settings = true, settingsPanel = true, panel = true }
  local found = false
  for _, k in ipairs(keysNow) do if own[k] then found = true end end
  check(not found, "no saved key of Settings' own (" .. table.concat(keysNow, ",") .. ")")
  check(#errorsSaid(NS) == 0, "no error was caught (" .. tostring(errorsSaid(NS)[1]) .. ")")
end

-- ---- 4. the keys: on, off, the lines, combat, a client without the binding calls -------------------------------------
do
  local NS = boot()
  client.slash("look")
  NS.Settings.open()
  local r = rowOf(NS, "keys.map")
  check(r.value == false and r.grey == nil, "the map key: off, not greyed")
  check(r.line:find("Off: the key is the game's.", 1, true) and r.line:find("The game's map opens with: M.", 1, true),
    "off: the line says the key is the game's and which key opens the game's map (" .. r.line .. ")")
  local ks = spy(NS.Keys, "set")
  check(NS.Settings.change("keys.map", true) and ks.n == 1 and ks.args[1][1] == "map" and ks.args[1][2] == true, "on through Keys.set(\"map\", true)")
  local q, m = NS.Keys.settings()
  check(m == true and q == false, "Keys.settings() says so")
  r = rowOf(NS, "keys.map")
  check(r.value == true and r.line:find("Not confirmed yet", 1, true), "the line: not confirmed yet (" .. r.line .. ")")
  check(r.line:find("The game's map opens with: SHIFT-M.", 1, true), "and the way back: SHIFT-M")
  NS.Keys.view.confirmed.map = true
  check(rowOf(NS, "keys.map").line:find("Confirmed: a press reached Candle.", 1, true), "confirmed once a press reached Candle")
  -- combat
  combat = true
  client.fire("PLAYER_REGEN_DISABLED")
  check(NS.Settings.view.rows["keys.quest"].grey == NS.Settings.COMBAT, "in combat: the drawn Keys rows are greyed with the reason (the event repaints)")
  r = rowOf(NS, "keys.quest")
  check(r.grey == NS.Settings.COMBAT, "the model too")
  local n = ks.n
  local ok, why = NS.Settings.change("keys.quest", true)
  check(not ok and why == NS.Settings.COMBAT and ks.n == n, "a change in combat is refused before Keys.set")
  local P = NS.Settings.frames()
  local row = P.rows["keys.quest"]
  row.b.scripts.OnClick(row.b, "LeftButton")
  check(ks.n == n and select(1, NS.Keys.settings()) == false, "a click on the greyed row does nothing")
  check(rowOf(NS, "tips.on").grey == nil, "other sections are not greyed in combat")
  combat = false
  client.fire("PLAYER_REGEN_ENABLED")
  check(NS.Settings.view.rows["keys.quest"].grey == nil, "out of combat: greyed no more")
  -- the owner refuses: its reason shows on the row
  local oldSet = NS.Keys.set
  NS.Keys.set = function() return false, "a reason of Keys'" end
  ok, why = NS.Settings.change("keys.quest", true)
  check(not ok and why == "a reason of Keys'" and rowOf(NS, "keys.quest").why == "a reason of Keys'", "a refusal of the owner shows its reason on the row")
  NS.Keys.set = oldSet
  check(NS.Settings.change("keys.quest", false) and rowOf(NS, "keys.quest").why == nil, "a change that works clears it")
  ks.restore()
  check(#errorsSaid(NS) == 0, "no error was caught (" .. tostring(errorsSaid(NS)[1]) .. ")")

  NS = boot({ noBindings = true })
  client.slash("look")
  NS.Settings.open()
  r = rowOf(NS, "keys.quest")
  check(r.grey and r.grey:find("Not on this client", 1, true) and r.grey:find("GetBindingKey", 1, true), "no binding calls: greyed with Keys.cannot()'s reason")
end

-- ---- 5. the reset asks first, then goes through /candle reset --------------------------------------------------------
do
  local NS = boot()
  client.slash("look")
  NS.Settings.open()
  NS.Tips.set(false)
  NS.Settings.change("list.soon", 8)
  local r = rowOf(NS, "data.reset")
  check(#r.actions == 1 and r.actions[1].text == "Clear...", "one button: Clear...")
  local slash = spy(NS, "slash")
  local P = NS.Settings.frames()
  local b = P.rows["data.reset"].buttons[1]
  b.scripts.OnClick(b, "LeftButton")
  check(slash.n == 0, "the first click only asks")
  r = rowOf(NS, "data.reset")
  check(r.line == "Clear settings and window layout? Characters, goals and collected readings are kept.", "the question (" .. tostring(r.line) .. ")")
  check(#r.actions == 2 and r.actions[1].text == "Keep them" and r.actions[2].text == "Clear", "two buttons: Keep them, Clear")
  check(NS.Settings.view.rows["data.reset"].line == r.line, "drawn")
  -- review F2: a double click on Clear... must not clear: "Keep them" is under the cursor (the place and the very
  -- button "Clear..." was), "Clear" beside it, and the row ignores clicks for 0.4 s after asking
  local order = P.rows["data.reset"].order or {}
  check(order[1] == "Keep them" and order[2] == "Clear", "F2: right to left: Keep them where Clear... was, then Clear ("
    .. table.concat(order, ", ") .. ")")
  check(P.rows["data.reset"].buttons[1] == b, "F2: the button under the cursor is the one clicked, now Keep them")
  local clearB = P.rows["data.reset"].buttons[2]
  clearB.scripts.OnClick(clearB, "LeftButton")
  check(slash.n == 0 and #rowOf(NS, "data.reset").actions == 2, "F2: Clear clicked within 0.4 s of the question: ignored")
  b.scripts.OnClick(b, "LeftButton")
  check(#rowOf(NS, "data.reset").actions == 2, "F2: Keep them within 0.4 s: ignored too (the second click of a double click)")
  client.tick(0.5)
  local keep = P.rows["data.reset"].buttons[1]
  keep.scripts.OnClick(keep, "LeftButton")
  check(slash.n == 0 and #rowOf(NS, "data.reset").actions == 1, "Keep them: nothing cleared, the question gone")
  NS.Settings.change("data.reset", 1)
  KoboldsCandleDB.chars["Someone-Else"] = { done = "1" }
  NS.Settings.change("data.reset", 2)
  check(slash.n == 1 and slash.args[1][1] == "reset", "Clear: /candle reset through NS.slash")
  check(NS.Tips.on() == true and NS.WorldMap.soon() == 3, "the settings are back to their defaults")
  check(KoboldsCandleDB.chars["Someone-Else"] ~= nil, "characters are kept")
  check(rowOf(NS, "tips.on").value == true and NS.Settings.view.rows["tips.on"].value == true, "the panel painted again with them")
  slash.restore()
  -- closing forgets the question
  NS.Settings.change("data.reset", 1)
  NS.Settings.close()
  NS.Settings.open()
  check(#rowOf(NS, "data.reset").actions == 1, "a closed panel forgets the question")
  check(#errorsSaid(NS) == 0, "no error was caught (" .. tostring(errorsSaid(NS)[1]) .. ")")
end

-- ---- 6. the scroll --------------------------------------------------------------------------------------------------
do
  local NS = boot()
  client.slash("look")
  NS.Settings.open()
  local v = NS.Settings.view
  check(v.h <= 660 - 40 + 1 and v.contentH > v.clipH, "taller than the window: it scrolls (content " .. v.contentH .. ", shown " .. v.clipH .. ")")
  check(NS.Settings.scroll("foot") == v.contentH - v.clipH, "scrolled to the foot")
  local P = NS.Settings.frames()
  P.frame.scripts.OnMouseWheel(P.frame, 1)
  check(v.off == v.contentH - v.clipH - NS.Settings.WHEEL, "a wheel step up")
  check(NS.Settings.scroll(-50) == 0 and NS.Settings.scroll("top") == 0, "never above the top")
  -- every row its own box with a highlight in the HIGHLIGHT layer
  local all = true
  for _, r in pairs(P.rows) do if not (r.b and r.hl and r.bg and r.edge) then all = false end end
  check(all, "every row has its own box, background, edge and highlight")
end

-- ---- 7. the shell's popup contract (stood in) -----------------------------------------------------------------------
do
  local NS = boot({ popup = true })
  client.slash("look")
  NS.Settings.open()
  local P = NS.Settings.frames()
  check(popupLog.opened == 1 and popupLog.frame == P.frame, "through NS.Window.popup(frame, onClose)")
  check(NS.Settings.view.popup == true and NS.Settings.view.parent == "the window's catcher", "the view says so")
  check(has(UISpecialFrames, "KoboldsCandleSettings") == nil, "Escape is the shell's: not in UISpecialFrames")
  -- a click outside: the shell hides it and calls onClose
  popupLog.frame:Hide()
  popupLog.onClose()
  check(not NS.Settings.shown(), "the shell's close hides it")
  NS.Settings.open()
  NS.Settings.close()
  check(popupLog.closed == 1 and not NS.Settings.shown(), "Close goes through NS.Window.popupClose")
  -- a shell that refuses: the plain child
  NS.Window.popup = function() return false end
  NS.Settings.open()
  check(NS.Settings.view.popup == false and NS.Settings.shown(), "a refusing popup: the plain child of the window")
end

-- ---- 8. an owner absent or raising; the status ------------------------------------------------------------------------
do
  local NS = boot()
  client.slash("look")
  NS.Settings.open()
  local tips = NS.Tips
  NS.Tips = nil
  NS.Settings.paint()
  check(NS.Settings.view.rows["tips.on"] == nil, "no Tips: the row is not drawn")
  check(not rowOf(NS, "tips.on").shown and NS.Settings.view.err == nil, "and the panel paints without it")
  local st = NS.Settings.statusLines()
  check(has(st, "not shown: \"Needed for\" lines on the game's tooltips (Tips.on / set absent)"), "the status names it and the call it waits for")
  NS.Tips = tips
  local oldOn = NS.Tips.on
  NS.Tips.on = function() error("Tips raised") end
  NS.Settings.paint()
  local r = rowOf(NS, "tips.on")
  check(r.shown and r.err and r.err:find("Tips raised", 1, true) and r.text == "?", "an owner that raises: the row reads ?, the error kept")
  check(NS.Settings.view.err == nil, "the panel still paints")
  NS.Tips.on = oldOn
  NS.Settings.paint()
  -- the status lines (the word /candle settings status was removed by M1-055; Settings.statusLines stays)
  local text = table.concat(NS.Settings.statusLines(), "\n")
  check(text:find("Keys:", 1, true) and text:find("The quest log key opens Candle: off (reads Keys.settings(); sets Keys.set(\"quest\", on))", 1, true),
    "the status lines: each row, its value and the owner calls")
  check(text:find("\"Soon\": levels ahead: 3 (reads WorldMap.soon()", 1, true), "the soon row")
  check(text:find("not shown: Row size (Panel.rowSize / Panel.setRowSize absent)", 1, true), "the rows not shown")
  check(text:find("2 rows not shown.", 1, true), "and how many")
  client.chat = {}
  client.slash("settings status")
  check(not table.concat(client.chat, "\n"):find("Keys:", 1, true), "/candle settings status is no longer a word (M1-055)")
  check(#errorsSaid(NS) == 0, "no error was caught (" .. tostring(errorsSaid(NS)[1]) .. ")")
end

io.stdout:write(string.format("settings_mock: %d passed, %d failed\n", pass, fail))
os.exit(fail == 0 and 0 or 1)
