-- Moved.lua: carries a player's saved data over from the old spelling of the name (the addon was KeboldsShiny,
-- its table KeboldsShinyDB, until 2026-12-13) to KoboldsShinyDB. First in the .toc. The .toc declares both
-- variables, so the game loads the old one from a saved file copied to the new name (README, "Coming from Kebold's
-- Shiny"). Rules (ticket M1-054): move the old table only when the new one is missing or empty; clear the old
-- global only after a successful move; when both hold data keep the new, leave the old untouched and say so once
-- in chat; every later login finds nothing to do. Also says once when the old-spelt folder is loaded too. Then drops
-- the saved keys nothing uses any more (KoboldsShiny_DropUnused, ticket M1-055).
local OLD, NEW = "KeboldsShinyDB", "KoboldsShinyDB"
local OLD_FOLDER = "KeboldsShiny"

-- A table that holds data: anything but empty tables and a version number "v" (the shapes code makes up front).
local function holdsData(t)
  if type(t) ~= "table" then return false end
  for k, v in pairs(t) do
    if type(v) == "table" then
      if holdsData(v) then return true end
    elseif k ~= "v" then
      return true
    end
  end
  return false
end
local function isEmpty(t) return not holdsData(t) end

-- One carry-over. env: the global table (the tests pass their own). -> "moved" | "kept-both" | "nothing" | "failed"
function KoboldsShiny_CarryOver(env, say)
  env = env or _G
  local old, new = env[OLD], env[NEW]
  if isEmpty(old) then return "nothing" end
  if not isEmpty(new) then
    if say then
      say("Kobold's Shiny: your saved data is there under both the old name (KeboldsShinyDB) and the new one. "
        .. "The new one is used; the old one is left untouched in the saved file.")
    end
    return "kept-both"
  end
  local ok = pcall(function()
    if type(new) == "table" then
      for k in pairs(new) do new[k] = nil end
      for k, v in pairs(old) do new[k] = v end      -- keep the table others may already hold
    else
      env[NEW] = old
    end
  end)
  if not ok or isEmpty(env[NEW]) then return "failed" end
  env[OLD] = nil
  return "moved"
end

-- Saved keys that nothing writes or reads any more (ticket M1-055: the debug logs, the survey, the collector's chat
-- switch). Dropped from KoboldsShinyDB at load, after the carry-over, so old data carried over is cleaned too; the
-- old table left untouched when both hold data stays untouched. Never a key a feature uses.
local UNUSED = {
  { "debug" },             -- /koboldscan debug
  { "quickLog" },          -- the quick scan's log
  { "salesLog" },          -- the sales tracking's log (/koboldsales log)
  { "survey" },            -- /koboldsurvey
  { "de", "debug" },       -- the disenchant watcher's log (/koboldde debug)
  { "collect", "chat" },   -- /koboldcollect chat on
}

-- env: the global table (the tests pass their own). -> how many keys were dropped
function KoboldsShiny_DropUnused(env)
  env = env or _G
  local db = env[NEW]
  if type(db) ~= "table" then return 0 end
  local n = 0
  for _, path in ipairs(UNUSED) do
    local t = db
    for i = 1, #path - 1 do t = type(t) == "table" and t[path[i]] or nil end
    if type(t) == "table" and t[path[#path]] ~= nil then
      t[path[#path]] = nil
      n = n + 1
    end
  end
  return n
end

local function oldFolderLoaded()
  local f = (type(C_AddOns) == "table" and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if type(f) ~= "function" then return false end
  local ok, loaded = pcall(f, OLD_FOLDER)
  return ok and loaded and true or false
end

local function say(text)
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage(text) else print(text) end
end

-- The game calls these two by name (Bindings.xml, the .toc's AddonCompartmentFunc) even when Shiny is paused and
-- LedgerEntry.lua stopped early. Until LedgerEntry.lua replaces them they say why the window cannot open, never
-- an error. The binding's labels are set here for the same reason (LedgerEntry.lua sets the same text).
BINDING_HEADER_KOBOLDSSHINY = "Kobold's Shiny"
BINDING_NAME_KEBOLDSSHINY_TOGGLE = "Open or close Kobold"
BINDING_NAME_KOBOLDSSHINY_BUYNEXT = "Buy the next disenchant deal (auction house)"
function KoboldsShiny_BuyNext() end   -- LedgerMarket.lua replaces it; a paused Shiny buys nothing
local function cannotOpen()
  say(KoboldsShinyDataError or "Kobold's Shiny did not finish loading, so its window cannot open. Restart the game.")
end
KoboldsShiny_Toggle = cannotOpen
KoboldsShiny_OnCompartmentClick = cannotOpen

if type(CreateFrame) == "function" then
  local frame = CreateFrame("Frame")
  local warned = false
  frame:RegisterEvent("ADDON_LOADED")
  frame:RegisterEvent("PLAYER_LOGIN")
  frame:SetScript("OnEvent", function(_, event, name)
    if KoboldsShinyDataError then
      if event == "PLAYER_LOGIN" and not warned then
        warned = true
        say(KoboldsShinyDataError)
      end
      return
    end
    if event == "ADDON_LOADED" and name == "KoboldsShiny" then
      KoboldsShiny_CarryOver(_G, say)
      pcall(KoboldsShiny_DropUnused, _G)
    elseif event == "PLAYER_LOGIN" and not warned and oldFolderLoaded() then
      warned = true
      say("Kobold's Shiny: the old folder Interface\\AddOns\\KeboldsShiny is loaded too. Quit the game and delete it "
        .. "(your data has moved to the new name).")
    end
  end)
end
