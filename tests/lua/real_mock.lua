-- The parts built separately, run together on the REAL shipped data: every quest of both faction views goes
-- through the rules, labels, chains and the row builders, as two characters (the stand-in's Horde troll and an
-- Alliance human). Catches a shape the logic expects that the data does not give. Owned by the planning session.
--   luajit tests/lua/real_mock.lua KoboldsCandle
local dir = arg[1] or "KoboldsCandle"
local here = (debug.getinfo(1, "S").source:match("^@(.*[/\\])") or "./")
local client = dofile(here .. "client.lua")

local checks, failed, shown = 0, 0, 0
local function say(text) io.stdout:write(text, string.char(10)) end   -- the stand-in takes over print
local function ok(cond, what)
  checks = checks + 1
  if not cond then
    failed = failed + 1
    shown = shown + 1
    if shown <= 25 then say("FAIL: " .. what) end
  end
end

local files = {}
local f = assert(io.open(dir .. "/KoboldsCandle.toc", "r"))
for line in f:lines() do
  line = line:gsub("\r", "")
  if line ~= "" and not line:match("^#") then files[#files + 1] = line end
end
f:close()

client.install()
client.load(dir, files)
client.login()
local NS = _G.KoboldsCandleNS
local DB, Rules, Xp, Labels, Chains, Model = NS.DB, NS.Rules, NS.Xp, NS.Labels, NS.Chains, NS.Model
ok(type(DB) == "table" and type(DB.quest) == "function", "the real DB is loaded")

local STATES = { done = true, ready = true, active = true, never = true, lost = true, soon = true, locked = true,
  unknown = true, open = true }

-- the character the stand-in logs in (Horde troll, level 12, Durotar), from the real Game.lua
local horde = NS.env()
ok(type(horde) == "table" and horde.side == "H", "Game.env() gives the Horde character")
ok(type(horde.race) == "number" and type(horde.class) == "number", "env.race and env.class are Candle's index")
ok(type(horde.done) == "table" and horde.done[788] == true, "the completed list reached env.done")

-- an Alliance human of level 30 with nothing done, built by hand in the same shape
local alliance = {}
for k, v in pairs(horde) do alliance[k] = v end
alliance.side, alliance.race, alliance.raceIndex = "A", DB.raceSet(1), DB.raceSet(1)
alliance.class, alliance.classIndex = DB.classSet(1), DB.classSet(1)
alliance.level, alliance.done, alliance.log, alliance.mark = 30, {}, {}, {}
ok(alliance.race == 1, "DB.raceSet(1) is Human = 1")
ok(DB.raceSet(8) == horde.race, "DB.raceSet(8) is the troll's index")

local ids = DB.questIds()
ok(#ids > 5000, "more than 5,000 quests shipped (" .. #ids .. ")")

local t0 = os.clock()
for _, who in ipairs({ { "Horde", horde }, { "Alliance", alliance } }) do
  local label, env = who[1], who[2]
  local count, errs = {}, 0
  for _, id in ipairs(ids) do
    local q = DB.quest(id, env.side)
    if q then
      local good, state, reasons = pcall(Rules.state, q, env)
      if not good then
        errs = errs + 1
        ok(false, label .. " Rules.state(" .. id .. "): " .. tostring(state))
      else
        if not STATES[state] then ok(false, label .. " quest " .. id .. " has state " .. tostring(state)) end
        count[state] = (count[state] or 0) + 1
        if type(reasons) ~= "table" then ok(false, label .. " quest " .. id .. " has no reasons list") end
      end
      for _, call in ipairs({
        { "Rules.colour", function() return Rules.colour(q, env, state) end },
        { "Labels.of", function() return Labels.of(q, env.side) end },
        { "Xp.at", function() return Xp.at(q, env.level) end },
        { "Xp.brackets", function() return Xp.brackets(q) end },
        { "Chains.of", function() return Chains.of(id, env.side) end },
        { "Chains.before", function() return Chains.before(id, env) end },
        { "Chains.after", function() return Chains.after(id, env.side) end },
        { "Model.questDetail", function() return Model.questDetail(id, env) end },
      }) do
        local fine, e = pcall(call[2])
        if not fine then errs = errs + 1; ok(false, label .. " " .. call[1] .. "(" .. id .. "): " .. tostring(e)) end
      end
    end
  end
  ok(errs == 0, label .. ": no error over every quest (" .. errs .. ")")
  local parts = {}
  for s in pairs(STATES) do if count[s] then parts[#parts + 1] = s .. " " .. count[s] end end
  table.sort(parts)
  say("  " .. label .. ": " .. table.concat(parts, ", "))
  ok((count.never or 0) > 500, label .. ": the other faction's quests are 'never' (" .. tostring(count.never) .. ")")
  ok((count.open or 0) + (count.soon or 0) + (count.locked or 0) > 1000, label .. ": most quests are judged")
  ok((count.unknown or 0) < 1500, label .. ": 'unknown' is not the common answer (" .. tostring(count.unknown) .. ")")
end
local sweep = os.clock() - t0

-- fixtures of PLAN M0, through the logic
local q788 = DB.quest(788, "H")
ok(q788 and q788.name == "Cutting Teeth", "quest 788 is Cutting Teeth")
ok(Rules.state(q788, horde) == "done", "788 is done for the stand-in troll")
local q16 = DB.quest(16, "H") or DB.quest(16, "A")
ok(q16 and Rules.state(q16, horde) == "never", "Alliance quest 16 is 'never' for the troll")
ok(q16 and Rules.state(q16, alliance) ~= "never", "quest 16 is not 'never' for the human")
local q2 = DB.quest(2, "H")
ok(q2 and q2.level == 30 and q2.xp == 2450, "quest 2 is level 30 worth 2,450")
local line = q2 and Xp.line(q2) or ""
ok(line:find("2,450", 1, true) and line:find("1,450 at 37", 1, true) and line:find("1,250 from 38", 1, true),
  "the XP bracket line of PLAN 4.2: " .. line)

-- zones: the list, Durotar's table, counts that add up
local zones = Model.zoneList(horde)
ok(type(zones) == "table" and #zones > 50, "Model.zoneList gives the zones (" .. #zones .. ")")
local durotar = DB.zone("m1411")
ok(durotar and #durotar.quests > 20, "Durotar (m1411) has quests")
local rows = Model.questRows("m1411", horde, {})
ok(type(rows) == "table" and #rows > 20, "Durotar's table has rows (" .. (rows and #rows or 0) .. ")")
local c = Model.zoneCount("m1411", horde)
ok(type(c) == "table" and c.total > 0 and c.done >= 1 and c.done <= c.total,
  "Durotar's counter: " .. tostring(c and c.done) .. " / " .. tostring(c and c.total))
local hubs = Model.hubs("m1411", "H")
ok(type(hubs) == "table" and #hubs >= 2, "Durotar has hubs (" .. (hubs and #hubs or 0) .. ")")
local all, bad = 0, 0
for _, key in ipairs(DB.zones()) do
  for _, env in ipairs({ horde, alliance }) do
    all = all + 1
    local fine = pcall(Model.questRows, key, env, {})
    local fine2 = pcall(Model.zoneCount, key, env)
    if not (fine and fine2) then bad = bad + 1 end
  end
end
ok(bad == 0, "every zone's table and counter build for both characters (" .. bad .. " of " .. all .. " failed)")

-- one home per quest in each faction's view (the library quests sit in Stormwind for the Alliance, Undercity for
-- the Horde), and the counters follow that view: the sum over zones counts no quest twice
for _, who in ipairs({ { "Horde", horde }, { "Alliance", alliance } }) do
  local label, env = who[1], who[2]
  local seen, twice, listed, counted, leftOut = {}, 0, 0, 0, 0
  for _, key in ipairs(DB.zones()) do
    local z = DB.zone(key, env.side)
    for _, id in ipairs(z and z.quests or {}) do
      listed = listed + 1
      if seen[id] then twice = twice + 1 end
      seen[id] = true
    end
    local zc = Model.zoneCount(key, env)
    -- a quest not in the game yet is in no figure of the count; the count says how many it left out (P2-055)
    counted = counted + (zc.total or 0) + (zc.never or 0) + (zc.repeatable or 0) + (zc.seasonal or 0)
      + (zc.notInGame or 0)
    leftOut = leftOut + (zc.notInGame or 0)
  end
  local marked = 0
  for id in pairs(seen) do if Model.notInGameHidden(id, env) then marked = marked + 1 end end
  ok(leftOut == marked, label .. ": the zone counters leave out exactly the listed quests that are not in the game yet ("
    .. leftOut .. " of " .. marked .. ")")
  ok(twice == 0, label .. ": no quest is listed under two zones (" .. twice .. ")")
  ok(counted == listed, label .. ": the zone counters judge each listed quest once (" .. counted .. " of " .. listed .. ")")
end
local sw, uc = DB.zone("m1453", "H"), DB.zone("m1458", "H")
local function has(z, id) for _, q in ipairs(z and z.quests or {}) do if q == id then return true end end return false end
ok(not has(sw, 78124) and has(uc, 78124), "Horde: Nar'thalas Almanac (78124) is Undercity's, not Stormwind's")
ok(has(DB.zone("m1453", "A"), 78124) and not has(DB.zone("m1458", "A"), 78124), "Alliance: 78124 is Stormwind's")

-- the chat commands on the real data
for _, words in ipairs({ "zone", "zone Durotar", "count", "quest 788", "quest Cutting Teeth", "chain 788", "find boar" }) do
  local ran, e = pcall(client.slash, words)
  ok(ran, "/candle " .. words .. ": " .. tostring(e))
end

say(("real_mock: %d quests x 2 characters in %.1f s, %d checks, %d failed"):format(#ids, sweep, checks, failed))
os.exit(failed == 0 and 0 or 1)
