-- The map key and the quest log key (Keys.lua, notes/own-window-plan.md section 6) against a stand-in of the game's
-- key bindings and a STRICT stand-in of the game's map window (world_stand.lua: any mutating call on a stand-in
-- Blizzard frame, or a key written on one, is a failure).
--   luajit tests/lua/keys_mock.lua KoboldsCandle          (exits non-zero on a failure; one summary line)
-- needs: kobold-db
--
-- The binding stand-in follows the API documentation only (nothing of it is seen on Forever): GetBindingKey(command)
-- answers every key bound to it; GetBindingAction(key, true) answers an override first, then the saved binding,
-- else ""; SetOverrideBindingClick / SetOverrideBinding / ClearOverrideBindings raise in combat and fire
-- UPDATE_BINDINGS at once; a key press runs the override's click (down, then up) or counts the game's command.
local dir = (arg and arg[1] or "KoboldsCandle"):gsub("[/\\]$", "")
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")
local stand = dofile(here .. "world_stand.lua")
local t = client.checker()

local files = {}
for line in io.lines(dir .. "/KoboldsCandle.toc") do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end

local B        -- the binding stand-in
local S        -- client.state
local NS

local function bindings(o)
  B = { binds = o.binds or { M = "TOGGLEWORLDMAP", L = "TOGGLEQUESTLOG" }, over = {}, calls = {}, game = {}, fired = 0,
    failClick = o.failClick }
  local function rec(n) B.calls[n] = (B.calls[n] or 0) + 1 end
  local function locked(n) if S.combat then error(n .. ": blocked during combat", 2) end end
  local function fire() B.fired = B.fired + 1 client.fire("UPDATE_BINDINGS") end
  _G.GetBindingKey = function(cmd)
    rec("GetBindingKey")
    local ks = {}
    for k, c in pairs(B.binds) do if c == cmd then ks[#ks + 1] = k end end
    table.sort(ks)
    return unpack(ks)
  end
  _G.GetBindingAction = function(key, check)
    rec("GetBindingAction")
    if check then for _, tb in pairs(B.over) do if tb[key] then return tb[key] end end end
    return B.binds[key] or ""
  end
  _G.SetOverrideBindingClick = function(owner, prio, key, name, mb)
    rec("SetOverrideBindingClick")
    locked("SetOverrideBindingClick")
    if B.failClick then error("SetOverrideBindingClick: refused") end
    assert(type(owner) == "table" and prio == false and type(key) == "string" and type(name) == "string", "SetOverrideBindingClick arguments")
    B.over[owner] = B.over[owner] or {}
    B.over[owner][key] = "CLICK " .. name .. ":" .. (mb or "LeftButton")
    fire()
  end
  _G.SetOverrideBinding = function(owner, prio, key, cmd)
    rec("SetOverrideBinding")
    locked("SetOverrideBinding")
    B.over[owner] = B.over[owner] or {}
    B.over[owner][key] = cmd
    fire()
  end
  _G.ClearOverrideBindings = function(owner)
    rec("ClearOverrideBindings")
    locked("ClearOverrideBindings")
    B.over[owner] = nil
    fire()
  end
end

-- the game resolving a key press: our override's click (down, then up `hold` seconds later), else the game's
-- command. B.clicks = "both" (default) | "down" (a client that sends only down clicks) | "up" (only up clicks).
local function press(key, hold)
  local a = ""
  for _, tb in pairs(B.over) do if tb[key] then a = tb[key] end end
  if a == "" then a = B.binds[key] or "" end
  local name, mb = a:match("^CLICK ([^:]+):(.+)$")
  if name then
    local f = _G[name]
    assert(type(f) == "table" and type(f.scripts.OnClick) == "function", "the clicked button has OnClick")
    local how = B.clicks or "both"
    if how ~= "up" then f.scripts.OnClick(f, mb, true) end
    if hold then client.tick(hold) end
    if how ~= "down" then f.scripts.OnClick(f, mb, false) end
    return "candle"
  end
  if a ~= "" then B.game[a] = (B.game[a] or 0) + 1 return a end
  return nil
end
local function overrides()
  local out, n = {}, 0
  for _, tb in pairs(B.over) do for k, v in pairs(tb) do out[k] = v n = n + 1 end end
  return out, n
end

-- o.binds, o.without (global names), o.settings, o.inst = "pvp" | "arena" | nil, o.combat, o.failClick
local function boot(o)
  o = o or {}
  client.install()
  S = client.state
  for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do client.events[e] = true end
  _G.UISpecialFrames = {}
  stand.build(client)
  _G.GameTooltip = nil
  bindings(o)
  S.combat = o.combat == true
  S.inst = o.inst
  _G.InCombatLockdown = function() return S.combat == true end
  _G.IsInInstance = function() if S.inst then return true, S.inst end return false, "none" end
  _G.GetScreenWidth = function() return 1920 end
  -- the game's own window functions: Candle must never call them
  B.toggles = 0
  _G.ToggleWorldMap = function() B.toggles = B.toggles + 1 end
  _G.ToggleQuestLog = function() B.toggles = B.toggles + 1 end
  -- the keys held down (section 20, K7): o.down = { M = true, ... }, read through IsKeyDown; nil = no IsKeyDown
  B.down = o.down
  _G.IsKeyDown = o.down and function(k) return B.down[k] == true end or nil
  _G.IsShiftKeyDown, _G.IsControlKeyDown, _G.IsAltKeyDown = nil, nil, nil
  for _, w in ipairs(o.without or {}) do _G[w] = nil end
  if o.settings then _G.KoboldsCandleDB = { settings = o.settings } end
  if o.db then _G.KoboldsCandleDB = o.db end          -- a saved file from an earlier session (section 19)
  local ok, err = pcall(client.load, dir, files)
  t.ok(ok, "every file loads: " .. tostring(err))
  client.login()
  NS = _G.KoboldsCandleNS
  return NS
end

local function shown() local f = NS.Window.frame() return f ~= nil and f:IsShown() == true end
local function slash(words) client.chat = {} client.slash(words) return table.concat(client.chat, "\n") end
-- the status lines (the word /candle keys status was removed by M1-055; Keys.statusLines() is what it printed)
local function status() return table.concat(NS.Keys.statusLines(), "\n") end
local function clean(label)
  t.eq(#stand.bad, 0, label .. ": nothing mutating called on the game's frames (" .. tostring(stand.bad[1]) .. ")")
  local same, which = stand.unchanged()
  t.ok(same, label .. ": the game's frames' tables are unchanged (" .. tostring(which) .. ")")
  t.eq(B.toggles, 0, label .. ": the game's ToggleWorldMap / ToggleQuestLog never called")
end

-- 1. Off by default: no binding call is made at all, the keys are the game's
boot()
t.ok(type(NS.Keys) == "table", "NS.Keys is set")
local q, m = NS.Keys.settings()
t.ok(q == false and m == false, "both switches are off by default")
t.eq(B.calls.SetOverrideBindingClick, nil, "off: no override set")
t.eq(B.calls.ClearOverrideBindings, nil, "off: nothing cleared either")
t.eq(press("M"), "TOGGLEWORLDMAP", "off: M is the game's map")
t.eq(press("L"), "TOGGLEQUESTLOG", "off: L is the game's quest log")
local st0 = status()
t.ok(st0:find("quest log key -> Candle off, map key -> Candle off", 1, true) ~= nil, "status says both are off")
t.ok(st0:find("GetBindingKey yes", 1, true) and st0:find("SetOverrideBindingClick yes", 1, true)
  and st0:find("IsInInstance yes", 1, true) and st0:find("InCombatLockdown yes", 1, true), "status lists the calls that exist")
t.ok(st0:find("not seen on Forever", 1, true) ~= nil, "status says the calls are not seen on Forever")
t.ok(st0:find("TOGGLEWORLDMAP): M", 1, true) and st0:find("TOGGLEQUESTLOG): L", 1, true), "status lists the keys found for each command")
t.ok(st0:find("why: both switches are off", 1, true) ~= nil, "status says why nothing is set")
t.ok(st0:find("in combat: no", 1, true) and st0:find("not a battleground or arena", 1, true), "status says combat and place")
clean("off")

-- 2. The quest key: L clicks our hidden button, Shift-L is the game's quest log, M stays the game's
slash("keys quest")
q, m = NS.Keys.settings()
t.ok(q == true and m == false, "/candle keys quest turns the quest key on only")
t.eq(_G.KoboldsCandleDB.settings.keys.quest, true, "the switch is saved in settings.keys")
local ov = overrides()
t.eq(ov.L, "CLICK KoboldsCandleKeyButton:quest", "L clicks our button with the mouse button name quest")
t.eq(ov.M, nil, "M is not taken")
t.eq(ov["SHIFT-L"], "TOGGLEQUESTLOG", "Shift-L is free and bound to the game's own quest log command")
local btn = _G.KoboldsCandleKeyButton
t.ok(type(btn) == "table" and btn.shown ~= true, "the hidden button exists and is never shown")
t.ok(not shown(), "the window is closed")
t.eq(press("L"), "candle", "L clicks Candle's button")
t.ok(shown(), "L opens Candle's window (one open for a down and an up click)")
t.eq(NS.Keys.view.opened, 1, "opened once")
t.eq(press("L"), "candle", "L again")
t.ok(not shown(), "the same key closes it")
t.eq(press("SHIFT-L"), "TOGGLEQUESTLOG", "Shift-L runs the game's own quest log command")
t.ok(not shown(), "Shift-L does not open Candle")
t.eq(press("M"), "TOGGLEWORLDMAP", "M is still the game's map")
local st1 = status()
t.ok(st1:find("L: Candle's (reads back: CLICK KoboldsCandleKeyButton:quest)", 1, true) ~= nil, "status: L is Candle's, read back")
t.ok(st1:find("L + a modifier, for the game's quest log: taken: SHIFT-L opens the game's quest log", 1, true) ~= nil, "status: Shift-L was taken")
t.ok(st1:find("M: the game's", 1, true) ~= nil, "status: M is the game's")
t.ok(st1:find("overrides set now: 2", 1, true) ~= nil, "status counts two overrides")
t.ok(st1:find("quest 2 down / 2 up", 1, true) ~= nil, "status counts the presses seen")
clean("quest key")

-- 3. Both keys; the window opens at the character's zone; the quest key shows the list, the map key keeps the page
slash("keys both")
ov = overrides()
t.eq(ov.M, "CLICK KoboldsCandleKeyButton:map", "M clicks our button with map")
t.eq(ov["SHIFT-M"], "TOGGLEWORLDMAP", "Shift-M is the game's map")
t.eq(ov.L, "CLICK KoboldsCandleKeyButton:quest", "L still ours")
press("M")
t.ok(shown(), "M opens the window")
local st = NS.Window.state
local home = st.zone
t.ok(type(home) == "string", "the window shows a zone (" .. tostring(home) .. ")")
local other = NS.Model.findZone("The Barrens", NS.Window.env())
t.ok(type(other) == "string" and other ~= home, "another zone to pick (" .. tostring(other) .. ")")
NS.Window.setZone(other)
t.eq(st.zone, other, "the player picked another zone")
press("M")
t.ok(not shown(), "M closes it")
press("M")
t.ok(shown(), "M opens it again")
t.eq(st.zone, home, "at the character's zone, not the zone picked before")
st:openQuest(840)
t.ok(st.open == true, "a quest page is open")
press("M") press("M")
t.ok(shown() and st.open == false and st.sel == false,
  "the map key opens the window fresh: the list, no quest page (owner, 2026-11-19; this settles LK13)")
press("M")
press("L")
t.ok(shown() and st.open == false, "the quest key opens it on the list")
press("L")
t.ok(not shown(), "and closes it")
-- once down clicks are seen, an up click is the end of a press: it does nothing
btn.scripts.OnClick(btn, "map", false)
t.ok(not shown(), "an up click after downs were seen does nothing")
btn.scripts.OnClick(btn, "LeftButton", false)
t.ok(not shown(), "a click with another button name does nothing")
clean("both keys")

-- 4. Turning off gives every key back at once
slash("keys off")
local _, n = overrides()
t.eq(n, 0, "/candle keys off clears every override")
t.eq(press("M"), "TOGGLEWORLDMAP", "off: M is the game's again")
t.eq(press("L"), "TOGGLEQUESTLOG", "off: L is the game's again")
q, m = NS.Keys.settings()
t.ok(q == false and m == false, "both switches are off")
t.eq(_G.KoboldsCandleDB.settings.keys.quest, nil, "the off switch is not written (the default)")
slash("keys map on") slash("keys map off")
t.eq(select(2, overrides()), 0, "keys map on / off: on then cleared")
slash("keys quest") slash("keys quest")
t.eq(select(2, overrides()), 0, "keys quest twice toggles back off")
clean("off again")

-- 5. Combat: a change is held back, then made when combat ends
boot()
S.combat = true
client.fire("PLAYER_REGEN_DISABLED")
local said = slash("keys map")
t.eq(select(2, overrides()), 0, "in combat: nothing set")
t.eq(B.calls.SetOverrideBindingClick, nil, "in combat: the set call is not even tried")
t.ok(NS.Keys.view.held == true, "the change is held")
t.ok(said:find("when combat ends: Candle takes the map key", 1, true) ~= nil, "the command says what waits for combat to end")
t.ok(said:find("press the map key once to confirm", 1, true) ~= nil, "and to press the key once when combat ends")
t.ok(status():find("waiting for combat to end: Candle takes the map key", 1, true) ~= nil, "status says what is waiting")
S.combat = false
client.fire("PLAYER_REGEN_ENABLED")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "combat over: M is set")
t.ok(NS.Keys.view.held == false, "nothing held any more")
-- the window opens and closes in combat once the binding is set
S.combat = true
press("M")
t.ok(shown(), "in combat the key still opens the window")
press("M")
-- turning off in combat is held too
slash("keys off")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "turning off in combat: still set")
S.combat = false
client.fire("PLAYER_REGEN_ENABLED")
t.eq(select(2, overrides()), 0, "combat over: cleared")
clean("combat")

