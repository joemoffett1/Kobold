-- Kobold's Candle: the ways into the window (notes/window.md section 11): /candle and /candle look ..., /candle marks,
-- the minimap button, the key binding and the addon compartment. Moved out of Window.lua on 2026-11-19 (W1, the
-- review's seam 5); the behaviour is unchanged. The game's map and quest log keys are a way in too when the player
-- switches them on: Keys.lua (/candle keys). The icon sheet (/candle icons) and /candle look parts were removed on
-- 2026-12-13 (M1-055).
--
--   NS.Window.command(rest)         /candle look ...
--   NS.Window.marksCommand(rest)    /candle marks art | glyph
--   NS.Window.minimapButton(), NS.Window.setMinimap(on)

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS
local Win = NS.Window or {}
NS.Window = Win

local type, pairs, ipairs, pcall, tostring, tonumber = type, pairs, ipairs, pcall, tostring, tonumber
local floor = math.floor

local function isTable(x) return type(x) == "table" end
local function isFn(x) return type(x) == "function" end
local function Skin() return NS.Skin end
local function call(o, m, ...) return NS.Skin.call(o, m, ...) end
local function say(text) if isFn(NS.print) then NS.print(text) end end
local function tip(owner, lines) pcall(Skin().tipShow, owner, lines) end
local function untip() pcall(Skin().tipHide) end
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
      .. " /candle minimap on | off, /candle keys quest | map | both | off, /candle view (the window's views).")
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
-- log keys when switched on (Keys.lua: Window.openHere to open, NS.toggleWindow to close), the addon compartment
-- (the .toc's AddonCompartmentFunc) and a minimap button (left click opens or closes, drag moves it round the
-- minimap). The game looks the globals below up by name.
---------------------------------------------------------------------------------------------------------------

NS.toggleWindow = function() return Win.toggle() end
BINDING_HEADER_KOBOLDSCANDLE = "Kobold's Candle"
BINDING_NAME_KOBOLDSCANDLE_TOGGLE = "Open or close Candle"
function KoboldsCandle_Toggle() Win.toggle() end
function KoboldsCandle_OnCompartmentClick() Win.toggle() end

-- The minimap button's picture: the Holy Candle's icon (an item of the original game). NOT seen on Forever: a
-- missing texture file draws as a green square (/candle minimap off hides the button).
Win.MINIMAP_ICON = "Interface\\Icons\\INV_Misc_Candle_03"
local function minimapSettings()
  local s = Skin().settings()
  local m
  if isFn(NS.rdObj) then m = NS.rdObj(s, "minimap") else
    if not isTable(s.minimap) then s.minimap = {} end
    m = s.minimap
  end
  local angle = isFn(NS.rdNum) and NS.rdNum(m, "angle", 215, -720, 720) or (type(m.angle) == "number" and m.angle or 215)
  local hide = isFn(NS.rdBool) and NS.rdBool(m, "hide", false) or m.hide == true
  return m, angle, hide
end
local mm
local function placeMinimap()
  local _, angle = minimapSettings()
  local okW, mw = call(Minimap, "GetWidth")
  local radius = ((okW and tonumber(mw)) or 140) / 2 + 6
  if radius < 40 then radius = 76 end
  local a = math.rad(angle)
  call(mm, "ClearAllPoints")
  call(mm, "SetPoint", "CENTER", Minimap, "CENTER", math.cos(a) * radius, math.sin(a) * radius)
