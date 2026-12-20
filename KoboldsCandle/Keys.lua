-- Kobold's Candle: the map key and the quest log key (notes/own-window-plan.md section 6, item KEYS of 4.2).
--
-- On from the first login for a player with nothing saved (M1-245, the owner's ruling M1-081-D1 of 2026-12-15: "Yes,
-- on from the start; the game's map gets its own key"; Keys.ON_BY_DEFAULT), and whenever the player switches it on
-- (/candle keys quest | map | both, or Settings); /candle keys off or a switch off in Settings is saved as false and
-- stays off. Each key the player has on the game's
-- "toggle quest log" and "toggle world map" commands gets an OVERRIDE binding of ours that clicks a plain hidden
-- button of ours, and that button opens or closes Candle's window. The player's own saved bindings are never
-- changed: ClearOverrideBindings(button) gives every key back at once. The same key with a modifier is bound (by
-- an override) to the game's own command, so the game's window stays one key press away: Shift first, then Ctrl,
-- Alt, Ctrl + Shift, Alt + Shift (Keys.WAYS), the first combination that has no action on the player's client
-- (wave B, WAYBACK: in game 2026-11-20 Shift + M was the game's TOGGLEBATTLEFIELDMINIMAP, so the map key had no
-- way back). Keys.wayBack(which) names it. Candle calls nothing of the game's to open or close the game's windows.
--
-- The default (M1-245). A switch with nothing saved is on, on a client that has every needed call (Keys.cannot());
-- a saved true or false always wins; asking writes nothing. On that default path a key is taken only when its way
-- back to the game's own window can be set too (a free key + modifier, as above, never one that does something):
-- otherwise that key stays the game's, so a new player always keeps a key for the game's map and quest log. Once
-- the keys are set that way and the bindings have been quiet for Keys.TELL seconds, one chat line names Candle's
-- keys, the game's keys and /candle keys off, and settings.keys.told = true is saved so it is said once only.
-- A file of an earlier build never saved an off: one switch saved true beside one missing reads the missing one as
-- off, as it was (Keys.saved); the first switch this build writes marks the table (v = Keys.FORM) after writing
-- that reading out, and in a marked table a missing value is the default.
--
-- Every binding call below is from the API documentation, not seen on Forever: GetBindingKey, GetBindingAction,
-- SetOverrideBindingClick, SetOverrideBinding, ClearOverrideBindings, InCombatLockdown, IsInInstance. Each is
-- checked with type() and called through pcall; when a needed one is missing the switch stays off and the reply to
-- /candle keys says why.
--
-- Rules followed: overrides are set and cleared only out of combat (a change asked for in combat is held and made
-- at PLAYER_REGEN_ENABLED); in a battleground or an arena the overrides are cleared and the keys are the game's
-- again until the character leaves; nothing is written on a Blizzard table and no Blizzard script is touched.
--
-- A taken key is never left dead (review LK1): a press that does not end with Candle's window shown or hidden as
-- meant (the window could not be built, opening raised, closing left it shown) gives every key back by itself
-- (held to the end of combat when in combat), switches the setting off and says once in chat why and how to
-- switch it on again. A click that never arrives cannot be seen, so each key switched on waits for "press it once
-- to confirm": the first click that reaches the button marks it confirmed (status: confirmed / not yet).
--
-- A key change (UPDATE_BINDINGS) is never dropped (review LK3): every event schedules one look a moment later
-- that re-applies only when what the bindings read (the keys of both commands and the saved action of each
-- Shift + key) differs from what the last apply read right after setting ours. So our own events and other
-- addons' overrides on other keys cause nothing; an exchange that keeps changing the bindings is stopped after
-- LOOP_MAX applies in LOOP_SPAN seconds and the keys are left with whoever has them (review LK6).
--
--   NS.Keys.settings() -> quest, map       the two switches (settings.keys, typed readers; nothing saved: on, M1-245)
--   NS.Keys.saved() -> quest, map          as saved: true / false, nil when nothing is saved (an earlier build's
--                                          missing off read as false)
--   NS.Keys.byDefault() -> { quest, map }  which switches are on only because nothing is saved
--   NS.Keys.ON_BY_DEFAULT                  true: the shipped default (the test client sets it false, client.SHIPPED_KEYS)
--   NS.Keys.set(which, on)                 which = "quest" | "map"; saves and applies; -> ok, why
--   NS.Keys.apply(reason)                  set or clear the overrides now (or hold them until combat ends)
--   NS.Keys.press(which, down)             what the hidden button's click does (the binding's mouse button name)
--   NS.Keys.open(which)                    opens Candle's window at the character's zone, or closes it
--   NS.Keys.wayBack(which) -> key or nil, why   the key that opens the game's own window now ("CTRL-M", or the
--                                          plain key while it is the game's)
--   NS.Keys.tellLine() -> text or nil      the first-time line for what is set by default now (M1-245)
--   NS.Keys.statusLines() -> { text, ... } what the keys did (read by the tests; /candle keys status, and the saved
--                                          copy of the last press, collect.survey.keys, were removed 2026-12-13)
--
-- Presses are counted per session (view.presses), with the last apply and the last click (wall-clock times): the
-- status says whether any click has reached the button since the keys were set, and what the last one did.
--   NS.Keys.view                           what was done last (read by the tests and the status)
--
-- Review of wave B (notes/review-wave-b.md): /candle reset re-applies through Core's NS.onReset (K1); the
-- way-back combinations are watched with overrides (K4); the last apply attempted and the last that set keys are
-- kept apart (K6); a click with another button name is told by the key held down, never guessed (K7, oddWhich).

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Keys = {}
NS.Keys = Keys

local type, pairs, ipairs, pcall, tostring, select = type, pairs, ipairs, pcall, tostring, select
local concat = table.concat

local function isFn(x) return type(x) == "function" end
local function isTable(x) return type(x) == "table" end
local function say(text) if isFn(NS.print) then NS.print(text) end end

Keys.BUTTON = "KoboldsCandleKeyButton"
Keys.ORDER = { "quest", "map" }
Keys.COMMAND = { quest = "TOGGLEQUESTLOG", map = "TOGGLEWORLDMAP" }
Keys.WORD = { quest = "quest log key", map = "map key" }
Keys.GAME = { quest = "the game's quest log", map = "the game's map" }
-- every client call this file may use, in the order the status lists them
Keys.CALLS = { "GetBindingKey", "SetOverrideBindingClick", "ClearOverrideBindings", "SetOverrideBinding",
  "GetBindingAction", "InCombatLockdown", "IsInInstance", "CreateFrame" }
-- without these the keys cannot be taken at all
Keys.NEEDED = { "GetBindingKey", "SetOverrideBindingClick", "ClearOverrideBindings", "CreateFrame" }
Keys.LOOK = 0.2           -- seconds after UPDATE_BINDINGS before the bindings are read again (events coalesce)
Keys.LOOP_MAX = 5         -- re-applies for changed bindings within LOOP_SPAN seconds before Candle stops answering
Keys.LOOP_SPAN = 30
Keys.RETRY = 2            -- seconds before one more try after ClearOverrideBindings failed
-- (M1-245, M1-081-D1) the switches with nothing saved: on. The test client sets it false right after this file runs
-- for the tests written for the old default (tests/lua/client.lua, client.SHIPPED_KEYS); nothing in the addon sets it.
Keys.ON_BY_DEFAULT = true
Keys.TELL = 5             -- seconds of quiet bindings (no apply, no look waiting) before the first-time line is said
Keys.TELL_TRIES = 6       -- times the line waits again for quiet before it is said all the same
-- the modifiers tried, in this order, for the way back to the game's own window (the brief of 2026-11-20: Shift,
-- then Ctrl, Alt, Ctrl + Shift, Alt + Shift); the first combination with no action is taken
Keys.WAYS = { { "SHIFT" }, { "CTRL" }, { "ALT" }, { "CTRL", "SHIFT" }, { "ALT", "SHIFT" } }
local MOD_WORD = { ALT = "Alt", CTRL = "Ctrl", SHIFT = "Shift", META = "Meta" }