-- 6. Bindings changed by the player: the new key is taken, the old one given back; our own changes do not loop
boot({ settings = { keys = { map = true } } })
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "saved switch: M taken at login")
local applies = NS.Keys.view.applies
t.ok(applies >= 1 and applies <= 2, "login and entering the world applied (" .. applies .. "), our own UPDATE_BINDINGS ignored")
client.tick(2)
B.binds.M = nil
B.binds.N = "TOGGLEWORLDMAP"
B.binds.BUTTON4 = "TOGGLEWORLDMAP"
client.fire("UPDATE_BINDINGS")
client.tick(0.5)
ov = overrides()
t.eq(ov.N, "CLICK KoboldsCandleKeyButton:map", "the new key N is taken")
t.eq(ov.BUTTON4, "CLICK KoboldsCandleKeyButton:map", "a second key of the same command is taken too")
t.eq(ov.M, nil, "the old key M is given back")
t.eq(NS.Keys.view.applies, applies + 1, "one apply for the change, none for our own events")
client.tick(2)
client.fire("UPDATE_BINDINGS") client.fire("UPDATE_BINDINGS")
client.tick(0.5)
t.eq(NS.Keys.view.applies, applies + 1, "two events with nothing changed: no apply")
B.binds.BUTTON4 = nil
client.fire("UPDATE_BINDINGS") client.fire("UPDATE_BINDINGS")
client.tick(0.5)
t.eq(NS.Keys.view.applies, applies + 2, "two events close together with a change: one apply")
t.eq(overrides().BUTTON4, nil, "the key the player unbound is given back")
B.binds.BUTTON4 = "TOGGLEWORLDMAP"
client.fire("UPDATE_BINDINGS")
client.tick(0.5)
local st6 = status()
t.ok(st6:find("TOGGLEWORLDMAP): BUTTON4, N", 1, true) ~= nil, "status lists both keys")
-- with the switches off, a binding change reads nothing at all (review LK12 mutation: no early return)
boot()
local gk = B.calls.GetBindingKey or 0
B.binds.N = "TOGGLEWORLDMAP"
client.fire("UPDATE_BINDINGS")
client.tick(1)
t.eq(B.calls.GetBindingKey or 0, gk, "switches off: UPDATE_BINDINGS reads no binding")
t.eq(B.calls.ClearOverrideBindings, nil, "switches off: UPDATE_BINDINGS clears nothing")
clean("bindings changed")

