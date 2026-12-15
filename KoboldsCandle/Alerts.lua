-- Kobold's Candle: the one alert (PLAN.md M4, section 8 item 7). On PLAYER_LEVEL_UP, one chat line:
--   "Level 27: 5 more quests open to you (/candle)"
-- said only when the number is above 0 and the "Level-up line" setting (settings.levelUpLine, default on) is on.
-- Nothing is said on a turn in. The number is worked out a slice at a time (200 quests a frame, NS.Now.opened), so
-- the level-up frame does not stall.

KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Alerts = { BUDGET = 200, slices = 0, most = 0 }
NS.Alerts = Alerts

local function settings()
  if type(NS.settings) == "function" then
    local ok, s = pcall(NS.settings)
    if ok and type(s) == "table" then return s end
  end
  return {}
end
function Alerts.on()
  local S = settings()
  if type(NS.rdBool) == "function" then return NS.rdBool(S, "levelUpLine", true) end
  return S.levelUpLine ~= false
end
-- the switch (the settings panel's row): saved under the same key Alerts.on() reads; -> the value now read
function Alerts.set(on)
  local S = settings()
  S.levelUpLine = on == true
  return Alerts.on()
end

-- The line itself.
function Alerts.line(level, n)
  return "Level " .. tostring(level) .. ": " .. tostring(n) .. " more " .. (n == 1 and "quest" or "quests")
    .. " open to you (/candle)"
end

local function say(text)
  if type(NS.print) == "function" then return NS.print(text) end
  if type(print) == "function" then print(text) end
end

local driver = false
local function nextFrame(fn)
  if type(NS.after) == "function" and NS.after(0, fn) then return true end
  if driver == false and type(CreateFrame) == "function" then
    local ok, f = pcall(CreateFrame, "Frame")
    driver = ok and type(f) == "table" and f or nil
  end
  if driver then
    driver:SetScript("OnUpdate", function(self)
      self:SetScript("OnUpdate", nil)
      fn()
    end)
    return true
  end
  return false
end

local function envNow()
  if type(NS.env) ~= "function" then return nil end
  local ok, e = pcall(NS.env)        -- always the character playing, whichever one the window shows
  if ok and type(e) == "table" then return e end
  return nil
end

local lastLevel = nil   -- the level last seen, so a jump of two levels counts from the right one
local run = 0           -- each level-up starts a new count; an older one still running stops

-- Works out and says the line for a new level. Returns true when a count was started.
function Alerts.levelUp(level)
  level = tonumber(level)
  local base = envNow()
  if not level or not base or not (NS.Now and NS.Rules and NS.DB) then return false end
  local from = (lastLevel and lastLevel < level) and lastLevel or (level - 1)
  lastLevel = level
  if not Alerts.on() then return false end
  run = run + 1
  local mine = run
  local before, after = NS.Now.levelEnv(base, from), NS.Now.levelEnv(base, level)
  local acc, start = nil, 1
  Alerts.slices, Alerts.most = 0, 0
  local function finish(n)
    Alerts.last = { level = level, from = from, n = n }
    if n > 0 and Alerts.on() then say(Alerts.line(level, n)) end
  end
  local function step()
    if mine ~= run then return end
    local judged0 = acc and acc.judged or 0
    local n, nxt
    n, nxt, acc = NS.Now.opened(before, after, start, Alerts.BUDGET, acc)
    Alerts.slices = Alerts.slices + 1
    local judged = acc.judged - judged0
    if judged > Alerts.most then Alerts.most = judged end
    if nxt then
      start = nxt
      if not nextFrame(step) then
        local m = NS.Now.opened(before, after, start, nil, acc)
        finish(m)
      end
    else
      finish(n)
    end
  end
  if not nextFrame(step) then
    finish((NS.Now.opened(before, after)))
  end
  return true
end

local function remember()
  local e = envNow()
  if e and type(e.level) == "number" then lastLevel = e.level end
end

if type(NS.on) == "function" then
  NS.on("PLAYER_LEVEL_UP", function(_, level) Alerts.levelUp(level) end)
  NS.on("PLAYER_ENTERING_WORLD", function() remember() end)
end
