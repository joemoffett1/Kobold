-- Kobold's Candle: quest XP by player level (PLAN.md 4.2). Logic layer: plain Lua 5.1, no game call.
KoboldsCandleNS = KoboldsCandleNS or {}
local NS = KoboldsCandleNS

local Xp = {}
NS.Xp = Xp

local floor = math.floor

-- Forever's falloff (percent of the full XP by how many levels the player is above the quest), MEASURED from the
-- game on 2026-11-16 (U8): the first /candle mine, a level 36 character, the game's own reward XP for 2,173 quests
-- below it. 100 % up to 5 levels above, 80 at 6, 60 at 7, then 50 for every difference from 8 to 35. With the
-- rounding below it reproduces all 1,789 readings whose full XP comes from player traces. (The original game went
-- on down to 40, 20 and 10 %.) A factor not in CONFIRMED is shown as an estimate.
--
-- A quest's `xp` is its BASE figure, which the game never shows as it is: the game rounds the base for the full
-- amount too. Second sweep, 2026-11-17, a level 1 character: for all 2,006 quests below level 36 whose base comes
-- from player traces, round(base) is the full XP the game answered at level 1 and round(floor(base x factor)) is
-- what it answered at level 36 (People's Militia: base 910, the game shows 900 in full and 460 at half; from 900
-- the half would be 450). So the base is kept in the data and every figure shown is rounded here. Where only the
-- game's rounded full figure is known the base is that figure, and a reduced amount can be one rounding step off.
Xp.FALLOFF = { [6] = 80, [7] = 60, [8] = 50 }
Xp.FULL_UPTO = 5       -- up to quest level + 5: 100 %
Xp.LAST = 8            -- from quest level + 8: the last factor
Xp.CONFIRMED = { [6] = true, [7] = true, [8] = true }   -- [difference] = true once measured in the game
Xp.MAX_LEVEL = 60      -- PLAN 3.3: env.level is 1..60; no XP is gained at the cap

-- The original game's server rounding (cmangos). Confirmed for Forever by the same 1,789 readings, on the product
-- rounded DOWN to a whole number first (rounding it up, as the original server does, misses 135 of them).
function Xp.round(x)
  if x <= 100 then return 5 * floor((x + 2) / 5) end
  if x <= 500 then return 10 * floor((x + 5) / 10) end
  if x <= 1000 then return 25 * floor((x + 12) / 25) end
  return 50 * floor((x + 25) / 50)
end

-- Percent for a level difference, and whether that factor has been confirmed.
function Xp.factor(diff)
  if diff <= Xp.FULL_UPTO then return 100, true end
  if diff > Xp.LAST then diff = Xp.LAST end
  local pct = Xp.FALLOFF[diff]
  if not pct then
    -- a hole in a replaced table: take the nearest smaller difference that has a factor
    local d = diff
    while d > Xp.FULL_UPTO and not Xp.FALLOFF[d] do d = d - 1 end
    pct = Xp.FALLOFF[d] or 100
    return pct, false
  end
  return pct, Xp.CONFIRMED[diff] == true
end

local function known(q)
  return q and type(q.xp) == "number" and type(q.level) == "number" and q.level > 0
end
Xp.known = known

-- The full amount as the game shows it (q.xp is the base it is rounded from), or nil when not known.
function Xp.full(q)
  if not known(q) then return nil end
  return Xp.round(q.xp)
end

-- Xp.at(q, playerLevel) -> xp, estimate, note
--   xp nil = not known (scaling quest, no XP entry, or no player level). At the cap: 0, false, "max".
function Xp.at(q, playerLevel)
  if not known(q) then return nil, false, "unknown" end
  if type(playerLevel) ~= "number" then return nil, false, "nolevel" end
  if playerLevel >= Xp.MAX_LEVEL then return 0, false, "max" end
  local pct, sure = Xp.factor(playerLevel - q.level)
  if pct == 100 then return Xp.round(q.xp), false end
  -- down to a whole number after the factor (measured: see FALLOFF), then the rounding
  local x = floor(q.xp * pct / 100)
  return Xp.round(x), not sure
end

-- Xp.brackets(q) -> { {from, to, xp, estimate}, ... } covering levels 1 to MAX_LEVEL - 1, or nil.
function Xp.brackets(q)
  if not known(q) then return nil end
  local top = Xp.MAX_LEVEL - 1
  local out = {}
  local fullTo = q.level + Xp.FULL_UPTO
  if fullTo > top then fullTo = top end
  out[1] = { 1, fullTo, Xp.round(q.xp), false }
  local lv = fullTo + 1
  while lv <= top do
    local diff = lv - q.level
    local to = lv
    if diff >= Xp.LAST then to = top end
    local x, est = Xp.at(q, lv)
    out[#out + 1] = { lv, to, x, est }
    lv = to + 1
  end
  return out
end

-- 2450 -> "2,450"
function Xp.num(n)
  if type(n) ~= "number" then return "?" end
  local s = tostring(floor(n))
  local neg = s:sub(1, 1) == "-"
  if neg then s = s:sub(2) end
  local out = s
  while true do
    local a, b = out:match("^(%d+)(%d%d%d)")
    if not a then break end
    out = out:gsub("^(%d+)(%d%d%d)", "%1,%2")
  end
  return (neg and "-" or "") .. out
end

Xp.SEP = " \194\183 "   -- " · "

-- The details pane's one line: "2,450 to level 35 · ~1,950 at 36 · ... · ~250 from 40"
function Xp.line(q)
  local b = Xp.brackets(q)
  if not b then return "XP not known" end
  local parts = {}
  for i, r in ipairs(b) do
    local mark = r[4] and "~" or ""
    local where
    if i == 1 then where = "to level " .. r[2]
    elseif r[1] == r[2] then where = "at " .. r[1]
    else where = "from " .. r[1] end
    parts[#parts + 1] = mark .. Xp.num(r[3]) .. " " .. where
  end
  return table.concat(parts, Xp.SEP)
end

-- A short text for a player level: "1,950 XP", "~975 XP", "no XP at level 60", "XP not known".
function Xp.text(q, playerLevel)
  local x, est, note = Xp.at(q, playerLevel)
  if note == "max" then return "no XP at level " .. Xp.MAX_LEVEL end
  if x == nil then return "XP not known" end
  return (est and "~" or "") .. Xp.num(x) .. " XP"
end