-- 7. Battleground and arena: the keys are given back on arrival and taken again on leaving
boot({ settings = { keys = { map = true, quest = true } } })
t.eq(select(2, overrides()), 4, "both keys and both Shift keys set")
local a7, c7 = NS.Keys.view.applies, B.calls.ClearOverrideBindings or 0
client.fire("ZONE_CHANGED_NEW_AREA") client.fire("ZONE_CHANGED_NEW_AREA")
t.eq(NS.Keys.view.applies, a7, "a zone change outside battlegrounds: no apply (review LK12 mutation)")
t.eq(B.calls.ClearOverrideBindings or 0, c7, "a zone change outside battlegrounds: nothing cleared")
S.inst = "pvp"
client.fire("PLAYER_ENTERING_WORLD", false, false)
t.eq(select(2, overrides()), 0, "in a battleground: every override cleared")
t.eq(press("M"), "TOGGLEWORLDMAP", "in a battleground M opens the game's map")
t.ok(status():find("place: pvp, keys given back to the game", 1, true) ~= nil, "status says the keys were given back")
t.ok(status():find("why: in a battleground", 1, true) ~= nil, "status says why")
S.inst = nil
client.fire("PLAYER_ENTERING_WORLD", false, false)
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "left the battleground: M is Candle's again")
S.inst = "arena"
client.fire("ZONE_CHANGED_NEW_AREA")
t.eq(select(2, overrides()), 0, "an arena (zone change): cleared")
client.fire("ZONE_CHANGED_NEW_AREA")
t.eq(select(2, overrides()), 0, "still in the arena: stays cleared")
S.inst = nil
client.fire("ZONE_CHANGED_NEW_AREA")
t.eq(select(2, overrides()), 4, "out of the arena: set again")
clean("battleground")

-- 8. Shift + key: free, already in use, a key with a modifier, a key that already has Shift
boot({ binds = { M = "TOGGLEWORLDMAP", ["SHIFT-M"] = "TOGGLESOUND", ["CTRL-L"] = "TOGGLEQUESTLOG", ["SHIFT-J"] = "TOGGLEQUESTLOG" } })
slash("keys both")
ov = overrides()
t.eq(ov.M, "CLICK KoboldsCandleKeyButton:map", "M taken")
t.eq(ov["SHIFT-M"], nil, "Shift-M is not taken: it already has an action")
t.eq(press("SHIFT-M"), "TOGGLESOUND", "Shift-M still does what the player bound")
t.eq(ov["CTRL-M"], "TOGGLEWORLDMAP", "Ctrl-M, the next modifier, is the way back to the game's map")
t.eq(ov["CTRL-SHIFT-J"], "TOGGLEQUESTLOG", "a key with Shift: Ctrl + Shift + key is its way back")
t.eq(ov["CTRL-L"], "CLICK KoboldsCandleKeyButton:quest", "Ctrl-L taken")
t.eq(ov["CTRL-SHIFT-L"], "TOGGLEQUESTLOG", "Shift is added in the game's order: CTRL-SHIFT-L")
t.eq(ov["SHIFT-J"], "CLICK KoboldsCandleKeyButton:quest", "Shift-J taken")
local st8 = status()
t.ok(st8:find("M + a modifier, for the game's map: taken: CTRL-M opens the game's map (tried first: SHIFT-M already does TOGGLESOUND)", 1, true) ~= nil, "status: Shift-M not taken, and why; Ctrl-M taken")
t.ok(st8:find("SHIFT-J + a modifier, for the game's quest log: taken: CTRL-SHIFT-J opens the game's quest log (tried first: Shift: the key already has Shift)", 1, true) ~= nil, "status: a Shift key gets no second Shift, Ctrl is added instead")
t.ok(st8:find("CTRL-L + a modifier, for the game's quest log: taken: CTRL-SHIFT-L", 1, true) ~= nil, "status: Ctrl-Shift-L taken")
t.eq(NS.Keys.shifted("ALT-CTRL-K"), "ALT-CTRL-SHIFT-K", "shifted keeps ALT-CTRL-SHIFT order")
t.eq(NS.Keys.shifted("-"), "SHIFT--", "shifted: the minus key")
clean("shift")
-- no key bound at all
boot({ binds = {} })
local said8 = slash("keys both")
t.eq(select(2, overrides()), 0, "no key bound: nothing set")
t.ok(said8:find("no key is bound to TOGGLEQUESTLOG or TOGGLEWORLDMAP", 1, true) ~= nil, "the command says no key is bound")
t.ok(status():find("no key bound", 1, true) ~= nil, "status says no key bound")

-- 9. Each needed call missing in turn: the switch stays off and the status says why
for _, name in ipairs({ "GetBindingKey", "SetOverrideBindingClick", "ClearOverrideBindings" }) do
  boot({ without = { name } })
  local s9 = slash("keys both")
  q, m = NS.Keys.settings()
  t.ok(q == false and m == false, name .. " missing: both switches stay off")
  t.ok(s9:find("stays the game's: this client has no " .. name, 1, true) ~= nil, name .. " missing: the command says why")
  t.eq(select(2, overrides()), 0, name .. " missing: nothing set")
  t.eq(press("M"), "TOGGLEWORLDMAP", name .. " missing: M is the game's")
  t.ok(status():find(name .. " MISSING", 1, true) ~= nil, name .. " missing: the status names it")
  clean(name .. " missing")