local function g(name) return _G[name] end
local function has(name) return isFn(g(name)) end
local function now()
  if has("GetTime") then local ok, t = pcall(GetTime) if ok and type(t) == "number" then return t end end
  return 0
end
-- wall-clock seconds (time()), kept across /reload; nil when the client gives none
local function wall()
  if has("time") then local ok, t = pcall(time) if ok and type(t) == "number" then return t end end
  return nil
end
-- "12 s ago", "3 min ago", "2 h ago"; nil when either time is not known
local function ago(t)
  local n = wall()
  if type(t) ~= "number" or not n then return nil end
  local d = n - t
  if d < 0 then d = 0 end
  if d < 120 then return math.floor(d) .. " s ago" end
  if d < 7200 then return math.floor(d / 60) .. " min ago" end
  return math.floor(d / 3600) .. " h ago"
end
Keys.ago = ago

-- what was done last; the tests and the status read it
local view = {
  set = {},             -- { { key, which, how = "candle" | "game", command, back = what GetBindingAction read then } }
  found = {},           -- which -> { keys } from GetBindingKey (after ours were cleared)
  shift = {},           -- key -> sentence: which key + modifier opens the game's window (the way back), or why none
  way = {},             -- key -> { combo = "CTRL-M" or false, tried = { sentences }, which }
  notSet = {},          -- key -> why the override was not set
  left = {},            -- key -> which: on by default, left to the game because its way back could not be set (M1-245)
  leftHow = {},         -- key -> "none free" (no combination was free) | "refused" (the game refused the call)
  told = false,         -- the first-time line as said this session (M1-245), else false
  why = false,          -- why nothing at all was set (false: something was, or nothing was asked)
  held = false,         -- a change is waiting for combat to end
  aside = false,        -- instance type while stepped aside ("pvp", "arena"), else false
  -- reason / outcome: the last apply ATTEMPTED and what it did (held, nothing to do, set N...); setReason: the last
  -- apply that actually set keys of Candle's (review wave B, K6: a held or empty apply no longer stands for it)
  applies = 0, reason = false, outcome = false, setReason = false, at = false, combatSrc = false,
  presses = { quest = { down = 0, up = 0, other = 0, repeats = 0 }, map = { down = 0, up = 0, other = 0, repeats = 0 } },
  odd = 0, oddName = false,   -- clicks that came with a mouse button name other than quest / map (and that name)
  oddHow = {},          -- of those, how each was told (oddWhich: down / only / unknown / none / unset) -> count
  sinceSet = 0,         -- clicks since the keys were last set (this session)
  setAt = false,        -- wall-clock time the keys were last set, false when not set this session
  last = false,         -- the last click: { which, name, down, at (wall clock), result }
  opened = 0, closed = 0, failed = 0, refused = false,
  confirmed = { quest = false, map = false },   -- a click of that key reached the button this session
  gaveBack = false,     -- why Candle gave the keys back by itself (LK1), else false
  loopStop = false,     -- why Candle stopped answering binding changes (LK6), else false
  clearFailed = false,  -- why the last ClearOverrideBindings failed, else false
  looks = 0,            -- binding looks after UPDATE_BINDINGS (one per coalesced burst)
}
Keys.view = view
local isSet = false           -- anything of ours is set right now
local ownCombat = false       -- from PLAYER_REGEN_DISABLED / _ENABLED, used only when InCombatLockdown is missing
local applying = false        -- inside apply: the UPDATE_BINDINGS our own calls fire are ours
local lastSig = nil           -- what the bindings read right after the last apply
local recent = {}             -- times of the re-applies for changed bindings (LK6)
local lookPending = false     -- a look at the bindings is waiting (UPDATE_BINDINGS, below)

---------------------------------------------------------------------------------------------------------------
-- Settings: settings.keys = { quest = bool, map = bool, told = true }; nothing saved: on (M1-245)
---------------------------------------------------------------------------------------------------------------

local function store()
  local s = isFn(NS.settings) and NS.settings() or {}
  if isFn(NS.rdObj) then return NS.rdObj(s, "keys") end
  if not isTable(s.keys) then s.keys = {} end
  return s.keys
end
-- one value as saved: true / false, nil when nothing is saved (junk is healed by the typed reader)
local function savedOf(k, name)
  if isFn(NS.rdBool) then return NS.rdBool(k, name, nil) end
  local v = k[name]
  if v == true or v == false then return v end
  return nil
end
-- The switches as saved. A file of a build before M1-245 never wrote an off (off was the missing value): one switch
-- saved true beside a missing one meant the missing one was off, and it still reads so (nothing written). A table
-- this build has written a switch to carries v = Keys.FORM, and there a missing value is the default.
Keys.FORM = 2
function Keys.saved()
  local k = store()
  local q, m = savedOf(k, "quest"), savedOf(k, "map")
  if k.v ~= Keys.FORM then
    if q == true and m == nil then m = false elseif m == true and q == nil then q = false end
  end
  return q, m
end
-- before a switch is written: an earlier build's file is written out as it reads (its missing off as false), then
-- marked as this build's, so a switch with nothing saved stays on the default path (never turned into a saved true)
local function own(k)
  if k.v == Keys.FORM then return end
  local q, m = Keys.saved()
  k.quest, k.map, k.v = q, m, Keys.FORM
end
-- a switch with nothing saved: on, on a client that has every call the keys need (else off, and the status says why)
local function default()
  return Keys.ON_BY_DEFAULT == true and Keys.cannot() == nil
end
function Keys.settings()
  local q, m = Keys.saved()
  if q == nil or m == nil then
    local d = default()
    if q == nil then q = d end
    if m == nil then m = d end
  end
  return q, m
end
-- which switches are on only because nothing is saved (the default path: the way back is required, the line is said)
function Keys.byDefault()
  local q, m = Keys.saved()
  if q ~= nil and m ~= nil then return { quest = false, map = false } end
  local d = default()
  return { quest = q == nil and d, map = m == nil and d }
end
local function wanted()
  local q, m = Keys.settings()
  return { quest = q, map = m }, q or m
end

---------------------------------------------------------------------------------------------------------------
-- The client: which calls exist, combat, where the character is
---------------------------------------------------------------------------------------------------------------

function Keys.calls()
  local out = {}
  for _, n in ipairs(Keys.CALLS) do out[n] = has(n) end
  return out
