-- Xp: brackets and rounding for player levels 1 to 60, the fixture line of PLAN 4.2.
-- Run: luajit tests/lua/xp_test.lua KoboldsCandle
local here = (arg and arg[0] or ""):match("^(.*)[/\\]") or "tests/lua"
local F = dofile(here .. "/fixtures_logic.lua")
local NS = F.load(F.dir(), { "Xp" }, true)        -- Xp alone, with no DB at all
local X = NS.Xp
local check, eq = F.check, F.eq

local q30 = { id = 2, level = 30, minLevel = 20, xp = 2450 }

-- the fixture line of PLAN 4.2
eq(X.line(q30), "2,450 to level 35 \194\183 1,950 at 36 \194\183 1,450 at 37 \194\183 1,250 from 38",
   "PLAN 4.2 fixture line")

-- before rounding: 1960, 1470, 1225 (Forever's measured factors 80, 60, 50; the product rounded down first)
eq(math.floor(2450 * 80 / 100), 1960, "80% before rounding")
eq(X.round(1960), 1950, "round 1960"); eq(X.round(1470), 1450, "round 1470"); eq(X.round(1225), 1250, "round 1225")
eq(X.round(980), 975, "round 980"); eq(X.round(490), 490, "round 490"); eq(X.round(245), 250, "round 245")
-- readings of the first sweep (level 36 character): full XP -> what the game answered
eq(X.at({ level = 8, xp = 175 }, 36), 85, "175 at 28 levels above: 85 (87.5 down to 87, then to the nearest 5)")
eq(X.at({ level = 22, xp = 1300 }, 36), 650, "1,300 at 14 above: 650")
eq(X.at({ level = 21, xp = 1650 }, 36), 825, "1,650 at 15 above: 825")
eq(X.at({ level = 23, xp = 2300 }, 36), 1150, "2,300 at 13 above: 1,150")
eq(X.at({ level = 12, xp = 910 }, 36), 460, "910 at 24 above: 460")

-- rounding bands and their edges (whole-number arithmetic)
eq(X.round(0), 0, "0"); eq(X.round(2), 0, "2 -> 0"); eq(X.round(3), 5, "3 -> 5"); eq(X.round(97), 95, "97 -> 95")
eq(X.round(98), 100, "98 -> 100"); eq(X.round(100), 100, "100"); eq(X.round(101), 100, "101 -> 100 (tens)")
eq(X.round(104), 100, "104 -> 100"); eq(X.round(105), 110, "105 -> 110"); eq(X.round(500), 500, "500")
eq(X.round(501), 500, "501 -> 500 (25s)"); eq(X.round(512), 500, "512 -> 500"); eq(X.round(513), 525, "513 -> 525")
eq(X.round(1000), 1000, "1000"); eq(X.round(1001), 1000, "1001 -> 1000 (50s)"); eq(X.round(1024), 1000, "1024")
eq(X.round(1025), 1050, "1025 -> 1050")
for x = 0, 3000 do
  local r = X.round(x)
  if r ~= math.floor(r) then F.check(false, "round " .. x .. " whole") end
  local step = x <= 100 and 5 or (x <= 500 and 10 or (x <= 1000 and 25 or 50))
  if r % step ~= 0 or math.abs(r - x) > step / 2 then F.check(false, "round " .. x .. " -> " .. r) end
end
F.pass = F.pass + 1

-- every player level 1 to 60 for the level 30 quest
local want = {}
for lv = 1, 35 do want[lv] = 2450 end
want[36], want[37] = 1950, 1450
for lv = 38, 59 do want[lv] = 1250 end
for lv = 1, 60 do
  local x, est, note = X.at(q30, lv)
  if lv == 60 then
    eq(x, 0, "level 60 gains no XP"); eq(note, "max", "level 60 note")
  else
    eq(x, want[lv], "XP at level " .. lv)
    eq(est, false, "measured factor, no estimate flag at level " .. lv)
  end
end
eq(X.text(q30, 60), "no XP at level 60", "text at 60")
eq(X.text(q30, 30), "2,450 XP", "text full")
eq(X.text(q30, 37), "1,450 XP", "text at a measured factor")

-- every quest level 1 to 60 against every player level 1 to 60: the factor table, down to whole, then rounding
local pct = { [6] = 80, [7] = 60 }
local bad = 0
for ql = 1, 60 do
  local q = { level = ql, xp = 37 * ql + 13 }
  for pl = 1, 59 do
    local d = pl - ql
    local w
    if d <= 5 then w = X.round(q.xp)      -- the full amount is rounded too: q.xp is the base
    else
      local p = pct[d] or 50
      w = X.round(math.floor(q.xp * p / 100))
    end
    if X.at(q, pl) ~= w then bad = bad + 1 end
  end
  local b = X.brackets(q)
  -- brackets cover 1..59 without gaps or overlaps
  local nextFrom = 1
  for _, r in ipairs(b) do
    if r[1] ~= nextFrom or r[2] < r[1] then bad = bad + 1 end
    if X.at(q, r[1]) ~= r[3] or X.at(q, r[2]) ~= r[3] then bad = bad + 1 end
    nextFrom = r[2] + 1
  end
  if nextFrom ~= 60 then bad = bad + 1 end
end
eq(bad, 0, "all quest levels x player levels, brackets cover 1-59")

-- q.xp is the BASE; the game shows it rounded, in full and after the falloff (second sweep, 2026-11-17: the game's
-- own answers to a level 1 and a level 36 character, with the base from player traces)
local militia = { level = 12, xp = 910 }
eq(X.at(militia, 1), 900, "The People's Militia, base 910: 900 in full")
eq(X.at(militia, 17), 900, "... up to 5 levels above")
eq(X.at(militia, 36), 460, "... 460 at half (from 900 it would be 450)")
eq(X.brackets(militia)[1][3], 900, "... and the first bracket is the rounded figure")
eq(X.line(militia):match("^[%d,]+"), "900", "... also in the line")
eq(X.text(militia, 12), "900 XP", "... and in the short text")
eq(X.full(militia), 900, "Xp.full is the figure the game shows")
eq(X.full({ level = -1, xp = 910 }), nil, "Xp.full of a scaling quest: not known")
eq(X.at({ level = 5, xp = 335 }, 1), 340, "Bounty on Garrick Padfoot, base 335: 340 in full")
eq(X.at({ level = 5, xp = 335 }, 36), 170, "... 170 at half")
eq(X.at({ level = 10, xp = 840 }, 1), 850, "Riverpaw Gnoll Bounty, base 840: 850 in full")
eq(X.at({ level = 10, xp = 840 }, 36), 420, "... 420 at half (from 850 it would be 430)")
eq(X.at({ level = 12, xp = 980 }, 1), 975, "base 980: 975 in full")
eq(X.at({ level = 30, xp = 2450 }, 30), 2450, "a base that is already a round figure is shown as it is")

-- high quests: brackets cut at 59
local b55 = X.brackets({ level = 55, xp = 6000 })
eq(#b55, 1, "level 55: one bracket")
eq(b55[1][2], 59, "level 55: full to 59")
eq(X.line({ level = 55, xp = 6000 }), "6,000 to level 59", "level 55 line")
local b50 = X.brackets({ level = 50, xp = 6000 })
eq(#b50, 4, "level 50: full, 56, 57, 58 to 59")
eq(b50[4][1], 58, "level 50: last bracket from 58")
local S = X.SEP
eq(X.line({ level = 50, xp = 6000 }), "6,000 to level 55" .. S .. "4,800 at 56" .. S .. "3,600 at 57" .. S .. "3,000 from 58",
   "level 50 line")
local b1 = X.brackets({ level = 1, xp = 40 })
eq(b1[#b1][1], 9, "level 1 quest: 50 percent from 9")
eq(b1[#b1][3], 20, "level 1 quest at 50 percent: 20")

-- not known
eq(X.at({ level = -1, xp = 100 }, 10), nil, "scaling quest: not known")
eq(X.at({ level = 10 }, 10), nil, "no XP entry: not known")
eq(X.brackets({ level = -1, xp = 100 }), nil, "no brackets for scaling")
eq(X.line({ level = 10 }), "XP not known", "line not known")
eq(X.text({ level = 10, xp = 100 }, nil), "XP not known", "no player level")

-- a factor that is not confirmed carries the ~
X.CONFIRMED[6] = nil
local x6, e6 = X.at(q30, 36)
eq(e6, true, "unconfirmed factor: an estimate")
eq(X.text(q30, 36), "~1,950 XP", "text estimate")
X.CONFIRMED[6] = true
x6, e6 = X.at(q30, 36)
eq(e6, false, "confirmed factor: no estimate")
-- a replaced factor table (import_collected) is used
local old = X.FALLOFF
X.FALLOFF = { [6] = 90, [7] = 60, [8] = 40 }
eq(X.at(q30, 36), X.round(math.floor(2450 * 0.9)), "replaced factor used")
X.FALLOFF = { [6] = 90 }
eq(X.at(q30, 38), X.round(math.floor(2450 * 0.9)), "hole in a replaced table takes the nearest smaller")
X.FALLOFF = old

eq(X.num(2450), "2,450", "num"); eq(X.num(1234567), "1,234,567", "num millions"); eq(X.num(5), "5", "num small")

F.finish("xp_test")