end
-- CreateFrame gone after load (the button is made only when first needed)
boot()
_G.CreateFrame = nil
slash("keys quest")
t.ok(NS.Keys.settings() == false, "CreateFrame missing: the switch stays off")
_G.CreateFrame = function(...) return client.frame(...) end
-- a switch saved on, then a needed call missing at the next login: nothing set, the status says why
boot({ settings = { keys = { quest = true } }, without = { "SetOverrideBindingClick" } })
t.eq(select(2, overrides()), 0, "saved on, call missing: nothing set")
t.ok(status():find("why: this client has no SetOverrideBindingClick", 1, true) ~= nil, "status: why nothing is set")
-- the set call refused (raises out of combat)
boot({ failClick = true })
slash("keys map")
t.eq(select(2, overrides()), 0, "refused: nothing set")
local s9b = status()
t.ok(s9b:find("not Candle's: SetOverrideBindingClick failed", 1, true) ~= nil, "status: M is not Candle's, the call failed")
t.ok(s9b:find("a binding call was refused", 1, true) ~= nil, "status: says a call was refused")
t.ok(s9b:find("why: no override could be set", 1, true) ~= nil, "status: why")
-- the optional calls missing: the keys still work, the missing part says why
boot({ without = { "SetOverrideBinding" } })
slash("keys map")
ov = overrides()
t.eq(ov.M, "CLICK KoboldsCandleKeyButton:map", "no SetOverrideBinding: M still taken")
t.eq(ov["SHIFT-M"], nil, "no SetOverrideBinding: Shift-M not taken")
t.ok(status():find("M + a modifier, for the game's map: not taken: this client has no SetOverrideBinding", 1, true) ~= nil, "status says why Shift was not taken")
boot({ without = { "GetBindingAction" } })
slash("keys map")
ov = overrides()
t.eq(ov.M, "CLICK KoboldsCandleKeyButton:map", "no GetBindingAction: M still taken")
t.eq(ov["SHIFT-M"], nil, "no GetBindingAction: Shift-M not taken (cannot tell it is free)")
local s9c = status()
t.ok(s9c:find("this client has no GetBindingAction", 1, true) and s9c:find("GetBindingAction MISSING", 1, true), "status says so")
boot({ without = { "IsInInstance" } })
slash("keys map")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "no IsInInstance: M taken")
S.inst = "pvp"
client.fire("PLAYER_ENTERING_WORLD", false, false)
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "no IsInInstance: no step aside (the place is not known)")
t.ok(status():find("place: not known (no IsInInstance)", 1, true) ~= nil, "status: place not known")
boot({ without = { "InCombatLockdown" } })
client.fire("PLAYER_REGEN_DISABLED")
S.combat = true
slash("keys map")
t.eq(select(2, overrides()), 0, "no InCombatLockdown: combat known from the events, held")
t.ok(status():find("combat events (InCombatLockdown is missing)", 1, true) ~= nil, "status says where combat comes from")
S.combat = false
client.fire("PLAYER_REGEN_ENABLED")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "no InCombatLockdown: set when combat ends")
clean("optional calls missing")

-- 10. Settings through the typed readers: junk is healed, the default is off
boot({ settings = { keys = { quest = "yes", map = 3 } } })
q, m = NS.Keys.settings()
t.ok(q == false and m == false, "junk saved values read as off")
t.eq(_G.KoboldsCandleDB.settings.keys.quest, nil, "junk removed (quest)")
t.eq(_G.KoboldsCandleDB.settings.keys.map, nil, "junk removed (map)")
t.eq(select(2, overrides()), 0, "junk: nothing set")
boot({ settings = { keys = "junk" } })
t.ok(type(_G.KoboldsCandleDB.settings.keys) == "table", "a non-table keys setting is replaced")

-- 11. The usage, the help, and what Keys.lua never names
boot()
t.ok(slash("keys"):find("/candle keys quest | map", 1, true) ~= nil, "/candle keys alone gives the usage")
t.ok(slash("keys nonsense"):find("/candle keys quest | map", 1, true) ~= nil, "a wrong word gives the usage")
t.ok(slash("help"):find("/candle keys", 1, true) ~= nil, "the help lists /candle keys")
local h = assert(io.open(dir .. "/Keys.lua", "rb"))
local src = h:read("*a")
h:close()
for _, name in ipairs({ "ToggleWorldMap", "ToggleQuestLog", "WorldMapFrame", "QuestMapFrame", "QuestLogFrame",
  "SetBinding", "SaveBindings", "hooksecurefunc", "SetBindingClick" }) do
  t.ok(not src:find("%f[%w_]" .. name .. "%f[^%w_]"), "Keys.lua never names " .. name)
end
t.ok(not src:find("goto", 1, true) and not src:find("bit%."), "Keys.lua uses no goto and no bit library")

-- 12. LK1: a taken key is never dead. A press that does not end as meant gives the keys back by itself.
local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- (a) the window cannot open (Window.toggle answers false, as after a failed build)
boot()
local on12 = plain(slash("keys map"))
t.ok(on12:find("press M once to confirm", 1, true) ~= nil, "switch-on line: press the key once to confirm")
t.ok(on12:find("SHIFT-M opens the game's map", 1, true) ~= nil, "switch-on line: Shift + key is the way to the game's map")
t.ok(on12:find("/candle keys off gives the keys back", 1, true) ~= nil, "switch-on line: and /candle keys off")
t.ok(status():find("Not confirmed yet: press it once", 1, true) ~= nil, "status: the map key is not confirmed yet")
NS.Window.toggle = function() return false end
NS.Window.openHere = function() return false end   -- the keys open through openHere, which no longer goes through toggle
client.chat = {}
t.eq(press("M"), "candle", "M still clicks Candle's button")
local gave = plain(table.concat(client.chat, "\n"))
t.ok(not shown(), "the window did not open")
t.eq(select(2, overrides()), 0, "a press that opened nothing: every override given back at once")
t.ok(select(2, NS.Keys.settings()) == false, "and the map switch is off")
t.ok(gave:find("Candle gave the map key back to the game: a press did not open Candle's window", 1, true) ~= nil,
  "chat says why (" .. gave .. ")")