end
function Win.minimapButton()
  if mm or not isTable(rawget(_G, "Minimap")) or not isFn(CreateFrame) then return mm end
  local ok, b = pcall(CreateFrame, "Button", "KoboldsCandleMinimapButton", Minimap)
  if not ok or not isTable(b) then return nil end
  mm = b
  call(mm, "SetSize", 31, 31)
  call(mm, "SetFrameStrata", "MEDIUM")
  call(mm, "SetFrameLevel", 8)
  call(mm, "RegisterForClicks", "LeftButtonUp")
  call(mm, "RegisterForDrag", "LeftButton")
  local icon = mm:CreateTexture(nil, "BACKGROUND")
  call(icon, "SetTexture", Win.MINIMAP_ICON)
  call(icon, "SetSize", 20, 20)
  call(icon, "SetPoint", "TOPLEFT", mm, "TOPLEFT", 7, -5)
  local border = mm:CreateTexture(nil, "OVERLAY")
  call(border, "SetTexture", "Interface\\Minimap\\MiniMap-TrackingBorder")
  call(border, "SetSize", 53, 53)
  call(border, "SetPoint", "TOPLEFT", mm, "TOPLEFT", 0, 0)
  call(mm, "SetHighlightTexture", "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  if isFn(mm.SetScript) then
    mm:SetScript("OnClick", function() Win.toggle() end)
    mm:SetScript("OnDragStart", function(me)
      me:SetScript("OnUpdate", function()
        -- both of GetCenter's values (Skin.call gives back only one: review WN4, the angle was read against y = 0)
        local MM = rawget(_G, "Minimap")
        if not (isTable(MM) and isFn(MM.GetCenter)) then return end
        local okC, mx, my = pcall(MM.GetCenter, MM)
        local cur = rawget(_G, "GetCursorPosition")
        if not (okC and tonumber(mx) and tonumber(my) and isFn(cur)) then return end
        local okP, px, py = pcall(cur)
        if not (okP and tonumber(px) and tonumber(py)) then return end
        local scale = 1
        if isFn(MM.GetEffectiveScale) then
          local okS, sc = pcall(MM.GetEffectiveScale, MM)
          if okS and tonumber(sc) and tonumber(sc) > 0 then scale = tonumber(sc) end
        end
        local m = minimapSettings()
        m.angle = math.deg(math.atan2(tonumber(py) / scale - tonumber(my), tonumber(px) / scale - tonumber(mx))) % 360
        placeMinimap()
      end)
    end)
    mm:SetScript("OnDragStop", function(me) me:SetScript("OnUpdate", nil) end)
    mm:SetScript("OnEnter", function(me)
      tip(me, { { text = "Kobold's Candle" }, { text = "Click: open or close. Drag: move round the minimap.", colour = { 0.7, 0.7, 0.7 } } })
    end)
    mm:SetScript("OnLeave", function() untip() end)
  end
  placeMinimap()
  return mm
end
-- Shows (true) or hides (false) the minimap button and saves the choice.
function Win.setMinimap(on)
  local m = minimapSettings()
  m.hide = (not on) or nil
  if on then Win.minimapButton() end
  if mm then call(mm, on and "Show" or "Hide") end
  return on and true or false
end
if isFn(NS.on) then
  pcall(NS.on, "PLAYER_LOGIN", function()
    local _, _, hide = minimapSettings()
    if not hide then pcall(Win.minimapButton) end
  end)
end

-- /candle hub on | off (slice S01a, 2026-12-13; notes/hub-seams.md): the one window's new layout, switched at run time,
-- also with the window open (Hub.set tells "where"; the window re-applies its layout). Off is the default and today's
-- window. NOT SEEN IN GAME.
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
  NS.command("hub", function(rest) Win.hubCommand(rest) end, "hub on | off: the one window's new layout (not finished); hub figures on | off: monster figures under the map")
  NS.command("look", function(rest) return Win.command(rest) end,
    "look zone <name> | quest <id> | find <text> | view <key> | more [on|off] | print: the window (/candle alone opens it)")
  NS.command("marks", function(rest) Win.marksCommand(rest) end, "marks art | glyph: the game's art or glyphs of ours")
  NS.command("minimap", function(rest)
    -- /candle minimap marks ... is the minimap MARKS' command (MiniMarks.lua, also /candle mini)
    if tostring(rest):lower():match("^%s*marks") and type(NS.MiniMarks) == "table" and type(NS.MiniMarks.command) == "function" then
      NS.MiniMarks.command(rest)
      return
    end
    local v = (type(rest) == "string" and rest or ""):lower():match("^%s*(%a*)")
    if v ~= "on" and v ~= "off" then
      local _, _, hide = minimapSettings()
      say("minimap button: " .. (hide and "off" or "on") .. " (/candle minimap on | off).")
      return
    end
    Win.setMinimap(v == "on")
    say("minimap button: " .. v .. ".")
  end, "minimap on | off: the minimap button")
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
