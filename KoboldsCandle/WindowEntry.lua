-- Kobold's Candle: the ways into the window (notes/window.md section 11): /candle and /candle look ..., /candle marks,
-- the key binding and the addon compartment. Moved out of Window.lua on 2026-11-19 (W1, the
-- review's seam 5); the behaviour is unchanged. The game's map and quest log keys are a way in too, on from the start
-- (M1-245) until the player switches them off: Keys.lua (/candle keys). The icon sheet (/candle icons) and /candle
-- look parts were removed on 2026-12-13 (M1-055).
--
--   NS.Window.command(rest)         /candle look ...
--   NS.Window.marksCommand(rest)    /candle marks art | glyph

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Win = NS.Window or {}
NS.Window = Win

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function say(text) if isFn(NS.print) then NS.print(text) end end
local function windowShown() local f = Win.frame() return f ~= nil and f:IsShown() == true end

---------------------------------------------------------------------------------------------------------------
-- The commands
---------------------------------------------------------------------------------------------------------------

function Win.command(rest)
  rest = type(rest) == "string" and rest or ""
  local word, more = rest:match("^%s*(%S*)%s*(.-)%s*$")
  word = (word or ""):lower()
  if word == "" then Win.toggle() return end
  local env = Win.env()
  local st = Win.state
  if word == "zone" then
    local key
    if more ~= "" and isTable(NS.Model) and isFn(NS.Model.findZone) then
      local ok, k = pcall(NS.Model.findZone, more, env)
      if ok then key = k end
    end
    if more ~= "" and not key then say("no zone called \"" .. more .. "\" (or several: type more of the name).") return end
    -- a closed window opens on what was asked, from a fresh state (Win.openOn, review S1 / S2)
    if not windowShown() then Win.openOn(key and { zone = key } or {}) return end
    if key then st:setZone(key, "pick") else st.zone, st.picked = false, false end
  elseif word == "quest" then
    local id = tonumber(more)
    local q = id and NS.QuestSheet.quest(id, env) or nil
    if not q then say("look quest <id>: a quest id of Candle's data.") return end
    if not windowShown() then Win.openOn({ quest = id }) return end
    st:openQuest(id, q.home)
  elseif word == "find" then
    if not windowShown() then Win.openOn({ find = more }) return end
    Win.setFind(more)
    return
  elseif word == "more" then
    Win.setMore(more == "" and not Win.more() or more:lower() == "on")
  elseif word == "print" then
    for _, line in ipairs(Win.lines()) do say(line) end
    return
  elseif word == "marks" then
    return Win.marksCommand(more)
  elseif word == "view" then
    -- wave C: a view of the window by its key (/candle view lists them)
    local key
    for _, v in ipairs(isFn(Win.views) and Win.views() or {}) do if v.key:lower() == more:lower() then key = v.key end end
    if not key then say("look view <key>: a view of the window (/candle view lists them).") return end
    Win.showView(key)                 -- with the window closed it opens on that view
    return
  else
    say("/candle or /candle look (open or close), look zone <name>, look quest <id>, look find <text>, look more [on | off],"
      .. " look view <key>, look print. /candle marks art | glyph,"
      .. " /candle keys quest | map | both | off, /candle view (the window's views).")
    return
  end
  if windowShown() then Win.paint() else Win.toggle(true) end   -- (look more: a setting; the open is fresh)
end

function Win.marksCommand(rest)
  local k = (type(rest) == "string" and rest or ""):match("^%s*(%S*)")
  if k == "" then say("marks: " .. Skin().marksMode() .. " (/candle marks art | glyph).") return end
  if not Skin().setMarksMode(k) then say("/candle marks art | glyph") return end
  say("marks: " .. Skin().marksMode() .. ".")
  if windowShown() then Win.paint() end
end

---------------------------------------------------------------------------------------------------------------
-- The ways in: /candle (Core.lua calls NS.toggleWindow), the key binding (Bindings.xml), the game's map and quest
-- log keys while switched on, the default (Keys.lua: Window.openHere to open, NS.toggleWindow to close), the addon
-- compartment (the .toc's AddonCompartmentFunc). The game looks the globals below up by name.
---------------------------------------------------------------------------------------------------------------

NS.toggleWindow = function() return Win.toggle() end
BINDING_HEADER_KOBOLDSCANDLE = "Kobold's Candle"
BINDING_NAME_KOBOLDSCANDLE_TOGGLE = "Open or close Candle"
function KoboldsCandle_Toggle() Win.toggle() end
function KoboldsCandle_OnCompartmentClick() Win.toggle() end

-- /candle hub on | off (slice S01a, 2026-12-13; notes/hub-seams.md): the one window's new layout, switched at run time,
-- also with the window open (Hub.set tells "where"; the window re-applies its layout). On is the default since M1-081
-- (2026-12-20: nothing saved is on); off saves the old layout, which stays in the code until M1-082.
function Win.hubCommand(rest)
  -- /candle hub figures on | off: the monsters' figures on the Monsters tab under the map (HubTabMonsters.lua)
  local fw, frest = (type(rest) == "string" and rest or ""):match("^%s*(%a+)%s*(.-)%s*$")
  if fw and fw:lower() == "figures" then
    local M = NS.HubTabMonsters
    if not (isTable(M) and isFn(M.figuresCommand)) then say("hub figures: the Monsters tab is not loaded.") return nil end
    local ok, text = pcall(M.figuresCommand, frest)
    say(ok and text or ("hub figures: " .. tostring(text)))
    return ok and M.figuresOn() or nil
  end
  -- /candle hub suggest: one line on the search suggestions' state (a read-out for the owner; changes nothing)
  if fw and fw:lower() == "suggest" then
    local S = NS.HubSuggest
    local ok, text = pcall(function() return (isTable(S) and isFn(S.debug)) and S.debug() or "hub suggest: not loaded." end)
    say(ok and tostring(text) or ("hub suggest: " .. tostring(text)))
    return nil
  end
  -- /candle hub find: one line on the tab search boxes' keyboard guards (a read-out for the owner; changes nothing)
  if fw and fw:lower() == "find" then
    local S = NS.HubShelf
    local ok, text = pcall(function() return (isTable(S) and isFn(S.findReport)) and S.findReport() or "hub find: not loaded." end)
    say(ok and tostring(text) or ("hub find: " .. tostring(text)))
    return nil
  end
  -- /candle hub link: one line on the last shift-click chat link (a read-out for the owner; changes nothing)
  if fw and fw:lower() == "link" then
    local G = NS.Game
    local ok, text = pcall(function() return (isTable(G) and isFn(G.chatLinkDebug)) and G.chatLinkDebug() or "hub link: not loaded." end)
    say(ok and tostring(text) or ("hub link: " .. tostring(text)))
    return nil
  end
  local H = NS.Hub
  if not (isTable(H) and isFn(H.set) and isFn(H.on)) then say("hub: the new layout is not loaded (Hub.lua).") return nil end
  local v = (type(rest) == "string" and rest or ""):lower():match("^%s*(%a*)")
  if v ~= "on" and v ~= "off" then
    say("hub: the new layout is " .. (H.on() and "on" or "off") .. " (/candle hub on | off).")
    return H.on()
  end
  local on = H.set(v == "on")
  say("hub: the new layout is " .. (on and "on" or "off") .. ".")
  return on
end

if isFn(NS.command) then
  NS.command("hub", function(rest) Win.hubCommand(rest) end, "hub on | off: the window's new layout (on, the default) or the old one (off); hub figures on | off: monster figures under the map")
  NS.command("look", function(rest) return Win.command(rest) end,
    "look zone <name> | quest <id> | find <text> | view <key> | more [on|off] | print: the window (/candle alone opens it)")
  NS.command("marks", function(rest) Win.marksCommand(rest) end, "marks art | glyph: the game's art or glyphs of ours")
  -- /candle fade: the window see-through while the character moves (Window.lua, "The fade"; notes/window.md)
  NS.command("fade", function(rest) Win.fadeCommand(rest) end,
    "fade on | off | 10..90 | marks on | off: the window fades to that much of full while you move, its marks kept bright")
end

-- -> on, strength after the command; with no word: one line on the state and how moving is read
function Win.fadeCommand(rest)
  local F = NS.State.fade
  local text = type(rest) == "string" and rest or ""
  if text:match("^%s*$") then
    local on, n, marks = Win.fadeSetting()
    local L = Win.fadeLog or {}
    local lift = Win.fadeLift or {}
    local way = tostring(lift.way)
    local can = nil
    if isFn(Win.fadeCanLift) then can = Win.fadeCanLift() end
    if can == false then way = "even (the client lacks SetIgnoreParentAlpha)"
    elseif not marks then way = "even (the switch is off)"
    elseif can == true then way = "SetIgnoreParentAlpha" end
    say("fade: " .. (on and "on" or "off") .. ", " .. n .. "% of full while you move, marks kept bright "
      .. (marks and "on" or "off") .. " (/candle fade on | off | " .. F.MIN .. ".." .. F.MAX .. " | marks on | off). "
      .. "Moving read by: " .. tostring(L.how) .. "; marks: " .. way .. ".")
    return on, n
  end
  local what, v = F.word(text)
  if what == "on" then Win.setFade(v, nil)
  elseif what == "strength" then Win.setFade(true, v)
  elseif what == "marks" then
    Win.setFade(nil, nil, v)
    say("fade: marks kept bright while see-through " .. (v and "on" or "off") .. ".")
  else say("fade: " .. tostring(v) .. ".") return Win.fadeSetting() end
  local on, n = Win.fadeSetting()
  say("fade: " .. (on and ("on, " .. n .. "% of full while you move") or "off") .. ".")
  if isTable(NS.Settings) and isFn(NS.Settings.shown) and isFn(NS.Settings.paint) then
    local okS, s = pcall(NS.Settings.shown)
    if okS and s then pcall(NS.Settings.paint) end
  end
  return on, n
end