t.ok(gave:find("To try again: /candle keys map", 1, true) ~= nil, "chat says how to switch it on again")
local _, nGave = gave:gsub("Candle gave", "")
t.eq(nGave, 1, "said once")
t.eq(press("M"), "TOGGLEWORLDMAP", "the next press of M is the game's map")
client.chat = {} press("M")
t.eq(#client.chat, 0, "nothing said again")
local s12 = status()
t.ok(s12:find("Candle gave the keys back by itself: a press did not open", 1, true) ~= nil, "status says Candle gave the keys back")
t.ok(s12:find("presses that did nothing 1", 1, true) ~= nil, "status counts the press that did nothing")
t.ok(s12:find("Confirmed: a press reached Candle", 1, true) == nil, "status: no confirmation line once the switch is off")
-- (b) opening raised
boot({ settings = { keys = { map = true, quest = true } } })
NS.Window.openHere = function() error("boom") end
NS.Window.toggle = function() error("boom") end
client.chat = {}
press("L")
gave = plain(table.concat(client.chat, "\n"))
t.eq(select(2, overrides()), 0, "opening raised: both keys given back")
t.ok(gave:find("map key and quest log key back", 1, true) and gave:find("/candle keys both", 1, true), "chat names both keys and /candle keys both")
-- (b2) Keys.open itself raised (its own defect): given back too
boot({ settings = { keys = { map = true } } })
NS.Keys.open = function() error("boom") end
client.chat = {}
press("M")
t.eq(select(2, overrides()), 0, "Keys.open raised: keys given back")
t.ok(plain(table.concat(client.chat, "\n")):find("opening Candle's window failed:", 1, true) ~= nil, "chat says opening failed")
-- (c) closing left the window shown
boot({ settings = { keys = { map = true } } })
press("M")
t.ok(shown(), "M opens")
NS.toggleWindow = function() end
press("M")
t.eq(select(2, overrides()), 0, "a press that did not close: keys given back")
t.ok(plain(status()):find("a press did not close Candle's window", 1, true) ~= nil, "status says it did not close")
-- (d) in combat: given back when combat ends, the switch off at once
boot({ settings = { keys = { map = true } } })
S.combat = true client.fire("PLAYER_REGEN_DISABLED")
NS.Window.toggle = function() return false end
NS.Window.openHere = function() return false end   -- the keys open through openHere, which no longer goes through toggle
client.chat = {}
press("M")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "in combat: the override cannot be cleared yet")
t.ok(select(2, NS.Keys.settings()) == false, "in combat: the switch is off at once")
t.ok(plain(table.concat(client.chat, "\n")):find("they come back when combat ends", 1, true) ~= nil, "chat says when")
press("M") press("M")
local _, nGaveC = table.concat(client.chat, "\n"):gsub("Candle gave", "")
t.eq(nGaveC, 1, "in combat the key still clicks Candle's button until combat ends: said once all the same")
S.combat = false client.fire("PLAYER_REGEN_ENABLED")
t.eq(select(2, overrides()), 0, "combat over: given back")
-- (e) confirmation: the first click that arrives marks the key; a switch on again asks again
boot()
slash("keys both")
press("L")
local s12e = status()
t.ok(s12e:find("TOGGLEQUESTLOG): L. Confirmed", 1, true) ~= nil, "status: the quest key is confirmed after a press")
t.ok(s12e:find("TOGGLEWORLDMAP): M. Not confirmed yet", 1, true) ~= nil, "status: the map key not yet")
slash("keys quest off") slash("keys quest on")
t.ok(status():find("TOGGLEQUESTLOG): L. Not confirmed yet", 1, true) ~= nil, "switched on again: not confirmed again")
-- (f) Shift + key not free: the switch-on line says it could not be taken
boot({ binds = { M = "TOGGLEWORLDMAP", ["SHIFT-M"] = "TOGGLESOUND" } })
t.ok(plain(slash("keys map")):find("CTRL-M opens the game's map (SHIFT-M already does TOGGLESOUND)", 1, true) ~= nil,
  "switch-on line: Shift + M could not be taken, and why; Ctrl + M is the way back")

-- 13. LK2: one toggle per press, however long it is held and whichever clicks the client sends
boot({ settings = { keys = { map = true } } })
press("M", 1)
t.ok(shown(), "held 1 s: the window stays open on release")
press("M", 5)
t.ok(not shown(), "held 5 s: closed once")
local btn13 = _G.KoboldsCandleKeyButton
btn13.scripts.OnClick(btn13, "map", true)
btn13.scripts.OnClick(btn13, "map", true)
btn13.scripts.OnClick(btn13, "map", true)
btn13.scripts.OnClick(btn13, "map", false)
t.ok(shown(), "downs repeated while held, then up: one open")
t.eq(NS.Keys.view.presses.map.repeats, 2, "the repeats are counted")
press("M")
-- a client that sends only down clicks: every down is a press
boot({ settings = { keys = { map = true } } })
B.clicks = "down"
press("M", 2) t.ok(shown(), "down only: opens")
press("M", 2) t.ok(not shown(), "down only: closes")
press("M") t.ok(shown(), "down only: opens again")
-- a client that sends only up clicks: every up is a press
boot({ settings = { keys = { map = true } } })
B.clicks = "up"
press("M", 2) t.ok(shown(), "up only: opens")
press("M", 0.1) t.ok(not shown(), "up only: closes")
press("M") t.ok(shown(), "up only: opens again")

-- 14. LK3: a binding change right after an apply is looked at, never dropped
-- (a) the keys arrive 0.5 s after login
boot({ settings = { keys = { map = true } }, binds = {} })
t.eq(select(2, overrides()), 0, "login without keys: nothing set")
client.tick(0.5)
B.binds.M = "TOGGLEWORLDMAP"
client.fire("UPDATE_BINDINGS")
client.tick(1)
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "keys arriving just after login are taken")
-- (b) two changes 0.5 s apart
boot({ settings = { keys = { map = true, quest = true } } })
client.tick(3)
B.binds.M = nil B.binds.N = "TOGGLEWORLDMAP"
client.fire("UPDATE_BINDINGS")
client.tick(0.5)
B.binds.L = nil B.binds.K = "TOGGLEQUESTLOG"
client.fire("UPDATE_BINDINGS")
client.tick(1)
ov = overrides()
t.eq(ov.N, "CLICK KoboldsCandleKeyButton:map", "two quick changes: N is Candle's")
t.eq(ov.K, "CLICK KoboldsCandleKeyButton:quest", "two quick changes: K is Candle's")
t.ok(ov.L == nil and ov.M == nil, "two quick changes: L and M given back")
t.eq(press("L"), nil, "L (unbound by the player) does nothing")
-- (c) the player binds Shift + M 0.5 s after switching on
boot()
client.tick(3)
slash("keys map")
t.eq(overrides()["SHIFT-M"], "TOGGLEWORLDMAP", "Shift-M taken at switch on")
client.tick(0.5)
B.binds["SHIFT-M"] = "TOGGLESOUND"
client.fire("UPDATE_BINDINGS")
client.tick(1)
t.eq(overrides()["SHIFT-M"], nil, "the player's new Shift-M binding wins: ours dropped")
t.eq(press("SHIFT-M"), "TOGGLESOUND", "Shift-M does what the player bound")
-- (d) without timers (no C_Timer) the look runs at once and still sees the change
boot({ settings = { keys = { map = true } } })
local ct = _G.C_Timer
_G.C_Timer = nil
B.binds.M = nil B.binds.N = "TOGGLEWORLDMAP"
client.fire("UPDATE_BINDINGS")
_G.C_Timer = ct
t.eq(overrides().N, "CLICK KoboldsCandleKeyButton:map", "no timers: the change is applied at once")

-- 15. LK6: no endless exchange with another addon
-- (a) an addon that sets an override of its own on another key 1.5 s after every UPDATE_BINDINGS: nothing to do
boot({ settings = { keys = { map = true } } })
client.tick(3)
local other15 = {}
local a15 = NS.Keys.view.applies
local pend = false
NS.on("UPDATE_BINDINGS", function()
  if pend then return end
  pend = true
  C_Timer.After(1.5, function() pend = false SetOverrideBinding(other15, false, "F9", "OTHERCOMMAND") end)
end)
client.fire("UPDATE_BINDINGS")
client.tick(30)
t.eq(NS.Keys.view.applies, a15, "an addon's overrides on other keys: no apply in 30 s")
-- (b) an addon that changes the player's Shift-M every time the bindings change: Candle stops after LOOP_MAX
boot({ settings = { keys = { map = true } } })
client.tick(3)
local a15b = NS.Keys.view.applies
pend = false
NS.on("UPDATE_BINDINGS", function()
  if pend then return end
  pend = true
  C_Timer.After(1.5, function()
    pend = false
    if B.binds["SHIFT-M"] == nil then B.binds["SHIFT-M"] = "TOGGLESOUND" else B.binds["SHIFT-M"] = nil end
    client.fire("UPDATE_BINDINGS")
  end)
end)
client.chat = {}
client.fire("UPDATE_BINDINGS")
client.tick(60)
local d15 = NS.Keys.view.applies - a15b
t.ok(d15 >= 1 and d15 <= NS.Keys.LOOP_MAX, "a changing exchange: at most " .. NS.Keys.LOOP_MAX .. " applies, then stop (" .. d15 .. ")")
local _, nStop = table.concat(client.chat, "\n"):gsub("Candle stopped answering", "")
t.eq(nStop, 1, "said once in chat")
t.ok(status():find("stopped answering binding changes", 1, true) ~= nil, "status says Candle stopped")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "the keys are left as they are")
-- switching on again starts over
slash("keys map on")
t.ok(status():find("stopped answering", 1, true) == nil, "a switch command starts over")
-- in combat, binding changes are left to the apply at the end of combat: they never count towards the stop
boot({ settings = { keys = { map = true } } })
client.tick(3)
S.combat = true client.fire("PLAYER_REGEN_DISABLED")
for i = 1, NS.Keys.LOOP_MAX + 3 do
  B.binds["SHIFT-M"] = "COMMAND" .. i
  client.fire("UPDATE_BINDINGS")
  client.tick(1)