end
-- nil when every needed call exists, else the sentence why the keys cannot be taken
function Keys.cannot()
  local miss = {}
  for _, n in ipairs(Keys.NEEDED) do if not has(n) then miss[#miss + 1] = n end end
  if #miss > 0 then return "this client has no " .. concat(miss, ", ") end
  return nil
end

local function inCombat()
  if has("InCombatLockdown") then
    local ok, v = pcall(InCombatLockdown)
    if ok then view.combatSrc = "InCombatLockdown" return v == true end
  end
  view.combatSrc = "the combat events (InCombatLockdown is missing)"
  return ownCombat
end
Keys.inCombat = inCombat

-- the instance type when the character is in a battleground or an arena, else false; nil when not known
local function pvpPlace()
  if not has("IsInInstance") then return nil end
  local ok, inside, kind = pcall(IsInInstance)
  if not ok then return nil end
  if inside and (kind == "pvp" or kind == "arena") then return kind end
  return false
end
Keys.pvpPlace = pvpPlace

-- every key bound to a command (GetBindingKey may answer several), non-empty strings only
local function keysOf(command)
  if not has("GetBindingKey") then return {} end
  local res = { pcall(GetBindingKey, command) }
  local out, seen = {}, {}
  if not res[1] then return out end
  for i = 2, #res do
    local k = res[i]
    if type(k) == "string" and k ~= "" and not seen[k] then seen[k] = true out[#out + 1] = k end
  end
  return out
end
Keys.keysOf = keysOf

-- what a key does now, overrides included (the second argument asks for them); ok = false when the call failed
local function actionOf(key)
  if not has("GetBindingAction") then return nil, false end
  local ok, a = pcall(GetBindingAction, key, true)
  if not ok then return nil, false end
  return a, true
end

-- key + the modifiers in `add`, in the game's own order of modifiers (ALT-CTRL-SHIFT-key); nil and why when it
-- cannot be made (the key already has one of them, or a Meta modifier)
local function combo(key, add)
  local mods, rest = {}, key
  for _ = 1, 4 do
    local m, r = rest:match("^(%u+)%-(.+)$")
    if not m or (m ~= "ALT" and m ~= "CTRL" and m ~= "SHIFT" and m ~= "META") then break end
    mods[m] = true
    rest = r
  end
  for _, m in ipairs(add) do
    if mods[m] then return nil, "the key already has " .. MOD_WORD[m] end
  end
  if mods.META then return nil, "the key has a Meta modifier" end
  for _, m in ipairs(add) do mods[m] = true end
  local out = {}
  for _, m in ipairs({ "ALT", "CTRL", "SHIFT" }) do if mods[m] then out[#out + 1] = m end end
  out[#out + 1] = rest
  return concat(out, "-")
end
Keys.combo = combo
local function shifted(key) return combo(key, { "SHIFT" }) end
Keys.shifted = shifted

-- What the bindings read: the keys of both commands and the SAVED action of each key + modifier of Keys.WAYS
-- (without overrides, so a combination the player binds while ours is set still shows). Compared before and after,
-- never shown.
local function readSig()
  local parts = {}
  for _, which in ipairs(Keys.ORDER) do
    local ks = keysOf(Keys.COMMAND[which])
    parts[#parts + 1] = which .. "=" .. concat(ks, ",")
    for _, k in ipairs(ks) do
      for _, add in ipairs(Keys.WAYS) do
        local sk = combo(k, add)
        if sk and has("GetBindingAction") then
          local ok, a = pcall(GetBindingAction, sk)
          parts[#parts + 1] = sk .. ":" .. (ok and tostring(a) or "?")
        end
      end
    end
  end
  -- review wave B, K4: what each way-back combination Candle set does WITH overrides, so another addon's later
  -- override on it is noticed and ours moves to the next free one (one call per combination set, at most two)
  for _, s in ipairs(view.set) do
    if s.how == "game" then
      local a, okA = actionOf(s.key)
      parts[#parts + 1] = "live " .. s.key .. ":" .. (okA and tostring(a) or "?")
    end
  end
  return concat(parts, ";")
end
Keys.readSig = readSig

---------------------------------------------------------------------------------------------------------------
-- The hidden button
---------------------------------------------------------------------------------------------------------------

local button
local function makeButton()
  if button then return button end
  if not has("CreateFrame") then return nil end
  local ok, b = pcall(CreateFrame, "Button", Keys.BUTTON, g("UIParent"))
  if not ok or not isTable(b) then view.buttonWhy = tostring(b) return nil end
  button = b
  if isFn(b.Hide) then pcall(b.Hide, b) end
  -- both halves of a press may come as clicks (which one the client sends for a binding is not known): press()
  -- acts once per key press
  if isFn(b.RegisterForClicks) then pcall(b.RegisterForClicks, b, "AnyUp", "AnyDown") end
  if isFn(b.SetScript) then
    pcall(b.SetScript, b, "OnClick", function(_, mouseButton, down) Keys.press(mouseButton, down) end)
  end
  return button
end
Keys.button = function() return button end

---------------------------------------------------------------------------------------------------------------
-- Opening the window
---------------------------------------------------------------------------------------------------------------

local function windowShown()
  local W = NS.Window
  if not isTable(W) or not isFn(W.frame) then return false end
  local ok, f = pcall(W.frame)
  if not ok or not isTable(f) or not isFn(f.IsShown) then return false end
  local ok2, v = pcall(f.IsShown, f)
  return ok2 and v == true
end

-- Both keys open the window at the character's zone and the same key closes it. The quest key shows the list
-- (an open quest page goes back to it); the map key leaves the window as it was left.
-- -> "opened" | "closed" | "not opened" | "not closed"
function Keys.open(which)
  local W = NS.Window
  if windowShown() then
    if isFn(NS.toggleWindow) then pcall(NS.toggleWindow) end
    if windowShown() then return "not closed" end
    view.closed = view.closed + 1
    return "closed"
  end
  if isTable(W) and isFn(W.openHere) then
    pcall(W.openHere, which == "quest")      -- at the character's zone; the quest key shows the list first
  else
    local st = isTable(W) and W.state or nil
    if isTable(st) and isFn(st.zoneEvent) then pcall(st.zoneEvent, st) end   -- the next follow goes to the character
    -- the list first, before the one paint of opening
    if which == "quest" and isTable(st) and st.open == true and isFn(st.back) then pcall(st.back, st) end
    if isTable(W) and isFn(W.toggle) then pcall(W.toggle, true)
    elseif isFn(NS.toggleWindow) then pcall(NS.toggleWindow) end
  end
  if windowShown() then view.opened = view.opened + 1 return "opened" end
  return "not opened"
end

local function keyWords(q, m)
  if q and m then return "map key and quest log key", "both" end
  if q then return "quest log key", "quest" end
  return "map key", "map"
end

-- LK1: give every key back by itself, switch the setting off, say once why
local function giveBack(why)
  local q, m = Keys.settings()
  if not (q or m) then return end                  -- already given back (or off): said once
  local k = store()
  k.quest, k.map, k.v = false, false, Keys.FORM    -- saved off (M1-245: a missing value would read as on again)
  view.gaveBack = why
  Keys.apply("gave back")
  local words, cmd = keyWords(q, m)
  say("keys: Candle gave the " .. words .. " back to the game: " .. why
    .. (view.held and " (in combat: they come back when combat ends)" or "")
    .. ". To try again: /candle keys " .. cmd .. ".")
end
Keys.giveBack = giveBack

local function whyNot(res)
  local W = NS.Window
  local built = isTable(W) and type(W.buildFailed) == "string" and (": " .. W.buildFailed) or ""
  if res == "not closed" then return "a press did not close Candle's window" end
  return "a press did not open Candle's window" .. built
end

local function act(which)
  local ok, res = pcall(Keys.open, which)
  if not ok then
    view.failed = view.failed + 1
    giveBack("opening Candle's window failed: " .. tostring(res))
    return "failed"
  end
  if res == "not opened" or res == "not closed" then
    view.failed = view.failed + 1
    giveBack(whyNot(res))
  end
  return res
end

-- LK2: one toggle per press, by the click's own `down` and the pairing of down and up, never by a timer. Once a
-- down click has been seen for a key the client sends downs, so its up clicks are the end of a press and do
-- nothing; a client that never sends a down acts on up. A second down before the up (a key held) is the same
-- press, but only once an up has been seen for that key (a client that sends downs only acts on every down).
-- What reached the button, this session only (the saved copy, collect.survey.keys, was removed on 2026-12-13, M1-055).
local function saveSet(reason)
  view.setAt, view.sinceSet = wall() or false, 0
  view.setReason = tostring(reason or "asked")      -- K6: the last apply that SET keys, apart from view.reason
end
-- every click counts towards `since`; `last` is the last click that was a press of its own (not the up of a press
-- whose down acted, not a repeat while held), with what it did
local function saveClick(rec, ownPress)
  view.sinceSet = view.sinceSet + 1
  if ownPress then view.last = rec end
end

-- Is this key of ours held down now? true / false, nil when it cannot be read (no IsKeyDown, or it raised).
-- IsKeyDown is asked for the key without its modifiers; the modifiers are compared through IsShiftKeyDown /
-- IsControlKeyDown / IsAltKeyDown where the client has them (from the API documentation, not seen on Forever).
local MOD_DOWN = { SHIFT = "IsShiftKeyDown", CTRL = "IsControlKeyDown", ALT = "IsAltKeyDown" }
local function keyIsDown(key)
  if not has("IsKeyDown") then return nil end
  local mods, base = {}, key
  for _ = 1, 4 do
    local m, r = base:match("^(%u+)%-(.+)$")
    if not m or not MOD_WORD[m] then break end
    mods[m] = true
    base = r
  end
  local ok, v = pcall(IsKeyDown, base)
  if not ok then return nil end
  if not v then return false end
  for m, fname in pairs(MOD_DOWN) do
    if has(fname) then
      local okM, d = pcall(g(fname))
      if okM and ((d and true or false) ~= (mods[m] == true)) then return false end
    end
  end
  return true
end
Keys.keyIsDown = keyIsDown

-- The key of ours a click with another mouse button name belongs to (review wave B, K7), from what can be known:
--   "down"    a down click while exactly one of Candle's keys (of one command) is held: that key
--   "none"    a down click while IsKeyDown reads none of Candle's keys held: not a key press (a /click, an addon)
--   "only"    the key held cannot be read, and only one command's key is Candle's: that key
--   "unknown" both commands' keys are Candle's and which is held cannot be told: the window toggles, no key claimed
--   "unset"   no key of Candle's is set
-- An up click is never read by IsKeyDown (the key is let go by then); it ends the down it follows.
local function oddWhich(down)
  local list, whiches = {}, {}
  for _, s in ipairs(view.set) do
    if s.how == "candle" then list[#list + 1] = s whiches[s.which] = true end
  end
  if #list == 0 then return nil, "unset" end
  if down == true then
    local hit, told = {}, true
    for _, s in ipairs(list) do
      local d = keyIsDown(s.key)
      if d == nil then told = false elseif d then hit[s.which] = true end
    end
    if told then
      if hit.quest and hit.map then return nil, "unknown" end
      if hit.quest then return "quest", "down" end
      if hit.map then return "map", "down" end
      return nil, "none"
    end
  end
  if whiches.quest and not whiches.map then return "quest", "only" end
  if whiches.map and not whiches.quest then return "map", "only" end
  return nil, "unknown"
end
Keys.oddWhich = oddWhich

local RESULT = { opened = "opened Candle's window", closed = "closed Candle's window",
  ["not opened"] = "arrived, but Candle's window did not open", ["not closed"] = "arrived, but Candle's window did not close",
  failed = "arrived, but opening Candle's window raised an error" }

local downSeen, upSeen, pressing = {}, {}, {}
local oddPending = false   -- what the last odd-named down click was taken as, until its up: which, "?" or "none"
-- -> result or nil, the sentence of what it did, the key it was taken as (nil: none)
local function pressNow(name, down)
  local which = name
  if which ~= "quest" and which ~= "map" then
    -- A click with another mouse button name (WAYBACK, 2026-11-20: it used to do nothing, a dead key never given
    -- back). Review wave B, K7: which key it was is told from what is knowable (oddWhich), never guessed.
    view.odd = view.odd + 1
    view.oddName = tostring(name)
    view.presses.quest.other = view.presses.quest.other + 1
    local how
    if down ~= true and oddPending then
      which, how = oddPending, "pair"
      oddPending = false
      if which == "none" then return nil, "the end of a click that was not a key press: nothing done" end
      if which == "?" then return nil, "the end of a press (its down already acted)" end
    else
      which, how = oddWhich(down)
      view.oddHow[how] = (view.oddHow[how] or 0) + 1
      if how == "unset" then
        return nil, "a click with the name " .. tostring(name) .. " while no key is Candle's: nothing done"
      end
      if how == "none" then
        if down == true then oddPending = "none" end
        return nil, "a click with the name " .. tostring(name) .. " while no key of Candle's was held: not a key press, nothing done"
      end
      if how == "unknown" then
        -- both keys are Candle's and which one is held cannot be told: the window toggles at the character's zone
        -- (the map key's way, the list not forced), neither key is counted or confirmed
        if down == true then
          oddPending = "?"
          downSeen["?"] = true
        elseif downSeen["?"] or downSeen.quest or downSeen.map then
          -- this client sends downs: an up is the end of a press, as for a named click
          return nil, "the end of a press (its down already acted)"
        end
        local res = act(nil)
        return res, (RESULT[res] or tostring(res)) .. " (which key could not be told)"
      end
      if down == true then oddPending = which end
    end
  end
  local p = view.presses[which]
  view.confirmed[which] = true
  if down == true then
    p.down = p.down + 1
    downSeen[which] = true
    if pressing[which] and upSeen[which] then p.repeats = p.repeats + 1 return nil, "the key held: a repeat of the same press", which end
    pressing[which] = true
    local res = act(which)
    return res, RESULT[res] or tostring(res), which
  end
  p.up = p.up + 1
  upSeen[which] = true
  pressing[which] = false
  if downSeen[which] then return nil, "the end of a press (its down already acted)", which end
  local res = act(which)
  return res, RESULT[res] or tostring(res), which
end
function Keys.press(name, down)
  local res, said, which = pressNow(name, down)
  if which ~= "quest" and which ~= "map" then which = nil end
  -- the last press: one that acted, or a click no key of Candle's could be told for (said as such)
  pcall(saveClick, { which = which, name = name, down = down == true, at = wall(), result = said or "nothing" }, res ~= nil
    or not which)
  return res
end

---------------------------------------------------------------------------------------------------------------
-- Setting and clearing the overrides
---------------------------------------------------------------------------------------------------------------

local function clear()
  if not isSet then return true end
  local ok, err = pcall(ClearOverrideBindings, button)
  if not ok then return false, tostring(err) end
  isSet = false
  view.set = {}
  return true
end

-- (M1-245) Can `key` + a modifier be given the game's own command, read before anything of this key is set? The
-- same test as the way back below (Keys.WAYS in order; not a key Candle took in this apply; GetBindingAction with
-- overrides answers nothing, so neither a saved binding nor another addon's override is ever taken). -> the
-- combination, or nil and why. Reads only.
local function freeWay(key, taken)
  if not has("SetOverrideBinding") then return nil, "this client has no SetOverrideBinding" end
  if not has("GetBindingAction") then return nil, "this client has no GetBindingAction" end
  local used = {}
  for _, add in ipairs(Keys.WAYS) do
    local sk = combo(key, add)
    if sk and not taken[sk] then
      local a, okA = actionOf(sk)
      if okA and not (type(a) == "string" and a ~= "") then return sk end
      if okA then used[#used + 1] = sk .. " does " .. a end
    end
  end
  return nil, "no key + modifier was free" .. (#used > 0 and (" (" .. concat(used, "; ") .. ")") or "")
end
Keys.freeWay = freeWay

local retryPending = false
local function applyNow(reason)
  view.reason = reason or "asked"
  view.at = now()
  local want, any = wanted()
  if not any and not isSet then
    view.found, view.shift, view.notSet, view.refused = {}, {}, {}, false
    view.held, view.aside, view.clearFailed = false, false, false
    view.why = "both switches are off"
    return "off"
  end
  local cant = Keys.cannot()
  if cant then
    view.found, view.shift, view.notSet, view.refused = {}, {}, {}, false
    view.held = false
    view.why = cant .. ": the keys stay the game's"
    return "cannot"
  end
  -- in combat what is set stays set, and what the status says of it stays too (LK8 a)
  if inCombat() then
    view.held = true
    return "held"
  end
  view.held = false
  view.found, view.shift, view.notSet, view.why, view.refused = {}, {}, {}, false, false
  if not makeButton() then
    view.why = "the hidden button could not be made" .. (view.buttonWhy and (": " .. view.buttonWhy) or "")
    return "done"
  end
  view.applies = view.applies + 1
  local ok, err = clear()
  if not ok then
    view.clearFailed = err
    view.why = "ClearOverrideBindings failed: " .. err
    -- one more try a moment later (not again from that try)
    if reason ~= "retry" and not retryPending and isFn(NS.after) then
      retryPending = NS.after(Keys.RETRY, function() retryPending = false Keys.apply("retry") end) and true or false
    end
    return "done"
  end
  view.clearFailed = false
  local place = pvpPlace()
  view.aside = place or false
  if place then
    view.why = "in a " .. (place == "arena" and "arena" or "battleground") .. ": the keys are the game's until you leave"
    return "done"
  end
  if not any then view.why = "both switches are off" return "done" end
  local taken
  local dflt = Keys.byDefault()
  -- (M1-245, review) key -> why: on by default, the game refused the call that sets its way back after the key itself
  -- was taken; the next pass leaves that key to the game
  local refusedWay = {}
  local function take()
  taken = {}
  view.found, view.shift, view.notSet, view.refused = {}, {}, {}, false
  view.left, view.leftHow = {}, {}
  for _, which in ipairs(Keys.ORDER) do
    local keys = keysOf(Keys.COMMAND[which])
    view.found[which] = keys
    if want[which] then
      for _, key in ipairs(keys) do
        local wayOk, wayWhy = true, nil
        if dflt[which] and not taken[key] then wayOk, wayWhy = freeWay(key, taken) end
        if taken[key] then
          view.notSet[key] = "already taken for the " .. Keys.WORD[taken[key]]
        elseif refusedWay[key] then
          -- (M1-245, review) the game refused the way back last pass: the key goes back to the game
          view.notSet[key] = "left to the game (on by default, and the game refused a key + modifier for "
            .. Keys.GAME[which] .. ": " .. refusedWay[key] .. ")"
          view.left[key], view.leftHow[key] = which, "refused"
        elseif not wayOk then
          -- (M1-245) on by default only: the key stays the game's, so the game's window keeps a key of its own
          view.notSet[key] = "left to the game (on by default, Candle takes it only when " .. Keys.GAME[which]
            .. " can have a key + modifier of its own: " .. tostring(wayWhy) .. ")"
          view.left[key], view.leftHow[key] = which, "none free"
        else
          local okS, errS = pcall(SetOverrideBindingClick, button, false, key, Keys.BUTTON, which)
          if okS then
            isSet = true
            taken[key] = which
            view.set[#view.set + 1] = { key = key, which = which, how = "candle", back = actionOf(key) }
          else
            view.notSet[key] = "SetOverrideBindingClick failed: " .. tostring(errS)
            view.refused = true
          end
        end
      end
    end
  end
  -- The way back: each taken key + a modifier (Keys.WAYS in order: Shift, Ctrl, Alt, Ctrl + Shift, Alt + Shift)
  -- gets the game's own command, the first combination that has no action. view.shift[key] says which, and what
  -- the ones tried before it already do; view.way[key] = { combo = key or false, tried = { sentences } }.
  view.way = {}
  for _, which in ipairs(Keys.ORDER) do
    for _, key in ipairs(view.found[which] or {}) do
      if taken[key] == which then
        local cmd = Keys.COMMAND[which]
        local tried, got, stop = {}, nil, nil
        if not has("SetOverrideBinding") then
          stop = "this client has no SetOverrideBinding"
        elseif not has("GetBindingAction") then
          stop = "this client has no GetBindingAction, so whether a combination with " .. key .. " is free is not known"
        else
          for _, add in ipairs(Keys.WAYS) do
            local sk, whyNotSk = combo(key, add)
            if not sk then
              local words = {}
              for _, m in ipairs(add) do words[#words + 1] = MOD_WORD[m] end
              tried[#tried + 1] = concat(words, " + ") .. ": " .. whyNotSk
            elseif taken[sk] then
              tried[#tried + 1] = sk .. " is already Candle's"
            else
              local a, okA = actionOf(sk)
              if not okA then
                tried[#tried + 1] = "GetBindingAction failed for " .. sk .. ", so whether it is free is not known"
              elseif type(a) == "string" and a ~= "" then
                tried[#tried + 1] = sk .. " already does " .. a
              else
                local okB, errB = pcall(SetOverrideBinding, button, false, sk, cmd)
                if okB then
                  isSet = true
                  taken[sk] = which
                  view.set[#view.set + 1] = { key = sk, which = which, how = "game", command = cmd, back = actionOf(sk), of = key }
                  got = sk
                  break
                else
                  tried[#tried + 1] = "SetOverrideBinding failed for " .. sk .. ": " .. tostring(errB)
                end
              end
            end
          end
        end
        view.way[key] = { combo = got or false, tried = tried, which = which }
        if stop then
          view.shift[key] = "not taken: " .. stop
        elseif got then
          view.shift[key] = "taken: " .. got .. " opens " .. Keys.GAME[which]
            .. (#tried > 0 and (" (tried first: " .. concat(tried, "; ") .. ")") or "")
        else
          view.shift[key] = "not taken: no combination was free (" .. concat(tried, "; ") .. ")"
        end
      end
    end
  end
  end   -- take()
  take()
  -- (M1-245, review) On the default path a key of Candle's must not stay without its way back: when the game refused
  -- every way-back call after the key was taken (freeWay saw a free one beforehand), everything is cleared and taken
  -- again with that key left to the game. A saved true keeps the key as before. A few passes at most (each leaves at
  -- least one more key); a failed clear stops and is said as every failed clear is.
  for _ = 1, 4 do
    local again = false
    for key, w in pairs(view.way) do
      if w.combo == false and dflt[w.which] and not refusedWay[key] then
        refusedWay[key] = #w.tried > 0 and concat(w.tried, "; ") or "no way back could be set"
        again = true
      end
    end
    if not again then break end
    local okC, errC = clear()
    if not okC then
      view.clearFailed = errC
      view.why = "ClearOverrideBindings failed: " .. errC
      return "done"
    end
    take()
  end
  local n, mine = 0, false
  for _ in pairs(taken) do n = n + 1 end
  for _, s in ipairs(view.set) do if s.how == "candle" then mine = true end end
  if mine then saveSet(reason) end           -- "since the keys were last set" in the status starts here
  if n == 0 then
    local none = {}
    for _, which in ipairs(Keys.ORDER) do
      if want[which] and #(view.found[which] or {}) == 0 then none[#none + 1] = Keys.COMMAND[which] end
    end
    if #none > 0 then view.why = "no key is bound to " .. concat(none, " or ")
    elseif next(view.left) ~= nil then
      view.why = "on by default, but no key + modifier was free for the game's own window, so the keys stay the game's"
    else view.why = "no override could be set" end
  end
  return "done"
end

function Keys.apply(reason)
  applying = true
  local ok, res = pcall(applyNow, reason)
  applying = false
  if not ok then
    view.why = "the apply failed: " .. tostring(res)
    view.outcome = view.why
    return view
  end
  if res == "off" then view.outcome = "nothing to do: both switches are off"
  elseif res == "held" then view.outcome = "held until combat ends"
  elseif res == "cannot" then view.outcome = "nothing set: " .. tostring(view.why)
  else
    local n = 0
    for _ in ipairs(view.set) do n = n + 1 end
    if isSet and n > 0 then view.outcome = "set " .. n .. " override" .. (n == 1 and "" or "s")
    else view.outcome = view.why and ("nothing set: " .. view.why) or "everything given back" end
  end
  -- what the bindings read now, ours set: the next UPDATE_BINDINGS re-applies only when this changes (LK3, LK6)
  if res == "done" or res == "cannot" then lastSig = readSig() end
  if res == "done" and isFn(Keys.tellSoon) then pcall(Keys.tellSoon) end
  return view
end

---------------------------------------------------------------------------------------------------------------
-- (M1-245) The first-time line: what a player with nothing saved is told once, when the keys were set by default
---------------------------------------------------------------------------------------------------------------

local function listWords(list)
  if #list <= 1 then return list[1] or "" end
  return concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- why a key on by default was left to the game, in words
function Keys.leftWords(key)
  if view.leftHow[key] == "refused" then return "the game refused a key + modifier for it" end
  return "no key + modifier was free to give it one"
end
-- (M1-245, review) The switch of `which` is on by default but none of its keys is Candle's: each was left to the game
-- (no way back free, or refused). -> "M stays the game's map: no key + modifier was free to give it one", else nil.
-- Settings shows such a switch as off, and /candle keys quest | map with no word turns it ON (a saved true takes the
-- key even with no way back, as a typed on always did).
function Keys.left(which)
  if which ~= "quest" and which ~= "map" then return nil end
  local keys = {}
  for key, w in pairs(view.left) do if w == which then keys[#keys + 1] = key end end
  if #keys == 0 or not Keys.byDefault()[which] then return nil end
  for _, s in ipairs(view.set) do if s.which == which and s.how == "candle" then return nil end end
  table.sort(keys)
  return listWords(keys) .. " stays " .. Keys.GAME[which] .. ": " .. Keys.leftWords(keys[1])
end

-- The line for what is set now on the default path, or nil when no key of Candle's is set that way:
-- "keys: M and L now open Candle's window. The game's map opens with CTRL-M; the game's quest log opens with SHIFT-L.
-- To give M and L back to the game: /candle keys off (or Candle's Settings)."
function Keys.tellLine()
  if not isSet then return nil end
  local dflt = Keys.byDefault()
  local mine, back, left = {}, {}, {}
  for _, which in ipairs({ "map", "quest" }) do     -- the map first: the ruling names its key
    if dflt[which] then
      local n, way = #mine, nil
      for _, s in ipairs(view.set) do
        if s.which == which and s.how == "candle" then mine[#mine + 1] = s.key end
        if s.which == which and s.how == "game" and not way then way = s.key end
      end
      if #mine > n then back[#back + 1] = Keys.GAME[which] .. " opens with " .. (way or "its micro button") end
      local mineLeft = {}
      for key, w in pairs(view.left) do if w == which then mineLeft[#mineLeft + 1] = key end end
      table.sort(mineLeft)
      for _, key in ipairs(mineLeft) do
        left[#left + 1] = key .. " stays " .. Keys.GAME[which] .. " (" .. Keys.leftWords(key) .. ")"
      end
    end
  end
  if #mine == 0 then return nil end
  local keys = listWords(mine)
  local text = "keys: " .. keys .. (#mine == 1 and " now opens" or " now open") .. " Candle's window. "
    .. (back[1]:gsub("^%l", string.upper)) .. (#back > 1 and ("; " .. concat(back, "; ", 2)) or "") .. "."
  if #left > 0 then text = text .. " " .. (left[1]:gsub("^%l", string.upper)) .. (#left > 1 and ("; " .. concat(left, "; ", 2)) or "") .. "." end
  return text .. " To give " .. keys .. " back to the game: /candle keys off (or Candle's Settings)."
end

local tellPending, tellTries = false, 0
local function wantTell()
  if view.told or view.held or view.aside or not isSet then return false end
  if savedOf(store(), "told") == true then return false end
  return Keys.tellLine() ~= nil
end
local function tellNow()
  local line = Keys.tellLine()
  if not line then return false end
  store().told = true                       -- the smallest record: said once, for this account's saved file
  view.told = line
  say(line)
  return true
end
-- said once the bindings have been quiet for Keys.TELL seconds (the first login may still be loading them, and a later
-- apply may move the way back), at most Keys.TELL_TRIES waits; at once on a client with no timers
local function tellRun()
  tellPending = false
  if not wantTell() then return end
  if (lookPending or now() - (tonumber(view.at) or 0) < Keys.TELL) and tellTries < Keys.TELL_TRIES then
    tellTries = tellTries + 1
    if isFn(NS.after) and NS.after(Keys.TELL, tellRun) then tellPending = true return end
  end
  tellNow()
end
function Keys.tellSoon()
  if tellPending or not wantTell() then return false end
  tellTries = 0
  if isFn(NS.after) and NS.after(Keys.TELL, tellRun) then tellPending = true return true end
  return tellNow()
end

-- The key that opens the game's own window for `which` now: the key + modifier Candle set to the game's command
-- while the plain key is Candle's, else the plain key (it is the game's: switched off, a battleground, not set).
-- nil and why when there is none (every combination was in use, or no key is bound to the command).
function Keys.wayBack(which)
  local cmd = Keys.COMMAND[which]
  if not cmd then return nil, "quest or map" end
  local ours = false
  if isSet then
    for _, s in ipairs(view.set) do if s.which == which and s.how == "candle" then ours = true end end
  end
  if ours then
    for _, s in ipairs(view.set) do if s.which == which and s.how == "game" then return s.key end end
    return nil, "no key combination with the " .. Keys.WORD[which] .. " was free"
  end
  local ks = keysOf(cmd)
  if #ks > 0 then return ks[1] end
  return nil, "no key is bound to " .. cmd
end

-- The switches. Turning one on when a needed call is missing leaves it off and says why.
-- (M1-245) The switch is saved as true or false: an off is written (a missing value reads as on). The table is made
-- this build's first (own: an earlier build's missing off written as false), so the other switch keeps its meaning,
-- a missing one staying on the default path.
function Keys.set(which, on)
  if which ~= "quest" and which ~= "map" then return false, "quest or map" end
  local k = store()
  if on then
    local cant = Keys.cannot()
    if cant then return false, cant end   -- nothing written: on such a client the default reads off too
    own(k)
    k[which] = true
    view.confirmed[which] = false      -- "press the key once to confirm"
    view.gaveBack = false
  else
    own(k)
    k[which] = false
  end
  view.loopStop, recent = false, {}    -- the player acted: answer binding changes again
  Keys.apply("switch")
  return true
end

---------------------------------------------------------------------------------------------------------------
-- Events: login, entering the world (a battleground or arena), bindings changed, combat over
---------------------------------------------------------------------------------------------------------------

-- one look at the bindings: re-apply only when they read differently from right after the last apply
local function look()
  view.looks = view.looks + 1
  if view.loopStop or view.held or view.aside then return end
  local _, any = wanted()
  if not any and not isSet then return end
  if readSig() == lastSig then return end
  local t = now()
  local keep = {}
  for _, at in ipairs(recent) do if t - at < Keys.LOOP_SPAN then keep[#keep + 1] = at end end
  recent = keep
  if #recent >= Keys.LOOP_MAX then
    view.loopStop = "the bindings changed again after each of Candle's last " .. #recent .. " applies (within "
      .. Keys.LOOP_SPAN .. " s): another addon is likely setting the same keys, so Candle stopped answering and "
      .. "left the keys with whoever has them"
    say("keys: " .. view.loopStop .. ". Switching a key on again starts over.")
    return
  end
  recent[#recent + 1] = t
  Keys.apply("bindings changed")
end
Keys.look = look

local function onBindings()
  if applying then return end                       -- fired by our own calls
  if lookPending then return end
  lookPending = true
  local function run() lookPending = false look() end
  if not (isFn(NS.after) and NS.after(Keys.LOOK, run)) then run() end
end
Keys.onBindings = onBindings

if isFn(NS.on) then
  pcall(NS.on, "PLAYER_LOGIN", function() Keys.apply("login") end)
  pcall(NS.on, "PLAYER_ENTERING_WORLD", function() Keys.apply("entering the world") end)
  pcall(NS.on, "ZONE_CHANGED_NEW_AREA", function()
    local place = pvpPlace()
    if place ~= nil and (place or false) ~= view.aside then Keys.apply("zone") end
  end)
  pcall(NS.on, "UPDATE_BINDINGS", function() onBindings() end)
  pcall(NS.on, "PLAYER_REGEN_DISABLED", function() ownCombat = true end)
  pcall(NS.on, "PLAYER_REGEN_ENABLED", function()
    ownCombat = false
    if view.held then Keys.apply("combat ended") end
  end)
end
-- review wave B, K1: /candle reset (Core) replaces the settings; the keys follow at once (in combat the apply is
-- held to the end of combat like every other change). Core offers the hook; it cannot call Keys at its load order.
if isFn(NS.onReset) then
  pcall(NS.onReset, function()
    view.loopStop, recent = false, {}
    view.confirmed.quest, view.confirmed.map = false, false
    view.told = false                  -- (M1-245) the reset cleared settings.keys.told: the keys are the default again
    Keys.apply("reset")
  end)
end

---------------------------------------------------------------------------------------------------------------
-- /candle keys
---------------------------------------------------------------------------------------------------------------

local function onOff(v) return v and "on" or "off" end
-- (M1-245, review) a switch as the reply and the status say it: on, off, or on but left to the game
local function stateOf(which, v)
  if v and Keys.left(which) then return "on, but left to the game" end
  return onOff(v)
end

-- what the held change will do when combat ends
local function heldText()
  local want, any = wanted()
  if not any then return "every key goes back to the game" end
  local w = {}
  for _, which in ipairs(Keys.ORDER) do if want[which] then w[#w + 1] = Keys.WORD[which] end end
  return "Candle takes the " .. concat(w, " and ") .. (isSet and " (what is set now is cleared and set again)" or "")
end

function Keys.statusLines()
  local q, m = Keys.settings()
  local out = {}
  local function add(text) out[#out + 1] = text end
  add("keys: quest log key -> Candle " .. stateOf("quest", q) .. ", map key -> Candle " .. stateOf("map", m) .. ".")
  for _, which in ipairs(Keys.ORDER) do
    local lw = Keys.left(which)
    if lw then
      add("  " .. lw .. "; /candle keys " .. which .. " on gives it to Candle anyway (" .. Keys.GAME[which]
        .. " then has no key of its own).")
    end
  end
  local dflt = Keys.byDefault()
  if dflt.quest or dflt.map then
    local w = {}
    for _, which in ipairs(Keys.ORDER) do if dflt[which] then w[#w + 1] = Keys.WORD[which] end end
    add("  on by default (nothing saved): " .. concat(w, " and ") .. "; the first-time line "
      .. ((view.told or savedOf(store(), "told") == true) and "was said" or "not said yet") .. ".")
  end
  local calls = {}
  for _, n in ipairs(Keys.CALLS) do calls[#calls + 1] = n .. " " .. (has(n) and "yes" or "MISSING") end
  add("  calls (from the API documentation, not seen on Forever): " .. concat(calls, ", ") .. ".")
  local refused = {}
  for _, e in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD" }) do
    if isTable(NS.refusedEvents) and NS.refusedEvents[e] then refused[#refused + 1] = e end
  end
  if #refused > 0 then add("  events this client refused: " .. concat(refused, ", ") .. ".") end
  add("  hidden button " .. Keys.BUTTON .. ": " .. (button and "made" or "not made yet") .. ".")
  local combat = inCombat()
  local place = pvpPlace()
  add("  in combat: " .. (combat and "yes" or "no") .. " (from " .. tostring(view.combatSrc) .. "); place: "
    .. (place == nil and "not known (no IsInInstance)" or place and (place .. ", keys given back to the game") or "not a battleground or arena") .. ".")
  for _, which in ipairs(Keys.ORDER) do
    local cmd = Keys.COMMAND[which]
    -- while ours are set, the keys found before they were (GetBindingKey may or may not count overrides)
    local keys = (isSet and view.found[which]) or keysOf(cmd)
    local on = (which == "quest" and q) or (which == "map" and m)
    add("  " .. Keys.WORD[which] .. " (" .. cmd .. "): " .. (#keys > 0 and concat(keys, ", ") or "no key bound") .. "."
      .. (on and (view.confirmed[which] and " Confirmed: a press reached Candle this session."
        or " Not confirmed yet: press it once (if nothing happens, /candle keys off).") or ""))
    if isSet then
      local live = keysOf(cmd)
      add("    GetBindingKey with ours set answers: " .. (#live > 0 and concat(live, ", ") or "nothing") .. ".")
    end
    for _, key in ipairs(keys) do
      local line
      for _, s in ipairs(view.set) do
        if s.key == key and s.how == "candle" then
          -- what the key does NOW, not only what it read when set (LK7)
          local nowA, okA = actionOf(key)
          if not okA then
            line = "Candle's when set (read back: " .. tostring(s.back) .. "); what it does now cannot be read"
          elseif nowA == s.back then
            line = "Candle's (reads back: " .. tostring(nowA) .. ")"
          else
            line = "was Candle's when set (read back: " .. tostring(s.back) .. "), now does: "
              .. ((type(nowA) == "string" and nowA ~= "") and nowA or "nothing") .. " (another addon or the game took it)"
          end
        end
      end
      if not line then line = view.notSet[key] and ("not Candle's: " .. view.notSet[key]) or "the game's" end
      add("    " .. key .. ": " .. line .. ".")
      if view.shift[key] then add("    " .. key .. " + a modifier, for " .. Keys.GAME[which] .. ": " .. view.shift[key] .. ".")
      elseif line:find("^Candle's") or line:find("^was Candle's") then add("    " .. key .. " + a modifier: not looked at.") end
    end
    if on or isSet then
      local wk, wwhy = Keys.wayBack(which)
      add("    " .. Keys.GAME[which] .. " opens with: " .. (wk or ("no key (" .. tostring(wwhy) .. "): the game's micro button")) .. ".")
    end
  end
  local shiftSet = {}
  for _, s in ipairs(view.set) do
    if s.how == "game" then
      local nowA = actionOf(s.key)
      shiftSet[#shiftSet + 1] = s.key .. " -> " .. tostring(s.command) .. " (reads back: " .. tostring(nowA)
        .. (nowA ~= s.back and (", was " .. tostring(s.back)) or "") .. ")"
    end
  end
  if #shiftSet > 0 then add("  set for the game's own windows: " .. concat(shiftSet, "; ") .. ".") end
  add("  overrides set now: " .. (isSet and #view.set or 0) .. ".")
  if view.held then add("  waiting for combat to end: " .. heldText() .. ".") end
  if view.why and not view.held then add("  why: " .. view.why .. ".") end
  if view.clearFailed and isSet then add("  the keys could not be given back (ClearOverrideBindings failed: " .. view.clearFailed .. ").") end
  if view.refused then add("  a binding call was refused: the switch is on but those keys are still the game's.") end
  if view.gaveBack then add("  Candle gave the keys back by itself: " .. view.gaveBack .. ".") end
  if view.loopStop then add("  stopped answering binding changes: " .. view.loopStop .. ".") end
  local pq, pm = view.presses.quest, view.presses.map
  local rep = pq.repeats + pm.repeats
  add("  last apply: " .. (view.reason and (tostring(view.reason) .. " (" .. tostring(view.outcome or "?") .. ")") or "none yet")
    .. "; keys last set by: " .. tostring(view.setReason or "no apply this session") .. " (applies that read the keys: "
    .. view.applies .. "). Presses seen: quest "
    .. pq.down .. " down / " .. pq.up .. " up, map " .. pm.down .. " down / " .. pm.up .. " up"
    .. (rep > 0 and (", repeats while held " .. rep) or "")
    .. (pq.other > 0 and (", other " .. pq.other) or "") .. "; window opened " .. view.opened .. ", closed " .. view.closed
    .. (view.failed > 0 and (", presses that did nothing " .. view.failed) or "") .. ".")
  -- since the keys were last set, and the last click (this session)
  local setAt = view.setAt
  local since = view.setAt and view.sinceSet or 0
  if isSet and setAt then
    add("  keys last set " .. (ago(setAt) or "at a time not known") .. " (" .. tostring(view.setReason or "?")
      .. "): " .. (since == 0 and "no press has reached Candle's button since then (if you pressed the key, the client did not deliver it: tell me)"
        or (since .. " click" .. (since == 1 and "" or "s") .. " reached Candle's button since then (a press can be a down and an up)")) .. ".")
  elseif isSet then
    add("  keys set; when is not known (no time() on this client).")
  end
  local last = view.last
  if last then
    add("  last press seen: " .. (last.which and Keys.WORD[last.which] or "a click not told as a key of Candle's") .. " (button name "
      .. tostring(last.name) .. ", " .. (last.down and "down" or "up") .. ") " .. (ago(last.at) or "at a time not known")
      .. ": " .. tostring(last.result) .. ".")
  else
    add("  last press seen: none this session.")
  end
  if view.odd > 0 then
    local h = view.oddHow
    local parts = {}
    if (h.down or 0) > 0 then parts[#parts + 1] = h.down .. " told by the key held down (IsKeyDown)" end
    if (h.only or 0) > 0 then parts[#parts + 1] = h.only .. " taken as the only command whose key is Candle's" end
    if (h.unknown or 0) > 0 then
      parts[#parts + 1] = h.unknown .. " where which key could not be told (both keys are Candle's; IsKeyDown "
        .. (has("IsKeyDown") and "read both or failed" or "missing") .. "): the window was toggled, neither key counted or confirmed"
    end
    if (h.none or 0) > 0 then
      parts[#parts + 1] = h.none .. " that came while IsKeyDown read no key of Candle's held: not a key press"
        .. " (a /click macro or another addon?), nothing done"
    end
    if (h.unset or 0) > 0 then parts[#parts + 1] = h.unset .. " while no key was Candle's: nothing done" end
    add("  clicks with another button name than quest / map: " .. view.odd .. " (last: " .. tostring(view.oddName)
      .. ")" .. (#parts > 0 and (": of the presses among them, " .. concat(parts, "; ")) or "")
      .. (view.odd > 0 and "; an up click ends the down it follows" or "") .. ".")
  end
  return out
end

local USAGE = "/candle keys quest | map [on | off], both, off: the quest log key and the map key open Candle's window"
  .. " (on from the start; off gives them back to the game and stays off)"
Keys.USAGE = USAGE

-- the switch-on line for one key: press it once to confirm, and the way back to the game's window
local function onLine(which)
  local keys = {}
  for _, s in ipairs(view.set) do if s.which == which and s.how == "candle" then keys[#keys + 1] = s.key end end
  if #keys == 0 then return nil end
  local back = {}
  for _, key in ipairs(keys) do
    local sh = view.shift[key] or "not looked at"
    local sk = sh:match("^taken: (%S+)")
    if sk then
      local w = view.way[key]
      back[#back + 1] = sk .. " opens " .. Keys.GAME[which]
        .. ((w and #w.tried > 0) and (" (" .. concat(w.tried, "; ") .. ")") or "")
    else
      back[#back + 1] = "no key + modifier opens " .. Keys.GAME[which] .. " (" .. (sh:gsub("^not taken: ", ""))
        .. "): use the game's micro button"
    end
  end
  return "keys: press " .. concat(keys, " or ") .. " once to confirm it reaches Candle (the window opens); "
    .. concat(back, "; ") .. "; /candle keys off gives the keys back."
end

function Keys.command(rest)
  local a, b = (type(rest) == "string" and rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
  a, b = a or "", b or ""
  local function report(which, ok, why)
    if not ok then say(Keys.WORD[which] .. " stays the game's: " .. tostring(why) .. ".") end
  end
  local turnedOn = {}
  if a == "quest" or a == "map" then
    -- (M1-245, review) a key left to the game counts as off here: typed alone, the word gives it to Candle
    local cur = select(a == "quest" and 1 or 2, Keys.settings()) and not Keys.left(a)
    local on
    if b == "on" then on = true elseif b == "off" then on = false elseif b == "" then on = not cur
    else say(USAGE) return end
    local ok, why = Keys.set(a, on)
    report(a, ok, why)
    if ok and on then turnedOn[#turnedOn + 1] = a end
  elseif a == "both" then
    for _, which in ipairs(Keys.ORDER) do
      local ok, why = Keys.set(which, true)
      report(which, ok, why)
      if ok then turnedOn[#turnedOn + 1] = which end
    end
  elseif a == "off" then
    Keys.set("quest", false)
    Keys.set("map", false)
  else
    say(USAGE)
  end
  local q, m = Keys.settings()
  local stuck = isSet and not (q or m) and not view.held and view.clearFailed
  say("keys: quest log key -> Candle " .. stateOf("quest", q) .. ", map key -> Candle " .. stateOf("map", m)
    .. (view.held and (" (when combat ends: " .. heldText() .. ")") or "")
    .. (view.why and (q or m) and not view.held and (" (" .. view.why .. ")") or "")
    .. (stuck and (" (the keys could not be given back: ClearOverrideBindings failed: " .. view.clearFailed
      .. "; Candle tries once more in " .. Keys.RETRY .. " s)") or "")
    .. ".")
  if not view.held then
    for _, which in ipairs(turnedOn) do
      local line = onLine(which)
      if line then say(line) end
    end
  else
    for _, which in ipairs(turnedOn) do
      say("keys: when combat ends, press the " .. Keys.WORD[which] .. " once to confirm it reaches Candle.")
    end
  end
end

if isFn(NS.command) then
  NS.command("keys", function(rest) Keys.command(rest) end,
    "keys quest | map [on | off], both, off: the quest log and map keys open Candle's window (on from the start)")
end

-- (M1-096, 2026-12-15; notes/keys.md "The wiki key") A key the PLAYER sets under the game's Key Bindings, unset at
-- first (Bindings.xml KOBOLDSCANDLE_WIKI has no default key; nothing of the overrides above touches it): it opens
-- Candle's page of what is under the mouse (NS.WikiMenu.underMouse: a frame of ours, else the game's tooltip, else
-- the mouseover unit; only getters). Not automation: a page of ours on the player's own key press, nothing done to the
-- game. The header line under which the game lists it is WindowEntry.lua's BINDING_HEADER_KOBOLDSCANDLE.
BINDING_NAME_KOBOLDSCANDLE_WIKI = "Open wiki page for what is under the mouse"
function KoboldsCandle_WikiUnderMouse()
  local WM = NS.WikiMenu
  if not (isTable(WM) and isFn(WM.underMouse)) then return end
  local ok, err = pcall(WM.underMouse)
  if not ok and isFn(NS.caught) then pcall(NS.caught, "the wiki key", err) end
end