end
t.ok(NS.Keys.view.loopStop == false, "binding changes in combat do not stop Candle answering")
S.combat = false client.fire("PLAYER_REGEN_ENABLED")
B.binds["SHIFT-M"] = "TOGGLESOUND" client.fire("UPDATE_BINDINGS") client.tick(1)
t.eq(overrides()["SHIFT-M"], nil, "after combat a change is still taken")

-- 16. LK7: the status reads what each key does now
boot({ settings = { keys = { map = true } } })
local btn16 = _G.KoboldsCandleKeyButton
B.over[btn16].M = nil
B.over[{}] = { M = "CLICK OtherAddonButton:LeftButton" }
local s16 = status()
t.ok(s16:find("M: was Candle's when set (read back: CLICK KoboldsCandleKeyButton:map), now does: CLICK OtherAddonButton:LeftButton", 1, true) ~= nil,
  "status: M was Candle's, another addon has it now")
t.ok(s16:find("M + a modifier, for the game's map: taken", 1, true) ~= nil, "status: Shift + M still listed")

-- 17. LK8: the status in combat and a failed clear
-- (a) a held apply does not empty what the status says of the keys still set
boot({ settings = { keys = { map = true } } })
client.tick(3)
S.combat = true client.fire("PLAYER_REGEN_DISABLED")
slash("keys quest on")
local s17 = status()
t.ok(s17:find("M + a modifier, for the game's map: taken: SHIFT-M opens the game's map", 1, true) ~= nil, "in combat: Shift + M still said as taken")
t.ok(s17:find("not looked at", 1, true) == nil, "in combat: no 'not looked at' for keys still set")
t.ok(s17:find("waiting for combat to end: Candle takes the quest log key and map key", 1, true) ~= nil, "in combat: says what waits")
S.combat = false client.fire("PLAYER_REGEN_ENABLED")
t.eq(overrides().L, "CLICK KoboldsCandleKeyButton:quest", "combat over: L taken")
-- (b) ClearOverrideBindings fails on /candle keys off: said, and tried once more
boot({ settings = { keys = { map = true } } })
local realClear = _G.ClearOverrideBindings
_G.ClearOverrideBindings = function() error("refused") end
local off17 = plain(slash("keys off"))
t.ok(off17:find("could not be given back: ClearOverrideBindings failed", 1, true) ~= nil, "off with a failed clear says so (" .. off17 .. ")")
t.ok(plain(status()):find("the keys could not be given back", 1, true) ~= nil, "status says the keys are still set")
_G.ClearOverrideBindings = realClear
client.tick(3)
t.eq(select(2, overrides()), 0, "tried again by itself: cleared")
-- the retry is tried once, not for ever
boot({ settings = { keys = { map = true } } })
_G.ClearOverrideBindings = function() B.calls.failedClear = (B.calls.failedClear or 0) + 1 error("refused") end
slash("keys off")
client.tick(30)
t.eq(B.calls.failedClear, 3, "a failing clear: the two of the off command, then one retry, then no more")

-- 18. WAYBACK (wave B, 2026-11-20): the way back to the game's window when Shift + key is taken.
--     In game Shift + M was the game's TOGGLEBATTLEFIELDMINIMAP (PLAN.md 7), so the map key had no way back.
local OWNER = { M = "TOGGLEWORLDMAP", L = "TOGGLEQUESTLOG", ["SHIFT-M"] = "TOGGLEBATTLEFIELDMINIMAP" }
local function binds(extra)
  local b = {}
  for k, v in pairs(OWNER) do b[k] = v end
  for k, v in pairs(extra or {}) do b[k] = v end
  return b
end
-- (a) the owner's bindings: Shift + M taken by the game, Ctrl + M is the way back; Shift + L as before
boot({ binds = binds() })
local on18 = plain(slash("keys both"))
ov = overrides()
t.eq(ov["SHIFT-M"], nil, "owner's case: Shift-M is left to the game's battlefield minimap")
t.eq(ov["CTRL-M"], "TOGGLEWORLDMAP", "owner's case: Ctrl-M is set to the game's own map command")
t.eq(ov["SHIFT-L"], "TOGGLEQUESTLOG", "owner's case: Shift-L as before")
t.eq(select(2, overrides()), 4, "owner's case: M, L, Ctrl-M, Shift-L")
t.ok(on18:find("CTRL-M opens the game's map (SHIFT-M already does TOGGLEBATTLEFIELDMINIMAP)", 1, true) ~= nil,
  "the switch-on line names Ctrl-M and why Shift-M was passed over (" .. on18 .. ")")
t.ok(on18:find("SHIFT-L opens the game's quest log", 1, true) ~= nil, "the switch-on line names Shift-L")
t.eq(press("CTRL-M"), "TOGGLEWORLDMAP", "Ctrl-M opens the game's map")
t.eq(press("SHIFT-M"), "TOGGLEBATTLEFIELDMINIMAP", "Shift-M still does the game's battlefield minimap")
t.ok(not shown(), "neither opens Candle's window")
local s18 = plain(status())
t.ok(s18:find("the game's map opens with: CTRL-M.", 1, true) ~= nil, "status names the combination for the map")
t.ok(s18:find("the game's quest log opens with: SHIFT-L.", 1, true) ~= nil, "status names the combination for the quest log")
t.ok(s18:find("CTRL-M -> TOGGLEWORLDMAP (reads back: TOGGLEWORLDMAP)", 1, true) ~= nil, "status reads the combination back")
t.eq(NS.Keys.wayBack("map"), "CTRL-M", "wayBack(map) = CTRL-M")
t.eq(NS.Keys.wayBack("quest"), "SHIFT-L", "wayBack(quest) = SHIFT-L")
t.eq(B.binds["CTRL-M"], nil, "the player's saved bindings are untouched (no CTRL-M saved)")
clean("wayback owner")
-- (b) the order: Shift, Ctrl, Alt, Ctrl + Shift, Alt + Shift; the first free one is taken
local order = { { {}, "CTRL-M" }, { { ["CTRL-M"] = "TOGGLEMUSIC" }, "ALT-M" },
  { { ["CTRL-M"] = "A", ["ALT-M"] = "B" }, "CTRL-SHIFT-M" },
  { { ["CTRL-M"] = "A", ["ALT-M"] = "B", ["CTRL-SHIFT-M"] = "C" }, "ALT-SHIFT-M" } }
for _, o in ipairs(order) do
  boot({ binds = binds(o[1]) })
  slash("keys map")
  ov = overrides()
  t.eq(ov[o[2]], "TOGGLEWORLDMAP", "order: " .. o[2] .. " is taken when the ones before it are in use")
  t.eq(select(2, overrides()), 2, "order: only M and " .. o[2])
  t.eq(NS.Keys.wayBack("map"), o[2], "order: wayBack names " .. o[2])
end
-- (c) every combination in use: none taken, said in chat and status, the micro button named
boot({ binds = binds({ ["CTRL-M"] = "A", ["ALT-M"] = "B", ["CTRL-SHIFT-M"] = "C", ["ALT-SHIFT-M"] = "D" }) })
local none18 = plain(slash("keys map"))
t.eq(select(2, overrides()), 1, "all in use: only M is set")
t.ok(none18:find("no key + modifier opens the game's map (no combination was free (SHIFT-M already does TOGGLEBATTLEFIELDMINIMAP; CTRL-M already does A; ALT-M already does B; CTRL-SHIFT-M already does C; ALT-SHIFT-M already does D)): use the game's micro button", 1, true) ~= nil,
  "the switch-on line says none was free, each one's action, and the micro button (" .. none18 .. ")")
local s18c = plain(status())
t.ok(s18c:find("the game's map opens with: no key (no key combination with the map key was free): the game's micro button.", 1, true) ~= nil,
  "status says no key opens the game's map")
local wb, wbWhy = NS.Keys.wayBack("map")
t.ok(wb == nil and wbWhy:find("was free", 1, true), "wayBack: nil and why")
-- (d) given back wherever the keys are: off, battleground, combat
boot({ binds = binds(), settings = { keys = { map = true } } })
t.eq(overrides()["CTRL-M"], "TOGGLEWORLDMAP", "login: Ctrl-M set")
slash("keys off")
t.eq(select(2, overrides()), 0, "off: Ctrl-M cleared with the rest")
t.eq(NS.Keys.wayBack("map"), "M", "off: the game's map opens with M itself")
t.eq(press("CTRL-M"), nil, "off: Ctrl-M does nothing (never saved)")
slash("keys map")
S.inst = "pvp" client.fire("PLAYER_ENTERING_WORLD", false, false)
t.eq(select(2, overrides()), 0, "battleground: Ctrl-M cleared with the rest")
t.eq(NS.Keys.wayBack("map"), "M", "battleground: M is the game's map")
S.inst = nil client.fire("PLAYER_ENTERING_WORLD", false, false)
t.eq(overrides()["CTRL-M"], "TOGGLEWORLDMAP", "left the battleground: Ctrl-M set again")
S.combat = true client.fire("PLAYER_REGEN_DISABLED")
slash("keys off")
t.eq(overrides()["CTRL-M"], "TOGGLEWORLDMAP", "off in combat: Ctrl-M stays until combat ends")
t.eq(NS.Keys.wayBack("map"), "CTRL-M", "in combat, held: the way back is still Ctrl-M")
S.combat = false client.fire("PLAYER_REGEN_ENABLED")
t.eq(select(2, overrides()), 0, "combat over: Ctrl-M cleared")
-- a press that does nothing gives Ctrl-M back too
boot({ binds = binds(), settings = { keys = { map = true } } })
NS.Window.openHere = function() return false end
NS.Window.toggle = function() return false end
press("M")
t.eq(select(2, overrides()), 0, "given back by itself: Ctrl-M cleared too")
clean("wayback given back")
-- (e) the player binds Ctrl + M while ours is set: ours moves to Alt + M
boot({ binds = binds(), settings = { keys = { map = true } } })
client.tick(3)
B.binds["CTRL-M"] = "TOGGLEMUSIC"
client.fire("UPDATE_BINDINGS")
client.tick(1)
ov = overrides()
t.eq(ov["CTRL-M"], nil, "the player's new Ctrl-M wins: ours dropped")
t.eq(ov["ALT-M"], "TOGGLEWORLDMAP", "and the way back moved to Alt-M")
t.eq(press("CTRL-M"), "TOGGLEMUSIC", "Ctrl-M does what the player bound")
-- (f) a combination that is Candle's own key for the other command is passed over
boot({ binds = { M = "TOGGLEWORLDMAP", ["CTRL-M"] = "TOGGLEQUESTLOG", ["SHIFT-M"] = "TOGGLEBATTLEFIELDMINIMAP" } })
slash("keys both")
ov = overrides()
t.eq(ov["CTRL-M"], "CLICK KoboldsCandleKeyButton:quest", "Ctrl-M is the player's quest log key, Candle's")
t.eq(ov["ALT-M"], "TOGGLEWORLDMAP", "the map's way back skips it: Alt-M")
t.ok(plain(status()):find("CTRL-M is already Candle's", 1, true) ~= nil, "status says Ctrl-M was Candle's already")
t.eq(ov["CTRL-SHIFT-M"], "TOGGLEQUESTLOG", "the quest key Ctrl-M gets Ctrl + Shift + M")

-- 19. "Presses seen 0": what reached the button since the keys were set, the last press, kept across /reload
boot({ binds = binds() })
slash("keys map")
client.tick(65)
local s19 = plain(status())
t.ok(s19:find("keys last set 65 s ago (switch): no press has reached Candle's button since then", 1, true) ~= nil,
  "status: no press since the keys were set, and how long ago (" .. s19 .. ")")
t.ok(s19:find("last press seen: none this session.", 1, true) ~= nil, "status: no press ever")
press("M")
client.tick(5)
s19 = plain(status())
t.ok(s19:find("2 clicks reached Candle's button since then", 1, true) ~= nil, "status: one press = a down and an up click")
t.ok(s19:find("last press seen: map key (button name map, down) 5 s ago: opened Candle's window.", 1, true) ~= nil,
  "status: the last press, its time and what it did")
t.ok(_G.KoboldsCandleDB.collect.survey == nil, "nothing saved under collect.survey (M1-055)")
-- a /reload: the counts of the session are gone, and so is the last press (it is no longer saved, M1-055)
local db19 = _G.KoboldsCandleDB
client.tick(120)
boot({ binds = binds(), db = db19 })
s19 = plain(status())
t.ok(s19:find("Presses seen: quest 0 down / 0 up, map 0 down / 0 up", 1, true) ~= nil, "after a reload the session counts start at 0")
t.ok(s19:find("no press has reached Candle's button since then", 1, true) ~= nil, "after a reload: none since the login apply")
t.ok(s19:find("last press seen: none this session.", 1, true) ~= nil, "after a reload no last press is said")
-- a press that arrived but did not change the window is told apart from no press at all
NS.Window.openHere = function() return false end
NS.Window.toggle = function() return false end
press("M")
s19 = plain(status())
t.ok(s19:find("last press seen: map key (button name map, down) 0 s ago: arrived, but Candle's window did not open.", 1, true) ~= nil,
  "status: a press arrived but the window did not open")
-- (b) the bug found: a click with another mouse button name used to do nothing and give nothing back (a dead key)
boot({ binds = binds(), settings = { keys = { map = true } } })
local btn19 = _G.KoboldsCandleKeyButton
btn19.scripts.OnClick(btn19, "LeftButton", true)
t.ok(shown(), "a click named LeftButton (not map) still opens the window: it can only be the map key")
btn19.scripts.OnClick(btn19, "LeftButton", false)
t.ok(shown(), "its up does nothing")
t.ok(NS.Keys.view.confirmed.map == true, "and it confirms the map key")
s19 = plain(status())
t.ok(s19:find("clicks with another button name than quest / map: 2 (last: LeftButton)", 1, true) ~= nil, "status counts them, with the name")
NS.Window.openHere = function() return false end
NS.Window.toggle = function() return false end
NS.toggleWindow = function() end
btn19.scripts.OnClick(btn19, "LeftButton", true)
t.eq(select(2, overrides()), 0, "an odd-named press that did nothing gives the keys back (it was a dead key before)")
-- with nothing of Candle's set, an odd click does nothing
boot()
local nb = NS.Keys.press("LeftButton", true)
t.ok(nb == nil and not shown(), "an odd click with no key of Candle's set: nothing done")
-- an old saved record is dropped at load (M1-055's clean-up)
boot({ db = { collect = { survey = { keys = { since = "x", setAt = -3, last = "junk" } } } } })
local okJ = pcall(status)
t.ok(okJ, "an old collect.survey.keys: the status still prints")
t.eq(_G.KoboldsCandleDB.collect.survey, nil, "and the old record is gone")

-- 20. The review of wave B (notes/review-wave-b.md): K1, K4, K6, K7
-- (K1) /candle reset gives the keys back at once (Core's NS.onReset hook), and waits for the end of combat
boot({ settings = { keys = { map = true, quest = true } } })
t.ok(select(2, overrides()) > 0, "K1: keys set before the reset")
slash("reset")
t.eq(select(2, overrides()), 0, "K1: /candle reset gives every key back at once")
t.eq(press("M"), "TOGGLEWORLDMAP", "K1: after the reset M is the game's map")
t.ok(plain(status()):find("quest log key -> Candle off, map key -> Candle off", 1, true) ~= nil, "K1: the status says off and it is")
boot({ settings = { keys = { map = true } } })
S.combat = true client.fire("PLAYER_REGEN_DISABLED")
slash("reset")
t.eq(overrides().M, "CLICK KoboldsCandleKeyButton:map", "K1: a reset in combat makes no binding call")
t.ok(plain(status()):find("waiting for combat to end: every key goes back to the game", 1, true) ~= nil, "K1: the status says it waits")
S.combat = false client.fire("PLAYER_REGEN_ENABLED")
t.eq(select(2, overrides()), 0, "K1: combat over: the keys go back")
boot({ settings = { keys = { map = true } } })
slash("reset all yes")
t.eq(select(2, overrides()), 0, "K1: reset all yes gives the keys back too")
-- (K4) another addon's override on Candle's way-back combination is noticed on the look; ours moves on
boot({ binds = binds(), settings = { keys = { map = true } } })
client.tick(3)
t.eq(overrides()["CTRL-M"], "TOGGLEWORLDMAP", "K4: Ctrl-M is the way back at first")
local btn20 = _G.KoboldsCandleKeyButton
local applies20 = NS.Keys.view.applies
B.over[btn20]["CTRL-M"] = nil                     -- the other addon's override wins on Ctrl-M
B.over[{}] = { ["CTRL-M"] = "OTHERADDON_THING" }
client.fire("UPDATE_BINDINGS")
client.tick(1)
ov = overrides()
t.eq(ov["ALT-M"], "TOGGLEWORLDMAP", "K4: the way back moved to Alt-M (the next free combination)")
t.eq(NS.Keys.wayBack("map"), "ALT-M", "K4: wayBack names Alt-M")
t.eq(NS.Keys.view.applies, applies20 + 1, "K4: one re-apply")
client.fire("UPDATE_BINDINGS") client.tick(1) client.fire("UPDATE_BINDINGS") client.tick(1)
t.eq(NS.Keys.view.applies, applies20 + 1, "K4: no loop: later binding events with nothing changed apply nothing")
-- (K6) the reason of the last apply that SET keys is kept apart from the last apply attempted
boot({ settings = { keys = { map = true } } })
local setBy = NS.Keys.view.setReason
t.ok(type(setBy) == "string", "K6: the reason the keys were set is kept (" .. tostring(setBy) .. ")")
client.tick(65)
S.combat = true client.fire("PLAYER_REGEN_DISABLED")
slash("keys quest on")
local s20 = plain(status())
t.ok(s20:find("keys last set 65 s ago (" .. tostring(setBy) .. ")", 1, true) ~= nil,
  "K6: the held apply does not become the reason the keys were set (" .. s20 .. ")")
t.ok(s20:find("last apply: switch (held until combat ends)", 1, true) ~= nil, "K6: the last apply attempted is said with what it did")
t.ok(s20:find("keys last set by: " .. tostring(setBy), 1, true) ~= nil, "K6: and the last apply that set keys")
S.combat = false client.fire("PLAYER_REGEN_ENABLED")
s20 = plain(status())
t.ok(s20:find("keys last set by: combat ended", 1, true) ~= nil, "K6: the apply at the end of combat set them")
-- (K7) a click with an odd button name: which key, from the key held down
-- (a) both keys Candle's, L held: the quest key, confirmed; the map key not
boot({ down = {} })
slash("keys both")
local b7 = _G.KoboldsCandleKeyButton
B.down.L = true
b7.scripts.OnClick(b7, "LeftButton", true)
B.down.L = nil
b7.scripts.OnClick(b7, "LeftButton", false)
t.ok(shown(), "K7: odd click with L held opens the window")
t.ok(NS.Keys.view.confirmed.quest == true and NS.Keys.view.confirmed.map == false, "K7: L held: the quest key confirmed, not the map key")
t.eq(NS.Keys.view.presses.quest.down, 1, "K7: counted as a press of the quest key")
-- (b) both keys Candle's and IsKeyDown missing: the window opens fresh, neither key confirmed
boot()
slash("keys both")
b7 = _G.KoboldsCandleKeyButton
b7.scripts.OnClick(b7, "LeftButton", true)
b7.scripts.OnClick(b7, "LeftButton", false)
t.ok(shown(), "K7: both keys Candle's, the key held unknown: the window opens")
t.ok(NS.Keys.view.confirmed.quest == false and NS.Keys.view.confirmed.map == false, "K7: neither key claimed as confirmed")
t.eq(NS.Keys.view.presses.map.down + NS.Keys.view.presses.quest.down, 0, "K7: not counted as a press of either key")
local s7 = plain(status())
t.ok(s7:find("which key could not be told", 1, true) ~= nil, "K7: the status says which key could not be told (" .. s7 .. ")")
b7.scripts.OnClick(b7, "LeftButton", true)
t.ok(not shown(), "K7: the next such click closes it")
-- (c) a key of Candle's set, but none held down: not a key press, nothing done, said in the status
boot({ down = {}, settings = { keys = { map = true } } })
b7 = _G.KoboldsCandleKeyButton
b7.scripts.OnClick(b7, "LeftButton", true)
b7.scripts.OnClick(b7, "LeftButton", false)
t.ok(not shown(), "K7: an odd click with no key of Candle's down does not open the window")
t.ok(NS.Keys.view.confirmed.map == false, "K7: and confirms nothing")
t.eq(select(2, overrides()), 3 - 1, "K7: and gives nothing back (M and Shift-M still set)")
s7 = plain(status())
t.ok(s7:find("not a key press", 1, true) ~= nil, "K7: the status says such clicks were not taken as a key press (" .. s7 .. ")")
-- (d) only the map key Candle's, M held: the map key, as before
boot({ down = { M = true }, settings = { keys = { map = true } } })
b7 = _G.KoboldsCandleKeyButton
b7.scripts.OnClick(b7, "LeftButton", true)
t.ok(shown() and NS.Keys.view.confirmed.map == true, "K7: M held: the map key, confirmed")

-- KEYS_SHOW=1 prints what /candle keys status says with both keys on and Shift-M in use (to read the wording)
if os.getenv("KEYS_SHOW") then
  boot({ binds = binds() })              -- the owner's bindings (PLAN.md 7): Shift-M is the battlefield minimap
  io.write((slash("keys both"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "\n")
  press("L")
  io.write((status():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "\n")
end

t.done("keys_mock")
